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

// Arbor Rosette: a golden wheel turning for ever inside a shore of bays within bays, and all of it the inside of a ball.
//
// Fractal family: a Siegel disc. Take z -> L z (1 + a z^2 + b z^3 + c z^5), where L turns the plane by the golden ratio of
// a full circle. Round the middle the map only turns: every point there stays for ever on a closed ring of its own. That
// is the wheel. Its edge, a Julia set, is bays within bays, and in every bay lies a small copy of the wheel. Whatever
// a, b and c are, the wheel stays, so they may wander freely, and with them the shore goes from three lobes to five to two.
//
// THE RINGS are found by averaging the turned-back orbit of a point, which gives its place on the wheel as an angle and a
// radius. They are cut as terraces of jewels, each ring turning by itself. THE SHORE stands up as a crest of filigree.
// OUTSIDE it the map runs off to infinity, six times as fast at every step: trees whose every branch parts in six, crowns to the shore.
// The plane is rolled up into a ball (the Riemann sphere) and we are inside it, so floor, walls and vault are one picture.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         rolls the ball tighter, so the shore climbs up round us; deepens the bowls
//   kick         a ring of light and a swell run from the heart over wheel, shore and vault
//   snare        winds the rings up into spirals, which let go again
//   mids         turn the rings against each other, set the shore wandering
//   notes        each lights a ring of jewels and swells a loose bead
//   hats         glint on the jewels' edges
//   build        a stage to every bar: closer, the shore draws in, the rings wind
//   drop         five lobes, the ball closes round us and we hang in its middle
//   section      the next set of lobes, the next key of colour
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Strike       how hard bass, kick and snare move it
//   TEXTURE  Jewels       plain smooth rings .. stones cut in stones, leaves between the branches
//   FLOW     Turning      still water .. rings racing past one another, the shore swimming
//   TONE     Glass        the colours
//   BUILD    Relief       laid flat like enamel .. carved deep
//   SPACE    Ball         a wide floor .. a ball closed tight round us
//
// Speed runs the clocks. Morph moves the shore on, Warp makes it swim, Turbulence winds the rings, Detail how closely the
// relief is followed. Written from scratch.

#define RO_TAU 6.2831853
#define RO_N 34
#define RO_STEPS 13
#define RO_BEADS 7
#define RO_INKS 16

vec3 gInk[RO_INKS];
vec4 gA;                 // the map: how much of z^2, z^3, z^4 and z^6
vec2 gL, gLi;            // one golden turn, and back
float gZoom;             // how much of the plane lies in the lower half of the ball
float gSwim;
float gT;
float gRings;
float gBowl;
float gBump;
float gShear;
float gRing;
float gRingOn;
float gLace;
mat3 gPose;

// what field() found
bool fIn;
float fRho;              // the ring, or how far out
float fAng;
float fSize;             // how much smaller than the great wheel things are here
float fDist;

vec2 cmul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

/** Where a direction from the ball's middle lies on the plane. */
vec2 plane(vec3 u) {
    vec2 z = u.xz * gZoom / max(1.0 - u.y, 0.004);
    float on_ = acos(clamp(-u.y, -1.0, 1.0)) - gRing;
    z *= 1.0 - 0.05 * gRingOn * on_ * 6.0 * exp(-on_ * on_ * 30.0);
    return z;
}

/** The height of the relief: 0 on the shore, lower to both sides. */
float field(vec2 z) {
    z += gSwim * sin(z.yx * 2.3 + vec2(0.31, -0.27) * gT + 0.6 * sin(z * 3.1 + vec2(0.0, 2.0) + 0.22 * gT));
    vec2 g = vec2(1.0, 0.0), sum = vec2(0.0);
    float m = 1.0;
    float r2 = 0.0;
    int n = 0;
    for (; n < RO_N; n++) {
        r2 = dot(z, z);
        if (r2 > 1600.0) break;
        float t = (float(n) + 0.5) / float(RO_N);
        t *= 1.0 - t;
        sum += t * t * cmul(g, z);
        g = cmul(g, gLi);
        // L z (1 + z (a + z (b + z (c + z z d)))), and how fast it stretches.
        vec2 z2 = cmul(z, z), z3 = cmul(z2, z), z5 = cmul(z3, z2);
        vec2 p = vec2(1.0, 0.0) + gA.x * z + gA.y * z2 + gA.z * z3 + gA.w * z5;
        vec2 q = vec2(1.0, 0.0) + 2.0 * gA.x * z + 3.0 * gA.y * z2 + 4.0 * gA.z * z3 + 6.0 * gA.w * z5;
        m = min(m * length(q), 1e12);
        z = cmul(gL, cmul(z, p));
    }
    fIn = n >= RO_N;
    if (fIn) {
        sum *= 30.0 / float(RO_N);
        fRho = length(sum);
        fAng = atan(sum.y, sum.x) / RO_TAU;
        fSize = 1.0 / max(m, 0.5);
        fDist = max(0.62 - fRho, 0.0) * min(fSize, 1.6);
        return -gBowl * min(fDist, 0.6);
    }
    float l = 0.5 * log(r2);
    fRho = float(n) - log(l / 3.6889) / 1.7918;
    fAng = atan(z.y, z.x) / RO_TAU;
    fDist = l * sqrt(r2) / m;
    fSize = min(fDist, 1.0);
    return -gBowl * 0.55 * (1.0 - exp(-2.6 * fDist));
}

/** Rings are not all as wide as each other. */
float rings(float rho) { float s = rho * gRings; return s + 0.42 * sin(1.9 * s + 0.8); }

/** A ring's work: how near the middle of a stone we are (0 there), its name, how far to the ring's edge, what kind it is. */
vec4 jewel() {
    float s = rings(fRho);
    float i = floor(s), f = s - i;
    float k = mod(i, 4.0);                               // stones, liquid, long stones, rope
    float many = k > 2.5 ? 13.0 * i + 5.0 : k < 1.5 ? 5.0 * i + 5.0 : 3.0 * i + 5.0;
    float dir = mod(i, 2.0) < 0.5 ? 1.0 : -1.0;
    float a = (fAng + gShear * (fRho - 0.3)) * many + dir * gT * (0.22 + 0.05 * mod(i * 1.618, 1.0));
    float c = floor(a);
    vec2 q = vec2(f - 0.5, a - c - 0.5) * 2.0;
    float d;
    if (k < 0.5) d = length(q * vec2(1.25, 1.1));
    else if (k < 1.5) { float y = q.x + 0.42 * sin(RO_TAU * (a * 0.5 - 0.10 * gT * dir)) * (1.0 - q.x * q.x); d = abs(y) * 1.4; }
    else if (k < 2.5) d = abs(q.x) * 1.12 + 0.95 * q.y * q.y;
    else d = max(abs(q.x) * 1.12, 1.75 * abs(fract(a * 0.5 + 0.35 * q.x) - 0.5) + 0.12);
    return vec4(d, i + 0.37 * mod(mod(c, many), 5.0), min(f, 1.0 - f), k);
}

float relief(vec3 u, float px) {
    float h = field(plane(u));
    if (fIn) {
        vec4 j = jewel();
        float cell = fSize / gRings;
        h += gBump * cell * smoothstep(1.0, 0.15, j.x) * smoothstep(3.0, 9.0, cell / px);
    }
    return h;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = max(neonSparkle(), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float climb = SND_CLIMB, held = SND_IN_BUILD, open_ = SND_IN_DROP;
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float swing = SND_BAR_COUNT + phase;

    gT = 0.8 * uSoundTimeSped.x + 0.6 * uSoundTimeSped.y;
    float tone = 0.8 * (k3 - 0.5) + 0.013 * gT + 0.21 * SND_SECTION_GLIDE + 0.05 * climb + 0.25 * open_;
    for (int i = 0; i < RO_INKS; i++) {
        float t = float(i) / float(RO_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(RO_TAU * (vec3(0.02, 0.35, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), t);
    }

    // The map. Three lobes, five, two and mixtures of them, never the plain square, whose two equal wheels stare.
    float w = 0.17 * gT + 1.9 * SND_SECTION_GLIDE + 2.0 * neonForm() + 0.9 * climb;
    gA = vec4(0.16 * sin(0.7 * w), 0.45 + 0.45 * sin(w), 0.5 - 0.45 * sin(w + 0.6), 0.16 + 0.14 * sin(1.3 * w + 1.0));
    gA = mix(gA, vec4(0.0, 0.12 * sin(0.5 * w), 0.10 * cos(0.4 * w), 1.0 + 0.5 * sin(0.8 * swing)), open_);
    float th = RO_TAU * 0.61803399;
    // A little pull to the middle winds rings up into spirals.
    float pull = 0.030 * min(pulse, 1.5) * snare + 0.02 * held * min(climb, 4.0) * 0.5 + 0.03 * neonChaos();
    gL = vec2(cos(th), sin(th)) * (1.0 - pull);
    gLi = vec2(cos(th), -sin(th)) / (1.0 - pull);

    gSwim = (0.01 + 0.20 * k2 * k2 * k2 + 0.05 * neonFlow() + 0.03 * mids * k2);
    gShear = 3.6 * k2 * sin(0.21 * gT) + 6.0 * k2 * k2 * k2 * k2 + 2.0 * mids * k2 + 2.0 * neonChaos();
    gRings = mix(9.0, 24.0, k1) + 8.0 * clamp(uFractal, 0.0, 1.0);
    gBowl = (0.02 + 0.34 * k4 + 0.62 * k4 * k4) * (0.85 + 0.45 * (bass - 0.4) * pulse) * (1.0 + 0.4 * uFrontLayer);
    gBump = 0.9 * k4 + 1.1 * k4 * k4;
    gLace = k1;
    gRing = 0.05 + 3.3 * (1.0 - kick);
    gRingOn = pulse * smoothstep(0.02, 0.35, kick);
    gZoom = mix(1.9, 1.25, min(climb, 5.0) * 0.2 * held);
    gZoom = mix(gZoom, 2.2 - 0.75 * cos(0.9 * swing + 1.0), open_);
    gZoom *= exp2(1.6 * (0.5 - k5)) * exp2(-0.42 * (bass - 0.45) * pulse) * exp2(-0.4 * uBackLayer);

    // We hang in the ball and look down upon the wheel, now steeply, now along it.
    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float yaw = 0.25 * gT + 0.3 * clamp(uCamPos.x, -1.5, 1.5);
    float crane = 0.5 - 0.5 * cos(0.33 * gT + 0.4);
    float el = mix(0.62, 1.25, crane);
    el = mix(el, 1.35 - 0.12 * climb, held);
    el = mix(el, 1.05 + 0.4 * sin(0.7 * swing), open_);
    float dist = mix(1.05, 0.72, crane);
    dist = mix(dist, 1.0 - 0.07 * min(climb, 5.0), held);
    dist = mix(dist, 1.05 + 0.30 * sin(0.9 * swing + 1.0), open_) * mix(1.18, 1.0, smoothstep(0.45, 1.0, narrow));
    dist = min(dist * (1.0 - 0.2 * uCamDolly), 1.5);
    vec3 ta = vec3(0.0, -1.0, 0.0);
    vec3 ro = ta + dist * vec3(cos(el) * sin(yaw), sin(el), cos(el) * cos(yaw));
    ro *= min(1.0, 0.93 / max(length(ro), 0.01));
    // The eye leaves the heart and goes along the shore, and comes back.
    float walk = mix(0.30 + 0.30 * sin(0.45 * gT + 1.0), 0.10 + 0.09 * climb, held) * (1.0 - open_) + 0.42 * open_ * sin(0.9 * swing + 0.5);
    float at_ = yaw + 2.3 + 0.2 * climb * held;
    vec3 fw = normalize(ta + vec3(walk * sin(at_), 0.10 + 0.5 * walk * walk, walk * cos(at_)) - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float foc = uCamFocal * mix(0.85, 0.62, open_);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, foc)));
    float px1 = 2.0 / (uResolution.y * max(foc, 0.2));

    // Down through the relief, then three looks round the place where the ray comes to rest: one loop, one field.
    float b = dot(ro, rd), oo = dot(ro, ro);
    float t = -b + sqrt(max(b * b - oo + 0.985 * 0.985, 0.0));
    float deep = 1.0 + 0.62 * gBowl + 0.01;
    float end = -b + sqrt(max(b * b - oo + deep * deep, 0.0));
    float was = t, gapWas = 0.05;
    int most = int(clamp(uSteps * 0.11, 6.0, float(RO_STEPS)));
    int look = 0;
    vec3 P = vec3(0.0), U = vec3(0.0), T1 = vec3(0.0), T2 = vec3(0.0);
    vec4 J = vec4(0.0);
    float H = 0.0, eps = 0.001, wide = 0.001;
    vec2 slope = vec2(0.0);
    bool inside = false;
    float rho = 0.0, ang = 0.0, size = 1.0, dis = 0.0;
    for (int i = min(int(uSpawn), 0); i < RO_STEPS + 3; i++) {
        vec3 u;
        if (look == 0) { P = ro + rd * t; u = normalize(P); }
        else u = normalize(U + eps * (look == 1 ? vec3(0.0) : look == 2 ? T1 : T2));
        float h = relief(u, px1 * t);
        if (look == 0) {
            float gap = 1.0 - h - length(P);
            if (gap < 0.0015 || i >= most || t >= end) {
                if (gap < 0.0) t = mix(was, t, clamp(gapWas / max(gapWas - gap, 1e-4), 0.0, 1.0));
                P = ro + rd * t;
                U = normalize(P);
                T1 = normalize(cross(U, abs(U.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
                T2 = cross(U, T1);
                wide = px1 * t;
                eps = 1.2 * wide;
                look = 1;
                continue;
            }
            was = t; gapWas = gap;
            float fall = max(dot(rd, u), 0.12);
            t = min(t + max(gap * 0.62 / fall, 0.004), end);
        } else if (look == 1) {
            H = h; inside = fIn; rho = fRho; ang = fAng; size = fSize; dis = fDist;
            if (fIn) J = jewel();
            look = 2;
        } else {
            if (look == 2) slope.x = (h - H) / eps; else { slope.y = (h - H) / eps; break; }
            look = 3;
        }
    }
    slope = clamp(slope, -2.5, 2.5);
    vec3 N = normalize(-U - slope.x * T1 - slope.y * T2);
    float lat = acos(clamp(-U.y, -1.0, 1.0));
    float on_ = lat - gRing;
    float wave = gRingOn * exp(-on_ * on_ * 22.0);
    float grain = wide * gZoom / max(1.0 - U.y, 0.01);       // a pixel, on the plane

    // One lamp in the heart, one that goes round in the air, and the air itself.
    vec3 lampA = vec3(0.0, -0.45, 0.0), lampB = 0.55 * vec3(cos(0.3 * gT), 0.5, sin(0.3 * gT));
    vec3 la = lampA - P, lb = lampB - P;
    float da = max(dot(N, normalize(la)), 0.0) / (0.4 + 2.0 * dot(la, la));
    float db = max(dot(N, normalize(lb)), 0.0);
    float sp = pow(max(dot(N, normalize(normalize(lb) - rd)), 0.0), 150.0);
    float rim = pow(1.0 - clamp(dot(N, -rd), 0.0, 1.0), 3.0);
    vec2 zz = plane(U);
    float drift = 0.10 * sin(1.3 * zz.x + 0.21 * gT) + 0.10 * sin(1.1 * zz.y - 0.17 * gT);

    vec3 col;
    float shore;
    if (inside) {
        float ring = floor(rings(rho));
        float cell = size / gRings;
        float aa = grain / max(cell, 1e-6);                  // a pixel, in ring widths
        float see = smoothstep(0.75, 0.2, aa);
        float note = sndChroma(mod(ring * 7.0, 12.0));
        note *= note * live;
        float hue = 0.06 + 0.022 * ring + drift;
        vec3 ground = ink(hue + 0.52);
        vec3 gem = ink(hue + 0.10 * mod(J.y * 2.7, 1.0) + (J.w > 0.5 && J.w < 1.5 ? 0.30 : 0.0));
        vec3 base = ground * ground * (0.02 + 0.16 * db + 0.24 * da);
        float body = smoothstep(0.92 + aa, 0.92 - aa, J.x) * see;
        float dome = smoothstep(0.92, 0.0, J.x);
        vec3 stone = gem * gem * (0.05 + 0.42 * db + 0.55 * da) * (0.4 + 0.6 * dome) + gem * (0.06 + 1.3 * note + 0.9 * wave) * dome * dome;
        // Cut in every stone a smaller one.
        float inner = smoothstep(0.09 + aa, 0.0, abs(J.x - 0.45)) * smoothstep(0.30, 0.1, aa) * smoothstep(0.2, 0.6, gLace);
        stone += ink(hue + 0.12) * inner * (0.35 + 0.8 * note);
        col = mix(base, stone, body);
        col += ink(hue + 0.06) * smoothstep(0.10 + aa, 0.0, abs(J.x - 0.95)) * see * (0.30 + 1.1 * hat);
        // The gold between the rings.
        float wire = smoothstep(0.07 + aa, 0.015, J.z) * see;
        col = mix(col, mix(ink(0.12 + drift), vec3(1.0, 0.80, 0.45), 0.45) * (0.16 + 0.75 * db * db + 0.9 * wave), wire);
        col = mix(ink(0.30 + drift + 0.5 * rho) * 0.20, col, see);
        shore = smoothstep(0.10, 0.0, dis / 0.62);
    } else {
        // Trees with their crowns to the shore: every branch parts in six, and each of the six in six.
        float lev = floor(rho), y = rho - lev;
        float l = 3.6889 * exp2(2.585 * (1.0 - y));
        float x = fract(ang + 0.5) - 0.5;
        float ax = grain * l / max(dis * RO_TAU, 1e-6);      // a pixel, in branches
        float open6 = y * y * (3.0 - 2.0 * y);
        float sway = 0.10 * sin(RO_TAU * y + 0.8 * gT + 2.0 * lev) * y * (1.0 - y);
        float k = clamp(floor((x - sway) / max(open6, 0.02) * 6.0), -3.0, 2.0);
        float off = abs(x - sway - (k + 0.5) / 6.0 * open6);
        float thick = 0.10 * exp2(-2.585 * y);
        float see = smoothstep(0.35, 0.10, ax / (0.17 * exp2(-2.0 * y) + 0.10));
        float bough = smoothstep(thick + ax, max(thick - ax, 0.0), off);
        float gap_ = off / (thick * 6.0);
        float hue = 0.48 + 0.06 * rho + drift;
        float note = sndSpectrum(clamp(0.12 + 0.10 * rho + 0.05 * k, 0.03, 0.9));
        vec3 pane = ink(hue);
        float flow = 0.5 + 0.5 * sin(RO_TAU * (rho * 2.0 + 0.35 * sin(3.0 * zz.x / (1.0 + dot(zz, zz)) + 0.3 * gT)) - 0.9 * gT);
        // Leaves: a net of small panes hung between the branches.
        vec2 net = vec2((x - sway) * 6.0 * exp2(2.0 * y), y * 9.0 - 0.35 * gT);
        net.x += 0.5 * mod(floor(net.y), 2.0);
        vec2 lf = fract(net) - 0.5;
        float an = ax * 6.0 * exp2(2.0 * y);
        float leaf = length(lf * vec2(1.0, 1.0 + 0.8 * lf.x)) ;
        float vein = smoothstep(0.07 + an, 0.0, abs(leaf - 0.36)) * smoothstep(0.35, 0.12, an) * smoothstep(0.1, 0.6, gLace);
        col = pane * pane * (0.03 + 0.14 * db + 0.25 * da + 0.22 * flow * flow * flow);
        col += ink(hue + 0.16) * vein * (0.16 + 0.9 * note + 0.8 * wave) * exp(-0.25 * gap_);
        vec3 bark = mix(ink(hue + 0.36), vec3(1.0, 0.85, 0.6), 0.2);
        float round_ = sqrt(max(1.0 - sqr(min(off / thick, 1.0)), 0.0));
        float sap = 0.5 + 0.5 * cos(RO_TAU * (2.0 * rho + 0.45 * gT));
        col = mix(col, bark * (0.10 + 0.55 * round_ * (0.4 + db) + 0.45 * sap * sap * round_ + 1.2 * wave), bough * see);
        col = mix(pane * 0.13, col, max(see, 0.25));
        shore = exp(-9.0 * dis);
    }
    col += ink(0.02 + drift) * shore * (0.10 + 0.50 * smoothstep(0.02, 0.0, dis) + 0.5 * wave);
    col += sp * mix(col * 3.0, vec3(1.0, 0.93, 0.82), 0.4) * (0.5 + 0.8 * hat) + ink(0.55) * rim * 0.08;
    col *= 0.45 + 0.55 * smoothstep(-0.30 * gBowl - 0.02, 0.0, H + 0.12 * gBowl * float(inside));

    // Loose beads: they stand by the same golden turn, in the air.
    float near_ = t;
    for (int i = 0; i < RO_BEADS; i++) {
        float f = float(i) + 1.0;
        float a = f * th + 0.23 * gT * (1.0 - 0.06 * f);
        float note = sndChroma(mod(f * 5.0, 12.0));
        float r = (0.018 + 0.012 * mod(f * 1.7, 1.0) + 0.026 * note * note * live) * (1.0 + 0.6 * uFrontLayer);
        vec3 c = vec3(0.0, -0.62 + 0.09 * sin(0.4 * gT + f) + 0.05 * f, 0.0) + (0.24 + 0.055 * f + 0.05 * kick * pulse) * vec3(cos(a), 0.0, sin(a));
        for (int s = 0; s < 2; s++) {
            if (s == 1) { if (!(uSpawn > 0.0)) break; c.xz = c.zx * vec2(1.0, -1.0); r *= uSpawn; }
            vec3 q = ro - c;
            float bb = dot(q, rd), cc = bb * bb - dot(q, q) + r * r;
            if (cc < 0.0 || -bb < 0.05) continue;
            float tb = -bb - sqrt(cc);
            if (tb > near_ || tb < 0.12) continue;
            near_ = tb;
            vec3 n = (q + rd * tb) / r;
            vec3 rr = reflect(rd, n);
            float fr = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 2.5);
            // Clear glass: what lies behind it, tinted, and a small star of the same five lobes set in it.
            vec3 e = refract(rd, n, 0.7);
            float pa = atan(dot(e, up), dot(e, rt)), pr = length(vec2(dot(e, rt), dot(e, up)));
            float lobe = pr * (1.0 + 0.25 * cos(5.0 * pa + 0.8 * gT * (mod(f, 2.0) < 0.5 ? 1.0 : -1.0)));
            float band = 0.5 + 0.5 * cos(16.0 * lobe - 0.6 * gT);
            float edge = smoothstep(0.0, 0.25, sqrt(cc) / r);
            vec3 bead = col * ink(0.02 * f + 0.10) * 1.2 + ink(0.03 * f + 0.10 + 0.25 * lobe) * pow(band, 5.0) * (0.25 + 1.2 * note * note * live) + ink(0.55) * fr * 0.9
                      + pow(max(dot(rr, normalize(vec3(0.3, 1.0, 0.2))), 0.0), 60.0);
            col = mix(col, bead, edge);
        }
    }
    // The heart gives light.
    float th_ = max(dot(vec3(0.0, -0.96, 0.0) - ro, rd), 0.0);
    float rh = length(ro + rd * th_ - vec3(0.0, -0.96, 0.0));
    col += mix(ink(0.05), vec3(1.0, 0.85, 0.6), 0.4) * 0.35 * exp(-13.0 * rh / (0.7 + 0.7 * bass)) * (0.7 + 0.5 * bass);
    col *= mix(1.0, neonGlow(), 0.7);
    fragColor = vec4(neonFinish(col, 1.35), 1.0);
}
