// node design/site/build.mjs — writes the public website into docs/, from the same art and colours as the app.
// The moving art is in docs/art: node design/themes/build.mjs makes it, and design/site/art.py shrinks it for the web.
import { createHash } from 'node:crypto';
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';

const root = new URL('../../', import.meta.url).pathname, app = `${root}ios/Matchhead/`;
const read = (name) => readFileSync(`${root}design/${name}`, 'utf8');
const values = {
  themes: JSON.stringify(JSON.parse(readFileSync(`${app}Resources/themes.json`, 'utf8'))),
  style: read('site/style.css'), app: read('site/app.js'), motion: read('themes/motion.js').replaceAll('export ', ''), repo: 'https://github.com/0xpranayyy/burnerapp',
  tick: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4.5 12.5l5 5 10-11"/></svg>',
  go: '<svg class="icon" aria-hidden="true"><use href="#i-go"/></svg>',
  plus: '<svg class="icon" aria-hidden="true"><use href="#i-plus"/></svg>',
};
for (const [from, to] of [['page.html', 'index.html'], ['privacy.html', 'privacy.html'], ['security.html', 'security.html'], ['404.html', '404.html']]) {
  writeFileSync(`${root}docs/${to}`, read(`site/${from}`).replace(/\{\{(\w+)\}\}/g, (_, key) => values[key]));
}
copyFileSync(`${app}Assets.xcassets/AppIcon.appiconset/icon.png`, `${root}docs/icon.png`);
writeFileSync(`${root}docs/.nojekyll`, '');

// For search engines, and for anyone with a security problem to report.
const site = 'https://matchhead.vercel.app';
writeFileSync(`${root}docs/robots.txt`, `User-agent: *\nAllow: /\nSitemap: ${site}/sitemap.xml\n`);
writeFileSync(`${root}docs/sitemap.xml`, `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">${['', 'security', 'privacy'].map((p) => `<url><loc>${site}/${p}</loc></url>`).join('')}</urlset>\n`);
mkdirSync(`${root}docs/.well-known`, { recursive: true });
writeFileSync(`${root}docs/.well-known/security.txt`, `Contact: ${values.repo}/blob/HEAD/SECURITY.md\nExpires: 2027-12-01T00:00:00.000Z\nPreferred-Languages: en\nCanonical: ${site}/.well-known/security.txt\n`);

// Only the scripts written above may run, so their fingerprints go into the site's headers.
const scripts = [...readFileSync(`${root}docs/index.html`, 'utf8').matchAll(/<script(?: type="module")?>([\s\S]*?)<\/script>/g)];
const hashes = scripts.map(([, code]) => `'sha256-${createHash('sha256').update(code).digest('base64')}'`).join(' ');
const config = JSON.parse(readFileSync(`${root}vercel.json`, 'utf8')), rules = {
  'Content-Security-Policy': `default-src 'none'; script-src ${hashes}; style-src 'unsafe-inline'; img-src 'self' data:; font-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'; upgrade-insecure-requests`,
  'Strict-Transport-Security': 'max-age=63072000; includeSubDomains',
  'Permissions-Policy': 'camera=(), microphone=(), geolocation=(), payment=(), usb=()',
  'Cross-Origin-Opener-Policy': 'same-origin',
};
const all = config.headers[0].headers.filter(({ key }) => !(key in rules));
config.headers[0].headers = [...all, ...Object.entries(rules).map(([key, value]) => ({ key, value }))];
writeFileSync(`${root}vercel.json`, `${JSON.stringify(config, null, 2)}\n`);
