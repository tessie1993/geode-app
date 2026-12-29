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
//#include lib_bulb

// Bulb Slice: the stone and the saw.
//
// FRACTAL: a Mandelbulb grown over with stone and sawn through. On a cut face lie the levels of its escape potential, coloured as
// agate bands; across them run fibres along the angle its orbit left at; where the orbit never leaves, the stone is hollow and
// lined with crystals. The rind that is left is carved along the orbit's nearest approach. The wall behind is agate as well: the
// levels of a polynomial that is squared and shifted three times, every root of it a pocket of crystals.
//
// Music: a kick is a bright level that runs out through the bands of every face and on through the wall; the bass thickens the
// stone and spreads the slabs; the snare turns slab against slab; the spectrum lifts each slab by its own band and lights its own
// bands; the mids roll the body inside the stone; the notes light the crystals, a note to a crystal; hats glint on their facets.
// In the verse one face travels through the stone. The build saws it once more every bar. On the drop the slabs stand apart and
// fan out round the saw's line.
//
// The knobs: 0 PULSE how hard the music moves it; 1 TEXTURE a few broad bands to many fine ones; 2 FLOW a still wall to a
// stirred one, and how the body rolls; 3 TONE the stains and the light; 4 BUILD how thin it is sawn; 5 SPACE near to far.
// Cost: one field call in one loop, five rounds, skipped wherever the saw's plane is nearer; crystals only in the hollows.

#define BS_STEPS 112
#define BS_TAU 6.2831853
#define BS_BOUND 1.5
#define BS_SIDE 6.0

/** The slabs: how thick, how far apart, how much each is turned past the last, where in the stone the first cut runs. */
float gThick;
float gGap;
float gFan;
float gCut;
/** Where in the world that first face stands. */
float gStand;
/** How far the stone stands out from the body inside it. */
float gRind;
/** The body in the stone: its power, its turn, its rounds. */
float gPow;
mat3 gLie;
int gIters;
/** How far each of seven slabs is lifted out of the row. */
float gLift[7];
/** The ring a kick sends out through the bands: where, how strong. */
vec2 gRing;
float gBar;
float gDrive;
float gHue;
float gChaos;
float gPixel;
float gGrain;
vec3 gRamp[12];

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    a *= a * (3.0 - 2.0 * a), b *= b * (3.0 - 2.0 * b), c *= c * (3.0 - 2.0 * c);
    return mat4x3(gRamp[0], gRamp[1], gRamp[2], gRamp[3]) * a + mat4x3(gRamp[4], gRamp[5], gRamp[6], gRamp[7]) * b + mat4x3(gRamp[8], gRamp[9], gRamp[10], gRamp[11]) * c;
}

float swing(float band) {
    return (band - 1.0) / (band + 1.0);
}

float hash1(float n) {
    return fract(sin(n * 12.9898) * 43758.5453);
}

/**
 * The stone, sawn: distance; trap x nearest to the middle, y to the equator, z the logarithm of the potential, w the angle the
 * orbit left at; mat 1 on a sawn face, 0 on the rind, and in tens the slab.
 */
BulbHit bulbMap(vec3 p) {
    // Which slab, and the same point in the stone before it was sawn. The first has nothing before it: its face is what the
    // saw has just laid open.
    float pitch = gThick + gGap;
    float s = p.z - gStand + 0.5 * gThick;
    float id = clamp(floor(s / pitch + 0.5), -BS_SIDE, 0.0);
    float off = s - id * pitch;
    float face = abs(off) - 0.5 * gThick;
    float other = 0.5 * pitch + 0.5 * gGap - abs(off);
    if ((id > -0.5 && off > 0.0) || (id < 0.5 - BS_SIDE && off < 0.0)) other = 1.0e3;
    vec3 q = vec3(p.x, p.y - gLift[int(id + BS_SIDE)], gCut + off + (id - 0.5) * gThick);
    float a = gFan * id;
    q.xy = mat2(cos(a), -sin(a), sin(a), cos(a)) * q.xy;
    vec4 trap = vec4(9.0, 9.0, 0.0, 0.0);
    float ball = length(q) - BS_BOUND;
    if (face > 0.12 || ball > 0.3) return BulbHit(min(max(face, ball), max(other, 0.02)), trap, 0.0);
    float lip = 1.0;
    if (gChaos > 0.001) {
        q += gChaos * 0.05 * sin(3.3 * q.yzx + vec3(0.0, 1.7, 3.1) + 0.6 * gBar);
        lip = 1.0 + 0.3 * gChaos;
    }
    vec3 c = gLie * q;
    vec3 z = c;
    float dr = 1.0;
    float r = max(length(z), 1.0e-5);
    float left = float(gIters);
    float ph = atan(z.z, z.x + 1.0e-7);
    for (int i = 0; i < 9; i++) {
        if (i >= gIters) break;
        if (r > 3.0) {
            left = float(i);
            break;
        }
        float rn = pow(r, gPow - 1.0);
        dr = gPow * rn * dr + 1.0;
        float th = acos(clamp(z.y / r, -1.0, 1.0)) * gPow;
        ph = atan(abs(z.z), z.x + 1.0e-7) * gPow + 0.4;
        float sn = sin(th);
        z = rn * r * vec3(sn * cos(ph), cos(th), sn * sin(ph)) + c;
        r = max(length(z), 1.0e-5);
        trap.x = min(trap.x, r);
        trap.y = min(trap.y, abs(z.y));
    }
    float lr = log(max(r, 1.0001));
    trap.z = log(max(lr, 1.0e-4)) - left * log(gPow);
    trap.w = atan(abs(z.z), z.x + 1.0e-7);
    float d = (0.5 * lr * r / dr - gRind) / lip;
    float cut = step(d, face);
    return BulbHit(min(max(d, face), max(other, 0.02)), trap, cut + 10.0 * (id + BS_SIDE));
}

//#include lib_bulb_field

/** Agate at level u of a field: bands that keep their own widths and stains, fine lines between some of them. blur: a pixel, in levels. */
vec3 agate(float u, float blur, float seed) {
    float x = u * gGrain;
    float b = blur * gGrain;
    // Uneven bands: the level itself is stretched and squeezed before it is cut.
    x += 0.42 * sin(1.9 * x + seed) + 0.25 * sin(4.3 * x + 2.0 * seed);
    b *= 1.6;
    float id = floor(x);
    float f = x - id;
    float h = hash1(id + 7.0 * floor(seed));
    float play = sndSpectrum(0.05 + 0.85 * h) * gDrive;
    vec3 a = ink(gHue + 0.34 * h + 0.05 * u);
    vec3 c = ink(gHue + 0.34 * hash1(id + 1.0 + 7.0 * floor(seed)) + 0.05 * u);
    vec3 col = mix(a, c, smoothstep(0.9 - b, 0.9 + b, f));
    // Milk and stain by turns.
    float milk = 0.25 + 0.75 * h * h;
    col = mix(col * col * 0.8, vec3(0.92, 0.86, 0.80), 0.55 * step(0.72, h) * (1.0 - 0.6 * f)) * milk;
    col += a * play * 0.6;
    float fine = 0.5 + 0.5 * cos(BS_TAU * f * (3.0 + floor(5.0 * h)));
    col *= mix(1.0, 0.55 + 0.6 * fine, step(0.35, h) / (1.0 + 60.0 * b * b));
    float line = 1.0 - smoothstep(0.03 + b, 0.07 + 2.0 * b, min(f, 1.0 - f));
    return col + ink(gHue + 0.55) * line * (0.55 + 0.9 * play) / (1.0 + 20.0 * b * b);
}

/** The crystals of the hollow at q: points crowded together, each cut to its own few faces. x its light, y its own number, z how near its edge. */
vec3 druse(vec2 q, vec3 l) {
    vec2 at = floor(q);
    vec2 f = q - at;
    float best = 9.0;
    float next = 9.0;
    vec2 way = vec2(0.0);
    float own = 0.0;
    for (int i = 0; i < 9; i++) {
        vec2 g = vec2(float(i % 3), float(i / 3)) - 1.0;
        float h = hash1(at.x + g.x + 57.0 * (at.y + g.y));
        vec2 to = g + 0.5 + 0.38 * sin(vec2(0.35 * gBar, 0.0) + BS_TAU * vec2(h, fract(17.0 * h))) - f;
        float d = dot(to, to);
        if (d < best) {
            next = best;
            best = d;
            way = to;
            own = h;
        } else next = min(next, d);
    }
    // Six faces to a point, each leaning its own way.
    float a = atan(way.y, way.x + 1.0e-6) + own * BS_TAU;
    float side = (floor(a * 6.0 / BS_TAU) + 0.5) * BS_TAU / 6.0 - own * BS_TAU;
    vec3 n = normalize(vec3(cos(side), sin(side), 0.75) + 0.5 * vec3(cos(own * 40.0), sin(own * 40.0), 0.0));
    return vec3(max(dot(n, l), 0.0), own, sqrt(next) - sqrt(best));
}

float ring(float s) {
    float x = s - gRing.x;
    return gRing.y * exp(x > 0.0 ? -60.0 * x * x : -7.0 * x * x);
}

void main() {
    vec2 uv = view();
    float k0 = clamp(uKnob[0], 0.0, 1.0);
    float k1 = clamp(uKnob[1], 0.0, 1.0);
    float k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0);
    float k4 = clamp(uKnob[4], 0.0, 1.0);
    float k5 = clamp(uKnob[5], 0.0, 1.0);

    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    gBar = SND_BAR_COUNT + phase;
    float step1 = SND_BAR_COUNT + smoothstep(0.0, 0.75, phase);
    gDrive = clamp(1.4 * SND_DRIVE * uSoundDrive, 0.0, 1.0) * clamp(uIntensity, 0.0, 2.0);
    float drop = SND_IN_DROP;
    float build = SND_IN_BUILD;
    float climb = SND_CLIMB;
    float push = 2.0 * k0 * gDrive;
    gHue = 0.03 * step1 + 0.35 * SND_SECTION_GLIDE + 0.22 * drop + 0.7 * (k3 - 0.5) + uColorShift;
    gChaos = 1.2 * uTurbulence + 0.8 * uWarp;
    gGrain = mix(1.6, 5.2, k1);
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0;
        vec3 own = 0.5 + 0.5 * cos(BS_TAU * (t + vec3(0.55, 0.86, 0.10)));
        own = pow(own, vec3(1.3, 1.6, 1.2)) * vec3(1.1, 0.95, 1.05);
        gRamp[i] = mix(own, pal(t), 0.25);
    }

    // The saw: one face that travels through the stone in the verse, one more cut a bar up the build, and on the drop all of it
    // stands apart in slabs, each turned past the last.
    gThick = mix(1.45, 1.45 * exp(-0.40 * climb), build);
    gThick = mix(gThick, 0.20, drop) * exp(2.0 * (0.5 - k4)) * (1.0 - 0.35 * uMorph);
    gThick = max(gThick, 0.10);
    gGap = mix(0.30, 0.16 + 0.035 * climb, build);
    gGap = mix(gGap, 0.34, drop) + 0.08 * push * max(swing(SND_BASS_ATT), -0.4);
    gGap = max(gGap, 0.03);
    gCut = mix(0.02 + 0.42 * sin(1.15 * step1 + 0.5), 0.30 + 0.10 * climb, build);
    gCut = mix(gCut, 0.78, drop);
    gStand = gCut + mix(0.0, 0.55 * gGap * 1.6 / (gThick + 0.4), max(build, drop));
    gFan = (0.10 * sin(0.5 * step1) + 0.08 * push * SND_SNARE_ENV) * (1.0 - drop) + (0.34 + 0.16 * sin(0.8 * step1) + 0.07 * push * SND_SNARE_ENV) * drop;
    gFan += 0.6 * clamp(uTwist, -1.0, 1.0);
    for (int i = 0; i < 7; i++) gLift[i] = push * (0.08 + 0.14 * drop) * (min(sndSpectrum(0.90 - 0.13 * float(i)), 1.0) - 0.25);
    gRind = 0.11 + 0.03 * push * swing(SND_BASS_ATT);
    gPow = 6.0 + 2.4 * sin(0.9 * step1 + 0.4) * (1.0 - drop) - 1.6 * drop + 3.0 * uMorph;
    gIters = uSteps < 80.0 ? 4 : 5;
    float ax = 0.38 * step1;
    float ay = 1.8 * k2 * sin(0.23 * gBar) + 0.25 * push * swing(SND_MID_ATT);
    vec2 cx = vec2(cos(ax), sin(ax));
    vec2 ca = vec2(cos(ay), sin(ay));
    gLie = mat3(1.0, 0.0, 0.0, 0.0, cx.x, -cx.y, 0.0, cx.y, cx.x) * mat3(ca.x, -ca.y, 0.0, ca.y, ca.x, 0.0, 0.0, 0.0, 1.0);
    float beat = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    gRing = vec2(-0.3 + 3.2 * beat, push * smoothstep(0.02, 0.6, SND_KICK_ENV) * (1.0 - smoothstep(0.75, 1.0, beat)));
    gPixel = 2.0 / (uCamFocal * uResolution.y);

    // The eye swings across the faces from one side to the other, never square on for long.
    float yaw = 0.62 * sin(0.95 * step1 + 0.6);
    yaw = mix(yaw, 0.40 + 0.12 * climb, build);
    yaw = mix(yaw, -0.62 + 0.20 * sin(0.9 * step1), drop) + 1.5708;
    float up = 0.30 * sin(0.7 * step1 + 1.0) + 0.10;
    up = mix(up, 0.12 + 0.30 * sin(0.9 * step1), max(build, drop));
    float away = mix(2.05 + 0.60 * sin(1.9 * step1 + 0.8), 2.15 + 0.16 * climb, build);
    away = mix(away, 3.05 + 0.3 * sin(step1), drop) * mix(0.62, 1.5, k5) / pow(clamp(uSceneView.x, 0.45, 1.0), 0.6);
    away *= 1.0 - 0.3 * uCamDolly;
    vec2 cu = vec2(cos(up), sin(up));
    vec2 cy = vec2(cos(yaw), sin(yaw));
    vec3 fwd = vec3(-cu.x * cy.x, -cu.y, -cu.x * cy.y);
    vec3 right = vec3(-cy.y, 0.0, cy.x);
    mat3 frame = mat3(right, cross(fwd, right), fwd);
    float bank = 0.30 * sin(0.6 * step1 + 0.8);
    vec2 eye = mat2(cos(bank), -sin(bank), sin(bank), cos(bank)) * uv + vec2(0.30 * sin(1.3 * step1), 0.20 * cos(1.1 * step1)) * (1.0 - 0.7 * max(build, drop));
    vec3 ro = -fwd * away;
    vec3 rd = normalize(frame * (uCamBasis * vec3(eye, uCamFocal)));
    growSetup(ro, 1.5 * away, true);

    vec2 tb = bulbBound(ro, rd, vec3(0.0, 0.0, -0.3), 2.3 + growSlack(BS_BOUND, 1.0, 0.2));
    int mode = tb.y > 0.0 ? 0 : 9;
    float t = max(tb.x, 0.1);
    float used = 0.0;
    float eps = 1.0e-3;
    float near = 1.0e3;
    vec3 p = vec3(0.0);
    vec3 nor = vec3(0.0);
    BulbHit hit = BulbHit(1.0, vec4(1.0), 0.0);
    bool solid = false;
    for (int i = 0; i < BS_STEPS + 6; i++) {
        if (mode > 5) break;
        int j = mode - 2;
        vec3 tap = vec3(j == 0 || j == 3 ? 1.0 : -1.0, j == 1 || j == 3 ? 1.0 : -1.0, j == 2 || j == 3 ? 1.0 : -1.0);
        vec3 q = mode == 0 ? ro + rd * t : p + tap * eps;
        BulbHit h = bulbField(q);
        if (mode == 0) {
            eps = 0.8 * gPixel * t + 0.0005;
            near = min(near, h.d);
            if (h.d < eps) {
                solid = true;
                hit = h;
                p = q;
                mode = 2;
                continue;
            }
            used += 1.0;
            t += max(0.9 * h.d, 0.6 * eps);
            if (t > tb.y || used >= uSteps) mode = 9;
        } else {
            nor += tap * h.d;
            mode++;
        }
    }

    // What the ray met, as a level in the stone: on a face its own, in the wall behind the level of a wide slow field.
    float glint = clamp(SND_HAT_ENV, 0.0, 1.0) * push;
    vec3 col = vec3(0.0);
    float slab = floor(hit.mat * 0.1);
    float cut = hit.mat - 10.0 * slab;
    vec3 key = normalize(frame[0] * 0.5 + frame[1] * 0.8 - fwd * 0.5);
    if (solid) nor = normalize(nor);
    bool sawn = solid && cut > 0.5;
    float u;
    float blur;
    float seed;
    vec2 w = growBackdrop2((rd * frame).xy * 1.7, 0.2);
    w += 0.16 * sin(2.1 * w.yx + vec2(0.31, -0.23) * gBar) * (0.3 + 1.4 * k2);
    w += 0.07 * sin(5.3 * w.yx + vec2(-0.4, 0.33) * gBar) * (0.3 + 1.4 * k2);
    if (sawn) {
        u = hit.trap.z;
        blur = 3.0 * eps / max(gRind, 0.02);
        seed = 1.0 + slab;
    } else {
        // The wall is agate too: the levels of a polynomial, each of whose roots is a pocket of crystals of its own.
        float dw = 1.0;
        vec2 f = 1.15 * w;
        for (int i = 0; i < 3; i++) {
            dw *= 2.0 * length(f) + 0.05;
            f = vec2(f.x * f.x - f.y * f.y, 2.0 * f.x * f.y) + vec2(-0.75, 0.0) + 0.55 * vec2(cos(0.19 * gBar + 1.9 * float(i)), sin(0.23 * gBar + 1.3 * float(i)));
        }
        u = 0.42 * log(length(f) + 1.0e-3);
        blur = 0.8 * gPixel * dw / (length(f) + 0.01);
        seed = 11.0;
    }
    vec3 band = agate(u, blur, seed);
    // Hollows are lined with crystals, small at the wall and larger inward; the orbit gives them their colour.
    vec4 tr = hit.trap;
    float heart = sawn ? 1.0 - smoothstep(-6.6, -5.8, u) : 1.0 - smoothstep(-0.27, -0.22, u);
    if (solid && !sawn) heart = 0.0;
    vec3 stone = vec3(0.0);
    if (heart > 0.0) {
        float deep = sawn ? tr.x : -0.5 * u;
        vec2 at = sawn ? p.xy : 0.8 * w;
        vec2 bend = sawn ? tr.xy : vec2(0.0);
        vec3 fine = druse(at * 9.0 + 3.0 * bend, key);
        vec3 big = druse(at * 3.6 + 1.5 * slab + 0.8 * bend, key);
        vec3 gem = mix(fine, big, smoothstep(0.25, 0.75, deep));
        stone = ink(gHue + 0.60 + 0.22 * gem.y + 0.45 * deep) * (0.08 + 1.1 * gem.x * gem.x);
        stone += (0.35 + 1.6 * glint) * pow(gem.x, 14.0);
        stone += ink(gHue + 0.25) * (1.0 - smoothstep(0.02, 0.07, gem.z)) * 0.35;
        if (sawn) stone += ink(gHue + 0.15) * (1.0 - smoothstep(0.003, 0.014, tr.y)) * (0.07 + 0.3 * glint);
        stone *= 0.75 + 0.9 * sndChroma(floor(gem.y * 11.99)) * gDrive;
    }
    if (sawn) {
        float ndv = max(dot(nor, -rd), 0.0);
        // Rays of equal angle, fibres grown out from the heart across the bands.
        float ray = 0.5 + 0.5 * cos(8.0 * tr.w);
        band *= 0.70 + 0.45 * ray;
        col = mix(band, stone, heart);
        float shine = pow(max(dot(reflect(rd, nor), key), 0.0), 30.0);
        col = col * (0.75 + 0.35 * max(dot(nor, key), 0.0)) + shine * 0.25;
        col += ink(gHue + 0.45) * ring(0.35 * (u + 7.0)) * 0.9;
        col *= mix(0.55, 1.0, ndv);
    } else {
        vec3 wall = mix(band, stone, heart) * 0.72;
        wall += ink(gHue + 0.45) * ring(1.7 + 0.9 * u) * 0.35;
        col = wall * mix(0.35, 1.0, smoothstep(0.0, 0.18, near));
        if (solid) {
            float dif = max(dot(nor, key), 0.0);
            float ao = clamp(1.15 - used / max(uSteps, 1.0), 0.15, 1.0) * smoothstep(0.0, 0.7, tr.x);
            float rim = pow(1.0 - clamp(dot(nor, -rd), 0.0, 1.0), 3.0);
            float carve = 0.5 + 0.5 * cos(BS_TAU * 3.0 * tr.x + 12.0 * tr.y);
            vec3 rind = ink(gHue + 0.72 + 0.35 * tr.x + 0.4 * shadeEscape(0.5 + 0.1 * tr.z)) * (0.12 + 0.85 * dif) * (0.45 + 0.7 * carve);
            rind += vec3(1.0, 0.8, 0.5) * pow(max(dot(reflect(rd, nor), key), 0.0), 18.0) * 0.5;
            col = rind * ao + band * rim * 0.6 + ink(gHue + 0.45) * ring(0.2 + 0.5 * length(p)) * 0.4;
        }
    }
    col += ink(gHue + 0.1) * 0.4 * shadeStepGlow(used, uSteps);

    col *= mix(0.65, 1.35, k3) * 1.6;
    col = col / (0.75 + 0.55 * max(col.r, max(col.g, col.b)));
    col = max(mix(vec3(dot(col, vec3(0.30, 0.55, 0.15))), col, 1.4), 0.0);
    col *= 1.0 - 0.10 * dot(uv, uv);
    fragColor = vec4(grade(col), 1.0);
}
