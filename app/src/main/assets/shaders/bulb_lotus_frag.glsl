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

// Bulb Lotus: the calyx that opens from the pole.
//
// FRACTAL: the bulb taken over the Riemann sphere. The ball is laid on the plane from its lower pole, the plane is wound round
// (w -> a w^m), and laid back on the ball: angles keep their shape, so what grows at the pole is petals and not lobes. Three such
// bodies stand one in another. With the point's own share small they are shut cups with a scalloped lip; as it grows, and the
// power falls from 4.6 to 2, they open into stars whose every edge is a frond of smaller stars. m is a real number, with the
// angle folded once, so a petal can be born between two others. The world is the same mathematics: a dome of petals laid on the
// sky by the same projection, rows without end toward the pole, over a pool whose pads lie
// on a spiral lattice; and each calyx wears the same drawing on its skin, rows that come out of the heart and go over the lip.
//
// Music: the bass opens the calyxes; a kick jolts out from the heart along the petals and over the pool; the snare turns calyx
// against calyx; the mids spread the plane, so the petals curl; twelve shares stand round it for the twelve notes; the spectrum
// lights the petals of the dome and the rims of the pads; hats light the fronds.
// The verse breathes, looking down in and up again. The build opens one calyx after another from the inside out. The drop throws
// all three to lace, seen from over the heart.
//
// The knobs: 0 PULSE how hard the music opens it; 1 TEXTURE plain lips to deep fronds and veins; 2 FLOW straight and still to
// swirling petals; 3 TONE the hues and the light; 4 BUILD shut cup to open star; 5 SPACE in the heart to far over the pool.
// Cost: one field call in one loop, three bodies of 5 rounds each behind a ball of its own; dome and pool are drawn, not marched.

#define BL_STEPS 128
#define BL_TAU 6.2831853
#define BL_BOUND 1.95
#define BL_CUPS 3

/** Each calyx: how many times the plane is wound (one more than its petals), how far the plane is spread, how high the constant
    stands, how much of the point itself is added again; its power, its size, its foot, its bound. */
vec4 gWind[BL_CUPS];
vec4 gSize[BL_CUPS];
vec2 gTurn[BL_CUPS];
int gIters;
float gBar;
float gDrive;
float gHue;
float gChaos;
/** How far the petals are swept round as they go out. */
float gSwirl;
float gPixel;
/** The jolt a kick gives: where on its way out, how strong. */
vec2 gJolt;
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

float jolt(float r) {
    float x = r - gJolt.x;
    return gJolt.y * exp(-(x > 0.0 ? 40.0 : 8.0) * x * x);
}

/** The point in a calyx's own space: turned as it is turned, swept as it is swept. */
vec3 inCup(vec3 p, vec4 size, vec2 turn) {
    vec3 q = p - vec3(0.0, size.z, 0.0);
    float a = gSwirl * length(q.xz);
    q.xz = mat2(cos(a), -sin(a), sin(a), cos(a)) * q.xz;
    q.xz = mat2(turn.x, -turn.y, turn.y, turn.x) * q.xz;
    return q / size.y;
}

/** One calyx, k: the nearest so far is best. */
void cup(vec3 p, float k, vec4 wind, vec4 size, vec2 turn, inout BulbHit best) {
    vec3 q = p - vec3(0.0, size.z, 0.0);
    // Nowhere near this one: its ball will do.
    float ball = length(q) - size.w;
    if (ball > 0.25) {
        if (ball < best.d) best.d = ball;
        return;
    }
    q = inCup(p, size, turn);
    vec3 c = q * wind.w + vec3(0.0, wind.z, 0.0);
    vec3 z = q;
    float dr = 1.0;
    float r = max(length(z), 1.0e-5);
    float left = float(gIters);
    vec4 trap = vec4(9.0, 9.0, 0.0, 0.0);
    for (int i = 0; i < 9; i++) {
        if (i >= gIters) break;
        if (r > 4.0) {
            left = float(i);
            break;
        }
        // The ball laid on the plane from its lower pole, wound round, and laid back.
        vec3 u = z / r;
        float w2 = max((1.0 - u.y) / max(1.0 + u.y, 1.0e-4), 1.0e-8), w = sqrt(w2);
        float wm = wind.y * exp2(0.5 * wind.x * log2(w2));
        float a = atan(abs(u.z), u.x + 1.0e-7) * wind.x;
        float back = 1.0 / (1.0 + wm * wm);
        float stretch = wind.x * wm / w * (1.0 + w2) * back;
        float rn = pow(r, size.x - 1.0);
        dr = rn * max(size.x, stretch) * dr + wind.w;
        float wide = 2.0 * wm * back;
        z = rn * r * vec3(wide * cos(a), 2.0 * back - 1.0, wide * sin(a)) + c;
        r = max(length(z), 1.0e-5);
        trap.x = min(trap.x, r);
        trap.y = min(trap.y, abs(z.y));
    }
    float lr = log(max(r, 1.0001));
    float d = 0.5 * lr * r / dr * size.y;
    if (d < best.d) {
        trap.z = dr;
        trap.w = clamp((left + 1.0 - log(max(lr, 0.01)) / log(size.x)) / float(gIters + 1), 0.0, 1.0);
        best = BulbHit(d, trap, k);
    }
}

/** The flower: distance; trap x nearest to the middle, y to the equator, z how fine it is here, w the escape; mat which calyx. */
BulbHit bulbMap(vec3 p) {
    float lip = 1.0;
    if (gChaos > 0.001) {
        p += gChaos * 0.05 * sin(2.9 * p.yzx + vec3(0.0, 1.7, 3.1) + 0.6 * gBar);
        lip = 1.0 + 0.3 * gChaos;
    }
    lip *= 1.0 + 0.55 * abs(gSwirl);
    BulbHit best = BulbHit(1.0e3, vec4(1.0), 0.0);
    cup(p, 0.0, gWind[0], gSize[0], gTurn[0], best);
    cup(p, 1.0, gWind[1], gSize[1], gTurn[1], best);
    cup(p, 2.0, gWind[2], gSize[2], gTurn[2], best);
    best.d /= lip;
    return best;
}

//#include lib_bulb_field

/**
 * The great lotus the world stands in: rows of petals on the ball laid on the plane, so that a petal keeps its shape however
 * small it grows toward the pole. l is the logarithm of the way out from the pole, a the way round, blur a pixel there.
 */
vec3 petals(float l, float a, float blur, float many, float hue) {
    float tall = 1.25 * BL_TAU / many;
    float row0 = l / tall;
    float px = blur / tall;
    vec3 col = ink(hue + 0.30) * 0.10;
    float base = floor(row0);
    float around = a * many / BL_TAU;
    // From the row nearest the pole to the one in front of it, each covering the feet of the last.
    for (int j = 1; j < 4; j++) {
        float row = base + float(j);
        float v = (row - row0) / 2.35;
        float at = around + 0.5 * mod(row, 2.0);
        float who = floor(at);
        float u = at - who - 0.5;
        if (v > 1.0) continue;
        float half1 = 0.60 * pow(max(sin(3.14159 * pow(clamp(v, 0.0, 1.0), 0.72)), 0.0), 0.62);
        float inside = half1 - abs(u);
        float soft = 0.010 + 1.5 * px;
        float in1 = smoothstep(-soft, soft, inside) * smoothstep(0.0, 0.10 + px, v);
        if (in1 <= 0.0) continue;
        float note = sndSpectrum(0.10 + 0.8 * abs(fract(who / many) * 2.0 - 1.0)) * gDrive;
        // Its own colour by its place, darker where it goes under the next; veins that run up from the foot and out to the lip.
        float crisp = 1.0 / (1.0 + 300.0 * px * px);
        float out1 = clamp(abs(u) / max(half1, 0.02), 0.0, 1.0);
        float tone = hue + 0.15 * mod(row, 3.0) + 0.08 * mod(who, 2.0);
        vec3 body = ink(tone + 0.22 * v + 0.12 * out1) * (0.05 + 0.85 * v * v + 0.60 * note * v);
        float x = 6.0 * out1 + 3.0 * (1.0 - v) * out1;
        float vein = 1.0 - smoothstep(0.10 + 5.0 * px, 0.22 + 12.0 * px, abs(fract(x) - 0.5));
        body = mix(body, ink(tone + 0.33) * (0.20 + 0.75 * v), 0.75 * vein * crisp * smoothstep(0.1, 0.4, v));
        // An inner petal drawn within it, a row of beads along the lip, and the lip.
        float within = 0.62 * half1 - abs(u) - 0.10 * v;
        body = mix(body, ink(tone + 0.52) * (0.15 + 0.9 * v), smoothstep(-soft, soft, within) * smoothstep(0.25, 0.32, v));
        body += ink(tone + 0.70) * (1.0 - smoothstep(0.006 + px, 0.018 + 2.0 * px, abs(within))) * smoothstep(0.25, 0.32, v) * 0.7;
        vec2 bead = vec2((fract(14.0 * v) - 0.5) * 0.16, inside - 0.085);
        body = mix(body, ink(tone + 0.62) * (0.8 + 1.2 * note), (1.0 - smoothstep(0.030, 0.042 + 2.0 * px, length(bead))) * crisp * smoothstep(0.2, 0.3, v));
        body += ink(tone + 0.45) * (1.0 - smoothstep(0.012 + px, 0.030 + 2.0 * px, inside)) * (0.55 + 0.9 * note);
        col = mix(col, body, in1);
    }
    return col;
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
    gHue = 0.03 * step1 + 0.25 * SND_SECTION_GLIDE + 0.15 * drop + 0.7 * (k3 - 0.5) + uColorShift;
    gChaos = 1.2 * uTurbulence + 0.8 * uWarp + 1.6 * max(k2 - 0.5, 0.0);
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0;
        // Blush, coral, gold, deep water green, indigo.
        vec3 own = 0.5 + 0.5 * cos(BL_TAU * (t + 0.04 * sin(BL_TAU * t) + vec3(0.02, 0.44, 0.80)));
        own = pow(own, vec3(1.4, 2.2, 1.6)) * vec3(1.15, 0.90, 1.05);
        gRamp[i] = mix(own, pal(t), 0.25);
    }
    float beat = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    gJolt = vec2(2.4 * beat, push * smoothstep(0.02, 0.6, SND_KICK_ENV) * (1.0 - smoothstep(0.75, 1.0, beat)));
    gPixel = 2.0 / (uCamFocal * uResolution.y);

    // How far it is open: a slow breath in the verse, one calyx after another up the build, and all of it, to lace, on the drop.
    float swell = push * swing(SND_BASS_ATT);
    for (int k = 0; k < BL_CUPS; k++) {
        float f = float(k);
        float side = 1.0 - 2.0 * mod(f, 2.0);
        float breath = 0.42 + 0.30 * sin(0.8 * step1 - 0.9 * f + 0.6);
        float up = smoothstep(0.0, 1.0, (climb - 1.1 * (2.0 - f)) / 1.6);
        float open = mix(mix(breath, 0.12 + 0.75 * up, build), 1.0, drop);
        open = clamp(open + 0.20 * swell + 0.9 * (k4 - 0.5) + 0.2 * uMorph, 0.0, 1.15);
        float many = mix(5.6 + 1.2 * sin(0.45 * step1 + f), 7.0 + f, drop) + 0.8 * f * (1.0 - drop);
        gWind[k] = vec4(many, mix(1.4, 3.2, open) * (1.0 + 0.25 * push * swing(SND_MID_ATT)), mix(0.78, 0.36, open), mix(0.30, 0.86, open));
        gSize[k] = vec4(mix(4.6, 2.15, open), (1.0 - 0.27 * f) * mix(1.12, 0.92, drop), 0.10 + 0.17 * f, 0.0);
        gSize[k].w = gSize[k].y * mix(1.25, 1.95, clamp(open, 0.0, 1.0));
        float turn = side * (0.22 * step1 + 0.15 * push * SND_SNARE_ENV) + 1.1 * f + 0.8 * clamp(uTwist, -1.0, 1.0) * f;
        gTurn[k] = vec2(cos(turn), sin(turn));
    }
    gSwirl = k2 * (0.75 * sin(0.45 * step1 + 0.5) + 0.25 * drop + 0.3 * push * swing(SND_MID_ATT)) * 1.3;
    gIters = clamp(int(3.6 + 3.2 * k1 + 2.0 * uMorph), 3, 9);
    if (uSteps < 80.0) gIters = max(gIters - 1, 3);

    // The eye: down into the cup, then low over the water as it opens; on the drop it falls in over the heart.
    float yaw = 0.5 + 0.45 * step1 + 0.3 * sin(0.31 * gBar);
    float high = 0.62 + 0.34 * sin(1.2 * step1 + 0.9);
    high = mix(high, 0.72 - 0.10 * climb, build);
    high = mix(high, 1.12 + 0.22 * sin(0.9 * step1), drop);
    float away = mix(2.55 + 0.5 * sin(1.5 * step1 + 1.2), 2.9 - 0.10 * climb, build);
    away = mix(away, 1.70 + 0.25 * sin(1.1 * step1), drop) * mix(0.62, 1.5, k5) / pow(clamp(uSceneView.x, 0.45, 1.0), 0.6);
    away *= 1.0 - 0.3 * uCamDolly;
    vec2 cu = vec2(cos(high), sin(high));
    vec2 cy = vec2(cos(yaw), sin(yaw));
    vec3 fwd = vec3(-cu.x * cy.x, -cu.y, -cu.x * cy.y);
    vec3 right = vec3(-cy.y, 0.0, cy.x);
    mat3 frame = mat3(right, cross(fwd, right), fwd);
    float bank = 0.20 * sin(0.6 * step1) + 0.35 * drop * sin(0.5 * gBar);
    vec2 eye = mat2(cos(bank), -sin(bank), sin(bank), cos(bank)) * uv + vec2(0.24 * sin(0.9 * step1), 0.0) * (1.0 - drop);
    vec3 ro = -fwd * away + vec3(0.0, 0.12, 0.0);
    vec3 rd = normalize(frame * (uCamBasis * vec3(eye, uCamFocal)));
    growSetup(ro, 1.5 * away, true);

    float pool = -0.62;
    float tPool = rd.y < -0.002 ? (pool - ro.y) / rd.y : 1.0e3;
    vec2 tb = bulbBound(ro, rd, vec3(0.0, 0.1, 0.0), BL_BOUND + growSlack(BL_BOUND, 1.0, 0.2));
    int mode = tb.y > 0.0 ? 0 : 9;
    float t = max(tb.x, 0.15);
    float far = min(tb.y, tPool);
    float used = 0.0;
    float eps = 1.0e-3;
    float near = 1.0e3;
    vec3 p = vec3(0.0);
    vec3 nor = vec3(0.0);
    vec3 light = vec3(0.0);
    BulbHit hit = BulbHit(1.0, vec4(1.0), 0.0);
    bool solid = false;
    for (int i = 0; i < BL_STEPS + 6; i++) {
        if (mode > 5) break;
        int j = mode - 2;
        vec3 tap = vec3(j == 0 || j == 3 ? 1.0 : -1.0, j == 1 || j == 3 ? 1.0 : -1.0, j == 2 || j == 3 ? 1.0 : -1.0);
        vec3 q = mode == 0 ? ro + rd * t : p + tap * eps;
        BulbHit h = bulbField(q);
        if (mode == 0) {
            eps = (0.8 * gPixel * t + 0.0005) * (1.0 + 0.0003 * used * used);
            near = min(near, h.d);
            if (h.d < eps) {
                solid = true;
                hit = h;
                p = q;
                mode = 2;
                continue;
            }
            float s = max(0.85 * h.d, 0.6 * eps);
            if (h.d < 0.20) light += ink(gHue + 0.12 * h.mat + 0.05) * exp(-45.0 * h.d) * min(s, 0.03) * (1.0 + 2.0 * jolt(length(q)));
            used += 1.0;
            t += s;
            if (t > far || used >= uSteps) mode = 9;
        } else {
            nor += tap * h.d;
            mode++;
        }
    }

    float glint = clamp(max(SND_HAT_ENV, 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * push;
    vec3 key = normalize(vec3(0.5 * cy.x + 0.6 * cy.y, 0.9, 0.5 * cy.y - 0.6 * cy.x));
    if (solid) nor = normalize(nor);
    bool wet = !solid && rd.y < -0.002;
    vec3 w = ro + rd * tPool;
    float rho = max(length(w.xz), 1.0e-3);

    // The great petals: met by the ray, or by what the water and the skin of the flower throw back.
    vec3 look = vec3(rd.x, abs(rd.y), rd.z);
    if (wet) {
        float ripple = exp(-0.3 * tPool) * (0.09 * sin(11.0 * rho - 2.2 * gBar) + 0.35 * jolt(0.55 * rho + 0.3));
        look = normalize(vec3(rd.x, abs(rd.y), rd.z) + vec3(w.x / rho, 0.0, w.z / rho) * ripple);
    }
    look = growBackdrop(look, 0.2);
    float many = 20.0;
    vec4 own = hit.mat < 0.5 ? gSize[0] : (hit.mat < 1.5 ? gSize[1] : gSize[2]);
    float skinHue = gHue + 0.42;
    float fine = gPixel;
    if (solid) {
        // The calyxes wear petals of the same drawing, rows that come out of the heart and go over the lip.
        look = inCup(p, own, hit.mat < 0.5 ? gTurn[0] : (hit.mat < 1.5 ? gTurn[1] : gTurn[2]));
        float size = length(look);
        look /= max(size, 1.0e-3);
        many = 14.0 - 2.0 * hit.mat;
        skinHue = gHue + 0.20 * hit.mat + 0.35 * hit.trap.x;
        fine = gPixel * t / (own.y * max(size, 0.1));
    }
    float side1 = max(length(look.xz), 1.0e-3);
    float l = log(side1 / max(1.0 + look.y, 1.0e-3));
    vec3 dome = petals(l - 0.16 * step1 - 0.06 * swell, atan(look.z, look.x) + 0.10 * sin(0.4 * gBar) + 0.25 * k2 * l,
        fine / side1, many, skinHue);
    // Mist where the pool meets the sky.
    if (!solid) dome = mix(dome, ink(gHue + 0.62 + 0.15 * sin(3.0 * look.x + 0.3 * gBar)) * 0.34, 0.7 * exp(-22.0 * abs(rd.y)));
    vec3 col = dome;
    vec3 heartCol = mix(vec3(1.0, 0.74, 0.36), ink(gHue + 0.2), 0.35);
    if (solid) {
        vec4 tr = hit.trap;
        float r = length(p - vec3(0.0, 0.15, 0.0));
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float ao = clamp(1.15 - used / max(uSteps, 1.0), 0.15, 1.0) * mix(0.15, 1.0, smoothstep(0.02, 0.7, tr.x));
        float dif = max(dot(nor, key), 0.0);
        // Thin as petals: the light of the heart comes through them, most where they are far out and fine.
        vec3 toHeart = normalize(vec3(0.0, 0.35, 0.0) - p);
        float through = 0.5 - 0.5 * dot(nor, toHeart);
        float tip = smoothstep(0.35, 1.25, r / own.y);
        float hue = gHue + 0.16 * hit.mat + 0.26 * tip + 0.30 * tr.x + 0.5 * shadeEscape(tr.w) - 0.05;
        vec3 skin = mix(ink(hue), 2.0 * dome, 0.80 - 0.35 * drop);
        float a = atan(p.z, p.x);
        float vein = 0.5 + 0.5 * cos(46.0 * tr.x + 10.0 * tr.y);
        col = skin * (0.05 + 0.85 * dif * dif + 0.75 * through * exp(-0.7 * r)) * mix(1.0, mix(0.75, 0.35, drop) + mix(0.35, 0.90, drop) * vein, clamp(1.5 * k1, 0.0, 1.0));
        col += heartCol * exp(-4.0 * r) * 0.5;
        col += ink(hue + 0.40) * tip * tip * (0.22 + 1.1 * glint) * smoothstep(0.4, 0.9, tr.w);
        // The twelve notes stand round it like hours: the one that sounds lights its share.
        float note = sndChroma(floor((a / BL_TAU + 0.5) * 11.999)) * gDrive;
        col += skin * note * tip * 0.7;
        col += ink(hue + 0.5) * 0.5 * pow(1.0 - ndv, 3.0);
        col += vec3(1.0, 0.95, 0.9) * pow(max(dot(reflect(rd, nor), key), 0.0), 26.0) * 0.4;
        col += ink(hue + 0.25) * jolt(r) * 0.5;
        col *= ao;
    } else if (wet) {
        // The pool: pads on the same spiral lattice as the petals, the sky between them.
        float lp = log(rho);
        many = 13.0;
        float th = atan(w.z, w.x) + 0.35 * lp + 0.06 * gBar;
        vec2 g = vec2(th * many / BL_TAU, lp * many / BL_TAU - 0.10 * step1);
        g = vec2(g.x + 0.5 * mod(floor(g.y), 2.0), g.y);
        vec2 id = floor(g);
        vec2 f = g - id - 0.5;
        float px = gPixel * tPool / max(-rd.y, 0.05) * many / BL_TAU / rho;
        float d = length(f);
        float cut = abs(atan(f.x, f.y + 1.0e-5));
        float pad = smoothstep(0.42 + px, 0.40 - px, d) * smoothstep(0.10, 0.20, cut + 0.25 * step(d, 0.03)) * smoothstep(0.55, 0.9, rho);
        float rib = 0.5 + 0.5 * cos(11.0 * cut);
        vec3 leaf = ink(gHue + 0.50 + 0.07 * mod(id.y, 3.0) + 0.2 * d) * (0.12 + 0.55 * d + 0.55 * rib * rib * rib * d);
        leaf += ink(gHue + 0.05) * smoothstep(0.028 + px, 0.0, abs(d - 0.39)) * (0.4 + 1.3 * sndSpectrum(0.05 + 0.08 * mod(id.x, 10.0)) * gDrive);
        float fres = 0.35 + 0.65 * pow(1.0 - clamp(-rd.y, 0.0, 1.0), 3.0);
        vec3 deep = dome.brg * 0.65 + ink(gHue + 0.62) * 0.05;
        col = deep * (0.5 + 0.5 * fres);
        col = mix(col, leaf, pad / (1.0 + 30.0 * px * px));
        col += heartCol * exp(-2.2 * rho) * 0.5 + ink(gHue + 0.15) * jolt(0.55 * rho + 0.3) * 0.4;
        col *= mix(0.4, 1.0, smoothstep(0.0, 0.35, near));
        col = mix(col, deep, smoothstep(5.0, 16.0, tPool));
    }
    col += light * 1.0;
    col += ink(gHue + 0.1) * 0.4 * shadeStepGlow(used, uSteps);

    col *= mix(0.6, 1.4, k3) * 1.05;
    col = col / (0.75 + 0.55 * max(col.r, max(col.g, col.b)));
    col = max(mix(vec3(dot(col, vec3(0.30, 0.55, 0.15))), col, 1.12 + 0.25 * drop), 0.0);
    col *= 1.0 - 0.10 * dot(uv, uv);
    fragColor = vec4(grade(col), 1.0);
}
