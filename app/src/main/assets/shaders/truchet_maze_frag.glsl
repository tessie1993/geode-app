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

// Truchet Maze: a labyrinth that is one single line, cut into rock one size at a time, and a fall into it without end.
//
// FRACTAL: Sierpinski's curve and a sister of Peano and Gosper's. A closed line that fills a square is the shore round a
// tree: a cross whose four ends carry crosses of half the size, whose ends carry smaller ones. Stop the tree at any size
// and the shore round it is still one closed line, a finer labyrinth each time. Here every one of those shores is a cliff:
// the great canyon has a lesser canyon in its floor, and that one another, so all the labyrinths stand in each other as
// terraces. The land is the same at every size about one point, so the way down never ends.
// THE DROP is a second land made alike: seven hexagons gathered into one flower, seven flowers into a larger one, each
// size turned and the root of 7 greater than the last (mzRound). Falling into it is a whirl.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the canyons widen
//   kick       a wave of raised ground runs outward from the middle, a lit front on it
//   snare      the inlaid lines jump from the cliffs into the floors
//   spectrum   the shores: the lows light the greatest cliffs, the highs the smallest
//   mids       wind the whole land into a spiral
//   hats       glint on the edges
//   pitch      the height of the light
//   build      with every bar we go lower into the canyon and the terraces grow steeper
//   drop       squares sink away, the seven-fold flower rises, and we look straight down its whirl
//   section    another heading, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Tremor     how hard kick and bass move the ground
//   TEXTURE  Inlay      bare stone .. floors chased with line inside line
//   FLOW     Coil       straight streets .. a land wound up like a shell
//   TONE     Dye        turns the hues, from smoky to clear
//   BUILD    Cliffs     a drawing on the ground .. towers
//   SPACE    Altitude   down in the street .. high over the plan
//
// Complexity (Morph) grows the finest terrace, Warp and Turbulence bend the streets, Fractal adds a size, Spawn raises
// a second tower on every terrace, Front layer widens the streets, Back layer brings the sky's plan nearer.
//
// Written from scratch; no code was taken from any published shader.

#define MZ_TAU 6.2831853
#define MZ_STEPS 90
#define MZ_SQ 11
#define MZ_HX 9

vec3 gInk[12];
vec3 gEye;
float gZoomSq;    // sizes of the outermost tree of either land
mat2 gTurnHx;
float gZoomHx;
float gCoil;
float gWide;
float gTall;
float gCap;       // the greatest cliffs are held lower, or none could be seen over
float gDrop;
float gRing;
float gRingK;
float gGate;
float gLast;
vec2 gBend;
// what mzMap() met
float gSize;      // the size of the terrace
float gOut;       // from its shore: below 0 in the street
float gTree;      // to the middle of the smallest street
float gTop;       // height of the terrace
vec2 gFlat;

vec3 mzInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** Nearest point of the hexagonal lattice of spacing 1. */
vec2 mzHex(vec2 p) {
    const vec2 s = vec2(1.0, 1.7320508);
    vec2 a = floor(p / s + 0.5) * s;
    vec2 b = (floor(p / s) + 0.5) * s;
    vec2 da = p - a, db = p - b;
    return dot(da, da) < dot(db, db) ? a : b;
}

/** To the street through a flower: from its middle hexagon out to the next, and round by the other five; the ring stays open. */
float mzRound(vec2 v) {
    float spoke = length(vec2(v.x - clamp(v.x, 0.0, 1.0), v.y));
    bool gate = v.y < 0.0 && v.x > -0.57735 * v.y;
    v = abs(v);
    vec2 w = vec2(0.8660254 * v.x + 0.5 * v.y, 0.8660254 * v.y - 0.5 * v.x);
    if (v.y > 1.7320508 * v.x) w = v.yx;
    w = vec2(w.x - 0.8660254, abs(w.y));
    float ring = gate ? length(vec2(w.x, max(gGate - w.y, 0.0))) : abs(w.x);
    return min(spoke, ring);
}

void mzStep(float tree, float size, float y, float lift, inout float best) {
    float out_ = tree - gWide * size;
    float top = gTall * size / (1.0 + gCap * size) + lift;
    vec2 q = vec2(-out_, y - top);
    float d = min(max(q.x, q.y), 0.0) + length(max(q, 0.0));
    if (uSpawn > 0.0) {
        // A smaller tower on the back of the terrace.
        float rise = 0.7 * clamp(uSpawn, 0.0, 1.0) * gTall * size / (1.0 + gCap * size);
        q += vec2(0.13 * size, -rise);
        float e = min(max(q.x, q.y), 0.0) + length(max(q, 0.0));
        if (e < d) { d = e; out_ -= 0.13 * size; top += rise; }
    }
    if (d < best) { best = d; gSize = size; gOut = out_; gTop = top; }
}

/** The land. px: what is smaller than this is left out. */
float mzMap(vec3 p, float px) {
    float r = max(length(p.xz), 1e-4);
    float lr = log(r);
    vec2 u = p.xz + r * gBend * vec2(sin(2.3 * lr + 1.0), cos(1.9 * lr));
    float a = gCoil * lr;
    float c = cos(a), s = sin(a);
    u = mat2(c, -s, s, c) * u;
    gFlat = u;
    float far = lr - gRing;
    float ring = gRingK * exp(-9.0 * far * far);
    float y = p.y - 0.10 * r * ring;
    float best = 1e3;
    float slack = 1.0 + 0.55 * abs(gCoil) + 1.5 * (abs(gBend.x) + abs(gBend.y));
    if (gDrop < 0.995) {
        float sink = -1.1 * smoothstep(0.25, 0.95, gDrop);
        float size = gZoomSq;
        vec2 q = vec2(0.33333333) + u / size;
        float tree = 1e3;
        for (int i = 0; i < MZ_SQ; i++) {
            // The arms of the smallest size grow out as we come nearer.
            float grown = smoothstep(gLast, 2.2 * gLast, size);
            if (grown <= 0.0 || size < 2.0 * px) break;
            q = abs(q);
            float along = clamp(0.5 * (q.x + q.y), 0.0, 0.5);
            tree = min(tree, length(q - along) * size + 0.3 * (1.0 - grown) * size);
            mzStep(tree, size, y, sink * size, best);
            gTree = tree;
            q = 2.0 * q - 1.0;
            size *= 0.5;
        }
    }
    if (gDrop > 0.005) {
        float up = -1.1 * smoothstep(0.70, 0.10, gDrop);
        float d[MZ_HX];
        // From the smallest flower up to the greatest, by whole numbers, so every point knows its own petal at every size.
        vec2 at = gTurnHx * u / (gZoomHx * 0.00041649313);
        vec2 cell = mzHex(at);
        // By 0.5 + 2.598 i and back: the root of 7, and 79.1 degrees, so that the streets to the middle come in from all sides.
        const mat2 back = mat2(0.5, 2.5980762, -2.5980762, 0.5);
        const mat2 down = mat2(0.07142857, -0.37115374, 0.37115374, 0.07142857);
        for (int i = MZ_HX - 1; i > 0; i--) {
            vec2 up_ = mzHex(down * cell);
            d[i] = mzRound(at - back * up_);
            at = down * at;
            cell = up_;
        }
        float size = gZoomHx * 0.37796447;
        float tree = 1e3;
        for (int i = 1; i < MZ_HX; i++) {
            float grown = smoothstep(0.25 * gLast, 0.7 * gLast, size);
            if (grown <= 0.0 || size < 1.5 * px) break;
            tree = min(tree, d[i] * size);
            mzStep(tree, size, y, (up - 1.05 * gTall * (1.0 - grown)) * size, best);
            if (gDrop > 0.5) gTree = tree;
            size *= 0.37796447;
        }
    }
    best = min(best, y);
    if (best == y) { gSize = gLast; gOut = -0.3 * gLast; gTop = 0.0; }
    return max(best / slack * 0.86, 0.20 - length(p - gEye));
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

    float tone = 0.62 * (k3 - 0.5) + 0.02 + 0.17 * sect + 0.05 * climb + 0.006 * clock.y + 0.08 * SND_CHORD_HUE + 0.54 * drop;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.15 * sin(MZ_TAU * x) + 0.46 * smoothstep(0.35, 0.50, x) * smoothstep(0.92, 0.76, x);
        vec3 c = 0.5 + 0.5 * cos(MZ_TAU * (vec3(0.0, 0.30, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    float pulse = 2.0 * k0;
    // The fall, in octaves.
    float fall = 0.20 * clock.x + 0.10 * clock.y;
    gZoomSq = 64.0 * exp2(2.0 * fract(0.5 * fall));
    float hx = fract(fall / 1.40367746);
    gZoomHx = 49.0 * exp(0.97295507 * hx);
    // The outermost flower stands eight sizes over the smallest; its turn goes with its growth.
    float th = 1.38067072 * hx;
    gTurnHx = mat2(cos(th), -sin(th), sin(th), cos(th));
    gDrop = drop;
    float bent = 0.20 * neonFlow() + 0.10 * neonChaos();
    gBend = bent * vec2(1.0, 0.8);
    gCoil = 1.5 * (k2 - 0.5) + 0.30 * sin(0.23 * clock.y + 1.2 * sect) + 0.16 * (mids - 0.45) + 0.12;
    gWide = clamp(0.21 + 0.10 * pulse * (bass - 0.4) + 0.06 * uFrontLayer, 0.09, 0.36) * mix(1.0, 1.12, drop);
    gTall = mix(0.06, 0.62, k4 * k4 * 0.6 + 0.4 * k4) * (1.0 + 0.45 * tight) * mix(1.0, 1.15, drop);
    gCap = mix(0.05, 0.42, drop);
    gLast = 0.10 * exp2(-1.2 * clamp(uMorph, 0.0, 1.0) - clamp(uFractal, 0.0, 1.0));
    gGate = 0.5 + 0.02 * sin(clock.y);
    gRing = mix(-1.6, 2.6, 1.0 - kick);
    gRingK = pulse * smoothstep(0.02, 0.4, kick);

    // The eye circles the point we fall to.
    float way = 0.8 + 0.11 * clock.x + 0.9 * sect + 0.7 * sin(MZ_TAU * 31.0 / 600.0 * barsIn) + 0.2 * clamp(uCamPos.x, -1.5, 1.5);
    // Over the flower the eye hangs near the axis, where no tower of any size stands.
    float gone = smoothstep(0.0, 0.40, drop);
    float off = mix(mix(1.7 + 0.3 * sin(0.31 * clock.x), 2.0, tight), 0.36, gone);
    float high_ = mix(1.75 + 0.80 * sin(MZ_TAU * 103.0 / 600.0 * barsIn + 0.3), 0.75, tight);
    high_ = mix(high_, 2.05 + 0.35 * sin(0.4 * clock.y), gone) * mix(0.55, 1.6, k5) * (1.0 - 0.2 * uCamDolly);
    // In the build we ride in the great street itself, which runs through the point at 45 degrees and winds with the land.
    float street = 0.78539816 - gCoil * log(off) + 0.10 * sin(0.5 * clock.y);
    way = mix(street, way, drop);
    vec3 ro = vec3(off * sin(way), high_, off * cos(way));
    gEye = ro;
    float look = way + mix(1.5, 2.6, drop) * sin(0.33 * clock.x + 1.7 * sect);
    vec3 aim = vec3(0.0, 0.05, 0.0) - mix(0.45, 0.95, drop) * vec3(sin(look), 0.0, cos(look));
    vec3 fw = normalize(aim - ro);
    float bank = 0.42 * sin(0.27 * clock.x + 0.8 * sect) * (1.0 - 0.5 * drop);
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.0), fw));
    vec3 up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.80, 0.74, drop) * mix(0.8, 1.0, narrow);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.3 / (uResolution.y * max(focal, 0.2));
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.8 * rt + (0.35 + 0.9 * high) * vec3(0.0, 1.0, 0.0) - 0.45 * fw);

    float t = 0.05;
    bool hit = false;
    bool sky = false;
    int tap = 0;
    int used = 0;
    vec3 n = vec3(0.0);
    vec2 flat_ = vec2(0.0);
    float size = 1.0, out_ = 0.0, tree = 0.0, top = 0.0;
    vec3 glow = vec3(0.0);
    int most = int(clamp(uSteps * 0.90, 40.0, float(MZ_STEPS)));
    for (int i = min(int(uLife), 0); i < MZ_STEPS + 6; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        // Past the last cliff the plan stands in the sky: the land read once more, flat, far overhead.
        vec3 at = sky ? vec3(rd.xz * (3.0 - 1.5 * uBackLayer) / (0.30 + abs(rd.y)), 0.0).xzy : ro + rd * t + o * max(0.6 * px * t, 0.0004);
        float d = mzMap(at, sky ? 0.03 : px * t);
        if (sky) break;
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        if (d < 0.7 * px * t) { hit = true; size = gSize; out_ = gOut; tree = gTree; top = gTop; flat_ = gFlat; continue; }
        if (i >= most || t > 60.0) { sky = true; continue; }
        t += d;
    }
    vec3 p = ro + rd * t;
    float oct_ = log2(max(gSize, 1e-3));
    vec3 col = mzInk(0.58 + 0.10 * oct_ + 0.03 * clock.x) * (0.05 + 0.16 * smoothstep(0.0, 0.3, gOut / gSize));
    float lace = exp(-abs(gOut) / 0.05) + 0.6 * exp(-gTree / 0.03);
    col += mzInk(0.20 + 0.10 * oct_ + 0.03 * clock.x) * lace * (0.45 + 0.5 * mids) * smoothstep(-0.1, 0.25, rd.y);
    if (hit) {
        n = normalize(n + 1e-6);
        float r = length(p.xz);
        float oct = log2(size);
        float hue = 0.115 * oct + 0.03 * clock.x;
        float lamp = sndSpectrum(clamp(0.42 - 0.085 * oct, 0.02, 0.9)) * live;
        float fine = px * t / size;
        float seen = smoothstep(0.10, 0.02, fine);
        float lit = max(dot(n, key), 0.0);
        float wall = smoothstep(0.75, 0.35, n.y);
        float in_ = out_ / size;
        // The floors are drawn with their own shores, line inside line; the cliffs are laid in courses.
        float run = in_ * (9.0 + 8.0 * k1 + 26.0 * k1 * k1) - 0.35 * clock.x - 1.2 * snare;
        float tri = abs(fract(run) - 0.5) * 2.0;
        float wide = fine * (9.0 + 8.0 * k1 + 26.0 * k1 * k1) * 2.0;
        float line = smoothstep(0.62 - wide, 0.62 + wide + 0.05, tri) * smoothstep(0.9, 0.3, wide);
        float course = (p.y - top) / size * (6.0 + 6.0 * k1 + 22.0 * k1 * k1);
        float cw = fine * (6.0 + 6.0 * k1 + 22.0 * k1 * k1) * 2.0;
        float seam = smoothstep(0.55 - cw, 0.60 + cw, abs(fract(course) - 0.5) * 2.0) * smoothstep(0.9, 0.3, cw);
        // Come near and there are finer lines between the lines.
        float w3 = 5.0 * wide;
        float hair = smoothstep(0.72 - w3, 0.80 + w3, abs(fract(5.0 * run) - 0.5) * 2.0) * smoothstep(0.5, 0.15, w3) * smoothstep(0.2, 0.6, k1);
        vec3 floor_ = mix(mzInk(hue) * 0.26, mzInk(hue + 0.42 + 0.05 * floor(run)) * 0.85, line * smoothstep(0.0, 0.35, k1 + 0.02));
        floor_ = mix(floor_, mzInk(hue + 0.24) * 0.9, hair * 0.55);
        vec3 face = mix(mzInk(hue + 0.55), mzInk(hue + 0.70), seam) * 0.42;
        // Windows in the cliffs, lit from the foot up as high as the cliff's own band is loud.
        vec2 pane = 9.0 * vec2(flat_.x + flat_.y, flat_.x - flat_.y) / size;
        float pf = fine * 13.0;
        float bay = smoothstep(0.30 - pf, 0.36 + pf, abs(sin(pane.x) * sin(pane.y)));
        float storey = (top - p.y) / size * mix(9.0, 18.0, k1);
        float row = smoothstep(0.62 + pf, 0.50 - pf, abs(fract(storey) - 0.5) * 2.0);
        float rise = clamp(p.y / max(top, 1e-3), 0.0, 1.0);
        float full = smoothstep(0.10, -0.10, rise - 1.5 * lamp - 0.05);
        float pan = bay * row * smoothstep(0.35, 0.10, pf) * smoothstep(0.02, 0.05, (top - p.y) / size) * min(2.0 * k1, 1.0);
        face = mix(face, mzInk(hue + 0.18) * mix(0.30, 1.5, full), pan);
        vec3 own = mix(floor_, face, wall);
        // Feet of the cliffs lie in shade.
        float ao = clamp(1.25 - float(used) / 70.0, 0.25, 1.0);
        vec3 c = own * (0.12 + 0.95 * lit + 0.18 * max(n.y, 0.0)) * ao * ao;
        c += face * pan * full * wall * 0.7;
        c += own * 0.35 * pow(1.0 - clamp(dot(-rd, n), 0.0, 1.0), 3.0);
        // The shore itself burns: one line, lit by its own band.
        float edge = abs(out_) + abs(p.y - top);
        float shore = exp(-edge / (0.007 * size + 1.4 * px * t)) * smoothstep(0.6, 0.1, fine);
        c += mix(mzInk(hue + 0.30), vec3(1.0, 0.95, 0.85), 0.12) * shore * (0.30 + 1.9 * lamp + 0.8 * hat);
        // Lights run out along the middle of every street.
        float lane = smoothstep(0.35, 0.9, sin(MZ_TAU * (1.3 * log(max(r, 1e-3)) - 0.45 * clock.x)));
        c += mzInk(0.38 + 0.03 * clock.x) * (1.0 - wall) * smoothstep(0.03, 0.005, top) * exp(-tree / (0.010 + 0.8 * px * t)) * (0.35 + 1.5 * lane * (0.5 + bass)) * exp(-0.12 * t);
        float far = log(max(r, 1e-4)) - gRing;
        c += mzInk(hue + 0.38) * gRingK * exp(-30.0 * far * far) * (0.5 + shore) * 0.7;
        float mist = 1.0 - exp(-0.0045 * t * t);
        col = mix(c, mzInk(0.62 + 0.1 * rd.y) * 0.22, mist);
    }
    // The point we fall to.
    float near = length(cross(normalize(-ro), rd));
    col += mzInk(0.35) * 0.0008 / (near * near + 0.0012) * (0.25 + 0.8 * kick);
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.75 * neonGlow()), 1.0);
}
