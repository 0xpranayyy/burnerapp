import assert from 'node:assert/strict';
import { build } from 'esbuild';
import test from 'node:test';
import { verifyTypedData } from 'viem';
import { ME, NOW, boot, permit, pinDigest } from './harness.mjs';

const json = JSON.stringify(permit());
const signCommands = (h) => h.sent.filter((apdu) => apdu.startsWith('b0510000') && apdu.slice(10, 12) === 'a2');

async function ready() {
  const h = boot();
  const wallet = (await h.call('connect')).value;
  const { digest } = (await h.call('review', { json, wallet: wallet.address, now: NOW })).value;
  const sign = (over = {}) => h.call('sign', { json, digest, wallet, pinDigest: pinDigest('123456'), ...over });
  return { ...h, wallet, digest, sign };
}

test('reads the wallet from a card', async () => {
  const { wallet } = await ready();
  assert.equal(wallet.address, ME);
  assert.equal(wallet.keyNumber, 8);
  assert.equal(wallet.name, 'Ember');
  assert.equal(wallet.theme, 'galaxy');
});

test('signs, and an outside verifier agrees, whichever form of s the card returns', async () => {
  const h = await ready();
  for (let i = 0; i < 4; i++) {
    const { value } = await h.sign();
    assert.ok(await verifyTypedData({ ...permit(), address: ME, signature: value.signature }));
  }
});

test('verify rejects a changed message, a changed signature and a different address', async () => {
  const h = await ready();
  const { signature } = (await h.sign()).value;
  const check = async (over) => (await h.call('verify', { json, address: ME, signature, ...over })).value.valid;
  assert.equal(await check({}), true);
  assert.equal(await check({ json: JSON.stringify(permit({ value: '25000001' })) }), false);
  assert.equal(await check({ signature: signature.replace(/^0x./, (m) => (m === '0x1' ? '0x2' : '0x1')) }), false);
  assert.equal(await check({ signature: '0x' }), false);
  assert.equal(await check({ address: '0x70997970C51812dc3A010C7d01b50e0d17dc79C8' }), false);
});

test('a wrong PIN is sent once and never retried', async () => {
  const h = await ready();
  const r = await h.sign({ pinDigest: pinDigest('000000') });
  assert.equal(r.error.code, 'WRONG_PIN');
  assert.equal(signCommands(h).length, 1);
  assert.equal(h.sim.state().failures, 1);
  assert.ok((await h.sign()).value.signature);
  assert.equal(h.sim.state().failures, 0);
});

test('a different card never receives a PIN', async () => {
  const h = await ready();
  h.sim.configure({ key: h.sim.KEYS[1] });
  assert.equal((await h.sign()).error.code, 'WRONG_CARD');
  assert.equal(signCommands(h).length, 0);
});

test('a locked card, or one with several failures, never receives a PIN', async () => {
  const h = await ready();
  h.sim.configure({ locked: true });
  assert.equal((await h.sign()).error.code, 'LOCKED');
  h.sim.configure({ locked: false, failures: 10 });
  assert.equal((await h.sign()).error.code, 'LOCKED');
  assert.equal(signCommands(h).length, 0);
  h.sim.configure({ failures: 9 });
  assert.ok((await h.sign()).value);
});

test('each lock state is told apart, and none that is blocked receives a PIN', async () => {
  const h = await ready();
  const health = async () => (await h.call('health', { wallet: h.wallet })).value;
  for (const [lockByte, failures, words] of [
    [0x12, 6, /last try.*6 wrong PINs/], [0x02, 6, /paused.*6 wrong PINs/], [0x03, 12, /paused/], [0x04, 20, /for good/],
  ]) {
    h.sim.configure({ lockByte, failures });
    const { error } = await h.sign();
    assert.equal(error.code, 'LOCKED');
    assert.match(error.message, words);
    assert.equal((await health()).problem, error.message);
  }
  assert.equal(signCommands(h).length, 0);
  // Burner's rule is the level alone, and a card that can't report a level still reports its count.
  for (const lockByte of [0x01, 0x11, 0xff]) {
    h.sim.configure({ lockByte, failures: 0 });
    assert.equal((await health()).problem, null);
    assert.ok((await h.sign()).value);
  }
});

test('losing the card mid-tap reports it, without retrying', async () => {
  const h = await ready();
  h.setTamper((apdu) => (apdu.slice(10, 12) === 'a2' ? 'LOST' : null));
  assert.equal((await h.sign()).error.code, 'TAG_LOST');
  assert.equal(signCommands(h).length, 1);
  h.setTamper(null);
  assert.ok((await h.sign()).value);
});

test('a signature from another key is rejected', async () => {
  const h = await ready();
  h.setTamper((apdu) => {
    if (apdu.slice(10, 12) === 'a2') h.sim.configure({ key: h.sim.KEYS[1] });
    return null;
  });
  const r = await h.sign();
  assert.ok(r.error, 'must not return a signature');
});

test("refuses to sign a request that isn't the one reviewed", async () => {
  const h = await ready();
  const r = await h.sign({ json: JSON.stringify(permit({ value: '99' })) });
  assert.equal(r.error.code, 'UNEXPECTED');
  assert.equal(signCommands(h).length, 0);
});

test('explains cards that are not set up, and tags that are not Burners', async () => {
  const h = boot();
  h.sim.configure({ graffiti: null });
  assert.equal((await h.call('connect')).error.code, 'NOT_SET_UP');
  h.setTamper(() => '6a82');
  assert.equal((await h.call('connect')).error.code, 'NOT_BURNER');
});

const pinCommands = (h) => h.sent.filter((apdu) => apdu.slice(10, 12) === 'a5');

test('a PIN change sends exactly what libHaLo would', async () => {
  // Node can't load libHaLo's package as published, so bundle it, with Node's own crypto, and nothing of ours.
  const bundle = await build({
    stdin: { contents: "export { execHaloCmdRN } from '@arx-research/libhalo/api/react-native';", resolveDir: new URL('..', import.meta.url).pathname },
    bundle: true, write: false, platform: 'node', format: 'cjs', logLevel: 'silent',
  });
  const library = { exports: {} };
  new Function('module', 'exports', 'require', bundle.outputFiles[0].text)(library, library.exports, process.getBuiltinModule('module').createRequire(import.meta.url));
  const { execHaloCmdRN } = library.exports;
  let theirs;
  const manager = { isoDepHandler: { transceive: async (bytes) => {
    const hex = Buffer.from(bytes).toString('hex');
    if (hex.slice(10, 12) === 'a5') theirs = hex;
    return hex.startsWith('00a4') ? [0x90, 0x00] : [0x01, 0x90, 0x00];
  } } };
  await execHaloCmdRN(manager, { name: 'replace_password', keyNo: 8, currentPassword: '123456', newPassword: '804172' });
  const h = await ready();
  assert.deepEqual((await h.call('changePin', { wallet: h.wallet, current: pinDigest('123456'), next: pinDigest('804172') })).value, {});
  assert.ok(theirs);
  assert.deepEqual(pinCommands(h), [theirs]);
});

test('after a PIN change only the new PIN signs', async () => {
  const h = await ready();
  await h.call('changePin', { wallet: h.wallet, current: pinDigest('123456'), next: pinDigest('804172') });
  assert.equal((await h.sign()).error.code, 'WRONG_PIN');
  assert.ok((await h.sign({ pinDigest: pinDigest('804172') })).value.signature);
});

test('a PIN change is never sent to the wrong card, a locked card, or twice', async () => {
  const change = (h, current = '123456', next = '804172') => h.call('changePin', { wallet: h.wallet, current: pinDigest(current), next: pinDigest(next) });
  const wrong = await ready();
  assert.equal((await change(wrong, '000000')).error.code, 'WRONG_PIN');
  assert.equal(pinCommands(wrong).length, 1);
  assert.equal((await change(wrong, '804172')).error.code, 'INVALID');

  const other = await ready();
  other.sim.configure({ key: other.sim.KEYS[1] });
  assert.equal((await change(other)).error.code, 'WRONG_CARD');
  const locked = await ready();
  locked.sim.configure({ lockByte: 0x02 });
  assert.equal((await change(locked)).error.code, 'LOCKED');
  assert.equal(pinCommands(other).length + pinCommands(locked).length, 0);
});

test('a card that leaves mid-change is reported as unsure, not as failed', async () => {
  const h = await ready();
  h.setTamper((hex) => (hex.slice(10, 12) === 'a5' ? 'LOST' : null));
  const r = await h.call('changePin', { wallet: h.wallet, current: pinDigest('123456'), next: pinDigest('804172') });
  assert.equal(r.error.code, 'PIN_UNSURE');
  assert.equal(pinCommands(h).length, 1);
});
