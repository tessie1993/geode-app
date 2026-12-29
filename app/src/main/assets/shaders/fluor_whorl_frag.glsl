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
//#include lib_strata
//#include lib_fluor

// Fluor Whorl: a land made of fingerprints, under blacklight.
//
// Fractal family: a ridge field with half-turn defects whose every line is two lines when you come nearer, and each of
// those two. Glowing ridges run round the hearts of the print, close over them as loops, spiral into them as whorls and
// meet between them in deltas; every heart is a hill or a pit. Hearts part into two loops, wander and close again, and
// over each parted pair stand arches of light from one loop to the other.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         raises the hills; its clock carries the flight, and the ridges out of the hearts
//   kick         a swell runs outward from every heart at once, over the land and up the arches
//   snare        pulls the pairs of loops apart
//   mids         turn the pairs, so the whole print swims round them
//   hats         light runs along the ridges
//   notes        each heart is a note and burns when it sounds
//   build        bar by bar the land curls up at its sides and its lines part once more
//   drop         it has closed overhead: we fly inside a rolled up print, and the print is wound
//   section      the hues
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Swell, TEXTURE Fineness, FLOW Marbling, TONE Ink, BUILD Relief, SPACE Curl
//
// Speed runs the clocks. Morph parts the pairs, Warp and Turbulence bend the lines, Formula turns round whorls to six-sided ones,
// Spawn raises more arches, Fractal parts the lines once more, Front layer lifts the ridges, Back layer lights the sky,
// Soft shadows darken the grooves, Escape colour paints by how often a line has parted, Detail the search.
//
// Written from the geometry; no code was taken from any published shader.

#define WH_TAU 6.2831853
#define WH_STEPS 84
#define WH_ROWS 13
#define WH_WIDE 9.0
#define WH_DEEP 2.7
#define WH_INKS 12

vec3 gInk[WH_INKS];
vec4 gHeart[WH_ROWS * 3];   // where a heart is, and which way its two loops part
vec4 gKind[WH_ROWS * 3];    // how far they have parted, its height, its hue, its note
float gRow0;
float gCurl;
float gHill;
float gRidge;
float gFine;
float gSwim;
float gRing, gRingOn;
float gBend, gBendAt;
float gWind;
float gSplit;               // whether lines part where they spread (in the roll), or are let go broad (on the hills)
float gFacet;
float gAway;                // how far off the eye is: it sets how often the lines have parted

bool gPaint;                // whether land() is to find what only the colours need

float oF, oPhase, oLevel, oLine, oRingAt, oHue, oFineLine, oNote;
int oHeart;
vec2 oFrom;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}
float whHash(float n) { return fract(sin(n * 12.9898 + 4.1) * 4375.85); }

/** The sheet's own place under p: x across, y height over the unprinted land, z along. */
vec3 sheet(vec3 p) {
    float R = 1.0 / gCurl;
    vec2 v = vec2(p.x, R - p.y);
    return vec3(atan(v.x, v.y) * R, R - length(v), p.z);
}

/** One ridge profile: round backed, with a narrower groove. */
float ridge(float a) { float c = 0.5 + 0.5 * cos(a); return c * (2.0 - c); }

/** The height of the land at q, its lines on it. */
float land(vec2 q) {
    q.x += gWind * q.y;
    q += gBend * sin(q.yx * vec2(1.9, 2.0944) + vec2(gBendAt, 1.0 - gBendAt));
    float row = floor(q.y / WH_DEEP);
    float s = 0.0, amp = 0.0, most = 0.0;
    vec3 hues = vec3(0.0);
    vec2 g = vec2(0.0);
    for (int i = 0; i < 6; i++) {
        int k = clamp(int(row - gRow0) + i / 3, 0, WH_ROWS - 1) * 3 + i % 3;
        vec4 h = gHeart[k], kd = gKind[k];
        vec2 d = q - h.xy;
        d.x -= WH_WIDE * floor(d.x / WH_WIDE + 0.5);
        float a = kd.x;
        // Too far off to pull at the lines at all.
        if (!gPaint && max(abs(d.x), abs(d.y)) - a > 2.9) continue;
        vec2 e = d - h.zw * clamp(dot(d, h.zw), -a, a);
        float l = sqrt(dot(e, e) + 0.004);
        if (gFacet > 0.0) l = mix(l, sqrt(sqr(max(abs(e.x), 0.5 * abs(e.x) + 0.866 * abs(e.y))) + 0.004), gFacet);
        float w = exp(-5.0 * l);
        s += w; g += w / l * e; amp += w * kd.y;
        if (gPaint) hues += exp(-2.2 * l) * max(1.0 - abs(q.y / WH_DEEP - row - float(i / 3)), 0.0) * vec3(1.0, kd.zw);
        if (w > most) { most = w; oHeart = k; oFrom = d; }
    }
    float F = -log(s) * 0.2;
    g /= s; amp /= s;
    oF = F;
    float r = F - gRing;
    oRingAt = gRingOn * exp(-14.0 * r * r);
    float b = 1.0 + 1.5 * F * F;
    float H = gHill * amp / (b * b) * 1.15 + 0.20 * oRingAt;
    // The lines: as many as the eye can hold apart where it stands, and where they spread, twice as many.
    float slope = max(length(g), 0.06);
    float lev = clamp(gFine - log2(gAway) + gSplit * log2(gSplit < 0.0 ? sqrt(slope * slope + 0.05) : slope) + 0.35 * sin(2.0944 * q.x + 1.7 * q.y), 0.0, 6.0);
    float l0 = floor(lev), f = smoothstep(0.25, 0.75, lev - l0);
    float n = exp2(l0);
    float ph = WH_TAU * (F / 0.8 - gSwim);
    float rr = mix(ridge(n * ph), ridge(2.0 * n * ph), f);
    float wide = 0.8 * exp2(-lev) / slope;
    if (gPaint) {
        oHue = hues.y / hues.x; oNote = hues.z / hues.x;
        oPhase = n * ph; oLevel = lev; oLine = rr;
        oFineLine = mix(ridge(4.0 * n * ph), ridge(8.0 * n * ph), f);
    }
    return H + gRidge * min(wide, 0.4) * (rr - 0.5) * (1.0 + 0.8 * oRingAt);
}

float map(vec3 p) { vec3 q = sheet(p); return q.y - land(q.xz); }

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float hat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y, tt = uSoundTimeSped.z;
    float bars = SND_BAR_COUNT + SND_BAR_PHASE;
    float climb = SND_CLIMB * SND_IN_BUILD, drop = SND_IN_DROP;
    float pump = 2.0 * k0;

    float tone = 0.62 + 0.8 * (k3 - 0.5) + 0.15 * SND_SECTION_GLIDE - 0.02 * climb + 0.012 * bars + 0.20 * drop;
    for (int i = 0; i < WH_INKS; i++) {
        float t = float(i) / float(WH_INKS);
        vec3 c = 0.5 + 0.5 * cos(WH_TAU * (vec3(0.0, 0.33, 0.67) + t + tone));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.9);
        gInk[i] = mix(c, pal(t + tone), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    gCurl = mix(0.07, 0.20, k5) + 0.045 * climb;
    gCurl = mix(gCurl, WH_TAU / WH_WIDE, smoothstep(0.0, 0.85, drop));
    gHill = mix(0.12, 1.28, k4) * (0.80 + 0.45 * pump * bass) * (1.0 - 0.55 * drop);
    gRidge = 0.24 * (1.0 + 0.8 * uFrontLayer);
    gFine = 3.3 + 1.9 * (k1 - 0.5) + 0.12 * climb + 0.8 * uFractal;
    gSwim = (0.17 * bt + 0.06 * tt);
    gRing = 2.1 * (1.0 - sqrt(kick));
    gRingOn = pump * smoothstep(0.0, 0.30, kick) * smoothstep(1.0, 0.7, kick);
    gBend = 0.44 * k2 * k2 + 0.10 * (uWarp + uTurbulence) + 0.05 * mids * k2;
    gFacet = clamp(uFormula, 0.0, 1.0);
    gBendAt = 0.4 * mt;
    float shut = smoothstep(0.0, 0.85, drop);
    gWind = 0.42 * shut;
    gSplit = mix(0.75, -0.85, shut);

    // The flight: low over the land, weaving; inside the roll, along its middle.
    float z = 0.95 * bt + 0.8 * uCamDolly;
    float way = 0.5 * bars;
    vec3 ro = vec3(1.5 * sin(0.8 * way) * (1.0 - drop), 1.55 + 0.25 * sin(0.9 * way + 1.0) - 0.20 * drop, z);
    float pitch = mix(-0.52 + 0.14 * sin(0.7 * way), 0.06 * sin(way), drop), yaw = 0.35 * sin(0.8 * way + 0.9), roll = 0.22 * sin(0.6 * way);
    vec3 fw = vec3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch));
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.86, 0.60, drop) * mix(1.45, 0.62, k5);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));

    gRow0 = floor(ro.z / WH_DEEP) - 2.0;
    // Only the rows this ray can come over.
    float far_ = mix(15.0, 25.0, drop);
    // (The deepest pit is no deeper than this, so a ray that goes down has met the ground by then.)
    float down = min(far_, (ro.y + 0.75 * gHill + 0.3) / max(-rd.y, 1e-3));
    vec2 span = (vec2(min(rd.z, 0.0), max(rd.z, 0.0)) * down + ro.z + vec2(-1.0, 1.0) * (gBend + 0.05)) / WH_DEEP - gRow0;
    int first = clamp(int(floor(span.x)), 0, WH_ROWS - 1), last = clamp(int(floor(span.y)) + 1, 0, WH_ROWS - 1);
    for (int i = first * 3; i < last * 3 + 3; i++) {
        float row = gRow0 + float(i / 3), id = 3.0 * mod(row, 512.0) + float(i % 3);
        float note = sndChroma(mod(id * 7.0, 12.0));
        float h = whHash(id), h2 = whHash(id + 91.7);
        vec2 at = vec2((float(i % 3) + 0.5 * mod(row, 2.0)) * WH_WIDE / 3.0, row * WH_DEEP);
        at += 0.26 * vec2(sin(0.31 * mt + 9.0 * h), sin(0.27 * mt + 7.0 * h2));
        float a = WH_TAU * h2 + (h > 0.5 ? 1.0 : -1.0) * (0.16 * mt);
        float part = smoothstep(-0.35, 0.9, sin(0.45 * tt * (0.6 + 0.4 * h) + WH_TAU * h));
        gHeart[i] = vec4(at, cos(a), sin(a));
        gKind[i] = vec4(0.85 * part * (1.0 + 0.7 * uMorph) + 0.14 * pump * snare * part, h2 > 0.32 ? 0.65 + 0.5 * h : -0.55, floor(3.0 * h) * 0.13, note * note * live);
    }

    float most = clamp(uSteps * 0.62, 40.0, float(WH_STEPS));
    float t = 0.15, hitT = -1.0, used = 0.0, eps = 0.001, tOver = 0.0, tIn = 0.0, dOver = 0.0, dIn = 0.0; int halved = 0, side = 0;
    vec3 nrm = vec3(0.0), base = ro, p = ro, arch = vec3(0.0);
    float sHue = 0.0, sNote = 0.0, sFine = 0.0, sF = 0.0, sPhase = 0.0, sLevel = 0.0, sLine = 0.0, sRing = 0.0;
    vec2 sFrom = vec2(0.0);
    int tap = -1;
    gPaint = false;
    float archHue = 0.0;
    for (int i = 0; i < WH_STEPS + 6; i++) {
        vec3 kx = vec3(0.0);
        if (tap >= 0 && tap < 4) {
            kx = vec3(tap == 0 || tap == 3 ? 1.0 : -1.0, tap == 2 || tap == 3 ? 1.0 : -1.0, tap == 1 || tap == 3 ? 1.0 : -1.0);
            p = base + kx * eps;
        } else if (tap < 0) { p = ro + rd * t; gAway = max(t, 0.4); }
        float d = map(p);
        if (tap == -2) {
            // Under the ground: back to it, by where a line between the two depths would cross it.
            if (d < 0.0) { tOver = t; dOver = d; if (side < 0) dIn *= 0.5; side = -1; } else { tIn = t; dIn = d; if (side > 0) dOver *= 0.5; side = 1; }
            if (++halved < 6) { t = mix(tIn, tOver, dIn / (dIn - dOver)); continue; }
            d = 0.0;
        }
        if (tap == 9) {
            // Once more where it was hit, for what the colours need.
            base = p; tap = 0; gPaint = false;
            sF = oF; sPhase = oPhase; sLevel = oLevel; sLine = oLine; sRing = oRingAt; sHue = oHue; sNote = oNote; sFine = oFineLine; sFrom = oFrom;
            continue;
        }
        if (tap >= 0) { nrm += kx * d; if (++tap > 3) { nrm = normalize(nrm); break; } continue; }
        used += 1.0;
        if (d < 0.0 && tap == -1 && used > 1.0) { tap = -2; tOver = t; dOver = d; t = mix(tIn, tOver, dIn / (dIn - dOver)); continue; }
        if (d < 0.6 * px * t) {
            hitT = t; tap = 9; eps = 1.2 * px * t + 0.0005; gPaint = true;
            continue;
        }
        // The arches from loop to loop.
        vec3 q = sheet(p);
        vec4 h = gHeart[oHeart]; vec4 kd = gKind[oHeart];
        float u = dot(oFrom, h.zw), v = dot(oFrom, vec2(-h.w, h.z));
        float foot = gHill * kd.y * 0.8, yy = q.y - foot, up_ = max(yy, 0.0), close_ = 1e3;
        for (int j = 0; j < 3 + int(2.0 * uSpawn + 0.5); j++) {
            float R = kd.x * (1.0 + (0.20 + 0.12 * drop) * float(j)), lean = (float(j) - 1.0) * 0.45;
            float a = length(vec2(length(vec2(u, up_ * (1.0 + 1.1 * drop))) - R, v - lean * up_));
            close_ = min(close_, a);
            // Further off it cannot be seen, and hearts that have not parted bear none.
            if (a > 0.5 || kd.x < 0.12) continue;
            float run = 0.5 + 0.5 * sin(5.0 * atan(up_, u) - 5.0 * tt + 2.0 * float(j) + 6.0 * sF);
            float g = smoothstep(0.020 + 0.022 * drop + 1.5 * px * t, 0.004, a) * 1.3 + 0.10 * exp(-a * 11.0);
            arch[j % 3] = max(arch[j % 3], g * smoothstep(0.12, 0.35, kd.x) * (0.45 + run * run * (0.6 + hat)) / (1.0 + (0.012 + 0.03 * drop) * t * t));
        }
        archHue = kd.z;
        tIn = t; dIn = d;
        // Longer steps while the ground is well below.
        t += min(d * mix(0.62, 0.50, drop) * (1.0 + 0.4 * smoothstep(0.25, 0.6, d)), max(0.95 * close_, 0.03 + 0.008 * t));
        if (t > far_ || used > most) { if (drop > 0.0) { hitT = min(t, far_); tap = 9; eps = 1.2 * px * t; gPaint = true; continue; } break; }
    }

    // The sky: the same lines, far off and slow.
    vec3 w = rd * 1.7 + vec3(0.0, 0.0, 0.12 * bt);
    for (int i = 0; i < 3; i++) w += (0.5 + 0.2 * uWarp) * sin(w.yzx * (1.3 + 0.5 * float(i)) + vec3(0.21 * mt, 1.7, 0.13 * tt));
    float sk = 0.5 * (w.x + w.y);
    float sp = WH_TAU * (3.2 * sk - gSwim), sn = 0.5 + 0.5 * sin(1.3 * w.z + 0.8 * w.x);
    float sl = mix(ridge(2.0 * sp), ridge(4.0 * sp), smoothstep(0.35, 0.65, sn));
    vec3 sky = ink(0.52 + 0.10 * sin(1.7 * sk)) * (0.04 + 0.16 * sl * sl)
        + ink(0.40 + 0.12 * sin(w.y)) * smoothstep(0.86, 1.0, sl) * (0.18 + 0.30 * sn);
    sky *= 1.0 + 0.8 * uBackLayer;

    // In the roll the arches are ridges that have let go of the wall, and wear its hues.
    float arcs = mix(0.42, 0.05, drop);
    vec3 col = sky;
    if (hitT > 0.0) {
        float note = sNote;
        float hue = sHue + uEscapeColor * 0.16 * (sLevel - 2.0);
        float ndv = clamp(dot(nrm, -rd), 0.0, 1.0);
        float seen = smoothstep(0.02, 0.25, ndv);
        // Light that runs along the ridges, each its own way.
        float a = atan(sFrom.y, sFrom.x), lane = floor(sPhase / WH_TAU + 0.5);
        float run = fract(a / WH_TAU * (2.0 + mod(lane, 3.0)) + 0.35 * tt * (mod(lane, 2.0) * 2.0 - 1.0) + 0.37 * lane);
        float bead = smoothstep(0.72, 0.97, run) * smoothstep(1.0, 0.985, run);
        vec3 line = ink(hue + 0.05 * sin(1.3 * sF - gSwim));
        vec3 key = normalize(rt * 0.6 + up * 0.7 - fw * 0.5);
        float lit = max(dot(nrm, key), 0.0);
        float groove = mix(1.0, smoothstep(0.0, 0.6, sLine), 0.55 + 0.45 * uShadow);
        float crest = pow(1.0 - sqrt(max(1.0 - sLine, 0.0)), 4.0), body = smoothstep(0.15, 0.7, sLine);
        float near_ = smoothstep(7.0, 2.0, hitT / (0.6 + 0.8 * k1));
        float hair = mix(0.6, smoothstep(0.35, 0.95, sFine), near_);
        col = ink(0.55) * ink(0.55) * (0.04 + 0.30 * lit) * groove;
        // The back of a ridge is dark enamel combed with finer ridges; its crest is the light.
        col += line * line * (0.03 + 0.34 * lit) * body * (0.25 + 0.75 * hair);
        col += ink(hue + 0.16) * hair * body * (1.0 - crest) * near_ * 0.40;
        col += mix(line, vec3(1.0), 0.12) * crest * (0.45 + 0.75 * hair) * seen * (0.85 + 1.2 * note * pump + 1.3 * sRing + 1.4 * hat * bead);
        col += ink(0.30) * pow(1.0 - ndv, 3.0) * 0.5 * groove;
        col += vec3(1.0, 0.95, 0.9) * pow(max(dot(reflect(rd, nrm), key), 0.0), 40.0) * 0.5;
        // The heart itself glows.
        col += ink(hue + 0.4) * exp(-9.0 * max(sF, 0.0)) * (0.5 + 1.2 * note * pump);
        float fog = 1.0 - exp(-mix(0.010, 0.0045, shut) * hitT * hitT);
        col = mix(col, mix(sky + ink(0.45) * 0.10, ink(0.50) * 0.05, shut), fog);
    }
    col += (ink(archHue + arcs) * arch.x + ink(archHue + arcs + 0.08) * arch.y + ink(archHue + arcs + 0.16) * arch.z) * (0.9 - 0.2 * drop + 0.5 * kick * pump);

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.35;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.25), 1.0);
}
