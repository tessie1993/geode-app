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

// Lucid Vortex: a street of waterspouts between two seas, each spout wound with whirls that are wound with whirls.
//
// Fractal family: Karman's vortex street, taken of itself. Two rows of whirls, turning opposite ways, have an exact flow:
// one complex function (lvStreet) whose angle says how far round a whirl you are and whose size says how deep in. Those two
// numbers are again a plane, with every square still a square, so the same street can be laid out on it: whirls on rings round
// each whirl, all the way in, and on those once more. Along the edges of the eyes the dye is folded ever finer.
//
// THE SEAS below and above rise and sink to meet in a spout wherever a whirl stands. THE MAELSTROM is the same street
// laid round a point by the logarithm: rows that spiral in for ever, the sky gone, the spouts loose horns.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       thickens the spouts and drives the flow (its clock)
//   kick       a wall of water runs out from us over both seas, the dye alight on it
//   snare      wrings the whirls: every spiral snaps tighter and lets go
//   notes      light the whirls that ride on the spouts, one to a note
//   mids       carry us down the street, and roughen the water
//   hats       light the crests
//   build      bar by bar the seas close in, the whirls rise as knots, the street winds up
//   drop       a ring bursts outward and leaves the maelstrom behind it, seen from above
//   section    another heading and other colours
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Surge        how high the kick's wall stands, how much the spouts swell
//   TEXTURE  Dye          broad quiet bands .. dye folded into fine lines
//   FLOW     Winding      whirls in rings .. whirls in tight spirals
//   TONE     Tide         the colours
//   BUILD    Whirls       thin smooth spouts .. thick ones, the whirls on them knots and shells
//   SPACE    Gap          two seas that nearly touch .. a high open hall
//
// Speed runs the clocks. Morph lifts the whirls, Warp winds them, Turbulence chops the water, Spawn thickens the spouts, Fractal
// folds the dye once more, Front layer swells the relief, Back layer clears the far air.
//
// Written from scratch from the published flow; no code was taken from any published shader.

#define LV_TAU 6.2831853
#define LV_STEPS 88
#define LV_INKS 12
#define LV_H 1.0
#define LV_P 2.0
#define LV_N 4.0

vec3 gInk[LV_INKS];
float gHall;      // half the way between the seas
float gCore;      // how thick a spout is
float gBlend;     // how wide the seas run up into it
float gWind;
vec2 gRun;        // how far the whirls have gone round, and in
float gKnot;
float gChop;
float gTime;
float gWaveAt;
float gWaveK;
float gSwell;
float gRip;       // how far the upper sea is torn away
float gDropR;     // the maelstrom reaches this far
float gFunnel;
float gDrop;
vec2 gGo;         // how far down the street
float gHat;

// what lvMap() met
vec2 gC1;         // place in the first whirl's own street
float gG;         // how many times finer that is
float gRing;
float gNear;      // from the nearest core
float gHoop;
float gFar;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/**
 * The street at z (x along it, y across, more streets beside it by mirrors). xy: how far round, how far in; z: the distance
 * to the nearest core; w: 1 at the cores of one row, -1 at the other's.
 */
vec4 lvStreet(vec2 z) {
    z.y = LV_P - abs(mod(z.y + LV_P, 4.0 * LV_P) - 2.0 * LV_P);
    vec2 a = 0.5 * vec2(z.x, z.y - LV_H), b = 0.5 * vec2(z.x, z.y + LV_H);
    vec2 ea = exp(vec2(a.y, b.y));
    vec2 ch = 0.5 * (ea + 1.0 / ea), sh = 0.5 * (ea - 1.0 / ea);
    float sn = sin(a.x), cs = cos(a.x);
    vec2 u = vec2(sn * ch.x, cs * sh.x);        // sine: zero in the one row
    vec2 v = vec2(cs * ch.y, -sn * sh.y);       // cosine: zero in the other
    float u2 = dot(u, u) + 1e-7, v2 = dot(v, v) + 1e-7;
    vec2 q = vec2(dot(u, v), u.y * v.x - u.x * v.y);
    return vec4(atan(q.y, q.x), 0.5 * log(u2 / v2), 2.0 * inversesqrt(1.0 / u2 + 1.0 / v2), (v2 - u2) / (u2 + v2));
}

float lvSmin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - 0.25 * h * h * k;
}

float lvMap(vec3 p) {
    float r = max(length(p.xy), 1e-4);
    gFar = r;
    float s = 1.0;
    vec2 q = p.xy + gGo;
    float z = p.z;
    float hoop = r - gDropR;
    float top = gHall + gRip;
    if (hoop < 0.0) {
        // The maelstrom: once round is two whirls, and every such turn further in is the same again, smaller.
        s = 2.0 / r;
        float l = log(r);
        q = vec2(2.0 * atan(p.y, p.x) + 1.1 * l, 2.0 * l - gGo.x * 0.35);
        z = (p.z - gFunnel * r) * s;
        top = gHall * 7.0;
    }
    gRing = gWaveK * exp(-2.0 * (r - gWaveAt) * (r - gWaveAt));
    vec4 w = lvStreet(q);
    float core = gCore;
    // Under an open sky the spouts taper to a point.
    float open_ = hoop < 0.0 ? 1.0 : min(gRip, 1.0);
    float high = z + gHall;
    core *= mix(1.0, 1.35 - 0.95 * high, open_);
    float swell = 0.45 * gRing + gSwell * (1.0 - open_) * sin(q.x - 0.8 * gTime) * cos(1.5708 * q.y);
    float floor_ = high - swell;
    float seas = min(floor_, top - z - swell);
    float d = lvSmin(seas, w.z - core, gBlend);
    // The chart on it all: on the seas the flow's own, on the spouts going on up them.
    float up = max(seas, 0.0) / max(w.z, 0.7 * gCore);
    vec2 c = vec2(w.x, w.y - w.w * up);
    c.x += gWind * c.y;
    c = LV_N * c + gRun;
    float g = LV_N / max(w.z * (1.0 - 0.35 * smoothstep(1.0, 2.4, w.z)), 0.7 * gCore) * (1.0 + 0.4 * abs(gWind));
    gC1 = c;
    gG = g * s;
    gNear = w.z;
    // The whirls stand out of the water: a shell round each core, sunk in the middle.
    float slim = smoothstep(3.0, 0.9, d * g);
    if (slim > 0.0) {
        vec4 k = lvStreet(c);
        float shell = exp(-1.1 * k.z * k.z) - 0.75 * exp(-7.0 * k.z * k.z);
        float arms = 0.5 + 0.5 * cos(2.0 * k.x + 2.6 * k.y);
        d -= slim * gKnot * (shell * (0.75 + 0.45 * arms) + 0.10 * arms) / g;
        d *= 1.0 - 0.38 * slim;
    }
    d -= gChop * 0.05 * sin(3.0 * q.x + gTime) * sin(3.0 * q.y - 1.3 * gTime);
    d /= s;
    // The ring that parts the two.
    gHoop = 0.0;
    if (gDropR > 0.02) {
        float e = length(vec2(hoop, p.z + 0.35 * gDropR)) - 0.13 * gDropR - 0.05;
        d = min(d, abs(hoop) + 0.03 * gDropR + 0.01);
        if (e < d) { d = e; gHoop = 1.0; }
    }
    return d;
}

/**
 * Folded dye: the street laid on itself again and again, each time on the whirls of the last, until a pixel can hold no more.
 * c: place in the street, fine: a pixel in the same measure. crest: the bright seams, core: the hearts of the whirls.
 */
vec3 lvDye(vec2 c, float fine, float hue, float deep, out float crest, out float core) {
    vec3 a = ink(0.02 + hue) * 0.05;
    crest = 0.0;
    core = 0.0;
    float full = 1.0;
    for (int i = 0; i < 5; i++) {
        float on = smoothstep(0.7, 0.12, fine) * clamp(deep - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        vec4 k = lvStreet(c);
        float grow = 1.0 / max(k.z, 0.12);
        float w = fine * grow;
        float h = hue + 0.16 * float(i);
        // Two tongues of dye wind into every whirl, one bright and one deep.
        float arm = 0.5 + 0.5 * sin(k.x + (1.3 + gWind) * k.y + (k.w > 0.0 ? 0.0 : 2.0));
        float sheet = smoothstep(0.5 - 0.5 * w - 0.12, 0.5 + 0.5 * w + 0.12, arm);
        float row = 0.5 + 0.5 * k.w;
        a = mix(a, ink(0.10 + h + 0.30 * row) * mix(0.035, mix(0.30, 1.0, row), sheet * sheet), on * (i == 0 ? 0.92 : 0.46 / float(i)));
        // The seam where the water of one row meets the other's, and the lip of each tongue.
        float seam = smoothstep(1.7 * w + 0.03, 0.4 * w, abs(k.y));
        float lip = smoothstep(0.10 + 1.2 * w, 0.02, abs(arm - 0.62)) * smoothstep(1.2, 0.3, w);
        crest = max(crest, on * full * max(seam * 0.8, lip));
        core = max(core, on * full * exp(-9.0 * k.z * k.z));
        full *= 0.80;
        c = 3.0 * vec2(k.x + gWind * k.y, k.y) + gRun * (i % 2 == 0 ? 1.0 : -1.0);
        fine = 3.0 * w * (1.0 + 0.4 * abs(gWind));
    }
    return a;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    gHat = max(min(neonSparkle(), 1.0), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    vec3 clock = uSoundTimeSped;
    float swing = mod(SND_BAR_COUNT, 600.0) + smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float held = 1.0 - exp(-0.45 * SND_CLIMB);
    float pulse = 2.0 * k0;

    float tone = 0.9 * (k3 - 0.5) + 0.97 + 0.21 * sect + 0.05 * SND_CLIMB + 0.07 * SND_CHORD_HUE;
    for (int i = 0; i < LV_INKS; i++) {
        float x = float(i) / float(LV_INKS);
        float t = tone + 0.14 * sin(LV_TAU * x) + 0.46 * smoothstep(0.32, 0.46, x) * smoothstep(0.86, 0.70, x);
        vec3 c = 0.5 + 0.5 * cos(LV_TAU * (vec3(0.0, 0.29, 0.60) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), t);
    }

    gTime = 0.8 * clock.x + 0.4 * clock.y;
    gDrop = drop;
    gHall = mix(2.0, 1.0, held) * mix(0.5, 1.9, k5);
    gHall = mix(gHall, 0.8 * mix(0.75, 1.3, k5), drop);
    gCore = (0.27 + 0.10 * pulse * bass + 0.12 * held + 0.12 * clamp(uSpawn, 0.0, 1.0)) * mix(1.0, 1.2, drop) * mix(0.5, 1.5, k4);
    gBlend = 0.9;
    gWind = 1.5 * (k2 - 0.15) + 0.35 * sin(LV_TAU * 61.0 / 600.0 * swing) + 0.5 * held + 0.35 * neonFlow() + 0.20 * pulse * snare * snare * (3.0 - 2.0 * snare);
    gRun = vec2(mod(0.85 * clock.x + 0.3 * clock.y, LV_TAU * 64.0), mod(0.30 * clock.x + 0.12 * clock.y, 4.0 * LV_P * 32.0));
    gKnot = (mix(0.0, 1.9, k4) + 0.4 * held + 0.4 * neonForm()) * (1.0 + 0.4 * uFrontLayer);
    gChop = 0.25 * neonChaos() + 0.5 * mids;
    gWaveAt = mix(13.0, 2.4, kick);
    gWaveK = pulse * smoothstep(0.02, 0.35, kick);
    gSwell = 0.24 * pulse * (0.6 + 0.6 * bass);
    gFunnel = 0.62;
    float rise = smoothstep(0.0, 0.45, drop);
    gRip = 14.0 * rise * rise;
    gDropR = drop > 0.202 ? exp(mix(-3.5, 3.6, (drop - 0.2) / 0.8)) : 0.0;

    // The eye goes down the street, leaning from one side of the rows to the other.
    float gone = 0.80 * clock.y + 0.55 * clock.x;
    gGo = vec2(mod(gone, LV_TAU * 256.0), -0.55 * cos(gone));
    float lean = 0.30 * sin(gone);
    float yaw = 0.40 * sin(gone) + 0.42 * sin(LV_TAU * 71.0 / 600.0 * swing + 0.8) + 0.2 * clamp(uCamPos.x, -1.5, 1.5);
    float pit = -0.12 + 0.34 * sin(LV_TAU * 89.0 / 600.0 * swing + 1.4) * (1.0 - 0.6 * held);
    vec3 ro = vec3(0.0, 0.0, 0.25 * gHall * sin(0.31 * gone));
    vec3 fw = vec3(cos(yaw) * cos(pit), sin(yaw) * cos(pit), sin(pit));
    // Over the maelstrom: high and outside it, going round.
    float about = 0.30 * clock.x + 0.8 * sect;
    float el = 0.94 + 0.12 * sin(0.5 * clock.x);
    float dist = 3.6 + 0.5 * sin(0.4 * clock.x + 1.0);
    vec3 ro2 = dist * vec3(cos(el) * cos(about), cos(el) * sin(about), sin(el));
    ro = mix(ro, ro2, vec3(vec2(smoothstep(0.15, 0.8, drop)), rise));
    fw = normalize(mix(fw, normalize(vec3(0.0, 0.0, -0.15) - ro2), smoothstep(0.0, 0.8, drop)));
    ro *= 1.0 - 0.15 * uCamDolly * drop;
    lean = mix(lean, 0.25 * sin(0.4 * clock.x), drop);
    vec3 rt = normalize(cross(fw, vec3(0.0, 0.0, 1.0)));
    vec3 up = cross(rt, fw);
    float cl = cos(lean), sl = sin(lean);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.80, 0.95, drop) * mix(0.85, 1.0, narrow);
    vec3 rd = normalize(mat3(rt * cl + up * sl, up * cl - rt * sl, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.3 / (uResolution.y * max(focal, 0.2));

    float t = 0.05;
    bool hit = false;
    int tap = 0;
    int used = 0;
    vec3 n = vec3(0.0);
    vec2 c1 = vec2(0.0);
    float g = 1.0, ring = 0.0, near_ = 1.0, isHoop = 0.0, far = 0.0;
    float last = 0.0, stride = 1e3;
    vec3 glow = vec3(0.0);
    int most = int(clamp(uSteps * 0.72, 36.0, float(LV_STEPS)));
    for (int i = min(int(uLife), 0); i < LV_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = lvMap(ro + rd * t + o * max(0.9 * px * t, 0.0008));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        if (d < -0.7 * px * t && last > px * t) {
            t -= last;
            stride = 0.3 * last;
            last = stride;
            t += last;
            continue;
        }
        if (d < 0.7 * px * t) {
            hit = true;
            c1 = gC1; g = gG; ring = gRing; near_ = gNear; isHoop = gHoop; far = gFar;
            continue;
        }
        if (t > 30.0 || (i >= most && d > 0.03 * t)) break;
        if (i >= most) {
            hit = true;
            c1 = gC1; g = gG; ring = gRing; near_ = gNear; isHoop = gHoop; far = gFar;
            continue;
        }
        last = max(min(d * 0.62, stride), 0.3 * px * t);
        glow += ink(0.30) * exp(-6.0 * d) * last * 0.25 * exp(-0.12 * t);
        t += last;
    }
    // The far air, streaked by the same flow.
    vec2 sky = vec2(atan(rd.y, rd.x) * 3.0, 3.0 * rd.z) + 0.2 * gRun;
    float cr, co;
    vec3 air = lvDye(sky, 3.0 * px, 0.0, 3.0, cr, co) * 0.35;
    air += ink(0.40) * cr * 0.30;
    vec3 haze = air * 0.5 + ink(0.62) * ink(0.62) * 0.14 * exp(-6.0 * rd.z * rd.z);
    vec3 col = haze;
    if (hit) {
        n = normalize(n + 1e-6);
        vec3 p = ro + rd * t;
        float fine = px * t * g / max(-dot(n, rd), 0.35);
        float seen = smoothstep(1.2, 0.2, fine);
        vec3 key = normalize(mix(vec3(0.4, 0.5, 0.55), vec3(0.5, -0.3, 0.75), drop));
        float lit = 0.5 + 0.5 * dot(n, key);
        lit *= lit * (p.z > 0.0 ? mix(0.55, 1.0, drop) : 1.0);
        float cf = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - cf, 3.0);
        float ao = 1.0 - 0.55 * smoothstep(22.0, 80.0, float(used));
        float hue = 0.05 * sin(0.5 * p.x + 0.3 * gTime) + 0.10 * smoothstep(1.2, 0.3, near_) + (p.z > 0.0 ? 0.10 * (1.0 - drop) : 0.0);
        float crest, core;
        float deep = 1.0 + 4.0 * k1 + 0.8 * clamp(uFractal, 0.0, 1.0);
        vec3 c = lvDye(c1, fine, hue, deep, crest, core) * (0.14 + 1.5 * lit);
        c *= mix(0.42, 1.15, smoothstep(2.1, 0.5, near_));
        // Which whirl this is, for its note.
        vec2 id = floor(vec2(c1.x / LV_TAU + 0.5, c1.y / (2.0 * LV_P) + 0.5));
        float note = sndChroma(mod(id.x * 5.0 + id.y * 3.0, 12.0));
        note = note * note * live;
        c += ink(0.42 + hue) * crest * (0.55 + 0.7 * gHat + 0.9 * ring) * (0.4 + 0.6 * lit);
        c += mix(ink(0.12 + hue), vec3(1.0, 0.9, 0.7), 0.25) * core * (0.15 + 1.3 * note + 0.5 * ring);
        c += ink(0.70 + 0.4 * cf) * fr * 0.22;
        c += vec3(1.0, 0.95, 0.88) * pow(max(dot(reflect(rd, n), key), 0.0), 60.0) * (0.16 + 0.4 * gHat) * seen;
        c += ink(0.08 + hue) * ring * 0.35;
        if (isHoop > 0.5) c = ink(0.42) * (0.3 + 1.0 * lit) + ink(0.1) * fr;
        c *= ao;
        float mist = 1.0 - exp(-(0.0055 - 0.0045 * uBackLayer) * t * t * mix(1.0, 0.35, drop));
        col = mix(c, haze, clamp(mist, 0.0, 0.95));
        // Light down the throat of the maelstrom.
        col += ink(0.40) * drop * (0.35 + 0.6 * bass) * exp(-7.0 * far);
    }
    col += glow * (0.6 + 0.8 * bass);
    col *= 1.0 - 0.15 * smoothstep(0.8, 2.0, length(uv));
    col /= 1.0 + 0.35 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 2.2 * neonGlow()), 1.0);
}
