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
//#include lib_foam

// Foam Ink: ink pressed into ink. With every bar a new colour is let in at the middle, and being the thinner liquid it
// cannot push the last one out evenly: it breaks through in fingers, the fingers split at the tip, and split again.
//
// FRACTAL: viscous fingering (Saffman and Taylor's instability, the pattern of a cell of oil with ink let in). A
// tip can only grow so wide before it divides, so the count of fingers doubles each time the flower doubles in size, and
// some are starved by their neighbours and stop. Here it is a folded tree in log-polar space, each fold one splitting,
// so the shore of every colour is known at any age without a memory. Inside, each ink is marbled as paper is: its
// bands follow the shore and are drawn through by combs.
//
// ---- audio ------------------------------------------------------------------
//
//   bar          a new ink comes in, all the others grow; so there are always five ages of flower in the frame
//   bass         the fingers fatten and stand up from the glass
//   kick         a swelling runs outward down every finger to its tip, through all the inks
//   snare        the split tips spring apart
//   hats         glints on the wet edges
//   notes        each ink is a note, and its veins light up while it sounds
//   mids         the combs draw to and fro, the whole bath turns
//   build        a stage to a bar: the flower finds a mirror and is a snowflake; combs run through in rows; the
//                fingers starve to hair; the eye goes down into a tip; the mirror doubles; and round again
//   drop         inside out: the ink comes in from every side at once, down the walls of a well, round a star of light
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Pressure, TEXTURE Veins, FLOW Combs, TONE Paper to night, BUILD Splitting, SPACE Depth
//
// Speed runs the clocks. Complexity (Morph) mirrors the flower, Warp and Turbulence let the bath swirl, Intensity the
// light. Spawn sets the flower's arms apart in number, Fractal one more splitting, Front layer the newest ink, Back
// layer the oldest, Detail (steps) how many splittings are drawn.
//
// Written from the physics; no code was taken from any published shader.

#define IN_TAU 6.2831853
#define IN_INKS 24
#define IN_AGES 5
#define IN_LN2 0.6931472

vec3 gInks[IN_INKS];
float gHue;
float gBar;      // which ink is the newest
float gAge;      // and how far in it is, 0..1
float gFat;
float gSplit;
float gStarve;
float gRounds;
float gFolds;    // the mirror: how far out it has twelve leaves, how far out it is at all
float gMirror;
float gSwirl;
float gComb;
float gRows;
float gCrawl;
float gWave;
float gWaveOn;
float gWell;
float gVeins;
float gNear;
float gOld;

float inSat(float x) { return clamp(x, 0.0, 1.0); }
mat2 inRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float inHash(float n) { return fract(sin(n * 127.1 + 3.7) * 4375.5453); }

void inMix() {
    for (int i = 0; i < IN_INKS; i++) {
        float t = float(i) / float(IN_INKS);
        // Three families, a third of the ramp each, so neighbouring inks always differ.
        float h = gHue + 0.07 * sin(IN_TAU * 3.0 * t) + 0.30 * smoothstep(0.30, 0.37, t) * smoothstep(1.0, 0.95, t) + 0.27 * smoothstep(0.63, 0.70, t) * smoothstep(1.0, 0.95, t);
        vec3 c = 0.5 + 0.5 * cos(IN_TAU * (vec3(0.0, 0.34, 0.67) + h));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        gInks[i] = mix(c, pal(h), mix(0.28, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
}

vec3 inInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInks[0], gInks[1], gInks[2], gInks[3]) * a + mat4x3(gInks[4], gInks[5], gInks[6], gInks[7]) * b + mat4x3(gInks[8], gInks[9], gInks[10], gInks[11]) * c + mat4x3(gInks[12], gInks[13], gInks[14], gInks[15]) * d + mat4x3(gInks[16], gInks[17], gInks[18], gInks[19]) * e + mat4x3(gInks[20], gInks[21], gInks[22], gInks[23]) * f;
}

/** What lies at a point: the ink's number, its depth 0..1 from the shore, the marbling's phase, and the shore's nearness. */
struct Bath {
    float ink;
    float deep;
    float vein;
    float shore;
    float tip;
    float wide;
    float r;
};

/** One flower at log-radius q, angle a: how far inside its ink (log units, below 0 outside), and its finger's half width. */
vec3 inFlower(float q, float a, float arms, float seed, float reach, float still) {
    // The disc it is fed from.
    if (q < 0.0) return vec3(-q + 0.35, 0.5, 0.0);
    // They wander; where the flower is mirrored a finger that comes to the glass turns back, and closes a loop.
    a += 0.16 * sin(2.6 * q + seed) + 0.07 * sin(6.1 * q + 2.0 * seed);
    if (still > 0.0) {
        float leaf = IN_TAU / still;
        a = abs(mod(a + 0.10 * sin(4.4 * q - seed) + 0.5 * leaf, leaf) - 0.5 * leaf) + 0.5 * mod(seed, 2.0) * leaf;
    }
    float u = a / IN_TAU * arms;
    float id = mod(floor(u), arms) + 17.0 * seed;
    u = fract(u) - 0.5;
    float W = IN_TAU / arms;
    float s = q / IN_LN2;
    float live = reach * (0.72 + 0.45 * inHash(id));
    float w = gFat;
    float d = -1.0;
    float tip = 0.0;
    for (int k = 0; k < 7; k++) {
        float f = s - float(k);
        float left = live - float(k);
        // The two tips part, sway, and hold their width.
        float part = 0.25 * smoothstep(0.05, mix(0.98, 0.35, gSplit), min(f, left + 0.15));
        if (float(k) >= gRounds) part = 0.0;
        float sway = 0.05 * sin(5.0 * f + 6.0 * inHash(id + 3.0)) * inSat(f);
        float x = (abs(u + sway * (1.0 - inSat(f))) - part) * W;
        float half_ = w * W * mix(1.0, 0.5, smoothstep(0.1, 1.0, f));
        // Past its end a finger is a round tip.
        float over = max(f - left, 0.0) * IN_LN2;
        float bulb = half_ * (1.0 + 0.45 * exp(-7.0 * abs(left - f)));
        d = bulb - length(vec2(x, over));
        tip = exp(-3.0 * abs(left - f) * IN_LN2 / W);
        if (f < 1.0 || left < 1.0 || float(k) >= gRounds) return vec3(d, half_, tip);
        // On into the branch this side belongs to; the starved one ends early.
        float side = u > 0.0 ? 1.0 : 0.0;
        id = id * 2.0 + side + 1.0;
        u = (abs(u) - 0.25) * 2.0 * (side * 2.0 - 1.0);
        float luck = inHash(mod(id, 977.0) + seed);
        live = min(live, float(k + 1) + mix(5.0, 0.35 + 1.2 * luck, step(luck, gStarve)));
        W *= 0.5;
    }
    return vec3(d, w * W, tip);
}

/** The whole bath at p. */
Bath inBath(vec2 p) {
    Bath b;
    // Combs: rows drawn through, back and forth.
    float row = p.x * 3.2 + 0.4 * sin(p.y * 1.3 + gCrawl);
    p.y += gRows * 0.30 * sin(IN_TAU * 0.5 * row) * (0.6 + 0.4 * sin(1.7 * p.y - gCrawl));
    // The bath swirls, warp fed by warp.
    p += gSwirl * sin(1.9 * p.yx + vec2(0.0, 2.0) + gCrawl);
    p += 0.45 * gSwirl * sin(4.3 * p.yx + vec2(3.0, 1.0) - 1.3 * gCrawl);
    float r = max(length(p), 1e-4);
    float a = atan(p.y, p.x);
    float q = log(r);
    // In the drop the inside goes outside: a well whose walls the ink comes down.
    q = mix(q, 0.245 - 0.279 / (r + 0.10) + 0.225 * r, gWell);
    // The mirror: leaves of a snowflake.
    // It spreads from the middle outward, the finer one after it, so nothing ever jumps.
    bool mirrored = r < gMirror * gMirror * 4.0;
    float folds = r < gFolds ? 12.0 : (gWell > 0.0 ? 8.0 : 6.0);
    float leaf = IN_TAU / folds;
    float m = abs(mod(a + 0.5 * leaf, leaf) - 0.5 * leaf);
    if (mirrored) a = m;
    float wave = q - gWave;
    q -= gWaveOn * 0.075 * exp(-6.0 * wave * wave);
    b.ink = gBar - float(IN_AGES);
    b.deep = 1.0;
    b.shore = 1.0;
    b.tip = 0.0;
    b.wide = 1.0;
    b.r = r;
    b.vein = 2.0 * q + a;
    for (int i = 0; i < IN_AGES; i++) {
        float n = gBar - float(i);
        float age = float(i) + gAge;
        float seed = mod(n, 64.0);
        // Its disc and its fingers, both still growing.
        float disc = -3.6 + 1.05 * age - 0.10 * age * age + (i == 0 ? gNear : 0.0) + (i >= 3 ? gOld : 0.0);
        float reach = min(1.05 * age, 1.3 + 0.72 * age);
        float arms = (mirrored ? folds : 5.0 + mod(seed * 3.0, 4.0) + 4.0 * floor(2.0 * clamp(uSpawn, 0.0, 1.0)));
        vec3 f = inFlower(q - disc, mirrored ? a : a + 0.9 * seed + 0.10 * gCrawl * (mod(n, 2.0) * 2.0 - 1.0), arms, seed, reach, mirrored ? folds : 0.0);
        if (f.x > 0.0) {
            b.ink = n;
            b.shore = f.x * r;
            b.deep = inSat(f.x / f.y);
            b.tip = f.z;
            b.wide = f.y * r;
            // Marbling: bands along the shore, combed down the finger.
            float comb = 0.5 + 0.5 * sin(a * arms * 2.0 + 2.0 * seed + 2.0 * sin(3.0 * q + gCrawl));
            b.vein = 2.6 * (q - disc) + 0.55 * b.deep + gComb * comb * comb - 0.20 * gCrawl;
            break;
        }
        // The ground outside carries on under it, a little pushed aside.
        b.shore = min(b.shore, -f.x * r);
    }
    return b;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = inSat(uKnob[0]), k1 = inSat(uKnob[1]), k2 = inSat(uKnob[2]);
    float k3 = inSat(uKnob[3]), k4 = inSat(uKnob[4]), k5 = inSat(uKnob[5]);
    float kick = inSat(sndShaped(SND_KICK_ENV));
    float snare = inSat(sndShaped(SND_SNARE_ENV));
    float hat = inSat(0.7 * sndShaped(SND_HAT_ENV) + 0.35 * sndLevel(SND_TREBLE_ATT));
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;

    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = inSat(SND_BAR_PHASE);
    float ease = smoothstep(0.0, 0.42, phase);
    float bars = SND_BAR_COUNT + ease;
    float on2 = SND_IN_BUILD;
    float at5 = 4.0 - abs(mod(SND_CLIMB, 8.0) - 4.0);
    float c0 = on2 * inSat(SND_CLIMB);
    float c1 = on2 * smoothstep(0.9, 1.6, at5) * (1.0 - smoothstep(3.6, 4.4, at5));
    float c2 = on2 * smoothstep(2.0, 3.0, at5);
    float c3 = on2 * smoothstep(3.0, 4.0, at5);
    float drop = SND_IN_DROP;
    float verse = 1.0 - max(on2, drop);

    gHue = 0.60 + 0.9 * (k3 - 0.5) + 0.011 * mt + 0.10 * verse * sin(1.5708 * bars) + 0.23 * SND_SECTION_GLIDE - 0.12 * c1 + 0.17 * c3 + 0.30 * drop;
    inMix();
    gBar = floor(SND_BAR_COUNT + 0.5);
    gAge = 0.35 * phase + 0.65 * smoothstep(0.0, 0.7, phase);
    gFat = (0.15 + 0.17 * bass * k0) * (1.0 - 0.55 * c2) * (1.0 + 0.35 * drop) * mix(1.55, 0.72, k4);
    gSplit = inSat(0.15 + 0.55 * k4 + 0.9 * snare * k0);
    gStarve = 0.42 + 0.20 * c2 - 0.15 * drop;
    gRounds = floor(0.5 + 5.6 * k4 + 1.5 * uFractal);
    gRounds = min(max(gRounds, 1.0), uSteps < 60.0 ? 3.0 : 6.0);
    gFolds = 4.0 * c3 * c3;
    gMirror = max(max(c0, drop), smoothstep(0.0, 0.8, uMorph));
    gSwirl = 0.03 + 0.10 * (1.0 - 0.7 * gMirror) + 0.16 * clamp(uWarp + uTurbulence, 0.0, 2.0) + 0.40 * k2 * k2;
    gSwirl *= 1.0 - 0.75 * drop;
    gComb = 0.25 + 1.6 * k2 + 0.4 * mids;
    gRows = c1 * (0.7 + 0.5 * mids) + 0.9 * max(k2 - 0.5, 0.0);
    gCrawl = 0.42 * mt + 0.20 * bt;
    gWave = 2.6 * (1.0 - kick) - 2.0;
    gWaveOn = smoothstep(0.02, 0.35, kick) * 2.0 * k0;
    gWell = drop;
    gVeins = k1;
    gNear = 0.35 * uFrontLayer;
    gOld = 0.35 * uBackLayer;

    // The eye: over the bath, leaning and turning, close and far; in the fourth stage down to a tip.
    vec3 ray = uCamBasis * normalize(vec3(uv, uCamFocal));
    vec2 s = ray.xy / max(ray.z, 0.2) * uCamFocal;
    s = inRot(0.13 * mt + 0.5 * SND_SECTION_GLIDE + 0.3 * c3) * s;
    vec2 lean = (0.16 + 0.34 * k5) * vec2(sin(0.31 * mt), cos(0.26 * mt + 0.6)) * (1.0 - 0.7 * drop);
    float sink = 1.0 / max(1.0 + dot(lean, s), 0.25);
    float zoom = mix(1.35, 0.72, k5) * (1.0 + 0.16 * sin(0.37 * bt)) * (1.0 - 0.52 * c2) * (1.0 - 0.10 * uCamDolly);
    zoom *= mix(1.25, 1.0, smoothstep(0.45, 1.0, uSceneView.x)) * (1.0 + 0.15 * drop * cos(1.5708 * bars));
    vec2 at = vec2(0.36 * sin(0.23 * mt + 1.0), 0.30 * cos(0.29 * mt)) * verse + 0.55 * c2 * vec2(cos(0.2 * mt), sin(0.2 * mt));
    vec2 p = s * sink * zoom + at;
    float px = 2.0 / uResolution.y * zoom * sink;

    // Four looks at the bath: here, two beside for the slope, one toward the lamp for the shade of a newer ink.
    vec2 L = normalize(vec2(-0.6, 0.8));
    float e = max(0.004 * zoom, 0.8 * px);
    Bath b;
    float h0 = 0.0;
    vec2 slope = vec2(0.0);
    float shade = 0.0;
    for (int i = min(int(uLife), 0); i < 4; i++) {
        vec2 o = i == 0 ? vec2(0.0) : (i == 1 ? vec2(e, 0.0) : (i == 2 ? vec2(0.0, e) : L * 0.045 * zoom));
        Bath c = inBath(p + o);
        float x = 1.0 - c.deep;
        float h = sqrt(max(1.0 - x * x, 0.0));
        // The veins are ridges too.
        h += 0.10 * gVeins * sin(IN_TAU * c.vein * (1.4 + 5.6 * k1 * step(0.02, k1)));
        if (i == 0) { b = c; h0 = h; }
        else if (i == 3) shade = smoothstep(0.5, 1.0, c.ink - b.ink) * 0.62;
        else {
            float dh = abs(c.ink - b.ink) < 0.5 ? h - h0 : (c.ink > b.ink ? 0.7 : -h0);
            if (i == 1) slope.x = dh; else slope.y = dh;
        }
    }
    slope *= (0.017 + 0.016 * bass) / 0.004 * 0.30 * (0.5 + k5);
    vec3 n = normalize(vec3(-slope, 1.0));

    // The ink: its own two neighbouring hues, banded, with threads of light between.
    float seed = mod(b.ink, 64.0);
    float hue = 0.10 + 0.6667 * seed;
    // Older inks lie deeper and darker; fingers finer than a pixel lose their edges.
    float old = gBar + gAge - b.ink;
    float depth = mix(1.0, mix(0.34, 0.62, drop), smoothstep(0.6, 3.6, old) * (1.0 - 0.5 * smoothstep(0.42, 0.0, k3)));
    float seen = smoothstep(1.0, 3.5, b.wide / px);
    float note = sndChroma(mod(seed * 5.0, 12.0));
    float lit = note * note * (0.3 + 1.4 * k0);
    float v = b.vein * (0.7 + 2.8 * k1);
    float f = fract(v);
    float band = floor(v);
    vec3 a0 = inInk(hue + 0.10 * sin(2.4 * band));
    vec3 a1 = inInk(hue + 0.3333 * mod(band, 2.0) + 0.10);
    vec3 c0_ = mix(a0, a1, smoothstep(0.45, 0.95, f));
    float dark = mix(0.10, 0.62, mod(band + seed, 2.0));
    vec3 body = c0_ * mix(0.36, dark, 0.35 + 0.65 * k1);
    float vein = smoothstep(0.03 + 0.12 * k1, 0.01, abs(f - 0.5)) * (0.2 + 1.5 * k1) + 0.9 * smoothstep(0.07, 0.01, abs(fract(3.0 * v) - 0.5)) * k1;
    // Light paper at one end of the tone, night water at the other.
    float paper = smoothstep(0.42, 0.0, k3);
    body = mix(body, mix(vec3(0.95, 0.90, 0.80), c0_, 0.25 + 0.55 * mod(seed, 2.0)) * (0.55 + 0.45 * dark), 0.75 * paper);
    vec3 light = normalize(vec3(L, 0.75));
    float key = max(dot(n, light), 0.0);
    float edge = pow(1.0 - b.deep, 3.0);
    vec3 col = body * (0.28 + 0.95 * key) * (1.0 - shade);
    col += inInk(hue + 0.3333) * vein * (0.12 + 0.40 * mids + 1.5 * lit) * (0.35 + 0.65 * b.deep) * (1.0 - 0.7 * paper);
    // The wet shore: a dark seam, then a bright line, the colour the neighbour takes up.
    float seam = smoothstep(0.0, 2.0 * px + 0.004 * zoom, b.shore);
    float wire = smoothstep(0.018 * zoom + 2.0 * px, 0.004 * zoom, abs(b.shore - 0.007 * zoom));
    vec3 rim = mix(inInk(hue + 0.05), vec3(1.0, 0.92, 0.80), 0.35);
    col = mix(col * 0.25, col, mix(1.0, seam, seen));
    col *= depth;
    wire *= seen * mix(1.0, depth, 0.75);
    col += rim * wire * (0.45 + 0.55 * bass) * (1.0 - 0.5 * paper);
    col += inInk(hue + 0.6667) * edge * 0.30;
    col += rim * b.tip * b.deep * (0.10 + 0.9 * hat);
    // Lamps in the wet surface.
    vec3 hv = normalize(light + vec3(0.0, 0.0, 1.0));
    float g = max(dot(n, hv), 0.0);
    col += (0.5 + 0.5 * inInk(hue + 0.8)) * (pow(g, 90.0) * 0.8 + pow(g, 18.0) * 0.16) * (0.6 + 0.8 * hat) * (1.0 - shade);
    // The kick's swelling, seen as light.
    float r = b.r;
    float ring = log(max(r, 1e-3)) - gWave;
    col += inInk(hue + 0.6) * gWaveOn * 0.35 * exp(-14.0 * ring * ring) * (0.25 + vein + wire);
    // Down the well it burns.
    col = mix(col, col * smoothstep(0.02, 0.35, r) + inInk(0.75) * 1.2 * exp(-13.0 * r) + vec3(1.0, 0.9, 0.7) * exp(-34.0 * r), drop);
    col *= 1.0 - 0.10 * dot(uv, uv) * (1.0 - paper);
    col *= 0.55 + 0.45 * clamp(uIntensity, 0.0, 2.0);
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.18), 0.0);
    col = 1.0 - exp(-1.75 * col);
    col = mix(col, col * col * (3.0 - 2.0 * col), 0.45);
    fragColor = vec4(grade(col), 1.0);
}
