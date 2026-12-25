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

// Fractal Dive: an endless fall onto one point of the Mandelbrot set, where every depth looks like the last one.
//
// Fractal family: Misiurewicz points. Round such a point the set is alike at every depth: magnify it by one complex
// number, the point's own factor, and it covers itself, turned a little. That number alone fixes the picture (how many
// arms, how they wind, whether they hold together or fall into islands), so the dive never ends and needs no deep
// arithmetic: near the point the map is straightened out by its power series (Poincare's function) and each pixel starts
// from the one likeness that is the right size for it.
//
// THE LAND: threads of the set stand up as table mountains banded along their threads, and at the drop they sink into
// canyons. The valleys are quilted by the tree that forks at every level of escape until it reaches the threads. The land
// lies in a well; at the drop the well turns inside out. A gate of light runs outward, and behind it lies the next point.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the fall (its clock), and how high the mountains stand
//   kick       a swell runs outward from the point, lifting land and threads
//   snare      the quilt between the branches puffs up
//   notes      light one storey of the tree each
//   mids       wring the arms
//   treble     sends light along the branches; hats burn on the threads
//   build      each bar a gate brings a point with more arms (three, four, six, eleven, seven), and the well deepens
//   drop       mountains become canyons on a peak, along one long unrolling scroll
//   section    the next point, and the colours
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Swell        how strongly kick, bass and snare lift the land
//   TEXTURE  Fine lines   smooth land .. bands on the mountains, twigs and hairs in the valleys
//   FLOW     Winding      arms wound one way .. straight .. the other way
//   TONE     Colours      turns the colours round
//   BUILD    Mountains    flat inlay .. towering tables and deep canyons
//   SPACE    Well         a hill .. a plain .. a steep well
//
// Speed runs the clocks. Morph breaks the arms into islands, Warp winds them, Turbulence shakes them, Spawn thickens the
// tree, Fractal cuts the bands deeper, Front layer lifts the land, Back layer clears or closes the distance.
//
// Written from scratch from the published mathematics (Tan Lei, Poincare); no code was taken from any published shader.

#define FD_TAU 6.2831853
#define FD_STEPS 64
#define FD_ITERS 56
#define FD_INKS 12
#define FD_BAIL 40.0

vec3 gInk[FD_INKS];
// one place of the set, and the one that is taking over from it: x log of the factor's size, y its angle, z how many arms
vec3 gWas;
vec3 gNext;
float gNextAt;    // how far the gate between them has run, in log radius
float gClimb;
vec3 gLast;
float gDropAt;
float gDive;
float gTwist;
float gWell;
float gAmp;
float gSharp;
float gFlip;
float gWaveAt;
float gWaveK;
float gRoof;
float gOpen;      // how far the arms are drawn apart into islands
float gShake;

// what fdLand() met
float gE;         // distance to the threads over distance to the point
float gLevel;     // how many steps from escape, smooth
float gAng;       // where on the circle it escapes, 0..1
vec2 gUp;         // unit slope away from the threads
float gR;
float gCrest;
float gGate;
float gOver;
float gMelt;      // how much of the relief stands (none at a gate)
float gFlipHere;
float gSwirl;      // how fast the angle turns from place to place

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}
vec2 mul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 inv(vec2 a) { return vec2(a.x, -a.y) / max(dot(a, a), 1e-9); }
vec2 cis(float a) { return vec2(cos(a), sin(a)); }

/** The places the dive passes through. */
vec3 fdPlace(float i) {
    int k = int(mod(i, 6.0));
    if (k == 0) return vec3(1.20, 71.0, 5.0);
    if (k == 1) return vec3(1.18, 168.0, 2.0);
    if (k == 2) return vec3(1.18, 61.0, 6.0);
    if (k == 3) return vec3(1.32, 121.0, 3.0);
    if (k == 4) return vec3(1.18, 144.5, 5.0);
    return vec3(1.20, 80.0, 9.0);
}
vec3 fdBuild(float j) {
    if (j < 1.5) return vec3(1.30, 118.0, 3.0);
    if (j < 2.5) return vec3(1.24, 91.0, 4.0);
    if (j < 3.5) return vec3(1.18, 61.0, 6.0);
    return mod(j, 2.0) < 0.5 ? vec3(1.16, 132.0, 11.0) : vec3(1.15, 52.0, 7.0);
}
float fdRun(float f) {
    float g = 2.0 * f - 1.0, g2 = g * g;
    return -0.5 + g * (1.8 + 3.2 * g2 * g2);
}

/** The land at p: its height over the plane. px: a pixel there. */
float fdLand(vec2 p, float px) {
    float r = max(length(p), 1e-5);
    float lr = log(r);
    gR = r;
    vec3 at = lr < gNextAt ? gNext : gWas;
    float gate = lr - gNextAt;
    if (gClimb > 0.001) {
        float j = floor(gClimb);
        float run = fdRun(gClimb - j);
        if (lr < run) at = fdBuild(j + 1.0);
        else if (j > 0.5) at = fdBuild(j);
        gate = lr - run;
    }
    gFlipHere = gFlip * smoothstep(0.0, -0.25, lr - gDropAt);
    if (lr < gDropAt) at = gLast;
    if (abs(lr - gDropAt) < abs(gate) || lr < gDropAt) gate = lr - gDropAt;
    gGate = gate;
    gMelt = smoothstep(0.03, 0.35, abs(gate));

    // The place's own factor, and the few numbers that make its map a pure turn and stretch.
    float fall = gDive / (log(at.x) * at.z);
    at.x += gOpen;
    vec2 ll = vec2(log(at.x), radians(at.y));
    vec2 lam = at.x * cis(ll.y);
    vec2 l2 = mul(lam, lam);
    vec2 c = 0.5 * lam - 0.25 * l2;
    vec2 a = inv(l2 - lam);
    vec2 b = 2.0 * mul(a, inv(mul(l2, lam) - lam));
    vec2 d = mul(mul(a, a) + 2.0 * b, inv(mul(l2, l2) - lam));
    // One likeness is so many steps of the factor that the arms land on arms.
    float size = ll.x * at.z;
    float turn1 = ll.y * at.z;
    turn1 -= FD_TAU * floor(turn1 / FD_TAU + 0.5);
    float f = fract(fall);
    vec2 turn = mul(cis(gTwist * lr + gShake * sin(4.0 * lr + 0.3 * gDive) - f * turn1), vec2(exp(-f * size), 0.0));
    vec2 w = mul(p, turn);
    float lw = lr - f * size;
    float k = max(ceil((lw + 1.6) / ll.x), -40.0);
    vec2 back = exp(-k * ll.x) * cis(-k * ll.y);
    vec2 v = mul(w, back);
    vec2 v2 = mul(v, v);
    vec2 v3 = mul(v2, v);
    vec2 z = 0.5 * lam + v + mul(a, v2) + mul(b, v3) + mul(d, mul(v2, v2));
    vec2 dz = mul(vec2(1.0, 0.0) + 2.0 * mul(a, v) + 3.0 * mul(b, v2) + 4.0 * mul(d, v3), back);
    float m = dot(z, z);
    float n = -k;
    float fine = 2.0 / max(px * exp(-f * size), 1e-7);
    fine *= fine;
    for (int i = 0; i < FD_ITERS; i++) {
        if (m > FD_BAIL * FD_BAIL || (m < 5.0 && dot(dz, dz) > fine)) break;
        dz = 2.0 * mul(z, dz);
        z = mul(z, z) + c;
        m = dot(z, z);
        n += 1.0;
    }
    n += at.z * mod(floor(fall), 60.0);
    float e = 0.0;
    gLevel = n;
    gAng = 0.5;
    gUp = vec2(0.0);
    if (m > FD_BAIL * FD_BAIL) {
        float lz = 0.5 * log(m);
        e = sqrt(m) * lz / max(length(dz), 1e-9) / max(exp(lw), 1e-9);
        gLevel = n - log2(lz / log(FD_BAIL));
        gAng = fract(atan(z.y, z.x) / FD_TAU);
        vec2 g = mul(mul(dz, inv(z)), turn);
        gUp = normalize(vec2(g.x, -g.y) + 1e-9);
    }
    gE = e;
    gSwirl = 0.5 * log(max(m, 2.0)) / (FD_TAU * max(e, 1e-4));
    float ring = lr - gWaveAt;
    gCrest = gWaveK * exp(-5.0 * ring * ring);
    float x = gSharp * e;
    float ridge = exp(-x * x);
    float h = gAmp * mix(ridge, 1.2 * (1.0 - ridge) * (1.0 - ridge) * exp(-0.35 * x), gFlipHere) * gMelt;
    return r * (h * (1.0 + 0.6 * gCrest) + 0.05 * gCrest + gWell);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = max(min(neonSparkle(), 1.0), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    vec3 clock = uSoundTimeSped;
    float swing = mod(SND_BAR_COUNT, 600.0) + smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float held = 1.0 - exp(-0.5 * SND_CLIMB);
    float pulse = 2.0 * k0 + max(2.0 * k0 - 1.0, 0.0);

    float tone = 0.9 * (k3 - 0.5) + 1.16 - 0.17 * sect - 0.07 * SND_CLIMB - 0.20 * drop - 0.07 * SND_CHORD_HUE;
    for (int i = 0; i < FD_INKS; i++) {
        float x = float(i) / float(FD_INKS);
        float t = tone + 0.13 * sin(FD_TAU * x) + 0.45 * smoothstep(0.30, 0.45, x) * smoothstep(0.85, 0.68, x);
        vec3 c = 0.5 + 0.5 * cos(FD_TAU * (vec3(0.0, 0.34, 0.63) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), t);
    }

    gDive = mod(0.30 * clock.x + 0.12 * clock.y, 900.0) + 0.10 * pulse * bass;
    float way = swing / 2.0 + sect;
    float g0 = floor(way);
    gWas = fdPlace(g0);
    gNext = fdPlace(g0 + 1.0);
    gNextAt = fdRun(smoothstep(0.35, 1.0, way - g0));
    gClimb = SND_CLIMB;
    gLast = vec3(1.18, 38.0 - 5.0 * cos(FD_TAU * swing / 8.0 + 0.9), 9.0);
    gDropAt = drop > 0.002 ? mix(-5.0, 4.5, drop) : -20.0;
    gFlip = 1.0;
    gOpen = 0.03 * sin(0.37 * clock.y + 0.8) + 0.12 * neonForm();
    gShake = 0.25 * neonChaos();

    gTwist = 2.6 * (k2 - 0.5) + 0.20 * sin(0.3 * clock.y) + 0.12 * mids + 0.5 * neonFlow();
    gWell = 0.38 + 1.5 * (k5 - 0.5) + 0.40 * held + 0.08 * sin(0.4 * clock.x);
    gWell = mix(gWell, -0.32 + 0.9 * (k5 - 0.5), drop);
    gAmp = (k4 < 0.5 ? mix(0.04, 0.26, 2.0 * k4) : mix(0.26, 0.62, 2.0 * k4 - 1.0)) * (0.85 + 0.35 * pulse * bass) * (1.0 + 0.4 * uFrontLayer);
    gSharp = mix(12.0, 5.0, k4) - 0.5;
    gWaveAt = mix(2.2, -3.0, sqrt(kick));
    gWaveK = pulse * smoothstep(0.02, 0.5, kick);

    float yaw = 0.12 * clock.y + 0.3 * clamp(uCamPos.x, -1.5, 1.5);
    float el = 1.02 + 0.28 * sin(FD_TAU * 83.0 / 600.0 * swing);
    el = mix(el, 1.05 + 0.25 * sin(FD_TAU * 151.0 / 600.0 * swing), drop);
    float dist = (1.25 + 0.3 * sin(FD_TAU * 61.0 / 600.0 * swing)) * (1.0 - 0.2 * uCamDolly);
    yaw += 0.5 * drop * sin(0.35 * clock.x);
    dist *= 1.0 + 0.35 * drop * sin(FD_TAU * 113.0 / 600.0 * swing + 2.0);
    vec3 aim = vec3(0.25 * sin(0.2 * clock.x), 0.25 * cos(0.17 * clock.x), -0.15);
    vec3 ro = aim + dist * vec3(cos(el) * sin(yaw), cos(el) * cos(yaw), sin(el));
    vec3 fw = normalize(aim - ro);
    // Never under the rim, however steep the well.
    float over_ = (gWell + 1.4 * gAmp + 0.15) * length(ro.xy) - ro.z;
    ro.z += 0.5 * (over_ + sqrt(over_ * over_ + 0.04));
    fw = normalize(aim - ro);
    float bank = 0.35 * sin(0.27 * clock.x);
    vec3 rt = normalize(cross(fw, vec3(0.0, 0.0, 1.0)));
    vec3 up = cross(rt, fw);
    float cb = cos(bank), sb = sin(bank);
    vec3 rd = normalize(mat3(rt * cb + up * sb, up * cb - rt * sb, fw) * (uCamBasis * vec3(uv * (k5 < 0.5 ? mix(1.55, 1.0, 2.0 * k5) : mix(1.0, 0.58, 2.0 * k5 - 1.0)), uCamFocal)));
    float px = 1.3 / (uResolution.y * max(uCamFocal, 0.2));
    gRoof = ro.z + 0.5 * (1.0 + 0.4 * uBackLayer);

    float lip = sqrt(1.0 + gWell * gWell) + mix(0.75, 1.4, drop) * gAmp * gSharp;
    float t = 0.02;
    float last = 1.0;
    bool hit = false;
    float used = 0.0;
    int most = int(clamp(uSteps * 0.62, 24.0, float(FD_STEPS)));
    vec3 p = ro;
    for (int i = min(int(uLife), 0); i < most; i++) {
        p = ro + rd * t;
        gOver = p.z > gRoof ? 1.0 : 0.0;
        p.z = gRoof - abs(p.z - gRoof);
        used = float(i);
        float h = p.z - fdLand(p.xy, px * t);
        last = h / (px * t);
        if (h < 0.6 * px * t) { hit = true; break; }
        if (t > 30.0) break;
        t += h / lip;
    }
    vec3 col = vec3(0.0);
    {
        float r = gR, e = gE;
        vec2 rh = p.xy / r;
        float x = gSharp * e;
        float ridge = exp(-x * x);
        float dr = -2.0 * gSharp * x * ridge;                       // how the ridge falls with e
        float open_ = 1.0 - ridge;
        float hump = 1.2 * open_ * open_ * exp(-0.35 * x);
        float dh = 1.2 * exp(-0.35 * x) * open_ * (-2.0 * dr - 0.35 * gSharp * open_);
        float s = gAmp * mix(dr, dh, gFlipHere) * gMelt;
        float hh = gAmp * mix(ridge, hump, gFlipHere) * gMelt;
        float fine = px * t / r;                                    // a pixel, over the distance to the point
        // Fine folds on top of the ridges, near enough to see.
        float ripple = log2(max(e, 1e-4)) * 3.0;
        float seen = smoothstep(0.5, 0.12, 4.5 * fine / max(e, 1e-4));
        float groove = sin(FD_TAU * ripple) * seen * min(2.0 * k1, 1.0);
        s += (0.30 + 0.4 * clamp(uFractal, 0.0, 1.0)) * groove * ridge;
        // The quilt: every cell between two branches of the tree swells a little.
        float u = fract(-gLevel);
        float open = 0.25 * smoothstep(0.0, 1.0, 1.0 - u);
        float v0 = gAng - 0.5;
        // The cells double in number from one level to the next: measured so that a branch keeps its width across.
        float even = exp2(-u);
        float side = (abs(v0) - open) * even;
        float side2 = (abs(fract(4.0 * gAng) - 0.5) - open) * even;
        float side3 = abs(abs(fract(16.0 * gAng) - 0.5) - open) * even;
        float swell = (0.5 + 1.2 * snare * pulse) * (1.0 - ridge) * gMelt;
        float lean = sign(v0) * sign(side) * exp(-abs(side) * 14.0);
        float lean2 = sign(fract(4.0 * gAng) - 0.5) * sign(side2) * exp(-abs(side2) * 6.0) * 0.5 * smoothstep(0.35, 0.08, 4.0 * fine / max(e, 1e-4));
        // Where the land is smaller than a pixel, or seen along its skin, it is drawn smooth.
        float flat_ = fine / clamp(rd.z * (gOver > 0.5 ? 1.0 : -1.0) + 0.35 * length(rd.xy), 0.12, 1.0);
        float whole = smoothstep(0.13, 0.04, flat_);
        s *= whole;
        swell *= whole;
        vec2 g = s * (gUp - e * rh) + (hh + gWell) * rh + swell * (lean + lean2 * min(2.0 * k1, 1.0)) * vec2(-gUp.y, gUp.x);
        vec3 n = normalize(vec3(-g, 1.0));
        vec3 rdd = gOver > 0.5 ? vec3(rd.xy, -rd.z) : rd;
        vec3 key = normalize(vec3(0.6, 0.35, 0.55));
        float lit = max(dot(n, key), 0.0);
        float fr = pow(1.0 - clamp(-dot(n, rdd), 0.0, 1.0), 3.0);
        float spec = pow(max(dot(reflect(rdd, n), key), 0.0), 24.0);
        float hue = 0.35 * gOver + 0.045 * sin(FD_TAU * gLevel / 12.0);
        float deep = smoothstep(0.0, 0.25, e);

        // The valleys: dark liquid, and in it a tree that forks at every level till it reaches the threads.
        side = abs(side);
        side2 = abs(side2);
        float thin = even / max(gSwirl, 1e-3);                                // how wide a cell is here, over the distance to the point
        float aa = 0.6 * fine / thin;
        float fat = 0.030 + 0.05 * clamp(uSpawn, 0.0, 1.0);
        float vein = smoothstep(fat + aa, 0.4 * fat, side) * smoothstep(0.5, 0.1, aa);
        float halo = exp(-side * 16.0);
        float twig = smoothstep(0.07 + 4.0 * aa, 0.02, side2) * smoothstep(0.35, 0.08, 4.0 * aa);
        float tier = floor(gLevel + 0.5);
        float run = 0.5 + 0.5 * sin(FD_TAU * gLevel / 5.0 - 2.2 * clock.z);
        run *= run * run;
        float note = sndChroma(mod(tier * 5.0, 12.0));
        note = note * note * live * (1.0 - 2.0 * abs(gLevel - tier));
        vec3 sea = ink(0.55 + hue + 0.05 * n.x) * (0.015 + 0.22 * lit * lit) + ink(0.48 + hue + 0.2 * n.x) * fr * 0.35 + ink(0.40 + hue) * spec * 0.8;
        sea += ink(0.42 + hue) * (halo * (0.10 + 0.5 * note + 0.25 * run) + vein * (0.45 + 1.4 * note + 1.0 * run));
        float hair = smoothstep(0.09 + 16.0 * aa, 0.03, side3) * smoothstep(0.35, 0.06, 16.0 * aa);
        sea += ink(0.62 + hue) * twig * (0.10 + 0.45 * run + 0.5 * note) * min(2.0 * k1, 1.0);
        sea += ink(0.70 + hue) * hair * (0.05 + 0.10 * run) * k1 * 2.0;
        // Past the middle of TEXTURE the valleys are laid in rings as well, one to a storey, two, four.
        float more = max(2.0 * k1 - 1.0, 0.0);
        float ringw = fine * 1.44 / max(e, 1e-4);
        for (int i = 0; i < 2; i++) {
            float q = i == 0 ? 2.0 : 6.0;
            float a_ = abs(fract(gLevel * q) - 0.5);
            sea += ink(0.36 + hue + 0.2 * float(i)) * more * smoothstep(0.38 - q * ringw, 0.47, a_) * smoothstep(0.5, 0.1, q * ringw) * (i == 0 ? 0.45 : 0.18);
        }
        // The ridges: enamel laid in bands that follow the threads.
        float band = 0.5 + 0.5 * sin(FD_TAU * ripple + 1.57);
        vec3 enamel = mix(ink(0.02 + hue + 0.03 * ripple), ink(0.16 + hue), band * seen) * (0.06 + 0.85 * lit);
        enamel += ink(0.30 + hue) * fr * 0.5;
        enamel += mix(ink(0.12), vec3(1.0, 0.95, 0.85), 0.5) * spec * 0.8;
        float body = mix(ridge, 1.0 - 0.75 * ridge, 0.0);
        vec3 c = mix(sea, enamel, smoothstep(0.08, 0.5, ridge));
        c = mix(mix(ink(0.42 + hue), ink(0.10 + hue), 0.45) * (0.10 + 0.30 * lit), c, 0.12 + 0.88 * whole);
        // The threads themselves burn.
        float thread = mix(0.10, smoothstep(0.035 + fine, 0.004, e), whole);
        c += ink(0.40 + hue) * thread * (0.35 + 0.9 * hat + 0.8 * gCrest);
        c += ink(0.36 + hue) * gCrest * (0.10 + 0.5 * halo * deep);
        float gate = exp(-abs(gGate) * 40.0) + 0.25 * exp(-abs(gGate) * 7.0);
        c += ink(0.44) * gate * 0.7;
        c *= mix(1.0, 0.45 + 0.55 * smoothstep(0.02, 0.16, e), (1.0 - ridge) * 0.7);
        float mist = max(1.0 - exp(-0.045 * (1.0 - 0.8 * uBackLayer) * t * t), hit ? 0.0 : smoothstep(2.0, 12.0, last));
        col = mix(c, mix(ink(0.55), ink(0.42), 0.4 + 0.4 * sin(3.0 * rd.x + 2.0 * rd.z)) * 0.16, clamp(mist, 0.0, 0.92));
        col += ink(0.40) * 0.25 * exp(-r * 9.0) * (0.6 + bass);
    }
    col /= 1.0 + 0.35 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.7 * neonGlow()), 1.0);
}
