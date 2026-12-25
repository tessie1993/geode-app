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

// Lucid Hive: thirteen cells grown together like soap, and in the heart of the one in the middle the same thirteen again.
//
// Fractal family: the Weaire-Phelan foam, the thriftiest known way to fill space with equal bubbles, nested in itself.
//
// It takes two kinds of bubble: one with twelve five-sided faces, and one, three times as many, with twelve five-sided
// and two six-sided. A point belongs to the seed that is nearest, seeds pull with unlike strength (hvFoam), and as the
// strengths sway a face shrinks to an edge and opens again between two other cells: bubbles change neighbours just so.
// THE HIVE is the middle cell and the twelve round it. It hangs in the middle cell of a hive four times its size,
// whose walls have come open and are only bars and films, and that one hangs in a greater, whose walls are the cave.
// We go inward for ever: the hive before us swells, opens, lets us in, and holds another.
// THE BARS are Plateau borders: where films meet, liquid gathers in a hollow-sided strut. Each cell counts by
// exp(-its distance), and where three count alike there is liquid, where four do a knot of it (hvWorld).
//
// ---- audio ------------------------------------------------------------------
//
//   bass       every cell presses outward, the walls swell
//   kick       a wave of light and thickness leaves the middle and passes from cell to cell, out to the cave
//   snare      the faces spring open
//   beat       in the drop, the next cell pops
//   mids       the seeds change strength: faces shrink, slip and swap
//   notes      each cell is a note and glows through its walls
//   hats       glint on the bars
//   build      bar by bar the closed hive opens, cell after cell, and we close in on it
//   drop       the hive dissolves and there is foam all round us without an end: bars and shining films, and on each
//              film the same foam once more, fine as a hair; at each beat a cell that has swelled pops and its neighbours take its room
//   section    another key of colour, another way round
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE Pressure, TEXTURE Inlay, FLOW Swapping, TONE Glaze, BUILD Openness, SPACE Depth
//
// Complexity (Morph) opens the cells too, Warp and Turbulence wring the foam, Fractal makes the inlay finer, Spawn
// loosens the seeds, Front layer the hive, Back layer the cave.
//
// Written from Weaire and Phelan's structure; no code was taken from any published shader.

#define HV_TAU 6.2831853
#define HV_STEPS 92
#define HV_LEVELS 4      // the hive, the cage, the cave; and the foam of the drop
#define HV_FILMS 5       // so many films are seen through one another
#define HV_K 0.036       // how wide liquid gathers where films meet
#define HV_L 2.45        // twice the greatest distance between neighbouring seeds

vec3 gInk[24];
vec4 gPull1;            // how strongly each of the eight seeds of a block pulls
vec4 gPull2;
mat3 gTurn[HV_LEVELS];
float gSize[HV_LEVELS];
float gOpen[HV_LEVELS]; // how far the faces have come open
float gThere[HV_LEVELS]; // 1 it is there, 0 it has dissolved
float gOwn[HV_LEVELS];  // its place among the colours
vec4 gPop1;             // how large the hole in the films of each seed's cell
vec4 gPop2;
vec3 gTravel;
float gSkin;
float gWring;
float gRing;
float gRingK;
float gTime;
vec3 gEye;
// what hvWorld() found
float gBest;
float gClear;           // 0 at the eye, 1 well away from it
float gGlow;            // the kick's ring, as it passes here
float gLevel;
float gRim;             // how far from the nearest edge of the face
mat4 gFilm;             // for each foam: which cell we are in, how far its nearest wall is, how far the edge, how large the hole

vec3 hvInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float s = 24.0 * fract(t);
    vec3 x = s - vec3(0.0, 4.0, 8.0), y = s - vec3(12.0, 16.0, 20.0);
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x - k), 0.0), b = max(1.0 - abs(x.y - k), 0.0), c = max(1.0 - abs(x.z - k), 0.0);
    vec4 d = max(1.0 - abs(y.x - k), 0.0), e = max(1.0 - abs(y.y - k), 0.0), g = max(1.0 - abs(y.z - k), 0.0);
    a.x += max(s - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b
        + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d
        + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * g;
}

float hvHash(vec3 p) {
    p = fract(p * vec3(0.1453, 0.1621, 0.1379) + 0.11);
    p += dot(p, p.yzx + 27.71);
    return fract((p.x + p.y) * p.z);
}

// The eight seeds of a block of 2 x 2 x 2, which repeats: one in the corner, one in the middle, and a pair along each
// axis on the faces. Along any axis they stand at 0, 1, a half or one and a half, so four differences an axis serve all
// eight, and they are asked all together, four and four, without a branch.
//   x: 0 1 1 1  h H 0 0     y: 0 1 0 0  1 1 h H     z: 0 1 h H  0 0 1 1
vec4 hvAxis(float q) { vec4 v = q - vec4(0.0, 1.0, 0.5, 1.5); return v - 2.0 * floor(0.5 * v + 0.5); }
vec4 hvAll1(vec4 x, vec4 y, vec4 z) { return x.xyyy + y.xyxx + z; }
vec4 hvAll2(vec4 x, vec4 y, vec4 z) { return x.zwxx + y.yyzw + z.xxyy; }
float hvLeast(vec4 a, vec4 b) { a = min(a, b); return min(min(a.x, a.y), min(a.z, a.w)); }
float hvPick(vec4 m1, vec4 a, vec4 m2, vec4 b) { return dot(m1, a) + dot(m2, b); }

/** The two nearest seeds: from each to q, and how near by its own pull. */
void hvFoam(vec3 q, out vec4 a, out vec4 b) {
    vec4 x = hvAxis(q.x), y = hvAxis(q.y), z = hvAxis(q.z);
    vec4 n1 = hvAll1(x * x, y * y, z * z) - gPull1, n2 = hvAll2(x * x, y * y, z * z) - gPull2;
    a.w = hvLeast(n1, n2);
    vec4 m1 = step(n1, vec4(a.w)), m2 = step(n2, vec4(a.w));
    a.xyz = vec3(hvPick(m1, x.xyyy, m2, x.zwxx), hvPick(m1, y.xyxx, m2, y.yyzw), hvPick(m1, z, m2, z.xxyy));
    n1 += 9.0 * m1;
    n2 += 9.0 * m2;
    b.w = hvLeast(n1, n2);
    m1 = step(n1, vec4(b.w));
    m2 = step(n2, vec4(b.w));
    b.xyz = vec3(hvPick(m1, x.xyyy, m2, x.zwxx), hvPick(m1, y.xyxx, m2, y.yyzw), hvPick(m1, z, m2, z.xxyy));
}

/** p in the measure of foam j. */
vec3 hvPlace(int j, vec3 p) {
    vec3 q = gTurn[j] * p / gSize[j];
    if (j > 2) return q + gTravel;
    float w = gWring * q.y;
    q.xz = mat2(cos(w), -sin(w), sin(w), cos(w)) * q.xz;
    return q;
}

/**
 * Foam number `number`, turned, of this size, so far open, and there or dissolved: takes its place in gBest if it is the
 * nearest at p, and gives which cell we are in, how far its nearest wall is, how far the edge, how large the hole.
 */
vec4 hvLayer(vec3 p, float number, mat3 turn_, float size, float wide, float there) {
    if (there < 0.01) return vec4(0.0);
    bool endless = number > 2.5;
    vec3 q = turn_ * p / size;
    float away = length(q), slack = 1.0;
    if (endless) q += gTravel;
    else {
        if (away > 2.3) { gBest = min(gBest, (away - 1.95) * size); return vec4(0.0); }
        // Well inside the middle cell its walls need not be asked.
        if (away < 0.34 && (0.42 - away) * size > gBest) return vec4(1.0, 0.5 - away, 0.2, 0.0);
        float w = gWring * q.y;
        q.xz = mat2(cos(w), -sin(w), sin(w), cos(w)) * q.xz;
        w = abs(gWring) * length(q.xz);
        slack = 2.0 / (w + sqrt(w * w + 4.0));
    }
    vec4 x = hvAxis(q.x), y = hvAxis(q.y), z = hvAxis(q.z);
    vec4 n1 = hvAll1(x * x, y * y, z * z) - gPull1, n2 = hvAll2(x * x, y * y, z * z) - gPull2;
    vec4 e1 = exp(n1 * (-1.0 / (HV_L * HV_K))), e2 = exp(n2 * (-1.0 / (HV_L * HV_K)));
    float sum = dot(e1 + e2, vec4(1.0)), sum2 = dot(e1, e1) + dot(e2, e2), in_ = sum;
    vec4 own1 = vec4(1.0), own2 = own1;
    // Where the seeds stand; only those that belong to the hive count, the middle one and the twelve round it.
    x = q.x - x;
    y = q.y - y;
    z = q.z - z;
    if (!endless) {
        own1 = step(hvAll1(x * x, y * y, z * z), vec4(1.96));
        own2 = step(hvAll2(x * x, y * y, z * z), vec4(1.96));
        in_ = hvPick(e1, own1, e2, own2);
    }
    float shut = hvPick(e1, fract(0.618 * (vec4(0.0, 1.0, 2.0, 3.0) + 3.0 * number)), e2, fract(0.618 * (vec4(4.0, 5.0, 6.0, 7.0) + 3.0 * number)));
    // How near the nearest is, the second and the third.
    float a = hvLeast(n1, n2);
    vec4 m1 = step(n1, vec4(a)), m2 = step(n2, vec4(a));
    // The number of the cell we are in: from where its seed stands.
    x *= 0.31;
    y *= 0.47;
    z *= 0.73;
    float cell = hvPick(m1, own1 * (abs(hvAll1(x, y, z)) + 1.0), m2, own2 * (abs(hvAll2(x, y, z)) + 1.0));
    // Only once the drop begins do bubbles pop.
    bool pops = endless || there < 1.0;
    float hole = pops ? hvPick(m1, gPop1, m2, gPop2) : 0.0;
    n1 += 9.0 * m1;
    n2 += 9.0 * m2;
    float b = hvLeast(n1, n2);
    m1 = step(n1, vec4(b));
    m2 = step(n2, vec4(b));
    if (pops) hole = max(hole, hvPick(m1, gPop1, m2, gPop2));
    float cw = hvLeast(n1 + 9.0 * m1, n2 + 9.0 * m2);
    in_ /= sum;
    float open_ = clamp(1.4 * wide - 0.4 * shut / sum, 0.0, 1.0);
    float wall = (b - a) / HV_L, rim = (cw - a) / HV_L;
    float full = sum * exp(a / (HV_L * HV_K)) - 1.0;
    // Where there is more liquid than one film brings it is solid: the bars, hollow-sided.
    float gone = 2.0 * (1.0 - there);
    float much = 1.0 + 0.52 * (1.0 + 0.8 * (1.0 - gClear)) * (1.0 - 0.35 * gGlow) * (1.0 - 4.0 * (gSkin - 0.03)) + gone;
    // How many cells there are here, counted softly: one inside, two at a film, three at an edge, four at a corner.
    float many = sum * sum / sum2 - 1.0;
    float d = HV_K * log((much + 0.18) / max(many, 1e-3));
    // Out in an open face the bars are farther than that.
    d = max(d, rim - HV_K * log(6.0 / (much - 1.0)));
    // The faces, a skin with a window in it.
    float bar = 0.42 * (1.0 - open_) - 0.06;
    if (bar > 0.0) {
        float shell = HV_K * (log((1.0 + gone) / max(full, 1e-3))) - gSkin * (1.0 + 0.6 * gGlow);
        float win = rim - bar;
        float h = max(0.06 - abs(shell - win), 0.0);
        shell = max(shell, win) + h * h * 4.17;
        h = max(0.05 - abs(shell - d), 0.0);
        d = min(shell, d) - h * h * 5.0;
    }
    // A hive ends a little outside its own cells.
    if (!endless) d = max(d, max(away - 1.95, HV_K * log((1.0 - in_ + 1e-4) / (in_ + 1e-4)) - 0.045));
    // What has all but gone is only looked through, a stride at a time.
    if (there < 0.4) d = 0.30;
    d *= size * slack;
    if (d < gBest) {
        gBest = d;
        gLevel = number;
        gRim = rim;
    }
    return vec4(cell, wall, rim, hole);
}

float hvWorld(vec3 p) {
    gBest = 1e3;
    float r = length(p);
    // Close to the eye bars grow thin, so that nothing stands in it.
    gClear = smoothstep(0.3, 2.0, length(p - gEye));
    float ring = r - gRing;
    gGlow = gRingK * exp(-3.0 * ring * ring);
    // Each foam by name: a list read by a number that is worked out costs more than all the rest.
    gFilm[0] = hvLayer(p, 0.0, gTurn[0], gSize[0], gOpen[0], gThere[0]);
    gFilm[1] = hvLayer(p, 1.0, gTurn[1], gSize[1], gOpen[1], gThere[1]);
    gFilm[2] = hvLayer(p, 2.0, gTurn[2], gSize[2], gOpen[2], gThere[2]);
    gFilm[3] = hvLayer(p, 3.0, gTurn[3], gSize[3], gOpen[3], gThere[3]);
    // Room for the eye, with soft shoulders.
    float room = 0.35 - length(p - gEye);
    float h = max(0.4 - abs(gBest - room), 0.0);
    return (max(gBest, room) + h * h * 0.625) * 1.04;
}

mat3 hvSpin(vec3 u, float a) {
    float c = cos(a), s = sin(a);
    return mat3(c + u.x * u.x * (1.0 - c), u.x * u.y * (1.0 - c) + u.z * s, u.x * u.z * (1.0 - c) - u.y * s,
                u.x * u.y * (1.0 - c) - u.z * s, c + u.y * u.y * (1.0 - c), u.y * u.z * (1.0 - c) + u.x * s,
                u.x * u.z * (1.0 - c) + u.y * s, u.y * u.z * (1.0 - c) - u.x * s, c + u.z * u.z * (1.0 - c));
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(0.75 * neonSparkle() + 0.35 * sndLevel(SND_TREBLE_ATT), 1.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.40 * climb);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pulse = 2.0 * k0;
    gTime = 0.6 * clock.x + 0.6 * clock.y;

    float tone = 0.9 * (k3 - 0.5) + 0.78 + 0.15 * sect + 0.04 * climb + 0.22 * drop + 0.008 * clock.y;
    for (int i = 0; i < 24; i++) {
        float x = float(i) / 24.0;
        float t = tone + 0.06 * sin(3.0 * HV_TAU * x) + 0.17 * smoothstep(0.29, 0.37, x) * smoothstep(1.0, 0.94, x) + 0.32 * smoothstep(0.62, 0.70, x) * smoothstep(1.0, 0.94, x);
        vec3 c = 0.5 + 0.5 * cos(HV_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.6), t);
    }

    // The seeds' pull: how the cells trade room.
    for (int i = 0; i < 8; i++) {
        float fi = float(i);
        float sway = sin((0.31 + 0.05 * fi) * gTime + 2.4 * fi) + 0.5 * sin(0.77 * gTime + 1.3 * fi);
        float pull = (i < 2 ? -0.03 : 0.0) + sway * (0.02 + 0.22 * k2 * k2 + 0.05 * mids + 0.08 * uSpawn);
        // In the drop each takes its turn, one to a beat: swell, pop, be small, heal.
        float age = mod(SND_BEAT_COUNT - 3.0 * fi, 8.0) + clamp(SND_BEAT_PHASE, 0.0, 1.0);
        pull += drop * (0.26 * (smoothstep(4.5, 8.0, age) + 1.0 - smoothstep(0.0, 0.9, age)) - 0.12);
        float pop = drop * smoothstep(0.0, 0.6, age) * smoothstep(6.0, 4.0, age);
        if (i < 4) { gPull1[i] = pull; gPop1[i] = pop; } else { gPull2[i - 4] = pull; gPop2[i - 4] = pop; }
    }
    // Inward: one hive is four of the next. The levels pass on their places where nobody can see it, at the far ends.
    float zoom = 0.028 * clock.x + 0.015 * clock.y + 0.08 * tight + 0.05 * uCamDolly + 0.70;
    float turn_ = floor(zoom);
    float in_ = zoom - turn_;
    for (int j = 0; j < 3; j++) {
        float fj = float(j);
        float own = turn_ - fj;                 // its number for ever
        float x = in_ + fj - 1.0;               // its size, in fours: the hive from -1 to 0, the cage, the cave
        gSize[j] = exp2(2.0 * x) * 2.7 * (j == 0 ? 1.0 + 0.25 * uFrontLayer : (j == 2 ? 1.0 + 0.25 * uBackLayer : 1.0));
        vec3 axis = normalize(sin(vec3(1.0, 2.3, 4.1) * (own + 2.0) + vec3(0.3, 1.0, 2.0)));
        gTurn[j] = hvSpin(axis, 0.22 * gTime * (mod(own, 2.0) * 2.0 - 1.0) / (1.0 + fj) + own);
        // Shut while small, open while we are among its bars, shut again when it is the cave.
        float open_ = smoothstep(-0.75, 0.05, x) * smoothstep(1.75, 1.15, x);
        open_ = clamp(open_ + (j == 0 ? 0.35 * tight : 0.0) + (1.5 * k4 - 0.5) * (k4 > 0.3333 ? 1.0 : 1.0 - smoothstep(-0.35, 0.0, x)) + 0.3 * neonForm() + 0.25 * snare * min(pulse, 1.0), 0.0, 1.0);
        gOpen[j] = open_;
        gThere[j] = 1.0 - smoothstep(0.1, 1.0, drop);
        gOwn[j] = 0.3333 * mod(own + 300.0, 3.0);
    }
    // The foam of the drop has its own place, and passes by.
    gSize[3] = mix(3.0, 1.6, k5);
    gTurn[3] = hvSpin(normalize(vec3(0.3, 1.0, 0.2)), 0.10 * gTime);
    gOpen[3] = clamp(1.15 + 0.5 * (k4 - 0.5), 0.9, 1.4);
    gThere[3] = smoothstep(0.0, 0.95, drop);
    gOwn[3] = 0.0;
    gTravel = vec3(0.21, 0.13, 0.17) * gTime * 0.8;
    gSkin = 0.030 * (1.0 + 0.7 * pulse * (bass - 0.3));
    gWring = 0.5 * (neonFlow() + neonChaos()) * sin(0.27 * gTime);
    gRing = 9.0 * (1.0 - kick);
    gRingK = pulse * smoothstep(0.02, 0.35, kick);

    float round_ = 0.21 * gTime + 0.9 * sect;
    float high_ = 0.45 * sin(0.19 * gTime + 0.5);
    float dist = mix(4.4, 2.9, k5) * (1.0 + 0.10 * sin(0.23 * gTime)) * (1.0 - 0.12 * tight);
    vec3 ro = dist * vec3(cos(round_) * cos(high_), sin(high_), sin(round_) * cos(high_));
    gEye = ro;
    vec3 aim = 0.35 * vec3(sin(0.31 * gTime), cos(0.23 * gTime), sin(0.27 * gTime + 2.0));
    vec3 fw = normalize(aim - ro);
    float bank = 0.35 * sin(0.17 * gTime);
    vec3 rt = normalize(cross(fw, vec3(sin(bank), cos(bank), 0.0)));
    vec3 up = cross(rt, fw);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(1.05, 0.62, k5) * mix(1.0, 0.85, drop) * mix(0.72, 1.0, narrow);
    vec3 rd = uCamBasis * vec3(uv, focal);
    rd = normalize(rt * rd.x + up * rd.y + fw * rd.z);
    float px = 1.4 / (uResolution.y * max(focal, 0.2));
    float pitch = mix(0.5, clamp(SND_PITCH_HEIGHT * 1.5, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(-0.6 * rt + (0.3 + 1.0 * pitch) * up - 0.6 * fw);

    float t = 0.05;
    bool hit = false;
    int tap = 0;
    float used = 0.0, before = 0.0, gapWas = 9.0;
    int films = 0;
    float seam = 1.0;
    vec4 filmAt[HV_FILMS];       // where, how far from the edge, its colour, its hole
    vec2 filmOn[HV_FILMS];       // in which foam, and where the step ended that went through it
    vec3 n = vec3(0.0), col = vec3(0.0), pass = vec3(1.0);
    float level = 0.0, rim = 0.0;
    mat4 was = mat4(0.0);
    vec4 cellWas = vec4(-1.0);
    float most = clamp(uSteps * 0.72, 40.0, float(HV_STEPS));
    for (int i = min(int(uLife), 0); i < HV_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = hvWorld(ro + rd * t + o * max(1.2 * px * t, 0.002));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        // Through a face that stands open: a film of soap, seen by its colours and what it mirrors.
        vec4 cell = vec4(gFilm[0].x, gFilm[1].x, gFilm[2].x, gFilm[3].x);
        vec4 through = step(0.0, cellWas) * step(1e-4, abs(cell - cellWas));
        if (dot(through, through) > 0.0 && films < HV_FILMS) {
            int film = through.w > 0.0 ? 3 : (through.z > 0.0 ? 2 : (through.y > 0.0 ? 1 : 0));
            through = vec4(equal(ivec4(film), ivec4(0, 1, 2, 3)));
            vec4 from = was * through, to = gFilm * through;
            // Just where: between the two steps, by how far the wall was on either side. It is painted afterward.
            float part = from.y / max(from.y + to.y, 1e-4);
            filmAt[films] = vec4(mix(before, t, part), mix(from.z, to.z, part), fract(to.x + from.x), max(from.w, to.w));
            filmOn[films] = vec2(float(film), t);
            films++;
        }
        was = gFilm;
        cellWas = cell;
        if (d < px * t * 0.8) { hit = true; level = gLevel; rim = gRim; used = float(i); continue; }
        if (t > 30.0 || float(i) >= most) break;
        // Past an outline by less than a pixel or two: a soft dark seam in place of steps.
        float gap = d / (px * t);
        if (gap > gapWas && gapWas < 2.4) seam *= 0.45 + 0.55 * smoothstep(0.8, 2.4, gapWas);
        gapWas = gap;
        before = t;
        t += d;
    }
    for (int i = 0; i < films; i++) {
        vec4 m = filmAt[i];
        int j = int(filmOn[i].x);
        // First which way the film looks, across from cell to cell, asked behind it, where one is clearly nearer; then the same foam again, fine as a hair, drawn on it.
        vec4 a, b;
        float finer = mix(2.0, 5.0, k1);
        vec3 there = ro + rd * m.x, fn = vec3(0.0);
        for (int k = 0; k < 2; k++) {
            hvFoam(k == 0 ? hvPlace(j, ro + rd * filmOn[i].y) : (gTurn[j] * there / gSize[j] + (j == 3 ? gTravel : vec3(0.0))) * finer + 0.13 * gTime, a, b);
            if (k == 0) fn = normalize((a.xyz - b.xyz) * gTurn[j]);
        }
        if (dot(fn, rd) > 0.0) fn = -fn;
        float fv = -dot(fn, rd);
        vec3 back = reflect(rd, fn);
        float torn = 0.40 - 0.42 * m.w;      // the hole eats it from the middle
        float whole = (1.0 - smoothstep(torn - 0.01, torn + 0.03, m.y)) * smoothstep(0.015, 0.045, m.y);
        float lip = (m.y - torn) * 28.0;
        lip = exp(-lip * lip) * smoothstep(0.1, 0.3, m.w) * (1.0 - smoothstep(0.8, 1.0, m.w));
        float thin = 2.2 * m.y + 0.7 * fv + 0.22 * gTime + 3.0 * m.z + 0.3 * sin(2.0 * back.y + 1.5 * back.x);
        float web = (b.w - a.w) / (2.0 * length(a.xyz - b.xyz));
        float fine = px * m.x / gSize[j] * finer;
        web = (1.0 - smoothstep(0.012, 0.030 + fine, web)) * (1.0 - smoothstep(0.015, 0.05, fine)) * smoothstep(0.0, 0.25, k1);
        vec3 hue = hvInk(gOwn[j] + 0.30 + 0.34 * sin(thin)) * (0.55 + 0.45 * sin(2.3 * thin));
        float f0 = (1.0 - fv) * (1.0 - fv);
        float strong = (0.06 + 0.06 * drop + 0.18 * web + 0.60 * f0 * f0) * gThere[j] * gThere[j] * exp(-0.10 * m.x);
        col += pass * hue * strong * whole;
        col += pass * (0.5 + 0.5 * hue) * (0.5 * gThere[j] * pow(max(dot(back, key), 0.0), 90.0) * whole * (0.5 + hat) + 0.5 * lip * strong);
        pass *= 1.0 - 0.45 * strong * whole;
    }
    pass *= seam;
    if (hit) {
        n = normalize(n + 1e-6);
        // The same foam, finer, cut through where the wall is, and finer still in that.
        vec4 a, b;
        float fine_ = mix(1.5, 5.0, k1) * (1.0 + 0.5 * uFractal);
        vec3 groove = vec3(0.0);
        float line = 1.0, seed = 0.0, line2 = 1.0;
        int j = int(level);
        vec3 at = hvPlace(j, ro + rd * t), q = at, ca = at;
        float grain = px * t / gSize[j] * fine_;
        for (int i = -1; i < 2; i++) {
            hvFoam(q, a, b);
            if (i < 0) {
                // The cell the wall belongs to: of the two on both sides the one that is in the hive.
                vec3 seat = at - a.xyz;
                ca = j > 2 || dot(seat, seat) < 1.96 ? seat : at - b.xyz;
                q = at * fine_ + 0.13 * gTime;
                continue;
            }
            float e = (b.w - a.w) / (2.0 * length(a.xyz - b.xyz));
            // The lines are cut in, with round shoulders: the wall leans toward them.
            float g = i == 0 ? smoothstep(0.16, 0.03, e) * smoothstep(0.16, 0.05, grain) : 0.5 * smoothstep(0.16, 0.03, e) * smoothstep(0.055, 0.018, grain);
            groove += g * normalize(a.xyz - b.xyz);
            if (i == 0) { line = e; seed = hvHash(q - a.xyz); q = a.xyz * 3.0 + 0.5; }
            else line2 = e;
        }
        float edge = level > 2.5 ? 1.0 : 1.0 - smoothstep(0.052, 0.078, rim);
        groove = groove * gTurn[int(level)];
        n = normalize(n - 0.75 * (1.0 - edge) * min(4.0 * k1, 1.0) * (groove - n * dot(groove, n)));
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float turned = smoothstep(0.0, 0.30, ndv);     // at the very outline a normal says nothing
        float lit = max(dot(n, key), 0.0);
        vec3 look = reflect(rd, n);
        float idc = hvHash(ca + 3.0 * level);
        float note = sndChroma(mod(floor(idc * 36.0), 12.0)) * live;
        note *= note;
        float own = gOwn[int(level)];
        // Films of soap over glaze: the colour goes round with the way one looks.
        float oil = 0.35 * (1.0 - ndv) + 0.10 * dot(n, vec3(0.6, 0.3, -0.5)) + 0.04 * sin(3.0 * at.x + 2.0 * at.y + gTime);
        vec3 base = hvInk(own + 0.36 + 0.25 * idc + oil);
        float cut = smoothstep(0.035 + grain, 0.015, line) * smoothstep(0.25, 0.10, grain);
        float cut2 = smoothstep(0.06 + 3.0 * grain, 0.03, line2) * smoothstep(0.055, 0.02, grain);
        vec3 tile = hvInk(own + 0.70 + 0.16 * seed + 0.10 * line);
        float pane = mix(0.45, 1.0, 1.0 - edge) * smoothstep(0.0, 0.25, k1);
        vec3 body = mix(base, tile, pane * 0.75);
        body = mix(body, body * 0.18, pane * cut);
        body = mix(body, hvInk(own + 0.1) * 0.9, pane * cut2 * 0.55 * (1.0 - cut));
        vec3 bar = hvInk(own + 0.03 + 1.6 * oil);
        float sky = 1.7 * look.x + 1.3 * look.y + 0.6 * sin(1.3 * look.z + 0.3 * gTime);
        // What a bar mirrors is broad and soft: a bright sky, a dark floor, one band between.
        vec3 env = hvInk(own + 0.45 + 0.20 * sky) * (0.10 + 0.90 * smoothstep(-0.7, 1.3, sin(1.6 * sky + 0.6)));
        body = mix(body, bar, edge);
        float ao = clamp(1.25 - used / 80.0, 0.3, 1.0);
        vec3 k = body * (0.07 + 0.85 * lit) + env * mix(0.10, 0.75, edge) * (0.4 + 0.6 * lit) * (0.35 + 0.65 * turned) + env * 0.5 * pow(1.0 - ndv, 3.0) * smoothstep(0.05, 0.35, ndv);
        // Cells lit from inside shine through the wall, most between the lines of the inlay.
        k += tile * (1.0 - edge) * (0.10 + (0.1 + 1.3 * k0) * note) * (1.0 - 0.7 * cut) * smoothstep(0.0, 0.3, rim + 0.05);
        k += mix(body, vec3(1.0, 0.95, 0.88), 0.6) * pow(max(dot(look, key), 0.0), 40.0) * (0.6 + 1.3 * hat) * turned;
        float ring = length(ro + rd * t) - gRing;
        k += hvInk(own + 0.45) * (0.15 + body) * gRingK * 0.32 * exp(-7.0 * ring * ring);
        k *= ao;
        float mist = 1.0 - exp(-0.012 * t * t);
        k = mix(k, hvInk(0.55) * 0.10, mist * 0.8);
        col += pass * k;
    } else col += pass * hvInk(0.55) * 0.08;
    col *= 1.0 - 0.16 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.35 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.8 * neonGlow()), 1.0);
}
