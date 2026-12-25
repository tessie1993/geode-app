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

// Dive Orbit: over the woven orbits of a star, and down into the canyons of its rings.
//
// Fractal family: resonant orbits on nested tori, systems within systems.
//
// AN ORBIT that never quite closes winds a doughnut (the invariant tori of Kolmogorov, Arnold and Moser). When its two
// beats stand in a simple ratio it bites its own tail, and q bands of light go round it, p times through the hole: seen
// from above a spirograph, from the side a basket. The baskets stand one inside another, each in its own ratio.
// THE BODIES ride six to a ring, sixty degrees apart, where the third body of three can rest (Lagrange's points). Each
// is a small star with a basket and six bodies of its own, and each of those again.
// THE DISC is Saturn's: a ring with a gap wherever a moon would pull in step (Kirkwood), and in what is left gaps again,
// and in those again, the Cantor set turned on a lathe.
// THE DROP: the baskets that swelled all through the build fall flat, and the disc turns out to be a stack of sheets.
// They draw apart, the gap the bodies ride in becomes a canyon, and we fly down it after a moonlet. As Daphnis does in
// Saturn's Keeler gap, it carves waves in both walls, waves on those and waves on those, a step apart on every sheet.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the star swells and the bands grow broad
//   kick       a wave of light runs out over disc and bands
//   snare      the gaps in the disc spring open
//   notes      light the bands and the bodies, one note to each
//   mids       turn the wheel of bodies, and wind the bands on
//   hats       beads of light race along the bands
//   build      the flat orbits swell, a step with every bar, and we come in closer
//   drop       down into the gap: a canyon with a moonlet's waves on its walls
//   section    the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Tide, TEXTURE Engraving, FLOW Winding, TONE Light, BUILD Bodies, SPACE Nearness
//
// Speed runs the clocks. Morph swells the orbits, Warp buckles the disc, Turbulence shakes the bands, Spawn and
// Fractal grow the bodies, Front layer thickens the bands, Back layer lights the sky, Detail the length of the search.
//
// Written from scratch; no code was taken from any published shader.

#define DO_TAU 6.2831853
#define DO_STEPS 96
#define DO_INKS 16

vec3 gInk[DO_INKS];
vec3 gEye;
float gTime;
float gWalk;
float gTip;        // how far a body's own system leans
float gFat;        // how round the tori are: 0.2 a flat weave seen as a spirograph .. 1 a tube
float gBand;       // how much of the surface the bands cover
float gStar;
float gBody;
float gGap;
float gWheel;
float gRuffle;
float gOpen;       // 0 the thin disc .. 1 its sheets drawn apart into canyons
float gPart;       // how far apart the sheets stand
float gCut;        // how wide the canyon is
float gTwist;      // how far the waves shift from sheet to sheet
float gWave;       // how high the moonlets' waves stand on its walls
float gShake;
float gSurge;
float gLean;
float gInner;      // how thick the orbit inside the great one is

// what the field last met
float gKind;       // 0 disc, 1 band, 2 star or body
float gId;
float gAlong;
float gAcross;
float gLev;
float gMag;
vec3 gLocal;
float gWide;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}
float hash(float n) { return fract(sin(n * 12.9898) * 437.585); }

/** Where the disc is: how far (in radius) to the nearest edge of what the gaps have left, below 0 on it. y: which ring. */
vec2 kirkwood(float r) {
    float x = (r - 4.62) / 6.4, s = 6.4, d = max(-x, x - 1.0) * s, id = 0.0;
    for (int i = 0; i < 3; i++) {
        // Take the middle out, gGap of it, and look at the half we are in.
        float w = gGap * (i == 0 ? 0.55 : 1.0), at = i == 1 ? 0.60 : 0.42;
        d = max(d, (0.5 * w - abs(x - at)) * s);
        float side = x > at ? 1.0 : 0.0;
        float lo = side > 0.5 ? at + 0.5 * w : 0.0, len = side > 0.5 ? 1.0 - lo : at - 0.5 * w;
        x = (x - lo) / len;
        s *= len;
        id = id * 2.0 + side;
    }
    return vec2(d, id);
}

/**
 * Bands wound on a torus: q of them, going round the tube k times for every time round the star. The torus has the
 * great radius R and the small one m, flattened to h.
 */
float wound(vec3 p, float R, float m, float h, float k, float q, float walk, float cover) {
    float r = length(p.xz);
    vec2 c = vec2(r - R, p.y / h);
    float rho = max(length(c), 1e-4);
    float g = length(vec2(c.x, c.y / h)) / rho;
    float shell = (rho - m) / max(g, 1.0);
    if (abs(shell) > 0.5 * m) return abs(shell) - 0.1 * m;
    float a = atan(p.z, p.x), f = atan(c.y, c.x);
    f += gShake * (sin(11.0 * a + 5.0 * gTime) + 0.6 * sin(23.0 * a - 7.0 * gTime)) + gSurge * sin(3.0 * a + 0.7 * gTime);
    float u = (f - k * a / q - walk) * q / DO_TAU;
    float x = u - floor(u + 0.5);
    // How far apart the bands lie here, square across them.
    float gap = DO_TAU / q / length(vec2(g / rho, k / q / max(r, 0.05)));
    float across = (abs(x) - 0.5 * cover) * gap;
    gAlong = 2.0 * a; gAcross = x / (0.5 * cover); gId = fract(0.381966 * mod(floor(u + 0.5), q) + 0.13 * q); gWide = 0.5 * cover * gap;
    float thick = 0.016 * m + 0.004;
    return length(max(vec2(across + thick, abs(shell) - 0.2 * thick), 0.0)) - thick;
}

/** The canyon at angle a and radius r, in sheet n: how far to the nearest edge (below 0: in the rock). */
float canyon(float a, float r, float n, float moon) {
    float side = r < 5.75 ? -1.0 : 1.0;
    // The inner side overtakes the moonlet and the outer lags, so each wall bears its waves on its own side of it.
    float gone = fract(-side * moon * 6.0 / DO_TAU + 1.0);
    float env = smoothstep(0.0, 0.07, gone) * (0.35 + 0.65 * exp(-2.0 * gone)) * (1.0 - 0.65 * smoothstep(0.88, 1.0, gone));
    // A wave, waves on it, and waves on those.
    float f = 15.0 * a + gTwist * n * side;
    float s1 = sin(f), s2 = sin(3.0 * f + 0.9 * n), s3 = sin(9.0 * f);
    float wave = env * gWave * (0.62 - 1.3 * sqrt(s1 * s1 + 0.012) + 0.30 * (0.6 - 1.2 * sqrt(s2 * s2 + 0.03)) + 0.09 * s3);
    float x = abs(r - 5.75);
    float e = gCut * (1.0 + 0.30 * n) + 0.05 + 0.02 * n * n + wave - x;
    x += 0.5 * wave;
    // The walls step down to a narrow floor. Behind the first wall more canyons, and narrower ones between them.
    e = max(e, max(0.34 + 0.05 * abs(n) - abs(x - 2.45), max(0.12 - abs(x - 1.60), 0.13 - abs(x - 3.5))));
    return max(e, max(1.95 - r, r - 11.0));
}

float field(vec3 w) {
    vec3 p = w;
    float best;
    // The disc, buckled like a cymbal when it is struck; the bodies have swept clear the ground they stand on.
    float r = length(p.xz);
    float a = atan(p.z, p.x);
    vec2 kw = kirkwood(r);
    float bend = gRuffle * sin(3.0 * a - 1.6 * r + gTime) * smoothstep(4.0, 7.0, r);
    // The bodies sweep the ground clear about them.
    float swept = atan(p.z, p.x) + gWheel;
    swept -= DO_TAU / 6.0 * floor(swept / (DO_TAU / 6.0) + 0.5);
    kw.x = max(kw.x, 0.95 * gBody * 0.9 - length(vec2(r * cos(swept) - 5.75, r * sin(swept))));
    float yy = p.y - bend, half_ = 0.012, sheet = 0.0, slack = 0.85;
    if (gOpen > 0.004) {
        // The disc was a stack of seven sheets all the time. Drawn apart, they are the strata of the walls.
        float gap = max(gPart, 0.01), at = yy / gap;
        sheet = clamp(floor(at + 0.5), -3.0, 3.0);
        half_ = mix(0.012, 0.25 * gap, gOpen);
        float other = clamp(sheet + (at > sheet ? 1.0 : -1.0), -3.0, 3.0);
        float e1 = mix(kw.x, canyon(a, r, sheet, swept), gOpen), e3 = mix(kw.x, canyon(a, r, other, swept), gOpen);
        float clear_ = 1.15 * gBody - length(vec2(r * cos(swept) - 5.75, r * sin(swept)));
        e1 = max(e1, clear_ * gOpen - 9.0 * (1.0 - gOpen)); e3 = max(e3, clear_ * gOpen - 9.0 * (1.0 - gOpen));
        float y1 = abs(yy - sheet * gap) - half_, y3 = abs(yy - other * gap) - half_;
        float d3 = length(max(vec2(e3, y3), 0.0));
        slack = mix(0.85, 0.52, gOpen);
        kw = vec2(e1, sheet + 3.0);
        yy -= sheet * gap;
        best = min(d3, length(max(vec2(e1, y1), 0.0))) * slack;
    } else {
        best = (length(max(vec2(kw.x, abs(yy) - half_), 0.0)) + 0.004 * kw.x * step(kw.x, 0.0)) * slack;
    }
    gWide = kw.x; gKind = 0.0; gId = hash(kw.y + 3.0); gAlong = a; gAcross = r; gLev = 0.0; gMag = gWide; gLocal = vec3(yy / half_, half_, sheet);

    // The two great orbits round the star: a basket in a basket, and a small one close in.
    vec3 g0 = p;
    for (int i = gOpen > 0.6 ? 2 : 0; i < 3; i++) {
        // Each leans its own way, like the rings of a gyroscope.
        float to_ = 0.4 * gTime + 2.0 * float(i), by = gLean * (i == 0 ? 1.0 : (i == 1 ? 1.25 : -1.6));
        g0.y = p.y + by * (p.x * cos(to_) + p.z * sin(to_));
        float R = i == 2 ? 1.25 : 3.0;
        float m = (i == 0 ? 1.45 : (i == 1 ? gInner : 0.42)) * (i == 2 ? 1.0 : max(1.0 - 1.6 * gOpen, 0.03));
        float h = i == 2 ? mix(0.5, 1.0, gFat) : gFat;
        float ok0 = gAlong, ok1 = gAcross, ok2 = gId;
        float d = wound(g0, R, m, h, i == 0 ? 5.0 : (i == 1 ? -7.0 : 3.0), i == 0 ? 13.0 : (i == 1 ? 8.0 : 5.0),
                        (i == 1 ? -1.0 : 1.0) * gWalk, gBand * (i == 0 ? 0.9 : 1.1));
        if (d < best) { best = d; gKind = 1.0; gLev = 0.2 * float(i); gMag = gWide; }
        else { gAlong = ok0; gAcross = ok1; gId = ok2; }
    }
    float core = length(p) - gStar;
    if (core < best) { best = core; gKind = 2.0; gId = 0.37; gLev = 0.0; gMag = 1.0; gLocal = p; }

    float s = 1.0, key = 0.37;
    for (int lev = 1; lev < 3; lev++) {
        // Six places round the ring, sixty degrees apart: go to the nearest.
        float ring = lev == 1 ? 5.75 : 1.30;
        float an = atan(p.z, p.x) + (lev == 1 ? gWheel : -2.0 * gWheel + 6.3 * key);
        float wd = DO_TAU / 6.0;
        float c = floor(an / wd + 0.5);
        an -= c * wd;
        float rr = length(p.xz);
        key = hash(mod(c, 6.0) + 9.0 * key + 1.7);
        // Every other one is a lesser one.
        float small = (lev == 1 ? 0.95 : 0.26) * gBody * (mod(c, 2.0) < 0.5 ? 1.0 : 0.62);
        p = vec3(rr * cos(an) - ring, p.y, rr * sin(an)) / small;
        s *= small;
        float out_ = (length(p) - 1.75) * s;
        if (out_ > 0.20 * s) { best = min(best, out_); break; }
        p.yz = turn(gTip * (0.6 + key)) * p.yz;
        p.xy = turn(gTip * (key - 0.3) + 0.35 * gTime) * p.xy;
        float body = (length(p) - 0.42) * s;
        if (body < best) { best = body; gKind = 2.0; gId = key; gLev = float(lev); gMag = s; gLocal = p; }
        float ok0 = gAlong, ok1 = gAcross, ok2 = gId;
        float d = wound(p, 0.86, 0.30, 0.75, lev == 1 ? 4.0 : 3.0, lev == 1 ? 7.0 : 5.0, gWalk * 1.5, 0.45) * s;
        if (d < best) { best = d; gKind = 1.0; gLev = float(lev); gMag = gWide * s; }
        else { gAlong = ok0; gAcross = ok1; gId = ok2; }
    }
    return max(best * 0.9, 0.22 - length(w - gEye));
}

float line(float d, float wide, float foot) { return smoothstep(wide + foot, max(wide - foot, 0.0), d) * min(1.0, 1.5 * wide / foot); }

/** The sky: the same woven orbits seen from very far, wound into a spiral with smoke in it. */
vec3 beyond(vec3 d, float px) {
    vec3 w = d * 1.6;
    for (int i = 0; i < 3; i++) w += 0.5 * sin(w.yzx * (1.4 + 0.5 * float(i)) + vec3(0.0, 1.9, 4.0) + (i == 1 ? -0.13 : 0.17) * gTime);
    float el = d.y + 0.10 * sin(2.0 * atan(d.x, d.z) + 0.2 * gTime);
    float az = atan(d.x, d.z);
    // The smoke always runs on round the sky, so it never closes into an oval.
    float v = 3.0 * az / DO_TAU + 1.5 * d.y + 0.14 * sin(1.7 * w.x) + 0.10 * sin(2.3 * w.y);
    vec3 c = ink(0.55 + 0.06 * sin(DO_TAU * v)) * (0.050 + 0.08 * sqr(0.5 + 0.5 * sin(DO_TAU * v)));
    // Great woven bands from horizon to horizon.
    float l = 0.0, h = 0.0;
    for (int j = 0; j < 5; j++) {
        float th = 2.0 / 5.0 * 3.0 * (az + DO_TAU * float(j)) + 0.15 * gTime;
        float y = 0.62 * sin(th) + 0.12 * sin(3.0 * th + gTime * 0.2);
        float dd = abs(el - y) / sqrt(1.0 + 0.9 * cos(th) * cos(th));
        float b = smoothstep(0.075, 0.065, dd);
        float n = abs(fract(dd * 40.0) - 0.5) * 2.0;
        l = max(l, b * (0.25 + 0.75 * smoothstep(0.5, 0.9, n)));
        h += b * (0.20 + 0.12 * sin(th));
    }
    c = mix(c, ink(0.60 + h) * l * 0.42, 0.85 * smoothstep(0.0, 0.3, l)) + ink(0.05) * 0.10 * smoothstep(0.86, 1.0, 0.5 + 0.5 * sin(DO_TAU * 2.0 * v));
    return c * (1.0 + 0.8 * uBackLayer);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    gTime = 0.5 * bt + 0.6 * mt;

    float tone = 0.8 * (k3 - 0.5) + 0.90 + 0.21 * sect + 0.05 * held * climb - 0.08 * open_ + 0.010 * mt;
    for (int i = 0; i < DO_INKS; i++) {
        float x = float(i) / float(DO_INKS);
        float t = tone + 0.14 * sin(DO_TAU * x) + 0.42 * smoothstep(0.32, 0.46, x) * smoothstep(0.84, 0.70, x);
        vec3 c = 0.5 + 0.5 * cos(DO_TAU * (vec3(0.0, 0.30, 0.60) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), t);
    }

    float tide = 2.0 * k0 * (bass - 0.42);
    gWalk = 0.16 * mt + 0.06 * bt;
    gWheel = 0.16 * mt + 0.12 * bt;
    float step_ = min(climb, 5.0);
    gTip = 0.5;
    gFat = mix(0.20 + 0.10 * sin(0.5 * gTime), 0.20 + 0.15 * step_, held) + 0.25 * neonForm();
    gFat = clamp(gFat, 0.12, 1.0);
    gOpen = smoothstep(0.02, 1.0, open_);
    gBand = clamp(0.38 + 0.24 * k0 + 0.20 * tide + 0.25 * uFrontLayer - 0.08 * open_, 0.15, 0.9);
    gStar = (0.42 + 0.26 * k0) * (1.0 + 0.25 * tide);
    gBody = clamp(mix(0.35, 1.25, k4) + 0.25 * uSpawn + 0.25 * uFractal, 0.2, 1.6);
    gGap = clamp(0.16 + 0.20 * k0 * snare, 0.02, 0.5);
    gInner = 0.34 + 0.56 * k4;
    gPart = 0.36 * gOpen * (1.0 + 0.30 * tide);
    gCut = 1.02 - 0.52 * k5 + 0.10 * tide;
    gTwist = 0.15 + 1.6 * k2 + 0.6 * neonFlow();
    gWave = 0.10 + 0.34 * k4;
    gBody *= 1.0 - 0.30 * gOpen;
    gShake = 0.10 * neonChaos();
    gRuffle = 0.02 + 0.34 * k2 * k2 + 0.25 * neonFlow();
    gSurge = 0.9 * k2 * k2;
    gLean = (0.02 + 0.42 * k2) * (1.0 - open_);

    // The way: a long spiral in towards the star, low over the disc; then down through it and round inside.
    float dip = sin(0.80 * bt - 2.73);             // now high above the flower, now down among the bodies
    float round_ = 1.5708 + gWheel - 0.62 + 0.26 * (0.5 - 0.5 * dip) * (1.0 - held) + 0.24 * sin(0.7 * bt) + 0.35 * held * sin(0.9 * climb) + 0.4 * clamp(uCamPos.x, -1.0, 1.0);
    float away = 6.2 - 1.0 * dip;
    away = mix(away, 6.8 - 0.42 * step_, held);
    float high = 3.35 + 2.2 * dip;
    high = mix(high, 1.9 + 0.75 * step_ * (1.0 - 0.09 * step_), held);
    float near_ = exp2(-1.0 * (k5 - 0.5)) * (1.0 - 0.15 * uCamDolly);
    away *= near_; high *= near_;
    // In the drop: down into the canyon, along it, a moonlet ahead of us.
    float back = 0.46 + 0.14 * sin(0.4 * gTime);
    round_ = mix(round_, 1.5708 + gWheel - back + 0.2 * clamp(uCamPos.x, -1.0, 1.0), open_);
    away = mix(away, 5.75 + 0.16 * sin(0.55 * gTime), open_);
    high = mix(high, 1.15 + 0.70 * sin(0.42 * gTime + 0.6), open_);
    vec3 ro = vec3(away * sin(round_), high, away * cos(round_));
    gEye = ro;
    // It looks ahead of the star, not at it, as a pilot does; in the canyon, where the canyon goes.
    float lead = mix(1.5 * (0.5 - 0.5 * dip), 0.25 * sin(0.8 * climb), held);
    vec3 along_ = vec3(cos(round_), 0.0, -sin(round_));
    vec3 to = 1.6 * lead * along_ + vec3(0.0, -0.15 * high, 0.0);
    vec3 fw = normalize(to - ro);
    vec3 on_ = vec3(5.62 * sin(round_ + 0.36), 0.30 * high - 0.45, 5.62 * cos(round_ + 0.36));
    fw = normalize(mix(fw, normalize(on_ - ro), smoothstep(0.1, 0.95, open_)));
    float lean = 0.60 * sin(0.31 * bt + 0.6) * (1.0 - 0.6 * held) + 0.5 * open_ * sin(0.5 * gTime);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    vec2 roll = vec2(cos(lean), sin(lean));
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.74, 0.56, open_) * mix(0.80, 1.0, narrow);
    vec3 rd = normalize(mat3(rt * roll.x + up * roll.y, up * roll.x - rt * roll.y, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.5 / (uResolution.y * max(focal, 0.2));

    float ringAt = 8.0 * (1.0 - kick);
    float ringOn = 2.0 * k0 * smoothstep(0.02, 0.3, kick);

    float t = 0.03;
    bool hit = false;
    int tap = 0, used = 0;
    vec3 n = vec3(0.0), local = vec3(0.0);
    float kind = 0.0, id = 0.0, along = 0.0, across = 0.0, lev = 0.0, mag = 1.0;
    vec3 glow = vec3(0.0);
    int most = int(clamp(uSteps * 0.92, 40.0, float(DO_STEPS)));
    const float FAR = 18.0;
    for (int i = min(int(uLife), 0); i < DO_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = field(ro + rd * t + o * max(0.6 * px * t, 0.001));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        if (gKind > 0.5) glow += ink(gKind > 1.5 ? 0.06 : 0.10 + 0.3 * gId) * exp(-14.0 * d) * min(d + 0.002, 0.05) * exp(-0.10 * t);
        if (d < 0.6 * px * t + 0.0005) {
            hit = true;
            kind = gKind; id = gId; along = gAlong; across = gAcross; lev = gLev; mag = gMag; local = gLocal;
            continue;
        }
        if (i >= most || t > FAR) break;
        t += d;
    }

    vec3 col = beyond(rd, px);
    vec3 air = ink(0.55) * 0.05;
    if (hit) {
        n = normalize(n + 1e-6);
        vec3 p = ro + rd * t;
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float from = length(p);
        float ring = ringOn * exp(-1.4 * (from - ringAt) * (from - ringAt));
        float ao = clamp(1.3 - float(used) / 75.0, 0.25, 1.0);
        float note = sndChroma(floor(id * 12.0));
        note = note * note * live;
        // The star is the lamp.
        vec3 key = -p / max(from, 1e-3);
        float lit = max(dot(n, key), 0.0) * 0.7 + 0.3 * max(dot(n, normalize(vec3(0.3, 0.8, 0.2))), 0.0);
        float lamp = 1.0 / (1.0 + 0.05 * from * from);
        vec3 look = reflect(rd, n);
        float want = min(2.0 * k1, 1.0);
        if (kind < 0.5 && gOpen > 0.004 && abs(n.y) < 0.6) {
            // The cut face of a sheet is a band of light like any other.
            kind = 1.0; lev = 0.0; along = 8.0 * along; across = local.x; mag = local.y;
            id = fract(0.381966 * (local.z + 4.0));
        }
        vec3 c;
        if (kind < 0.5) {
            // The disc: groove by groove, a groove for every pair of numbers, brighter where the moons keep step.
            float foot = px * t / max(ndv, 0.06);
            float r = across;
            float g1 = abs(fract(5.0 * r) - 0.5) * 2.0, g2 = abs(fract(21.0 * r + 0.4 * sin(5.0 * r)) - 0.5) * 2.0;
            g1 = mix(g1, 0.5, smoothstep(0.03, 0.10, foot));
            g2 = mix(g2, 0.4, smoothstep(0.008, 0.025, foot));
            // The wakes the bodies leave in it.
            float wake = sin(6.0 * (along + gWheel) - 14.0 * log(r) + 0.6 * gTime);
            float w2 = smoothstep(0.55, 0.95, wake) * smoothstep(0.20, 0.05, foot * 6.0 / r);
            // Two families of waves cross on it: lozenges, and lozenges in those.
            float net = 0.0, chip = 0.0, sz = 1.0;
            for (int j = 0; j < 3; j++) {
                vec2 q = vec2(6.0 * (along + gWheel), 11.0 * log(r)) * sz * 1.5 / DO_TAU;
                vec2 e = abs(fract(vec2(q.x + q.y, q.x - q.y) + 0.5) - 0.5);
                float ff = foot * 4.0 * sz / r * 1.5;
                float w = smoothstep(0.35, 0.10, ff) * (j == 0 ? 1.0 : smoothstep(0.25 * float(j) - 0.1, 0.25 * float(j) + 0.35, k1));
                net = max(net, line(min(e.x, e.y), 0.045, ff) * w * (1.0 - 0.25 * float(j)));
                chip += (min(e.x, e.y) - 0.12) * w;
                sz *= 3.0;
            }
            float hue = 0.52 + (0.16 + 0.28 * gOpen) * id + 0.05 * g1;
            c = ink(hue) * (0.03 + 0.26 * (1.0 - 0.45 * gOpen) * lamp * (0.4 + 0.6 * g1)) * mix(1.0, 0.35 + 0.9 * g2, want);
            c += ink(0.10 + 0.25 * id) * w2 * (0.35 + 0.8 * ring) * want;
            c *= 1.0 + 1.6 * chip * want;
            c += ink(0.12 + 0.25 * id) * net * want * (0.30 + 0.45 * k1 + 0.25 * gOpen + ring);
            c += ink(0.06 + 0.2 * id) * (0.9 * ring + 0.8 * note) * (0.4 + 0.6 * g2);
            float edge = mag;
            c += mix(ink(0.05), vec3(1.0, 0.9, 0.75), 0.3) * smoothstep(-0.05 - foot, 0.0, edge) * (0.6 + 0.6 * ring);
        } else if (kind < 1.5) {
            // A band of light: a bright hem on either side, a braid engraved between, beads that run along.
            float x = clamp(across, -1.0, 1.0);
            float foot = px * t / max(mag, 1e-3) / max(ndv, 0.25);
            float hem = smoothstep(0.72 - foot, 0.92, abs(x));
            float seen = smoothstep(0.8, 0.2, foot);
            float br = max(line(abs(x - 0.55 * sin(9.0 * along)), 0.06 + 0.08 * k1, foot), line(abs(x + 0.55 * sin(9.0 * along)), 0.06 + 0.08 * k1, foot)) * seen;
            // Each strand of the braid is a braid itself, and fine lanes run under them all.
            float s9 = 0.55 * sin(9.0 * along), s54 = 0.13 * sin(54.0 * along);
            float fine = max(max(line(abs(x - s9 - s54), 0.028, foot), line(abs(x - s9 + s54), 0.028, foot)),
                             max(line(abs(x + s9 - s54), 0.028, foot), line(abs(x + s9 + s54), 0.028, foot))) * smoothstep(0.12, 0.03, foot);
            float lanes = smoothstep(0.55, 0.95, abs(fract(9.0 * x) - 0.5) * 2.0) * smoothstep(0.10, 0.03, foot);
            float bead = pow(0.5 + 0.5 * sin(3.0 * along - 7.0 * gTime + 20.0 * id), 30.0);
            float hue = 0.02 + 0.42 * id + 0.30 * step(0.1, lev) * step(lev, 0.3) + 0.46 * step(0.9, lev);
            c = ink(hue) * (0.07 + 0.30 * lit + 0.9 * note + 0.8 * ring) * (0.45 + 0.55 * x * x);
            c *= 1.0 - 0.85 * lanes * k1;
            c += ink(hue + 0.45) * br * want * (0.35 + 0.5 * k1 + note) * (1.0 - 0.6 * smoothstep(0.12, 0.03, foot));
            c += ink(hue + 0.52) * fine * want * (0.25 + 0.9 * k1 + note);
            c += mix(ink(hue + 0.05), vec3(1.0, 0.94, 0.85), 0.45) * (hem * (0.34 + 0.34 * lit) + bead * (0.3 + 2.0 * hat) * (1.0 - x * x));
            c += ink(hue + 0.25 + 0.2 * look.y) * pow(1.0 - ndv, 3.0) * 0.4;
        } else {
            // A star: bands that shear past each other, cells between them; a body the same, cooler.
            vec3 m = normalize(local);
            float lat = m.y;
            float az = atan(m.z, m.x);
            float cell = 0.0;
            vec3 w = m * 4.0;
            for (int i = 0; i < 3; i++) { w += 0.6 * sin(w.zxy * 1.5 + vec3(0.6, 0.0, 1.2) * gTime + float(i)); }
            cell = 0.5 + 0.5 * sin(2.0 * w.x + 1.7 * w.y);
            float cut = smoothstep(0.35, 0.0, abs(cell - 0.5));
            float hue = lev < 0.5 ? 0.04 : 0.02 + 0.30 * id;
            float hot = lev < 0.5 ? 1.0 : 0.45;
            c = ink(hue + 0.10 * cell) * (0.45 * hot + 0.35 * lit + 0.7 * note) * (0.35 + 0.65 * cell);
            c += mix(ink(hue + 0.08), vec3(1.0, 0.92, 0.78), 0.4) * cut * (0.45 * hot + 0.25) * (0.7 + 0.5 * bass) * mix(0.3, 1.0, want);
            c += ink(hue + 0.4) * pow(1.0 - ndv, 2.5) * 0.8;
        }
        c *= ao;
        float fog = exp(-0.0055 * t * t);
        col = mix(mix(air, col, 0.6), c, fog);
    }
    // The star's own light, through everything: a sun with a wide crown, never a ball in a ring.
    float b = dot(ro, rd);
    float side2 = max(dot(ro, ro) - b * b, 0.0);
    float in_ = b < 0.0 ? 1.0 : 0.0;
    float clear_ = smoothstep(-b * 0.55, -b * 0.95, hit ? t : 1e3);
    col += ink(0.05) * in_ * (0.17 / (side2 + 0.24) + 0.02) * (0.5 + 0.8 * bass) * clear_;
    col += glow * 1.3;
    col *= 1.0 - 0.15 * smoothstep(0.8, 2.0, length(uv));
    col = max(col, 0.0);
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.6 * neonGlow()), 1.0);
}
