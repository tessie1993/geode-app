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

// Truchet Neon: three islands with endlessly wrinkled neon shores, whose pieces glide over each other and change places.
//
// FRACTAL: Rauzy's, out of the numbers 1, 1, 2, 4, 7, 13, 24, where each is the sum of the three before. Lay unit cubes on
// a slanting plane whose slope is the growth of those numbers: seen along that slope their faces are a tiling by three
// lozenges, and by a rule that never misses, faces gather into larger tiles of three kinds, those into larger ones, and
// their outlines close in on a shore that is wrinkled at every size. Here it is read upward, from the lozenge under a
// point to the great tile over it (raTile), in plain sums, so that every line drawn is a true border of some size.
// THE ISLANDS: Rauzy's shape falls into three pieces, and each piece is the whole again, smaller by one, two and three
// turns of the numbers. So there are three islands of three sizes, each of three pieces, cut from the same lozenges.
// THE EXCHANGE: move each piece along its own edge of the cube and the three make the same island again in another order.
// They do so on the bar, one passing over another.
//
// ---- audio ------------------------------------------------------------------
//
//   bar        the pieces of every island rise, glide across each other and change places
//   bass       the islands rise and the light in the gaps wells up
//   kick       a ring of light runs out over sea, cliffs and shores
//   snare      the finest borders light up
//   spectrum   the tiles: lows light the great borders, highs the small ones
//   mids       brighten the streams that flow over the land
//   build      islands and pieces draw apart, and the eye goes down among the cliffs, bar by bar
//   drop       an endless shaft of gates cut to the same shores, folded by mirrors into a six-fold star
//   section    another key of colour, another side to look from
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Beat       how high the pieces leap when they trade, and how far bass and kick move all
//   TEXTURE  Wiring     only the great shores .. every border down to the lozenge
//   FLOW     Twist      islands and gates turned one way .. the other
//   TONE     Gas        turns the neon round the wheel
//   BUILD    Doors      pieces shut tight .. far apart
//   SPACE    Shaft      low islands on a near sea .. tall cliffs over a deep one
//
// Complexity (Morph) builds the terraces up, Warp and Turbulence set islands and gates swaying, Fractal lights the finest
// borders, Spawn draws the pieces apart, Front layer lifts the first island or gate, Back layer the sea or the deep gates.
//
// Written from scratch from the Arnoux-Ito dual substitution; no code was taken from any published shader.

#define RA_TAU 6.2831853
#define RA_N 8        // turns from the lozenge up to the great tile, in the gates
#define RA_MOST 12    // and in the greatest island
#define RA_WALK 72
#define RA_LAYERS 9   // at most; fewer when Detail is low

vec3 gInk[12];
int gN = RA_N;
vec2 gFine = vec2(1.4961827, 11.3463027);  // to the scale of the lozenges, for gN turns
float gStep;        // height of the terrace, 0 .. 2.24, if the borders were not read
float gLeave;       // how far along dir the lozenge ends
vec2 gCell;
vec2 gAt[RA_MOST + 1];
int gKind[RA_MOST + 1];
float gBorder[2];   // to the two nearest borders of the lozenge
int gRank[2];       // and how great a tile each of them bounds

vec3 raInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

vec2 raMul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

// The slope of the plane, the three cube edges as seen along it, and the turn-and-shrink of one size.
const vec3 RA_V = vec3(1.0, 0.83928676, 0.54368901);
const float RA_BETA = 1.83928676;
const vec2 RA_ALPHA = vec2(-0.41964338, 0.60629073);
const vec2 RA_E1 = vec2(1.0, 0.0);
const vec2 RA_E2 = vec2(-1.41964338, 0.60629073);
const vec2 RA_E3 = vec2(-0.77184451, -1.11514251);

vec2 raEdge(int i) { return i == 1 ? RA_E1 : (i == 2 ? RA_E2 : RA_E3); }

/**
 * The tiles over the point q, from the lozenge up, in gAt and gKind; the greatest is the last. If want is above 0 the
 * reading stops unless that tile is the middle piece of that kind. True if it was.
 */
bool raTile(vec2 q, int want) {
    const vec3 down = vec3(3.38297577, 1.83928676, 1.0);
    vec2 Q0 = raMul(q, gFine);
    vec2 Q = Q0;
    vec2 near[2];
    for (int j = 0; j < 3; j++) {
        if (j > 0) Q = near[j - 1];
        // Down the slope through the cubes to the first face of the plane.
        vec3 X = vec3(0.38158008 * Q.x + 0.03740117 * Q.y, -0.33622812 * Q.x + 0.39664828 * Q.y, -0.18280353 * Q.x - 0.68109306 * Q.y);
        vec3 x = floor(X);
        vec3 tn = (x + 1.0 - X) / down;
        float h = dot(x, RA_V);
        int kind = 1;
        float along = 0.0;
        for (int k = 0; k < 6; k++) {
            if (h > -1e-4) break;
            vec3 s = tn.x < tn.y && tn.x < tn.z ? vec3(1.0, 0.0, 0.0) : (tn.y < tn.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
            kind = s.x > 0.5 ? 1 : (s.y > 0.5 ? 2 : 3);
            along = dot(s, tn);
            x += s;
            h += dot(s, RA_V);
            tn += s / down;
        }
        vec2 c = x.x * RA_E1 + x.y * RA_E2 + x.z * RA_E3;
        if (j == 0) {
            vec3 at = X + along * down - x;
            vec2 st = kind == 1 ? at.yz : (kind == 2 ? at.xz : at.xy);
            vec2 a = kind == 1 ? RA_E2 : RA_E1;
            vec2 b = kind == 3 ? RA_E2 : RA_E3;
            float area = abs(a.x * b.y - a.y * b.x);
            vec2 off = min(st, 1.0 - st);
            gBorder[0] = off.x * area / length(b);
            gBorder[1] = off.y * area / length(a);
            vec2 in_ = clamp(st, 0.04, 0.96) - st;
            near[0] = Q0 + a * (st.x < 0.5 ? -st.x - 0.02 : 1.02 - st.x) + b * in_.y;
            near[1] = Q0 + b * (st.y < 0.5 ? -st.y - 0.02 : 1.02 - st.y) + a * in_.x;
            gCell = st;
            gAt[0] = c;
            gKind[0] = kind;
        }
        int rank = j > 0 && kind == gKind[0] && dot(c - gAt[0], c - gAt[0]) < 0.01 ? 0 : -1;
        for (int k = 1; k <= RA_MOST; k++) {
            if (rank >= 0 || k > gN) break;
            h *= RA_BETA;
            c = raMul(c, RA_ALPHA);
            if (kind < 3 && h > 0.999) {
                h -= 1.0;
                c.x -= 1.0;
                kind++;
            } else kind = 1;
            if (j == 0) {
                gAt[k] = c;
                gKind[k] = kind;
            } else if (kind == gKind[k] && dot(c - gAt[k], c - gAt[k]) < 0.01) rank = k;
        }
        if (j == 0) {
            if (want > 0 && (kind != want || dot(c, c) > 0.01)) return false;
        } else gRank[j - 1] = rank < 0 ? gN + 1 : rank;
    }
    return true;
}

/** The short reading, for walking along dir: is the great tile over q the middle piece want? Fills in gLeave and gStep. */
bool raStep(vec2 q, vec2 dir, int want) {
    const vec3 down = vec3(3.38297577, 1.83928676, 1.0);
    vec2 Q = raMul(q, gFine);
    vec3 X = vec3(0.38158008 * Q.x + 0.03740117 * Q.y, -0.33622812 * Q.x + 0.39664828 * Q.y, -0.18280353 * Q.x - 0.68109306 * Q.y);
    vec3 x = floor(X);
    vec3 tn = (x + 1.0 - X) / down;
    vec3 s = vec3(1.0, 0.0, 0.0);
    float h = dot(x, RA_V), along = 0.0;
    for (int k = 0; k < 6; k++) {
        if (h > -1e-4) break;
        s = tn.x < tn.y && tn.x < tn.z ? vec3(1.0, 0.0, 0.0) : (tn.y < tn.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
        along = dot(s, tn);
        x += s;
        h += dot(s, RA_V);
        tn += s / down;
    }
    vec3 at = X + along * down - x;
    vec2 st = s.x > 0.5 ? at.yz : (s.y > 0.5 ? at.xz : at.xy);
    vec2 a = s.x > 0.5 ? RA_E2 : RA_E1, b = s.z > 0.5 ? RA_E2 : RA_E3;
    vec2 D = raMul(dir, gFine);
    vec2 v = vec2(D.x * b.y - D.y * b.x, a.x * D.y - a.y * D.x) / (a.x * b.y - a.y * b.x);
    v += vec2(abs(v.x) < 1e-6 ? 1e-6 : 0.0, abs(v.y) < 1e-6 ? 1e-6 : 0.0);
    vec2 till = (step(0.0, v) - st) / v;
    till += vec2(till.x < 1e-5 ? 1.0 : 0.0, till.y < 1e-5 ? 1.0 : 0.0) / abs(v);
    gLeave = min(till.x, till.y);
    vec2 c = x.x * RA_E1 + x.y * RA_E2 + x.z * RA_E3;
    float kind = s.x + 2.0 * s.y + 3.0 * s.z;
    gStep = 0.0;
    for (int k = 1; k <= gN; k++) {
        h *= RA_BETA;
        c = vec2(c.x * RA_ALPHA.x - c.y * RA_ALPHA.y, c.x * RA_ALPHA.y + c.y * RA_ALPHA.x);
        float up = kind < 2.5 && h > 0.999 ? 1.0 : 0.0;
        h -= up;
        c.x -= up;
        kind = up * kind + 1.0;
        if (k < gN - 1) gStep = 0.62 * gStep + 0.5 * (kind - 1.0);
    }
    return abs(kind - float(want)) < 0.5 && dot(c, c) < 0.01;
}

// Middle and reach of the three pieces, and the middle of the whole.
const vec3 RA_LIE[3] = vec3[3](vec3(-0.155, 0.145, 0.99), vec3(1.060, -0.170, 0.73), vec3(0.745, 0.700, 0.56));
// The scale of the lozenges for 12, 11, 10, 9 and 8 turns.
const vec2 RA_FINE[5] = vec2[5](vec2(21.499665, -32.198379), vec2(10.499387, 26.546884), vec2(-20.501128, -4.774543), vec2(11.497924, -10.426038), vec2(1.496183, 11.346303));
const vec2 RA_HEART = vec2(0.343, 0.136);
const vec2 RA_HOME[3] = vec2[3](vec2(-0.95, -0.25), vec2(0.88, 0.58), vec2(0.52, -1.02));

/** Dim streams that flow over land and sea: x where, y how bright. */
vec2 raStream(vec2 p, float clock) {
    vec2 w = p * 1.7;
    for (int i = 0; i < 3; i++) w += 0.55 * sin(w.yx * (1.5 + 0.45 * float(i)) + vec2(0.0, 2.1) + (i == 1 ? -0.33 : 0.42) * clock);
    float e = 0.5 + 0.5 * sin(4.0 * w.x + 2.5 * w.y);
    return vec2(0.10 * (w.x + w.y), e * e * e);
}

// What raIslands() saw, for raLand() to paint.
vec3 gAtP;
vec2 gAsk, gDir;    // the point to read with its borders, and the way of the ray there
int gWho;           // 0 .. 8 a piece of an island, -1 the sea
bool gWall;
float gHit, gDot, gLozenge, gTall, gUnder, gOver, gNear;

/** The three islands, seen from above: walks to what the ray meets first. */
void raIslands(vec2 uv, float focal, float pulse, float bass, float tight, float barsIn, float into) {
    float k2 = clamp(uKnob[2], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    vec3 clock = uSoundTimeSped;
    float sect = SND_SECTION_GLIDE;
    // The eye goes round them, leaning in and out.
    float side = 0.8 * sect + 0.10 * clock.x + 0.9 * sin(RA_TAU * 43.0 / 600.0 * barsIn);
    float low = 0.46 + 0.21 * sin(RA_TAU * 89.0 / 600.0 * barsIn + 0.6) + 0.02 * tight;
    float dist = mix(2.60 + 0.40 * sin(RA_TAU * 61.0 / 600.0 * barsIn + 2.0), 1.75, tight) * (1.0 - 0.15 * uCamDolly);
    vec3 fw = -vec3(sin(low) * vec2(cos(side), sin(side)), cos(low));
    vec3 rt = vec3(-sin(side), cos(side), 0.0);
    vec3 up = cross(rt, fw);
    vec3 aim = vec3(0.35 * vec2(sin(0.23 * clock.y), cos(0.19 * clock.y)) + vec2(0.15 * uCamPos.x, 0.0), 0.05);
    vec3 ro = aim - fw * dist;
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    rd.z = min(rd.z, -0.02);
    float px = 1.3 / (uResolution.y * max(focal, 0.2));

    float even = mod(floor(barsIn + 1e-4 - into) + 0.5, 2.0) < 1.0 ? into : 1.0 - into;
    float part = mix(0.0, 0.62, k4 * (0.35 + 0.65 * k4)) + 0.22 * tight + 0.35 * clamp(uSpawn, 0.0, 1.0);
    float sea = -mix(0.35, 1.75, k5) + 0.4 * uBackLayer;
    float hill = 0.115 * (0.7 + 1.2 * neonForm());
    // Where each of the nine pieces is: a mover for the ground plane, and its height.
    vec4 turn[3];
    vec2 shift[9];
    float rise[9];
    float size[3];
    for (int i = 0; i < 3; i++) {
        float x = float(i);
        size[i] = i == 0 ? 1.0 : (i == 1 ? 0.7373527 : 0.5436890);
        float an = 2.17623 * x + (i == 1 ? -1.0 : 1.0) * (0.07 * clock.x + 2.6 * (k2 - 0.5)) + 0.25 * neonFlow() * sin(0.5 * clock.y + x);
        vec2 at = RA_HOME[i] * (1.02 + 0.45 * part) + 0.07 * vec2(sin(0.31 * clock.x + 2.0 * x), cos(0.27 * clock.x + 1.3 * x)) * (1.0 + 2.0 * neonFlow());
        turn[i] = vec4(at, cos(an), sin(an));
        float go = i == 1 ? 1.0 - even : even;
        float base = 0.16 * sin(RA_TAU * 77.0 / 600.0 * barsIn + 2.1 * x) + 0.16 * pulse * (bass - 0.4) * (1.0 - 0.25 * x) + (i == 0 ? 0.5 * uFrontLayer : 0.0) + 0.10 * tight * (x - 1.0);
        for (int m = 0; m < 3; m++) {
            vec2 edge = raEdge(m + 1);
            vec2 lie = RA_LIE[m].xy + go * edge - RA_HEART;
            shift[3 * i + m] = go * edge - RA_HEART + 0.55 * part * lie;
            rise[3 * i + m] = base + 0.20 * pulse * float(m) * size[i] * sin(3.14159 * go) + 0.05 * neonChaos() * sin(1.7 * clock.y + 2.0 * float(m) + x);
        }
    }

    // Between which two lengths of the ray each piece can be met at all.
    vec2 span[9];
    for (int c = 0; c < 9; c++) {
        int i = c / 3;
        int m = c - 3 * i;
        vec2 cs = turn[i].zw;
        vec2 l = shift[c] + RA_LIE[m].xy;
        l = ro.xy - turn[i].xy - size[i] * vec2(cs.x * l.x - cs.y * l.y, cs.y * l.x + cs.x * l.y);
        float a = dot(rd.xy, rd.xy) + 1e-6, b = dot(l, rd.xy), reach = RA_LIE[m].z * size[i];
        float e = b * b - a * (dot(l, l) - reach * reach);
        float cap = (ro.z - rise[c] - 2.24 * hill * size[i]) / -rd.z;
        span[c] = e < 0.0 ? vec2(0.0, -1.0) : vec2(max((-b - sqrt(e)) / a, cap), (-b + sqrt(e)) / a);
    }
    // On a coarse screen the lozenges stop a turn or two earlier, where they would be smaller than two dots.
    float dot_ = 2.0 * px * dist;
    int most = dot_ < 0.0258287 ? RA_MOST : (dot_ < 0.0350290 ? RA_MOST - 1 : RA_MOST - 2);
    // Each piece is walked by itself, lozenge by lozenge, no further than the nearest hit so far; then what was hit is read
    // again with its borders.
    int who = -1, g = 0;
    bool wall = false, last = false;
    float bottom = (sea - ro.z) / rd.z;
    float hit = bottom, top = 0.0, near = 9.0;
    float t = max(span[0].x, 0.05);
    vec2 q = vec2(0.0), dq = vec2(0.0);
    int walk = clamp(int(uSteps * 0.75), 40, RA_WALK);
    for (int n = min(int(uLife), 0); n <= RA_WALK; n++) {
        while (g < 9 && t >= min(span[g].y, hit)) {
            g++;
            if (g < 9) t = max(span[g].x, 0.05);
        }
        last = g > 8 || n >= walk;
        int which = last ? who : g;
        int i = max(which, 0) / 3;
        if (last) t = hit;
        vec3 at = ro + rd * t;
        if (which < 0) {
            // The sea is one more tiling, of greater lozenges.
            gN = RA_N;
            gFine = vec2(1.4961827, 11.3463027);
            q = at.xy / 2.6 + 0.02 * vec2(clock.x, clock.y);
            dq = rd.xy / 2.6;
        } else {
            gN = most - i;
            gFine = RA_FINE[RA_MOST - gN];
            vec2 cs = turn[i].zw;
            vec2 l = at.xy - turn[i].xy;
            q = vec2(cs.x * l.x + cs.y * l.y, cs.x * l.y - cs.y * l.x) / size[i] - shift[which];
            dq = vec2(cs.x * rd.x + cs.y * rd.y, cs.x * rd.y - cs.y * rd.x) / size[i];
        }
        if (last) break;
        bool in_ = raStep(q, dq, which - 3 * i + 1);
        if (in_) {
            // Terraces by the kinds of the larger tiles.
            float high = rise[g] + hill * size[i] * gStep;
            float down = (high - at.z) / rd.z;
            if (down < gLeave && t + max(down, 0.0) < hit) {
                hit = t + max(down, 0.0);
                who = g;
                top = high;
                wall = high - at.z > 0.004;
                t = 1e6;
                continue;
            }
        }
        t += gLeave + 4e-4;
    }
    vec3 p = ro + rd * hit;
    if (who < 0) {
        for (int i = 0; i < 9; i++) {
            vec4 u = turn[i / 3];
            vec2 l = p.xy - u.xy;
            vec2 at = vec2(u.z * l.x + u.w * l.y, u.z * l.y - u.w * l.x) / size[i / 3] - shift[i];
            int m = i % 3;
            near = min(near, (length(at - RA_LIE[m].xy) - 0.8 * RA_LIE[m].z) * size[i / 3]);
        }
    }
    gAtP = p; gAsk = q; gDir = dq; gWho = who; gWall = wall; gHit = hit; gNear = near;
    gDot = px * hit;
    gLozenge = who < 0 ? 2.6 * 0.087378 : (most == RA_MOST ? 0.0258287 : (most == RA_MOST - 1 ? 0.0350290 : 0.0475065));
    gUnder = max(top - p.z, 0.0);
    gOver = p.z - sea;
    gTall = (top - rise[max(who, 0)]) / (hill * 1.6);
}

/** Paints it, once raTile() has read gAsk. */
vec3 raLand(vec2 uv, float pulse, float kick, float snare, float hat, float bass, float mids, float live) {
    float k1 = clamp(uKnob[1], 0.0, 1.0);
    vec3 clock = uSoundTimeSped;
    vec3 p = gAtP;
    int who = gWho;
    // The light in the gaps.
    vec2 stream = raStream(p.xy + (who < 0 ? 0.0 : 0.4 * float(who)), clock.x);
    float key = who < 0 ? 0.10 : 0.94 + 0.09 * float(who / 3) + 0.13 * float(who - 3 * (who / 3));
    vec3 well = raInk(0.66 + 0.5 * stream.x) * (0.55 + 0.9 * bass);
    float r = length(p.xy) - 4.5 * (1.0 - kick);
    float ring = pulse * kick * exp(-7.0 * r * r);
    float fine = gDot;
    vec3 line = vec3(0.0);
    float shore = 0.0;
    for (int e = 0; e < 2; e++) {
        float rank = float(gRank[e]) - float(gN);
        float d = gBorder[e] * gLozenge;
        float w = (who < 0 ? 0.012 : 0.0085) * exp2(0.42 * rank);
        float show = rank > 0.5 ? 1.0 : smoothstep(0.0, 1.0, rank + 1.0 + 9.0 * k1 + 3.0 * uFractal) * exp2(0.42 * rank);
        show = max(show, 0.55 * snare * step(-9.5, rank));
        float lamp = sndSpectrum(clamp(0.08 - 0.07 * rank, 0.03, 0.8)) * live;
        float g = smoothstep(w + fine, max(w - fine, 0.0), d) * min(1.0, 1.4 * w / fine + 0.15) + 0.35 * exp(-d / (2.5 * w + fine));
        line = max(line, (raInk((who < 0 ? 0.70 : key + 0.55) + 0.03 * rank) + (rank > 0.5 ? 0.35 : 0.0)) * g * show * (0.35 + 1.0 * lamp));
        if (rank > 0.5) shore = max(shore, exp(-d / 0.02));
    }
    vec3 c;
    if (who < 0) {
        // Sea: dark glass over the light, brightest close to the cliffs.
        float at = exp(-2.8 * max(gNear, 0.0));
        float face = gKind[0] == 1 ? 1.0 : (gKind[0] == 2 ? 0.7 : 0.45);
        c = well * (0.03 + 0.95 * at) * face * (0.25 + 0.9 * stream.y);
        c += raInk(0.12 + stream.x) * 0.16 * face * (0.25 + stream.y * stream.y * 1.5) * (gKind[4] == 1 ? 1.0 : 0.5);
        c += line * (0.45 + 0.8 * at + 2.0 * ring);
    } else {
        vec3 own = raInk(key + 0.05 * float(gKind[gN - 3]));
        float under = gUnder;
        if (gWall) {
            // Cliffs in layers, lit from below by the gap and from above by their own shore.
            vec2 off = min(gCell, 1.0 - gCell);
            int k = gKind[0];
            vec2 a = raEdge(k == 1 ? 2 : 1), b = raEdge(k == 3 ? 2 : 3);
            vec2 along = off.x < off.y ? b : a;
            float lit = abs(dot(normalize(along), normalize(raMul(gDir, gFine))));
            float layer = 0.55 + 0.45 * sin(46.0 * under + 5.0 * stream.x);
            c = well * (0.12 + 1.25 * exp(-1.9 * gOver)) * (0.35 + 0.65 * (1.0 - lit)) * (0.4 + 0.6 * layer);
            c += own * 0.10 * layer * (1.2 - lit);
            c += raInk(key + 0.55) * exp(-26.0 * under) * (0.7 + ring);
            c += raInk(key + 0.2) * 1.4 * ring * layer;
        } else {
            vec2 dome = raMul(gAsk, gFine);
            for (int k = 0; k < 6; k++) dome = raMul(dome, RA_ALPHA);
            dome -= gAt[6];
            float sun = clamp(0.5 + 0.40 * dot(dome, vec2(0.6, 0.8)), 0.0, 1.2);
            float face = (gKind[0] == 1 ? 1.0 : (gKind[0] == 2 ? 0.72 : 0.5)) * (gKind[3] == 1 ? 1.0 : (gKind[3] == 2 ? 0.8 : 0.62));
            float tall = gTall;
            c = own * (0.05 + 0.62 * sun * sun) * face * (0.45 + 0.75 * tall);
            c += raInk(key + 0.20 + stream.x) * stream.y * (0.12 + 0.30 * mids) * (0.5 + 0.5 * face);
            c += raInk(key + 0.55) * shore * 0.35;
            c += line * (0.9 + 0.5 * hat + 1.8 * ring) + own * 0.35 * ring;
        }
    }
    vec3 haze = raInk(0.70 + 0.1 * uv.x) * (0.06 + 0.10 * bass + 0.12 * stream.y);
    return mix(haze, c, exp(-0.006 * gHit * gHit * gHit));
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float barsIn = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.45 * climb);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pulse = 2.0 * k0;

    float tone = 0.62 * (k3 - 0.5) + 0.20 + 0.21 * sect - 0.05 * climb + 0.006 * clock.y + 0.08 * SND_CHORD_HUE + 0.50 * drop - 0.33 * (1.0 - drop);
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.15 * sin(RA_TAU * x) + 0.45 * smoothstep(0.35, 0.50, x) * smoothstep(0.92, 0.76, x);
        vec3 c = 0.5 + 0.5 * cos(RA_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), t);
    }

    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.85, 0.62, drop) * mix(0.8, 1.0, narrow);
    // The drop's mirrors arrive as a ring that runs out from the middle.
    float rr = length(uv);
    float mirror = 3.2 * drop;
    if (mirror > rr) {
        float an = atan(uv.y, uv.x) + 0.10 * clock.x;
        an = abs(mod(an, RA_TAU / 6.0) - RA_TAU / 12.0) - 0.05 * clock.y;
        uv = rr * vec2(cos(an), sin(an));
    }
    bool land = mirror <= rr;
    if (land) raIslands(uv, uCamFocal * 1.05 * mix(0.8, 1.0, narrow), pulse, bass, tight, barsIn, into);
    float lean = mix(0.55, 0.10, max(drop, 0.5 * tight));
    vec2 tilt = lean * vec2(sin(RA_TAU * 71.0 / 600.0 * barsIn + 1.9 * sect), cos(RA_TAU * 53.0 / 600.0 * barsIn + 0.7 * sect + 0.1 * clock.x));
    vec3 rd = normalize(uCamBasis * vec3(uv, focal));
    rd = normalize(rd + vec3(tilt, 0.0) * 0.9);
    float px = 1.3 / (uResolution.y * max(focal, 0.2));

    float gone = 0.42 * clock.x + 0.20 * clock.y;
    float part = fract(gone);
    float first = floor(gone);
    float apart = mix(mix(0.25, 0.62, k5) * (1.0 + 0.5 * tight), mix(0.8, 1.7, k5), drop);
    float shrink = mix(0.17 + 0.20 * sin(RA_TAU * 97.0 / 600.0 * barsIn + 2.2), 0.0, smoothstep(0.0, 1.0, drop));
    float beat = mod(SND_BEAT_COUNT, 600.0) + clamp(SND_BEAT_PHASE, 0.0, 1.0);
    vec2 eye = -tilt * mix(1.0, 0.6, drop) + 0.12 * vec2(sin(0.31 * clock.y), cos(0.27 * clock.y));
    vec3 sum = vec3(0.0);
    float open = 1.0;
    float bend = 0.22 * neonFlow() + 0.20 * neonForm();
    int gates = clamp(int(uSteps * 0.1), 6, RA_LAYERS);
    for (int l = min(int(uLife), 0); l < gates; l++) {
        float far = float(l) + 1.0 - part;
        float id = first + float(l);
        float z = apart * far + 0.25;
        z *= 1.0 + 0.25 * (l < 2 ? -uFrontLayer : uBackLayer) * far / float(gates);
        vec2 p = eye + rd.xy / rd.z * z;
        float size = 1.15 * exp(-shrink * far) * (1.0 + 0.06 * pulse * (bass - 0.4)) ;
        p += bend * sin(p.yx * 2.3 + vec2(0.0, 1.7) + 0.4 * clock.x + far) + 0.08 * neonChaos() * sin(p.yx * 9.0 + 2.0 * clock.y);
        // Each gate stands turned by the one turn of the numbers, so in the pit each island is a piece of the one round it.
        float an = 2.17623 * id + (1.6 * (k2 - 0.5) + 0.07 * (mids - 0.4)) * far * 0.5 + 0.06 * clock.x;
        p = mat2(cos(an), -sin(an), sin(an), cos(an)) * p / size;
        float scale = z / size;
        // How far the three pieces have gone along their edges: 0 and 1 are shut, beyond that the gate is open.
        float turnOf = 0.5 * (beat + id);
        float ease = floor(turnOf) + smoothstep(0.1, 1.0, fract(turnOf));
        float swap = 0.5 - 0.5 * cos(RA_TAU * 0.5 * ease);
        float wide = mix(0.45, 2.35, k4) + 0.5 * tight + 1.1 * clamp(uSpawn, 0.0, 1.0);
        float go = 1.0 + wide * smoothstep(4.0, 0.3, far) + 0.45 * pulse * swap * smoothstep(0.5, 3.0, far);
        float here = smoothstep(0.03, 0.30, far) * smoothstep(float(gates), float(gates) - 1.5, far);
        if (!land && dot(p, p) > 900.0) continue;
        bool plate = false;
        int piece = 0;
        for (int m = 1; m < 5; m++) {
            int i = m < 4 ? m : 0;
            vec2 at = p - (m < 4 ? go * raEdge(m) : vec2(0.0));
            if (land) {
                at = gAsk;
                i = gWho < 0 ? 0 : gWho - 3 * (gWho / 3) + 1;
            } else if (m < 4 && dot(at, at) > 2.8) continue;
            if (raTile(at, i) || land) { plate = true; piece = i; break; }
        }
        if (land) break;
        if (!plate) continue;
        int top = gKind[RA_N];
        bool middle = dot(gAt[RA_N], gAt[RA_N]) < 0.01;
        // Solid sheet, or a window in it.
        float body = piece > 0 ? 1.0 : (middle ? 0.0 : (top == 1 ? 1.0 : 1.0 - clamp(max(top == 3 ? max(drop, uSpawn) : 0.0, 4.0 * k4 - 2.6), 0.0, 1.0)));
        vec3 line = vec3(0.0);
        float fine = px * scale;
        float unit = 0.08739;
        for (int e = 0; e < 2; e++) {
            float rank = float(gRank[e]);
            float w = 0.0030 * exp2(0.36 * rank);
            w = min(w, (1.0 + 0.45 * rank) * 1.4 * fine);
            float d = gBorder[e] * unit;
            float show = rank > float(RA_N) - 0.5 ? 1.0 : smoothstep(0.0, 1.0, rank - (7.0 - 8.0 * k1 - 3.0 * uFractal)) * mix(pow(rank / float(RA_N), 2.8), 1.0, 0.04 + 0.5 * max(k1 - 0.5, 0.0) + 0.4 * clamp(uFractal, 0.0, 1.0));
            float lamp = sndSpectrum(clamp(0.72 - 0.08 * rank, 0.03, 0.8)) * live;
            // A tube: hot in the core, its gas around it.
            float core = smoothstep(0.55 * w + fine, max(0.55 * w - fine, 0.0), d);
            float g = 0.75 * smoothstep(1.3 * w + fine, 0.4 * w, d) + 0.40 * exp(-d / (3.0 * w + fine));
            line = max(line, (raInk(0.05 * rank + 0.13 * id) * g + (0.25 + 0.05 * rank) * core * vec3(1.0, 0.93, 0.88)) * show * (0.35 + 1.05 * lamp + (rank < 3.5 ? 0.55 * snare : 0.0)) * min(1.0, w / fine + 0.15) * (middle && piece == 0 && gRank[e] <= RA_N ? 0.0 : 1.0));
        }
        // The lozenges are the faces of cubes, lit from one side; tiles of a middle size are domed.
        float face = gKind[0] == 1 ? 1.0 : (gKind[0] == 2 ? 0.55 : 0.25);
        vec2 dome = raMul(p, gFine);
        for (int k = 0; k < 4; k++) dome = raMul(dome, RA_ALPHA);
        dome -= gAt[4];
        float sun = 0.5 + 0.38 * dot(dome, vec2(0.6, 0.8));
        vec3 glass = raInk(0.13 * id + 0.40 + 0.17 * float(gKind[4]) + 0.10 * sun) * (gKind[5] == 1 ? 0.5 : 1.15) * (0.05 + 0.36 * sun * sun) * (0.65 + 0.5 * face);
        // The three pieces that travel are each of their own colour.
        if (piece > 0) glass = mix(glass, raInk(0.13 * id + 0.29 * float(piece) + 0.08 * sun) * (0.10 + 0.55 * sun * sun) * (0.6 + 0.5 * face), 0.85);
        glass *= 0.8 + 0.4 * gCell.x * gCell.y;
        // Near by, a finer drawing comes up in every lozenge.
        float in_ = min(gBorder[0], gBorder[1]) * unit;
        float etch = smoothstep(0.55, 0.85, abs(fract(in_ * 110.0 - 0.3 * clock.x) - 0.5) * 2.0) * smoothstep(0.0035, 0.0012, fine) * k1 * 2.0;
        glass = mix(glass, raInk(0.13 * id + 0.80) * (0.12 + 0.25 * sun), 0.55 * min(etch, 1.0));
        float ring = exp(-1.5 * (far - 8.0 * (1.0 - kick)) * (far - 8.0 * (1.0 - kick))) * pulse * kick;
        float deep = exp(-0.16 * far);
        vec3 c = (glass * (0.7 + ring) + line * (0.9 + 1.0 * ring)) * deep;
        float cover = mix(0.10, 1.0, body);
        if (middle && piece == 0) { c = line * deep; cover = 0.0; } else c = mix(line * deep, c, body);
        sum += open * here * c * (0.8 + 0.2 * body);
        open *= 1.0 - here * cover;
        if (open < 0.02) break;
    }
    if (land) {
        sum = raLand(uv, pulse, kick, snare, hat, bass, mids, live);
    } else {
        // At the bottom, light.
        vec2 q = rd.xy / rd.z;
        vec2 w = q * 1.5;
        for (int i = 0; i < 3; i++) w += 0.5 * sin(w.yx * (1.6 + 0.5 * float(i)) + vec2(0.0, 2.1) + (i == 1 ? -0.3 : 0.4) * clock.x);
        vec3 back = raInk(0.12 * w.x + 0.2) * (0.10 + 0.35 * pow(0.5 + 0.5 * sin(3.0 * w.x + 2.0 * w.y), 3.0));
        back += raInk(0.3) * 0.02 / (dot(q, q) + 0.03) * (0.5 + kick);
        sum += open * back;
    }
    sum += raInk(0.4) * exp(-30.0 * abs(mirror - rr)) * drop * (1.0 - drop) * 4.0;
    vec3 col = sum * 1.3;
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, rr);
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.75 * neonGlow()), 1.0);
}
