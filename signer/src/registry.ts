// The only names the app is willing to vouch for. Everything a request says about
// itself (token names, app names) is shown as a claim, never as a fact.
import { getAddress, type Address } from 'viem';
import { NETWORKS } from './chains';

export interface Token { symbol: string; decimals: number }

export const CHAINS: Record<string, string> = {
  1: 'Ethereum', 10: 'OP Mainnet', 137: 'Polygon', 8453: 'Base', 42161: 'Arbitrum One',
  56: 'BNB Chain', 43114: 'Avalanche', 100: 'Gnosis', 130: 'Unichain', 59144: 'Linea',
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
  // Checked against each contract's own name, decimals and price. On BNB Chain, USDC and USDT really do have 18 decimals.
  token(137, '0x3c499c542cEF5E3811e1192ce70d8cC03d5c3359', 'USDC', 6),
  token(137, '0x2791Bca1f2de4661ED88A30C99A7a9449Aa84174', 'USDC.e', 6),
  token(137, '0xc2132D05D31c914a87C6611C10748AEb04B58e8F', 'USDT', 6),
  token(137, '0x8f3Cf7ad23Cd3CaDbD9735AFf958023239c6A063', 'DAI', 18),
  token(137, '0x0d500B1d8E8eF31E21C99d1Db9A6444d3ADf1270', 'WPOL', 18),
  token(137, '0x7ceB23fD6bC0adD59E62ac25578270cFf1b9f619', 'WETH', 18),
  token(56, '0x8AC76a51cc950d9822D68b83fE1Ad97B32Cd580d', 'USDC', 18),
  token(56, '0x55d398326f99059fF775485246999027B3197955', 'USDT', 18),
  token(56, '0x1AF3F329e8BE154074D8769D1FFa4eE058B1DBc3', 'DAI', 18),
  token(56, '0xbb4CdB9CBd36B01bD1cBaEBF2De08d9173bc095c', 'WBNB', 18),
  token(56, '0x2170Ed0880ac9A755fd29B2688956BD959F933F8', 'ETH', 18),
  token(43114, '0xB97EF9Ef8734C71904D8002F8b6Bc66Dd9c48a6E', 'USDC', 6),
  token(43114, '0x9702230A8Ea53601f5cD2dc00fDBc13d4dF4A8c7', 'USDT', 6),
  token(43114, '0xd586E7F844cEa2F87f50152665BCbc2C279D8d70', 'DAI.e', 18),
  token(43114, '0xB31f66AA3C1e785363F0875A1B74E27b85FD66c7', 'WAVAX', 18),
  token(43114, '0x49D5c2BdFfac6CE2BFdB6640F4F80f226bc10bAB', 'WETH.e', 18),
  token(100, '0x2a22f9c3b484c3629090FeED35F17Ff8F88f76F0', 'USDC.e', 6),
  token(100, '0xDDAfbb505ad214D7b80b1f830fcCc89B60fb7A83', 'USDC', 6),
  token(100, '0x4ECaBa5870353805a9F068101A40E0f32ed605C6', 'USDT', 6),
  token(100, '0xe91D153E0b41518A2Ce8Dd3D7944Fa863463a97d', 'WXDAI', 18),
  token(100, '0x6A023CCd1ff6F2045C3309768eAd9E68F978f6e1', 'WETH', 18),
  token(130, '0x078D782b760474a361dDA0AF3839290b0EF57AD6', 'USDC', 6),
  token(130, '0x9151434b16b9763660705744891fA906F660EcC5', 'USDT0', 6),
  token(130, '0x4200000000000000000000000000000000000006', 'WETH', 18),
  token(59144, '0x176211869cA2b568f2A7D4EE941E073a821EE1ff', 'USDC', 6),
  token(59144, '0xA219439258ca9da29E9Cc4cE5596924745e12B93', 'USDT', 6),
  token(59144, '0x4AF15ec2A0BD43Db75dd04E62FAA3B8EF36b00d5', 'DAI', 18),
  token(59144, '0xe5D7C2a44FfDDf6b295A15c148167daaAf5Cf34f', 'WETH', 18),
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
export const isTokenSymbol = (chainId: number, symbol: string) => {
  const name = symbol.toUpperCase().trim();
  return TOKENS_BY_CHAIN(chainId).some(([, t]) => t.symbol.toUpperCase() === name)
    // A network's own coin has no contract, so a token using its name is a fake too.
    || NETWORKS.some((n) => n.id === chainId && n.coin.symbol.toUpperCase() === name);
};

/** The contract that turns a network's own coin into a token and back, one for one. */
export const WRAPPED: Record<number, Address> = {
  1: '0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2', 8453: '0x4200000000000000000000000000000000000006',
  10: '0x4200000000000000000000000000000000000006', 42161: '0x82aF49447D8a07e3bd95BD0d56f35241523fBab1',
  137: '0x0d500B1d8E8eF31E21C99d1Db9A6444d3ADf1270', 56: '0xbb4CdB9CBd36B01bD1cBaEBF2De08d9173bc095c',
  43114: '0xB31f66AA3C1e785363F0875A1B74E27b85FD66c7', 100: '0xe91D153E0b41518A2Ce8Dd3D7944Fa863463a97d',
  130: '0x4200000000000000000000000000000000000006', 59144: '0xe5D7C2a44FfDDf6b295A15c148167daaAf5Cf34f',
};
/** Not the same as being called WETH: on Polygon, WETH is an ordinary token. */
export const isWrappedCoin = (chainId: number, address: string) => WRAPPED[chainId]?.toLowerCase() === address.toLowerCase();

/** Token contracts that use DAI's permit, where the only choices are "unlimited" and "none". */
export const isDai = (chainId: bigint | undefined, address: string) =>
  chainId === 1n && findToken(chainId, address)?.symbol === 'DAI';
