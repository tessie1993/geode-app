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

// Flame Star: one great star of interlaced straps, carved deep, with a star in its heart, and one in that, for ever.
//
// Fractal family: star polygons {n/k} and girih strapwork, stars nested in stars.
//
// THE STAR. The star polygon {n/k} is n straight straps, and in the middle of them is left a round place whose size is
// cos(PI k / n) of the whole. Another star fits it exactly. Here they follow one another inward as {5/2}, {8/3},
// {10/3}, {12/5} and round again; all of it grows, so every two bars the great star is a new one that came up out of
// the heart. The straps pass over and under each other by turns, and the panes between them are cut like gems. All is
// carved in relief upon a hill that the bass raises, that a build draws up into a spire, and that turns to a well.
// THE CAGE. Tie a hoop to a hoop by straight strings, each to a point some way round, and they stand as a waisted
// basket, a hyperboloid, that holds the star at its waist.
// THE GROUND is dark liquid, and mirrors it. On the horizon stand domes on domes, the blancmange curve.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         raises the star out of its plane and fattens the straps; the domes stand up
//   kick         a ring of light runs out from the heart over star, cage and water
//   snare        parts the light in every strap in two
//   mids         turn the rings against each other, stir the water
//   notes        light the panes, each ring of them its own
//   hats         glint along the edges of the cut
//   bars         the next star comes up
//   build        a stage to every bar: the star lies back, rises into a spire, winds itself up, draws in
//   drop         the spire falls through and is a well: stars within stars all round us, down to the light
//   section      the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Strike         how far the bass raises the star, how hard ring and snare strike
//   TEXTURE  Inlay          plain polished gems .. stars cut in stars
//   FLOW     Turning        a straight star over still water .. rings running, points curled into a whirl
//   TONE     Glaze          the colours
//   BUILD    Spire          sunk like a well .. a tall spire
//   SPACE    Hall           close enough to touch .. far off over the water
//
// Speed runs the clocks. Morph moves the stars on, Warp stirs water and air, Turbulence winds the star up, Detail how
// closely the relief is followed.
//
// Written from scratch; no code was taken from any published shader.

#define FS_TAU 6.2831853
#define FS_PI 3.14159265
#define FS_RATE(k) (FS_TAU * float(k) / 7100.0)
#define FS_RINGS 7
#define FS_CAGES 1
#define FS_HITS 2
#define FS_STEPS 64
#define FS_INKS 24

vec3 gInk[FS_INKS];
// the stars, from the heart outward: how big, how many points, how many points on a strap goes, a turn of one point
float gRad[FS_RINGS];
float gPts[FS_RINGS];
float gSkip[FS_RINGS];
float gSpin[FS_RINGS];
vec2 gStep[FS_RINGS];
float gName[FS_RINGS];
// the cage: rim, waist, how they widen, half their depth, strings
float gR[FS_CAGES];
float gWaist[FS_CAGES];
float gM[FS_CAGES];
float gH[FS_CAGES];
float gN[FS_CAGES];
mat3 gAxis;              // the star's own frame, y towards us
vec3 gMid;
float gRim;              // where the star ends
float gLift;             // how high its heart stands
float gBroad;
float gTwist;
float gSwell;            // the bass fattens the straps
float gWind;
float gSplit;
float gFine;
float gRing;
float gRingOn;
float gHat;
float gTide;
float gStir;
float gLive;
float gPx;
float gSky;

// what the relief last found
float gNear;             // to the nearest strap's middle, in strap widths
float gCell;             // how many straps lie between here and the heart
float gOf;               // which star
float gWide;             // half a strap
float gStrap;            // 1 on a strap
float gAt;               // which pane round the star
float gAlong;            // how far along the strap, in crossings
float gDeep;             // how thick it is here

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a
        + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * max(1.0 - abs(x - 4.0 - k), 0.0)
        + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * max(1.0 - abs(x - 8.0 - k), 0.0)
        + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * max(1.0 - abs(x - 12.0 - k), 0.0)
        + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * max(1.0 - abs(x - 16.0 - k), 0.0)
        + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * max(1.0 - abs(x - 20.0 - k), 0.0);
}

/** How high the carving stands over the plan. */
float relief(vec2 p) {
    float r = length(p);
    float hill = gLift / (1.0 + r * r / (gBroad * gBroad));
    if (r > gRim * 1.02) return -9.0;
    int g = 0;
    for (int i = 0; i < FS_RINGS - 1; i++) if (r > gRad[i]) g = i + 1;
    float n = gPts[g], k = gSkip[g], R = gRad[g];
    float ap = g > 0 ? gRad[g - 1] : R * cos(FS_PI * k / n);
    float size = R / (1.0 + 0.30 * R);
    float hw = 0.050 * size * gSwell;
    float hs = 0.085 * size;
    float step_ = FS_TAU / n;
    float a = atan(p.y, p.x) + gSpin[g] + gTwist / (0.35 + r);
    float turn_ = a / step_;
    a -= floor(turn_ + 0.5) * step_;
    float b = a + (k > 4.0 ? 3.0 : 2.0) * step_;
    vec2 q = r * vec2(cos(b), sin(b));
    vec2 cs = gStep[g];
    float top = -9.0, near_ = 1e3, cell = 0.0, mine = 1e3;
    int few = k > 4.0 ? 3 : 2;
    for (int l = -few; l <= few; l++) {
        float j = (a - float(l) * step_) * n / FS_PI;       // crossings are at the whole numbers
        if (abs(j) < k + 0.7) {
            float d = abs(q.x - ap);
            cell += step(ap, q.x);
            near_ = min(near_, d);
            if (d < hw) {
                float over = -cos(FS_PI * j) * clamp(1.6 * j, -1.0, 1.0);
                float z = hs * (min(1.0, 2.2 * (1.0 - d / hw)) + 0.55 * over);
                if (z > top) { top = z; mine = d; gAlong = j; }
            }
        }
        q = vec2(q.x * cs.x + q.y * cs.y, q.y * cs.x - q.x * cs.y);
    }
    // A hoop holds the points.
    float d = min(min(R - r, g > 0 ? r - ap : 1e3), abs(gRim - r));
    float hoop = 0.7 * hw;
    if (d < hoop) {
        float z = hs * 0.75 * min(1.0, 2.2 * (1.0 - d / hoop));
        if (z > top) { top = z; mine = d; gAlong = turn_ * 4.0; }
    }
    near_ = min(near_, d + 0.3 * hw);
    // Panes stand by turns on the axis of a strap and between two.
    gAt = mod(floor(turn_ + (mod(cell, 2.0) < 0.5 ? 0.0 : 0.5)) + 4.0 * n, n);
    gNear = near_ / hw;
    gCell = cell;
    gOf = float(g);
    gWide = hw;
    gStrap = step(-8.0, top);
    if (gStrap > 0.5) gNear = mine / hw;
    // The gems: by turns cut upward and sunk. As a star grows out past the rim its gems shrink and leave the straps bare.
    float bare = smoothstep(1.3, 2.9, R / gRim) * step(gRim, 4.0) * smoothstep(0.30, 0.75, r / gRim);
    gDeep = bare > 0.02 ? 1.5 * hs : 9.0;
    if (gStrap > 0.5) return hill + top;
    float in_ = near_ - hw * (1.0 + 3.6 * bare);
    if (in_ < 0.0 && bare > 0.02) return -9.0;
    float up = mod(cell, 2.0) < 0.5 ? 0.75 : -0.55;
    return hill - 0.55 * hs + up * min(near_ - hw, 2.6 * hs);
}

/** The one liquid: marbled bands, warp fed by warp, mostly dark. */
vec3 tide(vec2 q, float dim) {
    float r = length(q);
    float on_ = (r - gRing) * 2.2;
    q *= 1.0 + 0.16 * gRingOn * on_ * exp(-on_ * on_) / max(r, 0.2);
    vec2 w = q * 0.75;
    for (int i = 0; i < 3; i++) w += gStir * sin(w.yx * 1.5 + vec2(0.0, 2.1) * float(i) + vec2(1.0, -1.0) * gTide * (0.5 + 0.3 * float(i)));
    float v = 0.30 * (w.x + 0.8 * w.y) + 0.12 * r - 0.3 * gTide;
    float s = 2.0 * v;
    float e = abs(fract(s) - 0.5) * 2.0;
    vec3 c = ink(0.27 + 0.05 * sin(floor(s) * 2.4) + 0.02 * w.x) * (0.012 + 0.15 * (1.0 - e) * (0.55 + 0.45 * sin(8.0 * v + w.y)));
    c += ink(0.36 + 0.07 * sin(floor(s) * 1.7) + 0.02 * w.y) * 0.34 * smoothstep(0.88, 0.995, e);
    c += ink(0.10) * 0.5 * gRingOn * exp(-on_ * on_ * 4.0) * (0.3 + e);
    return c * dim;
}

/** The air, and domes on domes along the horizon. */
vec3 vault(vec3 d) {
    float up = max(d.y, 0.0);
    float az = atan(d.x, d.z);
    vec2 q = vec2(sin(az), cos(az)) * 1.8 + vec2(2.4, 3.0) * up;
    for (int i = 0; i < 3; i++) q += (0.25 + gStir) * sin(q.yx * 1.5 + vec2(0.0, 2.1) * float(i) + vec2(1.0, -1.0) * gTide * (0.5 + 0.3 * float(i)));
    float s = 0.9 * (q.x + 0.8 * q.y) - 0.6 * gTide;
    float e = abs(fract(s) - 0.5) * 2.0;
    vec3 c = ink(0.20 + 0.05 * sin(2.4 * floor(s))) * (0.03 + 0.20 * (1.0 - e)) + ink(0.28 + 0.06 * sin(1.7 * floor(s))) * 0.42 * smoothstep(0.86, 0.99, e);
    c = c * (0.45 + 0.55 * exp(-2.0 * up)) + ink(0.06) * 0.30 * exp(-8.0 * up);
    for (int l = 1; l >= 0; l--) {
        if (up > 0.34) break;
        float x = az / FS_TAU * (l == 0 ? 9.0 : 14.0) + (l == 0 ? 0.0 : 0.37) + 0.02 * gTide * float(l);
        float h = 0.0, k = 1.0;
        for (int i = 0; i < 5; i++) { h += k * (0.5 - abs(fract(x) - 0.5)); x *= 2.0; k *= 0.5; }
        h = (l == 0 ? 0.03 : 0.08) + h * (l == 0 ? 0.15 : 0.23) * (0.65 + 0.55 * gSky);
        float g = h - up;
        float w = 2.0 * gPx;
        vec3 wall = ink(0.16 + 0.06 * float(l)) * (0.03 + 0.05 * float(l) + 0.10 * exp(-9.0 * up)) + ink(0.12) * 0.26 * smoothstep(0.55, 1.0, cos(g * 150.0 - 1.5 * gTide)) * exp(-10.0 * g) * smoothstep(0.02, 0.004, w);
        c = mix(c, wall, smoothstep(-w, w, g));
        c += ink(0.02 + 0.08 * float(l)) * 0.55 * smoothstep(2.0 * w + 0.003, 0.0, abs(g));
    }
    return c;
}

/** A cage where the ray meets it: strings leaning left, strings leaning right, clear between. */
vec4 web(vec3 p, int k, float wide) {
    float r = length(p.xz);
    float a = gWaist[k];
    float th = atan(p.x, p.z) + (k == 0 ? 0.15 : -0.12) * gTide;
    float ph = atan(gM[k] * p.y, a);
    float n = gN[k];
    vec2 s = n / FS_TAU * vec2(th + ph, th - ph) + vec2(1.0, -1.0) * gWind;
    float g = n / FS_TAU * sqrt(1.0 / (r * r) + sqr(gM[k] * a / (r * r)));
    vec2 id = floor(s + 0.5);
    float half_ = 0.042;
    vec2 x = abs(s - id) / g / half_;
    bool odd = mod(id.x + id.y, 2.0) < 0.5;
    float over = odd ? x.x : x.y, under = odd ? x.y : x.x;
    float on = over < 1.5 ? over : under;
    float shade = over < 1.5 ? 1.0 : smoothstep(1.4, 2.8, over);
    float w = wide / half_;
    float rim = (gH[k] - abs(p.y)) / half_;
    if (rim < 2.4) { on = abs(rim / 1.2 - 1.0); shade = 1.0; }
    float body = smoothstep(1.0 + w, 1.0 - 0.3 * w, on);
    float hue = 0.46 + 0.05 * p.y / gH[k];
    vec3 c = ink(hue) * (0.08 + 0.45 * (1.0 - min(on * on, 1.0))) * shade;
    float wv = (r + abs(p.y) - gRing) * 2.0;
    c += mix(ink(hue + 0.06), vec3(1.0), 0.15) * smoothstep(0.5 + w, 0.0, abs(on - gSplit)) * shade * (0.45 + 1.4 * gRingOn * exp(-wv * wv) + 0.8 * gHat * fract(id.x * 0.618));
    return vec4(c, body);
}

/** What the star is made of where the ray came down on it: p over the plan, y up, d the way we look. */
vec3 carved(vec3 p, vec3 d, float wide, float wideHere) {
    // Its height here and a little to both sides; the place itself comes last, so that what relief() leaves behind is its own.
    float e = max(0.7 * wide, 0.05 * wideHere);
    vec3 h3 = vec3(0.0);
    for (int i = 0; i < 3; i++) h3 = vec3(h3.yz, relief(p.xz + (i == 0 ? vec2(e, 0.0) : i == 1 ? vec2(0.0, e) : vec2(0.0))));
    float h0 = h3.z;
    float near_ = gNear, cell = gCell, hw = gWide, strap = gStrap, at = gAt, along = gAlong, deep = gDeep;
    int g = int(gOf);
    vec2 s = clamp(vec2(h3.x - h0, h3.y - h0) / e, -3.0, 3.0);
    vec3 n = normalize(vec3(-s.x, 1.0, -s.y));
    float r = length(p.xz);
    float name = gName[g];
    float hue = 0.80 + 0.14 * name;
    // One light in the heart, one that leans over our shoulder, and the air at the edges.
    vec3 lh = normalize(vec3(0.0, max(gLift, 0.0) + 0.9, 0.0) - p);
    vec3 lk = normalize(vec3(-0.75, 0.55, 0.45));
    float dh = max(dot(n, lh), 0.0) / (1.0 + 0.35 * r * r), dk = max(dot(n, lk), 0.0);
    vec3 hv = normalize(lk - d);
    float spec = max(dot(n, hv), 0.0);
    spec *= spec; spec *= spec; spec *= spec; spec *= spec; spec *= spec;
    float edge = 1.0 - abs(dot(n, d));
    edge *= edge * edge;
    float wv = (r - gRing) * 3.0;
    float ring = gRingOn * exp(-wv * wv);
    float px = wide / hw;
    vec3 c;
    if (strap > 0.5) {
        vec3 body = mix(ink(hue + 0.04), vec3(1.0, 0.70, 0.32), 0.30);
        c = body * body * (0.03 + 0.42 * dk + 0.70 * dh) + body * (0.8 * spec + 0.22 * edge);
        // A channel down the middle of every strap, filled with light.
        float run = 0.5 + 0.5 * cos(FS_TAU * (1.5 * along - 1.6 * gTide));
        float lamp = smoothstep(0.30 + px, 0.06, abs(near_ - 0.45 * gSplit)) * min(1.0, 0.7 / px);
        c *= 1.0 - 0.7 * smoothstep(0.50 + px, 0.30, abs(near_ - 0.45 * gSplit));
        c += mix(ink(hue + 0.10 + 0.08 * run), vec3(1.0, 0.88, 0.62), 0.30) * lamp * (0.70 + 0.55 * run + 1.7 * ring);
    } else {
        float note = sndChroma(mod(5.0 * cell + 3.0 * name + 7.0 * mod(at, 3.0), 12.0));
        note *= note * gLive;
        float t = hue + 0.36 + 0.17 * cell;
        // Cut in it the same shape smaller, and in that again, each its own glass.
        float lv = log2(max(near_ - 0.8, 0.02)) * (0.6 + 1.1 * gFine) - 0.45 * gTide;
        vec3 gem = ink(t + 0.075 * floor(lv) * min(gFine, 1.0));
        c = gem * gem * (0.03 + 0.34 * dk + 0.75 * dh) + mix(gem, vec3(1.0), 0.3) * spec * 0.8;
        float per = (0.6 + 1.1 * gFine) * 1.44 * px / max(near_ - 0.8, 0.05);
        float line_ = smoothstep(0.14 + 0.7 * per, 0.03, abs(fract(lv) - 0.5)) * smoothstep(0.7, 0.2, per);
        float band = 0.5 + 0.5 * cos(FS_PI * floor(lv));
        c *= mix(1.0, 0.45 + 0.9 * band, min(gFine, 1.0));
        c += ink(t + 0.30 + 0.11 * floor(lv)) * line_ * 0.62 * min(gFine, 1.4);
        c += gem * (0.65 * note + 0.8 * ring + 0.25 * edge);
        // Straps throw shade on what lies between them.
        c *= 0.35 + 0.65 * smoothstep(1.0, 2.6, near_);
    }
    c *= smoothstep(0.80 * deep, 0.20 * deep, h0 - p.y);
    c += vec3(1.0, 0.85, 0.65) * gHat * 0.5 * smoothstep(0.35 + px, 0.0, abs(near_ - 1.0));
    c += vec3(0.95, 0.66, 0.45) * 0.50 * exp(-4.5 * r) * (0.8 + gSky);
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gLive = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * gLive;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * gLive;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * gLive;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * gLive;
    gHat = max(neonSparkle(), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * gLive;
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float into = smoothstep(0.0, 0.42, phase);
    float climb = SND_CLIMB;
    float bars = SND_SECTION_BARS + phase;
    float swing = SND_BAR_COUNT + phase;  // the song's bars: what sways on them is not jerked by a new section
    float open_ = SND_IN_DROP;
    float held = SND_IN_BUILD;

    float tone = 0.8 * (k3 - 0.5) + neonKeyTurn() + 0.17 * SND_SECTION_GLIDE + 0.06 * held * climb + 0.30 * open_ + 0.10 * sin(uTime * FS_RATE(80));
    for (int i = 0; i < FS_INKS; i++) {
        float t = float(i) / float(FS_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(FS_TAU * (vec3(0.0, 0.34, 0.66) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.6), t);
    }
    gTide = uTime * FS_RATE(520) + 0.10 * uSoundTimeSped.y;
    gStir = 0.12 + 0.55 * k2 + 0.10 * mids + 0.3 * neonFlow();
    gRing = 0.1 + 5.5 * (1.0 - kick);
    gRingOn = 2.0 * k0 * smoothstep(0.02, 0.35, kick);
    gFine = 2.0 * k1;
    gSky = bass;
    gSplit = smoothstep(0.18, 0.7, snare) * min(2.0 * k0, 1.4);
    gWind = 0.16 * uSoundTimeSped.y * (0.3 + 1.4 * k2);

    // How far the stars have grown, in stars. Going up by one brings the next out of the heart.
    float flow = 0.5 * (SND_BAR_COUNT + mix(phase, into, 0.6)) + 0.6 + SND_SECTION_GLIDE + neonForm() + open_ * 0.35 * min(bars, 12.0);
    float first = floor(flow), grown = flow - first;
    gRim = mix(2.05, 7.0, open_) * (1.0 - 0.10 * held * smoothstep(3.0, 4.0, climb));
    // Each fits in the one outside it, so sizes are found from the outermost in.
    float size[FS_RINGS];
    for (int i = 0; i < FS_RINGS; i++) {
        float id = mod(first - float(i) + 80.0, 4.0);
        float n = id < 0.5 ? 8.0 : id < 1.5 ? 5.0 : id < 2.5 ? 12.0 : 10.0;
        gPts[i] = n;
        gSkip[i] = n < 6.0 ? 2.0 : n > 11.0 ? 5.0 : 3.0;
        gName[i] = id;
        size[i] = -log2(cos(FS_PI * gSkip[i] / n));
        float st = FS_TAU / n;
        gStep[i] = vec2(cos(st), sin(st));
        gSpin[i] = (mod(first - float(i), 2.0) < 0.5 ? 1.0 : -1.0) * ((0.02 + 0.36 * k2) * gTide + 0.10 * k2 * uSoundTimeSped.y) + 1.5708;
    }
    // The fourth from the heart is the great one. When it has grown one whole star it stands where the fifth stood.
    float l2 = 0.75 + grown * size[4];
    float at = l2;
    for (int i = 4; i < FS_RINGS; i++) { if (i > 4) at += size[i]; gRad[i] = exp2(at) * 0.62; }
    at = l2;
    for (int i = 3; i >= 0; i--) { at -= size[i + 1]; gRad[i] = exp2(at) * 0.62; }

    // The hill it is carved on.
    gLift = 0.75 + (0.05 + 1.9 * k0) * (0.75 * bass - 0.18) + 2.6 * (k4 - 0.5);
    gLift = mix(gLift, 0.15 + 0.62 * smoothstep(1.0, 2.0, climb) + 0.75 * smoothstep(2.0, 3.0, climb) + 0.45 * smoothstep(3.0, 4.0, climb) + 1.2 * (k4 - 0.5), held);
    gLift = mix(gLift, -3.4 + 0.5 * bass + 1.6 * (k4 - 0.5), open_);
    gBroad = mix(mix(0.85, 0.55, held), 1.15, open_);
    gSwell = clamp(1.0 + (0.1 + 1.5 * k0) * (0.8 * bass - 0.28), 0.55, 1.8);
    gTwist = 2.6 * k2 * k2 * (0.65 + 0.35 * sin(0.8 * gTide)) * (1.0 - 0.6 * open_) + 0.9 * neonChaos() + held * (0.55 * smoothstep(3.0, 4.0, climb) + 0.35 * sin(1.5708 * max(climb - 4.0, 0.0))) + 0.22 * open_ * sin(0.8 * swing);

    for (int k = 0; k < FS_CAGES; k++) {
        float f = float(k);
        float tau = 1.25 + 0.35 * f + 0.3 * sin(uTime * FS_RATE(450) + f) + 0.5 * held;
        gH[k] = mix(1.35, 4.5, open_);
        gR[k] = gRim * (1.45 + 0.30 * f);
        gWaist[k] = gR[k] * cos(0.5 * tau);
        gWaist[k] = max(gWaist[k], gRim * (1.04 + 0.16 * f));
        gM[k] = sqrt(max(gR[k] * gR[k] - gWaist[k] * gWaist[k], 0.01)) / gH[k];
        gN[k] = 8.0;
    }

    // The eye.
    float yaw = 0.5 + uTime * FS_RATE(290) + 0.25 * clamp(uCamPos.x, -1.5, 1.5) + 0.3 * held * climb;
    float crane = 0.5 - 0.5 * cos(uTime * FS_RATE(590) + 0.4);
    float el = mix(mix(0.02, 0.42, crane), 0.10, held);
    el = mix(el, 0.16 + 0.10 * sin(swing), open_);
    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float dist = mix(4.5, 3.7, crane) * (1.0 - 0.25 * uCamDolly);
    dist = mix(dist, 4.7 - 0.22 * min(climb, 5.0), held);
    dist = mix(dist, 3.0 - 0.5 * sin(0.8 * swing), open_);
    dist *= mix(1.45, 1.0, smoothstep(0.45, 1.0, narrow)) * exp2(1.3 * (k5 - 0.5)) * clamp(uCamFocal / 1.5, 0.6, 1.4);
    gMid = vec3(0.0, 2.15 + 1.4 * open_ + 0.06 * sin(3.0 * gTide), 0.0);
    vec3 ta = gMid - vec3(0.0, 0.22 * (1.0 - open_), 0.0);
    vec3 ro = ta + dist * vec3(cos(el) * sin(yaw), sin(el), cos(el) * cos(yaw));
    ro.y = max(ro.y, 0.3);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 upv = cross(fw, rt);
    vec3 rd = normalize(mat3(rt, upv, fw) * (uCamBasis * vec3(uv, uCamFocal)));
    gPx = 2.0 / (uResolution.y * max(uCamFocal, 0.2));

    // It keeps its face to us and turns it from side to side; a build lays it back until it stands in profile.
    vec2 lean = vec2(0.55 * sin(uTime * FS_RATE(510) + 0.6), 0.22 + 0.34 * sin(uTime * FS_RATE(370)));
    lean = mix(lean, vec2(0.35 * sin(1.2 * climb), 0.10 + 0.22 * min(climb, 4.0)), held);
    lean = mix(lean, vec2(0.16 * sin(0.9 * swing), 0.14 * cos(1.1 * swing)), open_);
    vec3 ax = normalize(-fw + lean.x * rt + lean.y * upv);
    vec3 sx = normalize(cross(ax, upv + 0.001 * rt));
    gAxis = mat3(sx, ax, cross(sx, ax));

    vec3 col = vec3(0.0);
    float see = 1.0, gone = 0.0, bed = -9.0 * open_;      // the water falls away in the drop
    int most = int(clamp(uSteps * 0.62, 28.0, float(FS_STEPS)));
    for (int pass = 0; pass < 2; pass++) {
        float tW = rd.y < 0.0 && pass == 0 ? (ro.y - bed) / -rd.y : 1e5;
        vec3 o = (ro - gMid) * gAxis;
        vec3 d = rd * gAxis;
        float oo = dot(o.xz, o.xz), od = dot(o.xz, d.xz), dd = max(dot(d.xz, d.xz), 1e-5);
        // The star: down through the slab it is carved in, no wider than its rim.
        float tS = 1e5, hwS = 0.0;
        float h = od * od - dd * (oo - 1.04 * gRim * gRim);
        if (h > 0.0 && abs(d.y) > 1e-4) {
            h = sqrt(h);
            float roof = open_ > 0.0 ? 0.42 : 0.28;
            float hi = max(gLift, 0.0) + roof, lo = min(gLift, 0.0) - 0.22;
            float ta_ = (hi - o.y) / d.y, tb = (lo - o.y) / d.y;
            float t = max(max(min(ta_, tb), (-od - h) / dd), 0.05), end = min(min(max(ta_, tb), (-od + h) / dd), tW);
            int go = pass == 0 ? most : most / 2;
            float grain = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
            float was = t;
            // Once it is through the carving it closes in, in the same loop: relief() written out twice is compiled twice.
            int left = -1;
            float a = 0.0, b = 0.0;
            for (int i = 0; i < FS_STEPS + 5; i++) {
                if (left < 0 && (i >= go || t > end)) break;
                vec3 p = o + d * (left < 0 ? t : 0.5 * (a + b));
                // High over the carving the hill alone says how far to go.
                float air = p.y - gLift / (1.0 + dot(p.xz, p.xz) / (gBroad * gBroad)) - roof;
                if (left < 0 && air > 0.03) { was = t; t += max(0.6 * air, 0.03); continue; }
                float gap = p.y - relief(p.xz);
                if (left > 0) {
                    if (gap < 0.0) b = 0.5 * (a + b); else a = 0.5 * (a + b);
                    left--;
                    tS = b;
                    hwS = gWide;
                    if (left == 0) break;
                    continue;
                }
                if (gap < 0.0) {
                    if (gap < -gDeep) { was = t; t += 0.03; continue; }
                    // Close in on it.
                    a = was;
                    b = t;
                    left = 5;
                    continue;
                }
                was = t;
                t += clamp(0.55 * gap, 0.010 + 0.004 * t, pass > 0 ? 0.16 : gap > 4.0 ? 0.055 : 0.11) * (i == 0 && gRim > 4.0 ? 0.4 + 0.6 * grain : 1.0);
            }
        }
        float hit[FS_HITS];
        for (int k = 0; k < FS_CAGES; k++) {
            float m2 = gM[k] * gM[k];
            float A = dd - m2 * d.y * d.y, B = od - m2 * o.y * d.y, C = oo - m2 * o.y * o.y - gWaist[k] * gWaist[k];
            float g = B * B - A * C;
            hit[2 * k] = 1e5; hit[2 * k + 1] = 1e5;
            if (g < 0.0) continue;
            g = sqrt(g);
            float q = B > 0.0 ? -B - g : -B + g;
            float t1 = abs(A) > 1e-5 ? q / A : 1e5, t2 = C / q;
            if (abs(o.y + d.y * t1) < gH[k] && t1 > 0.1) hit[2 * k] = t1;
            if (abs(o.y + d.y * t2) < gH[k] && t2 > 0.1) hit[2 * k + 1] = t2;
        }
        float stop_ = min(tS, tW), last = 0.0;
        for (int l = 0; l < FS_HITS; l++) {
            float t = stop_;
            int k = -1;
            for (int j = 0; j < FS_HITS; j++) if (hit[j] > last && hit[j] < t) { t = hit[j]; k = j; }
            if (k < 0) break;
            last = t;
            vec4 f = web(o + d * t, k / 2, gPx * (gone + t));
            f.a *= smoothstep(0.4, 1.6, t);
            col += see * f.a * f.rgb;
            see *= 1.0 - f.a;
        }
        // The light at the top of the hill, or the bottom of the well: a star, with the points of the one round it.
        vec3 lamp = gMid + ax * (gLift + 0.05);
        float tH = max(dot(lamp - ro, rd), 0.0);
        if (tH < stop_ + 0.35) {
            vec3 q = ro + rd * tH - lamp;
            float rh = length(q);
            float ah = atan(dot(q, rt), dot(q, upv));
            float rays = pow(abs(cos(0.5 * gPts[2] * ah + 0.8 * gTide)), 24.0);
            col += see * mix(vec3(1.0, 0.86, 0.6), ink(0.05), smoothstep(0.03, 0.35, rh)) * (0.35 + 0.8 * rays) * exp(-9.0 * rh / (0.6 + 0.8 * bass)) * (0.7 + 0.6 * bass);
        }
        if (tS < tW) {
            col += see * carved(o + d * tS, d, gPx * (gone + tS), hwS) * mix(1.0, 1.15 * exp(-0.30 * tS * tS / (dist * dist)), open_);
            see = 0.0;
            break;
        }
        if (tW > 1e4 || see < 0.04) break;
        // The water.
        vec3 p = ro + rd * tW;
        float fr = pow(1.0 - clamp(-rd.y, 0.0, 1.0), 3.0);
        col += see * (0.75 - 0.4 * fr) * (tide(p.xz, 0.25 + 0.75 * exp(-0.05 * tW)) + ink(0.12) * 0.16 * (1.0 - exp(-0.0025 * tW * tW)));
        see *= mix(0.30, 0.62, fr);
        gone = tW;
        // It ripples, so what stands in it wavers.
        vec2 rip = vec2(sin(5.0 * p.x + 3.0 * p.z + 6.0 * gTide), cos(4.0 * p.z - 3.0 * p.x + 5.0 * gTide)) * (0.010 + 0.03 * gStir) / (1.0 + 0.25 * tW);
        ro = vec3(p.x, bed, p.z);
        rd = normalize(vec3(rd.x + rip.x, abs(rd.y), rd.z + rip.y));
    }
    if (see > 0.03) col += see * vault(rd);
    col *= mix(1.0, neonGlow(), 0.7);
    fragColor = vec4(neonFinish(col, 1.35), 1.0);
}
