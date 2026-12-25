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

// Shard Burst: a crystal that grows by one direction at a time, in a hall that is the same crystal seen from inside, and comes
// apart into the golden blocks it was always made of.
//
// Fractal family: zonohedra. Take a few directions and add up a rod along each: three give a block, a fourth a dodecahedron of
// rhombs, six the thirty rhombs of a triacontahedron. Every such body is an exact heap of smaller blocks, one for each three
// of its directions, and there are many ways to pack the heap: the packing here is always gliding from one into the next. Set
// free, every block takes on all six directions itself and is the whole crystal again; the rhombs are inlaid with rhombs
// inlaid with rhombs. What runs through all of it is the quasicrystal of the same six directions: a wave along each, added up.
//
// Music: each direction is an instrument's. The lows lengthen two of them, the mids two, the highs two, and with a direction
// every edge that runs along it, all round the crystal. The kick drives the blocks apart, the inner ones most, and its ring
// goes on over the walls; the snare cuts the corners of the blocks; the hats light the edges; each note a zone. Every bar of
// the build brings the crystal nearer to its full number; the drop sets the six directions in a wheel and lets the heap go.
//
// Morph leans the directions together, Formula cuts the corners of every block, Warp bends the waves on the walls, Turbulence
// makes the packing restless, Spawn and Fractal inlay deeper, Front layer is the size of the crystal, Back layer the light of
// the hall, Soft shadows the dark in the faces, Escape colour how far the hues of the zones part.
// The knobs: 0 PULSE how hard the music drives it; 1 TEXTURE how far the corners are cut and how finely the rhombs are inlaid; 2 FLOW how fast it turns and
// repacks; 3 TONE the hues, and dark or clear glass; 4 BUILD how many directions it has; 5 SPACE how near we are.
//
// Cost: no march. Every block is met exactly: twenty blocks and twelve small ones, fifteen pairs of planes. Own code.

#define BU_TAU 6.2831853
#define BU_INKS 12
#define BU_PAIRS 15
#define BU_CELLS 32
#define BU_DEEP 4

vec3 gInk[BU_INKS];
vec3 gDir[6];
float gLen[6];
mat3 gDirA, gDirB;       // the same six, three and three
vec3 gN[BU_PAIRS];       // the faces' ways, one for each two directions
vec4 gAt[BU_CELLS];      // where each block stands, and how far it reaches
vec3 gWa[BU_CELLS];      // how long each block is along each direction
vec3 gWb[BU_CELLS];
vec4 gSlab[BU_PAIRS];     // each pair of planes against the ray: how far to its middle, and through half of it
vec3 gSa[BU_PAIRS];       // and how far each direction reaches along it
vec3 gSb[BU_PAIRS];
float gZone[6];
mat2 gTurns[2];
float gTone, gWide, gFine, gTurnIn, gBend, gDark, gClear, gHats, gRing, gKick, gAwake;
vec3 gTime;
float gBars;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile, and to draw.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    // Past the last comes the first again.
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The two directions of face k. */
ivec2 pairOf(int k) {
    int i = k < 5 ? 0 : (k < 9 ? 1 : (k < 12 ? 2 : (k < 14 ? 3 : 4)));
    int j = k < 5 ? k + 1 : (k < 9 ? k - 3 : (k < 12 ? k - 6 : (k < 14 ? k - 8 : 5)));
    return ivec2(i, j);
}

/** Six waves, one along each direction, added up: a pattern with five-fold stars in it that never repeats. */
vec2 quasi(vec3 p) {
    p += gBend * sin(p.yzx * 1.7 + 0.15 * gTime.y);
    vec3 xa = p * gDirA, xb = p * gDirB;
    vec3 wa = gTime.xxy * vec3(0.16, 0.19, 0.22), wb = gTime.yzz * vec3(0.25, 0.28, 0.31);
    float v = dot(cos(5.2 * xa + wa) + cos(5.2 * xb + wb), vec3(1.0));
    float w = dot(cos(8.41 * xa - 0.8 * wa) + cos(8.41 * xb - 0.8 * wb), vec3(1.0));
    return vec2(v, w) / 6.0;
}

/** Rhombs in a rhomb in a rhomb: x how near a line, y which piece, z the depth of the line. */
vec3 inlay(vec2 z) {
    float line = 1.0e3, depth = 0.0, piece = 0.0, size = 1.0;
    for (int i = 0; i < 5; i++) {
        float on = clamp(gFine - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        z = abs(z);
        float m = max(z.x, z.y);
        float d = abs(m - 0.62) * size + 0.05 * (1.0 - on);
        if (d < line) { line = d; depth = float(i); }
        piece += on * (m > 0.62 ? 1.0 : 0.0) * exp2(-float(i) - 1.0);
        z = gTurns[i & 1] * (z - 0.42) * 1.95;
        size /= 1.95;
    }
    return vec3(line, piece, depth);
}

/** The three directions of block c. */
ivec3 threeOf(int c) {
    int i = c < 10 ? 0 : (c < 16 ? 1 : (c < 19 ? 2 : 3));
    int n = c - (i == 0 ? 0 : (i == 1 ? 10 : (i == 2 ? 16 : 19)));
    int m = 4 - i, j = i + 1;
    if (n >= m) { n -= m; m--; j++; }
    if (n >= m) { n -= m; m--; j++; }
    if (n >= m) { n -= m; m--; j++; }
    return ivec3(i, j, j + 1 + n);
}

/** How far a block reaches from its middle, from the lengths of its own three; and how much of it there is. */
vec2 heapBall(vec3 own, float slim, float more) {
    float least = smoothstep(0.02, 0.10, min(own.x, min(own.y, own.z)));
    own = own * slim + more;
    float sum = own.x + own.y + own.z + 3.0 * more;
    return vec2(sqrt(0.7 * sum * sum + 0.3 * (dot(own, own) + 3.0 * more * more)) * least, least);
}

/** Where a block of the heap stands: v is what the roof over its own three directions and two of the heights give; along each
 * of the other three, p, q and r, with their heights and lengths, it stands on one side or the other. */
vec3 heap(vec3 way, vec3 lean, vec3 e, float he, float keen, mat3 other, vec3 hi, vec3 len) {
    float det = dot(way, e);
    vec3 u = (cross(lean, e) + he * way) / (abs(det) < 1.0e-3 ? 1.0e-3 : det);
    vec3 s = clamp(keen * (u * other - hi), -1.0, 1.0);
    return other * (s * len * (1.5 - 0.5 * s * s));
}

/** The way a face looks that lies between two directions. */
vec3 faceWay(vec3 a, vec3 b) {
    vec3 n = cross(a, b);
    return n * inversesqrt(max(dot(n, n), 1.0e-6));
}

/** A pair of planes against the ray: dotted with a place and w added, how far along the ray that place is passed. */
vec4 slabOf(vec3 n, vec3 ro, vec3 rd) {
    float d = dot(n, rd);
    return vec4(n, -dot(n, ro)) / (abs(d) < 1.0e-5 ? 1.0e-5 : d);
}

float ringAt(float r) { float x = r - gRing; return exp(-5.0 * x * x); }

void main() {
    vec2 uv = growBirths2(view());
    gAwake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0), k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0);
    float pulse = 2.4 * k0 * (0.4 + 1.2 * k0);
    float kick = min(neonKick(), 1.0) * gAwake;
    gRing = 0.2 + 6.0 * (1.0 - sqrt(clamp(kick, 0.0, 1.0)));
    gKick = kick * min(pulse, 1.6) * smoothstep(0.0, 0.10, kick);
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * gAwake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * gAwake;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * gAwake;
    float high = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.3) * gAwake;
    gHats = min(neonSparkle(), 1.0);
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.4);
    gBars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB, drop = smoothstep(0.0, 0.85, SND_IN_DROP), sect = SND_SECTION_GLIDE;
    gTime = uSoundTimeSped * (0.4 + 1.2 * k2);

    vec3 jewel[BU_INKS] = vec3[BU_INKS](
        vec3(1.00, 0.10, 0.22), vec3(1.00, 0.34, 0.06), vec3(1.00, 0.66, 0.04), vec3(0.62, 0.86, 0.06),
        vec3(0.06, 0.78, 0.32), vec3(0.00, 0.70, 0.62), vec3(0.00, 0.50, 0.90), vec3(0.04, 0.20, 0.92),
        vec3(0.22, 0.06, 0.86), vec3(0.50, 0.04, 0.84), vec3(0.82, 0.03, 0.66), vec3(0.98, 0.04, 0.42));
    for (int i = 0; i < BU_INKS; i++) gInk[i] = neonPal(jewel[i], float(i) / float(BU_INKS));
    gTone = 0.02 + 0.66 * (k3 - 0.5) + 0.03 * gBars + 0.05 * sect + 0.06 * SND_CHORD_HUE + 0.30 * drop;
    gWide = 0.080 + 0.060 * uEscapeColor + 0.02 * drop;
    gBend = 0.10 + 0.5 * neonFlow() + 0.10 * mids;
    gDark = clamp(uShadow, 0.0, 1.0);
    gClear = k3;
    // The Detail setting: how deep the rhombs are inlaid, and through how many blocks we look.
    float detail = clamp(uSteps / 96.0, 0.4, 1.3);
    gFine = (0.8 + 4.4 * k1 + uSpawn + uFractal) * mix(0.4, 1.0, detail);
    int through = int(clamp(3.0 * detail + 0.5, 2.0, float(BU_DEEP)));
    gTurnIn = 0.5 + 0.35 * sin(0.4 * gBars) + 0.06 * gTime.y;

    gTurns = mat2[2](turn(gTurnIn), turn(gTurnIn + 0.785398));

    // The six directions: those of the icosahedron, or a wheel of six leaning round one axis.
    float wheel = clamp(drop + 0.6 * neonForm() + 0.10 * sin(0.5 * gBars) * (1.0 - drop), -0.1, 1.0);
    float lean = 0.98 + 0.20 * sin(0.45 * gBars) - 0.35 * neonForm();
    vec3 star[6] = vec3[6](
        vec3(0.0, 0.850651, 0.525731), vec3(0.809017, 0.262866, 0.525731), vec3(0.5, -0.688191, 0.525731),
        vec3(-0.5, -0.688191, 0.525731), vec3(-0.809017, 0.262866, 0.525731), vec3(0.0, 0.0, 1.0));
    float grown = clamp(5.0 + 0.2 * sect + 0.45 * sin(0.9 * gBars + 0.6) + 0.30 * climb + 3.0 * drop + 5.0 * (k4 - 0.5) + 0.9 * uSpawn, 3.0, 6.0);
    float total = 0.0;
    for (int i = 0; i < 6; i++) {
        // The wheel is numbered so that no direction has far to go.
        float a = i == 5 ? 5.0 : float(i);
        a = BU_TAU * a / 6.0;
        vec3 round_ = vec3(sin(a) * sin(lean), cos(a) * sin(lean), cos(lean));
        gDir[i] = normalize(mix(star[i], round_, wheel));
        // The three it is never without are 0, 2 and 5; then 3, 1, 4.
        float turnOf = i == 0 ? 0.0 : (i == 2 ? 1.0 : (i == 5 ? 2.0 : (i == 3 ? 3.0 : (i == 1 ? 4.0 : 5.0))));
        float full = smoothstep(0.0, 1.0, grown - turnOf);
        float push = i == 0 || i == 3 ? bass : (i == 2 || i == 1 ? mids : high);
        gLen[i] = max(full * (0.82 + 0.10 * sin(0.63 * gBars + 1.7 * float(i)) + (0.19 - 0.06 * drop) * pulse * (0.4 + 1.2 * k0) * clamp(push - 0.45, -0.5, 0.9)), 0.0);
        total += gLen[i];
        float note = max(sndChroma(float(i)), sndChroma(float(i + 6)));
        gZone[i] = note * note * gAwake;
    }
    float phrase = 0.5 + 0.5 * sin(BU_TAU * 0.25 * gBars);
    float apart = 0.02 + (k0 < 0.5 ? mix(0.35, 1.0, 2.0 * k0) : mix(1.0, 1.7, 2.0 * k0 - 1.0)) * (0.22 * phrase * phrase * (1.0 - drop) + 0.10 * climb * (1.0 - drop) + (0.55 + 0.25 * sin(0.7 * gBars + 1.0)) * drop) + 0.9 * max(k4 - 0.5, 0.0);
    float size = (1.0 + 0.3 * uFrontLayer) / (1.0 + 0.65 * apart * (1.0 - drop)) / (0.30 * total + 0.55);
    // In the wheel the six are nearly of a length, so that the flower comes out even.
    for (int i = 0; i < 6; i++) gLen[i] = mix(gLen[i], total / 6.0, 0.75 * drop) * size;
    vec3 La = vec3(gLen[0], gLen[1], gLen[2]), Lb = vec3(gLen[3], gLen[4], gLen[5]);
    float even = total * size / 6.0;

    // Where we stand; on the drop, before the wheel, near its axis.
    float yaw = 0.42 * gBars * (0.6 + 0.8 * k2) + 0.06 * gTime.y, lift = 0.5 * sin(0.61 * gBars + 0.8);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    vec3 eyeAt = vec3(sin(yaw) * cos(lift), sin(lift), cos(yaw) * cos(lift));
    eyeAt = normalize(mix(eyeAt, vec3(0.16 * sin(0.7 * gBars), 0.14 * cos(0.55 * gBars), 1.0), smoothstep(0.0, 1.0, drop)));
    float dist = mix(2.35 + 0.30 * sin(1.13 * gBars + 1.0) + 0.05 * climb, 2.50 + 0.40 * sin(0.8 * gBars), drop) * exp2(-0.9 * neonKnob(5)) * mix(1.45, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 - 0.2 * uCamDolly);
    vec3 ro = eyeAt * dist;
    vec3 fw = -eyeAt;
    float roll = 0.30 * sin(0.43 * gBars);
    vec3 rt = normalize(cross(fw, vec3(sin(roll), cos(roll), 0.0)));
    mat3 eye = mat3(rt, cross(rt, fw), fw);
    vec3 rd = normalize(eye * (uCamBasis * vec3(uv, uCamFocal)));
    float px = 2.0 / (uResolution.y * uCamFocal);

    // The faces of all blocks, and each pair of planes against the ray.
    float hall = 1.02 + 0.10 * drop, tHall = 1.0e3;
    int kHall = 0;
    mat3 dirA = mat3(gDir[0], gDir[1], gDir[2]), dirB = mat3(gDir[3], gDir[4], gDir[5]);
    gDirA = dirA; gDirB = dirB;
    // Written out one by one: a place in an array that is worked out on the way is dear to read.
#define PAIR(K, I, J) { vec3 n = faceWay(gDir[I], gDir[J]); vec4 slab = slabOf(n, ro, rd); vec3 sa = abs(slab.xyz * dirA), sb = abs(slab.xyz * dirB); gN[K] = n; gSlab[K] = slab; gSa[K] = sa; gSb[K] = sb; float t = hall * (dot(sa, vec3(1.0)) + dot(sb, vec3(1.0))) + slab.w; if (t < tHall) { tHall = t; kHall = K; } }
    // The hall is the same crystal, all six directions at their full length, from within.
    PAIR(0, 0, 1)
    PAIR(1, 0, 2)
    PAIR(2, 0, 3)
    PAIR(3, 0, 4)
    PAIR(4, 0, 5)
    PAIR(5, 1, 2)
    PAIR(6, 1, 3)
    PAIR(7, 1, 4)
    PAIR(8, 1, 5)
    PAIR(9, 2, 3)
    PAIR(10, 2, 4)
    PAIR(11, 2, 5)
    PAIR(12, 3, 4)
    PAIR(13, 3, 5)
    PAIR(14, 4, 5)

    // The heap: a block for each three directions. Where it stands follows from a height given to each direction, as a roof
    // over the heap would lie; as the heights drift, blocks change places.
    float drift = 0.55 * gBars + 0.10 * gTime.y + 0.9 * neonChaos() * sin(0.9 * gTime.y);
    float cut = clamp(0.05 * snare * pulse + 0.36 + 0.12 * sin(0.9 * gBars) + 0.7 * clamp(uFormula, 0.0, 1.0) + 0.6 * (k1 - 0.5), 0.0, 0.85);
    // On the wheel the heights go up and down by turns, which packs the heap as a flower of three times two.
    float high_[6];
    for (int l = 0; l < 6; l++) high_[l] = mix(cos(drift + 2.4 * float(l)), (l & 1) == 0 ? 0.8 : -0.8, drop) + 0.30 * drop * sin(1.3 * drift + 1.9 * float(l));
    // Every block the ray goes through, the nearest four in order: in, out, which block, faces in and out.
    vec4 hitT[BU_DEEP];
    for (int i = 0; i < BU_DEEP; i++) hitT[i] = vec4(1.0e3);
    float mid = -dot(ro, rd);
    float slim = 1.0 - 0.62 * cut, more = 0.26 * cut * even, keen = 2.6 + 2.0 * drop;
    // Twelve small ones out along the directions, that go out and in, each the whole crystal in little.
    float little = 0.17 + 0.05 * sin(0.7 * gBars) + 0.11 * drop;
    float ballOf = sqrt(0.7 * total * total * size * size + 0.3 * (dot(La, La) + dot(Lb, Lb))) * little;
    vec3 way2, lean2;
#define BLOCK(C, I, J, K, P, Q, R) gAt[C] = vec4(heap(way2, lean2, gDir[K], high_[K], keen, mat3(gDir[P], gDir[Q], gDir[R]), vec3(high_[P], high_[Q], high_[R]), vec3(gLen[P], gLen[Q], gLen[R])), heapBall(vec3(gLen[I], gLen[J], gLen[K]), slim, more).x);
    float front = (1.0 + 0.3 * uFrontLayer), reach = 1.62 + 0.10 * climb + 0.9 * drop + 0.12 * gKick;
#define LITTLE(C, D, L) { vec3 at = gDir[L] * (reach + 0.20 * sin(0.8 * gBars + 1.1 * float(L))) * front; gAt[C] = vec4(at, ballOf); gAt[D] = vec4(-at, ballOf); }
    way2 = cross(gDir[0], gDir[1]); lean2 = high_[0] * gDir[1] - high_[1] * gDir[0];
    BLOCK(0, 0, 1, 2, 3, 4, 5)
    BLOCK(1, 0, 1, 3, 2, 4, 5)
    BLOCK(2, 0, 1, 4, 2, 3, 5)
    BLOCK(3, 0, 1, 5, 2, 3, 4)
    way2 = cross(gDir[0], gDir[2]); lean2 = high_[0] * gDir[2] - high_[2] * gDir[0];
    BLOCK(4, 0, 2, 3, 1, 4, 5)
    BLOCK(5, 0, 2, 4, 1, 3, 5)
    BLOCK(6, 0, 2, 5, 1, 3, 4)
    way2 = cross(gDir[0], gDir[3]); lean2 = high_[0] * gDir[3] - high_[3] * gDir[0];
    BLOCK(7, 0, 3, 4, 1, 2, 5)
    BLOCK(8, 0, 3, 5, 1, 2, 4)
    way2 = cross(gDir[0], gDir[4]); lean2 = high_[0] * gDir[4] - high_[4] * gDir[0];
    BLOCK(9, 0, 4, 5, 1, 2, 3)
    way2 = cross(gDir[1], gDir[2]); lean2 = high_[1] * gDir[2] - high_[2] * gDir[1];
    BLOCK(10, 1, 2, 3, 0, 4, 5)
    BLOCK(11, 1, 2, 4, 0, 3, 5)
    BLOCK(12, 1, 2, 5, 0, 3, 4)
    way2 = cross(gDir[1], gDir[3]); lean2 = high_[1] * gDir[3] - high_[3] * gDir[1];
    BLOCK(13, 1, 3, 4, 0, 2, 5)
    BLOCK(14, 1, 3, 5, 0, 2, 4)
    way2 = cross(gDir[1], gDir[4]); lean2 = high_[1] * gDir[4] - high_[4] * gDir[1];
    BLOCK(15, 1, 4, 5, 0, 2, 3)
    way2 = cross(gDir[2], gDir[3]); lean2 = high_[2] * gDir[3] - high_[3] * gDir[2];
    BLOCK(16, 2, 3, 4, 0, 1, 5)
    BLOCK(17, 2, 3, 5, 0, 1, 4)
    way2 = cross(gDir[2], gDir[4]); lean2 = high_[2] * gDir[4] - high_[4] * gDir[2];
    BLOCK(18, 2, 4, 5, 0, 1, 3)
    way2 = cross(gDir[3], gDir[4]); lean2 = high_[3] * gDir[4] - high_[4] * gDir[3];
    BLOCK(19, 3, 4, 5, 0, 1, 2)
    LITTLE(20, 26, 0)
    LITTLE(21, 27, 1)
    LITTLE(22, 28, 2)
    LITTLE(23, 29, 3)
    LITTLE(24, 30, 4)
    LITTLE(25, 31, 5)
    for (int c = 0; c < BU_CELLS; c++) {
        vec4 stand = gAt[c];
        vec3 at = stand.xyz;
        float ball = stand.w;
        if (c < 20) {
            float r2 = dot(at.xy, at.xy);
            vec2 out_ = at.xy;
            at *= 1.0 + apart + (gKick > 0.0 ? (0.06 + 0.44 * k0) * gKick * exp(-1.3 * sqrt(r2 + at.z * at.z)) : 0.0);
            if (drop > 0.0) {
                // On the drop they leave the axis free: those that stand on it go to the far end, behind the light.
                at.z = mix(at.z, -0.9 - abs(at.z), exp(-10.0 * r2) * drop);
                at.xy += drop * 0.30 * out_ / (0.15 + sqrt(r2));
            }
        }
        // Most blocks lie off the ray.
        vec3 o = ro - at;
        float b = dot(o, rd), oo = dot(o, o), off = oo - b * b;
        if (ball < 0.01 || off > ball * ball || b > ball) continue;
        if (-b - ball > hitT[through - 1].x) continue;
        ivec3 ijk = c < 20 ? threeOf(c) : ivec3(0);
        int i = ijk.x, j = ijk.y, k = ijk.z;
        float least = c < 20 ? heapBall(vec3(gLen[i], gLen[j], gLen[k]), slim, more).y : 1.0;
        // A block that comes up to us draws in and lets us by.
        float by = smoothstep(0.55 * ball + 0.10, 1.25 * ball + 0.35, sqrt(oo));
        ball *= by;
        if (ball < 0.01 || off > ball * ball || b > ball) continue;
        vec3 wa = La * little * by, wb = Lb * little * by;
        if (c < 20) {
            // Set free, each block has all six directions, as the whole has.
            wa = vec3(i == 0 ? 1.0 : 0.0, i == 1 || j == 1 ? 1.0 : 0.0, i == 2 || j == 2 || k == 2 ? 1.0 : 0.0);
            wb = vec3(i == 3 || j == 3 || k == 3 ? 1.0 : 0.0, j == 4 || k == 4 ? 1.0 : 0.0, k == 5 ? 1.0 : 0.0);
            wa = (wa * La * slim + more) * least * by;
            wb = (wb * Lb * slim + more) * least * by;
        }
        float near = 0.02, far = 1.0e3;
        int kn = 0, kf = 0;
#define SLAB(P) { float m = dot(gSlab[P].xyz, at) + gSlab[P].w, w = dot(gSa[P], wa) + dot(gSb[P], wb); if (m - w > near) { near = m - w; kn = P; } if (m + w < far) { far = m + w; kf = P; } }
        SLAB(0) SLAB(1) SLAB(2) SLAB(3) SLAB(4)
        if (near >= far) continue;
        SLAB(5) SLAB(6) SLAB(7) SLAB(8) SLAB(9)
        if (near >= far) continue;
        SLAB(10) SLAB(11) SLAB(12) SLAB(13) SLAB(14)
        if (near >= far) continue;
        gAt[c].xyz = at; gWa[c] = wa; gWb[c] = wb;
        vec4 me = vec4(near, far, float(c), float(kn) + 0.01 * float(kf));
        if (me.x < hitT[0].x) { vec4 was = hitT[0]; hitT[0] = me; me = was; }
        if (me.x < hitT[1].x) { vec4 was = hitT[1]; hitT[1] = me; me = was; }
        if (me.x < hitT[2].x) { vec4 was = hitT[2]; hitT[2] = me; me = was; }
        if (me.x < hitT[3].x) hitT[3] = me;
    }

    vec3 col = vec3(0.0), thr = vec3(1.0);
    vec3 lamp = normalize(vec3(0.4, 0.8, 0.45));
    // The heart is warm whatever the hues round it are.
    vec3 heart = mix(ink(gTone + 0.46), vec3(1.0, 0.50, 0.10), 0.72);
    // In the verse the warmth fills the whole crystal; the build lets the cold hues of the outer blocks in.
    float verse = (1.0 - drop) * (1.0 - smoothstep(0.0, 2.0, climb));
    vec3 ember = mix(ink(gTone + 0.40), vec3(1.0, 0.16, 0.06), 0.6);
    for (int e = 0; e <= 2 * BU_DEEP; e++) {
        bool wall = e == 2 * BU_DEEP;
        int j = e >> 1;
        bool back = (e & 1) == 1;
        if (!wall && j >= through) continue;
        if (!wall && hitT[min(j, BU_DEEP - 1)].x > 900.0) continue;
        if (max(thr.r, max(thr.g, thr.b)) < 0.05) break;
        vec4 h = wall ? vec4(0.0) : hitT[j];
        int id = int(h.z);
        float t = wall ? tHall : (back ? h.y : h.x);
        int k = wall ? kHall : (back ? int(fract(h.w) * 100.0 + 0.5) : int(h.w));
        vec3 Wa = wall ? vec3(hall) : gWa[id], Wb = wall ? vec3(hall) : gWb[id];
        vec3 at = wall ? vec3(0.0) : gAt[id].xyz;
        vec3 p = ro + rd * t, q = p - at;
        vec3 n = gN[k] * (dot(gN[k], q) < 0.0 ? -1.0 : 1.0);
        ivec2 ij = pairOf(k);
        // The place in the rhomb: how far along either of its two directions.
        vec3 offA = Wa * (1.0 - vec3(ij.x == 0, ij.x == 1 || ij.y == 1, ij.x == 2 || ij.y == 2));
        vec3 offB = Wb * (1.0 - vec3(ij.x == 3 || ij.y == 3, ij.x == 4 || ij.y == 4, ij.y == 5));
        vec3 mid_ = dirA * (offA * (step(vec3(0.0), n * dirA) * 2.0 - 1.0)) + dirB * (offB * (step(vec3(0.0), n * dirB) * 2.0 - 1.0));
        vec3 g1 = gDir[ij.x], g2 = gDir[ij.y];
        float l1 = ij.x < 3 ? Wa[ij.x] : Wb[ij.x - 3], l2 = ij.y < 3 ? Wa[ij.y] : Wb[ij.y - 3];
        vec3 z = q - mid_;
        float g = dot(g1, g2), z1 = dot(z, g1), z2 = dot(z, g2), sn = max(1.0 - g * g, 1.0e-3);
        vec2 st = vec2(z1 - g * z2, z2 - g * z1) / (sn * max(vec2(l1, l2), vec2(1.0e-3)));
        float si = sqrt(sn);
        vec2 off = (1.0 - abs(st)) * vec2(l1, l2) * si;       // how far from the edges along g2, and along g1
        float edge = max(min(off.x, off.y), 0.0);
        int along = off.x < off.y ? ij.y : ij.x;               // the direction of the nearest edge
        float w = px * t;
        vec2 grid = st;
        float cell = 0.0;
        if (wall) {
            // The hall's rhombs are paved with rhombs.
            grid = st * 1.5;
            vec2 c2 = floor(grid + 0.5);
            cell = fract(0.618 * c2.x + 1.146 * c2.y + 0.27 * float(k));
            grid = (grid - c2) * 2.0;
        }
        vec3 cutIn = inlay(grid);
        float scale = (wall ? 0.33 : 1.0) * min(l1, l2) * si;
        // What is seen in a block lies behind its face: each face bends the ray its own way, and each colour a little apart.
        vec3 bent = wall || back ? vec3(0.0) : refract(rd, n, 0.72) * min(h.y - h.x, 0.9) * 0.8 + 0.4 * n;
        // Far back in the heap a plainer wave will do.
        vec2 wave = e > 1 && !wall ? vec2(0.5 * sin(3.1 * q.x + 2.0 * sin(2.3 * q.y + 0.4 * gTime.x)), 0.6 * sin(2.7 * q.z + 1.3 * q.x))
            : quasi(wall ? p * 0.42 : (q + bent) * (0.5 + 1.6 * k1 + 1.6 * k1 * k1) + 1.3 * float(id));
        float split = wall ? 0.0 : 0.05 * (1.0 + uEscapeColor) * (1.0 + 2.0 * wave.y);
        vec3 x3 = abs(fract(2.4 * wave.x + 0.5 * wave.y + vec3(0.0, split, 2.0 * split)) - 0.5) * 2.0;
        vec3 wave3 = wall ? 0.05 + 0.50 * x3 * x3 + 0.60 * smoothstep(0.80, 0.98, x3) : 0.22 + 0.62 * x3 * x3;
        float hue1 = gTone + gWide * float(ij.x), hue2 = gTone + gWide * float(ij.y);
        float ring = ringAt(length(p)) * gKick;
        float zone = gZone[along];
        vec3 c;
        float bold = wall ? 1.0 : (id < 20 ? 1.0 : 0.55);
        float wide = w * (0.40 + 0.5 * bold) + (wall ? 0.004 : 0.0010 * bold);
        float line = 1.0 - smoothstep(0.5 * wide, 1.7 * wide, edge);
        float hair = (1.0 - smoothstep(0.3 * w, 1.4 * w, cutIn.x * scale)) / (1.0 + 1.1 * cutIn.z) * (e == 0 || wall ? 1.0 : 0.3);
        vec3 edgeInk = ink(gTone + gWide * float(along) + (wall ? 0.5 : 0.0));
        float lit = 0.5 + 0.5 * dot(n, lamp);
        if (wall) {
            vec3 base = ink(gTone + 0.42 + 0.5 * gWide * float(ij.x + ij.y) + 0.16 * wave.y);
            float sunk = smoothstep(0.0, 0.5, 1.0 - max(abs(grid.x), abs(grid.y)));
            c = base * (0.06 + 0.62 * wave3 * (0.25 + 0.75 * cell)) * (0.45 + 0.75 * (1.0 - lit)) * mix(1.0, 0.30 + 0.70 * sunk, gDark);
            c += base * 0.22 * cutIn.y * cell;
            c += edgeInk * hair * 0.35 * (0.7 + 0.5 * gHats);
            c += edgeInk * (0.6 * line + 0.22 * exp(-edge * 5.0)) * (0.6 + 1.1 * zone);
            c *= 0.85 + 0.7 * uBackLayer + 1.5 * ring;
            col += thr * c;
            continue;
        }
        float facing = min(abs(dot(rd, n)), 1.0);
        float f = 0.04 + 0.96 * pow(1.0 - facing, 4.0);
        // A face is stained by its two directions, each strongest by its own edge.
        float share = smoothstep(-0.6, 0.6, st.x * st.x - st.y * st.y + 0.5 * wave.y);
        float far_ = 0.16 * length(at) - 0.12;
        vec3 own = mix(ink(hue1 + far_), ink(hue2 + far_ + 0.10 * wave.y), share);
        own = mix(ember, own, smoothstep(0.10, 0.95, length(p) / (1.0 + 0.8 * drop + 1.1 * verse)));
        // The heart of the heap is lit, the outer blocks fall into shade on the side away from the lamp.
        // Each facet, and each step cut into it, has one tone of its own, from near black to blazing, and it flashes as it turns.
        float tone = 0.5 + 0.5 * sin(5.0 * dot(n, lamp) + 9.0 * dot(rd, n) + 4.2 * cutIn.y + 2.4 * float(id));
        float shade = mix(0.30, 1.15, smoothstep(0.15, 0.95, lit)) * (0.12 + 2.0 * tone * tone);
        float fromHeart = max(dot(normalize(p + 1.0e-3), -n), 0.0) / (0.35 + dot(p, p));
        vec3 light = own * mix(wave3 * shade, vec3(0.30 + 0.45 * shade), 0.65 * verse) * (0.62 + 0.60 * cutIn.y) + heart * fromHeart * (0.95 + 0.45 * bass) * (0.4 + 0.6 * tone);
        light *= mix(1.0, 0.35 + 0.65 * smoothstep(0.0, 0.18, edge / max(min(l1, l2), 0.02)), gDark * 0.7);
        vec3 away = reflect(rd, n);
        vec3 shine = mix(ink(gTone + 0.55 + 0.25 * away.y), vec3(1.0), 0.25) * f * smoothstep(-0.3, 0.8, sin(4.0 * dot(away, vec3(1.0, 0.7, -0.6)) + 0.2 * gTime.y));
        c = light * (1.0 + 0.45 * verse) + shine * (1.0 - 0.6 * verse) * mix(vec3(1.0), ember + 0.3, verse);
        c += mix(mix(edgeInk, vec3(1.0), 0.12 + 0.3 * gHats), heart, 0.7 * verse) * line * (0.40 + 1.2 * zone + 0.35 * gHats) * bold;
        c += edgeInk * exp(-edge * 16.0) * (0.03 + 0.5 * zone + 0.6 * ring);
        c += mix(own, edgeInk, 0.5) * hair * (1.0 - 0.6 * verse) * (0.20 + 1.1 * k1 + 0.35 * gHats) + own * ring * tone * tone * 0.7;
        if (back) {
            float len = max(h.y - h.x, 0.0);
            thr *= exp(-len * (2.4 - 1.5 * gClear) * (1.05 - own));
            col += thr * c * 0.36;
            thr *= 0.9 * (1.0 - 0.55 * line);
        } else {
            float body = mix(0.72, 0.38, gClear);
            col += thr * c * body;
            thr *= (1.0 - f) * (1.0 - body * 0.72) * (1.0 - 0.8 * line);
        }
    }
    // Light stands at the heart, and runs out along the six directions.
    float past = length(ro + rd * mid);
    float open = hitT[0].x > mid ? 1.0 : 0.22;
    vec3 glow = heart * (0.030 * (1.0 + drop) / (0.02 + past * past)) * (0.5 + 0.5 * bass) * open * (0.8 + 0.6 * drop);
    for (int l = 0; l < 6; l++) {
        vec3 x = cross(rd, gDir[l]);
        float m = max(dot(x, x), 1.0e-4);
        float d = abs(dot(ro, x)) * inversesqrt(m);
        float s = dot(cross(ro, rd), x) / m;          // how far out along the direction
        float t = dot(cross(ro, gDir[l]), x) / m;
        float vis = t < hitT[0].x && t > 0.0 ? 1.0 : 0.12;
        float beam = exp(-d * d * 2600.0) + 0.16 * exp(-d * 34.0);
        glow += ink(gTone + gWide * float(l)) * beam * vis * exp(-0.35 * abs(s)) * (0.25 + 1.0 * gZone[l] + 1.3 * ringAt(abs(s)) * gKick);
    }
    col += glow / (1.0 + 0.5 * max(glow.r, max(glow.g, glow.b)));
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.35), 0.0);
    col = col * col * 1.8 / (col + 0.40);
    col = col / (1.0 + 0.30 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(neonFinish(col, 1.5), 1.0);
}
