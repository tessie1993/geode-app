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

// Flame Lotus: a lotus of seven rings of petals on a dark pond, burning at the heart, with a fleet on fire behind it.
//
// Fractal family: the phoenix Julia set (z -> z*z + c + p times the z before it), and the burning ship.
//
// THE FLOWER is seven nested shells, each a piece of a ball whose curve is free, from a closed bud through a cup to
// flat and past flat, so that it opens by bending alone. A shell is cut into petals, and every petal is a window on
// the phoenix set: its level lines are the veins, its inside the inlay, and where TEXTURE asks for it, holes. The set
// walks as the mids play, and the burning ship's fold can be laid over it, more or less, which turns lace to thorns.
// THE SHORE is the burning ship fractal itself, a fleet at anchor all round the horizon, sending up sheets of fire.
// THE POND carries one marbled liquid, warp fed by warp, that is the sky as well, and leaves with forking veins.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         the petals bend open
//   kick         a ring of light runs out through petals, pond and leaves alike
//   snare        the burning ship's fold bites into the lace
//   notes        light the petals, each its own
//   pitch        how high the feather of fire stands over the heart
//   mids         walk the phoenix, stir the liquid
//   hats         run along the petals' tips and the leaves' rims
//   build        ring by ring it shuts to a bud, wrings itself, and climbs out of the water on a plaited stalk
//   drop         it is thrown flat, every petal parted in two, and the whole pond is a lotus opening for ever
//   section      how many petals, which colours, whether the liquid is mirrored
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Petal beat     how far the bass opens it, how strong the ring
//   TEXTURE  Lace           plain porcelain petals .. inlaid .. cut right through
//   FLOW     Current        a still pond .. a wild one, petals that sway and wring
//   TONE     Dye            the colours
//   BUILD    Bloom          a shut cup .. thrown wide open
//   SPACE    Distance       a petal's length away .. small on a wide pond
//
// Speed runs the clocks. Morph moves the phoenix and opens the flower, Warp stirs and wrings, Turbulence parts the
// petals, Detail the depth of the fractal.
//
// Written from scratch; no code was taken from any published shader.

#define FL_TAU 6.2831853
#define FL_RATE(k) (FL_TAU * float(k) / 7100.0)
#define FL_RINGS 7
#define FL_LAYERS 6
#define FL_ITER 22
#define FL_SHIP 44
#define FL_INKS 24

vec3 gInk[FL_INKS];
float gCurl[FL_RINGS];
float gLong[FL_RINGS];
float gMany[FL_RINGS];
float gTurn[FL_RINGS];
float gLift[FL_RINGS];
float gChord[FL_RINGS];   // how far a tip is from the heart in a straight line, squared
vec2 gC;
float gShip;
float gSplit;
float gLace;
float gRing;
float gRingOn;
float gHat;
float gFlow;
float gMirror;
float gStir;
float gTide;
float gTone;
float gPx;
float gFoot;
float gRise;
float gWring;
float gHigh;
float gEndless;
float gFleet;
int gIter;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}

/** The phoenix: z -> z*z + c + p*(the z before). x smooth count, y distance to the set, z trap, w slope's lean. */
vec4 phoenix(vec2 z) {
    vec2 w = vec2(0.0), dz = vec2(1.0, 0.0), dw = vec2(0.0);
    float n = 0.0, m = dot(z, z), trap = 1e3;
    for (int i = 0; i < FL_ITER; i++) {
        if (i >= gIter || m > 90.0) break;
        // The burning ship's fold, more or less of it.
        if (gShip > 0.0) {
            float s = z.x * z.y < 0.0 ? 1.0 - 2.0 * gShip : 1.0;
            z.y *= s; dz.y *= s;
        }
        vec2 nd = 2.0 * vec2(z.x * dz.x - z.y * dz.y, z.x * dz.y + z.y * dz.x) + gC.y * dw;
        vec2 nz = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + vec2(gC.x, 0.0) + gC.y * w;
        w = z; dw = dz; z = nz; dz = nd;
        m = dot(z, z);
        if (i < 5) trap = min(trap, abs(z.x) + 0.35 * abs(z.y));
        n += 1.0;
    }
    float l = max(length(dz), 1e-6);
    float sm = m > 4.0 ? n - log2(max(0.5 * log2(m), 1e-3)) : n + 1.0;
    float d = m > 4.0 ? 0.5 * sqrt(m) * log(m) / l : 0.0;
    vec2 u = vec2(z.x * dz.x + z.y * dz.y, z.y * dz.x - z.x * dz.y);
    return vec4(sm, d, trap, dot(u / max(length(u), 1e-6), vec2(0.6, 0.8)));
}

/** The one liquid: marbled bands, warp fed by warp. */
vec3 tide(vec2 q, float dim) {
    float r = length(q);
    float on_ = (r - gRing) * 2.6;
    q *= 1.0 + 0.30 * gRingOn * on_ * exp(-on_ * on_) / max(r, 0.2);
    q.x = mix(q.x, sqrt(q.x * q.x + 0.02), gMirror);
    vec2 w = q * 1.3;
    for (int i = 0; i < 4; i++) {
        w += gStir * sin(w.yx * 1.5 + vec2(0.0, 2.1) * float(i) + vec2(1.0, -1.0) * gTide * (0.5 + 0.3 * float(i)));
    }
    float v = 0.30 * (w.x + 0.8 * w.y) + 0.35 * r - 0.3 * gTide;
    float s = 2.4 * v;
    float e = abs(fract(s) - 0.5) * 2.0;
    vec3 a = ink(0.36 + 0.06 * sin(floor(s) * 2.4) + 0.02 * w.x);
    vec3 b = ink(0.47 + 0.06 * sin(floor(s) * 1.7) + 0.02 * w.y);
    vec3 c = a * (0.06 + 0.42 * (1.0 - e) * (0.55 + 0.45 * sin(8.0 * v + w.y)));
    return (c + b * 0.65 * smoothstep(0.84, 0.99, e)) * dim;
}

/** The far shore: the burning ship itself, a fleet at anchor all round the horizon. x distance, y smooth count. */
vec2 fleet(vec2 q) {
    vec2 c = vec2(-1.7625 + 0.075 * q.x, -0.075 * q.y + 0.004);
    vec2 z = vec2(0.0);
    float m = 0.0, n = 0.0;
    vec2 ax = vec2(0.0), ay = vec2(0.0);   // how z moves with c, along and up
    for (int i = 0; i < FL_SHIP; i++) {
        float g = z.x * z.y < 0.0 ? -2.0 : 2.0;
        ax = vec2(2.0 * (z.x * ax.x - z.y * ax.y) + 1.0, g * (z.x * ax.y + z.y * ax.x));
        ay = vec2(2.0 * (z.x * ay.x - z.y * ay.y), g * (z.x * ay.y + z.y * ay.x) + 1.0);
        z = vec2(z.x * z.x - z.y * z.y, 2.0 * abs(z.x * z.y)) + c;
        m = dot(z, z);
        if (m > 60.0) break;
        n += 1.0;
    }
    if (m <= 60.0) return vec2(0.0, float(FL_SHIP));
    vec2 u = vec2(dot(z, ax), dot(z, ay));
    return vec2(0.5 * m * log(m) / max(length(u), 1e-6) / 0.075, n - log2(max(0.5 * log2(m), 1e-3)));
}

/** The feather of fire over the flower: a filament that parts, and parts again. */
vec3 plume(vec3 ro, vec3 rd, out float t) {
    float l = max(dot(rd.xz, rd.xz), 1e-4);
    t = -dot(ro.xz, rd.xz) / l;
    float y = ro.y + rd.y * t - gFoot;
    float u = y / gHigh;
    float side = (ro.x * rd.z - ro.z * rd.x) / sqrt(l);
    float at = y + gFoot;
    if (gRise > 0.01 && at > 0.0 && at < gRise + 0.1 && t > 0.1) {
        // The stalk it stands on once it has risen, three strands plaited.
        float g = 0.0;
        for (int i = 0; i < 3; i++) {
            float x = side - 0.055 * sin(11.0 * at + 2.0944 * float(i) - gTide);
            g += 0.00018 / (x * x + 0.00018);
        }
        return ink(0.62 + 0.15 * at) * g * 0.7;
    }
    if (u < 0.0 || u > 1.0 || t < 0.1) return vec3(0.0);
    float x = side + 0.10 * u * sin(4.0 * y - 2.2 * gTide) + 0.05 * u * sin(9.0 * y - 3.7 * gTide);
    float a = 0.34 * gHigh * (0.6 + 0.8 * gStir);
    float g = 0.0, w = 0.010 * (1.0 - 0.6 * u) + 0.7 * gPx * t;
    for (int i = 0; i < 5; i++) {
        float b = 0.06 + 0.17 * float(i);
        x = abs(x) - a * pow(max(u - b, 0.0), 1.4) * (1.0 + 0.25 * sin(3.0 * u + float(i) - gTide));
        a *= 0.66;
        g = max(g, w * w / (x * x + w * w) * (1.0 - 0.12 * float(i)));
    }
    float fade = (1.0 - u) * smoothstep(0.0, 0.08, u) * smoothstep(0.03, 0.3, l);
    return (mix(vec3(1.0, 0.85, 0.5), ink(0.95 + 0.35 * u), smoothstep(0.0, 0.5, u)) * g * 1.3 + ink(0.95 + 0.3 * u) * 0.10 * exp(-9.0 * abs(x))) * fade;
}

vec3 sky(vec3 d) {
    float up = max(d.y, 0.0);
    vec3 c = tide(d.xz * (1.5 / (0.35 + up)) + vec2(3.0, 0.0), 0.35 + 0.5 * up + 0.25 * (1.0 - up));
    float az = atan(d.x, d.z);
    // Afterglow along the water.
    c += ink(0.08) * 0.55 * exp(-9.0 * up) + ink(0.95) * 0.35 * exp(-3.5 * up);
    float near_ = 3.0 / gFleet;
    if (up * near_ < 1.25) {
        float x = az * 3.0 / FL_TAU + 0.02 * gTide;
        x = abs(fract(x) - 0.5) * 2.0;
        vec2 s = fleet(vec2((x - 0.45) * near_ * 0.66, up * near_));
        float w = 2.0 * gPx * near_;
        float hull = smoothstep(1.1 * w, 0.1 * w, s.x);
        // Fire goes up from them in sheets.
        float k = smoothstep(3.0, 20.0, s.y) * (0.55 + 0.45 * cos(2.4 * s.y + gTide * 2.0));
        c = mix(c, ink(0.06 - 0.010 * s.y), 0.55 * k);
        c += ink(0.93) * 0.9 * exp(-s.x / (3.0 * w + 0.010)) * smoothstep(1.25, 0.9, up * near_);
        c = mix(c, ink(0.36) * 0.10, hull);
    }
    return c;
}

/** One petal, at arc s and across x (both in lengths of the flower), v along it 0..1. Colour and cover. */
vec4 petal(float s, float x, float v, float half_, int k, float id, float lit, float core) {
    float fk = float(k);
    float X = abs(x);
    float e = half_ - X;
    if (e < 0.0) return vec4(0.0);
    // Its own plane, in which the phoenix is drawn; the split parts it in two along the midrib.
    vec2 q = vec2(1.28 * (v * 2.0 - 1.02), 2.9 * X / gLong[k]);
    q.y = abs(q.y - gSplit * (0.25 + 0.75 * v)) ;
    vec4 f = phoenix(q * (1.0 + 0.05 * fk));
    float in_ = step(f.y, 0.0);
    float d = f.y * gLong[k] / 2.9;
    // The edge is an equipotential: smooth, or bitten into by the fractal.
    e -= (0.05 * gLace + 0.10 * max(gLace - 1.0, 0.0)) * (0.5 + 0.5 * cos(f.x * 2.2)) * smoothstep(0.2, 0.9, v) * (1.0 - in_) * smoothstep(gPx, 5.0 * gPx, d);
    float cover = smoothstep(0.0, 1.5 * gPx + 0.002, e);
    if (cover <= 0.0) return vec4(0.0);
    float hue = 0.13 + 0.035 * fk - 0.20 * v + 0.012 * id;
    float band = 0.5 + 0.5 * cos(FL_TAU * f.x * 0.5 - 0.6 * gTide);
    vec3 skin = mix(ink(hue), ink(hue - 0.10), v * v);
    skin *= skin * 0.5 + 0.6;
    skin *= (0.16 + 0.62 * v) * (0.40 + 0.60 * band) * (0.60 + 0.55 * f.w);
    float line_ = (1.0 - in_) * smoothstep(2.4 * gPx + 0.006, 0.4 * gPx, d);
    vec3 jewel = mix(ink(hue + 0.32 + 0.35 * f.z), ink(hue + 0.05), 0.5 + 0.5 * cos(16.0 * f.z - 0.8 * gTide));
    jewel *= 0.25 + 0.75 * (0.5 + 0.5 * cos(9.0 * log2(f.z + 0.004) + gTide));
    jewel += ink(hue - 0.15) * 0.5 * smoothstep(0.93, 1.0, cos(4.5 * log2(f.z + 0.004) + 0.5 * gTide));
    float cut_ = smoothstep(0.02, 0.5, gLace);
    jewel = mix(mix(ink(hue), ink(hue - 0.10), v * v) * (0.10 + 0.45 * v), jewel * 0.85, cut_);
    skin = mix(mix(ink(hue), ink(hue - 0.10), v * v) * (0.10 + 0.45 * v), skin, cut_);
    line_ *= cut_;
    vec3 c = mix(skin, jewel, in_);
    vec3 gold = mix(ink(hue - 0.15), vec3(1.0, 0.70, 0.28), 0.5);
    c += gold * line_ * 0.62;
    // The rim, a line of light; the hats run along it.
    float rim = smoothstep(0.012 + 1.5 * gPx, 0.003, e);
    c += mix(gold, ink(hue + 0.3), 0.4) * rim * (0.75 + 1.1 * gHat * smoothstep(0.55, 1.0, v));
    // The kick, a ring at the same distance out here as on the water.
    float w = (s - gRing) * 9.0;
    c += ink(hue + 0.25) * 1.1 * gRingOn * exp(-w * w);
    c += ink(hue + 0.08) * lit * (0.25 + 0.75 * band) * (0.4 + 0.8 * v);
    c += vec3(1.0, 0.72, 0.35) * core * exp(-6.0 * v) * 0.45;
    float a = mix(0.90, 0.985, max(in_, rim)) - (0.35 * gLace + 1.1 * max(gLace - 1.0, 0.0)) * (1.0 - in_ * smoothstep(1.7, 1.2, gLace)) * max(in_, smoothstep(gPx, 6.0 * gPx, d)) * smoothstep(0.7, 0.2, in_ > 0.5 ? 0.5 + 0.5 * cos(9.0 * log2(f.z + 0.004) + gTide) : band) * smoothstep(0.1, 0.4, v) * (1.0 - rim);
    return vec4(c, cover * clamp(a, 0.0, 1.0));
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    gHat = max(neonSparkle(), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float into = smoothstep(0.0, 0.42, phase);
    float climb = SND_CLIMB;
    float bars = SND_SECTION_BARS + phase;
    float swing = SND_BAR_COUNT + phase;  // the song's bars: what sways on them is not jerked by a new section
    float sec = floor(SND_SECTION_ID + 0.5);
    float open_ = SND_IN_DROP;
    float held = SND_IN_BUILD;

    float tone = 0.8 * (k3 - 0.5) + neonKeyTurn() + 0.13 * SND_SECTION_GLIDE + 0.05 * held * climb + 0.10 * open_ + 0.09 * sin(uTime * FL_RATE(90));
    for (int i = 0; i < FL_INKS; i++) {
        float t = float(i) / float(FL_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(FL_TAU * (vec3(0.0, 0.36, 0.66) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.6), t);
    }
    gTide = uTime * FL_RATE(700) * 0.7 + 0.12 * uSoundTimeSped.y;
    gStir = 0.18 + 0.85 * k2 + 0.12 * mids + 0.3 * neonFlow();
    gMirror = clamp(0.5 - 0.5 * cos(3.14159265 * SND_SECTION_GLIDE) + open_, 0.0, 1.0);
    gRing = 0.2 + 3.6 * (1.0 - kick);
    gRingOn = 2.4 * k0 * smoothstep(0.02, 0.35, kick);
    gLace = 2.0 * k1;
    gIter = int(clamp(uSteps * 0.14 + 9.0 * k1, 8.0, float(FL_ITER)));

    // The phoenix walks as the mids play.
    float walk = 0.22 * uSoundTimeSped.y + uTime * FL_RATE(300);
    float pitch = clamp(SND_PITCH_HEIGHT, 0.0, 1.0) * live;
    gFleet = mix(0.36, 0.62, held * min(climb * 0.25, 1.0));
    gFoot = mix(0.22, 1.30, held * smoothstep(0.3, 2.0, climb)) + gRise;
    gHigh = (0.9 + 1.3 * pitch + 0.5 * bass) * (1.0 - 0.75 * held * smoothstep(0.0, 1.0, climb) * (1.0 - smoothstep(2.0, 3.0, climb))) + held * 0.6 * smoothstep(3.0, 4.0, climb);
    gEndless = open_;
    gC = vec2(0.5667 + 0.05 * sin(walk) - 0.10 * neonForm(), -0.50 + 0.07 * sin(0.7 * walk + 1.0));
    gShip = clamp(0.9 * snare * (0.4 + 1.2 * k0), 0.0, 1.0) * 0.5;
    gSplit = 0.55 * open_ + 0.15 * neonChaos();

    // Seven rings. In a verse they breathe half open; a build shuts one more every bar; the drop throws them flat.
    float bloom = 0.55 + 1.3 * (k4 - 0.5) + 0.12 * sin(uTime * FL_RATE(620)) + 0.25 * neonForm();
    gRise = held * (0.55 * smoothstep(2.0, 3.0, climb) + 0.35 * smoothstep(4.0, 5.0, climb) + 0.12 * sin(1.5708 * max(climb - 5.0, 0.0)));
    gWring = held * (1.1 * smoothstep(1.0, 2.0, climb) - 2.0 * smoothstep(3.0, 4.0, climb) + 1.2 * sin(1.5708 * max(climb - 4.0, 0.0))) + 2.2 * max(k2 - 0.5, 0.0) * sin(1.3 * gTide) + (0.15 + 0.4 * k2) * open_ * sin(0.8 * swing) + 0.25 * neonFlow();
    float many = 5.0 + mod(sec, 3.0);
    for (int k = 0; k < FL_RINGS; k++) {
        float fk = float(k);
        float out_ = fk / float(FL_RINGS - 1);
        gLong[k] = (0.62 + 0.20 * fk) * (1.0 + 0.10 * open_) * (1.0 + 0.24 * k0 * kick * (0.4 + out_));
        float shut = held * smoothstep(0.0, 1.0, climb - (float(FL_RINGS - 1) - fk) * 0.6);
        float tip = mix(2.5 - 0.3 * out_, 1.7 - 1.35 * out_, clamp(bloom + 0.35 * out_ - 0.1, 0.0, 1.2));
        tip += (0.02 + 1.10 * k0) * (bass - 0.5) * (0.4 + out_);
        tip = mix(tip, 2.75, shut);
        tip = mix(tip, 1.15 - 1.75 * out_ + 0.12 * sin(1.5708 * swing) - 2.2 * (k4 - 0.5) * (0.35 + out_), open_);
        tip += (0.05 + 0.5 * k2) * 0.35 * sin(1.7 * gTide - 0.8 * fk) * out_ * (1.0 - held);
        tip = clamp(tip, -2.6, 2.8);
        float c = tip / gLong[k];
        gCurl[k] = abs(c) < 0.03 ? (c < 0.0 ? -0.03 : 0.03) : c;
        float half_ = sin(clamp(0.5 * tip, -1.5, 1.5)) / (0.5 * gCurl[k]);
        gChord[k] = abs(c) < 0.03 ? gLong[k] * gLong[k] : half_ * half_;
        gMany[k] = many + fk + (k > 3 ? 1.0 : 0.0);
        gTurn[k] = (mod(fk, 2.0) < 0.5 ? 1.0 : -1.0) * (0.10 * gTide + 0.4 * held * climb) + 2.4 * fk;
        gLift[k] = 0.16 - 0.022 * fk + gRise;
    }

    // The eye goes round, from the waterline up to over the flower.
    float yaw = 0.4 + uTime * FL_RATE(330) + 0.35 * held * climb + 0.8 * open_ * bars + 0.25 * clamp(uCamPos.x, -1.5, 1.5);
    float crane = 0.5 - 0.5 * cos(uTime * FL_RATE(640) + 0.9);
    float el = mix(0.16, 0.75, crane);
    el = mix(el, 0.12 + 0.05 * climb, held);
    el = mix(el, 0.86 + 0.42 * cos(1.45 * (bars - 0.4)), open_);
    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float dist = mix(4.1, 3.4, crane) * (1.0 + 0.10 * sin(uTime * FL_RATE(410))) * (1.0 - 0.25 * uCamDolly);
    dist = mix(dist, 3.9 - 0.25 * min(climb, 5.0), held);
    dist = mix(dist, 3.05 + 0.5 * sin(0.9 * swing), open_);
    dist *= mix(1.45, 1.0, smoothstep(0.45, 1.0, narrow)) * exp2(1.4 * (k5 - 0.5)) * clamp(uCamFocal / 1.5, 0.6, 1.4);
    vec3 ta = vec3(0.0, mix(0.55, 0.15, open_) + 0.75 * gRise, 0.0);
    vec3 ro = ta + dist * vec3(cos(el) * sin(yaw), sin(el), cos(el) * cos(yaw));
    ro.y = max(ro.y, 0.25);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 upv = cross(fw, rt);
    vec3 rd = normalize(mat3(rt, upv, fw) * (uCamBasis * vec3(uv, uCamFocal)));
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));
    gPx = px;

    vec3 col = vec3(0.0);
    float see = 1.0;
    float far = 0.0;
    for (int pass = 0; pass < 2; pass++) {
        float tW = rd.y < 0.0 ? ro.y / -rd.y : 1e5;
        if (pass == 1) tW = 1e5;
        float tPrev = 0.05;
        int most = pass == 0 ? FL_LAYERS : 3;
        if (pass == 1) gIter = min(gIter, 9);
        // No petal reaches out of a ball about the heart, so most of the pond is never searched.
        vec3 oc = ro - vec3(0.0, gRise + 0.1, 0.0);
        float ob = dot(oc, rd);
        float reach = 1.08 * gLong[FL_RINGS - 1];
        if (ob * ob - dot(oc, oc) + reach * reach < 0.0) most = 0;
        gPx = px;
        float tP;
        vec3 fire = plume(ro, rd, tP);
        if (tP > tW) fire = vec3(0.0);
        for (int l = 0; l < FL_LAYERS; l++) {
            if (l >= most || see < 0.04) break;
            float best = tW;
            int bk = -1;
            for (int k = 0; k < FL_RINGS; k++) {
                float c = gCurl[k];
                vec3 o = ro - vec3(0.0, gLift[k], 0.0);
                float b = c * dot(o, rd) - rd.y;
                float g = c * dot(o, o) - 2.0 * o.y;
                float h = b * b - c * g;
                if (h < 0.0) continue;
                h = sqrt(h);
                float q = b > 0.0 ? -b - h : -b + h;
                vec2 ts = vec2(q / c, g / q);
                for (int j = 0; j < 2; j++) {
                    float t = ts[j];
                    if (t <= tPrev || t >= best) continue;
                    vec3 p = o + rd * t;
                    if (dot(p, p) > gChord[k]) continue;
                    best = t; bk = k;
                }
            }
            if (best > tP) { col += see * fire; fire = vec3(0.0); }
            if (bk < 0) break;
            tPrev = best + 1e-3;
            float c = gCurl[bk];
            vec3 p = ro - vec3(0.0, gLift[bk], 0.0) + rd * best;
            float w = length(p.xz) * 2.0 / max(2.0 - c * p.y, 1e-4);
            float s = 2.0 / c * atan(0.5 * c * w);
            float v = s / gLong[bk];
            float a = atan(p.x, p.z) + gTurn[bk] + gWring * v * v * (mod(float(bk), 2.0) < 0.5 ? 1.0 : -0.6);
            float wedge = FL_TAU / gMany[bk];
            float id = floor(a / wedge);
            a = (fract(a / wedge) - 0.5) * wedge;
            id = mod(id, gMany[bk]);
            float half_ = min(0.36 * gLong[bk] * pow(max(sin(3.14159265 * pow(v, 0.80)), 0.0), 0.75), 0.49 * wedge * s);
            vec3 n = normalize(vec3(0.0, 1.0, 0.0) - c * p);
            float ndv = min(abs(dot(n, rd)), 1.0);
            gPx = px * (far + best) / max(ndv, 0.25);
            float lit = sndChroma(mod(id * 5.0 + 3.0 * float(bk), 12.0));
            vec4 f = petal(s, a * s, v, half_, bk, id, 0.55 * lit * lit * live, 1.0 + bass);
            // Lit from its own heart, and from the sky at its edges.
            f.rgb *= 0.55 + 0.75 * ndv + 0.5 * pow(1.0 - ndv, 3.0);
            col += see * f.a * f.rgb;
            see *= 1.0 - f.a;
        }
        col += see * fire;
        gPx = px;
        if (tW > 1e4 || see < 0.04) break;
        // The water.
        vec3 p = ro + rd * tW;
        float r = length(p.xz);
        float wv = (r - gRing) * 3.5;
        float swell = 0.10 * gRingOn * wv * exp(-wv * wv);
        vec2 dir = p.xz / max(r, 1e-3);
        vec2 rip = 0.035 * sin(p.zx * 2.3 + vec2(gTide, 1.7 * gTide)) + 0.02 * sin(p.xz * 5.1 - gTide * 1.6) + dir * (swell + 0.02 * sin(9.0 * r - 3.0 * gTide) * exp(-0.5 * r));
        float fr = pow(1.0 - clamp(-rd.y, 0.0, 1.0), 3.0);
        vec3 deep = tide(p.xz * 0.55 + rip * 2.0, 0.85) * exp(-0.03 * tW);
        deep += ink(0.55) * gRingOn * exp(-wv * wv * 2.0) * 0.6 * exp(-0.25 * r);
        deep += vec3(1.0, 0.55, 0.35) * 0.22 * exp(-1.6 * r) * (1.0 + bass);
        float mir = mix(0.35, 0.92, fr);
        float wide = px * tW / max(-rd.y, 0.08);
        // The drop: the pond is a lotus too, ring outside ring of petals for ever, opening outward.
        if (gEndless > 0.0) {
            float u = 1.9 * log(max(r, 0.05)) - 0.55 * gTide;
            float ring = floor(u);
            vec4 best_ = vec4(0.0);
            for (int i = 1; i >= 0; i--) {
                float g = u - ring + float(i);
                float a = atan(p.x, p.z) * 12.0 / FL_TAU + 0.5 * mod(ring - float(i), 2.0);
                float e = 0.50 * pow(max(sin(3.14159265 * pow(clamp(g * 0.5, 0.0, 1.0), 1.5)), 0.0), 0.8) - abs(fract(a) - 0.5);
                if (e < 0.0) continue;
                float h = 0.10 * (ring - float(i)) + 0.25 * g;
                float k = 0.5 + 0.5 * cos(40.0 * e - 2.0 * gTide);
                vec3 c = ink(h + 0.4) * (0.05 + 0.22 * g * k) + ink(h + 0.15) * 0.55 * smoothstep(0.93, 1.0, k) * smoothstep(0.12, 0.03, wide / r * 4.0);
                c += ink(h) * 1.1 * smoothstep(0.035 + wide / r * 2.0, 0.0, e);
                best_ = vec4(c, 1.0);
            }
            float on = gEndless * smoothstep(0.5, 1.2, r) * exp(-0.06 * tW);
            deep = mix(deep, best_.rgb, on * best_.a);
            mir *= 1.0 - 0.75 * on;
        }
        // Leaves on the water, no two of a size, each veined by forking.
        vec2 cell = floor(p.xz / 1.7);
        vec2 h2 = fract(sin(vec2(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)))) * 43758.5453);
        vec2 at = (cell + 0.5) * 1.7;
        float big = mix(0.30, 0.78, h2.x) * smoothstep(1.7, 2.5, length(at)) * (1.0 - gEndless);
        vec2 q = p.xz - at - (h2 - 0.5) * (1.6 - 2.0 * big) + rip;
        float lr = length(q);
        if (h2.y > 0.30 && big > 0.05 && lr < big * 1.25) {
            float an = atan(q.x, q.y) + 6.0 * h2.x;
            float cut = abs(fract(an / FL_TAU) - 0.5) * FL_TAU;
            float e = min(big - lr, lr * sin(max(cut, 0.0) * step(cut, 1.5) + step(1.5, cut) * 1.5) - 0.10 * lr);
            float g = lr / big;
            float vein = 1e3;
            float f = an / FL_TAU * 7.0;
            for (int i = 0; i < 4; i++) {
                f = abs(fract(f) - 0.5);
                vein = min(vein, f * FL_TAU * lr / (7.0 * exp2(float(i))));
                f = (f - 0.25 * smoothstep(0.15 + 0.22 * float(i), 0.4 + 0.22 * float(i), g)) * 2.0 + 0.5;
            }
            float leaf = smoothstep(0.0, 1.5 * wide + 0.004, e);
            vec3 c = ink(0.60 + 0.10 * h2.x) * (0.05 + 0.20 * g * g) + ink(0.72) * 0.40 * smoothstep(0.012 + wide, 0.0, vein) * (1.0 - 0.5 * g);
            c += ink(0.80 + 0.2 * h2.y) * smoothstep(0.035 + wide, 0.01, abs(e - 0.02)) * (0.45 + 0.9 * gHat * h2.x + 1.2 * gRingOn * exp(-wv * wv));
            deep = mix(deep * (1.0 - 0.5 * smoothstep(1.25, 1.0, g)), c, leaf);
            mir *= 1.0 - 0.85 * leaf;
        }
        col += see * (1.0 - mir) * deep;
        see *= mir;
        far = tW;
        ro = vec3(p.x, 0.0, p.z);
        rd = normalize(vec3(rd.x, -rd.y, rd.z) + vec3(rip.x, 0.0, rip.y));
        rd.y = abs(rd.y);
    }
    if (see > 0.03) col += see * sky(rd);
    col *= mix(1.0, neonGlow(), 0.7);
    fragColor = vec4(neonFinish(col, 1.25), 1.0);
}
