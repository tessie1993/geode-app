#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp int;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_camera
//#include lib_palette
//#include lib_scene_grade
//#include lib_neon

// Truchet Tri: a city of one single tile, whose pattern never repeats, rolled up round us like the inside of a ball.
//
// Fractal family: the hat, the aperiodic monotile (Smith, Myers, Kaplan and Goodman-Strauss, 2023), and its substitution:
// eight hats gather into a cluster, seven clusters into a cluster of the same outline 2.618 times larger, and so on for ever.
//
// The hat is one of a whole family. Its fourteen sides have two lengths, a and b, and the plane is tiled the same way whatever
// those are, so sliding the one against the other carries the entire city from chevron through hat and turtle to comet
// and nothing ever tears. Every tile is a tower. How tall it is, is written by the clusters: the one turned-over hat at the
// heart of eight stands up, the heart of every seven clusters stands up with all its towers, and the heart of seven of those: hills on hills.
// Each tower wears a cap, and a cap can come loose and float. The way light bends here shows the far city overhead.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       lifts the caps off the lonely turned-over hats, light pours out of the gap
//   kick       a ring runs out through the city and every tower it meets jumps
//   snare      squares the tiles: the family slides a step and swings back
//   mids       slide the family on
//   notes      a hat lies in one of twelve ways; each way is one note and lights with it
//   hats       glint along the edges
//   pitch      the height of the light
//   build      with every bar the next larger clusters rise: towers, hills, mountains
//   drop       the towers let go of their caps and sink: islands afloat, the ball closes, we fly in between
//   section    another key of colour, another heading
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Jump         how far bass and kick lift towers and caps
//   TEXTURE  Inlay        plain caps .. contour lines .. the whole city again, tiny, on every cap
//   FLOW     Flight       high and slow over it .. low and leaning
//   TONE     Colours      turns the hues
//   BUILD    Tile shape   chevron .. hat .. turtle .. comet
//   SPACE    Roll         a wide open plain .. a tight ball
//
// Morph raises the hills, Warp and Turbulence set the city swaying, Fractal draws the inlay finer, Spawn loosens more caps,
// Front layer lifts what is near, Back layer what is far, Detail how many towers a ray may pass.
//
// Written from the mathematics of the paper; the numbers below were worked out for this shader, no code was taken.

#define TI_TAU 6.2831853
#define TI_PASS 44

vec3 gDye[7];      // the round of colours, as its first three waves
vec2 gHat[14];
vec4 gKid[37];     // where each child stands in its cluster and, zw, how it lies: 0 eight clusters, 7 eight hats, 14 the hats, 22 the greatest
vec2 gKidMid[37];
vec2 gMid0;
vec2 gSide;       // a and b
float gRing;
float gRingK;
float gLive;
// The cluster met last, and those it lies in: 1 eight hats, 2 eight clusters, 3 a great one; and where and how each lies.
ivec4 gWas = ivec4(0, 0, 0, 3);
vec4 gFrom1, gFrom2, gFrom3;

vec3 ink(float t) {
    float a = TI_TAU * t, c = cos(a), s = sin(a), c2 = c * c - s * s, s2 = 2.0 * s * c;
    return max(gDye[0] + gDye[1] * c + gDye[2] * s + gDye[3] * c2 + gDye[4] * s2 + gDye[5] * (c2 * c - s2 * s) + gDye[6] * (s2 * c + c2 * s), 0.0);
}

/** p turned as the direction w is, and back. */
vec2 turn(vec2 p, vec2 w) { return vec2(p.x * w.x - p.y * w.y, p.x * w.y + p.y * w.x); }
vec2 back(vec2 p, vec2 w) { return vec2(p.x * w.x + p.y * w.y, p.y * w.x - p.x * w.y); }

/** Child k of a cluster that stands and lies as f. */
vec4 child(vec4 k, vec4 f) { return vec4(f.xy + turn(k.xy, f.zw), turn(k.zw, f.zw)); }

struct Tile {
    bool there;
    vec2 at;      // the point, in the tile's own frame
    vec2 way;     // how it lies
    float turned; // which of the six ways that is
    float over;   // 1: the turned-over hat
    ivec3 kin;    // which child it is of its cluster, that of the next, that of the next
    float leave;  // how far the ray runs in it
    vec2 wall;    // the side it leaves by, seen from inside
    float edge;   // how near the nearest side is, and
    vec2 lean;    // which way that lies (both from sides())
    vec2 mid;     // from here to its middle
};

float gLeave;     // how far the ray runs in the hat last asked
int gWall;        // and the side it leaves by

/** Is p inside the hat, and where does the ray along d leave it. */
bool inHat(vec2 p, vec2 d) {
    float best = 1e3, cuts = 0.0;
    int wall = 0;
    float ax = gHat[13].x - p.x, ay = gHat[13].y - p.y, sa = d.x * ay - d.y * ax, bx, by, sb, q;
    // One side after the other: whether the ray's line crosses it, whether ahead of us, and where.
#define TI_SIDE(i) bx = gHat[i].x - p.x; by = gHat[i].y - p.y; sb = d.x * by - d.y * bx; q = (ax * by - ay * bx) / (sb - sa); q = sa * sb <= 0.0 && q > 0.0 ? q : 1e3; cuts += q < 1e3 ? 1.0 : 0.0; wall = q < best ? i : wall; best = min(best, q); sa = sb; ax = bx; ay = by;
    TI_SIDE(0) TI_SIDE(1) TI_SIDE(2) TI_SIDE(3) TI_SIDE(4) TI_SIDE(5) TI_SIDE(6)
    TI_SIDE(7) TI_SIDE(8) TI_SIDE(9) TI_SIDE(10) TI_SIDE(11) TI_SIDE(12) TI_SIDE(13)
    gLeave = best;
    gWall = wall;
    return fract(0.5 * cuts) > 0.25;
}

/** From p in the hat to the nearest of its sides. */
vec2 sides(vec2 p) {
    float near_ = 1e3, l;
    vec2 lean = vec2(0.0), a = gHat[13] - p, b, e, c;
#define TI_NEAR(i) b = gHat[i] - p; e = b - a; c = a - e * clamp(dot(a, e) / max(dot(e, e), 1e-9), -1.0, 0.0); l = dot(c, c); if (l < near_) { near_ = l; lean = c; } a = b;
    TI_NEAR(0) TI_NEAR(1) TI_NEAR(2) TI_NEAR(3) TI_NEAR(4) TI_NEAR(5) TI_NEAR(6)
    TI_NEAR(7) TI_NEAR(8) TI_NEAR(9) TI_NEAR(10) TI_NEAR(11) TI_NEAR(12) TI_NEAR(13)
    return lean;
}

/** Begin the search with the cluster under the hill. */
void backHome() {
    gWas = ivec4(0, 0, 0, 3);
    gFrom3 = gKid[25];
    gFrom2 = child(gKid[0], gFrom3);
    gFrom1 = child(gKid[7], gFrom2);
}

// How far each of a cluster's children lies from p, squared: those of eight hats, and the seven of a greater one from i on.
#define TI_OFF(i) dot(p - gKidMid[i], p - gKidMid[i])
#define TI_SEVEN(i, l0, l1) l0 = vec4(TI_OFF(i), TI_OFF(i + 1), TI_OFF(i + 2), TI_OFF(i + 3)); l1 = vec4(TI_OFF(i + 4), TI_OFF(i + 5), TI_OFF(i + 6), 1e4)

/** The nearest of eight, taken off the list; its number comes back, and in `off` how far it is. */
int nearest(inout vec4 l0, inout vec4 l1, out float off) {
    vec4 l = min(l0, l1);
    off = min(min(l.x, l.y), min(l.z, l.w));
    int m = l.x == off ? 0 : (l.y == off ? 1 : (l.z == off ? 2 : 3));
    bvec4 is0 = equal(l0, vec4(off));
    if (any(is0)) l0 = mix(l0, vec4(1e4), is0);
    else { l1 = mix(l1, vec4(1e4), equal(l1, vec4(off))); m += 4; }
    return m;
}

/** The one tile that holds x: first among the eight hats where the last one was, then in the clusters round it, and so on up the tree. */
Tile find(vec2 x, vec2 d) {
    Tile t;
    t.there = false;
    t.leave = 0.05;
    t.wall = vec2(1.0, 0.0);
    t.turned = 0.0; t.way = vec2(1.0, 0.0); t.over = 0.0; t.kin = ivec3(1); t.at = x; t.edge = 1.0; t.lean = vec2(0.0); t.mid = vec2(0.0);
    ivec4 id = gWas;
    int up = 0;                              // how far up we have had to go
    int great = 0;                           // the next of the greatest to ask
    vec4 a0, a1, b0 = vec4(1e4), b1 = b0;    // the clusters not yet asked, in the one round us and in the next
    float off, s = 1.0;
    int m = 0;
    vec2 q = x, sum = vec2(1.0, 0.0);
    bool got = false;
    for (int tries = 0; tries < 12; tries++) {
        vec4 f = gFrom1;
        vec2 p = back(x - f.xy, f.zw);
        vec4 l0 = vec4(TI_OFF(14), TI_OFF(15), TI_OFF(16), TI_OFF(17)), l1 = vec4(TI_OFF(18), TI_OFF(19), TI_OFF(20), id.y == 0 ? 1e4 : TI_OFF(21));
        // The nearest of them first: mostly it is the one.
        for (int k = 0; k < 8; k++) {
            m = nearest(l0, l1, off);
            if (off > 0.70) break;
            vec4 kid = gKid[14 + m];
            sum = turn(kid.zw, f.zw);
            q = back(p - kid.xy, kid.zw);
            vec2 d0 = back(d, sum);
            s = m == 0 ? 1.0 : -1.0;
            q.y *= s;
            d0.y *= s;
            got = inHat(q, d0);
            if (got) break;
        }
        if (got) break;
        // On to the next cluster that may hold it: the nearest one left in this round, or up a level and down again.
        bool found = false, list = tries == 0, first = list;
        for (int step_ = 0; step_ < 24; step_++) {
            if (list) {
                p = back(x - gFrom2.xy, gFrom2.zw);
                TI_SEVEN(7, a0, a1);
                if (id.z == 0) a1.z = 1e4;
                // The one we came from has been asked.
                if (first) { bvec4 was = equal(ivec4(0, 1, 2, 3), ivec4(id.y)); a0 = mix(a0, vec4(1e4), was); was = equal(ivec4(4, 5, 6, 7), ivec4(id.y)); a1 = mix(a1, vec4(1e4), was); }
                list = first = false;
            }
            m = nearest(a0, a1, off);
            if (off <= 4.84) { id.y = m; gFrom1 = child(gKid[7 + m], gFrom2); found = true; break; }
            a0 = a1 = vec4(1e4);
            bool fresh = up == 0;
            if (up > 0) {
                m = nearest(b0, b1, off);
                if (off <= 41.2) { id.z = m; gFrom2 = child(gKid[m], gFrom3); list = true; continue; }
                // None left here either: the next of the greatest.
                for (; great < 15; great++) {
                    vec2 o = x - gKidMid[22 + great];
                    if (great != gWas.w && dot(o, o) <= 306.0) break;
                }
                if (great >= 15) break;
                id.w = great;
                gFrom3 = gKid[22 + great];
                great++;
            }
            p = back(x - gFrom3.xy, gFrom3.zw);
            TI_SEVEN(0, b0, b1);
            if (((0x211 >> id.w) & 1) == 1) b1.z = 1e4;
            if (fresh) { bvec4 was = equal(ivec4(0, 1, 2, 3), ivec4(id.z)); b0 = mix(b0, vec4(1e4), was); was = equal(ivec4(4, 5, 6, 7), ivec4(id.z)); b1 = mix(b1, vec4(1e4), was); }
            up = 1;
        }
        if (!found) break;
    }
    if (!got) { backHome(); return t; }
    gWas = id;
    vec2 side = gHat[gWall] - gHat[gWall == 0 ? 13 : gWall - 1];
    t.there = true;
    t.leave = gLeave;
    t.wall = turn(vec2(side.y, -side.x * s), sum);
    t.at = q;
    t.over = m == 0 ? 1.0 : 0.0;
    t.kin = ivec3(m, id.yz);
    t.way = sum;
    t.turned = abs(sum.y) < 0.1 ? (sum.x > 0.0 ? 0.0 : 3.0) : (sum.y > 0.0 ? 1.5 - sum.x : 4.5 + sum.x);
    t.mid = turn((gMid0 - q) * vec2(1.0, s), sum);
    return t;
}

#define TI_AT(v) ((v).xy * a + (v).zw * b)
/** The tables: the hat's corners, and where the children of every cluster stand and how they lie.
    Every place is a pair: what a side of length a gives to it, and what one of length b does. */
void tables(float a, float b) {
    gHat[0] = TI_AT(vec4(0.0, 0.0, 0.0, 0.0));
    gHat[1] = TI_AT(vec4(0.0, 0.0, -0.866, -0.5));
    gHat[2] = TI_AT(vec4(0.5, -0.866, -0.866, -0.5));
    gHat[3] = TI_AT(vec4(1.5, -0.866, -0.866, -0.5));
    gHat[4] = TI_AT(vec4(2.5, -0.866, -0.866, -0.5));
    gHat[5] = TI_AT(vec4(3.0, 0.0, -0.866, -0.5));
    gHat[6] = TI_AT(vec4(3.0, 0.0, 0.0, -1.0));
    gHat[7] = TI_AT(vec4(3.0, 0.0, 0.866, -0.5));
    gHat[8] = TI_AT(vec4(2.5, 0.866, 0.866, -0.5));
    gHat[9] = TI_AT(vec4(1.5, 0.866, 0.866, -0.5));
    gHat[10] = TI_AT(vec4(1.5, 0.866, 0.866, 0.5));
    gHat[11] = TI_AT(vec4(1.5, 0.866, 0.0, 1.0));
    gHat[12] = TI_AT(vec4(1.0, 0.0, 0.0, 1.0));
    gHat[13] = TI_AT(vec4(0.0, 0.0, 0.0, 1.0));
    gKid[0] = vec4(TI_AT(vec4(0.0, 0.0, 0.0, 0.0)), 1.0, 0.0); gKidMid[0] = TI_AT(vec4(1.386, -3.568, 1.876, -2.39));
    gKid[1] = vec4(TI_AT(vec4(15.0, -8.6603, 8.6603, 3.0)), -0.5, 0.8660254); gKidMid[1] = TI_AT(vec4(17.397, -5.676, 9.7921, 5.8197));
    gKid[2] = vec4(TI_AT(vec4(-9.0, 5.1962, -6.9282, -6.0)), -0.5, -0.8660254); gKidMid[2] = TI_AT(vec4(-12.783, 5.7799, -9.936, -6.4297));
    gKid[3] = vec4(TI_AT(vec4(3.0, -10.3923, 6.9282, -3.0)), 1.0, 0.0); gKidMid[3] = TI_AT(vec4(4.386, -13.9603, 8.8042, -5.39));
    gKid[4] = vec4(TI_AT(vec4(-7.5, -6.0622, 0.866, -8.5)), 0.5, -0.8660254); gKidMid[4] = TI_AT(vec4(-9.897, -9.0465, -0.2658, -11.3197));
    gKid[5] = vec4(TI_AT(vec4(16.5, -19.9186, 16.4545, 0.5)), 0.5, 0.8660254); gKidMid[5] = TI_AT(vec4(20.283, -20.5023, 19.4623, 0.9297));
    gKid[6] = vec4(TI_AT(vec4(7.5, -26.8468, 18.1865, -7.5)), 1.0, 0.0); gKidMid[6] = TI_AT(vec4(8.886, -30.4148, 20.0625, -9.89));
    gKid[7] = vec4(TI_AT(vec4(0.0, 0.0, 0.0, 0.0)), 1.0, 0.0); gKidMid[7] = TI_AT(vec4(1.125, -0.506, 0.092, -0.556));
    gKid[8] = vec4(TI_AT(vec4(7.5, -2.5981, 2.5981, 1.5)), -0.5, 0.8660254); gKidMid[8] = TI_AT(vec4(7.3757, -1.3708, 3.0336, 1.8577));
    gKid[9] = vec4(TI_AT(vec4(-3.0, 3.4641, -3.4641, -3.0)), -0.5, -0.8660254); gKidMid[9] = TI_AT(vec4(-4.0007, 2.7428, -3.9916, -2.8017));
    gKid[10] = vec4(TI_AT(vec4(1.5, -4.3301, 2.5981, -1.5)), 1.0, 0.0); gKidMid[10] = TI_AT(vec4(2.625, -4.8361, 2.6901, -2.056));
    gKid[11] = vec4(TI_AT(vec4(-3.0, -1.7321, 0.0, -4.0)), 0.5, -0.8660254); gKidMid[11] = TI_AT(vec4(-2.8757, -2.9594, -0.4355, -4.3577));
    gKid[12] = vec4(TI_AT(vec4(7.5, -7.7942, 6.0622, 0.5)), 0.5, 0.8660254); gKidMid[12] = TI_AT(vec4(8.5007, -7.0729, 6.5897, 0.3017));
    gKid[13] = vec4(TI_AT(vec4(3.0, -10.3923, 6.9282, -3.0)), 1.0, 0.0); gKidMid[13] = TI_AT(vec4(4.125, -10.8983, 7.0202, -3.556));
    gKid[14] = vec4(TI_AT(vec4(0.0, 0.0, 0.0, 0.0)), 1.0, 0.0); gKidMid[14] = TI_AT(vec4(1.502, -0.132, -0.002, -0.096));
    gKid[15] = vec4(TI_AT(vec4(1.5, 0.866, 0.866, 0.5)), 1.0, 0.0); gKidMid[15] = TI_AT(vec4(3.002, 0.998, 0.864, 0.596));
    gKid[16] = vec4(TI_AT(vec4(0.0, 0.0, -1.7321, -1.0)), -0.5, 0.8660254); gKidMid[16] = TI_AT(vec4(-0.8653, 1.2348, -1.8142, -1.0497));
    gKid[17] = vec4(TI_AT(vec4(3.0, 0.0, 0.0, -1.0)), -0.5, -0.8660254); gKidMid[17] = TI_AT(vec4(2.3633, -1.3668, 0.0841, -1.0463));
    gKid[18] = vec4(TI_AT(vec4(1.5, 2.5981, -0.866, 0.5)), -0.5, -0.8660254); gKidMid[18] = TI_AT(vec4(0.8633, 1.2313, -0.7819, 0.4537));
    gKid[19] = vec4(TI_AT(vec4(1.5, -0.866, -0.866, -1.5)), -1.0, 0.0); gKidMid[19] = TI_AT(vec4(-0.002, -0.998, -0.864, -1.596));
    gKid[20] = vec4(TI_AT(vec4(3.0, 0.0, 1.7321, 0.0)), 0.5, -0.8660254); gKidMid[20] = TI_AT(vec4(3.8653, -1.2348, 1.8142, 0.0497));
    gKid[21] = vec4(TI_AT(vec4(3.0, -1.7321, 1.7321, -1.0)), -0.5, -0.8660254); gKidMid[21] = TI_AT(vec4(2.3633, -3.0989, 1.8162, -1.0463));
    gKid[22] = vec4(TI_AT(vec4(-51.0463, 55.3808, -52.6705, -2.736)), 1.0, 0.0); gKidMid[22] = TI_AT(vec4(-49.4843, 44.1048, -46.4825, -8.982));
    gKid[23] = vec4(TI_AT(vec4(-16.5463, 31.9981, -27.5558, 4.764)), -0.5, 0.8660254); gKidMid[23] = TI_AT(vec4(-7.562, 38.9888, -25.2406, 13.246));
    gKid[24] = vec4(TI_AT(vec4(-43.5463, 28.534, -34.484, -10.236)), 1.0, 0.0); gKidMid[24] = TI_AT(vec4(-41.9843, 17.258, -28.296, -16.482));
    gKid[25] = vec4(TI_AT(vec4(-10.5463, 4.2853, -8.5032, -2.236)), 0.5, 0.8660254); gKidMid[25] = TI_AT(vec4(0.0, 0.0, 0.0, 0.0));
    gKid[26] = vec4(TI_AT(vec4(34.4537, -6.107, 15.7455, 16.764)), -0.5, 0.8660254); gKidMid[26] = TI_AT(vec4(43.438, 0.8837, 18.0607, 25.246));
    gKid[27] = vec4(TI_AT(vec4(37.4537, 35.4622, -3.307, 34.764)), -0.5, -0.8660254); gKidMid[27] = TI_AT(vec4(26.9074, 39.7475, -11.8102, 32.528));
    gKid[28] = vec4(TI_AT(vec4(38.9537, -32.9538, 35.6641, 9.264)), 1.0, 0.0); gKidMid[28] = TI_AT(vec4(40.5157, -44.2298, 41.8521, 3.018));
    gKid[29] = vec4(TI_AT(vec4(53.9537, 13.8115, 13.1474, 36.264)), -0.5, 0.8660254); gKidMid[29] = TI_AT(vec4(62.938, 20.8022, 15.4626, 44.746));
    gKid[30] = vec4(TI_AT(vec4(59.9537, -13.9013, 32.2, 29.264)), 0.5, 0.8660254); gKidMid[30] = TI_AT(vec4(70.5, -18.1866, 40.7032, 31.5));
    gKid[31] = vec4(TI_AT(vec4(-31.5463, -14.7673, -5.0391, -22.236)), 1.0, 0.0); gKidMid[31] = TI_AT(vec4(-29.9843, -26.0433, 1.1489, -28.482));
    gKid[32] = vec4(TI_AT(vec4(2.9537, -38.15, 20.0756, -14.736)), -0.5, 0.8660254); gKidMid[32] = TI_AT(vec4(11.938, -31.1593, 22.3908, -6.254));
    gKid[33] = vec4(TI_AT(vec4(-57.0463, -5.241, -21.4936, -35.736)), -0.5, -0.8660254); gKidMid[33] = TI_AT(vec4(-67.5926, -0.9557, -29.9968, -37.972));
    gKid[34] = vec4(TI_AT(vec4(-24.0463, -41.6141, 13.1474, -29.736)), 1.0, 0.0); gKidMid[34] = TI_AT(vec4(-22.4843, -52.8901, 19.3354, -35.982));
    gKid[35] = vec4(TI_AT(vec4(-51.0463, -32.9538, -2.441, -42.736)), 0.5, -0.8660254); gKidMid[35] = TI_AT(vec4(-60.0306, -39.9445, -4.7562, -51.218));
    gKid[36] = vec4(TI_AT(vec4(8.9537, -65.8628, 39.1282, -21.736)), 0.5, 0.8660254); gKidMid[36] = TI_AT(vec4(19.5, -70.1481, 47.6314, -19.5));
}

/** What stands in the sky and in every reflection: a wave drawn through itself. */
float sky(vec3 d, float t) {
    vec3 w = d * 2.1;
    for (int i = 0; i < 3; i++) w += 0.55 * sin(w.yzx * (1.4 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + (i == 1 ? -0.13 : 0.17) * t);
    return w.x + 0.8 * w.y - 0.5 * w.z;
}


void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gLive = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * gLive;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * gLive;
    float hat = min(neonSparkle(), 1.0) * gLive;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * gLive;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * gLive;
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    float jump = 2.0 * k0;

    float tone = 0.04 + 0.8 * (k3 - 0.5) + 0.15 * sect + 0.05 * climb + 0.006 * clock.y + 0.10 * SND_CHORD_HUE - 0.30 * drop;
    for (int i = 0; i < 7; i++) gDye[i] = vec3(0.0);
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.15 * sin(TI_TAU * x) + 0.42 * smoothstep(0.32, 0.46, x) * smoothstep(0.84, 0.68, x);
        vec3 c = 0.5 + 0.5 * cos(TI_TAU * (vec3(0.0, 0.33, 0.67) + t));
        c = neonPal(mix(c, c * c * 1.35, 0.65), t) / 12.0;
        x *= TI_TAU;
        gDye[0] += c;
        gDye[1] += 2.0 * cos(x) * c; gDye[2] += 2.0 * sin(x) * c;
        gDye[3] += 2.0 * cos(2.0 * x) * c; gDye[4] += 2.0 * sin(2.0 * x) * c;
        gDye[5] += 2.0 * cos(3.0 * x) * c; gDye[6] += 2.0 * sin(3.0 * x) * c;
    }

    // Where in the family we are: 0 chevron, 60 degrees the hat, 90 the comet.
    float fam = 0.86 + 0.42 * sin(0.21 * clock.y + 0.4)  + 0.10 * (mids - 0.5) + 0.12 * snare;
    fam = mix(fam, 0.42 + 0.40 * sin(0.45 * clock.y) , drop);
    fam = mix(fam, k4 < 0.5 ? 0.05 + 0.25 * snare : 1.52 - 0.25 * snare, smoothstep(0.0, 0.5, abs(k4 - 0.5)));
    fam = clamp(fam, 0.03, 1.54);
    float a = cos(fam), b = sin(fam);
    float size = inversesqrt(1.7320508 * (2.0 * a * a + 1.7320508 * a * b + b * b));
    a *= size; b *= size;
    // Sliding along the family turns the whole plane; turn it back.
    vec2 swing = normalize(vec2(a + 0.4330127 * b, 0.5590170 * b));

    tables(a, b);
    gMid0 = TI_AT(vec4(1.502, -0.132, -0.002, -0.096));

    float rise1 = 0.55 + 0.5 * smoothstep(0.0, 1.0, climb);
    float rise2 = 0.8 + 1.0 * smoothstep(0.8, 2.0, climb) + 0.5 * neonForm();
    float rise3 = 1.3 + 1.7 * smoothstep(1.8, 3.2, climb) + 0.8 * neonForm();
    gRing = 15.0 * (1.0 - kick);
    gRingK = 0.9 * jump * smoothstep(0.02, 0.3, kick);
    float roll = mix(0.085, 0.120, drop) + 0.012 * bass;
    roll *= exp(1.6 * (k5 - 0.5));

    // The flight: round the highest hill, near and far, never quite looking at it.
    vec2 hill = gKidMid[7];
    hill = gKid[25].xy + turn(hill, gKid[25].zw);
    hill = vec2(hill.x * swing.x + hill.y * swing.y, hill.y * swing.x - hill.x * swing.y);
    float gone = 0.16 * clock.x + 0.07 * clock.y + 0.8 * sect + 0.25 * uCamPos.x + 0.6;
    float low = clamp(1.7 * (k2 - 0.5) + 0.55 * drop, -0.7, 1.2);
    float off = 7.2 + 1.6 * sin(0.37 * clock.y) - 0.5 * climb * held;
    off = mix(off, 5.0 + 0.9 * sin(0.5 * clock.x), drop) * (1.0 - 0.6 * (k2 - 0.5));
    vec2 way = hill + off * vec2(cos(gone), sin(gone));
    vec2 to = normalize(hill - way);
    float yaw = 0.24 * sin(0.33 * clock.y) + 0.12;
    to = vec2(to.x * cos(yaw) - to.y * sin(yaw), to.x * sin(yaw) + to.y * cos(yaw));
    float high = mix(5.4 + 0.8 * sin(0.4 * clock.x) + 0.25 * climb, 3.6 + 0.6 * sin(0.7 * clock.x), low);
    float tilt = mix(-0.40 - 0.10 * sin(0.31 * clock.x), -0.02 + 0.14 * sin(0.6 * clock.x), drop) - 0.03 * climb * held;
    float bank = (0.10 + 0.35 * k2) * sin(0.37 * clock.y + 1.0);
    vec3 fw = vec3(to.x * cos(tilt), sin(tilt), to.y * cos(tilt));
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    rt = rt * cos(bank) + up * sin(bank);
    up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float focal = uCamFocal * mix(0.72, 0.52, drop) * mix(0.8, 1.0, narrow) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.4 / (uResolution.y * max(focal, 0.2));
    float pitch = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.8 * rt + (0.5 + 0.8 * pitch) * vec3(0.0, 1.0, 0.0) - 0.15 * fw);

    // Run from tile to tile. Seen from the flat city, light falls in a curve, so the city curves up round us.
    vec2 flat_ = rd.xz;
    float fast = max(length(flat_), 0.02);
    vec2 dir = flat_ / fast;
    vec2 home = vec2(swing.x, swing.y);
    vec2 x = vec2(way.x * home.x - way.y * home.y, way.x * home.y + way.y * home.x);
    vec2 d2 = vec2(dir.x * home.x - dir.y * home.y, dir.x * home.y + dir.y * home.x);
    vec2 origin = x;
    float y = high, vy = rd.y / fast, g = roll / fast;
    float s = 0.0;
    vec2 wall = -d2;
    int most = int(clamp(uSteps * 0.30, 20.0, float(TI_PASS)));
    // Over the highest roof there is nothing to meet: begin where the ray comes down to it.
    float low_ = 0.85 + jump * (0.25 + 0.4 * k0) + 0.75 * gRingK + rise1 + rise2 + 0.4 * (0.16 + 0.5 * jump * bass)
        + 0.5 * abs(uFrontLayer) + 0.8 * abs(uBackLayer) + 0.35 * (neonFlow() + neonChaos());
    float roof = low_ + max(1.4 * rise3, 0.5 - rise1 + rise3);
    if (drop < 0.01) {
        float q = y > roof ? (vy + sqrt(vy * vy + 2.0 * g * (y - roof))) / g : 0.0;
        s = q; x += d2 * q; y += vy * q - 0.5 * g * q * q; vy -= g * q;
    }
    backHome();
    int mode = 0;               // 0 running, 2 looking up the inlay, 3 found
    float part = 0.0;           // 1 cap's top, 2 cap's under side, 3 cap's side, 4 stump's top, 5 stump's side
    Tile hitTile;
    Tile inlay;
    float hitY = 0.0, hitTop = 0.0, hitGap = 0.0, hitNote = 0.0, hitRing = 0.0, along = 0.0;
    vec3 n = vec3(0.0, 1.0, 0.0);
    vec3 glow = vec3(0.0);
    float fine = 0.0;
    vec2 ask, askD = d2;
    float small = mix(3.6, 11.0, smoothstep(0.35, 1.0, k1)) * (1.0 + 0.8 * uFractal);
    ask = x;
    float sway = 0.35 * (neonFlow() + neonChaos()), bob = 0.30 * jump * k0 * (0.3 + bass);
    // What a note, a ring and the swell can add to a tower at most.
    float over = 0.25 * jump + 0.8 * gRingK + abs(bob) + 0.5 * max(uFrontLayer, 0.0) + 0.8 * max(uBackLayer, 0.0) + abs(sway) + 0.02;
    bool plain = drop < 0.01 && uSpawn <= 0.0;
    for (int i = min(int(uLife), 0); i < TI_PASS; i++) {
        Tile t = find(ask, askD);
        if (mode == 2) { inlay = t; mode = 3; break; }
        if (!t.there) {
            if (i >= most) break;
            s += 0.03; x += d2 * 0.03; y += vy * 0.03; vy -= g * 0.03; ask = x;
            continue;
        }
        // How tall it is: its rank among its kin.
        float far_ = s;
        float first = t.kin.x == 0 ? 1.0 : 0.0, second = t.kin.y == 0 ? 1.0 : 0.0, third = t.kin.z == 0 ? 1.0 : 0.0;
        float leave = max(t.leave, 0.0);
        float h = 0.25 + rise1 * first + rise2 * second + rise3 * third * (0.5 + 0.5 * second + 0.4 * first)
            + 0.22 * float(t.kin.x % 3) + 0.30 * float((t.kin.y * 2) % 5) * 0.5;
        // High over a tower whose cap sits tight: on to the next.
        if (plain && first < 0.5 && i < most && min(y, y + vy * leave - 0.5 * g * leave * leave) > h + over) {
            wall = -t.wall;
            s += leave + 2e-4;
            x += d2 * (leave + 2e-4);
            y += vy * leave - 0.5 * g * leave * leave;
            vy -= g * leave;
            ask = x;
            continue;
        }
        float note = sndChroma(2.0 * t.turned + first);
        note = note * note * gLive;
        vec2 mid = x + t.mid - origin;
        float away = length(mid);
        float ring = 0.0;
        if (gRingK > 0.0) {
            ring = 1.0 + 0.3 * (away - gRing) * (away - gRing);
            ring = gRingK / (ring * ring) * clamp(0.5 * away - 0.25, 0.0, 1.0);
        }
        h += 0.25 * jump * note + 0.8 * ring;
        h += bob * sin(0.9 * away - 1.6 * clock.x);
        h *= mix(1.0, 0.75, drop);
        h += 0.5 * uFrontLayer / (1.0 + 0.12 * far_) + 0.8 * uBackLayer * clamp(0.1 * far_ - 0.4, 0.0, 1.0);
        if (sway != 0.0) h += sway * sin(0.6 * mid.x + 0.8 * clock.y + 0.5 * mid.y);
        // The cap: thick, and how far it has come loose.
        float loose = max(first, clamp(8.0 * uSpawn - float(t.kin.x), 0.0, 1.0));
        float gap = loose * (0.16 + 0.5 * jump * bass) + drop * (1.0 + 1.15 * float((3 * t.kin.y + 2 * t.kin.z) % 5) + 0.16 * float((3 * t.kin.x) % 8) + 0.35 * sin(0.9 * clock.x + 1.7 * float(t.kin.y))) + 0.5 * ring * drop;
        // Nothing hangs in the eye's way.
        float open_ = smoothstep(5.0, 2.2, away) * drop;
        gap *= 1.0 - open_;
        h = mix(h, min(h, 0.6 * high - 0.6), open_);
        float thick = mix(0.16, 0.24, first);
        float lift = h + gap * (0.4 + 0.6 * drop);
        float f1 = lift, f0 = lift - thick;
        float top = f0 - gap;
        // Which face of it the ray meets first.
        float p0 = 0.0, best = leave;
        if (y < f1 && y > f0 && s > 0.0) { p0 = 3.0; best = 0.0; }
        else if (y <= top && s > 0.0) { p0 = 5.0; best = 0.0; }
        else {
            float q;
            if (y >= f1) { q = (vy + sqrt(vy * vy + 2.0 * g * (y - f1))) / g; if (q < best) { best = q; p0 = 1.0; } }
            else {
                q = vy * vy - 2.0 * g * (f0 - y);
                if (vy > 0.0 && q > 0.0) { q = (vy - sqrt(q)) / g; if (q < best) { best = q; p0 = 2.0; } }
                q = (vy + sqrt(max(vy * vy + 2.0 * g * (y - top), 0.0))) / g;
                if (q < best) { best = q; p0 = 4.0; }
            }
        }
        // Light stands in every gap.
        if (gap > 0.02 && s < 14.0) {
            float ym = y + vy * 0.5 * best - 0.125 * g * best * best;
            float o = (ym - 0.5 * (f0 + top)) / (0.25 + 0.5 * gap);
            glow += ink(0.08 * t.turned + 0.36 * first) * best * (0.25 + 0.5 * first + 1.6 * note) * min(gap * 3.0, 1.0) / ((1.0 + 0.10 * s + 0.004 * s * s) * (1.0 + 2.0 * o * o) * (1.0 + 2.0 * o * o));
        }
        if (p0 > 0.5 || i >= most) {
            s += best;
            x += d2 * best;
            hitY = y + vy * best - 0.5 * g * best * best;
            hitTile = t;
            hitTop = p0 > 3.5 ? top : f1;
            hitGap = gap; hitNote = note; hitRing = ring;
            part = max(p0, 1.0);
            along = vy - g * best;
            fine = px * (s + 0.5);
            if (part > 2.5 && part != 4.0) { n = vec3(normalize(wall), 0.0).xzy; break; }
            n = vec3(0.0, part == 2.0 ? -1.0 : 1.0, 0.0);
            // On a flat face the whole city is laid in once more, small.
            vec2 on = back(d2 * best, t.way);
            hitTile.at += vec2(on.x, on.y * (t.kin.x == 0 ? 1.0 : -1.0));
            if (part == 2.0 || k1 < 0.1 || fine * small > 0.26) break;
            mode = 2;
            backHome();
            ask = (hitTile.at - gMid0) * small;
            continue;
        }
        wall = -t.wall;
        s += leave + 2e-4;
        x += d2 * (leave + 2e-4);
        y += vy * leave - 0.5 * g * leave * leave;
        vy -= g * leave;
        ask = x;
    }
    bool met = part > 0.5;
    if (met) {
        for (int i = 0; i < 2; i++) {
            if (i == 1 && mode != 3) break;
            vec2 c = sides(i == 0 ? hitTile.at : inlay.at);
            if (i == 0) {
                hitTile.edge = length(c);
                hitTile.lean = turn(vec2(c.x, c.y * (hitTile.kin.x == 0 ? 1.0 : -1.0)), hitTile.way);
            } else inlay.edge = length(c);
        }
    }
    vec3 look = rd;
    // The light's path has bent on its way: which way it comes in here.
    vec3 ray = normalize(vec3(dir.x, along, dir.y));
    n.xz = vec2(n.x * home.x + n.z * home.y, n.z * home.x - n.x * home.y);
    float bevel = 0.0;
    if (met && part < 2.5 || part == 4.0) {
        vec2 lean = vec2(hitTile.lean.x * home.x + hitTile.lean.y * home.y, hitTile.lean.y * home.x - hitTile.lean.x * home.y);
        bevel = smoothstep(0.075, 0.0, hitTile.edge);
        n = normalize(n + vec3(lean.x, 0.0, lean.y) / max(hitTile.edge, 1e-4) * bevel * 0.35 * n.y);
    }
    if (met) look = reflect(ray, n);
    // A whole cluster shares its colour; only the turned-over hat keeps its own.
    float hue = met ? 0.070 * float((hitTile.kin.y + 3 * hitTile.kin.z) % 5) + 0.016 * float(hitTile.kin.x) + 0.36 * hitTile.over : 0.0;
    float v = sky(look, clock.x), crest = 0.5 + 0.5 * sin(TI_TAU * v);
    // Every colour that is wanted, dipped at once.
    float want[10];
    vec3 dye[10];
    want[0] = hue; want[1] = hue + 0.10; want[2] = hue + 0.30; want[3] = hue + 0.36; want[4] = hue + 0.45; want[5] = hue + 0.55;
    want[6] = mode == 3 ? hue + 0.10 + 0.05 * inlay.turned + 0.36 * inlay.over : 0.0;
    want[7] = 0.52 + 0.06 * v; want[8] = 0.1 + 0.04 * v; want[9] = 0.55 + 0.02 * s;
    for (int i = 0; i < 10; i++) dye[i] = ink(want[i]);
    vec3 env = dye[7] * (0.06 + 0.5 * crest * crest * crest) + dye[8] * 0.5 * pow(crest, 14.0);
    vec3 col = env;
    if (met) {
        float lit = max(dot(n, key), 0.0);
        float ndv = clamp(-dot(n, ray), 0.0, 1.0);
        float fr = 0.06 + 0.8 * pow(1.0 - ndv, 4.0);
        vec3 own = dye[0];
        vec3 c;
        float line = smoothstep(0.022 + 1.2 * fine, 0.006, hitTile.edge);
        if (part < 1.5 || part == 4.0) {
            // Contours of the tile, running inward.
            float e = hitTile.edge * mix(4.0, 18.0, k1) - 0.35 * clock.z;
            float w = fine * mix(4.0, 18.0, k1);
            float rings = smoothstep(0.32 + w, 0.32 - w, abs(fract(e) - 0.5));
            rings = mix(rings, 0.5, smoothstep(0.25, 0.7, w));
            c = own * (0.03 + 0.30 * lit) * (0.25 + 0.75 * rings) * (1.0 + 1.3 * hitTile.over);
            if (mode == 3 && inlay.there) {
                float f = fine * small;
                float seen = smoothstep(0.26, 0.10, f) * smoothstep(0.1, 0.35, k1);
                float net = smoothstep(0.05 + 1.3 * f, 0.02, inlay.edge);
                float n2 = sndChroma(2.0 * inlay.turned + inlay.over);
                vec3 in_ = dye[6];
                vec3 lay = own * (0.04 + 0.30 * lit) * (0.5 + 0.12 * float(inlay.kin.x)) + in_ * (0.35 + 0.8 * n2 * n2 * gLive) * inlay.over;
                lay = mix(lay, dye[1] * (0.35 + 0.45 * lit + 0.4 * hat), net * 0.8);
                float inner = smoothstep(0.07, 0.10, hitTile.edge) * (part < 1.5 ? 1.0 : 0.6);
                c = mix(c, lay, seen * inner * 0.85);
            }
            c += dye[2] * line * (0.85 + 1.1 * hat + 1.2 * hitRing) * (part < 1.5 ? 1.0 : 0.5);
            c += own * hitNote * 0.8;
            c = mix(c, c * 0.45 + dye[5] * (0.05 + 0.10 * lit), part == 4.0 ? 0.8 : 0.0);
            if (part == 4.0) c = c * 0.5 + dye[3] * min(hitGap, 0.5) * (0.25 + hitTile.over + hitNote) * smoothstep(0.0, 0.2, hitTile.edge);
        } else if (part == 2.0) {
            float e = abs(fract(hitTile.edge * 9.0 - 0.5 * clock.x) - 0.5) * 2.0;
            c = mix(dye[3], dye[4], e) * (0.12 + 0.7 * e * e) * (0.6 + 0.8 * hitNote) + dye[2] * line * 0.8;
        } else {
            // A tower's side: storeys, each lit from the gap below the cap downward.
            float down = hitTop - hitY;
            vec2 tang = vec2(-wall.y, wall.x) / max(length(wall), 1e-5);
            float u = dot(x, tang);
            float st = down * 7.0 + 0.45 * sin(u * 9.0 + 2.0 * float(hitTile.kin.x)) + 0.25 * sin(u * 23.0 - 4.0 * down) - 0.2 * clock.x, w = fine * 9.0;
            float storey = smoothstep(0.30 + w, 0.30 - w, abs(fract(st) - 0.5));
            storey = mix(storey, 0.5, smoothstep(0.25, 0.7, w));
            float col_ = 0.5 + 0.5 * sin(u * 14.0 + 3.0 * down);
            float deep = exp(-0.75 * down);
            c = own * (0.10 + 0.55 * lit) * (0.35 + 0.65 * storey);
            c += dye[4] * storey * col_ * (0.20 + 0.7 * hitNote + 0.8 * hitRing) * deep;
            c += dye[2] * smoothstep(0.03 + 1.2 * fine, 0.008, down) * (0.6 + hat);
            if (part == 3.0) c = own * (0.2 + 0.6 * lit) + dye[2] * smoothstep(0.03 + fine, 0.008, min(down, 0.2)) * 0.6;
            c *= mix(1.0, deep, 0.55);
        }
        // The streets lie in the shade, the heights in the light.
        c *= 0.30 + 0.70 * smoothstep(0.3, 2.6 + 0.4 * climb, hitY);
        c += env * fr;
        c += mix(own, vec3(1.0, 0.95, 0.88), 0.6) * pow(max(dot(look, key), 0.0), 40.0) * (0.5 + hat);
        float mist = 1.0 - exp(-0.0020 * s * s * (1.0 - 0.45 * drop));
        col = mix(c, dye[9] * 0.16, clamp(mist, 0.0, 0.85));
    }
    glow *= mix(0.55, 0.12, drop);
    col += glow / (1.0 + 0.6 * max(glow.r, max(glow.g, glow.b)));
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.75 * neonGlow()), 1.0);
}
