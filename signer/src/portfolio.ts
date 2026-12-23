// What an address holds. Balances come from the chain itself, so they're right even when an indexer is behind.
import { erc20Abi, formatUnits, getAddress, isAddress, type Address } from 'viem';
import { canIndex, clientFor, indexer, networkOf, type Network } from './chains';
import { getJSON } from './net';
import { TOKENS_BY_CHAIN, findToken } from './registry';
import { cut, secureLink, visibleText } from './typed-data';

export interface Asset {
  id: string;
  chainId: number;
  /** null for the network's own coin. */
  address: Address | null;
  symbol: string;
  name: string;
  decimals: number;
  /** Smallest units, exact. */
  raw: string;
  amount: string;
  price: number | null;
  value: number | null;
  /** Percent over the last day. */
  change: number | null;
  icon: string | null;
  /** On a curated list, or added by hand. Everything else is kept apart, because anyone can send anyone a token. */
  isListed: boolean;
}

interface Known { address: Address; symbol: string; name: string; decimals: number; icon: string | null; isListed: boolean }

const clean = (s: unknown, max: number) => cut(visibleText(String(s ?? '')).trim(), max);

/** Contracts that stand for a network's own coin. Counting them would show the same money twice. */
const COIN_ALIASES = new Set(['0x0000000000000000000000000000000000001010', '0xeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee']);

let list: Promise<Map<number, Known[]> | null> | null = null;

/** Uniswap's maintained token list, or null if it can't be reached. We still know the main tokens then. */
function tokenList(): Promise<Map<number, Known[]> | null> {
  return (list ??= getJSON('https://tokens.uniswap.org', undefined, 6).then((data) => {
    const chains = new Map<number, Known[]>();
    for (const t of data.tokens ?? []) {
      if (COIN_ALIASES.has(String(t.address).toLowerCase())) continue;
      if (!isAddress(t.address, { strict: false }) || !Number.isInteger(t.decimals) || t.decimals < 0 || t.decimals > 36) continue;
      const known: Known = {
        address: getAddress(t.address), symbol: clean(t.symbol, 16), name: clean(t.name, 40),
        decimals: t.decimals, icon: secureLink(t.logoURI), isListed: true,
      };
      chains.set(t.chainId, [...(chains.get(t.chainId) ?? []), known]);
    }
    return chains;
  }).catch(() => {
    list = null; // try again next time
    return null;
  }));
}

async function candidates(n: Network, owner: Address, added: Address[]): Promise<Known[]> {
  const tokens = new Map<Address, Known>();
  for (const [address, t] of TOKENS_BY_CHAIN(n.id)) {
    tokens.set(address, { address, symbol: t.symbol, name: t.symbol, decimals: t.decimals, icon: null, isListed: true });
  }
  const [listed, indexed, custom] = await Promise.all([
    tokenList(),
    // Only finds extra tokens, so it never holds up the balances for long.
    canIndex(n) ? indexer(n, `/addresses/${owner}/tokens?type=ERC-20`, 5).catch(() => null) : null,
    Promise.all(added.map((a) => describe(n, a).catch(() => null))),
  ]);
  for (const t of listed?.get(n.id) ?? []) {
    const verified = findToken(BigInt(n.id), t.address);
    tokens.set(t.address, verified ? { ...t, ...verified } : t);
  }
  for (const t of custom) if (t) tokens.set(t.address, tokens.get(t.address) ?? t);
  for (const { token: t } of indexed?.items ?? []) {
    if (!isAddress(t?.address_hash ?? '', { strict: false }) || COIN_ALIASES.has(t.address_hash.toLowerCase()) || t.reputation !== 'ok' || t.decimals === null) continue;
    const address = getAddress(t.address_hash);
    const decimals = Number(t.decimals);
    if (tokens.has(address) || !Number.isInteger(decimals) || decimals > 36) continue;
    tokens.set(address, {
      address, symbol: clean(t.symbol, 16) || '?', name: clean(t.name, 40), decimals, icon: secureLink(t.icon_url), isListed: false,
    });
  }
  return [...tokens.values()];
}

/** Reads a token's own description of itself. */
export async function describe(n: Network, address: Address): Promise<Known> {
  const client = clientFor(n);
  const verified = findToken(BigInt(n.id), getAddress(address));
  const [symbol, name, decimals] = await Promise.all([
    client.readContract({ address, abi: erc20Abi, functionName: 'symbol' }),
    client.readContract({ address, abi: erc20Abi, functionName: 'name' }).catch(() => ''),
    client.readContract({ address, abi: erc20Abi, functionName: 'decimals' }),
  ]);
  return {
    address: getAddress(address), symbol: verified?.symbol ?? clean(symbol, 16), name: clean(name, 40) || clean(symbol, 16),
    decimals: Number(decimals), icon: null, isListed: true,
  };
}

const priceKey = (n: Network, address: Address | null) =>
  n.prices === null ? null : address === null ? n.coin.price : `${n.prices}:${address}`;

async function pricesFor(keys: string[]): Promise<{ now: Record<string, any>; day: Record<string, number>; isComplete: boolean }> {
  const now: Record<string, any> = {};
  const day: Record<string, number> = {};
  let isComplete = true;
  const unique = [...new Set(keys)];
  const chunks: string[][] = [];
  for (let i = 0; i < unique.length; i += 60) chunks.push(unique.slice(i, i + 60));
  await Promise.all(chunks.flatMap((chunk) => [
    // Without these the total is wrong, so they get a second go.
    getJSON(`https://coins.llama.fi/prices/current/${chunk.join(',')}`, undefined, 8)
      .catch(() => getJSON(`https://coins.llama.fi/prices/current/${chunk.join(',')}`, undefined, 8))
      .then((r) => Object.assign(now, r.coins)).catch(() => { isComplete = false; }),
    getJSON(`https://coins.llama.fi/percentage/${chunk.join(',')}?period=1d`, undefined, 8).then((r) => Object.assign(day, r.coins)).catch(() => {}),
  ]));
  return { now, day, isComplete };
}

export async function portfolio(args: { address: string; chains: number[]; added?: { chainId: number; address: string }[] }) {
  const owner = getAddress(args.address);
  const failed: number[] = [];
  const held = (await Promise.all(args.chains.map(async (id) => {
    const n = networkOf(id);
    try {
      const added = (args.added ?? []).filter((t) => t.chainId === id).map((t) => getAddress(t.address));
      const tokens = await candidates(n, owner, added);
      const client = clientFor(n);
      const [native, balances] = await Promise.all([
        client.getBalance({ address: owner }),
        client.multicall({
          contracts: tokens.map((t) => ({ address: t.address, abi: erc20Abi, functionName: 'balanceOf', args: [owner] }) as const),
          allowFailure: true, batchSize: 16_384,
        }),
      ]);
      // A token that can't answer holds nothing. A request that never arrived says nothing about any of them.
      const lost = balances.find((b) => b.status === 'failure' && (b.error as any)?.functionName === 'aggregate3');
      if (lost) throw lost.error;
      const pinned = new Set(added);
      return [
        { n, token: { address: null, symbol: n.coin.symbol, name: n.coin.name, decimals: n.coin.decimals, icon: null, isListed: true }, balance: native },
        ...tokens.map((token, i) => ({ n, token, balance: balances[i]?.status === 'success' ? (balances[i]!.result as bigint) : 0n }))
          .filter(({ token, balance }) => balance > 0n || pinned.has(token.address)),
      ];
    } catch {
      failed.push(id);
      return [];
    }
  }))).flat();

  const keys = held.filter((h) => h.token.isListed).map((h) => priceKey(h.n, h.token.address)).filter((k) => k !== null);
  const [{ now, day, isComplete }, listed] = await Promise.all([pricesFor(keys), tokenList()]);
  const assets: Asset[] = held.map(({ n, token, balance }) => {
    const key = token.isListed ? priceKey(n, token.address) : null;
    const quote = key ? now[key] : undefined;
    const price = typeof quote?.price === 'number' && (quote.confidence ?? 1) >= 0.5 ? quote.price : null;
    const amount = formatUnits(balance, token.decimals);
    return {
      id: `${n.id}:${token.address ?? 'native'}`, chainId: n.id, address: token.address, symbol: token.symbol, name: token.name,
      decimals: token.decimals, raw: balance.toString(), amount, price, value: price === null ? null : price * Number(amount),
      change: key && typeof day[key] === 'number' ? day[key]! : null, icon: token.icon,
      isListed: token.isListed,
    };
  });
  assets.sort((a, b) => (b.value ?? -1) - (a.value ?? -1) || a.symbol.localeCompare(b.symbol));
  // Partial means some tokens or prices are missing, so the total may be too low.
  return { assets, failed, isPartial: !isComplete || listed === null };
}

/** Price history for one asset, oldest first. */
export async function chart({ chainId, address, range }: { chainId: number; address: string | null; range: 'day' | 'week' | 'month' | 'year' }) {
  const key = priceKey(networkOf(chainId), address === null ? null : getAddress(address));
  if (!key) return { points: [] };
  const [seconds, span, period] = {
    day: [86_400, 48, '30m'], week: [604_800, 56, '3h'], month: [2_592_000, 60, '12h'], year: [31_536_000, 73, '5d'],
  }[range] as [number, number, string];
  const start = Math.floor(Date.now() / 1000) - seconds;
  const data = await getJSON(`https://coins.llama.fi/chart/${key}?start=${start}&span=${span}&period=${period}&searchWidth=600`);
  return { points: (data.coins?.[key]?.prices ?? []).map((p: any) => ({ time: p.timestamp, price: p.price })) };
}
