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

// Bulb Classic: the body whose power travels.
//
// FRACTAL: the Mandelbulb z -> z^n + c with n a real number that glides between 2.5 and 9, so its lobes are born, split and
// heal again. Its azimuth is folded once (|z|), which is what lets a power of 4.3 close without a seam. It lies in a sea
// whose rings are the levels of its own potential, with the same coast come round again further out, turned outside in, under
// a sky of rose windows: that power taken on the plane, w -> (w^m + w^-m) / 2, three times.
//
// Music: the bass swells the power, so the lobes crowd; a kick is a ring that starts on the crown, runs down the body, out over
// the sea and up the sky; the mids wring it about its pole; the spectrum lights the sea ring by ring and the ribs of the sky;
// the notes light the beads on the rings; hats run along the gold. In the verse it lies on its side and the power is a slow
// tide. The build rights it and adds a power a bar. The drop goes over the pole and down into the crater where the spirals run.
//
// The knobs: 0 PULSE how hard the music moves it; 1 TEXTURE smooth body to deep engraved crust; 2 FLOW straight and still to
// wrung and stirred; 3 TONE the hues and the light; 4 BUILD the power, few great lobes to many small; 5 SPACE near to far.
// Cost: one field call in one loop (march, sea, slope, shadow), at most 6 rounds of the orbit; the sky is three rounds, once.

#define BC_STEPS 128
#define BC_TAU 6.2831853
#define BC_BOUND 1.42

/** The power now, the turn it gives each round of the orbit, how many rounds. */
float gPow;
float gTurn;
/** How far it is wrung about its pole, radians a unit. */
float gWring;
/** The cosine and sine of how far its pole leans over. */
vec2 gLean;
int gIters;
/** Where in its bars the song is; how hard it plays, 0..1; the drop, 0..1. */
float gBar;
float gDrive;
float gDrop;
/** The ring a kick sends out: where it is on its way, how strong. */
vec2 gRing;
float gHue;
float gChaos;
float gPixel;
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

/** A band read about its own mean: 0 at its usual, toward 1 loud, toward -1 gone. */
float swing(float band) {
    return (band - 1.0) / (band + 1.0);
}

/** The ring at way s: a crest with a soft tail behind it. */
float ring(float s) {
    float x = s - gRing.x;
    return gRing.y * exp(x > 0.0 ? -90.0 * x * x : -9.0 * x * x);
}

/**
 * The body: distance; trap x how near the orbit came to the middle, y to its equator, z to a ball of 0.75, w the escape;
 * mat the logarithm of the potential, which outside the body falls evenly toward it.
 */
BulbHit bulbMap(vec3 p) {
    float lip = 1.0;
    if (gChaos > 0.001) {
        p += gChaos * 0.05 * sin(3.5 * p.yzx + vec3(0.0, 1.7, 3.1) + 0.6 * gBar);
        lip = 1.0 + 0.3 * gChaos;
    }
    // It lies over on its side, and is wrung about its pole: no lobe stands straight over another.
    p.yz = mat2(gLean.x, -gLean.y, gLean.y, gLean.x) * p.yz;
    float a = gWring * p.y;
    p.xz = mat2(cos(a), -sin(a), sin(a), cos(a)) * p.xz;
    lip *= 1.0 + 0.45 * abs(gWring);
    vec3 z = p;
    float dr = 1.0;
    float r = max(length(z), 1.0e-5);
    vec4 trap = vec4(r, 1.0e3, 1.0e3, 0.0);
    float lift = 0.0;
    float left = float(gIters);
    for (int i = 0; i < 8; i++) {
        if (i >= gIters) break;
        if (r > 3.0) {
            left = float(i);
            break;
        }
        float rn = pow(r, gPow - 1.0);
        dr = gPow * rn * dr + 1.0;
        float th = acos(clamp(z.y / r, -1.0, 1.0)) * gPow;
        float ph = atan(abs(z.z), z.x + 1.0e-7) * gPow + gTurn;
        float s = sin(th);
        z = rn * r * vec3(s * cos(ph), cos(th), s * sin(ph)) + p;
        r = max(length(z), 1.0e-5);
        trap.x = min(trap.x, r);
        if (i > 0) trap.y = min(trap.y, abs(z.y) + 0.012 * float(i));
        trap.z = min(trap.z, abs(r - 0.75) + 0.6 * abs(z.x));
    }
    float lr = log(max(r, 1.0001));
    trap.w = clamp((left + 1.0 - log(max(lr, 0.01)) / log(gPow)) / float(gIters + 1), 0.0, 1.0);
    return BulbHit(0.5 * lr * r / dr / lip, trap, log(max(lr, 1.0e-4)) - left * log(gPow));
}

//#include lib_bulb_field

/**
 * The sky along d (up is +y): the plane laid on the ball, and on it w -> (w^m + w^-m) / 2 three times, m the body's power
 * halved: a rose window with as many petals as the body has lobes. soft is how far apart two neighbouring rays are.
 */
vec3 sky(vec3 d, float soft) {
    d = growBackdrop(d, 0.25);
    d = normalize(d + 0.10 * sin(3.1 * d.yzx + vec3(0.35, 0.27, 0.31) * gBar + vec3(0.0, 1.3, 2.9)));
    // Up the sky the radius swings to and fro across the unit circle, where the roses are.
    float el = 0.62 * sin(3.4 * asin(clamp(d.y, -1.0, 1.0)) + 0.35 + 0.05 * gBar);
    float across = max(length(d.xz), 0.05);
    vec2 w = d.xz / across * exp(el);
    float dw = 2.2 * soft * exp(el) / across;
    float m = 0.5 * gPow;
    float keep = 1.0;
    float way = ring(3.4 + 1.6 * abs(d.y));
    float lace = 0.0;
    vec2 trap = vec2(1.0e3);
    float hue = 0.0;
    for (int i = 0; i < 3; i++) {
        float r = max(length(w), 1.0e-4);
        float l = log(r);
        float a = atan(abs(w.y), w.x);
        float px = dw / r;
        float line = min(abs(l), abs(sin(a)));
        line = 1.0 - smoothstep(0.006 + 0.7 * px, 0.022 + 1.8 * px, line);
        lace = max(lace, line * keep / (1.0 + 40.0 * px * px));
        trap = min(trap, vec2(abs(l) + 0.12 * float(i), length(w - vec2(1.0, 0.0)) * 0.6 + 0.1 * float(i)));
        hue += (0.5 - 0.5 * cos(a * 2.0)) * keep * 0.35 / (1.0 + 90.0 * px * px);
        keep *= 0.75;
        float lm = clamp(m * l, -4.0, 4.0);
        a = a * m + 0.16 * gBar;
        dw *= m * cosh(lm) / r * 0.8;
        w = vec2(cosh(lm) * cos(a), sinh(lm) * sin(a)) * (0.92 + 0.10 * uBackLayer);
    }
    float glow = exp(-3.2 * trap.x);
    vec3 col = ink(gHue + 0.52 + 0.5 * hue + 0.2 * trap.x) * (0.24 + 0.50 * glow * glow);
    col = mix(col, ink(gHue + 0.30 + 0.4 * trap.y) * 0.55, exp(-7.0 * trap.y * trap.y) * 0.7);
    // Rose windows between the ribs: petals within petals, as far as the eye can tell them apart.
    float pane = 0.5 + 0.5 * cos(BC_TAU * (5.0 * trap.x + 3.0 * hue) - 0.8 * gBar);
    col *= mix(1.0, 0.45 + 0.95 * pane, 1.0 / (1.0 + 30.0 * dw * dw));
    col += ink(gHue + 0.10 + 0.3 * hue) * lace * (0.35 + 0.6 * sndSpectrum(0.15 + 0.7 * fract(hue)) * gDrive);
    return col + ink(gHue + 0.12) * way * 0.35;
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
    float step1 = SND_BAR_COUNT + smoothstep(0.0, 0.7, phase);
    gDrive = clamp(1.4 * SND_DRIVE * uSoundDrive, 0.0, 1.0) * clamp(uIntensity, 0.0, 2.0);
    gDrop = SND_IN_DROP;
    float climb = SND_CLIMB;
    float push = 2.0 * k0 * gDrive;
    gHue = 0.045 * step1 + 0.25 * SND_SECTION_GLIDE + 0.10 * gDrop + 0.6 * (k3 - 0.5) + uColorShift;
    gChaos = 1.2 * uTurbulence + 0.8 * uWarp + 3.2 * max(k2 - 0.5, 0.0);
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0;
        // Enamels round the wheel, deep ones, its greens leaning to turquoise and its yellows to saffron.
        vec3 own = pow(0.5 + 0.5 * cos(BC_TAU * (t + 0.05 * sin(BC_TAU * t) + vec3(0.0, 0.37, 0.64))), vec3(1.5, 1.7, 1.3));
        own.b += 0.35 * own.g * (1.0 - own.r);
        own.g *= 0.85;
        gRamp[i] = mix(own, pal(t), 0.25);
    }

    // The power: a slow tide in the verse, a step a bar up the build, high on the drop and easing down through it.
    float tide = 4.4 + 1.5 * sin(0.62 * step1 + 0.6) + 0.5 * sin(0.23 * gBar);
    float n = mix(tide, 2.7 + 1.05 * climb, SND_IN_BUILD);
    n = mix(n, 7.4 + 0.9 * cos(0.5 * step1), gDrop);
    n += 0.75 * push * swing(SND_BASS_ATT) + 5.0 * (k4 - 0.5);
    gPow = clamp(n, 2.4, 10.0);
    gTurn = 0.6 * sin(0.17 * gBar) + 0.8 * gDrop;
    gWring = 2.2 * k2 * (0.75 * cos(0.45 * step1) + 0.45 * (1.0 - gDrop)) + 1.2 * clamp(uTwist, -1.0, 1.0) + 0.3 * push * swing(SND_MID_ATT);
    // On its side in the verse; the build rights it, a bar at a time.
    float lean = mix(1.05 + 0.35 * sin(0.7 * step1), 0.95 * exp(-0.45 * climb), SND_IN_BUILD) * (1.0 - gDrop) + 0.16 * gDrop * sin(0.8 * step1);
    gLean = vec2(cos(lean), sin(lean));
    gIters = clamp(int(2.0 + 4.4 * k1 + 2.0 * uMorph + 0.3), 2, 8);
    if (uSteps < 80.0) gIters = max(gIters - 1, 2);
    float beat = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    gRing = vec2(4.6 * beat, push * smoothstep(0.02, 0.6, SND_KICK_ENV) * (1.0 - smoothstep(0.75, 1.0, beat)));
    gPixel = 2.0 / (uCamFocal * uResolution.y);

    // The eye: round it low over the sea, near and far by turns, up a stage a bar, and on the drop over the pole and down.
    float yaw = 0.75 * step1 + 0.4 * sin(0.37 * gBar);
    float up = 0.26 + 0.20 * sin(1.1 * step1 + 1.2);
    up = mix(up, 0.12 + 0.17 * climb, SND_IN_BUILD);
    up = mix(up, 1.34 + 0.14 * sin(0.9 * step1), gDrop);
    float away = mix(1.95 + 0.40 * sin(1.7 * step1 + 1.0), 1.95 + 0.17 * climb, SND_IN_BUILD);
    away = mix(away, 1.52 + 0.22 * sin(0.8 * step1), gDrop) * mix(0.72, 1.45, k5) / pow(clamp(uSceneView.x, 0.45, 1.0), 0.7);
    away *= 1.0 - 0.3 * uCamDolly;
    vec2 aside = vec2(0.34 * sin(0.8 * step1 + 0.5), 0.10 * cos(0.6 * step1)) * (1.0 - 0.8 * gDrop) * (1.0 - 0.5 * SND_IN_BUILD);
    float bank = 0.16 * sin(0.7 * step1) + 0.5 * gDrop * sin(0.4 * gBar);
    vec2 cu = vec2(cos(up), sin(up));
    vec2 cy = vec2(cos(yaw), sin(yaw));
    vec3 fwd = vec3(-cu.x * cy.x, -cu.y, -cu.x * cy.y);
    vec3 right = vec3(-cy.y, 0.0, cy.x);
    mat3 frame = mat3(right, cross(fwd, right), fwd);
    vec3 ro = -fwd * away + vec3(0.0, 0.06, 0.0);
    vec2 eye = mat2(cos(bank), -sin(bank), sin(bank), cos(bank)) * uv + aside;
    vec3 rd = normalize(frame * (uCamBasis * vec3(eye, uCamFocal)));
    growSetup(ro, 1.5 * away, true);

    float sea = -0.42;
    float tSea = rd.y < -0.002 ? (sea - ro.y) / rd.y : 1.0e3;
    vec2 tb = bulbBound(ro, rd, vec3(0.0), BC_BOUND + growSlack(BC_BOUND, 1.0, 0.2));
    bool wet = tSea < 60.0;
    vec3 key = normalize(vec3(0.55 * cy.x + 0.7 * cy.y, 0.75, 0.55 * cy.y - 0.7 * cy.x));

    // One loop, one field: the way in, the sea's own reading, four taps for the slope, the way to the light.
    int mode = tb.y > 0.0 ? 0 : (wet ? 1 : 9);
    float t = max(tb.x, 0.02);
    float far = min(tb.y, tSea);
    float used = 0.0;
    float eps = 1.0e-3;
    float near = 1.0e3;
    vec3 p = vec3(0.0);
    vec3 nor = vec3(0.0);
    BulbHit hit = BulbHit(1.0, vec4(1.0), 0.0);
    float shade = 1.0;
    float ts = 0.02;
    int shadows = shadeShadowCount();
    float fold = 1.0;
    bool solid = false;
    bool water = false;
    for (int i = 0; i < BC_STEPS + 26; i++) {
        if (mode > 6) break;
        vec3 q;
        vec3 tap = vec3(0.0);
        if (mode == 0) {
            q = ro + rd * t;
        } else if (mode == 1) {
            q = ro + rd * tSea;
            p = q;
            // The sea is oil: the place it reads itself from is stirred.
            float r0 = max(length(q.xz), 0.05);
            float turn = (0.25 * sin(1.3 * log(r0) * 3.0 - 0.45 * gBar) + 0.3 * smoothstep(1.4, 5.0, r0) * sin(0.31 * gBar)) * 3.2 * k2 * k2;
            q.xz = mat2(cos(turn), -sin(turn), sin(turn), cos(turn)) * q.xz;
            q.xz *= 1.0 + 0.05 * sin(3.0 * log(r0) + 4.0 * atan(q.z, q.x) + 0.6 * gBar) * smoothstep(0.9, 1.6, r0);
            // Beyond the open water the same coast comes round again, larger, turned outside in: and again beyond that.
            float l = log(length(q.xz) / 1.62) / 1.35;
            float c = abs(l + 1.0 - 2.0 * floor(0.5 * (l + 1.0) + 0.5));
            float lf = (c - 1.0) * 1.35;
            fold = exp(l * 1.35 - lf);
            q.xz /= fold;
        } else if (mode < 6) {
            int j = mode - 2;
            tap = vec3(j == 0 || j == 3 ? 1.0 : -1.0, j == 1 || j == 3 ? 1.0 : -1.0, j == 2 || j == 3 ? 1.0 : -1.0);
            q = p + tap * eps;
        } else {
            q = p + nor * max(0.006, 3.0 * eps) + key * ts;
        }
        BulbHit h = bulbField(q);
        if (mode == 0) {
            eps = 0.8 * gPixel * t + 0.0004;
            near = min(near, h.d / t);
            if (h.d < eps) {
                solid = true;
                hit = h;
                p = q;
                mode = 2;
                continue;
            }
            used += 1.0;
            t += max(0.92 * h.d, 0.5 * eps);
            if (t > far || used >= uSteps) mode = wet ? 1 : 9;
        } else if (mode == 1) {
            hit = h;
            water = true;
            mode = 9;
        } else if (mode < 6) {
            nor += tap * h.d;
            mode++;
            if (mode == 6) {
                nor = normalize(nor);
                if (shadows == 0) mode = 9;
            }
        } else {
            shade = shadePenumbra(shade, h.d, ts);
            ts += shadeShadowStep(0.9 * h.d, 1.6);
            shadows--;
            if (shadows <= 0 || ts > 1.6 || shade < 0.01) mode = 9;
        }
    }

    float glint = clamp(SND_HAT_ENV, 0.0, 1.0) * push;
    float rho = length(p.xz);
    vec3 look = rd;
    if (solid) look = reflect(rd, nor);
    else if (water) {
        float s = ring(1.35 + 0.55 * (rho - 0.8));
        vec2 dir = p.xz / max(rho, 1.0e-3);
        look = reflect(rd, normalize(vec3(dir * (0.10 * exp(-0.35 * tSea) * sin(9.0 * rho - 2.5 * gBar) + 0.4 * s), 1.0).xzy));
        look.y = abs(look.y);
    }
    vec3 back = sky(look, solid ? 0.02 : gPixel);
    vec3 col = back;
    if (solid) {
        vec4 tr = hit.trap;
        float esc = shadeEscape(tr.w);
        float way = atan(rho, p.y + 0.35) * 0.62;
        float wave = ring(way);
        float ao = smoothstep(0.08, 0.85, tr.x) * clamp(1.15 - 0.9 * used / max(uSteps, 1.0), 0.2, 1.0);
        float dif = max(dot(nor, key), 0.0) * shadeLight(shade, 0.9);
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        float tone = gHue + 0.95 * tr.x + 0.5 * esc + 0.10 * nor.y - 0.42 * way;
        vec3 enamel = ink(tone);
        // A gem wherever the orbit came close to the bead on its way; its own hue and a wet light.
        float gem = 1.0 - smoothstep(0.10, 0.17, tr.z);
        enamel = mix(enamel, ink(tone + 0.42), gem);
        // Engraved between the colours: fine bands along the levels of the orbit, deeper as Texture grows.
        float cut = 0.5 + 0.5 * cos(46.0 * tr.x + 18.0 * tr.w);
        enamel *= 1.0 - 0.95 * smoothstep(0.1, 1.0, k1) * cut * cut / (1.0 + 3.0e5 * eps * eps);
        float gold = 1.0 - smoothstep(0.012, 0.030, tr.y);
        gold *= mix(0.3, 1.2, k1);
        col = enamel * (0.10 + 0.95 * dif + 0.30 * (0.5 + 0.5 * nor.y));
        col += back * (0.25 + 1.3 * gem + 1.2 * rim) * 0.8;
        col += vec3(1.0, 0.93, 0.8) * pow(max(dot(reflect(rd, nor), key), 0.0), 40.0) * (0.25 + 0.9 * gem) * shade;
        col = mix(col, vec3(1.0, 0.72, 0.34) * (0.25 + 0.9 * dif + 1.5 * glint), clamp(gold, 0.0, 1.0) * 0.85);
        col *= mix(ink(tone + 0.5) * 0.12, vec3(1.0), ao);
        col += ink(tone + 0.3) * wave * 0.9;
        col += ink(gHue + 0.1) * rim * 0.25;
    } else if (water) {
        float u = hit.mat;
        float s = ring(1.35 + 0.55 * (rho - 0.8));
        // How wide a pixel is down there, in the units the sea was read in.
        float width = gPixel * tSea / max(-rd.y, 0.05) / fold;
        float freq = mix(1.6, 4.4, k1);
        float x = u * freq + 0.25 * gBar;
        float px = freq * width * 1.6 / max(rho / fold - 0.75, 0.08);
        float seen = 1.0 / (1.0 + 4.0 * px * px);
        float f = fract(x);
        float id = floor(x);
        float edge = 1.0 - smoothstep(0.02 + px, 0.05 + 2.0 * px, min(f, 1.0 - f));
        float inner = 1.0 - smoothstep(0.02 + px, 0.04 + 2.0 * px, abs(f - 0.62));
        float play = sndSpectrum(0.08 + 0.8 * fract(0.137 * id)) * gDrive;
        vec3 oil = ink(gHue + 0.5 + 0.11 * id + 0.18 * f + 0.4 * shadeEscape(hit.trap.w)) * (0.08 + 0.40 * f * f + 0.6 * play);
        oil += ink(gHue + 0.08 + 0.05 * id) * (edge * 0.9 + inner * 0.35) * (0.5 + 1.2 * play + glint);
        // Beads threaded on every other ring, drifting round, one ring against the next; the notes light them.
        float many = 60.0;
        float side = 1.0 - 2.0 * mod(id, 2.0);
        float cell = atan(p.z, p.x) * many / BC_TAU + side * 0.6 * gBar + 0.37 * id;
        vec2 bead = vec2((fract(cell) - 0.5) * BC_TAU / many * rho / fold, (f - 0.33) / freq * max(rho / fold - 0.62, 0.1) * 0.8);
        float size = 0.013 + 0.030 * play * smoothstep(0.7, 1.6, rho / fold);
        float dot1 = 1.0 - smoothstep(size - width, size + width, length(bead));
        float note = sndChroma(floor(mod(floor(cell), 12.0)));
        oil = mix(oil, ink(gHue + 0.95 + 0.07 * id) * (0.35 + 1.1 * note * gDrive) + 0.3 * smoothstep(size, 0.0, length(bead + 0.25 * size)), dot1 * smoothstep(0.62, 0.95, rho / fold));
        oil = mix(ink(gHue + 0.5 + 0.1 * u) * 0.3, oil, seen);
        // Land: a pavement of the orbit's own traps, leaded in gold.
        float land = smoothstep(-0.2, -0.9 , u + 2.2);
        vec4 tr = hit.trap;
        vec3 stone = ink(gHue + 0.15 + 1.1 * tr.x) * (0.12 + 0.6 * smoothstep(0.0, 0.5, tr.x) * (0.5 + 0.5 * cos(24.0 * tr.x)));
        stone += vec3(1.0, 0.70, 0.32) * (1.0 - smoothstep(0.010 + width, 0.030 + 2.0 * width, tr.y)) * (0.5 + glint);
        stone = mix(stone, ink(gHue + 0.72) * 0.9, 1.0 - smoothstep(0.08, 0.14 + width, tr.z));
        oil = mix(oil, stone, land);
        float fres = 0.10 + 0.80 * pow(1.0 - clamp(-rd.y, 0.0, 1.0), 4.0) * (1.0 - 0.6 * land);
        col = mix(oil, back * 1.2, fres);
        col *= mix(0.35, 1.0, smoothstep(0.65, 1.25, rho));
        col += ink(gHue + 0.15) * s * 0.7;
        col = mix(col, back, smoothstep(4.0, 12.0, tSea));
    }
    col += ink(gHue + 0.08) * exp(-22.0 * max(near, 0.0)) * 0.20 * (solid ? 0.0 : 1.0);
    col += ink(gHue + 0.1) * 0.4 * shadeStepGlow(used, uSteps);

    col *= mix(0.7, 1.35, k3) * 1.15;
    col = col / (0.75 + 0.55 * max(col.r, max(col.g, col.b)));
    col *= 1.0 - 0.18 * dot(uv, uv) * 0.5;
    fragColor = vec4(grade(col), 1.0);
}
