// Ink, flat fills, one line weight. Everything is drawn in a 400 x 360 box.
export const INK = '#16110f'; export const W = 2.05;
let uid = 0;
const r1 = (n) => Math.round(n * 10) / 10;
export const flat = (d, f, o = 1) => `<path d="${d}" fill="${f}"${o < 1 ? ` opacity="${o}"` : ''}/>`;
export const line = (d, w = W, c = INK) => `<path d="${d}" fill="none" stroke="${c}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/>`;
/** A filled shape: flat colour, anything drawn inside it, then the ink on top. */
export const shape = (d, f, inside = '', w = W) => { const id = `c${uid++}`; return (inside ? `<clipPath id="${id}"><path d="${d}"/></clipPath>` : '') + flat(d, f) + (inside ? `<g clip-path="url(#${id})">${inside}</g>` : '') + line(d, w); };
export const at = (x, y, body, rot = 0, s = 1, sy = s) => `<g transform="translate(${r1(x)} ${r1(y)})${rot ? ` rotate(${r1(rot)})` : ''}${s !== 1 || sy !== s ? ` scale(${s} ${sy})` : ''}">${body}</g>`;
/** Its own moving part: turns around (x, y). */
export const move = (x, y, kind, body, delay = 0) => `<g class="m ${kind}" style="transform-origin:${x}px ${y}px;animation-delay:-${delay}s">${body}</g>`;
export const ell = (x, y, rx, ry = rx) => `M${r1(x - rx)} ${r1(y)}a${r1(rx)} ${r1(ry)} 0 1 0 ${r1(rx * 2)} 0a${r1(rx)} ${r1(ry)} 0 1 0 ${r1(-rx * 2)} 0Z`;
/** A smooth line through points. */
export const curve = (pts, closed = false) => {
  const n = pts.length, g = (i) => closed ? pts[(i + n) % n] : pts[Math.max(0, Math.min(n - 1, i))]; let d = `M${r1(pts[0][0])} ${r1(pts[0][1])}`;
  for (let i = 0; i < (closed ? n : n - 1); i++) { const [a, b, c, e] = [g(i - 1), g(i), g(i + 1), g(i + 2)]; d += `C${r1(b[0] + (c[0] - a[0]) / 6)} ${r1(b[1] + (c[1] - a[1]) / 6)} ${r1(c[0] - (e[0] - b[0]) / 6)} ${r1(c[1] - (e[1] - b[1]) / 6)} ${r1(c[0])} ${r1(c[1])}`; }
  return d + (closed ? 'Z' : '');
};
const sample = (pts, k = 8) => { const o = []; const g = (i) => pts[Math.max(0, Math.min(pts.length - 1, i))]; for (let i = 0; i < pts.length - 1; i++) for (let j = 0; j < k; j++) { const t = j / k, [a, b, c, e] = [g(i - 1), g(i), g(i + 1), g(i + 2)]; o.push([0, 1].map((q) => .5 * (2 * b[q] + (c[q] - a[q]) * t + (2 * a[q] - 5 * b[q] + 4 * c[q] - e[q]) * t * t + (3 * b[q] - a[q] - 3 * c[q] + e[q]) * t ** 3))); } o.push(pts.at(-1)); return o; };
/** A tapering band along a line: stems, branches, tails, fish. `width(t)` is half its thickness. */
export const band = (pts, width) => { const c = sample(pts), l = [], r = []; c.forEach((p, i) => { const a = c[Math.max(0, i - 1)], b = c[Math.min(c.length - 1, i + 1)], h = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1, w = width(i / (c.length - 1)), nx = -(b[1] - a[1]) / h * w, ny = (b[0] - a[0]) / h * w; l.push([p[0] + nx, p[1] + ny]); r.unshift([p[0] - nx, p[1] - ny]); }); const all = [...l, ...r].filter((_, i) => i % 2 === 0); return curve(all, true); };
export const along = (pts, t) => { const c = sample(pts), i = Math.min(c.length - 2, Math.floor(t * (c.length - 1))); return [c[i][0], c[i][1], Math.atan2(c[i + 1][1] - c[i][1], c[i + 1][0] - c[i][0]) * 180 / Math.PI]; };
/** Foliage: a bumpy outline. */
export const puff = (x, y, rx, ry, n = 11, seed = 1) => { const p = []; for (let i = 0; i < n; i++) { const a = i / n * Math.PI * 2 + seed, k = 1 + .09 * Math.sin(i * 2.7 + seed * 5); p.push([x + Math.cos(a) * rx * k, y + Math.sin(a) * ry * k]); } let d = `M${r1(p[0][0])} ${r1(p[0][1])}`; for (let i = 1; i <= n; i++) { const a = p[i - 1], b = p[i % n], r = Math.hypot(b[0] - a[0], b[1] - a[1]) * .56; d += `A${r1(r)} ${r1(r)} 0 0 1 ${r1(b[0])} ${r1(b[1])}`; } return d + 'Z'; };

// Plants
export const leaf = (len, w, f, dark, rib = true) => shape(`M0 0C${len * .25} ${-w} ${len * .7} ${-w * .9} ${len} 0C${len * .72} ${w * .8} ${len * .28} ${w} 0 0Z`, f, flat(`M0 0L${len} 0L${len} ${w}L0 ${w}Z`, dark)) + (rib ? line(`M0 0L${len * .82} 0`, 1.8) : '');
export const blossom = (r, f, dark, eye = '#f7cf4d') => { let o = ''; for (let i = 0; i < 5; i++) o += `<g transform="rotate(${i * 72})">${shape(`M0 0C${-r * .62} ${-r * .3} ${-r * .6} ${-r * .98} ${-r * .17} ${-r}L0 ${-r * .84}L${r * .17} ${-r}C${r * .6} ${-r * .98} ${r * .62} ${-r * .3} 0 0Z`, f, flat(ell(0, 0, r * .46), dark))}</g>`; for (let i = 0; i < 5; i++) { const a = (i * 72 + 36) * Math.PI / 180; o += line(`M0 0L${r1(Math.sin(a) * r * .42)} ${r1(-Math.cos(a) * r * .42)}`, 1.7) + flat(ell(Math.sin(a) * r * .46, -Math.cos(a) * r * .46, 1.9), INK); } return o + shape(ell(0, 0, r * .14), eye, '', 1.8); };
export const bud = (f, r = 7) => shape(ell(0, -r, r * .82, r), f) + flat(`M${-r * .6} ${-r * .3}Q0 ${r * .5} ${r * .6} ${-r * .3}L0 ${-r}Z`, INK);
export const daisy = (r, f = '#fffaf0', dark = '#e3d7c4', eye = '#f4b52c', n = 13) => { let o = ''; for (let i = 0; i < n; i++) o += `<g transform="rotate(${r1(i * 360 / n)})">${shape(`M${-r * .1} ${-r * .2}C${-r * .27} ${-r * .55} ${-r * .2} ${-r} 0 ${-r * (i % 2 ? 1 : .93)}C${r * .2} ${-r} ${r * .27} ${-r * .55} ${r * .1} ${-r * .2}Z`, f, flat(`M0 0L${r * .3} 0L${r * .3} ${-r}L${r * .04} ${-r}Z`, dark), 1.7)}</g>`; return o + shape(ell(0, 0, r * .32), eye, flat(ell(r * .1, r * .12, r * .32), '#d98a16') + flat(ell(-r * .06, -r * .07, r * .22), eye)); };
export const poppy = (r, f = '#e8432e', dark = '#b3261d') => shape(curve([[-r * .2, -r * .1], [-r * .95, -r * .55], [-r * .7, -r * 1.05], [0, -r * .92], [r * .75, -r * 1.05], [r * .95, -r * .45], [r * .3, r * .05]], true), dark) + shape(curve([[-r * .3, r * .5], [-r * 1.05, r * .15], [-r * 1.02, -r * .5], [-r * .45, -r * .42], [0, -r * .2], [r * .45, -r * .46], [r * 1.04, -r * .4], [r * 1, r * .2], [r * .3, r * .52]], true), f, line(`M${-r * .75} ${-r * .15}Q${-r * .5} ${r * .1} ${-r * .3} ${r * .3}M${r * .75} ${-r * .1}Q${r * .5} ${r * .1} ${r * .32} ${r * .3}M0 ${r * .1}V${r * .36}`, 1.8)) + shape(ell(0, -r * .32, r * .27, r * .19), '#2c2523') + line(`M${-r * .14} ${-r * .36}h${r * .28}`, 1.6, '#f4b52c');
export const tulip = (s, f, dark, lit) => at(0, 0, shape('M-17 -4C-27 -28 -21 -50 -15 -60C-8 -54 -4 -48 0 -40C4 -48 8 -54 15 -60C21 -50 27 -28 17 -4C10 5 -10 5 -17 -4Z', dark) + shape('M0 4C-17 0 -18 -34 0 -64C18 -34 17 0 0 4Z', f, flat('M3 6C18 0 18 -34 0 -64L30 -60V10Z', dark, .55) + line('M-6 -10Q-9 -28 -3 -42', 2, lit)), 0, s);
/** The one thing in every scene: a match. */
export const match = (lit = false) => shape('M-34 -3L22 -3L22 3L-34 3Z', '#e9c98d', flat('M-34 0H22V4H-34Z', '#c9a263'), 2.3) + shape('M18 -4.5C23 -8 36 -7 36 0C36 7 23 8 18 4.5Z', lit ? INK : '#d8362a', lit ? '' : line('M24 -3h5', 2, '#ff9d86'), 1.8);
