// Every page of the site: swiping sideways, the tuner dial, links, and the small switches on each page.
const root = document.documentElement, $ = (s, el = document) => el.querySelector(s), $$ = (s, el = document) => [...el.querySelectorAll(s)];
const scroller = $('#pages'), pages = $$('#pages > .page'), dial = $('.dial'), links = $$('.dial a'), [prev, next] = [$('.prev'), $('.next')];
const calm = matchMedia('(prefers-reduced-motion: reduce)'), small = matchMedia('(max-width: 999px), (max-height: 559px)'), last = pages.length - 1;
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const OLD = { home: 'start', worlds: 'styles', hear: 'listens', shape: 'customize', film: 'video', quiet: 'questions' }; // addresses of the older site
let current = -1, width = scroller.clientWidth, aim = null, aimTimer = 0;
export const site = { get page() { return pages[Math.max(0, current)]; }, onPage: [], onMove: [] };

function show(i) {
  if (i === current) return;
  current = i;
  const page = pages[i], held = document.activeElement?.closest?.('.page');
  pages.forEach((p) => { p.inert = p !== page; });
  if (held && held !== page) page.focus({ preventScroll: true });
  links.forEach((a, n) => { if (n === i) a.setAttribute('aria-current', 'true'); else a.removeAttribute('aria-current'); });
  prev.disabled = i === 0; next.disabled = i === last;
  for (const p of [pages[i - 1], page, pages[i + 1]]) p && $$('img[loading]', p).forEach((img) => img.removeAttribute('loading'));
  const lit = $('[data-screen][aria-pressed=true]', page);
  if (lit) pose(lit);
  site.onPage.forEach((f) => f(page));
}
// The needle follows the finger; header and dial take the ink of the page that fills most of the window.
function move() {
  const at = scroller.scrollLeft / width, near = pages[clamp(Math.round(at), 0, last)], cl = near.classList;
  dial.style.setProperty('--at', at.toFixed(4));
  const dark = cl.contains('black') || cl.contains('green');
  root.classList.toggle('dark', dark);
  root.style.setProperty('--now', dark ? '#fff' : '#14181a');
  root.style.setProperty('--pin', cl.contains('red') || cl.contains('green') ? '#fff' : dark ? '#ee5a33' : '#c4260f');
  site.onMove.forEach((f) => f(at));
}
function goTo(i, instant = false) {
  i = clamp(i, 0, last);
  aim = i; clearTimeout(aimTimer); aimTimer = setTimeout(() => { aim = null; settle(); }, 900);
  const jump = instant || calm.matches || Math.abs(i - current) > 1;
  scroller.scrollTo({ left: i * width, behavior: jump ? 'instant' : 'smooth' });
  show(i);
}
const at = () => aim ?? current;
function settle() { if (scroller.clientWidth === width && aim === null && !grab) show(clamp(Math.round(scroller.scrollLeft / width), 0, last)); }
scroller.addEventListener('scroll', () => { move(); if (aim !== null && Math.abs(scroller.scrollLeft - aim * width) < 2) aim = null; settle(); }, { passive: true });
scroller.addEventListener('touchstart', () => { aim = null; }, { passive: true });
new ResizeObserver(() => { const w = scroller.clientWidth; if (w && w !== width) { width = w; scroller.scrollTo({ left: current * w, behavior: 'instant' }); } move(); wire(); }).observe(scroller);

/* links, older addresses included */
const pageOf = (hash) => { let el = null; try { const id = decodeURIComponent(hash.slice(1)); el = id && (document.getElementById(id) || document.getElementById(OLD[id])); } catch { /* not an address */ } return pages.indexOf(el ? el.closest('.page') : null); };
const note = (hash) => { try { history.replaceState(history.state, '', hash); } catch { /* sandboxed frames may refuse */ } };
document.addEventListener('click', (e) => {
  const a = e.target.closest('a[href^="#"]');
  if (!a || e.metaKey || e.ctrlKey || e.shiftKey) return;
  const i = pageOf(a.hash);
  if (i < 0) return;
  e.preventDefault();
  if (slid) return;
  goTo(i); note(a.hash);
  if (!a.closest('.dial')) pages[i].focus({ preventScroll: true });
});
addEventListener('hashchange', () => { const i = pageOf(location.hash); if (i >= 0) goTo(i, true); });
prev.addEventListener('click', () => goTo(at() - 1));
next.addEventListener('click', () => goTo(at() + 1));

/* the dial can be dragged: the pages run along with it */
let grab = null, slid = false;
dial.addEventListener('pointerdown', (e) => { slid = false; if (e.button === 0 && !e.target.closest('.turn')) grab = { x: e.clientX, from: scroller.scrollLeft, id: e.pointerId, on: false }; });
addEventListener('pointermove', (e) => {
  if (!grab || e.pointerId !== grab.id) return;
  const dx = e.clientX - grab.x;
  if (!grab.on) { if (Math.abs(dx) < 6) return; grab.on = slid = true; aim = null; scroller.classList.add('held'); dial.setPointerCapture?.(e.pointerId); }
  const sec = links[0].parentElement.offsetWidth;
  scroller.scrollLeft = clamp(grab.from + (small.matches ? -dx : dx) / sec * width, 0, last * width);
});
const drop = () => { if (!grab) return; const on = grab.on; grab = null; scroller.classList.remove('held'); if (on) { goTo(Math.round(scroller.scrollLeft / width)); setTimeout(() => { slid = false; }, 50); } };
addEventListener('pointerup', drop); addEventListener('pointercancel', drop);
dial.addEventListener('dragstart', (e) => e.preventDefault());

/* wheel: first down the page, then on to the next one */
const wheel = { at: 0, sum: 0, locked: false, stepped: 0, inside: false };
addEventListener('wheel', (e) => {
  if (e.ctrlKey) return;
  const unit = e.deltaMode === 1 ? 40 : e.deltaMode === 2 ? innerHeight : 1, dy = e.deltaY * unit;
  if (Math.abs(e.deltaX * unit) >= Math.abs(dy)) return;
  const now = performance.now(), fresh = now - wheel.at > 220;
  wheel.at = now;
  if (fresh) { wheel.sum = 0; wheel.inside = false; if (now - wheel.stepped > 300) wheel.locked = false; }
  let room = false;
  for (let el = e.target; el && el !== scroller && el.nodeType === 1; el = el.parentElement) if (el.scrollHeight > el.clientHeight + 2 && /auto|scroll/.test(getComputedStyle(el).overflowY) && (dy > 0 ? el.scrollTop + el.clientHeight < el.scrollHeight - 2 : el.scrollTop > 2)) room = true;
  if (room && !wheel.locked) { wheel.inside = true; return; }
  e.preventDefault();
  if (wheel.locked && now - wheel.stepped > 1200 && Math.abs(dy) >= 80) wheel.locked = false;
  if (wheel.locked || wheel.inside) return;
  wheel.sum += dy;
  if (Math.abs(wheel.sum) < 24) return;
  goTo(at() + Math.sign(wheel.sum));
  wheel.locked = true; wheel.stepped = now; wheel.sum = 0;
}, { passive: false });
addEventListener('keydown', (e) => {
  if (e.defaultPrevented || e.altKey || e.ctrlKey || e.metaKey || e.shiftKey || e.target.matches?.('input')) return;
  const to = { ArrowLeft: at() - 1, ArrowRight: at() + 1, Home: 0, End: last }[e.key];
  if (to === undefined) return;
  e.preventDefault();
  const onDial = document.activeElement?.closest('.dial');
  goTo(to);
  (onDial ? links[current] : pages[current]).focus({ preventScroll: true });
});
scroller.addEventListener('focusin', (e) => { const i = pages.indexOf(e.target.closest('.page')); if (i >= 0 && i !== at()) goTo(i, true); });

/* choices: one of a group is on */
export const press = (b, group) => $$(group, b.closest('.page')).forEach((x) => x.setAttribute('aria-pressed', String(x === b)));
const screen = (name) => `./assets/screens/${name}.webp`;
function swap(img, url) {
  if (img.getAttribute('src') === url) return;
  const old = img.cloneNode();
  old.alt = ''; old.className = 'old'; old.style.opacity = 1;
  img.after(old); img.src = url;
  img.decode().catch(() => {}).then(() => { old.style.opacity = ''; setTimeout(() => old.remove(), 160); });
}

/* guides: the phone shows the step, a line runs from the step to the control */
const waits = new WeakMap();
function pose(b) {
  const page = b.closest('.page'), box = $('.screen', page), { screen: name, x, y, hand, then } = b.dataset;
  if (small.matches) return;
  clearTimeout(waits.get(page));
  swap($('img:not(.old)', box), screen(name));
  delete box.dataset.hand;
  box.style.setProperty('--x', Math.abs(x)); box.style.setProperty('--y', y);
  wire();
  if (!hand) return;
  const after = () => swap($('img:not(.old)', box), screen(then));
  if (calm.matches) { after(); return; }
  void box.offsetWidth; box.dataset.hand = hand;
  waits.set(page, setTimeout(() => { delete box.dataset.hand; after(); }, 1250));
}
function wire() {
  const page = pages[Math.max(0, current)], svg = $('.wire2', page);
  if (!svg || small.matches) return;
  const b = $('[data-screen][aria-pressed=true]', page), show = b && b.dataset.x > 0 && !b.dataset.hand;
  svg.style.visibility = show ? '' : 'hidden'; $('.ring', page).style.visibility = show ? 'visible' : 'hidden';
  if (!show) return;
  const o = page.getBoundingClientRect(), s = $('.screen', page).getBoundingClientRect(), t = b.lastElementChild, range = document.createRange();
  range.selectNodeContents(t);
  const words = [...range.getClientRects()].filter((r) => r.width > 2), line = words.reduce((a, r) => (r.right > a.right ? r : a), words[0]);
  const x0 = Math.max(...words.map((r) => r.right)) - o.left + 12, y0 = Math.round((words.length > 1 ? line : words[0]).top + line.height / 2 - o.top), edge = s.left - o.left;
  const cy = Math.round(s.top - o.top + s.height * b.dataset.y / 100), ring = $('.ring', page).style, mid = edge - 40;
  $('path', svg).setAttribute('d', `M${x0} ${y0}H${mid}V${cy}H${edge}`);
  const c = $('circle', svg); c.setAttribute('cx', edge - 1); c.setAttribute('cy', cy);
  const cs = getComputedStyle(b); ring.setProperty('--rx', cs.getPropertyValue('--x')); ring.setProperty('--ry', cs.getPropertyValue('--y')); ring.setProperty('--rw', 128); ring.setProperty('--rh', 58);
}

document.addEventListener('click', (e) => {
  const b = e.target.closest('button'), d = b?.dataset;
  if (!b) return;
  if (d.screen) { press(b, '[data-screen]'); pose(b); }
  if (d.theme) { press(b, '[data-theme]'); const page = b.closest('.page'); swap($('.shot img:not(.old)', page), screen(`theme-${d.theme}`)); swap($('.cut img:not(.old)', b.closest('.part')), screen(`theme-${d.theme}`)); }
  if (d.wall) { press(b, '[data-wall]'); $$('.shelf ul').forEach((w) => { w.hidden = w.id !== d.wall; }); $('.shelf').scrollTop = 0; }
  if ('six' in d) { press(b, '[data-six]'); $$('.six li').forEach((li) => li.classList.toggle('on', li.contains(b))); }
  if (d.way) { press(b, '[data-way]'); $$('[data-press]').forEach((p) => { p.hidden = p.dataset.press !== d.way; }); $('.w3').classList.toggle('on', d.way !== 'pc'); $('.w4').classList.toggle('on', d.way === 'pc'); $('.dev.tv').classList.toggle('off', d.way === 'pc'); $('.dev.lap').classList.toggle('off', d.way !== 'pc'); }
  if (b.matches('.qa > button')) {
    const page = b.closest('.page'), open = b.getAttribute('aria-expanded') === 'true';
    if (open && !small.matches) return;
    $$('.qa > button', page).forEach((q) => { const on = q === b && !open; q.setAttribute('aria-expanded', String(on)); q.nextElementSibling.hidden = !on; });
  }
});
$$('.six li').forEach((li) => li.addEventListener('pointerenter', (e) => { if (e.pointerType === 'mouse' && !small.matches) $('button', li).click(); }));

/* the full list can be searched */
const find = $('#find');
find?.addEventListener('input', () => {
  const q = find.value.trim().toLowerCase(); let n = 0;
  $$('.lists section').forEach((s) => { let any = false; const head = s.firstElementChild.textContent.toLowerCase().includes(q); $$('li', s).forEach((li) => { const hit = head || li.textContent.toLowerCase().includes(q); li.hidden = !hit; any ||= hit; n += hit; }); s.hidden = !any; });
  $('.side output').textContent = q ? (n ? `${n} found` : 'Nothing found. Try another word.') : '';
});

document.fonts?.ready.then(wire);
if ('scrollRestoration' in history) history.scrollRestoration = 'manual';
goTo(Math.max(0, pageOf(location.hash)), true); move();
addEventListener('load', () => { scroller.scrollTo({ left: current * width, behavior: 'instant' }); move(); wire(); }, { once: true });
