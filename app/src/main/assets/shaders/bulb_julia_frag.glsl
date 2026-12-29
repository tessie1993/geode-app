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

// Bulb Julia: the constant that walks along the edge.
//
// FRACTAL: the Julia body of the bulb of power eight, z -> z^8 + c on the ball. The eighth power is three squarings, each written
// without an angle, so a round is cheap. Its constant c walks out across the edge of the Mandelbulb: well inside, the body is a
// whole ball of florets; near the edge it opens to filigree, a cage of beads and strands; past it there are only islands. The
// inlay is the orbit itself: where a floret's point lands after one round, and after two, says which cell of enamel it is and
// where the wires run. The sky is the same walk on the plane, w -> w^8 + c, drawn as a map in contour lines with the path of the
// constant on it, a bead at every bar. Seven pearls are the orbit of one drifting point, each the square of the last.
//
// Music: the bass pushes the constant outward across the edge, so the florets open and close; a kick is a charge that runs out
// through it from the middle, swelling and lighting the pieces it passes; the snare jerks the turn each round makes, the mids lean
// on it; the notes light the cells of the inlay and the pearls; the pitch lights a level of the body; hats run along the wires.
// The verse sways the whole ball from one floret pattern to another. The build opens it a bar at a time, floret from floret, down
// to the light in its middle. The drop scatters it, and a second cloud of islands closes round the eye, so it flies between them.
//
// The knobs: 0 PULSE how hard the music moves it; 1 TEXTURE thick smooth florets to the finest beadwork; 2 FLOW still to billowing;
// 3 TONE the hues and the light; 4 BUILD where on the edge it walks, whole to broken; 5 SPACE in among it to far off.
// Cost: one field call in one loop, no angle and no power in it; the sky is 9 rounds on the plane, once.

#define BJ_STEPS 120
#define BJ_TAU 6.2831853
#define BJ_BOUND 1.40
#define BJ_PEARLS 7

/** The constant, and the cosine and sine each round turns by. */
vec3 gC;
vec2 gSpin;
/** The plane's constant. */
vec2 gEdge;
int gIters;
/** How many times larger the outer cloud is than the body it copies; over 8 there is none. */
float gShell;
/** How far out the middle is kept empty. */
float gHollow;
/** How thick the pieces are; the charge running out through it: where, how strong. */
float gThick;
vec3 gEye;
vec2 gCharge;
float gBar;
float gDrive;
float gHue;
float gChaos;
float gPixel;
vec3 gRamp[12];
vec4 gPearl[BJ_PEARLS];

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

float charge(float r) {
    float x = r - gCharge.x;
    return gCharge.y * exp(-(x > 0.0 ? 60.0 : 10.0) * x * x);
}

/** The point squared as a ball is: both its angles doubled, written without an angle. */
vec3 square(vec3 z) {
    float rho = max(length(z.xz), 1.0e-6);
    return vec3(2.0 * z.y * (z.x * z.x - z.z * z.z) / rho, z.y * z.y - rho * rho, 4.0 * z.x * z.y * z.z / rho);
}

/** One round: the eighth power, turned, and the constant added; dr grows by what the round stretches, slack is how much more it may. */
vec3 turnRound(vec3 z, float r, inout float dr, inout float slack) {
    float r2 = r * r;
    float r7 = r2 * r2 * r2 * r;
    vec3 w = square(square(square(z)));
    // Near the pole the turn about it stretches more than the power does.
    float pinch = length(w.xz) / max(length(z.xz) * r7, 1.0e-6);
    dr *= 8.0 * r7;
    slack = max(slack, sqrt(max(pinch, 1.0)));
    w.xz = vec2(gSpin.x * w.x - gSpin.y * w.z, gSpin.y * w.x + gSpin.x * w.z);
    return w + gC;
}

/** World to the body's own space: xyz the point, w how far a step there may go in the world for one here. */
vec4 place(vec3 p) {
    float lip = 1.0;
    // Room for the eye: what would lie right against it is pushed out, as by a bubble round it.
    vec3 v = p - gEye;
    float near = dot(v, v) * 5.0;
    if (near < 5.0) {
        p = gEye + v * (1.0 - 0.88 * exp(-near));
        lip = 1.4;
    }
    if (gChaos > 0.001) {
        p += gChaos * 0.06 * sin(3.1 * p.yzx + vec3(0.0, 1.7, 3.1) + 0.7 * gBar);
        lip *= 1.0 + 0.35 * gChaos;
    }
    if (abs(uTwist) > 0.001) {
        float a = 1.2 * clamp(uTwist, -1.0, 1.0) * p.y;
        p.xz = mat2(cos(a), -sin(a), sin(a), cos(a)) * p.xz;
        lip *= 1.0 + 1.5 * abs(uTwist);
    }
    if (gShell < 8.0 && dot(p, p) > 0.40 * gShell * gShell) return vec4(p.yzx / gShell, gShell / lip);
    return vec4(p, 1.0 / lip);
}

/** The body: distance; trap x nearest to the middle, y to the equator, z to the pole, w the escape; mat how fine it is here. */
BulbHit bulbMap(vec3 p) {
    vec4 at = place(p);
    vec3 z = at.xyz;
    float r0 = length(z);
    float dr = 1.0;
    float r = max(r0, 1.0e-5);
    vec4 trap = vec4(10.0);
    float slack = 1.0;
    float left = float(gIters);
    for (int i = 0; i < 6; i++) {
        if (i >= gIters) break;
        if (r > 2.2) {
            left = float(i);
            break;
        }
        z = turnRound(z, r, dr, slack);
        r = max(length(z), 1.0e-5);
        trap.x = min(trap.x, r);
        trap.y = min(trap.y, abs(z.y));
        trap.z = min(trap.z, length(z.xz));
    }
    float lr = log(max(r, 1.0001));
    trap.w = clamp((left + 1.0 - log2(max(lr, 0.01)) / 3.0) / float(gIters + 1), 0.0, 1.0);
    float d = 0.5 * lr * r / dr - gThick * (1.0 + 1.5 * charge(r0)) - 0.012 * charge(r0);
    d /= min(slack, 1.25);
    // Within it the estimate reaches too far across the hollows, so a step there is kept short.
    d = min(d, max(r0 - 1.25, 0.0) + 0.12);
    // The middle is kept hollow, for the light that hangs there.
    d = max(d, gHollow - r0);
    // Between the body and the cloud round it a step stops short of the other one.
    if (gShell < 8.0) d = min(d, at.w > 1.01 ? r0 - 1.32 / gShell : 0.74 * gShell - r0);
    return BulbHit(d * at.w, trap, dr / at.w);
}

//#include lib_bulb_field

/** Where the constant stands on the plane at bar b. */
vec2 pathAt(float b) {
    float a = 0.42 * b + 0.9;
    return (0.92 + 0.20 * sin(1.3 * b)) * vec2(cos(a), sin(a));
}

/** The far sky along d: the plane's own Julia set under the same walk, as a map in contour lines, and the path across it. */
vec3 sky(vec3 d, float soft) {
    d = growBackdrop(d, 0.25);
    vec2 at = d.xy / (1.05 + d.z) * 3.3;
    at += vec2(0.55 * cos(0.17 * gBar), 0.45 * sin(0.21 * gBar)) + 0.05 * sin(2.7 * at.yx + vec2(0.31, 0.23) * gBar);
    vec2 w = at;
    float steep = 0.0;
    float lobes = 0.0;
    float n = 0.0;
    float r2 = dot(w, w);
    vec2 first = w;
    for (int i = 0; i < 9; i++) {
        if (r2 > 9.0) break;
        steep += (i == 0 ? 0.12 : 1.0) * log(r2 + 0.35);
        w = vec2(w.x * w.x - w.y * w.y, 2.0 * w.x * w.y);
        w = vec2(w.x * w.x - w.y * w.y, 2.0 * w.x * w.y);
        w = vec2(w.x * w.x - w.y * w.y, 2.0 * w.x * w.y);
        // Every place that lands near nothing opens as a flower of eight, not as rings.
        if (i < 3) lobes += w.x / max(length(w), 1.0e-9) * smoothstep(0.02, 0.5, r2);
        w += gEdge;
        r2 = dot(w, w);
        if (i == 0) first = w;
        n += 1.0;
    }
    bool out1 = n < 8.5;
    first -= gEdge;
    float petal = first.x / max(length(first), 1.0e-9);
    // Outside the set its levels, eight times closer each; inside, how hard the orbit is drawn in.
    float level = out1 ? 5.0 * (n - log2(max(log2(r2), 0.02)) / 3.0) + 0.35 * petal : 1.3 * steep + 1.3 * lobes + 1.2 * at.x - 0.25 * gBar;
    float wide = max(fwidth(level), 1.0e-4);
    float x = fract(level);
    float id = floor(level);
    float edge = min(x, 1.0 - x) / wide;
    float clear = 1.0 - smoothstep(0.25, 0.7, wide);
    float tone = gHue + (out1 ? 0.50 : 0.12) + 0.13 * id;
    vec3 fill = mix(ink(gHue + 0.55 + 0.1 * n) * 0.24, ink(tone) * (0.10 + 0.30 * x), clear);
    // A second, finer line inside every band, as on a chart.
    float fine = abs(x - 0.5) / wide;
    fill += ink(tone + 0.2) * 0.30 * clear * (1.0 - smoothstep(0.5, 1.4, fine));
    fill = mix(fill, ink(tone + 0.45) * (0.75 + 0.8 * gDrive * sndSpectrum(0.1 + 0.8 * fract(0.13 * id))), clear * (1.0 - smoothstep(0.9, 2.0, edge)));
    // The path the constant has come by, a bead at every bar.
    vec2 last = pathAt(SND_BAR_COUNT - 5.0);
    float line = 1.0e3;
    float bead = 1.0e3;
    for (int i = 0; i < 14; i++) {
        vec2 next = pathAt(SND_BAR_COUNT - 4.5 + 0.5 * float(i));
        vec2 ab = next - last;
        line = min(line, length(at - last - ab * clamp(dot(at - last, ab) / max(dot(ab, ab), 1.0e-6), 0.0, 1.0)));
        if (i % 2 == 1) bead = min(bead, length(at - next));
        last = next;
    }
    float px = 3.3 * soft;
    fill = mix(fill, ink(gHue + 0.3) * 1.1, 1.0 - smoothstep(0.009, 0.009 + 2.0 * px, line));
    fill = mix(fill, ink(gHue + 0.8) * 1.1, 1.0 - smoothstep(0.035, 0.035 + 2.0 * px, bead));
    float here = length(at - gEdge);
    fill += ink(gHue + 0.3) * (0.004 / (here * here + 0.004)) * (0.5 + charge(0.5));
    return fill;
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
    float step1 = SND_BAR_COUNT + smoothstep(0.0, 0.8, phase);
    gDrive = clamp(1.4 * SND_DRIVE * uSoundDrive, 0.0, 1.0) * clamp(uIntensity, 0.0, 2.0);
    float drop = SND_IN_DROP;
    float build = SND_IN_BUILD;
    float climb = SND_CLIMB;
    float push = 2.0 * k0 * gDrive;
    gHue = 0.035 * step1 + 0.30 * SND_SECTION_GLIDE + 0.16 * drop + 0.7 * (k3 - 0.5) + uColorShift;
    gChaos = 1.2 * uTurbulence + 0.8 * uWarp + 2.4 * max(k2 - 0.5, 0.0);
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0;
        // Enamel: rose, amber, sea green, violet.
        vec3 own = 0.5 + 0.5 * cos(BJ_TAU * (t * vec3(1.0, 1.0, 1.0) + vec3(0.08, 0.50, 0.72)));
        own = mix(own * own, vec3(dot(own, vec3(0.33))), 0.06) * vec3(1.15, 0.95, 1.20);
        gRamp[i] = mix(own, pal(t), 0.25);
    }

    // The walk of the constant out across the edge: a whole ball of florets in the verse, swaying from one pattern to another;
    // the build opens it a bar at a time; the drop leaves the edge behind and there are islands.
    float reach = 0.70 + 0.09 * sin(1.1 * step1 + 0.6);
    reach = mix(reach, 0.85 + 0.045 * climb, build);
    reach = mix(reach, 1.32 + 0.05 * sin(1.1 * step1), drop);
    reach *= 1.0 + 0.10 * push * swing(SND_BASS_ATT);
    reach += 0.45 * (k4 - 0.5) + 0.12 * uMorph;
    float lean = 1.28 + 0.34 * sin(0.8 * step1 + 0.4) * (1.0 - 0.5 * build);
    lean = mix(lean, 0.98 + 0.10 * sin(0.8 * step1), drop);
    float round1 = 0.6 + 0.13 * step1;
    gC = reach * vec3(sin(lean) * cos(round1), cos(lean), sin(lean) * sin(round1));
    float spin = 0.5 * sin(0.27 * gBar) + 0.35 * push * swing(SND_MID_ATT) * k2 * 2.0 + 0.25 * push * SND_SNARE_ENV;
    gSpin = vec2(cos(spin), sin(spin));
    gEdge = pathAt(gBar) * reach / 0.92;
    gIters = clamp(int(3.6 + 2.0 * k1 + uMorph + 0.5), 4, 6);
    if (uSteps < 80.0) gIters = max(gIters - 1, 3);
    gHollow = 0.64 + 0.17 * max(build, drop);
    gShell = drop > 0.02 ? mix(8.0, 2.7, smoothstep(0.0, 1.0, drop)) : 9.0;
    gThick = mix(0.016, 0.001, sqrt(k1));
    float beat = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    gCharge = vec2(2.0 * beat, push * smoothstep(0.02, 0.6, SND_KICK_ENV) * (1.0 - smoothstep(0.75, 1.0, beat)));
    gPixel = 2.0 / (uCamFocal * uResolution.y);

    // The eye goes round the whole of it; the build draws it in as it opens; the drop leaves it between the two clouds.
    float yaw = 0.9 + 0.50 * step1 + 0.3 * sin(0.41 * gBar);
    float up = 0.75 + 0.35 * sin(0.8 * step1 + 0.3);
    up = mix(up, 0.95 - 0.16 * climb, build);
    up = mix(up, 0.35 * cos(0.9 * step1), drop);
    float away = mix(2.75 + 0.35 * sin(1.5 * step1 + 0.4), 2.65 - 0.17 * climb, build);
    away = mix(away, 1.72 + 0.15 * sin(1.2 * step1), drop) * mix(0.72, 1.4, k5) / pow(clamp(uSceneView.x, 0.45, 1.0), 0.6);
    away *= 1.0 - 0.3 * uCamDolly;
    vec2 cu = vec2(cos(up), sin(up));
    vec2 cy = vec2(cos(yaw), sin(yaw));
    vec3 fwd = vec3(-cu.x * cy.x, -cu.y, -cu.x * cy.y);
    vec3 right = vec3(-cy.y, 0.0, cy.x);
    mat3 frame = mat3(right, cross(fwd, right), fwd);
    float bank = 0.55 + 0.5 * sin(0.55 * step1);
    vec2 eye = mat2(cos(bank), -sin(bank), sin(bank), cos(bank)) * uv + vec2(0.22 * clamp(uSceneView.x, 0.3, 1.0) * sin(0.7 * step1), 0.12 * cos(0.9 * step1));
    vec3 ro = -fwd * away;
    gEye = ro;
    vec3 dir = uCamBasis * vec3(eye, uCamFocal);
    vec3 rd = normalize(frame * dir);
    growSetup(ro, away, true);

    vec3 col = sky(normalize(dir + vec3(0.25 * sin(0.3 * gBar), 0.2 * cos(0.23 * gBar), 0.0)), gPixel);

    // One loop, one field: the way in, then four taps for the slope.
    vec2 tb = bulbBound(ro, rd, vec3(0.0), BJ_BOUND * (gShell < 8.0 ? gShell : 1.0) + growSlack(BJ_BOUND, 1.0, 0.2));
    int mode = tb.y > 0.0 ? 0 : 9;
    float t = max(tb.x, 0.08);
    float used = 0.0;
    float eps = 1.0e-3;
    vec3 p = vec3(0.0);
    vec3 nor = vec3(0.0);
    vec3 light = vec3(0.0);
    BulbHit hit = BulbHit(1.0, vec4(1.0), 0.0);
    bool solid = false;
    for (int i = 0; i < BJ_STEPS + 6; i++) {
        if (mode > 5) break;
        int j = mode - 2;
        vec3 tap = vec3(j == 0 || j == 3 ? 1.0 : -1.0, j == 1 || j == 3 ? 1.0 : -1.0, j == 2 || j == 3 ? 1.0 : -1.0);
        vec3 q = mode == 0 ? ro + rd * t : p + tap * eps;
        BulbHit h = bulbField(q);
        if (mode == 0) {
            eps = (0.9 * gPixel * t + 0.0004) * (1.0 + 0.0004 * used * used);
            if (h.d < eps) {
                solid = true;
                hit = h;
                p = q;
                mode = 2;
                continue;
            }
            float s = max(0.9 * h.d, 0.7 * eps);
            // The air round the florets glows with what it nearly touched.
            float r = length(q);
            light += ink(gHue + 0.10 + 0.5 * h.trap.z + 0.25 * r) * exp(-60.0 * h.d) * min(s, 0.03) * (1.0 + 3.0 * charge(r));
            used += 1.0;
            t += s;
            if (t > tb.y || used >= uSteps) mode = 9;
        } else {
            nor += tap * h.d;
            mode++;
        }
    }

    float glint = clamp(max(SND_HAT_ENV, 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * push;
    float end = solid ? t : 1.0e3;
    if (solid) {
        nor = normalize(nor);
        vec4 tr = hit.trap;
        vec4 at = place(p);
        float r = length(at.xyz);
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float ao = clamp(1.15 - used / max(uSteps, 1.0), 0.15, 1.0) * mix(0.45, 1.0, smoothstep(0.1, 0.7, tr.x));
        vec3 key = normalize(-rd + 0.9 * frame[0] + 0.8 * frame[1]);
        float dif = 0.5 + 0.5 * dot(nor, key);
        float hue = gHue + 0.30 * at.y + 0.30 * tr.z + 0.5 * shadeEscape(tr.w) + (at.w > 1.3 ? 0.4 : 0.0);
        // The inlay: where the point lands after one round, and after two, on a ball cut in cells by wires.
        vec3 z = at.xyz;
        float dr = 1.0;
        float wire = 0.0;
        float cell = 0.0;
        float dome = 1.0;
        float slack = 1.0;
        for (int i = 0; i < 2; i++) {
            z = turnRound(z, max(length(z), 1.0e-5), dr, slack);
            float zr = max(length(z), 1.0e-5);
            vec3 u = z / zr;
            // How much of that ball one pixel covers here, and how wide a wire is on it.
            float px = min(eps / at.w * dr / zr, 1.0e3);
            float w = max((i == 0 ? 0.026 : 0.06), 0.8 * px);
            float seen = 1.0 - smoothstep(0.12, 0.5, px);
            float cuts = min(min(abs(u.x), abs(u.z)), min(0.7071 * abs(abs(u.x) - abs(u.z)), abs(abs(u.y) - 0.45)));
            wire = max(wire, seen * (i == 0 ? 1.0 : 0.75) * (1.0 - smoothstep(w, w + 1.2 * px + 0.006, cuts)));
            dome *= mix(1.0, 0.55 + 0.45 * smoothstep(0.0, 0.22, cuts), seen);
            cell += seen * (i == 0 ? 1.0 : 0.5) * ((u.x * u.z > 0.0 ? 0.22 : 0.0) + (abs(u.x) > abs(u.z) ? 0.11 : 0.0) + (abs(u.y) > 0.45 ? 0.36 : 0.0));
        }
        float note = sndChroma(floor(12.0 * fract(cell * 1.7 + 0.05))) * gDrive;
        // Enamel in the cells, with a pearl's turn of colour as the surface turns away.
        vec3 glaze = ink(hue + cell + 0.20 * (1.0 - ndv)) * (0.10 + 1.0 * dif * dif * dif) * dome * (1.0 + 1.1 * note);
        vec3 metal = mix(vec3(1.0, 0.72, 0.34), ink(hue + 0.5), 0.35) * (0.15 + 0.95 * dif * dif) * (1.0 + 1.3 * glint);
        glaze = mix(glaze, metal, wire);
        glaze += vec3(1.0, 0.95, 0.9) * pow(max(dot(reflect(rd, nor), key), 0.0), 30.0) * 0.7;
        // The pitch lights a level of it.
        float level = p.y - mix(-1.0, 1.0, clamp(SND_PITCH_HEIGHT, 0.0, 1.0));
        glaze += ink(hue + 0.2) * exp(-14.0 * level * level) * 0.5 * gDrive * clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0);
        glaze += ink(hue + 0.55) * charge(r) * 0.9;
        // The middle holds a light: what faces it is lit from inside, more as the body opens.
        glaze += ink(gHue + 0.05) * max(dot(nor, -normalize(p)), 0.0) * (0.20 + 0.30 * build) / (0.5 + dot(p, p));
        col = glaze * ao + ink(gHue + 0.5) * pow(1.0 - ndv, 4.0) * 0.20;
        col = mix(col, ink(gHue + 0.55) * 0.16, smoothstep(2.6, 7.0, t) * 0.75);
    }
    col += light * 1.6;

    // The light in the middle: a star with a hard heart.
    float lean0 = -dot(ro, rd);
    vec3 off0 = ro + rd * lean0;
    if (lean0 > 0.0 && lean0 < end) {
        float o2 = dot(off0, off0);
        float glowing = (0.25 + 0.75 * max(build, drop)) * (1.0 + 0.8 * gCharge.y);
        col += ink(gHue + 0.05) * glowing * (0.006 / (o2 + 0.004) + 0.10 * exp(-6.0 * o2));
    }

    // The orbit of one drifting point, strung as pearls: each is the square of the last.
    vec3 z = 0.62 * vec3(sin(0.31 * gBar), sin(0.23 * gBar + 1.0), cos(0.27 * gBar + 0.5));
    vec3 last = z;
    for (int i = 0; i < BJ_PEARLS; i++) {
        z = square(z) + (i % 3 == 2 ? gC : vec3(0.0));
        z *= 1.55 / max(1.55, length(z));
        float r = 0.030 + 0.012 * float(i % 3);
        float note = sndChroma(float((i * 5) % 12)) * gDrive;
        // The thread from the last one.
        vec3 ab = z - last;
        vec3 w = last - ro;
        float b = dot(ab, rd);
        float aa = dot(ab, ab) + 1.0e-5;
        float s = clamp((b * dot(w, rd) - dot(ab, w)) / max(aa - b * b, 1.0e-4), 0.0, 1.0);
        vec3 on = w + ab * s;
        float along = dot(on, rd);
        float off = length(on - rd * along);
        if (along > 0.2 && along < end) {
            float wide = 0.0015 + 0.7 * gPixel * along;
            col += ink(gHue + 0.15 + 0.08 * float(i)) * (0.35 + 1.4 * note) * (wide * wide / (off * off + wide * wide)) * 0.8;
        }
        vec3 o = ro - z;
        float bb = dot(o, rd);
        float h = bb * bb - dot(o, o) + r * r;
        if (h > 0.0 && -bb > 0.3 && -bb - sqrt(h) < end) {
            vec3 n = normalize(o + rd * (-bb - sqrt(h)));
            float ndv = max(dot(n, -rd), 0.0);
            vec3 pearl = ink(gHue + 0.12 * float(i) + 0.5 * (1.0 - ndv)) * (0.25 + 0.6 * ndv + 1.5 * note);
            pearl += pow(max(dot(n, normalize(-rd + frame[0] + frame[1])), 0.0), 30.0);
            col = mix(col, pearl, smoothstep(0.0, 0.02, h / (r * r)));
            end = -bb - sqrt(h);
        }
        last = z;
    }
    col += ink(gHue + 0.1) * 0.4 * shadeStepGlow(used, uSteps);

    col *= mix(0.65, 1.35, k3) * 1.2;
    col = col / (0.75 + 0.55 * max(col.r, max(col.g, col.b)));
    col = max(mix(vec3(dot(col, vec3(0.30, 0.55, 0.15))), col, 1.5), 0.0);
    col *= 1.0 - 0.10 * dot(uv, uv);
    fragColor = vec4(grade(col), 1.0);
}
