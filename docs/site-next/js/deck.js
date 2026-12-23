// Features and Guides: swipe, wheel, keys and links move sideways; steps and choices change the phone's screen.

const root = document.documentElement, scroller = document.querySelector('#pages'), pages = [...scroller.children].filter((el) => el.matches('.page'));
const rail = document.querySelector('.rail'), links = [...rail.querySelectorAll('a')], [prev, next] = ['.step-prev', '.step-next'].map((s) => document.querySelector(s));
const calm = matchMedia('(prefers-reduced-motion: reduce)'), last = pages.length - 1;
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
let current = -1, width = scroller.clientWidth, aim = null, aimTimer = 0;

function show(i) {
  if (i === current) return;
  current = i;
  const page = pages[i], held = document.activeElement?.closest?.('.page');
  pages.forEach((p) => { p.inert = p !== page; });
  if (held && held !== page) page.focus({ preventScroll: true });
  root.dataset.tone = page.classList.contains('ivory') ? 'ivory' : '';
  links.forEach((a, n) => { if (n === i) a.setAttribute('aria-current', 'true'); else a.removeAttribute('aria-current'); });
  const cell = links[i];
  rail.scrollTo({ left: cell.offsetLeft - (rail.clientWidth - cell.offsetWidth) / 2, behavior: calm.matches ? 'auto' : 'smooth' });
  prev.disabled = i === 0; next.disabled = i === last;
  // the neighbours' pictures are ready before you get there
  for (const p of [page, pages[i + 1]]) p?.querySelectorAll('img[loading]').forEach((img) => img.removeAttribute('loading'));
  play(page);
}

function goTo(i, instant = false) {
  i = clamp(i, 0, last);
  aim = i; clearTimeout(aimTimer); aimTimer = setTimeout(() => { aim = null; settle(); }, 900);
  // a long jump goes straight there: nobody needs twelve pages flying past
  const jump = instant || calm.matches || Math.abs(i - current) > 1;
  scroller.scrollTo({ left: i * width, behavior: jump ? 'instant' : 'smooth' });
  show(i);
}
const at = () => aim ?? current;
function settle() { if (scroller.clientWidth === width && aim === null) show(clamp(Math.round(scroller.scrollLeft / width), 0, last)); }
scroller.addEventListener('scroll', () => { if (aim !== null && Math.abs(scroller.scrollLeft - aim * width) < 2) aim = null; settle(); }, { passive: true });
scroller.addEventListener('touchstart', () => { aim = null; }, { passive: true });
new ResizeObserver(() => { const w = scroller.clientWidth; if (w && w !== width) { width = w; scroller.scrollTo({ left: current * w, behavior: 'instant' }); } }).observe(scroller);

/* links, old addresses included: an anchor inside a page opens that page */
const pageOf = (hash) => { let el = null; try { el = document.getElementById(decodeURIComponent(hash.slice(1))); } catch { /* not an address */ } return pages.indexOf(el?.closest('.page')); };
document.addEventListener('click', (e) => {
  const a = e.target.closest('a[href^="#"]');
  if (!a || e.metaKey || e.ctrlKey || e.shiftKey) return;
  const i = pageOf(a.hash);
  if (i < 0) return;
  e.preventDefault();
  goTo(i);
  try { history.replaceState(history.state, '', a.hash); } catch { /* sandboxed frames may refuse */ }
  if (!a.closest('.rail')) pages[i].focus({ preventScroll: true });
});
addEventListener('hashchange', () => { const i = pageOf(location.hash); if (i >= 0) goTo(i, true); });
prev.addEventListener('click', () => goTo(at() - 1));
next.addEventListener('click', () => goTo(at() + 1));

/* wheel: first down the page, then on to the next one */
const wheel = { at: 0, sum: 0, locked: false, stepped: 0, inside: false };
addEventListener('wheel', (e) => {
  if (e.ctrlKey) return;
  const unit = e.deltaMode === 1 ? 40 : e.deltaMode === 2 ? innerHeight : 1, dy = e.deltaY * unit;
  if (Math.abs(e.deltaX * unit) >= Math.abs(dy)) return;
  const now = performance.now(), fresh = now - wheel.at > 220;
  wheel.at = now;
  if (fresh) { wheel.sum = 0; wheel.inside = false; if (now - wheel.stepped > 300) wheel.locked = false; }
  const room = [e.target.closest?.('.walls'), pages[at()]].some((el) => el && (dy > 0 ? el.scrollTop + el.clientHeight < el.scrollHeight - 2 : el.scrollTop > 2));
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
  if (e.defaultPrevented || e.altKey || e.ctrlKey || e.metaKey || e.shiftKey) return;
  const to = { ArrowLeft: at() - 1, ArrowRight: at() + 1, Home: 0, End: last }[e.key];
  if (to === undefined) return;
  e.preventDefault();
  const onRail = document.activeElement?.closest('.rail');
  goTo(to);
  (onRail ? links[current] : pages[current]).focus({ preventScroll: true });
});
scroller.addEventListener('focusin', (e) => { const i = pages.indexOf(e.target.closest('.page')); if (i >= 0 && i !== at()) goTo(i, true); });

/* the phone */
const source = (name) => `./assets/screens/${name}.webp`, timers = new WeakMap();
function put(phone, name) {
  const film = phone.querySelector('.film'), img = film.querySelector('img:not(.gone)'), url = source(name);
  if (img.getAttribute('src') === url) return;
  const old = img.cloneNode();
  old.alt = ''; old.classList.add('gone'); old.style.opacity = 1;
  img.after(old);
  img.src = url;
  img.decode().catch(() => {}).then(() => { old.style.opacity = ''; setTimeout(() => old.remove(), 320); });
}
function pose(button) {
  const page = button.closest('.page'), phone = page.querySelector('.phone'), { screen, x, y, hand, then, to = y } = button.dataset;
  clearTimeout(timers.get(phone));
  put(phone, screen);
  phone.classList.remove('noring');
  phone.style.setProperty('--x', x); phone.style.setProperty('--y', y);
  delete phone.dataset.hand;
  if (!hand) return;
  const after = () => { phone.classList.add('noring'); phone.style.setProperty('--y', to); put(phone, then); };
  if (calm.matches) { after(); return; }
  void phone.offsetWidth;
  phone.dataset.hand = hand;
  timers.set(phone, setTimeout(() => { if (hand !== 'two') delete phone.dataset.hand; after(); }, 1250));
}
function pick(button) {
  for (const b of button.closest('.steps, .pickers').querySelectorAll('button')) b.setAttribute('aria-pressed', String(b === button));
}
function play(page) { const b = page.querySelector('.do[data-hand][aria-pressed="true"]'); if (b) pose(b); }
document.addEventListener('click', (e) => {
  const b = e.target.closest('[data-screen], [data-wall]');
  if (!b) return;
  pick(b);
  if (b.dataset.wall) {
    document.querySelectorAll('.wall').forEach((w) => { w.hidden = w.id !== b.dataset.wall; });
    document.querySelector('.walls').scrollTop = 0;
    return;
  }
  pose(b);
  const said = b.closest('.page').querySelector('.said');
  if (said && b.dataset.say) said.textContent = b.dataset.say;
});

if ('scrollRestoration' in history) history.scrollRestoration = 'manual';
goTo(Math.max(0, pageOf(location.hash)), true);
addEventListener('load', () => scroller.scrollTo({ left: current * width, behavior: 'instant' }), { once: true });
