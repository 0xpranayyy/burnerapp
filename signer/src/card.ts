// Everything that talks to the card. libHaLo encodes the commands, libBurner signs,
// and `transceive` is Core NFC on the other side of the bridge.
import Burner from '@arx-research/libburner';
import { execHaloCmdRN } from '@arx-research/libhalo/api/react-native';
import { getAddress, verifyTypedData, type Address, type Hex } from 'viem';
import { SignerError } from './errors';
import type { Parsed } from './typed-data';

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
  if (lock ? lock.failLevel !== 'unrestricted' || !lock.authPermitted : failures === undefined) {
    throw new SignerError('LOCKED', lock ? `The key slot is ${lock.failLevel}.` : "The card didn't report its lock state.");
  }
  if (typeof failures === 'number' && failures >= MAX_FAILED_ATTEMPTS) {
    throw new SignerError('LOCKED', `The card has recorded ${failures} wrong PINs in a row.`);
  }
}

export async function signWithCard(
  transceive: Transceive, request: Parsed, wallet: Wallet, rawPwdDigest: string,
): Promise<Hex> {
  if (!isWalletSlot(wallet.keyNumber)) throw new SignerError('UNEXPECTED', 'Not a wallet key slot.');
  const exec = executor(transceive);
  await preflight(exec, wallet);

  let sent = false;
  const burner = new Burner({
    // The last gate before the card: one signature, for exactly the digest that was reviewed.
    haloExecCb: (command: any) => {
      if (sent || command.name !== 'sign' || command.keyNo !== wallet.keyNumber
        || `0x${command.digest}` !== request.digest) {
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

  const typedData = {
    types: { ...request.types }, primaryType: request.primaryType, domain: request.domain, message: request.message,
  } as any;
  const signature = await burner.asViemAccount().signTypedData!(typedData);
  if (!(await verify(request, wallet.address, signature))) {
    throw new SignerError('BAD_SIGNATURE', "The signature doesn't match this wallet.");
  }
  return signature;
}

export async function verify(request: Parsed, address: Address, signature: Hex): Promise<boolean> {
  try {
    return await verifyTypedData({
      address, signature,
      types: { ...request.types }, primaryType: request.primaryType, domain: request.domain, message: request.message,
    } as any);
  } catch {
    return false;
  }
}
