import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { generatePrivateKey, privateKeyToAccount } from 'viem/accounts';
import { createApp } from './app.mjs';

const token = 'test-token-0123456789';
const auth = { authorization: `Bearer ${token}` };
const account = privateKeyToAccount(generatePrivateKey());
const other = privateKeyToAccount(generatePrivateKey());
const typedData = {
  domain: { name: 'Test', version: '1' }, types: { Challenge: [{ name: 'challenge', type: 'bytes32' }] },
  primaryType: 'Challenge', message: { challenge: `0x${'ab'.repeat(32)}` },
};
let clock = 0;
let base;
const server = createApp({ token, publicURL: 'http://x', now: () => clock });
before(() => new Promise((r) => server.listen(0, () => { base = `http://localhost:${server.address().port}`; r(); })));
after(() => server.close());

const call = async (method, path, body, headers = {}) => {
  const res = await fetch(base + path, { method, headers, body: body && JSON.stringify(body) });
  return { status: res.status, ...(await res.json()) };
};
const create = async (extra = {}) => (await call('POST', '/requests', { typedData, ...extra }, auth)).id;

test('creating requests and reading results need the token', async () => {
  assert.equal((await call('POST', '/requests', { typedData })).status, 401);
  assert.equal((await call('GET', `/requests/${await create()}/result`)).status, 401);
});

test('accepts one valid signature, once, even in parallel', async () => {
  const id = await create({ signer: account.address });
  const body = { address: account.address, signature: await account.signTypedData(typedData) };
  const results = await Promise.all([1, 2, 3].map(() => call('POST', `/requests/${id}`, body)));
  assert.deepEqual(results.map((r) => r.status).sort(), [200, 409, 409]);
  assert.equal((await call('GET', `/requests/${id}/result`, undefined, auth)).status, 'approved');
});

test('rejects a wrong signer, an altered message and an expired request', async () => {
  const signature = await other.signTypedData(typedData);
  const id = await create({ signer: account.address });
  assert.equal((await call('POST', `/requests/${id}`, { address: other.address, signature })).status, 403);
  assert.equal((await call('POST', `/requests/${id}`, { address: account.address, signature })).status, 422);
  const altered = await account.signTypedData({ ...typedData, message: { challenge: `0x${'cd'.repeat(32)}` } });
  // Sending typedData along with the signature must not change what we verify against.
  assert.equal((await call('POST', `/requests/${id}`, {
    address: account.address, signature: altered, typedData: { ...typedData, message: { challenge: `0x${'cd'.repeat(32)}` } },
  })).status, 422);
  clock += 16 * 60_000;
  const good = await account.signTypedData(typedData);
  assert.equal((await call('POST', `/requests/${id}`, { address: account.address, signature: good })).status, 409);
});

test('refuses broken typed data up front, and forgets old requests', async () => {
  const broken = { ...typedData, message: { challenge: 'nope' } };
  assert.equal((await call('POST', '/requests', { typedData: broken }, auth)).status, 400);
  const id = await create();
  clock += 25 * 60 * 60_000;
  await create();
  assert.equal((await call('GET', `/requests/${id}`)).status, 404);
});
