// JavaScriptCore is a bare language runtime: no crypto, TextEncoder or console.
// These are the only web APIs the bundled libraries touch.

interface NativeHost {
  /** Send one APDU to the card. The reply arrives through `Signer.transceiveDone`. */
  transceive(id: number, hex: string): void;
  /** Secure random bytes, as hex. */
  random(length: number): string;
  /** Deliver the JSON result of `Signer.call`. */
  complete(callId: number, json: string): void;
  /** Make a web request. The reply arrives through `Signer.fetchDone`. */
  fetch(id: number, json: string): void;
}

declare global {
  // eslint-disable-next-line no-var
  var __native: NativeHost;
}

const g = globalThis as any;

class Utf8Encoder {
  readonly encoding = 'utf-8';
  encode(input = ''): Uint8Array {
    const out: number[] = [];
    for (const char of String(input)) {
      let c = char.codePointAt(0)!;
      if (c >= 0xd800 && c <= 0xdfff) c = 0xfffd; // lone surrogate
      if (c < 0x80) out.push(c);
      else if (c < 0x800) out.push(0xc0 | (c >> 6), 0x80 | (c & 63));
      else if (c < 0x10000) out.push(0xe0 | (c >> 12), 0x80 | ((c >> 6) & 63), 0x80 | (c & 63));
      else out.push(0xf0 | (c >> 18), 0x80 | ((c >> 12) & 63), 0x80 | ((c >> 6) & 63), 0x80 | (c & 63));
    }
    return Uint8Array.from(out);
  }
}

class Utf8Decoder {
  readonly encoding = 'utf-8';
  decode(input?: ArrayBuffer | ArrayBufferView): string {
    if (!input) return '';
    const bytes = input instanceof ArrayBuffer
      ? new Uint8Array(input)
      : new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
    let hex = '';
    for (const b of bytes) hex += '%' + b.toString(16).padStart(2, '0');
    return decodeURIComponent(hex);
  }
}

// libBurner decodes the wallet name from the card with atob.
const B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
function atobShim(input: string): string {
  let out = '';
  let bits = 0;
  let count = 0;
  for (const c of String(input).replace(/[\s=]/g, '')) {
    const v = B64.indexOf(c);
    if (v < 0) throw new Error('Invalid base64.');
    bits = (bits << 6) | v;
    count += 6;
    if (count >= 8) {
      count -= 8;
      out += String.fromCharCode((bits >> count) & 255);
    }
  }
  return out;
}

// Libraries use timers only to step aside for a moment, never to measure time.
g.setTimeout ??= (f: () => void) => { void Promise.resolve().then(f); return 0; };
g.clearTimeout ??= () => {};

g.self ??= g;
g.atob ??= atobShim;
g.TextEncoder ??= Utf8Encoder;
g.TextDecoder ??= Utf8Decoder;
g.console ??= { log() {}, info() {}, warn() {}, error() {}, debug() {} };
g.crypto ??= {
  getRandomValues<T extends ArrayBufferView>(view: T): T {
    const bytes = new Uint8Array(view.buffer, view.byteOffset, view.byteLength);
    const hex = g.__native.random(bytes.length) as string;
    if (typeof hex !== 'string' || hex.length !== bytes.length * 2) throw new Error('Secure random is unavailable.');
    for (let i = 0; i < bytes.length; i++) bytes[i] = parseInt(hex.substr(i * 2, 2), 16);
    return view;
  },
};

export {};
