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

// Outrun Drive: the road to the sunset, folded out of paper. Shape: the paper-folding (Heighway) curve, over a Miura fold.
//
// The land is one printed sheet in a Miura fold with smaller folds in its folds; a paper cube tumbles ahead down a
// paper road stitched up the middle with the waveform; and in the sky over a pleated sun hangs one long strip of paper that is folding itself.
//
// ONE SHEET OF MARBLED PAPER lies over all of it, inks combed in swirls that never stop running: the sky's strips, the
// mountains, the road are cut from it, and the pattern runs on from one to the next.
//
// THE FRACTAL IS FOLDING. Take a strip, fold it in half, and in half again, and again, and open every crease to a
// right angle: that is the folding curve, and here you can watch it done. Each round of creases has an angle of its
// own that glides, so the strip goes from a straight ribbon to a meander to a coiled thicket and back, never cut. The
// mountains are folded the same way, a pleat in a pleat in a pleat, and so are two of the scenes along the road.
//
// THE BOOK CLOSES AND OPENS, a stage to each bar of a build: the land's two pages rise on their hinges; the strip
// takes another fold; the far road curls up off the table; it rolls on over, and the day's papers turn; the last
// folds go in and the sky is a slit. On the drop the book is thrown open: the pages slap flat and ring, a tunnel of
// cut-paper scenes springs up across the road, the day turns to a night edition in navy and gold, and the cube comes
// apart along its diagonals into a star of two tetrahedra that rises and flies.
//
// HOW. The folds are a height over a page, made of straight ramps, so the facets are flat and the crease lines fall
// out of the same numbers that make them. Each half is measured in its page's own frame, turned about the hinge, on a
// table that bends along the road. The cube and the star are two solids of flat faces, mixed. The scenes are planes
// across the road with a silhouette each, six drawings. The strip is walked crease by crease: which way the k-th
// crease turns is one bit of k. Everything is a function of the uniforms and the position; every length along the
// road divides 1024, so the rig's wrap is unseen.
//
// ---- audio ------------------------------------------------------------------
//
//   spectrum     the mountains: each pleat out from the road is a band, low notes by the road
//   kick         a fold runs away down the road through the land; the cube leaps
//   snare        the chevrons of the fold reverse, every zig a zag
//   hats         the star's points work, confetti turns over
//   chroma       twelve lengths of the strip, and the leaves of the sun's fan: each lights as its note sounds
//   beat         the strip's creases work; the cube tumbles a quarter turn
//   bass         the drive leans the pages in and out
//   bar          the eye takes another place: low by the road, out to the side, high over the road
//   build        the book closes, a stage to a bar (above)
//   drop         the book opens, the scenes pop up, night falls, the star flies, confetti
//   section      another set of papers
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Page slap     how hard the beat runs through the paper: from still to folds that leap and a cube that jumps
//   TEXTURE  Fold in fold  from big plain sheets to pleats in pleats and fine print
//   FLOW     Winding road  from dead straight to swinging from side to side
//   TONE     Paper stock   from pale tissue in daylight to deep foil that shimmers
//   BUILD    Pop up        from a flat map to towering mountains, scenes and strip
//   SPACE    World curl    from a little round world that drops away to a road that rolls up over your head
//
// Speed runs the clocks (the rig drives). Complexity (Morph) turns the Miura fold to a diamond one and tightens the
// strip, Warp winds the road and curls it, Turbulence crumples the sheet, Intensity the light. Life is lib_grow's
// births over the picture.
//
// Written from scratch: the fold is the standard zigzag-times-pleat height of a Miura-ori and the strip the standard
// paper-folding sequence; no code was taken.

#define PD_TAU 6.2831853
#define PD_RATE(k) (PD_TAU * float(k) / 7100.0)
#define PD_STEPS 90
#define PD_FAR 74.0
#define PD_ROAD 1.5
#define PD_PLEAT 2.4
#define PD_ZIG 8.0
#define PD_SCENE 16.0
#define PD_SCENES 5

float gPage;     // the pages' lean, radians: up is closing
vec2 gPageCS;
float gZig;      // how far the chevrons lean, and which way
float gDiamond;
float gHigh;     // the mountains' height
float gWind;
float gCrumple;
float gTallest;  // no fold stands higher
float gFoldAt;   // the kick's fold: how far down the road, and how strong
float gFoldAmp;
float gPop;      // how far the scenes stand
float gNight;
float gFly;      // 0 a cube .. 1 a star
float gFlap;
float gSet;      // which papers
float gPrint;
float gSunOpen;
float gEyeZ;
vec3 gToy;
float gBank;
float gTumble;   // the cube's quarter turn
vec4 gBands;     // eight bands of the spectrum, for the pleats
vec4 gBands2;
vec3 gPaper[6];
float gBend;     // the table's bend along the road: up, or down
float gFine;     // folds in the folds
float gFoil;
float gMirror;   // the marbling: how far mirrored, how hard combed, how far run
float gStir;
mat2 gLaid;      // how the comb is laid to the sheet
float gComb;     // how fine the inks are combed
vec2 gWave;     // the kick in it: how far out, how strong
float gTide;
vec2 gUv;
float gThrob;    // the beat in the sun and the scenes
int gFolds;      // the strip: rounds of folding, and the angles of the coarse, the next to last and the last
vec3 gCrease;
vec2 gStart;     // where the strip starts, and the way it sets out
vec2 gWay;
float gSeg;      // one straight piece of it
float gHangs;    // how high it hangs in view
float gBeast;    // its size

mat2 turn(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, -s, s, c);
}

float hash1(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

float hash2(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

/** 0 at whole numbers, 1 half way: one pleat. */
float pleat(float x) {
    return 1.0 - abs(2.0 * fract(x) - 1.0);
}

float sway(float z) {
    return gWind * (sin(z * PD_TAU / 128.0) + 0.35 * sin(z * PD_TAU / 64.0 + 1.0));
}

/** How high the table stands at z. */
float table(float z) {
    float a = max(z - gEyeZ - 4.0, 0.0);
    return gBend * a * a;
}

/** The pleat a page point lies in: x the way across it (its whole part names the pleat), y the zigzag's place. */
vec2 foldAt(vec2 q) {
    float zig = pleat(q.y / PD_ZIG);
    return vec2(q.x / PD_PLEAT + gZig * (zig - 0.5) - 0.3, zig);
}

float bandOf(float i) {
    int k = int(clamp(i, 0.0, 7.0));
    return k < 4 ? gBands[k] : gBands2[k - 4];
}

/** The sheet's height over its page at q (x out from the hinge, y along the road). */
float land(vec2 q) {
    vec2 f = foldAt(q);
    float i = floor(f.x);
    if (i < 0.0) return 0.0;
    float t = pleat(f.x);
    // The diamond fold: a second pleat across the first, the lower of the two.
    t = mix(t, min(t, 0.25 + pleat(q.y / PD_ZIG + 0.5 * mod(i, 2.0))), gDiamond);
    float tall = gHigh * (0.45 + 0.42 * min(i, 5.0)) * (0.55 + 1.1 * bandOf(i));
    float away = (q.y - gEyeZ - gFoldAt) / 5.0;
    tall *= 1.0 + gFoldAmp * max(1.0 - abs(away), 0.0);
    // Folds in the folds: thirds of a pleat, and thirds of those, each flat to nothing on the great creases.
    float sub = pleat(3.0 * f.x) * (0.35 + 0.65 * pleat(3.0 * q.y / PD_ZIG));
    sub += 0.36 * clamp(gFine - 1.0, 0.0, 1.0) * pleat(9.0 * f.x) * (0.35 + 0.65 * pleat(9.0 * q.y / PD_ZIG));
    t = mix(t, t * 0.86 + (0.16 + 0.12 * max(gFine - 1.0, 0.0)) * sub, min(gFine, 1.0));
    // Crumpled: a small crease run slantwise over it all.
    return t * (tall + gCrumple * 1.3 * pleat((q.x + q.y * 0.5) / 2.0));
}

#define PD_CUBE 0.46

/** The star: two tetrahedra through each other, and a smaller pair the other way about on every point. */
float starShape(vec3 p) {
    float big = 0.40 + 0.22 * gFly;
    float d = 1e3;
    float s = 1.0;
    for (int i = 0; i < 3; i++) {
        float a = max(max(-p.x - p.y - p.z, p.x + p.y - p.z), max(p.y + p.z - p.x, p.x + p.z - p.y));
        float b = max(max(p.x + p.y + p.z, p.z - p.x - p.y), max(p.x - p.y - p.z, p.y - p.x - p.z));
        d = min(d, (min(a, b) * 0.57735 - big * 0.57735) / s);
        p = abs(p) - big * (1.0 + 0.25 * gFlap);
        p *= 2.4;
        s *= 2.4;
    }
    return d;
}

float flyer(vec3 p) {
    p -= gToy;
    float b = length(p) - 1.7;
    if (b > 0.4) return b;
    p.xy *= turn(gBank);
    p.yz *= turn(gTumble);
    vec3 a = abs(p);
    float cube = max(a.x, max(a.y, a.z)) - PD_CUBE;
    if (gFly < 0.01) return cube;
    // Out along its corners, not through a blur of both.
    float star = starShape(p);
    return gFly > 0.99 ? star : mix(cube, star, gFly) * 0.9;
}

/** Where a point lies on its page: x out from the hinge, y above it, z along; the road is x below 0. */
vec3 pageAt(vec3 p) {
    float a = abs(p.x - sway(p.z)) - PD_ROAD;
    return vec3(a * gPageCS.x + p.y * gPageCS.y, p.y * gPageCS.x - a * gPageCS.y, p.z);
}

float map(vec3 p) {
    float rise = table(p.z);
    float lean = 2.0 * abs(gBend) * max(p.z - gEyeZ - 4.0, 0.0);
    p.y -= rise;
    float a = abs(p.x - sway(p.z)) - PD_ROAD;
    vec2 q = vec2(a * gPageCS.x + p.y * gPageCS.y, p.y * gPageCS.x - a * gPageCS.y);
    float d = p.y;
    if (q.x > 0.0) {
        // Clear over the tallest fold there can be, the fold itself is not worth reading.
        float over = q.y - gTallest;
        d = over > 1.0 ? over : (q.y - land(vec2(q.x, p.z))) * mix(0.56, 0.42, min(0.6 * gFine, 1.0)) / (1.0 + 0.25 * max(gHigh - 1.0, 0.0) + 0.02 * gWind);
        if (a < 0.0) d = min(d, p.y);
    }
    return min(d, flyer(p)) / sqrt(1.0 + lean * lean);
}

vec3 paper(float i) {
    return gPaper[int(mod(i + 0.5, 6.0))];
}

/** One of four prints at p, 0..1; px its pixel, so far away it is an even tint. */
float print_(vec2 p, float kind, float px) {
    float v;
    float mean = 0.35;
    float w = 1.4 * px + 0.02;
    if (kind < 1.0) {
        // Waves of overlapping scales.
        p.y *= 2.0;
        float row = floor(p.y);
        float best = 1.0;
        for (int i = 0; i < 2; i++) {
            float y = p.y - row + float(i);
            float x = fract(p.x + 0.5 * mod(row - float(i), 2.0)) - 0.5;
            float r = length(vec2(x, 0.5 * y));
            if (r < 0.5) {
                best = r;
                break;
            }
        }
        v = smoothstep(0.25 - w * 3.0, 0.25 + w * 3.0, abs(fract(best * 6.0) - 0.5));
        mean = 0.5;
    } else if (kind < 2.0) {
        // Dots, set staggered.
        p.x += 0.5 * mod(floor(p.y), 2.0);
        v = 1.0 - smoothstep(0.24 - w, 0.24 + w, length(fract(p) - 0.5));
        mean = 0.18;
    } else if (kind < 3.0) {
        // Hemp leaf: a star of lines in every hexagon.
        const vec2 s = vec2(1.0, 1.7320508);
        vec2 a = mod(p, s) - 0.5 * s;
        vec2 b = mod(p - 0.5 * s, s) - 0.5 * s;
        vec2 c = dot(a, a) < dot(b, b) ? a : b;
        float an = abs(mod(atan(c.y, c.x) + PD_TAU / 12.0, PD_TAU / 6.0) - PD_TAU / 12.0);
        float r = length(c);
        vec2 g = r * vec2(cos(an), sin(an));
        // Middle to corner, middle to the heart of each triangle, and from that heart to the corner.
        float l = min(abs(g.x * 0.5 - g.y * 0.8660254), length(g - vec2(clamp(g.x, 0.0, 0.3333), 0.0)));
        vec2 h = g - vec2(0.3333, 0.0);
        l = min(l, length(h - vec2(0.5, 0.866) * clamp(dot(h, vec2(0.5, 0.866)), 0.0, 0.3333)));
        v = 1.0 - smoothstep(0.012, 0.012 + w, l);
        mean = 0.3;
    } else {
        v = smoothstep(0.25 - w, 0.25 + w, abs(fract(p.x * 1.5) - 0.5));
        mean = 0.5;
    }
    return mix(v, mean, smoothstep(0.10, 0.35, px));
}

/** Marbled paper: inks floated on water and combed, in flat bands with a drawn line between them; one sheet of it
 *  lies over the whole picture, sky and land and road. `off` slides a cut piece of it aside. */
vec4 marble(vec2 q, float off, float px) {
    // Mirrored about the middle, more or less as the music has it.
    q.x = mix(q.x, sqrt(q.x * q.x + 0.01), gMirror);
    float r = length(q);
    // The kick: one swelling that runs out through all of it.
    float on_ = (r - gWave.x) * 3.6;
    q *= 1.0 + gWave.y * on_ * exp(-on_ * on_) / max(r, 0.15);
    vec2 w = q * gComb * gLaid;
    for (int i = 0; i < 4; i++) {
        w += gStir * sin(w.yx * 1.45 + vec2(0.0, 2.1) * float(i) + vec2(1.0, -1.0) * gTide * (0.6 + 0.3 * float(i)));
    }
    // Rings that well up out of the middle, one inside another, under it all.
    float v = 0.34 * (w.x + 0.7 * w.y) + 0.50 * log2(r + 0.3) - 0.4 * gTide + off;
    float s = 4.0 * v;
    float i = floor(s);
    float f = s - i;
    float k = mod(i, 5.0);
    vec3 a = k < 0.5 ? gPaper[1] : (k < 1.5 ? mix(gPaper[0] * 1.5, gPaper[4], 0.25) : (k < 2.5 ? gPaper[4] : (k < 3.5 ? gPaper[2] : mix(gPaper[1], gPaper[5], 0.55))));
    // Finer bands inside each, and the line.
    a *= 0.84 + 0.22 * smoothstep(0.45, 0.55, abs(fract(3.0 * f) - 0.5) * 2.0);
    float line_ = 1.0 - smoothstep(0.02, 0.09, min(f, 1.0 - f));
    a = mix(a, gPaper[0] * 1.2, gNight * 0.55 * (1.0 - 0.6 * line_));
    return vec4(mix(a, mix(vec3(1.0, 0.98, 0.92), gPaper[2] * 1.3, gNight), 0.75 * line_), v);
}

/** The strip of paper in the sky, laid over c: walked from end to end, a piece to a step. */
vec3 strip(vec3 c, vec2 s, float px) {
    vec2 q = s - vec2(0.0, gHangs + 0.03 * sin(uTime * PD_RATE(500)));
    if (abs(q.x) > 0.95 * gBeast || abs(q.y) > 0.80 * gBeast) return c;
    int n = 1 << gFolds;
    vec2 at = gStart;
    vec2 way = gWay;
    vec2 c0 = vec2(cos(gCrease.x), sin(gCrease.x));
    vec2 c1 = vec2(cos(gCrease.y), sin(gCrease.y));
    vec2 c2 = vec2(cos(gCrease.z), sin(gCrease.z));
    float w = gSeg * 0.24;
    vec2 lit = vec2(-0.45, 0.89);
    float best = 1e3;
    float dark = 1e3;
    vec4 of = vec4(0.0);
    for (int i = 1; i <= 128; i++) {
        if (i > n) break;
        vec2 v = q - at;
        float h = clamp(dot(v, way), 0.0, gSeg);
        vec2 u = v - way * h;
        float d = dot(u, u);
        // Later pieces lie over earlier ones, but only just: the nearest wins.
        if (d < best) { best = d; of = vec4(float(i), dot(u, vec2(-way.y, way.x)), way); }
        u = v + vec2(0.022, 0.034) * gBeast;
        u -= way * clamp(dot(u, way), 0.0, gSeg);
        dark = min(dark, dot(u, u));
        at += way * gSeg;
        // The k-th crease: left or right is the bit over its lowest set one, which round it is, that lowest one.
        int low = i & -i;
        float hand = ((low << 1) & i) != 0 ? -1.0 : 1.0;
        vec2 r = low == 1 ? c2 : (low == 2 ? c1 : c0);
        r.y *= hand;
        way = vec2(way.x * r.x - way.y * r.y, way.x * r.y + way.y * r.x);
    }
    float d = sqrt(best);
    c *= 1.0 - 0.34 * (1.0 - smoothstep(0.0, w * 1.8, sqrt(dark)));
    float in_ = 1.0 - smoothstep(w - 0.5 * px, w + 0.5 * px, d);
    if (in_ <= 0.0) return c;
    float k = of.x / float(n);
    float note = sndChroma(floor(k * 11.99));
    vec3 a = mix(paper(1.0), paper(2.0), smoothstep(0.0, 0.5, k));
    a = mix(a, paper(4.0), smoothstep(0.45, 1.0, k));
    // Faces turn from the lamp by the way they lie; every other one shows the back of the sheet.
    float tilt = dot(of.zw, lit);
    a *= 0.80 + 0.26 * tilt;
    a = mix(a, gPaper[3], 0.30 * step(0.5, fract(of.x * 0.5)));
    float scale_ = print_(vec2(k * float(n) * 2.0, of.y / w * 1.5), 0.0, px / w);
    a = mix(a, a * 0.70, 0.55 * scale_);
    a = mix(a, vec3(1.0, 0.97, 0.88), 0.8 * smoothstep(w * 0.80, w * 0.92, d));
    a += (gPaper[2] + 0.2) * (0.75 * note * note + 0.25 * gNight);
    return mix(c, a, in_);
}

/** The sky: a sunburst of paper strips, the pleated sun, clouds hung on threads. */
vec3 sky(vec3 d, float px) {
    float x = d.x / max(d.z, 0.05);
    float y = d.y / max(d.z, 0.05);
    vec2 s = vec2(x, y - 0.20);
    float r = length(s);
    float a = r > 1e-4 ? atan(s.x, s.y) : 0.0;
    float ray = fract(a / PD_TAU * 24.0 + uTime * 71.0 / 7100.0);
    float aa = 24.0 / PD_TAU * px / max(r, 0.02);
    float on = smoothstep(0.0, aa, ray) * (1.0 - smoothstep(0.5, 0.5 + aa, ray));
    vec3 lo = mix(gPaper[5], gPaper[1], 0.30);
    vec3 c = mix(mix(gPaper[5], lo, 0.55 * on), mix(gPaper[0] * 0.75, gPaper[0] * 1.25, on), gNight);
    c = mix(c, mix(gPaper[4], c, 0.55), smoothstep(0.25, 1.3, y) * (1.0 - gNight));
    // The strips are cut from one marbled sheet, every other one slid along.
    c = mix(c, marble(gUv, 0.16 * on, px).rgb * mix(0.86, 1.04, on), 0.72);
    // Each strip lies on the last and throws a line of shadow.
    c *= 1.0 - 0.16 * (1.0 - smoothstep(0.0, 0.10, abs(ray - 0.5))) * step(0.5, ray);
    // The sun: a fan of 24 leaves shut to a sliver or spread to a full disc, two tones to a leaf, three rings deep.
    float R = 0.30 * (1.0 + 0.32 * gThrob);
    float open = PD_TAU * 0.5 * gSunOpen;
    if (r < 0.52 && abs(a) < open + 0.02) {
        float leaf = (a / open * 0.5 + 0.5) * 24.0;
        float i = floor(leaf);
        float f = fract(leaf);
        float note = sndChroma(mod(i, 12.0));
        float len = R * (0.92 + 0.42 * note * note) * (1.0 - 0.10 * abs(2.0 * f - 1.0));
        float in_ = 1.0 - smoothstep(len, len + px, r);
        float ring = floor(3.0 * r / len);
        vec3 leafCol = ring < 1.0 ? paper(3.0) : (ring < 2.0 ? paper(1.0) : paper(2.0));
        leafCol *= mix(0.82, 1.08, smoothstep(0.5 - aa, 0.5 + aa, f)) * mix(1.0, 1.12, gNight);
        leafCol = mix(leafCol, vec3(1.0, 0.97, 0.90), 0.6 * (1.0 - smoothstep(0.0, 1.5 * px + 0.003, abs(3.0 * r / len - floor(3.0 * r / len + 0.5)) * len / 3.0)));
        c *= 1.0 - 0.28 * (1.0 - smoothstep(len, len + 0.06, r)) * (1.0 - in_);
        c = mix(c, leafCol, in_);
    }
    // Clouds on threads, bobbing; at night, folded stars between them.
    for (int i = 0; i < 3; i++) {
        float f = float(i);
        vec2 at = vec2(fract(0.31 * f + 0.17 + uTime * (71.0 + 71.0 * mod(f, 2.0)) / 7100.0) * 2.0 - 1.0, 0.30 + 0.10 * f + 0.02 * sin(uTime * PD_RATE(900) + f * 2.0));
        vec2 q = (s - at * vec2(0.35 + 0.65 * min(uSceneView.x, 1.6), 1.0)) / (0.085 + 0.02 * f);
        if (abs(q.x) < 1.3) {
            float thread = 1.0 - smoothstep(0.0, 1.5 * px / 0.10, abs(q.x) - 0.004);
            c = mix(c, c * 0.7, thread * step(0.2, q.y) * 0.8);
            float bumps = min(min(length(q - vec2(0.0, 0.12)) - 0.42, length(q - vec2(0.45, 0.0)) - 0.30), length(q + vec2(0.48, 0.02)) - 0.26);
            float cl = max(bumps, -q.y - 0.16);
            c *= 1.0 - 0.22 * (1.0 - smoothstep(0.0, 0.16, max(length(q - vec2(0.06, -0.10)) - 0.55, -q.y - 0.32)));
            vec3 cc = mix(vec3(1.0, 0.98, 0.94), paper(4.0 + f), 0.18 + 0.4 * gNight);
            cc = mix(cc, cc * 0.86, print_(q * 5.0, 0.0, px * 50.0) * 0.7);
            c = mix(c, cc, 1.0 - smoothstep(0.0, px / 0.10, cl));
        }
    }
    return c;
}

/** The cut-paper scene standing at k, at p (x from the road's middle, y up): its cover, and the height within it. */
float scene(vec2 p, float k, float up) {
    float kind = mod(k, 6.0);
    float x = abs(p.x);
    float y = p.y / max(up, 0.01);
    float d;
    if (kind < 0.5) {
        // A cloud bank with a round way through.
        float rim = 3.0 + 0.22 * abs(sin(atan(p.x, y - 1.2) * 7.0));
        d = max(2.35 - length(vec2(x, y - 1.2)), min(length(vec2(x, y - 1.2)) - rim - 0.9, y - 2.6 - 0.35 * abs(sin(x * 1.6))));
    } else if (kind < 1.5) {
        // Firs, saw-edged.
        float cell = 1.3;
        float i = floor((p.x + 0.65) / cell);
        float u = abs(p.x - i * cell);
        float tall = (1.6 + 1.3 * hash1(i + k * 7.0) + 0.22 * x) * smoothstep(1.4, 2.4, x);
        float step_ = fract(y * 1.6);
        d = u + 0.10 - 0.26 * (tall - y) - 0.16 * (1.0 - step_);
        d = max(d * 0.8, 1.7 - x);
    } else if (kind > 4.5) {
        // A mountain of triangles with triangles cut from it, over a gate.
        vec2 g = vec2(p.x, y) / 4.8;
        d = dot(vec2(abs(g.x), g.y), vec2(0.866, 0.5)) - 0.5;
        float z = 1.0;
        for (int i = 0; i < 5; i++) {
            float hole = max(abs(g.x) * 0.866 - g.y * 0.5, g.y - 0.5);
            d = max(d, -(hole + 0.022) / z);
            // Into whichever corner this is: the top one or one of the feet.
            if (g.y > 0.5) g.y -= 0.5; else g.x = abs(g.x) - 0.2887;
            g *= 2.0;
            z *= 2.0;
        }
        d = max(d * 4.8, 2.1 - length(vec2(x, max(y - 0.7, 0.0))));
    } else if (kind > 3.5) {
        // A tree whose every bough is the tree again.
        vec2 g = vec2(x - 3.0, y);
        float z = 1.0;
        d = 1e3;
        for (int i = 0; i < 6; i++) {
            float h = clamp(g.y, 0.0, 1.25);
            d = min(d, (length(g - vec2(0.0, h)) - mix(0.24, 0.13, h / 1.25)) / z);
            g.y -= 1.2;
            g.x = abs(g.x);
            g *= turn(0.62 + 0.08 * sin(uTime * PD_RATE(600) + float(i)));
            g *= 1.42;
            z *= 1.42;
        }
        d = min(d, (length(g) - 0.55 - 0.12 * cos(5.0 * atan(g.x, g.y))) / z);
        d = max(d, 1.6 - x);
    } else if (kind < 2.5) {
        // A town of gables.
        float i = floor(p.x / 1.1);
        float u = abs(fract(p.x / 1.1) - 0.5) * 1.1;
        float tall = (1.3 + 2.0 * hash1(i * 3.0 + k)) * smoothstep(1.4, 3.2, x);
        d = max(y - tall - 0.9 * (0.5 - u) - 0.03 * float(int(i) & 1), 1.8 - x);
        vec2 w = fract(vec2(p.x / 1.1 * 3.0, y * 1.8)) - 0.5;
        if (y < tall - 0.2 && hash2(floor(vec2(p.x / 1.1 * 3.0, y * 1.8)) + k) < 0.55) d = max(d, 0.24 - max(abs(w.x), abs(w.y)));
    } else {
        // Curling waves, one set behind the other.
        float u = fract(x / 2.4 + 0.2) * 2.4 - 1.2;
        float tall = 0.7 + 0.24 * x;
        float body = y - tall - 0.5 * cos(u * 2.6);
        float eye = length(vec2(u - 0.35, y - tall - 0.05)) - 0.34;
        d = max(max(body * 0.7, -eye), 1.9 - x);
        d = min(d, max(length(vec2(u - 0.42, y - tall - 0.02)) - 0.15, 1.9 - x));
    }
    return d;
}

/** Paper scraps in the air. */
vec3 confetti(vec3 c, vec2 uv, float amount) {
    for (int l = 0; l < 2; l++) {
        float f = float(l);
        float size = 0.24 + 0.12 * f;
        vec2 q = uv / size + vec2(0.7 * sin(uv.y * 2.0 + f), uTime * (1420.0 + 710.0 * f) / 7100.0);
        vec2 id = floor(q);
        id.y = mod(id.y, 142.0);
        float h = hash2(id + 40.0 * f);
        if (h > amount) continue;
        vec2 p = fract(q) - 0.5 - 0.25 * (vec2(hash2(id + 3.0), hash2(id + 5.0)) - 0.5);
        p *= turn(PD_TAU * h * 9.0 + uTime * PD_RATE(1200));
        float flip = cos(uTime * PD_RATE(3600) + h * 90.0 + 2.0 * SND_HAT_ENV);
        float d = max(abs(p.x) - 0.10, abs(p.y) - 0.10 * abs(flip));
        c = mix(c, paper(floor(h * 97.0)) * (flip > 0.0 ? 1.08 : 0.78), 1.0 - smoothstep(0.0, 3.0 / (size * uResolution.y), d));
    }
    return c;
}

void main() {
    // Life's births (lib_grow) over the picture; uv itself at Life 0.
    vec2 uv = growBirths2(view());
    float quiet = neonQuiet();
    float kick = neonKick() * (1.0 - quiet);
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float drive = clamp(SND_DRIVE, 0.0, 1.0);
    float build = neonBuild();
    float state = floor(SND_SECTION_STATE + 0.5);
    float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float sec = floor(SND_SECTION_ID + 0.5);
    bool dropped = state == 3.0;
    float surge = neonSurge();

    // The build, a stage to a bar; each step is done well inside its bar, so a corrected bar phase moves nothing.
    float bp = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float into = smoothstep(0.0, 0.29, bp);
    float climb = SND_SECTION_BARS + into;
    float held = state == 2.0 ? 1.0 : (dropped && SND_SECTION_BARS < 0.5 ? 1.0 - smoothstep(0.0, 0.12, bp) : 0.0);
    if (state != 2.0) climb = 5.0;
    float c0 = held * clamp(climb, 0.0, 1.0);
    float c1 = held * clamp(climb - 1.0, 0.0, 1.0);
    float c2 = held * clamp(climb - 2.0, 0.0, 1.0);
    float c3 = held * clamp(climb - 3.0, 0.0, 1.0);
    float c4 = held * clamp(climb - 4.0, 0.0, 1.0);
    float more = state == 2.0 ? max(climb - 5.0, 0.0) : 0.0;
    // Bars on end, for what changes from bar to bar in any music.
    float bar = mod(SND_BAR_COUNT, 512.0) + into;
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);

    // The book. It leans with the bass and the hour, closes in the build, and is flung open on the drop.
    float idle = 0.16 + 0.20 * sin(uTime * PD_RATE(420)) + 0.10 * bass * drive;
    gPage = mix(idle, 0.52, c0) + 0.16 * c1 + 0.14 * c2 + 0.16 * c3 + 0.16 * c4;
    if (dropped) gPage = 0.10 + 1.0 * exp(-3.2 * bars) * cos(8.0 * bars) * (1.0 - smoothstep(1.2, 1.8, bars));
    gPageCS = vec2(cos(gPage), sin(gPage));
    gNight = dropped ? smoothstep(0.0, 0.6, bars) : (state == 4.0 ? 1.0 - smoothstep(0.0, 2.0, bars) : 0.0);
    gPop = (dropped ? 1.0 : 0.72 - 0.16 * c0 - 0.16 * c2 + 0.10 * c3) * (0.35 + 1.3 * k4);
    gFly = dropped ? smoothstep(0.15, 0.8, bars) : (state == 4.0 ? 1.0 - smoothstep(0.0, 1.0, bars) : 0.0);
    gFlap = 0.5 + 0.5 * sin(uTime * PD_RATE(1420)) + 0.6 * SND_HAT_ENV;

    // The snare throws every zig over to a zag.
    float side = cos(3.14159265 * clamp(SND_SNARE_TOGGLE, 0.0, 1.0));
    gZig = (0.95 + 0.25 * sin(uTime * PD_RATE(300))) * side;
    gDiamond = clamp(0.5 - 0.7 * cos(3.14159265 * 0.5 * bar) + 1.2 * neonForm(), 0.0, 1.0);
    gHigh = (0.62 + 0.18 * gNight) * (0.06 + 1.62 * k4 + 5.0 * max(k4 - 0.5, 0.0)) * (1.0 - 0.15 * c0 + 0.25 * c1 - 0.10 * c3 - 0.10 * c4);
    gFine = 2.0 * k1;
    gThrob = kick * k0;
    gCrumple = neonChaos();
    gWind = 5.0 * k2 + 15.0 * max(k2 - 0.5, 0.0) + 2.6 * neonFlow();
    gFoldAt = 2.0 + 40.0 * (1.0 - min(kick, 1.0));
    gFoldAmp = (0.75 + 1.3 * max(k0 - 0.5, 0.0)) * smoothstep(0.02, 0.35, kick) * 2.0 * k0;
    gTallest = gHigh * 4.21 * 1.25 * (1.0 + gFoldAmp) + 1.3 * gCrumple;
    gPrint = 0.40 * pow(9.0, k1);
    // The table: a small round world, or a road that rolls up over the eye.
    float curl = 2.0 * k5 - 1.0;
    gBend = 0.0011 * sin(uTime * PD_RATE(290)) + 0.010 * curl * abs(curl) * (curl > 0.0 ? 1.4 : 1.0) + 0.004 * neonFlow() + 0.0050 * c2 + 0.0090 * c3 + 0.004 * c4 + 0.002 * sin(3.0 * more);
    gBands = min(vec4(sndSpectrum(0.10), sndSpectrum(0.22), sndSpectrum(0.34), sndSpectrum(0.46)), 1.0);
    gBands2 = min(vec4(sndSpectrum(0.57), sndSpectrum(0.67), sndSpectrum(0.77), sndSpectrum(0.87)), 1.0);
    gSunOpen = (0.62 + 0.20 * sin(uTime * PD_RATE(500))) * (1.0 - 0.45 * c0 - 0.25 * c1 - 0.18 * c4);
    if (dropped) gSunOpen = min(1.0, 0.1 + 1.6 * bars);

    // The strip. Verse: three to five rounds of creases, one more or less from bar to bar; the build puts them in one
    // after another; the drop has it whole.
    float rounds = 4.0 + 1.0 * sin(1.7 * bar);
    rounds = mix(rounds, 2.6 + 0.9 * min(climb, 5.0), held);
    rounds += dropped ? 2.6 * smoothstep(0.0, 0.5, bars) * (1.0 - held) : 0.0;
    rounds = clamp(rounds + 1.4 * neonForm() + 1.2 * (k4 - 0.5), 2.0, 7.0);
    float whole = ceil(rounds);
    gFolds = int(whole);
    float last = rounds - whole + 1.0;
    float beat = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    float work = sin(PD_TAU * beat) * smoothstep(0.0, 0.1, beat) * (1.0 - smoothstep(0.7, 0.95, beat));
    // 90 degrees is the full curve; less, and the strip lies open.
    float bent = mix(1.02 + 0.45 * sin(1.1 * bar + 0.7), 1.5708, max(0.75 * float(dropped), held * 0.8));
    gCrease.x = bent + 0.10 * sin(uTime * PD_RATE(530));
    gCrease.y = bent + 0.30 * sin(uTime * PD_RATE(810)) * (1.0 - 0.6 * held) + 0.16 * (0.4 + 1.2 * k0) * work * (1.0 - quiet);
    gCrease.z = (bent + 0.22 * sin(uTime * PD_RATE(640) + 1.0)) * smoothstep(0.0, 1.0, last);
    gBeast = (0.46 + 0.36 * clamp(uSceneView.x, 0.4, 1.4)) * (0.55 + 0.90 * k4) * (1.0 + 0.10 * c4 + 0.18 * gNight + 0.05 * bass);
    vec3 up2 = 2.0 * cos(0.5 * gCrease);
    float grow = pow(up2.x, float(gFolds - 2)) * up2.y * up2.z;
    gSeg = gBeast * 0.80 / max(grow, 0.5);
    // Laid so that its two ends are level, turning slowly in the hand.
    float a0 = -0.5 * (gCrease.x * float(gFolds - 2) + gCrease.y + gCrease.z) + 0.35 * sin(uTime * PD_RATE(190));
    gWay = vec2(cos(a0), sin(a0));
    float a1 = 0.35 * sin(uTime * PD_RATE(190));
    gStart = -0.40 * gBeast * vec2(cos(a1), sin(a1));

    // The papers: ink, vermilion, marigold, cream, teal, the ground tint. Another cut of the deck each section.
    vec3[4] warm = vec3[4](vec3(0.91, 0.25, 0.17), vec3(0.93, 0.36, 0.50), vec3(0.16, 0.42, 0.78), vec3(0.95, 0.45, 0.12));
    vec3[4] sun = vec3[4](vec3(0.98, 0.70, 0.16), vec3(0.99, 0.80, 0.42), vec3(0.98, 0.52, 0.40), vec3(0.99, 0.84, 0.30));
    vec3[4] cool = vec3[4](vec3(0.10, 0.56, 0.55), vec3(0.32, 0.30, 0.68), vec3(0.12, 0.62, 0.50), vec3(0.60, 0.20, 0.44));
    int set = int(mod(sec, 4.0));
    float tone = 0.8 * (k3 - 0.5) + 0.13 * SND_SECTION_GLIDE + 0.10 * (c1 + c3) + 0.08 * more;
    gFoil = max(2.0 * k3 - 1.0, 0.0);
    float pale = max(1.0 - 2.0 * k3, 0.0);
    gPaper[0] = mix(vec3(0.07, 0.09, 0.27), pal(tone + 0.65) * 0.25, 0.3);
    gPaper[1] = mix(warm[set], pal(tone), 0.22);
    gPaper[2] = mix(sun[set], pal(tone + 0.18), 0.16);
    gPaper[3] = vec3(0.98, 0.93, 0.83);
    gPaper[4] = mix(cool[set], pal(tone + 0.5), 0.22);
    gPaper[5] = mix(vec3(0.98, 0.80, 0.70), vec3(0.76, 0.88, 0.86), 0.5 - 0.5 * cos(3.14159265 * SND_SECTION_GLIDE));

    for (int i = 0; i < 6; i++) {
        vec3 c = gPaper[i];
        c = mix(c, 0.72 + 0.28 * c, 0.62 * pale);
        // Foil is deep dyed.
        gPaper[i] = mix(c, max(mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 1.5), 0.0) * (i == 3 || i == 5 ? 0.62 : 0.85), gFoil);
    }

    // The eye rides behind the cube, over the road's middle, whatever way the road winds.
    float zEye = mod(uCamPos.z, 1024.0);
    gEyeZ = zEye;
    float tall = 1.0 - clamp(uSceneView.x, 0.45, 1.0);
    // Its place goes round four stations, two bars to each way there: low by the road, out to one side, high over
    // the road, and out to the other; a build climbs, a drop dives and then soars with the star.
    float trip = PD_TAU * (bar / 5.0 + uTime * 71.0 / 7100.0);
    float lift = 0.5 - 0.5 * cos(trip);
    float high = 0.85 + 2.5 * lift * (1.0 - 0.6 * held) + 1.1 * c1 + 1.0 * c2 - 1.9 * c4 + 0.45 * quiet + 1.0 * gFly;
    float swing = sin(0.5 * trip + 0.6);
    float out2 = 1.15 * swing * (1.0 - 0.5 * held);
    vec3 ro = vec3(sway(zEye) + out2 + clamp(uCamPos.x, -1.0, 1.0) * 0.3, high + 0.3 * clamp(uCamPos.y, -1.0, 1.0), zEye);
    float ahead = sway(zEye + 7.0) - sway(zEye);
    float az = 0.75 * atan(ahead, 7.0) - 0.20 * swing * (1.0 - 0.6 * held);
    float dip = -0.075 * (high - 1.75) + 0.10 * c2 + 0.12 * c3;
    gHangs = 0.36 + 0.10 * tall + dip + 0.06 * float(dropped) - 0.10 * c4;
    vec3 rd = normalize(uCamBasis * vec3(turn(0.20 * swing + 0.30 * (c2 - c3) * held) * uv - vec2(0.0, 0.10 + 0.10 * tall - dip * uCamFocal), uCamFocal));
    rd.xz = vec2(rd.x * cos(az) + rd.z * sin(az), rd.z * cos(az) - rd.x * sin(az));
    float carZ = zEye + 5.4 + 1.6 * tall + 0.5 * sin(uTime * PD_RATE(700));
    float weave = 0.55 * sin(uTime * PD_RATE(1000));
    float hop = abs(sin(9.0 * (1.0 - min(kick, 1.0)))) * kick * 4.0 * k0;
    gToy = vec3(sway(carZ) + weave, 0.02 + (0.16 + 0.30 * max(k0 - 0.5, 0.0)) * hop + gFly * (0.95 + 0.30 * sin(uTime * PD_RATE(1400))), carZ);
    gBank = 0.7854 * gFly * sin(uTime * PD_RATE(500)) + 0.10 * cos(uTime * PD_RATE(1000));
    // The cube goes over an edge to the beat, up on it and down flat; in the air the star turns by itself, slowly.
    float over_ = smoothstep(0.0, 0.75, clamp(SND_BEAT_PHASE, 0.0, 1.0)) * PD_TAU * 0.25;
    gTumble = mix(over_, uTime * PD_RATE(355) + 0.25 * PD_TAU, gFly);
    gToy.y += mix(PD_CUBE * (cos(over_) + sin(over_)), 0.6, gFly);

    gUv = uv;
    gTide = uTime * 710.0 / 7100.0 + uSoundTimeSped.x * 852.0 / 7100.0;
    gComb = 0.8 + 1.4 * k1 + 1.0 * max(k1 - 0.5, 0.0);
    gLaid = turn(1.9 * neonForm()) * mat2(1.0 + 0.8 * neonForm(), 0.0, 0.0, 1.0 - 0.4 * neonForm());
    gStir = 0.14 + 0.82 * k2 + 0.16 * bass + 0.14 * kick + 0.30 * neonFlow();
    gWave = vec2(1.7 * (1.0 - min(kick, 1.0)), (0.20 + 0.45 * k0) * k0 * smoothstep(0.02, 0.4, kick));
    gMirror = clamp(0.5 - 0.5 * cos(3.14159265 * SND_SECTION_GLIDE) + c1, 0.0, 1.0);
    float px = 1.0 / (uResolution.y * max(uCamFocal, 0.2)) * 2.0;
    float far_ = PD_FAR;

    // The land, the road and the cube.
    float t = 0.05;
    float d = 1.0;
    bool hit = false;
    float steps = min(uSteps, float(PD_STEPS));
    for (int i = 0; i < PD_STEPS; i++) {
        if (float(i) >= steps) break;
        vec3 p = ro + rd * t;
        d = map(p);
        if (d < 0.0007 * t + 0.0005) {
            hit = true;
            break;
        }
        t += d;
        if (t > far_ || (p.y - table(p.z) > max(9.0, gTallest + 1.0) && gPage < 0.4 && gBend <= 0.0 && rd.y > 0.0)) break;
    }
    if (!hit && t < far_ && d < 0.02 * t) hit = true;
    float tHit = hit ? t : 1.0e4;

    vec3 light = normalize(vec3(-0.45, 0.75, -0.30));
    vec3 haze = mix(mix(gPaper[5], vec3(1.0), 0.25), gPaper[0] * 1.1 + 0.05, gNight);

    // The scenes across the road, nearest first.
    vec3 col = vec3(0.0);
    bool done = false;
    if (rd.z > 0.05) {
        float first = floor(zEye / PD_SCENE) + 1.0;
        for (int i = 0; i < PD_SCENES; i++) {
            float k = first + float(i);
            float z = k * PD_SCENE;
            float ts = (z - ro.z) / rd.z;
            if (ts > tHit) break;
            vec2 q = (ro + rd * ts).xy - vec2(sway(z), 0.0);
            float near = z - zEye;
            // Each springs up a moment after the one before it, and rocks.
            float up = gPop;
            if (dropped) {
                float b = max(bars - 0.10 * float(i), 0.0);
                up = 1.0 - exp(-4.0 * b) * cos(11.0 * b);
            }
            up *= (1.0 + 0.40 * gThrob * (mod(k, 2.0) - 0.5) * 2.0) * (1.0 - smoothstep(66.0, 78.0, near));
            q.y -= table(z);
            if (up < 0.03 || q.y > 5.6 * up) continue;
            float id = mod(k, 60.0);
            float s = scene(q, id, up);
            float aa = ts * px * 0.6;
            if (s < aa) {
                float deep = smoothstep(4.0, 74.0, near);
                vec3 c = paper(1.0 + mod(id, 4.0) + step(1.5, mod(id, 4.0)));
                vec3 c2 = mix(c * 0.80, gPaper[3], 0.25);
                float pr = print_(q * gPrint * 1.3, mod(id * 3.0, 4.0), ts * px * gPrint * 1.3);
                c = mix(c, c2, pr * 0.65);
                // The cut edge is white, and the sheet darkens toward its foot.
                c *= 0.80 + 0.22 * clamp(q.y / 3.0, 0.0, 1.0);
                c = mix(c, vec3(1.0, 0.98, 0.93), 0.85 * smoothstep(-0.07 - aa, -0.07 + aa * 0.5, s));
                c = mix(c, haze, 0.70 * deep);
                col = c;
                done = true;
                break;
            }
        }
    }
    if (!done && !hit) col = sky(rd, px);
    if (!done && hit) {
        vec3 p = ro + rd * t;
        float e = 0.0008 * t + 0.0008;
        vec3 n = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += k * map(p + k * e);
        }
        n = normalize(n);
        p.y -= table(p.z);
        float lit = max(dot(n, light), 0.0);
        float shade = 0.52 + 0.62 * lit + 0.10 * n.y;
        vec3 c;
        float tp = t * px;
        if (flyer(p) < 0.01 + 0.002 * t) {
            // The cube: marbled like the rest, its edges cut white, a square in a square on every side.
            vec3 q = p - gToy;
            q.xy *= turn(gBank);
            q.yz *= turn(gTumble);
            vec3 a = abs(q);
            vec2 on2 = a.x > a.y && a.x > a.z ? a.yz : (a.y > a.z ? a.zx : a.xy);
            float ring = max(on2.x, on2.y) / PD_CUBE;
            float lay = floor(ring * 3.0);
            c = lay < 1.0 ? gPaper[2] * 1.1 : (lay < 2.0 ? gPaper[0] * 1.6 : paper(1.0));
            c = mix(c, gPaper[3], smoothstep(0.90, 0.94, ring));
            vec3 st2 = mix(paper(1.0), gPaper[2] * 1.15, smoothstep(0.35, 1.1, length(q)));
            st2 = mix(st2, gPaper[3], step(0.88, fract(length(q) * 5.0)));
            c = mix(c, st2, gFly);
            shade += 0.10;
        } else {
            vec3 q = pageAt(p);
            float x = p.x - sway(p.z);
            float shadow = 1.0;
            if (q.x < 0.0 || (abs(x) < PD_ROAD && p.y < 0.01)) {
                // The road: a strip of ink paper, a stitched middle, a deckled edge.
                c = mix(gPaper[0] * 1.5 + 0.05, gPaper[0] * 2.2 + 0.03, gNight);
                c = mix(c, c * 1.35, 0.7 * print_(vec2(x, p.z) * gPrint * 1.6, 2.0, tp * gPrint * 1.6));
                // The middle line is the waveform, running away down the road.
                float at = clamp((p.z - gEyeZ) / 26.0, 0.0, 1.0) * 63.0;
                float wv = mix(sndWave((floor(at) + 0.5) / 64.0), sndWave((min(floor(at) + 1.0, 63.0) + 0.5) / 64.0), smoothstep(0.0, 1.0, fract(at)));
                float dash = 1.0 - smoothstep(0.045, 0.045 + 1.5 * tp, abs(x - 0.75 * wv) * 0.8);
                c = mix(c, gPaper[2] * 1.1, dash);
                float edge = PD_ROAD - abs(x) - 0.10 - 0.05 * pleat(p.z * 2.0);
                c = mix(gPaper[3], c, smoothstep(-tp, tp, edge));
                // What flies or drives over it leaves its shadow.
                vec2 g = (p.xz - gToy.xz - vec2(0.25, 0.1) * gToy.y) / vec2(mix(0.55, 1.0, gFly), mix(0.60, 1.0, gFly));
                shadow = mix(0.55, 1.0, smoothstep(0.85, 1.05 + 0.5 * gFly, mix(max(abs(g.x), abs(g.y)), abs(g.x) + abs(g.y), gFly)));
                shade = 1.0;
            } else {
                vec2 f = foldAt(q.xz);
                float i = floor(f.x);
                float half_ = step(0.5, fract(f.x));
                float zag = step(0.5, fract(q.z / PD_ZIG));
                float side2 = x < 0.0 ? 3.0 : 0.0;
                float bay = floor(q.z / PD_ZIG);
                float who = hash2(vec2(i + side2 * 5.0, mod(bay, 128.0)));
                // Two papers to a pleat, face and back; a printed one here and there.
                float pick = mod(i + side2, 4.0);
                vec3 face = paper(1.0 + pick);
                vec3 back = mix(gPaper[3], face, 0.30);
                c = half_ > 0.5 ? face : back;
                float kind = floor(who * 4.0);
                vec2 at = vec2(q.x, q.z) * gPrint;
                float pr = print_(at, kind, tp * gPrint * 1.6);
                vec3 ink = half_ > 0.5 ? mix(face * 0.72, gPaper[3], step(0.5, fract(who * 7.0))) : face;
                c = mix(c, ink, pr * min(1.6 * k1 * 0.7 + 0.02, 0.85));
                c = mix(c, mix(gPaper[0] * 1.6, c * 0.85, 0.55), gNight * 0.7);
                // Creases: a white line where the sheet is bent, a dark one in the valley.
                float w = tp / PD_PLEAT + 0.006;
                float ridge = abs(fract(f.x) - 0.5);
                float valley = 0.5 - ridge;
                float bend = abs(fract(q.z / (0.5 * PD_ZIG) + 0.5) - 0.5) * 0.5 * PD_ZIG;
                float fine = 1.0 - smoothstep(0.02, 0.10, tp);
                c = mix(c, mix(vec3(1.0, 0.98, 0.92), gPaper[2] * 1.3, gNight), 0.85 * fine * (1.0 - smoothstep(w, 2.2 * w, ridge)));
                c *= 1.0 - 0.30 * (1.0 - smoothstep(0.0, 0.16, valley));
                c = mix(c, c * 1.18, fine * (1.0 - smoothstep(0.02, 0.02 + tp * 1.5, bend)));
                // The kick's fold carries light along its crest.
                float away = abs(q.z - gEyeZ - gFoldAt) / 5.0;
                c += gPaper[2] * 0.35 * gFoldAmp * max(1.0 - 2.5 * away, 0.0);
                shade *= 0.92 + 0.08 * (1.0 - 2.0 * zag * 0.5);
                // Shut in between the pages it grows dim.
                shade *= 1.0 - 0.35 * smoothstep(0.5, 1.2, gPage) * exp(-0.5 * p.y);
            }
            // The same sheet of marbling lies on over land and road, bent by every fold.
            bool way = q.x < 0.0 || (abs(x) < PD_ROAD && p.y < 0.01);
            vec3 m = marble(uv + 0.22 * n.xz * (way ? 0.0 : 1.0), 0.0, px).rgb;
            c = mix(c, way ? mix(gPaper[0] * 1.3, m, 0.62) + 0.6 * max(c - gPaper[0] * 2.4 - 0.05, 0.0) : m, way ? 0.78 : 0.60);
            c *= shadow;
        }
        if (gFoil > 0.0) {
            // Foil: bands of the whole rainbow that slide as the sheet or the eye turns.
            vec3 rr = reflect(rd, n);
            float b = 1.6 * rr.y + 0.9 * rr.x + 0.03 * p.z;
            c = mix(c, c * 0.55 + (0.5 + 0.5 * cos(PD_TAU * (b + vec3(0.0, 0.33, 0.67)))) * pow(0.5 + 0.5 * sin(9.0 * b), 2.0) * 0.8, 0.75 * gFoil);
        }
        vec3 lamp = mix(vec3(1.04, 1.0, 0.95), vec3(0.80, 0.84, 1.10), gNight);
        c *= shade * lamp;
        // Distance is a stack of tracing paper: haze in sheets.
        float fog = 1.0 - exp(-t * 0.022);
        c = mix(c, haze, fog * 0.85);
        float out_ = smoothstep(0.75, 1.0, t / far_);
        col = out_ > 0.0 ? mix(c, sky(normalize(vec3(rd.x, max(rd.y, 0.0), rd.z)), px), out_) : c;
    }
    // The strip hangs over the far half of the road, before the sky and before the land when that rolls up behind it.
    if (!done && tHit > 15.0 && rd.z > 0.05) col = strip(col, rd.xy / rd.z, px);
    float party = dropped ? 0.30 * smoothstep(0.1, 0.4, bars) * (1.0 - smoothstep(5.0, 9.0, bars)) + 0.05 : 0.0;
    party = max(party, 0.3 * surge);
    if (party > 0.0) col = confetti(col, uv, party);
    // The tooth of the paper.
    float tooth = hash2(floor(gl_FragCoord.xy * 0.75)) - 0.5;
    col *= (1.0 + 0.035 * tooth) * mix(1.0, neonGlow(), 0.4);
    // Paper is bright already: more light deepens the inks instead of burning them out.
    col /= 1.0 + 1.1 * max(uIntensity - 1.0, 0.0) * (0.4 + col);
    fragColor = vec4(grade(clamp(col, 0.0, 1.2)), 1.0);
}
