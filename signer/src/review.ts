// Turns typed data into something a person can decide on.
import { decodeFunctionData, encodeFunctionData, formatUnits, parseAbi, zeroAddress, type Address, type Hex } from 'viem';
import { coinOf } from './chains';
import { CHAINS, PERMIT2, findToken, isDai, isTokenSymbol, isWrappedCoin } from './registry';
import type { Format, Subject, Transaction } from './subject';
import { visibleText, type Parsed, type Row } from './typed-data';

export type Kind = 'allowance' | 'revoke' | 'transfer' | 'message' | 'unknown';

/** What the app looked up onchain or from an indexer. Shown, but marked as unverified. */
export interface TokenHint { chainId: number; address: string; symbol: string; decimals: number }
export interface Context { hints?: TokenHint[]; origin?: string | null; l1Fee?: string | null; willFail?: boolean }

export interface Amount { text: string; symbol: string | null; token: Address; unlimited: boolean }
export interface Warning { id: string; level: 'danger' | 'caution'; title: string; detail: string }
export interface Review {
  digest: Hex;
  format: Format;
  kind: Kind;
  title: string;
  /** The most the network can charge. Transactions only. */
  fee: { text: string; symbol: string } | null;
  primaryType: string;
  /** What the request calls itself. Unverified. */
  appName: string | null;
  amounts: Amount[];
  counterparty: { role: string; address: Address } | null;
  chain: { id: string; name: string | null } | null;
  contract: Address | null;
  /** Unix seconds, or null when the request never expires or doesn't say. */
  expires: number | null;
  warnings: Warning[];
  domainRows: Row[];
  messageRows: Row[];
}

const DAY = 86_400n;
const LONG_LIVED = 30n * DAY;

/** "a:uint256,b:address" for exact, order-sensitive matching: the order is part of the hash. */
const shape = (p: Parsed, type = p.primaryType) => p.types[type]?.map((f) => `${f.name}:${f.type}`).join(',');

const SHAPES = {
  permit: 'owner:address,spender:address,value:uint256,nonce:uint256,deadline:uint256',
  dai: 'holder:address,spender:address,nonce:uint256,expiry:uint256,allowed:bool',
  authorization: 'from:address,to:address,value:uint256,validAfter:uint256,validBefore:uint256,nonce:bytes32',
  details: 'token:address,amount:uint160,expiration:uint48,nonce:uint48',
  permitSingle: 'details:PermitDetails,spender:address,sigDeadline:uint256',
  permitBatch: 'details:PermitDetails[],spender:address,sigDeadline:uint256',
  permissions: 'token:address,amount:uint256',
  transferFrom: 'permitted:TokenPermissions,spender:address,nonce:uint256,deadline:uint256',
  batchTransferFrom: 'permitted:TokenPermissions[],spender:address,nonce:uint256,deadline:uint256',
};

interface Decoded {
  kind: Kind;
  signer?: Address;
  amounts?: Amount[];
  counterparty?: Review['counterparty'];
  deadline?: bigint;
}

function decodeTyped(p: Parsed): Decoded {
  const { domain, message: m, primaryType } = p;
  const chainId: bigint | undefined = domain.chainId;
  const contract: Address | undefined = domain.verifyingContract;

  const amount = (token: Address, value: bigint, bits: number): Amount => {
    const known = findToken(chainId, token);
    const unlimited = value >= 1n << BigInt(bits - 1);
    return {
      text: unlimited ? 'Unlimited' : group(known ? formatUnits(value, known.decimals) : value.toString()),
      symbol: known?.symbol ?? null,
      token,
      unlimited,
    };
  };
  const allowance = (amounts: Amount[], values: bigint[], spender: Address, rest: Partial<Decoded>): Decoded => ({
    kind: values.length > 0 && values.every((v) => v === 0n) ? 'revoke' : 'allowance',
    amounts,
    counterparty: { role: 'Spender', address: spender },
    ...rest,
  });

  if (!contract) return { kind: 'message' };
  if (chainId === undefined) return { kind: 'unknown' };

  if (contract === PERMIT2) {
    const detailsOk = shape(p, 'PermitDetails') === SHAPES.details;
    const permissionsOk = shape(p, 'TokenPermissions') === SHAPES.permissions;
    if ((primaryType === 'PermitSingle' && shape(p) === SHAPES.permitSingle
      || primaryType === 'PermitBatch' && shape(p) === SHAPES.permitBatch) && detailsOk) {
      const list: any[] = Array.isArray(m.details) ? m.details : [m.details];
      const ends = list.map((d) => d.expiration as bigint);
      return allowance(
        list.map((d) => amount(d.token, d.amount, 160)), list.map((d) => d.amount), m.spender,
        { deadline: ends.reduce((a, b) => (a > b ? a : b), 0n) },
      );
    }
    if ((primaryType === 'PermitTransferFrom' && shape(p) === SHAPES.transferFrom
      || primaryType === 'PermitBatchTransferFrom' && shape(p) === SHAPES.batchTransferFrom) && permissionsOk) {
      const list: any[] = Array.isArray(m.permitted) ? m.permitted : [m.permitted];
      return {
        kind: 'transfer',
        amounts: list.map((d) => amount(d.token, d.amount, 256)),
        counterparty: { role: 'Taken by', address: m.spender },
        deadline: m.deadline,
      };
    }
    return { kind: 'unknown' };
  }

  if (primaryType === 'Permit' && shape(p) === SHAPES.permit) {
    return allowance([amount(contract, m.value, 256)], [m.value], m.spender, { signer: m.owner, deadline: m.deadline });
  }
  if (primaryType === 'Permit' && shape(p) === SHAPES.dai && isDai(chainId, contract)) {
    const value = m.allowed ? (1n << 256n) - 1n : 0n;
    return allowance([amount(contract, value, 256)], [value], m.spender, {
      signer: m.holder,
      deadline: m.expiry === 0n ? undefined : m.expiry, // DAI treats 0 as "never"
    });
  }
  if ((primaryType === 'TransferWithAuthorization' || primaryType === 'ReceiveWithAuthorization')
    && shape(p) === SHAPES.authorization) {
    return {
      kind: 'transfer',
      signer: m.from,
      amounts: [amount(contract, m.value, 256)],
      counterparty: { role: 'Recipient', address: m.to },
      deadline: m.validBefore,
    };
  }
  return { kind: 'unknown' };
}

const group = (n: string) => {
  const [whole = '', fraction] = n.split('.');
  return whole.replace(/\B(?=(\d{3})+$)/g, ',') + (fraction ? `.${fraction}` : '');
};

/** Shortens a long decimal for a title and says so. The exact amount is always listed below it. */
const readable = (text: string) => {
  const [whole = '', fraction = ''] = text.split('.');
  const keep = (whole === '0' ? Math.max(0, fraction.search(/[1-9]/)) : 0) + 4;
  if (fraction.length <= Math.max(keep, 6)) return text;
  return `about ${whole}.${fraction.slice(0, keep)}`.replace(/\.?0+$/, '');
};

/** More than nearly anything should cost, in each network's own coin. */
const HIGH_FEES: Record<string, bigint> = {
  ETH: 2n * 10n ** 16n, BNB: 10n ** 17n, POL: 100n * 10n ** 18n, AVAX: 3n * 10n ** 18n, xDAI: 50n * 10n ** 18n,
};

type Warn = (id: string, level: Warning['level'], title: string, detail: string) => void;

const title = (kind: Kind, amounts: Amount[], fallback: string): string => {
  const [first] = amounts;
  const phrase = (many: string, limit: string) => {
    if (!first || amounts.length > 1) return many;
    if (first.unlimited) return `unlimited ${first.symbol ?? 'tokens'}`;
    return `${limit}${kind === 'transfer' ? readable(first.text) : first.text} ${first.symbol ?? 'token units'}`;
  };
  switch (kind) {
    case 'allowance': return `Spend ${phrase('your tokens', 'up to ')}`;
    case 'transfer': return `Send ${phrase(`${amounts.length} tokens`, '')}`;
    case 'revoke': return `Stop spending ${first?.symbol ?? 'a token'}`;
    case 'message': return 'Sign a message';
    case 'unknown': return fallback;
  }
};

const byLevel = (a: Warning, b: Warning) => (a.level === b.level ? 0 : a.level === 'danger' ? -1 : 1);
const chainOf = (id: bigint | number) => ({ id: id.toString(), name: CHAINS[id.toString()] ?? null });

function collector(): [Warning[], Warn] {
  const list: Warning[] = [];
  return [list, (id, level, t, detail) => void list.push({ id, level, title: t, detail })];
}

function warnHidden(warn: Warn) {
  warn('text', 'danger', 'Hidden characters', 'Some text contains invisible characters, shown here as \\u{…}. This is a common trick.');
}

export function buildReview(subject: Subject, wallet: Address | null, now: bigint, context: Context = {}): Review {
  switch (subject.format) {
    case 'typedData': return reviewTyped(subject.typed, wallet, now);
    case 'message': return reviewMessage(subject, context);
    case 'transaction': return reviewTransaction(subject.tx, subject.digest, wallet, context);
  }
}

// MARK: Messages

/** "example.com wants you to sign in with your Ethereum account:" */
const SIGN_IN = /^(?:[a-z][a-z0-9+.-]*:\/\/)?([^\s/]+) wants you to sign in with your Ethereum account:\n/i;
const hostOf = (s: string) => s.toLowerCase().replace(/^[a-z][a-z0-9+.-]*:\/\//, '').replace(/[/?#].*$/, '').replace(/:\d+$/, '');

function reviewMessage(subject: Extract<Subject, { format: 'message' }>, context: Context): Review {
  const [warnings, warn] = collector();
  const { text } = subject;
  const shown = text === null ? null : visibleText(text);
  if (text === null) {
    // A bare hash can be anything, including an order that sells everything you own.
    warn('unreadable', 'danger', "This message can't be read",
      'It is raw data, not words, so we can\'t tell you what it agrees to. Approve only if you know exactly what it does.');
  } else {
    const domain = SIGN_IN.exec(text)?.[1];
    if (domain && context.origin && hostOf(domain) !== hostOf(context.origin)) {
      warn('phishing', 'danger', 'This sign-in is for another site',
        `It signs you in to ${visibleText(domain).slice(0, 80)}, but the request came from ${hostOf(context.origin)}. This is how accounts get stolen.`);
    } else if (!domain) {
      warn('message', 'caution', 'Read it before you sign', 'An app could treat your signature as agreement to everything here.');
    }
    if (shown !== text) warnHidden(warn);
  }
  return {
    digest: subject.digest, format: 'message', kind: 'message', title: SIGN_IN.test(text ?? '') ? 'Sign in' : 'Sign a message', fee: null,
    primaryType: 'Message', appName: null, amounts: [], counterparty: null, chain: null, contract: null, expires: null,
    warnings: warnings.sort(byLevel), domainRows: [],
    messageRows: [{ depth: 0, label: 'Message', type: shown === null ? 'bytes' : 'string', value: shown ?? subject.raw }],
  };
}

// MARK: Transactions

const CALLS = parseAbi([
  'function transfer(address to, uint256 amount)',
  'function approve(address spender, uint256 amount)',
  'function increaseAllowance(address spender, uint256 addedValue)',
  'function decreaseAllowance(address spender, uint256 subtractedValue)',
  'function transferFrom(address from, address to, uint256 value)',
  'function setApprovalForAll(address operator, bool approved)',
  'function safeTransferFrom(address from, address to, uint256 tokenId)',
  'function safeTransferFrom(address from, address to, uint256 id, uint256 amount, bytes data)',
  'function deposit()',
  'function withdraw(uint256 amount)',
]);

/** Decodes only calls that encode back to exactly the same bytes, so nothing can hide at the end. */
function decodeCall(data: Hex): { functionName: string; args: any[] } | null {
  try {
    const call = decodeFunctionData({ abi: CALLS, data }) as any;
    return encodeFunctionData({ abi: CALLS, ...call }) === data ? { functionName: call.functionName, args: call.args ?? [] } : null;
  } catch {
    return null;
  }
}

function reviewTransaction(tx: Transaction, digest: Hex, wallet: Address | null, context: Context): Review {
  const [warnings, warn] = collector();
  const rows: Row[] = [];
  const row = (label: string, type: string, value: string) => void rows.push({ depth: 0, label, type, value });
  const native = { symbol: coinOf(tx.chainId), decimals: 18 };

  const lookUp = (token: Address) => {
    const known = findToken(BigInt(tx.chainId), token);
    if (known) return { ...known, isVerified: true };
    const hint = context.hints?.find((h) => h.chainId === tx.chainId && h.address.toLowerCase() === token.toLowerCase());
    return hint ? { symbol: visibleText(hint.symbol).slice(0, 20), decimals: hint.decimals, isVerified: false } : null;
  };
  const amountOf = (token: Address, value: bigint): Amount => {
    const known = lookUp(token);
    const unlimited = value >= 1n << 255n;
    return {
      text: unlimited ? 'Unlimited' : group(known ? formatUnits(value, known.decimals) : value.toString()),
      symbol: known?.symbol ?? null, token, unlimited,
    };
  };

  let kind: Kind = 'unknown';
  let amounts: Amount[] = [];
  let counterparty: Review['counterparty'] = null;
  let heading: string | null = null;
  let movesNative = false;
  const call = tx.data === '0x' ? null : decodeCall(tx.data);
  const recipient = (address: Address) => { counterparty = { role: 'Recipient', address }; };

  if (tx.data === '0x') {
    kind = 'transfer';
    amounts = [{ text: group(formatUnits(tx.value, 18)), symbol: native.symbol, token: zeroAddress, unlimited: false }];
    movesNative = true;
    recipient(tx.to);
  } else if (call && tx.value === 0n) {
    const [a, b, c, d] = call.args;
    switch (call.functionName) {
      case 'transfer':
        kind = 'transfer';
        amounts = [amountOf(tx.to, b)];
        recipient(a);
        break;
      case 'approve':
      case 'increaseAllowance':
        kind = call.functionName === 'approve' && b === 0n ? 'revoke' : 'allowance';
        amounts = [amountOf(tx.to, b)];
        counterparty = { role: 'Spender', address: a };
        break;
      case 'decreaseAllowance':
        kind = 'revoke';
        amounts = [amountOf(tx.to, b)];
        heading = `Lower a spending limit for ${amounts[0]!.symbol ?? 'a token'}`;
        counterparty = { role: 'Spender', address: a };
        break;
      case 'setApprovalForAll':
        kind = b ? 'allowance' : 'revoke';
        heading = b ? 'Let an app move all your NFTs' : 'Stop an app moving your NFTs';
        counterparty = { role: b ? 'Allowed to move them' : 'Loses access', address: a };
        if (b) {
          warn('all-nfts', 'danger', 'Access to a whole collection',
            'This lets them move every NFT you own in this collection, now and in the future, without asking again.');
        }
        break;
      case 'safeTransferFrom':
        if (wallet && a !== wallet) break;
        kind = 'transfer';
        heading = d === undefined || d === 1n ? `Send NFT #${shortId(c)}` : `Send ${group(d.toString())} of NFT #${shortId(c)}`;
        recipient(b);
        break;
      case 'withdraw':
        if (!isWrappedCoin(tx.chainId, tx.to)) break;
        heading = `Unwrap ${group(formatUnits(a, 18))} ${lookUp(tx.to)!.symbol}`;
        kind = 'transfer';
        break;
      default: break;
    }
  } else if (call?.functionName === 'deposit' && isWrappedCoin(tx.chainId, tx.to)) {
    heading = `Wrap ${group(formatUnits(tx.value, 18))} ${native.symbol}`;
    kind = 'transfer';
  }

  if (kind === 'unknown') {
    warn('unknown', 'danger', "We can't explain this call",
      'It runs code on a contract, and could move tokens you have already let that contract spend. Approve only if you started this in an app you trust.');
  }
  const to = counterparty as Review['counterparty'];
  if (kind === 'transfer' && to) {
    if (/^0x0{40}$|^0x0{36}dead$/i.test(to.address)) {
      warn('burn', 'danger', 'This address destroys what you send', "Nobody can use it, so you can't get this back.");
    }
    if ((!movesNative && to.address === tx.to) || findToken(BigInt(tx.chainId), to.address)) {
      warn('token-contract', 'danger', "That's a token's own address",
        "Tokens sent to a token contract are usually lost for good. Ask for the person's wallet address.");
    }
    if (wallet && to.address === wallet) warn('self', 'caution', "You're sending this to yourself", 'It only costs you the network fee.');
  }
  if (kind === 'allowance' && amounts.some((a) => a.unlimited)) {
    warn('unlimited', 'danger', 'Unlimited spending', 'The spender could take every one of these tokens you hold, now and in the future.');
  } else if (kind === 'allowance' && amounts.length > 0) {
    warn('long', 'caution', 'Never expires', 'This permission lasts until you revoke it.');
  }
  for (const a of amounts) {
    if (a.token === zeroAddress) continue;
    const known = lookUp(a.token);
    if (known?.isVerified) continue;
    if (known && isTokenSymbol(tx.chainId, known.symbol)) {
      warn('impostor', 'danger', `This isn't the real ${known.symbol}`, 'It uses the same name as a well-known token, but a different contract.');
    } else if (known) {
      warn('token', 'caution', 'Unverified token', "We read this token's name from its own contract, and anyone can choose a name.");
    } else {
      warn('token', 'caution', 'Unrecognised token', "We don't know this token's decimals, so the amount is in its smallest units.");
    }
  }
  if (!CHAINS[tx.chainId]) warn('chain', 'caution', 'Unrecognised network', `This is for chain ID ${tx.chainId}.`);
  if (context.willFail) {
    warn('will-fail', 'danger', 'This will probably fail', 'The network rejected a trial run. You would still pay the fee.');
  }

  row('Network', 'uint256', chainOf(tx.chainId).name ?? `Chain ${tx.chainId}`);
  row(tx.data === '0x' ? 'To' : 'Contract', 'address', tx.to);
  row(`${native.symbol} sent`, 'uint256', formatUnits(tx.value, 18));
  if (call) row('Function', 'string', call.functionName);
  if (tx.data !== '0x') row('Data', 'bytes', tx.data);
  row('Nonce', 'uint256', tx.nonce.toString());
  row('Gas limit', 'uint256', tx.gas.toString());
  row('Highest gas price', 'uint256', `${formatUnits(tx.maxFeePerGas, 9)} gwei`);
  row('Highest tip', 'uint256', `${formatUnits(tx.maxPriorityFeePerGas, 9)} gwei`);

  const fee = tx.gas * tx.maxFeePerGas + BigInt(context.l1Fee ?? '0');
  // The network's server suggests the fee, and a broken or dishonest one could suggest anything.
  if (fee > (HIGH_FEES[native.symbol] ?? HIGH_FEES.ETH!)) {
    warn('fee', 'danger', 'Unusually high network fee', `It could cost up to ${significant(formatUnits(fee, 18))} ${native.symbol}. Wait a little and start again, unless you expected this.`);
  }
  if (kind === 'unknown' && tx.value > 0n) {
    amounts = [{ text: group(formatUnits(tx.value, 18)), symbol: native.symbol, token: zeroAddress, unlimited: false }];
  }
  return {
    digest, format: 'transaction', kind,
    title: heading ?? title(kind, amounts, amounts[0] ? `Send ${readable(amounts[0].text)} ${native.symbol} to a contract` : 'Use a contract'),
    fee: { text: significant(formatUnits(fee, 18)), symbol: native.symbol },
    primaryType: 'Transaction', appName: null, amounts, counterparty, chain: chainOf(tx.chainId),
    contract: tx.data === '0x' ? null : tx.to, expires: null, warnings: warnings.sort(byLevel), domainRows: [], messageRows: rows,
  };
}

const shortId = (id: bigint) => { const s = id.toString(); return s.length > 12 ? `${s.slice(0, 6)}…${s.slice(-4)}` : s; };

/** Rounds up to two significant digits, so a limit is never understated. */
function significant(value: string): string {
  const [whole = '0', fraction = ''] = value.split('.');
  if (!fraction) return whole;
  const lead = whole === '0' ? fraction.search(/[1-9]/) : 0;
  const keep = lead + (whole === '0' ? 2 : 4);
  if (lead < 0 || fraction.length <= keep) return value;
  const up = (BigInt(whole + fraction.slice(0, keep)) + 1n).toString().padStart(keep + 1, '0');
  return `${up.slice(0, -keep)}.${up.slice(-keep)}`.replace(/0+$/, '').replace(/\.$/, '');
}

// MARK: Typed data

function reviewTyped(p: Parsed, wallet: Address | null, now: bigint): Review {
  const d = decodeTyped(p);
  const amounts = d.amounts ?? [];
  const chainId: bigint | undefined = p.domain.chainId;
  const [warnings, warn] = collector();

  if (d.kind === 'unknown') {
    warn('unknown', 'danger', "We can't explain this request",
      'It could move tokens or list your assets for sale. Check every field, and approve only if you know exactly what it does.');
  }
  if (d.kind === 'message') {
    warn('message', 'caution', 'Read it before you sign',
      'This names no contract, so it looks like a sign-in or a statement. An app could still treat it as your agreement.');
  }
  if (d.kind === 'allowance' && amounts.some((a) => a.unlimited)) {
    warn('unlimited', 'danger', 'Unlimited spending',
      'The spender could take every one of these tokens you hold, now and in the future.');
  }
  if (d.signer && wallet && d.signer !== wallet) {
    warn('signer', 'danger', 'Made for another wallet',
      "This request names a different wallet, so a signature from your card won't work for it.");
  }
  if (d.deadline !== undefined && d.kind !== 'revoke') {
    if (d.deadline <= now) {
      warn('expired', 'danger', 'Already expired', "This request's deadline has passed, so the signature shouldn't be usable.");
    } else if (d.deadline - now > LONG_LIVED) {
      warn('long', 'caution', 'Stays valid a long time', 'This can be used for more than 30 days after you sign.');
    }
  } else if (d.kind === 'allowance') {
    warn('long', 'caution', 'Never expires', 'This permission lasts until you revoke it.');
  }
  if (amounts.some((a) => !a.symbol)) {
    warn('token', 'caution', 'Unrecognised token',
      "We don't know this token's decimals, so the amount is in its smallest units.");
  }
  if (chainId !== undefined && !CHAINS[chainId.toString()]) {
    warn('chain', 'caution', 'Unrecognised network', `This is for chain ID ${chainId}.`);
  }
  if (p.suspiciousText) warnHidden(warn);

  const deadline = d.deadline !== undefined && d.deadline <= 253_402_300_799n ? Number(d.deadline) : null;
  return {
    digest: p.digest,
    format: 'typedData',
    kind: d.kind,
    title: title(d.kind, amounts, 'Unknown request'),
    fee: null,
    primaryType: p.primaryType,
    appName: typeof p.domain.name === 'string' ? visibleText(p.domain.name).slice(0, 80) : null,
    amounts,
    counterparty: d.counterparty ?? null,
    chain: chainId === undefined ? null : chainOf(chainId),
    contract: p.domain.verifyingContract ?? null,
    expires: deadline,
    warnings: warnings.sort(byLevel),
    domainRows: p.domainRows,
    messageRows: p.messageRows,
  };
}
