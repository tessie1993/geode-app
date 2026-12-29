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
//#include lib_nebula

// Nebula Cluster: a jewelled palace with a world of worlds beating at the heart of it.
//
// Fractal family: pseudo-Kleinian masonry, an Apollonian packing for the hero.
//
// The palace is a pseudo-Kleinian fractal (clPalace): a box fold and a sphere fold over
// and over, which build vaults, buttresses, niches and beading out of nothing and never
// run out of smaller ones. Its two numbers wander, so the masonry melts from vault to
// honeycomb to filigree while it is looked at. A nave is hollowed through it for the eye.
//
// In the nave hangs the hero: a globe that is an Apollonian packing (clBalls), worlds
// touching worlds, gliding through itself in hyperbolic space, its skins opening into
// lace round one burning core that lights the masonry. Three things keep it company, no
// two alike: a ringed gas world, a star-cut gem, and a tetrahedral sponge that turns itself inside out.
//
// ---- audio ------------------------------------------------------------------
//
//   notes    melt the palace on toward other masonry, and turn the globe's glide
//   kick     the core beats: rings run over the globe, its light washes down the nave
//   snare    the gem spins and throws its colours
//   mids     the globe's engraving cuts deeper and wider
//   spectrum worlds of each size on the globe light to their own band
//   hats     beading on the masonry glints
//   build    the globe shrinks to a net of beads and the walls crowd in round it
//   drop     the globe swells back in lace round the burning core, the walls fly open
//   bars     in a build, each bar flies us one whole bay on down the palace, turns the jewels and shrinks the worlds
//   section  other jewel colours
//
// ---- the six knobs ----------------------------------------------------------
//
//   0 PULSE    Core beat        how hard the core beats and lights the palace
//   1 TEXTURE  Filigree         plain smooth vaults .. masonry folded finer and finer
//   2 FLOW     Melting walls    still .. the whole palace flows from shape to shape
//   3 TONE     Jewel colour     turns the hues, from enamel to dark polished metal
//   4 BUILD    Lace             whole painted worlds .. open lace round a fire
//   5 SPACE    Hall size        a tight shrine .. a great hall with small far things
//
// Speed is in uTime and uSoundTimeSped. Complexity (uMorph) folds both fractals deeper.
// Chaos (uWarp, uTurbulence) bends the palace. Energy scales the reactions. Spawn,
// Fractal, Life and the layers grow more globes.

#define CL_STEPS 54
#define CL_ITER 9
#define CL_FOLDS 8
// The globe is 1 round. Four balls of CL_R at CL_D from its middle, corners of a tetrahedron, touch each
// other and it; the two mirror spheres stand square to three or four of them.
#define CL_D 0.5505103
#define CL_R 0.4494897
#define CL_IN 0.1010205
#define CL_C1 vec3(0.3178372)
#define CL_E vec3(1.7320508, 1.7320508, -1.7320508)
#define CL_ORB 0.86
#define CL_BAY 1.5

vec3 gGlide;     // how far along the glide, inside the globe
float gSize;     // balls' share of their full size
float gNet;      // the arcs' girth
float gLace;     // 0 whole skins .. 1 lace
float gCore;
float gT;
float gKey;
int gDepth;
float gWob;
mat2 gSpin1;
mat2 gSpin2;
mat2 gGem;
mat2 gSponge;    // the turn between the sponge's folds
float gCell;     // and how near its folds came
vec3 gBox;       // the palace's box fold
float gInv;      // and its sphere fold
float gPillar;   // what the last fold is measured against: sheets .. columns
int gFolds;
float gHall;
float gNave;
float gBend;
float gFly;      // how far down the nave we have flown
vec3 gGas;       // where the companions are
vec3 gStone;
vec3 gBell;
vec4 gTrap;      // the palace's orbit trap

// what the last fold found
vec3 gQ;
float gScale;
float gInner;    // 1 where the globe's own skin has become a ball
float gWhat;     // 0 skin, 1 net, 2 heart, 3 palace, 4 gas world, 5 its rings, 6 gem, 7 sponge

/** The glide: a hyperbolic step by gGlide, with what it does to lengths. */
vec3 clMove(vec3 p, out float k) {
    float ap = dot(gGlide, p);
    float aa = dot(gGlide, gGlide);
    float pp = dot(p, p);
    float den = max(1.0 + 2.0 * ap + aa * pp, 1e-4);
    k = (1.0 - aa) / den;
    return ((1.0 + 2.0 * ap + pp) * gGlide + (1.0 - aa) * p) / den;
}

/** The mirrors that swap the four corners: sorts p to the corner (1, 1, 1) and one of its six sides. */
vec3 clSort(vec3 p) {
    if (p.x + p.y < 0.0) p.xy = -p.yx;
    if (p.x + p.z < 0.0) p.xz = -p.zx;
    if (p.y + p.z < 0.0) p.yz = -p.zy;
    if (p.x < p.y) p.xy = p.yx;
    if (p.x < p.z) p.xz = p.zx;
    if (p.y < p.z) p.yz = p.zy;
    return p;
}

/** Folds p home: gQ where it lands, gScale how much larger lengths are there, gInner. */
void clFold(vec3 p, float k) {
    gInner = 0.0;
    bool home = false;
    for (int i = 0; i < CL_ITER; i++) {
        if (i >= gDepth) break;
        p = clSort(p);
        float r2 = dot(p, p);
        vec3 e = p - CL_E;
        float e2 = dot(e, e);
        if (r2 < CL_IN) {
            float s = CL_IN / max(r2, 1e-6);
            p *= s;
            k *= s;
            gInner = 1.0;
        } else if (e2 < 8.0) {
            float s = 8.0 / e2;
            p = CL_E + e * s;
            k *= s;
        } else {
            home = true;
            break;
        }
    }
    gQ = home ? p : clSort(p);
    gScale = k;
}

float clBalls(vec3 p) {
    p += gWob * vec3(sin(p.y * 3.0 + gT * 0.4), sin(p.z * 2.7 - gT * 0.3), sin(p.x * 3.3 + gT * 0.35));
    float globe = length(p) - 1.0;
    if (globe > 0.15) return globe - 0.04;
    p.xz = gSpin1 * p.xz;
    p.xy = gSpin2 * p.xy;
    // Outside the globe the glide runs wild; the fold is only asked about the inside.
    float l = length(p);
    vec3 pin = l > 0.9995 ? p * (0.9995 / l) : p;
    float k;
    vec3 q = clMove(pin, k);
    clFold(q, k);
    q = gQ;

    float r1 = length(q - CL_C1);
    float skin = r1 - CL_R * gSize;
    float heart = r1 - CL_R * 0.60 * gSize;
    if (gInner > 0.5) {
        // The globe's skin, folded in, is a ball too: its inside is out here.
        float r0 = length(q);
        skin = min(skin, 2.0 - gSize - r0);
        heart = min(heart, 1.0 + 0.9 * (1.35 - gSize) - r0);
    }
    float d = skin;
    gWhat = 0.0;
    if (gLace > 0.01) {
        // Lace: the skin kept only near the mirrors' traces and round the points of touch.
        float line = min(min(q.x - q.y, q.y - q.z) * 0.7071, (q.y + q.z) * 0.7071);
        float tie = abs(length(q - vec3(CL_D * 0.57735, 0.0, 0.0)) - 0.13) - 0.022;
        line = min(line - 0.034, tie);
        float shell = max(abs(skin) - 0.012, line * smoothstep(0.0, 0.6, gLace) - 0.10 * (1.0 - gLace));
        d = shell;
        if (heart < d) {
            d = heart;
            gWhat = 2.0;
        }
    }
    if (gNet > 0.0005) {
        // The side of the tetrahedron through this corner: an arc from heart to heart, everywhere.
        vec3 m = q - vec3(CL_D * 0.57735, 0.0, 0.0);
        float net = length(m - vec3(0.0, 0.7071068, 0.7071068) * dot(m, vec3(0.0, 0.7071068, 0.7071068))) - gNet;
        if (net < d) {
            d = net;
            gWhat = 1.0;
        }
    }
    d = d / gScale;
    return max(d * 0.80, globe - 0.02);
}

float clOrb(vec3 p) {
    return clBalls(p / CL_ORB) * CL_ORB;
}

/** The palace at p: folds of box and sphere, then sheets or columns; gTrap for its colours. */
float clPalace(vec3 p, float near) {
    p.xy += gBend * vec2(sin(p.z * 0.9 + gT * 0.3), cos(p.z * 0.7 - gT * 0.23));
    // The hall hollowed out of it: a tall nave that opens round the globe.
    float wide = gNave * (1.0 + 0.22 * exp(-p.z * p.z * 0.35));
    float nave = wide - length(p.xy * vec2(1.0, 0.60));
    // Whatever is nearer than the hollow's side is nearer than any masonry.
    if (nave > min(near, 0.30)) return nave;
    // Endless along its length: one bay and its mirror, over and over.
    vec3 q = p / gHall + vec3(0.0, 0.0, 0.35 + gFly);
    q.z = abs(mod(q.z + CL_BAY, 2.0 * CL_BAY) - CL_BAY);
    float k = gHall;
    vec4 trap = vec4(1e3);
    float dr = 1.0;
    for (int i = 0; i < CL_FOLDS; i++) {
        if (i >= gFolds) break;
        q = 2.0 * clamp(q, -gBox, gBox) - q;
        float r2 = dot(q, q);
        trap = min(trap, vec4(abs(q), r2));
        float s = max(gInv / r2, 1.0);
        q *= s;
        dr *= s;
    }
    float r = length(q.xy);
    float e = mix(abs(q.z), abs(r - 0.42), gPillar);
    gTrap = trap;
    return max(0.70 * e / dr * k - 0.003, nave);
}

/** The three companions. */
float clCompany(vec3 p) {
    vec3 g = p - gGas;
    float d = length(g) - 0.62;
    if (d < 0.3) {
        float ball = length(g) - 0.21;
        g.xy = nebRot(0.5) * g.xy;
        g.yz = nebRot(0.45) * g.yz;
        float r = length(g.xz);
        float gap = abs(r - 0.41) - 0.10;
        float ring = max(max(gap, 0.012 - abs(r - 0.43)), abs(g.y) - 0.006);
        d = ball;
        gWhat = 4.0;
        if (ring < d) {
            d = ring;
            gWhat = 5.0;
        }
    } else {
        gWhat = 4.0;
    }
    vec3 s = p - gStone;
    float e = length(s) - 0.36;
    if (e < 0.25) {
        s.xz = gGem * s.xz;
        s.xy = gGem * s.xy;
        // A cut stone: an octahedron, its corners and edges planed away.
        vec3 b = abs(s);
        e = max((b.x + b.y + b.z) * 0.57735 - 0.17, max(max(b.x, b.y), b.z) - 0.235);
        e = max(e, max(max(b.x + b.y, b.y + b.z), b.z + b.x) * 0.7071 - 0.205);
    }
    if (e < d) {
        d = e;
        gWhat = 6.0;
    }
    vec3 j = p - gBell;
    float f = length(j) - 0.50;
    if (f < 0.10) {
        // A tetrahedral sponge that turns its own corners inside out: star, sponge, burr and back.
        j.xz = gGem * j.xz;
        j.yz = gSpin1 * j.yz;
        j /= 0.27;
        float k = 0.27;
        float net = 1e3;
        for (int i = 0; i < 3; i++) {
            if (j.x + j.y < 0.0) j.xy = -j.yx;
            if (j.x + j.z < 0.0) j.xz = -j.zx;
            if (j.y + j.z < 0.0) j.yz = -j.zy;
            j.xy = gSponge * j.xy;
            j = 1.85 * j - 0.85;
            k /= 1.85;
            net = min(net, dot(j, j));
        }
        gCell = net;
        vec3 b = abs(j);
        f = ((b.x + b.y + b.z) * 0.57735 - 0.95) * k * 0.8;
    }
    if (f < d) {
        d = f;
        gWhat = 7.0;
    }
    return d;
}

/** The world with lib_grow's twin, children, layers and births, one map call in a loop; only the globe is copied. */
float clMap(vec3 p) {
    bool idle = growIdle();
    vec3 q = p;
    float k = 1.0;
    if (!idle) {
        growFrame();
        k = growOpen(p, 0.18);
        q = growOpened(p, k);
    }
    float d = 1e3;
    float first = 1e3;
    vec3 cq = gQ;
    vec3 c = vec3(0.0);
    for (int i = min(int(uSpawn), 0), n = growPasses(); i < n; i++) {
        if (i < 0 || (i > 0 && i < 3 && (idle || (i == 1 && !(uSpawn > 0.0)) || (i == 2 && !(uFractal > 0.0)))) || (i > 2 && !growBorn(i - 3))) continue;
        float e = clOrb(i == 0 ? q : (i == 1 ? q - growSpawnShift(vec3(0.0, 0.0, 1.0), 1.0) : (i == 2 ? growChildSpace(q, 3.0, 1.0) : growBirthAt(i - 3, p))));
        if (i == 0) {
            e *= k;
            first = e;
        }
        if (i == 2) e = growFractalChild(e / 3.0, first, growFractalReach(0.25));
        if (i > 2) e = growBirthDist(e);
        if (i > 0) e = growClearEye(e, p, 0.6);
        if (e < d) {
            d = e;
            cq = gQ;
            c = vec3(gScale, gInner, gWhat);
        }
    }
    gQ = cq;
    gScale = c.x;
    gInner = c.y;
    float e = clCompany(q) * k;
    if (e < d) {
        d = e;
        c.z = gWhat;
    }
    e = clPalace(q, d / k) * k;
    if (e < d) {
        d = e;
        c.z = 3.0;
    }
    gWhat = c.z;
    return growClearEye(d, p, 0.25);
}

/**
 * Which ball p is on: the fold run again, remembered, and the home ball carried back out through it.
 * Middle and radius in the globe before the glide, so a world keeps them, and its colour, for life.
 */
vec4 clWhose(vec3 p) {
    p.xz = gSpin1 * p.xz;
    p.xy = gSpin2 * p.xy;
    float l = length(p);
    if (l > 0.9995) p *= 0.9995 / l;
    float k;
    p = clMove(p, k);
    // Each step in eight bits, 0 the last: the six swaps of its sort, then which ball it was turned inside out in.
    // Numbers and shifts, no array: an array read by a computed index is slow to draw and to compile.
    uvec3 way = uvec3(0u);
    float inner = 0.0;
    for (int i = min(int(uSpawn), 0); i < CL_ITER; i++) {
        if (i >= gDepth) break;
        uint did = 0u;
        if (p.x + p.y < 0.0) { p.xy = -p.yx; did |= 1u; }
        if (p.x + p.z < 0.0) { p.xz = -p.zx; did |= 2u; }
        if (p.y + p.z < 0.0) { p.yz = -p.zy; did |= 4u; }
        if (p.x < p.y) { p.xy = p.yx; did |= 8u; }
        if (p.x < p.z) { p.xz = p.zx; did |= 16u; }
        if (p.y < p.z) { p.yz = p.zy; did |= 32u; }
        vec3 e = p - CL_E;
        float r2 = dot(p, p);
        float e2 = dot(e, e);
        bool home = false;
        if (r2 < CL_IN) {
            p *= CL_IN / max(r2, 1e-6);
            did |= 64u;
            inner = 1.0;
        } else if (e2 < 8.0) {
            p = CL_E + e * (8.0 / e2);
            did |= 128u;
        } else {
            home = true;
        }
        way = uvec3((way.x << 8) | did, (way.y << 8) | (way.x >> 24), (way.z << 8) | (way.y >> 24));
        if (home) break;
    }
    vec3 q = clSort(p);
    // The home ball, unsorted to the corner nearest p before its last sort.
    vec3 c = CL_C1;
    float r = CL_R;
    if (inner > 0.5 && abs(length(q) - 1.0) < abs(length(q - CL_C1) - CL_R)) {
        c = vec3(0.0);
        r = 1.0;
    }
    for (int j = min(int(uSpawn), 0); j < CL_ITER; j++) {
        uint did = way.x & 255u;
        way = uvec3((way.x >> 8) | (way.y << 24), (way.y >> 8) | (way.z << 24), way.z >> 8);
        if (did >= 64u) {
            bool own = did < 128u;
            vec3 o = own ? vec3(0.0) : CL_E;
            vec3 v = c - o;
            float g = (own ? CL_IN : 8.0) / (dot(v, v) - r * r);
            c = o + v * g;
            r = abs(g) * r;
        }
        // Undo the sort: the same swaps, backwards.
        if ((did & 32u) != 0u) c.yz = c.zy;
        if ((did & 16u) != 0u) c.xz = c.zx;
        if ((did & 8u) != 0u) c.xy = c.yx;
        if ((did & 4u) != 0u) c.yz = -c.zy;
        if ((did & 2u) != 0u) c.xz = -c.zx;
        if ((did & 1u) != 0u) c.xy = -c.yx;
    }
    return vec4(c, r);
}

vec3 clCandy(float t) {
    vec3 c = clamp(pal(t + gKey), 0.0, 1.0);
    return mix(c, vec3(1.0, 0.96, 0.92), 0.14 + 0.22 * (1.0 - dot(c, vec3(0.3, 0.6, 0.1))));
}

/** A world's colours, by where it was born and how large. */
float clHue(vec4 b) {
    return fract(dot(b.xyz, vec3(1.31, 2.17, 0.73)) + 0.11 * log2(max(b.w, 1e-4)));
}

/** Far down the nave: a rose window, a flat packing of circles lit from behind. */
vec3 clSky(vec3 d) {
    vec2 w = growBackdrop(d, 0.10).xy / max(d.z, 0.15);
    float r = length(w);
    float k;
    vec3 q = clMove(normalize(vec3(w * 3.2, 1.0)) * 0.9995, k);
    clFold(q, k);
    float l = length(gQ - CL_C1) - CL_R;
    w += 0.05 * sin(w.yx * 7.0 + gT * vec2(0.5, -0.4));
    float ring = 0.5 + 0.5 * cos(l * 50.0 - gT * 1.6 + 2.0 * sin(w.x * 6.0) * sin(w.y * 5.0));
    vec3 glass = mix(clCandy(0.30 + 0.30 * r) * 0.55, clCandy(0.44 - 0.3 * r), ring) * (0.50 + 0.9 * exp(-r * 3.0));
    float lead = smoothstep(0.0, 0.03, abs(l - 0.02));
    return mix(clCandy(0.30) * 0.16, glass * (0.25 + 0.75 * lead), exp(-r * r * 1.4));
}

void main() {
    vec2 uv = view();
    NebIn in0 = nebSetup();
    NebSong m = nebSong();
    float en = nebEnergy();
    gT = nebTime();
    float x = SND_SECTION_BARS + SND_BAR_PHASE;
    float st = floor(SND_SECTION_STATE + 0.5);
    // The build climbs by its bars, a step as each one lands. S counts all bars, so what sways on it finds a
    // new place every bar of a build however long; held lets go of it on the drop.
    float land = mix(smoothstep(0.0, 0.4, SND_BAR_PHASE), SND_BAR_PHASE, 0.35);
    float S = SND_BAR_COUNT + land;
    float climb = SND_SECTION_BARS + land;
    // What only loosens before a build is called; then the build itself, and it unwinds as the drop comes in.
    float hint = 0.9 * smoothstep(0.80, 1.0, m.build) * (1.0 - SND_IN_DROP);
    float held = max(hint, SND_IN_BUILD);
    float build = max(hint, min(1.15 * SND_CLIMB / sqrt(SND_CLIMB * SND_CLIMB + 14.0), 1.0));
    float drop = SND_IN_DROP;
    float mid = clamp(sndShaped(SND_MIDDLE), 0.0, 1.3);
    float bass = clamp(1.2 * sndSpectrum(0.2), 0.0, 1.3) * en;
    gKey = nebKeyShift(0.08) + 0.4 * (m.sect - 0.13) + 0.20 * held * sin(S * 2.6) + 0.5 * (in0.tone - 0.5);
    float metal = smoothstep(0.45, 1.0, in0.tone);
    float beat = (m.kick * en + 0.12) * 2.0 * in0.pulse;

    // ---- the globe ----
    float g = gT * 0.21 + 0.13 * uSoundTimeSped.x;
    float h = gT * 0.13 + 0.32 * SND_NOTE_TIME + 1.5 * held * sin(S * 2.1);
    vec3 way = normalize(vec3(sin(g) + 0.4 * sin(h * 1.7), sin(h) + 0.3 * cos(g * 0.6), cos(g * 0.8 + 0.5 * sin(h))));
    gGlide = way * (0.50 + 0.22 * sin(gT * 0.17) + 0.05 * bass) * (1.0 - 0.45 * build);
    gSpin1 = nebRot(0.09 * gT + 0.5 * drop);
    gSpin2 = nebRot(0.07 * gT + 0.18 * m.snare * en);
    gSize = mix(1.0, mix(0.62, 0.30, in0.build), build) - 0.02 * m.kick * build;
    gNet = mix(0.040, 0.020, in0.build) * smoothstep(0.02, 0.5, build) * (1.0 + 0.5 * bass);
    float lace = 0.55 + 0.35 * sin(gT * 0.23);
    gLace = clamp(mix(in0.build < 0.5 ? lace * 2.0 * in0.build : mix(lace, 1.0, 2.0 * in0.build - 1.0), 1.0, drop * in0.build), 0.0, 1.0) * (1.0 - build);
    gDepth = 6 + int(3.0 * in0.detail + 0.5);
    gWob = 0.02 + 0.05 * nebChaos();

    // ---- the palace ----
    float melt = gT * 0.05 + 0.10 * SND_NOTE_TIME + 1.6 * held * sin(S * 1.7 + 1.0);
    float amp = 0.25 + 1.5 * in0.flow;
    gBox = vec3(0.92, 0.94, 0.80) + amp * vec3(0.045 * sin(melt * 1.3), 0.06 * sin(melt), 0.10 * sin(melt * 0.7 + 1.0)) - vec3(0.0, 0.0, 0.04 * drop);
    gInv = 1.12 + amp * 0.10 * sin(melt * 0.9 + 2.0) + 0.10 * build;
    gPillar = 0.5 + 0.5 * sin(melt * 0.8);
    gPillar = clamp(gPillar * amp, 0.0, 1.0);
    gFolds = 2 + int(5.0 * in0.texture + 1.0 * in0.detail + 0.1);
    gHall = mix(1.1, 2.1, in0.space);
    gNave = mix(0.74, 1.30, in0.space) * (1.0 - 0.18 * build + 0.30 * drop);
    gBend = 0.25 * nebChaos();
    // Always under way, and in a build one whole bay further with every bar.
    gFly = 0.33 * gT + (st == 2.0 ? 2.0 * CL_BAY * climb : 0.0);
    gGas = vec3(0.62 * cos(gT * 0.23) - 0.12, 1.22 + 0.10 * sin(gT * 0.4), 0.30 + 0.5 * sin(gT * 0.23));
    gStone = vec3(-0.62 + 0.10 * sin(gT * 0.31), -1.02 + 0.09 * sin(gT * 0.57), -0.95);
    gBell = vec3(0.60 + 0.10 * sin(gT * 0.27), -1.18 + 0.12 * sin(gT * 0.85), -0.25);
    gSponge = nebRot(0.55 * sin(gT * 0.37) + 0.5 * held * sin(S * 1.9) + 0.4 * drop);
    gGem = nebRot(0.4 * gT + 1.2 * m.snare * en);

    vec3 ro;
    vec3 rd;
    camAround(uv, mix(3.6, 5.1, in0.space) + 0.75 * sin(0.23 * gT) - 0.3 * drop - 0.8 * build, CAM_SPIN_UNIT, ro, rd);
    // The rig's circle becomes a sway in the nave.
    float a = uCamTravel * CAM_SPIN_UNIT * CAM_AROUND_GAIN;
    mat2 un = nebRot(a - 0.10 * sin(a));
    ro.xz = un * ro.xz;
    rd.xz = un * rd.xz;
    ro.y *= 0.4;
    // The flight itself: circling the nave's axis with the globe held in view, and banking.
    mat2 yaw = nebRot(0.17 * sin(0.38 * gT));
    mat2 nod = nebRot(0.17 * cos(0.31 * gT + 1.0));
    mat2 bank = nebRot(0.55 * sin(0.36 * gT + 1.0) + 0.35 * held * sin(S * 2.3));
    ro.yz = nod * ro.yz;
    rd.yz = nod * rd.yz;
    ro.xz = yaw * ro.xz;
    rd.xz = yaw * rd.xz;
    ro.xy = bank * ro.xy;
    rd.xy = bank * rd.xy;
    growEye(ro);

    float px = 1.0 / (uCamFocal * uResolution.y);
    vec3 fire = mix(clCandy(0.02), vec3(1.0, 0.78, 0.45), 0.6);
    vec3 col = vec3(0.0);
    float t = 0.15;
    float hit = 0.0;
    float glow = 0.0;
    // Along the ray to the first thing, and then, in the same loop, the reads about the hit: four for its slope, one
    // along that for its shade. So the field stands once in the program and the first draw is quick.
    vec3 p = ro;
    vec3 q = vec3(0.0);
    vec4 trap = vec4(0.0);
    float scale = 1.0;
    float what = 0.0;
    vec3 n = vec3(0.0);
    float open1 = 1.0;
    float e = 0.0;
    int tap = -1;
    for (int i = min(int(uSpawn), 0); i < CL_STEPS + 6; i++) {
        bool spent = tap < 0 && (i >= CL_STEPS || float(i) >= uSteps);
        vec3 k = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = 0.0;
        if (tap < 0) p = ro + rd * t;
        // Out of steps: what the last read found stands.
        if (!spent) d = clMap(tap < 0 ? p : p + (tap < 4 ? k * e : n * 0.09));
        if (tap < 0) {
            if (!spent) {
                glow += 0.010 / (0.05 + dot(p, p)) * min(d, 0.2) * 5.0;
                if (d >= px * t * (0.90 + 0.24 * t)) {
                    t += d;
                    if (t > 7.5) break;
                    continue;
                }
            } else if (t >= 6.5) {
                break;
            }
            hit = 1.0;
            q = gQ;
            trap = gTrap;
            scale = gScale / CL_ORB;
            what = gWhat;
            e = max(0.0012, px * t);
        } else if (tap < 4) {
            n += k * d;
            if (tap == 3) n = normalize(n);
        } else {
            open1 = d;
            break;
        }
        tap++;
    }
    if (hit < 0.5) col = clSky(rd);
    if (hit > 0.5) {
        float ao = 0.25 + 0.75 * clamp(open1 / 0.055, 0.0, 1.0);
        vec3 cream = vec3(1.0, 0.965, 0.90);
        vec3 L = normalize(vec3(-0.5, 0.75, -0.6));
        float dif = max(dot(n, L), 0.0);
        float wrap = 0.5 + 0.5 * dot(n, L);
        vec3 r = reflect(rd, n);
        float seen = clamp(dot(n, -rd), 0.0, 1.0);
        float fre = pow(1.0 - seen, 4.0);
        float spec = pow(max(dot(r, L), 0.0), 50.0);
        // The core's own light, on whatever faces it.
        float far2 = dot(p, p);
        float lit = max(dot(n, -p / sqrt(far2)), 0.0) / (0.35 + far2) * (0.7 + 1.2 * gLace + 1.8 * beat);
        vec3 base;
        vec3 add = vec3(0.0);
        float shine = 0.5;
        if (what < 2.5) {
            vec4 who = clWhose(p / CL_ORB);
            float hue = clHue(who);
            float band = sndSpectrum(clamp(0.10 - 0.13 * log2(max(who.w, 1e-3)), 0.05, 0.9));
            vec3 ink = clCandy(hue);
            vec3 two = clCandy(hue + 0.37);
            float tiny = smoothstep(0.10, 0.45, scale * px * t * 1.6);
            ink = mix(ink, clCandy(0.12 + 0.18 * dot(p, vec3(0.7, 0.6, 0.2))), tiny);
            // ---- the skin: tilings by the mirrors, rings from the points of touch ----
            float fw = clamp(scale * px * t * 1.6, 0.001, 0.4);
            float seam = min(min(q.x - q.y, q.y - q.z), q.y + q.z) * 0.7071;
            float tie = length(q - vec3(CL_D * 0.57735, 0.0, 0.0));
            float cut = 0.007 + 0.014 * mid;
            float seenF = 1.0 - smoothstep(0.05, 0.25, fw);
            float line = (1.0 - smoothstep(cut, cut + fw, seam)) * seenF;
            float rings = smoothstep(-fw * 40.0, fw * 40.0, cos(tie * 46.0 - 0.8 * gT) - 0.25);
            float zone = 1.0 - smoothstep(0.20, 0.20 + fw, tie);
            base = mix(ink, two, zone * rings * seenF);
            float third = smoothstep(-fw, fw, length(q - CL_C1 - vec3(0.0, 0.0, -0.44)) - 0.27);
            base = mix(mix(base, cream, 0.35 * seenF), base, third);
            base = mix(base, base * base * 0.35, line);
            float run = exp(-sqr((tie - 0.55 * (1.0 - m.kick)) * 16.0)) * m.kick * 2.0 * in0.pulse * en;
            if (what > 0.5 && what < 1.5) base = mix(vec3(1.0, 0.80, 0.45), cream, 0.3);
            add = two * (0.10 + 0.55 * band) * line * 1.2 + (two + 0.3) * run * 0.8 * seenF;
            add += base * two * 0.45 * (1.0 - ao) + ink * ink * 0.18;
            if (what > 1.5) {
                float churn = 0.5 + 0.5 * sin(seam * 40.0 + gT * 2.0);
                add = mix(fire, cream, 0.35 + 0.4 * churn) * (0.70 + 0.35 * beat);
                base *= 0.2;
            }
            lit *= 0.3;
        } else if (what < 3.5) {
            // Masonry: where the orbit passed nearest each plane says which stone; its creases are gilt.
            float a1 = sqrt(trap.w);
            float hue = 0.98 + 0.16 * sin(3.0 * p.x + 2.0 * sin(2.0 * p.y + gT * 0.5) - gT * 0.7) - 0.42 * a1 - 0.25 * trap.x + 0.05 * p.z + 0.03 * gT;
            base = mix(clCandy(hue), clCandy(hue - 0.26), smoothstep(0.05, 0.35, trap.y)) * 1.25;
            float inlay = smoothstep(0.10, 0.02, trap.z);
            base = mix(base, vec3(0.95, 0.68, 0.30), 0.85 * inlay);
            float bead = smoothstep(0.08, 0.0, trap.x) * smoothstep(0.35, 0.1, a1);
            base = mix(base, base * 0.18, 0.75 * metal);
            add = clCandy(hue + 0.5) * bead * (0.20 + 0.9 * m.hat);
            add += clCandy(0.45 + 0.8 * seen + a1) * (0.10 + 0.5 * metal) * fre * 1.5;
            ao *= 0.60 + 0.40 * smoothstep(0.0, 0.5, a1);
            shine = 0.35 + 0.9 * inlay + metal;
            dif *= 0.8;
            lit *= 1.6;
        } else if (what < 5.5) {
            vec3 b = p - gGas;
            b.xy = nebRot(0.5) * b.xy;
            b.yz = nebRot(0.45) * b.yz;
            if (what < 4.5) {
                float lat = b.y / 0.21;
                float swirl = nebFbm2(vec2(atan(b.z, b.x) * 1.5 + gT * 0.12 * (1.0 + lat), lat * 3.0), 3.0);
                base = mix(clCandy(0.90), clCandy(0.08), 0.5 + 0.5 * sin(lat * 17.0 + 5.0 * swirl));
                base = mix(base, cream, smoothstep(0.62, 0.75, swirl));
            } else {
                float rr = length(b.xz);
                float groove = 0.5 + 0.5 * sin(rr * 190.0 + 2.5 * sndWave(clamp((rr - 0.31) / 0.2, 0.0, 1.0)));
                base = mix(clCandy(0.86), clCandy(0.50), groove);
            }
        } else if (what < 6.5) {
            // The stone: what is behind bent through it, split a little by hue.
            vec3 in1 = refract(rd, n, 0.62);
            vec3 w = abs(fract(in1 * 2.3 + (p - gStone) * 4.0) - 0.5);
            base = vec3(0.05);
            add = clCandy(0.48 + 1.1 * w.x + 0.4 * seen) * (0.25 + 1.5 * w.y) + clCandy(0.2 + w.z * 2.0) * (0.25 + 1.0 * m.snare) * w.z;
            shine = 2.0;
        } else {
            // The sponge: bands by how deep the point fell, light in its holes.
            base = mix(clCandy(0.86 + 0.25 * gCell), clCandy(0.40), 0.5 + 0.5 * sin(gCell * 9.0 - gT));
            add = clCandy(0.08 + 0.3 * gCell) * (exp(-gCell * 2.5) * (0.5 + beat) + 0.5 * fre);
            shine = 0.35;
        }
        vec3 env = mix(clCandy(0.32) * 0.35, clCandy(0.95) * 0.9, smoothstep(-0.3, 0.8, r.z));
        col = base * (0.13 + 0.75 * dif + 0.28 * wrap * wrap) * ao;
        col += base * fire * lit * 2.6 * ao;
        col += base * clCandy(0.48) * max(n.z, 0.0) * 0.35 * ao;
        col += (env * (0.06 + 0.7 * fre) + spec * cream) * shine * ao;
        col += add * (what < 3.5 ? ao : 1.0);
        float haze = 1.0 - exp(-max(t - 4.0, 0.0) * 0.15);
        col = mix(col, clCandy(0.32) * (0.20 + 0.25 * exp(-3.0 * dot(rd.xy, rd.xy))) + fire * 0.10, haze);
    }
    col += fire * min(glow, 0.9) * (0.10 + 0.22 * gLace + 0.35 * beat);
    col *= 1.0 - 0.30 * smoothstep(0.7, 2.1, length(uv));
    fragColor = vec4(grade(col), 1.0);
}
