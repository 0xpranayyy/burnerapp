// Layout study built from the app's own measurements (Metrics in Theme.swift). Writes design/preview.png. Not used by the app.
import { createRequire } from 'node:module';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { icon, layers, svg } from './artwork.mjs';
const { chromium } = createRequire('/')('playwright');

const font = readFileSync(new URL('../ios/Matchhead/Resources/AlloVariable.ttf', import.meta.url)).toString('base64');
export const palettes = {
  mandarin: ['#EE7A52', '#AB4019', '#FFDCCF'], galaxy: ['#DE93DA', '#86488A', '#F8D3F5'], jade: ['#57B26B', '#2F7341', '#B5FFC6'],
  acid: ['#C3DB5C', '#5E6A1C', '#DDF56A'], sapphire: ['#6EC3F2', '#2A5FA8', '#CFEAFF'], cherry: ['#FF87B7', '#A62B5E', '#FFD6E6'],
};
const lum = (h) => [1, 3, 5].map((i) => parseInt(h.substr(i, 2), 16) / 255).map((c) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4)).reduce((s, c, i) => s + c * [0.2126, 0.7152, 0.0722][i], 0);
const ratio = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((m, n) => n - m); return ((x + 0.05) / (y + 0.05)).toFixed(1); };
for (const [n, [top, base, accent]] of Object.entries(palettes)) {
  console.log(n.padEnd(9), 'white/base', ratio('#FFFFFF', base), 'accent/base', ratio(accent, base), 'ink/top', ratio('#141414', top));
}

const art = (names, h, tint = '#FFD85C') => `<div class="art" style="height:${h}px">${names.map((n) => svg(layers[n]).replace('fill="#000"', `fill="${tint}"`)).join('')}</div>`;
const card = ['card_body', 'card_ink'];
const kinds = { allowance: ['mandarin', ['coins', 'tap', 'drip']], transfer: ['sapphire', ['wings', 'envelope']], message: ['acid', ['letter', 'pen']] };
const ADDRESS = '70997970C51812dc3A010C7d01b50e0d17dc79C8'.match(/.{4}/g);
const address = `<div class="addr"><i>0x</i>${ADDRESS.slice(0, 5).map((g) => `<b>${g}</b>`).join('')}<i></i>${ADDRESS.slice(5).map((g) => `<b>${g}</b>`).join('')}</div>`;
const table = (rows) => `<div class="table">${rows.map(([k, v]) => (v === address ? `<div class="stack"><span>${k}</span>${v}</div>` : `<div><span>${k}</span><b>${v}</b></div>`)).join('')}</div>`;
const row = ([kind, title, sub, time]) => `<div class="row"><div class="badge" style="background:${palettes[kinds[kind][0]][0]}">${art(kinds[kind][1], 38)}</div><div class="words"><div><b>${title}</b><small>${sub}</small></div><em>${time}</em></div></div>`;
const rows = (list) => `<div class="rows">${list.map(row).join('')}</div>`;
const tabs = (on) => `<div class="tabs">${['Home', 'Activity', 'Card'].map((t) => `<span class="${t === on ? 'on' : ''}">${t}</span>`).join('')}</div>`;
const plain = (title, body, on) => `<section class="page"><h2>${title}</h2>${body}${tabs(on)}</section>`;
// Mirrors Stage in Theme.swift: the colour scrolls with the content.
const stage = (p, artHeight, layersOn, body, { scroll = 0, extra = '', small = false, tint } = {}) => {
  const [t, b, a] = palettes[p];
  return `<section class="${small ? 'small' : ''}" style="background:${b};--accent:${a};--base:${b};color:#fff"><div class="scroll" style="top:${-scroll}px"><div class="back" style="background:linear-gradient(${t} ${59 + artHeight * 0.45}px,${b} ${59 + artHeight}px);height:${60 + artHeight}px"></div>${art(layersOn, artHeight, tint)}${body}</div>${extra}</section>`;
};
const deck = '<div class="deck"><span class="round">✕</span><button>Approve</button><span class="round">≡</span></div>';
const pin = (small) => `<section class="${small ? 'small' : ''}" style="background:${palettes.mandarin[1]};--accent:${palettes.mandarin[2]};--base:${palettes.mandarin[1]};color:#fff"><div class="pinstep"><div class="top"><span class="round" style="width:48px;height:48px;font-size:18px">‹</span><b>Use keyboard</b></div><div class="prompt"><h2>Enter your PIN</h2><p>To spend up to 25 USDC</p></div><div class="dots">${'<i class="on"></i>'.repeat(4)}<i></i><i></i></div><div class="keys">${[1, 2, 3, 4, 5, 6, 7, 8, 9, '', 0, '⌫'].map((k) => `<span class="${k === '' ? 'none' : ''}">${k}</span>`).join('')}</div><button>Continue</button></div></section>`;
const warn = (t, d) => `<div class="callout"><i>▲</i><div><b>${t}</b><p>${d}</p></div></div>`;

const screens = [
  plain('Matchhead', `<div class="hero" style="background:${palettes.galaxy[0]}">${art(card, 196, palettes.galaxy[2])}<b>Weekend card</b><span>0xf39F…2266</span></div>
    <div class="actions"><button>Scan request</button><span class="paste">⧉</span></div><h3>Recent</h3>${rows([['allowance', 'Spend up to 25 USDC', 'shop.example.com', '2 min ago'], ['message', 'Sign a message', 'Practice request', '1 hr ago']])}`, 'Home'),
  plain('Activity', `<h4>Today</h4>${rows([['allowance', 'Spend up to 25 USDC', 'shop.example.com', '9:41'], ['message', 'Sign a message', 'Practice request', '8:05']])}<h4>Yesterday</h4>${rows([['transfer', 'Send 120 USD2', 'pay.example.com, not sent yet', '18:20'], ['allowance', 'Spend up to 1,250.50 USDC', 'Pasted request', '11:07'], ['message', 'Sign a message', 'guild.example.com', '10:52']])}`, 'Activity'),
  stage('galaxy', 280, card, `<div><small>Connected</small><h1>Weekend card</h1></div>${table([['Address', address], ['Key slot', '8'], ['Theme', 'Galaxy']])}<div><button>Share address</button><button class="quiet">Connect a different Burner</button></div>`, { extra: tabs('Card'), tint: palettes.galaxy[2] }),
  stage('mandarin', 260, kinds.allowance[1], `<div><small>shop.example.com. Calls itself “Sample shop”</small><h1>Spend up to 25&nbsp;USDC</h1></div>${table([['Spender', address], ['Network', 'Base (8453)']])}<div><div class="track"><i style="width:82%"></i></div><div class="times"><span>Expires in</span><span>49:12</span></div></div>`, { extra: deck }),
  stage('mandarin', 260, kinds.allowance[1], `<div><small>shop.example.com. Calls itself “Sample shop”</small><h1>Spend unlimited&nbsp;USDC</h1></div>${warn('Unlimited spending', 'The spender could take every one of these tokens you hold, now and in the future.')}${table([['Spender', address], ['Network', 'Base (8453)']])}<div class="toggle"><b>I understand the risk</b><i></i></div>`, { scroll: 210, extra: deck.replace('<button>', '<button style="opacity:.45">') }),
  pin(false), pin(true),
];
const html = `<style>@font-face{font-family:Allo;src:url(data:font/ttf;base64,${font});font-weight:100 900}
*{box-sizing:border-box;margin:0}i,em{font-style:normal}body{font:400 17px/1.21 Allo;background:#E9E9E9;display:flex;gap:24px;padding:32px;width:max-content;align-items:flex-start}
section{position:relative;width:393px;height:852px;border-radius:48px;overflow:hidden}section.small{width:375px;height:667px;border-radius:12px}
.art{position:relative}.art svg{position:absolute;inset:0;margin:auto;height:100%;width:auto;aspect-ratio:1}
.page{background:#fff;color:#141414;padding:59px 16px 0}h2{font-size:34px;letter-spacing:-.6px;font-weight:700}.page h2{padding:40px 0 12px}h1{font-size:40px;line-height:1.06;letter-spacing:-.6px;font-weight:700;margin-top:4px}
.hero{border-radius:32px;padding:24px;text-align:center}.hero b{display:block;font-size:24px;letter-spacing:-.3px}.hero span{font-size:15px;font-weight:500}
button{display:block;width:100%;height:56px;border:0;border-radius:28px;background:var(--accent);color:var(--base);font:600 20px Allo}button.quiet{background:none;color:#fff;font-size:17px;height:44px;margin-top:8px}
.actions{display:flex;gap:12px;margin:12px 0 24px}.actions button{height:50px;background:#141414;color:#fff}.paste{flex:none;width:50px;height:50px;border-radius:25px;background:#8e8e93;color:#fff;display:grid;place-items:center}
h3{font-size:20px}h4{font-size:15px;font-weight:600;color:#7a7a7a;padding:14px 0 2px}
.row{display:flex;gap:12px;align-items:center}.badge{width:48px;height:48px;border-radius:14px;padding:5px;flex:none}.words{flex:1;min-height:72px;display:flex;gap:12px;align-items:center;position:relative}.words>div{flex:1}.words b{display:block;font-weight:600}.words small{font-size:15px;color:#7a7a7a;display:block;margin-top:2px}.words em{font-size:15px;color:#7a7a7a;align-self:flex-start;margin-top:18px;font-feature-settings:"tnum"}.row:not(:last-child) .words::after{content:"";position:absolute;left:0;right:0;bottom:0;border-bottom:1.5px dotted #c4c4c4}
.scroll{position:absolute;inset:0;padding:59px 24px 0;display:flex;flex-direction:column;gap:24px;height:max-content}.scroll>*{position:relative}.scroll>.back{position:absolute;inset:0 0 auto}.scroll small{font-size:15px;font-weight:500}
.table>div{display:flex;justify-content:space-between;align-items:baseline;padding:12px 0;font-size:16px}.table>div+div{border-top:1px solid #ffffff38}.table span{opacity:.9}.table b{font-weight:600}.table>.stack{display:block}.addr{display:grid;grid-template-columns:20px repeat(5,48px);gap:2px 6px;margin-top:6px;font-feature-settings:"ss02","tnum"}.addr i{opacity:.75;font-weight:600}
.track{height:6px;border-radius:6px;background:#ffffff3d}.track i{display:block;height:100%;border-radius:6px;background:#fff}.times{display:flex;justify-content:space-between;font-size:13px;font-weight:500;margin-top:8px;font-feature-settings:"tnum"}
.callout{display:flex;gap:12px;background:#FFD85C;color:#141414;padding:16px;border-radius:20px}.callout p{font-size:15px;line-height:1.4;margin-top:4px}.toggle{height:56px;padding:0 16px;border-radius:20px;background:#ffffff24;display:flex;justify-content:space-between;align-items:center}.toggle b{font-weight:600}.toggle i{width:51px;height:31px;border-radius:16px;background:#ffffff4d;border:14px solid transparent;box-shadow:inset 14px 0 0 #fff}
.deck{position:absolute;left:0;right:0;bottom:34px;padding:8px 24px;display:flex;gap:12px}.deck::before{content:"";position:absolute;inset:-28px 0 -34px;background:linear-gradient(transparent,var(--base) 45%)}.deck>*{position:relative}.deck button{height:64px;border-radius:32px}.round{flex:none;width:64px;height:64px;border-radius:50%;background:#ffffff2b;display:grid;place-items:center;font-size:19px}
.tabs{position:absolute;bottom:25px;left:50%;translate:-50%;display:flex;padding:4px;border-radius:40px;font-size:13px;font-weight:600;background:#fffffff0;color:#141414;box-shadow:0 6px 24px #0003}.tabs span{width:92px;text-align:center;padding:18px 0;border-radius:40px}.tabs .on{background:#00000012}
.pinstep{position:absolute;inset:59px 0 34px;padding:8px 24px;display:flex;flex-direction:column;gap:16px}.small .pinstep{inset:20px 0 0}.top{display:flex;justify-content:space-between;align-items:center;font-size:15px}.top b{font-weight:600}.prompt{text-align:center;min-height:84px}.prompt h2{font-size:28px}.prompt p{font-size:15px;margin-top:4px}
.dots{display:flex;gap:14px;justify-content:center;align-items:center;height:24px;flex:none}.dots i{width:12px;height:12px;border-radius:50%;background:#ffffff4d}.dots .on{width:16px;height:16px;background:var(--accent)}.keys{margin-top:auto;display:grid;grid-template-columns:repeat(3,1fr);gap:10px 12px;flex:0 1 334px;grid-auto-rows:1fr;min-height:0}.keys span{border-radius:40px;background:#ffffff24;display:grid;place-items:center;font-size:28px;font-weight:500}.keys .none{visibility:hidden}.pinstep>button{flex:none}</style>${screens.join('')}`;
const browser = await chromium.launch();
const page = await browser.newPage({ deviceScaleFactor: 1, viewport: { width: 2985, height: 916 } });
await page.setContent(html);
await page.evaluate(() => document.fonts.ready);
await page.locator('body').screenshot({ path: new URL('preview.png', import.meta.url).pathname });
await page.setViewportSize({ width: 1024, height: 1024 });
await page.setContent(`<body style="margin:0">${icon}`);
const dir = new URL('../ios/Matchhead/Assets.xcassets/AppIcon.appiconset/', import.meta.url).pathname;
mkdirSync(dir, { recursive: true });
await page.screenshot({ path: `${dir}icon.png` });
writeFileSync(`${dir}Contents.json`, JSON.stringify({ images: [{ filename: 'icon.png', idiom: 'universal', platform: 'ios', size: '1024x1024' }], info: { author: 'xcode', version: 1 } }, null, 2) + '\n');
await browser.close();
