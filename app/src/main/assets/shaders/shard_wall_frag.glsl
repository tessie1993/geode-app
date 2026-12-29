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

// Shard Wall: a wall of dark glass engraved with glowing frames, every line of it turned by the golden word; it rises into
// stepped towers and closes into a canyon.
//
// Fractal family: the Fibonacci word fractal. Write the word 0, 01, 010, 01001 .. (each the last two joined) and walk it, a step a
// letter, turning left or right at each 0: the walk is four copies of itself and a fifth, smaller. Here every open square
// of the curve is filled with frames within frames, each a terrace with a sloped edge, and the copies are the same again,
// smaller. How large the copies are is free, so the whole wall slides from one such curve to another.
//
// Music: kick - a charge runs out over the wall from the middle of each great square; bass - the frames sink and swell; snare -
// the terraces step; mids - the light in the glass is stirred; treble and hats - the cuts glint; notes - each square has its
// own and lights; pitch - the height of the lamp; bar - the copies slide, the way we look goes on; build - the frames turn
// from pits to stepped towers, one generation a bar, the greatest first; drop - a canyon with frames on both its walls, its
// floor and its roof, square bays opening left and right in turn, and the light at its end raking along them; section - the hues.
//
// Knobs: 0 PULSE how far the beat lifts and lights it; 1 TEXTURE a few great squares .. squares in squares in squares; 2 FLOW how
// fast we go and how the light swims; 3 TONE the hues, clear or deep; 4 BUILD low relief .. towers; 5 SPACE close .. far.
// Morph slides the copies, Formula widens the curve, Warp folds the wall, Turbulence stirs the light, Spawn and Fractal add a
// generation, Front layer the size of the squares, Back layer the word in the sky, Soft shadows the dark in the depths.
// Written from scratch.

#define SW_TAU 6.2831853
#define SW_STEPS 116
#define SW_LEVELS 5
#define SW_INKS 12
#define SW_SILVER 0.41421356

vec3 gInk[SW_INKS];
float gTile;        // how tall one whole curve stands, in world units
float gRu;          // how large the copies on top are, 0.34..0.47 (the golden word: root 2 - 1)
float gWide;        // how wide a curve is to its height (the golden word: root 2)
float gRise[SW_LEVELS];  // how high each generation stands on the last
float gLift[SW_LEVELS];  // how steeply its frames climb inward; below nothing, they go down
float gOver[SW_LEVELS];  // the most that stands on a copy, itself included
float gBase[SW_LEVELS];  // and how that begins at its rim
float gSteep[SW_LEVELS]; // and how steeply it goes on
float gBevel;       // how broad a frame is
float gCount;       // how many generations
float gTop;         // nothing of the wall stands higher than this
float gBend;        // half the angle the wall is folded by
float gArc;         // the radius of the fold
float gAt;
float gStride;
float gPx;
float gFlow;
float gStir;
float gLeast;       // the least step past the border of a copy: a border is no surface
float gHall;        // the canyon: 0 none .. 1 closed over us
float gEngrave;     // how deep the level copies are engraved, frames in frames
float gTaper;       // how much of a frame is its sloped edge
float gRoof;        // how high it is

// What the last map() found.
vec3 gW;            // the place on the wall, z out of it
vec3 gOut;          // the way out of the wall
vec3 gU;            // the ways along it
vec3 gV;
float gId;          // which copy of which copy
float gLevel;       // which generation it is open at
float gStep;        // which frame, 0 on the brim and on the copies
float gRule;        // 1 on the fine lines, 0 on the frames
float gRim;         // how near the edge of the frame
float gFoot;        // how high the step is, and the next one up
float gNext;
float gSize;        // how large its generation, in world units
float gRun;         // how far out from the middle of the great square

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float box(vec2 q, vec2 h) { q = abs(q) - h; return max(q.x, q.y); }

/** The way to something that begins `side` away and is `over` below us. */
float corner(float side, float over) { return over <= 0.0 ? side : (side <= 0.0 ? over : sqrt(side * side + over * over)); }

/** The way to a stepped tower that begins `side` away, starts `up` below us and leans back by `steep`; `over` is its top. */
float tower(float side, float over, float up, float steep) {
    return max(corner(side, over), (side * steep + up) / sqrt(1.0 + steep * steep));
}

/** The wall at w: x and y along it, z out of it. A curve is four copies of itself and, in the middle, a smaller one. */
float relief(vec3 w) {
    vec2 p = w.xy / gTile;
    float h = w.z;
    float col = floor(p.x / gWide + 0.5);
    p.x -= gWide * col;
    float cell = floor(p.y);
    vec2 q = vec2(abs(p.x), p.y - cell);
    cell = mod(cell, 4.0);
    if (mod(cell, 2.0) > 0.5) q.y = 1.0 - q.y;
    float id = (p.x < 0.0 ? 0.37 : 0.0) + 0.7 * col + 1.3 * cell;
    float S = gTile;
    float a = gWide, ru = gRu, rt = (1.0 - ru) / a, rl = 1.0 - 2.0 * ru;
    float d = 1.0e3, own = 1.0e3;
    float high = 0.0, most = 0.0;
    float rim = 1.0e3, next = 0.0;
    gRun = length(q);
    gStep = 0.0;
    gRule = 0.0;
    gLevel = float(SW_LEVELS);
    for (int k = 0; k < SW_LEVELS; k++) {
        float on = clamp(gCount - float(k), 0.0, 1.0) * smoothstep(mix(44.0, 28.0, gEngrave), mix(120.0, 76.0, gEngrave), S / (gPx * gAt));
        if (on <= 0.0) { gLevel = float(k); break; }
        q.x = abs(q.x);
        // Its three copies on this side: the one that lies on top, the one that stands, half of the small one.
        vec2 u = q - vec2(0.5 * a * (1.0 - ru), 1.0 - 0.5 * ru);
        vec2 t = q - vec2(0.5 * (a - rt), 0.5 * (1.0 - ru));
        vec2 l = q - vec2(0.0, 1.0 - ru + 0.5 * rl);
        float du = box(u, 0.5 * ru * vec2(a, 1.0));
        float dt = box(t, 0.5 * vec2(rt, 1.0 - ru));
        float dl = box(l, 0.5 * rl * vec2(a, 1.0));
        float m = min(du, min(dt, dl));
        float above = h - most - gOver[k] * on;
        gSize = S;
        if (m >= 0.0) {
            // An open square: frames within frames, each with a sloped edge.
            d = min(d, tower(m * S, above, h - most - gBase[k], gSteep[k]));
            float out_ = (k > 0 ? min(m, q.y) : m) * S;
            float wide = gBevel * S;
            float seen = smoothstep(3.0, 9.0, wide / (gPx * gAt));
            float n = min(floor(out_ / wide), 5.0);
            float fall = on * seen * gLift[k] * wide;
            float in_ = out_ - n * wide;
            float b = gTaper * wide;
            float run = 1.0 / sqrt(b * b + fall * fall);
            float here = high + n * fall;
            if (fall >= 0.0) {
                own = n > 0.5 ? max(h - here, ((h - here + fall) * b - in_ * fall) * run) : h - here;
                if (n < 5.0) {
                    own = min(own, max(h - here - fall, ((h - here) * b - (in_ - wide) * fall) * run));
                    d = min(d, corner(2.0 * wide - in_, h - high - 5.0 * fall));
                }
            } else {
                own = h - here;
                if (n > 0.5) {
                    own = min(own, max(h - here + fall, ((h - here) * b - (b - in_) * -fall) * run));
                    d = min(d, corner(in_ + wide - b, h - high));
                }
            }
            rim = min(n > 0.5 ? abs(in_ - b) : in_, n < 5.0 ? wide - in_ : 1.0e3) / max(seen, 0.02);
            // The slopes of the towers are ruled along.
            if (n > 0.5 && in_ < b && gEngrave > 0.0) {
                float rule = abs(fract(4.0 * in_ / b) - 0.5) * 0.25 / (run * max(gEngrave * smoothstep(5.0, 14.0, 0.25 / (run * gPx * gAt)), 0.02));
                if (rule < rim) { rim = rule; gRule = 1.0; }
            }
            next = high + gRise[k] * (0.30 * gBevel * S * ru * smoothstep(3.0, 9.0, 0.30 * gBevel * S * ru / (gPx * gAt)) < 1.5 * gPx * gAt ? 1.0 : 0.25);
            high = here;
            gStep = n + 0.5;
            gLevel = float(k);
            break;
        }
        // The others are walls beside us, and so may the open square be.
        d = min(d, tower((du < 0.0 ? min(dt, dl) : (dt < 0.0 ? min(du, dl) : min(du, dt))) * S, above, h - most - gBase[k], gSteep[k]));
        float lift = max(gLift[k], 0.0);
        d = min(d, tower(-m * S, h - most - 5.0 * gBevel * S * on * lift, h - most - gBevel * S * lift, lift));
        float r = du < 0.0 ? ru : (dt < 0.0 ? rt : rl);
        if (du < 0.0) { q = vec2(u.x, u.y + 0.5 * ru) / ru; id += 1.0; }
        else if (dt < 0.0) { q = vec2(-t.y, 0.5 * rt - t.x) / rt; id += 2.0; }
        else { q = vec2(l.x, l.y + 0.5 * rl) / rl; id += 3.0; }
        id = id * 1.618;
        // Its sides go up in four.
        float e = -m * S;
        float wide = 0.30 * gBevel * S * r;
        float seen = smoothstep(3.0, 9.0, wide / (gPx * gAt));
        wide = wide * seen + 1.0e-5;
        // Too narrow to see, the four are one.
        float n = wide < 1.5 * gPx * gAt ? 3.0 : min(floor(e / wide), 3.0);
        float rise = on * gRise[k];
        if (n < 3.0) d = min(d, corner((n + 1.0) * wide - e, above));
        float edge = min(e - n * wide, n < 3.0 ? (n + 1.0) * wide - e : 1.0e3);
        if (n > 0.5) edge /= max(seen, 0.02);
        if (edge < rim) { rim = edge; next = high + rise * 0.25 * min(n + 2.0, 4.0); }
        high += rise * 0.25 * (n + 1.0);
        most += rise;
        S *= r;
        own = h - high;
    }
    if (gStep < 0.25 && gEngrave > 0.0) {
        // Where the copies end they are level, and engraved.
        float e = min(0.5 * a - abs(q.x), min(q.y, 1.0 - q.y)) * S;
        float wide = 0.11 * S;
        float seen = smoothstep(4.0, 9.0, wide / (gPx * gAt)) * gEngrave;
        float cut = abs(e - (floor(min(e / wide, 3.99)) + 0.5) * wide) / max(seen, 0.02);
        if (cut < rim) { rim = cut; gRule = 1.0; }
    }
    gRim = rim;
    gFoot = high;
    gNext = next;
    gId = id;
    return min(max(d, gLeast), own);
}

/** From the world to the wall: x and y along it, z away from it. It is folded round an arc, so that flat it is a wall
 *  and folded a canyon. */
vec3 unfold(vec3 p) {
    if (gBend < 0.004) return vec3(p.x, p.z, p.y);
    vec2 c = vec2(p.x, p.y - gArc);
    float r = length(c);
    float th = atan(c.x, -c.y);
    float lim = gBend * (1.0 + 0.13 * sin(0.42 * p.z + 0.5));
    if (abs(th) < lim) return vec3(gArc * th, p.z, gArc - r);
    float sg = p.x < 0.0 ? -1.0 : 1.0;
    float s = sin(lim), k = cos(lim);
    vec2 q = vec2(abs(p.x), p.y - gArc);
    vec2 along = vec2(k, s);
    float x = dot(q - gArc * vec2(s, -k), along);
    float h = dot(q - gArc * vec2(s, -k), vec2(-s, k));
    return vec3(sg * (gArc * lim + x), p.z, h);
}

/** The canyon: its floor, its two walls and its roof are each the same wall of frames. Bays open left and right in turn. */
float hall(vec3 p) {
    float T = gTile;
    float m = 1.0e3, sideways = 0.0, post = 1.0e3, edge = 1.0e3, tag = 0.0;
    vec3 wo = vec3(0.0), wv = vec3(0.0, 0.0, 1.0);
    for (int i = 0; i < 2; i++) {
        float s = i == 0 ? 1.0 : -1.0;
        float z = p.z + (i == 0 ? 0.0 : 2.0 * T);
        float saw = mod(z, 4.0 * T) - 2.0 * T;
        float X = s * p.x;
        float back = 1.05 * T - X;
        float a = 0.44 * T - X, b = T - abs(saw);
        // a: to the face along the way; b: to the end of the bay.
        float c = max(a, b);
        if (back < m) { m = back; wo = vec3(-s, 0.0, 0.0); wv = vec3(0.0, 0.0, 1.0); sideways = z; tag = 0.21 + 0.3 * s; }
        if (c < m) {
            m = c;
            if (a > b) { wo = vec3(-s, 0.0, 0.0); wv = vec3(0.0, 0.0, 1.0); sideways = z; tag = 0.43 + 0.3 * s; }
            else { wo = vec3(0.0, 0.0, saw < 0.0 ? 1.0 : -1.0); wv = vec3(1.0, 0.0, 0.0); sideways = p.x + 0.55 * T; tag = 0.63 + 0.3 * s; }
        }
        // A post stands on the outer corner.
        float e = min(0.9 * gTop + 0.02 * T, 0.17 * T);
        float q = max(c - e, -(min(a, b) + 0.6 * e));
        if (q < post) { post = q; edge = abs(a - b); }
    }
    float roof = gRoof + 22.0 * (1.0 - gHall);
    float wallTop = mix(-0.5, roof, gHall);
    float hw = corner(m, p.y - wallTop), hf = p.y, hr = roof - p.y;
    post = corner(post, p.y - wallTop);
    vec3 w = vec3(p.x, p.z + T, hf);
    gOut = vec3(0.0, 1.0, 0.0); gU = vec3(1.0, 0.0, 0.0); gV = vec3(0.0, 0.0, 1.0);
    // While the walls come up we are over them, and their tops are plain.
    bool overs = p.y > wallTop;
    float plain = overs ? hw : 1.0e3;
    if (overs) hw = 1.0e3;
    float first = hf, second = min(hw, hr), id = 0.0;
    if (hr < first) {
        second = min(first, hw); first = hr; id = 0.77;
        w = vec3(p.x + 0.5 * gWide * T, p.z, hr); gOut = vec3(0.0, -1.0, 0.0);
    }
    if (hw < first) {
        second = first; first = hw; id = tag;
        w = vec3(p.y - 0.5 * gRoof, sideways, hw); gOut = wo; gU = vec3(0.0, 1.0, 0.0); gV = wv;
    }
    gW = w;
    float d = first > gTop + 0.1 ? first - gTop : relief(w);
    d = min(d, max(min(second - gTop, plain), gLeast));
    gId += id;
    // A sloped beam runs along every inner corner.
    float c = min(1.35 * gTop, 0.2 * T) * gHall;
    float beam = (first + second - c) * 0.7071;
    if (min(beam, post) < d) {
        bool isPost = post < beam;
        d = min(beam, post);
        gRim = isPost ? edge : 0.7071 * abs(abs(first - second) - c);
        gStep = 0.0;
        gLevel = 1.0;
        gSize = 0.45 * T;
        gFoot = -1.0e3;
        gNext = 1.0e3;
        gRun = 1.0;
        if (!isPost) gOut = vec3(0.0);
    }
    return d;
}

float map(vec3 p) {
    if (gHall > 0.0) return hall(p);
    vec3 w = unfold(p);
    gW = w;
    if (w.z > gTop + 0.1) return (w.z - gTop) * 0.95;
    return relief(w) * gStride;
}

/** The liquid light that is behind all and in all: x its place in the ink, y its brightness, z its fine lines. */
vec3 flow(vec3 d) {
    vec3 w = d * 1.7;
    for (int i = 0; i < 3; i++) w += gStir * sin(w.yzx * (1.3 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + gFlow * (i == 1 ? -1.0 : 1.0));
    float v = 0.33 * (w.x + w.y - 0.8 * w.z);
    float b = abs(fract(2.0 * v) - 0.5) * 2.0;
    float m = 0.5 + 0.5 * sin(2.7 * w.y + 1.9 * w.x);
    return vec3(v, m * m * (0.4 + 0.6 * b), smoothstep(0.80, 1.0, abs(fract(9.0 * v + 0.6 * w.z) - 0.5) * 2.0));
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + smoothstep(0.0, 1.0, phase);
    vec3 clock = uSoundTimeSped;
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float glide = SND_SECTION_GLIDE;

    float tone = 0.12 + 0.011 * clock.y + 0.30 * glide + 0.7 * (k3 - 0.5) - 0.075 * climb - 0.16 * drop;
    for (int i = 0; i < SW_INKS; i++) {
        float x = float(i) / float(SW_INKS);
        float t = tone + 0.14 * sin(SW_TAU * x) + mix(0.61, 0.66, drop) * smoothstep(0.32, 0.45, x) * smoothstep(0.75, 0.62, x);
        vec3 c = 0.5 + 0.5 * cos(SW_TAU * (vec3(0.0, 0.34, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.7), t);
    }

    // The word itself slides: the copies on top grow while the small one in the middle goes, and back.
    float sway = 0.5 + 0.5 * sin(0.55 * bars + 1.1 + 2.0 * neonForm() + 1.3 * glide);
    float grown = smoothstep(0.0, 1.0, climb) * (1.0 - drop);
    gRu = mix(mix(mix(0.36, 0.45, sway), 0.44 + 0.02 * sway, grown), 0.40, drop);
    gWide = SW_SILVER + 1.0 + (0.22 - 0.10 * grown) * sin(0.39 * bars + 0.6) * (1.0 - drop) + 0.12 * grown + 0.24 * uFormula;
    gTile = mix(5.2, 6.4, drop) * mix(1.3, 0.8, k1) * (1.0 + 0.2 * uFrontLayer);
    gCount = clamp(3.2 + 0.3 * climb + 2.4 * (k1 - 0.5) + uFractal + uSpawn, 1.5, 4.98);
    // One generation a bar: its frames, that went down in steps, come up and are a stepped tower; the greatest first.
    // On the drop we go down first, and then the walls come up beside us and the roof over us.
    gHall = smoothstep(0.35, 1.0, drop);
    float down = smoothstep(0.0, 0.5, drop);
    float flat_ = 1.0 - drop;
    gBevel = mix(0.056, 0.066, grown) * (1.0 + 0.30 * sin(0.31 * bars) * flat_ * (1.0 - clamp(climb, 0.0, 1.0)));
    float deep = mix(0.35, 1.15, k4) * (0.70 + 0.5 * bass * pulse + 0.5 * snare * pulse);
    float tower = mix(0.5, 1.7, k4) * (0.75 + 0.18 * climb) * (1.0 + 0.10 * (bass + snare) * pulse);
    float over = 0.0, base = 0.0, most_ = 0.0, steep = 0.0;
    for (int k = SW_LEVELS - 1; k >= 0; k--) {
        float f = float(k);
        float up = smoothstep(0.0, 1.0, (climb - 0.70 * f) / 1.3);
        float small = pow(0.45, f);
        gRise[k] = mix(0.35, 1.65, k4) * gTile * 0.075 * small * mix(1.0, 0.45, drop);
        gLift[k] = mix(mix(-deep, tower * (k == 0 ? 1.0 + 0.35 * smoothstep(2.2, 4.0, climb) : 1.4 + 0.35 * f), up), (k % 2 == 0 ? 0.62 : -0.62) * deep, min(3.0 * drop, 1.0));
        // What stands on a copy leans back: no higher than this over its rim, and so steep.
        gBase[k] = gRise[k] + base + most_;
        gSteep[k] = steep;
        base += gRise[k];
        most_ = max(most_, gBevel * gTile * small * max(gLift[k], 0.0));
        steep = max(steep, gLift[k]);
        gOver[k] = gRise[k] + over;
        over = max(gOver[k], 5.0 * gBevel * gTile * small * max(gLift[k], 0.0));
    }
    gTop = over;
    gEngrave = grown;
    gTaper = mix(0.24, 0.46, grown);
    gRoof = 1.12 * gTile * mix(0.8, 1.35, k5);
    gBend = clamp((0.10 + 0.03 * climb + 0.22 * sin(1.1 * bars + 2.0) + neonFlow() * 0.4) * flat_ * (1.0 - 0.95 * smoothstep(1.4, 2.8, climb)), 0.0, 0.8);
    gArc = 6.5 + gTop;
    gStride = mix(0.94, 0.80, min(gBend * 8.0, 1.0));
    gFlow = 0.35 * clock.y + 0.12 * clock.x;
    gStir = 0.30 + 0.55 * k2 + 0.12 * mids + 0.3 * neonChaos();

    // We go along the wall, over the great open squares; and on the drop down into them.
    // It lingers where a great square is, and hurries over what is between.
    float count = 0.34 * bars - 0.15 + (2.0 * k2 - 1.0) * 0.16 * sin(0.4 * bars);
    float part = fract(count);
    float gone = 2.0 * gTile * (count + 0.85 * flat_ * (smoothstep(0.35, 0.75, part) - part));
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float dist = (3.3 + 0.8 * sin(0.9 * bars)) * mix(0.62, 1.6, k5) / 1.06 * mix(1.25, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 - 0.25 * uCamDolly);
    // As the towers rise the eye comes down among them.
    float tight = clamp(0.25 * climb, 0.0, 1.0);
    dist = max(dist * (1.0 - 0.20 * tight), 0.5) + gTop * 0.80;
    // Down in the canyon the way goes faster, and the eye swings toward the bay that opens.
    float along = gone + drop * mod(0.9 * gTile * bars, 4.0 * gTile);
    float swing = cos(1.5707963 * along / gTile);
    float yaw = mix(0.42 + 0.55 * sin(0.85 * bars + 0.4), 0.42 * cos(1.5707963 * along / gTile + 0.7), drop);
    float tilt = mix(0.98 - 0.30 * tight + (0.27 - 0.15 * tight) * sin(1.6 * bars + 0.2), 0.05 + 0.20 * sin(1.7 * bars), drop);
    float roll = (0.30 + 0.35 * sin(0.37 * bars + 1.0)) * flat_ + 0.35 * drop * sin(1.3 * bars + 0.7);
    // By the end of the build the eye is low and near, and the greatest stands over the horizon.
    float low = smoothstep(2.0, 3.8, climb) * (1.0 - down);
    tilt = mix(tilt, 0.10 + 0.06 * sin(1.6 * bars), low);
    // Forward is along the wall (z), down onto it by tilt.
    vec3 fw = normalize(vec3(sin(yaw) * cos(tilt), -sin(tilt), cos(yaw) * cos(tilt)));
    vec3 up0 = normalize(vec3(sin(roll), cos(roll), 0.0));
    // On the wall the eye goes round the place it looks at; in the canyon it is on its way.
    float ahead = (dist - 0.35 * gTop) / tan(max(tilt, 0.35)) * (1.0 - down);
    ahead = mix(ahead, gTile * mix(0.85, 1.30, k5), low);
    float aside = 0.10 * gTile * sin(0.7 * bars + 0.9);
    vec3 ro = vec3(aside * (1.0 - down) - ahead * sin(yaw) + 0.10 * gTile * swing * drop, mix(mix(dist, 0.72 * gTop, low), gRoof * (0.46 + 0.10 * sin(1.1 * bars)), down), along - ahead * cos(yaw));
    vec3 rt = normalize(cross(up0, fw));
    vec3 up = cross(fw, rt);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, uCamFocal * mix(1.0, 0.80, drop))));
    gPx = 2.0 / (uResolution.y * uCamFocal);
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));

    // One loop: the way to the wall, then the four looks round the place for its lean.
    float t = 0.02, safe = 0.0, reach = mix(30.0, 60.0, drop), used = 0.0;
    float most = clamp(uSteps * 1.15, 32.0, float(SW_STEPS));
    vec3 at = vec3(0.0), n = vec3(0.0);
    vec4 what = vec4(0.0), more = vec4(0.0);
    float run = 0.0;
    vec3 wall = vec3(0.0), out_ = vec3(0.0), wu = vec3(0.0), wv = vec3(0.0);
    int tap = 0;
    bool met = false, back = false;
    for (int i = 0; i < SW_STEPS + 4; i++) {
        vec3 tet = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        vec3 p = met ? at + tet * (0.6 * gPx * t + 0.0008) : ro + rd * t;
        gAt = max(t, 1.0);
        gLeast = met ? -1.0 : 0.8 * gPx * t;
        float d = map(p);
        if (!met) {
            // Through a side: halve the way back; what we read is the place just before it.
            used += 1.0;
            if (d < 0.0 && !back) {
                if (t - safe > 0.2 * gPx * t) t = 0.5 * (t + safe); else { t = safe; back = true; }
                continue;
            }
            safe = t;
            if (back || d < (used > most ? 0.06 : 0.15 * gPx) * t) {
                met = true;
                at = p;
                what = vec4(gId, gStep, gLevel, gRim);
                more = vec4(gSize, gFoot, gNext, gRule);
                run = gRun;
                wall = gW;
                out_ = gOut;
                wu = gU;
                wv = gV;
                continue;
            }
            t += d;
            if (t > reach) break;
            if (used > most) break;
        } else {
            n += tet * d;
            if (++tap > 3) break;
        }
    }
    if (met) n = normalize(n + 1.0e-9);
    vec3 look = met ? reflect(rd, n) : rd;
    vec3 f = flow(look);
    // The same word once more: far off as a sky of lines, and close by as what lies under the glass.
    vec2 under;
    float px = gPx * t;
    if (met) {
        if (gHall <= 0.0) {
            // Out of the wall is toward the middle of its fold.
            float th = clamp(atan(at.x, gArc - at.y), -gBend, gBend);
            out_ = vec3(-sin(th), cos(th), 0.0);
            wu = vec3(out_.y, -out_.x, 0.0);
            wv = vec3(0.0, 0.0, 1.0);
        }
        vec3 into = refract(rd, n, 0.70);
        under = wall.xy + vec2(dot(into, wu), dot(into, wv)) * (0.10 * gTile + 0.25);
        gAt = 1.6 * t;
    } else {
        under = 1.6 * (1.0 + 0.6 * uBackLayer) * gTile * rd.xz / (0.35 + abs(rd.y)) + vec2(0.0, along * 0.5);
        gAt = 9.0;
    }
    gLeast = 0.0;
    gEngrave = 0.0;
    relief(vec3(under, 0.0));
    float slant = met ? clamp(-dot(n, rd), 0.2, 1.0) : 1.0;
    float fine = gPx * gAt / slant;
    float lace = smoothstep(2.2 * fine + 0.006, 0.8 * fine, gRim) * (slant - 0.15) * smoothstep(12.0, 40.0, gSize / fine);
    vec3 sky = ink(0.4 * f.x + 0.1) * (0.04 + 0.75 * f.y) + ink(0.4 * f.x + 0.5) * f.z * 0.10;
    // The light at the end of the canyon.
    float sun = (0.75 * pow(max(rd.z, 0.0), 40.0) + 0.45 * pow(max(rd.z, 0.0), 7.0)) * drop;
    vec3 glow = mix(ink(0.50), vec3(1.0, 0.90, 0.75), 0.5) * sun;
    vec3 col = vec3(0.0);
    if (met) {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = 0.06 + 0.94 * pow(1.0 - ndv, 4.0);
        vec3 lamp = normalize(vec3(0.7 * sin(0.4 * bars), 0.5 + high, 0.6));
        float key = max(dot(n, lamp), 0.0);
        bool pit = what.y > 0.25;
        float steps = floor(what.y);
        float hue = 0.05 * what.z + 0.10 * fract(what.x) + 0.07 * ndv + shadeEscape(0.15 * what.y);
        vec3 body = ink(hue);
        float note = sndChroma(floor(fract(what.x * 0.37) * 12.0));
        note *= note * live;
        bool beam = dot(out_, out_) < 0.5;
        float facing = beam ? 1.0 : dot(n, out_);
        bool riser = what.y < 1.0 && (facing < 0.25 || wall.z - more.y > 0.015 * more.x + 2.0 * px);
        float large = clamp(more.x / gTile, 0.0, 1.0);
        // The cuts: the larger the square, the brighter its line.
        float rim = riser ? min(abs(more.z - wall.z), abs(wall.z - more.y)) : what.w;
        float pl = px / clamp(ndv, 0.3, 1.0);
        float thick = 0.6 * pl + 0.0016 * more.x * (1.0 - 0.6 * more.w);
        float line = smoothstep(thick + 1.6 * pl, thick, rim) * (1.0 - 0.55 * more.w) * smoothstep(0.0, 0.3, ndv);
        if (riser) line *= smoothstep(2.0, 7.0, (more.z - more.y) / px);
        vec3 cut = ink(pit ? 0.44 + 0.14 * steps + 0.05 * what.z : 0.52 + hue * 0.3);
        // Dark glass: deep, brighter where it is sloped, and under its skin the wall behind the wall.
        float slope = smoothstep(0.96, 0.80, facing);
        col = body * (0.02 + 0.08 * k3 + 0.20 * key * key) + sky * fr * mix(1.2, 0.6, k3);
        col += ink(0.10 + 0.10 * steps + 0.05 * what.z) * (pit ? step(0.5, steps) : 0.3) * (0.06 + 0.22 * note + 0.22 * slope * (0.3 + key)) * (0.4 + 0.6 * f.y);
        col += ink(hue + 0.18 + 0.05 * gLevel) * lace * 0.45 * (1.0 - fr) * (pit ? 0.5 : 1.0);
        if (riser) col += ink(hue + 0.30) * exp(-3.0 * max(wall.z - more.y, 0.0) / max(more.z - more.y, 0.02)) * 0.30 * sqrt(large);
        // The light of a cut spills over the glass beside it.
        col += cut * exp(-rim / (0.012 * more.x + px)) * 0.16 * sqrt(large);
        // Low down, and on the side away from the lamp, it is dark.
        col *= 1.0 - clamp(uShadow, 0.0, 1.0) * 0.7 * (1.0 - smoothstep(0.0, 0.5, key)) * smoothstep(1.0, 0.0, wall.z / gTop) * flat_;
        // The kick: a charge that runs out over the wall.
        float front = run - 1.35 * (1.0 - sqrt(kick)) + 0.1;
        float hot = exp(-40.0 * front * front) * smoothstep(0.0, 0.35, kick) * pulse;
        float bold = smoothstep(6.0, 40.0, more.x * gBevel * 6.0 / px) * (0.16 + 0.95 * pow(large, 0.55)) * mix(1.0, 0.75, drop);
        col += cut * line * bold * (1.1 + 0.2 * treb + 0.5 * hat + 2.6 * hot);
        // The light at the end rakes along the walls.
        col += mix(ink(0.50), vec3(1.0, 0.90, 0.75), 0.5) * drop * (0.55 * pow(max(look.z, 0.0), 9.0) * fr + 0.25 * slope * max(look.z, 0.0));
        col += ink(0.50) * hot * 0.22;
        vec3 fog = mix(sky * 0.25 + ink(0.1 + f.x) * 0.08, ink(0.12) * 0.06 + glow * 0.9, drop);
        // Where the steps ran out it is far, or edge on: that is mist, not crumbs.
        if (used > most) col = mix(col, ink(0.12) * 0.05 + glow * 0.5, 0.92);
        col = mix(fog, col, exp(-mix(0.011, 0.0035, drop) * t * t));
    } else {
        bool lost = t < reach;
        col = sky * (lost ? 0.30 : 0.55) + (lost ? vec3(0.0) : ink(f.x + 0.15 * gLevel) * lace * 0.55);
        col = mix(col, col * 0.22 + glow, drop);
    }
    col += glow * 0.18;
    col *= neonGlow();
    fragColor = vec4(neonFinish(col / (1.0 + 0.3 * max(col.r, max(col.g, col.b))), 1.35), 1.0);
}
