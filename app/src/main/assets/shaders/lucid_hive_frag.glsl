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
vec4 gSeed[8];          // the eight seeds of a block, and how strongly each pulls
mat3 gTurn[HV_LEVELS];
float gSize[HV_LEVELS];
float gOpen[HV_LEVELS]; // how far the faces have come open
float gThere[HV_LEVELS]; // 1 it is there, 0 it has dissolved
float gOwn[HV_LEVELS];  // its place among the colours
float gPop[8];          // how large the hole in the films of each seed's cell
vec3 gTravel;
float gSkin;
float gWring;
float gRing;
float gRingK;
float gTime;
vec3 gEye;
// what hvWorld() found
float gLevel;
float gRim;             // how far from the nearest edge of the face
vec3 gCellA;            // the cells on both sides
vec3 gCellB;
vec3 gAt;               // the place in the foam's own measure
vec4 gFilm[HV_LEVELS];  // which cell we are in, how far its nearest wall is, how far the edge, how large the hole
vec3 gFace[HV_LEVELS];  // and which way that wall looks

vec3 hvInk(float t) {
    t = fract(t) * 24.0;
    int i = int(t);
    return mix(gInk[i % 24], gInk[(i + 1) % 24], t - float(i));
}

float hvHash(vec3 p) {
    p = fract(p * vec3(0.1453, 0.1621, 0.1379) + 0.11);
    p += dot(p, p.yzx + 27.71);
    return fract((p.x + p.y) * p.z);
}

/** Seed i of a block of 2 x 2 x 2, which repeats. */
vec3 hvSeed(int i) {
    if (i < 2) return vec3(float(i));
    // Pairs along each axis, on the faces of the block.
    float h = (i & 1) == 0 ? 0.5 : 1.5;
    return i < 4 ? vec3(1.0, 0.0, h) : (i < 6 ? vec3(h, 1.0, 0.0) : vec3(0.0, h, 1.0));
}

/** The two nearest seeds: from each to q, and how near by its own pull; for the inlay. */
void hvFoam(vec3 q, out vec4 a, out vec4 b) {
    a = b = vec4(9.0);
    for (int i = 0; i < 8; i++) {
        vec3 v = q - gSeed[i].xyz;
        v -= 2.0 * floor(0.5 * v + 0.5);
        vec4 n = vec4(v, dot(v, v) - gSeed[i].w);
        if (n.w < a.w) { b = a; a = n; } else if (n.w < b.w) b = n;
    }
}

float hvWorld(vec3 p) {
    float best = 1e3;
    float r = length(p);
    // Close to the eye bars grow thin, so that nothing stands in it.
    float far_ = smoothstep(0.3, 2.0, length(p - gEye));
    float ring = r - gRing;
    ring = gRingK * exp(-3.0 * ring * ring);
    for (int j = 0; j < HV_LEVELS; j++) {
        gFilm[j] = vec4(0.0);
        if (gThere[j] < 0.01) continue;
        bool endless = j > 2;
        float size = gSize[j];
        vec3 q = gTurn[j] * p / size;
        float away = length(q), slack = 1.0;
        if (endless) q += gTravel;
        else {
            if (away > 2.3) { best = min(best, (away - 1.95) * size); continue; }
            // Well inside the middle cell its walls need not be asked.
            if (away < 0.34 && (0.42 - away) * size > best) { gFilm[j] = vec4(1.0, 0.5 - away, 0.2, 0.0); continue; }
            float w = gWring * q.y;
            q.xz = mat2(cos(w), -sin(w), sin(w), cos(w)) * q.xz;
            w = abs(gWring) * length(q.xz);
            slack = 2.0 / (w + sqrt(w * w + 4.0));
        }
        vec4 a = vec4(9.0), b = a;
        float cw = 9.0, sum = 0.0, sum2 = 0.0, in_ = 0.0, open_ = 0.0, hole = 0.0, holeB = 0.0;
        for (int i = 0; i < 8; i++) {
            vec3 v = q - gSeed[i].xyz;
            v -= 2.0 * floor(0.5 * v + 0.5);
            vec4 n = vec4(v, dot(v, v) - gSeed[i].w);
            float e = exp(-n.w / (HV_L * HV_K));
            sum2 += e * e;
            vec3 s = q - v;
            sum += e;
            in_ += endless || dot(s, s) < 1.96 ? e : 0.0;
            open_ += e * fract(0.618 * float(i + 3 * j));
            if (n.w < a.w) { cw = b.w; b = a; a = n; holeB = hole; hole = gPop[i]; }
            else if (n.w < b.w) { cw = b.w; b = n; holeB = gPop[i]; }
            else cw = min(cw, n.w);
        }
        in_ /= sum;
        open_ = clamp(1.4 * gOpen[j] - 0.4 * open_ / sum, 0.0, 1.0);
        float wall = (b.w - a.w) / HV_L, rim = (cw - a.w) / HV_L;
        float full = sum * exp(a.w / (HV_L * HV_K)) - 1.0;
        // Where there is more liquid than one film brings it is solid: the bars, hollow-sided.
        float gone = 2.0 * (1.0 - gThere[j]);
        float much = 1.0 + 0.52 * (1.0 + 0.8 * (1.0 - far_)) * (1.0 - 0.35 * ring) * (1.0 - 4.0 * (gSkin - 0.03)) + gone;
        // How many cells there are here, counted softly: one inside, two at a film, three at an edge, four at a corner.
        float many = sum * sum / sum2 - 1.0;
        float d = HV_K * log((much + 0.18) / max(many, 1e-3));
        // Out in an open face the bars are farther than that.
        d = max(d, rim - HV_K * log(6.0 / (much - 1.0)));
        // The faces, a skin with a window in it.
        float bar = 0.42 * (1.0 - open_) - 0.06;
        if (bar > 0.0) {
            float shell = HV_K * (log((1.0 + gone) / max(full, 1e-3))) - gSkin * (1.0 + 0.6 * ring);
            float win = rim - bar;
            float h = max(0.06 - abs(shell - win), 0.0);
            shell = max(shell, win) + h * h * 4.17;
            h = max(0.05 - abs(shell - d), 0.0);
            d = min(shell, d) - h * h * 5.0;
        }
        // A hive ends a little outside its own cells.
        if (!endless) d = max(d, max(away - 1.95, HV_K * log((1.0 - in_ + 1e-4) / (in_ + 1e-4)) - 0.045));
        // What has all but gone is only looked through, a stride at a time.
        if (gThere[j] < 0.4) d = 0.30;
        d *= size * slack;
        vec3 sa = q - a.xyz, sb = q - b.xyz;
        bool ina = endless || dot(sa, sa) < 1.96;
        gFilm[j] = vec4(ina ? abs(dot(sa, vec3(0.31, 0.47, 0.73))) + 1.0 : 0.0, wall, rim, max(hole, holeB));
        gFace[j] = a.xyz - b.xyz;
        if (d < best) {
            best = d;
            gLevel = float(j);
            gRim = rim;
            // The cell towards the middle first.
            gCellA = ina ? sa : sb;
            gCellB = ina ? sb : sa;
            gAt = q;
        }
    }
    // Room for the eye, with soft shoulders.
    float room = 0.35 - length(p - gEye);
    float h = max(0.4 - abs(best - room), 0.0);
    return (max(best, room) + h * h * 0.625) * 1.04;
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
        gSeed[i] = vec4(hvSeed(i), pull);
        gPop[i] = drop * smoothstep(0.0, 0.6, age) * smoothstep(6.0, 4.0, age);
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
    vec4 filmAt[HV_FILMS], filmOn[HV_FILMS];     // where, how far from the edge, its colour, its hole; which way it looks, in which foam
    vec3 n = vec3(0.0), col = vec3(0.0), pass = vec3(1.0);
    float level = 0.0, rim = 0.0;
    vec3 ca = vec3(0.0), at = vec3(0.0);
    vec4 was[HV_LEVELS];
    for (int j = 0; j < HV_LEVELS; j++) was[j] = vec4(-1.0);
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
        int film = -1;
        for (int j = 0; j < HV_LEVELS; j++) if (was[j].x >= 0.0 && abs(gFilm[j].x - was[j].x) > 1e-4) film = j;
        if (film >= 0 && films < HV_FILMS) {
            vec4 from = was[film], to = gFilm[film];
            // Just where: between the two steps, by how far the wall was on either side. It is painted afterward.
            float part = from.y / max(from.y + to.y, 1e-4);
            filmAt[films] = vec4(mix(before, t, part), mix(from.z, to.z, part), fract(to.x + from.x), max(from.w, to.w));
            filmOn[films] = vec4(gFace[film] * gTurn[film], float(film));
            films++;
        }
        was = gFilm;
        if (d < px * t * 0.8) { hit = true; level = gLevel; rim = gRim; ca = gCellA; at = gAt; used = float(i); continue; }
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
        int j = int(filmOn[i].w);
        vec3 fn = normalize(filmOn[i].xyz);
        if (dot(fn, rd) > 0.0) fn = -fn;
        float fv = -dot(fn, rd);
        vec3 back = reflect(rd, fn);
        float torn = 0.40 - 0.42 * m.w;      // the hole eats it from the middle
        float whole = (1.0 - smoothstep(torn - 0.01, torn + 0.03, m.y)) * smoothstep(0.015, 0.045, m.y);
        float lip = (m.y - torn) * 28.0;
        lip = exp(-lip * lip) * smoothstep(0.1, 0.3, m.w) * (1.0 - smoothstep(0.8, 1.0, m.w));
        float thin = 2.2 * m.y + 0.7 * fv + 0.22 * gTime + 3.0 * m.z + 0.3 * sin(2.0 * back.y + 1.5 * back.x);
        // The same foam again, fine as a hair, drawn on the skin.
        vec4 a, b;
        float finer = mix(2.0, 5.0, k1);
        hvFoam((gTurn[j] * (ro + rd * m.x) / gSize[j] + (j == 3 ? gTravel : vec3(0.0))) * finer + 0.13 * gTime, a, b);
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
        vec3 q = at * fine_ + 0.13 * gTime;
                float grain = px * t / gSize[int(level)] * fine_;
        for (int i = 0; i < 2; i++) {
            hvFoam(q, a, b);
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
        float ndv = max(-dot(n, rd), 0.0);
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
