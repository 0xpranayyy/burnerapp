// A dry run: what a transaction would move, as the network sees it right now. Nothing here can sign or send.
import { decodeAbiParameters, formatUnits, getAddress, isAddress, numberToHex, type Address, type Hex } from 'viem';
import { clientFor, networkOf } from './chains';
import { SignerError } from './errors';
import { http } from './net';
import { describe } from './portfolio';
import { findToken } from './registry';
import { parseSubject } from './subject';

/** One thing leaving or arriving. `isKnown` is false when only the token's own contract vouches for its name. */
export interface Change { symbol: string; amount: string; tokenId: string | null; address: Address | null; isKnown: boolean }
export interface Permission { symbol: string; amount: string | null; spender: Address; address: Address; isKnown: boolean }
export interface Preview { succeeds: boolean; sent: Change[]; received: Change[]; permissions: Permission[] }

const TOPIC = {
  transfer: '0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef',
  single: '0xc3d58168c5ae7397731d063d5bbf3d657854427343f4c083240f7aacaa2d0f62',
  batch: '0x4a39dc06d4c0dbc64b70af90fd698a233a518aa5d07e595d983b8c0526c8f7fb',
  approval: '0x8c5be1e5ebec7d5bd14f71427d1e84f3dd0314c0f7b2291e5b200ac8c7c3b925',
  approvalForAll: '0x17307eab39ab6107e8899845ad3d59bd9653f200f220920489ca2b5937696c31',
  deposit: '0xe1fffcc4923d04b559f4d29a8bfc6cda04eb5b0d3c460751c2402c5c5cc9109c',
  withdrawal: '0x7fcf532c15f0a6db0bd6d0e038bea71d30d808c7d98cb3bf7268a95bf5081b65',
};
/** Where nodes report plain ETH moving. No contract can live here, so it can't be faked. */
const ETHER = '0xeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee';
const MOST = 12;

interface Log { address: string; topics: string[]; data: Hex }

export async function simulate({ json, wallet }: { json: string; wallet: string }): Promise<Preview> {
  const subject = parseSubject('transaction', json);
  if (subject.format !== 'transaction' || !isAddress(wallet)) throw new SignerError('INVALID', "That can't be previewed.");
  const { tx } = subject;
  const n = networkOf(tx.chainId);
  const me = getAddress(wallet);
  const { body } = await http(n.rpc, {
    method: 'POST', seconds: 10,
    body: {
      jsonrpc: '2.0', id: 1, method: 'eth_simulateV1', params: [{
        blockStateCalls: [{ calls: [{ from: me, to: tx.to, value: numberToHex(tx.value), data: tx.data, gas: numberToHex(tx.gas) }] }],
        traceTransfers: true, validation: false,
      }, 'latest'],
    },
  });
  let call: any;
  try {
    call = JSON.parse(body).result[0].calls[0];
  } catch {
    throw new SignerError('NETWORK', `${n.chain.name} couldn't preview this.`);
  }
  if (typeof call?.status !== 'string') throw new SignerError('NETWORK', `${n.chain.name} couldn't preview this.`);
  if (call.status !== '0x1') return { succeeds: false, sent: [], received: [], permissions: [] };

  // Net movement per token, so a round trip inside the transaction doesn't show up as two.
  const moved = new Map<string, { address: Address | null; tokenId: bigint | null; net: bigint }>();
  const allowed = new Map<string, { address: Address; spender: Address; amount: bigint | null }>();
  const at = (log: Log, i: number) => getAddress(`0x${log.topics[i]!.slice(26)}`);
  const move = (token: Address | null, tokenId: bigint | null, from: Address | null, to: Address | null, size: bigint) => {
    if (from === to || (from !== me && to !== me)) return;
    const key = `${token}:${tokenId}`;
    const entry = moved.get(key) ?? { address: token, tokenId, net: 0n };
    entry.net += to === me ? size : -size;
    moved.set(key, entry);
  };
  for (const log of (call.logs ?? []) as Log[]) {
    try {
      const [topic] = log.topics;
      const token = log.address.toLowerCase() === ETHER ? null : getAddress(log.address);
      if (topic === TOPIC.transfer && log.topics.length === 3) move(token, null, at(log, 1), at(log, 2), BigInt(log.data));
      else if (topic === TOPIC.transfer && log.topics.length === 4) move(token, BigInt(log.topics[3]!), at(log, 1), at(log, 2), 1n);
      else if (topic === TOPIC.single) {
        const [id, size] = decodeAbiParameters([{ type: 'uint256' }, { type: 'uint256' }], log.data);
        move(token, id, at(log, 2), at(log, 3), size);
      } else if (topic === TOPIC.batch) {
        const [ids, sizes] = decodeAbiParameters([{ type: 'uint256[]' }, { type: 'uint256[]' }], log.data);
        ids.forEach((id, i) => move(token, id, at(log, 2), at(log, 3), sizes[i] ?? 0n));
      } else if (token && findToken(BigInt(n.id), token)?.symbol === 'WETH' && topic === TOPIC.deposit) move(token, null, null, at(log, 1), BigInt(log.data));
      else if (token && findToken(BigInt(n.id), token)?.symbol === 'WETH' && topic === TOPIC.withdrawal) move(token, null, at(log, 1), null, BigInt(log.data));
      else if (token && topic === TOPIC.approval && log.topics.length === 3 && at(log, 1) === me) {
        allowed.set(`${token}:${at(log, 2)}`, { address: token, spender: at(log, 2), amount: BigInt(log.data) });
      } else if (token && topic === TOPIC.approvalForAll && at(log, 1) === me) {
        allowed.set(`${token}:${at(log, 2)}`, { address: token, spender: at(log, 2), amount: BigInt(log.data) === 0n ? 0n : null });
      }
    } catch { /* a log that doesn't follow the standard says nothing we could repeat */ }
  }

  const label = async (address: Address | null, isItem: boolean) => {
    if (!address) return { symbol: 'ETH', decimals: 18, isKnown: true };
    const known = findToken(BigInt(n.id), address);
    if (known) return { ...known, isKnown: true };
    if (isItem) {
      const name = await clientFor(n).readContract({ address, abi: NAME, functionName: 'name' }).catch(() => 'Collectible');
      return { symbol: name.replace(/[^\p{L}\p{N} .'&-]/gu, '').trim().slice(0, 28) || 'Collectible', decimals: 0, isKnown: false };
    }
    const found = await describe(n, address).catch(() => null);
    return { symbol: found?.symbol ?? 'Unknown token', decimals: found?.decimals ?? 0, isKnown: false };
  };
  const changes = await Promise.all([...moved.values()].filter((m) => m.net !== 0n).slice(0, MOST).map(async (m) => {
    const { symbol, decimals, isKnown } = await label(m.address, m.tokenId !== null);
    const size = m.net < 0n ? -m.net : m.net;
    return { isOut: m.net < 0n, change: { symbol, amount: formatUnits(size, decimals), tokenId: m.tokenId?.toString() ?? null, address: m.address, isKnown } };
  }));
  const permissions = await Promise.all([...allowed.values()].filter((a) => a.amount !== 0n).slice(0, MOST).map(async (a) => {
    const { symbol, decimals, isKnown } = await label(a.address, a.amount === null);
    // Half the range is as good as endless, and nobody holds that much.
    const amount = a.amount === null || a.amount >= 1n << 159n ? null : formatUnits(a.amount, decimals);
    return { symbol, amount, spender: a.spender, address: a.address, isKnown };
  }));
  return {
    succeeds: true,
    sent: changes.filter((c) => c.isOut).map((c) => c.change),
    received: changes.filter((c) => !c.isOut).map((c) => c.change),
    permissions,
  };
}

const NAME = [{ type: 'function', name: 'name', inputs: [], outputs: [{ type: 'string' }], stateMutability: 'view' }] as const;

/** What a web page may ask the network through us. Reading only: anything that signs or sends goes through a review. */
const READS = new Set([
  'eth_blockNumber', 'eth_call', 'eth_estimateGas', 'eth_feeHistory', 'eth_gasPrice', 'eth_getBalance', 'eth_getBlockByHash',
  'eth_getBlockByNumber', 'eth_getCode', 'eth_getLogs', 'eth_getStorageAt', 'eth_getTransactionByHash', 'eth_getTransactionCount',
  'eth_getTransactionReceipt', 'eth_maxPriorityFeePerGas', 'eth_syncing',
]);

/** Passes a page's question to the network and the answer back, errors included, because pages read those too. */
export async function read({ chainId, method, params }: { chainId: number; method: string; params: string }): Promise<{ reply: string }> {
  if (!READS.has(method)) return { reply: JSON.stringify({ error: { code: 4200, message: `Matchhead doesn't support ${method}.` } }) };
  const { status, body } = await http(networkOf(chainId).rpc, { method: 'POST', body: { jsonrpc: '2.0', id: 1, method, params: JSON.parse(params) } });
  try {
    const { result, error } = JSON.parse(body);
    return { reply: JSON.stringify(error ? { error } : { result: result ?? null }) };
  } catch {
    return { reply: JSON.stringify({ error: { code: -32603, message: `The network answered ${status}.` } }) };
  }
}
