import assert from 'node:assert/strict';
import test from 'node:test';
import { hashTypedData } from 'viem';
import { ME, NOW, SPENDER, USDC_BASE, boot, permit } from './harness.mjs';

const { call } = boot();
const PERMIT2 = '0x000000000022D473030F116dDEE9F6B43aC78BA3';
const review = (data, wallet = ME) =>
  call('review', { json: typeof data === 'string' ? data : JSON.stringify(data), wallet, now: NOW });
const ids = (r) => r.value.warnings.map((w) => w.id);
const refused = async (data, pattern) => {
  const r = await review(data);
  assert.equal(r.error?.code, 'BAD_REQUEST', JSON.stringify(r));
  assert.match(r.error.message, pattern);
};

test('explains a permit, and its digest matches viem', async () => {
  const { value } = await review(permit());
  assert.equal(value.kind, 'allowance');
  assert.deepEqual([value.amounts[0].text, value.amounts[0].symbol], ['25', 'USDC']);
  assert.equal(value.counterparty.address, SPENDER);
  assert.deepEqual(value.warnings, []);
  const p = permit();
  assert.equal(value.digest, hashTypedData(p));
});

test('EIP712Domain in the types and a string chainId hash the same', async () => {
  const p = permit({}, { chainId: '8453' });
  p.types.EIP712Domain = [
    { name: 'name', type: 'string' }, { name: 'version', type: 'string' },
    { name: 'chainId', type: 'uint256' }, { name: 'verifyingContract', type: 'address' },
  ];
  assert.equal((await review(p)).value.digest, hashTypedData(permit()));
});

test('flags unlimited, long-lived, expired and wrong-wallet permits', async () => {
  const max = (2n ** 256n - 1n).toString();
  assert.deepEqual(ids(await review(permit({ value: max, deadline: max }))), ['unlimited', 'long']);
  assert.deepEqual(ids(await review(permit({ deadline: NOW - 1 }))), ['expired']);
  assert.deepEqual(ids(await review(permit({ owner: SPENDER }))), ['signer']);
  assert.equal((await review(permit({ value: '0' }))).value.kind, 'revoke');
});

test('a lookalike token never borrows a real symbol', async () => {
  const r = await review(permit({}, { verifyingContract: SPENDER }));
  assert.equal(r.value.amounts[0].symbol, null);
  assert.equal(r.value.amounts[0].text, '25,000,000');
  assert.ok(ids(r).includes('token'));
  // Right address, wrong chain
  assert.equal((await review(permit({}, { chainId: 1 }))).value.amounts[0].symbol, null);
});

const single = (details = {}, contract = PERMIT2) => ({
  domain: { name: 'Permit2', chainId: 8453, verifyingContract: contract },
  types: {
    PermitSingle: [
      { name: 'details', type: 'PermitDetails' }, { name: 'spender', type: 'address' }, { name: 'sigDeadline', type: 'uint256' },
    ],
    PermitDetails: [
      { name: 'token', type: 'address' }, { name: 'amount', type: 'uint160' },
      { name: 'expiration', type: 'uint48' }, { name: 'nonce', type: 'uint48' },
    ],
  },
  primaryType: 'PermitSingle',
  message: {
    details: { token: USDC_BASE, amount: '1500000', expiration: NOW + 60, nonce: 0, ...details },
    spender: SPENDER, sigDeadline: NOW + 60,
  },
});

test('explains Permit2, but only on the real Permit2 contract', async () => {
  const good = await review(single());
  assert.equal(good.value.kind, 'allowance');
  assert.equal(good.value.amounts[0].text, '1.5');
  assert.ok(ids(await review(single({ amount: (2n ** 160n - 1n).toString() }))).includes('unlimited'));
  assert.equal((await review(single({}, SPENDER))).value.kind, 'unknown');
});

test('explains USDC transfer authorisations', async () => {
  const r = await review({
    ...permit(),
    types: { TransferWithAuthorization: [
      { name: 'from', type: 'address' }, { name: 'to', type: 'address' }, { name: 'value', type: 'uint256' },
      { name: 'validAfter', type: 'uint256' }, { name: 'validBefore', type: 'uint256' }, { name: 'nonce', type: 'bytes32' },
    ] },
    primaryType: 'TransferWithAuthorization',
    message: { from: ME, to: SPENDER, value: '1234567890', validAfter: 0, validBefore: NOW + 60, nonce: `0x${'11'.repeat(32)}` },
  });
  assert.equal(r.value.kind, 'transfer');
  assert.equal(r.value.amounts[0].text, '1,234.56789');
  assert.equal(r.value.counterparty.role, 'Recipient');
});

test('a permit with its fields reordered is not explained as a permit', async () => {
  const p = permit();
  p.types.Permit.reverse();
  const r = await review(p);
  assert.equal(r.value.kind, 'unknown');
  assert.equal(ids(r)[0], 'unknown');
});

test('refuses anything shown but not signed, or signed but not shown', async () => {
  await refused(permit({ note: 'You will receive 1 ETH' }), /wouldn't be signed: note/);
  await refused(permit({}, { warning: 'x' }), /wouldn't be signed: warning/);
  const p = permit();
  p.types.EIP712Domain = [{ name: 'name', type: 'string' }];
  await refused(p, /wouldn't be signed: version/);
  const missing = permit();
  delete missing.message.spender;
  await refused(missing, /spender is missing/);
});

test('refuses numbers that JSON has already rounded, and out-of-range values', async () => {
  await refused(JSON.stringify(permit()).replace('"25000000"', '100000000000000000000'), /Send it as a string/);
  await refused(permit({ value: '-1' }), /doesn't fit/);
  await refused(single({ amount: (2n ** 160n).toString() }), /doesn't fit in uint160/);
  await refused(permit({ value: '1e6' }), /not a whole number/);
});

test('refuses malformed requests without throwing', async () => {
  for (const s of ['', 'nope', 'null', '[]', '{}', '{"primaryType":"A","domain":{},"message":{}}']) await refused(s, /./);
  await refused({ ...permit(), primaryType: 'constructor' }, /unknown primary type/);
  await refused(permit({ owner: '0x1234' }), /not an address/);
  await refused('x'.repeat(70_000), /too large/);
  const deep = { domain: {}, types: { A: [{ name: 'a', type: 'A' }] }, primaryType: 'A', message: {} };
  let node = deep.message;
  for (let i = 0; i < 50; i++) node = node.a = {};
  await refused(deep, /too large/);
});

test('makes hidden characters visible', async () => {
  const r = await review({
    domain: { name: 'Pay\u202Epal' }, types: { Note: [{ name: 'text', type: 'string' }] }, primaryType: 'Note',
    message: { text: 'zero\u200Bwidth' },
  });
  assert.equal(r.value.kind, 'message');
  assert.equal(r.value.appName, 'Pay\\u{202e}pal');
  assert.equal(r.value.messageRows[0].value, 'zero\\u{200b}width');
  assert.ok(ids(r).includes('text'));
});

test('unwraps a server reply without hiding a rounded number', async () => {
  const body = JSON.stringify({ label: 'Shop', status: 'pending', typedData: permit() });
  const opened = (await call('open', { body })).value;
  assert.deepEqual([opened.label, opened.status], ['Shop', 'pending']);
  assert.equal((await review(opened.json)).value.digest, hashTypedData(permit()));
  const rounded = (await call('open', { body: body.replace('"25000000"', '9007199254740993') })).value;
  await refused(rounded.json, /Send it as a string/);
});
