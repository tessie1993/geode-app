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
//#include lib_shade

// Fold Twin: two dragons that fit into each other, and trade the ground between them.
//
// Shape and fractal family: dragon curves, paper folded in half again and again and opened out. Such curves fill the
// plane: laid side by side, two kinds in turn, they run along every edge of a grid once and lock together along coasts
// that never get smooth. Here they stand up as walls out of a bed of fire. Where one twin rises the other sinks, in waves
// along their length, and as the curve comes back beside itself at every size, so do the cliffs. Over them hangs a
// toothed ribbon that is the same dragon, folded six times less; cut into walls and ribbon is the same again, smaller.
//
// Music
//   bars         one fold is folded the other way, and the whole pattern runs over into another; the eye moves on
//   bass         the walls stand higher, the ribbon broadens, the bed burns
//   kick         a ring runs out under the pattern and lifts it, and lights race along the walls
//   snare        the walls snap thin, and the fire shows between them
//   notes        every forty-eighth part of a dragon is a note, and lights when it sounds
//   mids         carry the sheet along and sway it
//   hats, treble the thread on the back of the walls, the ribbon's teeth and carving, the dragon in the sky
//   pitch        how high the ribbon hangs
//   build        bar by bar an upper twin comes down, the exact mould of the lower, and the eye looks up between them
//   drop         the sheet rolls up into a great carved column with the ribbon wound about it, and the mould is flung
//                out into a wall round everything
//
// Knobs: 0 PULSE how hard the music strikes; 1 TEXTURE from smooth walls to small dragons and teeth on teeth; 2 FLOW
// from straight to swaying; 3 TONE from black with burning lines to full enamel; 4 BUILD from an inlay to towers;
// 5 SPACE from low among the walls to high over them.
// Morph pushes the waves along, Warp sways the sheet, Turbulence stirs fire and sky and roughens the heights, Formula
// folds the paper by another rule, Spawn sends out more lights, Fractal deepens teeth, heights and carving, the layers
// broaden the ribbon and the sky's dragon, Life opens small copies, Soft shadows and Escape colour do as they say.
//
// Cost: at most 88 steps of one strand (two during a refolding, one more near the ribbon), 8 more at the hit, and one
// strand for the carving; no noise, no texture. Written from scratch.

#define W_TAU 6.2831853
#define W_RATE(k) (W_TAU * float(k) / 7100.0)
#define W_STEPS 96
#define W_INKS 24
#define W_LEVELS 11
#define W_LONG 2048.0
#define W_KEY vec3(0.4851, 0.7276, -0.4851)

vec3 gInk[W_INKS];
float gPulse;
float gKick;
float gSnare;
float gHat;
float gBass;
float gMid;
float gTre;
float gStep;
float gHue;
float gBody;
float gEdge;
float gWave;
float gWaveUp;
float gPitch;
float gTide;
float gStir;

/** Which way the paper is folded at each size, before and after the bar's refolding, and how far that has got. */
int gFoldA;
int gFoldB;
float gRefold;
/** How sharply the world is rolled up, where the eye is over the sheet, the way up to the upper twin. */
float gRoll;
vec2 gOver;
float gGap;
float gHigh;
float gDeep;
float gWide;
float gShare;
float gPixel;
float gHeat;
float gStride;
/** The rope: how high it hangs, how far it rises and dips, how thick it is. */
vec3 gRope;
float gRopeSide;
/** How far the waves are pushed on, how high the small ones are, how far the sheet sways, how deep it is cut. */
float gForm;
float gSmall;
float gSway;
float gCut;
float gSpread;
vec3 gEye;

/** What the last strand was: how far along its dragon (0 to 1), which twin, how far from the middle of the strand. */
float gAlong;
float gTwin;
float gOff;
float gLinks;
/** The last reading: its top, along, twin; and 0 a strand of the lower twin, 1 of the upper, 2 the bed. */
vec4 gLast;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}

float saw(float x) { return abs(fract(x) - 0.5) * 2.0; }

/**
 * The strand of dragon curve that passes nearest p. Dragon curves fill the plane: they run along every edge of the
 * grid once, and turn at every crossing. Which way they turn there, and how far along its curve an edge lies, is read
 * by folding the paper up again: pairs of edges into one, as many times as it was folded, each time on a grid turned
 * by an eighth and larger by a root of two.
 */
void strand(vec2 p, int fold, int up) {
    vec2 vf = floor(p + 0.5);
    vec2 q = p - vf;
    ivec2 v = ivec2(vf);
    ivec2 n = v;
    int t = 0;
    for (int j = 0; j < W_LEVELS; j++) {
        t ^= n.x ^ (fold >> (j + up));
        if (((n.x + n.y) & 1) == 1) break;
        n = ivec2(n.x + n.y, n.y - n.x) / 2;
    }
    t &= 1;
    float side = t == 0 ? q.x + q.y : q.x - q.y;
    float sg = side > 0.0 ? 1.0 : -1.0;
    vec2 c = 0.5 * sg * vec2(1.0, t == 0 ? 1.0 : -1.0);
    vec2 o = q - c;
    // From the edge along x to the edge along y.
    float f = atan(abs(o.x), abs(o.y)) / (0.25 * W_TAU);
    ivec2 a = v;
    ivec2 b = v + ivec2(int(sg), 0);
    int odd = (v.x + v.y) & 1;
    if (odd == 1) { ivec2 s = a; a = b; b = s; }
    int g = 0;
    for (int j = 0; j < W_LEVELS; j++) {
        if (j + up >= W_LEVELS) break;
        ivec2 d = a - b;
        ivec2 e = b + ((((b.x ^ (fold >> (j + up))) & 1) == 0) ? d.yx : -d.yx);
        a = ivec2(a.x + a.y, a.y - a.x) / 2;
        b = ivec2(e.x + e.y, e.y - e.x) / 2;
        int far = (a.x + a.y) & 1;
        g |= far << (j + up);
        if (far == 1) { ivec2 s = a; a = b; b = s; }
    }
    g ^= g >> 1; g ^= g >> 2; g ^= g >> 4; g ^= g >> 8;
    g >>= up;
    gTwin = float((a.x - b.x) & 1);
    float way = (g & 1) == odd ? -1.0 : 1.0;
    // Left or right of the way it runs.
    gOff = (length(o) - 0.5) * (t == 0 ? -way : way);
    gAlong = (float(g) + 0.5 + way * f) * float(1 << up) / W_LONG;
}

/** From the world to the sheet, rolled up round the eye (gRoll over 0) or away from it: x and z along it, y off it; w what a length there is worth here. */
vec4 unroll(vec3 p) {
    float R = 1.0 / abs(gRoll);
    float s = sign(gRoll);
    vec2 o = vec2(p.x, R - s * p.y);
    float r = length(o);
    return vec4(atan(o.x, o.y) * R + gOver.x, s * (R - r), p.z + gOver.y, r / R);
}

/** How high a strand stands: the twins rise and sink in turn along their length, in waves within waves. */
float stand(float u, float twin) {
    float a = W_TAU * (2.0 * u - 0.11 * gTide) + 3.1416 * twin + gForm;
    float b = W_TAU * (13.0 * u + 0.17 * gTide) + 2.0 * twin;
    return gHigh * (sin(a) + gSmall * sin(b) * (1.0 - smoothstep(0.03, 0.12, gPixel)));
}

float slab(float e, float v) {
    vec2 k = vec2(e, v) + 0.07;
    return length(max(k, 0.0)) + min(max(k.x, k.y), 0.0) - 0.07;
}

/** How far one can go before one has sunk or risen by v, at slope c, in a world rolled up by gRoll. */
float fall(float v, float c) {
    v = max(v, 0.0);
    return 2.0 * v / (c + sqrt(c * c + 2.0 * abs(gRoll) * v) + 1.0e-4);
}

/** How near the pattern is, and in gStride how far one may go along dir before anything can be met. */
float map(vec3 w, vec3 dir) {
    vec4 s = unroll(w);
    s.xz += gSway * sin(0.19635 * s.zx + vec2(0.0, 1.7) + 0.3 * gTide);
    float top = 0.0;
    float e = 0.0;
    vec4 mark = vec4(0.0);
    float side = 0.0;
    float rope = abs(s.y - gRope.x) - gRope.y - gRope.z;
    float ropeMark = 0.0;
    bool near = rope < 0.7;
    for (int i = 0; i < 3; i++) {
        float part = i == 0 ? gRefold : i == 1 ? 1.0 - gRefold : 0.0;
        if (i < 2 ? part <= 0.0 : !near) continue;
        // The rope is the same dragon folded six times less, so eight times as large and a quarter turned.
        strand(i < 2 ? s.xz : 0.125 * vec2(-s.z, s.x), i == 1 ? gFoldA : gFoldB, i < 2 ? 0 : 6);
        if (i == 2) {
            float at = gAlong * W_LONG / 64.0;
            vec2 c = vec2(8.0 * gOff, s.y - gRope.x - gRope.y * sin(W_TAU * (0.5 * at - 0.2 * gTide)));
            // Flat, wound about its own length, its edges toothed and the teeth toothed; thin where it would come at the eye.
            float shy = smoothstep(2.0, 6.0, length(w - gEye));
            c = turn(W_TAU * 0.5 * at + 0.4 * gTide) * c;
            float tooth = saw(6.0 * at) + gCut * (0.45 * saw(18.0 * at) + 0.2 * saw(54.0 * at));
            float broad = gRope.z * shy * (0.72 + 0.34 * tooth);
            rope = length(max(vec2(abs(c.x) - broad, abs(c.y) - 0.10 * shy * (1.15 - abs(c.x) / max(broad, 0.05))), 0.0)) - 0.03 * shy;
            rope = (shy <= 0.0 ? max(rope, 0.5) : rope) * 0.6;
            ropeMark = at;
            gRopeSide = c.x / max(broad, 0.05);
            break;
        }
        top += part * stand(gAlong, gTwin);
        e += part * abs(gOff);
        if (part >= 0.5) { mark = vec4(0.0, gAlong, gTwin, 0.0); side = gOff; }
    }
    float on = length(s.xz - gOver) - gWave;
    top += 0.9 * gWaveUp * exp(-0.5 * on * on);
    float wide = mix(gWide, 0.21, smoothstep(0.10, 0.4, gPixel));
    e -= wide;
    float roof = (1.0 + gSmall) * gHigh + 0.9 * gWaveUp;
    float lo = s.y - top;
    float hi = top + gGap - s.y;
    // One twin is a rounded wall, the other goes up in steps.
    float slim = e + 0.075 * mark.z;
    float d = min(slab(slim, min(lo, hi)), slab(e, min(lo, hi) + 0.45));
    float bed = min(s.y + gDeep, gGap + gDeep - s.y);
    mark.x = top;
    mark.w = hi < lo ? 1.0 : 0.0;
    // Everything here stands upright, so what counts is how fast the way leads sideways, and how fast up or down.
    vec2 o = vec2(w.x, w.y - 1.0 / gRoll);
    float climb = abs(dot(dir.xy, o) / length(o));
    float run = (sqrt(max(1.0 - climb * climb, 0.0)) + 0.02) / s.w * (1.0 + 0.21 * gSway);
    float own = max((e + 0.01) / run, fall(min(lo, hi), climb));
    float other = max((e > 0.0 ? 0.9 * e : 0.41 - 2.0 * wide - e) / run, fall(min(s.y - roof, gGap - roof - s.y), climb));
    float go = min(min(own, max(other, 0.03 + 1.5 * gPixel)), fall(bed, climb));
    go = min(go, near ? rope : fall(rope - 0.6, climb));
    if (bed < d) { d = bed; mark.w = 2.0; }
    if (near && rope < d) { d = rope; mark.w = 3.0; mark.y = ropeMark; }
    gStride = max(go, max(d, 0.0) * 0.4 * min(s.w, 1.0)) * 0.95;
    gLast = mark;
    gLinks = side;
    return d * min(s.w, 1.0) * 0.92;
}

void setup() {
    for (int i = 0; i < W_INKS; i++) {
        vec3 c = pal(float(i) / float(W_INKS));
        float l = dot(c, vec3(0.3, 0.6, 0.1));
        c = max(mix(vec3(l), c, 1.12), 0.0);
        gInk[i] = c * mix(c, vec3(1.0), 0.15);
    }
    float k3 = clamp(uKnob[3], 0.0, 1.0);
    gBody = k3 < 0.5 ? mix(0.12, 1.0, 2.0 * k3) : mix(1.0, 1.6, 2.0 * k3 - 1.0);
    gEdge = k3 < 0.5 ? mix(2.6, 1.0, 2.0 * k3) : 1.0;
    float drive = clamp(SND_DRIVE * 1.4, 0.0, 1.0);
    gPulse = 2.0 * uKnob[0] * drive;
    gKick = clamp(sndShaped(SND_KICK_ENV), 0.0, 1.0);
    gSnare = clamp(sndShaped(SND_SNARE_ENV), 0.0, 1.0) * gPulse;
    gHat = clamp(sndShaped(SND_HAT_ENV), 0.0, 1.0) * gPulse;
    gBass = clamp(sndLevel(SND_BASS_ATT) - 0.5, -0.4, 0.6) * gPulse;
    gMid = clamp(sndLevel(SND_MID_ATT) - 0.5, -0.4, 0.8) * gPulse;
    gTre = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) * gPulse;
    gPitch = clamp(SND_PITCH_HEIGHT, 0.0, 1.0) - 0.4;
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float ease = smoothstep(0.0, 0.42, ph);
    gStep = max(SND_BAR_COUNT + ease - 1.0, 0.0);
    bool build = abs(SND_SECTION_STATE - 2.0) < 0.5;
    bool drop = abs(SND_SECTION_STATE - 3.0) < 0.5;
    float bars = SND_SECTION_BARS + ph;
    float climb = SND_CLIMB;
    float shut = 1.0 - exp(-0.55 * climb);
    float open = SND_IN_DROP;

    gHue = 0.10 + 0.03 * gStep + 0.5 * neonKnob(3) + 0.35 * open;
    gWave = 26.0 * (1.0 - gKick);
    gWaveUp = gKick * gPulse;
    gStir = 0.15 + 1.0 * uKnob[2] + 0.4 * neonFlow() + 0.4 * neonChaos();
    gTide = 0.40 * SND_MID_TIME + 0.25 * SND_BASS_TIME + uTime * W_RATE(110);

    int bar = int(max(SND_BAR_COUNT, 0.0) + 0.5);
    int m = bar ^ (bar >> 1);
    int l = (bar + 1) ^ ((bar + 1) >> 1);
    gFoldA = ((m & 1) << 3) | ((m & 2) << 5) | ((m & 4) >> 1) | ((m & 8) << 2) | ((m & 16) >> 4) | (m & 32) << 3;
    gFoldB = ((l & 1) << 3) | ((l & 2) << 5) | ((l & 4) >> 1) | ((l & 8) << 2) | ((l & 16) >> 4) | (l & 32) << 3;
    gRefold = ease;

    float formula = clamp(uFormula, 0.0, 1.0);
    int other = ((1 << int(11.0 * formula + 0.5)) - 1) & 0x555;
    gFoldA ^= other;
    gFoldB ^= other;
    gForm = 3.0 * neonForm();
    gSmall = 0.20 + 0.44 * uKnob[1] + 0.25 * clamp(uFractal, 0.0, 1.0) + 0.3 * neonChaos();
    gSway = 2.4 * uKnob[2] * uKnob[2] + 1.6 * neonFlow() + 0.5 * gMid;
    gCut = 2.0 * uKnob[1] * (1.0 + 0.5 * clamp(uFractal, 0.0, 1.0));
    gSpread = 1.0 + 3.0 * clamp(uSpawn, 0.0, 1.0);
    gHigh = mix(0.25, 2.55, uKnob[4]) * (1.0 + 0.35 * gBass);
    gDeep = 0.9 + 1.5 * mix(0.25, 2.55, uKnob[4]);
    gWide = 0.135 - 0.055 * clamp(gSnare, 0.0, 1.2);
    // Rolled: a whole number of the pattern's own repeats round, so that it closes without a seam.
    gRoll = mix(W_TAU / 192.0, -W_TAU / 64.0, open);
    if (abs(gRoll) < 1.0e-3) gRoll = 1.0e-3;
    gGap = mix(mix(36.0, 6.2 + 1.6 * gHigh, shut), 28.0, open);
    gOver = vec2(3.0 * gStep, 5.0 * gStep + 0.5 * SND_MID_TIME);
    gRope = vec3(mix(mix(3.9, 0.5 * gGap, shut), 4.6, open) + 0.8 * gPitch, 1.1, (mix(0.95, 1.05, open) + 0.25 * gBass) * (1.0 + 0.6 * uFrontLayer));
    gHeat = (0.8 + 0.6 * gBass + 0.5 * gKick * gPulse) * neonGlow();
}

void main() {
    vec2 uv = growBirths2(view());
    setup();
    float open = SND_IN_DROP;
    float shut = smoothstep(0.0, 3.0, SND_CLIMB);
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    float back_ = exp2(1.0 * neonKnob(5));
    float el = mix((0.62 + 0.18 * sin(1.1 * gStep)) * (1.0 - 0.80 * shut), 1.40 + 0.22 * sin(1.3 * gStep), open);
    rd.yz = turn(-el) * rd.yz;
    rd.xz = turn(mix(0.5 * gStep, 0.55 * sin(0.7 * gStep), open)) * rd.xz;
    ro = vec3(0.0, mix(min((9.0 + 3.0 * sin(1.9 * gStep)) * back_, 0.5 * gGap), min((17.0 + 3.0 * cos(0.9 * gStep)) * back_, 23.0), open), 0.0);
    gEye = ro;
    float pix = 1.0 / (uCamFocal * uResolution.y * 0.5);

    float t = 0.05;
    bool hit = false;
    float used = 0.0;
    float n = min(uSteps * 0.90, float(W_STEPS));
    float far = 60.0;
    vec3 nor = vec3(0.0);
    vec3 p = ro;
    vec4 mark = vec4(0.0);
    float side = 0.0;
    float links = 0.0;
    vec2 h = vec2(1.0, -1.0);
    int taps = 0;
    float reach = 0.0;
    float shade = 1.0;
    // The march, and then the looks for the way the surface faces, in one loop.
    for (int i = 0; i < W_STEPS + 9; i++) {
        vec3 k = vec3(0.0);
        if (hit) {
            if (taps == 4) nor = length(nor) > 1.0e-9 ? normalize(nor) : -rd;
            if (taps > 7 || (taps > 3 && uShadow <= 0.0)) break;
            k = taps == 0 ? h.xyy : taps == 1 ? h.yyx : taps == 2 ? h.yxy : h.xxx;
            reach = 0.12 * exp2(1.0 * float(taps - 4));
        } else if (t > far) break;
        else if (float(i) >= n) {
            // Out of steps: it is deep between two walls.
            hit = true;
            p = ro + rd * t;
            mark = gLast;
            side = gRopeSide;
            links = gLinks;
            continue;
        }
        gPixel = pix * t;
        float d = map(!hit ? ro + rd * t : taps < 4 ? p + k * max(0.7 * gPixel, 0.004) : p + 0.02 * nor + W_KEY * reach, rd);
        if (hit) {
            if (taps < 4) nor += k * d;
            else shade = min(shade, clamp(1.8 * d / reach + 0.05, 0.0, 1.0));
            taps++;
            continue;
        }
        used = float(i);
        if (d < 0.7 * gPixel) { hit = true; p = ro + rd * t; mark = gLast; side = gRopeSide; links = gLinks; continue; }
        t += gStride;
    }
    // Under and over it all the same tide: the fire in the bed, and the sky, where a far greater dragon is drawn in light.
    vec4 s = hit ? unroll(p) : vec4(0.0);
    vec2 z = hit ? 0.35 * s.xz : 9.0 * rd.xz / (0.35 + abs(rd.y));
    vec2 y1 = z + gStir * vec2(sin(1.1 * z.y + gTide), sin(0.9 * z.x - 0.8 * gTide + 1.0));
    y1 += 0.5 * gStir * vec2(sin(2.3 * y1.y - gTide + 2.0), sin(2.1 * y1.x + 1.3 * gTide));
    float swirl = sin(y1.x + 0.6 * sin(y1.y)) + 0.6 * sin(1.7 * y1.y - 0.5 * y1.x);
    vec3 back = ink(gHue + 0.62 + 0.10 * swirl) * (0.10 + 0.06 * swirl);
    vec3 fire = mix(ink(gHue + 0.72 + 0.08 * swirl), vec3(1.0, 0.9, 0.75), 0.25 * smoothstep(0.7, 1.0, saw(1.2 * swirl))) * (0.35 + 0.65 * saw(1.2 * swirl)) * gHeat;
    // The smallest dragon: drawn in light on the sky, cut into the ribbon and into the sides of the walls.
    vec2 cut = !hit ? y1 * 0.6 / (1.0 + 0.5 * uBackLayer) : mark.w > 2.5 ? vec2(mark.y * 28.0, side * 3.0) : vec2(mark.y * W_LONG * 4.0, s.y * 4.0 + 40.0);
    strand(cut, gFoldB, 0);
    float ink_ = hit ? 5.0 * gPixel : 6.0 * pix;
    float drawn = exp(-gOff * gOff / (0.006 + ink_ * ink_)) * (1.0 - smoothstep(0.15, 0.7, ink_));
    drawn *= hit ? min(gCut, 1.5) : 1.0;
    if (!hit) back += ink(gHue + 0.45 * gTwin + 3.0 * gAlong) * (drawn + 0.25 * exp(-9.0 * abs(gOff))) * (0.6 + gTre);
    vec3 col = back;
    if (hit) {
        float ribbon = side;
        float u = mark.y;
        float twin = mark.z;
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float dif = 0.22 + 0.78 * clamp(dot(nor, W_KEY), 0.0, 1.0) * shadeLight(shade, 1.0);
        float spec = pow(clamp(dot(reflect(rd, nor), W_KEY), 0.0, 1.0), 24.0) * shade;
        float rim = pow(1.0 - ndv, 3.0);
        float fine = 1.0 - smoothstep(0.02, 0.10, gPixel);
        float hot = exp(-1.3 * (mark.w == 1.0 ? gGap + gDeep - s.y : s.y + gDeep));
        if (mark.w == 2.0) {
            col = fire;
        } else if (mark.w > 2.5) {
            // The ribbon: oil on dark glass, cut with dragons, a light running down it at every beat.
            vec3 base = ink(gHue + 0.80 + 0.35 * ndv + 0.06 * u);
            float run = fract(u * 0.5 - 0.5 * gTide);
            float lip = abs(ribbon);
            col = base * dif * gBody * (0.35 + 0.5 * saw(4.0 * lip)) + spec * 0.6 * base + rim * ink(gHue + 0.25) * gEdge * 0.6;
            col += ink(gHue + 0.12 + 0.2 * lip) * (drawn * (0.55 + 0.6 * gTre) + smoothstep(0.80, 0.95, lip) * (0.6 + gHat) * gEdge + pow(run, 8.0) * (0.4 + 1.6 * gWaveUp));
        } else {
            float down = mark.w < 0.5 ? mark.x - s.y : s.y - mark.x - gGap;
            float occ = exp(-0.75 * max(down, 0.0));
            float at = u * W_LONG;
            // Beetle shell: the hue slides with the angle; each thirty-second of a dragon a step on from the last.
            float hue = gHue + 0.42 * twin + 0.07 * mark.w + 0.16 * ndv + 0.030 * mod(floor(u * 32.0), 5.0) + 0.05 * sin(W_TAU * 3.0 * u) + 0.35 * shadeEscape(shadeTrapPoint(saw(4.0 * u)));
            vec3 base = ink(hue);
            vec3 gilt = ink(hue + 0.28);
            float top = smoothstep(0.16, 0.04, down);
            // On its back a thread that swings from side to side; down its sides, layers.
            float seam = links - 0.06 * sin(W_TAU * at);
            float chain = smoothstep(0.030, 0.0, abs(seam) - 0.006) * fine;
            float strata = smoothstep(0.75, 1.0, saw(2.5 * s.y + 0.15 * sin(W_TAU * at * 0.25)));
            float lamp = sndChroma(mod(floor(u * 48.0) * 7.0, 12.0));
            lamp *= lamp * min(gPulse, 2.0);
            // Lights that run along it, faster on the kick.
            float run = fract(at * gSpread / 32.0 - 0.8 * gTide + 0.37 * twin);
            float comet = pow(run, 14.0 / gSpread) * (0.5 + 1.2 * gKick * gPulse) * neonGlow();
            float ring = length(s.xz - gOver) - gWave;
            ring = exp(-0.5 * ring * ring) * gWaveUp;
            col = base * dif * gBody * (0.25 + 0.75 * occ) * (0.55 + 0.45 * ndv);
            col *= 1.0 - 0.55 * top * fine * smoothstep(-0.02, 0.02, seam);
            col += gilt * (chain * top * (0.35 + 0.8 * gHat) + (0.6 * strata + 0.7 * drawn) * (1.0 - top) * 0.6 * occ) * gEdge;
            col += (base + 0.3) * top * (0.9 * lamp + 2.0 * comet) + gilt * ring * (0.5 + top);
            col += spec * (0.35 + 0.5 * base) + rim * ink(hue + 0.5) * 0.45 * gEdge * occ;
            col += ink(gHue + 0.72) * hot * gHeat * 1.2;
        }
        col = mix(col, back, 1.0 - exp(-0.0009 * t * t));
    }
    col *= 1.3;
    col = col * (1.0 + 0.15 * col) / (1.0 + 0.42 * col);
    fragColor = vec4(grade(col), 1.0);
}
