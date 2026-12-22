// Building, checking and sending transactions. Nothing here can sign.
import {
  encodeFunctionData, erc20Abi, erc721Abi, formatUnits, getAddress, isAddress, keccak256, parseAbi, parseSignature,
  parseUnits, serializeTransaction, size, type Address, type Hex,
} from 'viem';
import { normalize } from 'viem/ens';
import { clientFor, networkOf, type Network } from './chains';
import { SignerError } from './errors';
import { http } from './net';
import { describe } from './portfolio';
import type { Context, TokenHint } from './review';

const invalid = (message: string) => new SignerError('INVALID', message);

const GAS_ORACLE: Address = '0x420000000000000000000000000000000000000F';
const gasOracleAbi = parseAbi(['function getL1FeeUpperBound(uint256 unsignedTxSize) view returns (uint256)']);
const erc1155Abi = parseAbi(['function safeTransferFrom(address from, address to, uint256 id, uint256 amount, bytes data)']);

export type Prepared = { format: 'transaction' | 'typedData'; json: string; context: Context };

/** Turns "12.5" into units, refusing anything that would be rounded. */
export function units(text: string, decimals: number): bigint {
  if (!/^\d+(\.\d+)?$/.test(text)) throw invalid("That isn't an amount.");
  if ((text.split('.')[1] ?? '').replace(/0+$/, '').length > decimals) throw invalid(`This token only goes to ${decimals} decimal places.`);
  return parseUnits(text, decimals);
}

/** Works out the nonce, gas and fees for a call, and tries it against the network first. */
async function complete(
  n: Network, from: Address, call: { to: Address; value: bigint; data: Hex }, hints: TokenHint[], spendAll = false,
): Promise<Prepared> {
  const client = clientFor(n);
  const [nonce, block, tip, balance] = await Promise.all([
    client.getTransactionCount({ address: from, blockTag: 'pending' }),
    client.getBlock({ blockTag: 'latest' }),
    client.estimateMaxPriorityFeePerGas().catch(() => 1_000_000n),
    client.getBalance({ address: from }),
  ]);
  // Room for the price to rise while someone finds their card. Unused fee is never charged.
  const maxFeePerGas = ((block.baseFeePerGas ?? 0n) * 3n) / 2n + tip;

  // A smart wallet does more work when money really arrives, so "everything" is tried with half of it. All of it would leave nothing for the fee.
  const tried = spendAll ? balance / 2n : call.value;
  let gas: bigint;
  let willFail = false;
  try {
    const estimate = await client.estimateGas({ account: from, to: call.to, value: tried, data: call.data });
    gas = estimate === 21_000n ? estimate : (estimate * 13n) / 10n;
  } catch (err: any) {
    if (err instanceof SignerError || err?.cause instanceof SignerError) throw err.cause ?? err;
    willFail = true;
    gas = call.data === '0x' ? 60_000n : 400_000n;
  }
  const draft = {
    type: 'eip1559' as const, chainId: n.id, nonce, to: call.to, value: call.value, data: call.data,
    gas, maxFeePerGas, maxPriorityFeePerGas: tip,
  };
  const l1Fee = n.hasDataFee
    ? await client.readContract({
      address: GAS_ORACLE, abi: gasOracleAbi, functionName: 'getL1FeeUpperBound', args: [BigInt(size(serializeTransaction(draft)))],
    }).catch(() => 0n) : 0n;
  const fee = gas * maxFeePerGas + l1Fee;
  let value = call.value;
  if (spendAll) {
    value = balance - fee;
    if (value <= 0n) throw invalid(`There isn't enough ${n.coin.symbol} left after the network fee.`);
  }
  if (balance < value + fee) {
    const short = `The network fee is up to ${trim(formatUnits(fee, 18))} ${n.coin.symbol}, and this wallet has ${trim(formatUnits(balance, 18))} ${n.coin.symbol} on ${n.chain.name}.`;
    throw invalid(call.data === '0x' && balance >= fee ? `That's more than you can send. ${short}` : `You need a little more ${n.coin.symbol} for the network fee. ${short}`);
  }
  const text = (v: bigint | number) => v.toString();
  return {
    format: 'transaction',
    json: JSON.stringify({
      chainId: text(n.id), nonce: text(nonce), to: call.to, value: text(value), data: call.data, gas: text(gas),
      maxFeePerGas: text(maxFeePerGas), maxPriorityFeePerGas: text(tip),
    }),
    context: { hints, l1Fee: text(l1Fee), willFail },
  };
}

const trim = (s: string) => {
  const [whole, fraction = ''] = s.split('.');
  const lead = fraction.search(/[1-9]/);
  return lead < 0 ? whole! : `${whole}.${fraction.slice(0, Math.max(lead + 3, 4)).replace(/0+$/, '')}`.replace(/\.$/, '');
};

export interface SendArgs {
  from: string; to: string; chainId: number;
  /** null for the network's own coin. */
  token: string | null;
  amount: string;
  /** Send the whole balance. */
  max?: boolean;
  /** Set for collectibles. */
  nft?: { tokenId: string; standard: string };
}

export async function prepareSend(args: SendArgs): Promise<Prepared> {
  const n = networkOf(args.chainId);
  const from = getAddress(args.from);
  if (!isAddress(args.to, { strict: false })) throw invalid("That isn't an address.");
  const to = getAddress(args.to);
  if (args.nft) {
    const contract = getAddress(args.token!);
    const id = BigInt(args.nft.tokenId);
    const data = args.nft.standard === 'ERC-1155'
      ? encodeFunctionData({ abi: erc1155Abi, functionName: 'safeTransferFrom', args: [from, to, id, units(args.amount, 0), '0x'] })
      : encodeFunctionData({ abi: erc721Abi, functionName: 'safeTransferFrom', args: [from, to, id] });
    return complete(n, from, { to: contract, value: 0n, data }, []);
  }
  if (args.token === null) {
    const value = args.max ? 0n : units(args.amount, 18);
    if (!args.max && value === 0n) throw invalid('Enter an amount first.');
    return complete(n, from, { to, value, data: '0x' }, [], args.max);
  }
  const token = getAddress(args.token);
  const [info, balance] = await Promise.all([
    describe(n, token), clientFor(n).readContract({ address: token, abi: erc20Abi, functionName: 'balanceOf', args: [from] }),
  ]);
  const amount = args.max ? balance : units(args.amount, info.decimals);
  if (amount === 0n) throw invalid('Enter an amount first.');
  if (amount > balance) throw invalid(`You have ${formatUnits(balance, info.decimals)} ${info.symbol}.`);
  const data = encodeFunctionData({ abi: erc20Abi, functionName: 'transfer', args: [to, amount] });
  return complete(n, from, { to: token, value: 0n, data }, [{ chainId: n.id, address: token, symbol: info.symbol, decimals: info.decimals }]);
}

/** A transaction an app asked for. We take what it does, and work out what it costs ourselves. */
export async function prepareRequest(args: { chainId: number; wallet: string; txJSON: string }): Promise<Prepared> {
  const n = networkOf(args.chainId);
  let tx: any;
  try {
    tx = JSON.parse(args.txJSON);
  } catch {
    throw invalid("The app's request isn't valid.");
  }
  const wallet = getAddress(args.wallet);
  if (!isAddress(tx?.from ?? '', { strict: false }) || getAddress(tx.from) !== wallet) throw invalid('The app asked a different wallet.');
  if (!isAddress(tx.to ?? '', { strict: false })) throw invalid("Matchhead doesn't create contracts.");
  const data = (tx.data ?? tx.input ?? '0x') as Hex;
  if (tx.data && tx.input && tx.data !== tx.input) throw invalid('The app sent two different calls.');
  if (!/^0x([0-9a-fA-F]{2})*$/.test(data)) throw invalid("The app's request isn't valid.");
  const to = getAddress(tx.to);
  const hints = data === '0x' ? [] : await describe(n, to)
    .then((t) => [{ chainId: n.id, address: to, symbol: t.symbol, decimals: t.decimals }]).catch(() => []);
  let value: bigint;
  try {
    value = BigInt(tx.value ?? '0x0');
  } catch {
    throw invalid("The app's amount isn't valid.");
  }
  return complete(n, wallet, { to, value, data }, hints);
}

export async function broadcast({ chainId, raw }: { chainId: number; raw: Hex }) {
  const hash = keccak256(raw);
  try {
    await clientFor(networkOf(chainId)).sendRawTransaction({ serializedTransaction: raw });
  } catch (err: any) {
    const reason = `${err?.details ?? ''} ${err?.message ?? ''}`;
    // Sending the same signed transaction twice is harmless, and means it already arrived.
    if (/already known|already imported|known transaction/i.test(reason)) return { hash };
    if (/nonce too low/i.test(reason)) {
      const landed = await receipt({ chainId, hash });
      if (landed.status !== 'pending') return { hash };
      throw invalid('Another transaction went first. Start this one again.');
    }
    if (/insufficient funds/i.test(reason)) throw invalid(`There isn't enough ${networkOf(chainId).coin.symbol} for this and its network fee.`);
    if (/underpriced|max fee per gas less/i.test(reason)) throw invalid('The network fee went up while you were deciding. Start this one again.');
    throw new SignerError('NETWORK', String(err?.details ?? err?.shortMessage ?? 'The network refused it.').slice(0, 160));
  }
  return { hash };
}

export async function receipt({ chainId, hash }: { chainId: number; hash: Hex }): Promise<{ status: 'pending' | 'success' | 'reverted' }> {
  try {
    return { status: (await clientFor(networkOf(chainId)).getTransactionReceipt({ hash })).status };
  } catch (err: any) {
    if (err?.name === 'TransactionReceiptNotFoundError') return { status: 'pending' };
    throw new SignerError('NETWORK', "We couldn't check on it.");
  }
}

// MARK: Names

const mainnetClient = () => clientFor(networkOf(1));
/** Lets names that live offchain or on another network (like base.eth) resolve. */
const ccip = {
  async request({ data, sender, urls }: { data: Hex; sender: Address; urls: readonly string[] }): Promise<Hex> {
    for (const template of urls) {
      const url = template.replace('{sender}', sender.toLowerCase()).replace('{data}', data);
      try {
        const reply = await http(url, template.includes('{data}') ? {} : { method: 'POST', body: { data, sender } });
        const parsed = JSON.parse(reply.body);
        if (reply.status === 200 && /^0x[0-9a-fA-F]*$/.test(parsed.data ?? '')) return parsed.data;
      } catch { /* try the next one */ }
    }
    throw new SignerError('NETWORK', "The name's server didn't answer.");
  },
};
// viem reads this from the client.
const named = () => Object.assign(mainnetClient(), { ccipRead: ccip });

/** An address, or a name that points to one. */
export async function resolve({ text }: { text: string }): Promise<{ address: Address; name: string | null }> {
  const input = text.trim().replace(/^ethereum:/i, '').replace(/[@/?].*$/, '');
  if (/^0x/i.test(input)) {
    if (!isAddress(input, { strict: false })) throw invalid("That address isn't complete.");
    // Mixed-case addresses carry a checksum. If it doesn't match, a character is wrong.
    if (/[a-f]/.test(input.slice(2)) && /[A-F]/.test(input.slice(2)) && !isAddress(input)) {
      throw invalid('That address has a typo in it. Copy it again.');
    }
    return { address: getAddress(input), name: null };
  }
  if (!input.includes('.')) throw invalid('Enter an address, or a name like vitalik.eth.');
  let name: string;
  try {
    name = normalize(input);
  } catch {
    throw invalid("That name has characters we can't use.");
  }
  let address: Address | null;
  try {
    address = await named().getEnsAddress({ name, strict: true });
  } catch (err: any) {
    if (/ResolverNotFound|ResolverNotContract|UnsupportedResolverProfile/.test(`${err?.cause?.data?.errorName ?? ''} ${err?.message ?? ''}`)) {
      throw invalid(`${name} doesn't point to a wallet.`);
    }
    throw new SignerError('NETWORK', "We couldn't look up that name.");
  }
  if (!address) throw invalid(`${name} doesn't point to a wallet.`);
  return { address: getAddress(address), name };
}

export async function nameOf({ address }: { address: string }): Promise<{ name: string | null }> {
  return { name: await named().getEnsName({ address: getAddress(address) }).catch(() => null) };
}

// MARK: Burner's gas-free USDC on Base. The same steps as libBurner's sendUSDC, split so the permit gets reviewed.

const RELAY = { chainId: 8453, token: getAddress('0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913'), receiver: getAddress('0xfCd4BE857079adb4f79F5db47193e58Ceae93c07') };
const permitAbi = parseAbi(['function name() view returns (string)', 'function nonces(address) view returns (uint256)']);

export async function prepareFreeUSDC({ from, amount }: { from: string; amount: string }): Promise<Prepared> {
  const n = networkOf(RELAY.chainId);
  const owner = getAddress(from);
  const value = units(amount, 6);
  if (value < 10_000n) throw invalid('Free sends start at 0.01 USDC.');
  const client = clientFor(n);
  const [name, nonce, balance] = await Promise.all([
    client.readContract({ address: RELAY.token, abi: permitAbi, functionName: 'name' }),
    client.readContract({ address: RELAY.token, abi: permitAbi, functionName: 'nonces', args: [owner] }),
    client.readContract({ address: RELAY.token, abi: erc20Abi, functionName: 'balanceOf', args: [owner] }),
  ]);
  if (value > balance) throw invalid(`You have ${formatUnits(balance, 6)} USDC.`);
  const deadline = Math.floor(Date.now() / 1000) + 3600;
  return {
    format: 'typedData',
    context: {},
    json: JSON.stringify({
      domain: { name, version: '2', chainId: RELAY.chainId, verifyingContract: RELAY.token },
      types: { Permit: ['owner:address', 'spender:address', 'value:uint256', 'nonce:uint256', 'deadline:uint256']
        .map((f) => ({ name: f.split(':')[0], type: f.split(':')[1] })) },
      primaryType: 'Permit',
      message: { owner, spender: RELAY.receiver, value: value.toString(), nonce: nonce.toString(), deadline: deadline.toString() },
    }),
  };
}

export async function relayFreeUSDC({ json, signature, to }: { json: string; signature: Hex; to: string }): Promise<{ hash: string }> {
  const { message, domain } = JSON.parse(json);
  if (domain.verifyingContract !== RELAY.token || message.spender !== RELAY.receiver) throw new SignerError('UNEXPECTED', 'Not a relay permit.');
  const { r, s, yParity } = parseSignature(signature);
  const { status, body } = await http('https://tx.burner.pro/wallet/relay-permit-and-transfer', {
    method: 'POST',
    body: {
      owner: message.owner, chainId: RELAY.chainId, recipientAddress: getAddress(to), receiverContract: RELAY.receiver,
      value: message.value, deadline: Number(message.deadline),
      signature: { r: r.slice(2), s: s.slice(2), v: 27 + yParity },
    },
  });
  let reply: any = null;
  try { reply = JSON.parse(body); } catch { /* handled below */ }
  if (status < 200 || status > 299 || !/^0x[0-9a-fA-F]{64}$/.test(reply?.txHash ?? '')) {
    throw new SignerError('NETWORK', typeof reply?.error === 'string' ? reply.error.slice(0, 160) : "Burner's relay didn't accept it.");
  }
  return { hash: reply.txHash };
}
