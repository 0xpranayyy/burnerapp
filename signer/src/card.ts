// Everything that talks to the card. libHaLo encodes the commands, libBurner signs,
// and `transceive` is Core NFC on the other side of the bridge.
import Burner from '@arx-research/libburner';
import { execHaloCmdRN } from '@arx-research/libhalo/api/react-native';
import { cbc } from '@noble/ciphers/aes';
import { sha256 } from '@noble/hashes/sha2';
import { getAddress, isAddress, keccak256, parseTransaction, recoverAddress, recoverTransactionAddress, serializeTransaction, type Address, type Hex } from 'viem';
import { SignerError } from './errors';
import type { Subject } from './subject';
import { addressOf } from './bitcoin';

export interface Wallet {
  /** 0x… for most cards, bc1… for a Bitcoin Burner. */
  address: Address | string;
  keyNumber: number;
  publicKey: string;
  name: string | null;
  theme: string;
}

export type Transceive = (bytes: number[]) => Promise<number[]>;

const executor = (transceive: Transceive) => {
  // libHaLo's React Native driver only needs this one method.
  const manager = { isoDepHandler: { transceive } };
  return (command: any): Promise<any> => execHaloCmdRN(manager as any, command);
};

const isWalletSlot = (n: number) => n === 8 || n === 9;

export async function readWallet(transceive: Transceive): Promise<Wallet> {
  const exec = executor(transceive);
  let raw: any;
  const burner = new Burner({
    haloExecCb: async (command) => (raw = await exec(command)),
    chainRpcUrls: { http: [] },
  });
  let data;
  try {
    data = await burner.getData();
  } catch (err: any) {
    // The card answered, but libBurner couldn't find a finished wallet on it.
    if (raw) throw new SignerError('NOT_SET_UP', String(err?.message ?? err));
    throw err;
  }
  const publicKey = raw.data[`compressedPublicKey:${data.keyNumber}`];
  if (typeof publicKey !== 'string' || !isWalletSlot(data.keyNumber)) {
    throw new SignerError('NOT_SET_UP', 'The card has no wallet key.');
  }
  let address: string = getAddress(data.eoaAddress);
  // The maker writes what the card is where its owner can't change it. The theme is the owner's choice, so it only
  // counts on cards without that mark.
  if (data.latch2Decoded ? data.latch2Decoded.startsWith('brnrbtc') : data.theme.flavor === 'BurnerBTC') {
    address = addressOf(publicKey);
    // Worked out twice, by us and by libBurner. Money sent to a wrong address can't come back.
    if (address !== data.btcAddress) throw new SignerError('UNEXPECTED', "The card's Bitcoin address didn't add up.");
  }
  return {
    address,
    keyNumber: data.keyNumber,
    publicKey,
    name: data.graffiti?.name?.trim() || null,
    theme: data.theme.nickname,
  };
}

/** Halfway to the 20 in a row that lock a card for good. Past this we stop, even if the card would take another. */
const MAX_FAILED_ATTEMPTS = 10;

interface LockState {
  /** null when the card doesn't report it. */
  level: 'unrestricted' | 'softlocked' | 'softlocked-hw' | 'lockout' | null;
  /** Whether the card says it would take a PIN right now. */
  takesPIN: boolean | null;
  failures: number | null;
}

/** Why a PIN shouldn't be sent, in words for the person holding the card, or null when it's safe to. */
function blockedBecause({ level, takesPIN, failures }: LockState): SignerError | null {
  const count = failures === null ? '' : ` It has recorded ${failures} wrong ${failures === 1 ? 'PIN' : 'PINs'} in a row.`;
  const locked = (message: string) => new SignerError('LOCKED', `${message}${count} We didn't send your PIN.`);
  if (level === 'lockout') return new SignerError('LOCKED', `This card has locked its key for good.${count} It can't sign any more.`);
  if (level === 'softlocked' || level === 'softlocked-hw') {
    return locked(takesPIN
      ? 'This card is on its last try before it needs unlocking. Entering the right PIN in BurnerOS should clear that.'
      : 'This card has paused its PIN and needs unlocking first. Open BurnerOS to do that.');
  }
  if (failures !== null && failures >= MAX_FAILED_ATTEMPTS) {
    return locked('This card locks for good at 20 wrong PINs in a row, so we stopped here. Entering the right PIN in BurnerOS should reset it.');
  }
  if (level === null && failures === null) {
    return new SignerError('CARD_ERROR', "The card didn't say whether its PIN is locked, so we didn't send yours.");
  }
  return null;
}

/** Confirms it's the right card, then reads its PIN lock. Sends no PIN. */
async function readLock(exec: (c: any) => Promise<any>, wallet: Wallet): Promise<LockState> {
  const index = wallet.keyNumber;
  const state = await exec({
    name: 'get_data_struct_v2',
    spec: [
      { type: 'compressedPublicKey', index },
      { type: 'keySlotAuthFailState', index },
      { type: 'keySlotFailedAuthCtr', index },
    ],
  });
  if (state.compressedPublicKey[index]?.value !== wallet.publicKey) {
    throw new SignerError('WRONG_CARD', 'This is a different Burner.');
  }
  const lock = state.keySlotAuthFailState[index]?.value;
  const failures = state.keySlotFailedAuthCtr[index]?.value;
  return {
    level: lock?.failLevel ?? null,
    takesPIN: lock?.authPermitted ?? null,
    failures: typeof failures === 'number' ? failures : null,
  };
}

/** One tap, no PIN: how the card's PIN lock is doing. */
export async function readHealth(transceive: Transceive, wallet: Wallet) {
  if (!isWalletSlot(wallet.keyNumber)) throw new SignerError('UNEXPECTED', 'Not a wallet key slot.');
  const state = await readLock(executor(transceive), wallet);
  return { ...state, problem: blockedBecause(state)?.message ?? null };
}

const REPLACE_PASSWORD = 0xa5;
const fromHex = (hex: string) => Uint8Array.from(hex.match(/../g) ?? [], (b) => parseInt(b, 16));

/**
 * libHaLo's `replace_password`, built from PIN digests, because its own version needs the PINs themselves and those
 * never enter JavaScript. A test holds this to libHaLo's bytes.
 */
export function replacePinCommand(keyNo: number, current: string, next: string): number[] {
  const [now, then] = [fromHex(current), fromHex(next)];
  const sealed = cbc(now, new Uint8Array(16), { disablePadding: true }).encrypt(Uint8Array.of(...sha256(then).subarray(0, 16), ...then));
  const proof = sha256(Uint8Array.of(0x19, ...new TextEncoder().encode('Replace password auth:\n'), keyNo, ...sealed, ...now));
  const payload = [REPLACE_PASSWORD, keyNo, ...sealed, ...proof];
  return [0xb0, 0x51, 0x00, 0x00, payload.length, ...payload, 0x00];
}

/** One tap: gives the wallet key a new PIN. Sent once at most, whatever happens. */
export async function changePin(transceive: Transceive, wallet: Wallet, current: string, next: string): Promise<void> {
  if (!isWalletSlot(wallet.keyNumber)) throw new SignerError('UNEXPECTED', 'Not a wallet key slot.');
  for (const digest of [current, next]) if (!/^[0-9a-f]{32}$/.test(digest)) throw new SignerError('UNEXPECTED', 'Bad PIN digest.');
  if (current === next) throw new SignerError('INVALID', "That's the PIN you already have.");
  // Burner doesn't say whether a wrong current PIN counts towards locking the card, so treat it as if it does.
  const blocked = blockedBecause(await readLock(executor(transceive), wallet));
  if (blocked) throw blocked;

  let reply: number[];
  try {
    reply = await transceive(replacePinCommand(wallet.keyNumber, current, next));
  } catch {
    // The command left, but no answer came back. The card may have done it or not.
    throw new SignerError('PIN_UNSURE', 'The card moved away before it answered.');
  }
  const [sw1, sw2] = reply.slice(-2);
  const body = reply.slice(0, -2);
  if (sw1 === 0x90 && sw2 === 0x00 && body[0] !== 0xe1) return;
  switch (body[0] === 0xe1 ? body[1] : undefined) {
    case 0x11: throw new SignerError('WRONG_PIN', 'The card refused the current PIN.');
    case 0x18: throw new SignerError('LOCKED', "This card has locked its key for good after too many wrong PINs. It can't sign any more.");
    case 0x21: case 0x22: throw new SignerError('LOCKED', 'This card has paused its PIN and needs unlocking first. Open BurnerOS to do that.');
    default: throw new SignerError('CARD_ERROR', `The card refused to change its PIN (${reply.map((b) => b.toString(16).padStart(2, '0')).join('')}).`);
  }
}

export async function signWithCard(
  transceive: Transceive, subject: Subject, wallet: Wallet, rawPwdDigest: string,
): Promise<Hex> {
  if (!isWalletSlot(wallet.keyNumber)) throw new SignerError('UNEXPECTED', 'Not a wallet key slot.');
  const { address } = wallet;
  if (!isAddress(address)) throw new SignerError('UNEXPECTED', 'This card holds bitcoin, not an Ethereum wallet.');
  const exec = executor(transceive);
  const lock = await readLock(exec, wallet);
  const blocked = blockedBecause(lock);
  if (blocked) throw blocked;

  let sent = false;
  const burner = new Burner({
    // The last gate before the card: one signature, for exactly the digest that was reviewed.
    haloExecCb: (command: any) => {
      if (sent || command.name !== 'sign' || command.keyNo !== wallet.keyNumber
        || `0x${command.digest}` !== subject.digest) {
        throw new SignerError('UNEXPECTED', 'Refused a command that was not reviewed.');
      }
      sent = true;
      return exec(command);
    },
    chainRpcUrls: { http: [] },
    burnerData: {
      address,
      eoaAddress: address,
      keyNumber: wallet.keyNumber,
      graffiti: { type: 'wallet' },
    } as any,
  });
  burner.setRawPwdDigest(rawPwdDigest);

  const signature = await signSubject(burner.asViemAccount(), subject);
  if (!(await verify(subject, address, signature))) {
    throw new SignerError('BAD_SIGNATURE', "The signature doesn't match this wallet.");
  }
  return signature;
}

function signSubject(account: any, subject: Subject): Promise<Hex> {
  switch (subject.format) {
    case 'typedData': {
      const { types, primaryType, domain, message } = subject.typed;
      return account.signTypedData({ types: { ...types }, primaryType, domain, message });
    }
    case 'message': return account.signMessage({ message: { raw: subject.raw } });
    // For a transaction the "signature" is the whole signed transaction, ready to send.
    case 'transaction': return account.signTransaction(subject.tx);
  }
}

/** True only when `signature` was made by `address` for exactly this subject. */
export async function verify(subject: Subject, address: Address, signature: Hex): Promise<boolean> {
  try {
    if (subject.format === 'transaction') {
      const { r, s, yParity, v, ...unsigned } = parseTransaction(signature) as any;
      return keccak256(serializeTransaction(unsigned)) === subject.digest
        && getAddress(await recoverTransactionAddress({ serializedTransaction: signature as any })) === getAddress(address);
    }
    return getAddress(await recoverAddress({ hash: subject.digest, signature })) === getAddress(address);
  } catch {
    return false;
  }
}
