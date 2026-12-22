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

// Hollow Cave: a flight through a flooded cave system. Level strata in the rock, stalactites and
// stalagmites, a black river along the floor, crystals, glowworms, and daylight far ahead.
//
// Each kick drops rings on the river; water drips from the roof on the beat and falls under gravity;
// the crystals grow section by section and ring with the chroma; the glowworms are the twelve notes;
// the river rises through a build-up and the drop throws spray.
// Morph moves the rock. Worst case 90 steps, no noise.

float caveWater() {
    return -0.82 + 0.3 * gBuild;
}

vec2 hollowMap(vec3 p) {
    gHollowMat = 0.0;
    float r = length(p.xy);
    vec3 q = p * 0.7853982;
    float rock = dot(sin(q), cos(q.yzx)) + mix(-0.5, 0.7, gHollowForm) + 0.35 * sin(q.z * 0.5 + 2.0 * q.y);
    float chamber = rock / 1.25;
    float way = 0.88 + 0.2 * sin(q.z + 1.0) - r;
    float d = -hollowSmin(-chamber, -way, 0.5);
    vec2 m = vec2(d, 4.5 * p.y + 0.8 * sin(q.x * 2.0 + q.z) + 0.5 * rock);
    // Dripstone: one spike from the roof and one from the floor in every two units, off to the sides.
    float k = floor(p.z * 0.5);
    float z = p.z - 2.0 * k - 1.0;
    // Everything below stands within 0.6 of its station: between stations the march is just held to the way in.
    float away = abs(z) - 0.55;
    if (away > 0.1) {
        m.x = min(m.x, away);
    } else {
        float h = hollowHash(mod(k, 8.0) + 1.0);
        float side = h < 0.5 ? -1.0 : 1.0;
        vec2 c = vec2(p.x - side * (0.45 + 0.3 * h), z);
        float near = max(abs(c.x), abs(c.y)) - 0.17;
        if (near < 0.12) {
            float drop = 1.35 - p.y;
            float spike = max(length(c) - 0.14 * clamp(1.0 - drop, 0.0, 1.0) - 0.012, max(0.3 + 0.35 * h - p.y, p.y - 1.6)) * 0.85;
            hollowAdd(m, spike, 9.0 * p.y, 0.0);
        } else {
            m.x = min(m.x, near);
        }
        // Crystals: a cluster of leaning prisms on the other side, grown by the section.
        vec3 g = vec3(p.x + side * 0.85, p.y - caveWater(), z);
        float bound = length(g) - 0.85;
        if (bound < 0.15) {
            float size = (0.25 + 0.45 * hollowSection(mod(k, 8.0))) * (0.35 + 0.65 * gSecGrow);
            vec3 a = vec3(abs(g.x) - 0.04, g.y, abs(g.z) - 0.04);
            float gem = min(hollowCapsule(g, vec3(0.0), vec3(0.1 * side, size, 0.0), 0.075),
                hollowCapsule(a, vec3(0.0), vec3(0.5, 0.65, 0.45) * size, 0.055));
            hollowAdd(m, gem, 0.5, 1.0);
        } else {
            m.x = min(m.x, bound);
        }
    }
    hollowAdd(m, (p.y - caveWater()) * 1.15, 0.5, 2.0);
    return m;
}

void hollowSkin(inout vec3 col, vec3 q, vec2 m, float mat, float hue, float ndv, float occ) {
    float k = floor(q.z * 0.5);
    if (mat > 1.5) {
        // The river: rings from a new point each cell, spreading with the kick, over a slow ripple.
        float h = hollowHash(mod(k, 8.0) + 31.0);
        float rr = length(vec2(q.x - (h - 0.5), q.z - 2.0 * k - 1.0));
        float front = 1.3 * (1.0 - gKick);
        float ring = max(1.0 - 9.0 * abs(rr - front), 0.0) + 0.6 * max(1.0 - 11.0 * abs(rr - front * 0.6), 0.0);
        float swell = sin(9.0 * q.z + 5.0 * sin(2.0 * q.x) - HOLLOW_TAU * hollowPhase(2100.0));
        float glint = smoothstep(0.86, 1.0, swell);
        // Black water: the rock's lamp and rim mostly taken off it, so it reads as depth with light on it.
        col *= 0.22;
        col += hollowCol(hue + 0.55) * (ring * gKick * 1.3 + glint * (0.12 + 0.4 * gHat) + 0.04);
        return;
    }
    if (mat > 0.5) {
        vec3 note = hollowNote(mod(k, 8.0) * 7.0 + SND_KEY_ROOT);
        col += note * (0.35 + 0.9 * (1.0 - ndv)) * (0.6 + 0.4 * gSecGrow);
        return;
    }
}

void hollowMote(float i, out vec3 pos, out vec3 tail, out float r, out vec3 col) {
    float h = hollowHash(i + 5.0);
    tail = vec3(0.0);
    if (i < 3.0) {
        // Drips: each lets go on its own beat of four, hangs, then falls as t squared.
        float z = mod(floor(h * 8.0) * 2.0 + 1.0 - gEye.z, 16.0);
        float t = fract(gBeats * 0.25 + hollowHash(i + 9.0));
        float fall = 1.2 - 4.5 * t * t;
        float x = (hollowHash(i + 13.0) - 0.5) * 1.4;
        float floorY = caveWater();
        if (fall > floorY) {
            pos = vec3(x, fall, z);
            tail = vec3(0.0, 3.0 * t, 0.0);
            r = 0.028;
        } else {
            // Splash: a short arc off the water.
            float u = clamp((floorY - fall) * 0.8, 0.0, 1.0);
            pos = vec3(x + 0.3 * u * (h - 0.5), floorY + (0.2 + 0.5 * gDrop) * 4.0 * u * (1.0 - u), z);
            r = 0.03 * (1.0 - u);
        }
        col = hollowCol(gHollowTone + 0.5) * 1.1 * gDrive + 0.15;
        return;
    }
    // Glowworms: three of them, one note each.
    float pc = mod((i - 3.0) * 5.0, 12.0);
    float z = mod(h * 16.0 - gEye.z, 16.0);
    float a = HOLLOW_TAU * (hollowHash(i) + hollowPhase(150.0 + 7.0 * i));
    pos = vec3(0.8 * cos(a) + 0.3 * gPan, 0.35 + 0.45 * sin(2.0 * a + i), z + 0.3 * sin(a * 3.0));
    pos.xy *= 1.0 + 0.4 * gWidth + 0.8 * gDrop;
    r = 0.03 + 0.05 * sndChroma(pc) * gDrive;
    col = hollowNote(pc) * 1.6;
}

vec3 hollowBack(vec3 rd) {
    float c = max(rd.z, 0.0);
    float shaft = 0.7 + 0.3 * sin(14.0 * atan(rd.y, rd.x) + 2.0 * hollowPhrase(3.0) * HOLLOW_TAU);
    vec3 sky = hollowCol(gHollowTone + SND_KEY_HUE);
    return sky * (pow(c, 24.0) * 0.45 + pow(c, 6.0) * shaft * shaft * 0.07) * (1.0 + 0.6 * gBuild);
}

//#include lib_hollow_march

void main() {
    vec2 uv = view();
    hollowSetup();
    gHollowTone += 0.62;
    gHollowBore = 0.25;
    gHollowStride = 0.82;
    gHollowFar *= 0.9;
    vec3 ro;
    vec3 rd;
    hollowView(uv, ro, rd);
    fragColor = hollowFinish(hollowTrace(ro, rd), 1.0);
}
