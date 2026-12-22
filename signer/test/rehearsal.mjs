// Sends every kind of transaction for real, on private copies of the live networks. Needs anvil:
//   ANVIL=path/to/anvil npm run rehearse [chainId,chainId]
// The shipped bundle does everything: prepare, explain, sign with the pretend card, send, and check that it landed.
import { spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { encodeAbiParameters, encodeFunctionData, erc20Abi, erc721Abi, getAddress, keccak256, parseAbi, parseAbiParameters, parseSignature } from 'viem';
import { generatePrivateKey, privateKeyToAccount } from 'viem/accounts';
import { boot, pinDigest } from './harness.mjs';

const CHAINS = {
  1: ['https://ethereum-rpc.publicnode.com', 'https://eth.drpc.org'], 8453: ['https://base-rpc.publicnode.com', 'https://mainnet.base.org'],
  10: ['https://optimism-rpc.publicnode.com', 'https://mainnet.optimism.io'], 42161: ['https://arbitrum-one-rpc.publicnode.com', 'https://arb1.arbitrum.io/rpc'],
  137: ['https://polygon-bor-rpc.publicnode.com', 'https://polygon.drpc.org'], 56: ['https://bsc-rpc.publicnode.com', 'https://bsc-dataseed.bnbchain.org'],
  43114: ['https://avalanche-c-chain-rpc.publicnode.com', 'https://api.avax.network/ext/bc/C/rpc'], 100: ['https://gnosis-rpc.publicnode.com', 'https://rpc.gnosischain.com'],
  130: ['https://unichain-rpc.publicnode.com', 'https://mainnet.unichain.org'], 59144: ['https://linea-rpc.publicnode.com', 'https://rpc.linea.build'],
};
const post = async (url, body) => (await fetch(url, { method: 'POST', headers: { 'content-type': 'application/json' }, body, signal: AbortSignal.timeout(url.startsWith('http://') ? 60_000 : 20_000) })).text();
const only = process.argv[2]?.split(',').map(Number) ?? Object.keys(CHAINS).map(Number);
const PIN = pinDigest('123456');
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const running = [];
let passed = 0;
const problems = [];

// Its own ports, so two runs can't end up talking to each other's networks.
const PORT = 20_000 + (process.pid % 400) * 100;
const stopAll = () => running.forEach((stop) => stop());
process.on('exit', stopAll);
for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(signal, () => process.exit(1));
process.stdout.on('error', () => process.exit(1));

async function rehearse(chainId, index) {
  // Anvil reads the live network through here, trying the second server when the first refuses.
  const relay = createServer(async (req, res) => {
    let body = '';
    for await (const part of req) body += part;
    // Public servers are pools, and some members lag or forget. Keep asking until one knows.
    let reply = '';
    for (let tries = 0; tries < 8; tries++) {
      reply = await post(CHAINS[chainId][(tries + 1) % 2], body).catch(() => '');
      if (reply.startsWith('{') && !reply.includes('"error"')) break;
      await wait(150);
    }
    if (process.env.VERBOSE === '2') console.log(chainId, 'copy asked', Math.round(performance.now()), body.slice(0, 170), '->', reply.length, reply.slice(0, 60));
    res.end(reply || '{"jsonrpc":"2.0","id":1,"error":{"code":-32000,"message":"down"}}');
  }).listen(PORT + 50 + index);
  const local = `http://127.0.0.1:${PORT + index}`;
  // A few blocks back, so every member of the pool has it.
  const { result: tip } = JSON.parse(await post(`http://127.0.0.1:${PORT + 50 + index}`, '{"jsonrpc":"2.0","id":1,"method":"eth_blockNumber","params":[]}'));
  const anvil = spawn(process.env.ANVIL ?? 'anvil', ['--fork-url', `http://127.0.0.1:${PORT + 50 + index}`, '--fork-block-number', String(Number(tip) - 5), '--port', String(PORT + index), '--silent', '--no-rate-limit'], { stdio: 'ignore' });
  running.push(() => { anvil.kill('SIGKILL'); relay.close(); relay.closeAllConnections(); });
  const rpc = async (method, ...params) => {
    const { result, error } = JSON.parse(await post(local, JSON.stringify({ jsonrpc: '2.0', id: 1, method, params })));
    if (error) throw new Error(`${method}: ${error.message}`);
    return result;
  };
  for (let i = 0; ; i++) { try { await rpc('eth_chainId'); break; } catch (e) { if (i > 60) throw new Error('the copy never started'); await wait(250); } }

  if (Number(await rpc('eth_chainId')) !== chainId) throw new Error('this copy is of another network');
  const key = generatePrivateKey();
  const me = privateKeyToAccount(key).address;
  const friend = privateKeyToAccount(generatePrivateKey()).address;
  const b = boot(async ({ url, method, headers, body }) => {
    if (CHAINS[chainId].includes(url)) {
      const reply = await post(local, body);
      if (process.env.VERBOSE === '2') console.log(chainId, body.slice(0, 160), '->', reply.slice(0, 220));
      return { body: reply };
    }
    const r = await fetch(url, { method, headers, body, signal: AbortSignal.timeout(20_000) });
    return { status: r.status, body: await r.text() };
  });
  b.sim.configure({ key: key.slice(2) });
  const must = async (method, args) => {
    const { value, error } = await b.call(method, args);
    if (error) throw new Error(`${method}: ${error.message}`);
    return value;
  };
  await rpc('anvil_setBalance', me, `0x${(10n ** 19n).toString(16)}`);
  const wallet = await must('connect');
  if (wallet.address !== me) throw new Error('the card has another key');
  const read = async (to, abi, functionName, args) => BigInt(await rpc('eth_call', { to, data: encodeFunctionData({ abi, functionName, args }) }, 'latest'));
  const units = (token, who) => read(token, erc20Abi, 'balanceOf', [who]);
  const coins = async (who) => BigInt(await rpc('eth_getBalance', who, 'latest'));

  const go = async (name, made, title) => {
    const r = await must('review', { ...made, wallet: me, now: Math.floor(Date.now() / 1000) });
    if (made.context.willFail) throw new Error('the app said it would fail');
    if (title && !title.test(r.title)) throw new Error(`titled "${r.title}"`);
    const { signature } = await must('sign', { format: made.format, json: made.json, digest: r.digest, wallet, pinDigest: PIN });
    if (made.format === 'typedData') return signature;
    const { hash } = await must('broadcast', { chainId, raw: signature });
    const again = await b.call('broadcast', { chainId, raw: signature });
    if (again.error) throw new Error(`sending twice: ${again.error.message}`);
    if (again.value.hash !== hash) throw new Error('sending again gave another hash');
    let status = 'pending';
    for (let i = 0; i < 30 && status === 'pending'; i++) { ({ status } = await must('receipt', { chainId, hash })); if (status === 'pending') await wait(100); }
    if (status !== 'success') throw new Error(`ended ${status}`);
    return hash;
  };
  const step = async (name, work) => {
    const began = Date.now();
    try { await work(); passed++; if (process.env.VERBOSE) console.log(chainId, name, Date.now() - began, 'ms'); } catch (e) { problems.push(`${chainId} ${name}: ${e.message.slice(0, 220)}`); }
  };
  const same = (a, c, what) => { if (a !== c) throw new Error(`${what}: ${a}, not ${c}`); };

  await step('coin', async () => {
    await go('coin', await must('prepareSend', { from: me, to: friend, chainId, token: null, amount: '0.5' }), /^Send 0\.5 /);
    same(await coins(friend), 5n * 10n ** 17n, 'friend got');
  });
  // Ethereum's list is long, and a copy loads it one token at a time, which takes minutes. test/live.mjs reads it for real.
  const { assets } = chainId === 1 ? {} : await must('portfolio', { address: me, chains: [chainId] });
  if (assets && !assets.some((a) => a.address === null && Number(a.amount) > 9)) problems.push(`${chainId} portfolio: the coin isn't there`);
  for (const [token, symbol, decimals] of b.context.Signer.tokens(chainId)) {
    await step(symbol, async () => {
      const all = 100n * 10n ** BigInt(decimals);
      await rpc('anvil_dealERC20', me, token, `0x${all.toString(16)}`);
      same(await units(token, me), all, 'started with');
      await go(symbol, await must('prepareSend', { from: me, to: friend, chainId, token, amount: '1.5' }), new RegExp(`^Send 1\\.5 ${symbol.replace('.', '\\.')}$`));
      const first = await units(token, friend);
      if (first < (all * 149n) / 10_000n) throw new Error(`friend got ${first}`);
      await go(symbol, await must('prepareSend', { from: me, to: friend, chainId, token, amount: '0', max: true }));
      if ((await units(token, me)) > 1n) throw new Error('some was left behind');
    });
  }
  const wrapped = b.context.Signer.wrapped(chainId);
  const ask = (tx) => must('prepareRequest', { chainId, wallet: me, txJSON: JSON.stringify({ from: me, ...tx }) });
  await step('wrap and unwrap', async () => {
    await go('wrap', await ask({ to: wrapped, value: '0x2386f26fc10000', data: '0xd0e30db0' }), /^Wrap 0\.01 /);
    same(await units(wrapped, me), 10n ** 16n, 'wrapped');
    await go('unwrap', await ask({ to: wrapped, data: `0x2e1a7d4d${(10n ** 16n).toString(16).padStart(64, '0')}` }), /^Unwrap 0\.01 /);
    same(await units(wrapped, me), 0n, 'left wrapped');
  });
  await step('approve and revoke', async () => {
    const allow = (v) => ({ to: wrapped, data: encodeFunctionData({ abi: erc20Abi, functionName: 'approve', args: [friend, v] }) });
    await go('approve', await ask(allow(10n ** 18n)));
    same(await read(wrapped, erc20Abi, 'allowance', [me, friend]), 10n ** 18n, 'allowance');
    await go('revoke', await ask(allow(0n)));
    same(await read(wrapped, erc20Abi, 'allowance', [me, friend]), 0n, 'allowance');
  });
  if (chainId === 8453) await step('free USDC permit', async () => {
    const usdc = getAddress('0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913');
    await rpc('anvil_dealERC20', me, usdc, '0x4c4b40');
    const made = await must('prepareFreeUSDC', { from: me, amount: '2.5' });
    const { r, s, yParity } = parseSignature(await go('permit', made, /^Spend up to 2\.5 USDC$/));
    const { message: m } = JSON.parse(made.json);
    // The relay itself is Burner's, so this only proves that USDC accepts the signature.
    await rpc('anvil_impersonateAccount', friend);
    await rpc('eth_sendTransaction', { from: friend, to: usdc, data: encodeFunctionData({
      abi: parseAbi(['function permit(address,address,uint256,uint256,uint8,bytes32,bytes32)']), functionName: 'permit',
      args: [m.owner, m.spender, BigInt(m.value), BigInt(m.deadline), 27 + yParity, r, s],
    }) });
    same(await read(usdc, erc20Abi, 'allowance', [me, m.spender]), 2_500_000n, 'allowance');
  });
  if (chainId === 1) await step('NFT', async () => {
    const [apes, id] = [getAddress('0xBC4CA0EdA7647A8aB7C2061c2E118A18a936f13D'), 1n];
    const owner = getAddress(`0x${(await read(apes, erc721Abi, 'ownerOf', [id])).toString(16).padStart(40, '0')}`);
    await rpc('anvil_impersonateAccount', owner);
    await rpc('anvil_setBalance', owner, '0xde0b6b3a7640000');
    await rpc('eth_sendTransaction', { from: owner, to: apes, data: encodeFunctionData({ abi: erc721Abi, functionName: 'transferFrom', args: [owner, me, id] }) });
    await go('NFT', await must('prepareSend', { from: me, to: friend, chainId, token: apes, amount: '1', nft: { tokenId: '1', standard: 'ERC-721' } }));
    same(await read(apes, erc721Abi, 'ownerOf', [id]), BigInt(friend), 'new owner');
  });
  if (chainId === 1) await step('editions', async () => {
    const cards = getAddress('0x76BE3b62873462d2142405439777e971754E8E77');
    const abi = parseAbi(['function balanceOf(address,uint256) view returns (uint256)']);
    // Nobody hands out ERC-1155s here, so write a balance straight into the contract: _balances[id][owner].
    for (let slot = 0n; slot < 12n; slot++) {
      const inner = keccak256(encodeAbiParameters(parseAbiParameters('uint256, uint256'), [1n, slot]));
      const cell = keccak256(encodeAbiParameters(parseAbiParameters('address, bytes32'), [me, inner]));
      const before = await rpc('eth_getStorageAt', cards, cell, 'latest');
      await rpc('anvil_setStorageAt', cards, cell, `0x${'5'.padStart(64, '0')}`);
      if ((await read(cards, abi, 'balanceOf', [me, 1n])) === 5n) break;
      await rpc('anvil_setStorageAt', cards, cell, before);
    }
    same(await read(cards, abi, 'balanceOf', [me, 1n]), 5n, 'started with');
    await go('editions', await must('prepareSend', { from: me, to: friend, chainId, token: cards, amount: '2', nft: { tokenId: '1', standard: 'ERC-1155' } }));
    same(await read(cards, abi, 'balanceOf', [friend, 1n]), 2n, 'friend got');
    same(await read(cards, abi, 'balanceOf', [me, 1n]), 3n, 'left');
  });
  await step('everything', async () => {
    await go('everything', await must('prepareSend', { from: me, to: friend, chainId, token: null, amount: '0', max: true }));
    if ((await coins(me)) > 10n ** 17n) throw new Error(`left ${await coins(me)}`);
  });
}

await Promise.all(only.map((id, i) => rehearse(id, i).catch((e) => problems.push(`${id}: ${e.message.slice(0, 200)}`))));
console.log(`${passed} worked, ${problems.length} didn't\n${problems.join('\n')}`);
process.exit(problems.length ? 1 : 0);
