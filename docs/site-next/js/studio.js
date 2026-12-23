// The photo studio that the hardware mirrors: soft boxes and black flags described as directions on a
// sphere and baked into environment maps.
import * as THREE from 'three';

const D2R = Math.PI / 180;
export const MAX_BOXES = 14;
// at: [azimuth, elevation]; size in degrees; soft: feather; ramp: brightness leaning across; flag: black cloth.
const box = (at, size, colour, i, o = {}) => ({ at, size, colour, i, soft: o.soft || [2, 4], ramp: o.ramp || 0, roll: o.roll || 0, flag: !!o.flag });

const NIGHT = (left, right, top = 0xffffff, k = 1) => ({
  top: [0x0e0c1c, 1], mid: [0x06050d, 1], bot: [0x030308, 1],
  boxes: [
    box([0, 2], [120, 80], 0x000000, 0.95, { flag: true, soft: [14, 14] }),
    box([-96, 6], [26, 96], left, 16 * k, { soft: [2, 14] }), box([100, 6], [22, 96], right, 14 * k, { soft: [2, 14] }),
    box([-42, 10], [5, 70], left, 3 * k, { soft: [1, 12], roll: -14 }), box([58, 14], [7, 60], right, 5 * k, { soft: [1.2, 12], roll: 12 }),
    box([0, 78], [100, 16], top, 2.4 * k, { soft: [14, 5] }), box([172, 14], [50, 50], left, 2 * k, { soft: [12, 14] }),
  ],
});
const DAY = (top, mid, bot, light, k = 1) => ({
  top: [top, 1], mid: [mid, 0.75], bot: [bot, 0.55],
  boxes: [
    box([0, 0], [70, 60], 0x000000, 0.7, { flag: true, soft: [16, 16] }),
    box([-60, 40], [50, 40], light, 4.5 * k, { soft: [6, 6] }), box([96, 10], [16, 96], light, 12 * k, { soft: [2, 12] }), box([-100, 6], [14, 90], light, 9 * k, { soft: [2, 12] }),
    box([20, 26], [16, 60], light, 1.6 * k, { soft: [1, 10], roll: 20 }), box([0, 80], [120, 28], 0xffffff, 2 * k, { soft: [20, 10] }),
  ],
});
export const RIGS = {
  home: NIGHT(0x5fd6ff, 0xff7ab8), world: NIGHT(0xffffff, 0xffffff), hear: DAY(0x4a68ff, 0x2036d8, 0x0c1878, 0xf2f5ff),
  player: NIGHT(0x9fe8ff, 0xffffff, 0xffffff, 0.7),
  shape: DAY(0xffffff, 0xe9e4da, 0xc8c2b6, 0xffffff, 0.8), film: NIGHT(0xb8c8ff, 0xffe2c4, 0xffffff, 0.55), pro: NIGHT(0xff5fd0, 0x9d6bff, 0xffe6f6), quiet: NIGHT(0xff8a6a, 0x9a6ad0, 0xffc8a8, 0.45),
};
const vertex = 'varying vec3 vDir; void main(){ vDir = position; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }';
const fragment = /* glsl */`
  #define N ${MAX_BOXES}
  varying vec3 vDir;
  uniform vec3 uTop, uMid, uBot, uC[N], uR[N], uU[N], uCol[N];
  uniform vec4 uS[N];
  uniform vec2 uM[N];
  uniform int uN;
  void main() {
    vec3 d = normalize(vDir);
    vec3 room = d.y > 0.0 ? mix(uMid, uTop, smoothstep(0.0, 0.85, d.y)) : mix(uMid, uBot, smoothstep(0.0, 0.6, -d.y));
    vec3 light = vec3(0.0);
    float keep = 1.0;
    for (int i = 0; i < N; i++) {
      if (i >= uN) break;
      float z = dot(d, uC[i]);
      if (z < -0.2) continue;
      float px = atan(dot(d, uR[i]), z), py = atan(dot(d, uU[i]), z);
      vec4 s = uS[i];
      float m = (1.0 - smoothstep(s.x - s.z, s.x + s.z, abs(px))) * (1.0 - smoothstep(s.y - s.w, s.y + s.w, abs(py)));
      if (uM[i].y > 0.5) { keep *= 1.0 - m * uCol[i].x; continue; }
      // a lamp behind cloth: brighter in the middle, leaning if asked
      vec2 q = vec2(px / s.x, py / s.y);
      light += uCol[i] * m * max(0.0, 1.0 + uM[i].x * q.x) * (1.0 - 0.22 * min(dot(q, q), 1.0));
    }
    gl_FragColor = vec4(room * keep + light, 1.0);
  }`;

export function createBaker(renderer, size = 256) {
  const uniforms = {
    uTop: { value: new THREE.Color() }, uMid: { value: new THREE.Color() }, uBot: { value: new THREE.Color() },
    uC: { value: [] }, uR: { value: [] }, uU: { value: [] }, uCol: { value: [] }, uS: { value: [] }, uM: { value: [] }, uN: { value: 0 },
  };
  for (let i = 0; i < MAX_BOXES; i++) {
    for (const k of ['uC', 'uR', 'uU', 'uCol']) uniforms[k].value.push(new THREE.Vector3());
    uniforms.uS.value.push(new THREE.Vector4()); uniforms.uM.value.push(new THREE.Vector2());
  }
  const scene = new THREE.Scene();
  const sphere = new THREE.Mesh(new THREE.SphereGeometry(20, 48, 32), new THREE.ShaderMaterial({ uniforms, vertexShader: vertex, fragmentShader: fragment, side: THREE.BackSide, depthWrite: false }));
  scene.add(sphere);
  const pmrem = new THREE.PMREMGenerator(renderer);
  const colour = new THREE.Color();
  return {
    bake(rig) {
      uniforms.uTop.value.set(rig.top[0]).multiplyScalar(rig.top[1]);
      uniforms.uMid.value.set(rig.mid[0]).multiplyScalar(rig.mid[1]);
      uniforms.uBot.value.set(rig.bot[0]).multiplyScalar(rig.bot[1]);
      uniforms.uN.value = Math.min(rig.boxes.length, MAX_BOXES);
      rig.boxes.slice(0, MAX_BOXES).forEach((b, i) => {
        const a = b.at[0] * D2R, e = b.at[1] * D2R, roll = b.roll * D2R;
        const c = uniforms.uC.value[i].set(Math.sin(a) * Math.cos(e), Math.sin(e), Math.cos(a) * Math.cos(e));
        const r = uniforms.uR.value[i].set(Math.cos(a), 0, -Math.sin(a));
        const u = uniforms.uU.value[i].crossVectors(c, r);
        r.applyAxisAngle(c, roll); u.applyAxisAngle(c, roll);
        uniforms.uS.value[i].set(b.size[0] / 2 * D2R, b.size[1] / 2 * D2R, b.soft[0] * D2R, b.soft[1] * D2R);
        uniforms.uM.value[i].set(b.ramp, b.flag ? 1 : 0);
        if (b.flag) uniforms.uCol.value[i].set(b.i, 0, 0);
        else if (b.rgb) uniforms.uCol.value[i].fromArray(b.rgb).multiplyScalar(b.i);
        else { colour.set(b.colour).multiplyScalar(b.i); uniforms.uCol.value[i].set(colour.r, colour.g, colour.b); }
      });
      return pmrem.fromScene(scene, 0, 0.1, 100, { size });
    },
    dispose() { pmrem.dispose(); sphere.geometry.dispose(); sphere.material.dispose(); },
  };
}

