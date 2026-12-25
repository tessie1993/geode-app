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

// Opal Rings: cages of rings, ring laced into ring, hung in one another like a gyroscope and turned inside out.
//
// Fractal family: Dupin cyclides (what inversion makes of a ring torus) under a group of inversions. A cage is the great
// circles of an octahedron and a hoop round each of its corners and faces; every hoop is a mirror too, and through it the
// whole cage is seen again, bent into it, and through each of those hoops again. The hoops always kiss; how the way
// between a corner and a face is shared out slides, and the lace passes from stars to wheels to whorls.
//
// Cages stand in cages, each larger than the last by the same share, born at the middle and growing outward for ever. The
// lot is turned over in the three-sphere, so that an inner cage can come to hold the outer ones. On each ring lie
// Villarceau's circles, the slanted ones that cut a torus in two whole rings. The sky is a cage as well, drawn in light.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the thickness of the rings; its clock lets the cages grow and slides the lace
//   kick       a swelling runs outward from cage to cage and over the sky
//   snare      the cages are knocked round, each against the next
//   mids       ripples between the rings of the sky
//   hats       the slanted circles flash
//   build      bar by bar another cage closes round the last, another lace, and the whole begins to turn inside out
//   drop       through the bars: we hang in the middle of a cage, the others outside it, and they grow out past us
//   section    another lace, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Ring Swell    how far bass and kick swell the rings and snares knock them round
//   TEXTURE  Lace          a bare gyroscope .. rings in rings in rings, inlaid
//   FLOW     Inside Out    turned back on itself one way .. the other, and the sky stirred
//   TONE     Stone         dark opal .. pale opal, in other hues
//   BUILD    Thickness     wires .. fat rings that close their own holes
//   SPACE    Nearness      a small far ornament .. in among the bars
//
// Complexity (Morph) slides the lace on, Warp turns the sphere, Turbulence bends the bars, Fractal deepens the lace, Front
// layer thickens the rings, Back layer opens the sky, Life hangs small worlds in it.
//
// Written from the mathematics; no code was taken from any published shader.

#define RG_TAU 6.2831853
#define RG_STEPS 110

vec3 gInk[12];
float gT;
float gSlide;     // which hoops are wide, from cage to cage
float gTube;
float gFlow;      // how far the cages have moved out
float gRing;      // the kick, in cages
float gRingK;
float gSwing;
mat2 gOver;
mat2 gOver2;
vec3 gEye;
// what rgMap met
vec3 gLocal;
vec4 gHoop;       // the ring's axis and its middle's height along it
float gLevel;
float gCage;
float gSize;
float gFat;
float gPix;
float gMost;     // the outermost cage
float gLeast;
float gStir;
float gDeep;     // how many times the cage is seen through its hoops
float gBend;

mat2 rgRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec3 rgInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}
float rgHash(vec2 c) {
    vec3 q = fract(vec3(c.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

#define RG_LAP 0.72

/** The way to one ring: its axis, its middle's height along that, its radius. */
void rgRing(vec3 p, vec4 hoop, float r, float fat, float s, float level, inout float d) {
    float h = dot(p, hoop.xyz);
    float l = sqrt(max(dot(p, p) - h * h, 0.0));
    float e = (length(vec2(l - r, h - hoop.w)) - fat * r) / s;
    if (e < d) { d = e; gLocal = p; gHoop = hoop; gLevel = level; gSize = r / s; gFat = fat; }
}

/** One cage: the great circles of an octahedron, the hoops round its corners and faces, and all of it turned out again through every hoop. */
float rgCage(vec3 p, float al, float fat, float pix) {
    // The two kinds of hoop kiss, whatever their share of the way between a corner and a face.
    float be = 0.9553 - al;
    vec4 A = vec4(1.0, 0.0, 0.0, cos(al)), B = vec4(0.57735, 0.57735, 0.57735, cos(be));
    float ra = sin(al), rb = sin(be);
    float s = 1.0, d = 1e3;
    for (int i = 0; i < 6; i++) {
        if (s * pix > (fat > 0.0 ? 0.22 * fat : 0.05)) break;
        p = abs(p);
        if (p.x < p.y) p.xy = p.yx;
        if (p.x < p.z) p.xz = p.zx;
        if (p.y < p.z) p.yz = p.zy;
        float lv = float(i);
        float f = fat * clamp(gDeep - lv, 0.0, 1.0);
        if (lv > 0.0 && gDeep < lv + 0.05) break;
        rgRing(p, vec4(0.0, 0.0, 1.0, 0.0), 1.0, 0.55 * f, s, lv, d);
        rgRing(p, A, ra, f, s, lv + 0.33, d);
        rgRing(p, B, rb, f, s, lv + 0.66, d);
        vec3 c = A.xyz / A.w;
        float R2 = ra * ra / (A.w * A.w);
        vec3 q = p - c;
        float r2 = dot(q, q);
        if (r2 > R2) {
            c = B.xyz / B.w;
            R2 = rb * rb / (B.w * B.w);
            q = p - c;
            r2 = dot(q, q);
            if (r2 > R2) break;
        }
        float k = R2 / max(r2, 1e-5);
        p = c + q * k;
        s *= k;
    }
    return d;
}

float rgMap(vec3 p) {
    float eye = length(p - gEye);
    p += gBend * sin(p.yzx * 2.1 + vec3(0.0, 2.0, 4.0) + 0.4 * gT);
    // Turned over in the three-sphere: what is inside comes to be outside.
    float r2 = dot(p, p);
    vec4 s = vec4(2.0 * p, r2 - 1.0) / (1.0 + r2);
    s.xw = gOver * s.xw;
    s.yz = gOver2 * s.yz;
    p = s.xyz / max(1.0 - s.w, 1e-4);
    float k = (1.0 + dot(p, p)) / (1.0 + r2);
    float rho = log(max(length(p), 1e-5)) - gFlow;
    float j = floor(rho / RG_LAP + 0.5);
    float rc = rho - j * RG_LAP;
    float sc = exp(j * RG_LAP + gFlow);
    p /= sc;
    k /= sc;
    // Each cage turns on an axis of its own, the next one against it.
    float w = gSwing * (mod(j, 2.0) * 2.0 - 1.0) + 1.7 * j;
    p.xy = rgRot(w) * p.xy;
    p.yz = rgRot(0.6 * w + j) * p.yz;
    float x = j + gFlow / RG_LAP;
    float wave = x - gRing;
    float fat = gTube * (1.0 + gRingK * exp(-1.5 * wave * wave)) * smoothstep(0.1, 1.2, eye);
    float there = 1.0 - smoothstep(gMost - 0.7, gMost + 0.7, x);
    there *= smoothstep(gLeast - 0.7, gLeast + 0.7, x);
    fat *= there;
    gCage = j;
    float d = 1e3;
    if (there > 0.12) d = rgCage(p, 0.4777 + 0.33 * sin(gSlide + 1.9 * j), fat, gPix * eye * k);
    d = min(d, max(0.5 * RG_LAP - abs(rc), 0.03));
    gSize /= k;
    return max(d / k, 0.2 - eye);
}

vec3 rgFire(vec2 g, vec3 n, vec3 v, float hue, float wrap) {
    vec2 c = floor(g), f = g - c;
    float d1 = 9.0, d2 = 9.0;
    vec2 id = c;
    for (int i = 0; i < 9; i++) {
        vec2 o = vec2(float(i % 3), float(i / 3)) - 1.0;
        vec2 q = mod(c + o, wrap);
        vec2 h = vec2(rgHash(q), rgHash(q + 57.0));
        vec2 r = o + 0.15 + 0.7 * h - f;
        float d = dot(r, r);
        if (d < d1) { d2 = d1; d1 = d; id = q; } else d2 = min(d2, d);
    }
    float h1 = rgHash(id + 11.0), h2 = rgHash(id + 23.0), h3 = rgHash(id + 41.0);
    vec3 l = normalize(n + 1.1 * (vec3(h1, h2, h3) - 0.5));
    float x = dot(l, v);
    float lit = 0.25 + 1.2 * pow(0.5 + 0.5 * sin(9.0 * x + 6.0 * h1), 3.0);
    float edge = smoothstep(0.0, 0.12, sqrt(d2) - sqrt(d1));
    return rgInk(hue + 0.50 * x + 0.20 * (h2 - 0.5)) * lit * (0.35 + 0.65 * edge);
}

/** The far sphere is one more cage, drawn: its rings as lines of light, and level lines round them, as ripples are. */
vec3 rgSky(vec3 d, float px) {
    d.xz = rgRot(0.05 * gT) * d.xz;
    d.yz = rgRot(0.8 + 0.04 * gT) * d.yz;
    for (int i = 0; i < 2; i++) d += gStir * sin(d.yzx * 2.3 + vec3(0.21, 0.17, 0.26) * gT + vec3(0.0, 2.0, 4.0));
    d = normalize(d + 0.3 * uBackLayer * sin(d.zxy * 2.6 + 1.7));
    float e = rgCage(d, 0.4777 + 0.33 * sin(0.21 * gT + 2.0), 0.0, 3.0 * px);
    float x = e / gSize;
    float lv = gLevel;
    float w = px / gSize;
    float wave = gRingK * exp(-3.0 * (x * 3.0 - gRing) * (x * 3.0 - gRing));
    float f = fract(9.0 * x - 0.25 * gT);
    vec3 c = rgInk(0.55 + 0.11 * lv + 0.5 * x) * (0.05 + 0.42 * f * f * exp(-3.0 * x)) * smoothstep(0.5, 0.1, 9.0 * w);
    c += rgInk(0.75 + 0.11 * lv) * (0.02 + w) / (0.02 + w + x) * 0.30 * smoothstep(0.6, 0.0, x);
    return c * (1.0 + wave);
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
        vec3 c = 0.54 + 0.46 * cos(RG_TAU * (vec3(0.30, 0.66, 0.92) + t + 0.05 * sin(RG_TAU * 2.0 * t)));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.6), t);
    }
    float px = 1.0 / (uResolution.y * uCamFocal);
    gPix = px;
    gStir = 0.05 + 0.15 * k2 + 0.08 * mids;
    gDeep = 1.0 + 8.0 * k1 + 2.0 * uFractal;
    gBend = 0.10 * neonChaos() + 0.03 * neonFlow();
    gSlide = 0.32 * gT + 2.0 * SND_SECTION_GLIDE + 1.1 * climb + 2.5 * neonForm();
    gTube = mix(0.03, 0.25, k4) * (1.0 + 0.4 * uFrontLayer) * (1.0 + 0.5 * pulse * (bass - 0.5));
    gFlow = 0.13 * gT;
    gLeast = mix(-3.2, -1.0, drop);
    gMost = 0.6 + 0.5 * climb + 3.0 * drop;
    gRing = mix(-5.0, 4.0, 1.0 - kick);
    gRingK = 0.8 * pulse * smoothstep(0.02, 0.3, kick);
    gSwing = 0.22 * gT + 0.5 * pulse * snare;
    gOver = rgRot(0.35 * sin(0.2 * gT) + 0.25 * climb + 1.6 * (k2 - 0.5) + 0.5 * neonFlow());
    gOver2 = rgRot(0.3 * sin(0.17 * gT));
    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float dist = 3.2 * mix(1.5, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.3 * uCamDolly) * mix(1.35, 0.65, k5) * (1.0 + 0.2 * sin(0.41 * gT + 1.0));
    dist = mix(dist, -0.3, drop);
    float yaw = 0.27 * gT, tip = 0.45 + 0.5 * sin(0.33 * gT);
    vec3 fw = -vec3(cos(tip) * sin(yaw), sin(tip), cos(tip) * cos(yaw));
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float roll = 0.6 * sin(0.19 * gT + 0.7);
    mat3 pose = mat3(rt * cos(roll) + up * sin(roll), up * cos(roll) - rt * sin(roll), fw) * uCamBasis;
    vec3 ro = -fw * dist + (rt * 0.15 + vec3(0.0, 0.1, 0.0)) * drop, rd = normalize(pose * vec3(uv, uCamFocal));
    gEye = ro;

    float t = 0.05, through = 1.0, eps = 0.001;
    vec3 col = vec3(0.0), P = ro, n = vec3(0.0);
    vec3 lo = vec3(0.0);
    vec4 hoop = vec4(0.0), kept = vec4(0.0);
    int tap = -1, used = 0;
    int most = int(min(uSteps, float(RG_STEPS)));
    for (int i = 0; i < RG_STEPS + 4; i++) {
        vec3 o = tap < 0 ? vec3(0.0) : 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        vec3 p = tap < 0 ? ro + rd * t : P + o * eps;
        float d = rgMap(p);
        if (tap < 0) {
            if (d < px * t * 1.2) {
                P = p; tap = 0; eps = max(px * t, 0.0005);
                lo = gLocal; hoop = gHoop; kept = vec4(gLevel, gCage, gSize, gFat); used = i;
                continue;
            }
            if (i > most || t > 14.0) break;
            t += d * 0.8;
        } else {
            n += o * d;
            if (++tap < 4) continue;
            break;
        }
    }
    if (tap >= 4) {
        n = n == vec3(0.0) ? -rd : normalize(n);
        float fat = kept.w;
        vec3 e1 = cross(hoop.xyz, vec3(0.31, 0.77, 0.55));
        e1 /= max(length(e1), 1e-6);
        vec3 e2 = cross(hoop.xyz, e1);
        float h = dot(lo, hoop.xyz);
        float R = sqrt(max(1.0 - hoop.w * hoop.w, 1e-4));
        // Villarceau's angles: along them the slanted circles of the ring are straight lines.
        float a = angleOf(vec2(dot(lo, e1), dot(lo, e2)));
        float v = atan(h - hoop.w, length(lo - h * hoop.xyz) - R);
        float b = 2.0 * atan(sqrt((1.0 - fat) / (1.0 + fat)) * sin(0.5 * v), cos(0.5 * v));
        float hue = 0.075 * kept.x + 0.22 * kept.y;
        float w = px * t / (kept.z * fat);
        float sun = clamp(0.5 + 0.5 * dot(n, vec3(0.45, 0.62, 0.64)), 0.0, 1.0);
        float fr = pow(1.0 - min(abs(dot(n, rd)), 1.0), 3.0);
        float ao = clamp(1.2 - float(used) / 95.0, 0.2, 1.0);
        vec3 fire = rgFire(vec2(a * 24.0, b * 5.0) / RG_TAU, n, -rd, hue, 24.0);
        vec3 c = (fire * fire * 1.6 + fire * 0.7 + mix(vec3(0.03), vec3(0.55, 0.54, 0.62), sqr(max(k3 - 0.35, 0.0) / 0.65))) * (0.22 + 1.1 * sun * sun);
        float n1 = abs(sin(6.0 * (a + b) + 0.5 * gT)), n2 = abs(sin(6.0 * (a - b) - 0.5 * gT));
        float line_ = 1.0 - smoothstep(0.08, 0.16 + 3.0 * w, min(n1, n2));
        c = mix(c, rgInk(hue + 0.42) * (0.5 + 0.6 * sun), line_ * smoothstep(0.35, 0.05, w) * min(2.0 * k1, 1.0) * 0.8);
        c += rgInk(hue + 0.42) * line_ * hat * 0.7;
        c += fr * rgInk(hue + 0.55) * 0.6;
        c += pow(max(dot(reflect(rd, n), vec3(0.45, 0.62, 0.64)), 0.0), 40.0) * 0.9;
        float wave = kept.y + gFlow / RG_LAP - gRing;
        c *= ao * (1.0 + 1.5 * gRingK * exp(-1.5 * wave * wave));
        through = 1.0 - exp(-0.10 * t);
        col = c * (1.0 - through);
    }
    col += rgSky(rd, px) * through;
    col = max(mix(vec3(dot(col, vec3(0.3, 0.55, 0.15))), col, 1.15), 0.0);
    fragColor = vec4(neonFinish(col, 1.2), 1.0);
}
