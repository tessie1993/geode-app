#version 300 es
precision highp float;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

// The shape controls are spent on the metal itself, not on the rays.
#define VIEW_OWNS_SHAPE
//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_camera
//#include lib_palette
//#include lib_scene_grade
//#include lib_neon

// Neon Chrome Sea: a sea of mercury at a holographic dusk, and the thing that lives in it. Out of the mirror
// stands a body of liquid chrome that never keeps a shape: a swarm of drops runs together into a braided ring, the
// ring swells into a spined urchin, the urchin opens into a lattice ball, and that melts back to drops. Neon hoops
// come over the horizon, pass round it and over the eye, and every surface mirrors all of it.
//
// THE PHYSICS IS THE SHOW. In the build-up gravity lets go: the sea draws up into hundreds of beads, on threads
// that thin and snap, until the air is full of hanging mercury. The drop gives the weight back: the beads fall and
// the sea answers with a coronet, the crown of a splash caught at a millionth of a second, which leaps again on
// every kick.
//
// HOW. One distance field (map): the sea as a height, the body as two of its four forms mixed, a field of beads in
// jittered cells, and the coronet, all joined by a smooth minimum, so whatever comes near pulls out a neck. The ray
// is followed through up to three mirrors by one loop, so the field is written into the program once. The hoops
// are planes the ray crosses, met by the mirrored rays too. Far out the swell fades and the sea is a true plane.
// Everything is a function of the uniforms and the position.
//
// ---- audio ------------------------------------------------------------------
//
//   kick         a ring of ferrofluid spines races out through the sea from the body; the coronet leaps
//   snare        a shiver runs up the body
//   hats         fine capillary ripples on the metal
//   bass         the clock the body changes shape on; its size
//   mids         how far its spines stand and its drops fly apart
//   chroma       twelve beads stand round the body, one to a note: each jumps while its note sounds
//   waveform     the hoops are the trace of it, bent out of round
//   build        gravity goes: beads rise out of the sea, hoops close in
//   drop         gravity returns: the coronet, and the hoops thrown wide
//   section      the hoops' shape (circle, triangle, square, hexagon) and the hour of the sky
//
// ---- controls ---------------------------------------------------------------
//
// Speed runs the clocks. Morph (neonForm) pushes the change of shape on, Warp (neonFlow) heaves the swell and bends
// the body, Turbulence (neonChaos) roughens both, Intensity lights the hoops. PULSE the kick's spines, TEXTURE the
// lattice's grain and ripples, FLOW the braid's twist, TONE the hues, BUILD the coronet and the beads, SPACE the
// eye's distance. Spawn splits a second body off, Fractal grows small beads on the skin, Front layer swells the
// body, Back layer the hoops; Life is lib_grow's births over the picture.
//
// Written from scratch from general techniques (sphere tracing, polynomial smooth minimum, thin-film cosine tint);
// no code was taken from any published shader.

#define MC_TAU 6.2831853
/** k whole turns per wrap of uTime and the sound clocks (7100 s). */
#define MC_RATE(k) (MC_TAU * float(k) / 7100.0)
#define MC_STEPS 88
#define MC_FAR 26.0
#define MC_HOOPS 6
#define MC_CELL 1.5

float gT;       // uTime
float gKick;
float gRing;    // where the kick's ring of spines has run to
float gSpine;   // how high it stands
float gLift;    // 0 the beads lie in the sea .. 1 they hang in the air
float gCrown;   // the coronet's height, 0 none
float gSwell;
vec2 gForm;     // the two forms
float gMix;     // and the way from one to the other
float gBody;    // the body's scale, 0 gone
float gRise;    // its height over the sea
float gFly;
float gGrain;
float gTwist;
float gShiver;
float gRipple;
float gTone;
float gRough;
float gSpin;
vec3 gEye;
vec3 gSkyA;
vec3 gSkyB;
vec3 gSkyC;
float gHoopR;
vec3 gHoopN;    // sides of polygon A and B, and the blend
bool gNear;     // whether the body and the beads are worth measuring on this leg

float smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

float hash2(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

mat2 turn(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, -s, s, c);
}

/** A swarm of drops on their own orbits, running together where they meet. */
float formDrops(vec3 p) {
    float d = length(p) - 0.52;
    for (int i = 0; i < 5; i++) {
        float f = float(i);
        vec3 c = vec3(sin(gT * MC_RATE(720 + 97 * i) + f * 2.4), sin(gT * MC_RATE(610 + 131 * i) + f * 1.7), cos(gT * MC_RATE(680 + 89 * i) + f * 4.1));
        d = smin(d, length(p - c * (0.62 + 0.45 * gFly)) - 0.24 - 0.05 * f * 0.5, 0.42);
    }
    return d;
}

/** Four strands plaited round a hoop. */
float formBraid(vec3 p) {
    float a = atan(p.y, p.x);
    vec2 q = vec2(length(p.xy) - 0.92, p.z);
    q *= turn(a * 1.5 + gT * MC_RATE(420) + gTwist);
    q = abs(q);
    q = vec2(max(q.x, q.y), min(q.x, q.y));
    float swell = 0.125 + 0.03 * sin(a * 3.0 + gT * MC_RATE(900));
    return 0.8 * (length(q - vec2(0.24 + 0.08 * gFly, 0.0)) - swell);
}

/** A ball of ferrofluid: spines on the twelve corners and twenty faces of an icosahedron, by folding. */
float formUrchin(vec3 p) {
    float r = length(p);
    vec3 n = p / max(r, 1e-4);
    vec3 a = abs(n);
    const float g = 1.6180340;
    float corner = max(max(dot(a, vec3(0.0, 1.0, g)), dot(a, vec3(1.0, g, 0.0))), dot(a, vec3(g, 0.0, 1.0))) * 0.5257311;
    float face = max(max(max(dot(a, vec3(0.0, g, 1.0 / g)), dot(a, vec3(1.0 / g, 0.0, g))), dot(a, vec3(g, 1.0 / g, 0.0))), a.x + a.y + a.z) * 0.5773503;
    float spine = exp((corner - 1.0) * 60.0) + 0.65 * exp((face - 1.0) * 85.0);
    return 0.5 * (r - 0.62 - (0.32 + 0.4 * gFly) * spine);
}

/** A ball cut out of a gyroid: two mazes that never meet. */
float formLattice(vec3 p) {
    float k = gGrain;
    vec3 q = p * k + vec3(0.0, gT * MC_RATE(500), 0.0);
    float g = dot(sin(q), cos(q.yzx)) / k;
    float shell = abs(g) * 0.75 - 0.045;
    float ball = length(p) - 1.08;
    float h = max(0.12 - abs(shell - ball), 0.0) / 0.12;
    return max(shell, ball) + h * h * 0.03;
}

float form(vec3 p, float i) {
    if (i < 0.5) return formDrops(p);
    if (i < 1.5) return formBraid(p);
    if (i < 2.5) return formUrchin(p);
    return formLattice(p);
}

/** The body, about its own middle, at unit size. */
float body(vec3 p) {
    p.xz *= turn(gSpin);
    p.yz *= turn(0.35 * sin(gSpin * 2.0));
    p += 0.10 * gRough * sin(p.yzx * 5.0 + gT * MC_RATE(1500));
    float d = form(p, gForm.x);
    if (gMix > 0.0) d = mix(d, form(p, gForm.y), gMix);
    // The shiver: a ring wave running up the skin.
    d += gShiver * sin(p.y * 16.0 - 14.0 * gShiver);
    if (uFractal > 0.0) {
        vec3 c = abs(fract(p * 2.5) - 0.5) / 2.5;
        d = smin(d, max(length(c - 0.1) - 0.11, d - 0.22 * uFractal), 0.05);
    }
    return d;
}

/** The splash's crown: a flaring wall, its rim drawn up into points, a bead thrown off each. */
float coronet(vec3 p) {
    float r = length(p.xz);
    float a = (r > 1e-4 ? atan(p.z, p.x) : 0.0) + 0.3 * gSpin;
    float s = MC_TAU / 15.0;
    float w = mod(a, s) - 0.5 * s;
    float point_ = 0.5 + 0.5 * cos(w * 15.0);
    float top = gCrown * (0.52 + 0.48 * point_ * point_ * point_);
    float y = clamp(p.y, -0.3, top);
    float wall = 0.85 + 0.12 * gCrown + 0.30 * y * y;
    float thick = 0.05 + 0.05 * smoothstep(0.5 * gCrown, gCrown, y) * point_;
    float d = 0.62 * (length(vec2(r - wall, p.y - y)) - thick);
    float tip = gCrown * 1.0 + 0.30 * gCrown;
    float tr = 0.92 + 0.12 * gCrown + 0.30 * tip * tip;
    vec3 q = vec3(r * cos(w) - tr, p.y - tip, r * sin(w));
    return smin(d, length(q) - 0.085, 0.12);
}

/** The sea's surface at xz, and how steep it may be there (y). */
vec2 sea(vec2 p) {
    float r = length(p);
    float calm = 1.0 - smoothstep(9.0, 20.0, r);
    if (calm <= 0.0) return vec2(0.0, 1.0);
    float h = gSwell * (sin(p.x * 0.9 + gT * MC_RATE(900)) * cos(p.y * 0.7 - gT * MC_RATE(700)) + 0.5 * sin(dot(p, vec2(1.3, 1.7)) - gT * MC_RATE(1300)));
    h += 0.045 * gRough * sin(p.x * 5.0 + 3.0 * h) * sin(p.y * 6.0 - gT * MC_RATE(1700));
    // Rings standing round the body, as on a bowl that is being sung to.
    h += 0.045 * sin(r * 5.5 - gT * MC_RATE(1420)) * exp(-0.22 * r) * gSwell * 12.0;
    float steep = 1.0;
    float x = (r - gRing) / (0.55 + 0.1 * gRing);
    float at = gSpine * exp(-x * x) * (1.0 - smoothstep(4.5, 7.5, r)) - 0.01;
    if (at > 0.0) {
        // Six-sided cells, a spine in the middle of each.
        const vec2 s = vec2(1.0, 1.7320508);
        vec2 q = p / 0.42;
        vec2 u = mod(q, s) - 0.5 * s;
        vec2 v = mod(q - 0.5 * s, s) - 0.5 * s;
        float d2 = min(dot(u, u), dot(v, v));
        h += at * exp(-9.0 * d2);
        steep = 1.0 / (1.0 + 4.0 * at);
    }
    return vec2(h * calm, steep);
}

/** The beads: one to a cell, drawn up out of the sea as gravity goes, never past `d` cells away unseen. */
float beads(vec3 p, float d) {
    // Twelve round the body, one to a note.
    float a = atan(p.z, p.x) / MC_TAU * 12.0;
    float i = floor(a);
    float w = (a - i - 0.5) * MC_TAU / 12.0;
    float r = length(p.xz);
    if (r < 3.6) {
        float note = sndChroma(i + 6.0);
        float y = -0.12 + 0.75 * note * note * (1.0 - gLift) + gLift * (0.6 + 0.5 * sin(i * 2.4 + gT * MC_RATE(800)));
        vec3 q = vec3(r * cos(w) - 2.05 - 0.4 * gCrown, p.y - y, r * sin(w));
        d = smin(d, max(length(q) - 0.17, -0.2), 0.3);
    } else {
        d = min(d, r - 2.9);
    }
    if (gLift > 0.001 && r > 2.6 && r < 12.0) {
        vec2 c = floor(p.xz / MC_CELL);
        float h = hash2(c);
        vec2 at = (c + 0.5 + 0.44 * (vec2(h, hash2(c + 17.0)) - 0.5)) * MC_CELL;
        float up = gLift * gLift * (0.4 + 3.6 * hash2(c + 5.0)) - 0.28 + 0.08 * sin(h * 40.0 + gT * MC_RATE(1100));
        float rad = (0.10 + 0.17 * h) * smoothstep(1.2, 3.6, length(at - gEye.xz));
        // None where the round field of them would cut one through.
        float from = length(at);
        if (from < 3.0 || from > 11.5) rad = -0.4;
        vec3 q = p - vec3(at.x, up, at.y);
        // Drawn long as it leaves, round once it hangs.
        q.y *= mix(0.55, 1.0, smoothstep(0.2, 0.7, gLift));
        d = smin(d, 0.9 * (length(q) - rad), 0.34);
        // Never step over the neighbour's bead.
        vec2 e = abs(p.xz - (c + 0.5) * MC_CELL);
        d = min(d, 0.5 * MC_CELL - max(e.x, e.y) + 0.09);
    } else if (gLift > 0.001 && r <= 2.6) {
        d = min(d, 2.7 - r);
    }
    return d;
}

float map(vec3 p) {
    vec2 s = sea(p.xz);
    float d = (p.y - s.x) * 0.72 * s.y;
    if (!gNear) return d;
    d = beads(p, d);
    if (gBody > 0.01) {
        for (int i = min(int(uLife), 0); i < 2; i++) {
            if (i == 1 && uSpawn == 0.0) break;
            vec3 q = p - vec3(float(i) * 2.1 * uSpawn, gRise - 0.3 * float(i), 0.0);
            float b = length(q) - 1.75 * gBody;
            if (b < 0.5) b = body(q / gBody) * gBody * 0.85;
            d = smin(d, b, 0.38);
        }
    }
    if (gCrown > 0.01) {
        float b = length(p - vec3(0.0, 0.6 * gCrown, 0.0)) - 1.6 - 1.2 * gCrown;
        if (b < 0.3) b = coronet(p);
        d = smin(d, b, 0.3);
    }
    return d;
}

vec3 neon(float t) {
    vec3 c = 0.5 + 0.5 * cos(MC_TAU * (t + gTone + vec3(0.02, 0.36, 0.62)));
    return neonPal(c * c * 1.5, t + gTone);
}

/** A polygon's edge against a circle's at angle a; n < 1.5 is the circle. */
float poly(float a, float n) {
    if (n < 1.5) return 1.0;
    float s = MC_TAU / n;
    return 1.18 * cos(mod(a + 0.5 * s, s) - 0.5 * s);
}

/** The waveform read as a smooth line: the texture itself steps from sample to sample. */
float wave(float x) {
    float q = clamp(x, 0.0, 1.0) * 40.0;
    float i = floor(q);
    return mix(sndWave((i + 0.5) / 42.0), sndWave((i + 1.5) / 42.0), smoothstep(0.0, 1.0, q - i));
}

/** The neon hoops the ray crosses before tMax. */
vec3 hoops(vec3 ro, vec3 rd, float tMax, float soft) {
    vec3 sum = vec3(0.0);
    if (abs(rd.z) < 0.02) return sum;
    float flow = mod(uCamTravel * (1024.0 / 8192.0) + gT * 568.0 / 7100.0, float(MC_HOOPS));
    for (int i = 0; i < MC_HOOPS; i++) {
        float k = mod(float(i) - flow, float(MC_HOOPS));
        float z = -5.0 + 3.6 * k;
        float t = (z - ro.z) / rd.z;
        if (t < 0.02 || t > tMax) continue;
        vec2 q = ro.xy + rd.xy * t - vec2(0.0, 0.9);
        float R = gHoopR * (1.0 + 0.07 * k) * (1.0 + 0.2 * uBackLayer);
        float r = length(q);
        if (abs(r - R) > 1.6 + 0.3 * R) continue;
        float a = atan(q.x, q.y);
        float id = float(i);
        float trace = wave(abs(a) / MC_TAU * 2.0) * smoothstep(0.0, 0.35, abs(a));
        float b = a + 0.25 * sin(gT * MC_RATE(300) + id * 1.3);
        float shape = mix(poly(b, gHoopN.x), poly(b, gHoopN.y), gHoopN.z);
        float d = abs(r * shape - R - 0.10 * trace);
        float w = 0.014 + soft * t;
        float shown = smoothstep(0.0, 0.5, k) * (1.0 - smoothstep(float(MC_HOOPS) - 1.2, float(MC_HOOPS), k));
        float band = sndSpectrum(0.08 + 0.13 * id);
        vec3 c = neon(0.17 * id);
        sum += shown * (0.55 + 0.9 * band) * (mix(c, vec3(1.0), 0.35) * 1.9 * (1.0 - smoothstep(w, w * 2.2 + 0.012, d)) + c * (0.8 * (1.0 - smoothstep(w * 0.5, w * 1.5, abs(d - 0.11))) + 0.45 * exp(-d * 9.0) + 0.10 * exp(-d * 2.2)));
    }
    return sum * neonGlow();
}

/** The sky at dusk: cream on the water, coral, then a blue that goes to ink overhead, ruled with soft bars of light. */
vec3 sky(vec3 d, float soft) {
    float y = clamp(d.y, 0.0, 1.0);
    vec3 c = mix(gSkyA, gSkyB, smoothstep(0.0, 0.22, y));
    c = mix(c, gSkyC, smoothstep(0.16, 0.55, y));
    c = mix(c, gSkyC * 0.16 + vec3(0.02, 0.0, 0.05), smoothstep(0.5, 0.80, y));
    // Lamps overhead, seen only in the metal: long bars that make its curves read.
    float bar = smoothstep(0.70, 0.74 + soft, y) * smoothstep(0.1 - soft, 0.3 + soft, sin(d.x * 7.0 + 1.5 * d.z));
    c = mix(c, vec3(1.0, 0.97, 1.0) * 1.35, bar);
    // Long thin clouds.
    float cl = sin(d.x * 5.0 + 9.0 * y + gT * MC_RATE(90)) * sin(y * 46.0 + 2.0 * sin(d.x * 3.0));
    c += 0.13 * smoothstep(0.35, 0.95, cl) * (1.0 - smoothstep(0.18, 0.45, y)) * vec3(1.0, 0.75, 0.8);
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    gT = uTime;
    float quiet = neonQuiet();
    float drive = 0.55 + 0.6 * clamp(SND_DRIVE, 0.0, 1.0);
    gKick = neonKick() * (1.0 - quiet);
    float state = floor(SND_SECTION_STATE + 0.5);
    float inBars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float build = neonBuild();
    float sec = floor(SND_SECTION_ID + 0.5);

    // Gravity: going in the build-up, back within the drop's first half bar.
    gLift = state == 3.0 ? 0.0 : smoothstep(0.25, 1.0, build) * (0.8 + 0.4 * (uKnob[4]));
    float drop = state == 3.0 ? smoothstep(0.0, 0.12, inBars) * (1.0 - 0.75 * smoothstep(10.0, 14.0, inBars)) : 0.0;
    drop = max(drop, neonSurge());
    float bob = 0.62 + 0.75 * exp(-1.1 * inBars) + 0.55 * gKick;
    gCrown = 1.05 * drop * bob * (0.75 + 0.5 * uKnob[4]);

    gRing = 0.7 + 7.5 * (1.0 - min(gKick, 1.0));
    gSpine = smoothstep(0.02, 0.35, gKick) * (0.42 + 0.35 * neonKnob(0)) * drive * (1.0 - 0.6 * gLift);
    gSwell = 0.05 + 0.05 * neonFlow() + 0.035 * clamp(neonWeight(), 0.0, 1.2);
    gRough = neonChaos();

    // The change of shape: a form for each turn of the clock, held, then poured into the next.
    float clock = mod(uSoundTimeSped.x * 1136.0 / 7100.0 + gT * 284.0 / 7100.0, 4.0) + 0.45 * neonForm() + mod(sec, 4.0);
    float i0 = floor(clock);
    gForm = mod(vec2(i0, i0 + 1.0), 4.0);
    gMix = smoothstep(0.45, 1.0, clock - i0);
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    gFly = clamp(0.25 + 0.6 * sndLevel(SND_MID_ATT) * drive - 0.2 * quiet, 0.0, 1.0);
    gBody = (1.02 + 0.16 * bass + 0.10 * gLift) * (1.0 + 0.18 * uFrontLayer) * (1.0 - 0.45 * smoothstep(0.0, 0.8, drop));
    gRise = 1.55 + 0.35 * gLift + 0.08 * sin(gT * MC_RATE(760)) + 1.35 * drop;
    gGrain = 4.6 + 2.4 * neonKnob(1);
    gTwist = 3.0 * neonKnob(2) + 0.8 * neonFlow() * sin(gT * MC_RATE(350));
    gShiver = 0.05 * sndShaped(SND_SNARE_ENV);
    gRipple = (0.010 + 0.05 * neonSparkle()) * (1.0 + neonKnob(1));
    gSpin = MC_TAU * mod(gT * 355.0 / 7100.0 + uSoundTimeSped.y * 142.0 / 7100.0, 1.0);

    float hour = 0.21 * sec + 0.5 * neonKnob(3);
    gTone = hour + neonKeyTurn();
    // Two evenings, turn about: cream and coral under blue, then mint and violet under wine.
    float eve = 0.5 - 0.5 * cos(3.14159265 * sec);
    gSkyA = mix(mix(vec3(1.25, 0.95, 0.55), vec3(0.80, 1.25, 0.95), eve), neon(0.10), 0.18);
    gSkyB = mix(mix(vec3(1.25, 0.33, 0.42), vec3(0.35, 0.45, 1.25), eve), neon(0.30), 0.22);
    gSkyC = mix(mix(vec3(0.16, 0.20, 1.0), vec3(0.75, 0.06, 0.50), eve), neon(0.62), 0.22);

    float[4] sides = float[4](1.0, 3.0, 4.0, 6.0);
    int si = int(mod(sec + 4.0, 4.0));
    float slow = 0.5 - 0.5 * cos(gT * MC_RATE(284));
    gHoopN = vec3(sides[si], sides[(si + 1) & 3], smoothstep(0.25, 0.75, slow));
    gHoopR = 2.6 - 0.7 * gLift + 1.5 * drop * exp(-0.35 * inBars) + 0.10 * gKick;

    // The eye stands off the body and sways; a tall screen steps back so the hoops fit.
    float tall = 1.0 - clamp(uSceneView.x, 0.45, 1.0);
    float dist = (6.0 + 1.9 * tall) * (1.0 + 0.5 * neonKnob(5)) * (1.0 - 0.25 * uCamDolly) - 0.5 * gLift;
    float yaw = 0.42 * sin(gT * MC_RATE(330));
    float high = 1.75 + 0.6 * sin(gT * MC_RATE(250)) - 0.75 * drop + 0.5 * quiet;
    vec3 ro = vec3(sin(yaw) * dist, high, -cos(yaw) * dist);
    vec3 look = vec3(0.0, 1.25 + 0.25 * gLift, 0.0);
    vec3 fw = normalize(look - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    mat3 m = mat3(rt, cross(fw, rt), fw);
    vec3 rd = normalize(m * (uCamBasis * vec3(uv, uCamFocal)));
    ro += m * vec3(clamp(uCamPos.xy, -1.5, 1.5) * 0.25, 0.0);
    ro.y = max(ro.y, 0.75);
    gEye = ro;

    float px = 1.0 / (uResolution.y * max(uCamFocal, 0.2));
    vec3 col = vec3(0.0);
    vec3 through = vec3(1.0);
    float gone = 0.0;
    int budget = int(min(uSteps, float(MC_STEPS)));
    for (int leg = 0; leg < 3; leg++) {
        // Up to the first thing that can be met: nothing stands above `lid`.
        float lid = 0.35 + gSpine + max(max(gLift * 4.2, gBody > 0.01 ? gRise + 1.8 * gBody : 0.0), 2.4 * gCrown);
        float t = leg == 0 ? 0.0 : 0.03;
        float tEnd = MC_FAR;
        if (ro.y > lid) t = rd.y < 0.0 ? (lid - ro.y) / rd.y : tEnd;
        else if (rd.y > 0.0) tEnd = min(tEnd, (lid - ro.y) / rd.y);
        // A mirrored ray that passes clear of everything standing needs only the sky.
        vec3 mid = vec3(0.0, gRise, 0.0) - ro;
        float along = max(dot(mid, rd), 0.0);
        float miss = length(mid - rd * along);
        gNear = true;
        bool hit = false;
        if (leg > 0 && rd.y > 0.0 && gLift < 0.001 && miss > 2.6 + gCrown + 2.1 * uSpawn) t = tEnd;
        int most = leg == 0 ? budget : budget / 3;
        for (int i = 0; i < MC_STEPS; i++) {
            if (i >= most || t >= tEnd) break;
            float d = map(ro + rd * t);
            if (d < 0.0012 * (gone + t) + 0.0006) {
                hit = true;
                break;
            }
            t += d;
        }
        // Out of steps while skimming the water, or past the swell: the sea is flat there.
        if (!hit && rd.y < -0.001 && (t >= tEnd || (ro + rd * t).y < 0.25 || leg > 0)) {
            t = max(-ro.y / rd.y, 0.02);
            hit = true;
            gNear = false;
        }
        if (!hit) {
            col += through * (sky(rd, 0.25 * float(leg)) + hoops(ro, rd, 1e4, px * (1.0 + float(leg) * 4.0)));
            break;
        }
        col += through * hoops(ro, rd, t, px * (1.0 + float(leg) * 4.0));
        vec3 p = ro + rd * t;
        // Metal looking closely at itself: one soft tone, not a mirror in a mirror gone to dust.
        if (leg > 0 && t < 0.5 && p.y > 0.12) {
            col += through * mix(gSkyB * 0.35, sky(vec3(rd.x, abs(rd.y), rd.z), 0.5), 0.25 + t);
            break;
        }
        gone += t;
        float e = 0.0022 * gone + 0.0015 + 0.012 * float(leg);
        vec3 n = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += k * map(p + k * e);
        }
        n = normalize(n);
        // Capillary ripples, finer than the field carries, gone before they alias.
        float fine = gRipple * (1.0 - smoothstep(5.0, 13.0, gone)) * (leg == 0 ? 1.0 - 0.75 * smoothstep(0.1, 0.4, p.y) : 0.0);
        n = normalize(n + fine * sin(p.yzx * vec3(31.0, 27.0, 35.0) + 4.0 * sin(p.zxy * 9.0) + gT * MC_RATE(2840)));
        if (dot(n, rd) > 0.0) n = normalize(n - 1.02 * dot(n, rd) * rd);
        float c = clamp(-dot(n, rd), 0.0, 1.0);
        float standing = smoothstep(0.05, 0.6, p.y);
        // Oil on the metal: the colours of a film whose depth runs down the shape.
        vec3 film = 0.5 + 0.5 * cos(MC_TAU * (0.85 * c + 0.16 * p.y + 0.06 * p.x + gTone + vec3(0.0, 0.33, 0.67)));
        float f = pow(1.0 - c, 4.0);
        through *= mix(mix(vec3(0.90, 0.88, 0.96), 0.55 + 0.75 * film, mix(0.20, 0.50, standing)), vec3(1.0), f);
        col += through * film * 0.05 * standing;
        // The last mirror shows only the sky; far water melts into it.
        rd = reflect(rd, n);
        if (rd.y < 0.0 && standing < 0.5) rd.y = -rd.y;
        ro = p + n * (0.004 + 0.002 * gone);
        if (gone > 14.0 || leg == 2) {
            vec3 r = vec3(rd.x, abs(rd.y), rd.z);
            col += through * (sky(r, 0.4) + hoops(ro, r, 1e4, px * 6.0));
            break;
        }
    }
    fragColor = vec4(neonFinish(col, 0.70), 1.0);
}
