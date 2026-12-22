// node design/themes/build.mjs — writes the theme art into the app, and a browser preview beside this file.
// Each scene is cut into the parts that move separately, and printed as pictures so every device draws the same ink.
// Needs Playwright with Chromium.
import { mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { wardrobe } from './colors.mjs';
import { themes as scenes } from './scenes.mjs';

const { chromium } = createRequire(import.meta.url)('playwright');
const here = new URL('.', import.meta.url).pathname, app = `${here}../../ios/Matchhead/`;
const BOX = { x: -44, y: -24, w: 488, h: 400 }, SCALE = 3;

// A steady hand still wobbles a little.
const hand = '<filter id="hand" x="-10%" y="-10%" width="120%" height="120%"><feTurbulence type="fractalNoise" baseFrequency=".02" numOctaves="1" seed="3"/><feDisplacementMap in="SourceGraphic" scale="3" xChannelSelector="R" yChannelSelector="G"/></filter>';
const gray = (slope) => `<feColorMatrix type="saturate" values="0"/><feComponentTransfer>${['R', 'G', 'B'].map((c) => `<feFunc${c} type="linear" slope="${slope}" intercept="${0.5 - slope / 2}"/>`).join('')}<feFuncA type="linear" slope="0" intercept="1"/></feComponentTransfer>`;
// Printed paper: fine grain, and faint streaks where the roller ran. Middle grey changes nothing when it's laid on softly.
const paper = `<svg xmlns="http://www.w3.org/2000/svg" width="603" height="840"><defs>
  <filter id="g" x="0" y="0" width="1" height="1" color-interpolation-filters="sRGB"><feTurbulence type="fractalNoise" baseFrequency=".8" numOctaves="2" seed="4"/>${gray(1.3)}</filter>
  <filter id="s" x="0" y="0" width="1" height="1" color-interpolation-filters="sRGB"><feTurbulence type="fractalNoise" baseFrequency=".11 .0024" numOctaves="3" seed="23"/>${gray(0.9)}</filter>
  <linearGradient id="f" x2="0" y2="1"><stop offset=".6" stop-color="#fff"/><stop offset=".96" stop-color="#000"/></linearGradient><mask id="m"><rect width="603" height="840" fill="url(#f)"/></mask></defs>
  <g mask="url(#m)"><rect width="603" height="840" filter="url(#g)"/><rect width="603" height="840" filter="url(#s)" opacity=".5"/></g></svg>`;

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: BOX.w, height: BOX.h }, deviceScaleFactor: SCALE });
const assets = `${app}Assets.xcassets/Theme`, info = { author: 'xcode', version: 1 }, pictures = [];
rmSync(assets, { recursive: true, force: true });
mkdirSync(assets, { recursive: true });
writeFileSync(`${assets}/Contents.json`, JSON.stringify({ info, properties: { 'provides-namespace': true } }));
const keep = (name, png) => {
  mkdirSync(`${assets}/${name}.imageset`);
  writeFileSync(`${assets}/${name}.imageset/${name}.png`, png);
  writeFileSync(`${assets}/${name}.imageset/Contents.json`, JSON.stringify({ images: [{ filename: `${name}.png`, idiom: 'universal' }], info }));
  pictures.push(name);
};

const themes = [];
for (const { id, name, line, art, ...keys } of scenes) {
  await page.setContent(`<style>body{margin:0}svg{display:block}</style><svg width="${BOX.w}" height="${BOX.h}" viewBox="${BOX.x} ${BOX.y} ${BOX.w} ${BOX.h}">${hand}<g id="art" filter="url(#hand)">${art}</g></svg>`);
  // Neighbouring shapes that move the same way become one part.
  const runs = await page.evaluate(() => {
    const art = document.querySelector('#art'), runs = [];
    const walk = (node, moves, path) => {
      if (node.tagName === 'clipPath') return;
      if (node.matches?.('.m')) {
        const [x, y] = node.style.transformOrigin.split(' ').map(parseFloat), m = art.getCTM().inverse().multiply(node.getCTM());
        node.style.transformOrigin = ''; const p = new DOMPoint(x, y).matrixTransform(m);
        path = `${path}/${[...node.parentNode.children].indexOf(node)}`;
        moves = [...moves, { kind: node.classList[1], x: +p.x.toFixed(1), y: +p.y.toFixed(1), delay: Math.abs(parseFloat(node.style.animationDelay)) }];
      }
      if (node === art || node.matches('.m') || node.querySelector('.m')) return [...node.children].forEach((c) => walk(c, moves, node.matches('.m') || node === art ? path : `${path}`));
      if (runs.at(-1)?.path !== path) runs.push({ path, moves });
      node.dataset.run = runs.length - 1;
    };
    walk(art, [], '');
    return runs;
  });
  const parts = [];
  for (const [i, { moves }] of runs.entries()) {
    await page.evaluate((i) => document.querySelectorAll('[data-run]').forEach((n) => { n.style.display = +n.dataset.run === i ? '' : 'none'; }), i);
    const shot = await page.screenshot({ omitBackground: true });
    const cut = await page.evaluate(async (src) => {
      const image = new Image(); image.src = src; await image.decode();
      const c = Object.assign(document.createElement('canvas'), { width: image.width, height: image.height }), x = c.getContext('2d'); x.drawImage(image, 0, 0);
      const d = x.getImageData(0, 0, c.width, c.height).data; let [l, t, r, b] = [c.width, c.height, 0, 0];
      for (let j = 3, n = 0; j < d.length; j += 4, n++) if (d[j]) { const px = n % c.width, py = (n / c.width) | 0; l = Math.min(l, px); r = Math.max(r, px + 1); t = Math.min(t, py); b = Math.max(b, py + 1); }
      const o = Object.assign(document.createElement('canvas'), { width: r - l, height: b - t }); o.getContext('2d').drawImage(c, -l, -t);
      return { l, t, w: r - l, h: b - t, png: o.toDataURL('image/png').split(',')[1] };
    }, `data:image/png;base64,${shot.toString('base64')}`);
    const sprite = `${id}_${i}`;
    keep(sprite, Buffer.from(cut.png, 'base64'));
    parts.push({ sprite, x: BOX.x + cut.l / SCALE, y: BOX.y + cut.t / SCALE, w: cut.w / SCALE, h: cut.h / SCALE, moves });
  }
  themes.push({ id, name, line, colors: wardrobe({ name, ...keys }), parts });
}
const flat = await browser.newPage({ viewport: { width: 603, height: 840 } });
await flat.setContent(`<style>body{margin:0}svg{display:block}</style>${paper}`);
keep('paper', await flat.screenshot({ omitBackground: true }));
await browser.close();

const FADE = [[0.8, 0], [1, 0.6], [1.12, 0.92], [1.25, 1]]; // [how far down, in widths; how deep]. ThemeScene.swift has the same.
// A number that isn't one is saved as null, and the app then can't read any theme.
const json = JSON.stringify(themes, (key, v) => {
  if (v == null || Number.isNaN(v)) throw new Error(`A theme has no value for "${key}"`);
  return typeof v === 'number' ? +v.toFixed(2) : v;
}, 1);
writeFileSync(`${app}Resources/themes.json`, `${json}\n`);
writeFileSync(`${here}preview.html`, `<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Matchhead themes</title>
<style>body{margin:0;padding:24px;background:#f3f1ee;font:600 15px system-ui;display:grid;grid-template-columns:repeat(auto-fill,minmax(280px,1fr));gap:20px}figure{margin:0}canvas{width:100%;aspect-ratio:402/571;border-radius:28px;display:block}figcaption{padding:10px 4px}</style>
<script type="module">
const themes=${json};const names=${JSON.stringify(pictures)};${readFileSync(`${here}motion.js`, 'utf8').replaceAll('export ', '')}
const images={};await Promise.all(names.map(async(n)=>{const i=new Image();i.src='../../ios/Matchhead/Assets.xcassets/Theme/'+n+'.imageset/'+n+'.png';await i.decode();images[n]=i}));
const still=new URLSearchParams(location.search).get('t');
const views=themes.map(t=>{const f=document.createElement('figure');f.innerHTML='<canvas width="804" height="1142"></canvas><figcaption>'+t.name+'</figcaption>';document.body.append(f);return[f.firstChild.getContext('2d'),t]});
const frame=(ms)=>{for(const[x,t]of views){const W=804,H=1142,g=x.createLinearGradient(0,0,0,H);${JSON.stringify(FADE)}.forEach(([y,k])=>g.addColorStop(y*W/H,'color-mix(in srgb,'+t.colors.top+','+t.colors.base+' '+k*100+'%)'));x.fillStyle=g;x.fillRect(0,0,W,H);drawParts(x,t,images,W*.935/400,W*.0325,W*.2,still?+still:ms/1000);x.globalCompositeOperation='soft-light';x.drawImage(images.paper,0,0,W,H);x.globalCompositeOperation='source-over'}if(!still&&!matchMedia('(prefers-reduced-motion: reduce)').matches)requestAnimationFrame(frame)};frame(3000);document.body.dataset.ready=1;
</script>`);
console.log(`${themes.length} themes, ${pictures.length} pictures`);
