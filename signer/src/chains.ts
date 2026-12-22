// The networks we support, and how to reach them. BurnerOS covers the first four and the test networks.
// The card signs the same way for all of them, and the address is the same too.
import { createPublicClient, custom, type Chain, type PublicClient } from 'viem';
import {
  arbitrum, avalanche, base, baseSepolia, bsc, gnosis, hoodi, linea, mainnet, optimism, polygon, sepolia, unichain,
} from 'viem/chains';
import { SignerError } from './errors';
import { getJSON, http } from './net';

export interface Network {
  id: number;
  chain: Chain;
  rpc: string;
  explorer: string;
  /** DefiLlama's name for the chain. Test networks have no prices. */
  prices: string | null;
  /** An official Blockscout that answers apps without a key. */
  openIndexer: string | null;
  /** Adds a data fee on top of gas (OP Stack). */
  hasDataFee: boolean;
  /** The network's own coin, which pays the fees. Not always ETH. */
  coin: Coin;
  /** Blockscout's paid API covers it. */
  isIndexed: boolean;
}

export interface Coin { symbol: string; name: string; decimals: 18; price: string }
const ether: Coin = { symbol: 'ETH', name: 'Ether', decimals: 18, price: 'coingecko:ethereum' };
const coin = (symbol: string, name: string, id: string): Coin => ({ symbol, name, decimals: 18, price: `coingecko:${id}` });

const network = (
  chain: Chain, rpc: string, explorer: string, prices: string | null, openIndexer: string | null, hasDataFee = false,
  native = ether, isIndexed = true,
): Network => ({
  id: chain.id, chain, rpc: `https://${rpc}.publicnode.com`, explorer, prices, openIndexer, hasDataFee, coin: native, isIndexed,
});

export const NETWORKS: Network[] = [
  network(mainnet, 'ethereum-rpc', 'https://etherscan.io', 'ethereum', null),
  network(base, 'base-rpc', 'https://basescan.org', 'base', null, true),
  network(optimism, 'optimism-rpc', 'https://optimistic.etherscan.io', 'optimism', 'https://explorer.optimism.io', true),
  network(arbitrum, 'arbitrum-one-rpc', 'https://arbiscan.io', 'arbitrum', null),
  network(polygon, 'polygon-bor-rpc', 'https://polygonscan.com', 'polygon', null, false, coin('POL', 'Polygon', 'polygon-ecosystem-token')),
  network(bsc, 'bsc-rpc', 'https://bscscan.com', 'bsc', null, false, coin('BNB', 'BNB', 'binancecoin'), false),
  network(avalanche, 'avalanche-c-chain-rpc', 'https://snowtrace.io', 'avax', null, false, coin('AVAX', 'Avalanche', 'avalanche-2'), false),
  network(gnosis, 'gnosis-rpc', 'https://gnosisscan.io', 'xdai', null, false, coin('xDAI', 'xDAI', 'xdai')),
  network(unichain, 'unichain-rpc', 'https://uniscan.xyz', 'unichain', 'https://unichain.blockscout.com', true),
  network(linea, 'linea-rpc', 'https://lineascan.build', 'linea', null, false, ether, false),
  network(sepolia, 'ethereum-sepolia-rpc', 'https://sepolia.etherscan.io', null, 'https://eth-sepolia.blockscout.com'),
  network(baseSepolia, 'base-sepolia-rpc', 'https://sepolia.basescan.org', null, 'https://base-sepolia.blockscout.com', true),
  network(hoodi, 'ethereum-hoodi-rpc', 'https://hoodi.etherscan.io', null, null),
];

export function networkOf(id: number): Network {
  const found = NETWORKS.find((n) => n.id === id);
  if (!found) throw new SignerError('INVALID', `Matchhead doesn't support chain ${id} yet.`);
  return found;
}

/** What a network's own coin is called. Never guesses ETH for a network we don't know. */
export const coinOf = (id: number): string => NETWORKS.find((n) => n.id === id)?.coin.symbol ?? `of chain ${id}'s coin`;

/** Carries the node's own error code, which viem uses to explain failures. */
class RpcError extends Error {
  constructor(readonly code: number, message: string, readonly data?: unknown) { super(message); }
}

const clients = new Map<number, PublicClient>();

export function clientFor({ id, chain, rpc }: Network): PublicClient {
  const existing = clients.get(id);
  if (existing) return existing;
  let call = 1;
  const client = createPublicClient({
    chain,
    transport: custom({
      async request({ method, params }: { method: string; params?: unknown }) {
        const { status, body } = await http(rpc, { method: 'POST', body: { jsonrpc: '2.0', id: call++, method, params: params ?? [] } });
        let reply: any;
        try {
          reply = JSON.parse(body);
        } catch {
          throw new SignerError('NETWORK', `${chain.name} answered ${status}.`);
        }
        if (reply.error) throw new RpcError(reply.error.code, reply.error.message, reply.error.data);
        return reply.result;
      },
    }, { retryCount: 0 }),
  }) as PublicClient;
  clients.set(id, client);
  return client;
}

let indexerKey = '';
export const setIndexerKey = (key: string) => void (indexerKey = key);
export const canIndex = (n: Network) => (indexerKey !== '' && n.isIndexed) || n.openIndexer !== null;

/** Blockscout: history, NFTs and tokens we don't already know about. Some networks have two ways in, so try both. */
export async function indexer<T = any>(n: Network, path: string, seconds?: number): Promise<T> {
  const open = n.openIndexer && (() => getJSON<T>(`${n.openIndexer}/api/v2${path}`, undefined, seconds));
  if (indexerKey && n.isIndexed) {
    const paid = getJSON<T>(`https://api.blockscout.com/${n.id}/api/v2${path}`, { Authorization: `Bearer ${indexerKey}` }, seconds);
    return open ? paid.catch(open) : paid;
  }
  if (!open) throw new SignerError('NETWORK', `${n.chain.name} history isn't set up.`);
  return open();
}
