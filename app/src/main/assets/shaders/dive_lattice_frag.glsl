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
//#include lib_dive

// Dive Lattice: a slalom through a city that hangs in space, built of crosses built of crosses.
//
// Family: Vicsek's fractal, a cross of crosses of crosses, and hyperboloids ruled by straight lines.
//
// THE STATIONS stand where the ways meet. Mostly they are stars: six long metal spires and twelve short ones round a cut
// stone, on every long spire another such star, turned about its arm, and on those another (ltMap). Each stands askew in
// its own way and its arms curl.
// THE TOWERS rise in their place while a song builds: straight round ribs, leaning both ways, that together make one
// curved body, a hyperboloid like Shukhov's; within it a fluted body, wound, with the same net cut through it.
// THE GIRDERS between them are girders made of girders: four rails and their braces, each rail four rails again. A line
// of light runs in the heart of each.
// THE FLIGHT swings from one shaft of the city to the next through the open squares, banking like something with weight.
//
// ---- audio ------------------------------------------------------------------
//
//   notes        traffic: each line of light carries the pulses of one note
//   bass         girders swell
//   kick         a shell of light runs out through the city and shakes it as it passes
//   snare        the small stars jump out along the spires and slide back
//   mids         lean the flight, twist the shafts
//   hats         glints on metal and stone
//   build        a bar to a stage: stars close to stones, slim towers rise, broaden at the foot, draw in at the waist and flare
//   drop         the towers burst into stars and the city rolls up into a wheel about us, streets overhead, and we fall along inside it
//   section      other colours, another build of station
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Shock          how hard the kick shakes it, how bright the traffic
//   TEXTURE  Filigree       bare spires and beams .. stars on stars on stars
//   FLOW     Slalom         straight down one shaft .. wild swings from shaft to shaft
//   TONE     Light          steel by day .. neon by night, and through the hues
//   BUILD    Branches       tight stars .. stars spreading into sprays
//   SPACE    Blocks         a cramped yard .. a vast, airy city
//
// Speed runs the clocks. Morph opens the stars and widens the towers, Warp twists the shafts, Turbulence turns the small stars, Intensity the
// light. Spawn makes the stations grow, Fractal adds a generation, Front layer the girders, Back layer the haze.
//
// Written from scratch; no code was taken from any published shader.

#define LT_TAU 6.2831853
#define LT_STEPS 96
#define LT_INKS 12
#define LT_CELL 6.0
#define LT_ROLL 11.459156      // the wheel: twelve cells round

vec3 gInk[LT_INKS];
float gScale;
vec3 gAt;          // where the eye is in the city
float gRoll, gTwist;
float gGirth;
float gSize;       // a station's half width
vec3 gArm;         // how far the arms reach: out, sideways, and the third way
float gGrow;       // how much smaller each generation
float gGens;
float gTower;      // how far the towers have risen
float gWaist, gFlare, gKnee;   // a tower's narrowest radius, how fast it widens from there, and how high that is
float gOpen;       // how much is cut out of its body
float gRingAt, gRingOn;
float gSwim;
float gStar;       // 1 the stations are stars of stars, 0 they are towers
float gSwirl;      // how far a star's arms curl
float gSway;
float gBlade;      // how broad the spires are
mat2 gTurn;        // each generation turned about its arm
vec3 gCut;         // the crystals' cut: six, twelve and eight faces
float gFine;       // a pixel, here

// What the field last found.
float gWhat;       // 0 a stone, 1 a girder, 2 the light in it, 3 a spire, 4 a tower's ribs, 5 its body
float gEdge;       // how near an edge; in a tower, how far out from its middle
float gRun;        // along the girder
float gGen;
vec3 gSeed;
vec3 gQ;

mat2 ltTurn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float ltHash(vec3 c) { return fract(sin(dot(c, vec3(12.71, 31.17, 47.53))) * 4375.85); }

vec3 ltDown(vec3 a) {
    if (a.y > a.x) a.xy = a.yx;
    if (a.z > a.x) a.xz = a.zx;
    if (a.z > a.y) a.yz = a.zy;
    return a;
}

/** Where the slalom is after z: it changes shafts only half way between the cross streets. */
vec2 ltPath(float z, float wide) {
    float x = cos(LT_TAU * (z + 3.0) / 24.0);
    float y = cos(LT_TAU * (z + 3.0) / 48.0);
    return 3.0 + 3.0 * wide * vec2(x / sqrt(0.12 + x * x) - 1.0, 1.0 - y / sqrt(0.08 + y * y)) * vec2(1.0, 1.0);
}

float ltMap(vec3 p) {
    float slack = 1.0;
    float clear = 0.32 * gScale - length(p);
    float shell = length(p) - gRingAt;
    float hit = gRingOn * exp(-0.5 * shell * shell);
    // The drop rolls the city up about a line above us; everything twists down the way.
    float r = length(p.xy);
    p.xy = ltTurn(gTwist * p.z) * p.xy;
    slack *= 1.0 + abs(gTwist) * r;
    if (gRoll > 0.001) {
        float R = LT_ROLL * gScale / gRoll;
        vec2 c = vec2(p.x, R - p.y);
        float l = length(c);
        slack *= max(1.0, R / max(l, 0.3 * R));
        p.xy = vec2(atan(c.x, c.y) * R, R - l);
    }
    vec3 q = p / gScale + gAt;
    q += 0.10 * hit * sin(q.yzx * 5.0);
    vec3 cell = floor(q / LT_CELL + 0.5);
    vec3 v = q - LT_CELL * cell;
    gQ = q;
    vec3 a = ltDown(abs(v));

    // The girder: along the longest way from the crossing; four rails, their braces, and each rail again.
    vec3 w = abs(v);
    float al = a.x;
    vec2 u = a.yz;
    float W = gGirth * (1.0 + 0.8 * hit);
    if (w.y >= al) W *= 1.0 - 0.50 * gTower;
    float d = 1e3;
    gWhat = 1.0;
    gGen = 0.0;
    float box = max(a.y, a.z) - 1.15 * W;
    if (box > 0.35) { d = box; gEdge = 1.0; }
    else {
        float heart = length(a.yz) - 0.20 * W;
        for (int k = 0; k < 2; k++) {
            float t = 0.22 * W;
            u = abs(u);
            float s = 1.7 * W;
            float n = al - s * floor(al / s + 0.5);
            float out_ = max(u.x, u.y), in_ = min(u.x, u.y);
            float frame = max(abs(n), abs(out_ - 0.85 * W)) - max(0.55 * t, gFine);
            float brace = max(abs(out_ - 0.85 * W), abs(abs(n) - 0.5 * s + 0.5 * s * in_ / W) * 0.72) - max(0.35 * t, gFine);
            // Before its gaps are under two pixels a truss closes to a plain bar.
            d = min(d, max(min(frame, brace) - 1.2 * W * smoothstep(0.6, 1.5, gFine / t), out_ - 1.1 * W));
            u = u - 0.85 * W;
            W = 1.0 * t;
        }
        vec2 e = abs(u) - W;
        float rail = max(e.x, e.y);
        if (rail < d) { d = rail; gGen = 1.0; }
        gEdge = abs(e.x - e.y) / W;
        if (heart < d) { d = heart; gWhat = 2.0; }
    }
    gRun = al;
    gSeed = cell;

    // The tower: straight round ribs, leaning both ways, that together make one curved body (a hyperboloid); inside it a
    // fluted body wound the same way, with the same net cut through, and in its heart the girder with its light.
    if (gTower > 0.0) {
        float y = abs(v.y), dy = y - gKnee;
        float rr = length(v.xz);
        float R = sqrt(gWaist * gWaist + gFlare * gFlare * dy * dy);
        float lip = 1.0 / sqrt(1.0 + gFlare * gFlare);
        float away = max((rr - R - 0.12) * lip, y - 3.1 * gTower);
        if (away > 0.35) { if (away < d) { d = away; gWhat = 4.0; gEdge = 1.0; } }
        else {
            float h = ltHash(mod(cell, 8.0));
            float N = 10.0 + 2.0 * floor(2.99 * h);
            float st = LT_TAU / N;
            float way = h > 0.5 ? 1.0 : -1.0;
            float an = atan(v.z, v.x) + 6.0 * h;
            float lean = atan(gFlare * dy, gWaist);
            // Across a rib, not along the hoop.
            float ax = gWaist * gFlare * lip / R;
            float sn = sqrt(max(1.0 - ax * ax, 0.1));
            float hoop = 0.75 * abs(fract(y / 0.75 + 0.5) - 0.5);
            for (int k = 0; k < 2; k++) {
                float Rk = k == 0 ? R : 0.70 * R;
                float ak = an + way * gSway * (k == 0 ? 0.5 : -0.7);
                float la = abs(fract((ak - lean) / st) - 0.5) * st;
                float lb = abs(fract((ak + lean) / st) - 0.5) * st;
                float l = min(la, lb) * Rk * sn;
                float e;
                if (k == 0) {
                    float rad = (rr - Rk) * lip;
                    float t = 0.034 + 0.030 * R;
                    e = length(vec2(l, rad)) - max(t * (1.0 + 0.8 * hit), gFine);
                    e = min(e, length(vec2(hoop, rad)) - max(0.62 * t, gFine));
                } else {
                    float rad = (rr - Rk * (0.95 + 0.10 * sin(LT_TAU * 0.5 * fract((ak - lean) / st)))) * lip;
                    e = max(abs(rad) - max(0.022, gFine), (l - st * Rk * sn * (0.5 - 0.34 * gOpen)) * 0.9) * 0.8;
                }
                e = max(e, y - 3.1 * gTower) * 0.92;
                if (e < d) { d = e; gWhat = 4.0 + float(k); gEdge = rr / R; }
            }
        }
    }

    // The star: fold to the nearest arm, step out along it, grow, and again.
    float far = length(v) - 1.32 * gSize;
    if (gStar < 0.02 || far > 0.4) return max(min(d, gStar < 0.02 ? 1e3 : far) * gScale / slack, clear);
    float s = gSize;
    vec3 b = v / gSize;
    float gen = 0.0;
    float e = 1e3;
    float curl = 1.0;
    if (gStar > 0.0) {
        // A star stands askew of the girders, each its own way, and its arms curl.
        float h = LT_TAU * ltHash(mod(cell, 8.0));
        float l = length(b);
        b.xy = ltTurn(gStar * (0.66 + 0.30 * sin(gSway + h)) + gSwirl * l) * b.xy;
        b.yz = ltTurn(gStar * (0.55 + 0.30 * sin(0.8 * gSway + 1.7 * h))) * b.yz;
        curl = 1.0 / (1.0 + abs(gSwirl) * min(l, 1.4));
    }
    for (int k = 0; k < 4; k++) {
        float on = clamp(gGens - float(k), 0.0, 1.0);
        if (on <= 0.0) break;
        b = ltDown(abs(b));
        if (s < (k == 0 ? 2.0 : 9.0) * gFine) break;
        if (gStar > 0.0) {
            // Six long spires along the arms, twelve short ones between them, all running out to a point.
            float q1 = max(b.y, (b.y + b.z) * 0.70711) - (k == 0 ? 0.20 : 0.13) * gBlade * (1.0 - b.x / 1.25);
            float x2 = (b.x + b.y) * 0.70711, y2 = (b.x - b.y) * 0.70711;
            float q2 = max(max(y2, b.z), (y2 + b.z) * 0.70711) - (k == 0 ? 0.13 : 0.10) * gBlade * (1.0 - x2 / 0.80);
            float sp = (min(max(q1, b.x - 1.25), max(q2, x2 - 0.80)) + 0.2 * (1.0 - gStar)) * s * curl;
            if (sp < d) { d = sp; gWhat = 3.0; gGen = float(k); gEdge = 1.0; }
            // And a stone in its heart.
            float st = (max(b.x - 0.36, max(x2 - 1.1 * gCut.y, (b.x + b.y + b.z) * 0.57735 - 1.1 * gCut.z)) + 0.4 * (1.0 - gStar)) * s * curl;
            if (st < d) { d = st; gWhat = 0.0; gGen = float(k); gEdge = 1.0; }
        }
        vec3 arm = gArm * on;
        // Down to the nearest of the smaller ones, mirrored half way so that nothing jumps.
        gen += b.x > 0.5 * arm.x ? 1.0 : 0.0;
        // In a star there is none in the middle.
        b = mix(abs(b - 0.5 * arm) - 0.5 * arm, b - arm, gStar);
        float g = mix(1.0, gGrow, on);
        b *= g;
        s /= g;
        b.yz = gTurn * b.yz;
    }
    // What is left at the end is a crystal, its corners and edges cut.
    vec3 m = ltDown(abs(b));
    e = max(m.x - gCut.x, max((m.x + m.y) * 0.70711 - gCut.y, (m.x + m.y + m.z) * 0.57735 - gCut.z)) * s * curl;
    if (e < d) { d = e; gWhat = 0.0; gGen = gen; gEdge = 1.0; }
    return max(d * gScale / slack, clear);
}

/** What metal and glass have to mirror: long lights bent by one another, with dark between them. */
vec3 ltShine(vec3 d) {
    vec3 w = d * 1.5 + 0.55 * sin(d.zxy * 2.7 + vec3(1.0, 3.0, 5.0) + gSwim);
    float v = w.y + 0.7 * w.x - 0.5 * w.z;
    float b = abs(fract(1.1 * v) - 0.5) * 2.0;
    vec3 c = ink(0.06 + 0.24 * v) * (0.05 + 1.1 * b * b * b);
    float strip = abs(fract(0.8 * (w.x - w.y + 0.4 * w.z)) - 0.5) * 2.0;
    return c + mix(ink(0.55 + 0.1 * v), vec3(1.0, 0.95, 0.88), 0.6) * 1.5 * smoothstep(0.80, 0.97, strip);
}

/** The deep behind the city: the same crosses, drawn small on a sky of slow liquid. */
vec3 ltSky(vec3 d, float foot) {
    vec3 w = d * 1.6;
    w += 0.55 * sin(w.yzx * 2.1 + vec3(0.0, 2.0, 4.0) + gSwim);
    w += 0.30 * sin(w.zxy * 3.7 + vec3(1.0, 3.0, 5.0) - gSwim);
    float v = w.x + w.y * 0.7 - 0.5 * w.z;
    float b = abs(fract(0.9 * v) - 0.5) * 2.0;
    vec3 c = ink(0.08 + 0.15 * v) * (0.04 + 0.26 * b * b);
    c += ink(0.50 + 0.15 * v) * 0.30 * smoothstep(0.90, 0.99, b);
    vec3 a = abs(d);
    vec2 q = a.x > a.y && a.x > a.z ? d.yz / a.x : (a.y > a.z ? d.xz / a.y : d.xy / a.z);
    q *= 1.5;
    foot *= 3.0;
    for (int i = 0; i < 4; i++) {
        q = abs(q - 2.0 * floor(q * 0.5 + 0.5));
        if (q.y > q.x) q = q.yx;
        float l = abs(max(q.x - 0.94, min(q.x, q.y) - 0.32));
        c += ink(0.55 + 0.1 * float(i)) * 0.16 * smoothstep(0.05, 0.0, l) * smoothstep(0.050, 0.025, foot);
        foot *= 2.7;
        q = q * 2.7 - vec2(1.8, 0.0);
    }
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float here = clamp(SND_PRESENCE, 0.0, 1.0);
    float lightUp = clamp(0.4 + 0.6 * uIntensity, 0.0, 1.6);
    float push = 2.0 * k0 * lightUp;
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * here;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * here;
    float hat = clamp(max(SND_HAT_ENV, 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * here;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * here;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * here;
    vec3 clock = uSoundTimeSped;
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float swing = mod(SND_BAR_COUNT, 512.0) + smoothstep(0.0, 1.0, phase);
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.38 * climb);
    float drop = SND_IN_DROP;

    float tone = 0.58 + 0.9 * (k3 - 0.5) + 0.21 * SND_SECTION_GLIDE + 0.06 * climb + 0.33 * drop + 0.010 * clock.y + 0.08 * SND_CHORD_HUE;
    for (int i = 0; i < LT_INKS; i++) {
        float x = float(i) / float(LT_INKS);
        float t = tone + 0.12 * sin(LT_TAU * x) + 0.44 * smoothstep(0.35, 0.50, x) * smoothstep(0.85, 0.72, x);
        vec3 c = 0.5 + 0.5 * cos(LT_TAU * (vec3(0.0, 0.35, 0.65) + t));
        c = mix(c, c * c * 1.35, 0.8);
        gInk[i] = mix(c, pal(t), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // The city.
    gScale = mix(0.55, 1.45, k5) * (1.0 - 0.30 * drop);
    gGirth = mix(1.35, 0.65, k5) * (0.34 + 0.10 * push * (bass - 0.5) + 0.08 * tight) * (1.0 + 0.6 * uFrontLayer);
    float sec = 0.5 + 0.5 * sin(1.3 * SND_SECTION_GLIDE + 0.4);
    float stage1 = smoothstep(0.0, 1.0, climb), stage2 = smoothstep(1.0, 2.0, climb), stage3 = smoothstep(2.0, 3.0, climb), stage4 = smoothstep(3.0, 4.0, climb);
    float open_ = clamp(1.6 * (k4 - 0.5) + uMorph, -0.8, 1.0);
    float wave = sin(0.7854 * swing + 0.8);
    gArm = vec3(0.70, 0.0, 0.0);
    gArm.x += 0.07 * wave + 0.05 * open_ + 0.12 * snare * push;
    gArm.y = max(0.20 + 0.16 * sec + 0.17 * wave + 0.55 * open_, 0.0);
    gArm.y = mix(gArm.y, 0.30 + 0.42 * stage2 - 0.35 * stage4 + 0.3 * max(open_, 0.0), stage1);
    gArm.z = 0.72 * stage3 * (1.0 - 0.6 * stage4) + 0.4 * max(open_, 0.0);
    gArm = mix(gArm, vec3(0.74, 0.70 * (0.5 + 0.5 * wave), 0.0), drop);
    gArm = clamp(gArm, 0.0, 0.82);
    gStar = max(1.0 - smoothstep(1.3, 2.3, climb), smoothstep(0.0, 0.35, drop));
    gGrow = 2.75 + 0.25 * sin(0.3927 * swing) - 0.35 * max(open_, 0.0);
    // A star opens on its six arms alone; it is the knob that spreads them into plates.
    gArm = mix(gArm, vec3(0.74 + 0.45 * min(open_, 0.0) + 0.05 * wave + 0.10 * snare * push, 0.45 * max(open_, 0.0), 0.0), gStar);
    gGrow = mix(gGrow, 2.85 + 0.20 * sin(0.3927 * swing) - 0.30 * min(open_, 0.0), gStar);
    gBlade = 1.7 - 1.4 * k1 + 0.8 * max(k1 - 0.5, 0.0);
    gGens = clamp(0.6 + 3.2 * k1 + gStar * (1.8 * k1 - 0.4) + uFractal, 0.0, mix(4.0, 3.0, gStar));
    float cut = 0.5 + 0.5 * sin(0.7854 * swing + 2.0);
    gCut = mix(vec3(0.80, 0.98, 1.06), vec3(mix(0.34, 0.28, cut), mix(0.27, 0.32, cut), mix(0.31, 0.25, cut)), gStar);
    // Half way from star to tower they are neither: round-cut stones, all askew.
    float mid = 4.0 * gStar * (1.0 - gStar);
    gCut -= mid * vec3(0.0, 0.16, 0.24) * (1.2 - 0.5 * gStar);
    gSwirl = (0.40 * sin(0.3927 * swing + 1.0) + 0.5 * clamp(uWarp, 0.0, 1.5)) * gStar;
    gSway = 0.35 * clock.y;
    gSize = (1.85 + 0.55 * stage1 + 0.35 * stage3 + 0.35 * clamp(uSpawn, 0.0, 1.0)) * (1.0 + 0.10 * push * kick);
    gSize = mix(gSize, 2.40 * (1.0 + 0.10 * push * kick), gStar);
    gGirth *= 1.0 - 0.22 * gStar;
    gSize *= mix(1.30, 0.70, k5);
    // However it opens, a station leaves the shafts free.
    float room = mix(2.75, 2.15, smoothstep(0.0, 0.45, max(gArm.y, gArm.z))) / (gArm.x + 1.0 / gGrow);
    gSize = room - log(1.0 + exp(8.0 * (room - gSize))) / 8.0;
    gSize *= max(smoothstep(0.0, 0.55, gStar), 0.05);
    // Bar by bar the towers are slim, then broad at the foot, then drawn in at the waist, then flared.
    float stage5 = smoothstep(4.0, 5.0, climb);
    gTower = 1.0 - gStar;
    gKnee = 2.7 - 1.1 * stage4;
    gFlare = (0.42 + 0.24 * stage3 + 0.14 * stage4 + 0.18 * stage5) * (1.0 + 0.22 * open_);
    gWaist = 0.62 - 0.14 * stage4 + 0.05 * push * (bass - 0.6);
    float girth = mix(1.12, 0.82, k5);
    gFlare *= girth;
    gWaist *= girth;
    gOpen = clamp(0.25 + 1.2 * k1, 0.0, 1.0);
    gTurn = ltTurn(0.3 * clamp(uTurbulence, 0.0, 1.0) + gStar * (0.52 + 0.26 * sin(0.7854 * swing)) + 0.55 * mid);
    gRoll = drop;
    gTwist = (0.012 * sin(0.3927 * swing) + 0.03 * mids * k2 + 0.05 * clamp(uWarp, 0.0, 1.5) * sin(0.3 * clock.y) + 0.045 * tight * sin(1.5708 * climb) + 0.05 * drop * sin(0.7854 * swing)) / gScale;
    gRingAt = 30.0 * (1.0 - kick) * gScale;
    gRingOn = push * smoothstep(0.02, 0.3, kick);
    gSwim = 0.35 * clock.y;

    // The flight.
    float way = 1.9 * clock.x + 1.5 * clock.y;
    float z = mod(way, 48.0);
    float wide = clamp(2.2 * k2, 0.0, 1.0) * (1.0 - drop);
    gAt = vec3(ltPath(z, wide), z);
    vec2 ahead = ltPath(z + 2.2, wide) - gAt.xy;
    vec2 later = ltPath(z + 4.2, wide) - ltPath(z + 2.0, wide);
    gAt.xy += 0.55 * vec2(sin(0.5236 * swing), cos(0.6545 * swing)) * (0.1 + 0.9 * k2 + 1.4 * k2 * k2) * (1.0 - 0.7 * tight);
    vec3 ro = vec3(0.15 * clamp(uCamPos.xy, -1.5, 1.5), 0.8 * uCamDolly);
    // It noses gently about the shaft.
    vec2 look = 0.42 * vec2(sin(0.45 * clock.y), 0.8 * cos(0.37 * clock.y)) * (1.0 - 0.6 * tight);
    look += drop * vec2(0.0, 0.30);
    vec3 fw = normalize(vec3(ahead * 0.75 + 2.2 * look, 2.2));
    float bank = clamp(0.55 * (later.x - ahead.x), -0.9, 0.9) - 0.22 * ahead.x + 0.25 * sin(0.3927 * swing) * (0.3 + 0.7 * mids) + 0.12 * climb;
    bank = bank * (0.25 + 1.5 * k2) + 0.6 * drop * sin(0.3927 * swing + 0.6);
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.72, 0.52, drop) * exp2(0.8 - 1.6 * k5);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));

    float reach = 44.0 * gScale;
    int most = int(clamp(uSteps, 40.0, float(LT_STEPS)));
    float t = 0.05 + 0.1 * fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    float used = 0.0;
    float glow = 0.0;
    int tap = -1;
    float eps = 0.001;
    vec3 n = vec3(0.0), p = ro, seed = vec3(0.0);
    float what = 0.0, edge = 0.0, run = 0.0, gen = 0.0;
    vec3 lamp = vec3(0.0);
    for (int i = 0; i < LT_STEPS + 4; i++) {
        vec3 o = tap < 0 ? vec3(0.0) : (tap == 0 ? vec3(1.0, -1.0, -1.0) : (tap == 1 ? vec3(-1.0, -1.0, 1.0) : (tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0))));
        gFine = px * t / gScale;
        float d = ltMap((tap < 0 ? ro + rd * t : p) + o * eps);
        if (tap >= 0) {
            n += o * d;
            if (++tap > 3) break;
            continue;
        }
        if (d < px * t * (0.6 + 0.012 * used) + 0.0006) {
            p = ro + rd * t;
            what = gWhat; edge = gEdge; run = gRun; gen = gGen; seed = gSeed;
            eps = 0.6 * px * t + 0.0008;
            tap = 0;
            continue;
        }
        used += 1.0;
        t += d * 0.86;
        if (t > reach || i >= most) break;
    }
    vec3 sky = ltSky(rd, px) * (1.0 - 0.45 * gTower);
    vec3 fogc = sky * 0.8 + ink(0.08) * 0.10 + ink(0.52) * 0.22 * pow(max(dot(rd, fw), 0.0), 8.0);
    vec3 col = fogc;
    if (tap > 0) {
        n = unitOr(n, -rd);
        if (dot(n, rd) > 0.0) n = normalize(n - 1.05 * dot(n, rd) * rd);
        float fine = px * t / gScale;
        float h = ltHash(mod(seed, 8.0));
        float shell = length(p) - gRingAt;
        float ring = gRingOn * exp(-0.35 * shell * shell);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float note = sndChroma(floor(h * 11.99));
        note = note * note * here;
        vec3 neon = ink(0.55 + 0.60 * h);
        vec3 L = normalize(vec3(0.45, 0.75, -0.5));
        float dif = 0.5 + 0.5 * dot(n, L);
        float lampLit = 1.0 / (1.0 + 0.05 * t * t / (gScale * gScale));
        vec3 R = reflect(rd, n);
        if (what > 3.5) {
            // A tower, in two hues that lie close together: ribs of pale metal, a darker body, and dark in its depth.
            vec3 base = what < 4.5 ? mix(ink(0.24 + 0.05 * h), vec3(0.80, 0.74, 0.68), 0.22) : ink(0.03 + 0.05 * h);
            float lam = max(dot(n, L), 0.0);
            float deep = smoothstep(0.30, 1.0, edge);
            col = base * (0.07 + 1.05 * lam + 0.50 * ndv * ndv * lampLit) * (0.40 + 0.60 * deep);
            col += ltShine(R) * base * (0.30 + 0.9 * pow(1.0 - ndv, 4.0)) * (0.3 + 0.7 * deep);
            // The light in its heart shines on whatever faces it.
            col += ink(0.30) * (1.0 - deep) * (0.16 + 0.5 * note * lightUp * k0 * 2.0 + 0.4 * ring);
            col += vec3(1.0, 0.93, 0.82) * hat * 0.35 * pow(max(dot(R, L), 0.0), 16.0);
        } else if (what > 2.5 || what < 0.5) {
            // A star: metal spires, and at every end a stone.
            float fr = 0.05 + 0.95 * pow(1.0 - ndv, 5.0);
            vec3 shine = ltShine(R);
            float near = 0.45 + 0.75 * lampLit;
            if (what > 2.5) {
                vec3 tint = mix(ink(0.60 * h + 0.30 + 0.05 * gen), vec3(1.0, 0.82, 0.55), 0.45);
                col = tint * (shine * 1.35 + 0.10 + 0.75 * dif * dif * dif) * near + neon * 0.05;
            } else {
                vec3 body = ink(0.12 * gen + 0.60 * h);
                vec3 inside = ltShine(refract(rd, n, 0.62) + 0.35 * n);
                col = (shine * (fr + 0.12) + inside * mix(vec3(0.35), body * 1.8, 0.35 + 0.6 * k3)) * near;
                col += body * (0.24 + 0.55 * ndv * ndv * lampLit + (1.7 * note + 1.0 * ring) * lightUp * 2.0 * k0 * ndv);
                col += neon * pow(1.0 - ndv, 3.0) * 0.4;
            }
            col += vec3(1.0, 0.95, 0.88) * hat * 0.8 * pow(max(dot(R, L), 0.0), 12.0);
        } else if (what > 1.5) {
            // The line of light, and the traffic on it.
            float cars = 0.5 + 0.5 * cos(LT_TAU * (1.0 * run - 0.8 * clock.z + h));
            col = mix(neon, vec3(1.0, 0.95, 0.85), 0.04 + 0.16 * cars * cars) * mix(0.30, 1.0, smoothstep(0.5, 5.0, t / gScale)) * (0.35 + 0.35 * ndv + (1.8 * note + 1.2 * cars * cars * cars) * lightUp * (0.3 + 1.4 * k0) + ring);
        } else if (what > 0.5) {
            vec3 base = ink(0.04 + mix(0.45, 0.12, gTower) * h + mix(0.16, 0.08, gTower) * gen) * (1.0 - 0.40 * gTower);
            col = base * (0.14 + 1.05 * dif * dif) * (0.4 + 0.6 * ndv);
            col += base * 0.7 * lampLit * ndv;
            col += ink(mix(0.55, 0.28, gTower) + 0.1 * h) * smoothstep(0.30 + 20.0 * fine, 0.0, edge) * (0.22 + 0.9 * ring + 0.35 * hat);
            col += ltShine(R) * mix(vec3(1.0), base, 0.6) * (0.22 + 0.75 * pow(1.0 - ndv, 4.0));
        }
        float sp = max(dot(R, L), 0.0);
        col += vec3(1.0, 0.94, 0.85) * (0.4 * pow(sp, 30.0));
        col += neon * ring * 0.30;
        col *= clamp(1.12 - 0.011 * used, (what > 2.5 && what < 3.5) || what < 0.5 ? 0.75 : 0.30, 1.0);
        float fog = exp(-0.0022 * t * t / (gScale * gScale) * (1.0 + 1.2 * uBackLayer));
        col = mix(fogc, col, fog);
    }
    col *= 1.0 - 0.20 * smoothstep(0.7, 2.0, length(uv));
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, mix(1.25, 1.0, gTower)), 0.0);
    col = 1.0 - exp(-col * (1.7 + 0.2 * col));
    fragColor = vec4(grade(col), 1.0);
}
