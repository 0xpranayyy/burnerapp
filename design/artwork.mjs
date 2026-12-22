// Source of the app's illustrations: flat comic objects with one ink line weight.
// `node artwork.mjs` writes them into the asset catalog as separate layers, so the app can move each one.
import { mkdirSync, writeFileSync } from 'node:fs';

const INK = '#141414';
const W = 4; // line weight in a 240pt box
const p = (d, fill, extra = '') => `<path d="${d}" fill="${fill}" stroke="${INK}" stroke-width="${W}" stroke-linejoin="round" stroke-linecap="round" ${extra}/>`;
const line = (d, w = W, c = INK) => `<path d="${d}" fill="none" stroke="${c}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"/>`;
const flat = (d, fill) => `<path d="${d}" fill="${fill}"/>`;
const ell = (x, y, rx, ry, fill, w = W) => `<ellipse cx="${x}" cy="${y}" rx="${rx}" ry="${ry}" fill="${fill}" stroke="${INK}" stroke-width="${w}"/>`;

const FLAME = 'M0 -46 C 6 -28 30 -18 30 10 C 30 30 16 42 0 42 C -16 42 -30 30 -30 10 C -30 -4 -20 -10 -16 -24 C -10 -18 -6 -14 -6 -8 C 0 -18 2 -32 0 -46 Z';
const EMBER = 'M1 -6 C 4 4 15 8 15 22 C 15 34 8 40 0 40 C -8 40 -15 34 -15 24 C -15 14 -3 8 1 -6 Z';
const flame = (x, y, s, a = '#FF7A3D', b = '#FFE27A') =>
  `<g transform="translate(${x} ${y}) scale(${s})">${p(FLAME, a, '')}${flat(EMBER, b)}</g>`;

const coin = (x, y, face = '#FFD85C', edge = '#D79A22') =>
  p(`M${x - 34} ${y} v12 a34 17 0 0 0 68 0 v-12 Z`, edge) + ell(x, y, 34, 17, face) +
  `<ellipse cx="${x}" cy="${y}" rx="22" ry="10" fill="none" stroke="${INK}" stroke-width="3"/>`;

export const layers = {
  // The Burner card: recoloured in the app by swapping the image tint underneath is impossible with ink lines,
  // so the card body is its own template layer.
  card_body: `<path d="M44 78 L170 34 q12 -4 17 8 L226 146 q5 12 -8 17 L92 206 q-12 4 -17 -8 L36 95 q-4 -12 8 -17 Z" fill="#000"/>`,
  card_ink: line('M44 78 L170 34 q12 -4 17 8 L226 146 q5 12 -8 17 L92 206 q-12 4 -17 -8 L36 95 q-4 -12 8 -17 Z') +
    `<g transform="translate(133 120) rotate(-19) scale(1.05)">${p(FLAME, '#FFFDF6')}${flat(EMBER, INK)}</g>` +
    line('M62 98 l22 -8 M66 110 l14 -5', 5) + line('M182 146 q10 -12 4 -26 M194 150 q15 -18 6 -39', 4),

  // A stack of coins: tokens someone wants to spend.
  coins: coin(84, 176) + coin(90, 158) + coin(82, 140) + coin(158, 184, '#FFF3C9', '#E4C46A') + coin(152, 166, '#FFF3C9', '#E4C46A'),
  // A tap that pours them out: an open-ended permission.
  tap: p('M60 40 h72 q38 0 38 38 v22 h-38 v-14 q0 -8 -8 -8 h-64 Z', '#C9D2DC') + p('M44 32 h18 v54 h-18 Z', '#8C98A6') +
    p('M126 100 h50 v14 h-50 Z', '#8C98A6') + p('M88 22 h16 v18 h-16 Z', '#8C98A6') + p('M66 10 h60 q8 0 8 7 t-8 7 h-60 q-8 0 -8 -7 t8 -7 Z', '#F2503B') +
    line('M72 52 h50 q26 2 32 24', 3, '#FFFFFF'),
  drip: `<g transform="translate(150 132)">${p('M0 -16 C 8 -2 13 4 13 12 A 13 13 0 0 1 -13 12 C -13 4 -8 -2 0 -16 Z', '#FFD85C')}</g>`,

  // An envelope: a transfer on its way.
  envelope: p('M34 92 L186 62 L206 164 L54 194 Z', '#FFF6E3') + p('M34 92 L186 62 L128 136 Q121 141 113 139 Z', '#FFE3B0') +
    line('M54 194 L104 136 M206 164 L138 128') + `<g transform="translate(121 128) rotate(-11)">${ell(0, 0, 19, 19, '#F2503B')}<g transform="scale(.27) translate(0 0)">${flat(FLAME, '#FFF6E3')}</g></g>`,
  wings: ['translate(46 88) rotate(-14)', 'translate(178 60) scale(-1 1) rotate(-38)'].map((t) => `<g transform="${t}">` +
    p('M10 6 C -6 8 -26 0 -30 -12 C -22 -10 -16 -10 -12 -12 C -28 -18 -40 -32 -40 -46 C -30 -40 -22 -38 -16 -38 C -28 -48 -34 -62 -30 -76 C -12 -70 14 -48 20 -4 Z', '#FFFFFF') +
    line('M-12 -12 q8 -1 13 -5 M-16 -38 q9 1 15 -1', 3) + '</g>').join(''),

  // A letter and pen: a message to sign.
  letter: p('M50 40 L168 28 L184 186 L66 198 Z', '#FFFDF6') + line('M72 68 l74 -8 M75 92 l84 -9 M77 116 l64 -7', 5, '#9FB2C4') +
    line('M82 164 c 8 -22 16 -16 12 -2 c -3 11 8 10 14 -4 c 4 -9 10 -3 8 4 c -1 6 10 4 18 -6', 5, '#2A5FA8'),
  pen: `<g transform="translate(166 146) rotate(38)">${p('M-11 -92 h22 v96 h-22 Z', '#F2503B')}${p('M-11 4 h22 L0 38 Z', '#FFE3B0')}${flat('M-5 23 h10 L0 38 Z', INK)}${p('M-11 -92 h22 v16 h-22 Z', '#FFD85C')}${line('M-3 -66 v58', 3, '#FFC2B5')}</g>`,

  // A wrapped box nobody can see into.
  box: p('M40 96 L118 124 V214 L40 184 Z', '#B77BD6') + p('M118 124 L204 92 V178 L118 214 Z', '#8E4FB5') + p('M40 96 L126 66 L204 92 L118 124 Z', '#D9A6F0') +
    `<g transform="translate(161 153) skewY(-20)">${line('M-15 -14 a15 15 0 1 1 22 13 q-7 4 -7 13', 10, '#FFE27A')}<circle cx="0" cy="28" r="6" fill="#FFE27A"/></g>`,
  smoke: p('M92 58 c -18 0 -24 -20 -8 -28 c -4 -20 24 -28 32 -12 c 14 -10 32 4 24 18 c 14 6 8 26 -8 24 c -10 8 -30 8 -40 -2 Z', '#4A3A57') +
    line('M96 42 q6 -10 14 -4 M118 30 q8 -2 9 7', 3, '#8B78A0'),

  // Scissors and a cut cord: taking a permission back.
  cord: line('M8 142 C 40 120 66 158 104 138', 16) + line('M8 142 C 40 120 66 158 104 138', 9, '#FFD85C') +
    line('M140 152 C 172 134 196 168 232 146', 16) + line('M140 152 C 172 134 196 168 232 146', 9, '#FFD85C'),
  scissors: `<g transform="translate(122 146)">${p('M-5 2 L-46 -108 q18 4 22 14 L12 -6 Z', '#DDE4EA')}${p('M5 2 L46 -108 q-18 4 -22 14 L-12 -6 Z', '#C2CCD6')}` +
    [[-25, 24], [25, -24]].map(([x, r]) => `<g transform="translate(${x} 40) rotate(${r})">` +
      '<ellipse rx="16" ry="23" fill="none" stroke="#141414" stroke-width="18"/><ellipse rx="16" ry="23" fill="none" stroke="#F2503B" stroke-width="10"/></g>').join('') +
    `${ell(0, -8, 5, 5, '#141414', 0)}</g>`,

  // Onboarding.
  matchbook: p('M56 84 L160 64 L182 176 L78 198 Z', '#F7E9C3') + p('M56 84 L160 64 L166 96 L62 116 Z', '#F2503B') + p('M74 176 L178 155 L182 176 L78 198 Z', '#5B4A42') +
    line('M92 188 l66 -13', 3, '#A08D80') + `<g transform="translate(121 138) rotate(-11) scale(.62)">${flat(FLAME, '#FF7A3D')}${flat(EMBER, '#FFE27A')}</g>`,
  // The match head and the foot of the flame sit at the centre of the box, so the app can place them by offset.
  match: `<g transform="translate(120 121)">${p('M-5 0 h10 v84 h-10 Z', '#E8C98A')}${p('M-9 -12 a9 12 0 0 1 18 0 v10 a9 10 0 0 1 -18 0 Z', '#B8321F')}</g>`,
  flame: flame(120, 90, 0.86),
  phone: p('M70 26 q0 -16 16 -16 h68 q16 0 16 16 v188 q0 16 -16 16 h-68 q-16 0 -16 -16 Z', '#2B2B2E') + p('M79 30 q0 -11 11 -11 h60 q11 0 11 11 v180 q0 11 -11 11 h-60 q-11 0 -11 -11 Z', '#FFF6E3') +
    `<rect x="106" y="25" width="28" height="9" rx="4.5" fill="${INK}"/>` + p('M90 62 h60 v44 h-60 Z', '#FFD3E4') + line('M92 122 h56 M92 138 h38', 5, '#C9B79C') +
    p('M90 174 q0 -13 13 -13 h34 q13 0 13 13 t-13 13 h-34 q-13 0 -13 -13 Z', '#F2503B') + line('M112 174 l6 6 l11 -12', 4, '#FFFFFF'),
  waves: line('M18 92 q-14 28 0 56 M36 102 q-9 18 0 36', 6) + line('M222 92 q14 28 0 56 M204 102 q9 18 0 36', 6),
  // Setting up the lock. The shackle sits behind the body, so the app can lift it.
  shackle: line('M84 122 V84 a36 36 0 0 1 72 0 V122', 27) + line('M84 122 V84 a36 36 0 0 1 72 0 V122', 19, '#C9D2DC') + line('M81 88 q0 -28 24 -36', 4, '#FFFFFF'),
  padlock: p('M60 108 h120 q12 0 12 12 v76 q0 14 -14 14 h-116 q-14 0 -14 -14 v-76 q0 -12 12 -12 Z', '#FFD85C') + p('M48 178 h144 v18 q0 14 -14 14 h-116 q-14 0 -14 -14 Z', '#E8A92E') +
    `<g transform="translate(120 146) scale(.6)">${flat(FLAME, INK)}</g>` + line('M62 122 h34', 5, '#FFF3C9'),
  bell: ell(120, 40, 11, 11, '#E8A92E') + p('M120 48 C 162 48 172 82 172 114 C 172 140 182 150 194 162 q4 12 -8 12 H54 q-12 0 -8 -12 C 58 150 68 140 68 114 C 68 82 78 48 120 48 Z', '#FFD85C') +
    p('M52 156 h136 l6 6 q4 12 -8 12 H54 q-12 0 -8 -12 Z', '#E8A92E') + line('M86 112 q0 -30 18 -42', 6, '#FFF3C9'),
  clapper: p('M98 170 h44 a22 24 0 0 1 -44 0 Z', '#F2503B'),
  rings: line('M38 74 q-14 22 -8 48 M18 66 q-18 32 -10 66', 6, '#FFFFFF') + line('M202 74 q14 22 8 48 M222 66 q18 32 10 66', 6, '#FFFFFF'),
  // The glass is empty: the app draws what you see through it. Its centre is the centre of the box.
  lens: `<g transform="translate(120 120)">${p('M40 52 l12 -12 l50 52 q6 8 -1 13 t-13 0 Z', '#F2503B')}<circle r="60" fill="none" stroke="${INK}" stroke-width="16"/><circle r="60" fill="none" stroke="#C9D2DC" stroke-width="9"/>${line('M-48 -16 a51 51 0 0 1 14 -22', 4, '#FFFFFF')}</g>`,
};

export const svg = (body, viewBox = '-14 -14 268 268') =>
  `<svg xmlns="http://www.w3.org/2000/svg" width="268" height="268" viewBox="${viewBox}">${body}</svg>\n`;

export const icon = `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
  <defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FF8FBC"/><stop offset="1" stop-color="#F2578F"/></linearGradient></defs>
  <rect width="1024" height="1024" fill="url(#g)"/><g transform="translate(512 526) scale(7.4)">${p(FLAME, '#FF7A3D')}${flat(EMBER, '#FFE27A')}</g></svg>`;

if (import.meta.url === `file://${process.argv[1]}`) {
  const root = new URL('../ios/Matchhead/Assets.xcassets/Art/', import.meta.url).pathname;
  mkdirSync(root, { recursive: true });
  writeFileSync(`${root}Contents.json`, JSON.stringify({ info: { author: 'xcode', version: 1 }, properties: { 'provides-namespace': true } }, null, 2) + '\n');
  for (const [name, body] of Object.entries(layers)) {
    const dir = `${root}${name}.imageset/`;
    mkdirSync(dir, { recursive: true });
    writeFileSync(`${dir}${name}.svg`, svg(body));
    writeFileSync(`${dir}Contents.json`, JSON.stringify({
      images: [{ filename: `${name}.svg`, idiom: 'universal' }],
      info: { author: 'xcode', version: 1 },
      properties: {
        'preserves-vector-representation': true,
        'template-rendering-intent': name === 'card_body' ? 'template' : 'original',
      },
    }, null, 2) + '\n');
  }
}
