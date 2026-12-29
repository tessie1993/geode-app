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
#define GLASS_ENVS (GLASS_ENV_BIT_FRACTAL)
//#include lib_glass

// Glass Cubes: the tesseract and its shadows, in a city cut from four dimensions.
//
// Family: the four-dimensional cube, and the honeycomb of such cubes sliced by our own three.
//
// THE HERO is a tesseract's shadow: a cube in a cube, corner joined to corner by glass bars, its twenty-four faces
// panes. It turns through the fourth dimension, so the inner cube comes out through a side and swallows the outer.
// In the inner cube hangs the next one, and in that the next: each shadow is the first shadow of a smaller.
// THE CITY is space filled with four-dimensional cubes, of which we see the slice. Straight on, the slice is cubes;
// lean it, and the same blocks are prisms, then octahedra and wedges. As the slice moves on, blocks are born as a
// point, grow, change their number of sides and close again. A ray crosses the walls of that honeycomb one by one and
// exactly (cbCity), no march. The windows in the blocks halve and halve again.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       turns the hero inside out, and carries the slice on
//   kick       a shell of light runs out from the hero through block after block
//   snare      the slice slips sideways: half the city changes its shape
//   notes      each block has its note, and its windows light when it sounds
//   mids       stir the liquid behind and in the panes
//   treble     the finest windows; hats run along the bars
//   pitch      the height the light comes from
//   build      a bar leans the slice one step further, cubes to prisms to octahedra, and the city closes in
//   drop       the hero opens round us, and we fly through the honeycomb between its panes
//   section    another street plan, other hues
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Shockwave     how the beat lights the blocks and swells the hero
//   TEXTURE  Windows       bare sheets of glass .. windows in windows in windows
//   FLOW     Turning       how far the fourth dimension carries the hero, and how the liquid swirls
//   TONE     Night to day  black glass with bright bars .. glowing coloured blocks; turns the hues
//   BUILD    Lean          the slice: a city of cubes .. one of octahedra and wedges
//   SPACE    City          far walls round a wide hollow .. blocks close on every side
//
// Speed runs the clocks. Complexity (Morph) leans the slice, Warp bends the hero's bars, Turbulence jostles the
// blocks, Intensity the light. Spawn fills in more blocks, Fractal one more halving, Front layer the hero's size, Back
// layer the size of the blocks; Detail (steps) how many walls a look goes through.
//
// Written from scratch; no code was taken from any published shader.

#define CB_INKS 12
#define CB_WALLS 30

vec3 gInk[CB_INKS];
vec3 gA[4];        // the honeycomb's four directions as we see them
vec4 gAt;          // where our slice stands in it
mat4 gLeanX;       // lengths across a wall: [wall][other]
float gBlock;      // a block's size
float gHollow;     // how far off the city keeps
float gFill;
float gLines;      // the honeycomb itself
float gHalve;
float gSwim;
float gStir;
float gDay;
float gWave;
float gWaveOn;
float gHat;
float gTreble;
float gFar;
float gFly;
float gMelt;
vec3 gKey;
vec3 gV[16];       // the hero's corners

vec3 cbInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The city's hues and the hero's, across the wheel from them. */
vec3 cbCool(float x) { return cbInk(0.40 * abs(fract(x) * 2.0 - 1.0)); }
vec3 cbWarm(float x) { return cbInk(0.48 + 0.30 * abs(fract(x) * 2.0 - 1.0)); }

/** The liquid: x a height, yz where the warp led. */
vec3 cbSwim(vec3 p) {
    vec3 w = p;
    w += gStir * sin(w.yzx * 1.7 + vec3(0.0, 2.0, 4.0) + gSwim);
    w += gStir * sin(w.zxy * 2.3 + vec3(1.0, 3.0, 5.0) - 0.7 * gSwim);
    w += 0.6 * gStir * sin(w.yzx * 3.9 + 0.5 * gSwim);
    return w;
}

/** Behind everything: marbled bands with a thread of light at each border, and two lights. */
vec3 cbBack(vec3 d) {
    vec3 w = cbSwim(d * 1.6);
    float v = 1.5 * (w.x + 0.8 * w.y - 0.6 * w.z) + 0.2 * gSwim;
    float f = fract(v);
    float id = floor(v);
    vec3 c = mix(cbInk(0.17 * id), cbInk(0.17 * id + 0.17), smoothstep(0.55, 1.0, f));
    float comb = 0.5 + 0.5 * sin(30.0 * v + 4.0 * w.z);
    c *= 0.05 + 0.42 * f * f * (0.35 + 0.65 * comb);
    c += cbInk(0.17 * id + 0.5) * 0.65 * smoothstep(0.93, 0.99, f);
    float k = max(dot(d, gKey), 0.0);
    c += cbInk(0.08) * (0.35 * pow(k, 6.0) + 1.3 * smoothstep(0.960, 0.975, k) * (0.5 + 0.5 * comb));
    return c;
}

/** One hero, its corners gV: adds its light to `col`, takes from `thr`, bends the look. */
void cbHero(vec3 ro, vec3 rd, float lv, float px, inout vec3 col, inout vec3 thr, inout vec3 bend) {
    float bb = dot(ro, rd);
    float miss = dot(ro, ro) - bb * bb;
    if (miss > 2.9) return;
    // The panes.
    for (int k = 0; k < 24; k++) {
        int f = k / 4;
        int a = f < 3 ? 0 : (f < 5 ? 1 : 2);
        int b = f < 3 ? f + 1 : (f < 5 ? f - 1 : 3);
        int m = k % 4;
        // The corner this pane starts from: the two bits left over.
        int rest = 0;
        int left = m;
        for (int i = 0; i < 4; i++) {
            if (i == a || i == b) continue;
            if ((left & 1) == 1) rest |= 1 << i;
            left >>= 1;
        }
        vec3 A = gV[rest];
        vec3 B = gV[rest | (1 << a)] - A;
        vec3 C = gV[rest | (1 << b)] - A;
        vec3 D = gV[rest | (1 << a) | (1 << b)] - A;
        vec3 n = cross(B, C);
        float dn = dot(n, rd);
        float ln = length(n);
        if (abs(dn) < 1e-4 * ln) continue;
        float t = dot(n, A - ro) / dn;
        if (t < 0.05) continue;
        vec3 q = ro + rd * t - A;
        // A pane is a plane quad in perspective: D = xB + yC, and the place in it follows.
        float bbq = dot(B, B), ccq = dot(C, C), bcq = dot(B, C);
        float det = max(bbq * ccq - bcq * bcq, 1e-6);
        vec2 qb = vec2(dot(q, B), dot(q, C));
        vec2 st = vec2(qb.x * ccq - qb.y * bcq, qb.y * bbq - qb.x * bcq) / det;
        vec2 db = vec2(dot(D, B), dot(D, C));
        vec2 e = vec2(db.x * ccq - db.y * bcq, db.y * bbq - db.x * bcq) / det;
        // st = (u g, v h) / (1 + u (g-1) + v (h-1)), e = (g, h) / (g + h - 1).
        float w = 1.0 / max(e.x + e.y - 1.0, 1e-3);
        vec2 gh = e * w;
        float den = gh.x * gh.y - st.x * (gh.x - 1.0) * gh.y - st.y * (gh.y - 1.0) * gh.x;
        vec2 uv = st * gh.yx / (abs(den) < 1e-5 ? 1e-5 : den);
        if (min(uv.x, uv.y) < 0.0 || max(uv.x, uv.y) > 1.0) continue;
        n /= ln;
        float c = min(abs(dn) / ln, 1.0);
        float fr = 0.06 + 0.94 * pow(1.0 - c, 3.0);
        vec3 own = cbWarm(0.16 * float(f) + 0.11 * lv + 0.10 * (uv.x + uv.y) + 0.03 * gSwim);
        // Squares in squares, a third the size each time.
        float line_ = 0.0;
        vec2 z = uv;
        float s = 1.0;
        float fine = px * t / sqrt(min(bbq, ccq)) / max(c, 0.2);
        for (int i = 0; i < 3; i++) {
            float on = clamp(gHalve - float(i), 0.0, 1.0);
            if (on <= 0.0) break;
            z = fract(z) * 3.0;
            s *= 3.0;
            vec2 o = abs(z - 1.5);
            float l = abs(max(o.x, o.y) - 0.5) / s;
            float wd = 0.022 / s + 1.2 * fine;
            line_ = max(line_, on * (0.022 / s) / wd * smoothstep(wd * 1.6, wd * 0.4, l) * (1.0 - 0.2 * float(i)));
        }
        vec2 o = 0.5 - abs(uv - 0.5);
        float rim = exp(-14.0 * min(o.x, o.y));
        float note = sndChroma(float((k * 7) % 12));
        vec3 g = own * (0.004 + 0.03 * gDay + 0.12 * fr + 0.12 * rim * rim + 0.16 * note * note * note) * (1.0 - 0.7 * gFly);
        g += own * line_ * (0.20 * mix(1.0, 0.24 * gHalve, gFly) + 0.75 * note * note * note + 0.16 * gTreble);
        g += vec3(1.0, 0.95, 0.85) * pow(abs(dot(reflect(rd, n), gKey)), 90.0) * 0.35;
        col += thr * g;
        // Coloured glass takes the other colours out of what is behind it.
        thr *= mix(vec3(1.0), own / max(max(own.r, max(own.g, own.b)), 0.05), 0.05 + 0.16 * gDay * gDay + 0.12 * rim) * mix(0.84 - 0.2 * fr, 0.97, gFly);
        bend += n * sign(dn) * 0.05 * (1.0 - fr);
    }
    // The bars.
    float r = 0.030;
    for (int k = 0; k < 32; k++) {
        int a = k / 8;
        int m = k % 8;
        int lo = (m & ((1 << a) - 1)) | ((m >> a) << (a + 1));
        vec3 A = gV[lo];
        vec3 u = gV[lo | (1 << a)] - A;
        vec3 w = ro - A;
        float uu = max(dot(u, u), 1e-5), ud = dot(u, rd), wu = dot(w, u), wd_ = dot(w, rd);
        float den = max(uu - ud * ud, 1e-5);
        float h = clamp((wu - ud * wd_) / den, 0.0, 1.0);
        vec3 x = A + u * h - ro;
        float t = dot(x, rd);
        if (t < 0.05) continue;
        float d = length(x - rd * t);
        // Near corners are nearer in the fourth direction as well, and thicker.
        float rr = r * (0.6 + 0.4 * length(A + u * h));
        float wd = rr + 0.8 * px * t;
        float core = rr / wd * smoothstep(wd, wd * 0.45, d);
        float run = fract(h + 0.13 * float(k) - 1.5 * gSwim);
        vec3 own = cbWarm(0.25 * float(a) + 0.11 * lv + 0.10 * h);
        // A round glass bar: bright where it is thin at the sides, split into colours.
        vec3 side = vec3(smoothstep(0.35, 0.75, d / rr), smoothstep(0.40, 0.85, d / rr), smoothstep(0.45, 0.95, d / rr));
        vec3 g = core * (own * 0.75 + 0.95 * side * vec3(1.0, 0.95, 1.0));
        g += own * 0.22 * rr / (d + rr) * exp(-9.0 * d);
        g += vec3(1.0, 0.95, 0.85) * core * exp(-18.0 * run) * (0.3 + 1.6 * gHat);
        col += thr * g * (0.55 + 0.45 * clamp(uIntensity, 0.0, 2.0));
        thr *= 1.0 - 0.75 * core;
    }
}

/** How solid the block `id` is, 0..1, and in `h` its own two numbers. */
float cbSolid(vec4 id, out vec2 h) {
    vec4 m = mod(id, 289.0);
    h = glassHash2(m.xy * 1.7 + m.zw * vec2(37.0, 17.0));
    vec4 c = id + 0.5 - gAt;
    vec3 p = (gA[0] * c.x + gA[1] * c.y + gA[2] * c.z + gA[3] * c.w) * gBlock;
    float r = length(p * vec3(1.0, 1.25, 1.0));
    float tube = length(p.xy);
    r = mix(r, tube, gFly);
    float dens = smoothstep(gHollow, gHollow + 1.6, r) * (gFill + 0.32 * smoothstep(-0.8, -2.4, p.y) * (1.0 - gFly));
    return smoothstep(0.0, 0.14, dens - h.x);
}

/** The city from ro along rd, wall by wall. */
void cbCity(vec3 ro, vec3 rd, float px, inout vec3 col, inout vec3 thr) {
    vec4 x = vec4(dot(gA[0], ro), dot(gA[1], ro), dot(gA[2], ro), dot(gA[3], ro)) / gBlock + gAt;
    vec4 v = vec4(dot(gA[0], rd), dot(gA[1], rd), dot(gA[2], rd), dot(gA[3], rd)) / gBlock;
    v = mix(v, vec4(1e-5), lessThan(abs(v), vec4(1e-5)));
    vec4 sg = sign(v);
    vec4 id = floor(x);
    vec4 go = (id + 0.5 + 0.5 * sg - x) / v;
    vec4 hop = 1.0 / abs(v);
    int most = int(clamp(uSteps * 0.30, 10.0, float(CB_WALLS)));
    vec2 h;
    float was = cbSolid(id, h);
    for (int i = 0; i < CB_WALLS; i++) {
        if (i >= most) break;
        float t = min(min(go.x, go.y), min(go.z, go.w));
        if (t > gFar) break;
        int a = go.x == t ? 0 : (go.y == t ? 1 : (go.z == t ? 2 : 3));
        vec4 ax = vec4(a == 0, a == 1, a == 2, a == 3);
        go += ax * hop;
        id += ax * sg;
        float full = cbSolid(id, h);
        float skin = max(full - was, 0.0);
        was = full;
        float haze = exp(-0.10 * t) * smoothstep(gFar, 0.7 * gFar, t) * smoothstep(0.10, 0.9, t);
        if (max(skin, gLines) * haze < 0.01) continue;
        vec4 y = x + v * t;
        vec4 across = gLeanX[a];
        float wide = px * t * 1.2;
        // The windows: the wall's own border, then halves of it, as far as this block goes.
        float line_ = 0.0;
        float near_ = 1e3;
        float s = 1.0;
        float pane = h.y;
        for (int k = 0; k < 5; k++) {
            float on = clamp(gHalve + 0.6 - float(k), 0.0, 1.0) * (k == 0 || skin > 0.0 ? 1.0 : gFly * step(2.6, gHalve));
            // Each window makes up its own mind whether it is cut in four.
            if (on <= 0.0 || (k > 1 && pane < 0.42)) break;
            vec4 q = 0.5 - abs(fract(y * s) - 0.5);
            q = q / (across * s) + ax * 1e3;
            float l = min(min(q.x, q.y), min(q.z, q.w)) * gBlock;
            if (k == 0) near_ = l;
            float w0 = 0.040 / (1.0 + 1.1 * float(k));
            float w1 = w0 + wide;
            line_ = max(line_, on * w0 / w1 * smoothstep(w1 * 1.3, w1 * 0.4, l) * (1.0 - 0.17 * float(k)));
            s *= 2.0;
            if (k > 0) {
                vec4 w = floor(y * s) * (1.0 - ax);
                pane = mix(pane, fract(glassHash(mod(w.xy, 97.0) + 1.7 * mod(w.zw, 89.0) + 3.0 * float(a)) + h.y), smoothstep(0.5, 0.2, wide * s / gBlock));
            }
        }
        vec3 n = -sg[a] * gA[a] / max(length(gA[a]), 1e-3);
        vec3 p = ro + rd * t;
        float c = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = 0.05 + 0.95 * pow(1.0 - c, 4.0);
        float hue = 0.17 * float(a) + 0.5 * h.y;
        // One block in ten is lit like the hero.
        vec3 own = h.y > 0.90 ? cbWarm(hue) : cbCool(hue);
        float ring = length(p) - 9.0 * gWave;
        ring = exp(-1.2 * ring * ring) * gWaveOn;
        float note = sndChroma(floor(pane * 12.0));
        note = note * note * note;
        float lit = max(dot(n, gKey), 0.0);
        // The liquid runs on in the glass, across block and block.
        float m = sin(2.2 * (p.x + 0.7 * p.y) + 2.0 * sin(1.3 * p.z + gSwim) + 6.0 * h.y);
        vec3 face = own * (0.02 + 0.22 * gDay * (0.5 + 0.5 * m) * smoothstep(0.35, 0.65, pane) + 0.70 * lit * lit * lit + 0.75 * note + 0.8 * ring);
        face += cbCool(0.2 + 0.4 * h.y) * fr * 0.45;
        face += own * 0.25 * exp(-9.0 * near_);
        vec3 lamp = mix(own, vec3(1.0, 0.94, 0.85), 0.30);
        col += thr * haze * skin * (face + lamp * line_ * (0.45 + 1.3 * note + 1.3 * ring + 0.35 * gTreble));
        col += thr * haze * exp(-0.22 * t) * (1.0 - skin) * gLines * line_ * own * (0.55 + 1.1 * ring + 0.5 * note);
        thr *= 1.0 - min(haze * 1.3, 1.0) * skin * (0.90 + 0.10 * fr);
        if (max(thr.x, max(thr.y, thr.z)) < 0.04) break;
    }
}

void main() {
    vec2 uv = growBirths2(view());
    glassSetup();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float here = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * here;
    float snare = clamp(SND_SNARE_ENV, 0.0, 1.0);
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    gTreble = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0);
    gHat = clamp(SND_HAT_ENV, 0.0, 1.0) * here;
    vec3 clock = uSoundTimeSped;

    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float into = smoothstep(0.0, 0.42, phase);
    float climb = SND_SECTION_BARS + into;
    float bars = SND_SECTION_BARS + phase;
    float build = SND_CLIMB;
    float tight = 1.0 - exp(-0.40 * build);
    float drop = SND_IN_DROP;

    float tone = 0.12 + 0.8 * (k3 - 0.5) + 0.21 * SND_SECTION_GLIDE + 0.05 * build + 0.12 * drop + 0.007 * clock.y + 0.12 * SND_CHORD_HUE;
    for (int i = 0; i < CB_INKS; i++) {
        float a = float(i) / float(CB_INKS);
        float t = tone + 0.22 * sin(GLASS_TAU * a) + (i >= 6 && i <= 9 ? 0.70 : 0.0);
        vec3 c = 0.5 + 0.5 * cos(GLASS_TAU * (vec3(0.0, 0.33, 0.60) + t));
        c = mix(c, c * c * 1.4, 0.75);
        gInk[i] = mix(c, pal(t), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // The slice: how far it leans into the fourth direction, which way, and how far on it is.
    float slip = SND_SNARE_TOGGLE > 0.5 ? 1.0 - smoothstep(0.0, 1.0, snare) : smoothstep(0.0, 1.0, snare);
    float lean = mix(0.10, 1.05, k4 * k4 * 0.5 + 0.25 * k4) + 0.13 * sin(0.21 * clock.x) + 0.5 * clamp(uMorph, 0.0, 1.0);
    lean = mix(lean + 0.17 * min(build, 3.0) + 0.05 * max(build - 3.0, 0.0), 1.0472 + 1.1 * (k4 - 0.5) + 0.25 * sin(0.7854 * climb), drop);
    vec3 to = normalize(vec3(1.0, 0.35 + 0.65 * smoothstep(0.0, 1.0, tight + drop), 0.15 + 0.85 * smoothstep(0.3, 0.9, tight + drop)));
    mat3 plan = glassEuler(vec3(0.10 * sin(0.17 * clock.x), 0.35 + 0.09 * clock.x * (1.0 - drop) + 1.1 * SND_SECTION_GLIDE, 0.12 * tight + 0.10 * clock.y * drop));
    float cl = cos(lean), sl = sin(lean);
    for (int i = 0; i < 3; i++) {
        vec3 e = vec3(i == 0, i == 1, i == 2);
        float on = to[i];
        gA[i] = plan * (e - to * on * (1.0 - cl));
    }
    gA[3] = plan * (to * sl);
    for (int i = 0; i < 4; i++) {
        vec3 n = gA[i] / max(length(gA[i]), 1e-3);
        vec4 q;
        for (int j = 0; j < 4; j++) q[j] = max(length(gA[j] - n * dot(n, gA[j])), 0.02);
        gLeanX[i] = q;
    }
    gBlock = mix(1.75, 1.05, k5) * (1.0 - 0.35 * clamp(uBackLayer, -1.0, 1.0)) * (1.0 - 0.10 * tight);
    float travel = 0.10 * clock.x + (state == 3.0 ? 1.1 * climb : 0.0);
    gAt = vec4(0.31, 0.17, 0.0, 0.0) + vec4(to, 0.0) * (0.35 * slip) + 7.0 * SND_SECTION_GLIDE;
    gAt.w += 0.16 * clock.x + 0.25 * slip + 0.4 * clamp(uTurbulence, 0.0, 1.5) * sin(0.5 * clock.y);
    vec3 fly = vec3(0.0, 0.0, travel * 2.2) / gBlock;
    gAt += vec4(dot(gA[0], fly), dot(gA[1], fly), dot(gA[2], fly), dot(gA[3], fly));

    gHollow = mix(3.5, 1.7, k5) * (1.0 - 0.28 * tight) * mix(1.0, 0.62, drop);
    gFill = 0.40 + 0.35 * clamp(uSpawn, 0.0, 1.0) + 0.10 * tight - 0.10 * drop;
    gLines = 0.12 + 0.35 * tight + 0.75 * drop;
    gHalve = 4.2 * k1 + 1.0 * clamp(uFractal, 0.0, 1.0) + 0.6 * tight * k1;
    gSwim = 0.30 * clock.y;
    gStir = 0.15 + 0.60 * k2 + 0.12 * mids + 0.2 * clamp(uWarp, 0.0, 1.0);
    gDay = 0.15 + 1.1 * k3 * k3 * 2.0;
    gWave = 1.0 - kick;
    gWaveOn = 3.0 * k0 * smoothstep(0.0, 0.30, kick) * smoothstep(1.0, 0.82, kick);
    gMelt = (0.02 + 0.55 * k2 * k2 + 0.25 * clamp(uWarp, 0.0, 1.5)) * (0.7 + 0.5 * mids + 0.4 * tight);
    gFar = 15.0;
    gFly = drop;

    // The hero turns in three planes that hold the fourth direction, one after another.
    float turn = (0.10 + 1.0 * k2) * (0.42 * clock.x);
    float a1 = turn + 0.5 * build;
    float a2 = 0.5 * turn * 0.618 + 0.6 * smoothstep(1.0, 3.0, build) + 0.7 * drop;
    float a3 = 0.23 * clock.y + 0.5 * bass * k0;
    float swell = 1.0 + 0.45 * k0 * (bass - 0.4) + 0.35 * k0 * kick;
    // BUILD draws the inner cube out of the outer as well: shallow, two cubes alike; deep, a seed in a hall.
    float deep = mix(3.6, 2.25, smoothstep(0.0, 1.0, k4));
    float fit = 0.761 * (deep - 1.0);
    for (int i = 0; i < 16; i++) {
        vec4 v = vec4((i & 1) == 0 ? -1.0 : 1.0, (i & 2) == 0 ? -1.0 : 1.0, (i & 4) == 0 ? -1.0 : 1.0, (i & 8) == 0 ? -1.0 : 1.0);
        v.xw = glassRot(a1) * v.xw;
        v.yw = glassRot(a2) * v.yw;
        v.yz = glassRot(a3) * v.yz;
        v.xy = glassRot(0.6 * a2) * v.xy;
        vec3 p = v.xyz * fit / (deep - v.w);
        p += 0.16 * clamp(uWarp, 0.0, 1.0) * sin(2.5 * p.yzx + gSwim);
        gV[i] = p;
    }

    // The eye.
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float way = 0.24 * clock.x + 2.0 * SND_SECTION_GLIDE + 0.25 * clamp(uCamPos.x, -1.5, 1.5);
    float lift = 0.18 + 0.50 * sin(0.41 * clock.x + 2.2);
    float dist = mix(3.4, 2.5, k5) * mix(1.40, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.24 * (1.0 - tight) * sin(0.9 * clock.x)) * (1.0 - 0.20 * tight);
    dist *= 1.0 - 0.22 * uCamDolly;
    float yaw = mix(way, 3.14159 + 0.35 * sin(0.8 * clock.x), drop);
    lift *= 1.0 - drop;
    dist = mix(dist, 2.0, drop);
    vec3 ro = dist * vec3(sin(yaw) * cos(lift), sin(lift), cos(yaw) * cos(lift));
    vec3 fw = normalize(-ro);
    vec3 rt = normalize(cross(vec3(0.18 * sin(0.3 * clock.x) + drop * 0.6 * sin(0.7 * clock.x), 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    vec2 aside = vec2(0.34 * narrow * sin(0.7 * clock.x), 0.18 * cos(0.6 * clock.x)) * (1.0 - tight) * (1.0 - drop);
    float focal = uCamFocal * mix(1.0, 0.72, drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv - aside, focal)));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));
    gKey = normalize(rt * 0.7 + vec3(0.0, 0.2 + 1.0 * high, 0.0) - fw * 0.5);

    vec3 col = vec3(0.0);
    vec3 thr = vec3(1.0);
    vec3 bend = vec3(0.0);
    // The hero, the shadow in it, and the one in that. In the drop they open round the eye.
    float size = 1.0 * swell * (1.0 + 0.45 * uFrontLayer) * mix(1.0, (deep + 1.0) / (deep - 1.0), drop);
    float inner = (deep - 1.0) / (deep + 1.0);
    int shades = 2 + int(step(40.0, uSteps));
    for (int i = 0; i < shades; i++) {
        float lv = float(i);
        mat3 m = glassEuler(vec3(0.5 * lv + 0.17 * lv * clock.y, 0.8 * lv, 0.1 * clock.x));
        cbHero(ro * m / size, rd * m, lv, px / size, col, thr, bend);
        size *= inner * 0.93;
    }
    // The liquid bends the look: the streets swim.
    vec3 look = normalize(rd - bend);
    look = normalize(look + gMelt * (cbSwim(look * 1.6) - look * 1.6));
    cbCity(ro, look, px, col, thr);
    col += thr * cbBack(look);

    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.18), 0.0);
    col = mix(col, col * col * 1.7, 0.35);
    col = 1.0 - exp(-(col + 0.10 * dot(col, col)) * 1.55);
    fragColor = vec4(grade(col), 1.0);
}
