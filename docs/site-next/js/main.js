// Ties the page, the song and the 3D together: one renderer behind eight swiped pages.
import * as THREE from 'three';
import { initUI } from './ui.js';
import { createSong } from './song.js';

const LAST = 7, FOV = 22, PI = Math.PI;
const PAGE = { home: 0, worlds: 1, hear: 2, shape: 3, player: 4, film: 5, pro: 6, quiet: 7 };
// How the phone is held on each page, how high the camera is (degrees) and what has to fit in the slot.
const POSES = [
  { x: 0.05, y: -0.46, z: 0.045, pitch: 3, box: [2.7, 3.7] },
  { x: 0, y: 0, z: 0, pitch: 0, box: [1, 1] },
  { x: 0, y: 0, z: 0, pitch: 3, box: [5.35, 4.35], at: [0, -0.12, 0.35] },
  { x: 0, y: 0, z: 0, pitch: 6, box: [5.0, 4.4], at: [0, 0, -0.06] },
  { x: 0.02, y: 0.36, z: -0.02, pitch: 2, box: [2.5, 3.62] },
  { x: -0.12, y: PI, z: 0, pitch: 4, box: [5.3, 3.9], at: [0, -1.12, 1.5], scale: 0.4 },
  { x: 0, y: PI * 2.4, z: 0, pitch: 2, box: [4.1, 4.0], at: [0, 0.1, 0], scale: 0.02 },
  { x: -PI / 2, y: 0, z: 0.5, pitch: 40, box: [3.7, 3.5] },
];
const RIG = ['home', 'world', 'hear', 'shape', 'player', 'film', 'pro', 'quiet'];
const WORLD = ['flame_lotus', null, 'flame_star', 'opal_ribbon', null, null, null, 'arbor_grove']; // null: the one the visitor picked

// The app's six themes, in the order of assets/themes.webp: how each paints the room.
const SKINS = { geode: [0x031214, 0x0f5a60], hifi: [0x140b04, 0x6b4520], glass: [0x04141c, 0x2b6f86], vivid: [0x12052a, 0x5a2aa8], black: [0x010204, 0x0a2230], calm: [0x1c0f0d, 0x9c4438] }, SKIN = Object.keys(SKINS);
const calm = matchMedia('(prefers-reduced-motion: reduce)');
const root = document.documentElement, canvas = document.getElementById('scene'), slots = [...document.querySelectorAll('[data-slot]')];
const { clamp, lerp } = THREE.MathUtils, ease = (t) => t * t * (3 - 2 * t), damp = (a, b, r, dt) => a + (b - a) * (1 - Math.exp(-r * dt));
const ask = new URLSearchParams(location.search), FORCE = Number(ask.get('q')) || 0; // ?q=20000 draws the worlds that small, for testing

const song = createSong();
const state = { p: 0, world: 'neon_city', film: 'wide', skin: 'geode', pro: false, knobs: { shape: 0, motion: 0, colour: 0, depth: 0 } };
let live = null;

const ui = initUI({
  onProgress(p) { state.p = clamp(p || 0, 0, LAST); live?.wake(); },
  onSound: (mode) => song.setMode(mode).then(() => live?.wake()),
  onStem(name, on) { song.setStem(name, on); live?.wake(); },
  onWorld(id) { state.world = id; live?.wake(); },
  onKnob(id, v) { state.knobs[id] = v; live?.wake(); },
  onSkin(id) { state.skin = id; live?.wake(); },
  onFilm(shape) { state.film = shape; live?.wake(); },
  onPro(on) { state.pro = on; live?.wake(); },
  onTap() { live?.tap(); },
});

// The song's clock runs even without 3D, so the page's own beat marks still move.
let lastBeat = 0;
const showBeat = (heard) => { const k = Math.round(heard.kick * 20) / 20; if (k !== lastBeat) { lastBeat = k; root.style.setProperty('--kick', k); } };

try {
  live = await start();
  root.classList.add('has-3d');
} catch (error) {
  console.info('3D is not available here, showing the plain page instead.', error);
  root.classList.add('no-3d');
}

// Builds in small steps, so buttons and swipes answer while the scene is being made.
async function start() {
  const pause = () => new Promise((done) => setTimeout(done));
  const [{ createWorld }, { createPhone }, { createRoom }, { createSets, KNOBS, KNOB_R, FILM, BALL_Y }, { createBaker, RIGS }] = await Promise.all([import('./world.js'), import('./phone.js'), import('./room.js'), import('./sets.js'), import('./studio.js')]);
  const phoneSized = matchMedia('(max-width: 760px), (pointer: coarse)').matches, low = phoneSized || (navigator.hardwareConcurrency || 4) <= 4;
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
  renderer.toneMapping = THREE.NeutralToneMapping;
  let cut = 0; // sharpness given up on slow devices
  const ratio = () => Math.max(1, Math.min(devicePixelRatio || 1, phoneSized ? 1.6 : 1.75) - cut);

  const scene = new THREE.Scene(), camera = new THREE.PerspectiveCamera(FOV, 1, 0.3, 120);
  const world = createWorld(renderer, { low, force: FORCE });
  const room = createRoom(world); await pause();
  const phone = createPhone(world); await pause();
  const sets = await createSets(world, pause); await pause();
  const baker = createBaker(renderer, low ? 128 : 256), envs = {};
  for (const k in RIGS) { envs[k] = baker.bake(RIGS[k]).texture; await pause(); }
  const key = new THREE.DirectionalLight(0xffffff, 1), rim = new THREE.DirectionalLight(0xffffff, 1), glow = new THREE.PointLight(0xffffff, 0, 12, 1.6);
  key.position.set(-3, 5, 6); rim.position.set(4, 2, -3);
  scene.add(room.root, phone.root, sets.root, key, rim, glow);

  let w = 1, h = 1, rects = [];
  const res = new THREE.Vector2();
  const unitAt1 = () => (2 * Math.tan(THREE.MathUtils.degToRad(FOV / 2))) / h;
  function frameFor(i, out) {
    const r = rects[i], [bw, bh] = POSES[i].box;
    if (!r || !r.w || !r.h) { out.x = w / 2; out.y = h / 2; out.dist = 13; return; }
    out.x = r.x + r.w / 2; out.y = r.y + r.h / 2;
    out.dist = clamp(Math.max(bw / (r.w * unitAt1()), bh / (r.h * unitAt1())), 6, 40);
  }
  // Page two is the inside of the picture: the phone comes so close that its glass fills the window.
  const portalDist = () => Math.max(0.45, Math.min(1.3 / (w * unitAt1()), 2.9 / (h * unitAt1())));
  function place(dist, pitchDeg, x, y) {
    const pitch = THREE.MathUtils.degToRad(pitchDeg);
    camera.position.set(0, Math.sin(pitch) * dist, Math.cos(pitch) * dist); camera.lookAt(0, 0, 0);
    camera.setViewOffset(w, h, w / 2 - x, h / 2 - y, w, h); camera.updateMatrixWorld();
  }
  function measure() {
    w = canvas.clientWidth || innerWidth; h = canvas.clientHeight || innerHeight;
    renderer.setPixelRatio(ratio()); renderer.setSize(w, h, false); renderer.getDrawingBufferSize(res);
    camera.aspect = w / h; sets.ball.cable.visible = w > h; // on a phone the words hang above the ball
    rects = slots.map((slot) => { const r = slot.getBoundingClientRect(), page = slot.closest('[data-page]').getBoundingClientRect(); return { x: r.left - page.left, y: r.top - page.top, w: r.width, h: r.height }; });
    // Lay the page's real, reachable sliders exactly over the 3D knobs.
    const f = {}; frameFor(PAGE.shape, f); place(f.dist, POSES[PAGE.shape].pitch, f.x, f.y);
    const v = new THREE.Vector3(), e = new THREE.Vector3();
    ui.placeKnobs(KNOBS.map((k) => { v.set(k.x, k.y, 0.05).project(camera); e.set(k.x + KNOB_R, k.y, 0.05).project(camera); return { id: k.id, x: (v.x * 0.5 + 0.5) * w, y: (0.5 - v.y * 0.5) * h, r: (e.x - v.x) * 0.5 * w }; }));
    wake();
  }

  const pointer = { x: 0, y: 0, sx: 0, sy: 0 };
  addEventListener('pointermove', (e) => { pointer.x = (e.clientX / innerWidth) * 2 - 1; pointer.y = -((e.clientY / innerHeight) * 2 - 1); }, { passive: true });

  const qa = new THREE.Quaternion(), qb = new THREE.Quaternion(), eu = new THREE.Euler(), fa = {}, fb = {}, tint = new THREE.Color(), lens = new THREE.Vector3(), inv = new THREE.Matrix4();
  let last = 0, t = 0, shownP = 0, frame = 0, idleUntil = 0, slow = 0, best = 1 / 30, lost = false, lit = 0, nudge = 0, nudgeV = 0, bend = { shape: 0, motion: 0, colour: 0, depth: 0 }, rested = 0;

  function wake() {
    idleUntil = performance.now() + 1500; // calm mode draws only for a moment after something changed
    if (!frame && !document.hidden && !lost) { last = performance.now(); frame = requestAnimationFrame(tick); }
  }

  // What the app's four quick knobs do to a style, as close as this page can follow them.
  function knobbed(k) {
    const up = (v) => Math.max(0, v), dn = (v) => Math.max(0, -v), { shape: s, motion: m, colour: c, depth: d } = k;
    return {
      speed: 1 + up(m) * 2.2 - dn(m) * 0.8,
      set: {
        uMorph: up(s) * 0.9, uWarp: up(s) * 0.8, uTurbulence: up(s) * 0.5, uTwist: s * 0.6, uTile: 1 + dn(s) * 2,
        uSway: up(m) * 0.6, uSceneRotation: [Math.cos(spin), Math.sin(spin), -Math.sin(spin), Math.cos(spin)],
        uColorShift: c * 0.35, uTemperature: c * 0.5, uBloom: up(c), uSceneGrade: [24, 1, c * 0.06, 1 + up(c) * 0.2 - dn(c) * 0.3],
        uZoom: 1.3 - d * (d > 0 ? 0.45 : 0.9), uCamFocal: 1.6 - d * 0.55,
      },
    };
  }
  let spin = 0;

  function tick(now) {
    frame = 0;
    const real = clamp((now - last) / 1000, 0, 0.1); last = now;
    const still = calm.matches, dt = still ? 0 : Math.min(real, 1 / 20);
    t += dt;
    shownP = still ? Math.round(state.p) : damp(shownP, state.p, 13, real);
    if (Math.abs(shownP - state.p) < 0.0005) shownP = state.p;
    const page = Math.round(shownP), i = Math.min(Math.floor(shownP), LAST), j = Math.min(i + 1, LAST), linear = shownP - i, f = ease(linear), a = POSES[i], b = POSES[j];
    const near = (n, k = 1) => Math.max(0, 1 - Math.abs(shownP - n) * k);

    // On the last page there is only a picture while there is sound.
    rested = page === PAGE.quiet && song.mode !== 'sound' ? 1 : 0;
    const heard = song.update(rested ? 0 : dt);
    if (rested) { heard.gate = 0; heard.S.fill(0); heard.tex.fill(0); heard.kick = heard.bass = heard.hat = heard.melody = 0; }
    showBeat(heard);

    // the frame: where the slot is, and how far back to stand
    frameFor(i, fa); frameFor(j, fb);
    if (i === PAGE.worlds) { fa.x = w / 2; fa.y = h / 2; fa.dist = portalDist(); } if (j === PAGE.worlds) { fb.x = w / 2; fb.y = h / 2; fb.dist = portalDist(); }
    const x = lerp(fa.x, fb.x, f), y = lerp(fa.y, fb.y, f), dist = Math.exp(lerp(Math.log(fa.dist), Math.log(fb.dist), f));
    pointer.sx = damp(pointer.sx, still ? 0 : pointer.x, 4, real); pointer.sy = damp(pointer.sy, still ? 0 : pointer.y, 4, real);

    nudgeV += (-nudge * 260 - nudgeV * 15) * dt; nudge += nudgeV * dt;
    const inside = near(PAGE.worlds), free = (1 - inside) * (1 - near(PAGE.shape)) * (1 - near(PAGE.quiet)) * (1 - near(PAGE.player) * 0.4) * (1 - near(PAGE.hear) * 0.6);
    qa.setFromEuler(eu.set(a.x, a.y, a.z)); qb.setFromEuler(eu.set(b.x, b.y, b.z));
    phone.root.quaternion.copy(qa).slerp(qb, f);
    qa.setFromEuler(eu.set(-pointer.sy * 0.05 * free + nudge * 0.04, pointer.sx * 0.09 * free + nudge * 0.1, nudge * 0.02)); phone.root.quaternion.premultiply(qa);
    const pa = a.at || [0, 0, 0], pb = b.at || [0, 0, 0], thump = still ? 0 : heard.kick * 0.045 * near(PAGE.home);
    phone.root.position.set(lerp(pa[0], pb[0], f), lerp(pa[1], pb[1], f) + (still ? 0 : Math.sin(t * 0.9) * 0.02) * free, lerp(pa[2], pb[2], f) - Math.abs(nudge) * 0.1 + thump);
    phone.root.scale.setScalar(lerp(a.scale || 1, b.scale || 1, f));
    phone.root.visible = Math.abs(shownP - PAGE.pro) > 0.06 && inside < 0.985;
    phone.gloss.material.envMapIntensity = 0.75 * (1 - inside); phone.gloss.visible = inside < 0.9;
    place(dist, lerp(a.pitch, b.pitch, f) - pointer.sy * 0.8 * free, x, y);
    phone.root.updateMatrixWorld();

    // which world, in which shape
    const id = WORLD[page] || state.world, shape = page === PAGE.worlds || (shownP > 0.45 && shownP < 1.55) ? w / h : page === PAGE.film ? FILM[state.film] : page === PAGE.player ? 1.04 : 1.43 / 3.17;
    world.want(id, clamp(shape, 0.36, 2.6), { cut: still && !world.id });
    if (page === PAGE.pro) world.load('arbor_grove');
    for (const k in bend) bend[k] = still ? state.knobs[k] : damp(bend[k], state.knobs[k], 9, real);
    spin += dt * Math.max(0, bend.motion) * 0.5 * heard.gate; if (bend.motion <= 0.01) spin = damp(spin % (2 * PI), 0, 2, dt);
    const sees = page === PAGE.shape, quality = page === PAGE.worlds ? 1 : page === PAGE.film ? 0.7 : page === PAGE.quiet ? 0.4 : 0.55;
    world.update(still ? 1 / 60 : dt, real, best, heard, { quality, paused: page === PAGE.pro || (rested && world.uniforms.uFade.value >= 1 && drewRest > 4), knobs: sees ? knobbed(bend) : null });
    drewRest = rested ? drewRest + (world.live ? 1 : 0) : 0;
    const portal = ease(clamp(inside * 1.9 - 0.35, 0, 1));
    phone.screen.uniforms.uPortal.value = portal; phone.screen.uniforms.uRes.value.copy(res);
    phone.screen.uniforms.uGrade.value.set(sees ? bend.colour * 0.55 : 0, sees ? 1 + Math.max(0, bend.colour) * 0.35 - Math.max(0, -bend.colour) * 0.45 : 1, 0, 0);
    room.uniforms.uFull.value = inside > 0.985 ? 1 : 0; room.uniforms.uAspect.value = w / h;

    // the app's Player on the glass, and its theme
    const tray = ease(clamp(near(PAGE.player) * 1.7 - 0.7, 0, 1)), S = phone.screen.uniforms, want = SKIN.indexOf(state.skin), skin = S.uSkin.value;
    S.uTray.value = tray;
    if (skin.y !== want && skin.z >= 1) skin.set(skin.y, want, 0);
    skin.z = still ? 1 : Math.min(1, skin.z + real * 2.6);
    paint.lo.lerp(to.lo.setHex(SKINS[state.skin][0], THREE.LinearSRGBColorSpace), still ? 1 : 1 - Math.exp(-5 * real)); paint.hi.lerp(to.hi.setHex(SKINS[state.skin][1], THREE.LinearSRGBColorSpace), still ? 1 : 1 - Math.exp(-5 * real));
    room.paint(PAGE.player, paint.lo, paint.hi);

    // light
    room.setProgress(shownP);
    const rig = RIG[page], half = Math.abs(shownP - Math.floor(shownP) - 0.5) * 2; // 0 in mid swipe
    if (scene.environment !== envs[rig]) scene.environment = envs[rig];
    scene.environmentIntensity = 0.45 + 0.55 * ease(half);
    world.tint(tint, 0); glow.color.copy(tint); glow.intensity = (2 + heard.level * 9) * heard.gate * (1 - near(PAGE.shape)) * (1 - near(PAGE.pro)) * (1 - inside);
    glow.position.set(0, phone.root.position.y + 2.7, 1.3); if (page === PAGE.film) glow.position.set(0, 0.2, -0.9); // kept out of the glass's own reflection if (page === PAGE.film) glow.intensity *= 2.2;
    world.tint(tint, 1); rim.color.copy(tint).lerp(new THREE.Color(0xffffff), 0.4); rim.intensity = 2.4 + heard.kick * 1.6;
    const day = near(PAGE.shape); key.intensity = lerp(page === PAGE.hear ? 1.5 : page === PAGE.film ? 1.6 : 0.25, 1.5, day);

    // the scenery
    const gap = Math.max(7.5, (w * unitAt1() * dist) * 0.75 + 3);
    sets.setProgress(shownP, gap);
    if (near(PAGE.hear) > 0.02) sets.speakers.update(dt, heard);
    if (near(PAGE.shape) > 0.02) sets.desk.update(dt, state.knobs);
    if (near(PAGE.film) > 0.02) {
      const r = rects[PAGE.film], hi = clamp(5.2 * (r.h / Math.max(1, r.w)) - 0.5, 3.0, 4.6); sets.cinema.shape(FILM[state.film], 5.1, hi);
      phone.root.localToWorld(lens.set(0, 1.2, -0.2)); lens.x -= sets.cinema.root.position.x; sets.cinema.update(dt, lens, still);
      sets.cinema.material.uniforms.uRes.value.copy(res);
    }
    lit = still ? +state.pro : clamp(lit + (state.pro ? dt / 1.6 : -dt / 0.6), 0, 1);
    if (near(PAGE.pro) > 0.02) { sets.ball.u.uLit.value = lit; sets.ball.update(dt, heard); }
    const ru = room.uniforms; ru.uTime.value = still ? 0 : t; ru.uLit.value = lit;
    ru.uSpots.value = near(PAGE.pro, 1.6) * (0.45 + heard.kick * 0.55); ru.uBall.value.set(sets.ball.root.position.x, BALL_Y, 0, -sets.ball.turn);
    ru.uPhone.value.copy(phone.root.matrixWorld).invert(); ru.uPhoneOn.value = 1 - near(PAGE.pro, 1.2) - near(PAGE.film, 1.2) - (inside > 0.9 ? 1 : 0); ru.uPhoneOn.value = clamp(ru.uPhoneOn.value, 0, 1);
    // what the floor mirrors: the phone, or on the film page the cinema screen
    const film = Math.abs(shownP - PAGE.film) < 0.5;
    if (film) { inv.makeTranslation(sets.cinema.root.position.x, 0.42, -1.6); ru.uPanel.value.copy(inv).invert(); ru.uPanelSize.value.set(sets.cinema.size.x / 2, sets.cinema.size.y / 2, clamp(1 - Math.abs(shownP - PAGE.film) * 2, 0, 1)); }
    else { ru.uPanel.value.copy(ru.uPhone.value); ru.uPanelSize.value.set(0.715, 1.585, clamp(Math.abs(shownP - PAGE.film) * 2 - 1, 0, 1) * (inside > 0.9 ? 0 : 1)); }

    renderer.render(scene, camera);

    // Drop sharpness, not smoothness, when a device can't keep up. A steady 30 a second is the device's choice.
    if (real > 0.008) best = Math.min(best, real);
    if (real > Math.max(0.026, best * 1.5) && world.share <= 0.2) slow++; else slow = Math.max(0, slow - 2);
    if (slow > 40 && ratio() > 1) { cut += 0.3; slow = 0; measure(); }
    if (!document.hidden && (!still || now < idleUntil)) frame ||= requestAnimationFrame(tick);
  }
  let drewRest = 0;
  const colour = (n) => new THREE.Color().setHex(n, THREE.LinearSRGBColorSpace), paint = { lo: colour(SKINS.geode[0]), hi: colour(SKINS.geode[1]) }, to = { lo: new THREE.Color(), hi: new THREE.Color() };

  document.addEventListener('visibilitychange', () => { if (!document.hidden) wake(); });
  calm.addEventListener?.('change', wake);
  canvas.addEventListener('webglcontextlost', (e) => { e.preventDefault(); lost = true; cancelAnimationFrame(frame); frame = 0; root.classList.replace('has-3d', 'no-3d'); });

  world.want(state.p > 0.5 ? WORLD[Math.round(state.p)] || state.world : WORLD[0], 0.45, { cut: true });
  await renderer.compileAsync(scene, camera);
  shownP = state.p;
  new ResizeObserver(measure).observe(document.documentElement);
  document.fonts?.ready.then(measure);
  measure();
  // Fetch the next worlds while nothing else is going on.
  const idle = window.requestIdleCallback || ((f) => setTimeout(f, 1200));
  setTimeout(() => idle(async () => { for (const id of low ? [state.world, 'flame_star'] : [state.world, 'flame_star', 'opal_ribbon', 'arbor_grove']) await world.load(id); }), FORCE ? 1e8 : 1800);

  return {
    renderer, world, wake,
    tap() { if (!calm.matches) nudgeV = 4.5; wake(); },
  };
}

// For checking the page.
window.__br = { song, state, get live() { return live; }, get info() { return live && { ...live.renderer.info.render, world: live.world.id, ready: live.world.live, share: live.world.share, size: { ...live.world.size } }; } };
