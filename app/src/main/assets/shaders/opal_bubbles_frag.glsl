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

// Opal Bubbles: a foam that lives in four dimensions, blown through our three.
//
// Fractal family: regular polytopes of four dimensions (the 24-cell, the 120-cell and all their cut forms), thrown into
// our space by stereographic projection, with the whole foam again inside every bubble.
//
// All of space is one hypersphere here, laid out flat, so there is no backdrop: what looks far away is the other side of
// the same foam. It turns in four dimensions, and a bubble on its way round the pole swells up, goes by the eye and
// comes back small. Mirrors fold every point into one little chamber of the figure (obFold24, obFold120), where a
// corner that may slide anywhere in the chamber draws the whole frame of wires and beads: sliding it cuts, opens and
// closes the solids without a seam. Each great bubble is looked into as if it were a space of its own, and in it
// hangs the same figure, turning the other way.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the bubbles fill and press against each other
//   kick       a wave starts in the middle, crosses the foam and closes again at the far side of space; wires swell in it
//   snare      the corners slip along their edges and back
//   mids       turn the inner foams and run the oil on the skins
//   notes      every great bubble has a note of its own and lights with it
//   hats       the beads glint
//   pitch      the height of the light
//   build      a cut to a bar: the frame goes on to its next solid and the eye draws in
//   drop       24 cells burst into 120, 600 small bubbles between them, and we are in the middle of it
//   section    another cut, other hues, another way of turning
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Breath        how far bass and kick blow the bubbles up
//   TEXTURE  Oil bands     clear skins .. skins crowded with running bands
//   FLOW     Swirl         still oil .. oil in whirlpools, and a frame that wavers
//   TONE     Oil           turns the colours, from pale soap to deep opal
//   BUILD    Cut           on through the solids, from thin wire to thick cords
//   SPACE    Closeness     the whole ball of foam from outside .. among the bubbles
//
// Complexity (Morph) goes on through the cuts, Warp and Turbulence bend the frame, Fractal feeds the inner foams,
// Spawn the small bubbles, Front layer the wires, Back layer the size of the far side.
//
// Written from scratch from the reflection groups F4 and H4; no code was taken from any published shader.

#define OB_TAU 6.2831853
#define OB_STEPS 92
#define OB_FILMS 7

vec3 gInk[13];
vec4 gV[2];        // the corner of the frame, in each group's chamber
mat4 gE[2];        // from it, across each of the four mirrors
float gRho[2];     // how thick the wires are, in angle
float gRA[2];      // the great bubbles' radius, in angle, and the small ones'
float gRB[2];
float gIn[2];      // the foam inside: its wires
mat4 gTurn;        // the turning in four dimensions
mat4 gTurn2;
float gRing;       // the kick, as an angle from the middle of space
float gRingK;
float gOil;
float gSwirl;
float gBands;
vec3 gEye;
float gClear;
vec3 gKey;
float gFine;
float gSlack;
float gBend;
vec2 gHalf;        // the great bubbles' radius, laid out flat
// what obMap() met
float gFilm;       // under 0 inside a bubble
int gKind;         // 0, 1 great and small of the first figure; 2, 3 of the second
float gWire;       // 0 frame, 1 the foam inside
float gAlong;      // along a wire, 0 at its bead

const vec4 OB_C24 = vec4(0.5, 0.5, 0.5, 0.5);
const vec4 OB_D24 = vec4(0.707107, 0.707107, 0.0, 0.0);
const vec4 OB_C120 = vec4(0.809017, 0.5, 0.309017, 0.0);
const vec4 OB_D120 = vec4(0.925615, 0.218508, 0.218508, 0.218508);

vec3 obInk(float t) {
    t = fract(t) * 12.0;
    int i = int(t);
    return mix(gInk[i], gInk[i + 1], t - float(i));
}

/** Two turnings at once, in planes that share no line: what only four dimensions allow. */
mat4 obRot4(float a, float b, float c) {
    float ca = cos(a), sa = sin(a), cb = cos(b), sb = sin(b), cc = cos(c), sc = sin(c);
    mat4 m = mat4(cb, sb, 0.0, 0.0, -sb, cb, 0.0, 0.0, 0.0, 0.0, ca, sa, 0.0, 0.0, -sa, ca);
    mat4 n = mat4(cc, 0.0, sc, 0.0, 0.0, 1.0, 0.0, 0.0, -sc, 0.0, cc, 0.0, 0.0, 0.0, 0.0, 1.0);
    return m * n;
}

// A mirror that lets a pass on the side where dot(a, r) is above 0 and throws it back from the other.
#define OB_3(a, r) a -= 2.0 * min(dot(a, r), 0.0) * (r)
#define OB_4(z, r) z -= 0.5 * min(dot(z, r), 0.0) * (r)
// Two places in order: the mirror between them.
#define OB_2(a, b) k = min(a, b); a = max(a, b); b = k

/** Into one chamber of the 24-cell's mirrors. */
vec4 obFold24(vec4 z) {
    float k;
    z = abs(z);
    OB_2(z.x, z.w);
    OB_2(z.y, z.w);
    OB_2(z.x, z.z);
    OB_4(z, vec4(-1.0, 1.0, 1.0, -1.0));
    OB_4(z, vec4(1.0, -1.0, 1.0, -1.0));
    OB_2(z.y, z.z);
    z = abs(z);
    OB_2(z.x, z.y);
    return z;
}

/** Into one of the 14400 chambers of the 120-cell's mirrors. */
vec4 obFold120(vec4 z) {
    z = abs(z);
    OB_3(z.xyw, vec3(0.809017, -0.309017, -0.5));
    OB_3(z.xzw, vec3(0.5, -0.309017, -0.809017));
    OB_4(z, vec4(1.0, -1.0, -1.0, 1.0));
    OB_3(z.xyz, vec3(0.309017, -0.809017, 0.5));
    z = abs(z);
    OB_3(z.yzw, vec3(0.309017, 0.5, -0.809017));
    OB_3(z.xzw, vec3(0.309017, -0.809017, 0.5));
    OB_4(z, vec4(1.0, -1.0, -1.0, -1.0));
    OB_3(z.yzw, vec3(0.809017, -0.309017, -0.5));
    OB_3(z.yzw, vec3(-0.5, 0.809017, -0.309017));
    OB_3(z.xzw, vec3(-0.309017, 0.809017, 0.5));
    OB_3(z.yzw, vec3(0.309017, -0.5, 0.809017));
    OB_3(z.xyw, vec3(0.309017, -0.5, -0.809017));
    OB_3(z.yzw, vec3(0.809017, -0.309017, -0.5));
    return z;
}

/** From the flat space onto the hypersphere. */
vec4 obLift(vec3 p) {
    float r2 = dot(p, p);
    return vec4(2.0 * p, 1.0 - r2) / (1.0 + r2);
}

/** The angle whose cosine is c, for c of 0 and more. */
float obAngle(float c) { c = min(c, 1.0); return sqrt(1.0 - c) * (1.5707288 + c * (-0.2121144 + c * (0.0742610 - 0.0187293 * c))); }

/** The frame in a chamber: the tangent of half the angle to the nearest wire (x) and how far along it (y). */
vec2 obFrame(vec4 z, vec4 v, mat4 e) {
    float a = dot(z, v);
    vec4 b = z * e;
    float along = max(max(-min(b.x, b.y), -min(b.z, b.w)), 0.0);
    float c2 = min(a * a + along * along, 1.0);
    return vec2(sqrt(1.0 - c2) / (1.0 + sqrt(c2)), along);
}

/** The tangent of half of what is left of an angle once b is off it; t is the tangent of half the angle. */
float obLess(float t, float b) {
    b *= 0.5;
    b *= 1.0 + 0.3333 * b * b;
    return (t - b) / (1.0 + t * b);
}

float obMap(vec3 p) {
    if (gBend > 0.0) p += gBend * sin(p.yzx * 1.7 + vec3(0.0, 2.1, 4.2) + 0.4 * gOil);
    float r2 = dot(p, p);
    float r = sqrt(r2);
    float wave = 0.0;
    if (gRingK > 0.0) {
        float k = 2.0 * atan(r) - gRing;
        wave = gRingK * exp(-14.0 * k * k);
    }
    vec4 z = gTurn * obLift(p);
    float open = 0.5 * (1.0 + r2);
    // Wires draw in where they pass the eye, and never grow past a rope's girth on the far side of space.
    float slim = smoothstep(0.5 * gClear, 2.2 * gClear, length(p - gEye)) / (1.0 + 0.22 * r2);
    float d = 1e3;
    gFilm = 1e3;
    gWire = 0.0;
    for (int h = 0; h < 2; h++) {
        float rho = h == 0 ? gRho[0] : gRho[1];
        if (rho < 1e-4) continue;
        float RA = h == 0 ? gRA[0] : gRA[1], in_ = h == 0 ? gIn[0] : gIn[1];
        vec4 c = h == 0 ? OB_C24 : OB_C120;
        vec4 f = h == 0 ? obFold24(z) : obFold120(z);
        vec2 w = obFrame(f, h == 0 ? gV[0] : gV[1], h == 0 ? gE[0] : gE[1]);
        rho *= slim;
        float bead = rho * (1.0 + 1.3 * exp(-w.y * w.y / (rho * rho * 5.0 + 1e-6)));
        // The way to a wire on the hypersphere, as a way in the flat space that is safe to take.
        float s = obLess(w.x, bead * (1.0 + 1.4 * wave));
        float e = 2.0 * open * s / (1.0 + r * abs(s));
        if (e < d) { d = e; gWire = 0.0; gAlong = w.y; }
        float ca = dot(f, c);
        float a = obAngle(ca) - RA * (1.0 + 0.10 * wave);
        float b = obAngle(dot(f, h == 0 ? OB_D24 : OB_D120)) - (h == 0 ? gRB[0] : gRB[1]);
        if (a < gFilm) { gFilm = a; gKind = 2 * h; }
        if (b < gFilm) { gFilm = b; gKind = 2 * h + 1; }
        // Inside a great bubble: its own space, and the figure in it once more.
        if (a < 0.0 && in_ > 1e-3) {
            float R = h == 0 ? gHalf.x : gHalf.y;
            vec3 q = h == 0
                ? vec3(dot(f, vec4(0.866025, -0.288675, -0.288675, -0.288675)), dot(f, vec4(0.0, 0.816497, -0.408248, -0.408248)), dot(f, vec4(0.0, 0.0, -0.707107, 0.707107)))
                : vec3(dot(f, vec4(0.587785, -0.688191, -0.425325, 0.0)), dot(f, vec4(0.0, 0.525731, -0.850651, 0.0)), f.w);
            q *= gFine / (R * (1.0 + ca));
            float q2 = dot(q, q);
            vec2 v = obFrame(obFold24(gTurn2 * obLift(q)), gV[0], gE[0]);
            float thin = in_ * smoothstep(0.82, 0.25, q2 / (gFine * gFine)) * slim;
            float g = obLess(v.x, thin * (1.0 + 1.2 * exp(-v.y * v.y * 120.0)));
            g = g / (1.0 + 0.28 * g * g) * (1.0 + q2) / gFine * R * (1.0 + ca) * open * 0.75;
            if (thin < 0.004) g = max(g, 0.02 * open);
            if (g < d) { d = g; gWire = 1.0; gAlong = v.y; }
        }
    }
    gFilm *= open;
    return d * gSlack;
}

/** The oil on every skin and in the far sky: warp fed by warp, in four dimensions; x its value, y a finer one. */
vec2 obOil(vec4 z) {
    vec4 w = 1.7 * z;
    for (int i = 0; i < 3; i++) {
        w += gSwirl * sin(w.yzwx * (1.5 + 0.35 * float(i)) + vec4(0.0, 1.7, 3.9, 5.1) + gOil * (i == 1 ? -0.23 : 0.19));
    }
    return vec2(w.x + 0.6 * w.y - 0.5 * w.z, w.w + 0.7 * w.y);
}

// A mirror gone through or not: k is 0 if it was not met.
#define OB_B(a, r, k) a -= k * dot(a, r) * (r)

/** The middle of the bubble z belongs to: into the chamber, and with c back out by the same mirrors. */
vec4 obHome24(vec4 z, vec4 c) {
    vec4 k0, k1;
    vec4 s1 = mix(vec4(1.0), vec4(-1.0), lessThan(z, vec4(0.0))); z *= s1;
    k0.x = z.x < z.w ? 1.0 : 0.0; OB_B(z.xw, vec2(1.0, -1.0), k0.x);
    k0.y = z.y < z.w ? 1.0 : 0.0; OB_B(z.yw, vec2(1.0, -1.0), k0.y);
    k0.z = z.x < z.z ? 1.0 : 0.0; OB_B(z.xz, vec2(1.0, -1.0), k0.z);
    k0.w = dot(z, vec4(-1.0, 1.0, 1.0, -1.0)) < 0.0 ? 0.5 : 0.0; OB_B(z, vec4(-1.0, 1.0, 1.0, -1.0), k0.w);
    k1.x = dot(z, vec4(1.0, -1.0, 1.0, -1.0)) < 0.0 ? 0.5 : 0.0; OB_B(z, vec4(1.0, -1.0, 1.0, -1.0), k1.x);
    k1.y = z.y < z.z ? 1.0 : 0.0; OB_B(z.yz, vec2(1.0, -1.0), k1.y);
    vec4 s2 = mix(vec4(1.0), vec4(-1.0), lessThan(z, vec4(0.0))); z *= s2;
    k1.z = z.x < z.y ? 1.0 : 0.0; OB_B(z.xy, vec2(1.0, -1.0), k1.z);
    OB_B(c.xy, vec2(1.0, -1.0), k1.z);
    c *= s2;
    OB_B(c.yz, vec2(1.0, -1.0), k1.y);
    OB_B(c, vec4(1.0, -1.0, 1.0, -1.0), k1.x);
    OB_B(c, vec4(-1.0, 1.0, 1.0, -1.0), k0.w);
    OB_B(c.xz, vec2(1.0, -1.0), k0.z);
    OB_B(c.yw, vec2(1.0, -1.0), k0.y);
    OB_B(c.xw, vec2(1.0, -1.0), k0.x);
    c *= s1;
    return c;
}
vec4 obHome120(vec4 z, vec4 c) {
    vec4 k0, k1, k2, k3;
    vec4 s1 = mix(vec4(1.0), vec4(-1.0), lessThan(z, vec4(0.0))); z *= s1;
    k0.x = dot(z.xyw, vec3(0.809017, -0.309017, -0.5)) < 0.0 ? 2.0 : 0.0; OB_B(z.xyw, vec3(0.809017, -0.309017, -0.5), k0.x);
    k0.y = dot(z.xzw, vec3(0.5, -0.309017, -0.809017)) < 0.0 ? 2.0 : 0.0; OB_B(z.xzw, vec3(0.5, -0.309017, -0.809017), k0.y);
    k0.z = dot(z, vec4(1.0, -1.0, -1.0, 1.0)) < 0.0 ? 0.5 : 0.0; OB_B(z, vec4(1.0, -1.0, -1.0, 1.0), k0.z);
    k0.w = dot(z.xyz, vec3(0.309017, -0.809017, 0.5)) < 0.0 ? 2.0 : 0.0; OB_B(z.xyz, vec3(0.309017, -0.809017, 0.5), k0.w);
    vec4 s2 = mix(vec4(1.0), vec4(-1.0), lessThan(z, vec4(0.0))); z *= s2;
    k1.x = dot(z.yzw, vec3(0.309017, 0.5, -0.809017)) < 0.0 ? 2.0 : 0.0; OB_B(z.yzw, vec3(0.309017, 0.5, -0.809017), k1.x);
    k1.y = dot(z.xzw, vec3(0.309017, -0.809017, 0.5)) < 0.0 ? 2.0 : 0.0; OB_B(z.xzw, vec3(0.309017, -0.809017, 0.5), k1.y);
    k1.z = dot(z, vec4(1.0, -1.0, -1.0, -1.0)) < 0.0 ? 0.5 : 0.0; OB_B(z, vec4(1.0, -1.0, -1.0, -1.0), k1.z);
    k1.w = dot(z.yzw, vec3(0.809017, -0.309017, -0.5)) < 0.0 ? 2.0 : 0.0; OB_B(z.yzw, vec3(0.809017, -0.309017, -0.5), k1.w);
    k2.x = dot(z.yzw, vec3(-0.5, 0.809017, -0.309017)) < 0.0 ? 2.0 : 0.0; OB_B(z.yzw, vec3(-0.5, 0.809017, -0.309017), k2.x);
    k2.y = dot(z.xzw, vec3(-0.309017, 0.809017, 0.5)) < 0.0 ? 2.0 : 0.0; OB_B(z.xzw, vec3(-0.309017, 0.809017, 0.5), k2.y);
    k2.z = dot(z.yzw, vec3(0.309017, -0.5, 0.809017)) < 0.0 ? 2.0 : 0.0; OB_B(z.yzw, vec3(0.309017, -0.5, 0.809017), k2.z);
    k2.w = dot(z.xyw, vec3(0.309017, -0.5, -0.809017)) < 0.0 ? 2.0 : 0.0; OB_B(z.xyw, vec3(0.309017, -0.5, -0.809017), k2.w);
    k3.x = dot(z.yzw, vec3(0.809017, -0.309017, -0.5)) < 0.0 ? 2.0 : 0.0; OB_B(z.yzw, vec3(0.809017, -0.309017, -0.5), k3.x);
    OB_B(c.yzw, vec3(0.809017, -0.309017, -0.5), k3.x);
    OB_B(c.xyw, vec3(0.309017, -0.5, -0.809017), k2.w);
    OB_B(c.yzw, vec3(0.309017, -0.5, 0.809017), k2.z);
    OB_B(c.xzw, vec3(-0.309017, 0.809017, 0.5), k2.y);
    OB_B(c.yzw, vec3(-0.5, 0.809017, -0.309017), k2.x);
    OB_B(c.yzw, vec3(0.809017, -0.309017, -0.5), k1.w);
    OB_B(c, vec4(1.0, -1.0, -1.0, -1.0), k1.z);
    OB_B(c.xzw, vec3(0.309017, -0.809017, 0.5), k1.y);
    OB_B(c.yzw, vec3(0.309017, 0.5, -0.809017), k1.x);
    c *= s2;
    OB_B(c.xyz, vec3(0.309017, -0.809017, 0.5), k0.w);
    OB_B(c, vec4(1.0, -1.0, -1.0, 1.0), k0.z);
    OB_B(c.xzw, vec3(0.5, -0.309017, -0.809017), k0.y);
    OB_B(c.xyw, vec3(0.809017, -0.309017, -0.5), k0.x);
    c *= s1;
    return c;
}

/** The far side and what the wires mirror: oil in contours on the dark. */
vec3 obSky(vec3 d, float rough) {
    vec2 o = obOil(vec4(d.zxy, 0.3 + 0.5 * d.y));
    float s = 2.2 * o.x;
    float e = fract(s);
    float n = floor(s);
    float w = max(clamp(fwidth(s) * 1.2, 0.02, 0.5), rough);
    e = mix(e, 0.5 + 0.5 * sin(OB_TAU * s), rough);
    n = mix(n, s, rough);
    vec3 c = obInk(0.55 + 0.05 * n + 0.04 * o.y) * (0.05 + 0.40 * e * e);
    c += obInk(0.05 + 0.05 * n) * 0.7 * smoothstep(1.0 - 2.5 * w - 0.03, 1.0 - 0.4 * w, e) * smoothstep(0.5, 0.2, w);
    float fine = abs(fract(4.0 * s + o.y) - 0.5) * 2.0;
    c *= mix(0.65 + 0.5 * smoothstep(0.2, 0.9, fine), 1.0, rough);
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float barsIn = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.4 * climb);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;

    float tone = 0.64 * (k3 - 0.5) + 0.16 * sect + 0.05 * climb + 0.008 * clock.y + 0.08 * SND_CHORD_HUE + 0.12 * drop;
    for (int i = 0; i < 13; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.17 * sin(OB_TAU * x) + 0.45 * smoothstep(0.30, 0.45, x) * smoothstep(0.80, 0.62, x);
        vec3 c = 0.5 + 0.5 * cos(OB_TAU * (vec3(0.02, 0.35, 0.60) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.6), t);
    }

    // The corner's place in the chamber: weights that hand over from one corner to the next, a stage to a bar.
    float m = 0.5 * barsIn + 1.9 * sect + 3.0 * (k4 - 0.5) + 4.0 * neonForm() + 0.24 * snare;
    vec4 at = pow(vec4(0.5) + 0.5 * cos(m * 1.5707963 - vec4(0.0, 1.5707963, 3.1415927, 4.712389)), vec4(1.6));
    at += 0.02;
    float w1 = drop;
    vec4 v24 = normalize(at.x * OB_C24 + at.y * vec4(0.57735, 0.57735, 0.57735, 0.0) + at.z * vec4(0.816497, 0.408248, 0.408248, 0.0) + at.w * OB_D24);
    vec4 v120 = normalize(at.x * OB_C120 + at.y * vec4(0.850651, 0.262866, 0.425325, 0.16246) + at.z * vec4(0.934172, 0.178411, 0.288675, 0.110264) + at.w * OB_D120);
    gV[0] = v24;
    gV[1] = v120;
    vec4 n0[8];
    n0[0] = vec4(0.0, 0.0, 0.0, 1.0);
    n0[1] = vec4(-0.5, 0.5, 0.5, -0.5);
    n0[2] = vec4(0.707107, -0.707107, 0.0, 0.0);
    n0[3] = vec4(0.0, 0.707107, -0.707107, 0.0);
    n0[4] = vec4(0.0, 0.809017, -0.309017, -0.5);
    n0[5] = vec4(-0.309017, 0.0, 0.809017, 0.5);
    n0[6] = vec4(0.309017, -0.5, 0.0, -0.809017);
    n0[7] = vec4(0.0, 0.309017, -0.5, 0.809017);
    for (int i = 0; i < 8; i++) {
        vec4 v = i < 4 ? v24 : v120;
        gE[i / 4][i % 4] = normalize(n0[i] - dot(n0[i], v) * v);
    }

    float blow = 2.0 * k0;
    float cord = mix(0.010, 0.046, k4) * (1.0 + 0.6 * uFrontLayer);
    float air = 0.80 + 0.06 * blow + 0.24 * blow * (bass - 0.45) + 0.05 * tight;
    gRho[0] = cord * smoothstep(1.0, 0.35, w1);
    gRho[1] = 0.21 * cord * smoothstep(0.0, 0.65, w1);
    gRA[0] = 0.5236 * min(air, 1.12) * smoothstep(0.9, 0.2, w1);
    gRB[0] = (0.17 + 0.20 * clamp(uSpawn, 0.0, 1.0) + 0.14 * blow * bass) * smoothstep(0.9, 0.2, w1);
    gRA[1] = 0.31416 * min(air, 1.12) * smoothstep(0.1, 0.8, w1);
    gRB[1] = (0.072 + 0.03 * clamp(uSpawn, 0.0, 1.0) + 0.045 * blow * bass) * smoothstep(0.1, 0.8, w1);
    gHalf = vec2(tan(0.5 * gRA[0]), tan(0.5 * gRA[1]));
    float feed = (0.5 + 0.7 * clamp(uFractal, 0.0, 1.0)) * mix(0.035, 0.085, k4);
    gIn[0] = feed * smoothstep(0.6, 0.1, w1);
    gIn[1] = 0.6 * feed * smoothstep(0.5, 1.0, w1);

    float go = clock.x * 0.16 + clock.y * 0.10;
    gTurn = obRot4(0.9 + go * 1.3 + 0.8 * sect, 0.4 + go * 0.8, 0.5 * sin(0.3 * go + sect));
    gTurn2 = obRot4(-0.21 * clock.y, 0.27 * clock.y, 0.4);
    gRing = 3.4 * (1.0 - kick);
    gRingK = blow * smoothstep(0.02, 0.3, kick) * 0.9;
    gOil = clock.y + 0.6 * clock.x;
    gSwirl = 0.05 + 0.95 * k2 + 0.3 * neonFlow() + 0.10 * mids;
    gBands = mix(0.25, 4.2, k1 * k1 * 0.7 + 0.3 * k1);
    gFine = mix(1.35, 3.0, k1);
    gBend = 0.10 * neonFlow() + 0.08 * neonChaos() + 0.08 * max(k2 - 0.5, 0.0);
    gSlack = 0.92 / (1.0 + 1.7 * gBend);

    // The eye: round the ball of foam, nearer with the build, and in the drop into its middle.
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float far = mix(3.6, 1.35, k5) * mix(1.25, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.16 * sin(0.45 * clock.x)) * (1.0 - 0.38 * tight) * (1.0 + 0.3 * uBackLayer);
    far = mix(far, mix(1.1, 0.25, k5), drop) * (1.0 - 0.25 * uCamDolly);
    float way = 0.24 * clock.x + 1.3 * sect + 0.3 * clamp(uCamPos.x, -1.5, 1.5);
    float lift = 0.5 * sin(0.31 * clock.x + 1.0) + 0.3 * tight;
    vec3 ro = far * vec3(sin(way) * cos(lift), sin(lift), cos(way) * cos(lift));
    vec3 fw = normalize(-ro + 0.25 * far * vec3(sin(0.5 * clock.y), cos(0.37 * clock.y), 0.0));
    vec3 rt = normalize(cross(vec3(0.15 * sin(0.2 * clock.x), 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.95, 0.60, drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.3 / (uResolution.y * max(focal, 0.2));
    gEye = ro;
    gClear = 0.16 * far + 0.10;
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    gKey = normalize(0.7 * rt + (0.2 + 1.0 * high) * up - 0.55 * fw);

    vec3 col = vec3(0.0);
    vec3 thr = vec3(1.0);
    float t = 0.03;
    float last = 1e3;
    float lastT = 0.0;
    int films = 0;
    bool hit = false;
    int most = int(clamp(uSteps * 0.86, 40.0, float(OB_STEPS)));
    float halo = 0.0;
    float wire = 0.0;
    float along = 0.0;
    vec3 n = vec3(0.0);
    vec3 at3 = vec3(0.0);
    int tap = 0;
    for (int i = min(int(uLife), 0); i < OB_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) {
            o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
            at3 = ro + rd * t + o * max(px * t, 0.0008);
        } else at3 = ro + rd * t;
        float d = obMap(at3);
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        float f = gFilm;
        if (i > 0 && f * last < 0.0 && films < OB_FILMS) {
            // Through a skin: where, whose, and at what slant.
            float tc = mix(lastT, t, last / (last - f));
            vec3 p = ro + rd * tc;
            vec4 z = gTurn * obLift(p);
            int h = gKind / 2;
            vec4 c = (gKind & 1) == 0 ? (h == 0 ? OB_C24 : OB_C120) : (h == 0 ? OB_D24 : OB_D120);
            vec4 home = h == 0 ? obHome24(z, c) : obHome120(z, c);
            vec4 flat_ = home * gTurn;
            float cosR = cos((gKind & 1) == 0 ? gRA[h] : gRB[h]);
            vec3 nn = normalize(p * (cosR + flat_.w) - flat_.xyz);
            float nd = dot(nn, rd);
            if (nd > 0.0) nn = -nn;
            float c1 = min(abs(nd), 1.0);
            float rim = 1.0 - c1;
            vec2 oil = obOil(z);
            float id = fract(dot(home, vec4(3.17, 5.71, 7.13, 9.37)));
            float note = sndChroma(floor(id * 12.0));
            note = note * note * live;
            float thick = gBands * (oil.x + 0.35 * oil.y) + 1.1 * rim * rim + 0.4 * id;
            float band = fract(2.0 * thick);
            float wide = 0.06 + 0.25 * smoothstep(0.0, 0.05, px * tc * gBands);
            vec3 own = obInk(0.5 * thick + 0.3 * id);
            float fade = smoothstep(0.05, 0.5, tc / far);
            vec3 film = own * (0.035 + 0.75 * rim * rim * rim + 0.22 * note);
            film += obInk(0.5 * thick + 0.45) * (0.12 + 0.55 * rim) * smoothstep(wide, 0.0, abs(band - 0.5)) * smoothstep(0.0, 0.4, k1 + 0.1);
            film += mix(own, vec3(1.0), 0.35) * 1.1 * pow(rim, 7.0);
            vec3 back = reflect(rd, nn);
            float g = dot(back, gKey);
            float bars = smoothstep(-0.2, 0.2, sin(26.0 * dot(back, rt)));
            film += vec3(1.0, 0.96, 0.9) * (0.9 * smoothstep(0.93, 0.96, g) * bars + 0.10 * pow(max(g, 0.0), 12.0));
            float chi = 2.0 * atan(length(p)) - gRing;
            film *= exp(-0.30 * max(tc / far - 0.6, 0.0)) * (1.0 - 0.25 * drop);
            film += own * gRingK * exp(-40.0 * chi * chi) * 0.28;
            col += thr * film * fade;
            thr *= mix(vec3(1.0), mix(vec3(0.93), 0.45 + 0.55 * own, 0.35 + 0.5 * k3) * (1.0 - 0.35 * rim * rim), fade);
            films++;
        }
        last = f;
        lastT = t;
        float eps = px * t;
        halo += 0.010 * exp(-d / (0.02 * (1.0 + t))) * (gWire < 0.5 ? 1.0 : 0.4);
        if (d < eps) { hit = true; wire = gWire; along = gAlong; continue; }
        if (i >= most || t > 16.0) break;
        t += clamp(min(d, abs(f) * 0.9 + 0.02 * (1.0 + 0.4 * t)), 0.5 * eps, 1.6);
    }

    vec3 look = rd;
    vec3 metal = vec3(1.0);
    if (hit) {
        n = n == vec3(0.0) ? -rd : normalize(n);
        look = reflect(rd, n);
    }
    vec3 env = obSky(look, hit ? 1.0 : 0.0);
    if (hit) {
        vec3 p = ro + rd * t;
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - c1, 3.0);
        float lit = 0.5 + 0.5 * dot(n, gKey);
        float bead = exp(-along * along * 500.0);
        // The cords are wound: rings along them, as fine as TEXTURE asks.
        float turn = fract(along * mix(12.0, 60.0, k1) - 0.35 * gOil);
        float ring = smoothstep(0.32, 0.5, abs(turn - 0.5)) * smoothstep(0.35, 0.05, 60.0 * px * t * k1 / (1.0 + dot(p, p)));
        vec3 own = obInk(0.10 + 0.55 * wire + 0.45 * drop + 0.8 * along + 0.10 * length(p));
        vec3 c = own * (0.10 + 0.75 * lit * lit) + env * (0.5 + 0.9 * fr);
        c += mix(own, vec3(1.0, 0.95, 0.85), 0.5) * pow(max(dot(look, gKey), 0.0), 24.0) * (0.9 + 1.5 * hat);
        c = mix(c, obInk(0.45 + 0.55 * wire) * (0.15 + 0.9 * lit), ring * min(1.6 * k1, 1.0) * 0.75);
        c += obInk(0.35 + 0.55 * wire) * bead * (0.25 + 0.9 * hat);
        float chi = 2.0 * atan(length(p)) - gRing;
        c += mix(own, obInk(0.42), 0.5) * gRingK * exp(-40.0 * chi * chi) * 0.40;
        c *= exp(-0.42 * max(t / far - 0.3, 0.0)) * (0.22 + 0.78 * lit) * (1.0 - 0.35 * drop);
        env = c * mix(1.0, 0.8, wire);
    } else env *= 0.6;
    col += thr * env;
    col += obInk(0.12) * halo * (0.22 + 0.1 * gRingK);
    col *= 1.0 - 0.15 * smoothstep(0.7, 2.0, length(uv));
    // A soft shoulder that keeps the hue.
    col /= 1.0 + 0.30 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.30 * neonGlow()), 1.0);
}
