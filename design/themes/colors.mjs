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

/** The hue of `c` at a chosen lightness and strength. */
const tone = (c, L, C) => { const [, a, b] = toLab(c), h = Math.atan2(b, a); return fromLab([L, Math.cos(h) * C, Math.sin(h) * C]); };

/** Moves `c` lighter or darker, keeping its hue, until it can be read on `on`. */
export function readable(c, on, step, target = 4.6) {
  let lab = toLab(c), out = c;
  while (contrast(out, on) < target && lab[0] > 0.05 && lab[0] < 0.98) { lab = [lab[0] + step, lab[1], lab[2]]; out = fromLab(lab); }
  return out;
}

/** A few key colours, eased into enough steps that no band shows where they meet. */
export function sky(keys, steps = 11) {
  const labs = keys.map(toLab);
  return Array.from({ length: steps }, (_, i) => {
    const at = (i / (steps - 1)) * (labs.length - 1), k = Math.min(Math.floor(at), labs.length - 2), t = at - k;
    const [p0, p1, p2, p3] = [labs[Math.max(k - 1, 0)], labs[k], labs[k + 1], labs[Math.min(k + 2, labs.length - 1)]];
    // A smooth curve through the keys, rather than straight lines with corners.
    return fromLab(p1.map((_, n) => 0.5 * (2 * p1[n] + (p2[n] - p0[n]) * t + (2 * p0[n] - 5 * p1[n] + 4 * p2[n] - p3[n]) * t * t + (3 * p1[n] - p0[n] - 3 * p2[n] + p3[n]) * t ** 3)));
  });
}

/** What the rest of the app wears: [light mode, dark mode]. */
export function wardrobe(theme) {
  const base = theme.sky[0], strong = theme.isDark ? theme.sky[1] : theme.accent;
  const page = [tone(base, 0.988, 0.007), tone(strong, 0.165, 0.014)];
  const panel = [tone(base, 0.955, 0.02), tone(strong, 0.235, 0.022)];
  return {
    page, panel,
    tint: [readable(strong, panel[0], -0.01), readable(strong, panel[1], 0.01)],
    button: theme.isDark ? theme.accent : readable(theme.accent, '#ffffff', -0.01),
  };
}

/** Stops the build when words would be hard to read. */
export function check(theme, colors) {
  const pairs = [
    ['text on the button', theme.isDark ? '#33305f' : '#ffffff', colors.button, 4.5],
    ['links in light mode', colors.tint[0], colors.panel[0], 4.5], ['links in dark mode', colors.tint[1], colors.panel[1], 4.5],
    // The controls at the top, and the band the balance sits in.
    ...sky(theme.sky, 21).flatMap((c, i) => (i <= 2 || (i / 20 > theme.textY - 0.08 && i / 20 < theme.textY + 0.25) ? [[`words on the sky at ${i * 5}%`, theme.ink, c, 4.5]] : [])),
  ];
  for (const [what, a, b, least] of pairs) if (contrast(a, b) < least) throw new Error(`${theme.name}: ${what} is ${contrast(a, b).toFixed(2)}, below ${least}`);
}
