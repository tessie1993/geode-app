#version 300 es
// Dark stone in flat facets: one key light, one rim light from behind on the other side, both in the palette's
// colours and fixed to the eye, so the shape reads from every side. What is pushed out glows by its level.
precision highp float;
in vec3 vView;
in vec2 vFacet;
in vec3 vHeat;
flat in float vTone;
flat in vec3 vKey;
flat in vec3 vRim;
flat in vec3 vGlow;
uniform float uGlow;
out vec4 fragColor;
const vec3 KEY_DIR = vec3(-0.6963, 0.5669, -0.4401);
const vec3 RIM_DIR = vec3(0.7848, 0.1962, 0.5880);
void main() {
    // The triangle's own normal, from how the point moves across the screen: flat by construction.
    vec3 n = normalize(cross(dFdx(vView), dFdy(vView)));
    vec3 eye = normalize(vView);
    if (dot(n, eye) > 0.0) n = -n;
    float grey = dot(vKey, vec3(0.30, 0.59, 0.11));
    vec3 key = mix(vec3(grey), vKey, 0.48) * 1.05 + 0.10;
    float lit = max(dot(n, KEY_DIR), 0.0);
    float back = max(dot(n, RIM_DIR), 0.0);
    float open = vHeat.z * vHeat.z;
    float tone = 0.80 + 0.32 * vTone;
    float graze = 1.0 + dot(n, eye);
    float shine = max(dot(reflect(eye, n), KEY_DIR), 0.0);
    shine *= shine;
    shine *= shine;
    shine *= shine;
    vec3 col = key * (0.030 + 0.95 * lit * lit + 0.06 * lit) * tone * (0.25 + 0.75 * open);
    col += vRim * (1.15 * back * tone + 0.035 + 0.22 * graze * graze * graze) * (0.35 + 0.65 * open);
    col += key * shine * 0.22;
    // The large facets' edges, a hair lighter than the stone, brighter where the region is awake.
    float edge = min(min(vFacet.x, vFacet.y), 1.0 - vFacet.x - vFacet.y);
    float line = 1.0 - smoothstep(0.0, 1.3 * fwidth(edge), edge);
    float heat = clamp(vHeat.x, 0.0, 1.5);
    col += key * line * 0.035;
    col += vGlow * uGlow * (0.22 * heat + 0.95 * heat * heat + 0.06 * vHeat.y + 0.22 * line * vHeat.y);
    fragColor = vec4(col, 1.0);
}
