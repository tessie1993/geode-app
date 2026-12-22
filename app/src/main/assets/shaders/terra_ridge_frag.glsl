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

// Terrain Ridge: the range that breaks open on its own fractal heart.
//
// Fractal family: SPHERE INVERSION (a 3D Apollonian body, its plane section as
// lace) in a land grown with faceted branching folds.
//
// One living land under one number, its CURVATURE (gBend):
//
//   0          a wide plain of carved ridges flowing outward from every hill
//   negative   the land curls up at the edges, closes overhead, and the far
//              growths hang from the sky: the hollow world of a build
//   positive   it goes through the other way, the ground drops off on every
//              side, and it is a small planet seen from space. Its crust tears
//              open in turning arms over nested spheres inside spheres
//
// Nothing is cut or crossfaded between those: every point of the land is laid
// out by azimuth and arc length round the point under the flight (rgBend), and that
// layout is defined, and smooth, for every curvature. The flight only slides
// the pattern under it, so the planet rolls and the hollow turns.
//
// THE GROWTHS. What stands on the land is one branching fold (rgGrowth) read
// at a different place in its space of forms at every station: a sphere flake,
// a Pythagoras tree, an arch curve, a ringed Cantor column, a logarithmic
// spiral, a snow crystal, a Cayley tree, a closing Sierpinski bud, and
// everything between two of those. Their solids run between ball and
// octahedron and their limbs between round and square. No two in sight are the
// same, each slides slowly into its neighbour's form, and its foot is melded
// with the ground rather than stood on it.
//
// THE LACE. One circle-inversion fractal in the plane (rgLace) is carved into
// everything: along the ridges, round the ornaments, and, wrapped conformally
// by log radius and angle, through the sky. It is cut off at the
// pixel, so closer always shows more and never sparkles.
//
// THE HEART. The same inversion in space (rgHeart), cut to a ball inside the
// planet: spheres packed between spheres, a burning octahedron at the middle.
// Its one constant runs with the music, and all of it re-packs as that moves.
//
// THE SEED. A pierced solid turning in a pierced solid round a burning crystal: the
// plain's sun, the middle of the hollow, the planet's moon.
//
// ---- audio ------------------------------------------------------------------
//
//   kick     a ring of raised ground runs out from under you (over the
//            planet's crust, out from the tear)
//   snare    the tear snaps half shut; every growth flexes its branches open
//   hats     light runs through the lace
//   bass     the ridges stand up out of the hills; the heart re-packs
//   mid      the growths sway, the Seed's windows widen
//   chroma   each growth has one note of the twelve and glows while it sounds
//   build    bar by bar: the land curls up, closes overhead, the growths branch
//            again, the Seed swells, everything runs; the inks turn over with it
//   drop     the world turns inside out into the planet and the crust tears open;
//            from bar to bar the heart goes on into another packing
//   section  picks the ink colours and how many arms the tear has and the sky folds into
//
// The curvature also wanders on its own slow clock, so a song with no marked
// drop still travels between round, flat and hollow.
//
// ---- controls ---------------------------------------------------------------
//
//   k0 PULSE    Heartbeat    how hard kick, snare and bass move the land
//   k1 TEXTURE  Carved Lace  bare smooth ink to fractal lace cut into everything
//   k2 FLOW     Melting      land and growths stand still, or swim, sag and drip
//   k3 TONE     Opal Glow    matt ink to glowing, colour-sliding opal
//   k4 BUILD    Split The World  a flat land asleep to a planet torn open
//   k5 SPACE    World Curl   the closed hollow, through the plain, to a round world
//
// Speed is in uTime. Complexity (uMorph) adds a branching to the growths and
// Fractal another and a finer lace; Chaos (uWarp, uTurbulence, uTwist) braids
// the ground plane and wrings the growths; Energy (uIntensity) scales every
// reaction. Spawn divides each growth in two; Front and Back layer swell the
// near and the far ones; Life's births bud small moons off the Seed. Detail
// (uSteps) is the march and, when low, one branching fewer.

#define RG_MAX_STEPS 110
#define RG_FAR 29.0
/** One growth per station: columns this wide, staggered, and stations this far apart along the flight (512 / 5.12 is whole). */
#define RG_COLUMN 4.6
#define RG_STATION 5.12
/** The planet's radius at full wake. */
#define RG_PLANET 2.7
/** No land or growth stands higher than this over the ground. */
#define RG_TOP 3.9

#define M_LAND 0
#define M_GROWTH 1
#define M_SEED 2
#define M_HEART 3

// ---- this frame -------------------------------------------------------------
float gBend;     // curvature: < 0 hollow, 0 flat, > 0 planet
float gWake;     // 0..1, how far the world has become the planet
float gCurl;     // 0..1, how far it has closed overhead
float gShut;     // the same, and nothing once it has turned out into the planet
float gFin;      // height of the travelling ridges
float gFlow;     // the ridges' phase
float gStir;     // how far the ground plane swims
float gMelt;     // 0..1, how far things sag into one another
float gKick;     // the kick's envelope
float gSnap;     // the snare's
float gOpen;     // how far the crust is torn, 0 whole
float gRift;     // signed distance (about) to the tear's edge along the ground, inside < 0
float gPack;     // the heart's one constant
float gHeartR;   // its radius
mat3 gHeartTurn;
float gPetals;
float gHue;
float gMid;
float gLevels;   // the growths' branchings, fractional: the last one fades in
float gLaceAmt;
float gSheen;
float gBuds;     // the growths' size
float gStep;     // the march's share of a height: less on steeper land
float gFoot;     // the height the growths branch from
float gTop;      // the land's own ceiling this frame
vec2 gGaze;      // where the tear's middle sits
vec3 gSeed;      // where the Seed hangs
float gSeedR;
bool gNearSeed;   // this ray meets that bound
float gSeedReach; // the Seed's bound, in its radii
vec3 gSeedForm;  // the Seed: which solid, how much of it, window radius
mat2 gSpinA;
mat2 gSpinB;

// ---- what the last map() call found ------------------------------------------
int gMat;
vec3 gQ;         // the growth's nearest ornament's own space, the Seed's, or the heart's (nearest pass, log scale, 1 at the crystal)
vec2 gLevel;     // how many branchings in, and ornament (1) or stem (0)
float gId;       // the station's place in the space of forms
float gMeld;     // 0..1, how much of the other of land and growth is in this point
vec2 gPhase;     // the land's contour phase and its hill, at the last height read
vec2 gG;         // arc-length ground position round the point under the flight

mat2 rgRot(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, s, -s, c);
}

float rgSmin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

/**
 * The bend: world p to (arc-length x, height, arc-length z) over ground of
 * curvature gBend touching y = 0 at the origin. Written so that both terms stay
 * finite through zero: height is the difference of two radii with the big
 * parts cancelled by hand, arc length an angle over the curvature.
 */
vec3 rgBend(vec3 p) {
    float k = gBend;
    float r = length(p.xz);
    float a = 1.0 + k * p.y;
    float m = k * dot(p, p) + 2.0 * p.y;
    float h = m / (sqrt(max(1.0 + k * m, 0.0)) + 1.0);
    float s = abs(k) < 1e-3 ? r / max(a, 0.05) : atan(k * r, a) / k;
    vec2 g = r > 1e-4 ? p.xz * (s / r) : p.xz;
    return vec3(g.x, h, g.y);
}

/**
 * Where the ray is under height H of the bent ground: (enter, exit), enter > exit for never. Height H is the
 * set k |p|^2 + 2 y = H (2 + k H), a quadratic along the ray for any curvature.
 */
vec2 rgShell(vec3 ro, vec3 rd, float H) {
    float k = gBend;
    float c = k * dot(ro, ro) + 2.0 * ro.y - H * (2.0 + k * H);
    float b = k * dot(ro, rd) + rd.y;
    // k t^2 + 2 b t + c < 0
    float disc = b * b - k * c;
    if (disc < 0.0) return k > 0.0 ? vec2(1.0, -1.0) : vec2(0.0, RG_FAR);
    float q = -b - (b < 0.0 ? -1.0 : 1.0) * sqrt(disc);
    float t0 = c / (abs(q) < 1e-6 ? 1e-6 : q);
    float t1 = abs(k) < 1e-5 ? (b < 0.0 ? 1e4 : -1e4) : q / k;
    vec2 t = vec2(min(t0, t1), max(t0, t1));
    if (k >= 0.0 || abs(k) < 1e-5) {
        // Convex: under it between the roots.
        if (t.y < 0.0) return vec2(1.0, -1.0);
        return vec2(max(t.x, 0.0), min(t.y, RG_FAR));
    }
    // Hollow: over it (nearer the middle) between the roots, and the eye may start on either side.
    if (c < 0.0) return vec2(0.0, RG_FAR);
    return vec2(t.x > 0.0 ? t.x : max(t.y, 0.0), RG_FAR);
}

/**
 * Value noise on lib_terra's own lattice and tile (TERRA_CELLS, both ways), its four corners hashed together
 * from two shared terms each: the march reads the land some fifty times a pixel, so this is most of the frame.
 */
float rgNoise(vec2 q) {
    vec2 i = floor(q);
    vec2 f = q - i;
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    vec4 c = mod(vec4(i, i + 1.0), TERRA_CELLS);
    c = fract(c * vec4(0.1193, 0.1427, 0.1193, 0.1427)) * vec4(41.3, 29.7, 41.3, 29.7) + 5.71;
    vec4 h = fract(c.xzxz * c.yyww * 0.7317 + c.xzxz * 0.319);
    vec2 r = mix(h.xz, h.yw, u.x);
    return mix(r.x, r.y, u.y);
}

/** Contour phase of the ridges: loops of level lines round every hill. x: phase, y: the hill itself. */
vec2 rgPhase(vec2 xz) {
    vec2 q = terraWrap(terraChaos(terraWrap(xz))) * TERRA_FREQ;
    // A slow stir, 20 and 53 whole turns to the tile, so the loops swim and never sit on the lattice.
    float t = terraTime();
    vec4 w = sin(vec4(q.yx, q.yx) * vec4(TERRA_TAU * 20.0 / TERRA_CELLS, 1.17, TERRA_TAU * 53.0 / TERRA_CELLS, 2.7)
                 + t * vec4(0.23, -0.19, -0.31, 0.27));
    q += gStir * (0.42 * w.xy + 0.16 * w.zw);
    float hill = rgNoise(q) * 0.66 + rgNoise(TERRA_OCT * q + vec2(17.0, 5.0)) * 0.34;
    return vec2(hill * 7.5 - gFlow, hill);
}

/** Signed distance (about) to the edge of the tear: arms that wind round its middle, turning. */
float rgTear(vec2 g) {
    vec2 q = g - gGaze;
    float r = length(q);
    float n = 3.0 + mod(gPetals, 3.0);
    float a = atan(q.y, q.x);
    float reach = 1.60 + 0.42 * cos(n * a + 1.7 * r - terraTime() * 0.45) + 0.16 * cos((n + 1.0) * a - 3.0 * r + terraTime() * 0.7);
    return clamp((r - reach * gOpen * 1.15) * 0.6, -1.0, 4.0);
}

/** The land's height at ground offset g, with the kick's ring and the tear's swollen lips. Leaves gPhase and gRift. */
float rgLand(vec2 g) {
    vec2 f = rgPhase(g + uCamPos.xz);
    gPhase = f;
    float c = 0.5 + 0.5 * cos(TERRA_TAU * f.x);
    float h = gTerraRelief * (1.5 * f.y * f.y + gFin * c * c * (0.4 + f.y));
    float s = length(g);
    float ring = gKick <= 0.001 ? 0.0 : mix(0.3, 0.45, gCurl) * terraShock(s, min(gKick, 1.0), mix(16.0, 5.0, gWake), 1.1);
    if (gWake > 0.01) {
        gRift = rgTear(g);
        // The range draws back from the tear: two swollen folds round it, wild country beyond.
        vec2 fold = (vec2(gRift) - vec2(0.16, 0.55)) * vec2(5.0, 4.6);
        fold = exp(-fold * fold);
        h = mix(h, mix(0.26 * fold.x + 0.16 * fold.y, h * 0.8, smoothstep(0.45, 1.3, gRift)), gWake);
    }
    return h + ring;
}

/**
 * The Seed: a carved ball turning inside a carved ball round a burning crystal. Each shell is pierced at the
 * twelve points of the icosahedron, found by folding space through its mirror planes, and drifts between
 * ball, dodecahedron and icosahedron; the windows widen with the mids until only a lattice is left.
 */
float rgSeedDist(vec3 p) {
    const vec3 nc = vec3(-0.5, -0.809017, 0.309017);
    const vec3 five = vec3(0.525731, 0.0, 0.850651);
    const vec3 three = vec3(0.0, 0.356822, 0.934172);
    vec3 p0 = p;
    float d = (dot(abs(p.yzx * mat3(0.8, 0.6, 0.0, -0.6, 0.8, 0.0, 0.0, 0.0, 1.0)), vec3(0.57735)) - 0.24) * 1.1;
    float k = 1.0;
    for (int i = 0; i < 2; i++) {
        p.xz = gSpinA * p.xz;
        p.xy = gSpinB * p.xy;
        vec3 q = abs(p);
        for (int j = 0; j < 3; j++) {
            q -= 2.0 * min(0.0, dot(q, nc)) * nc;
            q.xy = abs(q.xy);
        }
        float l = length(q);
        float a5 = dot(q, five);
        float solid = mix(l - 1.12, mix(a5 - 1.06, dot(q, three) - 1.08, gSeedForm.x), gSeedForm.y);
        float off = sqrt(max(l * l - a5 * a5, 0.0)) - gSeedForm.z;
        float shell = max(abs(solid) - 0.05, -off);
        float lip = length(vec2(off - 0.02, solid)) - 0.07;
        d = min(d, min(shell, lip) * k);
        // The ball within reaches no further than 0.8.
        if (length(p0) - 0.8 > d) break;
        p = p.yzx / 0.58;
        k *= 0.58;
    }
    if (uLife > 0.0) {
        // Life: each birth is a small moon drawn out of the shell and taken back into it.
        for (int b = 0; b < 3; b++) {
            vec4 at = uBirths[2 * b];
            if (at.w > 0.0) d = rgSmin(d, length(p0 - at.xyz / max(length(at.xyz), 0.1) * 1.75) - 1.1 * min(at.w, 0.45), 0.45);
        }
    }
    return d * 0.9;
}

/**
 * The heart: space folded into one cell and turned inside out through a sphere, over and over, cut to a ball;
 * what is solid is each generation's floor. p in units of its radius. Leaves gQ.
 */
float rgHeart(vec3 p) {
    vec3 z = p * 2.9 + vec3(1.0, 0.86, 1.0);
    float k = 1.0;
    float near = 1e3;
    for (int i = 0; i < 6; i++) {
        z = 2.0 * fract(0.5 * z + 0.5) - 1.0;
        float r2 = max(dot(z, z), 1e-3);
        near = min(near, r2);
        float m = gPack / r2;
        z *= m;
        k *= m;
    }
    float r = length(p);
    float d = max(0.27 * min(abs(z.y), length(z.xz)) / (k * 2.9) - 0.002, r - 1.0);
    float crystal = dot(abs(p), vec3(0.57735)) - 0.20;
    gQ = vec3(sqrt(near), log(k), step(crystal, d));
    return min(d, crystal);
}

// ---- the growths ------------------------------------------------------------
//
// The space of forms: eight recipes for one fold, met in this order round a
// ring, any place between two of them a form of its own.
//   A: where a branch ends (x, y, z), how far the next leans off it
//   B: the turn about the branch, the next one's scale, the stem's radius, the ornament's ring radius
//   C: the ornament's own radius, its flattening, and how far off the mirror planes across x and z stand (0: a full fold)
const vec4 RG_A[8] = vec4[8](
    vec4(0.00, 1.15, 0.00, 0.80),    // sphere flake
    vec4(0.10, 0.80, 0.00, 0.48),    // Pythagoras tree
    vec4(0.62, 0.95, 0.00, -0.75),   // arch curve
    vec4(0.00, 0.85, 0.00, 0.20),    // ringed column
    vec4(0.34, 0.62, 0.00, 0.86),    // logarithmic spiral
    vec4(0.36, 0.62, 0.30, 0.12),    // snow crystal
    vec4(0.00, 0.80, 0.00, 1.02),    // Cayley tree
    vec4(0.44, 0.50, 0.44, -0.52));  // closing Sierpinski bud
const vec4 RG_B[8] = vec4[8](
    vec4(0.80, 0.46, 0.13, 0.00),
    vec4(0.90, 0.68, 0.15, 0.00),
    vec4(0.10, 0.62, 0.15, 0.10),
    vec4(0.78, 0.60, 0.07, 0.40),
    vec4(0.24, 0.83, 0.20, 0.08),
    vec4(0.55, 0.58, 0.08, 0.00),
    vec4(0.60, 0.64, 0.15, 0.00),
    vec4(0.10, 0.70, 0.12, 0.04));
const vec4 RG_C[8] = vec4[8](
    vec4(0.72, 2.00, 0.00, 0.00),
    vec4(0.13, 1.00, 0.00, 60.0),
    vec4(0.20, 0.80, 60.0, 60.0),
    vec4(0.08, 0.80, 0.00, 0.00),
    vec4(0.20, 1.00, 60.0, 60.0),
    vec4(0.22, 0.34, 0.00, 0.00),
    vec4(0.18, 1.30, 0.00, 0.00),
    vec4(0.24, 0.60, 60.0, 60.0));

/** How far a branch and all that grows from it ever reach from its root, for each form and its way to the next. */
const float RG_REACH[8] = float[8](2.12, 2.56, 2.45, 2.11, 2.02, 1.82, 2.27, 2.27);

// The recipe in hand. A ray stays beside one station for many steps, so it is looked up when the station changes.
float gForm = -1.0;
vec4 gA;
vec4 gB;
vec4 gC;
mat2 gTilt;
float gReach;
mat2 gTurn;
float gFacet;    // 0 round solids and limbs, 1 octahedra and square bars

void rgRecipe(float form) {
    gForm = form;
    float t = terraTime();
    float at = floor(form);
    int i0 = int(at) & 7;
    int i1 = (i0 + 1) & 7;
    float f = smoothstep(0.22, 0.78, form - at);
    gA = mix(RG_A[i0], RG_A[i1], f);
    gB = mix(RG_B[i0], RG_B[i1], f);
    gC = mix(RG_C[i0], RG_C[i1], smoothstep(0.495, 0.505, form - at));
    gReach = RG_REACH[i0] + 0.1;
    gTilt = rgRot(gA.w + 0.22 * gSnap + 0.10 * sin(t * 0.6 + form * 4.0) * (0.5 + gMid));
    gFacet = 0.62 + 0.38 * sin(form * 2.36 + 2.2);
    gTurn = rgRot(-gB.x - 0.12 * sin(t * 0.37 + form));
}

/** How far round and how high each form and its way to the next ever reach, swaying included. */
const vec2 RG_SIZE[8] = vec2[8](vec2(1.25, 2.15), vec2(1.40, 2.60), vec2(1.20, 2.55), vec2(1.80, 2.15),
                                vec2(1.80, 1.75), vec2(1.45, 1.90), vec2(1.70, 1.90), vec2(1.70, 2.10));

/**
 * One growth in its own space, its foot at the origin, about 1.5 round and up to 2.6 tall: a stem, an
 * ornament at its end, then space folded and turned there and the same again smaller, each melded into the
 * last. `form` 0..8 is the place in the space of forms. Sets gQ and gLevel.
 */
float rgGrowth(vec3 p, float form, float levels) {
    if (form != gForm) rgRecipe(form);
    float t = terraTime();
    vec4 A = gA;
    vec4 B = gB;
    vec4 C = gC;
    // Melting: wax sags outward and the whole column wavers; Chaos wrings it.
    float r2 = dot(p.xz, p.xz);
    p.y += gMelt * 0.30 * r2;
    p.xz += (0.05 + 0.20 * gMelt + 0.10 * gMid) * p.y * vec2(sin(p.y * 1.7 - t * 0.9 + form * 5.0), cos(p.y * 1.4 - t * 0.7 + form * 3.0)) * 0.6;
    if (gTerraWarp > 0.0) p.xz = rgRot(gTerraWarp * (0.7 + gTerraTwist) * 0.5 * p.y) * p.xz;
    // Spawn: the growth divides, two halves drawing apart.
    if (uSpawn > 0.0) p.x = sqrt(p.x * p.x + 0.01) - 0.75 * min(uSpawn, 1.0);

    // The first fold is about the axis itself, in thirds, so arches, spirals and buds come as triads and sixes.
    const vec2 third = vec2(0.8660254, -0.5);
    p.z = abs(p.z);
    p.xz -= 2.0 * min(0.0, dot(p.xz, third)) * third;
    p.z = abs(p.z);
    vec3 end = A.xyz;
    float inv = 1.0 / dot(end, end);
    float meld = 0.12 - 0.07 * gFacet + 0.30 * gMelt;
    float k = 1.0;
    float d = 1e3;
    for (int i = 0; i < 7; i++) {
        float w = clamp(levels - float(i), 0.0, 1.0);
        if (w <= 0.0) break;
        // The first stem runs on down into the ground.
        float u = clamp(dot(p, end) * inv, i == 0 ? -1.3 : 0.0, 1.0);
        vec3 sp = abs(p - end * u);
        float stem = mix(length(sp), max(sp.x, max(sp.y, sp.z)), 0.8 * gFacet) - B.z * (1.15 - 0.45 * max(u, 0.0)) * w;
        vec3 q = p - end;
        // A ball or a ring of round section, or the octahedron or the diamond-cut ring standing in it.
        vec2 rim = vec2(mix(length(q.xz), 0.75 * (abs(q.x) + abs(q.z)), gFacet) - B.w, q.y * C.y);
        float orn = (mix(length(rim), 0.75 * (abs(rim.x) + abs(rim.y)), gFacet) - C.x * w) / max(1.0, 0.72 * C.y);
        float e = min(stem, orn) * k;
        if (e < d) {
            gQ = q / (C.x + B.w);
            gLevel = vec2(float(i), step(orn, stem));
        }
        d = rgSmin(d, rgSmin(stem, orn, meld) * k, meld * k);
        // Nothing that grows from here on reaches further than gReach: past that it cannot be nearer.
        if (length(q) * k - gReach * B.y * k > d + 0.05) break;
        // Fold where the branch ends, turn about it, lean, and go again.
        q.x = abs(q.x + C.z) - C.z;
        q.z = abs(q.z + C.w) - C.w;
        q.xz = gTurn * q.xz;
        q.xy = gTilt * q.xy;
        p = q / B.y;
        k *= B.y;
    }
    return d * 0.8;
}

float rgMap(vec3 p) {
    vec3 b = rgBend(p);
    vec2 g = b.xz;
    float h = b.y;
    // In the hollow a unit of arc shrinks toward the middle; on the planet it only grows.
    float sc = clamp(1.0 + gBend * h, 0.25, 1.0);
    gMat = M_LAND;
    gMeld = 0.0;
    gG = g;
    // This station's growth. The number along the ring of forms steps by one along the flight and by three
    // across it, plus a place of the station's own, so nothing in sight is the same as anything else.
    // The planet is small, so its stations draw in.
    float pack = mix(1.0, 1.55, gWake);
    vec2 w = g * pack + uCamPos.xz;
    float col = floor(w.x / RG_COLUMN + 0.5);
    float z = mod(w.y + 0.5 * RG_STATION * mod(col, 2.0), TERRA_PERIOD);
    float row = floor(z / RG_STATION);
    vec2 lp = vec2(w.x - col * RG_COLUMN, z - (row + 0.5) * RG_STATION);
    float id = terraHash(vec2(col, row));
    vec2 q = (lp - 0.8 * (vec2(id, fract(id * 17.3)) - 0.5)) / pack;
    vec2 gc = g - q;
    float s = length(gc);
    // They sink out of the flight's way and into the tear, and grow again behind it.
    float size = gBuds * (1.0 + 0.25 * fract(id * 31.7)) * mix(1.0, 0.70, gWake);
    size *= 1.0 + 0.45 * mix(uFrontLayer, uBackLayer, smoothstep(5.0, 13.0, s));
    size = min(size, 1.25) * smoothstep(mix(1.2, 2.0, gWake), mix(3.4, 2.9, gWake), s) * smoothstep(RG_FAR, RG_FAR * 0.72, s);
    float form = mod(row + 3.0 * col + 0.45 * id + 0.02 * terraTime(), 8.0);
    vec2 reach = RG_SIZE[int(form) & 7] * size + vec2(0.3 * gMelt + 0.75 * uSpawn, 0.0);
    float bound = size > 0.05 ? max(length(q) - reach.x, h - gFoot - reach.y) : 1e3;

    // The land, unless this is clear above it. The growths root at one depth instead of asking for the ground
    // under their own foot, a second reading of the field at every step beside one.
    float d = h > gTop + 0.3 ? h - gTop : (h - rgLand(g)) * gStep;
    // The tear goes straight down through the crust, and under the crust is the heart.
    if (gOpen > 0.01 && h < gTop + 0.3) d = max(d, max(-gRift, -(h + 0.45)));

    // Past the station's own growth, no further than just over the border.
    float edge = max(min(0.5 * RG_COLUMN - abs(lp.x), 0.5 * RG_STATION - abs(lp.y)), 0.0) / pack + 0.35;
    float crowd = min(edge, bound);
    float k = (0.30 + 0.45 * gMelt) * size;
    // Out of reach of its foot's meld it changes nothing.
    if (bound < min(0.08, d + k)) {
        float c = rgGrowth(vec3(q.x, h - gFoot, q.y) / size, form, gLevels - (1.6 + gShut) * smoothstep(4.0 - 0.8 * gShut, 12.0 - 3.0 * gShut, s)) * size;
        gId = form;
        // Melded at the foot: the inks run into each other there.
        gMeld = clamp(0.5 - 0.5 * abs(c - d) / k, 0.0, 0.5);
        if (c < d) gMat = M_GROWTH;
        d = rgSmin(d, c, k);
        crowd = edge;
    }
    d = min(d, max(crowd, h - RG_TOP));
    d *= sc;

    if (gOpen > 0.01) {
        vec3 c = p + vec3(0.0, 1.0 / gBend, 0.0);
        float hd = length(c) - gHeartR;
        if (hd < min(d, 0.05)) {
            vec3 land = gQ;
            hd = rgHeart(gHeartTurn * c / gHeartR) * gHeartR;
            if (hd > d) gQ = land;
        }
        if (hd < d) {
            d = hd;
            gMat = M_HEART;
            gMeld = 0.0;
        }
    }

    // The Seed, only for a ray that meets its ball, and its folds only where nothing else is nearer than that.
    float sd = gNearSeed ? length(p - gSeed) - gSeedReach * gSeedR : 1e3;
    if (sd < min(d, 0.06)) sd = rgSeedDist((p - gSeed) / gSeedR) * gSeedR * 0.8;
    if (sd < d) {
        d = sd;
        gMat = M_SEED;
        gMeld = 0.0;
        gQ = (p - gSeed) / gSeedR;
    }
    return d;
}

// ---- colour -----------------------------------------------------------------

/** The palette, deepened: inks rather than pastels. */
vec3 rgInk(float t) {
    vec3 c = clamp(terraPal(gHue + t), 0.0, 1.0);
    c = c * c * 0.92 + 0.02;
    return mix(c, vec3(dot(c, vec3(0.3, 0.5, 0.2))), 0.10);
}

/**
 * The lace: the plane folded back and forth into one cell and turned inside out through a circle, over and
 * over; what is drawn is each generation's circle. px is a pixel's size here: generations smaller than that
 * are never reached and the lines are never thinner. x: the line, 0..1; y: the smallest circle passed
 * through, 0..1 (its ink); z: how deep it went, 0..1.
 */
vec3 rgLace(vec2 p, float px) {
    float k = 1.0;
    float d = 1e3;
    float trap = 1.0;
    float deep = 0.0;
    float size = 1.28 + 0.10 * sin(terraTime() * 0.13);
    int n = 4 + int(2.5 * clamp(uFractal + 0.6 * gLaceAmt - 0.6, 0.0, 1.2));
    for (int i = 0; i < n; i++) {
        if (px * k > 0.35) break;
        p = 1.0 - 2.0 * abs(2.0 * fract(0.25 * p + 0.25) - 1.0);
        float r2 = max(dot(p, p), 1e-3);
        d = min(d, abs(sqrt(r2) - 0.93) / k);
        trap = min(trap, r2);
        float m = size / r2;
        p = p * m + vec2(0.31, -0.17);
        k *= m;
        deep = float(i + 1);
    }
    float wide = 0.013 * (0.6 + 0.4 * gLaceAmt * gLaceAmt);
    return vec3((1.0 - smoothstep(wide, wide + 1.5 * px + 0.006, d)) * min(wide * 2.0 / max(px, 1e-4), 1.0), sqrt(trap), deep / 6.0);
}

/**
 * The sky: rings of colour spreading from `ax`, folded into rays and overlaid with the lace, faint over the
 * plain and a full mandala round the planet. px: a pixel's angle.
 */
vec3 rgSky(vec3 rd, vec3 ax, float px) {
    float c = dot(rd, ax);
    vec3 u = normalize(cross(ax, abs(ax.y) > 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0)));
    vec3 v = cross(ax, u);
    float a = atan(dot(rd, v), dot(rd, u));
    // log tan of the half angle: equal steps outward are equal zooms.
    float lr = 0.5 * log((1.0001 - c) / (1.0001 + c));
    float t = terraTime();
    float n = gPetals;
    float wob = sin(a * n + 1.7 * sin(lr * 2.0 - t * 0.2)) * mix(0.10, 0.26, gWake) * (0.4 + 0.6 * gStir);
    float x = lr * mix(1.1, 1.5, gWake) + wob - t * 0.07 - 0.06 * gKick;
    float band = 0.5 + 0.5 * cos(TERRA_TAU * x);
    float e = 2.0 * n / TERRA_TAU;
    vec3 lace = rgLace(vec2(a, lr) * e + vec2(0.0, 0.8 * wob - 0.09 * t), e * px / sqrt(max(1.0 - c * c, 1e-3)));
    vec3 lo = rgInk(0.62 + 0.10 * x) * 0.16;
    vec3 hi = rgInk(0.86 + 0.12 * band + 0.10 * lace.z) * mix(0.60, 0.52, gWake);
    vec3 col = mix(lo, hi, band * band);
    col += rgInk(0.40 + 0.2 * band) * pow(0.5 + 0.5 * cos(TERRA_TAU * x * 4.0), 10.0) * 0.24 * gTerraEmit;
    col *= mix(1.0, 0.72 + 0.4 * lace.y, min(gLaceAmt, 1.0));
    col += rgInk(0.40 + 0.25 * band + 0.3 * lace.y) * lace.x * gLaceAmt * mix(0.16, 0.34, gWake) * gTerraEmit;
    // Light pooled round the axis, where the land meets it.
    col += rgInk(0.05) * 0.55 * exp(-max(1.0 - c, 0.0) * 7.0) * gTerraGlow * (1.0 - 0.6 * gWake);
    return col;
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t = terraTime();
    float kPulse = gTerraIn.emit;
    float kLace = gTerraIn.width;
    float kFlow = gTerraIn.level;
    float kTone = gTerraIn.tone;
    float kWake = 2.0 * gTerraIn.relief - 1.0;
    float kCurl = 2.0 * gTerraIn.reach - 1.0;
    float en = terraEnergy() * 2.0 * kPulse;
    float bass = clamp(0.6 * sndLevel(SND_BASS_ATT) + 0.4 * SND_BASS_PRESENCE, 0.0, 1.2);
    gMid = clamp(sndLevel(SND_MID_ATT) * min(en, 1.5), 0.0, 1.3);
    gKick = clamp(sndShaped(SND_KICK_ENV) * en, 0.0, 1.5);
    gSnap = clamp(sndShaped(SND_SNARE_ENV) * en, 0.0, 1.0);
    float hat = clamp(sndShaped(SND_HAT_ENV) * en, 0.0, 1.5);

    // Where the world is between hollow, flat and planet.
    float state = floor(SND_SECTION_STATE + 0.5);
    float bars = SND_SECTION_BARS + SND_BAR_PHASE;
    float b = gSong.build;
    b = b * b * (3.0 - 2.0 * b);
    // The build climbs by its bars, SND_BUILD_UP being full within the first: the plain bends as it is
    // announced; bars 1 to 3 close it overhead; the growths branch once more in bar 2; the Seed swells from
    // bar 3; everything starts to run in bar 4; and after that the last three breathe, four bars to a breath.
    float climb = state == 2.0 ? bars : 0.0;
    float breath = 0.5 - 0.5 * cos(TERRA_TAU * 0.25 * max(climb - 2.0, 0.0));
    float curl = 0.30 * b + (1.0 - 0.30 * b) * smoothstep(0.0, 3.2, climb);
    // On the drop's own frame the hollow is still there, and turns out over its first bar.
    if (state == 3.0) curl = 1.0 - smoothstep(0.1, 0.7, bars);
    gCurl = clamp(curl + max(-kCurl, 0.0) - max(kCurl, 0.0) * curl, 0.0, 1.0);
    gWake = clamp(max(gSong.drop * (1.0 + min(kWake, 0.0)), max(1.3 * kWake - 0.1, 0.0)), 0.0, 1.0);
    gShut = gCurl * (1.0 - gWake);
    float wake = gWake * gWake * (3.0 - 2.0 * gWake);
    float planet = RG_PLANET * (1.0 - 0.25 * kCurl);
    // Between builds the plain never rests: it heaves up into a round world's shoulder and sinks into a bowl.
    float heave = sin(t * 0.36) * 0.75 + 0.25 * sin(t * 0.13);
    gBend = mix(mix(0.030 + 0.058 * heave + 0.13 * max(kCurl, 0.0), -0.125 - 0.035 * breath, gCurl), 1.0 / planet, wake);

    gHeartR = max(1.0 / max(gBend, 0.05) - 0.12, 0.5);

    gStir = 0.25 + 1.5 * kFlow * kFlow + 0.375;
    gFlow = t * 0.10;
    // Things run together of themselves while the world is between two of its shapes.
    gMelt = clamp(1.7 * max(kFlow - 0.45, 0.0) + 1.6 * gWake * (1.0 - gWake) + 0.8 * gCurl * (1.0 - gCurl) + 0.45 * breath * smoothstep(2.6, 3.6, climb), 0.0, 1.0);
    gFin = min(0.13 + (0.38 * bass * min(en, 2.4) + 0.16 * gCurl), 0.78) * (1.0 + 0.8 * min(kWake, 0.0));
    gStep = 0.50 / ((1.0 + 1.6 * max(gFin - 0.28, 0.0)) * (0.55 + 0.45 * terraChaosLip()) * gTerraSteep * (0.7 + 0.3 * max(gStir, 1.0)));
    gTop = gTerraRelief * (1.3 + 1.3 * gFin) + 0.45 * gKick;
    gFoot = gTerraRelief * mix(0.55, 0.25, gWake);
    gLevels = clamp(4.0 + clamp(uMorph, 0.0, 1.0) + clamp(uFractal, 0.0, 1.0) + 2.0 * (kLace - 0.5) + smoothstep(1.0, 2.0, climb) - (uSteps < 80.0 ? 1.0 : 0.0), 2.0, 6.0);
    gLaceAmt = 2.0 * kLace;
    gSheen = 0.25 + 1.5 * kTone;
    gBuds = (0.90 + 0.25 * smoothstep(0.3, 1.6, climb) + 0.10 * gWake) * (1.0 + 0.75 * min(kWake, 0.0)) * (1.0 + 0.10 * gKick);
    gPetals = 5.0 + floor(gSong.sectionSeed * 4.0);
    gHue = 0.11 + 0.03 * sin(t * 0.031) + 0.13 * (gSong.sectionSeed - 0.5) + 0.03 * gSong.evolve + 0.055 * climb
         + (state == 3.0 ? 0.035 * bars : 0.0);
    gOpen = gWake * (1.0 - 0.45 * smoothstep(0.2, 0.9, gSnap)) * (0.86 + 0.14 * sin(t * 0.4)) * smoothstep(0.4, 1.0, gWake) * (1.0 + 0.3 * max(kWake, 0.0));
    // Its packing drifts, every bar of the drop goes on into another, and the bass presses it.
    float bar = state == 3.0 ? bars : 0.0;
    gPack = 1.10 + 0.13 * sin(t * 0.33 + 1.6 * bar) + 0.11 * bass * min(en, 1.6);
    gHeartTurn = mat3(1.0);
    gHeartTurn[0].xz = rgRot(t * 0.23)[0];
    gHeartTurn[2].xz = rgRot(t * 0.23)[1];
    float roll = 0.6 + 0.25 * sin(t * 0.21);
    gHeartTurn = mat3(1.0, 0.0, 0.0, 0.0, cos(roll), sin(roll), 0.0, -sin(roll), cos(roll)) * gHeartTurn;
    gGaze = 0.30 * vec2(sin(t * 0.43), cos(t * 0.31));
    gSpinA = rgRot(t * 0.45);
    gSpinB = rgRot(t * 0.31 + 1.0);
    gSeedForm = vec3(0.5 + 0.5 * sin(t * 0.37), 0.5 + 0.5 * sin(t * 0.29 + 1.0), 0.43 + 0.06 * sin(t * 0.41) + 0.10 * min(gMid, 1.0) + 0.05 * gKick + 0.09 * breath);
    gSeedReach = uLife > 0.0 ? 2.4 : 1.45;

    // The camera. Flat and hollow it flies forward; for the planet it climbs, tips over and looks straight down.
    vec3 ro;
    vec3 rd;
    float narrow = min(uSceneView.x, 1.0);
    // The hollow has no up: the flight leans through it, slowly and never all the way over.
    camFly(rgRot(1.15 * gCurl * sin(t * 0.33) + 0.55 * wake * sin(t * 0.27)) * uv, ro, rd);
    // It cranes and looks about as it goes, and swings round the planet with a slow dolly in and out.
    float crane = sin(t * 0.43 + 0.8);
    float high = mix(3.35 + 0.95 * crane * (1.0 - 0.5 * gCurl) + 0.2 * uCamPos.y + 1.1 * max(kCurl, 0.0), (2.9 + 0.5 * cos(t * 0.31) + planet) / mix(narrow, 1.0, 0.45), wake);
    ro = vec3(0.0, high * gTerraSteep * (1.0 - 0.12 * uCamDolly), 0.0);
    float swing = 0.42 * sin(t * 0.37 + 1.0) * wake;
    float far_ = ro.y + planet;
    ro = mix(ro, vec3(0.0, far_ * cos(swing) - planet, -far_ * sin(swing)), wake);
    gGaze.y -= 0.75 * planet * swing;
    float tip = mix(mix(0.17 + 0.09 * crane + 0.34 * max(kCurl, 0.0), -0.06, gCurl), 1.5707963 - swing, wake);
    rd.yz = mat2(cos(tip), sin(tip), -sin(tip), cos(tip)) * rd.yz;
    vec3 fwd = vec3(0.0, -sin(tip), cos(tip));
    float look = (0.30 * sin(t * 0.29) + 0.42 * gCurl * sin(t * 0.51 + 0.6)) * (1.0 - wake) * narrow;
    rd.xz = rgRot(look) * rd.xz;
    float px = 2.0 / (uResolution.y * uCamFocal);

    // The Seed: ahead over the plain, the middle of the hollow, then a moon round the planet.
    float orb = t * 0.4;
    vec3 moon = vec3(2.9 * narrow * cos(orb), -planet + 1.4 + 2.6 * sin(orb * 0.7), 4.3 * sin(orb));
    gSeed = mix(mix(vec3(0.8 * narrow, 5.0, 10.5), vec3(0.0, 4.7, 5.6), gCurl), moon, wake);
    gSeedR = mix(mix(1.15, 0.80 + 0.40 * breath, gCurl), 0.52, wake) * (1.0 + 0.10 * gKick) * (1.0 + 0.3 * uBackLayer);

    vec3 ax = normalize(mix(vec3(0.0, 0.16, 1.0), fwd, wake));
    // Only two things can be met: whatever is under the shell over the land, and the Seed in its ball.
    vec2 span = rgShell(ro, rd, RG_TOP + 0.05);
    vec3 os = ro - gSeed;
    float sb = dot(os, rd);
    float miss = sqrt(max(dot(os, os) - sb * sb, 0.0)) / gSeedR;
    gNearSeed = miss < gSeedReach && sb < 0.0;
    if (gNearSeed) {
        float half_ = gSeedR * sqrt(gSeedReach * gSeedReach - miss * miss);
        vec2 ball = vec2(max(-sb - half_, 0.0), -sb + half_);
        span = span.x < span.y ? vec2(min(span.x, ball.x), max(span.y, ball.y)) : ball;
    }

    // One loop and one reading of the map in the whole shader: it marches, reads the hit once more on the
    // surface itself, then steps aside three times for the normal.
    float hitT = -1.0;
    float used = 0.0;
    float tt = span.x;
    float tPrev = tt;
    float dPrev = 0.0;
    int tap = -1;
    vec3 n = vec3(0.0);
    vec3 at = ro + rd * tt;
    float eps = 0.0;
    float dHit = 0.0;
    int mat = M_LAND;
    vec3 lq = vec3(0.0);
    vec2 g = vec2(0.0);
    vec2 f = vec2(0.0);
    vec2 lev = vec2(0.0);
    float id = 0.0;
    float meld = 0.0;
    if (span.x < span.y) {
        for (int i = 0; i < RG_MAX_STEPS + 6; i++) {
            float d = rgMap(at);
            if (tap >= 0) {
                n[tap] = d - dHit;
                if (++tap > 2) break;
            } else if (hitT > 0.0) {
                mat = gMat;
                lq = gQ;
                g = gG;
                f = gPhase;
                lev = gLevel;
                id = gId;
                meld = gMeld;
                tap = 0;
                eps = 0.0022 * hitT + 0.004;
                dHit = d;
            } else if (d < (1.5 + 1.5 * gShut) * terraEps(tt) + 0.002 * max(tt - 8.0, 0.0)) {
                // Close enough, or through a ridge: back to the crossing, so the stripes' edges run clean.
                tt = d < 0.0 && dPrev > 0.0 ? terraRefine(tPrev, dPrev, tt, d) : tt + d;
                hitT = tt;
            } else {
                used = float(i);
                tPrev = tt;
                dPrev = d;
                tt += max(d * (1.0 + (0.025 + 0.050 * gShut) * tt), 0.006 + 0.004 * tt);
                if (tt > span.y) break;
                // Out of budget creeping along a slope: shade what it was creeping along.
                if (float(i) + 1.0 >= min(uSteps, mix(float(RG_MAX_STEPS), 60.0, gShut))) hitT = tt;
            }
            at = ro + rd * tt;
            if (tap >= 0) at[tap] += eps;
        }
        n = normalize(n + vec3(0.0, 1e-7, 0.0));
    }

    // The sky behind and the sky in what is wet: one site, read twice where something was hit.
    vec3 sky = vec3(0.0);
    vec3 seen = vec3(0.0);
    // Closed overhead there is no sky to see or to reflect: only the Seed goes on holding it.
    bool shut = gShut > 0.98 && hitT > 0.0;
    for (int i = shut && mat != M_SEED ? 2 : (hitT > 0.0 ? 0 : 1); i < (shut ? 1 : 2); i++) {
        vec3 c = rgSky(i == 0 ? reflect(rd, n) : rd, ax, i == 0 ? 0.05 : px);
        if (i == 0) seen = c;
        else sky = c;
    }
    vec3 col = sky;

    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 toSeed = gSeed - p;
        vec3 l = normalize(mix(vec3(-0.55, 0.75, -0.35), normalize(toSeed), 0.75 * gCurl));
        float ndv = max(dot(n, -rd), 0.0);
        float foot = px * hitT / (ndv + 0.12);

        // Where the lace is read: along the ridges, round the ornaments, over the Seed. One reading for all three.
        vec2 lu;
        float lk;
        float around = atan(lq.z, lq.x);
        if (mat == M_LAND) {
            lu = (g + uCamPos.xz) * 2.0;
            lk = 2.0;
        } else if (mat == M_GROWTH) {
            // Latitude and longitude, six cells round; stems wind it up their length.
            lu = vec2(around * 4.0 / TERRA_TAU * 2.0, (length(lq) < 3.0 ? atan(lq.y, length(lq.xz)) * 2.2 : lq.y) + id);
            lk = 3.4 * pow(1.55, lev.x);
        } else if (mat == M_HEART) {
            vec3 c = gHeartTurn * (p + vec3(0.0, 1.0 / gBend, 0.0));
            lu = (c.xz + c.y * vec2(0.62, -0.41)) * 2.4;
            lk = 3.0;
        } else {
            lu = vec2(around * 4.0 / TERRA_TAU * 3.0, atan(lq.y, length(lq.xz)) * 3.0);
            lk = 3.4 / gSeedR;
        }
        vec3 lace = rgLace(lu, foot * lk);
        // Carved: the lines sink, so the light catches one lip of each.
        float rift = gWake > 0.01 ? rgTear(g) : 9.0;
        float cut_ = lace.x * min(gLaceAmt, 1.0);
        n = normalize(n + 0.35 * cut_ * (l - n * dot(l, n)));

        float dif = max(dot(n, l), 0.0);
        float wrapL = clamp(0.5 + 0.5 * dot(n, l), 0.0, 1.0);
        float fre = pow(1.0 - ndv, 3.0);
        float spec = pow(max(dot(n, normalize(l - rd)), 0.0), 50.0);
        float gloss = 0.6;
        float mirror = 0.3;
        float aa = clamp(hitT * 0.008 / (ndv + 0.15), 0.02, 0.5);

        // The land's ink, on its own and under the feet of the growths.
        float phi = f.x;
        if (gWake > 0.01) {
            // Down the torn wall the bands run on as strata.
            phi = mix(phi, rift * 3.4 - gFlow - 5.0 * min(rgBend(p).y + 0.02, 0.0), gWake * (1.0 - smoothstep(0.5, 1.4, rift)));
        }
        float c = 0.5 + 0.5 * cos(TERRA_TAU * phi);
        float turn = floor(phi + 0.5);
        float who = 0.5 + 0.5 * sin(turn * 2.4 + 6.0 * gSong.sectionSeed);
        // Each ridge its own ink over dark wet grooves, finer lines running with it, a bright seam between.
        vec3 inkA = mod(turn, 5.0) < 0.5 ? rgInk(0.80) : rgInk(0.92 + 0.45 * who);
        inkA = mix(inkA, rgInk(1.05 + 0.45 * who), 0.5 + 0.5 * cos(TERRA_TAU * phi + 1.5));
        float ridge = smoothstep(0.42 - aa, 0.42 + aa, c);
        vec3 landInk = mix(rgInk(0.33) * 0.10, inkA, ridge);
        float seam = 1.0 - smoothstep(0.02, 0.10 + aa, abs(c - 0.36));
        vec3 emit = rgInk(0.17) * seam * (0.25 + 0.7 * hat) * (1.0 - aa);
        vec3 base = landInk;
        float laceLit = 0.10 + 0.75 * hat + 0.5 * max(gSheen - 1.0, 0.0);

        if (mat == M_LAND) {
            // On the ridges the lace is cut dark, in the grooves it is laid in bright.
            vec3 inlay = rgInk(0.95 + 0.40 * lace.y);
            base = mix(base, mix(inlay * 0.30, base * 0.30, ridge), cut_ * mix(1.0, 0.8, ridge));
            base *= mix(1.0, 0.80 + 0.35 * lace.y, min(gLaceAmt, 1.0) * ridge);
            emit += inlay * cut_ * laceLit * (1.0 - 0.75 * ridge);
            mirror = 0.12 + 1.1 * (1.0 - smoothstep(0.30, 0.42, c)) * (1.0 - 0.7 * cut_);
        } else if (mat == M_GROWTH) {
            // Ink by the place in the space of forms and by how many branchings in: roots dark, tips bright.
            float own = id * 0.31 + 0.06 * lev.x;
            float tipness = lev.x / 4.0;
            vec3 skin = mix(rgInk(own + 0.08 * lq.y), rgInk(own + 0.40), lev.y);
            skin = mix(skin, rgInk(own + 0.40 + 0.35 * lace.y), 0.65 * lev.y * min(gLaceAmt, 1.0));
            vec3 pale = mix(vec3(0.96, 0.92, 0.84), rgInk(own + 0.18), 0.30 + 0.5 * tipness);
            base = mix(skin, pale, cut_ * mix(0.55, 1.0, lev.y));
            base *= 0.75 + 0.5 * tipness;
            // Its note: the ornaments light while it sounds.
            float note = smoothstep(0.45, 1.0, sndChroma(floor(id * 1.5) + 2.0 * floor(gSong.sectionSeed * 6.0)) * uSoundDrive) * min(en, 1.5);
            emit = rgInk(own + 0.45 + 0.2 * lace.y) * lev.y * (0.40 * note * (0.4 + 0.6 * lace.x) + laceLit * 0.6 * cut_ + 0.10 * tipness);
            base = mix(base, landInk, meld);
            gloss = 1.0;
        } else if (mat == M_HEART) {
            // Ink by how near each point came to a sphere's middle, contour stripes by how far space was blown up there.
            float shell_ = lq.x;
            float stripe = 0.5 + 0.5 * cos(TERRA_TAU * (lq.y * 0.55 + 1.4 * shell_) - t * 0.9);
            base = mix(rgInk(0.10 + 0.75 * shell_), rgInk(0.58 + 0.12 * lq.y), stripe) * (0.12 + 0.95 * shell_ * shell_);
            base = mix(base, rgInk(0.95 + 0.4 * lace.y) * 1.2, cut_ * 0.55);
            // Lit from within: hotter the deeper you look.
            float deep = 1.0 - clamp(length(p + vec3(0.0, 1.0 / gBend, 0.0)) / gHeartR, 0.0, 1.0);
            emit = rgInk(0.16 + 0.3 * deep) * (0.45 * deep * shell_ + 0.35 * pow(stripe, 6.0) * (0.4 + hat) + 0.5 * gKick * deep)
                 + rgInk(0.95 + 0.4 * lace.y) * cut_ * laceLit * 0.6;
            if (lq.z > 0.5) emit = rgInk(0.80 + 0.5 * ndv) * (0.35 + 0.8 * ndv * ndv + 0.5 * gKick);
            mirror = 0.35;
            gloss = 1.1;
        } else {
            float r = length(lq);
            // Opal: hue by angle and depth, so it never shows one colour, over a core that burns.
            float drift = 0.10 * sin(dot(lq, vec3(3.0, 4.0, 2.0)) + t * 0.6);
            base = rgInk(0.93 + 0.52 * ndv + drift) * 0.85 + 0.08;
            base = mix(base, rgInk(0.80 + 0.4 * lace.y) * 1.2, cut_ * 0.8);
            emit = rgInk(1.35 - 0.5 * ndv + drift) * (0.20 + 0.22 * gMid + 0.34 * gCurl)
                 + rgInk(0.80 + 0.5 * ndv) * smoothstep(0.62, 0.28, r) * 1.2
                 + rgInk(0.80 + 0.4 * lace.y) * cut_ * (0.2 + laceLit);
            mirror = 0.7;
            gloss = 1.4;
        }

        float ao = mix(1.0, terraStepAO(used), mat == M_LAND ? 0.55 : 0.45);
        vec3 sunCol = vec3(1.0, 0.93, 0.84);
        vec3 fill = rgInk(0.72) * 0.45 + 0.10;
        col = base * (sunCol * (0.95 * dif + 0.25 * wrapL) + fill * (0.6 + 0.4 * n.y));
        // The film on everything: a second hue that slides with the angle, and with more of it the ink itself does.
        vec3 film = rgInk(0.35 + 0.9 * ndv + 0.12 * n.x + 0.2 * lace.y);
        col += film * gloss * gSheen * (0.55 * fre + 0.22 * max(gSheen - 1.0, 0.0));
        col *= mix(0.92, 1.0, min(gSheen, 1.0));
        // Wet things hold the sky; the grooves between the ridges are full of it.
        if (mat != M_SEED) mirror *= 1.0 - smoothstep(0.35, 0.98, gShut);
        col += seen * mirror * (0.25 + 0.75 * fre) * min(gSheen, 1.3);
        col += sunCol * spec * gloss * 0.7 * min(gSheen, 1.5);
        col *= ao;
        col += emit * (0.6 + 0.4 * gSheen);
        if (gCurl > 0.0 && mat != M_SEED) col += base * rgInk(0.05) * gCurl * 2.6 / (1.0 + 0.10 * dot(toSeed, toSeed));

        float haze = 1.0 - exp(-pow(hitT * mix(0.055, 0.035, gCurl) / gTerraReach, 1.6));
        col = mix(col, mix(sky, rgInk(0.82) * 0.34, smoothstep(0.0, 0.98, gShut)), haze * (1.0 - wake));
    }
    // The Seed's glow, and the planet's thin air.
    col += rgInk(0.08) * exp(-max(miss - 0.9, 0.0) * 2.6) * step(sb, 0.0) * (0.16 + 0.24 * gCurl + 0.16 * gKick) * (hitT > 0.0 ? 0.6 : 1.0);

    col *= 0.90 + 0.12 * clamp(SND_LEVEL, 0.0, 1.5);
    col *= 0.82 + 0.18 * (1.0 - smoothstep(0.5, 2.2, length(uv)));
    col = col * (1.0 + 0.12 * col) / (1.0 + 0.28 * col);
    fragColor = vec4(grade(col), 1.0);
}
