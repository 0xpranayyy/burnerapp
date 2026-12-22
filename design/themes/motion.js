// How the moving parts move. ios/Matchhead/Design/ThemeScene.swift does exactly the same sums: change both together.
const swing = (t, s) => 0.5 - 0.5 * Math.cos((t / s) * Math.PI); // there and back, easing at both ends
/** Eases between [moment, value] pairs over a loop of `s` seconds. */
const keys = (t, s, pairs) => {
  const at = (t % s) / s;
  for (let i = 1; i < pairs.length; i++) if (at <= pairs[i][0]) { const [a, x] = pairs[i - 1], [b, y] = pairs[i], k = (at - a) / (b - a); return x + (y - x) * k * k * (3 - 2 * k); }
  return pairs.at(-1)[1];
};
/** [across, down, degrees, width, height] */
export const motion = {
  sway: (t) => [0, 0, -1.1 + 2.2 * swing(t, 3.6), 1, 1],
  nod: (t) => [0, 0, -1.5 + 3.5 * swing(t, 2.6), 1, 1],
  breathe: (t) => [0, 0, 0, 1 + 0.008 * swing(t, 2.4), 1 + 0.022 * swing(t, 2.4)],
  fly: (t) => { const k = swing(t, 3); return [-5 + 11 * k, 4 - 12 * k, -5 + 11 * k, 1, 1]; },
  hop: (t) => [0, -9 * swing(t, 1.8), 0, 1, 1],
  leap: (t) => { const k = swing(t, 2.8); return [0, -4 * k, -1.5 + 3 * k, 1, 1]; },
  twitch: (t) => [0, 0, keys(t, 4, [[0, 0], [0.86, 0], [0.9, -7], [0.94, 4], [1, 0]]), 1, 1],
  tilt: (t) => [0, 0, keys(t, 7, [[0, 0], [0.55, 0], [0.65, 9], [0.85, 9], [1, 0]]), 1, 1],
  blink: (t) => [0, 0, 0, 1, keys(t, 4.5, [[0, 1], [0.94, 1], [0.97, 0.08], [1, 1]])],
  hover: (t) => { const k = swing(t, 1.6); return [-3 + 6 * k, 4 - 10 * k, 0, 1, 1]; },
  flap: (t) => { const k = swing(t, 0.09); return [0, 0, -16 * k, 1 - 0.14 * k, 1]; },
};
/** Draws a scene's parts. One unit is one step in the 400 x 360 box the art is drawn in. */
export function drawParts(ctx, theme, images, unit, x, y, t) {
  for (const part of theme.parts) {
    ctx.save(); ctx.translate(x, y); ctx.scale(unit, unit);
    for (const m of part.moves) {
      const [dx, dy, turn, sx, sy] = motion[m.kind](t + m.delay);
      ctx.translate(m.x + dx, m.y + dy); ctx.rotate((turn * Math.PI) / 180); ctx.scale(sx, sy); ctx.translate(-m.x, -m.y);
    }
    ctx.drawImage(images[part.sprite], part.x, part.y, part.w, part.h); ctx.restore();
  }
}
