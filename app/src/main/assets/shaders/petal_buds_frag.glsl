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
//#include lib_shade

// Petal Buds: a garden that breaks open at one point, and every flower in it is on its way through the break.
//
// Fractal family: parabolic implosion. The map z -> z + z^2 has a cauliflower for its Julia set, closed at one point.
// Add a little (z + z^2 + e) and the wall opens there: a gate between two posts, slow to pass, and the cauliflower breaks up
// into spirals of cauliflowers, for ever. The slower the passage, the finer the garden, and each whole step more in the
// passage it closes and breaks once again.
//
// THE FLOWERS stand on the flow through the gate. Its own clock (the Fatou coordinate) is a square net that fits the garden at
// every size, and in every cell of it grows one flower; as the clock runs they all move on, small ones out of the seams, great
// ones past the eye. Where two cells meet in a saddle, one flower parts into two. THE SILK under them is drawn along the lanes,
// and between the flowers it winds into curls: arms of light strung with beads, beads on the beads. On every petal sit buds in
// rows, twice as many and half as large toward the rim, as they do on the edge of the cauliflower.
// THE WELL: seen from a gatepost the garden is its own likeness at every turn, so round that post it is laid on a dish with a
// shaft in the middle, and goes down it without end.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         lifts the whole garden, flowers and seams
//   kick         a ring runs out of the well; the flowers fly open as it passes, the seams light
//   snare        winds the petals round, and they spring back
//   mids         open the flowers
//   notes        each flower has its note and lights with it
//   hats         glint on rims and seams
//   pitch        the height of the light
//   build        a bar at a time nearer and over the well; every bar the garden breaks and closes once more
//   drop         down the shaft, wound round with spirals of flowers
//   section      another side of the well, the next hues
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Bloom ring    how far the beat opens the flowers
//   TEXTURE  Petal veins   plain petals on bare silk .. full whorls, veins and threads
//   FLOW     Silk drift    still ground .. silk that sways and carries the flowers
//   TONE     Season        the hues
//   BUILD    Gate          few great spirals .. many fine ones, higher
//   SPACE    Well          a wide garden .. close above a great shaft
//
// Speed runs the clocks. Morph slows the gate, Warp sways the silk, Turbulence tilts the gate, Formula adds a cube to the map and
// points the petals, Front layer the flowers' size, Back layer the rise of the dish. Written from scratch.

#define BU_TAU 6.2831853
#define BU_N 60
#define BU_STEPS 36
#define BU_INKS 16

vec3 gInk[BU_INKS];
vec2 gEps;         // how far the gate stands open (c - 1/4)
vec2 gS;           // its half width
vec2 gCub;         // the third petal: a cube term
vec2 gPost;        // the gatepost we stand at
vec2 gLam, gLogLam;
vec2 gB2, gB3;
float gCrawl;      // how far the garden has crept into the post, in turns of its own likeness
float gR;          // the well's radius
float gC;          // the dish's rise
float gSwell;
float gCrease;
float gPhase;
float gRing, gRingOn;
float gSwim, gT;
vec2 gBend;

float fDist;       // to the nearest seam, in radii
float fCount;      // how many steps it takes to fly off
vec2 fGate;        // where the last passage through the gate went: along, across
float fGateSize;   // how large that chart is drawn here
float fPass;
vec4 fBud;
float fWhorl, fName, gKickAt;
vec2 fCell;
float fGround;
float fOpen, gCrawlAt, gWind;
bool gNear;         // the ray has come to rest: now the fine work
float gFrill;
vec2 fNest;        // a bud on a petal: how high on it, and its row
vec4 fCurl;        // the curls: across an arm, along it, and how small they are
float gCurl;
vec3 gLeaf;        // a petal's shoulders, its point, and how much smaller each whorl is
float gOpen, gBump;
float fRoom;       // how large its cell leaves a flower to grow

vec2 cmul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 cdiv(vec2 a, vec2 b) { return vec2(dot(a, b), a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-12); }
vec2 cexp(vec2 a) { return exp(a.x) * vec2(cos(a.y), sin(a.y)); }
vec2 clog(vec2 a) { return vec2(0.5 * log(max(dot(a, a), 1e-24)), atan(a.y, a.x)); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    d = d * d * (3.0 - 2.0 * d);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

/** Half round bumps, one to a whole number. */
float scallop(float u) { u = 2.0 * fract(u) - 1.0; return sqrt(max(1.0 - u * u, 0.0)); }

/** A flower in a cell one wide, its petals in three whorls. x: below 0 on a petal, and how far in from its rim; y: how far up
 *  the petal, z: across it, -1..1, w: its height. fWhorl says which whorl, 0 the outmost. open_ runs from a bud wound shut over a cup
 *  to a flower full blown. Along the rim of a petal sit buds, toward the rim twice as many of half the size, and again: the edge of the
 *  cauliflower itself. */
vec4 blossom(vec2 f, float open_, float many, float name) {
    float r = length(f);
    float a = (r > 1e-5 ? atan(f.y, f.x) : 0.0) / BU_TAU * many;
    a += gWind * r * many * 0.25 + (1.0 - open_) * (1.0 - open_) * 3.2 * r * (mod(name, 2.0) < 0.5 ? 1.0 : -1.0);
    vec4 b = vec4(1.0, 0.0, 0.0, 0.0);
    float size = mix(0.27, 0.53, open_);
    float wall = fRoom * r / max(max(abs(f.x), abs(f.y)), 1e-5);     // where its neighbour's ground begins, this way
    fWhorl = 0.0;
    for (int i = 0; i < 3; i++) {
        float at = a + 0.5 * float(i);
        float xs = 2.0 * (fract(at) - 0.5), x = abs(xs);               // 0 down the petal's back, 1 between two
        float leaf = 1.0 - pow(x, gLeaf.x);
        // No two petals of a flower are as long.
        float odd = 1.0 + 0.13 * open_ * sin(2.4 * mod(floor(at), many) + 1.7 * name + 2.0 * float(i));
        float frill = 0.90 + gFrill * (0.09 * scallop(2.0 * xs) + 0.05 * scallop(4.0 * xs) + 0.03 * scallop(8.0 * xs));
        float edge = size * odd * frill * mix(0.92 + 0.08 * leaf, pow(max(leaf, 0.0), gLeaf.y) * (1.0 - 0.14 * exp(-22.0 * x * x)), 0.25 + 0.75 * open_);
        // A petal that would reach over the wall is short instead, and rounds off in front of it.
        float full = edge / wall;
        full *= full; full *= full;
        edge /= sqrt(sqrt(1.0 + full));
        float y = r / max(edge, 1e-3);
        float d = r - edge;
        if (d < 0.0) {
            float cup = mix(1.25 * sqrt(max(1.0 - y * y, 0.0)), mix(0.35 + 0.80 * y * sqrt(y), 0.55 + 0.5 * y - 0.8 * y * y * y, smoothstep(0.6, 1.0, open_)), smoothstep(0.0, 0.5, open_));
            // A petal comes down at its rim to what lies under it, so the ray finds a slope there and no cliff.
            float tip = sqrt(smoothstep(1.0, 0.70, y));
            float tall = (0.12 + 0.15 * float(i)) + 0.42 * size / 0.45 * cup * (1.0 - 0.55 * x * x);
            if (gNear) {
                float e = 1.02 - y;
                float row = floor(-log2(e * 1.25));
                float v = 2.0 * (1.0 - e * 1.25 * exp2(row)) - 0.0;     // 0..1 across the row
                float n = exp2(clamp(row, 0.0, 4.0)) * 1.5;
                float c = 2.0 * fract(xs * n + 0.5 * mod(row, 2.0)) - 1.0;
                float q2 = c * c + (2.0 * v - 1.0) * (2.0 * v - 1.0);
                if (row >= 0.0 && row < 5.0) {
                    float dome = sqrt(max(1.0 - 0.95 * q2, 0.0));
                    fNest = vec2(dome, row + 1.0);
                    tall += gFrill * 0.20 * size * exp2(-row) * dome;
                } else fNest = vec2(0.0);
            }
            b = vec4(d, y, xs, i == 0 ? tip * tall : max(mix(b.w, tall, tip), b.w * 0.8) + 0.02 * smoothstep(1.0, 0.95, y));
            fWhorl = float(i);
        } else b.x = b.x > 0.0 ? min(b.x, d) : b.x;
        size *= gLeaf.z;
    }
    return b;
}

/** What escapes: round every corner of the net the lanes curl up, one way here, the other next door. A function with zeros and
 *  poles in a checkerboard gives the curls and, by its logarithm, a finer net wound up in them. */
vec2 curl(vec2 z) {
    vec2 t = vec2(1.0, 0.0);
    z.y = mod(z.y + 1.0, 2.0) - 1.0;
    for (int j = -2; j <= 2; j++) {
        // tan(pi/2 (z - ij))
        vec2 w = 3.14159265 * vec2(z.x, z.y - float(j));
        float ch = cosh(w.y), sh = sinh(w.y);
        vec2 v = vec2(sin(w.x), sh) / max(cos(w.x) + ch, 1e-4);
        t = (j & 1) == 0 ? cmul(t, v) : cdiv(t, v);
    }
    return clog(t);
}

/** The garden's height, in radii, at (log radius, angle) round the post. */
float field(vec2 m) {
    m += gSwim * sin(m.yx * vec2(2.0, 1.7) + vec2(0.31, -0.27) * gT);
    // Seen from the post the garden is its own likeness at every turn of lambda: step to where the map is a plain turn.
    vec2 l = m - gCrawl * gLogLam;
    float k = floor((l.x + 2.7) / gLogLam.x) + 1.0;
    l -= k * gLogLam;
    vec2 q = cexp(l);
    vec2 q2 = cmul(q, q), q3 = cmul(q2, q);
    vec2 w = gPost + q + cmul(gB2, q2) + cmul(gB3, q3);
    vec2 dq = q + 2.0 * cmul(gB2, q2) + 3.0 * cmul(gB3, q3);
    float D = length(dq);
    vec2 gate = vec2(0.0);
    float gd = 1.0, gn = 0.0;
    float pass = 0.0;
    float r2 = 0.0;
    int n = 0;
    for (; n < BU_N; n++) {
        vec2 w2 = cmul(w, w);
        vec2 v = w + w2 + cmul(gCub, cmul(w2, w)) + gEps;
        vec2 d = vec2(1.0, 0.0) + 2.0 * w + 3.0 * cmul(gCub, w2);
        D = min(D * length(d), 1e14);
        if (w.x < 0.0 && v.x >= 0.0 && dot(v, v) < 0.5) { gate = v; gd = D; gn = float(n); pass += 1.0; }
        w = v;
        r2 = dot(w, w);
        if (r2 > 2.86e5) break;
    }
    float L = 0.5 * log(max(r2, 1.1));
    fDist = n < BU_N ? sqrt(r2) * L / D : 0.0;
    fCount = float(n) - log2(L / 6.2832) - k + gCrawlAt;
    fCurl = vec4(0.0);
    fNest = vec2(0.0);
    fPass = pass;
    // The flow through the gate has a clock of its own, one tick a step, and lanes from post to post.
    vec2 z = cdiv(gate, gS);
    vec2 a = clog(cdiv(vec2(1.0 - z.y, z.x), vec2(1.0 + z.y, -z.x)));
    if (a.y < -2.0) a.y += BU_TAU;
    vec2 u = cmul(gate, gate) + gEps;
    vec2 lu = clog(u);
    // The logs' cuts lie behind the gate, never on this side of it.
    if (gate.y > 0.0 && lu.y < -2.0) lu.y += BU_TAU;
    if (gate.y < 0.0 && lu.y > 2.0) lu.y -= BU_TAU;
    lu *= 0.5;
    fGate = cdiv(0.5 * cmul(vec2(a.y, -a.x), vec2(1.0, 0.0) + gEps / 3.0), gS) + lu - 0.5 * gate - cmul(gCub, lu + 0.5 * cdiv(gEps, u));
    fGateSize = gd / max(length(u), 1e-4);
    float s = fDist / (fDist + 0.16);
    float h = gSwell * sqrt(s) * (1.0 - 0.35 * s);
    fBud = vec4(1.0, 0.0, 0.0, 0.0);
    // What left without a passage has lanes of its own.
    if (pass < 0.5) { fGate = vec2(1.6 * m.x + gPhase, 10.0 / BU_TAU * m.y); fGateSize = 1.6; fGround = h; }
    vec2 g = vec2(fGate.x - gPhase, fGate.y);
    vec2 c = floor(g);
    float cell_ = min(1.0 / fGateSize, 0.4) * smoothstep(0.0, 0.15, fDist * fGateSize);
    if (pass > 0.5) {
        // A blossom keeps its name all the way through the garden: the steps to the gate, less the steps gone in it.
        fGround = h;
        fName = c.x - gn + k - gCrawlAt + 3.0 * c.y;
        fCell = g - c - 0.5;
        float wave = gRingOn * exp(-7.0 * (m.x - gRing) * (m.x - gRing));
        // Its place on the spiral settles how far it has come: wound shut, half open, blown.
        fOpen = clamp(gOpen + 0.55 * sin(0.8 * fName + 0.23 * gT) + 0.5 * wave, 0.0, 1.0);
        vec2 f = g - c - 0.5;
        // How far out its heart lies in the gate settles its size: none grow where the passage is only grazed.
        vec2 heart = gate - cmul(u, f);
        float grown = max(smoothstep(0.52, 0.36, dot(heart, heart)), 0.02) * (1.0 + 0.35 * uFrontLayer);
        fRoom = 0.5 / grown;
        fBud = blossom(f / grown, fOpen, 5.0 + mod(fName, 3.0), fName);
        h += gBump * cell_ * fBud.w * (0.8 + 0.5 * sin(2.4 * fName) * sin(2.4 * fName));
    }
    if (gNear) {
        // The curls lie between the flowers, and are pressed flat where one stands.
        vec2 cl = curl(vec2(g.x + (pass > 0.5 ? k - gn - gCrawlAt : 0.0), g.y));
        cl.x += 0.25 * gT * 0.4;
        vec2 arm = vec2(3.0 * cl.y + 2.0 * cl.x, 3.0 * cl.x - 2.0 * cl.y) / BU_TAU;
        vec2 q = fract(3.0 * arm) - 0.5;
        float ridge = 1.0 - 2.0 * abs(fract(arm.x) - 0.5);
        vec2 q9 = fract(9.0 * arm + 0.5) - 0.5;
        float bead = sqrt(max(1.0 - 4.6 * dot(q, q), 0.0));
        bead *= 0.72 + 0.28 * sqrt(max(1.0 - 4.6 * dot(q9, q9), 0.0));
        fCurl = vec4(ridge, bead, floor(arm.x), 1.57 * cosh(cl.x - 0.1 * gT));
        h += gCurl * cell_ * smoothstep(0.0, 0.10, fBud.x) / fCurl.w * (0.16 * smoothstep(0.2, 1.0, ridge) + 0.12 * bead);
    }
    return h;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = max(neonSparkle(), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float climb = SND_CLIMB, held = SND_IN_BUILD, open_ = SND_IN_DROP;
    float swing = SND_BAR_COUNT + clamp(SND_BAR_PHASE, 0.0, 1.0);
    gT = 0.8 * uSoundTimeSped.x + 0.6 * uSoundTimeSped.y;

    float tone = 0.8 * (k3 - 0.5) + 0.012 * gT - 0.15 * SND_SECTION_GLIDE + 0.032 * climb - 0.36 * open_;
    for (int i = 0; i < BU_INKS; i++) {
        float x = float(i) / float(BU_INKS);
        // Half the ramp runs the flowers through half the wheel, all of it at once along the spiral; the other half is the ground, deep and slow.
        float silk = smoothstep(0.60, 0.68, x) * smoothstep(0.98, 0.90, x);
        float t = mix(tone + 0.78 + 0.46 * (x < 0.60 ? x / 0.55 : (1.0 - x) / 0.40), 0.30 * tone + 1.34, silk);
        vec3 c = 0.5 + 0.5 * cos(BU_TAU * (vec3(0.02, 0.35, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), t);
    }

    // The gate: a passage takes `slow` steps. Every whole step more, the garden has broken and closed once.
    float slow = 9.0 + 1.6 * sin(0.19 * gT + 1.0) + 2.5 * neonForm() + 5.6 * (k4 - 0.5) + 0.9 * climb;
    float lean = 0.10 * sin(0.23 * gT) + 0.06 * neonChaos();
    gWind = 0.45 * snare * pulse;
    gS = 3.14159265 / slow * vec2(cos(lean), sin(lean));
    gEps = cmul(gS, gS);
    gCub = clamp(uFormula, 0.0, 1.0) * vec2(0.5, 0.2);
    gPost = vec2(-gS.y, gS.x);
    for (int i = 0; i < 3; i++) {
        vec2 p2 = cmul(gPost, gPost);
        gPost -= cdiv(p2 + cmul(gCub, cmul(p2, gPost)) + gEps, 2.0 * gPost + 3.0 * cmul(gCub, p2));
    }
    gLam = vec2(1.0, 0.0) + 2.0 * gPost + 3.0 * cmul(gCub, cmul(gPost, gPost));
    gLogLam = clog(gLam);
    vec2 B = vec2(1.0, 0.0) + 3.0 * cmul(gCub, gPost);
    vec2 l2 = cmul(gLam, gLam);
    gB2 = cdiv(B, l2 - gLam);
    gB3 = cdiv(2.0 * cmul(B, gB2) + gCub, cmul(l2, gLam) - gLam);

    float tight = 1.0 - exp(-0.45 * climb);
    float high = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    gCrawl = 0.13 * gT + 0.6 * climb + 4.0 * open_;
    gCrawlAt = floor(gCrawl);
    gCrawl -= gCrawlAt;
    gSwim = 0.01 + 0.22 * k2 * k2 + 0.05 * neonFlow();
    gSwell = (0.06 + 0.38 * k4) * (1.0 + 0.5 * pulse * (bass - 0.4));
    gOpen = 0.42 + 0.45 * (mids - 0.35) * pulse + 0.2 * open_;
    gNear = false;
    gFrill = 0.3 + 1.4 * k1;
    gCurl = 0.4 + 1.2 * k1;
    gBump = 0.14 + 0.38 * k4;
    gLeaf = vec3(mix(2.6, 1.0, uFormula), mix(0.55, 0.95, uFormula), mix(0.40, 0.78, k1));
    gPhase = 0.35 * uSoundTimeSped.y;
    gRing = mix(-3.0, 1.8, 1.0 - sqrt(kick));
    gRingOn = pulse * smoothstep(0.02, 0.30, kick) * smoothstep(1.0, 0.75, kick);
    gR = mix(0.22, 1.0, open_) * exp2(1.0 * (k5 - 0.5));
    gC = mix(0.10, 0.02, open_) * exp2(1.5 * uBackLayer);

    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    // Low among the flowers, then up over them; a bar of the build at a time in over the well; and down it.
    float yaw = 0.16 * gT + 0.5 * SND_SECTION_GLIDE;
    float bow = 0.5 - 0.5 * cos(0.62 * swing - 1.6);
    float el = mix(0.60, 1.18, bow);
    el = mix(el, mix(0.75, 1.32, tight), held);
    float dist = mix(2.0, 3.1, bow);
    dist = mix(dist, 2.9 - 1.3 * tight, held);
    dist *= mix(1.25, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.25 * uCamDolly) * exp2(1.2 * (0.5 - k5));
    float off = mix(0.80, 0.25, max(bow, held * tight));
    vec3 ta = vec3(off * cos(1.3 * yaw + 0.6), -0.1, off * sin(1.3 * yaw + 0.6));
    vec3 ro = ta + dist * vec3(cos(el) * sin(yaw), sin(el), cos(el) * cos(yaw));
    float lean2 = 0.55 * sin(1.1 * swing + 0.4);
    ro = mix(ro, vec3(0.42 * cos(0.8 * swing), -1.1, 0.42 * sin(0.8 * swing)), open_);
    ta = mix(ta, vec3(-0.9 * lean2, -2.6, 0.8 * cos(1.1 * swing)), open_);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(fw, vec3(0.25 * sin(0.3 * gT), 0.45, 1.0)));
    vec3 up = cross(rt, fw);
    float foc = uCamFocal * mix(0.85, 0.55, open_);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, foc)));
    float px1 = 2.0 / (uResolution.y * max(foc, 0.2));

    float t = 0.02, was = 0.0, gapWas = 1.0, th = 0.0, gapIn = 0.0;
    int fix_ = 0;
    int most = int(clamp(uSteps * 0.29, 8.0, float(BU_STEPS)));
    int look = 0;
    vec2 M = vec2(0.0);
    vec3 P = ro, N0 = vec3(0.0, 1.0, 0.0), T1 = vec3(1.0, 0.0, 0.0), T2 = vec3(0.0, 0.0, 1.0);
    float H = 0.0, eps = 0.01, rs = 1.0;
    vec2 slope = vec2(0.0);
    float dis = 0.0, count = 0.0, pass = 0.0, gsz = 1.0;
    vec2 gate = vec2(0.0);
    vec2 fractAt = vec2(1.0), nest = vec2(0.0);
    vec4 curls = vec4(0.0);
    vec4 bud = vec4(1.0, 0.0, 0.0, 0.0);
    float name = 0.0, whorl = 0.0, wide = 0.5, tall = 0.0, ground = 0.0;
    for (int i = min(int(uSpawn), 0); i < BU_STEPS + 10; i++) {
        vec2 m;
        float d0 = 0.0;
        if (look == 0) {
            P = ro + rd * t;
            // The well: far out a dish, in the middle a shaft, its walls so curved that angles hold all the way down.
            float r = length(P.xz), R2 = gR * gR;
            float e = exp(min(2.0 * P.y / gR, 12.0));
            float rw = sqrt(e + R2);
            float s1 = e / (gR * rw);
            d0 = (rw - r) / sqrt(1.0 + s1 * s1);
            float a2 = max(r * r - R2, 1e-4);
            float s2 = gR * r / a2 + 2.0 * gC * r;
            float d2 = (P.y - 0.5 * gR * log(a2) - gC * r * r) / sqrt(1.0 + s2 * s2);
            d0 = r > gR * 1.02 ? max(d2, min(d0, 4.0)) : d0;
            d0 = max(d0, 0.7 * P.y);
            float flat_ = smoothstep(0.2, 0.8, 1.0 - R2 / max(r * r, 1e-6));
            m = vec2(mix(min(P.y / gR, 0.3), 0.5 * log(a2), flat_), atan(P.z, P.x));
            rs = mix(min(rw, 1.6 * gR), r, flat_);
            float sl = mix(s1, 1.0 / max(s2, 1e-3), flat_);   // dr/dy along the wall
            vec2 rad = P.xz / max(r, 1e-4);
            N0 = normalize(vec3(-rad.x, sl, -rad.y));
            T1 = normalize(vec3(rad.x * sl, 1.0, rad.y * sl));
            T2 = vec3(-rad.y, 0.0, rad.x);
        } else m = M + eps * (look == 1 ? vec2(0.0) : look == 2 ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
        float h = 0.0;
        if (look > 0 || d0 < 0.6 * rs) h = field(m);
        if (look == 0) {
            float gap = d0 - h * rs;
            if (gap < 0.0) { th = t; gapIn = gap; fix_++; } else { if (fix_ > 0) fix_++; was = t; gapWas = gap; }
            if (fix_ > 6 || (fix_ == 0 && gap < 0.0008 * t) || i >= most + 6) {
                M = m;
                tall = d0 / rs;
                eps = 1.2 * px1 * t / rs;
                look = 1;
                gNear = true;
                continue;
            }
            if (fix_ > 0) t = mix(was, th, fix_ > 2 ? 0.5 : clamp(gapWas / max(gapWas - gapIn, 1e-5), 0.15, 0.85));
            else t += clamp(gap * 0.72, 0.0008 * t, 1.5);
        } else if (look == 1) {
            H = h; dis = fDist; count = fCount; pass = fPass; gate = fGate; gsz = fGateSize;  bud = fBud; fractAt = fCell; ground = fGround; nest = fNest; curls = fCurl; name = fName; whorl = fWhorl; wide = fOpen;
            look = 2;
        } else {
            if (look == 2) slope.x = (h - H) / eps; else { slope.y = (h - H) / eps; break; }
            look = 3;
        }
    }
    slope = clamp(slope, -2.5, 2.5);
    vec3 N = normalize(N0 - slope.x * T1 - slope.y * T2);
    float px = px1 * t / rs;

    float ndv = clamp(dot(N, -rd), 0.0, 1.0);

    // Two lights: one high that goes round with the tune, and the one that comes up out of the well.
    vec3 L = normalize(vec3(cos(0.21 * gT), 0.35 + high, sin(0.21 * gT)));
    vec3 well = vec3(0.0, mix(0.10, ro.y - 2.2 * gR, open_), 0.0) - P;
    float wd = length(well) / gR;
    float key = 0.5 + 0.5 * dot(N, L);
    key *= key;
    float low = max(dot(N, normalize(well)) * 0.7 + 0.3, 0.0) / (1.0 + 0.10 * wd * wd);
    float sp = pow(max(dot(N, normalize(L - rd)), 0.0), 90.0);
    float rim = pow(1.0 - ndv, 3.0);
    float sunk = dis / (dis + 0.05);
    float wave = gRingOn * exp(-7.0 * (M.x - gRing) * (M.x - gRing));

    float ah = gsz * px;
    float see = smoothstep(0.45, 0.14, ah) * step(0.5, pass);
    float esc = shadeEscape(0.5 + 0.5 * sin(0.4 * count));

    // The ground: silk drawn out along the ways through the gate.
    vec2 lane = vec2(gate.y, gate.x - gPhase);
    float silk = 1.0, thread = 0.0, amp = 1.0;
    for (int i = 0; i < 4; i++) {
        float way = lane.x * 3.0 + (0.05 + 0.6 * k2) * sin(BU_TAU * lane.y + 2.0 * lane.x);
        float ply = abs(fract(way) - 0.5) * 2.0;
        float fine = 3.0 * ah;
        float clear_ = smoothstep(0.7, 0.2, fine);
        silk *= mix(1.0 - 0.5 * amp, mix(1.0, smoothstep(0.1, 1.0, ply), amp), clear_);
        thread += amp * smoothstep(0.12 + fine, 0.0, abs(ply - 0.93)) * clear_;
        // Between the threads finer ones, drawn on a slant, and between those finer still.
        lane = 3.0 * vec2(lane.x + 0.10 * sin(BU_TAU * lane.y + 1.0), lane.y);
        ah *= 3.0;
        amp *= 0.15 + 0.62 * k1 + 0.2 * clamp(uFractal, 0.0, 1.0);
    }
    ah = gsz * px;
    float hue = 0.78 + 0.05 * sin(M.y + 1.5 * M.x) + esc;
    vec3 g0 = ink(hue);
    vec3 col = g0 * g0 * (0.09 + 0.42 * key + 0.35 * low) * (0.25 + 0.75 * silk) * sunk;
    col += ink(hue + 0.05) * thread * (0.13 + 0.4 * low + 0.6 * wave) * (2.2 * k1 * k1 + 0.35 * k1);


    // The curls: arms of light with beads strung on them.
    float cw = ah * curls.w;
    float cs = smoothstep(0.0, 0.08, bud.x) * smoothstep(0.45, 0.10, ah);
    float arms = smoothstep(0.45, 1.0, curls.x) * smoothstep(1.2, 0.2, cw);
    float bead = curls.y * smoothstep(0.45, 0.08, cw);
    vec3 cA = ink(0.04 + 0.34 * (0.5 + 0.5 * sin(0.9 * curls.z + M.y + 0.1 * gT))), cB = ink(0.80);
    float hem = smoothstep(0.10 + 1.5 * cw, 0.0, abs(curls.x - 0.45)) / (1.0 + 6.0 * cw);
    col = mix(col, cA * cA * (0.05 + 0.40 * key + 0.5 * low) * (0.4 + 0.6 * curls.x), 0.75 * cs * arms * min(gCurl, 1.0));
    col += cs * gCurl * (cA * hem * (0.32 + 0.6 * low + 0.9 * wave + 0.4 * hat) + mix(cA, cB, 0.5 - 0.5 * arms) * bead * bead * bead * (0.08 + 0.45 * key + 0.4 * low + 0.7 * wave));
    // What stands over it takes its light.
    col *= 1.0 - (0.55 + 0.35 * clamp(uShadow, 0.0, 1.0)) * exp(-11.0 * max(bud.x, 0.0)) * see;

    // The blossoms.
    float note = sndChroma(mod(name * 7.0, 12.0));
    note *= note * live;
    float own = 0.04 + 0.32 * (0.5 + 0.5 * sin(0.55 * name + M.y)) + 0.045 * whorl + esc;
    vec3 c1 = ink(own), c2 = ink(own + 0.09);
    float up_ = bud.y;
    float key0 = 0.5 + 0.5 * dot(N0, L);
    // Seen from the side, a flower is a cup of green standing on the silk.
    float side = smoothstep(0.012, 0.03, abs(tall - H)) * smoothstep(0.12, 0.05, abs(bud.x));
    vec3 flesh = mix(c2 * c2 * 0.55, c1, smoothstep(0.10, 0.85, up_)) * (0.80 + 0.12 * whorl);
    // Veins: a rib down the back, and from it finer and finer ones to the rim.
    float va = 10.0 * ah;
    float rib = smoothstep(0.10 + va, 0.0, abs(bud.z) * up_);
    float ve = abs(fract(up_ * 5.0 - abs(bud.z) * 2.6) - 0.5) * 2.0;
    float vf = abs(fract(up_ * 5.0 - abs(bud.z) * 9.0 + 0.3 * sin(9.0 * up_)) - 0.5) * 2.0;
    float vein = smoothstep(0.16 + va, 0.0, ve) * smoothstep(0.9, 0.2, va) + 0.5 * smoothstep(0.22 + 2.0 * va, 0.0, vf) * smoothstep(0.45, 0.1, va);
    vein = max(vein, rib * smoothstep(0.9, 0.2, va)) * smoothstep(0.0, 0.5, k1) * smoothstep(1.0, 0.7, up_) * smoothstep(0.12, 0.4, up_);
    vec3 pet = flesh * (0.05 + 0.85 * key + 0.7 * low);
    // Light comes through where the petal is thin, toward its rim.
    pet += c1 * (0.12 + 0.9 * low) * up_ * up_ * up_ * 0.5;
    pet = mix(pet, ink(own + 0.12) * ink(own + 0.06) * (0.06 + 0.55 * key + 0.4 * low), 0.8 * vein);
    pet += flesh * (1.5 * note + 1.2 * wave) * (0.3 + 0.7 * up_);
    pet *= 0.35 + 0.65 * smoothstep(0.0, 0.55, up_);
    // The buds on it, each lit from within, deep hollows between.
    float ns = smoothstep(0.7, 0.15, ah * 6.0 * exp2(nest.y - 1.0)) * step(0.5, nest.y) * min(gFrill, 1.0);
    pet *= mix(1.0, 0.35 + 0.95 * nest.x, 0.8 * ns);
    pet += ink(own + 0.08 + 0.03 * nest.y) * nest.x * nest.x * nest.x * ns * (0.10 + 0.25 * key + 0.5 * note);
    // Freckles round the heart.
    vec2 fk = fractAt * mix(18.0, 34.0, k1);
    vec2 fc = fract(fk + 0.5 * floor(fk.yx)) - 0.5;
    pet *= 1.0 - 0.55 * smoothstep(0.33, 0.20, length(fc)) * smoothstep(0.30, 0.16, length(fractAt)) * smoothstep(0.7, 0.2, 30.0 * ah);
    float lip = smoothstep(0.035 + 1.5 * ah, 0.0, abs(bud.x)) * min(1.0, 0.035 / max(ah, 1e-4));
    pet += mix(ink(own + 0.10), vec3(1.0, 0.9, 0.75), 0.35) * lip * (0.35 + 0.9 * hat + 0.8 * wave);
    float heart = exp(-60.0 * dot(fractAt, fractAt));
    pet += mix(ink(0.30), vec3(1.0, 0.8, 0.4), 0.5) * heart * (0.5 + 1.2 * note) * wide;
    pet = mix(col, pet, smoothstep(ah, -ah, bud.x) * see);
    float upSide = clamp((tall - ground) * gsz * 2.2, 0.0, 1.0);
    vec3 cup_ = mix(ink(0.02 + 0.10 * sin(name * 2.4) + esc), ink(0.78), 0.35) * (0.05 + 0.5 * upSide * upSide) * (0.4 + 0.6 * key0);
    col = mix(pet, cup_, side * see);

    // The seams, where the garden breaks and closes: threads of light.
    float thr_ = exp(-dis / (0.012 + 1.2 * px));
    vec3 seam = ink(0.55 + 0.03 * count + esc);
    col += (mix(seam, vec3(1.0, 0.85, 0.65), 0.25) * 0.75 * thr_ + seam * seam * 0.14 * exp(-dis * 9.0)) * (0.55 + 0.9 * wave + 0.5 * hat);
    col += sp * (0.25 + 0.6 * hat) * mix(ink(own + 0.10), vec3(1.0), 0.25) + ink(0.8) * rim * 0.16;
    // Down in the well it glows.
    float far_ = 1.0 - exp(-0.10 * t * t * mix(0.15, 0.35, open_));
    col = mix(col, ink(0.80) * (0.20 + 0.25 * bass), far_ * mix(0.6, 0.95, open_));
    col *= neonGlow();
    fragColor = vec4(neonFinish(col, 1.2), 1.0);
}
