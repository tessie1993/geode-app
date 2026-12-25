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
//#include lib_shade

// Fold Vault: a dome that never stops opening upward.
//
// Shape and fractal family: a hyperbolic honeycomb ([3,4,4], the mirror group of the Gaussian integers) hung as a
// muqarnas ceiling. Space is folded in a lattice of upright mirrors and inverted in a ball, over and over; in that
// space every cell is the same size, in this one they shrink toward the ceiling without end, so ribs spring from ribs
// and niches open in niches. All of it is grown from one corner: as the corner wanders in its cell the ribs, rings and
// rose windows melt from lattice to chain to coral to lace, with nothing cut.
//
// You stand among braided pillars on a floor of dark glass that mirrors everything, a thorned lantern overhead, and
// look by turns across the hall and straight up into the crown. One marbled tide runs in the windows, the pillars,
// the floor and the sky. The ceiling's curve is one number: dome, flat, globe.
//
// Music
//   bars          the crown opens upward: each bar draws the whole vault outward, and after a few it is itself again
//   bass          the curve of the dome
//   kick          a ring of swollen, burning ribs that runs out from the crown, and across floor and sky
//   snare         the corner the cells are grown from is jerked upward: every cell snaps and settles
//   notes         each ring of the crown is one of the twelve; those that sound are lit
//   mids          stir the tide
//   hats, treble  gilt on the rose windows, threads in the far lace
//   pitch         the lantern's height
//   build         a step a bar: the dome is pressed flat and low, its tiers hang deeper, pillars wring, the lantern swells
//   drop          the ceiling bulges through into a jewelled globe, wound as a whirlpool, under open sky, and the lantern flies
//                 apart into one for every pillar
//
// Knobs: 0 PULSE how hard the music strikes; 1 TEXTURE how small the smallest cells are; 2 FLOW how wild the tide runs
// and how far the pillars wring; 3 TONE from night glass with burning edges to enamel and gold; 4 BUILD how deep and
// stout the tiers hang; 5 SPACE the ceiling's curve, from a hanging globe to a close cocoon.
// Morph moves the corner on, Warp and Turbulence stir the tide, Formula goes from ribs to windows to pearls, Spawn
// takes the lantern apart, Fractal builds the painted cells too, the layers move pillars and vault, Life opens small
// copies, Soft shadows and Escape colour do as they say.
//
// Cost: at most 72 steps of 9 folds, 8 more at the hit, no noise and no texture. Written from scratch.

#define V_TAU 6.2831853
#define V_RATE(k) (V_TAU * float(k) / 7100.0)
#define V_STEPS 72
#define V_FOLDS 9
#define V_INKS 24
#define V_ETA vec4(-1.0, 1.0, 1.0, 1.0)

vec3 gInk[V_INKS];
float gDrive;
float gPulse;
float gKick;
float gSnare;
float gHat;
float gBass;
float gMid;
float gTre;
/** Bars gone by, each step taken in the first part of the bar. */
float gStep;
float gClimb;
float gOpen;
float gFar;
float gHue;
float gTide;
float gStir;
vec3 gGold;
float gBody;
float gEdge;

/** The vault's own curve: over 0 a dome, 0 a flat ceiling, under 0 a globe hanging from the sky. */
float gCurve;
float gTop;
float gScale;
vec2 gZoom;
vec2 gSpot;
vec2 gGain;
float gPole;
float gSwirl;
float gCalm;
float gDeep;
/** How far up the zoom is, as a log of size; and what a pixel covers where the ray is. */
float gRise1;
float gPixel;
vec3 gEye;
float gFine;
float gWave;
float gWaveUp;
/** The corner every cell is grown from: in the half-space, and as a four-vector; its heights over the four mirrors. */
vec3 gSeed;
vec4 gRise;
vec4 gRiseN;
vec4 gThick;
float gPearl;
vec4 gPlateA;
vec4 gPlateB;
vec4 gHole;
int gFolds;

float gColumns;
float gPillarR;
float gPillarUp;
float gTwistC;
float gFloorY;
vec3 gLampAt;
float gLampR;
float gLampOut;
mat2 gLampA;
mat2 gLampB;

/** What the last reading was nearest to: 0..3 a rib, 4 and 5 a plate, 6 the last lace, 7 a pillar, 8 the lantern. */
float gWho;
vec4 gOrbit;
vec2 gCeil;
vec2 gLampT;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}

vec2 cmul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

/** The four-vector at right angles to three others. */
vec4 cross4(vec4 a, vec4 b, vec4 c) {
    return vec4(
        dot(a.yzw, cross(b.yzw, c.yzw)),
        -dot(a.xzw, cross(b.xzw, c.xzw)),
        dot(a.xyw, cross(b.xyw, c.xyw)),
        -dot(a.xyz, cross(b.xyz, c.xyz)));
}

/** A point of the half-space on the hyperboloid. */
vec4 lift(vec3 z) {
    float r2 = dot(z, z);
    return vec4(1.0 + r2, 2.0 * z.xy, r2 - 1.0) / (2.0 * z.z);
}

/** How high z stands over the four mirrors of its cell. */
vec4 heights(vec3 z) {
    return vec4(0.5 * (dot(z, z) - 1.0), 0.5 - z.x, 0.70710678 * (z.x - z.y), z.y) / z.z;
}

vec4 plateOf(vec4 S, vec4 la, vec4 lb) {
    vec4 f = cross4(S, la * V_ETA, lb * V_ETA);
    return f / sqrt(max(dot(f * f, V_ETA), 1.0e-6));
}

float asinhp(float x) { return log(x + sqrt(x * x + 1.0)); }

/** The vault. */
float vault(vec3 p) {
    vec3 P = vec3(p.x, p.z, gTop - p.y);
    float r2 = dot(P, P);
    float b = 0.5 * gCurve;
    // Its height over the ceiling, whatever the ceiling's curve.
    float high = P.z - b * r2;
    if (high < 1.0e-4) { gWho = 6.0; gCeil = P.xy; return high; }
    // It hangs down in tiers, lower and higher ones by turns, five ways round.
    float out_ = length(P.xy);
    float tier = 0.5 + 0.5 * cos(5.9207 * (log(out_ + 0.05) - gRise1));
    float over = high - gDeep * (0.55 + 0.75 * tier * tier);
    if (over > 0.3) { gWho = 6.0; return over * 0.75; }
    float j = 1.0 - 2.0 * b * P.z + b * b * r2;
    vec3 w = vec3(P.xy, high) / max(j, 1.0e-4);
    gCeil = w.xy;
    float ring = length(w.xy);
    float lift_ = exp(-7.0 * (ring - gWave) * (ring - gWave)) * gWaveUp;
    // On the drop it is swirled about the crown, so that no side of it mirrors another.
    if (gSwirl > 0.0) w.xy = turn(gSwirl * ring) * w.xy;
    w *= gScale;
    w.xy = cmul(w.xy, gZoom);
    w.z *= length(gZoom);
    // To the mirror world: the crown goes to gSpot, and gPole says how far space closes on itself round it.
    w /= max(dot(w, w), 1.0e-9);
    w.xy = vec2(w.x - gPole, -w.y);
    w /= max(dot(w, w), 1.0e-9);
    w.y = -w.y;
    w.xy = gSpot + cmul(gGain, w.xy);
    w.z *= length(gGain);
    float turns = 0.0;
    float trap = 1.0;
    for (int i = 0; i < V_FOLDS; i++) {
        w.xy = abs(w.xy - floor(w.xy + 0.5));
        if (w.x < w.y) w.xy = w.yx;
        float l = dot(w, w);
        trap = min(trap, l);
        if (l >= 1.0 || i >= gFolds) break;
        w /= l;
        turns += 1.0;
    }
    vec4 u = heights(w);
    vec3 off = w - gSeed;
    float c = 1.0 + dot(off, off) / (2.0 * w.z * gSeed.z);
    vec4 a = (c + gRise * u) / gRiseN;
    vec4 s2 = a * a - u * u - 1.0;
    float ball = c * c - 1.0;
    vec4 past = step(a * gRise, u * gRiseN);
    s2 = sqrt(max(mix(s2, vec4(ball), past), 0.0));
    vec4 thick = gThick * (1.0 + 1.1 * lift_);
    vec4 d4 = s2 - thick;
    float pearl = sqrt(max(ball, 0.0)) - gPearl * (1.0 + 0.8 * lift_);
    float d = d4.x;
    float who = 0.0;
    if (d4.y < d) { d = d4.y; who = 1.0; }
    if (d4.z < d) { d = d4.z; who = 2.0; }
    if (d4.w < d) { d = d4.w; who = 3.0; }
    if (pearl < d) { d = pearl; who = 0.0; }
    // The rose windows: a plate round every place where the mirrors cross.
    vec4 X = lift(w);
    float ax = sqrt(max((u.x * u.x + u.y * u.y + u.x * u.y) / 0.75, 0.0));
    float bx = sqrt(max((u.y * u.y + u.z * u.z + 1.41421356 * u.y * u.z) / 0.5, 0.0));
    float pa = max(abs(dot(gPlateA, X)) - 0.035, max(gHole.x - ax, ax - gHole.y));
    float pb = max(abs(dot(gPlateB, X)) - 0.035, max(gHole.z - bx, bx - gHole.w));
    if (pa < d) { d = pa; who = 4.0; }
    if (pb < d) { d = pb; who = 5.0; }
    gOrbit = vec4(turns, trap, who < 3.5 ? (who < 0.5 ? u.x : who < 1.5 ? u.y : who < 2.5 ? u.z : u.w) : who < 4.5 ? ax : bx, lift_);
    // Finer than a few pixels it is no longer built but painted.
    float lace = high - gFine * gPixel * (1.0 + 0.9 * gCalm * smoothstep(1.5, 5.0, ring));
    // From the hyperbolic length to this room's: near the ceiling everything is small.
    float D = asinhp(max(d, 0.0));
    float e = d > 0.0 ? high * (1.0 - exp(-D)) : high * max(d, -0.2);
    if (lace < e) { e = lace; who = 6.0; }
    // Room to stand in.
    e = max(e, 1.0 - length(p - gEye));
    gWho = who;
    return max(e, over) * (1.0 - 0.3 * min(gSwirl, 1.0));
}

float pillars(vec3 p) {
    float r = length(p.xz);
    float w = V_TAU / gColumns;
    float a = atan(p.z, p.x) + 0.5 * w;
    a = mod(a, w) - 0.5 * w;
    vec2 q = r * vec2(cos(a), sin(a)) - vec2(gPillarR, 0.0);
    float y = p.y - gFloorY;
    float up = clamp(y / max(gPillarUp, 0.01), 0.0, 1.0);
    // Slim at the waist, flaring to a fan above and a foot below.
    float R = (0.12 + 0.34 * pow(up, 5.0) + 0.16 * exp(-7.0 * up)) * (1.0 + 0.4 * uFrontLayer);
    float l = length(q);
    float reach = l - R - 0.12;
    float cap = y - gPillarUp;
    if (max(reach, cap) > 0.2) return max(reach, cap);
    q = turn(gTwistC * y) * q;
    float th = atan(q.y, q.x);
    float flute = 0.5 + 0.5 * cos(6.0 * th);
    return max(l - R * (0.78 + 0.30 * flute), cap) * 0.6;
}

float lantern(vec3 p) {
    vec3 q = p;
    if (gLampOut > 0.01) {
        // On the drop it comes apart into one for every pillar.
        float w = V_TAU / gColumns;
        float a = mod(atan(p.z, p.x) + 0.5 * w, w) - 0.5 * w;
        q.xz = length(p.xz) * vec2(cos(a), sin(a)) - vec2(gLampOut, 0.0);
    }
    q -= gLampAt;
    float bound = length(q) - gLampR * 1.35;
    if (bound > 0.15) return bound;
    q /= gLampR;
    // Wound a little, so that it never looks the same left and right.
    q.xz = turn(0.9 * q.y + 0.6 * q.x) * q.xz;
    float s = 1.0;
    float d = 1.0e3;
    gLampT = vec2(1.0e3);
    for (int i = 0; i < 3; i++) {
        q.xz = gLampA * q.xz;
        q.xy = gLampB * q.xy;
        q = abs(q);
        // An octahedral blade, and the next smaller one on its shoulder.
        if (q.x < q.y) q.xy = q.yx;
        if (q.x < q.z) q.xz = q.zx;
        float e = (q.x * 0.30 + q.y + q.z - 0.30) * 0.66 / s;
        if (e < d) { d = e; gLampT.x = float(i); gLampT.y = q.x; }
        q.x -= 0.40;
        q *= 2.0;
        s *= 2.0;
    }
    return d * gLampR * 0.8;
}

float map(vec3 p) {
    float d = vault(p);
    float who = gWho;
    if (gPillarUp > 0.02) {
        float e = pillars(p);
        if (e < d) { d = e; who = 7.0; }
    }
    float e = lantern(p);
    if (e < d) { d = e; who = 8.0; }
    gWho = who;
    return d;
}

/** The one tide: marbled bands, warp fed by warp. px is what a pixel covers there, other how far off in hue its lines are. */
vec4 tide(vec2 q, float px, float other) {
    vec2 a = q + gStir * vec2(sin(1.7 * q.y + gTide), cos(1.3 * q.x - 0.7 * gTide));
    vec2 b = a + 0.7 * gStir * vec2(sin(2.9 * a.y - 1.3 * gTide + 1.0), sin(2.3 * a.x + gTide + 4.0));
    vec2 c2 = b + 0.35 * gStir * vec2(sin(5.3 * b.y + 0.9 * gTide), sin(4.7 * b.x - 1.1 * gTide + 2.0));
    float v = sin(1.6 * c2.x + 0.8 * sin(1.1 * c2.y)) + 0.7 * sin(2.1 * c2.y + 1.4 * a.x);
    float f = 2.6 * v + 0.7 * length(c2 - q);
    float w = 9.0 * px * (0.6 + 2.0 * gStir * gStir);
    float l = abs(fract(f) - 0.5) * 2.0;
    float keep = 1.0 - smoothstep(0.3, 1.0, w);
    float line = smoothstep(0.80 - w, 0.97, l) * keep;
    float fine = smoothstep(0.6, 1.0, abs(fract(4.0 * f) - 0.5) * 2.0) * (1.0 - smoothstep(0.08, 0.3, w));
    float hue = gHue + 0.07 * v + 0.035 * floor(f);
    vec3 c = ink(hue) * (0.05 + 0.30 * smoothstep(-1.4, 1.5, v)) * (0.65 + 0.35 * l + 0.5 * fine);
    c += mix(ink(gHue + other + 0.05 * v), gGold, 0.25) * line * 0.75;
    return vec4(c, line);
}

/** The far lace: the same tiling cut by a flat sheet, thin as thread. x the thread, y how deep. */
vec2 farLace(vec2 q, float px) {
    vec3 z = vec3(q, 0.05);
    float s = 1.0;
    float k = 0.0;
    for (int i = 0; i < 6; i++) {
        z.xy = abs(z.xy - floor(z.xy + 0.5));
        if (z.x < z.y) z.xy = z.yx;
        float l = dot(z, z);
        if (l >= 1.0) break;
        z /= l;
        s /= l;
        k += 1.0;
    }
    vec4 u = heights(z) * z.z / s;
    float d = min(abs(u.x), min(u.y, u.z));
    float w = max(px, 0.004);
    return vec2(exp(-d * d / (w * w)), k);
}

/** Night: the tide in one deep colour, and the far lace on it. q is across and up from the horizon. */
vec3 sky(vec2 q) {
    float r = length(q - vec2(0.0, 0.7));
    q *= (1.0 - 0.35 * uBackLayer) * (1.0 + gWaveUp * 0.25 * exp(-30.0 * (r - 0.2 * gWave) * (r - 0.2 * gWave)));
    vec3 c = tide(2.6 * q, 0.005, 0.13).rgb;
    vec2 la = farLace(turn(0.12 * gStep) * q * (1.6 + 0.3 * sin(0.4 * gStep)) + vec2(0.5), 0.005);
    return c * 0.9 + ink(gHue + 0.20 + 0.06 * la.y) * la.x * (0.14 + 0.10 * la.y + 0.5 * gTre);
}

void setup() {
    for (int i = 0; i < V_INKS; i++) {
        vec3 c = pal(float(i) / float(V_INKS));
        float l = dot(c, vec3(0.3, 0.6, 0.1));
        c = max(mix(vec3(l), c, 1.1), 0.0);
        gInk[i] = c * mix(c, vec3(1.0), 0.18);
    }
    gGold = mix(vec3(1.0, 0.60, 0.20), ink(0.1), 0.25);
    float k3 = clamp(uKnob[3], 0.0, 1.0);
    gBody = k3 < 0.5 ? mix(0.10, 1.0, 2.0 * k3) : mix(1.0, 1.5, 2.0 * k3 - 1.0);
    gEdge = k3 < 0.5 ? mix(3.0, 0.7, 2.0 * k3) : 0.7;
    gDrive = clamp(SND_DRIVE * 1.4, 0.0, 1.0);
    gPulse = 2.0 * uKnob[0] * gDrive;
    gKick = clamp(sndShaped(SND_KICK_ENV), 0.0, 1.0);
    gSnare = clamp(sndShaped(SND_SNARE_ENV), 0.0, 1.0) * gPulse;
    gHat = clamp(sndShaped(SND_HAT_ENV), 0.0, 1.0) * gPulse;
    gBass = clamp(sndLevel(SND_BASS_ATT) - 0.5, -0.4, 0.6) * gPulse;
    gMid = clamp(sndLevel(SND_MID_ATT) - 0.5, -0.4, 0.8) * gPulse;
    gTre = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) * gPulse;
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float ease = smoothstep(0.0, 0.42, ph);
    gStep = max(SND_BAR_COUNT + ease - 1.0, 0.0);
    bool build = abs(SND_SECTION_STATE - 2.0) < 0.5;
    bool drop = abs(SND_SECTION_STATE - 3.0) < 0.5;
    float bars = SND_SECTION_BARS + ph;
    gClimb = SND_CLIMB;
    gOpen = SND_IN_DROP;
    float grow = 1.0 - exp(-0.45 * gClimb);
    float slow = uTime * V_RATE(120);
    float k5 = 2.0 * neonKnob(5);

    gHue = 0.56 + 0.5 * neonKnob(3) + 0.035 * gStep + 0.30 * gOpen + 0.06 * gClimb;
    gStir = 0.08 + 0.35 * uKnob[2] * uKnob[2] + 0.62 * uKnob[2] + 0.4 * neonFlow() + 0.4 * neonChaos();
    gTide = 0.35 * SND_MID_TIME + 0.12 * SND_BASS_TIME;

    gCurve = mix(0.24, 0.02, grow);
    gCurve = mix(gCurve, -0.40, gOpen) * (1.0 + 0.16 * gBass);
    gCurve += k5 < 0.0 ? 0.62 * k5 * (1.0 - gOpen) + 0.25 * k5 * gOpen : 0.08 * k5;
    gTop = mix(4.6, 3.4, grow);
    gTop = mix(gTop, 3.1, gOpen) - (k5 < 0.0 ? -0.9 * k5 * (1.0 - gOpen) : 0.2 * k5);
    gScale = 0.19;
    // Ever upward: one whole turn of this zoom is the vault itself again.
    float up = fract(0.16 * gStep + 0.05 * SND_BASS_TIME);
    gRise1 = 1.0612 * up;
    float hold = mix(up, 0.0, gOpen);
    gZoom = exp(-1.0612 * hold) * vec2(cos(2.23703 * hold), sin(2.23703 * hold));
    // Two fixed points of the tiling hold the ends of the zoom; on the drop the crown goes to a fourfold axis instead.
    gSpot = mix(vec2(1.529085, 0.742935), vec2(0.44, 0.53), gOpen);
    gSwirl = 0.95 * gOpen;
    gCalm = 1.0 - gOpen;
    gGain = mix(vec2(2.05817, 0.48587), vec2(1.1 + 0.35 * sin(0.8 * gStep), 0.0), gOpen);
    gPole = 1.0 - gOpen;
    gDeep = (0.40 + 1.1 * uKnob[4] + 0.2 * gOpen) * (1.0 + 0.30 * grow) * (1.0 + 0.4 * uBackLayer);
    gWave = 7.0 * (1.0 - gKick);
    gWaveUp = gKick * gPulse;

    // The seed corner wanders in its cell.
    float id = SND_SECTION_GLIDE;
    float t1 = 0.62 * gStep + 2.6 * neonForm() + 0.9 * id;
    float sx = 0.27 + 0.20 * sin(t1);
    float sy = sx * (0.5 + 0.45 * sin(0.7 * t1 + 1.0));
    float sh = sqrt(max(1.0 - sx * sx - sy * sy, 0.2)) * (1.12 + 0.35 * sin(0.45 * t1 + 2.0) * 0.5 + 0.2 * gSnare);
    gSeed = vec3(sx, sy, sh);
    gRise = max(heights(gSeed), 0.0);
    gRiseN = sqrt(1.0 + gRise * gRise);
    float th = 0.45 + 1.1 * uKnob[4];
    vec3 pick = vec3(1.0 - smoothstep(0.0, 0.5, uFormula), 0.0, smoothstep(0.5, 1.0, uFormula));
    pick.y = 1.0 - pick.x - pick.z;
    gThick = vec4(0.085, 0.060, 0.045, 0.045) * th * (1.0 + 0.7 * gBass) * (1.0 - 0.45 * pick.y - 0.55 * pick.z);
    gPearl = 0.10 * th + 0.15 * pick.z;
    vec4 S = lift(gSeed);
    vec4 l0 = vec4(0.0, 0.0, 0.0, 1.0);
    vec4 l1 = vec4(0.5, -1.0, 0.0, -0.5);
    vec4 l2 = vec4(0.0, 0.70710678, -0.70710678, 0.0);
    gPlateA = plateOf(S, l0, l1);
    gPlateB = plateOf(S, l1, l2);
    vec4 r = gRise;
    float ra = sqrt((r.x * r.x + r.y * r.y + r.x * r.y) / 0.75);
    float rb = sqrt((r.y * r.y + r.z * r.z + 1.41421356 * r.y * r.z) / 0.5);
    gHole = vec4(mix(0.62, 0.16, pick.y) * ra, 0.93 * ra, mix(0.55, 0.12, pick.y) * rb, 0.93 * rb);
    gFolds = 8;
    gFine = 8.0 * exp2(1.7 * (1.0 - 2.0 * uKnob[1])) * (uKnob[1] > 0.5 ? 1.0 : 1.4 - 0.8 * uKnob[1]) * (1.0 - 0.5 * clamp(uFractal, 0.0, 1.0));

    gFloorY = -1.7;
    gColumns = 9.0;
    gPillarR = mix(3.0, 4.6, gOpen);
    gPillarUp = (gTop - gFloorY - 0.5) * (1.0 - 0.45 * gOpen);
    gTwistC = 2.4 * uKnob[2] + 1.6 * grow + 1.2 * neonFlow();
    gLampOut = (gPillarR - 0.1) * max(gOpen, 0.55 * clamp(uSpawn, 0.0, 1.0));
    gLampAt = vec3(0.0, mix(1.35, 1.9, gOpen) + 0.5 * (clamp(SND_PITCH_HEIGHT, 0.0, 1.0) - 0.3), 0.0);
    gLampR = 0.62 * (1.0 + 0.16 * gKick * gPulse + 0.35 * grow * (1.0 - gOpen)) * (1.0 + 0.4 * uFrontLayer) * (1.0 - 0.5 * clamp(uSpawn, 0.0, 1.0) * (1.0 - gOpen));
    gLampA = turn(0.4 * gStep + slow);
    gLampB = turn(0.55 + 0.3 * sin(0.5 * gStep));
    gFar = 16.0;
}

void main() {
    vec2 uv = growBirths2(view());
    setup();
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    // Round the hall, and up: by turns across it and straight into the crown.
    float yaw = 0.45 * gStep + 0.3 + 0.45 * gOpen;
    float nod = 0.5 + 0.5 * sin(1.9 * gStep + 0.9);
    float lookUp = mix(mix(0.42, 1.25, nod), 1.42 - 0.35 * smoothstep(0.6, 2.2, SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0)), gOpen);
    float away = mix(mix(2.0, 0.7, nod), 1.0, gOpen);
    vec2 far2 = vec2(rd.x / (0.4 + abs(rd.z)), lookUp + atan(rd.y, max(rd.z, 0.05)));
    rd.yz = turn(lookUp) * rd.yz;
    rd.xz = turn(yaw) * rd.xz;
    ro = vec3(0.0, mix(-1.1 + 0.8 * sin(0.8 * gStep + 1.0) * nod, -1.2, gOpen), -away);
    ro.xz = turn(yaw) * ro.xz;
    gEye = ro;

    float pix = 1.0 / (uCamFocal * uResolution.y * 0.5);
    float tf = rd.y < -1.0e-3 ? (gFloorY - ro.y) / rd.y : 1.0e3;
    float t = 0.05;
    bool hit = false;
    float used = 0.0;
    float glow = 0.0;
    float n = min(uSteps * 0.7, float(V_STEPS));
    // The floor is a mirror: a ray that meets it goes on, turned up.
    vec3 at = ro;
    vec3 way = rd;
    bool wetFloor = false;
    for (int i = 0; i < V_STEPS; i++) {
        if (float(i) >= n || t > gFar) break;
        used = float(i);
        if (!wetFloor && t > tf) {
            wetFloor = true;
            t = tf + 0.01;
            at.y = 2.0 * gFloorY - ro.y;
            way.y = -way.y;
        }
        gPixel = pix * t;
        float d = map(at + way * t);
        if (d < gPixel) { hit = true; break; }
        if (gWho > 7.5) glow += exp(-16.0 * d) * min(d, 0.06);
        t += d * 0.85;
    }
    if (!hit && tf < gFar) wetFloor = true;
    vec3 col;
    vec3 gold = gGold * (0.5 + 0.5 * neonGlow());
    ro = at;
    rd = way;
    vec3 back = sky(vec2(far2.x, wetFloor ? -far2.y : far2.y));
    if (hit) {
        vec3 p = ro + rd * t;
        float who = gWho;
        vec4 orb = gOrbit;
        vec2 ce = gCeil;
        vec2 lt = gLampT;
        vec2 e = vec2(1.0, -1.0) * max(gPixel, 0.0008);
        vec3 g = vec3(0.0);
        vec3 nor = -rd;
        float shade = 1.0;
        // Four looks for the way it faces, four toward the lantern for what stands in its light.
        for (int i = min(int(uSteps), 0); i < 8; i++) {
            if (i == 4) {
                nor = length(g) > 1.0e-9 ? normalize(g) : -rd;
                if (uShadow <= 0.0) break;
            }
            vec3 k = i == 0 ? e.xyy : i == 1 ? e.yyx : i == 2 ? e.yxy : e.xxx;
            float far1 = 0.05 * exp2(float(i - 4) * 1.1);
            if (i > 3) k = 0.02 * nor + normalize(mix(vec3(0.0, gLampAt.y, 0.0) - p, nor, 0.3)) * far1;
            float d = map(p + k);
            if (i < 4) g += k * d;
            else shade = min(shade, clamp(1.6 * d / far1 + 0.1, 0.0, 1.0));
        }
        shade = shadeLight(shade, 1.0);
        float esc = shadeEscape(shadeTrapPoint(orb.y)) * 0.8 + 0.04 * uEscapeColor * orb.x;
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        float occ = clamp(1.15 - used / n, 0.15, 1.0);
        vec3 L = vec3(0.0, gLampAt.y, 0.0) - p;
        float ld = length(L);
        L /= ld;
        float lit = clamp(dot(nor, L) * 0.7 + 0.3, 0.0, 1.0) * 3.2 / (1.0 + 0.25 * ld * ld) * shade;
        vec3 r = reflect(rd, nor);
        float spec = pow(clamp(dot(r, normalize(vec3(0.3, 0.8, -0.5))), 0.0, 1.0), 20.0);
        float far_ = length(ce);
        vec2 on = 2.0 * ce / (0.9 + (0.22 + 0.22 * gCalm) * far_);
        bool pillar = who > 6.5 && who < 7.5;
        if (pillar) on = vec2(3.0 * atan(p.z, p.x), 0.8 * p.y);
        vec4 wet = tide(on + (pillar ? 0.0 : 0.25) * nor.xz, 3.0 * gPixel, 0.42);
        // Each ring of the crown is a note.
        float note = sndChroma(floor(mod(4.0 * (log(far_ + 0.05) - gRise1) / 1.0612 * 3.0, 12.0)));
        note *= note * (0.25 * gDrive + 0.75 * gPulse);
        // The crown is lit; down the walls it grows dark and still.
        float calm = mix(1.0, 0.36 + 0.75 * exp(-0.13 * far_ * far_), gCalm);
        occ *= calm;
        if (who < 3.5) {
            vec3 base = who < 0.5 ? gold : who < 1.5 ? ink(gHue + 0.02 + 0.5 * esc) : who < 2.5 ? ink(gHue + 0.45) : ink(gHue + 0.10 + 0.5 * esc);
            // A thread of light down the length of the thin ones, rings turned on the thick.
            float band = 0.5 + 0.5 * cos(26.0 * orb.z) * exp(-0.6 * orb.z * orb.z);
            base *= who < 0.5 ? 0.75 + 0.35 * band : 1.0;
            col = base * (0.16 + lit) * occ + spec * 0.7 * mix(vec3(1.0), base, 0.4);
            col *= gBody;
            col += rim * ink(gHue + 0.5) * gEdge * occ;
            col += base * (1.6 * orb.w + 1.1 * note) * calm;
        } else if (who < 5.5) {
            vec3 base = who < 4.5 ? ink(gHue + 0.38 + 0.6 * esc) : ink(gHue + 0.04 + 0.6 * esc);
            float b = abs(fract(orb.z * 7.0) - 0.5) * 2.0;
            col = mix(base, wet.rgb * 2.5, 0.5) * (0.25 + lit) * occ * (0.45 + 0.55 * b) * gBody;
            col += gold * smoothstep(0.85, 1.0, b) * (0.3 + 1.2 * gHat) + base * rim * gEdge + spec * 0.4;
            col += base * (1.2 * orb.w + 0.9 * note);
        } else if (who < 6.5) {
            col = (wet.rgb * 1.6 + ink(gHue + 0.42 + 0.1 * orb.x) * 0.16) * (1.0 + 1.0 * note) * (0.55 + 0.6 * lit) * mix(1.0, 0.15 + 0.7 * calm, gCalm);
        } else if (who < 7.5) {
            col = (wet.rgb * 1.6 + 0.12 * gold) * (0.2 + 1.2 * lit) * occ + gold * spec * 0.8 + rim * ink(gHue + 0.42) * 0.7;
        } else {
            vec3 base = ink(gHue + 0.36 + 0.08 * lt.x + 0.25 * ndv);
            col = base * (0.10 + 0.85 * ndv * ndv) * (0.6 + 0.4 * gBody) + rim * gold * (0.6 + 0.4 * gEdge) + spec * 0.8 + gold * (0.10 + 0.5 * smoothstep(0.10, 0.0, abs(lt.y - 0.16)));
        }
        col = mix(col, back, 1.0 - exp(-0.0035 * t * t));
    } else {
        col = back;
    }
    if (wetFloor) {
        // The floor: dark glass with the tide inlaid.
        float fre = pow(1.0 - min(abs(rd.y), 1.0), 4.0);
        vec3 p = ro + rd * tf;
        vec4 w = tide(1.1 * p.xz, 1.5 * pix * tf / max(abs(rd.y), 0.08), 0.42);
        float ring = length(p.xz) - 1.3 * gWave;
        ring = exp(-5.0 * ring * ring) * gWaveUp;
        vec3 inlay = w.rgb * (0.9 + 2.0 * ring);
        col = mix(inlay + col * 0.30, col, fre * 0.8);
        col = mix(col, back, 1.0 - exp(-0.004 * tf * tf));
    }
    col += gold * glow * 1.4;
    col *= 1.15 + 0.30 * gCalm;
    col = col * (1.0 + 0.15 * col) / (1.0 + 0.45 * col);
    fragColor = vec4(grade(col), 1.0);
}
