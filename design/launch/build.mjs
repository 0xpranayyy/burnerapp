// node design/launch/build.mjs <folder of real screenshots> <output folder> [store|social|film|film-tall]
// Makes the App Store pictures, social images and short film from the app's own art and its real screens.
// The screenshots come from the ios-test build on Codemagic (shots.zip), so run this again whenever the app changes.
import { execFileSync, spawn } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, rmSync } from 'node:fs';
import { createRequire } from 'node:module';
import { sprites } from '../old-themes/sprites.mjs';

const { chromium } = createRequire(import.meta.url)('playwright');
const [shots, out, only] = process.argv.slice(2);
if (!shots || !out) throw new Error('Usage: node design/launch/build.mjs <screenshots> <output> [store|social|film|film-tall]');
const root = new URL('../../', import.meta.url).pathname;
const data = (path, type) => `data:${type};base64,${readFileSync(path).toString('base64')}`;
const themes = Object.fromEntries(JSON.parse(readFileSync(`${root}design/old-themes/themes.json`, 'utf8')).map((t) => [t.id, t]));
const art = Object.fromEntries(Object.keys(sprites).map((name) => [name, `data:image/svg+xml;base64,${Buffer.from(sprites[name].toString()).toString('base64')}`]));
const scene = readFileSync(`${root}design/old-themes/scene.js`, 'utf8').replace('export function', 'function');
const html = readFileSync(new URL('stage.html', import.meta.url), 'utf8').replace('FONT', data(`${root}docs/allo.woff2`, 'font/woff2'));
const icon = data(`${root}docs/icon.png`, 'image/png');
const cache = {};
const screen = (name) => cache[name] ??= data(`${shots}/${name}.jpg`, 'image/jpeg');

const phone = (name, w, x, y, turn = 0) => `<div class="phone" style="--pw:${w}px;left:${x}px;top:${y}px;rotate:${turn}deg"><img src="${screen(name)}"></div>`;
const words = (title, body, { x, y, w, size, align = 'left' }) =>
  `<div class="words" style="left:${x}px;top:${y}px;width:${w}px;text-align:${align}"><h1 style="font-size:${size}px">${title}</h1>${body ? `<p style="font-size:${size * 0.4}px">${body}</p>` : ''}</div>`;
const mark = (x, y, size) => `<div class="words mark" style="left:${x}px;top:${y}px;font-size:${size}px"><img src="${icon}">Matchhead</div>`;

// App Store, 6.9-inch. Apple wants the app in use, and no prices.
const S = { w: 1320, h: 2868 }, top = { x: 90, y: 170, w: 1140, size: 132, align: 'center' };
const one = (name) => phone(name, 1010, 155, 800);
const STORE = [
  ['1-wallet', 'blossom', words('Your wallet<br>is a card', 'Tap your Burner to sign. The key never leaves it.', top) + one('wallet-blossom')],
  ['2-review', 'koi', words('Read it before you sign it', 'Plain words, and a warning when something looks off.', top) + one('review')],
  ['3-themes', 'foxglove', words('Eight little worlds', 'Every one of them moves.', top)
    + phone('wallet-koi', 760, -190, 900, -7) + phone('wallet-moonflower', 760, 750, 900, 7) + phone('wallet-foxglove', 900, 210, 720)],
  ['4-cards', 'wisteria', words('All your cards, side by side', 'Give each one its own look, then swipe between them.', top) + one('wallets')],
  ['5-send', 'meadow', words('Send in dollars or tokens', 'To an address, a name or a friend.', top) + one('amount')],
  ['6-explore', 'tulip', words('Apps, right inside', 'Sites see your address only if you say so.', top) + one('explore')],
];

const line = 'Your wallet is a card.<br>Tap it to sign.', sub = 'A native iPhone wallet for Burner cards.';
const wide = (w, h, theme, title, body, names) => {
  const k = h / 760, pw = 290 * k, left = w - pw * (names[1] ? 2.02 : 1.6);
  return { w, h, theme, on: mark(80 * k, 72 * k, 34 * k) + words(title, body, { x: 80 * k, y: 220 * k, w: left - 130 * k, size: 68 * k })
    + (names[1] ? phone(names[1], pw, w - pw * 1.16, 150 * k, 5) : '') + phone(names[0], pw, left, 100 * k, names[1] ? -4 : 3) };
};
const SOCIAL = {
  'share-1200x630': wide(1200, 630, 'blossom', line, sub, ['wallet-blossom', 'review']),
  'x-post-1600x900': wide(1600, 900, 'meadow', line, sub, ['wallet-meadow', 'review']),
  'x-header-1500x500': { w: 1500, h: 500, theme: 'wisteria', on: words('Tap. Read. Sign.', 'Matchhead, the iPhone wallet for Burner cards', { x: 330, y: 120, w: 840, size: 92, align: 'center' }) },
  'gallery-1-1270x760': wide(1270, 760, 'blossom', line, sub, ['wallet-blossom', 'wallets']),
  'gallery-2-1270x760': wide(1270, 760, 'koi', 'Read it before you sign it', 'What moves, who asked and what it costs, in plain words.', ['preview', 'review']),
  'gallery-3-1270x760': wide(1270, 760, 'moonflower', 'Eight little worlds', 'Painted themes that move, one for every card.', ['wallet-moonflower', 'wallet-koi']),
  'gallery-4-1270x760': wide(1270, 760, 'tulip', 'Apps, right inside', 'Swipe up and your open pages become a deck.', ['explore', 'wallet-tulip']),
  'square-1080x1080': { w: 1080, h: 1080, theme: 'meadow', on: mark(80, 76, 40) + words('Your wallet<br>is a card', 'Tap it<br>to sign.', { x: 80, y: 250, w: 520, size: 88 }) + phone('wallet-meadow', 440, 570, 130, 4) },
};

// 20 seconds. Each part: seconds, theme, title, line, screen.
const FILM = [
  [3.4, 'blossom', 'Your wallet<br>is a card', 'A Burner, in your pocket.', 'wallet-blossom'],
  [3.4, 'koi', 'Read it before<br>you sign it', 'Plain words, every time.', 'review'],
  [3.2, 'meadow', 'Send in dollars<br>or tokens', 'To an address, a name or a friend.', 'amount'],
  [3.4, 'wisteria', 'All your cards,<br>side by side', 'Swipe to switch.', 'wallets'],
  [3.2, 'moonflower', 'Eight little<br>worlds', 'Every one of them moves.', 'wallet-moonflower'],
  [3.4, 'foxglove', 'Matchhead', 'The iPhone wallet for Burner cards.', null],
];

const browser = await chromium.launch();
async function stage(w, h) {
  const page = await browser.newPage({ viewport: { width: w, height: h } });
  await page.setContent(html.replace('<style>', `<style>:root{--w:${w}px;--h:${h}px}`));
  await page.addScriptTag({ content: `${scene}; window.drawScene = drawScene;` });
  await page.evaluate(async ([art]) => {
    window.images = {};
    await Promise.all(Object.entries(art).map(async ([k, src]) => { const i = new Image(); i.src = src; await i.decode(); images[k] = i; }));
    // Words go at the top, so only what grows from the ground and drifts through the air is drawn. In a wide picture the scene
    // is drawn at a third of the width, over and over, or its flowers would be as tall as the phones.
    window.paint = (theme, t) => {
      const c = document.querySelector('canvas'), W = innerWidth, H = innerHeight, x = c.getContext('2d');
      if (c.width !== W) { c.width = W; c.height = H; }
      const ground = { ...theme, layers: theme.layers.filter((l) => l.from === 'bottom') };
      if (H > W) return drawScene(x, ground, images, W, H, t);
      const n = Math.max(2, Math.round(W / (H * 0.8))), w = W / n;
      drawScene(x, { ...theme, layers: [] }, images, W, H, t);
      for (let i = 0; i < n; i++) { x.save(); x.translate(i * w + (i % 2 ? w : 0), 0); x.scale(i % 2 ? -1 : 1, 1); x.beginPath(); x.rect(0, 0, w + 0.5, H); x.clip(); drawScene(x, { ...ground, sky: ['#0000', '#0000'], particles: [] }, images, w, H, t); x.restore(); }
    };
    await document.fonts.load('700 40px Allo');
  }, [art]);
  return page;
}
async function still(path, { w, h, theme, on, t = 4 }) {
  const page = await stage(w, h);
  await page.evaluate(async ([theme, on, t]) => {
    paint(theme, t); document.documentElement.style.setProperty('--ink', theme.ink);
    document.querySelector('#on').innerHTML = on; await Promise.all([...document.images].map((i) => i.decode()));
  }, [themes[theme], on, t]);
  await page.screenshot({ path }); await page.close();
}

async function film(path, w, h) {
  const FPS = 30, tall = h > w, k = tall ? w / 1080 : h / 1080, parts = [];
  await Promise.all([[0, 2], [2, 4], [4, 6]].map(async ([from, to]) => {
    const page = await stage(w, h), file = `${path}.${from}.mp4`; parts[from / 2] = file;
    const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-r', String(FPS), '-c:v', 'mjpeg', '-i', '-', '-c:v', 'libx264', '-threads', '2', '-crf', '18', '-pix_fmt', 'yuv420p', file], { stdio: ['pipe', 'inherit', 'inherit'] });
    for (let i = from; i < to; i++) {
      const [seconds, scenery, title, body, name] = FILM[i], theme = name || tall ? scenery : 'tulip', pw = (tall ? 700 : 440) * k;
      const text = tall ? { x: 60 * k, y: 150 * k, w: 960 * k, size: 116 * k, align: 'center' } : { x: 170 * k, y: 130 * k, w: 900 * k, size: 124 * k };
      const on = name ? words(title, body, text) + phone(name, pw, tall ? (w - pw) / 2 : w - pw - 260 * k, tall ? 560 * k : 62 * k)
        : `<div class="words" style="left:0;width:${w}px;top:${h * (tall ? 0.28 : 0.09)}px;text-align:center"><img src="${icon}" style="width:${190 * k}px;border-radius:${46 * k}px;margin-bottom:${34 * k}px"><h1 style="font-size:${132 * k}px">${title}</h1><p style="font-size:${46 * k}px">${body}</p></div>`;
      await page.evaluate(async ([theme, on]) => {
        window.theme = theme; document.documentElement.style.setProperty('--ink', theme.ink);
        document.querySelector('#on').innerHTML = on; await Promise.all([...document.images].map((i) => i.decode()));
      }, [themes[theme], on]);
      const count = Math.round(seconds * FPS);
      for (let f = 0; f < count; f++) {
        await page.evaluate(([s, seconds]) => {
          paint(theme, 2 + s);
          const ease = (v) => 1 - (1 - Math.min(1, Math.max(0, v))) ** 4, leave = Math.min(1, Math.max(0, (seconds - s) / 0.22));
          const a = ease(s / 0.8), b = ease((s - 0.1) / 0.95), text = document.querySelector('.words'), phone = document.querySelector('.phone');
          Object.assign(text.style, { opacity: a * leave, translate: `0 ${(1 - a) * 46}px` });
          if (phone) Object.assign(phone.style, { opacity: leave, translate: `0 ${(1 - b) * innerHeight * 0.8 - s * 5}px`, rotate: `${(1 - b) * 9 - 1.5 + s * 0.8}deg` });
        }, [f / FPS, seconds]);
        const shot = await page.screenshot({ type: 'jpeg', quality: 92 });
        if (!ff.stdin.write(shot)) await new Promise((go) => ff.stdin.once('drain', go));
      }
    }
    ff.stdin.end(); await new Promise((go, no) => ff.on('close', (code) => (code ? no(new Error('ffmpeg failed')) : go()))); await page.close();
  }));
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', ...parts.flatMap((p) => ['-i', p]), '-filter_complex', `${parts.map((_, i) => `[${i}:v]`).join('')}concat=n=${parts.length}:v=1[v]`, '-map', '[v]', '-c:v', 'libx264', '-crf', '20', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', path]);
  parts.forEach((p) => existsSync(p) && rmSync(p));
}

for (const d of ['app-store', 'social', 'film']) mkdirSync(`${out}/${d}`, { recursive: true });
if (!only || only === 'store') await Promise.all(STORE.map(([name, theme, on]) => still(`${out}/app-store/${name}.png`, { ...S, theme, on })));
if (!only || only === 'social') await Promise.all(Object.entries(SOCIAL).map(([name, spec]) => still(`${out}/social/${name}.png`, spec)));
if (!only || only === 'film') await film(`${out}/film/matchhead-1920x1080.mp4`, 1920, 1080);
if (only === 'film-tall') await film(`${out}/film/matchhead-1080x1920.mp4`, 1080, 1920);
await browser.close();
