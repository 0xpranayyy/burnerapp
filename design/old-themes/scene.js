// Draws a scene. ios/Matchhead/Design/ThemeScene.swift does exactly the same sums: change both together.
const TAU = Math.PI * 2, rad = Math.PI / 180;
const wave = (t, m) => Math.sin((t / m.period) * TAU + (m.phase ?? 0));
const fract = (n) => n - Math.floor(n);
export function drawScene(ctx, theme, images, W, H, t) {
  const sky = ctx.createLinearGradient(0, 0, 0, H);
  theme.sky.forEach((c, i) => sky.addColorStop(i / (theme.sky.length - 1), c));
  ctx.fillStyle = sky; ctx.fillRect(0, 0, W, H);
  const particles = (after) => theme.particles.filter((p) => (p.kind === 'twinkle') !== after).forEach((p) => {
    for (let i = 0; i < p.count; i++) {
      const a = fract(i * 0.618034 + 0.13), b = fract(i * 0.381966 * 1.7 + 0.41), c = fract(i * 0.754877 + 0.27);
      const image = images[p.sprites[i % p.sprites.length]], size = (p.size[0] + (p.size[1] - p.size[0]) * b) * W;
      let x = a * W, y = c * H, rot = 0, alpha = 1;
      if (p.kind === 'twinkle') { alpha = 0.25 + 0.75 * (0.5 + 0.5 * Math.sin(t * p.speed * TAU * (0.6 + b) + i * 2.1)); y *= 0.7; } else {
        const travel = fract(c + (t * p.speed * (0.7 + b * 0.6) * W) / H);
        y = (p.kind === 'fall' ? travel * 1.15 - 0.075 : 1.05 - travel * 1.1) * H;
        x += Math.sin(t * (0.5 + b * 0.5) + i) * W * 0.05 + (p.kind === 'fall' ? -travel * W * 0.16 + W * 0.08 : 0);
        rot = p.kind === 'fall' ? t * (0.5 + b) + i : 0;
        alpha = Math.min(1, Math.sin(travel * Math.PI) * 2.2);
      }
      ctx.save(); ctx.globalAlpha = alpha; ctx.translate(x, y); ctx.rotate(rot);
      ctx.scale(p.kind === 'fall' ? 0.45 + 0.55 * Math.abs(Math.cos(t * (0.9 + b) + i)) : 1, 1);
      ctx.drawImage(image, -size / 2, -size / 2, size, size); ctx.restore();
    }
  });
  particles(false);
  for (const l of theme.layers) {
    const image = images[l.sprite], w = l.w * W, h = (w * image.height) / image.width;
    let x = l.x * W, y = l.from === 'top' ? l.y * W : H - l.y * W, rot = (l.rot ?? 0) * rad, sx = l.flip ? -1 : 1, sy = l.up ? -1 : 1;
    if (l.sway) rot += wave(t, l.sway) * l.sway.deg * rad;
    if (l.buzz) rot += wave(t, l.buzz) * l.buzz.deg * rad;
    if (l.bob) { x += wave(t, l.bob) * l.bob.dx * W; y += Math.sin((t / l.bob.period) * TAU * 2 + l.bob.phase) * l.bob.dy * W; }
    if (l.breathe) sy *= 1 + (0.5 + 0.5 * wave(t, l.breathe)) * l.breathe.amount;
    if (l.pulse) { const k = fract(t / l.pulse.period + l.pulse.phase / TAU); sx *= 0.6 + k * 0.6; sy *= 0.6 + k * 0.6; ctx.globalAlpha = Math.sin(k * Math.PI); }
    if (l.orbit) {
      const o = l.orbit, a = o.phase + o.turn * (t / o.period) * TAU;
      x += Math.cos(a) * o.rx * W; y += Math.sin(a) * o.ry * W;
      rot += Math.atan2(Math.cos(a) * o.ry * o.turn, -Math.sin(a) * o.rx * o.turn) + Math.sin(t * 5.4) * 0.035;
    }
    if (l.flutter) {
      const m = l.flutter, a = (t / m.period) * TAU + m.phase;
      x += Math.sin(a) * m.dx * W; y += Math.sin(a * 2 + 1) * m.dy * W;
      rot += Math.cos(a) * 0.35; sx *= 0.3 + 0.7 * Math.abs(Math.cos((t / m.flap) * Math.PI));
    }
    ctx.save(); ctx.translate(x, y); ctx.rotate(rot); ctx.scale(sx, sy);
    if (l.tail) {
      const q = l.tail, tail = images[q.sprite], tw = q.w * w, th = (tw * tail.height) / tail.width;
      ctx.save(); ctx.translate((q.at[0] - l.anchor[0]) * w, (q.at[1] - l.anchor[1]) * h); ctx.rotate(Math.sin((t / q.period) * TAU) * q.deg * rad);
      ctx.drawImage(tail, -q.anchor[0] * tw, -q.anchor[1] * th, tw, th); ctx.restore();
    }
    ctx.drawImage(image, -l.anchor[0] * w, -l.anchor[1] * h, w, h); ctx.restore(); ctx.globalAlpha = 1;
  }
  particles(true);
}
