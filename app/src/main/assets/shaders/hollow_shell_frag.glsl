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
//#include lib_hollow

// Hollow Shell: the spiral that writes itself. Family: cellular automata, Sierpinski's gasket on a logarithmic spiral.
//
// In a hall stands a spiral as tall as a tower, and it is never one spiral for long: a cone, a squat coil, a tall
// screw, a thorned crown, a ram's horn, each turning into the next. A sponge of crosses within crosses burns in its mouth. On its
// back a script is growing: tents within tents within tents, set down line by line at the lip and carried up the
// whorls. The same script, cut right through, is the lattice in the wall of the hall; one dimension up it is the
// tetrahedron of tetrahedra that hangs beside the tower. A twisted ring with one endless side lies on the sand.
//
// THE FRACTAL is the one real shells wear. The pigment of a textile cone is laid down a line at a time, each cell
// looking only at its neighbours in the line before: a cellular automaton. The linear ones have a closed form: a
// cell n lines under a seed is lit where the binomial C(n, k) is not divisible by p, Pascal's triangle read modulo
// a prime, which is Sierpinski's gasket for p = 2 and a finer lace for p = 3 (shellScript). Seeds overlap by
// addition. Dropping the last digit of n and k gives the same picture a size larger, so the script is read at the
// size of a pixel: it unfolds as you come near and never sparkles far off.
// THE SHELL is D'Arcy Thompson's and Raup's: a ring that turns, slides down an axis and grows, all by one factor,
// so a point is taken back to the first whorl by a logarithm. Four numbers make every species there is, and
// moving them moves between species.
// THE TIDE: the zigzag rings of the sand run on up the wall and over the shell, one field for the whole frame, two
// sets of them beating against each other. The shell bends them, wears them, and goes back into them at its edges;
// now and then the hall folds into a kaleidoscope of eight.
//
// Music: beat - a line of script is written; kick - the lip flares, a wave of growth goes up the whorls and one ring
// runs out through the whole frame; snare -
// the thorns start out and the ring swells; the twelve notes light twelve bands of the script; bass - the whorls swell; mids - the
// spire turns and the tide is stirred; hats - nacre glitters; build - bar by bar the shell winds itself a turn tighter and a storey taller,
// its ink turns over and the lamp draws in;
// drop - it bursts into thorns and the lamp comes out; every two bars another species, while the
// eye goes round the tower. In silence the writing stops.
// Knobs: 0 PULSE "Growth beat", 1 TEXTURE "Script", 2 FLOW "Species drift", 3 TONE "Pigment", 4 BUILD "Thorns",
// 5 SPACE "Spire".
// Morph (Complexity) thorns and ribs, Warp winds the axis, Turbulence shivers it.
// Cost: up to 90 steps, two whorls a read; the script is integers, read once where the ray ends and once on the wall.

/** What the last read hit: 0 the sand, 1 the shell, 2 the gyroid lamp, 3 the tetrahedra, 5 the twisted ring. */
float gMat;
/** On the shell: the turn (0 at the lip, falling), the angle round the whorl, its size, 1 inside the mouth. */
vec4 gAt;

float gPulse;
/** The species: growth a turn (as a logarithm over a radian), the axis' share, the ring's size, how tall the ring is. */
vec4 gForm;
float gThorn;
float gLip;
float gWave;
float gWaveAt;
float gOut;
float gHoard;
float gHeld;
float gLine;
float gWarpAxis;
float gNotes[12];
mat3 gTurn;
vec3 gApex;
float gTall;
vec3 gMouth;
float gGape;
/** Where the tetrahedron hangs and the ring lies, and how the lamp and the tetrahedron are turned. */
vec3 gTetraAt;
vec3 gRingAt;
mat3 gLampTurn;
mat3 gTetraTurn;

#define SHELL_FLOOR (-2.45)

vec3 shellInk(vec3 own, float t) {
    return mix(own, hollowCol(gHollowTone + t), 0.33);
}

/** The species: growth a turn, axis, ring, ring's height. */
vec4 shellForm(float n) {
    n = mod(n, 5.0);
    return n < 0.5 ? vec4(1.42, 2.30, 0.56, 1.40) : n < 1.5 ? vec4(1.27, 4.60, 0.58, 1.12) : n < 2.5 ? vec4(1.55, 1.95, 0.62, 1.60) : n < 3.5 ? vec4(1.50, 3.00, 0.58, 1.22) : vec4(1.36, 1.00, 0.42, 1.00);
}

/** Its thorns, 0..1. */
float shellThorn(float n) {
    n = mod(n, 5.0);
    return n < 0.5 ? 0.30 : n < 1.5 ? 0.18 : n < 2.5 ? 0.75 : n < 3.5 ? 1.0 : 0.45;
}

/** Bars since the song began, one rising number: the shapes and the camera walk along it, so neither ever jumps. */
float gWalk;
/**
 * How many bars a build has climbed, still climbing for as long as it lasts, and let go in the first third of the
 * drop's first bar. (SND_BUILD_UP itself is full within a second.) gBud is how tight that has wound things, 0..1.
 */
float gClimb;
float gBud;

void taleSetup() {
    float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float state = SND_SECTION_STATE;
    gWalk = gBars;
    gClimb = state > 1.5 && state < 2.5 ? bars : state > 2.5 ? 5.0 * (1.0 - smoothstep(0.0, 0.35, bars)) : 0.0;
    gClimb *= smoothstep(0.0, 0.3, gDrive);
    gBud = 1.0 - exp(-0.55 * gClimb);
}

mat3 shellSpin(float a, float b) {
    return mat3(cos(a), 0.0, -sin(a), 0.0, 1.0, 0.0, sin(a), 0.0, cos(a)) * mat3(1.0, 0.0, 0.0, 0.0, cos(b), -sin(b), 0.0, sin(b), cos(b));
}

void shellSetup() {
    gPulse = 1.0 + 2.0 * neonKnob(0);
    float drive = gDrive * gPulse;
    for (int i = 0; i < 12; i++) gNotes[i] = sndChroma(float(i)) * gDrive;
    float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    // Another species every two bars, always on the way to the next.
    // Species drift also leans it one species back or on.
    float walk = gWalk * 0.5 + 2.4 * neonKnob(2) + 5.0;
    float n = floor(walk);
    float go = smoothstep(0.25, 1.0, fract(walk));
    gHeld = 0.0;
    if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        gHeld = smoothstep(0.0, 0.15, bars) * smoothstep(12.0, 5.0, bars);
    }
    float bud = gBud;
    float flow = 1.0 + 2.0 * neonKnob(2);
    vec4 f = mix(shellForm(n), shellForm(n + 1.0), go);
    // Between phrases the species drifts.
    float w = HOLLOW_TAU * hollowPhase(140.0);
    f.x += flow * 0.10 * sin(w);
    f.y *= 1.0 + flow * 0.16 * sin(1.7 * w + 1.0) + 1.1 * neonKnob(5);
    f.y = mix(f.y, 3.4, 0.7 * bud) + 0.22 * gClimb;
    f.z *= 1.0 + 0.05 * clamp(SND_BASS_ATT * uSoundDrive - 0.6, 0.0, 1.2) * drive;
    // The build, bar by bar: a turn tighter, a storey taller, and the ink turns over.
    f.x = mix(f.x, 1.24, 0.75 * bud);
    gHollowTone += 0.12 * (floor(gClimb) + smoothstep(0.4, 1.0, fract(gClimb)));
    gThorn = mix(shellThorn(n), shellThorn(n + 1.0), go);
    gThorn = clamp(gThorn + 1.4 * neonKnob(4) + 0.7 * gHollowForm + 0.9 * gHeld + 0.14 * min(gClimb, 6.0), 0.0, 1.4) + 0.35 * gSnare * gPulse;
    // A tall window gets a taller, slimmer tower.
    float narrow = smoothstep(1.0, 0.5, uSceneView.x);
    f.y *= 1.0 + 0.30 * narrow;
    gForm = vec4(log(f.x) / HOLLOW_TAU, f.y, f.z, f.w);
    gLip = 0.10 + 0.28 * gKick * gPulse;
    gWave = 0.13 * smoothstep(0.0, 0.25, gKick) * gPulse;
    gWaveAt = -mix(18.0, 0.0, gKick);
    gHoard = 1.0 + 0.32 * min(gClimb, 7.0) + 0.6 * gThump * gPulse + 1.0 * gDrop;
    gOut = clamp(0.45 + 0.35 * sin(HOLLOW_TAU * hollowPhase(260.0)) + 0.6 * gHeld - 0.8 * bud, 0.0, 1.2);
    gLine = gBeats * 4.0;
    gWarpAxis = 0.9 * neonFlow() + 0.08 * sin(w * 0.7);
    // Its height: the axis runs from the apex to the ring at the lip, the ring's foot on the sand.
    gTall = 5.3 / (gForm.y + gForm.z * gForm.w + 0.15);
    gTall = min(gTall, mix(2.45, 1.85, narrow) / (1.0 + gForm.z));
    float mid = clamp(SND_MID_ATT * uSoundDrive - 0.7, 0.0, 1.2) * drive;
    float turn = -1.60 + 0.45 * sin(HOLLOW_TAU * hollowPhase(95.0)) + 0.25 * mid + 0.15 * gPan;
    float lean = 0.16 + 0.10 * sin(HOLLOW_TAU * hollowPhase(120.0) + 1.0);
    mat3 ry = mat3(cos(turn), 0.0, -sin(turn), 0.0, 1.0, 0.0, sin(turn), 0.0, cos(turn));
    mat3 rz = mat3(cos(lean), -sin(lean), 0.0, sin(lean), cos(lean), 0.0, 0.0, 0.0, 1.0);
    gTurn = ry * rz;
    float foot = (gForm.y + gForm.z * gForm.w) * gTall;
    gApex = vec3(0.0, SHELL_FLOOR + 0.92 * foot + 0.05, 0.0);
    // The lip stands out on one side; the whole of it is set in the middle.
    gApex.x = 0.10 * foot - 0.22 * gTall;
    gMouth = gApex + (vec3(1.0, -gForm.y, 0.0) * gTall) * gTurn;
    gGape = 0.30 + 0.30 * sin(HOLLOW_TAU * hollowPhase(170.0)) + 0.5 * gKickBounce * gPulse;
    gLampTurn = shellSpin(0.25 * HOLLOW_TAU * gBars * 0.5, 0.6 + 0.3 * sin(gWalk * 0.8));
    gTetraTurn = shellSpin(-0.25 * HOLLOW_TAU * gBars * 0.5 + 0.6, 0.5 + 0.5 * sin(gWalk * 0.6 + 1.0));
}

/** The shell at p: a distance, and gAt. */
float shellTower(vec3 p) {
    vec3 q = gTurn * (p - gApex) / gTall;
    q.y = -q.y;
    // The axis bends.
    q.x += gWarpAxis * 0.25 * sin(q.y * 1.6);
    float r = length(q.xz);
    float k = gForm.x;
    float th = r > 1.0e-4 ? atan(q.z, q.x) : 0.0;
    if (th > 0.0) th -= HOLLOW_TAU;
    vec2 c = vec2(1.0, gForm.y);
    float big = max(length(vec2(r, q.y)), 1.0e-3);
    // Which turn: the one whose ring stands as far from the apex as the point does.
    float turns = floor((log(big / length(c)) / k - th) / HOLLOW_TAU + 0.5);
    float best = 9.0;
    vec4 at = vec4(0.0);
    for (int i = 0; i < 4; i++) {
        // The turns next to it as well, and always the lip, if it is round the corner.
        float m = i < 3 ? turns + float(i) - 1.0 : 1.0;
        if (m > 1.0 || (i == 3 && turns > -0.5)) break;
        float phi = th + HOLLOW_TAU * m;
        // Past the lip the ring stands still, and the way to it is round the axis.
        float past = max(phi, 0.0);
        if (past > 1.6) continue;
        phi = min(phi, 0.0);
        float e = exp(k * phi);
        if (e < 0.02) continue;
        float s = gForm.z * e * (1.0 + gLip * exp(phi * 3.0));
        float wave = phi - gWaveAt;
        s *= 1.0 + gWave * exp(-0.5 * wave * wave);
        vec2 v = vec2(r, q.y) - c * e;
        float psi = atan(v.y, v.x);
        // Ribs, and thorns where a rib meets a keel; between them smaller ribs and thorns.
        float rib = abs(cos(phi * 3.5));
        float keel = abs(cos(psi * 1.5 + 0.55));
        rib *= rib * rib;
        keel *= keel * keel;
        float spike = rib * rib * rib * keel * keel;
        float rib2 = abs(cos(phi * 14.0));
        float keel2 = abs(cos(psi * 6.0 + 0.55));
        float swell = 0.030 * rib + 0.016 * cos(psi * 14.0) + 0.010 * cos(phi * 28.0) + gThorn * (0.06 * rib + 0.52 * spike + 0.05 * rib2 * rib2 * keel2 * keel2 * (0.4 + rib));
        // The ring is taller than wide, and drawn to a canal below.
        v.y /= gForm.w;
        v.x += 0.18 * v.y * v.y / s;
        float l = length(v);
        float d = l - s * (1.0 + swell * step(-3.0, v.x));
        d *= 0.88 / (1.0 + 0.5 * min(gThorn, 1.0));
        float in2 = 0.0;
        if (m > -0.5) {
            // The last turn is hollow: a wall with an edge at the lip.
            float wall = 0.045 + 0.060 * exp(phi * 6.0);
            if (d < -wall) in2 = 1.0;
            d = abs(d + wall) - wall;
        }
        if (past > 0.0) d = length(vec2(max(d, 0.0), r * sin(min(past, 1.5708))));
        if (d < best) at = vec4(phi, psi, s, in2);
        best = hollowSmin(best, d, 0.05 * e);
    }
    gAt = at;
    return best * gTall * 0.85;
}

float shellSand(vec2 p) {
    float h = 0.10 * sin(p.x * 0.9 + 0.6 * sin(p.y * 0.7)) * cos(p.y * 0.6 + 0.4);
    // The sand is drawn up round the foot of the tower.
    float r2 = dot(p, p);
    return h + 0.30 * exp(-0.8 * r2);
}


float hollowMap(vec3 p) {
    if (gHollowChaos > 0.0) p += gHollowChaos * 0.06 * sin(p.yzx * 4.1 + uTime * HOLLOW_RATE(1500) + vec3(0.0, 2.1, 4.2));
    gMat = 1.0;
    vec3 mid = vec3(gApex.x * 0.4, 0.5 * (gApex.y + SHELL_FLOOR), 0.0);
    vec3 far = abs(p - mid) - vec3(2.15 + 0.5 * gThorn, 0.5 * (gApex.y - SHELL_FLOOR) + 0.4, 2.15 + 0.5 * gThorn);
    float box = max(far.x, max(far.y, far.z));
    float d = box > 0.35 ? length(max(far, 0.0)) : shellTower(p);
    // The lamp in the mouth: Menger's sponge, turning, that comes out with the drop and swells to a
    // diamond and back. Each cut is the last one three times smaller, its arms opened by the kick.
    vec3 q = gTurn * (p - gMouth) - vec3(0.0, 0.0, 0.15 + 0.45 * gOut) * gForm.z * gTall;
    float size = gForm.z * gTall * (0.42 + 0.22 * gOut);
    float lamp = length(q) - 1.75 * size;
    if (lamp > 0.25) d = min(d, lamp);
    else {
        vec3 b = gLampTurn * q / size;
        vec3 k = abs(b) - 0.80;
        float cube = length(max(k, 0.0)) + min(max(k.x, max(k.y, k.z)), 0.0) - 0.06;
        float gem = (dot(abs(b), vec3(1.0)) - 1.75) * 0.577;
        float web = -1.0;
        float cut = 0.0;
        float s = 1.16;
        for (int i = 0; i < 3; i++) {
            vec3 c = abs(mod(b * s + 1.0, 2.0) - 1.0);
            c = max(c, c.yzx);
            float arm = (0.56 + 0.10 * gThump * gPulse - min(c.x, min(c.y, c.z))) / s;
            if (arm > web) {
                web = arm;
                cut = float(i);
            }
            s *= 3.0;
        }
        lamp = max(mix(cube, gem, 0.5 - 0.5 * cos(HOLLOW_TAU * 0.125 * gBars)), web) * 0.9 * size;
        if (lamp < d) {
            gMat = 2.0;
            gAt = vec4(b, cut);
            d = lamp;
        }
    }
    float up = p.y - SHELL_FLOOR;
    if (up > 1.6) return min(d, up - 1.2);
    float sand = (up - shellSand(p.xz)) * 0.9;
    if (sand < d) gMat = 0.0;
    d = hollowSmin(d, sand, 0.10);
    // The script as a solid: Pascal's triangle one dimension up, a tetrahedron of tetrahedra, hung in the air.
    q = p - gTetraAt;
    float ball = length(q) - 1.05;
    if (ball > 0.2) d = min(d, ball);
    else {
        vec3 z = gTetraTurn * q / 0.58;
        float scale = 1.0;
        for (int i = 0; i < 5; i++) {
            if (z.x + z.y < 0.0) z.xy = -z.yx;
            if (z.x + z.z < 0.0) z.xz = -z.zx;
            if (z.y + z.z < 0.0) z.yz = -z.zy;
            z = 2.0 * z - 1.0 - gGape * 0.25;
            scale *= 0.5;
        }
        float tetra = (max(max(-z.x - z.y - z.z, z.x + z.y - z.z), max(z.y + z.z - z.x, z.x - z.y + z.z)) - 1.0) * 0.577 * scale * 0.58;
        if (tetra < d) {
            gMat = 3.0;
            gAt = vec4(z, scale);
            d = tetra;
        }
    }
    // A ring with a square section that has turned three quarters round when it meets itself.
    q = p - gRingAt;
    q.yz = hollowRot(0.5) * q.yz;
    ball = length(q) - 0.75;
    if (ball > 0.2) d = min(d, ball);
    else {
        float a = atan(q.z, q.x);
        vec2 c = hollowRot(a * 0.75 + 0.25 * HOLLOW_TAU * hollowPhase(150.0) * 4.0) * vec2(length(q.xz) - 0.46, q.y);
        vec2 k = abs(c) - 0.125 - 0.03 * gSnare * gPulse;
        float ring = (length(max(k, 0.0)) + min(max(k.x, k.y), 0.0) - 0.015 + 0.012 * cos(a * 24.0)) * 0.6;
        if (ring < d) {
            gMat = 5.0;
            gAt = vec4(a, c, 0.0);
            d = ring;
        }
    }
    return d;
}

float shellField(vec3 p) {
    float m = 0.0;
    // One map call in a loop, as lib_hollow_march's hollowField: the world, then Life's births while they live.
    for (int i = min(int(uLife), 0); i < 4; i++) {
        if (i > 0 && !growBorn(i - 1)) continue;
        float c = hollowMap(i == 0 ? p : growBirthAt(i - 1, p));
        m = i == 0 ? c : min(m, growBirthDist(c));
    }
    return m;
}

/** C(n, k) modulo p by Lucas: digit by digit. 0 where it divides, else 1 .. p-1. */
int shellPascal(int n, int k, int p) {
    if (k < 0 || k > n) return 0;
    int v = 1;
    for (int i = 0; i < 7; i++) {
        int a = n % p;
        int b = k % p;
        if (b > a) return 0;
        // Only C(2, 1) = 2 is not 1 among digits below 3.
        if (a == 2 && b == 1) v = (v * 2) % p;
        n /= p;
        k /= p;
        if (n == 0) break;
    }
    return v;
}

/** The script with cells 2^l (3^l) lines across: x the line, y the place in it, ring places round. */
float shellScriptAt(vec2 c, float ring, float l) {
    int sum = 0;
    float block = floor(c.x / 64.0);
    // This block's rule: read modulo two or three.
    int p = hollowHash(mod(block, 256.0) + 91.0) < 0.55 ? 2 : 3;
    float size = p == 2 ? exp2(l) : pow(3.0, floor(l * 0.63 + 0.3));
    for (int i = 0; i < 4; i++) {
        // Every other seed is set down half a block late, where the others' tents stand empty.
        float late = 32.0 * float(i % 2);
        float b = floor((c.x - late) / 64.0) - float(i / 2);
        float h = hollowHash(mod(b, 256.0) * 3.0 + float(i % 2) * 131.0);
        float n = c.x - late - b * 64.0;
        float x = mod(c.y - (h + 0.5 * float(i % 2)) * ring + 0.5 * ring, ring) - 0.5 * ring;
        // A seed's tent, closing again after its hundred and twenty eighth line.
        if (abs(x) > min(n, 128.0 - n)) continue;
        sum += shellPascal(int(n / size), int(floor((x + n) * 0.5 / size)), p);
    }
    sum = sum % p;
    return sum == 0 ? 0.0 : sum == 1 ? 1.0 : 0.6;
}

/** The script, as fine as a pixel (`foot` lines) lets it be. */
float shellScript(vec2 c, float ring, float foot) {
    float l = max(log2(max(foot, 1.0e-3) * 1.6), 0.0);
    float a = shellScriptAt(c, ring, floor(l));
    float f = smoothstep(0.3, 1.0, fract(l));
    if (f > 0.0) a = mix(a, shellScriptAt(c, ring, floor(l) + 1.0), f);
    return mix(a, 0.35, smoothstep(3.0, 4.5, l));
}

/** How far the shell is melted into the hall, 0..1, and how far the hall is folded into a kaleidoscope. */
float gMelt;
float gFold;

/** v folded into n mirrored sectors, the whole wheel turned by spin. */
vec2 shellWheel(vec2 v, float n, float spin) {
    float s = HOLLOW_TAU / n;
    float a = abs(mod(atan(v.y, v.x) + spin, s) - 0.5 * s);
    return length(v) * vec2(cos(a), sin(a));
}

/**
 * The hall's own tide: zigzag rings about the tower, the sand's and the shell's, going on up the wall; a second set
 * a little off beats against the first (moire), and both are stirred twice. rgb the bands, w how wide the beat is
 * open.
 */
vec4 shellTide(vec2 v) {
    // Eight mirrors that come and go.
    v = mix(v, shellWheel(v, 8.0, -0.1 * gBeats), gFold);
    // The mids stir it deeper; the kick runs out through it as one ring, over the tower and the hall alike.
    float swing = 1.0 + 1.2 * neonKnob(2) + 0.6 * clamp(SND_MID_ATT * uSoundDrive - 0.5, 0.0, 1.5) * gDrive;
    float beat1 = (length(v) - mix(2.6, 0.1, gKick)) * 3.0;
    v *= 1.0 - 0.14 * clamp(SND_BASS_ATT * uSoundDrive - 0.9, -0.5, 1.2) * gDrive;
    v *= 1.0 - 0.20 * exp(-beat1 * beat1) * smoothstep(0.0, 0.25, gKick) * gPulse;
    vec2 q = v;
    q += swing * 0.30 * sin(q.yx * 1.7 + HOLLOW_TAU * vec2(hollowPhase(130.0), hollowPhase(-170.0)));
    q += swing * 0.22 * sin(q.yx * 3.1 + 1.3 - HOLLOW_TAU * vec2(hollowPhase(210.0), hollowPhase(-90.0)));
    float r = length(q);
    float a = atan(q.x, q.y) / HOLLOW_TAU;
    float zig = abs(fract(a * 14.0 + 0.10 * sin(r * 3.0 + v.x)) - 0.5);
    float x = 3.1 * log(r + 0.25) + 0.75 * zig * smoothstep(0.1, 0.9, r) - gLine / 32.0;
    vec2 o = q - vec2(0.10 * sin(HOLLOW_TAU * hollowPhase(110.0)), 0.12);
    float y = 6.2 * log(length(o) + 0.25) + 1.35 * zig * smoothstep(0.1, 0.9, r) - gLine / 16.0;
    float n = floor(x);
    float f = x - n;
    vec3 c = mix(hollowCol(gHollowTone + 0.11 * n + 0.4), hollowCol(gHollowTone + 0.11 * n + 0.51), smoothstep(0.75, 1.0, f));
    float beat = smoothstep(0.15, 0.32, abs(fract(x * 2.0 - y + 0.5) - 0.5));
    float bar = smoothstep(0.20, 0.30, abs(fract(x * 2.0) - 0.5));
    c = mix(c * 0.16, c, mix(bar, 1.0 - bar, beat));
    // Between two rings a filament burns.
    c += hollowCol(gHollowTone + 0.11 * n + 0.9) * smoothstep(0.045, 0.012, min(f, 1.0 - f)) * (0.9 + 1.4 * gHat);
    return vec4(c, beat);
}

void main() {
    vec2 uv = view();
    hollowSetup();
    taleSetup();
    shellSetup();
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    ro = hollowEye(ro);
    float narrow = smoothstep(1.0, 0.5, uSceneView.x);
    // The eye goes round the tower on the song's bars, down among the ripples and up level with the spire.
    float yaw = 0.60 * sin(gWalk * 0.52 + 0.8) + 0.08 * sin(HOLLOW_TAU * uCamTravel / 64.0);
    float pitch = 0.13 + 0.15 * sin(gWalk * 0.61);
    float dist = 6.2 * mix(1.0, 1.18, narrow) * (1.0 + 0.15 * sin(gWalk * 0.77 + 2.5)) - 1.0 * gBud + 0.5 * gDrop - 0.15 * gKick * gPulse;
    gTetraAt = vec3(-1.75 * mix(1.0, 0.62, narrow), SHELL_FLOOR + 1.05 + 0.10 * sin(HOLLOW_TAU * hollowPhase(180.0)), -1.7);
    gRingAt = vec3(1.95 * mix(1.0, 0.75, narrow), SHELL_FLOOR + 0.48, -0.9);
    ro = vec3(ro.xy * 0.4, -dist);
    ro.yz = hollowRot(pitch) * ro.yz;
    rd.yz = hollowRot(pitch) * rd.yz;
    ro.xz = hollowRot(yaw) * ro.xz;
    rd.xz = hollowRot(yaw) * rd.xz;
    ro.y = max(ro.y - 0.35, mix(-1.4, -1.0, narrow));
    gEye = ro;
    float px = 1.0 / (uResolution.y * 0.5 * uCamFocal);

    float n = HOLLOW_STEPS;
    float t = 0.3 + 0.05 * hollowDither();
    float far = dist + 7.0;
    bool hit = false;
    for (int i = 0; i < HOLLOW_MAX_STEPS; i++) {
        if (float(i) >= n || t > far) break;
        float d = shellField(ro + rd * t);
        if (d < 0.0012 * t || (float(i) >= n - 1.0 && d < 0.02 * t)) {
            hit = true;
            break;
        }
        t += d;
    }
    vec3 pearl = shellInk(vec3(1.0, 0.78, 0.55), 0.10);
    vec3 mist = shellInk(vec3(0.02, 0.10, 0.14), 0.55) * 0.55;
    // The hall: a round wall of the same script, cut through, with the light of another day behind it.
    float wall = 9.5;
    float qa = max(dot(rd.xz, rd.xz), 1.0e-4);
    float qb = dot(ro.xz, rd.xz);
    float tw = (-qb + sqrt(max(qb * qb - qa * (dot(ro.xz, ro.xz) - wall * wall), 0.0))) / qa;
    vec3 wp = ro + rd * tw;
    float wa = atan(wp.x, wp.z) / HOLLOW_TAU;
    // The wall is wound too: a ramp climbs it, and every storey is a turn of the script.
    float climb = wp.y + 2.6 * wa * 2.0 + 0.5;
    float storey = floor(climb / 5.2);
    float in2 = climb - 5.2 * storey;
    float sill = smoothstep(0.0, 0.08, in2 - 0.55) * smoothstep(0.0, 0.08, 5.2 - in2);
    vec2 wc = vec2(in2 * 25.0 - 8.0, (wa + 0.13 * storey) * 896.0);
    // What stands on the wall is stirred, the more the longer a build climbs.
    gMelt = clamp(0.24 + 0.14 * sin(gWalk * 0.8 + 1.0) + 0.30 * gBud - 0.10 * gDrop, 0.0, 0.8);
    gFold = clamp(smoothstep(0.3, 1.0, sin(gWalk * 0.52 + 1.2)) + gBud, 0.0, 1.0);
    wc += (3.0 + 7.0 * gMelt) * vec2(sin(wc.y * 0.045 + HOLLOW_TAU * hollowPhase(120.0)), sin(wc.x * 0.09 + wc.y * 0.02 - HOLLOW_TAU * hollowPhase(160.0)));
    vec2 tideAt = uv * 1.25 + vec2(0.0, 0.10);
    vec4 tide = shellTide(tideAt);
    float lace = shellScript(wc + vec2(0.5 * gLine + 640.0, 0.0), 224.0, tw * px * 25.0);
    // A finer lattice hangs behind the first and slides the other way.
    float lace2 = shellScript(vec2(wc.x * 1.9 + 900.0 - 0.5 * gLine, wc.y * 2.0 + 40.0), 224.0, tw * px * 50.0);
    float dawn = 0.45 + 0.55 * cos(wa * HOLLOW_TAU * 1.0 + 0.4);
    vec3 beyond = mix(shellInk(vec3(0.05, 0.55, 0.60), 0.52 + 0.3 * wa), shellInk(vec3(1.0, 0.45, 0.35), 0.15 + 0.2 * wa), smoothstep(0.5, 5.0, in2));
    float band = gNotes[int(mod(floor(in2 * 2.3) + 5.0 * storey + 24.0, 12.0))];
    vec3 col = mix(mist * 0.7, beyond * (0.30 + 0.30 * dawn + 0.9 * band * band), sill * lace);
    col += shellInk(beyond.zxy, 0.8) * sill * (1.0 - lace) * (0.05 + 0.16 * lace2) * (0.6 + 0.6 * dawn);
    // The sill of every storey is a living line: the spectrum, all the way round.
    float level = sndSpectrum(0.04 + 0.86 * abs(fract(wa * 3.0) * 2.0 - 1.0)) * gDrive;
    col += beyond * (0.5 + 1.2 * level) * exp(-(10.0 + 8.0 * level) * abs(in2 - 0.5 - 0.9 * level));
    // Behind the lattice, and between the storeys, the rings run on.
    col = mix(col * 0.75, mist, 0.15);
    col += tide.rgb * (0.25 + 0.10 * gDrive + 0.10 * gKick * gPulse) * (1.0 - 0.75 * sill * lace);
    // It is dimmer behind the tower, so that the tower stands out before it goes back in.
    col *= 0.55 + 0.45 * smoothstep(0.15, 0.95, length(uv));
    vec3 open3 = col;
    float end = tw;
    vec3 lamp = gMouth + vec3(0.0, 0.1, 0.45) * gTurn;
    if (hit) {
        vec3 p = ro + rd * t;
        end = t;
        float mat = gMat;
        vec4 at = gAt;
        vec2 e = vec2(1.0, -1.0) * 0.0014 * t;
        vec3 g = vec3(0.0);
        vec3 nor = -rd;
        float occ = 1.0;
        for (int i = min(int(uLife), 0); i < 5; i++) {
            if (i == 4 && dot(g, g) > 1.0e-18) nor = normalize(g);
            vec3 k = i == 0 ? e.xyy : i == 1 ? e.yyx : i == 2 ? e.yxy : i == 3 ? e.xxx : nor * 0.20;
            float d = shellField(p + k);
            if (i < 4) g += k * d;
            else occ = 0.25 + 0.75 * clamp(d / 0.16, 0.0, 1.0);
        }
        float foot = t * px;
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float fine = clamp(1.0 + 2.0 * neonKnob(1), 0.0, 2.0);
        vec3 key = normalize(vec3(-0.55, 0.75, -0.55));
        float dif = max(dot(nor, key), 0.0);
        vec3 toLamp = lamp - p;
        float ll = dot(toLamp, toLamp);
        float warm = max(dot(nor, toLamp) / sqrt(ll) + 0.1, 0.0) * gHoard / (0.3 + 1.1 * ll);
        vec3 film = 0.5 + 0.5 * cos(HOLLOW_TAU * (vec3(0.0, 0.33, 0.67) + 1.5 * ndv + 0.35 * p.y + 0.15 * sin(p.x * 4.0 + p.z * 3.0) + gTension * 0.3));
        film = mix(film, hollowCol(gHollowTone + 0.6 * ndv + 0.2 * p.y), 0.3);
        vec3 base = vec3(0.0);
        vec3 glow = vec3(0.0);
        float gloss = 0.6;
        float nacre = 0.0;
        // The same rings, bent by the shape they run over.
        vec2 lens = vec2((hollowRot(-yaw) * nor.xz).x, nor.y);
        vec3 bands = shellTide(tideAt + 0.45 * lens * (1.0 - 0.6 * ndv)).rgb;
        if (mat < 0.5) {
            // Dark sand in ripples. The script runs out over it from the foot of the tower, ring after ring, as light.
            float rip = sin(p.z * 34.0 + 3.0 * sin(p.x * 1.7) + 1.2 * sin(p.z * 1.1 + p.x)) * smoothstep(0.05, 0.012, foot);
            base = mix(shellInk(vec3(0.03, 0.05, 0.14), 0.65) * 0.40, shellInk(vec3(0.16, 0.06, 0.24), 0.75) * 0.45, 0.5 + 0.22 * rip + 0.2 * sin(p.x * 1.1 + 2.0 * sin(p.z * 0.6)));
            float r = length(p.xz);
            vec2 c = vec2(r * 18.0 - 0.5 * gLine + 4096.0, (atan(p.x, p.z) / HOLLOW_TAU + 0.5) * 448.0);
            float light = shellScript(c, 224.0, foot * 18.0 / max(-rd.y, 0.2));
            float block = floor(c.x / 64.0);
            float note = gNotes[int(mod(floor(c.y / 37.3333), 12.0))];
            glow = mix(shellInk(vec3(1.0, 0.62, 0.30), 0.12), hollowCol(gHollowTone + 0.23 * block), 0.55) * light * (0.30 + 0.25 * gDrive + 0.7 * note * note) * exp(-0.012 * r * r) * occ;
            // Between its tents run the rings of the sand itself, zigzag, a colour to each and a note to each place.
            float zig = r * 3.4 + 1.5 * abs(fract(c.y / 5.0909) - 0.5) * (1.0 + 0.6 * sin(r * 2.3)) + 0.10 * sin(c.y * 0.12 + r) - gLine / 64.0;
            float ring = abs(fract(zig) - 0.5);
            float soft = 0.05 + foot * 4.0 / max(-rd.y, 0.2);
            glow += hollowCol(gHollowTone + 0.17 * floor(zig) + 0.4) * smoothstep(0.17 + soft, 0.17 - soft, ring) * (1.0 - light) * (0.10 + 0.10 * gDrive + 0.5 * note * note) * occ;
            gloss = 0.15;
        } else if (mat < 1.5) {
            if (at.w > 0.5) {
                nacre = 1.0;
                base = vec3(0.9, 0.82, 0.80);
            } else {
                // The script: a line of growth each half beat, as many places round the whorl.
                float lines = 448.0;
                vec2 c = vec2(-at.x / HOLLOW_TAU * lines + gLine, (at.y / HOLLOW_TAU + 0.5) * lines);
                c.x = c.x + 1024.0;
                float cell = HOLLOW_TAU * at.z * gTall * gForm.w / lines;
                float s = shellScript(c, 224.0, foot / cell / max(ndv, 0.25));
                float place = floor(c.y / 37.3333);
                float block = floor(c.x / 64.0);
                float hue = 0.12 * block + 0.05 * place;
                vec3 ivory = mix(vec3(1.0, 0.93, 0.80), shellInk(vec3(1.0, 0.80, 0.60), 0.1), 0.4);
                vec3 dark = mix(shellInk(vec3(0.42, 0.10, 0.04), 0.15 + hue), hollowCol(gHollowTone + 0.55 + hue) * 0.6, clamp(0.5 + neonKnob(3), 0.0, 1.0));
                float ink = clamp(s * fine, 0.0, 1.0);
                // The ground takes a colour of its own from each band of growth, ivory where the tents are widest.
                vec3 ground = mix(ivory, hollowCol(gHollowTone + 0.95 + hue + 0.10 * sin(at.y)) * 1.15, 0.30 + 0.35 * clamp(0.5 + neonKnob(3), 0.0, 1.0));
                base = mix(ground, dark * 0.6, ink);
                // Between the tents the ground is drawn too: fine chevrons, one point to each place of the script.
                float zig = c.x * 0.35 + 9.0 * abs(fract(c.y / 37.3333) - 0.5) * (1.0 + 0.5 * sin(c.x * 0.055));
                float thread = smoothstep(0.62, 0.95, abs(sin(zig * 0.9 + 1.3 * sin(at.y * 3.0)))) * smoothstep(2.6, 0.9, foot / cell);
                base = mix(base, mix(hollowCol(gHollowTone + 0.75 + hue) * 0.55, dark, 0.3), 0.8 * (1.0 - ink) * thread * smoothstep(0.0, 0.7, fine));
                // Growth lines, and three bands where the pigment runs dark.
                base *= 1.0 - 0.18 * (0.5 + 0.5 * cos(at.x * 48.0)) * smoothstep(0.012, 0.004, foot);
                float stripe = smoothstep(0.55, 0.9, abs(cos(at.y * 1.5 + 0.55)));
                base = mix(base, mix(vec3(1.0, 0.35, 0.22), hollowCol(gHollowTone + 0.18 + hue), 0.4) * (0.4 + 0.6 * base), 0.55 * stripe);
                base = mix(base, bands * 1.3, 0.7 * gMelt * (1.0 - 0.7 * ink));
                float note = gNotes[int(mod(place, 12.0))];
                float fresh = exp(at.x * 0.45);
                glow = hollowCol(gHollowTone + place / 12.0 * 1.6) * ink * (note * note * 1.5 + 0.22) * (0.45 + fresh);
                float wave = at.x - gWaveAt;
                glow += pearl * gWave * 5.0 * exp(-0.8 * wave * wave) * (0.3 + 0.7 * (1.0 - ink));
                nacre = 0.18;
            }
        } else if (mat < 2.5) {
            // The sponge: a colour to each size of cut, dark bars outside and a fire at its heart.
            vec3 b = at.xyz;
            float core = 1.0 - smoothstep(0.45, 0.95, length(b) * 0.75);
            base = mix(hollowCol(gHollowTone + 0.15 + 0.12 * b.y), hollowCol(gHollowTone + 0.55 + 0.25 * b.x), 0.5 * at.w);
            glow = (pearl * 0.9 * core + base * (0.10 + 0.9 * core)) * min(gHoard, 3.0) * (0.55 + 0.45 * cos(HOLLOW_TAU * (length(b) * 1.5 - 0.5 * gBeats)));
            nacre = 0.2;
        } else if (mat < 3.5) {
            // The tetrahedra: a colour to each corner of the last fold, notes along the edges.
            vec3 k = abs(at.xyz);
            float id = floor(4.0 * hollowHash(floor(at.x * 0.5 + 7.0) + 3.0 * floor(at.y * 0.5 + 7.0)));
            base = mix(hollowCol(gHollowTone + 0.18 * id + 0.12 * (p.y - gTetraAt.y) + 0.3), bands * 1.4, 0.4 * gMelt);
            float edge = smoothstep(0.35, 0.05, min(abs(k.x - k.y), min(abs(k.y - k.z), abs(k.z - k.x))));
            float note = gNotes[int(mod(floor((p.y - gTetraAt.y) * 7.0) + 12.0, 12.0))];
            glow = hollowCol(gHollowTone + 0.75) * edge * (0.12 + 0.9 * note * note) + base * 0.12;
            nacre = 0.25;
        } else {
            // The ring: four sides that are one, stripes that run along it without an end.
            float side = abs(at.y) > abs(at.z) ? (at.y > 0.0 ? 0.0 : 2.0) : (at.z > 0.0 ? 1.0 : 3.0);
            float run = (at.x / HOLLOW_TAU + 0.5) * 12.0 + 0.5 * side - gBeats;
            float bar = smoothstep(0.20, 0.30, abs(fract(run) - 0.5));
            base = mix(hollowCol(gHollowTone + 0.10 + 0.06 * side), hollowCol(gHollowTone + 0.60) * 0.35, bar);
            glow = base * (0.12 + 0.9 * gHat * gPulse) * (1.0 - bar);
        }
        float rim = pow(1.0 - ndv, 3.0);
        vec3 ref = reflect(rd, nor);
        vec3 sky = mix(mist * 1.5, shellInk(vec3(0.65, 0.90, 1.0), 0.5), smoothstep(-0.2, 0.9, ref.y));
        base = mix(base, film * 0.8 + 0.05, nacre * 0.75);
        col = base * (0.10 + 0.85 * dif * vec3(1.0, 0.95, 0.88) + 0.30 * sky * (0.5 + 0.5 * nor.y) + 1.9 * warm * pearl) * occ;
        col += film * nacre * (0.15 + 0.45 * rim + 0.5 * gHat * gPulse * pow(max(dot(ref, key), 0.0), 4.0)) * occ;
        vec3 bounce = mix(shellInk(vec3(0.05, 0.55, 0.60), 0.52), shellInk(vec3(1.0, 0.45, 0.35), 0.15), 0.5 + 0.5 * sin(ref.x * 2.0 + ref.y * 3.0));
        col += bounce * rim * (mat < 0.5 ? 0.15 : 0.55) * occ;
        col += (pow(max(dot(ref, key), 0.0), 48.0) * 0.9 + pow(max(dot(ref, normalize(toLamp)), 0.0), 30.0) * pearl * 0.6 / (0.4 + ll)) * gloss * occ;
        col += glow * gHollowGlow;
        // Its edges go back into the rings, and the far sand is lost in them.
        col = mix(col, open3, clamp(gMelt * 1.6 * pow(1.0 - ndv, 4.0) * (mat < 2.5 ? 1.0 : 0.4), 0.0, 0.8));
        col = mix(col, open3, 1.0 - exp(-0.0045 * max(t - 4.0, 0.0) * t));
    }
    // The lamp's light in the air, and dust that turns in it.
    vec3 s = lamp - ro;
    float along = dot(s, rd);
    if (along < end + 0.4) {
        float hd = dot(s - rd * along, s - rd * along);
        col += pearl * 0.020 * gHoard * (0.4 + gOut) / (0.12 + hd);
    }
    for (int i = 0; i < 2; i++) {
        float f = float(i);
        vec2 v = uv * (4.0 + 4.0 * f) + vec2(64.0 * hollowPhase(5.0 + 3.0 * f), 0.5 * sin(HOLLOW_TAU * hollowPhase(180.0) + f));
        vec2 c = floor(v);
        float h = hollowHash(mod(c.x, 64.0) * 17.0 + c.y * 59.0 + f * 7.0);
        vec2 o = fract(v) - 0.5 - 0.35 * vec2(sin(h * 40.0), cos(h * 91.0));
        col += pearl * exp(-dot(o, o) * (300.0 + 500.0 * h)) * step(0.6, h) * (0.20 + 0.8 * gHat);
    }
    fragColor = hollowFinish(col, 0.88);
}
