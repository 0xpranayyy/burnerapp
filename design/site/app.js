const $ = (q, from = document) => from.querySelector(q), $$ = (q, from = document) => [...from.querySelectorAll(q)];
const make = (tag, props = {}, ...kids) => { const e = Object.assign(document.createElement(tag), props); e.append(...kids); return e; };
const calm = matchMedia('(prefers-reduced-motion: reduce)'), root = document.documentElement;

// Header
const menu = $('.menu'), nav = $('nav'), toggle = (open) => { nav.classList.toggle('open', open); menu.setAttribute('aria-expanded', open); };
menu.onclick = () => toggle(!nav.classList.contains('open')); nav.onclick = () => toggle(false);
addEventListener('keydown', (e) => { if (e.key === 'Escape') toggle(false); });
addEventListener('scroll', () => $('header').classList.toggle('stuck', scrollY > 8), { passive: true });

// Things arrive once, and only move while you can see them.
const arrive = new IntersectionObserver((all) => all.forEach((e) => { if (e.isIntersecting) { e.target.classList.add('in'); arrive.unobserve(e.target); } }), { threshold: 0.12 });
$$('.rise').forEach((e) => arrive.observe(e));
// The nav marks where you are.
const links = new Map($$('nav a[href^="#"]').map((l) => [l.hash.slice(1), l]));
const here = new IntersectionObserver((all) => all.forEach((e) => { const l = links.get(e.target.id); if (l) e.isIntersecting ? l.setAttribute('aria-current', 'true') : l.removeAttribute('aria-current'); }), { rootMargin: '-45% 0px -54% 0px' });
$$('section[id]').forEach((s) => here.observe(s));

// Your card's colour follows you down the page.
const pick = (name) => { root.dataset.burner = name; $$('[data-face]').forEach((i) => { i.src = `img/card-${name}.webp`; }); $$('[data-card]').forEach((b) => b.setAttribute('aria-pressed', b.dataset.card === name)); };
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
// Tabs: the marker slides, arrow keys work, and the row scrolls itself on a phone.
const centre = (t) => { const row = t.parentElement; if (row.scrollWidth > row.clientWidth) row.scrollTo({ left: t.offsetLeft - row.clientWidth / 2 + t.offsetWidth / 2, behavior: calm.matches ? 'auto' : 'smooth' }); };
const arrows = (list) => list.forEach((t, i) => t.addEventListener('keydown', (e) => { const by = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[e.key]; if (!by) return; e.preventDefault(); const n = list[(i + by + list.length) % list.length]; n.focus({ preventScroll: true }); n.click(); }));
const tabs = $$('#tabs button'), thumb = $('#tabs .thumb'); let tab = tabs[0];
const slide = () => { thumb.style.width = `${tab.offsetWidth}px`; thumb.style.transform = `translateX(${tab.offsetLeft}px)`; };
function visit(next) {
  tab = next; tabs.forEach((t) => { const on = t === tab; t.setAttribute('aria-selected', on); t.tabIndex = on ? 0 : -1; $(`#panel-${t.dataset.shot}`).hidden = !on; }); slide();
  show($('#tourscreen'), tab.dataset.shot, `Matchhead's ${tab.textContent.toLowerCase()} screen`);
}
tabs.forEach((t) => { t.onclick = () => { visit(t); centre(t); }; }); arrows(tabs); visit(tab); addEventListener('resize', slide); document.fonts.ready.then(slide);

// The themes: the same art and the same sums as the app. Each one's pictures load when it's first needed.
const images = {}, loads = {};
const load = (t) => loads[t.id] ??= Promise.all([...t.parts.map((p) => p.sprite), 'paper'].map(async (name) => { if (images[name]) return; const i = new Image(); i.src = `art/${name}.webp`; await i.decode(); images[name] = i; }));
/** Keeps a canvas painted while it's on screen, or paints it once for people who'd rather nothing moved. */
function stage(canvas, paint) {
  let isNear = false;
  const draw = (ms) => {
    const w = canvas.clientWidth, h = canvas.clientHeight, k = Math.min(devicePixelRatio || 1, 2), ctx = canvas.getContext('2d');
    if (canvas.width !== Math.round(w * k) || canvas.height !== Math.round(h * k)) { canvas.width = Math.round(w * k); canvas.height = Math.round(h * k); }
    ctx.setTransform(k, 0, 0, k, 0, 0); ctx.clearRect(0, 0, w, h); paint(ctx, w, h, ms / 1000);
  };
  const loop = (ms) => { if (!isNear || calm.matches) return; draw(ms); requestAnimationFrame(loop); }, still = () => calm.matches && isNear && draw(2000);
  new IntersectionObserver(([e]) => { const was = isNear; isNear = e.isIntersecting; if (isNear && !was) calm.matches ? still() : requestAnimationFrame(loop); }, { rootMargin: '200px' }).observe(canvas);
  addEventListener('resize', still); return still;
}
const world = $('#world'), canvas = $('canvas', world), sky = (t, at = '180deg') => `linear-gradient(${at}, ${t.colors.top} 58%, ${t.colors.base})`;
let theme = themes[0], shown = null;
const paintWorld = stage(canvas, (ctx, w, h, t) => {
  if (!shown) return;
  const hasPhone = $('.phone', world).offsetWidth > 0, unit = hasPhone ? Math.min((h * 0.78) / 360, (w * 0.76 - 128) / 486) : (w * 0.935) / 400;
  const wash = ctx.createLinearGradient(0, 0, 0, h); wash.addColorStop(0.58, shown.colors.top); wash.addColorStop(1, shown.colors.base); ctx.fillStyle = wash; ctx.fillRect(0, 0, w, h);
  drawParts(ctx, shown, images, unit, hasPhone ? 42 * unit : w * 0.0325, hasPhone ? 34 : 44, t);
  ctx.globalCompositeOperation = 'soft-light'; ctx.drawImage(images.paper, 0, 0, w, h * 1.15); ctx.globalCompositeOperation = 'source-over';
});
async function wear(next) {
  theme = next; $$('#swatches button').forEach((b) => b.setAttribute('aria-pressed', b.dataset.id === theme.id));
  await load(next); if (theme !== next) return; // someone picked another while this one loaded
  if (shown && !calm.matches) { const old = make('canvas', { width: canvas.width, height: canvas.height, className: 'old' }); old.getContext('2d').drawImage(canvas, 0, 0); canvas.after(old); old.animate({ opacity: [1, 0] }, { duration: 500, easing: 'ease-out' }).onfinish = () => old.remove(); }
  shown = next; world.style.background = sky(next); $('#worldname').textContent = next.name; $('#worldline').textContent = `${next.line}.`; paintWorld();
  show($('#themescreen'), `home-${next.id}`, `Matchhead's wallet screen in the ${next.name} theme`);
}
world.style.background = sky(theme);
themes.forEach((t) => { const dot = make('i'); dot.style.background = sky(t, '160deg'); const b = make('button', { onclick: () => { wear(t); centre(b); }, onpointerenter: () => load(t) }, dot, t.name); b.dataset.id = t.id; $('#swatches').append(b); }); arrows($$('#swatches button'));
const once = (el, act) => new IntersectionObserver(([e], me) => { if (e.isIntersecting) { me.disconnect(); act(); } }, { rootMargin: '600px' }).observe(el);
once(world, () => wear(theme));

// The fox at the end.
const den = $('#den'), fox = themes.find((t) => t.id === 'foxglove'); let isHome = false;
const paintDen = stage(den, (ctx, w, h, t) => { if (!isHome) return; const unit = Math.min(w / 400, h / 372); drawParts(ctx, fox, images, unit, (w - 400 * unit) / 2, h - 372 * unit, t); });
once(den, () => load(fox).then(() => { isHome = true; paintDen(); }));

// The footer is a matchbox at night. Strike the match and the owl wakes, the letters warm up and the butterflies come to look.
const night = $('#night'), stick = $('#strike'), strip = $('#strip'), owlTheme = themes.find((t) => t.id === 'moonflower');
const owl = { parts: [3, 4, 5, 6, 7].map((i) => owlTheme.parts[i]) }, asleep = { parts: owl.parts.filter((_, i) => i !== 2).map((p, i) => (i ? { ...p, moves: [] } : p)) }, wings = [8, 9].map((i) => owlTheme.parts[i]);
const stars = Array.from({ length: 44 }, (_, i) => [(i * 0.618) % 1, ((i * 0.377) % 1) * 0.66, 0.8 + (i % 4) * 0.4, i]);
let isNight = false, warmth = 0, before = 0, sparks = [], glide = 0, hold = null;
const isLit = () => night.classList.contains('lit');
/** Where the flame is, or would be. */
const flameAt = () => { const f = night.getBoundingClientRect(), s = stick.getBoundingClientRect(), r = $('.flame', stick).getBoundingClientRect(); return isLit() && r.width > 2 ? [r.left + r.width / 2 - f.left, r.top + r.height / 2 - f.top] : [s.left + s.width * 0.8 - f.left, s.top + s.height * 0.76 - f.top]; };
const paintNight = stage($('canvas', night), (ctx, w, h, t) => {
  if (!isNight) return;
  const dt = Math.max(0, Math.min(0.05, t - before)); before = t;
  warmth = calm.matches ? +isLit() : warmth + (isLit() - warmth) * Math.min(1, dt * 3);
  const [fx, fy] = flameAt(), f = night.getBoundingClientRect(); night.style.setProperty('--fx', `${fx.toFixed(1)}px`); night.style.setProperty('--fy', `${fy.toFixed(1)}px`);
  ctx.fillStyle = '#fff'; for (const [x, y, r, n] of stars) { ctx.globalAlpha = (0.35 + 0.3 * Math.sin(t * 1.3 + n * 2)) * (1 - warmth * 0.75); ctx.beginPath(); ctx.arc(x * w, 84 + y * (h - 84), r, 0, 7); ctx.fill(); }
  ctx.globalAlpha = 1;
  // The owl sits on the "ea", between the two tall letters.
  const perch = $('.name span').getBoundingClientRect(), unit = parseFloat(getComputedStyle($('.name')).fontSize) / 215, ox = perch.left - f.left + perch.width / 2 - 182 * unit, oy = perch.top - f.top + perch.height * 0.365 - 294 * unit, isAwake = warmth > 0.35;
  drawParts(ctx, isAwake ? owl : asleep, images, unit, ox, oy, t);
  if (!isAwake) { ctx.save(); ctx.translate(ox, oy); ctx.scale(unit, unit); ctx.lineWidth = 2.2; ctx.lineCap = 'round'; ctx.strokeStyle = '#16110f'; for (const x of [158, 205]) { ctx.fillStyle = '#a87249'; ctx.beginPath(); ctx.arc(x, 144, 19, 0, 7); ctx.fill(); ctx.beginPath(); ctx.arc(x, 138, 14, 0.35, Math.PI - 0.35); ctx.stroke(); } ctx.restore(); }
  // In the dark the butterflies drift. Lit, they circle the flame.
  wings.forEach((p, i) => {
    const a = t * (0.9 + i * 0.35) * (i ? -1 : 1) + i * 2, hx = w * (i ? 0.52 : 0.36) + Math.sin(t * 0.5 + i) * 50, hy = perch.top - f.top - (i ? 34 : 12) + Math.cos(t * 0.7 + i) * 18, k = Math.min(1, 0.55 + w / 2600);
    const x = hx + (fx + Math.cos(a) * (96 + i * 26) - hx) * warmth, y = hy + (Math.max(20, fy) + 22 + Math.sin(a) * 16 - hy) * warmth;
    ctx.save(); ctx.translate(x, y); ctx.rotate(Math.sin(t * 2 + i) * 0.25); ctx.scale(0.55 + 0.45 * Math.abs(Math.cos(t * 7 + i)), 1); ctx.drawImage(images[p.sprite], (-p.w / 2) * k, (-p.h / 2) * k, p.w * k, p.h * k); ctx.restore();
  });
  sparks = sparks.filter((s) => (s.age += dt) < s.life);
  ctx.lineWidth = 2.4; ctx.lineCap = 'round';
  for (const s of sparks) { s.x += s.vx * dt; s.y += s.vy * dt; s.vy += 620 * dt; ctx.globalAlpha = 1 - s.age / s.life; ctx.strokeStyle = s.age < 0.15 ? '#fff3c4' : '#ff9d3c'; ctx.beginPath(); ctx.moveTo(s.x, s.y); ctx.lineTo(s.x - s.vx * 0.022, s.y - s.vy * 0.022); ctx.stroke(); }
  ctx.globalAlpha = 1;
});
const spit = (n) => { if (calm.matches) return; const [x, y] = flameAt(); for (let i = 0; i < n; i++) { const a = -Math.PI * Math.random(), v = 90 + Math.random() * 280; sparks.push({ x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v, age: 0, life: 0.35 + Math.random() * 0.5 }); } };
const reach = () => strip.clientWidth - stick.offsetWidth - parseFloat(getComputedStyle(strip).paddingLeft) * 2, slideTo = (x) => { glide = Math.max(0, Math.min(reach(), x)); stick.style.setProperty('--x', `${glide}px`); };
function light(on) {
  if (on) { spit(26); navigator.vibrate?.(14); }
  night.classList.toggle('lit', on); stick.setAttribute('aria-pressed', on);
  $('#mood').textContent = on ? 'Much better. Tap the match to blow it out.' : "It's dark in here. Strike the match."; paintNight();
}
stick.onpointerdown = (e) => { hold = { x: e.clientX, from: glide, path: 0, last: e.clientX }; stick.dataset.drag = ''; stick.setPointerCapture(e.pointerId); };
stick.onpointermove = (e) => {
  if (!hold) return; hold.path += Math.abs(e.clientX - hold.last); hold.last = e.clientX; if (hold.path < 6) return;
  stick.dataset.drag = 1; stick.classList.add('held'); slideTo(hold.from + e.clientX - hold.x);
  if (!isLit()) { if (Math.random() < 0.4) spit(2); if (hold.path > Math.min(220, reach() * 0.6)) light(true); }
};
stick.onpointerup = stick.onpointercancel = () => { hold = null; stick.classList.remove('held'); };
stick.onclick = (e) => { if (e.detail && stick.dataset.drag) return; if (isLit()) return light(false); slideTo(glide > reach() / 2 ? 0 : reach() * 0.42); setTimeout(() => light(true), calm.matches ? 0 : 260); };
addEventListener('resize', () => slideTo(glide));
once(night, () => load(owlTheme).then(() => { isNight = true; paintNight(); }));

// The approval: read, PIN, tap.
const card = $('#tapcard'), hint = $('#hint'), won = $('.won'), dots = $('#dots'), order = ['read', 'pin', 'tap', 'done'];
let step = 'read', typed = 0, timer = 0, grab = null;
const say = (text, label, act) => { hint.replaceChildren(text); if (label) hint.append(' ', make('button', { onclick: act, textContent: label })); };
const place = (x, y, r) => { card.style.setProperty('--x', `${x}px`); card.style.setProperty('--y', `${y}px`); card.style.setProperty('--r', `${r}deg`); };
const rest = () => place(0, 0, 9), paint = () => [...dots.children].forEach((d, i) => d.classList.toggle('set', i < typed));
const top = () => [-(card.offsetLeft + card.offsetWidth / 2 - card.parentElement.clientWidth / 2), $('#demo .phone').offsetTop - 34 - card.offsetTop];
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
