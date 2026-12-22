const $ = (q, from = document) => from.querySelector(q), $$ = (q, from = document) => [...from.querySelectorAll(q)];
const make = (tag, props = {}, ...kids) => { const e = Object.assign(document.createElement(tag), props); e.append(...kids); return e; };
const calm = matchMedia('(prefers-reduced-motion: reduce)'), dark = matchMedia('(prefers-color-scheme: dark)'), root = document.documentElement;
const by = (id) => themes.find((t) => t.id === id), images = {};
let theme = themes[0];

// Header
const menu = $('.menu'), nav = $('nav'), toggle = (open) => { nav.classList.toggle('open', open); menu.setAttribute('aria-expanded', open); };
menu.onclick = () => toggle(!nav.classList.contains('open')); nav.onclick = () => toggle(false);
addEventListener('keydown', (e) => { if (e.key === 'Escape') toggle(false); });
addEventListener('scroll', () => $('header').classList.toggle('stuck', scrollY > 8), { passive: true });

// Things arrive once, and only move while you can see them.
const arrive = new IntersectionObserver((all) => all.forEach((e) => { if (e.isIntersecting) { e.target.classList.add('in'); arrive.unobserve(e.target); } }), { threshold: 0.12 });
$$('.rise').forEach((e) => arrive.observe(e));
const seen = new Set(), watch = new IntersectionObserver((all) => all.forEach((e) => { e.target.classList.toggle('live', e.isIntersecting); seen[e.isIntersecting ? 'add' : 'delete'](e.target); }));
$$('.tile').forEach((e) => watch.observe(e));

// The flowerbed: [sprite, x, width, how far below the edge]. Phones get the ones marked 1.
const beds = {
  hero: [['foxglove', 3, 92, -10, 1], ['tulip_lilac', 9, 84, -14], ['poppy_tall', 15, 132, -16, 1], ['lavender', 21, 66, -10], ['daisy_pair', 26, 116, -20, 1], ['tulip_butter', 32, 78, -30], ['cornflower', 37, 74, -34, 1], ['daisy_pair', 42, 88, -44], ['poppy_small', 58, 84, -36], ['lavender', 63, 64, -34, 1], ['tulip_pink', 68, 86, -24], ['daisy_pair', 74, 112, -22, 1], ['tulip_coral', 80, 82, -14], ['poppy_tall', 86, 128, -14, 1], ['lavender', 91, 68, -8], ['foxglove', 97, 96, -12, 1]],
  end: [['tulip_lilac', 8, 74, -10, 1], ['daisy_pair', 24, 104, -14, 1], ['tulip_pink', 72, 78, -10, 1], ['lavender', 86, 58, -8, 1], ['poppy_small', 97, 92, -10, 1]],
};
const stems = [];
for (const bed of $$('.bed')) {
  const small = innerWidth < 720, plot = beds[bed.dataset.bed].filter((s) => !small || s[4]), k = small ? 0.74 : Math.min(1.12, Math.max(0.8, innerWidth / 1280));
  const put = (name, x, w, b, cls, more = '') => { const i = make('img', { src: art[name], alt: '', className: cls }); i.style.cssText = `--x:${x}%;--w:${w * k}px;--b:${b}px;${more}`; bed.append(i); return i; };
  plot.forEach(([name, x, w, b], n) => stems.push({ el: put(name, x, w, b, 'grow', `--d:${0.15 + Math.abs(n - (plot.length - 1) / 2) * 0.07}s`), lean: 0, speed: 0, phase: n * 1.7 }));
  if (bed.dataset.bed === 'hero') { for (let n = 0; n * 210 < innerWidth + 200; n++) put('grass_tuft', 0, 0, 0, 'turf').style.left = `${n * 210 - 40}px`; put('bunny', 50, 128, -6, 'grow', '--d:.7s'); put('bunny_ear', 47.6, 30, 88 * k, 'grow', '--d:.75s'); put('bunny_ear', 50.4, 30, 88 * k, 'grow', '--d:.8s'); put('butterfly_blue', 30, 62, 230 * k, 'fly'); put('butterfly_gold', 71, 54, 250 * k, 'fly', '--t:11s'); }
  else { put('fox', 48, 210, 0, 'grow', '--d:.2s'); put('butterfly_gold', 80, 44, 190 * k, 'fly'); }
}
// A breeze, plus a push from the pointer as it passes.
let wind = 0, last = null, pointer = 0;
addEventListener('pointermove', (e) => { if (last !== null) wind = Math.max(-40, Math.min(40, wind + (e.clientX - last) * 0.25)); last = e.clientX; pointer = e.clientX; }, { passive: true });
function sway(t) {
  wind *= 0.92;
  for (const s of stems) {
    const near = s.el.offsetParent ? Math.max(0, 1 - Math.abs(s.el.offsetLeft + s.el.offsetParent.offsetLeft + 40 - pointer) / 320) : 0;
    s.speed = (s.speed + (Math.sin(t * 0.9 + s.phase) * 1.6 + wind * near * 0.5 - s.lean) * 0.03) * 0.92; s.lean += s.speed; s.el.style.setProperty('--lean', `${s.lean.toFixed(2)}deg`);
  }
}

// Drawing
function fit(canvas) {
  const w = canvas.clientWidth, h = canvas.clientHeight, k = Math.min(devicePixelRatio || 1, 2);
  if (canvas.width !== Math.round(w * k) || canvas.height !== Math.round(h * k)) { canvas.width = Math.round(w * k); canvas.height = Math.round(h * k); }
  const ctx = canvas.getContext('2d'); ctx.setTransform(k, 0, 0, k, 0, 0); return [ctx, w, h];
}
const draw = (canvas, t, at = 3) => { const [ctx, w, h] = fit(canvas); if (w) drawScene(ctx, t, images, w, h, at); };
await Promise.all(Object.entries(art).map(([name, src]) => new Promise((done) => { const i = new Image(); i.onload = () => { images[name] = i; done(); }; i.onerror = done; i.src = src; })));
const scenes = [...$$('canvas[data-scene]'), $('#home canvas')]; scenes.forEach((c) => watch.observe(c));
const sceneOf = (c) => (c.dataset.scene ? by(c.dataset.scene) : theme);

const fan = ['wisteria', 'koi', 'moonflower', 'blossom'].map((id, n) => { const c = make('canvas'); c.style.setProperty('--i', n - 1.5); $('#fan').append(c); return [c, id]; });
const swatches = themes.map((t) => { const c = make('canvas'), b = make('button', { onclick: () => wear(t) }, c, t.name); b.dataset.id = t.id; $('#swatches').append(b); return [c, t.id]; });
const stills = () => { [...fan, ...swatches].forEach(([c, id]) => draw(c, by(id))); draw($('#card canvas'), theme); scenes.forEach((c) => draw(c, sceneOf(c), performance.now() / 1000)); };

function wear(next) {
  theme = next; const n = dark.matches ? 1 : 0, set = (k, v) => root.style.setProperty(k, v), c = theme.colors;
  set('--page', c.page[n]); set('--panel', c.panel[n]); set('--tint', c.tint[n]); set('--button', c.button); set('--on-button', theme.isDark ? '#33305f' : '#fff'); set('--ink', theme.ink);
  for (const b of $('#swatches').children) b.setAttribute('aria-pressed', b.dataset.id === theme.id);
  $('#home').style.setProperty('--y', `${Math.max(50, theme.textY * 300 - 34)}px`);
  stills();
}
wear(theme); dark.addEventListener('change', () => wear(theme)); addEventListener('resize', stills);
(function frame(ms) { if (!calm.matches) { if (scrollY < innerHeight || scrollY > document.body.scrollHeight - innerHeight * 2.2) sway(ms / 1000); for (const c of scenes) if (seen.has(c)) draw(c, sceneOf(c), ms / 1000); } requestAnimationFrame(frame); })(performance.now());

// Networks and tools
const icon = (name) => { const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'); s.setAttribute('class', 'icon'); s.innerHTML = `<use href="#i-${name}"/>`; return s; };
for (let copy = 0; copy < 3; copy++) { const row = make('div'); if (copy) row.setAttribute('aria-hidden', 'true'); for (const [name, i] of [['Ethereum', 'net'], ['ENS names', 'send'], ['Base', 'net'], ['WalletConnect', 'link'], ['Optimism', 'net'], ['Collectibles', 'frame'], ['Arbitrum', 'net'], ['Face ID lock', 'lock']]) row.append(make('span', { className: 'chip' }, icon(i), name)); $('#belt').append(row); }

// The approval: read, PIN, tap.
const demo = $('#demo'), card = $('#card'), hint = $('#hint'), won = $('.won'), dots = $('#dots'), order = ['read', 'pin', 'tap', 'done'];
let step = 'read', typed = 0, timer = 0, grab = null, dragged = false;
const say = (text, label, act) => { hint.replaceChildren(text); if (label) hint.append(' ', make('button', { onclick: act, textContent: label })); };
const place = (x, y, r) => { card.style.setProperty('--x', `${x}px`); card.style.setProperty('--y', `${y}px`); card.style.setProperty('--r', `${r}deg`); };
const rest = () => place(0, 0, 8), stop = () => { clearTimeout(timer); timer = 0; };
function to(next) {
  step = next; const at = order.indexOf(next); stop();
  $$('.pane').forEach((p) => { const i = order.indexOf(p.dataset.pane); p.classList.toggle('on', i === Math.min(at, 2)); p.classList.toggle('gone', i < at); });
  $$('#steps li').forEach((li, i) => { li.classList.toggle('now', i === at); li.classList.toggle('past', i < at); });
  won.classList.toggle('on', next === 'done'); $('strong', won).textContent = next === 'done' ? 'Sent' : ''; card.classList.toggle('nudge', next === 'tap' && !calm.matches);
  if (next === 'read') { typed = 0; paintDots(); rest(); say('Press Continue on the phone.'); }
  if (next === 'pin') say('Type any six digits.');
  if (next === 'tap') say('Drag the card to the top of the phone, or', 'let it tap itself', perform);
  if (next === 'done') { navigator.vibrate?.(18); say("That's a whole payment.", 'Go again', () => to('read')); }
}
const paintDots = () => [...dots.children].forEach((d, i) => d.classList.toggle('set', i < typed));
function key(k) { if (step !== 'pin') return; if (k === 'back') typed = Math.max(0, typed - 1); else if (typed < 6) typed++; paintDots(); if (typed === 6) setTimeout(() => step === 'pin' && typed === 6 && to('tap'), 320); }
for (const k of ['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', 'back']) $('#keys').append(k === '' ? make('span') : make('button', { onclick: () => key(k), ariaLabel: k === 'back' ? 'Delete' : k }, k === 'back' ? icon('back') : k));
$('#go').onclick = () => to('pin');
const spot = () => { const s = demo.getBoundingClientRect(), p = $('.phone', demo).getBoundingClientRect(); return { x: p.left - s.left + p.width / 2 - card.offsetLeft - card.offsetWidth / 2, y: p.top - s.top + 14 - card.offsetTop - card.offsetHeight / 2 }; };
function perform() { if (step !== 'tap' || timer) return; card.classList.remove('nudge'); const s = spot(); place(s.x, s.y, -4); timer = setTimeout(() => { to('done'); setTimeout(rest, 600); }, calm.matches ? 100 : 1000); }
card.onpointerdown = (e) => { stop(); grab = { x: e.clientX, y: e.clientY }; dragged = false; card.classList.remove('nudge'); card.classList.add('held'); card.setPointerCapture(e.pointerId); };
card.onpointermove = (e) => {
  if (!grab) return; const x = e.clientX - grab.x, y = e.clientY - grab.y, s = spot(), near = Math.hypot(x - s.x, y - s.y) < 90; dragged ||= Math.hypot(x, y) > 6; place(x, y, 8 - Math.min(12, Math.hypot(x, y) / 22));
  if (step !== 'tap') return; if (near && !timer) { say('Hold it there.'); timer = setTimeout(() => to('done'), 600); } else if (!near && timer) { stop(); say('Almost. Hold it at the top.'); }
};
const drop = () => { if (!grab) return; grab = null; card.classList.remove('held'); if (timer) { stop(); say('Almost. Hold it a little longer.'); } rest(); if (dragged && step === 'read') say('First, read it and press Continue.'); if (dragged && step === 'pin') say('First, type any six digits.'); };
card.onpointerup = drop; card.onpointercancel = drop; card.onclick = () => { if (!dragged) perform(); };

// The deck
const deck = $('#deck'), where = $('#where'), deal = $('#deal'); let leaves = [], front = 0;
const sites = [['Garden swap', 'S', '#c8527c', 'poppy_small', 'swap.example'], ['Moth lending', 'M', '#6c5bb5', 'moth', 'lend.example'], ['Bird names', 'B', '#3f7fb5', 'songbird', 'names.example'], ['Koi gallery', 'K', '#d2643a', 'lotus', 'art.example']];
const settle = () => { front = Math.max(0, Math.min(front, leaves.length - 1)); leaves.forEach((l, i) => { const d = i - front; l.el.style.transform = `translateX(${d * 206}px) scale(${d ? 0.92 : 1})`; l.el.style.opacity = Math.abs(d) > 1 ? 0 : 1; }); where.textContent = leaves[front]?.host ?? 'No pages open'; deal.hidden = leaves.length > 0; };
function dealAll() {
  leaves.forEach((l) => l.el.remove()); front = 1;
  leaves = sites.map(([name, letter, color, sprite, host]) => {
    const el = make('div', { className: 'leaf' }); el.style.setProperty('--c', color); el.innerHTML = `<div class="bar"><i>${letter}</i>${name}</div><div class="art"><img alt="" draggable="false"></div><u></u><u style="width:60%"></u><u></u>`; $('img', el).src = art[sprite]; deck.append(el);
    const leaf = { el, host }; let from = null;
    el.onpointerdown = (e) => { from = { x: e.clientX, y: e.clientY, t: e.timeStamp }; el.setPointerCapture(e.pointerId); };
    el.onpointermove = (e) => { if (!from) return; const x = e.clientX - from.x, y = Math.min(0, e.clientY - from.y), up = Math.abs(y) > Math.abs(x); el.classList.add('held'); const d = leaves.indexOf(leaf) - front; el.style.transform = up ? `translate(${d * 206}px, ${y}px)` : `translateX(${d * 206 + x}px)`; if (!up) leaves.forEach((o, i) => { if (o !== leaf) { o.el.classList.add('held'); o.el.style.transform = `translateX(${(i - front) * 206 + x}px) scale(.92)`; } }); };
    const end = (e) => { if (!from) return; const x = e.clientX - from.x, y = e.clientY - from.y, quick = e.timeStamp - from.t < 260 ? 2 : 1; from = null; leaves.forEach((o) => o.el.classList.remove('held')); if (e.type === 'pointercancel') return settle();
      if (-y * quick > 120 && -y > Math.abs(x)) { el.style.transform = `translateY(-560px) rotate(${x / 12}deg)`; el.style.opacity = 0; leaves = leaves.filter((o) => o !== leaf); setTimeout(() => el.remove(), 600); } else if (Math.abs(x) * quick > 60) front -= Math.sign(x); else if (Math.hypot(x, y) < 6) front = leaves.indexOf(leaf); settle(); };
    el.onpointerup = end; el.onpointercancel = end; return leaf;
  }); settle();
}
deal.onclick = dealAll; dealAll();

// Questions open smoothly, one at a time.
$$('details').forEach((d) => { const body = $('div', d), ease = { duration: calm.matches ? 0 : 380, easing: 'cubic-bezier(.19,1,.22,1)' };
  const shut = (x) => { const b = $('div', x); b.animate({ height: [`${b.offsetHeight}px`, '0px'] }, ease).onfinish = () => { x.open = false; }; };
  $('summary', d).onclick = (e) => { e.preventDefault(); if (d.open) return shut(d); $$('details[open]').forEach(shut); d.open = true; body.animate({ height: ['0px', `${body.offsetHeight}px`] }, ease); }; });
document.body.dataset.ready = 1;
