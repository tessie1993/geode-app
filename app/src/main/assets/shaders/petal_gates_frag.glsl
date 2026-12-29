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
//#include lib_petal

// Petal Gates: a garden that repeats for ever in two directions, and in the heart of every flower a gate with the
// garden in it.
//
// Family: the elliptic functions, Weierstrass' P: one function with two periods, so all of it lies in one tile.
//
// Each sheet of the garden is one function of the place z, P(z), and nothing more: the rows of petals are steps of its
// size, the places in a row steps of its angle. Where P is infinite there is a heart, and the rows run into it without
// end; where it is nothing a small dark flower opens the other way. The sheet falls away into every heart, and the heart
// is open: through it stands the next sheet in the other colours, and through its hearts the next. We fly from gate to
// gate. The tile slides from square to triangle, so that flowers of four neighbours come to have six. At the drop the
// garden is wound up by its own logarithm, five tiles to a turn, into one giant flower made of flowers.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       opens the gates
//   kick       a ring that runs out of every heart at once, over the petals and under them
//   snare      the lattice leans
//   mids       wind the rows of petals into spirals
//   notes      stand round every heart; the petals whose note sounds light up
//   pitch      the height of the lamp
//   hats       the hems of the petals
//   build      from one great flower to a meadow, seen lower and lower
//   drop       the meadow is wound up into one flower, from its heart outward
//   section    other colours
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Gate swing   how far the bass opens the gates and how high the kick's ring runs
//   TEXTURE  Veins        silk petals .. deeply veined ones
//   FLOW     Winding      rows wound to the left .. to the right
//   TONE     Season       turns all the hues
//   BUILD    Rows         wide gates in thin wreaths .. narrow gates deep in petals
//   SPACE    Meadow       a few great flowers .. a meadow of small ones
//
// Morph winds the garden up, Formula parts the seams between flowers, Warp and Turbulence stir the beds, Spawn sows more
// flowers, Fractal deepens the veins, Front layer the relief, Back layer the way from gate to gate.
//
// P is summed from three terms of its series (enough for these lattices). Written from scratch.

#define GA_SHEETS 6
#define GA_STEPS 13

vec3 gInk[12];
float gTime;
vec4 gQ;          // q of the lattice and its inverse
vec2 gTau;
vec2 gLevel;      // the constant that is taken from the sum
float gWind;      // how the rows of petals are wound
float gWound;     // how far the garden is wound up into one flower
float gPetals;
float gRow;
float gRingAt;
float gRingK;
float gRelief;
float gDeep;
float gCell;
float gOpenAt;
// what the last sheet read
float gL;         // ln|P|: up at the hearts, down at the seams between flowers
float gA;         // arg P
float gSlope;     // |P'/P|: how fast both of them change
vec3 gVein;
float gPix;
vec2 gOwn;
float gKeep;
float gFront;
float gFine;
vec2 gCoil;
vec4 gLeaf;       // the petal under the point: across, along, row, which one

vec3 gaInk(float t, int ring) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 6.0;
    vec3 a = max(1.0 - abs(x - vec3(0.0, 1.0, 2.0)), 0.0), b = max(1.0 - abs(x - vec3(3.0, 4.0, 5.0)), 0.0);
    a.x += max(x - 5.0, 0.0);
    return ring == 0 ? mat3(gInk[0], gInk[1], gInk[2]) * a + mat3(gInk[3], gInk[4], gInk[5]) * b
        : mat3(gInk[6], gInk[7], gInk[8]) * a + mat3(gInk[9], gInk[10], gInk[11]) * b;
}

vec2 gaMul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 gaDiv(vec2 a, vec2 b) { return vec2(a.x * b.x + a.y * b.y, a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-9); }
mat2 gaTurn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** Weierstrass' function for the periods 1 and tau, over pi squared, and its slope. Three terms are plenty. */
void gaP(vec2 z, out vec2 p, out vec2 dp) {
    float k = floor(z.y / gTau.y + 0.5);
    z -= k * gTau;
    z.x -= floor(z.x + 0.5);
    vec2 u = exp(-PETAL_TAU * z.y) * vec2(cos(PETAL_TAU * z.x), sin(PETAL_TAU * z.x));
    p = gLevel;
    dp = vec2(0.0);
    for (int i = 0; i < 3; i++) {
        vec2 v = i == 0 ? u : gaMul(u, i == 1 ? gQ.xy : gQ.zw);
        vec2 m = vec2(1.0 - v.x, -v.y);
        vec2 t = -4.0 * gaDiv(v, gaMul(m, m));
        p += t;
        dp += gaDiv(gaMul(t, vec2(1.0 + v.x, v.y)), m);
    }
    dp = PETAL_TAU * vec2(-dp.y, dp.x);
}

/** Where on its petal a point lies. at: rows out from the heart, places round it. lock: stay on this petal (row, place). */
vec4 gaLeaf(vec2 at, bool lock, vec2 own) {
    float row = floor(at.x);
    vec4 leaf = vec4(0.0, 0.0, row, -1.0);
    for (int i = 0; i < 2; i++) {
        float n = lock ? own.x : row + float(i);
        float place = at.y + 0.5 * mod(n, 2.0);
        float x = lock ? place - own.y : place - floor(place) - 0.5;
        float v = (n + 1.0 - at.x) / 1.62;                // 0 at its foot by the heart, 1 at its tip
        float wide = 0.415 * sqrt(max(1.0 - v * v * v * v, 0.0)) * (0.86 + 0.37 * min(1.62 * v, 1.0)) * (1.0 - 0.16 * smoothstep(0.75, 1.0, v));
        float in_ = wide - abs(x);
        if (lock || in_ > 0.0) leaf = vec4(x / max(wide, 0.05), v, n, in_);
        if (lock) break;
    }
    return leaf;
}

/** How far the sheet lies behind its plane at q; the flower it reads there is left in the globals. */
float gaSheet(vec2 q, bool lock) {
    vec2 z = q;
    float stretch = 1.0;
    float r2 = dot(q, q);
    gFront = gWound - 0.5 * log(max(r2, 1e-8));
    if (gFront > 0.0) {
        // wound up: ln q, turned so that once round the heart is a whole step of the lattice
        z = gaMul(vec2(0.5 * log(r2) - 0.25 * gTime, petalAtan(q)), gCoil);
        stretch = length(gCoil) / sqrt(r2);
    }
    vec2 p, dp;
    gaP(z, p, dp);
    float p2 = max(dot(p, p), 1e-9);
    gL = 0.5 * log(p2);
    gA = atan(p.y, p.x);
    gSlope = sqrt(dot(dp, dp) / p2) * stretch;
    if (lock) gA = gKeep + mod(gA - gKeep + 3.14159265, PETAL_TAU) - 3.14159265;
    vec2 at = vec2(gL / gRow + 0.05 * gTime, (gA + gWind * gL) * gPetals / PETAL_TAU);
    gLeaf = gaLeaf(at, lock, gOwn);
    // a feather of veins on every petal, and on every vein a finer feather
    float side = abs(gLeaf.x);
    float v1 = abs(fract(7.0 * (gLeaf.y * 1.25 - 0.55 * side)) - 0.5) * 2.0;
    float v2 = abs(fract(6.0 * side + 1.2 * v1) - 0.5) * 2.0;
    gVein = vec3(v1, v2, side);
    float bow = (1.0 - side * side) * (0.25 + 0.75 * gLeaf.y) + gFine * smoothstep(0.45, 0.10, gSlope * gPix) * (0.06 * sqrt(v1) + 0.05 * smoothstep(0.0, 0.10, side));
    float x = gL - gRingAt;
    float ring = gRingK * exp(-3.0 * x * x);
    // near the hearts the sheet falls away into the gate
    float fall = gDeep * log(1.0 + exp(1.6 * (gL - gOpenAt + 0.9)));
    return fall - gRelief * bow - ring * 0.12;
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
    float into = smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = mod(SND_BAR_COUNT, 600.0) + into;
    float drop = SND_IN_DROP;
    float climb = 1.0 - exp(-0.35 * SND_CLIMB);
    float sect = SND_SECTION_GLIDE;
    gTime = clock.x + 0.5 * clock.y;

    float tone = 0.8 * (k3 - 0.5) + 0.17 * sect + 0.05 * climb + 0.004 * clock.y;
    for (int i = 0; i < 12; i++) {
        float x = PETAL_TAU * float(i) / 6.0;
        float hue = tone + (i < 6 ? 0.43 + 0.13 * sin(x) : 0.90 + 0.12 * sin(x));
        vec3 c = 0.5 + 0.5 * cos(PETAL_TAU * (vec3(0.0, 0.34, 0.63) + hue));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.6), 0.16 * hue);
    }

    // the lattice slides along the unit circle, from squares (90 degrees) to triangles (60)
    float lean = PETAL_TAU * mix(0.25, 1.0 / 6.0, clamp(0.5 + 0.5 * sin(0.23 * gTime + 0.5) + climb + 0.12 * snare * k0, 0.0, 1.0));
    gTau = vec2(cos(lean), sin(lean));
    float qm = exp(-PETAL_TAU * gTau.y);
    gQ.xy = qm * vec2(cos(PETAL_TAU * gTau.x), sin(PETAL_TAU * gTau.x));
    gQ.zw = vec2(gQ.x, -gQ.y) / (qm * qm);
    {
        vec2 m = vec2(1.0 - gQ.x, -gQ.y);
        gLevel = vec2(-1.0 / 3.0, 0.0) + 8.0 * gaDiv(gQ.xy, gaMul(m, m));
        // Formula takes another constant from the sum: the seams between the flowers part and new small hearts open there
        gLevel += 0.8 * clamp(uFormula, 0.0, 1.0) * vec2(cos(0.3 * gTime), sin(0.3 * gTime));
    }
    gWind = 2.6 * (k2 - 0.5) + 0.35 * sin(0.19 * gTime) + 0.15 * mids;
    gPetals = 4.0;
    gRow = 0.85 * exp(1.1 * (0.5 - k4));
    gRingAt = 3.5 - 6.0 * (1.0 - sqrt(kick));
    gRingK = k0 * 1.5 * smoothstep(0.0, 0.3, kick) * smoothstep(1.0, 0.85, kick);
    gRelief = 0.11 * (1.0 + 0.8 * clamp(uFrontLayer, -1.0, 1.0));
    gDeep = 0.16 * (1.0 + 0.5 * clamp(uFrontLayer, -1.0, 1.0));
    // the build multiplies the flowers: from one great one to a meadow
    gCell = mix(mix(1.9 + 0.25 * sin(0.3 * gTime), 0.95, climb), 1.5, drop) * exp(1.2 * (0.5 - k5)) * (1.0 - 0.35 * clamp(uSpawn, 0.0, 1.0));
    gOpenAt = 1.6 - 0.8 * (k4 - 0.5) - 0.7 * k0 * (bass - 0.5) - 0.9 * drop;
    float wound = clamp(drop + neonForm(), 0.0, 1.0);
    gWound = mix(-6.0, 2.5, wound * wound * (3.0 - 2.0 * wound));
    gFine = min(2.0 * k1, 1.0) + 2.4 * max(k1 - 0.5, 0.0) + 0.5 * clamp(uFractal, 0.0, 1.0);
    // five steps along and one across to a turn: the rows run round as spirals
    vec2 step_ = vec2(5.0, 0.0) + gTau;
    gCoil = vec2(step_.y, -step_.x) / PETAL_TAU;

    int steps = int(clamp(uSteps * 0.10, 6.0, float(GA_STEPS)));
    float gap = 1.5 * (1.0 + 0.4 * clamp(uBackLayer, -1.0, 1.0));
    // the drop is a dive: three gates in one breath
    float go = 0.55 * gTime + 0.35 * bars + 3.0 * gap * drop;
    float first = floor(go / gap);
    // the way winds, and every sheet has one of its hearts upon it
    vec3 ro = vec3(0.30 * sin(0.5 * go), 0.25 * sin(0.37 * go + 1.0), go);
    vec2 yaw = vec2(0.30 * sin(0.21 * gTime + 0.6), 0.22 * sin(0.27 * gTime + 2.0) - 0.42 * climb * (1.0 - drop));
    yaw *= 1.0 - 0.85 * drop;
    vec3 fw = normalize(vec3(0.15 * cos(0.5 * go) + yaw.x, 0.09 * cos(0.37 * go + 1.0) + yaw.y, 1.0));
    float bank = 0.25 * sin(0.17 * gTime);
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.0), fw));
    vec3 up = cross(fw, rt);
    float stir = 0.05 + 0.20 * neonFlow() + 0.08 * neonChaos() * sin(1.7 * gTime);
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float focal = uCamFocal * mix(0.65, 1.0, narrow) * 0.8 * (1.0 - 1.6 * drop * (1.0 - drop) - 0.15 * drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    rd.z = max(rd.z, 0.08);
    float px = 1.4 / (uResolution.y * max(focal, 0.2));

    float high = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 lamp = normalize(vec3(-0.55, 0.25 + 1.1 * high, -0.6));
    vec3 col = vec3(0.0);
    float through = 1.0;
    for (int k = 0; k < GA_SHEETS; k++) {
        float id = first + 1.0 + float(k);
        float at = id * gap;
        vec2 heart = vec2(0.30 * sin(0.5 * at), 0.25 * sin(0.37 * at + 1.0));
        mat2 spin = gaTurn(2.39996 * id + 0.1 * gTime * (mod(id, 2.0) * 2.0 - 1.0));
        float t0 = max((at - 0.20 - ro.z) / rd.z, 0.0);
        float t1 = (at + 0.75 - ro.z) / rd.z;
        float dt = (t1 - t0) / float(steps - 1);
        gPix = px * t1 / gCell;
        float t = t0, was = -1.0, tw = t0;
        bool hit = false;
        int more = 0;
        vec2 z = vec2(0.0);
        for (int i = 0; i < GA_STEPS + 3; i++) {
            vec3 p = ro + rd * t;
            z = spin * (p.xy - heart) / gCell;
            z += stir * sin(z.yx * 2.3 + gTime * vec2(0.4, -0.3)) * smoothstep(0.1, 0.8, dot(z, z));
            float f = p.z - at - gaSheet(z, false);
            if (!hit) {
                if (f > 0.0) { hit = true; if (i == 0) break; }
                else {
                    if (i >= steps - 1) break;
                    was = f; tw = t; t += dt;
                    continue;
                }
                more = i + 4;
                float a = t; t = mix(tw, t, was / (was - f)); 
                dt = a;   // the way in lies between tw and dt
            } else {
                if (f > 0.0) dt = t; else tw = t;
                if (i >= more) break;
                t = i == more - 1 ? dt : 0.5 * (tw + dt);
            }
        }
        if (!hit) continue;
        // a sheet that is almost upon us opens its hearts wide and lets us through
        float open_ = gOpenAt - 7.0 * smoothstep(1.0, 0.15, t);
        if (gL > open_ + 0.3) continue;
        float fine = px * t / gCell * gSlope;
        vec4 leaf = gLeaf;
        float l = gL, slope = gSlope;
        gKeep = gA;
        float place = (gA + gWind * gL) * gPetals / PETAL_TAU;
        gOwn = vec2(leaf.z, floor(place + 0.5 * mod(leaf.z, 2.0)) + 0.5);
        vec3 vein = gVein;
        float front = gFront;
        // the slope of the one petal we stand on, however near its hem
        float e = min(0.004, 0.02 / slope);
        vec3 hs = vec3(0.0);
        for (int i = 0; i < 3; i++) {
            float h = gaSheet(z + e * vec2(i == 1 ? 1.0 : 0.0, i == 2 ? 1.0 : 0.0), true);
            if (i == 0) hs.x = h; else if (i == 1) hs.y = h; else hs.z = h;
        }
        float hx = hs.y - hs.x, hy = hs.z - hs.x;
        vec2 g = (vec2(hx, hy) / (e * gCell)) * spin;
        vec3 n = normalize(vec3(g, -1.0));
        int ring = int(mod(id, 2.0)) * 6;
        
        float day = max(dot(n, lamp), 0.0);
        float dim = smoothstep(0.9, 0.25, fine * 2.0);
        float hue = 0.10 * l + 0.22 * leaf.y + 0.12 * n.x + 0.25 * shadeEscape(clamp(0.5 - 0.2 * l, 0.0, 1.0));
        vec3 own = gaInk(hue, ring);
        vec3 c = own * (0.05 + 0.75 * day) * mix(0.5, mix(0.45, 0.12, uShadow * 1.6) + 0.88 * leaf.y * leaf.y, dim);
        // light comes through toward the tips
        c += gaInk(hue + 0.25, ring) * 0.30 * pow(max(leaf.y, 0.0), 3.0) * dim;
        float places = fine * gPetals / PETAL_TAU;
        float hem = smoothstep(0.035 + 1.5 * places, 0.015 + 0.5 * places, leaf.w) * dim;
        float inner = abs(fract(leaf.w * 9.0) - 0.5) / 9.0;
        float hem2 = max(smoothstep(0.30 + 14.0 * places, 0.10 + 7.0 * places, 1.0 - vein.x) * smoothstep(0.05, 0.12, vein.z), 0.6 * smoothstep(0.35 + 40.0 * places, 0.05, 1.0 - vein.y));
        hem2 = max(hem2, smoothstep(0.05, 0.02, vein.z)) * smoothstep(0.09, 0.025, places) * gFine;
        c = mix(c, gaInk(hue + 0.45, ring) * (0.15 + 0.55 * day + 0.3 * leaf.y), hem2 * 0.6);
        if (leaf.w < 0.0) {
            // between the petals one looks down on the bare function: its rings and rays, close as grass
            float a4 = abs(fract(7.0 * l / gRow + 0.3 * gTime) - 0.5) * 2.0;
            float a5 = abs(fract(24.0 * place / gPetals) - 0.5) * 2.0;
            float net = max(smoothstep(0.80 - 14.0 * fine, 1.0, a4), smoothstep(0.86 - 8.0 * fine, 1.0, a5)) * smoothstep(0.07, 0.02, fine);
            c = gaInk(0.7 + 0.15 * l, 6 - ring) * (0.05 + 0.75 * net);
            hem = 0.0;
        }
        c = mix(c, gaInk(0.75, 6 - ring) * (0.45 + 0.5 * day + 0.8 * hat), hem);
        // the ground between the flowers lies in the dark, the hearts have a light in them
        c *= 0.16 + 0.84 * smoothstep(-2.6, 0.7, l);
        float heartL = smoothstep(gOpenAt - 1.5, gOpenAt, l);
        c += gaInk(0.25, 6 - ring) * heartL * heartL * (0.25 + 0.5 * bass) * (0.4 + leaf.y);
        // round every heart stand the twelve notes; the petals whose note sounds light up
        float pc = fract(gKeep / PETAL_TAU) * 12.0;
        float note = mix(sndChroma(floor(pc)), sndChroma(floor(pc) + 1.0), smoothstep(0.0, 1.0, fract(pc))) * live;
        if (leaf.w > 0.0) c += gaInk(hue + 0.35, ring) * note * note * leaf.y * smoothstep(-0.8, 1.0, l) * 0.55;
        c += vec3(1.0, 0.95, 0.9) * pow(max(dot(reflect(rd, n), lamp), 0.0), 30.0) * 0.5 * smoothstep(0.08, 0.02, places);
        c += gaInk(0.2, ring) * exp(-3.0 * (l - gRingAt) * (l - gRingAt)) * gRingK * 0.5;
        float far = exp(-0.16 * t);
        c = mix(gaInk(0.1 * float(k), 6 - ring) * 0.06, c, far);
        float a = 1.0 - smoothstep(open_, open_ + 0.06 + 1.5 * fine, l);
        c += gaInk(0.0, 6 - ring) * exp(-60.0 * front * front) * drop * 1.5;
        col += through * a * c;
        through *= 1.0 - a;
        if (through < 0.02) break;
    }
    col += through * gaInk(0.0, 0) * 0.1;
    col /= 1.0 + 0.4 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.7 * neonGlow()), 1.0);
}
