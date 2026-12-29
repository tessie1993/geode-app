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
//#include lib_loom

// Loom Basket: baskets within baskets, all plaited from two canes by the numbers of one continued fraction.
//
// Fractal family: Conway's rational tangles laid out by Euclid's squares. A tangle has four ends. Twist two of them
// about each other, take the next side and twist again: right, down, left, up. The numbers of twists are a continued
// fraction, and drawn to scale every crossing fills one square of the rectangle that has this fraction for its sides.
// So the crossings wind outward in a spiral, each larger by the same rule, and every strap runs smoothly on from square
// to square in quarter circles. A strap is a handful of canes, and where two straps cross their canes are plaited.
// The spiral covers a whole ball: one whirl where it begins and one where it never ends. A map with more zeros and
// poles has more whirls, and they are born in pairs out of the plain weave without a thread being cut.
//
// ---- audio ------------------------------------------------------------------
//
//   bars       each bar weaves one more number of the fraction
//   bass       squeezes the baskets, and they spring back
//   kick       a bulge of light runs out of every whirl along the straps
//   snare      draws the canes tight, so the gaps open
//   mids       turn the baskets against each other
//   notes      light the canes, one note to a cane
//   hats       glint along the edges of the canes
//   build      every bar another pair of whirls opens in the weave
//   drop       out through the wall: the basket seen whole, hung among larger ones
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Squeeze, TEXTURE Canes, FLOW Turning, TONE Dye, BUILD Whirls, SPACE Distance
//
// Speed runs the clocks. Morph parts the whirls, Formula sets where they open, Warp and Turbulence bend the weave, Spawn
// and Fractal split the canes, Front layer widens the straps, Back layer lights the dye behind, Detail adds baskets.
//
// Written from the geometry; no code was taken from any published shader.

#define BK_TAU 6.2831853
#define BK_INKS 16
#define BK_LEVELS 17
#define BK_BELOW 9
#define BK_SHELLS 5

vec3 gInk[BK_INKS];
vec2 gOrg[BK_LEVELS];    // where each run of squares begins, measured from the heart of the spiral
vec2 gAx[BK_LEVELS];     // the way it runs
vec4 gBox[BK_LEVELS];    // side of its squares, how many, breadth of the strap that comes from the last side, and from the one before
float gCanes;
float gBand;
float gPly;
float gTight;
float gRingAt;
float gRingOn;
vec2 gZero[3];
vec2 gPole[3];

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}
vec2 cmul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 cdiv(vec2 a, vec2 b) { return vec2(dot(a, b), a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-9); }
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** The number of the fraction woven at step k. */
float number(float k) {
    float m = mod(k, 7.0);
    return m < 0.5 ? 2.0 : (m > 3.5 && m < 4.5 ? 3.0 : 1.0);
}

/** Lays the runs of squares outward from the heart, for the steps round K, and scales them so that they grow smoothly. */
void weaveSetup(float K) {
    float first = floor(K) - float(BK_BELOW), f = K - floor(K);
    vec2 lo = vec2(-0.5), hi = vec2(0.5);
    float h1 = 1.0, h2 = 0.62, h3 = 0.38, s0 = 1.0, s1 = 1.0;
    for (int i = -9; i < BK_LEVELS; i++) {
        float k = first + float(i), a = number(k), side = mod(k, 4.0);
        vec2 ax = side < 0.5 ? vec2(1.0, 0.0) : (side < 1.5 ? vec2(0.0, -1.0) : (side < 2.5 ? vec2(-1.0, 0.0) : vec2(0.0, 1.0)));
        vec2 up = vec2(-ax.y, ax.x);
        vec2 mid = 0.5 * (lo + hi), half_ = 0.5 * (hi - lo);
        float reach = dot(half_, abs(ax)), h = 2.0 * dot(half_, abs(up));
        vec2 org = mid + ax * reach - up * 0.5 * h;
        if (i >= 0) {
            gOrg[i] = org; gAx[i] = ax;
            gBox[i] = vec4(h, a, h1, h3);
        }
        lo = min(lo, org + ax * a * h); hi = max(hi, org + ax * a * h + up * h);
        h3 = h2; h2 = h1; h1 = h;
        if (i == BK_BELOW - 1) s0 = log(h);
        if (i == BK_BELOW) s1 = log(h);
    }
    float s = exp(-mix(s0, s1, f));
    for (int i = 0; i < BK_LEVELS; i++) { gOrg[i] *= s; gBox[i].xzw *= s; }
}

struct Cane { float on; float h; vec2 slope; float hue; float across; float along; float edge; float id; float wide; float crease; };

/** One strap at a point: x across it (left of the way it runs), its breadth, u along; crossed by another at `other` of its breadth. */
void strap(inout Cane c, float x, float wide, float along, vec2 left, vec2 fwd, float other, float sgn, float foot) {
    float half_ = 0.5 * wide * gBand;
    if (abs(x) > half_ * 1.02 + foot) return;
    float n = gCanes;
    float v = (x / half_ * 0.5 + 0.5) * n;
    float id = clamp(floor(v), 0.0, n - 1.0);
    float w = 2.0 * half_ / n;
    float q = (v - id - 0.5) * 2.0;
    float fill = gTight;
    float e = (fill - abs(q)) * 0.5 * w;
    float on = smoothstep(-foot, foot, e);
    if (on < 0.01) return;
    // Over one and under the next, where the other strap is there to be crossed.
    float lift = 0.0, dl = 0.0;
    if (abs(other) < 1.25) {
        float o = (other * 0.5 + 0.5) * n;
        float win = smoothstep(1.25, 0.95, abs(other));
        float ph = 3.1415927 * (o + id + (sgn > 0.0 ? 0.5 : -0.5));
        lift = 0.55 * win * sin(ph);
        dl = 0.55 * win * cos(ph) * 3.1415927;
    }
    float r = clamp(q / fill, -1.0, 1.0);
    float bow = sqrt(max(1.0 - 0.92 * r * r, 0.0)), lean = 0.75 * r / sqrt(max(1.0 - 0.80 * r * r, 0.05));
    // A cane may be laid from three plies, wound round each other.
    float ply = fract(9.0 * along + 0.42 * r) * 2.0 - 1.0;
    bow -= gPly * 0.22 * ply * ply * 1.4;
    float h = 0.62 * bow + lift;
    float apart = abs(h - c.h);
    if (h * on + 0.001 < c.h * c.on) { c.crease = min(c.crease, mix(1.0, smoothstep(0.0, 0.28, apart), on)); return; }
    c.crease = mix(1.0, smoothstep(0.0, 0.28, apart), c.on);
    c.h = h;
    c.on = max(c.on, on);
    c.slope = left * (lean + 0.8 * gPly * ply) + fwd * 1.6 * gPly * ply - fwd * 0.55 * dl * 0.6;
    c.hue = log(wide);
    c.across = r;
    c.along = along;
    c.edge = e / w;
    c.id = id;
    c.wide = w;
}

Cane weave(vec2 p, float foot) {
    Cane c = Cane(0.0, -9.0, vec2(0.0), 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0);
    float r = max(abs(p.x), abs(p.y));
    for (int i = 0; i < BK_LEVELS; i++) {
        float H = gBox[i].x, a = gBox[i].y;
        vec2 ax = gAx[i], up = vec2(-ax.y, ax.x);
        vec2 q = p - gOrg[i];
        vec2 l = vec2(dot(q, ax), dot(q, up)) / H;
        float pad = 0.5 * gBand;
        if (l.x < -0.001 || l.x > a + pad || l.y < -pad || l.y > 1.0 + pad) continue;
        float sq = min(floor(l.x), a - 1.0);
        float u = l.x - sq;
        bool last = sq > a - 1.5;
        if (u > 1.0 && !last) continue;
        bool even = mod(sq, 2.0) < 0.5;
        float bf = gBox[i].z / H, bi = gBox[i].w / H;       // breadths at the start, in squares
        // The strap that starts this square at the top is the fresh one on even squares.
        float bt = even ? bf : bi, bb = even ? bi : bf;
        float x1, x2, s1, s2; vec2 l1, f1, l2, f2;
        if (last) {
            vec2 d1 = vec2(u, l.y), d2 = vec2(u, l.y - 1.0);
            float r1 = length(d1), r2 = length(d2);
            d1 /= max(r1, 1e-4); d2 /= max(r2, 1e-4);
            x1 = r1 - 1.0; l1 = d1; f1 = vec2(d1.y, -d1.x); s1 = atan(d1.x, max(d1.y, 0.0)) / 1.5707963;
            x2 = 1.0 - r2; l2 = -d2; f2 = vec2(-d2.y, d2.x); s2 = atan(d2.x, max(-d2.y, 0.0)) / 1.5707963;
            if (l.y < 0.0) s1 = 2.0;
            if (l.y > 1.0) s2 = 2.0;
        } else {
            float cs = cos(3.1415927 * u), sn = sin(3.1415927 * u);
            float g = sqrt(1.0 + 2.4674 * sn * sn);
            x1 = (l.y - 0.5 - 0.5 * cs) / g; f1 = vec2(1.0, -1.5708 * sn) / g; l1 = vec2(-f1.y, f1.x);
            x2 = (l.y - 0.5 + 0.5 * cs) / g; f2 = vec2(1.0, 1.5708 * sn) / g; l2 = vec2(-f2.y, f2.x);
            s1 = u; s2 = u;
        }
        float t1 = clamp((sq + s1) / a, 0.0, 1.0), t2 = clamp((sq + s2) / a, 0.0, 1.0);
        float w1 = exp(mix(log(bt), 0.0, smoothstep(0.0, 1.0, t1))), w2 = exp(mix(log(bb), 0.0, smoothstep(0.0, 1.0, t2)));
        float o1 = x2 / (0.5 * w2 * gBand), o2 = x1 / (0.5 * w1 * gBand);
        float ft = foot / H;
        l1 = l1.x * ax + l1.y * up; f1 = f1.x * ax + f1.y * up;
        l2 = l2.x * ax + l2.y * up; f2 = f2.x * ax + f2.y * up;
        Cane was = c;
        if (s1 <= 1.0) strap(c, x1, w1, s1, l1, f1, s2 <= 1.0 ? o1 : 9.0, 1.0, ft);
        if (s2 <= 1.0) strap(c, x2, w2, s2, l2, f2, s1 <= 1.0 ? o2 : 9.0, -1.0, ft);
        if (c.h != was.h) { c.hue += log(H); c.wide *= H; }
    }
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = clamp(SND_PRESENCE, 0.0, 1.0), pump = 2.0 * k0;
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * live;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.45);
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP, sect = SND_SECTION_GLIDE;

    float tone = 0.02 + 0.8 * (k3 - 0.5) + 0.20 * sect + 0.02 * bars + 0.36 * open_;
    for (int i = 0; i < BK_INKS; i++) {
        float x = float(i) / float(BK_INKS);
        float t = tone + 0.13 * sin(BK_TAU * x) + 0.45 * smoothstep(0.30, 0.45, x) * smoothstep(0.86, 0.72, x);
        vec3 c = 0.5 + 0.5 * cos(BK_TAU * (vec3(0.0, 0.30, 0.62) + t));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.8);
        gInk[i] = mix(c, pal(t), mix(0.2, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    gCanes = 5.0;
    gPly = clamp(1.5 * k1 - 0.35 + 0.6 * max(uSpawn, uFractal), 0.0, 1.0);
    gBand = (mix(0.56, 1.12, k4) + 0.10 * uFrontLayer);
    gTight = 0.98 - 0.24 * k1 - 0.20 * pump * snare;
    weaveSetup(200.0 - 0.9 * bars);

    // The map with its whirls: each pair sits on one spot until it is called.
    float spread = 0.55 * uMorph + 1.3 * k4 * k4;
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float a = 2.399 * fi + 0.7 + 0.8 * uFormula + 0.10 * mt * (0.4 + k2);
        float want = clamp(climb * held - fi * 0.9, 0.0, 1.0);
        want = max(want, open_ * (i < 2 ? 1.0 : 0.0));
        want = clamp(want + spread - 0.33 - 0.25 * fi, 0.0, 1.0);
        want = want * want * (3.0 - 2.0 * want);
        vec2 at = (0.75 + 0.25 * fi) * vec2(cos(a), sin(a));
        vec2 off = 0.62 * want * vec2(cos(a + 1.9), sin(a + 1.9));
        gZero[i] = at + off; gPole[i] = at - off;
    }

    // The eye: inside the basket, wandering; at the drop out through the wall.
    float sway = 0.42 * bars;
    vec3 in_ = vec3(0.50 * sin(sway + 0.4), 0.30 * sin(0.8 * sway + 1.0), -0.56 - 0.12 * cos(sway));
    vec3 out_ = vec3(1.5 * sin(0.5 * sway), 0.55 * sin(0.4 * sway + 1.0), -1.78);
    vec3 ro = mix(in_, out_, open_) * mix(0.72, 1.28, k5) * (1.0 - 0.2 * uCamDolly);
    vec3 at = mix(vec3(0.45 * sin(0.7 * sway + 2.0), 0.25 * cos(0.6 * sway), 0.3), vec3(0.0), open_);
    vec3 fw = normalize(at - ro);
    float roll = 0.25 * sin(0.33 * bars);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 upw = cross(fw, rt);
    float focal = uCamFocal * mix(0.62, 0.80, open_) * mix(0.8, 1.0, clamp(uSceneView.x, 0.45, 1.0));
    vec3 rd = normalize(mat3(rt, upw, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));

    gRingAt = mix(2.6, -2.6, sqrt(kick));
    gRingOn = pump * smoothstep(0.02, 0.4, kick);

    // The dye that hangs in the air behind.
    vec3 s = growBackdrop(rd, 0.3);
    vec2 g = 1.7 * s.xy / (0.6 + abs(s.z));
    g += 0.5 * sin(1.7 * g.yx + vec2(0.31, -0.23) * mt);
    g += 0.3 * sin(3.1 * g.yx + vec2(-0.4, 0.27) * bt + vec2(0.0, 1.7));
    float fl = 0.5 + 0.5 * sin(2.2 * g.x + 1.6 * g.y);
    vec3 back = ink(0.55 + 0.2 * fl) * (0.05 + 0.24 * fl * fl) * (1.0 + 0.8 * uBackLayer);
    back += ink(0.72) * smoothstep(0.80, 1.0, abs(fract(3.0 * fl + 0.2 * g.x) - 0.5) * 2.0) * 0.16;

    vec3 col = vec3(0.0);
    float through = 1.0;
    int count = uSteps < 72.0 ? 4 : BK_SHELLS;
    float sq = 0.13 * pump * (bass - 0.45);
    for (int i = 0; i < 2 * BK_SHELLS; i++) {
        int n = i < BK_SHELLS ? BK_SHELLS - 1 - i : i - BK_SHELLS;
        if (n >= count || through < 0.02) continue;
        float fn = float(n);
        float R = n == 0 ? 0.32 : (n == 1 ? 1.0 : (n == 2 ? 1.22 : (n == 3 ? 3.0 : 6.5)));
        // Each basket is squeezed along an axis of its own.
        vec3 sx = n == 1 ? vec3(1.0 + 0.5 * sq, 1.0 - sq, 1.0 + 0.5 * sq) : vec3(1.0 - 0.6 * sq, 1.0 + sq, 1.0);
        sx *= R;
        vec3 O = ro / sx, D = rd / sx;
        float A = dot(D, D), B = dot(O, D), C = dot(O, O) - 1.0;
        float disc = B * B - A * C;
        if (disc < 0.0) continue;
        float t = (-B + (i < BK_SHELLS ? -1.0 : 1.0) * sqrt(disc)) / A;
        if (t < 0.02) continue;
        vec3 d = O + D * t;
        vec3 nor = normalize(d / sx);
        float face = abs(dot(nor, rd));
        // Its own turning, against its neighbours.
        float dirn = mod(fn, 2.0) < 0.5 ? 1.0 : -1.0;
        float ta = dirn * ((0.08 + 0.20 * k2) * mt + 0.8 * fn), tb = 0.9 + 0.7 * fn + 0.10 * bars * dirn;
        mat2 m1 = rot(ta), m2 = rot(tb);
        vec3 e = d; e.xz = m1 * e.xz; e.yz = m2 * e.yz;
        vec3 q = e;
        q += (0.05 * uWarp + 0.04 * uTurbulence) * sin(4.0 * e.yzx + 0.4 * mt); q = normalize(q);
        // From the ball to the plane, and through the map.
        float dz = max(1.0 - q.z, 1e-4);
        vec2 z = q.xy / dz;
        vec2 w = z, dl = cdiv(vec2(1.0, 0.0), z);
        for (int j = 0; j < 3; j++) {
            vec2 za = z - gZero[j], zb = z - gPole[j];
            w = cdiv(cmul(w, za), zb + vec2(1e-5, 0.0));
            dl += cdiv(vec2(1.0, 0.0), za) - cdiv(vec2(1.0, 0.0), zb);
        }
        vec2 fp = cmul(w, dl);
        float grow_ = length(fp);
        float foot = px * t / R / max(face, 0.25) * 0.5 * (1.0 + dot(z, z)) * grow_;
        float rw = length(w);
        
        Cane c = weave(w, foot);
        float near_ = smoothstep(0.10, 0.45, t);
        float a = c.on * near_ * smoothstep(0.03, 0.18, face);
        float fine = smoothstep(0.55, 0.12, foot / max(c.wide, 1e-6));
        // The slope of the cane, carried from the plan back to the ball.
        vec2 sl = cdiv(cmul(c.slope, vec2(fp.x, -fp.y)), vec2(grow_ + 1e-6, 0.0));
        // d(z.x) on the ball: gradient of x / (1 - z).
        vec3 te = vec3(1.0, 0.0, q.x / dz); te = normalize(te - q * dot(te, q));
        vec3 tf = vec3(0.0, 1.0, q.y / dz); tf = normalize(tf - q * dot(tf, q));
        vec3 bump = te * sl.x + tf * sl.y;
        bump.yz = bump.yz * m2; bump.xz = bump.xz * m1;
        vec3 fc = dot(nor, rd) > 0.0 ? -nor : nor;
        vec3 N = normalize(fc + bump * 0.9 * fine);
        // The light hangs in the innermost basket, and one lamp follows the eye.
        vec3 P = ro + rd * t;
        vec3 L = normalize(-P), Lk = normalize(vec3(0.4, 0.8, -0.5));
        float heart = 1.0 / (0.35 + 0.8 * dot(P, P));
        float dl1 = n == 0 ? 0.6 : max(dot(N, L), 0.0) * heart;
        float dk = max(dot(N, Lk), 0.0);
        vec3 H1 = normalize(L - rd), H2 = normalize(Lk - rd);
        float sp = pow(max(dot(N, H1), 0.0), 40.0) * heart + 0.7 * pow(max(dot(N, H2), 0.0), 60.0);
        float fres = pow(1.0 - clamp(dot(N, -rd), 0.0, 1.0), 3.0);
        float hue = 0.04 + 0.050 * c.hue + 0.055 * c.id + 0.23 * fn + 0.12 * uEscapeColor * c.h;
        vec3 body = ink(hue);
        // Ruled along, and nicked across.
        float rule = 0.5 + 0.5 * cos(3.0 * BK_TAU * 0.5 * c.across);
        float nick = abs(fract(12.0 * c.along + 0.35 * c.across * c.across) - 0.5) * 2.0;
        float pat = mix(1.0, (0.35 + 0.65 * smoothstep(0.15, 0.4, nick)) * (0.7 + 0.3 * rule), fine * min(2.0 * k1, 1.0) * (1.0 - 0.6 * gPly));
        float shade = mix(0.75, smoothstep(-0.5, 0.9, c.h) * smoothstep(0.0, 0.16, c.edge) * (0.25 + 0.75 * c.crease), fine * (0.8 + 0.2 * uShadow));
        float who = sndChroma(mod(c.id * 5.0 + 2.0 * fn, 12.0)); who = who * who * live;
        float ring = gRingOn * exp(-3.0 * sqr(log(rw + 1e-4) * 0.8 - gRingAt));
        vec3 lit = body * pat * (0.08 + 0.9 * dl1 + 0.45 * dk) * (0.25 + 0.75 * shade);
        lit += ink(hue + 0.45) * fres * 0.30 * shade + mix(body, vec3(1.0, 0.95, 0.85), 0.6) * sp * 0.8 * fine;
        lit += body * (0.45 * who * pump + 0.9 * ring) * (0.4 + 0.6 * shade);
        lit += ink(hue + 0.10) * (0.10 + 0.7 * hat) * smoothstep(0.17, 0.05, c.edge) * fine * 0.5;
        // Farther baskets sink into the dye.
        float air = exp(-0.13 * t * t / (1.0 + t));
        lit = mix(back * 0.8, lit * (1.0 + 0.07 * t), air);
        col += through * a * lit;
        through *= 1.0 - a;
        // Light that gets out between the canes.
        if (n == 0) col += through * ink(0.08) * 0.10;
    }
    col += through * back;
    float near2 = length(cross(rd, -ro));
    col += ink(0.10) * (0.22 * exp(-7.0 * near2 * near2)) * (0.8 + 0.6 * kick * pump) * smoothstep(-0.2, 0.3, dot(rd, -normalize(ro)));

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.7;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.2), 1.0);
}
