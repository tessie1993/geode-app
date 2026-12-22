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
//#include lib_terra

// Terrain Moon: the moon is a watch, and it is running soft.
//
// Over a painted desert at dusk hangs a moon of marble, and its phase is a melting edge: where another moon would be
// dark, this one has run back like warm wax and shows what it is made of. Inside is a going train: an escape wheel,
// two mirrored centre wheels, a barrel, a balance with its hairspring round a ruby, hands, and a ring of twelve enamel
// hours. Behind them the case is lined with a house folded out of nothing. What melts runs off in one thread of
// gold to a pool on the sand; an astrolabe is engraved on the sky; an old tree stands close by.
//
// THE FRACTAL is a Mandelbox (box fold, sphere fold, scale, step) bent into a rose window by five mirrors through
// the watch's axis (mnMovement). Its scale, its step and the thickness of its walls slide, so masonry goes over into
// leaves, crystals and bare enamel. A flat slice of the same folds is the engraver's pattern (mnInlay) on every wheel,
// on the hours, on the shut moon and on the sand. Everything solid is one distance field read through one soft warp
// (mnSoft), so case, wheels and hands sag and run together.
//
// ---- audio ------------------------------------------------------------------
//
//   beat      the escapement: every wheel goes on one tooth, with a recoil; the balance swings once
//   bar       the long hand goes round once; the short one takes a phrase
//   kick      the ruby beats and lights the case, a ring runs out over the sand and wakes the pattern there
//   snare     the melted edge jumps back
//   hats      sparks on the metal and in the dust
//   notes     the twelve hours are the twelve notes: each lights while it sounds
//   spectrum  the rooms of the house glow by rings, bass in the middle, treble at the rim
//   wave      runs along the great spring in the drop
//   bass, mid soften the case; brighten the tree, the chart and the folds
//   bars      the moon goes through its phases, opening now on one side, now on the other, while the eye goes round,
//             over and down; every eight bars the house is folded another way
//   build     by its bars: the crust runs together and the works show as shadows in a lantern; the engraving climbs
//             it; it swells and the colours turn over; five blades part in it; it is wrung like a spring being wound
//   drop      it lets go: the blades fly back, the house grows out past the case as a flower of five petals, the
//             mainspring uncoils round everything, the gold floods the plain
//
// ---- the style knobs --------------------------------------------------------
//
//   0 PULSE    Ticking         how hard kick, beat and notes move and light the works, still to pounding
//   1 TEXTURE  Engraving       plain enamel and smooth petals to folds in folds, everything engraved
//   2 FLOW     Softness        a stiff round watch to one that hangs in tongues
//   3 TONE     Silver to oil   bare silver, then gold and enamel, then every metal a rainbow of oil
//   4 BUILD    Moon phase      0 a whole shut lantern moon, 1 the open flower whatever the song does
//   5 SPACE    Case depth      a flat pocket watch far off to a deep globe one looks into
//
// Speed is in uTime. Complexity (uMorph) and Fractal fold and engrave deeper; Chaos melts (uWarp), shivers
// (uTurbulence) and winds (uTwist) the whole watch; Energy (uIntensity) scales the reactions; Detail (uSteps) is the
// march. Spawn opens the flower, Front layer grows the tree, Back layer the chart, Life blows soap-bubble moons.

#define MN_FLOOR -1.62
#define MN_FOLDS 7
#define MN_WHEELS 4

// ---- this frame ----
float gClock;
float gKick;
float gSnare;
float gDrive;
float gOpen;        // 0 a whole moon, 1 all run out
float gTwirl;
float gFlat;        // 1 a globe, less a flat watch
float gMelt;        // how soft everything is
float gSwell;       // the works push out of the case
vec3 gFace;         // the side the moon is open on
float gCut;         // how much of that side is gone (a cosine)
float gThick;       // the crust
float gFold;        // the movement's folds, fractional
float gBoxS;
float gBoxR;
float gBoxK;
float gBoxW;        // how much wall is left
vec2 gRose;
vec3 gBoxO;
float gHall;        // how far back the works go
float gCarve;       // how deep things are engraved
float gBlades;      // five slits in a shut moon, like a shutter's
float gCrown;       // how far the folds grow out past the case
float gEngrave;
float gStage;       // the build's bars, eased
float gFilm;        // 0 bare silver .. 1 gold and enamel .. 2 oil on steel
float gBreath;      // the hairspring's coils, wide .. tight
/** Each wheel: middle, radius; then its turn (cos, sin), teeth, half thickness; then crossings, their curve, tooth height, hook. */
vec4 gWheel[MN_WHEELS];
vec4 gGear[MN_WHEELS];
vec4 gTrain[MN_WHEELS];
/** The hands: their directions. */
vec4 gHands;

vec3 gBox[4];       // the enameller's colours

// ---- what map() last read ----
float gId;          // 0 crust, 1 the movement, 2.. the wheels, 7 hairspring, 8 ruby, 9 chapter ring, 10 hands
vec3 gTrap;
vec2 gLocal;        // the wheel's own plane
float gEdge;        // on the crust, how far over the melted edge

float mnSmin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

float mnSmax(float a, float b, float k) {
    return -mnSmin(-a, -b, k);
}

/** Softness: the lower half of everything runs down in tongues, and all of it sways like a warm sheet. */
vec3 mnSoft(vec3 p) {
    p.z /= gFlat;
    float low = smoothstep(0.25, -1.0, p.y);
    float tongue = 0.5 + 0.5 * sin(p.x * 7.0 + 1.3 * sin(p.z * 5.0 + 1.0) + 0.7 * sin(p.x * 3.1 + gClock * 0.17));
    tongue *= tongue;
    p.y += gMelt * low * (0.10 + 0.62 * tongue * tongue) * 0.62;
    p.x += gMelt * 0.09 * sin(p.y * 3.4 + gClock * 0.6) * (0.4 + low);
    p.y += gMelt * 0.07 * sin(p.x * 2.6 - gClock * 0.43);
    if (uTurbulence > 0.0) p.xy += uTurbulence * 0.045 * sin(p.yx * 8.0 + gClock * vec2(1.7, 2.1) + 3.0 * p.z);
    if (gTwirl != 0.0) {
        float a = gTwirl * (length(p.xy) - 0.5);
        float c = cos(a);
        float sn = sin(a);
        p.xy = mat2(c, -sn, sn, c) * p.xy;
    }
    return p;
}

/** The movement behind the wheels: a box folded into itself, a sphere turned out, again and again. */
float mnMovement(vec3 p) {
    // Five mirrors through the axis make a rose window of it, and it turns as one more wheel.
    p.xy = mat2(gRose.x, -gRose.y, gRose.y, gRose.x) * p.xy;
    float l = length(p.xy);
    float a = l > 1e-4 ? atan(p.y, p.x) : 0.0;
    a = abs(mod(a, TERRA_TAU / 5.0) - TERRA_TAU / 10.0);
    vec3 c = vec3(cos(a) * l, sin(a) * l, p.z) * gBoxK + gBoxO;
    vec3 z = c;
    float dr = 1.0;
    float d = 0.0;
    vec3 trap = vec3(1e3);
    for (int i = 0; i < MN_FOLDS; i++) {
        float w = clamp(gFold - float(i), 0.0, 1.0);
        if (w <= 0.0) break;
        vec3 f = clamp(z, -1.0, 1.0) * 2.0 - z;
        float r2 = dot(f, f);
        float k = clamp(1.0 / r2, 1.0, gBoxR);
        z = f * k * gBoxS + c;
        dr = dr * k * abs(gBoxS) + 1.0;
        // The last fold comes in by degrees: its walls out of the walls before it.
        vec3 b = abs(z);
        float own = (max(b.x, max(b.y, b.z)) - gBoxW) / dr;
        d = i == 0 ? own : mix(d, own, w);
        // Colour goes by the large folds only, so it lies in fields and does not break up into dust.
        if (i < 3) trap = min(trap, vec3(r2, abs(z.x), length(z.yz)));
    }
    gTrap = trap;
    return d / gBoxK;
}

/** The crust's distance alone, with the edge it has melted back to. */
float mnCrust(vec3 p) {
    float r = length(p);
    vec3 n = p / max(r, 1e-3);
    float run = 0.5 + 0.5 * sin(atan(n.x, n.z + 1.2) * 9.0 + 2.0 * sin(n.y * 2.0 + gClock * 0.2));
    float edge = dot(n, gFace) - gCut + 0.05 * sin(n.y * 11.0 + n.x * 5.0 + gClock * 0.31) - 0.16 * run * run * run * gMelt * 1.5;
    gEdge = edge;
    float shell = abs(r - 0.985) - gThick;
    if (gBlades > 0.0) {
        // The shutter's blades: five curved slits round the side that faces out.
        float rho = length(p.xy);
        float a = fract(atan(p.y, p.x) / TERRA_TAU * 5.0 + 0.9 * rho + 0.02 * gClock + 0.16 * gStage) - 0.5;
        float slit = gBlades * smoothstep(0.10, 0.45, rho) * smoothstep(1.05, 0.75, rho) - abs(a) * rho * 1.1;
        edge = max(edge, p.z > 0.0 ? 2.0 * slit : -1.0);
    }
    // A thick rolled lip where it stopped melting.
    shell -= 0.030 * exp(-edge * edge * 90.0);
    return mnSmax(shell, edge * 0.7, 0.07);
}

float map(vec3 p0) {
    vec3 p = mnSoft(p0);
    float d = mnCrust(p);
    gId = 0.0;
    vec3 s = p / gSwell;
    float r = length(s);

    // The wheels. Mirrored left on right, so they run against each other.
    vec3 q = vec3(abs(s.x), s.yz);
    for (int i = 0; i < MN_WHEELS; i++) {
        vec4 w = gWheel[i];
        vec4 g = gGear[i];
        vec4 tr = gTrain[i];
        vec3 e = (i == 0 ? q : s) - w.xyz;
        float l = length(e.xy);
        float flatD = abs(e.z) - g.w;
        float b = max(l - w.w - 0.05, flatD);
        if (b > 0.09) {
            if (b < d) { d = b; gId = 2.0 + float(i); }
            continue;
        }
        vec2 t = mat2(g.x, -g.y, g.y, g.x) * e.xy;
        float a = atan(t.y, t.x);
        float turn = a / TERRA_TAU;
        float tooth = abs(fract(turn * g.z + tr.w * (l - w.w) * g.z) - 0.5) * 2.0;
        float rim = l - w.w - tr.z * (smoothstep(0.25, 0.75, tooth) - 0.5);
        float cross0 = abs(fract((turn + tr.y * l) * tr.x) - 0.5) / max(tr.x, 0.5) * TERRA_TAU * l;
        float arm = max(cross0 - 0.055 * w.w - 0.02, l - 0.85 * w.w);
        float body = min(max(rim, 0.80 * w.w - l), min(arm, l - 0.24 * w.w));
        float w2 = max(body, flatD - 0.012 * smoothstep(0.0, -0.02, body));
        if (w2 < d) { d = w2; gId = 2.0 + float(i); gLocal = t; }
    }

    // The hairspring, a coil that breathes, over the balance.
    vec3 h = s - gWheel[3].xyz - vec3(0.0, 0.0, 0.055);
    float hl = length(h.xy);
    if (hl < 0.34 && abs(h.z) < 0.12) {
        float coil = hl / gBreath - atan(h.y, h.x) / TERRA_TAU;
        float hs = abs(fract(coil) - 0.5) * gBreath - 0.006;
        hs = max(max(hs, abs(h.z) - 0.022), max(hl - 0.265, 0.06 - hl));
        if (hs < d) { d = hs; gId = 7.0; }
    } else {
        d = min(d, max(hl - 0.30, abs(h.z) - 0.05));
    }
    // The ruby.
    float ruby = length(h * vec3(1.0, 1.0, 0.8)) - 0.075 - 0.022 * gKick;
    if (ruby < d) { d = ruby; gId = 8.0; }

    // The chapter ring, and the hands over everything.
    vec3 c = s - vec3(0.0, 0.0, 0.30);
    float cl = length(c.xy);
    float ring = max(abs(cl - 0.80) - 0.060, abs(c.z) - 0.018);
    if (ring < d) { d = ring; gId = 9.0; }
    float hz = abs(s.z - gWheel[3].z - 0.17) - 0.010;
    if (hz >= 0.08) {
        d = min(d, max(hz, cl - 0.75));
    } else if (cl < 0.78) {
        vec2 m1 = vec2(dot(c.xy, gHands.xy), dot(c.xy, vec2(-gHands.y, gHands.x)));
        vec2 m2 = vec2(dot(c.xy, gHands.zw), dot(c.xy, vec2(-gHands.w, gHands.z)));
        // A stem, a pierced roundel, a blade; the short one carries a crescent.
        float h1 = min(max(abs(m1.y) - 0.009, max(m1.x - 0.66, -0.16 - m1.x)), abs(length(m1 - vec2(0.47, 0.0)) - 0.043) - 0.011);
        h1 = min(h1, abs(m1.y) * 0.95 + 0.30 * abs(m1.x - 0.61) - 0.033);
        float h2 = max(abs(m2.y) - 0.012, max(m2.x - 0.36, -0.12 - m2.x));
        float moonD = max(length(m2 - vec2(0.36, 0.0)) - 0.078, 0.062 - length(m2 - vec2(0.395, 0.0)));
        h2 = min(h2, min(moonD, abs(m2.y) + 0.35 * abs(m2.x - 0.38) - 0.026));
        float leaf1 = min(h1, length(c.xy) - 0.040);
        float leaf2 = h2;
        float hand = max(min(leaf1, leaf2), hz) * 0.8;
        if (hand < d) { d = hand; gId = 10.0; }
    }

    // The movement fills the back of the bowl.
    float petal = 1.0;
    if (gCrown > 0.0 && r > 0.9) {
        // Let go, the house grows out past its case as a flower of five.
        float a = atan(s.y, s.x) + (0.5 + 0.8 * gMelt) * (r - 0.9) + 0.25 * gClock;
        petal = 0.45 + 0.55 * abs(cos(2.5 * a));
        petal *= smoothstep(-0.9, -0.2, s.z + 0.35);
    }
    float back = max(r - min(0.93 + gCrown * petal, 1.26), s.z + 0.06 + 0.5 * gHall * (1.0 - smoothstep(0.25, 0.85, length(s.xy))));
    if (back < d) {
        float m = back;
        if (back < 0.10) m = max(mnMovement(s), back);
        if (m < d) { d = m; gId = 1.0; }
    }
    return d * gFlat;
}

/** The night the metal mirrors, and the sky itself without its drawing. */
vec3 mnSky(vec3 d) {
    float h = d.y;
    vec3 c = mix(vec3(0.050, 0.135, 0.205), vec3(0.012, 0.018, 0.060), smoothstep(0.0, 0.7, h));
    c = mix(c, mix(vec3(1.10, 0.46, 0.25), terraPal(0.05), 0.25), exp(-abs(h - 0.012) * 15.0) * 0.80);
    c = mix(c, vec3(0.46, 0.15, 0.33), exp(-abs(h - 0.13) * 8.0) * 0.50);
    return c;
}

/** The enameller's box: gold, rose, ultraviolet, turquoise and round again, leaning on the user's palette. */
vec3 mnFilm(float t) {
    // The one smooth loop through the four stops at 0, 1/4, 1/2 and 3/4 (gBox: its four terms).
    float a = TERRA_TAU * t;
    float c = cos(a);
    return max(gBox[0] + gBox[1] * c + gBox[2] * sin(a) + gBox[3] * (2.0 * c * c - 1.0), 0.0);
}

/**
 * The engraver's pattern: a slice of the same folds as the movement, on any flat place. x: distance to the
 * nearest cut line in the units of p, y: a hue, z: how deep in the folds.
 */
vec3 mnInlay(vec2 p, float at) {
    vec3 c = vec3(abs(p), at);
    vec3 z = c;
    float dr = 1.0;
    float hue = 0.0;
    float line = 1e3;
    for (int i = 0; i < 6; i++) {
        if (float(i) >= (gCarve < 0.3 ? 3.0 : (gCarve < 1.5 ? 5.0 : 6.0))) break;
        z = clamp(z, -1.0, 1.0) * 2.0 - z;
        float r2 = dot(z, z);
        float k = clamp(1.0 / r2, 1.0, gBoxR);
        z = z * k * gBoxS + c;
        dr = dr * k * abs(gBoxS) + 1.0;
        line = min(line, abs(length(z.xy) - 1.7) / dr);
        hue += exp(-1.4 * abs(z.x)) + 0.5 * exp(-2.0 * abs(z.y));
    }
    return vec3(line, hue, 1.0 / dr);
}

/** Craters at a few sizes: the slope they add, and in w how fresh the ground is. */
vec4 mnCraters(vec3 p, float px) {
    vec3 g = vec3(0.0);
    float fresh = 0.0;
    float s = 1.0;
    for (int o = 0; o < 3; o++) {
        if (o == 2 && uSteps < 80.0) break;
        float fade = 1.0 - smoothstep(0.15, 0.45, px * s);
        if (fade <= 0.0) break;
        vec3 q = p * s + 7.3 * float(o);
        vec3 c0 = floor(q - 0.5);
        for (int k = 0; k < 8; k++) {
            vec3 c = c0 + vec3(float(k & 1), float((k >> 1) & 1), float(k >> 2));
            float h = terraHash3(c + 40.0);
            if (h < 0.35) continue;
            vec3 d = q - c - 0.5 - 0.4 * (vec3(fract(h * 13.0), fract(h * 31.0), fract(h * 57.0)) - 0.5);
            float l = length(d);
            float e = l / (0.16 + 0.30 * fract(h * 97.0));
            if (e > 1.6) continue;
            // A bowl, a raised rim, a skirt falling away.
            float slope = e < 1.0 ? 1.5 * e * e * e : -1.7 * (1.6 - e);
            g += fade * slope * d / max(l, 1e-3) * 0.55;
            fresh += fade * exp(-(e - 1.0) * (e - 1.0) * 18.0) * 0.3;
        }
        s *= 2.6;
    }
    return vec4(g, fresh);
}

/** The shadow the works throw on the inside of a shut moon, seen from outside: 1 dark, 0 lamplight. */
float mnShade(vec2 p) {
    float dark = 0.0;
    for (int i = 0; i < 4; i++) {
        vec4 w = gWheel[i];
        vec4 g = gGear[i];
        vec4 tr = gTrain[i];
        vec2 e = ((i == 0 ? vec2(abs(p.x), p.y) : p) - w.xy * 1.15) / (w.w * 1.2);
        float l = length(e);
        if (l > 1.3) continue;
        e = mat2(g.x, -g.y, g.y, g.x) * e;
        float turn = atan(e.y, e.x) / TERRA_TAU;
        float tooth = abs(fract(turn * g.z) - 0.5) * 2.0;
        float arm = abs(fract((turn + tr.y * l * w.w) * tr.x) - 0.5) / tr.x * TERRA_TAU * l;
        float rim = smoothstep(0.05, 0.0, l - 0.95 - 0.13 * tooth) * smoothstep(0.76, 0.81, l);
        dark = max(dark, max(rim, max(smoothstep(0.11, 0.06, arm) * step(l, 0.85), smoothstep(0.27, 0.22, l))));
    }
    return dark;
}

/** The sky's engraved chart, an astrolabe in thin gold: q on the sky's plane, w a pixel there. */
float mnChart(vec2 q, float w) {
    float a = 0.0;
    vec2 e = q - vec2(0.10, 0.55);
    float r = length(e);
    float turn = atan(e.y, e.x) / TERRA_TAU;
    float line = 1.2 * w;
    a += smoothstep(line, 0.0, abs(r - 0.92)) + smoothstep(line, 0.0, abs(r - 0.99));
    // Degrees between the two outer rings.
    float deg = abs(fract((turn + gClock * 0.002) * 120.0) - 0.5) / 120.0 * TERRA_TAU * r;
    a += smoothstep(line, 0.0, deg) * step(0.92, r) * step(r, 0.99) * 0.7;
    // The rete, eccentric, turning the other way.
    float s = gClock * 0.021 + 0.26 * SND_BAR_COUNT / 16.0;
    vec2 f = mat2(cos(s), -sin(s), sin(s), cos(s)) * e;
    float r1 = length(f - vec2(0.27, 0.0));
    a += smoothstep(line, 0.0, abs(r1 - 0.65)) + 0.6 * smoothstep(line, 0.0, abs(r1 - 0.60));
    float t1 = atan(f.y, f.x - 0.27) / TERRA_TAU;
    a += smoothstep(line, 0.0, abs(fract(t1 * 12.0) - 0.5) / 12.0 * TERRA_TAU * r1) * step(0.60, r1) * step(r1, 0.65);
    a += 0.7 * smoothstep(line, 0.0, abs(length(f + vec2(0.55, 0.25)) - 0.37));
    a += 0.5 * smoothstep(line, 0.0, abs(f.x)) * step(r, 0.92);
    a += 0.5 * smoothstep(line, 0.0, abs(length(f - vec2(0.0, 1.2)) - 1.0)) * step(r, 0.92);
    return min(a, 1.0);
}

vec3 rubyCol() {
    return mix(vec3(1.0, 0.10, 0.22), terraPal(0.92), 0.15);
}

/** What the plain's wet places see of the moon: a painted disc is enough, broken up by ripples. */
vec3 mnGlimpse(vec3 o, vec3 d, vec3 lamp) {
    vec3 sky = mnSky(vec3(d.x, abs(d.y) + 0.02, d.z));
    float b = dot(o, d);
    float c = dot(o, o) - b * b;
    float in1 = smoothstep(1.02, 0.94, sqrt(max(c, 0.0)));
    if (in1 <= 0.0 || b > 0.0) return sky;
    vec3 n = o - d * b;
    float r = length(n);
    vec3 disc = mix(rubyCol(), lamp * 1.3, smoothstep(0.0, 0.35, r));
    disc = mix(disc, vec3(0.42, 0.30, 0.10), smoothstep(0.25, 0.60, r));
    disc = mix(disc, vec3(0.05, 0.34, 0.40), smoothstep(0.58, 0.74, r));
    disc = mix(disc, vec3(0.70, 0.62, 0.62), smoothstep(-0.30, 0.20, gCut - dot(normalize(vec3(n.xy, 0.7)), gFace)));
    return mix(sky, disc, in1);
}

void main() {
    vec2 uv = view();
    terraSetup();
    gClock = terraTime();
    float energy = min(terraEnergy(), 1.6);
    float pulse = uKnob[0] < 0.5 ? 2.0 * uKnob[0] : 1.0 + 1.6 * (uKnob[0] - 0.5);
    gDrive = clamp(uSoundDrive, 0.0, 1.5) * energy * pulse;
    gKick = clamp(SND_KICK_ENV * gDrive, 0.0, 1.4);
    gSnare = clamp(SND_SNARE_ENV * gDrive, 0.0, 1.2);
    float hat = clamp(SND_HAT_ENV * gDrive, 0.0, 1.2);
    float bass = clamp(SND_BASS_PRESENCE * gDrive, 0.0, 1.2);
    float mid = clamp(SND_MID_PRESENCE * gDrive, 0.0, 1.2);

    // One loop, so the palette is pasted once.
    gBox = vec3[4](vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0));
    for (int i = min(int(uSpawn), 0); i < 4; i++) {
        vec3 c = i == 0 ? vec3(1.12, 0.49, 0.08) : (i == 1 ? vec3(1.03, 0.065, 0.18) : (i == 2 ? vec3(0.08, 0.014, 0.49) : vec3(0.001, 0.35, 0.43)));
        c = mix(c, terraPal(0.25 * float(i)), 0.14);
        gBox[0] += 0.25 * c;
        gBox[1] += i == 0 ? 0.5 * c : (i == 2 ? -0.5 * c : vec3(0.0));
        gBox[2] += i == 1 ? 0.5 * c : (i == 3 ? -0.5 * c : vec3(0.0));
        gBox[3] += (i & 1) == 0 ? 0.25 * c : -0.25 * c;
    }

    // ---- where the song stands ----
    float state = floor(SND_SECTION_STATE + 0.5);
    float into = SND_SECTION_BARS + SND_BAR_PHASE;
    float wound = gSong.build;
    // It closes late and slowly, and once shut in a build it stays shut until the drop.
    float whole = 0.55 * pow(wound, 6.0);
    // A build is told by its bars, not by its strength, which is all there within a second. Bar by bar: the crust
    // runs together; the engraving climbs it; the moon swells and the pattern turns over; five blades part in it;
    // it is wrung like a spring. Past the fifth bar the last stages go round, and the pattern keeps turning.
    float stage = 0.0;
    if (state == 2.0) stage = floor(into) + smoothstep(0.0, 0.85, fract(into));
    float past = max(stage - 5.0, 0.0);
    float sway = 0.5 - 0.5 * cos(past * 1.5707963);
    float shut = smoothstep(0.0, 1.5, stage);
    float engrave = clamp(stage - 0.9, 0.0, 1.0);
    float ripe = clamp(stage - 2.0, 0.0, 1.0);
    float blades = clamp(stage - 3.0, 0.0, 1.0) * (1.0 - 0.75 * sway);
    float wring = clamp(stage - 4.0, 0.0, 1.0) * (1.0 - 1.6 * sway);
    whole = max(whole, shut);
    if (state == 3.0) {
        // Let go: all of it from where the build left it, and the spring overshoots.
        whole = exp(-9.0 * into);
        engrave = whole;
        ripe = exp(-3.0 * into);
        blades = exp(-2.0 * into);
        wring = exp(-2.6 * into) * cos(into * 7.0);
        stage = 5.0 * ripe;
    }
    float run = state == 3.0 ? 1.0 - exp(-1.6 * into) : (state == 4.0 ? exp(-0.8 * into) : 0.0);
    float k4 = 2.0 * uKnob[4] - 1.0;
    whole = clamp(max(whole, -k4) * (1.0 - max(k4, 0.0)), 0.0, 1.0);
    run = clamp(max(max(run, k4), clamp(uSpawn, 0.0, 1.0) * 0.7) * (1.0 + min(k4, 0.0)), 0.0, 1.0);

    float soft = uKnob[2] < 0.5 ? mix(0.02, 1.0, 2.0 * uKnob[2]) : mix(1.0, 2.7, 2.0 * uKnob[2] - 1.0);
    gMelt = (0.30 + 0.10 * sin(gClock * 0.23) + 0.30 * run + 0.10 * bass) * soft * (1.0 - 0.8 * whole * (1.0 - 0.65 * ripe * (1.0 - 0.6 * blades))) + 0.40 * gTerraWarp;
    // In the third bar of a build it sags right down, and is caught again as the blades part.
    float sag = sin(3.14159265 * clamp((stage - 1.8) / 1.7, 0.0, 1.0));
    if (state == 2.0) gMelt += 0.75 * sag * min(soft, 1.4);
    gTwirl = 0.9 * gTerraTwist + 1.5 * wring * (1.0 + 0.15 * gKick);
    gSwell = 1.0 + 0.10 * run + 0.018 * gKick + 0.10 * ripe * (1.0 - run) - 0.16 * max(wring, 0.0) * (1.0 - run);
    gBlades = blades * (0.035 + 0.055 * max(wring, 0.0) + 0.05 * gKick) * (1.0 - run);
    // The moon's age: the open side goes round it, never quite out of sight.
    float yaw = 0.68 * sin(TERRA_TAU * (gSong.bars - 3.85) / 12.0) - 0.42 * sin(1.15 * stage) + 0.05 * uCamPos.x + 0.12 * sin(uCamTravel * CAM_SPIN_UNIT * 8.0);
    float age = 1.15 * sin(TERRA_TAU * (gSong.bars - 3.85) / 8.0) * (1.0 - 0.6 * run) + 0.8 * yaw;
    gFace = normalize(vec3(sin(age), 0.16 + 0.35 * run, cos(age)));
    gCut = mix(0.36 + 0.42 * sin(TERRA_TAU * gSong.bars / 5.0 - 1.07), 1.25, whole);
    gCut = mix(gCut, -0.42, run) - 0.05 * gSnare * (1.0 - whole);
    gThick = 0.030 - 0.010 * run;
    gEngrave = engrave;
    gStage = stage;
    float grain = clamp(gTerraIn.grain + 0.35 * gTerraIn.detail + 0.35 * uFractal, 0.0, 1.5);
    gFold = 2.0 + 1.0 * min(2.0 * grain, 1.0) + 2.0 * max(2.0 * grain - 1.0, 0.0);
    gCarve = 2.0 * grain;
    // The train of folds is another one every phrase, and slides there.
    float ph = floor(gSong.bars / 8.0) + smoothstep(0.0, 0.5, fract(gSong.bars / 8.0));
    float pa = ph * 2.4 + 0.10 * gClock + 0.9 * run * min(into, 40.0);
    gBoxS = 1.74 + 0.16 * sin(pa * 0.7) - 0.04 * mid;
    gBoxR = 3.8 + 0.5 * sin(pa * 0.43 + 1.0);
    gBoxO = vec3(0.42 + 0.10 * sin(pa), 0.20 + 0.10 * sin(pa * 0.77 + 2.0), 0.70 + 0.09 * cos(pa * 0.6));
    gBoxK = 1.2;
    // Walls: thick and smooth as wax, or cut away to the ribs. A kick opens them.
    gBoxW = 1.86 + 0.20 * sin(gClock * 0.21 + ph) - 0.14 * gKick;
    float k5 = clamp(uKnob[5], 0.0, 1.0);
    float apart = (0.35 + 1.3 * k5) * (1.0 + 0.9 * run + 0.35 * gKick * (run + max(pulse - 0.6, 0.0)));
    gHall = 0.20 + 1.6 * k5 + 0.8 * max(k5 - 0.5, 0.0);
    gFlat = mix(0.34, 1.0, smoothstep(0.0, 0.5, k5));
    gCrown = (0.42 + 0.14 * sin(0.9 * min(into, 40.0) - 0.6) + 0.12 * gKick) * run;
    gFilm = 2.0 * gTerraIn.tone;
    gBreath = 0.040 + 0.008 * sin(3.14159265 * (SND_BEAT_COUNT + SND_BEAT_PHASE)) - 0.010 * wound;

    // ---- the going train: one tooth a beat, with the escapement's little recoil ----
    float beats = mod(SND_BEAT_COUNT, 5280.0);
    float bp = SND_BEAT_PHASE;
    float tick = beats + smoothstep(0.0, 0.20, bp) + 0.18 * exp(-bp * 9.0) * sin(bp * 34.0) * min(pulse, 1.5) + 6.0 * smoothstep(0.0, 1.0, run);
    float ar = -tick * TERRA_TAU / 60.0 - 0.02 * gClock;
    gRose = vec2(cos(ar), sin(ar));
    float swing = sin(3.14159265 * (beats + bp)) * (0.7 + 0.9 * min(gDrive, 1.4));
    gWheel[0] = vec4(0.45, 0.15, -0.08 * apart, 0.30);
    gWheel[1] = vec4(0.0, -0.47, -0.03 * apart, 0.27);
    gWheel[2] = vec4(0.0, 0.52, 0.07 * apart, 0.20);
    gWheel[3] = vec4(0.0, 0.03, 0.21 * apart, 0.33);
    float a0 = tick * TERRA_TAU / 22.0;
    float a1 = -tick * TERRA_TAU / 32.0;
    float a2 = tick * TERRA_TAU / 15.0;
    gGear[0] = vec4(cos(a0), sin(a0), 22.0, 0.030);
    gGear[1] = vec4(cos(a1), sin(a1), 32.0, 0.060);
    gGear[2] = vec4(cos(a2), sin(a2), 15.0, 0.022);
    gGear[3] = vec4(cos(swing), sin(swing), 8.0, 0.022);
    gTrain[0] = vec4(5.0, 0.5, 0.040, 0.0);
    gTrain[1] = vec4(7.0, -1.1, 0.030, 0.0);
    gTrain[2] = vec4(4.0, 0.0, 0.060, 0.45);
    gTrain[3] = vec4(3.0, 0.35, 0.016, 0.0);
    float m1 = 1.5707963 - TERRA_TAU * SND_BAR_PHASE;
    float m2 = 1.5707963 - TERRA_TAU * SND_PHRASE_PHASE;
    gHands = vec4(cos(m1), sin(m1), cos(m2), sin(m2));

    // ---- the eye ----
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    float tall = clamp(uResolution.y / max(uResolution.x, 1.0), 1.0, 2.2);
    // It really travels: round, up over and down to the sand, in through a build and thrown out by the drop.
    float crane = 0.12 - 0.20 * sin(TERRA_TAU * (gSong.bars - 3.85) / 9.0);
    float tilt = mix(crane, 0.03 * stage, clamp(shut + whole, 0.0, 1.0)) - run * 0.16 * cos(0.55 * into) + 0.03 * uCamPos.y;
    float back = 2.75 * (1.0 + 0.13 * cos(TERRA_TAU * gSong.bars / 9.0)) * (1.0 - whole) + 2.75 * (1.10 - 0.055 * min(stage, 5.0)) * whole;
    back = (back + run * (0.35 + 0.40 * sin(0.8 * into))) * (0.42 + 0.58 * tall) * (1.0 - 0.18 * uCamDolly) * (k5 < 0.5 ? 1.18 - 0.36 * k5 : 1.26 - 0.52 * k5);
    vec3 fw = -vec3(cos(tilt) * sin(yaw), sin(tilt), cos(tilt) * cos(yaw));
    float roll = 0.07 * sin(TERRA_TAU * gSong.bars / 11.0) + 0.05 * wring;
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    mat3 look = mat3(rt, cross(fw, rt), fw);
    rd = look * rd;
    ro = -fw * back - vec3(0.0, 0.16 * tall, 0.0);
    ro.y = max(ro.y, MN_FLOOR + 0.35);
    growEye(ro);
    float pix = 1.0 / (uCamFocal * uResolution.y * 0.5);

    vec3 sun = normalize(rt * -0.70 + vec3(0.0, 0.50, 0.0) - fw * 0.50);
    vec3 sunCol = vec3(1.12, 1.08, 1.02);
    vec3 ruby = rubyCol();
    vec3 lamp = mix(vec3(1.0, 0.60, 0.30), ruby, 0.25) * (0.80 + 0.38 * min(gKick, 1.0)) * gTerraEmit;

    // ---- behind the moon: the sky with its chart, the far cliffs, the plain ----
    vec3 col = mnSky(rd);
    float floorAt = 1e4;
    vec3 gilt = mix(vec3(1.0, 0.70, 0.36), terraPal(0.08), 0.15);
    if (rd.y >= 0.0) {
        vec2 q = rd.xy / max(-rd.z, 0.25) * (1.0 - 0.25 * uBackLayer);
        q /= mix(0.60, 0.36, clamp(tall - 1.0, 0.0, 1.0));
        col += vec3(0.85, 0.92, 1.0) * terraStars(rd, 0.014) * smoothstep(0.05, 0.3, rd.y);
        // Long clouds, combed by the same soft hand.
        vec2 cl = vec2(rd.x / (0.25 + rd.y), 1.0 / (0.25 + rd.y));
        cl.x += 0.4 * sin(cl.y * 3.0 + gClock * 0.05);
        float veil = terraNoise(vec2(cl.x * 1.1 + gClock * 0.03, cl.y * 3.5) + 40.0) * terraNoise(vec2(cl.x * 2.7, cl.y * 9.0) + 11.0);
        col += mix(vec3(0.50, 0.18, 0.26), vec3(0.09, 0.20, 0.27), smoothstep(0.05, 0.45, rd.y)) * veil * 0.9;
        float w = 2.0 * pix / max(-rd.z, 0.25) / mix(0.60, 0.36, clamp(tall - 1.0, 0.0, 1.0));
        col += gilt * mnChart(q, w) * (0.24 + 0.25 * mid) * smoothstep(0.02, 0.35, rd.y);
        // Cliffs on the horizon, the right side nearer.
        float az = atan(rd.x, -rd.z);
        float rock = 0.030 + 0.085 * smoothstep(0.1, 0.9, az) + 0.035 * smoothstep(-0.2, -1.0, az);
        rock *= 0.55 + 0.9 * terraNoise(vec2(az * 6.0 + 30.0, 2.0)) + 0.25 * terraNoise(vec2(az * 27.0 + 9.0, 5.0));
        float e = rd.y - rock;
        float cliff = smoothstep(pix * 1.5, -pix * 1.5, e);
        vec3 stone = mix(vec3(0.62, 0.27, 0.17), vec3(0.10, 0.09, 0.17), smoothstep(-0.06, 0.0, e) * 0.6 + 0.4 * terraNoise(vec2(az * 60.0, rd.y * 40.0)));
        col = mix(col, stone * 0.75, cliff);
    } else {
        floorAt = (MN_FLOOR - ro.y) / rd.y;
        vec3 p = ro + rd * floorAt;
        float px = floorAt * pix / max(-rd.y, 0.05);
        float r = length(p.xz);
        // Sand, combed in long lines away from the light, with the engraver's pattern under it.
        float n1 = terraNoise(p.xz * 1.3 + 20.0);
        vec3 sand = mix(vec3(0.33, 0.185, 0.135), vec3(0.16, 0.10, 0.135), n1);
        float comb = sin((p.x * 0.55 - p.z * 0.22 + 0.35 * n1) * 42.0) * (1.0 - smoothstep(0.02, 0.07, px));
        sand *= 0.92 + 0.13 * comb;
        float env = clamp(gKick, 0.0, 1.0);
        float ringAt = terraShock(r, env, 4.5, 1.6);
        vec3 ink = mnInlay(p.xz * 0.62, 0.45 + 0.1 * sin(gClock * 0.1));
        float cut = smoothstep(0.020 + px, 0.004, ink.x) * (1.0 - smoothstep(0.02, 0.09, px)) * min(gCarve, 1.5);
        float reach = exp(-r * mix(0.75, 0.38, run));
        // The run-off: gold down the middle toward the eye, wider as the moon lets go.
        float mx = p.x - 0.32 * sin(p.z * 1.15 + 0.6) * smoothstep(0.0, 1.5, p.z) - 0.1 * sin(p.z * 3.1 + gClock * 0.2);
        float wide = (0.16 + 0.55 * run + 0.10 * gMelt) * (0.75 + 0.25 * sin(p.z * 2.3 + 1.0)) + 0.10 * p.z * smoothstep(0.0, 3.0, p.z);
        float pool = mnSmin(abs(mx) - (p.z > -0.2 ? wide : wide - 1.6 * (-0.2 - p.z)), length(p.xz * vec2(1.0, 1.7)) - 0.50 - 0.75 * run - 0.08 * sin(3.0 * atan(p.z, p.x) + gClock * 0.2), 0.5);
        float wet = smoothstep(px, -px, pool) * (1.0 - 0.75 * whole);
        float under = exp(-dot(p.xz, p.xz) * 1.1);
        vec3 c = sand * (0.50 + 0.35 * sunCol * 0.6);
        c *= 1.0 - 0.55 * exp(-dot(p.xz - vec2(0.5, -0.4), p.xz - vec2(0.5, -0.4)) * 0.7);
        c += sand * lamp * under * 1.6 * (1.0 - whole);
        c += (gilt * 0.25 + mnFilm(ink.y * 0.4 + 0.1 * r) * 0.95) * cut * (reach * 0.95 + max(ringAt, 0.0) * 0.65);
        c += mnFilm(ink.y * 0.4 + 0.1 * r + 0.35) * reach * 0.13 * min(gCarve, 1.5);
        // The blank fields between the lines are inlaid with turquoise.
        c += mnFilm(0.78 + 0.06 * r) * (1.0 - cut / max(min(gCarve, 1.5), 0.01)) * reach * 0.42 * min(gCarve, 1.0);
        c *= 1.0 + 0.28 * ringAt;
        c = mix(c, c * 0.4, smoothstep(0.06 + px, 0.0, abs(pool)) * 0.6);
        if (wet > 0.0) {
            float fine = 1.0 - smoothstep(0.02, 0.12, px);
            float rip = (sin(r * 22.0 - gClock * 4.0) * (0.30 + ringAt * 0.8) + sin(p.z * 13.0 + p.x * 7.0 + 2.0 * n1 + gClock * 1.7) * 0.45) * fine;
            vec3 nn = normalize(vec3(rip * 0.022, 1.0, rip * 0.030));
            nn.xz += 0.35 * normalize(vec2(mx, 0.02)).x * vec2(1.0, 0.0) * smoothstep(-0.10, 0.0, pool);
            vec3 rf = reflect(rd, normalize(nn));
            vec3 g = mnGlimpse(p, normalize(rf), lamp);
            // Molten: it mirrors, and has a heat and an oil of its own.
            float flow = terraNoise(vec2(mx * 5.0 + rip * 0.3, p.z * 1.6 - gClock * 0.55) + 60.0);
            g = g * mix(vec3(1.0), gilt, 0.45) * 1.1 + gilt * mix(0.14, 0.60, flow * flow) + mnFilm(0.8 * flow + 0.12 * p.z + 0.03 * gClock) * (0.12 + 0.14 * gFilm);
            g += gilt * pow(max(dot(normalize(rf), sun), 0.0), 50.0) + gilt * smoothstep(-0.05, 0.0, pool) * 0.35;
            c = mix(c, g, wet);
        }
        col = mix(col, c, exp(-floorAt * 0.055 / gTerraReach));
    }

    // ---- the great spring, let go: one blue ribbon wound round everything ----
    float ribAt = 1e4;
    vec4 rib = vec4(0.0);
    if (run > 0.01) {
        float bend = 0.10;
        float z0 = -0.75;
        float t = 0.0;
        vec3 p = ro;
        for (int i = 0; i < 3; i++) {
            float r2 = dot(p.xy, p.xy);
            t = (z0 + bend * min(r2, 9.0) - ro.z) / min(rd.z, -0.05);
            p = ro + rd * t;
        }
        float r = length(p.xy);
        float a = atan(p.y, p.x) / TERRA_TAU;
        float pitch = 0.62;
        float turns = r / pitch - a + 0.35 * tick / 6.0 - 1.2 * run;
        float lane = (fract(turns) - 0.5) * pitch;
        float id = floor(turns) + a;
        float wave = sndWave(fract(a + 0.5)) * uSoundDrive * 0.10 * min(pulse, 1.5) * smoothstep(0.0, 0.15, 0.5 - abs(a));
        float width = (0.085 + 0.03 * sin(r * 3.0 - gClock)) * smoothstep(0.0, 0.5, run);
        float d = abs(lane + wave) - width;
        float w = pix * t * 1.5;
        float in1 = smoothstep(w, -w, d) * smoothstep(0.95, 1.10, r) * smoothstep(1.0 + 2.6 * run, 0.7 + 2.6 * run, r);
        if (t > 0.0 && in1 > 0.0) {
            float u = (lane + wave) / width;
            vec3 steel = mix(vec3(0.08, 0.20, 0.70), mnFilm(0.55 + 0.25 * u + 0.12 * r + 0.1 * gFilm), 0.35 + 0.2 * gFilm);
            float sheen = pow(0.5 + 0.5 * cos(TERRA_TAU * 2.0 * a + 1.0 + u * 0.9), 6.0);
            vec3 c = steel * (0.35 + 0.35 * (1.0 - u * u)) + vec3(0.9, 0.95, 1.0) * sheen * 0.45;
            c += gilt * smoothstep(0.80, 0.90, abs(u)) * 0.5;
            c += lamp * 0.25 / (0.4 + r * r) * (1.0 + 2.0 * gKick);
            rib = vec4(c, in1);
            ribAt = t;
        }
    }
    if (ribAt < floorAt) col = mix(col, rib.rgb, rib.a);

    // ---- the moon ----
    float moonAt = 1e4;
    float b0 = dot(ro, rd);
    float c0 = dot(ro, ro) - b0 * b0;
    float R = 1.34 * gSwell + 0.25 * gMelt + 0.55 * gCrown;
    if (c0 < R * R) {
        float root = sqrt(R * R - c0);
        float t = max(-b0 - root, 0.02);
        float end = min(-b0 + root, floorAt);
        float near = 1e3;
        float limit = clamp(uSteps, 40.0, 130.0);
        // One loop walks to the surface, then reads round the place for the slope (0..3), the occlusion (4, 5) and
        // what was hit (6): the field is pasted into the program once.
        int look = -1;
        float steps = 0.0;
        vec3 p = ro;
        vec3 n = vec3(0.0);
        float ao = 0.0;
        for (int i = 0; i < 138; i++) {
            float px = pix * t;
            vec3 s = 0.5773 * (2.0 * vec3(float(((look + 3) >> 1) & 1), float((look >> 1) & 1), float(look & 1)) - 1.0);
            float h = look == 4 ? 0.05 : 0.17;
            float f = map(look < 0 ? ro + rd * t : (look < 4 ? p + s * max(px * 1.1, 0.0006) : (look < 6 ? p + n * h : p)));
            if (look < 0) {
                near = min(near, f / px);
                steps += 1.0;
                if (f < px * 0.6 || (steps > limit && f < 0.02)) {
                    p = ro + rd * t;
                    look = 0;
                    continue;
                }
                t += f * 0.70;
                if (steps > limit || t > end) break;
            } else {
                if (look < 4) n += s * f;
                else if (look < 6) ao += 0.5 * clamp(f / h, 0.0, 1.0);
                if (look == 3) n = normalize(n);
                look++;
                if (look > 6) break;
            }
        }
        if (look > 6) {
            float px = pix * t;
            moonAt = t;
            float id = gId;
            vec3 trap = gTrap;
            vec2 loc = gLocal;
            float edge = gEdge;
            vec3 s = mnSoft(p) / gSwell;
            ao = 0.10 + 0.90 * ao;

            // ---- what it is made of ----
            vec3 mat = vec3(0.5);
            float metal = 1.0;
            float gloss = 40.0;
            vec3 glow = vec3(0.0);
            float sl = length(s);
            float rich = clamp(gFilm, 0.0, 1.0);
            float oil = clamp(gFilm - 1.0, 0.0, 1.0);
            vec3 rose = mix(vec3(0.92, 0.94, 1.0), mix(vec3(1.0, 0.52, 0.36), terraPal(0.0), 0.15), 0.25 + 0.75 * rich);
            vec3 gold = mix(vec3(0.92, 0.94, 1.0), mix(vec3(1.0, 0.70, 0.30), terraPal(0.08), 0.12), 0.25 + 0.75 * rich);
            vec2 at = id > 1.5 && id < 6.5 ? loc * 3.2 : (id > 8.5 ? s.xy * 3.4 : (id < 0.5 ? s.xy * sqrt(1.0 / (1.05 + s.z / max(sl, 0.1))) * 1.35 : vec2(s.x + s.z, s.y) * 1.7));
            float per = id > 1.5 && id < 6.5 ? 3.2 : (id > 8.5 ? 3.4 : (id < 0.5 ? 1.35 : 1.7));
            vec3 ink = mnInlay(at, 0.30 + 0.17 * id + 0.12 * sin(gClock * 0.15 + id) + (id < 0.5 ? 0.16 * gStage : 0.0));
            float cutW = px * per;
            float cut = smoothstep(0.030 + cutW, 0.008, ink.x) * (1.0 - smoothstep(0.06, 0.20, cutW)) * clamp(gCarve, 0.0, 1.6);
            vec3 enamel = mnFilm(0.42 + 0.16 * ink.y + 0.09 * id + gTerraTone + 0.02 * gClock);
            if (id < 0.5) {
                bool inside = dot(n, s) < 0.0 && sl < 1.0;
                vec4 cr = mnCraters(normalize(s) * 2.3, px * 2.3);
                float seas = 0.6 * terraNoise(s.xy * 1.9 + 20.0) + 0.4 * terraNoise(s.yz * 3.3 + 50.0);
                mat = mix(vec3(0.88, 0.84, 0.76), vec3(0.42, 0.43, 0.50), smoothstep(0.42, 0.66, seas)) * (0.85 + 0.5 * cr.w);
                metal = 0.0;
                gloss = 14.0;
                float lip = exp(-abs(edge + 0.02) * 16.0);
                if (inside) {
                    // Mother of pearl.
                    mat = mix(vec3(0.85, 0.80, 0.82), mnFilm(0.9 * abs(dot(n, rd)) + 0.5 * s.y + 0.1 * ink.y), 0.40);
                    metal = 0.25;
                    gloss = 60.0;
                } else {
                    n = normalize(n - cr.xyz * 0.55 * (1.0 - lip));
                    // Seams of gold, where it has cracked before; in a build the light stands behind them.
                    vec2 sv = s.xy * 2.6 + s.z * 1.7 + 0.35 * sin(s.yz * 6.0 + 1.3 * sin(s.xy * 9.0));
                    float seam = abs(terraNoise(sv + 8.0) - 0.5) + 0.35 * abs(terraNoise(s.yz * 7.3 + 3.0) - 0.5);
                    float vein = smoothstep(0.030 + px, 0.010, seam);
                    mat = mix(mat, gold, vein * 0.8);
                    float lantern = whole * smoothstep(-0.2, 0.7, dot(n, -rd));
                    glow += lamp * lantern * mix(1.0, 0.10, mnShade(s.xy)) * (0.44 + 0.10 * gKick) * mix(vec3(1.0), mat, 0.5);
                    mat *= 1.0 - 0.45 * whole;
                    // And the engraver goes over it from the foot upwards, in light.
                    float up = smoothstep(-0.15, 0.10, 2.5 * gEngrave - 1.25 - s.y + 0.25 * ink.x);
                    glow += (mnFilm(0.35 * ink.y + 0.4 * s.y + 0.05 * gClock + 0.22 * gStage) * 0.9 + lamp * 0.2) * smoothstep(0.013 + cutW, 0.003, ink.x) * (1.0 - smoothstep(0.08, 0.25, cutW)) * up * whole * (0.55 + 0.16 * gKick);
                    glow += lamp * (vein * 1.5 + exp(-seam * 22.0) * 0.5) * whole * (0.6 + 0.5 * gKick);
                }
                // The lip runs like warm silver, and takes every colour.
                vec3 molten = mix(vec3(0.95, 0.90, 0.86), mnFilm(0.6 * dot(n, vec3(0.5, 0.8, 0.3)) + 0.3 * s.x + 0.05 * gClock), 0.25 + 0.30 * gFilm);
                mat = mix(mat, molten, lip);
                metal = mix(metal, 0.85, lip);
                gloss = mix(gloss, 70.0, lip);
            } else if (id < 1.5) {
                // The folds: gold where they stand out, enamel in the wells, and a red lamp in the smallest rooms.
                vec3 e1 = mnFilm(0.55 + 0.16 * trap.y + 1.15 * sl + 0.06 * ph + gTerraTone);
                mat = mix(gold, e1 * 1.15, mix(0.72, 1.0, smoothstep(0.05, 0.5, trap.x)) * (0.25 + 0.75 * rich));
                mat = mix(mat, vec3(0.02, 0.30, 0.36), smoothstep(0.9, 0.2, trap.z) * 0.75 * rich);
                mat = mix(mat, mix(gold, enamel, 0.5) * 1.4, 0.45 * cut);
                metal = 0.38;
                // The house is lit from its own middle.
                glow += mat * (lamp + 0.8) * (0.30 + 0.25 * run) * exp(-sl * 0.9);
                // Every ring of the house has its own band.
                float band = sndSpectrum(0.10 + 0.75 * clamp(sl, 0.0, 1.2) / 1.2);
                glow += mix(ruby, e1, 0.70) * smoothstep(0.45, 0.05, trap.x) * (0.25 + 1.2 * band * min(gDrive, 1.3));
            } else if (id < 6.5) {
                float k = id - 2.0;
                mat = k < 0.5 ? rose : (k < 1.5 ? gold : (k < 2.5 ? vec3(0.72, 0.80, 0.95) : (k < 3.5 ? gold : mix(gold, vec3(0.10, 0.42, 0.44), 0.6 * rich))));
                float lr = length(loc) / gWheel[int(k + 0.5)].w;
                // Turned circles, then the cut pattern filled with enamel.
                float grain2 = sin(length(loc) * 520.0) * (1.0 - smoothstep(0.002, 0.006, px));
                mat *= 0.93 + 0.09 * grain2;
                mat = mix(mat, enamel, cut * 0.8 * (0.3 + 0.7 * rich) * smoothstep(1.0, 0.94, lr));
                mat = mix(mat, mnFilm(1.2 * lr + 0.5 * dot(n, rd) + 0.2 * k), oil * 0.7);
                gloss = 50.0;
            } else if (id < 7.5) {
                mat = mix(vec3(0.10, 0.24, 0.95), mnFilm(3.0 * sl + 0.3 * gFilm), 0.25 + 0.35 * oil);
                glow += mat * 0.12;
            } else if (id < 8.5) {
                mat = ruby;
                metal = 0.2;
                gloss = 120.0;
                float f = max(dot(n, -rd), 0.0);
                glow += ruby * (0.35 + 0.9 * f * f) * (0.7 + 1.1 * gKick) + vec3(1.0, 0.6, 0.4) * pow(f, 6.0) * (0.3 + gKick);
            } else if (id < 9.5) {
                // Twelve enamel hours, one to a note, set in gold.
                float turn = fract(0.25 - atan(s.y, s.x) / TERRA_TAU + 1.0 / 24.0) * 12.0;
                float hour = floor(turn);
                vec2 c = vec2((fract(turn) - 0.5) / 12.0 * TERRA_TAU * 0.80, length(s.xy) - 0.80);
                float w = px * 1.2;
                float cart = length(vec2(c.x * 0.40, c.y)) - 0.040;
                float note = clamp(sndChroma(hour) * gDrive, 0.0, 1.0);
                note *= note;
                vec3 blue = mix(vec3(0.02, 0.24, 0.32), vec3(0.03, 0.08, 0.30), 0.5 + 0.5 * sin(hour * 2.4));
                blue = mix(blue, enamel, 0.35 * cut + 0.15 * gFilm);
                vec3 lit = mix(terraPal(hour / 12.0), vec3(1.0, 0.75, 0.45), 0.35);
                mat = mix(blue, gold, smoothstep(w, -w, abs(cart) - 0.005));
                float tickM = abs(fract(turn * 5.0) - 0.5) / 60.0 * TERRA_TAU * 0.8;
                mat = mix(mat, gold, smoothstep(w, -w, tickM - 0.003) * step(0.034, abs(c.y)) * step(0.0, cart));
                mat = mix(mat, gold, smoothstep(w, -w, 0.052 - abs(c.y)));
                metal = 0.35;
                glow += lit * smoothstep(w, -w, cart) * note * 1.5;
                gloss = 90.0;
            } else {
                mat = vec3(0.86, 0.90, 1.0);
                mat = mix(mat, enamel, 0.25 * gFilm);
            }

            // Oil on everything, its colour turning with the slope.
            float slope = dot(n, rd);
            if (id < 7.5 || id > 8.5) mat = mix(mat, mnFilm(1.6 * slope * slope + 0.9 * sl + 0.1 * id + 0.05 * gClock) * 1.2, oil * 0.85);
            metal = mix(metal, 0.8, oil);

            // ---- light ----
            vec3 rf = reflect(rd, n);
            float dif = max(dot(n, sun), 0.0);
            vec3 to = gWheel[3].xyz * gSwell + vec3(0.0, 0.0, 0.28) - p;
            float l2 = dot(to, to);
            float li = (0.25 + 0.75 * max(dot(n, to / sqrt(l2)), 0.0)) / (0.30 + 2.6 * l2) * (1.0 - 0.5 * whole);
            float fr = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 4.0);
            vec3 c = mat * (sunCol * dif * 0.95 + lamp * li * 1.5 + vec3(0.09, 0.12, 0.19) * (0.6 + 0.4 * n.y) + vec3(0.30, 0.12, 0.07) * max(-n.y, 0.0) * 0.6) * ao * (1.0 - 0.55 * metal);
            vec3 env = mnSky(vec3(rf.x, abs(rf.y), rf.z));
            // Two long windows of light, so turned metal has something to flash with.
            env += vec3(0.9, 0.95, 1.0) * smoothstep(0.10, 0.0, abs(dot(rf, normalize(sun + vec3(0.3, 0.0, 0.0))) - 0.72)) * 0.8;
            c += (mat * metal * 1.35 + vec3(0.35 * fr) * (1.0 - metal)) * env * ao;
            c += mix(vec3(1.0), mat, metal * 0.7) * pow(max(dot(rf, sun), 0.0), gloss) * ao * (0.25 + 0.9 * metal) * (1.0 + 1.5 * hat);
            c += glow;
            // The deep of the case is dusky.
            col = mix(c, vec3(0.05, 0.02, 0.05), 0.25 * smoothstep(0.1, -0.9, s.z) * step(0.5, id));
        } else {
            col += lamp * 0.10 * exp(-near * 0.02 / max(pix * 200.0, 0.2)) * (0.4 + 0.6 * run);
        }
        if (ribAt < t && ribAt < floorAt && look <= 6) col = mix(col, rib.rgb, rib.a);
    }

    // What melts comes off in one thread of gold, swelling into drops on its way to the pool.
    {
        float tz = -(ro.x * rd.x + ro.z * rd.z) / max(dot(rd.xz, rd.xz), 1e-4);
        vec3 p = ro + rd * tz;
        float top = -0.98;
        if (tz > 0.0 && p.y < top && p.y > MN_FLOOR && whole < 0.95) {
            float fall = p.y * 5.0 + gClock * 2.2 + 1.2 * gKick;
            float bead = pow(0.5 + 0.5 * sin(fall + 0.6 * sin(fall * 0.37)), 6.0);
            float wide = (0.012 + 0.034 * bead + 0.06 * run * (1.0 + 0.3 * sin(p.y * 9.0 + gClock * 3.0)) + 0.16 * exp((p.y - top) * 7.0) + 0.09 * exp((MN_FLOOR - p.y) * 24.0)) * (1.0 - whole);
            float x = dot(p.xz, normalize(vec2(-rd.z, rd.x))) + 0.012 * sin(p.y * 7.0 + gClock);
            float u = clamp(x / wide, -1.0, 1.0);
            float in1 = smoothstep(pix * tz, -pix * tz, abs(x) - wide) * step(tz, moonAt);
            in1 *= smoothstep(top, top - 0.07, p.y);
            vec3 n = normalize(vec3(-rd.z * u, 0.25 * cos(fall) * bead, rd.x * u) - rd * sqrt(1.0 - u * u + 0.01));
            vec3 rf = reflect(rd, n);
            vec3 c = gilt * (0.25 + mnSky(vec3(rf.x, abs(rf.y), rf.z)) * 1.5) + vec3(1.0, 0.9, 0.7) * pow(max(dot(rf, sun), 0.0), 30.0) + ruby * 0.20 * gKick;
            c += mnFilm(0.6 * u + p.y) * 0.12;
            col = mix(col, c, in1);
        }
    }

    // ---- close by: an old tree, which is a branch of branches of branches ----
    {
        float asp = uResolution.x / uResolution.y;
        vec2 q = (vUv * 2.0 - 1.0) * vec2(asp, 1.0);
        float size = mix(0.62, 0.40, clamp(1.4 - asp, 0.0, 1.0)) * (1.0 + 0.35 * uFrontLayer);
        q = (q - vec2(-asp - 0.02, -1.04)) / size;
        q.x -= 0.10 * uCamPos.x * 0.3 - 0.10 * yaw;
        float w = 2.0 / (uResolution.y * size);
        float d = 1e3;
        float sc = 1.0;
        float bud = 1e3;
        if (q.x < 2.2 && q.y < 2.4) {
            for (int i = 0; i < 8; i++) {
                float k = float(i);
                float len = 0.62;
                q.x += 0.07 * sin(q.y * 4.0 + k * 2.1) + 0.02 * gMelt * sin(q.y * 7.0 - gClock * 0.8 + k);
                float y = clamp(q.y, 0.0, len);
                float limb = length(vec2(q.x, q.y - y)) - 0.075 * (1.0 - 0.45 * y / len);
                d = min(d, limb * sc);
                q.y -= len;
                float lean = -0.16 + 0.06 * sin(gClock * 0.5 + k * 1.3) + 0.05 * gKick;
                q = mat2(cos(lean), -sin(lean), sin(lean), cos(lean)) * q;
                q.x = abs(q.x) - 0.01;
                float a = 0.52 + 0.07 * sin(k * 2.7);
                q = mat2(cos(a), sin(a), -sin(a), cos(a)) * q;
                q *= 1.38;
                sc /= 1.38;
                if (i > 3) bud = min(bud, (length(q - vec2(0.0, 0.25)) - 0.10) * sc);
            }
            float in1 = smoothstep(w, -w, d);
            float rim = smoothstep(-0.022, 0.0, d);
            vec3 bark = vec3(0.020, 0.014, 0.030) + rim * rim * mix(vec3(0.30, 0.16, 0.12), lamp * 0.35, 0.5);
            col = mix(col, bark, in1);
            vec3 lit = mix(ruby, gilt, 0.4) * (0.5 + 1.0 * mid + 0.8 * hat);
            col += lit * (exp(-max(bud, 0.0) * 60.0) * 0.20 + smoothstep(w, -w, bud) * 0.7);
        }
    }

    // The ruby's own light in the air.
    vec3 heart = gWheel[3].xyz * gSwell - ro;
    float ht = dot(heart, rd);
    float hd = max(dot(heart, heart) - ht * ht, 0.0);
    col += lamp * (exp(-hd * 9.0) * 0.16 + 0.035 / (0.12 + hd * 1.6)) * (1.0 - 0.75 * whole) * (0.6 + 0.4 * min(gKick, 1.0));
    // Dust in the light, and it glitters on the hats.
    col += vec3(1.0, 0.92, 0.8) * terraMotes(uv, gClock * 0.4, vec2(0.02, 0.05), 0.04) * (0.10 + 0.9 * hat) * 0.55;

    // Life: a moon blown like a bubble.
    if (uLife > 0.0) {
        for (int k = 0; k < 3; k++) {
            if (!growBorn(k)) continue;
            vec3 at = ro + look * (uBirths[2 * k].xyz * 0.6 + vec3(0.0, 0.0, 1.9));
            float s = terraSphere(ro, rd, at, 0.42 * growBirthScale(uBirths[2 * k], uBirths[2 * k + 1]));
            if (s > 0.0) {
                vec3 m = normalize(ro + rd * s - at);
                float f = pow(1.0 - abs(dot(m, rd)), 2.0);
                col = mix(col, mnFilm(1.4 * f + 0.3 * m.y), 0.10 + 0.55 * f);
            }
        }
    }

    col *= 0.90 + 0.14 * clamp(SND_INTENSITY * uSoundDrive, 0.0, 1.5);
    col *= 0.76 + 0.24 * (1.0 - smoothstep(0.6, 2.2, length(uv)));
    col = 1.0 - exp(-col * 1.5);
    fragColor = vec4(grade(col), 1.0);
}
