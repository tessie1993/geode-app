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

// Terrain Ridge: the range that turns out to be an eye.
//
// One living land under one number, its CURVATURE (gBend):
//
//   0          a wide plain of brain-coral ridges flowing outward from every hill
//   negative   the land curls up at the edges, closes overhead, and the far
//              forests hang from the sky: the hollow world of a build
//   positive   it snaps through the other way, the ground drops off on every
//              side, and it is a small planet seen from space. Its ridges part
//              like lids, and the whole world is a single eye looking back
//
// Nothing is cut or crossfaded between those: every point of the land is laid
// out by azimuth and arc length round the foot of the eye (bend()), and that
// layout is defined, and smooth, for every curvature. The flight only slides
// the pattern under it, so the planet rolls and the hollow turns.
//
// ON THE LAND, one creature per cell: toadstools, eyes on stalks that follow
// the viewer, linked rings, tentacles, and solids that cannot settle on a
// shape. In the air ahead hangs the Seed, a folded crystal that unfolds and
// refolds, the hollow's sun and the planet's moon.
//
// ---- audio ------------------------------------------------------------------
//
//   kick     a ring of raised ground runs out from under you (out from the
//            pupil, on the planet); the toadstools squash under it
//   snare    every eye blinks, the great one too; the solids jump a shape on
//   hats     the fins' edges and the caps' spots glitter
//   bass     the fins stand up out of the hills; the pupils open
//   mid      the tentacles sway wider, the Seed unfolds
//   build    the land curls up and closes overhead, the fins rise, the flight leans
//   drop     the world turns inside out into the planet and the eye opens
//   section  picks the ink colours and how many petals the iris and the sky fold into
//
// Between those the curvature wanders on its own slow clock, so a song with no
// marked drop still travels through round, flat and hollow.
//
// ---- macros -----------------------------------------------------------------
//
// Speed is in uTime (the flow, the wander, the spins). Complexity (uMorph) and
// TEXTURE carve finer coral into the ridges (terraOctaves). Chaos (uWarp,
// uTurbulence, uTwist, FLOW) braids the ground plane (terraChaos). Energy
// (uIntensity) scales every reaction above. BUILD is the relief, SPACE the
// reach of the haze, PULSE the sky's emission, TONE the palette position.

#define RG_MAX_STEPS 110
#define RG_FAR 29.0
/** One creature per cell; a whole number of cells divides lib_terra's z tile, so the crowd tiles with the land. */
#define RG_CELL 3.2
/** The planet's radius at full wake. */
#define RG_PLANET 2.7
/** No land or creature stands higher than this over the ground. */
#define RG_TOP 3.7

#define M_LAND 0
#define M_IRIS 1
#define M_CAP 2
#define M_STEM 3
#define M_BALL 4
#define M_RING 5
#define M_SOLID 6
#define M_HORN 7
#define M_SEED 8

// ---- this frame -------------------------------------------------------------
float gBend;     // curvature: < 0 hollow, 0 flat, > 0 planet
float gWake;     // 0..1, how far the world has become the eye
float gCurl;     // 0..1, how far it has closed overhead
float gOct;
float gFin;      // height of the travelling fins
float gFlow;     // the fins' phase
float gKick;     // the kick's envelope
float gBlink;    // the snare's, 1 = shut
float gOpen;     // the great eye's lids, 0 shut
float gPupil;
float gPetals;
float gHue;
float gMid;
vec2 gGaze;      // where the great eye sits, off the middle
vec3 gSeed;      // where the Seed hangs
float gSeedR;
mat2 gSpinA;
mat2 gSpinB;
vec3 gSeedForm;  // the Seed: which solid, how much of it, window radius
bool gFast;
bool gGrown;     // lib_grow is at work on the land
float gStep;     // the march's share of a height: less on steeper land
float gTop;      // the land's own ceiling this frame

// ---- what the last map() call found ------------------------------------------
int gMat;
vec3 gQ;         // the creature's own space
float gId;
vec2 gPhase;     // the land's contour phase and its hill, at the last height read
vec2 gG;         // arc-length ground position round the foot of the eye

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
    q += 0.42 * vec2(sin(q.y * TERRA_TAU * 20.0 / TERRA_CELLS + t * 0.23), sin(q.x * 1.17 - t * 0.19))
       + 0.16 * vec2(sin(q.y * TERRA_TAU * 53.0 / TERRA_CELLS - t * 0.31), sin(q.x * 2.7 + t * 0.27));
    float n = rgNoise(q);
    float m = rgNoise(TERRA_OCT * q + vec2(17.0, 5.0));
    float hill = n * 0.66 + m * 0.34;
    float fine = clamp(gOct - 3.0, 0.0, 2.0);
    if (fine > 0.0 && !gFast) hill += 0.045 * fine * (terraNoise(q * 6.0 + vec2(3.0, 31.0)) - 0.5);
    return vec2(hill * 7.5 - gFlow, hill);
}

float terraMap(vec2 xz) {
    vec2 f = rgPhase(xz);
    gPhase = f;
    float c = 0.5 + 0.5 * cos(TERRA_TAU * f.x);
    return 1.5 * f.y * f.y + gFin * c * c * (0.4 + f.y);
}

//#include lib_terra_field

/** Signed distance (about) to the great eye's lid line: an almond whose height is the opening. */
float rgLid(vec2 g) {
    vec2 q = abs(g - gGaze);
    float w = 2.05;
    float o = max(gOpen * 1.35, 0.02);
    // Two circle arcs meeting at the corners.
    float r = (w * w + o * o) / (2.0 * o);
    float d = length(vec2(q.x, q.y + r - o)) - r;
    return clamp(d, -2.0, 6.0);
}

/** The land's height at ground offset g, with the kick's ring and the great eye let into it. */
float rgLand(vec2 g) {
    vec2 xz = g + uCamPos.xz;
    // terraField is the map times the relief until a grow control wakes; the map alone skips its birth loop.
    float h = gGrown ? terraField(xz) : gTerraRelief * terraMap(xz);
    float s = length(g);
    float ring = gKick <= 0.001 ? 0.0 : mix(0.3, 0.45, gCurl) * terraShock(s, gKick, mix(16.0, 5.0, gWake), 1.1);
    if (gWake > 0.01) {
        float lid = rgLid(g);
        // The range draws back into lids: two swollen folds round the opening, wild country beyond.
        float folds = 0.30 * exp(-pow((lid - 0.28) * 3.4, 2.0)) + 0.16 * exp(-pow((lid - 0.85) * 3.6, 2.0));
        float wild = smoothstep(0.7, 2.0, lid);
        float eye = -0.12 + 0.10 * smoothstep(1.3, 0.0, length(g - gGaze));
        float lidH = mix(eye, mix(folds, h * 0.8, wild), smoothstep(-0.04, 0.12, lid));
        h = mix(h, lidH, gWake);
    }
    return h + ring;
}

/**
 * The Seed: a carved ball turning inside a carved ball round a burning core. Each shell is pierced at the
 * twelve points of the icosahedron, found by folding space through its mirror planes, and drifts between
 * ball, dodecahedron and icosahedron; the windows widen with the mids until only a lattice is left.
 */
float rgSeedDist(vec3 p) {
    const vec3 nc = vec3(-0.5, -0.809017, 0.309017);
    const vec3 five = vec3(0.525731, 0.0, 0.850651);
    const vec3 three = vec3(0.0, 0.356822, 0.934172);
    float d = length(p) - 0.27;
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
        p = p.yzx / 0.58;
        k *= 0.58;
    }
    return d * 0.9;
}

/** One creature in its own space, foot at the origin, about 1.2 round and up to 2.6 tall. Sets gMat and gQ. */
float rgCreature(vec3 q, float kind, float id) {
    float t = terraTime();
    gQ = q;
    if (kind < 0.30) {
        // Toadstool: squashed by the kick, on a bent stem.
        float sq = 1.0 - 0.22 * gKick * terraEnergy();
        q.y /= sq;
        float lean = 0.22 * sin(t * 0.7 + id * 40.0);
        q.x -= lean * q.y * q.y * 0.25;
        float stem = length(q.xz) - (0.17 + 0.10 * exp(-q.y * 2.0) + 0.05 * smoothstep(1.0, 1.7, q.y));
        stem = max(stem, abs(q.y - 0.7) - 1.0);
        vec3 c = q - vec3(0.0, 1.45, 0.0);
        float r = length(c.xz);
        // The cap: a dome less the hollow under it, its rim waving.
        float rim = 0.05 * sin(atan(c.z, c.x) * 7.0 + t) * smoothstep(0.4, 1.0, r);
        float dome = (length(vec3(c.x, (c.y + rim) * 1.25, c.z)) - 1.02) * 0.8;
        float cap = max(dome, -(length(vec3(c.x, (c.y + 0.34) * 1.5, c.z)) - 0.98) * 0.7);
        cap = max(cap, -c.y - 0.12 + rim);
        gQ = c;
        gMat = cap < stem ? M_CAP : M_STEM;
        return min(cap - 0.02, stem) * 0.75 * sq;
    }
    if (kind < 0.55) {
        // An eye on a stalk.
        float h = 1.75 + 0.12 * sin(t * 0.9 + id * 30.0);
        vec2 lean = 0.25 * vec2(sin(t * 0.6 + id * 50.0), cos(t * 0.5 + id * 20.0));
        vec2 ax = lean * smoothstep(0.0, h, q.y);
        float stalk = length(q.xz - ax) - 0.11 - 0.12 * exp(-q.y * 2.5) - 0.02 * sin(q.y * 22.0 - t * 4.0);
        stalk = max(stalk, q.y - h) * 0.8;
        vec3 c = q - vec3(lean.x, h, lean.y);
        float ball = length(c) - 0.66;
        gQ = c;
        gMat = ball < stalk ? M_BALL : M_STEM;
        return rgSmin(ball, stalk, 0.12);
    }
    if (kind < 0.70) {
        // Two linked rings turning through each other, afloat.
        vec3 c = q - vec3(0.0, 1.35 + 0.18 * sin(t * 0.8 + id * 9.0), 0.0);
        c.xz = rgRot(t * 0.5 + id * 6.0) * c.xz;
        vec3 a = c - vec3(0.30, 0.0, 0.0);
        vec3 b = c + vec3(0.30, 0.0, 0.0);
        a.yz = gSpinA * a.yz;
        b.yz = gSpinA * b.yz;
        float d1 = length(vec2(length(a.xy) - 0.62, a.z)) - 0.13;
        float d2 = length(vec2(length(b.xz) - 0.62, b.y)) - 0.13;
        gMat = M_RING;
        gQ = d1 < d2 ? a : b.xzy;
        return min(d1, d2);
    }
    if (kind < 0.85) {
        // A solid that cannot settle: ball, cube, octahedron and back, a step on with every snare.
        vec3 c = q - vec3(0.0, 1.3, 0.0);
        c.xz = gSpinB * c.xz;
        c.xy = gSpinA * c.xy;
        gQ = c;
        gMat = M_SOLID;
        float w = 0.5 + 0.5 * sin(t * 0.55 + id * 20.0 + 1.6 * gBlink);
        float w2 = 0.5 + 0.5 * sin(t * 0.37 + id * 11.0);
        vec3 b = abs(c) - 0.52;
        float cube = length(max(b, 0.0)) + min(max(b.x, max(b.y, b.z)), 0.0) - 0.05;
        float octa = (abs(c.x) + abs(c.y) + abs(c.z) - 0.98) * 0.577;
        float ball = length(c) - 0.72;
        // Overshooting mixes hollow the faces out, which is the point.
        return mix(mix(cube, ball, w), octa, w2 * 1.35) * 0.8;
    }
    // Tentacle: a tapering helix that curls tighter toward its tip.
    float y = clamp(q.y, 0.0, 2.7);
    float curl = 0.16 * y * y * (0.7 + 0.6 * gMid);
    float ph = y * 2.3 - t * 1.1 + id * 40.0;
    vec2 ax = curl * 0.75 * vec2(sin(ph), cos(ph * 0.9)) * 0.8;
    float r = 0.30 * (1.0 - y / 2.9) + 0.03;
    float d = length(vec3(q.x - ax.x, q.y - y, q.z - ax.y)) - r - 0.02 * sin(y * 16.0);
    gMat = M_HORN;
    gQ = vec3(q.x - ax.x, y, q.z - ax.y);
    return d * 0.55;
}

float rgMap(vec3 p) {
    vec3 b = rgBend(p);
    vec2 g = b.xz;
    float h = b.y;
    // In the hollow a unit of arc shrinks toward the middle; on the planet it only grows.
    float sc = clamp(1.0 + gBend * h, 0.25, 1.0);
    gMat = M_LAND;
    gG = g;
    // Who might stand here: the cell's creature, if this point is near enough to it to ask for its shape.
    vec2 w = terraWrap(g + uCamPos.xz);
    vec2 cell = floor(w / RG_CELL);
    vec2 lp = w - (cell + 0.5) * RG_CELL;
    float id = terraHash(cell);
    float id2 = terraHash(cell + 41.0);
    vec2 q = lp - 0.30 * (vec2(id2, fract(id2 * 17.3)) - 0.5);
    vec2 gc = g - q;
    float s = length(gc);
    // They sink out of the flight's way and into the great eye, and sprout again behind it.
    float size = (0.66 + 0.30 * fract(id * 31.7)) * mix(1.0, 0.75, gWake) * step(0.10, id2);
    size *= smoothstep(mix(1.4, 1.9, gWake), mix(3.6, 2.7, gWake), s) * smoothstep(RG_FAR, RG_FAR * 0.72, s);
    float bound = size > 0.05 ? max(length(q) - 1.35 * size, h - 2.8 * size - 0.6) : 1e3;

    // The land under this point, and under the creature's foot when it is needed: one site, so the field is
    // built once. The point's own comes last and leaves its phase in gPhase.
    float land = 0.0;
    float foot = 0.0;
    for (int i = max(bound < 0.5 ? 0 : 1, int(min(uSpawn, 0.0))); i < 2; i++) {
        if (i == 1 && h > gTop + 0.3) break;
        float y = rgLand(i == 0 ? gc : g);
        if (i == 0) foot = y;
        else land = y;
    }
    float d = h > gTop + 0.3 ? h - gTop : (h - land) * gStep;

    // The crowd: past the cell's own creature, no further than just over the border.
    float edge = max(RG_CELL * 0.5 - max(abs(lp.x), abs(lp.y)), 0.0) + 0.22;
    float crowd = min(edge, bound);
    if (bound < 0.5) {
        float c = rgCreature(vec3(q.x, h - foot + 0.05, q.y) / size, fract(id * 7.13), id) * size;
        if (c < d) gId = id;
        else gMat = M_LAND;
        crowd = min(edge, c);
    }
    d = min(d, max(crowd, h - RG_TOP));
    d *= sc;

    float sd = length(p - gSeed) - 1.45 * gSeedR;
    if (sd < 0.3) sd = rgSeedDist((p - gSeed) / gSeedR) * gSeedR * 0.8;
    if (sd < d) {
        d = sd;
        gMat = M_SEED;
        gQ = (p - gSeed) / gSeedR;
    }
    return d;
}

/** Four taps on a tetrahedron, in a loop the compiler cannot unroll, so the map is built once for all of them. */
vec3 rgNormal(vec3 p, float e) {
    vec3 n = vec3(0.0);
    for (int i = min(int(uSpawn), 0); i < 4; i++) {
        vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
        n += k * rgMap(p + k * e);
    }
    return normalize(n);
}

// ---- colour -----------------------------------------------------------------

/** The palette, deepened: inks rather than pastels. */
vec3 rgInk(float t) {
    vec3 c = clamp(terraPal(gHue + t), 0.0, 1.0);
    c = c * c * 0.92 + 0.02;
    return mix(c, vec3(dot(c, vec3(0.3, 0.5, 0.2))), 0.10);
}

/** An iris seen flat: q in iris radii, lookers' pupils open with the bass. */
vec3 rgIris(vec2 q, float pupil, float petals, float seed) {
    float r = length(q);
    float a = atan(q.y, q.x);
    float t = terraTime();
    // Petals fold the angle; the fibres shear along the radius so the iris turns inside itself.
    float u = clamp((r - pupil) / max(1.0 - pupil, 0.05), 0.0, 1.0);
    float pet = 0.5 + 0.5 * cos(a * petals + 2.5 * sin(u * 4.0 - t * 0.5));
    float fib = 0.5 + 0.5 * sin(a * petals * 6.0 + 9.0 * u + 3.0 * pet);
    float rings = 0.5 + 0.5 * cos(TERRA_TAU * (u * 2.5 + 0.35 * pet) - t * 1.2);
    vec3 c = mix(rgInk(seed + 0.05 + 0.25 * u), rgInk(seed + 0.52 + 0.2 * pet), rings);
    c *= 0.55 + 0.75 * fib * (0.4 + 0.6 * pet);
    c += rgInk(seed + 0.15) * exp(-u * 7.0) * 1.1;
    c *= 1.0 - 0.85 * smoothstep(0.86, 1.0, r);
    // The pupil is a well: spiral arms falling in for ever (log radius, so every turn looks the same).
    float lr = log(max(r / max(pupil, 0.02), 1e-3));
    float arm = 0.5 + 0.5 * cos(a * 3.0 + lr * 5.0 + t * 1.6);
    float rung = 0.5 + 0.5 * cos(lr * 9.0 + t * 2.2);
    vec3 well = rgInk(seed + 0.6 - lr * 0.15) * pow(arm * rung, 1.6) * smoothstep(-3.4, -0.4, lr) * 1.4;
    return mix(well, c, smoothstep(pupil - 0.03, pupil + 0.02, r));
}

/**
 * The sky: rings of colour spreading from `ax`, folded into rays, faint over
 * the plain and a full mandala round the planet.
 */
vec3 rgSky(vec3 rd, vec3 ax) {
    float c = dot(rd, ax);
    vec3 u = normalize(cross(ax, abs(ax.y) > 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0)));
    vec3 v = cross(ax, u);
    float a = atan(dot(rd, v), dot(rd, u));
    // log tan of the half angle: equal steps outward are equal zooms.
    float lr = 0.5 * log((1.0001 - c) / (1.0001 + c));
    float t = terraTime();
    float n = gPetals;
    float wob = sin(a * n + 1.7 * sin(lr * 2.0 - t * 0.2)) * mix(0.10, 0.32, gWake);
    float x = lr * mix(1.1, 1.7, gWake) + wob - t * 0.07 - 0.06 * gKick;
    float band = 0.5 + 0.5 * cos(TERRA_TAU * x);
    float line = pow(0.5 + 0.5 * cos(TERRA_TAU * x * 4.0), 10.0);
    vec3 lo = rgInk(0.62 + 0.10 * x) * 0.16;
    vec3 hi = rgInk(0.86 + 0.12 * band) * mix(0.62, 0.55, gWake);
    vec3 col = mix(lo, hi, band * band);
    col += rgInk(0.40 + 0.2 * band) * line * 0.30 * gTerraEmit;
    // Light pooled round the axis, where the land meets it.
    col += rgInk(0.05) * 0.55 * exp(-max(1.0 - c, 0.0) * 7.0) * gTerraGlow * (1.0 - 0.6 * gWake);
    col += vec3(0.9, 0.95, 1.0) * terraStars(rd, 0.012) * (1.0 - band) * 0.8;
    return col;
}

void main() {
    vec2 uv = view();
    terraSetup();
    float en = terraEnergy();
    float t = terraTime();
    float bass = clamp(0.6 * sndLevel(SND_BASS_ATT) + 0.4 * SND_BASS_PRESENCE, 0.0, 1.2);
    gMid = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    gKick = clamp(sndShaped(SND_KICK_ENV) * en, 0.0, 1.0);
    gBlink = clamp(sndShaped(SND_SNARE_ENV) * en, 0.0, 1.0);
    float hat = clamp(sndShaped(SND_HAT_ENV) * en, 0.0, 1.0);
    gOct = terraOctaves(4.0);
    gFast = false;
    gGrown = !growIdle() || uLife > 0.0;

    // Where the world is between hollow, flat and planet.
    float wander = sin(t * 0.055 - 1.0) * 0.7 + 0.3 * sin(t * 0.021);
    float b = gSong.build;
    gCurl = b * b * (3.0 - 2.0 * b);
    // SND_BUILD_UP falls to 0 on the drop's own frame: the hollow is still there then, and turns out over its first bar.
    if (floor(SND_SECTION_STATE + 0.5) == 3.0) gCurl = 1.0 - smoothstep(0.1, 0.7, SND_SECTION_BARS + SND_BAR_PHASE);
    gWake = gSong.drop;
    gBend = mix(mix(0.045 * wander + 0.02, -0.135, gCurl), 1.0 / RG_PLANET, gWake * gWake * (3.0 - 2.0 * gWake));

    gFlow = t * 0.10;
    gFin = min(0.16 + (0.34 * bass + 0.16 * gCurl) * min(en, 1.4), 0.62);
    gStep = 0.50 / ((1.0 + 1.6 * max(gFin - 0.28, 0.0)) * (0.55 + 0.45 * terraChaosLip()) * gTerraSteep * (gGrown ? 1.5 : 1.0));
    gTop = gTerraRelief * (1.3 + 1.3 * gFin) + 0.45 * gKick + (gGrown ? 1.0 : 0.0);
    gPetals = 5.0 + floor(gSong.sectionSeed * 4.0);
    gHue = 0.11 + 0.03 * sin(t * 0.031) + 0.13 * (gSong.sectionSeed - 0.5) + 0.03 * gSong.evolve;
    gOpen = gWake * (1.0 - 0.85 * smoothstep(0.35, 0.9, gBlink)) * (0.86 + 0.14 * sin(t * 0.4));
    gPupil = 0.26 + 0.24 * bass;
    gGaze = 0.30 * vec2(sin(t * 0.43), cos(t * 0.31));
    gSpinA = rgRot(t * 0.45);
    gSpinB = rgRot(t * 0.31 + 1.0);
    gSeedForm = vec3(0.5 + 0.5 * sin(t * 0.37), 0.5 + 0.5 * sin(t * 0.29 + 1.0), 0.33 + 0.06 * sin(t * 0.41) + 0.12 * min(gMid, 1.0) + 0.05 * gKick);

    // The eye. Flat and hollow it flies forward; for the planet it climbs, tips over and looks straight down.
    vec3 ro;
    vec3 rd;
    float narrow = min(uSceneView.x, 1.0);
    // The hollow has no up: the flight leans through it, slowly and never all the way over.
    float roll = 0.55 * gCurl * sin(t * 0.21);
    camFly(rgRot(roll) * uv, ro, rd);
    float wake = gWake * gWake * (3.0 - 2.0 * gWake);
    float high = mix(3.0 + 0.25 * sin(t * 0.17) + 0.2 * uCamPos.y, 5.6 / mix(narrow, 1.0, 0.45), wake);
    ro = vec3(0.0, high * gTerraSteep * (1.0 - 0.12 * uCamDolly), 0.0);
    float tip = mix(mix(0.20, -0.06, gCurl), 1.5707963, wake);
    rd.yz = mat2(cos(tip), sin(tip), -sin(tip), cos(tip)) * rd.yz;
    vec3 fwd = vec3(0.0, -sin(tip), cos(tip));
    growEye(vec3(uCamPos.x, ro.y, uCamPos.z));

    // The Seed: ahead over the plain, the middle of the hollow, then a moon round the planet.
    vec3 centre = vec3(0.0, -1.0 / RG_PLANET, 0.0);
    float orb = t * 0.4;
    vec3 moon = vec3(2.9 * narrow * cos(orb), -RG_PLANET + 1.4 + 2.6 * sin(orb * 0.7), 4.3 * sin(orb));
    gSeed = mix(mix(vec3(0.8 * narrow, 5.0, 10.5), vec3(0.0, 4.7, 5.6), gCurl), moon, wake);
    gSeedR = mix(mix(1.15, 0.85, gCurl), 0.52, wake) * (1.0 + 0.10 * gKick);

    vec3 ax = normalize(mix(vec3(0.0, 0.16, 1.0), fwd, wake));
    // Only two things can be met: whatever is under the shell over the land, and the Seed in its ball.
    vec2 span = rgShell(ro, rd, RG_TOP + 0.05);
    vec3 os = ro - gSeed;
    float sb = dot(os, rd);
    float miss = sqrt(max(dot(os, os) - sb * sb, 0.0)) / gSeedR;
    if (miss < 1.45 && sb < 0.0) {
        float half_ = gSeedR * sqrt(1.45 * 1.45 - miss * miss);
        vec2 ball = vec2(max(-sb - half_, 0.0), -sb + half_);
        span = span.x < span.y ? vec2(min(span.x, ball.x), max(span.y, ball.y)) : ball;
    }
    float hitT = -1.0;
    float used = 0.0;
    float tt = span.x;
    float tPrev = tt;
    float dPrev = 0.0;
    if (span.x < span.y) {
        for (int i = 0; i < RG_MAX_STEPS; i++) {
            if (float(i) >= uSteps || tt > span.y) break;
            used = float(i);
            float d = rgMap(ro + rd * tt);
            // Close enough, or through a fin: back to the crossing and one more read there, so the stripes'
            // edges run clean and the creature's space is the hit's own.
            if (hitT > 0.0) break;
            if (d < 1.5 * terraEps(tt) + 0.002 * max(tt - 8.0, 0.0)) {
                tt = d < 0.0 && dPrev > 0.0 ? terraRefine(tPrev, dPrev, tt, d) : tt + d;
                hitT = tt;
                continue;
            }
            tPrev = tt;
            dPrev = d;
            tt += max(d * (1.0 + 0.025 * tt), 0.006 + 0.004 * tt);
        }
        // Out of budget creeping along a slope: shade what it was creeping along.
        if (hitT < 0.0 && tt < span.y) hitT = tt;
    }

    vec3 sky = rgSky(rd, ax);
    vec3 col = sky;
    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        // The last map() call was this point's.
        int mat = gMat;
        vec3 lq = gQ;
        vec2 g = gG;
        float id = gId;
        vec2 f = gPhase;
        gFast = hitT > 14.0;
        vec3 n = rgNormal(p, 0.0015 * hitT + 0.003);
        vec3 toSeed = gSeed - p;
        vec3 l = normalize(mix(vec3(-0.55, 0.75, -0.35), normalize(toSeed), 0.75 * gCurl));
        float ndv = max(dot(n, -rd), 0.0);
        float dif = max(dot(n, l), 0.0);
        float wrapL = clamp(0.5 + 0.5 * dot(n, l), 0.0, 1.0);
        float fre = pow(1.0 - ndv, 3.0);
        float spec = pow(max(dot(n, normalize(l - rd)), 0.0), 50.0);
        float gloss = 0.6;
        float mirror = 0.3;
        float aa = clamp(hitT * 0.008 / (ndv + 0.15), 0.02, 0.5);
        vec3 base;
        vec3 emit = vec3(0.0);
        if (mat == M_LAND) {
            float phi = f.x;
            float inEye = 0.0;
            if (gWake > 0.01) {
                float lid = rgLid(g);
                phi = mix(phi, lid * 2.2 - gFlow, gWake * (1.0 - smoothstep(0.7, 1.8, lid)));
                inEye = gWake * (1.0 - smoothstep(-0.02, 0.03, lid));
            }
            float c = 0.5 + 0.5 * cos(TERRA_TAU * phi);
            float turn = floor(phi + 0.5);
            // Each fin its own ink, and inside every fin finer lines run with it, thinning away with distance.
            float who = 0.5 + 0.5 * sin(turn * 2.4 + 6.0 * gSong.sectionSeed);
            vec3 inkA = mod(turn, 5.0) < 0.5 ? rgInk(0.80) : rgInk(0.92 + 0.45 * who);
            float fine = pow(0.5 + 0.5 * cos(TERRA_TAU * phi * 7.0), 6.0);
            float sharp = 1.0 - smoothstep(0.03, 0.25, aa);
            inkA = mix(inkA, rgInk(1.05 + 0.45 * who), 0.5 + 0.5 * cos(TERRA_TAU * phi + 1.5));
            inkA *= 1.0 - 0.8 * fine * sharp;
            vec3 inkB = rgInk(0.33) * 0.10;
            base = mix(inkB, inkA, smoothstep(0.42 - aa, 0.42 + aa, c));
            mirror = 0.12 + 1.3 * (1.0 - smoothstep(0.30, 0.42, c));
            float seam = 1.0 - smoothstep(0.02, 0.10 + aa, abs(c - 0.36));
            emit = rgInk(0.17) * seam * (0.25 + 0.9 * hat) * (1.0 - aa);
            if (inEye > 0.001) {
                vec2 e = (g - gGaze) / 1.18;
                e -= 0.10 * vec2(sin(t * 0.9), cos(t * 0.7));
                float er = length(e);
                vec3 white = mix(vec3(0.93, 0.90, 0.86), rgInk(0.95), 0.18 + 0.5 * smoothstep(1.1, 1.9, er));
                vec3 iris = rgIris(e, gPupil, gPetals + 3.0, 0.0);
                vec3 eye = mix(iris, white, smoothstep(0.97, 1.02, er));
                float shade = smoothstep(0.0, -0.35, rgLid(g));
                base = mix(base, eye * (0.35 + 0.65 * shade), inEye);
                emit = mix(emit, eye * 0.35 * (1.0 - smoothstep(0.9, 1.0, er)), inEye);
                gloss = mix(gloss, 1.4, inEye);
                mirror *= 1.0 - inEye;
            }
        } else if (mat == M_CAP) {
            float a = atan(lq.z, lq.x);
            float r = length(lq.xz);
            bool under = n.y < -0.1 && lq.y < 0.5 && gBend < 0.2;
            float gills = 0.5 + 0.5 * cos(a * 26.0);
            vec2 sp = vec2(a / TERRA_TAU * 9.0, r * 3.2 - 0.2);
            sp.x += 0.5 * mod(floor(sp.y), 2.0);
            float spot = 1.0 - smoothstep(0.26, 0.34, length((fract(sp) - 0.5) * vec2(max(r, 0.25) * 1.2, 1.0)));
            vec3 cap = mix(rgInk(id), rgInk(id + 0.22), smoothstep(0.2, 1.0, r));
            base = under ? rgInk(id + 0.5) * (0.35 + 0.6 * gills) : mix(cap, vec3(0.95, 0.92, 0.85), spot);
            emit = under ? rgInk(id + 0.5) * 0.35 : rgInk(id + 0.12) * spot * (0.1 + 0.8 * hat);
        } else if (mat == M_STEM) {
            base = mix(vec3(0.75, 0.70, 0.72), rgInk(id + 0.6), 0.5 + 0.5 * sin(lq.y * 20.0 - t * 2.0));
        } else if (mat == M_BALL) {
            // It watches the viewer, glancing about.
            vec3 look = normalize(-rd + 0.35 * vec3(sin(t * 0.8 + id * 30.0), 0.4 * sin(t * 0.6 + id * 50.0), 0.0));
            vec3 m = normalize(lq);
            vec3 u = normalize(cross(vec3(0.0, 1.0, 0.02), look));
            vec3 v = cross(look, u);
            vec2 e = vec2(dot(m, u), dot(m, v));
            float front = step(0.0, dot(m, look));
            float er = length(e) / 0.62;
            base = mix(vec3(0.95, 0.91, 0.88), rgInk(id + 0.9), 0.15 + 0.5 * smoothstep(1.1, 1.6, er));
            if (front > 0.5 && er < 1.05) base = mix(rgIris(e / 0.62, gPupil, 6.0, id), base, smoothstep(0.95, 1.02, er));
            float shut = max(gBlink, smoothstep(0.97, 1.0, sin(t * 0.9 + id * 60.0)));
            float lidY = mix(0.72, -0.30, shut);
            float lid = max(smoothstep(lidY, lidY + 0.03, e.y), 1.0 - front);
            lid = max(lid, smoothstep(0.03, 0.0, e.y - mix(-0.85, -0.32, shut)));
            base = mix(base, rgInk(id + 0.08) * (0.7 + 0.3 * cos(e.y * 40.0)), lid);
            gloss = 1.3;
        } else if (mat == M_RING) {
            float a = atan(lq.y, lq.x);
            float tw = 0.5 + 0.5 * cos(a * 8.0 + 3.0 * atan(lq.z, length(lq.xy) - 0.62) - t * 2.0);
            base = mix(rgInk(id + 0.45), rgInk(id + 0.95), smoothstep(0.4, 0.6, tw));
        } else if (mat == M_SOLID) {
            float w = max(max(abs(lq.x), abs(lq.y)), abs(lq.z));
            float bnd = 0.5 + 0.5 * cos(TERRA_TAU * (w * 6.0 - t * 0.5));
            base = mix(rgInk(id + 0.3), rgInk(id + 0.8) * 0.35, smoothstep(0.4 - 2.0 * aa, 0.6 + 2.0 * aa, bnd));
            gloss = 1.0;
        } else if (mat == M_HORN) {
            float a = atan(lq.z, lq.x);
            float bnd = 0.5 + 0.5 * cos(a * 2.0 + lq.y * 11.0 - t * 1.5);
            base = mix(rgInk(id + 0.7) * 0.5, rgInk(id + 0.05 + 0.12 * lq.y), smoothstep(0.35, 0.65, bnd));
        } else {
            float r = length(lq);
            mirror = 0.8;
            // Opal: hue by angle and depth, so it never shows one colour, over a core that burns.
            float flow = 0.10 * sin(dot(lq, vec3(3.0, 4.0, 2.0)) + t * 0.6);
            base = rgInk(0.93 + 0.52 * ndv + flow) * 0.85 + 0.08;
            emit = rgInk(1.35 - 0.5 * ndv + flow) * (0.26 + 0.22 * gMid + 0.12 * gCurl) + mix(rgInk(0.80), vec3(1.0, 0.9, 0.7), 0.5) * smoothstep(0.66, 0.28, r) * 1.7;
            gloss = 1.4;
        }

        float ao = mix(1.0, terraStepAO(used), mat == M_LAND ? 0.55 : 0.3);
        vec3 sunCol = vec3(1.0, 0.93, 0.84);
        vec3 fill = rgInk(0.72) * 0.45 + 0.10;
        col = base * (sunCol * (0.95 * dif + 0.25 * wrapL) + fill * (0.6 + 0.4 * n.y));
        // The film on everything: a second hue that slides with the angle.
        vec3 film = rgInk(0.35 + 0.9 * ndv + 0.12 * n.x);
        col += film * fre * 0.55 * gloss;
        // Wet things hold the sky; the grooves between the fins are full of it.
        if (mirror > 0.01) col += rgSky(reflect(rd, n), ax) * mirror * (0.25 + 0.75 * fre);
        col += sunCol * spec * gloss * 0.7;
        col *= ao;
        col += emit;
        if (gCurl > 0.0 && mat != M_SEED) col += base * rgInk(0.05) * gCurl * 2.6 / (1.0 + 0.10 * dot(toSeed, toSeed));

        float haze = 1.0 - exp(-pow(hitT * mix(0.055, 0.035, gCurl) / gTerraReach, 1.6));
        col = mix(col, mix(sky, rgInk(0.82) * 0.4, 0.5 * gCurl), haze * (1.0 - wake));
    }
    // The Seed's glow, and the planet's thin air.
    col += rgInk(0.08) * exp(-max(miss - 0.9, 0.0) * 2.6) * step(sb, 0.0) * (0.16 + 0.24 * gCurl + 0.16 * gKick) * (hitT > 0.0 ? 0.6 : 1.0);

    col *= 0.90 + 0.12 * clamp(SND_LEVEL, 0.0, 1.5);
    col *= 0.82 + 0.18 * (1.0 - smoothstep(0.5, 2.2, length(uv)));
    col = col * (1.0 + 0.12 * col) / (1.0 + 0.28 * col);
    fragColor = vec4(grade(col), 1.0);
}
