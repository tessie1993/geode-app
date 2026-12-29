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
//#include lib_sdf3
//#include lib_arbor

// Arbor Sakura: a cherry tree of fives, standing in still water, and then seen from the sky.
//
// FRACTAL: the pentaflake grown into a tree, after McWorter's pentigree. A stem ends in a blossom of five petals and
// five boughs between them; every bough is the whole tree again, smaller and turned, so round five blossoms stand
// twenty-five, and a hundred and twenty-five round those. Lean the boughs up and it is a tree; lay them flat and it is a
// rose window of blossoms. The same flake, flat and a golden ratio squared smaller at each round, is drawn in lines of
// light over sky and water, on five crossing waves whose pattern keeps its fivefold order and never repeats.
//
// ---- audio ------------------------------------------------------------------
//
//   bass      the blossoms open and swell
//   kick      a ring runs out over the water from the trunk, lifting the boughs as it goes by
//   snare     each round of boughs turns against the last and swings back
//   hats      petals' rims and the blossoms' hearts glint
//   notes     every bough has a pitch class; its petals' veins and its bark light with it
//   mids      the boughs lift; the lines on the water brighten
//   verse     the eye goes round the tree, now down by the water and now up among the blossoms
//   build     it climbs to stand over the crown, while the blossoms swell round by round, from the twigs in, one to a bar
//   drop      the boughs fall flat to a great wheel of fives seen from straight above, its rounds turning like gears
//   section   another side of the tree, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Bloom beat    how far bass, kick and snare move the tree
//   TEXTURE  Twigs         few great blossoms .. every twig in flower, finely veined
//   FLOW     Wind          still air .. gusts, larger flying petals, boughs wrung about
//   TONE     Blossom hue   round the colours
//   BUILD    Fullness      bare boughs in bud .. one heavy cloud of flowers
//   SPACE    Tree height   a low bush seen close .. a tall tree seen from afar
//
// Complexity (Morph) and Fractal grow the next round, Warp and Turbulence blow, Spawn fills the wind with petals, Front
// layer swells blossoms and flying petals, Back layer bends the sky, Detail the steps.
//
// Written from the geometry; no code was taken from any published shader.

#define SA_TAU 6.2831853
#define SA_FIFTH 1.2566371
#define SA_PHI 1.6180340
#define SA_STEPS 92
#define SA_LEVELS 5
#define SA_FLYING 28

vec3 gInk[12];
float gMt;
float gLevels;     // rounds of boughs, a fraction grows the last
float gTilt[SA_LEVELS];   // how far each round of boughs leans from its parent
float gTwist[SA_LEVELS];  // how far each round is turned
float gSwell[SA_LEVELS];  // how far each round's blossoms have swollen
float gRatio;
float gTrunk;
float gBloom;      // size of the blossoms
float gOpen;       // how far the petals have opened
float gBow;
float gRing;       // the kick, as a distance from the trunk
float gRingK;
// what sakMap met
float gMat;        // 0 bark, 1 petal, 2 the heart of a blossom
vec2 gLoc;
float gLev;
float gCell;

mat2 sakRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 sakInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** Five plane waves a fifth of a turn apart: a pattern with fivefold order that never repeats. */
float sakWaves(vec2 q, float ph) {
    float v = 0.0;
    for (int i = 0; i < 5; i++) {
        float a = float(i) * SA_FIFTH + 0.3;
        v += cos(dot(q, vec2(cos(a), sin(a))) + ph * (i % 2 == 0 ? 1.0 : -1.0));
    }
    return v * 0.2;
}

/** A cherry petal in its own plane: x along it 0..1, z across. Below 0 inside; the tip is notched. */
float sakPetal(vec2 p) {
    float z = abs(p.y);
    vec2 q = vec2(p.x - 0.56, z);
    float e = (length(q / vec2(0.50, 0.36 + 0.10 * q.x)) - 1.0) * 0.36;
    return max(e, (p.x - 0.93 - 0.9 * z) * 0.74);
}

float sakMap(vec3 p) {
    float r0 = length(p.xz);
    float k = r0 - gRing;
    p.y -= 0.10 * gRingK * exp(-7.0 * k * k) * smoothstep(0.3, 1.0, p.y);
    p.x -= gBow * p.y * p.y * 0.12;
    p.z -= 0.10 * sin(1.7 * p.y + 0.3 * gMt) * smoothstep(0.0, 0.8, p.y);
    float s = 1.0;
    float d = 1e3;
    float cell = 0.0;
    for (int i = 0; i < SA_LEVELS; i++) {
        float grown = clamp(gLevels - float(i), 0.0, 1.0);
        if (grown <= 0.0) break;
        float h = (i == 0 ? gTrunk : 1.0) * grown;
        float y = clamp(p.y, i == 0 ? -1.0 : 0.0, h);
        float u = y / h;
        float bark = i == 0 ? 0.085 + 0.13 * (1.0 - u) * (1.0 - u) : 0.095 - 0.045 * u;
        // The trunk is five stems wound together.
        if (i == 0 && r0 < 0.6) bark *= 0.86 + 0.16 * abs(cos(2.5 * atan(p.z, p.x + 1e-5) + 4.0 * p.y));
        float e = (length(vec3(p.x, p.y - y, p.z)) - bark) / s;
        if (e < d) { d = e; gMat = 0.0; gLoc = vec2(atan(p.z, p.x), y); gLev = float(i); gCell = cell; }
        p.y -= h;
        float a = (abs(p.x) + abs(p.z) > 1e-6 ? atan(p.z, p.x) : 0.0) + gTwist[i];
        float c = floor(a / SA_FIFTH + 0.5);
        a -= c * SA_FIFTH;
        cell = cell * 5.0 + mod(c, 5.0);
        float r = length(p.xz);
        // The blossom on this fork: five petals, between the boughs.
        float big = gBloom * grown * gSwell[i];
        float b = 0.5 * SA_FIFTH - abs(a);
        vec3 q = vec3(r * cos(b), p.y - 0.02, r * sin(b)) / big;
        float open = gOpen;
        float co = cos(open), so = sin(open);
        vec2 f = vec2(q.x * so + q.y * co, q.y * so - q.x * co);
        float flat_ = sakPetal(vec2(f.x, q.z));
        float sheet = abs(f.y - 0.22 * f.x * f.x + 0.35 * q.z * q.z) - 0.018;
        e = (max(flat_, sheet) + 0.02 * smoothstep(0.0, 0.3, flat_)) * big / s * 0.8;
        if (e < d) { d = e; gMat = 1.0; gLoc = vec2(f.x, q.z); gLev = float(i); gCell = cell; }
        e = (length(q - vec3(0.0, 0.10, 0.0)) - 0.13) * big / s;
        if (e < d) { d = e; gMat = 2.0; gLoc = q.xz; gLev = float(i); gCell = cell; }
        // Into the bough's own frame.
        p.x = r * cos(a);
        p.z = r * sin(a);
        float ct = cos(gTilt[i]), st = sin(gTilt[i]);
        p.xy = vec2(p.x * ct - p.y * st, p.x * st + p.y * ct);
        p /= gRatio;
        s /= gRatio;
    }
    return d;
}

/** Blossoms round blossoms round a blossom, flat: five petals, and five of the same a golden ratio squared smaller at their tips. */
vec3 sakLace(vec2 q, float w, float ph) {
    float s = 1.0;
    float line = 0.0, fill = 0.0, at = 0.0;
    q = sakRot(ph) * q;
    for (int i = 0; i < 4; i++) {
        float a = abs(q.x) + abs(q.y) > 1e-6 ? atan(q.y, q.x) : 0.0;
        a -= SA_FIFTH * floor(a / SA_FIFTH + 0.5);
        float r = length(q);
        float b = 0.5 * SA_FIFTH - abs(a);
        float d = sakPetal(vec2(r * cos(b), r * sin(b)) / 0.62) * 0.62 / s;
        float e = abs(r - 0.62 - 0.10 * cos(5.0 * a)) / s;
        float fade = clamp(0.06 / (w * s), 0.0, 1.0);
        line = max(line, smoothstep(w + 0.004, 0.2 * w, min(abs(d), e)) * fade);
        if (d < 0.0) { fill = max(fill, fade * smoothstep(0.0, 0.10, -d * s)); at = float(i); }
        q = sakRot(0.5 * SA_FIFTH + ph * (i % 2 == 0 ? -1.6 : 1.6)) * (vec2(r * cos(a), r * sin(a)) - vec2(1.0, 0.0)) * SA_PHI * SA_PHI;
        s *= SA_PHI * SA_PHI;
    }
    return vec3(line, fill, at);
}

/** The sky and all it stands on: five waves over five waves a golden ratio finer, and flowers of flowers in lines of light. */
vec3 sakSky(vec3 d, float px) {
    d += 0.10 * sin(d.yzx * 2.7 + vec3(0.0, 2.1, 4.2) + 0.21 * gMt) * (1.0 + uBackLayer);
    vec2 q = d.xz / (1.0 + abs(d.y));
    vec3 l = sakLace(q * 1.55, px * 1.6, 0.05 * gMt);
    float v = sakWaves(q * 8.0, 0.35 * gMt) + 0.45 * sakWaves(q * 8.0 * SA_PHI * SA_PHI, -0.5 * gMt);
    float s = v * 4.0 + 0.3 * gMt + 0.5 * l.y;
    float n = floor(s);
    float e = fract(s);
    float w = px * 50.0 + 0.04;
    vec3 c = sakInk(0.50 + 0.04 * n) * (0.05 + 0.30 * e * e);
    c += sakInk(0.62 + 0.05 * n) * smoothstep(1.0 - 2.0 * w, 1.0 - w, e) * smoothstep(1.0, 1.0 - 0.4 * w, e) * 0.35;
    c = mix(c, c * 0.6 + sakInk(0.70 + 0.09 * l.z) * 0.22, l.y);
    return c + sakInk(0.02 + 0.09 * l.z) * l.x * 0.75;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = clamp(SND_PRESENCE, 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = max(sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)), 0.7 * sndLevel(SND_TREBLE_ATT) - 0.3) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float drop = SND_IN_DROP;
    float climb = SND_CLIMB;
    float place = SND_SECTION_GLIDE;
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + ph * ph * (3.0 - 2.0 * ph);
    gMt = 0.6 * uSoundTimeSped.y + 0.4 * uSoundTimeSped.x;

    float tone = 0.62 + 0.8 * (k3 - 0.5) + 0.012 * gMt + 0.17 * place + 0.05 * climb;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        vec3 c = 0.5 + 0.5 * cos(SA_TAU * (vec3(0.02, 0.37, 0.70) + t));
        gInk[i] = mix(mix(c, c * c, 0.6), pal(t), mix(0.35, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    float up = smoothstep(0.0, 2.6, climb);
    float flat_ = max(drop, 0.0);
    gLevels = 2.75 + 1.7 * k1 + 0.6 * clamp(uMorph + uFractal, 0.0, 1.0);
    gRatio = mix(0.60, 0.62, flat_) + 0.06 * (k4 - 0.5);
    gTrunk = mix(1.25, 0.9, flat_) * mix(0.7, 1.3, k5);
    float lean = 0.75 + 0.28 * sin(0.5 * bars + place) + 0.35 * up;
    for (int i = 0; i < SA_LEVELS; i++) {
        float fi = float(i);
        float wind = (0.05 + 0.22 * k2 * k2 + 0.10 * clamp(uWarp + uTurbulence, 0.0, 2.0)) * sin(0.9 * gMt - 0.8 * fi);
        gTilt[i] = mix(lean, 1.35 + 0.18 * sin(0.8 * bars - 0.6 * fi), flat_) + wind + 0.10 * (mids - 0.5) * pulse;
        // The build: the blossoms swell round by round, from the twigs in to the first fork, a round to a bar.
        gSwell[i] = (i == 0 ? 0.45 : 0.8 + 0.12 * fi) * (1.0 + (i == 0 ? 0.5 : 0.36) * smoothstep(0.0, 1.0, climb - max(2.0 - fi, 0.0)) * (i < 3 ? 1.0 : 0.3));
        gTwist[i] = (0.5 * SA_FIFTH + 0.27) * fi + (i % 2 == 0 ? 1.0 : -1.0) * (0.17 * snare * pulse * (1.0 - 0.45 * flat_) + 0.25 * flat_ * bars + (k2 - 0.5) * 1.1 * fi);
    }
    gBloom = (0.62 + 0.18 * (bass - 0.5) * pulse) * mix(0.38, 1.14, k4) * mix(1.0, 1.25, flat_) * (1.0 + 0.3 * uFrontLayer);
    gOpen = clamp(1.05 + 0.45 * (bass - 0.5) * pulse + 0.25 * flat_ + 0.2 * sin(0.4 * bars), 0.2, 1.6);
    gBow = 0.4 * sin(0.35 * bars + place) * (1.0 - flat_);
    gRing = 4.5 * (1.0 - kick);
    gRingK = pulse * smoothstep(0.02, 0.4, kick);

    // The eye goes round the tree, and climbs with the build until it looks straight down.
    float round_ = 0.13 * gMt + 0.9 * place + 0.8 * sin(0.5 * bars);
    float rise = mix(0.27 + 0.45 * sin(0.9 * bars + 0.5), 1.22, up);
    rise = mix(rise, 1.42 - 0.12 * sin(0.4 * bars), flat_);
    float narrow = mix(1.3, 1.0, smoothstep(0.45, 1.0, clamp(uSceneView.x, 0.4, 1.0)));
    float far = (2.05 + 0.55 * sin(0.7 * bars + 2.0)) * mix(0.8, 1.25, k5) * narrow * (1.0 - 0.2 * uCamDolly) * (1.0 - 0.22 * smoothstep(2.0, 4.0, climb));
    far = mix(far, (1.75 + 0.3 * sin(0.5 * bars)) * narrow, flat_);
    vec3 at = vec3(0.0, gTrunk + 0.25 * (1.0 - up), 0.0);
    vec3 bk = vec3(cos(rise) * cos(round_), sin(rise), cos(rise) * sin(round_));
    vec3 ro = at + far * bk;
    ro.y = max(ro.y, 0.22);
    vec3 fw = normalize(at - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 v = uCamBasis * normalize(vec3(uv, uCamFocal));
    vec3 rd = mat3(rt, cross(fw, rt), fw) * v;
    vec3 eye = ro, look = rd;
    float px = 1.4 / (uResolution.y * uCamFocal);
    vec3 sun = normalize(vec3(-0.5, 0.75, 0.35));

    // One loop: the way, a turn on the water, the four touches that give the slope.
    float t = 0.05, gone = 0.0;
    float water = rd.y < 0.0 ? -ro.y / rd.y : 1e4;
    float wet = 0.0;
    float used = 0.0;
    int mode = 0;
    vec3 n = vec3(0.0), hp = ro;
    float mat = -1.0, lev = 0.0, cell = 0.0, near_ = 1e3;
    vec2 loc = vec2(0.0);
    vec3 pool = vec3(0.0);
    float haze = 0.0;
    float first = 1e4;
    int most = int(min(uSteps, 88.0));
    float R = 1.35 / (1.0 - gRatio) * gRatio + 0.7;
    for (int i = 0; i < SA_STEPS; i++) {
        if (mode == 5) break;
        vec3 e = vec3(0.0);
        if (mode > 0) e = 0.5773 * (2.0 * vec3(float((mode >> 1) & 1), float(((mode - 1) >> 1) & 1), float((mode - 1) & 1)) - 1.0);
        vec3 p = mode == 0 ? ro + rd * t : hp + e * max(px * (gone + t), 0.0012);
        float d = sakMap(p);
        if (mode > 0) { n += e * d; mode++; continue; }
        float eps = px * (gone + t) * 0.8 + 0.0004;
        if (d < eps) {
            mode = 1; hp = p; mat = gMat; loc = gLoc; lev = gLev; cell = gCell;
            continue;
        }
        near_ = min(near_, d);
        used += 1.0;
        t += d * 0.85;
        bool past = t > 12.0 || (dot(p - at, rd) > 0.0 && length(p - at) > R + 1.0);
        if (past && water < 90.0) t = water + 0.01;
        if (t > water) {
            // On the water: rings from the trunk, five waves on them, and the ray goes on up.
            vec3 g = ro + rd * water;
            float r = length(g.xz);
            gone = water;
            first = water;
            float k = r - gRing;
            vec2 slope = 0.05 * vec2(sakWaves(g.xz * 5.0, 0.8 * gMt), sakWaves(g.zx * 5.0 + 2.0, 0.7 * gMt));
            slope += normalize(g.xz + 1e-4) * (0.35 * gRingK * k * exp(-9.0 * k * k) + 0.03 * sin(9.0 * r - 1.6 * gMt) / (1.0 + r));
            slope /= 1.0 + 0.3 * water;
            vec3 m = normalize(vec3(-slope.x, 1.0, -slope.y));
            wet = 0.6 + 0.4 * pow(1.0 - clamp(-dot(rd, m), 0.0, 1.0), 3.0);
            float v = sakWaves(g.xz * 3.2, 0.3 * gMt) + 0.45 * sakWaves(g.xz * 3.2 * SA_PHI * SA_PHI, -0.4 * gMt);
            float s = v * 4.0 + 1.2 * log(r + 0.2) - 0.35 * gMt;
            float w = 0.05 + px * water * 24.0 * (1.0 + 0.3 * water);
            float line = smoothstep(1.0 - 2.0 * w, 1.0 - w, fract(s)) * smoothstep(1.0, 1.0 - 0.5 * w, fract(s)) * min(0.12 / w, 1.0);
            pool = sakInk(0.60 + 0.05 * floor(s)) * (0.05 + 0.25 * fract(s) * fract(s)) + sakInk(0.12) * line * (0.4 + 0.6 * mids);
            pool += sakInk(0.98) * gRingK * exp(-14.0 * k * k) * 0.8;
            pool *= exp(-0.12 * water);
            haze = 0.85 * smoothstep(7.0, 60.0, water);
            ro = vec3(g.x, 0.004, g.z);
            rd = reflect(rd, m);
            rd.y = max(rd.y, 0.02);
            t = 0.01;
            water = 1e4;
            continue;
        }
        if (int(used) >= most || past) break;
    }
    vec3 col;
    if (mode > 0) {
        n = normalize(n + 1e-6);
        float dist = gone + t;
        if (first > 1e3) first = dist;
        float ndv = min(abs(dot(n, rd)), 1.0);
        if (dot(n, rd) > 0.0) n = -n;
        float key = max(dot(n, sun), 0.0);
        float back = max(-dot(n, sun), 0.0);
        float ao = clamp(1.1 - used / 75.0, 0.25, 1.0);
        float note = sndChroma(mod(cell * 7.0 + lev * 3.0, 12.0));
        float k = length(hp.xz) - gRing;
        float ring = gRingK * exp(-6.0 * k * k);
        float hue = 0.13 * lev + 0.025 * mod(cell, 5.0) - 0.26;
        if (mat < 0.5) {
            // Bark: rings and seams, light in the seams.
            float g = loc.y * 9.0 + 1.3 * sin(loc.x * 3.0 + loc.y * 5.0);
            float w = clamp(px * dist * 30.0 * pow(1.0 / gRatio, lev), 0.05, 1.0);
            float seam = smoothstep(1.0 - 2.0 * w - 0.2, 1.0, abs(fract(g) - 0.5) * 2.0) * min(0.1 / w, 1.0);
            col = sakInk(0.55 + hue) * (0.05 + 0.35 * key + 0.15 * ndv) + sakInk(0.12 + 0.1 * loc.y) * seam * (0.25 + 0.9 * note + ring);
        } else if (mat < 1.5) {
            float x = clamp(loc.x, 0.0, 1.0);
            float rim = smoothstep(-0.10, -0.01, sakPetal(loc));
            float w = clamp(px * dist * 25.0 * pow(1.0 / gRatio, lev), 0.05, 1.0);
            float fan = abs(fract(atan(loc.y, loc.x + 0.25) * mix(5.0, 12.0, k1)) - 0.5) * 2.0;
            float vein = smoothstep(1.0 - w - 0.25, 1.0, fan) * min(0.12 / w, 1.0);
            vec3 ink = mix(sakInk(0.86 + hue), sakInk(0.02 + hue), x);
            col = ink * (0.22 + 0.75 * key + 0.55 * back + 0.10 * note);
            col += sakInk(0.12 + hue) * vein * (0.15 + 0.35 * note);
            col += sakInk(0.40 + hue) * exp(-6.0 * x) * 0.5;
            col += mix(sakInk(0.10 + hue), vec3(1.0, 0.92, 0.95), 0.5) * rim * (0.25 + 0.7 * hat + 0.8 * ring);
        } else {
            col = sakInk(0.20) * (0.35 + 0.8 * key) + vec3(1.0, 0.85, 0.5) * (0.12 + 0.9 * hat);
        }
        col += sakInk(0.45) * pow(1.0 - ndv, 3.0) * 0.35;
        col *= ao;
        col *= exp(-0.05 * dist);
    } else {
        col = sakSky(rd, px);
        col += sakInk(0.95) * pow(max(dot(rd, sun), 0.0), 24.0) * 0.8;
        col += sakInk(0.98) * exp(-14.0 * near_) * 0.25;
    }
    if (gone > 0.0) col = mix(pool + col * wet, sakInk(0.55) * 0.22 + sakInk(0.98) * 0.10, haze);
    else if (mode == 0) col = mix(col, sakInk(0.55) * 0.22 + sakInk(0.98) * 0.10, 0.85 * exp(-30.0 * max(look.y, 0.0)));

    // Petals on the wind, between the eye and the tree and beyond it.
    float limit = min(first, mode > 0 && gone <= 0.0 ? t : 1e4);
    for (int i = 0; i < SA_FLYING; i++) {
        if (float(i) >= 14.0 + 14.0 * uSpawn) break;
        float fi = float(i);
        float a = fi * 2.39996;
        float life = fract(fi * 0.618 + 0.045 * gMt * (1.0 + 0.3 * fract(fi * 0.37)));
        float rr = 0.7 + 1.9 * fract(fi * 0.7548 + 0.1);
        float g = a + 0.22 * gMt + 1.4 * life + 0.5 * kick * pulse * 0.4;
        vec3 c = vec3(rr * cos(g), mix(2.9, 0.05, life) + 0.12 * sin(5.0 * life + fi), rr * sin(g));
        vec3 ax = normalize(vec3(sin(a + 1.9 * gMt * 0.5), cos(0.7 * gMt + fi), cos(a * 1.7 + 0.6 * gMt)));
        float q = dot(c - eye, ax) / (abs(dot(look, ax)) < 1e-3 ? 1e-3 : dot(look, ax));
        if (q < 0.2 || q > limit) continue;
        vec3 h = eye + look * q - c;
        vec3 bx = normalize(cross(ax, vec3(0.31, 0.2, 0.93)));
        float size = (0.10 + 0.07 * fract(fi * 0.41)) * (1.0 + 0.5 * uFrontLayer) * mix(0.7, 1.4, k2);
        vec2 l = vec2(dot(h, bx), dot(h, cross(ax, bx))) / size + vec2(0.5, 0.0);
        if (abs(l.x - 0.5) > 0.7 || abs(l.y) > 0.6) continue;
        float d = sakPetal(l);
        float w = px * q / size;
        float m = smoothstep(w, -w, d) * smoothstep(0.0, 0.08, life) * smoothstep(1.0, 0.92, life);
        vec3 c3 = mix(sakInk(0.90), sakInk(0.06), l.x) * (0.35 + 0.5 * abs(dot(ax, sun)));
        c3 += vec3(1.0, 0.9, 0.95) * smoothstep(-0.08, -0.01, d) * (0.25 + 0.6 * hat);
        col = mix(col, c3, m);
    }

    col *= 0.5 + 0.5 * clamp(uIntensity, 0.0, 2.0);
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.2), 0.0);
    col = 1.0 - exp(-1.9 * col);
    col = mix(col, col * col * (3.0 - 2.0 * col), 0.6);
    fragColor = vec4(grade(col), 1.0);
}
