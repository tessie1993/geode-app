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
//#include lib_rig

// Glass Gem: a cut stone that will not settle on a cut, and in the drop a hall of mirrors inside it.
//
// Family: polyhedra of one crystal class, passing through their own duals, with facets cut into facets.
//
// THE STONE is twenty-five pairs of planes in four sets, the cube's, the octahedron's, a set that slides from the
// rhombic dodecahedron over the regular dodecahedron to the icosahedron, and twenty-four kites. Only their distances
// and that one slide move, so every cut melts into the next. A ray meets the planes exactly, no march: it goes in,
// is thrown from wall to wall, and at each wall some of it leaves, split into colours. In the heart turns a smaller
// stone, always the dual of the great one.
// THE CUT: toward each edge of a face the steps halve and halve again, and each step is a row of triangles, twice as
// many as the last (gmCut). THE SKY is a vault folded by the same crystal class as the stone, over a marbled tide; the
// land is a broken mirror; and the fire of the stone, small spectra, lies over both. Loose stones go round it.
//
// ---- audio ------------------------------------------------------------------
//
//   notes      each face of the stone is a note and lights when it sounds; the hues turn with the harmony
//   kick       a ring of fire runs out from the stone, over land and vault
//   snare      the cut goes deeper, every facet tips
//   bass       the stone swells at the girdle, the heart with it
//   mids       the heart turns, the tide is stirred
//   treble     the colours split wider; hats glint along the edges
//   pitch      the height of the light
//   build      a cut to a bar: another solid, nearer, with finer steps, and the land rises round it
//   drop       we go in through a face: mirrors in mirrors, the heart in all of them, a new room every bar
//   section    another cut, other hues, another way round
//   bands      three neon tubes stand round the stone, one to the lows, one to the mids, one to the highs, and the stone bends them
//   hits       a snare brings more loose stones, each as large as its band is loud; hats throw sparks
//   level      shafts of light come down on the stone, and walk round with the mids
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Fire ring     how far and bright the beat throws the fire
//   TEXTURE  Facets        a plain solid with a few great faces .. steps within steps of tiny facets
//   FLOW     Tide          a still sky .. one that boils, and a heart that spins
//   TONE     Clear to dark crystal clear .. deep coloured glass; turns the hues
//   BUILD    Cut           on through the solids, from a tall drop to a flat table cut
//   SPACE    Closeness     a small stone in a wide land .. eye against the glass
//
// Speed runs the clocks. Complexity (Morph) goes on through the cuts, Warp and Turbulence stir tide and facets,
// Intensity the fire. Spawn adds loose stones, Fractal another halving of the steps, Front layer the stones' size,
// Back layer the size of the vault and how bright the tubes and
// shafts are; Detail (steps) is how many times the light is thrown.
//
// Written from scratch from the optics of plane walls; no code was taken from any published shader.

#define GM_N 25
#define GM_CORE 7
#define GM_THROWS 8
#define GM_INKS 16
#define GM_LAND -1.75

vec3 gN[GM_N];
float gH[GM_N];
vec3 gInk[GM_INKS];
vec3 gStretch;
mat3 gTurn;       // the stone's frame, body to world
mat3 gSpin;       // the heart's, within it
mat3 gVault;
float gSwim;      // the tide's own clock
float gStir;
float gStep;      // how wide the cut is, from the edge in
float gLevels;
float gTip;       // how far a small facet leans
float gFold;      // how fine the vault
float gWave;      // the kick: how far out the ring is, and how strong
float gWaveOn;
float gShine;
float gGlint;
float gMelt;
vec3 gKey;        // where the light stands
vec3 gTube;       // how bright the three tubes are
mat3 gTubeDye;    // and in which colours
float gRig;       // how far the dressing is there at all

mat2 gmTurn2(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 gmInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    d = d * d * (3.0 - 2.0 * d);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

/** The cuts: x the sliding set's place, y its distance, z the octahedron's, w the cube's. The kites follow in gmKite. */
vec4 gmForm(float k) {
    k = mod(k, 6.0);
    if (k < 0.5) return vec4(1.618, 1.00, 1.17, 1.13);   // dodecahedron, its corners just off
    if (k < 1.5) return vec4(1.00, 1.03, 0.90, 1.22);    // octahedron with its edges planed
    if (k < 2.5) return vec4(2.618, 1.00, 1.00, 1.30);   // icosahedron
    if (k < 3.5) return vec4(1.00, 1.18, 1.26, 0.92);    // cube
    if (k < 4.5) return vec4(1.618, 1.10, 1.06, 1.12);   // the kites
    return vec4(1.00, 0.98, 1.14, 1.24);                 // rhombic dodecahedron
}

float gmKite(float k) {
    k = mod(k, 6.0);
    return k < 0.5 ? 1.09 : (k < 1.5 ? 1.13 : (k < 2.5 ? 1.12 : (k < 3.5 ? 1.10 : (k < 4.5 ? 0.98 : 1.10))));
}

/** The planes: 0..2 the cube's, 3..6 the octahedron's, 7..12 the sliding set, 13..24 the kites. */
void gmBuild(vec4 f, float kite) {
    for (int i = 0; i < GM_N; i++) {
        vec3 v;
        int c = i % 3;
        if (i < 3) { v = vec3(0.0, 0.0, 1.0); gH[i] = f.w; }
        else if (i < 7) {
            int j = i - 3;
            v = vec3(1.0, (j & 1) == 0 ? 1.0 : -1.0, (j & 2) == 0 ? 1.0 : -1.0);
            gH[i] = f.z;
            c = 0;
        } else if (i < 13) { v = vec3(0.0, i < 10 ? 1.0 : -1.0, f.x); gH[i] = f.y; c = (i - 7) % 3; }
        else {
            int j = (i - 13) / 3;
            v = vec3((j & 1) == 0 ? 0.30 : -0.30, (j & 2) == 0 ? 0.62 : -0.62, 1.0);
            gH[i] = kite;
            c = (i - 13) % 3;
        }
        gN[i] = normalize(c == 0 ? v : (c == 1 ? v.yzx : v.zxy));
    }
}

/** Toward an edge the steps halve, and each is a row of triangles. In: the distance to the edge, the way along it.
 *  Out: xy the lean (out to the edge, along it), z how near a line of the cut, in units of the face, w the step. */
vec4 gmCut(float s, float w, float px) {
    if (s >= gStep) return vec4(0.0, 0.0, s - gStep, -1.0);
    float lv = min(floor(log2(gStep / max(s, 1e-4))), gLevels - 1.0);
    float cell = gStep * exp2(-lv);
    float y = clamp(2.0 * s / cell - 1.0, 0.0, 1.0);
    if (lv >= gLevels - 1.0) y = s / cell;
    float x = fract(w / cell * 0.8 + 0.5 * mod(lv, 2.0)) - 0.5;
    float zig = 2.0 * abs(x);
    vec2 lean = zig < y ? vec2(-0.55, 0.0) : vec2(0.75, x < 0.0 ? -1.0 : 1.0);
    float line_ = min(min(y, 1.0 - y) * 0.5, abs(zig - y) * 0.40) * cell;
    float seen = smoothstep(2.0, 6.0, cell / px);
    return vec4(lean * seen, mix(0.02, line_, seen), lv);
}

/** Four sines of a warp, fed by themselves: the one liquid under vault, land and heart. */
vec3 gmSwim(vec3 p) {
    for (int i = 0; i < 3; i++) {
        p += gStir * sin(p.yzx * (1.6 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + gSwim * (i == 1 ? -1.0 : 1.0));
    }
    return p;
}

/** The vault in direction d: tide, folded tracery, spectra, and the light itself; `px` is how much one look takes in. */
vec3 gmSky(vec3 d, float px) {
    vec3 w = gmSwim(d * 1.15);
    float v = 0.36 * (w.x + w.y - 0.7 * w.z);
    float b = 2.6 * v + 0.15 * gSwim;
    float edge = abs(fract(b) - 0.5) * 2.0;
    float id = floor(b);
    float soft = smoothstep(0.0, 0.03, px);
    vec3 col = mix(gmInk(0.13 * id), gmInk(0.13 * id + 0.13), smoothstep(0.6 - 0.3 * soft, 1.0, fract(b)));
    float deep = 0.5 + 0.5 * sin(3.2 * w.y + 2.0 * w.x);
    col *= 0.035 + 0.75 * deep * deep * deep * (1.0 - 0.6 * edge * (1.0 - soft));
    col += gmInk(0.13 * id + 0.45) * 0.50 * smoothstep(0.90 - 0.3 * soft, 0.985, edge) * (1.0 - 0.6 * soft);
    // Combed: finer lines run with the bands.
    float comb = abs(fract(6.0 * b + 0.8 * w.z) - 0.5) * 2.0;
    col *= mix(1.0, 0.40 + 0.85 * smoothstep(0.15, 0.75, comb), 0.9 * (1.0 - soft));
    // The tracery: the crystal class's own mirrors, then smaller again within some of the panes.
    vec3 q = gVault * normalize(d + 0.12 * (w - d * 1.15) * gStir);
    float s = 1.0;
    vec3 lace = vec3(0.0);
    float knot = 1e3;
    vec2 at = vec2(1.0);
    float shade = 1.0;
    for (int i = 0; i < 4; i++) {
        q = abs(q);
        if (q.x > q.z) q = q.yzx;
        if (q.y > q.z) q = q.zxy;
        float l = min(abs(q.x - 0.36), abs(q.y - 0.10 - 0.5 * q.x)) / s;
        float w0 = 0.010 / (1.0 + 1.3 * float(i));
        float w1 = w0 + 1.3 * px;
        float on = w0 / w1 * smoothstep(3.5 * w1, w1, 3.5 * w1 * s * 0.28);
        float near_ = smoothstep(w1, w1 * 0.4, l);
        lace += gmInk(0.36 + 0.17 * float(i) + 0.3 * v) * on * (near_ * (0.85 - 0.12 * float(i)) + 0.16 * exp(-l / (5.0 * w1)));
        shade *= 1.0 - 0.45 * on * smoothstep(5.0 * w1, w1, l);
        if (i < 2) {
            vec2 k = (q.xy - vec2(0.36, 0.28)) / s;
            if (dot(k, k) < knot) { knot = dot(k, k); at = vec2(k.x + 0.5 * k.y, k.y - 0.5 * k.x); }
        }
        if (q.x < 0.36 && i > 0) break;
        q = q * gFold - vec3(0.55, 0.22, 1.0) * (gFold - 1.0);
        q.xy = q.xy * mat2(0.80, -0.60, 0.60, 0.80);
        s *= gFold;
    }
    col = col * shade + lace;
    // The fire: a small spectrum at every knot, brighter as the ring of the kick goes by.
    float away = 0.5 - 0.5 * d.y * sign(gKey.y + 0.3);
    float ring = exp(-60.0 * (away - gWave) * (away - gWave)) * gWaveOn;
    float fleck = at.x / 0.10 + 0.5;
    col += glassSpectrum(clamp(fleck, 0.0, 1.0)) * smoothstep(0.5, 0.42, abs(fleck - 0.5)) * smoothstep(0.030, 0.022, abs(at.y) + 0.10 * abs(at.x)) * (0.8 + 1.6 * ring) * gShine;
    col += gmInk(0.36 + 0.3 * v) * ring * 0.35;
    // The light: a panel with bars, and its answer across the sky.
    float k = dot(d, gKey);
    float a = max(k, 0.0);
    float bars = 0.45 + 0.55 * smoothstep(-0.3, 0.3, sin(34.0 * dot(d, vec3(0.6, -0.5, 0.62))));
    col += mix(vec3(1.0, 0.93, 0.80), gmInk(0.2), 0.25) * (2.4 * smoothstep(0.945, 0.965, a) * bars + 0.22 * pow(a, 14.0));
    float o = max(dot(d, normalize(vec3(-gKey.x, 0.25, -gKey.z))), 0.0);
    col += gmInk(0.48) * (1.7 * smoothstep(0.965, 0.980, o) + 0.10 * pow(o, 8.0));
    return col;
}

#define GM_TUBE_A vec3(-3.3, GM_LAND, -2.0), vec3(-2.1, 4.6, -2.7)
#define GM_TUBE_B vec3(3.6, GM_LAND, -1.2), vec3(0.9, 4.6, -3.3)
#define GM_TUBE_C vec3(0.8, GM_LAND, 3.5), vec3(3.1, 4.4, 2.0)

/** How much of a tube is there for an eye at p: it gives way before the eye runs into it. */
float gmClear(vec3 p, vec3 a, vec3 b) {
    vec3 u = b - a, w = p - a;
    return smoothstep(0.3, 1.0, length(w - u * clamp(dot(w, u) / dot(u, u), 0.0, 1.0)));
}

/** The three neon tubes, seen from p in direction d as far as `far`. */
vec3 gmTubes(vec3 p, vec3 d, float far, float px) {
    float at;
    vec3 c = rigTube(p, d, far, GM_TUBE_A, 0.10, px, gTubeDye[0], gTube.x, at);
    c += rigTube(p, d, far, GM_TUBE_B, 0.10, px, gTubeDye[1], gTube.y, at);
    c += rigTube(p, d, far, GM_TUBE_C, 0.10, px, gTubeDye[2], gTube.z, at);
    return c * gRig;
}

/** Everything outside the stone from p in direction d. */
vec3 gmWorld(vec3 p, vec3 d, float px) {
    vec3 over = vec3(0.0);
    float keep = 1.0;
    vec3 tubes = vec3(0.0);
    if (d.y < -0.004) {
        float t = (GM_LAND - p.y) / d.y;
        if (gRig > 0.0) tubes = gmTubes(p, d, t, px);
        vec2 q = p.xz + d.xz * t;
        float r = length(q);
        float far = exp(-0.045 * t);
        // A mirror broken into triangles, and those into smaller.
        vec2 g = vec2(0.0);
        float seam = 1.0;
        float lamp = 0.0;
        vec2 u = q * 0.34 + 0.08 * sin(q.yx * 0.9 + gSwim);
        float amp = 0.13;
        for (int i = 0; i < 3; i++) {
            vec2 k = vec2(u.x - 0.57735 * u.y, 1.1547 * u.y);
            vec2 c = floor(k);
            vec2 f = k - c;
            float up = step(f.y, f.x);
            float h = glassHash(c + 40.0 * up + 7.0 * float(i));
            float e = min(min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)), abs(f.x - f.y) * 0.8);
            float wide = 0.5 * px * t * exp2(float(i)) / max(-d.y, 0.02);
            float seen = 1.0 - smoothstep(0.10, 0.35, wide);
            g += amp * seen * (vec2(h, fract(h * 17.3)) - 0.5) * sin(vec2(1.0, 1.3) * gSwim + 9.0 * h);
            seam = min(seam, mix(1.0, smoothstep(0.0, 0.03 + wide, e), seen * (i == 0 ? 1.0 : 0.6)));
            lamp = mix(lamp, h, 0.6);
            if (fract(h * 5.7) < 0.5) break;
            u = u * 2.0 + 3.7;
            amp *= 0.8;
        }
        // The fire lies on it in spokes of spectra; the kick's ring runs out through it.
        float out_ = r - 9.0 * gWave;
        float ring = exp(-1.6 * out_ * out_) * gWaveOn;
        g += normalize(q + 1e-4) * ring * 0.35;
        float a = atan(q.y, q.x) / GLASS_TAU;
        float sp = abs(fract(a * 15.0 + 0.10 * gSwim) - 0.5) * 2.0;
        float sl = fract(1.6 * log2(r + 0.5) - 0.25 * gSwim);
        over = glassSpectrum(sl * 1.25) * step(sl, 0.8) * smoothstep(0.62, 0.95, sp) * step(0.35, lamp) * (0.45 + 1.8 * ring) * gShine;
        over += gmInk(0.5 + 0.2 * lamp) * (1.0 - seam) * (0.80 + 1.4 * ring);
        over += gmInk(0.15 + 0.25 * lamp) * 0.55 * lamp * lamp * lamp;
        over *= far;
        keep = mix(1.0, (0.20 + 0.45 * lamp) * seam, far) * (1.0 - 0.75 * exp(-0.9 * r * r));
        d = normalize(vec3(d.x + g.x * far, -d.y + 0.02, d.z + g.y * far));
        px = 4.0 * px + 0.010;
        p = vec3(q.x, GM_LAND, q.y);
    }
    if (gRig > 0.0) tubes += gmTubes(p, d, 1.0e3, px) * keep;
    return gmSky(d, px) * keep + over + tubes;
}

/** A small stone's planes: 0 a cube with its corners off, 1 its dual, an octahedron with its tips off. */
float gmDual(int i, float dual) { return i < 3 ? mix(0.78, 1.20, dual) : mix(1.12, 0.78, dual); }

/** How near p, on face n of a small stone, is to the edge. */
float gmEdge(vec3 p, vec3 n, float dual) {
    float s = 1e3;
    for (int i = 0; i < GM_CORE; i++) {
        float c = dot(n, gN[i]);
        if (abs(c) < 0.999) s = min(s, (gmDual(i, dual) - abs(dot(p, gN[i]))) / sqrt(1.0 - c * c));
    }
    return s;
}

/** Into a small stone (cube to octahedron by `dual`) scaled by k: the way to it, or -1. */
float gmEnter(vec3 o, vec3 d, float k, float dual, out vec3 nn) {
    float tn = -1e4;
    float tf = 1e4;
    nn = vec3(0.0, 1.0, 0.0);
    for (int i = 0; i < GM_CORE; i++) {
        float a = dot(d, gN[i]);
        float b = dot(o, gN[i]);
        a = abs(a) < 1e-6 ? 1e-6 : a;
        float h = gmDual(i, dual) * k / abs(a);
        float m = -b / a;
        if (m - h > tn) { tn = m - h; nn = -sign(a) * gN[i]; }
        tf = min(tf, m + h);
    }
    return tn < tf && tn > 0.0 ? tn : -1.0;
}

void main() {
    vec2 uv = growBirths2(view());
    glassSetup();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float here = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * here;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * here;
    float hat = clamp(max(SND_HAT_ENV, 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * here;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;

    // Where in the song. A build goes on a cut a bar, done well inside its bar.
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float into = smoothstep(0.0, 0.42, phase);
    float bars = SND_SECTION_BARS + phase;
    float build = SND_CLIMB;
    float tight = 1.0 - exp(-0.40 * build);
    float drop = SND_IN_DROP;

    // Hues: a few at a time, gliding with the song.
    float tone = 0.90 + 0.8 * (k3 - 0.5) + 0.17 * SND_SECTION_GLIDE - 0.055 * build - 0.04 * drop + 0.006 * clock.y + 0.10 * SND_CHORD_HUE;
    for (int i = 0; i < GM_INKS; i++) {
        float x = float(i) / float(GM_INKS);
        float t = tone + 0.20 * sin(GLASS_TAU * x) + 0.42 * smoothstep(0.30, 0.42, x) * smoothstep(0.66, 0.54, x);
        vec3 c = 0.5 + 0.5 * cos(GLASS_TAU * (vec3(0.0, 0.36, 0.64) + t));
        c = mix(c, c * c * 1.35, 0.7);
        gInk[i] = mix(c, pal(t), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // The cut.
    // The cut goes on by the song's own bars, so no part of it ever jumps.
    float g = 4.0 * k4 + 5.0 * clamp(uMorph, 0.0, 1.0) + mod(SND_BAR_COUNT, 600.0) + into + 4.0;
    float gi = floor(g);
    float gf = smoothstep(0.0, 1.0, g - gi);
    vec4 form = mix(gmForm(gi), gmForm(gi + 1.0), gf);
    float kite = mix(gmKite(gi), gmKite(gi + 1.0), gf);
    gmBuild(form, kite);
    // The heart is the dual: where the stone is a cube it is an octahedron.
    float dual = clamp((form.z - form.w) * 2.2 + 0.5, 0.0, 1.0);
    float tall = mix(1.42, 0.74, k4) + 0.18 * sin(0.13 * clock.x) * (1.0 - drop);
    float size = 1.02 * (1.0 + 0.55 * uFrontLayer * 0.6) * (1.0 + 0.9 * drop);
    gStretch = size * vec3(1.0 + 0.24 * k0 * bass, mix(tall, 1.0, 0.6 * drop) * (1.0 - 0.10 * k0 * bass), 1.0 + 0.24 * k0 * bass);
    float chaos = clamp(0.5 * uWarp + 0.5 * uTurbulence, 0.0, 1.5);
    gStep = mix(0.05, 0.58, k1) * (0.85 + 0.35 * tight) + 0.10 * snare;
    gLevels = clamp(1.0 + 5.0 * k1 + 1.5 * uFractal + 0.7 * tight, 1.0, 6.5);
    gLevels = floor(gLevels);
    gTip = (0.16 + 0.22 * snare + 0.25 * chaos) * smoothstep(0.0, 0.3, k1);

    gSwim = 0.28 * clock.y + 0.10 * clock.x;
    gStir = 0.12 + 0.62 * k2 + 0.10 * mids + 0.35 * clamp(uWarp, 0.0, 1.5) + 0.12 * tight;
    gMelt = (0.10 + 0.60 * chaos + 2.2 * max(k2 - 0.35, 0.0)) * (0.3 + 0.7 * drop);
    gFold = 1.95 + 0.30 * sin(0.07 * clock.x + SND_SECTION_GLIDE) - 0.35 * uBackLayer;
    gWave = 1.05 * (1.0 - kick);
    gWaveOn = 2.0 * k0 * smoothstep(0.0, 0.30, kick) * smoothstep(1.0, 0.8, kick);
    gShine = (0.45 + 0.55 * clamp(uIntensity, 0.0, 2.0)) * (0.72 + 0.56 * k0);
    gGlint = hat;
    gVault = glassEuler(vec3(0.05 * clock.x, 0.06 * clock.y + SND_SECTION_GLIDE, 0.03 * clock.x));
    gTurn = glassEuler(vec3(0.35 + 0.25 * sin(0.11 * clock.x), 0.16 * clock.x, 0.22 * sin(0.09 * clock.y)));
    gSpin = glassEuler(vec3(0.30 * clock.y, (0.2 + 0.9 * k2) * 0.5 * clock.y, 0.21 * clock.x));
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));

    // The eye: round the stone, low and high, near and far; in the drop through a face and round the heart.
    float way = 0.21 * clock.x + 1.7 * SND_SECTION_GLIDE + 0.25 * clamp(uCamPos.x, -1.5, 1.5) + 0.4 * tight;
    float lift = 0.12 + 0.46 * sin(0.33 * clock.x - 3.7) + 0.3 * tight;
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float dist = mix(5.6, 2.15, k5) * mix(1.45, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.26 * (1.0 - tight) * sin(1.1 * clock.x + 0.43)) * (1.0 - 0.36 * tight);
    dist *= (1.0 - 0.22 * uCamDolly);
    vec3 eye = dist * vec3(sin(way) * cos(lift), sin(lift), cos(way) * cos(lift));
    eye.y = max(eye.y, GM_LAND + 0.30);
    vec3 in_ = size * mix(0.74, 0.40, k5) * vec3(sin(2.6 * way), 0.55 * sin(0.8 * clock.x), cos(2.6 * way));
    vec3 ro = mix(eye, in_, smoothstep(0.0, 1.0, drop));
    vec3 ta = vec3(0.0);
    ta += drop * 0.5 * size * vec3(sin(0.9 * clock.y), 0.5 * sin(0.55 * clock.x), cos(0.7 * clock.y));
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.10 * sin(0.2 * clock.x), 1.0, 0.0), fw));
    vec3 upv = cross(fw, rt);
    float focal = uCamFocal * mix(1.0, 0.62, drop);
    vec2 aside = vec2(0.42 * narrow * sin(0.55 * clock.x + 2.6), 0.24 * cos(0.47 * clock.x + 0.6)) * (1.0 - drop) * (1.0 - 0.8 * tight);
    vec3 rd = normalize(mat3(rt, upv, fw) * (uCamBasis * vec3(uv - aside, focal)));
    gRig = 1.0 - smoothstep(0.0, 0.8, drop);
    gTube = 0.08 + 0.92 * smoothstep(0.05, 0.75, vec3(sndSpectrum(0.10), sndSpectrum(0.42), sndSpectrum(0.74)));
    if (gRig > 0.0) {
        float lamps = 1.0 + clamp(uBackLayer, -1.0, 1.0);
        gTubeDye = mat3(gmInk(0.36) * gmClear(ro, GM_TUBE_A), gmInk(0.62) * gmClear(ro, GM_TUBE_B), gmInk(0.10) * gmClear(ro, GM_TUBE_C)) * lamps;
        gTube *= vec3(gmClear(ro, GM_TUBE_A), gmClear(ro, GM_TUBE_B), gmClear(ro, GM_TUBE_C)) * min(lamps, 1.0);
    }
    float px = 2.0 / (uResolution.y * max(focal, 0.2));
    gKey = normalize(rt * 0.75 + vec3(0.0, 0.25 + 0.9 * high, 0.0) + fw * 0.35);

    // What the eye meets first: the great stone, a loose one, or nothing.
    vec3 o = ro * gTurn / gStretch;
    vec3 d = rd * gTurn / gStretch;
    float tn = -1e4;
    float tf = 1e4;
    int face = 0;
    bool within = true;
    for (int i = 0; i < GM_N; i++) {
        float a = dot(d, gN[i]);
        float b = dot(o, gN[i]);
        if (abs(b) > gH[i]) within = false;
        a = abs(a) < 1e-6 ? 1e-6 : a;
        float h = gH[i] / abs(a);
        float m = -b / a;
        if (m - h > tn) { tn = m - h; face = i; }
        tf = min(tf, m + h);
    }
    bool stone = within || (tn < tf && tn > 0.0);
    float t = stone && !within ? tn : 1e4;
    float loose = 0.0;
    vec3 nL = vec3(0.0);
    vec4 atL = vec4(0.0);
    vec3 faceL = vec3(0.0);
    float some = 5.0 + 4.0 * clamp(uSpawn, 0.0, 1.0);
    if (!within && drop < 0.98) for (int i = 0; i < 9; i++) {
        float on = clamp(some + 4.0 * k0 * snare - float(i), 0.0, 1.0) * (1.0 - drop);
        if (on <= 0.0) break;
        float fi = float(i);
        float h = fract(0.618 * fi + 0.13);
        float a = 2.4 * fi + (0.10 + 0.08 * h) * clock.x;
        float R = 1.95 + 1.25 * h - 0.35 * tight;
        vec3 c = vec3(R * sin(a), -0.9 + 2.4 * fract(0.382 * fi + 0.4) + 0.15 * sin(clock.y * 0.4 + fi), R * cos(a));
        float s = (0.17 + 0.20 * fract(h * 7.3)) * on * max(1.0 + 0.8 * uFrontLayer + 0.9 * k0 * (min(sndSpectrum(0.05 + 0.09 * fi), 1.0) - 0.3), 0.1);
        vec3 v = ro - c;
        float b = dot(v, rd);
        if (b * b - dot(v, v) + 2.1 * s * s < 0.0) continue;
        mat3 m = glassEuler(vec3(a, 1.7 * a, fi));
        vec3 nn;
        float e = gmEnter(v * m, rd * m, s, fract(0.5 * fi + 0.25 * dual), nn);
        if (e > 0.0 && e < t) { 
            t = e;
            nL = m * nn;
            loose = 1.0 + fi;
            stone = false;
            atL = vec4((v * m + (rd * m) * e) / s, s);
            faceL = nn;
        }
    }

    // The light's way: out at once, or in and thrown about, some of it leaving at every wall.
    int most = int(clamp(uSteps * 0.055, 2.0, 6.0) + 2.0 * drop);
    float ior = 1.78;
    float split = (0.030 + 0.045 * treb) * (1.0 + 0.8 * drop);
    vec3 col = vec3(0.0);
    vec3 thr = vec3(1.0);
    vec3 p = ro;
    vec3 dir = rd;
    vec3 body = mix(vec3(0.97), gmInk(0.55) * 0.75 + 0.18, smoothstep(0.15, 1.0, k3));
    float run = t < 1e4 ? t : 0.0;
    for (int b = 0; b < GM_THROWS + 1; b++) {
        if (b > most) break;
        vec3 way_ = dir;
        vec3 give = vec3(0.0);
        float part = 0.0;
        bool last = false;
        if (b == 0) {
            if (within) continue;
            if (loose > 0.0) {
                // A loose stone: a skin of reflection over one bent look through it.
                p = ro + rd * t;
                float c = max(-dot(nL, rd), 0.0);
                float f = glassFresnel(c, 1.7);
                way_ = refract(rd, nL, 1.0 / 1.45);
                way_ = normalize(way_ - 0.55 * nL * c);
                float note = sndChroma(mod(loose * 5.0, 12.0));
                vec3 own = gmInk(0.14 * loose + 0.3);
                col += own * (0.10 + 0.9 * note * note) * (0.25 + 0.75 * c);
                col += own * 1.2 * f;
                // Its edges, and the steps cut in from them.
                float dl = fract(0.5 * (loose - 1.0) + 0.25 * dual);
                float s = gmEdge(atL.xyz, faceL, dl);
                float fine = 1.3 * px * t / atL.w;
                float w = 0.04 + fine;
                col += mix(own, vec3(1.0, 0.95, 0.85), 0.4) * (0.04 / w * smoothstep(w, 0.3 * w, s) * (0.8 + 1.2 * gGlint) + 0.25 * exp(-7.0 * s));
                col += own * 0.5 * smoothstep(0.10 + 5.0 * fine, 0.0, abs(fract(4.0 * s) - 0.5)) * smoothstep(0.7, 0.0, 5.0 * fine);
                give = mix(vec3(0.9), own * 1.2, 0.45) * (1.0 - f);
                part = 0.05;
                last = true;
            } else if (!stone) {
                give = vec3(1.0);
                last = true;
            }
        }
        if (stone) {
            // Which wall, how near its edge, and the small facet there.
            vec3 P = (p * gTurn) / gStretch;
            vec3 D = (dir * gTurn) / gStretch;
            float te = tn;
            if (b > 0) {
                te = 1e4;
                for (int i = 0; i < GM_N; i++) {
                    float a = dot(D, gN[i]);
                    float e = (gH[i] - dot(P, gN[i]) * sign(a)) / max(abs(a), 1e-6);
                    if (e < te) { te = e; face = i; }
                }
                te = max(te, 0.0);
                // The heart hangs in the way.
                float hk = mix(0.40, mix(0.20, 0.40, k5), drop) * (1.0 + 0.45 * k0 * (bass - 0.35) + 0.45 * k0 * kick) * size;
                vec3 ho = (p * gTurn) * gSpin;
                vec3 hd = (dir * gTurn) * gSpin;
                // Duals within duals: each is a cage of light, and in it the next, turned.
                float dl = dual;
                for (int j = 0; j < 5; j++) {
                    vec3 hn;
                    float th = gmEnter(ho, hd, hk, dl, hn);
                    if (th < 0.0 || th > te) break;
                    vec3 hp = (ho + hd * th) / hk;
                    float s = gmEdge(hp, hn, dl);
                    float fine = 1.2 * px * (run + th) / hk;
                    vec3 own = gmInk(0.17 * float(j) + 0.12 * dot(hn, vec3(1.0, 0.6, 0.3)) - 0.05 * gSwim);
                    float lit = 0.5 + 0.5 * dot(gTurn * (gSpin * hn), gKey);
                    float w = 0.035 + fine;
                    vec3 c = own * (0.08 + 0.55 * lit * lit * lit);
                    c += mix(own, vec3(1.0, 0.92, 0.8), 0.45) * (0.035 / w * smoothstep(w, w * 0.35, s) * (0.9 + 0.6 * mids) + 0.35 * exp(-9.0 * s));
                    float ripple = abs(fract(s * mix(1.5, 9.0, k1) - 0.5 * gSwim) - 0.5);
                    c += own * 0.7 * k1 * smoothstep(0.12 + 7.0 * fine, 0.0, ripple) * smoothstep(0.6, 0.0, 7.0 * fine);
                    col += thr * c;
                    thr *= 0.62;
                    hk *= 0.60;
                    dl = 1.0 - dl;
                    ho.xy = gmTurn2(0.5 + 0.15 * gSwim) * ho.xy;
                    hd.xy = gmTurn2(0.5 + 0.15 * gSwim) * hd.xy;
                }
            }
            p += dir * te;
            run += b > 0 ? te : 0.0;
            P += D * te;
            float side = sign(dot(P, gN[face]));
            vec3 N = gN[face] * side;
            float s1 = 1e3;
            vec3 en = N.yzx;
            for (int i = 0; i < GM_N; i++) {
                if (i == face) continue;
                float a = dot(P, gN[i]);
                float g_ = sign(a);
                float c = dot(N, gN[i]) * g_;
                float s = (gH[i] - abs(a)) / sqrt(max(1.0 - c * c, 1e-3));
                if (s < s1) { s1 = s; en = gN[i] * g_ - N * c; }
            }
            s1 = max(s1, 0.0);
            en = normalize(en);
            vec3 al = cross(N, en);
            float fine = px * run / size;
            float lay = b == 0 ? 1.0 : 1.6;
            vec4 cut = gmCut(s1, dot(P, al), fine * lay);
            vec3 nB = N + gTip * (b == 0 ? 1.0 : mix(0.12, 0.5 * k1 * k1, drop)) * (en * cut.x + al * cut.y);
            // The walls are liquid mirrors: they swell with the tide.
            if (b > 0) nB += gMelt * sin(P.yzx * 3.1 + vec3(0.0, 2.0, 4.0) + 1.5 * gSwim) * s1;
            vec3 n = normalize(gTurn * (nB / gStretch)) * (b == 0 ? 1.0 : -1.0);
            // Light in the edges, and a face lights with its note.
            float wide = 0.006 + 1.2 * fine * lay;
            float edge = 0.006 / wide * smoothstep(wide * 2.2, wide * 0.5, s1) + 0.10 * exp(-26.0 * s1);
            float line_ = 0.004 / wide * smoothstep(wide * 1.6, 0.0, cut.z) * (1.0 + 2.5 * k1 * k1 * drop);
            float note = sndChroma(mod(float(face) * 5.0, 12.0));
            note = note * note * here * (0.2 + 1.8 * k0);
            vec3 own = gmInk(0.13 * float(face % 7) + 0.07 * float(b) + 0.03 * max(cut.w, 0.0));
            float depth = b == 0 ? 0.55 : 1.0;
            vec3 glow = mix(own, vec3(1.0, 0.95, 0.88), 0.30) * edge * (0.75 + 1.2 * gGlint + 0.6 * k0 * kick);
            glow += own * line_ * (0.35 + 0.9 * snare + 0.6 * gGlint);
            glow += own * note * (0.10 + 0.20 * smoothstep(gStep, 0.0, s1)) * (b == 0 ? 0.6 : 1.0);
            // The kick crosses the stone from the middle of each face out.
            float r2 = length(P);
            glow += own * exp(-50.0 * (r2 - 0.7 - 0.9 * gWave) * (r2 - 0.7 - 0.9 * gWave)) * gWaveOn * (0.35 - 0.12 * drop);
            col += thr * glow * depth * gShine;
            float c = max(-dot(dir, n), 0.0);
            if (b == 0) {
                float f = glassFresnel(c, ior);
                way_ = reflect(dir, n);
                give = vec3(min(f * 1.5, 1.0)) * 0.9;
                dir = glassRefract(dir, n, 1.0 / ior);
                thr *= 1.0 - f;
            } else {
                vec3 leave = refract(dir, n, ior);
                float f = dot(leave, leave) > 1e-6 ? glassFresnel(c, ior) : 1.0;
                thr *= mix(vec3(1.0), body, clamp(te * 1.1, 0.0, 1.0));
                // Seen from within the walls are better mirrors, with the world only dimly through them.
                float mirror = max(f, 0.62 * drop);
                give = thr * (1.0 - mirror) * (1.0 - 0.45 * drop);
                way_ = f < 1.0 ? leave : dir;
                part = split;
                dir = reflect(dir, n);
                thr *= mirror * mix(0.96, 0.86, drop);
                if (b == most) give += thr * 0.5;
            }
        }
        if (dot(give, vec3(1.0)) > 0.02) {
            // One look at the world, or three a little apart where the colours split.
            bool wide = part > 0.0 && b < 3;
            for (int i = 0; i < 3; i++) {
                if (!wide && i > 0) break;
                vec3 mask = wide ? vec3(i == 0 ? 1.0 : 0.0, i == 1 ? 1.0 : 0.0, i == 2 ? 1.0 : 0.0) : vec3(1.0);
                vec3 v = normalize(way_ + part * float(i - 1) * (way_ - dir));
                col += give * mask * gmWorld(p, v, (b == 0 && last ? px * (loose > 0.0 ? 3.0 : 1.0) : 3.0 * px + 0.012));
            }
        }
        if (last || max(thr.x, max(thr.y, thr.z)) < 0.04) break;
    }

    if (gRig > 0.0) {
        // What hangs in the open before the first surface: the world behind it has its own.
        if (t < 1.0e4) col += gmTubes(ro, rd, t, px);
        float open_ = rd.y < -0.004 ? min(t, (GM_LAND - ro.y) / rd.y) : t;
        vec3 rig = rigSparks(ro, rd, open_, vec3(0.0), 0.9 * size, 2.0, 0.8 * clock.z, px, gmInk(0.36), hat * (0.4 + 1.2 * k0));
        rig += gmInk(0.55) * rigShafts(ro, rd, open_, vec3(0.0, 4.2, 0.0), 6.0, 0.35 * clock.y) * (0.25 + 1.0 * mids) * (1.0 + clamp(uBackLayer, -1.0, 1.0));
        col += rig * gRig * (0.7 + 0.3 * gShine);
    }
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.18), 0.0);
    col = 1.0 - exp(-col * (1.35 + 0.15 * col));
    fragColor = vec4(grade(col), 1.0);
}
