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

// Lucid Tunnel: a throat whose wall is a chemistry that never settles: spiral waves, and in the eye of each more of them.
//
// Fractal family: the spiral waves of Belousov and Zhabotinsky, written down instead of simulated. A wave turns round a
// tip and winds outward; where the waves of two tips meet, both go out. Tips that turn opposite ways are mirror images,
// so mirrors make a whole wall of them, every front ending exactly on the line where its neighbour ends (ltWall). Round
// each tip lies a circle that is a mirror too, an inversion: in it stands the whole wall again, small and turned about, and in
// the circles of that wall again. The circles open from nothing, so new spirals are born out of the tips of the old.
//
// THE THROAT is a tube, a cone or a wide bowl by one angle; its wall is measured so that every tile stays square. The
// waves are carved: a steep front, a long slope behind it. A pair of filaments hangs down the middle.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       sends the waves out from the tips (its clock), and swells the wall into the throat
//   kick       a gulp: a ring that widens the throat runs away down it, all fronts alight where it passes
//   snare      opens the circles, a new brood shows in every eye
//   notes      light the slopes behind the fronts, each tile has its note
//   mids       carry us down the throat and screw it round
//   hats       sharpen and light the edge of every front
//   build      bar by bar the throat narrows, the circles open further, the tips rise to horns and all is wound tighter
//   drop       the throat is thrown open: a bowl of spirals on spirals, streaming out past us
//   section    how many arms a spiral has, tile after tile down the throat, and the colours
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Gulp         how far kick and bass move the wall
//   TEXTURE  Fronts       a few broad waves .. many fine ones with lines between
//   FLOW     Coil         a straight throat .. one that screws and swings
//   TONE     Reagent      the colours
//   BUILD    Brood        single spirals .. spirals full of spirals
//   SPACE    Funnel       a tube without end .. a wide open bowl
//
// Speed runs the clocks. Morph raises the tips, Warp bends the throat, Turbulence frets the fronts, Spawn opens the circles,
// Fractal adds a brood, Front layer deepens the relief, Back layer lifts the light at the far end.
//
// Written from scratch; no code was taken from any published shader.

#define LT_TAU 6.2831853
#define LT_PI 3.1415927
#define LT_STEPS 90
#define LT_INKS 12
#define LT_N 6.0

vec3 gInk[LT_INKS];
float gLean;      // how far the wall leans in: 0 a tube, towards a quarter turn a bowl
vec2 gCone;       // its sine and cosine
float gFlow;      // how far we have come
float gPhase;     // the waves' own time
float gScrew;
vec2 gBend;
float gEye0;      // how large the circles are
float gRise;      // how high the brood stands
float gHorn;
float gDeep;
float gSteep;     // how much shorter a stride must be on the slopes round a circle
float gWaves;
float gFret;
float gArms;
float gGulpAt;
float gGulpK;
float gSwell;
int gBroods;
float gHat;

// what ltMap() met
float gX;         // place on the wave: 0 at its front, 1 just before the next
float gSc;        // how many times smaller the tile is drawn
float gBrood;
float gR;         // from the tip
vec2 gTile;
float gRho;
float gRing;
float gPh;
float gUp;        // on a cliff: 0 at its foot, 1 at its lip

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** How far a point z above the wall at q is from it, where a tile is two wide. */
float ltWall(vec2 q, float z) {
    vec2 id = floor(0.5 * q + 0.5);
    gTile = id;
    // How many arms: it changes tile after tile, as a front of its own runs down the throat.
    float when_ = clamp(gArms - 0.12 * (id.x - gFlow * 0.5) , 0.0, 40.0);
    float which = floor(when_);
    float between = smoothstep(0.30, 0.70, when_ - which);
    float m1 = 1.0 + mod(which, 3.0), m2 = 1.0 + mod(which + 1.0, 3.0);
    float s = 1.0;
    float h = 0.0;
    gBrood = 0.0;
    float r = 0.0;
    float into = 1e3;     // in a circle all shrinks towards its middle: no stride may take in more than a part of the way there
    vec2 p = q;
    for (int i = 0; i < 5; i++) {
        p = 1.0 - abs(mod(p + 1.0, 4.0) - 2.0);
        r = length(p);
        if (i >= gBroods || r >= gEye0) break;
        // Into the circle: the wall again, inside out.
        float k = gEye0 * gEye0 / max(r * r, 1e-5);
        into = 0.45 * r / s;
        h += gRise * (1.0 / s - 1.0 / (s * k));
        p *= k;
        s *= k;
        gBrood += 1.0;
    }
    float a = atan(p.y, p.x) / LT_TAU;
    float w = gWaves * r - gPhase + gFret * sin(5.0 * p.x + 3.0 * p.y + gPhase);
    float x1 = fract(m1 * a - w), x2 = fract(m2 * a - w);
    // Steep in front, long behind.
    float still = gDeep * smoothstep(0.02, 0.22, r) / s;
    // Painted by the wave whose cliff stands here, or else by the taller.
    vec2 off = min(vec2(x1, x2), 1.0 - vec2(x1, x2));
    bool second = between > 0.5;
    if (between > 0.02 && between < 0.98 && min(off.x, off.y) < 0.12) second = off.y < off.x;
    gX = second ? x2 : x1;
    gPh = a;
    gSc = s;
    gR = r;
    h += gHorn * exp(-3.0 * r * r) / s;
    // Each wave is a long slope that ends in a cliff: a spiral stair. The cliff ahead is as near as the slope below.
    vec2 jump = still * vec2(1.0 - between, between);
    float turn = 1.0 / (LT_TAU * max(r, 0.02));
    vec2 g = s * sqrt(vec2(gWaves * gWaves) + turn * turn * vec2(m1 * m1, m2 * m2));
    float over_ = z - h - dot(jump, 1.0 - vec2(x1, x2));
    float j1 = second ? jump.y : jump.x;
    gUp = clamp(over_ / max(j1, 1e-5) + (gX < 0.5 ? 1.0 : 0.0), 0.0, 1.0);
    float d = over_ < 0.0 ? max(over_, -min(x1 / g.x + step(jump.x, 1e-4), x2 / g.y + step(jump.y, 1e-4))) : over_ * (gBrood > 0.5 || r < gEye0 + 0.25 ? gSteep : 0.80);
    if (jump.x > 1e-4) d = min(d, length(vec2((1.0 - x1) / g.x, max(over_ - jump.x, 0.0))));
    if (jump.y > 1e-4) d = min(d, length(vec2((1.0 - x2) / g.y, max(over_ - jump.y, 0.0))));
    return min(d, length(vec2(into, max(over_ - jump.x - jump.y, 0.0))));
}

float ltMap(vec3 p) {
    float z = p.z;
    p.xy -= gBend * z * z / (1.0 + 0.10 * z * z);
    float r = max(length(p.xy), 1e-4);
    // Straight down onto the wall: how wide the throat is there, and how far along that is.
    float rho = max(r * gCone.x * gCone.x + gCone.y * gCone.y - z * gCone.x * gCone.y, 1e-3);
    float u = -log(rho) / max(gCone.x, 1e-3);
    gRing = gGulpK * exp(-2.2 * (u - gGulpAt) * (u - gGulpAt));
    float th = atan(p.y, p.x) + gScrew * u;
    const float cell = LT_PI / LT_N;
    gRho = rho;
    float wide = 0.26 * gRing - 0.14 * gSwell * sin(1.7 * u - 1.3 * gPhase);
    float z0 = (gCone.y - z * gCone.x - r * gCone.y) / rho + wide;
    return ltWall(vec2(u + gFlow * cell, th) / cell, z0 / cell) * cell * rho;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    gHat = max(min(neonSparkle(), 1.0), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    vec3 clock = uSoundTimeSped;
    float swing = mod(SND_BAR_COUNT, 600.0) + smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float held = 1.0 - exp(-0.45 * SND_CLIMB);
    float pulse = 2.0 * k0;

    float tone = 0.9 * (k3 - 0.5) + 0.02 + 0.17 * sect + 0.05 * SND_CLIMB + 0.07 * SND_CHORD_HUE;
    for (int i = 0; i < LT_INKS; i++) {
        float x = float(i) / float(LT_INKS);
        float t = tone + 0.13 * sin(LT_TAU * x) + 0.50 * smoothstep(0.32, 0.46, x) * smoothstep(0.86, 0.70, x);
        vec3 c = 0.5 + 0.5 * cos(LT_TAU * (vec3(0.0, 0.31, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), t);
    }

    gLean = 0.10 + 0.10 * sin(LT_TAU * 67.0 / 600.0 * swing) + 0.12 * held;
    gLean = mix(gLean, 1.02, smoothstep(0.0, 1.0, drop)) + 1.1 * max(k5 - 0.5, 0.0) * (1.0 - drop) - 0.5 * max(0.5 - k5, 0.0) * drop - 0.18 * max(0.5 - k5, 0.0);
    gLean = clamp(gLean + 0.25 * (k5 - 0.5) * drop, 0.02, 1.3);
    gCone = vec2(sin(gLean), cos(gLean));
    gFlow = mod(1.05 * clock.x + 0.75 * clock.y, 4.0 * 1024.0);
    gPhase = mod(0.42 * clock.x + 0.16 * clock.y, 1024.0);
    gScrew = 1.1 * (k2 - 0.25) * sin(0.23 * clock.y + 0.5) + 0.30 * held;
    gScrew = mix(gScrew, 0.75 + 0.45 * sin(0.45 * clock.x) + 0.9 * (k2 - 0.5), drop);
    gBend = (0.03 + 0.16 * k2 + 0.10 * neonFlow()) * vec2(sin(0.31 * clock.x + 0.4), 0.8 * cos(0.23 * clock.x)) * (1.0 - drop);
    gEye0 = mix(0.10, 0.62, k4) + 0.10 * sin(LT_TAU * 59.0 / 600.0 * swing + 2.0) + 0.16 * held + 0.10 * pulse * snare + 0.12 * clamp(uSpawn, 0.0, 1.0);
    gEye0 = clamp(mix(gEye0, 0.60 + 0.06 * sin(0.7 * clock.x) + 0.5 * (k4 - 0.5), drop), 0.05, 0.93);
    gRise = 0.20 * sin(LT_TAU * 47.0 / 600.0 * swing + 0.4) + 0.35 * held + 0.35 * neonForm();
    gRise = mix(gRise, 0.75 + 0.25 * pulse * (bass - 0.4), drop);
    gHorn = 0.10 + 0.25 * held;
    gDeep = (0.34 + 0.22 * drop) * (1.0 + 0.5 * uFrontLayer);
    gWaves = mix(1.1, 3.2, k1) * (1.0 + 0.25 * drop);
    float slope = 0.5 * gDeep * gWaves + 1.5 * (abs(gRise) + 0.7 * gDeep + gHorn) / gEye0;
    gSteep = 1.0 / sqrt(1.0 + slope * slope);
    gFret = 0.12 * neonChaos();
    gArms = 0.25 * swing + sect;
    gGulpAt = mix(7.0, -0.6, kick);
    gGulpK = pulse * smoothstep(0.02, 0.35, kick);
    gSwell = pulse * (0.4 + bass);
    gBroods = 2 + int(clamp(uFractal, 0.0, 1.0) * 2.0 + 0.5);

    // The eye rides in the middle, looks to the side and along, and is thrown back when the bowl opens.
    vec3 ro = vec3(0.22 * sin(0.27 * clock.x), 0.18 * cos(0.21 * clock.x), 0.0);
    ro.z = (-0.95 + 0.35 * sin(0.6 * clock.x)) * drop + 0.35 * uCamDolly;
    ro.xy *= mix(1.0, 3.4, drop);
    float yaw = 0.62 * sin(LT_TAU * 73.0 / 600.0 * swing + 0.6) * (1.0 - 0.5 * held) * (1.0 - 0.6 * drop) + 0.2 * clamp(uCamPos.x, -1.5, 1.5);
    float pit = 0.34 * sin(LT_TAU * 97.0 / 600.0 * swing + 2.0) * (1.0 - 0.5 * held);
    pit = mix(pit, 0.30 * sin(0.4 * clock.x), drop);
    float roll = 0.45 * sin(0.19 * clock.x) + 0.5 * drop * sin(0.45 * clock.x + 0.8);
    vec3 fw = vec3(sin(yaw) * cos(pit), sin(pit), cos(yaw) * cos(pit));
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.72, 0.80, drop) * mix(0.85, 1.0, narrow);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.3 / (uResolution.y * max(focal, 0.2));

    float t = 0.02;
    bool hit = false;
    int tap = 0;
    int used = 0;
    vec3 n = vec3(0.0);
    float x = 0.0, sc = 1.0, brood = 0.0, rr = 0.0, rho = 1.0, ring = 0.0, ph = 0.0, high = 0.0;
    vec2 tile = vec2(0.0);
    float last = 0.0, stride = 1e3;
    int most = int(clamp(uSteps * 0.85, 40.0, float(LT_STEPS)));
    float slack = 0.80 / (1.0 + 0.5 * abs(gScrew));
    for (int i = min(int(uLife), 0); i < LT_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = ltMap(ro + rd * t + o * max(0.8 * px * t, 0.0006));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        // Gone too far in behind an edge: back, and on again in shorter strides.
        if (d < -0.7 * px * t && last > px * t) {
            t -= last;
            stride = 0.3 * last;
            last = stride;
            t += last;
            continue;
        }
        if (d < 0.7 * px * t) {
            hit = true;
            x = gX; sc = gSc; brood = gBrood; rr = gR; rho = gRho; tile = gTile; ring = gRing; ph = gPh; high = gUp;
            continue;
        }
        if (i >= most || t > 24.0) break;
        last = max(min(d * slack, stride), 0.3 * px * t);
        t += last;
    }
    vec3 far = ink(0.42) * (0.5 + 0.6 * bass) * (1.0 + 0.6 * uBackLayer);
    vec3 col = far;
    if (hit) {
        n = normalize(n + 1e-6);
        vec3 p = ro + rd * t;
        float fine = px * t * sc / (rho * LT_PI / LT_N);    // a pixel, in tiles
        float seen = smoothstep(0.30, 0.03, fine * gWaves);
        vec3 key = normalize(vec3(-p.xy * 0.8 + 0.35 * rho * vec2(cos(0.2 * gPhase), sin(0.2 * gPhase)), 0.55 * rho));
        float lit = max(dot(n, key), 0.0);
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - c1, 3.0);
        float hue = 0.085 * brood + 0.05 * sin(0.7 * tile.x + 1.1 * tile.y);
        float note = sndChroma(mod(tile.x * 7.0 + tile.y * 5.0, 12.0));
        note = note * note * live;
        float ao = 1.0 - 0.6 * smoothstep(20.0, 80.0, float(used));
        // Behind the front the liquid cools through one half of the colours; ahead of it is dark.
        float cool = exp(-3.2 * x);
        vec3 body = mix(ink(0.60 + hue), ink(0.06 + hue + 0.16 * x), cool);
        vec3 c = body * (0.04 + (0.12 + 0.55 * cool) * lit) + ink(0.52 + hue + 0.25 * c1) * fr * 0.30;
        c += ink(0.02 + hue + 0.2 * x) * note * 0.75 * cool;
        // Lines that follow the front, closer and closer together.
        float rows = abs(fract(7.0 * sqrt(x) * mix(0.6, 1.6, k1)) - 0.5);
        float w = 7.0 * fine * gWaves;
        c = mix(c, ink(0.16 + hue) * (0.2 + 0.8 * lit), smoothstep(0.10 + w, 0.02, 0.5 - rows) * smoothstep(0.7, 0.1, w) * 0.75 * min(2.0 * k1, 1.0));
        // Spokes across them.
        float sp = abs(fract(ph * 36.0) - 0.5);
        float ws = 6.0 * fine / max(rr, 0.05);
        c = mix(c, ink(0.66 + hue) * (0.10 + 0.5 * lit), smoothstep(0.14 + ws, 0.02, 0.5 - sp) * smoothstep(0.7, 0.1, ws) * smoothstep(0.5, 0.2, x) * 0.6 * min(2.0 * k1, 1.0));
        // The cliff: an arcade, a light in every arch, and a lip of light above it.
        float cliff = smoothstep(0.05 + 0.5 * fine * gWaves, 0.015, min(x, 1.0 - x));
        float bays = 24.0;
        float bx = (fract(ph * bays) - 0.5) * 2.0;
        float wb = 3.0 * fine / max(rr, 0.08);
        float arch = max(abs(bx) - 0.62, length(vec2(bx, max(high - 0.42, 0.0) * 2.6)) - 0.62);
        float open_ = smoothstep(0.05 + wb, -0.05 - wb, max(arch, 0.10 - high)) * smoothstep(0.9, 0.2, wb);
        float deep_ = smoothstep(0.0, 0.75, high);
        vec3 wall = ink(0.10 + hue + 0.05 * high) * (0.05 + 0.55 * lit);
        wall = mix(wall, ink(0.20 + hue) * (0.2 + 0.7 * lit), smoothstep(0.16, 0.05, abs(arch - 0.13)) * smoothstep(0.7, 0.2, wb) * 0.8);
        wall = mix(wall, ink(0.44 + hue + 0.10 * deep_) * mix(1.0, 0.12, deep_) * (0.35 + 1.1 * note + 0.6 * ring), open_ * min(2.0 * k1, 1.0));
        c = mix(c, wall, cliff);
        float lip = smoothstep(0.86, 0.97, high) * cliff;
        c += mix(ink(0.40 + hue), vec3(1.0, 0.9, 0.7), 0.25) * lip * seen * (0.45 + 0.8 * gHat + 1.3 * ring);
        // The rim of each circle.
        float rim = smoothstep(0.022 + 1.5 * fine, 0.006, abs(rr - gEye0));
        c += ink(0.30 + hue) * rim * (1.0 - cliff) * (0.35 + 0.8 * snare) * smoothstep(0.4, 0.1, fine);
        c += vec3(1.0, 0.95, 0.88) * pow(max(dot(reflect(rd, n), key), 0.0), 34.0) * (0.35 + 0.4 * gHat) * seen;
        c += body * ring * 0.25;
        c *= ao;
        c = mix(mix(body, ink(0.40 + hue), 0.4) * 0.22, c, mix(0.35, 1.0, seen));
        float mist = 1.0 - exp(-(0.055 - 0.03 * drop) * t * t * 0.6);
        col = mix(c, far * 0.55, clamp(mist, 0.0, 0.95));
    }
    col *= 1.0 - 0.15 * smoothstep(0.8, 2.0, length(uv));
    col /= 1.0 + 0.35 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.8 * neonGlow()), 1.0);
}
