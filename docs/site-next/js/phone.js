// The phone: anodised shell, polished edge, black glass, and a screen that shows whatever the world draws.
import * as THREE from 'three';
import { SAMPLE } from './world.js';

export const SIZE = { w: 1.56, h: 3.3, d: 0.22, r: 0.3 };
export const SCREEN = { w: SIZE.w - 0.13, h: SIZE.h - 0.13, r: SIZE.r - 0.06 };

import { outline, slab, satin } from './shapes.js';

// A flat face with that outline and pictures-ready coordinates.
export function face(w, h, r, z = 0, seg = 18) {
  const o = outline(w, h, r, seg), pos = [0, 0, z], uv = [0.5, 0.5], nor = [0, 0, 1], idx = [];
  for (const p of o) { pos.push(p.x, p.y, z); uv.push(p.x / w + 0.5, p.y / h + 0.5); nor.push(0, 0, 1); }
  for (let i = 0; i < o.length; i++) idx.push(0, 1 + i, 1 + ((i + 1) % o.length));
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3)); g.setIndex(idx);
  return g;
}

// Colours go straight to the display: a screen is a light, not a surface.
export function screenMaterial(world, extra = {}) {
  return new THREE.ShaderMaterial({
    toneMapped: false, uniforms: { ...world.uniforms, uPortal: { value: 0 }, uRes: { value: new THREE.Vector2(1, 1) }, uShape: { value: SCREEN.w / SCREEN.h }, uGain: { value: 1 }, uGrade: { value: new THREE.Vector4(0, 1, 0, 0) }, ...extra },
    vertexShader: 'varying vec2 vUv; void main() { vUv = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
    fragmentShader: SAMPLE + /* glsl */`
      varying vec2 vUv; uniform float uPortal, uShape, uGain; uniform vec2 uRes; uniform vec4 uGrade;
      void main() {
        // uPortal 0: the picture lies on the glass. 1: the glass is a window onto a picture as big as the page.
        vec2 own = crop(vUv, uShape, uShape), page = gl_FragCoord.xy / uRes;
        float want = mix(uShape, uRes.x / uRes.y, uPortal);
        vec3 c = picture(mix(own, page, uPortal), want);
        c *= 1.0 + vec3(0.28, 0.02, -0.26) * uGrade.x; // warm or cool
        float y = dot(c, vec3(0.3, 0.59, 0.11)); c = max(mix(vec3(y), c, uGrade.y), 0.0);
        gl_FragColor = vec4(c * uGain, 1.0);
      }`,
  });
}

// The app's own Player, from the real app: its six themes in one picture, 3 x 2. It slides up over the
// live visual the way it does in the app, and a new theme wipes across the old one.
const TRAY = 538 / 920;
function appScreen(world) {
  const map = new THREE.TextureLoader().load('./assets/themes.webp'); map.generateMipmaps = false; map.minFilter = THREE.LinearFilter;
  const m = screenMaterial(world, { uApp: { value: map }, uTray: { value: 0 }, uSkin: { value: new THREE.Vector3(0, 0, 1) } });
  m.fragmentShader = m.fragmentShader
    .replace('void main() {', `uniform sampler2D uApp; uniform float uTray; uniform vec3 uSkin;
      vec3 tray(vec2 q, float n) { vec2 c = vec2(mod(n, 3.0), 1.0 - floor(n / 3.0)); return texture2D(uApp, (clamp(q, 0.002, 0.998) + c) / vec2(3.0, 2.0)).rgb; }
      void main() {
        float top = uTray * ${TRAY.toFixed(4)}, over = top > 0.01 ? max(top - 0.03, 0.0) : 0.0;`)
    .replace('vec2 own = crop(vUv, uShape, uShape), page', 'vec2 own = vec2(vUv.x, max(vUv.y - over, 0.0) / (1.0 - over)), page')
    .replace('float want = mix(uShape,', 'float want = mix(uShape / (1.0 - over),')
    .replace('gl_FragColor = vec4(c * uGain, 1.0);', `
        vec2 q = vec2(vUv.x, (vUv.y - top) / ${TRAY.toFixed(4)} + 1.0);
        vec2 e = vec2(abs(vUv.x - 0.5) * ${SCREEN.w.toFixed(3)}, (top - vUv.y) * ${SCREEN.h.toFixed(3)}), h = vec2(${(SCREEN.w / 2).toFixed(3)} - 0.075, 0.075);
        float round_ = e.x > h.x && e.y < h.y ? length(e - h) - 0.075 : -e.y, on = 1.0 - smoothstep(-0.004, 0.004, round_);
        c *= 1.0 - 0.45 * smoothstep(-0.32, 0.0, vUv.y > top ? -(vUv.y - top) : 0.0) * step(0.01, top) * 0.8;
        if (on > 0.0) c = mix(c, mix(tray(q, uSkin.x), tray(q, uSkin.y), smoothstep(-0.02, 0.02, uSkin.z * 1.04 - 0.02 - vUv.x)), on);
        gl_FragColor = vec4(c * uGain, 1.0);`);
  return m;
}

export function createPhone(world) {
  const root = new THREE.Group(), S = SIZE, seg = 18, es = 7;
  const mShell = satin({ color: 0x4b4880, roughness: 0.34, metalness: 0.8 });
  const mBack = satin({ color: 0x474285, roughness: 0.46, metalness: 0.45 });
  const mPolish = new THREE.MeshPhysicalMaterial({ color: 0xc4c2dc, metalness: 1, roughness: 0.14 });
  const mBlack = new THREE.MeshPhysicalMaterial({ color: 0x050507, roughness: 0.3, metalness: 0.2 });
  const mGlass = new THREE.MeshPhysicalMaterial({ color: 0x020203, roughness: 0.06, clearcoat: 1, clearcoatRoughness: 0.02 });
  const mLens = new THREE.MeshPhysicalMaterial({ color: 0x030308, roughness: 0.03, clearcoat: 1, iridescence: 1, iridescenceIOR: 1.6, iridescenceThicknessRange: [180, 420] });
  const add = (g, m) => { const x = new THREE.Mesh(g, m); root.add(x); return x; };

  add(slab({ ...S, ef: 0.045, eb: 0.07, seg, es }), mShell);
  add(slab({ w: S.w - 0.056, h: S.h - 0.056, d: 0.02, r: S.r - 0.026, ef: 0.008, seg, es: 3, z: S.d / 2 - 0.004 }), mPolish);
  add(slab({ w: S.w - 0.072, h: S.h - 0.072, d: 0.03, r: S.r - 0.034, ef: 0.014, seg, es: 4, z: S.d / 2 - 0.002 }), mGlass);
  add(slab({ w: S.w - 0.15, h: S.h - 0.15, d: 0.02, r: S.r - 0.065, ef: 0.004, eb: 0.012, seg, es: 3, z: -S.d / 2 - 0.002 }), mBack);

  const screen = appScreen(world);
  add(face(SCREEN.w, SCREEN.h, SCREEN.r, S.d / 2 + 0.0142), screen);
  // The front glass adds only its reflections to the light underneath.
  const gloss = new THREE.MeshPhysicalMaterial({ color: 0x000000, roughness: 0.05, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, envMapIntensity: 0.75 });
  const front = add(face(S.w - 0.1, S.h - 0.1, S.r - 0.045, S.d / 2 + 0.017), gloss);
  const cam = add(new THREE.CircleGeometry(0.036, 28), mBlack); cam.position.set(0, S.h / 2 - 0.16, S.d / 2 + 0.0165);
  const pupil = add(new THREE.CircleGeometry(0.017, 20), mLens); pupil.position.set(0, S.h / 2 - 0.16, S.d / 2 + 0.0172);

  const side = (g, m, x, y) => { const k = add(g, m); k.rotation.y = Math.sign(x) * Math.PI / 2; k.position.set(x, y, 0); };
  for (const y of [1.1, -1.1]) for (const s of [-1, 1]) side(slab({ w: 0.11, h: 0.016, d: 0.008, r: 0.003, ef: 0.001, seg: 3, es: 2 }), mBlack, s * (S.w / 2 - 0.0033), y);
  side(slab({ w: 0.07, h: 0.36, d: 0.04, r: 0.034, ef: 0.013, seg: 8, es: 4 }), mShell, S.w / 2 + 0.011, 0.42);
  side(slab({ w: 0.07, h: 0.58, d: 0.04, r: 0.034, ef: 0.013, seg: 8, es: 4 }), mShell, S.w / 2 + 0.011, 1.0 - 0.02);
  const foot = add(slab({ w: 0.24, h: 0.08, d: 0.012, r: 0.04, ef: 0.003, seg: 8, es: 2 }), mBlack); foot.rotation.x = Math.PI / 2; foot.position.y = -S.h / 2 - 0.001;
  const holes = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.016, 0.016, 0.012, 12), mBlack, 12), M = new THREE.Matrix4();
  for (let i = 0; i < 12; i++) holes.setMatrixAt(i, M.makeTranslation(i < 6 ? -0.385 + i * 0.048 : 0.145 + (i - 6) * 0.048, -S.h / 2 - 0.001, 0));
  root.add(holes);

  // the back: three lenses in a bar, and the eye from the app's icon
  const bar = add(slab({ w: 1.28, h: 0.4, d: 0.07, r: 0.19, ef: 0.024, eb: 0.03, seg, es: 5 }), mShell); bar.position.set(0, 1.2, -S.d / 2 - 0.032);
  for (const x of [-0.42, -0.04, 0.34]) {
    const ring = add(new THREE.TorusGeometry(0.135, 0.014, 12, 44), mPolish); ring.position.set(x, 1.2, -S.d / 2 - 0.069);
    const lens = add(new THREE.SphereGeometry(0.4, 32, 12, 0, Math.PI * 2, 0, 0.34), mLens); lens.rotation.x = -Math.PI / 2; lens.position.set(x, 1.2, -S.d / 2 - 0.069 + 0.374);
  }
  const eye = new THREE.TextureLoader().load('./assets/eye.webp'); eye.colorSpace = THREE.SRGBColorSpace;
  const badge = add(new THREE.PlaneGeometry(0.86, 0.86), new THREE.MeshBasicMaterial({ map: eye, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, toneMapped: false }));
  badge.rotation.y = Math.PI; badge.position.set(0, -0.12, -S.d / 2 - 0.0145);

  return { root, screen, gloss: front, badge };
}
