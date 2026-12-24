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

// Foam Neon: a foam of light that crowds, cell upon smaller cell, against a round horizon.
//
// Fractal family: hyperbolic Voronoi cells, a disc of them in every cell. The plane here is the hyperbolic one, whose
// whole endless width fits in a disc: every cell is about as large as the next to those who live there, and to us they
// shrink for ever toward the rim. One wandering point stands in each tile of an endless ladder of tiles, and the
// membranes run where two points are equally far off, by the exact measure of that plane. In the middle of each cell
// floats a disc that is that same plane again, with its own cells, and discs in those. Beyond the horizon lies the
// other half of the world, turned inside out and crowding against the same line from the other side.
// The horizon itself is no fixed circle: it puts out lobes, pinches them off, and is by turns round, trefoil, star.
//
// ---- audio ------------------------------------------------------------------
//
//   kick       a ring of light runs outward through the cells and dies in the crowd at the rim
//   bass       curvature: a heavy bass draws more cells into the disc; the horizon burns
//   mids       the points stray, so the membranes sway
//   spectrum   the discs breathe, each with a band of its own
//   notes      every cell has a note and fills with light when it sounds
//   hats       the corners where three membranes meet spark
//   bars       every other bar the horizon grows lobes, one more than the time before
//   build      every bar another star, each growing wider, until the points come away as islands
//   drop       a second space opens in the middle and swallows the first: horizons round horizons, each some ten times
//              the size of the last, and we fall through them, a stride to the bar
//   section    other colours, another order of stars
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Heartbeat     how far bass, kick and bands swell cells, light and discs
//   TEXTURE  Worlds within bare cells .. discs in discs, with skins inside every membrane
//   FLOW     Vortex        the foam combed one way .. wound into a whirlpool at the rim
//   TONE     Liquid light  threads on black .. cells filled with coloured liquid, in other hues
//   BUILD    Star growth   fine threads and a round horizon .. thick membranes and far flung islands
//   SPACE    Curvature     few great cells .. a throng of tiny ones
//
// Complexity (Morph) grows the lobes, Warp bends the sheet, Turbulence shakes the points, Spawn widens the discs,
// Fractal adds a depth of them, Front and Back layer open the near and the far world, Detail sets the depth.
//
// Written from scratch; no code was taken from any published shader. The bisector is the plain formula of the
// hyperboloid model (as in Nielsen and Nock, "Hyperbolic Voronoi diagrams made easy").

#define FN_TAU 6.2831853
/** The height of a level of cells, in octaves. */
#define FN_TALL 1.7

float gT;
vec3 gInk[12];
float gSway;
float gLoose;    // how far the middles stray
float gWide;     // how wide a cell is, in the half-plane
// What foam() found.
float gWall;     // hyperbolic distance to the nearest membrane
float gWall2;    // and to the next one: both small at a corner
float gNear;     // distance to the cell's own middle
vec4 gCell;      // four numbers of the cell's own
vec2 gU;         // the place in the disc round the cell's middle

mat2 fnRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 fnMul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 fnDiv(vec2 a, vec2 b) { return vec2(dot(a, b), a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-9); }

/** The palette, once round, worked out once a pixel in main(). */
vec3 fnInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

vec4 fnHash(vec3 p) {
    vec4 q = fract(vec4(p.xyzx) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
    q += dot(q, q.wzxy + 33.33);
    return fract((q.xxyz + q.yzzw) * q.zywx);
}

/**
 * The foam: the Voronoi cells of one point in every tile of the half-plane, measured as that plane measures. p in the
 * half-plane, key: how many levels it has been carried, after how many they repeat (0 never), and a seed.
 */
void foam(vec2 p, vec3 key) {
    p.y = max(p.y, 1e-6);
    float j0 = floor(log2(p.y) / FN_TALL);
    vec2 site[15];
    float c[15];
    int best = 0;
    for (int k = 0; k < 15; k++) {
        float j = j0 + float(k / 5) - 1.0;
        float s = exp2(j * FN_TALL);
        float i = floor(p.x / (s * gWide)) + float(k % 5) - 2.0;
        float jj = j + key.x;
        if (key.y > 0.5) jj = mod(jj, key.y);
        vec4 h = fnHash(vec3(i + 57.0, jj + 11.0, key.z));
        vec2 o = 0.5 + gLoose * vec2(sin(FN_TAU * h.x + gSway * (0.6 + h.z)), cos(FN_TAU * h.y + gSway * (0.6 + h.w)));
        site[k] = vec2((i + o.x) * s * gWide, s * exp2(FN_TALL * o.y));
        vec2 e = p - site[k];
        c[k] = dot(e, e) / (2.0 * p.y * site[k].y);
        if (c[k] < c[best]) best = k;
        if (best == k) gCell = h;
    }
    gWall = 1e3;
    gWall2 = 1e3;
    vec2 m = site[best];
    for (int k = 0; k < 15; k++) {
        if (k == best) continue;
        vec2 e = site[k] - m;
        // The line half way between two points, and how far p is from it: exact in this geometry.
        float d = (c[k] - c[best]) / sqrt(max(dot(e, e) / (site[k].y * m.y), 1e-6));
        if (d < gWall) { gWall2 = gWall; gWall = d; } else if (d < gWall2) gWall2 = d;
    }
    gNear = sqrt(2.0 * c[best]);
    gU = fnDiv(p - m, p - vec2(m.x, -m.y));
}

/** The liquid under it all. */
vec3 fnTide(vec2 q) {
    for (int i = 0; i < 4; i++) q += 0.5 * sin(q.yx * 1.5 + vec2(0.0, 1.9) * float(i) + vec2(0.23, -0.19) * gT);
    float v = q.x + 0.7 * q.y;
    float e = abs(fract(v) - 0.5) * 2.0;
    vec3 c = mix(fnInk(0.62 + 0.05 * floor(v)), fnInk(0.50 + 0.08 * sin(q.y)), smoothstep(0.2, 0.9, e));
    return c * (0.08 + 0.55 * e * e);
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
    float sec = floor(SND_SECTION_ID + 0.5);
    float into = smoothstep(0.0, 0.42, phase);
    float climb = SND_CLIMB;
    float held = SND_IN_BUILD;
    float drop = SND_IN_DROP;

    gT = uSoundTimeSped.x * 0.6 + uSoundTimeSped.y * 0.6;
    float tone = 0.8 * (k3 - 0.5) + 0.012 * gT + 0.21 * SND_SECTION_GLIDE + 0.07 * climb;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        vec3 c = 0.5 + 0.5 * cos(FN_TAU * (vec3(0.0, 0.38, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.75), t);
    }
    gSway = 0.8 * gT;
    gLoose = 0.26 + 0.16 * mids + 0.06 * neonChaos();
    gWide = 2.6 * exp2(1.2 * (0.5 - k5));
    float px = 2.0 / uResolution.y;

    vec3 rd = uCamBasis * vec3(uv, uCamFocal);
    vec2 z = rd.xy / max(rd.z, 0.2) * uCamFocal;
    // The disc leans in space.
    vec2 lean = 0.30 * vec2(sin(0.21 * gT), cos(0.17 * gT));
    float dep = 1.0 / max(1.0 + dot(z, lean), 0.3);
    z *= dep;
    px *= dep;
    vec2 q = z;
    float bend = 0.10 * neonFlow() + 0.05 * k2;
    z += bend * sin(z.yx * 3.1 + vec2(0.31, -0.27) * gT);

    // ---- the first world: one round horizon, or as many as it lets go ----
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float close_ = 0.5 + 0.5 * sin(0.43 * gT + 0.2);
    float zoom = mix(1.45, 0.52, close_) / narrow;
    vec2 pan = 0.75 * close_ * vec2(cos(0.13 * gT), sin(0.13 * gT));
    zoom = mix(zoom, (1.30 + 0.10 * climb) / narrow, held);
    pan *= 1.0 - held;
    float bump = pulse * smoothstep(0.02, 0.35, kick);
    // Every other bar of a verse, and every bar of a build, it puts out lobes, one more than the last time, and at
    // their fullest they come away as islands.
    float x = state == 2.0 ? SND_SECTION_BARS : floor(0.5 * SND_SECTION_BARS);
    float y = state == 2.0 ? phase : fract(0.5 * SND_SECTION_BARS) + 0.5 * phase;
    float k = 2.0 + mod(x + sec, 5.0);
    float lobe = (0.30 + 0.22 * held * min(climb, 5.0) + 0.5 * neonForm()) * smoothstep(0.0, 0.42, y) * (1.0 - smoothstep(0.86, 1.0, y));
    lobe *= 2.0 * k4;
    vec2 zz = fnRot(0.11 * gT) * z * zoom + pan;
    float pz = px * zoom;
    float rr = length(zz);
    float th = rr > 1e-5 ? atan(zz.y, zz.x) : 0.0;
    vec2 zk = pow(rr, k) * vec2(cos(k * th), sin(k * th));
    vec2 w = zz + lobe * fnMul(zz, zk);
    pz *= length(vec2(1.0, 0.0) + lobe * (k + 1.0) * zk);
    float R = length(w);
    float world = 1.0;
    // Beyond the horizon lies the other world, inside out.
    if (R > 1.0) { w /= R * R; pz /= R * R; R = 1.0 / R; world = 2.0; }
    float rho = log((1.0 + R) / max(1.0 - R, 1e-4));
    float curl = exp2(1.5 * (k5 - 0.5) * (k5 > 0.5 ? 0.7 : 1.0) + (world > 1.5 ? -0.6 * uBackLayer : -0.4 * uFrontLayer)) * (1.0 + 0.30 * (bass - 0.6) * pulse);
    float hp = 2.0 * pz / max(1.0 - R * R, 1e-4) * curl;
    float tide_ = 0.35 * gT;
    w = fnRot(0.7 * (k2 - 0.35) * rho) * w * tanh(0.5 * rho * curl) / max(R, 1e-4);
    vec2 p = fnDiv(vec2(-w.y, 1.0 + w.x), vec2(1.0 - w.x, -w.y)) * exp2(FN_TALL * fract(tide_));
    vec3 key = vec3(-floor(tide_), 0.0, world);
    float rim = exp(-abs(1.0 - R) * 40.0 / (0.4 + zoom)) + 0.25 * exp(-abs(1.0 - R) * 9.0);
    float wave = rho - 7.0 * (1.0 - kick);

    // ---- the second: horizons round horizons, and we fall through them ----
    float swallow = exp(mix(-4.0, 1.6, drop));
    float rq = length(q);
    if (state == 3.0 && rq < swallow) {
        const float turns = 8.0;
        const float c = turns * FN_TALL * 0.69314718 / FN_TAU;
        const float tall = 3.14159265 / c;
        z += 0.22 * vec2(sin(0.31 * gT), cos(0.37 * gT));
        float a = dot(z, z) > 1e-10 ? atan(z.y, z.x) : 0.0;
        float l = log(max(length(z), 1e-4)) + (0.04 + 0.14 * k4) * smoothstep(0.0, 0.42, phase) * (1.0 - smoothstep(0.86, 1.0, phase)) * sin((3.0 + mod(sec, 4.0)) * a + 0.5 * gT) - 0.55 * (SND_SECTION_BARS + into) - 0.06 * gT + 1.1;
        float n = floor(l / tall);
        float u = 3.14159265 * (l / tall - n);
        float s = max(sin(u), 1e-3);
        world = 3.0 + mod(n, 64.0);
        a += (1.2 * (k2 - 0.5) + 0.5 * sin(0.2 * gT)) * l;
        float lv = c * (a + FN_TAU) + 0.25 * gT;
        p = exp(mod(lv, FN_TALL * 0.69314718)) * vec2(cos(u), s);
        key = vec3(floor(lv / (FN_TALL * 0.69314718)), turns, world);
        hp = c * px / max(length(z), 1e-3) / s;
        float e = min(u, 3.14159265 - u);
        rim = exp(-e * 14.0) + 0.3 * exp(-e * 4.0);
        rho = -log(tan(0.5 * min(e, 1.5)) + 1e-4) + 3.0;
        wave = l * 2.0 - 2.0 + 7.0 * kick;
    }
    float edge = exp(-abs(rq - swallow) * 14.0) * step(0.5, state - 2.0) * (1.0 - smoothstep(1.5, 3.0, swallow));

    vec3 col = vec3(0.0);
    vec3 tide = fnTide(q * 1.2);
    float through = 1.0;
    // How deep the discs in discs go.
    float deep = 0.6 + 2.8 * k1 + clamp(uFractal, 0.0, 1.0);
    deep = min(deep, 1.0 + uSteps / 32.0);
    float ringOut = bump * exp(-wave * wave * 1.5);
    for (int l = 0; l < 4; l++) {
        foam(p, key);
        float seen = 1.0 - smoothstep(0.10, 0.50, hp);
        float note = sndChroma(floor(gCell.x * 12.0));
        float hue = 0.10 * gCell.y + 0.19 * float(l) + 0.27 * world;
        vec3 tube = fnInk(hue);
        float wdt = 0.032 * mix(0.45, 1.0, min(2.0 * k4, 1.0)) + 0.07 * max(k4 - 0.5, 0.0) + 0.05 * ringOut;
        float line_ = smoothstep(wdt + hp, max(wdt - hp, 0.0), gWall);
        float glow = exp(-gWall * 8.0);
        float corner = exp(-(gWall + gWall2) * 9.0);
        float dome = smoothstep(0.0, 0.7, gWall);
        vec2 g = vec2(dFdx(gNear), -dFdy(gNear)) / max(hp, 1e-5);
        float lit = clamp(0.5 + 0.5 * dot(g, vec2(-0.6, 0.8)), 0.0, 1.0);
        vec3 glass = tide * (0.16 + 0.40 * dome) * (0.4 + 1.2 * k3) + tube * (0.03 + 0.34 * lit * lit * lit * (1.0 - dome));
        glass += fnInk(hue + 0.5) * note * note * 0.55 * exp(-1.6 * gNear);
        vec3 c = glass + tube * (glow * 0.24 + line_ * (1.0 + ringOut)) + (0.4 + tube) * corner * (0.35 + 0.9 * hat);
        c += tube * 0.25 * ringOut;
        // Finer still: skins within the skin.
        float skins = abs(fract(gWall * 5.0 - 0.15 * gT) - 0.5) * 2.0;
        c += fnInk(hue + 0.09) * smoothstep(0.80 - 10.0 * hp, 0.97, skins) * max(k1 - 0.42, 0.0) * 1.1 * smoothstep(0.08, 0.02, hp);
        c = mix(tube * 0.24 + tide * 0.35, c, seen);
        // Each cell holds a disc of its own, and that is this world again.
        float open_ = clamp(deep - float(l), 0.0, 1.0) * (0.17 + 0.07 * k4 * 2.0 + (0.05 + 0.10 * k0 * sndSpectrum(0.1 + 0.8 * gCell.z)) * sin(gT * 0.5 + 6.0 * gCell.w) + 0.10 * uSpawn);
        float u = length(gU);
        float in_ = step(0.5, seen) * step(u, open_) * step(wdt, gWall);
        float e = abs(u - open_) * 2.0 / (1.0 - u * u);
        vec3 ring = fnInk(hue + 0.19) * (smoothstep(0.012 + 2.0 * hp, 0.0, e) + 0.35 * exp(-e * 12.0)) * seen * step(0.01, open_);
        col += through * (c * (1.0 - in_) + ring);
        if (in_ < 0.5 || l == 3) break;
        w = fnRot(gT * (gCell.z > 0.5 ? 0.3 : -0.3) + 6.0 * gCell.w) * gU / open_;
        hp *= (1.0 - u * u) / open_ / max(1.0 - dot(w, w), 1e-4);
        float f = 0.25 * gT + 7.0 * gCell.y;
        p = fnDiv(vec2(-w.y, 1.0 + w.x), vec2(1.0 - w.x, -w.y)) * exp2(FN_TALL * fract(f));
        key = vec3(-floor(f), 0.0, 90.0 + floor(gCell.z * 91.0));
    }
    // The horizon itself: everything there is, crowded into one line of light.
    col += mix(fnInk(0.35 + 0.31 * world), vec3(1.0, 0.95, 0.9), 0.25) * (rim * (0.45 + 0.4 * bass) + 0.9 * edge);
    fragColor = vec4(neonFinish(col, 1.1), 1.0);
}
