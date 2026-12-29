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

// Foam Kaleido: a mirror room whose seven walls are mirrors that meet at 120 degrees. In flat space no such room can be
// built; here space itself is curved, so every arch opens on another room with seven arches of its own.
//
// FRACTAL: the {7,3} tiling of the hyperbolic plane, as a building. The world is hyperbolic plane times height. A ray is
// a true straight line of that space; wherever it meets a mirror of the (2,3,7) triangle it is folded back, so three
// small walls draw the endless hall, its rooms doubling in number with every step away. The floor is a mirror inlaid
// with the tiling, and in the heart of every tile lies a whole tiling again, and in its tiles again. Over the open
// vault stands the same tiling as a rose window that passes from Poincare's disc to an endless band to a half-plane.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         the vault breathes: arches spring higher, column heads flare
//   kick         a ring of light runs outward from the eye over floor, columns and sky, in true hyperbolic distance
//   snare        the arches fold, one curve to three to five
//   hats         beads of light on the ribs
//   notes        every room has a pitch class and lights up when it sounds
//   mids         the chevrons wring round the columns, the walk goes on
//   pitch        the lantern in each room rises and falls
//   verse        a walk from room to room; the rose is a disc
//   build        a stage to a bar: down on the mirror floor; the rose opens to a band; the eye goes up through the
//                roof; the hall leans over; the vault draws up into needles; and round again
//   drop         the floor falls away: one looks straight down a well of seven sides, room within room to the rim
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Room lights, TEXTURE Tracery, FLOW Wringing, TONE Glass, BUILD Arches, SPACE Hall height
//
// Speed runs the clocks. Complexity (Morph) carries the rose on through its models and folds the lantern, Warp and
// Turbulence make the inlay flow, Intensity the light. Spawn sets a second column in every arch, Fractal more rounds
// of the lantern and the inlay, Front layer the columns, Back layer the rose, Detail the steps.
//
// Written from the geometry; no code was taken from any published shader.

#define KA_TAU 6.2831853
#define KA_STEPS 96
#define KA_INKS 24
#define KA_FAR 5.6
// The (2,3,7) triangle: A the middle of a room, B of a wall, C a corner. Lengths AB, AC and the mirrors' normals.
const float KA_AC = 0.6206717;
const vec2 KA_W = vec2(0.9009689, 0.4338837);              // cos, sin of pi / 7
const vec3 KA_N3 = vec3(-1.1523824, 0.0, -0.5727016);
const vec3 KA_C = vec3(0.5958570, 0.2869498, 1.1988558);

vec3 gInks[KA_INKS];
float gRise;     // the vault over the springing line
float gFloor;
float gSpring;
float gThick;
float gFlare;
float gFoil;     // how far the arch is folded into foils
float gWring;
float gSwirl;    // how deep the wringing cuts the columns
float gGlow;     // how far a sounding room lights up
float gLamp;     // the lantern's height
float gLampR;
float gLampA;
float gSpawn;
float gHue;
float gTone;
float gFine;
float gFlow;
float gRun;
float gRing;
float gRingOn;
float gModel;
float gRose;
float gBeads;
float gNeedle;
vec2 gRoseAt;
vec2 gBoost;
int gMat;
float gPath;     // how far the ray has come: the eye may walk through a lantern

float kaSat(float x) { return clamp(x, 0.0, 1.0); }
mat2 kaRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float kaDot(vec3 a, vec3 b) { return a.x * b.x + a.y * b.y - a.z * b.z; }
/** asinh, near enough inside a room, where its argument stays below one. */
float kaAsinh(float x) { return x / sqrt(1.0 + 0.3333 * x * x); }

/** The inks, once round, worked out once a pixel: two families of hue at a time and an accent across from them. */
void kaMix() {
    for (int i = 0; i < KA_INKS; i++) {
        float t = float(i) / float(KA_INKS);
        t = gHue + 0.13 * sin(KA_TAU * 2.0 * t) + 0.37 * smoothstep(0.30, 0.42, t) * smoothstep(0.92, 0.80, t);
        vec3 c = 0.5 + 0.5 * cos(KA_TAU * (vec3(0.0, 0.36, 0.68) + t));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.7);
        gInks[i] = mix(c, pal(t), mix(0.3, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
}

vec3 kaInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInks[0], gInks[1], gInks[2], gInks[3]) * a + mat4x3(gInks[4], gInks[5], gInks[6], gInks[7]) * b + mat4x3(gInks[8], gInks[9], gInks[10], gInks[11]) * c + mat4x3(gInks[12], gInks[13], gInks[14], gInks[15]) * d + mat4x3(gInks[16], gInks[17], gInks[18], gInks[19]) * e + mat4x3(gInks[20], gInks[21], gInks[22], gInks[23]) * f;
}

/** Fold p (and with it a direction and the landmark) into the triangle. */
void kaFold(inout vec3 p, inout vec3 v, inout vec3 o) {
    for (int i = 0; i < 9; i++) {
        bool done = true;
        if (p.y < 0.0) { p.y = -p.y; v.y = -v.y; o.y = -o.y; }
        float d = p.x * KA_W.y - p.y * KA_W.x;
        if (d < 0.0) {
            vec2 n = vec2(KA_W.y, -KA_W.x);
            p.xy -= 2.0 * d * n;
            v.xy -= 2.0 * dot(v.xy, n) * n;
            o.xy -= 2.0 * dot(o.xy, n) * n;
            done = false;
        }
        d = kaDot(p, KA_N3);
        if (d < 0.0) {
            p -= 2.0 * d * KA_N3;
            v -= 2.0 * kaDot(v, KA_N3) * KA_N3;
            o -= 2.0 * kaDot(o, KA_N3) * KA_N3;
            done = false;
        }
        if (done && p.y >= 0.0) break;
    }
}

/** The lantern: a cut stone set with cut stones. */
float kaLantern(vec3 q) {
    float s = 1.0;
    float d = 1e3;
    for (int i = 0; i < 4; i++) {
        q = abs(q);
        float o = (q.x + q.y * 0.62 + q.z - 1.0) * 0.6;
        float b = max(max(q.x, q.z) - 0.62, q.y - 0.95);
        d = min(d, mix(o, b, gLampA) / s);
        if (q.z > q.x) q = q.zyx;
        q.xy = kaRot(0.5 + 0.9 * gLampA) * q.xy;
        q.x -= 0.98 + 0.20 * gLampA;
        q *= 2.25;
        s *= 2.25;
    }
    return d;
}

/** The building at p, height y. */
float kaMap(vec3 p, float y) {
    float dA = kaAsinh(length(p.xy));
    vec3 e = p - KA_C;
    float dC = 2.0 * kaAsinh(0.5 * sqrt(max(kaDot(e, e), 0.0)));
    float se = abs(kaDot(p, KA_N3));
    float dE = kaAsinh(se);
    float u = kaAsinh(abs(p.y) / sqrt(1.0 + se * se));
    float d1 = kaAsinh(abs(p.y));
    float d2 = kaAsinh(abs(p.x * KA_W.y - p.y * KA_W.x));
    float top = gSpring + gRise;

    // The column: base, shaft wrung with chevrons, and a head that opens into a fan.
    float h = (y - gFloor) / (gSpring - gFloor);
    float up = max(y - gSpring + 0.16, 0.0);
    float phi = asin(clamp(se / max(sinh(dC), 1e-4), 0.0, 1.0));
    float r = gThick * (1.0 + 0.9 * exp(-14.0 * max(h, 0.0)) + 0.35 * exp(-90.0 * (h - 0.62) * (h - 0.62)));
    r += gFlare * up * up;
    float cut = smoothstep(1.6, 0.6, dC / 0.2);
    r *= 1.0 + gSwirl * cos(12.0 * phi + gWring * y) * cut + 0.10 * gFine * abs(sin(18.0 * phi)) * cut;
    r *= 1.0 + 2.2 * max(gSwirl - 0.12, 0.0) * sin(26.0 * y - gRun);
    float col = max((dC - r) * 0.62, y - top + 0.10 * dA);
    float d = col;
    gMat = 1;

    // The arches in the walls, folded into foils.
    vec2 a = vec2(u, y - gSpring + 0.05);
    float R = 0.262;
    float ang = atan(a.x, max(a.y, -0.3));
    float foil = abs(sin(1.5 * ang)) * 0.075 * gFoil + abs(sin(4.5 * ang)) * 0.022 * gFoil * gFine;
    float ar = length(a) - R - gNeedle * 0.35 * max(a.y, 0.0) * exp(-18.0 * u * u) + foil;
    float arch = length(vec2(ar, dE)) - 0.016;
    arch = min(arch, length(vec2(ar - 0.045, dE)) - 0.008);
    // Beads strung on it.
    float bead = length(vec3(ar - 0.022, dE, (fract(ang * 9.0) - 0.5) * 0.030)) - 0.010;
    if (a.y < -0.02) { arch = 1e3; bead = 1e3; }
    if (arch < d) { d = arch * 0.8; gMat = 2; }
    if (bead < d && gPath > 0.35) { d = bead * 0.8; gMat = 3; }

    // The vault: ribs from every corner and wall to a ring that stays open.
    float dome = gSpring + 0.18 + gRise * (1.0 - dA * dA / (KA_AC * KA_AC)) + 0.5 * gNeedle * exp(-9.0 * dA);
    float yr = (y - dome) * 0.75;
    float rope = 0.0025 * sin(90.0 * dA + 3.0 * gWring);
    float rib = length(vec2(yr, min(d1, d2))) - 0.0095 - rope;
    // Rings of cusps between them, each half the size of the one below: lace over an open sky.
    float w = atan(p.y, p.x);
    float lace = min(abs(dA - 0.17), abs(dA - 0.27 - 0.030 * abs(cos(14.0 * w))));
    lace = min(lace, abs(dA - 0.42 - 0.060 * abs(cos(7.0 * w)) * (0.6 + 0.8 * gFoil)));
    rib = min(rib, length(vec2(yr, lace)) - 0.0065);
    rib = max(rib, 0.10 - dA);
    if (rib < d) { d = rib * 0.8; gMat = 2; }

    // The lantern hangs in the open.
    vec3 q = vec3(p.x, y - gLamp, p.y) * (dA / max(length(p.xy), 1e-4));
    q.y = y - gLamp;
    float ball = length(q) - gLampR * 1.7;
    if (ball < d && gPath > 0.16) {
        float j = ball > 0.05 ? ball : kaLantern(q / gLampR) * gLampR * 0.8;
        if (j < d) { d = j; gMat = 4; }
    }
    // Spawn: a slim second column in the middle of each arch.
    if (gSpawn > 0.0) {
        float c2 = max(length(vec2(u, dE)) - 0.03 * gSpawn, y - gSpring - 0.1);
        if (c2 < d) { d = c2; gMat = 1; }
    }
    // Never closer to the eye than a hand: it may pass through a wall on its way.
    d = max(d, 0.13 - gPath);
    if (y - gFloor < d) { d = y - gFloor; gMat = 0; }
    return d;
}

/**
 * The inlay: the tiling at p (folded), and in the heart of its tiles the tiling again. x a pixel's size there, note the
 * room's own number. One pattern for floor, columns and sky.
 */
vec3 kaInlay(vec3 p, float px, float note, float shift, float live) {
    vec3 col = vec3(0.0);
    float left = 1.0;
    int levels = 2 + int(step(0.55, gFine) + step(0.5, uFractal));
    for (int k = 0; k < levels; k++) {
        float fk = float(k);
        float dA = kaAsinh(length(p.xy));
        float dE = kaAsinh(abs(kaDot(p, KA_N3)));
        vec3 e = p - KA_C;
        float dC = 2.0 * kaAsinh(0.5 * sqrt(max(kaDot(e, e), 0.0)));
        float w = atan(abs(p.y), max(p.x, 1e-4));
        // Warp fed by warp, in lengths the mirrors leave alone, so it runs through every wall unbroken.
        float f1 = sin(7.0 * dE + 5.0 * dC - gRun);
        float f2 = sin(9.0 * dA + 2.2 * f1 * gFlow + 0.7 * gRun + shift);
        float v = 3.2 * dA + 0.55 * gFlow * f2 + 0.25 * f1 + 0.35 * cos(7.0 * w) * smoothstep(0.1, 0.5, dA) - 0.30 * gRun + shift;
        float band = abs(fract(v) - 0.5) * 2.0;
        float soft = kaSat(px * 7.0);
        band = mix(band, 0.5, max(soft, 0.75 * smoothstep(0.35, 0.0, gFine)));
        float t = note + 0.11 * fk + 0.07 * floor(v + 0.5);
        vec3 c = mix(kaInk(t), kaInk(t + 0.42), smoothstep(0.55, 0.62 + soft, band) * 0.8);
        c *= 0.10 + 0.62 * smoothstep(0.02, 0.75, band) * (0.55 + 0.45 * f2);
        c += kaInk(t + 0.2) * 0.75 * smoothstep(0.13, 0.03, abs(band - 0.58)) * (1.0 - soft);
        // Engraving: fine lines that follow every band.
        float fine = abs(fract(6.0 * v + 0.5 * f2) - 0.5) * 2.0;
        c *= 1.0 - (0.15 + 0.75 * gFine) * smoothstep(0.55, 0.15, fine) * smoothstep(0.045, 0.012, px);
        // Lines of light on the walls of the tiles, stars on their corners.
        float wide = 0.011 + 0.8 * px;
        float line = smoothstep(wide * 1.8, wide * 0.5, dE) * min(0.014 / wide + 0.2, 1.0);
        line = max(line, 0.8 * smoothstep(wide * 1.6, wide * 0.4, abs(dC - 0.10 - 0.03 * cos(9.0 * w))) * (1.0 - soft));
        c = mix(c, mix(kaInk(t + 0.55), vec3(1.0, 0.92, 0.78), 0.45) * (0.55 + 0.75 * live), line);
        // The heart: the whole plane again, in a disc.
        vec2 z = p.xy / (1.0 + p.z) / 0.185;
        float r = length(z);
        float in_ = (1.0 - smoothstep(0.97 - 6.0 * px, 0.99, r)) * smoothstep(0.02, 0.30, gFine);
        c += mix(kaInk(t + 0.6), vec3(1.0), 0.3) * smoothstep(0.10 + 4.0 * px, 0.0, abs(r - 1.03)) * 0.8 * (1.0 - soft);
        col += left * (1.0 - in_) * c;
        left *= in_;
        if (left < 0.01 || k == levels - 1) { col += left * c * 0.8; break; }
        float den = max(1.0 - r * r, 0.03);
        z = kaRot(0.35 * gRun * (k == 0 ? 1.0 : -1.0)) * z;
        px *= 11.0 / den;
        p = vec3(2.0 * z, 1.0 + r * r) / den;
        vec3 a = p, b = p;
        kaFold(p, a, b);
    }
    return col;
}

/** The rose over the vault: where in the tiling direction d looks, and how small a pixel is there. */
vec3 kaRose(vec3 d, inout float px, out float rim) {
    vec3 D = normalize(vec3(gRoseAt, 1.0));
    vec3 X = normalize(cross(vec3(0.0, 1.0, 0.0), D));
    vec3 Y = cross(D, X);
    float f = 2.0 / max(1.0 + dot(d, D), 0.15);
    vec2 z = vec2(dot(d, X), dot(d, Y)) * f / gRose;
    px *= f / gRose;
    // Disc to band: tanh(k z) / tanh(k), the disc at k = 0, the band as k grows, whole again above and below it.
    float k = 0.02 + 1.35 * smoothstep(0.0, 1.0, gModel);
    float half_ = smoothstep(1.0, 2.0, gModel);
    z *= mix(1.0, 0.62, smoothstep(0.0, 1.0, gModel));
    vec2 q = 2.0 * k * z;
    q.x = clamp(q.x, -9.0, 9.0);
    float ch = cosh(q.x) + cos(q.y);
    vec2 w = vec2(sinh(q.x), sin(q.y)) / max(ch, 0.02);
    float tk = tanh(k);
    px *= 2.0 * k / (tk * max(ch, 0.02));
    w /= tk;
    // Band to half-plane: come close to the rim, where it is straight.
    w = mix(w, vec2(0.0, -1.0) + 0.16 * vec2(z.x, z.y + 1.2), half_);
    px = mix(px, 0.16 * 2.0 * px, half_);
    float r2 = dot(w, w);
    if (r2 > 1.0) { w /= r2; px /= r2; }
    r2 = min(dot(w, w), 0.99995);
    float den = 1.0 - r2;
    px *= 2.0 / den;
    rim = den;
    vec3 p = vec3(2.0 * w, 1.0 + r2) / den;
    // It drifts through itself.
    float s = length(gBoost);
    vec2 u = gBoost / max(s, 1e-4);
    float a = dot(p.xy, u);
    p += vec3(u * (a * (cosh(s) - 1.0) + p.z * sinh(s)), a * sinh(s) + p.z * (cosh(s) - 1.0));
    return p;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = kaSat(uKnob[0]), k1 = kaSat(uKnob[1]), k2 = kaSat(uKnob[2]);
    float k3 = kaSat(uKnob[3]), k4 = kaSat(uKnob[4]), k5 = kaSat(uKnob[5]);
    float energy = clamp(uIntensity, 0.0, 2.0);
    float kick = kaSat(sndShaped(SND_KICK_ENV));
    float snare = kaSat(sndShaped(SND_SNARE_ENV));
    float hat = kaSat(0.7 * sndShaped(SND_HAT_ENV) + 0.35 * sndLevel(SND_TREBLE_ATT));
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;

    // The song's form. A build climbs a stage to each bar and goes round after five; a drop is held for its bars.
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = kaSat(SND_BAR_PHASE);
    float ease = smoothstep(0.0, 0.42, phase);
    float bars = SND_SECTION_BARS + ease;
    float on2 = SND_IN_BUILD;
    float climb = SND_CLIMB;
    float c0 = on2 * kaSat(climb), c1 = on2 * kaSat(climb - 1.0), c2 = on2 * kaSat(climb - 2.0);
    float c3 = on2 * kaSat(climb - 3.0), c4 = on2 * kaSat(climb - 4.0);
    float swing = on2 * sin(KA_TAU * 0.2 * max(climb - 5.0, 0.0));
    float drop = SND_IN_DROP;
    float verse = 1.0 - max(on2, drop);
    float alt = 0.5 + 0.5 * cos(3.14159265 * SND_SECTION_GLIDE);

    gHue = 0.86 + 0.9 * (k3 - 0.5) + 0.012 * mt + 0.10 * verse * sin(1.5708 * (SND_BAR_COUNT + ease)) + 0.17 * SND_SECTION_GLIDE + 0.09 * (c1 + c3) + 0.30 * drop;
    gTone = k3;
    kaMix();
    gFine = k1;
    gFlow = 0.35 + 1.1 * k2 + 0.5 * clamp(uWarp + uTurbulence, 0.0, 2.0) + 0.25 * mids;
    gRun = 0.55 * mt + 0.35 * bt;
    gSpawn = clamp(uSpawn, 0.0, 1.0);

    // The building.
    float tall = mix(0.62, 1.45, k5);
    gFloor = -0.42 * tall - 1.5 * drop;
    gSpring = 0.16 * tall;
    gRise = (0.15 + 0.13 * bass * (0.4 + 1.2 * k0)) * tall + 0.10 * c4;
    gNeedle = c4 * (1.0 - 0.5 * abs(swing)) + 0.35 * snare * k0 * verse;
    gThick = (0.026 + 0.050 * k4) * (1.0 + 0.7 * uFrontLayer) * (1.0 - 0.25 * drop);
    gFlare = (1.1 + 2.4 * k4 + 0.9 * bass) * (1.0 - 0.6 * c4) * (1.0 - 0.75 * drop);
    gFoil = kaSat(0.25 + 1.2 * (k4 - 0.3) + 0.35 * sin(0.45 * mt + SND_SECTION_GLIDE)) + 0.9 * snare * (0.3 + k0);
    gSwirl = 0.02 + 0.09 * k2 + 0.24 * k2 * k2 + 0.10 * mids * k0;
    gGlow = 2.4 * k0;
    gWring = 26.0 * (k2 + 0.3) * sin(0.31 * mt) + 30.0 * c1 + 16.0 * mids;
    gLamp = mix(0.20, 0.36, kaSat(SND_PITCH_HEIGHT)) * tall + 0.03 * sin(1.3 * bt) - 1.05 * drop;
    gLampR = 0.070 * (1.0 + 0.25 * bass + 0.5 * uFractal) * (1.0 + 0.5 * drop);
    gLampA = kaSat(0.5 + 0.5 * sin(0.5 * mt + 2.0 * SND_SECTION_GLIDE) + 0.5 * uMorph);

    // The rose: a disc in the verse, a band as the build goes on, a half-plane past it.
    gModel = clamp(0.35 * (0.5 - 0.5 * cos(0.37 * mt + 1.0)) * verse + 1.0 * c1 + 0.8 * c3 + 1.2 * uMorph + 0.7 * drop + 0.5 * (1.0 - alt) * verse, 0.0, 2.0);
    gRose = (0.62 + 0.06 * bass) * (1.0 + 0.5 * uBackLayer) * (1.0 + 0.5 * c2) * mix(0.75, 1.0, smoothstep(0.45, 1.0, uSceneView.x));
    gRoseAt = vec2(0.34 * sin(0.23 * mt + 0.6) * min(uSceneView.x, 1.0), 0.40 + 0.06 * sin(0.31 * bt));
    gBoost = 0.9 * vec2(sin(0.21 * mt), cos(0.17 * mt + 0.5));

    // The kick's ring, and beads.
    gRing = 3.4 * (1.0 - kick);
    gRingOn = smoothstep(0.02, 0.35, kick) * (0.25 + 1.5 * k0);
    gBeads = 0.25 + 1.3 * hat;

    // The eye: round a ring of seven rooms, through the middle of every arch; in the drop over the heart of one.
    float way = 0.235 * mt + 0.05 * bt + 0.5 * SND_SECTION_GLIDE + 0.1 * (uCamTravel - uTime);
    float fell = smoothstep(0.0, 0.55, drop);
    float rad = mix(0.93 + 0.055 * cos(7.0 * way), 0.13 + 0.10 * sin(0.4 * mt), fell);
    vec3 eye = vec3(sinh(rad) * cos(way), sinh(rad) * sin(way), cosh(rad));
    vec3 er = vec3(cosh(rad) * cos(way), cosh(rad) * sin(way), sinh(rad));
    vec3 ea = vec3(-sin(way), cos(way), 0.0);
    float hop = 0.5 + 0.5 * cos(3.14159265 * (SND_BAR_COUNT + ease));
    float y = (mix(-0.30, 0.10, hop) + 0.04 * sin(0.6 * bt)) * tall;
    y = mix(y, gFloor + 0.17, 0.9 * c0 * (1.0 - c2));
    y = mix(y, gSpring + gRise + 0.42 + 0.12 * swing, c2 * (1.0 - c4));
    y = mix(y, 0.42 + 0.16 * cos(KA_TAU * 0.25 * (SND_BAR_COUNT + ease)), smoothstep(0.45, 1.0, drop));
    y += 0.06 * uCamPos.y;
    float turn = 0.55 * sin(0.29 * mt + 0.4) + 0.9 * c3 + 0.6 * swing + 0.35 * (1.0 - alt) + drop * 0.35 * bt;
    float pitch = mix(0.34, -0.02, hop) * verse + 0.10 * sin(0.33 * bt) + 0.08 * on2 - 0.10 * c0 * (1.0 - c2) - 0.62 * c2 * (1.0 - c4) + 0.30 * c4 - 1.33 * drop;
    pitch += drop * 0.55 * smoothstep(1.0, 1.9, bars) * (0.6 + 0.4 * sin(1.5708 * (SND_BAR_COUNT + ease)));
    float roll = 0.10 * sin(0.27 * mt) + 0.45 * c3 * (1.0 - c4) + 0.20 * swing;

    vec3 rd = uCamBasis * normalize(vec3(uv, uCamFocal * mix(0.82, 0.62, drop)));
    rd.xy = kaRot(roll) * rd.xy;
    rd.yz = vec2(rd.y * cos(pitch) + rd.z * sin(pitch), rd.z * cos(pitch) - rd.y * sin(pitch));
    vec3 seen = rd;
    rd.xz = vec2(rd.x * cos(turn) + rd.z * sin(turn), rd.z * cos(turn) - rd.x * sin(turn));
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));

    vec3 p = eye;
    float c = length(rd.xz);
    vec3 v = c > 1e-4 ? (ea * rd.z + er * rd.x) / c : ea;
    float s = rd.y;
    vec3 o = vec3(sinh(0.41), sinh(0.23), 0.0);
    o.z = sqrt(1.0 + dot(o.xy, o.xy));
    kaFold(p, v, o);

    vec3 col = vec3(0.0);
    vec3 through = vec3(1.0);
    float gone = 0.0;       // hyperbolic distance over the ground
    float path = 0.0;
    float glow = 0.0;
    int most = int(clamp(uSteps * 0.9, 40.0, float(KA_STEPS)));
    int used = 0;
    for (int leg = 0; leg < 2; leg++) {
        bool hit = false;
        float t = 0.0;
        for (int i = 0; i < KA_STEPS; i++) {
            if (used >= most || i > most - 40 * leg || gone > KA_FAR) break;
            used++;
            gPath = path + float(leg);
            float d = kaMap(p, y);
            if (gMat == 4) glow += exp(-26.0 * max(d, 0.0)) * 0.022;
            if (d < 0.0012 + 0.8 * px * path) { hit = true; break; }
            if (y > gSpring + gRise + gNeedle + 0.35 && s > 0.0) break;
            d = min(d * 0.95, 0.30);
            path += d;
            float g = d * c;
            gone += g;
            y += d * s;
            float ex = exp(g), ch = 0.5 * (ex + 1.0 / ex), sh = 0.5 * (ex - 1.0 / ex);
            vec3 np = ch * p + sh * v;
            v = sh * p + ch * v;
            p = np;
            kaFold(p, v, o);
            p.z = sqrt(1.0 + dot(p.xy, p.xy));
            v += kaDot(p, v) * p;
        }
        // What this leg came to: stone, or the rose.
        float room = log(max(o.z, 1.0) + sqrt(max(o.z * o.z - 1.0, 0.0)));
        float note = floor(mod(room * 7.3, 12.0));
        float lit = hit ? sndChroma(note) * sndChroma(note) * gGlow : 0.35 * mids;
        float rim = 1.0;
        vec3 at = p;
        float foot = px * path * 1.1 * (hit && gMat == 0 ? inversesqrt(max(abs(s), 0.04)) : 1.2);
        int mat = gMat;
        vec3 n = vec3(0.0, 0.0, 1.0);
        vec3 e1 = vec3(1.0, 0.0, 0.0), e2 = vec3(0.0, 1.0, 0.0);
        if (hit) {
            // The normal, in a frame of the curved plane at p.
            e1 = vec3(1.0, 0.0, 0.0) + p.x * p;
            e1 /= sqrt(kaDot(e1, e1));
            e2 = vec3(0.0, 1.0, 0.0) + p.y * p;
            e2 -= kaDot(e2, e1) * e1;
            e2 /= sqrt(kaDot(e2, e2));
            if (mat != 0) {
                n = vec3(0.0);
                float eps = 0.0015 + 0.6 * px * path;
                for (int i = min(int(uLife), 0); i < 4; i++) {
                    vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
                    vec3 q = p + eps * (k.x * e1 + k.y * e2);
                    q.z = sqrt(1.0 + dot(q.xy, q.xy));
                    n += k * kaMap(q, y + eps * k.z);
                }
                n = normalize(n + 1e-6);
            }
        } else {
            vec3 dir = leg == 0 ? seen : vec3(seen.x, abs(seen.y) * 0.9 + 0.05, seen.z);
            foot = px * 1.2;
            at = kaRose(dir, foot, rim);
            vec3 a = at, b = at;
            kaFold(at, a, b);
        }
        float shift = hit && mat != 0 ? 2.2 * y : 0.0;
        vec3 inlay = kaInlay(at, foot, hit ? 0.083 * note : 0.30, shift, lit + (hit ? 0.0 : 0.4));
        float far = 1.0 - exp(-0.050 * gone * gone);
        vec3 mist = kaInk(0.62) * vec3(0.16, 0.15, 0.20);
        float ringAt = exp(-60.0 * (gone - gRing) * (gone - gRing)) * gRingOn;
        vec3 mirror = vec3(0.0);
        vec3 c3_;
        if (!hit) {
            float edge = exp(-9.0 * rim);
            c3_ = inlay * (0.85 - 0.55 * edge) + kaInk(0.12) * 0.55 * exp(-60.0 * rim);
            float rr = (1.0 - rim) - (1.0 - kick);
            c3_ += kaInk(0.5) * exp(-40.0 * rr * rr) * gRingOn * 0.35;
            c3_ = mix(c3_, mist * 1.4, smoothstep(0.16, -0.02, seen.y * (leg == 0 ? 1.0 : 1.2)) * 0.8);
        } else {
            vec3 dir = vec3(kaDot(v, e1) * c, kaDot(v, e2) * c, s);
            float ndv = clamp(-dot(dir, n), 0.0, 1.0);
            float fr = pow(1.0 - ndv, 3.0);
            // Light from the lantern of the room, from the open vault, and from the eye.
            vec3 L = vec3(-p.xy, 0.0);
            L = vec3(kaDot(L, e1), kaDot(L, e2), gLamp - y);
            float ll = max(length(L), 0.05);
            float lamp = max(dot(n, L) / ll, 0.0) / (1.0 + 9.0 * ll * ll);
            float sky = 0.5 + 0.5 * n.z;
            vec3 own = kaInk(0.083 * note + 0.10);
            vec3 lampCol = mix(own, vec3(1.0, 0.85, 0.62), 0.35) * (0.45 + 0.35 * gGlow + 2.4 * lit);
            vec3 h = reflect(dir, n);
            float spec = pow(max(dot(h, L / ll), 0.0), 30.0);
            if (mat == 0) {
                c3_ = inlay * (0.45 + 1.1 * lamp * (0.4 + 0.5 * gGlow) + 0.9 * lit);
                mirror = vec3(0.30 + 0.55 * fr) * (0.5 + 0.8 * gTone);
            } else if (mat == 1) {
                vec3 stone = mix(vec3(0.85, 0.78, 0.70), own, 0.35 + 0.4 * gTone);
                c3_ = mix(stone * 0.5, inlay * 1.25, 0.55 + 0.35 * gTone) * (0.22 + 0.5 * sky * ndv + 1.5 * lamp) + lampCol * spec * 0.5;
                c3_ += kaInk(0.083 * note + 0.5) * fr * 0.5;
                mirror = vec3(0.10 + 0.5 * fr) * gTone;
            } else if (mat == 2) {
                vec3 gold = mix(vec3(1.0, 0.70, 0.30), kaInk(0.083 * note + 0.58), 0.25 + 0.6 * gTone);
                c3_ = gold * (0.16 + 0.55 * sky * ndv + 1.4 * lamp) + lampCol * spec * 0.8 + gold * fr * 0.35;
            } else if (mat == 3) {
                c3_ = mix(own, vec3(1.0, 0.62, 0.25), 0.4) * (0.15 + 0.5 * ndv * ndv + 0.5 * fr) * (0.5 + 1.6 * gBeads);
            } else {
                // The lantern: dark glass, its facets lit from within where they turn from the eye.
                vec3 glass = mix(kaInk(0.083 * note + 0.55), own, 0.5 + 0.5 * n.z);
                c3_ = glass * (0.10 + 0.55 * ndv * ndv + (0.4 + 1.6 * lit) * fr) + inlay * 0.35;
                c3_ += vec3(1.0, 0.85, 0.6) * (0.75 * fr + pow(max(dot(h, normalize(vec3(0.3, 0.2, 0.9))), 0.0), 14.0));
                mirror = vec3(0.12 + 0.4 * fr);
            }
            c3_ += (mat == 0 ? inlay * 2.2 + own * 0.3 : own * 0.8) * ringAt;
            c3_ = mix(c3_, mist * (1.0 + 0.8 * lit), far);
        }
        col += through * c3_ * (leg == 0 ? 1.0 : 1.05);
        through *= mirror * (1.0 - far);
        if (!hit || max(through.x, max(through.y, through.z)) < 0.03) break;
        // On, off the glass.
        vec3 dir = vec3(kaDot(v, e1) * c, kaDot(v, e2) * c, s);
        dir = reflect(dir, n);
        c = max(length(dir.xy), 1e-4);
        v = (dir.x * e1 + dir.y * e2) / c;
        s = dir.z;
        p += 0.004 * (n.x * e1 + n.y * e2);
        p.z = sqrt(1.0 + dot(p.xy, p.xy));
        v += kaDot(p, v) * p;
        y += 0.004 * n.z + (mat == 0 ? 0.002 : 0.0);
        if (mat != 0) seen = vec3(seen.xy + 0.7 * n.xz, seen.z);
        else seen.y = -seen.y;
        seen = normalize(seen);
    }
    col += mix(kaInk(0.2), vec3(1.0, 0.85, 0.6), 0.4) * min(glow, 0.8) * (0.35 + 0.5 * mids);
    col *= 0.55 + 0.45 * energy;
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.18), 0.0);
    col = 1.0 - exp(-1.7 * col);
    col = mix(col, col * col * (3.0 - 2.0 * col), 0.65);
    fragColor = vec4(grade(col), 1.0);
}
