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

// Hollow Roots: a night flight through a burrow that roots have grown across. Four roots wind round
// the way, glowing mushrooms crowd the floor, spores drift up from them and a low moon hangs where the
// burrow opens.
//
// Mushrooms squash and spring on the kick, one after another down the way; each beat one puffs its
// spores, which shoot up, slow and drift; the sap in the roots rises with the low and middle spectrum;
// mycelium sparks on the hats; new mushrooms grow with each section.
// Morph grows the roots from threads to trunks. Worst case 90 steps, no noise.

vec3 shroomAt(float k) {
    float h = hollowHash(mod(k, 8.0) + 12.0);
    return vec3((h - 0.5) * 2.2, -1.75, 2.0 * k + 1.0);
}

vec2 hollowMap(vec3 p) {
    gHollowMat = 0.0;
    float r = length(p.xy);
    float th = (abs(p.y) + abs(p.x) > 0.0 ? atan(p.y, p.x) : 0.0);
    float d = 2.3 + 0.25 * sin(3.0 * th + 0.7853982 * p.z) - r;
    for (int i = 0; i < 4; i++) {
        float f = float(i);
        float zc = 0.3926991 * p.z * float(1 + i / 2) + 1.7 * f;
        vec2 c = (0.9 + 0.22 * f) * vec2(cos(zc + 1.57 * f), sin(zc * (1.0 + mod(f, 2.0)) + 2.5 * f));
        float thick = (0.08 + 0.26 * gHollowForm) * (1.0 + 0.4 * sin(1.5707963 * p.z + 2.0 * f));
        // Roots keep clear of the way.
        c *= max(1.0, (0.5 + thick) / max(length(c), 1.0e-3));
        d = hollowSmin(d, length(p.xy - c) * 0.75 - thick, 0.35);
    }
    vec2 m = vec2(d, 2.5 * p.z + 1.5 * sin(2.0 * th) + 0.5);
    if (p.y < -0.45) {
        float k = floor(p.z * 0.5);
        vec3 b = p - shroomAt(k);
        float hop = gKickBounce * (mod(k, 2.0) < 0.5 ? 1.0 : -0.6);
        float grow = 0.6 + 0.6 * hollowSection(mod(k, 8.0)) * gSecGrow;
        float tall = (0.75 + 0.2 * hop) * grow;
        float wide = (0.34 - 0.07 * hop) * grow;
        float bound = length(b - vec3(0.0, 0.5, 0.0)) - 1.0;
        if (bound < 0.1) {
            float stem = hollowCapsule(b, vec3(0.0), vec3(0.0, tall, 0.0), 0.07 * grow);
            vec3 cap = b - vec3(0.0, tall, 0.0);
            float dome = (length(cap * vec3(1.0, 1.9, 1.0)) - wide) * 0.52;
            dome = max(dome, -cap.y - 0.02);
            hollowAdd(m, stem, 12.0 * b.y, 1.0);
            hollowAdd(m, dome, 0.5, 2.0);
        } else {
            m.x = min(m.x, bound + 0.1);
        }
    }
    return m;
}

void hollowSkin(inout vec3 col, vec3 q, vec2 m, float mat, float hue, float ndv, float occ) {
    float k = floor(q.z * 0.5);
    if (mat > 0.5) {
        vec3 glow = hollowNote(mod(k, 8.0) * 5.0 + SND_KEY_ROOT);
        if (mat > 1.5) {
            float spots = step(0.55, sin(19.0 * q.x) * sin(19.0 * q.z) + 0.35);
            col += glow * (0.45 + 0.6 * ndv) + hollowCol(hue + 0.5) * spots * (0.15 + 0.5 * gKick);
            return;
        }
        col += glow * 0.3;
        return;
    }
    // Sap: light climbing along the burrow, as high as the spectrum at that depth.
    float x = fract(q.z * 0.125);
    float level = clamp(sndSpectrum(0.08 + 0.5 * x) * 1.3 * gDrive, 0.0, 1.0);
    float sap = max(1.0 - 4.0 * abs(fract(q.z * 1.5 - gBars * 2.0) - 0.5), 0.0);
    col += hollowCol(hue + 0.75) * hollowCut(m.y) * sap * level * 1.2;
    vec3 cell = floor(q * 6.0);
    float tw = hollowHash(dot(cell, vec3(1.0, 57.0, 113.0)) + mod(SND_ONSET_COUNT, 16.0) * 3.0);
    float spark = max(1.0 - 2.4 * length(fract(q * 6.0) - 0.5), 0.0);
    col += hollowCol(hue + 0.2) * step(0.93, tw) * spark * gHat * 1.6;
}

void hollowMote(float i, out vec3 pos, out vec3 tail, out float r, out vec3 col) {
    // Spores: two puffs from mushrooms down the way, the newest every beat.
    float puff = mod(i, 2.0);
    float beat = floor(gBeats * 0.5 + puff * 0.5);
    float age = fract(gBeats * 0.5 + puff * 0.5);
    float k = floor(gEye.z * 0.5) + 1.0 + mod(beat * 3.0 + puff, 3.0);
    vec3 src = shroomAt(k);
    float h = hollowHash(i + beat * 17.0);
    float a = HOLLOW_TAU * hollowHash(i * 3.7 + beat);
    // Thrown up, braked by the air, then hanging: 1 - exp.
    float go = 1.0 - exp(-4.0 * age);
    float reach = (0.35 + 0.4 * h) * (1.0 + 0.8 * gDrop);
    pos = src + vec3(cos(a) * reach * go, 0.9 + (0.5 + h) * go + 0.35 * age, sin(a) * reach * go);
    pos.x += 0.2 * gPan * age;
    pos.z -= gEye.z;
    tail = vec3(cos(a), 2.0, sin(a)) * (1.0 - go);
    r = (0.018 + 0.022 * h) * (1.0 - age * age) * (0.3 + 0.7 * gDrive);
    col = hollowCol(gHollowTone + 0.35 + 0.2 * h) * 1.8;
}

vec3 hollowBack(vec3 rd) {
    vec2 m = rd.xy - vec2(0.05, 0.04 + 0.04 * hollowPhrase(8.0));
    float moon = smoothstep(0.075, 0.055, length(m)) * step(0.0, rd.z);
    float halo = pow(max(rd.z, 0.0), 14.0);
    return hollowCol(gHollowTone + 0.45) * (moon * (0.5 - 0.25 * smoothstep(0.02, 0.05, length(m - vec2(0.02, 0.015)))) + halo * (0.09 + 0.08 * gBuild));
}

//#include lib_hollow_march

void main() {
    vec2 uv = view();
    hollowSetup();
    gHollowTone += 0.2;
    gHollowStride = 0.5 * clamp(67.2 / HOLLOW_STEPS, 1.0, 2.0);
    vec3 ro;
    vec3 rd;
    hollowView(uv, ro, rd);
    fragColor = hollowFinish(hollowTrace(ro, rd), 1.1);
}
