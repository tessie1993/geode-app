// Runs one of the app's own shader styles into a texture that the phone, the cinema and the whole page
// can show. Only one style is ever alive at a time; the one before it stays as a still while they blend.
import * as THREE from 'three';

// How each style is dressed on this page: its colours (the app's "Your colours" feature) and the light it
// throws into the room.
export const LOOK = {
  flame_lotus: { stops: [0x120a3a, 0x3a1cc8, 0x25c8ff, 0xff3d8f, 0xff9a3c, 0xfff0d8], tint: [0x6a3cff, 0xff4f8a], t: 37 },
  flame_star: { stops: [0x0a1030, 0x1f45ff, 0x7fd6ff, 0xffffff, 0xff6a2c, 0x3a0d08], tint: [0x5f8dff, 0xff7a45], t: 37 },
  opal_ribbon: { stops: null, tint: [0xff8fc0, 0x7f9bff], t: 37 },
  neon_city: { stops: null, tint: [0x4c7bff, 0xff4fd0], t: 37 },
  black_hole: { stops: null, tint: [0x8a4bff, 0xe04fff], t: 37 },
  terra_volcano: { stops: null, tint: [0xff6a2a, 0xa04070], t: 37 },
  arbor_grove: { stops: null, tint: [0xff5a5a, 0x5a3a8a], t: 37 },
};

// Shared by every surface that shows the picture. a is the picture before, b the one now, uFade blends them.
export const SAMPLE = /* glsl */`
  uniform sampler2D uA, uB, uWash;
  uniform vec4 uAt, uBt; // xy: part of the texture in use, z: width over height, w: texture has a picture
  uniform float uFade, uSat2, uTemp2;
  vec2 crop(vec2 uv, float have, float want) {
    vec2 c = uv - 0.5;
    if (want < have) c.x *= want / have; else c.y *= have / want;
    return clamp(c + 0.5, 0.002, 0.998);
  }
  vec3 picture(vec2 uv, float want) {
    vec3 a = texture2D(uA, crop(uv, uAt.z, want) * uAt.xy).rgb * uAt.w, b = texture2D(uB, crop(uv, uBt.z, want) * uBt.xy).rgb * uBt.w;
    return mix(a, b, uFade);
  }
  vec3 wash(vec2 uv) { return texture2D(uWash, clamp(uv, 0.03, 0.97)).rgb; }`;

const FULL = 'out vec2 vUv; void main() { vUv = position.xy * 0.5 + 0.5; gl_Position = vec4(position.xy, 0.0, 1.0); }';

export function createWorld(renderer, { low = false, force = 0 } = {}) {
  const MAX = force ? 512 : low ? 960 : 1440;
  const target = () => new THREE.WebGLRenderTarget(MAX, MAX, { depthBuffer: false, generateMipmaps: false, minFilter: THREE.LinearFilter, magFilter: THREE.LinearFilter });
  const rtLive = target(), rtOld = target(), rtWash = new THREE.WebGLRenderTarget(24, 24, { depthBuffer: false });
  const cam = new THREE.Camera(), geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute([-1, -1, 0, 3, -1, 0, -1, 3, 0], 3));
  const quad = (material) => { const s = new THREE.Scene(), m = new THREE.Mesh(geo, material); m.frustumCulled = false; s.add(m); return s; };

  const half = new Uint16Array(512), sound = new THREE.DataTexture(half, 128, 4, THREE.RedFormat, THREE.HalfFloatType);
  sound.minFilter = sound.magFilter = THREE.LinearFilter;
  const lut = new THREE.DataTexture(new Uint8Array([128, 128, 128, 255]), 1, 1); lut.needsUpdate = true;
  const blank = new THREE.DataTexture(new Uint8Array([4, 4, 8, 255]), 1, 1); blank.needsUpdate = true;

  // What the surfaces read.
  const uniforms = {
    uA: { value: blank }, uB: { value: blank }, uWash: { value: rtWash.texture }, uAt: { value: new THREE.Vector4(1, 1, 0.5, 1) }, uBt: { value: new THREE.Vector4(1, 1, 0.5, 1) },
    uFade: { value: 1 }, uSat2: { value: 1 }, uTemp2: { value: 0 },
  };
  const copy = quad(new THREE.RawShaderMaterial({
    glslVersion: THREE.GLSL3, depthTest: false, depthWrite: false, uniforms: { uT: { value: null }, uK: { value: new THREE.Vector4() } },
    vertexShader: 'in vec3 position; ' + FULL,
    fragmentShader: 'precision highp float; in vec2 vUv; out vec4 o; uniform sampler2D uT; uniform vec4 uK; void main() { o = vec4(texture(uT, vUv * uK.xy).rgb, 1.0); }',
  }));
  const blend = quad(new THREE.RawShaderMaterial({
    glslVersion: THREE.GLSL3, depthTest: false, depthWrite: false, uniforms,
    vertexShader: 'in vec3 position; ' + FULL,
    // sixteen wide taps: a tiny blurred copy that lights the room
    fragmentShader: `precision highp float; in vec2 vUv; out vec4 o; uniform sampler2D uA, uB; uniform vec4 uAt, uBt; uniform float uFade;
      void main() { vec3 c = vec3(0.0); for (int i = 0; i < 16; i++) { vec2 d = (vec2(i & 3, i >> 2) - 1.5) * 0.07, u = clamp(vUv + d, 0.01, 0.99);
        c += mix(texture(uA, u * uAt.xy).rgb * uAt.w, texture(uB, u * uBt.xy).rgb * uBt.w, uFade); } o = vec4(c / 16.0, 1.0); }`,
  }));

  const styles = new Map(), posters = new Map(), loader = new THREE.TextureLoader();
  function poster(id) {
    if (!posters.has(id)) { const t = loader.load(`./assets/${id}.webp`, () => { t.ready = true; }); t.colorSpace = THREE.NoColorSpace; posters.set(id, t); }
    return posters.get(id);
  }
  const vec = (hexes) => { const out = new Float32Array(24), c = new THREE.Color(); hexes.forEach((h, i) => { c.setHex(h, THREE.LinearSRGBColorSpace); out.set([c.r, c.g, c.b], i * 3); }); return out; };

  // Loads and compiles a style off to the side; the still stands in for it until then.
  function load(id) {
    if (styles.has(id)) return styles.get(id).ready;
    const style = { id, live: false, t: LOOK[id].t, scene: null, u: null, ready: null };
    styles.set(id, style); poster(id);
    style.ready = import(`../worlds/${id}.js`).then(async (m) => {
      const u = {}; for (const k in m.uniforms) u[k] = { value: m.uniforms[k] };
      u.uSound = { value: new Float32Array(116) }; u.uSoundTex = { value: sound }; u.uPalLut = { value: lut };
      if (LOOK[id].stops && u.uPalStops) { u.uPalStops.value = vec(LOOK[id].stops); u.uPalStopCount = { value: LOOK[id].stops.length }; }
      const mat = new THREE.RawShaderMaterial({ glslVersion: THREE.GLSL3, depthTest: false, depthWrite: false, uniforms: u, vertexShader: 'in vec3 position; ' + FULL, fragmentShader: m.frag });
      style.u = u; style.scene = quad(mat);
      await renderer.compileAsync(style.scene, cam);
      style.live = true;
    }).catch((e) => { console.info('Style not available, keeping its picture:', id, e); });
    return style.ready;
  }

  let now = '', showing = '', aspect = 0.5, share = force ? 1 : 0.4, smooth = 0, skip = false, odd = false, fadeRate = 2.4, drawn = false;
  const size = { w: 64, h: 64 };

  function draw(scene, rt, w = rt.width, h = rt.height) {
    rt.viewport.set(0, 0, w, h); rt.scissor.set(0, 0, w, h); rt.scissorTest = true;
    renderer.setRenderTarget(rt); renderer.render(scene, cam); renderer.setRenderTarget(null);
  }
  // Keep what is on show as a still, so whatever comes next can blend from it.
  function freeze() {
    const m = copy.children[0].material.uniforms, src = uniforms.uFade.value > 0.5 ? ['uB', 'uBt'] : ['uA', 'uAt'];
    const t = uniforms[src[1]].value, w = Math.min(MAX, Math.round(768 * Math.sqrt(t.z))), h = Math.min(MAX, Math.round(768 / Math.sqrt(t.z)));
    if (uniforms[src[0]].value === rtOld.texture) { uniforms.uFade.value = 0; return; }
    m.uT.value = uniforms[src[0]].value; m.uK.value.copy(t);
    draw(copy, rtOld, w, h);
    uniforms.uA.value = rtOld.texture; uniforms.uAt.value.set(w / MAX, h / MAX, t.z, 1); uniforms.uFade.value = 0;
  }

  // Choose the style and the shape it is drawn in (width over height).
  function want(id, shape, { cut = false } = {}) {
    if (shape) aspect = shape;
    if (!id || id === now) return;
    if (now && !cut) freeze();
    now = id; load(id); drawn = false; showing = '';
  }

  // quality: how sharp the picture has to be here, 0..1. knobs: extra uniform values.
  function update(dt, real, best, heard, { quality = 1, paused = false, knobs = null } = {}) {
    if (!now) return;
    const style = styles.get(now), still = posters.get(now);
    if (!style.live && still?.ready && showing !== 'poster') {
      const im = still.image; uniforms.uB.value = still; uniforms.uBt.value.set(1, 1, im.width / im.height, 1); showing = 'poster';
    }
    if (style.live && !paused) {
      const area = (force || (low ? 300000 : 900000)) * share * quality;
      size.w = Math.max(16, Math.min(MAX, Math.round(Math.sqrt(area * aspect) / 8) * 8)); size.h = Math.max(16, Math.min(MAX, Math.round(size.w / aspect)));
      if (size.h === MAX) size.w = Math.round(MAX * aspect);
      style.t += dt * heard.gate * (0.4 + heard.level * 0.9) * (knobs?.speed ?? 1);
      const t = style.t, u = style.u, set = (k, v) => { if (u[k]) u[k].value = v; };
      set('uTime', t); set('uFlowTime', t * 0.08); set('uFlowPhase', t * 0.08); set('uCamPos', [0, 0, t]); set('uCamTravel', t);
      set('uResolution', [size.w, size.h]); set('uSceneView', [size.w / size.h, 0, 0, 0]); set('uSceneViewMotion', [0, 0, 1, 0]); set('uSceneRotation', [1, 0, 0, 1]);
      set('uSoundDrive', heard.gate); set('uSoundEvents', heard.events); set('uSoundCounts', heard.counts); set('uSoundTimeSped', [heard.S[20], heard.S[21], heard.S[22]]);
      u.uSound.value = heard.S;
      set('uSceneGrade', [24, 1, 0, 1]);
      if (knobs) for (const k in knobs.set) set(k, knobs.set[k]);
      for (let i = 0; i < 512; i++) half[i] = THREE.DataUtils.toHalfFloat(heard.tex[i]);
      sound.needsUpdate = true;
      odd = !odd;
      if (!skip || odd || !drawn) draw(style.scene, rtLive, size.w, size.h);
      if (!drawn) {
        // first live frame: blend from the still that stood in for it
        if (showing === 'poster') { if (uniforms.uFade.value > 0.9) { uniforms.uA.value = still; uniforms.uAt.value.copy(uniforms.uBt.value); uniforms.uFade.value = 0; } }
        uniforms.uB.value = rtLive.texture; showing = 'live'; drawn = true;
      }
      uniforms.uBt.value.set(size.w / MAX, size.h / MAX, size.w / size.h, 1);
      // Give up sharpness of the picture first when the device can't keep up; win it back when it can.
      if (!force && real > 0.004) {
        if (real > Math.max(0.021, best * 1.4)) smooth = Math.min(0, smooth) - 1; else smooth = Math.max(0, smooth) + 1;
        if (smooth < -5) { if (share <= 0.13) skip = true; share = Math.max(0.12, share * 0.8); smooth = 0; }
        if (smooth > 24) { share = Math.min(1, share * 1.12); smooth = 0; }
      }
    }
    if (showing) uniforms.uFade.value = Math.min(1, uniforms.uFade.value + real * fadeRate);
    draw(blend, rtWash);
  }

  return {
    uniforms, load, want, update, poster,
    get id() { return now; }, get live() { return styles.get(now)?.live ?? false; }, get share() { return share; }, get size() { return size; },
    tint(out, i = 0) { return out.set(LOOK[now || 'flame_lotus'].tint[i]); },
  };
}
