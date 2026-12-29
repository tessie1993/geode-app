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

// Nebula Nova: the seed that dreams a star.
//
// Fractal: an icosahedral kaleidoscope of folds.
// Over a still water, inside two great turning hoops, hangs a flower of filigree with a star alight in it. It is
// one fractal: space folded through the fifteen mirrors of an icosahedron, grown, pushed out along an axis and
// turned, five times over. Sliding the axis between corners, faces and edges and winding the turn between the
// folds melts it from a coral to a crown to a lotus to a burr, with every size of detail changing at once. One
// hoop is cut in the teeth of a Cantor comb, the other stands up the spectrum. A horned moon and a shell of
// nested bowls go round it, and the water gives it all back, broken by rings.
// One liquid pattern, warp fed by warp, lies over the whole frame, sky and water too: bands run from the sky across the
// outline of a form and bend over it. How far the forms sink into it, and how far it is mirrored, turns with the
// bars; a beat sends one ring out through all of it, bass drives the bands on, hats light the threads between.
// The eye travels all the while: round, in and out, up and down.
//
// Music: kick - the star spikes and its rings run out over the water; snare - the innermost fold jumps a notch;
// mids - the winding between the folds; notes - whole generations of the filigree glow; hats - the finest
// tips glitter; spectrum - the bars of the hoop; build - bar by bar it draws in, winds up and turns out another of its shapes;
// drop - it bursts into a flower far past the hoops, star bare; phrase - another axis.
// Knobs: 0 PULSE "Star burst", 1 TEXTURE "Filigree", 2 FLOW "Inner twist", 3 TONE "Enamel to glow",
// 4 BUILD "Crown or lotus", 5 SPACE "Open the seed".
// Complexity adds a winding of its own, Chaos and Warp make it breathe out of true, Energy the size of the hits.
// Cost: at most 72 steps to the seen thing and 26 to the one in the water, five folds each.

#define NV_STEPS 72
#define NV_WATER (-1.62)

/** The fold's third mirror; x = 0 and y = 0 are the other two. */
const vec3 NV_M = vec3(-0.5, -0.809017, 0.309017);
/** The fivefold, threefold and twofold axes at the sliver's corners. */
const vec3 NV_5 = vec3(0.525731, 0.0, 0.850651);
const vec3 NV_3 = vec3(0.0, 0.356822, 0.934172);
const vec3 NV_2 = vec3(0.0, 0.0, 1.0);

float gKey;
float gT;
mat3 gWind;
mat3 gFirst;
vec3 gPush;
float gGrow;
float gSize;
float gHollow;
/** The push's length: the seed's reach grows with it. */
float gArmLong;
float gThick;
float gUneven;
float gCore;
float gSpike;
float gChaos;
float gDeep;
mat3 gHoopA;
mat3 gHoopB;
/** How loud note i of the octave sounds, 0..1. */
float novaNote(float i) {
    return clamp(sndChroma(i) * uSoundDrive, 0.0, 1.0);
}

/** From the last read. 0 star, 1 filigree, 2 comb hoop, 3 spectrum hoop, 4 moon, 5 bowls. */
float gMat;
vec4 gTrap;

mat3 novaTurn(vec3 a, float r) {
    float c = cos(r);
    float s = sin(r);
    vec3 k = a * (1.0 - c);
    return mat3(k.x * a + vec3(c, s * a.z, -s * a.y), k.y * a + vec3(-s * a.z, c, s * a.x), k.z * a + vec3(s * a.y, -s * a.x, c));
}

vec3 novaFold(vec3 p) {
    p = abs(p);
    p -= 2.0 * min(dot(p, NV_M), 0.0) * NV_M;
    p.xy = abs(p.xy);
    p -= 2.0 * min(dot(p, NV_M), 0.0) * NV_M;
    p.xy = abs(p.xy);
    p -= 2.0 * min(dot(p, NV_M), 0.0) * NV_M;
    return p;
}

float novaSeed(vec3 p) {
    float r = length(p);
    float most = gSize * 1.95 * gArmLong;
    if (r > most + 0.35) return r - most;
    if (gChaos > 0.0) p += gChaos * 0.10 * sin(p.yzx * 3.0 + gT * vec3(0.7, 0.9, 0.8));
    vec3 q = gFirst * p / gSize;
    float s = gSize;
    // It has a head and a root: arms run long toward its crest, and unevenly all round.
    vec3 n = p / max(r, 1.0e-3);
    vec3 push = gPush * (1.0 + gUneven * (0.24 * n.y + 0.16 * sin(3.1 * n.x + 0.23 * gT) + 0.13 * sin(4.3 * n.z - 2.0 * n.y + 0.19 * gT)));
    float arm = dot(push, push);
    vec4 trap = vec4(1.0e3);
    float body = 1.0e3;
    for (int i = 0; i < 5; i++) {
        q = novaFold(q);
        // Taken early: later on it grows with every fold, and its bands shrink to contour lines.
        if (i == 1) trap.w = length(q);
        // Where the mirrors meet are the seams; how near each generation came to its middle is its colour.
        if (s > gDeep * 3.0) {
            trap.x = min(trap.x, min(q.x, q.y));
            trap.y = min(trap.y, abs(length(q) - 0.62));
        }
        // An arm out to where the next generation sits, waisted, with a bead at the end of it.
        float u = clamp(dot(q, push) / arm, 0.0, 1.0);
        float ball = length(q - push * u) - gThick * (0.75 + 0.35 * cos(NEB_TAU * u) + 0.10 * cos(31.0 * u));
        if (ball * s < body) {
            body = ball * s;
            trap.z = float(i);
        }
        q = gWind * q;
        q = q * gGrow - push * (gGrow - 1.0);
        s /= gGrow;
        // Generations finer than a pixel are not worth folding for.
        if (s < gDeep) break;
    }
    float d = min(body, (length(q) - 0.16) * s);
    gTrap = trap;
    // A chamber round the star.
    float in1 = gHollow - r;
    float k = 0.12;
    float h = max(k - abs(d - in1), 0.0) / k;
    return max(d, in1) + h * h * k * 0.25;
}

float novaStar(vec3 p) {
    vec3 q = novaFold(gFirst * p);
    float r = length(p);
    float d = r - gCore;
    float a = length(q - NV_5 * clamp(dot(q, NV_5), 0.0, gSpike)) - gCore * 0.32 * max(1.0 - dot(q, NV_5) / (gSpike + 0.02), 0.0);
    float b = length(q - NV_3 * clamp(dot(q, NV_3), 0.0, gSpike * 0.6)) - gCore * 0.26 * max(1.0 - dot(q, NV_3) / (0.6 * gSpike + 0.02), 0.0);
    a = min(a, b);
    float k = 0.10 * gCore + 0.01;
    float h = max(k - abs(d - a), 0.0) / k;
    return (min(d, a) - h * h * k * 0.25) * 0.8;
}

/** A ribbon hoop of radius R: height across the ribbon b, thickness c. */
float novaHoop(vec3 p, float R, float b, float c, out float th) {
    th = atan(p.z, p.x);
    vec2 l = vec2(length(p.xz) - R, p.y);
    vec2 e = abs(l) - vec2(c, b);
    return length(max(e, 0.0)) + min(max(e.x, e.y), 0.0);
}

float novaMap(vec3 p) {
    float d = novaSeed(p);
    vec4 trap = gTrap;
    gMat = 1.0;
    float e = novaStar(p);
    if (e < d) {
        d = e;
        gMat = 0.0;
    }
    float r = length(p);
    if (r > 1.45 && r < 2.75) {
        float th;
        vec3 q = gHoopA * p;
        e = novaHoop(q, 2.02, 0.10, 0.018, th);
        if (e < 0.35) {
            // Teeth of a Cantor comb: each cut leaves two thirds, three times over.
            float x = fract(th * 9.0 / NEB_TAU);
            float cut = 0.0;
            float w = 0.10;
            for (int i = 0; i < 3; i++) {
                x = fract(x) * 3.0;
                if (x > 1.0 && x < 2.0) cut = max(cut, w * smoothstep(0.0, 0.12, min(x - 1.0, 2.0 - x)));
                w *= 0.62;
            }
            e = max(e, q.y - 0.10 + cut) * 0.8;
        }
        if (e < d) {
            d = e;
            gMat = 2.0;
            trap = vec4(th, q.y / 0.10, 0.0, 0.0);
        }
        q = gHoopB * p;
        e = novaHoop(q, 2.36, 0.022, 0.05, th);
        if (e < 0.6) {
            float bar = th * 64.0 / NEB_TAU;
            float f = abs(fract(bar) - 0.5);
            float x = abs(floor(bar) + 0.5) / 32.0;
            float tall = 0.03 + 0.34 * clamp(sndSpectrum(0.02 + 0.9 * x), 0.0, 1.0);
            vec3 l = abs(vec3((f - 0.0) * 0.2317, q.y - tall * 0.5, length(q.xz) - 2.36)) - vec3(0.070, tall * 0.5, 0.028);
            float b = (length(max(l, 0.0)) + min(max(l.x, max(l.y, l.z)), 0.0)) * 0.7;
            e = min(e, b);
            trap = e < d ? vec4(th, q.y / 0.37, x, 0.0) : trap;
        }
        if (e < d) {
            d = e;
            gMat = 3.0;
        }
    }
    // The horned moon.
    float a = gT * 0.21;
    vec3 c = 1.95 * vec3(cos(a), 0.38 * sin(a * 1.3 + 1.0), sin(a));
    vec3 q = p - c;
    e = length(q) - 0.21;
    if (e < d) {
        q.xy = nebRot(gT * 0.3) * q.xy;
        e = max(e, 0.17 - length(q - vec3(0.10, 0.03, 0.0)));
        if (e < d) {
            d = e;
            gMat = 4.0;
            trap = vec4(q * 5.0, 0.0);
        }
    }
    // The nested bowls, each turned against the last.
    a = -gT * 0.16 + 2.4;
    c = 1.72 * vec3(cos(a), 0.45 * sin(a * 0.9), sin(a));
    q = p - c;
    e = length(q) - 0.25;
    if (e < d) {
        float b = 1.0e3;
        float rq = length(q);
        for (int i = 0; i < 3; i++) {
            float fi = float(i);
            float an = gT * (0.5 + 0.3 * fi) + fi * 2.0;
            vec3 ax = vec3(cos(an), sin(an), 0.4) * 0.928;
            b = min(b, max(abs(rq - 0.24 + 0.068 * fi) - 0.007, dot(q, ax) - 0.05));
        }
        b = min(b, rq - 0.05);
        if (b < d) {
            d = b;
            gMat = 5.0;
            trap = vec4(rq, 0.0, 0.0, 0.0);
        }
    }
    gTrap = trap;
    return d;
}

float novaField(vec3 p) {
    bool idle = growIdle() && !(uLife > 0.0);
    float k = idle ? 1.0 : growOpen(p, 0.18);
    vec3 q = idle ? p : growOpened(p, k);
    float d = 1.0e3;
    float first = 1.0e3;
    vec4 trap = vec4(0.0);
    float mat = 0.0;
    for (int i = min(int(uSpawn), 0), n = growPasses(); i < n; i++) {
        if (i == 1 && !(uSpawn > 0.0)) continue;
        if (i == 2 && !(uFractal > 0.0)) continue;
        if (i > 2 && !growBorn(i - 3)) continue;
        vec3 at = i == 0 ? q : (i == 1 ? q - growSpawnShift(vec3(0.0, 0.0, 1.0), 1.0) : (i == 2 ? growChildSpace(q, 3.0, 2.0) : growBirthAt(i - 3, p)));
        float e = novaMap(at);
        if (i == 0) first = e;
        // At rest the map alone, read once.
        if (idle) {
            d = e;
            break;
        }
        if (i == 2) e = growFractalChild(e / 3.0, first, growFractalReach(0.25));
        if (i < 3) e *= k;
        if (i > 2) e = growBirthDist(e);
        if (e < d) {
            d = e;
            trap = gTrap;
            mat = gMat;
        }
    }
    if (!idle) {
        gTrap = trap;
        gMat = mat;
    }
    return d * 0.85;
}

/** What the last walk met. */
bool gHit;
float gFar;
vec3 gNor;
float gShut;

/**
 * Along the ray to the first thing, and then, in the same loop, the reads about the hit: four for its slope,
 * one along that for how shut in the place is. One loop, so the field stands once in the
 * program and compiles fast. A pixel is px.x + px.y t wide.
 */
void novaWalk(vec3 ro, vec3 rd, float t, float far, float n, vec2 px) {
    gHit = false;
    gNor = vec3(1.0e-7);
    gShut = 1.0;
    float mat = 0.0;
    vec4 trap = vec4(0.0);
    vec3 p = ro;
    float h = 0.0;
    int k = -1;
    for (int i = 0; i < NV_STEPS + 5; i++) {
        vec3 c = vec3(k < 2 ? 1.0 : -1.0, k == 0 || k == 2 ? 1.0 : -1.0, k == 0 || k == 3 ? 1.0 : -1.0);
        if (k < 0) {
            if (float(i) >= n || t > far) break;
            p = ro + rd * t;
        }
        if (k == 4) gNor = normalize(gNor);
        float d = novaField(k < 0 ? p : p + (k < 4 ? h * c : gNor * 0.09));
        if (k < 0) {
            float w = px.x + px.y * t;
            if (d < 0.6 * w + 0.0005) {
                gHit = true;
                mat = gMat;
                trap = gTrap;
                h = clamp(w, 0.0014, 0.05);
                k = 0;
            } else {
                t += d;
            }
            continue;
        }
        if (k < 4) gNor += c * d;
        else gShut = clamp(d / 0.055, 0.0, 1.0);
        k++;
        if (k == 5) break;
    }
    gFar = t;
    gMat = mat;
    gTrap = trap;
}

/** The palette from gKey on, mixed once a pixel; read back and forth, so it never jumps at the end of its span. */
vec3 gInk[14];

// Fixed reads and weights, no computed index: this is copied in at every call, and an index makes the first draw slow.
vec3 novaCol(float t) {
    float x = 12.0 * (1.0 - abs(mod(t, 2.0) - 1.0));
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * max(1.0 - abs(x - k), 0.0)
        + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * max(1.0 - abs(x - 4.0 - k), 0.0)
        + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * max(1.0 - abs(x - 8.0 - k), 0.0)
        + gInk[12] * max(x - 11.0, 0.0);
}

/** How far the forms are given over to the flow, and how far the flow is mirrored: both come and go with the song. */
float gMelt1;
float gMirror;
float gRush;
/** Where the beat's ring starts in the flow, how far out it is by now, how strong; how bright the threads are. */
vec3 gAim = vec3(0.0, 0.0, 1.0);
vec2 gRing;
float gLine;

/**
 * The flow: one liquid pattern in every direction, warp fed by warp, that covers world and forms alike. A form
 * asks for it along the ray pushed by its normal, not at all at its outline, so the bands run on across the edge
 * and bend over what is there.
 */
vec3 novaFlow(vec3 d) {
    // Folded through the same fifteen mirrors as the seed itself, when the song calls for it.
    vec3 q = novaTurn(normalize(vec3(0.3, 1.0, 0.2)), 0.06 * gT) * d;
    q = mix(q, novaFold(q) * 1.4 - 0.3, gMirror) * 3.4;
    float x0 = length(d - gAim) - gRing.x;
    q += gRing.y * exp(-22.0 * x0 * x0);
    float a = 0.80;
    float f = 1.15;
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        q += a * sin(q.yzx * f + gT * vec3(0.23, -0.19, 0.16) * (1.0 + 0.4 * fi) + vec3(1.7, 0.6, 2.9) * fi);
        a *= 0.66;
        f *= 1.5;
    }
    float v = q.x + 0.7 * q.y + 0.4 * q.z;
    float w = q.y - q.z;
    // Broad bands of two inks that wander along the palette, thin lines riding in them, a bright thread between.
    float s = sin(v * 2.3 + gRush);
    float turn = 0.10 * sin(0.11 * gT);
    vec3 one = novaCol(0.04 + 0.11 * sin(0.7 * w) + turn);
    vec3 two = novaCol(0.27 + 0.10 * sin(0.6 * v + 1.0) - turn) * 0.50;
    vec3 hot = mix(novaCol(0.52 + 0.2 * sin(0.5 * w + 2.0)), vec3(1.0, 0.92, 0.82), 0.35);
    vec3 col = mix(two, one * 1.05, smoothstep(-0.22, 0.22, s));
    float fine = sin(v * 11.5 + 2.0 * w);
    col *= 0.86 + 0.22 * smoothstep(-0.4, 0.4, fine);
    return col + hot * (exp(-14.0 * abs(s)) * gLine + 0.16 * smoothstep(0.75, 1.0, fine));
}

/** A dome of cut petals: polar folds inside polar folds, over a warm horizon. */
vec3 novaSky(vec3 rd, float hats) {
    vec3 warm = mix(novaCol(0.02), vec3(1.0, 0.86, 0.66), 0.5);
    vec3 col = mix(warm * 0.9, novaCol(0.40) * 0.32, smoothstep(-0.05, 0.75, rd.y));
    col = mix(col, novaFlow(rd), 0.78);
    // The dome, flattened from its pole.
    vec2 z = rd.xz / (1.15 + abs(rd.y));
    float mag = 1.0;
    float edge = 1.0e3;
    float tone = 0.0;
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float seg = NEB_TAU / (10.0 - 2.0 * fi);
        float a = atan(z.y, z.x) + 0.04 * gT * (1.0 - 2.0 * mod(fi, 2.0));
        a = abs(mod(a, seg) - 0.5 * seg);
        float r = length(z);
        z = r * vec2(cos(a), sin(a));
        // A petal: a round leaf set out along the spoke.
        float leaf = length(z - vec2(0.52 + 0.05 * sin(gT * 0.2 + fi), 0.0)) - 0.24;
        edge = min(edge, abs(leaf) * mag);
        tone += leaf < 0.0 ? 1.0 / (1.0 + fi) : 0.0;
        z = (z - vec2(0.52, 0.0)) * 2.1;
        mag /= 2.1;
    }
    float up = smoothstep(0.02, 0.35, rd.y);
    col = mix(col, novaCol(0.10 + 0.27 * tone) * 0.55, 0.55 * up * step(0.1, tone));
    col += mix(novaCol(0.55), warm, 0.5) * exp(-edge * 210.0) * 0.55 * up;
    // Low cloud banks.
    float f = nebFbm2(rd.xz * 3.0 / (0.35 + abs(rd.y)) * 0.5 + 0.03 * gT, 4.0);
    col = mix(col, warm * 1.05, smoothstep(0.45, 0.8, f) * exp(-rd.y * rd.y * 26.0) * 0.8);
    col += nebStars(nebSky(rd), 6.0, 2, vec2(0.0), 1.0, 0.25, hats, gT) * up * 0.7;
    return col;
}

/** Colour of the thing met at p. */
vec3 novaShade(vec3 ro, vec3 rd, float t, float px, NebSong m, float build, vec3 sky) {
    vec3 p = ro + rd * t;
    float mat = gMat;
    vec4 trap = gTrap;
    vec3 warm = mix(novaCol(0.0), vec3(1.0, 0.86, 0.66), 0.55);
    float r = length(p);
    if (mat < 0.5) {
        vec3 c = mix(vec3(1.0, 0.95, 0.84), warm, clamp((r - gCore) * 2.0, 0.0, 1.0)) * 1.25;
        return mix(c, novaCol(0.06) * 1.3, smoothstep(gCore, gSpike, r));
    }
    vec3 nor = gNor;
    float occ = gShut;
    vec3 out1 = p / max(r, 1.0e-3);
    float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
    vec3 L = normalize(vec3(-0.5, 0.75, -0.45) - 0.4 * rd);
    float key = clamp(dot(nor, L), 0.0, 1.0);
    vec3 ref = reflect(rd, nor);
    vec3 gilt = mix(vec3(1.0, 0.74, 0.36), warm, 0.3);
    float fine = 1.0 - smoothstep(0.004, 0.02, px);
    vec3 base;
    vec3 lit = vec3(0.0);
    float metal = 0.0;
    float glow = nebKnob(3) + 0.5;
    if (mat < 1.5) {
        // Three traps, three layers: enamel by where on the fold, bands by the shells it passed, gilt on the seams.
        // Hot at the heart, cold at the tips.
        float band = clamp(trap.y, 0.0, 0.6);
        base = novaCol(-0.06 + 0.62 * r / gSize + 0.5 * band + 0.10 * trap.z + 0.10 * p.y);
        base = mix(base, base.brg, smoothstep(0.35, 0.8, sin(9.0 * trap.y + 4.0 * r)) * 0.55);
        base = mix(base, vec3(1.0, 0.95, 0.88), smoothstep(0.07, 0.0, trap.y) * 0.55);
        // Enamelled scales along each arm: every other one its own turn of the ink with a fan in it, inked round.
        float row = 9.0 * r / gSize + 0.45 * abs(sin(7.0 * trap.w));
        float at = fract(row);
        float soft = min(14.0 * px / gSize, 0.4);
        float odd = smoothstep(0.5 - soft, 0.5 + soft, abs(fract(row * 0.5) * 2.0 - 1.0));
        base = mix(base, base.gbr * 0.95, 0.75 * odd * (0.55 + 0.45 * sin(28.0 * trap.w) * fine));
        base *= 1.0 - 0.6 * (1.0 - smoothstep(0.04, 0.10 + soft, min(at, 1.0 - at))) * (1.0 - soft);
        metal = smoothstep(0.05, 0.015, trap.x) * fine;
        base = mix(base, gilt, metal);
        // Film: the hue walks as the look turns.
        base = mix(base, novaCol(1.2 * ndv + 0.5 * r), 0.25);
        base = mix(base, novaFlow(rd + 0.9 * nor * ndv) * 1.3, 0.45 * gMelt1);
        float note = novaNote(floor(mod(floor(trap.z * 3.0 + trap.w * 1.5), 12.0)));
        lit = base * (0.05 + 0.85 * note) * (0.3 + 1.4 * glow);
        lit += novaCol(0.6 * r - 0.1 * gT) * smoothstep(0.10, 0.0, trap.y) * (0.15 + 0.5 * m.hat) * glow;
    } else if (mat < 2.5) {
        float seg = trap.x * 36.0 / NEB_TAU;
        vec2 g = vec2(fract(seg) - 0.5, trap.y * 0.5);
        float mark = abs(length(g) - 0.27) - 0.06;
        base = mix(gilt, novaCol(0.50 + 0.3 * step(0.5, fract(floor(seg) * 0.5))) * 0.6, smoothstep(0.03, -0.03, mark) * fine);
        metal = 0.8;
    } else if (mat < 3.5) {
        base = novaCol(0.05 + 0.75 * trap.z);
        lit = base * smoothstep(0.0, 1.0, trap.y + 0.15) * 0.8;
        metal = 0.3;
    } else if (mat < 4.5) {
        float mare = nebFbm3(trap.xyz * 1.6, 4.0);
        base = mix(vec3(0.95, 0.90, 0.82), novaCol(0.62) * 0.55, smoothstep(0.35, 0.65, mare));
        nor = normalize(nor + 0.5 * (mare - 0.5));
    } else {
        base = mix(gilt, novaCol(0.30 + 2.2 * trap.x), 0.6);
        lit = trap.x < 0.06 ? vec3(1.0, 0.8, 0.5) : vec3(0.0);
        metal = 0.6;
    }
    vec3 env = mix(novaCol(0.5) * 0.35, warm, clamp(0.5 + 0.7 * ref.y, 0.0, 1.0));
    float fres = pow(1.0 - ndv, 4.0);
    vec3 col = base * (0.24 + 0.95 * key) * (0.25 + 0.75 * occ);
    col += base * env * metal * 0.7 * occ + env * fres * 0.6 * occ;
    col += vec3(1.0, 0.95, 0.88) * pow(clamp(dot(ref, L), 0.0, 1.0), mix(40.0, 18.0, metal)) * 0.7 * occ;
    // Lit from within, strongest close in.
    float star = clamp(-dot(nor, out1), 0.0, 1.0) + 0.25 * (1.0 - occ);
    col += base * (0.4 + warm) * star * (0.9 + 0.9 * m.kick + 1.4 * build) * 1.3 / (0.45 + 1.4 * r * r);
    col += lit;
    return mix(col, sky, 1.0 - exp(-0.02 * max(t - 3.0, 0.0)));
}

// The climb, x: 0 to 1 through a build, a step further with every bar of it and never at rest (the engine's own
// build-up is full within a second); let go over the drop's first moments. y: the bars counted, each eased in
// over its first half: what a new bar turns over is a wave of this, so it runs on through any section.
vec2 novaClimb(NebSong m) {
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float ease = smoothstep(0.0, 0.55, ph);
    float swell = smoothstep(0.1, 0.95, m.build);
    float up = 0.2 * swell;
    up = up * (1.0 - SND_IN_DROP) + 0.8 * (1.0 - exp(-0.42 * SND_CLIMB));
    return vec2(up, floor(m.bars) + ease);
}

void main() {
    vec2 uv = view();
    NebIn k = nebSetup();
    NebSong m = nebSong();
    vec2 climb = novaClimb(m);
    gT = nebTime();
    gChaos = nebChaos();
    float e = nebEnergy();
    float walk = floor(m.bars / 8.0) + smoothstep(0.80, 1.0, fract(m.bars / 8.0));
    gKey = 0.02 + nebKeyShift(0.1) + 0.35 * nebKnob(3) + 0.11 * walk + (0.04 + 0.12 * climb.x) * sin(1.6 * climb.y);
    for (int i = min(int(uSpawn), 0); i < 14; i++) gInk[i] = nebRich(pal(gKey + float(i) / 12.0), 0.35);

    float drop = SND_IN_DROP;
    // It is thrown a little past where it settles.
    if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
        drop += 0.3 * exp(-5.0 * 0.7 * bars) * sin(6.0 * bars);
    }
    gMelt1 = clamp(0.30 + 0.24 * sin(1.45 * climb.y + 0.5) + 0.22 * climb.x + 0.12 * drop, 0.0, 0.75);
    gMirror = clamp(0.5 + 0.9 * sin(0.8 * climb.y + 0.4) + drop, 0.0, 1.0);
    float since = fract(m.beats);
    gRing = vec2(1.7 * since, 0.55 * smoothstep(0.0, 0.1, since) * (1.0 - since) * (0.35 + 0.65 * e + 0.5 * m.kick));
    gLine = 0.40 + 0.75 * m.hat;
    gRush = 0.55 * gT + 1.1 * clamp(sndShaped(SND_LOW), 0.0, 1.0) + 0.6 * m.kick;
    float build = climb.x * (1.0 - clamp(drop, 0.0, 1.0));
    float hold = 0.35 + 0.65 * build;

    float punch = (1.0 + 1.99 * nebKnob(0)) * (1.0 + max(nebKnob(0), 0.0)) * (0.5 + 0.5 * e);
    // The axis pushed out along: corners, faces, edges and all between.
    float ph = 1.25 * climb.y + gT * 0.13;
    vec3 w = 0.5 + 0.5 * cos(ph + vec3(0.0, 2.1, 4.2));
    w = w * w + vec3(1.0, 0.0, 0.0) * max(-2.0 * nebKnob(4), 0.0) * 1.5 + vec3(0.0, 0.3, 1.0) * max(2.0 * nebKnob(4), 0.0) * 1.5;
    gPush = normalize(w.x * NV_5 + w.y * NV_3 + w.z * NV_2);
    gGrow = 3.0 + 0.30 * sin(gT * 0.17 + 1.0) - 1.3 * nebKnob(1) + 0.20 * build + 0.20 * hold * sin(1.9 * climb.y) + 0.12 * drop;
    gPush *= 1.0 + 0.16 * m.kick * punch * (1.0 - build) + 0.30 * drop + 0.16 + hold * 0.20 * sin(2.4 * climb.y + 0.6);
    float wind = 0.62 + 0.36 * sin(gT * 0.19) + 0.25 * clamp(sndShaped(SND_MIDDLE), 0.0, 1.0) + 1.5 * nebKnob(2) + 0.9 * k.detail;
    wind += 0.35 * drop + hold * 0.75 * sin(1.7 * climb.y + 1.0) + 0.5 * build;
    gWind = novaTurn(normalize(vec3(0.3, 0.9, 0.35)), wind);
    float notch = floor(m.beats * 0.5 + 0.5) + smoothstep(0.0, 0.3, fract(m.beats * 0.5 + 0.5));
    gFirst = novaTurn(NV_5, NEB_TAU / 5.0 * mod(notch, 5.0)) * novaTurn(normalize(vec3(0.2, 1.0, 0.1)), 0.11 * gT);
    gSize = (0.94 + 0.05 * sin(gT * 0.4) - 0.10 * build + 0.12 * build * cos(2.4 * climb.y) + 0.22 * drop) * (1.0 + 0.35 * nebKnob(5));
    gHollow = (0.27 + 0.10 * drop + 0.09 * hold * sin(2.1 * climb.y)) * (1.0 + 1.5 * nebKnob(5));
    gThick = (0.120 + 0.03 * sin(gT * 0.29)) * (1.0 - 1.1 * nebKnob(1)) + 0.03 * build;
    gArmLong = length(gPush) * 1.15;
    gUneven = 1.0 - 0.45 * build * (0.5 + 0.5 * sin(1.9 * climb.y));
    gCore = 0.15 + 0.05 * m.kick * punch + 0.05 * build + 0.10 * drop;
    gSpike = gCore + 0.10 + 0.45 * m.kick * punch * (1.0 - build) + 0.8 * drop + 0.1 * clamp(sndShaped(SND_LOW), 0.0, 1.0);
    gHoopA = novaTurn(vec3(0.0, 1.0, 0.0), 0.17 * gT) * novaTurn(normalize(vec3(1.0, 0.0, 0.4)), 0.42 + 0.35 * sin(gT * 0.12) + 0.9 * drop + 0.8 * hold * sin(1.3 * climb.y));
    gHoopB = novaTurn(vec3(0.0, 1.0, 0.0), -0.10 * gT) * novaTurn(normalize(vec3(0.5, 0.0, -1.0)), 0.62 + 0.3 * cos(gT * 0.10) - 0.6 * drop + 0.8 * hold * cos(1.1 * climb.y));

    vec3 ro;
    vec3 rd;
    float asp = uResolution.x / max(uResolution.y, 1.0);
    float wide = clamp((asp - 0.45) / 0.55, 0.0, 1.0);
    // The eye travels: round it, in and out, up from the water and down again, leaning as it goes.
    camAround(nebRot(0.20 * sin(gT * 0.27 + 0.5)) * uv, mix(5.2, 4.3, wide) * (1.0 + 0.17 * sin(gT * 0.47)) - 0.7 * build + 0.4 * drop, CAM_SPIN_UNIT, ro, rd);
    mat2 ry = nebRot(0.17 * gT);
    ro.xz = ry * ro.xz;
    rd.xz = ry * rd.xz;
    mat2 tip = nebRot(-0.18 - 0.17 * sin(gT * 0.39));
    // Tip about the eye's own right hand, so the water stays level.
    vec3 side = normalize(vec3(ro.z, 0.0, -ro.x) + 1.0e-5);
    vec3 fore = normalize(vec3(-ro.x, 0.0, -ro.z) + 1.0e-5);
    vec2 a = tip * vec2(dot(rd, fore), rd.y);
    rd = side * dot(rd, side) + fore * a.x + vec3(0.0, a.y, 0.0);
    a = tip * vec2(dot(ro, fore), ro.y);
    ro = side * dot(ro, side) + fore * a.x + vec3(0.0, a.y, 0.0);
    ro.y = max(ro.y, NV_WATER + 0.35);

    gAim = -normalize(ro);
    float px = 2.0 / (max(uCamFocal, 0.1) * max(uResolution.y, 1.0));
    gDeep = 8.0 * px;
    float reach = 2.8 + growSlack(1.7, 1.0, 0.25);
    float b = dot(ro, rd);
    float water = rd.y < -0.0005 ? (NV_WATER - ro.y) / rd.y : 1.0e4;
    float n = min(uSteps * 0.8, float(NV_STEPS));
    vec3 warm = mix(novaCol(0.0), vec3(1.0, 0.86, 0.66), 0.55);
    float miss = length(ro - rd * b);
    vec3 col = vec3(0.0);
    vec3 thr = vec3(1.0);
    float gone = 0.0;
    float rough = 0.6;
    float t = -1.0;
    // Two legs: what is seen, and, off the water, what the water shows.
    for (int leg = 0; leg < 2; leg++) {
        float b2 = dot(ro, rd);
        float disc = b2 * b2 - dot(ro, ro) + reach * reach;
        float x = max(-b2 - sqrt(max(disc, 0.0)), 0.04);
        float far = disc > 0.0 ? -b2 + sqrt(disc) : 0.0;
        if (leg == 0) far = min(far, water);
        novaWalk(ro, rd, x, far, n, px * rough / 0.6 * vec2(gone, 1.0));
        bool hit = gHit;
        x = gFar;
        vec3 sky = novaSky(rd, leg == 0 ? m.hat : 0.0);
        if (hit) {
            if (leg == 0) t = x;
            col += thr * novaShade(ro, rd, x, px * (gone + x) * (rough + 0.4), m, build, sky);
            break;
        }
        if (leg == 1 || water > 9.0e3) {
            col += thr * sky;
            break;
        }
        vec3 p = ro + rd * water;
        float r = length(p.xz);
        // Rings run out from under the star; small chop everywhere, gone with distance.
        float beat = fract(m.beats);
        float ring = 0.0;
        for (int i = 0; i < 2; i++) {
            float y = r - 0.3 - 2.6 * (beat + float(i));
            ring += cos(y * 9.0) * exp(-3.0 * y * y) * exp(-0.7 * (beat + float(i))) * (0.4 + 0.6 * punch);
        }
        float calm = 1.0 / (1.0 + 0.05 * water * water);
        vec2 chop = vec2(nebValue2(p.xz * 3.0 + gT * 0.4), nebValue2(p.zx * 3.0 - gT * 0.35)) - 0.5;
        vec2 bend = (0.10 * chop + 0.07 * ring * p.xz / max(r, 0.1)) * calm;
        float fog = 1.0 - exp(-0.004 * water * water);
        float fres = 0.25 + 0.75 * pow(1.0 - clamp(-rd.y, 0.0, 1.0), 3.0);
        vec3 deep = novaFlow(normalize(rd + vec3(bend.x, 0.0, bend.y) * 2.0)) * 0.6;
        col = (deep * (1.0 - fres) + warm * 0.35 / (0.6 + r * r) * (0.5 + 0.5 * ring) * (1.0 + m.kick)) * (1.0 - fog) + warm * 0.85 * fog;
        thr = vec3(fres * (1.0 - fog));
        gone = water;
        rough = 1.8;
        n *= 0.42;
        ro = p;
        rd = reflect(rd, normalize(vec3(bend.x, 1.0, bend.y)));
        rd.y = abs(rd.y);
    }
    float bloom = 0.0;
    // The star's bloom, where nothing stands before it.
    if (!(t > 0.0 && t < -b - 0.35) && b < 0.0) bloom = 0.020 / (0.02 + miss * miss) + 0.05 / (0.25 + miss * miss);
    col += warm * bloom * (0.6 + 0.6 * m.kick + 0.5 * drop);
    col = col / (1.0 + 0.25 * col);
    fragColor = vec4(grade(col), 1.0);
}
