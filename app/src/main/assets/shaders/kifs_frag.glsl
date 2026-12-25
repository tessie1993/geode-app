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

// Kifs: a jitterbug with a jitterbug at every corner, and one at every corner of those.
//
// Fractal family: a kaleidoscopic fold over Fuller's jitterbug. Eight triangles joined at their tips turn on their own
// axes and slide in and out as they turn: standing apart they are a cuboctahedron, half shut an icosahedron, shut an
// octahedron. Three mirrors and a third of a turn fold space down to one triangle of the eight; its corner is where the
// next jitterbug sits, which turns the other way. Every triangle is engraved with triangles, each inscribed in the last
// and a little turned, so that they wind into a whirl. The hero hangs inside a greater one, that one inside a greater.
//
// THE DROP opens the figure and goes in through one of its square windows. Inside, the mirrors go on for ever: jitterbugs
// share their corners in every direction and all of space opens and shuts together.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       opens the figure: the triangles turn and slide out
//   kick       a wave of light runs outward from the heart, over the hero and on through the rooms round it
//   snare      the young ones snap their twist the other way and swing back
//   mids       wind the whirls in the triangles
//   notes      light the twelve corners, one for each note of the scale
//   hats       glint on the rims
//   build      rolls the figure into a ball, then shuts it and presses it to a flat star; the drop bursts it open
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Kick wave, TEXTURE Engraving, FLOW Winding, TONE Enamel, BUILD Young ones, SPACE Distance
//
// Speed runs the clocks. Morph moves the figure on along its fold, Warp winds the whole of it, Turbulence bends the
// rooms, Spawn and Fractal grow the young, Front layer the hero, Back layer the rooms, Detail the marching.
//
// Written from the geometry; no code was taken from any published shader.

#define JB_TAU 6.2831853
#define JB_INKS 12
#define JB_STEPS 76

const vec3 JB_N = vec3(0.57735027);
const vec3 JB_W1 = vec3(-0.81649658, 0.40824829, 0.40824829);
const vec3 JB_W2 = vec3(0.0, -0.70710678, 0.70710678);

vec3 gInk[JB_INKS];
vec3 gLamp[3];      // the hue the young ones take, across the wheel from the rest
// One of these for each generation; the fourth is the heart.
vec3 gTip[4];       // the triangle's corner
vec3 gOut[4];       // the way to it in the triangle's plane
vec3 gSide[4];      // and square to that
float gHigh[4];     // how far out the triangle stands
mat2 gTurn[4];
float gSmall[4];    // the size of the next one
float gIn;          // 0 one figure, 1 space full of them
float gCell;
float gReach;
float gWind;
float gHole;
float gFlat;
float gLines;
float gRim;
float gScrew;
vec3 gEye;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

// What the last look saw: generation, 0 plate or 1 rim, and where on the triangle; which corner of the first figure.
float gGen;
float gKind;
vec2 gAt;
float gCorner;
float gRad;

float body(vec3 p) {
    float d = 1e3;
    if (gIn > 0.0) {
        // Mirrors at the cell's walls: the corners of one figure are the corners of the next.
        float w = gScrew * p.z, cw = cos(w), sw = sin(w);
        p.xy = mat2(cw, sw, -sw, cw) * p.xy;
        gRad = min(length(p) - 1.7, length(p - gEye));
        p -= 2.0 * gCell * floor(p / (2.0 * gCell) + 0.5);
    } else {
        gRad = 0.0;
        float w = gWind * p.y;
        p.xz = mat2(cos(w), -sin(w), sin(w), cos(w)) * p.xz;
    }
    // Pressed flat along the way from triangle to triangle.
    p += JB_N * dot(p, JB_N) * (1.0 / gFlat - 1.0);
    vec3 q = p;
    float s = 1.0;
    for (int g = 0; g < 4; g++) {
        if (g == 3) { s = gSmall[3]; q = p / s; q.xz = gTurn[3] * q.xz; }
        vec3 a = abs(q);
        float c0 = dot(a, gOut[g]), c1 = dot(a.yzx, gOut[g]), c2 = dot(a.zxy, gOut[g]);
        vec3 sg = q;
        float ax = 0.0;
        if (c1 > c0 && c1 >= c2) { a = a.yzx; c0 = c1; sg = q.yzx; ax = 4.0; }
        else if (c2 > c0) { a = a.zxy; c0 = c2; sg = q.zxy; ax = 8.0; }
        if (g == 0) gCorner = ax + (sg.y > 0.0 ? 1.0 : 0.0) + (sg.z > 0.0 ? 2.0 : 0.0);
        float cy = dot(a, gSide[g]), pn = dot(a, JB_N) - gHigh[g];
        float tri = 0.5 * c0 + 0.8660254 * abs(cy) - 0.28867513;
        // The opening in it is a triangle too, standing on its head.
        float rr = max(c0, 0.8660254 * abs(cy) - 0.5 * c0);
        float plate = max(max(tri, abs(pn) - 0.012), gHole - rr);
        float rim = min(length(vec2(tri + 0.03, pn)), length(vec2(rr - gHole, pn)) + 0.3 * gRim) - gRim;
        float e = min(plate, rim) * s;
        if (e < d) { d = e; gGen = float(g); gKind = rim < plate + 0.003 ? 1.0 : 0.0; gAt = vec2(c0, cy); }
        if (g < 2) {
            q = (a - gTip[g]) / gSmall[g];
            q.yz = gTurn[g] * q.yz;
            s *= gSmall[g];
            // The last generation grows in from nothing.
            if (s < 0.01) g = 2;
        }
        if (g == 2 && gSmall[3] < 0.02) break;
    }
    return max(d * gFlat, gRad - gReach);
}

/** Triangles inscribed in triangles, each turned by `al`: x the light of their edges, y which wedge, z how deep, w fine lines. */
vec4 whirl(vec2 w, float al, float f, int n) {
    float line_ = 0.0, wedge = 0.0, deep = 0.0, fine = 0.0;
    float k = cos(1.0471976 - abs(al)) * 2.0;
    vec2 cs = vec2(cos(al), sin(al));
    for (int i = 0; i < n; i++) {
        float a = -w.x, b = 0.5 * w.x - 0.8660254 * w.y, c = 0.5 * w.x + 0.8660254 * w.y;
        float t = max(a, max(b, c));
        float e = 0.28867513 - t;
        if (e < 0.0) break;
        line_ = max(line_, smoothstep(1.6 * f + 0.012, 0.0, e) * min(1.0, 0.03 / f));
        wedge = (t == a ? 0.0 : t == b ? 1.0 : 2.0) + float(i);
        deep = float(i) + 1.0;
        fine = mix(0.35, 0.5 + 0.5 * cos(gLines * e), smoothstep(1.2, 0.4, f * gLines * 0.5));
        w = vec2(cs.x * w.x - cs.y * w.y, cs.y * w.x + cs.x * w.y) * k;
        f *= k;
    }
    return vec4(line_, wedge, deep, fine);
}

void figure(int g, float th, float small, float turn) {
    float c = cos(th), s = sin(th);
    gOut[g] = c * JB_W1 + s * JB_W2;
    gSide[g] = cross(JB_N, gOut[g]);
    gHigh[g] = 0.81649658 * c;
    gTip[g] = JB_N * gHigh[g] + 0.57735027 * gOut[g];
    gSmall[g] = small;
    gTurn[g] = rot(turn);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = clamp(SND_PRESENCE, 0.0, 1.0), pump = 2.0 * k0;
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * live;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.5);
    float climb = min(SND_CLIMB, 4.0), open_ = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    float push = smoothstep(0.25, 1.0, open_), burst = smoothstep(0.0, 0.6, open_);

    float tone = 0.05 + 0.66 * (k3 - 0.5) + 0.14 * sect + 0.012 * bars + 0.22 * open_;
    for (int i = 0; i < JB_INKS; i++) {
        float x = float(i) / float(JB_INKS);
        float t = tone + 0.10 * sin(JB_TAU * x) + 0.36 * smoothstep(0.35, 0.50, x) * smoothstep(0.92, 0.80, x);
        vec3 c = 0.5 + 0.5 * cos(JB_TAU * (vec3(0.02, 0.34, 0.60) + t));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.85);
        gInk[i] = mix(c, pal(t), mix(0.2, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    for (int i = 0; i < 3; i++) {
        float t = tone + 0.46 + 0.13 * float(i) - 0.06 * open_;
        gLamp[i] = mix(0.5 + 0.5 * cos(JB_TAU * (vec3(0.02, 0.34, 0.60) + t)), pal(t), mix(0.2, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // The fold: 0 a cuboctahedron, 0.39 an icosahedron, 1.05 an octahedron, and the same again the other way.
    float fold_ = 0.62 * sin(0.72 * bars + 2.2 * uMorph + 0.3) - 0.35 * pump * (bass - 0.45);
    // A build rolls it up into a ball, all its generations at once, then shuts it and presses it into a flat star.
    float ball = smoothstep(0.3, 1.7, climb) * (1.0 - burst), flat_ = smoothstep(2.4, 4.0, climb) * (1.0 - burst);
    gFlat = 1.0 - 0.78 * flat_;
    fold_ = mix(mix(fold_, 0.39, ball), 1.02, flat_);
    fold_ = mix(fold_, 0.30 * sin(0.8 * bars) - 0.25 * pump * (bass - 0.45), burst);
    fold_ = clamp(fold_, -1.0, 1.0);
    float grown = clamp(0.24 + 0.36 * k4 + 0.03 * climb + 0.14 * max(uSpawn, uFractal), 0.0, 0.60);
    float snap = 0.9 * pump * snare;
    grown *= 1.0 - 0.40 * flat_;
    figure(0, fold_, mix(grown, 0.66 * grown, push), 0.9 * sin(0.35 * mt) * (1.0 - flat_) - snap);
    figure(1, clamp(mix(mix(-0.75 * sin(0.72 * bars + 1.1), -0.39, ball), 0.05, flat_) + snap, -1.0, 1.0), min(0.92 * grown, 0.5) * (1.0 - 0.3 * push), -0.6 * mt + 0.9 * snap);
    figure(2, clamp(mix(0.9 * sin(0.5 * mt + 1.0), 0.39, ball), -1.0, 1.0), 1.0, 0.0);
    figure(3, clamp(-fold_, -1.0, 1.0), 0.46 * (1.0 - push) * (1.0 + 0.25 * pump * (bass - 0.45)), 0.5 * mt);
    gHole = 0.085 + 0.04 * sin(0.4 * mt);
    gIn = open_ > 0.02 ? 1.0 : 0.0;
    gCell = gTip[0].z;
    gReach = 9.0 * smoothstep(0.1, 1.0, open_);
    gWind = (1.0 - smoothstep(0.0, 0.02, open_)) * (1.0 - smoothstep(1.4, 2.8, climb)) * ((0.5 * uWarp + 0.6 * (k2 - 0.5)) * 1.2 + 0.12 * sin(0.5 * bars));
    // Never quite unwound: without a turn there would be no room between one triangle and the next.
    float al = 0.24 + 0.7 * (k2 - 0.5) + 0.16 * sin(0.45 * mt) + 0.25 * pump * (mids - 0.45);
    al = 0.13 + 0.5 * (al + sqrt(al * al + 0.01));

    // The eye goes round the figure on a slow arc. As a build ends it comes to stand before the flat star; that swells
    // open at the drop, and it slips in by a window and swings to and fro along the row of rooms behind it.
    float az = 0.45 * bars + 0.20 * mt, el = 0.62 * sin(0.37 * bars + 0.10 * mt + 0.8);
    float dist = 2.75 * exp2(1.1 * (k5 - 0.5) - 0.35 * uFrontLayer) * (1.0 - 0.2 * uCamDolly) * (1.0 + 0.13 * sin(0.9 * bars) - 0.03 * climb - 0.20 * flat_);
    float home = max(flat_, burst);
    vec3 way = vec3(cos(el) * sin(az), sin(el), cos(el) * cos(az));
    way = normalize(mix(way, mix(vec3(0.86, 0.30 * sin(1.1 * bars), 0.50), vec3(0.10, 0.06, 1.0), burst), home));
    float ahead = -1.0;
    vec3 ro = dist * way;
    vec3 fw = normalize(-ro + 0.25 * (1.0 - home) * vec3(sin(0.6 * bars), cos(0.8 * bars), 0.0));
    float focal = uCamFocal * 0.95;
    vec3 ro1 = vec3(0.16 * sin(1.3 * bars), 0.0, 4.8 * gCell * sin(0.4 * bars));
    ro = mix(ro, ro1, push);
    fw = normalize(mix(fw, normalize(vec3(0.60 * sin(0.9 * bars), 0.45 * cos(0.7 * bars), ahead)), push));
    focal = mix(focal, uCamFocal * 0.62 * exp2(0.8 * (k5 - 0.5)), push);
    focal *= mix(0.72, 1.0, smoothstep(0.45, 1.0, uSceneView.x));
    float roll = 0.35 * sin(0.33 * bars);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);

    float wave = mix(7.0, 0.0, sqrt(kick)), waveOn = pump * smoothstep(0.02, 0.5, kick);
    vec3 heart = ro * push;

    gScrew = (0.45 * (k2 - 0.5) + 0.05 * sin(0.6 * bars) + 0.12 * uWarp) * push;
    gEye = ro;
    gEye.xy = rot(-gScrew * ro.z) * ro.xy;
    gLines = 95.0 * exp2(4.0 * (k1 - 0.5));
    gRim = 0.026 * exp2(-2.4 * (k1 - 0.5));
    // One loop: the march, then four looks for the way the face looks.
    int most = int(clamp(uSteps * 0.75, 24.0, float(JB_STEPS)));
    float t = 0.05, glow = 0.0, gen = 0.0, kind = 0.0, corner = 0.0;
    vec2 at2 = vec2(0.0);
    vec3 n = vec3(0.0), at = ro;
    int taps = 0;
    bool hit = false;
    for (int i = 0; i < JB_STEPS + 4; i++) {
        if (taps > 3 || (i >= most && !hit)) break;
        vec3 e = 0.5773 * (2.0 * vec3(float(((taps + 3) >> 1) & 1), float((taps >> 1) & 1), float(taps & 1)) - 1.0);
        vec3 p = hit ? at + e * (px * t + 0.0005) : ro + rd * t;
        float d = body(p);
        if (hit) { n += e * d; taps++; continue; }
        if (d < 0.5 * px * t) { hit = true; at = p; gen = gGen; kind = gKind; at2 = gAt; corner = gCorner; continue; }
        glow += exp(-16.0 * d) * min(d, 0.1);
        t += d * 0.92;
        if (t > 11.0) break;
    }

    vec3 col = vec3(0.0);
    float through = 1.0;
    if (hit) {
        n = unitOr(n, -rd);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        vec3 lamp = normalize(up + 0.6 * rt - 0.6 * fw);
        float key = max(dot(n, lamp), 0.0);
        float note = sndChroma(mod(corner * 7.0, 12.0)); note *= note * live;
        float small = gen < 0.5 ? 1.0 : gen < 1.5 ? gSmall[0] : gen < 2.5 ? gSmall[0] * gSmall[1] : gSmall[3];
        vec4 w = whirl(at2, al * (mod(gen, 2.0) < 0.5 ? 1.0 : -1.0), px * t / small, 7);
        float base = 0.03 + 0.23 * gen + 0.10 * uEscapeColor * w.z + 0.055 * t * gIn;
        // The young ones take a hue of their own as the build climbs, and in the drop they are the warm lamps.
        float own = (gen > 0.5 && gen < 2.5 ? 1.0 : 0.0) * max(0.8 * smoothstep(1.6, 3.4, climb), burst);
        vec3 r = reflect(rd, n);
        float sky = 0.5 + 0.5 * sin(3.0 * r.x + 2.0 * sin(2.3 * r.y + 0.4 * mt) + 4.0 * r.z);
        if (kind > 0.5) {
            vec3 m = mix(ink(base + 0.45 + 0.1 * r.y), mix(gLamp[1], gLamp[2], 0.5 + 0.5 * r.y), own);
            col = m * (0.10 + 0.55 * key + 0.8 * sky * sky * (0.4 + 0.6 * sqr(1.0 - ndv))) + (0.25 + 0.75 * m) * pow(max(dot(r, lamp), 0.0), 24.0) * (0.6 + 1.6 * hat);
        } else {
            float part = 0.5 + 0.5 * cos(JB_TAU * w.y / 3.0);
            vec3 m = mix(ink(base + 0.07 * w.y), ink(base + 0.42 + 0.04 * w.z), 0.75 * part);
            m = mix(m, mix(gLamp[0], gLamp[1], part), own);
            m = mix(m, mix(ink(base + 0.62 + 0.05 * w.z), gLamp[2], own), 0.65 * w.w * (1.0 - part));
            col = m * m * (0.10 + 0.85 * key + 0.35 * sky) * (0.55 + 0.45 * w.w) + mix(ink(base + 0.55), gLamp[2], own) * w.x * (0.2 + k1 + 0.8 * hat);
            col += ink(base + 0.5) * pow(1.0 - ndv, 3.0) * 0.5 * (1.0 - own);
        }
        col *= 1.0 + 0.9 * own * burst;
        float far = length(at2);
        col += ink(0.12 * corner + 0.5) * note * pump * (0.35 + 0.9 * smoothstep(0.30, 0.58, at2.x)) * (gen < 2.5 ? 0.8 : 0.3);
        float ring = length(at - heart) - wave;
        col *= 1.0 + 1.8 * waveOn * exp(-7.0 * ring * ring);
        col *= gen < 2.5 ? mix(0.35, 1.0, smoothstep(0.35, 0.95, length(gIn > 0.0 ? vec3(1.0) : at))) : 1.1;
        through = 1.0 - exp(-0.07 * t * t * push);
        col *= 1.0 - through;
    }
    if (through > 0.01) {
        // The rooms: greater jitterbugs, one round the other. Each is met on one triangle at most.
        vec3 back = vec3(0.0);
        through *= 1.0 - 0.45 * push;
        float rest = 1.0;
        vec3 o = mix(ro, 0.35 * fw, push);
        vec3 dir = growBackdrop(rd, 0.3);
        dir += (0.09 + 0.10 * uTurbulence) * sin(3.1 * dir.yzx + vec3(0.31, -0.23, 0.27) * mt) + 0.035 * sin(7.3 * dir.zxy + vec3(-0.4, 0.33, 0.21) * mt);
        dir = normalize(dir);
        float size = 9.0 * exp2(-0.5 * uBackLayer);
        for (int l = 0; l < 3; l++) {
            float fl = float(l), hand = mod(fl, 2.0) < 0.5 ? 1.0 : -1.0;
            float th = clamp(hand * (0.55 * sin(0.72 * bars - 0.8 * fl) - 0.25 * pump * (bass - 0.45)), -1.0, 1.0);
            vec3 out_ = cos(th) * JB_W1 + sin(th) * JB_W2;
            vec3 side = cross(JB_N, out_);
            float high = 0.81649658 * cos(th) * size;
            mat2 tr = rot(hand * 0.13 * mt + 1.1 * fl + 0.2 * bars);
            vec3 o1 = o, d1 = dir;
            o1.xz = tr * o1.xz; d1.xz = tr * d1.xz;
            o1.xy = tr * o1.xy; d1.xy = tr * d1.xy;
            for (int s = 0; s < 8; s++) {
                vec3 sg = 2.0 * vec3(float(s & 1), float((s >> 1) & 1), float((s >> 2) & 1)) - 1.0;
                float dn = dot(d1 * sg, JB_N);
                float tt = (high - dot(o1 * sg, JB_N)) / max(dn, 1e-4);
                if (dn < 0.10 || tt < 0.2) continue;
                vec3 h = (o1 + d1 * tt) * sg / size;
                vec2 w = vec2(dot(h, out_), dot(h, side));
                float f = px * tt / (size * max(dn, 0.15));
                float a1 = 0.5 * w.x + 0.8660254 * w.y, a2 = 0.5 * w.x - 0.8660254 * w.y;
                float tri = 0.28867513 - max(max(a1, a2), -w.x);
                if (tri < -2.0 * f) continue;
                vec4 wh = whirl(w, al * hand * 1.1, f, 8);
                float in_ = smoothstep(-f, f, tri) * smoothstep(0.10, 0.25, dn);
                float base = 0.08 + 0.27 * fl + 0.035 * float(s);
                float part = 0.5 + 0.5 * cos(JB_TAU * wh.y / 3.0);
                float note = sndChroma(mod(float(s) * 5.0 + fl * 2.0, 12.0)); note *= note * live * pump;
                float rg = length(h) * size - 1.8 * wave;
                float lit = 1.0 + 2.0 * waveOn * exp(-0.5 * rg * rg);
                vec3 c = ink(base + 0.055 * wh.y + 0.10 * wh.w) * (0.09 + 0.22 * part + 0.18 * wh.w * wh.w) + ink(base + 0.48 + 0.03 * wh.z) * (wh.x * (0.12 + 0.6 * k1 + 0.5 * hat) + 0.30 * note * (1.0 - part));
                c += ink(base + 0.5) * smoothstep(0.03 + f, 0.0, abs(tri - 0.015)) * 0.6;
                float shut = in_ * mix(0.93, 0.0, smoothstep(5.5, 7.0, wh.z));
                back += rest * shut * c * lit * exp(-0.10 * fl);
                rest *= 1.0 - shut;
            }
            size *= 2.5;
            if (rest < 0.03) break;
        }
        // And past the last of them the light they all stand in.
        vec3 v = dir;
        v += 0.35 * sin(2.7 * v.yzx + vec3(0.21, -0.17, 0.13) * mt);
        v += 0.22 * sin(5.1 * v.zxy - vec3(0.13, 0.23, -0.19) * mt);
        float f2 = 0.5 + 0.5 * sin(26.0 * v.x - 19.0 * v.y + 3.0 * sin(5.0 * v.z));
        float f1 = 0.5 + 0.5 * sin(6.0 * v.x + 4.0 * v.y - 3.0 * v.z);
        back += rest * ink(0.55 + 0.30 * f1) * (0.11 + 0.36 * f1 * f1 * f1 + 0.16 * f2 * f2);
        col += through * back;
    }
    col += ink(0.52) * min(glow, 0.8) * (0.10 + 0.5 * waveOn) * (gIn > 0.0 ? 0.4 : 1.0);

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.7;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.2), 1.0);
}
