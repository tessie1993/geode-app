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
//#include lib_neon

// Lucid Spiral: a court of stairs, galleries and towers that has itself standing in its middle, wound into a whirl.
//
// Fractal family: the Droste picture and Escher's Print Gallery map. The logarithm of the plane is a sheet of wallpaper
// on which "smaller by one step" and "once round" are both plain shifts. Turn and stretch that sheet so that the way once
// round lands on n steps smaller and m corners further (lsWind) and the squares become a spiral stair of any number
// of corners, without a seam. It keeps every angle, so the court can be built in full depth: distance, height and all.
//
// THE COURT: four flights of steps round a floor; on it four vaulted galleries that lead to the middle, and in the corners
// four towers, each of them the whole court again, with towers in its corners. In the middle stands the court itself.
// THE BEND carries the point at infinity, where all the larger courts are, into the picture: one whirl becomes two.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       falls into the picture (its clock), and lets the towers stand up
//   kick       a swell runs out of the middle through every court, lifting it, steps burning on its crest
//   snare      turns the storeys of the towers against each other
//   notes      light the bays of the galleries, one to a note
//   mids       lean the bend, so that the straight ways bow
//   hats       run along the edges of the steps
//   build      each bar a hoop runs out of the middle and leaves another winding behind it: Escher's, then a triangle,
//              a pentagon, a double stair; the pit sinks deeper
//   drop       the far end of the world swings in: two whirls, back to back, and the pits stand up into peaks
//   section    the winding, by one hoop, and the colours
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Swell        how high the kick lifts the courts, how far the towers rise and turn
//   TEXTURE  Carving      plain lacquer .. steps, floors and vaults inlaid with fine lines
//   FLOW     Bow          straight ways .. ways that bow and swing
//   TONE     Lacquer      the colours
//   BUILD    Towers       low roofs and thin galleries .. tall towers and fat vaults
//   SPACE    Pit          a hill of steps .. flat .. a deep pit
//
// Speed runs the clocks. Morph and Turbulence turn the towers' storeys, Warp bows, Spawn thickens the rails, Fractal puts
// towers on the towers' towers, Front layer lifts the relief, Back layer lets more or less of the far courts be seen.
//
// Written from scratch from the published mathematics (de Smit and Lenstra); no code was taken from any published shader.

#define LS_TAU 6.2831853
#define LS_STEPS 90
#define LS_INKS 12
#define LS_S 3.0
#define LS_L 1.0986123
#define LS_IN 0.3333333
#define LS_A 0.745

vec3 gInk[LS_INKS];
vec2 gBend;
float gZoom;
float gTurn;
float gF;         // the floor's height: above 0 a pit, below a hill
float gF2;        // the same for the towers
float gVault;
float gSwim;      // how far the whole of it swims
float gStorey;    // how far each storey is turned against the one below
float gWaveAt;
float gWaveK;
float gRail;
int gDeep;
vec2 gWas;        // windings: verse from, verse to
vec2 gNext;
float gNextAt;    // how far the hoop between them has run, in log radius
float gClimb;
float gDropAt;
vec2 gLast;
vec3 gEye;

// what lsMap() met
float gPart;      // 0 steps, 1 floor, 2 gallery, 3 rail, 4 hoop
float gScale;
vec2 gAt;         // place in the court, folded
float gU;
float gTh;
float gDepth;
float gStep;
float gCrest;
float gRoof;
float gOver;
float gPix;      // a pixel, where the ray now is

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The arrangements: x how many steps smaller once round, y how many corners once round. */
vec2 lsWind(float i) {
    int k = int(mod(i, 6.0));
    if (k == 0) return vec2(1.0, 4.0);
    if (k == 1) return vec2(0.0, 5.0);
    if (k == 2) return vec2(1.0, 3.0);
    if (k == 3) return vec2(-1.0, 5.0);
    if (k == 4) return vec2(0.0, 4.0);
    return vec2(2.0, 4.0);
}

vec2 lsBuild(float j) {
    if (j < 1.5) return vec2(1.0, 3.0);
    if (j < 2.5) return vec2(-1.0, 5.0);
    if (j < 3.5) return vec2(2.0, 4.0);
    return mod(j, 2.0) < 0.5 ? vec2(-2.0, 6.0) : vec2(2.0, 5.0);
}

float lsRun(float f) {
    // Out of sight at both ends, and unhurried across the part that is seen.
    float g = 2.0 * f - 1.0, g2 = g * g;
    return -0.3 + g * (1.6 + 2.9 * g2 * g2);
}

/** Four steps from the floor at x = LS_A up (or down) to the next larger court at x = 1, each a slab with one edge. */
float lsStairs(float x, float z, float f, out float at) {
    const float w = (1.0 - LS_A) / 4.0;
    float i = clamp(floor((x - LS_A) / w), -1.0, 3.0);
    float rise = f * (LS_S - 1.0) / 4.0;
    // Of a steep flight the nearest edge is not the next one but the one square across from here.
    float j = clamp(floor(((x - LS_A) * w + (z - f) * rise) / (w * w + rise * rise)), -1.0, 3.0);
    float d = z - f - rise * (i + 1.0);
    // Just under the skin the upright face is the nearer one.
    if (d < 0.0 && i > -0.5) d = max(d, rise > 0.0 ? LS_A + i * w - x : x - LS_A - (i + 1.0) * w);
    for (int n = 0; n < 5; n++) {
        float k = clamp(n < 2 ? i + 2.0 * float(n) - 1.0 : j + float(n) - 3.0, -1.0, 3.0);
        float e = rise > 0.0 ? LS_A + k * w - x : x - LS_A - (k + 1.0) * w;
        if (k < -0.5) e = rise > 0.0 ? 0.0 : x - LS_A;
        if (k > 2.5 && rise <= 0.0) e = 0.0;
        d = min(d, length(max(vec2(e, z - f - rise * (k + 1.0)), 0.0)));
    }
    at = i;
    return d;
}

float lsMap(vec3 p) {
    // Overhead the same world hangs upside down.
    gOver = p.z > gRoof ? 1.0 : 0.0;
    float nearEye = 0.25 - length(p - gEye);
    p.z = gRoof - abs(p.z - gRoof);
    p.xy += gSwim * sin(1.4 * p.yx + 0.5 * p.z + vec2(0.0, 1.7) + 0.7 * gZoom);
    float r2 = dot(p, p);
    float k = 1.0 / max(1.0 - 2.0 * dot(gBend, p.xy) + dot(gBend, gBend) * r2, 1e-3);
    vec3 q = vec3((p.xy - gBend * r2) * k, p.z * k);
    float r = max(length(q.xy), 1e-5);
    float u = log(r);
    float th = atan(q.y, q.x);
    gU = u;
    gTh = th;
    // Which winding holds here, and how near the hoop is that runs between this one and the next.
    vec2 nm = u < gNextAt ? gNext : gWas;
    float hoop = abs(u - gNextAt);
    float hoopAt = gNextAt;
    if (gClimb > 0.001) {
        float j = floor(gClimb);
        float at = lsRun(gClimb - j);
        if (u < at) nm = lsBuild(j + 1.0);
        else if (j > 0.5) nm = lsBuild(j);
        hoop = abs(u - at);
        hoopAt = at;
    }
    if (u < gDropAt) nm = gLast;
    if (abs(u - gDropAt) < hoop || u < gDropAt) { hoop = abs(u - gDropAt); hoopAt = gDropAt; }

    vec2 al = vec2(0.25 * nm.y, nm.x * LS_L / LS_TAU);
    vec2 w = vec2(al.x * u + al.y * th - gZoom, al.x * th - al.y * u + gTurn);
    vec2 c = vec2(cos(w.y), sin(w.y));
    float m = max(abs(c.x), abs(c.y));
    float lev = floor((w.x + log(m)) / LS_L);
    float e = exp(w.x - (lev + 1.0) * LS_L);
    vec2 a = c * e;
    float s = length(al) * e / r;
    float z = q.z * s;
    s *= k;
    gCrest = gWaveK * exp(-3.0 * (u - gWaveAt) * (u - gWaveAt));
    z -= gCrest * 0.22;

    float best = 1e3;
    float part = 0.0;
    float f = gF;
    float mul = 1.0;
    gDepth = 0.0;
    // Never past the edge of this court in one stride: the next one, larger or smaller, may stand higher.
    float tall = -gF2 * LS_S * 0.21;
    float bound = length(vec2(1.04 - m * e, max(z - (max(f, 0.0) + tall) * LS_S, 0.0)));
    bound = min(bound, length(vec2(m * e - LS_IN + 0.04, max(z - max(f, 0.0) - tall, 0.0))));
    for (int i = 0; i < 4; i++) {
        a = abs(a);
        if (a.x < a.y) a = a.yx;
        float at;
        float d = lsStairs(a.x, z, f, at) / mul;
        if (d < best) { best = d; part = at < -0.5 ? 1.0 : 0.0; gAt = a; gScale = mul; gDepth = float(i); gStep = at; }
        // The rail along the foot of the steps, and a lower one at their head.
        d = (length(vec2(a.x - LS_A, z - f - 0.030)) - gRail) / mul;
        if (d < best) { best = d; part = 3.0; gAt = a; gScale = mul; gDepth = float(i); }
        // A vaulted gallery down the middle of each side.
        float mid = 0.5 * (LS_IN + LS_A);
        float along = a.x - mid;
        float rib = 0.5 + 0.5 * cos((a.x - LS_IN) * LS_TAU * 12.0 / (LS_A - LS_IN));
        // Pointed: two arcs of a circle that lean on each other, on a low wall.
        float body = length(vec2(a.y + 0.8 * gVault, max(z - f - 0.25 * gVault, 0.0))) - 1.8 * gVault - 0.016 * rib * rib;
        d = max(body, abs(along) - 0.5 * (LS_A - LS_IN) + 0.012) / mul;
        if (d < best) { best = d; part = 2.0; gAt = a; gScale = mul; gDepth = float(i); gStep = rib; }
        // Into the corner: there the court stands again, as a tower.
        float hw = 0.5 * (LS_A - LS_IN);
        vec2 l = (a - mid) / (hw * 0.94);
        float lm = max(abs(l.x), abs(l.y));
        if (lm > 1.0) {
            // Near a tower, not in it: no farther than its foot.
            bound = min(bound, length(vec2((lm - 1.0) * hw + 0.03, max(z - f + gF2 * LS_S * hw, 0.0))) / mul);
            break;
        }
        if (i >= gDeep) break;
        float f2 = gF2;
        z = (z - f) / (hw * 0.94) + f2 * LS_S;
        mul /= hw * 0.94;
        float lv = floor(log(max(lm, 1e-4)) / LS_L);
        // Its storeys are turned against each other.
        float tn = gStorey * (-lv - 1.0 + smoothstep(0.75, 0.33, lm * exp(-(lv + 1.0) * LS_L)));
        float cs = cos(tn), sn = sin(tn);
        l = mat2(cs, sn, -sn, cs) * l;
        lm = max(abs(l.x), abs(l.y));
        lv = min(floor(log(max(lm, 1e-4)) / LS_L), -1.0);
        lv = max(lv, -4.0);
        float g = exp(-(lv + 1.0) * LS_L);
        a = l * g;
        z *= g;
        mul *= g;
        f = f2;
    }
    // A bound is no surface: it may not be taken for a hit.
    float d = min(best, max(bound, 1.3 * gPix * s)) / s;
    gScale *= s;
    // The hoop, thick enough to cover the cut between two windings.
    float rh = exp(hoopAt);
    float qh = (length(vec2(r - rh, q.z - (gF * 1.6 + 0.10) * rh)) - 0.085 * rh) / k;
    d = min(d, max(length(vec2((hoop + 0.02) * r, max(q.z - (4.1 * max(gF, 0.0) + 0.7) * r, 0.0))) / k, 1.3 * gPix));
    if (qh < d) { d = qh; part = 4.0; }
    gPart = part;
    return max(d * 0.78 / (1.0 + 1.2 * gSwim), nearEye);
}

/** Squares in squares, and those in squares again wherever there is room for them. fine: a pixel in the same measure. */
float lsInlay(vec2 at, float fine) {
    float on = 0.0;
    float f = 12.0;
    for (int i = 0; i < 3; i++) {
        vec2 q = abs(fract(at * f) - 0.5);
        float sq = max(q.x, q.y);
        float w = f * fine;
        float line = smoothstep(0.045 + w, 0.0, abs(abs(sq - 0.27) - 0.12)) * smoothstep(0.30, 0.06, w);
        on = max(on, line * (i == 0 ? 1.0 : (i == 1 ? 0.5 : 0.35)));
        f *= 3.0;
    }
    return on;
}

/** What is seen in polish and past the edge: the same wallpaper flat, wound the other way round its own two poles. */
vec3 lsSky(vec3 d, float soft) {
    vec3 w = d * 1.5;
    for (int i = 0; i < 2; i++) w += 0.5 * sin(w.yzx * (1.4 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + 0.25 * gZoom);
    float v = 1.1 * w.x + w.y - 0.7 * w.z;
    float e = 0.5 + 0.5 * sin(LS_TAU * v);
    vec3 c = ink(0.50 + 0.08 * v) * (0.04 + 0.34 * e * e);
    if (soft > 0.5) return c;
    // From the ball of directions to the plane, one pole a little below the edge of the world.
    vec3 h = vec3(d.x, 0.80 * d.y - 0.60 * d.z, 0.60 * d.y + 0.80 * d.z);
    vec2 q = h.xy / max(1.0 - h.z, 1e-3) + 0.05 * w.xy;
    float r = max(length(q), 1e-4);
    float u = log(r), th = atan(q.y, q.x);
    vec2 z = vec2(1.5 * u - 2.0 * LS_L / LS_TAU * th + 0.5 * gZoom, 1.5 * th + 2.0 * LS_L / LS_TAU * u);
    vec2 cs = vec2(cos(z.y), sin(z.y));
    float m = (z.x + log(max(abs(cs.x), abs(cs.y)))) / LS_L;
    float lev = floor(m);
    vec2 a = abs(cs) * exp(z.x - (lev + 1.0) * LS_L);
    float fine = 1.6 / uResolution.y * exp(z.x - (lev + 1.0) * LS_L) / r;
    float x = max(a.x, a.y);
    float tread = abs(fract((x - LS_IN) * 9.0) - 0.5);
    float on = smoothstep(0.10 + 9.0 * fine, 0.02, 0.5 - tread) * smoothstep(0.4, 0.05, 9.0 * fine);
    c = mix(c, ink(0.62 + 0.25 * x + 0.05 * v) * (0.08 + 0.35 * x * e), 0.6);
    c += ink(0.12 + 0.3 * x) * (0.55 * on + 0.40 * lsInlay(a, fine) * step(x, 0.7)) * (0.35 + 0.65 * e);
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = max(min(neonSparkle(), 1.0), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    vec3 clock = uSoundTimeSped;
    float swing = mod(SND_BAR_COUNT, 600.0) + smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float held = 1.0 - exp(-0.5 * SND_CLIMB);
    float pulse = 2.0 * k0;

    float tone = 0.9 * (k3 - 0.5) + 0.12 + 0.19 * sect + 0.04 * SND_CLIMB + 0.22 * drop + 0.07 * SND_CHORD_HUE;
    for (int i = 0; i < LS_INKS; i++) {
        float x = float(i) / float(LS_INKS);
        float t = tone + 0.15 * sin(LS_TAU * x) + 0.48 * smoothstep(0.30, 0.45, x) * smoothstep(0.85, 0.68, x);
        vec3 c = 0.5 + 0.5 * cos(LS_TAU * (vec3(0.0, 0.34, 0.63) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), t);
    }

    gZoom = mod(0.30 * clock.x + 0.10 * clock.y, LS_L * 64.0) + 0.13 * pulse * bass;
    gTurn = 0.35 * sin(0.21 * clock.y) + 0.10 * clock.y;
    gF = 0.30 + 0.13 * sin(LS_TAU * 71.0 / 600.0 * swing + 0.6) + 0.14 * held;
    gF = mix(gF, -0.20 - 0.05 * pulse * bass, smoothstep(0.1, 0.9, drop)) + 0.68 * (k5 - 0.5) * (1.0 + 0.2 * drop);
    gF *= 1.0 + 0.5 * uFrontLayer;
    gF = min(gF, 0.35 + 0.22 * tanh((gF - 0.35) / 0.22));
    gF2 = -(0.10 + 0.42 * k4) * (0.62 + 0.75 * pulse * bass);
    gVault = mix(0.03, 0.10, k4);
    gSwim = 0.30 * k2 * k2 + 0.10 * neonFlow();
    gStorey = 0.9 * pulse * snare * snare * (3.0 - 2.0 * snare) + 0.8 * neonForm() + 0.5 * neonChaos() + 0.25 * sin(0.4 * clock.y);
    gWaveAt = mix(1.9, -2.6, sqrt(kick));
    gWaveK = pulse * smoothstep(0.02, 0.5, kick);
    gRail = 0.016 + 0.02 * clamp(uSpawn, 0.0, 1.0);
    gDeep = 2 + int(clamp(uFractal, 0.0, 1.0) + 0.5);

    // One more winding every three bars, and one at every section.
    float way = swing / 3.0 + sect;
    float g0 = floor(way);
    gWas = lsWind(g0);
    gNext = lsWind(g0 + 1.0);
    gNextAt = lsRun(smoothstep(0.30, 1.0, way - g0));
    gClimb = SND_CLIMB;
    gLast = vec2(2.0, 4.0);
    gDropAt = drop > 0.002 ? mix(-4.6, 5.5, drop) : -9.0;

    float lean = (0.05 + 0.26 * k2 + 0.10 * mids * 2.0 * k2 + 0.15 * neonFlow()) * mix(1.0, 0.25, smoothstep(0.38, 0.55, gF));
    float to = 0.8 + 0.31 * clock.y;
    vec2 loose = lean * vec2(cos(to), sin(to));
    // The drop: the far end stands a little to the side and above, and stays there.
    float swingD = 0.35 * sin(0.45 * clock.x) + 0.6;
    float far = 0.42 + 0.28 * k2 + 0.05 * bass;
    gBend = mix(loose, far * vec2(cos(swingD), sin(swingD)), drop);

    // The eye circles over it, comes low, and sinks closer.
    float yaw = 0.24 * clock.x + 0.5 * sin(0.17 * clock.y) + 0.3 * clamp(uCamPos.x, -1.5, 1.5);
    float el = 0.94 + 0.34 * sin(LS_TAU * 83.0 / 600.0 * swing + 1.0) * (1.0 - 0.6 * held) + 0.20 * held;
    float dist = 1.95 + 0.40 * sin(LS_TAU * 61.0 / 600.0 * swing) - 0.35 * held;
    el = mix(el, 1.12 + 0.16 * sin(0.5 * clock.x), drop);
    dist = mix(dist, 2.8, drop);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    dist *= (1.0 - 0.2 * uCamDolly) * mix(1.18, 1.0, narrow);
    vec3 aim = vec3(0.5 * gBend / max(dot(gBend, gBend), 0.1), 0.0) * drop * vec3(1.0);
    vec3 ro = aim + dist * vec3(cos(el) * sin(yaw), cos(el) * cos(yaw), sin(el));
    // Never under the steps of the larger courts, however deep the pit.
    float over_ = gF * 4.1 * length(ro.xy) + 0.30 - ro.z;
    ro.z += 0.5 * (over_ + sqrt(over_ * over_ + 0.06)) * (1.0 - drop);
    vec3 fw = normalize(aim - ro);
    float bank = 0.35 * sin(0.27 * clock.x) * (1.0 - 0.6 * drop);
    vec3 rt = normalize(cross(fw, vec3(0.0, 0.0, 1.0)));
    vec3 up = cross(rt, fw);
    float cb = cos(bank), sb = sin(bank);
    vec3 rd = normalize(mat3(rt * cb + up * sb, up * cb - rt * sb, fw) * (uCamBasis * vec3(uv, uCamFocal)));
    gEye = ro;
    gRoof = ro.z + mix(0.55, 0.9, drop) * (1.0 + 0.4 * uBackLayer);
    float px = 1.3 / (uResolution.y * max(uCamFocal, 0.2));
    vec3 key = normalize(vec3(0.55, -0.35, 0.75));

    float t = 0.1;
    bool hit = false;
    int tap = 0;
    int used = 0;
    vec3 n = vec3(0.0);
    float part = 0.0, scale = 1.0, u = 0.0, th = 0.0, deep = 0.0, stp = 0.0, crest = 0.0, over = 0.0;
    vec2 at = vec2(0.0);
    int most = int(clamp(uSteps * 0.85, 40.0, float(LS_STEPS)));
    float hoopGlow = 0.0;
    for (int i = min(int(uLife), 0); i < LS_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        gPix = px * t;
        float d = lsMap(ro + rd * t + o * max(0.8 * px * t, 0.0005));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        if (d < 0.6 * px * t) {
            hit = true;
            part = gPart; scale = gScale; u = gU; th = gTh; deep = gDepth; at = gAt; stp = gStep; crest = gCrest; over = gOver;
            continue;
        }
        if (i >= most || t > 14.0) break;
        t += d;
    }
    vec3 look = rd;
    if (hit) {
        n = normalize(n + 1e-6);
        // The floors lie under a skin of liquid that never comes to rest.
        vec2 sw = at * 9.0 + 0.8 * sin(at.yx * 13.0 + 0.6 * gZoom);
        vec3 wet = part > 0.5 && part < 1.5 ? 0.16 * vec3(sin(sw.x + 1.3 * gZoom), sin(sw.y - 1.1 * gZoom), 0.0) : vec3(0.0);
        look = reflect(rd, normalize(n + wet));
    }
    vec3 col = lsSky(look, hit ? 1.0 : 0.0);
    if (hit) {
        float fine = px * t * scale;                       // a pixel, in the court's own measure
        float seen = smoothstep(0.30, 0.04, fine);
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - c1, 4.0);
        float lit = max(dot(n, key), 0.0);
        float ao = 1.0 - 0.65 * smoothstep(18.0, 75.0, float(used));
        float hue = 0.10 * u + 0.05 * sin(th + 0.3 * gZoom) + 0.11 * deep + 0.45 * over;
        float carve = min(2.0 * k1, 1.0) * seen;
        float more = max(2.0 * k1 - 1.0, 0.0);
        vec3 c;
        if (part < 0.5) {
            // Steps: dark lacquer, a bright nosing, and flutes that split again wherever there is room.
            float w = (1.0 - LS_A) / 4.0;
            float x = fract((at.x - LS_A) / w);
            float side = smoothstep(0.35, 0.75, 1.0 - abs(n.z));
            float nose = smoothstep(0.13 + fine / w, 0.03, gF > 0.0 ? x : 1.0 - x) * smoothstep(1.2, 0.3, fine / w) * (1.0 - side);
            float flute = 0.0;
            float fq = 18.0;
            for (int j = 0; j < 3; j++) {
                float e = abs(fract(at.y * fq) - 0.5);
                flute = max(flute, smoothstep(0.36 - fq * fine, 0.46, e) * smoothstep(0.6, 0.15, fq * fine));
                fq *= 3.0;
            }
            c = mix(ink(0.02 + hue + 0.025 * stp), ink(0.60 + hue), side) * (0.04 + 0.60 * lit) + col * (0.10 + 0.9 * fr);
            c = mix(c, ink(mix(0.16, 0.40, side) + hue) * (0.12 + 0.75 * lit), flute * carve * 0.85);
            // Treads near enough are inlaid like the floors.
            c = mix(c, ink(0.12 + hue) * (0.2 + 0.8 * lit), (1.0 - side) * 0.8 * carve * lsInlay(at * 1.308 + vec2(0.02, 0.0), fine));
            c += ink(0.42 + hue) * nose * (0.45 + 0.9 * hat + 1.2 * crest);
        } else if (part < 1.5) {
            // The floor: inlaid.
            c = ink(0.58 + hue) * (0.015 + 0.10 * lit) + col * (0.40 + 0.9 * fr);
            c = mix(c, ink(0.10 + hue) * (0.12 + 0.62 * lit), lsInlay(at * mix(1.0, 1.7320508, more), fine) * min(2.0 * k1, 1.0));
            c *= 1.0 + 0.8 * more;
            c += ink(0.10 + hue) * crest * 0.5;
        } else if (part < 2.5) {
            // Galleries: ribs, and between them glass with light behind, a bay to a note.
            float bay = floor((at.x - LS_IN) * 12.0 / (LS_A - LS_IN) + 0.5);
            float note = sndChroma(mod(bay * 5.0, 12.0));
            note = note * note * live;
            float rib = smoothstep(0.35, 0.7, stp);
            float pane = smoothstep(0.25, 0.45, abs(fract(at.y * 26.0) - 0.5)) * smoothstep(0.02, 0.005, fine) * carve;
            vec3 glass = ink(0.36 + hue + 0.05 * bay) * (0.22 + 1.25 * note + 0.5 * crest) * (0.45 + 0.55 * c1) * (1.0 - 0.6 * pane);
            c = mix(glass + col * fr, ink(0.08 + hue) * (0.10 + 0.9 * lit) + col * (0.15 + 0.5 * fr), mix(0.5, rib, seen));
        } else if (part < 3.5) {
            c = mix(ink(0.45 + hue), vec3(1.0, 0.86, 0.6), 0.35) * (0.25 + 0.8 * lit + 0.5 * hat + crest);
        } else {
            float bands = 0.5 + 0.5 * cos(24.0 * th);
            c = mix(ink(0.40), vec3(1.0, 0.85, 0.6), 0.3) * (0.10 + 0.5 * lit + 0.8 * smoothstep(0.6, 1.0, bands)) + col * 0.6;
        }
        c += mix(ink(0.4), vec3(1.0, 0.95, 0.88), 0.6) * pow(max(dot(look, key), 0.0), 36.0) * (0.45 + 0.5 * hat) * seen;
        c *= ao;
        // Where the courts are too small to see they are light.
        vec3 heart = ink(0.40 + 0.06 * u) * (0.55 + 0.5 * bass);
        c = mix(heart, c, mix(1.0, smoothstep(0.5, 0.10, fine), 1.0));
        float mist = 1.0 - exp(-(0.020 - 0.018 * uBackLayer) * t * t);
        col = mix(c, ink(0.55) * 0.14, clamp(mist, 0.0, 0.85));
    }
    col *= 1.0 - 0.16 * smoothstep(0.8, 2.0, length(uv));
    col /= 1.0 + 0.35 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.7 * neonGlow()), 1.0);
}
