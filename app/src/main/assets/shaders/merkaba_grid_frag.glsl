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

// Merkaba Grid: a star of two tetrahedra that turn against each other, hung in a scaffolding of light.
//
// Fractal family: the star tetrahedron on its own corners. Each half of a star carries on each of its points a smaller
// star, whose halves turn too, and each of those carries smaller ones again. The faces are inlaid with Sierpinski's
// triangle. The scaffolding is the isotropic vector matrix (the edges of tetrahedra and octahedra that fill space without
// a gap): every point where twelve rods meet holds a small star of its own.
//
// ---- audio ------------------------------------------------------------------
//
//   mids       turn the halves (their clock), which rest a moment whenever they stand square; and wring the grid
//   kick       a swell runs inward through grid and stars, lighting the edges on its crest
//   snare      a jolt in the turn
//   bass       draws the two halves out of each other, lights the great triangles
//   notes      light the rods: six ways a rod can run, a note to each
//   treble     sends light along the rods; hats burn on the edges
//   build      the smaller stars grow with every bar, and the grid is divided to half its size
//   drop       a great star closes round the eye: its walls, cut through triangle in triangle, turn against each other on
//              every side; small stars come to all points of the grid, and there is light at the heart
//   section    the colours
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Swell        how far kick, bass and snare move the stars
//   TEXTURE  Inlay        plain faces .. triangles in triangles .. those ringed with fine lines
//   FLOW     Wring        space wrung one way .. straight .. the other way
//   TONE     Colours      turns the colours round
//   BUILD    Small stars  bare tetrahedra .. great stars on every point
//   SPACE    Grid size    a tight grid .. a wide open one
//
// Speed runs the clocks. Morph slides the halves apart, Warp wrings, Turbulence shakes the grid, Spawn enlarges the small
// stars, Fractal divides the grid, Front layer sizes the star, Back layer clears or closes the distance.
//
// Written from scratch; no code was taken from any published shader.

#define MG_TAU 6.2831853
#define MG_STEPS 84
#define MG_INKS 12

vec3 gInk[MG_INKS];
float gBody;      // size of a star's own body, 1: its points reach its smaller stars
float gSpin;      // how far the halves have turned against each other
float gRest;      // how long they rest where they stand square
float gJolt;
float gApart;     // how far the two halves have slid out of each other
float gShake;
float gFar;       // from one star to the next: beyond sight, till the drop draws them in
float gKid;       // the size of the smaller stars
float gReach;     // how far out they stand
float gHero;
float gGreat;     // the star that holds all the others, and the eye: beyond sight, till the drop
vec2 gSweep;      // how far its halves have turned
float gL;         // one cell of the grid
float gRod;
float gFine;      // how much of the half-size grid is there
float gNode;
float gClear;
float gWring;
float gTilt;
float gWaveAt;
float gWaveK;
vec3 gDrift;
mat3 gLean;
float gPix;
vec3 gEye;

// what mgMap() met
float gPart;      // 0 star, 1 rod of the grid, 2 star of the grid
vec3 gAt;         // place in the half it belongs to
float gScale;
float gSize;      // 0 the great star, 1 and 2 its smaller ones
float gHalf;
float gWay;       // which of the six ways a rod runs
float gGlow;
float gWave;
float gSoft;      // how much shorter the wringing makes every step
float gR;         // how far from the middle
float gThin;      // a rod thinner than a pixel is drawn a pixel wide and as much dimmer

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** Turned about the long axis (1,1,1) of a tetrahedron. */
vec3 mgSpin(vec3 p, vec2 cs) {
    const vec3 u = vec3(0.57735027);
    return p * cs.x + cross(u, p) * cs.y + u * dot(u, p) * (1.0 - cs.x);
}
float mgTetra(vec3 p) {
    return (max(max(-p.x - p.y - p.z, -p.x + p.y + p.z), max(p.x - p.y + p.z, p.x + p.y - p.z)) - 1.0) * 0.57735027;
}
/** The nearest corner of the tetrahedron becomes (1,1,1). */
vec3 mgFold(vec3 p) {
    if (p.x + p.y < 0.0) p.xy = -p.yx;
    if (p.x + p.z < 0.0) p.xz = -p.zx;
    if (p.y + p.z < 0.0) p.yz = -p.zy;
    return p;
}

/** The great star: two halves, on each corner of each half a smaller star of two, and on each of theirs again. */
float mgStar(vec3 p, float px, float lag) {
    float all = length(p) - 1.75 * (gBody + gKid * (1.0 + gKid) + 0.6 * gApart);
    gAt = p; gScale = 1.0; gSize = 0.0; gHalf = 1.0;
    if (all > max(0.15, 5.0 * px)) return all;
    float best = 1e3;
    // The stars further out turn a little later.
    vec3 turn = vec3(0.36, -0.47, 0.7) * (gSpin - lag);
    turn -= gRest * sin(6.0 * turn) / 6.0;
    turn += vec3(0.14, -0.2, 0.28) * gJolt;
    vec2 c0 = vec2(cos(turn.x), sin(turn.x)), c1 = vec2(cos(turn.y), sin(turn.y)), c2 = vec2(cos(turn.z), sin(turn.z));
    for (int i = 0; i < 2; i++) {
        float s0 = i == 0 ? 1.0 : -1.0;
        vec3 q = s0 * mgSpin(p, vec2(c0.x, s0 * c0.y)) - gApart * 0.57735;
        float d = mgTetra(q / gBody) * gBody;
        if (d < best) { best = d; gAt = q / gBody; gScale = gBody; gSize = 0.0; gHalf = s0; }
        q = (mgFold(q) - gReach) / gKid;
        if ((length(q) - 1.75 * (1.0 + gKid)) * gKid > best) continue;
        for (int j = 0; j < 2; j++) {
            float s1 = j == 0 ? 1.0 : -1.0;
            vec3 r = s1 * mgSpin(q, vec2(c1.x, s1 * c1.y));
            d = mgTetra(r / gBody) * gKid * gBody;
            if (d < best) { best = d; gAt = r / gBody; gScale = gKid * gBody; gSize = 1.0; gHalf = s1; }
            r = (mgFold(r) - gReach) / gKid;
            float k2 = gKid * gKid;
            if ((length(r) - 1.75) * k2 > best || k2 < 3.0 * px) continue;
            for (int k = 0; k < 2; k++) {
                float s2 = k == 0 ? 1.0 : -1.0;
                vec3 t = s2 * mgSpin(r, vec2(c2.x, s2 * c2.y));
                d = mgTetra(t) * k2;
                if (d < best) { best = d; gAt = t; gScale = k2; gSize = 2.0; gHalf = s2; }
            }
        }
    }
    return best;
}

/** Distance to the nearest line of the vector matrix (all points whose coordinates are whole and add up even). way: which of six. */
float mgLines(vec3 p, out float way) {
    vec3 k = floor(p + 0.5);
    vec3 z = (p - k).zxy;
    vec3 a = p + p.yzx - k.zxy, b = p - p.yzx - k.zxy;
    a = abs(a - 2.0 * floor(0.5 * a + 0.5));
    b = abs(b - 2.0 * floor(0.5 * b + 0.5));
    // The lines of the nearest plane of each kind, and of the next one, where they stand between those.
    vec3 z2 = z * z, y = 1.0 - abs(z), y2 = y * y;
    vec3 a1 = 1.0 - a, b1 = 1.0 - b;
    vec3 da = min(z2 + 0.5 * a * a, y2 + 0.5 * a1 * a1);
    vec3 db = min(z2 + 0.5 * b * b, y2 + 0.5 * b1 * b1);
    float ma = min(da.x, min(da.y, da.z)), mb = min(db.x, min(db.y, db.z));
    vec3 d = ma < mb ? da : db;
    float m = min(ma, mb);
    way = (d.x <= m ? 0.0 : (d.y <= m ? 1.0 : 2.0)) + (ma < mb ? 0.0 : 3.0);
    return sqrt(m);
}
vec3 mgNode(vec3 p) {
    vec3 k = floor(p + 0.5);
    if (mod(k.x + k.y + k.z, 2.0) > 0.5) {
        vec3 f = p - k, a = abs(f);
        if (a.x > a.y && a.x > a.z) k.x += f.x > 0.0 ? 1.0 : -1.0;
        else if (a.y > a.z) k.y += f.y > 0.0 ? 1.0 : -1.0;
        else k.z += f.z > 0.0 ? 1.0 : -1.0;
    }
    return k;
}

/** The great star's walls: each face cut through, triangles in triangles. */
float mgWalls(vec3 p) {
    float best = 1e3;
    for (int i = 0; i < 2; i++) {
        float s = i == 0 ? 1.0 : -1.0;
        vec3 q = s * mgSpin(p, vec2(gSweep.x, s * gSweep.y)) / gGreat;
        vec4 f = vec4(-q.x - q.y - q.z, -q.x + q.y + q.z, q.x - q.y + q.z, q.x + q.y - q.z);
        float m = max(max(f.x, f.y), max(f.z, f.w));
        vec3 b = m == f.x ? f.yzw : (m == f.y ? f.xzw : (m == f.z ? f.xyw : f.xyz));
        b = (1.0 - b) * 0.25;
        b += (1.0 - b.x - b.y - b.z) / 3.0;
        float w = 1.0, gap = 0.0;
        // A frame is left round each triangle, thinner with its size.
        for (int k = 0; k < 4; k++) {
            b *= 2.0; w *= 2.0;
            vec3 o = step(1.0, b);
            if (o.x + o.y + o.z < 0.5) { gap = max(1.0 - max(b.x, max(b.y, b.z)) - 0.10, 0.0) / w; break; }
            b -= o;
        }
        // From the shares of a face to lengths: its height is 2.449.
        float h = abs(m - 1.0) * 0.57735 - 0.012;
        float d = (gap > 0.0 ? length(vec2(gap * 2.449, max(h, 0.0))) : h) * gGreat;
        if (d < best) { best = d; gAt = q; gScale = gGreat; gHalf = s; }
    }
    return best;
}

float mgMap(vec3 p) {
    float r = length(p);
    gR = r;
    float an = gWring * sin(0.35 * p.y);
    float cs = cos(an), sn = sin(an);
    p.xz = mat2(cs, sn, -sn, cs) * p.xz;
    float soft = gSoft = 1.0 / (1.0 + 0.2 * abs(gWring) * min(r, 6.0));
    float ring = r - gWaveAt;
    float bump = max(1.0 - 0.8 * ring * ring, 0.0);
    float wave = gWaveK * bump * bump * bump;
    gWave = wave;
    vec3 k = mgNode(p / gFar);
    vec3 n = p - k * gFar;
    // One that comes too near the eye draws itself in.
    float size = gHero * mix(0.12, 1.0, smoothstep(1.4, 3.6, length(k * gFar - gEye)));
    float d = mgStar(gLean * n / size * (1.0 - 0.10 * wave), gPix / size, 0.8 * length(k)) * size * 0.9;
    vec3 a = abs(n);
    d = min(d, (gFar - (a.x + a.y + a.z - min(a.x, min(a.y, a.z)))) * 0.7071 + 0.2);
    gPart = 0.0;
    if (gGreat < 40.0) {
        vec3 at = gAt; float sc = gScale, ha = gHalf;
        float e = mgWalls(gLean * p) * 0.95;
        if (e < d) { d = e; gPart = 3.0; gSize = 0.0; } else { gAt = at; gScale = sc; gHalf = ha; }
    }

    // The grid, wrung about the upright axis.
    vec3 g = p + gDrift;
    if (gShake > 0.0001) g += gShake * sin(1.3 * g.yzx + gSpin * vec3(0.7, 0.5, 0.6));
    g /= gL;
    float there = smoothstep(gClear, gClear + 1.6, r) * smoothstep(1.2, 3.4, length(p - gEye));
    float way;
    float e = mgLines(g, way) * gL;
    float rod = gRod * (0.25 + 0.75 * there + 0.8 * wave) * there;
    float least = 1.1 * gPix;
    gThin = min(rod / least, 1.0);
    rod = max(rod, least * smoothstep(0.0, 0.3, there));
    gGlow = rod * rod / (e * e + 0.6 * rod * rod + 1e-6);
    gWay = way;
    e = (e - rod) * 0.95 + (1.0 - there) * 0.2;
    if (e < d) { d = e; gPart = 1.0; gWay = way; }
    if (gFine > 0.01) {
        float w2;
        float f = mgLines(2.0 * g, w2) * 0.5 * gL;
        float thin = 0.42 * gRod * gFine * there;
        float gl = 0.5 * thin * thin / (f * f + 0.6 * thin * thin + 1e-6);
        if (gl > gGlow) { gGlow = gl; gWay = w2; }
        f = (f - max(thin, least * smoothstep(0.0, 0.3, there * gFine))) * 0.95 + (1.0 - there * gFine) * 0.1;
        if (f < d) { d = f; gPart = 1.0; gWay = w2; gThin = min(thin / least, 1.0); }
    }
    k = mgNode(g);
    n = (g - k) * gL;
    size = gNode * there * (0.8 + 0.5 * wave);
    float ball = length(n) - 1.8 * size;
    if (ball < d && size > 1.5 * gPix) {
        d = max(ball, 0.0) + 0.3 * size;
        float t = -0.47 * gSpin + 0.7 * dot(k, vec3(1.0, 0.6, 1.7));
        vec2 c = vec2(cos(t), sin(t));
        for (int i = 0; i < 2; i++) {
            float s = i == 0 ? 1.0 : -1.0;
            vec3 q = s * mgSpin(n, vec2(c.x, s * c.y)) / max(size, 1e-4);
            float f = mgTetra(q) * size * 0.9;
            if (f < d) { d = f; gPart = 2.0; gAt = q; gScale = size; gHalf = s; gSize = 1.0; gWay = mod(k.x + 2.0 * k.y + 3.0 * k.z, 6.0); }
        }
    }
    return d * soft;
}

/** A face cut into triangles, the middle one left out, and those again. x how much is cut, y at which size, z how far in from the cut's edge; side: which edge that is. b: 0 at an edge, adding up to 1. */
vec3 mgCut(vec3 b, float fine, out vec3 side) {
    side = vec3(0.0);
    float w = 1.0;
    for (int i = min(int(uLife), 0); i < 5; i++) {
        b *= 2.0; w *= 2.0;
        vec3 s = step(1.0, b);
        if (s.x + s.y + s.z < 0.5) {
            float m = max(b.x, max(b.y, b.z));
            side = step(vec3(m), b);
            return vec3(smoothstep(0.0, 0.08 + w * fine, 1.0 - m) * smoothstep(0.6, 0.15, w * fine), float(i) + 1.0, 1.5 * (1.0 - m));
        }
        b -= s;
    }
    return vec3(0.0);
}

/** The colours far off: one flow, and triangles in triangles laid in it. */
vec3 mgSky(vec3 d, float soft) {
    vec3 w = d * 1.7;
    for (int i = 0; i < 2; i++) w += 0.5 * sin(w.yzx * (1.3 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + vec3(0.3, 0.2, 0.25) * uSoundTimeSped);
    float v = 0.9 * w.x + 0.7 * w.y - 0.5 * w.z;
    float e = 0.5 + 0.5 * sin(3.0 * v);
    vec3 c = mix(ink(0.97 + 0.08 * v), ink(0.16 + 0.05 * w.z), e) * (0.045 + 0.19 * e * e);
    if (soft > 0.5) return c;
    vec2 q = w.xy + 0.4 * w.z;
    float s = 1.5;
    for (int i = 0; i < 3; i++) {
        vec3 b = abs(fract(vec3(q.x, 0.5 * q.x + 0.866 * q.y, 0.5 * q.x - 0.866 * q.y) * s) - 0.5);
        float m = max(b.x, max(b.y, b.z));
        float f = s * 3.0 / uResolution.y;
        c += ink(0.40 + 0.1 * float(i) + 0.1 * v) * smoothstep(0.47 - f, 0.5, m) * e * (0.30 / float(i + 1));
        s *= 2.0;
    }
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = max(min(neonSparkle(), 1.0), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    vec3 clock = uSoundTimeSped;
    float swing = mod(SND_BAR_COUNT, 600.0) + smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float held = 1.0 - exp(-0.5 * SND_CLIMB);
    float pulse = 2.0 * k0;

    float tone = 0.9 * (k3 - 0.5) + 0.14 - 0.13 * sect - 0.035 * SND_CLIMB - 0.10 * drop + 0.05 * SND_CHORD_HUE;
    for (int i = 0; i < MG_INKS; i++) {
        float x = float(i) / float(MG_INKS);
        float t = tone + 0.13 * sin(MG_TAU * x) + 0.45 * smoothstep(0.30, 0.45, x) * smoothstep(0.85, 0.68, x);
        vec3 c = 0.5 + 0.5 * cos(MG_TAU * (vec3(0.0, 0.34, 0.63) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), t);
    }

    gBody = mix(0.75, 1.1, k4) + 0.075;
    gKid = mix(0.36, 0.56, 0.6 * held * (1.0 - drop)) * (k4 < 0.5 ? mix(0.35, 1.0, 2.0 * k4) : mix(1.0, 1.35, 2.0 * k4 - 1.0)) + 0.10 * clamp(uSpawn, 0.0, 1.0);
    gReach = 1.0;
    gSpin = clock.y;
    gRest = mix(0.55, 0.94, drop);
    gJolt = snare * pulse;
    gFar = 3.3;
    float wide = k5 < 0.5 ? mix(0.62, 1.0, 2.0 * k5) : mix(1.0, 1.5, 2.0 * k5 - 1.0);
    gL = mix(3.0, 2.7, drop) * wide;
    gHero = mix(1.25, 0.46, drop) * (1.0 + 0.3 * uFrontLayer) * mix(1.0, min(gL / 2.7, 1.0), drop);
    gFar = mix(7.6, gL, drop);
    gGreat = 5.2 / max(drop * drop, 0.02);
    gSweep = vec2(cos(0.22 * clock.y), sin(0.22 * clock.y));
    gRod = 0.030;
    gFine = max(smoothstep(0.5, 2.0, SND_CLIMB) * (1.0 - drop), clamp(uFractal, 0.0, 1.0));
    gNode = 0.30 * (1.0 - drop);
    gClear = mix(2.2, -2.0, drop);
    gWring = 2.4 * (k2 - 0.5) + 0.35 * sin(0.2 * clock.y) + 0.25 * mids * sin(0.31 * clock.y) + 0.8 * neonFlow();
    gApart = 0.45 * neonForm() + 0.10 * pulse * bass;
    gShake = 0.12 * neonChaos();
    gWaveAt = mix(9.0, -1.0, sqrt(kick));
    gWaveK = pulse * smoothstep(0.02, 0.5, kick) * 0.7;
    gDrift = 1.3 * (1.0 - drop) * sin(clock.x * vec3(0.11, 0.17, 0.13) + vec3(0.0, 1.0, 2.0));
    // The long axis stands up, and leans.
    vec3 u = normalize(vec3(0.5 * sin(0.23 * clock.x), 1.0, 0.5 * cos(0.19 * clock.x)));
    vec3 a = normalize(cross(u, vec3(0.0, 0.0, 1.0)));
    vec3 b = cross(a, u);
    // From the world to the star: u goes to (1,1,1).
    const vec3 e1 = vec3(0.70710678, -0.70710678, 0.0), e2 = vec3(0.40824829, 0.40824829, -0.81649658), e3 = vec3(0.57735027);
    gLean = mat3(e1, e2, e3) * transpose(mat3(a, b, u));

    float yaw = 0.16 * clock.y + 0.3 * clamp(uCamPos.x, -1.5, 1.5) + uRotation;
    float el = 0.36 + 0.34 * sin(MG_TAU * 83.0 / 600.0 * swing);
    float dist = (mix(4.4, 2.2, drop) + mix(0.7, 0.4, drop) * sin(MG_TAU * 61.0 / 600.0 * swing)) * (1.0 - 0.2 * uCamDolly);
    vec3 ro = dist * vec3(cos(el) * sin(yaw), sin(el), cos(el) * cos(yaw));
    float an = gWring * sin(0.35 * ro.y);
    gEye = vec3(cos(an) * ro.x - sin(an) * ro.z, ro.y, sin(an) * ro.x + cos(an) * ro.z);
    vec3 fw = normalize(-ro + drop * vec3(0.5, 0.45, -0.4));
    float bank = 0.32 + 0.22 * sin(0.27 * clock.x);
    vec3 rt = normalize(cross(fw, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(rt, fw);
    float cb = cos(bank), sb = sin(bank);
    vec3 rd = normalize(mat3(rt * cb + up * sb, up * cb - rt * sb, fw) * (uCamBasis * vec3(uv * mix(0.75, 1.25, k5) * mix(1.0, 1.35, drop), uCamFocal)));
    float px = 1.3 / (uResolution.y * max(uCamFocal, 0.2));
    vec3 key = normalize(vec3(0.5, 0.75, 0.35) + 0.4 * up - 0.2 * fw);

    float t = 0.1;
    bool hit = false;
    int tap = 0;
    float used = 0.0, was = 0.0, over = 0.0;
    vec3 still0 = vec3(0.0), still1 = vec3(0.0), run0 = vec3(0.0), run1 = vec3(0.0);
    vec3 n = vec3(0.0);
    vec3 glow = vec3(0.0);
    mat3 lay = mat3(0.0);   // which way the hit half's own axes run
    float crest = 0.0, part = 0.0, scale = 1.0, size = 0.0, half_ = 1.0, way = 0.0, thinner = 1.0;
    vec3 at = vec3(0.0);
    float haze = mix(0.014, 0.020, drop) * (1.0 - 0.7 * uBackLayer), sight = min(sqrt(4.6 / haze), 26.0);
    int most = int(clamp(uSteps * 0.8, 36.0, float(MG_STEPS)));
    for (int i = min(int(uLife), 0); i < MG_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = vec3(float(tap == 0), float(tap == 1), float(tap == 2));
        gPix = px * t;
        float d = mgMap(ro + rd * t + o * max(0.7 * px * t, 0.0004));
        if (hit) {
            n += o * (d - was);
            lay += outerProduct(o, gAt - at);
            if (++tap == 3) break;
            continue;
        }
        // A step is longer than the way that is known to be free, and taken back when the next one reaches less far back.
        if (over > 0.0 && d + was < over) { t += was - over; over = 0.0; was = 0.0; continue; }
        used += 1.0;
        // The light of the rods on the way, summed for each of their six directions: first the steady part, then what runs along them.
        float shed = gGlow * min(max(1.25 * d, 0.0), 0.4) * 1.0 / (1.0 + t * (0.13 + 0.012 * t));
        float run = abs(fract((1.5 * gR - 2.4 * clock.z + gWay) / MG_TAU + 0.25) * 2.0 - 1.0);
        run *= run * (3.0 - 2.0 * run);
        vec3 wa = shed * vec3(equal(vec3(gWay), vec3(0.0, 1.0, 2.0))), wb = shed * vec3(equal(vec3(gWay), vec3(3.0, 4.0, 5.0)));
        still0 += wa; still1 += wb;
        run *= run * run;
        run0 += wa * run; run1 += wb * run;
        if (d < (0.7 + 0.035 * min(used, 24.0)) * px * t * gSoft) {
            hit = true; was = d;
            crest = gWave; part = gPart; scale = gScale; size = gSize; half_ = gHalf; way = gWay; at = gAt; thinner = gThin;
            continue;
        }
        if (i >= most || t > sight) break;
        over = 1.25 * d; was = d;
        t += over;
    }
    for (int i = min(int(uLife), 0); i < 6; i++) {
        float note = sndChroma(mod(float(i) * 5.0, 12.0));
        vec2 of = i < 3 ? vec2(still0[i], run0[i]) : vec2(still1[i - 3], run1[i - 3]);
        glow += ink(0.50 + 0.03 * float(i)) * (of.x * (0.10 + 1.2 * note * note * live) + 0.7 * of.y);
    }
    vec3 beyond = mgSky(rd, 0.0);
    vec3 col = beyond;
    if (hit) {
        n = normalize(n + 1e-6);
        vec3 look = reflect(rd, n);
        col = mgSky(look, 1.0);
        float lit = max(dot(n, key), 0.0);
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - c1, 4.0);
        float note = sndChroma(mod(way * 5.0, 12.0));
        note = note * note * live;
        vec3 c;
        if (part > 0.5 && part < 1.5) {
            float rr = length(ro + rd * t);
            float run = 0.5 + 0.5 * sin(1.5 * rr - 2.4 * clock.z + way);
            run *= run * run;
            float whole = smoothstep(0.7, 1.6, gRod / (px * t));
            c = ink(0.50 + 0.03 * way) * (0.16 + 0.25 * mix(0.4, lit, whole) + (0.3 + 0.7 * mix(0.6, c1, whole)) * (1.4 * note + 1.0 * run)) + col * fr * whole;
            c = mix(beyond, c, thinner * thinner);
        } else {
            // Which face, and where on it: the three other planes.
            vec4 f = vec4(-at.x - at.y - at.z, -at.x + at.y + at.z, at.x - at.y + at.z, at.x + at.y - at.z);
            float m = max(max(f.x, f.y), max(f.z, f.w));
            vec3 q = m == f.x ? f.yzw : (m == f.y ? f.xzw : (m == f.z ? f.xyw : f.xyz));
            q = (1.0 - q) * 0.25;                       // 0 at an edge, the three add up to 1
            float edge = min(q.x, min(q.y, q.z));
            float fine = px * t / scale * 0.35;
            bool wall = part > 2.5;
            float rim = wall ? smoothstep(0.030 + fine, 0.026, edge) : smoothstep(0.045 + fine, 0.02, edge);
            vec3 side;
            vec3 ct = mgCut(q, fine, side);
            float cut = ct.x, tier = ct.y;
            // The inlay is sunk: its edges slope, and light wells up from the bottom.
            vec4 sf = m == f.x ? vec4(0.0, side) : (m == f.y ? vec4(side.x, 0.0, side.yz) : (m == f.z ? vec4(side.xy, 0.0, side.z) : vec4(side, 0.0)));
            vec3 slope = lay * vec3(-sf.x - sf.y + sf.z + sf.w, -sf.x + sf.y - sf.z + sf.w, -sf.x + sf.y + sf.z - sf.w);
            vec3 heart = -(ro + rd * t);
            float hl = length(heart);
            float warm = drop * max(dot(n, heart / hl), 0.0) * 3.0 / (1.0 + 0.25 * hl * hl);
            float bevel = cut * smoothstep(0.42, 0.12, ct.z);
            vec3 nb = normalize(n + 0.9 * bevel * normalize(slope + 1e-7));
            float litb = max(dot(nb, key), 0.0), well = smoothstep(0.0, 0.9, ct.z);
            // Past the middle of TEXTURE the cut triangles are ringed inside.
            float more = max(2.0 * k1 - 1.0, 0.0);
            if (wall) more = 0.35 + 0.65 * more;
            float grain = wall ? 64.0 : 24.0;
            vec3 o3 = fract(q * grain);
            float net = 1.0 - min(o3.x, min(o3.y, o3.z));
            net = smoothstep(0.86 - grain * fine, 1.0, net) * smoothstep(0.4, 0.1, grain * fine) * more;
            float hue = 0.10 * size + 0.06 * half_ + (wall ? 0.42 : 0.0);
            c = ink(0.02 + hue) * (0.12 + 0.75 * lit + warm) + col * (0.5 + 0.9 * fr);
            c = mix(c, ink(0.40 + 0.09 * tier + hue) * (0.10 + 0.9 * litb + (0.45 + 0.9 * bass / max(tier, 1.0)) * well), cut * min(2.0 * k1, 1.0) * 0.9);
            c += ink(0.20 + 0.3 * cut + hue) * net * 0.6;
            c += ink(0.44 + hue) * rim * (0.60 + 0.9 * hat + 1.2 * crest);
            c += mix(ink(0.4), vec3(1.0, 0.95, 0.88), 0.6) * pow(max(dot(look, key), 0.0), 40.0) * 0.6;
        }
        c *= 1.0 - 0.5 * smoothstep(18.0, 70.0, used);
        col = mix(c, beyond * mix(1.0, 0.85, drop), 1.0 - exp(-haze * t * t));
    }
    // Light at the heart of the great star.
    float tc = max(-dot(ro, rd), 0.0);
    float off = length(ro + rd * tc);
    col += mix(ink(0.42), ink(0.62), 0.5 + 0.5 * sin(clock.x)) * drop * (0.5 + 0.7 * bass) * exp(-2.2 * off) * (hit ? smoothstep(tc - 1.2, tc, t) : 1.0);
    col += glow;
    col /= 1.0 + 0.35 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.7 * neonGlow()), 1.0);
}
