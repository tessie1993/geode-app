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
//#include lib_truchet

// Truchet Flow: a crystal mountain that never repeats, with rivers of light running down the only way through.
//
// Fractal family: the Penrose tiling of kites and darts, all its inflations at once. Cut the tiles as Penrose does and
// they are smaller kites and darts, 1.618 times smaller, without end. Every size stands here as a roof on each tile,
// and the roofs are stacked into one land. Two curves cross the tiles, one cutting every long edge and one every short
// one: each closes on itself, sooner or later, and they are the river beds.
//
// The tiling about its middle is the same as itself 2.618 times larger, so the land can well up at the summit for ever,
// and the kites and darts swell into bigger ones as they come down. The land is a spire, a plain, or a well, by one
// number.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       its clock makes the land well up; its swing raises the roofs
//   kick       a flood runs down every river at once, from the summit to the rim of the world
//   mids       the bends of the rivers grow wide and narrow, so loops join and part
//   snare      wrings the whole land about its summit, and it swings back
//   notes      light the kites and the darts, each size its own note
//   spectrum   how much water each river carries, lows at the foot, highs at the summit
//   hats       spray on the crests
//   build      each bar the tiles swell a size larger and the spire climbs
//   drop       the spire falls through itself: a well of stars within stars, and we go down it
//   section    the colours, and which way the land is wound
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Flood, TEXTURE Tile sizes, FLOW Winding, TONE Minerals, BUILD Well to spire, SPACE Distance
//
// Morph swells the tiles, Warp bends the land, Turbulence shakes the streams, Twist wrings the view, Spawn widens the
// rivers, Fractal sharpens the smallest roofs, Front layer raises the land, Back layer the sky. Detail is the walk.
//
// Kites and darts and the two curves are Penrose's and Conway's geometry, public; the code was written from scratch.

#define TF_TAU 6.2831853
#define TF_PHI 1.61803399
#define TF_STEPS 100
#define TF_INKS 12
#define TF_LEVELS 9

vec3 gInk[TF_INKS];
float gT;
float gWell;      // how far the land has welled up, in natural log of the radius
float gSteep;     // slope at the summit: above 0 a well, below 0 a spire
float gBowl;
float gWind;      // log spiral
float gHigh;      // height of the roofs
float gSizes;     // which sizes are the tall ones
float gFine;
vec2 gBend;       // where the two curves cross the long and the short edges
float gWide;
float gWarpA;
vec3 gFlood;      // place, height, 1/width
// what land() met
float gRiver;     // distance to the nearest river's middle, in its own tile
float gRun;       // along it, 0..1 over one tile
float gRiverSize;
float gKind;      // 1 kite, 0 dart
float gEdge;
float gFar;       // log radius
float gRank;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

float side(vec2 p, vec2 a, vec2 b) { return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x); }

float edge(vec2 p, vec2 a, vec2 b) { vec2 e = normalize(b - a); return abs(e.x * (p.y - a.y) - e.y * (p.x - a.x)); }

/** The land over a point of the plane whose log radius is u and whose direction is d: how high, the radius being 1. */
float land(float u, vec2 d, float px) {
    // The fold into a tenth of the turn, and the radius into one inflation of the inflation.
    float a = atan(d.y, d.x) + gWind * u;
    const float W = TF_TAU / 5.0;
    a = abs(a - W * floor(a / W + 0.5));
    const float L2 = 0.96242365;
    float x = u - gWell;
    float n = floor(x / L2);
    float r = exp(x - n * L2);
    vec2 p = r * vec2(cos(a), sin(a));
    const float S = 1.7;
    float kite = 1.0;
    vec2 A = S * TF_PHI * vec2(0.80901699, 0.58778525), B = vec2(0.0), C = vec2(S * TF_PHI, 0.0);
    float size = S / r;
    float h = 0.0;
    float most = 0.0;
    gRiver = 1.0; gRun = 0.0; gRiverSize = 0.3; gEdge = 1.0; gKind = 1.0; gRank = 0.0;
    float river = 0.0;
    for (int i = 0; i < TF_LEVELS; i++) {
        float show = smoothstep(0.62, 0.42, size) * smoothstep(0.5 * px, 2.5 * px, size) * smoothstep(gFine * 0.5, gFine, size);
        if (show > 0.0) {
            float inv = 1.0 / (size * r);
            float e = kite > 0.5 ? min(edge(p, A, B), edge(p, A, C)) : min(edge(p, A, C), edge(p, A, B));
            e *= inv;
            float roof = min(e, 0.30);
            // Which sizes stand tall slides with the music.
            float tall = exp(-2.2 * abs(log(size / gSizes)));
            h += show * size * roof * (0.22 + 1.0 * tall) * (kite > 0.5 ? 1.0 : 0.65);
            // The two curves: about the tip and about the blunt corner of either tile.
            vec2 k1 = kite > 0.5 ? B : C, k2 = kite > 0.5 ? C : B;
            float r1 = kite > 0.5 ? gBend.x : TF_PHI - gBend.x;
            float r2 = kite > 0.5 ? gBend.y : 1.0 - gBend.y;
            float l1 = length(p - k1) * inv, l2 = length(p - k2) * inv;
            float c1 = abs(l1 - r1), c2 = abs(l2 - r2);
            float c = min(c1, c2 * 1.5);
            float bed = show * smoothstep(0.15 * gWide, 0.03, c) * smoothstep(0.08, 0.2, size);
            h -= bed * size * 0.09 * (0.3 + tall);
            float want = bed * (0.1 + tall * tall);
            if (want > river) {
                river = want;
                gRiver = c;
                gRiverSize = size;
                vec2 q = c1 < c2 * 1.5 ? p - k1 : p - k2;
                vec2 ax = normalize(kite > 0.5 ? C - B : B - C) * (c1 < c2 * 1.5 ? 1.0 : -1.0);
                float an = atan(abs(ax.x * q.y - ax.y * q.x), dot(ax, q));
                gRun = an * (kite > 0.5 ? 1.0 : -1.0);
            }
            if (tall * show > most) { most = tall * show; gKind = kite; gEdge = e; gRank = float(i) - 2.0 * n; }
        }
        if (kite > 0.5) {
            vec2 Q = A + (B - A) / TF_PHI, R = B + (C - B) / TF_PHI;
            float in_ = side(C, A, R);
            if (side(p, A, R) * in_ >= 0.0) { B = A; A = C; C = R; }
            else if (side(p, R, Q) * side(B, R, Q) >= 0.0) { A = R; C = B; B = Q; kite = 0.0; }
            else { B = A; A = Q; C = R; }
        } else {
            vec2 P = C + (A - C) / TF_PHI;
            if (side(p, B, P) * side(A, B, P) >= 0.0) { C = A; A = B; B = P; }
            else { A = P; vec2 t = B; B = C; C = t; kite = 1.0; }
        }
        size /= TF_PHI;
    }
    return h;
}

/** The land's own shape without its tiles: its height at radius r, and in y the log radius as the tiling has it. */
vec2 lie(float r) {
    const float R0 = 1.9;
    float s = sqrt(1.0 + 0.8 * gSteep * gSteep);
    float z = gSteep * R0 * r / (r + R0) + gBowl * r * r;
    return vec2(z, log(r) + (s - 1.0) * log(r / (r + R0)));
}

float map(vec3 p, float px) {
    p.xz += gWarpA * sin(0.7 * p.zx + 0.4 * p.y + vec2(0.3, -0.27) * gT);
    float r = max(length(p.xz), 1.0e-3);
    vec2 l = lie(r);
    float slope = gSteep * 3.61 / ((r + 1.9) * (r + 1.9)) + 2.0 * gBowl * r;
    float lean = 1.0 / sqrt(1.0 + slope * slope);
    float d = (p.y - l.x) * lean;
    gFar = l.y;
    if (d > 0.42 * r * gHigh + 0.1) return d - 0.36 * r * gHigh;
    float f = l.y - gFlood.x;
    float h = land(l.y, p.xz / r, px / r) * gHigh * (1.0 + gFlood.y * exp(-f * f * gFlood.z));
    return (d - h * r) * 0.38;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0 * clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0));
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0));
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0));
    float bass = clamp(SND_BASS_ATT - 1.0, -1.0, 1.0) * uSoundDrive;
    float mids = clamp(SND_MID_ATT - 1.0, -1.0, 1.5) * uSoundDrive;
    float treb = clamp(SND_TREBLE_ATT - 1.0, -1.0, 1.5) * uSoundDrive;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.4);
    float drop = SND_IN_DROP;
    float climb = SND_IN_BUILD * (1.0 - exp(-0.4 * SND_CLIMB));
    float part = SND_SECTION_GLIDE;
    float hue = 0.35 + 0.035 * bars + 0.23 * part + 0.30 * drop + 0.7 * (k3 - 0.5);
    for (int i = 0; i < TF_INKS; i++) gInk[i] = pal(float(i) / float(TF_INKS));

    gT = uSoundTimeSped.y;
    gWell = 0.10 * uSoundTimeSped.x + 0.07 * bars;
    gSteep = mix(-2.3 - 0.9 * sin(0.9 * bars + 0.4) - 0.9 * climb, 2.4, drop) - 6.0 * (k4 - 0.5) * (1.0 - 1.5 * drop);
    gBowl = 0.030;
    gWind = 0.42 + 0.22 * sin(0.4 * bars + part) + 0.10 * snare * pulse + 4.0 * (k2 - 0.5) + 0.3 * uTwist;
    gHigh = mix(0.72, 0.95, drop) * (1.0 + 0.22 * bass * pulse + 0.4 * uFrontLayer) * (1.0 + 0.3 * climb);
    gSizes = 0.26 * exp(0.35 * sin(0.45 * bars + 1.0) + 0.75 * climb - 0.25 * drop - 1.7 * (k1 - 0.5) + 0.5 * uMorph);
    gFine = mix(0.12, 0.02, k1) / (1.0 + uFractal);
    gBend = vec2(0.80 + 0.13 * sin(0.37 * bars) + 0.05 * mids * pulse, 0.42 + 0.12 * sin(0.53 * bars + 2.0));
    gWide = 1.0 + 0.6 * uSpawn;
    gWarpA = 0.04 + 0.08 * k2 + 0.35 * uWarp;
    gFlood = vec3(mix(1.6, -3.0, kick), 0.35 * pulse * smoothstep(0.0, 0.3, kick), 3.0);

    // ---- the eye ----
    float yaw = 0.35 * bars + 0.5 * sin(0.3 * bars) + CAM_SPIN_UNIT * 8.0 * (uCamTravel - uTime);
    float lift = mix(0.46 + 0.34 * sin(1.1 * bars), 1.12 + 0.10 * sin(0.6 * bars), drop);
    float dist = mix(3.0, 7.0, k5) * (1.0 + 0.24 * sin(0.8 * bars + 2.0) + 0.10 * climb) * (1.0 - 0.3 * uCamDolly);
    dist = mix(dist, 0.62 * dist, drop) / pow(clamp(uSceneView.x, 0.3, 1.0), 0.5);
    vec3 aim = vec3(0.0, mix(0.95 * gSteep, 0.9 * min(gSteep, 1.2), drop), 0.0);
    if (gSteep > 0.0) aim.y *= 0.8;
    vec3 ro = aim + dist * vec3(sin(yaw) * cos(lift), sin(lift), -cos(yaw) * cos(lift));
    float under = lie(length(ro.xz)).x + 0.75 - ro.y;
    ro.y += 0.5 * (under + sqrt(under * under + 0.2));
    aim += (1.0 - drop) * 0.9 * sin(0.7 * bars + 0.5) * vec3(cos(yaw), 0.0, sin(yaw));
    vec3 fw = normalize(aim - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    mat3 cam = mat3(rt, cross(fw, rt), fw);
    uv = turn(0.15 * sin(0.41 * bars) + 0.4 * drop * sin(0.45 * bars)) * uv;
    vec3 rd = normalize(cam * (uCamBasis * vec3(uv, uCamFocal)));
    float pixel = 1.0 / (uCamFocal * uResolution.y * 0.5);

    float n = min(uSteps * 1.05, float(TF_STEPS)), used = 0.0;
    float t = 0.05;
    bool hit = false;
    vec3 at = vec3(0.0), nor = vec3(0.0);
    vec4 a0 = vec4(0.0), a1 = vec4(0.0);
    int tap = -1;
    for (int i = 0; i < TF_STEPS + 4; i++) {
        vec3 kk = tap == 0 ? vec3(1.0, -1.0, -1.0) : tap == 1 ? vec3(-1.0, -1.0, 1.0) : tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
        float eps = max(1.0 * pixel * t, 0.001);
        if (tap < 0 && (t > 16.0 || used > n)) break;
        vec3 p = tap < 0 ? ro + rd * t : at + kk * eps;
        float d = map(p, pixel * t);
        if (tap >= 0) {
            nor += kk * d;
            if (++tap > 3) break;
            continue;
        }
        if (d < 0.6 * pixel * t + 0.0004) {
            hit = true;
            at = p;
            a0 = vec4(gRiver, gRun, gRiverSize, gKind);
            a1 = vec4(gEdge, gFar, gRank, 0.0);
            tap = 0;
            continue;
        }
        used += 1.0;
        t += d;
    }

    // ---- the sky: the same tiling seen from under it ----
    vec3 s = growBackdrop(rd, 0.3);
    vec2 w = s.xz / (0.35 + abs(s.y));
    w += 0.18 * sin(2.1 * w.yx + vec2(0.4, -0.3) * gT);
    float lw = max(length(w), 0.02);
    vec3 sky = ink(hue + 0.5 + 0.08 * sin(3.0 * w.x + gT * 0.3)) * 0.10;
    if (!hit) {
        gFlood.y = 0.0;
        float sh = land(log(lw), w / lw, pixel * 3.0);
        float l = smoothstep(0.14, 0.02, gRiver);
        sky += ink(hue + 0.55 + 0.05 * gRank) * (0.9 * sh + 0.25 * smoothstep(0.03, 0.0, gEdge));
        sky += ink(hue + 0.12) * l * (0.10 + 0.5 * pow(0.5 + 0.5 * cos(TF_TAU * (gRun * 0.8 - 0.8 * gT)), 4.0));
    }
    vec3 col = sky;
    if (hit) {
        nor = normalize(nor + 1.0e-9);
        float r = length(at.xz);
        float occ = clamp(1.15 - 0.8 * used / n, 0.15, 1.0);
        vec3 key = normalize(vec3(rt.x * -0.6, 0.75, rt.z * -0.6) - 0.25 * fw);
        float dif = clamp(0.5 + 0.5 * dot(nor, key), 0.0, 1.0);
        dif *= dif;
        float note = sndChroma(mod(5.0 * a1.z + 4.0 * a0.w, 12.0));
        float h = hue + 0.30 * a0.w + 0.07 * a1.z + 0.06 * sin(1.4 * a1.y + 0.3 * gT);
        vec3 base = ink(h);
        // Strata: the roof's own level lines.
        float strata = 0.5 + 0.5 * cos(TF_TAU * a1.x * 16.0);
        strata = mix(0.5, strata, smoothstep(0.05, 0.01, pixel * t / (a0.z * r)));
        base = mix(base, ink(h + 0.10) * 0.55, 0.65 * strata);
        col = base * (0.05 + 0.80 * dif * dif + 0.12 * dif) * occ;
        col += base * note * note * 0.5 * occ;
        col += ink(h + 0.45) * smoothstep(0.035, 0.0, a1.x) * (0.25 + 0.7 * hat);
        vec3 ref = reflect(rd, nor);
        col += mix(ink(h + 0.2), vec3(1.0), 0.5) * pow(clamp(dot(ref, key), 0.0, 1.0), 20.0) * (0.35 + 0.5 * hat) * occ;
        // The river: water, and light running in it.
        float wet = smoothstep(0.075 * gWide, 0.045 * gWide, a0.x);
        float f = a1.y - gFlood.x;
        float flood = pulse * smoothstep(0.0, 0.3, kick) * exp(-2.0 * f * f);
        float band = min(sndSpectrum(clamp(0.45 - 0.16 * a1.y, 0.03, 0.9)), 1.0);
        float run = a0.y / 1.2566 - 1.26 * gT - 0.5 * bars + uTurbulence * sin(3.0 * a1.y - gT);
        float pack = pow(0.5 + 0.5 * cos(TF_TAU * run + 2.0 * sin(2.0 * a0.x)), 3.0);
        vec3 water = ink(hue + 0.62 + 0.12 * pack) * (0.45 + 1.4 * pack * (0.5 + band) + 1.8 * flood);
        water += vec3(1.0, 0.95, 0.85) * smoothstep(0.02, 0.0, a0.x) * (0.15 + 0.6 * pack);
        col = mix(col, water, wet * 0.92);
        col += ink(hue + 0.62) * smoothstep(0.22, 0.05, a0.x) * (1.0 - wet) * (0.12 + 0.35 * pack + 0.5 * flood);
        float fres = pow(1.0 - clamp(-dot(nor, rd), 0.0, 1.0), 3.0);
        col += ink(hue + 0.75) * fres * 0.30 * occ;
        col = mix(col, ink(hue + 0.5) * 0.20, 1.0 - exp(-0.0007 * t * t * t));
    }
    // The source, at the summit or at the bottom of the well.
    vec3 src = vec3(0.0, 0.05, 0.0) - ro;
    float hq = length(cross(rd, src));
    col += ink(hue + 0.66) * (0.02 / (0.02 + hq * hq)) * (0.5 + 0.35 * bass * pulse + 0.5 * drop);

    col *= 1.0 - 0.5 * dot(vUv - 0.5, vUv - 0.5);
    col = max(mix(vec3(dot(col, vec3(0.3, 0.6, 0.1))), col, 1.18), 0.0) * 1.7;
    col = col / (1.0 + 0.55 * col);
    fragColor = vec4(grade(col), 1.0);
}
