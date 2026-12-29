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
//#include lib_opal

// Opal Ribbon: one-sided ribbons of opal wound in shells round a ring, each shell of them inside the next, without end.
//
// Fractal family: Lawson's ruled surfaces in the three-sphere (the Moebius band, the Klein bottle, twisted tori), the
// places where p arg(z) + q arg(w) keeps one value, brought into our space by stereographic projection.
//
// The three-sphere is filled by tori, nested from one ring to the axis through its middle. They are cut into shells of
// one size on the logarithm of the way between ring and axis, so each is a smaller copy of the one round it; the ribbons
// of a shell wind p times the long way and q the short way, and roll over as they go, so an odd one has a single side.
// The stone is opal: grains, each a lattice of its own that sends back one colour, which turns with the look; and in it
// a plait is laid, a finer plait in each of its loops, and a finer in those.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the ribbons spread; its clock winds them on and turns the look
//   kick       a wave of width runs from the ring through all the shells to the axis, and out over the sky
//   snare      every ribbon rolls over on its length and swings back
//   hats       the plaits and the hems light up
//   mids       the ribbons sway
//   build      bar by bar: the winding thins to threads and widens into another; each ribbon splits in three
//   drop       the sphere turns through infinity, the ring becomes a straight line, and we fly down the inside of a
//              sixfold flower of ribbons
//   section    another winding, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Beat Width    how far bass and kick spread the ribbons and snares roll them
//   TEXTURE  Plaits        smooth ribbons of plain stone .. frills on frills, plaits within plaits
//   FLOW     Sway          taut, exact windings .. ribbons adrift
//   TONE     Black-white   black opal with deep fire .. milky white opal, in other hues
//   BUILD    Ribbon Width  threads .. broad sails that nearly close
//   SPACE    Turn-over     far and whole .. close, and turned through infinity
//
// Complexity (Morph) splits the ribbons, Warp and Turbulence set them adrift, Fractal strengthens the plaits, Front layer
// lets them come nearer the eye, Back layer opens the sky's shells, Life hangs small worlds in it.
//
// Written from the mathematics; no code was taken from any published shader.

#define RB_TAU 6.2831853
#define RB_STEPS 104

/**
 * How the ribbons of each shell wind, from the ring outward to the axis: turns the long way, turns the short way, half
 * twists, and which way they roll. Three arrangements, and the drop's.
 */
const vec4 RB_WIND[20] = vec4[20](
    vec4(3.0, 8.0, 3.0, 1.0), vec4(3.0, -5.0, 3.0, -1.0), vec4(3.0, 2.0, 3.0, 1.0), vec4(6.0, -3.0, 3.0, -1.0), vec4(15.0, 3.0, 3.0, 1.0),
    vec4(5.0, 13.0, 5.0, -1.0), vec4(5.0, 8.0, 5.0, 1.0), vec4(5.0, -3.0, 5.0, -1.0), vec4(10.0, 3.0, 5.0, 1.0), vec4(20.0, -5.0, 5.0, -1.0),
    vec4(2.0, -9.0, 1.0, 1.0), vec4(2.0, 6.0, 2.0, 1.0), vec4(4.0, 4.0, 1.0, 1.0), vec4(8.0, 2.0, 1.0, 1.0), vec4(16.0, 4.0, 3.0, -1.0),
    vec4(2.0, 12.0, 6.0, 1.0), vec4(4.0, -6.0, 6.0, -1.0), vec4(5.0, 6.0, 6.0, 1.0), vec4(10.0, -6.0, 6.0, -1.0), vec4(18.0, 6.0, 6.0, 1.0));

vec3 gInk[12];
vec4 gWindA[5];    // P, M, twist and handedness of the ribbons in each shell
vec4 gWindB[5];
float gMixW;
mat2 gTurnA;
mat2 gTurnB;
mat2 gTurnC;
float gSpin;
float gRoll;
float gWide;
float gThin;
float gSplit;
float gOpen;
float gShift;
float gRing;
float gRingK;
float gBend;
float gMilk;
float gFrill;
float gFire;
float gGrain;
float gNear;
float gLace;
float gRun;
float gT;
vec3 gEye;
float gFront;
// what rbMap met
vec2 gFlat;       // across the ribbon and along it
float gShell;
float gUnit;
float gCore;

mat2 rbRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 rbInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float rbHash(vec2 c) {
    vec3 q = fract(vec3(c.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

vec4 rbSphere(vec3 p, out float k) {
    float r2 = dot(p, p);
    k = 2.0 / (1.0 + r2);
    vec4 s = vec4(2.0 * p, r2 - 1.0) / (1.0 + r2);
    s.xw = gTurnA * s.xw;
    s.yz = gTurnB * s.yz;
    return s;
}

/** A ribbon's cross-section in its shell, unit = the shell's height: across, through. */
vec2 rbCross(vec4 wind, float rho, float a, float b, vec2 r2) {
    float th = wind.x * a + wind.y * b - gSpin * sign(wind.w);
    th -= RB_TAU * floor(th / RB_TAU + 0.5);
    float g = sqrt(wind.x * wind.x * r2.y + wind.y * wind.y * r2.x);
    return vec2(rho, th / g);
}

float rbBox(vec2 q, float w, float t) {
    vec2 e = abs(q) - vec2(w - 0.5 * t, 0.5 * t);
    return length(max(e, 0.0)) + min(max(e.x, e.y), 0.0) - 0.5 * t;
}

float rbMap(vec3 p) {
    float eye = length(p - gEye);
    p += gBend * sin(p.yzx * 1.3 + vec3(0.0, 2.0, 4.0) + 0.3 * gT);
    float k;
    vec4 s = rbSphere(p, k);
    vec2 r2 = vec2(dot(s.xy, s.xy), dot(s.zw, s.zw)) + 1e-6;
    float rho = 0.5 * log(r2.x / r2.y) + gShift;
    float a = atan(s.y, s.x) + gRun, b = atan(s.w, s.z);
    float j = clamp(floor(rho + 0.5), -2.0, 2.0);
    float rc = rho - j;
    int i = int(j) + 2;
    float u = sqrt(r2.x * r2.y);
    float swell = gRingK * exp(-3.0 * (rho - gRing) * (rho - gRing));
    float near_ = smoothstep(gNear, gNear + 1.7, eye);
    float wide = min(gWide * (1.0 + swell), 0.45) * near_;
    float d = 1e3;
    // The arrangement that goes thins to threads and is gone while the next one widens out of threads.
    for (int m = 0; m < 2; m++) {
        float is = m == 0 ? 1.0 - smoothstep(0.1, 0.75, gMixW) : smoothstep(0.25, 0.9, gMixW);
        if (is <= 0.0) continue;
        vec4 wind = m == 0 ? gWindA[i] : gWindB[i];
        float way = abs(wind.x) > abs(wind.y) ? b : a;
        float frill = 0.6 * (0.5 - 0.5 * cos(6.0 * way)) + 0.28 * (0.5 - 0.5 * cos(18.0 * way)) + 0.12 * (0.5 - 0.5 * cos(54.0 * way));
        float w = wide * is * (1.0 - gFrill * frill), thin = gThin * near_ * min(2.0 * is, 1.0);
        float ph = 0.5 * wind.z * way + gRoll * wind.w;
        vec2 q = rbRot(ph) * rbCross(wind, rc, a, b, r2);
        float e = rbBox(q, w, thin);
        if (gSplit > 0.0) {
            float cell = 0.62 * w;
            float n = clamp(floor(q.x / cell + 0.5), -1.0, 1.0);
            vec2 q2 = rbRot(3.0 * ph + n) * vec2(q.x - n * cell, q.y);
            e = mix(e, rbBox(q2, 0.36 * cell, 0.6 * thin), gSplit);
        }
        e += 0.03 * smoothstep(0.15, 0.0, is);
        if (e < d) { d = e; gFlat = vec2(q.x / w, way); }
    }
    float c0 = sqrt(min(r2.x + 10.0 * gOpen, r2.y + 4.0 * gOpen)) - 0.05 * (1.0 + 2.0 * swell);
    gShell = j;
    if (c0 < d * u) gFlat = vec2(sin(2.0 * (r2.x < r2.y ? a : b)), r2.x < r2.y ? b : a);
    gUnit = u / k;
    // Never step past a shell without looking at it.
    if (abs(rho) < 2.5) d = min(d, max(0.5 - abs(rc), 0.03));
    d *= u;
    // The two circles everything winds round.
    float c = c0;
    gCore = c < d ? 1.0 : 0.0;
    d = min(d, c) / k;
    return max(d, 0.25 - eye);
}

/** Opal: grains, each a lattice of its own that sends back one colour, which turns with the look. */
vec3 rbFire(vec2 g, vec3 n, vec3 v, float hue) {
    vec2 c = floor(g), f = g - c;
    float d1 = 9.0, d2 = 9.0;
    vec2 id = c;
    for (int i = 0; i < 9; i++) {
        vec2 o = vec2(float(i % 3), float(i / 3)) - 1.0;
        vec2 q = vec2(c.x + o.x, mod(c.y + o.y, 21.0));
        vec2 h = vec2(rbHash(q), rbHash(q + 57.0));
        vec2 r = o + 0.15 + 0.7 * h - f;
        float d = dot(r, r);
        if (d < d1) { d2 = d1; d1 = d; id = q; } else d2 = min(d2, d);
    }
    float h1 = rbHash(id + 11.0), h2 = rbHash(id + 23.0), h3 = rbHash(id + 41.0);
    vec3 l = normalize(n + 1.1 * (vec3(h1, h2, h3) - 0.5));
    float x = dot(l, v);
    float lit = 0.25 + 1.2 * pow(0.5 + 0.5 * sin(9.0 * x + 6.0 * h1), 3.0);
    float edge = smoothstep(0.0, 0.12, sqrt(d2) - sqrt(d1));
    return rbInk(hue + 0.55 * x + 0.22 * (h2 - 0.5)) * lit * (0.35 + 0.65 * edge);
}

/** A plait drawn along the ribbon, and in each of its loops a finer one, and in those a finer: x 1 on a thread. */
vec3 rbLace(vec2 g, float w) {
    float x = g.x, y = g.y, on = 0.0, hue = 0.0, deep = 0.0, h = 1.0;
    for (int l = 0; l < 4; l++) {
        float c = 0.7 * h * abs(sin(y));
        float e = abs(x) - c;
        float a = 0.05 * h + 1.5 * w;
        float n = smoothstep(a, 0.3 * a, abs(e)) * clamp(0.3 * h / (3.0 * w + 0.001) - 0.4, 0.0, 1.0);
        if (n > on) { on = n; hue = float(l); }
        if (e < 0.0) { deep += 1.0; h = 0.5 * c; x = e + h; }
        else { h = 0.5 * (h - c); x = e - h; }
        h = max(h, 0.001);
        y = 2.0 * y + 0.7;
    }
    return vec3(on, hue, deep);
}

/** The far sphere of directions, wound with the same shells. */
vec3 rbSky(vec3 d) {
    float k;
    vec3 p = d * 1.9 * (1.0 + 0.4 * uBackLayer);
    for (int i = 0; i < 2; i++) p += 0.35 * sin(p.zxy * 1.7 + vec3(0.23, 0.31, 0.19) * gT + vec3(0.0, 2.0, 4.0));
    vec4 s = rbSphere(p.zxy, k);
    vec2 r2 = vec2(dot(s.xy, s.xy), dot(s.zw, s.zw)) + 1e-5;
    float rho = 0.5 * log(r2.x / r2.y);
    float a = atan(s.y, s.x), b = atan(s.w, s.z);
    float ring = gRingK * exp(-4.0 * (rho - gRing) * (rho - gRing));
    float th = 3.0 * a + 2.0 * b + 1.4 * sin(2.0 * rho) + 0.3 * gT;
    float u = 1.6 * rho + 0.5 * sin(th) + 0.4 * ring;
    float v = 0.5 + 0.5 * sin(th + 2.0 * u);
    float f = fract(2.0 * u);
    float n = floor(2.0 * u);
    float w = 0.06;
    vec3 c = rbInk(0.55 + 0.07 * n) * (0.06 + 0.55 * f * f * v);
    float line_ = smoothstep(1.0 - 2.0 * w, 1.0 - w, f) * (1.0 - smoothstep(1.0 - 0.3 * w, 1.0, f));
    c += rbInk(0.78 + 0.07 * n) * line_ * (0.25 + 0.4 * v);
    float t = abs(fract(th / RB_TAU * 4.0 + u) - 0.5);
    c += rbInk(0.35 + 0.2 * v) * 0.22 * smoothstep(0.08, 0.0, t) * f;
    // Between the great bands, the same winding eight times finer.
    float g = 0.5 + 0.5 * cos(8.0 * RB_TAU * u + 2.0 * sin(3.0 * th));
    c *= 0.62 + 0.75 * g * g;
    float s8 = fract(4.0 * th / RB_TAU + 3.0 * u);
    c += rbInk(0.15 + 0.07 * n) * 0.16 * smoothstep(0.75, 1.0, s8) * smoothstep(0.35, 0.9, f);
    return c * (1.0 + ring);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = neonSparkle() * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float climb = SND_CLIMB, drop = SND_IN_DROP;
    gT = uSoundTimeSped.x * 0.7 + uSoundTimeSped.y * 0.5;
    float tone = 0.7 * (k3 - 0.5) + 0.015 * gT + 0.17 * SND_SECTION_GLIDE + 0.05 * climb;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        vec3 c = 0.5 + 0.5 * cos(RB_TAU * (vec3(0.95, 0.30, 0.60) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.6), t);
    }
    // Neighbouring Fibonacci numbers: each shell winds as steeply as the one it is wrapped in.
    float st = SND_SECTION_GLIDE + smoothstep(1.6, 2.4, climb) + smoothstep(3.0, 3.8, climb);
    float into = smoothstep(0.1, 0.9, fract(st));
    int one = int(floor(st)) % 3, two = (one + 1) % 3;
    if (drop > 0.0) { if (into > 0.5) one = two; two = 3; into = drop; }
    for (int i = 0; i < 5; i++) {
        gWindA[i] = RB_WIND[5 * one + i];
        gWindB[i] = RB_WIND[5 * two + i];
    }
    gMixW = into;
    gOpen = drop;
    gNear = 0.7 - 0.5 * drop - 0.3 * uFrontLayer;
    gLace = 1.4 * max(k1 - 0.15, 0.0) + 0.5 * uFractal;
    gFrill = 0.12 + 1.0 * pow(max(k1 - 0.4, 0.0) / 0.6, 1.3) + 0.2 * uFractal;
    gFrill = clamp(gFrill * min(4.0 * k1, 1.0), 0.0, 0.92);
    gMilk = sqr(max(k3 - 0.35, 0.0) / 0.65);
    gFire = mix(1.5, 0.8, k3);
    gGrain = 1.0 + max(k1 - 0.5, 0.0) * 2.0;
    gRun = 0.15 * gT;
    gSpin = 0.5 * gT;
    gRoll = 0.35 * gT + 0.5 * pulse * snare;
    gWide = mix(0.10, 0.50, k4) * (1.0 + 0.1 * drop) * (1.0 + 0.6 * pulse * (bass - 0.5));
    gThin = 0.03;
    gSplit = max(smoothstep(0.5, 1.5, climb), smoothstep(0.35, 0.9, neonForm())) * (1.0 - drop);
    gShift = 0.35 * sin(0.17 * gT);
    gRing = mix(-2.5, 2.5, 1.0 - kick);
    gRingK = 0.7 * pulse * smoothstep(0.02, 0.3, kick);
    gBend = 0.24 * k2 * k2 * (0.7 + 0.6 * mids) + 0.03 * k2 + 0.2 * neonFlow() + 0.12 * neonChaos();
    float over = (0.30 * sin(0.11 * gT) + 1.1 * (k5 - 0.5)) * (1.0 - drop) + 1.5708 * drop;
    gTurnA = rbRot(over);
    gTurnB = rbRot((0.25 * sin(0.13 * gT + 1.0) + 0.2 * climb) * (1.0 - drop));

    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float dist = 3.6 * mix(1.4, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.3 * uCamDolly) * mix(1.35, 0.65, k5);
    float yaw = 0.27 * gT, tip = 0.75 + 0.6 * sin(0.33 * gT);
    dist *= 1.0 + 0.22 * sin(0.41 * gT + 1.0);
    vec3 fw = -vec3(cos(tip) * sin(yaw), cos(tip) * cos(yaw), sin(tip));
    fw = normalize(mix(fw, vec3(0.05, 1.0, 0.03), drop));
    vec3 rt = normalize(cross(vec3(0.02, 0.0, 1.0), fw));
    mat3 pose = mat3(rt, cross(fw, rt), fw) * uCamBasis;
    vec3 ro = -fw * dist;
    gEye = ro;
    vec3 rd = normalize(pose * vec3(uv, uCamFocal));
    float px = 1.0 / (uResolution.y * uCamFocal);

    float t = 0.1, through = 1.0;
    vec3 col = vec3(0.0), P = ro, n = vec3(0.0), kept = vec3(0.0);
    vec2 flat_ = vec2(0.0);
    float eps = 0.001, glow = 0.0;
    int tap = -1, hits = 0;
    int most = int(min(uSteps, float(RB_STEPS)));
    for (int i = 0; i < RB_STEPS + 12; i++) {
        vec3 o = tap < 0 ? vec3(0.0) : 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        vec3 p = tap < 0 ? ro + rd * t : P + o * eps;
        float d = rbMap(p);
        if (tap < 0) {
            if (d < px * t * 1.2) {
                P = p; tap = 0; n = vec3(0.0); eps = max(px * t, 0.002);
                flat_ = gFlat; kept = vec3(gShell, gUnit, gCore);
                continue;
            }
            if (i > most || t > 12.0) break;
            t += d * 0.75;
        } else {
            n += o * d;
            if (++tap < 4) continue;
            tap = -1;
            n = unitOr(n, -rd);
            float ndv = min(abs(dot(n, rd)), 1.0);
            float fr = pow(1.0 - ndv, 3.0);
            float hue = 0.10 * kept.x + 0.08 * sin(flat_.y) + 0.3 * kept.z;
            vec3 lace = rbLace(vec2(flat_.x, 4.0 * flat_.y - 0.6 * gT), px * t / kept.y);
            float edge = smoothstep(0.92, 0.98, abs(flat_.x));
            float sun = clamp(0.5 + 0.5 * dot(n, vec3(0.45, 0.35, 0.82)), 0.0, 1.0);
            vec3 fire = rbFire(vec2(flat_.x * 2.2 * gGrain + 7.0 * kept.x, flat_.y / RB_TAU * 21.0), n, -rd, hue + 0.07 * lace.z);
            vec3 milk = rbInk(hue + 0.45) * 0.10 + mix(vec3(0.05, 0.055, 0.07), vec3(0.62, 0.60, 0.68), gMilk);
            fire *= gFire;
            vec3 c = (milk + fire * mix(1.5, 0.7, mod(lace.z, 2.0))) * (0.15 + 0.95 * sun * sun);
            c += rbInk(hue + 0.45 + 0.1 * lace.y) * lace.x * gLace * (0.30 + 0.9 * hat) * (0.4 + 0.6 * sun);
            // The hem is a cord, laid of turned threads.
            float cord = 0.5 + 0.5 * sin(64.0 * flat_.y + 3.0 * gT + 5.0 * dot(n, vec3(0.3, 0.5, 0.8)));
            cord = mix(cord * cord, 0.45, clamp(40.0 * px * t / kept.y, 0.0, 1.0));
            c += rbInk(hue + 0.25 + 0.15 * cord) * edge * (0.25 + 0.75 * cord + 0.8 * hat);
            c += vec3(1.0, 0.96, 0.9) * pow(max(dot(reflect(rd, n), vec3(0.45, 0.35, 0.82)), 0.0), 30.0) * 0.8;
            c += rbInk(hue + 0.7) * fr * 0.35;
            float wave = kept.x - gRing;
            c *= 1.0 + 1.6 * gRingK * exp(-3.0 * wave * wave);
            float fog = exp(-0.12 * t);
            col += c * through * fog;
            through *= 0.30;
            if (++hits == 2) break;
            t += max(0.03, 8.0 * px * t);
        }
    }
    col += rbSky(rd) * through;
    fragColor = vec4(neonFinish(col, 1.25), 1.0);
}
