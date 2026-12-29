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
//#include lib_dive

// Dive Accordion: a flight down a canyon of folded paper that breathes open and shut, and through a tower of the same
// paper wrung round its own axis.
//
// Fractal family: rigid origami. The Miura fold is one row of pleats zigzagging along another; the whole wall is one
// sheet of it, and each facet is folded again by the same rule while it is folded, so every crease is mirrored in the
// facets beside it, three and four times over. Round the flight the wall is a conic (gEcc): a tube, a trough, or a
// canyon open to the sky. The sky is the same sheet once more, wound round the far point of the flight on the logarithm
// of the distance, so it never ends. Lanterns folded from pleats hang in the way, and at the foot of the walls lies
// water with ink on it.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         pulls the bellows out: the walls stand back, their folds go flatter and longer
//   kick         a ring runs ahead down the canyon, over walls and water; the folds rise as it passes
//   snare        gives the smaller folds a notch of turn
//   hats         light the creases
//   notes        each lights the facets that have its number
//   mids         swim the ink on paper and water, and turn the lanterns
//   build        bar by bar the canyon leans together overhead, draws in and folds finer, until it is a tube
//   drop         the pleats swing round to run along the flight: a wide star-shaped tower, wringing itself to and fro
//   bars         carry the flight, its bends and the colours; the canyon opens and closes with them
//   section      the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Bellows, TEXTURE Folds in folds, FLOW Wringing, TONE Paper colour, BUILD Crease depth, SPACE Canyon width
//
// Speed runs the clocks. Morph skews the zigzag, Warp and Turbulence bend the way, Spawn deepens the folds, Fractal
// adds a fold in the fold, Front layer opens the canyon, Back layer lights the sky, Detail the search along the ray.
//
// Written from the geometry (Schenk and Guest, Geometry of Miura-folded metamaterials); no shader code was taken.

#define AC_TAU 6.2831853
#define AC_STEPS 84
#define AC_INKS 16

vec3 gInk[AC_INKS];
float gZig;      // how far the zigzag runs along the flight
float gSwap;     // 0 folds run across the flight, 1 along it
float gTurn;     // the next fold is turned by this much
float gDeep;     // how deep each next fold is against the last
float gLevels;
float gEcc;
float gWide;
float gFold;
float gRing;
float gRingOn;
float gEyeZ;
float gBend;
float gStretch;
float gGo;
float gBall;
float gTwist;    // the tower wrung round its axis
float gSpin;

// What the last fold found.
vec4 oLine;      // how far from the crease at each level, in folds of the first
vec2 oCell;
vec2 oIn;        // where in the smallest facet

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, s, -s, c); }
vec2 tri(vec2 t) { return abs(fract(t * 0.5) * 2.0 - 1.0); }

/** A sheet folded, and folded again while it is folded: its height at the flat place q. */
float sheet(vec2 q, float levels) {
    float h = 0.0, w = 1.0, size = 1.0, sum = 0.0;
    mat2 m = rot(gTurn);
    oLine = vec4(1.0);
    vec2 g = q;
    for (int i = 0; i < 4; i++) {
        float on = clamp(levels - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        // The Miura fold: one fold zigzags along the other.
        vec2 a = tri(g);
        vec2 z = vec2(g.x - gZig * a.y * gSwap, g.y - gZig * a.x * (1.0 - gSwap));
        if (i == 0) oCell = floor(z * 0.5 + 0.5);
        vec2 b = tri(z);
        float up = mix(b.y, b.x, gSwap);
        h += on * w * up;
        sum += w;
        float side = min(up, 1.0 - up);
        float cross_ = mix(min(b.x, 1.0 - b.x), min(b.y, 1.0 - b.y), gSwap);
        oLine[i] = min(side, cross_) * size + (1.0 - on);
        oIn = b;
        w *= gDeep;
        size /= 3.0;
        g = m * (b - 0.5) * 3.0 + 1.5;
    }
    return h / sum;
}

vec2 path(float z) {
    return gBend * vec2(1.7 * sin(0.13 * z) + 0.7 * sin(0.29 * z + 1.0), 0.6 * sin(0.17 * z + 0.5));
}

float oMat;
vec2 oUv;

float map(vec3 p, float foot) {
    vec3 l = p;
    l.xy -= path(p.z);
    float r = length(l.xy);
    float s = clamp(r, 0.4, 7.0);
    float cs = l.y / max(r, 1e-4);
    // A cone's cross-section round the flight: 0 a tube, 1 a trough, above that a canyon open to the sky.
    float d = (gWide + gEcc * l.y - r) / sqrt(max(1.0 - 2.0 * gEcc * cs + gEcc * gEcc, 0.10));
    float wave = l.z - gEyeZ - gRing;
    float amp = gFold * (0.55 + 0.45 * s / gWide) * (1.0 + 0.35 * gRingOn * exp(-0.35 * wave * wave));
    oMat = 0.0;
    if (d < amp * 1.3) {
        oUv = vec2(atan(l.x, -l.y) * 16.0 / AC_TAU + gTwist * (l.z - gEyeZ), (l.z - gEyeZ) / gStretch + gGo);
        d -= amp * (sheet(oUv, clamp(gLevels, 0.0, 0.6 - 0.72 * log2(max(foot, 1e-5) * 6.0))) - 0.35);
        d /= 1.25 + 1.05 * amp / min(gStretch, 0.40 * s);
    } else d = max(d - amp * 0.95, 0.05);
    // A folded lantern hangs in every reach of the canyon, spindle, star and wheel by turns.
    float cz = floor(p.z / 12.0 + 0.5);
    vec3 b = l - vec3((0.5 - mod(cz, 2.0)) * 0.95 * gWide, (0.42 + 0.35 * sin(cz * 2.4)) * gWide * (1.0 - gSwap), cz * 12.0);
    float rb = 0.36 * gWide * gBall;
    float near = length(b) - 1.4 * rb;
    if (near < d) {
        if (near > 0.12) d = near;
        else {
            b.xz = rot(gSpin + cz) * b.xz;
            float br = length(b), la = b.y / max(br, 1e-4);
            vec2 q = vec2(atan(b.z, b.x) * 16.0 / AC_TAU, 3.0 * asin(clamp(la, -1.0, 1.0)));
            vec2 t = tri(vec2(q.x + 0.8 * tri(q.yy).x, q.y));
            float deep = 0.46 * sqrt(max(1.0 - la * la, 0.0));
            float e = (br - rb * (1.0 + 0.3 * sin(gSpin + 2.0 * cz) * (1.5 * la * la - 0.5) - deep * t.x)) * 0.36;
            if (e < d) {
                d = e;
                oMat = 1.0;
                oUv = q;
                oIn = t;
                oCell = floor(q * 0.5);
                oLine = vec4(min(t.x, 1.0 - t.x), min(t.y, 1.0 - t.y) * 0.6, 1.0, 1.0);
            }
        }
    }
    return d;
}

/** Ink floated on water and lifted off with the paper: bands that fold into bands. */
vec2 marble(vec2 q, float t) {
    q += 0.55 * sin(q.yx * 1.3 + vec2(0.7 * t, 1.7 - 0.5 * t));
    q += 0.34 * sin(q.yx * 2.7 + vec2(1.9 - 0.6 * t, 0.4 * t));
    q += 0.18 * sin(q.yx * 5.3 + vec2(0.3 * t, 4.1));
    return q;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float hat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + SND_BAR_PHASE;
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float rise = smoothstep(0.0, 4.0, climb);

    float tone = -0.12 + 0.045 * bars + 0.7 * (k3 - 0.5) + 0.13 * sect + 0.03 * sin(0.3 * mt) + 0.02 * climb + 0.20 * open_;
    for (int i = 0; i < AC_INKS; i++) {
        float t = float(i) / float(AC_INKS);
        vec3 c = 0.5 + 0.5 * cos(AC_TAU * (vec3(0.0, 0.30, 0.62) + t + tone));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        gInk[i] = mix(c, pal(t + tone), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    float pump = 2.0 * k0;
    gZig = mix(0.55, 1.45, 0.5 + 0.5 * sin(0.45 * bars)) * (0.4 + 1.2 * k4) + 0.5 * uMorph;
    gSwap = smoothstep(0.0, 0.6, open_);
    gZig = mix(gZig, 0.7, gSwap);
    gTurn = 0.10 * sin(0.21 * mt) + 1.5 * (k2 - 0.5) + 0.12 * pump * snare + 0.5 * uMorph;
    gDeep = 0.34 + 0.25 * (k1 - 0.5);
    gLevels = 1.05 + 3.1 * k1 + 0.35 * climb * held + uFractal;
    gLevels = mix(gLevels, 0.95 + 1.9 * k1 + 1.4 * max(k1 - 0.5, 0.0) + uFractal, open_);
    gEcc = mix(1.18 + 0.26 * sin(1.1 * bars + 2.4), 0.72, rise * held);
    gEcc = mix(gEcc, 0.0, open_);
    gEcc += 0.25 * uFrontLayer + 0.55 * (k5 - 0.5);
    gWide = (2.7 + 0.20 * pump * (bass - 0.5) - 0.55 * rise * held + 0.4 * open_) * mix(0.62, 1.45, k5) * 0.965;
    gFold = (1.0 + 0.45 * open_) * (0.50 + 0.22 * pump * (0.5 - bass) + 0.10 * rise) * (0.35 + 1.3 * k4) * gWide * 0.62 * (1.0 + 0.4 * uSpawn);
    gStretch = 1.6 * (1.0 + 0.22 * pump * (bass - 0.5));
    gBend = 2.0 * k2 * (1.0 - 0.6 * open_) + 0.8 * (uWarp + uTurbulence);
    gRing = 1.0 + 13.0 * (1.0 - kick);
    gRingOn = pump * smoothstep(0.02, 0.35, kick);
    gTwist = 0.30 * open_ * sin(0.8 * bars) + 0.7 * (k2 - 0.5);
    gBall = (1.0 + 0.15 * sin(0.8 * bars)) * (1.0 - 0.3 * open_);
    gSpin = 0.5 * mt;

    float z0 = 1.9 * bars + 1.3 * bt;
    gEyeZ = z0;
    gGo = z0 / 1.6;
    vec2 c0 = path(z0), c1 = path(z0 + 2.6), cm = path(z0 - 2.6);
    vec2 lean = c1 - 2.0 * c0 + cm;
    float sway = 0.5 * bars;
    vec2 off = vec2(0.40 * sin(sway), 0.16 + 0.45 * sin(0.7 * sway + 0.4)) * gWide * (1.0 - 0.75 * open_) * (1.0 - 0.5 * rise * held);
    vec3 ro = vec3(c0 + off, z0 + 0.4 * uCamDolly);
    vec3 at = vec3(c1 + off * 0.35 + vec2(0.0, 0.75 * (1.0 - open_)), z0 + 2.6);
    at.xy += vec2(1.25 * sin(0.8 * sway + 1.0), 0.55 * cos(0.55 * sway)) * (1.0 - 0.5 * open_);
    vec3 fw = normalize(at - ro);
    float roll = -0.55 * lean.x + 0.10 * sin(0.4 * bars) + open_ * 0.35 * sin(0.5 * bars);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.80, 0.62, open_) * mix(1.25, 0.8, k5);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));

    // Still water lies at the foot of the walls until the drop.
    float level = -0.40 * gWide - 3.5 * open_ - 0.8 * rise;
    float far = 34.0;
    float tw = rd.y < -0.001 ? (c0.y + level - ro.y) / rd.y : 1e3;
    bool wet = false;
    float most = clamp(uSteps * 0.75, 40.0, float(AC_STEPS));
    float t = 0.05, hitT = -1.0, d = 0.0;
    vec3 nrm = vec3(0.0), p = ro, base = ro, dir = rd, from = ro;
    float eps = 0.001;
    vec4 line = vec4(1.0);
    vec2 cell = vec2(0.0), inn = vec2(0.0), wuv = vec2(0.0);
    float mat = 0.0, used = 0.0;
    int tap = -1;
    for (int i = 0; i < AC_STEPS + 5; i++) {
        vec3 kx = vec3(0.0);
        if (tap >= 0) {
            kx = vec3(tap == 0 || tap == 3 ? 1.0 : -1.0, tap == 2 || tap == 3 ? 1.0 : -1.0, tap == 1 || tap == 3 ? 1.0 : -1.0);
            p = base + kx * eps;
        } else p = from + dir * t;
        d = map(p, px * (hitT > 0.0 ? hitT : t));
        if (tap >= 0) {
            nrm += kx * d;
            if (++tap > 3) break;
            continue;
        }
        used += 1.0;
        if (d < 0.6 * px * t + 0.0006 || (used > most && d < 0.05)) {
            hitT = t; base = p; tap = 0; eps = 0.7 * px * t + 0.0008;
            line = oLine; cell = oCell; inn = oIn; mat = oMat; wuv = oUv;
            continue;
        }
        t += d;
        if (!wet && t > tw) { wet = true; t = tw; hitT = -1.0; break; }
        if (t > far || used > most) break;
    }
    vec3 col;
    vec3 look = rd;
    float fogT = t;
    // The sky: the same sheet, larger than everything, folded round the far point of the flight.
    vec3 wn = vec3(0.0, 1.0, 0.0);
    if (wet) {
        vec3 wp = ro + rd * tw;
        float wr = length(wp.xz - ro.xz);
        vec2 q = marble(wp.xz * 0.9, mt);
        wn = normalize(vec3(0.10 * sin(3.0 * q.x) + 0.12 * gRingOn * sin(5.0 * (wr - gRing)) * exp(-0.4 * sqr(wr - gRing)), 1.0, 0.10 * sin(3.0 * q.y)));
        look = reflect(rd, wn);
        fogT = tw;
    }
    vec3 lk = vec3(dot(look, rt), dot(look, up), dot(look, fw));
    vec2 sc = lk.xy / (1.0 + max(lk.z, -0.7));
    float lr = log(length(sc) + 1e-4);
    float skyH = sheet(vec2(atan(sc.x, sc.y) * 16.0 / AC_TAU, 1.6 * lr - 0.35 * z0 / 1.35), 2.4);
    vec4 sl = oLine;
    vec2 sm = marble(vec2(3.0 * lr - 0.2 * mt, skyH * 1.5) + 0.8 * sc, 0.6 * mt);
    float skyFoot = px / (length(sc) + 0.02) * 3.0;
    float glow = exp(-2.2 * length(sc));
    vec3 sky = ink(0.56 + 0.07 * sin(sm.x * 1.3) + 0.08 * skyH) * (0.06 + 0.30 * skyH * skyH) * (1.0 + 0.6 * uBackLayer);
    sky += ink(0.44 + 0.05 * sm.y) * smoothstep(0.05 + skyFoot, 0.0, min(sl.x, sl.y * 1.5)) * 0.30;
    sky += ink(0.10) * glow * (0.75 + 0.5 * open_) * (0.6 + 0.8 * skyH);

    if (hitT > 0.0) {
        nrm = normalize(nrm);
        if (dot(nrm, rd) > 0.0) nrm = -nrm;
        vec2 m = marble(wuv * vec2(0.9, 0.9) + (mat > 0.5 ? cell : vec2(0.0)), 0.5 * mt);
        float wide = px * hitT / (gStretch * 0.8) / max(dot(nrm, -rd), 0.25);
        float who = sndChroma(mod(floor(abs(cell.x) + 3.0 * abs(cell.y)), 12.0));
        who = who * who * live;
        // Lit from both sides of the canyon, warm on one, cool on the other.
        vec3 side = normalize(vec3(0.5 * cos(0.17 * mt), 0.25, -0.75));
        float a = dot(nrm, side);
        float warm = smoothstep(-0.55, 0.55, a);
        float band = 0.5 + 0.5 * sin(5.0 * m.x + 2.0 * m.y);
        float bandE = smoothstep(0.35, 0.65, band);
        vec3 paper = mix(ink(0.50 + 0.08 * m.y * 0.5), ink(0.06 + 0.05 * m.x * 0.5), warm);
        vec3 inlay = mix(ink(0.62), ink(0.94), warm);
        float mixIn = (0.30 + 0.80 * k1) * bandE * smoothstep(0.7, 0.1, wide * 1.2);
        vec3 b = mix(paper, inlay, mixIn * 0.75);
        float lit = 0.22 + 0.78 * abs(a) * (0.6 + 0.4 * warm);
        float ao = clamp(1.15 - used / most, 0.25, 1.0);
        col = b * lit * ao * 0.85;
        // Light through the thin sheet from the sky behind.
        col += ink(0.10 + 0.05 * m.y) * pow(max(dot(rd, fw), 0.0), 6.0) * 0.18 * ao;
        vec3 rf = reflect(rd, nrm);
        float fres = pow(1.0 - clamp(dot(nrm, -rd), 0.0, 1.0), 4.0);
        col += ink(0.30 + 0.25 * rf.y) * (0.10 + 0.8 * fres) * (0.25 + 1.0 * k3) * ao;
        // The creases carry light.
        vec4 cr = smoothstep(vec4(0.035, 0.018, 0.010, 0.006) + wide, vec4(0.0), line) * min(vec4(1.0), vec4(0.05, 0.03, 0.02, 0.012) / wide);
        float wv = base.z - gEyeZ - gRing;
        float ring = gRingOn * exp(-0.35 * wv * wv);
        col += mix(ink(0.14), vec3(1.0, 0.92, 0.72), 0.35) * cr.x * (0.55 + 0.9 * hat + 0.8 * ring);
        col += mix(ink(0.42), ink(0.98), warm) * (cr.y * 0.45 + cr.z * 0.32 + cr.w * 0.25) * (0.5 + 0.9 * hat);
        col += b * (0.9 * who * pump * 0.7 + 0.8 * ring);
        if (mat > 0.5) col = col * 1.15 + ink(0.12) * (0.18 + 0.30 * kick * pump);
        float fog = exp(-(0.0035 - 0.0018 * open_) * hitT * hitT - 0.012 * hitT);
        col = mix(sky * 0.9, col, fog);
    } else if (wet) {
        float f = 0.25 + 0.75 * pow(1.0 - clamp(dot(-rd, wn), 0.0, 1.0), 3.0);
        vec2 q = marble((ro + rd * tw).xz * 1.1, 0.7 * mt);
        float b = smoothstep(0.35, 0.65, 0.5 + 0.5 * sin(4.0 * q.x + 2.5 * q.y));
        col = sky * 1.8 * f + mix(ink(0.50), ink(0.64), b) * 0.34 + ink(0.10) * b * (1.0 - b) * 1.6 * (0.6 + hat);
        col = mix(sky * 0.9, col, exp(-0.004 * tw * tw));
    } else col = sky;

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.35;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.25), 1.0);
}
