// Strict EIP-712 parsing. The value we show and the value we hash are the same object,
// and anything that would be displayed but not signed (or signed but not displayed) is refused.
import { getAddress, hashTypedData, isAddress, type Hex } from 'viem';
import { SignerError } from './errors';

export interface Field { name: string; type: string }
export interface Row { depth: number; label: string; type: string; value: string | null }
export interface Parsed {
  types: Record<string, Field[]>;
  primaryType: string;
  domain: Record<string, any>;
  message: Record<string, any>;
  domainRows: Row[];
  messageRows: Row[];
  digest: Hex;
  suspiciousText: boolean;
}

const MAX_INPUT = 64 * 1024;
const MAX_ROWS = 400;
const MAX_DEPTH = 12;

const DOMAIN_FIELDS: Field[] = [
  { name: 'name', type: 'string' },
  { name: 'version', type: 'string' },
  { name: 'chainId', type: 'uint256' },
  { name: 'verifyingContract', type: 'address' },
  { name: 'salt', type: 'bytes32' },
];

const IDENTIFIER = /^[A-Za-z_$][A-Za-z0-9_$]*$/;
// Control, zero-width and bidirectional characters can make text read differently from what it is.
const INVISIBLE = /[\u0000-\u0009\u000b-\u001f\u007f-\u009f\u00ad\u061c\u115f\u1160\u17b4\u17b5\u180b-\u180e\u200b-\u200f\u2028-\u202e\u2060-\u206f\u3164\ufe00-\ufe0f\ufeff\uffa0\ufff0-\ufffb]|[\u{e0000}-\u{e0fff}]/gu;

const bad = (message: string) => new SignerError('BAD_REQUEST', message);
const own = (o: object, k: string) => Object.prototype.hasOwnProperty.call(o, k);
const isObject = (v: unknown): v is Record<string, unknown> =>
  typeof v === 'object' && v !== null && !Array.isArray(v);

/** Shortens without leaving half an emoji behind. */
export const cut = (s: string, max: number) => s.slice(0, max).replace(/[\ud800-\udbff]$/, '');

/** A secure link that Swift can read too. Strangers choose these, and one bad one would spoil the whole reply. */
export const secureLink = (u: unknown) => (typeof u === 'string' && /^https:\/\/[\w.-]+(:\d+)?([/?#][^\s"<>\\^`{|}[\]]*)?$/.test(u) ? u : null);

export const visibleText = (s: string) =>
  s.replace(INVISIBLE, (c) => `\\u{${c.codePointAt(0)!.toString(16)}}`);

function parseTypes(raw: unknown): Record<string, Field[]> {
  if (!isObject(raw)) throw bad('The request has no types.');
  const types: Record<string, Field[]> = Object.create(null);
  for (const [name, fields] of Object.entries(raw)) {
    if (!IDENTIFIER.test(name) || !Array.isArray(fields)) throw bad('The request has a malformed type.');
    const seen = new Set<string>();
    types[name] = fields.map((f) => {
      if (!isObject(f) || typeof f.name !== 'string' || typeof f.type !== 'string' || !IDENTIFIER.test(f.name)) {
        throw bad(`The type ${name} has a malformed field.`);
      }
      if (seen.has(f.name)) throw bad(`The type ${name} repeats the field ${f.name}.`);
      seen.add(f.name);
      return { name: f.name, type: f.type };
    });
  }
  return types;
}

function parseInteger(raw: unknown, type: string, path: string): bigint {
  const [, unsigned, size] = /^(u?)int(\d*)$/.exec(type)!;
  const bits = size ? Number(size) : 256;
  if (bits < 8 || bits > 256 || bits % 8 !== 0) throw bad(`${path} has an unknown type.`);
  let value: bigint;
  if (typeof raw === 'number') {
    // JSON.parse has already rounded anything larger, so we can't know what was meant.
    if (!Number.isSafeInteger(raw)) throw bad(`${path} is too large to be a JSON number. Send it as a string.`);
    value = BigInt(raw);
  } else if (typeof raw === 'string' && /^(-?\d+|0x[0-9a-fA-F]+)$/.test(raw)) {
    value = BigInt(raw);
  } else {
    throw bad(`${path} is not a whole number.`);
  }
  const min = unsigned ? 0n : -(1n << BigInt(bits - 1));
  const max = unsigned ? (1n << BigInt(bits)) - 1n : (1n << BigInt(bits - 1)) - 1n;
  if (value < min || value > max) throw bad(`${path} doesn't fit in ${type}.`);
  return value;
}

export function parseTypedData(json: string): Parsed {
  if (json.length > MAX_INPUT) throw bad('The request is too large to review.');
  let raw: unknown;
  try {
    raw = JSON.parse(json);
  } catch {
    throw bad("That isn't valid JSON.");
  }
  if (!isObject(raw)) throw bad("That isn't a typed data request.");
  if (typeof raw.primaryType !== 'string') throw bad('The request has no primary type.');
  if (!isObject(raw.domain)) throw bad('The request has no domain.');
  if (!isObject(raw.message)) throw bad('The request has no message.');

  const types = parseTypes(raw.types);
  const primaryType = raw.primaryType;
  if (primaryType === 'EIP712Domain' || !types[primaryType]) throw bad('The request has an unknown primary type.');

  // Many wallets quietly drop domain fields that the types don't mention. We refuse them.
  const present = DOMAIN_FIELDS.filter((f) => own(raw.domain as object, f.name));
  types.EIP712Domain ??= present;
  for (const field of types.EIP712Domain) {
    if (!DOMAIN_FIELDS.some((f) => f.name === field.name && f.type === field.type)) {
      throw bad(`The domain field ${field.name} isn't part of EIP-712.`);
    }
  }

  let suspiciousText = false;
  let count = 0;

  const walk = (type: string, value: unknown, path: string, label: string, depth: number, rows: Row[]): any => {
    if (++count > MAX_ROWS || depth > MAX_DEPTH) throw bad('The request is too large to review.');
    const leaf = (text: string) => void rows.push({ depth, label, type, value: text });

    const array = /^(.+)\[(\d*)\]$/.exec(type);
    if (array) {
      if (!Array.isArray(value)) throw bad(`${path} is not a list.`);
      if (array[2] && Number(array[2]) !== value.length) throw bad(`${path} has the wrong number of items.`);
      rows.push({ depth, label, type, value: value.length === 0 ? 'Empty' : null });
      return value.map((v, i) => walk(array[1]!, v, `${path}[${i}]`, `${i + 1}`, depth + 1, rows));
    }

    if (types[type]) {
      if (!isObject(value)) throw bad(`${path} is missing.`);
      const childDepth = path === '' ? depth : depth + 1;
      if (path !== '') rows.push({ depth, label, type, value: null });
      const fields = types[type]!;
      for (const key of Object.keys(value)) {
        if (!fields.some((f) => f.name === key)) {
          throw bad(`The request shows a field that wouldn't be signed: ${visibleText(key).slice(0, 60)}.`);
        }
      }
      const out: Record<string, any> = {};
      for (const f of fields) {
        const childPath = path ? `${path}.${f.name}` : f.name;
        if (!own(value, f.name)) throw bad(`${childPath} is missing.`);
        out[f.name] = walk(f.type, value[f.name], childPath, f.name, childDepth, rows);
      }
      return out;
    }

    if (/^u?int\d*$/.test(type)) {
      const n = parseInteger(value, type, path);
      leaf(n.toString());
      return n;
    }
    if (type === 'address') {
      if (typeof value !== 'string' || !isAddress(value, { strict: false })) throw bad(`${path} is not an address.`);
      const address = getAddress(value);
      leaf(address);
      return address;
    }
    if (type === 'bool') {
      if (typeof value !== 'boolean') throw bad(`${path} is not true or false.`);
      leaf(value ? 'Yes' : 'No');
      return value;
    }
    if (type === 'string') {
      if (typeof value !== 'string') throw bad(`${path} is not text.`);
      const shown = visibleText(value);
      if (shown !== value) suspiciousText = true;
      leaf(shown);
      return value;
    }
    const bytes = /^bytes(\d*)$/.exec(type);
    if (bytes) {
      const size = bytes[1] ? Number(bytes[1]) : undefined;
      if (size !== undefined && (size < 1 || size > 32)) throw bad(`${path} has an unknown type.`);
      if (typeof value !== 'string' || !/^0x([0-9a-fA-F]{2})*$/.test(value)) throw bad(`${path} is not hex data.`);
      if (size !== undefined && value.length !== 2 + size * 2) throw bad(`${path} is not ${size} bytes long.`);
      leaf(value);
      return value;
    }
    throw bad(`${path} has an unknown type.`);
  };

  const domainRows: Row[] = [];
  const messageRows: Row[] = [];
  const domain = walk('EIP712Domain', raw.domain, '', '', 0, domainRows);
  const message = walk(primaryType, raw.message, '', '', 0, messageRows);
  const digest = hashTypedData({ types: { ...types }, primaryType, domain, message } as any);
  return { types, primaryType, domain, message, domainRows, messageRows, digest, suspiciousText };
}
