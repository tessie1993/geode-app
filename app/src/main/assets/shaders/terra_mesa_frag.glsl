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
//#include lib_terra

// Terrain Mesa: THE PAPER FLOWER THEATRE. A shadow box of seventeen sheets of cut paper, every one a different
// drawing: a lace proscenium, an agave, a branching candelabra, a ribbon that is the song's waveform, a stepped town,
// hills, and behind them a table mountain whose five strata melt into a flower of nested fractal rosettes and
// back. Three snowflakes hang over it and two rose windows turn behind, lamp-lit.
//
// THE FRACTAL: plane mirror folds, cut in paper. The flower's sheets are four figures that pass into one another
// (figure()): feathers with rosettes at their tips, Koch snowflakes (flake()), wreaths of branching trees (tree()) and
// star polygons nested in their own corners. The lace round and behind it is Kleinian (lace()): fold into a box, step
// aside, turn, and inside a circle turn the plane inside out. Every step keeps angles, so a distance divided by
// the stretch so far is a true one, every strut comes out the same width of paper at every scale, and what is too
// small to cut closes by itself. All constants glide: nothing is ever cut anew.
//
// THE SPACE is not marched. A sheet is one division by its depth and one 2D distance (sheetAt), front to back;
// its cut edge is the same distance read a paper's thickness further on, and its shadow that of the three
// sheets before it read towards the lamp.
//
// ---- audio ------------------------------------------------------------------
//
//   spectrum  each rosette is a band and grows by it; the hills are bands too
//   kick      a push starts at the back sheet and travels to the front, each sheet jumping at the viewer in turn
//   snare     a paper lightning bolt drops behind the flower, and the lace pinches shut
//   hats      gold foil along the cuts glints
//   bass      breathes the space between the sheets; mid makes the ribbon swim and bends the branches and the
//             snowflakes' points
//   chroma    the twelve windows of the town
//   beat      rosettes and rose windows click round, each against the next
//   phrase    every rosette passes into its next figure, the lace and the papers' colours with it
//   build up  a stage to a bar, the colours and figures turning over with each: the box is pressed and the flower folds
//             back to a mountain; the rose windows rise over it; the mountain is cut through to lace; a half-shut flower
//             of other figures stands up in the lace; it strains open. All the while the camera closes in
//   bar       the camera takes a new place
//   drop      it springs open: the arch flies past the viewer, the flower opens over the whole sky in new figures
//
// ---- controls ---------------------------------------------------------------
//
//   k0 PULSE    Drum Kick     how hard each beat throws the sheets forward
//   k1 TEXTURE  Lace Detail   from plain solid paper to the finest fractal lace
//   k2 FLOW     Paper Wind    from still sheets to sheets that wave and wring like cloth
//   k3 TONE     Lantern Glow  from pale paper lit from the front to neon paper lit from behind
//   k4 BUILD    Paper Bloom   from a plain table mountain to the fractal flower wide open
//   k5 SPACE    Box Depth     from a flat print to a deep tunnel of sheets
// Complexity (uMorph) prints finer lace on every sheet, Fractal cuts the mountain through with it; Chaos (uWarp, uTurbulence, uTwist) waves and wrings; Energy
// (uIntensity) scales every reaction; Spawn opens the flower; Front and Back layer pull the arch and the rose
// windows; a birth is a paper lantern let go. Detail sets the lace's folds and the shadows.

#define MB_SHEETS 17
/** The flower's front sheet; it is this one and the four behind it. */
#define MB_FLOWER 7
#define MB_ROSE 14

float gClock;
float gH;          // half the frame's height, in the drawing's units
float gW;          // half its width
float gWake;       // 0 a mountain, 1 the flower
float gFig;        // which of the four figures its sheets show
float gSpread;     // how far it is open
float gBolt;
float gPinch;
float gSing;
float gSwim;
float gTick;
float gStrut;      // half a strut's width
float gOpen;       // how much of the sheets is lace, 0..1
int gFolds;
vec3 gLaceA;       // step aside (x), turn (y), circle (z), at this moment of the song
float gSway;
float gRise;       // how much larger the rose windows have grown in a build
float gPierce;     // Fractal: how far the flower's plates are cut through
float gSlide;      // the strata slipping past one another in a build

/** What the last sheetAt was looking at: a coordinate for the print, a hue, and the emission. */
vec2 gQ;
float gHue;
float gLit;

mat2 rot2(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, s, -s, c);
}

/** Kleinian lace. x: the distance to the nearest strut's middle, y: how deep the point fell (for colour). */
vec2 lace(vec2 p, vec3 k, float aside, int folds) {
    float sc = 1.0;
    float d = 1e3;
    float deep = 0.0;
    mat2 m = rot2(k.y);
    for (int i = 0; i < 6; i++) {
        if (i >= folds) break;
        p = m * (abs(p - 2.0 * floor(0.5 * p + 0.5)) - vec2(k.x, aside));
        float r2 = max(dot(p, p), 1e-4);
        float s = max(k.z / r2, 1.0);
        d = min(d, abs(sqrt(r2) - sqrt(k.z)) / sc);
        p *= s;
        sc *= s;
        deep += log(s);
        d = min(d, min(abs(p.x), abs(p.y)) / sc);
    }
    return vec2(d, deep);
}

vec2 fold(vec2 p, float n, float turn) {
    float w = TERRA_TAU / n;
    float a = atan(p.y, p.x + 1e-5) + turn;
    a = abs(mod(a + 0.5 * w, w) - 0.5 * w);
    return length(p) * vec2(cos(a), sin(a));
}

/** A branching thing grown by mirrors from the origin up: segment, then two like it, turned and smaller. */
float tree(vec2 p, float len, float wide, float leaf, float bend, float ratio, int n) {
    float sc = 1.0;
    float d = 1e3;
    float s1 = sin(bend);
    float c1 = cos(bend);
    for (int i = 0; i < 7; i++) {
        if (i >= n) break;
        float y = clamp(p.y / len, 0.0, 1.0);
        d = min(d, (length(vec2(p.x, p.y - len * y)) - wide * mix(1.0 - 0.35 * y, 0.35 + 3.4 * y * (1.0 - y), leaf)) / sc);
        p.y -= len * 0.86;
        p.x = abs(p.x);
        p = vec2(c1 * p.x - s1 * p.y, s1 * p.x + c1 * p.y);
        p /= ratio;
        sc /= ratio;
    }
    return d;
}

float smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

float box(vec2 p, vec2 b) {
    vec2 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
}

/** Koch's edge folded round an n-gon of apothem a: a snowflake whose bumps lean by `lean`. */
float flake(vec2 p, float n, float a, float lean, int folds) {
    vec2 q = fold(p, n, 0.0);
    float len = 2.0 * a * tan(0.5 * TERRA_TAU / n);
    vec2 e = vec2(q.y, q.x - a) / len;
    float sc = len;
    vec2 m = vec2(-cos(lean), sin(lean));
    for (int i = 0; i < 4; i++) {
        if (i >= folds) break;
        e = vec2(3.0 * abs(e.x) - 0.5, 3.0 * e.y);
        sc /= 3.0;
        e -= 2.0 * max(dot(e, m), 0.0) * m;
        e.x -= 0.5;
    }
    return e.y * sc * 0.85;
}

/** One of four figures of a rosette, reaching about to radius 1. n: its count; w: the figure; j: the sheet. */
float figure(int w, vec2 p, float n, float j, int folds) {
    vec2 q = fold(p, n, 0.0);
    if (w == 0) {
        // Feathers: a long and a short leaf in turn, each tip carrying a small rosette of its own.
        float r = length(q);
        vec2 tip = fold(q - vec2(0.83, 0.0), 5.0, 0.0);
        float wide = 1.05 * r * tan(0.5 * TERRA_TAU / n) * smoothstep(0.98, 0.45, r) + 0.012;
        float leaf = max(abs(q.y) - min(wide, 0.17), q.x - 0.96) * 0.85;
        vec2 h = fold(p, n, 0.5 * TERRA_TAU / n);
        float low = max(abs(h.y) - 0.11 * smoothstep(0.80, 0.35, h.x), h.x - 0.78) * 0.85;
        float bud = max(abs(tip.y) - 0.055 * smoothstep(0.17, 0.05, tip.x), tip.x - 0.17);
        // Barbs, slit from the edge inwards.
        float slit = 0.010 - abs(fract((q.x + 0.9 * abs(q.y)) * 11.0) - 0.5) / 11.0;
        leaf = max(leaf, min(slit, abs(q.y) * -1.0 + wide + 0.2) - 0.25 * step(abs(q.y), 0.030));
        return min(min(leaf, low), min(bud, dot(q, vec2(0.62, 0.785)) - 0.17));
    }
    if (w == 1) return flake(rot2(0.2 * j) * p, n > 8.5 ? 5.0 : 6.0 - step(6.5, n) * 3.0, n > 6.5 && n < 8.5 ? 0.50 : 0.66, 0.5235988 + 0.16 * gSing, folds);
    if (w == 2) {
        // A wreath of branching trees grown from a small star.
        float t = tree(vec2(q.y, q.x - 0.10), 0.36, 0.050, 0.55, 0.52 + 0.14 * gSing, 0.68, folds + 2);
        return min(t, flake(p, 5.0, 0.22, 0.52, 2));
    }
    // Star polygons nested in star polygons: the same outline again at every corner, a third the size.
    float d = 1e3;
    float sc = 1.0;
    float size = 0.70;
    for (int i = 0; i < 4; i++) {
        if (i >= folds) break;
        float edge = dot(q, vec2(0.9397, 0.3420)) - 0.86 * size;
        d = min(d, (abs(edge) - 0.045) * sc);
        d = min(d, (max(abs(q.y) - 0.020, edge)) * sc);
        q = fold(q - vec2(size, 0.0), n, 0.0) / 0.42;
        sc *= 0.42;
    }
    return d;
}

/** A stratum of the mountain: a ledge with a notched, sagging rim. */
float tier(vec2 p, float half2, float top) {
    float rim = 0.035 * sin(p.x * 9.0 + top * 17.0) + 0.02 * sin(p.x * 23.0 + top * 5.0);
    float scar = 0.05 * sin(p.y * 13.0 + top * 9.0) + 0.028 * abs(sin(p.y * 31.0 + sign(p.x)));
    float side = abs(p.x) - half2 * (0.90 + 0.42 * (top - p.y)) - scar;
    return max(side * 0.95, p.y - top - 0.6 * rim);
}

/** Sheet k at p: the distance to its edge, negative on the paper. */
float sheetAt(vec2 p, int k, bool fine) {
    float base = -0.62 * gH;           // where the ground of the scene is
    vec2 m = vec2(abs(p.x), p.y);
    vec2 h = p - vec2(0.0, 0.10 * gH); // the flower's own place
    gQ = p;
    gHue = 0.0;
    gLit = 0.0;
    int folds = fine ? gFolds : 2;
    float d = 1e3;
    if (k == 0) {
        // The proscenium: an ogee arch, all lace, with a plain gilt lip.
        vec2 q = vec2(m.x / (gW * 0.98), p.y / gH);
        float arch = length(vec2(q.x, max(abs(q.y - 0.05) - 0.42, 0.0) * 1.75)) - 0.93 - 0.05 * cos(q.y * 9.0);
        d = -arch * min(gW, gH) * 0.85;
        vec2 l = lace(p * 1.25 + vec2(0.0, 0.4), gLaceA + vec3(0.02, 0.05, 0.03), 0.25, folds);
        gHue = 0.12 * l.y;
        d = max(d, min(l.x / 1.25 - gStrut * 0.7, -d - 0.085));
        return d;
    }
    if (k == 1) {
        // An agave, near and to the left, its leaves a fan of mirrors.
        vec2 q = p - vec2(-0.86 * gW, base - 0.42);
        q = rot2(-0.20 - 0.05 * gSway) * q;
        d = tree(q, 0.46, 0.085, 1.0, 0.62 + 0.06 * sin(gClock * 0.5), 0.74, 6);
        float bank = p.y - base + 0.40 + 0.10 * sin(p.x * 2.6 + 0.4) + 0.03 * sin(p.x * 11.0);
        // Its roots are lace, the river shows through them.
        vec2 l = lace(p * 1.1 + vec2(0.3, 0.1), gLaceA.yxz * vec3(0.8, 1.2, 1.1), 0.15, folds);
        bank = max(bank, min(l.x / 1.1 - gStrut * 0.9, -bank - 0.10));
        d = min(d, bank);
        gHue = 0.5 * length(q);
        return d;
    }
    if (k == 2) {
        // A candelabra on the right: right-angled arms that carry smaller ones.
        vec2 q = p - vec2(0.80 * gW, base - 0.32);
        q = rot2(0.06 + 0.04 * gSway) * q;
        d = tree(q, 0.62, 0.060, 0.0, 0.98 + 0.22 * sin(gClock * 0.23), 0.60, 6);
        d = min(d, p.y - base + 0.26 + 0.09 * cos(p.x * 2.1 + 0.8));
        gHue = 0.4 * q.y;
        return d;
    }
    if (k == 3) {
        // The river's ribbon: the song's own waveform laid along a wave, thicker down its length, scalloped by folds.
        float x = p.x + 0.10 * gW;
        float ph = 4.2 * x - gClock * 0.9 - gSwim;
        float along = clamp(0.5 + 0.5 * p.x / gW, 0.0, 1.0);
        float y = base + 0.02 + 0.13 * sin(ph) + 0.03 * sin(2.0 * ph + 1.0) + 0.07 * sndWave(along) * uSoundDrive;
        float slope = 0.546 * cos(ph);
        float dy = (p.y - y) / sqrt(1.0 + slope * slope);
        float r = 0.030 + 0.045 * along;
        float saw = abs(fract(ph * 1.6) - 0.5);
        float teeth = 0.075 * abs(saw - 0.25 + 0.5 * abs(fract(ph * 4.8) - 0.5));
        d = (abs(dy) - r - teeth) * 0.8;
        gQ = vec2(ph / 4.2, dy);
        gHue = 0.7 * along;
        return d;
    }
    if (k == 4) {
        // The river's near waves, crests curling in two sizes.
        float x = p.x * 3.1 + gClock * 0.25;
        d = p.y - base - 0.05 - 0.055 * abs(sin(x)) - 0.03 * abs(sin(2.3 * x + 1.0 - gClock * 0.3));
        gHue = 0.3 * p.y;
        return d * 0.85;
    }
    if (k == 5) {
        // The stepped town: towers whose roofs are towers (a Cantor stair), twelve windows, one to a note.
        float x = p.x / gW * 3.0 + 0.2;
        float c = floor(x);
        float u = 1.0 - 2.0 * abs(fract(x) - 0.5);
        float tall = 0.16 + 0.20 * terraRand(c + 40.0, 3.0);
        float step3 = floor(u * 4.0) / 4.0 + 0.25 * floor(fract(u * 4.0) * 3.0) / 3.0;
        d = max(p.y - base - 0.10 - tall * (0.35 + 0.65 * step3), -0.4);
        vec2 w = vec2(p.x / gW * 6.0, (p.y - base - 0.17) * 5.0);
        float n = floor(w.x) + 6.0;
        if (n >= 0.0 && n < 12.0) {
            float note = clamp(sndChroma(n) * uSoundDrive, 0.0, 1.0);
            vec2 q = vec2((fract(w.x) - 0.5) * gW / 6.0, (w.y) * 0.2 - 0.02);
            float arch = 0.75 * (abs(q.x) + 0.7 * abs(q.y - 0.01) - 0.040 - 0.026 * note);
            d = max(d, -arch);
            gLit = note * smoothstep(0.10, 0.0, arch);
        }
        gHue = 0.25 * c;
        return d * 0.8;
    }
    if (k == 6) {
        float band = sndSpectrum(0.10 + 0.35 * m.x / gW);
        d = p.y - base - 0.24 - 0.10 * cos(p.x * 1.9 + 0.7) - 0.10 * band - 0.03 * sin(p.x * 7.0);
        gHue = 0.6 * p.y;
        return d * 0.8;
    }
    if (k <= MB_FLOWER + 4) {
        // The mountain and the flower are the same five sheets, each somewhere between a ledge and a rosette.
        int j = k - MB_FLOWER;
        float fj = float(j);
        float late = clamp(gWake * 1.6 - 0.15 * fj, 0.0, 1.0);
        late = late * late * (3.0 - 2.0 * late);
        float top = base + gH * (0.42 + 0.155 * fj);
        float rock = tier(p + vec2(gSlide * ((j & 1) == 0 ? 1.0 : -1.0), 0.4 * abs(gSlide) * fj * 0.2), gW * (0.86 - 0.115 * fj), top);
        float s;
        float unit = min(gW, 1.35);
        // Five rosettes, small before large, turning against one another; each shows another of the four figures,
        // and all of them pass on to their next one together.
        float reach = (0.40 + 0.235 * fj + 0.02 * fj * fj) * mix(0.62, 1.0, gSpread) * (gH > 1.6 ? 1.0 : 0.85);
        reach *= 1.0 + 0.16 * sndSpectrum(0.08 + 0.18 * fj);
        float way = (j & 1) == 0 ? 1.0 : -1.0;
        float n = j == 0 ? 6.0 : (j == 1 ? 9.0 : (j == 2 ? 7.0 : (j == 3 ? 12.0 : 10.0)));
        float turn = way * (0.10 * gClock + gTick * TERRA_TAU / n * 0.5) + 0.05 * gSway * fj;
        vec2 q = rot2(turn) * h / (unit * reach);
        float at = gFig + 1.0 * fj;
        int w = int(floor(at)) & 3;
        float f = smoothstep(0.0, 1.0, at - floor(at));
        s = 0.0;
        for (int i = 0; i < 2; i++) {
            float part = i == 0 ? 1.0 - f : f;
            if (part > 0.002) s += part * figure((w + i) & 3, q, n, fj, fine ? min(gFolds, 4) : 2);
        }
        s = (s - 0.10 * f * (1.0 - f)) * reach;
        gQ = fold(q, n, 0.0);
        gHue = 0.55 * length(q);
        float hue = gHue;
        vec2 qq = gQ;
        d = mix(rock, s * unit, late);
        // Half way, the one leaks into the other instead of both fading.
        d -= 0.10 * late * (1.0 - late);
        gHue = mix(p.y * 0.9, hue + 0.13 * fj, late);
        gQ = mix(p, late > 0.5 ? qq : h, late);
        if (gPierce > 0.0) {
            // Fractal: the plates themselves become lace, and what is behind shows through.
            vec2 l = lace(p * 1.05 + 0.45 * fj, gLaceA, 0.12, folds);
            d = max(d, min(l.x / 1.05 - 0.45 * gStrut - 0.16 * (1.0 - gPierce), -d - 0.055));
        }
        // It stands behind the hills, whichever it is.
        return max(d, base - 0.1 - p.y);
    }
    if (k == 12) {
        // Three snowflakes hang in the sky, no two of a kind, and the bolt.
        vec2 q = p - vec2(-0.66 * gW, 0.60 * gH + 0.03 * sin(gClock * 0.5));
        d = flake(rot2(0.21 * gClock) * q, 4.0, 0.115, 0.5235988 + 0.2 * sin(gClock * 0.4), 4);
        q = p - vec2(0.70 * gW, 0.50 * gH - 0.04 * sin(gClock * 0.4));
        d = min(d, flake(rot2(-0.17 * gClock) * q, 3.0, 0.105, 0.5235988, 4));
        q = p - vec2(0.36 * gW, 0.80 * gH + 0.03 * sin(gClock * 0.3 + 2.0));
        d = min(d, flake(rot2(0.13 * gClock) * q, 5.0, 0.075, 0.42, 3));
        gQ = p * 2.0;
        float side = SND_SNARE_TOGGLE > 0.5 ? 1.0 : -1.0;
        float y = p.y / gH;
        float zig = 0.52 * gW * side + 0.17 * (abs(fract(y * 2.6 + 0.2) * 2.0 - 1.0) - 0.5) * (1.0 + 0.5 * side) + 0.05 * (abs(fract(y * 7.1) * 2.0 - 1.0) - 0.5);
        float bolt = max((abs(p.x - zig) - 0.055 * smoothstep(-0.45, 0.6, y) - 0.008) * 0.6, -(y + 0.40));
        bolt = max(bolt, (0.92 - 1.4 * gBolt) - y);
        if (bolt < d) {
            d = bolt;
            gLit = 1.0;
        }
        return d;
    }
    if (k == 13) {
        // Far country: a needle, a natural arch, a long table, each only once.
        float x = p.x / gW;
        d = p.y - base - 0.36 - 0.05 * sin(p.x * 3.0);
        d = min(d, tier(p - vec2(-0.74 * gW, 0.0), 0.075, base + 1.28));
        d = min(d, tier(p - vec2(-0.52 * gW, 0.0), 0.040, base + 0.98));
        vec2 q = p - vec2(0.74 * gW, base + 0.35);
        float a = max(length(q * vec2(1.0, 0.72)) - 0.40, 0.20 - length((q - vec2(0.03, 0.0)) * vec2(1.0, 0.60)));
        d = min(d, a);
        gHue = p.y;
        return d * 0.85;
    }
    if (k < MB_ROSE + 2) {
        // The rose windows: the same lace, folded in a ring and not in a strip.
        bool small = k == MB_ROSE;
        h /= 1.0 + gRise;
        float r = length(h);
        float size = small ? 0.80 * min(gW, 1.4) : 1.32 * min(gW, 1.5);
        float n = small ? 10.0 : 7.0;
        vec2 q = fold(h, n, (small ? gTick : -gTick) * TERRA_TAU / n + 0.05 * gClock * (small ? 1.0 : -0.6));
        float f = small ? 1.55 : 1.0;
        vec2 l = lace(q * f + vec2(small ? 0.0 : 0.22 + 0.16 * sin(gClock * 0.05), 0.0), gLaceA, 0.0, folds);
        float scallop = 0.045 * cos(atan(q.y, q.x) * n * 2.0);
        float disc = r - size * (1.0 + scallop) - 0.05 * sndSpectrum(small ? 0.2 : 0.5);
        d = max(disc, l.x / f - gStrut * (small ? 0.36 : 0.40) - 0.3 * gPinch);
        d = min(d, abs(disc + 0.03) - 0.022);
        gHue = 0.22 * l.y + r * 0.7 - 0.06 * gClock;
        gQ = q;
        return d * (1.0 + gRise);
    }
    // The last sheet: cloud banks torn round the light.
    float r = length(h * vec2(1.0, 0.8));
    float a = atan(h.y, h.x);
    d = 1.12 * min(gW, 1.5) + 0.12 * sin(a * 5.0 + gClock * 0.1) + 0.07 * sin(a * 11.0 - gClock * 0.13) - r;
    gHue = 0.3 * r;
    gQ = fold(h, 12.0, 0.03 * gClock);
    return d;
}

/** A paper's colour: a deep gouache wheel with the user's palette in it. */
vec3 stock(float t) {
    // Eight stocks round a wheel that goes through ink, plum and vermilion to turquoise and never through acid green.
    const vec3 S[8] = vec3[8](vec3(0.09, 0.07, 0.34), vec3(0.42, 0.07, 0.48), vec3(0.88, 0.12, 0.42), vec3(0.96, 0.33, 0.13),
                              vec3(0.99, 0.70, 0.20), vec3(0.98, 0.84, 0.66), vec3(0.10, 0.70, 0.68), vec3(0.05, 0.32, 0.62));
    float x = fract(t) * 8.0;
    int i = int(x);
    float f = x - float(i);
    return mix(mix(S[i & 7], S[(i + 1) & 7], f * f * (3.0 - 2.0 * f)), terraPal(t), 0.26);
}

void main() {
    vec2 uv = view();
    terraSetup();
    gClock = terraTime();
    float energy = min(terraEnergy(), 1.6);
    float drive = clamp(uSoundDrive, 0.0, 1.5) * energy;
    float kPulse = terraKnobN(0);
    float kLace = terraKnobN(1);
    float kWind = terraKnobN(2);
    float kGlow = terraKnobN(3);
    float kBloom = terraKnobN(4);
    float kDeep = terraKnobN(5);
    float thump = kPulse * kPulse * 4.0;      // 0, 1 at rest, 4
    float kick = clamp(SND_KICK_ENV * drive, 0.0, 1.2);
    float snare = clamp(SND_SNARE_ENV * drive, 0.0, 1.0);
    float hat = clamp(SND_HAT_ENV * drive, 0.0, 1.0);
    float bass = clamp(SND_BASS_PRESENCE * drive, 0.0, 1.2);
    float mid = clamp(SND_MID_PRESENCE * drive, 0.0, 1.2);

    // ---- where the song is ----
    float state = floor(SND_SECTION_STATE + 0.5);
    float into = SND_SECTION_BARS + SND_BAR_PHASE;
    // Bars, each eased in over its first part: the tracker may correct the phase later in a bar and must not be seen to.
    float turnIn = smoothstep(0.0, 0.42, SND_BAR_PHASE);
    float bars = mod(SND_BAR_COUNT, 256.0) + turnIn;
    // The build's own bars. Each is a new stage; past eight they go back down, so a long build never stands still.
    float climb = state == 2.0 ? SND_SECTION_BARS + turnIn : 0.0;
    float stage = 8.0 - abs(mod(climb, 16.0) - 8.0);
    float shut = 0.35 * smoothstep(0.2, 0.77, gSong.build) + (state == 2.0 ? 0.62 * (1.0 - exp(-0.9 * climb)) : 0.0);
    if (state == 3.0) shut = 1.0 - smoothstep(0.0, 0.3, into);
    float dawn = smoothstep(1.0, 2.0, stage);       // second bar: the rose windows rise
    float thread = smoothstep(2.0, 3.0, stage);     // third: the mountain is cut to lace
    float ghost = smoothstep(3.0, 4.0, stage);      // fourth: the flower stands up in it, still half shut
    float drop = state == 3.0 ? smoothstep(0.0, 0.8, into) : (state == 4.0 ? 1.0 - gSong.calm : 0.0);
    float ring = state == 3.0 ? exp(-2.0 * into) * sin(into * 8.0) : 0.0;

    vec2 ratio = vec2(max(uSceneView.x, 0.2), 1.0);
    float unit = max(1.15 / ratio.x, 1.42);
    gW = unit * ratio.x;
    gH = unit;
    // The mountain dreams: in a verse it half wakes and settles again, over some twenty seconds.
    float dream = 0.82 + 0.26 * sin(gClock * 0.29 + 3.23);
    float wake = mix(dream, 1.0, drop) * (1.0 - smoothstep(0.0, 0.8, shut)) + 0.95 * ghost + (kBloom - 0.5) * 2.0 * (1.0 - 0.7 * shut);
    gWake = clamp(max(wake, uSpawn), 0.0, 1.0);
    gSpread = clamp(0.38 + 0.2 * bass + 0.62 * drop + 0.4 * ring + 0.10 * kick * thump + 0.9 * (kBloom - 0.5) + 0.5 * uSpawn - 0.25 * ghost + 0.10 * max(stage - 4.0, 0.0), 0.0, 1.25);
    gFig = mod(SND_PHRASE_INDEX, 64.0) + smoothstep(0.0, 0.25, SND_PHRASE_PHASE) + climb;
    gBolt = smoothstep(0.05, 0.75, snare);
    gPinch = 0.05 * snare;
    gSing = clamp(mid, 0.0, 1.0);
    gSwim = 0.7 * mid;
    gTick = 0.5 * (floor(SND_BEAT_COUNT) + smoothstep(0.0, 0.4, SND_BEAT_PHASE));
    gTick = mod(gTick, 64.0);
    gRise = 0.42 * dawn * (1.0 + 0.10 * (stage - 2.0));
    gSway = (0.4 + 1.6 * kWind) * sin(gClock * 0.7) + 0.5 * kick * thump;
    gSlide = 0.16 * shut * sin(1.5707963 * (floor(gSong.beats) + smoothstep(0.0, 0.6, fract(gSong.beats)))) * gW;
    gPierce = max(clamp(uFractal, 0.0, 1.0) * (1.0 - shut), 0.9 * thread * (1.0 - 0.6 * ghost));
    float more = 0.5 * uFractal + 0.35 * clamp(uMorph, 0.0, 1.0);
    gOpen = clamp(smoothstep(0.0, 0.35, kLace + more), 0.0, 1.0);
    // Little detail is wide struts that close the holes; much is thread.
    gStrut = mix(0.16, 0.026, sqrt(clamp(2.0 * kLace, 0.0, 1.0))) * mix(1.0, 0.55, clamp(2.0 * kLace - 1.0 + more, 0.0, 1.0));
    gStrut += 0.14 * shut * (1.0 - thread);
    gFolds = kLace + more > 0.62 && uSteps > 60.0 ? 5 : (uSteps < 60.0 ? 3 : 4);
    float ph = SND_PHRASE_INDEX + smoothstep(0.0, 0.35, SND_PHRASE_PHASE) + gClock * 0.02;
    gLaceA = vec3(0.17 + 0.08 * sin(ph * 1.7), 0.28 + 0.12 * sin(ph * 1.1 + 0.6), 0.22 + 0.04 * sin(ph * 2.3 + 1.0));

    // ---- the box ----
    float gap = mix(0.02, 0.26, smoothstep(0.0, 1.0, kDeep) * 1.0) * (kDeep > 0.5 ? 1.0 + 1.6 * (kDeep - 0.5) : 1.0);
    float open = (0.85 + 0.35 * bass + 0.45 * drop + 0.5 * ring) * (1.0 - 0.62 * shut);
    float eye = 2.6;
    vec2 lean = vec2(0.34 * sin(gClock * 0.17) + 0.10 * uCamPos.x, 0.20 * sin(gClock * 0.13 + 1.0) + 0.10 * uCamPos.y);
    lean += 0.35 * uCamBasis[2].xy;
    float dolly = (0.42 * drop + 0.25 * uCamDolly) * smoothstep(0.0, 0.5, kDeep);
    float pulseAt = mix(-3.0, float(MB_SHEETS), clamp(SND_KICK_ENV, 0.0, 1.0));
    float wave = 0.010 * kWind + 0.105 * smoothstep(0.5, 1.0, kWind) + 0.035 * uWarp + 0.05 * uTurbulence;
    float wring = 1.8 * smoothstep(0.5, 1.0, kWind) * sin(gClock * 0.21 + 0.8) + 0.8 * uTwist;
    float pix = unit / (0.5 * uResolution.y);
    // ---- the camera: pans, cranes, rolls and closes in, a little with the clock and a step with every bar ----
    float zoom = 1.0 + 0.13 * sin(gClock * 0.47) + 0.13 * sin(1.5707963 * bars);
    zoom *= exp(-0.075 * stage);
    float roll = 0.07 * sin(gClock * 0.37) + 0.085 * sin(0.7853982 * bars * 3.0 + 0.6);
    pix *= zoom;
    vec2 P = rot2(roll) * (uv * unit) * zoom;
    P += vec2(0.20 * gW * sin(0.7853982 * bars + 0.8), 0.10 * gH * sin(1.1780972 * bars)) * (1.0 - 0.45 * drop);

    float hue0 = 0.10 * (SND_PHRASE_INDEX + smoothstep(0.0, 0.3, SND_PHRASE_PHASE)) + 0.012 * gClock + 0.105 * climb;
    vec3 lamp = mix(vec3(1.0, 0.80, 0.50), terraPal(0.08), 0.25);
    float neon = smoothstep(0.35, 1.0, kGlow);
    float pale = smoothstep(0.5, 0.0, kGlow);
    float night = smoothstep(0.5, 1.0, kGlow);
    float sheen = 0.25 + 0.75 * hat;

    vec3 col = vec3(0.0);
    float left = 1.0;
    int shades = uSteps < 60.0 ? 2 : 3;
    for (int k = 0; k < MB_SHEETS; k++) {
        if (left < 0.012) break;
        float fk = float(k);
        float z = fk * gap * open;
        float rest = fk * 0.14;
        // The kick's push, and the two layers' own.
        float away = fk - pulseAt;
        float jump = thump * kick * (0.42 * exp(-0.22 * away * away) + 0.05) * (1.0 - 0.7 * shut);
        jump += k == 0 ? 0.5 * uFrontLayer : (k >= MB_ROSE ? 0.5 * uBackLayer : 0.0);
        // Held about the flower's own sheet, whatever the depth.
        float s0 = (eye + z - jump) / (eye + rest) * mix(1.0, (eye + 1.26) / (eye + 9.0 * gap * open), 0.75 - 0.45 * shut);
        // The dolly passes the near sheets first.
        s0 *= 1.0 - dolly * exp(-0.22 * fk);
        vec2 p = P * s0 + lean * (z - 1.1) * 0.55;
        float turn = wring * (fk - 8.0) * 0.045 * exp(-0.25 * dot(p, p));
        p = rot2(turn) * p;
        p += wave * vec2(sin(p.y * 3.1 + gClock * 1.1 + fk), sin(p.x * 2.7 - gClock * 0.9 + 1.7 * fk));
        float px = pix * s0;
        // One loop reads everything of this sheet: the paper, its cut edge, and the shadows from in front.
        float thick = 0.055 * (0.25 + open) * (0.3 + 1.4 * kDeep);
        vec2 deeper = P * thick * 0.42 + lean * thick * 0.55;
        float cov = 0.0;
        float wall = 0.0;
        float lit = 1.0;
        float d = 0.0;
        vec2 q = p;
        float hue = 0.0;
        float own = 0.0;
        for (int j = 0; j < 2 + shades; j++) {
            if (j == 0) {
                d = sheetAt(p, k, true);
                cov = 1.0 - smoothstep(-0.7, 0.7, d / px);
                q = gQ;
                hue = gHue;
                own = gLit;
            } else if (j == 1) {
                if (cov > 0.99 || d > 1.5 * length(deeper) + px) continue;
                float d2 = sheetAt(p + deeper, k, true);
                wall = (1.0 - smoothstep(-0.7, 0.7, d2 / px)) * (1.0 - cov);
            } else {
                if (cov + wall < 0.004) break;
                int up = k - (j - 1);
                if (up < 0) break;
                float far = float(j - 1);
                float h = far * gap * open + 0.02;
                float ds = sheetAt(p + vec2(-0.30, 0.42) * h, up, false);
                float soft = 0.012 + 0.20 * h;
                lit *= 1.0 - (0.85 - 0.12 * far) * (1.0 - smoothstep(-soft, soft, ds));
            }
        }
        float all = min(cov + wall, 1.0);
        if (all < 0.004) continue;

        // ---- the paper ----
        float t = hue0 + 0.085 * fk + 0.42 * hue;
        vec3 paper = stock(t);
        vec3 over = stock(t + 0.38);
        bool rose = k >= MB_ROSE && k < MB_ROSE + 2;
        // Night papers in front, so the scene behind them is a lit stage.
        float dusk = k < 3 ? 0.30 + 0.12 * fk : (k == 4 || k == 5 ? 0.62 : 1.0);
        // ---- the print: the lace again, fine, as ink; and raked lines at even distances from the cut ----
        float ink = 0.0;
        float vein = 0.0;
        float seam = 0.0;
        if (!rose && gOpen > 0.0) {
            float f = k == 3 ? 7.0 : (k >= MB_FLOWER && k < 12 ? mix(4.3, 2.4, gWake) : 3.2);
            vec2 l = lace(q * f * (1.0 + 0.9 * clamp(uMorph, 0.0, 1.0)) + 0.37 * fk, gLaceA + vec3(0.03 * sin(fk * 2.0), 0.05 * sin(fk * 3.0), 0.05 * cos(fk)), 0.25 * fract(0.5 * fk), min(gFolds, 4));
            float w = 0.030 + 0.05 * gStrut;
            float pf = px * f * (1.0 + 0.9 * clamp(uMorph, 0.0, 1.0));
            vein = (1.0 - smoothstep(w - pf, w + pf, l.x)) * smoothstep(0.35, 0.05, pf);
            seam = (1.0 - smoothstep(0.012, 0.012 + 1.5 * pf, l.x)) * smoothstep(0.35, 0.05, pf);
            // Where the folds crowd to a hub neither ink nor line may close up into a dark round.
            ink = clamp(0.30 * l.y, 0.0, 0.55) * smoothstep(4.5, 2.5, l.y) * gOpen;
            vein *= smoothstep(3.6, 1.8, l.y);
        }
        float rake = 0.5 + 0.5 * cos(d * (rose ? 190.0 : 95.0) + 1.6 * gClock);
        rake = mix(0.5, rake, smoothstep(0.045, 0.012, px)) * smoothstep(-0.30, -0.06, d) * step(d, rose ? -0.004 : -0.035);
        vec3 face = mix(paper, over, 0.75 * ink);
        face = mix(face, over * 0.55, 0.45 * vein * gOpen);
        face = mix(face, over, 0.35 * rake);
        face = mix(face, vec3(0.93, 0.88, 0.80) * (0.55 + 0.6 * dot(face, vec3(0.33))), 0.55 * pale);
        face *= dusk * (0.95 + 0.09 * terraNoise(p * 41.0) * smoothstep(0.03, 0.008, px));
        // Foil along the cut.
        float foil = 1.0 - smoothstep(0.006, 0.006 + 1.6 * px, abs(d + 0.020));
        vec3 gold = mix(vec3(0.80, 0.54, 0.20), vec3(1.0, 0.94, 0.74), sheen * (0.6 + 0.4 * sin(p.x * 9.0 + p.y * 14.0 + gClock)));
        face = mix(face, gold * mix(0.65, 1.0, dusk), foil * (rose ? 0.35 : 0.85));

        // ---- the light: a cool lamp before the box, the warm one behind it ----
        vec3 shadow = mix(vec3(0.20, 0.13, 0.40), vec3(0.42, 0.28, 0.46), pale);
        vec3 c = face * mix(shadow, vec3(1.08, 1.03, 0.98), lit) * mix(1.0, 0.62, neon) * (1.0 - 0.62 * night);
        float back = fk / float(MB_SHEETS - 1);
        vec3 halo = stock(t + 0.12) * 0.6 + lamp * 0.5;
        float seep = exp(d * mix(9.0, 4.5, neon));
        c += halo * face * seep * (0.20 + 0.6 * back) * (rose ? 0.25 : 1.0) * (0.55 + 1.7 * neon);
        c += halo * exp(d * 42.0) * (0.10 + 0.35 * neon + 1.1 * night + 0.8 * shut * (1.0 - 0.6 * thread) * (0.5 + 0.5 * kick)) * (1.0 - 0.3 * lit);
        // Through the rose windows the lamp shows the paper's own colour.
        if (rose) c = mix(c, face * (0.80 + 0.45 * lamp), 0.45 + 0.4 * neon) * (0.78 + 0.22 * lit);
        // Pressed flat, the box leaks its light along every cut that has closed.
        c += halo * seam * shut * (0.10 + 0.055 * stage + 0.4 * kick + 0.2 * bass) * (k == 0 ? 0.8 : 0.35);
        c += lamp * own * (k == 12 ? 0.75 : 0.9);
        vec3 cut = mix(paper, vec3(1.0, 0.96, 0.90), 0.55) * mix(0.55, 1.0, back) * (0.55 + 0.45 * lit) * mix(0.6, 1.0, dusk) + halo * (0.35 * back + 0.5 * night);
        c = mix(c, cut, wall / all) * (1.0 - 0.24 * thread);
        col += c * all * left;
        left *= 1.0 - all;
    }
    if (left > 0.0) {
        // The tissue at the back with the lamp behind it.
        vec2 h = P - vec2(0.0, 0.10 * gH);
        float r = length(h);
        vec3 glow = mix(stock(hue0 + 0.55), lamp * 1.15, exp(-0.9 * r * r)) * (0.80 + 0.22 * kick + 0.15 * bass) * mix(0.85, 1.15, neon) * (1.0 - 0.45 * night);
        float fibre = terraNoise(P * vec2(7.0, 31.0)) * 0.5 + terraNoise(P * vec2(29.0, 9.0)) * 0.5;
        col += left * glow * (0.86 + 0.25 * fibre) * mix(1.0, 0.75, shut);
    }

    // Life: a paper lantern let go in front of the stage.
    if (uLife > 0.0) {
        for (int b = 0; b < 3; b++) {
            if (!growBorn(b)) continue;
            float size = 0.24 * growBirthScale(uBirths[2 * b], uBirths[2 * b + 1]);
            vec2 q = P - uBirths[2 * b].xy * vec2(gW, gH) * 0.5 - vec2(0.0, 0.1 * sin(gClock + float(b)));
            float d = (length(q * vec2(1.0, 0.8)) - size);
            float a = 1.0 - smoothstep(-pix, pix, d);
            float rib = 0.75 + 0.25 * cos(q.x / max(size, 0.01) * 14.0);
            col = mix(col, (stock(hue0 + 0.3 * float(b)) * 0.5 + lamp * exp(-dot(q, q) / max(size * size, 1e-4) * 2.0)) * rib, a);
        }
    }

    col *= 0.93 + 0.09 * clamp(SND_INTENSITY * uSoundDrive, 0.0, 1.5);
    col *= 0.88 + 0.12 * (1.0 - smoothstep(0.7, 2.2, length(uv)));
    // grade() lifts by Energy; the paper keeps its colour under it.
    col *= pow(max(uIntensity, 1.0), -0.75);
    fragColor = vec4(grade(col), 1.0);
}
