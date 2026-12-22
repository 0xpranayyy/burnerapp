// node design/site/build.mjs — writes the public website into docs/, from the same art and colours as the app.
// The moving art is in docs/art: node design/themes/build.mjs makes it, and design/site/art.py shrinks it for the web.
import { copyFileSync, readFileSync, writeFileSync } from 'node:fs';

const root = new URL('../../', import.meta.url).pathname, app = `${root}ios/Matchhead/`;
const read = (name) => readFileSync(`${root}design/${name}`, 'utf8');
const values = {
  themes: JSON.stringify(JSON.parse(readFileSync(`${app}Resources/themes.json`, 'utf8'))),
  style: read('site/style.css'), app: read('site/app.js'), motion: read('themes/motion.js').replaceAll('export ', ''), repo: 'https://github.com/0xpranayyy/burnerapp',
  tick: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4.5 12.5l5 5 10-11"/></svg>',
  plus: '<svg class="icon" aria-hidden="true"><use href="#i-plus"/></svg>',
};
for (const [from, to] of [['page.html', 'index.html'], ['privacy.html', 'privacy.html']]) {
  writeFileSync(`${root}docs/${to}`, read(`site/${from}`).replace(/\{\{(\w+)\}\}/g, (_, key) => values[key]));
}
copyFileSync(`${app}Assets.xcassets/AppIcon.appiconset/icon.png`, `${root}docs/icon.png`);
writeFileSync(`${root}docs/.nojekyll`, '');
