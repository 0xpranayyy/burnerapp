// The engine's only way out to the internet. Swift makes the request; nothing here has sockets of its own.
import { SignerError } from './errors';

export interface Reply { status: number; body: string }
const pending = new Map<number, { resolve: (r: Reply) => void; reject: (e: Error) => void }>();
let nextId = 1;

export function fetchDone(id: number, status: number, body: string | null) {
  const waiting = pending.get(id);
  pending.delete(id);
  if (!waiting) return;
  if (body === null) waiting.reject(new SignerError('NETWORK', 'The connection failed.'));
  else waiting.resolve({ status, body });
}

export function http(url: string, options: { method?: string; headers?: Record<string, string>; body?: unknown; seconds?: number } = {}): Promise<Reply> {
  if (!url.startsWith('https://')) return Promise.reject(new SignerError('NETWORK', 'Only secure addresses are allowed.'));
  return new Promise((resolve, reject) => {
    const id = nextId++;
    pending.set(id, { resolve, reject });
    globalThis.__native.fetch(id, JSON.stringify({
      url,
      method: options.method ?? 'GET',
      headers: { ...(options.body === undefined ? {} : { 'Content-Type': 'application/json' }), ...options.headers },
      body: options.body === undefined ? null : JSON.stringify(options.body),
      // How long to wait in all. Swift keeps time, because nothing here can.
      seconds: options.seconds ?? 20,
    }));
  });
}

export async function getJSON<T = any>(url: string, headers?: Record<string, string>, seconds?: number): Promise<T> {
  const { status, body } = await http(url, { headers, seconds });
  if (status !== 200) throw new SignerError('NETWORK', `${url.split('/')[2]} answered ${status}.`);
  try {
    return JSON.parse(body);
  } catch {
    throw new SignerError('NETWORK', `${url.split('/')[2]} sent something unreadable.`);
  }
}
