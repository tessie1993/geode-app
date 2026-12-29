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
//#include lib_chrys

// Chrysanthemum Meadow: a low flight over fields of petals that wind into a spiral with no bottom.
//
// FRACTAL: the neighbourhood of a Misiurewicz point of the Mandelbrot set, where the set and its Julia sets look the same
// and repeat for ever as you go in. It is drawn from the inside out: near a repelling fixed point the map z*z + c is
// only a turn and a stretch by one number, L, so any place in the plane can be carried in by L until it is small, and
// iterated out again. That makes the zoom exact and endless. The angle of L is the number of spiral arms (a third
// of a turn gives three, half a turn the seahorses' two), its length how tightly they wind, and both glide.
// Where a point escapes, its last angle and size cut the slopes into petals: every ring of them carries two to each petal
// of the ring outside. The same flower, wound the other way, opens in the sky.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         raises the ridges between the fields, and drives the flight
//   kick         a swell of ground runs out from the spiral's heart, and through the sky with it
//   snare        every petal closes to its rib and springs open again
//   notes        twelve blossoms drift up out of the heart, one for each note, and glow while it sounds
//   mids         bend the arms
//   hats         dew along the petals' edges
//   build        the valley closes up, a slope steeper with every bar, and the spiral takes one more arm
//   drop         over the edge: the valley is a funnel and we fall down the middle of it
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Ground swell, TEXTURE Petals, FLOW Winding, TONE Season, BUILD Arms, SPACE Valley
//
// Speed runs the clocks. Complexity (Morph) adds arms, Warp bends the ground, Turbulence frays the petals, Intensity the
// light. Spawn adds blossoms, Fractal more rings of petals, Front layer lifts the near ground, Back layer the sky's
// flower, Detail (steps) the march.
//
// Written from the mathematics (Koenigs' linearisation, Tan Lei's similarity theorem); no code was taken from any shader.

#define ME_TAU 6.2831853
#define ME_INKS 16
#define ME_STEPS 34
#define ME_ITER 44
#define ME_LOGB 3.14159265

vec3 gInks[ME_INKS];
float gHue;
// The map near its fixed point: the multiplier's log and angle, the constant, the fixed point, the series.
float gLnR;
float gTh;
vec2 gC;
vec2 gFix;
vec2 gA2;
vec2 gA3;
float gFlow;
float gTurn;
float gRise;    // how steep the valley is
float gRidge;
float gRing;
float gRingOn;
float gRib;     // 0 petals open, 1 closed to a rib
float gPetal;
float gFray;
float gWarpK;
float gLift;     // Front layer: the near ground

float meSat(float x) { return clamp(x, 0.0, 1.0); }
vec2 meMul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 meDiv(vec2 a, vec2 b) { return vec2(a.x * b.x + a.y * b.y, a.y * b.x - a.x * b.y) / dot(b, b); }

void meMix() {
    for (int i = 0; i < ME_INKS; i++) {
        float t = float(i) / float(ME_INKS);
        // Two neighbours and one far accent, so a frame never holds the whole wheel.
        float h = gHue + 0.13 * sin(ME_TAU * 2.0 * t) + 0.40 * smoothstep(0.55, 0.68, t) * smoothstep(1.0, 0.90, t);
        vec3 c = 0.5 + 0.5 * cos(ME_TAU * (vec3(0.0, 0.34, 0.67) + h));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        gInks[i] = mix(c, pal(h), mix(0.28, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
}

vec3 meInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInks[0], gInks[1], gInks[2], gInks[3]) * a + mat4x3(gInks[4], gInks[5], gInks[6], gInks[7]) * b + mat4x3(gInks[8], gInks[9], gInks[10], gInks[11]) * c + mat4x3(gInks[12], gInks[13], gInks[14], gInks[15]) * d;
}

/** The map from its multiplier exp(lr + i th): everything the walk below needs. */
void meMap(float lr, float th) {
    gLnR = lr;
    gTh = th;
    vec2 L = exp(lr) * vec2(cos(th), sin(th));
    gFix = 0.5 * L;
    vec2 L2 = meMul(L, L);
    gC = 0.5 * L - 0.25 * L2;
    gA2 = meDiv(vec2(1.0, 0.0), L2 - L);
    gA3 = meDiv(2.0 * gA2, meMul(L2, L) - L);
}

/** What grows at a place: nearness to the set (0 on it, relative to the distance from the heart), ring, petal, escape angle. */
struct Field {
    float de;
    float ring;
    float s;
    float ang;
    float trap;
    float lr;
    float lake;
};

/** The endless flower at p; `fine` is a pixel's size there against the distance from the heart. */
Field meField(vec2 p, float fine) {
    Field f;
    float r = max(length(p), 1e-5);
    float lr = log(r);
    float a = atan(p.y, p.x);
    f.lr = lr;
    lr -= gFlow * gLnR;
    a -= gFlow * gTh + gTurn;
    float n = ceil((lr + 2.1) / gLnR);
    lr -= n * gLnR;
    a -= n * gTh;
    float m = exp(lr);
    vec2 u = m * vec2(cos(a), sin(a));
    vec2 u2 = meMul(u, u);
    vec2 z = gFix + u + meMul(gA2, u2) + meMul(gA3, meMul(u2, u));
    float D = m * length(vec2(1.0, 0.0) + 2.0 * meMul(gA2, u));
    float cap = 9.0 / max(fine, 1e-4);
    f.trap = 9.0;
    float k = 0.0;
    float m2 = dot(z, z);
    for (int i = 0; i < ME_ITER; i++) {
        if (m2 > 535.5 || D > cap) break;
        D *= 2.0 * sqrt(m2);
        z = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + gC;
        m2 = dot(z, z);
        f.trap = min(f.trap, m2);
        k += 1.0;
    }
    float lz = 0.5 * log(max(m2, 1.0001));
    bool out_ = m2 > 535.5;
    f.s = out_ ? meSat(log2(lz / ME_LOGB)) : 0.0;
    f.de = out_ ? exp(lz) * lz / D : 0.0;
    // Where nothing ever escapes the walk dies down: still water.
    f.lake = out_ ? 0.0 : smoothstep(3.0, 0.3, D);
    f.ring = k - f.s - n;
    f.ang = atan(z.y, z.x) / ME_TAU;
    return f;
}

/** One petal of the ring: how far inside its edge (0..1), across it (-1..1), along it (0..1). `lie` 1 reads the row that lies under it. */
vec3 mePetal(Field f, float lie) {
    float x = (fract(2.0 * f.ang + 0.5 * lie) - 0.5) * 2.0;
    float y = f.s;
    // The row beneath starts half a petal further out, and passes from this ring's half into the next ring's.
    if (lie > 0.5) {
        if (y > 0.5) { y -= 0.5; }
        else { y += 0.5; x = (fract(4.0 * f.ang + 0.5) - 0.5) * 2.0; }
    }
    // Narrow at the root, full, then a point; two of them stand on each one outside.
    float w = (0.35 * (1.0 - lie) + (0.65 + 0.35 * lie) * smoothstep(0.0, 0.45, y)) * sqrt(max(1.0 - y * y * y, 0.0)) * mix(0.97, 0.22, gRib);
    w *= 1.0 - gFray * (0.5 + 0.5 * sin(23.0 * y + 9.0 * x));
    return vec3(meSat((w - abs(x)) / max(w, 0.02)), x / max(w, 0.02), y);
}

/** The ground's height over its distance from the heart. */
float meRise(Field f, float fine) {
    float ridge = exp(-7.0 * f.de) * (1.0 - 0.35 * exp(-60.0 * f.de)) * (1.0 - 0.75 * f.lake);
    float wave = f.lr - gRing;
    float h = gRise + gLift * smoothstep(-1.4, -0.2, f.lr) + gRidge * ridge + 0.07 * gRingOn * exp(-7.0 * wave * wave);
    vec3 q = mePetal(f, 0.0);
    float seen = smoothstep(0.26, 0.03, fine / max(f.de, 1e-4));
    h += seen * gPetal * min(f.de, 0.25) * 0.16 * (sqrt(q.x) + 0.30 * f.s);
    return h;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = meSat(uKnob[0]), k1 = meSat(uKnob[1]), k2 = meSat(uKnob[2]);
    float k3 = meSat(uKnob[3]), k4 = meSat(uKnob[4]), k5 = meSat(uKnob[5]);
    float kick = meSat(sndShaped(SND_KICK_ENV));
    float snare = meSat(sndShaped(SND_SNARE_ENV));
    float hat = meSat(0.7 * sndShaped(SND_HAT_ENV) + 0.35 * sndLevel(SND_TREBLE_ATT));
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float drop = SND_IN_DROP;
    float build = SND_IN_BUILD;
    float climb = 5.0 - abs(mod(SND_CLIMB, 10.0) - 5.0);
    float verse = 1.0 - max(build, drop);
    float bars = SND_BAR_COUNT + smoothstep(0.0, 0.7, meSat(SND_BAR_PHASE));

    gHue = 0.56 + 0.9 * (k3 - 0.5) + 0.010 * mt + 0.21 * SND_SECTION_GLIDE + 0.05 * climb + 0.26 * drop;
    meMix();

    // How many arms, and how they wind.
    float g0 = floor(SND_SECTION_GLIDE), g1 = SND_SECTION_GLIDE - g0;
    float armA = 3.0 + 2.0 * abs(sin(2.1 * g0)), armB = 3.0 + 2.0 * abs(sin(2.1 * (g0 + 1.0)));
    float arms = mix(armA, armB, g1) + climb + 2.8 * drop + 5.0 * (k4 - 0.5) + 2.0 * clamp(uMorph, 0.0, 1.0);
    arms += 0.35 * verse * sin(0.7854 * bars);
    arms = clamp(arms, 2.0, 11.0);
    float curl = -0.15 + 0.60 * k2 + 0.45 * max(k2 - 0.5, 0.0) + 0.05 * (mids - 0.5) + 0.05 * sin(0.21 * mt) + 0.45 * drop;
    float lnr = mix(0.34, 0.24, meSat(0.2 * climb)) + 0.08 * drop;
    float s = 0.085 * bt + 0.050 * mt + 0.8 * drop;
    gFlow = fract(s);
    float whole = mod(floor(s), 48.0);

    gRib = meSat(1.1 * snare * k0 * 2.0) * 0.8;
    gPetal = 2.0 * k1;
    gFray = 0.25 * clamp(uTurbulence, 0.0, 1.0);
    gRidge = (0.06 + 0.04 * k0 + 0.30 * bass * k0) * (1.0 + 0.8 * drop);
    gLift = 0.14 * uFrontLayer;
    gRing = 1.9 - 4.2 * kick;
    gRingOn = smoothstep(0.02, 0.4, kick) * 2.0 * k0;
    float steep = mix(0.10, 0.62, meSat(0.2 * climb));
    gRise = mix(steep, 1.25 + 0.55 * cos(1.5708 * bars), drop) + 0.5 * (k5 - 0.5) * (1.0 + drop);

    // The eye: low over the field, looking across the heart; in the drop straight above it, looking down.
    float sway = sin(0.27 * mt), lift = sin(0.19 * bt + 1.0);
    vec3 eyeV = vec3(0.55 * sway, 0.46 + gRise * 1.02 + 0.13 * lift + 0.10 * k5, -1.0 - 0.18 * lift);
    vec3 atV = vec3(-0.12 * sway, 0.12 + 0.35 * gRise, 0.45);
    float fall = smoothstep(0.0, 1.0, drop);
    vec3 eyeD = vec3(0.42 * sin(0.7854 * bars), 2.15 + 0.35 * cos(0.7854 * bars), -0.42 * cos(0.7854 * bars));
    vec3 ro = mix(eyeV, eyeD, fall);
    vec3 at = mix(atV, vec3(0.0, 0.25, 0.0), fall);
    ro.y -= 0.10 * uCamDolly;
    vec3 fw = normalize(at - ro);
    vec3 up0 = normalize(mix(vec3(0.12 * sway, 1.0, 0.0), vec3(0.0, 0.0, 1.0), smoothstep(0.1, 0.8, fall)));
    vec3 rt = normalize(cross(up0, fw));
    vec3 up = cross(fw, rt);
    float wide = mix(1.45, 1.05, smoothstep(0.45, 1.2, uSceneView.x)) * mix(1.0, 0.75, fall) ;
    vec3 cv = uCamBasis * normalize(vec3(uv * wide, uCamFocal * 0.8));
    vec3 rd = normalize(rt * cv.x + up * cv.y + fw * cv.z);
    float px = 2.0 * wide / (uResolution.y * uCamFocal * 0.8);
    gTurn = 0.0;
    gWarpK = 0.02 + 0.10 * clamp(uWarp, 0.0, 1.0);

    meMap(lnr, ME_TAU / arms + curl * lnr);

    // March to the ground: free air above the highest ridge is crossed without reading the flower.
    float top = gRise + max(gLift, 0.0) + gRidge + 0.07 * gRingOn + 0.09 * gPetal;
    float slack = 1.0 / sqrt(1.0 + top * top);
    float t = 0.02;
    float tMax = mix(14.0, 9.0, drop);
    bool hit = false;
    float budget = clamp(uSteps * 0.36, 14.0, float(ME_STEPS));
    Field f0;
    vec3 p = ro;
    float hC = 0.0;
    vec2 slope = vec2(0.0);
    float e = 0.01;
    vec2 q0 = vec2(0.0);
    float fine = 0.001;
    float scale = 1.0;
    float stage = 0.0;
    // One loop, one place where the flower is read: the march, then three looks at what was met for its slope.
    for (int i = min(int(uLife), 0); i < ME_STEPS + 60; i++) {
        vec2 rp;
        if (stage < 0.5) {
            p = ro + rd * t;
            float r = length(p.xz);
            float air = (p.y - top * r) * slack;
            if (air > 0.03 * r + 0.004) { t += max(air, 0.01); if (t > tMax) stage = 1.0; else continue; }
            else rp = p.xz;
            budget -= 1.0;
            if (budget < 0.0) { hit = true; stage = 1.0; }
        }
        if (stage > 0.5 && stage < 1.5) {
            // Met, or gone up into the sky: there the flower is read flat, round a point ahead.
            stage = 2.0;
            if (hit) {
                q0 = p.xz;
                scale = max(length(q0), 1e-3);
                fine = px * t / scale * 1.4;
            } else {
                vec3 c = normalize(vec3(0.0, mix(0.72, 0.46, smoothstep(0.5, 1.2, uSceneView.x)) + 0.4 * gRise, 1.0));
                vec3 cr = normalize(cross(vec3(0.0, 1.0, 0.0), c));
                vec3 cu = cross(c, cr);
                q0 = vec2(dot(rd, cr), dot(rd, cu)) / max(1.0 + dot(rd, c), 0.05) * (2.6 - 0.8 * uBackLayer);
                scale = max(length(q0), 1e-3);
                fine = px * 2.0 / scale;
                // The sky's own flower: more arms, wound the other way.
                gFlow = fract(0.6 * s + 0.3);
                meMap(0.24, -ME_TAU / (arms + 5.0) - curl * 0.24);
            }
            e = max(1.3 * fine, 0.006);
        }
        if (stage > 1.5) rp = q0 + scale * e * (stage < 2.5 ? vec2(0.0) : (stage < 3.5 ? vec2(1.0, 0.0) : vec2(0.0, 1.0)));
        rp += gWarpK * length(rp) * sin(2.0 * log(length(rp) + 1e-3) + vec2(0.0, 1.6) + 3.0 * rp.yx / (length(rp) + 1e-3));
        Field f = meField(rp, stage < 0.5 ? 0.03 : fine);
        float h = meRise(f, stage < 0.5 ? max(0.03, px * t / max(length(rp), 1e-3)) : fine);
        if (stage < 0.5) {
            float r = length(p.xz);
            float d = p.y - h * r;
            if (d < 0.0015 * t + 0.0006) { hit = true; stage = 1.0; }
            else { t += max(0.62 * d * slack, 0.0015 * t); if (t > tMax) stage = 1.0; }
            continue;
        }
        if (stage < 2.5) { f0 = f; hC = h; }
        else if (stage < 3.5) slope.x = (h - hC) / e;
        else { slope.y = (h - hC) / e; break; }
        stage += 1.0;
    }

    vec2 dir = q0 / scale;
    // Slope of r * h: the cone's own, and the relief's.
    vec2 grad = hit ? dir * hC + slope : slope;
    vec3 n = hit ? normalize(vec3(-grad.x, 1.0, -grad.y)) : normalize(vec3(-1.6 * grad, 1.0));
    vec3 light = hit ? normalize(vec3(-0.55, 0.75, 0.35)) : normalize(vec3(-0.5, 0.6, 0.65));
    vec3 vw = hit ? -rd : vec3(0.0, 0.0, 1.0);

    vec3 pq = mePetal(f0, 0.0);
    vec3 pu = mePetal(f0, 1.0);
    float seen = smoothstep(0.26, 0.03, fine / max(f0.de, 1e-4));
    float ring = f0.ring + f0.s + (hit ? whole : 0.0);
    float turn = 0.125 * ring + 0.10 * f0.s;
    vec3 a = meInk(0.5 * turn + 0.10);
    vec3 b = meInk(0.5 * turn + 0.30 + 0.07 * sin(ME_TAU * f0.ang));
    float rib = smoothstep(0.16, 0.0, abs(pq.y)) * step(0.001, pq.x);
    float inside = smoothstep(0.0, 0.10, pq.x);
    // Side veins run out from the rib, and between them finer ones: feathers in a feather.
    float vy = (2.0 + 6.0 * k1) * f0.s - 1.3 * abs(pq.y);
    float vein = smoothstep(0.30, 0.05, abs(fract(vy) - 0.5)) + 0.5 * smoothstep(0.30, 0.05, abs(fract(3.0 * vy + 2.0 * abs(pq.y)) - 0.5));
    vein *= seen * inside * (1.0 - pq.y * pq.y);
    // Or petals inside the petal, one within another, each its own colour.
    float nest = (1.0 + 6.0 * k1 + 4.0 * uFractal) * pow(pq.x, 0.8) - 0.25 * bt;
    float hoop = smoothstep(0.18, 0.05, abs(fract(nest) - 0.5));
    float kind = 0.5 + 0.5 * cos(ME_TAU * ring / 3.0);
    float un = smoothstep(0.0, 0.12, pu.x) * smoothstep(0.0, 0.35, pu.z);
    vec3 under = meInk(0.5 * turn + 0.45) * (0.07 + un * (0.12 + 0.40 * pu.z + 0.25 * smoothstep(0.2, 0.0, abs(pu.y))));
    under += meInk(0.70) * exp(-20.0 * abs(pu.x - 0.08)) * step(0.001, pu.x) * 0.55 * smoothstep(0.0, 0.5, pu.z);
    under *= 1.0 + 0.8 * drop;
    under *= 0.45 + 0.55 * smoothstep(0.0, 0.5, 1.3 - abs(2.0 * fract(2.0 * f0.ang) - 1.0));
    vec3 body = mix(under, mix(a, b, f0.s) * (0.30 + 0.60 * f0.s), inside);
    vec3 feather = mix(body, mix(body * 0.45, meInk(0.5 * turn + 0.5) * 0.9, meSat(vein - 0.4)), meSat(vein));
    vec3 layers = mix(body * 0.35, mix(meInk(0.5 * turn + 0.16 * floor(nest + 0.5)), body, 0.25) * 0.95, hoop * seen);
    body = mix(body, mix(feather, layers, smoothstep(0.35, 0.65, kind) * inside), meSat(2.0 * k1) * (0.6 + 0.4 * inside));
    body = mix(mix(a, b, 0.5) * 0.35, body, seen);
    float key = max(dot(n, light), 0.0);
    float back = max(dot(n, normalize(vec3(0.6, 0.25, -0.5))), 0.0);
    vec3 col = body * (0.16 + 1.05 * key) + meInk(0.62) * body * back * 0.7;
    // The petal's rib, its lit edge, the dew.
    float edge = exp(-26.0 * abs(pq.x - 0.07)) * seen * step(0.001, pq.x);
    col += meInk(0.5 * turn + 0.62) * rib * seen * (0.10 + 0.5 * k1) * (0.4 + 0.8 * mids);
    col += (0.45 + 0.55 * b) * edge * (0.12 + 0.95 * hat) * (0.3 + k1);
    // The crest: the set itself, all the arms at once.
    float crest = exp(-f0.de * mix(24.0, 34.0, k1)) * (hit ? 1.0 - 0.6 * drop : 0.40);
    col = mix(col, meInk(0.70 + 0.04 * ring) * (0.45 + 0.75 * key), 0.75 * crest);
    col += meInk(0.76) * crest * crest * (0.25 + 0.75 * bass);
    // The lakes: rings within rings round every still point, drifting.
    if (f0.lake > 0.0) {
        float tr = sqrt(f0.trap);
        float wave = 9.0 * tr + 0.35 * bt;
        vec3 water = mix(meInk(0.66 + 0.5 * tr), meInk(0.10 + 0.8 * tr), smoothstep(0.3, 0.7, fract(wave)));
        water *= 0.45 + 0.8 * smoothstep(0.35, 0.05, abs(fract(wave) - 0.5)) * (0.4 + 0.6 * meSat(bass)) + 0.7 * exp(-9.0 * tr);
        col = mix(col, water, f0.lake * (1.0 - 0.5 * drop));
    }
    vec3 hv = normalize(light + vw);
    float sp = max(dot(n, hv), 0.0);
    col += (0.5 + 0.5 * b) * (0.55 * pow(sp, 60.0) + 0.12 * pow(sp, 14.0)) * (0.6 + 0.8 * hat);
    // The kick's swell.
    float wv = f0.lr - gRing - (hit ? 0.0 : 0.4);
    col += meInk(0.68) * gRingOn * exp(-16.0 * wv * wv) * (0.10 + 0.55 * edge + 0.45 * crest + 0.25 * rib);

    // Air: the far fields go into the colour of the sky behind them; the heart glows.
    vec3 haze = mix(meInk(0.05), meInk(0.64), 0.35 + 0.35 * sin(3.0 * rd.x + 0.3 * mt)) * 0.42;
    // Mist in folds, drawn out along the horizon.
    float fold_ = 5.0 * rd.y + 0.8 * sin(2.3 * rd.x + 0.4 * mt) + 0.35 * sin(6.1 * rd.x - 0.3 * bt + 9.0 * rd.y);
    haze *= 0.55 + 0.9 * smoothstep(0.25, 0.0, abs(fract(3.0 * fold_) - 0.5)) * (0.5 + 0.5 * sin(5.0 * fold_));
    if (hit) {
        float far = 1.0 - exp(-mix(0.042, 0.03, drop) * max(t - 1.0, 0.0) * max(t - 1.0, 0.0) * mix(1.2, 0.5, k5));
        col = mix(col, haze, meSat(far) * (1.0 - 0.8 * drop));
        col = mix(col, col * smoothstep(0.02, 0.5, scale) , drop);
    } else {
        col *= 0.85;
        float low = exp(-14.0 * max(rd.y - gRise * 0.8, 0.0));
        col = mix(col, haze, 0.8 * low);
    }
    float heart = hit ? exp(-9.0 * scale) : exp(-6.0 * scale) * 0.6;
    col += meInk(0.72) * heart * (0.5 + 0.7 * bass) + vec3(1.0, 0.9, 0.7) * exp(-26.0 * scale) * 0.7;

    // The notes: blossoms carried out along the arms.
    for (int j = 0; j < 12; j++) {
        float fj = float(j);
        float ph = fract(s * 0.5 + fj * 0.381966);
        float lr = mix(-2.6, 0.75, ph);
        float a_ = fj * 2.39996 + 1.2 * lr;
        float r = exp(lr);
        vec3 c = vec3(r * cos(a_), 0.0, r * sin(a_));
        c.y = r * (gRise + gRidge + 0.16 + 0.10 * sin(fj * 1.7 + 0.5 * mt));
        vec3 v = c - ro;
        float dz = dot(v, rd);
        if (dz < 0.12 || (hit && dz > t + 0.05)) continue;
        vec3 off = v - rd * dz;
        vec2 o = vec2(dot(off, rt), dot(off, up)) / (0.085 * r + 0.004);
        float lo = length(o);
        if (lo > 5.0) continue;
        // Spawn: each throws off a ring of small ones.
        if (lo > 1.15 && uSpawn > 0.0) {
            float sa = atan(o.y, o.x) - 0.3 * mt;
            sa = mod(sa + ME_TAU / 12.0, ME_TAU / 6.0) - ME_TAU / 12.0;
            o = (lo * vec2(cos(sa), sin(sa)) - vec2(1.75, 0.0)) / max(0.42 * uSpawn, 0.02);
            lo = length(o);
        }
        float note = sndChroma(fj);
        note *= note;
        float show = smoothstep(0.0, 0.15, ph) * smoothstep(1.0, 0.85, ph) * smoothstep(0.12, 0.5, dz);
        float pa = atan(o.y, o.x) + 0.4 * mt * (mod(fj, 2.0) * 2.0 - 1.0);
        float petals = 0.62 + 0.38 * abs(cos(2.5 * pa + 0.6 * lo));
        float body_ = smoothstep(0.0, 0.10, petals - lo);
        float line = exp(-14.0 * abs(lo - petals)) + 0.6 * exp(-14.0 * abs(lo - 0.55 * petals)) + exp(-9.0 * lo);
        vec3 ink = meInk(0.55 + 0.04 * fj);
        col = mix(col, ink * (0.25 + 0.5 * lo), 0.75 * body_ * show);
        col += ink * show * (line * (0.35 + 1.6 * note) + 0.16 * note / (0.4 + lo * lo));
    }

    col *= 1.0 - 0.10 * dot(uv, uv);
    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.18), 0.0);
    col = 1.0 - exp(-1.9 * col);
    col = mix(col, col * col * (3.0 - 2.0 * col), 0.35);
    fragColor = vec4(grade(col), 1.0);
}
