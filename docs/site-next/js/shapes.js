// Shapes and the satin finish that all the hardware is made of.
import * as THREE from 'three';

// Outline of a rounded rectangle whose corners ease into the sides (no visible seam in reflections).
export function outline(w, h, r, seg = 18, ease = 2.5) {
  const pts = [], hx = w / 2, hy = h / 2, R = Math.min(r * 1.28, hx, hy);
  const corners = [[1, 1, 0], [-1, 1, 1], [-1, -1, 2], [1, -1, 3]];
  for (const [sx, sy, q] of corners) {
    for (let i = 0; i <= seg; i++) {
      const a = (i / seg) * Math.PI / 2 + q * Math.PI / 2;
      const c = Math.cos(a), s = Math.sin(a);
      const x = Math.sign(c) * Math.abs(c) ** (2 / ease), y = Math.sign(s) * Math.abs(s) ** (2 / ease);
      const nx = Math.sign(c) * Math.abs(c) ** (2 - 2 / ease), ny = Math.sign(s) * Math.abs(s) ** (2 - 2 / ease);
      const l = Math.hypot(nx, ny) || 1;
      pts.push({ x: sx * (hx - R) + x * R, y: sy * (hy - R) + y * R, nx: nx / l, ny: ny / l });
    }
  }
  return pts;
}
// A solid with that outline. ef and eb round its front and back edges; dish hollows nothing, it only domes the front.
export function slab({ w, h, d, r, ef = 0.03, eb = ef, seg = 18, es = 7, z = 0, ease = 2.5, caps = 3 }) {
  const o = outline(w, h, r, seg, ease), n = o.length;
  const rows = [];
  for (let i = 0; i <= es; i++) { const a = (i / es) * Math.PI / 2; rows.push({ inset: ef * (1 - Math.sin(a)), z: d / 2 - ef * (1 - Math.cos(a)), nr: Math.sin(a), nz: Math.cos(a) }); }
  for (let i = 0; i <= es; i++) { const a = (i / es) * Math.PI / 2; rows.push({ inset: eb * (1 - Math.cos(a)), z: -d / 2 + eb * (1 - Math.sin(a)), nr: Math.cos(a), nz: -Math.sin(a) }); }
  const pos = [], nor = [], uv = [], idx = [];
  const put = (x, y, zz, a, b, c) => { pos.push(x, y, zz + z); nor.push(a, b, c); uv.push(x / w + 0.5, y / h + 0.5); return pos.length / 3 - 1; };
  for (const row of rows) for (let k = 0; k <= n; k++) {
    const p = o[k % n];
    put(p.x - p.nx * row.inset, p.y - p.ny * row.inset, row.z, p.nx * row.nr, p.ny * row.nr, row.nz);
  }
  const W = n + 1;
  for (let i = 0; i < rows.length - 1; i++) for (let k = 0; k < n; k++) {
    const a = i * W + k, b = a + 1, c = a + W, e = c + 1;
    idx.push(a, c, b, b, c, e);
  }
  if (caps & 1) { const c = put(0, 0, d / 2, 0, 0, 1), s = pos.length / 3; for (let k = 0; k <= n; k++) { const p = o[k % n]; put(p.x - p.nx * ef, p.y - p.ny * ef, d / 2, 0, 0, 1); } for (let k = 0; k < n; k++) idx.push(c, s + k, s + k + 1); }
  if (caps & 2) { const c = put(0, 0, -d / 2, 0, 0, -1), s = pos.length / 3; for (let k = 0; k <= n; k++) { const p = o[k % n]; put(p.x - p.nx * eb, p.y - p.ny * eb, -d / 2, 0, 0, -1); } for (let k = 0; k < n; k++) idx.push(c, s + k + 1, s + k); }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3));
  g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  g.setIndex(idx);
  return g;
}
// Bead-blasted satin: very fine roughness variation, so highlights break up like real anodising.
export function satin(o) {
  const m = new THREE.MeshPhysicalMaterial({ roughness: 0.42, metalness: 0.35, ...o });
  m.onBeforeCompile = (s) => {
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vObj;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvObj = position;');
    s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>
      varying vec3 vObj;
      float gh(vec3 p){ p = fract(p * vec3(443.897, 441.423, 437.195)); p += dot(p, p.yzx + 19.19); return fract((p.x + p.y) * p.z); }`)
      .replace('#include <roughnessmap_fragment>', `#include <roughnessmap_fragment>
      { float px = length(fwidth(vObj)); float g = gh(floor(vObj * 260.0)); roughnessFactor *= 1.0 + (g - 0.5) * 0.5 * (1.0 - smoothstep(0.003, 0.012, px)); }`);
  };
  m.customProgramCacheKey = () => 'satin';
  return m;
}
