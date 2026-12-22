// Turns typed data into something a person can decide on.
import { formatUnits, type Address, type Hex } from 'viem';
import { CHAINS, PERMIT2, findToken, isDai } from './registry';
import { visibleText, type Parsed, type Row } from './typed-data';

export type Kind = 'allowance' | 'revoke' | 'transfer' | 'message' | 'unknown';

export interface Amount { text: string; symbol: string | null; token: Address; unlimited: boolean }
export interface Warning { id: string; level: 'danger' | 'caution'; title: string; detail: string }
export interface Review {
  digest: Hex;
  kind: Kind;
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

function decode(p: Parsed): Decoded {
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

export function buildReview(p: Parsed, wallet: Address | null, now: bigint): Review {
  const d = decode(p);
  const amounts = d.amounts ?? [];
  const chainId: bigint | undefined = p.domain.chainId;
  const warnings: Warning[] = [];
  const warn = (id: string, level: Warning['level'], title: string, detail: string) =>
    void warnings.push({ id, level, title, detail });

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
  if (p.suspiciousText) {
    warn('text', 'danger', 'Hidden characters', 'Some text contains invisible characters, shown here as \\u{…}. This is a common trick.');
  }

  const deadline = d.deadline !== undefined && d.deadline <= 253_402_300_799n ? Number(d.deadline) : null;
  return {
    digest: p.digest,
    kind: d.kind,
    primaryType: p.primaryType,
    appName: typeof p.domain.name === 'string' ? visibleText(p.domain.name).slice(0, 80) : null,
    amounts,
    counterparty: d.counterparty ?? null,
    chain: chainId === undefined ? null : { id: chainId.toString(), name: CHAINS[chainId.toString()] ?? null },
    contract: p.domain.verifyingContract ?? null,
    expires: deadline,
    warnings: warnings.sort((a, b) => (a.level === b.level ? 0 : a.level === 'danger' ? -1 : 1)),
    domainRows: p.domainRows,
    messageRows: p.messageRows,
  };
}
