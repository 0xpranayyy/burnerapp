const $ = (q, from = document) => from.querySelector(q), $$ = (q, from = document) => [...from.querySelectorAll(q)];
const make = (tag, props = {}, ...kids) => { const e = Object.assign(document.createElement(tag), props); e.append(...kids); return e; };
const calm = matchMedia('(prefers-reduced-motion: reduce)'), dark = matchMedia('(prefers-color-scheme: dark)'), root = document.documentElement;

// Header
const menu = $('.menu'), nav = $('nav'), toggle = (open) => { nav.classList.toggle('open', open); menu.setAttribute('aria-expanded', open); };
menu.onclick = () => toggle(!nav.classList.contains('open')); nav.onclick = () => toggle(false);
addEventListener('keydown', (e) => { if (e.key === 'Escape') toggle(false); });
addEventListener('scroll', () => $('header').classList.toggle('stuck', scrollY > 8), { passive: true });

// Things arrive once, and only move while you can see them.
const arrive = new IntersectionObserver((all) => all.forEach((e) => { if (e.isIntersecting) { e.target.classList.add('in'); arrive.unobserve(e.target); } }), { threshold: 0.12 });
$$('.rise').forEach((e) => arrive.observe(e));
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
  if (bed.dataset.bed === 'hero') { for (let n = 0; n * 210 < innerWidth + 200; n++) put('grass_tuft', 0, 0, 0, 'turf').style.left = `${n * 210 - 40}px`; const at = small ? 20 : 30; put('bunny', at, 128, -6, 'grow', '--d:.7s'); put('bunny_ear', at - 30 * k / innerWidth * 100, 30, 88 * k, 'grow', '--d:.75s'); put('bunny_ear', at + 6 * k / innerWidth * 100, 30, 88 * k, 'grow', '--d:.8s'); put('butterfly_blue', 42, 62, 230 * k, 'fly'); put('butterfly_gold', 93, 54, 250 * k, 'fly', '--t:11s'); }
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

(function frame(ms) { if (!calm.matches && (scrollY < innerHeight || scrollY > document.body.scrollHeight - innerHeight * 2.2)) sway(ms / 1000); requestAnimationFrame(frame); })(performance.now());

// Your card's colour follows you down the page.
const pick = (name) => { $$('[data-face]').forEach((i) => { i.src = `img/card-${name}.webp`; }); $$('[data-card]').forEach((b) => b.setAttribute('aria-pressed', b.dataset.card === name)); };
$$('[data-card]').forEach((b) => { b.onclick = () => pick(b.dataset.card); }); pick('acid');

// The hero leans towards the pointer.
const scene = $('#scene');
if (!calm.matches && matchMedia('(hover: hover)').matches) $('.hero').addEventListener('pointermove', (e) => { scene.style.setProperty('--ry', `${((e.clientX / innerWidth - 0.5) * 11).toFixed(2)}deg`); scene.style.setProperty('--rx', `${((0.5 - e.clientY / innerHeight) * 7).toFixed(2)}deg`); }, { passive: true });

// Swaps a phone's picture once the next one is ready.
function show(screen, name, alt) {
  const old = $$('img', screen), next = make('img', { alt, className: old.length ? 'wait' : '' }); screen.dataset.want = name;
  next.onload = () => { if (screen.dataset.want !== name) return; screen.append(next); next.offsetWidth; next.classList.remove('wait'); old.forEach((o) => { o.classList.add('out'); setTimeout(() => o.remove(), 500); }); };
  next.src = `img/${name}.webp`;
}
const tabs = $$('#tabs button');
function visit(tab) { tabs.forEach((t) => { t.setAttribute('aria-selected', t === tab); t.tabIndex = t === tab ? 0 : -1; }); $('#caption').textContent = $('span', tab).textContent; $('#tourscreen').setAttribute('aria-labelledby', tab.id); show($('#tourscreen'), tab.dataset.shot, `Matchhead's ${$('b', tab).textContent.toLowerCase()} screen`); }
tabs.forEach((t, i) => { t.onclick = () => { visit(t); const row = t.parentElement; if (row.scrollWidth > row.clientWidth) row.scrollTo({ left: t.offsetLeft - row.clientWidth / 2 + t.offsetWidth / 2, behavior: 'smooth' }); }; t.onkeydown = (e) => { const by = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[e.key]; if (!by) return; e.preventDefault(); const n = tabs[(i + by + tabs.length) % tabs.length]; n.focus(); n.click(); }; });
visit(tabs[0]);

// Themes recolour the page, as they do the app.
let theme = themes[0];
function wear(next) {
  theme = next; const n = dark.matches ? 1 : 0, set = (k, v) => root.style.setProperty(k, v), c = theme.colors;
  set('--page', c.page[n]); set('--panel', c.panel[n]); set('--tint', c.tint[n]); set('--button', c.button); set('--on-button', theme.isDark ? '#33305f' : '#fff');
  for (const b of $('#swatches').children) b.setAttribute('aria-pressed', b.dataset.id === theme.id);
  show($('#themescreen'), `wallet-${theme.id}`, `Matchhead's wallet screen in the ${theme.name} theme`);
}
themes.forEach((t) => { const b = make('button', { onclick: () => wear(t) }, make('img', { loading: 'lazy', src: `img/wallet-${t.id}.webp`, alt: '' }), t.name); b.dataset.id = t.id; $('#swatches').append(b); });
wear(theme); dark.addEventListener('change', () => wear(theme));

// The approval: read, PIN, tap.
const card = $('#tapcard'), hint = $('#hint'), won = $('.won'), dots = $('#dots'), order = ['read', 'pin', 'tap', 'done'];
let step = 'read', typed = 0, timer = 0, grab = null;
const say = (text, label, act) => { hint.replaceChildren(text); if (label) hint.append(' ', make('button', { onclick: act, textContent: label })); };
const place = (x, y, r) => { card.style.setProperty('--x', `${x}px`); card.style.setProperty('--y', `${y}px`); card.style.setProperty('--r', `${r}deg`); };
const rest = () => place(0, 0, 9), paint = () => [...dots.children].forEach((d, i) => d.classList.toggle('set', i < typed));
const top = () => [-(card.offsetLeft + card.offsetWidth / 2 - card.parentElement.clientWidth / 2), 14 - card.offsetTop];
function to(next) {
  step = next; const at = order.indexOf(next); clearTimeout(timer);
  $$('.pane').forEach((p) => { const i = order.indexOf(p.dataset.pane); p.classList.toggle('on', i === Math.min(at, 2)); p.classList.toggle('gone', i < Math.min(at, 2)); });
  $$('#steps li').forEach((li, i) => { li.classList.toggle('now', i === at); li.classList.toggle('past', i < at); });
  won.classList.toggle('on', next === 'done'); $('strong', won).textContent = next === 'done' ? 'On its way' : '';
  card.classList.toggle('away', at < 2); card.classList.toggle('nudge', next === 'tap' && !calm.matches);
  if (at < 2) rest();
  if (next === 'read') { typed = 0; paint(); say('Press Approve on the phone.'); }
  if (next === 'pin') say('Type any six digits.');
  if (next === 'tap') say('Drag the card to the top of the phone, or', 'let it tap itself', perform);
  if (next === 'done') { navigator.vibrate?.(18); timer = setTimeout(() => { if (step === 'done') rest(); }, 900); say("That's all there is to it.", 'Go again', () => to('read')); }
}
function key(k) { if (step !== 'pin') return; if (k === 'back') typed = Math.max(0, typed - 1); else if (typed < 6) typed++; paint(); if (typed === 6) setTimeout(() => step === 'pin' && typed === 6 && to('tap'), 320); }
for (const k of ['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', 'back']) { const i = document.createElementNS('http://www.w3.org/2000/svg', 'svg'); i.setAttribute('class', 'icon'); i.innerHTML = '<use href="#i-back"/>'; $('#keys').append(k === '' ? make('span') : make('button', { onclick: () => key(k), ariaLabel: k === 'back' ? 'Delete' : k }, k === 'back' ? i : k)); }
$('#go').onclick = () => to('pin');
function perform() { if (step !== 'tap') return; card.classList.remove('nudge'); const [x, y] = top(); place(x, y, 0); clearTimeout(timer); timer = setTimeout(() => step === 'tap' && to('done'), calm.matches ? 0 : 620); }
card.onpointerdown = (e) => { if (step !== 'tap') return; clearTimeout(timer); grab = { x: e.clientX, y: e.clientY, moved: false }; card.setPointerCapture(e.pointerId); card.classList.remove('nudge'); };
card.onpointermove = (e) => { if (!grab) return; const x = e.clientX - grab.x, y = e.clientY - grab.y; if (!grab.moved && Math.hypot(x, y) < 6) return; grab.moved = true; card.classList.add('held'); place(x, y, 9 + Math.max(-12, Math.min(12, x / 16)) - 9 * Math.min(1, Math.max(0, -y / 300))); const [, reach] = top(); if (y < reach + 170) { grab = null; card.classList.remove('held'); perform(); } };
card.onpointerup = card.onpointercancel = () => { if (!grab) return; const moved = grab.moved; card.classList.remove('held'); setTimeout(() => { grab = null; }); if (moved) { rest(); card.classList.toggle('nudge', !calm.matches); } };
card.onclick = () => { if (!grab?.moved) perform(); };
to('read');

// Questions open smoothly, one at a time.
$$('details').forEach((d) => { const body = $('div', d), ease = { duration: calm.matches ? 0 : 380, easing: 'cubic-bezier(.19,1,.22,1)' };
  const shut = (x) => { const b = $('div', x); b.animate({ height: [`${b.offsetHeight}px`, '0px'] }, ease).onfinish = () => { x.open = false; }; };
  $('summary', d).onclick = (e) => { e.preventDefault(); if (d.open) return shut(d); $$('details[open]').forEach(shut); d.open = true; body.animate({ height: ['0px', `${body.offsetHeight}px`] }, ease); }; });
document.body.dataset.ready = 1;
