// The networks we support, and how to reach them. BurnerOS covers the first four and the test networks.
// The card signs the same way for all of them, and the address is the same too.
import { createPublicClient, custom, type Chain, type Address, type Hex, type PublicClient } from 'viem';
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
  /** Run by someone else, for when the first can't answer. */
  backup: string | null;
  /** The least worth offering validators, in wei. Some nodes suggest next to nothing, and Polygon refuses less than this. */
  minTip: bigint;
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

/** Each network's own server where there is one. */
const BACKUPS: Record<string, string> = {
  'ethereum-rpc': 'https://eth.drpc.org',
  'base-rpc': 'https://mainnet.base.org',
  'optimism-rpc': 'https://mainnet.optimism.io',
  'arbitrum-one-rpc': 'https://arb1.arbitrum.io/rpc',
  'polygon-bor-rpc': 'https://polygon.drpc.org',
  'bsc-rpc': 'https://bsc-dataseed.bnbchain.org',
  'avalanche-c-chain-rpc': 'https://api.avax.network/ext/bc/C/rpc',
  'gnosis-rpc': 'https://rpc.gnosischain.com',
  'unichain-rpc': 'https://mainnet.unichain.org',
  'linea-rpc': 'https://rpc.linea.build',
  'ethereum-sepolia-rpc': 'https://sepolia.drpc.org',
  'base-sepolia-rpc': 'https://sepolia.base.org',
};
const MIN_TIPS: Record<number, bigint> = { 1: 50_000_000n, 56: 50_000_000n, 137: 25_000_000_000n };

const network = (
  chain: Chain, rpc: string, explorer: string, prices: string | null, openIndexer: string | null, hasDataFee = false,
  native = ether, isIndexed = true,
): Network => ({
  id: chain.id, chain, rpc: `https://${rpc}.publicnode.com`, backup: BACKUPS[rpc] ?? null, minTip: MIN_TIPS[chain.id] ?? 0n,
  explorer, prices, openIndexer, hasDataFee, coin: native, isIndexed,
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

/** Lets names that live offchain or on another network (like base.eth) resolve. */
const ccipRead = {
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

const clients = new Map<number, PublicClient>();

/**
 * True when the server couldn't or wouldn't answer, as opposed to the network saying no.
 * publicnode, for one, won't look up new transactions on Arbitrum and Optimism.
 */
const isServerTrouble = (error: unknown) => {
  if (!(error instanceof RpcError)) return true;
  if (error.code === 3 || /revert|insufficient|nonce|underpriced|already known/i.test(error.message)) return false;
  return [-32601, -32005, 429].includes(error.code)
    || /personal token|archive|rate limit|too many|capacity|quota|unauthori[sz]ed|forbidden|timed? ?out|not available|try again/i.test(error.message);
};

export function clientFor({ id, chain, rpc, backup }: Network): PublicClient {
  const existing = clients.get(id);
  if (existing) return existing;
  let call = 1;
  const client = createPublicClient({
    chain,
    ccipRead, // it has to go in here: viem's own actions don't see it if it's added later
    transport: custom({
      async request({ method, params }: { method: string; params?: unknown }) {
        const ask = async (url: string) => {
          const { status, body } = await http(url, { method: 'POST', body: { jsonrpc: '2.0', id: call++, method, params: params ?? [] } });
          let reply: any;
          try {
            reply = JSON.parse(body);
          } catch { /* handled below */ }
          if (reply?.error) throw new RpcError(reply.error.code, String(reply.error.message), reply.error.data);
          if (typeof reply !== 'object' || reply === null || !('result' in reply)) throw new SignerError('NETWORK', `${chain.name} answered ${status}.`);
          return reply.result;
        };
        try {
          return await ask(rpc);
        } catch (error) {
          // Safe for sending too: the same signed transaction can only ever happen once.
          if (!backup || !isServerTrouble(error)) throw error;
          return ask(backup).catch((second) => { throw isServerTrouble(second) ? error : second; });
        }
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
