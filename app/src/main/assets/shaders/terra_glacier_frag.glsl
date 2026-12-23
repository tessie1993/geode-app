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

// Terrain Glacier: the temple under the ice. Hero and family: a FOLDED ICOSAHEDRON (a solid of twenty faces whose every
// corner is that solid again) held in a PSEUDO-KLEINIAN lace of ribs, arches and beads.
//
// A nave carved through the lace, ornament inside ornament, and at the end of it, half grown out of the walls, the
// crystal: stars in stars of clear ice round a lit heart, with twelve rays of northern light behind. A frozen lake
// doubles it all.
//
// EVERYTHING MELTS INTO EVERYTHING. The architecture is one formula whose constants are slowly turned, so
// vaults swell into domes, domes thin to lace, lace runs together into walls. The crystal is joined to it by a
// soft union, so rib becomes facet. Every bar turns the crystal's folds: ball of gems, star, thorned lattice, snowflake.
// A build melts the temple down and in over it; the drop draws the roof apart, and the crystal comes free, rises
// off the lake, turns and throws its corners wide.
//
// HOW. The temple: space is folded into a box by mirrors, turned inside out through a sphere, and folded again, five or
// so times (written here from its two rules). The constants drift along the nave, so no bay is the one before it. The
// crystal: space folded on the mirrors of the icosahedron, turned a little, drawn toward a corner and scaled, three or
// four times. The nearest a point came to the middle on its way through the folds (the orbit trap)
// colours both: that number is the same on every scale, so colour nests with the form. The lake is a
// plane, solved, and sends the walk on once for its reflection. Ice is read at depths under its skin.
//
// ---- audio ------------------------------------------------------------------
//
//   kick       a wave of light and swelling runs out from the crystal through the ornament; its heart flares
//   snare      cracks shoot across the lake and heal, and the folds jump
//   hats       frost glitters, bubbles in the lake catch the light
//   bass       the crystal breathes; a knot of light drifts under the lake to the bass clock
//   mid        twists the crystal's folds against each other
//   spectrum   lights the ornament: each nested shell has its own band, large forms low, lace high
//   chroma     the twelve rays, one to a note
//   build      bar by bar the temple melts, closes in, folds once deeper and cracks the lake
//   bars       the folds lean another way and the crystal is another solid
//   drop       the roof opens, the crystal comes free
//   section    turns the colours, and which way the folds lean
//
// With no drop marked the crystal comes free by itself for a while every couple of minutes.
//
// ---- style knobs ------------------------------------------------------------
//
//   0 Heartbeat   how hard the music moves the ice
//   1 Lace        big plain ribs of ice .. ornament inside ornament
//   2 Melt        crisp cut ice .. a temple that sags and runs together
//   3 Aurora      bare blue ice .. every colour of the northern lights
//   4 Temple      a few open arches .. a dense, grown-over shrine
//   5 Nave        a low crypt .. a vast hall, the crystal far off
//
// Speed is the clock. Complexity (uMorph) turns the folds to another member of the family. Chaos (uWarp, uTurbulence,
// uTwist) wrings the nave. Energy scales the reactions. Fractal deepens the lace, Spawn grows gems that circle the
// crystal, Front layer brings it nearer, Back layer opens the far end, Life hangs new gems of ice in the air.

#define GC_MAX_STEPS 62
#define GC_FAR 24.0

float gSag;
mat3 gSpin;      // turns the crystal
mat2 gTwistA;    // turns its folds against each other
mat2 gTwistB;
mat2 gAskew;     // how far the lace is turned off the nave
vec3 gCorner;    // the corner the folds draw toward
vec3 gFacet;     // which way the faces of its solids look
float gCore;     // how far those faces stand from its middle
float gGrow;     // how much smaller each solid is than the last
float gEdge;     // how near the last crystal() read was to an edge of its smallest gems
float gDepth;    // how many solids deep, fractional
vec3 gAt;        // its middle
float gSize;
float gFine;     // the size of the ornament
float gWild;     // how fast the colours turn from place to place
float gFree;     // 0 grown in .. 1 loose
float gMelt;
float gSoft;     // how far the crystal's solids run together
float gFolds;    // how many folds, fractional
vec3 gBox;       // the box the folds mirror in
float gRod;      // how thick the ribs are
float gBall;     // the sphere they turn inside out through
vec3 gLean;
float gNave;
float gHigh;
float gTime;
float gHue;
float gSat;
float gBeat;
float gWave;     // how far out the kick's wave is
float gCrack;
float gWring;
float gTrap;     // the last temple() read's orbit trap
float gWhat;     // what world() was nearest to: 0 temple, 1 crystal
float gPulse;

mat2 rot(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, s, -s, c);
}

float smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - 0.25 * k * h * h;
}

vec3[5] gTint;

/** Mixes the five lights once a pixel. */
void tintSetup() {
    vec3[5] c = vec3[5](vec3(0.08, 1.0, 0.62), vec3(0.04, 0.62, 1.0), vec3(0.50, 0.16, 1.0), vec3(1.0, 0.14, 0.58), vec3(1.0, 0.62, 0.16));
    for (int i = min(int(uSpawn), 0); i < 5; i++) {
        vec3 own = mix(c[i], terraPal(0.2 * float(i)), 0.2);
        gTint[i] = mix(vec3(0.22, 0.62, 1.0) * (0.35 + 0.65 * dot(own, vec3(0.4))), own, gSat);
    }
}

/** Northern lights in a loop: green, cyan, violet, rose, gold; leaning on the user's palette, paler with Aurora down. */
vec3 tint(float h) {
    float x = fract(h) * 5.0;
    int i = int(x);
    return mix(gTint[i], gTint[(i + 1) % 5], smoothstep(0.0, 1.0, x - float(i)));
}

/** The ornament at p: folded, turned inside out, folded again. Its trap goes to gTrap. */
float temple(vec3 p) {
    // One mirrored cell to start in, its sides drifting along the nave so no two bays agree.
    vec3 c = gBox + 0.05 * sin(vec3(0.41, 0.53, 0.37) * p.z + vec3(0.0, 2.0, 4.0));
    p = abs(mod(p - c, 4.0 * c) - 2.0 * c) - c;
    float k = 1.0;
    float trap = 4.0;
    for (int i = 0; i < 7; i++) {
        float w = clamp(gFolds - float(i), 0.0, 1.0);
        if (w <= 0.0) break;
        vec3 q = 2.0 * clamp(p, -c, c) - p;
        float r = dot(q, q);
        float s = max(gBall / max(r, 1e-3), 1.0);
        q = q * s + gLean;
        trap = min(trap, r + (1.0 - w) * 2.0);
        // The last fold comes in by degrees.
        p = mix(p, q, w);
        k *= mix(1.0, s, w);
    }
    gTrap = trap;
    // What is left at the bottom of the folds is a rod: at every scale above it that makes ribs, arches and beads.
    return 0.62 * (length(p.xy) - gRod) / k;
}

/** Folds p into the one wedge of space that the icosahedron's fifteen mirrors repeat 120 times. */
vec3 icosa(vec3 p) {
    const vec3 n = vec3(-0.5, -0.809017, 0.309017);
    p = abs(p);
    p -= 2.0 * min(dot(p, n), 0.0) * n;
    for (int i = 0; i < 3; i++) {
        p.xy = abs(p.xy);
        float d = dot(p, n);
        if (d >= 0.0) break;
        p -= 2.0 * d * n;
    }
    return p;
}

/** The crystal at p, its middle the origin, about one unit to its corners. Its trap goes to gTrap. */
float crystal(vec3 p) {
    float k = 1.0;
    float trap = 4.0;
    float d = 1e3;
    for (int i = 0; i < 5; i++) {
        float on = clamp(gDepth - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        p = icosa(p);
        // One solid here; its corners carry the next, each turned a little and smaller. The newest swells in.
        float own = (dot(p, gFacet) - gCore * on) / k;
        float was = d;
        if (own < d) {
            d = own;
            gEdge = min(p.x, min(p.y, dot(p, vec3(-0.5, -0.809017, 0.309017)))) / k;
            trap = dot(p, p) * 0.5 / (k * k);
        }
        if (gSoft > 0.0) d = smin(was, own, 2.0 * gSoft / k);
        p.xy = gTwistA * p.xy;
        p.yz = gTwistB * p.yz;
        p = p * gGrow - gCorner * (gGrow - 1.0);
        k *= gGrow;
    }
    gTrap = trap;
    return d;
}

float world(vec3 p) {
    // Wrung about its own axis where Chaos is up.
    vec3 w = p;
    w.xy = rot(gWring * (p.z - 0.5) * 0.12) * (w.xy - vec2(0.0, 1.4)) + vec2(0.0, 1.4);
    // Melting: the ornament sags and runs in slow waves.
    w += gSag * vec3(sin(2.1 * w.y + 0.7 * gTime), 0.8 * sin(1.7 * w.x * w.x + 1.3 * w.z - 0.9 * gTime), sin(1.9 * w.y - 0.5 * gTime));
    vec3 s = vec3(sqrt(w.x * w.x + 1e-4), w.y, w.z);
    // The lace stands askew to the nave, so nothing here comes in left and right pairs, and no shaft looks straight at the eye.
    vec3 lace = vec3(mat2(0.6967, 0.7174, -0.7174, 0.6967) * (w.xy + vec2(0.74, 0.0)), w.z);
    lace.xz = gAskew * lace.xz;
    float o = temple(lace * gFine + vec3(0.0, 0.30, 0.18 * sin(0.05 * gTime))) / gFine;
    float trap = gTrap;
    // The kick's wave swells the ornament as it goes by.
    float r = length(p - gAt);
    float wave = gBeat * exp(-2.2 * (r - gWave) * (r - gWave));
    o -= 0.05 * wave;
    // The nave: a pointed vault cut through it, with side chapels, closing at the far end.
    vec2 v = vec2(s.x, max(s.y - 1.1, 0.0) * (0.62 - 0.54 * gFree) / gHigh);
    float bay = 0.32 * sin(p.z * 1.05 + 0.7) + 0.20 * sin(p.z * 2.3);
    float hall = gNave * (1.0 - 0.45 * smoothstep(2.5, 9.0, p.z) * (1.0 - 0.6 * clamp(uBackLayer, -1.0, 1.0))) + bay - (length(v) + 0.35 * v.x * v.y);
    // Until the crystal is free the walls close round its back and hold it.
    float behind = p.z - gAt.z;
    hall -= 1.70 * (1.0 - gFree) * smoothstep(-0.5, 0.7, behind) * exp(-0.35 * behind * behind);
    float k = 0.10 + 0.55 * gMelt;
    // Where the cut meets the lace the edge is rounded, more as it melts.
    float d = -smin(-o, -hall * 0.75, k);
    gWhat = 0.0;
    vec3 q = p - gAt;
    float near = length(q) - (1.42 - 0.30 * gFree) * gSize;
    if (near < 0.25) {
        q = gSpin * q;
        // The ball it fits in will do until the ray is close to it.
        float ball = length(q) - (1.10 + 0.20 * clamp(uSpawn, 0.0, 1.0)) * gSize;
        float b = ball;
        float own = 1.0;
        if (ball < 0.30) {
            b = crystal(q / gSize) * gSize;
            own = gTrap;
        }
        if (uSpawn > 0.0 && ball < 0.30) {
            // Spawn: six gems that circle it.
            vec3 g = q;
            g.xz = rot(0.4 * gTime) * g.xz;
            g = abs(g);
            g = g.x > max(g.y, g.z) ? g : (g.y > g.z ? g.yxz : g.zyx);
            g.x -= 0.98 * gSize;
            b = min(b, 0.6 * (abs(g.x) * 0.6 + abs(g.y) + abs(g.z) - 0.16 * clamp(uSpawn, 0.0, 1.0)));
        }
        // Grown over: the lace closes round it like the shell of a geode, open to the front, until it comes free.
        float grown = 1.0 - gFree;
        float crust = max(o, length(p - gAt) - gSize * (0.55 + 0.85 * grown * smoothstep(-0.70, 0.30, (p.z - gAt.z) / gSize)));
        d = smin(d, crust + 0.5 * gFree, 0.05 + 0.08 * gMelt);
        near = b * 0.9;
        // They melt together near the crystal only: a ball that stands in for it must not pull at the walls.
        float join = ball < 0.30 ? smin(d, near, 0.01 + (0.04 + grown * (0.22 + 0.25 * gMelt)) * smoothstep(0.30, 0.05, ball)) : min(d, near);
        if (ball < 0.30 && near < d + 0.01) {
            gWhat = 1.0;
            trap = own;
        }
        d = join;
    } else {
        d = min(d, near);
    }
    gTrap = trap;
    return d;
}

/** What stands behind it all: night, northern lights folded about the middle, the twelve rays of the notes. */
vec3 outside(vec3 rd) {
    float h = rd.y;
    float a = rd.x / max(rd.z, 0.25);
    vec3 c = mix(vec3(0.03, 0.12, 0.36), vec3(0.01, 0.01, 0.09), smoothstep(-0.05, 0.6, h));
    c += terraStars(rd, 0.018) * vec3(0.8, 0.9, 1.0);
    vec2 q = vec2(a, h - 0.13);
    float r = length(q);
    float an = atan(q.x, q.y);
    float sector = an * 12.0 / TERRA_TAU;
    float id = floor(sector + 0.5);
    float in1 = abs(sector - id);
    float note = smoothstep(0.25, 1.0, sndChroma(id + 12.0));
    // Each ray is a feather of light: a spine, and barbs that curl off it.
    float barb = 0.5 + 0.5 * sin(26.0 * r - 9.0 * in1 - 1.6 * gTime);
    float ray = smoothstep(0.5, 0.0, in1 + 0.18 * barb * smoothstep(0.1, 0.5, r));
    float reach = 0.24 + 0.30 * note + 0.34 * gFree;
    c += tint(gHue + id / 12.0 + 0.5 * r) * ray * (0.25 + 0.75 * barb) * exp(-3.0 * max(r - reach, 0.0) - 1.2 * r) * (0.55 + 1.1 * note) * gTerraEmit;
    c += mix(vec3(0.8, 0.95, 1.0), tint(gHue + 0.1), 0.4) * exp(-9.0 * r) * 0.9;
    float fold = 0.22 + 0.10 * sin(abs(a) * 3.1 - 0.23 * gTime) + 0.05 * sin(abs(a) * 8.3 - 0.31 * gTime);
    float up = h - fold;
    c += mix(tint(gHue), tint(gHue + 0.6), clamp(up * 2.5, 0.0, 1.0)) * smoothstep(-0.02, 0.03, up) * exp(-up * 3.4) * (0.4 + 0.6 * terraNoise(vec2(abs(a) * 20.0 + 70.0, 0.4 * gTime))) * (0.55 + 0.6 * gFree);
    return c;
}

/** The lake's cracks: the way to the nearest border between plates. */
float plates(vec2 q) {
    vec2 i = floor(q);
    vec2 f = q - i;
    float best = 8.0;
    float second = 8.0;
    vec2 at = vec2(0.0);
    vec2 sat = vec2(0.0);
    for (int k = 0; k < 9; k++) {
        vec2 g = vec2(float(k % 3) - 1.0, float(k / 3) - 1.0);
        float h = terraHash3(vec3(i + g + 90.0, 7.0));
        vec2 r = g + 0.15 + 0.7 * vec2(h, fract(h * 61.0)) - f;
        float d = dot(r, r);
        if (d < best) {
            second = best;
            sat = at;
            best = d;
            at = r;
        } else if (d < second) {
            second = d;
            sat = r;
        }
    }
    return dot(0.5 * (at + sat), normalize(sat - at + 1e-5));
}

/** Bubbles frozen on their way up, at one depth of the ice. */
float bubbles(vec2 q, float salt) {
    vec2 i = floor(q);
    float h = terraHash3(vec3(i + 70.0, salt));
    if (h < 0.55) return 0.0;
    vec2 l = q - i - 0.3 - 0.4 * vec2(fract(h * 37.0), fract(h * 91.0));
    float r = 0.05 + 0.20 * fract(h * 17.0);
    float d = length(l);
    return (1.0 - smoothstep(r * 0.86, r, d)) * (0.25 + 0.75 * smoothstep(r * 0.55, r * 0.95, d));
}

/** What shows inside the lake where a ray going down meets it at p. */
vec3 lake(vec3 p, vec3 rd, float t, float px, vec3 deep) {
    vec2 way = rd.xz / max(-rd.y, 0.22) * 0.75;
    float hat = clamp(SND_HAT_ENV * gPulse, 0.0, 1.0);
    float soft = t * px * 1.5 / max(-rd.y, 0.12);
    vec3 c = deep * 0.6;
    // A knot of light drifts by underneath, drawing itself to the bass clock.
    vec2 w = p.xz + way * 1.3 - vec2(1.6 * sin(0.21 * uSoundTimeSped.x), -2.6 + 0.8 * cos(0.17 * uSoundTimeSped.x));
    float a = atan(w.y, w.x);
    float r = length(w);
    if (r < 1.8) {
        float s = 0.35 * uSoundTimeSped.x;
        float knot = min(abs(r - 0.85 - 0.38 * cos(2.5 * a + s)), abs(r - 0.85 + 0.38 * cos(2.5 * a + s)));
        c += tint(gHue + 0.2 + 0.32 * a / TERRA_TAU * 2.0 * sign(a)) * (exp(-22.0 * knot) + 0.25 * exp(-5.0 * knot)) * (0.35 + 0.9 * gBeat) * smoothstep(1.8, 1.3, r);
    }
    c += vec3(0.08, 0.40, 0.62) * exp(-plates((p.xz + way * 0.8) * 0.75 + 4.0) * 13.0) * 0.45;
    c += bubbles((p.xz + way * 0.60) * 5.0, 3.0) * vec3(0.20, 0.50, 0.65) * 0.55;
    c += bubbles((p.xz + way * 0.28) * 8.0, 4.0) * vec3(0.65, 0.88, 0.95) * (0.40 + 0.9 * hat);
    vec2 bent = p.xz + 0.10 * vec2(terraNoise(p.xz * 3.0 + 40.0), terraNoise(p.zx * 3.0 + 80.0));
    float hi = plates(bent * 0.62);
    c += mix(vec3(0.42, 0.80, 0.95), tint(gHue + 0.1), 0.5) * exp(-hi * mix(34.0, 12.0, gCrack)) * (0.10 + 0.6 * gCrack);
    return mix(c, vec3(0.90, 0.98, 1.0), (0.28 + 0.4 * gCrack) * (1.0 - smoothstep(0.003 + 0.012 * gCrack, 0.006 + 0.012 * gCrack + soft, hi)) / (1.0 + 30.0 * soft));
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t0 = terraTime();
    gTime = t0;
    gPulse = 2.0 * gTerraIn.emit;
    float energy = min(terraEnergy(), 1.6) * gPulse;
    float kick = clamp(SND_KICK_ENV * min(energy, 1.6), 0.0, 1.4);
    float snare = clamp(SND_SNARE_ENV * energy, 0.0, 1.0);
    float hat = clamp(SND_HAT_ENV * energy, 0.0, 1.0);
    float mid = clamp(sndLevel(SND_MID_ATT) * energy, 0.0, 1.2);
    float low = clamp(sndShaped(SND_LOW) * energy, 0.0, 1.2);
    float state = floor(SND_SECTION_STATE + 0.5);
    float inBars = SND_SECTION_BARS + SND_BAR_PHASE;
    float burst = state == 3.0 ? smoothstep(0.0, 1.2, inBars) : (state == 4.0 ? 1.0 - smoothstep(0.0, 2.0, inBars) : 0.0);
    // The way the song has come, in bars, each eased: it never starts over, so what travels on it never jumps.
    float way = SND_BAR_COUNT + smoothstep(0.0, 0.42, SND_BAR_PHASE);
    // A build climbs bar by bar as long as it lasts; the first signs of one count for a third.
    float climb = state == 2.0 ? SND_SECTION_BARS + smoothstep(0.0, 0.42, SND_BAR_PHASE) : 0.0;
    float build = (state == 2.0 ? 0.3 + 0.7 * (1.0 - exp2(-0.6 * climb)) : (state == 3.0 ? 0.91 * (1.0 - burst) : 0.3 * smoothstep(0.0, 0.8, gSong.build)));
    float alone = smoothstep(0.72, 0.97, sin(uTime * TERRA_TAU / 142.0 + 2.4)) * (1.0 - build);
    gFree = max(burst, alone);

    gMelt = clamp(0.24 + 0.10 * sin(t0 * 0.13) + 1.5 * (gTerraIn.level - 0.5) + 0.5 * build + 0.10 * gFree, 0.0, 1.0);
    gFolds = clamp(4.15 + 4.4 * (gTerraIn.width - 0.5) + 1.2 * clamp(uFractal, 0.0, 1.0) - (uSteps < 80.0 ? 0.7 : 0.0), 2.0, 6.6);
    gFine = 0.62 * exp2(1.2 * (gTerraIn.width - 0.5));
    gRod = 0.09 + 0.50 * gMelt;
    gSag = 0.03 + 0.34 * gMelt * gMelt * gMelt;
    gSoft = 0.45 * max(gTerraIn.level - 0.5, 0.0);
    float thick = gTerraIn.relief - 0.5;
    float turn = gSong.sectionSeed * 0.05;
    gBox = vec3(0.92, 0.94 + turn, 0.90) + 0.035 * sin(t0 * vec3(0.11, 0.083, 0.097) + vec3(0.0, 1.0, 2.0)) + vec3(-0.22, -0.10, 0.14) * thick - vec3(0.0, 0.10, 0.05) * build;
    gBall = 1.02 + 0.06 * sin(t0 * 0.071) + 0.46 * thick + 0.10 * build + 0.05 * low - 0.16 * gTerraIn.detail;
    gLean = 0.07 * vec3(sin(1.2 * way), sin(0.7 * way + 1.0), 0.0) + vec3(0.0, 0.10 * sin(t0 * 0.059 + 6.0 * turn), 0.05) + vec3(0.12, -0.2, 0.0) * gTerraIn.detail + vec3(0.0, 0.03, 0.02) * snare;
    // Every bar the folds lean another way, and the crystal is another solid.
    float turnA = 0.21 * t0 + 0.4 * gFree * sin(0.5 * t0);
    mat2 sa = rot(turnA);
    mat2 sb = rot(0.35 * sin(0.17 * t0) + 0.3 * gFree);
    gSpin = mat3(sa[0].x, 0.0, sa[0].y, 0.0, 1.0, 0.0, sa[1].x, 0.0, sa[1].y) * mat3(1.0, 0.0, 0.0, 0.0, sb[0].x, sb[0].y, 0.0, sb[1].x, sb[1].y);
    // Rolled as well, so its mirrors never stand upright.
    mat2 sc = rot(0.55 + 0.22 * sin(0.8 * way));
    gSpin = gSpin * mat3(sc[0].x, sc[0].y, 0.0, sc[1].x, sc[1].y, 0.0, 0.0, 0.0, 1.0);
    gAskew = rot(0.72);
    gTwistA = rot(0.22 * sin(1.3 * way) + 0.08 * sin(0.4 * t0) + 0.18 * (mid - 0.4) + 0.3 * gTerraIn.detail);
    gTwistB = rot(0.20 * sin(0.9 * way + 1.0) + 0.08 * sin(0.33 * t0) + 0.05 * snare);
    // Corners: five-fold ones make twelve arms, three-fold ones twenty. Faces: twenty, twelve or thirty to a solid.
    float arms = smoothstep(-0.35, 0.35, sin(1.1 * way + 2.0));
    gCorner = normalize(mix(vec3(0.5257, 0.0, 0.8507), vec3(0.0, 0.3568, 0.9342), arms)) * (0.98 + 0.06 * gFree);
    // Faces: the other kind of corner's, tipped back until they rise to a spike under every arm.
    float spike = 0.36 + 0.26 * sin(1.7 * way + 0.5) + 0.06 * kick;
    gFacet = normalize(mix(vec3(0.0, 0.3568, 0.9342), vec3(0.5257, 0.0, 0.8507), arms) - spike * gCorner);
    gCore = 0.42 - 0.22 * spike;
    gGrow = 2.62 + 0.42 * sin(1.9 * way + 1.0) + 0.22 * gFree;
    gDepth = clamp(3.0 + 1.6 * (gTerraIn.width - 0.5) + 0.35 * build - 0.7 * gFree + 0.6 * clamp(uFractal, 0.0, 1.0), 1.6, 4.6);
    gSize = 1.62 * (1.0 + 0.05 * low + 0.05 * kick + 0.22 * gFree);
    gAt = vec3(0.0, 1.75 + 0.45 * gFree + 0.05 * sin(0.8 * t0), 1.5 - 0.9 * gFree);
    gBox += 0.05 * sin(way * vec3(1.05, 0.8, 1.3) + vec3(0.0, 2.0, 4.0));
    gFolds = min(gFolds + 0.9 * build, 6.6);
    float reach = 2.0 * (gTerraIn.reach - 0.5);
    gNave = (2.0 + (reach > 0.0 ? 1.3 : 0.45) * reach - 0.35 * build + 0.55 * gFree - 0.9 * thick) * (1.0 + 0.04 * low);
    gHigh = 1.0 + (reach > 0.0 ? 0.9 : 0.35) * reach - 0.12 * build;
    gHue = 0.21 * SND_SECTION_GLIDE + 0.006 * t0 + 0.075 * way;
    gSat = smoothstep(0.0, 0.52, gTerraIn.tone);
    gWild = 1.0 + 4.0 * max(2.0 * gTerraIn.tone - 1.0, 0.0);
    tintSetup();
    gBeat = kick;
    gWave = 7.0 * (1.0 - clamp(SND_KICK_ENV, 0.0, 1.0));
    gCrack = clamp(0.10 + build * (0.60 - 0.35 * cos(2.1 * way)) + 0.9 * snare, 0.0, 1.0);
    gWring = 1.2 * gTerraWarp * sin(t0 * 0.2 + 0.7) + 3.0 * gTerraTwist + 0.25 * sin(t0 * 0.09);

    // It travels on the clock, not in steps.
    float go = 0.56 * t0;
    // The eye glides over the lake on the axis of the temple, never quite on it.
    float wide = min(uSceneView.x, 1.0);
    float path = uCamTravel * TERRA_TAU / 512.0;
    float yaw = 0.05 * sin(path * 9.0) + 0.17 * sin(0.8 * go);
    float dist = mix(6.0, 5.0, smoothstep(0.45, 1.0, wide)) * (1.0 - 0.12 * uCamDolly - 0.12 * uFrontLayer) + 0.75 * sin(0.95 * go + 2.0) - 0.7 * build + (reach > 0.0 ? 1.6 : 0.5) * reach;
    vec3 ro = vec3(sin(yaw) * dist, 1.35 + 0.95 * sin(0.7 * go + 1.0) + 0.08 * uCamPos.y, -cos(yaw) * dist);
    vec3 fw = normalize(vec3(0.0, mix(1.85, 1.60, wide) + 0.25 * gFree, 0.0) - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    rt = normalize(rt + vec3(0.0, 0.13 * sin(0.6 * go + 2.0), 0.0));
    mat3 m = mat3(rt, cross(fw, rt), fw);
    vec3 rd = normalize(m * camRayDir(uv));
    growSetup(ro, 3.0, true);
    vec3 eye = ro;
    vec3 look = rd;

    float px = 2.0 / (uResolution.y * uCamFocal);
    vec3 deep = mix(vec3(0.01, 0.12, 0.34), tint(gHue + 0.3) * 0.32, 0.35 * gSat);
    vec3 pale = vec3(0.62, 0.90, 1.0);
    vec3 heart = mix(vec3(1.0, 0.46, 0.22), tint(gHue + 0.75), 0.45);
    float fogK = 0.055 / gTerraReach;
    vec3 col = vec3(0.0);
    vec3 left = vec3(1.0);
    float glow = 0.0;
    float firstT = 1e4;
    for (int bounce = 0; bounce < 2; bounce++) {
        float floorT = rd.y < -1e-4 ? -ro.y / rd.y : 1e4;
        float t = bounce == 0 ? 0.25 : 0.02;
        bool hit = false;
        int budget = bounce == 0 ? GC_MAX_STEPS : 16;
        for (int i = 0; i < GC_MAX_STEPS; i++) {
            if (float(i) >= uSteps || i >= budget || t > GC_FAR || t > floorT) break;
            float d = world(ro + rd * t);
            if (d < (1.4 * px + 0.0009) * t) {
                hit = true;
                break;
            }
            // Light clings to the finest lace the ray goes past.
            glow += left.x * exp(-26.0 * d) * exp(-0.12 * t) * exp(-3.0 * gTrap) * 0.05;
            t += max(d, 0.0025 * t);
        }
        bool onLake = !hit && t > floorT;
        // Out of steps inside the lace is lace, not sky.
        if (!hit && !onLake && t < GC_FAR) hit = true;
        if (onLake) t = floorT;
        if (bounce == 0) firstT = t;
        vec3 p = ro + rd * t;
        vec3 c = vec3(0.0);
        if (onLake) {
            c = lake(p, rd, bounce == 0 ? t : t + firstT, px, deep);
            c *= 0.35 + 0.65 * clamp(world(p + vec3(0.0, 0.12, 0.0)) / 0.10, 0.0, 1.0);
            c += tint(gHue + 0.1) * max(terraShock(length(p.xz - vec2(0.0, 0.6)), clamp(kick, 0.0, 1.0), 7.0, 2.2), 0.0) * 0.8;
        } else if (!hit) {
            c = outside(rd);
        } else {
            vec3 n = vec3(0.0);
            float e = 0.0014 + 0.0009 * t;
            float what = 0.0;
            float rib = 1.0;
            float trap = 0.0;
            for (int i = min(int(uSpawn), 0); i < 4; i++) {
                vec3 k = 0.5773 * (2.0 * vec3((((i + 3) >> 1) & 1), ((i >> 1) & 1), (i & 1)) - 1.0);
                n += k * world(p + e * k);
                what = max(what, gWhat);
                rib = min(rib, gEdge);
                trap += 0.25 * gTrap;
            }
            n = normalize(n + 1e-5);
            float open = clamp(world(p + n * 0.16) / 0.115, 0.0, 1.0);
            float open2 = clamp(world(p + n * 0.55) / 0.40, 0.0, 1.0);
            float ao = (0.30 + 0.70 * open) * (0.40 + 0.60 * open2);
            float rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
            vec3 key = normalize(vec3(0.25, 0.9, -0.55));
            float dif = max(dot(n, key), 0.0);
            float back = max(dot(n, normalize(vec3(0.0, 0.35, 1.0))), 0.0);
            vec3 r = reflect(rd, n);
            vec3 into = refract(rd, n, 0.76);
            // The trap, on a log scale: a number for how far down the ornament this is.
            float shell = clamp(-0.5 * log2(max(trap, 0.002)), 0.0, 5.0);
            float band = sndSpectrum(clamp(0.06 + 0.17 * shell, 0.0, 0.95)) * gPulse;
            vec3 hueAt = tint(gHue + gWild * (0.13 * shell + 0.10 * dot(n, into)) + 0.16 * p.y + 0.05 * p.z);
            // Ice: deep where it is thick, pale where the light comes through an edge.
            float veins = abs(dot(sin(1.9 * (p + 0.12 * into) * 2.3 + 1.0), cos((p.zxy + 0.12 * into.zxy) * 5.1)));
            float veins2 = abs(dot(sin(2.6 * (p + 0.34 * into) * 1.7), cos((p.yzx + 0.34 * into.yzx) * 3.3)));
            float sheets = (1.0 - smoothstep(0.0, 0.07 + 0.01 * t, veins)) + 0.6 * (1.0 - smoothstep(0.0, 0.12 + 0.01 * t, veins2));
            c = mix(deep, mix(vec3(0.10, 0.52, 0.80), hueAt, 0.90 * gSat) * (0.35 + 0.42 * shell), 0.55 + 0.45 * open2 + 0.25 * back);
            c *= 0.45 + 0.95 * dif + 0.60 * back;
            c += pale * sheets * 0.16 * open2;
            // Inlay: thin bright lines where the trap crosses whole numbers, each shell's lit by its band.
            float line = abs(fract(shell * 3.0 + 0.10 * t0) - 0.5) * 2.0;
            c += hueAt * smoothstep(0.80, 1.0, line) * (0.12 + 1.5 * band) * exp(-0.10 * t);
            vec3 lamp = vec3(0.0);
            if (what > 0.5) {
                // The crystal: clear facets, each splitting the light its own way, lines of light along the nested
                // edges, and the heart shining out from the middle.
                vec3 q = p - gAt;
                float out1 = length(q) / gSize;
                vec3 split = tint(gHue + 0.42 * dot(n, vec3(0.7, 0.9, -0.5)) + 0.75 * out1 + 0.12 * shell);
                vec3 deepIn = outside(normalize(vec3(into.x, abs(into.y), abs(into.z) + 0.2)));
                vec3 ice = split * split * (0.12 + 0.95 * dif * dif + 0.7 * back) * 1.2 + deepIn * split * 0.5 + pale * rim * 0.30;
                float edge = 1.0 - smoothstep(0.002, 0.007 + 1.2 * px * t, rib);
                ice += tint(gHue + 0.5 + 0.2 * shell) * edge * (0.55 + 1.6 * band);
                // Its heart lights every hollow from within, so none is a dark hole.
                lamp = mix(heart, split, 0.35) * exp(-3.0 * out1 * out1) * (0.75 + 1.5 * gBeat + 0.6 * build);
                c = mix(c, ice, 0.9);
            }
            vec3 sky = outside(vec3(r.x, abs(r.y), abs(r.z)));
            c += sky * (0.06 + 0.60 * rim) * open2;
            c += vec3(1.0) * pow(max(dot(r, normalize(vec3(0.15, 0.75, 0.6))), 0.0), 40.0) * 0.7 * open;
            c += step(0.984, terraHash3(floor(p * 58.0) + 300.0)) * hat * exp(-0.18 * t) * 1.3 * open;
            c = c * ao + lamp * (1.6 - ao);
            float w = length(p - gAt) - gWave;
            c += tint(gHue + 0.15 * shell) * gBeat * exp(-2.2 * w * w) * (0.35 + 0.5 * smoothstep(0.5, 1.0, line));
            c = mix(c, mix(vec3(0.05, 0.20, 0.42), tint(gHue + 0.68 + 0.03 * t) * 0.50, 0.75 * gSat), 1.0 - exp(-max(t - 3.0, 0.0) * fogK));
        }
        col += left * c;
        if (!onLake || bounce == 1) break;
        vec3 n = vec3(0.0, 1.0, 0.0);
        n.xz += 0.030 * (vec2(terraNoise(p.xz * 5.0 + 20.0), terraNoise(p.zx * 5.0 + 60.0)) - 0.5);
        n = normalize(n);
        left *= (0.30 + 0.68 * pow(1.0 - max(dot(n, -rd), 0.0), 3.0)) * vec3(0.85, 0.95, 1.0);
        rd = reflect(rd, n);
        ro = p + n * 0.01;
    }
    col += mix(pale, tint(gHue + 0.3), 0.7) * min(glow, 1.2) * 0.75;

    // Life: gems of ice that grow, hang and fold up.
    if (uLife > 0.0) {
        for (int b = 0; b < 3; b++) {
            if (!growBorn(b)) continue;
            vec3 c = eye + m * vec3(uBirths[2 * b].xy * 1.1, 3.2);
            float s = terraSphere(eye, look, c, 0.6 * growBirthScale(uBirths[2 * b], uBirths[2 * b + 1]));
            if (s <= 0.0 || s > firstT) continue;
            vec3 n = normalize(eye + look * s - c);
            vec3 facet = normalize(floor(n * 2.5) + 0.5);
            float rim = pow(1.0 - max(dot(n, -look), 0.0), 2.0);
            col = mix(col, tint(gHue + dot(facet, vec3(0.3, 0.5, 0.2))) * (0.4 + 0.5 * abs(facet.y)) + 0.6 * rim, 0.35 + 0.5 * rim);
        }
    }
    float snow = terraMotes(uv, t0, vec2(0.05 + 0.3 * SND_STEREO_PAN, -0.10), 0.14 + 0.14 * gFree);
    col += vec3(0.8, 0.93, 1.0) * snow * 0.28;
    col *= 0.94 + 0.14 * SND_INTENSITY;
    col = col / (1.0 + 0.20 * col) * 1.15;
    col = max(mix(vec3(dot(col, vec3(0.25, 0.6, 0.15))), col, 1.0 + 0.45 * gSat + 0.08 * (gWild - 1.0)), 0.0);
    // Energy is for the reactions: grade() lifts the light with it, and most of that is taken back.
    col /= 1.0 + 0.85 * max(uIntensity - 1.0, 0.0);
    fragColor = vec4(grade(col), 1.0);
}
