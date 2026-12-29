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

// Neon City: one city-sized crystal before a burning sun. Shape: a fractal tower crystal (shards on shards), and
// Newton's fractal as the sun.
//
// A tower of glass with towers of glass growing out of its shoulders, and theirs out of them, floats over a land of
// lit streets; loose shards go round it. The sun behind is the great thing in the sky, and it is also what the glass is
// filled with and what the land mirrors: it is worked out once for every pixel, in whatever direction that pixel ends
// up looking: straight on, bent through a facet, or thrown back by the ground.
//
// THE CRYSTAL is one shard, a prism with a point, and a rule: fold space in four, step out to the shoulder, lean,
// shrink, and set the same shard again. How many sides it has, how far the young ones lean, how high they sit and how
// sharp they are all glide, so it runs from a spire to stacked cubes to an open flower to a thorn with nothing cut.
// THE SUN is Newton's method hunting the roots of z^5 = 1, its overshoot slowly turned, so petals bud petals.
// ONE TIDE, a marbled liquid laid over the screen, warp fed by warp, runs under sky and land.
//
// ---- audio ------------------------------------------------------------------
//
//   spectrum     a size of shard is a band: the great one stands on the lows, the last points on the highs
//   beat         a stride: the land slides by, the city dips and comes level
//   kick         it is knocked down on its cushion of air; a ring runs out through tide and streets
//   snare        a front of light climbs the glass from root to point
//   hats, treble the points spark
//   chroma       each loose shard is a note
//   bass         the sun swells
//   mids         the bands of growth in the glass burn
//   waveform     the sun's rim
//   build        a stage to a bar: the city comes down and takes root; it is wrung like a cloth; it is drawn out tall;
//                the land curls into a ball; it closes to a needle; and at every stage the sun is larger, until it
//                has swallowed sky, land and all
//   drop         the sun turns inside out: its fire is flung to the edge of everything round an open middle, and the
//                city bursts open there like a flower, leaping on every bar
//   section      the crystal grows by another habit
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Bounce        how hard it rides the beat: from a calm drift to leaps that ring through sky and streets
//   TEXTURE  Facets        from one bare block of glass to shards on shards with bands of growth cut into them
//   FLOW     Melt          from hard straight glass to a crystal that wrings and sways, in a wilder tide
//   TONE     Inner fire    from black glass with neon edges to glass brim full of the sun, in other colours
//   BUILD    Growth        from a low stub to a tower with great arms
//   SPACE    Altitude      from a crystal rooted in the streets to one that floats high over them
//
// Speed runs the clocks. Complexity (Morph) sends the crystal on through its habits, Warp bends the land into a little
// planet, Turbulence sets the shards at odds, Intensity the light. Spawn grows a second crystal, Fractal one more round
// of shards, Front layer the loose shards, Back layer the sun; Detail (steps) how many rounds are drawn.
//
// Written from scratch; no code was taken from any published shader.

#define NC_TAU 6.2831853
#define NC_RATE(k) (NC_TAU * float(k) / 7100.0)
#define NC_STEPS 56
#define NC_ROUNDS 5
#define NC_INKS 24
#define NC_TWIN_AT vec3(3.4, 0.0, 1.2)
/** One beat's walk; the land repeats every eight. */
#define NC_STRIDE 1.1
#define NC_LAND (8.0 * NC_STRIDE)

vec3 gInk[NC_INKS];   // the palette, once round, worked out once
float gBand[NC_ROUNDS];
vec2 gLean[NC_ROUNDS];
float gHigh[NC_ROUNDS];
vec4 gHabit;      // the crystal: hexagonal to square, how far its young lean, how high they sit, how sharp it is
float gRounds;
float gThick;
float gOut;       // how far out the young ones stand
float gWring;
float gMelt;
float gMeltAt;
float gStand;     // the crystal's middle, over the land
float gRing;      // the loose shards: how far out, how big
float gLoose;
int gTwins;
float gTwin;
float gWalk;
float gCurl;
float gMirror;    // the tide: how far mirrored, how hard stirred, how far run
float gStir;
vec2 gWave;       // the kick in it: how far out, how strong
float gTide;
float gSunR;
float gInside;    // 0 the sun .. 1 turned inside out
float gWild;
float gFire;
vec3 gSunDir;
vec3 gSunX;
vec3 gSunY;

// What map() was nearest to.
float gRidge;     // how near a ridge
float gLvl;       // which round, -1 a loose shard
float gUp;        // how far up its shard
float gId;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}

/** The habits it grows by. */
vec4 habit(float k) {
    k = mod(k, 5.0);
    if (k < 0.5) return vec4(0.0, 0.42, 0.10, 2.2);   // a cluster of spires
    if (k < 1.5) return vec4(1.0, 0.00, 0.52, 0.5);   // stacked blocks
    if (k < 2.5) return vec4(0.0, 1.05, 0.06, 1.5);   // an open flower
    if (k < 3.5) return vec4(1.0, 0.78, 0.62, 1.9);   // a thorn tree
    return vec4(0.3, 0.20, 0.34, 3.4);                // needles
}

/** The crystal, its middle at the origin: grown up, and by two thirds as much down. */
float crystal(vec3 p) {
    float k = p.y < 0.0 ? 1.5 : 1.0;
    p.y = abs(p.y) * k;
    p.xz += gMelt * 0.34 * sin(vec2(0.95, 0.80) * p.y + vec2(gMeltAt, 1.6 - gMeltAt)) * smoothstep(0.0, 2.0, p.y);
    p.xz *= turn(gWring * p.y);
    float d = 1e3;
    float s = 1.0;
    for (int i = 0; i < NC_ROUNDS; i++) {
        float on = min(gRounds - float(i), 1.0);
        if (on <= 0.0) break;
        float H = gHigh[i] * on;
        float R = gThick * (i == 0 ? 1.0 : 0.92) * (0.4 + 0.6 * on);
        // The prism, six sides or four; and its point.
        vec2 a = abs(p.xz);
        float a1 = 0.866 * a.x + 0.5 * a.y;
        float r = mix(max(a1, a.y), max(a.x, a.y), gHabit.x);
        float side = r - R * (0.62 + 0.38 * clamp(p.y / (0.7 * H), 0.0, 1.0));
        float peak = (r * gHabit.w + p.y - H) / sqrt(1.0 + gHabit.w * gHabit.w);
        float e = max(max(side, peak), -p.y - 0.25) / s;
        if (e < d) {
            d = e;
            gRidge = min(abs(side - peak), mix(min(abs(a1 - a.y), a.y), abs(a.x - a.y), gHabit.x)) / s;
            gLvl = float(i);
            gUp = p.y / H;
        }
        // On to the young ones, one at each of four shoulders, no two quite alike.
        p.xz += vec2(0.10, -0.06) * R;
        if (i == 1) p.xz = 0.7071 * vec2(p.x + p.z, p.z - p.x);
        p.xz = abs(p.xz);
        if (p.x < p.z) p.xz = p.zx;
        p.x -= R * gOut;
        p.y -= H * gHabit.z;
        p.xy = vec2(p.x * gLean[i].x - p.y * gLean[i].y, p.x * gLean[i].y + p.y * gLean[i].x);
        const float z = 1.85;
        p *= z;
        s *= z;
    }
    return d * mix(0.86, 0.55, min(abs(gWring) * 0.9 + 0.5 * gMelt, 1.0)) / k;
}

float map(vec3 p) {
    float d = 1e3;
    p.y -= gStand;
    for (int i = 0; i < gTwins; i++) {
        float s = i == 0 ? 1.0 : gTwin;
        vec3 was = vec3(gRidge, gLvl, gUp);
        float e = crystal((p - (i == 0 ? vec3(0.0) : NC_TWIN_AT)) / s) * s;
        if (e < d) { d = e; gRidge *= s; }
        else { gRidge = was.x; gLvl = was.y; gUp = was.z; }
    }
    // The loose shards, seven of them, each on its own height and of its own size.
    if (gLoose > 0.0) {
        float w = NC_TAU / 7.0;
        float a = atan(p.x, p.z) + 0.35 * gMeltAt;
        float id = floor(a / w);
        a = (fract(a / w) - 0.5) * w;
        id = mod(id, 7.0);
        float h = fract(id * 0.618 + 0.2);
        float l = length(p.xz);
        vec3 q = vec3(l * sin(a), p.y, l * cos(a));
        q -= vec3(0.0, 3.6 * h - 1.0 + 0.3 * sin(gMeltAt + 2.0 * id), gRing * (0.85 + 0.35 * fract(id * 0.382)));
        q.xy *= turn(0.5 * sin(id * 2.0 + 0.5 * gMeltAt));
        q.y *= 0.42;
        q = abs(q);
        float e = (q.x + q.y + q.z - gLoose * (0.6 + 0.7 * h)) * 0.55;
        if (e < d) {
            d = e;
            gLvl = -1.0; gId = id; gUp = 0.5;
            gRidge = min(min(q.x, q.y), q.z);
        }
    }
    return d;
}

/** The streets from above: x how lit, y a street's own number. */
vec2 streets(vec2 p, float px) {
    p.y += gWalk;
    p = abs(mod(p, NC_LAND) - 0.5 * NC_LAND);
    float s = 1.0;
    vec2 o = vec2(0.0);
    for (int i = 0; i < 4; i++) {
        p = abs(p);
        if (p.x < p.y) p = p.yx;
        p -= vec2(1.42, 0.55);
        p *= turn(0.7854);
        p *= 1.44;
        s *= 1.44;
        float l = min(abs(p.x), abs(p.y)) / s;
        float w = max(0.045 / float(i + 2), px);
        float on = 0.045 / float(i + 2) / w * (1.0 - smoothstep(0.0, w * 1.6, l));
        if (on > o.x) o = vec2(on, float(i));
    }
    return o;
}

vec2 cdiv(vec2 a, vec2 b) { return vec2(dot(a, b), a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-6); }

/** Newton's sun: z runs to a root of z^5 = 1, and the relaxation, a complex number, makes it circle on the way. */
vec3 sun(vec2 z, float px, float beat) {
    float r = length(z);
    float way = atan(z.y, z.x) / NC_TAU;
    z /= max(1.25 - 0.55 * r, 0.3);
    vec2 a = vec2(1.0 + 0.55 * gWild + 0.25 * sin(uTime * NC_RATE(190)), 0.55 * sin(uTime * NC_RATE(130)) + 0.35 * gWild);
    float near_ = 0.0;
    float trap = 1e3;
    for (int i = 0; i < 9; i++) {
        vec2 z2 = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y);
        vec2 z4 = vec2(z2.x * z2.x - z2.y * z2.y, 2.0 * z2.x * z2.y);
        vec2 z5 = vec2(z4.x * z.x - z4.y * z.y, z4.x * z.y + z4.y * z.x);
        vec2 st = cdiv(z5 - vec2(1.0, 0.0), 5.0 * z4);
        st = vec2(st.x * a.x - st.y * a.y, st.x * a.y + st.y * a.x);
        z -= st;
        near_ += exp(-6.0 * length(st));
        trap = min(trap, abs(length(z) - 0.62));
    }
    float root = atan(z.y, z.x) / NC_TAU;
    // Level lines of the hunt, running outward on darker ground.
    float lv = abs(fract(2.2 * near_ + 1.6 * log2(r + 0.02) + 5.0 * way - 0.5 * gTide) - 0.5) * 2.0;
    vec3 c = mix(ink(0.013 * near_ + 0.25 * root + 0.02), vec3(1.0, 0.55, 0.18), 0.30);
    c *= (0.36 + 0.74 * smoothstep(0.6, 9.0, near_)) * (0.34 + 0.66 * smoothstep(0.0, 0.8, lv));
    c += ink(0.25 * root + 0.85) * 0.5 * smoothstep(0.86, 0.99, lv) * smoothstep(0.03, 0.0, px);
    c *= 0.35 + 0.85 * c;
    return c + vec3(1.0, 0.85, 0.55) * exp(-18.0 * trap) * (0.35 + 0.5 * beat);
}

/** The one liquid under it all, at a place on the screen: marbled bands, warp fed by warp. */
vec3 tide(vec2 q) {
    // Mirrored about the middle, more or less as the music has it.
    q.x = mix(q.x, sqrt(q.x * q.x + 0.01), gMirror);
    float r = length(q);
    // The kick: one swelling that runs out through all of it.
    float on_ = (r - gWave.x) * 3.6;
    q *= 1.0 + gWave.y * on_ * exp(-on_ * on_) / max(r, 0.15);
    vec2 w = q * 1.5;
    for (int i = 0; i < 4; i++) {
        w += gStir * sin(w.yx * 1.45 + vec2(0.0, 2.1) * float(i) + vec2(1.0, -1.0) * gTide * (0.6 + 0.3 * float(i)));
    }
    float v = 0.32 * (w.x + 0.8 * w.y) + 0.55 * log2(r + 0.25) - 0.35 * gTide;
    float s = 3.0 * v;
    float edge = abs(fract(s) - 0.5) * 2.0;
    vec3 b = ink(0.075 * (floor(s) + 1.0) + 0.42 + 0.05 * gTide);
    vec3 c = mix(ink(0.075 * floor(s) + 0.42 + 0.05 * gTide), b, smoothstep(0.55, 1.0, fract(s)));
    c *= 0.10 + 0.55 * smoothstep(0.0, 0.85, 1.0 - edge) * (0.55 + 0.45 * sin(9.0 * v));
    return c + b * 0.75 * smoothstep(0.86, 0.99, edge);
}

/** The sun and the tide round it, in direction d. */
vec3 sky(vec3 d, vec3 flow, float px, float beat) {
    float f = max(dot(d, gSunDir), 0.05);
    vec2 z = vec2(dot(d, gSunX), dot(d, gSunY)) / (f * gSunR);
    float r = max(length(z), 1e-3);
    // Its rim is the waveform, bent round.
    float at = abs(atan(z.x, z.y)) / 3.14159265 * 31.0;
    float wv = mix(sndWave((floor(at) + 0.5) / 32.0), sndWave((min(floor(at) + 1.0, 31.0) + 0.5) / 32.0), smoothstep(0.0, 1.0, fract(at)));
    z *= 1.0 - 0.09 * wv * smoothstep(0.0, 2.0, at);
    // Inside out: what was at the middle goes to the edge of everything, and the rim is all that stays.
    z *= pow(r, -2.0 * gInside);
    float e = px / gSunR * (1.0 + gInside / r);
    r = length(z);
    // In the middle of the sun is a sun, and in the middle of that.
    for (int i = 0; i < 3; i++) {
        if (r > 0.33) break;
        z *= turn(2.2) / 0.33;
        r /= 0.33;
        e /= 0.33;
    }
    float in_ = 1.0 - smoothstep(1.0 - 1.5 * e, 1.0 + 1.5 * e, r);
    vec3 c = flow;
    if (in_ > 0.0) c = mix(c, sun(z, e, beat), in_);
    return c + vec3(1.0, 0.7, 0.4) * (0.9 * exp(-abs(r - 1.02) * 50.0) + 0.16 * exp(-2.5 * max(r - 1.0, 0.0)));
}

void main() {
    // Life's births (lib_grow) over the picture; uv itself at Life 0.
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float quiet = neonQuiet();
    float kick = min(neonKick(), 1.0) * (1.0 - quiet);
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * (1.0 - quiet);
    float hat = max(neonSparkle(), 0.7 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2);
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_SECTION_BARS + phase;
    float swing = SND_BAR_COUNT + phase;  // the song's bars: what sways on them is not jerked by a new section
    // The build climbs by its bars, a stage to each, done well inside its bar so that a corrected bar phase moves
    // nothing: c0 rooted, c1 wrung, c2 drawn out, c3 the land curls, c4 a needle. Past the last the sun swells on.
    float into = smoothstep(0.0, 0.29, phase);
    float climb = SND_CLIMB;
    float held = SND_IN_BUILD;
    float c0 = held * clamp(climb, 0.0, 1.0);
    float c1 = held * clamp(climb - 1.0, 0.0, 1.0);
    float c2 = held * clamp(climb - 2.0, 0.0, 1.0);
    float c3 = held * clamp(climb - 3.0, 0.0, 1.0);
    float c4 = held * clamp(climb - 4.0, 0.0, 1.0);
    float more = held * max(climb - 5.0, 0.0);
    float drop = SND_IN_DROP;
    float open_ = drop * smoothstep(0.02, 0.30, bars);
    drop = max(drop * (1.0 - exp(-5.0 * bars) * cos(7.0 * bars)), 0.5 * neonSurge());
    float stomp = 2.0 * k0;

    // The palette, once round.
    float tone = 0.9 * (k3 - 0.5) + neonKeyTurn() + 0.08 * (c1 + c3) + 0.10 * more + 0.13 * SND_SECTION_GLIDE;
    for (int i = 0; i < NC_INKS; i++) {
        float t = float(i) / float(NC_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(NC_TAU * (vec3(0.0, 0.33, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.6), t);
    }

    // The glide: a stride to the beat, the land going by under it; in the drop a leap to the bar.
    float ease = smoothstep(0.0, 0.85, clamp(SND_BEAT_PHASE, 0.0, 1.0));
    gWalk = NC_STRIDE * (mod(SND_BEAT_COUNT, 64.0) + ease);
    float step_ = sin(ease * 3.14159265);
    float leap = state == 3.0 && phase < 0.25 ? 16.0 * phase * (1.0 - 4.0 * phase) : 0.0;
    leap *= 0.6 * stomp * smoothstep(0.0, 0.2, drop);
    float alt = mix(mix(0.0, 1.7, min(2.0 * k5, 1.0)), 3.8, max(2.0 * k5 - 1.0, 0.0));
    gStand = alt * (1.0 - c0) + 0.10 * sin(uTime * NC_RATE(700)) + (0.12 * step_ - 0.42 * kick) * stomp * (1.0 - 0.7 * c0) + leap + 0.5 * drop;

    // The habit: another to each section, half a one to each bar of a verse, more by Complexity.
    float g = SND_SECTION_GLIDE + 0.5 * (SND_BAR_COUNT + into) + 3.4 * neonForm() + 0.35 * sin(uTime * NC_RATE(210));
    g = max(g, 0.0);
    gHabit = mix(habit(floor(g)), habit(floor(g) + 1.0), smoothstep(0.0, 1.0, fract(g)));
    gHabit = mix(gHabit, vec4(0.9, 0.10, 0.30, 0.9), 0.85 * c0 * (1.0 - c2));              // rooted: a squat block
    gHabit = mix(gHabit, vec4(0.0, 0.16, 0.40, 3.2), max(0.8 * c2, c4));                   // drawn out to a needle
    gHabit = mix(gHabit, vec4(0.0, 1.12 + 0.22 * sin(uTime * NC_RATE(500)), 0.10, 2.6), 0.92 * min(drop, 1.1));   // burst
    gMeltAt = uTime * NC_RATE(620);
    float grow = mix(mix(0.42, 1.0, min(2.0 * k4, 1.0)), 1.45, max(2.0 * k4 - 1.0, 0.0)) * (1.0 + 0.10 * c0 + 0.22 * c2 + 0.22 * c4 - 0.10 * drop);
    gThick = 0.86 * (0.75 + 0.5 * k4) * (1.0 - 0.18 * c2 - 0.22 * c4);
    for (int i = 0; i < NC_ROUNDS; i++) {
        float x = min(sndSpectrum(0.08 + 0.18 * float(i)), 1.0);
        gBand[i] = x * (1.0 - 0.5 * quiet);
        gHigh[i] = grow * (i == 0 ? 3.7 : 2.7) * (0.80 + (0.02 + 0.30 * stomp) * gBand[i]) * (i == 1 ? 1.0 + 0.45 * drop : 1.0);
        float l = gHabit.y + 0.9 * neonChaos() * sin(2.1 * float(i) + 1.0) + 0.05 * sin(gMeltAt + float(i));
        gLean[i] = vec2(cos(l), sin(l));
    }
    gRounds = 1.0 + 4.0 * k1 + 1.0 * clamp(uFractal, 0.0, 1.0);
    gRounds = clamp(gRounds, 1.0, min(1.6 + max(uSteps, 20.0) / 26.0, float(NC_ROUNDS)));
    gOut = 1.0 + 0.55 * drop + 0.35 * clamp(uFractal, 0.0, 1.0) - 0.30 * c4;
    gWring = 0.85 * c1 * (1.0 - 0.45 * c3) + 1.3 * max(k2 - 0.5, 0.0) * sin(gMeltAt * 0.7) + 0.10 * neonFlow();
    gMelt = clamp(2.8 * k2 * k2 - 0.45 + 0.5 * neonFlow(), 0.0, 2.0) * (0.8 + 0.4 * mids);
    gLoose = (0.30 + 0.12 * drop + 0.10 * bass) * (1.0 - 0.8 * c0 * (1.0 - c2)) * (1.0 + (uFrontLayer > 0.0 ? 1.1 : 1.0) * uFrontLayer);
    gRing = 3.3 + 1.0 * drop - 0.9 * c4 + 0.5 * uFrontLayer;
    gTwins = uSpawn > 0.0 ? 2 : 1;
    gTwin = 0.15 + 0.45 * clamp(uSpawn, 0.0, 1.0);
    gCurl = mix(mix(0.012, 0.14, neonFlow()), 0.14, c3);
    gFire = k3;

    // The tide goes on with the beat, is stirred by the lows, and mirrors itself in builds and every other section.
    gTide = uTime * 710.0 / 7100.0 + uSoundTimeSped.x * 852.0 / 7100.0 + 1.6 * neonForm();
    gStir = 0.40 + 0.16 * bass + 0.50 * k2 + 0.25 * neonFlow() + 0.16 * kick;
    gWave = vec2(1.7 * (1.0 - kick), 0.40 * k0 * smoothstep(0.02, 0.4, kick));
    gMirror = clamp(0.5 - 0.5 * cos(3.14159265 * SND_SECTION_GLIDE) + c1 + 0.35 * neonForm(), 0.0, 1.0);

    // The eye goes round in half a minute, from the street to over the points and back; a drop throws it round.
    float yaw = 0.30 + uTime * NC_RATE(213) + 0.25 * clamp(uCamPos.x, -1.5, 1.5) + 0.6 * drop;
    float crane = 0.5 + 0.5 * sin(uTime * NC_RATE(560) + 0.6);
    float tall = 3.7 * grow;
    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float dist = (2.5 + 0.78 * tall) * (1.0 - 0.22 * uCamDolly) * clamp(uCamFocal / 1.5, 0.6, 1.4) * mix(1.22, 1.0, smoothstep(0.45, 1.0, narrow));
    dist *= (1.0 + 0.15 * sin(uTime * NC_RATE(410) + 2.0)) * (1.10 - 0.18 * c1 + 0.04 * c3 - 0.20 * c4 - 0.10 * drop + 0.55 * drop * (1.0 - smoothstep(0.45, 1.0, narrow)));
    float mid = alt * (1.0 - c0) + 0.5 * drop + mix(0.22, 0.52, c0) * tall;
    vec3 ta = vec3(0.0, mid, 0.0);
    vec3 ro = ta + dist * vec3(sin(yaw), 0.0, cos(yaw));
    ro.y = max(mid + (crane - 0.55) * 0.95 * dist * (1.0 - 0.6 * c3) + 0.3 * clamp(uCamPos.y, -1.5, 1.5), 0.35);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, uCamFocal)));

    // The sun crosses the picture, low to high to low, near and far; the build draws it to the middle and swells it
    // over everything; the drop leaves it inside out about the city.
    float hold = max(min(c0 + 0.4 * c1, 1.0), open_);
    float cross_ = uTime * NC_RATE(760);
    vec2 at = vec2((0.30 + 0.34 * narrow) * sin(cross_ + 2.2), 0.32 + 0.18 * cos(cross_ + 2.2)) * (1.0 - hold);
    at += vec2(0.05 * sin(gMeltAt), 0.05 * cos(0.8 * gMeltAt)) * hold;
    gSunDir = normalize(fw + at.x * rt + at.y * up);
    gSunX = normalize(cross(up, gSunDir));
    gSunY = cross(gSunDir, gSunX);
    gSunR = 0.34 * (1.0 + 0.30 * sin(uTime * NC_RATE(530))) + 0.16 * c0 + 0.22 * c1 + 0.34 * c2 + 0.50 * c3 + 0.70 * c4 + 0.30 * more / (1.0 + 0.2 * more);
    gSunR = mix(gSunR, 0.50 + 0.10 * sin(1.5708 * swing), open_) * (1.0 + 0.10 * bass + 0.05 * kick) * (1.0 + 0.55 * uBackLayer);
    gInside = open_;
    gWild = clamp(0.5 * drop + 0.5 * neonChaos() + 0.2 * kick + 0.25 * c1 + 0.35 * c3 + 0.1 * more, 0.0, 1.3);
    float eaten = max(smoothstep(0.0, 1.0, 0.5 * (c2 + c3)), 0.0);   // the land goes into the sun as well

    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));
    // The land: a ball under the city. |oc|^2 - R^2 is written so that the big numbers cancel first.
    float tG = 1e5;
    float gb = dot(ro + vec3(0.0, 1.0 / gCurl, 0.0), rd);
    float gd = gb * gb - (dot(ro, ro) + 2.0 * ro.y / gCurl);
    if (gd > 0.0 && gb < 0.0) tG = -gb - sqrt(gd);
    // Only a ray through the ball round the crystal is marched at all.
    float reach = max(1.45 * gHigh[0] + 0.4 * gOut, 1.25 * gRing + 2.0 * gLoose) * (1.0 + 0.10 * gMelt) + (uSpawn > 0.0 ? 1.8 : 0.0);
    vec3 oc = ro - vec3(0.0, gStand + 0.1 * gHigh[0], 0.0);
    float b = dot(oc, rd);
    float h = b * b - dot(oc, oc) + reach * reach;
    float t = h > 0.0 ? max(-b - sqrt(h), 0.6) : 1e4;
    float end = h > 0.0 ? min(-b + sqrt(h), tG) : 0.0;
    int most = t < end ? int(clamp(uSteps, 24.0, float(NC_STEPS))) : 0;
    bool hit = false;
    for (int i = 0; i < NC_STEPS; i++) {
        if (i >= most || t > end) break;
        float d = map(ro + rd * t);
        if (d < px * t + 0.0005) { hit = true; break; }
        t += d;
    }
    // Where this pixel looks in the end: on, through a facet, or back up off the land.
    vec3 dir = rd;
    vec3 n = vec3(0.0, 1.0, 0.0);
    vec2 bend = vec2(0.0);
    if (hit) {
        vec3 p = ro + rd * t;
        n = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 o = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += o * map(p + o * (0.8 * px * t + 0.0008));
        }
        n = unitOr(n, -rd);
        dir = normalize(rd - 0.55 * n);
        bend = 0.40 * vec2(dot(n, rt), dot(n, up));
    } else if (tG < 1e4) dir = normalize(vec3(rd.x, rd.y * (2.0 * eaten - 1.0), rd.z));
    vec3 flow = tide(uv + bend);
    vec3 seen = sky(dir, flow, px * (hit ? 3.0 : 1.0), bass);
    vec3 col = seen;
    if (hit) {
        float y = ro.y + rd.y * t - gStand;
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - ndv, 3.0);
        float key = max(dot(n, normalize(vec3(0.0, 0.7, 0.0) - 0.6 * fw + 0.6 * rt)), 0.0);
        bool loose = gLvl < 0.0;
        float lv = max(gLvl, 0.0);
        float band = gBand[int(lv)];
        // Neon of its own, running up it; each round of shards a step on.
        vec3 neon_ = ink(0.55 + 0.11 * lv + 0.10 * y + (loose ? gId / 7.0 : 0.0) - 0.1 * gTide);
        vec3 other = ink(0.05 + 0.11 * lv + 0.10 * y);
        float fire = 0.18 + 0.95 * gFire;
        col = seen * fire * (0.45 + 0.75 * ndv) + neon_ * (0.05 + 0.34 * key) + other * fr * 0.55;
        // Bands of growth, chevrons up the glass, that burn with the mids and climb.
        float wide = px * t;
        float c = abs(fract((y * 1.6 + 1.2 * gRidge) * exp2(floor(0.5 * lv)) * mix(0.8, 2.6, k1) - gTide) - 0.5);
        float cut = smoothstep(0.10, 0.02, c) * smoothstep(0.05, 0.01, wide);
        col = mix(col, col * 0.45, smoothstep(0.32, 0.10, c) * 0.6 * k1);
        col += neon_ * cut * (0.15 + 0.9 * mids) * smoothstep(0.0, 0.6, k1);
        // The ridges are drawn in light.
        float w = (0.030 + 0.020 * kick) / (1.0 + 0.5 * lv);
        float line_ = smoothstep(w + 1.3 * wide, 0.35 * w, gRidge);
        col += mix(neon_, vec3(1.0, 0.95, 0.9), 0.35) * line_ * (0.75 + 0.9 * band);
        col += neon_ * 0.22 * exp(-gRidge * 9.0) * (0.6 + band);
        // The snare climbs; the points spark; a loose shard knows its note.
        col += other * 1.4 * exp(-5.0 * abs(y + 1.5 - 6.5 * (1.0 - snare))) * smoothstep(0.05, 0.3, snare);
        col += (0.4 + other) * smoothstep(0.80, 1.0, gUp) * (0.15 + 1.1 * hat);
        if (loose) { float note = sndChroma(mod(gId * 5.0, 12.0)); col += neon_ * (0.10 + 1.1 * note * note); }
        col *= mix(1.0, neonGlow(), 0.7);
    } else if (tG < 1e4) {
        vec2 q = ro.xz + rd.xz * tG;
        vec2 s = streets(q, px * tG / max(sqrt(gd) * gCurl, 0.05));
        float r = length(q);
        // The bounce: a ring out from under it.
        float wave = exp(-2.2 * abs(r - 1.0 - 9.0 * (1.0 - kick))) * smoothstep(0.03, 0.35, kick) * min(stomp, 1.6);
        vec3 lamp = ink(0.21 * s.y + 0.5);
        vec3 land = flow * 0.75 + seen * 0.28;
        land *= 1.0 - 0.6 * exp(-0.5 * r * r / (1.0 + gStand));
        land += lamp * (s.x * (0.45 + 0.8 * gBand[int(s.y)] + 1.6 * wave) + 0.35 * wave) * neonGlow();
        land = mix(land, flow * 0.8, 1.0 - exp(-0.02 * tG));
        col = mix(land, seen, eaten);
    }
    fragColor = vec4(neonFinish(col, 1.2), 1.0);
}
