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

// Bead Vortex: one endless string of beads wound into a whirl, and every bead a ball wound from the same string.
//
// Fractal family: Steinhaus' three-gap theorem. Lay beads round a ring, each a fixed angle on from the last: however many
// you lay, the gaps between neighbours have only three sizes, and the largest is the sum of the other two. Those three
// gaps are the strings the eye sees (gA, gB and their sum). The angle glides: one gap shrinks, another grows, and the
// beads that stood in 8 strings stand in 13 without one bead being cut or moved out of line.
//
// THE WHIRL is a surface that keeps every bead round and every kiss a kiss (it is laid by angles only). One number shapes it:
// a trumpet open to the sky, a well with straight walls, a closed spindle with a whirl at either end. THE BALLS are the same
// lattice on a globe, small and smaller to the two holes where the string goes in; and their beads are striped by it again.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       draws the string through the whirl, and fills the beads until they press on each other
//   kick       a swell that starts in the throat and runs outward from bead to bead
//   snare      the strings themselves flash and draw tight
//   mids       roll the balls on their strings
//   hats       a glint on the smallest beads
//   notes      every twelfth bead is one pitch: the ones that sound light up, all along their string
//   pitch      the height of the light
//   build      the trumpet draws in, bar by bar, to a well
//   drop       the well closes over us to a spindle, and we hang before the whirl at its end
//   section    another angle and another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    how far bass and kick swell the beads
//   TEXTURE  plain pearls .. balls of balls of beads
//   FLOW     the angle: few straight strings .. many close ones
//   TONE     turns the colours
//   BUILD    small beads on bare strings .. fat beads pressed together
//   SPACE    a wide open trumpet .. a closed spindle
//
// Morph and Turbulence shake the strings, Warp bends the axis, Fractal deepens the balls, Spawn swells the lit beads, Front
// layer thickens the strings, Back layer brings on the far strings in the sky.
//
// Written from scratch. No code was taken from any published shader.

#define BV_TAU 6.2831853
#define BV_STEPS 110
#define BV_ROWS 18

vec3 gInk[12];
vec2 gP;              // the shape above and below the throat: 1 trumpet, 0 well, -1 ball
vec2 gZ[BV_ROWS + 1];
vec2 gRow;            // how far along the string one bead is from the next
// The two shortest ways from bead to bead (xy, zw), the ways back, their lengths: 0 on the whirl, 1 on every ball.
vec4 gWay[2];
vec4 gInv[2];
vec2 gLen[2];
float gCore;          // the great ball that hangs in the closed spindle, its radius
mat3 gTurn;
float gFill;
vec4 gShift;          // how far the string has been drawn, less whole beads: xy the whirl, zw the great ball
vec2 gWhole;          // and those whole beads
float gDrawn;
float gRoll;
float gCord;
float gDeep;
float gRingAt, gRingK;
vec3 gEye;
float gPx;
float gAt;
float gU;             // where on the surface the last point was: the next one is near it
// what bvMap() met
float gPart;          // 0 a bead, 1 a string, 2 the lamp in the great ball
float gBead;          // which bead
float gSub;           // which bead of that ball
vec2 gOn;             // where on that small bead
float gSize;
float gDent;
/** How much of the bead's own small beads is drawn here: far off they would only sparkle. */
float gNear;
float gRing;

vec3 bvInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The outline: radius and height at u, and in zw how they change with it. */
vec4 bvLine(float u) {
    float s = u < 0.0 ? -1.0 : 1.0;
    float k = u < 0.0 ? gP.y : gP.x;
    float th = tanh(u);
    float r = pow(cosh(clamp(u, -9.0, 9.0)), k);
    float x = min(abs(u) * 2.0, float(BV_ROWS) - 0.001);
    int i = int(x);
    vec2 z = mix(gZ[i], gZ[i + 1], x - float(i));
    return vec4(r, s * (u < 0.0 ? z.y : z.x), k * r * th, r * sqrt(max(1.0 - k * k * th * th, 0.0)));
}

/** The nearest bead of lattice k to q; off: from that bead to q. */
void bvNearest(vec2 q, int k, out vec2 off) {
    vec4 way = gWay[k], inv = gInv[k];
    vec2 b = floor(vec2(inv.x * q.x + inv.y * q.y, inv.z * q.x + inv.w * q.y));
    float bd = 1e9;
    off = vec2(0.0);
    for (int i = 0; i < 4; i++) {
        vec2 o = q - (b.x + float(i & 1)) * way.xy - (b.y + float(i >> 1)) * way.zw;
        float d = dot(o, o);
        if (d < bd) { bd = d; off = o; }
    }
}

float bvMap(vec3 world) {
    float best = 1e3;
    for (int kind = 0; kind < 2; kind++) {
        // 0 the whirl; 1 the great ball, which is a whirl closed at both ends.
        if (kind == 1 && gCore < 0.02) break;
        vec3 p = world;
        float whole = 1.0;
        vec4 l = vec4(1.0);
        float u = 0.0;
        if (kind == 1) {
            whole = gCore;
            p = gTurn * p / whole;
            float far = length(p);
            // In its heart a lamp, so that one sees its near side only.
            float lamp = (far - 0.66) * whole;
            if (lamp < best) { best = lamp; gPart = 2.0; gBead = 0.0; gSub = 0.0; gOn = vec2(0.0); gDent = 1.0; gRing = 0.0; gSize = 1.0; gNear = gDeep; }
            if (far > 1.35) { best = min(best, (far - 1.2) * whole); continue; }
            float s = clamp(p.z / max(far, 1e-5), -0.9999, 0.9999);
            u = 0.5 * log((1.0 + s) / (1.0 - s));
            float c = 1.0 / cosh(u);
            l = vec4(c, s, -c * s, c * c);
        }
        float r = length(p.xy);
        float th = r > 1e-5 ? atan(p.y, p.x) : 0.0;
        if (kind == 0) {
            for (int i = 0; i < 2; i++) {
                l = bvLine(gU);
                gU += clamp(((r - l.x) * l.z + (p.z - l.y) * l.w) / max(l.x * l.x, 1e-4), -0.6, 0.6);
                gU = clamp(gU, -9.0, 4.5);
            }
            l = bvLine(gU);
            u = gU;
        }
        float size = l.x;
        float off = length(vec2(r - l.x, p.z - l.y));
        off = (r - l.x) * l.w - (p.z - l.y) * l.z < 0.0 ? -off : off;
        float most = 0.5 * gLen[0].x * size;
        if (abs(off) > 2.2 * most) { best = min(best, (abs(off) - 1.6 * most) * whole); continue; }

        vec2 q = vec2(u, th) - (kind == 0 ? gShift.xy : gShift.zw);
        vec2 o;
        bvNearest(q, 0, o);
        float bead = floor((q.x - o.x) / gRow.x + 0.5) - gWhole[kind];
        float ring = kind == 1 ? 0.0 : gRingK * exp(-5.0 * (abs(u) - gRingAt) * (abs(u) - gRingAt));
        // The strings: through every bead, along the shortest gap, and thinner along the next.
        vec2 way = gWay[0].xy, next = gWay[0].zw;
        float ca = abs(o.x * way.y - o.y * way.x) / gLen[0].x * size;
        float cb = abs(o.x * next.y - o.y * next.x) / gLen[0].y * size;
        float thin = gCord * most;
        float cord = length(vec2(ca, off)) - thin;
        cord = min(cord, length(vec2(cb, off)) - thin * 0.6 * smoothstep(2.6, 1.2, gLen[0].y / gLen[0].x));
        // The bead itself, in the round.
        vec4 lc;
        if (kind == 0) lc = bvLine(u - o.x);
        else { float c = 1.0 / cosh(u - o.x), s = tanh(u - o.x); lc = vec4(c, s, -c * s, c * c); }
        vec2 er = vec2(cos(th - o.y), sin(th - o.y));
        vec3 c3 = vec3(lc.x * er, lc.y);
        float big = 0.5 * gLen[0].x * lc.x * gFill * (1.0 + 0.35 * ring);
        if (kind == 0) big *= smoothstep(0.35, 0.8, length(c3 - gEye) / max(0.7 * lc.x, 0.3));
        vec3 nu = vec3(er * lc.z, lc.w) / max(lc.x, 1e-4);
        vec3 nt = vec3(-er.y, er.x, 0.0);
        vec3 nn = cross(nt, nu);
        vec3 v = p - c3 - nn * 0.25 * big * ring;
        // Its poles lie on the string.
        way /= gLen[0].x;
        vec3 w = vec3(dot(v, nu) * way.y - dot(v, nt) * way.x, dot(v, nn), dot(v, nu) * way.x + dot(v, nt) * way.y);
        float len = length(w);
        float ball = len - big;
        float fine = whole * big * gLen[1].x * 0.5 / (gPx * gAt);
        float deep = gDeep * smoothstep(2.2, 7.0, fine);
        float sub = 0.0, dent = 1.0;
        vec2 on = o / gLen[0].x;
        if (ball < 0.35 * big && deep > 0.0) {
            float s = clamp(w.z / max(len, 1e-5), -0.985, 0.985);
            float m = 0.5 * log((1.0 + s) / (1.0 - s));
            float ph = length(w.xy) > 1e-6 ? atan(w.y, w.x) : 0.0;
            vec2 q2 = vec2(m + 0.5 * gRow.y, ph + gRoll + bead * 1.7);
            vec2 o2;
            bvNearest(q2, 1, o2);
            float m2 = m - o2.x, p2 = ph - o2.y;
            float sech = 1.0 / cosh(m2);
            float hold = big / (1.0 + 0.5 * gLen[1].x);
            vec3 c2 = hold * vec3(sech * cos(p2), sech * sin(p2), tanh(m2));
            float small = hold * sech * gLen[1].x * 0.56;
            ball = mix(ball, min(length(w - c2) - small, len - hold * 0.93), deep);
            sub = floor((q2.x - o2.x) / gRow.y + 0.5);
            on = o2 / gLen[1].x;
            dent = clamp((len - hold) / small, -1.0, 1.0);
        }
        float d = min(ball, cord) * whole;
        if (d < best) {
            best = d;
            gPart = ball < cord ? 0.0 : 1.0;
            gBead = bead;
            gSub = sub;
            gOn = on;
            gDent = mix(1.0, dent, deep);
            gNear = deep;
            gRing = ring;
            gSize = float(kind);
        }
    }
    return best * 0.85;
}

/** The sky: the same string again, laid over the whole globe of heaven, beads in a dark flood. */
vec3 bvSky(vec3 d, float t, float rough) {
    vec3 w = d * 2.0;
    for (int i = 0; i < 3; i++) w += 0.55 * sin(w.yzx * (1.5 + 0.5 * float(i)) + vec3(0.0, 1.9, 4.0) + (i == 1 ? -0.12 : 0.16) * t);
    float v = 1.5 * w.x + 1.1 * w.y - 0.8 * w.z;
    if (rough > 0.5) {
        // Seen in a bead it is only soft light: its lines would be finer than a pixel there.
        float soft = 0.5 + 0.5 * sin(2.1 * v);
        return mix(bvInk(0.76), bvInk(0.94), soft) * (0.05 + 0.32 * soft * soft);
    }
    float e = fract(v), id = floor(v);
    float pv = clamp(fwidth(v) * 1.5, 0.03, 0.5);
    vec3 c = bvInk(0.80 + 0.10 * sin(1.7 * id)) * (0.03 + 0.30 * e * e) * smoothstep(0.0, pv, 1.0 - e);
    c += bvInk(0.95) * 0.35 * smoothstep(1.0 - 2.0 * pv, 1.0 - pv, e) * smoothstep(1.0, 1.0 - pv, e);
    float s = clamp(d.z, -0.995, 0.995);
    vec2 q = vec2(0.5 * log((1.0 + s) / (1.0 - s)), length(d.xy) > 1e-5 ? atan(d.y, d.x) : 0.0);
    q = 2.0 * (q + 0.10 * w.xy - vec2(0.3 * gDrawn, 0.0));
    vec2 o;
    bvNearest(q, 0, o);
    float la = gLen[0].x;
    float px = gPx * 3.0 / max(sqrt(1.0 - s * s), 0.05) / la;
    float at = length(o) / la;
    float cord = smoothstep(0.03 + 1.5 * px, 0.01, abs(o.x * gWay[0].y - o.y * gWay[0].x) / (la * la));
    float pearl = smoothstep(0.30 + px, 0.30 - px, at);
    float see = smoothstep(0.4, 0.1, px) * (0.8 + 0.6 * uBackLayer);
    c = mix(c, bvInk(0.40 + 0.1 * e) * (0.05 + 0.22 * at + 0.5 * smoothstep(0.17, 0.0, length(o / la - vec2(0.10, -0.10)))), pearl * see * 0.8);
    c += bvInk(0.45) * 0.20 * cord * see;
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = min(SND_CLIMB, 8.0);
    float drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float sect = SND_SECTION_GLIDE;

    float tone = 0.02 + 0.8 * (k3 - 0.5) + 0.19 * sect + 0.03 * climb + 0.10 * drop + 0.05 * SND_CHORD_HUE;
    for (int i = 0; i < 12; i++) {
        float x = float(i % 4) / 3.0;
        // Four of the beads, four of the strings and lit beads, four of the depth.
        float t = tone + (i < 4 ? mix(-0.10, 0.14, x) : i < 8 ? mix(0.42, 0.54, x) : mix(0.20, 0.36, x));
        vec3 c = 0.5 + 0.5 * cos(BV_TAU * (vec3(0.0, 0.32, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    // The shape, and its height, which has no formula of its own: summed once.
    float shut = 1.0 - exp(-0.30 * climb);
    float bend = 0.06 * sin(BV_TAU * bars * 53.0 / 600.0) - 0.8 * (k5 - 0.5);
    gP.x = clamp(mix(mix(0.92, 0.15, shut), -0.80, drop) + bend, -0.97, 0.98);
    gP.y = clamp(mix(mix(-0.40, -0.22, shut), -0.62, drop) + 0.4 * bend, -0.97, 0.5);
    gZ[0] = vec2(0.0);
    for (int i = 0; i < BV_ROWS; i++) {
        float u = 0.5 * (float(i) + 0.5), th = tanh(u);
        gZ[i + 1] = gZ[i] + 0.5 * pow(vec2(cosh(u)), gP) * sqrt(max(1.0 - gP * gP * th * th, 0.0));
    }

    // The string. The angle depends on how far it has been drawn, so that its sum is exact and no bead is ever whipped round.
    // Through the build it is wound closer and closer, so that new strings thread themselves in between the old.
    gRow = vec2(mix(mix(0.017, 0.0062, 1.0 - exp(-0.75 * climb)), 0.0072, drop), mix(0.030, 0.011, smoothstep(0.5, 1.0, k1)) * (1.0 - 0.4 * clamp(uFractal, 0.0, 1.0)));
    float drawn = 0.20 * clock.x + 0.05 * clock.y;
    float rows = drawn / 0.017;
    float sway = 0.0075, slow = 0.55;
    float spun = (0.3815 * drawn - sway / slow * cos(slow * drawn)) / 0.017;
    float lay = 0.3815 + sway * sin(slow * drawn) + 0.0095 * (k2 - 0.5) + 0.0016 * neonChaos() * sin(1.7 * clock.y)
        + 0.0015 * sin(BV_TAU * bars * 47.0 / 600.0 + 1.3 * sect);
    // In the build the angle settles near the golden one, where the strings wind as far from straight as they can.
    lay = mix(lay, 0.38235 + 0.0009 * sin(slow * drawn) + 0.0095 * (k2 - 0.5), max(1.0 - exp(-1.6 * climb), drop));
    // The row now in the throat keeps its place: the others turn about it as the angle glides.
    // Whole beads are left out: the string looks the same from each of its beads.
    gDrawn = drawn;
    float back_ = -0.6 * rows;
    gWhole = floor(vec2(rows, back_));
    vec2 part_ = vec2(rows, back_) - gWhole;
    gShift = vec4(gRow.x * part_.x, BV_TAU * (lay * part_.x - fract(spun)), gRow.x * part_.y, BV_TAU * lay * part_.y);
    for (int k = 0; k < 2; k++) {
        vec2 a = vec2(gRow[k], BV_TAU * lay), b = vec2(0.0, BV_TAU);
        for (int i = 0; i < 12; i++) {
            if (dot(a, a) > dot(b, b)) { vec2 s = a; a = b; b = s; }
            float m = floor(dot(a, b) / dot(a, a) + 0.5);
            if (m == 0.0) break;
            b -= m * a;
        }
        if (a.x < 0.0) a = -a;
        gWay[k] = vec4(a, b);
        gLen[k] = vec2(length(a), length(b));
        gInv[k] = vec4(b.y, -b.x, -a.y, a.x) / (a.x * b.y - a.y * b.x);
    }
    gCore = 0.40 * drop * (1.0 + 0.10 * pulse * (bass - 0.4));
    float ta = 0.30 * clock.y, tb = 0.9 + 0.3 * sin(0.21 * clock.x);
    gTurn = mat3(1.0, 0.0, 0.0, 0.0, cos(tb), -sin(tb), 0.0, sin(tb), cos(tb)) * mat3(cos(ta), -sin(ta), 0.0, sin(ta), cos(ta), 0.0, 0.0, 0.0, 1.0);
    gFill = mix(0.55, 1.02, k4) * (1.0 + 0.16 * pulse * (bass - 0.4));
    gRoll = 0.55 * clock.y + 0.8 * mids * 0.2;
    gFill *= 1.0 + 0.14 * neonForm() * sin(0.8 * clock.y);
    gCord = mix(0.12, 0.21, k4) * (1.0 + 0.8 * uFrontLayer) * (1.0 + 0.5 * snare);
    gDeep = smoothstep(0.0, 0.4, k1);
    gRingAt = 4.2 * (1.0 - sqrt(kick));
    gRingK = pulse * smoothstep(0.02, 0.35, kick);

    float round_ = 0.16 * clock.x + 0.17 * clock.y;
    float swing = sin(0.26 * clock.x + 0.34 * clock.y + 0.2);
    float high = mix(1.40 + 0.50 * swing, 1.05, shut);
    high = mix(high, 0.42 + 0.22 * sin(0.7 * clock.y), drop);
    float out_ = mix(mix(0.46, 0.30, shut), 0.66, drop);
    vec3 ro = vec3(out_ * cos(round_), out_ * sin(round_), high);
    gEye = ro;
    // Verse: now across the mouth, now down into it. Build: straight down the well. Drop: past the great ball to the far end.
    float near = mix(mix(1.3 - 0.4 * swing, 0.35, shut), 0.25, drop);
    ro.xy += 0.18 * neonFlow() * vec2(sin(0.9 * clock.y), cos(0.7 * clock.y));
    gEye = ro;
    vec3 to = vec3(-near * cos(round_ + 0.5), -near * sin(round_ + 0.5), mix(mix(0.05 - 0.75 * swing, -1.6, shut), -0.25, drop));
    vec3 fw = normalize(to - ro);
    float bank = 0.35 * sin(0.21 * clock.x);
    vec3 rt = normalize(cross(fw, vec3(sin(bank) * sin(round_), -sin(bank) * cos(round_), cos(bank))));
    vec3 up = cross(rt, fw);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.72, 0.60, drop) * mix(mix(1.55, 1.0, smoothstep(0.0, 0.5, k5)), 0.62, smoothstep(0.5, 1.0, k5)) * mix(0.8, 1.0, narrow) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    gPx = 1.5 / (uResolution.y * max(focal, 0.2));
    float pitch = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.6 * rt + (0.4 + pitch) * up - 0.55 * fw);

    gU = sign(ro.z) * 0.8;
    float t = 0.05;
    bool hit = false;
    int tap = 0, used = 0;
    vec3 n = vec3(0.0);
    float part = 0.0, bead = 0.0, sub = 0.0, core = 0.0, dent = 1.0, ring = 0.0, u = 0.0, deep = 1.0;
    vec2 on = vec2(0.0);
    vec3 glow = vec3(0.0);
    int most = int(clamp(uSteps * 1.05, 40.0, float(BV_STEPS)));
    for (int i = min(int(uLife), 0); i < BV_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) gU = u;      // all four from the same start, or the search for the surface shows as grain
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        gAt = t;
        float d = bvMap(ro + rd * t + o * max(0.8 * gPx * t, 0.0005));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        if (d < 0.6 * gPx * t) { hit = true; part = gPart; bead = gBead; sub = gSub; on = gOn; core = gSize; dent = gDent; deep = gNear; ring = gRing; u = gU; continue; }
        if (i >= most || t > 30.0) break;
        t += d;
    }
    vec3 look = rd;
    if (hit) {
        n = normalize(n + 1e-6);
        look = reflect(rd, n);
    }
    vec3 back = bvSky(look, clock.x + 0.6 * clock.y, hit ? 1.0 : 0.0);
    vec3 col = back;
    if (hit) {
        vec3 p = ro + rd * t;
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - c1, 3.0);
        float lit = max(dot(n, key), 0.0);
        float ao = clamp(1.2 - float(used) / 90.0, 0.2, 1.0) * mix(1.0, 0.35 + 0.65 * smoothstep(-0.6, 0.9, dent), deep);
        float pitchOf = mod(bead, 12.0);
        float note = sndChroma(pitchOf) * live;
        note *= note;
        float hueOf = 0.125 + 0.10 * sin(BV_TAU * bead / 13.0) + 0.05 * (c1 - 0.5) + core * (0.44 + 0.13 * sin(BV_TAU * bead / 8.0));
        // A light burns down in the throat, and in the drop another in the heart of the great ball.
        vec3 to_ = vec3(0.0, 0.0, mix(-0.5, -1.0, drop)) - p;
        float far = dot(to_, to_);
        float from = (0.25 + 0.75 * max(dot(n, to_) / sqrt(far), 0.0)) * (0.35 + 0.5 * bass) / (0.35 + far);
        from *= 1.0 - 0.8 * core;
        vec3 c;
        if (part < 0.5) {
            // Every bead of the ball is a pearl with a skin of its own: turned rings, and a film that shifts with the angle.
            float each = step(4.5, mod(sub, 5.0) + 1.0) * deep;
            float inner = length(on);
            float wide = clamp(fwidth(inner) * 1.5, 0.02, 1.0);
            float seen = smoothstep(0.30, 0.08, wide) * deep;
            float turn_ = 0.5 + 0.5 * sin(16.0 * (on.x + 0.6 * on.y) + 2.4 * sub);
            float band = smoothstep(0.62, 0.62 + 6.0 * wide, turn_) * seen;
            float film = 0.5 + 0.5 * sin(9.0 * c1 * deep + 0.7 * sub);
            vec3 own = bvInk(hueOf + 0.07 * film);
            vec3 other = bvInk(0.36 + 0.14 * fract(sub / 3.0 + 0.001) + 0.05 * film - 0.24 * core);
            own = mix(own, other, clamp(each + band * (1.0 - 2.0 * each), 0.0, 1.0) * 0.88);
            c = own * (0.06 + 0.80 * lit + 0.12 * (0.5 + 0.5 * n.z)) + back * (0.45 + 1.3 * fr);
            c += own * bvInk(0.95) * from * 2.2;
            c += own * note * (0.35 + 0.9 * each) * (0.9 + clamp(uSpawn, 0.0, 1.0));
            c += mix(own, vec3(1.0, 0.96, 0.9), 0.6) * pow(max(dot(look, key), 0.0), 50.0) * (0.6 + 0.9 * hat) * (0.35 + 0.65 * deep);
        } else if (part > 1.5) {
            // The same winding once more, laid in light: eight arms of beads in slow light, turning the other way.
            vec3 g = normalize(gTurn * p);
            float sn = clamp(g.z, -0.99, 0.99);
            vec2 q = vec2(0.5 * log((1.0 + sn) / (1.0 - sn)), length(g.xy) > 1e-5 ? atan(g.y, g.x) : 0.0);
            q += 0.16 * sin(2.0 * g.yz + 0.5 * clock.y) + vec2(0.5 * gDrawn, -0.2 * clock.y);
            vec2 o;
            bvNearest(q, 0, o);
            float at = length(o) / gLen[0].x;
            float wide = clamp(gPx * t * 1.6 / (0.66 * gCore * sqrt(1.0 - sn * sn) * gLen[0].x), 0.01, 1.0);
            float arm = 0.5 + 0.5 * sin(8.0 * q.y + 9.0 * q.x + 0.6 * clock.x);
            float seen = smoothstep(0.35, 0.08, wide);
            float dot_ = smoothstep(0.40 + wide, 0.40 - wide, at) * (0.35 + 0.65 * smoothstep(0.0, 0.34, at));
            float line = smoothstep(0.05 + wide, 0.05, abs(o.x * gWay[0].y - o.y * gWay[0].x) / (gLen[0].x * gLen[0].x));
            c = bvInk(0.80 + 0.12 * arm) * (0.16 + 0.24 * arm * arm);
            c += bvInk(0.04 + 0.18 * arm) * (0.35 + 0.9 * bass) * mix(0.35, max(dot_, 0.7 * line), seen) * (0.5 + 0.5 * arm);
            c = mix(c, back, 0.5 * fr);
        } else {
            // The string: laid of three plies, round, dark at its edges, and lit by the bead that slides on it.
            float near_ = smoothstep(0.56, 0.40, length(on));
            float ply = 0.5 + 0.5 * sin(26.0 * (on.x + 0.7 * on.y) + 5.0 * dot(n, up));
            vec3 cord = bvInk(0.40 + 0.16 * near_ + 0.06 * ply);
            c = cord * (0.02 + 0.30 * lit * lit + from * 0.35) * (0.12 + 0.88 * c1 * c1) * (0.45 + 0.7 * ply) + back * (0.15 + 0.5 * fr);
            c += cord * near_ * near_ * c1 * (0.45 + 1.2 * note + 0.8 * snare);
            c += mix(cord, vec3(1.0, 0.96, 0.9), 0.35) * pow(max(dot(look, key), 0.0), 24.0) * (0.4 + 0.7 * hat);
        }
        c *= 1.0 + 0.9 * ring;
        c *= ao;
        float mist = 1.0 - exp(-0.010 * t * t);
        col = mix(c, bvInk(0.78) * 0.10, mist);
    }
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.75 * neonGlow()), 1.0);
}
