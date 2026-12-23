// Bitcoin: the address on a Bitcoin Burner, what it holds and what has happened to it. Nothing here can spend.
import { bech32, bech32m } from '@scure/base';
import { ripemd160 } from '@noble/hashes/ripemd160';
import { sha256 } from '@noble/hashes/sha2';
import { formatUnits } from 'viem';
import { SignerError } from './errors';
import { getJSON } from './net';

/** Stands in for a chain ID, which Bitcoin doesn't have. No EVM network can be 0. */
export const BITCOIN = 0;
export const BITCOIN_PRICE = 'coingecko:bitcoin';

/** Esplora servers: the same questions and answers from two operators. */
const SERVERS = ['https://mempool.space/api', 'https://blockstream.info/api'];
/** Smaller than this is usually someone tagging addresses to follow them around. */
const DUST = 1000n;

export const isBitcoinAddress = (text: unknown): text is string => typeof text === 'string' && /^bc1/i.test(text);

/** The native SegWit address (P2WPKH) of a compressed public key. */
export function addressOf(publicKey: string): string {
  if (!/^0[23][0-9a-f]{64}$/i.test(publicKey)) throw new SignerError('UNEXPECTED', 'Not a compressed public key.');
  const bytes = Uint8Array.from(publicKey.match(/../g)!, (b) => parseInt(b, 16));
  return bech32.encode('bc', [0, ...bech32.toWords(ripemd160(sha256(bytes)))]);
}

/** Checks every character of a bc1 address (BIP 173 and 350) and returns it the usual way round, in small letters. */
export function parseBitcoinAddress(text: string): string {
  const input = text.trim().replace(/^bitcoin:/i, '').replace(/\?.*$/s, '');
  const typo = new SignerError('INVALID', 'That address has a typo in it, or part of it is missing. Copy it again.');
  if (!isBitcoinAddress(input)) throw new SignerError('INVALID', 'Only Bitcoin addresses that start with bc1 work here.');
  // Version 0 and later versions use different checksums, and each must have its own.
  const version = input[3]?.toLowerCase() === 'q' ? 0 : 1;
  const coder = version === 0 ? bech32 : bech32m;
  let words: number[];
  let program: Uint8Array;
  try {
    ({ words } = coder.decode(input as `${string}1${string}`, 90));
    program = coder.fromWords(words.slice(1));
  } catch {
    throw typo;
  }
  if (version === 0 ? ![20, 32].includes(program.length) : words[0]! < 1 || words[0]! > 16 || program.length < 2 || program.length > 40) throw typo;
  return input.toLowerCase();
}

async function ask(path: string): Promise<any> {
  try {
    return await getJSON(SERVERS[0] + path, undefined, 10);
  } catch {
    return getJSON(SERVERS[1] + path, undefined, 15);
  }
}

const btc = (sats: bigint) => formatUnits(sats, 8);
const unreadable = () => new SignerError('NETWORK', 'The Bitcoin server sent something unreadable.');
function sats(value: unknown): bigint {
  if (typeof value !== 'number' || !Number.isSafeInteger(value) || value < 0) throw unreadable();
  return BigInt(value);
}

/** Same shape as `portfolio`, with one asset in it. */
export async function bitcoinPortfolio({ address }: { address: string }) {
  const owner = parseBitcoinAddress(address);
  const quote = Promise.all([
    getJSON(`https://coins.llama.fi/prices/current/${BITCOIN_PRICE}`, undefined, 8).catch(() => null),
    getJSON(`https://coins.llama.fi/percentage/${BITCOIN_PRICE}?period=1d`, undefined, 8).catch(() => null),
  ]);
  let held: bigint;
  try {
    const { address: about, chain_stats: chain, mempool_stats: waiting } = await ask(`/address/${owner}`);
    if (about !== owner) throw unreadable();
    const settled = sats(chain?.funded_txo_sum) - sats(chain?.spent_txo_sum);
    const moving = sats(waiting?.funded_txo_sum) - sats(waiting?.spent_txo_sum);
    // What's on its way out is gone. What's on its way in isn't yours until a block has it.
    held = settled + (moving < 0n ? moving : 0n);
    if (held < 0n) throw unreadable();
  } catch {
    return { assets: [], failed: [BITCOIN] };
  }
  const [now, day] = await quote;
  const found = now?.coins?.[BITCOIN_PRICE];
  const price = typeof found?.price === 'number' && (found.confidence ?? 1) >= 0.5 ? found.price as number : null;
  const change = day?.coins?.[BITCOIN_PRICE];
  return {
    assets: [{
      id: `${BITCOIN}:native`, chainId: BITCOIN, address: null, symbol: 'BTC', name: 'Bitcoin', decimals: 8, raw: held.toString(), amount: btc(held),
      price, value: price === null ? null : price * Number(btc(held)), change: typeof change === 'number' ? change : null, icon: null, isListed: true,
    }],
    failed: [],
  };
}

interface Feed { seen: Map<string, any>; last: string | null; hasMore: boolean }
const feeds = new Map<string, Feed>();

async function load(owner: string, feed: Feed) {
  const page = await ask(`/address/${owner}/txs${feed.last ? `/chain/${feed.last}` : ''}`);
  if (!Array.isArray(page)) throw unreadable();
  for (const tx of page) if (/^[0-9a-f]{64}$/.test(tx?.txid)) feed.seen.set(tx.txid, tx);
  const settled = page.filter((tx) => tx?.status?.confirmed);
  feed.last = settled.at(-1)?.txid ?? feed.last;
  // Both servers send at least 25 settled ones at a time, until there are no more.
  feed.hasMore = settled.length >= 25;
}

function entry(owner: string, tx: any) {
  const inputs: any[] = tx.vin ?? [], outputs: any[] = tx.vout ?? [];
  const isOwn = (out: any) => out?.scriptpubkey_address === owner;
  const total = (outs: any[]): bigint => outs.reduce((sum: bigint, out) => sum + sats(out.value), 0n);
  const spent = total(inputs.map((i) => i.prevout).filter(isOwn));
  const got = total(outputs.filter(isOwn));
  // Several people can pay into one transaction, and then the fee isn't all ours.
  const isMine = inputs.length > 0 && inputs.every((i) => isOwn(i.prevout));
  const fee = isMine ? sats(tx.fee) : 0n;
  const net = got - spent;
  const isSent = net < 0n;
  const size = isSent ? -net - fee : net;
  const other = isSent ? outputs.find((out) => !isOwn(out) && out.scriptpubkey_address) : inputs.map((i) => i.prevout).find((out) => out?.scriptpubkey_address && !isOwn(out));
  const moved = size > 0n ? [{ symbol: 'BTC', amount: btc(size), tokenId: null, address: null }] : [];
  const isPending = !tx.status?.confirmed;
  return {
    id: `${BITCOIN}:${tx.txid}`, chainId: BITCOIN, hash: tx.txid as string,
    time: isPending ? Math.floor(Date.now() / 1000) : Number(tx.status.block_time),
    kind: isSent ? 'sent' : 'received', failed: false, sent: isSent ? moved : [], received: isSent ? [] : moved,
    counterparty: (other?.scriptpubkey_address as string | undefined) ?? null, counterpartyName: null,
    fee: isMine ? btc(fee) : null, isSpam: !isSent && spent === 0n && size < DUST, isPending,
    url: `https://mempool.space/tx/${tx.txid}`,
  };
}

/** Same shape as `history`. `more` fetches the next page. */
export async function bitcoinHistory({ address, more = false }: { address: string; more?: boolean }) {
  const owner = parseBitcoinAddress(address);
  let feed = feeds.get(owner);
  const failed: number[] = [];
  try {
    if (!feed || !more) {
      const fresh: Feed = { seen: new Map(), last: null, hasMore: false };
      await load(owner, fresh);
      feeds.set(owner, (feed = fresh));
    } else if (feed.hasMore) await load(owner, feed);
  } catch {
    failed.push(BITCOIN);
  }
  const entries = [...(feed?.seen.values() ?? [])].flatMap((tx) => { try { return [entry(owner, tx)]; } catch { return []; } });
  return { entries: entries.sort((a, b) => b.time - a.time), hasMore: feed?.hasMore ?? false, failed, unavailable: [] };
}
