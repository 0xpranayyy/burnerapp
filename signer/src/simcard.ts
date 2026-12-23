// A pretend Burner for the simulator and tests. Debug builds only.
// It speaks the same APDUs as a real card, so everything above the radio is exercised.
// It is written from libHaLo's encoder, NOT from a real card: it proves our side, not the hardware.
import './shim';
import { cbc } from '@noble/ciphers/aes';
import { secp256k1 } from '@noble/curves/secp256k1';
import { sha256 } from '@noble/hashes/sha2';
import { Buffer } from 'buffer';

// Well-known throwaway keys (Hardhat accounts 0 and 1). Never fund them.
const KEYS = [
  'ac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80',
  '59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d',
];
const PIN_DIGEST_123456 = '64f71406318865753096509575b6c55a';

interface Card {
  key: string; slot: number; failures: number; lockByte: number | null; graffiti: string | null; latch: string | null; pinDigest: string; locked: boolean; signs: number;
}
const card: Card = {
  key: KEYS[0]!, slot: 8, failures: 0, lockByte: null, graffiti: 'RW1iZXI=6000', latch: null, pinDigest: PIN_DIGEST_123456, locked: false, signs: 0,
};

const b = (hex: string) => Buffer.from(hex, 'hex');
const ok = (data: Buffer) => Buffer.concat([data, b('9000')]);
const fail = (code: number) => Buffer.from([0xe1, code, 0x90, 0x00]);
const tlv = (data: Buffer) => Buffer.concat([Buffer.from([data.length]), data]);
const absent = (code: number) => Buffer.from([0xff, code]);

function respond(apdu: Buffer): Buffer {
  if (apdu[1] === 0xa4) return b('9000'); // SELECT
  if (apdu[0] !== 0xb0 || apdu[1] !== 0x51) return b('6d00');
  const cmd = apdu.subarray(5, 5 + apdu[4]!);
  const compressed = Buffer.from(secp256k1.getPublicKey(card.key, true));

  if (cmd[0] === 0x14) {
    const parts: Buffer[] = [];
    for (let i = 1; i < cmd.length; i += 2) {
      const [type, index] = [cmd[i]!, cmd[i + 1]!];
      const mine = index === card.slot;
      if (type === 0x05) parts.push(mine || index === 2 ? tlv(compressed) : absent(2));
      else if (type === 0x02) parts.push(mine ? tlv(Buffer.alloc(70, 1)) : absent(2));
      else if (type === 0x04) parts.push(tlv(Buffer.from([card.failures])));
      else if (type === 0x06) parts.push(card.lockByte === 0xff ? absent(5) : tlv(Buffer.from([card.lockByte ?? (card.locked ? 0x02 : 0x11)])));
      else if (type === 0x22) parts.push(card.graffiti ? tlv(Buffer.from(card.graffiti)) : Buffer.from([0]));
      else if (type === 0x20) parts.push(card.latch && index === 2 ? tlv(b(card.latch)) : absent(3));
      else return fail(0x0d);
    }
    return ok(Buffer.concat(parts));
  }

  if (cmd[0] === 0xa2) {
    const keyNo = cmd[1]!;
    if (keyNo !== card.slot) return fail(0x0a);
    if (card.locked) return fail(0x21);
    const digest = cmd.subarray(2, 34);
    const expected = Buffer.from(sha256(Buffer.concat([
      Buffer.from([0x19]), Buffer.from('Password authentication:\n'), Buffer.from([keyNo]), digest, b(card.pinDigest),
    ])));
    if (!expected.equals(cmd.subarray(34, 66))) {
      card.failures++;
      return fail(0x11);
    }
    card.failures = 0;
    card.signs++;
    // Real cards don't normalise s, so alternate between the low and high form.
    const sig = secp256k1.sign(digest, card.key);
    const s = card.signs % 2 ? sig.s : secp256k1.CURVE.n - sig.s;
    const der = Buffer.from(new secp256k1.Signature(sig.r, s).toDERRawBytes());
    return ok(Buffer.concat([der, Buffer.from(secp256k1.getPublicKey(card.key, false))]));
  }
  if (cmd[0] === 0xa5) {
    const [keyNo, sealed, proof] = [cmd[1]!, cmd.subarray(2, 34), cmd.subarray(34, 66)];
    if (keyNo !== card.slot) return fail(0x0a);
    if (card.locked) return fail(0x21);
    const expected = Buffer.from(sha256(Buffer.concat([
      Buffer.from([0x19]), Buffer.from('Replace password auth:\n'), Buffer.from([keyNo]), sealed, b(card.pinDigest),
    ])));
    if (!expected.equals(proof)) {
      card.failures++;
      return fail(0x11);
    }
    const opened = Buffer.from(cbc(Uint8Array.from(b(card.pinDigest)), new Uint8Array(16), { disablePadding: true }).decrypt(Uint8Array.from(sealed)));
    const next = opened.subarray(16);
    if (!Buffer.from(sha256(next)).subarray(0, 16).equals(opened.subarray(0, 16))) return fail(0x0d);
    card.pinDigest = next.toString('hex');
    card.failures = 0;
    return ok(Buffer.from([1]));
  }
  return fail(0x01);
}

(globalThis as any).SimCard = {
  KEYS,
  configure: (patch: Partial<Card>) => void Object.assign(card, patch),
  state: () => ({ ...card }),
  transceive: (hex: string) => respond(b(hex)).toString('hex'),
};
