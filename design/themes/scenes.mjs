// Eight still lifes, each with a small story and a match somewhere in it. `move(...)` marks a part that moves by itself.
import { INK, W, flat, line, shape, at, move, ell, curve, band, along, puff, leaf, blossom, bud, daisy, poppy, tulip, match } from './kit.mjs';
const eye = (x, y, r = 3) => flat(ell(x, y, r), INK) + flat(ell(x - r * .3, y - r * .35, r * .32), '#fff');
const shadow = (d) => flat(d, INK, .16);

// Blossom: a branch too big for its vase, and a bird who has moved in.
function cherry() {
  const B = '#6b3f35', b2 = '#4c2a26', P = '#ffd9e2', P2 = '#f58fae';
  const main = [[196, 212], [192, 170], [214, 134], [258, 108], [306, 78], [356, 62]], two = [[204, 152], [172, 120], [128, 100], [84, 72]], three = [[258, 108], [276, 66], [272, 34]];
  const wood = (p, a, z) => shape(band(p, (t) => a + (z - a) * t), B, flat(band(p.map(([x, y]) => [x + 3, y + 3]), (t) => (a + (z - a) * t) * .6), b2));
  const f = (p, t, r, rot, dx = 0, dy = 0) => { const [x, y] = along(p, t); return at(x + dx, y + dy, blossom(r, P, P2), rot); };
  const vase = 'M172 206H222L217 222C258 240 262 296 226 318H168C132 296 136 240 177 222Z';
  return shadow('M120 316C160 304 262 306 312 318C270 332 150 332 120 316Z')
    + move(196, 212, 'sway', wood(three, 4, 2) + wood(two, 6, 2.4) + wood(main, 8, 2.6)
      + at(...along(two, .95).slice(0, 2), bud(P2, 7), -50) + at(...along(three, .98).slice(0, 2), bud(P2, 7), 5) + at(...along(main, .98).slice(0, 2), bud(P2, 7), 70)
      + f(two, .74, 21, 10, -2, -10) + f(two, .42, 24, 40, -8, 8) + f(main, .3, 19, 20, 14, 6) + f(main, .5, 24, 0, 4, 8) + f(main, .84, 22, 30, 4, 6) + f(three, .62, 21, 12, 6, -2)
      + at(236, 122, leaf(34, 9, '#6fae5c', '#46803f'), 62) + at(330, 74, leaf(30, 8, '#6fae5c', '#46803f'), 52)
      + move(150, 92, 'nod', at(128, 22, bird())))
    + shape(vase, '#f7f3e9', flat('M206 200H270V330H206C236 300 236 240 206 222Z', '#cfd6e4') + flat('M130 262H270V270H130ZM130 296H270V301H130Z', '#3565b5') + [148, 172, 196, 220, 244].map((x) => at(x, 249, flat('M0 -9L5 0L0 9L-5 0Z', '#3565b5')) + at(x - 12, 283, flat(ell(0, 0, 5.5), '#3565b5') + flat(ell(0, 0, 2.2), '#f7f3e9'))).join(''))
    + shape('M168 200H226Q230 206 226 212H168Q164 206 168 200Z', '#3565b5')
    + at(284, 306, shape('M0 0C-12 -4 -14 -16 -4 -18C6 -18 10 -6 0 0Z', P), 20) + at(108, 312, shape('M0 0C-12 -4 -14 -16 -4 -18C6 -18 10 -6 0 0Z', P), -70) + at(320, 322, shape('M0 0C-10 -3 -11 -13 -3 -15C5 -15 8 -5 0 0Z', P2), 100)
    + at(96, 330, match(), -14);
}
function bird() {
  const body = 'M22 14C34 2 52 6 58 20C70 28 82 40 92 54L122 70L114 80L88 74C74 88 46 88 32 70C22 58 24 46 22 38C14 32 14 22 22 14Z';
  return line('M54 82V94M54 94l-7 3M54 94l7 3M66 82V92M66 92l-7 3M66 92l7 3', 1.5)
    + shape(body, '#4b86c6', flat('M14 34C30 36 40 44 46 58C54 72 70 78 92 72L80 100H20Z', '#f6a14a') + flat('M30 62C44 78 66 82 88 74L80 96H30Z', '#d97a28'))
    + shape('M52 34C68 30 88 44 108 66C88 72 64 68 54 54C48 46 48 38 52 34Z', '#2a5aa3', line('M62 46Q78 50 92 62M60 54Q72 60 84 64', 1.9, '#9cc4f5'))
    + shape('M20 20L4 27L21 31Z', '#f7cf4d') + eye(33, 21, 3.4);
}

// Meadow: a morning's picking, stuffed in the watering can.
function meadow() {
  const G = '#4c8a3f', g2 = '#2f6330', C = '#3f8abf', c2 = '#1d5f99';
  const stem = (p) => line(curve(p), 8) + line(curve(p), 3.6, G);
  return shadow('M70 322C130 306 280 308 338 322C290 338 120 338 70 322Z')
    + move(196, 214, 'sway', stem([[176, 220], [160, 150], [128, 108]]) + stem([[196, 220], [194, 130], [186, 66]]) + stem([[210, 220], [232, 140], [252, 98]]) + stem([[222, 220], [270, 172], [304, 154]]) + stem([[168, 220], [124, 186], [92, 172]])
      + at(178, 190, leaf(70, 13, G, g2), -140) + at(218, 190, leaf(78, 13, G, g2), -62) + at(200, 170, leaf(64, 12, G, g2), -112)
      + at(92, 168, daisy(30), -16) + at(306, 150, poppy(30, '#f0764a', '#c04a24'), 24) + at(128, 104, poppy(38), -10) + at(254, 92, daisy(42), 12), 0)
    + move(196, 214, 'sway', at(186, 60, cornflower(30)) + at(206, 156, daisy(27, '#fffaf0', '#e3d7c4', '#f4b52c', 11), 5) + at(164, 172, cornflower(20)), 2)
    // the can
    + line('M256 232C318 214 330 282 262 294', 15) + line('M256 232C318 214 330 282 262 294', 9.5, C)
    + shape('M140 262L84 214L74 226L138 300Z', C, flat('M84 224L140 280V304L74 226Z', c2)) + shape('M94 196L58 232L66 240C82 236 100 218 102 204Z', '#f7f3e9', flat('M100 200L62 238L72 242L106 206Z', '#cfd6e4') + [[78, 220], [86, 212], [71, 227], [85, 221], [78, 229]].map(([x, y]) => flat(ell(x, y, 1.7), INK)).join(''))
    + shape('M134 210H262L268 318Q198 330 128 318Z', C, flat('M216 200H280V330H224Z', c2) + flat('M120 236H280V243H120ZM120 300H280V307H120Z', '#f7f3e9') + at(182, 272, daisy(19, '#f7f3e9', '#cfd6e4', '#f4b52c', 9)))
    + shape('M130 204H266Q272 211 266 218H130Q124 211 130 204Z', '#f7f3e9', flat('M200 204H274V220H200Z', '#cfd6e4'))
    + move(328, 72, 'fly', line('M288 112C300 124 316 118 314 104C312 94 300 98 304 108', 1.5).replace('/>', ' stroke-dasharray="1 7"/>') + at(330, 78, bee(), -18)) + at(312, 334, match(), 12);
}
const cornflower = (r) => { let o = ''; for (let i = 0; i < 9; i++) o += `<g transform="rotate(${i * 40})">${shape(`M0 0L${-r * .3} ${-r * .72}L${-r * .2} ${-r}L${-r * .04} ${-r * .8}L${r * .06} ${-r * 1.04}L${r * .16} ${-r * .78}L${r * .32} ${-r * .92}L${r * .26} ${-r * .6}Z`, '#5a6fe0', '', 1.5)}</g>`; return o + shape(ell(0, 0, r * .3), '#39338f') + line(`M${-r * .1} 0L${-r * .14} ${-r * .2}M${r * .08} 0L${r * .12} ${-r * .18}`, 1.8, '#e79bd2'); };
const bee = () => shape(ell(-3, -13, 9, 13), '#e9f4fb') + shape(ell(9, -12, 8, 11), '#e9f4fb') + shape(ell(0, 0, 18, 12), '#f7cf4d', flat('M-8 -14H-2V14H-8ZM4 -14H10V14H4Z', INK)) + eye(-13, -2, 2.2) + line('M-15 -8Q-20 -14 -23 -12', 2);

// Koi: a fish with bigger plans than its bowl.
function koi() {
  const back = [[96, 228], [106, 150], [158, 88], [236, 74], [300, 112], [322, 168]], wide = (t) => 5 + 33 * Math.sin(Math.PI * Math.min(1, t * .74 + .13)) ** 1.35 - (t > .93 ? (t - .93) * 150 : 0);
  const body = band(back, wide); let scales = '';
  for (let i = 3; i < 19; i++) for (let j = -2; j <= 2; j++) { const [x, y, a] = along(back, i / 25), h = a * Math.PI / 180, k = (j + (i % 2) / 2) * 11; scales += at(x - Math.sin(h) * k, y + Math.cos(h) * k, line('M-3 -6Q5 0 -3 6', 1.5), a); }
  const spot = (t, r, k = 0, ry = r * .8) => { const [x, y, a] = along(back, t); const h = a * Math.PI / 180; return at(x - Math.sin(h) * k, y + Math.cos(h) * k, flat(puff(0, 0, r, ry, 7, t * 9), '#e5603a'), a); };
  const drop = (x, y, s, r) => at(x, y, shape('M0 -12C6 -3 9 1 9 6A9 9 0 0 1 -9 6C-9 1 -6 -3 0 -12Z', '#d9f4fa', '', W / s), r, s);
  const [hx, hy] = along(back, .93);
  return shadow('M60 330C130 316 276 316 344 330C290 344 110 344 60 330Z')
    + move(204, 240, 'leap', shape(curve([[100, 222], [66, 236], [40, 222], [34, 252], [58, 262], [70, 292], [98, 286], [108, 256]], true), '#f7f3e9', flat(ell(56, 236, 26, 16), '#e5603a') + line('M96 232Q70 244 46 236M96 238Q74 258 62 262M100 242Q90 266 86 282', 1.8))
      + shape(curve([[150, 78], [168, 38], [214, 24], [262, 44], [270, 78]], false) + 'Z', '#e5603a', line('M176 80L178 46M196 74L200 36M216 72L224 34M238 74L248 44', 1.5))
      + shape(body, '#fbf6ea', flat(band(back.map(([x, y], i) => [x - 4 + i * 0, y + 19]), (t) => wide(t) * .72), '#d8d3c4', .8) + spot(.18, 21) + spot(.42, 34, -8, 26) + spot(.66, 25, 6) + spot(.9, 22, -10, 16) + scales)
      + shape(curve([[214, 112], [196, 146], [204, 172], [228, 164], [242, 128]], true), '#fbf6ea', flat(ell(204, 164, 20, 14), '#e5603a') + line('M224 120Q208 142 210 162M232 126Q222 146 222 160', 1.8))
      + line('M281 88Q262 112 282 146', 1.5) + eye(318, 132, 4.2) + line('M322 172Q330 182 340 180M312 174Q312 186 304 190', 1.8))
    + move(200, 214, 'hop', drop(66, 178, 1, -24) + drop(38, 146, .7, -30) + drop(362, 196, 1, 20) + drop(352, 150, .65, 24) + drop(286, 196, .7, 0))
    + shape('M66 232Q72 222 92 226Q104 214 122 224Q142 212 160 224Q182 212 202 224Q224 212 244 224Q266 212 284 224Q304 214 316 226Q334 222 338 232V252H66Z', '#d9f4fa', flat('M60 240Q130 230 200 242T344 240V260H60Z', '#8fd3e4'))
    + shape('M58 240H346C346 288 306 324 266 326H138C98 324 58 288 58 240Z', '#f5c63f', flat('M230 230H360V330H210C250 310 262 280 262 240Z', '#d69a1c') + [80, 128, 176, 224, 272, 320].map((x) => at(x, 284, [26, 18, 10].map((r) => shape(`M${-r} 0A${r} ${r} 0 0 1 ${r} 0Z`, r === 18 ? '#f5c63f' : '#e2502f', '', 2)).join(''))).join(''))
    + shape('M52 236H352V250H52Z', '#e2502f', flat('M210 236H356V252H210Z', '#b53518')) + shape('M150 326H254L248 338H156Z', '#d69a1c') + at(322, 346, match(), -8);
}

// Grove: a whole wood, in one pot.
function grove() {
  const G = '#4a8c4b', g2 = '#256236', T = '#8a5534', t2 = '#5f3622';
  const crown = (x, y, rx, ry, n, s) => shape(puff(x, y, rx, ry, n, s), G, flat(puff(x + 5, y + ry * .62, rx * 1.02, ry * .7, n, s + 1), g2) + [[-.5, -.3], [-.1, -.5], [.35, -.25], [-.25, .05], [.15, -.05], [.6, .05]].map(([a, b]) => at(x + a * rx, y + b * ry, line('M-5 2Q0 -5 5 2', 1.5))).join(''));
  const trunk = [[214, 272], [196, 236], [232, 200], [222, 158], [180, 132]], b1 = [[228, 192], [272, 176], [312, 168]], b3 = [[212, 224], [160, 206], [118, 200]];
  const wood = (p, a, z) => shape(band(p, (t) => a + (z - a) * t), T, flat(band(p.map(([x, y]) => [x + 5, y + 2]), (t) => (a + (z - a) * t) * .55), t2));
  return shadow('M60 334C130 320 280 320 344 334C290 346 120 346 60 334Z')
    + move(214, 272, 'sway', wood(b1, 7, 4) + wood(b3, 7, 4) + wood(trunk, 17, 7) + line('M206 252q-6 -10 -2 -20M224 212q8 -10 6 -22', 1.5)
      + crown(316, 154, 52, 27, 11, .4) + crown(104, 186, 50, 26, 11, 2) + crown(236, 108, 62, 34, 12, 1) + crown(160, 92, 66, 38, 13, .2) + crown(198, 52, 48, 28, 10, 2.4))
    + shape(curve([[86, 284], [118, 266], [170, 272], [214, 262], [268, 270], [316, 284]], false) + 'L316 292H86Z', '#8fbf4d', flat('M80 282Q200 270 320 286V296H80Z', '#6a9a34'))
    + move(138, 268, 'nod', at(104, 206, deer()))
    + at(276, 270, shape('M-5 0V-14H5V0Z', '#f7f3e9') + shape('M-16 -13C-14 -30 14 -30 16 -13Z', '#e2502f', flat(ell(-6, -20, 3), '#fff') + flat(ell(5, -22, 2.6), '#fff'))) + at(298, 278, shape('M-4 0V-9H4V0Z', '#f7f3e9') + shape('M-11 -8C-10 -20 10 -20 11 -8Z', '#e2502f', flat(ell(1, -14, 2.4), '#fff')))
    + shape('M70 286H332L314 328H88Z', '#4a72b8', flat('M220 286H340V330H232Z', '#274d92') + line('M96 306Q108 296 120 306T144 306T168 306T192 306T216 306T240 306T264 306T288 306T312 306', 2.6, '#bcd6ff')) + shape('M62 280H340V292H62Z', '#5b8fe0', flat('M214 280H342V294H214Z', '#4a72b8'))
    + shape('M104 328H136L130 338H110ZM266 328H298L292 338H272Z', '#274d92') + at(330, 350, match(), 9);
}
function deer() {
  const F = '#d98a4a', f2 = '#b06530', leg = (x, y, h, c) => shape(`M${x - 4} ${y}L${x - 2.4} ${y + h}H${x + 2.4}L${x + 4} ${y}Z`, c, flat(`M${x - 5} ${y + h - 5}h10v6h-10Z`, INK), 2.2);
  return leg(36, 42, 24, f2) + leg(62, 42, 24, f2) + line('M22 8Q14 -2 18 -14M18 0Q10 -2 7 -9M30 8Q34 -4 28 -16M32 -3Q40 -6 41 -13', 2.6)
    + shape('M30 14C34 24 40 28 50 28C64 26 74 30 74 40C74 52 64 52 54 50C44 52 34 52 30 44C26 36 24 28 22 22C14 24 6 24 6 18C8 12 16 12 20 8C26 6 30 8 30 14Z', F, flat('M26 44C40 50 60 50 76 42V60H26Z', '#f6dfc0') + [[52, 33], [60, 35], [56, 40], [66, 38], [46, 36]].map(([x, y]) => flat(ell(x, y, 1.7), '#fff')).join(''))
    + shape('M28 12C34 6 42 8 42 11C40 16 32 17 28 12Z', F, '', 1.5) + leg(42, 44, 22, F) + leg(68, 42, 24, F) + shape('M72 34C78 28 82 32 78 40Z', '#fff', '', 1.5) + eye(20, 14, 2) + flat(ell(7, 17, 2.6, 2.2), INK);
}

// Foxglove: she meant to guard the flowers.
function fox() {
  const F = '#f0803c', f2 = '#c95a1e', G = '#4c8a3f', g2 = '#2f6330', bell = (s, f, d) => at(0, 0, shape('M-6 0C-11 12 -13 20 -17 29Q-12 34 -7 31Q0 37 7 31Q12 34 17 29C13 20 11 12 6 0Z', f, flat('M2 0L20 0V40L4 40Z', d) + [[-6, 24], [-1, 28], [-4, 19]].map(([x, y]) => flat(ell(x, y, 1.6), '#fff')).join('')) + flat('M-8 2Q0 -7 8 2L0 5Z', INK), 0, s);
  const spire = (x, y, h, s, f = '#c95bb8', d = '#93348a') => { let o = line(`M${x} ${y}V${y - h}`, 8) + line(`M${x} ${y}V${y - h}`, 3.6, G); const n = Math.round(h / (34 * s)); for (let i = n; i >= 1; i--) { const t = i / n, yy = y - h + i * 27 * s; if (yy > y - 62) continue; const k = s * (.5 + t * .85); o += at(x - 3, yy, bell(k, f, d), 52 - t * 8) + at(x + 3, yy + 13 * s, bell(k, f, d), -52 + t * 8) + (i % 2 ? at(x, yy + 4 * s, bell(k * .96, f, d), 4) : ''); } return o + at(x, y - h + 6, bud(f, 5 * s), 0) + at(x - 5, y - h + 14, bud(f, 5 * s), -30) + at(x + 5, y - h + 17, bud(f, 5 * s), 30); };
  return shadow('M40 324C120 306 300 306 368 326C310 344 100 344 40 324Z')
    + move(92, 310, 'sway', at(92, 306, leaf(74, 17, G, g2), -156) + at(92, 306, leaf(66, 15, G, g2), -34) + spire(92, 310, 250, 1))
    + move(312, 310, 'sway', at(312, 306, leaf(70, 16, G, g2), -26) + at(312, 306, leaf(60, 15, G, g2), -142) + spire(312, 310, 278, 1.05, '#f4a9cf', '#d0679f'), 2) + move(236, 260, 'sway', spire(236, 280, 196, .8, '#f7e9ef', '#e2b7cd'), 3.4)
    + move(210, 326, 'breathe', shape(curve([[78, 298], [92, 254], [140, 222], [204, 212], [270, 226], [318, 266], [324, 304], [280, 328], [180, 332], [104, 326]], true), F, flat(curve([[70, 330], [120, 312], [220, 318], [300, 292], [330, 260], [350, 340]], true), f2) + line('M214 226Q242 226 262 240M224 238Q242 240 254 248', 1.8))
      + shape(band([[322, 280], [316, 318], [250, 334], [176, 330], [116, 318], [74, 312]], (t) => 3 + 27 * Math.sin(Math.PI * Math.min(1, t * .92 + .08)) ** .75), F, flat('M40 280H140L152 300L138 314L150 332L136 360H40Z', '#fff6e6') + flat('M176 336Q250 356 330 318V370H176Z', f2, .9) + line('M210 322Q232 330 254 326M204 334Q222 340 240 338', 1.8)))
    + at(158, 276, shape('M-40 -10C-50 -34 -50 -56 -44 -66C-30 -58 -20 -46 -14 -36Z', F, flat('M-38 -22C-44 -38 -43 -48 -40 -54C-32 -48 -26 -42 -22 -35Z', '#4a2a22')) + shape('M40 -10C50 -34 50 -56 44 -66C30 -58 20 -46 14 -36Z', f2, flat('M38 -22C44 -38 43 -48 40 -54C32 -48 26 -42 22 -35Z', '#4a2a22'))
      + shape('M0 -40C28 -42 46 -24 50 0C38 10 28 30 0 42C-28 30 -38 10 -50 0C-46 -24 -28 -42 0 -40Z', F, flat('M-54 -2C-30 -6 -12 6 -6 26L0 46H-60ZM54 -2C30 -6 12 6 6 26L0 46H60Z', '#fff6e6') + flat('M-8 -44H8L3 -14H-3Z', f2))
      + line('M-32 2Q-23 11 -13 5M32 2Q23 11 13 5', 3.2) + shape('M-7 28Q0 24 7 28Q4 37 0 38Q-4 37 -7 28Z', INK), -8)
    + at(62, 342, match(), 10);
}

// Tulip: one boot, no puddle, one rabbit who knows nothing about it.
function rabbit() {
  const G = '#4c9a4c', g2 = '#2c6a37', R = '#de4c37', r2 = '#ae2a1c', Y = ['#f9d04a', '#e09a1f', '#fff3b5'], O = ['#fbf4ea', '#e2cfd6', '#ffffff'], V = ['#f58a4b', '#cc5a22', '#ffd2ad'];
  const stem = (p) => line(curve(p), 9) + line(curve(p), 4.4, G);
  return shadow('M60 330C130 314 290 314 352 330C300 344 110 344 60 330Z')
    + move(150, 168, 'sway', stem([[140, 180], [122, 130], [84, 100]]) + stem([[150, 180], [150, 110], [140, 72]]) + stem([[160, 180], [186, 124], [206, 82]]) + at(142, 170, leaf(96, 15, G, g2), -128) + at(160, 172, leaf(92, 15, G, g2), -46) + at(84, 102, tulip(1.02, ...V), -42) + at(140, 74, tulip(1.1, ...Y), -8) + at(206, 84, tulip(1.05, ...O), 24))
    + move(150, 168, 'sway', stem([[152, 180], [166, 150], [172, 134]]) + at(172, 138, tulip(.95, ...Y), 8) + stem([[140, 180], [118, 162], [108, 152]]) + at(108, 154, tulip(.86, ...O), -34) + at(150, 178, leaf(66, 13, G, g2), -98), 2)
    + shape('M104 168H194L198 262C214 276 252 276 266 296C272 306 270 316 268 322H104C100 270 98 220 104 168Z', R, flat('M168 160H200L200 262C216 276 252 276 268 298V326H170C190 300 160 240 168 160Z', r2) + flat('M112 178H124V292H112Z', '#ff9a80', .85)) + shape('M98 162H200V182H98Z', '#fbf4ea', flat('M158 160H204V184H158Z', '#dcc8c0')) + shape('M98 318H274V334H98Z', '#3a2a2c', line('M112 326H262', 2.4, '#7a6266')) + shape('M184 200H198V222H184Z', '#f9d04a', '', 1.5)
    + at(292, 262, move(0, 60, 'breathe', shape(curve([[-40, 70], [-48, 34], [-34, 4], [0, -8], [34, 4], [48, 34], [40, 70]], false) + 'Z', '#fdf8ef', flat('M10 -20C30 10 30 50 14 80H60V-20Z', '#ddcfe0')) + shape(ell(-22, 66, 20, 9), '#fdf8ef') + shape(ell(22, 66, 20, 9), '#ddcfe0'))
      + move(-12, -52, 'twitch', shape('M-20 -54C-34 -96 -30 -130 -18 -134C-4 -132 -2 -94 -4 -56Z', '#fdf8ef', flat('M-16 -58C-24 -92 -22 -116 -17 -120C-10 -116 -9 -90 -10 -58Z', '#f5a3b9'))) + move(14, -52, 'twitch', shape('M4 -56C6 -90 18 -118 34 -122C46 -114 36 -80 22 -50Z', '#ddcfe0', flat('M11 -58C15 -84 24 -104 32 -108C36 -100 30 -78 18 -54Z', '#e2849f')), 1.7)
      + shape('M0 -62C28 -62 40 -42 38 -22C36 -2 20 6 0 6C-20 6 -36 -2 -38 -22C-40 -42 -28 -62 0 -62Z', '#fdf8ef', flat('M14 -70C28 -50 28 -10 12 10H50V-70Z', '#ddcfe0')) + eye(-15, -26, 4) + eye(16, -26, 4) + shape('M-5 -18H5L0 -12Z', '#e2849f', '', 2) + line('M0 -12V-7M0 -7Q-6 -1 -11 -5M0 -7Q6 -1 11 -5M42 -18L58 -22M42 -12L58 -10M-42 -22L-56 -27', 1.5) + at(-3, -4, line('M0 0L-46 6', 6.5) + line('M0 0L-46 6', 3, G) + at(-46, 6, tulip(.62, ...V), -84), 4))
    + at(72, 346, match(), -10);
}

// Moonflower: the night shift.
function owl() {
  const B = '#a5714a', b2 = '#7a4b30', C = '#f3dfbf', M = '#fdf6e6', m2 = '#d5cdf0', G = '#5aa389', g2 = '#357565';
  const trumpet = (r) => { let d = ''; const p = []; for (let i = 0; i < 10; i++) { const a = i * 36 * Math.PI / 180 - 1.57; p.push([Math.cos(a) * r * (i % 2 ? .82 : 1), Math.sin(a) * r * (i % 2 ? .82 : 1)]); } return shape(curve(p, true), M, [0, 72, 144, 216, 288].map((a) => `<g transform="rotate(${a})">${flat(`M0 0L-4 ${-r * .9}L4 ${-r * .9}Z`, m2)}</g>`).join('')) + shape(ell(0, 0, r * .2), '#f7cf4d', '', 2); };
  const vine = [[300, 326], [342, 280], [312, 226], [346, 176], [318, 122], [340, 76], [322, 40]], moth = (s) => shape('M0 0C-10 -20 -30 -18 -30 -4C-28 6 -12 8 0 2Z', M, flat(ell(-19, -6, 4), '#b9a6e8'), 2.3) + shape('M0 0C10 -20 30 -18 30 -4C28 6 12 8 0 2Z', M, flat(ell(19, -6, 4), '#b9a6e8'), 2.3) + shape(ell(0, 0, 3.4, 9), '#b9a6e8', '', 1.5) + line('M-1 -9Q-5 -16 -9 -16M1 -9Q5 -16 9 -16', 1.5);
  return shape(ell(182, 148, 124), '#f9d873', flat(ell(216, 176, 124), '#eebf4c') + flat(ell(172, 138, 118), '#f9d873') + [[104, 110, 15], [128, 74, 8], [264, 100, 12], [90, 168, 9], [258, 200, 17]].map(([x, y, r]) => flat(ell(x, y, r, r * .8), '#eebf4c') + line(`M${x - r} ${y}A${r} ${r * .8} 0 0 1 ${x + r * .5} ${y - r * .68}`, 1.5)).join(''))
    + move(312, 326, 'sway', line(curve(vine), 7) + line(curve(vine), 3, G) + [[.18, 30, 34], [.36, 160, 32], [.55, 0, 34], [.75, 170, 30]].map(([t, a, l]) => { const [x, y] = along(vine, t); return at(x, y, leaf(l, 13, G, g2), a); }).join('') + at(338, 268, trumpet(29), 10) + at(310, 196, trumpet(25), 40) + at(342, 128, trumpet(28), -12) + at(318, 62, trumpet(21), 30))
    // the branch
    + shape(band([[14, 296], [100, 286], [200, 294], [300, 282], [392, 296]], (t) => 11 - 3 * t), '#6b4438', flat('M0 296Q200 296 400 294V330H0Z', '#452a28') + line('M40 288h26M120 288h34M250 288h30', 1.5))
    + move(182, 290, 'breathe', shape('M150 262L132 330L156 322L170 334L186 318L200 264Z', b2, line('M150 316L160 280M172 326L176 284', 2))
      + shape('M182 98C236 98 256 142 252 196C250 244 226 282 182 284C138 282 114 244 112 196C108 142 128 98 182 98Z', B, shape(ell(182, 226, 45, 60), C, '', .01) + [0, 1, 2, 3].map((r) => [-2, -1, 0, 1, 2].map((c) => line(`M${182 + c * 20 + (r % 2) * 10 - 8} ${200 + r * 19}q8 10 16 0`, 2.1, '#8a5a3a')).join('')).join(''))
      + shape('M120 158C96 194 104 246 138 272C152 244 150 190 120 158Z', b2, line('M116 200Q128 210 144 206M116 222Q130 232 148 226M124 244Q134 250 146 246', 2.1, '#d9a679')) + shape('M244 158C268 194 260 246 226 272C212 244 214 190 244 158Z', b2, line('M248 200Q236 210 220 206M248 222Q234 232 216 226M240 244Q230 250 218 246', 2.1, '#d9a679')))
    + move(182, 180, 'tilt', shape('M182 112C160 98 138 94 122 78C118 98 118 118 116 140C116 174 148 186 182 182C216 186 248 174 248 140C246 118 246 98 242 78C226 94 204 98 182 112Z', B, flat('M182 112L172 80H122L132 112Q160 112 182 130Q204 112 232 112L242 80H192Z', b2))
      + shape(ell(155, 143, 29), C) + shape(ell(209, 143, 29), C) + shape(ell(157, 144, 17), '#f7a52c') + shape(ell(207, 144, 17), '#f7a52c') + eyeBlink() + shape('M182 148L191 160L182 174L173 160Z', '#f7cf4d'))
    + line('M158 284v12M168 284v14M178 284v12M190 284v12M200 284v14M210 284v12', 5.5) + line('M158 284v12M168 284v14M178 284v12M190 284v12M200 284v14M210 284v12', 2, '#f7cf4d')
    + move(70, 70, 'fly', at(62, 70, moth(), -20)) + move(300, 40, 'fly', at(270, 34, at(0, 0, moth(), 0, .7), 24), 4) + at(66, 277, match(), -5);
}
const eyeBlink = () => `<g class="m blink" style="transform-origin:182px 144px;animation-delay:0s">${flat(ell(158, 144, 10.5), INK) + flat(ell(206, 144, 10.5), INK) + flat(ell(154, 139, 3.4), '#fff') + flat(ell(202, 139, 3.4), '#fff')}</g>`;

// Wisteria: breakfast, served from the beam.
function wisteria() {
  const V = ['#8a68cf', '#a987ee', '#6a45b8', '#c9b2fa'], G = '#4f9148', g2 = '#2f6434';
  const raceme = (x, y, n, w) => { let o = line(`M${x} ${y - 10}V${y + n * 13}`, 3); for (let i = n; i >= 0; i--) { const t = i / n, half = w * (1 - t) ** .75 * (.62 + .38 * Math.min(1, t * 5)), k = Math.max(1, Math.round(half / 8)); for (let j = -k; j <= k; j++) { const px = x + j * half / k + (i % 2 ? 4 : -3), py = y + i * 13 + Math.abs(j) * -2.4, c = V[(i * 3 + j + 30) % 4]; o += at(px, py, shape('M0 -8C9 -9 12 0 6 6Q0 11 -6 6C-12 0 -9 -9 0 -8Z', c, '', 2) + line('M0 -3V4', 1.5), j * 9, 1 - t * .32); } } return o; };
  const spray = (x, y, r, s = 1) => at(x, y, [0, 1, 2, 3].map((i) => at(i * 13, i * 2, leaf(26 - i * 2, 7, G, g2, false), 58) + at(i * 13, i * 2, leaf(26 - i * 2, 7, G, g2, false), -58)).join('') + at(50, 7, leaf(26, 7, G, g2, false), 6) + line('M-6 -1L52 7', 1.5), r, s);
  const wing = (d, c, ex) => shape(d, c, ex, 2.4);
  const hum = move(262, 214, 'hover', at(262, 206, move(6, -4, 'flap', wing('M4 -8C6 -44 30 -78 66 -88C70 -56 50 -18 20 2Z', '#d9f0f2', line('M14 -14Q28 -50 60 -80M20 -10Q40 -40 62 -66M22 -4Q42 -24 58 -46', 1.8)))
    + shape('M-34 -22C-26 -34 -8 -32 0 -20C16 -8 30 10 44 38L66 66L52 64L46 72L34 52C10 48 -12 30 -16 4C-30 0 -40 -10 -34 -22Z', '#2b9880', flat('M-36 -14C-22 -10 -12 2 -8 18C2 36 20 44 40 48L20 70L-40 20Z', '#f3efe0') + flat('M-38 -14C-24 -14 -14 -4 -12 12L-30 10Z', '#e6398a') + line('M4 -4q6 2 8 8M14 8q6 2 8 8M24 22q6 2 7 8', 1.8, '#0d5b4c'))
    + move(4, -2, 'flap', wing('M-2 -6C14 -30 48 -36 80 -26C68 -2 34 14 8 8Z', '#a9dfe0', line('M10 -4Q40 -20 72 -22M14 2Q40 -8 62 -8', 1.8))) + line('M-33 -18Q-54 -22 -80 -38', 5) + line('M-33 -18Q-54 -22 -80 -38', 1.2, '#7a6a60') + eye(-20, -19, 3.2)));
  return [[60, 0], [330, 2]].map(([x]) => shape(`M${x} 20H${x + 16}V52H${x}Z`, '#8e5a3a')).join('')
    + move(92, 60, 'sway', raceme(92, 74, 17, 34)) + move(330, 60, 'sway', raceme(332, 74, 14, 32), 1.6) + move(214, 60, 'sway', raceme(216, 74, 7, 26), 3) + move(152, 60, 'sway', raceme(156, 74, 11, 30), 2.2)
    + shape('M-40 40H440V66H-40Z', '#b87a4c', flat('M-40 54H440V70H-40Z', '#8e5a3a') + line('M30 48h60M150 49h30M250 47h70M20 59h30M120 60h50M300 60h44', 1.8)) + [[40, 40], [130, 36], [220, 40], [310, 36]].map(([x]) => shape(`M${x} 26H${x + 26}V78H${x}Z`, '#d1935f', flat(`M${x + 15} 26H${x + 28}V80H${x + 15}Z`, '#a96b40') + line(`M${x + 7} 38v16M${x + 8} 62v8`, 1.7))).join('')
    + move(120, 40, 'sway', spray(110, 40, 160, .95) + spray(190, 34, 14, .9) + spray(270, 38, 166, .85) + spray(352, 36, 24, .85) + spray(20, 40, 30, .85), 1)
    + at(282, 36, match()) + hum + at(150, 318, shape(ell(0, 0, 7, 8), V[1], '', 2), 30) + at(214, 332, shape(ell(0, 0, 7, 8), V[0], '', 2), -20) + at(92, 336, shape(ell(0, 0, 6, 7), V[3], '', 2), 60) ;
}

// top holds the drawing, base holds white words, accent is the main button.
export const themes = [
  { id: 'blossom', name: 'Blossom', top: '#f08fae', base: '#9c3158', accent: '#ffd0de', art: cherry(), line: 'A branch too big for its vase' },
  { id: 'meadow', name: 'Meadow', top: '#f3bd3c', base: '#8d5a0c', accent: '#ffe596', art: meadow(), line: 'A morning\'s picking' },
  { id: 'koi', name: 'Koi', top: '#5fc4d8', base: '#1b667c', accent: '#bdf3fb', art: koi(), line: 'Bigger plans than the bowl' },
  { id: 'grove', name: 'Grove', top: '#a4cf72', base: '#3a6a33', accent: '#d4f9a8', art: grove(), line: 'A whole wood, in one pot' },
  { id: 'foxglove', name: 'Foxglove', top: '#f2a07c', base: '#a3431f', accent: '#ffdac8', art: fox(), line: 'She meant to guard the flowers' },
  { id: 'tulip', name: 'Tulip', top: '#c69bea', base: '#6c3f9c', accent: '#ecd6ff', art: rabbit(), line: 'One boot, one suspect' },
  { id: 'moonflower', name: 'Moonflower', top: '#5a66c9', base: '#262c70', accent: '#ffe08a', art: owl(), line: 'The night shift' },
  { id: 'wisteria', name: 'Wisteria', top: '#c9d862', base: '#626c1d', accent: '#e4f382', art: `<g transform="translate(0 16)">${wisteria()}</g>`, line: 'Breakfast, served from the beam' },
];
