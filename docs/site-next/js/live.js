// Home only: the song, and the app's own styles drawn live into the page's flat picture frames.
import * as THREE from 'three';
import { createSong } from './song.js';
import { createWorld, SAMPLE } from './world.js';
import { site, press } from './pages.js';

const root = document.documentElement, $ = (s, el = document) => el.querySelector(s), $$ = (s, el = document) => [...el.querySelectorAll(s)];
const calm = matchMedia('(prefers-reduced-motion: reduce)'), clamp = THREE.MathUtils.clamp, damp = (a, b, r, dt) => a + (b - a) * (1 - Math.exp(-r * dt));
const FORCE = Number(new URLSearchParams(location.search).get('q')) || 0; // ?q=20000 draws the pictures that small, for testing
const song = createSong();
const NAMES = { neon_city: 'Neon City', black_hole: 'Black Hole', flame_star: 'Flame Star', flame_lotus: 'Flame Lotus', opal_ribbon: 'Opal Ribbon', terra_volcano: 'Terra Volcano', arbor_grove: 'Arbor Grove' };
const world = { start: 'neon_city', styles: 'black_hole', listens: 'flame_star', customize: 'opal_ribbon', video: 'terra_volcano', screens: 'black_hole' };
let engine = null;
const wake = () => engine?.wake();

/* the song */
const keys = $$('[data-sound]');
async function sound(on) {
  const paint = (v) => keys.forEach((b) => { b.setAttribute('aria-pressed', String(v)); b.querySelector('span').textContent = v ? 'Stop the song' : 'Play the song'; });
  paint(on);
  try { await song.setMode(on ? 'sound' : 'silent'); } catch (e) { console.info('No sound here.', e); paint(false); }
  wake();
}
keys.forEach((b) => b.addEventListener('click', () => sound(song.mode !== 'sound')));

/* the loudspeaker: a name is the switch of its cone */
const cones = $$('[data-cone]');
$$('[data-stem]').forEach((b) => b.addEventListener('click', () => {
  const on = b.getAttribute('aria-checked') !== 'true';
  b.setAttribute('aria-checked', String(on)); song.setStem(b.dataset.stem, on); wake();
}));

/* Auto Director, shown on the demo song: it reads first, then changes the picture at each new part */
const switcher = $('[data-director]'), status = $('[data-status]'), CAST = ['flame_star', 'neon_city', 'opal_ribbon', 'black_hole'];
let part = -1, learned = 0;
const directing = () => switcher.getAttribute('aria-checked') === 'true';
switcher.addEventListener('click', () => { switcher.setAttribute('aria-checked', String(!directing())); learned = performance.now() + 2600; part = -1; tell(); wake(); });
function tell() { const s = !directing() ? `${NAMES[world.listens]}, live` : performance.now() < learned ? 'Learning song' : `Directing: ${NAMES[world.listens]}`; if (status.textContent !== s) status.textContent = s; }
function direct(pos) {
  if (!directing() || performance.now() < learned) return;
  const now = Math.floor(pos / 9.6); // four bars
  if (now === part) return;
  if (part >= 0 || calm.matches) world.listens = CAST[(CAST.indexOf(world.listens) + 1) % CAST.length];
  part = now; engine?.world.load(CAST[(CAST.indexOf(world.listens) + 1) % CAST.length]);
}

/* the four knobs */
const knobs = { shape: 0, motion: 0, colour: 0, depth: 0 }, WORDS = { shape: ['more mirrored tiles', 'more warped'], motion: ['slower', 'faster'], colour: ['cooler and dimmer', 'warmer and brighter'], depth: ['closer', 'deeper'] };
function turn(el, to) {
  const k = el.dataset.knob, v = Math.abs(to) < 0.04 ? 0 : clamp(to, -1, 1), n = Math.round(v * 100);
  knobs[k] = v; el.style.setProperty('--v', v.toFixed(3)); el.setAttribute('aria-valuenow', n);
  el.setAttribute('aria-valuetext', n ? `${Math.abs(n)} percent ${WORDS[k][n < 0 ? 0 : 1]}` : 'centre'); wake();
}
$$('.knob').forEach((el) => {
  let held = null; const at = () => knobs[el.dataset.knob];
  el.addEventListener('pointerdown', (e) => { if (e.button) return; held = { id: e.pointerId, x: e.clientX, y: e.clientY, v: at() }; el.setPointerCapture?.(e.pointerId); el.focus({ preventScroll: true }); });
  el.addEventListener('pointermove', (e) => { if (held?.id === e.pointerId) turn(el, held.v + (e.clientX - held.x + (e.pointerType === 'touch' ? 0 : held.y - e.clientY)) / 120); });
  for (const t of ['pointerup', 'pointercancel']) el.addEventListener(t, () => { held = null; });
  el.addEventListener('dblclick', () => turn(el, 0));
  el.addEventListener('keydown', (e) => {
    const to = { ArrowRight: at() + 0.1, ArrowUp: at() + 0.1, ArrowLeft: at() - 0.1, ArrowDown: at() - 0.1, PageUp: at() + 0.3, PageDown: at() - 0.3, Home: -1, End: 1 }[e.key];
    if (to === undefined || e.altKey || e.ctrlKey || e.metaKey) return;
    e.preventDefault(); e.stopPropagation(); turn(el, Math.round(to * 10) / 10);
  });
});
$('[data-centre]').addEventListener('click', () => $$('.knob').forEach((k) => turn(k, 0)));
const bend = { ...knobs }; let spin = 0;
// What the app's four quick knobs do to a style, as close as this page can follow them.
function knobbed() {
  const up = (v) => Math.max(0, v), dn = (v) => Math.max(0, -v), { shape: s, motion: m, colour: c, depth: d } = bend;
  return { speed: 1 + up(m) * 2.2 - dn(m) * 0.8, set: {
    uMorph: up(s) * 0.9, uWarp: up(s) * 0.8, uTurbulence: up(s) * 0.5, uTwist: s * 0.6, uTile: 1 + dn(s) * 2, uSway: up(m) * 0.6,
    uSceneRotation: [Math.cos(spin), Math.sin(spin), -Math.sin(spin), Math.cos(spin)], uColorShift: c * 0.35, uTemperature: c * 0.5, uBloom: up(c),
    uSceneGrade: [24, 1, c * 0.06, 1 + up(c) * 0.2 - dn(c) * 0.3], uZoom: 1.3 - d * (d > 0 ? 0.45 : 0.9), uCamFocal: 1.6 - d * 0.55 } };
}

/* the shapes of a video */
$$('[data-ratio]').forEach((b) => b.addEventListener('click', () => { press(b, '[data-ratio]'); $('.contact .big').style.setProperty('--r', b.dataset.ratio); wake(); }));

/* the wall of styles: 333 cells and one block of words, whatever the window's shape */
const wall = $('.wall .all'), card = $('.wall .card'), tiles = $$('.tile button'), low = matchMedia('(max-width: 999px), (max-height: 559px)');
function lay() {
  if (low.matches) return;
  const u = parseFloat(getComputedStyle(root).fontSize), w = wall.clientWidth, h = wall.clientHeight; let best = null;
  for (let c = 22; c <= 44; c++) for (let r = 9; r <= 24; r++) {
    const cw = w / c, ch = h / r, bw = Math.ceil(63 * u / cw), bh = Math.ceil(43 * u / ch), left = c * r - bw * bh - tiles.length;
    if (left < 0) continue;
    const score = left + 60 * Math.abs(Math.log(cw / ch)); if (!best || score < best.score) best = { score, c, r, bw, bh };
  }
  if (best) for (const [k, v] of [['cols', best.c], ['rows', best.r], ['bw', best.bw], ['bh', best.bh]]) wall.style.setProperty(`--${k}`, v);
}
new ResizeObserver(lay).observe(wall);
const fams = $$('[data-fam]'), pic = $('.big .pic'), canvas = $('.big canvas'), CROWN = $('[data-cost]').innerHTML;
let chosen = tiles.find((t) => t.dataset.liveId === 'black_hole');
function choose(t) {
  if (!t || t === chosen) return;
  chosen?.removeAttribute('aria-current'); chosen.tabIndex = -1; chosen = t; t.setAttribute('aria-current', 'true'); t.tabIndex = 0;
  const f = fams[t.dataset.f], j = +t.dataset.j, id = t.dataset.liveId, rows = Math.ceil(parseInt(f.textContent.match(/\d+$/)[0], 10) / 6);
  $('.card .name').textContent = t.getAttribute('aria-label'); $('[data-fam-of]').textContent = `${f.textContent.replace(/ \d+$/, '')} family`;
  const cost = $('[data-cost]'); if (t.classList.contains('free')) cost.textContent = 'Free'; else cost.innerHTML = CROWN;
  canvas.hidden = !id; pic.hidden = !!id;
  if (id) { world.styles = id; canvas.style.backgroundImage = `url(./assets/${id}.webp)`; canvas.getContext('2d').clearRect(0, 0, 9999, 9999); }
  else pic.style.background = f.dataset.slug ? `url(./assets/styles/${f.dataset.slug}.webp) ${(j % 6) * 20}% ${rows > 1 ? (Math.floor(j / 6) * 100) / (rows - 1) : 0}%/600% ${rows * 100}%` : '#232a2c';
  if (!$('.wall .fams').hidden) families(false, true);
  wake();
}
let hover = 0;
wall.addEventListener('pointerover', (e) => { const t = e.target.closest('.tile button'); clearTimeout(hover); if (t && e.pointerType === 'mouse') hover = setTimeout(() => choose(t), 60); });
wall.addEventListener('click', (e) => { const t = e.target.closest('.tile button'); if (!t) return; choose(t); if (low.matches) $('.wall .sheet').scrollTo({ top: 0, behavior: calm.matches ? 'auto' : 'smooth' }); });
wall.addEventListener('focusin', (e) => choose(e.target.closest('.tile button')));
wall.addEventListener('keydown', (e) => {
  if (!e.target.closest('.tile') || !e.key.startsWith('Arrow')) return;
  e.preventDefault(); e.stopPropagation();
  const r = chosen.getBoundingClientRect(), dir = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key];
  document.elementsFromPoint(r.left + r.width / 2 + dir[0] * r.width, r.top + r.height / 2 + dir[1] * r.height).find((el) => el.matches('.tile button'))?.focus();
});
function families(open, keep = false) { $('.wall .fams').hidden = !open; $('.wall .show').hidden = open; if (!keep) { $('.wall').classList.remove('only'); fams.forEach((b) => b.setAttribute('aria-pressed', 'false')); } }
$('.open-fams').addEventListener('click', () => { families(true); fams[0].focus({ preventScroll: true }); });
$('.close-fams').addEventListener('click', () => { families(false); $('.open-fams').focus({ preventScroll: true }); });
fams.forEach((b) => b.addEventListener('click', () => { const only = b.getAttribute('aria-pressed') !== 'true'; press(b, '[data-fam]'); if (!only) b.setAttribute('aria-pressed', 'false'); $('.wall').classList.toggle('only', only); tiles.forEach((t) => t.parentElement.classList.toggle('in', t.dataset.f === b.dataset.fam)); }));
chosen.setAttribute('aria-current', 'true');

/* drawing: one style at a time on one hidden canvas, copied into every frame on the open page */
function start() {
  const phone = matchMedia('(max-width: 760px), (pointer: coarse)').matches, weak = phone || (navigator.hardwareConcurrency || 4) <= 4;
  const gl = document.createElement('canvas'), renderer = new THREE.WebGLRenderer({ canvas: gl, antialias: false, powerPreference: 'high-performance' });
  const w3 = createWorld(renderer, { low: weak, force: FORCE });
  const cam = new THREE.Camera(), scene = new THREE.Scene(), want = { value: 1 };
  const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute([-1, -1, 0, 3, -1, 0, -1, 3, 0], 3));
  const mesh = new THREE.Mesh(geo, new THREE.ShaderMaterial({ depthTest: false, depthWrite: false, uniforms: { ...w3.uniforms, uWant: want }, vertexShader: 'varying vec2 vUv; void main() { vUv = position.xy * 0.5 + 0.5; gl_Position = vec4(position.xy, 0.0, 1.0); }', fragmentShader: `varying vec2 vUv; uniform float uWant; ${SAMPLE} void main() { gl_FragColor = vec4(picture(vUv, uWant), 1.0); }` }));
  mesh.frustumCulled = false; scene.add(mesh);
  let frame = 0, last = 0, best = 1 / 30, until = 0, lost = false, page = site.page, frames = $$('[data-live]', page);

  function wakeUp() { until = performance.now() + 1500; if (!frame && !document.hidden && !lost) { last = performance.now(); frame = requestAnimationFrame(tick); } }
  function tick(now) {
    frame = 0;
    const real = clamp((now - last) / 1000, 0, 0.1), still = calm.matches, dt = still ? 0 : Math.min(real, 0.05), id = page.id; last = now;
    const heard = song.update(dt);
    if (id === 'listens') {
      direct(heard.pos); tell();
      const v = { cymbals: heard.hat, melody: heard.melody, bass: heard.bass, drums: Math.max(heard.kick, heard.snare * 0.6) };
      if (!still) for (const c of cones) c.style.setProperty('--hit', v[c.dataset.cone].toFixed(3));
    }
    for (const k in bend) bend[k] = still ? knobs[k] : damp(bend[k], knobs[k], 9, real);
    spin += dt * Math.max(0, bend.motion) * 0.5 * heard.gate; if (bend.motion <= 0.01) spin = damp(spin % (2 * Math.PI), 0, 2, dt);
    const list = frames.filter((c) => c.offsetWidth);
    if (list.length && world[id]) {
      const many = list.length > 1, sizes = list.map((c) => [c.clientWidth, c.clientHeight]), shape = many ? 16 / 9 : sizes[0][0] / sizes[0][1];
      const dpr = Math.min(devicePixelRatio || 1, phone ? 2 : 1.75);
      let W = Math.max(...sizes.map(([w, h]) => Math.max(w, h * shape))) * dpr, H = W / shape; const cap = Math.min(1, Math.sqrt((FORCE ? 4e5 : 2.4e6) / (W * H))); W = Math.round(W * cap); H = Math.round(H * cap);
      w3.want(world[id], clamp(shape, 0.36, 3.4), { cut: still });
      w3.update(still ? 1 / 60 : dt, real, best, heard, { quality: many ? 0.7 : 0.9, knobs: id === 'customize' ? knobbed() : null });
      if (w3.live) {
        if (gl.width !== W || gl.height !== H) renderer.setSize(W, H, false);
        want.value = shape; renderer.render(scene, cam);
        list.forEach((c, i) => {
          const [w, h] = sizes[i], r = w / h, pw = Math.round(Math.min(W, w * dpr)), ph = Math.round(pw / r);
          if (c.width !== pw || c.height !== ph) { c.width = pw; c.height = ph; }
          const sw = r > shape ? W : H * r, sh = r > shape ? W / r : H;
          c.getContext('2d', { alpha: false }).drawImage(gl, (W - sw) / 2, (H - sh) / 2, sw, sh, 0, 0, pw, ph);
        });
      }
    }
    if (real > 0.008) best = Math.min(best, real);
    const busy = list.length || song.mode === 'sound';
    if (!document.hidden && !lost && busy && (!still || now < until || (list.length && !w3.live))) frame ||= requestAnimationFrame(tick);
  }
  site.onPage.push((p) => { page = p; frames = $$('[data-live]', p); wakeUp(); const nextId = world[p.nextElementSibling?.id]; if (nextId && !FORCE) setTimeout(() => page === p && w3.load(nextId), 1200); });
  document.addEventListener('visibilitychange', () => { if (!document.hidden) wakeUp(); });
  addEventListener('resize', wakeUp); calm.addEventListener?.('change', wakeUp);
  gl.addEventListener('webglcontextlost', (e) => { e.preventDefault(); lost = true; cancelAnimationFrame(frame); frame = 0; });
  engine = { world: w3, renderer, wake: wakeUp };
  root.classList.add('has-3d'); wakeUp();
}
try { start(); } catch (e) { console.info('3D is not available here, showing still pictures.', e); root.classList.add('no-3d'); const beat = (t) => { const h = song.update(1 / 60); if (site.page.id === 'listens') for (const c of cones) c.style.setProperty('--hit', ({ cymbals: h.hat, melody: h.melody, bass: h.bass, drums: h.kick })[c.dataset.cone].toFixed(3)); requestAnimationFrame(beat); }; if (!calm.matches) requestAnimationFrame(beat); }

window.__br = { song, world, get live() { return engine; }, get info() { return engine && { ready: engine.world.live, id: engine.world.id, share: engine.world.share, size: { ...engine.world.size } }; } };
