#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp int;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_camera
//#include lib_palette
//#include lib_scene_grade
//#include lib_neon

// Mandala Dome: the Sri Yantra built as a stepped dome, with a whole one again in every small triangle of it.
//
// Fractal family: nine triangles, four pointing up and five down, cut one another into forty-three small ones. Each of the nine
// is a slab, and where they overlap they lie on top of one another, so the drawing piles itself up into a dome of terraces. Two
// rings of lotus petals stand round it. In every small triangle sits the same dome, small, and the one in the middle holds the
// next in the same way without end. The sky is the same drawing from inside, far larger, turning the other way.
//
// Music: each of the nine triangles is a note of the scale and rises and lights its rim while that note sounds; the bass swells
// the whole dome; the kick is a ring of light that runs down the terraces from the point in the middle to the petals; the snare
// gives the triangles a turn against one another; the mids open the petals; the highs sharpen the rims. Each bar of the build
// raises the terraces; at the drop we dive through the middle into the next plan, which sinks to a bowl while the same drawing
// comes down over us as a vault, turned the other way, both wound into curved blades, with rings of petals between them.
//
// Morph turns the triangles, Formula bevels the terraces, Warp bends the plan, Turbulence makes it swim, Spawn opens the petals,
// Fractal the small domes, Front layer the height, Back layer the light of the sky.
// The knobs: 0 PULSE how strongly the notes lift and light it; 1 TEXTURE the small domes and engraving; 2 FLOW how the eye
// circles; 3 TONE the hues; 4 BUILD how high it stands; 5 SPACE from near the middle to far off.
//
// Cost: one march over a height field of at most three nested plans. Own code; the plan after the old construction on forty-eight
// parts of the upright.

#define MD_TAU 6.2831853
#define MD_INKS 12
#define MD_STEPS 88

// Base height, tip height, and the outward normal of the right-hand side.
const vec4 TRI[9] = vec4[9](
    vec4( 0.7500, -0.1250, 0.83406, -0.55168), vec4( 0.5000, -0.7500, 0.86603, -0.50000), vec4( 0.2917, -1.0000, 0.80365, -0.59511),
    vec4( 0.1667, -0.5000, 0.89693, -0.44217), vec4( 0.0417, -0.2500, 0.75957, -0.65042), vec4(-0.1250,  0.5000, 0.88388,  0.46771),
    vec4(-0.2500,  1.0000, 0.79057,  0.61237), vec4(-0.5000,  0.7500, 0.86603,  0.50000), vec4(-0.7500,  0.2917, 0.87414,  0.48567));
// The small triangles of the right-hand half: middle, inner radius, and which way they point.
const vec4 CELL[23] = vec4[23](
    vec4(0.397, -0.644, 0.106, 1.0), vec4(0.758, -0.147, 0.102, 1.0), vec4(0.755, 0.191, 0.101, -1.0), vec4(0.395, 0.651, 0.099, -1.0),
    vec4(0.558, -0.405, 0.094, 1.0), vec4(0.446, 0.202, 0.089, -1.0), vec4(0.568, 0.411, 0.089, -1.0), vec4(0.294, -0.414, 0.086, 1.0),
    vec4(0.442, -0.170, 0.077, 1.0), vec4(0.274, 0.425, 0.075, -1.0), vec4(0.000, -0.350, 0.066, -1.0), vec4(0.000, 0.563, 0.062, 1.0),
    vec4(0.000, -0.562, 0.061, -1.0), vec4(0.210, -0.196, 0.053, 1.0), vec4(0.000, 0.383, 0.049, 1.0), vec4(0.188, 0.244, 0.047, -1.0),
    vec4(0.253, 0.121, 0.046, -1.0), vec4(0.257, -0.080, 0.044, 1.0), vec4(0.000, 0.207, 0.040, 1.0), vec4(0.000, -0.166, 0.039, -1.0),
    vec4(0.128, 0.132, 0.035, -1.0), vec4(0.188, 0.013, 0.028, -1.0), vec4(0.168, -0.096, 0.027, 1.0));
const vec2 MID = vec2(0.0, -0.0172);
const float NEXT = 0.0350;          // the dome in the middle, against this one
const float RIM = 1.68;             // where a plan ends

vec3 gInk[MD_INKS + 1];
vec2 gTurn[9];
float gUp[9];
float gTop, gAmp, gBevel, gOpen, gSmall, gTone, gWhirl, gSize, gLine = 0.0045, gFoot, gWall, gRings, gGold;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** How far outside triangle i the point q (from the middle of the plan) is. */
float side(int i, vec2 q) {
    vec2 r = gTurn[i];
    q = vec2(r.x * q.x - r.y * q.y, r.y * q.x + r.x * q.y) + MID;
    vec4 t = TRI[i];
    return max((t.x > t.y ? 1.0 : -1.0) * (q.y - t.x), t.z * abs(q.x) + t.w * (q.y - t.y));
}

/** One lotus ring of n petals between radii a and b: its height. */
float lotus(float r, float an, float n, float a, float b) {
    float u = (r - a) / (b - a);
    if (u < 0.0 || u > 1.0) return 0.0;
    float f = abs(fract(an * n / MD_TAU) - 0.5) * 2.0, w = pow(1.0 - u * u, 0.75) * (0.72 + 0.28 * smoothstep(0.0, 0.35, u));
    float x = 1.0 - f / max(w, 0.02);
    float leaf = smoothstep(0.0, 0.25, x);
    float over = smoothstep(0.42, 0.50, x) * smoothstep(0.95, 0.80, u);       // a smaller petal lies on it
    return over * (0.012 + 0.10 * gOpen * u) + leaf * (0.045 + 0.030 * sqrt(max(x, 0.0)) + gOpen * u * u * (0.6 + 0.4 * sqrt(max(x, 0.0)))) - 0.012 * leaf * smoothstep(0.10, 0.0, f);
}

/** The whole plane wound round its middle, by the same turn for every size. */
vec2 wound(vec2 q) {
    float a = gWhirl * log(max(length(q), 1.0e-5) / gSize), c = cos(a), s = sin(a);
    return vec2(c * q.x - s * q.y, s * q.x + c * q.y);
}

/** The small dome that sits on the petal at r, an: its plan's own coordinates, and in s its size. */
vec2 bead(float r, float an, out float s) {
    bool inner = r < 1.335;
    float n = inner ? 8.0 : 16.0, mid = inner ? 1.225 : 1.45, a = inner ? an : an + 0.19635;
    a = (fract(a * n / MD_TAU) - 0.5) * MD_TAU / n;
    s = (inner ? 0.062 : 0.052) / RIM;
    return vec2(r * sin(a), r * cos(a) - mid) / s;
}

/** Outside the plan the lotus goes on, ring after ring, each half as large again: q in its ring's own size f. */
vec2 ringed(vec2 q, out float f) {
    f = exp(0.3961 * max(floor(log(max(length(q), 1.0e-4) / 1.09) / 0.3961), 0.0));
    return q / f;
}

/** The height of one plan at q, its own size 1. */
float plan(vec2 q) {
    float h = 0.0, r2 = dot(q, q);
    if (r2 < 1.10) {
        for (int i = 0; i < 9; i++) {
            float d = side(i, q);
            if (d < 0.5 * gBevel) h += gUp[i] * (clamp(0.5 - d / gBevel, 0.0, 1.0) + 0.5 * clamp(-d, 0.0, 0.25));
        }
        return h * gAmp;
    }
    if (r2 > RIM * RIM) return 0.0;
    float r = sqrt(r2), an = atan(q.y, q.x);
    float a = r - 1.075, b = r - 1.635;
    h = 0.045 * exp(-a * a * 2200.0) + 0.040 * exp(-b * b * 2200.0);
    h += max(lotus(r, an, 8.0, 1.09, 1.37), lotus(r, an + 0.19635, 16.0, 1.30, 1.62));
    if (gFoot > 0.02) return h;                                  // too far off for the small domes
    float k;
    vec2 on = bead(r, an, k);
    float z = dot(on, on) / (RIM * RIM);
    return h + (z < 1.0 ? 0.30 * k * gOpen * 4.0 * sqrt(1.0 - z) : 0.0);
}

/** The small triangle q lies in: its plan's own coordinates, and in s its size (0: none). */
vec2 within(vec2 q, out float s) {
    q += MID;
    float x = abs(q.x);
    s = 0.0;
    for (int i = 0; i < 23; i++) {
        vec4 c = CELL[i];
        vec2 e = vec2(x, q.y) - c.xy;
        if (dot(e, e) < c.z * c.z) {
            s = c.z / RIM;
            return vec2(c.x > 0.0 ? sign(q.x) * e.x : q.x, e.y) * c.w / s;
        }
    }
    return q;
}

/** The ground: the plan, the plans in it and the one it stands in. far: leave out what is small. */
float ground(vec2 q, bool far) {
    q = wound(q);
    float h = 0.0, s = 1.0, r = length(q);
    vec2 a = q;
    for (int i = 0; i < 3; i++) {
        h += s * plan(a);
        if (i == 0 && r > RIM) { a = q * NEXT; s = gWall / NEXT; h -= gTop * s;
            if (gRings > 0.0 && r < 12.0) {
                float f;
                vec2 b = ringed(q, f);
                float y = length(b), an = atan(b.y, b.x);
                h += 0.8 * f * gRings * max(lotus(y, an, 8.0, 1.09, 1.37), lotus(y, an + 0.19635, 16.0, 1.30, 1.62));
            }
            continue; }
        if (r > RIM) break;
        float z = length(a);
        if (z < NEXT * RIM) { a /= NEXT; s *= NEXT; }
        else {
            if (far || gSmall <= 0.0 || z > 1.02) break;
            float k;
            a = within(a, k);
            float there = clamp(1.30 - 6.0 * gFoot / k, 0.0, 1.0);
            if (k <= 0.0 || there <= 0.0) break;
            s *= k * gSmall * there;
        }
    }
    return h;
}

/** The drawing at q: lines of light on the rims, how many slabs lie here, how near the nearest rim. */
vec3 drawn(vec2 q, float w, float shine, out float slabs, out float near, out float which) {
    vec3 c = vec3(0.0);
    slabs = 0.0; near = 1.0; which = 0.0;
    float r = length(q);
    if (r < 1.06) {
        for (int i = 0; i < 9; i++) {
            float d = side(i, q), a = abs(d);
            if (d < 0.0) slabs += 1.0;
            if (a < near) { near = a; which = float(i); }
            float note = gUp[i] / 0.075 - 1.0;
            vec3 rimmed = mix(ink(gTone + 0.45 + 0.075 * float(i)), ink(gGold) * vec3(0.80, 0.62, 0.30), 0.90 * smoothstep(0.50, 0.12, r));    // gold toward the peak
            c += rimmed * (smoothstep(w + gLine, 0.4 * w, a) * clamp(3.0 * gLine / w, 0.0, 1.0) + 0.16 * exp(-a * 0.30 / gLine)) * (shine + 1.6 * max(note, 0.0));
        }
        return c / (1.0 + 0.55 * max(c.r, max(c.g, c.b)));
    }
    if (r > RIM) return c;
    float an = atan(q.y, q.x), l1 = lotus(r, an, 8.0, 1.09, 1.37), l2 = lotus(r, an + 0.19635, 16.0, 1.30, 1.62);
    float k = l1 >= l2 ? an * 8.0 / MD_TAU : (an + 0.19635) * 16.0 / MD_TAU, u = l1 >= l2 ? (r - 1.09) / 0.28 : (r - 1.30) / 0.32;
    slabs = l1 >= l2 ? 10.0 : 11.0;
    float f = abs(fract(k) - 0.5) * 2.0, edge = pow(max(1.0 - u * u, 0.0), 0.75) * (0.72 + 0.28 * smoothstep(0.0, 0.35, u));
    float x = f / max(edge, 0.02);
    near = abs(1.0 - x) * 0.05;
    float rays = pow(0.5 + 0.5 * cos(x * 15.0), 8.0) * step(x, 1.0);
    c = ink(gTone + 0.62 + 0.10 * u) * (smoothstep(0.82, 0.97, x) * smoothstep(1.12, 0.99, x) + 0.30 * rays) * shine;
    c += ink(gTone + 0.55) * (exp(-abs(r - 1.075) * 120.0) + exp(-abs(r - 1.635) * 120.0)) * shine;
    return c;
}

vec3 flow(vec3 a) {
    a += (0.55 + 0.7 * neonFlow()) * sin(a.yzx * 1.7 + vec3(0.13, 0.17, 0.11) * uSoundTimeSped.y);
    a += 0.42 * sin(a.zxy * 2.9 - vec3(0.12, 0.10, 0.15) * uSoundTimeSped.x + 1.0);
    float v = sin(a.x + 0.8 * a.y) + sin(1.3 * a.z - 0.7 * a.x);
    float x = abs(fract(0.9 * v) - 0.5) * 2.0;
    return ink(gTone + 0.30 + 0.09 * v) * (0.10 + 0.42 * x * x) + ink(gTone + 0.48 + 0.05 * v) * 0.7 * smoothstep(0.84, 0.98, x);
}

void main() {
    vec2 uv = growBirths2(view());
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0), k3 = clamp(uKnob[3], 0.0, 1.0);
    float k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * awake;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * awake * pulse;
    float bass = clamp(sndLevel(SND_BASS_ATT) - 0.5, -0.5, 0.8) * awake * pulse;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * awake;
    float highs = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.3) * awake * pulse;
    float hats = min(neonSparkle(), 1.0) * awake * pulse;
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.35);
    float bars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB, sect = SND_SECTION_GLIDE;
    float drop = smoothstep(0.0, 1.0, SND_IN_DROP);

    vec3 dawn[MD_INKS] = vec3[MD_INKS](
        vec3(0.72, 0.03, 0.58), vec3(0.98, 0.05, 0.56), vec3(0.52, 0.26, 0.76), vec3(0.94, 0.58, 0.14),
        vec3(1.00, 0.64, 0.08), vec3(1.00, 0.82, 0.28), vec3(0.34, 0.88, 0.60), vec3(0.04, 0.80, 0.62),
        vec3(0.00, 0.62, 0.84), vec3(0.03, 0.32, 0.94), vec3(0.16, 0.12, 0.90), vec3(0.38, 0.06, 0.74));
    for (int i = 0; i < MD_INKS; i++) gInk[i] = neonPal(dawn[i], float(i) / float(MD_INKS));
    gInk[MD_INKS] = gInk[0];
    gTone = 0.92 + (k3 - 0.5) + 0.025 * bars + 0.07 * sect + 0.05 * SND_CHORD_HUE + 0.40 * drop;

    gGold = 0.31 + (k3 - 0.5);

    // The nine: how high each stands and how far it has swung round the middle.
    gTop = 0.0;
    for (int i = 0; i < 9; i++) {
        float f = float(i), note = sndChroma(mod(f * 7.0, 12.0));
        gUp[i] = 0.075 * (1.0 + (0.25 + 0.45 * pulse) * pulse * note * note * awake);
        float a = 0.035 * snare * (mod(f, 2.0) * 2.0 - 1.0) + (0.6 * neonForm() + 0.03 * sin(0.5 * bars)) * sin(f * 2.4);
        gTurn[i] = vec2(cos(a), sin(a));
    }
    gAmp = (0.30 + 1.1 * k4 + 0.9 * k4 * k4) * (1.0 + 0.16 * bass + 0.10 * climb + 0.15 * sin(0.6 * bars)) * (1.0 + 0.4 * uFrontLayer) * mix(1.0, -1.15, drop);
    gBevel = mix(0.012, 0.16, clamp(uFormula + 0.18 + 0.18 * sin(0.45 * bars + 0.7), 0.0, 1.0));
    for (int i = 0; i < 9; i++) {
        float d = side(i, vec2(0.0));
        gTop += gUp[i] * (clamp(0.5 - d / gBevel, 0.0, 1.0) + 0.5 * clamp(-d, 0.0, 0.25));
    }
    gTop *= gAmp;
    gOpen = 0.04 + 0.16 * mids * min(pulse, 1.5) + 0.10 * climb + 0.25 * uSpawn + 0.25 * drop;
    gSmall = clamp(2.0 * k1 + uFractal, 0.0, 1.4) ;

    // The view breathes in and out over the plan; the drop is a dive through the middle, into the plan that stands there.
    float sink = 0.02 + 0.075 * sin(0.62 * bars + 0.6) + 0.018 * climb * (1.0 - drop) + drop;
    sink -= floor(sink + 0.5);
    float size = exp(log(NEXT) * sink);
    gRings = 1.0 - smoothstep(0.13, 0.30, abs(sink));
    gSize = size;
    gWall = mix(1.0, 0.18 / max(abs(gAmp), 1.0), smoothstep(0.55, 1.0, drop));       // the hall of the drop: the steps around are low, so it is wide
    gWhirl = 0.10 * sin(0.43 * bars) + 1.3 * (k2 - 0.5) + 0.16 * climb * (1.0 - drop) + drop * (1.0 + 0.45 * sin(1.1 * bars));
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float apart = 2.7 * exp2(1.3 * (k5 - 0.5)) / mix(0.75, 1.0, smoothstep(0.42, 1.0, narrow));
    float turn = 0.9 + 0.55 * bars + (0.4 + 1.2 * k2) * 0.45 * sin(0.8 * bars), lift = 0.80 + 0.28 * sin(0.95 * bars + 0.6);
    float apex = gTop / (1.0 - NEXT);
    vec3 aim = vec3(0.10 * sin(0.4 * bars), apex, 0.10 * cos(0.5 * bars)) * vec3(size, 1.0, size) - vec3(0.0, size * 0.62, 0.0);
    vec3 ro = aim + apart * size * vec3(cos(turn) * cos(lift), sin(lift), sin(turn) * cos(lift));
    // The drop: the ground sinks to a bowl and the same drawing comes down over it as a vault, turned the other way.
    // We stand between the two and look up into it. One mirror at height mid does this, at the price of one ground.
    float tall = abs(gTop), mid = apex + size * (tall + 1.35) / max(drop * drop, 1.0e-4), over = 0.4 - 0.30 * bars;
    mat2 vault = mat2(cos(over), sin(over), -sin(over), cos(over));
    float back = clamp(0.62 * apart, 1.2, 1.68) * (0.86 + 0.14 * sin(1.3 * bars + 1.0)), look = drop * drop * (3.0 - 2.0 * drop);
    ro = mix(ro, vec3(0.0, apex, 0.0) + size * vec3(back * cos(turn), tall + 1.02 + 0.12 * sin(0.7 * bars), back * sin(turn)), look);
    aim = mix(aim, vec3(0.0, apex + size * (tall + 1.95 + 0.70 * sin(1.7 * bars + 0.6)), 0.0), look);
    vec3 fw = normalize(aim - ro), rt = normalize(cross(fw, vec3(0.0, 1.0, 0.0)));
    float roll = 0.22 * sin(0.37 * bars) + 0.45 * drop * sin(1.7 * bars);
    rt = normalize(rt * cos(roll) + cross(rt, fw) * sin(roll));
    float focal = uCamFocal * 1.05 * (1.0 + 0.1 * uCamDolly) * mix(1.0, 0.66, look);
    uv += 0.05 * (neonFlow() + 0.6 * neonChaos()) * sin(3.0 * uv.yx + vec2(0.31, 0.27) * uSoundTimeSped.y);
    vec3 rd = normalize(mat3(rt, cross(rt, fw), fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);

    float most = clamp(uSteps * 0.62, 36.0, float(MD_STEPS)), t = 0.02 * size, was = 0.0, reach = 34.0 * max(size, 0.12);
    if (gAmp > 0.0 && ro.y > apex + 0.02 && (drop < 0.001 || rd.y < -0.02)) t = max(t, (ro.y - apex - 0.02) / max(-rd.y, 1.0e-3) * 0.98);
    t = min(t, reach);
    was = t;
    vec3 n = vec3(0.0), p = ro;
    bool hit = false, up = false;
    float d = 1.0, halo = 0.0;
    int stage = 0;
    float lo = 0.0, hi = 0.0, e = 0.0, h0 = 0.0;
    vec2 g = vec2(0.0);
    // One loop: walk to the change of sign, halve the way back, then feel the slope.
    for (float i = 0.0; i < most + 8.0; i++) {
        vec2 q;
        if (stage < 2) { p = ro + rd * t; up = p.y > mid; q = p.xz; }
        else q = p.xz + (stage == 2 ? vec2(e, 0.0) : (stage == 3 ? vec2(0.0, e) : vec2(0.0)));
        if (up) q = vault * q;
        gFoot = px * t;
        float h = ground(q, stage == 0 && d > 0.07 * size);
        if (stage >= 2) {
            if (stage == 2) g.x = h; else if (stage == 3) g.y = h; else { h0 = h; break; }
            stage++;
            continue;
        }
        d = (up ? 2.0 * mid - p.y : p.y) - h;
        if (stage == 0) {
            if (d < 0.0) { stage = 1; hit = true; lo = was; hi = t; t = 0.5 * (lo + hi); continue; }
            if (t > reach || i >= most) { hit = d < 0.01 * t; if (!hit) break; stage = 2; e = 0.0015 * size + 0.7 * px * t; continue; }
            was = t;
            halo += min(d, 0.1 * size) / size * exp(-14.0 * d / size);
            t += max(d * (d > 0.3 * size ? 0.60 : 0.44), 0.0014 * size + 0.45 * px * t);
        } else {
            if (d < 0.0) hi = t; else lo = t;
            t = 0.5 * (lo + hi);
            if (hi - lo < 0.3 * px * t) { p = ro + rd * hi; up = p.y > mid; stage = 2; e = 0.0012 * size + 0.7 * px * t; }
        }
    }
    float gone = 1.0 - sqrt(clamp(kick, 0.0, 1.0)), hitOn = kick * min(pulse, 1.5) * smoothstep(0.0, 0.10, kick) * smoothstep(0.0, 0.2, gone);
    vec3 heart = ink(gTone + 0.40), air = flow(rd * 2.2 + vec3(0.0, 0.10 * bars, 0.0)), col;
    vec2 q, b = vec2(9.0);
    float w, shine, scale = 1.0, large = 1.0, much = 0.0, there = 0.0, wave = 0.0, w2 = 1.0, ro_ = 0.0, sky = 0.0;
    if (hit) {
        n = normalize(vec3(h0 - g.x, up ? -e : e, h0 - g.y));
        if (up) p.xz = vault * p.xz;
        ro_ = length(p.xz);
        q = wound(p.xz);
        // Which plan are we on: the one this stands in, this one, or one inside it.
        if (ro_ > RIM) {
            if (gRings > 0.5 && ro_ < 12.0) q = ringed(q, scale);
            else { q *= NEXT; scale = 1.0 / NEXT; }
        }
        else if (ro_ < NEXT * RIM) { q /= NEXT; scale = NEXT; }
        w = 0.8 * px * t / scale / max(-dot(n, rd), 0.3);
        wave = log(max(ro_, 1.0e-3) / size + 0.02) - mix(-1.6, 1.3, gone);
        wave = exp(-7.0 * wave * wave) * hitOn;
        shine = 0.30 + 0.25 * highs + 0.45 * hats + 1.5 * wave;
        // How much larger than the view this plan is: its rims and engraving are drawn as wide as on any other.
        large = scale / size;
        much = smoothstep(3.0, 14.0, large) * smoothstep(0.25, 0.75, abs(n.y));
    } else {
        // The sky: the drawing from inside a ball whose middle stands low before us, very large, turning the other way.
        float az = turn + 3.14159, lean = mix(0.62, 0.80, drop);
        vec3 z = vec3(cos(az) * cos(lean), sin(lean), sin(az) * cos(lean)), x = vec3(-sin(az), 0.0, cos(az)), y = cross(x, z);
        q = vec2(dot(rd, x), -dot(rd, y)) / (1.0 + max(dot(rd, z), -0.6)) * 2.1;
        float a = -0.16 * bars - 0.5 * gWhirl * log(max(length(q), 0.02));
        q = mat2(cos(a), sin(a), -sin(a), cos(a)) * q;
        q = ringed(q, scale);
        w = 1.7 * px / scale;
        sky = 1.0;
        wave = length(q) - 2.2 * gone + 0.3;
        wave = exp(-9.0 * wave * wave) * hitOn;
        shine = mix(0.34, 0.60, drop) + 0.20 * hats + 0.9 * wave;
    }
    float slabs, near, which;
    gLine = 0.0045 * pow(max(large, 1.0), -0.80) * (1.0 - 0.35 * sky);
    vec3 lines = drawn(q, w, shine, slabs, near, which);
    gLine = 0.0045;
    bool odd = mod(slabs, 2.0) > 0.5;
    float hue = gTone + 0.035 * slabs + (odd ? 0.0 : 0.70), k = 0.0, rq = length(q);
    // A second drawing: the plan in this small triangle, or on this petal, or engraved in the ground of a plan too large to see.
    if (much > 0.3) {
        b = p.xz / size * 0.30;
        b -= 3.4 * floor(b / 3.4 + 0.5);
        w2 = 0.30 * px * t / size;
        there = smoothstep(0.3, 0.8, much);
    } else if (rq < 1.0 && odd) {
        b = within(q, k);
        w2 = w / max(k, 1.0e-3);
        there = k > 0.0 ? gSmall * (1.0 - sky) : 0.0;
    } else if (rq > 1.09 && rq < 1.62) {
        b = bead(rq, atan(q.y, q.x), k);
        w2 = w / k;
        there = clamp(6.0 * gOpen, 0.0, 1.0) * (1.0 - sky);
        if (dot(b, b) > RIM * RIM) k = 0.0;
        if (k <= 0.0) there = 0.0;
    }
    there = min(there, 1.0) * clamp(1.30 - 8.0 * w2, 0.0, 1.0);
    if (there > 0.0) {
        float s2, n2, c2;
        vec3 small = drawn(b, w2, shine * 0.9 + 0.2 * step(0.3, much), s2, n2, c2);
        lines += small * there * 0.9;
        hue += there * (0.045 * s2 + (mod(s2, 2.0) > 0.5 ? 0.0 : 0.16));
    }
    vec3 mat = ink(hue);
    if (hit) {
        // Between rims: engraved lines that follow them.
        float many = 46.0 * pow(max(large, 1.0), 0.6) * (1.35 - 0.7 * k1), cut = abs(fract(near * many) - 0.5), fine = clamp(1.3 - 1.3 * many * w, 0.0, 1.0) * k1 * 2.0 * step(near, 0.5) * (1.0 - 0.7 * there);
        vec3 lamp = normalize(vec3(0.45, up ? -0.60 : 0.60, -0.35)), away = reflect(rd, n);
        float lit = max(dot(n, lamp), 0.0), facing = clamp(-dot(n, rd), 0.0, 1.0), rim = 0.04 + 0.96 * pow(1.0 - facing, 4.0);
        float film = 0.5 + 0.5 * sin(6.0 * facing + 0.8 * slabs + 4.0 * dot(away, lamp));
        col = mat * (0.05 + 0.55 * lit) * (odd ? 1.0 : 0.45) * (0.5 + 0.7 * film);
        col *= 1.0 - 0.45 * fine * smoothstep(0.22, 0.05, cut);
        col += ink(hue + 0.10) * fine * smoothstep(0.40, 0.48, cut) * (0.05 + 0.8 * k1 * k1);
        // Light from below: it comes out of the foot of every step and fades up the riser.
        col += ink(gTone + 0.50 + 0.075 * which) * (1.0 - abs(n.y)) * exp(-near * 40.0 * max(large, 1.0)) * (0.5 + 0.5 * mids);
        col += lines * (1.0 - 0.45 * drop * exp(-3.0 * rq));
        col += flow(away * 2.0 + 0.3 * vec3(q.x, 0.0, q.y)) * (0.16 + 0.9 * rim);
        col += mix(mat, vec3(1.0), 0.6) * pow(max(dot(away, lamp), 0.0), 30.0) * 0.6;
        col += heart * (0.30 + 0.3 * bass) * exp(-3.2 * ro_ / size) * (0.3 + 0.7 * drop);
        col += ink(gTone + 0.35) * wave * 0.35;
        col = mix(col, air * 0.6 + mat * 0.05, 1.0 - exp(-sqr(t / size / 13.0)));
    } else {
        // Only lines: the rims, the petals with their veins, and thin lines that follow both. Vast and dim.
        bool leaf = slabs > 9.5;
        float many = leaf ? 130.0 : 34.0, wide = many * w * (leaf ? 0.25 : 1.0);
        float cut = smoothstep(0.34, 0.48, abs(fract(near * many) - 0.5)) * clamp(1.4 - 2.0 * wide, 0.0, 1.0);
        col = mat * (0.055 + 0.08 * smoothstep(0.10, 0.0, near)) + ink(hue + 0.12) * cut * (0.16 + 0.50 * k1) + lines * 0.85 + air * 0.22;
        col += ink(gTone + 0.35) * wave * 0.22;
        col *= (1.00 + 0.12 * drop) * (1.0 + 0.7 * uBackLayer);
    }
    col += heart * min(halo, 0.6) * (0.10 + 0.12 * mids);
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.18), 0.0);
    col = col * col * 1.7 / (col + 0.34);
    col = col / (1.0 + 0.30 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(neonFinish(col, 1.4), 1.0);
}
