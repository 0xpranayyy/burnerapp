// Past activity and collectibles, from Blockscout. Anyone can put things here by sending them, so we sort out the junk.
import { formatUnits, getAddress, isAddressEqual, type Address } from 'viem';
import { canIndex, indexer, networkOf, type Network } from './chains';
import { findToken, isTokenSymbol } from './registry';
import { cut, secureLink, visibleText } from './typed-data';

export interface Moved { symbol: string; amount: string; tokenId: string | null; address: Address | null }
export interface Entry {
  id: string;
  chainId: number;
  hash: string;
  time: number;
  kind: 'sent' | 'received' | 'swapped' | 'minted' | 'approved' | 'contract';
  failed: boolean;
  sent: Moved[];
  received: Moved[];
  counterparty: Address | null;
  counterpartyName: string | null;
  /** Only when this address paid it. */
  fee: string | null;
  isSpam: boolean;
  url: string;
}

const clean = (s: unknown, max: number) => cut(visibleText(String(s ?? '')).trim(), max);
const LURE = /https?:|www\.|\.(com|org|net|io|xyz|app|gift|live|site|top|vip|claims?)\b|claim|airdrop|reward|voucher|visit |t\.me|bonus|\$\s?\d{3}/i;
export const looksLikeBait = (...names: unknown[]) => names.some((n) => LURE.test(String(n ?? '')));

interface Feed { transactions: Map<string, any>; transfers: Map<string, any>; next: { tx: any; transfers: any }; started: boolean }
const feeds = new Map<string, Feed>();

const query = (params: any) => (params ? Object.entries(params).map(([k, v]) => `&${k}=${encodeURIComponent(String(v))}`).join('') : '');

async function loadPage(n: Network, owner: Address, feed: Feed) {
  const first = !feed.started;
  const [tx, transfers] = await Promise.all([
    first || feed.next.tx ? indexer(n, `/addresses/${owner}/transactions?${query(feed.next.tx).slice(1)}`) : null,
    first || feed.next.transfers
      ? indexer(n, `/addresses/${owner}/token-transfers?type=ERC-20%2CERC-721%2CERC-1155${query(feed.next.transfers)}`) : null,
  ]);
  for (const t of tx?.items ?? []) feed.transactions.set(t.hash, t);
  for (const t of transfers?.items ?? []) feed.transfers.set(`${t.transaction_hash}:${t.log_index}:${t.total?.token_id ?? ''}`, t);
  feed.next = { tx: tx?.next_page_params ?? null, transfers: transfers?.next_page_params ?? null };
  feed.started = true;
}

const same = (a: string | undefined, b: Address) => !!a && isAddressEqual(a as Address, b);

function build(n: Network, owner: Address, feed: Feed): Entry[] {
  const groups = new Map<string, any[]>();
  for (const t of feed.transfers.values()) groups.set(t.transaction_hash, [...(groups.get(t.transaction_hash) ?? []), t]);
  const hashes = new Set([...feed.transactions.keys(), ...groups.keys()]);
  const entries: Entry[] = [];

  for (const hash of hashes) {
    const tx = feed.transactions.get(hash);
    const transfers = groups.get(hash) ?? [];
    const isMine = same(tx?.from?.hash, owner);
    const failed = tx ? tx.status === 'error' : false;
    const sums = new Map<string, { t: any; net: bigint }>();
    for (const t of transfers) {
      const key = `${t.token.address_hash}:${t.total?.token_id ?? ''}`;
      const amount = t.total?.token_id != null ? BigInt(t.total.value ?? '1') : BigInt(t.total?.value ?? '0');
      const entry = sums.get(key) ?? { t, net: 0n };
      if (same(t.to?.hash, owner)) entry.net += amount;
      if (same(t.from?.hash, owner)) entry.net -= amount;
      sums.set(key, entry);
    }
    const sent: Moved[] = [];
    const received: Moved[] = [];
    let isBait = false;
    for (const { t, net } of sums.values()) {
      if (net === 0n) continue;
      const address = getAddress(t.token.address_hash);
      const known = findToken(BigInt(n.id), address);
      const size = net < 0n ? -net : net;
      const tokenId = t.total?.token_id ?? null;
      const decimals = Number(t.total?.decimals ?? t.token.decimals ?? 0);
      const symbol = known?.symbol ?? (clean(t.token.symbol || t.token.name, 16) || '?');
      if (!known && (t.token.reputation !== 'ok' || looksLikeBait(t.token.name, t.token.symbol)
        || isTokenSymbol(n.id, symbol) || (t.token.exchange_rate === null && t.token.type === 'ERC-20'))) isBait = true;
      // Dust sent from look-alike addresses, hoping you'll copy the wrong one.
      const worth = t.token.exchange_rate === null ? null : Number(formatUnits(size, decimals)) * Number(t.token.exchange_rate);
      if (t.token.type === 'ERC-20' && worth !== null && worth < 0.01) isBait = true;
      (net < 0n ? sent : received).push({ symbol, amount: tokenId === null ? formatUnits(size, decimals) : size.toString(), tokenId, address });
    }
    const value = BigInt(tx?.value ?? '0');
    if (value > 0n && !failed) {
      const moved: Moved = { symbol: n.coin.symbol, amount: formatUnits(value, 18), tokenId: null, address: null };
      if (isMine && !same(tx.to?.hash, owner)) sent.push(moved);
      else if (!isMine && same(tx.to?.hash, owner)) {
        received.push(moved);
        if (Number(moved.amount) * Number(tx.exchange_rate ?? 0) < 0.01 && n.prices) isBait = true;
      }
    }
    // Someone else's transaction that moved nothing of yours: a zero-value transfer dressed up as yours.
    if (!isMine && sent.length === 0 && received.length === 0) continue;

    const isMint = received.length > 0 && transfers.some((t) => t.type === 'token_minting');
    // A collectible that minted itself into your wallet without you asking.
    if (isMint && !isMine && received.every((m) => m.tokenId !== null)) isBait = true;
    const kind: Entry['kind'] = sent.length && received.length ? 'swapped'
      : sent.length ? 'sent'
      : received.length ? (isMint ? 'minted' : 'received')
      : tx?.method === 'approve' ? 'approved' : 'contract';
    const transfer = transfers.find((t) => same(sent.length ? t.from?.hash : t.to?.hash, owner));
    const other = kind === 'sent' && transfer ? transfer.to
      : kind === 'received' && transfer ? transfer.from
      : isMine ? tx?.to : tx?.from ?? transfer?.from;
    entries.push({
      id: `${n.id}:${hash}`, chainId: n.id, hash, time: Math.floor(Date.parse(tx?.timestamp ?? transfers[0].timestamp) / 1000),
      kind, failed, sent, received,
      counterparty: other?.hash ? getAddress(other.hash) : null,
      counterpartyName: clean(other?.ens_domain_name ?? (other?.is_verified ? other?.name : null), 40) || null,
      fee: isMine && tx?.fee?.value ? formatUnits(BigInt(tx.fee.value), 18) : null,
      isSpam: isBait && !isMine,
      url: `${n.explorer}/tx/${hash}`,
    });
  }
  return entries;
}

/** Everything loaded so far, newest first. `more` fetches the next page for each network. */
export async function history({ address, chains, more = false }: { address: string; chains: number[]; more?: boolean }) {
  const owner = getAddress(address);
  const failed: number[] = [];
  const unavailable: number[] = [];
  const loaded: Entry[] = [];
  let hasMore = false;
  await Promise.all(chains.map(async (id) => {
    const n = networkOf(id);
    if (!canIndex(n)) return void unavailable.push(id);
    const key = `${id}:${owner}`;
    let feed = feeds.get(key);
    try {
      if (!feed || !more) {
        const fresh: Feed = { transactions: new Map(), transfers: new Map(), next: { tx: null, transfers: null }, started: false };
        await loadPage(n, owner, fresh);
        feeds.set(key, (feed = fresh));
      } else if (feed.next.tx || feed.next.transfers) {
        await loadPage(n, owner, feed);
      }
    } catch {
      failed.push(id);
    }
    if (feed) {
      loaded.push(...build(n, owner, feed));
      hasMore ||= !!(feed.next.tx || feed.next.transfers);
    }
  }));
  return { entries: loaded.sort((a, b) => b.time - a.time), hasMore, failed, unavailable };
}

export interface Collectible {
  id: string; chainId: number; contract: Address; tokenId: string; standard: string; name: string; collection: string;
  description: string | null; image: string | null; amount: string; traits: { name: string; value: string }[]; isSpam: boolean;
}

/** ipfs:// and friends, through a public gateway. Anything that isn't a secure link is dropped. */
export function mediaURL(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const ipfs = /^ipfs:\/\/(?:ipfs\/)?(.+)$/.exec(raw);
  if (ipfs) return secureLink(encodeURI(`https://ipfs.io/ipfs/${ipfs[1]}`));
  const arweave = /^ar:\/\/(.+)$/.exec(raw);
  if (arweave) return secureLink(`https://arweave.net/${arweave[1]}`);
  return secureLink(raw);
}

export async function collectibles({ address, chains }: { address: string; chains: number[] }) {
  const owner = getAddress(address);
  const failed: number[] = [];
  const unavailable: number[] = [];
  const items = (await Promise.all(chains.map(async (id): Promise<Collectible[]> => {
    const n = networkOf(id);
    if (!canIndex(n)) { unavailable.push(id); return []; }
    try {
      const out: any[] = [];
      let next: any = null;
      for (let page = 0; page < 4; page++) {
        const data: any = await indexer(n, `/addresses/${owner}/nft?type=ERC-721%2CERC-1155${query(next)}`);
        out.push(...data.items);
        next = data.next_page_params;
        if (!next) break;
      }
      return out.map((i) => {
        const collection = clean(i.token?.name ?? i.token?.symbol, 60) || 'Collectible';
        const name = clean(i.metadata?.name, 80) || `${collection} #${i.id}`;
        const image = mediaURL(i.image_url) ?? mediaURL(i.metadata?.image) ?? mediaURL(i.media_url);
        return {
          id: `${n.id}:${i.token.address_hash}:${i.id}`, chainId: n.id, contract: getAddress(i.token.address_hash), tokenId: String(i.id),
          standard: i.token_type, name, collection, description: clean(i.metadata?.description, 600) || null, image,
          amount: String(i.value ?? '1'),
          traits: (Array.isArray(i.metadata?.attributes) ? i.metadata.attributes : []).slice(0, 24)
            .filter((t: any) => t && t.trait_type != null && t.value != null)
            .map((t: any) => ({ name: clean(t.trait_type, 40), value: clean(t.value, 60) })),
          // Nothing to look at is almost always an unasked-for airdrop. It's still reachable, under Hidden.
          isSpam: image === null || i.token.reputation !== 'ok' || looksLikeBait(name, collection, i.metadata?.description?.slice?.(0, 200)),
        };
      });
    } catch {
      failed.push(id);
      return [];
    }
  }))).flat();
  return { items, failed, unavailable };
}
