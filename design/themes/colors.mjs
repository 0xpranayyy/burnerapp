// Works out each theme's colours. Everything happens in OKLab, where equal steps look equal.
const hex = (c) => [1, 3, 5].map((i) => parseInt(c.slice(i, i + 2), 16) / 255);
const linear = (v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
const gamma = (v) => (v <= 0.0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - 0.055);

export function toLab(c) {
  const [r, g, b] = hex(c).map(linear);
  const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return [0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s, 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s, 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s];
}

export function fromLab([L, a, b]) {
  const l = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3, m = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3, s = (L - 0.0894841775 * a - 1.291485548 * b) ** 3;
  return `#${[4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s, -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s, -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s]
    .map((v) => Math.round(Math.min(1, Math.max(0, gamma(Math.max(0, v)))) * 255).toString(16).padStart(2, '0')).join('')}`;
}

const lum = (c) => { const [r, g, b] = hex(c).map(linear); return 0.2126 * r + 0.7152 * g + 0.0722 * b; };
export const contrast = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((m, n) => n - m); return (x + 0.05) / (y + 0.05); };

/** A blend of two colours, `t` of the way from `a` to `b`. */
const mix = (a, b, t) => { const [x, y] = [toLab(a), toLab(b)]; return fromLab(x.map((v, i) => v + (y[i] - v) * t)); };

/** Colours that mean something wherever they appear. The same ones are in Theme.swift. */
const SIGNALS = { alarm: '#ffd85c', gain: '#b5ffc6', loss: '#ffd2c2' };

/** Everything one theme wears, from the three colours it's drawn with. */
const wear = ({ top, base, accent }) => ({
  top, base, accent,
  panel: mix(base, top, 0.1), // boxes on a page
  lift: mix(base, top, 0.22), // round buttons
  quiet: mix(accent, '#ffffff', 0.4), // small print
});

const faults = (c) => [
  ['white on the page', '#ffffff', c.base, 5.5], ['white on a box', '#ffffff', c.panel, 4.5], ['white on a button', '#ffffff', c.lift, 4.5],
  ['small print on the page', c.quiet, c.base, 4.5], ['small print on a box', c.quiet, c.panel, 4.5],
  ['links on a box', c.accent, c.panel, 4.5], ['the main button', c.base, c.accent, 4.5], ['ink on the scene', '#16110f', c.top, 3],
  ...Object.entries(SIGNALS).map(([name, s]) => [name, s, c.panel, 4.5]),
].filter(([, a, b, least]) => contrast(a, b) < least);

/** Deepens the page until every word on it can be read, keeping its hue. */
export function wardrobe(theme) {
  let [L, a, b] = toLab(theme.base), colors = wear(theme);
  while (faults(colors).length && L > 0.25) { L -= 0.004; colors = wear({ ...theme, base: fromLab([L, a, b]) }); }
  const [fault] = faults(colors);
  if (fault) throw new Error(`${theme.name}: ${fault[0]} is ${contrast(fault[1], fault[2]).toFixed(2)}, below ${fault[3]}`);
  return colors;
}
