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
//#include lib_shapes

// Chrome Nebula: liquid chrome drawn out along the vortices of a gas that never stops folding.
//
// Fractal family: the ABC flow (Arnold, Beltrami, Childress), u = (A sin z + C cos y, B sin x + A cos z, C sin y + B cos x).
// It runs along its own whirl everywhere. Three sets of vortices cross in it without touching, one along each axis, and
// between them the paths are chaotic. Chrome gathers in the vortices: their axes are the flow's own, bent into helices by
// the two other swirls (tubes(), solved to first order). Round each runs a coil of thinner tubes, and round each of those a
// coil of thinner ones still. The gas is the chaos: every point of it is carried back along the flow (gas()), so that
// plain stripes come out stretched and folded without end. The chrome mirrors the gas and the other tubes.
//
// THE DROP is order. Two of the swirls die down, the axes straighten, the vortex round us opens, its core melts away and we
// fly in its eye, in a cage of coils, with the other vortices of its kind standing in rows outside.
//
// ---- audio ------------------------------------------------------------------
//
//   bass, mids, treble   the strength of the three swirls, one each: its tubes swell and bend the others
//   kick       a bulge runs out along every tube and a front of light through the gas
//   snare      wrings the coils
//   notes      light the coils from within, one note to a coil
//   hats       the thinnest tubes glint
//   build      every bar the coils stand further off their core and show their own coils
//   drop       order: into the eye of one vortex
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Swell, TEXTURE Coils, FLOW Winding, TONE Gas, BUILD Thickness, SPACE Distance
//
// Speed runs the flow. Morph melts the coils into their core, Warp and Turbulence bend the tubes, Spawn adds coils, Fractal
// the coils on the coils, Shapes melts the shape graph into the chrome, Front layer thickens the tubes, Back layer the gas.
//
// Written from the equations; no code was taken from any published shader.

#define CN_TAU 6.2831853
#define CN_PI 3.1415927
#define CN_INKS 16
#define CN_FAR 17.0

vec3 gInk[CN_INKS];
float gRound;     // how thick the core is where map() last was
vec3 gABC;        // the three swirls
vec3 gCore;       // core radius of each family
vec3 gOrbit;      // how far its coils stand off
vec3 gThin;       // how thick those are
vec3 gHull;       // nothing of a tube lies further out
vec3 gBowA;       // the helix each axis is bent into by the two other swirls
vec3 gBowB;
float gTwist;
float gFine;      // the coils' own coils
float gMelt;
float gRun;       // the kick's bulge along the tubes
float gRunOn;
float gFlow;
float gPearl;
float gBend;
float gReach;     // how far from the crossing the tubes run before they thin out to nothing
vec3 gEye;
vec3 gClear;      // how near the eye the tubes, and their cores, begin
vec3 gMid;        // where the shape graph hangs

// what the last map() came to
float gKind;      // 0 core, 1 coil, 2 the coils' coils, 3 the shape graph
float gHue;
float gCoil;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float soft(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}
vec3 flow(vec3 p) { return gABC.xyz * sin(p.zxy) + gABC.zxy * cos(p.yzx); }

/** p folded into one of n equal turns about the axis; which one in w. */
vec2 share(vec2 p, float n, out float w) {
    float a = abs(p.x) + abs(p.y) > 1e-6 ? atan(p.y, p.x) : 0.0, s = CN_TAU / n;
    w = floor(a / s + 0.5);
    a -= w * s;
    return length(p) * vec2(cos(a), sin(a));
}

/** The chrome. All six kinds of tube are met by their hulls; the nearest is worked out, and the next where the two hulls meet. */
float tubes(vec3 p) {
    float slim = 1.12 * smoothstep(gReach, 0.42 * gReach, length(p - gMid)) - 0.12;
    // They give way to the eye as well; the core first.
    float by = length(p - gEye);
    slim *= 0.10 + 0.90 * smoothstep(0.3, gClear.x, by);
    float open_ = smoothstep(gClear.y, gClear.z, by);
    p += gBend * sin(0.7 * p.yzx + vec3(0.0, 2.1, 4.2));
    float best = 1e3, second = 1e3, third = 1e3;
    vec2 at = vec2(0.0), at2 = vec2(0.0);
    vec3 who = vec3(0.0, 0.0, 1.0), who2 = who;    // along the tube, family, direction
    vec3 sn = sin(p), cs = cos(p);
    for (int i = 0; i < 6; i++) {
        int f = i / 2;
        // The same picture for each axis: x along it, the vortex at (0, pi/2) or, flowing back, at (pi, -pi/2).
        vec3 q = f == 0 ? p : (f == 1 ? p.yzx : p.zxy);
        float hull = f == 0 ? gHull.x : (f == 1 ? gHull.y : gHull.z);
        if (hull < 0.02) continue;
        vec2 way = f == 0 ? vec2(cs.x, sn.x) * vec2(gBowA.x, gBowB.x) : (f == 1 ? vec2(cs.y, sn.y) * vec2(gBowA.y, gBowB.y) : vec2(cs.z, sn.z) * vec2(gBowA.z, gBowB.z));
        float s = (i & 1) == 0 ? 1.0 : -1.0;
        vec2 e = q.yz - s * way - (s > 0.0 ? vec2(0.0, 0.5 * CN_PI) : vec2(CN_PI, -0.5 * CN_PI));
        e -= CN_TAU * floor(e / CN_TAU + 0.5);
        float d = length(e) - hull * max(slim, 0.0);
        if (d < best) {
            third = second;
            second = best;
            at2 = at;
            who2 = who;
            best = d;
            at = e;
            who = vec3(q.x, float(f), s);
        } else if (d < second) {
            third = second;
            second = d;
            at2 = e;
            who2 = vec3(q.x, float(f), s);
        } else {
            third = min(third, d);
        }
    }
    gKind = 0.0;
    gHue = who.y;
    gCoil = 0.0;
    if (best > 0.30) return 0.8 * (best + 0.05);
    // Thinned out to nothing: the way is free, but not far.
    if (slim < 0.06) return max(0.8 * best, 0.08);
    float whole = max(second, 0.05) + 0.05;
    for (int j = min(int(uSteps), 0); j < 2; j++) {
        if (j == 1) {
            if (second > 0.10) break;
            whole = min(whole, max(third, 0.05) + 0.05);
            at = at2;
            who = who2;
        }
        float along = who.x, fam = who.y, way = who.z;
        vec3 is = vec3(fam < 0.5, fam > 0.5 && fam < 1.5, fam > 1.5);
        float core = dot(is, gCore) * slim * open_, orbit = dot(is, gOrbit) * slim, thin = dot(is, gThin) * slim;
        float far = by - gRun, bulge = gRunOn * exp(-1.6 * far * far), kind = 0.0, coil = 0.0;
        // The core: liquid, so it necks and swells as it runs.
        float d = length(at) - core * (1.0 + 0.16 * sin(2.0 * along - way * 1.3 * gFlow) + 0.10 * sin(5.0 * along + 0.9 * gFlow) + 0.55 * bulge) + 0.022 * (1.0 - smoothstep(0.02, 0.10, core));
        // Its coils.
        float w;
        vec2 q = share(rot(-way * gTwist * along - 0.35 * gFlow) * at, 3.0 - fam, w);
        q.x -= orbit * (1.0 + 0.12 * sin(along + gFlow * 0.6) + 0.18 * bulge);
        float lay = sqrt(1.0 + sqr(orbit * gTwist + (gFine > 0.01 ? 4.2 * thin * gTwist : 0.0)));
        float e = length(q) - thin * (1.0 + gPearl * sin(6.0 * along + 2.1 * w - 1.7 * gFlow) + 0.35 * bulge) + 0.010 * (1.0 - smoothstep(0.008, 0.03, thin));
        float m = soft(d, e / lay, gMelt);
        if (e < d) {
            kind = 1.0;
            coil = w + 5.0 * fam;
        }
        // And round each coil two wires.
        if (gFine > 0.01 && e < 0.3) {
            float w2;
            vec2 g = share(rot(-2.2 * way * gTwist * along + 0.8 * gFlow) * q, 2.0, w2) - vec2(1.75 * thin, 0.0);
            float t = length(g) - 0.16 * thin * gFine;
            if (t / lay < m) {
                m = t / lay;
                kind = 2.0;
                coil = w + 5.0 * fam;
            }
        }
        if (j == 0 || m < whole) {
            gKind = kind;
            gHue = fam;
            gCoil = coil;
            gRound = kind > 0.5 ? thin : core;
        }
        whole = j == 0 ? min(second > 0.10 ? whole : 1e3, m) : min(whole, m);
    }
    return whole * 0.88;
}

float map(vec3 p) {
    float d = tubes(p);
    if (uShapeMix > 0.0) {
        float hue = 0.0, before = d;
        d = shapesInto(d, (p - gMid) * 1.6, hue) ;
        if (before - d > 0.02) {
            gKind = 3.0;
            gHue = hue;
        }
    }
    return d;
}

/** The gas at p: plain stripes, carried back along the flow. x how much of it, yzw what it is coloured by. */
vec4 gas(vec3 p, float t, int steps_) {
    vec3 q = p + vec3(0.0, 0.0, 0.05 * t);
    float h = 0.42 + 0.10 * sin(0.21 * t);
    for (int i = 0; i < steps_; i++) q -= h * flow(q + 0.12 * t);
    vec3 s = sin(q * 1.3 + 0.2 * t);
    float v = s.x * s.y + s.y * s.z + s.z * s.x;
    return vec4(v, s);
}

/** The nebula far off, by direction: banks of gas, their folds lit at the edge, dark lanes and stars. */
vec3 sky(vec3 d, float t, float px) {
    vec3 b = growBackdrop(d, 0.12);
    vec4 g = gas(b * 2.1 + vec3(0.0, 0.0, 0.7), t, 4);
    vec4 g2 = gas(b * 4.3 + 0.35 * g.yzw + 3.0, 0.6 * t, 4);
    float v = 0.5 + 0.28 * g.x, w = 0.5 + 0.28 * g2.x;
    vec3 c = mix(ink(0.02 + 0.22 * v), ink(0.40 + 0.25 * w), smoothstep(0.30, 0.75, w)) * (0.03 + 0.62 * v * v * v);
    float haze = 1.0 / (1.0 + 60.0 * px), edge = haze - haze * smoothstep(0.0, 0.16 / haze, abs(fract(3.0 * v + 1.3 * w) - 0.5));
    c += ink(0.18 + 0.4 * w) * edge * edge * (0.25 + 1.0 * w * w) * smoothstep(0.18, 0.55, v);
    float lane = smoothstep(0.35, 0.05, abs(w - 0.42));
    c *= 1.0 - 0.75 * lane * smoothstep(0.7, 0.3, v);
    c += ink(0.45) * pow(clamp(v, 0.0, 1.0), 6.0) * 0.8;
    // Stars, where the gas is thin.
    vec3 q = d * 38.0, id = floor(q + 0.5), o = q - id;
    float h = fract(sin(dot(id, vec3(12.99, 78.23, 37.72))) * 43758.5453);
    float star = smoothstep(0.93, 1.0, h) * exp(-dot(o, o) / (0.010 + 900.0 * px * px));
    star *= smoothstep(0.012, 0.004, px);
    c += star * mix(vec3(1.0), ink(h * 9.0), 0.4) * (1.0 - 0.7 * v);
    return c * (1.0 + 0.7 * uBackLayer);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = clamp(SND_PRESENCE, 0.0, 1.0), pump = 2.0 * k0;
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    vec3 band = clamp(vec3(sndLevel(SND_BASS_ATT), sndLevel(SND_MID_ATT), sndLevel(SND_TREBLE_ATT)), 0.0, 1.3) * live - 0.45;
    gFlow = 1.4 * uSoundTimeSped.x;
    float mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.45);
    float drop = SND_IN_DROP, held = SND_IN_BUILD, climb = min(SND_CLIMB, 5.0) * held, sect = SND_SECTION_GLIDE;

    float tone = 0.97 + 0.60 * (k3 - 0.5) + 0.19 * sect + 0.014 * bars + 0.05 * climb + 0.60 * drop;
    for (int i = 0; i < CN_INKS; i++) {
        float x = float(i) / float(CN_INKS);
        float t = tone + 0.14 * sin(CN_TAU * x) + 0.40 * smoothstep(0.32, 0.45, x) * smoothstep(0.86, 0.72, x);
        vec3 c = 0.5 + 0.5 * cos(CN_TAU * (vec3(0.0, 0.30, 0.63) + t));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.9);
        gInk[i] = mix(c, pal(t), mix(0.2, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // ---- the flow and its chrome ------------------------------------------------------------------------------------
    vec3 calm = 0.80 + 0.20 * sin(0.8 * bars + vec3(0.0, 2.1, 4.2));
    gABC = mix(calm * (1.0 + 0.35 * pump * band), vec3(1.0, 0.03, 0.03), drop);
    // An axis along x moves with its own swirl U; the swirl that bends it is B. To first order the bend is a cos x, b sin x.
    vec3 U = gABC + gABC.zxy;
    gBowA = -gABC.yzx * gABC.zxy / max(U * U - gABC * gABC.zxy, 0.2);
    gBowB = (gABC.zxy * gBowA + gABC.yzx) / max(U, 0.3);
    float stout = mix(0.45, 1.6, k4) * (1.0 + 0.3 * uFrontLayer);
    float off = 0.70 + 0.16 * climb + 1.0 * (k1 - 0.5);
    gCore = stout * vec3(0.40, 0.34, 0.29) * (1.0 + 0.30 * pump * band);
    gThin = vec3(0.085, 0.080, 0.075) * mix(0.8, 1.25, k4) * (1.0 + 0.2 * uSpawn);
    gOrbit = gCore + gThin * (0.3 + 1.6 * off);
    // In the eye of the first family's vortex: its core gone, its coils wide open.
    gCore = mix(gCore, vec3(0.40 * stout, -0.3, -0.3), drop);
    gOrbit = mix(gOrbit, vec3(1.15, 0.0, 0.0), drop);
    gThin = mix(gThin, vec3(mix(0.09, 0.29, k4), -0.25, -0.25), drop);
    gFine = clamp(mix(-0.6, 1.0, k1) + 0.24 * climb + uFractal + 0.35 * drop, 0.0, 1.15);
    gHull = gOrbit * 1.12 + gThin * (1.2 + 1.3 * step(0.01, gFine)) + 0.03;
    gHull = max(gHull, gCore * 1.35);
    gHull = max(mix(gHull, vec3(gHull.x, -1.0, -1.0), step(0.96, drop)), vec3(0.0, -1.0, -1.0));
    gReach = mix(7.4, 11.0, drop);
    gTwist = (1.5 + 0.9 * snare * pump) * mix(0.45, 1.55, k2) * mix(1.0, 0.62, drop);
    gClear = mix(vec3(3.2, 0.6, 2.4), vec3(0.4, 1.3, 4.6), drop);
    gMelt = 0.05 + 0.22 * uMorph;
    gPearl = 0.18 + 0.12 * sin(0.7 * bars);
    gBend = 0.05 + 0.25 * uWarp + 0.18 * uTurbulence;
    gRun = 9.0 * (1.0 - sqrt(kick));
    gRunOn = pump * smoothstep(0.02, 0.5, kick) * smoothstep(9.0, 5.0, gRun);

    // ---- the eye ------------------------------------------------------------------------------------------------------
    // Outside: drifting past a crossing of the three. The gap between the tubes is widest along the diagonal.
    float go = 0.55 * bars, reach = exp2(1.2 * (0.5 - k5));
    vec3 mid = vec3(0.75, 0.75, 0.75);
    vec3 ro = mid + reach * (5.0 + 0.6 * sin(1.3 * go) - 0.18 * climb) * normalize(vec3(cos(go), 0.55 * sin(0.8 * go + 1.0), sin(go)));
    vec3 aim = mid + 0.4 * vec3(sin(go * 0.7), cos(go * 0.9), sin(go * 1.1 + 2.0));
    vec3 fw = normalize(aim - ro);
    // In the eye: down the axis, looking a little to the side.
    vec3 in_ = vec3(1.1 * bars + 0.6 * gFlow, 0.25 * sin(1.2 * bars), 0.5 * CN_PI + 0.25 * cos(1.2 * bars));
    vec3 look = normalize(vec3(1.0, 0.42 * sin(0.9 * bars), 0.42 * cos(0.9 * bars)));
    float push = smoothstep(0.0, 1.0, drop);
    ro = mix(ro, in_ - vec3(CN_TAU * floor((in_.x - ro.x) / CN_TAU + 0.5), 0.0, 0.0), push);
    fw = normalize(mix(fw, look, push));
    float roll = 0.35 * sin(0.5 * go) + 0.4 * push * sin(0.7 * bars);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.25 * sin(roll)), fw)), up = cross(fw, rt);
    float focal = uCamFocal * mix(0.80, 1.0, clamp(uSceneView.x, 0.45, 1.0)) * mix(1.0, 0.72 / reach, push) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.0 / (uResolution.y * max(focal, 0.2));
    gEye = ro;
    gMid = mix(aim, ro + 3.5 * fw, push);

    // ---- the light's way: eye, chrome, chrome, sky ----------------------------------------------------------------------
    vec3 ro0 = ro, rd0 = rd, col = vec3(0.0), thr = vec3(1.0);
    float t0 = CN_FAR, wide = px, sofar = 0.0, clear_ = 1.0;
    vec3 lamp = normalize(vec3(0.4, 0.8, -0.45));
    for (int b = min(int(uSteps), 0); b < 2; b++) {
        float t = b == 0 ? 0.06 : 0.10, hit = 0.0, far = b == 0 ? CN_FAR : 4.5, d = 0.0, kind = 0.0, hue = 0.0, coil = 0.0;
        vec3 n = vec3(0.0);
        int last = b == 0 ? int(min(uSteps, 90.0)) : 26, k = 0;
        // Past 0.87 of their reach the tubes have thinned out to nothing: only the ball within that is walked through.
        vec3 oc = ro - gMid;
        float bq = dot(oc, rd), disc = bq * bq - dot(oc, oc) + 0.757 * gReach * gReach;
        if (disc <= 0.0) far = 0.0;
        else {
            t = max(t, -bq - sqrt(disc));
            far = min(far, -bq + sqrt(disc));
        }
        // One loop for the way and, once it is there, for the four taps of the slope.
        for (int i = min(int(uSteps), 0); i < 94; i++) {
            if (hit < 0.5 && (i >= last || t > far)) break;
            vec3 e = hit < 0.5 ? vec3(0.0) : 0.5773 * (2.0 * vec3(float(((k + 3) >> 1) & 1), float((k >> 1) & 1), float(k & 1)) - 1.0);
            float m = map(ro + rd * t + e * max(1.5 * wide * (t + sofar), 0.002));
            if (hit < 0.5) {
                d = m;
                if (b == 0) d = max(d, 0.35 - t);
                if (d < (b == 0 ? max(px * t, 0.0006) : max(1.5 * px * t, 0.001))) {
                    hit = 1.0;
                    kind = gKind;
                    hue = gHue;
                    coil = gCoil;
                    continue;
                }
                t += d;
            } else {
                n += e * m;
                if (++k > 3) break;
            }
        }
        if (b == 0) t0 = hit < 0.5 ? CN_FAR : min(t, CN_FAR);
        if (hit < 0.5 || k < 4) break;
        n = unitOr(n, -rd);
        sofar += t;
        vec3 p = ro + rd * t;
        float seen = clamp(-dot(n, rd), 0.0, 1.0), fre = pow(1.0 - seen, 4.0);
        // A mirrored ray that sets out inside the metal goes straight on.
        float turned = dot(n, rd);
        if (b == 1 && turned > 0.0) break;
        // On a rim the slope is taken across the edge: lay it back until it just faces the eye.
        n = normalize(n - rd * max(turned + 0.06, 0.0));
        if (b == 1) clear_ *= smoothstep(0.05, 0.45, seen);
        vec3 r = reflect(rd, n);
        float fade = b == 0 ? smoothstep(CN_FAR, 0.45 * CN_FAR, t) : 1.0;
        // The film on the chrome: its colour goes with the angle.
        vec3 film = mix(vec3(0.96, 0.95, 1.0), ink(0.12 * hue + 0.55 * seen + (kind > 0.5 ? 0.45 : 0.05)), kind < 0.5 ? 0.16 : 0.45);
        float note = sndChroma(mod(coil * 5.0, 12.0));
        note *= note * live * pump;
        vec3 add = vec3(0.0);
        float spec = pow(max(dot(r, lamp), 0.0), 90.0) + 0.5 * pow(max(dot(r, vec3(-0.70, -0.14, 0.70)), 0.0), 60.0);
        add += spec * (0.9 + 0.8 * hat) * mix(vec3(1.0), film, 0.3);
        // The coils carry light of their own.
        vec3 own = ink(0.40 + 0.09 * coil);
        if (kind > 0.5 && kind < 1.5) add += own * (0.02 + 0.55 * note) * (0.35 + 0.65 * seen);
        if (kind > 1.5 && kind < 2.5) add += ink(0.52 + 0.09 * coil) * (0.40 + 0.7 * hat + 0.5 * note);
        if (kind > 2.5) film = mix(vec3(1.0), ink(hue + 0.3), 0.6);
        float ring = length(p - gEye) - gRun;
        add += ink(0.46) * gRunOn * exp(-2.5 * ring * ring) * 0.55;
        col += thr * add * fade * clear_;
        vec3 keep = film * mix(0.72, 1.0, fre) * (kind > 1.5 && kind < 2.5 ? 0.35 : 1.0);
        thr *= mix(vec3(1.0), keep, clear_);
        ro = p + n * 0.01;
        rd = normalize(mix(rd, r, clear_) + 1e-4 * n);
        // A thin tube far off, or the rim of a near one, mirrors a wide angle in each pixel: what is finer than that fades out.
        float spread = 2.0 * wide * sofar / (max(gRound, 0.02) * max(seen, 0.05));
        clear_ = smoothstep(0.075, 0.018, spread);
        wide = max(3.0 * wide, spread);
        // Only the cores mirror the other tubes; a coil is too thin to show them.
        if (kind > 0.5 || clear_ < 0.06) break;
        // A mirrored wire is finer than any pixel.
        gFine = 0.0;
    }
    col += thr * sky(rd, 0.55 * mt, wide) * (length(rd - rd0) > 1e-3 ? 2.1 : 1.0);

    // ---- the gas between: thin sheets of it, lit by the swirls they are caught in -----------------------------------------
    float through = 1.0;
    vec3 haze = vec3(0.0);
    float jit = fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453);
    float dt = 1.05;
    for (int i = min(int(uSteps), 0); i < 7; i++) {
        float t = (float(i) + 0.3 + 0.5 * jit) * dt * (0.55 + 0.17 * float(i)) + 0.25;
        if (t > t0) break;
        vec3 p = ro0 + rd0 * t;
        vec4 g = gas(p * 0.85, 0.55 * mt, 3);
        float dens = 0.8 * smoothstep(0.5, 2.0, g.x) + 0.8 * exp(-40.0 * g.x * g.x);
        vec3 u = abs(flow(p));
        float hue = dot(u, vec3(0.05, 0.22, 0.42)) / max(dot(u, vec3(1.0)), 0.3) + 0.06 * g.y;
        float ring = length(p - gEye) - gRun;
        float lit = 1.0 + 3.0 * gRunOn * exp(-2.2 * ring * ring);
        float w = dens * smoothstep(0.2, 1.6, t) * (1.0 + 0.8 * uBackLayer) * (0.55 + 0.17 * float(i));
        haze += through * ink(hue) * w * lit * 0.085;
        through *= exp(-0.10 * w);
    }
    // Far chrome sinks into the gas.
    float air = 1.0 - exp(-0.0065 * t0 * t0);
    col = mix(col, ink(0.10) * 0.16, 0.65 * air * step(t0, CN_FAR - 0.01));
    col = col * through + haze;

    col *= 1.0 - 0.25 * smoothstep(0.8, 2.1, length(uv));
    col = max(col, 0.0) * 1.75;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.22), 1.0);
}
