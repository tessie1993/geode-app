// The room behind everything: a curved studio wall and floor drawn by one full-screen triangle that casts
// its own rays. The picture on the screen lights it: a halo on the wall, a pool on the floor, a reflection.
import * as THREE from 'three';
import { SAMPLE } from './world.js';

// lo and hi: the paint, far from the lamp and under it. lamp: x, y, spread. y: height of the floor.
// halo: light from the screen on the walls; mirror: how polished the floor is; air: the picture's colour in the air.
const LOOK = [
  { lo: 0x05040f, hi: 0x2a2168, lamp: [0.6, 0.2, 2.6], y: -1.98, halo: 0.85, mirror: 0.5, air: 0.05, vig: 0.28 }, // home
  { lo: 0x000000, hi: 0x050510, lamp: [0, 0, 3], y: -1.98, halo: 0.6, mirror: 0.4, air: 0.1, vig: 0.2 }, // worlds
  { lo: 0x0a1a9e, hi: 0x3355ff, lamp: [-1.5, 1.6, 4.2], y: -2.0, halo: 0.12, mirror: 0.1, air: 0, vig: 0.16 }, // hear
  { lo: 0xc7c1b3, hi: 0xf1eee6, lamp: [-2, 2.4, 5], y: -2.25, halo: 0.02, mirror: 0.03, air: 0, vig: 0.08 }, // shape
  { lo: 0x031214, hi: 0x0f5a60, lamp: [0.8, 0.6, 3.4], y: -1.98, halo: 0.5, mirror: 0.45, air: 0.03, vig: 0.22 }, // player: painted in the theme's colour
  { lo: 0x010102, hi: 0x07070d, lamp: [0, 1, 4], y: -1.7, halo: 0.5, mirror: 0.6, air: 0.035, vig: 0.2 }, // film
  { lo: 0x180322, hi: 0x7c1470, lamp: [0.4, 0.2, 3], y: -2.7, halo: 0, mirror: 0, air: 0, vig: 0.22 }, // pro
  { lo: 0x070405, hi: 0x1c0d10, lamp: [0, 0, 4], y: -0.125, halo: 0.9, mirror: 0, air: 0.16, vig: 0.3 }, // quiet
];
const N = 14;
const pack = (o) => { const a = new THREE.Color().setHex(o.lo, THREE.LinearSRGBColorSpace), b = new THREE.Color().setHex(o.hi, THREE.LinearSRGBColorSpace); return [a.r, a.g, a.b, b.r, b.g, b.b, ...o.lamp, o.y, o.halo, o.mirror, o.air, o.vig]; };

export function createRoom(world) {
  const packed = LOOK.map(pack), mix = new Array(N).fill(0);
  const u = {
    ...world.uniforms, uLo: { value: new THREE.Vector3() }, uHi: { value: new THREE.Vector3() }, uLamp: { value: new THREE.Vector3() }, uK: { value: new THREE.Vector4() }, uVig: { value: 0.2 },
    uPhone: { value: new THREE.Matrix4() }, uPhoneOn: { value: 1 }, uPanel: { value: new THREE.Matrix4() }, uPanelSize: { value: new THREE.Vector3(0.7, 1.5, 1) }, uFull: { value: 0 }, uAspect: { value: 1 },
    uBall: { value: new THREE.Vector4(0, 0.2, 0, 0) }, uSpots: { value: 0 }, uLit: { value: 0 }, uTime: { value: 0 }, uShift: { value: 0 },
  };
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute([-1, -1, 0, 3, -1, 0, -1, 3, 0], 3));
  const mesh = new THREE.Mesh(geo, new THREE.ShaderMaterial({
    uniforms: u, depthWrite: false, depthTest: false, toneMapped: false,
    vertexShader: /* glsl */`
      varying vec3 vRay; varying vec2 vNdc;
      void main() {
        vNdc = position.xy;
        vec4 v = inverse(projectionMatrix) * vec4(position.xy, 1.0, 1.0);
        vRay = transpose(mat3(viewMatrix)) * (v.xyz / v.w);
        gl_Position = vec4(position.xy, 1.0, 1.0);
      }`,
    fragmentShader: SAMPLE + /* glsl */`
      varying vec3 vRay; varying vec2 vNdc;
      uniform vec3 uLo, uHi, uLamp, uPanelSize; uniform vec4 uK, uBall; uniform mat4 uPhone, uPanel;
      uniform float uVig, uPhoneOn, uFull, uAspect, uSpots, uLit, uTime, uShift;
      const float WALL = -6.5, R = 3.2;
      float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
      float rbox(vec2 p, vec2 h, float r) { vec2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
      vec3 hue(float h) { return 0.55 + 0.45 * cos(6.2831 * (h + vec3(0.0, 0.33, 0.67))); }
      void main() {
        vec3 ro = cameraPosition, rd = normalize(vRay), P, n;
        float F = uK.x, tf = rd.y < -1e-4 ? (F - ro.y) / rd.y : 1e5;
        P = ro + rd * tf; n = vec3(0.0, 1.0, 0.0);
        if (tf > 9e4 || P.z < WALL + R) {
          // the curve between floor and wall, then the wall
          vec2 o = ro.yz - vec2(F + R, WALL + R), d = rd.yz;
          float a = dot(d, d), b = dot(o, d), c = dot(o, o) - R * R, h = max(b * b - a * c, 0.0), t = (-b + sqrt(h)) / a;
          P = ro + rd * t; n = normalize(vec3(0.0, F + R - P.y, WALL + R - P.z));
          if (P.y > F + R) { t = (WALL - ro.z) / rd.z; P = ro + rd * t; n = vec3(0.0, 0.0, 1.0); }
        }
        vec2 l = (P.xy - uLamp.xy) * vec2(0.72, 1.0) / uLamp.z;
        float flat_ = smoothstep(0.2, 1.0, n.y);
        float lit = 1.0 / (1.0 + dot(l, l)) * mix(1.0, 0.55 + 0.25 * smoothstep(-6.0, 2.0, P.z), flat_);
        vec3 c = mix(uLo, uHi, lit);

        // light from the screen
        vec3 q = (uPhone * vec4(P, 1.0)).xyz;
        float wallGlow = exp(-pow(length(P.xy * vec2(0.62, 0.5)) / 1.9, 2.0)) * (1.0 - flat_);
        c += wash(P.xy * vec2(0.13, 0.16) + 0.5) * wallGlow * uK.y * uPhoneOn * 0.8;
        float edge = max(rbox(q.xy, vec2(0.78, 1.65), 0.3), 0.0), down = length(P.xz * vec2(1.0, 0.75));
        float upright = smoothstep(0.35, 0.9, length(vec2(uPhone[1].x, uPhone[1].y))), pool = mix(exp(-edge * 1.15) * 0.85, exp(-down * 0.72) * 0.62, upright);
        c += wash(clamp(q.xy * vec2(0.5, 0.26) + 0.5, 0.05, 0.95)) * pool * flat_ * uK.y * uPhoneOn;
        // where it lies, it shades the floor right beside it
        c *= 1.0 - 0.75 * exp(-edge * 11.0) * flat_ * (1.0 - upright) * uPhoneOn;
        c *= 1.0 - 0.5 * exp(-down * 2.6) * flat_ * upright * uPhoneOn;

        // the bright panel mirrored in the floor, softer with distance
        if (flat_ > 0.4 && uK.z > 0.01) {
          vec3 r = reflect(rd, normalize(n + vec3((hash(gl_FragCoord.xy) - 0.5) * 0.02, 0.0, (hash(gl_FragCoord.yx + 7.0) - 0.5) * 0.03)));
          vec3 o = (uPanel * vec4(P, 1.0)).xyz, d = mat3(uPanel) * r;
          float t = -o.z / d.z;
          if (t > 0.0) {
            vec2 h = o.xy + d.xy * t; float soft = 0.02 + t * 0.09, in_ = 1.0 - smoothstep(-soft, soft, rbox(h, uPanelSize.xy, 0.2));
            vec2 uv = h / uPanelSize.xy * 0.5 + 0.5; float near = exp(-t * 0.55), fres = 0.35 + 0.65 * pow(1.0 - max(-rd.y, 0.0), 3.0);
            vec3 m = mix(wash(uv), picture(clamp(uv, 0.0, 1.0), uPanelSize.x / uPanelSize.y), near * 0.75);
            c += m * in_ * fres * exp(-t * 0.3) * uK.z * uPanelSize.z * flat_;
          }
        }
        // light thrown by the mirror ball
        if (uSpots > 0.01) {
          vec3 d = normalize(P - uBall.xyz); float lat = asin(clamp(d.y, -1.0, 1.0)), row = floor(lat * 4.6), la = (row + 0.5) / 4.6, k = max(3.0, floor(cos(la) * 26.0));
          float lon = (atan(d.x, d.z) + uBall.w + row * 0.37) / 6.28318 * k, id = mod(floor(lon), k);
          vec2 f = vec2((fract(lon) - 0.5) * 6.28318 / k * cos(la), lat - la); float s = hash(vec2(id, row)), on = step(s, mix(0.07, 0.86, uLit));
          float dotty = 1.0 - smoothstep(0.018, 0.05, length(f));
          c += hue(s * 7.0 + row * 0.13) * dotty * on * uSpots * 0.55 * (0.55 + 0.45 * lit);
        }
        c += wash(vNdc * 0.35 + 0.5) * uK.w;
        c *= 1.0 - uVig * smoothstep(0.55, 1.5, length(vNdc * vec2(0.85, 1.0)));
        c = mix(c, picture(vNdc * 0.5 + 0.5, uAspect), uFull);
        c += (hash(gl_FragCoord.xy + fract(uTime) * 61.0) - 0.5) * 0.012;
        gl_FragColor = vec4(c, 1.0);
      }`,
  }));
  mesh.frustumCulled = false; mesh.renderOrder = -10;
  return {
    root: mesh, uniforms: u,
    setProgress(p) {
      const i = Math.min(Math.floor(p), LOOK.length - 1), j = Math.min(i + 1, LOOK.length - 1), f = p - i, e = f * f * (3 - 2 * f);
      for (let k = 0; k < N; k++) mix[k] = packed[i][k] + (packed[j][k] - packed[i][k]) * e;
      u.uLo.value.fromArray(mix, 0); u.uHi.value.fromArray(mix, 3); u.uLamp.value.fromArray(mix, 6); u.uK.value.fromArray(mix, 9); u.uVig.value = mix[13];
    },
    paint(i, lo, hi) { packed[i].splice(0, 6, lo.r, lo.g, lo.b, hi.r, hi.g, hi.b); },
    floor: () => u.uK.value.x,
  };
}
