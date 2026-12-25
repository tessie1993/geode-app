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
//#include lib_sdf3
//#include lib_foam

// Foam Orb: the ball in the cell of a ball. A sphere of hexagons and twelve pentagons, every cell scooped out to a bowl,
// and in every bowl floats the same sphere again, with bowls of its own. The planet it hangs over is the next one up.
//
// FRACTAL: a Goldberg polyhedron nested in itself. Space is folded into one corner of the icosahedron, there a
// point belongs to the nearer of two cells, a pentagon's or a hexagon's, and the step from a ball to the ball in its cell is one shift and one shrinking, so
// the eye can fall for ever: after each fall the picture is the one it fell from, one size down.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         the bowls breathe, wide and thin-walled on the beat, narrow after it
//   kick         a ring of light runs from the pole over ball, planet and sky
//   snare        the round ball is cut to a solid with flat faces, and swells round again
//   hats         the edges of the cells glint
//   notes        the cells lie in twelve belts round the pole, one to a note, and a belt lights when its note sounds
//   mids         the oil colours slide over the bowls, the eye goes round
//   verse        round the ball, a new side of it to a bar, sphere to twelve faces to twenty
//   build        one whole fall to a bar: into the bowl at the pole, to the ball inside it, and on, without an end
//   drop         inside out: the ball is hollow, its bowls are broken through, and the eye is in the middle of the cage
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Breath, TEXTURE Oil film, FLOW Drift, TONE Pearl to neon, BUILD Facets, SPACE Cell size
//
// Speed runs the clocks. Complexity (Morph) cuts the ball to its flat faces, Warp and Turbulence stir the sky and the
// film, Intensity the light. Spawn makes the inner balls larger, Fractal opens the shells, Front layer the balls'
// distance from their bowls, Back layer the sky's cells, Detail (steps) how deep the nest is drawn.
//
// Written from the geometry; no code was taken from any published shader.

#define OB_TAU 6.2831853
#define OB_STEPS 84
#define OB_INKS 24
#define OB_FAR 22.0
// The icosahedron's corner of space: its third mirror, the axes of its corner (V) and its face (F).
const vec3 OB_N = vec3(-0.5, -0.80901699, 0.30901699);
const vec3 OB_V = vec3(0.52573111, 0.0, 0.85065081);
const vec3 OB_F = vec3(0.0, 0.35682209, 0.93417236);
// Two ways across the face, to measure an angle by.
const vec3 OB_X = vec3(-1.0, 0.0, 0.0);
const vec3 OB_Y = vec3(0.0, 0.93417236, -0.35682209);

vec3 gInks[OB_INKS];
float gHue;
float gBowl;     // a bowl's radius
float gKid;      // the size of the ball in it
float gLift;     // how far out it floats
float gHollow;
float gCore;     // the size of the star in the hollow
vec4 gEye;       // a clearing round the eye
float gFaces;    // 0 round .. 1 flat
float gKind;     // 0 twelve faces .. 1 twenty
vec4 gSpike;     // the face of a star with twenty points, and how far out it lies
float gHero;     // how much our own ball is that star, and the balls in its hexagons
float gStar;
float gRun;
float gFilm;
float gStir;
float gRing;
float gRingOn;
int gDeep;
// What the map met: which size, how far from an edge between two cells, where on the ball, the bowl or the skin.
float gLvl;
float gEdge;
float gIn;
vec3 gAt;
vec3 gCell;

float obSat(float x) { return clamp(x, 0.0, 1.0); }
mat2 obRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

void obMix() {
    for (int i = 0; i < OB_INKS; i++) {
        float t = float(i) / float(OB_INKS);
        float h = gHue + 0.10 * sin(OB_TAU * 2.0 * t) + 0.31 * smoothstep(0.28, 0.38, t) * smoothstep(1.0, 0.94, t) + 0.20 * smoothstep(0.66, 0.74, t) * smoothstep(1.0, 0.94, t);
        vec3 c = 0.5 + 0.5 * cos(OB_TAU * (vec3(0.0, 0.34, 0.66) + h));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.75);
        gInks[i] = mix(c, pal(h), mix(0.28, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
}

vec3 obInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInks[0], gInks[1], gInks[2], gInks[3]) * a + mat4x3(gInks[4], gInks[5], gInks[6], gInks[7]) * b + mat4x3(gInks[8], gInks[9], gInks[10], gInks[11]) * c + mat4x3(gInks[12], gInks[13], gInks[14], gInks[15]) * d + mat4x3(gInks[16], gInks[17], gInks[18], gInks[19]) * e + mat4x3(gInks[20], gInks[21], gInks[22], gInks[23]) * f;
}

/** Fold into the icosahedron's corner. */
vec3 obFold(vec3 p) {
    p = abs(p);
    for (int i = 0; i < 3; i++) {
        p.xy = abs(p.xy);
        p -= 2.0 * min(dot(p, OB_N), 0.0) * OB_N;
    }
    p.xy = abs(p.xy);
    return p;
}

/** The middle of the cell the folded point lies in: a pentagon at the corner, a hexagon on the middle of the edge. */
vec3 obCell(vec3 f) { return dot(f, OB_V) > f.z ? OB_V : vec3(0.0, 0.0, 1.0); }

/** The nest: from the ball that is our ground, to ours, to the balls in its cells, to those in theirs. */
float obMap(vec3 p) {
    vec3 q = p * gKid + OB_V * gLift;
    float s = 1.0 / gKid;
    float d = 1e3;
    float star = 0.0;
    for (int k = 0; k < 4; k++) {
        float r = length(q);
        if (k > 0 && r > 1.72) { d = min(d, (r - 1.56) * s); break; }
        if (k >= gDeep) {
            if ((r - 1.0) * s < d) { d = (r - 1.0) * s; gLvl = float(k); gEdge = 1.0; gIn = 0.0; gAt = q; gCell = 0.3 * q; }
            break;
        }
        vec3 f = obFold(q);
        vec3 c = obCell(f);
        float flat_ = mix(dot(f, OB_V) * 1.09, dot(f, OB_F) * 1.13, gKind);
        float rho = mix(mix(r, flat_, gFaces), dot(f, gSpike.xyz) - gSpike.w + 1.0, k == 1 ? gHero : star);
        float skin = rho - 1.0;
        float bowl = gBowl - length(f - c);
        float hole = (k == 1 ? gHollow : 0.30) - rho;
        float e = max(max(skin, bowl), hole);
        if (e * s < d) {
            d = e * s;
            gLvl = float(k);
            gEdge = min(abs(skin - bowl), abs(hole - bowl)) * s;
            gIn = bowl > skin ? 1.0 : (hole > skin ? 2.0 : 0.0);
            gAt = q;
            gCell = f - c;
        }
        // In the hollow ball a star hangs in the middle as well.
        bool core = k == 1 && gCore > 0.01 && r < 0.55;
        if (k == 1 && gCore > 0.01) d = min(d, (core ? gLift - 1.6 * gKid - r : r - 1.6 * gCore) * s);
        star = core || dot(c, OB_V) < 0.98 ? gStar : 0.0;
        q = core ? q / gCore : (f - c * gLift) / gKid;
        s *= core ? gCore : gKid;
    }
    return max(d, gEye.w - length(p - gEye.xyz)) * 0.86;
}

/** The oil film's phase at a place x: warp fed by warp. */
float obOil(vec3 x) {
    x += gStir * sin(1.7 * x.yzx + vec3(0.0, 2.1, 4.2) + 0.8 * gRun);
    x += 0.6 * gStir * sin(3.1 * x.zxy + vec3(1.0, 3.0, 5.0) - 0.6 * gRun);
    return dot(sin(2.3 * x + gRun * vec3(0.5, -0.4, 0.3)), cos(1.9 * x.yzx)) * 0.5;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = obSat(uKnob[0]), k1 = obSat(uKnob[1]), k2 = obSat(uKnob[2]);
    float k3 = obSat(uKnob[3]), k4 = obSat(uKnob[4]), k5 = obSat(uKnob[5]);
    float kick = obSat(sndShaped(SND_KICK_ENV));
    float snare = obSat(sndShaped(SND_SNARE_ENV));
    float hat = obSat(0.7 * sndShaped(SND_HAT_ENV) + 0.35 * sndLevel(SND_TREBLE_ATT));
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;

    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = obSat(SND_BAR_PHASE);
    float ease = smoothstep(0.0, 0.42, phase);
    float bars = SND_BAR_COUNT + ease;
    float on2 = SND_IN_BUILD;
    float drop = SND_IN_DROP;
    float verse = 1.0 - max(on2, drop);

    // One hue step to every fall, so the ball fallen into has a colour of its own.
    gHue = 0.52 + 0.9 * (k3 - 0.5) + 0.010 * mt + 0.09 * verse * sin(1.5708 * bars) + 0.17 * SND_CLIMB + 0.21 * SND_SECTION_GLIDE + 0.33 * drop;
    obMix();

    float stage = mod(floor(SND_CLIMB), 4.0);
    float swell = 0.5 - 0.5 * cos(OB_TAU * phase);
    float turnover = 0.5 + 0.5 * sin(1.5708 * bars + 1.0 + SND_SECTION_GLIDE);
    gFaces = obSat(1.7 * (k4 - 0.42) + 0.75 * verse * turnover + 1.0 * on2 * swell * (stage == 0.0 ? 1.0 : 0.0) + 1.1 * snare * k0 + uMorph);
    vec3 a1 = 1.55 * OB_F, a2 = 0.96 * OB_V, a3 = vec3(0.0, 0.0, 0.96);
    gSpike.xyz = normalize(cross(a2 - a1, a3 - a1));
    gSpike.xyz *= sign(dot(gSpike.xyz, a1));
    gSpike.w = dot(gSpike.xyz, a1);
    gHero = obSat(verse * smoothstep(0.35, 0.95, sin(1.5708 * bars - 0.9 + SND_SECTION_GLIDE)) + on2 * swell * (mod(stage, 2.0) < 0.5 ? 0.0 : 1.0) + 0.4 * snare * k0 + 1.4 * smoothstep(0.6, 1.0, k4));
    gStar = 0.35 + 0.65 * smoothstep(-0.5, 0.5, sin(0.7854 * bars + 0.2 * mt + 1.0));
    gStar *= smoothstep(0.0, 0.4, k4);
    gKind = smoothstep(0.2, 0.8, 0.5 + 0.5 * sin(0.7854 * bars + 0.31 * mt));
    gBowl = mix(0.235, 0.325, k5) * (0.97 + 0.30 * k0 * (bass - 0.5)) + 0.012 * kick;
    gKid = (0.150 + 0.030 * obSat(uSpawn));
    gLift = 1.0 + 0.14 * k0 * k0 * bass + 0.10 * k0 * kick + 0.045 * clamp(uFrontLayer, -1.0, 1.0);
    gHollow = mix(0.30, 0.86, drop) + 0.08 * uFractal;
    gCore = 0.22 * drop * (1.0 + 0.10 * bass);
    gBowl = mix(gBowl, 0.292 + 0.03 * (k5 - 0.5), drop);
    gRun = (0.35 + 0.9 * k2) * 0.6 * mt + 0.2 * bt;
    gStir = 0.05 + 1.9 * k2 * k2 * k2 + 0.25 * clamp(uWarp + uTurbulence, 0.0, 2.0) + 0.10 * mids;
    gFilm = k1;
    gRing = 3.3 * (1.0 - kick);
    gRingOn = smoothstep(0.02, 0.35, kick) * 2.0 * k0;
    gDeep = uSteps < 60.0 ? 3 : 4;

    // The eye: over the pole, leaning round it; in a build it falls to the ball in the bowl at the pole, a whole
    // size to a bar; in the drop it stands in the middle of the cage.
    vec3 A = normalize(vec3(OB_V.z, 0.0, -OB_V.x));
    vec3 B = vec3(0.0, 1.0, 0.0);
    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float way = 0.20 * mt + 0.6 * SND_SECTION_GLIDE + 0.12 * (uCamTravel - uTime) + 0.7 * bars;
    float tilt = mix(0.95 + 0.55 * sin(1.5708 * bars + 0.6 + 0.05 * bt), 0.62 + 0.45 * swell * (mod(stage, 2.0) < 0.5 ? 1.0 : -0.6), on2);
    float dist = (3.4 + 1.1 * sin(1.1 * bars + 2.4 + 0.1 * mt)) * mix(1.45, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.18 * uCamDolly);
    float fall = on2 * (ease + 0.10 * phase * (1.0 - ease));
    dist = mix(dist, 3.6 * mix(1.35, 1.0, smoothstep(0.45, 1.0, narrow)), on2);
    vec3 star = OB_V * gLift / (1.0 - gKid);
    vec3 ro = dist * (sin(tilt) * (cos(way) * A + sin(way) * B) + cos(tilt) * OB_V);
    vec3 ta = OB_V * 0.12;
    float size = pow(gKid, fall);
    ro = star + (ro - star) * size;
    ta = star + (ta - star) * size;
    float round_ = 0.33 * mt + 0.7854 * bars;
    vec3 inEye = 0.67 * normalize(vec3(cos(round_), 0.75 * sin(0.5 * bars + 0.21 * bt), sin(round_)));
    vec3 look = -0.62 * inEye + 0.30 * vec3(sin(0.31 * mt), cos(0.27 * mt), sin(0.23 * mt + 1.0));
    ro = mix(ro, inEye, drop);
    ta = mix(ta, inEye + look, drop);
    gEye = vec4(ro, 0.55 * smoothstep(0.0, 0.3, drop) * (1.0 - smoothstep(0.7, 1.0, drop)) + 0.10 * drop);
    vec3 fw = normalize(ta - ro);
    vec3 pole = normalize(mix(OB_V, vec3(0.2, 1.0, 0.1), drop));
    vec3 rt = normalize(cross(pole, fw));
    vec3 up = cross(fw, rt);
    vec3 v = uCamBasis * normalize(vec3(uv, uCamFocal * mix(1.0, 0.60, drop)));
    v.xy = obRot(0.22 * sin(0.21 * mt) + 0.5 * SND_CLIMB) * v.xy;
    vec3 rd = normalize(mat3(rt, up, fw) * v);
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));

    float t = 0.02 * size;
    bool hit = false;
    float near_ = 0.0;
    float last = 1.0;
    int most = int(clamp(uSteps * 0.9, 40.0, float(OB_STEPS)));
    int used = 0;
    vec3 n = vec3(0.0);
    vec3 p = ro;
    float far = OB_FAR;
    for (int i = 0; i < OB_STEPS; i++) {
        if (i >= most || t > far) break;
        used = i;
        float d = obMap(ro + rd * t);
        last = d;
        if (d < 0.0005 * size + 0.75 * px * t) { hit = true; break; }
        near_ += exp(-16.0 * d / size);
        t += d;
    }
    // Steps run out along a grazing wall: the wall is what was met.
    if (!hit && t < far && last < 0.03 * size + 4.0 * px * t) hit = true;
    float lvl = gLvl, edge = gEdge, in_ = gIn;
    vec3 at = gAt, cell = gCell;
    if (hit) {
        p = ro + rd * t;
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 o = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += o * obMap(p + o * (0.7 * px * t + 0.0004 * size));
        }
        n = normalize(n + 1e-6);
    }

    // One film of oil over everything, sky and shells: read once, wherever the pixel ends.
    float scale = pow(gKid, lvl - 1.0);
    vec3 x = hit ? at * 2.4 + 0.5 * n : rd * 1.7 + vec3(0.0, 0.0, 3.0);
    float oil = obOil(x);
    float wide = hit ? px * t / scale : px;
    // The same cells again as an inlay, two sizes of them, on every wall and in the sky.
    vec3 dir = hit ? (in_ > 0.5 && in_ < 1.5 ? normalize(cell) : normalize(at)) : rd;
    dir = normalize(dir + (0.02 + 0.42 * k2 * k2) * sin(4.0 * dir.yzx + vec3(0.7, -0.5, 0.6) * gRun + 2.0 * k2 * oil));
    float fine = hit ? wide * (in_ > 0.5 && in_ < 1.5 ? 1.0 / gBowl : 1.0) : px;
    vec3 lace = vec3(0.0);   // near the rim of a cell, rings in it, a dot in its middle
    for (int i = min(int(uLife), 0); i < 2; i++) {
        vec3 f = obFold(dir);
        vec3 c = obCell(f);
        // Six-pointed, so the rings are the outlines of flowers.
        vec3 g = f - c;
        float w = length(g);
        float six = cos(6.0 * atan(dot(g, OB_Y), dot(g, OB_X) + 1e-5) + (i == 0 ? 0.0 : 3.1416));
        w *= 1.0 - (0.16 + 0.10 * sin(20.0 * w - gRun)) * six * smoothstep(0.27, 0.12, w);
        float seen = obSat(1.6 - fine * 26.0) * (i == 0 ? smoothstep(-0.1, 0.4, gFilm) : 1.1 * smoothstep(0.1, 0.75, gFilm));
        float rr = abs(fract(w * mix(7.0, 21.0, gFilm) - (0.1 + 1.6 * k2 * k2) * oil - 0.3 * gRun) - 0.5) * 2.0;
        lace = max(lace, seen * vec3(smoothstep(0.045 + fine, 0.0, abs(w - 0.262)), smoothstep(0.55, 0.95, rr), smoothstep(0.03 + fine, 0.0, abs(w - 0.085))));
        dir = normalize(c + (f - c) * 4.2);
        fine *= 4.2;
    }
    vec3 col;
    vec3 sun = normalize(OB_V * 0.75 + A * 0.55 + B * 0.35);
    float belt = acos(clamp(dot(hit ? normalize(at) : rd, OB_V), -1.0, 1.0));
    float ring = belt - gRing;
    float ringOn = gRingOn * exp(-28.0 * ring * ring);
    if (!hit) {
        // The sky: the inside of a ball larger still, drowned in the oil.
        float v2 = 3.2 * oil + (1.0 + 0.5 * uBackLayer) * lace.y - 0.25 * gRun;
        float b = abs(fract(v2) - 0.5) * 2.0;
        col = mix(obInk(0.45 + 0.10 * oil), obInk(0.80 + 0.10 * oil), smoothstep(0.3, 0.9, b)) * (0.07 + 0.30 * b * b);
        col += obInk(0.62) * smoothstep(0.10, 0.02, abs(b - 0.82)) * 0.30;
        col += obInk(0.15) * lace.x * (0.30 + 0.35 * uBackLayer) + obInk(0.30) * lace.z * 0.45;
        col += obInk(0.10) * pow(max(dot(rd, sun), 0.0), 9.0) * 0.6;
        col += obInk(0.30) * ringOn * 0.35;
    } else {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - ndv, 3.0);
        float key = max(dot(n, sun), 0.0);
        float ao = 1.0 - 0.75 * smoothstep(0.25, 1.0, float(used) / float(most));
        vec3 h = normalize(sun - rd);
        float spec = pow(max(dot(n, h), 0.0), 60.0);
        float note = mod(floor(belt / 3.1416 * 12.0) * 5.0, 12.0);
        float chroma = sndChroma(note);
        float lit = chroma * chroma * (0.25 + 1.5 * k0);
        float hue = 0.17 * lvl + 0.05 * note;
        // The film: its colour turns with the angle one sees it at, as on a bubble.
        float film = 1.3 * oil + 1.5 * (1.0 - ndv) + 3.5 * length(cell) * (0.4 + gFilm);
        float bands = abs(fract(film * (0.8 + 2.4 * gFilm)) - 0.5) * 2.0;
        bands = mix(bands, 0.5, obSat(wide * 40.0));
        vec3 base;
        if (in_ > 1.5) {
            base = mix(obInk(hue + 0.50), obInk(hue + 0.85), bands) * (0.10 + 0.5 * bands);
            col = base * (0.35 + 0.9 * ndv) + obInk(hue + 0.2) * fr * 0.5;
        } else if (in_ > 0.5) {
            // In the bowls it is deep and glowing.
            base = mix(obInk(hue + 0.02 + 0.25 * film), obInk(hue + 0.40), bands * bands);
            float glow = 0.12 + 0.55 * lit + 0.25 * mids;
            col = base * (0.14 + 0.55 * key + 0.45 * ndv * ndv) + base * glow * (0.4 + bands);
        } else {
            // The skin between them, pearl at one end of the tone, dark enamel at the other.
            vec3 pearl = mix(vec3(0.92, 0.86, 0.80), obInk(hue + 0.3 * film), 0.45);
            vec3 enamel = obInk(hue + 0.72) * 0.22;
            base = mix(pearl, enamel, smoothstep(0.05, 0.75, k3));
            col = base * (0.18 + 0.85 * key) + obInk(hue + 0.55) * fr * 0.6 + obInk(hue + 0.72) * bands * bands * 0.18;
        }
        vec3 gilt = mix(obInk(hue + 0.12), vec3(1.0, 0.86, 0.62), 0.35);
        float light = 0.35 + 0.5 * key + 0.3 * ndv;
        // On the skin the rings run round the bowls instead.
        float rim = abs(fract(edge / scale * 24.0 - 0.3 * gRun + 0.6 * oil) - 0.5) * 2.0;
        rim = smoothstep(0.45, 0.9, rim) * obSat(1.5 - wide * 30.0);
        col = mix(col, obInk(hue + 0.72 - 2.0 * edge / scale) * (0.25 + 0.7 * key), rim * (0.45 + 0.5 * gFilm) * step(in_, 0.5));
        col *= 1.0 - (0.25 + 0.45 * gFilm) * lace.y * step(0.5, in_);
        col = mix(col, gilt * light, lace.x * (0.45 + 0.5 * gFilm) * step(0.5, in_));
        col = mix(col, obInk(hue + 0.66) * light * (1.2 + 1.5 * hat), lace.z * 0.8 * step(0.5, in_));
        // Edges of the cells drawn in light.
        float w = 0.010 * scale + 1.1 * px * t;
        float line = smoothstep(w * 1.5, w * 0.3, edge) * min(0.014 * scale / w + 0.25, 1.0);
        vec3 wire = mix(obInk(hue + 0.62), vec3(1.0, 0.90, 0.72), 0.45);
        col += wire * line * (0.35 + 0.65 * k3 + 0.9 * hat + 1.2 * lit);
        col += wire * exp(-edge / (0.035 * scale)) * (0.08 + 0.35 * lit);
        col += (0.5 + 0.5 * obInk(hue + 0.9)) * spec * (0.5 + 0.5 * hat);
        col += obInk(hue + 0.30) * ringOn * (0.35 + 0.9 * line);
        col *= ao;
        float fog = 1.0 - exp(-0.010 * t * t);
        col = mix(col, obInk(0.52) * 0.16 + obInk(0.85) * 0.05 * oil, obSat(fog));
    }
    col += obInk(0.10 + 0.17 * lvl) * min(near_, 12.0) * 0.012 * (0.4 + 0.9 * bass);
    col *= 0.55 + 0.45 * clamp(uIntensity, 0.0, 2.0);
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.18), 0.0);
    col = 1.0 - exp(-1.75 * col);
    col = mix(col, col * col * (3.0 - 2.0 * col), 0.5);
    fragColor = vec4(grade(col), 1.0);
}
