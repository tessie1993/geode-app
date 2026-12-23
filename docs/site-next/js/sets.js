// What the phone meets on its way: a pair of loudspeakers, a console, a cinema and a mirror ball.
// Every set slides in from the right and out to the left, like scenery on rails.
import * as THREE from 'three';
import { outline, slab, satin } from './shapes.js';
import { screenMaterial } from './phone.js';

const PI = Math.PI;
const lathe = (pts, seg = 56) => { const g = new THREE.LatheGeometry(pts.map(([r, z]) => new THREE.Vector2(r, z)), seg); g.rotateX(PI / 2); return g; };
const mesh = (g, m, parent, x = 0, y = 0, z = 0) => { const o = new THREE.Mesh(g, m); o.position.set(x, y, z); parent.add(o); return o; };

/* ---------- loudspeakers ---------- */

function createSpeakers() {
  const root = new THREE.Group();
  const lacquer = new THREE.MeshPhysicalMaterial({ color: 0x0c1c9c, roughness: 0.35, clearcoat: 1, clearcoatRoughness: 0.06, metalness: 0.1 });
  const rubber = new THREE.MeshPhysicalMaterial({ color: 0x0b0b10, roughness: 0.55 });
  const paper = satin({ color: 0xff4a1c, roughness: 0.62, metalness: 0, side: THREE.DoubleSide });
  const steel = new THREE.MeshPhysicalMaterial({ color: 0xd4d6e4, metalness: 1, roughness: 0.2 });
  const well = new THREE.MeshBasicMaterial({ color: 0x020205 });
  const cones = [];
  // One driver: steel basket, rubber roll, paper cone, steel cap. The last three move.
  function driver(parent, x, y, r, part, travel) {
    const g = new THREE.Group(); g.position.set(x, y, 0.45); parent.add(g);
    mesh(new THREE.CircleGeometry(r, 40), well, g, 0, 0, -0.27);
    mesh(lathe([[r * 0.93, 0], [r * 0.93, 0.035], [r * 0.96, 0.05], [r * 1.06, 0.05], [r * 1.09, 0.03], [r * 1.09, 0]]), steel, g);
    const n = r > 0.4 ? 8 : r > 0.2 ? 6 : 4, screws = new THREE.InstancedMesh(new THREE.CylinderGeometry(r * 0.035, r * 0.035, 0.02, 10).rotateX(PI / 2), rubber, n), M = new THREE.Matrix4();
    for (let i = 0; i < n; i++) screws.setMatrixAt(i, M.makeTranslation(Math.cos((i + 0.5) / n * 2 * PI) * r * 1.01, Math.sin((i + 0.5) / n * 2 * PI) * r * 1.01, 0.05));
    g.add(screws);
    const m = new THREE.Group(); g.add(m);
    const roll = []; for (let i = 0; i <= 10; i++) { const a = i / 10 * PI; roll.push([r * (0.84 - Math.cos(a) * 0.09), 0.02 + Math.sin(a) * r * 0.1]); }
    mesh(lathe(roll), rubber, m);
    const cone = []; for (let i = 0; i <= 8; i++) { const k = i / 8; cone.push([r * (0.24 + 0.52 * k), 0.02 - r * 0.34 * (1 - k ** 1.35)]); }
    mesh(lathe(cone), paper, m);
    const cap = []; for (let i = 0; i <= 8; i++) { const a = i / 8 * PI / 2; cap.push([Math.max(0.0001, r * 0.27 * Math.sin(a)), 0.02 - r * 0.32 + r * 0.2 * Math.cos(a)]); }
    mesh(lathe(cap), steel, m);
    cones.push({ m, part, travel, x: 0, v: 0 });
  }
  for (const s of [-1, 1]) {
    const tower = new THREE.Group(); tower.position.set(s * 1.78, 0.05, -0.75); tower.rotation.y = -s * 0.14; root.add(tower);
    mesh(slab({ w: 1.5, h: 4.0, d: 0.58, r: 0.12, ef: 0.01, eb: 0.02, seg: 8, es: 5, z: -0.15 }), lacquer, tower);
    // the front board has real holes, so you look into the cones
    const board = new THREE.Shape(outline(1.46, 3.96, 0.1, 8).map((p) => new THREE.Vector2(p.x, p.y)));
    for (const [x, y, r] of [[0, -1.2, 0.58], [0, 0.14, 0.5], [0, 1.08, 0.3], [-0.36, 1.66, 0.13], [0.36, 1.66, 0.13]]) board.holes.push(new THREE.Path().absarc(x, y, r * 0.94, 0, 2 * PI, true));
    mesh(new THREE.ExtrudeGeometry(board, { depth: 0.27, bevelEnabled: true, bevelSize: 0.02, bevelThickness: 0.02, bevelSegments: 4, curveSegments: 40 }), lacquer, tower, 0, 0, 0.16);
    driver(tower, 0, -1.2, 0.58, 'kick', 0.13);
    driver(tower, 0, 0.14, 0.5, 'bass', 0.09);
    driver(tower, 0, 1.08, 0.3, 'melody', 0.05);
    driver(tower, -0.36, 1.66, 0.13, 'hat', 0.03); driver(tower, 0.36, 1.66, 0.13, 'hat', 0.03);
    for (const x of [-0.5, 0.5]) mesh(new THREE.CylinderGeometry(0.09, 0.07, 0.08, 20), rubber, tower, x, -2.03, 0.2);
  }
  return {
    root,
    update(dt, heard) {
      for (const c of cones) {
        const push = heard[c.part] * c.travel * (c.part === 'bass' ? 0.6 + 0.4 * Math.sin(heard.pos * 95) : 1);
        for (let left = dt; left > 0; left -= 1 / 240) { const h = Math.min(left, 1 / 240); c.v += ((push - c.x) * 5200 - c.v * 78) * h; c.x += c.v * h; }
        c.m.position.z = c.x;
      }
    },
  };
}

/* ---------- console ---------- */

export const KNOBS = [{ id: 'shape', x: -1.72, y: 0.98 }, { id: 'motion', x: 1.72, y: 0.98 }, { id: 'colour', x: -1.72, y: -0.78 }, { id: 'depth', x: 1.72, y: -0.78 }];
export const KNOB_R = 0.5;
const HUES = [0x5b3bff, 0x00a88f, 0xff3d6e, 0xff8a00];

function createConsole() {
  const root = new THREE.Group();
  const plate = satin({ color: 0xdedad0, roughness: 0.5, metalness: 0.35 });
  const dark = new THREE.MeshPhysicalMaterial({ color: 0x15141a, roughness: 0.4 });
  const grip = satin({ color: 0x232129, roughness: 0.52, metalness: 0.3 });
  const spun = new THREE.MeshPhysicalMaterial({ color: 0xe8e6ea, metalness: 1, roughness: 0.3, anisotropy: 0.9 });
  mesh(slab({ w: 5.0, h: 4.3, d: 0.34, r: 0.34, ef: 0.06, eb: 0.05, seg: 14, es: 6 }), plate, root, 0, 0, -0.36);
  mesh(slab({ w: 1.74, h: 3.48, d: 0.03, r: 0.36, ef: 0.01, seg: 14, es: 3 }), dark, root, 0, 0, -0.19);
  // the knurled grip: a cylinder whose edge has forty teeth
  const teeth = 44, shape = new THREE.Shape();
  for (let i = 0; i <= teeth * 4; i++) { const a = i / (teeth * 4) * 2 * PI, r = KNOB_R - 0.022 * (0.5 + 0.5 * Math.cos(a * teeth)); i ? shape.lineTo(Math.cos(a) * r, Math.sin(a) * r) : shape.moveTo(r, 0); }
  const gripGeo = new THREE.ExtrudeGeometry(shape, { depth: 0.24, bevelEnabled: true, bevelSize: 0.012, bevelThickness: 0.02, bevelSegments: 2, curveSegments: 1 });
  const capGeo = lathe([[0.0001, 0.268], [0.34, 0.272], [0.405, 0.285], [0.428, 0.272], [0.432, 0.25]].reverse(), 72);
  const dot = new THREE.CircleGeometry(0.021, 14), M = new THREE.Matrix4(), DOTS = 27;
  const parts = KNOBS.map((k, i) => {
    const g = new THREE.Group(); g.position.set(k.x, k.y, -0.185); root.add(g);
    mesh(new THREE.CircleGeometry(KNOB_R + 0.05, 48), dark, g, 0, 0, 0.004);
    const turn = new THREE.Group(); g.add(turn); mesh(gripGeo, grip, turn); mesh(capGeo, spun, turn);
    const colour = new THREE.Color(HUES[i]);
    mesh(slab({ w: 0.055, h: 0.24, d: 0.02, r: 0.026, ef: 0.006, seg: 6, es: 2 }), new THREE.MeshBasicMaterial({ color: colour, toneMapped: false }), turn, 0, 0.28, 0.284);
    const ring = new THREE.InstancedMesh(dot, new THREE.MeshBasicMaterial({ toneMapped: false }), DOTS); ring.frustumCulled = false; g.add(ring);
    for (let d = 0; d < DOTS; d++) { const a = PI / 2 - (d / (DOTS - 1) - 0.5) * 1.5 * PI; ring.setMatrixAt(d, M.makeTranslation(Math.cos(a) * 0.655, Math.sin(a) * 0.655, 0.006)); ring.setColorAt(d, colour); }
    return { turn, ring, colour, at: 0, v: 0, shown: 9 };
  });
  const off = new THREE.Color(0xaaa598), c = new THREE.Color();
  return {
    root,
    update(dt, values) {
      parts.forEach((p, i) => {
        const to = values[KNOBS[i].id];
        for (let left = dt; left > 0; left -= 1 / 240) { const h = Math.min(left, 1 / 240); p.v += ((to - p.at) * 620 - p.v * 34) * h; p.at += p.v * h; }
        if (!dt) p.at = to;
        if (Math.abs(p.at - p.shown) < 0.0005) return;
        p.shown = p.at; p.turn.rotation.z = -p.at * 0.75 * PI;
        // the ring lights from the middle outwards, the way the app's knobs rest at centre
        for (let d = 0; d < DOTS; d++) { const v = d / (DOTS - 1) * 2 - 1, lit = Math.abs(v) < 0.03 || (p.at > 0 ? v > 0 && v <= p.at + 0.03 : v < 0 && v >= p.at - 0.03); p.ring.setColorAt(d, c.copy(lit ? p.colour : off)); }
        p.ring.instanceColor.needsUpdate = true;
      });
    },
  };
}

/* ---------- cinema ---------- */

export const FILM = { wide: 16 / 9, tall: 9 / 16, square: 1, cinema: 21 / 9 };
function createCinema(world) {
  const root = new THREE.Group(), size = new THREE.Vector2(5, 2.8), to = new THREE.Vector2(5, 2.8), vel = new THREE.Vector2();
  const mat = screenMaterial(world), screen = mesh(new THREE.PlaneGeometry(1, 1), mat, root, 0, 0.42, -1.6);
  const edge = mesh(new THREE.PlaneGeometry(1, 1), new THREE.MeshBasicMaterial({ color: 0x000000 }), root, 0, 0.42, -1.62);
  // the beam: four walls of light from the phone's lenses to the corners of the screen
  const beamGeo = new THREE.BufferGeometry(); beamGeo.setAttribute('position', new THREE.BufferAttribute(new Float32Array(8 * 3), 3));
  beamGeo.setAttribute('aK', new THREE.BufferAttribute(new Float32Array([0, 0, 0, 0, 1, 1, 1, 1]), 1)); beamGeo.setAttribute('aUv', new THREE.BufferAttribute(new Float32Array([0, 0, 1, 0, 1, 1, 0, 1, 0, 0, 1, 0, 1, 1, 0, 1]), 2));
  beamGeo.setIndex([0, 1, 5, 0, 5, 4, 1, 2, 6, 1, 6, 5, 2, 3, 7, 2, 7, 6, 3, 0, 4, 3, 4, 7]);
  const beam = new THREE.Mesh(beamGeo, new THREE.ShaderMaterial({
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide, toneMapped: false, uniforms: { uWash: world.uniforms.uWash, uOn: { value: 1 } },
    vertexShader: 'attribute float aK; attribute vec2 aUv; varying float vK; varying vec2 vU; void main() { vK = aK; vU = aUv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
    fragmentShader: 'varying float vK; varying vec2 vU; uniform sampler2D uWash; uniform float uOn; void main() { vec3 c = texture2D(uWash, vU).rgb + 0.05; gl_FragColor = vec4(c * uOn * 0.9 * pow(max(1.0 - vK, 0.0), 4.0), 1.0); }',
  }));
  beam.frustumCulled = false; root.add(beam);
  // three rows of seats
  const seat = slab({ w: 0.44, h: 0.52, d: 0.12, r: 0.13, ef: 0.05, eb: 0.05, seg: 6, es: 4 });
  const plush = new THREE.MeshPhysicalMaterial({ color: 0x3a0b1c, roughness: 0.9, sheen: 1, sheenRoughness: 0.5, sheenColor: 0xa0405c });
  const seats = new THREE.InstancedMesh(seat, plush, 42), M = new THREE.Matrix4(); let n = 0;
  for (let r = 0; r < 3; r++) for (let i = 0; i < 14; i++) { const x = (i - 6.5 + (r % 2) * 0.5) * 0.52; if (Math.abs(x) < 0.55 || Math.abs(x) > 2.45) continue; M.makeRotationX(0.14); M.setPosition(x, -1.52 + r * 0.02, 0.35 + r * 0.72); seats.setMatrixAt(n++, M); }
  seats.count = n; root.add(seats);
  const src = new THREE.Vector3();
  return {
    root, screen, material: mat, size,
    shape(a, boxW, boxH) { const w = Math.min(boxW, boxH * a); to.set(w, w / a); },
    update(dt, from, still) {
      if (still) size.copy(to); else for (let left = dt; left > 0; left -= 1 / 120) { const h = Math.min(left, 1 / 120); for (const k of ['x', 'y']) { vel[k] += ((to[k] - size[k]) * 150 - vel[k] * 20) * h; size[k] += vel[k] * h; } }
      screen.scale.set(size.x, size.y, 1); edge.scale.set(size.x + 0.05, size.y + 0.05, 1); mat.uniforms.uShape.value = size.x / size.y;
      src.copy(from); const a = beamGeo.attributes.position.array, s = 0.03;
      [[-1, -1], [1, -1], [1, 1], [-1, 1]].forEach(([x, y], i) => { a.set([src.x + x * s, src.y + y * s, src.z], i * 3); a.set([x * size.x / 2, 0.42 + y * size.y / 2, -1.59], 12 + i * 3); });
      beamGeo.attributes.position.needsUpdate = true;
    },
  };
}

/* ---------- mirror ball ---------- */

export const BALL_Y = 0.1;
function createBall() {
  const root = new THREE.Group(), spin = new THREE.Group(); root.position.y = BALL_Y; spin.rotation.z = 0.12; root.add(spin);
  const R = 1.72, ROWS = 16, COUNT = 312, pos = [], nor = [], uv = [], order = [], idx = [];
  // Rows of facets, wider at the equator, exactly one facet for every style picture.
  let per = Array.from({ length: ROWS }, (_, r) => Math.cos((r + 0.5) / ROWS * PI - PI / 2)); const sum = per.reduce((a, b) => a + b); per = per.map((v) => Math.max(3, Math.round(v / sum * COUNT)));
  for (let i = 0; per.reduce((a, b) => a + b) !== COUNT; i++) per[7 + (i % 2)] += Math.sign(COUNT - per.reduce((a, b) => a + b));
  const cells = []; per.forEach((n, r) => { for (let i = 0; i < n; i++) cells.push({ r, i, n }); });
  // The ten free ones sit round the middle, so a few always face you.
  const free = new Map(); [[7, 1], [9, 5], [6, 8], [8, 12], [10, 15], [7, 17], [9, 21], [6, 23], [8, 27], [10, 3]].forEach(([r, i], k) => free.set(cells.findIndex((c) => c.r === r && c.i === i % c.n), k));
  let next = 10; const v = new THREE.Vector3(), e1 = new THREE.Vector3(), e2 = new THREE.Vector3(), up = new THREE.Vector3(0, 1, 0);
  cells.forEach((c, id) => {
    const pic = free.has(id) ? free.get(id) : next++, lat = (c.r + 0.5) / ROWS * PI - PI / 2, lon = (c.i + 0.5 * (c.r % 2)) / c.n * 2 * PI;
    v.set(Math.cos(lat) * Math.sin(lon), Math.sin(lat), Math.cos(lat) * Math.cos(lon)); e1.crossVectors(up, v).normalize(); e2.crossVectors(v, e1);
    const h = R * PI / ROWS * 0.47, w = Math.min(h * 1.25, R * Math.cos(lat) * PI / c.n * 0.94), b = pos.length / 3, u0 = (pic % 24) / 24, v0 = 1 - (Math.floor(pic / 24) + 1) / 13;
    // every facet sits a hair askew, as on a real ball, so they flash one by one
    const j = [(Math.sin(id * 12.9) * 0.05), (Math.sin(id * 78.2) * 0.05)], N = v.clone().addScaledVector(e1, j[0]).addScaledVector(e2, j[1]).normalize();
    for (const [x, y, z] of [[-1, -1, 0], [1, -1, 0], [1, 1, 0], [-1, 1, 0]]) { const p = v.clone().multiplyScalar(R).addScaledVector(e1, x * w).addScaledVector(e2, y * h); pos.push(p.x, p.y, p.z); nor.push(N.x, N.y, N.z); uv.push(u0 + (x * 0.46 * Math.min(1, w / h) + 0.5) / 24, v0 + (y * 0.46 + 0.5) / 13); order.push(free.has(id) ? -1 : 0.5 + lat / PI + Math.sin(id * 3.7) * 0.06); }
    idx.push(b, b + 1, b + 2, b, b + 2, b + 3);
  });
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); g.setAttribute('aOrder', new THREE.Float32BufferAttribute(order, 1)); g.setIndex(idx);
  const map = new THREE.TextureLoader().load('./assets/styles.webp'); map.colorSpace = THREE.SRGBColorSpace; map.anisotropy = 4;
  const u = { uLit: { value: 0 }, uBeat: { value: 0 } };
  const mat = new THREE.MeshPhysicalMaterial({ color: 0x9a96b0, metalness: 1, roughness: 0.12, emissive: 0xffffff, emissiveMap: map });
  mat.onBeforeCompile = (s) => {
    Object.assign(s.uniforms, u);
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nattribute float aOrder; varying float vOrder;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvOrder = aOrder;');
    s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>\nvarying float vOrder; uniform float uLit, uBeat;')
      .replace('#include <emissivemap_fragment>', `#include <emissivemap_fragment>
        float on = vOrder < 0.0 ? 1.0 : smoothstep(vOrder - 0.06, vOrder, uLit * 1.25 - 0.08);
        float front = vOrder < 0.0 ? 0.0 : exp(-pow((uLit * 1.25 - 0.08 - vOrder) / 0.05, 2.0)) * step(0.002, uLit) * step(uLit, 0.998);
        totalEmissiveRadiance *= mix(0.012, 1.15 + uBeat * 0.35, on) + front * 2.0; diffuseColor.rgb *= mix(0.34, 0.12, on);`);
  };
  mesh(g, mat, spin);
  mesh(new THREE.SphereGeometry(R * 0.985, 48, 32), new THREE.MeshPhysicalMaterial({ color: 0x0a0810, roughness: 0.6 }), spin);
  const chrome = new THREE.MeshPhysicalMaterial({ color: 0xd8d6e6, metalness: 1, roughness: 0.18 });
  mesh(new THREE.CylinderGeometry(0.2, 0.26, 0.16, 32), chrome, spin, 0, R + 0.02, 0);
  const cable = mesh(new THREE.CylinderGeometry(0.014, 0.014, 8, 8), chrome, root, -0.21, R + 4, 0);
  let turn = 0.5;
  return { root, u, cable, get turn() { return turn; }, update(dt, heard) { turn += dt * (0.05 + heard.gate * 0.16 + heard.kick * 0.2); spin.rotation.y = turn; u.uBeat.value = heard.kick; } };
}

export async function createSets(world, pause) {
  const root = new THREE.Group(), speakers = createSpeakers(); await pause();
  const desk = createConsole(); await pause();
  const cinema = createCinema(world); await pause();
  const ball = createBall();
  const rails = [[speakers, 2], [desk, 3], [cinema, 4], [ball, 5]];
  for (const [s] of rails) root.add(s.root);
  return {
    root, speakers, desk, cinema, ball,
    // gap: how far apart the sets stand, so a neighbour is out of the frame when a page is at rest
    setProgress(p, gap) { for (const [s, i] of rails) { const d = i - p; s.root.visible = Math.abs(d) < 0.98; s.root.position.x = d * gap; } },
  };
}
