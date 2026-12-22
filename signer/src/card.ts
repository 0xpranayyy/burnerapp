// Everything that talks to the card. libHaLo encodes the commands, libBurner signs,
// and `transceive` is Core NFC on the other side of the bridge.
import Burner from '@arx-research/libburner';
import { execHaloCmdRN } from '@arx-research/libhalo/api/react-native';
import { getAddress, keccak256, parseTransaction, recoverAddress, recoverTransactionAddress, serializeTransaction, type Address, type Hex } from 'viem';
import { SignerError } from './errors';
import type { Subject } from './subject';

export interface Wallet {
  address: Address;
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
  return {
    address: getAddress(data.eoaAddress),
    keyNumber: data.keyNumber,
    publicKey,
    name: data.graffiti?.name?.trim() || null,
    theme: data.theme.nickname,
  };
}

/** Above this many recorded failures we send people to BurnerOS instead of risking the 20-try lockout. */
const MAX_FAILED_ATTEMPTS = 5;

/** Confirms it's the right card and that it's safe to send a PIN. Sends no PIN itself. */
async function preflight(exec: (c: any) => Promise<any>, wallet: Wallet): Promise<void> {
  const { failures, lock } = await readLock(exec, wallet);
  if (lock ? lock.failLevel !== 'unrestricted' || !lock.authPermitted : failures === undefined) {
    throw new SignerError('LOCKED', lock ? `The key slot is ${lock.failLevel}.` : "The card didn't report its lock state.");
  }
  if (typeof failures === 'number' && failures >= MAX_FAILED_ATTEMPTS) {
    throw new SignerError('LOCKED', `The card has recorded ${failures} wrong PINs in a row.`);
  }
}

async function readLock(exec: (c: any) => Promise<any>, wallet: Wallet) {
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
  return { lock, failures: typeof failures === 'number' ? failures : undefined };
}

/** One tap, no PIN: how the card's PIN lock is doing. */
export async function readHealth(transceive: Transceive, wallet: Wallet) {
  if (!isWalletSlot(wallet.keyNumber)) throw new SignerError('UNEXPECTED', 'Not a wallet key slot.');
  const { lock, failures } = await readLock(executor(transceive), wallet);
  return {
    failures: failures ?? null,
    isLocked: lock ? lock.failLevel !== 'unrestricted' || !lock.authPermitted : false,
  };
}

export async function signWithCard(
  transceive: Transceive, subject: Subject, wallet: Wallet, rawPwdDigest: string,
): Promise<Hex> {
  if (!isWalletSlot(wallet.keyNumber)) throw new SignerError('UNEXPECTED', 'Not a wallet key slot.');
  const exec = executor(transceive);
  await preflight(exec, wallet);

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
      address: wallet.address,
      eoaAddress: wallet.address,
      keyNumber: wallet.keyNumber,
      graffiti: { type: 'wallet' },
    } as any,
  });
  burner.setRawPwdDigest(rawPwdDigest);

  const signature = await signSubject(burner.asViemAccount(), subject);
  if (!(await verify(subject, wallet.address, signature))) {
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
