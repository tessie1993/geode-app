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
//#include lib_depth

// Shard Splinter: a block of glass that is broken, and broken again, with the light living in its cracks, before a great
// mirror that has broken by the same rule and shows one running pattern in a thousand pieces that no longer fit.
//
// Fractal family: fracture by generations. A crack runs right through the block, the next only through the half it is in,
// the one after through the quarter: every piece is cracked across its longest side, seven times over, and finer still in
// the skin. Each generation has its own gap, slip and twist, so the block comes apart level by level and finds its way home.
//
// Music: the bass opens the oldest cracks; each generation breathes in its own turn through the bars; the snare twists the
// halves against each other; the hats run along the edges; the kick is a ring of light going out through the cracks of the
// block and on through the mirror; the notes light panes of the mirror. In a verse the block closes until it is all but whole
// and opens once in four bars; each bar of the build lets one more generation go, with a swing; the drop throws the two
// oldest cracks wide, sets block behind block, and we fly down the line where they cross, slabs close by us on every side.
//
// Morph rounds the block from cube to crystal, Formula turns the cracks from straight to spiralling, Warp bends the running
// pattern, Turbulence loosens every piece, Spawn and Fractal crack the skin finer, Front layer is the size of the block, Back
// layer the light of the mirror, Soft shadows the dark between the lights, Escape colour how far the hues part.
// The knobs: 0 PULSE how far the music opens it; 1 TEXTURE how finely the skin is cracked; 2 FLOW how fast all of it moves;
// 3 TONE the hues, and dark or clear glass; 4 BUILD how far apart it stands; 5 SPACE how near we are.
//
// Cost: one march past seven planes a step (each step walks one path of the tree, never all 128 pieces); the way through a
// piece is worked out, not marched. Own code.

#define SP_TAU 6.2831853
#define SP_INKS 12
#define SP_GENS 7
#define SP_HITS 3

vec3 gInk[SP_INKS];
vec4 gGo[SP_GENS];      // of each generation the gap, the gap of the pieces that are slow to go, the slip and the turn
float gOut[SP_GENS];
float gStraight;        // on the drop the two oldest cracks stand straight and cross on the axis: the way in
float gRow;             // how far from block to block along that way
float gIn;
float gTileTurn;
float gOpen;
vec4 gPlane[SP_GENS];   // the cracks round the piece we are at, each facing outward, in the place it had in the whole block
vec4 gBack[SP_GENS];    // and how each generation turned it: axis and angle
float gCube, gOcta, gRhomb;
float gTone, gWide, gBend, gFine, gDeep, gClear, gDark, gHats, gKick, gRing, gAwake;
vec3 gTime;
float gBars;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

vec3 chance(uint n) {
    n = (n ^ (n >> 15)) * 2654435769u;
    n ^= n >> 13;
    n *= 1540483477u;
    n ^= n >> 15;
    return vec3(uvec3(n, n >> 10, n >> 20) & 1023u) / 1023.0;
}

/** v turned about n; a is the tangent of half the angle. */
vec3 about(vec3 v, vec3 n, float a) {
    // The half-angle form: a whole turn for a few products, and exact.
    vec3 u = cross(n, v) * a;
    return v + (2.0 / (1.0 + a * a)) * (u + cross(n, u) * a);
}

/** The next crack through a piece: across its longest side, tilted, a little off the middle. */
vec4 crack(uint path, vec3 box, vec3 mid, out vec3 along, out vec3 h) {
    h = chance(path);
    along = box.x > box.y ? (box.x > box.z ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0)) : (box.y > box.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
    vec3 n = normalize(along + 0.85 * (h - 0.5));
    return vec4(n, dot(mid, n) + (h.y - 0.5) * 0.55 * dot(box, along));
}

float skin(vec3 q) {
    vec3 a = abs(q);
    float cube = max(a.x, max(a.y * 0.92, a.z)) - gCube;
    float octa = (a.x + a.y + a.z) * 0.57735 - gOcta;
    vec3 r = a.xyz + a.yzx;
    float rhomb = max(r.x, max(r.y, r.z)) * 0.70711 - gRhomb;
    return max(cube, max(octa, rhomb));
}

/** Turned about the way in: each block of the row a little farther round than the last. */
vec3 spun(vec3 v, float a) { float c = cos(a), s = sin(a); return vec3(c * v.x - s * v.y, s * v.x + c * v.y, v.z); }

// Where we have come to on the way down the tree: the place in the whole block, the piece so far, how near a crack has been.
vec3 gAt;
uint gPath;
vec3 gBox;              // roughly how large the piece is
vec3 gMid;
float gSafe;

/** One generation down: which side of its crack we are on. go is its gap, its gap for the slow, its slip and its turn. */
void part(vec4 go, float out_, bool oldest, out vec4 plane, out vec4 back) {
    vec3 along, h;
    vec4 k = crack(gPath, gBox, gMid, along, h);
    if (oldest && gStraight > 0.0) k = vec4(normalize(mix(k.xyz, along + (h - 0.5) * vec3(0.3, 0.3, 0.0), gStraight)), k.w * (1.0 - gStraight));
    float wide = dot(gBox, along), w = 0.5 * wide;
    // A generation that is not wanted has its cracks slid out to the side of the piece.
    k.w += out_ * wide;
    float x = dot(gAt, k.xyz) - k.w;
    float s = x < 0.0 ? -1.0 : 1.0;
    float g = mix(go.x, go.y, h.x) * (0.6 + 0.8 * h.z);
    gSafe = min(gSafe, abs(x) + 0.45 * g + 0.004);
    vec3 at = gMid + along * (s * w);
    vec3 q = gAt - (s * g * k.xyz + go.z * s * cross(k.xyz, h - 0.5));
    float a = 0.5 * go.w * s * (h.x - 0.2);
    gAt = at + about(q - at, k.xyz, a);
    plane = vec4(-s * k.xyz, s * k.w);
    back = vec4(k.xyz, a);
    gMid = at;
    gBox -= along * w;
    gPath = gPath * 2u + (s > 0.0 ? 1u : 0u);
}

// For every generation. Written out one by one: a loop that reads arrays by its count is dear.
#define SP_EACH(DO) DO(0) DO(1) DO(2) DO(3) DO(4) DO(5) DO(6)

/** Down the tree of cracks to the one piece at p: its distance; and its place in the whole block. */
float pieces(vec3 p, out vec3 q) {
    gAt = p;
    gBox = vec3(1.0, 1.12, 0.94);
    gMid = vec3(0.0);
    gPath = 1u;
    gSafe = 1.0e3;
#define SP_PART(i) part(gGo[i], gOut[i], i < 2, gPlane[i], gBack[i]);
    SP_EACH(SP_PART)
    q = gAt;
    float d = skin(q);
#define SP_SIDE(i) d = max(d, dot(q, gPlane[i].xyz) + gPlane[i].w);
    SP_EACH(SP_SIDE)
    return d;
}

/** The running pattern all of this shares: a warp fed by a warp. x the value, yz what bent it. */
vec3 field(vec3 p) {
    vec3 a = p * 1.35;
    a += 0.75 * sin(a.yzx * 1.3 + vec3(0.11, 0.17, 0.13) * gTime.x + vec3(0.0, 2.1, 4.2));
    vec3 b = a + (0.62 + 0.5 * gBend) * sin(a.zxy * 2.1 + vec3(0.0, 1.3, 2.6) - 0.21 * gTime.y);
    vec3 c = b + 0.30 * sin(b.yzx * 4.3 + 0.17 * gTime.z);
    return vec3(sin(c.x + 0.7 * c.y) + sin(c.z - 0.5 * c.x), a.x - p.x, b.y - a.y);
}

/** Its bands and threads, as light. */
vec3 paint(vec3 p, float hue, float w) {
    vec3 f = field(p);
    float v = f.x * 1.6 + 0.3 * f.z;
    float s = abs(fract(v) - 0.5) * 2.0;
    float thread = smoothstep(0.86 - w, 0.97, s);
    vec3 deep = ink(gTone + hue + gWide * (0.35 * f.y + 0.22 * v));
    vec3 lit = ink(gTone + hue + 0.10 + gWide * (0.5 * f.z - 0.2 * v));
    return deep * (0.16 + 0.62 * s * s) + lit * thread * 0.95;
}

/** The same bands seen through glass: each colour is bent by its own amount, so it lies in its own place. */
vec3 through3(vec3 q, vec3 d, vec3 n, float len, float hue, int parts) {
    vec3 amount = vec3(0.0), where = vec3(0.0);
    for (int i = 0; i < 3; i++) {
        if (i >= parts) { amount = amount.xxx; break; }
        vec3 bent = refract(d, n, 0.74 - 0.035 * float(i) * (1.0 + uEscapeColor));
        vec3 at = q + bent * len + 0.55 * n;
        vec3 f = field(at * 1.25);
        float v = f.x * 1.5 + 0.3 * f.z;
        float s_ = abs(fract(v) - 0.5) * 2.0;
        amount[i] = 0.10 + 0.55 * s_ * s_ + 0.75 * smoothstep(0.80, 0.98, s_);
        if (i == parts / 2) where = f;
    }
    return amount * (ink(gTone + hue + gWide * (0.45 * where.y + 0.3 * where.x)) * 1.25 + 0.05);
}

/** A kick's ring on its way out, r from the heart. */
float ringAt(float r) { float x = r - gRing; return exp(-7.0 * x * x); }

/** The great broken mirror: the same tree of cracks, on the wall of a round room. */
vec3 mirror(vec3 ro, vec3 rd, float px, float soft) {
    float b = dot(ro, rd), c = dot(ro, ro) - 30.0;
    float t = -b + sqrt(max(b * b - c, 0.0));
    vec3 p = (ro + rd * t) / 5.4772;
    vec3 box = vec3(1.15, 1.05, 1.1), mid = vec3(0.0), lean = vec3(0.0);
    uint path = 3u;
    float edge = 1.0e3, old = 0.0;
    vec3 h = vec3(0.0);
    for (int i = 0; i < 8; i++) {
        vec3 along;
        vec4 k = crack(path, box, mid, along, h);
        // The cracks of the wall slide too: slowly, and never as far as the next.
        k.w += 0.05 * box.x * sin(0.31 * gBars + 6.0 * h.x);
        k.w += 0.9 * (1.0 - smoothstep(0.0, 1.0, 1.2 * gFine + 4.5 - float(i))) * dot(box, along);
        float x = dot(p, k.xyz) - k.w;
        float s = x < 0.0 ? -1.0 : 1.0;
        float wide = abs(x) - 0.004 / (1.0 + 0.6 * float(i));
        if (wide < edge) { edge = wide; old = float(i); }
        lean += (h - 0.5) * s / (1.0 + 0.5 * float(i));
        float w = dot(box, along) * 0.5;
        mid += along * s * w;
        box -= along * w;
        path = path * 2u + (s > 0.0 ? 1u : 0u);
    }
    h = chance(path);
    float ring = ringAt(1.6 + 1.9 * length(p - normalize(-ro))) * gKick;
    // Every piece hangs a little its own way, so the picture in it is shifted and turned.
    vec3 at = about(p, normalize(lean + 1.0e-3), 0.25 + 0.18 * sin(0.21 * gTime.y + 6.3 * h.x)) * 2.3 + 0.55 * lean;
    float hue = 0.50 + 0.34 * (h.y - 0.5);
    vec3 col = paint(at, hue, 0.06 + soft);
    float tilt = dot(normalize(lean + 0.6 * p), normalize(vec3(0.5, 0.8, 0.3)));
    col = col * (0.35 + 1.0 * smoothstep(-0.9, 1.0, tilt)) + ink(gTone + hue + 0.05) * (0.10 + 0.42 * smoothstep(-0.2, 1.0, tilt)) * (0.7 + 0.6 * h.z);
    float note = sndChroma(floor(h.z * 11.99));
    col *= 0.8 + 0.7 * note * note * gAwake + 1.3 * ring;
    float w = px * 1.4 + 0.0015;
    float line = 1.0 - smoothstep(0.0, w * 2.0, edge);
    float halo = exp(-max(edge, 0.0) * 34.0);
    vec3 hot = ink(gTone + 0.06 * old + 0.02);
    col = mix(col, hot * 0.9, line * 0.8) + hot * halo * (0.10 + 0.9 * ring);
    return col;
}

/** The generations after the last that comes loose: hairlines in the skin of a piece. x how near one is, y which fragment, z how
 *  it is tilted. */
vec3 finer(vec3 q) {
    vec3 box = gBox, mid = gMid, h = vec3(0.0);
    uint path = gPath;
    float edge = 1.0e3, tilt = 0.0;
    for (int i = 0; i < 5; i++) {
        float on = clamp(gFine - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        vec3 along;
        vec4 k = crack(path, box, mid, along, h);
        float x = dot(q, k.xyz) - k.w;
        float s = x < 0.0 ? -1.0 : 1.0;
        edge = min(edge, abs(x) + 0.06 * (1.0 - on));
        tilt += on * s * (h.y - 0.4);
        float w = dot(box, along) * 0.5;
        mid += along * s * w;
        box -= along * w;
        path = path * 2u + (s > 0.0 ? 1u : 0u);
    }
    return vec3(edge, chance(path).x, tilt);
}

/** The way through the piece from its place in the block: how far, and which face it leaves by. */
float through(vec3 q, vec3 d, out int face, out vec3 n) {
    float t = 1.0e3;
    face = -1;
    n = d;
    for (int i = 0; i < SP_GENS; i++) {
        float a = dot(d, gPlane[i].xyz);
        float x = -(dot(q, gPlane[i].xyz) + gPlane[i].w) / max(a, 1.0e-5);
        if (a > 1.0e-4 && x < t) { t = max(x, 0.0); face = i; n = gPlane[i].xyz; }
    }
    // The skin is flat faces: from outside it, the straight line to where it reads nothing lands on it in a step or two.
    float lo = 0.0, hi = min(t, 3.0), a = skin(q), b = skin(q + d * hi);
    if (b > 0.0) {
        a = min(a, -1.0e-4);
        for (int i = 0; i < 4; i++) {
            float m = mix(lo, hi, clamp(a / (a - b), 0.03, 1.0)), v = skin(q + d * m);
            if (v > 0.0) { hi = m; b = v; } else { lo = m; a = min(v, -1.0e-5); }
        }
        t = mix(lo, hi, a / (a - b));
        face = -1;
    }
    return t;
}

/** The face of a crack: ripples that ran out from where it started, and the finer cracks across it. */
vec3 broken(vec3 q, int gen, vec3 n) {
    vec3 h = chance(gPath >> uint(SP_GENS - 1 - gen + 1));
    vec3 from = gMid + (h - 0.5) * 1.6;
    float r = length(q - from - n * dot(q - from, n));
    float wave = 0.5 + 0.5 * sin(r * (26.0 + 14.0 * h.x) + 2.0 * sin(3.0 * q.x + 2.0 * q.y) - 0.35 * gTime.y);
    vec3 own = ink(gTone + 0.075 * float(gen) + 0.12 * r * gWide);
    return own * (0.35 + 0.9 * wave * wave);
}

void main() {
    vec2 uv = growBirths2(view());
    gAwake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0), k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0);
    float pulse = 2.4 * k0 * (0.4 + 1.2 * k0);
    gKick = min(neonKick(), 1.0) * gAwake;
    gRing = 0.1 + 4.2 * (1.0 - sqrt(clamp(gKick, 0.0, 1.0)));
    gKick *= min(pulse, 1.6) * smoothstep(0.0, 0.10, gKick);
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * gAwake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * gAwake;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * gAwake;
    gHats = neonSparkle() + 0.4 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2);
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.4);
    gBars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB, drop = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    gTime = uSoundTimeSped * (0.4 + 1.2 * k2);

    vec3 glass[SP_INKS] = vec3[SP_INKS](
        vec3(0.02, 0.05, 0.42), vec3(0.00, 0.22, 0.78), vec3(0.00, 0.62, 0.86), vec3(0.10, 0.92, 0.70),
        vec3(0.62, 0.98, 0.28), vec3(1.00, 0.80, 0.12), vec3(1.00, 0.36, 0.08), vec3(0.94, 0.06, 0.26),
        vec3(0.86, 0.04, 0.66), vec3(0.50, 0.06, 0.88), vec3(0.24, 0.05, 0.72), vec3(0.08, 0.04, 0.52));
    for (int i = 0; i < SP_INKS; i++) gInk[i] = neonPal(glass[i], float(i) / float(SP_INKS));
    gTone = 0.10 + 0.9 * (k3 - 0.5) + 0.045 * gBars + 0.05 * sect + 0.06 * SND_CHORD_HUE + 0.36 * drop;
    gWide = (0.22 + 0.22 * uEscapeColor) * (1.0 - 0.35 * drop);
    gBend = neonFlow() + 0.25 * mids;
    gDark = clamp(uShadow, 0.0, 1.0);
    gClear = k3;
    gFine = 5.0 * k1 + 1.5 * uSpawn + 1.5 * uFractal;

    // The block's own shape goes round: cube, crystal, ball of facets.
    float form = 0.5 + 0.5 * sin(0.45 * gBars + 0.4) + neonForm();
    gCube = mix(1.0, 1.32, clamp(form, 0.0, 1.0));
    gOcta = mix(1.45, 0.86, clamp(form, 0.0, 1.0));
    gRhomb = 1.12 + 0.12 * cos(0.31 * gBars);

    // Each generation in its turn.
    // In a verse the block is whole, or all but whole, and opens once in four bars; every bar of the build lets one more
    // generation go, with a swing past its place and back; the pieces that are slow to go follow a little later.
    float open = (0.45 + 0.35 * k4 + 1.5 * k4 * k4) * (k0 < 0.5 ? mix(0.25, 1.0, 2.0 * k0) : mix(1.0, 1.55, 2.0 * k0 - 1.0));
    float phrase = 0.5 + 0.5 * sin(SP_TAU * 0.25 * gBars);
    phrase *= phrase * phrase;
    gOpen = clamp(0.22 * climb, 0.0, 1.0);
    float size = 1.0, spread = 0.02;
    for (int i = 0; i < SP_GENS; i++) {
        float g = float(i);
        float wave = 0.5 + 0.5 * sin(SP_TAU * (0.25 * gBars - 0.09 * g));
        float beat = i < 2 ? bass * 0.8 : (i < 4 ? 0.5 * gKick + 0.4 * mids : 0.6 * gHats);
        vec2 x = max(climb * (i < 5 ? 1.0 : 1.25) - g * 0.98 + vec2(0.35, -0.10), 0.0);
        vec2 gone = (1.0 - exp(-2.6 * x) * cos(4.2 * x)) * (1.0 - drop);
        float rest = 0.004 + 0.030 * phrase * wave + 0.026 * pulse * beat * (0.25 + 0.75 * max(phrase, gOpen));
        float wide = i == 0 ? 0.40 : (i == 1 ? 0.36 : 0.15);
        vec2 gap = size * open * (rest + 0.19 * gone) + drop * wide * size * (0.7 + 0.3 * open);
        float slip = size * open * (0.10 * gone.y * sin(0.7 * gBars + 1.9 * g) + 0.05 * drop * sin(0.5 * gBars + 1.9 * g) + 0.10 * neonChaos() * sin(1.7 * gTime.y + g));
        float wring = open * (0.05 * phrase * sin(0.5 * gBars + g) + 0.10 * pulse * snare * (i < 3 ? 1.0 : 0.4) * (0.2 + 0.8 * max(phrase, gOpen)) + 0.75 * gone.y * sin(0.45 * gBars + 1.3 * g)
            + (i < 2 ? 0.0 : 0.9) * drop * sin(0.6 * gBars + 0.8 * g))
            + 0.5 * clamp(uFormula, 0.0, 1.0);
        // A piece turns and slips no farther than its gap has room for, or it would cut into its neighbour.
        float room = min(gap.x, gap.y);
        wring = clamp(wring, -2.4 * room, 2.4 * room);
        slip = clamp(slip, -0.7 * room, 0.7 * room);
        gGo[i] = vec4(gap, slip, wring);
        // Gaps that lie across each other add as squares do.
        spread += 0.72 * max(gap.x, gap.y) + 0.45 * abs(slip) + 0.08 * abs(wring) * size;
        size *= 0.84;
        gOut[i] = 0.9 * (1.0 - smoothstep(0.0, 1.0, 10.0 * k1 + 1.5 - g));
    }
    gIn = smoothstep(0.0, 0.8, drop);
    gStraight = gIn;
    gRow = mix(13.0, 3.0, sqrt(gIn));

    // Where we stand.
    float yaw = 0.55 * gBars + 0.08 * gTime.y, lift = 0.38 * sin(0.71 * gBars + 0.5);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float dist = (2.55 + 0.30 * sin(1.13 * gBars) + 0.95 * gOpen) * exp2(-0.9 * neonKnob(5)) / (1.0 + 0.3 * uFrontLayer) * mix(1.5, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 - 0.2 * uCamDolly);
    vec3 ro = vec3(sin(yaw) * cos(lift), sin(lift), cos(yaw) * cos(lift)) * dist;
    vec3 fw = normalize(vec3(0.0, 0.10 * sin(0.9 * gBars), 0.0) - ro);
    // The way in: down the line where the two oldest cracks cross, to and fro along the row.
    vec3 way = vec3(0.16 * sin(0.8 * gBars), 0.14 * cos(0.63 * gBars), 1.3 + 4.5 * sin(0.42 * gBars));
    ro = mix(ro, way, gIn);
    fw = normalize(mix(fw, vec3(0.22 * sin(0.7 * gBars + 1.0), 0.18 * cos(0.55 * gBars), -1.0), gIn));
    float roll = 0.35 * sin(0.43 * gBars);
    vec3 rt = normalize(cross(fw, vec3(sin(roll), cos(roll), 0.0)));
    mat3 eye = mat3(rt, cross(rt, fw), fw);
    vec3 rd = normalize(eye * (uCamBasis * vec3(uv, uCamFocal)));
    float px = 2.0 / (uResolution.y * uCamFocal);

    vec3 col = vec3(0.0), thr = vec3(1.0);
    vec3 look1 = rd, tint1 = vec3(0.0);      // what the first face throws back
    float seen = DEPTH_FAR;                  // and how far along the ray it is
    float reach = 1.9 + 1.2 * drop;
    float b = dot(ro, rd), disc = b * b - dot(ro, ro) + reach * reach;
    float t = 1.0e3, end = 0.0;
    if (disc > 0.0) { disc = sqrt(disc); t = max(-b - disc, 0.05); end = -b + disc; }
    if (gIn > 0.0) { t = min(t, max(0.05, 3.0 - 3.0 * gIn)); end = 11.0; }
    int hits = 0;
    float budget = min(uSteps * 0.7, 90.0), light = 0.0;
    vec3 glow = vec3(0.0);
    float last = t, over = 0.0;
    bool clear_ = false;
    int back1 = 0;       // counts the halvings when a step went over the middle of a crack into the piece beyond
    for (int i = 0; i < 90; i++) {
        if (t > end || float(i) >= budget) break;
        vec3 p = ro + rd * t, q;
        float wall = 1.0e3;
        if (gIn > 0.0) {
            // A row of blocks, one behind another, coming in from far off as the drop takes hold.
            float cell = floor(p.z / gRow + 0.5);
            p.z -= gRow * cell;
            gTileTurn = 1.1 * gIn * sin(2.4 * cell);
            wall = (0.5 * gRow - p.z * sign(rd.z)) / max(abs(rd.z), 1.0e-3) + 0.002;
            p = spun(p, gTileTurn);
        }
        // Farther from the whole block than any piece has strayed: no need to ask which piece.
        float far = skin(p) - spread;
        if (far > 0.03 && back1 == 0) { last = t; t += min(far, wall); clear_ = true; continue; }
        float d = pieces(p, q);
        float r = mix(length(p), 0.45 + length(p.xy), gIn);
        // A slab that we are flying through is cut away.
        if (d < 0.0 && !clear_) { t += 0.05; last = t; continue; }
        clear_ = true;
        float eps = 0.0006 + 0.6 * px * t;
        if (back1 > 0 || (d < -2.0 * eps && t > last)) {
            if (back1 < 7) {
                if (back1 == 0 || d < 0.0) over = t; else last = t;
                back1++;
                t = back1 == 7 ? over : 0.5 * (last + over);
                continue;
            }
            d = min(d, 0.0);
        }
        if (d < eps) {
            // The piece, as it lies in the whole block.
            vec3 qd = spun(rd, gTileTurn);
            for (int j = 0; j < SP_GENS; j++) qd = about(qd, gBack[j].xyz, gBack[j].w);
            float top = -1.0e3, next = -1.0e3;
            int face = -1, other = -1;
            vec3 n = vec3(0.0);
            for (int j = 0; j < SP_GENS; j++) {
                float x = dot(q, gPlane[j].xyz) + gPlane[j].w;
                if (x > top) { next = top; other = face; top = x; face = j; n = gPlane[j].xyz; }
                else if (x > next) { next = x; other = j; }
            }
            float s = skin(q);
            if (s > top) {
                next = top;
                other = face;
                face = -1;
                vec2 e = vec2(0.004, -0.004);
                n = normalize(e.xyy * skin(q + e.xyy) + e.yyx * skin(q + e.yyx) + e.yxy * skin(q + e.yxy) + e.xxx * skin(q + e.xxx));
            } else if (s > next) { next = s; other = -1; }
            float edge = max(-next, 0.0);
            float facing = clamp(-dot(qd, n), 0.0, 1.0);
            float f = 0.05 + 0.95 * pow(1.0 - facing, 4.0);
            float ring = ringAt(1.2 * r) * gKick;
            int out_;
            vec3 n2;
            float len = through(q + qd * 0.001, qd, out_, n2);
            vec3 stain = exp(-len * (2.0 - 1.1 * gClear) * (1.0 - ink(gTone + 0.075 * float(out_ + 1))));
            // The light at the heart falls on whatever faces it, and most on the faces of the cracks.
            float heart = max(dot(-normalize(q), n), 0.0) / (0.5 + r * r);
            float fog = exp(-0.13 * max(t - 2.5, 0.0));
            // What is seen in the slab is behind its bent face; what lies on the face itself is only the ripples of the break.
            vec3 c = through3(q, qd, n, min(len, 1.2) * 0.8, 0.075 * float(face + 1), hits == 0 ? 3 : 1) * stain * (1.0 - f) * mix(1.05, 0.75, gClear);
            if (face >= 0) c += broken(q, face, n) * (0.10 + 0.35 * exp(-1.2 * r) + 0.8 * ring);
            c += ink(gTone + 0.52) * heart * (0.9 + 0.7 * gOpen + 0.5 * ring);
            // Seams: an old crack is a bright bar of light, a young one a hair of its own colour.
            float gen = float(max(face, other)) + (min(face, other) < 0 ? 0.6 : 0.0);
            float young = clamp(gen / 5.0, 0.0, 1.0);
            float w = px * t * mix(1.25, 0.32, young) + 0.0026 * (1.0 - young) * (1.0 - young) + 0.0004;
            float line = (1.0 - smoothstep(w * 0.6, w * 1.9, edge)) * (hits == 0 ? 1.0 : 0.4) * mix(1.0, 0.55, young);
            vec3 rim = mix(ink(gTone + 0.075 * gen + 0.10), vec3(1.0, 0.97, 0.92), 0.55 * (1.0 - young) * (1.0 - young) + 0.12 * min(gHats, 1.0));
            if (hits == 0) {
                vec3 fine = finer(q);
                c *= max(0.60 + 0.70 * fine.y + 0.30 * fine.z, 0.12);
                c += ink(gTone + 0.075 * float(face + 1) + 0.16) * (1.0 - smoothstep(px * t * 0.25, px * t * 1.1 + 0.0004, fine.x)) * (0.28 + 0.5 * gHats + ring);
            }
            c += rim * line * (0.75 + 0.6 * gHats + ring) + rim * exp(-edge * 24.0) * 0.10 * (1.0 - young);
            c *= mix(1.0, 0.45 + 0.55 * smoothstep(0.0, 0.12, edge) + line, gDark) * fog;
            col += thr * c;
            if (hits == 0) {
                vec3 wn = n;
                for (int j = SP_GENS - 1; j >= 0; j--) wn = about(wn, gBack[j].xyz, -gBack[j].w);
                look1 = reflect(rd, spun(wn, -gTileTurn));
                seen = t * uCamFocal / length(vec3(uv, uCamFocal));
                tint1 = vec3(0.12 + 0.9 * f) * fog * mix(vec3(1.0), ink(gTone + 0.4), 0.3);
            }
            thr *= stain * (0.34 + 0.30 * gClear) * (1.0 - 0.45 * gIn) * (1.0 - f) * (1.0 - 0.7 * line);
            hits++;
            if (hits >= (gIn > 0.5 ? 2 : SP_HITS) || max(thr.r, max(thr.g, thr.b)) < 0.05) { thr *= 0.5; break; }
            t += max(len, 0.01) + 4.0 * eps;
            last = t;
            back1 = 0;
            continue;
        }
        float go = min(min(d, gSafe) * 0.92, wall);
        // In a crack: the light that lives there.
        float in_ = smoothstep(0.10 + 0.25 * gOpen, -0.05, skin(q));
        float crackle = in_ * exp(-9.0 * max(d, 0.0)) / (0.22 + 1.7 * r * r);
        light += go * crackle;
        glow += thr * go * crackle * ink(gTone + 0.46 + 0.20 * r+ 0.10 * sin(3.0 * q.x + 2.0 * sin(2.0 * q.y + 0.2 * gTime.y))) * (1.0 + 2.2 * ringAt(1.2 * r) * gKick);
        last = t;
        t += max(go, 0.0012);
    }
    glow *= 1.5 + 1.2 * bass + 2.2 * gOpen * (1.0 - drop) - 0.9 * drop;
    col += glow / (1.0 + 0.8 * max(glow.r, max(glow.g, glow.b)));
    float back_ = 0.80 * (1.0 + 0.8 * uBackLayer);
    for (int i = 0; i < 2; i++) {
        vec3 w = i == 0 ? thr * back_ : tint1;
        if (max(w.r, max(w.g, w.b)) < (i == 0 ? 0.02 : 0.20)) continue;
        w = i == 0 ? w : max(w - 0.18, 0.0) * 1.2;
        col += w * mirror((i == 0 ? ro : ro + rd * min(t, 4.0)) * vec3(1.0, 1.0, 1.0 - 0.9 * gIn), i == 0 ? rd : look1, px, i == 0 ? 0.0 : 0.05);
    }
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.45), 0.0);
    col = col * col * 1.9 / (col + 0.42);
    col = col / (1.0 + 0.30 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(neonFinish(col, 1.5), 1.0);
    gl_FragDepth = sceneDepth(seen);
}
