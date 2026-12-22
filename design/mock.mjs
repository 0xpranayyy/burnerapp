// Layout study for the app's main screens. Writes design/preview.png. Not used by the app.
import { createRequire } from 'node:module';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { icon, layers, svg } from './artwork.mjs';
const { chromium } = createRequire('/')('playwright');

const font = readFileSync(new URL('../ios/Ember/Resources/AlloVariable.ttf', import.meta.url)).toString('base64');
export const palettes = {
  mandarin: ['#EE7A52', '#AB4019', '#FFDCCF'], galaxy: ['#DE93DA', '#86488A', '#F8D3F5'], jade: ['#57B26B', '#2F7341', '#B5FFC6'],
  acid: ['#C3DB5C', '#5E6A1C', '#DDF56A'], sapphire: ['#6EC3F2', '#2A5FA8', '#CFEAFF'], cherry: ['#FF87B7', '#A62B5E', '#FFD6E6'],
};
const lum = (h) => [1, 3, 5].map((i) => parseInt(h.substr(i, 2), 16) / 255).map((c) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4)).reduce((s, c, i) => s + c * [0.2126, 0.7152, 0.0722][i], 0);
const ratio = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((m, n) => n - m); return ((x + 0.05) / (y + 0.05)).toFixed(1); };
for (const [n, [top, base, accent]] of Object.entries(palettes)) {
  console.log(n.padEnd(9), 'white/base', ratio('#FFFFFF', base), 'accent/base', ratio(accent, base), 'ink/top', ratio('#141414', top));
}

const art = (names, size, extra = '', tint = '#FFD85C') => `<div class="art" style="width:${size}px;height:${size}px;${extra}">${names.map((n) => svg(layers[n]).replace('fill="#000"', `fill="${tint}"`)).join('')}</div>`;
const world = (p, body, fade = '40% , 66%') => { const [t, b, a] = palettes[p]; const [x, y] = fade.split(','); return `<section style="background:linear-gradient(${t} ${x},${b} ${y});--accent:${a};--base:${b};color:#fff">${body}</section>`; };
const screens = [
  world('cherry', `${art(['match', 'matchbook', 'flame'], 350, 'margin:88px auto 0')}
    <div class="foot"><h1>Approve with<br>a tap</h1><p>Your keys stay on your Burner. Ember shows you what you're signing, then asks for the card.</p><div class="dots"><i class="on"></i><i></i><i></i></div><button>Continue</button></div>`),
  `<section style="background:#fff;color:#141414"><div class="bar"><h2>Ember</h2><span class="glass sm">⌗</span></div>
    <div class="cardhero" style="background:linear-gradient(#DE93DA,#C274BF)">${art(['waves', 'card_body', 'card_ink'], 190, 'margin:4px auto -6px', '#B77BD6')}<b>Weekend card</b><span class="mono">0xf39F…2266</span></div>
    <div class="pair"><button class="dark">Scan request</button><button class="soft">Paste</button></div>
    <h3>Activity</h3>${[['Spend up to 25 USDC', 'Sample shop', '2m'], ['Signed in', 'Guild hall', '1h'], ['Send 120 USD2', '0x7099…79C8', 'Tue']].map((r, i) => `<div class="row"><span class="chip" style="background:${['#EE7A52', '#C3DB5C', '#6EC3F2'][i]}">${art([['coins', 'tap'], ['letter', 'pen'], ['wings', 'envelope']][i], 36)}</span><div><b>${r[0]}</b><small>${r[1]}</small></div><em>${r[2]}</em></div>`).join('')}
    <div class="tabs glass"><span class="on">Home</span><span>Activity</span><span>Card</span></div></section>`,
  world('mandarin', `${art(['coins', 'tap', 'drip'], 290, 'margin:74px auto 0')}
    <div class="foot"><small class="claim">Says it's from “Sample shop”</small><h1 class="big">Spend up to<br>25 USDC</h1>
    <dl><dt>Spender</dt><dd class="mono">0x7099…79C8</dd><dt>Network</dt><dd>Base</dd></dl>
    <div class="track"><i style="width:82%"></i></div><div class="times"><span>Expires</span><span>in 49:12</span></div>
    <div class="deck"><span class="round">✕</span><button>Approve</button><span class="round">≡</span></div></div>`, '34%,58%'),
  world('mandarin', `<div style="padding:92px 28px 0;text-align:center"><h1 class="big">Enter your PIN</h1><p style="margin:8px 0 0">Your Burner needs it to sign.</p><div class="pin">${'<i class="on"></i>'.repeat(4)}${'<i></i>'.repeat(2)}</div></div>
    <div class="keys">${[1, 2, 3, 4, 5, 6, 7, 8, 9, '', 0, '⌫'].map((k) => `<span class="${k === '' ? 'none' : ''}">${k}</span>`).join('')}</div>`, '-60%,14%'),
  world('jade', `${art(['card_body', 'card_ink'], 300, 'margin:120px auto 0', '#FFD85C')}
    <div class="foot" style="text-align:center"><h1>Approved</h1><p>Sample shop has your signature, and it checks out against your wallet.</p><button>Done</button><button class="ghost">Share signature</button></div>`),
];
const html = `<style>@font-face{font-family:Allo;src:url(data:font/ttf;base64,${font});font-weight:100 900}
*{box-sizing:border-box;margin:0}body{font-family:Allo;background:#E9E9E9;display:flex;gap:28px;padding:32px;width:max-content}
section{position:relative;width:393px;height:852px;border-radius:52px;overflow:hidden}
.art{position:relative}.art svg{position:absolute;inset:0;width:100%;height:100%}
.foot{position:absolute;left:0;right:0;bottom:40px;padding:0 28px}h1{font-size:46px;line-height:1;letter-spacing:-.02em;font-weight:700}.big{font-size:38px}h2{font-size:32px;font-weight:700}h3{font-size:20px;margin:26px 24px 4px}
p{font-size:17px;line-height:1.4;margin:14px 0 22px;opacity:.92}button{display:block;width:100%;height:60px;border:0;border-radius:30px;background:var(--accent);color:var(--base);font:650 18px Allo}button.ghost{background:none;color:#fff;margin-top:4px}
.dots{display:flex;gap:6px;margin-bottom:22px}.dots i,.pin i{width:8px;height:8px;border-radius:8px;background:#ffffff66}.dots .on{width:26px;background:#fff}
.claim{font-size:15px;opacity:.9;display:block;margin-bottom:6px}dl{display:grid;grid-template-columns:1fr auto;gap:10px;margin:20px 0;font-size:16px}dd{margin:0;font-weight:600}.mono{font-feature-settings:"ss02","tnum"}
.track{height:7px;border-radius:7px;background:#ffffff3d}.track i{display:block;height:100%;border-radius:7px;background:#fff}.times{display:flex;justify-content:space-between;font-size:14px;margin:8px 0 26px;font-feature-settings:"tnum"}
.deck{display:flex;gap:10px;align-items:center}.deck button{height:76px;border-radius:38px;font-size:20px}.round{flex:none;width:76px;height:76px;border-radius:50%;background:#ffffff2b;display:grid;place-items:center;font-size:24px}
.pin{display:flex;gap:16px;justify-content:center;margin:44px 0}.pin i{width:16px;height:16px}.pin .on{background:var(--accent)}.keys{position:absolute;bottom:56px;left:28px;right:28px;display:grid;grid-template-columns:repeat(3,1fr);gap:12px}.keys span{height:84px;border-radius:42px;background:#ffffff24;display:grid;place-items:center;font-size:32px;font-weight:500}.keys .none{visibility:hidden}
.bar{display:flex;justify-content:space-between;align-items:center;padding:64px 24px 14px}.glass{background:#ffffffcc;border:1px solid #0001;box-shadow:0 6px 24px #0002;backdrop-filter:blur(12px)}.sm{width:44px;height:44px;border-radius:50%;display:grid;place-items:center}
.cardhero{margin:0 16px;border-radius:32px;padding:10px 20px 20px;display:grid;justify-items:center;gap:2px}.cardhero b{font-size:22px}.pair{display:grid;grid-template-columns:2fr 1fr;gap:10px;padding:12px 16px 0}.pair button{height:54px}.dark{background:#141414;color:#fff}.soft{background:#F0F0F0;color:#141414}
.row{display:grid;grid-template-columns:48px 1fr auto;gap:12px;align-items:center;margin:0 24px;padding:12px 0;border-bottom:2px dotted #ddd}.row b{display:block;font-size:17px;font-weight:600}.row small,.row em{font-size:14px;color:#6b6b6b;font-style:normal}.chip{width:48px;height:48px;border-radius:16px;display:grid;place-items:center}
.tabs{position:absolute;bottom:26px;left:50%;translate:-50%;display:flex;padding:5px;border-radius:40px;font-size:15px;font-weight:600}.tabs span{padding:14px 22px;border-radius:40px}.tabs .on{background:#0000000f}</style>${screens.join('')}`;
const browser = await chromium.launch();
const page = await browser.newPage({ deviceScaleFactor: 1, viewport: { width: 2145, height: 916 } });
await page.setContent(html);
await page.evaluate(() => document.fonts.ready);
await page.locator('body').screenshot({ path: new URL('preview.png', import.meta.url).pathname });
await page.setViewportSize({ width: 1024, height: 1024 });
await page.setContent(`<body style="margin:0">${icon}`);
const dir = new URL('../ios/Ember/Assets.xcassets/AppIcon.appiconset/', import.meta.url).pathname;
mkdirSync(dir, { recursive: true });
await page.screenshot({ path: `${dir}icon.png` });
writeFileSync(`${dir}Contents.json`, JSON.stringify({ images: [{ filename: 'icon.png', idiom: 'universal', platform: 'ios', size: '1024x1024' }], info: { author: 'xcode', version: 1 } }, null, 2) + '\n');
await browser.close();
