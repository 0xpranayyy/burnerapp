// node design/themes/build.mjs — writes the theme art into the app, and a browser preview beside this file.
import { mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { check, sky, wardrobe } from './colors.mjs';
import { themes as scenes } from './scenes.mjs';
import { sprites } from './sprites.mjs';

const themes = scenes.map((theme) => {
  const colors = wardrobe(theme);
  check(theme, colors);
  return { ...theme, sky: sky(theme.sky), colors };
});

const here = new URL('.', import.meta.url).pathname;
const assets = `${here}../../ios/Matchhead/Assets.xcassets/Theme`;
rmSync(assets, { recursive: true, force: true });
mkdirSync(assets, { recursive: true });
const info = { author: 'xcode', version: 1 };
writeFileSync(`${assets}/Contents.json`, JSON.stringify({ info, properties: { 'provides-namespace': true } }));
const used = new Set(themes.flatMap((t) => [...t.layers.flatMap((l) => [l.sprite, l.tail?.sprite]), ...t.particles.flatMap((p) => p.sprites)]).filter(Boolean));
for (const [name, sheet] of Object.entries(sprites)) {
  if (!used.has(name)) { console.warn('unused sprite', name); continue; }
  mkdirSync(`${assets}/${name}.imageset`);
  writeFileSync(`${assets}/${name}.imageset/${name}.svg`, sheet.toString());
  writeFileSync(`${assets}/${name}.imageset/Contents.json`, JSON.stringify({ images: [{ filename: `${name}.svg`, idiom: 'universal' }], info }));
}
for (const name of used) if (!sprites[name]) throw new Error(`missing sprite ${name}`);
const json = JSON.stringify(themes, null, 1);
writeFileSync(`${here}../../ios/Matchhead/Resources/themes.json`, json);
const art = JSON.stringify(Object.fromEntries([...used].map((n) => [n, `data:image/svg+xml;base64,${Buffer.from(sprites[n].toString()).toString('base64')}`])));
const scene = readFileSync(`${here}scene.js`, 'utf8').replace('export function', 'function');
writeFileSync(`${here}preview.html`, `<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Matchhead themes</title>
<style>body{margin:0;padding:24px;background:#f4f2f3;font:600 15px system-ui;display:grid;grid-template-columns:repeat(auto-fill,minmax(280px,1fr));gap:20px}figure{margin:0}canvas{width:100%;border-radius:28px;display:block}figcaption{padding:10px 4px;color:#333}</style>
<script type="module">
const themes=${json};const art=${art};${scene}
const images={};await Promise.all(Object.entries(art).map(([n,u])=>new Promise(r=>{const i=new Image();i.onload=()=>{images[n]=i;r()};i.src=u})));
const still=new URLSearchParams(location.search).get('t'),only=new URLSearchParams(location.search).get('only');
const views=themes.filter(t=>!only||only.split(',').includes(t.id)).map(t=>{const f=document.createElement('figure');f.innerHTML='<canvas></canvas><figcaption>'+t.name+'</figcaption>';document.body.append(f);const c=f.firstChild,w=c.clientWidth,h=w*1.1;c.style.height=h+'px';c.width=w*2;c.height=h*2;const x=c.getContext('2d');x.scale(2,2);return[x,t,w,h]});
const frame=(ms)=>{for(const[x,t,w,h]of views)drawScene(x,t,images,w,h,still?+still:ms/1000);if(!still&&!matchMedia('(prefers-reduced-motion: reduce)').matches)requestAnimationFrame(frame)};frame(3000);document.body.dataset.ready=1;
</script>`);
console.log(`${used.size} sprites, ${themes.length} themes`);
