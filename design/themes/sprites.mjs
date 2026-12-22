// Every sprite in every theme. Each is drawn at the size it appears on screen, or a little larger.
import {
  Sheet, at, cherry, daisy, darken, dim, dot, f, leaf, lighten, limb, line, mix, oval, path, petal, polar, poppy, pt, ruffled, seeded, spline, tulip,
} from './draw.mjs';

const S = {};
const make = (name, w, h, draw) => { const s = new Sheet(w, h); draw(s, seeded([...name].reduce((a, c) => a * 31 + c.charCodeAt(0), 7))); S[name] = s; };
const along = (pts, t) => { const n = pts.length - 1; const i = Math.min(n - 1, Math.floor(t * n)); const k = t * n - i; const [a, b] = [pts[i], pts[i + 1]]; return [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k, Math.atan2(b[1] - a[1], b[0] - a[0]) * 180 / Math.PI]; };

// MARK: Blossom

make('blossom_branch', 380, 270, (s, r) => {
  const bark = s.linear([[0, '#8d5a68'], [1, '#5e3546']], 1, 0, 0, 1);
  const main = [[386, 28], [322, 50], [262, 62], [206, 92], [150, 104], [98, 138], [52, 146]];
  const twigs = [
    [[322, 50], [300, 92], [292, 134], [268, 172]], [[262, 62], [226, 40], [190, 38], [152, 18]],
    [[206, 92], [196, 132], [168, 164], [160, 204]], [[150, 104], [118, 84], [84, 82]], [[98, 138], [88, 172], [62, 196]],
  ];
  s.add(limb(main, 17, 3.4, bark), ...twigs.map((t) => limb(t, 6.5, 1.8, bark)));
  s.add(line('M372 28Q330 42 300 50M288 53Q250 62 222 80M196 92Q160 98 130 112', '#c08c98', 1.6, dim(0.6)));
  const tones = ['#ffd3e0', '#ffc2d4', '#ffe4ec', '#fbb1c8'];
  for (const [x, y, a] of [[300, 96, 150], [178, 36, -60], [168, 170, 170], [84, 84, -80], [70, 186, 200], [240, 72, 20], [284, 150, 120]]) {
    s.add(at(x, y, a, leaf(s, 30, 13, '#b9a05f', { curl: 4, veins: 3 })));
  }
  const spots = [];
  for (const [t, n] of [[main, 7], ...twigs.map((x) => [x, 4])]) for (let i = 0; i < n; i++) { const [x, y] = along(t, 0.22 + 0.78 * (i + 0.5) / n); spots.push([x + r.between(-9, 9), y + r.between(-10, 10)]); }
  for (const [x, y] of spots.slice(0, 11)) s.add(line(`M${pt(x, y)}q${pt(r.between(-6, 6), 9)} ${pt(r.between(-9, 9), r.between(15, 21))}`, '#a8656f', 1.6), dot(x + r.between(-8, 8), y + 21, 5.2, '#ef7f9f'), dot(x - 1, y + 18, 2.6, '#ffc7d6', dim(0.8)));
  spots.forEach(([x, y], i) => s.add(at(x, y, r.between(0, 72), cherry(s, r.between(17, 27) * (i % 4 === 3 ? 0.72 : 1), r.pick(tones)), 1, r.between(0.78, 1))));
  for (const [x, y, q] of [[52, 146, 25], [152, 20, 24], [160, 204, 22], [268, 174, 25], [62, 198, 21]]) s.add(at(x, y, q * 3, cherry(s, q, '#ffd9e5')));
});
make('petal_pink', 22, 22, (s) => s.add(at(11, 20, 12, path(petal(18, 15, { notch: 2.6 }), s.linear([[0, '#fff0f5'], [1, '#f79ab8']])))));
make('songbird', 92, 78, (s) => {
  const back = s.linear([[0, '#7fa7c9'], [1, '#54789f']], 0, 0, 1, 1);
  s.add(path('M58 49L90 62Q92 66 87 66L54 58Z', '#46668c'), path('M56 52L84 68Q84 72 79 70L50 60Z', '#5c80a8'));
  s.add(line('M38 63l-1 10M46 63l1 10M37 73l-5 1M37 73l4 2M47 73l-4 2M47 73l5 1', '#9a5a4e', 1.9));
  s.add(path('M12 26C14 10 34 6 44 18C52 27 66 38 66 50C66 62 52 67 40 66C22 65 9 48 12 26Z', back));
  s.add(path('M11 30C10 48 22 65 40 66C50 66 57 62 58 55C48 44 34 40 24 34C18 31 13 28 11 30Z', s.linear([[0, '#ffb08a'], [0.6, '#ffd2b3'], [1, '#fff1e2']])));
  s.add(path('M34 32C48 28 62 42 72 56C58 60 42 56 36 46C33 41 32 36 34 32Z', s.linear([[0, '#95b9d6'], [1, '#3f6088']])));
  s.add(line('M40 40Q52 44 64 54M39 46Q48 51 58 55', '#c9dff0', 1.4, dim(0.8)));
  s.add(path('M13 22L2 27L13 29Z', '#e9a13f'), dot(22, 22, 3.6, '#2b2033'), dot(20.8, 20.6, 1.2, '#ffffff'), oval(24, 30, 4, 2.6, '#ff8f7a', dim(0.55)));
});

// MARK: Meadow

const stem = (s, x0, y0, x1, y1, bend, color, w = 3.4) => line(`M${pt(x0, y0)}C${pt(x0 + bend, y0 - (y0 - y1) * 0.4)} ${pt(x1 - bend * 0.6, y1 + (y0 - y1) * 0.3)} ${pt(x1, y1)}`, color, w);
make('poppy_tall', 128, 250, (s) => {
  s.add(stem(s, 58, 250, 64, 62, 14, '#7fa06a', 3.8), at(60, 206, 58, leaf(s, 52, 15, '#8fb078', { curl: 10 })), at(60, 178, -62, leaf(s, 46, 13, '#7fa26b', { curl: -8 })));
  s.add(stem(s, 60, 190, 104, 118, 16, '#7fa06a', 2.8), at(105, 116, 28, oval(0, -9, 7.5, 12, s.linear([[0, '#a9c08a'], [1, '#6f8f5b']])) + line('M0 2L0 -20', '#d8e4bf', 1, dim(0.6))));
  s.add(at(64, 60, -8, poppy(s, 55, '#ff8f7d', { turn: 18 }), 1, 0.9));
});
make('poppy_small', 100, 190, (s) => {
  s.add(stem(s, 56, 190, 50, 46, -16, '#86a872', 3.2), at(54, 150, -52, leaf(s, 42, 12, '#86a872', { curl: -8 })));
  s.add(at(50, 46, 10, poppy(s, 42, '#ffb38a', { turn: 40 }), 1, 0.86));
});
make('daisy_pair', 130, 210, (s) => {
  s.add(stem(s, 62, 210, 46, 50, -10, '#8bab74', 3), stem(s, 66, 210, 96, 96, 14, '#8bab74', 2.7));
  s.add(at(60, 176, 60, leaf(s, 40, 14, '#93b57b', { curl: 6 })), at(56, 160, -56, leaf(s, 36, 12, '#82a56c', { curl: -6 })));
  s.add(at(96, 94, 0, daisy(s, 32, '#fffaf0', { turn: 6 }), 1, 0.88), at(46, 48, 0, daisy(s, 44, '#ffffff'), 1, 0.92));
});
make('cornflower', 90, 200, (s) => {
  s.add(stem(s, 44, 200, 46, 48, 10, '#8aa68a', 2.8), at(45, 150, 42, leaf(s, 50, 8, '#94b094', { curl: 12, veins: 0 })), at(45, 130, -46, leaf(s, 44, 7, '#84a184', { curl: -10, veins: 0 })));
  const fr = (n, len, tone, turn) => Array.from({ length: n }, (_, i) => `<g transform="rotate(${f(360 / n * i + turn)})">${path(`M0 0C-4 ${f(-len * 0.5)} -9 ${f(-len * 0.8)} -10 ${f(-len)}L-4 ${f(-len * 0.86)}L0 ${f(-len * 1.06)}L4 ${f(-len * 0.86)}L10 ${f(-len)}C9 ${f(-len * 0.8)} 4 ${f(-len * 0.5)} 0 0Z`, tone)}</g>`).join('');
  s.add(at(46, 46, 0, fr(10, 38, s.glow([[0, '#6a6fcb'], [1, '#a9b6f5']], 40), 0) + fr(8, 26, s.glow([[0, '#5a55b8'], [1, '#8f98ea']], 28), 20) + fr(7, 14, '#7a4fa8', 5) + dot(0, 0, 4, '#5a3a86')));
});
make('lavender', 70, 220, (s, r) => {
  for (const [x, top, bend] of [[20, 52, -8], [38, 14, 4], [52, 66, 9]]) {
    s.add(stem(s, 36, 220, x, top, bend, '#93ad8c', 2.3));
    for (let i = 0; i < 9; i++) {
      const y = top + i * 9.5;
      const w = 5 + Math.sin(Math.PI * (i + 1) / 11) * 7;
      const bx = x + (36 - x) * ((y - top) / (220 - top)) ** 2;
      for (const k of [-1, 1, -0.45, 0.45]) s.add(at(bx + k * w * 0.7, y + Math.abs(k) * 2, k * 34, oval(0, 0, 3.8, 6, r.pick(['#b79be8', '#a588dc', '#cbb4f3', '#9677d0']))));
    }
  }
});
make('grass_tuft', 420, 120, (s, r) => {
  for (let i = 0; i < 74; i++) {
    const x = r.between(-4, 424), h = r.between(40, 112), lean = r.between(-24, 24), w = r.between(3, 6);
    s.add(path(`M${pt(x - w / 2, 120)}Q${pt(x + lean * 0.2, 120 - h * 0.6)} ${pt(x + lean, 120 - h)}Q${pt(x + lean * 0.4 + w * 0.6, 120 - h * 0.5)} ${pt(x + w / 2, 120)}Z`, r.pick(['#a9c98f', '#94b97c', '#bcd7a2', '#86ad72', '#cfe3b6'])));
  }
});
const butterfly = (name, a, b, trim) => make(name, 84, 70, (s) => {
  const upper = s.linear([[0, lighten(a, 0.35)], [1, a]], 0, 0, 1, 1), lower = s.linear([[0, b], [1, lighten(b, 0.35)]]);
  const wing = path('M0 0C10 -18 26 -32 37 -28C44 -24 36 -4 22 2C12 6 4 4 0 0Z', upper, ` stroke="${trim}" stroke-width="2.2"`)
    + path('M0 2C12 4 26 6 28 16C29 28 16 32 9 24C4 18 1 10 0 2Z', lower, ` stroke="${trim}" stroke-width="2"`)
    + line('M3 -4Q18 -14 32 -24M4 -2Q18 -6 30 -12M3 5Q12 12 18 24', trim, 1, dim(0.55)) + dot(31, -21, 2.6, '#fff', dim(0.9)) + dot(27, -12, 1.9, '#fff', dim(0.85)) + dot(18, 18, 3.4, lighten(a, 0.6));
  s.add(at(42, 36, 0, wing), at(42, 36, 0, wing, -1, 1), at(42, 36, 0, oval(0, 2, 2.3, 13, trim) + dot(0, -12, 3, trim) + line('M-1 -14Q-5 -24 -10 -26M1 -14Q5 -24 10 -26', trim, 1.2)));
});
butterfly('butterfly_blue', '#8fb8f0', '#c3b3f5', '#4a4c86');
butterfly('butterfly_gold', '#ffc46b', '#ff9f7d', '#7a4637');
butterfly('moth', '#e9e2ff', '#c9bdf2', '#7a6cae');

// MARK: Koi

const koi = (name, base, patch, seed) => {
  // Seen from above, swimming towards +x. The tail is its own sprite so it can beat.
  make(`${name}_body`, 150, 84, (s) => {
    const fin = s.linear([[0, base, 0.95], [1, '#ffffff', 0.45]]);
    for (const k of [1, -1]) s.add(at(96, 42, 0, path('M0 12C-8 22 -26 34 -38 36C-34 24 -22 14 -12 10Z', fin) + line('M-4 14Q-18 24 -32 34M-8 13Q-20 20 -30 27', darken(base, 0.18), 0.9, dim(0.5)), 1, k), at(52, 42, 0, path('M0 9C-8 16 -18 22 -26 22C-22 14 -14 8 -8 7Z', fin), 1, k));
    const body = 'M146 42C142 27 122 21 98 22C66 23 34 32 4 40Q2 42 4 44C34 52 66 61 98 62C122 63 142 57 146 42Z';
    s.add(path(body, s.linear([[0, darken(base, 0.13)], [0.3, base], [0.5, lighten(base, 0.6)], [0.7, base], [1, darken(base, 0.13)]])));
    const p = seed ? ['M142 36C136 27 122 23 112 26C108 36 114 48 126 50C136 50 142 44 142 36Z', 'M92 23C76 24 60 29 58 38C62 48 80 46 90 40C98 34 98 26 92 23Z', 'M46 37C36 38 26 39 20 41C26 47 40 50 48 47C52 43 50 39 46 37Z']
      : ['M124 23C110 20 92 22 84 28C80 40 92 52 108 50C122 48 132 34 124 23Z', 'M70 55C58 54 46 50 44 44C50 38 66 40 74 46C78 52 76 55 70 55Z', 'M34 38C26 38 18 40 14 41C20 45 30 46 36 43Z'];
    s.add(...p.map((d) => path(d, s.linear([[0, lighten(patch, 0.12)], [1, darken(patch, 0.1)]]))));
    s.add(line('M112 42L28 42', lighten(base, 0.7), 2, dim(0.6)), path('M100 40C84 34 66 36 52 41Q50 42 52 43C66 48 84 48 100 44Z', '#ffffff', dim(0.32)));
    for (let i = 0; i < 6; i++) s.add(line(`M${f(98 - i * 11)} 28q-5 5 -3 9M${f(98 - i * 11)} 56q-5 -5 -3 -9`, darken(base, 0.25), 0.8, dim(0.28)));
    s.add(dot(133, 30.5, 2.5, '#2b2033'), dot(133, 53.5, 2.5, '#2b2033'), dot(133.8, 29.8, 0.8, '#fff'), dot(133.8, 52.8, 0.8, '#fff'), line('M145 37Q152 33 154 28M145 47Q152 51 154 56', darken(base, 0.3), 1.2));
  });
  make(`${name}_tail`, 64, 60, (s) => {
    const fin = s.linear([[0, '#ffffff', 0.35], [1, base, 0.95]], 0, 0, 1, 0);
    s.add(path('M63 30C48 24 28 12 4 3C8 14 14 22 22 29Q24 30 22 31C14 38 8 46 4 57C28 48 48 36 63 30Z', fin), path('M63 30C46 27 34 20 20 14C24 21 28 26 32 30C28 34 24 39 20 46C34 40 46 33 63 30Z', patch, dim(0.35)));
    s.add(line('M56 29Q32 18 10 7M54 29.5Q36 23 19 17M56 31Q32 42 10 53M54 30.5Q36 37 19 43', darken(base, 0.18), 0.9, dim(0.5)));
  });
};
koi('koi_red', '#fff6ee', '#ff7a55', 0);
koi('koi_gold', '#ffd98a', '#ffae45', 1);
koi('koi_pearl', '#f7f3ff', '#7c86c9', 1);
const pad = (name, size, tone, notch) => make(name, size, size, (s) => {
  const r = size / 2 - 2, c = size / 2;
  const a0 = notch * Math.PI / 180, gap = 0.2;
  const [x0, y0] = polar(a0 + gap, r), [x1, y1] = polar(a0 - gap, r);
  const [mx, my] = polar(a0, r * 0.12);
  s.add(at(c, c, 0, path(`M${pt(mx, my)}L${pt(x0, y0)}A${f(r)} ${f(r)} 0 1 1 ${pt(x1, y1)}Z`, s.glow([[0, lighten(tone, 0.4)], [0.55, tone], [0.93, darken(tone, 0.12)], [1, lighten(tone, 0.25)]], r))
    + Array.from({ length: 11 }, (_, i) => { const a = a0 + 0.45 + i * (Math.PI * 2 - 0.9) / 10; const [x, y] = polar(a, r * 0.86); const [p, q] = polar(a + 0.12, r * 0.45); return line(`M${pt(mx, my)}Q${pt(p, q)} ${pt(x, y)}`, lighten(tone, 0.55), 1.1, dim(0.65)); }).join('')
    + oval(-r * 0.35, -r * 0.42, r * 0.09, r * 0.06, '#ffffff', dim(0.75)) + dot(-r * 0.2, -r * 0.54, r * 0.03, '#ffffff', dim(0.75))));
});
pad('lilypad', 132, '#7fbf95', 40);
pad('lilypad_small', 78, '#98cfa2', 200);
make('lotus', 150, 112, (s) => {
  const p = (len, w, a, t) => at(75, 96, a, path(petal(len, w, { belly: 0.52, base: 0.3 }), s.linear([[0, mix('#ff9dbe', '#f0709c', t)], [0.5, mix('#ffd0de', '#ffb5cc', t)], [1, '#fff4e6']])) + line(`M0 -8L0 ${f(-len * 0.82)}M-3 -10Q${f(-w * 0.26)} ${f(-len * 0.5)} -3 ${f(-len * 0.78)}M3 -10Q${f(w * 0.26)} ${f(-len * 0.5)} 3 ${f(-len * 0.78)}`, '#e8799f', 0.8, dim(0.35)));
  for (const a of [-86, 86]) s.add(p(66, 27, a, 0.1));
  for (const a of [-62, 62, -38, 38, 0]) s.add(p(80, 32, a, 0.35));
  for (const a of [-72, 72, -48, 48]) s.add(p(64, 27, a, 0));
  for (const a of [-24, 24]) s.add(p(76, 33, a, 0.15));
  s.add(oval(75, 78, 15, 8, '#f7c65b'), ...[-9, -3, 3, 9].map((x) => dot(75 + x, 76, 1.5, '#c98f2f')));
  for (const a of [-52, 52, -28, 28, 0]) s.add(p(a === 0 ? 50 : 54, 29, a, 0));
});
make('ripple', 160, 100, (s) => s.add(...[[76, 46, 0.35], [54, 32, 0.5], [32, 18, 0.7]].map(([a, b, o]) => `<ellipse cx="80" cy="50" rx="${a}" ry="${b}" stroke="#ffffff" stroke-width="1.6" opacity="${o}"/>`)));

// MARK: Grove

make('hills_far', 420, 190, (s) => s.add(path('M0 84C46 44 88 40 136 70C176 34 236 18 292 58C338 32 384 38 420 62L420 190L0 190Z', s.linear([[0, '#cfe3dc'], [1, '#e2eee4']]))));
make('hills_near', 420, 150, (s) => s.add(path('M0 62C70 18 146 22 214 54C286 84 356 52 420 26L420 150L0 150Z', s.linear([[0, '#a9cdb0'], [1, '#8db997']])), path('M0 102C84 72 172 82 246 104C312 122 372 108 420 88L420 150L0 150Z', s.linear([[0, '#93c09c'], [1, '#76a884']]))));
const roundTree = (name, w, h, tones) => make(name, w, h, (s, r) => {
  const c = w / 2, bark = s.linear([[0, '#b58d7c'], [1, '#7d5a58']], 0, 0, 1, 0);
  s.add(limb([[c, h], [c - 2, h * 0.75], [c + 1, h * 0.42]], w * 0.12, w * 0.045, bark), limb([[c - 1, h * 0.66], [c - w * 0.18, h * 0.46]], w * 0.05, w * 0.02, bark), limb([[c, h * 0.6], [c + w * 0.2, h * 0.42]], w * 0.05, w * 0.02, bark));
  const cy = h * 0.35;
  for (let layer = 0; layer < 3; layer++) for (let i = 0; i < 48 - layer * 12; i++) {
    const [x, y] = polar(r.between(0, 6.28), Math.sqrt(r.next()) * w * (0.4 - layer * 0.07));
    const q = r.between(w * 0.07, w * 0.125) * (1 - layer * 0.17);
    s.add(dot(c + x - layer * w * 0.035, cy + y * 0.84 - layer * h * 0.045, q, mix(tones[layer], tones[Math.min(2, layer + 1)], r.next() * 0.55)));
  }
  for (let i = 0; i < 28; i++) { const [x, y] = polar(r.between(0, 6.28), Math.sqrt(r.next()) * w * 0.39); s.add(at(c + x, cy + y * 0.84, r.between(0, 180), oval(0, 0, w * 0.026, w * 0.013, lighten(tones[2], 0.45)), 1)); }
});
roundTree('tree_rose', 170, 210, ['#e79aa8', '#f6b8bd', '#ffd8d4']);
roundTree('tree_sage', 130, 176, ['#6fa583', '#8fc29a', '#b9deb7']);
roundTree('tree_honey', 112, 150, ['#e0a45e', '#f2c37c', '#fde0a8']);
make('birch', 90, 230, (s, r) => {
  const trunk = s.linear([[0, '#fdf8f2'], [1, '#d9cdd0']], 0, 0, 1, 0);
  s.add(limb([[46, 230], [43, 150], [47, 70], [45, 20]], 15, 4, trunk), limb([[44, 128], [28, 92], [20, 62]], 5, 1.6, trunk), limb([[46, 104], [62, 74], [70, 46]], 5, 1.6, trunk));
  for (let i = 0; i < 13; i++) { const y = 82 + i * 11.5; s.add(line(`M${f(r.pick([38, 44, 47]))} ${f(y)}q${f(r.between(2, 4))} 1.4 ${f(r.between(4, 8))} 0`, '#7a666f', r.between(1.2, 2.4))); }
  for (let i = 0; i < 96; i++) { const [x, y] = polar(r.between(0, 6.28), Math.sqrt(r.next()) * 41); s.add(at(45 + x, 52 + y * 1.18, r.between(0, 180), path(petal(13, 9), r.pick(['#b8dba4', '#a2cd94', '#d2e8b8', '#8fbf88', '#ecefb6'])))); }
});
make('deer', 132, 150, (s) => {
  const coat = s.linear([[0, '#d79a72'], [1, '#b97855']]), dark = '#9a6048';
  s.add(line('M34 34Q24 22 26 6M29 21Q20 17 15 8M31 27Q38 18 36 9M44 33Q52 20 62 14M49 24Q48 14 52 6M54 19Q62 20 68 15', '#8a6050', 2.8));
  s.add(limb([[92, 92], [100, 116], [96, 148]], 12, 4.4, dark), limb([[56, 92], [54, 120], [56, 148]], 11, 4.4, dark));
  s.add(path('M38 56C36 74 40 92 54 98C72 104 94 104 106 96C116 88 116 68 104 62C90 56 72 60 62 52C58 46 56 42 50 40Z', coat));
  s.add(limb([[104, 84], [112, 114], [108, 148]], 15, 4.8, coat), limb([[48, 88], [44, 120], [46, 148]], 13, 4.8, coat));
  s.add(path('M106 62C116 60 120 68 116 76C110 76 106 70 106 62Z', '#fff4e6'), path('M42 66C42 82 48 92 56 97C52 84 52 74 50 64Z', '#fbe3cd', dim(0.85)));
  s.add(path('M46 38C56 28 66 30 68 36C62 42 54 42 48 42Z', coat), path('M50 38Q58 32 64 35Q58 39 50 40Z', '#f7c9bb'), path('M30 38C22 32 14 34 12 39C18 43 26 43 32 42Z', coat));
  s.add(path('M28 38C32 31 46 31 50 40C53 50 48 58 41 64C37 70 25 72 21 66C18 62 24 52 28 38Z', coat), path('M21 66C19 60 26 60 32 62C36 66 30 71 25 70Z', '#fff0e0'), oval(22.5, 63.5, 3.4, 2.6, '#3a2833'), dot(35, 48, 3.1, '#2b2033'), dot(34, 47, 1, '#fff'));
  for (const [x, y] of [[72, 66], [82, 70], [92, 66], [77, 77], [88, 79], [99, 73], [68, 75]]) s.add(oval(x, y, 2.5, 2, '#fff1df', dim(0.9)));
});
make('leaf_drift', 20, 20, (s) => s.add(at(10, 19, 10, leaf(s, 17, 10, '#f0a88f', { veins: 0, curl: 2 }))));

// MARK: Foxglove

make('foxglove', 88, 260, (s, r) => {
  s.add(stem(s, 44, 260, 46, 12, 8, '#86a978', 3.8), at(44, 236, 62, leaf(s, 58, 24, '#8db47e', { curl: 8 })), at(43, 226, -64, leaf(s, 54, 22, '#7ea571', { curl: -8 })));
  const bell = (q, tone) => path(`M${pt(-q * 0.22, 0)}C${pt(-q * 0.4, q * 0.4)} ${pt(-q * 0.42, q * 0.78)} ${pt(-q * 0.58, q * 1.08)}Q${pt(-q * 0.36, q * 1.26)} ${pt(-q * 0.18, q * 1.13)}Q${pt(0, q * 1.32)} ${pt(q * 0.18, q * 1.13)}Q${pt(q * 0.36, q * 1.26)} ${pt(q * 0.58, q * 1.08)}C${pt(q * 0.42, q * 0.78)} ${pt(q * 0.4, q * 0.4)} ${pt(q * 0.22, 0)}Z`, s.linear([[0, darken(tone, 0.12)], [0.6, tone], [1, lighten(tone, 0.55)]]))
    + oval(0, q * 1.06, q * 0.38, q * 0.13, darken(tone, 0.32), dim(0.55)) + [[-0.13, 0.98], [0.1, 1], [0, 0.88], [0.2, 0.9], [-0.22, 0.88]].map(([x, y]) => dot(x * q, y * q, q * 0.036, '#7d2f64', dim(0.7))).join('') + path(petal(q * 0.26, q * 0.4), '#93b783');
  for (let i = 0; i < 9; i++) { const y = 22 + i * 21, q = 9 + i * 2.35; const tone = r.pick(['#e6a0d8', '#dc8fcf', '#efb3df']); for (const k of i % 2 ? [-1, 1] : [1, -1]) s.add(at(45 + k * (2 + q * 0.34), y + (k > 0 ? 5 : 0), -k * 38, bell(q, tone))); }
  for (let i = 0; i < 4; i++) s.add(oval(46 + (i % 2 ? 3 : -3), 8 + i * 5, 3.2, 4.4, '#cfe0b0'));
});
make('fern', 170, 170, (s) => {
  for (const [a, len, tone] of [[-52, 150, '#8fb59a'], [46, 150, '#7ea88b'], [-22, 160, '#a2c7a6'], [16, 164, '#93bb9a']]) {
    let g = line(`M0 0Q${pt(a * 0.12, -len * 0.5)} ${pt(a * 0.42, -len)}`, darken(tone, 0.12), 2.2);
    for (let i = 1; i < 20; i++) { const t = i / 20, x = a * 0.24 * t * (1 - t) + a * 0.42 * t * t, y = -len * t, q = 27 * Math.sin(Math.PI * (0.13 + t * 0.83)); for (const k of [-1, 1]) g += at(x, y, k * 62 + a * 0.14, path(petal(q + 3, 6.6, { belly: 0.45 }), k > 0 ? tone : darken(tone, 0.1))); }
    s.add(at(85, 170, a * 0.55, g));
  }
});
make('fox', 220, 132, (s) => {
  const coat = s.linear([[0, '#ffb27c'], [1, '#ee8450']], 0, 0, 0.3, 1), cream = s.linear([[0, '#fffaf1'], [1, '#ffe3cc']]);
  s.add(oval(110, 122, 98, 8, '#5a3a62', dim(0.12)));
  s.add(path('M34 112C10 92 24 44 74 30C124 16 184 36 200 72C210 98 196 120 164 122L58 122C48 122 40 118 34 112Z', coat));
  s.add(line('M66 48Q82 38 100 36M118 38Q140 40 156 50M58 62Q62 54 70 50', '#ffd4ae', 2.2, dim(0.75)));
  s.add(path('M196 66C216 90 206 122 168 124C124 128 84 128 60 118C48 112 52 100 66 102C96 108 128 106 148 92C164 80 180 60 196 66Z', s.linear([[0, '#f58f58'], [1, '#e87c49']], 0, 0, 1, 0)));
  s.add(path('M60 118C44 112 34 104 30 96C44 92 60 94 74 104C82 112 74 121 60 118Z', cream), line('M46 100Q60 102 70 110M42 97Q54 96 66 101', '#f0c6a4', 1.3));
  s.add(line('M180 78Q168 98 146 107M190 88Q176 108 150 115', '#ffc79c', 1.8, dim(0.7)));
  // Asleep, chin on its tail.
  s.add(path('M58 58L46 26Q44 20 50 23L78 44Z', coat), path('M57 50L51 32L70 45Z', '#6b3b46'), path('M96 46L112 20Q116 16 116 23L116 58Z', coat), path('M102 45L112 29L112 53Z', '#6b3b46'));
  s.add(path('M50 62C56 44 104 38 116 56C126 74 112 92 98 98C88 106 74 106 66 98C54 92 44 78 50 62Z', coat));
  s.add(path('M50 68C48 82 58 94 68 99C76 105 88 105 97 98C110 92 119 82 117 68C108 70 96 76 88 84Q82 88 76 84C68 76 58 70 50 68Z', cream));
  s.add(oval(82, 93, 5, 3.8, '#3a2833'), line('M82 97Q82 101 77 102M82 97Q82 101 87 102', '#6b3b46', 1.5), line('M59 74Q65 80 72 76M94 75Q101 79 107 72', '#4a2c3a', 2.4), oval(60, 84, 5, 3, '#ff9c86', dim(0.5)), oval(106, 83, 5, 3, '#ff9c86', dim(0.5)));
});
make('mushrooms', 92, 84, (s) => {
  const one = (x, y, q, tone) => at(x, y, 0, path(`M${pt(-q * 0.17, 0)}C${pt(-q * 0.13, -q * 0.4)} ${pt(-q * 0.15, -q * 0.6)} ${pt(-q * 0.12, -q * 0.8)}L${pt(q * 0.12, -q * 0.8)}C${pt(q * 0.15, -q * 0.6)} ${pt(q * 0.15, -q * 0.3)} ${pt(q * 0.2, 0)}Z`, s.linear([[0, '#f0dcd0'], [1, '#fffaf2']]))
    + path(`M${pt(-q * 0.6, -q * 0.72)}C${pt(-q * 0.56, -q * 1.45)} ${pt(q * 0.56, -q * 1.45)} ${pt(q * 0.6, -q * 0.72)}Q${pt(0, -q * 0.52)} ${pt(-q * 0.6, -q * 0.72)}Z`, s.linear([[0, lighten(tone, 0.25)], [1, darken(tone, 0.12)]]))
    + [[-0.25, -1.02, 0.09], [0.1, -1.14, 0.075], [0.3, -0.9, 0.08], [-0.02, -0.84, 0.06], [-0.44, -0.8, 0.05]].map(([a, b, c]) => oval(a * q, b * q, c * q, c * q * 0.8, '#fff8ee')).join(''));
  s.add(one(30, 84, 52, '#f08a86'), one(66, 84, 36, '#f4a08d'), one(48, 84, 22, '#f7b7a0'));
});
make('glow', 40, 40, (s) => s.add(dot(20, 20, 20, s.radial([[0, '#fff6c2', 0.95], [0.25, '#ffe88f', 0.6], [1, '#ffe88f', 0]])), dot(20, 20, 3, '#fffdf0')));

// MARK: Tulip

const tulipSprite = (name, tone, h, lean) => make(name, 96, h, (s) => {
  s.add(line(`M48 ${h}Q${f(48 + lean * 1.4)} ${f(h * 0.6)} ${f(48 + lean)} 76`, '#7fae7d', 5));
  s.add(at(46, h, -16, leaf(s, h * 0.58, 26, '#90bf8a', { curl: -14, veins: 0 })), at(50, h, 18, leaf(s, h * 0.48, 24, '#7fb07e', { curl: 14, veins: 0 })));
  s.add(at(48 + lean, 78, lean * 0.7, tulip(s, 72, tone)));
});
tulipSprite('tulip_pink', '#ff9dbb', 220, 5);
tulipSprite('tulip_butter', '#ffd27a', 190, -6);
tulipSprite('tulip_lilac', '#c3a5f0', 206, 3);
tulipSprite('tulip_coral', '#ff9d85', 170, -3);
make('bunny', 122, 150, (s) => {
  const fur = s.linear([[0, '#fffaf5'], [1, '#ecd9d6']]);
  s.add(oval(62, 143, 48, 6, '#5a3a62', dim(0.12)), dot(108, 118, 13, '#fffdfa'), oval(66, 110, 44, 36, fur), oval(86, 124, 24, 20, s.linear([[0, '#fdf1ec'], [1, '#e3cbca']])), oval(84, 141, 21, 6.5, '#fff7f2'), oval(38, 138, 14, 7.5, '#fffaf5'), oval(56, 140, 12, 6.5, '#f8e9e5'));
  s.add(oval(44, 74, 32, 28, fur), oval(26, 82, 8, 5.4, '#ffb9b6', dim(0.6)), oval(57, 83, 8, 5.4, '#ffb9b6', dim(0.6)));
  s.add(dot(31, 71, 4, '#3a2833'), dot(29.8, 69.6, 1.4, '#fff'), dot(54, 71, 4, '#3a2833'), dot(52.8, 69.6, 1.4, '#fff'), path('M38 79Q42 77 46 79Q44 84 42 84Q40 84 38 79Z', '#f08e98'), line('M42 84Q42 89 37 89M42 84Q42 89 47 89', '#c98f92', 1.5), line('M22 80L6 77M22 84L7 86M62 80L78 77M62 84L77 86', '#d9bfbd', 1, dim(0.8)));
});
make('bunny_ear', 28, 66, (s) => s.add(path('M10 65C-1 44 2 10 12 1C24 8 30 40 20 65Z', s.linear([[0, '#fffaf5'], [1, '#f3e2de']])), path('M12 58C6 42 7 18 13 9C20 18 22 40 17 58Z', s.linear([[0, '#ffc9c8'], [1, '#ffaeb2']]))));

// MARK: Moonflower

make('moon', 170, 170, (s) => s.add(dot(85, 85, 85, s.radial([[0, '#fff3d6', 0.55], [0.5, '#ffe9c4', 0.2], [1, '#ffe9c4', 0]])), dot(85, 85, 45, s.linear([[0, '#fffaf0'], [1, '#ffe2bf']], 0, 0, 1, 1)), ...[[70, 74, 9], [98, 96, 12], [96, 66, 5], [74, 102, 6], [112, 80, 4]].map(([x, y, q]) => dot(x, y, q, '#f3cfae', dim(0.45)))));
make('moonflower_vine', 210, 300, (s, r) => {
  const v = [[4, 300], [46, 252], [30, 200], [74, 158], [62, 104], [112, 70], [120, 26], [168, 8]];
  s.add(limb(v, 6, 2, '#6f93a0'), line('M74 158q34 -10 44 14q4 16 -10 16q-9 -1 -7 -9M112 70q32 4 38 26q0 12 -9 11', '#86a9b2', 2));
  for (let i = 0; i < 12; i++) { const [x, y, a] = along(v, 0.05 + i * 0.073); s.add(at(x, y, a + (i % 2 ? 150 : 20), leaf(s, r.between(32, 48), r.between(24, 34), r.pick(['#7fa9ad', '#6d989f', '#94bdb9']), { belly: 0.24, veins: 4, curl: r.between(-6, 6) }))); }
  const bloom = (q) => { let o = ''; const pts = []; for (let i = 0; i < 40; i++) pts.push(polar(i / 40 * 6.2832 - Math.PI / 2, q * (0.93 + 0.07 * Math.cos(i / 40 * 6.2832 * 5)))); o += path(spline(pts, true), s.glow([[0, '#f5f0c0'], [0.22, '#fffdf2'], [0.7, '#f6f2ff'], [1, '#d6cdf6']], q)); for (let i = 0; i < 5; i++) o += `<g transform="rotate(${i * 72})">${path(`M-2.4 0L0 ${f(-q * 0.96)}L2.4 0Z`, '#ffffff')}${line(`M-3 -6Q${f(-q * 0.2)} ${f(-q * 0.5)} ${f(-q * 0.1)} ${f(-q * 0.86)}M3 -6Q${f(q * 0.2)} ${f(-q * 0.5)} ${f(q * 0.1)} ${f(-q * 0.86)}`, '#b9aee6', 0.9, dim(0.5))}</g>`; return o + dot(0, 0, q * 0.1, '#e9dc8f') + dot(0, 0, q * 0.05, '#fffbe0'); };
  s.add(at(66, 176, 10, bloom(38), 1, 0.92), at(120, 62, -14, bloom(32), 1, 0.88), at(36, 240, 30, bloom(27), 0.94, 1), at(162, 20, 0, bloom(18)));
});
make('star', 18, 18, (s) => s.add(path('M9 0Q9.8 8.2 18 9Q9.8 9.8 9 18Q8.2 9.8 0 9Q8.2 8.2 9 0Z', '#fff7e0')));
make('owl', 86, 104, (s) => {
  s.add(path('M43 6C66 6 76 24 76 50C76 78 64 96 43 96C22 96 10 78 10 50C10 24 20 6 43 6Z', s.linear([[0, '#b7a4cf'], [1, '#8a78ad']])), path('M12 14Q14 2 28 10L34 18ZM74 14Q72 2 58 10L52 18Z', '#9b88bb'));
  s.add(path('M43 44C58 44 62 58 60 74C58 88 50 93 43 93C36 93 28 88 26 74C24 58 28 44 43 44Z', '#f2e8f5'));
  for (let y = 0; y < 5; y++) for (let x = 0; x < 4 - (y % 2); x++) s.add(line(`M${f(31.5 + x * 7.6 + (y % 2) * 3.8)} ${f(56 + y * 7.4)}q2.6 3 5.2 0`, '#a893c6', 1.5));
  s.add(path('M10 44C4 60 8 82 22 90C22 74 20 56 10 44ZM76 44C82 60 78 82 64 90C64 74 66 56 76 44Z', '#7d6aa2'));
  s.add(dot(29, 32, 15, '#fbf4fb'), dot(57, 32, 15, '#fbf4fb'), dot(30, 33, 8.6, '#ffc766'), dot(56, 33, 8.6, '#ffc766'), dot(30.6, 33, 5.2, '#2b2033'), dot(55.4, 33, 5.2, '#2b2033'), dot(28.8, 31, 1.7, '#fff'), dot(53.6, 31, 1.7, '#fff'), path('M43 36L48 42Q43 51 38 42Z', '#f3a552'), line('M34 97l0 5M38 97l0 5M48 97l0 5M52 97l0 5', '#f3a552', 2.6));
});
make('bough', 230, 60, (s) => s.add(limb([[236, 22], [170, 30], [100, 26], [40, 38], [2, 36]], 15, 3, s.linear([[0, '#7b6a92'], [1, '#55476e']])), at(60, 34, -30, leaf(s, 32, 16, '#7fa9ad', { curl: 4 })), at(34, 40, 200, leaf(s, 28, 15, '#6d989f')), at(8, 36, -80, leaf(s, 28, 14, '#94bdb9')), at(150, 32, 170, leaf(s, 26, 14, '#7fa9ad'))));

// MARK: Wisteria

const raceme = (name, w, h, tones) => make(name, w, h, (s, r) => {
  const c = w / 2;
  s.add(line(`M${c} 0Q${f(c + 4)} ${f(h * 0.5)} ${c} ${h - 8}`, '#a3b184', 2.4));
  const rows = Math.round(h / 10.5);
  for (let i = 0; i < rows; i++) {
    const t = i / rows, y = 14 + i * 10, spread = (w * 0.42) * (1 - t) ** 0.75 + 2, q = 10.5 - t * 6.2;
    const n = Math.max(1, Math.round(5 - t * 4));
    for (let k = 0; k < n; k++) {
      const x = c + (n === 1 ? 0 : (k / (n - 1) - 0.5) * 2 * spread) + r.between(-3, 3);
      const tone = mix(r.pick(tones), '#ffffff', r.between(0, 0.22));
      s.add(at(x, y + r.between(-3, 3), (x - c) * 0.9, path(petal(q * 1.5, q * 1.9, { belly: 0.6 }), s.linear([[0, lighten(tone, 0.5)], [1, tone]])) + oval(0, -q * 0.62, q * 0.2, q * 0.32, '#fff6c4') + path(`M${pt(-q * 0.5, 0)}Q${pt(0, q * 1.05)} ${pt(q * 0.5, 0)}Q${pt(0, -q * 0.32)} ${pt(-q * 0.5, 0)}Z`, darken(tone, 0.16))));
    }
  }
});
raceme('wisteria_long', 78, 250, ['#b69af0', '#a486e6', '#cbb2f7']);
raceme('wisteria_mid', 68, 186, ['#c7a8f2', '#d7bdf8', '#b193ea']);
raceme('wisteria_pink', 60, 146, ['#efb0dd', '#e79bd2', '#f7c9e8']);
make('wisteria_canopy', 420, 96, (s, r) => {
  s.add(limb([[-6, 16], [90, 30], [190, 18], [300, 34], [426, 18]], 13, 11, s.linear([[0, '#a68b86'], [1, '#77605f']])), limb([[-6, 38], [110, 18], [230, 36], [426, 8]], 6, 5, '#8d7472'));
  for (let i = 0; i < 46; i++) s.add(at(r.between(0, 420), r.between(4, 40), r.between(96, 264), leaf(s, r.between(26, 44), r.between(11, 17), r.pick(['#a9cc94', '#93bb80', '#c2dcab']), { veins: 3, curl: r.between(-5, 5) })));
});
make('hummingbird_body', 130, 92, (s) => {
  // Hovering upright: bill level, chest full, tail fanned down behind.
  s.add(path('M74 52L104 86Q99 92 92 88L64 60Z', '#3f7f7c'), path('M78 50L116 80Q113 87 105 84L68 58Z', '#5aa39b'), path('M80 48L122 70Q121 78 112 76L72 55Z', '#7cc2b4'));
  s.add(path('M34 20C38 8 54 6 60 17C64 25 80 32 86 46C90 57 82 66 70 66C54 66 40 54 37 40C35 33 32 28 34 20Z', s.linear([[0, '#93dcc8'], [0.55, '#5fb3a8'], [1, '#3f8a88']], 0, 0, 1, 1)));
  s.add(path('M35 27C34 45 48 64 70 66C77 66 82 64 85 60C72 56 60 48 52 38C46 31 40 28 35 27Z', '#fdf6ee'));
  s.add(path('M34 25C34 36 40 45 48 48C55 45 54 34 48 28C43 24 37 23 34 25Z', s.linear([[0, '#ff8fb0'], [1, '#dd4f86']])), ...[[40, 32], [45, 36], [43, 41], [49, 42], [49, 35]].map(([x, y]) => oval(x, y, 2, 1.3, '#ffc4d6', dim(0.8))));
  s.add(path('M35 17L2 19.5Q1 20.6 2 21.4L34 24Z', '#3a3346'), dot(43, 17, 3.4, '#2b2033'), dot(42, 15.8, 1.1, '#fff'), line('M54 16Q62 26 74 34M52 21Q62 31 76 42', '#d2f5ea', 1.4, dim(0.6)));
});
make('hummingbird_wing', 58, 84, (s) => {
  s.add(path('M53 81C40 74 30 62 26 52C16 42 10 28 6 6Q7 0 12 5C34 18 54 44 57 76Q57 83 53 81Z', s.linear([[0, '#e3f8f2', 0.9], [1, '#4f9f99', 0.95]])));
  s.add(line('M53 78Q28 50 11 10M54 74Q36 46 22 19M55 68Q44 46 34 30M52 79Q38 68 30 54', '#3f857f', 1, dim(0.5)));
});
make('petal_lilac', 18, 18, (s) => s.add(at(9, 17, 10, path(petal(15, 12), s.linear([[0, '#f3eaff'], [1, '#b99af0']])))));
make('pollen', 10, 10, (s) => s.add(dot(5, 5, 5, '#ffffff', dim(0.45)), dot(5, 5, 2.4, '#ffffff')));

export const sprites = S;

// Light, air and distance.
for (const [name, core, edge, strength = 1] of [['sun_warm', '#fff3c9', '#ffd9a0'], ['sun_rose', '#fff4f2', '#ffc2d2'], ['sun_cool', '#ffffff', '#d9f6ff'], ['sun_pale', '#fffdf2', '#fff3da'], ['sun_moon', '#c9b8f5', '#8f7fd8', 0.42]]) {
  make(name, 300, 300, (s) => s.add(dot(150, 150, 150, s.radial([[0, core, 0.95 * strength], [0.18, core, 0.7 * strength], [0.45, edge, 0.32 * strength], [0.75, edge, 0.09 * strength], [1, edge, 0]]))));
}
// Ridges fade into the air at their feet, so whatever stands in front looks nearer.
for (const [name, tone, seed] of [['ridge_rose', '#f2a9bd', 3], ['ridge_sage', '#9fc7a8', 8], ['ridge_mint', '#a9d6c4', 5], ['ridge_lilac', '#b7a8e6', 11], ['ridge_plum', '#5a4a97', 21]]) {
  make(name, 420, 170, (s) => {
    const r = seeded(seed), crest = (y, wobble) => { const p = []; for (let i = -1; i <= 8; i++) p.push([i * 60, y + r.between(-wobble, wobble)]); return p; };
    const ridge = (points, fill) => path(`${spline(points)}L480 170L-60 170Z`, fill);
    s.add(ridge(crest(46, 24), s.linear([[0, tone, 0.34], [1, tone, 0]])), ridge(crest(88, 20), s.linear([[0, tone, 0.5], [1, tone, 0.04]])));
  });
}
make('cloud', 240, 90, (s) => {
  const puff = s.linear([[0, '#ffffff', 0.95], [1, '#ffffff', 0.12]]);
  s.add(path('M24 78C4 78 2 56 24 53C24 34 48 26 62 37C72 10 116 4 132 30C150 16 180 26 180 46C206 40 226 56 214 70C210 77 202 78 194 78Z', puff));
});
// Light on moving water.
make('shimmer', 300, 60, (s) => { for (const [x, y, w] of [[60, 14, 90], [170, 26, 120], [96, 42, 70], [232, 48, 60]]) s.add(oval(x, y, w / 2, 2.2, s.radial([[0, '#ffffff', 0.8], [1, '#ffffff', 0]]))); });
