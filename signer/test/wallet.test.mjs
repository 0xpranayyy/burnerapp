// Sending, messages and history, against made-up networks. `npm run live` tries the real ones.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  decodeFunctionData, encodeAbiParameters, encodeFunctionData, erc20Abi, keccak256, multicall3Abi, encodeFunctionResult,
  parseAbi, parseTransaction, recoverMessageAddress, recoverTransactionAddress, toHex,
} from 'viem';
import { ME, NOW, SPENDER, USDC_BASE, boot, pinDigest } from './harness.mjs';

const PIN = pinDigest('123456');
const OTHER = '0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC';
const tx = (over = {}) => JSON.stringify({
  chainId: '8453', nonce: '7', to: SPENDER, value: '10000000000000000', data: '0x', gas: '21000',
  maxFeePerGas: '2000000000', maxPriorityFeePerGas: '1000000', ...over,
});
const erc20 = (functionName, args) => encodeFunctionData({ abi: erc20Abi, functionName, args });
const review = async (b, format, json, context) => {
  const { value, error } = await b.call('review', { format, json, wallet: ME, now: NOW, context });
  assert.equal(error, undefined, JSON.stringify(error));
  return value;
};
const ids = (r) => r.warnings.map((w) => w.id);

test('signs a transaction the network would accept', async () => {
  const b = boot();
  const { value: wallet } = await b.call('connect');
  const json = tx();
  const r = await review(b, 'transaction', json);
  assert.equal(r.title, 'Send 0.01 ETH');
  const long = await review(b, 'transaction', tx({ value: '164630343445132' }));
  assert.equal(long.title, 'Send about 0.0001646 ETH');
  assert.equal(long.amounts[0].text, '0.000164630343445132');
  assert.equal(r.counterparty.address, SPENDER);
  assert.deepEqual(r.fee, { text: '0.000042', symbol: 'ETH' });
  assert.deepEqual(ids(r), []);
  for (let i = 0; i < 2; i++) { // the pretend card alternates low and high s, and nodes refuse high s
    const { value, error } = await b.call('sign', { format: 'transaction', json, digest: r.digest, wallet, pinDigest: PIN });
    assert.equal(error, undefined);
    const parsed = parseTransaction(value.signature);
    assert.equal(parsed.value, 10n ** 16n);
    assert.equal(parsed.nonce, 7);
    assert.ok(BigInt(parsed.s) <= 0x7fffffffffffffffffffffffffffffff5d576e7357a4501ddfe92f46681b20a0n);
    assert.equal(await recoverTransactionAddress({ serializedTransaction: value.signature }), ME);
    assert.equal((await b.call('verify', { format: 'transaction', json, address: ME, signature: value.signature })).value.valid, true);
    assert.equal((await b.call('verify', { format: 'transaction', json: tx({ nonce: '8' }), address: ME, signature: value.signature })).value.valid, false);
  }
});

test('refuses a transaction that changed after review', async () => {
  const b = boot();
  const { value: wallet } = await b.call('connect');
  const r = await review(b, 'transaction', tx());
  const before = b.sent.length;
  const { error } = await b.call('sign', { format: 'transaction', json: tx({ to: OTHER }), digest: r.digest, wallet, pinDigest: PIN });
  assert.equal(error.code, 'UNEXPECTED');
  assert.equal(b.sent.length, before, 'nothing reached the card');
});

test('refuses transactions with missing, extra or odd fields', async () => {
  const b = boot();
  for (const bad of [{ to: null }, { data: '0x1' }, { gasPrice: '1' }, { value: '-1' }, { chainId: '0' }, { maxPriorityFeePerGas: '3000000000' }]) {
    const { error } = await b.call('review', { format: 'transaction', json: tx(bad), wallet: ME, now: NOW });
    assert.equal(error?.code, 'BAD_REQUEST', JSON.stringify(bad));
  }
});

test('explains token sends, approvals and collectibles', async () => {
  const b = boot();
  const token = (data, extra = {}) => review(b, 'transaction', tx({ to: USDC_BASE, value: '0', data, ...extra }));
  const send = await token(erc20('transfer', [SPENDER, 25_000_000n]));
  assert.equal(send.title, 'Send 25 USDC');
  assert.equal(send.counterparty.address, SPENDER);
  assert.ok(ids(await token(erc20('transfer', [USDC_BASE, 1n]))).includes('token-contract'));
  assert.ok(ids(await token(erc20('transfer', ['0x000000000000000000000000000000000000dEaD', 1n]))).includes('burn'));
  const all = await token(erc20('approve', [SPENDER, 2n ** 256n - 1n]));
  assert.equal(all.title, 'Spend unlimited USDC');
  assert.ok(ids(all).includes('unlimited'));
  assert.equal((await token(erc20('approve', [SPENDER, 0n]))).kind, 'revoke');

  const nft = parseAbi(['function setApprovalForAll(address,bool)', 'function safeTransferFrom(address,address,uint256)']);
  assert.ok(ids(await token(encodeFunctionData({ abi: nft, functionName: 'setApprovalForAll', args: [SPENDER, true] }), { to: OTHER })).includes('all-nfts'));
  const moved = await token(encodeFunctionData({ abi: nft, functionName: 'safeTransferFrom', args: [ME, SPENDER, 12n] }), { to: OTHER });
  assert.equal(moved.title, 'Send NFT #12');
});

test('never explains a call it only half understands', async () => {
  const b = boot();
  const data = erc20('transfer', [SPENDER, 1n]);
  for (const odd of [{ data: `${data}00` }, { data, value: '1' }, { data: '0xdeadbeef' }, { data: data.slice(0, 40) }]) {
    const r = await review(b, 'transaction', tx({ to: USDC_BASE, value: '0', ...odd }));
    assert.equal(r.kind, 'unknown', JSON.stringify(odd));
    assert.ok(ids(r).includes('unknown'));
  }
});

test('calls out a fake USDC', async () => {
  const b = boot();
  const hints = [{ chainId: 8453, address: OTHER, symbol: 'USDC', decimals: 18 }];
  const r = await review(b, 'transaction', tx({ to: OTHER, value: '0', data: erc20('transfer', [SPENDER, 10n ** 18n]) }), { hints });
  assert.ok(ids(r).includes('impostor'));
});

test('knows the real USDT on every network that has one, and never guesses elsewhere', async () => {
  const b = boot();
  const check = async (chainId, to) => ids(await review(b, 'transaction', tx({ chainId, to, value: '0', data: erc20('transfer', [SPENDER, 1n]) }),
    { hints: [{ chainId: Number(chainId), address: to, symbol: 'USDT', decimals: 6 }] }));
  for (const [chain, address] of [['10', '0x94b008aA00579c1307B0EF2c499aD98a8ce58e58'], ['42161', '0xFd086bC7CD5C481DCC9C85ebE478A1C0b69FCbb9'], ['1', '0xdAC17F958D2ee523a2206206994597C13D831ec7']]) {
    assert.deepEqual(await check(chain, address), []);
    assert.deepEqual(await check(chain, OTHER), ['impostor']);
  }
  assert.deepEqual(await check('8453', OTHER), ['token']);
  const bridged = await review(b, 'transaction', tx({ chainId: '10', to: OTHER, value: '0', data: erc20('transfer', [SPENDER, 1n]) }),
    { hints: [{ chainId: 10, address: OTHER, symbol: 'USDC.e', decimals: 6 }] });
  assert.ok(ids(bridged).includes('impostor'));
});

test('signs messages, and spots a sign-in meant for another site', async () => {
  const b = boot();
  const { value: wallet } = await b.call('connect');
  const text = `app.example wants you to sign in with your Ethereum account:\n${ME}\n\nURI: https://app.example\nNonce: 1`;
  const json = JSON.stringify(toHex(text));
  const good = await review(b, 'message', json, { origin: 'https://app.example/login' });
  assert.equal(good.title, 'Sign in');
  assert.deepEqual(ids(good), []);
  assert.ok(ids(await review(b, 'message', json, { origin: 'https://app-example.evil' })).includes('phishing'));
  assert.ok(ids(await review(b, 'message', JSON.stringify(`0x${'ff'.repeat(32)}`))).includes('unreadable'));
  const { value } = await b.call('sign', { format: 'message', json, digest: good.digest, wallet, pinDigest: PIN });
  assert.equal(await recoverMessageAddress({ message: text, signature: value.signature }), ME);
});

test('reads how many wrong PINs the card has seen, without sending one', async () => {
  const b = boot();
  const { value: wallet } = await b.call('connect');
  b.sim.configure({ failures: 3 });
  assert.deepEqual((await b.call('health', { wallet })).value, { failures: 3, level: 'unrestricted', takesPIN: true, problem: null });
  assert.equal(b.sim.state().failures, 3);
});

/** A tiny chain: enough of one to price and send a transaction. */
function chain({ balance = 10n ** 18n, usdc = 5_000_000n, estimate = 21_000n, sendError = null } = {}) {
  const answer = ({ method, params }) => {
    const call = params?.[0];
    const read = (abi) => decodeFunctionData({ abi, data: call.data });
    switch (method) {
      case 'eth_getTransactionCount': return '0x5';
      case 'eth_getBalance': return toHex(balance);
      case 'eth_maxPriorityFeePerGas': return toHex(1_000_000n);
      case 'eth_getBlockByNumber': return { number: '0x1', baseFeePerGas: toHex(10_000_000n), timestamp: '0x1', transactions: [] };
      case 'eth_estimateGas':
        if (estimate === null) throw { code: 3, message: 'execution reverted' };
        return toHex(estimate);
      case 'eth_sendRawTransaction':
        if (sendError) throw { code: -32000, message: sendError };
        return keccak256(call);
      case 'eth_call': {
        if (call.to.toLowerCase() === '0x420000000000000000000000000000000000000f') return encodeAbiParameters([{ type: 'uint256' }], [500n]);
        const { functionName } = read([...erc20Abi, ...parseAbi(['function nonces(address) view returns (uint256)'])]);
        const abi = [...erc20Abi, ...parseAbi(['function nonces(address) view returns (uint256)'])];
        return encodeFunctionResult({ abi, functionName, result: { balanceOf: usdc, decimals: 6, symbol: 'USDC', name: 'USD Coin', nonces: 2n }[functionName] });
      }
      default: throw { code: -32601, message: method };
    }
  };
  return ({ url, body }) => {
    if (!url.includes('publicnode')) throw new Error('offline');
    const request = JSON.parse(body);
    try {
      return { body: { jsonrpc: '2.0', id: request.id, result: answer(request) } };
    } catch (error) {
      return { body: { jsonrpc: '2.0', id: request.id, error } };
    }
  };
}
const send = (over = {}) => ({ from: ME, to: SPENDER, chainId: 8453, token: null, amount: '0.5', ...over });

test('prepares a send, and "max" leaves exactly enough for the fee', async () => {
  const b = boot(chain());
  const { value } = await b.call('prepareSend', send());
  const plain = JSON.parse(value.json);
  assert.deepEqual([plain.nonce, plain.value, plain.gas, plain.maxFeePerGas], ['5', '500000000000000000', '21000', '16000000']);
  const max = JSON.parse((await b.call('prepareSend', send({ max: true }))).value.json);
  assert.equal(BigInt(max.value) + 21_000n * 16_000_000n + 625n, 10n ** 18n);
  const usdc = (await b.call('prepareSend', send({ token: USDC_BASE, max: true }))).value;
  assert.equal((await review(b, 'transaction', usdc.json, usdc.context)).title, 'Send 5 USDC');
});

test('warns when the fee is far higher than it should be', async () => {
  const b = boot(chain());
  const made = (await b.call('prepareSend', send({ amount: '0.1' }))).value;
  const ids = async (json) => (await review(b, 'transaction', json, made.context)).warnings.map((w) => w.id);
  assert.ok(!(await ids(made.json)).includes('fee'));
  assert.ok((await ids(JSON.stringify({ ...JSON.parse(made.json), maxFeePerGas: '5000000000000' }))).includes('fee'));
});

test("won't prepare a send that can't work", async () => {
  const fails = async (options, over) => (await boot(chain(options)).call('prepareSend', send(over))).error?.code;
  assert.equal(await fails({}, { amount: '1' }), 'INVALID'); // leaves nothing for the fee
  assert.equal(await fails({}, { amount: '0' }), 'INVALID');
  assert.equal(await fails({}, { amount: '1e18' }), 'INVALID');
  assert.equal(await fails({}, { token: USDC_BASE, amount: '5.000001' }), 'INVALID');
  assert.equal(await fails({}, { token: USDC_BASE, amount: '1.0000001' }), 'INVALID');
  assert.equal(await fails({ balance: 0n }, { token: USDC_BASE, amount: '1' }), 'INVALID');
  assert.equal(await fails({}, { to: '0x1234' }), 'INVALID');
  const { value } = await boot(chain({ estimate: null })).call('prepareSend', send());
  assert.equal(value.context.willFail, true);
});

test('only prepares app requests for this wallet, and sets its own fees', async () => {
  const b = boot(chain({ estimate: 50_000n }));
  const ask = (t) => b.call('prepareRequest', { chainId: 8453, wallet: ME, txJSON: JSON.stringify(t) });
  assert.equal((await ask({ from: OTHER, to: SPENDER })).error.code, 'INVALID');
  assert.equal((await ask({ from: ME, data: '0x60' })).error.code, 'INVALID');
  assert.equal((await ask({ from: ME, to: SPENDER, data: '0x01', input: '0x02' })).error.code, 'INVALID');
  const { value } = await ask({ from: ME, to: SPENDER, value: '0x1', gasPrice: '0xffffffffff', nonce: '0x0' });
  const made = JSON.parse(value.json);
  assert.deepEqual([made.nonce, made.value, made.gas, made.maxFeePerGas], ['5', '1', '65000', '16000000']);
});

test('sending the same transaction again is safe', async () => {
  const raw = '0x02c0';
  for (const sendError of [null, 'already known']) {
    assert.equal((await boot(chain({ sendError })).call('broadcast', { chainId: 8453, raw })).value.hash, keccak256(raw));
  }
  assert.equal((await boot(chain({ sendError: 'insufficient funds for gas' })).call('broadcast', { chainId: 8453, raw })).error.code, 'INVALID');
  assert.equal((await boot().call('broadcast', { chainId: 8453, raw })).error.code, 'NETWORK');
});

test("Burner's free USDC send uses libBurner's exact request", async () => {
  let posted;
  const node = chain();
  const b = boot((r) => {
    if (r.url !== 'https://tx.burner.pro/wallet/relay-permit-and-transfer') return node(r);
    posted = JSON.parse(r.body);
    return { body: { txHash: `0x${'ab'.repeat(32)}` } };
  });
  const { value: wallet } = await b.call('connect');
  const { value: made } = await b.call('prepareFreeUSDC', { from: ME, amount: '2.5' });
  const r = await review(b, 'typedData', made.json);
  assert.equal(r.title, 'Spend up to 2.5 USDC');
  const { value: signed } = await b.call('sign', { json: made.json, digest: r.digest, wallet, pinDigest: PIN });
  const { value } = await b.call('relayFreeUSDC', { json: made.json, signature: signed.signature, to: SPENDER });
  assert.equal(value.hash, `0x${'ab'.repeat(32)}`);
  assert.deepEqual(Object.keys(posted).sort(), ['chainId', 'deadline', 'owner', 'receiverContract', 'recipientAddress', 'signature', 'value']);
  assert.deepEqual([posted.value, posted.recipientAddress, posted.receiverContract], ['2500000', SPENDER, '0xfCd4BE857079adb4f79F5db47193e58Ceae93c07']);
  assert.ok([27, 28].includes(posted.signature.v));
  assert.match(posted.signature.r, /^[0-9a-f]{64}$/);
});

test('history joins transfers to transactions and sets junk aside', async () => {
  const token = (over) => ({ address_hash: '0x94b008aA00579c1307B0EF2c499aD98a8ce58e58', symbol: 'USDT', name: 'Tether', decimals: '6', reputation: 'ok', exchange_rate: '1', type: 'ERC-20', ...over });
  const at = (day) => `2026-12-0${day}T00:00:00.000000Z`;
  const who = (hash) => ({ hash });
  const transfer = (hash, from, to, value, day, over) => ({ transaction_hash: hash, log_index: 1, from: who(from), to: who(to), timestamp: at(day), total: { value, decimals: '6' }, token: token(over), type: 'token_transfer' });
  const web = ({ url }) => {
    if (url.includes('/transactions?')) return { body: { next_page_params: null, items: [
      { hash: '0xaa', from: who(ME), to: who(OTHER), value: '0', status: 'ok', fee: { value: '1000000000000' }, timestamp: at(3), method: 'transfer' },
      { hash: '0xbb', from: who(ME), to: who(OTHER), value: '10', status: 'error', fee: { value: '1' }, timestamp: at(2) },
    ] } };
    return { body: { next_page_params: null, items: [
      transfer('0xaa', ME, SPENDER, '5000000', 3),
      transfer('0xcc', ME, OTHER, '0', 4), // zero-value transfer "from" you
      transfer('0xdd', OTHER, ME, '9000000', 5, { address_hash: OTHER, symbol: 'Visit x.com', name: 'Claim', exchange_rate: null }),
      transfer('0xee', OTHER, ME, '3000000', 1),
      transfer('0xff', OTHER, ME, '1', 1), // dust
    ] } };
  };
  const { value } = await boot(web).call('history', { address: ME, chains: [10, 8453] });
  assert.deepEqual(value.unavailable, [8453]);
  assert.deepEqual(value.entries.map((e) => [e.hash, e.kind, e.isSpam, e.failed]), [
    ['0xdd', 'received', true, false], ['0xaa', 'sent', false, false], ['0xbb', 'contract', false, true],
    ['0xee', 'received', false, false], ['0xff', 'received', true, false],
  ]);
  assert.deepEqual([value.entries[1].sent[0].amount, value.entries[1].counterparty, value.entries[1].fee], ['5', SPENDER, '0.000001']);
});

test('one unreachable network never hides the others', async () => {
  const node = chain();
  const b = boot((r) => {
    if (r.url.includes('ethereum-rpc')) throw new Error('down');
    const { method, params, id } = JSON.parse(r.body ?? '{}');
    if (method !== 'eth_call') return node(r);
    const { args: [calls] } = decodeFunctionData({ abi: multicall3Abi, data: params[0].data });
    const returnData = encodeAbiParameters([{ type: 'uint256' }], [7_000_000n]);
    const result = encodeFunctionResult({ abi: multicall3Abi, functionName: 'aggregate3', result: calls.map((c) => ({ success: c.target === USDC_BASE, returnData: c.target === USDC_BASE ? returnData : '0x' })) });
    return { body: { jsonrpc: '2.0', id, result } };
  });
  const { value } = await b.call('portfolio', { address: ME, chains: [1, 8453] });
  assert.deepEqual(value.failed, [1]);
  assert.deepEqual(value.assets.map((a) => [a.symbol, a.amount]), [['ETH', '1'], ['USDC', '7']]);
});

test('never passes off a partial balance as the whole one', async () => {
  const ask = async (broken) => {
    let tries = 0;
    const b = boot((r) => {
      if (r.url.includes(broken)) { tries += 1; return { status: 503, body: 'busy' }; }
      if (r.url.includes('tokens.uniswap')) return { body: { tokens: [] } };
      if (r.url.includes('llama.fi')) return { body: { coins: { 'coingecko:ethereum': { price: 3000, confidence: 0.99 } } } };
      const { method, params, id } = JSON.parse(r.body ?? '{}');
      if (method === 'eth_getBalance') return { body: { jsonrpc: '2.0', id, result: '0xde0b6b3a7640000' } };
      if (broken === 'multicall') return { body: { jsonrpc: '2.0', id, error: { code: -32005, message: 'rate limited' } } };
      const calls = decodeFunctionData({ abi: multicall3Abi, data: params[0].data }).args[0];
      const result = encodeFunctionResult({ abi: multicall3Abi, functionName: 'aggregate3', result: calls.map(() => ({ success: false, returnData: '0x' })) });
      return { body: { jsonrpc: '2.0', id, result } };
    });
    return { ...(await b.call('portfolio', { address: ME, chains: [8453] })).value, tries };
  };
  const whole = await ask('nothing');
  assert.deepEqual([whole.isPartial, whole.failed, whole.assets.length], [false, [], 1]);
  const unpriced = await ask('/prices/');
  assert.deepEqual([unpriced.isPartial, unpriced.assets[0].value, unpriced.tries], [true, null, 2]);
  assert.equal((await ask('tokens.uniswap')).isPartial, true);
  // Balances that never arrived count as "didn't answer", not as nothing held.
  assert.deepEqual((await ask('multicall')).failed, [8453]);
});

test('one malformed junk token never spoils the rest', async () => {
  const junk = (address_hash, name, symbol, icon_url) => ({ token: { address_hash, name, symbol, icon_url, decimals: '18', reputation: 'ok' } });
  const items = [
    junk('0x00000000000000000000000000000000000000a1', `${'x'.repeat(39)}🚀 free`, `${'y'.repeat(15)}🎁`, 'https://[bad'),
    junk('0x00000000000000000000000000000000000000a2', 'broken \ud83d name', 'back\\\\ud83d', 'https://ok.example/a.png?x=1'),
  ];
  const b = boot((r) => {
    if (r.url.includes('/tokens?')) return { body: { items } };
    if (!r.body) return { status: 500, body: '{}' };
    const body = JSON.parse(r.body);
    if (body.method === 'eth_getBalance') return { body: { jsonrpc: '2.0', id: body.id, result: '0x1' } };
    const calls = decodeFunctionData({ abi: multicall3Abi, data: body.params[0].data }).args[0];
    const result = encodeFunctionResult({ abi: multicall3Abi, functionName: 'aggregate3', result: calls.map(() => ({ success: true, returnData: toHex(1n, { size: 32 }) })) });
    return { body: { jsonrpc: '2.0', id: body.id, result } };
  });
  b.context.Signer.call(0, 'configure', '{"indexerKey":"k"}');
  const { value } = await b.call('portfolio', { address: ME, chains: [1] });
  const found = value.assets.filter((a) => /00a[12]$/i.test(a.address ?? ''));
  assert.equal(found.length, 2);
  for (const a of value.assets) assert.ok(a.name.isWellFormed() && a.symbol.isWellFormed(), a.name);
  assert.deepEqual(found.map((a) => a.icon).sort(), ['https://ok.example/a.png?x=1', null].sort());
  assert.ok(found.some((a) => a.symbol.startsWith('back\\\\ud83d')), 'text that only looks like a broken emoji is left alone');
});

test('history uses the key straight away, and the open server when that fails', async () => {
  const down = new Set();
  const b = boot(({ url }) => (down.has(new URL(url).host) ? { status: 429, body: '{}' } : { body: { items: [], next_page_params: null } }));
  b.context.Signer.call(0, 'configure', '{"indexerKey":"k"}');
  const first = await b.call('history', { address: ME, chains: [1, 10] });
  assert.deepEqual([...first.value.unavailable, ...first.value.failed], []);
  assert.ok(b.requests.every((r) => r.url.startsWith('https://api.blockscout.com/') && r.headers.Authorization === 'Bearer k'));
  down.add('api.blockscout.com');
  const second = await b.call('history', { address: ME, chains: [1, 10] });
  assert.deepEqual([...second.value.failed], [1]);
  assert.ok(b.requests.filter((r) => !r.url.includes('api.blockscout.com')).every((r) => !r.headers.Authorization), 'the key only goes to its own host');
});

test('previews what a transaction would really move, and says who vouches for each token', async () => {
  const pad = (a) => `0x${a.slice(2).toLowerCase().padStart(64, '0')}`;
  const word = (v) => toHex(v, { size: 32 });
  const ETHER = '0xeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee';
  const TRANSFER = '0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef';
  const APPROVAL = '0x8c5be1e5ebec7d5bd14f71427d1e84f3dd0314c0f7b2291e5b200ac8c7c3b925';
  let status = '0x1';
  const base = chain();
  const web = (request) => {
    const body = JSON.parse(request.body ?? '{}');
    if (body.method !== 'eth_simulateV1') return base(request);
    assert.equal(body.params[0].blockStateCalls[0].calls[0].from, ME);
    const logs = [
      { address: ETHER, topics: [TRANSFER, pad(ME), pad(SPENDER)], data: word(10n ** 16n) },
      { address: ETHER, topics: [TRANSFER, pad(SPENDER), pad(ME)], data: word(10n ** 15n) }, // change handed back
      { address: USDC_BASE, topics: [TRANSFER, pad(SPENDER), pad(ME)], data: word(25_000_000n) },
      { address: OTHER, topics: [TRANSFER, pad(SPENDER), pad(ME)], data: word(7_000_000n) }, // calls itself USDC, isn't
      { address: OTHER, topics: [TRANSFER, pad(SPENDER), pad(ME), word(12n)], data: '0x' },
      { address: USDC_BASE, topics: [TRANSFER, pad(SPENDER), pad(OTHER)], data: word(1n) }, // nothing to do with us
      { address: USDC_BASE, topics: [APPROVAL, pad(ME), pad(SPENDER)], data: word(2n ** 256n - 1n) },
      { address: OTHER, topics: [TRANSFER], data: '0x' },
    ];
    return { body: { result: [{ calls: [{ status, logs }] }] } };
  };
  const b = boot(web);
  const { value } = await b.call('simulate', { json: tx(), wallet: ME });
  assert.equal(value.succeeds, true);
  assert.deepEqual(value.sent.map((c) => [c.symbol, c.amount, c.isKnown]), [['ETH', '0.009', true]]);
  assert.deepEqual(value.received.map((c) => [c.amount, c.tokenId, c.isKnown]), [['25', null, true], ['7', null, false], ['1', '12', false]]);
  assert.deepEqual(value.permissions.map((p) => [p.symbol, p.amount, p.spender]), [['USDC', null, SPENDER]]);
  status = '0x0';
  assert.equal((await b.call('simulate', { json: tx(), wallet: ME })).value.succeeds, false);
  assert.equal((await boot().call('simulate', { json: tx(), wallet: ME })).error.code, 'NETWORK');
});

test('a web page can read the network through us, but never sign or send', async () => {
  const b = boot(chain());
  const read = async (method, params = []) => JSON.parse((await b.call('read', { chainId: 8453, method, params: JSON.stringify(params) })).value.reply);
  assert.equal((await read('eth_getTransactionCount', [ME, 'latest'])).result, '0x5');
  const before = b.requests.length;
  for (const method of ['eth_sendRawTransaction', 'eth_sign', 'eth_sendTransaction', 'personal_sign', 'debug_traceCall', '']) {
    assert.equal((await read(method)).error.code, 4200);
  }
  assert.equal(b.requests.length, before);
});

test('"max" works out its fee with money moving, because smart wallets charge more for that', async () => {
  const b = boot(chain());
  await b.call('prepareSend', send({ max: true }));
  const asked = b.requests.map((r) => JSON.parse(r.body ?? '{}')).find((r) => r.method === 'eth_estimateGas');
  assert.equal(BigInt(asked.params[0].value), 10n ** 18n / 2n);
});

test("names each network's own coin, and never calls it ETH", async () => {
  for (const [chainId, coin] of [[137, 'POL'], [56, 'BNB'], [43114, 'AVAX'], [100, 'xDAI'], [130, 'ETH'], [59144, 'ETH']]) {
    const b = boot(chain());
    const { value: made } = await b.call('prepareSend', send({ chainId }));
    const r = await review(b, 'transaction', made.json, made.context);
    assert.equal(r.title, `Send 0.5 ${coin}`);
    assert.equal(r.fee.symbol, coin);
    assert.equal(r.messageRows.find((row) => row.label.endsWith(' sent')).label, `${coin} sent`);
    assert.ok(!ids(r).includes('chain'), `${chainId} is recognised`);
    const { error } = await boot(chain({ balance: 1n })).call('prepareSend', send({ chainId }));
    assert.match(error.message, new RegExp(` ${coin} `));
    const { value: wallet } = await b.call('connect');
    const { value: signed } = await b.call('sign', { format: 'transaction', json: made.json, digest: r.digest, wallet, pinDigest: PIN });
    assert.equal(parseTransaction(signed.signature).chainId, chainId);
    assert.equal(await recoverTransactionAddress({ serializedTransaction: signed.signature }), ME);
  }
  const unknown = await review(boot(), 'transaction', tx({ chainId: '777' }));
  assert.ok(!unknown.title.includes('ETH'));
});

test('knows which contract wraps the coin, and that USDC has 18 decimals on BNB Chain', async () => {
  const b = boot();
  const wrap = (chainId, to) => review(b, 'transaction', tx({ chainId, to, data: '0xd0e30db0' }));
  assert.equal((await wrap('137', '0x0d500B1d8E8eF31E21C99d1Db9A6444d3ADf1270')).title, 'Wrap 0.01 POL');
  // Polygon's WETH is an ordinary token, so this isn't a wrap.
  assert.ok(ids(await wrap('137', '0x7ceB23fD6bC0adD59E62ac25578270cFf1b9f619')).includes('unknown'));
  const pay = await review(b, 'transaction', tx({ chainId: '56', to: '0x8AC76a51cc950d9822D68b83fE1Ad97B32Cd580d', value: '0', data: erc20('transfer', [SPENDER, 25n * 10n ** 18n]) }));
  assert.equal(pay.title, 'Send 25 USDC');
  const fake = await review(b, 'transaction', tx({ chainId: '56', to: OTHER, value: '0', data: erc20('transfer', [SPENDER, 1n]) }),
    { hints: [{ chainId: 56, address: OTHER, symbol: 'BNB', decimals: 18 }] });
  assert.ok(ids(fake).includes('impostor'));
});

test("doesn't count Polygon's coin twice, or ask Blockscout about networks it doesn't cover", async () => {
  const node = chain();
  const asked = [];
  const b = boot((r) => {
    if (r.url === 'https://tokens.uniswap.org') {
      return { body: { tokens: [{ chainId: 137, address: '0x0000000000000000000000000000000000001010', symbol: 'MATIC', name: 'Polygon', decimals: 18 }] } };
    }
    const { method, params, id } = JSON.parse(r.body ?? '{}');
    if (method !== 'eth_call') return node(r);
    const { args: [calls] } = decodeFunctionData({ abi: multicall3Abi, data: params[0].data });
    asked.push(...calls.map((c) => c.target.toLowerCase()));
    const result = encodeFunctionResult({ abi: multicall3Abi, functionName: 'aggregate3', result: calls.map(() => ({ success: true, returnData: encodeAbiParameters([{ type: 'uint256' }], [0n]) })) });
    return { body: { jsonrpc: '2.0', id, result } };
  });
  b.context.Signer.call(0, 'configure', '{"indexerKey":"k"}');
  const { value } = await b.call('portfolio', { address: ME, chains: [137] });
  assert.deepEqual(value.assets.map((a) => [a.symbol, a.amount]), [['POL', '1']]);
  assert.ok(asked.length > 0 && !asked.some((a) => a.endsWith('1010')));
  const { value: past } = await b.call('history', { address: ME, chains: [56, 43114, 59144] });
  assert.deepEqual([...past.unavailable].sort((x, y) => x - y), [56, 43114, 59144]);
  assert.ok(!b.requests.some((r) => /blockscout\.com\/(56|43114|59144)\//.test(r.url)));
});

test('a second server steps in when the first refuses, but never overrules the network', async () => {
  const asked = [];
  const refuse = (id) => ({ body: { jsonrpc: '2.0', id, error: { code: -32602, message: 'Archive requests require a personal token.' } } });
  let first = refuse;
  let second = (id) => ({ body: { jsonrpc: '2.0', id, result: null } });
  const b = boot(({ url, body }) => {
    const { id } = JSON.parse(body);
    asked.push(new URL(url).host);
    return url.includes('publicnode') ? first(id) : second(id);
  });
  const hash = `0x${'12'.repeat(32)}`;
  assert.equal((await b.call('receipt', { chainId: 42161, hash })).value.status, 'pending');
  assert.deepEqual(asked, ['arbitrum-one-rpc.publicnode.com', 'arb1.arbitrum.io']);
  second = (id) => ({ body: { jsonrpc: '2.0', id, error: { code: -32000, message: 'already known' } } });
  assert.equal((await b.call('broadcast', { chainId: 42161, raw: '0x02c0' })).value.hash, keccak256('0x02c0'));
  // A real no from the network is final.
  asked.length = 0;
  first = (id) => ({ body: { jsonrpc: '2.0', id, error: { code: -32000, message: 'insufficient funds for gas * price + value' } } });
  assert.equal((await b.call('broadcast', { chainId: 42161, raw: '0x02c0' })).error.code, 'INVALID');
  assert.deepEqual(asked, ['arbitrum-one-rpc.publicnode.com']);
});

test('offers validators enough on Polygon even when the network suggests less', async () => {
  const { value } = await boot(chain()).call('prepareSend', send({ chainId: 137 }));
  assert.equal(JSON.parse(value.json).maxPriorityFeePerGas, '25000000000');
});
