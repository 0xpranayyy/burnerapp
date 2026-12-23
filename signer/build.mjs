// Bundles the signer (and a debug-only simulated card) into plain scripts for JavaScriptCore.
import { build } from 'esbuild';
import { writeLicences } from './licences.mjs';

const out = new URL('../ios/Matchhead/Resources/', import.meta.url).pathname;

const common = {
  bundle: true,
  format: 'iife',
  platform: 'browser',
  target: 'safari17',
  minify: true,
  legalComments: 'none',
  define: { 'process.env.NODE_ENV': '"production"', global: 'globalThis' },
  inject: ['src/inject.ts'],
  alias: { crypto: './src/no-node-crypto.ts', 'rpc-websockets': './src/no-websockets.ts' },
  logLevel: 'warning',
};

const { metafile } = await build({ ...common, entryPoints: ['src/index.ts'], outfile: `${out}signer.js`, metafile: true });
writeLicences(metafile, `${out}licences.json`);
await build({ ...common, entryPoints: ['src/simcard.ts'], outfile: `${out}simcard.js` });
