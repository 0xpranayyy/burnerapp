// The three things a wallet signs. Each is parsed strictly, once, into the object we show and the digest we sign.
import {
  getAddress, hashMessage, hexToBytes, isAddress, keccak256, serializeTransaction,
  type Address, type Hex,
} from 'viem';
import { SignerError } from './errors';
import { parseTypedData, type Parsed } from './typed-data';

export type Format = 'typedData' | 'message' | 'transaction';

export interface Transaction {
  type: 'eip1559';
  chainId: number;
  nonce: number;
  to: Address;
  value: bigint;
  data: Hex;
  gas: bigint;
  maxFeePerGas: bigint;
  maxPriorityFeePerGas: bigint;
}

export type Subject =
  | { format: 'typedData'; digest: Hex; typed: Parsed }
  | { format: 'message'; digest: Hex; raw: Hex; text: string | null }
  | { format: 'transaction'; digest: Hex; tx: Transaction };

const bad = (message: string) => new SignerError('BAD_REQUEST', message);
const MAX_MESSAGE = 32 * 1024;
const MAX_CALLDATA = 128 * 1024;
const FIELDS = ['chainId', 'nonce', 'to', 'value', 'data', 'gas', 'maxFeePerGas', 'maxPriorityFeePerGas'];

/** Strict UTF-8, or null when the bytes aren't text. */
export function utf8(raw: Hex): string | null {
  try {
    return decodeURIComponent(raw.slice(2).replace(/../g, '%$&'));
  } catch {
    return null;
  }
}

/** `json` is a JSON string holding 0x-prefixed bytes. */
function parseMessage(json: string): Subject {
  const raw = JSON.parse(json);
  if (typeof raw !== 'string' || !/^0x([0-9a-fA-F]{2})*$/.test(raw)) throw bad("The message isn't valid.");
  if (raw.length > MAX_MESSAGE * 2) throw bad('The message is too long to review.');
  return { format: 'message', raw: raw as Hex, text: utf8(raw as Hex), digest: hashMessage({ raw: hexToBytes(raw as Hex) }) };
}

function parseTransaction(json: string): Subject {
  const raw = JSON.parse(json);
  if (typeof raw !== 'object' || raw === null) throw bad("That isn't a transaction.");
  for (const key of Object.keys(raw)) if (!FIELDS.includes(key)) throw bad(`The transaction has an unexpected field: ${key.slice(0, 40)}.`);
  const whole = (key: string, max: bigint): bigint => {
    const v = raw[key];
    if (typeof v !== 'string' || !/^\d+$/.test(v)) throw bad(`The transaction's ${key} is missing.`);
    const n = BigInt(v);
    if (n > max) throw bad(`The transaction's ${key} is too large.`);
    return n;
  };
  if (typeof raw.to !== 'string' || !isAddress(raw.to, { strict: false })) {
    throw bad("The transaction doesn't say where it's going.");
  }
  if (typeof raw.data !== 'string' || !/^0x([0-9a-fA-F]{2})*$/.test(raw.data) || raw.data.length > MAX_CALLDATA * 2) {
    throw bad("The transaction's data isn't valid.");
  }
  const tx: Transaction = {
    type: 'eip1559',
    chainId: Number(whole('chainId', 2n ** 52n)),
    nonce: Number(whole('nonce', 2n ** 52n)),
    to: getAddress(raw.to),
    value: whole('value', 2n ** 256n - 1n),
    data: raw.data.toLowerCase() as Hex,
    gas: whole('gas', 2n ** 63n),
    maxFeePerGas: whole('maxFeePerGas', 2n ** 128n),
    maxPriorityFeePerGas: whole('maxPriorityFeePerGas', 2n ** 128n),
  };
  if (tx.chainId === 0) throw bad('The transaction names no network.');
  if (tx.maxPriorityFeePerGas > tx.maxFeePerGas) throw bad("The transaction's fees don't add up.");
  return { format: 'transaction', tx, digest: keccak256(serializeTransaction(tx)) };
}

export function parseSubject(format: Format, json: string): Subject {
  switch (format) {
    case 'typedData': {
      const typed = parseTypedData(json);
      return { format, typed, digest: typed.digest };
    }
    case 'message': return parseMessage(json);
    case 'transaction': return parseTransaction(json);
    default: throw bad("We don't know this kind of request.");
  }
}
