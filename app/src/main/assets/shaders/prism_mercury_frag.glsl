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

// Prism Mercury: a lake of mirror metal under a banded sky, and the standing waves that sound builds up in it.
//
// Fractal family: quasicrystals. As many plane waves as the order of the symmetry, spread evenly over the half turn,
// meet on the lake as Faraday's ripples do on a shaken dish: four make squares, six make honeycomb, five, seven and
// eight a pattern that never repeats and is full of rosettes, each a little different. The same waves again, shorter by
// the golden mean, ride on the first. Round every rosette the metal stands in fine flutes, one for each level of the
// wave: ring within ring within ring. Everything else is reflection. In the drop the lake closes to a shell, its five
// waves lean up to stand with a sixth along the axes of an icosahedron, and the mirror sees itself.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       how high the waves stand
//   kick       a round wave runs out from the crown over the lake, and a band of light over the sky
//   snare      the waves lean out of true and swing back
//   mids       the waves slide through one another
//   notes      each class of note lights flutes of its own
//   hats       the bright bands of the sky glitter
//   build      one more wave to a bar, a symmetry higher each time, and the crown lifts into ridges
//   drop       the lake curls up all round into a mirrored shell, and we float within
//   section    another symmetry, other hues
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Swell        how hard bass and kick move the metal
//   TEXTURE  Flutes       a smooth mirror .. fine flutes ring on ring
//   FLOW     Drift        still water .. waves that pour through one another, the sky streaming
//   TONE     Metal        dark oil .. bright silver; turns the hues
//   BUILD    Crown        long low waves .. a tall crown of ridges
//   SPACE    Wavelength   a few great waves .. a wide field of small ones
//
// Formula and Morph add waves to the pattern, Warp and Turbulence bend them, Spawn raises a second crown round the
// first, Fractal a third and finer scale of wave, Front layer the width of the crown, Back layer the sky's scale, Shadow
// the dark in the troughs, Escape colour the hues of the sky.
//
// Written from scratch; no code was taken from any published shader.

#define PM_TAU 6.2831853
#define PM_WAVES 9
#define PM_STEPS 64

vec3 gInk[12];
vec3 gK[PM_WAVES];
float gP[PM_WAVES];
float gW[PM_WAVES];
float gScale2;    // how much of the waves shorter by the golden mean, and shorter again
float gScale3;
float gBend;
float gHeart;     // how high the middle of the pattern lies: nought, or the middle of the shell
float gT;
vec3 gMid;        // the lake is the floor of a great sphere; its centre and radius
float gR;
float gAmp;
float gRidge;
float gWide;
float gSecond;
vec4 gPetal;      // the great rosette: its share, how many scallops, how far on to one more, and its waves' pace
float gShell;     // how far the lake has closed to a shell
float gCrest;     // the rosette's phase at p, -PI .. PI, nought on a crest
float gCrestBy;   // and how fast it runs there
float gFine;      // the finer waves that ride the crests
float gRing;
float gRingK;

vec3 pmInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** How far the metal may rise at p: most in the middle, less and less toward the shore. */
float pmCrown(vec3 p) {
    float r2 = dot(p.xz, p.xz);
    float e = sqrt(r2) - 1.9 * gWide;
    return gAmp * (0.40 * exp(-0.08 * r2) + 0.80 * exp(-r2 / (gWide * gWide)) + gSecond * exp(-e * e * 3.0));
}

/** The height that the wave s stands to: round swells, or thin crests over broad hollows. */
float pmRise(float s) { return mix(0.80 * s, 1.05 * exp(3.6 * (s - 1.0)) + 0.22 * s, gRidge); }

float pmRiseSlope(float s) { return mix(0.80, 3.78 * exp(3.6 * (s - 1.0)) + 0.22, gRidge); }

/**
 * The great rosette, what the waves make where all of them meet: crests in rings about the middle, each ring scalloped
 * as often as the symmetry has waves, the outer ones deeper. xyz the slope, w the height.
 */
vec4 pmRosette(vec3 p, float foot) {
    float r = max(length(p.xz), 1e-3);
    vec2 o = p.xz / r;
    float a = atan(p.z, p.x) - 0.07 * gT;
    vec2 k = vec2(gPetal.y, gPetal.y + 1.0);
    vec2 w = vec2(1.0 - gPetal.z, gPetal.z);
    float r2 = r * r;
    float deep = 1.25 * r2 / (r2 + 1.1);
    float deepBy = 1.25 * 2.2 * r / ((r2 + 1.1) * (r2 + 1.1));
    float c = dot(w, cos(k * a));
    float ph = gPetal.w * r + deep * c;
    float n = -sin(ph) * exp(-0.3 * gPetal.w * gPetal.w * foot * foot);
    float by = gPetal.w + deepBy * c;
    float turnBy = -deep * dot(w * k, sin(k * a)) / r;
    gCrest = ph - PM_TAU * floor(ph / PM_TAU + 0.5);
    gCrestBy = length(vec2(by, turnBy));
    float out_ = n * by;
    float round_ = n * turnBy;
    vec2 g = out_ * o + round_ * vec2(-o.y, o.x);
    return vec4(g.x, 0.0, g.y, cos(ph));
}

/** The rosette's share at p: toward the shore its rings break up into the quasicrystal. */
float pmShare(vec3 p) { float r2 = dot(p.xz, p.xz); return gPetal.x * exp(-0.0016 * r2 * r2); }

vec3 pmBent(vec3 p) { p.y -= gHeart; return p + gBend * sin(1.1 * p.yzx + vec3(0.0, 2.0, 4.0) + 0.3 * gT); }

/** The height of the metal over p, its broad waves only: all that the ray needs. */
float pmHeight(vec3 p) {
    vec3 q = pmBent(p);
    float s = 0.0;
    float s2 = 0.0;
    for (int j = 0; j < PM_WAVES; j++) {
        if (gW[j] <= 0.0) break;
        float x = dot(q, gK[j]);
        s += gW[j] * cos(x + gP[j]);
        s2 += gW[j] * cos(1.61803 * x - gP[j]);
    }
    if (gPetal.x > 0.0) s = mix(s, pmRosette(p, 0.0).w, pmShare(p));
    float d = length(p.xz) - gRing;
    return pmCrown(p) * (pmRise(s) + 0.30 * gScale2 * (1.0 - gShell) * s2) + 0.10 * gRingK * exp(-5.0 * d * d);
}

/**
 * All the waves at p with their slope. Out: the metal's slope as a vector; s the first scale, all_ every scale; rough
 * how much of the slope is too fine for a pixel of width foot; turn how fast the slope itself changes.
 */
vec3 pmSlope(vec3 p, float foot, float flutes, out float s, out float all_, out float rough, out float turn) {
    vec3 q = pmBent(p);
    vec3 g1 = vec3(0.0), g2 = vec3(0.0);
    s = 0.0;
    float s2 = 0.0;
    float k1 = length(gK[0]);
    float see2 = gScale2 * (1.0 - 0.6 * exp(-0.8 * dot(p.xz, p.xz)) * step(0.001, gPetal.x)) * exp(-0.30 * pow(k1 * 1.618 * foot, 2.0));
    float see3 = gScale3 * exp(-0.30 * pow(k1 * 4.236 * foot, 2.0));
    for (int j = 0; j < PM_WAVES; j++) {
        if (gW[j] <= 0.0) break;
        float x = dot(q, gK[j]);
        vec3 a = vec3(x, 1.61803 * x, 4.23607 * x) + vec3(1.0, -1.0, 2.0) * gP[j];
        vec3 c = cos(a), n = sin(a);
        s += gW[j] * c.x;
        s2 += gW[j] * (see2 * c.y + see3 * c.z);
        g1 -= gK[j] * gW[j] * n.x;
        g2 -= gK[j] * gW[j] * (1.61803 * see2 * n.y + 4.23607 * see3 * n.z);
    }
    if (gPetal.x > 0.0) {
        vec4 rose = pmRosette(p, foot);
        float mine = pmShare(p);
        s = mix(s, rose.w, mine);
        g1 = mix(g1, rose.xyz, mine);
    }
    // In the shell the finer waves ride on the crests alone, and leave the hollows still.
    float ride = mix(1.0, smoothstep(-0.35, 0.65, s), gShell);
    s2 *= ride;
    g2 *= ride;
    gFine = s2;
    all_ = s + s2;
    vec3 ga = g1 + g2;
    float crown = pmCrown(p);
    // The flutes: one to each level of the wave, closer toward the crests.
    float per = 3.5 + 3.0 * all_;
    float dl = PM_TAU * (3.5 + 6.0 * all_);
    float fine = abs(dl) * length(ga) * foot;
    float seeF = exp(-0.9 * fine * fine);
    // On the crests alone: on the steep walls and at their feet they would only cut the mirror into combs.
    float wall = crown * pmRiseSlope(s) * length(g1);
    float share = 0.62 * flutes * exp(-8.0 * wall * wall) * smoothstep(0.30, 0.75, all_) * (0.02 + 0.98 * smoothstep(0.0, 0.5, crown / max(gAmp, 0.01) - 0.2));
    float l = -sin(PM_TAU * per * all_) * share * seeF * 0.42 / (1.0 + 0.35 * length(ga));
    rough = 0.05 * (1.0 - seeF) * share + 0.8 * foot * share * seeF * 0.42 * abs(dl) * dot(ga, ga) / (1.0 + 0.35 * length(ga));
    vec3 o = p.xz == vec2(0.0) ? vec3(0.0) : vec3(p.x, 0.0, p.z) / length(p.xz);
    float d = length(p.xz) - gRing;
    float k2 = gPetal.w * gPetal.w;
    turn = crown * (pmRiseSlope(s) * k2 * (0.35 + 0.65 * abs(s)) + 13.6 * gRidge * exp(3.6 * (s - 1.0)) * dot(g1, g1) + 0.30 * see2 * 2.618 * k1 * k1 * 0.4);
    return crown * pmRiseSlope(s) * g1 + 0.30 * crown * g2 + l * ga - o * 1.0 * gRingK * d * exp(-5.0 * d * d);
}

/** The sky: deep darks, thin bright bands, a few that burn with colour. `soft` is how wide a patch of it is seen. */
vec3 pmSky(vec3 d, float soft, float hat, float tone) {
    vec3 w = d * 1.5 * (1.0 - 0.45 * uBackLayer);
    for (int i = 0; i < 3; i++) w += (0.20 + 0.5 * gBend) * sin(w.yzx * (1.7 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + vec3(0.31, -0.23, 0.19) * gT);
    // Leant over, so that no band closes on itself.
    float v = 1.35 * w.y + 0.75 * w.x - 0.55 * w.z + 1.6 * d.y + 0.13 * gT;
    float n = floor(v);
    float f = v - n;
    float s = clamp(soft * 3.4, 0.0, 1.0);
    // One slow ramp to a band, that ends in a hard bright edge; between, darkness.
    float edge = smoothstep(1.0, 0.90 - 0.6 * s, f);
    float ramp = f * f * edge;
    float pick = 0.5 + 0.5 * sin(2.4 * n + 0.8 + 2.2 * w.z);
    vec3 hue = pmInk(0.06 + 0.62 * pick + 0.3 * uEscapeColor * (pick - 0.5));
    vec3 silver = mix(vec3(0.80, 0.90, 1.0), pmInk(0.12), 0.22);
    vec3 dye = pmInk(0.25 + 0.42 * sin(1.3 * w.x + 0.9 * w.y + 0.13 * gT));
    // By turns a band of colour and a band of silver.
    float white = mod(n, 3.0) < 0.5 ? 0.9 : 0.05;
    vec3 c = pmInk(0.10) * 0.05 + mix(hue, mix(silver, dye, 0.55) * 0.8, 0.85 * white) * ramp * 1.7;
    // Measured across the seam between two bands, so that however wide it grows it has no torn side.
    float off = abs(fract(f - 0.40) - 0.5);
    float line = exp(-pow(off / (0.035 + 0.6 * s), 2.0)) * 0.035 / (0.035 + 0.35 * s);
    c += silver * line * (1.0 + 0.7 * hat);
    // Finer bands, streaming within the great ones.
    float u = 3.0 * v + 1.3 * w.z + 2.4 * sin(2.3 * w.x - 1.1 * w.z + 0.17 * gT);
    float fu = abs(fract(u) - 0.5) * 2.0;
    float su = clamp(5.0 * s, 0.0, 1.0);
    float thin = mix(smoothstep(0.80 - su, 0.98, fu), 0.14, su);
    c += mix(silver, dye, 0.85) * thin * 0.34 * smoothstep(0.15, 0.7, f) * edge;
    // A long cold window low over the shore.
    float y = d.y - 0.10 - 0.05 * w.x;
    c += silver * 0.85 * exp(-y * y / (0.0011 + 0.25 * s * s)) * 0.033 / (0.033 + 0.5 * s);
    float r = (1.0 - d.y) * 3.2 - gRing;
    c *= 1.0 + 1.2 * gRingK * exp(-3.0 * r * r);
    return c * mix(0.75, 1.55, tone);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = clamp(max(neonSparkle(), 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    vec3 clock = uSoundTimeSped;
    float t = 0.6 * clock.x + 0.4 * clock.y;
    gT = t;

    // Two or three hues: neighbours, and one from across.
    float tone = 0.9 * (k3 - 0.5) + 0.012 * t + 0.16 * SND_SECTION_GLIDE + 0.03 * climb + 0.08 * SND_CHORD_HUE + 0.55 * drop;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        // To and fro between rose and cyan by way of violet and blue, never by olive or green; it lingers at the ends, where
        // the hue from across is farthest: blue against the rose, violet against the cyan.
        float turn_ = smoothstep(0.15, 0.85, abs(fract(0.60 * (tone + 0.16 * x * smoothstep(1.0, 0.86, x)) + 0.72) * 2.0 - 1.0));
        float across_ = smoothstep(0.40, 0.56, x) * smoothstep(1.0, 0.86, x);
        float h = mix(0.49, 0.91, turn_) + across_ * mix(0.34, -0.33, turn_);
        // In the shell always the two ends together: cyan and blue, and rose across from them.
        h = mix(h, 0.84 + 0.06 * sin(PM_TAU * tone) + 0.10 * x * (1.0 - across_) - 0.34 * across_, smoothstep(0.0, 1.0, drop));
        vec3 c = 0.5 + 0.5 * cos(PM_TAU * (vec3(0.55, 0.90, 0.20) + h));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), h);
    }

    // The order of the symmetry, 4, 5 or 6 and one more to a bar of the build: each new wave comes in as the others
    // make room for it round the half turn.
    float order = 5.0 + sin(1.9 * SND_SECTION_GLIDE + 0.12 * t) + min(climb, 4.0) * 0.75 + 2.0 * clamp(uFormula, 0.0, 1.0) + 1.5 * neonForm();
    order = mix(order, 5.0, drop);
    order = clamp(order, 4.0, 9.0);
    // It dwells where the count is whole.
    float whole = floor(order);
    order = whole + smoothstep(0.25, 0.75, order - whole);
    gPetal = vec4(0.72, whole, order - whole, 0.0);
    float shell = smoothstep(0.0, 1.0, drop);
    gShell = shell;
    float freq = mix(1.4, 4.6, k5) * mix(1.0, 1.15, drop) * (1.0 + 0.08 * sin(0.4 * t));
    // In the shell the pace is the one that puts a crest of all the waves on every fivefold axis.
    freq = mix(freq, 14.05 / 2.433 * (1.0 + 0.02 * sin(0.4 * t)), shell);
    gPetal.w = 1.55 * freq * mix(1.0, 0.82, shell);
    gHeart = 2.433 * shell;
    float up = 0.4472 * smoothstep(0.0, 1.0, drop);
    float across = sqrt(1.0 - up * up);
    float sum = 0.0;
    for (int j = 0; j < PM_WAVES; j++) {
        float fj = float(j);
        float w = clamp(order - fj, 0.0, 1.0);
        float a = 0.5 * PM_TAU * fj / order  + 0.07 * t + 0.012 * snare * sin(2.4 * fj);
        // In the shell five of them stand on the upper axes of an icosahedron and the sixth straight up.
        a = mix(a, a + 0.5 * PM_TAU * fj / 5.0, smoothstep(0.0, 1.0, drop));
        gK[j] = freq * vec3(cos(a) * across, up, sin(a) * across);
        if (j == 5 && drop > 0.0) { gK[j] = mix(gK[j], vec3(0.0, freq, 0.0), smoothstep(0.0, 0.3, drop)); w = max(w, drop); }
        gW[j] = w;
        sum += w;
        // At rest the phases are nought and all is one star about the middle; they swing out of it and come home.
        gP[j] = (0.25 + 2.6 * k2 * k2) * sin((0.35 + 0.8 * k2) * t * (0.31 + 0.07 * fj) + 2.4 * fj) * (0.6 + 0.4 * sin(0.23 * t)) + 0.35 * mids * k2 * sin(2.4 * fj);
        // The shell's own star is about its middle, and is kept whole.
        gP[j] = mix(gP[j], 0.0, shell);
    }
    for (int j = 0; j < PM_WAVES; j++) gW[j] /= sum;

    gScale2 = 0.30 + 0.40 * k1 + 0.10 * drop;
    gScale3 = (0.05 + 0.22 * drop) * k1 + 0.28 * clamp(uFractal, 0.0, 1.0);
    gBend = 0.04 + 0.35 * neonFlow() + 0.30 * neonChaos();
    gAmp = (0.36 + 0.04 * pulse * bass + 0.05 * climb * (1.0 - drop)) * mix(0.55, 1.5, k4) * mix(1.0, 0.20, drop);
    gRidge = clamp(0.45 + 0.12 * climb + 0.9 * (k4 - 0.5), 0.0, 1.0) * (1.0 - drop);
    gWide = mix(1.9, 2.8, clamp(uFrontLayer, 0.0, 1.0)) * (1.0 + 0.10 * climb) * (1.0 + 0.25 * drop);
    gSecond = 0.9 * clamp(uSpawn, 0.0, 1.0);
    gRing = 5.0 * (1.0 - kick);
    gRingK = pulse * smoothstep(0.02, 0.35, kick) * mix(0.42, 0.4, drop) * (1.0 - 0.10 * min(climb, 5.0));

    // The lake is the floor of a sphere: so wide that it is flat, and in the drop close about us.
    float curl = 0.011 + 0.006 * climb * (1.0 - drop) + 0.40 * drop * drop * (3.0 - 2.0 * drop);
    gR = 1.0 / curl;
    gMid = vec3(0.0, gR, 0.0);

    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float way = 0.24 * t + 1.1 * SND_SECTION_GLIDE + 0.3 * clamp(uCamPos.x, -1.0, 1.0);
    float dist = (3.0 + 0.45 * sin(0.36 * t)) * mix(1.35, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 - 0.3 * uCamDolly);
    float high = 3.05 + 0.40 * sin(0.31 * t + 1.0) + 0.08 * climb;
    vec3 ro = vec3(sin(way) * dist, high, cos(way) * dist);
    vec3 ta = vec3(0.0, 0.10, 0.0);
    vec3 in_ = vec3(0.55 * sin(0.4 * t), 2.05 + 0.35 * cos(0.33 * t), 0.55 * cos(0.4 * t));
    float turn = 0.31 * t + way;
    float lift = 1.32 + 0.20 * sin(0.27 * t + 0.6);
    ro = mix(ro, in_, drop);
    ta = mix(ta, in_ + 2.0 * vec3(-sin(turn) * cos(lift), sin(lift), -cos(turn) * cos(lift)), drop);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(mix(vec3(0.10 * sin(0.4 * t), 1.0, 0.0), vec3(0.95, 0.75, 0.45), drop), fw));
    float focal = uCamFocal * mix(1.0, mix(0.72, 0.46, k5), drop);
    vec3 rd = normalize(mat3(rt, cross(fw, rt), fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.0 / (uResolution.y * focal);

    // To the highest the metal can stand, at one step; then along the waves.
    float most_ = gAmp * (1.26 + gSecond) * 1.0 + 0.10 * gRingK;
    vec3 oc = ro - gMid;
    float b = dot(oc, rd);
    float cc = dot(oc, oc);
    float inner = gR - most_;
    float h0 = b * b - cc + inner * inner;
    float tt = h0 > 0.0 ? max(-b + sqrt(h0), 0.02) : 0.02;
    float lowest = gR + 0.45 * gAmp * (1.26 + gSecond);
    float tEnd = -b + sqrt(max(b * b - cc + lowest * lowest, 0.0));
    float far = 26.0;
    bool hit = tt < far;
    vec3 p = ro + rd * tt;
    float lost = 0.0;   // where the steps ran out before the metal was met
    if (hit) {
        int steps = int(min(uSteps * 0.8, float(PM_STEPS)));
        // The steeper the walls, the shorter the steps.
        float ease = 0.75 / sqrt(1.0 + pow(0.45 * gAmp * (1.0 + 2.2 * gRidge) * gPetal.w, 2.0));
        float before = tt;
        float above = most_;
        float below = 0.0;
        float after = tt;
        int close = 0;
        lost = 1.0;
        for (int i = min(int(uLife), 0); i < PM_STEPS + 6; i++) {
            p = ro + rd * tt;
            float d = gR - length(p - gMid) - pmHeight(p);
            if (close == 0) {
                // On to the change of sign, always.
                lost = clamp(d / (0.03 * tt), 0.0, 1.0);
                if (i >= steps || tt > far) break;
                if (d > 0.0) {
                    before = tt;
                    above = d;
                    tt += max(d * ease, 0.006 * tt);
                    continue;
                }
                lost = 0.0;
            }
            // Then in upon it from both sides, by the chord and by halves in turn.
            if (d > 0.0) { before = tt; above = d; } else { after = tt; below = d; }
            if (++close > 6) break;
            tt = (close & 1) == 1 ? mix(before, after, clamp(above / max(above - below, 1e-6), 0.05, 0.95)) : 0.5 * (before + after);
        }
        p = ro + rd * tt;
    }

    vec3 col;
    vec3 look = rd;
    vec3 n = -rd;
    float soft = px, s = 0.0, all_ = 0.0, tint = 1.0, again = 0.0, ndv = 1.0, foot = 0.0, steep = 0.0;
    float crest = 0.0, crestBy = 1.0, ripple = 0.0;
    if (hit) {
        vec3 nb = normalize(gMid - p);
        float rough, turn;
        foot = px * tt / max(sqrt(abs(dot(nb, rd))), 0.12);
        vec3 g = pmSlope(p, foot, k1 * mix(0.8, 0.03, drop), s, all_, rough, turn);
        g -= nb * dot(g, nb);
        // Far off the waves flatten to a mirror.
        float calm = mix(0.22, 1.0, exp(-0.17 * max(tt - 3.2, 0.0) * max(tt - 3.2, 0.0) * (1.0 - drop)));
        g *= calm * (1.0 + 1.2 * drop);
        crest = gCrest;
        crestBy = max(gCrestBy, 0.5);
        ripple = gFine;
        n = normalize(nb - g);
        ndv = -dot(n, rd);
        if (ndv < 0.02) { n = normalize(n + rd * (ndv - 0.04)); ndv = 0.04; }
        look = reflect(rd, n);
        // What is thrown down strikes the metal again and comes up.
        float down = dot(look, nb);
        again = smoothstep(0.02, -0.12, down);
        look -= 2.0 * min(down, 0.0) * nb;
        soft = 0.016 + rough + 2.2 * foot * freq * (0.6 + 2.0 * length(g));
        // Steep metal is seen as brushed silver, so the flutes read as form and not as a tangle of sky.
        steep = smoothstep(0.35, 1.7, length(g)) * (1.0 - 0.6 * drop);
        // How far apart two neighbours' mirrored rays fly is how much sky a pixel holds.
        float gg = 1.0 + dot(g, g);
        soft += min(1.6 * px * tt / max(ndv, 0.10) * calm * turn / gg, 0.7);
        soft += 0.20 * steep + 0.10 * smoothstep(4.5, 9.0, tt);
        if (drop > 0.01) {
            // The shell sees itself: on to the far wall, and off that.
            float b2 = dot(p - gMid, look);
            float c2 = dot(p - gMid, p - gMid) - gR * gR;
            vec3 p2 = p + look * (-b2 + sqrt(max(b2 * b2 - min(c2, 0.0), 0.0)));
            vec3 nb2 = normalize(gMid - p2);
            float s2, a2, r2, t2;
            vec3 g2 = pmSlope(p2, foot * 2.0 + 0.16, 0.0, s2, a2, r2, t2);
            g2 -= nb2 * dot(g2, nb2);
            vec3 look2 = reflect(look, normalize(nb2 - g2));
            look = normalize(mix(look, look2, 0.22 * smoothstep(0.1, 0.8, drop)));
            soft += (0.03 + 0.25 * min(foot * t2, 0.6)) * drop;
            tint = mix(1.0, 0.75 + 0.5 * smoothstep(-0.3, 0.5, s2), drop);
        }
    }
    vec3 sky = pmSky(look, soft, hat, k3);
    col = sky;
    if (hit) {
        float fr = pow(1.0 - clamp(ndv, 0.0, 1.0), 5.0);
        float rise = pmCrown(p) * pmRise(s) / max(gAmp, 0.01);
        float ao = mix(mix(0.62, 0.25, clamp(uShadow, 0.0, 1.0)), 1.0, smoothstep(-0.25, 0.5, all_)) * (1.0 - 0.45 * again);
        // Dark metal in the troughs, silver on the crests.
        vec3 metal = mix(pmInk(0.10) * 0.55 + 0.25, vec3(0.95, 0.98, 1.0), 0.45 + 0.4 * smoothstep(0.0, 0.6, all_));
        col = sky * mix(metal, vec3(1.0), fr) * ao * tint * mix(0.85, 1.45, k3);
        vec3 lamp = normalize(vec3(-rd.z, 1.1, rd.x));
        float lit = max(dot(n, lamp), 0.0);
        col += steep * (pmInk(0.14) * 0.10 + mix(pmInk(0.20), vec3(0.85, 0.93, 1.0), 0.55) * 0.75 * lit * lit * lit + pmInk(0.68) * 0.55 * pow(max(dot(n, normalize(vec3(rd.z, 0.35, -rd.x))), 0.0), 3.0));
        // The notes: each class has flutes of its own, and they shine from within.
        float per = (3.5 + 3.0 * all_) * all_;
        float cls = mod(floor(per + 0.5), 12.0);
        float note = sndChroma(cls) * live;
        float at = abs(per - floor(per + 0.5));
        float wide = 0.07 + 1.5 * foot * freq * (3.5 + 6.0 * abs(all_)) * 0.5;
        float ring = 0.07 / wide * smoothstep(wide, 0.0, at);
        float crown = smoothstep(0.1, 0.8, pmCrown(p) / max(gAmp, 0.01) - 0.15);
        col += pmInk(0.62 + 0.10 * all_) * ring * (0.10 + 1.1 * note * note * pulse) * (0.25 + 0.75 * max(crown, drop)) * k1 * 1.6;
        if (drop > 0.01) {
            // In the shell each crest is lit from both sides, one hue within and the other without, and dark between; the
            // finer waves cut the band, and along the ridge itself runs a sharp bright line with a rim to either side.
            float side = smoothstep(-0.9, 0.9, crest);
            float band = 0.5 + 0.5 * cos(crest);
            float cut = 0.55 + 0.9 * smoothstep(-0.12, 0.30, ripple);
            vec3 two = mix(pmInk(0.16), pmInk(0.68), side);
            vec3 inShell = col * (0.35 + 0.9 * band) + two * (0.05 + 0.42 * band * band) * cut;
            float w = 0.010 + 1.1 * foot;
            float ridge = 0.010 / w * exp(-pow(crest / crestBy / w, 2.0));
            float rims = 0.010 / w * exp(-pow((abs(crest) - 1.05) / crestBy / w, 2.0));
            float hair = smoothstep(0.05 + 3.0 * foot, 0.0, abs(ripple - 0.10)) * band * band / (1.0 + 25.0 * foot);
            inShell += vec3(0.92, 0.97, 1.0) * ridge * (0.9 + 0.6 * hat) + mix(pmInk(0.68), pmInk(0.16), side) * (rims * 0.8 + hair * 0.35);
            col = mix(col, inShell, drop);
        }
        float d = length(p.xz) - gRing;
        col += pmInk(0.64) * gRingK * 0.45 * exp(-9.0 * d * d) * (0.3 + fr + 0.7 * max(dot(n, normalize(vec3(-p.x, 1.0, -p.z))), 0.0));
        // Haze on the far shore.
        float fog = 1.0 - exp(-0.0025 * tt * tt * (1.0 - drop));
        col = mix(col, pmInk(0.12) * 0.22 + 0.05, max(fog * 0.8, lost));
    }
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.5), 0.0);
    col *= 3.0 * neonGlow();
    float top = max(max(col.r, col.g), max(col.b, 1e-4));
    col *= (1.0 - exp(-top)) / top;
    fragColor = vec4(grade(col), 1.0);
}
