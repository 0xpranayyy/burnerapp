import './shim';
import { BITCOIN, bitcoinHistory, bitcoinPortfolio, isBitcoinAddress, parseBitcoinAddress } from './bitcoin';
import { getAddress, isAddress, type Hex } from 'viem';
import { changePin, readHealth, readWallet, signWithCard, verify, type Transceive, type Wallet } from './card';
import { networkOf, setIndexerKey } from './chains';
import { SignerError, toFailure } from './errors';
import { collectibles, history } from './history';
import { fetchDone } from './net';
import { chart, describe, portfolio } from './portfolio';
import { broadcast, nameOf, prepareFreeUSDC, prepareRequest, prepareSend, receipt, relayFreeUSDC, resolve } from './transact';
import { secp256k1 } from '@noble/curves/secp256k1';
import { keccak256 } from 'viem';
import { TOKENS_BY_CHAIN, WRAPPED } from './registry';
import { buildReview, type Context } from './review';
import { read, simulate } from './simulate';
import { parseSubject, type Format } from './subject';
import { cut, visibleText } from './typed-data';

/** Half an emoji is allowed in a JavaScript string but not in Swift's JSON, where it would lose the whole reply. */
const wellFormed = (json: string) => json.replace(/\\(?:u(d[89a-f][0-9a-f]{2})|[^])/g, (all, half) => (half ? '\ufffd' : all));

const hexToBytes = (hex: string) => (hex.match(/../g) ?? []).map((b) => parseInt(b, 16));
const bytesToHex = (bytes: ArrayLike<number>) =>
  Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');

// Card replies still in flight, keyed by request id.
const pending = new Map<number, { resolve: (b: number[]) => void; reject: (e: Error) => void }>();
let nextId = 1;

const transceive: Transceive = (bytes) =>
  new Promise((resolve, reject) => {
    const id = nextId++;
    pending.set(id, { resolve, reject });
    globalThis.__native.transceive(id, bytesToHex(bytes));
  });

const methods: Record<string, (args: any) => unknown> = {
  /** Unwrap pasted text or a server reply. Done here so one JSON parser sees every request. */
  open({ body }: { body: string }) {
    let raw: any;
    try {
      raw = JSON.parse(body);
    } catch {
      throw new SignerError('BAD_REQUEST', "That isn't valid JSON.");
    }
    const wrapped = typeof raw?.typedData === 'object' && raw.typedData !== null;
    return {
      label: wrapped && typeof raw.label === 'string' ? cut(visibleText(raw.label), 80) : null,
      status: wrapped && typeof raw.status === 'string' ? raw.status : null,
      json: JSON.stringify(wrapped ? raw.typedData : raw),
    };
  },

  /** Parse and explain a request. Never touches the card. */
  review: ({ format = 'typedData', json, wallet, now, context }:
    { format?: Format; json: string; wallet: string | null; now: number; context?: Context }) =>
    buildReview(parseSubject(format, json), wallet ? getAddress(wallet) : null, BigInt(Math.floor(now)), context),

  /** One tap: read the wallet on a card. */
  connect: () => readWallet(transceive),

  /** One tap: how close the card is to locking itself. */
  health: ({ wallet }: { wallet: Wallet }) => readHealth(transceive, wallet),

  /** One tap: a new PIN for the card. Takes digests, never the PINs. */
  async changePin({ wallet, current, next }: { wallet: Wallet; current: string; next: string }) {
    await changePin(transceive, wallet, current, next);
    return {};
  },

  /** One tap: sign. `digest` must be the one from the review the person approved. */
  async sign(args: { format?: Format; json: string; digest: Hex; wallet: Wallet; pinDigest: string }) {
    const request = parseSubject(args.format ?? 'typedData', args.json);
    if (isBitcoinAddress(args.wallet.address)) throw new SignerError('INVALID', "This card holds bitcoin, so it can't approve this.");
    if (request.digest !== args.digest) throw new SignerError('UNEXPECTED', 'The request changed after review.');
    if (!/^[0-9a-f]{32}$/.test(args.pinDigest)) throw new SignerError('UNEXPECTED', 'Bad PIN digest.');
    return { signature: await signWithCard(transceive, request, args.wallet, args.pinDigest) };
  },

  async verify({ format = 'typedData', json, address, signature }: { format?: Format; json: string; address: string; signature: Hex }) {
    if (!isAddress(address)) return { valid: false };
    return { valid: await verify(parseSubject(format, json), address, signature) };
  },

  // Reading and sending. None of these can reach the card.
  configure({ indexerKey }: { indexerKey: string }) { setIndexerKey(indexerKey); return {}; },
  portfolio: (args: any) => (isBitcoinAddress(args.address) ? bitcoinPortfolio(args) : portfolio(args)),
  history: (args: any) => (isBitcoinAddress(args.address) ? bitcoinHistory(args) : history(args)),
  collectibles: (args: any) => (isBitcoinAddress(args.address) ? { items: [], failed: [], unavailable: [BITCOIN] } : collectibles(args)),
  nameOf: (args: any) => (isBitcoinAddress(args.address) ? { name: null } : nameOf(args)),
  /** Whose balances to show. Unlike `resolve`, which finds someone to pay, this takes Bitcoin addresses too. */
  follow: ({ text }: { text: string }) =>
    (/^(bitcoin:|bc1)/i.test(text.trim()) ? { address: parseBitcoinAddress(text), name: null } : resolve({ text })),
  chart, resolve, prepareSend, prepareRequest, prepareFreeUSDC, relayFreeUSDC, broadcast, receipt, simulate, read,
  token: ({ chainId, address }: { chainId: number; address: string }) => {
    if (!isAddress(address, { strict: false })) throw new SignerError('INVALID', "That isn't an address.");
    return describe(networkOf(chainId), getAddress(address))
      .catch(() => { throw new SignerError('INVALID', "We couldn't find a token at that address on this network."); });
  },
};

(globalThis as any).Signer = {
  call(callId: number, method: string, argsJSON: string) {
    const finish = (body: object) => globalThis.__native.complete(callId, wellFormed(JSON.stringify(body)));
    (async () => methods[method]!(JSON.parse(argsJSON)))().then(
      (value) => finish({ value }),
      (err) => finish({ error: toFailure(err) }),
    );
  },
  fetchDone,
  /** For test/rehearsal.mjs, so it can't drift from what ships. */
  tokens: (chainId: number) => TOKENS_BY_CHAIN(chainId).map(([address, t]) => [address, t.symbol, t.decimals]),
  wrapped: (chainId: number) => WRAPPED[chainId],
  // WalletConnect's Swift SDK needs these two answered on the spot.
  keccak: (hex: string) => keccak256(`0x${hex}`).slice(2),
  recoverPublicKey: (message: string, r: string, s: string, v: number) => {
    const hash = keccak256(`0x${message}`).slice(2);
    return secp256k1.Signature.fromCompact(r + s).addRecoveryBit(v >= 27 ? v - 27 : v).recoverPublicKey(hash).toHex(false).slice(2);
  },
  transceiveDone(id: number, hex: string | null, code: 'TAG_LOST' | 'CANCELLED' | null) {
    const waiting = pending.get(id);
    pending.delete(id);
    if (!waiting) return;
    if (hex === null) waiting.reject(new SignerError(code ?? 'TAG_LOST', 'The card moved away.'));
    else waiting.resolve(hexToBytes(hex));
  },
};
