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
//#include lib_neon

// Loom Braid: a maypole danced by ribbons that take their steps from bell ringers, and every ribbon is plaited the same way.
//
// Fractal family: braids of permutations. Bell ringers ring a row of bells in ever new orders: at each change neighbours swap
// places, first these pairs, then those, so every bell hunts from one end to the other and back (plain hunt), and now and then
// two dodge, or stay where they are, so that no order comes twice. Drawn as strands it is a braid. Here the row is a ring round
// a maypole: at each change every ribbon goes over or under its neighbour. A ribbon is itself such a braid of narrow bands
// that hunt from edge to edge, and each band is one of threads. The braids lie on cones about one point, a whorl
// of canopies and spires that is the same at every size, so it can grow out of that point for ever.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       fills the canopies: they billow
//   kick       a wave runs from the heart outward and lifts the ribbons off each other as it passes
//   snare      the rings of ribbons slip round against each other and swing back
//   mids       turn the canopies, each its own way
//   notes      each ribbon has a note, and its inlaid band lights with it
//   hats       the gold edges glint
//   build      a stage to a bar: the braid is wrung to a whorl, the canopies break into petals, more dodges, the spires open
//   drop       over the top and down the middle: a rose of ribbons, canopy under canopy, unfolding round the eye
//   section    colours, and where we stand
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Lift         how far the music throws the ribbons
//   TEXTURE  Plaiting     plain satin .. bands of bands of threads
//   FLOW     Wringing     wrung one way .. the other
//   TONE     Dye          turns the hues
//   BUILD    Ribbons      thin open strands .. broad close ribbons
//   SPACE    Canopy       steep spires .. wide flat canopies
//
// Morph cuts the canopies to petals, Warp and Turbulence make them flutter, Formula adds dodges, Spawn doubles the ribbons, Fractal the
// finest threads, Front layer thickens the ribbons, Back layer opens the sky, Soft shadows and Escape colour do as they say.
//
// Written from the mathematics; no code was taken from any published shader.

#define LB_TAU 6.2831853
#define LB_STEPS 96
#define LB_LAYERS 4

vec3 gInk[12];
vec4 gLay[LB_LAYERS];   // each canopy: its angle, ribbons round it, how far turned, rows to a step out
vec4 gPet[LB_LAYERS];   // petals: count, depth, where; and how far the canopy billows
float gFlow;            // how far all has grown out of the middle
float gShear;
float gWide;            // half a ribbon, of the way to the next
float gThick;
float gLift;
float gDodge;
float gWave;            // where the kick's wave is, and how high
float gWaveK;
float gFlutter;
float gClock;
float gFine;            // relief of the plaiting in the ribbon
float gHair;            // and of the threads in the bands
float gFoot;
float gClear;
vec3 gEye;
// what map() met
vec4 gAt;               // across -1..1, along, dye, which way it runs
vec3 gWho;              // canopy, note, over or under
float gSlope;
float gGap;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float hash(vec2 p) {
    p = fract(p * vec2(0.1031, 0.1137));
    p += dot(p, p.yx + 33.33);
    return fract((p.x + p.y) * p.x);
}

/** One plait as a relief: height 0..1, across the band, along it, which band. x is across the row (a unit to a band), y along it. */
vec4 plait(vec2 q) {
    float k = floor(q.y), t = q.y - k;
    float i = floor(q.x);
    if (mod(i + k, 2.0) > 0.5) i += fract(q.x) < 0.5 ? -1.0 : 1.0;
    float a = q.x - i - 0.5;
    float s = 0.5 * cos(3.1415927 * t), sn = sin(3.1415927 * t);
    float ca = 1.0 / sqrt(1.0 + 2.467 * sn * sn);
    float over = mod(k, 2.0) < 0.5 ? 1.0 : -1.0;
    vec2 v = vec2(a + s, a - s) * ca / 0.46;
    vec2 h = sqrt(max(1.0 - v * v, 0.0)) * (0.75 + 0.25 * over * sn * vec2(1.0, -1.0));
    return h.x > h.y ? vec4(h.x, v.x, q.y, i - k) : vec4(h.y, v.y, q.y, i + 1.5 + k);
}

float map(vec3 p) {
    float r = max(length(p.xz), 1e-4);
    float rho = length(p);
    float l = log(rho);
    float phi = atan(p.y, r);
    float th = atan(p.z, p.x);
    float w = l - gWave;
    float wave = gWaveK * exp(-7.0 * w * w);
    float best = 9.0, next = 9.0;
    int who = 0;
    for (int i = 0; i < LB_LAYERS; i++) {
        vec4 c = gPet[i];
        float e = phi - gLay[i].x - c.w * sin(1.9 * l + 1.7 * float(i) - 0.7 * gClock) - c.y * cos(c.x * th + c.z + 1.1 * l)
            - gFlutter * sin(3.0 * th + 5.0 * l + 2.0 * gClock + float(i)) - 0.10 * wave * (i < 2 ? 1.0 : -1.0);
        if (abs(e) < abs(best)) { next = min(next, abs(best)); best = e; who = i; }
        else next = min(next, abs(e));
    }
    vec4 L = gLay[who];
    float cell = LB_TAU * r / L.y;
    float x = th / LB_TAU * L.y + L.z + gShear * L.w * (l - gFlow) * (who == 1 || who == 3 ? -1.0 : 1.0);
    float y = L.w * (l - gFlow);
    float k = floor(y), t = y - k;
    float i = floor(x);
    if (mod(i + k, 2.0) > 0.5) i += fract(x) < 0.5 ? -1.0 : 1.0;
    float a = x - i - 0.5;
    float pi_ = 3.1415927;
    float cs = 0.5 * cos(pi_ * t), sn = sin(pi_ * t);
    float h = best * rho / cell;
    // Do these two swap, or stay in their places? The same all round, so that it is a figure.
    float row = mod(k, 512.0);
    float stay = step(hash(vec2(row, mod(floor(i * 0.5), 2.0 + mod(row, 3.0)) + 9.0 * float(who))), gDodge);
    vec2 at = mix(vec2(-cs, cs), vec2(-0.5, 0.5) + vec2(0.13, -0.13) * sn * sn, stay);
    float slope = 1.5708 * sn * (1.0 - stay);
    float ca = 1.0 / sqrt(1.0 + slope * slope);
    float over = (mod(k, 2.0) < 0.5 ? 1.0 : -1.0) * (1.0 - stay);
    float up = (gLift + 0.5 * wave) * sn;
    // Too far off to tell the ribbons apart they close to one cloth.
    float shut = smoothstep(9.0, 4.0, cell / gFoot);
    float wide = mix(gWide, 0.52, shut);
    vec2 v = (vec2(a) - at) * ca;
    vec2 hh = h - up * over * vec2(1.0, -1.0) * (1.0 - shut);
    // A ribbon is a little hollow across.
    hh += 0.05 * (v * v) / (wide * wide) * vec2(1.0, 1.0);
    vec2 bx = abs(v) - wide, by = abs(hh) - gThick;
    vec2 d2 = sqrt(max(bx, 0.0) * max(bx, 0.0) + max(by, 0.0) * max(by, 0.0)) + min(max(bx, by), 0.0);
    bool A = d2.x < d2.y;
    float d = A ? d2.x : d2.y;
    float side = A ? v.x : v.y;
    // Where it stays in its place a ribbon's dye runs from the one hand's to the other's.
    float ida = mod(i - k, L.y), idb = mod(i + 1.0 + k, L.y);
    float run = smoothstep(0.0, 1.0, t) * stay;
    float hand = A ? run : 1.0 - run;
    gAt = vec4(side / wide, k + 1.46 * t - 0.073 * sin(LB_TAU * t), hand, A ? 1.0 : -1.0);
    gWho = vec3(float(who), mix(ida, idb, hand), (A ? over : -over) * sn);
    gSlope = slope * gAt.w;
    if (gFine > 0.0 && d < 0.25) {
        float seen = smoothstep(14.0, 40.0, cell / gFoot) * (1.0 - shut);
        if (seen > 0.0) {
            vec4 f = plait(vec2((gAt.x * 0.5 + 0.5) * 5.0, gAt.y * 3.0));
            f.x += 0.22 * gHair * cos(LB_TAU * (2.5 * f.y + 2.0 * f.z)) * smoothstep(70.0, 160.0, cell / gFoot);
            d -= gFine * seen * (f.x - 0.4) * smoothstep(0.25, 0.1, d);
        }
    }
    d *= cell;
    gGap = next * rho;
    d = min(d, max(next * rho - 0.4 * cell, 0.0) + 0.12 * cell);
    d *= 0.62 / (1.0 + 0.32 * abs(gShear));
    return max(d, gClear - length(p - gEye));
}

/** What lies outside: one braid more, as wide as the sky, blown about, and in its bands again a braid. */
vec3 beyond(vec3 d) {
    vec3 w = d * 1.7;
    for (int i = 0; i < 3; i++) w += (0.34 - 0.07 * float(i)) * sin(w.yzx * (1.5 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + vec3(0.13, -0.11, 0.09) * gClock);
    vec4 f = plait(vec2(w.x + w.z, w.y - 0.05 * gClock) * (2.2 + 0.9 * uBackLayer));
    vec4 g = plait(vec2((f.y * 0.5 + 0.5) * 3.0, f.z * 2.0));
    float dye = 0.55 + 0.05 * mod(f.w, 5.0);
    vec3 c = ink(dye).brg * (0.03 + 0.34 * f.x * f.x * (0.25 + g.x * g.x));
    c += ink(dye + 0.12) * 0.42 * smoothstep(0.80, 0.97, abs(g.y)) * f.x;
    return c + ink(dye + 0.45) * 0.45 * smoothstep(0.86, 0.98, abs(f.y));
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(0.7 * neonSparkle() + 0.35 * sndLevel(SND_TREBLE_ATT), 1.1) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    vec3 clock = uSoundTimeSped;
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    float c0 = smoothstep(0.0, 1.0, climb), c1 = smoothstep(1.0, 2.0, climb), c2 = smoothstep(2.0, 3.0, climb), c3 = smoothstep(3.0, 4.2, climb);
    float jump = 2.0 * k0;
    float bars = SND_BAR_COUNT + smoothstep(0.0, 0.6, clamp(SND_BAR_PHASE, 0.0, 1.0));

    float tone = 0.02 + 0.8 * (k3 - 0.5) + 0.21 * sect + 0.05 * climb + 0.012 * clock.y + 0.60 * drop;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        // Two families of hue and the way between them.
        float t = tone + 0.13 * sin(LB_TAU * x) + 0.42 * smoothstep(0.30, 0.46, x) * smoothstep(0.88, 0.72, x);
        vec3 c = 0.5 + 0.5 * cos(LB_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    gClock = clock.x;
    gFlow = 0.16 * clock.x + 0.10 * clock.y + 0.10 * bars;
    gShear = 2.2 * (k2 - 0.5) + 0.10 * sin(0.23 * clock.y) + 0.55 * c0 * (1.0 - drop) - 0.80 * drop + 0.6 * neonFlow();
    gWide = mix(0.09, 0.49, pow(k4, 0.6)) * (1.0 - 0.12 * c2 * (1.0 - drop));
    gThick = (0.02 + 0.03 * k4) * (1.0 + 0.7 * uFrontLayer);
    gLift = 0.17 + 0.05 * uFrontLayer - 0.03 * drop;
    gDodge = clamp(0.10 + 0.55 * uFormula + 0.18 * SND_BUSY, 0.0, 0.7);
    gWave = mix(-2.6, 1.0, 1.0 - sqrt(kick));
    gWaveK = 0.9 * jump * smoothstep(0.02, 0.35, kick);
    gFlutter = 0.13 * neonChaos() + 0.10 * neonFlow();
    gFine = 0.05 * smoothstep(0.05, 0.5, k1) + 0.11 * max(k1 - 0.4, 0.0) + 0.08 * uFractal;
    gHair = 0.35 + 1.0 * smoothstep(0.4, 1.0, k1) + 0.5 * uFractal;

    // The canopies: a floor, a spire under it, a great trumpet above and a spire in that.
    float flat_ = 0.5 * (k5 - 0.5);
    vec4 stand = vec4(-0.38, -1.02, 0.98, 1.26);
    stand += vec4(0.10, 0.12, -0.12, -0.05) * sin(vec4(0.31, 0.27, 0.23, 0.29) * clock.x + vec4(0.0, 1.0, 2.0, 3.0));
    stand += vec4(0.10, 0.25, -0.22, -0.18) * c3 * (1.0 - drop) + vec4(flat_, flat_, -flat_, -0.4 * flat_);
    stand = mix(stand, vec4(-0.55, -1.10, 0.18, 0.86) + vec4(0.6, 0.5, -0.8, -0.4) * flat_, drop);
    vec4 round_ = vec4(24.0, 16.0, 20.0, 14.0);
    if (uSpawn > 0.5) round_ *= 2.0;
    float petal = 0.05 + 0.10 * c1 + 0.12 * neonForm() + 0.10 * drop;
    for (int i = 0; i < LB_LAYERS; i++) {
        float fi = float(i), way = i == 1 || i == 2 ? -1.0 : 1.0;
        float base = i == 0 ? 0.38 : i == 1 ? 1.02 : i == 2 ? 0.88 : 1.16;
        base = mix(base, i == 0 ? 0.55 : i == 1 ? 1.10 : i == 2 ? 0.25 : 0.86, 0.0);
        gLay[i] = vec4(stand[i], round_[i], way * (0.35 * clock.y + 0.25 * mids * jump + 0.35 * jump * snare), round_[i] / (LB_TAU * cos(base)));
        gPet[i] = vec4(i == 0 ? 5.0 : i == 1 ? 3.0 : i == 2 ? 5.0 : 3.0, petal * (i == 3 || i == 1 ? 0.5 : 1.0), way * 0.2 * clock.x + fi, 0.05 + 0.05 * jump * (bass - 0.4));
    }

    // Round the pole; at the drop over the top and in.
    float az = 0.17 * clock.x + 0.12 * clock.y + 0.8 * sect;
    float sway = 0.62 * bars + 0.7 * sect;
    float high = 0.5 * (stand.x + stand.z) + min(0.5 * (stand.z - stand.x) - 0.42, 0.38) * sin(sway);
    high = mix(high, 1.36, smoothstep(0.0, 1.0, drop));
    float dist = mix(1.45 + 0.45 * sin(0.8 * sway + 1.0) - 0.30 * c3, 1.5, drop);
    vec3 ro = dist * vec3(cos(high) * cos(az), sin(high), cos(high) * sin(az));
    gEye = ro;
    gClear = 0.22;
    vec3 at = mix(vec3(-sin(az) * 0.42 * sin(0.7 * sway), 0.10 + 0.20 * sin(1.1 * sway + 2.0), cos(az) * 0.42 * sin(0.7 * sway)), 0.12 * vec3(sin(0.4 * clock.x), 0.5, cos(0.35 * clock.x)), drop);
    vec3 fw = normalize(at - ro);
    vec3 rt = vec3(sin(az), 0.0, -cos(az));
    rt = normalize(rt - dot(rt, fw) * fw);
    vec3 up = cross(rt, fw);
    float bank = 0.35 * sin(0.27 * clock.y) + 0.2 * sin(0.21 * clock.x);
    vec3 side = rt * cos(bank) + up * sin(bank);
    up = cross(side, fw);
    rt = side;
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float focal = uCamFocal * mix(0.80, 0.62, drop) * mix(1.3, 0.77, k5) * mix(0.75, 1.0, narrow) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.4 / (uResolution.y * max(focal, 0.2));
    vec3 key = normalize(0.55 * rt + 0.75 * up - 0.45 * fw);

    float t = 0.1;
    bool hit = false;
    int tap = 0, used = 0;
    vec3 n = vec3(0.0);
    vec4 place = vec4(0.0);
    vec3 who = vec3(0.0);
    float slope = 0.0, shade = 1.0, heart = 0.0;
    int most = int(clamp(uSteps * 0.9, 40.0, float(LB_STEPS)));
    for (int i = min(int(uLife), 0); i < LB_STEPS + 5; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = tap < 4 ? 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0) : key;
        vec3 p = ro + rd * t;
        float size = length(p);
        gFoot = px * t + 0.0002;
        float reach = tap < 4 ? max(0.8 * px * t, 0.0008) : 0.05 * size;
        float d = map(p + o * reach);
        if (hit) {
            if (tap < 4) n += o * d; else { shade = clamp(d / reach * 1.6, 0.0, 1.0); break; }
            tap++;
            continue;
        }
        used = i;
        heart += d / (0.004 + size * size);
        if (d < 0.5 * px * t + 0.0001) {
            hit = true;
            place = gAt; who = gWho; slope = gSlope;
            continue;
        }
        if (i >= most || t > 14.0) break;
        t += d;
    }
    vec3 far_ = beyond(rd);
    vec3 col = far_;
    if (hit) {
        vec3 p = ro + rd * t;
        n = normalize(n + 1e-6);
        float size = length(p);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        // Which way the ribbon runs here: up its canopy and round it.
        vec3 out_ = p / size;
        vec3 about = normalize(vec3(-p.z, 0.0, p.x) + 1e-5);
        vec3 run = normalize(out_ + about * slope);
        run = normalize(run - dot(run, n) * n);
        // Satin: a band of light across the thread.
        vec3 hv = normalize(key - rd);
        float th = dot(run, hv);
        float satin = pow(max(1.0 - th * th, 0.0), 24.0) * smoothstep(-0.2, 0.5, dot(n, key));
        float lamp = clamp(0.5 + 0.5 * dot(n, key), 0.0, 1.0);
        shade = mix(1.0, shade, 0.15 + 0.85 * uShadow);
        float ao = clamp(1.1 - float(used) / float(most) * 0.8, 0.2, 1.0) * mix(0.55, 1.0, 0.5 + 0.5 * who.z);
        float note = sndChroma(mod(floor(who.y + 0.5) * 7.0, 12.0));
        float dye = 0.02 + 0.5 * place.z + 0.075 * who.x + 0.10 * uEscapeColor * sin(who.y * 2.4);
        vec3 own = ink(dye);
        vec4 f = plait(vec2((place.x * 0.5 + 0.5) * 5.0, place.y * 3.0));
        vec4 g = plait(vec2((f.y * 0.5 + 0.5) * 3.0, f.z * 2.0));
        float cell = LB_TAU * length(p.xz) / gLay[int(who.x)].y / (px * t);
        float s1 = smoothstep(10.0, 34.0, cell) * smoothstep(0.0, 0.6, k1);
        float s2 = smoothstep(60.0, 140.0, cell) * smoothstep(0.3, 1.0, k1 + 0.3 * uFractal);
        float alt = fract(f.w) > 0.25 ? 1.0 : 0.0;
        vec3 cloth = mix(own, ink(dye + 0.16 + 0.14 * uEscapeColor * (f.w - 2.0)), s1 * 0.55 * alt);
        cloth *= mix(1.0, 0.35 + 0.85 * f.x, s1) * mix(1.0, 0.55 + 0.6 * g.x, s2);
        // The threads in a band, laid slantwise.
        float hair = 0.5 + 0.5 * cos(LB_TAU * (2.5 * f.y + 2.0 * f.z));
        cloth *= mix(1.0, 0.55 + 0.75 * hair, s2 * min(gHair, 1.0));
        col = cloth * (0.05 + 0.85 * lamp * lamp + 0.22 * max(-n.y, 0.0)) * ao * mix(0.35, 1.0, shade);
        col += mix(own, vec3(1.0, 0.95, 0.88), 0.45) * satin * (0.55 + 0.35 * s1 * f.x) * mix(0.3, 1.0, shade);
        // The middle band of each ribbon is inlaid with light, each with its own note.
        float inlay = mix(smoothstep(0.24, 0.10, abs(place.x)), alt * smoothstep(0.30, 0.05, abs(f.y)), s1);
        col += ink(dye + 0.30) * inlay * (0.10 + 0.95 * note * note) * (0.6 + 0.4 * ndv);
        float gold = smoothstep(0.80, 0.90, abs(place.x)) * smoothstep(1.06, 0.98, abs(place.x));
        col += mix(ink(dye + 0.5), vec3(1.0, 0.8, 0.45), 0.4) * gold * (0.30 + 0.9 * hat * pow(0.5 + 0.5 * sin(place.y * 3.0 + who.y * 2.0 + 3.0 * clock.z), 4.0));
        col += ink(dye + 0.62) * pow(1.0 - ndv, 3.0) * 0.5 * ao;
        float w = log(size) - gWave;
        col += ink(dye + 0.2) * gWaveK * 0.45 * exp(-14.0 * w * w);
        col = mix(col, far_ + ink(0.10) * 0.10, 1.0 - exp(-0.030 * t * t));
        col *= smoothstep(0.18, 0.75, t);
    }
    heart = heart / (heart + 60.0);
    col += mix(ink(0.05), vec3(1.0, 0.93, 0.8), 0.5) * heart * heart * (0.8 + 0.5 * bass * jump);
    fragColor = vec4(neonFinish(col, 1.15), 1.0);
}
