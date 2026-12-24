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

// Foam Chrome: a wheel of liquid metal that pours into its own heart for ever.
//
// Fractal family: triply periodic minimal surfaces, Schwarz P, the gyroid and Schwarz D, wound on the logarithm of
// space. A net like these parts space into two labyrinths that never touch; here one is poured in silver and the other
// in a coloured metal. Because the net is laid on the logarithm of the distance, each turn inward is the same net,
// smaller, without end, and pouring inward it arrives where it was. The three nets melt into one another, so the wheel
// is by turns a flower of lobes, a turbine and a rose of tubes. On the metal the same net is engraved three times finer
// and inlaid as a thread of light, and the sky behind is the net once more, vast, cut through and drawn as contours.
// Loose drops circle it and run into it where they touch.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the metal swells: fat lobes on a heavy bass, thin leaves without
//   kick       a swelling runs from the heart to the rim and out over the sky, and throws the drops wide
//   mids       the melt: the net wavers
//   spectrum   the threads of light, the lows in the great outer turns and the highs at the heart
//   hats       the threads flash
//   notes      each loose drop grows with a note of its own
//   build      a stage to a bar: the wheel winds up, or back, and moves on to its next net
//   drop       the wheel opens into a funnel round the eye, and we fall down it, a stride to the bar
//   section    another net, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Swell       how much bass and kick move the metal
//   TEXTURE  Engraving   bare mirror .. metal chased with nets in nets
//   FLOW     Whirl       a wheel wound backwards and still .. a whirlpool in a wild melt
//   TONE     Metal       dark oil .. bright candy metal, in other colours
//   BUILD    Mass        loose drops and slivers .. one great flower of metal
//   SPACE    Depth       a dome of few long lobes .. a deep bowl of many turns
//
// Complexity (Morph) moves on through the nets, Warp and Turbulence stir and wring them, Fractal adds the third
// engraving, Spawn doubles the drops, Front layer throws them at the eye, Back layer opens the sky's net.
//
// Written from scratch; no code was taken from any published shader.

#define FC_TAU 6.2831853
#define FC_STEPS 84
/** Cells of the net round the wheel. */
#define FC_N 4.0
#define FC_DROPS 6

float gT;        // the melt clock
float gFall;     // how far the wheel has poured inward
float gG, gP, gD;   // gyroid, Schwarz P, Diamond: how much of each
float gShear;    // the spiral
float gWall;     // how thin the metal is
float gReach;    // net cells to an octave of depth
float gLens;     // how thick the wheel is
float gCone;     // flat wheel .. funnel
float gOut;      // its rim
float gRing;     // the kick, in log radius
float gRingK;
float gSlide;    // the net against its engraving
float gEngrave;
float gThird;
float gStir;
vec3 gInk[12];
float gMirror;
vec2 gPlane;
mat3 gPose;
// what map() met
float gSide;     // +1 one metal, -1 the other
vec3 gQ;
float gFine;     // the finer net on the metal
float gDrop;
vec4 gDrops[FC_DROPS];
vec3 gEye;
float gClear;

mat2 fcRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** A rate that comes round whole when the sound clocks wrap (3600 s). */
float fcPh(float clock, float rate) { return clock * floor(rate * 572.9578 + 0.5) / 572.9578; }

/** The palette, once round, worked out once a pixel in main(). */
vec3 fcInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The three nets, melted: the field is 0 on the surface, and either side of it is a labyrinth of its own. */
float fcNet(vec3 q) {
    vec3 s = sin(q);
    vec3 c = cos(q);
    float g = dot(s, c.yzx);
    float p = (c.x + c.y + c.z) * 0.62;
    float d = s.x * s.y * s.z + s.x * c.y * c.z + c.x * s.y * c.z + c.x * c.y * s.z;
    return gG * g + gP * p + gD * d * 1.15;
}

float map(vec3 p) {
    p = gPose * p;
    float r = max(length(p.xy), 1e-3);
    float l = log(r);
    float z = p.z / r - gCone * (0.55 + 0.35 * sin(l * 1.3 + gT * 0.2));
    vec3 q = vec3(gReach * l - gFall, FC_N * atan(p.y, p.x) + gShear * l, FC_N * z);
    q += gStir * sin(q.zxy * 0.5 + vec3(gT * 0.31, gT * 0.23, -gT * 0.27)) * vec3(1.0, 0.0, 1.0);
    float f = fcNet(q);
    // The kick, a swelling that runs from the heart to the rim.
    float k = l - gRing;
    float swell = gRingK * exp(-6.0 * k * k);
    float a = abs(q.z) - gLens;
    float melt = 0.28 * (a + sqrt(a * a + 0.8));
    a = l - gOut;
    melt += 1.2 * (a + sqrt(a * a + 0.02));
    float d = gWall - 0.5 * swell + melt - abs(f);
    // The net again, three times finer, pressed into its own metal, and again in that.
    gFine = 1.0;
    if (d < 0.5) {
        gFine = fcNet(q * 3.0 + vec3(gSlide, 0.0, 0.0));
        d += gEngrave * (gFine + gThird * fcNet(q * 9.0 - vec3(2.0 * gSlide, 0.0, 0.0))) * (1.0 - smoothstep(0.2, 0.5, d));
    }
    gSide = f < 0.0 ? -1.0 : 1.0;
    gQ = q;
    d *= r / FC_N * 0.62 / (1.0 + 0.10 * abs(gShear));
    // Loose drops, thrown wide, that run into the wheel where they touch it.
    gDrop = 0.0;
    for (int i = 0; i < FC_DROPS; i++) {
        float e = length(p - gDrops[i].xyz) - gDrops[i].w;
        if (uSpawn > 0.0) e = min(e, length(p - gDrops[i].xyz * vec3(1.0, 1.0, -1.0) - 0.5 * uSpawn * gDrops[i].yxz) - gDrops[i].w * uSpawn);
        float h = max(0.16 - abs(e - d), 0.0) / 0.16;
        if (e < d) gDrop = float(i + 1);
        d = min(d, e) - h * h * 0.04;
    }
    return max(d, gClear - length(p - gEye));
}

/** Where a direction lies in the one flowing field: warp fed by warp. */
vec3 fcFlow(vec3 d) {
    // One plane mirrors it, more or less, and the plane keeps turning.
    float x = dot(d.xy, gPlane);
    d.xy += gPlane * gMirror * (sqrt(x * x + 0.004) - x);
    vec3 w = d * 2.1;
    for (int i = 0; i < 3; i++) {
        w += (0.45 + 0.25 * gStir) * sin(w.yzx * 1.55 + vec3(0.0, 2.1, 4.2) + vec3(0.21, -0.17, 0.13) * gT * (1.0 + 0.5 * float(i)));
    }
    return w;
}

/** What the metal mirrors: a studio of light bent by the flow; dark floor, burning horizon, pale dome, long lamps. */
vec3 fcMirror(vec3 d, float rough) {
    vec3 w = fcFlow(d);
    float y = d.y + 0.16 * (w.x - 2.1 * d.x) + 0.05;
    float e = 0.02 + rough;
    vec3 floor_ = fcInk(0.02) * (0.02 + 0.30 * smoothstep(-0.2, -1.0, y));
    vec3 dome = mix(fcInk(0.50) * 0.85, vec3(0.80, 0.86, 0.95), smoothstep(0.6, 1.15, y));
    dome *= 0.04 + 0.90 * smoothstep(0.05, 0.85, y);
    vec3 c = mix(floor_, dome, smoothstep(-e, e, y));
    c += mix(fcInk(0.12), vec3(1.0, 0.92, 0.8), 0.45) * 1.5 * exp(-abs(y + 0.02) * (9.0 / (1.0 + 6.0 * rough)));
    // The lamps, two stripes the flow bends.
    float l = abs(fract(0.32 * w.x + 0.2 * w.z) - 0.5) * 2.0;
    c += vec3(0.95, 0.97, 1.0) * 0.85 * smoothstep(0.80 - e, 0.80 + e, l) * smoothstep(0.05, 0.4, y);
    return c;
}

/** What stands behind: the same labyrinth, vast, cut by the sky, its levels drawn as lines on dark oil. */
vec3 fcSky(vec3 d, vec2 uv, float px) {
    vec3 w = fcFlow(d);
    float f = fcNet(w * 1.5 * (1.0 - 0.45 * uBackLayer) + vec3(0.0, 0.12 * gT, 0.2 * gT));
    // A finer net in the gaps of the great one.
    float g = fcNet(w.zxy * 4.6 - vec3(0.17 * gT, 0.0, 0.1 * gT));
    f += 0.16 * g;
    float r = length(uv);
    f += 0.7 * gRingK * exp(-9.0 * pow(r - 1.6 * (gRing + 2.5) / 3.7, 2.0));
    float s = f * 2.6;
    float n = floor(s);
    float e = fract(s);
    float w_ = fwidth(s) * 1.2 + 0.03;
    float hue = 0.62 + 0.055 * n + 0.10 * sin(0.8 * w.y);
    vec3 c = fcInk(hue) * (0.08 + 0.75 * e * e);
    c = mix(c, fcInk(hue + 0.22) * 0.75, smoothstep(0.35, 0.9, g) * smoothstep(0.95, 0.4, e));
    float line_ = smoothstep(1.0 - w_ - 0.05, 1.0 - 0.3 * w_, e);
    c = mix(c, fcInk(hue + 0.42) * 0.85, line_ * smoothstep(0.7, 0.2, w_));
    float t = abs(fract(s * 4.0 + 0.5 * w.x) - 0.5) * 2.0;
    c *= 0.70 + 0.55 * smoothstep(0.2, 0.9, t);
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = max(neonSparkle(), 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_SECTION_BARS + phase;
    float into = smoothstep(0.0, 0.42, phase);
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;

    gT = uSoundTimeSped.x * 0.7 + uSoundTimeSped.y * 0.5;
    gFall = 0.55 * gT + (state == 3.0 ? 2.4 * (SND_SECTION_BARS + into) : 0.0);
    // P, gyroid, Diamond in turn.
    float m = 0.21 * gT + 2.1 * SND_SECTION_GLIDE + climb * 1.05 + 3.0 * neonForm();
    vec3 mix_ = pow(0.5 + 0.5 * cos(m - vec3(0.0, 2.094, 4.189)), vec3(2.0));
    mix_ /= dot(mix_, vec3(1.0));
    gP = mix_.x; gG = mix_.y; gD = mix_.z;
    gShear = 3.0 * sin(0.16 * gT + SND_SECTION_GLIDE) + 6.5 * sin(1.1 * climb) + 5.0 * (k2 - 0.5) + 2.0 * neonChaos() * sin(0.5 * gT);
    gStir = 0.10 + 1.6 * k2 * k2 + 0.8 * neonFlow() + 0.4 * mids * k2 * 2.0;
    gReach = FC_N * mix(0.55, 1.0, min(2.0 * k5, 1.0)) * mix(1.0, 1.7, max(2.0 * k5 - 1.0, 0.0));
    gWall = 0.60 - 0.26 * (bass - 0.5) * pulse + 0.35 * (0.5 - k4) - 0.08 * drop;
    gLens = mix(0.6, 5.0, k4);
    gCone = 1.1 * drop + 0.35 * sin(0.27 * gT) + 2.2 * (k5 - 0.5);
    gOut = 0.55 + 0.9 * drop;
    gRing = mix(-2.5, 1.2, 1.0 - kick);
    gRingK = pulse * 0.9 * smoothstep(0.02, 0.3, kick);
    gSlide = 0.4 * gT;
    gEngrave = 0.20 * k1 * k1 + 0.10 * neonChaos() + 0.09 * clamp(uFractal, 0.0, 1.0);
    gThird = 0.14 + 0.35 * clamp(uFractal, 0.0, 1.0) + 0.25 * max(k1 - 0.5, 0.0);
    float tone = 0.7 * (k3 - 0.5) + 0.017 * gT + 0.17 * SND_SECTION_GLIDE + 0.05 * climb;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        vec3 c = 0.5 + 0.5 * cos(FC_TAU * (vec3(0.02, 0.36, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.6), t);
    }
    gPlane = vec2(cos(0.21 * gT + 0.6), sin(0.21 * gT + 0.6));
    gMirror = 0.5 + 0.5 * sin(0.3 * gT + SND_SECTION_GLIDE);

    float yaw = (0.60 * sin(0.19 * gT) + 0.3 * clamp(uCamPos.x, -1.0, 1.0)) * (1.0 - 0.85 * drop);
    float tip = 0.75 + 0.45 * sin(0.23 * gT + 1.0);
    tip = mix(tip, 0.12 * sin(0.4 * gT), drop);
    gPose = mat3(1.0);
    vec3 ez = vec3(sin(yaw) * cos(tip), sin(tip), -cos(yaw) * cos(tip));
    vec3 ex = normalize(cross(vec3(0.0, 1.0, 0.02), ez));
    vec3 ey = cross(ez, ex);
    gPose = transpose(mat3(ex, ey, ez));

    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float dist = (4.5 + 0.7 * sin(0.37 * gT)) * mix(1.35, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.3 * uCamDolly) - 1.4 * drop;
    vec3 ro = vec3(0.0, 0.0, -dist);
    gEye = gPose * ro;
    gClear = 0.55;
    for (int i = 0; i < FC_DROPS; i++) {
        float fi = float(i);
        float a = fi * 2.4 + 0.33 * gT * (0.7 + 0.12 * fi);
        float rr = 2.35 + 0.55 * sin(fi * 1.7 + 0.2 * gT) + 0.6 * kick * pulse + 0.4 * uFrontLayer;
        float note = sndChroma(mod(fi * 7.0, 12.0));
        gDrops[i] = vec4(rr * cos(a), rr * sin(a), 0.75 * sin(a * 1.5 + fi), (0.10 + 0.13 * fract(fi * 0.618 + 0.3)) * (0.7 + 0.8 * note) * (1.0 + 0.8 * uFrontLayer));
    }
    vec3 rd = normalize(uCamBasis * vec3(uv, uCamFocal));
    float px = 1.0 / (uResolution.y * uCamFocal);

    float R = max(3.3, 2.0 * exp(gOut));
    float b = dot(ro, rd);
    float h = b * b - dot(ro, ro) + R * R;
    float t = max(-b - sqrt(max(h, 0.0)), 0.05);
    float end = h > 0.0 ? -b + sqrt(h) : 0.0;
    bool hit = false;
    int used = 0;
    float near_ = 1e3;
    int most = int(min(uSteps, float(FC_STEPS)));
    for (int i = 0; i < FC_STEPS; i++) {
        if (i >= most || t > end) break;
        vec3 p = ro + rd * t;
        float d = map(p);
        if (d < px * t * 1.2) { hit = true; break; }
        near_ = min(near_, dot(p, p));
        used = i;
        t += d;
    }
    vec3 col;
    float side = gSide;
    float gFine_ = gDrop > 0.5 ? 1.0 : gFine;
    vec3 q = gQ;
    if (gDrop > 0.5) side = 1.0;
    if (hit) {
        vec3 p = ro + rd * t;
        float r = length(p);
        float cell = r / FC_N;
        vec3 n = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 o = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += o * map(p + o * max(px * t, 0.004 * r));
        }
        n = normalize(n);
        vec3 dir = reflect(rd, n);
        float ndv = max(-dot(n, rd), 0.0);
        float fr = pow(1.0 - ndv, 4.0);
        float far = clamp(px * t / cell * 9.0, 0.0, 1.0);
        vec3 metal = side > 0.0 ? mix(vec3(0.93, 0.96, 1.0), fcInk(0.55), 0.2 + 0.7 * max(k3 - 0.35, 0.0)) : mix(vec3(1.0, 0.70, 0.34), fcInk(0.10), 0.35);
        float ao = clamp(1.15 - float(used) / 70.0, 0.15, 1.0);
        col = fcMirror(dir, 0.02 + 0.5 * far) * mix(metal, vec3(1.0), fr) * ao * mix(0.5, 1.0, min(2.0 * k3, 1.0));
        col += fcInk(side > 0.0 ? 0.55 : 0.05) * (0.05 + 0.35 * fr);
        // The finer net is inlaid as a thread of light, and each turn of the wheel burns with its own band.
        float wide = max(0.026, 9.0 * px * t / cell);
        float thread = smoothstep(wide, 0.3 * wide, abs(gFine_)) * smoothstep(0.5, 0.12, wide);
        float lamp = sndSpectrum(clamp(0.55 - 0.20 * log(max(r, 0.05)), 0.03, 0.9));
        col += fcInk(0.30 + 0.12 * q.x / FC_TAU) * thread * min(2.0 * k1, 1.0) * (0.15 + 0.9 * lamp + 0.8 * pulse * hat);
    } else col = fcSky(rd, uv, px);
    float core = 1.0 / (1.0 + 90.0 * near_);
    col += mix(fcInk(0.10), vec3(1.0, 0.9, 0.75), core) * core * (0.55 + 0.5 * bass);
    fragColor = vec4(neonFinish(col, 1.1), 1.0);
}
