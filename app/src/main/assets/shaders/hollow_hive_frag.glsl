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

#define HOLLOW_MOTES 7

// Hollow Hive: a flight through a comb city: round chambers joined by narrow gates, their walls
// covered in hexagonal cells, honey gathered in some, bees working everywhere and a queen's glow deep
// inside.
//
// Every cell belongs to a note and fills with light when it sounds; the comb breathes on the kick; the
// bees fly figure eights that quicken into a tight ball through a build-up and explode on a drop;
// honey drops stretch and fall on the beat.
// Morph opens the gates until the chambers run into one pipe. Worst case 90 steps, no noise.

/** The hex cell at a point of the wall: xy the offset from its middle, zw its id. */
vec4 hiveCell(vec3 p) {
    float th = (abs(p.y) + abs(p.x) > 0.0 ? atan(p.y, p.x) : 0.0);
    // 14 cells round, rows of 0.4 along the way (40 to a world period).
    vec2 g = vec2(th * 14.0 / HOLLOW_TAU, p.z * 2.5);
    vec2 s = vec2(1.0, 1.7320508);
    g.y *= 1.0;
    vec4 c = floor(vec4(g, g - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
    vec4 h = vec4(g - c.xy * s, g - (c.zw + 0.5) * s);
    return dot(h.xy, h.xy) < dot(h.zw, h.zw) ? vec4(h.xy, mod(c.x, 14.0), c.y) : vec4(h.zw, mod(c.z + 0.5, 14.0), c.w + 0.5);
}

/** 0 at a cell's middle, 0.5 on its rim. */
float hiveHex(vec2 h) {
    h = abs(h);
    return max(h.x, dot(h, vec2(0.5, 0.8660254)));
}

vec2 hollowMap(vec3 p) {
    gHollowMat = 0.0;
    float r = length(p.xy);
    float z = p.z - 4.0 * floor(p.z * 0.25 + 0.5);
    float room = 1.75 - length(vec3(p.xy, z * 0.95));
    float gate = mix(0.7, 1.7, gHollowForm) + 0.12 * gKick - 0.1 * gBuild - r;
    float d = -hollowSmin(-room, -gate, 0.45);
    float hex = hiveHex(hiveCell(p).xy);
    // Walls stand up between cells: the comb.
    float comb = smoothstep(0.28, 0.5, hex);
    return vec2((d - (0.09 + 0.05 * gKickBounce) * comb) * 0.8, 1.45 - 1.9 * hex);
}

void hollowSkin(inout vec3 col, vec3 q, vec2 m, float mat, float hue, float ndv, float occ) {
    vec4 cell = hiveCell(q);
    float hex = hiveHex(cell.xy);
    float inside = 1.0 - smoothstep(0.3, 0.42, hex);
    float h = hollowHash(cell.z * 13.0 + mod(cell.w * 2.0, 80.0) + 1.0);
    float pc = floor(h * 12.0);
    float held = step(0.55, hollowHash(h * 91.0 + mod(gPhraseN, 64.0)));
    // The honey lies in the lower part of a cell, level, and sloshes on the kick.
    float level = -0.05 + 0.35 * sndChroma(pc) * gDrive + 0.08 * gKickBounce;
    float honey = 1.0 - smoothstep(level - 0.03, level + 0.03, cell.y);
    col += hollowNote(pc) * inside * honey * (0.25 + 0.6 * held) * (0.6 + 0.4 * ndv);
    col += hollowCol(hue + 0.15) * inside * inside * (0.05 + 0.5 * gHat * step(0.8, h));
}

void hollowMote(float i, out vec3 pos, out vec3 tail, out float r, out vec3 col) {
    float h = hollowHash(i + 23.0);
    if (i < 5.0) {
        float a = HOLLOW_TAU * (h + hollowPhase(700.0 + 60.0 * floor(h * 5.0))) + 3.0 * gBuild;
        float z = mod(floor(i * 0.5) * 4.0 - gEye.z, 16.0) + 0.5;
        float wide = (0.55 + 0.6 * h) * (1.0 - 0.6 * gBuild) + 1.0 * gDrop;
        pos = vec3(wide * sin(a) + 0.25 * gPan, wide * 0.6 * sin(2.0 * a + h * 6.0) + 0.1 * sin(23.0 * a), z + wide * cos(a));
        tail = normalize(vec3(cos(a), 1.2 * cos(2.0 * a + h * 6.0), -sin(a))) * 1.6;
        // Wings: the size trembles, faster on the hats.
        r = 0.04 + 0.012 * sin(HOLLOW_TAU * hollowPhase(40000.0) + i) + 0.02 * gHat;
        col = mix(vec3(1.3, 0.85, 0.2), hollowCol(gHollowTone + 0.1 * h), 0.4) * 0.9;
        return;
    }
    // Honey: a drop swells at the roof, stretches, falls.
    float t = fract(gBeats * 0.25 + h);
    float z = mod(floor(h * 4.0) * 4.0 - gEye.z, 16.0) + 0.3;
    float fall = max(t - 0.45, 0.0);
    pos = vec3((h - 0.5) * 1.6, 1.3 - 0.12 * smoothstep(0.0, 0.45, t) - 9.0 * fall * fall, z);
    tail = vec3(0.0, 0.8 + 8.0 * fall, 0.0);
    r = 0.028 + 0.03 * smoothstep(0.0, 0.45, t);
    col = vec3(1.2, 0.7, 0.15) * 0.8;
}

vec3 hollowBack(vec3 rd) {
    float c = max(rd.z, 0.0);
    float queen = pow(c, 40.0) * (0.35 + 0.3 * gThump + 0.3 * gBuild);
    return mix(vec3(1.2, 0.75, 0.2), hollowCol(gHollowTone + SND_KEY_HUE), 0.4) * (queen + pow(c, 5.0) * 0.05);
}

//#include lib_hollow_march

void main() {
    vec2 uv = view();
    hollowSetup();
    gHollowTone += 1.25;
    gHollowStride = 0.84;
    vec3 ro;
    vec3 rd;
    hollowView(uv, ro, rd);
    fragColor = hollowFinish(hollowTrace(ro, rd), 1.0);
}
