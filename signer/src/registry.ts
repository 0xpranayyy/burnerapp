// The only names the app is willing to vouch for. Everything a request says about
// itself (token names, app names) is shown as a claim, never as a fact.
import { getAddress, type Address } from 'viem';

export interface Token { symbol: string; decimals: number }

export const CHAINS: Record<string, string> = {
  1: 'Ethereum', 10: 'OP Mainnet', 137: 'Polygon', 8453: 'Base', 42161: 'Arbitrum One',
  84532: 'Base Sepolia', 11155111: 'Sepolia', 560048: 'Hoodi',
};

const token = (chainId: number, address: Address, symbol: string, decimals: number) =>
  [`${chainId}:${getAddress(address)}`, { symbol, decimals }] as const;

const TOKENS = new Map<string, Token>([
  token(1, '0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48', 'USDC', 6),
  token(1, '0xdAC17F958D2ee523a2206206994597C13D831ec7', 'USDT', 6),
  token(1, '0x6B175474E89094C44Da98b954EedeAC495271d0F', 'DAI', 18),
  token(1, '0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2', 'WETH', 18),
  // Base entries match libBurner's own token list.
  token(8453, '0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913', 'USDC', 6),
  token(8453, '0xfe26e72431Bd82c285655e897F25104E547c4c07', 'USD2', 6),
  token(8453, '0x4200000000000000000000000000000000000006', 'WETH', 18),
  token(10, '0x0b2C639c533813f4Aa9D7837CAf62653d097Ff85', 'USDC', 6),
  token(10, '0x4200000000000000000000000000000000000006', 'WETH', 18),
  token(42161, '0xaf88d065e77c8cC2239327C5EDb3A432268e5831', 'USDC', 6),
  token(42161, '0x82aF49447D8a07e3bd95BD0d56f35241523fBab1', 'WETH', 18),
  token(10, '0x94b008aA00579c1307B0EF2c499aD98a8ce58e58', 'USDT', 6),
  token(10, '0xDA10009cBd5D07dd0CeCc66161FC93D7c9000da1', 'DAI', 18),
  token(10, '0x7F5c764cBc14f9669B88837ca1490cCa17c31607', 'USDC.e', 6),
  token(42161, '0xFd086bC7CD5C481DCC9C85ebE478A1C0b69FCbb9', 'USDT', 6),
  token(42161, '0xDA10009cBd5D07dd0CeCc66161FC93D7c9000da1', 'DAI', 18),
  token(42161, '0xFF970A61A04b1Ca14834A43f5dE4533eBDDB5CC8', 'USDC.e', 6),
  token(8453, '0x50c5725949A6F0c72E6C4a641F24049A917DB0Cb', 'DAI', 18),
  token(84532, '0x036CbD53842c5426634e7929541eC2318f3dCF7e', 'USDC', 6),
  token(84532, '0x504f0eaf318cB4bF3290DcA07cEb3ea393822C20', 'USD2', 6),
]);

export const PERMIT2: Address = '0x000000000022D473030F116dDEE9F6B43aC78BA3';

export const findToken = (chainId: bigint | undefined, address: string) =>
  chainId === undefined ? undefined : TOKENS.get(`${chainId}:${address}`);

/** The built-in tokens for one chain. */
export const TOKENS_BY_CHAIN = (chainId: number): [Address, Token][] =>
  [...TOKENS].filter(([key]) => key.startsWith(`${chainId}:`)).map(([key, t]) => [key.split(':')[1] as Address, t]);

/** True when we know the real contract for this name on this network, so any other one is an impostor. */
export const isTokenSymbol = (chainId: number, symbol: string) =>
  TOKENS_BY_CHAIN(chainId).some(([, t]) => t.symbol.toUpperCase() === symbol.toUpperCase().trim());

/** Token contracts that use DAI's permit, where the only choices are "unlimited" and "none". */
export const isDai = (chainId: bigint | undefined, address: string) =>
  chainId === 1n && findToken(chainId, address)?.symbol === 'DAI';
