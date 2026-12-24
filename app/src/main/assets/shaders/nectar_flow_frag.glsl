#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp int;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_palette
//#include lib_scene_grade

// Nectar Flow: streams of honey that fold themselves into loops round loops, a flower laid on a pool.
//
// Fractal family: rosettes of loops, ring within ring, among a folded crowd of the same at two smaller sizes.
// A thin stream of honey cannot stop when it lands: it bends into a loop, and as the landing wanders each loop is laid
// half over the last, until the ring closes and the next begins. Three streams weave about one another as they fall.
// Light goes through the honey, takes its colour, and falls on the pool; the pool mirrors it, and rings from the foot of
// every stream cross one another there.
//
// THE DROP lets go of the ground: the honey is drawn out into long free coils, whose thread is a coil, whose thread is a
// coil again, and the eye hangs among them.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       thickens the thread
//   kick       a drop runs down the streams, and the rings on the pool swell
//   snare      a wave runs outward through the rosette and lights it
//   mids       turn the rings of loops as fast as they play, and open the loops wider the louder they are
//   notes      each lights its own loops from inside
//   hats       glints on the wet skin
//   build      bar by bar another ring of loops is laid round the others, and the thread begins to curl
//   drop       free coils of coils of coils
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Pour, TEXTURE Curl, FLOW Loops, TONE Nectar, BUILD Rosette, SPACE Crowd
//
// Speed runs the clocks. Morph swings the loops, Warp leans the streams, Turbulence ripples the pool, Spawn thickens the
// crowd, Fractal curls the thread, Front layer clears the honey, Back layer lights the far threads, Detail the marching.
//
// Written from the geometry of liquid ropes; no code was taken from any published shader.

#define NF_TAU 6.2831853
#define NF_INKS 12
#define NF_STEPS 96

vec3 gInk[NF_INKS];
vec3 gEye;
vec4 gRing[4];      // of each ring of loops: its radius, theirs, how high it lies, how far it has turned
vec2 gStep[4];       // the turn from one loop of it to the next
vec3 gReach;         // how far a flower of each size reaches
vec2 gFoot[6];       // where the greater streams land
float gLaidOut[4];  // how much of it has been laid
float gWide;        // radius of the coil
float gPitch;       // from turn to turn
float gFat;         // radius of the thread
float gLaid;        // turns laid so far
float gSwing;       // how far the landing wanders
float gRatio;       // how many wanderings to the turn
float gMelt;
float gFloor;
float gApart;       // from a heap to the ring of smaller ones
float gLean;
float gFree;
float gDrip;
float gDripOn;
float gRipple;
float gWave;
float gWaveOn;
float gLoopCurl;
float gNearHoney;   // how far the honey is, whatever the pool does
vec3 gCurl;         // radius of the coil in the thread, of the one in that, and turns
// What the last look saw.
float gTurnAt;
float gWho;
float gMark;
int gLevels;        // how many sizes of flower are looked for
float gWet;
float gBorder;      // how far on the next heap's ground begins

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

float hash(float n) {
    return fract(sin(n * 12.9898) * 43758.5453);
}

/**
 * A point `off` turns away, along the axis, from the thread of a coil of radius R and pitch P.
 * x: how far that is across the thread; y: how many turns further along the thread its nearest place lies.
 */
vec2 across(float off, float R, float P) {
    float round_ = NF_TAU * R, l2 = P * P + round_ * round_ + 1e-6;
    return off * vec2(P * round_ / sqrt(l2), P * P / l2);
}

/** A free coil of coils of coils about the y axis. */
float freeCoil(vec3 p, float r, float phi, float seed, int lvl) {
    float R = gWide, P = gPitch, clear_ = r - R * (1.0 + gSwing) - gCurl.x - 0.15;
    if (lvl == 0 && clear_ > 0.2) return clear_;
    float u = p.y / P + gLaid * (1.0 + 0.3 * seed) + 9.0 * seed - phi, k = floor(u + 0.5), off = u - k;
    vec2 by = across(off, R, P);
    float turn = k + phi + by.y, at = turn;
    vec2 a = vec2(r - R * (1.0 + gSwing * cos(NF_TAU * gRatio * turn)), by.x);
    float d = length(a), c1 = lvl < 2 ? gCurl.x : 0.0;
    if (c1 > 0.002) {
        float psi = atan(a.y, a.x) / NF_TAU, v = gCurl.z * at - psi, kk = floor(v + 0.5), pp = length(vec2(NF_TAU * R, P)) / gCurl.z;
        by = across(v - kk, c1, pp);
        a = vec2(d - c1, by.x);
        d = length(a);
        if (lvl == 0 && gCurl.y > 0.002) {
            at = kk + psi + by.y;
            psi = atan(a.y, a.x) / NF_TAU;
            v = 13.0 * at - psi;
            a = vec2(d - gCurl.y, across(v - floor(v + 0.5), gCurl.y, length(vec2(pp, NF_TAU * c1)) / 13.0).x);
            d = length(a);
        }
    }
    gTurnAt = turn * 2.0;
    return d - gFat * 0.5;
}

/** The honey laid on the pool about the y axis, and the streams that feed it. y is counted from the pool. */
float rosette(vec3 p, float r, float phi, float seed, int lvl) {
    float best = 9.0, second = 9.0, mark = 0.0, alpha = 0.0;
    vec2 cut = vec2(0.0), on_ = vec2(1.0, 0.0);
    int rings = lvl == 0 ? 4 : 3 - lvl;
    // From afar the whole flower is one low disc.
    float disc = max(p.y - 0.48, r - (lvl == 0 ? gReach.x : lvl == 1 ? gReach.y : gReach.z));
    if (disc > 0.12) {
        best = disc;
        rings = 0;
    }
    for (int k = 0; k < rings; k++) {
        float on = lvl == 0 ? gLaidOut[k] : 1.0;
        if (on < 0.02) continue;
        vec4 g = gRing[k];
        float n = 5.0 + 2.0 * float(k), away = abs(r - g.x) - g.y - 0.1;
        if (away > best) continue;
        float turn = (phi + g.w * (0.7 + 0.6 * seed)) * n, id = floor(turn + 0.5), a0 = (turn - id) * NF_TAU / n;
        vec2 dir = r * vec2(cos(a0), sin(a0)), step_ = gStep[k];
        for (int j = -1; j < 2; j++) {
            // One loop: a ring, tilted so that it lies half on the next and half under the last.
            float name = mod(id + float(j), n), sj = step_.y * float(j), cj = j == 0 ? 1.0 : step_.x;
            vec2 q = vec2(dir.x * cj + dir.y * sj - g.x, dir.y * cj - dir.x * sj);
            float B = g.y * (1.0 + 0.16 * sin(2.4 * name + 5.0 * seed + 3.0 * float(k)));
            float l = length(q);
            vec2 c = vec2(l - B, p.y - g.z - 0.17 * q.y - 0.05 * q.x);
            float d = length(c) - gFat * (0.72 + 0.10 * float(k)) * on;
            if (d < best) {
                second = best;
                best = d;
                cut = c;
                mark = name + 5.0 * float(k);
                on_ = q;
            } else second = min(second, d);
        }
    }
    if (gLoopCurl > 0.002 && lvl < 2 && best < 0.12) {
        // The thread of the nearest loop may be a coil itself.
        alpha = atan(on_.y, on_.x) / NF_TAU;
        float l = length(cut), v = 14.0 * alpha - atan(cut.y, cut.x) / NF_TAU, B = gRing[int(mark / 5.0) < 1 ? 0 : 1].y;
        best = min(best + gFat * 0.45, length(vec2(l - gLoopCurl, across(v - floor(v + 0.5), gLoopCurl, NF_TAU * B / 14.0).x)) - 0.55 * gFat);
    }
    best = smin(best, second, gMelt);
    // The streams, weaving as they fall, closer the lower they are.
    float drip = p.y - gDrip, fat = gFat * (0.55 + 0.25 * exp(-3.0 * p.y)) * (1.0 + 0.8 * gDripOn * exp(-9.0 * drip * drip));
    int many = lvl == 0 ? 3 : 1;
    if (r - 0.05 - (lvl == 0 ? 0.11 : 0.03) * p.y * (1.0 + gLean) - fat > best + 0.05) many = 0;
    vec2 here = r * vec2(cos(phi * NF_TAU), sin(phi * NF_TAU));
    for (int i = 0; i < many; i++) {
        float a = NF_TAU * float(i) / 3.0 + 2.6 * p.y * (i == 2 ? -0.7 : 1.0) + 2.2 * gLaid + 6.0 * seed;
        float w = 0.05 + (lvl == 0 ? 0.11 : 0.03) * p.y * (1.0 + gLean * sin(2.0 * p.y + float(i)));
        vec2 at = w * vec2(cos(a), sin(a)), q = here - at;
        float d = max(length(q) * 0.90 - fat, 0.05 - p.y - fat);
        if (d < best) mark = 30.0 + 4.0 * float(i);
        best = smin(best, d, 0.05);
    }
    gTurnAt = mark;
    return best;
}

float map(vec3 p) {
    float scale = 1.0, best = 1e5, who = 0.0;
    gWet = 0.0;
    gBorder = 9.0;
    // Close to the eye every thread thins away to nothing.
    float thinner = 0.075 * smoothstep(1.15, 0.45, length(p - gEye)), ground = p.y - gFloor, pool = 0.0;
    vec2 flat_ = p.xz;
    p.y = ground;
    for (int lvl = 0; lvl < 3; lvl++) {
        float seed = hash(who + 0.37 * float(lvl) + 0.11);
        float r = length(p.xz), ang = atan(p.z, p.x), d = 9.0, mark = 0.0;
        float bound = (r - (lvl == 0 ? gReach.x : lvl == 1 ? gReach.y : gReach.z) - 0.2) * scale;
        if (gFree < 0.999 && bound < best) {
            d = rosette(p, r, ang / NF_TAU, seed, lvl);
            mark = gTurnAt;
        }
        if (gFree > 0.001 && (r - 1.8) * scale < best) {
            float c = freeCoil(p + vec3(0.0, gFloor / scale, 0.0), r, ang / NF_TAU, seed, lvl) + 0.7 * gFat * (1.0 - gFree);
            if (c < d) mark = gTurnAt;
            d = smin(c, d + 0.13 * gFree, 0.05);
        }
        d *= scale;
        if (d < best) {
            gMark = mark;
            gWho = who + float(lvl);
        }
        best = smin(best, d, 0.03 * scale);
        if (lvl >= gLevels - 1) break;
        // On to the ring of smaller ones.
        float many = lvl == 0 ? 5.0 : 4.0, id;
        ang += 0.7 * float(lvl) + 0.35 + 2.0 * seed;
        id = floor(ang / NF_TAU * many + 0.5);
        ang -= id * NF_TAU / many;
        gBorder = min(gBorder, scale * (r * sin(max(0.5 * NF_TAU / many - abs(ang), 0.0)) + (lvl == 0 ? 0.22 : 0.35)));
        id = mod(id, many);
        who += 1.7 + id * 2.3;
        p = vec3(r * cos(ang) - gApart * (1.0 + 0.16 * sin(2.4 * id + 1.0)), p.y, r * sin(ang)) / 0.42;
        scale *= 0.42;
    }
    best += thinner;
    gNearHoney = best;
    if (ground < 0.05) {
        // Rings spread from the foot of every greater stream and cross.
        for (int i = 0; i < 6; i++) {
            float fi = float(i), l = length(flat_ - gFoot[i]), foot = i == 0 ? 1.0 : 0.5;
            pool += gRipple * (1.0 + 1.2 * gDripOn) * sin((i == 0 ? 15.0 : 22.0) * l - 6.0 * gLaid - fi) * smoothstep(0.0, 0.8 * foot, l) * foot / (0.6 + l);
        }
    }
    float plane = ground - pool;
    if (plane < best) gWet = 1.0;
    return smin(best, plane, 0.05);
}

/** Far off: threads of every nectar falling, winding a little, before a warm light. */
vec3 beyond(vec3 d, float soft) {
    float a = atan(d.z, d.x) / NF_TAU, el = d.y;
    vec3 c = mix(ink(0.52), ink(0.12), smoothstep(-0.5, 0.45, el + 0.12 * sin(NF_TAU * 2.0 * a + 0.2 * gLaid))) * (0.16 + 0.55 * exp(-7.0 * (el - 0.05) * (el - 0.05)));
    for (int j = 0; j < 3; j++) {
        float fj = float(j), n = 61.0 - 17.0 * fj, x = a * n + 0.25 * fj;
        float id = mod(floor(x), n), h = hash(id + 31.0 * fj);
        float loose = smoothstep(0.5, -0.3, el - 0.5 * h) * (1.0 - 0.7 * gFree);
        float ph = el * (30.0 + 24.0 * h) + NF_TAU * h + 1.7 * gLaid, u = fract(x) - 0.5 - 0.035 * loose * sin(ph) - 0.10 * sin(3.0 * el + NF_TAU * h);
        float wide = 0.04 + 0.06 * h, line = smoothstep(wide * (1.0 + 2.0 * soft), 0.35 * wide * (1.0 - soft), abs(u)) * (1.0 - 0.6 * soft);
        float lit = 0.35 + 0.65 * smoothstep(0.4, -0.2, u / wide) + 0.6 * pow(0.5 + 0.5 * sin(9.0 * el + 2.2 * gLaid + 6.0 * h), 6.0);
        c = mix(c, ink(0.08 + 0.62 * h) * lit * (0.45 + 0.2 * fj) * (1.0 + uBackLayer), line * 0.70);
        c += ink(0.08 + 0.62 * h) * 0.06 / (0.12 + u * u * 14.0) * (1.0 - line);
    }
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = clamp(SND_PRESENCE, 0.0, 1.0), pump = 2.0 * k0;
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * live;
    float mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.5);
    float climb = min(SND_CLIMB, 4.5), sect = SND_SECTION_GLIDE;
    float free_ = smoothstep(0.0, 1.0, SND_IN_DROP), rise = smoothstep(0.5, 4.2, climb) * (1.0 - free_);

    float tone = 0.82 + 0.66 * (k3 - 0.5) + 0.12 * sect + 0.010 * bars + 0.30 * free_;
    for (int i = 0; i < NF_INKS; i++) {
        float x = float(i) / float(NF_INKS);
        float t = tone + 0.13 * smoothstep(0.0, 0.25, x) + 0.27 * smoothstep(0.30, 0.50, x) + 0.22 * smoothstep(0.62, 0.75, x) + 0.38 * smoothstep(0.85, 1.0, x);
        vec3 c = 0.5 + 0.5 * cos(NF_TAU * (vec3(0.0, 0.31, 0.62) + t));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        gInk[i] = mix(c, pal(t), mix(0.2, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    gFree = free_;
    gWide = 1.05 * mix(0.75, 1.25, k4);
    gFat = mix(0.062, 0.060, free_) * (1.0 + 0.16 * pump * (bass - 0.45));
    gPitch = 1.55;
    gLaid = 0.42 * mt + 0.12 * bars;
    float loops = mix(0.62, 1.30, k2) * (1.0 + 0.10 * (mids - 0.45)) * (1.0 + 0.10 * sin(0.9 * bars) + 0.25 * uMorph);
    float grown = mix(0.80, 1.22, k4);
    gWave = mix(1.7, 0.0, sqrt(snare));
    gWaveOn = pump * smoothstep(0.02, 0.4, snare);
    for (int k = 0; k < 4; k++) {
        float fk = float(k), on = k < 2 ? 1.0 : smoothstep(1.5 * fk - 2.9, 1.5 * fk - 1.2, climb + 0.9 * (k4 - 0.5) + (k == 2 ? 0.5 + 0.4 * sin(0.9 * bars) : 0.0));
        float A = k == 0 ? 0.20 : k == 1 ? 0.46 : k == 2 ? 0.80 : 1.16, B = k == 0 ? 0.17 : k == 1 ? 0.25 : k == 2 ? 0.31 : 0.29;
        float lift = gWaveOn * exp(-14.0 * (A - gWave) * (A - gWave));
        gStep[k] = vec2(cos(NF_TAU / (5.0 + 2.0 * fk)), sin(NF_TAU / (5.0 + 2.0 * fk)));
        gLaidOut[k] = on * (1.0 + 0.25 * lift);
        gRing[k] = vec4(A * grown * mix(0.75, 1.0, on), B * loops * grown * mix(0.6, 1.0, on), 0.09 + 0.075 * (3.0 - fk) * (0.5 + 0.5 * rise) + 0.03 * lift, (k % 2 == 0 ? 0.16 : -0.11) * gLaid * (1.0 + 0.6 / (1.0 + fk)) + 0.13 * fk);
    }
    gReach = vec3(0.0);
    for (int k = 0; k < 4; k++) {
        float reach = gRing[k].x + 1.16 * gRing[k].y + 0.10;
        if (gLaidOut[k] > 0.02) gReach.x = max(gReach.x, reach);
        if (k < 2) gReach.y = max(gReach.y, reach);
        if (k < 1) gReach.z = reach;
    }
    gSwing = 0.06 + 0.10 * uMorph;
    gRatio = 0.382;
    gMelt = 0.035 * exp2(3.0 * (0.5 - k1));
    gLoopCurl = 0.045 * smoothstep(0.5, 1.0, k1) + 0.022 * smoothstep(3.0, 4.2, climb) + 0.02 * uFractal;
    gFloor = -3.4 * free_;
    gApart = mix(1.80 + 0.45 * rise, 2.10, free_) * mix(1.25, 0.88, k5) * (1.0 - 0.1 * uSpawn);
    for (int i = 0; i < 6; i++) {
        float fi = float(i), a = (fi - 1.0) * NF_TAU / 5.0 - 0.35 - 2.0 * hash(0.11);
        gFoot[i] = i == 0 ? vec2(0.0) : gApart * (1.0 + 0.16 * sin(2.4 * (fi - 1.0) + 1.0)) * vec2(cos(a), sin(a));
    }
    gLean = 0.25 + 0.8 * uWarp;
    gCurl = vec3(0.16 + 0.28 * k1, 0.052 * smoothstep(0.0, 0.5, k1), 14.0);
    gDrip = mix(3.0, -0.2, sqrt(kick));
    gDripOn = pump * smoothstep(0.02, 0.4, kick) * (1.0 - 0.6 * free_);
    gRipple = 0.0055 + 0.02 * uTurbulence;

    // The eye: now low among the small heaps, now above the coil looking down on its loops.
    float az = 0.42 * bars + 0.5, high = mix(mix(0.66 + 0.24 * sin(1.05 * bars - 0.9), 0.72, rise), 0.10, free_);
    float dist = mix(3.05 + 0.25 * sin(0.8 * bars), 2.6, free_) * exp2(0.7 * (k5 - 0.5));
    vec3 ro = dist * vec3(cos(high) * cos(az), sin(high), cos(high) * sin(az));
    ro.y += 0.18;
    vec3 side = vec3(-sin(az), 0.0, cos(az));
    float off = sin(0.8 * bars + 1.6);
    vec3 aim = side * 0.45 * off + vec3(0.0, mix(0.10, 0.0, free_), 0.0);
    vec3 fw = normalize(aim - ro);
    float roll = mix(0.10 * sin(0.5 * bars), 0.75, free_);
    vec3 rt = normalize(cross(fw, vec3(0.0, 1.0, 0.0) + side * roll));
    vec3 up = cross(rt, fw);
    float focal = mix(2.0, 1.5, free_) * mix(0.75, 1.0, smoothstep(0.45, 1.0, uSceneView.x));
    gEye = ro;
    vec3 rd = normalize(uv.x * rt + uv.y * up + focal * fw);
    float px = 2.0 / (uResolution.y * focal);

    vec3 lamp = normalize(vec3(cos(az + 2.3), 0.85, sin(az + 2.3)));
    vec3 col = vec3(0.0), weight = vec3(1.0);
    // Twice at most: what the eye sees, and what the pool shows it.
    for (int pass = 0; pass < 2; pass++) {
        // What the pool shows is looked at less closely.
        gLevels = pass == 0 ? 3 : 2;
        // One loop looks everywhere: along the ray, then about the point it met, then into the honey.
        float t = pass == 0 ? 0.15 : 0.03, there = 0.0, turnAt = 0.0, who = 0.0, wet = 0.0, deep = 0.0, lit = 0.0, whoLit = 0.0, nearLit = 0.0;
        int most = int(clamp(uSteps * (pass == 0 ? 0.66 : 0.26), 24.0, float(NF_STEPS))), look = 0, i0 = 0;
        vec3 p = ro, q = ro + rd * t, n = vec3(0.0), in_ = rd;
        for (int i = 0; i < NF_STEPS + 7; i++) {
            float d = map(q);
            if (look == 0) {
                float eps = px * (t + (pass == 1 ? 2.0 : 0.0)) * 0.7;
                if (d < eps || i0 >= most) {
                    if (d > 14.0 * eps) break;
                    p = q;
                    there = 1.0;
                    turnAt = gMark; who = gWho; wet = gWet; nearLit = gNearHoney;
                    look = 1;
                    q = p + 0.003 * vec3(1.0, -1.0, -1.0);
                    continue;
                }
                t += pass == 0 ? min(d * 0.85, gBorder) : d * 0.85;
                i0++;
                if (t > (pass == 0 ? 11.0 : 3.5)) break;
                q = ro + rd * t;
            } else if (look < 5) {
                vec3 e = look == 1 ? vec3(1.0, -1.0, -1.0) : look == 2 ? vec3(-1.0, -1.0, 1.0) : look == 3 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
                n += e * d;
                look++;
                if (look < 5) {
                    e = look == 2 ? vec3(-1.0, -1.0, 1.0) : look == 3 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
                    q = p + 0.003 * e;
                } else {
                    n = normalize(n + 1e-6);
                    in_ = refract(rd, n, 0.69);
                    if (pass == 1) {
                        deep = 0.4;
                        lit = 0.8;
                        break;
                    }
                    if (wet > 0.5) {
                        // The pool has no inside to look into, only a shade upon it.
                        q = p + lamp * 0.20;
                        look = 6;
                        continue;
                    }
                    q = p + in_ * 0.075;
                }
            } else if (look == 5) {
                deep = clamp(0.5 - d / 0.07, 0.0, 1.0);
                q = p + lamp * 0.20;
                look = 6;
            } else {
                lit = clamp(0.35 + (wet > 0.5 ? gNearHoney : d) / 0.20, 0.0, 1.0);
                whoLit = gWho;
                break;
            }
        }
        vec3 back = vec3(0.0), through = vec3(0.0), mirror = vec3(0.0);
        for (int j = 0; j < 3; j++) {
            vec3 d = j == 0 ? rd : j == 1 ? in_ : reflect(rd, n);
            if (j > 0 && there < 0.5) break;
            if (there > 0.5 && ((wet > 0.5 && (j == 1 || (j == 2 && pass == 0))) || (j == 0 && t < 2.5))) continue;
            vec3 c = beyond(d, j == 1 ? 1.0 : 0.25);
            if (j == 0) back = c; else if (j == 1) through = c; else mirror = c;
        }
        back *= 1.0 - 0.45 * gFree;
        if (there < 0.5) {
            col += weight * back;
            break;
        }
        float facing = clamp(-dot(n, rd), 0.0, 1.0), fres = 0.04 + 0.96 * pow(1.0 - facing, 5.0);
        bool pool = wet > 0.5;
        // Which nectar: amber at the heart, rose further out; every stream and every smaller flower has its own.
        float w = pool ? whoLit : who, m = pool ? 7.0 : turnAt;
        float hue = (w < 0.5 ? 0.0 : 0.62 * hash(w * 3.1 + 0.2)) + mix(m > 29.0 ? 0.055 * (m - 30.0) : 0.013 * m, 0.40 * (0.5 + 0.5 * sin(NF_TAU * m)), gFree);
        vec3 honey = ink(hue), dark = ink(hue + 0.16);
        float wrap = 0.5 + 0.5 * dot(n, lamp), away = exp(-0.016 * max(t - 2.5, 0.0) * max(t - 2.5, 0.0));
        vec3 h = reflect(rd, n), body;
        float gl = max(dot(h, lamp), 0.0), gl2 = max(dot(h, normalize(vec3(-lamp.z, 0.5, lamp.x))), 0.0);
        if (pool) {
            // The pool is deep and dark; where light has come through honey it carries its colour to the pool's floor.
            float shade = 1.0 - lit, glow = exp(-5.0 * max(nearLit, 0.0)) * smoothstep(0.45, 0.10, nearLit);
            body = ink(0.50) * (0.10 + 0.10 * wrap) + honey * (0.34 * shade * shade + 0.22 * glow) * (0.6 + 0.8 * honey);
            body += vec3(1.0, 0.95, 0.85) * 0.5 * pow(gl, 90.0);
            col += weight * mix(back, body, away);
            weight *= away * clamp(fres + 0.30, 0.0, 0.85);
            if (pass == 1) {
                col += weight * mirror;
                break;
            }
            ro = p + n * 0.01;
            // The small waves bend the picture, but not so far that it tears.
            rd = reflect(rd, normalize(mix(vec3(0.0, 1.0, 0.0), n, 0.28)));
            continue;
        }
        // Thin honey lets the light through, thick honey keeps its colour.
        float caught = 0.5 + 0.5 * dot(in_, lamp);
        caught *= caught;
        body = mix(honey * (0.25 + 1.2 * through), dark * dark * 0.30, deep) * (1.0 + 0.3 * uFrontLayer);
        body += mix(dark, honey, wrap) * (0.04 + 0.55 * wrap * wrap * lit);
        body += ink(hue + 0.98) * caught * caught * (0.35 + 1.3 * lit) * (1.0 - 0.5 * deep);
        body += honey * (0.35 + 0.65 * honey) * lit * pow(1.0 - facing, 2.0) * 0.6;
        body += ink(hue + 0.45) * pow(1.0 - facing, 2.5) * 0.55 * gFree;
        float note = sndChroma(mod(floor(m), 12.0)), rr = length(p.xz) - gWave;
        note *= note * live * pump;
        body += ink(hue + 0.10) * (note * (0.25 + 0.5 * deep) + 0.5 * gWaveOn * exp(-16.0 * rr * rr) * (1.0 - gFree));
        body += vec3(1.0, 0.95, 0.85) * (pow(gl, 90.0) * (1.1 + 1.6 * hat) + 0.22 * pow(gl, 12.0) + 0.5 * pow(gl2, 40.0) * (0.5 + hat)) * (0.3 + 0.7 * lit);
        body = mix(body, mirror * 1.5, clamp(fres + 0.06, 0.0, 1.0));
        col += weight * mix(back, body, away);
        break;
    }

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.7;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.2), 1.0);
}
