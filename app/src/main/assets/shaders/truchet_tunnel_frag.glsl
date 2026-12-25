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

// Truchet Tunnel: up through a hollow tree in which every road is two roads that joined.
//
// Family: the Collatz tree and its binary relatives. Take a number, halve it if it is even, else treble it, add one and
// halve: from 27 it takes seventy steps down to 1. We fly those seventy steps the other way, from 1 up to 27; at every step a side
// road joins ours, to the one side if the number there is odd, to the other if it is even, and the side roads fork again and again.
// THE WALL is the binary tiling of the hyperbolic plane laid round the pipe: every tile stands on one and carries two half as
// large, down to dust at the ring where a new road comes in. A vein runs from every tile to its two. Each tile
// has its number, and is coloured by how many steps that number needs to fall to 1.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       a swelling runs up the pipe
//   kick       a charge shoots ahead through the veins, fork after fork
//   snare      twists the tiles round the pipe
//   notes      light the tiles whose number of steps is that note
//   mids       bend the way and open the forks
//   hats       glint on the seams where two roads meet
//   build      tile by tile the wall opens into a lattice, the great ones first
//   drop       the pipe bursts open into a dome and there is the whole tree at once: from the crown of the dome five limbs part
//              into ten, twenty, forty ... thousands of branches, wound in a spiral, over a wall written with their numbers
//   section    colours, and which way the road winds
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Swell        how far the music swells and lights the pipe
//   TEXTURE  Numbers      few large tiles .. tiles upon tiles, down to dust
//   FLOW     Twist        tiles straight along the pipe .. wound round it
//   TONE     Colours      turns the hues
//   BUILD    Forks        slim side roads folded forward .. wide ones, spread; in the dome thin limbs .. stout ones
//   SPACE    Way          a narrow burrow .. a great hall
//
// Morph and Spawn open the lattice, Warp and Turbulence bend the way, Fractal adds forks, Front layer widens the pipe near by,
// Back layer lights the space outside, Detail the steps of the search.
//
// Written from the mathematics; no code was taken from any published shader.

#define TU_TAU 6.2831853
#define TU_STEPS 100
#define TU_STEP 5.0        // from one joint to the next

vec3 gInk[12];
float gWide;       // the pipe's radius
float gSwell;
float gRun;
float gLace;       // how far the tiles have opened
float gTwist;
float gBend;
float gBendAt;
float gLean;       // a side road's angle
float gSide;       // its width
float gFine;       // how many sizes of tile
int gForks;
vec3 gEye;
float gClear;
// what map() met
vec2 gPlace;       // along and round the road
float gPipe;       // the road's radius there
float gSeam;       // how near the next road's wall is
float gAge;        // 0 the main road, 1 a side road, 2 ...
float gStep;       // which joint
float gFoot;       // a pixel's width out there
float gOpen;       // 0 in the pipe .. 1 in the dome
vec3 gMiddle;      // the dome's
float gWind;       // how far the dome's branches are wound, and
float gRound;      // turned
float gLimb;       // how thick they are
float gOn;         // what was met: 0 the pipe, 1 the dome's wall, 2 a branch
float gBody;       // the signed distance to the bare roads

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}
vec2 course(float z) { return gBend * vec2(sin(0.19 * z + gBendAt), 0.8 * cos(0.143 * z + 1.3 * gBendAt)); }

/** Was the number at this step odd? Read upward from 1 to 27. */
float odd(float k) {
    int i = int(mod(k, 70.0));
    uint b = i < 32 ? 0x9e2a2708u : (i < 64 ? 0xd6ef4edfu : 0x37u);
    return float((b >> uint(i % 32)) & 1u);
}

struct Tile { float vein; float edge; float number; float lift; float level; vec2 at; float size; };

/** The tile at `along`, `round_` of a road `wide` wide: every tile carries two, half as large, up to the ring. */
Tile tile(vec2 place, float wide) {
    Tile t;
    float half_ = 0.5 * TU_STEP;
    float w = abs(mod(place.x, TU_STEP) - half_);
    w = max(half_ - w, 0.004) / half_;                        // 0 at the ring, 1 half way between two
    float l = -log2(w);
    float n = min(floor(l), 7.0);
    float y = l - n;
    y = n > 6.5 ? 0.5 : 2.0 - exp2(1.0 - y);                  // 0 where it stands .. 1 where it carries
    float count = 3.0 * exp2(n);
    float a = place.y / TU_TAU * count;
    float c = floor(a);
    float x = 2.0 * (a - c) - 1.0;
    float bow = 0.5 * y * y * (3.0 - 2.0 * y);
    float tall = 0.5 * half_ * exp2(-n), broad = 0.5 * TU_TAU * wide / count;
    t.vein = abs(abs(x) - bow) * broad;
    t.edge = min((1.0 - abs(x)) * broad, min(y, 1.0 - y) * tall);
    t.number = exp2(n) * 4.0 + mod(c, count) + 3.0 * floor(place.x / TU_STEP);
    t.level = n;
    t.at = vec2(x, y);
    t.size = min(tall, 2.0 * broad);
    return t;
}

#define TU_CROWN 0.30      // each ring of the dome is this power of two narrower than the last
#define TU_RIM 2.60        // where the branches end in dust, from the crown

/** The dome's tile: rings round the crown, each with twice as many as the last. x along, y round. */
Tile crown(vec2 q, float wide) {
    Tile t;
    float w = clamp(1.0 - q.x / TU_RIM, 0.003, 1.0);
    float l = -log2(w) / TU_CROWN, n = floor(l);
    float y = (1.0 - w * exp2(TU_CROWN * n)) / (1.0 - exp2(-TU_CROWN));
    float count = 5.0 * exp2(n);
    float a = q.y / TU_TAU * count, c = floor(a), x = 2.0 * (a - c) - 1.0;
    float bow = 0.5 * y * y * (3.0 - 2.0 * y);
    float broad = 0.5 * TU_TAU * wide * max(sin(q.x), 0.02) / count;
    float tall = wide * TU_RIM * exp2(-TU_CROWN * n) * (1.0 - exp2(-TU_CROWN));
    t.vein = abs(sqrt(x * x + 0.004) - bow) * broad;
    t.edge = min((1.0 - abs(x)) * broad, min(y, 1.0 - y) * tall);
    t.number = exp2(min(n, 9.0)) * 4.0 + mod(c, count);
    t.level = n;
    t.at = vec2(x, y);
    t.size = min(tall, 2.0 * broad);
    return t;
}

/** The dome: a net of branches hanging free, and three steps behind it the wall with more of them, wound the other way. */
float dome(vec3 world) {
    vec3 q = world - gMiddle;
    float r = length(q), from = acos(clamp(q.z / max(r, 1e-3), -1.0, 1.0));
    bool net = r < 8.3;
    float wide = net ? 7.0 : 10.0;
    float lev = -log2(clamp(1.0 - from / TU_RIM, 0.003, 1.0)) / TU_CROWN;
    gPlace = vec2(from, atan(q.y, q.x) + (net ? 1.0 : -0.7) * (gWind * lev + gRound) + (net ? 0.0 : 0.5));
    gPipe = wide;
    gStep = lev;
    gSeam = 9.0;
    gBody = 9.0;
    gAge = 0.0;
    Tile t = crown(gPlace, wide);
    // Thinner with every fork, without a step.
    float limb = gLimb * exp2(-0.50 * lev) * (net ? 1.0 : 0.75);
    limb *= 1.0 + gSwell * 1.5 * sin(2.2 * lev - gRun);
    float slant = 1.0 / sqrt(1.0 + 0.5 * gWind * gWind);
    float v = t.vein * slant;
    float fine = limb / gFoot;
    if (net) {
        gOn = 2.0;
        float h = r - wide + 0.35 * sin(3.0 * from - gRun * 0.5);
        float d = length(vec2(v, h)) - limb * smoothstep(0.5, 2.5, fine);
        return min(d * 0.62, 8.35 - r);
    }
    float h = wide - r;
    float branch = length(vec2(v, h)) - limb;
    float seam = smoothstep(0.03 * t.size + 0.01, 0.0, t.edge) * smoothstep(5.0, 14.0, t.size / gFoot);
    float wall = h + 0.05 * min(t.size, 1.0) * seam;
    float k = clamp(0.5 + 0.5 * (branch - wall) / (0.6 * limb + 0.01), 0.0, 1.0);
    gOn = k > 0.5 ? 1.0 : 2.0;
    return mix(branch, wall, k) * 0.62 - 0.3 * limb * k * (1.0 - k);
}

float map(vec3 world) {
    float whole = 1e3;
    if (gOpen > 0.001) whole = dome(world);
    if (gWide > 11.5) return max(whole, gClear - length(world - gEye));
    vec2 domePlace = gPlace; float domePipe = gPipe, domeStep = gStep, domeOn = gOn;
    gOn = 0.0;
    vec3 p = world;
    p.xy -= course(p.z);
    // The road we are on.
    float swell = 1.0 + gSwell * sin(1.1 * p.z - gRun);
    float wide = gWide * swell;
    float d1 = length(p.xy) - wide, d2 = 1e3;
    gPlace = vec2(p.z, atan(p.y, p.x) + 0.35 * p.z);
    gPipe = wide;
    gAge = 0.0;
    float k0 = floor(p.z / TU_STEP);
    gStep = k0;
    // And those that came in at the last joints.
    for (int m = 0; m < 3; m++) {
        float k = k0 - float(m);
        float az = 2.3999632 * k + 3.1415927 * odd(k) + gBendAt;
        float ca = cos(az), sa = sin(az), cl = cos(gLean), sl = sin(gLean);
        vec3 q = p - vec3(0.0, 0.0, TU_STEP * k);
        vec3 l = vec3(cl * (ca * q.x + sa * q.y) - sl * q.z, -sa * q.x + ca * q.y, sl * (ca * q.x + sa * q.y) + cl * q.z);
        if (l.z < -gSide * 1.5 || gSide < 0.02) continue;
        float r = gSide, len = 4.4, from = TU_STEP * k;
        for (int g = 0; g < 5; g++) {
            bool last = g + 1 >= gForks;                          // the youngest run out in long thin tips
            float far = last ? len * 2.6 : len;
            float u = clamp(l.z, 0.0, far);
            float rr = r * mix(1.0, last ? 0.05 : 0.80, u / far);
            float d = length(vec3(l.xy, l.z - u)) - rr;
            if (d < d1) {
                d2 = d1;
                d1 = d;
                gPlace = vec2(l.z + from, atan(l.y, l.x) + 0.35 * l.z);
                gPipe = rr;
                gAge = float(g + 1);
                gStep = k;
            } else d2 = min(d2, d);
            if (last) break;
            // It forks, and its forks fork across.
            l.z -= len;
            l.x = abs(l.x);
            l = vec3(0.8910065 * l.x - 0.4539905 * l.z, l.y, 0.4539905 * l.x + 0.8910065 * l.z);
            l.xy = l.yx;
            from += len;
            r *= 0.80 * 0.86;
            len *= 0.86;
        }
    }
    float h = max(0.45 - abs(d1 - d2), 0.0) / 0.45;
    float body = d1 - 0.45 * 0.25 * h * h;
    gSeam = d2 - d1;
    gBody = body;
    // The wall has a thickness; near it the tiles are raised and opened.
    float d = abs(body - 0.07) - 0.07;
    if (d < 0.16) {
        Tile t = tile(vec2(gPlace.x, gPlace.y + gTwist * sin(gPlace.x * TU_TAU / TU_STEP)), gPipe);
        float s = t.size, seen = smoothstep(9.0, 24.0, s / gFoot);      // too small to see: smooth wall
        float vein = smoothstep(0.10 * s + 0.01, 0.0, t.vein), rim = smoothstep(0.07 * s + 0.006, 0.0, t.edge);
        float raise = max(vein, 0.75 * rim) * 0.09 * min(s, 1.0) * seen * smoothstep(gFine + 0.5, gFine - 0.5, t.level);
        float here = clamp(gLace * 1.6 - 0.22 * t.level, 0.0, 1.0) * seen;
        float open_ = min(t.edge, t.vein) - s * mix(0.60, 0.075, here);
        d = max(d - raise, min(open_, 0.2) * step(0.001, here));
    }
    d *= 0.72;
    if (whole < d) { d = whole; gPlace = domePlace; gPipe = domePipe; gStep = domeStep; gOn = domeOn; gSeam = 9.0; gAge = 0.0; }
    return max(d, 0.72 * (gClear - length(world - gEye)));
}

/** Outside: the same rule let loose on the complex plane, a line of bulbs, one for every number. */
vec3 outside(vec3 d, float t) {
    vec2 z = vec2(3.0 + 2.2 * atan(d.x, d.z) + 0.10 * t, 0.62 * d.y / (0.35 + length(d.xz)));
    z += 0.10 * sin(2.3 * z.yx + vec2(0.31, -0.23) * t);
    float sum = 0.0, trap = 9.0, turn = 0.0;
    for (int i = 0; i < 7; i++) {
        float ch = exp(clamp(3.14159265 * z.y, -8.0, 8.0)), sh = 0.5 * (ch - 1.0 / ch);
        ch = 0.5 * (ch + 1.0 / ch);
        vec2 c = vec2(cos(3.14159265 * z.x) * ch, -sin(3.14159265 * z.x) * sh);
        vec2 a = vec2(2.0, 0.0) + 5.0 * z;
        z = 0.25 * (vec2(2.0, 0.0) + 7.0 * z - vec2(a.x * c.x - a.y * c.y, a.x * c.y + a.y * c.x));
        float m = length(z), w = exp(-0.55 * m);
        sum += w;                                             // smooth, however fast it runs away
        turn += w * sin(1.7 * z.x + 2.3 * z.y);
        trap = min(trap, abs(z.y) + 0.15 * abs(fract(z.x) - 0.5));
        if (m > 40.0) break;
    }
    float e = 0.5 + 0.5 * cos(TU_TAU * (1.6 * sum + 0.5 * turn) - 0.5 * t);
    e *= e;
    vec3 c = ink(0.02 + 0.13 * sum + 0.1 * turn) * (0.02 + 0.13 * e) + ink(0.44 + 0.05 * sum) * 0.5 * pow(e, 12.0);
    return c + ink(0.55 + 0.08 * sum) * 0.6 * exp(-14.0 * trap);
}

/** How many steps the number needs to fall to 1. */
float steps(float number) {
    int n = int(number), s = 0;
    for (int i = 0; i < 40; i++) {
        if (n < 2) break;
        n = (n & 1) == 1 ? (3 * n + 1) / 2 : n / 2;
        s++;
    }
    return float(s);
}

/** The fall of a number written out: a row a step, a column a binary digit. 0 or 1 at `at`, soft edged. */
float written(float number, vec2 at, float blur, out float row) {
    vec2 g = vec2((at.x * 0.5 + 0.5) * 11.0, (1.0 - at.y) * 9.0);
    row = floor(g.y);
    int n = int(number) * 7 + 27;
    for (int i = 0; i < 9; i++) {
        if (i >= int(row)) break;
        n = (n & 1) == 1 ? (3 * n + 1) / 2 : n / 2;
    }
    int bit = (n >> int(clamp(10.0 - floor(g.x), 0.0, 10.0))) & 1;
    vec2 q = abs(fract(g) - 0.5);
    float d = max(q.x, q.y) + 0.35 * min(q.x, q.y);
    return float(bit) * smoothstep(0.42 + blur, 0.42 - blur - 0.06, d);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(0.7 * neonSparkle() + 0.35 * sndLevel(SND_TREBLE_ATT), 1.1) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    float jump = 2.0 * k0;

    float tone = 0.80 + 0.8 * (k3 - 0.5) + 0.19 * sect - 0.045 * climb + 0.018 * clock.y + 0.08 * SND_CHORD_HUE + 0.42 * drop;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.14 * sin(TU_TAU * x) + 0.44 * smoothstep(0.32, 0.46, x) * smoothstep(0.84, 0.68, x);
        vec3 c = 0.5 + 0.5 * cos(TU_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    gWide = mix(0.85, 1.75, k5) * (1.0 + 0.15 * uFrontLayer);
    gSwell = 0.07 * jump + 0.20 * jump * bass;
    gRun = 2.2 * clock.x;
    gLace = clamp(0.30 * smoothstep(0.3, 1.2, climb) + 0.35 * smoothstep(1.5, 4.0, climb) + drop + 0.7 * neonForm() + 0.7 * uSpawn, 0.0, 1.0);
    gTwist = 2.2 * (k2 - 0.5) + 0.30 * sin(0.3 * clock.y) + 0.35 * snare;
    gBend = 2.0 + 1.4 * neonFlow() + 0.8 * neonChaos();
    gBendAt = 0.45 * sect;
    gLean = mix(0.55, 1.05, k4) + 0.12 * (mids - 0.5);
    gSide = gWide * mix(0.50, 0.95, k4);
    gFine = mix(0.6, 8.0, smoothstep(0.0, 0.6, k1));
    gForks = 4 + int(uFractal + 0.5);

    float gone = 0.75 * clock.x + 0.45 * clock.y;
    float z = gone;
    float round_ = 0.36 * clock.y + 0.45 * sect + 0.7;
    float out_ = drop * drop * (3.0 - 2.0 * drop);
    gOpen = out_;
    // The pipe bursts: its wall flies outward past the dome's.
    float burst = smoothstep(0.02, 0.75, out_);
    gSide *= 1.0 - smoothstep(0.0, 0.25, out_);
    float inner = gWide;
    gWide *= 1.0 + 14.0 * burst * burst;
    gWind = 0.50 + 0.9 * (k2 - 0.5) + 0.16 * sin(0.31 * clock.y) + 0.10 * snare;
    gRound = 0.34 * clock.y;
    gLimb = mix(0.20, 0.50, k4);
    vec2 aside = vec2(sin(round_), cos(round_));
    // Within the dome we swing wide, now near the crown, now far under it.
    vec3 axis = vec3(course(z), z);
    float near_ = 0.5 + 0.5 * sin(1.05 * clock.x + 0.5);
    vec3 swing = vec3(2.6 * aside * vec2(1.0, 0.8), 0.0);
    vec3 ro = axis + mix(vec3(aside * 0.34 * inner, 0.0), swing, out_);
    gMiddle = axis + vec3(0.0, 0.0, mix(5.4, 0.8, near_) * mix(0.55, 1.05, k5));
    gEye = ro;
    gClear = mix(0.25, 0.8, out_);
    float ahead = 2.6;
    vec3 at = vec3(course(z + ahead) + aside * 0.55 * sin(0.4 * clock.x) * inner, z + ahead);
    // Up to the crown, and a little past it.
    vec3 toward = gMiddle + vec3(-3.2 * aside.y + 2.4 * sin(0.8 * clock.x), 3.0 * aside.x + 1.6 * cos(0.7 * clock.x), 7.0);
    vec3 fw = normalize(mix(normalize(at - ro), normalize(toward - ro), out_));
    float bank = 0.5 * sin(0.19 * z + gBendAt) + 0.4 * sin(0.21 * clock.y);
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.0), fw));
    vec3 up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float focal = uCamFocal * mix(0.55, 0.50, out_) * mix(0.8, 1.0, narrow) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.4 / (uResolution.y * max(focal, 0.2));
    float pitch = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.6 * rt + (0.3 + 0.8 * pitch) * up - 0.35 * fw);

    float t = 0.05;
    bool hit = false;
    int tap = 0, used = 0;
    vec3 n = vec3(0.0);
    vec2 place = vec2(0.0);
    float on = 0.0, pipe = 1.0, seam = 1.0, age = 0.0, joint = 0.0, body = 0.0;
    vec3 glow = vec3(0.0);
    float front = 16.0 * (1.0 - kick);
    float charge = jump * smoothstep(0.02, 0.3, kick);
    int most = int(clamp(uSteps, 40.0, float(TU_STEPS)));
    for (int i = min(int(uLife), 0); i < TU_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        gFoot = px * t + 0.0005;
        float d = map(ro + rd * t + o * max(0.7 * px * t, 0.0015));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        if (gOn > 1.5) glow += ink(0.50 + 0.02 * gStep) * min(d, 0.2) * exp(-16.0 * d) * (0.02 + 0.6 * charge * exp(-1.5 * (gStep - 9.0 * (1.0 - kick)) * (gStep - 9.0 * (1.0 - kick))));
        else glow += ink(0.45 + 0.1 * gAge) * exp(-7.0 * abs(gSeam)) * exp(-6.0 * abs(gBody)) * min(d, 0.2) * exp(-0.10 * t);
        if (d < 0.6 * px * t + 0.0004 || i >= most) {
            if (t > 24.0) break;
            hit = true;
            place = gPlace; on = gOn; pipe = gPipe; seam = gSeam; age = gAge; joint = gStep; body = gBody;
            continue;
        }
        if (t > 24.0) break;
        t += d;
    }
    vec3 look = rd;
    float big = 1.0;
    if (hit) n = normalize(n + 1e-6);
    else {
        // Past everything stands the wall of a far larger road, that this whole tree grows in.
        vec2 e = ro.xy - course(z), v = rd.xy;
        float vv = max(dot(v, v), 1e-4), ev = dot(e, v), wide = 15.0;
        t = (-ev + sqrt(max(ev * ev + vv * (wide * wide - dot(e, e)), 0.0))) / vv;
        big = wide / gWide;
        vec3 q = vec3(e + v * t, z + rd.z * t);
        n = vec3(-q.xy / wide, 0.0);
        place = vec2(0.3 * z + q.z / big, atan(q.y, q.x) + 0.35 * q.z / big);
        pipe = gWide; seam = 9.0; age = 2.0; used = 8;
    }
    {
        look = reflect(rd, n);
    }
    vec3 env = outside(look, clock.x) * mix(0.8, 1.35, out_);
    vec3 col;
    {
        Tile w;
        if (on > 0.5) w = crown(place, pipe);
        else w = tile(vec2(place.x, place.y + gTwist * sin(place.x * TU_TAU / TU_STEP)), pipe);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0), fr = 0.05 + 0.9 * pow(1.0 - ndv, 4.0);
        float lit = max(dot(n, key), 0.0);
        float ao = clamp(1.25 - float(used) / 75.0, 0.2, 1.0);
        float s = w.size, f = px * t / (big * max(ndv, 0.25));
        float seen = smoothstep(0.6, 0.12, f / s) * smoothstep(gFine + 0.5, gFine - 0.5, w.level);
        float fall = steps(w.number);
        float note = sndChroma(mod(fall, 12.0));
        note = note * note * live;
        float hue = 0.03 * mod(fall, 12.0) + 0.30 * step(0.5, mod(fall, 2.0)) * 0.5 + 0.10 * age;
        vec3 own = ink(hue);
        float wave = charge * exp(-0.5 * (t - front) * (t - front));
        // Within a tile the lines of its two children, again and again, and its number's whole fall.
        float q = min(w.edge, w.vein) / s;
        float r = abs(fract(q * mix(5.0, 14.0, k1) - 0.3 * clock.z) - 0.5) * 2.0;
        r = mix(smoothstep(0.35, 0.65, r), 0.5, smoothstep(0.1, 0.4, f / s * 10.0));
        own = mix(own, ink(hue + 0.16), 0.5 + 0.5 * sin(2.6 * w.at.x + 3.0 * w.at.y + 0.5 * clock.y));
        vec3 c = own * (0.03 + 0.42 * lit) * mix(0.75, mix(0.40, 0.0, k1) + r, min(4.0 * k1, 1.0)) * mix(0.8, 1.0, seen);
        c += own * (0.75 * note + 0.35 * wave) * seen;
        float row, fine = clamp(f / s * 7.0, 0.0, 0.4);
        float mark = written(w.number, w.at, fine, row) * smoothstep(0.4, 0.15, fine) * smoothstep(0.06, 0.14, q) * smoothstep(0.05, 0.75, k1) * mix(0.8, 1.25, k1);
        float falls = 0.5 + 0.5 * cos(TU_TAU * (row / 9.0) - 2.4 * clock.x + 1.7 * w.number);
        c = mix(c, ink(hue + 0.12 + 0.03 * row) * (0.10 + 0.55 * lit + 0.55 * falls * falls * falls * (0.4 + note) + 0.8 * wave), min(0.95 * mark, 1.0));
        float vein = smoothstep(0.075 * s + 1.2 * f, 0.03 * s, w.vein) * seen, rim = smoothstep(0.05 * s + 1.2 * f, 0.015 * s, w.edge) * seen;
        float beat = 0.5 + 0.5 * cos(TU_TAU * (w.level + w.at.y) * 0.5 - 1.6 * clock.x);
        if (on > 0.5) { vein = 0.0; c *= 0.55; }
        c = mix(c, ink(hue + 0.42) * (0.10 + 0.5 * lit), max(vein, rim) * 0.7);
        c += ink(0.42 + 0.02 * w.level) * vein * (0.30 + 0.5 * beat * beat + 1.6 * wave);
        // At the ring the tiles run out in light.
        c = mix(c, ink(0.47 + 0.05 * age) * (0.30 + 0.35 * beat + 0.4 * hat + wave), on > 0.5 ? 0.0 : 0.8 * smoothstep(4.0, 6.5, w.level));
        if (on > 1.5) {
            // A branch: one smooth colour that turns along the whole tree, and light running up it from the crown.
            float run = 0.5 + 0.5 * cos(TU_TAU * 0.5 * joint - 1.8 * clock.x);
            float shot = charge * exp(-1.2 * (joint - 9.0 * (1.0 - kick)) * (joint - 9.0 * (1.0 - kick)));
            vec3 bark = ink(0.46 + 0.052 * joint + (pipe > 8.0 ? 0.30 : 0.0));
            c = bark * (0.03 + 0.55 * lit * lit + 0.22 * run * run * run + 1.0 * shot) * (pipe > 8.0 ? 0.45 : 1.0)
                + ink(0.02 + 0.052 * joint) * pow(1.0 - ndv, 3.0) * (0.20 + 0.6 * hat);
        }
        // Where two roads meet.
        c += ink(0.48 + 0.1 * age) * exp(-abs(seam) * 14.0) * (0.35 + 0.8 * hat + wave);
        c += env * fr * (1.0 - 0.7 * out_);
        c += mix(own, vec3(1.0, 0.95, 0.88), 0.6) * pow(max(dot(look, key), 0.0), 30.0) * (0.4 + 0.5 * hat) * (on == 1.0 ? 0.25 : 1.0);
        c *= ao;
        float mist = hit ? 1.0 - exp(-0.0055 * t * t * (1.0 - 0.80 * out_)) : 1.0 - exp(-0.0008 * t * t);
        vec3 air = mix(ink(0.42) * (0.20 + 0.25 * bass), ink(0.05) * 0.03 + 0.12 * env, out_);
        col = mix(c * (hit ? 1.0 : (0.45 + 0.35 * out_) * (1.0 + uBackLayer)), air, clamp(mist, 0.0, 0.95));
    }
    col += 0.9 * glow / (1.0 + 1.5 * max(glow.r, max(glow.g, glow.b)));
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.85 * neonGlow()), 1.0);
}
