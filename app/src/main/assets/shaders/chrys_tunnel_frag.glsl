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
//#include lib_chrys

// Chrysanthemum Tunnel: a tunnel lined with petals that are made of petals, down to hairs.
//
// Family: Devaney's Cantor bouquet, the Julia set of c exp z, seen round one of its repelling points. There the set
// is exactly the same after it has been multiplied by one complex number, so wrapped on a wall it is a
// spiral stair of bouquets that never ends and never repeats a seam: the flight goes on for ever into the same flower.
// A petal is where the next exponential runs off to the right; its edge is exact, so the lips are drawn as fine as a pixel,
// and on every petal stand the petals of the next exponential. Between them all falls to one resting point,
// and the ground is inlaid with the spirals by which it falls. The wall is a cone: a long tunnel, a trumpet, an open
// flower or a dome, by one number.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         opens the trumpet and lifts the petals off the wall
//   kick         a ring of light runs down the tunnel over petals and ground
//   snare        draws every petal in to a sliver
//   hats         light the lips
//   notes        each lights the petals that have its number
//   mids         wind the stair tighter, and turn c, so the petals curl the other way
//   build        every bar the tunnel opens wider toward a flat flower
//   drop         the stair is pulled out into rays and closes again inside out: a dome of petals, seen from above
//   section      the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Breath, TEXTURE Hairs, FLOW Winding, TONE Pollen, BUILD Petals, SPACE Funnel
//
// Speed runs the clocks. Morph turns c, Warp and Turbulence bend the tunnel, Spawn widens the petals over the ground,
// Fractal draws finer ones, Front layer lifts them, Back layer lights the ground, Detail the search.
//
// Written from the mathematics; no code was taken from any published shader.

#define CT_TAU 6.2831853
#define CT_STEPS 96
#define CT_INKS 24
#define CT_ITER 10

vec3 gInk[CT_INKS];
vec2 gLam;        // c of c exp z
vec2 gFix;        // a repelling point of it, and what it multiplies by
vec2 gLogFix;
vec2 gRest;       // the point everything between the petals falls to
float gRestLog;
float gArms;
float gOpen;      // the wall's slant: 5 a long tunnel .. 0 flat .. below 0 a dome
float gDeep;      // where the wall would come to a point
float gFar;       // sqrt(1 + slant squared)
float gEdge;      // where a petal begins
float gRelief;
float gGo;
float gRing;
float gRingOn;
float gHat;
float gLive;
float gBend;       // the tunnel winds away
float gBendAt;
float gSwirl;
float gRun;
float gFine;
float gLast;       // the finest petals still drawn

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}
vec2 mul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 inv(vec2 a) { return vec2(a.x, -a.y) / dot(a, a); }
vec2 cexp(vec2 z) { return exp(z.x) * vec2(cos(z.y), sin(z.y)); }
vec2 clog(vec2 z) { return vec2(0.5 * log(dot(z, z)), atan(z.y, z.x)); }

struct Bed { float h; float rim; float hue; float gap; vec2 net; float who; float vein; vec4 mark; float busy; vec4 pit; };

/** The bouquet at u, a place on the wall as a logarithm; px a pixel there. */
Bed bed(vec2 u, float px) {
    Bed b = Bed(0.0, 0.0, 0.0, 1.0, vec2(0.0), 0.0, 0.0, vec4(0.0), 0.0, vec4(0.0));
    // It is the same again each time the fixed point has multiplied it: bring it back to the first time.
    float m = floor(u.x / gLogFix.x);
    u -= m * gLogFix;
    vec2 w = 0.42 * cexp(vec2(u.x - gLogFix.x, u.y));
    vec2 one = vec2(1.0, 0.0);
    vec2 c2 = 0.5 * inv(gFix - one);
    vec2 c3 = mul(c2 + vec2(0.1666667, 0.0), inv(mul(gFix, gFix) - one));
    vec2 w2 = mul(w, w);
    vec2 z = gFix + w + mul(c2, w2) + mul(c3, mul(w2, w));
    float D = length(w + 2.0 * mul(c2, w2));         // how fast it runs with the place on the wall
    float lift = 1.0;
    for (int i = 0; i < CT_ITER; i++) {
        float y = z.y, was = D;
        z = mul(gLam, cexp(z));
        float size = length(z);
        D *= size;
        float e = z.x - gEdge;
        float sd = e / D;                             // from the petal's edge, on the wall
        float big = smoothstep(0.25, 1.3, was) * smoothstep(gLast, 0.2 * gLast, was * px);
        float in_ = clamp(e / (abs(e) + 1.5), 0.0, 1.0);
        float a = big / (1.0 + 0.6 * was);
        float dome = max(3.0 * e / size, 0.0);
        b.h += a * 1.45 * dome / (1.0 + dome);
        float line = smoothstep(px * 1.3 + 0.022 / (1.0 + 0.4 * was), 0.3 * px, abs(sd)) * big;
        b.rim = max(b.rim, line / (1.0 + 0.05 * was));
        if (e > 0.0) {
            b.gap = mix(b.gap, 0.0, big);
            b.hue = mix(b.hue, log(max(was, 1e-4)), big);
            b.who = mix(b.who, floor(y / CT_TAU + 0.5), step(0.5, big));
            b.vein = mix(b.vein, in_, big);
            // Along it and across it, and how small a pixel is in those.
            if (big > 0.3) b.mark = vec4(y, log(1.0 + e), was * px, D * px / (1.0 + e));
        }
        if (z.x > 11.0 || D * px > 60.0) break;
        b.net = z;
        // Far to the left everything is sent to the same place: keep where it was.
        float sunk = smoothstep(1.2, 3.0, -z.x);
        if (sunk > b.pit.w) b.pit = vec4(z, D * px, sunk);
    }
    // Between the petals everything falls to one point: how long that takes, and from which side.
    b.net = clog(b.net - gRest);
    b.busy = D * px * exp(-b.net.x);
    return b;
}

vec2 wind(float z) { return gBend * z * z * 0.14 * vec2(sin(0.5 * z + gBendAt), cos(0.43 * z + 0.8 * gBendAt)); }

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gLive = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * gLive;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * gLive;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * gLive;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * gLive;
    gHat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * gLive;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;

    float tone = 0.05 + 0.9 * (k3 - 0.5) + 0.09 * sect + 0.05 * sin(0.3 * mt) - 0.045 * held * climb - 0.33 * open_;
    for (int i = 0; i < CT_INKS; i++) {
        float t = float(i) / float(CT_INKS);
        vec3 c = 0.5 + 0.5 * cos(CT_TAU * (vec3(0.0, 0.36, 0.68) + t + tone));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.7);
        gInk[i] = mix(c, pal(t + tone), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // c goes round inside the cardioid where there is still a point to fall to.
    float r = 0.86 + 0.18 * (k4 - 0.5), ph = 1.9 * sin(0.33 * mt + 0.5 + 1.5 * uMorph);
    vec2 mu = r * vec2(cos(ph), sin(ph));
    gRest = mu;
    gLam = mul(mu, cexp(-mu));
    gFix = vec2(2.4, 7.3) - clog(gLam / 0.3);
    for (int i = 0; i < 5; i++) {
        vec2 E = mul(gLam, cexp(gFix));
        gFix -= mul(E - gFix, inv(E - vec2(1.0, 0.0)));
    }
    gLogFix = clog(gFix);
    gArms = 5.0;
    float beat = 2.0 * k0 + 4.0 * max(k0 - 0.5, 0.0);    // 1 as designed, 4 at the end of the slider
    gFine = 2.0 * k1;
    gLast = 0.25 + 1.6 * k1 + 1.5 * uFractal;
    gRing = 1.0 - 4.0 * (1.0 - kick);
    gRingOn = 0.8 * beat * smoothstep(0.02, 0.4, kick);
    gEdge = 1.6 - 3.2 * (k4 - 0.5) * (k4 < 0.5 ? 0.9 : 0.45) + 0.5 * snare * beat - 0.6 * uSpawn;
    gOpen = mix(4.0, 3.6 - 0.65 * climb, held);
    gOpen = mix(gOpen, -0.55 + 0.25 * sin(0.8 * bars), open_);
    gOpen += (3.0 - 3.6 * open_) * (0.5 - k5) * (k5 < 0.5 ? 1.6 : 1.0) * (1.0 - 0.5 * held * smoothstep(1.0, 4.0, climb));
    gOpen *= 1.0 - 0.15 * beat * (bass - 0.45);
    gFar = sqrt(1.0 + gOpen * gOpen);
    gDeep = max(gOpen * 1.0, 2.0);
    gRelief = mix(0.32, 0.20, open_) * (1.0 + 0.6 * uFrontLayer) * (1.0 + 0.75 * min(beat, 2.5) * (bass - 0.4));
    gSwirl = 2.4 * (k2 - 0.5) * abs(k2 - 0.5) + 0.10 * (mids - 0.5) * (0.3 + 1.4 * k2) - open_ * (0.45 + 0.35 * sin(1.1 * bars));
    gBend = (0.10 + 0.30 * clamp(uWarp + 0.5 * uTurbulence, 0.0, 1.5)) * (1.0 - open_);
    gBendAt = 0.35 * bt;
    gRun = 0.5 * mt;

    vec3 ro = vec3(0.5 * sin(0.8 * bars), 0.45 * cos(0.65 * bars), 0.0);
    ro.xy = mix(ro.xy, 0.80 * vec2(sin(0.5 * bars), -cos(0.5 * bars)), open_);
    vec3 fw = normalize(vec3(mix(vec2(0.25 * sin(0.27 * mt), 0.2 * cos(0.31 * mt)), -0.62 * ro.xy, 0.8 * open_), 1.0));
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, uCamFocal * 0.8)));
    float px = 2.0 / (uResolution.y * max(uCamFocal * 0.8, 0.2));

    gGo = 0.08 * bt + 0.14 * (SND_BAR_COUNT + SND_BAR_PHASE);
    int most = int(clamp(uSteps, 32.0, float(CT_STEPS)));
    float t = 0.05;
    vec3 col = vec3(0.0);
    Bed b;
    bool hit = false;
    float rr = 1.0, d = 0.0;
    vec2 u;
    float foot = 0.0;
    for (int i = 0; i < CT_STEPS; i++) {
        vec3 p = ro + rd * t;
        p.xy -= wind(p.z);
        rr = length(p.xy) + 1e-4;
        d = (gDeep - p.z - gOpen * rr) / gFar;
        float top = gRelief * rr;
        if (d < top) {
            float lr = log(rr);
            u = vec2(gArms * lr * gFar * (1.0 - 2.0 * open_), gArms * (atan(p.y, p.x) + gSwirl * lr)) + gGo * gLogFix;
            foot = px * t * gArms / rr / clamp(abs(dot(p.xy, rd.xy) / rr * gOpen + rd.z) / gFar, 0.4, 1.0);
            b = bed(u, foot);
            d -= top * min(b.h, 1.0);
        } else d -= 0.8 * top;
        if (d < 0.6 * px * t + 0.0005 || i >= most) { hit = true; break; }
        if (t > 30.0) break;
        t += d * 0.40;
    }
    float sky = 0.0;
    if (!hit) {
        // Past the rim of the dome stands the same bouquet again, very far off.
        sky = 1.0;
        vec2 q = rd.xy / max(1.0 + rd.z, 0.05);
        rr = length(q) + 1e-4;
        gOpen = 0.0; gFar = 1.0;
        u = vec2(gArms * log(rr), gArms * atan(q.y, q.x)) + 0.3 * gGo * gLogFix;
        foot = 0.5 * px * gArms / rr;
        t = 2.0;
    }
    {
        // Which way the wall leans here, from its height a little to each side.
        float eps = max(foot, 0.004);
        vec2 lean = vec2(0.0);
        float h = 0.0;
        for (int i = 0; i < 3; i++) {
            vec2 du = vec2(i == 1 ? eps : 0.0, i == 2 ? eps : 0.0);
            Bed b1 = bed(u + du, foot);
            if (i == 0) { b = b1; h = b1.h; }
            else lean += du * (min(b1.h, 1.0) - min(h, 1.0)) / (eps * eps);
        }
        vec3 p = sky > 0.5 ? rd : ro + rd * t;
        if (sky < 0.5) p.xy -= wind(p.z);
        vec2 e1 = normalize(p.xy + 1e-5);
        vec3 nw = vec3(-e1 * gOpen, -1.0) / gFar;           // off the bare wall, to the eye
        vec3 along = vec3(e1, -gOpen) / gFar;
        vec3 round_ = vec3(-e1.y, e1.x, 0.0);
        vec3 n = normalize(nw - gRelief * gArms * (along * lean.x + round_ * lean.y));
        float lit = 0.5 + 0.5 * dot(n, normalize(vec3(-0.4, 0.7, -0.6)));
        float ndv = clamp(dot(n, -rd), 0.0, 1.0);
        float who = sndChroma(mod(b.who + 12.0, 12.0));
        who = who * who * gLive;
        // A petal: deep at the root and in the folds, veined along, scaled across, pale at the lip.
        float fib = abs(fract(b.mark.x * 2.0) - 0.5) * 2.0;
        float scl = abs(fract(b.mark.y * 1.6 - 0.35 * gRun) - 0.5) * 2.0;
        float veins = smoothstep(0.30 + 4.0 * b.mark.z, 0.0, 1.0 - fib) * smoothstep(0.35, 0.08, b.mark.z);
        float scales = smoothstep(0.22 + 4.0 * b.mark.w, 0.0, 1.0 - scl) * smoothstep(0.35, 0.08, b.mark.w);
        float hue = 0.105 * b.hue + 0.10 * b.vein;
        float glowIn = 0.10 + 0.55 * b.vein * b.vein;
        vec3 c = ink(hue) * glowIn * (0.12 + 1.5 * lit * lit);
        c *= 0.55 + 0.45 * scl;
        c += ink(hue + 0.10) * (veins * 0.35 + scales * 0.30) * (0.3 + lit) * gFine;
        c += ink(hue + 0.05) * who * 0.5 * b.vein;
        c += (0.3 * ink(hue) + 0.25 * vec3(1.0, 0.9, 0.75)) * pow(1.0 - ndv, 3.0) * lit;
        // The ground between: spirals running down to where everything there falls.
        float lr = log(length(gRest)), turn = atan(gRest.y, gRest.x);
        float v = b.net.x / lr;
        float w1 = abs(fract(2.0 * v - 0.4 * gRun) - 0.5) * 2.0;
        float w2 = abs(fract((b.net.y - turn * v) * 3.0 / CT_TAU + 0.2 * gRun) - 0.5) * 2.0;
        float n1 = 4.0 * b.busy / abs(lr), n2 = 1.5 * b.busy;
        w1 = mix(w1, 0.5, smoothstep(0.1, 0.5, n1));
        w2 = mix(w2, 0.5, smoothstep(0.1, 0.5, n2));
        vec3 g = ink(0.52 + 0.08 * w1) * (0.05 + 0.22 * w1 * w2);
        g += ink(0.60) * 0.40 * smoothstep(0.86 - 2.0 * n2, 0.99, w2) * (1.0 - smoothstep(0.03, 0.25, n2)) * (0.4 + 0.6 * w1);
        g += ink(0.45) * 0.34 * smoothstep(0.86 - 2.0 * n1, 0.99, w1) * (1.0 - smoothstep(0.03, 0.25, n1));
        float p1 = abs(fract(0.45 * b.pit.x + 0.3 * gRun) - 0.5) * 2.0, p2 = abs(fract(b.pit.y / CT_TAU * 3.0) - 0.5) * 2.0;
        float pw = 0.9 * b.pit.z;
        float pl = max(smoothstep(0.86 - 2.0 * pw, 0.99, p1), smoothstep(0.86 - 2.0 * pw, 0.99, p2)) * (1.0 - smoothstep(0.05, 0.3, pw));
        g = mix(g, ink(0.55 + 0.06 * p1) * (0.04 + 0.14 * p1 * p2) + ink(0.66) * 0.34 * pl, b.pit.w);
        g *= (0.35 + 0.9 * lit) * (1.0 + 0.8 * uBackLayer);
        c = mix(c, g, b.gap);
        float ring = gRingOn * exp(-5.0 * sqr(log(rr) - gRing));
        c += mix(ink(hue + 0.42), vec3(1.0, 0.9, 0.75), 0.35) * b.rim * min(0.45 + gFine, 1.25) * (0.65 + 0.4 * gHat + 0.8 * ring);
        c += ink(0.42) * ring * 0.25;
        c *= exp(-0.05 * max(t - 1.0, 0.0));
        col = c * (1.0 - 0.55 * sky);
    }
    float off = acos(clamp(dot(rd, normalize(vec3(wind(gDeep) - ro.xy, gDeep))), -1.0, 1.0));
    col += (ink(0.3) * exp(-16.0 * off) * 1.2 + ink(0.12) * 0.25 * exp(-4.0 * off)) * (0.75 + 0.6 * bass);
    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    // A soft shoulder: light gathers and never clips.
    col = max(col, 0.0) * 1.35;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.25), 1.0);
}
