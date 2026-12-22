import './shim';
import { getAddress, isAddress, type Hex } from 'viem';
import { readWallet, signWithCard, verify, type Transceive, type Wallet } from './card';
import { SignerError, toFailure } from './errors';
import { buildReview } from './review';
import { parseTypedData, visibleText } from './typed-data';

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
      label: wrapped && typeof raw.label === 'string' ? visibleText(raw.label).slice(0, 80) : null,
      status: wrapped && typeof raw.status === 'string' ? raw.status : null,
      json: JSON.stringify(wrapped ? raw.typedData : raw),
    };
  },

  /** Parse and explain a request. Never touches the card. */
  review: ({ json, wallet, now }: { json: string; wallet: string | null; now: number }) =>
    buildReview(parseTypedData(json), wallet ? getAddress(wallet) : null, BigInt(Math.floor(now))),

  /** One tap: read the wallet on a card. */
  connect: () => readWallet(transceive),

  /** One tap: sign. `digest` must be the one from the review the person approved. */
  async sign(args: { json: string; digest: Hex; wallet: Wallet; pinDigest: string }) {
    const request = parseTypedData(args.json);
    if (request.digest !== args.digest) throw new SignerError('UNEXPECTED', 'The request changed after review.');
    if (!/^[0-9a-f]{32}$/.test(args.pinDigest)) throw new SignerError('UNEXPECTED', 'Bad PIN digest.');
    return { signature: await signWithCard(transceive, request, args.wallet, args.pinDigest) };
  },

  async verify({ json, address, signature }: { json: string; address: string; signature: Hex }) {
    if (!isAddress(address)) return { valid: false };
    return { valid: await verify(parseTypedData(json), address, signature) };
  },
};

(globalThis as any).Signer = {
  call(callId: number, method: string, argsJSON: string) {
    const finish = (body: object) => globalThis.__native.complete(callId, JSON.stringify(body));
    (async () => methods[method]!(JSON.parse(argsJSON)))().then(
      (value) => finish({ value }),
      (err) => finish({ error: toFailure(err) }),
    );
  },
  transceiveDone(id: number, hex: string | null, code: 'TAG_LOST' | 'CANCELLED' | null) {
    const waiting = pending.get(id);
    pending.delete(id);
    if (!waiting) return;
    if (hex === null) waiting.reject(new SignerError(code ?? 'TAG_LOST', 'The card moved away.'));
    else waiting.resolve(hexToBytes(hex));
  },
};
