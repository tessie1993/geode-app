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
//#include lib_flame

// Flame Knot: a knot of rope laid out of ropes, with a smaller one in its heart and a greater one all round it.
//
// Fractal family: satellites of satellites. A cable follows the knot, three strands wind along it, three finer ones make up
// each of those, and three finer again each of those (knRope). The same knot stands inside itself at every scale (main).
//
// The knot is a torus knot, p times round the ring and q times through it. After two bars it is tied over into the next one:
// both are sums of a few turning circles, so on the way there it is the sum of the two (knAt). Light runs along the strands,
// and chords strung from every point of the cable to a point further on make a film of threads across it.
//
//   kick     the cable swells, a ring of light runs out over the walls
//   bass     swells the knot
//   snare    shivers the cable like a plucked string
//   mids     move the far ends of the chords
//   hats     the edges of the finest strands glint, light runs through the chords
//   notes    each lights its own twelfth of the cable
//   build    every bar the strands stand further off each other and show the light between them, the heart grows
//   drop     straight down the axis: knot inside knot inside knot, each opening round us as we fall into the next
//   bars     the next side, the next distance, the next knot
//
// Knobs: 0 how hard it is struck, 1 a thin tight cord to a fat open sheaf, 2 the threads, 3 colours, 4 few large patterns
// on the walls to many small, 5 far off to in among the loops.
// Morph lets the ring breathe into lobes, Warp winds the strands tight here and loose there, Turbulence ripples the cable.

#define KN_TAU 6.2831853
#define KN_PI 3.14159265
#define KN_LINKS 96
#define KN_LAY 14.0
#define KN_NEST 0.31

const vec2 KN_KNOTS[6] = vec2[6](vec2(2.0, 3.0), vec2(2.0, 5.0), vec2(3.0, 4.0), vec2(3.0, 5.0), vec2(2.0, 7.0), vec2(3.0, 7.0));

float gT;
float gHue;
vec2 gA;        // the two knots the cable is on its way between: how often round the ring, how often through it
vec2 gB;
float gMix;
float gRing;
float gLoop;
float gLobe;
float gCable;   // half the thickness of the cable
float gOpen;    // how far its strands stand off each other
float gSpin;
float gLevels;  // how many times over strand is made of strands
float gLean;
float gShake;
float gSnare;
vec3 gRoom;
float gDrop;
float gKick;
float gHat;
float gStrike;  // the first knob
float gPx;
float gString;  // how far on along the cable each chord is tied
float gPluck;
float gLace;    // how many figures the walls hold
float gLaceLevels;
float gHead;    // where along the cable the pulse is, 0..1
float gNote[12];
vec3 gInk[4];

mat2 knRot(float a) {
    float c = cos(a), s = sin(a);
    return mat2(c, s, -s, c);
}

vec3 knInk(float t) {
    t += gHue;
    // The colours linger from red over violet to cyan and hurry through green.
    vec3 c = clamp(pal(t + 0.085 * sin(KN_TAU * (t - 0.75))), 0.0, 1.0);
    return c * c * (1.45 - 0.45 * c);
}

/** One of the two knots, from the cosine and sine of its two swings; `g` how it runs there. */
vec3 knTorus(vec2 n, vec2 round, vec2 through, out vec3 g) {
    float lobe = gLobe * (through.x * through.x - through.y * through.y);
    float r = gRing + gLoop * through.x + lobe;
    float dr = -n.y * (gLoop * through.y + 4.0 * gLobe * through.x * through.y);
    g = vec3(-n.x * r * round.y + dr * round.x, n.x * r * round.x + dr * round.y, n.y * gLoop * through.x);
    return vec3(r * round, gLoop * through.y);
}

/**
 * What the ray meets of a cable it passes `off` to the side: down into the strand in front, then the finer strand in front
 * of that, and so on. Answers how far the surface stands out toward the eye, or -1 where it looks between the strands.
 * `skin`: x the side the surface turns to, -1..1, y how open it lies, z which strand, w which finer one.
 */
float knRope(float off, float at, float run, float px, out vec4 skin) {
    float turn = KN_TAU * (KN_LAY * at + gLean * sin(2.0 * KN_TAU * at)) + gSpin;
    float lay = KN_LAY;
    float r = gCable;
    float x = off;
    float depth = 0.0;
    skin = vec4(0.0, 1.0, 0.0, 0.0);
    for (int l = 0; l < 3; l++) {
        if (float(l) >= gLevels) break;
        float rs = 0.464 * r;
        if (l > 0 && rs < 1.3 * px) break;
        float ring = (r - rs) * (1.0 + gOpen * (l == 0 ? 1.0 : 0.35));
        float front = -9.0;
        vec3 got = vec3(0.0);
        for (int j = 0; j < 3; j++) {
            float a = turn + float(j) * KN_TAU / 3.0;
            float sa = sin(a);
            float slope = min(ring * lay * abs(sa) / run, 3.0);
            float d = (x - ring * cos(a)) / sqrt(1.0 + slope * slope);
            float in_ = rs * rs - d * d;
            if (in_ <= 0.0) continue;
            float z = ring * sa + sqrt(in_);
            if (z > front) { front = z; got = vec3(d, ring * sa, float(j)); }
        }
        if (front < -8.0) {
            // Between the strands: past the outer ones the world behind, in the middle the light they are laid round.
            if (l == 0) {
                if (abs(off) > ring) return -1.0;
                skin = vec4(clamp(off / ring, -1.0, 1.0), 1.0, 0.0, -1.0);
                return 0.0;
            }
            skin.y *= 0.65;
            break;
        }
        float lie = 1.0 - (got.x * got.x) / (rs * rs);
        skin.y *= mix(0.30, 1.0, smoothstep(0.0, 0.75, lie)) * (0.72 + 0.28 * got.y / ring);
        if (l == 0) skin.z = got.z; else if (l == 1) skin.w = got.z;
        x = got.x;
        depth += got.y;
        r = rs;
        turn = -3.0 * turn + got.z * 1.3;
        lay *= 3.0;
    }
    skin.x = clamp(x / r, -1.0, 1.0);
    return max(depth + r * sqrt(1.0 - skin.x * skin.x), 0.0);
}

/**
 * Sine and cosine of one step along the cable. A step is taken KN_LINKS times over, and a GPU's own sine may be off by enough
 * that after all of them the cable does not meet its own beginning; these are exact to the last bit or so below half a radian.
 */
vec2 knSinStep(vec2 x) { vec2 q = x * x; return x * (1.0 - q / 6.0 * (1.0 - q / 20.0 * (1.0 - q / 42.0 * (1.0 - q / 72.0)))); }
vec2 knCosStep(vec2 x) { vec2 q = x * x; return 1.0 - q / 2.0 * (1.0 - q / 12.0 * (1.0 - q / 30.0 * (1.0 - q / 56.0))); }

/**
 * The nearest pass of the cable along the ray, up to `far`. Answers how far, or `far`. `lit` is its colour, `glow` the light
 * round it, `gap` how much a pass in front shades what lies behind.
 */
float knCable(vec3 ro, vec3 rd, float near, float far, float px, bool strung, out vec3 lit, out vec3 glow, out float gap) {
    float h = KN_TAU / float(KN_LINKS);
    vec2 cA = knCosStep(gA * h), sA = knSinStep(gA * h), cB = knCosStep(gB * h), sB = knSinStep(gB * h);
    vec4 a = vec4(1.0, 0.0, 1.0, 0.0);     // the swings of the first knot: round, through
    vec4 b = a;
    vec4 u = vec4(cos(gA.x * gString), sin(gA.x * gString), cos(gA.y * gString), sin(gA.y * gString));
    vec4 v = vec4(cos(gB.x * gString), sin(gB.x * gString), cos(gB.y * gString), sin(gB.y * gString));
    vec3 ga, gb;
    vec3 p0 = mix(knTorus(gA, a.xy, a.zw, ga), knTorus(gB, b.xy, b.zw, gb), gMix) - ro;
    vec3 g0 = mix(ga, gb, gMix);
    float wide = gCable * (1.0 + 0.54 * gOpen);
    float best = far;
    vec4 skin = vec4(0.0);
    float at = 0.0;
    vec3 sideOf = vec3(1.0, 0.0, 0.0);
    vec3 along = vec3(0.0, 0.0, 1.0);
    float tGap = far;
    gap = 0.0;
    lit = vec3(0.0);
    glow = vec3(0.0);
    vec3 harp = vec3(0.0);
    for (int i = 0; i < KN_LINKS; i++) {
        a = vec4(a.x * cA.x - a.y * sA.x, a.y * cA.x + a.x * sA.x, a.z * cA.y - a.w * sA.y, a.w * cA.y + a.z * sA.y);
        b = vec4(b.x * cB.x - b.y * sB.x, b.y * cB.x + b.x * sB.x, b.z * cB.y - b.w * sB.y, b.w * cB.y + b.z * sB.y);
        vec3 p1 = mix(knTorus(gA, a.xy, a.zw, ga), knTorus(gB, b.xy, b.zw, gb), gMix) - ro;
        vec3 g1 = mix(ga, gb, gMix);
        float t0 = dot(p0, rd);
        float t1 = dot(p1, rd);
        vec3 q0 = p0 - rd * t0;
        vec3 q1 = p1 - rd * t1;
        // Seen along the ray the link is a flat one: where the cable runs square to the way over to the eye.
        float a0 = -dot(q0, g0);
        float a1 = -dot(q1, g1);
        if (a0 >= 0.0 && a1 < 0.0) {
            float k = a0 / (a0 - a1);
            float t = mix(t0, t1, k);
            // a smooth curve through both ends, not a straight link
            vec3 e = p1 - p0;
            vec3 bow = k * (1.0 - k) * ((1.0 - k) * (h * g0 - e) + k * (e - h * g1));
            vec3 q = mix(q0, q1, k) + bow - rd * dot(bow, rd);
            t += dot(bow, rd);
            // Where two nearest places on a bend run together and are gone, what they shed must have faded before.
            float sure = smoothstep(0.0, 0.45, (a0 - a1) / (h * max(dot(g0, g0) - dot(g0, rd) * dot(g0, rd), 1e-4)));
            float where_ = (float(i) + k) / float(KN_LINKS);
            vec3 way = mix(g0, g1, k);
            vec3 over = cross(rd, way);
            float run = max(length(over), 1e-3);
            over /= run;
            float off = -dot(q, over);
            off += gShake * 0.05 * sin(KN_TAU * 11.0 * where_ + 4.0 * gT) + gSnare * 0.035 * sin(KN_TAU * 17.0 * where_) * cos(9.0 * gT);
            // Half way from one knot to the next the curve turns on the spot here and there: the cable is drawn thin there.
            float thin = max(smoothstep(0.1, 1.9, length(way)), 0.05);
            off /= thin;
            run /= thin;
            float straight = smoothstep(0.10, 0.30, run * thin / max(length(way), 1e-3));
            // Where it runs straight at the eye it has no side: there it tapers off, and the passes beside it cover the place.
            float d2 = off * off / max(straight * straight, 1e-3);
            if (t > near && t < far) {
                float past = fract(3.0 * (gHead - where_));
                glow += mix(gInk[3], gInk[1], 0.5 + 0.5 * sin(KN_TAU * where_)) * (0.10 + 0.9 * exp(-7.0 * past) * smoothstep(0.0, 0.05, past)) * exp(-5.0 * max(sqrt(d2) - wide, 0.0) / wide) * smoothstep(0.9 * wide, 1.05 * wide, sqrt(d2)) * smoothstep(0.1, 0.6, t) * smoothstep(0.25, 0.7, straight) * sure * smoothstep(near, 1.4 * near, t);
                if (d2 < wide * wide) {
                    vec4 sk;
                    float out_ = knRope(off, where_, run, px * t / thin, sk);
                    if (out_ > 0.0) out_ *= thin;
                    if (out_ < 0.0 && t < tGap) {
                        tGap = t;
                        gap = sure * smoothstep(near, 1.4 * near, t);
                    }
                    if (out_ >= 0.0 && t - out_ < best && t - out_ > 0.6 * near && straight > 0.10) {
                        best = t - out_;
                        skin = sk;
                        at = where_;
                        sideOf = over;
                        along = way;
                    }
                } else if (d2 < 2.4 * wide * wide && t < tGap) {
                    tGap = t;
                    gap = (1.0 - smoothstep(1.0, 1.5, sqrt(d2) / wide)) * sure * smoothstep(0.10, 0.5, straight) * smoothstep(near, 1.4 * near, t);
                }
            }
        }
        if (strung) {
            u = vec4(u.x * cA.x - u.y * sA.x, u.y * cA.x + u.x * sA.x, u.z * cA.y - u.w * sA.y, u.w * cA.y + u.z * sA.y);
            v = vec4(v.x * cB.x - v.y * sB.x, v.y * cB.x + v.x * sB.x, v.z * cB.y - v.w * sB.y, v.w * cB.y + v.z * sB.y);
            vec3 c1 = mix(knTorus(gA, u.xy, u.zw, ga), knTorus(gB, v.xy, v.zw, gb), gMix) - ro;
            float s1 = dot(c1, rd);
            vec3 g = c1 - rd * s1 - q1;
            float m = clamp(-dot(q1, g) / max(dot(g, g), 1e-7), 0.0, 1.0);
            float s = mix(t1, s1, m);
            if (s > 0.15 && s < best) {
                float d = length(q1 + g * m);
                float w = max(0.0028, 0.9 * px * s);
                float beat = 0.5 + 0.5 * cos(KN_TAU * (float(i) / float(KN_LINKS) * 3.0 - 0.21 * gT));
                harp += mix(gInk[2], gInk[1], m) * ((1.0 - smoothstep(0.45 * w, 1.5 * w, d)) * 0.0028 / w + 0.05 / (1.0 + d * d * 6000.0)) * (0.30 + gPluck * beat * beat * beat);
            }
        }
        p0 = p1;
        g0 = g1;
    }
    glow += harp;
    if (best < far) {
        // A pass shades only what lies well behind it.
        gap *= smoothstep(1.2 * wide, 3.5 * wide, best - tGap);
        // The skin of the finest strand, lit from above the shoulder and from the light that runs along inside.
        vec3 eye = normalize(-rd - normalize(along) * dot(-rd, normalize(along)));
        vec3 n = normalize(sideOf * skin.x + eye * sqrt(max(1.0 - skin.x * skin.x, 0.0)));
        vec3 l = normalize(vec3(-0.45, 0.75, -0.55));
        float dif = 0.18 + 0.82 * max(dot(n, l), 0.0);
        float spec = pow(max(dot(n, normalize(l - rd)), 0.0), 26.0);
        float rim = 1.0 - clamp(dot(n, -rd), 0.0, 1.0);
        rim *= rim * rim;
        vec3 ink = mix(gInk[int(skin.z)], gInk[(int(skin.z) + 1) % 3], 0.30 * skin.w);
        float past = fract(3.0 * (gHead - at) + 0.06 * skin.z);
        if (skin.w < 0.0) {
            lit = gInk[3] * (0.55 + 2.2 * exp(-7.0 * fract(3.0 * (gHead - at))) * smoothstep(0.0, 0.05, fract(3.0 * (gHead - at)))) * (1.0 - 0.6 * skin.x * skin.x) * (1.0 - 0.88 * gap);
            return best;
        }
        float hum = sin(KN_PI * at * 12.0);
        float note = gNote[int(mod(at * 12.0, 12.0))] * hum * hum;
        float tip = min(past, 1.0 - past);
        float pulse = exp(-9.0 * past) * smoothstep(0.0, 0.05, past) + 0.7 * exp(-500.0 * tip * tip);
        pulse *= gStrike;
        lit = ink * (dif * (1.3 + 0.8 * gStrike) + 0.12) * skin.y + ink * 0.05;
        lit += ink * skin.y * skin.y * (2.6 * pulse + 1.6 * note);
        lit += mix(ink, vec3(1.0, 0.93, 0.82), 0.65) * skin.y * (spec * (0.9 + 1.3 * gHat) + pulse * 0.45);
        lit += gInk[3] * rim * 0.35 * skin.y;
        lit *= 1.0 - 0.88 * gap;
    }
    return best;
}

/** One size of the weave: two families of bands over and under each other. x how much band, y how far off its middle, zw which. */
vec4 knStrands(vec2 pq, float wide, float px) {
    vec2 id = floor(pq + 0.5);
    vec2 d = abs(pq - id);
    vec2 on = 1.0 - smoothstep(wide - px, wide + px, d);
    float gap = wide * 1.45;
    // The band that goes under stops short of the one over it.
    if (mod(id.x + id.y, 2.0) > 0.5) on.y *= smoothstep(gap - px, gap + px, d.x); else on.x *= smoothstep(gap - px, gap + px, d.y);
    bool isX = on.x > on.y;
    return vec4(max(on.x, on.y), isX ? d.x : d.y, isX ? id.x : id.y, isX ? 0.0 : 1.0);
}

/** The wall at uv (each -1..1): a Lissajous figure drawn as knotwork, with another in each of its eyes, and another in those. */
vec4 knWall(vec2 uv, float px, float side) {
    vec2 ab = acos(clamp(uv, -0.9995, 0.9995)) / KN_PI;
    vec2 st = px / (KN_PI * sqrt(max(1.0 - uv * uv, 0.004)));
    vec3 col = vec3(0.0);
    float a = 0.0;
    vec2 n = (vec2(5.0, 7.0) + (side > 1.5 ? vec2(1.0, -1.0) : (side > 0.5 ? vec2(-1.0, 1.0) : vec2(0.0)))) * gLace;
    float show = 1.0;
    for (int l = 0; l < 4; l++) {
        float fl = float(l);
        show = clamp(gLaceLevels - fl, 0.0, 1.0);
        vec2 g = ab * n;
        vec2 pq = vec2(g.x + g.y, g.x - g.y) + (l == 0 ? 0.05 * gT : 0.0);
        float w = (st.x * n.x + st.y * n.y) * 0.8;
        float keep = smoothstep(0.34, 0.10, w) * show;
        if (keep <= 0.0) break;
        float wide = l == 0 ? 0.075 : 0.11;
        vec4 s = knStrands(pq, wide, w);
        vec3 ink = l == 0 ? mix(vec3(1.0, 0.56, 0.17), knInk(0.0), 0.2) : knInk(l == 1 ? 0.24 + 0.05 * sin(s.z + 0.3 * gT) : (l == 2 ? 0.08 : 0.30));
        // A band of filigree: a wire down either edge and a thinner one along its middle.
        float wire = 0.15 * wide + 0.5 * w;
        float edge = 1.0 - smoothstep(0.5 * wire, wire + 0.5 * w, abs(s.y - 0.82 * wide));
        float spine = 1.0 - smoothstep(0.3 * wire, 0.7 * wire + 0.5 * w, s.y);
        vec3 c = ink * (0.04 + 1.15 * edge + (l == 0 ? 0.0 : 0.5) * spine);
        float m = s.x * keep * (1.0 - a);
        col += c * m;
        a += m;
        // In the eye between four bands stands a smaller figure, in a square of its own.
        vec2 f = (fract(pq) - 0.5) / (0.5 - 1.35 * wide);
        if (max(abs(f.x), abs(f.y)) > 1.0) break;
        f = clamp(f, -0.999, 0.999);
        ab = acos(f) / KN_PI;
        st = vec2(w) / 0.8 / (KN_PI * (0.5 - 1.35 * wide) * sqrt(max(1.0 - f * f, vec2(0.02))));
        n = l == 0 ? vec2(2.0, 3.0) : (l == 1 ? vec2(2.0, 1.0) : vec2(1.0, 2.0));
    }
    return vec4(col, a);
}

void main() {
    vec2 uv = growBirths2(view());
    float kPulse = 2.0 * clamp(uKnob[0], 0.0, 1.0);
    float kRope = 2.0 * neonKnob(1);
    float kHarp = 2.0 * neonKnob(2);
    float kTone = 2.0 * neonKnob(3);
    float kLace = 2.0 * neonKnob(4);
    float kNear = 2.0 * neonKnob(5);
    gStrike = kPulse;
    float en = clamp(uIntensity, 0.0, 1.6) * kPulse;
    gT = 0.55 * uSoundTimeSped.x + 0.45 * uSoundTimeSped.y;
    gKick = clamp(sndShaped(SND_KICK_ENV) * en, 0.0, 1.6);
    gHat = clamp(sndShaped(SND_HAT_ENV) * en, 0.0, 1.5);
    gSnare = clamp(sndShaped(SND_SNARE_ENV) * en, 0.0, 1.5);
    float bass = clamp(0.5 * SND_BASS_ATT * uSoundDrive, 0.0, 1.4) * kPulse;
    float mid = clamp(sndShaped(SND_MIDDLE), 0.0, 1.3) * kPulse;
    float st = floor(SND_SECTION_STATE + 0.5);
    float x = SND_SECTION_BARS + SND_BAR_PHASE;
    float ease = smoothstep(0.0, 0.42, SND_BAR_PHASE);
    float S = SND_BAR_COUNT + ease;
    float climb = st == 2.0 ? SND_SECTION_BARS + ease : 0.0;
    float built = climb / (climb + 2.0);
    gDrop = st == 3.0 ? smoothstep(0.0, 0.7, x) : 0.0;
    gHue = 0.13 * sin(1.15 * S - 1.6) + 0.05 * SND_SECTION_GLIDE + 0.28 * kTone;
    gInk[0] = knInk(0.02);
    gInk[1] = knInk(0.17);
    gInk[2] = knInk(0.42);
    gInk[3] = mix(vec3(1.0, 0.50, 0.14), knInk(-0.04), 0.35);
    for (int i = 0; i < 12; i++) gNote[i] = clamp(sndChroma(float(i)), 0.0, 1.0) * clamp(uSoundDrive, 0.0, 1.5) * kPulse;

    // Two bars to a knot; in the second it is tied over into the next.
    float two = 0.5 * S;
    int j = int(mod(floor(two), 6.0));
    gA = KN_KNOTS[j];
    gB = KN_KNOTS[(j + 1) % 6];
    gMix = clamp(2.0 * fract(two) - 1.0, 0.0, 1.0);
    gRing = 0.98 + 0.05 * bass;
    gLoop = 0.40 + 0.03 * bass;
    gLobe = 0.17 * neonForm();
    gCable = (0.150 + 0.03 * built) * (1.0 + 0.10 * gKick) * exp2((kRope > 0.0 ? 0.42 : 0.9) * kRope);
    gOpen = clamp(0.06 + 0.34 * built + 0.22 * gDrop + 0.55 * max(kRope, 0.0), 0.0, 1.0);
    gSpin = 1.1 * gT;
    gLevels = uSteps < 28.0 ? 1.0 : (uSteps < 56.0 ? 2.0 : 3.0);
    gLean = 1.1 * neonFlow();
    gShake = neonChaos();
    gRoom = vec3(5.6, 4.6, 6.4);
    gString = KN_TAU * (0.29 + 0.13 * sin(0.45 * S) + 0.02 * mid);
    gPluck = 0.5 + 1.6 * gHat;
    float harp = 1.3 * (kHarp < 0.0 ? 1.0 + kHarp : 1.0 + 7.0 * kHarp);
    gLace = exp2(0.9 * kLace);
    gLaceLevels = clamp(uSteps * 0.035, 1.0, 3.0);
    gHead = 0.09 * gT;

    float narrow = min(uSceneView.x, 1.0);
    vec3 rd = camRayDir(uv);
    rd = normalize(vec3(rd.xy, rd.z * mix(0.62, 0.86, narrow)));
    float away = (2.85 + 0.38 * sin(1.9 * S) - 0.35 * built) * exp2(-0.55 * kNear);
    away = mix(away, 2.75 * exp2(-0.35 * kNear), gDrop);
    vec3 ro = vec3(0.45 * sin(1.3 * S) * (1.0 - gDrop), 0.30 * sin(0.8 * S + 1.0) * (1.0 - gDrop), -away);
    rd.xy = knRot(0.35 * sin(0.6 * S)) * rd.xy;
    gPx = 2.0 / (uResolution.y * uCamFocal * 0.62);

    // The knot stands inside itself: k = -1 the one all round us, 0 the one we look at, 1 the one in its heart, 2 in that.
    // In the drop we fall in, a whole size every two bars, and each takes the place of the one before.
    float fall = st == 3.0 ? 0.5 * (SND_SECTION_BARS + ease) + 0.04 * x : 0.0;
    float gone = floor(fall);
    float cable = gCable;
    vec3 col = vec3(0.0);
    vec3 halo = vec3(0.0);
    float far = 60.0;
    bool hit = false;
    for (int k = 2; k >= -1; k--) {
        if (k == 2 && gDrop < 0.05) continue;
        float fk = float(k);
        float size = pow(KN_NEST, fk - fract(fall));
        size *= k == -1 ? mix(1.45, 1.0, gDrop) : 1.0;
        size *= k == 1 ? mix(0.72 + 0.40 * built, 1.0, gDrop) : (k == 2 ? gDrop : 1.0);
        float turn = mod(fk + gone, 2.0) < 0.5 ? 1.0 : -1.0;
        // Each tumbles its own way; in the drop all their axes fall into line.
        float free = 1.0 - gDrop;
        float tip = free * (0.52 * sin(0.7 * S + 1.9 * fk) + 0.5 * step(0.5, fk)) + 0.16 * sin(0.21 * gT + fk);
        float yaw = free * (0.42 * sin(0.9 * S + 2.3 * fk) + 0.10 * gT * step(0.5, fk)) + 0.16 * cos(0.17 * gT + fk);
        mat2 m1 = knRot(tip), m2 = knRot(yaw), m3 = knRot(turn * (0.22 * gT + 0.35 * S));
        vec3 o = ro / size;
        vec3 d = rd;
        o.yz = m1 * o.yz; d.yz = m1 * d.yz;
        o.xz = m2 * o.xz; d.xz = m2 * d.xz;
        o.xy = m3 * o.xy; d.xy = m3 * d.xy;
        // In the drop the one we have come through thins away before its loops reach the eye.
        gCable = cable * (1.0 - 0.97 * gDrop * smoothstep(3.6, 6.2, size));
        vec3 lit, glow;
        float gap;
        float t = knCable(o, d, k < 0 ? mix(away * 1.15, 1.1, gDrop) / size : 0.15, far / size, gPx, k == 0, lit, glow, gap) * size;
        // The one round us is far and dim, and so is what has just come out past us.
        float dim = mix(1.0, 0.42, smoothstep(1.3, 2.6, size));
        float dusk = exp(-0.10 * max(t - away, 0.0));
        if (t < far * 0.999) {
            col = lit * dim * mix(0.6, 1.0, dusk);
            far = t;
            hit = true;
        }
        halo += glow * dim * (k == 0 ? harp : 0.55);
    }
    if (!hit) {
        // The walls: a dark lacquer with the same knotwork lying flat in it, hardly lit.
        vec3 tw3 = (gRoom - ro * sign(rd)) / max(abs(rd), vec3(1e-5));
        float tw = min(tw3.x, min(tw3.y, tw3.z));
        vec3 p = ro + rd * tw;
        float side = tw == tw3.x ? 0.0 : (tw == tw3.y ? 1.0 : 2.0);
        vec2 w = side < 0.5 ? p.zy / gRoom.zy : (side < 1.5 ? p.xz / gRoom.xz : p.xy / gRoom.xy);
        w = clamp(w, -1.0, 1.0);
        vec3 n = side < 0.5 ? vec3(1.0, 0.0, 0.0) : (side < 1.5 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
        float slant = max(abs(dot(n, rd)), 0.08);
        vec4 wall = knWall(w, gPx * tw / slant / 5.0, side);
        float r = length(p.xy);
        float ring = gKick * exp(-1.6 * abs(r - 1.0 - 4.5 * (1.0 - min(gKick, 1.0))));
        vec2 sheen = cos(KN_PI * 1.5 * w + vec2(0.2, -0.13) * gT);
        vec3 back = mix(knInk(0.30 + 0.06 * sheen.x), knInk(0.12), 0.5 + 0.5 * sheen.y) * (0.10 + 0.22 * exp(-0.12 * r * r));
        col = back * (1.0 + ring) + wall.rgb * wall.a * (0.13 + 0.10 * abs(kLace) + 0.35 * ring);
    }
    col += halo * 0.42;
    col = max(mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, 1.2), 0.0);
    col = 1.0 - exp(-1.6 * col);
    fragColor = vec4(grade(col), 1.0);
}
