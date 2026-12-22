// node design/site/build.mjs — writes the public website into docs/, from the same art and colours as the app.
import { copyFileSync, readFileSync, writeFileSync } from 'node:fs';
import { sprites } from '../themes/sprites.mjs';

const root = new URL('../../', import.meta.url).pathname, app = `${root}ios/Matchhead/`;
const themes = JSON.parse(readFileSync(`${app}Resources/themes.json`, 'utf8'));
const uri = (svg) => `data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}`;
const read = (name) => readFileSync(`${root}design/site/${name}`, 'utf8');
// The garden's flowers and animals. Card photos and app screens are files in docs/img.
const garden = ['foxglove', 'tulip_lilac', 'tulip_butter', 'tulip_pink', 'tulip_coral', 'poppy_tall', 'poppy_small', 'lavender', 'daisy_pair', 'cornflower', 'grass_tuft', 'bunny', 'bunny_ear', 'butterfly_blue', 'butterfly_gold', 'fox'];
const values = {
  themes: JSON.stringify(themes.map(({ id, name, colors, isDark }) => ({ id, name, colors, isDark }))),
  art: JSON.stringify(Object.fromEntries(garden.map((name) => [name, uri(sprites[name].toString())]))),
  style: read('style.css'), app: read('app.js'), repo: 'https://github.com/0xpranayyy/burnerapp',
  tick: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4.5 12.5l5 5 10-11"/></svg>',
  plus: '<svg class="icon" aria-hidden="true"><use href="#i-plus"/></svg>',
};
for (const [from, to] of [['page.html', 'index.html'], ['privacy.html', 'privacy.html']]) {
  writeFileSync(`${root}docs/${to}`, read(from).replace(/\{\{(\w+)\}\}/g, (_, key) => values[key]));
}
copyFileSync(`${app}Assets.xcassets/AppIcon.appiconset/icon.png`, `${root}docs/icon.png`);
writeFileSync(`${root}docs/.nojekyll`, '');
