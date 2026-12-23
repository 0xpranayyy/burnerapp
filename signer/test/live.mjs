// Runs the shipped bundle against the real networks. Read-only, and not part of `npm test`: npm run live [address]
import { readFileSync } from 'node:fs';
import { boot } from './harness.mjs';

const address = process.argv[2] ?? '0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045';
const list = process.env.TOKEN_LIST; // a local copy of the token list, when the network blocks it
const web = async ({ url, method, headers, body }) => {
  if (list && url === 'https://tokens.uniswap.org') return { body: readFileSync(list, 'utf8') };
  const t = Date.now();
  const r = await fetch(url, { method, headers, body, signal: AbortSignal.timeout(25_000) });
  const text = await r.text();
  if (process.env.VERBOSE) console.log(' ', r.status, Date.now() - t, 'ms', text.length, url.slice(0, 90), (body ?? '').slice(0, 60));
  return { status: r.status, body: text };
};
const { call } = boot(web);
const timed = async (name, method, args, show) => {
  const t = Date.now();
  const { value, error } = await call(method, args);
  console.log(`\n${name}: ${Date.now() - t} ms`, error ? JSON.stringify(error) : '');
  if (value) console.log(show(value));
};
const only = process.env.ONLY?.split(',');
const run = (n, ...a) => (!only || only.includes(n) ? timed(n, ...a) : null);

await run('resolve', 'resolve', { text: 'vitalik.eth' }, JSON.stringify);
await run('basename', 'resolve', { text: 'jesse.base.eth' }, JSON.stringify);
await run('nameOf', 'nameOf', { address }, JSON.stringify);
await run('portfolio', 'portfolio', { address, chains: [1, 8453, 10, 42161, 137, 56, 43114, 100, 130, 59144] }, (v) =>
  `failed ${JSON.stringify(v.failed)}, ${v.assets.length} assets, ${v.assets.filter((a) => !a.isListed).length} unlisted\n`
  + v.assets.filter((a) => a.isListed).slice(0, 40).map((a) => [a.chainId, a.symbol, Number(a.amount).toFixed(4), a.price, a.value?.toFixed(2), a.change?.toFixed(2)].join('\t')).join('\n'));
await run('history', 'history', { address, chains: [10, 8453] }, (v) =>
  `more ${v.hasMore}, unavailable ${v.unavailable}, failed ${v.failed}, ${v.entries.length} entries, ${v.entries.filter((e) => e.isSpam).length} spam\n`
  + v.entries.filter((e) => !e.isSpam).slice(0, 10).map((e) => [new Date(e.time * 1000).toISOString().slice(0, 10), e.kind, e.failed, JSON.stringify(e.sent), JSON.stringify(e.received), e.counterpartyName ?? e.counterparty].join('  ')).join('\n'));
await run('collectibles', 'collectibles', { address, chains: [10] }, (v) =>
  `${v.items.length} items, ${v.items.filter((i) => i.isSpam).length} spam\n` + v.items.filter((i) => !i.isSpam).slice(0, 8).map((i) => [i.name, i.collection, i.standard, i.image?.slice(0, 70)].join(' | ')).join('\n'));
await run('chart', 'chart', { chainId: 1, address: null, range: 'day' }, (v) => `${v.points.length} points`);
const show = (p) => `${p.json}\n${JSON.stringify(p.context)}`;
const to = '0x70997970C51812dc3A010C7d01b50e0d17dc79C8';
await run('sendETH', 'prepareSend', { from: address, to, chainId: 8453, token: null, amount: '0.0001' }, show);
await run('sendMax', 'prepareSend', { from: address, to, chainId: 10, token: null, amount: '0', max: true }, show);
await run('sendUSDT', 'prepareSend', { from: address, to, chainId: 10, token: '0x94b008aA00579c1307B0EF2c499aD98a8ce58e58', amount: '1.5' }, show);
await run('tooMuch', 'prepareSend', { from: address, to, chainId: 10, token: null, amount: '99999' }, show);
await run('freeUSDC', 'prepareFreeUSDC', { from: address, amount: '0.01' }, show);
const all = [[137, 'POL'], [56, 'BNB'], [43114, 'AVAX'], [100, 'xDAI'], [130, 'ETH'], [59144, 'ETH']];
await Promise.all(all.map(async ([chainId, coin]) => {
  const made = await call('prepareSend', { from: address, to, chainId, token: null, amount: '0', max: true });
  const review = made.value && await call('review', { format: 'transaction', json: made.value.json, context: made.value.context, wallet: address, now: Math.floor(Date.now() / 1000) });
  const chart = await call('chart', { chainId, address: null, range: 'day' });
  const preview = made.value && await call('simulate', { json: made.value.json, wallet: address });
  console.log(chainId, coin, '|', made.error?.message ?? review.value?.title, '| fee', review?.value?.fee, '| chart', chart.value?.points.length, '| preview', preview?.error?.message ?? JSON.stringify(preview?.value?.sent));
}));
const bitcoin = 'bc1qar0srrr7xfkvy5l643lydnw9re59gtzzwf5mdq';
await run('bitcoin', 'portfolio', { address: bitcoin, chains: [0] }, JSON.stringify);
await run('bitcoinHistory', 'history', { address: bitcoin, chains: [0] }, (v) =>
  `more ${v.hasMore}, failed ${v.failed}, ${v.entries.length} entries\n${v.entries.slice(0, 4).map((e) => JSON.stringify(e)).join('\n')}`);
await run('bitcoinChart', 'chart', { chainId: 0, address: null, range: 'week' }, (v) => `${v.points.length} points`);
