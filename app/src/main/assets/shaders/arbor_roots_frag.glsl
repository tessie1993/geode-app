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

// Arbor Roots: a trunk whose roots are all the fractions there are.
//
// Fractal family: the Arnold tongues of the circle map. Something turns by a share W of a circle at every step and is
// tugged, K hard, towards one place: t -> t + W - K/2PI sin(2 PI t). Tugged a little it falls into step near every
// fraction, 1/2, 1/3, 2/5, and the harder the tug the wider the range that falls into step. Drawn over W and K each
// fraction is a root: a point where K is 0, broadening upward, and between any two roots there is another, smaller.
//
// THE HALL is the inside of a ring. W runs round it, K falls from the inner wall to the outer. While the ring is wide
// its inner wall is a trunk, spreading into roots on the floor and boughs on the vault. In the drop the ring closes to a
// curving passage and every fraction is a rib that we fly under. How firmly a place is locked is how high it stands, so a root
// is round, with a bright line along its back where the lock is perfect. Where nothing
// locks, dark liquid runs in streams. Threads with beads on them hang round the trunk.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         the tug K: the roots swell and crowd each other
//   kick         a wave of sap runs down the trunk and out along every root to the walls
//   snare        a second tug, twice as quick, pinches the roots into strings of knots
//   mids         wind the roots round the trunk
//   notes        light the fractions: each share of a turn has its own note
//   hats         glint on the backs of the roots, light the beads
//   build        a stage to every bar: we come closer, K climbs, the roots wind and seethe
//   drop         the hall closes to a ribbed passage and we fly round it
//   section      how the roots are knotted, the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Sap          how strongly bass, kick and snare work
//   TEXTURE  Bark         smooth glassy roots .. ringed and furrowed bark
//   FLOW     Winding      straight roots .. roots wound about the trunk
//   TONE     Colours      the colours
//   BUILD    Girth        thin roots far apart .. swollen roots that run together
//   SPACE    Hall         a slim trunk in a vast hall .. a stout one close by
//
// Speed runs the clocks. Morph knots the roots, Warp winds them, Turbulence makes them seethe, Detail the length of the walk.
// Written from scratch.

#define AR_TAU 6.2831853
#define AR_N 26
#define AR_STEPS 46
#define AR_M 4.0
#define AR_INKS 16

vec3 gInk[AR_INKS];
float gT;
float gBig, gTube;       // the ring: its radius, and the radius of its bore
float gKin, gKout;       // the tug at the inner wall, at the outer
float gKnot;             // the second tug
float gWind;
float gHigh;
float gBark;
float gRing, gRingOn;
float gThread;
vec3 gEye, gDir;         // the ray, to know how slantingly it meets the wall
float gPx;

/** How many of the roots a pixel covers at p, seen along the ray. */
float footprint(vec3 p, vec2 c, float r) {
    float graze = abs(dot(gDir, vec3(c.x * p.x / max(r, 1e-3), c.y, c.x * p.z / max(r, 1e-3))) / max(length(c), 1e-3));
    return gPx * length(p - gEye) / (max(graze, 0.03) * max(r, 0.1)) * AR_M / AR_TAU;
}

// what the field found
float fLock;             // how firmly it is locked
float fTurn;             // the share of a turn it settles to
float fAcross;           // 0 at a root's edge, more toward its back
float fK;
float fW;
float fPhi;
float fThread;           // which bead, or 0

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

/** How high the root stands at W and K, 0..1. The finer the roots are to the eye, the shorter the walk that finds them. */
float tongue(float w, float k, float foot) {
    float th = 0.13, sum = 0.0, lya = 0.0, all = 0.0;
    float a = k / AR_TAU;
    float len = clamp(0.13 / max(foot, 1e-4), 7.0, float(AR_N)), from = 0.35 * len;
    for (int n = 0; n < AR_N; n++) {
        float u = (float(n) + 0.5 - from) / (len - from);
        if (u >= 1.0) break;
        float x = AR_TAU * th;
        float s = sin(x), c = cos(x);
        float adv = w - a * (s + gKnot * 2.0 * s * c);
        th = fract(th + adv);
        if (u <= 0.0) continue;
        u *= 1.0 - u;
        sum += u * adv;
        all += u;
        lya += u * log2(abs(1.0 - k * (c + 2.0 * gKnot * (2.0 * c * c - 1.0))) + 0.05);
    }
    fTurn = sum / all;
    fLock = -lya / all;
    fW = w; fK = k;
    // The whole-number root is so wide that lines of equal lock would close into loops on it: there, go by its width.
    float whole = 1.0 - abs(fract(w + 0.5) - 0.5) * AR_TAU / max(k, 0.05);
    fAcross = whole > 0.0 ? 2.8 * whole : fLock;
    float l = max(fLock - 0.10, 0.0);
    return l * l / (l * l + 0.22);
}

/** Room left to the nearest wall or thread. */
float map(vec3 p, bool fine) {
    float r = length(p.xz);
    float az = atan(p.z, p.x);
    vec2 c = vec2(r - gBig, p.y);
    float m = length(c);
    float room = gTube - m;
    fThread = 0.0;
    float high = min(gHigh * r, 0.5 * gTube);
    float d;
    if (room > high * 1.05 + 0.05 && !fine) d = room - high;
    else {
        float co = m > 1e-4 ? -c.x / m : 1.0, si = m > 1e-4 ? c.y / m : 0.0;
        fPhi = atan(si, co);
        float w = AR_M * az / AR_TAU + gWind * si + 0.02 * sin(3.0 * fPhi + 0.4 * gT);
        float in_ = 0.5 + 0.5 * co;
        float k = mix(gKout, gKin, in_ * in_ * (1.6 - 0.6 * in_)) + 0.05 * sin(5.0 * fPhi - 0.6 * gT);
        float wave = abs(fPhi) - gRing;
        k += 0.22 * gRingOn * exp(-9.0 * wave * wave);
        // Both tugs together stay just short of where the walk loses its way and the roots turn to dust.
        float x = max(k, 0.0) * (1.0 + 1.7 * abs(gKnot)) / 1.22;
        k = max(k, 0.0) / sqrt(sqrt(1.0 + x * x * x * x));
        float foot = footprint(p, c, r);
        float h = tongue(w, k, foot);
        h = mix(h, 0.30 * in_, smoothstep(0.004, 0.024, foot));
        // Bark: rings where the lock is equally firm, notches across.
        h += gBark * h * (1.0 - smoothstep(0.002, 0.010, foot)) * (0.035 * sin(7.0 * fAcross) + 0.020 * sin(8.0 * fPhi + 3.0 * fAcross));
        d = (room - high * h) * 0.55;
    }
    // Threads round the trunk, each two strands wound together, with a bead that travels.
    float n = 7.0;
    float id = floor(az / AR_TAU * n + 0.5);
    vec2 da = vec2(cos(id * AR_TAU / n), sin(id * AR_TAU / n));
    vec2 q = vec2(p.z * da.x - p.x * da.y, p.x * da.x + p.z * da.y - gThread);
    float bead = p.y - 1.1 * sin(id * 2.4 + 0.35 * gT);
    float tw = 5.0 * p.y + id + 0.5 * gT;
    float e = min(length(q - 0.035 * vec2(cos(tw), sin(tw))), length(q + 0.035 * vec2(cos(tw), sin(tw)))) - 0.011;
    float b = length(vec3(q, bead)) - 0.10 - 0.02 * sin(id * 5.0);
    e = min(e, b);
    if (e * 0.8 < d) { d = e * 0.8; fThread = (b <= e + 1e-4 ? 100.0 : 1.0) + mod(id + n, n); }
    return d;
}

/** The one liquid: what lies in the hollows, and what everything mirrors. */
vec3 tide(vec3 q) {
    vec3 w = q;
    for (int i = 0; i < 3; i++) w += (0.40 + 0.3 * uKnob[2]) * sin(w.yzx * 1.6 + vec3(0.0, 2.1, 4.2) + vec3(0.21, -0.17, 0.13) * gT * (1.0 + 0.5 * float(i)));
    float v = 0.8 * (w.x + 0.7 * w.y);
    float e = abs(fract(v) - 0.5) * 2.0;
    return ink(0.52 + 0.04 * sin(2.4 * floor(v)) + 0.02 * w.z) * (0.03 + 0.25 * (1.0 - e) * (1.0 - e)) + ink(0.66 + 0.06 * sin(1.7 * floor(v))) * 0.40 * smoothstep(0.84, 0.99, e);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = k0 < 0.5 ? 2.0 * k0 : 1.0 + 2.4 * (k0 - 0.5);
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = max(neonSparkle(), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float climb = SND_CLIMB, held = SND_IN_BUILD, open_ = SND_IN_DROP;
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float swing = SND_BAR_COUNT + phase;

    gT = 0.8 * uSoundTimeSped.x + 0.6 * uSoundTimeSped.y;
    float tone = 0.8 * (k3 - 0.5) + 0.012 * gT + 0.19 * SND_SECTION_GLIDE + 0.05 * climb + 0.30 * open_;
    for (int i = 0; i < AR_INKS; i++) {
        float t = float(i) / float(AR_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(AR_TAU * (vec3(0.02, 0.24, 0.54) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.3), t);
    }

    float close_ = smoothstep(0.0, 1.0, open_);
    float a = mix(0.45, 1.05, k5) * (1.0 + 0.15 * uFrontLayer);
    gTube = mix(mix(7.2, 4.2, k5), 1.75 * exp2(1.2 * (0.5 - k5)), close_) * (1.0 + 0.2 * uBackLayer);
    gBig = gTube + mix(a, 3.0, close_);
    float girth = k4 < 0.5 ? 1.1 * (k4 - 0.5) : 0.7 * (k4 - 0.5);
    gKin = 0.95 + girth + 0.22 * (bass - 0.4) * pulse + 0.06 * held * min(climb, 5.0) + 0.3 * neonChaos();
    gKin = mix(gKin, 1.0 + girth + 0.22 * (bass - 0.4) * pulse, close_);
    gKout = mix(0.28 + 0.16 * k4, 0.72 + 0.6 * girth, close_);
    gKnot = 0.10 + 0.28 * sin(0.17 * gT + 1.6 * SND_SECTION_GLIDE) + 0.30 * snare * min(pulse, 1.4) + 0.4 * neonForm() + 0.12 * held * climb;
    gWind = (0.04 + 0.9 * k2 * k2) * sin(0.23 * gT + 0.6) + 0.20 * (mids - 0.4) * (0.4 + k2) + 0.16 * held * climb + 0.4 * neonFlow();
    gHigh = 1.257 * (0.18 + 0.20 * k4);
    gBark = (1.2 * k1 + 1.6 * k1 * k1) * (1.0 + clamp(uFractal, 0.0, 1.0));
    gRing = 3.6 * (1.0 - kick);
    gRingOn = pulse * smoothstep(0.02, 0.35, kick);
    gThread = gBig - gTube + mix(2.2, 0.55, close_) + 0.5 * uSpawn;

    // The eye goes round the trunk; in the drop it goes with the ring.
    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float round_ = 0.17 * gT + 0.35 * swing * 0.5 + 0.2 * clamp(uCamPos.x, -1.5, 1.5);
    float off = mix(5.3 + 2.0 * sin(0.31 * gT + 0.5), 5.6 - 0.65 * min(climb, 5.0), held) * mix(1.15, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.2 * uCamDolly);
    float er = mix(gBig - gTube + min(off, gTube * 1.5), gBig + 0.25 * sin(0.7 * swing), close_);
    float ey = mix(2.4 * sin(0.27 * gT + 0.8), 0.30 * sin(0.9 * swing + 1.0), close_);
    ey = mix(ey, 1.3 * sin(0.8 * climb), held * (1.0 - close_));
    vec3 ro = vec3(er * cos(round_), ey, er * sin(round_));
    vec3 inw = -vec3(cos(round_), 0.0, sin(round_));
    vec3 tan_ = vec3(-sin(round_), 0.0, cos(round_));
    vec3 fw = normalize(mix(normalize(vec3(inw.x, -0.24 * ey, inw.z) + 0.30 * sin(0.33 * gT) * tan_), normalize(tan_ + (0.34 + 0.12 * sin(0.8 * swing)) * inw - vec3(0.0, 0.25 * ey, 0.0)), close_));
    float roll = 0.14 * sin(0.19 * gT) + 0.45 * open_ * sin(0.4 * swing);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    vec3 r2 = rt * cos(roll) + up * sin(roll);
    up = up * cos(roll) - rt * sin(roll);
    float foc = uCamFocal * mix(0.80, 0.66, close_);
    vec3 rd = normalize(mat3(r2, up, fw) * (uCamBasis * vec3(uv, foc)));
    float px1 = 2.0 / (uResolution.y * max(foc, 0.2));

    gEye = ro; gDir = rd; gPx = px1;
    float t = 0.05;
    int most = int(clamp(uSteps * 0.42, 20.0, float(AR_STEPS)));
    int tap = -1, used = 0;
    vec3 P = ro, N = vec3(0.0);
    float lock = 0.0, across = 0.0, turn_ = 0.0, k = 0.0, w = 0.0, phi = 0.0, thread = 0.0, eps = 0.001, glow = 0.0;
    for (int i = min(int(uLife), 0); i < AR_STEPS + 5; i++) {
        vec3 o = tap < 0 ? vec3(0.0) : 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = map(tap < 0 ? ro + rd * t : P + o * eps, tap >= 0);
        if (tap < 0) {
            if (d < 0.5 * px1 * t || i >= most) {
                t += d;
                P = ro + rd * t; eps = 3.5 * px1 * t + 0.002; tap = 0; used = i;
                lock = fLock; across = fAcross; turn_ = fTurn; k = fK; w = fW; phi = fPhi; thread = fThread;
                continue;
            }
            t += d;
        } else {
            N += o * d;
            if (++tap > 3) break;
        }
    }
    N = normalize(N + 1e-7);
    float px = px1 * t;
    float r = length(P.xz);
    vec3 lamp = vec3(0.0, 0.0, 0.0) + (gBig - gTube + 1.2) * vec3(cos(round_ + 0.9), 0.35 * sin(0.3 * gT), sin(round_ + 0.9));
    vec3 lamp2 = ro + 0.7 * up - 0.4 * r2;
    vec3 l1 = lamp - P, l2 = lamp2 - P;
    float da = max(dot(N, normalize(l1)), 0.0) / (0.5 + 0.05 * dot(l1, l1));
    float db = max(dot(N, normalize(l2)), 0.0) / (0.8 + 0.022 * dot(l2, l2));
    float fr = pow(1.0 - clamp(dot(N, -rd), 0.0, 1.0), 3.0);
    vec3 mir = tide(reflect(rd, N) * 1.6);
    // How many of the roots a pixel covers, where we look along the wall: there they melt into one.
    vec2 tc = vec2(r - gBig, P.y) / max(length(vec2(r - gBig, P.y)), 1e-3);
    vec3 wall = -vec3(tc.x * P.x / max(r, 1e-3), tc.y, tc.x * P.z / max(r, 1e-3));
    float foot = footprint(P, vec2(r - gBig, P.y), r);
    float melt = smoothstep(0.004, 0.026, foot);
    fr *= 1.0 - melt;
    N = normalize(mix(N, wall, 0.8 * melt));
    float wave = abs(phi) - gRing;
    wave = gRingOn * exp(-9.0 * wave * wave);
    vec3 col;
    if (thread > 0.5) {
        float id = mod(thread, 100.0);
        float note = sndChroma(id); note *= note * live;
        vec3 c = ink(0.10 + 0.03 * id);
        col = thread > 99.0 ? c * (0.15 + 0.6 * db + 1.4 * note + 0.5 * hat) + mir * 0.8 * smoothstep(0.16, 0.03, px / 0.10) + fr * ink(0.6) : c * (0.05 + 0.30 * db + 1.3 * pow(0.5 + 0.5 * cos(3.0 * P.y - 1.6 * gT + 2.0 * id), 6.0) * (0.4 + 0.6 * bass) + 0.8 * hat) + 0.5 * fr * c;
    } else {
        // Every root its own colour and its own note, by its fraction.
        float on = mix(smoothstep(0.05, 0.30, lock), 0.5, 0.6 * smoothstep(0.10, 0.45, fwidth(lock)));
        float part = abs(fract(turn_ + 0.5) - 0.5);
        float note = sndChroma(mod(floor(part * 14.0 + 0.5) * 7.0, 12.0)); note *= note * live;
        float hue = 0.02 + 0.62 * part;
        hue += 0.08 * min(across, 2.5) * (1.0 - smoothstep(0.002, 0.012, foot)) + 0.07 * sin(2.0 * phi + 0.3 * gT);
        vec3 body = ink(hue);
        float high = max(lock - 0.10, 0.0);
        high = high * high / (high * high + 0.22);
        vec3 skin = body * (0.30 + 0.70 * body) * (0.03 + 0.85 * db * db * 1.6 + 1.0 * da) * (0.30 + 0.70 * high) + mir * mix(body, vec3(1.0), 0.15) * (0.25 + 0.6 * fr) * (1.0 - 0.8 * melt);
        // Long inlaid strips down its length, laid like boards, each with its own shade.
        vec2 sc = vec2((2.0 + 2.4 * k1) * across, 3.5 * phi);
        sc.y += 0.38 * floor(sc.x);
        vec2 sf = fract(sc) - 0.5;
        float sa = clamp(1.6 * fwidth(3.2 * across) + 12.0 * foot, 0.0, 1.0);
        float scale = smoothstep(0.50, 0.36, abs(sf.x)) * smoothstep(0.50, 0.47, abs(sf.y));
        float own = fract(sin(dot(floor(sc), vec2(12.9898, 78.233))) * 43.7585);
        skin *= mix(1.0, (0.30 + 0.75 * scale) * (0.55 + 0.8 * own), smoothstep(0.35, 0.08, sa) * min(1.6 * k1, 1.0));
        skin += ink(hue + 0.10 + 0.2 * own) * scale * step(0.66, own) * smoothstep(0.30, 0.06, sa) * min(2.0 * k1, 1.0) * (0.10 + 0.8 * note + 0.6 * hat);
        // Rings in the bark, and sap that runs in them.
        float s = (2.0 + 2.4 * k1) * across;
        float ws = clamp(fwidth(s) + 12.0 * foot, 0.0, 1.0);
        float ringed = smoothstep(0.62, 0.9, abs(fract(s) - 0.5) * 2.0) * smoothstep(0.6, 0.15, ws);
        float run = 0.5 + 0.5 * cos(7.0 * abs(phi) - 1.5 * gT + 3.0 * floor(s));
        skin = mix(skin, ink(hue + 0.30) * (0.10 + 0.35 * db + 0.5 * run * run + 0.6 * note), ringed * smoothstep(0.0, 0.6, k1) * 0.75);
        skin += body * note * 0.7 * high;
        // The back of the root, where the lock is perfect.
        float spine = smoothstep(1.9, 3.8, lock);
        skin += mix(ink(hue + 0.12), vec3(1.0, 0.92, 0.75), 0.2) * spine * (0.45 + 0.5 * run + 1.2 * wave + 0.9 * hat);
        // Between the roots: dark liquid.
        vec3 low = tide(vec3(P.x, P.y, P.z) * 1.1) * 0.9;
        // Streams that run with the roots, out from the trunk.
        float lane = w * 24.0 + 0.35 * sin(3.0 * phi + 0.5 * gT);
        float lw = clamp(36.0 * foot, 0.02, 1.0);
        float strand = smoothstep(0.10 + lw, 0.02, abs(fract(lane) - 0.5)) * smoothstep(0.8, 0.25, lw);
        float dash = 0.5 + 0.5 * cos(5.0 * abs(phi) - 1.3 * gT + 2.4 * floor(lane));
        low += ink(0.40 + 0.03 * mod(floor(lane), 5.0)) * strand * (0.10 + 0.75 * dash * dash * dash + 0.9 * wave + 0.5 * sndSpectrum(fract(floor(lane) * 0.0833)));
        float seethe = smoothstep(0.0, 0.5, -lock);
        low = mix(low, ink(0.93 + 0.10 * lock) * (0.25 + 0.5 * bass), seethe * 0.8);
        col = mix(low, skin, on);
        // A lit edge where a root begins.
        col += ink(hue + 0.45) * smoothstep(0.0, 0.10, lock) * smoothstep(0.34, 0.12, lock) * 0.45 * smoothstep(0.25, 0.05, fwidth(lock)) * smoothstep(0.25, 1.0, k);
        col += ink(hue + 0.08) * wave * (0.25 + 0.6 * high);
        col *= mix(0.40, 1.0, smoothstep(0.0, 0.5, high + 0.25));
        vec3 far = ink(0.06 + 0.45 * abs(fract(w + 0.5) - 0.5));
        col = mix(col, far * far * (0.10 + 0.8 * db + 0.8 * da) + far * wave * 0.5, 0.85 * melt);
    }
    col *= clamp(1.15 - 0.45 * float(used) / float(most), 0.2, 1.0);
    vec3 haze = ink(0.58) * 0.10 + ink(0.05) * 0.22 * pow(max(dot(rd, fw), 0.0), 6.0) * close_;
    col = mix(haze, col, exp(-0.0014 * t * t * (1.0 + 4.0 * close_)));
    col *= mix(1.0, neonGlow(), 0.7);
    fragColor = vec4(neonFinish(col, 1.4), 1.0);
}
