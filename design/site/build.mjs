// node design/site/build.mjs — writes the public website into docs/, from the same art and colours as the app.
import { copyFileSync, readFileSync, writeFileSync } from 'node:fs';
import { sprites } from '../themes/sprites.mjs';

const root = new URL('../../', import.meta.url).pathname, app = `${root}ios/Matchhead/`;
const themes = JSON.parse(readFileSync(`${app}Resources/themes.json`, 'utf8'));
const uri = (svg) => `data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}`;
const read = (name) => readFileSync(`${root}design/site/${name}`, 'utf8');
const used = new Set(themes.flatMap((t) => [...t.layers.flatMap((l) => [l.sprite, l.tail?.sprite]), ...t.particles.flatMap((p) => p.sprites)]).filter(Boolean));
const values = {
  themes: JSON.stringify(themes),
  art: JSON.stringify(Object.fromEntries([...used].map((name) => [name, uri(sprites[name].toString())]))),
  scene: readFileSync(`${root}design/themes/scene.js`, 'utf8').replace('export function', 'function'),
  style: read('style.css'), app: read('app.js'), repo: 'https://github.com/0xpranayyy/burnerapp',
  tick: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4.5 12.5l5 5 10-11"/></svg>',
  plus: '<svg class="icon" aria-hidden="true"><use href="#i-plus"/></svg>',
  coffee: readFileSync(`${root}README.md`, 'utf8').match(/https:\/\/img\.buymeacoffee\.com[^"]+/)[0],
};
for (const [from, to] of [['page.html', 'index.html'], ['privacy.html', 'privacy.html']]) {
  writeFileSync(`${root}docs/${to}`, read(from).replace(/\{\{(\w+)\}\}/g, (_, key) => values[key]));
}
copyFileSync(`${app}Assets.xcassets/AppIcon.appiconset/icon.png`, `${root}docs/icon.png`);
writeFileSync(`${root}docs/.nojekyll`, '');
