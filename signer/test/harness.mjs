// Runs the shipped bundle in a bare VM context: no crypto, TextEncoder, console or timers,
// which is what JavaScriptCore gives us on the phone.
import { randomBytes, pbkdf2Sync } from 'node:crypto';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const load = (name) => readFileSync(new URL(`../../ios/Matchhead/Resources/${name}`, import.meta.url), 'utf8');
const [signerJS, simJS] = [new vm.Script(load('signer.js')), new vm.Script(load('simcard.js'))];

export const pinDigest = (pin) => pbkdf2Sync(pin, 'HaLoChipSalt', 5000, 16, 'sha512').toString('hex');

/** `web` answers requests: ({ url, method, headers, body }) => ({ status, body }), or throws when offline. */
export function boot(web = () => { throw new Error('offline'); }) {
  const calls = new Map();
  const sent = [];
  const requests = [];
  let tamper = null;
  let next = 1;

  const simContext = vm.createContext({ __native: { random: (n) => randomBytes(n).toString('hex') } });
  simJS.runInContext(simContext);
  const sim = simContext.SimCard;

  const context = vm.createContext({
    __native: {
      random: (n) => randomBytes(n).toString('hex'),
      complete: (id, json) => { calls.get(id)?.(JSON.parse(json)); calls.delete(id); },
      fetch: (id, json) => {
        const request = JSON.parse(json);
        requests.push(request);
        (async () => web(request))().then(
          ({ status = 200, body }) => context.Signer.fetchDone(id, status, typeof body === 'string' ? body : JSON.stringify(body)),
          () => context.Signer.fetchDone(id, 0, null),
        );
      },
      transceive: (id, hex) => {
        sent.push(hex);
        setImmediate(() => {
          const reply = tamper?.(hex) ?? sim.transceive(hex);
          if (reply === 'LOST') context.Signer.transceiveDone(id, null, 'TAG_LOST');
          else context.Signer.transceiveDone(id, reply, null);
        });
      },
    },
  });
  signerJS.runInContext(context);

  const call = (method, args = {}) => new Promise((resolve) => {
    calls.set(next, resolve);
    context.Signer.call(next++, method, JSON.stringify(args));
  });
  return { call, sim, sent, requests, context, setTamper: (f) => { tamper = f; } };
}

export const NOW = 1_800_000_000;
export const ME = '0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266';
export const SPENDER = '0x70997970C51812dc3A010C7d01b50e0d17dc79C8';
export const USDC_BASE = '0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913';

export const permit = (message = {}, domain = {}) => ({
  domain: { name: 'USD Coin', version: '2', chainId: 8453, verifyingContract: USDC_BASE, ...domain },
  types: { Permit: [
    { name: 'owner', type: 'address' }, { name: 'spender', type: 'address' }, { name: 'value', type: 'uint256' },
    { name: 'nonce', type: 'uint256' }, { name: 'deadline', type: 'uint256' },
  ] },
  primaryType: 'Permit',
  message: { owner: ME, spender: SPENDER, value: '25000000', nonce: '0', deadline: String(NOW + 3600), ...message },
});
