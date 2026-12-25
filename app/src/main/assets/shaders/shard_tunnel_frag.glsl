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

// Shard Tunnel: a flight down the inside of a mast of tetrahedra, whose girders are such masts, whose edges are such masts.
//
// Fractal family: the tetrahelix of Boerdijk and Coxeter. Tetrahedra stacked face to face make a screw whose turn from one
// to the next, 131.81 degrees, is no fraction of a circle: it never comes round to where it was.
//
// One step does it all (tuMap): a corner every so far along the axis, each turned on from the last; every corner is tied to
// the next three. The corners four by four are the stones, the ties are the edges, and each edge is a new axis. Three steps:
// the great mast we are in, the columns that are its edges, and the chains of small stones that are theirs. The turn is a
// plain number, so a mast wrings itself from straight three-sided tower to screw to flat ribbon, and no stone ever breaks.
// Behind it all stands a wall of the same triangles, cut in triangles, cut in triangles, wound on a spiral without end.
//
// Music: the bass wrings the columns, like springs under load; the kick runs away down them as a ring that swells and lights
// the stones; the snare splits stone from stone; the mids turn the columns on their axes; the hats glint on the edges; the
// notes sit twelve to a column, one to a stone. Verse: three great columns, wound round our way. Each bar of the build
// throws more girders across. Drop: the great mast lets go its turn, five-sided and wide, every girder a chain of open stones.
//
// Morph wrings the columns, Formula the great mast, Warp and Turbulence bend the way, Spawn throws girders across, Fractal
// cuts the wall finer, Front layer the columns' girth, Back layer the wall's light, Soft shadows the dark between the
// stones, Escape colour how far the wall's colours part.
// The knobs: 0 PULSE how hard the music wrings; 1 TEXTURE from plain stones to chains and engraving; 2 FLOW how fast the
// way winds; 3 TONE the hues, matt to mirror; 4 BUILD from three columns to the full truss; 5 SPACE how wide the mast is.
//
// Cost: one march, one call of the map, normals in the same loop. Own code.

#define TU_TAU 6.2831853
#define TU_STEPS 68
#define TU_INKS 12
#define TU_TURN 2.3038346        // 132 degrees: the turn that closes after 30

vec3 gInk[TU_INKS];
// The two masts: 0 the great one, 1 all the smaller. No arrays: the map reads them at every step, and a place in an array
// that is worked out on the way is dear to read.
mat3 gInv0, gInv1;               // to a stone's own coordinates
vec4 gHigh0, gHigh1;             // and how high it stands over its faces
vec3 gA00, gA01;
mat3 gDir0, gDir1;               // the three ties of a corner, and across them
mat3 gU0, gU1;
mat3 gV0, gV1;
vec3 gLen0, gLen1;
vec2 gStep0, gStep1;             // cosine and sine of the turn
float gRise0, gRise1;
float gTurnOf0, gTurnOf1;
float gPh0;                      // where the great mast is in its turn, and along
float gIdx0;
float gAlong;
vec3 gGirth;                     // how thick the great ties are: next, next but one, next but two
float gGap;
float gSpinAt;
float gKnot;                     // how big the stones on the great corners are
float gFine;                     // how thick the chains on the edges
float gRingAt, gRingOn;
float gSway, gSwayAt;
float gPx;
vec3 gEye;

// What the map last found.
float gKind;                     // 0 a knot, 1 a stone of a column, 2 a stone of a chain
vec4 gBary;                      // where in the stone
float gStone;                    // which one
vec4 gHue;
float gTie;                      // on which girder
vec3 gAt;

mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile, and to draw.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    // Past the last comes the first again.
    a.x += max(x - 11.0, 0.0);
    a = a * a * (3.0 - 2.0 * a); b = b * b * (3.0 - 2.0 * b); c = c * c * (3.0 - 2.0 * c);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** A mast's one stone, and its three ties, for a corner every `h` turned by `th`, at radius r. */
void cutMast(int m, float th, float r, float h) {
    vec3 a[4];
    for (int k = 0; k < 4; k++) a[k] = vec3(r * cos(th * float(k)), r * sin(th * float(k)), h * float(k));
    mat3 inv = inverse(mat3(a[1] - a[0], a[2] - a[0], a[3] - a[0]));
    mat3 t = transpose(inv);
    vec4 high = 1.0 / vec4(length(t[0] + t[1] + t[2]), length(t[0]), length(t[1]), length(t[2]));
    mat3 dir, us, vs;
    vec3 len;
    for (int k = 0; k < 3; k++) {
        vec3 d = a[k + 1] - a[0];
        float l = length(d);
        d /= l;
        vec3 mid = 0.5 * (a[k + 1] + a[0]);
        vec3 u = normalize(vec3(mid.xy, 0.0) - d * dot(d, vec3(mid.xy, 0.0)) + vec3(1e-4, 0.0, 0.0));
        dir[k] = d;
        us[k] = u;
        vs[k] = cross(d, u);
        len[k] = l;
    }
    if (m == 0) {
        gInv0 = inv; gHigh0 = high; gA00 = a[0]; gStep0 = vec2(cos(th), sin(th)); gRise0 = h; gTurnOf0 = th;
        gDir0 = dir; gU0 = us; gV0 = vs; gLen0 = len;
    } else {
        gInv1 = inv; gHigh1 = high; gA01 = a[0]; gStep1 = vec2(cos(th), sin(th)); gRise1 = h; gTurnOf1 = th;
        gDir1 = dir; gU1 = us; gV1 = vs; gLen1 = len;
    }
}

vec2 sway(float z) {
    return gSway * vec2(sin(0.23 * z + gSwayAt) + 0.35 * sin(0.61 * z - 1.3 * gSwayAt), cos(0.19 * z - 0.8 * gSwayAt) + 0.35 * sin(0.53 * z + gSwayAt));
}

float tuMap(vec3 p) {
    float near_ = length(p - gEye);
    gAt = p;
    p.xy += sway(p.z);
    float swell = gRingOn * exp(-0.35 * (p.z - gRingAt) * (p.z - gRingAt));
    vec3 q = vec3(p.xy, p.z + gAlong);
    float phase = gPh0, scale = 1.0, best = 1e3, cap = -1e3, plain = 0.0, smooth_ = 1e3;
    gKind = 0.0;
    gStone = 0.0;
    gTie = 0.0;
    for (int l = 0; l < 3; l++) {
        bool great = l == 0;
        float h = great ? gRise0 : gRise1, th = great ? gTurnOf0 : gTurnOf1;
        vec3 corner = great ? gA00 : gA01, lens = great ? gLen0 : gLen1, girths = great ? gGirth : vec3(gFine);
        vec2 step_ = great ? gStep0 : gStep1;
        mat3 dirs = great ? gDir0 : gDir1;
        float n = floor(q.z / h) - 2.0;
        float a0 = phase + th * n;
        vec2 cs = vec2(cos(a0), sin(a0));
        vec3 c = vec3(q.x * cs.x + q.y * cs.y, q.y * cs.x - q.x * cs.y, q.z - n * h);
        float body = 1e3, tie = 1e3;
        vec3 next = vec3(0.0), near3 = vec3(0.0);
        int nearE = 2;
        float which = 0.0, len = 1.0, wide = 1.0;
        vec4 bary = vec4(0.0);
        float stone = 0.0;
        for (int i = 0; i < 4; i++) {
            vec3 v = c - corner;
            if (l == 0) {
                // A cut stone on every corner of the great mast.
                vec3 k = abs(v);
                vec4 s4 = vec4((k.x + k.y + k.z) * 0.57735, 0.92 * (k.x + k.y) * 0.70711, 0.92 * (k.y + k.z) * 0.70711, 0.92 * (k.z + k.x) * 0.70711);
                float d = max(max(s4.x, s4.y), max(s4.z, s4.w)) - gKnot * (1.0 + 0.25 * swell);
                if (d < best) { best = d; gStone = n + float(i); gBary = s4 / gKnot; }
            } else {
                // The stone from this corner to the next three.
                vec3 b = gInv1 * v;
                vec4 w = vec4(1.0 - b.x - b.y - b.z, b);
                vec4 d4 = -w * gHigh1;
                float d = max(max(d4.x, d4.y), max(d4.z, d4.w));
                if (d < body) { body = d; bary = w; stone = n + float(i); }
            }
            if (l < 2) {
                // The ties of this corner, all three at once: how far along each, and how far off. Only those that pass where we are.
                vec3 s = v * dirs, over = s - clamp(s, vec3(0.0), lens);
                vec3 d3 = sqrt(max(dot(v, v) - s * s + over * over, 0.0)) - 0.60 * girths;
                if (i < 2) d3.x = 1e3;
                if (i < 1) d3.y = 1e3;
                float d = min(d3.x, min(d3.y, d3.z));
                if (d < tie) { tie = d; near3 = v; nearE = d == d3.x ? 0 : (d == d3.y ? 1 : 2); which = float(nearE) + 3.0 * mod(n + float(i) + 60.0, 30.0); }
            }
            if (l == 2 && i == 2) break;
            // On to the next corner.
            c = vec3(c.x * step_.x + c.y * step_.y, c.y * step_.x - c.x * step_.y, c.z - h);
        }
        if (l > 0) {
            float d = max((body + (l == 1 ? gGap - 0.02 * swell : 0.02)) * scale, cap);
            // A chain too fine to see is drawn smooth.
            if (l == 2) { d = mix(d, max(smooth_, cap), plain); bary = mix(bary, vec4(0.3), plain); }
            if (d < best) { best = d; gKind = float(l); gBary = bary; gStone = stone; }
        }
        if (l == 2) break;
        if (l == 0) gTie = which;
        {
            // The nearest tie once more, exactly.
            mat3 us = great ? gU0 : gU1, vs = great ? gV0 : gV1;
            vec3 pick = vec3(nearE == 0, nearE == 1, nearE == 2);
            float s = dot(near3, dirs * pick);
            len = dot(lens, pick);
            wide = dot(girths, pick);
            next = vec3(dot(near3, us * pick), dot(near3, vs * pick), s);
            float over = s - clamp(s, 0.0, len);
            tie = sqrt(dot(next.xy, next.xy) + over * over) - 0.60 * wide;
        }
        // A tie is the axis of the next mast.
        float room = tie * scale;
        cap = max(cap, (abs(next.z - 0.5 * len) - 0.5 * len) * scale);
        float seen = 0.5 * wide * scale / (gPx * near_ + 1e-4);
        if (l == 0 && room > 0.55) return min(best, min(room, 0.8 * h));
        if (l == 1 && (room > 0.12 || seen < 6.0)) {
            float d = max(room + 0.25 * wide * scale, cap);
            if (d < best) { best = d; gKind = 2.0; gBary = vec4(0.3); gStone = floor(next.z * 9.0); }
            break;
        }
        if (l == 1) { plain = smoothstep(14.0, 6.0, seen); smooth_ = room + 0.25 * wide * scale; }
        scale *= wide;
        q = next / wide;
        phase = l == 0 ? gSpinAt * (mod(which, 2.0) < 0.5 ? 1.0 : -1.0) + which : 1.7 * which;
        // Clear of the eye a column is whole; by it, it draws in.
    }
    return max(best, 0.22 - near_);
}

/** The wall: triangles cut in triangles on a spiral that has no end, by direction alone. */
vec3 wall(vec3 d, float blur) {
    d = growBackdrop(d, 0.12);
    d += 0.10 * gSway * sin(3.0 * d.yzx + vec3(0.0, 2.0, 4.0) + gSwayAt);
    float r = length(d.xy) + 1e-4;
    float lr = log(r / (1.02 * length(d) + d.z));
    float th = atan(d.y, d.x) / TU_TAU;
    // The lattice goes seven times round, sheared along its rows as the mast is.
    vec2 g = vec2(7.0 * th + 1.30 * lr - 0.13 * gSpinAt, 7.0 / TU_TAU * 1.1547 * lr - 0.10 * gIdx0);
    g.x -= 0.5 * g.y;
    g.y = g.y;
    float part = 1.0, hue = 0.0, line = 0.0, light = 0.0, up = 1.0;
    vec2 f = fract(g), id = floor(g);
    if (f.x + f.y > 1.0) { f = 1.0 - f; up = -1.0; id += 0.5; }
    vec3 b = vec3(f, 1.0 - f.x - f.y);
    float seed = fract(sin(dot(vec2(mod(id.x + 0.5 * 0.0, 7.0), mod(id.y, 16.0)), vec2(12.9898, 78.233))) * 437.585);
    hue = seed;
    float w = blur;
    for (int i = 0; i < 4; i++) {
        float e = min(b.x, min(b.y, b.z));
        float on = i == 0 ? 1.0 : clamp(1.0 + 4.0 * uKnob[1] + 2.0 * uFractal - float(i), 0.0, 1.0);
        line += on * part * (1.0 - smoothstep(0.0, 0.022 + w, e)) * smoothstep(0.7, 0.15, w);
        light += on * part * cos(TU_TAU * (seed * 1.7 + 0.2 * float(i)) + 0.9 * gSwayAt + 3.0 * b.x);
        // Into the triangle's own four.
        vec3 t = 2.0 * b;
        vec3 big = step(vec3(1.0), t);
        float mid = 1.0 - max(big.x, max(big.y, big.z));
        b = mix(t - big, 1.0 - t, mid);
        seed = fract(seed * 3.7 + dot(big, vec3(0.17, 0.39, 0.71)) + 0.05);
        part *= 0.66;
        w *= 2.0;
    }
    float ring = gRingOn * exp(-3.0 * (lr + 3.2 - 0.30 * gRingAt) * (lr + 3.2 - 0.30 * gRingAt));
    float v = 0.5 + 0.28 * light;
    vec3 col = ink(gHue.z + 0.03 * lr + (0.10 + 0.16 * uEscapeColor) * (hue - 0.5)) * (0.04 + 0.62 * v * v * v);
    col += ink(gHue.z + 0.08 + 0.04 * lr + 0.12 * v) * line * (0.16 + 0.35 * v + 0.9 * ring);
    // Where the way leads there is light.
    float ahead = exp(-1.3 * max(lr + 2.6, 0.0));
    col = mix(col, ink(gHue.w + 0.1 * v) * (0.55 + 0.6 * v), 0.75 * smoothstep(0.35, 1.0, ahead));
    return col * (1.0 + 0.8 * uBackLayer) * (1.0 - 0.45 * SND_IN_DROP);
}

/** A triangle's own four, and theirs: how near a cut, and in y how many middles it lies in. */
vec2 engrave(vec3 g, float w, float many, float wide) {
    float amp = 0.6;
    vec2 cut = vec2(0.0);
    for (int i = 0; i < 4; i++) {
        float on = clamp(many - float(i), 0.0, 1.0);
        vec3 t = 2.0 * g;
        vec3 big = step(vec3(1.0), t);
        float mid = 1.0 - max(big.x, max(big.y, big.z));
        g = mix(t - big, 1.0 - t, mid);
        w *= 2.0;
        wide *= 1.5;
        cut += on * amp * vec2((1.0 - smoothstep(0.4 * wide, wide + 1.5 * w, min(g.x, min(g.y, g.z)))) * smoothstep(0.6, 0.15, w), mid);
        amp *= 0.68;
    }
    return cut;
}

/** The gates: across the way at every great corner stands a pane, turned on from the last as the mast is, open in its middle. */
vec3 gates(vec3 col, vec3 ro, vec3 rd, float far, float on, float hat, float here) {
    float n0 = floor(gAlong / gRise0);
    for (int i = 7; i >= 0; i--) {
        float n = n0 + float(i);
        float z = n * gRise0 - gAlong;
        float t = (z - ro.z) / max(rd.z, 0.05);
        if (t < 0.3 || t > far) continue;
        vec3 p = ro + rd * t;
        p.xy += sway(p.z);
        float a = gPh0 + gTurnOf0 * n;
        vec2 q = vec2(p.x * cos(a) + p.y * sin(a), p.y * cos(a) - p.x * sin(a)) / (1.04 * length(gA00.xy));
        vec3 f = (1.0 + 2.0 * vec3(q.x, dot(q, vec2(-0.5, 0.8660254)), dot(q, vec2(-0.5, -0.8660254)))) / 3.0;
        float lo = min(f.x, min(f.y, f.z));
        if (lo < 0.0) continue;
        float hi = max(f.x, max(f.y, f.z));
        float w = gPx * t / gRise0 * 0.6;
        if (hi < 0.40 - 2.0 * w) continue;
        float ring = gRingOn * exp(-0.10 * (z - gRingAt) * (z - gRingAt));
        float id = mod(n + floor(gIdx0), 30.0);
        float note = sndChroma(mod(id * 7.0, 12.0));
        float near_ = smoothstep(0.5, 3.0, t) * smoothstep(gRise0 * 7.5, gRise0 * 4.0, z) * on;
        // The middle is open; the three corners are glass, cut and cut again.
        float open_ = 0.44 + 0.05 * ring;
        float pane = smoothstep(open_, open_ + 0.01 + w, hi);
        vec2 cut = engrave(f, w, 0.5 + 4.0 * uKnob[1], 0.010);
        float rim = max(1.0 - smoothstep(0.003, 0.010 + 2.0 * w, lo), 1.0 - smoothstep(0.003, 0.008 + 2.0 * w, abs(hi - open_)));
        float sheen = 0.5 + 0.5 * cos(7.0 * f.x - 4.0 * f.y + 2.1 * id + 1.5 * gSwayAt + 9.0 * cut.y);
        vec3 c1 = ink(gHue.y + 0.05 * mod(id, 4.0) + 0.16 * cut.y), c2 = ink(gHue.w + 0.05 * mod(id, 3.0));
        col = mix(col, col * c1 * 0.7 + c1 * (0.05 + 0.60 * sheen * sheen * sheen * (0.4 + cut.y)), 0.90 * pane * near_);
        col += c2 * (0.65 * cut.x * pane + 1.4 * rim) * near_ * (0.40 + 0.6 * hat + 1.1 * ring + 0.7 * note * note * here);
    }
    return col;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float here = clamp(SND_PRESENCE, 0.0, 1.0);
    float push = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * here;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * here;
    float hat = clamp(max(neonSparkle(), 0.5 * sndLevel(SND_TREBLE_ATT) - 0.1), 0.0, 1.0) * here;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * here;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * here;
    vec3 clock = uSoundTimeSped;
    float swing = mod(SND_BAR_COUNT, 512.0) + smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;

    for (int i = 0; i < TU_INKS; i++) {
        float t = float(i) / float(TU_INKS);
        vec3 c = 0.5 + 0.5 * cos(TU_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.7), t);
    }
    // Four hues: the chains, the stones, the wall, and the light at the end.
    float tone = 0.9 * (k3 - 0.5) + 0.21 * SND_SECTION_GLIDE + 0.012 * clock.y + 0.05 * SND_CHORD_HUE;
    gHue = tone + vec4(0.40, 0.80, 0.18, 0.95) + drop * vec4(0.45, 0.62, -0.06, 0.55) + 0.045 * climb * (1.0 - drop) * vec4(1.0, 1.4, -1.0, 1.0);

    // The two masts and their turns. The great one lets go on the drop; the columns are wrung by the bass.
    float turn0 = TU_TURN + 0.10 * sin(0.7854 * swing) + 0.209 * drop * (1.0 + 0.1 * sin(0.7854 * swing)) - 0.25 * uFormula;
    float wring = 0.16 * sin(0.5236 * swing + 1.0) + 0.10 * push * (bass - 0.6) - 0.20 * smoothstep(0.0, 2.0, climb) * (1.0 - drop) + 0.12 * drop + 0.42 * uMorph;
    float wide = mix(6.4, 11.5, k5) * (1.0 + 0.45 * drop);
    cutMast(0, turn0, 0.5196 * wide, 0.3162 * wide);
    cutMast(1, TU_TURN + wring, 0.5196, 0.3162);
    float way = (0.55 * clock.x + 0.35 * clock.y) * mix(0.75, 1.25, step(2.0, k2)) + 0.9 * swing;
    way /= 3.4;
    float whole = floor(way);
    gIdx0 = way;
    gAlong = (way - whole) * gRise0;
    gPh0 = TU_TURN * mod(whole, 30.0) - (way - whole) * (turn0 - TU_TURN) + 0.15 * clock.y * (0.2 + 0.8 * k2);
    float truss = 2.0 * k4 - 1.0;
    float girth = 1.45 * (1.0 + 0.35 * uFrontLayer) * sqrt(wide / 9.0) * (1.0 + 0.1 * drop);
    gKnot = 0.72 * girth;
    float two = clamp(0.10 + 0.55 * climb + drop + truss + 0.8 * uSpawn, 0.02, 1.0);
    float one = clamp(-0.45 + 0.45 * climb + drop + truss + 0.8 * uSpawn, 0.02, 1.0);
    gGirth = girth * vec3(mix(0.62, 0.95, drop) * one, mix(0.75, 0.95, drop) * two, 1.0);
    gGap = 0.030 + 0.05 * push * snare + 0.02 * drop;
    gFine = 0.17 * smoothstep(-0.1, 0.5, k1);
    gSpinAt = 0.35 * clock.y + 0.25 * k0 * mids;
    gSwayAt = 0.4 * clock.y;
    gSway = 0.15 + 0.5 * k2 * (1.0 - 0.6 * drop) + 0.8 * clamp(uWarp, 0.0, 1.0) + 0.5 * neonChaos();
    gRingAt = 24.0 * (1.0 - sqrt(kick));
    gRingOn = push * smoothstep(0.03, 0.35, kick);

    // The eye keeps near the axis and looks about; it banks as the mast winds.
    vec3 ro = vec3(-sway(0.0), 0.0);
    float off = 0.10 * wide * (1.0 - 0.5 * drop);
    ro.xy += off * (1.0 - 0.6 * drop) * vec2(cos(0.7854 * swing), sin(0.5236 * swing + 1.0)) + 0.12 * clamp(uCamPos.xy, -1.5, 1.5);
    vec3 fw = normalize(vec3(0.34 * (1.0 - 0.7 * drop) * sin(0.5236 * swing + 0.4) - (sway(1.0) - sway(0.0)).x, 0.26 * (1.0 - 0.7 * drop) * cos(0.7854 * swing) - (sway(1.0) - sway(0.0)).y, 1.0));
    float bank = 0.6 * sin(0.3927 * swing) + 0.5 * drop;
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.62, 0.50, drop) * exp2(0.7 - 1.4 * k5) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    gEye = ro;
    gPx = 2.0 / (uResolution.y * max(focal, 0.2));

    float reach = 34.0;
    int most = int(clamp(uSteps * 0.9, 40.0, float(TU_STEPS)));
    float t = 0.25;
    float used = 0.0, glow = 0.0;
    int tap = -1;
    vec3 n = vec3(0.0), p = ro;
    vec4 bary = vec4(0.0);
    float kind = 0.0, stone = 0.0, tie = 0.0, eps = 0.001;
    for (int i = 0; i < TU_STEPS + 4; i++) {
        vec3 o = tap < 0 ? vec3(0.0) : (tap == 0 ? vec3(1.0, -1.0, -1.0) : (tap == 1 ? vec3(-1.0, -1.0, 1.0) : (tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0))));
        float d = tuMap((tap < 0 ? ro + rd * t : p) + o * eps);
        if (tap >= 0) {
            n += o * d;
            if (++tap > 3) break;
            continue;
        }
        if (d < gPx * t * 0.9 + 0.0008) {
            p = ro + rd * t;
            bary = gBary; kind = gKind; stone = gStone; tie = gTie;
            eps = 0.6 * gPx * t + 0.0008;
            tap = 0;
            continue;
        }
        used += 1.0;
        t += d * 0.92;
        if (t > reach || i >= most) break;
    }

    // One look at the wall: straight on, or as the stone gives it back.
    bool hit = tap > 0;
    vec3 look = rd;
    if (hit) {
        n = unitOr(n, -rd);
        look = normalize(mix(reflect(rd, n), refract(rd, n, 0.75), 0.35));
    }
    vec3 back = wall(look, hit ? 0.10 : 0.02);
    vec3 col = back;
    if (hit) {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float ring = gRingOn * exp(-0.35 * (p.z - gRingAt) * (p.z - gRingAt));
        float hue = kind > 1.5 ? gHue.x + 0.05 * mod(tie, 3.0) + 0.02 * mod(stone, 4.0) : (kind > 0.5 ? gHue.y + 0.045 * mod(stone, 5.0) + 0.02 * mod(tie, 3.0) : gHue.z + 0.1 * mod(stone, 2.0));
        vec3 base = ink(hue);
        float note = kind < 1.5 ? sndChroma(mod(stone * 7.0, 12.0)) : 0.0;
        note *= note * here;
        vec3 L = normalize(up * 0.8 + rt * 0.5 - fw * 0.4);
        float dif = 0.5 + 0.5 * dot(n, L);
        // How near an edge of its facet.
        vec4 b = bary;
        float lo = min(min(b.x, b.y), min(b.z, b.w));
        vec3 f = lo == b.x ? b.yzw : (lo == b.y ? b.xzw : (lo == b.z ? b.xyw : b.xyz));
        f /= max(f.x + f.y + f.z, 1e-3);
        float w = gPx * t / (kind < 1.5 ? girth : girth * gFine);
        float rim = min(f.x, min(f.y, f.z));
        float line = 1.0 - smoothstep(0.02, 0.05 + 2.0 * w, rim);
        // The facet is engraved with its own four, and theirs.
        if (kind < 0.5) {
            float a = max(max(b.x, b.y), max(b.z, b.w));
            vec4 c = b - 10.0 * vec4(equal(b, vec4(a)));
            rim = a - max(max(c.x, c.y), max(c.z, c.w));
            line = 1.0 - smoothstep(0.01, 0.04 + 2.0 * w, rim);
            f = vec3(0.5 + 0.5 * (b.x - b.y), 0.5 - 0.5 * (b.x - b.y) - rim, rim);
            f = clamp(f, 0.0, 1.0);
        }
        vec2 en = engrave(f, w, 0.5 + 3.0 * k1, 0.04);
        float cut = (en.x - 0.35 * en.y) * smoothstep(0.1, 0.6, k1) * (kind > 1.5 ? 0.0 : 1.0);
        float fr = 0.08 + 0.92 * pow(1.0 - ndv, 4.0);
        float deep = mix(1.0, smoothstep(0.0, 0.30, rim), 0.35);
        col = base * (0.10 + 0.75 * dif * dif) * (0.75 + 0.45 * cut) * deep;
        col += back * (kind < 0.5 ? base * 2.0 : vec3(1.0)) * (0.5 + 1.8 * fr) * mix(0.5, 1.5, k3);
        col += ink(hue + 0.12) * (0.9 * note + 0.8 * ring) * (0.35 + 0.65 * ndv);
        float sp = pow(max(dot(reflect(rd, n), L), 0.0), 30.0);
        col += vec3(1.0, 0.95, 0.88) * sp * (0.6 + 0.9 * hat);
        col += mix(ink(hue + (kind > 1.5 ? 0.04 : 0.12)), vec3(1.0), 0.25) * line * (0.45 + 0.8 * hat + 0.8 * ring) * smoothstep(0.35, 0.08, gPx * t / (kind < 1.5 ? girth : girth * gFine));
        col *= mix(1.0, exp(-0.022 * used), clamp(1.4 * uShadow, 0.0, 1.0));
        float fog = exp(-0.0035 * t * t);
        col = mix(ink(gHue.z + 0.01 * t) * 0.16 + 0.4 * back, col, fog);
    }
    float gate = max(drop, 0.55 * smoothstep(1.6, 3.0, climb));
    if (gate > 0.01) col = gates(col, ro, rd, hit ? t : 1e3, gate, hat, here);
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    fragColor = vec4(neonFinish(col, 1.25), 1.0);
}
