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
//#include lib_petal

// Petal Bells: a garden of blue bells in the dark, on every tip of every bell a smaller one, each with a lamp in it.
//
// Family: the pseudospheres, the surfaces of constant negative curvature. Every one is a solution of the sine-Gordon
// equation, the equation of the soliton. The great bells on the stem are its breathers, and the number of petals is the
// breather's beat; the small ones are the first pseudosphere of all, whose long spire is the cord it hangs by.
//
// The great petals are veined and freckled in the throat, and pressed with the net of lines along which such a film does
// not bend. Folds of light walk along that net, meet, and pass through each other unchanged, as solitons do. On the
// small bells and on the sky lies the pattern that belongs to this geometry: the endless triangles of the modular
// group, which fit a pseudosphere without stretching. At the drop the mouth of a bell comes down over us, and inside,
// all round its wall and up into its spire, hangs the next garden, gold where this one was blue.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       flares the great bells and turns up the lamps
//   kick       a swelling that runs from the mouth of the great bells out along their spires, and a ring over the sky
//   snare      sets the small bells swinging, each generation a beat after the one it hangs on
//   mids       wring the great bells about the stem and light the solitons
//   notes      every petal and every small bell has its note and is lit through when that sounds
//   pitch      the height of the light
//   hats       the hems
//   bars       the bells rise along the stem; at the drop, the flight up the inside
//   build      every bar unfolds another petal, the youngest bells open, all of them swing wider
//   drop       into the mouth of a bell and the garden inside it
//   section    other blues, another side
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Ringing      how far bass, kick, snare and mids move the bells
//   TEXTURE  Net          plain silk .. veins, freckles, the net and its nested squares
//   FLOW     Wring        twists the great bells about their stem, left .. right
//   TONE     Dusk         turns all the hues
//   BUILD    Petals       two or three broad petals .. many narrow ones, and as many small bells
//   SPACE    Nearness     the whole stem .. in among the petals
//
// Morph opens the way inside, Formula makes every other bell richer in petals, Turbulence shakes the stem, Warp stirs the
// sky, Fractal deepens the net, Spawn adds petals, the layers size the great bells and the sky.
//
// How it is drawn: where a ray meets a great petal is found by Newton's method on the closed formula of the breather,
// from eighteen guesses to a petal; its seams are drawn as threads. The small bells are walked to by distance.
// Written from scratch.

#define BE_KEEP 6
#define BE_BELLS 2
#define BE_LOBES 9
#define BE_ROUNDS 11

// two rings of inks, each a mean and one turn of cosine and sine: the petals' and the lamps' (and the sky's)
vec3 gInkA[3];
vec3 gInkB[3];
float gTime;
float gRingAt;
float gRingK;
// one bell: how many petals (a real number), its two constants, size, how wide it is flared, where it hangs, its turn
float gN;
float gW;
float gA;
float gSize;
float gFlare;
float gHang;
float gSpin;
float gTwist;
float gReach;
int gRounds;
// one petal of it
vec2 gLobe;
// what is kept along the ray, nearest first: distance, u, s, which bell and petal
vec4 gHit[BE_KEEP];
float gCov[BE_KEEP];
// the small bells: how wide the youngest are open, how far they swing, where they are read
float gOpen;
float gSwing;
float gInside;
float gLod;       // how large a thing must be to be seen from here
float gGlow;
vec3 gFrom;
vec3 gEye;        // where we are: distance from the stem, angle round it, height
vec4 gCup;        // of the nearest: r on it, its angle, generation, seed; generation < 0 is a lamp
vec3 gCupAt;      // the point in its own measure
float gCupSize;
// the big bells once more, for hanging small ones on them: petals, height, reach of the tips, turn
vec4 gBig[BE_BELLS];
float gBigSeen[BE_BELLS];

/** The ink at t of the petals' ring (0) or the lamps' (6). */
vec3 beInk(float t, int ring) {
    float c = cos(PETAL_TAU * t), s = sin(PETAL_TAU * t);
    return max(ring == 0 ? gInkA[0] + c * gInkA[1] + s * gInkA[2] : gInkB[0] + c * gInkB[1] + s * gInkB[2], 0.0);
}

// Where the guesses and the first looks along a seam lie, on a petal that points along x: worked out once for each bell.
vec3 gGuess[18];
vec3 gSeam[9];

vec2 beSpin(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

/** One petal of the breather at (u, s): u runs along the bell, s from one side of the petal to the other. */
void beAt(vec2 w, out vec3 p, out vec3 pu, out vec3 ps) {
    float e = exp(gA * w.x);
    float ch = 0.5 * (e + 1.0 / e), sh = 0.5 * (e - 1.0 / e);
    float c = cos(w.y), s = sin(w.y);
    float v = (w.y - 1.5707963) / gW + 1.5707963;
    float cv = cos(v), sv = sin(v);
    float ww = gW * gW, aa = gA * gA;
    float d = 1.0 / (ww * ch * ch + aa * s * s);
    float du = 2.0 * ww * gA * ch * sh * d;
    float ds = 2.0 * aa * s * c * d;
    float a = 2.0 * ww / gA * ch * sh * d;
    float b = 2.0 * gW / gA * ch * d;
    float bu = 2.0 * gW * sh * d - b * du;
    vec2 q = vec2(-gW * c * cv - s * sv, -gW * c * sv + s * cv);
    vec2 qs = s * vec2(gW * cv - cv / gW, gW * sv - sv / gW);
    p = vec3(b * q, a - w.x);
    pu = vec3(bu * q, -1.0 + 2.0 * ww * (ch * ch + sh * sh) * d - a * du);
    ps = vec3(b * (qs - ds * q), -a * ds);
    // the flare, with the kick's ring running down the bell in it
    float x = (abs(w.x) - gRingAt) * 0.9;
    float g = gRingK > 0.0 ? gRingK * exp(-x * x) : 0.0;
    float f = gFlare + g;
    pu.xy = pu.xy * f - 1.8 * x * g * sign(w.x) * p.xy;
    ps.xy *= f;
    p.xy *= f;
    // turned into its place, and wrung about the stem
    float k = gTwist * p.z;                 // p.z is still in the bell's own size
    vec2 t = beSpin(gLobe, vec2(cos(k), sin(k)));
    p.xy = beSpin(p.xy, t); pu.xy = beSpin(pu.xy, t); ps.xy = beSpin(ps.xy, t);
    pu.xy += gTwist * pu.z * vec2(-p.y, p.x);
    ps.xy += gTwist * ps.z * vec2(-p.y, p.x);
    p *= gSize; pu *= gSize; ps *= gSize;
    p.z += gHang;
}

/** Only the place of it, on a petal that points along x. */
vec3 bePoint(vec2 w) {
    float e = exp(gA * w.x);
    float ch = 0.5 * (e + 1.0 / e), sh = 0.5 * (e - 1.0 / e);
    float c = cos(w.y), s = sin(w.y);
    float v = (w.y - 1.5707963) / gW + 1.5707963;
    float cv = cos(v), sv = sin(v);
    float d = 2.0 * gW * ch / (gA * (gW * gW * ch * ch + gA * gA * s * s));
    vec2 q = vec2(-gW * c * cv - s * sv, -gW * c * sv + s * cv);
    float z = gW * sh * d - w.x;
    float x = (abs(w.x) - gRingAt) * 0.9;
    q *= d * (gFlare + (gRingK > 0.0 ? gRingK * exp(-x * x) : 0.0));
    float k = gTwist * z;
    return vec3(beSpin(q, vec2(cos(k), sin(k))), z) * gSize + vec3(0.0, 0.0, gHang);
}

/** Bell l of those in sight, counted up the stem from where the eye is. Returns how much of it is there. */
float beBell(int l, float climbed, float many) {
    float id = floor(climbed) + float(l);
    float at = id - climbed - 0.2;          // -1.2 .. 0.8
    float odd = mod(id, 2.0);
    gN = many + (odd > 0.5 ? 0.0 : 2.0 * clamp(uFormula, 0.0, 1.0) + 1.0);
    gW = gN / (gN + 2.0);
    gA = sqrt(1.0 - gW * gW);
    gSize = (0.82 - 0.16 * odd) * (1.0 + 0.3 * clamp(uFrontLayer, -1.0, 1.0));
    gHang = 2.7 * at;
    gSpin = 1.1 * id + 0.12 * gTime * (1.0 - 2.0 * odd);
    gReach = 4.0 / gA;
    return smoothstep(-1.2, -0.85, at) * (1.0 - smoothstep(0.45, 0.8, at));
}

/** Petal k of that bell. The last one is only as much there as the number of petals has got past a whole. */
float bePetal(int k) {
    float a = gSpin + PETAL_TAU * float(k) / gN;
    gLobe = vec2(cos(a), sin(a));
    return smoothstep(0.0, 0.8, gN - float(k));
}

void beKeep(vec4 h, float cov) {
    // Written out place by place: a place in an array that is worked out on the way is dear to read.
#define SAME(J) (abs(gHit[J].x - h.x) < 0.02 && gHit[J].w == h.w && abs(gHit[J].y - h.y) < 0.05 && abs(gHit[J].z - h.z) < 0.05)
    if (SAME(0) || SAME(1) || SAME(2) || SAME(3) || SAME(4) || SAME(5)) return;
#define INTO(J) if (h.x < gHit[J].x) { vec4 g = gHit[J]; float c = gCov[J]; gHit[J] = h; gCov[J] = cov; h = g; cov = c; }
    INTO(0) INTO(1) INTO(2) INTO(3) INTO(4) INTO(5)
}

/** The seam where two petals meet in a cusp. It lies in a plane and is the tractrix, whatever the number of petals. */
vec3 beSeam(float u, vec2 dir) {
    float e = exp(gA * u);
    float ch = 0.5 * (e + 1.0 / e), th = (e - 1.0 / e) / (e + 1.0 / e);
    float z = 2.0 * th / gA - u;
    float x = (abs(u) - gRingAt) * 0.9;
    float k = gTwist * z;
    return vec3(beSpin(dir, vec2(cos(k), sin(k))) * 2.0 / (gA * ch) * (gFlare + gRingK * exp(-x * x)), z) * gSize + vec3(0.0, 0.0, gHang);
}

/** The seam as a lit thread: how near the ray passes it, found by halving. */
void beThread(vec2 dir, vec3 ro, vec3 rd, float px, float seen, float who) {
    float best = 1e3, at = 0.0, far = 1.0, h = 0.5 / gA;
#define LOOK(I) { vec3 o = vec3(beSpin(dir, gSeam[I].xy), gSeam[I].z) - ro; float t = dot(o, rd), d = dot(o, o) - t * t; if (d < best) { best = d; at = float(I - 4) * h; far = t; } }
    LOOK(0) LOOK(1) LOOK(2) LOOK(3) LOOK(4) LOOK(5) LOOK(6) LOOK(7) LOOK(8)
    best = sqrt(max(best, 0.0));
    if (best > 0.35 * gSize) return;
    for (int i = 9; i < 21; i++) {
        if ((i & 1) == 1) h *= 0.5;
        float u = at + ((i & 1) == 1 ? h : -h);
        vec3 o = beSeam(u, dir) - ro;
        float t = dot(o, rd);
        float d = length(o - rd * t);
        if (d < best) { best = d; at = u; far = t; }
    }
    float wide = 0.016 * gSize * (1.0 - 0.7 * smoothstep(1.0, 2.0, abs(at) * gA));
    if (far < 0.4) return;
    beKeep(vec4(far - 0.02, at, 0.0, who), seen * smoothstep(wide + 1.6 * px * far, wide, best) * smoothstep(2.0, 1.5, abs(at) * gA));
}

/** From a guess to the point where the ray goes through the petal, by Newton's steps; then it is kept in order. */
void beMeet(vec2 w, vec3 ro, vec3 rd, vec3 p1, vec3 p2, float px, float seen, float who) {
    vec3 s, sr, sa;
    vec2 f = vec2(0.0);
    float near = px * px * 0.10, scale = gSize * gFlare * (abs(w.x) > 2.0 ? 2.4 : 1.0);
    for (int i = 0; i < BE_ROUNDS; i++) {
        beAt(w, s, sr, sa);
        vec3 o = s - ro;
        f = vec2(dot(o, p1), dot(o, p2));
        if (dot(f, f) < near) break;
        // when its rounds are used up a guess may go on only if it is almost there
        if (i >= gRounds && dot(f, f) > 0.02 * scale * scale) break;
        // a guess that is not closing in will not: let it go
        if (length(f) > scale * max(2.0 - 0.52 * float(i), 0.45)) return;
        vec2 jr = vec2(dot(sr, p1), dot(sr, p2));
        vec2 ja = vec2(dot(sa, p1), dot(sa, p2));
        float g11 = dot(jr, jr), g12 = dot(jr, ja), g22 = dot(ja, ja);
        float lam = 0.003 * (g11 + g22) + 1e-6;
        g11 += lam; g22 += lam;
        vec2 b = -vec2(dot(jr, f), dot(ja, f));
        vec2 dw = vec2(g22 * b.x - g12 * b.y, g11 * b.y - g12 * b.x) / (g11 * g22 - g12 * g12);
        w += dw * min(1.0, 0.8 / (length(dw) + 1e-6));
    }
    float t = dot(s - ro, rd);
    float miss = length(f) / (px * t);
    if (t < 0.15 || miss > 2.5 || abs(w.x) > gReach || w.y < -0.02 || w.y > 3.16) return;
    beKeep(vec4(t, w, who), seen * smoothstep(2.5, 0.8, miss));
}

/** The ground is the hyperbolic plane itself: the upper half of a plane, folded by the modular group's three mirrors. */
vec3 beGround(vec2 z) {
    float n = 0.0, line = 1e3, odd = 0.0;
    for (int i = 0; i < 9; i++) {
        z.x = fract(z.x + 0.5) - 0.5;
        odd += step(z.x, 0.0);
        z.x = abs(z.x);
        float r2 = dot(z, z);
        if (r2 >= 1.0) break;
        z /= r2;
        n += 1.0;
    }
    // distances to the three mirrors, in the plane's own measure
    float y = max(z.y, 1e-4);
    line = min(z.x, 0.5 - z.x) / y;
    line = min(line, (dot(z, z) - 1.0) / y * 0.7);
    return vec3(line, n, mod(odd + n, 2.0));
}

float beHash(vec3 p) { return fract(sin(dot(p, vec3(12.71, 31.17, 7.43))) * 4375.85); }

/**
 * A small bell and all that hang on it. Each is a true pseudosphere, z = ln((1 + sqrt(1 - r r)) / r) - sqrt(1 - r r), and
 * its long spire is the cord it hangs by. From each of its five tips hangs a smaller one, that swings a beat later.
 */
float beTree(vec3 q, float size, float seed) {
    // a ball round all of it: most steps end here
    vec3 o0 = q - vec3(0.0, 0.0, 0.3);
    float ball = length(o0) - 2.25;
    if (ball > 0.35) { gGlow += size / (4.0 + 6.0 * ball * ball * (1.0 + ball)); return ball * size; }
    float best = 1e3, s = size, late = seed * 6.28;
    float swing = gSwing * sin(1.3 * gTime - late);
    q.z -= 2.3; q.xz = vec2(q.x + swing * q.z, q.z - swing * q.x); q.z += 2.3;
    for (int i = 0; i < 3; i++) {
        float rr = length(q.xy), a = rr > 1e-4 ? atan(q.y, q.x) : 0.0;
        float id = floor(a * 5.0 / PETAL_TAU + 0.5);
        // cos(5 a), from cos(a)
        float c1 = rr > 1e-4 ? q.x / rr : 1.0, c2 = c1 * c1;
        float c = 0.5 + 0.5 * c1 * (5.0 + c2 * (16.0 * c2 - 20.0));
        float hem = 0.76 + 0.26 * c * (0.5 + 0.5 * c);
        float r2 = min(rr * rr, 1.2);
        float curl = r2 * r2 * r2 * (0.06 + 0.20 * c);
        float r = clamp(rr, 0.07, 1.0), h = sqrt(1.0 - r * r);
        float f = q.z - log((1.0 + h) / r) + h - curl;
        float d = abs(f) * max(r, 0.16) * 0.9;
        if (rr > hem) {
            float hh = sqrt(max(1.0 - hem * hem, 0.0));
            d = length(vec2(rr - hem, q.z - curl - log((1.0 + hh) / hem) + hh));
        }
        if (rr < 0.10 && q.z > 1.5) d = min(d, length(vec2(rr, max(q.z - 2.35, 0.0))) - 0.03);
        // never thinner than the eye can see from here, so that a far hem does not fall to crumbs
        d -= max(0.012, 0.6 * gLod / s);
        vec3 o = q - vec3(0.0, 0.0, 0.45);
        float l2 = dot(o, o);
        float dl = sqrt(l2) - 0.12;
        gGlow += s / (0.10 + 6.0 * l2 + 8.0 * l2 * l2);
        float m = min(d, dl);
        if (m * s < best) {
            best = m * s;
            gCup = vec4(rr, a, dl < d ? -1.0 : float(i), seed);
            gCupAt = q;
            gCupSize = s;
        }
        if (i == 2) break;
        float t = id * PETAL_TAU / 5.0, ct = cos(t), st = sin(t);
        q.xy = vec2(ct * q.x + st * q.y, ct * q.y - st * q.x);
        float kid = i == 0 ? 0.42 : 0.48 * gOpen;
        if (s * kid < 9.0 * gLod || (q.z - 0.55) * s > best) break;
        q -= vec3(1.0, 0.0, 0.26);
        late += 1.1;
        float g1 = gSwing * (1.5 + float(i)) * sin((1.9 + 0.7 * float(i)) * gTime - late), g2 = 0.6 * g1 * (id * 0.4);
        q = vec3(q.x + g1 * q.z, q.y + g2 * q.z, q.z - g1 * q.x - g2 * q.y);
        q.z += 2.3 * kid;
        q /= kid;
        s *= kid;
    }
    return best;
}

/** All the small bells: on the tips of the big ones, in clusters far off in the dark, or, inside, all round the wall. */
float beMap(vec3 p) {
    float rr = length(p.xy), around = rr > 1e-4 ? atan(p.y, p.x) : 0.0;
    // the bell that is nearest: the place in its own measure, its size, its seed; and how far off anything else may be
    vec3 q;
    float size = 0.0, seed = 0.0, cap;
    if (gInside > 0.5) {
        // the inside of a bell, seen along its axis (z): six rows of bells hang inward from its wall
        float ring = floor(p.z / 2.7 + 0.5);
        float a = around * 6.0 / PETAL_TAU + 0.5 * mod(ring, 2.0) + 0.05 * gTime;
        float id = floor(a + 0.5);
        a = (a - id) * PETAL_TAU / 6.0;
        q = vec3(rr * sin(a), p.z - 2.7 * ring, rr * cos(a) - 2.09);
        size = 0.70;
        seed = beHash(vec3(mod(id, 6.0), ring, 1.0));
        cap = min(0.25 + max(min(1.35 - abs(q.y), (PETAL_TAU / 12.0 - abs(a)) * rr), 0.0), 3.7 - rr);
    } else if (rr < 4.3) {
        // on the tips of the nearer of the two big bells
        float d0 = abs(p.z - gBig[0].y + 0.4), d1 = abs(p.z - gBig[1].y + 0.4);
        int l = d0 < d1 ? 0 : 1;
        vec4 b = d0 < d1 ? gBig[0] : gBig[1];
        float k = (around - b.w) * b.x / PETAL_TAU;
        k -= b.x * floor(k / b.x);
        float id = min(floor(k + 0.5), floor(b.x - 0.3));
        float a = (k - id) * PETAL_TAU / b.x;
        size = 0.34 * (d0 < d1 ? gBigSeen[0] : gBigSeen[1]);
        q = vec3(rr * cos(a) - b.z, rr * sin(a), p.z - b.y + 2.3 * size);
        seed = 0.13 * id + 0.37 * float(l);
        cap = min(4.55 - rr, 0.3 + abs(d0 - d1) * 0.5);
        // a bell that would hang in our face draws itself in
        float dz = b.y - 2.3 * size - gEye.z;
        float gone = sqrt(max(gEye.x * gEye.x + b.z * b.z - 2.0 * gEye.x * b.z * cos(b.w + id * PETAL_TAU / b.x - gEye.y) + dz * dz, 0.0));
        float small = max(smoothstep(0.9, 2.2, gone), 0.02);
        q.z = p.z - b.y + 2.3 * size * small;
        size *= small;
    } else {
        vec3 room = vec3(5.3, 5.3, 4.7);
        vec3 cell = floor(p / room + 0.5);
        q = p - cell * room;
        vec3 e = 0.5 * room - abs(q);
        cap = 0.3 + max(min(e.x, min(e.y, e.z)), 0.0);
        if (dot(cell.xy, cell.xy) < 0.5) cap = min(cap, max(rr - 3.6, 0.3));
        else {
            seed = beHash(cell);
            size = 0.85 + 0.30 * seed;
            q -= vec3(0.9 * (beHash(cell + 3.1) - 0.5), 0.9 * (beHash(cell + 5.7) - 0.5), 0.2 - 0.6 * size);
            // these too draw themselves in when we come near
            size *= max(smoothstep(2.4, 5.0, length(p - q - gFrom)), 0.021);
        }
    }
    return size > 0.02 ? min(beTree(q / size, size, seed), cap) : cap;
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
    float into = smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = mod(SND_BAR_COUNT, 600.0) + into;
    float drop = clamp(SND_IN_DROP + neonForm(), 0.0, 1.0);
    float climb = 1.0 - exp(-0.35 * SND_CLIMB);
    float sect = SND_SECTION_GLIDE;
    gTime = clock.x + 0.5 * clock.y;

    // The drop: the mouth of a bell comes down over us, from the middle of the picture outward, and inside it hangs the
    // next garden, dyed the other way about.
    float lipAt = 1.0, mouthAt = 0.0;
    {
        float a = petalAtan(uv);
        float open_ = 2.6 * drop * drop * (3.0 - 2.0 * drop);
        mouthAt = open_ * (1.0 + 0.10 * cos(7.0 * a + 0.6 * gTime) + 0.025 * cos(21.0 * a)) - length(uv);
        gInside = drop > 0.001 && mouthAt > 0.0 ? 1.0 : 0.0;
        lipAt = drop > 0.001 ? exp(-28.0 * abs(mouthAt)) * (1.0 - smoothstep(0.9, 1.0, drop)) : 0.0;
    }

    float tone = 0.8 * (k3 - 0.5) + 0.02 * climb + 0.001 * clock.y;
    for (int i = 0; i < 3; i++) { gInkA[i] = vec3(0.0); gInkB[i] = vec3(0.0); }
    for (int i = 0; i < 12; i++) {
        float x = PETAL_TAU * float(i) / 6.0;
        float hue = tone + ((i < 6) != (gInside > 0.5) ? 0.390 - 0.03 * sect + 0.075 * sin(x) : 0.815 - 0.01 * sect + 0.04 * sin(x));
        vec3 c = 0.5 + 0.5 * cos(PETAL_TAU * (vec3(0.0, 0.34, 0.63) + hue));
        c = neonPal(mix(c, c * c * 1.3, 0.85), 0.16 * hue) / 6.0;
        if (i < 6) { gInkA[0] += c; gInkA[1] += 2.0 * cos(x) * c; gInkA[2] += 2.0 * sin(x) * c; }
        else { gInkB[0] += c; gInkB[1] += 2.0 * cos(x) * c; gInkB[2] += 2.0 * sin(x) * c; }
    }

    float lon = 0.13 * gTime + 0.7 * sect;
    float lat = mix(-0.35 + 0.30 * sin(0.29 * gTime + 0.6), 0.45, climb);
    lat = mix(lat, -0.9, drop);
    float back = mix(4.3, 4.9, climb) * exp(1.0 * (0.5 - k5));
    back = mix(back, 1.8, drop) * (1.0 - 0.2 * uCamDolly);
    vec3 at = vec3(0.0, 0.0, -0.45);
    vec3 ro = at + back * vec3(cos(lat) * cos(lon), cos(lat) * sin(lon), sin(lat));
    vec3 fw = normalize(at - ro);
    float bank = 0.35 * sin(0.23 * gTime + 0.8);
    vec3 rt = normalize(cross(fw, vec3(sin(bank) * sin(lon), -sin(bank) * cos(lon), cos(bank))));
    vec3 up = cross(rt, fw);
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float focal = uCamFocal * mix(0.65, 1.0, narrow);
    float go = 0.0;
    if (gInside > 0.5) {
        // flying up the inside of the bell, along z
        go = 1.4 * bars + 0.5 * gTime;
        ro = vec3(0.45 * sin(0.31 * gTime), 0.40 * cos(0.37 * gTime), go - 1.5 * (0.5 - k5));
        fw = normalize(vec3(0.30 * sin(0.23 * gTime + 1.0), 0.26 * sin(0.29 * gTime), 1.0));
        rt = normalize(cross(vec3(sin(bank), cos(bank), 0.0), fw));
        up = cross(fw, rt);
        focal *= 0.8;
    }
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.4 / (uResolution.y * max(focal, 0.2));
    vec3 p1 = normalize(cross(rd, abs(rd.z) < 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)));
    vec3 p2 = cross(rd, p1);

    for (int i = 0; i < BE_KEEP; i++) { gHit[i] = vec4(1e3); gCov[i] = 0.0; }
    gRingAt = 3.6 * (1.0 - sqrt(kick));
    gRingK = 0.22 * k0 * smoothstep(0.0, 0.3, kick) * smoothstep(1.0, 0.8, kick);
    gFlare = 1.0 + 0.40 * (bass - 0.5) * k0;
    gOpen = mix(0.55, 1.0, climb) + 0.10 * k0 * (bass - 0.5);
    gOpen = mix(gOpen, 1.0, drop);
    gSwing = 0.05 + 0.10 * climb + (0.10 * snare + 0.08 * bass) * k0;
    gTwist = 1.6 * (k2 - 0.5) + 0.22 * sin(0.21 * gTime) + 0.2 * (mids - 0.4) * k0 + 0.5 * neonChaos() * sin(1.3 * gTime);
    gRounds = int(clamp(uSteps / 16.0, 4.0, 6.0));
    // a petal more for every bar of the build
    float many = 3.0 + 3.0 * (k4 - 0.5) + min(SND_CLIMB, 3.5) * (1.0 - drop) + 2.0 * clamp(uSpawn, 0.0, 1.0);
    many = clamp(many, 2.6, 8.6);
    float climbed = 0.22 * bars + 0.05 * gTime;

    float most = gFlare + gRingK;
    for (int l = 0; l < BE_BELLS; l++) {
        float there = beBell(l, climbed, many);
        gBig[l] = vec4(gN, gHang, 2.0 / gA * gSize * gFlare, gSpin + 3.14159265 + 3.14159265 / gN);
        gBigSeen[l] = there;
        if (there < 0.01 || gInside > 0.5) continue;
        vec3 oc = vec3(0.0, 0.0, gHang) - ro;
        // how near the ray comes to the stem of this bell
        float wide = 3.5 * gSize * most;
        float al = dot(oc, rd);
        if (dot(oc, oc) - al * al > wide * wide) continue;
        float axis = abs(dot(oc, normalize(cross(rd, vec3(0.0, 0.0, 1.0)))));
        bool stem = axis < 0.85 * gSize * most;
        float few = clamp((gN - 3.0) / 1.5, 0.0, 1.0);
        float off = mix(1.25, 2.0, few) * gSize * most, ball = mix(2.20, 1.78, few) * gSize * (0.4 + 0.6 * most) * 1.03;
        ball += 1.1 * abs(gTwist) * off;
        for (int i = 0; i < 9; i++) gSeam[i] = beSeam((float(i) - 4.0) * 0.5 / gA, vec2(1.0, 0.0));
        for (int j = 0; j < 18; j++) {
            float a = float(j / 3) - 2.5;
            gGuess[j] = bePoint(vec2(a * (0.8 + 0.08 * abs(a)), 0.45 + 1.12 * float(j % 3)));
        }
        for (int k = 0; k < BE_LOBES; k++) {
            if (float(k) > gN - 0.4) break;
            float a = gBig[l].w + PETAL_TAU * float(k) / gN;
            beThread(vec2(cos(a), sin(a)), ro, rd, px, there, float(l * 16 + 256));
        }
        for (int k = 0; k < BE_LOBES; k++) {
            float seen = bePetal(k) * there;
            if (seen < 0.01) break;
            vec3 o = oc - vec3(gLobe * off, 0.0);
            float ol = dot(o, rd);
            if (!stem && dot(o, o) - ol * ol > ball * ball) continue;
            // A guess is worth following only where the ray comes by its part of the petal: a bit for each that is.
            int worth = 0;
#define NEAR(J, R) { vec3 g = vec3(beSpin(gLobe, gGuess[J].xy), gGuess[J].z) - ro; float t = dot(g, rd); if (dot(g, g) - t * t < R) worth |= 1 << J; }
            float tight = 0.81 * gSize * gSize * gFlare * gFlare, loose = 12.0 * tight;
            NEAR(0, loose) NEAR(1, loose) NEAR(2, loose) NEAR(3, tight) NEAR(4, tight) NEAR(5, tight)
            NEAR(6, tight) NEAR(7, tight) NEAR(8, tight) NEAR(9, tight) NEAR(10, tight) NEAR(11, tight)
            NEAR(12, tight) NEAR(13, tight) NEAR(14, tight) NEAR(15, loose) NEAR(16, loose) NEAR(17, loose)
            while (worth != 0) {
                // The number of the lowest bit that is set, read off the exponent.
                int j = (floatBitsToInt(float(worth & -worth)) >> 23) - 127;
                worth &= worth - 1;
                float a = float(j / 3) - 2.5;
                beMeet(vec2(a * (0.8 + 0.08 * abs(a)), 0.45 + 1.12 * float(j % 3)), ro, rd, p1, p2, px, seen, float(l * 16 + k));
            }
        }
    }

    gFrom = ro;
    gEye = vec3(length(ro.xy), atan(ro.y, ro.x), ro.z);
    // the small bells are walked to, and the light of their lamps in the haze is gathered on the way
    float tm = gInside > 0.5 ? 0.6 : 1.1, far = gInside > 0.5 ? 19.0 : 22.0;
    bool met = false;
    float haze = 0.0;
    int walk_ = int(clamp(uSteps * 0.6, 32.0, 60.0));
    // nothing is seen behind two whole petals
    if (gHit[1].x < 100.0 && gHit[0].w < 255.0 && gHit[1].w < 255.0 && min(gCov[0], gCov[1]) > 0.95 && gHit[0].x > 1.2) far = gHit[1].x;
    vec4 cup = vec4(0.0); vec3 cupAt = vec3(0.0), nCup = vec3(0.0); float cupSize = 1.0;
    int side_ = -1;
    for (int i = 0; i < 64; i++) {
        // once there, four more looks around give the way the surface faces
        vec3 way = side_ == 0 ? vec3(1.0, -1.0, -1.0) : side_ == 1 ? vec3(-1.0, -1.0, 1.0) : side_ == 2 ? vec3(-1.0, 1.0, -1.0) : side_ == 3 ? vec3(1.0) : vec3(0.0);
        gGlow = 0.0;
        gLod = px * tm;
        float d = beMap(ro + rd * tm + way * (0.6 * px * tm + 0.002));
        if (side_ >= 0) {
            nCup += way * d;
            side_++;
            if (side_ > 3) break;
            continue;
        }
        float st = max(d * 0.95, 0.004 + 0.4 * px * tm);
        haze += min(gGlow, 6.0) * min(st, 0.6) * exp(-0.09 * tm);
        if (d < 0.8 * px * tm) { met = true; side_ = 0; cup = gCup; cupAt = gCupAt; cupSize = gCupSize; continue; }
        tm += st;
        if (i >= walk_ || tm > far) break;
    }
    haze = haze / (1.0 + 0.12 * haze);

    float high = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 col = vec3(0.0);
    float through = 1.0;
    // far up the inside of the bell burns its own lamp
    float end_ = length(rd.xy) / max(rd.z, 0.05);
    vec3 dawn = mix(beInk(0.3, 6), beInk(0.3, 0), 0.75 * exp(-14.0 * end_ * end_)) * (0.30 + (0.5 + 0.5 * bass) * exp(-14.0 * end_ * end_)) + vec3(1.0, 0.95, 0.8) * 0.5 * exp(-160.0 * end_ * end_);
    vec3 sun = normalize(vec3(cos(lon + 1.0), sin(lon + 1.0), 0.3 + 1.2 * high));
    for (int j = 0; j < BE_KEEP; j++) {
        vec4 h = gHit[j];
        if (h.x > 100.0 || through < 0.02 || (met && h.x > tm)) break;
        if (h.w > 255.0) {
            // a seam, a lit thread
            vec3 c = mix(beInk(0.75, 0), vec3(1.0, 0.95, 0.85), 0.6) * (0.5 + 0.9 * hat) * exp(-0.06 * h.x);
            float a = gCov[j] * smoothstep(0.55, 1.15, h.x);
            col += through * a * c;
            through *= 1.0 - a;
            continue;
        }
        int l = int(h.w) / 16, k = int(h.w) % 16;
        beBell(l, climbed, many);
        bePetal(k);
        vec3 s, sr, sa;
        // on the seam itself the film has no direction, so it is read just beside it
        h.z = clamp(h.z, 0.012, 3.129);
        beAt(h.yz, s, sr, sa);
        vec3 n = normalize(cross(sr, sa));
        float side = dot(n, rd) > 0.0 ? -1.0 : 1.0;
        n *= side;
        float ndv = clamp(-dot(n, rd), 0.02, 1.0);
        float v = (h.z + 3.14159265 * float(k)) / gW;
        // the film's own net: the lines u + v and u - v, along which it does not bend. Nets in its meshes, and in theirs.
        vec2 net = vec2(h.y + v, h.y - v) * (2.0 / 3.14159265);
        vec2 dn = vec2(length(sr), length(sa) * gW);
        float fine = px * h.x * (2.0 / 3.14159265) * 1.4 / max(min(dn.x, dn.y), 0.03) / max(ndv, 0.25);
        float thread = 0.0, tile = 0.0, check = 0.0, sc = 1.0, wt = 0.7;
        for (int i = 0; i < 3; i++) {
            vec2 g = abs(fract(net * sc) - 0.5);
            float d = (0.5 - max(g.x, g.y)) / sc;
            float keep = smoothstep(0.35, 0.08, fine * sc);
            vec2 sq = clamp((0.25 - abs(fract(net * sc * 0.5) - 0.5)) / max(fine * sc, 0.02), -1.0, 1.0);
            check += sq.x * sq.y * keep * wt;
            wt *= 0.5;
            float w = (0.016 + 0.010 * float(i)) / sc;
            thread = max(thread, smoothstep(w + fine, w * 0.4, d) * smoothstep(0.5, 0.12, fine * sc) * (i == 0 ? 1.0 : 0.45 - 0.12 * float(i)));
            tile += smoothstep(0.5, 0.12, fine * sc) * (abs(g.x - g.y) - 0.17) * (1.0 - (0.25 - 0.15 * clamp(uFractal, 0.0, 1.0)) * float(i));
            sc *= 3.0;
        }
        float mouth = smoothstep(3.0, 1.6, abs(h.y) * gA);      // 1 on the bell, 0 out on its spire
        thread *= min(2.0 * k1, 1.0) * (0.3 + 0.7 * mouth);
        float lip = sin(h.z) / cosh(gA * h.y);                 // 0 on the stem, 1 in the middle of the petal
        float hue = -0.25 + 0.46 * lip + 0.04 * side + 0.05 * float(l) + 0.12 * shadeEscape(clamp(0.5 + tile, 0.0, 1.0)) + 0.12 * check * k1;
        // veins run from the stem to the hem and fork on the way; between them lie spots, thick in the throat
        float fan = 0.5 + 0.5 * cos(h.z * 14.0 + 0.8 * sin(3.0 * h.y)), fork = 0.5 + 0.5 * cos(h.z * 28.0 + 1.6 * sin(3.0 * h.y) + 2.0 * h.y);
        float vein = max(pow(fan, 14.0), 0.7 * pow(fork, 20.0) * smoothstep(0.35, 0.8, lip)) * smoothstep(0.6, 0.15, 3.0 * fine) * min(2.0 * k1, 1.0);
        vec2 sq = net * 3.0;
        vec2 sc_ = floor(sq);
        float big = beHash(vec3(mod(sc_, 60.0), 1.0));
        vec2 in_ = fract(sq) - 0.5 - 0.2 * vec2(cos(40.0 * big), sin(40.0 * big));
        in_ = vec2(in_.x + in_.y, 2.2 * (in_.x - in_.y));
        float spot = length(in_) - 0.42 * big * smoothstep(0.75, 0.25, lip) * mouth;
        spot = smoothstep(4.0 * fine + 0.05, 0.0, spot) * step(0.35, big) * smoothstep(0.5, 0.15, 3.0 * fine) * min(2.0 * k1, 1.0);
        vec3 own = beInk(hue, 0);
        float day = dot(n, sun);
        float key = smoothstep(-0.15, 1.0, day);
        float glass = max(-day, 0.0);
        float shade = 1.0;
#define OVER(M) if (j > M && gHit[M].w <= 255.0) shade *= 1.0 - 0.6 * gCov[M] * exp(-2.2 * (h.x - gHit[M].x));
        OVER(0) OVER(1) OVER(2) OVER(3) OVER(4)
        shade = mix(1.0, shade, clamp(1.6 * uShadow, 0.0, 1.0));
        vec3 lamp = vec3(0.0, 0.0, gHang) - s;
        float dl = length(lamp);
        lamp /= dl;
        float near = 1.0 / (1.0 + 1.6 * dl * dl);
        vec3 c = own * own * (0.06 + 0.85 * key * key * shade) * (0.25 + 0.75 * ndv) * (1.0 + 0.8 * tile * k1 - 0.5 * check * k1);
        c += beInk(hue - 0.12, 0) * 0.45 * glass * shade * (0.4 + 0.6 * ndv);
        // the clapper is a lamp: its light fills the bell from inside
        c *= 1.0 - 0.85 * smoothstep(0.15, 0.6, near);
        c += beInk(0.25 + 0.3 * lip + 0.2 * check, 6) * near * (0.40 + 0.9 * bass) * (0.25 + 0.75 * abs(dot(n, lamp)));
        c *= (1.0 - (0.35 + 0.5 * k1) * vein) * (1.0 - (0.5 + 0.4 * k1) * spot);
        c += beInk(hue + 0.4, 0) * vein * (0.6 * k1 - 0.05) * (key * shade + near);
        c = mix(c, mix(beInk(hue + 0.3, 0), beInk(0.8, 6), smoothstep(0.1, 0.4, near)) * (0.15 + 0.8 * key * shade + 0.6 * near), thread * (0.10 + 0.30 * k1 * k1 + 0.08 * k1));
        // solitons: folds of light that walk round the bells along the net and pass through each other
        float w1 = sin(0.5 * (h.y + v) * 2.0 - 1.1 * gTime), w2 = sin(0.5 * (h.y - v) * 2.0 + 0.8 * gTime);
        float walk = exp(-22.0 * (1.0 - w1)) + exp(-22.0 * (1.0 - w2));
        c += beInk(0.75, 6) * walk * (0.25 + 0.9 * thread) * (0.4 + 0.8 * mids);
        vec3 mid_ = normalize(sun - rd);
        float th = dot(normalize(sr), mid_);
        c += mix(own, vec3(0.9, 0.95, 1.0), 0.5) * pow(max(1.0 - th * th, 0.0), 16.0) * smoothstep(-0.1, 0.6, day) * 0.16 * shade * mouth;
        c += vec3(1.0, 0.97, 0.92) * pow(max(dot(n, mid_), 0.0), 90.0) * 0.6 * shade;
        // the petals are the notes of the scale, and the petal whose note sounds is lit through
        float note = mod(float(k) * 5.0 + 3.0 * float(l), 12.0);
        note = sndChroma(note) * live;
        c += beInk(hue + 0.12, 0) * note * note * (0.15 + 0.85 * lip) * (0.25 + 0.6 * ndv) * 0.8;
        // the cusps, where the film comes to an edge and turns back
        float cusp = min(length(sr), length(sa) * gW) / gSize;
        float edge = smoothstep(0.16 + 3.0 * px * h.x, 0.03, cusp) * mouth;
        c = mix(c, mix(beInk(0.75, 0), vec3(1.0, 0.95, 0.85), 0.6) * (0.4 + 0.5 * key + 0.9 * hat), edge);
        c += beInk(hue + 0.25, 0) * pow(1.0 - ndv, 4.0) * 0.7;
        float a = 1.0 - pow(0.07, 1.0 / ndv);
        a *= gCov[j] * smoothstep(0.55, 1.15, h.x) * smoothstep(1.0, 0.8, abs(h.y) / gReach);
        col += through * a * c;
        through *= 1.0 - a;
    }
    // the hyperbolic plane is read once: on the wall, on a small bell or on the sky. On a pseudosphere it fits without
    // stretching, (angle, 1 / r) is its upper half
    vec3 g = vec3(0.0);
    vec2 z = vec2(0.0), m = vec2(0.0), dn1 = vec2(1.0);
    float wide = 0.0, rim = 1.0;
    vec3 p = ro + rd * tm;
    bool wall = gInside > 0.5 && length(p.xy) > 3.62;
    if (met && wall) z = vec2(atan(p.y, p.x) * 6.0 / PETAL_TAU + 0.4 * p.z, 0.12 + 0.9 * abs(fract(0.09 * p.z) - 0.5));
    else if (met) z = vec2(cup.y, 1.0 / clamp(cup.x, 0.05, 1.0)) * 5.0 / PETAL_TAU;
    else {
        // each half of the sky is a whole hyperbolic plane drawn in a disc, and the horizon is its edge
        vec2 q = rd.xy / (1.0 + abs(rd.z)) * 0.98 * (1.0 - 0.3 * clamp(uBackLayer, -1.0, 1.0));
        q += (0.02 + 0.10 * neonFlow()) * sin(q.yx * 5.0 + 0.3 * gTime);
        wide = 6.0 * dot(q, q);
        q = beSpin(beSpin(q, q), q);
        m = vec2(cos(0.11 * gTime), sin(0.13 * gTime + 1.0));
        m *= (0.45 + 0.35 * drop) / max(length(m), 1.0);
        vec2 up1 = q + m;
        dn1 = vec2(1.0 + dot(m, q), m.x * q.y - m.y * q.x);
        q = vec2(dot(up1, dn1), up1.y * dn1.x - up1.x * dn1.y) / dot(dn1, dn1);
        rim = max(1.0 - dot(q, q), 1e-3);
        z = vec2(-2.0 * q.y, rim) / dot(q - vec2(1.0, 0.0), q - vec2(1.0, 0.0));
    }
    if (through > 0.02) g = beGround(z);
    if (met && through > 0.02) {
        vec3 n = normalize(nCup + 1e-9);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        vec3 c;
        if (wall) {
            // the wall, a pseudosphere too, tiled as its geometry tiles
            c = beInk(0.2 * g.y, 6) * (0.03 + 0.10 * g.z + 0.35 * smoothstep(0.05 + 0.6 * px * tm, 0.0, g.x));
        } else if (cup.z < 0.0) {
            c = mix(beInk(0.3, gInside > 0.5 ? 0 : 6), vec3(1.0, 0.95, 0.8), 0.5) * (1.0 + 0.8 * bass);
        } else {
            float rr = clamp(cup.x, 0.05, 1.0);
            bool within = cupAt.z < log((1.0 + sqrt(1.0 - rr * rr)) / rr) - sqrt(1.0 - rr * rr) + 0.2 * rr * rr * rr * rr * rr * rr * (0.3 + 0.5 + 0.5 * cos(5.0 * cup.y));
            float w = min(1.2 * px * tm / cupSize, 10.0);
            float ln = smoothstep(0.03 + w, 0.3 * w, g.x) * smoothstep(0.5, 0.1, w) * min(2.0 * k1, 1.0);
            float hue = 0.10 * g.y + 0.55 * rr + 0.12 * cup.z + 0.3 * cup.w + 0.10 * g.z * k1;
            // inside, one generation is gold and the next blue
            int dye = gInside > 0.5 && abs(cup.z - 1.0) < 0.5 ? 6 : 0;
            vec3 own = beInk(hue, dye);
            vec3 lamp = vec3(0.0, 0.0, 0.45) - cupAt;
            float l2 = dot(lamp, lamp);
            float key = max(dot(n, sun), 0.0);
            float warm = 1.0 / (0.35 + 2.2 * l2);
            own *= 1.0 - 0.7 * smoothstep(0.3, 1.6, warm);
            int lit = gInside > 0.5 ? dye : 6;
            c = own * own * (0.05 + 0.55 * key) * (0.4 + 0.6 * ndv);
            c += (within ? 0.85 : 0.40) * mix(beInk(0.3 + 0.3 * rr, lit), own, within ? 0.10 : 0.35) * warm * (0.45 + 0.7 * bass) * (0.75 + 0.5 * g.z);
            c = mix(c, beInk(hue + 0.4, dye) * (0.2 + 0.5 * key + 0.7 * warm), min(0.9 * k1, 0.9) * ln);
            float hem = 0.76 + 0.26 * (0.5 + 0.5 * cos(5.0 * cup.y)) * (0.75 + 0.25 * cos(5.0 * cup.y)) - cup.x;
            c = mix(c, mix(beInk(0.75, 0), vec3(1.0, 0.95, 0.85), 0.6) * (0.5 + 0.8 * hat), smoothstep(0.045 + 0.7 * w, 0.045 - 0.7 * w, hem) * min(1.0, 0.030 / w) * smoothstep(0.16, 0.05, w));
            // a bell of a few pixels is no more than the light in it
            c = mix(c, mix(beInk(0.3, lit), own, 0.4) * (0.35 + 0.35 * bass), smoothstep(0.05, 0.16, w));
            c += beInk(hue + 0.2, dye) * pow(1.0 - ndv, 3.0) * 0.5 * smoothstep(0.14, 0.04, w);
            float note = sndChroma(mod(floor(12.0 * cup.w) + 5.0 * cup.z, 12.0)) * live;
            c += beInk(0.4, lit) * note * note * 0.7 * warm;
        }
        c = mix(gInside > 0.5 ? dawn : beInk(0.2, 6) * 0.08, c, exp(gInside > 0.5 ? -0.020 * tm * tm : -0.055 * tm));
        col += through * c;
        through = 0.0;
    }
    col += beInk(0.3, gInside > 0.5 ? 0 : 6) * haze * 0.17 * (0.5 + 0.8 * bass) * (gInside > 0.5 ? 0.25 : 1.0);
    if (through > 0.02) {
        if (gInside > 0.5) col += through * dawn;
        else {
        wide *= 1.2 * px * (1.0 - dot(m, m)) / (rim * dot(dn1, dn1));
        float soft = smoothstep(0.45, 0.08, wide);
        float ln = smoothstep(min(0.012, 1.5 * wide) + wide, 0.3 * wide, g.x) * soft;
        float glow = exp(-7.0 * g.x) * soft;
        vec3 b = beInk(0.17 * g.y + 0.3 * g.z + 0.02 * gTime, 6);
        b = b * b * (0.03 + soft * (0.03 + 0.13 * g.z) * smoothstep(0.0, 0.4, g.x));
        b += beInk(0.3 + 0.11 * g.y, 6) * (0.07 * glow + (ln + 0.35 * (1.0 - soft)) * (0.20 + 0.4 * mids));
        b += beInk(0.6, 6) * gRingK * exp(-20.0 * (length(rd.xy) - gRingAt * 0.4) * (length(rd.xy) - gRingAt * 0.4)) * (0.2 + g.z) * 0.8;
        col += through * b * 0.7;
        }
    }
    col += mix(beInk(0.4, 6), vec3(1.0, 0.95, 0.85), 0.4) * lipAt * 1.2;
    col /= 1.0 + 0.4 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.7 * neonGlow()), 1.0);
}
