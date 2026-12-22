// node design/site/build.mjs — writes the public website into docs/, from the same art and colours as the app.
import { copyFileSync, readFileSync, writeFileSync } from 'node:fs';
import { sprites } from '../themes/sprites.mjs';

const root = new URL('../../', import.meta.url).pathname, app = `${root}ios/Matchhead/`;
const themes = JSON.parse(readFileSync(`${app}Resources/themes.json`, 'utf8'));
const uri = (svg) => `data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}`;
const used = new Set(themes.flatMap((t) => [...t.layers.flatMap((l) => [l.sprite, l.tail?.sprite]), ...t.particles.flatMap((p) => p.sprites)]).filter(Boolean));
const magnifier = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 60 60"><path d="M39 39L54 54" stroke="#8a4b63" stroke-width="8" stroke-linecap="round"/><circle cx="25" cy="25" r="19" fill="#fff" fill-opacity=".7" stroke="#f0a24b" stroke-width="6"/><path d="M15 23A11 11 0 0 1 24 14" stroke="#fff" stroke-width="4" stroke-linecap="round" fill="none"/></svg>`;
const values = {
  themes: JSON.stringify(themes),
  art: JSON.stringify(Object.fromEntries([...used].map((name) => [name, uri(sprites[name].toString())]))),
  scene: readFileSync(`${root}design/themes/scene.js`, 'utf8').replace('export function', 'function'),
  magnifier: uri(magnifier),
  coffee: readFileSync(`${root}README.md`, 'utf8').match(/https:\/\/img\.buymeacoffee\.com[^"]+/)[0],
};
writeFileSync(`${root}docs/index.html`, readFileSync(`${root}design/site/page.html`, 'utf8')
  .replace(/\{\{(\w+)\}\}/g, (_, key) => values[key] ?? uri(sprites[key].toString())));
copyFileSync(`${app}Assets.xcassets/AppIcon.appiconset/icon.png`, `${root}docs/icon.png`);
writeFileSync(`${root}docs/.nojekyll`, '');
