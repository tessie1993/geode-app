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

// Loom Curtain: three gauzes hung one on another a few degrees apart, and the light behind them drawn into hexagons.
//
// Fractal family: moire of moire. Two hexagonal nets laid at a small angle make a hexagonal net many times as large
// (twisted graphene does it with atoms); three nets make two of those, and they make a larger one still. The thread of
// every net is itself a net, a seventh as large in area and turned nineteen degrees, as in Gosper's flake.
// The folds are those of a real curtain: narrow at the rail, and every two run into one of twice the width further down.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       turns the gauzes against each other: a hair's turn, and the great hexagons breathe
//   kick       a ripple runs outward through the cloth, bending the hexagons, and lights it as it goes
//   snare      a gust: the curtain swings out and settles
//   notes      light the hexagons that have that note
//   mids       the slow billow; hats glint where threads cross
//   build      bar by bar the folds deepen and the third gauze comes in: hexagons of hexagons
//   drop       the curtain fills like a sail and every great hexagon rises into a lantern; we skim over field on field of them
//   section    the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Ripple, TEXTURE Lace, FLOW Billow, TONE Dye, BUILD Magic angle, SPACE Folds
//
// Morph raises the lanterns, Formula turns the net from hexagons to triangles, Warp and Turbulence bend the threads, Spawn brings the third
// gauze in, Fractal the net in the thread, Front layer the weight of the thread, Back layer the light behind, Soft shadows the
// dark in the folds, Escape colour how far the hue goes from one hexagon to the next, Detail the search.
//
// Own code.

#define CU_TAU 6.2831853
#define CU_INKS 8
#define CU_STEPS 60

vec3 gInk[CU_INKS];
float gFold;      // how deep the folds
float gLantern;   // how high the great hexagons rise
float gKappa;     // the great net: how many radians to a length
float gTheta;
vec2 gSlide;      // how far it has slid
vec4 gSway;
float gRing;
float gRingOn;
float gBillow;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 8.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0);
    a.x += max(x - 7.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b;
}
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, s, -s, c); }

/** Three waves sixty degrees apart: 3 on the points of the net, least on its threads. */
float net(vec2 u) {
    return cos(u.x) + cos(0.5 * u.x + 0.8660254 * u.y) + cos(0.5 * u.x - 0.8660254 * u.y);
}

/** The hexagon of the same net that u lies in: how far to its nearest side, and which it is. */
vec3 hexagon(vec2 u) {
    const vec2 S = vec2(12.5663706, 7.2551974);
    vec2 a = mod(u + 0.5 * S, S) - 0.5 * S, b = mod(u, S) - 0.5 * S;
    vec2 g = dot(a, a) < dot(b, b) ? a : b;
    vec2 h = abs(g);
    float side = 3.6275987 - max(h.y, 0.5 * h.y + 0.8660254 * h.x);
    // The other net, of triangles: three sheaves of straight lines through the hearts of the hexagons.
    vec3 w = abs(mod(vec3(u.x, 0.5 * u.x + 0.8660254 * u.y, 0.5 * u.x - 0.8660254 * u.y) + 3.1415927, 6.2831853) - 3.1415927);
    return vec3(mix(side, min(w.x, min(w.y, w.z)), uFormula), floor((u - g) / (0.5 * S) + 0.5));
}

/** Folds at depth h (in doublings) below the rail: every two run into one of twice the width. x its height, y the light on its side. */
vec2 folds(float x, float h) {
    float n = floor(h), f = smoothstep(0.15, 0.85, h - n);
    float w0 = 0.62 * exp2(n);
    float a0 = CU_TAU * x / w0, a1 = 0.5 * a0;
    float b0 = a0 + 0.5 * sin(a0), b1 = a1 + 0.5 * sin(a1);
    return vec2(mix(cos(b0) * w0, cos(b1) * 2.0 * w0, f), mix(sin(b0), sin(b1), f));
}

/** How far the cloth stands out at p. */
float drape(vec2 p) {
    float sway = gSway.x * sin(0.55 * p.y + gSway.y) + 0.10 * sin(1.7 * p.y + 0.8 * p.x + gSway.z);
    float h = log2(max(3.1 - p.y, 0.35)) + 0.12 * sin(1.3 * p.x + gSway.w);
    float z = folds(p.x + 0.35 * sway, h).x * 0.115 * gFold;
    z += gBillow * (sin(0.62 * p.x + gSway.z) * cos(0.45 * p.y - gSway.y) + 0.4 * sin(1.1 * p.x - 0.7 * p.y + gSway.w));
    float r = length(p) - gRing;
    z += 0.03 * gRingOn * exp(-3.0 * r * r) * cos(5.0 * r);
    vec2 u = p * gKappa + gSlide;
    // A lantern is round on top and narrow in the valleys, and seven small ones stand on it.
    float low = clamp(1.0 - (net(u) + 1.5) * 0.2222222, 0.0, 1.0);
    return z - gLantern * (0.65 - low * low * sqrt(low) + 0.022 * net(rot(0.3335) * u * 2.6457513));
}

void main() {
    vec2 uv = growBirths2(view());
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * awake;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * awake;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * awake;
    float hats = clamp(0.6 * neonSparkle() + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * awake;
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + mix(into, smoothstep(0.0, 1.0, into), 0.4);
    float climb = min(SND_CLIMB, 5.0), drop = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;

    float tone = -0.20 + 0.66 * (k3 - 0.5) + 0.10 * sect + 0.020 * bars + 0.10 * drop + 0.04 * SND_CHORD_HUE;
    vec3 jewel[CU_INKS] = vec3[CU_INKS](
        vec3(0.10, 0.12, 0.80), vec3(0.36, 0.06, 0.86), vec3(0.82, 0.04, 0.62), vec3(1.00, 0.16, 0.26),
        vec3(1.00, 0.46, 0.08), vec3(0.94, 0.74, 0.14), vec3(0.10, 0.72, 0.46), vec3(0.00, 0.44, 0.78));
    for (int i = 0; i < CU_INKS; i++) gInk[i] = neonPal(jewel[i], float(i) / float(CU_INKS));

    float form = clamp(drop + neonForm(), 0.0, 1.0);
    gFold = mix(0.60, 3.2, k5) * (0.95 + 0.10 * climb) * (1.0 - 0.85 * form);
    gLantern = 0.06 + 0.85 * form * mix(0.45, 1.55, k5);
    gBillow = 0.42 * k2 * (0.7 + 0.5 * mids) * (1.0 - 0.6 * form);
    // The angle between the gauzes: seven degrees, less by every bar of a build, three at the drop; and the great net is 1 / (2 sin(half of it)) times the small one.
    gTheta = radians(mix(1.6, 4.6, k4)) * (1.0 + 1.25 * (1.0 - form) * (1.0 - 0.16 * climb)) * (1.0 + 0.16 * sin(0.45 * bars) * (1.0 - form) + 0.05 * pulse * (bass - 0.45) * (1.0 - 0.6 * form));
    float fineK = 95.0;
    gKappa = fineK * 2.0 * sin(0.5 * gTheta);
    gSlide = vec2(1.1 * sin(0.37 * bars), 0.75 * bars + 0.30 * bt);
    float gust = pulse * snare;
    gSway = vec4(0.5 * k2 + 0.25 * gust, 0.40 * bars + 0.22 * mt, 0.33 * bars + 0.15 * mt, 0.47 * bars);
    gRing = mix(0.0, 5.5, 1.0 - sqrt(kick));
    gRingOn = pulse * smoothstep(0.02, 0.60, kick) * (1.0 - 0.4 * form);

    // The eye: before the curtain, and at the drop low over it, looking along the field.
    float yaw = 0.55 * sin(0.42 * bars + 0.4) * (1.0 - 0.5 * form), pitch = mix(0.18 * sin(0.5 * bars + 1.0), 0.70, form);
    float dist = mix(2.5 + 0.55 * sin(0.63 * bars) + 0.10 * climb, 1.95, form);
    vec3 fw = vec3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch));
    vec3 ta = vec3(0.7 * sin(0.31 * bars), 0.45 * sin(0.23 * bars + 1.0) - 0.2 * climb * (1.0 - form) * 0.5, 0.0);
    vec3 ro = ta - fw * dist / max(fw.z, 0.35) * mix(1.0, 0.75, form);
    float roll = 0.30 * sin(0.36 * bars + 2.0);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * 0.74 * (1.0 + 0.12 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    rd.z = rd.z < 0.04 ? mix(0.04, rd.z, 0.0) : rd.z;
    float px = 2.0 / (uResolution.y * focal);

    // ---- the light behind -----------------------------------------------------
    vec3 far = ro + rd * (2.6 - ro.z) / rd.z;
    vec2 q = 0.42 * far.xy;
    q += 0.45 * sin(1.7 * q.yx + vec2(0.23 * mt, 1.0 - 0.19 * mt));
    q += 0.28 * sin(3.1 * q.yx + vec2(2.0 - 0.17 * mt, 0.21 * mt)) * (1.0 + neonFlow());
    float flow = 0.5 + 0.5 * sin(2.2 * q.x + 1.4 * sin(1.9 * q.y));
    float band = 0.5 + 0.5 * sin(9.0 * flow + 3.0 * q.y - 0.4 * mt);
    float hearth = exp(-0.55 * dot(far.xy - ta.xy, far.xy - ta.xy));
    vec3 back = ink(tone + 0.22 + 0.22 * flow) * (0.10 + 0.55 * flow * flow + 0.30 * band * band * flow);
    // At the drop great drapes stand round the field.
    if (form > 0.01) {
        float az = atan(rd.x, rd.y) * 3.2;
        vec2 fd = folds(az + 0.2 * sin(2.0 * rd.z + gSway.y), 2.2 - 2.2 * rd.z + 0.1 * sin(2.0 * az));
        float side = max(0.5 + 0.5 * fd.y, 0.0);
        vec3 drapes = ink(tone + 0.02 + 0.22 * side + 0.08 * flow) * (0.05 + 0.75 * side * side) + ink(tone + 0.40) * pow(side, 8.0) * 0.6;
        back = mix(back, drapes, form);
    }
    back += ink(tone + 0.52) * hearth * (0.55 + 0.5 * kick * pulse);
    back *= 1.0 + 0.8 * uBackLayer;

    vec3 col = vec3(0.0);
    float clear = 1.0;
    vec3 lamp = normalize(vec3(-0.45, 0.65, -0.6));
    int most = int(clamp(uSteps * 0.56, 24.0, float(CU_STEPS)));
    // ---- the cloth -------------------------------------------------------------
    {
        float reach = 0.30 + 0.75 * gFold + gBillow * 1.4 + 0.8 * gLantern;
        float t = max((-reach - ro.z) / rd.z, 0.15), end = (reach - ro.z) / rd.z;
        float dt = (end - t) / float(most), last = 1.0, tl = t;
        vec3 p = ro;
        bool hit = false;
        vec3 g = vec3(0.0);
        int tap = -1;
        for (int i = 0; i < CU_STEPS + 9; i++) {
            vec2 e = vec2(0.0);
            if (tap < 0) p = ro + rd * t;
            if (tap >= 5) e = tap == 5 ? vec2(0.0) : (tap == 6 ? vec2(0.012, 0.0) : vec2(0.0, 0.012));
            float d = drape(p.xy + e) - p.z;
            if (tap >= 5) {
                if (tap == 5) g.z = d; else if (tap == 6) g.x = (d - g.z) / 0.012; else { g.y = (d - g.z) / 0.012; break; }
                tap++;
                continue;
            }
            if (tap >= 0) {
                // Between the last two looks the cloth was crossed: close in on it.
                if (d > 0.0) { tl = t; last = d; } else { end = t; g.x = d; }
                t = mix(tl, end, clamp(last / max(last - g.x, 1.0e-5), 0.1, 0.9));
                p = ro + rd * t;
                tap++;
                continue;
            }
            if (d < 0.0) {
                hit = true; tap = 0; end = t; g.x = d;
                t = mix(tl, end, clamp(last / max(last - d, 1.0e-5), 0.1, 0.9));
                p = ro + rd * t;
                continue;
            }
            last = d; tl = t;
            // Never a longer stride than is left to the cloth, nor so short that we do not get there.
            t += max(min(dt, 0.05 + 0.028 * t), 0.42 * d / (0.35 + abs(rd.z)));
            if (i >= most) break;
        }
        if (hit) {
        vec3 n = normalize(vec3(g.xy, -1.0));
        float nv = clamp(abs(dot(n, rd)), 0.12, 1.0);
        vec2 u = p.xy + 0.20 * vec2(p.z, 0.0);
        u += (0.03 + 0.10 * neonChaos()) * sin(2.3 * u.yx + gSway.zw);
        // How the gauzes shift against each other as the cloth turns from us.
        vec2 slip = (rd.xy - n.xy * dot(rd, n)) / nv;
        float foot = px * t / nv;
        float r = length(p.xy) - gRing;
        float ring = gRingOn * exp(-7.0 * r * r);
        float key = max(dot(n, lamp), 0.0);
        float fold = mix(1.0, smoothstep(0.15, 0.95, nv), clamp(uShadow, 0.0, 1.0));
        float weight = 0.30 * uFrontLayer;
        // Three gauzes, each a little behind the last and a little round from it.
        float third = clamp(0.35 * climb + form + 2.0 * uSpawn, 0.0, 1.0);
        // The great nets: what is left between any two of the gauzes, though no thread can be told from the next.
        float half_ = 0.5 * gTheta;
        vec2 g1 = rot(1.5707963 - half_) * (u * gKappa) + slip * 0.007 * fineK;
        vec2 g2 = rot(1.5707963 + half_) * (u * gKappa) + slip * 0.007 * fineK;
        float m1 = net(g1 + 0.6 * gSlide), m2 = net(g2 - 0.5 * gSlide.yx);
        float great = mix(m1, 0.5 * (m1 + m2) + 0.35 * m1 * m2, third);
        float open_ = smoothstep(-1.15, 0.1, great), heart = smoothstep(-0.8, 2.9, great);
        // The three sizes of hexagon, seven of each to one of the next; which one this is, so a note can light it.
        vec2 g0 = g1 + 0.6 * gSlide;
        vec3 hx = hexagon(g0), hy = hexagon(rot(0.3335) * g0 * 2.6457513), hz = hexagon(rot(0.6670) * g0 * 7.0);
        float id = mod(hx.y * 5.0 + hx.z * 3.0 + 120.0, 12.0), id2 = mod(hy.y * 7.0 + hy.z * 4.0 + 240.0, 12.0);
        float wide = foot * gKappa;
        float note = sndChroma(id);
        note = note * note * awake;
        float inside = smoothstep(0.2, 2.2, m1);
        float hue = tone + 0.22 + (0.04 + (0.10 + 0.30 * form) * uEscapeColor) * (id / 12.0 - 0.5) + 0.30 * heart;
        float pass = 1.0, thr = 0.0, glint = 0.0;
        vec3 cloth = vec3(0.0);
        float sharp = smoothstep(0.045, 0.013, foot) * smoothstep(-0.05, 0.35, k1);
        for (int j = 0; j < 3; j++) {
            float fj = float(j) - 1.0;
            float on = j == 2 ? third : 1.0;
            vec2 v = rot(fj * gTheta) * (u + slip * 0.007 * fj) * fineK;
            float s = net(v);
            s = mix(s, -0.5 * s, uFormula);
            float thread = mix(0.26, smoothstep(-0.62 + weight, -1.02 + weight, s), sharp) * on;
            // Its own net, when we are close.
            float close = smoothstep(0.008, 0.0025, foot) * clamp(1.6 * k1 + uFractal, 0.0, 1.0);
            if (close > 0.01) thread *= mix(1.0, 0.45 + 0.55 * smoothstep(0.6, -0.4, net(rot(0.3335) * v * 2.6457513 * 2.0)), close);
            float lay = pass * thread;
            vec3 own = ink(tone + 0.02 + 0.10 * fj + 0.16 * (heart - 0.4) + form * 0.3 * (id / 12.0 - 0.5));
            cloth += lay * own;
            pass *= 1.0 - 0.80 * thread;
            glint += thread * smoothstep(-0.9, -1.35, s) * sharp * on;
        }
        // The light behind, gathered in the great hexagons; in a lantern there is a light of its own.
        float lens = heart * heart;
        // Rings in the hexagons, hexagon within hexagon.
        float rings = 0.62 + 0.38 * cos(4.4 * great - 0.3 * mt);
        vec3 lightIn = back * (0.10 + 0.40 * open_) + ink(hue) * ((0.05 + 0.50 * open_ + 0.45 * lens) * rings + 0.9 * note * inside * pulse);
        lightIn += ink(hue) * form * (0.10 + 0.8 * lens * nv);
        float hang = 1.0 - form;
        lightIn = mix(back * (0.35 + 0.50 * heart) + ink(hue + 0.05 * (id2 / 12.0 - 0.5)) * (0.14 + 0.22 * heart + 0.9 * note * inside * pulse), lightIn, form);
        fold = mix(fold, fold * fold, 0.7 * hang);
        // Along the sides of the hexagons the three gauzes lie thread on thread, and shine.
        float l1 = smoothstep(0.16 + 1.2 * wide, 0.05, hx.x) + 0.35 * exp(-2.2 * hx.x);
        float l2 = smoothstep(0.20 + 3.2 * wide, 0.06, hy.x) * smoothstep(0.5, 0.15, wide * 2.6);
        float l3 = smoothstep(0.26 + 8.0 * wide, 0.08, hz.x) * smoothstep(0.6, 0.2, wide * 7.0) * clamp(2.0 * k1, 0.0, 1.6);
        vec3 c3 = lightIn * pass * mix(0.25, 1.0, fold);
        // The threads shine a little themselves, where the lamp finds them and where the light is.
        c3 += cloth * (0.10 + 0.55 * key * key + 0.12 * lens + 0.32 * ring + 0.35 * hats * lens) * mix(0.4, 1.0, fold);
        c3 += (ink(tone + 0.80 + 0.08 * sin(0.8 * p.x + gSway.y)) * l1 * (0.80 + 0.6 * bass * pulse) + ink(tone + 0.92) * l2 * (0.55 + 0.25 * third) * clamp(2.4 * k1, 0.0, 1.5) + ink(tone + 0.36) * l3 * (0.10 + 0.30 * third)) * hang * mix(0.25, 1.0, fold);
        c3 += ink(tone + 0.88) * l1 * 0.22 * fold * form;
        // The sheen of the cloth, down the back of every fold.
        c3 += ink(tone + 0.06) * pow(key, 6.0) * 0.55 * hang;
        c3 += ink(tone + 0.55) * glint * (0.05 + 0.6 * hats) * (0.2 + lens);
        c3 += ink(tone + 0.90) * pow(1.0 - nv, 3.0) * 0.40;
        c3 += ink(hue + 0.1) * ring * (0.04 + 0.22 * lens);
        // Far down the field it goes into the light.
        float haze = 1.0 - exp(-0.30 * max(t - 4.0, 0.0));
        c3 = mix(c3, back * 0.7, haze);
        col = c3;
        clear = 0.0;
        }
    }
    col += clear * back;

    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.12), 0.0);
    fragColor = vec4(neonFinish(col * neonGlow(), 1.25), 1.0);
}
