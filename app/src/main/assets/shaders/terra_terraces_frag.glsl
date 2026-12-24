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

// Terrain Terraces: THE LEAPER. A jewel of nested solids crosses a sea at dusk by jumping, one leap every
// two beats, from block to block, trailing a tree of light, and we go backwards before it. With every landing it
// re-folds: each shell swells into the place of the one round it, the core opens to a cage and shows a new core.
// GEOMETRY: cube-fold KIFS blocks under a jewel of mirror-folded polyhedra (icosahedral and cubic families, nested without end). No two blocks are alike and none is a cube: a palace of
// windows, a coral, a sponge, a heart of stained glass, a geode, each a different body of one fractal. The block
// ahead hangs in the air as a drop and condenses into its carving as the jewel comes down on it; the one behind
// melts and sinks. Over the horizon the mother block turns, a hollow world with a fire in its rooms, and folds
// itself into another palace as we watch. Two great corals at a time climb out of the sea beside the way.
//
// THE FRACTAL is cube folds (folds()): mirror, sort the axes, turn twice, scale about a corner, step aside, the
// family the Menger sponge is one member of. Six numbers say which body it is, so cutOf() can run from one to the
// next with no cut anywhere, and the least the point came to on its way (the orbit traps) colours it, nested like
// the form is. The light tree and the corals are the other sort of fold, a branch and a smaller mirrored rest. The sky's lace
// is a box and a ball fold in the plane, and the fine engraving on jewel, coral and sea five rounds of mirror and inversion.
//
// THE WALK DOWN THE RAY reads one block (never stepping past its stretch of the way), the jewel and its tree inside
// their balls, and the knife once, for the block or the mother, never both. The sea is a root. Everything
// dear in main() is called from one place with its arguments chosen first, which keeps the first compile short.
//
// ---- audio ------------------------------------------------------------------
//
//   beats      one leap to two beats, landing on the beat: gather, bristle to a star, roll over, squash, re-fold
//   landing    a ring of light runs over the block and a ring of waves over the sea
//   kick       winds the mother block's folds, and swells the tree and the jewel's points
//   snare      whips the tree, and wrenches the carvings
//   hats       glints in the seams and along the jewel's rims
//   mid        the fire in the mother block, the light in the sea, and how far her rooms stand open
//   melody     folds the mother block from palace to palace, and lifts the eye from the sea up to a bird's view, and churns the marbled sky
//   build up   a stair, a step to every bar (and the mother block turns on by a step): the
//              blocks soften; the mother block comes near and opens; the sea floods in;
//              the world curls and the sky turns its colours; the blocks run and the eye sinks under the tree. All
//              the while the inks go round and the tree climbs; a longer build breathes through the steps again
//   drop       the tree bursts over the whole sky, the jewel stands in long points, the mother block opens, and the heavens turn a quarter with
//              every leap, so what was wall is floor
// Brightness follows SND_INTENSITY only.
//
// ---- the knobs --------------------------------------------------------------
//
//   0 PULSE    "Leap height"    from small hops to great flying leaps, the jewel a long star, with hard landings
//   1 TEXTURE  "Block carving"  from smooth pebbles to gilded stone lace
//   2 FLOW     "Meltdown"       from crisp cut stone to blocks that run like wax
//   3 TONE     "World colours"  walks sea, stone and jewel round the inks, matt to polished
//   4 BUILD    "Light tree"     from a few buds to a branching crown over the whole sky
//   5 SPACE    "World bend"     from inside a bowl, close to the jewel, to a small planet seen from afar
//
// Complexity and Fractal carve deeper; Chaos (Warp, Turbulence) melts and wrings the blocks, Twist wrings them (and turns the
// picture, as everywhere); Energy scales every reaction; Speed the slow changes; Spawn brings on the drop's tree and open
// mother block without a drop; the front layer draws the jewel near, the back layer the mother block; Life lets
// spirit lights loose round the jewel. Detail (uSteps) is the budget of the walk.
#define LH_MAX_STEPS 120
#define LH_FAR 46.0
/** World units from one block to the next. */
#define LH_GAP 3.7
#define LH_SEA (-3.6)

// ---- this frame -------------------------------------------------------------

float gClock;
float gHop;          // jumps so far, whole part
float gF;            // and where in the jump, 0 at a landing
float gAir;          // 0..1 along the flight, 0 while it stands
float gSquash;       // the landing's give, 1 at the touch
float gCrouch;       // gathering for the next
float gStretch;      // -1..1, flat at the start of the flight .. drawn long at its end
vec3 gGem;          // where the jewel's lowest point is
mat2 gTumble;
// the tree of light's turns, one for the frame: rooted and blown back, round its trunk; then what every fork turns by
mat2 gTreeLean;
mat2 gTreeRound;
mat2 gForkRound;
mat2 gForkLean;
float gUnfold;       // 0..1 over a leap: every shell of the jewel on its way to the next size
float gStar;         // its faces: raised to points, or dented
float gSway;         // the tree lags behind
float gCrown;        // the tree's growth
float gCarve;        // how deep the folds bite, 0..1
float gLace;         // past that, how far the walls are worn through; below 0 they are swollen shut
float gMelt;
float gCurl;
float gSea;          // the sea's height
float gKick;
float gOpen;         // the mother block unfolding
float gChrome;
mat3 gMotherTurn;
vec3 gMotherAt;
vec3 gMotherWay;     // the same from the eye, in the sky's own frame
float gInk;          // the build turns every colour on by a step a bar
float gTint;         // and how far the sky follows
vec4 gMotherFold;
vec2 gMotherSkew;
/** The two great corals: their feet, and the growth each is (w). */
vec4 gCoral[2];
/** The five blocks in sight, two behind the jewel to two ahead: middle; half size; fold: scale, offsets; angles, melt, hull. */
vec3 gBlockAt[5];
vec3 gBlockSize[5];
vec4 gBlockFold[5];
vec4 gBlockForm[5];
/** Its stand: lobes, how deep, how narrow, how turned. */
vec4 gStand[5];

/** What the last field read was nearest to: 0 none, 1 block, 2 jewel, 3 mother, 4 tree, 5 coral. */
float gWhat;
float gWhich;
/** Orbit traps and the point in the thing's own frame. */
vec3 gTrap;
vec3 gOwn;
/** Nearest pass to the tree, for its light in the air. */
float gNearTree;

mat2 turn(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, -s, s, c);
}

float meld(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

float limb(vec3 p, vec3 a, vec3 b, float ra, float rb) {
    vec3 pa = p - a;
    vec3 ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - mix(ra, rb, h);
}

float rnd(float n, float salt) {
    return terraRand(mod(n, 256.0), salt);
}

/** Where the block of jump n stands, z counted from the jewel's last block. */
vec3 blockAt(float m) {
    float n = gHop + m;
    float side = mod(n, 2.0) < 0.5 ? -1.0 : 1.0;
    return vec3(side * (0.35 + 0.25 * rnd(n, 1.0)), 0.7 * (rnd(n, 2.0) - 0.5), -m * LH_GAP);
}

// ---- the knife --------------------------------------------------------------

/**
 * Cube folds: mirror, sort the axes, turn twice, scale about a corner, step aside (the family the Menger sponge is
 * one member of). f: scale, the corner's y and z, the size of the last cube; g: the two turns. A small move of
 * these numbers makes a lantern a coral, a sponge, a geode. Returns the distance, about 1 across; sets gTrap.
 */
float folds(vec3 z, vec4 f, vec2 g, float px) {
    float dr = 1.0;
    mat2 a = turn(g.x);
    mat2 b = turn(g.y);
    float lift = 0.5 * f.z * (f.x - 1.0);
    vec3 trap = vec3(1.0);
    for (int i = 0; i < 6; i++) {
        z = abs(z);
        if (z.x < z.y) z.xy = z.yx;
        if (z.x < z.z) z.xz = z.zx;
        if (z.y < z.z) z.yz = z.zy;
        z.xy = a * z.xy;
        z.yz = b * z.yz;
        z = z * f.x - vec3(1.0, f.y, f.z) * (f.x - 1.0);
        if (z.z < -lift) z.z += 2.0 * lift;
        dr *= f.x;
        trap = min(trap, vec3(abs(z.x) * 0.5, length(z.yz) * 0.4, length(z) * 0.3));
        if (px * dr > 0.24) break;
    }
    gTrap = trap;
    vec3 e = abs(z) - f.w;
    return (length(max(e, 0.0)) + min(max(e.x, max(e.y, e.z)), 0.0)) / dr;
}

/** Eight cuts found by hand, each its own body: f then g. x runs through them, blending. */
void cutOf(float x, out vec4 f, out vec2 g) {
    const vec4 F[8] = vec4[8](vec4(3.0, 1.0, 1.0, 1.0), vec4(3.0, 1.0, 1.0, 1.0), vec4(2.6, 1.0, 0.6, 1.0), vec4(2.2, 0.0, 0.5, 1.0),
                              vec4(2.5, 0.2, 0.8, 1.0), vec4(1.7, 1.0, 1.0, 0.7), vec4(1.6, 0.6, 0.4, 0.7), vec4(2.0, 0.6, 0.3, 1.0));
    const vec2 G[8] = vec2[8](vec2(0.0, 0.10), vec2(0.0, 0.25), vec2(0.1, 0.30), vec2(0.7, 0.0),
                              vec2(-0.2, 0.60), vec2(0.3, 0.60), vec2(0.5, 0.40), vec2(0.5, 0.30));
    float i = floor(x);
    float w = smoothstep(0.2, 0.8, x - i);
    int a = int(mod(i, 8.0));
    int b = (a + 1) % 8;
    f = mix(F[a], F[b], w);
    g = mix(G[a], G[b], w);
}

/** Into the frame of block k, whose top is at y = 0. Molten, it hangs in the air as a drop of itself, and runs. */
vec3 blockFrame(vec3 p, int k) {
    vec4 form = gBlockForm[k];
    p.y += gBlockSize[k].y;
    float low = max(-p.y / gBlockSize[k].y + 0.2, 0.0);
    p.xz /= 1.0 + form.z * 0.35 * sin(5.0 * p.y + 3.0 * gClock + form.w * 6.0) * low;
    p.y += form.z * 0.25 * low * sin(4.0 * p.x + 2.0 * p.z + form.w * 9.0);
    return p;
}

/** The block round its folds' distance d (world units), the drop it melts into, and the stand it is landed on. */
float blockBody(vec3 p, int k, float drop, float d, float least) {
    // Carving is how deep the folds bite: without it the block is a smooth pebble of the same size.
    d = meld(d + 0.008 * least * max(gLace, 0.0), drop + (0.55 * gCarve + 0.3 * max(gLace, 0.0)) * least, 0.1);
    d = mix(d, drop, clamp(1.15 * gBlockForm[k].z + 1.0 - smoothstep(0.0, 0.45, gCarve), 0.0, 1.0));
    float y = p.y - gBlockSize[k].y;
    // Round, square, lobed or a star, narrow or wide: each block its own.
    vec4 st = gStand[k];
    float a = atan(p.z, p.x + 1e-5);
    float r = length(p.xz) / (1.0 + st.y * cos(st.x * a + gClock * 0.2)) * st.z;
    vec2 c = vec2(r - 0.50 + 0.30 * smoothstep(-0.06, -0.5, y) + 0.05 * st.w * sin(22.0 * y), abs(y + 0.36) - 0.33);
    float stand = length(max(c, 0.0)) + min(max(c.x, c.y), 0.0) - 0.03;
    if (stand < d) gTrap = vec3(-1.0, r, y);
    return meld(d, stand, 0.10);
}

// ---- the leaping jewel ------------------------------------------------------

/** The tree of light, grown by a branching fold: a limb, then a mirrored, turned, smaller copy of the rest. */
float lightTree(vec3 p, float px) {
    float d = 1e3;
    float s = 1.0;
    float grow = gCrown;
    for (int i = 0; i < 6; i++) {
        float len = 0.30 * grow;
        float h = clamp(p.y / len, 0.0, 1.0);
        float r = 0.045 - 0.012 * h;
        d = min(d, (length(p - vec3(0.0, h * len, 0.0)) - r) * s);
        if (s * 0.04 < px * 0.5) break;
        p.y -= len * 0.94;
        p.xz = gForkRound * p.xz;
        p.x = abs(p.x);
        p.xy = gForkLean * p.xy;
        p /= 0.74;
        s *= 0.74;
    }
    return d;
}

/**
 * One shell of the jewel, about 1 in radius: a solid of the icosahedron's or the cube's family. Both are folded into
 * their one corner by mirrors, where a solid is no more than three planes, on the axes of its corner's three points,
 * so three distances (f.xyz) say which it is and f.w leans it from the one family to the other. x: distance to its
 * faces, raised to points by `star`; y: how far the face's rim is.
 */
vec2 shell(vec3 p, vec4 f, float star) {
    const vec3 M = vec3(-0.5, -0.80901699, 0.30901699);
    vec3 a = p;
    for (int i = min(int(uSpawn), 0); i < 4; i++) {
        a.xy = abs(a.xy);
        a -= 2.0 * min(0.0, dot(a, M)) * M;
    }
    a.xy = abs(a.xy);
    vec3 b = abs(p);
    if (b.x < b.y) b.xy = b.yx;
    if (b.x < b.z) b.xz = b.zx;
    if (b.y < b.z) b.yz = b.zy;
    vec3 v = mix(vec3(a.z, dot(a, vec3(0.52573111, 0.0, 0.85065081)), dot(a, vec3(0.0, 0.35682209, 0.93417236))),
                 vec3(b.x, (b.x + b.y + b.z) * 0.57735027, (b.x + b.y) * 0.70710678), f.w) - f.xyz;
    // The mirror a face of each kind meets its like in, and so its rim.
    vec3 rim = mix(vec3(dot(a, M), a.x, a.y), vec3((b.x - b.y) * 0.70710678, b.z, (b.y - b.z) * 0.70710678), f.w);
    // Over a face, the rim as seen from the foot of the plumb line: so points close at any height.
    vec3 foot = rim - max(v, 0.0) * mix(vec3(0.309017, 0.525731, 0.356822), vec3(0.707107, 0.577350, 0.5), f.w);
    if (v.y > v.x) { v.xy = v.yx; rim.xy = rim.yx; foot.xy = foot.yx; }
    if (v.z > v.x) { v.xz = v.zx; rim.xz = rim.zx; foot.xz = foot.zx; }
    float e = max(min(rim.x, v.x - max(v.y, v.z)), 0.0);
    return vec2((v.x - star * clamp(foot.x, 0.0, e)) / (1.0 + abs(star)), e);
}

/**
 * The solid of shell n, u of the way through its life. Every other one is of the cube's family, and each is cut from
 * one solid into its opposite as it grows (cube to octahedron, dodecahedron to icosahedron) by way of all between,
 * with its edges planed off by an amount of its own.
 */
vec4 solidOf(float n, float u) {
    u = rnd(n, 21.0) < 0.5 ? u : 1.0 - u;
    float plane = rnd(n, 22.0);
    return mod(n, 2.0) < 0.5 ? vec4(mix(0.70, 1.12, u), mix(1.12, 0.68, u), mix(0.83, 1.10, plane), 1.0)
                             : vec4(mix(0.93, 1.10, plane), mix(0.86, 1.08, u), mix(1.08, 0.86, u), 0.0);
}

/**
 * The jewel: shells in shells, without end. With every landing each grows into the place of the one round it: the
 * outer wears away to a hair and is gone, the core opens into a cage, and a new core is showing in it.
 */
float jewel(vec3 p) {
    float sq = 0.34 * gSquash + 0.24 * gCrouch - 0.22 * gStretch;
    p -= gGem;
    p.y /= 1.0 - sq;
    p.xz *= 1.0 - 0.5 * sq;
    p.y -= 0.90;
    p.yz = gTumble * p.yz;
    float best = 1e3;
    for (int i = min(int(uSpawn), 0); i < 3; i++) {
        float age = float(i) + 1.0 - gUnfold;
        if (age < 0.12) continue;  // worn away
        float n = gHop + float(i);
        float size = 0.88 * exp2(-0.86 * (age - 1.0));
        vec3 q = p / size;
        float way = mod(n, 2.0) < 0.5 ? 1.0 : -1.0;
        q.xz = turn(way * (0.5 * gClock + 1.1 * gUnfold) + n) * q.xz;
        // The core's faces grow to points, out through the windows of the cage round it.
        vec2 at = shell(q, solidOf(n, clamp((3.0 - age) / 2.6, 0.0, 1.0)), 1.8 * gStar * smoothstep(1.4, 1.95, age));
        float bar = 0.13 + smoothstep(1.35, 1.95, age);
        float d = max(max(at.x, (at.y - bar) * 0.8), -(at.x + 0.14));
        // Outgrown, it is wires along the edges, then threads of light, then nothing.
        float wire = length(at) - 0.045 * smoothstep(0.15, 0.8, age) + 0.3 * smoothstep(0.22, 0.02, age);
        d = mix(d, wire, smoothstep(0.98, 0.65, age)) * size;
        if (d < best) {
            best = d;
            gTrap = vec3(at.y, age, n);
            gOwn = q;
        }
    }
    return best * 0.95;
}

// ---- far things -------------------------------------------------------------

float coral(vec3 p, float seed, float px) {
    float d = 1e3;
    float s = 1.0;
    gOwn = p;
    gTrap = vec3(1.0);
    mat2 round_ = turn(0.9 + seed);
    for (int i = 0; i < 7; i++) {
        float h = clamp(p.y / 1.5, 0.0, 1.0);
        d = meld(d, (length(p - vec3(0.0, h * 1.5, 0.0)) - 0.34 + 0.12 * h) * s, 0.25 * s);
        gTrap = min(gTrap, vec3(abs(p.x), abs(p.z), length(p)));
        if (s * 0.3 < px) break;
        p.y -= 1.4;
        p.xz = round_ * p.xz;
        p.x = abs(p.x);
        p.xy = turn(-0.62 - 0.3 * seed + 0.06 * sin(gClock * 0.5 + float(i))) * p.xy;
        p /= 0.72;
        s *= 0.72;
    }
    return d;
}

// ---- the field --------------------------------------------------------------

/** The world bends away from the eye, or up round it. */
float bent(vec3 p) {
    float z = p.z + gF * LH_GAP;  // the top of the world goes with the jewel
    return p.y + gCurl * z * z;
}

float leapMap(vec3 p, float px) {
    p.y = bent(p);
    float best = 1e3;
    float what = 0.0;
    float which = 0.0;
    vec3 trap = vec3(1.0);
    vec3 own = p;
    // The block whose stretch of the way this is; the next stretch is never stepped past.
    float m = clamp(floor(-p.z / LH_GAP + 0.5), -2.0, 2.0);
    int k = int(m) + 2;
    vec3 q = blockFrame(p - gBlockAt[k], k);
    float least = min(gBlockSize[k].x, min(gBlockSize[k].y, gBlockSize[k].z));
    vec3 z = q / gBlockSize[k];
    float drop = (length(z) - 0.86) * least;
    // Far off, the mother block. A point is near one of the two at most, so the knife is called once.
    vec3 o = p - gMotherAt;
    float far = length(o) - 7.6;
    bool isBlock = drop < 0.75 * least;
    bool isMother = !isBlock && far < 0.8;
    float d = 1e3;
    if (isBlock || isMother) {
        float unit = isBlock ? least : 7.5;
        d = unit * folds(isBlock ? z : gMotherTurn * o / 7.5, isBlock ? gBlockFold[k] : gMotherFold, isBlock ? gBlockForm[k].xy : gMotherSkew, (isBlock ? px : 1.5 * px) / unit);
    }
    if (isBlock) d = blockBody(q, k, drop, d, least);
    else best = min(best, drop * 0.8);
    if (!isMother) best = min(best, far);
    else d = (d + (gLace > 0.0 ? 0.02 : 0.16) * gLace) * 0.8;
    if (d < best) {
        best = d;
        what = isBlock ? 1.0 : 3.0;
        which = float(k);
        trap = gTrap;
        own = isBlock ? z : o;
    }
    float wall = 0.5 * LH_GAP - abs(p.z - gBlockAt[k].z);
    if (abs(m) < 2.0 || wall > 0.0) best = min(best, max(wall, 0.0) + 0.12);
    // The jewel and its tree, inside their own balls.
    vec3 h = p - gGem - vec3(0.0, 0.90, 0.0);
    d = length(h) - 1.65;
    if (d > 0.3) {
        best = min(best, d);
    } else {
        d = jewel(p);
        // Jewel and stone give into each other at the landing.
        if (d < best) {
            what = 2.0;
            trap = gTrap;
            own = gOwn;
        }
        best = meld(best, d, 0.02 + 0.22 * gSquash);
    }
    vec3 a = p - gGem;
    a.y /= 1.0 - 0.28 * gSquash - 0.22 * gCrouch;
    a.y -= 0.90;
    float reach = 1.35 * gCrown + 0.45;
    d = length(a - vec3(0.0, 0.4 * reach, 0.0)) - reach;
    if (d > 0.25) {
        best = min(best, d);
    } else {
        // Rooted under the shell, four limbs round, blown back along the leap.
        a.yz = gTreeLean * a.yz;
        a.y -= 0.42;
        a.xz = gTreeRound * a.xz;
        a.xz = abs(a.xz);
        if (a.x < a.z) a.xz = a.zx;
        a.xy = turn(-0.42) * a.xy;
        d = lightTree(a, px);
        gNearTree = min(gNearTree, d);
        if (d < best) {
            best = d;
            what = 4.0;
            own = a;
        }
    }
    // Two great corals out in the sea, one to a hand, each of its own growth.
    float hand = p.x < 0.0 ? 0.0 : 1.0;
    vec3 r = (p - gCoral[int(hand)].xyz) / 1.5;
    d = 1.5 * (length(r - vec3(0.0, 3.0, 0.0)) - 4.6);
    if (d > 0.6) {
        best = min(best, d);
    } else {
        d = 1.5 * coral(r, gCoral[int(hand)].w, px / 1.5);
        if (d < best) {
            best = d;
            what = 5.0;
            which = hand;
            trap = gTrap;
            own = gOwn;
        }
    }
    gWhat = what;
    gWhich = which;
    gTrap = trap;
    gOwn = own;
    return best;
}

// ---- colour -----------------------------------------------------------------

/** Sea green, tangerine, rose, cream, ultramarine: the world's five inks, a third of each from the user's palette. */
vec3 ink(float t) {
    const vec4 S[5] = vec4[5](vec4(0.02, 0.62, 0.56, 0.52), vec4(1.0, 0.40, 0.10, 0.00), vec4(0.96, 0.14, 0.42, 0.10),
                              vec4(1.0, 0.80, 0.46, -0.10), vec4(0.10, 0.20, 0.86, 0.32));
    // TONE walks the whole world round the inks.
    float x = fract(t + gInk + 0.8 * (gChrome - 0.5)) * 5.0;
    int i = min(int(x), 4);
    vec4 c = mix(S[i], S[(i + 1) % 5], smoothstep(0.15, 0.85, x - float(i)));
    return mix(c.rgb, terraPal(c.w), 0.35);
}

/** Lines of a folded and inverted space: engraving that goes on dividing. x the line, y a slow tone. */
vec2 engrave(vec3 p, float fade) {
    vec3 q = p;
    float line = 1e3;
    float s = 1.0;
    float tone = 0.0;
    for (int i = 0; i < 5; i++) {
        q = abs(q) - vec3(0.42, 0.31, 0.37);
        float k = 0.62 / clamp(dot(q, q), 0.12, 1.0);
        q *= k;
        s *= k;
        q.xy = turn(0.5) * q.xy;
        line = min(line, abs(q.y - 0.1) / s);
        tone += exp(-6.0 * abs(length(q) - 0.5));
    }
    return vec2(1.0 - smoothstep(0.010 + fade, 0.024 + 2.0 * fade, line), 0.25 * tone);
}

/** The sky: night green down to a burning horizon, with a lace of box folds round the mother block. */
vec3 leapSky(vec3 rd, float roll) {
    float h = rd.y + gCurl * 6.0;
    vec3 c = mix(vec3(1.0, 0.56, 0.26), vec3(0.62, 0.10, 0.36), smoothstep(-0.02, 0.10, h));
    c = mix(c, vec3(0.03, 0.17, 0.27), smoothstep(0.05, 0.30, h));
    c = mix(c, vec3(0.01, 0.04, 0.11), smoothstep(0.25, 0.8, h));
    c = mix(c, c * (0.5 + terraPal(0.08 + 0.4 * h + gInk)), 0.35 + 0.65 * gTint);
    // Marble, not air: a field that is bent by itself, in contours, from the burning edge to the zenith.
    vec2 m = vec2(rd.x * 1.7, h * 4.2) + vec2(0.0, 0.10 * gClock);
    vec2 was = m;
    for (int i = min(int(uSpawn), 0); i < 4; i++) {
        float k = float(i);
        m += (0.62 / (1.0 + 0.55 * k)) * sin((1.25 + 0.6 * k) * m.yx + vec2(0.31, -0.23) * gClock + 1.7 * k + vec2(0.0, 0.5 * SND_MID_TIME));
    }
    float drift = length(m - was);
    float vein = 0.5 + 0.5 * cos(5.0 * m.x + 3.0 * m.y);
    float high = smoothstep(0.02, 0.35, h);
    c *= 0.42 + 0.75 * vein;
    c += mix(ink(0.30 * drift + 0.1 * m.y), c, 0.35) * smoothstep(0.55, 1.0, vein) * mix(0.10, 0.34, high);
    c += ink(0.5 + 0.30 * drift) * smoothstep(0.10, 0.0, abs(vein - 0.5)) * 0.22;
    vec2 q = turn(roll) * ((rd.xy / max(rd.z, 0.15) - gMotherWay.xy / gMotherWay.z) * 1.25);
    float r = length(q);
    vec2 z = q;
    float s = 1.0;
    float d = 1e3;
    float hue = 0.0;
    float sc = 1.62 + 0.18 * sin(gClock * 0.11) + 0.25 * gOpen;
    for (int i = 0; i < 7; i++) {
        z = clamp(z, -0.62, 0.62) * 2.0 - z;
        float k = clamp(0.95 / dot(z, z), 1.0, 2.6);
        z = z * k * sc + q;
        s *= k * sc;
        if (s > 40.0) break;
        float l = abs(abs(z.x) - abs(z.y)) / s + 0.0004 * s;
        if (l < d) hue = float(i);
        d = min(d, l);
    }
    float lace = exp(-d * 90.0) + 0.25 * exp(-d * 16.0);
    c += ink(0.17 * hue + 0.1 * gClock * 0.2) * lace * (0.20 + 0.55 * gOpen) * smoothstep(0.02, 0.2, h) * exp(-r * 0.9);
    return c + vec3(0.8, 0.95, 1.0) * terraStars(rd, 0.010) * smoothstep(0.15, 0.4, h);
}

void main() {
    vec2 uv = view();
    terraSetup();
    gClock = terraTime();
    float energy = terraEnergy();
    float drive = clamp(uSoundDrive, 0.0, 1.5);
    float pulse = 2.0 * terraKnobN(0);
    float swell = clamp(SND_INTENSITY * uSoundDrive, 0.0, 1.5);
    float mid = clamp(SND_MID_PRESENCE * drive * energy, 0.0, 1.2);
    float hat = clamp(SND_HAT_ENV * drive * energy, 0.0, 1.0);
    float snare = clamp(SND_SNARE_ENV * drive * energy, 0.0, 1.0);
    gKick = clamp(SND_KICK_ENV * drive * energy, 0.0, 1.2);
    float state = floor(SND_SECTION_STATE + 0.5);
    float drop = max(gSong.drop, clamp(uSpawn, 0.0, 1.0));
    // The build climbs a stair, one step to a bar, each its own change
    // (made early in the bar: the tracker may still move the bar's phase later on); the drop's first bar lets all go.
    float climb = SND_CLIMB;
    float held = 1.0 - gSong.drop;
    // Past its fifth bar a long build keeps breathing through the steps it has, and the colours go on turning.
    float longer = 0.5 - 0.5 * cos(TERRA_TAU * max(climb - 5.0, 0.0) / 4.0);
    float soften = clamp(climb, 0.0, 1.0) * held * (1.0 - 0.7 * longer);
    float approach = clamp(climb - 1.0, 0.0, 1.0) * held;
    float flood = clamp(climb - 2.0, 0.0, 1.0) * held * (1.0 - 0.6 * longer);
    float curl = clamp(climb - 3.0, 0.0, 1.0) * held * (1.0 - 0.8 * longer);
    float brim = clamp(climb - 4.0, 0.0, 1.0) * held;
    float build = 0.2 * (soften + approach + flood + curl + brim);
    gInk = 0.2 * climb;
    gTint = curl;

    // ---- the jump: one every two beats, down on the beat ----
    float jumps = 0.5 * gSong.beats;
    gHop = floor(jumps);
    gF = jumps - gHop;
    gAir = clamp((gF - 0.16) / 0.84, 0.0, 1.0);
    gSquash = exp(-gF * 16.0) * smoothstep(-0.02, 0.02, gF) * min(0.5 + 0.5 * pulse, 1.4);
    gCrouch = smoothstep(0.04, 0.12, gF) * (1.0 - smoothstep(0.13, 0.22, gF));
    gStretch = smoothstep(0.0, 0.10, gAir) * (1.0 - smoothstep(0.25, 0.55, gAir)) * -1.0 + smoothstep(0.55, 0.85, gAir) * (1.0 - smoothstep(0.93, 1.0, gAir));
    float leap = 1.45 * (0.15 + 0.85 * pulse) * (0.7 + 0.3 * min(energy, 1.5));

    float carve = 2.0 * terraKnobN(1) - 1.0 + 0.6 * clamp(gTerraIn.detail, 0.0, 1.0) + 0.7 * uFractal;
    gCarve = clamp(0.75 + 0.75 * carve, 0.0, 1.0);
    gLace = clamp(carve, -1.0, 1.3);
    gMelt = clamp((terraKnobN(2) - 0.5) * 1.6 + 0.25 * gTerraWarp + 0.22 * soften + 0.35 * brim, -0.6, 1.0);
    gChrome = terraKnobN(3);
    float tree = terraKnobN(4);
    gCrown = (tree < 0.5 ? mix(0.25, 1.1, 2.0 * tree) : mix(1.1, 2.5, 2.0 * tree - 1.0)) * (0.95 + 0.70 * build + 1.55 * drop + 0.08 * gKick);
    float space = terraKnobN(5) - 0.5;
    gCurl = 0.004 + (space > 0.0 ? 0.030 : 0.013) * space + 0.012 * curl;
    gSea = LH_SEA + 1.7 * flood;
    gSway = 0.55 * cos(TERRA_TAU * gAir) * step(0.001, gAir) + 0.5 * gSquash + 0.35 * snare + 0.12 * sin(gClock * 1.3);
    gTreeLean = turn(0.30 + 0.45 * gSway);
    gTreeRound = turn(0.35 * gClock);
    gForkRound = turn(1.15 + 0.25 * sin(gClock * 0.3));
    gForkLean = turn(-0.50 - 0.10 * gSway);
    gOpen = clamp(0.35 * mid + 0.7 * approach + drop, 0.0, 1.0);

    for (int k = 0; k < 5; k++) {
        float m = float(k) - 2.0;
        float n = gHop + m;
        float ahead = smoothstep(0.7, 2.0, m - gF);
        float past = smoothstep(0.5, 2.3, gF - m);
        float unborn = smoothstep(1.3, 2.0, m - gF);  // the newest shoots up out of the sea
        vec3 r = vec3(rnd(n, 3.0), rnd(n, 4.0), rnd(n, 5.0));
        gBlockAt[k] = blockAt(m) - vec3(0.0, 2.2 * past * past + 0.5 * ahead + 7.0 * unborn * unborn + (m == 0.0 ? 0.22 * gSquash : 0.0), 0.0);
        gBlockSize[k] = vec3(1.35 + 0.30 * r.x, 0.75 + 0.95 * r.y * r.y, 1.35 + 0.25 * r.z);
        float lobes = floor(3.0 + 6.0 * r.z);
        gStand[k] = vec4(lobes, (r.y > 0.45 ? 0.55 : 0.12) / lobes, 0.85 + 0.4 * r.x, step(0.5, r.x));
        vec4 cut;
        vec2 skew;
        // Each block is its own cut, slowly on its way to another; three steps apart, so neighbours never match.
        cutOf(3.0 * n + 2.0 * r.x + 0.10 * gClock, cut, skew);
        gBlockFold[k] = cut;
        float wring = 0.13 * max(gLace, 0.0) + (0.35 * gTerraTwist + 0.22 * gTerraWarp) * sin(gClock * 0.2 + n) + 0.12 * snare;
        gBlockForm[k] = vec4(skew + vec2(wring, 0.6 * wring), clamp(max(ahead, 0.9 * past) + gMelt, 0.0, 1.0), 2.0 * r.x - 1.0);
    }
    vec3 from = gBlockAt[2];
    vec3 to = gBlockAt[3];
    from.y = blockAt(0.0).y - 0.22 * gSquash;
    to.y = blockAt(1.0).y;
    float glide = mix(gAir, smoothstep(0.0, 1.0, gAir), 0.3);
    gGem = mix(from, to, glide) + vec3(0.0, 4.0 * gAir * (1.0 - gAir) * leap, 0.0);
    // It opens as it lands and creeps on through the flight, rolls a quarter with each leap, and bristles in the air.
    gUnfold = 0.72 * smoothstep(0.0, 0.34, gF) + 0.28 * gF;
    gTumble = turn(-1.5707963 * (mod(gHop, 4.0) + smoothstep(0.0, 1.0, gAir)));
    gStar = clamp(0.15 + (0.6 + 1.2 * pulse) * 4.0 * gAir * (1.0 - gAir) - 0.9 * gSquash + 0.35 * gKick + 0.6 * drop, -0.8, 2.6);

    // ---- the eye goes backwards before it, ----
    vec3 ro;
    vec3 rd;
    camFly(uv - vec2(0.0, 0.10), ro, rd);
    // The eye circles all the while, and climbs and sinks as the melody runs.
    float round = 0.42 * gClock;
    float yaw = 0.72 * sin(round) + 0.06 * uCamPos.x;
    float crane = 0.5 - 0.5 * cos(0.62 * SND_MID_TIME);
    crane = mix(crane, 0.0, 0.85 * brim);
    float back = (6.8 + 1.1 * sin(gClock * 0.31) + (space > 0.0 ? 5.0 : 3.0) * space) * (1.0 - 0.15 * uCamDolly) * (1.0 - 0.15 * uFrontLayer) - 1.5 * brim + 0.9 * drop;
    float ground = mix(blockAt(0.0).y, blockAt(1.0).y, smoothstep(0.0, 1.0, gF));
    vec3 mark = vec3(0.35 * mix(from.x, to.x, smoothstep(0.0, 1.0, gF)), 1.0 + 0.76 * ground + 0.24 * gGem.y, -gF * LH_GAP);
    float rise = 0.2 + 2.9 * crane + 0.05 * uCamPos.y;
    float dip = atan(rise - 0.5, back);
    float bank = 0.13 * cos(round);
    mat3 level = mat3(cos(yaw), 0.0, sin(yaw), 0.0, 1.0, 0.0, -sin(yaw), 0.0, cos(yaw));
    mat3 look = level * mat3(1.0, 0.0, 0.0, 0.0, cos(dip), sin(dip), 0.0, -sin(dip), cos(dip)) * mat3(cos(bank), sin(bank), 0.0, -sin(bank), cos(bank), 0.0, 0.0, 0.0, 1.0);
    // The heavens go round slower than the eye does, and so slide behind the jewel.
    float lag = 0.7 * yaw;
    mat3 heaven = mat3(cos(lag), 0.0, sin(lag), 0.0, 1.0, 0.0, -sin(lag), 0.0, cos(lag));
    rd = look * rd;
    ro = mark + level * vec3(0.0, rise, -back);
    growEye(ro);
    float n0 = gHop + gF;
    // In the drop the heavens turn a quarter with every jump, so what was wall is floor.
    float turns = mod(gHop, 4.0) + smoothstep(0.15, 0.95, gF);
    float roll = drop * 1.5707963 * turns + 0.05 * gClock;
    gMotherWay = vec3(1.6 - 1.2 * drop, 7.4 - 4.2 * crane + 0.4 * drop, 27.0 - 5.0 * approach - 2.0 * brim - 2.0 * drop - 3.0 * uBackLayer);
    gMotherAt = ro + heaven * gMotherWay;
    float ct = cos(gClock * 0.11 + 2.0 * build);
    float st = sin(gClock * 0.11 + 2.0 * build);
    gMotherTurn = mat3(ct, 0.0, st, 0.0, 1.0, 0.0, -st, 0.0, ct) * mat3(cos(roll), sin(roll), 0.0, -sin(roll), cos(roll), 0.0, 0.0, 0.0, 1.0);

    // The melody folds her into another palace every few bars, always by way of the ones between.
    cutOf(6.0 + 0.95 * sin(0.40 * SND_MID_TIME + 0.28 * gClock), gMotherFold, gMotherSkew);
    gMotherSkew += 0.10 * max(gLace, 0.0) + 0.10 * gKick * vec2(0.5, -0.4);
    // The corals are passed: each comes up out of the sea beside the eye, falls behind and goes under far off.
    for (int i = 0; i < 2; i++) {
        float trip = n0 / 9.0 + 0.5 * float(i) + 0.25;
        float age = fract(trip);
        float up = smoothstep(0.02, 0.22, age) * (1.0 - smoothstep(0.85, 1.0, age));
        float kind = rnd(floor(trip) + 40.0 * float(i), 12.0);
        gCoral[i] = vec4((i == 0 ? -1.0 : 1.0) * (3.7 + 1.2 * kind), LH_SEA - 0.8 - 11.0 * (1.0 - up), ro.z + 5.0 + 27.0 * age, kind);
    }

    float pix = 1.0 / (uCamFocal * uResolution.y * 0.5);
    vec3 sun = normalize(level * vec3(-0.5, 0.45, -0.75));

    // ---- the sea, met by a root (it bends with the world) ----
    float topZ = ro.z + gF * LH_GAP;
    float qa = gCurl * rd.z * rd.z;
    float qb = rd.y + 2.0 * gCurl * topZ * rd.z;
    float qc = ro.y + gCurl * topZ * topZ - gSea;
    float seaT = 1e4;
    float disc = qb * qb - 4.0 * qa * qc;
    if (abs(qa) < 1e-6) seaT = qb < 0.0 ? -qc / qb : 1e4;
    else if (disc > 0.0) {
        float w = -0.5 * (qb + (qb < 0.0 ? -1.0 : 1.0) * sqrt(disc));
        vec2 two = vec2(w / qa, qc / w);
        two = mix(vec2(1e4), two, greaterThan(two, vec2(0.0)));
        seaT = min(two.x, two.y);
    }

    float t = 1.2;
    float end = min(seaT, LH_FAR);
    float hitT = -1.0;
    float used = 0.0;
    float last = 1.0;
    gNearTree = 1e3;
    float glow = 0.0;
    for (int i = 0; i < LH_MAX_STEPS; i++) {
        if (float(i) >= uSteps) break;
        used = float(i);
        gNearTree = 1e3;
        float d = leapMap(ro + rd * t, t * pix);
        glow += exp(-gNearTree * 14.0) * min(max(d, 0.0), 0.2);
        last = d;
        if (d < t * pix) {
            hitT = t;
            break;
        }
        t += d * 0.85;
        if (t > end) break;
    }
    if (hitT < 0.0 && t < end && last < 8.0 * t * pix) hitT = t;

    // ---- what is there ----
    // Everything dear is called once, its arguments chosen first: the field, the sky, the engraving, the inks.
    float what = 0.0;
    float which = 0.0;
    vec3 trap = vec3(1.0);
    vec3 own = vec3(0.0);
    vec3 n = vec3(0.0, 1.0, 0.0);
    float ao = 1.0;
    float at = hitT > 0.0 ? hitT : seaT;
    vec3 p = ro + rd * min(at, 200.0);
    float fine = at * pix;
    vec3 mirror = rd;
    vec3 cutAt = vec3(0.0);
    vec3 dyes = vec3(0.0);
    float wave = 0.0;
    float h = 0.0;
    if (hitT > 0.0) {
        n = vec3(0.0);
        float e = max(fine, 0.002);
        // What was hit, four corners for the normal, two steps out for the hollows.
        for (int i = min(int(uSpawn), 0); i < 7; i++) {
            vec3 s = i == 0 ? vec3(0.0) : (i < 5 ? vec3(i == 1 || i == 4 ? 1.0 : -1.0, i > 2 ? 1.0 : -1.0, i == 2 || i == 4 ? 1.0 : -1.0) : n);
            float d = leapMap(p + s * (i < 5 ? e : (i == 5 ? 0.07 : 0.28)), e);
            if (i == 0) {
                what = gWhat;
                trap = gTrap;
                own = gOwn;
                which = gWhich;
            } else if (i < 5) {
                n += s * d;
                if (i == 4) n = normalize(n);
            } else {
                ao *= 0.35 + 0.65 * clamp(d / (i == 5 ? 0.06 : 0.22), 0.0, 1.0);
            }
        }
        if (what < 1.5) {
            h = rnd(gHop + which - 2.0, 9.0);
            cutAt = own * 1.1 + h;
            // Nested by the traps, so every ring of every hole is its own colour.
            dyes = h + vec3(1.2 * trap.x, 0.4 + 0.8 * trap.z, 0.2);
        } else if (what < 2.5) {
            cutAt = own * 0.9 + rnd(trap.z, 14.0);
            dyes = rnd(trap.z, 15.0) + vec3(0.9 * trap.x, 0.25 + 0.5 * trap.x, 0.55);
        } else if (what < 3.5) {
            dyes = vec3(0.62 + 0.9 * trap.x, 0.05 + 0.7 * trap.z, 0.4);
        } else if (what < 4.5) {
            dyes = vec3(0.12 * gClock + 0.5 * length(own));
        } else {
            cutAt = own * 0.7;
            dyes = vec3(0.30, 0.55, 0.10) + gCoral[int(which)].w * 1.7;
        }
    } else if (seaT < 1e3) {
        what = 9.0;
        vec2 w = vec2(p.x, p.z - LH_GAP * mod(gHop, 1024.0));
        vec2 under = p.xz - gBlockAt[2].xz;
        float rr = max(length(under), 0.1);
        // A landing sends a ring over the sea.
        wave = sin(rr * 5.0 - gF * 14.0) * exp(-abs(rr - gF * 6.0) * 0.9) * exp(-gF * 2.0) * pulse;
        n = normalize(vec3(0.10 * sin(w.x * 1.7 + gClock + sin(w.y)) + 0.35 * wave * under.x / rr, 1.0, 0.10 * cos(w.y * 1.3 - gClock * 0.8 + sin(w.x * 1.3)) + 0.35 * wave * under.y / rr));
        mirror = reflect(rd, n);
        mirror.y = abs(mirror.y);
        cutAt = vec3(w.x * 0.30, 0.2 * sin(gClock * 0.1), w.y * 0.30);
        fine *= 0.4;
        dyes = vec3(0.02);
    }
    vec3 sky = vec3(0.0);
    vec3 over = vec3(0.0);
    for (int i = min(int(uSpawn), 0); i < 2; i++) {
        if (i == 1 && what < 8.0) break;
        vec3 c = leapSky(normalize((i == 0 ? rd : mirror) * heaven), roll);
        if (i == 0) sky = c;
        else over = c;
    }
    vec2 cut = what > 0.5 && (what < 2.5 || what > 4.5) ? engrave(cutAt, 1.5 * fine) : vec2(0.0);
    if (what > 8.0) dyes += 0.25 * cut.y;
    mat4x3 dye = mat4x3(0.0);
    for (int i = min(int(uSpawn), 0); i < 4; i++) dye[i] = ink(i == 0 ? dyes.x : (i == 1 ? dyes.y : (i == 2 ? dyes.z : 0.12 * gClock + 0.1)));

    vec3 col = sky;
    vec3 gold = vec3(1.0, 0.70, 0.30);
    float rim = pow(1.0 - max(dot(n, -rd), 0.0), 4.0);
    if (what > 8.0) {
        float far = exp(-max(seaT - 14.0, 0.0) * 0.035 / gTerraReach);
        col = mix(vec3(0.01, 0.13, 0.17), vec3(0.03, 0.05, 0.20), cut.y) + dye[0] * cut.x * (0.30 + 0.6 * mid);
        col = mix(col, over, 0.30 + 0.60 * rim) + gold * max(wave, 0.0) * 0.25;
        col = mix(sky, col, far);
    } else if (what > 0.5) {
        float dif = max(dot(n, sun), 0.0);
        vec3 ref = reflect(rd, n);
        vec3 light = vec3(1.0, 0.86, 0.70) * dif * 1.15 + mix(vec3(0.55, 0.16, 0.24), vec3(0.12, 0.30, 0.42), 0.5 + 0.5 * n.y) * 0.85 + vec3(1.0, 0.36, 0.16) * max(n.z, 0.0) * 0.5;
        float spec = pow(max(dot(ref, sun), 0.0), 40.0);
        vec3 shine = mix(vec3(0.75, 0.2, 0.3), vec3(0.1, 0.35, 0.5), 0.5 + 0.5 * ref.y) + vec3(1.0, 0.8, 0.6) * smoothstep(0.3, 0.9, sin(ref.y * 9.0 + 2.0 * ref.x)) * 0.3;
        vec3 nested = mix(dye[0], dye[1], smoothstep(0.08, 0.40, trap.y));
        if (what < 1.5) {
            float ring = exp(-pow((length(own.xz) - 3.2 * gF) * 4.0, 2.0)) * (which == 2.0 ? 1.0 : 0.25) * pulse;
            if (trap.x < -0.5) {
                // The stand: dark lacquer ringed with gold.
                float leaf = 0.5 + 0.5 * cos((6.0 + floor(h * 9.0)) * atan(own.z, own.x + 1e-5) + 14.0 * (h - 0.5) * trap.y);
                float band = abs(fract(trap.y * (3.0 + 6.0 * h) + 0.25 * leaf * step(0.5, h)) - 0.5);
                col = vec3(0.05, 0.03, 0.09) * light + shine * (0.10 + 0.6 * rim);
                col = mix(col, gold * (light + 0.2), smoothstep(0.32, 0.40, band) * ao);
                col += dye[2] * leaf * smoothstep(0.30, 0.1, band) * (0.35 + 1.2 * ring);
            } else {
                vec3 base = mix(nested, vec3(1.0, 0.92, 0.80), 0.5 * smoothstep(0.35, 0.5, trap.z));
                col = base * light * ao;
                col = mix(col, shine * mix(vec3(1.0), base, 0.6), gChrome * 0.55 + 0.6 * rim * (1.0 - gChrome));
                col = mix(col, gold * (0.25 + light), cut.x * 0.5 * clamp(gLace, 0.0, 1.0));
                // The seams the folds leave are lit from inside; a landing runs along them.
                float seam = exp(-trap.x * 22.0) * 0.7 + 0.25 * cut.x * gCarve;
                col += dye[2] * seam * (0.25 + 0.35 * hat + 1.4 * ring) * gTerraEmit;
            }
        } else if (what < 2.5) {
            // Opal in a golden setting: the film's hue goes with the angle, the rims carry the light, the core is lit.
            vec3 film = 0.5 + 0.5 * cos(TERRA_TAU * (dot(n, -rd) * 1.1 + vec3(0.0, 0.33, 0.67) + trap.x + 0.1 * gClock));
            vec3 base = mix(mix(dye[0], dye[1], smoothstep(0.03, 0.20, trap.x)), film, 0.12 + 0.35 * gChrome);
            float bands = 0.5 + 0.5 * cos(46.0 * trap.x - 5.0 * gClock);
            base *= 0.72 + 0.45 * bands;
            col = base * base * light * (0.35 + 0.65 * ao);
            col = mix(col, shine * mix(vec3(1.0), base, 0.7), 0.06 + 0.30 * gChrome + 0.35 * rim);
            col = mix(col, gold * (0.35 + light), cut.x * 0.4 * gCarve);
            float thread = smoothstep(0.95, 0.6, trap.y);
            col = mix(col, dye[2] * 1.3, thread);
            col += dye[2] * exp(-trap.x * 24.0) * (0.55 + 0.6 * hat + 0.8 * gSquash) * gTerraEmit;
            col += mix(dye[0], gold, 0.4) * smoothstep(1.2, 2.0, trap.y) * (0.45 + 0.5 * mid) * (0.5 + 0.5 * bands);
        } else if (what < 3.5) {
            col = nested * (light * 0.8 + 0.1) * ao;
            // A fire in the middle, seen through its rooms.
            float deep = 1.0 - smoothstep(0.2, 0.85, length(own) / 7.5);
            col += mix(gold, dye[2], 0.3) * deep * (0.5 + 0.9 * mid);
            col = mix(col, sky, 0.22);
        } else if (what < 4.5) {
            col = dye[0] * (0.8 + 0.5 * dif) + 0.35 * rim;
        } else {
            float bark = 0.5 + 0.5 * sin(16.0 * trap.z + 9.0 * cut.y);
            col = nested * light * ao * (0.6 + 0.4 * bark) + dye[2] * (cut.x * 0.6 + exp(-trap.x * 14.0)) * (0.2 + 0.5 * mid);
        }
        if (what < 2.5) col += vec3(1.0, 0.86, 0.72) * spec * 0.55;
        if (what < 2.5 || what > 3.5) col = mix(sky, col, exp(-max(hitT - 7.0, 0.0) * 0.022 / gTerraReach));
    }

    // The tree's light in the air, and sparks thrown up by the landing.
    col += dye[3] * min(glow * 1.6, 1.0) * (0.55 + 0.5 * drop + 0.3 * hat) * gTerraEmit;

    // Life: spirit lights, each a bead in a turning ring, coming up round the jewel.
    if (uLife > 0.0) {
        for (int b = 0; b < 3; b++) {
            if (!growBorn(b)) continue;
            vec4 how = uBirths[2 * b + 1];
            float size = clamp(growBirthScale(uBirths[2 * b], how), 0.0, 1.5) * uLife;
            vec3 c = gGem + vec3(0.0, 1.0, 0.0) + look * (uBirths[2 * b].xyz * 1.3) - ro;
            float along = dot(c, rd);
            if (along < 0.5 || along > at) continue;
            float away = length(c - rd * along) / max(0.55 * size, 0.02);
            col += dye[3] * (exp(-away * away * 14.0) * 1.2 + 0.5 * exp(-pow((away - 0.75) * 9.0, 2.0)) + 0.25 * exp(-away * away * 1.5));
        }
    }

    col *= 0.86 + 0.18 * swell;
    col *= 0.80 + 0.20 * (1.0 - smoothstep(0.5, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
