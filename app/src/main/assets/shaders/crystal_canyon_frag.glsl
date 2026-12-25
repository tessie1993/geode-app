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

// Crystal Canyon: a gorge grown of quartz, light rising from its cleft, and a twinned star of crystal going on ahead.
//
// Fractal family: twins of twins. Quartz grows as a six-sided prism with a six-sided point, and two of them join by exact
// mirror laws. Here space is folded in such mirrors: on the walls stand prisms, out of the six sides of each grow smaller
// prisms, and out of theirs smaller ones again; wherever two meet they meet in a twin plane, so nothing is ever cut.
//
// Music: the bass makes the crystals grow; a note lights the crystals that bear its name from the root up; the kick is a ring
// of light that runs outward along the gorge through walls and star; the snare springs the star's twin angle; the mids stir the
// river of light; the highs draw the edges; the pitch is the height at which the walls glow. Each bar of the build opens the
// star by one more twin law; at the drop the rock closes in from every side: we are inside a
// geode, all points turned inward, going round the star, which now stands full open and lights them.
//
// Morph leans the crystals, Formula sharpens the points, Warp bends the light, Turbulence roughens the walls, Spawn adds
// spars across the gorge, Fractal another generation, Front layer the size of the star, Back layer the light of the sky.
// The knobs: 0 PULSE how strongly the music grows and lights them; 1 TEXTURE how many smaller crystals grow on the large; 2 FLOW
// how widely the flight swings; 3 TONE the hues; 4 BUILD how long the crystals are; 5 SPACE how wide the gorge.
//
// Cost: one march, one call site of the field. Own code.

#define CC_TAU 6.2831853
#define CC_INKS 12
#define CC_STEPS 100
#define CAVE 2.9

vec3 gInk[CC_INKS + 1];
vec3 gHub, gEye;
mat3 gSpin;
mat2 gTwinA, gTwinB, gLean, gLean2, gTurn1;
float gTone, gLong, gGen, gWide, gDrop, gStar, gSpars, gRough, gPx, gPoint, gPointC, gPixel, gSix, gCave, gTwins, gMany;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}
mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float chance(vec2 n) { return fract(sin(dot(n, vec2(12.71, 31.17)) + 1.3) * 4375.5453); }
/** Folds x into 0..c, back and forth: a row of mirrors c apart. */
float mirrors(float x, float c) { return abs(x - 2.0 * c * floor(0.5 * x / c + 0.5)); }
vec2 course(float z) { return vec2(0.95 * sin(0.17 * z) + 0.16 * sin(0.47 * z + 1.0), 0.22 * sin(0.21 * z + 2.0)); }

struct Gem { float size; float what; float gen; float edge; float up; float zone; vec2 id; };

/** One quartz prism along z with its point at height l: q comes back folded into one of its six sides (x outward). */
float quartz(inout vec3 q, float r, float l) {
    q.y = abs(q.y);
    q.x = abs(q.x);
    float f = -0.5 * q.x + 0.8660254 * q.y;
    if (f > 0.0) { q.x += f; q.y -= 1.7320508 * f; }
    q.y = abs(q.y);
    return max(q.x - r, q.x * gPoint + (q.z - l) * gPointC);
}

/** A crystal of radius r and height l with smaller ones on its sides, and theirs: the least distance, and in g where. */
float druse(vec3 q, float r, float l, float what, float d, inout Gem g) {
    float s = 1.0;
    for (int i = 0; i < 4; i++) {
        float on = clamp(min(gGen - float(i), i == 0 ? 1.0 : 1.7 - 6.0 * gPixel / r), 0.0, 1.0);
        if (on <= 0.0) break;
        float a = quartz(q, r * mix(0.3, 1.0, on), l * on) * s;
        if (a < d) {
            d = a;
            g.what = what;
            g.gen = float(i);
            g.size = r;
            g.edge = (0.57735 * q.x - q.y) / r;
            g.up = q.z / l;
            g.zone = max(q.x - r, q.x * gPoint + (q.z - l) * gPointC) - (q.x - r);
        }
        // The next grow out of this one's sides, leaning toward its point, and are the smaller the nearer the point they stand.
        float room = clamp((l - 1.7 * r - q.z) / (1.5 * r), 0.0, 1.0), c = 1.5 * r;
        vec3 n = vec3(mirrors(q.z - 0.3 * r, c) - 0.62 * c, q.y, q.x - 0.80 * r);
        n.xz = gLean * n.xz;
        n.xy = gTurn1 * n.xy;
        q = n;
        l = max(r * (0.4 + 2.1 * room) * gLong, 0.02 * r);
        r *= (0.17 + 0.20 * gTwins) * (0.08 + 0.92 * smoothstep(0.0, 0.8, room));
    }
    return d;
}

float field(vec3 p, out Gem g) {
    g.size = 0.4; g.what = 0.0; g.gen = 0.0; g.edge = 1.0; g.up = 0.0; g.zone = 1.0; g.id = vec2(0.0);
    vec2 c = p.xy - course(p.z);
    float side = c.x < 0.0 ? -1.0 : 1.0, ax = abs(c.x);
    // The walls: two cliffs, close at the cleft and opening upward, with buttresses that stand one behind another.
    float open = gWide * (0.30 + 0.70 * smoothstep(-1.9, 0.5, c.y)) + 0.24 * max(c.y, 0.0) + 0.30 * sin(0.9 * p.z + 1.6 * side) * smoothstep(-1.6, 0.4, c.y);
    float into = (ax - open) * 0.88 + gRough * sin(1.7 * p.z + side) * sin(1.3 * c.y + 0.7 * p.z);
    vec2 at = vec2(c.y + 0.35 * side, p.z + 1.3 * side);
    float cell_ = 0.78 * gMany, id = 40.0 * side, stout = 1.0;
    // The geode: solid stone from all sides, closing on us at the drop; its cells are those of a cube blown up to a ball.
    if (gDrop > 0.0) {
        vec3 b = p - gHub;
        float shell = length(b) - gCave;
        if (shell > into) {
            into = shell;
            vec3 m = abs(b);
            vec3 f = m.x > max(m.y, m.z) ? vec3(b.y, b.z, b.x) : (m.y > m.z ? vec3(b.z, b.x, b.y) : b);
            cell_ = 0.7854 * CAVE / 4.0;
            stout = 1.55;
            at = atan(f.xy / abs(f.z)) * CAVE;
            id = (m.x > max(m.y, m.z) ? 100.0 : (m.y > m.z ? 200.0 : 300.0)) * sign(f.z);
        }
    }
    float d = -into * 0.85;
    if (into > -1.6) {
        g.id = vec2(floor(at / (2.0 * cell_) + 0.5)) + vec2(0.0, id);
        float big = gMany * (0.72 + 0.34 * sin(1.7 * p.y + 1.1 * p.z) + 0.22 * sin(2.3 * p.z - 0.9 * p.x + 1.0));
        big *= mix(0.35, 1.0, smoothstep(0.35, 1.7, length(p - gEye)));      // those we pass draw in
        vec3 q = vec3(mirrors(at.x, cell_) - 0.46 * cell_, mirrors(at.y, cell_) - 0.52 * cell_, -into);
        q.xz = gLean2 * q.xz;
        q.yz = gLean2 * q.yz;
        d = min(d, 0.9 * druse(q, 0.18 * stout * (0.65 + 0.45 * big), 0.86 * gLong * big * (0.6 + 0.4 * stout), 1.0, d, g));
        // Between the great ones a turf of small ones, turned another way.
        float fur = clamp(1.7 - 6.0 * gPixel / 0.075, 0.0, 1.0);
        if (fur > 0.0) {
            vec3 m = vec3(mirrors(at.x + 0.10, 0.30 * cell_) - 0.13 * cell_, mirrors(at.y - 0.13, 0.30 * cell_) - 0.16 * cell_, -into);
            m.xz = gLean2 * gLean2 * m.xz;
            m.yz = gLean2 * m.yz;
            float t = quartz(m, 0.075 * stout, 0.40 * gLong * stout * (1.3 - 0.4 * big) * fur * (0.3 + 1.4 * gTwins)) * 0.85;
            if (t < d) { d = t; g.what = 1.0; g.gen = 1.0; g.size = 0.075 * stout; g.edge = (0.57735 * m.x - m.y) / g.size; g.up = m.z / 0.40; g.zone = 0.1; }
        }
    } else d = min(d, -into - 1.25);
    // Spars: single crystals as thick as trees, grown right across the gorge.
    float cell = floor(p.z / 5.0), h = chance(vec2(cell, 3.0)), h2 = fract(h * 17.3);
    vec3 e = vec3(c, p.z - 5.0 * (cell + 0.5) - 0.6 * (h2 - 0.5));
    e.y -= mix(1.25, -1.05, step(0.62, h)) * (0.7 + 0.4 * gWide);
    e.xy = turn(1.0 * (h2 - 0.5)) * e.xy;
    e.xz = turn(0.8 * (h - 0.5)) * e.xz;
    float spar = length(e.yz) - 0.5;
    if (spar < d && gSpars > h2) {
        vec3 q = vec3(e.y, e.z, abs(e.x + 0.4 * (h - 0.5)));
        float r = 0.17 + 0.09 * h;
        spar = quartz(q, r, 2.7 * gWide);
        if (spar < d) { d = spar; g.what = 2.0; g.size = r; g.gen = 0.0; g.edge = (0.57735 * q.x - q.y) / r; g.up = 1.0 - q.z / (2.7 * gWide); g.zone = abs(q.z - 2.7 * gWide) * 0.5; g.id = vec2(cell, 9.0); }
    }
    // The star: one crystal, pointed at both ends, that opens by its twin laws into two, four, eight.
    vec3 s = p - gHub;
    float ball = length(s) - 1.30 * gStar;
    if (ball < d) {
        if (ball > 0.25) d = min(d, ball);
        else {
            s = (s * gSpin) / gStar;
            vec3 s0 = s;
            s.xz = abs(s.xz);
            s.xz = gTwinA * s.xz;
            s.y = abs(s.y);
            s.yz = gTwinB * s.yz;
            s.z = abs(s.z);
            Gem o = g;
            float k = druse(s, 0.15, 1.12, 3.0, 1.0e3, o);
            // The last law: six more stand between them.
            vec3 b = abs(s0);
            if (b.x > b.z) b.xz = b.zx;
            if (b.y > b.z) b.yz = b.zy;
            float six = quartz(b, 0.105 * (0.3 + 0.7 * gSix), 0.98 * gSix);
            if (six < k) { k = six; o.gen = 1.0; o.size = 0.105; o.edge = (0.57735 * b.x - b.y) / 0.105; o.up = b.z / 0.98; o.zone = max(b.x * gPoint + (b.z - 0.98 * gSix) * gPointC, b.x - 0.105) - b.x + 0.105; }
            k *= gStar;
            if (k < d) { d = k; g = o; g.id = vec2(floor(o.gen * 3.0), 77.0); }
        }
    }
    return d;
}

/** Light in moving bands: the river below, the sky above and what the crystals bend. */
vec3 flow(vec3 a, float fine) {
    a += (0.55 + 0.7 * neonFlow()) * sin(a.yzx * 1.7 + vec3(0.21, 0.13, 0.17) * uSoundTimeSped.y);
    a += 0.42 * sin(a.zxy * 2.9 - vec3(0.12, 0.16, 0.11) * uSoundTimeSped.x + 1.0);
    float v = sin(a.x + 0.8 * a.y) + sin(1.3 * a.z - 0.7 * a.x);
    float x = abs(fract(0.9 * v) - 0.5) * 2.0;
    return ink(gTone + 0.10 * v) * (0.10 + 0.40 * x * x) + ink(gTone + 0.16 + 0.05 * v) * 0.8 * smoothstep(0.86 - fine, 0.99, x);
}

/** The sky: the same mirrors seen from far off, plane behind plane, lit by the flow. */
vec3 heaven(vec3 d, float px, float slide) {
    vec3 light = flow(d * vec3(2.4, 3.0, 2.0) + vec3(0.0, 0.0, slide), 0.03), col = 0.10 * ink(gTone - 0.34) + 0.35 * light;
    vec2 q = d.xy / (0.45 + abs(d.z)) * 1.5 + vec2(0.0, 0.10 * slide);
    float s = 1.0, tint = 0.0;
    mat2 r = turn(0.7378 + 0.12 * sin(0.4 * slide));
    for (int i = 0; i < 5; i++) {
        q = r * (abs(q) - vec2(0.46, 0.30));
        float h = max(abs(q.x), abs(q.x) * 0.5 + abs(q.y) * 0.866), line = min(abs(abs(q.x) - 0.23), abs(h - 0.44)) / s;
        tint += (h > 0.44 ? 0.0 : 0.22) + 0.10 * abs(q.x);
        col += ink(gTone - 0.20 + 0.10 * float(i)) * smoothstep(1.6 * px + 0.003 / s, 0.0, line) * 0.34 / (1.0 + 0.35 * float(i));
        q *= 1.55;
        s *= 1.55;
    }
    return col + ink(gTone - 0.30 + 0.25 * tint) * (0.03 + 0.16 * fract(tint * 2.3)) + light * 0.35 * fract(tint * 3.1);
}

void main() {
    vec2 uv = growBirths2(view());
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0), k3 = clamp(uKnob[3], 0.0, 1.0);
    float k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * awake;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * awake * pulse;
    float bass = clamp(sndLevel(SND_BASS_ATT) - 0.5, -0.5, 0.8) * awake * pulse;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * awake;
    float highs = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.3) * awake * pulse;
    float hats = min(neonSparkle(), 1.0) * awake * pulse;
    float bphase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    bphase = mix(bphase, smoothstep(0.0, 1.0, bphase), 0.35);
    float bars = SND_BAR_COUNT + bphase;
    float climb = SND_CLIMB, sect = SND_SECTION_GLIDE;
    float drop = smoothstep(0.0, 1.0, SND_IN_DROP);

    // Amethyst, rose, amber, ice.
    vec3 dawn[CC_INKS] = vec3[CC_INKS](
        vec3(0.22, 0.08, 0.92), vec3(0.42, 0.07, 0.96), vec3(0.74, 0.08, 0.80), vec3(1.00, 0.14, 0.52),
        vec3(1.00, 0.28, 0.24), vec3(1.00, 0.50, 0.10), vec3(1.00, 0.76, 0.28), vec3(0.72, 0.90, 0.62),
        vec3(0.20, 0.86, 0.80), vec3(0.04, 0.66, 0.94), vec3(0.06, 0.40, 0.98), vec3(0.14, 0.20, 0.94));
    for (int i = 0; i < CC_INKS; i++) gInk[i] = neonPal(dawn[i], float(i) / float(CC_INKS));
    gInk[CC_INKS] = gInk[0];
    float body = 0.72 + (k3 - 0.5) + 0.025 * bars + 0.08 * sect + 0.05 * SND_CHORD_HUE + 0.20 * drop;
    gTone = body + 0.60 - 0.12 * drop;

    gDrop = drop;
    gWide = (0.85 + 0.75 * k5 + 0.5 * k5 * k5) * (1.0 + 0.06 * sin(0.7 * bars)) + 2.5 * drop;
    gCave = CAVE * (0.85 + 0.3 * k5) + 11.0 * (1.0 - drop) * (1.0 - drop);
    gLong = (0.35 + 1.1 * k4 + 0.35 * k4 * k4) * (0.92 + 0.13 * sin(0.55 * bars) + 0.05 * climb + 0.045 * bass);
    gGen = clamp(1.0 + 3.4 * k1 + uFractal, 1.0, 4.0);
    gTwins = k1;
    gMany = exp2(0.9 * (0.5 - k1));
    gRough = 0.05 + 0.25 * neonChaos();
    gSpars = 0.9 * uSpawn * (1.0 - gDrop);
    gStar = 1.05 * (1.0 + 0.4 * uFrontLayer) * (1.0 + 0.06 * bass - 0.08 * drop);
    float sharp = 0.905 - 0.08 * clamp(uFormula, 0.0, 1.0) - 0.05 * sin(0.4 * bars);
    gPoint = sin(sharp + 0.15); gPointC = cos(sharp + 0.15);
    float lean = 0.62 + 0.10 * sin(0.6 * bars + 1.0) + 0.5 * neonForm();
    gLean = turn(lean);
    gLean2 = turn(0.34 + 0.12 * sin(0.45 * bars) + 0.25 * neonForm());
    gTurn1 = turn(0.12);
    // 84 degrees 33 minutes: the angle of the Japanese twin; the star's second law follows a bar later.
    float open = clamp(0.72 + 0.14 * sin(0.8 * bars) + 0.10 * climb, 0.0, 1.0);
    float open2 = clamp(0.52 + 0.16 * sin(0.6 * bars + 2.0) + 0.16 * climb, 0.0, 1.0);
    open = mix(open, 1.0, drop); open2 = mix(open2, 1.0, drop);
    gSix = clamp(0.25 * climb - 0.35 + 1.2 * drop, 0.0, 1.0);
    gTwinA = turn(-0.7378 * open - 0.03 * snare);
    gTwinB = turn(-0.7378 * open2 - 0.04 * snare);

    // The flight.
    float narrow = clamp(uSceneView.x, 0.42, 1.0), swing = 0.15 + 1.7 * k2;
    float way = 2.45 * bars + 0.10 * uSoundTimeSped.y;
    vec2 mid = course(way);
    vec3 ro = vec3(mid + vec2(0.24 * sin(0.7 * bars), 0.15 + 0.26 * sin(0.5 * bars + 1.0)) * swing * mix(1.0, 0.7, drop), way);
    float ahead = 3.1 + 0.35 * sin(0.43 * bars);
    gHub = vec3(course(way + ahead) + vec2(0.30 * sin(0.9 * bars + 2.0), 0.20 + 0.22 * sin(0.7 * bars)), way + ahead);
    // In the geode we go round the star, between it and the points.
    float az = 0.55 * bars + 0.6, el = 0.45 * swing * sin(0.6 * bars + 0.4);
    ro = mix(ro, gHub + (1.62 + 0.10 * sin(0.8 * bars)) * vec3(sin(az) * cos(el), sin(el), -cos(az) * cos(el)), drop);
    gEye = ro;
    vec3 to = mix(vec3(course(way + 5.0), way + 5.0) + vec3(0.9 * sin(0.9 * bars + 0.5), 0.15 + 0.55 * sin(0.67 * bars + 0.6), 0.0) * swing,
                  gHub + 0.35 * vec3(sin(0.7 * bars), cos(0.6 * bars), sin(0.5 * bars)) * swing, drop);
    vec3 fw = normalize(to - ro);
    float roll = 0.30 * swing * sin(0.41 * bars) + 0.3 * drop * sin(0.6 * bars);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    float focal = uCamFocal * 0.70 * mix(0.8, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.1 * uCamDolly);
    vec3 rd = normalize(mat3(rt, cross(fw, rt), fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);
    mat2 s1 = turn(0.42 * bars), s2 = turn(1.1 + 0.31 * bars);
    gSpin = mat3(s1[0].x, 0.0, s1[0].y, 0.0, 1.0, 0.0, s1[1].x, 0.0, s1[1].y) * mat3(1.0, 0.0, 0.0, 0.0, s2[0].x, s2[0].y, 0.0, s2[1].x, s2[1].y);

    float most = clamp(uSteps * 0.90, 40.0, float(CC_STEPS)), t = 0.03, d = 1.0, last = 0.0, spent = 0.0;
    float gone = 1.0 - sqrt(clamp(kick, 0.0, 1.0)), front = 0.3 + 9.0 * gone;
    float ringOn = kick * min(pulse, 1.5) * smoothstep(0.0, 0.10, kick) * smoothstep(0.0, 0.22, gone);
    float bed = -1.15 - 0.9 * gWide;
    float air = 0.0, wave = 0.0;
    vec3 n = vec3(0.0), hitAt = ro;
    Gem g, at;
    bool hit = false;
    int tap = -1;
    for (float i = 0.0; i < most + 5.0; i++) {
        vec3 e = vec3(0.0), p = ro + rd * t;
        if (tap >= 0) {
            e = 0.5773 * vec3(tap == 0 || tap == 1 ? 1.0 : -1.0, tap == 0 || tap == 2 ? 1.0 : -1.0, tap == 0 || tap == 3 ? 1.0 : -1.0);
            p = hitAt + e * last;
        }
        gPixel = px * t;
        d = field(p, g);
        if (tap >= 0) {
            n += e * d;
            if (++tap > 3) break;
            continue;
        }
        if (d < 0.0006 + 0.5 * px * t) {
            hit = true;
            at = g;
            hitAt = p;
            tap = 0;
            last = 0.0010 + 0.5 * px * t;
            continue;
        }
        if (i >= most || t > 17.0) break;
        float low = p.y - course(p.z).y - bed;
        air += min(d, 0.4) * exp(-1.15 * max(low, 0.0)) * exp(-0.10 * t);
        wave += min(d, 0.3) * exp(-1.4 * (t - front) * (t - front)) * exp(-0.12 * t);
        t += d * 0.86;
        spent = i;
    }
    // Down the gorge the light of the cleft fills the gap: the walls recede into it, near ones dark and far ones pale.
    vec3 fire = ink(gTone + 0.02), soft = mix(fire, vec3(1.0, 0.92, 0.84), 0.30);
    vec3 ahead_ = normalize(vec3(course(way + 11.0), way + 11.0) + vec3(0.0, -0.5, 0.0) - ro);
    vec2 gap = vec2(length((rd - ahead_).xz), rd.y - ahead_.y);
    float glow = exp(-5.0 * gap.x * gap.x - 1.6 * gap.y * gap.y) * smoothstep(-0.2, 0.6, rd.z) * (1.0 - drop);
    vec3 far = heaven(rd, px, 0.5 * bars) * (0.75 + 0.6 * uBackLayer) * (1.0 - 0.6 * glow) + soft * glow * (0.62 + 0.25 * mids);
    vec3 haze = mix(ink(body + 0.06) * 0.16 + fire * 0.05, soft * 0.52, glow);
    vec3 col = far;
    if (hit) {
        n = normalize(n + 1.0e-9);
        vec3 p = hitAt;
        float low = mix(p.y - course(p.z).y - bed, 3.0, drop);
        float own = chance(at.id + 0.5), note = sndChroma(floor(own * 11.99));
        note *= note * awake * min(pulse, 1.6);
        bool star = at.what > 2.5;
        float hue = body + 0.10 * (own - 0.5) + 0.035 * at.gen + (star ? 0.42 : 0.0);
        float facing = clamp(-dot(n, rd), 0.0, 1.0), rim = 0.04 + 0.96 * pow(1.0 - facing, 4.0), w = px * t;
        vec3 heart = gHub - p, toStar = normalize(heart), lamp = normalize(mix(vec3(0.35, 0.80, 0.45), star ? vec3(0.4, 0.7, -0.5) : toStar, star ? 0.0 : drop));
        float nearStar = star ? 0.0 : 1.0 / (1.0 + 1.1 * dot(heart, heart));
        float high = clamp(at.up, 0.0, 1.0);
        // Faces of one crystal are cut at different angles: one shows the lamp, the next the dark.
        float cutAt = 0.5 + 0.5 * sin(6.5 * dot(n, vec3(0.62, 0.31, 0.72)) + 5.0 * dot(n, vec3(-0.45, 0.80, 0.20)) + 6.3 * own);
        float face = 0.10 + 0.90 * smoothstep(0.25, 0.85, cutAt);
        // Inside a face the stone is clear and deep: thick in the middle, thin toward the edges.
        float mid_ = smoothstep(0.0, 0.55, at.edge);
        vec3 stone = ink(hue), pale = mix(ink(hue + 0.10), vec3(1.0), 0.42), core = mix(mix(ink(hue + 0.16), fire, 0.45), vec3(1.0, 0.95, 0.9), 0.22);
        vec3 bent = refract(rd, n, 0.62);
        vec3 deep = flow(bent * vec3(1.6, 2.0, 1.6) + 0.45 * p + 2.0 * own, 0.05);
        col = stone * (0.030 + 0.20 * face * max(dot(n, lamp), 0.0) + 0.06 * face);
        col += (0.55 * deep + 0.10 * stone) * stone * (0.35 + 0.9 * mid_) * (0.35 + 0.65 * face) * (1.0 - rim);
        // The light inside: strongest at the root, where the crystal stands on the lit rock; a note sends it up to the point.
        float inner = exp(-(3.4 - 2.4 * min(note, 1.0)) * high) * (0.35 + 0.65 * mid_);
        col += core * inner * (0.07 + 0.34 * note + (star ? 0.16 : 0.0)) * (0.45 + 0.55 * face);
        // Light from the cleft below, and from the star.
        col += soft * stone * (0.30 + 0.70 * max(-n.y, 0.0)) * exp(-0.95 * max(low, 0.0)) * (1.1 + 0.7 * mids);
        col += mix(ink(hue + 0.46), vec3(1.0), 0.25) * max(dot(n, toStar), 0.0) * nearStar * (0.45 + 1.0 * drop) * face;
        // Older points inside the point.
        float many = 14.0 / at.size, shown = clamp(0.55 * 6.2832 / many / w * 0.35 - 0.3, 0.0, 1.0) * step(at.gen, 0.5);
        col += pale * pow(0.5 + 0.5 * cos(at.zone * many), 10.0) * shown * (0.05 + 0.10 * mids + 0.25 * note) * high;
        // Edges as wide as a pixel at the least, and the fainter for it: no dotted rims.
        float wide = max(0.030, 0.9 * w / at.size), edge = exp(-at.edge * at.edge / (wide * wide)) * 0.030 / wide;
        col += pale * edge * (0.42 + 0.30 * highs + 0.35 * hats);
        // A glint that runs along the faces as we pass.
        vec3 away = reflect(rd, n);
        float slide = fract(0.9 * dot(away, vec3(0.5, 0.6, 0.62)) + 0.55 * at.up + 0.21 * own) - 0.5;
        col += pale * exp(-420.0 * slide * slide) * (0.20 + 0.45 * face) * mid_ * clamp(at.size / w * 0.12, 0.0, 1.0) * (0.62 + 0.3 * hats);
        col += flow(away * 2.0 + 0.2 * p, 0.05) * rim * 0.7 * clamp(at.size / w * 0.15, 0.0, 1.0);
        col += pale * pow(max(dot(away, lamp), 0.0), 50.0) * 0.7;
        // The band of the walls at the height of the melody.
        float level = low - (0.6 + 2.4 * clamp(SND_PITCH_HEIGHT, 0.0, 1.0));
        col += core * exp(-5.0 * level * level) * 0.10 * awake * mids * (star ? 0.0 : 1.0) * (1.0 - drop);
        float ring = t - front;
        col += core * ringOn * exp(-0.45 * ring * ring) * (0.10 + 0.40 * rim + 0.8 * edge);
        // Bare rock between the roots: dark, veined by the light in it.
        if (at.what < 0.5) col = ink(body + 0.04) * 0.16 + 0.75 * flow(p * 1.9, 0.05) * (0.25 + 0.75 * ink(body + 0.10)) + soft * 0.35 * exp(-0.95 * max(low, 0.0)) + core * ringOn * exp(-0.9 * ring * ring) * 0.2;
        // Between the roots it is dark.
        col *= mix(1.0, smoothstep(-0.20, 0.45, at.up), 0.60 * step(at.gen, 0.5) * step(0.5, at.what) * (star ? 0.0 : 1.0));
        col *= 1.0 - 0.40 * clamp(spent / most, 0.0, 1.0);
        float deepness = 1.0 - exp(-pow(max(t - 1.2, 0.0) * mix(0.135, 0.07, drop), 1.6));
        col = mix(col, haze, deepness * (star ? 0.25 : 1.0));
    }
    col += soft * (air * (0.09 + 0.07 * mids) * (1.0 - drop) + wave * ringOn * 0.18);
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.18), 0.0);
    col = col * col * 1.7 / (col + 0.34);
    col = col / (1.0 + 0.30 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(neonFinish(col, 1.55), 1.0);
}
