import assert from 'node:assert/strict';
import test from 'node:test';
import { NOW, ME, boot, permit, pinDigest } from './harness.mjs';

const MINE = 'bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu';
const THEM = 'bc1qar0srrr7xfkvy5l643lydnw9re59gtzzwf5mdq';
const BITCOIN_CARD = Buffer.from('brnrbtca25b.orange').toString('hex');

test('knows a good Bitcoin address from a bad one', async () => {
  const { call } = boot();
  const good = {
    // From BIP 84, BIP 173 and BIP 350.
    [MINE]: MINE,
    'BC1QW508D6QEJXTDG4Y5R3ZARVARY0C5XW7KV8F3T4': 'bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4',
    'bc1p0xlxvlhemja6c4dqv22uapctqupfhlxm9h8z3k2e72q4k9hcz7vqzk5jj0': 'bc1p0xlxvlhemja6c4dqv22uapctqupfhlxm9h8z3k2e72q4k9hcz7vqzk5jj0',
    [` bitcoin:${MINE}?amount=0.1&label=x `]: MINE,
  };
  for (const [text, address] of Object.entries(good)) assert.equal((await call('follow', { text })).value?.address, address, text);
  const bad = [
    MINE.replace('8te4', '8te5'), MINE.slice(0, -1), `${MINE}q`, 'bc1', 'bc1q',
    'BC1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu', // mixed capitals
    'bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kemeawh', // version 0 with the newer checksum
    'bc1p38j9r5y49hruaue7wxjce0updqjuyyx0kh56v8s25huc6995vvpql3jow4', // a letter that isn't allowed
    'bitcoin:1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa', // an older kind we don't read yet
  ];
  for (const text of bad) assert.equal((await call('follow', { text })).error?.code, 'INVALID', text);
  // And it's never someone to send Ethereum tokens to.
  assert.equal((await call('resolve', { text: MINE })).error?.code, 'INVALID');
});

test('a Bitcoin Burner opens its Bitcoin address, and every other card its usual one', async () => {
  const h = boot();
  assert.equal((await h.call('connect')).value.address, ME);
  // The public key of private key 1, whose address is in BIP 173.
  h.sim.configure({ latch: BITCOIN_CARD, key: '1'.padStart(64, '0') });
  const { value } = await h.call('connect');
  assert.equal(value.address, 'bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4');
  // One made after our copy of libBurner.
  h.sim.configure({ latch: Buffer.from('brnrbtcz99z.new').toString('hex') });
  assert.equal((await h.call('connect')).value.address, value.address);
  // With no mark, the theme decides. "q" is libBurner's Bitcoin one.
  h.sim.configure({ latch: null, graffiti: 'RW1iZXI=q000' });
  assert.equal((await h.call('connect')).value.address, value.address);
  // An Ethereum card dressed as a Bitcoin one is still an Ethereum card.
  h.sim.configure({ latch: Buffer.from('brnr128a24s.sapphire').toString('hex') });
  assert.match((await h.call('connect')).value.address, /^0x/);
  assert.equal((await h.call('health', { wallet: value })).value.problem, null);
});

test('a Bitcoin Burner never signs an Ethereum request', async () => {
  const h = boot();
  const json = JSON.stringify(permit());
  const { value: review } = await h.call('review', { json, wallet: ME, now: NOW });
  h.sim.configure({ latch: BITCOIN_CARD });
  const { value: wallet } = await h.call('connect');
  h.sent.length = 0;
  const { error } = await h.call('sign', { json, digest: review.digest, wallet, pinDigest: pinDigest('123456') });
  assert.equal(error.code, 'INVALID');
  assert.equal(h.sent.length, 0);
});

const out = (address, value) => ({ scriptpubkey_address: address, value });
const id = (n) => n.toString(16).padStart(64, '0');
const tx = (n, vin, vout, fee = 0, time = NOW - n * 60) => ({
  txid: id(n), fee, vin: vin.map((prevout) => ({ prevout })), vout, status: time ? { confirmed: true, block_time: time } : { confirmed: false },
});
const stats = (chain, mempool = [0, 0]) => ({
  address: MINE, chain_stats: { funded_txo_sum: chain[0], spent_txo_sum: chain[1] }, mempool_stats: { funded_txo_sum: mempool[0], spent_txo_sum: mempool[1] },
});
const web = (answers, asked = []) => ({ url }) => {
  asked.push(url);
  if (url.includes('/prices/')) return { body: { coins: { 'coingecko:bitcoin': { price: 50_000, confidence: 0.99 } } } };
  if (url.includes('/percentage/')) return { body: { coins: { 'coingecko:bitcoin': -1.5 } } };
  const { host, pathname } = new URL(url);
  const answer = answers[host]?.[pathname.replace('/api', '')];
  return answer ? { body: answer } : { status: 503, body: 'busy' };
};
const path = `/address/${MINE}`;

test('counts what has arrived, less what is on its way out', async () => {
  const balance = async (reply) => (await boot(web({ 'mempool.space': { [path]: reply } })).call('portfolio', { address: MINE, chains: [0] })).value;
  const { assets: [btc], failed } = await balance(stats([150_000_001, 50_000_000]));
  assert.deepEqual([btc.symbol, btc.amount, btc.raw, Math.round(btc.value), btc.change, failed.length], ['BTC', '1.00000001', '100000001', 50_000, -1.5, 0]);
  assert.equal((await balance(stats([100, 0], [900, 0]))).assets[0].raw, '100', "not ours until it's in a block");
  assert.equal((await balance(stats([1000, 0], [400, 1000]))).assets[0].raw, '400', 'spent, with change coming back');
  // Someone else's balance, or nonsense, is worse than none.
  for (const reply of [{ ...stats([5, 0]), address: THEM }, stats([5, 10]), stats([-1, 0]), stats(['5', 0]), {}]) {
    assert.deepEqual(await balance(reply), { assets: [], failed: [0] });
  }
});

test('asks a second server when the first is down', async () => {
  const asked = [];
  const { value } = await boot(web({ 'blockstream.info': { [path]: stats([7, 0]) } }, asked)).call('portfolio', { address: MINE, chains: [0] });
  assert.equal(value.assets[0].raw, '7');
  assert.deepEqual(asked.filter((u) => u.includes(MINE)).map((u) => new URL(u).host), ['mempool.space', 'blockstream.info']);
});

test('tells sent from received, with the fee and the other side', async () => {
  const page = [
    tx(0, [out(THEM, 9000)], [out(MINE, 8000)], 1000, 0),
    tx(1, [out(MINE, 100_000)], [out(THEM, 60_000), out(MINE, 39_000)], 1000),
    tx(2, [out(THEM, 70_000)], [out(MINE, 50_000), out(THEM, 19_000)], 1000),
    tx(3, [out(THEM, 5000)], [out(MINE, 546)], 100),
    tx(4, [out(MINE, 5000)], [out(MINE, 4500)], 500),
    { txid: '"><script>', vin: [], vout: [], status: {} },
  ];
  const { value } = await boot(web({ 'mempool.space': { [`${path}/txs`]: page } })).call('history', { address: MINE, chains: [0] });
  const seen = Object.fromEntries(value.entries.map((e) => [parseInt(e.hash, 16), e]));
  assert.equal(value.entries.length, 5);
  assert.deepEqual([seen[0].isPending, seen[0].kind, seen[1].isPending], [true, 'received', false]);
  assert.deepEqual([seen[1].kind, seen[1].sent[0].amount, seen[1].fee, seen[1].counterparty], ['sent', '0.0006', '0.00001', THEM]);
  assert.deepEqual([seen[2].kind, seen[2].received[0].amount, seen[2].fee, seen[2].counterparty], ['received', '0.0005', null, THEM]);
  assert.deepEqual([seen[2].isSpam, seen[3].isSpam, seen[1].isSpam], [false, true, false]);
  assert.deepEqual([seen[4].sent, seen[4].fee], [[], '0.000005'], 'moved to yourself: only the fee left');
  assert.equal(value.hasMore, false);
});

test('loads older activity a page at a time', async () => {
  const page = (from, count) => Array.from({ length: count }, (_, i) => tx(from + i, [out(THEM, 9000)], [out(MINE, 8000)]));
  const b = boot(web({ 'mempool.space': { [`${path}/txs`]: page(1, 25), [`${path}/txs/chain/${id(25)}`]: page(26, 3) } }));
  const first = (await b.call('history', { address: MINE, chains: [0] })).value;
  assert.deepEqual([first.entries.length, first.hasMore], [25, true]);
  const second = (await b.call('history', { address: MINE, chains: [0], more: true })).value;
  assert.deepEqual([second.entries.length, second.hasMore, second.failed.length], [28, false, 0]);
});
