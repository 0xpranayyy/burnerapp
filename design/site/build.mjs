// node design/site/build.mjs — writes the public website into docs/, from the same art and colours as the app.
import { copyFileSync, readFileSync, writeFileSync } from 'node:fs';
import { sprites } from '../old-themes/sprites.mjs';

const root = new URL('../../', import.meta.url).pathname, app = `${root}ios/Matchhead/`;
const themes = JSON.parse(readFileSync(`${root}design/old-themes/themes.json`, 'utf8'));
const uri = (svg) => `data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}`;
const read = (name) => readFileSync(`${root}design/site/${name}`, 'utf8');
// The page carries its own garden. The themes' art is bigger, so it waits in docs/scenes.js until someone scrolls near it.
const garden = ['tulip_lilac', 'tulip_pink', 'poppy_small', 'lavender', 'daisy_pair', 'butterfly_gold', 'fox'];
const used = [...new Set(themes.flatMap((t) => [...t.layers.flatMap((l) => [l.sprite, l.tail?.sprite]), ...t.particles.flatMap((p) => p.sprites)]))].filter(Boolean);
const pack = (names) => JSON.stringify(Object.fromEntries(names.map((name) => [name, uri(sprites[name].toString())])));
const values = {
  themes: JSON.stringify(themes.map(({ id, name, sky }) => ({ id, name, sky }))),
  art: pack(garden),
  style: read('style.css'), app: read('app.js'), repo: 'https://github.com/0xpranayyy/burnerapp',
  tick: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4.5 12.5l5 5 10-11"/></svg>',
  plus: '<svg class="icon" aria-hidden="true"><use href="#i-plus"/></svg>',
};
for (const [from, to] of [['page.html', 'index.html'], ['privacy.html', 'privacy.html']]) {
  writeFileSync(`${root}docs/${to}`, read(from).replace(/\{\{(\w+)\}\}/g, (_, key) => values[key]));
}
writeFileSync(`${root}docs/scenes.js`, `// Written by design/site/build.mjs\nexport const themes = ${JSON.stringify(themes)};\nexport const art = ${pack(used)};\n${readFileSync(`${root}design/old-themes/scene.js`, 'utf8')}`);
copyFileSync(`${app}Assets.xcassets/AppIcon.appiconset/icon.png`, `${root}docs/icon.png`);
writeFileSync(`${root}docs/.nojekyll`, '');
