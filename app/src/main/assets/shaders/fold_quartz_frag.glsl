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

// Fold Quartz: a quasicrystal in its geode: points that grow points, in a hollow of stone that never repeats.
//
// Fractal family: icosahedral quasicrystal and the inflation by which it holds itself. The stone is six zigzag waves
// along the six five fold axes of an icosahedron, summed and cut at a level: flat faced everywhere, ordered, and
// nowhere the same twice, as a cut through a lattice of six dimensions is. The cluster has the whole symmetry: space is
// folded by the icosahedron's mirrors until there is one point of each kind left to draw (twelve on the five fold axes,
// twenty on the three fold, thirty on the two fold), and each five fold point bears the whole cluster again on its tip.
// Inside every clear face the lattice it is cut from is seen twice, one behind the other, by the bent ray.
//
// Music: the crystal regrows: every bar the habit takes a step (needles, stars, blades, a fat gem) and the six waves
// slide against each other, so all faces of the hollow move to where they were not; the kick drives out the five fold
// points and lights the hollow from the heart, the snare the three fold ones, the hats the two fold ones and the glint;
// the bass thickens them; light runs out from the heart, one ring to a beat. A build grows the young clusters, then all
// points, draws the hollow in, and closes the stone round them. On the drop the cluster is gone and the eye flies
// through the stone itself, down a six sided way cut through the lattice, that never comes to the same place.
//
// Morph and Formula move the habit on, Warp winds the points and slides the waves, Turbulence shakes the waves,
// Spawn and Fractal grow the young, Front layer brings the cluster near, Back layer coarsens the hollow, Soft shadows
// is the shade the points throw, Escape colour is how far the hue goes from old to young. The knobs: 0 PULSE "Sprout"
// how hard it answers; 1 TEXTURE "Cut" big faces to small; 2 FLOW "Regrowth" how far points wind and faces shift; 3 TONE
// "Mineral"; 4 BUILD "Girth" needles to a gem; 5 SPACE "Hollow" near to far.
// Cost: at most 84 looks at three generations and six waves, then 4 for the face and 8 for the shadow. Own code from
// the mathematics.

#define QZ_TAU 6.2831853
#define QZ_GOLD 1.6180340
#define QZ_STEPS 84
#define QZ_INKS 8

// The mirrors of the icosahedron are x = 0, y = 0 and this one; its five, three and two fold axes lie where they meet.
const vec3 QZ_MIRROR = vec3(-0.5, -0.8090170, 0.3090170);
const vec3 QZ_FIVE = vec3(0.5257311, 0.0, 0.8506508);
const vec3 QZ_THREE = vec3(0.0, 0.3568221, 0.9341724);
const vec3 QZ_TWO = vec3(0.0, 0.0, 1.0);

vec3 gInk[QZ_INKS];
float gKick;
float gSnare;
float gBeats;
float gBars;
float gClimb;
float gDrop;
float gTone;
float gPulse;

// The cluster: the length of the points on each kind of axis, and how thick they are.
vec3 gLong;
vec3 gLongB;      // and on a young one
float gWide;
vec3 gSide5;      // which way the flanks of each kind of point face
vec3 gSide3;
vec3 gSide2;
float gSlope;
float gWind;
float gYoung;     // how far the next generation has grown
mat3 gTilt;       // and how it is turned
mat3 gSpin;
int gGens;
float gSize;      // none at 0
// The lattice.
float gGrain;     // waves to a unit
float gLevel;     // how much of it is stone
vec3 gWaveA;      // where the six waves stand
vec3 gWaveB;
float gHollow;
vec3 gWay;        // which way the eye goes through it
mat3 gCut;        // and three directions square to that

// What the last look saw.
float gKind;
float gGen;
float gEdge;
float gDeep;      // from the heart of its own cluster out

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 8.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0);
    a.x += max(x - 7.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b;
}

/**
 * The lattice at p: six waves along the six five fold axes, each a zigzag, so their sum is flat faced everywhere and
 * never repeats. x: the sum, -6 to 6. y: how near p is to where any of them turns, in waves: the edges of the faces.
 */
vec2 lattice(vec3 p) {
    p *= gGrain;
    vec3 a = vec3(0.5257311 * p.xyz + 0.8506508 * p.yzx) + gWaveA;
    vec3 b = vec3(-0.5257311 * p.xyz + 0.8506508 * p.yzx) + gWaveB;
    a = abs(fract(a) - 0.5);
    b = abs(fract(b) - 0.5);
    vec3 ea = min(a, 0.5 - a), eb = min(b, 0.5 - b);
    ea = min(ea, eb);
    return vec2(4.0 * dot(a + b, vec3(1.0)) - 6.0, min(ea.x, min(ea.y, ea.z)));
}

float stone(vec3 p) {
    float d = 9.0;
    gKind = 0.0;
    gGen = 0.0;
    gEdge = 1.0;
    gDeep = 0.0;
    if (gSize > 0.01) {
        // The points grow wound, the more the farther out.
        float wind = gWind * length(p);
        float cw = cos(wind), sw = sin(wind);
        vec3 q = gSpin * vec3(cw * p.x - sw * p.z, p.y, sw * p.x + cw * p.z) / gSize;
        float scale = gSize / (1.0 + 0.35 * abs(wind));
        for (int g = 0; g < 3; g++) {
            if (g >= gGens) break;
            for (int k = 0; k < 3; k++) {
                q = abs(q);
                q -= 2.0 * min(dot(q, QZ_MIRROR), 0.0) * QZ_MIRROR;
            }
            q.xy = abs(q.xy);
            vec3 al = vec3(dot(q, QZ_FIVE), dot(q, QZ_THREE), q.z);
            vec3 side = vec3(dot(q, gSide5), dot(q, gSide3), dot(q, gSide2)) - gWide * vec3(1.0, 0.8, 0.62) + 0.07 * al;
            vec3 tip = (al - (g == 0 ? gLong : gLongB)) + gSlope * (side + gWide);
            vec3 c = max(side, tip * 0.8);
            float n = min(c.x, min(c.y, c.z));
            if (n * scale < d) {
                d = n * scale;
                float kind = n == c.x ? 0.0 : n == c.y ? 1.0 : 2.0;
                gKind = kind;
                gGen = float(g);
                int i = int(kind);
                gEdge = min(abs(side[i] - tip[i] * 0.8), min(min(q.x, q.y), dot(q, QZ_MIRROR))) * scale;
                gDeep = length(p) / gSize;
            }
            // The next one sits on the tip of each five fold point.
            vec3 v = QZ_FIVE * (g == 0 ? gLong.x : gLongB.x) * 0.94;
            q = gTilt * (q - v) / (0.30 * gYoung + 1.0e-3);
            scale *= 0.30 * gYoung + 1.0e-3;
        }
    }
    // The way through it is cut six sided, as all else here is flat faced.
    vec3 way = abs(p * gCut);
    float tunnel = max(way.x, max(way.y, way.z));
    float open_ = mix(gHollow - length(p), 0.40 - tunnel, gDrop);
    if (open_ < d) {
        vec2 l = lattice(p);
        float e = max((gLevel - l.x) / (13.0 * gGrain), open_);
        if (e < d) {
            d = e;
            gKind = 3.0;
            gGen = 0.0;
            gEdge = min(l.y / gGrain, abs(open_ - (gLevel - l.x) / (13.0 * gGrain)));
            gDeep = length(p);
        }
    }
    return d;
}

void hear() {
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0);
    gPulse = 2.0 * k0 * (0.5 + k0);
    gKick = min(neonKick(), 1.0) * awake;
    gSnare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * awake;
    gBeats = mod(SND_BEAT_COUNT, 256.0) + smoothstep(0.0, 0.8, clamp(SND_BEAT_PHASE, 0.0, 1.0));
    float bar = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float into = smoothstep(0.0, 0.42, bar);
    gBars = SND_BAR_COUNT + into;
    float state = floor(SND_SECTION_STATE + 0.5);
    gClimb = SND_CLIMB;
    float bars = SND_SECTION_BARS + bar;
    gDrop = SND_IN_DROP;
    gTone = 0.9 * neonKnob(3) + 0.12 * SND_SECTION_GLIDE + 0.010 * gBars;
    for (int i = 0; i < QZ_INKS; i++) {
        float t = float(i) / float(QZ_INKS);
        vec3 own = clamp(vec3(0.55, 0.42, 0.52) + vec3(0.60, 0.42, 0.55) * cos(QZ_TAU * (t + vec3(0.02, 0.30, 0.62))), 0.0, 1.0);
        gInk[i] = neonPal(own, t);
    }
}

mat3 about(vec3 a, float x) {
    float c = cos(x), s = sin(x), o = 1.0 - c;
    return mat3(a.x * a.x * o + c, a.x * a.y * o + a.z * s, a.x * a.z * o - a.y * s,
                a.x * a.y * o - a.z * s, a.y * a.y * o + c, a.y * a.z * o + a.x * s,
                a.x * a.z * o + a.y * s, a.y * a.z * o - a.x * s, a.z * a.z * o + c);
}

/** Four habits of one crystal: the lengths of its points on the five, three and two fold axes, and their thickness. */
vec4 habit(int i) {
    if (i == 0) return vec4(1.62, 0.95, 0.70, 0.21);
    if (i == 1) return vec4(0.95, 1.60, 0.80, 0.21);
    if (i == 2) return vec4(1.15, 1.00, 1.50, 0.19);
    return vec4(1.35, 1.20, 1.05, 0.34);
}

void main() {
    vec2 uv = growBirths2(view());
    hear();
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float c0 = clamp(gClimb, 0.0, 1.0);
    float c1 = clamp(gClimb - 1.0, 0.0, 1.0);
    float c2 = clamp(gClimb - 2.0, 0.0, 1.0);
    float c3 = clamp(gClimb - 3.0, 0.0, 1.0);

    // The habit: a bar takes it a step on, and it melts from one into the next.
    float g = 0.5 * gBars + SND_SECTION_GLIDE + 3.0 * neonForm() + 2.0 * uFormula;
    int ha = int(mod(floor(g), 4.0));
    vec4 h = mix(habit(ha), habit((ha + 1) % 4), smoothstep(0.0, 1.0, fract(g)));
    gLong = h.xyz * (1.0 + vec3(0.16 * gKick, 0.22 * gSnare, 0.10 * neonSparkle()) * gPulse) * (1.0 + 0.18 * c1);
    gWide = h.w * (0.85 + 0.30 * bass * gPulse) * exp2(1.2 * neonKnob(4));
    gLongB = mix(vec3(1.60, 0.70, 0.50), vec3(1.20, 1.50, 0.60), 0.5 + 0.5 * sin(0.17 * uSoundTimeSped.y + 0.7 * gBars)) * (1.0 + 0.25 * gSnare * gPulse);
    float face = 0.5 + 0.5 * sin(0.31 * uSoundTimeSped.y);
    gSide5 = normalize(mix(QZ_THREE, QZ_TWO, face) - QZ_FIVE * dot(QZ_FIVE, mix(QZ_THREE, QZ_TWO, face)));
    gSide3 = normalize(mix(QZ_FIVE, QZ_TWO, 0.5) - QZ_THREE * dot(QZ_THREE, mix(QZ_FIVE, QZ_TWO, 0.5)));
    gSide2 = normalize(vec3(mix(QZ_FIVE, QZ_THREE, 0.35 + 0.3 * face).xy, 0.0));
    gSlope = 2.4 + 0.9 * sin(0.23 * uSoundTimeSped.y + 1.0);
    gYoung = 0.85 + 0.30 * c0 + 0.5 * uSpawn + 0.4 * uFractal;
    gTilt = about(QZ_THREE, 0.4 + 0.25 * uSoundTimeSped.x + 1.2 * neonFlow());
    gSpin = about(normalize(vec3(0.3, 1.0, 0.2)), 0.21 * uSoundTimeSped.y + 0.35 * gBars);
    gGens = uSteps > 40.0 ? 3 : 2;
    gSize = (1.0 - gDrop) * (1.0 - 0.16 * c0 - 0.06 * c1 + 0.20 * c3);

    // The lattice: its waves slide against each other, and every face there is moves to a place where it was not.
    gGrain = 0.42 * exp2(1.6 * neonKnob(1) - 0.3 * uBackLayer) * mix(1.0, 1.25, gDrop);
    gLevel = 1.1 - 0.9 * neonKnob(4) - 0.6 * c3 * (1.0 - gDrop);
    float k2 = 2.0 * clamp(uKnob[2], 0.0, 1.0);
    gWind = 0.24 * k2 * k2 * sin(0.27 * uSoundTimeSped.y + 0.6 * gBars) + 0.4 * neonFlow();
    float slide = (0.045 * uSoundTimeSped.y + 0.13 * gBars) * k2 + (0.10 * gSnare + 0.05 * mids) * gPulse;
    vec3 w = slide * vec3(1.0, 0.62, -0.38) + 0.5 * neonFlow() + 0.06 * neonChaos() * sin(vec3(1.9, 2.3, 2.9) * uSoundTimeSped.x);
    // What the slide adds is square to every move in space, so it is no move: it is another crystal.
    gWaveA = vec3(-0.8506508 * w + 0.5257311 * w.yzx) + vec3(0.13, 0.41, 0.77);
    gWaveB = vec3(0.8506508 * w + 0.5257311 * w.yzx) + vec3(0.29, 0.58, 0.91);
    gHollow = 4.6 - 0.9 * c2 - 0.3 * c3;
    gWay = normalize(vec3(0.36, 0.22, 1.0));
    vec3 e1 = normalize(cross(gWay, vec3(0.0, 1.0, 0.0)));
    vec3 e2 = cross(gWay, e1);
    gCut = mat3(e1, -0.5 * e1 + 0.8660254 * e2, -0.5 * e1 - 0.8660254 * e2);

    float yaw = 0.11 * uSoundTimeSped.y + 0.42 * gBars;
    float dist = mix(mix(3.25, 3.0, c0), 2.9, c2) * exp2(0.9 * neonKnob(5) - 0.4 * uFrontLayer);
    dist = min(dist * (1.0 + 0.14 * sin(1.1 * gBars)), gHollow - 0.35);
    vec3 ro = normalize(vec3(sin(yaw), 0.55 * sin(0.63 * yaw), cos(yaw))) * dist;
    vec3 fw = normalize(-ro);
    float focal = uCamFocal * mix(0.95, 0.88, c3);
    if (gDrop > 0.0) {
        ro *= 1.0 - gDrop;
        vec3 at = gWay * (0.85 * uSoundTimeSped.x + 2.1 * gBars) * gGrain * gDrop;
        gWaveA += 0.5257311 * at.xyz + 0.8506508 * at.yzx;
        gWaveB += -0.5257311 * at.xyz + 0.8506508 * at.yzx;
        vec3 look = normalize(gWay + 0.5 * vec3(sin(0.9 * gBars), cos(1.3 * gBars), 0.0));
        fw = normalize(mix(fw, look, gDrop));
        focal = mix(focal, 0.72, gDrop);
    }
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.001), fw));
    vec3 up = cross(fw, rt);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);
    vec3 lamp = normalize(up + 0.7 * rt - 0.55 * fw);

    // One loop: the march, then four looks for the way the face looks, then, if shadows are on, a walk to the lamp.
    int most = int(clamp(uSteps * 0.8, 24.0, float(QZ_STEPS)));
    float t = 0.02;
    int taps = 0;
    bool hit = false;
    vec3 n = vec3(0.0);
    vec4 seen = vec4(0.0);
    float glow = 0.0;
    float open_ = 1.0;
    float s = 0.0;
    vec3 at = ro;
    for (int i = 0; i < QZ_STEPS + 12; i++) {
        if (i >= most && !hit) break;
        if (taps > 11 || (taps > 3 && uShadow <= 0.0)) break;
        vec3 p = ro + rd * t;
        if (hit) p = taps < 4 ? at + 0.5773 * (2.0 * vec3(float(((taps + 3) >> 1) & 1), float((taps >> 1) & 1), float(taps & 1)) - 1.0) * (px * t + 0.0004) : at + n * 0.012 + lamp * s;
        float d = stone(p);
        if (hit) {
            if (taps < 4) n += 0.5773 * (2.0 * vec3(float(((taps + 3) >> 1) & 1), float((taps >> 1) & 1), float(taps & 1)) - 1.0) * d;
            else { open_ = min(open_, 9.0 * d / max(s, 0.02)); s += clamp(d, 0.03, 0.35); }
            taps++;
            if (taps == 4) { n = normalize(n); s = 0.03; }
            continue;
        }
        if (d < 0.6 * px * t) { hit = true; at = p; seen = vec4(gKind, gGen, gEdge, gDeep); continue; }
        glow += exp(-9.0 * d) * min(d, 0.12) * float(gKind < 2.5);
        t += d;
        if (t > 14.0) break;
    }
    // The sky is never reached: past the last stone there is only the glow of what stands before it.
    vec3 col = vec3(0.0);
    float fog = exp(-0.16 * t);
    if (hit) {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float key = max(dot(n, lamp), 0.0) * mix(1.0, clamp(open_, 0.0, 1.0), clamp(uShadow, 0.0, 1.0));
        bool wall = seen.x > 2.5;
        float tone = gTone + (wall ? 0.44 + 0.17 * dot(n, vec3(0.6, 0.3, -0.7)) + 0.02 * seen.w : 0.06 * seen.x + 0.26 * uEscapeColor * seen.y + 0.09 * seen.w);
        vec3 a = ink(tone);
        if (wall) a = mix(a, a * a, 0.5);
        // Clear stone: what is seen in it is the lattice it is cut from, twice, one behind the other.
        vec3 in_ = refract(rd, n, 0.62);
        float line_ = 0.0, body = 0.0, glint = pow(max(dot(reflect(rd, n), lamp), 0.0), 40.0);
        float fine = wall ? 1.6 : 3.0;
        for (int i = 0; i < 2; i++) {
            vec2 l = lattice((at + in_ * (wall ? 0.35 : 0.12) * (1.0 + 2.0 * float(i))) * fine);
            float w_ = 0.012 + 1.2 * px * t * gGrain * fine;
            fine *= wall ? 2.618 : 1.0;
            line_ += (seen.y < 0.5 ? 1.0 : 0.45) * smoothstep(w_ * 1.6, w_ * 0.4, l.y) * (i == 0 ? 0.7 : 0.4) * clamp(0.06 / w_, 0.0, 1.0);
            body += 0.5 + 0.5 * sin(1.5 * l.x + float(i) + 0.5 * QZ_TAU * gBeats);
        }
        float run = 0.5 + 0.5 * cos(3.0 * seen.w - QZ_TAU * gBeats);
        run = run * run * run * run;
        float rim = pow(1.0 - ndv, 3.0);
        float edge = smoothstep(2.6 * px * t + 0.004, 0.6 * px * t, seen.z);
        // Deep between the points it is dark, and a point too fine to see has no edges.
        float ao = wall ? 1.0 : 0.08 + 0.92 * smoothstep(0.25, 1.25, seen.w);
        float big = wall ? 1.0 : clamp(pow(0.4, seen.y) * 0.022 / (px * t), 0.0, 1.0);
        col = a * a * (0.03 + 1.1 * key * key + 0.16 * body * body * ndv) * (wall ? 0.55 + 0.45 * gDrop : seen.y < 0.5 ? 1.7 : 0.9);
        col += a.brg * a.brg * (line_ * (0.12 + 0.8 * run) + 0.35 * rim);
        col += mix(a, vec3(1.0), 0.25) * edge * (0.7 + 0.8 * run) * big;
        col *= ao;
        if (wall && gDrop < 1.0) {
            // The cluster is the lamp of the hollow, and the kick turns it up.
            vec3 home = -normalize(at);
            col += ink(gTone + 0.05) * (1.0 - gDrop) * (0.25 + 0.9 * gKick * gPulse) * (0.35 * max(dot(n, home), 0.0) * a + pow(max(dot(reflect(rd, n), home), 0.0), 6.0) * 0.5);
        }
        col += glint * (0.35 + 0.9 * neonSparkle()) * clamp(open_, 0.0, 1.0);
    }
    col = mix(ink(gTone + 0.62) * 0.10, col, fog);
    col += ink(gTone + 0.05) * min(glow * glow * 1.2, 0.3) * (0.25 + 0.6 * gKick * gPulse);
    fragColor = vec4(neonFinish(col, 1.25), 1.0);
}
