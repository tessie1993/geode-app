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

// Fluor Orb: Hoberman's expanding sphere in blacklight, with the same sphere on every hub, and on every hub of those.
//
// Fractal family: scissor linkages on the great circles of the icosahedral group. Two bent bars pinned where they cross make a
// scissor; ten round a corner to corner arc, and all of them open by one angle, so the ball goes from a tight burr to a wide
// airy cage while every hub only moves straight out or in. On a hub sits a sphere a quarter as large that opens while the great
// one shuts. The corner of the cage slides over its triangle, so six circles become truncated balls and many-sided ones.
// Behind it all is the same figure once more, folded into itself, as wide as the sky.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       opens the scissors of the great ball, and the small ones shut
//   kick       a shell of light runs outward from the heart through bars and sky, and springs every orb it passes
//   snare      wrings the ball about its axis, and it swings back
//   notes      each lights one of the twelve sides
//   mids       turn the whole and wring it slowly; hats run as sparks along the tubes
//   build      bar by bar: orbs unfold on the hubs, orbs on their hubs, the ball at the heart swells, all draws tight
//   drop       it bursts open past us and we are inside: the great cage overhead hung with open orbs, a smaller ball at its heart
//   section    the colours, and which cage it is
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Spring, TEXTURE Tube light, FLOW Breath, TONE Phosphor, BUILD Orbs, SPACE Burst
//
// Morph takes us inside, Formula slides the cage's corners, Warp wrings it, Turbulence bends the tubes, Spawn swells the ball
// at the heart, Fractal the orbs of the orbs, Front layer the girth of the tubes, Back layer the sky, Soft shadows the dark
// within, Escape colour the hue from one generation to the next, Detail the search.
//
// The bars of the first cage keep their length exactly, the others' stretch a little. Written from the geometry; own code.

#define OR_TAU 6.2831853
#define OR_STEPS 88
#define OR_INKS 8

const vec3 OR_N = vec3(-0.5, -0.8090170, 0.3090170);   // the third mirror; the others are x = 0 and y = 0

vec3 gInk[OR_INKS];
vec3 gV;            // the corner of the cage in its triangle,
vec3 gM[3];         // and the middles of the edges that leave it, one to each mirror
vec3 gX[3];         // half way between: where the bars cross
vec3 gB[3];         // the plane that parts one half from the other
float gLen[3];
vec2 gSize;         // the great ball and the one at its heart
vec2 gOpen;         // how far each is open, 0..1
vec2 gOrbs;         // how large the orbs on the hubs, and those on theirs
float gTube;
float gWring;
float gRing;        // the shell of light: where, and how strong
float gRingOn;
float gBend;
vec3 gEye;
mat3 gTurn;

// What the last look saw: which ball, which generation, and where along its bar.
vec3 gWho;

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

/** Into the one triangle of the hundred and twenty. */
vec3 fold(vec3 p) {
    for (int i = 0; i < 5; i++) {
        p.xy = abs(p.xy);
        p -= 2.0 * min(dot(p, OR_N), 0.0) * OR_N;
    }
    p.xy = abs(p.xy);
    return p;
}

/** Where a scissor's joints stand when it is open by e: the middle, and half of the way from the inner to the outer. */
vec2 joints(float e) {
    float a = mix(0.36, 1.42, clamp(e, 0.0, 1.0));
    return vec2(sin(a), 0.1583844 * cos(a));
}
float shellAt(float r) {
    float s = r - gRing;
    return gRingOn * exp(-9.0 * s * s);
}

/** How far a point is from a bar, and where along it. */
vec2 bar(vec3 p, vec3 a, vec3 b) {
    vec3 ab = b - a, ap = p - a;
    float h = clamp(dot(ap, ab) / dot(ab, ab), 0.0, 1.0);
    return vec2(length(ap - ab * h), h);
}

float map(vec3 p) {
    vec3 at = p;
    p = gTurn * p;
    float rp = length(p);
    p.xz = rot(gWring * p.y) * p.xz;
    p += gBend * sin(3.0 * p.yzx + gWring);
    float slim = smoothstep(0.15, 1.1, length(at - gEye));
    float lit = shellAt(rp), d = 1.0e3;
    for (int b = 0; b < 2; b++) {
        float size = b == 0 ? gSize.x : gSize.y;
        float e = (b == 0 ? gOpen.x : gOpen.y) + 0.04 * lit;
        vec2 J = joints(e);
        float reach = (J.x + J.y) * size, bump = 1.35 * size * gOrbs.x;
        if (b == 1 && rp - reach - bump > d) break;
        // From outside, the ball is as far as its outermost orb.
        if (rp - reach - bump > 0.5) { d = min(d, rp - reach - bump); continue; }
        vec3 q = p;
        float s = size, open_ = e;
        for (int g = 0; g < 3; g++) {
            q = fold(q);
            float o = J.x + J.y, i = J.x - J.y;
            float w = gTube * (g == 0 ? 1.0 : (g == 1 ? 0.27 : 0.11)) * (b == 0 ? 1.0 : 0.62) * mix(0.35, 1.0, slim);
            // The orbs are always the plain cage of six circles, one scissor to an edge.
            vec3 V = g == 0 ? gV : vec3(0.0, 0.0, 1.0);
            if (g > 0) {
                vec3 X = vec3(0.1624598, 0.2628656, 1.0) * J.x * s;
                vec2 u = bar(q, V * o * s, X), v = bar(q, V * i * s, X);
                float hu = u.x < v.x ? u.y : 2.0 - v.y;
                float t = min(u.x, v.x) - w;
                float pin = length(q - V * o * s) - (g == 1 ? 2.2 : 2.6) * w;
                if (pin < t) { t = pin; hu = 3.0; }
                if (t < d) { d = t; gWho = vec3(float(b), float(g), hu); }
            }
            for (int k = 0; k < 3; k++) {
                if (g > 0 || gLen[k] < 0.03) continue;
                // The arc from the corner to the edge's middle is one scissor: its two halves are alike.
                vec3 c = q - 2.0 * min(dot(q, gB[k]), 0.0) * gB[k];
                vec3 X = gX[k] * J.x * s;
                vec2 u = bar(c, gV * o * s, X), v = bar(c, gV * i * s, X);
                float hu = u.x < v.x ? u.y : 2.0 - v.y;
                float t = min(u.x, v.x) - w;
                // The pin at the joints.
                float pin = length(c - gV * o * s) - 1.9 * w;
                if (pin < t) { t = pin; hu = 3.0; }
                if (t < d) { d = t; gWho = vec3(float(b), float(g), hu); }
            }
            // On to the orb on the hub, which is open when its parent is shut.
            float sz = (g == 0 ? gOrbs.x : gOrbs.y) * (g == 0 ? size : s);
            if (sz < 0.012 || g == 2) break;
            q -= V * o * s;
            open_ = clamp(1.05 - 0.75 * open_ + 0.18 * lit, 0.0, 1.0);
            J = joints(open_) * vec2(1.0, 2.0514622);
            float away = length(q) - (J.x + J.y) * sz * (g == 0 ? 1.0 + 1.3 * gOrbs.y : 1.0);
            if (away > min(d, 0.35 * sz + 0.02)) { d = min(d, max(away, 0.02)); break; }
            s = sz;
        }
    }
    return max(d * 0.86, 0.22 - length(at - gEye));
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

    float tone = 0.66 * (k3 - 0.5) + 0.14 * sect + 0.015 * bars + 0.10 * drop + 0.04 * SND_CHORD_HUE;
    // Fluorescent dyes on violet dark.
    vec3 jewel[OR_INKS] = vec3[OR_INKS](
        vec3(0.12, 1.00, 0.30), vec3(0.62, 1.00, 0.06), vec3(1.00, 0.74, 0.04), vec3(1.00, 0.30, 0.10),
        vec3(1.00, 0.06, 0.46), vec3(0.72, 0.10, 1.00), vec3(0.20, 0.22, 1.00), vec3(0.00, 0.74, 0.96));
    for (int i = 0; i < OR_INKS; i++) gInk[i] = neonPal(jewel[i], float(i) / float(OR_INKS));

    float in_ = clamp(drop + neonForm(), 0.0, 1.0);
    float s1 = smoothstep(0.0, 1.0, climb), s2 = smoothstep(0.8, 1.9, climb), s3 = smoothstep(1.8, 3.0, climb), s4 = smoothstep(2.8, 4.2, climb);
    // Which cage: the corner slides from the crossing of two circles toward the axes of three and of five.
    float slide = clamp(0.30 * (0.5 + 0.5 * sin(0.45 * bars + 1.3 * sect)) * (1.0 - 0.95 * s1) + uFormula, 0.0, 1.0);
    float lean = 0.5 + 0.5 * sin(0.31 * bars + 2.0 * sect);
    const vec3 V3 = vec3(0.0, 0.3568221, 0.9341724), V5 = vec3(0.5257311, 0.0, 0.8506508);
    gV = normalize(vec3(0.0, 0.0, 1.0) * (1.05 - slide) + V3 * slide * mix(0.25, 1.1, lean) + V5 * slide * mix(1.1, 0.25, lean) * 0.8);
    for (int k = 0; k < 3; k++) {
        vec3 n = k == 0 ? OR_N : (k == 1 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0));
        vec3 M = normalize(gV - dot(gV, n) * n), mid = normalize(gV + M);
        gM[k] = M;
        gLen[k] = length(gV - M);
        gX[k] = mid / max(dot(mid, gV), 0.2);
        gB[k] = normalize(gV - M + 1.0e-6);
    }
    float breath = 0.5 + 0.5 * sin(0.80 * bars + 0.30 * bt);
    float wide = mix(0.52 + 1.0 * (k2 * (breath - 0.5)) + 0.13 * pulse * (bass - 0.4) + 0.12 * s1 - 0.42 * s4, 0.74 + 0.36 * k2 * (breath - 0.5) + 0.05 * pulse * (bass - 0.4), in_);
    gOpen = vec2(clamp(wide, 0.03, 1.0), clamp(1.0 - 0.8 * wide * (1.0 - in_) - in_ * (0.45 + 0.7 * k2 * (breath - 0.5)), 0.05, 1.0));
    gSize = vec2(mix(1.75, mix(2.7, 4.2, k5), in_), mix(0.62 + 0.36 * s3, 1.05, in_) * (1.0 + 0.5 * uSpawn));
    gOrbs = vec2(mix(0.10, 0.19, max(s1, 0.9 * in_)) * (1.0 - 0.42 * slide) * (0.62 + 0.45 * clamp(wide, 0.0, 1.0)) * mix(0.0, 1.7, sqrt(k4) * 0.83), (0.02 + 0.115 * max(s2, in_) + 0.12 * uFractal) * smoothstep(0.1, 0.5, k4) * mix(0.8, 1.3, k4));
    gTube = 0.0210 * (1.0 + 0.5 * uFrontLayer) * mix(1.0, 1.35, in_);
    gWring = 0.35 * sin(0.37 * bars) * k2 + 0.8 * neonFlow() + 0.085 * pulse * snare + 0.10 * pulse * (mids - 0.4);
    gBend = 0.03 * neonChaos();
    gRing = mix(0.1, 5.0, 1.0 - sqrt(kick));
    gRingOn = pulse * smoothstep(0.02, 0.60, kick);

    // The ball turns; the eye goes round it, and at the drop it is let in.
    float ta_ = 0.10 * mt + 0.16 * bars, tb = 0.55 + 0.35 * sin(0.21 * bars);
    mat2 ra = rot(ta_), rb = rot(tb);
    gTurn = mat3(1.0);
    for (int c = 0; c < 3; c++) {
        vec3 v = c == 0 ? vec3(1.0, 0.0, 0.0) : (c == 1 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
        v.xz = ra * v.xz; v.yz = rb * v.yz;
        gTurn[c] = v;
    }
    float narrow = smoothstep(0.42, 1.0, uSceneView.x);
    float go = 0.35 * bars + 0.5 * sect, high = 0.45 * sin(0.39 * bars + 1.0);
    float dist = mix((3.0 + 0.55 * sin(0.7 * bars) + 0.35 * s1 - 0.95 * s4) * mix(1.25, 1.0, narrow) * mix(0.82, 1.22, k5), (1.95 + 0.25 * sin(0.6 * bars)) * mix(0.75, 1.25, k5), in_);
    vec3 ro = dist * vec3(sin(go) * cos(high), sin(high), cos(go) * cos(high));
    vec3 to = vec3(0.45 * sin(0.33 * bars + 1.0), 0.35 * cos(0.41 * bars), 0.0) * mix(1.0, 2.0, in_);
    vec3 fw = normalize(to - ro);
    float roll = 0.4 * sin(0.29 * bars);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw)), up = cross(fw, rt);
    float focal = uCamFocal * mix(0.86, 0.50, in_) * (1.0 + 0.12 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);
    gEye = ro;

    int most = int(clamp(uSteps * 0.8, 40.0, float(OR_STEPS)));
    float t = 0.2;
    vec3 halo = vec3(0.0), n = vec3(0.0), at = ro, who = vec3(0.0);
    int tap = 0;
    bool look = false, hit = false;
    float gen = 0.09 + 0.16 * uEscapeColor;
    for (int j = 0; j < OR_STEPS + 4; j++) {
        vec3 e = vec3(0.0), p = ro + rd * t;
        if (look) {
            e = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
            p = at + e * (0.5 * px * t + 0.0008);
        }
        float d = map(p);
        if (!look) {
            if (j >= most) break;
            float r = length(p);
            halo += ink(tone + gen * gWho.y + 0.42 * gWho.x) * min(d, 0.25) * exp(-22.0 * d) * (1.0 + 0.9 * shellAt(r)) * exp(-0.12 * t);
            if (d > 0.55 * px * t + 0.0003) {
                t += d;
                if (t > 9.0) break;
                continue;
            }
            at = p; who = gWho; look = true; hit = true;
            continue;
        }
        n += e * d;
        if (++tap > 3) break;
    }

    // ---- the sky: the same cage folded into itself, as wide as can be ----------------------------------
    vec3 sky;
    {
        vec3 v = gTurn * rd;
        v += 0.10 * sin(2.3 * v.yzx + vec3(0.17 * mt, 1.0 - 0.13 * mt, 0.11 * mt)) * (1.0 + 2.0 * neonFlow());
        v = normalize(v);
        float flow = 0.5 + 0.5 * sin(2.6 * v.x + 2.0 * sin(2.1 * v.y + 0.15 * mt) + 1.7 * v.z);
        float mid = acos(clamp(dot(rd, normalize(-ro)), -1.0, 1.0));
        float ring = gRingOn * exp(-14.0 * pow(mid - 0.35 * gRing, 2.0));
        sky = ink(tone + 0.70 + 0.10 * flow) * (0.020 + 0.075 * flow * flow);
        float amp = 1.0, w = px;
        for (int j = 0; j < 4; j++) {
            v = fold(v);
            float line = 1.0e3;
            for (int k = 0; k < 3; k++) {
                if (gLen[k] < 0.03) continue;
                vec3 c = normalize(cross(gV, gM[k]));
                line = min(line, abs(dot(v, c)));
            }
            line *= amp;
            float hub = length(v - gV * dot(v, gV)) * amp;
            float fade = smoothstep(0.35, 0.08, w / amp * 6.0);
            vec3 own = ink(tone + 0.62 + 0.11 * float(j) + 0.06 * flow);
            sky += own * fade * (smoothstep(1.6 * w + 0.003 * amp, 0.0, line) * 0.50 + 0.10 * amp * exp(-line * 26.0 / amp)) * (0.55 + 0.8 * ring);
            sky += own * fade * exp(-hub * 30.0 / amp) * 0.35 * (1.0 + 2.0 * ring);
            // On to the next: about the corner, two and a half times as small.
            v = (v - gV * 0.80) * 2.4;
            amp /= 2.4;
        }
        sky *= (1.0 + 0.8 * uBackLayer) * mix(1.0, 0.75, in_);
    }
    vec3 col = sky;
    if (hit) {
        n = normalize(n + 1.0e-6);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0), r = length(at);
        vec3 side = gTurn * at / max(r, 1.0e-3);
        // Which of the twelve sides this is, for the notes.
        float best = -2.0, id = 0.0;
        for (int k = 0; k < 6; k++) {
            float s = (k & 1) == 0 ? 1.0 : -1.0;
            vec3 a = k < 2 ? vec3(0.5257311 * s, 0.0, 0.8506508) : (k < 4 ? vec3(0.0, 0.8506508, 0.5257311 * s) : vec3(0.8506508, 0.5257311 * s, 0.0));
            float c = dot(side, a);
            if (abs(c) > best) { best = abs(c); id = float(k) + (c < 0.0 ? 6.0 : 0.0); }
        }
        float note = sndChroma(id);
        note = note * note * awake;
        float lit = shellAt(r);
        float hue = tone + gen * who.y + 0.42 * who.x + 0.05 * sin(2.0 * side.y + 3.0 * side.x);
        vec3 own = ink(hue);
        own *= mix(own, vec3(1.0), 0.35);
        float h = who.z, pin = step(2.5, h);
        // Light runs along the tubes: a lamp in every bar, wound with a finer one.
        float fine = smoothstep(0.5, 0.12, px * t / (gTube * (who.y < 0.5 ? 1.0 : 0.4)));
        float run = 0.5 + 0.5 * cos(OR_TAU * (2.0 * h - 0.5 * mt));
        float coil = 0.5 + 0.5 * cos(OR_TAU * 9.0 * h + 3.0 * atan(dot(n, up), dot(n, rt)));
        coil = mix(0.6, coil, fine * clamp(1.6 * k1, 0.0, 1.0) * (1.0 - pin));
        float core = pow(ndv, mix(1.2, 3.2, k1));
        vec3 c = own * (0.10 + 0.95 * core * (0.35 + 0.65 * coil));
        c += mix(own, vec3(1.0), 0.45) * pow(ndv, 9.0) * (0.22 + 0.35 * pin + 0.4 * lit);
        c += own * (0.9 * note + 0.65 * lit) * (0.3 + 0.7 * ndv);
        c += mix(own, vec3(1.0), 0.3) * pow(run, 10.0) * (0.12 + 0.9 * hats) * ndv;
        c += ink(hue + 0.35) * pow(1.0 - ndv, 2.5) * 0.30;
        // Dimmer behind and within, so the near side stands before the far one.
        float back = smoothstep(-0.7, 0.8, dot(side, gTurn * normalize(ro)) * (in_ > 0.5 ? -1.0 : 1.0));
        float deep = mix(1.0, mix(0.22, 1.0, back), clamp(1.4 * uShadow, 0.0, 1.0) * (1.0 - in_) * (1.0 - who.x));
        c *= deep * exp(-0.10 * max(t - 2.0, 0.0));
        col = c;
    }
    col += halo * (0.60 + 0.15 * kick * pulse) * mix(0.5, 1.5, k1);
    // The heart.
    float mid = length(cross(rd, -ro)) * step(0.0, -dot(rd, ro));
    col += ink(tone + 0.42) * exp(-5.5 * mid / gSize.y) * (hit && t < dist - 0.3 ? 0.05 : 0.30) * (0.7 + 0.8 * kick * pulse);
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.28), 0.0);
    fragColor = vec4(neonFinish(col * neonGlow(), 1.3), 1.0);
}
