#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_camera
//#include lib_palette
//#include lib_scene_grade
//#include lib_neon
//#include lib_hollow

#define HOLLOW_MOTES 6

// Hollow Ribs: a flight down the inside of a great breathing ribcage. An oval hull, a rib every unit
// standing out from it, a spine of separate vertebrae along the top, and a heart hanging every four
// units of the way.
//
// The ribcage is the equaliser: each rib down the way lights with its own band. It breathes over two
// bars; the hearts pump and rebound on each kick; marrow sparks rise like embers, faster through a
// build-up, and burst from the hearts on a drop.
// Morph leans the ribs over from hoops into one long spiral. Worst case 90 steps, no noise.

/** How far this section's ribs sweep, set in main. */
float gRibsSweep;

float ribsLean(vec3 p, float th, float upness) {
    return p.z + 2.0 * gHollowForm * th / HOLLOW_TAU + gRibsSweep * upness;
}

vec2 hollowMap(vec3 p) {
    gHollowMat = 0.0;
    vec2 o = p.xy * vec2(0.8, 1.0);
    float r = length(o);
    float th = (abs(o.y) + abs(o.x) > 0.0 ? atan(o.y, o.x) : 0.0);
    float breath = 0.11 * gDrive * sin(3.14159265 * gBars + 0.39269908 * p.z);
    float hull = 1.7 + breath - r;
    float lean = ribsLean(p, th, o.y / max(r, 1.0e-3));
    float z = lean - floor(lean + 0.5);
    float rib = length(vec2(r - 1.55 - breath, z * 1.2)) - (0.12 + 0.12 * gHollowForm);
    float v = fract(p.z * 2.0) - 0.5;
    float spine = length(vec3(o.x, o.y - 1.45 - breath, v * 0.5)) - 0.22 + 0.05 * abs(v);
    float d = hollowSmin(hull, hollowSmin(rib, spine, 0.2), 0.25);
    vec2 m = vec2(d, 5.0 * th / HOLLOW_TAU * 4.0 + 0.5);
    // The heart: two chambers and two vessels up to the spine, below and beside the way.
    float k = floor(p.z * 0.25);
    vec3 c = vec3(p.x - (mod(k, 2.0) < 0.5 ? 0.55 : -0.55), p.y + 0.7, p.z - 4.0 * k - 2.0);
    float pump = 1.15 + 0.3 * gKickBounce + 0.1 * gThump;
    float bound = length(c) - 0.8;
    if (bound < 0.1) {
        vec3 s = c / pump;
        float a = length(s - vec3(-0.12, 0.05, 0.0)) - 0.25;
        float b = length(s - vec3(0.13, 0.12, 0.0)) - 0.2;
        float tip = hollowCapsule(s, vec3(-0.08, 0.0, 0.0), vec3(0.06, -0.32, 0.0), 0.07);
        float heart = hollowSmin(hollowSmin(a, b, 0.12), tip, 0.2);
        heart = min(heart, hollowCapsule(s, vec3(0.1, 0.2, 0.0), vec3(0.4, 0.55, 0.2), 0.055));
        hollowAdd(m, heart * pump * 0.9, 7.0 * s.y + 3.0 * sin(5.0 * s.x), 1.0);
    } else {
        m.x = min(m.x, bound + 0.1);
    }
    return m;
}

void hollowSkin(inout vec3 col, vec3 q, vec2 m, float mat, float hue, float ndv, float occ) {
    if (mat > 0.5) {
        vec3 blood = hollowCol(gHollowTone + 0.02) * vec3(1.5, 0.4, 0.45);
        col *= vec3(1.0, 0.3, 0.35);
        col += blood * (0.12 + 0.45 * gKick + 0.25 * gThump) * (0.5 + ndv);
        return;
    }
    vec2 o = q.xy * vec2(0.8, 1.0);
    float th = atan(o.y, o.x);
    float lean = ribsLean(q, th, sin(th));
    float k = floor(lean + 0.5);
    float z = lean - k;
    float onRib = max(1.0 - 4.0 * abs(z), 0.0) * smoothstep(1.2, 1.35, length(o));
    float band = mod(k, 16.0);
    float level = clamp(sndEq((band + 0.5) / 16.0) * 0.75 * gDrive, 0.0, 1.0);
    // Each rib fills from the breastbone toward the spine as its band rises.
    float up = abs(atan(o.x, -o.y)) / 3.14159265;
    float fill = 1.0 - smoothstep(level - 0.08, level + 0.02, up);
    col += hollowCol(gHollowTone + band / 16.0) * onRib * fill * level * 1.3 * (0.4 + 0.6 * occ);
}

void hollowMote(float i, out vec3 pos, out vec3 tail, out float r, out vec3 col) {
    float h = hollowHash(i + 41.0);
    float rise = fract(h * 7.0 + hollowPhase(420.0 + 30.0 * floor(h * 4.0)) + 0.25 * gBuild);
    float z = mod(floor(i / 2.0) * 4.0 + 2.0 + 1.6 * (hollowHash(i) - 0.5) - gEye.z, 16.0);
    float side = mod(floor(i / 2.0), 2.0) < 0.5 ? 0.55 : -0.55;
    // Embers leaving the heart: up with buoyancy, thrown outward by a drop.
    float spread = 0.15 + 0.5 * rise + 0.9 * gDrop;
    pos = vec3(side + spread * sin(9.0 * h + 5.0 * rise), -0.8 + 1.9 * rise * rise + 0.5 * gDrop * rise, z + spread * cos(13.0 * h));
    tail = vec3(0.0, 1.5 * rise, 0.0);
    r = (0.022 + 0.02 * h) * (1.0 - rise * 0.6) * (1.0 + gKick);
    col = hollowCol(gHollowTone + 0.1 + 0.3 * h) * (0.8 + 1.2 * gDrive) * (1.0 - rise);
}

vec3 hollowBack(vec3 rd) {
    float c = max(rd.z, 0.0);
    // Two pale lungs of light, one each side of the spine, filling with the breath.
    vec2 a = vec2(abs(rd.x) - 0.13, rd.y * 0.7);
    float lung = exp(-90.0 * dot(a, a) * (1.2 - 0.4 * sin(3.14159265 * gBars))) * step(0.0, rd.z);
    return hollowCol(gHollowTone + 0.55) * (lung * 0.3 + pow(c, 8.0) * 0.04);
}

//#include lib_hollow_march

void main() {
    vec2 uv = view();
    hollowSetup();
    gRibsSweep = 0.35 * (hollowSection(4.0) - 0.5) * gSecGrow;
    gHollowTone += 1.55;
    gHollowStride = 0.86;
    vec3 ro;
    vec3 rd;
    hollowView(uv, ro, rd);
    fragColor = hollowFinish(hollowTrace(ro, rd), 1.0);
}
