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

// Chroma Orb: a two-coloured ball that turns itself inside out, without a tear and without a crease.
//
// Fractal family: corrugations of corrugations. In 1957 Stephen Smale proved that a sphere may be turned inside out if it is
// allowed to pass through itself; Bill Thurston showed how: cut it into belts, let every belt make waves, and the waves take up
// all the turning. Here the belts wave, the strands of a belt wave again, the hair lines in a strand wave once more, and
// along every belt the same waves go on, smaller and smaller, into the two poles.
//
// THE BALL is one equation of the fourth degree (coSheet) for the ruled surface that A. and W. Bednorz published in 2017
// ("Analytic sphere eversion using ruled surfaces"), worked out from their parametric formula for this file: its sign tells on
// which side of all the sheets a point lies. One number (gStage) runs from one closed shell through the half-way stage with
// its four lobes, two of either colour, to the other shell, which shows the other colour. coOpen() carries our space, where
// the ball is closed, to the space where that equation is simple. The skin is half glass, so that the inner folds show: one
// family of film colours outside, the other inside. In the bays between the lobes stand four small balls that do the same
// with the colours exchanged, and the ground is the folded wall of a far larger one that holds them all.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       deepens the waves of the belts, and turns the ball inside out
//   kick       a ring that runs from the waist of every ball out to its poles, and over the far wall
//   snare      the cut edges burn
//   mids       run the waves along the belts, and swell the small balls
//   highs      deepen the small waves, and put a glint on the skin
//   notes      twelve belts, twelve pitches: the ones that sound light up
//   pitch      the height of the light
//   build      the ball winds up toward one closed shell, bar by bar, and we rise above it
//   drop       we go in through the skin and stand in a lobe, its walls folding round us
//   section    another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    how hard bass and kick ruffle the belts
//   TEXTURE  plain belts .. waves on waves with a hair line in every fold
//   FLOW     the belts wound one way, straight, or the other way
//   TONE     turns the colours
//   BUILD    a closed ball with calm belts .. belts cut far apart, with deep waves
//   SPACE    the ball seen whole from far off .. a wide look from close by
//
// Morph turns the ball further, Warp winds the belts, Turbulence deepens the waves, Fractal the small ones, Spawn the belts that
// sound, Front layer broadens the belts, Back layer brings up the far wall.
//
// Written from scratch. No code was taken from any published shader.

#define CO_TAU 6.2831853
#define CO_STEPS 150
#define CO_SMALL 0.29

vec3 gInk[12];
float gStage, gOpen, gRuf;     // t, p and q t of the turning
vec4 gA, gB, gC, gE, gH;
vec3 gRun;
vec4 gBelt;           // twist, gap, depth of the waves, depth of the waves on the waves
float gFine;
float gFilm;          // the drift of the colours in the skin
float gInlay;         // how much of the other side's colours runs in the hair lines
float gRingAt, gRingK;
float gPx;
vec3 gPost;           // where the four small balls stand: x aside, y up; z how far they have grown
// what coWorld() met
vec3 gLoc;
vec2 gTurn;           // the ball there: how much larger things are in its own frame, and whether it is one of the small ones

/** The colours of a film: they swing to and fro in the family of that side, never into the other. */
vec3 coFilm(float side, float x) {
    x = abs(fract(x) * 2.0 - 1.0) * 5.0;
    int i = min(int(x), 4), o = side > 0.0 ? 0 : 6;
    return mix(gInk[o + i], gInk[o + i + 1], smoothstep(0.0, 1.0, x - float(i)));
}

/** The numbers of the surface for stage t: its equation, of the fourth degree in height, with the four sheets as its roots. */
void coStage(float t, float q) {
    float p = 1.0 - abs(q * t);
    float w = 1.0 + 2.0 * p * q;
    float t2 = t * t, t3 = t2 * t, t4 = t2 * t2, t5 = t4 * t, t6 = t4 * t2, p2 = p * p, p3 = p2 * p, p4 = p2 * p2, q2 = q * q, q3 = q2 * q;
    float m = p * q;
    gStage = t; gOpen = p; gRuf = q * t;
    gA.x = 0.0625 * t4 * w * w * w * w * (p2 - t2) * (p2 - t2);
    gA.y = -0.25 * t2 * p4 * w * w + t4 * p2 * (0.3125 + m * (0.875 - m * (0.5 + m * (2.5 + m)))) - t6 * (0.1875 + m * (0.875 + m * (1.5 + m * (1.5 + m))));
    gA.z = t2 * p2 * (0.5625 + m * (1.75 + 1.25 * m)) + t4 * (0.140625 + m * (0.4375 + m * (0.0625 - 0.5 * m))) + 0.0625 * t6 * q2;
    gA.w = -0.0625 * q2 * t2 * (4.0 * p2 + t2);
    gB.x = -t3 * p3 * (0.125 + m * (0.75 + m * (1.5 + m))) + t5 * p * (0.25 + m * (1.875 + m * (5.0 + m * (5.5 + 2.0 * m)))) - t5 * t2 * q * (0.125 + 0.5 * m + 0.5 * m * m);
    gB.y = t * p3 * (0.25 + 0.5 * m) - t3 * p * (0.5 + m * (1.625 + m * (0.25 - m))) + t5 * q * (0.25 + m * (0.375 + 0.5 * m));
    gB.z = -0.5 * t * p2 * q + t3 * q * (0.25 * m - 0.125);
    gB.w = 0.25 * t * p;
    gC.x = 0.25 * p4 - t2 * p2 * (0.5 + 0.25 * m) + t4 * (0.046875 - m * (0.5625 + m * (1.25 + m)));
    gC.y = -0.25 * p2 + t2 * (0.5 * m - 0.0625);
    gC.z = -1.5 * t * p3 * w - 0.5 * t3 * p * (1.0 + m);
    gC.w = -0.25 * t * p;
    gE.x = -t * p4 * w + t3 * p2 * (1.875 + m * (5.5 + m * (4.5 + 2.0 * m))) + t5 * (0.5 * m * m - 0.125);
    gE.y = t * p2 * (0.75 + 0.5 * m) + t3 * (0.1875 + m * (0.125 - 0.5 * m));
    gE.z = -0.5 * p3 - t2 * p * (0.875 + 1.5 * m);
    gE.w = 0.5 * t * p2;
    gH.x = 0.5 * t2 * p2 * w * w * (t2 - p2);
    gH.y = -p4 + t2 * p2 * (1.75 + m * (1.5 - m));
    gH.z = 0.25 * p2 + 0.0625 * t2;
    gH.w = p4;
}

/** From our space, where the ball is closed, to the one where its equation is simple; w: how much is magnified there. */
vec4 coOpen(vec3 v) {
    v *= 2.0;
    float l = max(length(v), 1e-5), rho = max(length(v.xy), 1e-5);
    float a = rho / max(l + v.z, 1e-5);
    float w = a * a;
    float r2 = 0.5 * (w * w + w * sqrt(w * w + 4.0));
    float r = sqrt(r2), sc = 1.0 + r2, z = 0.5 * log(l);
    float grow = (1.0 + w) * pow(sc, 1.25) / (2.0 + r2);
    vec3 g = vec3(grow, r * l / rho, 0.5 * sc + abs(z) * r * grow * 2.0);
    return vec4(v.xy * (r / rho), z * sc, length(vec2(max(g.x, g.y), g.z)) * 2.0 / l);
}

/** The surface: its value and slope. Zero on every sheet, and of the other sign on the other side of it. */
vec4 coSheet(vec3 v) {
    float c = v.x * v.x - v.y * v.y, d = 2.0 * v.x * v.y, s = v.x * v.x + v.y * v.y, z = v.z, z2 = z * z, zc = z * c;
    float e = gE.x + s * gE.y + d * gE.z + z2 * gE.w;
    float h = gH.x + s * (gH.y + s * gH.z) + d * (gC.z + s * gC.w);
    float b = gB.x + s * (gB.y + s * gB.z);
    float k = gC.x + s * gC.y + d * gB.w;
    float f = gA.x + s * (gA.y + s * (gA.z + s * gA.w)) + d * (b + d * k) + zc * e + z2 * (h + z2 * gH.w);
    float fs = gA.y + s * (2.0 * gA.z + 3.0 * s * gA.w) + d * (gB.y + 2.0 * s * gB.z + d * gC.y) + zc * gE.y + z2 * (gH.y + 2.0 * s * gH.z + d * gC.w);
    float fd = b + d * (2.0 * k + d * gB.w) + zc * gE.z + z2 * (gC.z + s * gC.w);
    float fz = c * (e + 2.0 * z2 * gE.w) + 2.0 * z * (h + 2.0 * z2 * gH.w);
    return vec4(2.0 * (fs * v.x + fd * v.y + z * e * v.x), 2.0 * (fs * v.y + fd * v.x - z * e * v.y), fz, f);
}

/** Which line of the surface passes here (x: its angle), and how far along it we are (y). */
vec2 coWhere(vec3 v) {
    vec2 e = vec2(1.0, 0.0);
    const vec2 turn = vec2(0.9659258, 0.2588190);
    float best = 1e9;
    vec2 at = e;
    for (int i = 0; i < 24; i++) {
        float s2 = 2.0 * e.x * e.y, c2 = e.x * e.x - e.y * e.y;
        float along = v.x * e.x + v.y * e.y, h = v.y * e.x - v.x * e.y - gOpen * c2;
        float g = along - gOpen * s2 - gStage, dg = h - gOpen * c2;
        float z = v.z - h * (s2 - gRuf) + 0.5 * gStage * c2;
        float dz = (along - 2.0 * gOpen * s2) * (s2 - gRuf) - 2.0 * h * c2 - gStage * s2;
        float far = (g * g + z * z) / (dg * dg + dz * dz + 0.02);
        if (far < best) { best = far; at = e; }
        e = vec2(e.x * turn.x - e.y * turn.y, e.x * turn.y + e.y * turn.x);
    }
    float h = 0.0;
    for (int i = 0; i < 5; i++) {
        float s2 = 2.0 * at.x * at.y, c2 = at.x * at.x - at.y * at.y;
        float along = v.x * at.x + v.y * at.y;
        h = v.y * at.x - v.x * at.y - gOpen * c2;
        float g = along - gOpen * s2 - gStage, dg = h - gOpen * c2;
        float z = v.z - h * (s2 - gRuf) + 0.5 * gStage * c2;
        float dz = (along - 2.0 * gOpen * s2) * (s2 - gRuf) - 2.0 * h * c2 - gStage * s2;
        float a = clamp(-(g * dg + z * dz) / (dg * dg + dz * dz + 1e-5), -0.14, 0.14);
        at = normalize(at + a * vec2(-at.y, at.x));
    }
    return vec2(atan(at.y, at.x), h);
}

/** The ball, and the four small ones that stand in the bays between its lobes and show the other colour. Signed by sides. */
float coWorld(vec3 p) {
    float best = 1e3, sides = 1.0, scale = 1.0;
    for (int k = 0; k < 2; k++) {
        vec4 v = coOpen(p);
        vec4 f = coSheet(v.xyz);
        float d = abs(f.w) / max(length(f.xyz) * v.w, 1e-9) / scale;
        sides *= f.w < 0.0 ? -1.0 : 1.0;
        if (d < best) { best = d; gLoc = p; gTurn = vec2(scale, float(k)); }
        if (k == 1 || gPost.z < 0.02) break;
        float small = CO_SMALL * gPost.z;
        vec3 q = (p - vec3(gPost.x * vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0), gPost.y)) / small;
        scale /= small;
        float off = length(q) - 2.7;
        if (off > 0.0) { best = min(best, off / scale + 0.02); break; }
        p = q.zxy;
    }
    return best * sides;
}

/** The belts: x across them in belts; both slopes, by angle and by height, go to d. */
float coBelt(vec2 q, out vec2 d) {
    float a1 = 5.0 * q.y + gRun.x, a2 = 19.0 * q.y - 2.0 * gRun.y;
    d = vec2(12.0 / CO_TAU, gBelt.x + 5.0 * gBelt.z * cos(a1) + 19.0 * gBelt.w * cos(a2));
    return q.x * 12.0 / CO_TAU + gBelt.x * q.y + gBelt.z * sin(a1) + gBelt.w * sin(a2);
}

/**
 * The skin at one place: belts of five strands, each strand of five hairs, every one of them ruffled along its own waves.
 * w: across the belts; h: along them; pw, ph: how much of either one pixel covers; g: the slope of the relief by w and by h.
 */
vec3 coSkin(float w, float h, float side, float pw, float ph, float c1, float lit, out float line, out vec2 g) {
    float belt = floor(w), f1 = fract(w) - 0.5;
    float r1 = 10.0 * h + 2.0 * gRun.x + 1.57 * belt, r2 = 40.0 * h - 2.0 * gRun.y;
    float g2 = 5.0 * f1 + 0.22 * sin(r2);
    float see2 = smoothstep(0.5, 0.12, 5.0 * pw) * smoothstep(0.9, 0.3, 20.0 * ph) * min(gFine, 1.0);
    float g3 = 5.0 * g2 + 0.25 * sin(3.0 * r2);
    float see3 = smoothstep(0.5, 0.15, 25.0 * pw) * clamp(2.0 * gFine - 1.0, 0.0, 1.0);
    float strand = floor(g2 + 0.5), body = 1.0 - 4.0 * f1 * f1;
    g = vec2(-8.0 * f1 * (0.5 + 0.5 * sin(r1)), 10.0 * body * cos(r1) * smoothstep(1.2, 0.3, 10.0 * ph)) * 0.15 * (0.5 + 2.0 * gBelt.z);
    g += see2 * 0.045 * vec2(5.0, 8.8 * cos(r2)) * sin(CO_TAU * g2);
    line = smoothstep(0.10 + 10.0 * pw, 0.06, 0.5 - abs(fract(g2 + 0.5) - 0.5)) * see2;
    float hair = smoothstep(0.08 + 50.0 * pw, 0.05, 0.5 - abs(fract(g3 + 0.5) - 0.5)) * see3;
    // The film is thick in the folds and thin on the crests, and looks thinner from aside.
    float film = gFilm + 0.55 * c1 + 0.10 * sin(r1) + 0.13 * strand * see2 + 0.06 * sin(CO_TAU * belt / 4.0);
    vec3 c = coFilm(side, film) * (0.05 + 1.05 * lit * lit + 0.30 * lit) * (0.28 + 0.82 * (0.5 + 0.5 * sin(r1)));
    c *= 1.0 - 0.75 * line;
    return mix(c, mix(coFilm(side, film + 0.3), coFilm(-side, film), gInlay) * (0.15 + 1.0 * lit), hair * mix(0.55, 0.85, gInlay));
}

/** The ground: we are inside a far larger ball of the same kind, its folds and belts dim about us. */
vec3 coFar(vec3 d, float ring) {
    // A great slow warp lays the belts of the far wall in folds; there is no pole in sight, only folds within folds.
    vec3 w = d * 1.6;
    for (int i = 0; i < 4; i++) w += 0.50 * sin(w.yzx * (1.3 + 0.55 * float(i)) + vec3(0.0, 1.9, 4.0) + (i == 1 ? -0.09 : 0.11) * gRun.z);
    float fold = 0.5 + 0.5 * sin(2.4 * w.x + 1.1 * w.y), deep = 0.5 + 0.5 * sin(2.1 * w.z - 1.3 * w.x + 1.0);
    vec2 at = vec2(1.25 * w.x + 0.8 * w.z, 0.85 * w.y - 0.5 * w.x), db, g;
    float x = coBelt(at, db), line;
    float px = clamp(max(fwidth(at.x), fwidth(at.y)), 0.0, 0.2);
    // Between two folds we look at the outside of the next one, in the colours of the other side.
    float lip = 1.9 * w.y + 0.8 * w.z, over = sin(lip), wide = clamp(fwidth(lip), 0.001, 0.5);
    float side = over > 0.0 ? 1.0 : -1.0;
    vec3 c = coSkin(x, at.y, side, min(length(db) * px, 1.0), px, 0.3 + 0.6 * deep, 0.20 + 0.70 * fold, line, g);
    float cut = abs(fract(x) - 0.5), pw = length(db) * px;
    c *= clamp(0.75 + 0.35 * g.x + 0.05 * g.y, 0.2, 1.6) * mix(1.0, smoothstep(0.5, 0.44 - pw, cut), 0.8 * smoothstep(0.4, 0.1, pw));
    // The wall sinks away behind the lip of every fold, and the lip itself catches the light.
    c *= 0.30 + 0.70 * smoothstep(0.0, 0.8, side > 0.0 ? over : -over * 0.6);
    c += coFilm(side, gFilm + fold) * (0.10 + 0.55 * smoothstep(0.05 + 2.0 * wide, 0.0, abs(over)) * (0.5 + 1.5 * ring));
    return c * (0.55 + 0.20 * uBackLayer) * (0.55 + 0.65 * fold) * (1.0 + 1.6 * ring);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float highs = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float climb = min(SND_CLIMB, 8.0);
    float drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float shut = (1.0 - exp(-0.35 * climb)) * (1.0 - drop);

    float tone = 0.8 * (k3 - 0.5) + 0.07 * sin(CO_TAU * 0.30 * SND_SECTION_GLIDE) - 0.06 * shut - 0.05 * drop + 0.05 * SND_CHORD_HUE;
    for (int i = 0; i < 12; i++) {
        float x = float(i % 6) / 5.0;
        // Outside: gold, rose, violet. Inside: blue, aqua, sea green.
        float t = tone + (i < 6 ? mix(-0.10, 0.22, x) : mix(0.30, 0.53, x));
        vec3 c = 0.5 + 0.5 * cos(CO_TAU * (vec3(0.0, 0.32, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    // The turning: to and fro through the half-way stage, wound up in the build, held about the half-way stage in the drop.
    float swing = sin(0.24 * clock.x + 0.30 * clock.y + 0.5);
    float stage = mix(0.62 * swing, 0.90, shut);
    stage = mix(stage, 0.22 * sin(0.5 * clock.y + 0.3 * clock.x), clamp(SND_IN_DROP, 0.0, 1.0));
    stage += 0.10 * neonForm() * sin(0.8 * clock.y);
    coStage(clamp(stage, -1.3, 1.3), 0.6666667);

    gRun = vec3(0.5 * clock.y + 0.3 * clock.x, 0.4 * clock.y + 0.3 * clock.z, clock.x + 0.7 * clock.y);
    gFilm = 0.05 * clock.x + 0.07 * clock.y;
    float wave = mix(0.6, 1.5, k4) * (0.55 + 0.8 * pulse * bass) + 0.4 * neonChaos();
    gBelt = vec4(mix(-3.5, 3.5, k2) + 0.4 * neonFlow(), clamp(mix(0.05, 0.50, k4) * mix(0.8, 1.7, drop) - 0.10 * uFrontLayer, 0.02, 0.7), 0.24 * wave, 0.07 * wave * (1.0 + 0.6 * highs) * mix(0.2, 1.8, k1) * (1.0 + 0.5 * uFractal));
    gFine = smoothstep(0.0, 0.5, k1) * (1.0 + 0.4 * uFractal);
    gInlay = mix(0.30, 0.90, drop);
    gRingAt = 4.0 * (1.0 - sqrt(kick));
    gRingK = pulse * smoothstep(0.02, 0.35, kick);

    // The ball grows and sinks as it turns: the eye keeps its distance and its height.
    float size = abs(gStage), middle = 0.02 + 0.33 * cos(2.9 * size - 1.2);
    size = 0.95 + 0.42 * exp(-4.5 * (size - 0.65) * (size - 0.65));
    gPost = vec3(0.92 * size, middle - 0.25, mix(0.80, 1.05, mids) * (0.85 + 0.35 * shut));
    // It looks at the long side: the ball lies along one axis before it turns, and along the other after.
    float round_ = 0.785 - 0.90 * stage / (0.30 + abs(stage)) + 0.45 * sin(0.14 * clock.x + 0.16 * clock.y + 0.6);
    float tilt = mix(1.10 + 0.22 * sin(0.17 * clock.x + 0.21 * clock.y + 0.8), 1.32, shut);
    float away = size * mix(1.25, 0.75, k5) * mix(3.0 - 0.2 * swing, 2.7, shut);
    vec3 ro = away * vec3(cos(round_) * cos(tilt), sin(round_) * cos(tilt), sin(tilt)) + vec3(0.0, 0.0, middle);
    vec3 to = vec3(0.0, 0.0, middle);
    // In the drop we go in through the skin, and stand in one of the lobes.
    float in_ = 0.45 * sin(0.22 * clock.y + 0.4);
    ro = mix(ro, vec3(0.85 + 0.12 * cos(2.0 * in_), 0.30 + 0.35 * in_, 0.32 + 0.12 * sin(3.0 * in_)), drop);
    to = mix(to, vec3(-0.5, 0.45 * sin(0.3 * clock.x), 0.05), drop);
    vec3 fw = normalize(to - ro);
    float bank = 0.25 * sin(0.17 * clock.x) - 0.5;
    vec3 rt = normalize(cross(fw, vec3(sin(bank) * sin(round_), -sin(bank) * cos(round_), cos(bank))));
    vec3 up = cross(rt, fw);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(1.10, 0.70, drop) * mix(1.05, 0.95, k5) * mix(0.72, 1.0, narrow) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    gPx = 1.5 / (uResolution.y * max(focal, 0.2));
    float pitch = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.6 * rt + (0.4 + pitch) * up - 0.55 * fw);

    // One walk along the ray. At every sheet: draw together on it, look about for its slope, lay its glass over what
    // is behind, and go on through it.
    float t = 0.04, was = 0.04, f0 = 0.0, hi = 0.0, fhi = 0.0;
    int tight = 0, sheets = 0;
    float through = 1.0;
    vec3 col = vec3(0.0);
    vec3 loc = vec3(0.0);
    vec2 turn = vec2(1.0, 0.0);
    mat3 jac = mat3(0.0);
    vec3 here = vec3(0.0);
    int most = int(clamp(uSteps * 1.3, 50.0, float(CO_STEPS)));
    for (int i = min(int(uLife), 0); i < CO_STEPS; i++) {
        float f = coWorld(ro + rd * t);
        if (tight > 0) {
            if (f * f0 < 0.0) { hi = t; fhi = f; loc = gLoc; turn = gTurn; } else { was = t; f0 = f; }
            if (--tight > 0) { t = was + (hi - was) * clamp(f0 / (f0 - fhi), 0.03, 0.97); continue; }
            t = hi;
            // The small balls lie on their side, and everything is reckoned in the ball's own frame.
            vec3 way = turn.y > 0.5 ? rd.zxy : rd, lamp = turn.y > 0.5 ? key.zxy : key;
            float e = max(gPx * t * turn.x, 0.0008);
            jac = mat3(0.0);
            for (int k = 0; k < 4; k++) {
                vec3 o = 0.5773 * (2.0 * vec3(float(((k + 3) >> 1) & 1), float((k >> 1) & 1), float(k & 1)) - 1.0);
                vec3 x = coOpen(loc + o * e).xyz;
                jac += mat3(x * o.x, x * o.y, x * o.z) * (0.75 / e);
                here = k == 0 ? x : here + x;
            }
            here *= 0.25;
            vec2 q = coWhere(here);
            vec2 at = vec2(q.x, asinh(q.y)), db;
            float w = coBelt(at, db);
            float cut = 0.5 - abs(fract(w) - 0.5);
            // Close to the eye the belts draw apart and let us through.
            float gap = 0.5 * mix(1.0, gBelt.y * smoothstep(0.45, 1.15, length(loc)), smoothstep(0.03, 0.20, t));
            if (cut > gap) {
                vec2 ev = vec2(cos(q.x), sin(q.x));
                float s2 = 2.0 * ev.x * ev.y, c2 = ev.x * ev.x - ev.y * ev.y, h = q.y;
                vec3 sh = vec3(-ev.y, ev.x, s2 - gRuf);
                vec2 a = vec2(gOpen * c2 - h, gStage - gOpen * s2);
                vec3 sp = vec3(ev * a.x + vec2(-ev.y, ev.x) * a.y, 2.0 * h * c2 + gStage * s2);
                vec3 nn = cross(sp, sh);
                float big = max(dot(nn, nn), 1e-4);
                vec3 n = normalize(nn * jac + 1e-6);
                float face = dot(n, way) < 0.0 ? 1.0 : -1.0;
                float side = turn.y == 1.0 ? -face : face;
                vec3 slopeW = (cross(sh, nn) / big) * jac, slopeH = (cross(nn, sp) / (big * sqrt(1.0 + h * h))) * jac;
                slopeW = slopeW * db.x + slopeH * db.y;
                n *= face;
                float c1 = max(-dot(n, way), 0.0);
                float foot = gPx * t * turn.x / max(c1, 0.15);
                float pw = clamp(length(slopeW) * foot, 0.0, 1.0), ph = clamp(length(slopeH) * foot, 0.0, 1.0);
                float line;
                vec2 g;
                // The relief first tilts the skin, then the skin is lit: the light of the smooth ball stands in for the first.
                float ring = gRingK * exp(-3.0 * (abs(at.y) - gRingAt) * (abs(at.y) - gRingAt));
                vec3 c = coSkin(w, at.y, side, pw, ph, c1, 1.0, line, g);
                vec3 dh = slopeW * g.x + slopeH * g.y;
                n = normalize(n - (dh - n * dot(n, dh)) / (1.0 + 0.25 * length(dh)));
                c1 = clamp(-dot(n, way), 0.0, 1.0);
                float lit = max(dot(n, lamp), 0.0), fr = pow(1.0 - c1, 3.0);
                float note = sndChroma(mod(floor(w), 12.0)) * live;
                vec3 sheen = coFilm(side, gFilm + 0.9 * c1 + 0.2);
                c *= 0.10 + 0.75 * lit + 0.35 * lit * lit;
                c += sheen * (0.10 + 0.75 * fr);
                c += sheen * note * note * (0.5 + clamp(uSpawn, 0.0, 1.0));
                c += mix(sheen, vec3(1.0, 0.97, 0.92), 0.5) * pow(max(dot(reflect(way, n), lamp), 0.0), 40.0) * (0.6 + 0.9 * hat);
                float rim = smoothstep(0.05 + 1.2 * min(pw, 0.05), 0.0, (cut - gap) / (0.5 - gap + 1e-4)) * smoothstep(0.3, 0.05, pw);
                c = mix(c, coFilm(-side, gFilm + c1) * (0.6 + 0.7 * snare + 1.5 * ring), rim * 0.85);
                c *= (1.0 + 0.9 * ring) * (0.45 + 0.55 * smoothstep(0.1, 0.9, length(loc)));
                // Half glass: clear where we look straight through, dense at the limb, along the lines and at the cut.
                float dense = clamp(mix(mix(0.50, 0.88, drop), 0.96, fr) + 0.45 * line + 0.4 * rim + 0.25 * ring, 0.0, 1.0) * smoothstep(0.02, 0.10, t);
                // Where all the belts run together into a pole there is little left to see: clear glass.
                dense *= 1.0 - smoothstep(1.5, 2.6, abs(at.y));
                col += through * dense * c;
                through *= 1.0 - dense;
            }
            if (through < 0.05 || ++sheets >= 7) break;
            t = hi + max(0.003, 1.5 * gPx * t); f0 = 0.0; was = t;
            continue;
        }
        if (abs(f) < 0.3 * gPx * t && f * f0 >= 0.0 && t > was) {
            // Where two sheets cross, the sign may turn twice in one step: near enough is a hit.
            hi = t; was = t; fhi = -f; f0 = f; loc = gLoc; turn = gTurn; tight = 1;
            continue;
        }
        if (f * f0 < 0.0) {
            hi = t; fhi = f; loc = gLoc; turn = gTurn; tight = 3;
            t = was + (hi - was) * clamp(f0 / (f0 - fhi), 0.03, 0.97);
            continue;
        }
        f0 = f; was = t;
        if (i >= most || t > 7.0) break;
        t += clamp(0.85 * abs(f), 0.8 * gPx * t + 0.002, 0.5);
    }
    float far_ = gRingK * exp(-9.0 * (rd.z - 1.0 + 0.5 * gRingAt) * (rd.z - 1.0 + 0.5 * gRingAt));
    col += through * coFar(rd, far_);
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.7 * neonGlow()), 1.0);
}
