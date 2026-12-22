// esbuild replaces free references to these names in every bundled module.
import './shim';
import { Buffer } from 'buffer';
export { Buffer };
export const process = { env: {} as Record<string, string>, version: '', nextTick: (f: () => void) => void Promise.resolve().then(f) };
