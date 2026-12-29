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

// Fold Lace: curtains of pearls over a still pool, and a rose of pearls behind them.
//
// Fractal family: the limit set of a Kleinian group (the Maskit slice). Two moves of the plane, z -> z + 2 and
// z -> mu + 1/z, are done over and over in every order; what they never empty is a lace of perfect discs, each touching
// the next, down to no size at all. One complex number, mu, is the whole shape: at the edge of the numbers that work
// the lace curls into spirals, inside it opens. Here mu walks along that edge, each curtain a little ahead of the last,
// so no two are the same lace. Every disc is lit as a true hemisphere (its normal falls out of the map's own first and
// second derivatives), and a large pearl holds the whole lace again, thrown back in its edge.
//
// Seven curtains hang from one point and are gathered at another; the pool below gives them back. Behind them turns
// the rose, the same lace wound in rings within rings without end, a string of beads between each two. One liquid,
// warp fed by warp, is the far wall and is what the pearls mirror.
//
// Music: the bass draws the curtains open and the wind through them; the kick sends a ring out through lace, rose and
// wall; the snare jerks odd curtains down and even ones up; the mids swing the rose; notes light the pearls of one size
// each; hats glint; the beads wear the spectrum. In a build the curtains close, are gathered to a lantern, the pool
// falls away, and the point they hang from comes down to the middle, a bar for each. On the drop they are the seven
// rays of a star flying outward over endless rings. Each section starts from another mu and other dyes.
//
// Morph and Formula walk mu, Warp loosens the lace, Turbulence frays the curtains, Spawn parts a second rose from the
// first, Fractal puts lace in smaller pearls, Front layer sizes the curtains, Back layer the rose, Escape colour bands
// the cloth. The knobs: 0 PULSE "Kick and tug" how hard the music pulls; 1 TEXTURE "Thread" thick cut lace to hair;
// 2 FLOW "Wind" hanging still to wound in a spiral; 3 TONE "Dye"; 4 BUILD "Curtains" ribbons to a closed wall;
// 5 SPACE "Distance" one pearl close by to the whole hall.
// Cost: two laces of at most 24 folds, usually under 10; no march, no noise. Written from the mathematics; no code borrowed.

#define LC_TAU 6.2831853
#define LC_FOLDS 24

// The sound, shaped once in hear().
float gKick;
float gSnare;
float gWave;      // how far out the kick's ring has run
float gBeats;     // beats gone by, each one eased
float gBars;
float gClimb;     // bars of this build-up, 0 outside one
float gDrop;
float gTone;
float gPulse;

// What lace() found.
bool gPearl;      // in a pearl, not in the cloth between
vec3 gFace;       // which way the pearl faces there, in the lace's own axes
float gR;         // its radius
vec2 gMid;        // its middle
float gRim;       // how far inside its edge
float gVeil;      // in the cloth: how near the lace, going to 0 at the thread
float gSteps;     // how many folds it took
float gInner;     // the lace inside the pearl: how near its thread; 1 where there is none
float gInR;

vec2 cmul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 cinv(vec2 a) { return vec2(a.x, -a.y) / max(dot(a, a), 1.0e-8); }
mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** The dyes, once round: rose, orchid, violet, ultramarine, sea, jade, gold, coral; the look's palette in them. */
vec3 gInk[8];

void dye() {
    for (int i = 0; i < 8; i++) {
        float t = 0.125 * float(i);
        vec3 own = clamp(vec3(0.53, 0.45, 0.62) + vec3(0.60, 0.38, 0.50) * cos(LC_TAU * (t + vec3(0.06, 0.37, 0.67))), 0.0, 1.0);
        gInk[i] = neonPal(own, t);
    }
}

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 8.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0);
    a.x += max(x - 7.0, 0.0);
    a *= a * (3.0 - 2.0 * a);
    b *= b * (3.0 - 2.0 * b);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b;
}

/** The group's one number at x: just inside the edge of all the numbers that make lace, let out by `slack`. */
vec2 groupAt(float x, float slack) {
    float a = 1.0 - abs(mod(x, 2.0) - 1.0);
    float y = a < 0.05 ? mix(1.996, 1.922, sqrt(a / 0.05))
        : a < 0.25 ? mix(1.922, 1.808, sqrt((a - 0.05) / 0.2))
        : a < 0.5 ? mix(1.808, 1.692, (a - 0.25) / 0.25)
        : a < 0.77 ? mix(1.692, 1.654, (a - 0.5) / 0.27)
        : mix(1.654, 1.742, (a - 0.77) / 0.23);
    return vec2(x, y + slack);
}

/**
 * The limit set of the group of z -> z + 2 and z -> mu + 1/z, in the strip 0 < y < mu.y: z is thrown out of the unit
 * discs along either edge until it leaves the strip (it lay in a pearl, a perfect disc) or can go no further (it
 * lay in the cloth). f is the map's derivative and p its second over its first, so the pearl's own hemisphere comes
 * out exactly, with no second look.
 */
void lace(vec2 z, vec2 mu, float px, int most) {
    vec2 z0 = z;
    vec2 f = vec2(1.0, 0.0);
    vec2 p = vec2(0.0);
    float mag = 1.0;
    float n = 0.0;
    gPearl = false;
    gVeil = 1.0;
    gInner = 1.0;
    gInR = 0.0;
    gR = 1.0;
    gRim = 0.0;
    for (int i = 0; i < LC_FOLDS; i++) {
        if (i >= most) break;
        if (z.y < 0.0 || z.y > mu.y) {
            float side = z.y < 0.0 ? 1.0 : -1.0;
            float h = (side > 0.0 ? -z.y : z.y - mu.y) / mag;
            vec2 g = side * vec2(f.y, f.x) / mag + h * vec2(p.x, -p.y);
            float nn = min(dot(g, g), 0.9999);
            float r = 2.0 * h / (1.0 - nn);
            if (gPearl) { gInR = r; gInner = 2.0 * h; break; }
            gPearl = true;
            gFace = vec3(g, sqrt(1.0 - nn));
            gR = r;
            gRim = 2.0 * h;
            gMid = z0 - g * r;
            gSteps = n;
            if (r < 26.0 * px * exp2(-4.0 * neonKnob(1) - 1.5 * uFractal)) return;
            // A large pearl holds the whole lace again, thrown back in its edge.
            z.y = side > 0.0 ? -z.y : 2.0 * mu.y - z.y;
            f.y = -f.y;
            p.y = -p.y;
            continue;
        }
        if (mag * px > 1.2) break;
        vec2 u = vec2(z.x - 2.0 * floor(0.5 * z.x + 0.5), z.y);
        vec2 t = z - mu;
        t.x -= 2.0 * floor(0.5 * t.x + 0.5);
        float a = dot(u, u);
        float b = dot(t, t);
        if (min(a, b) >= 1.0) break;
        vec2 v = cinv(a < b ? u : t);
        p -= 2.0 * cmul(v, f);
        f = -cmul(f, cmul(v, v));
        z = v + (a < b ? mu : vec2(0.0));
        mag = max(length(f), 1.0e-6);
        n += 1.0;
    }
    if (gPearl) { if (gInR == 0.0) gInner = 1.0 / mag; return; }
    gVeil = 1.0 / mag;
    gSteps = n;
}

/** The one liquid under all of it, warp fed by warp: x a height, y where its lines are. */
vec3 flow(vec2 q, float px) {
    vec2 w = q * 1.25;
    float t = 0.20 * uSoundTimeSped.x;
    float stir = 0.50 + 0.9 * neonKnob(2) + 0.3 * neonFlow() + 0.4 * neonChaos();
    for (int i = 0; i < 4; i++) {
        float k = float(i);
        w += stir * sin(w.yx * (1.3 + 0.25 * k) + vec2(1.3 * k, 2.1 * k) + vec2(1.0, -0.8) * t * (0.7 + 0.2 * k));
    }
    float v = 0.30 * (w.x + 0.7 * w.y) + 0.35 * length(q) - 0.12 * uSoundTimeSped.y;
    float ring = exp(-22.0 * (length(q) - gWave) * (length(q) - gWave)) * gKick;
    v += 0.25 * ring * gPulse;
    float band = abs(fract(3.0 * v) - 0.5) * 2.0;
    float fine = abs(fract(15.0 * v) - 0.5) * 2.0;
    vec3 c = ink(gTone + 0.30 + 0.16 * sin(2.0 * v) + 0.03 * w.x) * (0.05 + 0.24 * band * band);
    c += ink(gTone + 0.45 + 0.10 * v) * 0.16 * smoothstep(0.80, 1.0, fine) * (0.3 + band);
    c += c.brg * 2.2 * smoothstep(0.93, 1.0, band) + ink(gTone - 0.06) * 0.35 * ring;
    return c;
}

/**
 * One pearl or one piece of cloth, as lace() left it: rgb already times its cover, and the cover. `way` turns the
 * lace's axes to the screen's; `bend` is where a pearl mirrors the liquid, `gloss` how much of it.
 */
vec4 dress(vec2 way, float px, float base, float cloth, float sheen, out vec2 bend, out float gloss) {
    bend = vec2(0.0);
    gloss = 0.0;
    float thread = max(1.3 * px, 0.012 * exp2(-5.6 * neonKnob(1)));
    vec3 silver = ink(base - 0.03) * 0.80 + vec3(0.32, 0.27, 0.25);
    if (!gPearl) {
        float line_ = smoothstep(2.0 * thread, 0.5 * thread, gVeil);
        // Contours of the cloth, closing in on the thread.
        float lv = -log2(gVeil + 1.0e-5);
        float c = abs(fract(1.5 * exp2(3.0 * neonKnob(1)) * lv - 0.35 * gBeats) - 0.5) * 2.0;
        float veins = smoothstep(0.62, 0.96, c) * smoothstep(3.0 * px, 12.0 * px, gVeil);
        float h = base + 0.32 + 0.02 * lv + 0.10 * uEscapeColor * sin(0.9 * gSteps);
        vec3 col = ink(h) * (0.10 + 0.50 * veins) * sheen;
        float a = max(cloth * (0.55 + 0.4 * veins), line_);
        return vec4(mix(col, silver * (0.6 + 0.4 * sheen), line_) * a, a);
    }
    vec3 n = vec3(gFace.x * way.x + gFace.y * way.y, gFace.y * way.x - gFace.x * way.y, gFace.z);
    bend = 0.9 * n.xy;
    float size = -log2(max(gR, 1.0e-4));
    // One colour to a pearl, by its size and its place; every fourth size wears the other colour.
    float h = base + 0.07 * sin(1.3 * size) + 0.04 * sin(3.14159265 * gMid.x);
    float other = smoothstep(0.55, 0.85, sin(2.1 * size + 0.6 * gMid.y + 0.7));
    h += 0.46 * other;
    vec3 key = normalize(vec3(-0.45, 0.62, 0.62));
    float lit = max(dot(n, key), 0.0);
    float fr = 1.0 - n.z;
    // Nacre: the hue slides as it turns away.
    vec3 body = mix(ink(h + 0.20 * fr), vec3(0.95, 0.88, 0.82), 0.14 * (1.0 - other));
    vec3 col = body * (0.07 + 0.80 * lit * lit + 0.12 * lit) + body.brg * fr * fr * fr * 1.1;
    float note = sndChroma(mod(floor(2.0 * size + 24.5) * 5.0, 12.0));
    col += body * note * note * 0.6 * n.z;
    if (gInR > 0.0) {
        // The lace again inside a large one.
        float w = max(1.4 * px, 0.010 * gR);
        float l = smoothstep(2.0 * w, 0.4 * w, gInner);
        col *= 0.75 + 0.35 * sin(3.0 * log2(gInR / gR));
        col += silver * l * (0.35 + 0.5 * lit);
    }
    float spark = pow(max(dot(n, normalize(key + vec3(0.0, 0.0, 1.0))), 0.0), 70.0);
    col += vec3(1.0, 0.95, 0.88) * spark * (0.7 + 1.2 * neonSparkle());
    gloss = (0.25 + 0.75 * fr) * sheen;
    return vec4(mix(silver, col, smoothstep(0.0, 1.5 * thread, gRim)) * (0.35 + 0.65 * sheen), 1.0);
}

void hear() {
    float awake = 1.0 - neonQuiet();
    gPulse = 2.0 * clamp(uKnob[0], 0.0, 1.0) * (0.5 + clamp(uKnob[0], 0.0, 1.0));
    gKick = min(neonKick(), 1.0) * awake;
    gSnare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * awake;
    gWave = 2.4 * (1.0 - gKick);
    gBeats = mod(SND_BEAT_COUNT, 256.0) + smoothstep(0.0, 0.8, clamp(SND_BEAT_PHASE, 0.0, 1.0));
    float bar = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float into = smoothstep(0.0, 0.42, bar);
    gBars = SND_BAR_COUNT + into;
    float state = floor(SND_SECTION_STATE + 0.5);
    gClimb = SND_CLIMB;
    float bars = SND_SECTION_BARS + bar;
    gDrop = SND_IN_DROP;
    gTone = 0.9 * neonKnob(3) + 0.11 * SND_SECTION_GLIDE + 0.012 * gBars;
}

void main() {
    vec2 uv = growBirths2(view());
    hear();
    dye();
    vec3 look = uCamBasis * vec3(uv, uCamFocal);
    vec2 q = look.xy / max(look.z, 0.2) * uCamFocal * 1.05 * exp2(1.7 * neonKnob(5));
    q -= 0.25 * clamp(uCamPos.xy, -1.5, 1.5);
    float px = 2.1 * exp2(1.7 * neonKnob(5)) / uResolution.y;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    int most = int(clamp(uSteps * 0.2, 8.0, float(LC_FOLDS)));
    float c0 = clamp(gClimb, 0.0, 1.0);
    float c1 = clamp(gClimb - 1.0, 0.0, 1.0);
    float c2 = clamp(gClimb - 2.0, 0.0, 1.0);
    float c3 = clamp(gClimb - 3.0, 0.0, 1.0);

    // The pool: below its edge the picture again, upside down and rippling.
    float shore = mix(-0.62, -2.6, max(gDrop, c2)) - 0.45 * neonKnob(5);
    float wet = smoothstep(shore + 2.0 * px, shore, q.y);
    vec2 qq = q;
    if (wet > 0.0) {
        float deep = shore - q.y;
        qq.y = shore + 1.25 * deep;
        qq.x += 0.05 * deep / (deep + 0.1) * sin(34.0 * log(deep + 0.12) + 1.3 * uSoundTimeSped.x);
        qq.y += 0.03 * sin(9.0 * q.x + 21.0 * log(deep + 0.12) - 1.7 * uSoundTimeSped.x) * deep / (deep + 0.1);
    }

    // The drapes hang from one point and are gathered at another.
    float walk = 0.05 * uSoundTimeSped.x;
    vec2 pole = mix(vec2(0.55 * sin(0.9 * walk + 0.4 * gBars), 1.30 + 0.2 * sin(1.7 * walk)), vec2(0.0, 0.62), c1);
    pole = mix(pole, vec2(0.0), max(gDrop, c3));
    vec2 kappa = mix(vec2(0.10 * sin(1.3 * walk), 0.0), vec2(0.0, -0.55), c1 * (1.0 - c3)) + vec2(0.45, -0.25) * uFormula;
    vec2 g = qq - pole;
    float gl = length(qq);
    g *= 1.0 - 0.10 * gPulse * gKick * exp(-9.0 * (gl - gWave) * (gl - gWave));
    vec2 den = vec2(1.0, 0.0) - cmul(g, kappa);
    vec2 zeta = cmul(g, cinv(den));
    vec2 dL = cinv(cmul(g, den));
    float lr = 0.5 * log(max(dot(zeta, zeta), 1.0e-6));
    float an = atan(zeta.x, -zeta.y);
    const float M = 7.0;
    float wind = 2.0 * clamp(uKnob[2], 0.0, 1.0);
    float sway = (0.11 * sin(2.6 * lr - 0.9 * uSoundTimeSped.x) + 0.03 * wind * sin(5.3 * lr + 1.3 * uSoundTimeSped.x + 2.0 * an)) * wind * (0.5 + bass) * (1.0 - 0.6 * c0);
    float st = (an + sway + 0.5 * wind * max(wind - 1.0, 0.0) * (lr + 0.4) + 0.5 * neonChaos() * 0.2 * sin(9.0 * lr + 2.0 * an)) * M / LC_TAU + 0.5;
    float id = mod(floor(st), M);
    float fy = fract(st) - 0.5;
    float open_ = 0.46 + 0.16 * sin(2.1 * id + 0.5 * gBars) - 0.16 * bass * gPulse + 0.95 * neonKnob(4);
    open_ = mix(mix(open_, 0.94, c0), 0.54 + 0.4 * neonKnob(4) + 0.17 * cos(2.6 * lr - 1.5708 * gBeats), gDrop);
    float w = clamp(open_, 0.12, 0.97);
    float group = 0.045 * uSoundTimeSped.x + 0.31 * id + 0.6 * SND_SECTION_GLIDE + neonForm() + uFormula;
    vec2 mu = groupAt(group, 0.02 + 0.10 * neonFlow());
    float s = M * mu.y / (LC_TAU * w) * exp2(-0.8 * uFrontLayer);
    float rush = 0.25 * gBeats + 0.5 * gBars * gDrop;
    vec2 z = vec2(s * lr - rush + 0.7 * id, mu.y * (0.5 + fy / w));
    float zpx = px * s * length(dL);
    z.x += 0.45 * gSnare * gPulse * (mod(id, 2.0) < 0.5 ? 1.0 : -1.0);
    vec4 front = vec4(0.0);
    vec2 bend = vec2(0.0);
    float gloss = 0.0;
    vec2 bend2;
    float gloss2;
    float base = gTone + 0.02 + (mod(id, 2.0) < 0.5 ? 0.0 : 0.10);
    float edge = (0.5 * w - abs(fy)) * mu.y / w;
    if (edge > 0.0) {
        lace(z, mu, zpx, most);
        float drape = 0.62 + 0.38 * cos(LC_TAU * fy / w * 0.9) + 0.14 * sin(5.0 * lr + id);
        front = dress(vec2(dL.x, dL.y) / max(length(dL), 1.0e-6), zpx, base, 0.88, drape, bend, gloss);
        front *= smoothstep(0.0, 1.5 * zpx, edge);
    }

    // The rose behind them: ring in ring without end.
    vec4 back = vec4(0.0);
    vec2 c = vec2(-0.25 * sin(0.8 * walk + 0.4 * gBars), 0.16 + 0.1 * sin(1.1 * walk)) * (1.0 - gDrop);
    float size = exp2(1.2 * uBackLayer) * mix(0.74, 0.95, c0) + 0.5 * c3 + 3.0 * gDrop;
    vec2 h = qq - c;
    if (uSpawn > 0.0) {
        // Spawn: a second rose comes away from the first.
        vec2 o = h - vec2(0.95, -0.42) * uSpawn;
        float k = 0.62 * uSpawn;
        if (length(o) < size * k) h = o / k;
    }
    float hr = max(length(h), 1.0e-4);
    const float N = 6.0;
    vec2 mv = groupAt(0.25 + 0.038 * uSoundTimeSped.y + 0.5 * neonForm(), 0.02);
    const float W2 = 0.88;
    float dR = 3.14159265 * mv.y / (N * W2);
    float l2 = -log(hr / size);
    float ry = l2 / dR + 0.25 * gBeats * (0.2 + 0.8 * gDrop);
    float ring = floor(ry);
    float gy = fract(ry) - 0.5;
    float ang = atan(h.y, h.x);
    float spin = (mod(ring, 2.0) < 0.5 ? 1.0 : -1.0) * 0.12 * gBeats;
    const float S2 = N / 3.14159265;
    // What the drapes keep the light from.
    vec2 gs = g + vec2(-0.07, 0.10);
    float fs = abs(fract((atan(gs.x, -gs.y) + sway) * M / LC_TAU + 0.5) - 0.5);
    float shade = 1.0 - 0.72 * smoothstep(0.5 * w + 0.05, 0.5 * w - 0.05, fs);
    if (hr < size && l2 < 4.0 && front.a < 0.99) {
        float zp = px * S2 / hr;
        if (abs(gy) < 0.5 * W2) {
            vec2 z2 = vec2(S2 * ang + spin + 0.5 * mids * gPulse * sin(l2), mv.y * (0.5 + gy / W2));
            lace(z2, mv, zp, most);
            back = dress(vec2(h.y, -h.x) / hr * vec2(-1.0, 1.0), zp, gTone + 0.82 + 0.03 * sin(2.0 * ring), mix(0.60, 0.10, gDrop), 0.9, bend2, gloss2);
            if (front.a <= 0.0) { bend = bend2; gloss = gloss2; }
        } else {
            // Between two rings a string of beads: the spectrum, once up and once down each side.
            float u = ang / LC_TAU + 0.5;
            float v = (abs(gy) - 0.5) / (0.5 - 0.5 * W2) ;
            vec2 b = vec2((fract(60.0 * u) - 0.5) * 2.0, v);
            float at = abs(2.0 * fract(floor(60.0 * u) / 60.0 + 0.25) - 1.0);
            float e = 1.0 - dot(b, b);
            back = vec4(ink(gTone - 0.10 + 0.25 * at) * (0.15 + 1.1 * min(sndSpectrum(0.05 + 0.8 * at), 1.0)) * sqrt(max(e, 0.0)), 1.0) * smoothstep(0.0, 0.3, e);
        }
        back.rgb *= shade;
    }
    vec3 lit = flow(qq + bend, px);
    vec3 under = back.rgb + lit * mix(1.0, shade, 0.6) * (1.0 - back.a);
    under += ink(gTone - 0.12) * exp(-9.0 * hr / min(size, 1.3)) * (0.6 + 0.5 * bass) * (1.0 + 0.8 * gDrop) + ink(gTone - 0.05) * gDrop * 0.10 * exp(-1.6 * hr);
    vec3 out_ = front.rgb + under * (1.0 - front.a) + lit * gloss * 1.3;
    out_ *= mix(1.0, 0.5, wet);
    fragColor = vec4(neonFinish(out_, 1.25), 1.0);
}
