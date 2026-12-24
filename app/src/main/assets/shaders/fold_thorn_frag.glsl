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
//#include lib_shade

// Fold Thorn: a thorned seed that blooms and closes.
//
// Shape and fractal family: a hybrid Julia set in quaternions. Each round folds the point (the burning ship's abs),
// squares it, turns it a little in four dimensions and adds a constant; as the constant and the turning walk, the core
// goes from stacked agate to a cage, to a knot of buds, to a banded globe. Round it stand three whorls of great curved
// thorns, toothed, their teeth toothed, wrung about the stem: shut they are a spined pod, open a star. Briars wind
// round the whole. Floor and sky are the same folding in the plane: about its coast stand rings of thorns, twice as
// many on each ring as on the one outside it, all the way in.
//
// Music
//   bars         the core takes another form, the husk leans open or shut, the eye goes on round it
//   bass         the husk breathes, the core swells
//   kick         a ring runs out from the stem through husk, floor and sky, and sap runs along the briars
//   snare        the teeth of the thorns shoot out, and the core is jolted in its fourth dimension
//   notes        every great thorn is a note, and burns when it sounds
//   mids         wring the husk and stir the ground
//   hats, treble the toothed edges, the threads in the agate, the thorns of floor and sky
//   build        bar by bar the thorns close over the core, wring tighter, and the briars draw in
//   drop         it bursts open into a star seen from above, the core comes free, the briars are flung wide, and the
//                eye dives down among the thorns
//
// Knobs: 0 PULSE how hard the music strikes; 1 TEXTURE smooth blades and pebbles, to teeth on teeth and deep agate;
// 2 FLOW from straight thorns to a wrung bud on a stirred ground; 3 TONE from black with burning edges to full colour;
// 4 BUILD pod to star; 5 SPACE from close in to far off in a great briar.
// Morph walks the constant on, Warp wrings, Turbulence stirs the ground, Formula squares by another turning and draws
// the thorns thin, Spawn adds briars, Fractal adds rounds, the layers move briars and ground, Life opens small copies,
// Soft shadows and Escape colour do as they say.
//
// Cost: at most 84 steps of one core (9 rounds), three whorls and one briar, 8 more at the hit, and one plane of 14
// rounds; no noise, no texture. Written from scratch.

#define T_TAU 6.2831853
#define T_RATE(k) (T_TAU * float(k) / 7100.0)
#define T_STEPS 84
#define T_INKS 24
#define T_WHORLS 3
#define T_KEY vec3(0.4663, 0.8393, -0.2798)

vec3 gInk[T_INKS];
float gPulse;
float gKick;
float gSnare;
float gHat;
float gBass;
float gMid;
float gTre;
float gStep;
float gHue;
float gBody;
float gEdge;
float gPixel;
/** The kick, a ring on its way out: how far, how strong. */
float gWave;
float gWaveUp;

/** The core: the constant, how it is turned between squarings, how sharp the folds are, its size. */
vec4 gConst;
vec4 gSpin;
float gSoft;
float gCoreR;
int gDeep;
float gSides;
float gWind;

/** The husk: for each whorl how its thorns curve, how long and how wide they are, where they stand. */
vec4 gHusk[T_WHORLS];
float gTeeth;
/** No thorn reaches further than this from the root. */
float gReach;
float gWring;
float gFieldAt;
float gLobes;

/** The briars: how far out, how thick, how far apart, how long their thorns are. */
vec4 gBriar;
float gCoil;
float gFloor;
vec3 gEye;
float gStir;
float gTide;
vec2 gField;
vec2 gFieldTurn;

/** What was nearest: 0 the core, 1 a husk thorn, 2 a briar. */
float gWho;
vec4 gOrbit;
vec4 gLeaf;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}

float soft(float x) { return sqrt(x * x + gSoft); }
float saw(float x) { return abs(fract(x) - 0.5) * 2.0; }

/** p folded into one of n mirrored sectors round the upright axis. */
vec3 sector(vec3 p, float n, float off) {
    float w = T_TAU / n;
    float a = atan(p.z, p.x) + off * w;
    a = abs(mod(a + 0.5 * w, w) - 0.5 * w);
    p.xz = length(p.xz) * vec2(cos(a), sin(a));
    return p;
}

/** The core: z -> |z|, turned, squared, plus the constant; in quaternions. */
float core(vec3 p) {
    p /= gCoreR;
    float far_ = length(p);
    if (far_ > 1.75) return (far_ - 1.6) * gCoreR;
    // Wound, so that nothing in it is ever the same left and right.
    p.xz = turn(gWind * p.y) * p.xz;
    p = sector(p, gSides, 0.0);
    vec4 q = vec4(p.y, p.x, p.z, 0.0);
    float m = dot(q, q);
    float dz = 1.0;
    vec4 trap = vec4(1.0e3);
    for (int i = 0; i < 10; i++) {
        if (i >= gDeep) break;
        q.yz = vec2(soft(q.y), soft(q.z));
        if ((i & 1) == 1) q.x = soft(q.x);
        dz *= 2.0 * sqrt(m);
        q = vec4(q.x * q.x - dot(q.yzw, q.yzw), 2.0 * q.x * q.yzw);
        q.xy = vec2(gSpin.x * q.x - gSpin.y * q.y, gSpin.y * q.x + gSpin.x * q.y);
        q.xz = vec2(gSpin.z * q.x - gSpin.w * q.z, gSpin.w * q.x + gSpin.z * q.z);
        q += gConst;
        m = dot(q, q);
        trap = min(trap, vec4(m, abs(q.x), abs(q.y), abs(q.z + 0.2)));
        if (m > 60.0) break;
    }
    gOrbit = trap;
    if (m < 4.0) return -0.001;
    return 0.25 * sqrt(m) * log(m) / dz * gCoreR * 0.8;
}

/** One whorl of the husk: a ring of great curved thorns, toothed, their teeth toothed. */
float whorl(vec3 p, vec4 h, float off, float id) {
    vec3 q = sector(p, gLobes, off);
    // Along a circle's arc: straight up at the root, bending in to close or out to open.
    vec2 root = vec2(0.30 + 0.05 * id, -1.25);
    vec2 v = q.xy - root;
    float k = h.x;
    // Leaning first, curving after.
    v = turn(h.w) * v;
    vec2 c = vec2(-1.0 / k, 0.0);
    vec2 o = v - c;
    float r = length(o);
    float sg = sign(k);
    float along = atan(o.y, o.x * sg) / abs(k);
    float n = (r - 1.0 / abs(k)) * sg;
    float x = along / h.y;
    if (x < -0.15) return length(v) * 0.8;
    float keep = clamp(x, 0.0, 1.0);
    float body = h.z * pow(1.0 - keep, 0.75) * (0.55 + 1.1 * keep * (1.0 - keep) * 2.0);
    float tooth = saw(along * 3.2 + 0.25) * 0.55 + saw(along * 9.6) * 0.22;
    float wide = body * (1.0 + gTeeth * tooth);
    float over = max(along - h.y, -along);
    vec2 e = vec2(q.z - wide, abs(n - 0.35 * q.z * q.z / max(body, 0.05)) - 0.22 * body);
    float d = max(max(e.x, e.y), over);
    d = d > 0.0 ? length(max(vec3(e, over), 0.0)) : d;
    gLeaf = vec4(x, q.z / max(wide, 0.01), id, n);
    return d * 0.55;
}

/** The briars: strands wound about the whole, thorned. */
float briar(vec3 p) {
    float r = length(p.xz);
    float out_ = r - gBriar.x;
    if (abs(out_) > 1.3) return abs(out_) - 0.9;
    float a = atan(p.z, p.x);
    float R = gBriar.x + 0.22 * sin(2.0 * a + 1.3 * p.y + gCoil);
    float cell = gBriar.z;
    float y = p.y - cell * 2.0 * a / T_TAU - 0.15 * sin(3.0 * a + gCoil) - gCoil * 0.2;
    float row = floor(y / cell);
    y = (y / cell - row - 0.5) * cell;
    vec2 s = vec2(r - R, y * 0.9);
    float l = length(s);
    float th = atan(s.y, s.x);
    float u = a * 14.0 / T_TAU * 2.0;
    float bit = 0.75 + 0.25 * cos(3.0 * th + 6.0 * a);
    // Thin where it would come between the eye and the flower.
    float shy = smoothstep(1.7, 3.8, length(p - gEye));
    float d = l - gBriar.y * bit * (-0.4 + 1.4 * shy);
    float bare = d;
    // Thorns, each turned a golden angle on from the last.
    float j = floor(u);
    float f = (u - j - 0.5) * T_TAU * gBriar.x / 28.0;
    float g = 2.399 * j + row;
    vec2 dir = vec2(cos(g), sin(g));
    float up = dot(s, dir);
    float side = length(vec2(f - 0.25 * up * up, s.x * dir.y - s.y * dir.x));
    float th2 = max(side - 0.13 * shy * max(1.0 - up / (gBriar.w * (0.1 + 0.9 * shy)), 0.0) + 0.03 * (1.0 - shy), -up);
    d = min(d, max(th2 * 0.9, up - gBriar.w));
    gLeaf = vec4(d < bare - 0.002 ? up / gBriar.w : 0.0, a, 9.0, l);
    return d * 0.7;
}

float map(vec3 p) {
    float d = core(p);
    float e = briar(p);
    vec4 thorn = gLeaf;
    // The husk is wrung about its stem.
    p.xz = turn(gWring * (p.y + 1.25) / (1.0 + 0.06 * dot(p.xz, p.xz))) * p.xz;
    float who = 0.0;
    vec4 leaf = vec4(0.0);
    // Too far off for any thorn to reach.
    float off = length(p + vec3(0.0, 1.25, 0.0)) - gReach;
    if (off > 0.3) {
        if (off < d) { d = off; who = 1.0; }
    } else for (int i = 0; i < T_WHORLS; i++) {
        float h = whorl(p, gHusk[i], 0.5 * float(i), float(i)) / (1.0 + abs(gWring) * (0.5 + 0.4 * length(p.xz)));
        if (h < d) { d = h; who = 1.0; leaf = gLeaf; }
    }
    if (e < d) { d = e; who = 2.0; leaf = thorn; }
    gLeaf = leaf;
    gWho = who;
    return d;
}

/** The same folding in the plane, for floor and sky: z -> |z|^2 + c. px is what a pixel covers. */
vec3 plane(vec2 z, float px, float lift) {
    float r = length(z);
    float on = r - gWave;
    z *= 1.0 + gWaveUp * 0.16 * on * exp(-5.0 * on * on);
    z += gStir * 0.16 * vec2(sin(3.1 * z.y + gTide), sin(2.7 * z.x - 0.8 * gTide + 1.0));
    z += gStir * 0.06 * vec2(sin(6.3 * z.y - 1.2 * gTide + 2.0), sin(5.9 * z.x + gTide));
    z = vec2(gFieldTurn.x * z.x - gFieldTurn.y * z.y, gFieldTurn.y * z.x + gFieldTurn.x * z.y);
    float m = 0.0;
    float dz = 1.0;
    float n = 0.0;
    vec2 trap = vec2(1.0e3);
    for (int i = 0; i < 14; i++) {
        z = vec2(z.x, soft(z.y));
        dz *= 2.0 * length(z);
        z = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + gField;
        m = dot(z, z);
        trap = min(trap, vec2(abs(z.x + 0.3 * z.y), abs(m - 0.35)));
        if (m > 200.0) break;
        n += 1.0;
    }
    float sn = m > 4.0 ? n + 1.0 - clamp(log2(log2(m)) - 2.934, 0.0, 1.0) : 16.0;
    float edge = m > 4.0 ? 0.5 * sqrt(m) * log(m) / dz : 0.0;
    float w = max(px, 0.002);
    float line = exp(-edge * edge / (9.0 * w * w)) * 0.35 + 0.65 * exp(-edge / (0.03 + 4.0 * w));
    float thread = smoothstep(0.10, 0.0, trap.x) + 0.7 * smoothstep(0.08, 0.0, trap.y);
    vec3 c = ink(gHue + 0.50 + 0.05 * sn) * (0.05 + 0.32 * saw(0.5 * sn + 0.15 * gStep));
    c += ink(gHue + 0.30 + 0.06 * sn) * smoothstep(0.84, 0.98, saw(sn)) * 0.35 * smoothstep(0.05, 0.0, px * length(vec2(1.0, dz * 0.1)) / max(sqrt(m), 1.0));
    if (m > 4.0) {
        // Thorns about thorns: at each level of the escape a ring of them, twice as many as on the last, tips outward.
        float per = 1.7 * px * dz / sqrt(m);
        float soft_ = 1.0 - smoothstep(0.25, 0.9, per);
        float on2 = saw(5.0 * atan(z.y, z.x) / T_TAU + 0.5);
        float up = fract(sn);
        float body = up * (0.9 - 0.35 * saw(3.0 * up));
        float in_ = body - on2;
        float aa = 0.02 + 1.5 * per;
        float fill = smoothstep(-aa, aa, in_) * soft_;
        c = mix(c, ink(gHue + 0.40 + 0.07 * floor(sn)) * (0.10 + 0.45 * up), fill);
        c += ink(gHue + 0.05 * floor(sn)) * exp(-in_ * in_ / (0.004 + aa * aa)) * soft_ * (0.5 + 0.8 * lift) * smoothstep(0.0, 0.2, up);
    }
    if (m < 4.0) {
        // Inside the set: the orbit's own rings.
        line = 0.55 * smoothstep(0.5, 1.0, saw(7.0 * trap.y + 0.1 * gTide));
        c = ink(gHue + 0.50 + 0.5 * trap.y) * (0.05 + 0.25 * saw(3.0 * trap.x));
    }
    c += ink(gHue + 0.46 + 0.10 * trap.y) * line * 0.75;
    c += ink(gHue + 0.12 + 0.3 * trap.x) * thread * (0.30 + 0.8 * lift);
    return c;
}

void setup() {
    for (int i = 0; i < T_INKS; i++) {
        vec3 c = pal(float(i) / float(T_INKS));
        float l = dot(c, vec3(0.3, 0.6, 0.1));
        c = max(mix(vec3(l), c, 1.12), 0.0);
        gInk[i] = c * mix(c, vec3(1.0), 0.15);
    }
    float k3 = clamp(uKnob[3], 0.0, 1.0);
    gBody = k3 < 0.5 ? mix(0.12, 1.0, 2.0 * k3) : mix(1.0, 1.6, 2.0 * k3 - 1.0);
    gEdge = k3 < 0.5 ? mix(2.6, 1.0, 2.0 * k3) : 1.0;
    float drive = clamp(SND_DRIVE * 1.4, 0.0, 1.0);
    gPulse = 2.0 * uKnob[0] * drive;
    gKick = clamp(sndShaped(SND_KICK_ENV), 0.0, 1.0);
    gSnare = clamp(sndShaped(SND_SNARE_ENV), 0.0, 1.0) * gPulse;
    gHat = clamp(sndShaped(SND_HAT_ENV), 0.0, 1.0) * gPulse;
    gBass = clamp(sndLevel(SND_BASS_ATT) - 0.5, -0.4, 0.6) * gPulse;
    gMid = clamp(sndLevel(SND_MID_ATT) - 0.5, -0.4, 0.8) * gPulse;
    gTre = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) * gPulse;
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float ease = smoothstep(0.0, 0.42, ph);
    gStep = max(SND_BAR_COUNT + ease - 1.0, 0.0);
    bool build = abs(SND_SECTION_STATE - 2.0) < 0.5;
    bool drop = abs(SND_SECTION_STATE - 3.0) < 0.5;
    float bars = SND_SECTION_BARS + ph;
    float climb = SND_CLIMB;
    float shut = 1.0 - exp(-0.55 * climb);
    float open = SND_IN_DROP;
    float slow = uTime * T_RATE(110);
    gStir = 0.15 + 1.1 * uKnob[2] + 0.8 * neonFlow() + 0.6 * neonChaos();
    gTide = 0.45 * SND_MID_TIME + 0.15 * SND_BASS_TIME;

    gHue = 0.97 + 0.03 * gStep + 0.5 * neonKnob(3) + 0.30 * open;
    gWave = 6.0 * (1.0 - gKick);
    gWaveUp = gKick * gPulse;

    // The core goes from form to form, a step a bar.
    float f = 0.45 * gStep + 2.0 * neonForm() + 0.12 * SND_MID_TIME * uKnob[2];
    vec4 w = vec4(0.5 + 0.5 * cos(f), 0.5 + 0.5 * cos(f - 1.571), 0.5 + 0.5 * cos(f - 3.142), 0.5 + 0.5 * cos(f - 4.712));
    w *= w * w;
    w = mix(w, vec4(0.5, 0.0, 0.0, 0.5), 0.6 * open);
    w /= dot(w, vec4(1.0));
    gConst = w.x * vec4(-0.3, -0.56, 0.0, 0.0) + w.y * vec4(-0.3, -0.72, 0.0, 0.0) + w.z * vec4(-0.45, -0.45, -0.3, 0.0) + w.w * vec4(-0.45, -0.45, -0.3, 0.0);
    vec2 a = w.x * vec2(1.50, 0.0) + w.y * vec2(1.50, 0.0) + w.z * vec2(0.95, 0.95) + w.w * vec2(1.40, 1.35);
    a += clamp(uFormula, 0.0, 1.0) * (1.0 - 0.8 * open) * vec2(-0.55, 0.75);
    gConst += clamp(uFormula, 0.0, 1.0) * (1.0 - 0.8 * open) * vec4(-0.15, 0.25, -0.25, 0.1);
    a += 0.10 * gMid * vec2(1.0, -1.0) + 0.12 * gSnare;
    gConst.w += 0.06 * sin(0.7 * f);
    gSpin = vec4(cos(a.x), sin(a.x), cos(a.y), sin(a.y));
    gSoft = 0.0006;
    gCoreR = 1.5 * (1.0 + 0.07 * gBass + 0.35 * open);
    gDeep = int(mix(4.0, 9.0, uKnob[1]) + 1.5 * clamp(uFractal, 0.0, 1.0) + 0.5);
    gSides = 5.0;
    gWind = 1.1 + 0.5 * gWring;
    gLobes = 5.0;
    gWring = 1.5 * (uKnob[2] - 0.25) * uKnob[2] + 0.8 * neonFlow() + 0.35 * shut + 0.10 * gMid;
    gFieldAt = 0.95 * exp2(1.6 * neonKnob(5)) * (1.0 + 0.4 * uBackLayer);

    // Husk: closed, a claw; open, a star.
    float bloom = 0.42 + 0.22 * sin(0.8 * gStep + 0.5) + 0.18 * gBass;
    bloom = mix(bloom, 0.0, shut);
    bloom = mix(bloom, 1.0, open);
    bloom = clamp(bloom + 1.5 * neonKnob(4), 0.0, 1.0);
    gReach = 0.0;
    for (int i = 0; i < T_WHORLS; i++) {
        float k = float(i);
        float b = clamp(bloom * 1.25 - 0.13 * (2.0 - k), 0.0, 1.1);
        gHusk[i] = vec4(mix(0.62, mix(-0.42, -0.24, open), b) + 0.02, 2.2 + 0.35 * k + (1.6 - 0.5 * k) * open, (0.42 - 0.04 * k + 0.16 * open) * (1.0 - 0.45 * clamp(uFormula, 0.0, 1.0)), mix(-0.62, -0.95 - 0.15 * k * open, b));
        gReach = max(gReach, gHusk[i].y + 0.05 * k + 0.55);
    }
    gTeeth = 0.05 + 1.4 * uKnob[1] + 0.5 * gSnare + 0.5 * clamp(uFractal, 0.0, 1.0);
    gBriar = vec4(mix(mix(2.7, 2.0, shut), 5.8, open) * exp2(1.1 * neonKnob(5)) * (1.0 + 0.3 * uFrontLayer), 0.115 * (1.0 + 0.5 * uFrontLayer), 2.3 / (1.0 + 1.2 * clamp(uSpawn, 0.0, 1.0)), 0.42);
    gCoil = 0.5 * gStep + slow;
    gFloor = -1.45;
    float g = 0.35 * f + slow;
    gField = vec2(-0.72 + 0.22 * sin(g), -0.16 + 0.20 * sin(1.3 * g + 1.0));
    gFieldTurn = vec2(cos(0.1 * gStep), sin(0.1 * gStep));
}

void main() {
    vec2 uv = growBirths2(view());
    setup();
    bool drop = abs(SND_SECTION_STATE - 3.0) < 0.5;
    float open = SND_IN_DROP;
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    float yaw = 0.55 * gStep;
    float el = mix(0.42 + 0.30 * sin(1.3 * gStep), 1.12 - 0.75 * smoothstep(0.5, 1.9, SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0)) + 0.35 * sin(0.8 * max(SND_SECTION_BARS + SND_BAR_PHASE - 1.9, 0.0)), open);
    float away = mix(4.3 + 0.7 * cos(0.9 * gStep), 6.8 - 2.4 * smoothstep(0.5, 1.9, SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0)), open) * exp2(1.3 * neonKnob(5));
    rd.yz = turn(-el) * rd.yz;
    rd.xz = turn(yaw) * rd.xz;
    ro = vec3(0.0, 0.0, -away);
    ro.yz = turn(-el) * ro.yz;
    ro.xz = turn(yaw) * ro.xz;
    gEye = ro;

    float pix = 1.0 / (uCamFocal * uResolution.y * 0.5);
    float tf = rd.y < -1.0e-3 ? (gFloor - ro.y) / rd.y : 1.0e3;
    float t = 0.05;
    bool hit = false;
    float used = 0.0;
    float glow = 0.0;
    float n = min(uSteps * 0.82, float(T_STEPS));
    float far = min(12.0, tf);
    vec3 col;
    vec3 nor = vec3(0.0);
    vec3 p = ro;
    float who = 0.0;
    vec4 orb = vec4(0.0);
    vec4 leaf = vec4(0.0);
    vec2 e = vec2(1.0, -1.0);
    int taps = 0;
    float reach = 0.0;
    float shade = 1.0;
    // The march, and then the four looks for the way the surface faces, in one loop.
    for (int i = 0; i < T_STEPS + 8; i++) {
        vec3 k = vec3(0.0);
        if (hit) {
            if (taps == 4) nor = length(nor) > 1.0e-9 ? normalize(nor) : -rd;
            if (taps > 7 || (taps > 3 && uShadow <= 0.0)) break;
            k = taps == 0 ? e.xyy : taps == 1 ? e.yyx : taps == 2 ? e.yxy : e.xxx;
            reach = 0.06 * exp2(1.1 * float(taps - 4));
        } else if (float(i) >= n || t > far) break;
        gPixel = pix * t;
        float d = map(!hit ? ro + rd * t : taps < 4 ? p + k * max(gPixel, 0.0008) : p + 0.015 * nor + T_KEY * reach);
        if (hit) {
            if (taps < 4) nor += k * d;
            else shade = min(shade, clamp(1.8 * d / reach + 0.05, 0.0, 1.0));
            taps++;
            continue;
        }
        used = float(i);
        if (d < gPixel) { hit = true; p = ro + rd * t; who = gWho; orb = gOrbit; leaf = gLeaf; continue; }
        if (gWho < 0.5) glow += exp(-14.0 * d) * min(d, 0.06);
        t += d * 0.9;
    }
    float occ = clamp(1.2 - used / n, 0.12, 1.0);
    bool ground = !hit && tf < 24.0;
    vec2 at = (ground ? 0.42 * (ro + rd * tf).xz : 0.85 * vec2(atan(rd.x, 1.2 + rd.z), rd.y + 0.4)) * gFieldAt;
    vec3 back = plane(at, ground ? 0.42 * pix * tf / max(abs(rd.y), 0.1) : 0.8 * pix, ground ? gHat : gTre);
    back = mix(back, ink(gHue + 0.60) * 0.22 + ink(gHue + 0.06) * 0.06, exp(-5.0 * abs(rd.y + 0.03)));
    col = back;
    if (hit) {
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        vec3 L = T_KEY;
        shade = shadeLight(shade, 1.0);
        float esc = shadeEscape(shadeTrapPoint(orb.x));
        float dif = 0.22 + 0.78 * clamp(dot(nor, L), 0.0, 1.0) * shade;
        float spec = pow(clamp(dot(reflect(rd, nor), L), 0.0, 1.0), 22.0) * shade;
        if (who < 0.5) {
            vec3 base = ink(gHue + 0.06 + 1.5 * esc);
            // Agate: each ring of it a colour, a bright thread between, finer rings within.
            float v = 5.0 * sqrt(orb.x) + 2.0 * orb.z + 0.12 * gTide;
            float fine = 1.0 - smoothstep(0.02, 0.09, gPixel * 8.0);
            base = mix(base, ink(gHue + 0.62 + 0.1 * floor(v)), 0.75 * smoothstep(0.35, 0.65, saw(0.5 * v)));
            base *= 0.55 + 0.6 * saw(3.0 * v) * fine + 0.3 * (1.0 - fine);
            base = mix(base, ink(gHue + 0.30), smoothstep(0.14, 0.0, orb.y));
            col = base * dif * occ * gBody * 1.3 + spec * 0.5 + rim * ink(gHue + 0.3) * gEdge * 0.6;
            col += ink(gHue + 0.14) * (smoothstep(0.10, 0.0, orb.z) + 0.6 * smoothstep(0.88, 0.98, saw(v))) * (0.6 + 0.8 * gHat) * occ;
        } else if (who < 1.5) {
            // Beetle shell: the colour slides with the angle.
            vec3 base = ink(gHue + 0.46 + 0.32 * ndv + 0.05 * leaf.z + 0.08 * leaf.x);
            // Each thorn is a note.
            vec2 fl = turn(gWring * (p.y + 1.25) / (1.0 + 0.06 * dot(p.xz, p.xz))) * p.xz;
            float who2 = floor((atan(fl.y, fl.x) / T_TAU + 0.5 * leaf.z / gLobes) * gLobes + 0.5);
            float note = sndChroma(mod(5.0 * who2 + 7.0 * leaf.z + 60.0, 12.0));
            note *= note * (0.2 + 0.8 * min(gPulse, 2.0));
            float ring = length(p) - gWave;
            ring = exp(-4.0 * ring * ring) * gWaveUp;
            float vein = smoothstep(0.12, 0.0, abs(abs(leaf.y) - 0.45 * saw(7.0 * leaf.x)));
            col = base * dif * occ * gBody * (0.35 + 0.65 * ndv) + spec * 0.9 * mix(base, vec3(1.0), 0.5);
            col += ink(gHue + 0.1) * (vein * 0.35 + smoothstep(0.75, 1.0, abs(leaf.y)) * (0.5 + gHat) * gEdge) * occ;
            col += base * (0.8 * note + 1.2 * ring) + ink(gHue + 0.1) * vein * note;
            col += rim * ink(gHue + 0.75) * gEdge * 0.7;
        } else {
            vec3 base = ink(gHue + 0.80 + 0.15 * leaf.x);
            col = base * dif * occ * gBody * 0.7 + spec * 0.6 + rim * ink(gHue + 0.05) * gEdge * 0.8;
            // The kick runs along them as sap.
            float sap = fract(leaf.y / T_TAU * 2.0 - 0.6 * (1.0 - gKick)) - 0.5;
            col += ink(gHue + 0.05) * (smoothstep(0.5, 1.0, leaf.x) * 0.7 + 1.6 * gWaveUp * exp(-60.0 * sap * sap));
        }
        col = mix(col, back, 1.0 - exp(-0.0025 * t * t));
    }
    col += ink(gHue + 0.06) * glow * (1.0 + 0.8 * gWaveUp) * neonGlow();
    col *= 1.2;
    col = col * (1.0 + 0.15 * col) / (1.0 + 0.42 * col);
    fragColor = vec4(grade(col), 1.0);
}
