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

// Prism Nest: one jewel of glass from the fourth dimension, chamber within chamber, that turns itself inside out.
//
// Fractal family: the regular solids of four dimensions. Four mirrors on the hypersphere fold space into one small
// cell; a corner set in that cell is seen again in every mirror, and the bars that join it to its images are the edges of
// the 5-cell, the tesseract, the 16-cell, the 24-cell or the 120-cell. The fourth mirror is at the same time every wall
// between two chambers, so a film stretched there closes them. Laid out in space by stereographic projection the inner
// chambers are small and their bars thin, the outer ones sweep past the eye in great arcs. In every chamber hangs the
// whole solid again, and in each of that one's chambers again.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the bars fill, the chambers glow
//   kick       a shell of light runs from the innermost chamber out through the others and into the dark
//   snare      the corners flash
//   mids       the turning in the fourth dimension leans over; the films thin and their colours run
//   notes      each kind of chamber has a note of its own and lights with it
//   hats       the bright edges of the glass glint
//   build      a solid to a bar: 5-cell or tesseract, 16-cell, 24-cell, each richer than the last
//   drop       the 120-cell: we fall through its chambers, in each of them the chamber itself again and again
//   section    the jewel changes, and the hues
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Pulse        how far the bars fill and the shells of light shine
//   TEXTURE  Films        open bars .. a film across every wall
//   FLOW     Turning      a jewel that stands .. one that keeps turning inside out
//   TONE     Glass        clear glass .. deep coloured glass; turns the hues
//   BUILD    Cut          opens the walls apart .. the plain solid .. cuts its corners off
//   SPACE    Nearness     the whole jewel from outside .. inside its outer chambers
//
// Formula goes on to the next solid, Morph cuts the corners, Warp and Turbulence bend the bars, Spawn sends beads of
// light along them, Fractal cuts them with rings, Front layer the thickness of the glass, Back layer the scale of the
// dark behind, Shadow the darkness of the cores, Escape colour how far the chambers' hues lie apart.
//
// Written from scratch after H. S. M. Coxeter's account of the mirrors; no code was taken from any published shader.

#define PN_TAU 6.2831853
#define PN_STEPS 120
#define PN_FOLDS 14
#define PN_WALLS 14

vec3 gInk[12];
// The inks asked for by one fixed name, looked up once: a place in an array is dear to read at every step.
vec3 gInk10, gInk15, gInk30, gInk36, gInk64, gInk66;
// The mirrors by their angles, and the corner. A chamber's centre is always at w = 1.
vec4 gM1;
vec4 gM2;
vec4 gM3;
vec4 gV;
vec4 gF;          // the middle of a wall
mat4 gE;          // the bars' directions, square to their corner
float gRod;
float gShare;     // one solid thins to threads, and the next thickens out of them
mat4 gSpin;
float gThick;
float gCorner;
float gRings;
float gBend;
float gT;
vec3 gEye;
float gClear;
// what map() met
float gWall;      // to the nearest wall between two chambers
float gAlong;
float gKind;
float gLevel;     // which of the nested solids
float gSize;      // the bar's half width where it was met
vec2 gHeart;      // the light in the nested solids, the first and the second, each to its own size
// The nest: in every chamber the solid again, smaller, and again in each of that one's chambers.
float gNest;      // the scale of the solid within a chamber
float gReach;     // and how far its corners stand out
float gPix;       // a pixel's width where map() is asked
float gFade;      // a solid too fine for the pixels goes over into clear, and is gone before it breaks into dots
bool gCage;       // in the drop: in every chamber hangs not the whole solid but the chamber itself, smaller, and in it again
vec4 gMark;       // a direction fixed in the solid: how each chamber lies to it tells the chambers apart
float gDeeper;    // how much of the nest there is

vec3 pnInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile, and to draw.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    // Past the last comes the first again.
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** v folded into the cell of the mirrors, and as many as `carry` more carried through the same mirrors. Each mirror leans
 * over two of the four ways only, so that a turn in it is a turn in a plane. */
vec4 pnFold(vec4 v, inout mat2x4 both, int carry) {
    vec2 m1 = gM1.xy, m2 = gM2.yz, m3 = gM3.zw;
    vec4 a = both[0], b = both[1];
    for (int i = 0; i < PN_FOLDS; i++) {
        float t0 = min(v.x, 0.0);
        v.x = abs(v.x);
        float t1 = min(dot(v.xy, m1), 0.0);
        v.xy -= 2.0 * t1 * m1;
        float t2 = min(dot(v.yz, m2), 0.0);
        v.yz -= 2.0 * t2 * m2;
        float t3 = min(dot(v.zw, m3), 0.0);
        v.zw -= 2.0 * t3 * m3;
        if (carry > 0) {
            mat4x2 r = mat4x2(a.x, b.x, a.y, b.y, a.z, b.z, a.w, b.w);
            vec4 on = 2.0 * vec4(lessThan(vec4(t0, t1, t2, t3), vec4(0.0)));
            vec2 x = r[0] - on.x * r[0], s = on.y * (x * m1.x + r[1] * m1.y);
            vec2 y = r[1] - s * m1.y;
            x -= s * m1.x;
            s = on.z * (y * m2.x + r[2] * m2.y);
            y -= s * m2.x;
            vec2 z = r[2] - s * m2.y;
            s = on.w * (z * m3.x + r[3] * m3.y);
            z -= s * m3.x;
            vec2 w = r[3] - s * m3.y;
            a = vec4(x.x, y.x, z.x, w.x);
            b = vec4(x.y, y.y, z.y, w.y);
        }
        // The first mirror's turn undoes nothing, so with the other three still it lies in the cell.
        if (t1 + t2 + t3 > -1e-6) break;
    }
    both = mat2x4(a, b);
    return v;
}

/** From a folded point to the bars that run from the corner, along great circles, square into the four mirrors; none
 * through the fourth, out of the chamber, where `beyond` is nought. */
vec3 pnBars(vec4 v, float beyond) {
    float a = dot(v, gV);
    vec4 q = min(v * gE, 0.0) * vec4(1.0, 1.0, 1.0, beyond);
    float m = min(min(q.x, q.y), min(q.z, q.w));
    // The corner and the bar's way are square to each other, so what is left of v beside them follows from its length.
    float which = m == q.x ? 0.0 : (m == q.y ? 1.0 : (m == q.z ? 2.0 : 3.0));
    return vec3(sqrt(max(dot(v, v) - a * a - m * m, 0.0)) + (a < 0.0 ? 1.0 : 0.0), which, -m);
}

/** exp(-x) for x from nought up, within a hundredth, for a fraction of the price: the map asks for it at every step. */
float pnFall(float x) {
    x = 1.0 + 0.125 * x * (1.0 + x * (0.0625 + 0.0026 * x));
    x *= x; x *= x;
    return 1.0 / (x * x);
}

vec3 pnBent(vec3 p) { 
    // A sine of two parabolas is near enough for a bend this slight.
    vec3 x = fract((1.7 * p.yzx + vec3(0.0, 2.0, 4.0) + 0.4 * gT) / PN_TAU + 0.5) - 0.5;
    x *= 8.0 - 16.0 * abs(x);
    return p + gBend * x * (0.775 + 0.225 * abs(x));
}

float map(vec3 p) {
    vec3 q = pnBent(p);
    float r2 = dot(q, q);
    // Onto the hypersphere, and round in it.
    vec4 h = gSpin * (vec4(2.0 * q, r2 - 1.0) / (1.0 + r2));
    float wide = 0.5 * (1.0 + r2);
    float d = 9.0;
    // Glass thins where it would come against the eye.
    float room = smoothstep(0.02, gClear, length(p - gEye));
    // No two of its parts are alike: glass is thicker to one side of the hypersphere, and each chamber's nest has a size
    // of its own, so that no mirror of the solid is a mirror of the picture.
    float uneven = 1.0 + 0.38 * dot(h, gMark);
    float nest = gNest;
    float f = wide;
    float grow = 1.0;
    float whole = 1.0;
    vec4 met = vec4(0.0);
    float metFade = 1.0;
    vec2 heart2 = vec2(0.0);
    float fade = 1.0;
    for (int level = 0; level < 3; level++) {
        // Where the far pole goes tells how great the chamber is, the same all through it.
        mat2x4 pole = mat2x4(level == 0 ? gSpin[3] : vec4(0.0, 0.0, 0.0, 1.0), gMark);
        vec4 v = gCage && level > 0 ? h : pnFold(h, pole, 2 - level);
        vec3 b = pnBars(v, gCage && level > 0 ? 0.0 : 1.0);
        // A bar is thickest at its corners, and drawn out thin between them.
        float rod = gRod * gThick * gShare * room * uneven * (0.42 + 0.58 * pnFall(b.z / (gRod * 4.5)));
        if (level > 0) {
            // Thin in the great outer chambers, where it stands about the eye.
            rod *= 0.9 * gDeeper * grow;
        }
        if (gRings > 0.0) rod *= 1.0 + gRings * cos(b.z / gRod * 2.6);
        float near_ = min(b.x - rod, length(v - gV) - rod * gCorner) * f;
        if (near_ < d) {
            d = near_;
            met = vec4(b.y, b.z / gRod, float(level), rod * f); metFade = fade;
        }
        if (level == 0) gWall = dot(v, gM3) * wide;
        if (level == 2 || gDeeper < 0.02) break;
        // Into the chamber: its middle is where the next solid stands, seen from its far pole so that it is whole.
        float c = v.w;
        if (c < 0.1 || (!gCage && level == 1 && h.w > c - 1e-4)) break;
        if (level == 0) nest = gNest * (0.76 + 0.24 * sin(11.0 * pole[1].w + 1.0));
        if (gCage) nest = gNest * (0.86 + 0.14 * sin(11.0 * pole[1].w * float(1 - level) + 1.0 + 0.9 * gT + 2.0 * float(level)));
        vec3 l = v.xyz / (c * nest);
        float l2 = dot(l, l);
        f *= c * c * nest;
        whole /= max(1.0 - pole[0].w, 1e-3);
        if (level == 0) grow = mix(0.34, 1.0, smoothstep(2.4, 1.0, whole));
        whole *= nest;
        // Nothing finer than a few pixels.
        float fine = gRod * whole * grow / gPix;
        fade = smoothstep(2.0, 3.6, fine);
        if (fine < 2.0) {
            // The chamber next door may hold one all the same.
            if (level == 0) d = min(d, gWall + 0.05 * wide);
            break;
        }
        float out_ = sqrt(l2) - 1.34 * gReach;
        float heart = gDeeper * grow * pnFall(2.2 * l2 / (gReach * gReach)) / max(f, 1e-3);
        heart2 = level == 0 ? vec2(heart, 0.0) : vec2(heart2.x, heart);
        if (gCage) { h = vec4(l, 1.0) / sqrt(1.0 + l2); continue; }
        if (out_ > 0.0) { d = min(d, (out_ + 0.08) * f); break; }
        h = vec4(2.0 * l, l2 - 1.0) / (1.0 + l2);
        f *= 0.5 * (1.0 + l2);
    }
    gKind = met.x; gAlong = met.y; gLevel = met.z; gSize = met.w; gFade = metFade; gHeart = heart2;
    return d;
}

/** The dark behind it all: slow veils of colour, broad and soft. */
vec3 pnDeep(vec3 d, float ring) {
    vec3 w = d * 1.3 * (1.0 - 0.45 * uBackLayer);
    for (int i = 0; i < 3; i++) w += (0.45 + gBend) * sin(w.yzx * (1.3 + 0.25 * float(i)) + vec3(0.0, 2.1, 4.2) + vec3(0.21, -0.17, 0.13) * gT);
    float a = 0.5 + 0.5 * sin(1.6 * w.x + 0.9 * w.y);
    float b = 0.5 + 0.5 * sin(1.3 * w.z - 1.1 * w.y + 1.0);
    vec3 c = pnInk(0.08 + 0.22 * b) * (0.045 + 0.17 * a * a * a) + gInk64 * 0.13 * b * b * b * b * (1.0 - a);
    return c * (1.0 + 2.2 * ring);
}

/** What light the bars gather and throw on the dark: the solid's own shadow, bright and out of focus, from two lamps. */
vec3 pnCaustic(vec3 d) {
    vec3 c = vec3(0.0);
    for (int i = 0; i < 2; i++) {
        vec3 q = 2.1 * (d + 0.13 * sin(1.7 * d.yzx + 0.2 * gT));
        if (i == 1) q = -0.6 * q.yzx;
        float r2 = dot(q, q);
        mat2x4 no = mat2x4(0.0);
        float e = pnBars(pnFold(gSpin * (vec4(2.0 * q, r2 - 1.0) / (1.0 + r2)), no, 0), 1.0).x;
        c += i == 0 ? gInk66 * (0.10 * exp(-9.0 * e) + 0.30 * exp(-320.0 * (e - 0.10) * (e - 0.10))) : gInk30 * 0.32 * exp(-7.0 * e);
    }
    return c;
}

/** What the glass is lit by: the dark, two soft lamps and a long window. */
vec3 pnLight(vec3 d, float soft) {
    float a = max(dot(d, vec3(0.51709, 0.77563, -0.36196)), 0.0);
    float e = max(dot(d, vec3(-0.84327, -0.10541, 0.52705)), 0.0);
    float y = d.y - 0.25 * d.x + 0.12;
    return vec3(1.0, 0.97, 0.93) * (1.1 * mix(1.0, 0.35, soft) * smoothstep(0.90 - 0.4 * soft, 0.95, a) + 0.22 * a * a * a) + gInk64 * (0.9 * mix(1.0, 0.35, soft) * smoothstep(0.90 - 0.4 * soft, 0.96, e) + 0.25 * e * e * e) + gInk15 * 0.45 * exp(-60.0 * y * y);
}

/** The mirrors of the family {p,q,r}, given as the halves of their angles' turns, and a corner by its distances from them. */
void pnSet(vec3 pqr, vec4 at) {
    vec3 c = cos(0.5 * PN_TAU / pqr);
    vec2 a = vec2(-c.x, sqrt(1.0 - c.x * c.x));
    vec2 b = vec2(-c.y / a.y, 0.0);
    b.y = sqrt(max(1.0 - b.x * b.x, 1e-4));
    vec2 e = vec2(-c.z / b.y, 0.0);
    e.y = sqrt(max(1.0 - e.x * e.x, 1e-4));
    gM1 = vec4(a, 0.0, 0.0);
    gM2 = vec4(0.0, b, 0.0);
    gM3 = vec4(0.0, 0.0, e);
    for (int i = 0; i < 2; i++) {
        vec4 m = i == 0 ? at : vec4(0.0, 0.0, 1.0, 0.0);
        vec4 v;
        v.x = m.x;
        v.y = (m.y - a.x * v.x) / a.y;
        v.z = (m.z - b.x * v.y) / b.y;
        v.w = (m.w - e.x * v.z) / e.y;
        v = normalize(v);
        if (i == 1) { gF = v; continue; }
        gV = v;
        for (int j = 0; j < 4; j++) {
            vec4 n = j == 0 ? vec4(1.0, 0.0, 0.0, 0.0) : (j == 1 ? gM1 : (j == 2 ? gM2 : gM3));
            gE[j] = normalize(n - v * dot(n, v));
        }
    }
}

/** The solids, plain to rich: 5-cell, tesseract, 16-cell, 24-cell; the fifth is the 120-cell. w how thick a bar suits it. */
vec4 pnFamily(float k) {
    if (k < 0.5) return vec4(3.0, 3.0, 3.0, 0.105);
    if (k < 1.5) return vec4(4.0, 3.0, 3.0, 0.085);
    if (k < 2.5) return vec4(3.0, 3.0, 4.0, 0.080);
    if (k < 3.5) return vec4(3.0, 4.0, 3.0, 0.062);
    return vec4(5.0, 3.0, 3.0, 0.037);
}

mat4 pnTurn(int a, int b, float x) {
    mat4 m = mat4(1.0);
    m[a][a] = cos(x);
    m[b][b] = cos(x);
    m[a][b] = sin(x);
    m[b][a] = -sin(x);
    return m;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = clamp(max(neonSparkle(), 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    vec3 clock = uSoundTimeSped;
    float t = 0.6 * clock.x + 0.4 * clock.y;
    gT = t;

    float tone = 0.9 * (k3 - 0.5) + 0.012 * t + 0.13 * SND_SECTION_GLIDE + 0.03 * climb + 0.08 * SND_CHORD_HUE + 0.30 * drop;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float h = tone + 0.40 * x * smoothstep(1.0, 0.86, x) + 0.26 * smoothstep(0.46, 0.60, x) * smoothstep(1.0, 0.86, x);
        // Quicker past lime and olive than past the rest.
        h += 0.12 * sin(PN_TAU * (h - 0.80));
        vec3 c = 0.5 + 0.5 * cos(PN_TAU * (vec3(0.40, 0.05, 0.75) + h));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), h);
    }

    gInk10 = pnInk(0.10); gInk15 = pnInk(0.15); gInk30 = pnInk(0.30);
    gInk36 = pnInk(0.36); gInk64 = pnInk(0.64); gInk66 = pnInk(0.66);

    // Which solid: a plain one in the verse, a richer one with each bar of the build, and in the drop the richest.
    float plain = 0.5 + 0.5 * cos(0.5 * PN_TAU * SND_SECTION_GLIDE);
    float fam = min(plain + min(climb, 3.0) + 2.0 * clamp(uFormula, 0.0, 1.0), 3.0);
    float f0 = min(floor(fam), 2.0);
    float f1 = f0 + 1.0;
    float over = smoothstep(0.04, 0.96, fam - f0);
    f0 = over > 0.5 ? f1 : f0;
    float settled = abs(over - 0.5) * 2.0;
    if (drop > 0.02) {
        over = smoothstep(0.02, 0.6, drop);
        f0 = over > 0.5 ? 4.0 : f0;
        settled = min(over > 0.5 ? 1.0 : settled, abs(over - 0.5) * 2.0);
    }
    gShare = mix(0.10, 1.0, smoothstep(0.0, 1.0, settled));
    gDeeper = smoothstep(0.35, 1.0, settled);
    // The chambers stay lit while one solid goes over into the next.
    float lit = mix(0.8, 1.0, settled);
    gCage = f0 > 3.5;
    gMark = normalize(vec4(0.62, 0.21, -0.48, 0.58));
    float cut = max(2.0 * k4 - 1.0, 0.0) * 1.5 + 0.9 * neonForm();
    float apart = max(1.0 - 2.0 * k4, 0.0) * 1.2;
    vec4 at = vec4(1.0, cut, 0.0, apart) + 0.0004;
    vec4 fa = pnFamily(f0);
    pnSet(fa.xyz, at);
    gRod = fa.w;
    // The edges of the outermost chamber bow out farthest, and must stay clear of the walls.
    float co = clamp(normalize(vec4(0.0, gV.yzw)).w, 0.05, 0.98);
    float si = sqrt(1.0 - co * co);
    gReach = (1.0 + co) / si;
    gNest = (0.56 + 0.05 * sin(0.7 * t) + 0.03 * pulse * (bass - 0.4)) * si / co / gReach;
    if (gCage) { gReach = 0.42; gNest = 0.66 + 0.05 * pulse * (bass - 0.4); }
    gThick = max((0.80 + 0.25 * pulse * (bass - 0.35)) * (1.0 + 0.7 * uFrontLayer), 0.3);
    gCorner = 1.12 + 0.35 * snare;
    gRings = 0.22 * clamp(uFractal, 0.0, 1.0);
    gBend = 0.02 + 0.12 * neonFlow() + 0.10 * neonChaos();

    // Its turning: along the way ahead and the fourth axis it goes inside out; the others lean it over.
    gSpin = pnTurn(2, 3, (0.10 + 0.55 * k2) * t + 0.9 * drop * sin(0.5 * t)) * pnTurn(0, 3, 0.45 * sin(0.21 * t) + 0.18 * mids * k2) * pnTurn(0, 1, 0.17 * t) * pnTurn(1, 2, 0.4 * sin(0.13 * t)) * pnTurn(0, 2, 0.55) * pnTurn(0, 1, 0.4);

    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float dist = mix(4.7, 2.0, k5) * mix(1.35, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.14 * sin(0.45 * t + 1.0)) * (1.0 - 0.3 * uCamDolly) * (1.0 - 0.05 * climb * (1.0 - drop));
    dist = mix(dist, 0.10, drop);
    float way = 0.26 * t + 1.4 * SND_SECTION_GLIDE + 0.3 * clamp(uCamPos.x, -1.0, 1.0);
    float lift = 0.45 * sin(0.37 * t + 0.5);
    vec3 fw = -vec3(sin(way) * cos(lift), sin(lift), cos(way) * cos(lift));
    vec3 rt = normalize(cross(vec3(1.05 + 0.25 * sin(0.3 * t), 1.0, 0.35), fw));
    float focal = uCamFocal * mix(1.0, mix(0.85, 0.55, k5), drop);
    vec3 ro = -fw * dist;
    vec3 rd = normalize(mat3(rt, cross(fw, rt), fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.0 / (uResolution.y * focal);
    gEye = ro;
    gClear = mix(1.9, 0.20, drop);

    float ringAt = 4.5 * (1.0 - kick) * (1.0 - kick) + 0.1;
    float ringK = pulse * smoothstep(0.02, 0.35, kick);

    vec3 col = vec3(0.0);
    vec3 through = vec3(1.0);
    float tt = 0.03;
    float since = 0.0;
    float past = 0.0;       // up to here the wall just met is behind us
    float far = mix(12.0, 2.7, drop);
    int most_ = gCage ? PN_WALLS : 6;
    // What the depth of the drop goes over into, bars and dark alike.
    float ahead = length(rd - fw);
    vec3 haze = gInk10 * 0.05 + gInk30 * 0.07 + gInk64 * 0.9 * exp(-7.0 * ahead * ahead);
    int most = int(min(uSteps * mix(0.95, 0.75, drop), float(PN_STEPS)));
    bool hit = false;
    vec3 n = vec3(0.0);
    vec3 p = ro;
    float eps = 0.0;
    float kind = 0.0, along = 0.0;
    int walls = 0;
    int bars = 0;
    bool inside = false;
    float level_ = 0.0, size = 0.0, solid = 1.0;
    int tap = -1;
    for (int i = min(int(uLife), 0); i < PN_STEPS + 12; i++) {
        vec3 o = vec3(0.0);
        if (tap >= 0) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        vec3 q = tap >= 0 ? p + o * eps : ro + rd * tt;
        gPix = px * tt;
        float d = map(q);
        if (tap >= 0) {
            n += o * d;
            if (++tap <= 3) continue;
            tap = -1;
            n = unitOr(n, -rd);
            float ndv = clamp(-dot(n, rd), 0.0, 1.0);
            float rim = 1.0 - ndv;
            float r = length(p);
            // Far bars are soft and hardly bend what is behind them; near ones are clear, and we look on through them.
            float far_ = smoothstep(0.022, 0.006, size / tt);
            float clear_ = bars < 1 ? smoothstep(0.035, 0.085, size / tt) : 0.0;
            vec3 a = refract(rd, n, 0.76), b = refract(rd, n, 0.70), c = refract(rd, n, 0.64);
            float push = mix(0.5, 0.1, far_);
            a = normalize(mix(a - push * n, rd, 0.7 * far_)); b = normalize(mix(b - push * n, rd, 0.7 * far_)); c = normalize(mix(c - push * n, rd, 0.7 * far_));
            vec3 bent = pnDeep(b, 0.0);
            vec3 shine = vec3(0.0);
            for (int j = 0; j < 4; j++) {
                vec3 lamp = pnLight(j == 0 ? a : (j == 1 ? b : (j == 2 ? c : reflect(rd, n))), far_);
                if (j < 3) bent += 0.9 * lamp * vec3(j == 0, j == 1, j == 2); else shine = lamp;
            }
            vec3 own = pnInk(0.10 + 0.13 * kind + 0.18 * (r * r - 1.0) / (r * r + 1.0) + 0.27 * level_);
            float core = mix(1.0, mix(0.55, 0.12, clamp(uShadow, 0.0, 1.0)), smoothstep(0.45, 0.95, ndv));
            vec3 glass = bent * mix(vec3(1.0), own * 1.7, mix(0.15, 0.95, k3)) * core;
            glass += own * mix(0.02, 0.16, k3) * core;
            glass *= 1.0 - 0.94 * clear_;
            // The bright edge, spread into its colours.
            float s = rim * rim;
            vec3 spread = vec3(exp(-55.0 * (rim - 0.66) * (rim - 0.66)), exp(-55.0 * (rim - 0.76) * (rim - 0.76)), exp(-55.0 * (rim - 0.87) * (rim - 0.87)));
            glass += mix(spread, spread * own * 1.6, 0.45) * (0.50 + 0.7 * hat) * (1.0 - 0.8 * drop * exp(-0.5 * along)) * (1.0 - 0.55 * far_);
            glass *= 1.0 + 0.6 * drop * (1.0 - far_);
            glass += shine * (0.12 + 0.9 * s * s) * (1.0 - 0.6 * far_);
            // Light that runs along the bars, and the corners' flash.
            float bead = pow(0.5 + 0.5 * cos(along * 0.9 - 2.5 * t), 12.0) * clamp(uSpawn, 0.0, 1.0);
            glass += gInk64 * (1.4 * bead + 1.1 * snare * exp(-along * 1.2) * (1.0 - 0.8 * clear_)) * (0.3 + 0.7 * ndv);
            float shell = ringK * exp(-4.0 * (r - ringAt) * (r - ringAt));
            glass += (own * 0.35 + gInk64 * s) * shell * 1.3;
            // In the drop what is far goes over into the light of its depth.
            float fog = 1.0 - exp(-mix(0.006, 0.85, drop) * tt * tt);
            col += through * solid * mix(glass, mix(gInk10 * 0.05, haze, drop), fog);
            if (clear_ < 0.03 && solid > 0.97) break;
            // On through the bar, bent as by a lens.
            through *= mix(vec3(1.0), clear_ * mix(vec3(0.96), own, 0.12 * k3) * (1.0 - 0.8 * s * s), solid);
            vec3 on = normalize(mix(rd, b, 0.45 * clear_ * solid));
            vec3 at_ = p + on * (2.3 * size * max(ndv, 0.25) + 0.01);
            rd = on;
            tt += 2.3 * size * max(ndv, 0.25) + 0.01;
            ro = at_ - rd * tt;
            since = tt;
            n = vec3(0.0);
            hit = false;
            inside = true;
            if (clear_ > 0.03) bars++;
            continue;
        }
        // Coarser toward the end, so that no way is broken off.
        float late = smoothstep(0.45, 1.0, float(i) / float(most));
        float near_ = px * tt * (1.2 + 1.3 * late);
        bool end = i >= most || tt > far || (gCage && walls >= most_);
        hit = d < near_ || (end && !gCage && d < 0.01);
        // Still within the bar that we look through.
        if (inside && hit && !end) { tt += 0.35 * size + near_; since = tt; continue; }
        inside = false;
        float wall = gWall;
        vec2 heart = gHeart;
        float thin = max(near_, (0.006 + 0.004 * tt) * (1.0 + 2.0 * late));
        // A wall between two chambers: what the chamber behind us shone with, and the film stretched there.
        if (hit || end || (wall < thin && walls < most_ && tt >= past)) {
            vec3 b = pnBent(q);
            float r2 = dot(b, b);
            float w = 1.0 + r2;
            vec4 h = vec4(2.0 * b, r2 - 1.0) / w;
            // The way of the ray, on the hypersphere.
            vec4 way4 = gSpin * ((vec4(2.0 * rd, 2.0 * dot(b, rd)) - h * 2.0 * dot(b, rd)) * 0.5);
            vec4 m = gMark;
            mat2x4 both = mat2x4(m, way4);
            vec4 v = pnFold(gSpin * h, both, 2);
            m = both[0];
            way4 = both[1];
            float mine = m.w;
            float shell = ringK * exp(-4.0 * (sqrt(r2) - ringAt) * (sqrt(r2) - ringAt));
            float hue = (0.55 + 0.35 * uEscapeColor) * mine + 0.10 * drop * tt + 0.10 * (r2 - 1.0) / w;
            float note = sndChroma(floor(mod(6.0 * mine + 6.0, 12.0))) * live;
            // Small chambers are as bright as great ones: their light goes by their own size.
            float span = min((tt - since) / (0.5 * w), 1.6);
            vec3 air = pnInk(0.26 + (0.40 + 0.3 * uEscapeColor) * sin(4.0 * mine + 0.9));
            // The outermost chamber is all the space there is, and stays dark.
            float out_ = length(ro + rd * 0.5 * (tt + since)) / 1.5;
            span *= 1.0 / (1.0 + out_ * out_ * out_ * out_) * (tt > far ? 0.25 : 1.0);
            // In the drop some chambers are lanterns and the rest are dark; the light goes from one to the next.
            float lamp = smoothstep(0.45, 0.95, 0.5 + 0.5 * sin(17.0 * mine + 0.8 * t));
            span *= mix(1.0, 0.05 + 2.4 * lamp, drop);
            col += through * air * span * (0.11 + 0.12 * pulse * bass + 0.18 * note * note + 0.45 * shell) * lit * exp(-0.12 * tt);
            since = tt;
            if (!hit && !end) {
                float slant = clamp(abs(dot(way4, gM3)), 0.0, 1.0);
                float who = dot(m, gF);
                float pick = smoothstep(0.62 - 1.5 * k1, 1.20 - 1.5 * k1, 0.5 + 0.5 * sin(9.0 * who + 0.35 * t));
                // Thickness of the film: drained from its middle, and stirred.
                float mid = dot(v, gF);
                float film = 2.2 + 2.6 * (1.0 - mid) * 4.0 + 0.7 * mids + 0.6 * sin(2.0 * b.x + 1.3 * b.y + 0.5 * t);
                float ph = film * sqrt(1.0 - 0.55 * (1.0 - slant * slant));
                vec3 bands = pnInk(0.10 + hue + 0.32 * (0.5 + 0.5 * sin(ph * 2.2)));
                float graze = 1.0 - slant;
                float sheen = 0.28 + 0.72 * graze * graze;
                float seen = mix(1.0, 0.40, drop) * pick * lit * exp(-6.0 * near_) * smoothstep(0.05, 0.5, tt) * smoothstep(0.0, 0.16, slant);
                col += through * seen * bands * (0.16 + 1.1 * sheen) * (0.7 + 0.6 * sin(ph * 2.2 + 1.2) * 0.6 + 1.5 * shell) * 0.75;
                through *= mix(vec3(1.0), 0.35 + 0.55 * air, seen * (0.25 + 0.6 * sheen));
                walls++;
                // On through the wall, straight across by its slant.
                // Bars lie in the wall, so no farther at once than to the nearest.
                float over_ = (wall + thin * 1.6) / max(slant, 0.12);
                past = tt + over_;
                tt += min(over_, max(d * 0.9, near_));
                continue;
            }
        }
        if (hit) {
            p = q;
            kind = gKind; along = gAlong; level_ = gLevel; size = gSize; solid = gFade;
            eps = max(px * tt * 1.5, 0.0015);
            tap = 0;
            continue;
        }
        if (end) break;
        float go = d * (0.82 + 0.13 * late);
        if (tt < past) go = min(max(go, near_ * 0.5), past - tt + 1e-4);
        else if (walls < most_) go = min(go, max(wall * 0.96, thin * 0.6));
        // The solids within glow, each level its own hue.
        col += through * go * (gInk64 * heart.x * 0.16 + gInk36 * heart.y * 0.22) * (0.6 + 0.8 * pulse * bass) * pnFall(0.05 * tt);
        tt += go;
    }
    if (!hit) {
        float skyR = 9.0 * (1.0 - dot(rd, fw));
        float skyRing = ringK * exp(-2.0 * (skyR - ringAt) * (skyR - ringAt));
        vec3 deep = pnDeep(rd, skyRing);
        if (drop < 0.99) deep += pnCaustic(rd) * (1.0 - drop) * lit * (1.0 + 2.0 * skyRing);
        deep = mix(deep, haze, drop);
        col += through * deep;
    }
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.3 + 0.35 * drop), 0.0);
    col *= 1.9 * neonGlow();
    float top = max(max(col.r, col.g), max(col.b, 1e-4));
    col *= (1.0 - exp(-top)) / top;
    fragColor = vec4(grade(col), 1.0);
}
