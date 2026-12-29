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

// Shard Spires: a sky full of floating mountains, each spire a heap of spires half its size, and each hanging on downward in
// the same way.
//
// Fractal family: Takagi's landscape. Put a pyramid on a triangle; put pyramids half as wide on the four halves of it, some
// part as high; and so on down. How high that part is decides everything: at a quarter the heap comes out round, a dome with
// not one corner in it, at a half it is Takagi's curve, everywhere a crest and nowhere smooth, above that it is needles. That
// number is what glides here, and each mountain has its own.
//
// Music: a mountain is a note, and stands higher and lights up while its note sounds. The lows raise the great spires, the
// highs the small ones on them; the mids drive the light along the valleys; the kick is a ring that goes out over the whole
// range; the snare splits every mountain a little along its triangles; the hats glint on the tips. Each bar of the build makes the
// range rougher and higher; on the drop the range closes round into a star of twenty spires, in a hollow whose spires stand
// inward, and we go round between the two.
//
// Morph twists the mountains, Formula rounds them, Warp bends the sky, Turbulence makes the mountains bob, Spawn fills the sky,
// Fractal adds finer spires, Front layer is the size of the mountains, Back layer the light of the sky, Soft shadows the dark in
// the valleys, Escape colour the way from the hue of the foot to that of the tip.
// The knobs: 0 PULSE how far the notes lift them; 1 TEXTURE from domes to needles; 2 FLOW the speed; 3 TONE the hues; 4 BUILD how
// high they stand; 5 SPACE how near.
//
// Cost: one march, five octaves to a step, by the slope's own distance. Own code.

#define SI_TAU 6.2831853
#define SI_INKS 12
#define SI_STEPS 96

vec3 gInk[SI_INKS + 1];
float gPx, gTone, gWide, gHats, gKick, gRing, gAwake, gRough, gSharp, gTall, gRound, gSplit, gDrop, gSize, gStorey, gBob, gFull, gLift, gFine, gDark, gTwist, gBend, gBassy, gHighs;
int gOct;
float gPix;       // a pixel, in heights of the triangle we are on
vec3 gTime, gEye, gHub;       // where the middle of the star is
float gBars;
mat3 gSpin;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float chance(float n) { return fract(sin(n * 127.1 + 3.7) * 4375.5453); }
float chance3(vec3 n) { return fract(sin(dot(n, vec3(127.1, 311.7, 74.7)) + 1.3) * 4375.5453); }

/** The heap over a triangle: b the three distances from its sides, in its heights; w how high each next generation is. 0..1. */
float heap(vec3 b, float w, out vec3 g) {
    float sum = 0.0, a = 1.0, all = 0.0, s = 1.0;
    g = vec3(0.0);
    for (int i = 0; i < gOct; i++) {
        vec3 f = fract(b), m = 0.5 - abs(f - 0.5), up = vec3(f.x < 0.5 ? 1.0 : -1.0, f.y < 0.5 ? 1.0 : -1.0, f.z < 0.5 ? 1.0 : -1.0);
        float v = min(m.x, min(m.y, m.z)), seen = clamp(mix(0.075, 0.040, gDrop) / (s * gPix) - 0.35, 0.0, 1.0);
        vec3 d = v == m.x ? vec3(up.x, 0.0, 0.0) : (v == m.y ? vec3(0.0, up.y, 0.0) : vec3(0.0, 0.0, up.z));
        // The round one: all three distances multiplied.
        float r = 9.0 * m.x * m.y * m.z;
        vec3 dr = 9.0 * up * vec3(m.y * m.z, m.z * m.x, m.x * m.y);
        sum += seen * a * mix(v, r, gRound);
        g += seen * a * s * mix(d, dr, gRound);
        all += a;
        a *= w;
        s *= 2.0;
        b *= 2.0;
    }
    float n = 3.0 / all;
    g *= n;
    return sum * n;
}

const vec3 SIDE1 = vec3(0.0, 0.0, 1.0);
const vec3 SIDE2 = vec3(0.8660254, 0.0, -0.5);
const vec3 SIDE3 = vec3(-0.8660254, 0.0, -0.5);

struct Place { vec3 b; vec3 id; float own; float high; float level; float seam; float under; vec3 n; };

/** The range: mountains on triangles, storey over storey. How far, and (deep) where on them. wall: how far we may go at most. */
float range(vec3 p, vec3 rd, out Place at, out float wall) {
    float storey = floor(p.y / gStorey + 0.5);
    float y = p.y - storey * gStorey;
    vec2 q2 = p.xz + storey * vec2(1.7, 0.9) * gSize;
    vec3 q = vec3(q2.x, 0.0, q2.y) / gSize;
    // The coasts wind: no straight lane runs between two rows of mountains.
    q.xz += 0.17 * sin(1.9 * q.zx + vec2(1.3, 0.4) * storey) + 0.05 * sin(5.3 * q.zx + 2.0);
    vec3 b = vec3(dot(q, SIDE1), dot(q, SIDE2), dot(q, SIDE3));
    vec3 db = vec3(dot(rd, SIDE1), dot(rd, SIDE2), dot(rd, SIDE3)) / gSize;
    vec3 fl = floor(b);
    vec3 togo = (mix(fl, fl + 1.0, step(0.0, db)) - b) / (abs(db) + 1.0e-4) * sign(db);
    wall = min(min(togo.x, togo.y), togo.z);
    wall = max(min(0.75 * wall, (0.5 * gStorey - y * sign(rd.y)) / (abs(rd.y) + 1.0e-4)), 0.0) + 0.02;
    at.id = fl + 0.5 + vec3(7.0, 3.0, 5.0) * storey;
    vec3 f = b - fl;
    vec3 mid = fl + (f.x + f.y + f.z > 1.5 ? 0.6666667 : 0.3333333);
    vec3 c = (SIDE1 * mid.x + SIDE2 * mid.y + SIDE3 * mid.z) * 0.6666667 * gSize;
    c.xz -= storey * vec2(1.7, 0.9) * gSize;
    c.y = storey * gStorey;
    float h1 = chance3(at.id), h2 = fract(h1 * 17.31), h3 = fract(h1 * 91.7);
    at.own = h1;
    // One that we come near draws in, and lets us by.
    vec3 e = c - gEye;
    float by = smoothstep(0.55, 1.25, length(vec3(e.x, 0.70 * e.y, e.z)) / gSize);
    float there = smoothstep(0.0, 0.06, gFull - h2) * by * (1.0 - gDrop);
    float lift = (h3 - 0.5) * 0.30 * gStorey + gBob * sin(0.6 * gBars + 6.3 * h1) + 0.10 * gSize * sin(dot(p.xz - c.xz, vec2(1.1, 0.7)) / gSize * 1.6 + 6.0 * h2);
    y -= lift;
    float note = sndChroma(floor(h1 * 11.99));
    note *= note * gAwake;
    float w = clamp(gRough + 0.16 * (h2 - 0.5) + 0.10 * (y > 0.0 ? 0.0 : 1.0) + 0.10 * (gHighs - 0.4), 0.22, 0.74);
    vec3 g;
    float t = heap(b, w, g);
    at.b = b;
    at.level = 0.19 + 0.10 * gSplit;
    float x = t - at.level;
    // One that is not wholly there is cut back to the middle of its triangle, in one piece.
    vec3 m = 0.5 - abs(f - 0.5);
    float in_ = min(m.x, min(m.y, m.z)), left = 3.0 * in_ - 1.05 * (1.0 - there) + there;
    if (left < x) {
        x = left;
        g = 3.0 * (m.x == in_ ? vec3(f.x < 0.5 ? 1.0 : -1.0, 0.0, 0.0) : (m.y == in_ ? vec3(0.0, f.y < 0.5 ? 1.0 : -1.0, 0.0) : vec3(0.0, 0.0, f.z < 0.5 ? 1.0 : -1.0)));
    }
    float tall = gSize * gTall * (0.55 + 0.75 * h3) * (1.0 + gLift * note) * (y > 0.0 ? 1.0 : 0.72);
    tall = min(tall, 0.5 * gStorey - 0.1 - lift * (y > 0.0 ? 1.0 : -1.0));      // it ends below the next storey

    float ax = max(abs(x), 0.02);
    float pw = pow(ax, gSharp - 1.0) * tall;
    float h = pw * ax * sign(x);
    vec3 slope = (SIDE1 * g.x + SIDE2 * g.y + SIDE3 * g.z) * pw * gSharp / gSize;
    float side = y > 0.0 ? 1.0 : -1.0;
    at.n = vec3(-slope.x, side, -slope.z);
    float len = length(at.n);
    at.n /= len;
    at.high = clamp(t, 0.0, 1.0);
    at.seam = abs(y) / gSize;
    at.under = y > 0.0 ? 0.0 : 1.0;
    return (abs(y) - h) / len;
}

/** The star and the hollow about it: the same heaps on the twenty triangles of an icosahedron. */
float star(vec3 p0, out Place at) {
    const float G = 1.6180340, I = 0.6180340;
    vec3 p = p0 * gSpin;
    float r = length(p);
    vec3 d = p / max(r, 1.0e-4), s = vec3(d.x < 0.0 ? -1.0 : 1.0, d.y < 0.0 ? -1.0 : 1.0, d.z < 0.0 ? -1.0 : 1.0);
    d = abs(d);
    vec4 near = vec4(d.x + d.y + d.z, G * d.y + I * d.z, I * d.x + G * d.z, G * d.x + I * d.y);
    float m = max(max(near.x, near.y), max(near.z, near.w));
    vec3 v0, v1, v2;
    if (m == near.x) { v0 = vec3(0.0, 1.0, G); v1 = vec3(1.0, G, 0.0); v2 = vec3(G, 0.0, 1.0); at.id = s; }
    else if (m == near.y) { v0 = vec3(0.0, 1.0, G); v1 = vec3(1.0, G, 0.0); v2 = vec3(-1.0, G, 0.0); at.id = vec3(3.0, s.y, s.z); }
    else if (m == near.z) { v0 = vec3(G, 0.0, 1.0); v1 = vec3(0.0, 1.0, G); v2 = vec3(0.0, -1.0, G); at.id = vec3(s.x, 3.0, s.z); }
    else { v0 = vec3(1.0, G, 0.0); v1 = vec3(G, 0.0, 1.0); v2 = vec3(G, 0.0, -1.0); at.id = vec3(s.x, s.y, 3.0); }
    vec3 w0 = cross(v1, v2), w1 = cross(v2, v0), w2 = cross(v0, v1);
    float o = sign(dot(w0, v0));
    w0 *= o; w1 *= o; w2 *= o;
    vec3 ws = w0 + w1 + w2;
    float under = 1.0 / dot(d, ws);
    vec3 b = vec3(dot(d, w0), dot(d, w1), dot(d, w2)) * under;
    float level = log(r / 1.42);                            // 0 on the ball half-way between the two
    bool hollow = level > 0.0;
    vec3 face = normalize(v0 + v1 + v2) * s;
    if (hollow) at.id += 9.0;
    float h1 = chance3(at.id), h2 = fract(h1 * 17.31);
    at.own = h1;
    float note = sndChroma(floor(h1 * 11.99));
    note *= note * gAwake;
    float w = clamp(gRough + 0.10 * (h2 - 0.5) + 0.05 * (gHighs - 0.4), 0.22, 0.74);
    vec3 g;
    float t = heap(hollow ? b * 2.0 : b, w, g);
    if (hollow) g *= 2.0;
    at.b = hollow ? b * 2.0 : b;
    at.level = 0.0;
    at.under = hollow ? 1.0 : 0.0;
    at.high = clamp(t, 0.0, 1.0);
    float to = dot(face, normalize(gEye - gHub) * gSpin);
    float by = 1.0 - (hollow ? 0.92 : 0.45) * smoothstep(0.45, 0.92, to);          // those that point at us are shorter
    float tall = (hollow ? 0.66 : 0.98) * (0.75 + 0.35 * h2) * (0.8 + 0.2 * gTall) * (1.0 + gLift * note) * by;
    float ax = max(t, 0.02);
    float pw = pow(ax, gSharp - 1.0) * tall;
    float h = pw * ax;
    vec3 gb = (w0 * g.x + w1 * g.y + w2 * g.z - ws * dot(b, g)) * under * s;
    vec3 out_ = d * s;
    vec3 slope = (gb - out_ * dot(gb, out_)) * pw * gSharp;
    vec3 n = hollow ? -out_ - slope : out_ - slope;
    float len = length(n);
    at.n = gSpin * (n / len);
    float foot = hollow ? 0.95 + 1.6 * (1.0 - gDrop) : -1.05 - 2.0 * (1.0 - gDrop);
    at.seam = 0.04 + 0.42 * h;
    return r * (hollow ? foot - h - level : level - foot - h) / len;
}

float scene(vec3 p, vec3 rd, out Place at, out float wall) {
    wall = 1.0e3;
    float dist = length(p - gEye);
    gPix = gPx * dist / gSize;
    if (gDrop <= 0.0) return range(p, rd, at, wall);
    Place other;
    gPix = gPx * dist / max(length(p - gHub), 0.2);
    float b = star(p - gHub, at);
    gPix = gPx * dist / gSize;
    if (gDrop >= 1.0) return b;
    // On the way over the mountains shrink to nothing while the star grows out of its middle and the hollow draws in.
    float a = range(p, rd, other, wall);
    if (a < b) { at = other; return a; }
    return b;
}

/** The sky: far ranges, each one line of the same heaps, standing up and hanging down, in a slow marbled light. */
vec3 sky(vec3 d, float px) {
    vec3 a = d * 1.9;
    a += (0.5 + 0.6 * gBend) * sin(a.yzx * 1.6 + vec3(0.13, 0.11, 0.09) * gTime.x);
    a += 0.40 * sin(a.zxy * 2.7 - vec3(0.10, 0.12, 0.14) * gTime.y + 1.0);
    float v = sin(a.x + 0.8 * a.y) + sin(1.3 * a.z - 0.7 * a.x);
    float x = abs(fract(0.75 * v) - 0.5) * 2.0;
    vec3 c = ink(gTone + 0.42 + 0.09 * v) * (0.28 + 0.46 * x * x) + ink(gTone + 0.58 + 0.06 * v) * 0.6 * smoothstep(0.90, 0.99, x);
    c *= 0.45 + 0.55 * (0.5 + 0.5 * sin(a.y * 1.3 + a.z));
    float az = atan(d.x, d.z) / SI_TAU, el = d.y / max(length(d.xz), 0.15);
    for (int i = 0; i < 3; i++) {
        float f = float(i), u = az * (6.0 + 3.0 * f) + 0.02 * gBars * (f + 1.0) + 0.37 * f, h = 0.0, w = 1.0, s = 1.0;
        for (int j = 0; j < 6; j++) { h += w * abs(fract(u * s) - 0.5) * 2.0; w *= mix(0.34, 0.60, gRough * 1.2); s *= 2.0; }
        h = 0.10 + (0.34 - 0.07 * f) * h * (0.6 + 0.4 * sin(u * 1.7 + f));
        float e = abs(el) - h * (1.0 - 0.25 * step(el, 0.0));
        float edge = exp(-abs(e) * 38.0) + 0.30 * smoothstep(0.0, -0.5, e);
        c = mix(c, c * 0.45, smoothstep(px, -px, e) * 0.6);
        c += ink(gTone + 0.66 + gWide * f + 0.12 * h) * edge * (0.16 + 0.12 * f) * (0.8 + 0.4 * gBassy);
    }
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    gAwake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0), k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0);
    float pulse = 2.4 * k0 * (0.4 + 1.2 * k0);
    float kick = min(neonKick(), 1.0) * gAwake;
    gKick = kick * min(pulse, 1.6) * smoothstep(0.0, 0.10, kick);
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * gAwake;
    gBassy = (1.0 - 0.5 * smoothstep(0.0, 1.0, SND_IN_DROP)) * clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * gAwake;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * gAwake;
    gHighs = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.3) * gAwake * min(pulse, 1.5);
    gHats = min(neonSparkle(), 1.0);
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.4);
    gBars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB, sect = SND_SECTION_GLIDE;
    gDrop = smoothstep(0.0, 0.55, SND_IN_DROP);
    gRing = 0.3 + mix(16.0, 5.0, gDrop) * (1.0 - sqrt(clamp(kick, 0.0, 1.0)));
    gKick *= 1.0 - 0.60 * gDrop;
    gTime = uSoundTimeSped * (0.4 + 1.2 * k2);

    vec3 dawn[SI_INKS] = vec3[SI_INKS](
        vec3(0.16, 0.05, 0.62), vec3(0.42, 0.04, 0.84), vec3(0.78, 0.03, 0.78), vec3(1.00, 0.06, 0.46),
        vec3(1.00, 0.22, 0.14), vec3(1.00, 0.52, 0.06), vec3(1.00, 0.82, 0.16), vec3(0.56, 0.94, 0.30),
        vec3(0.08, 0.88, 0.58), vec3(0.00, 0.74, 0.88), vec3(0.02, 0.42, 0.94), vec3(0.06, 0.16, 0.82));
    for (int i = 0; i < SI_INKS; i++) gInk[i] = neonPal(dawn[i], float(i) / float(SI_INKS));
    gInk[SI_INKS] = gInk[0];
    gTone = 0.02 + 0.66 * (k3 - 0.5) + 0.035 * gBars + 0.05 * sect + 0.06 * SND_CHORD_HUE + 0.40 * gDrop;
    gWide = 0.07 + 0.09 * uEscapeColor;
    gDark = clamp(uShadow, 0.0, 1.0);
    gBend = neonFlow();

    // How rough: from domes to needles and back in eight bars; the build drives it to the needles.
    float glide = 0.5 - 0.5 * cos(SI_TAU * 0.125 * (gBars - 2.3));
    gRough = clamp(0.25 + 0.20 * glide * (1.0 - gDrop) + 0.03 * climb + 0.13 * gDrop + 0.40 * (k1 - 0.5), 0.22, 0.70);
    gSharp = clamp(1.05 + 0.55 * glide * (1.0 - gDrop) + 0.10 * climb + 0.25 * gDrop + 1.0 * (k1 - 0.5), 0.7, 2.4);
    gRound = clamp(uFormula + 0.55 * (1.0 - glide) * (1.0 - gDrop) * (1.0 - clamp(0.4 * climb, 0.0, 1.0)) - 0.6 * (k1 - 0.5), 0.0, 1.0);
    gTall = (0.40 + 0.80 * k0 + 0.12 * climb + 0.25 * gBassy * pulse) * (0.30 + 0.90 * k4 + 1.0 * k4 * k4);
    gLift = 0.8 * pulse;
    gSplit = snare * pulse;
    gBob = 0.12 + 0.5 * neonChaos();
    gFull = 0.58 + 0.5 * min(k4 - 0.5, 0.0) + 0.5 * uSpawn + 0.05 * climb;
    gSize = 3.8 * (1.0 + 0.3 * uFrontLayer);
    gStorey = 8.6 * (1.0 + 1.2 * max(k4 - 0.5, 0.0)) * (1.0 + 0.3 * uFrontLayer);
    gOct = clamp(5 + int(uFractal * 2.0 + 0.5), 3, 7);

    // Where we stand: gliding through the range; on the drop, going round between the star and the hollow.
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float way = 1.55 * gBars * (0.6 + 0.8 * k2) + 0.20 * gTime.y;
    float near = exp2(-1.6 * neonKnob(5));
    vec3 ro = vec3(1.5 * sin(0.27 * way), 2.0 + 0.9 * sin(0.61 * gBars), way);
    float yaw = 0.42 * sin(0.27 * way + 1.2) + 0.25 * sin(0.8 * gBars), pitch = -0.24 - 0.16 * sin(0.61 * gBars + 0.6);
    vec3 fw = normalize(vec3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)));
    float focal = uCamFocal * mix(0.95, 1.0, gDrop) / near * mix(0.8, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.1 * uCamDolly);
    float o = 0.55 * gBars * (0.6 + 0.8 * k2) + 0.10 * gTime.y, l = 0.45 * sin(0.5 * gBars + 0.5);
    vec3 eye2 = vec3(sin(o) * cos(l), sin(l), cos(o) * cos(l));
    vec3 fw2 = normalize(-eye2 + 0.32 * normalize(cross(eye2, vec3(0.2, 1.0, 0.0))) * sin(0.4 * gBars));
    gHub = vec3(0.0, 0.0, way * (1.0 - gDrop));
    if (gDrop > 0.0) {
        ro = mix(ro - vec3(0.0, 0.0, way), eye2 * (2.05 + 0.40 * sin(0.9 * gBars + 1.0)), gDrop) + gHub;
        fw = normalize(mix(fw, fw2, gDrop) + 1.0e-4);
    }
    float roll = 0.16 * sin(0.43 * gBars);
    vec3 rt = normalize(cross(fw, vec3(sin(roll), cos(roll), 0.0)));
    mat3 eye = mat3(rt, cross(rt, fw), fw);
    vec3 rd = normalize(eye * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);
    gEye = ro;
    gPx = px;
    mat2 s1 = turn(0.31 * gBars + 0.05 * gTime.x), s2 = turn(0.23 * gBars);
    gSpin = mat3(s1[0].x, 0.0, s1[0].y, 0.0, 1.0, 0.0, s1[1].x, 0.0, s1[1].y) * mat3(1.0, 0.0, 0.0, 0.0, s2[0].x, s2[0].y, 0.0, s2[1].x, s2[1].y);

    float most = clamp(uSteps * 0.8, 36.0, float(SI_STEPS)), reach = mix(27.0, 9.0, gDrop * gDrop);
    float t = 0.05;
    float wall, d = 1.0, glow = 0.0;
    Place at;
    bool hit = false;
    for (float i = 0.0; i < most; i++) {
        vec3 p = ro + rd * t;
        d = scene(p, rd, at, wall);
        if (d < 0.7 * px * t + 0.0008) { hit = true; break; }
        glow += min(d, 0.3) * exp(-d * 7.0) * exp(-0.10 * t);
        t += min(d * 0.62, wall);
        if (t > reach) break;
    }
    // Out of steps at a slope seen edge on: near enough.
    if (!hit && t < reach && d < 0.02 * t) hit = true;
    vec3 far = sky(rd, px) * (0.8 + 0.7 * uBackLayer);
    vec3 heart = ink(gTone + 0.22 + 0.33 * gDrop);
    vec3 col = far;
    if (hit) {
        vec3 p = ro + rd * t, n = at.n;
        // Spires and stalactites are of two families of hue, and every mountain has its place in its own.
        float hue = gTone + (0.10 + gWide) * 3.0 * (at.own - 0.5) + mix(0.0, 0.42, at.under) + (0.16 + 0.24 * uEscapeColor) * at.high;
        float note = sndChroma(floor(at.own * 11.99));
        note *= note * gAwake;
        vec3 lamp = normalize(mix(vec3(0.5, 0.65, -0.45), gHub - p, gDrop));
        float lit = max(dot(n, lamp), 0.0), back = 0.5 - 0.5 * dot(n, lamp);
        float facing = min(abs(dot(n, rd)), 1.0), f = 0.05 + 0.95 * pow(1.0 - facing, 4.0);
        // Ridges and valleys of each generation, the great ones bright and the small ones fine.
        float lines = 0.0, valley = 0.0, w = px * t / gSize * mix(1.0, 1.2, gDrop) / max(facing, 0.25);
        vec3 b = at.b;
        float s = 1.0, tint = 0.0;
        for (int i = 0; i < gOct; i++) {
            vec3 m = 0.5 - abs(fract(b) - 0.5);
            float lo = min(m.x, min(m.y, m.z)), hi = max(m.x, max(m.y, m.z)), md = m.x + m.y + m.z - lo - hi;
            float seen = clamp(0.05 / (s * w) - 0.4, 0.0, 1.0), gen = 1.0 / (1.0 + 0.8 * float(i));
            lines += (1.0 - smoothstep(0.5 * w, 1.8 * w + 0.002 / s, (md - lo) / s * 0.7)) * seen * gen;
            valley = max(valley, exp(-lo * 16.0) * gen * seen);
            tint += (fract(dot(floor(b), vec3(0.37, 0.71, 0.13))) - 0.5) * gen * 0.5;
            b *= 2.0;
            s *= 2.0;
        }
        // Cut glass: each facet of each generation has a tone of its own, and it turns over as we go by.
        float tone = 0.5 + 0.5 * sin(6.0 * dot(n, lamp) + 7.0 * dot(rd, n) + 5.0 * tint + 6.3 * at.own);
        vec3 own = ink(hue + 0.12 * tint), tip = ink(hue + 0.14);
        float r = gDrop > 0.5 ? length(p - gHub) : length(p.xz - ro.xz);
        float ring = r - gRing;
        ring = exp(-(gDrop > 0.5 ? 9.0 : 0.7) * ring * ring) * gKick;
        // Glass lit from inside: dark at the foot, and the light gathers toward the tips.
        float inner = at.high * at.high;
        col = own * (0.05 + 0.50 * lit + 0.10 * back) * (0.12 + 1.5 * tone * tone) * mix(1.0, 0.25 + 0.75 * smoothstep(0.1, 0.7, at.high), 0.4 + 0.6 * gDark);
        col += tip * inner * (0.12 + 0.9 * note + 0.22 * gHats * at.high) * (0.4 + 0.6 * tone);
        col += mix(tip, vec3(1.0), 0.15) * min(lines, 1.2) * (0.24 + 0.28 * gHats + 0.8 * note + 0.8 * ring);
        col += heart * valley * (0.10 + 0.30 * mids + 0.7 * ring);
        // Where spire and stalactite are joined the light inside shows.
        col += heart * (exp(-at.seam * 26.0) + 0.35 * exp(-at.seam * 7.0)) * (0.45 + 0.45 * gBassy + 0.7 * ring);
        col += own * ring * 0.22;
        vec3 away = reflect(rd, n);
        col += sky(away, 0.22) * (0.05 + 0.7 * f);
        float glint = pow(max(dot(away, lamp), 0.0), 24.0);
        col += mix(tip, vec3(1.0), 0.4) * glint * 0.7;
        float fog = 1.0 - exp(-max(t - 3.0, 0.0) * mix(0.085, 0.05, gDrop));
        col = mix(col, far * 0.9 + ink(gTone + 0.40) * 0.06, fog);
    }
    // Light that stands in the air close to the glass; on the drop, that of the star's own heart.
    col += heart * min(glow, 1.4) * (0.07 + 0.10 * mids + 0.2 * gKick * exp(-0.3 * gRing));
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.22), 0.0);
    col = col * col * 1.8 / (col + 0.40);
    col = col / (1.0 + 0.30 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(neonFinish(col, 1.5), 1.0);
}
