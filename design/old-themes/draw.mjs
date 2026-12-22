// Drawing tools for the themes. Everything here is original and made of plain fills, so Xcode can read it.
export const f = (n) => (Math.round(n * 100) / 100).toString();
export const pt = (x, y) => `${f(x)} ${f(y)}`;
export const polar = (a, r) => [Math.cos(a) * r, Math.sin(a) * r];
export const TAU = Math.PI * 2;

/** Repeatable randomness: the art is identical every time it's built. */
export function seeded(seed) {
  let s = seed >>> 0;
  const next = () => { s = (s + 0x6d2b79f5) >>> 0; let t = Math.imul(s ^ (s >>> 15), 1 | s); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
  return { next, between: (a, b) => a + (b - a) * next(), pick: (list) => list[Math.floor(next() * list.length)] };
}

const hex = (c) => [1, 3, 5].map((i) => parseInt(c.slice(i, i + 2), 16));
export const mix = (a, b, t) => `#${hex(a).map((v, i) => Math.round(v + (hex(b)[i] - v) * t).toString(16).padStart(2, '0')).join('')}`;
export const lighten = (c, t) => mix(c, '#ffffff', t);
export const darken = (c, t) => mix(c, '#2a1030', t);

/** Smooth curve through points. */
export function spline(points, closed = false, tension = 0.5) {
  const n = points.length;
  const at = (i) => (closed ? points[(i + n) % n] : points[Math.max(0, Math.min(n - 1, i))]);
  let d = `M${pt(...points[0])}`;
  for (let i = 0; i < (closed ? n : n - 1); i++) {
    const [p0, p1, p2, p3] = [at(i - 1), at(i), at(i + 1), at(i + 2)];
    const k = tension / 3 * 2 / 2;
    d += `C${pt(p1[0] + (p2[0] - p0[0]) * k, p1[1] + (p2[1] - p0[1]) * k)} ${pt(p2[0] - (p3[0] - p1[0]) * k, p2[1] - (p3[1] - p1[1]) * k)} ${pt(...p2)}`;
  }
  return d + (closed ? 'Z' : '');
}

/** Collects gradients while shapes are drawn, then wraps it all up as one SVG. */
export class Sheet {
  constructor(w, h) { this.w = w; this.h = h; this.defs = []; this.body = []; }
  add(...s) { this.body.push(...s); return this; }
  linear(stops, x1 = 0, y1 = 0, x2 = 0, y2 = 1) {
    const id = `g${this.defs.length}`;
    this.defs.push(`<linearGradient id="${id}" x1="${f(x1)}" y1="${f(y1)}" x2="${f(x2)}" y2="${f(y2)}">${this.stops(stops)}</linearGradient>`);
    return `url(#${id})`;
  }
  radial(stops, cx = 0.5, cy = 0.5, r = 0.5) {
    const id = `g${this.defs.length}`;
    this.defs.push(`<radialGradient id="${id}" cx="${f(cx)}" cy="${f(cy)}" r="${f(r)}">${this.stops(stops)}</radialGradient>`);
    return `url(#${id})`;
  }
  /** A radial gradient in drawing units, for petals that share one centre. */
  glow(stops, r) {
    const id = `g${this.defs.length}`;
    this.defs.push(`<radialGradient id="${id}" gradientUnits="userSpaceOnUse" cx="0" cy="0" r="${f(r)}">${this.stops(stops)}</radialGradient>`);
    return `url(#${id})`;
  }
  stops(list) { return list.map(([o, c, a]) => `<stop offset="${o}" stop-color="${c}"${a === undefined ? '' : ` stop-opacity="${a}"`}/>`).join(''); }
  toString() {
    return `<svg xmlns="http://www.w3.org/2000/svg" width="${this.w}" height="${this.h}" viewBox="0 0 ${this.w} ${this.h}" fill="none"><defs>${this.defs.join('')}</defs>${this.body.join('')}</svg>`;
  }
}

export const path = (d, fill, extra = '') => `<path d="${d}" fill="${fill}"${extra}/>`;
export const line = (d, stroke, width, extra = '') => `<path d="${d}" stroke="${stroke}" stroke-width="${f(width)}" stroke-linecap="round" stroke-linejoin="round"${extra}/>`;
export const dot = (x, y, r, fill, extra = '') => `<circle cx="${f(x)}" cy="${f(y)}" r="${f(r)}" fill="${fill}"${extra}/>`;
export const oval = (x, y, rx, ry, fill, extra = '') => `<ellipse cx="${f(x)}" cy="${f(y)}" rx="${f(rx)}" ry="${f(ry)}" fill="${fill}"${extra}/>`;
export const at = (x, y, rot, inner, sx = 1, sy = sx) =>
  `<g transform="translate(${pt(x, y)}) rotate(${f(rot)}) scale(${pt(sx, sy)})">${inner}</g>`;
export const dim = (a) => ` opacity="${a}"`;

/** A petal growing up from the origin. `notch` splits the tip, `belly` moves the widest point. */
export function petal(len, width, { notch = 0, belly = 0.62, base = 0.12, skew = 0 } = {}) {
  const w = width / 2;
  const b = -len * belly;
  return `M${pt(-w * base, 0)}C${pt(-w * 0.7, -len * 0.15)} ${pt(-w * 1.05, b + len * 0.2)} ${pt(-w, b)}`
    + `C${pt(-w * 0.95, b - len * 0.24)} ${pt(-w * 0.45 + skew, -len * 1.02)} ${pt(skew, -len + notch)}`
    + `C${pt(w * 0.45 + skew, -len * 1.02)} ${pt(w * 0.95, b - len * 0.24)} ${pt(w, b)}`
    + `C${pt(w * 1.05, b + len * 0.2)} ${pt(w * 0.7, -len * 0.15)} ${pt(w * base, 0)}Z`;
}

/** A leaf with a midrib and side veins, growing up from the origin. */
export function leaf(s, len, width, color, { curl = 0, veins = 5, belly = 0.42 } = {}) {
  const w = width / 2;
  const tip = [curl, -len];
  const mid = -len * belly;
  const left = `M0 0C${pt(-w, -len * 0.12)} ${pt(-w * 1.25, mid - len * 0.1)} ${pt(...tip)}`;
  const spine = `C${pt(curl * 0.3, -len * 0.66)} ${pt(0, -len * 0.33)} 0 0Z`;
  const right = `M0 0C${pt(w, -len * 0.12)} ${pt(w * 1.25, mid - len * 0.1)} ${pt(...tip)}`;
  let out = path(left + spine, s.linear([[0, lighten(color, 0.22)], [1, color]])) + path(right + spine, s.linear([[0, color], [1, darken(color, 0.16)]]));
  for (let i = 1; i <= veins; i++) {
    const y = -len * (0.14 + (i / (veins + 1)) * 0.68);
    const reach = w * 0.62 * Math.sin(Math.PI * (0.18 + 0.72 * (i / (veins + 1))));
    out += line(`M${pt(curl * (y / -len) ** 2, y)}l${pt(-reach, -len * 0.075)}M${pt(curl * (y / -len) ** 2, y)}l${pt(reach, -len * 0.075)}`, lighten(color, 0.45), 0.8, dim(0.55));
  }
  return out + line(`M0 0C${pt(0, -len * 0.33)} ${pt(curl * 0.3, -len * 0.66)} ${pt(curl * 0.97, -len * 0.96)}`, lighten(color, 0.45), 1.1, dim(0.8));
}

const ring = (n, turn, draw) => Array.from({ length: n }, (_, i) => `<g transform="rotate(${f((360 / n) * i + turn)})">${draw(i)}</g>`).join('');

/** Five notched petals, a blushing centre and fine stamens. */
export function cherry(s, r, tone, { heart = '#e0567f', gold = '#f3b545', turn = 0 } = {}) {
  const fill = s.glow([[0, mix(tone, heart, 0.62)], [0.32, mix(tone, heart, 0.18)], [0.8, tone], [1, lighten(tone, 0.5)]], r);
  let out = ring(5, turn, () => path(petal(r, r * 1.02, { notch: r * 0.13, belly: 0.6 }), fill)
    + line(`M0 ${f(-r * 0.3)}L0 ${f(-r * 0.76)}M${pt(-r * 0.08, -r * 0.3)}Q${pt(-r * 0.2, -r * 0.5)} ${pt(-r * 0.24, -r * 0.68)}M${pt(r * 0.08, -r * 0.3)}Q${pt(r * 0.2, -r * 0.5)} ${pt(r * 0.24, -r * 0.68)}`, mix(tone, heart, 0.45), r * 0.016, dim(0.5)));
  out += ring(15, turn + 8, (i) => { const l = r * (i % 2 ? 0.44 : 0.32); return line(`M0 0L0 ${f(-l)}`, lighten(heart, 0.45), r * 0.022) + dot(0, -l, r * 0.038, gold); });
  return out + dot(0, 0, r * 0.085, heart) + dot(0, 0, r * 0.045, gold);
}

/** Rings of cupped petals closing towards the middle: peony, ranunculus, camellia. */
export function ruffled(s, r, tone, deep, { rings = 6, petals = 9, turn = 0 } = {}) {
  let out = '';
  for (let k = 0; k < rings; k++) {
    const t = k / (rings - 1);
    const size = r * (1 - t * 0.8);
    const n = Math.max(4, Math.round(petals - k * 0.8));
    const fill = s.glow([[0, mix(tone, deep, 0.75)], [0.5, mix(tone, deep, 0.25 + t * 0.35)], [0.86, mix(lighten(tone, 0.12), deep, t * 0.4)], [1, lighten(tone, 0.55 - t * 0.2)]], size);
    out += ring(n, turn + k * 23, (i) => path(petal(size, size * (1.02 - t * 0.1), { belly: 0.66, notch: i % 3 === 0 ? size * 0.06 : 0, skew: i % 2 ? size * 0.05 : -size * 0.04 }), fill)
      + line(`M${pt(-size * 0.34, -size * 0.83)}Q${pt(0, -size * 1.01)} ${pt(size * 0.34, -size * 0.83)}`, mix(tone, deep, 0.35), r * 0.012, dim(0.35)));
  }
  return out + ring(3, turn, () => path(petal(r * 0.13, r * 0.12), deep));
}

export function daisy(s, r, tone = '#ffffff', { heart = '#f6b73c', turn = 0, n = 17 } = {}) {
  const back = s.glow([[0, darken(tone, 0.22)], [1, darken(tone, 0.05)]], r);
  const front = s.glow([[0, darken(tone, 0.2)], [0.45, tone], [1, lighten(tone, 0.6)]], r);
  const disc = r * 0.29;
  let out = ring(n, turn + 180 / n, () => path(petal(r * 0.97, r * 0.29, { belly: 0.7, base: 0.4 }), back));
  out += ring(n, turn, (i) => path(petal(r * (i % 3 ? 1 : 0.94), r * 0.28, { belly: 0.7, base: 0.4 }), front) + line(`M0 ${f(-r * 0.4)}L0 ${f(-r * 0.8)}`, darken(tone, 0.25), r * 0.012, dim(0.45)));
  out += dot(0, 0, disc, s.glow([[0, lighten(heart, 0.3)], [0.6, heart], [1, darken(heart, 0.22)]], disc));
  for (let i = 1; i < 34; i++) { const [x, y] = polar(i * 2.39996, disc * 0.88 * Math.sqrt(i / 34)); out += dot(x, y, r * 0.021, i % 3 ? darken(heart, 0.18) : lighten(heart, 0.5), dim(0.75)); }
  return out;
}

/** Four papery petals around a dark, dusty heart. */
export function poppy(s, r, tone, { heart = '#3b2140', turn = 0 } = {}) {
  const deep = darken(tone, 0.28);
  const big = (size, a) => {
    const fill = s.glow([[0, heart], [0.2, mix(tone, heart, 0.7)], [0.34, mix(tone, deep, 0.55)], [0.75, tone], [1, lighten(tone, 0.42)]], size);
    const edge = [];
    for (let i = 0; i <= 12; i++) { const th = -Math.PI / 2 + (i / 12 - 0.5) * 2.05; const [x, y] = polar(th, size * (0.95 + 0.045 * Math.sin(i * 2.6 + a))); edge.push([x, y]); }
    let v = '';
    for (let i = 1; i < 12; i += 1) v += `M${pt(edge[i][0] * 0.42, edge[i][1] * 0.42)}Q${pt(edge[i][0] * 0.62 + 2, edge[i][1] * 0.66)} ${pt(edge[i][0] * 0.88, edge[i][1] * 0.88)}`;
    return path(`M0 0L${pt(...edge[0])}${spline(edge).replace(/^M[^C]+/, '')}Z`, fill) + line(v, deep, r * 0.01, dim(0.28));
  };
  let out = [0, 180].map((a) => `<g transform="rotate(${turn + a})">${big(r, a)}</g>`).join('');
  out += [90, 270].map((a) => `<g transform="rotate(${turn + a})">${big(r * 0.9, a)}</g>`).join('');
  out += ring(22, 0, (i) => { const l = r * (0.26 + (i % 3) * 0.035); return line(`M0 0L0 ${f(-l)}`, heart, r * 0.012, dim(0.8)) + oval(0, -l, r * 0.02, r * 0.032, i % 2 ? '#5b3a62' : heart); });
  return out + dot(0, 0, r * 0.13, '#c9d59a') + ring(9, 0, () => line(`M0 0L0 ${f(-r * 0.115)}`, '#7f9361', r * 0.018)) + dot(0, 0, r * 0.03, '#7f9361');
}

/** Seen from the side, on its own stem base at the origin. */
export function tulip(s, h, tone) {
  const w = h * 0.7;
  const deep = darken(tone, 0.2);
  const body = s.linear([[0, lighten(tone, 0.34)], [0.55, tone], [1, deep]]);
  const back = s.linear([[0, tone], [1, darken(tone, 0.3)]]);
  const side = (k) => `M0 0C${pt(k * w * 0.42, 0)} ${pt(k * w * 0.62, -h * 0.34)} ${pt(k * w * 0.5, -h * 0.62)}C${pt(k * w * 0.46, -h * 0.8)} ${pt(k * w * 0.5, -h * 0.9)} ${pt(k * w * 0.46, -h)}C${pt(k * w * 0.2, -h * 0.86)} ${pt(k * -w * 0.1, -h * 0.5)} 0 0Z`;
  return path(petal(h * 0.96, w * 0.62, { belly: 0.56, base: 0.6, skew: w * 0.2 }), back) + path(petal(h * 0.96, w * 0.62, { belly: 0.56, base: 0.6, skew: -w * 0.2 }), back)
    + path(side(-1), body) + path(side(1), body)
    + path(petal(h * 0.9, w * 0.7, { belly: 0.5, base: 0.7 }), s.linear([[0, lighten(tone, 0.5)], [0.6, lighten(tone, 0.08)], [1, deep]]))
    + line(`M0 ${f(-h * 0.08)}L0 ${f(-h * 0.7)}M${pt(-w * 0.1, -h * 0.12)}Q${pt(-w * 0.2, -h * 0.4)} ${pt(-w * 0.1, -h * 0.66)}M${pt(w * 0.1, -h * 0.12)}Q${pt(w * 0.2, -h * 0.4)} ${pt(w * 0.1, -h * 0.66)}`, deep, h * 0.011, dim(0.3));
}

/** A tapering limb along points. Width runs from `a` to `b`. */
export function limb(points, a, b, fill) {
  const left = [], right = [];
  points.forEach((p, i) => {
    const q = points[Math.min(i + 1, points.length - 1)], o = points[Math.max(i - 1, 0)];
    const ang = Math.atan2(q[1] - o[1], q[0] - o[0]) + Math.PI / 2;
    const w = (a + (b - a) * (i / (points.length - 1))) / 2;
    left.push([p[0] + Math.cos(ang) * w, p[1] + Math.sin(ang) * w]);
    right.unshift([p[0] - Math.cos(ang) * w, p[1] - Math.sin(ang) * w]);
  });
  return path(`${spline(left)}L${spline(right).slice(1)}Z`, fill);
}
