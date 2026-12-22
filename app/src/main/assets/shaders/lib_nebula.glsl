// The Nebula family's shared kit: gas, dust, stars and the volume step that
// puts them on screen, for galaxies, remnants and clouds you fly through.
//
// WHAT A NEBULA IS, FOR A SHADER
//
// Everything in this family is a participating medium, not a surface. Light
// is EMITTED by hot or ionised gas (the glow), ABSORBED by cold dust (the dark
// lanes that silhouette against it) and, in the 3D styles, SCATTERED toward
// the eye by dust lit from a star. A 2D style fakes all three on one layer:
// an emission field, an absorption field multiplied over it, stars behind
// both. A 3D style integrates the same three along the ray, front to back,
// with nebVolStep() below. The look of the whole family comes from getting
// that one composition right, which is why it lives here rather than in
// twelve copies.
//
// WHY ONE LIBRARY
//
// Twelve styles draw gas. Each of the following is a bug that does not look
// like one until the style has been on a phone for a minute, so each is
// solved once:
//
//   NOISE THAT DOES NOT POP. The octave count is a FLOAT (nebOctaves): the
//   last octave fades in by its fractional part. The Complexity macro (uMorph)
//   and MotionField move uMorph continuously, and an integer octave count
//   stepped the fine detail in and out of the cloud on the music. The fbm
//   normalises by the weight it actually summed, so the mean stays at 0.5
//   however many octaves are in play: the Detail control trims texture, never
//   brightness.
//
//   STARS THAT DO NOT CRACK. nebStars() hashes one star per grid cell and draws
//   it within the cell, its halo included: the jitter shrinks as the star
//   grows so nothing ever reaches the cell border. A star field built that way
//   is continuous across every cell edge, which is what rule 5 of the house
//   style asks of any cell pattern. Each layer is ONE cell lookup, not a loop
//   over stars, so three layers cost three hashes and a few multiplies.
//
//   SPIRALS WITHOUT A SEAM. atan() jumps by 2*pi on the negative-x axis. A
//   log spiral is cos(m * (theta - ln r / tan(pitch))): with m a whole number
//   the jump is m whole turns and vanishes. nebSpiralWave() rounds its arm
//   count, so a style cannot open the seam by passing 2.5.
//
//   A FLIGHT THAT DOES NOT JUMP. The rig's z wraps at 8192 (lib_camera). The
//   3D value noise wraps its lattice z at NEB_Z_WRAP = 256 cells, so a field
//   sampled at world z times a power of two of at least 1/32 lands back on
//   the same lattice cell at the wrap, and octaves with lacunarity exactly 2
//   keep that true at every scale. nebWeb3 is periodic by construction.
//
// THE VOLUME BUDGET
//
// A volume style has ONE loop, bound NEB_VOL_MAX (96), breaking on uSteps
// (the Detail control) and on transmittance under NEB_TRANS_MIN. Inside it:
// at most four noise octaves per sample (nebVolOctaves), one density tap
// toward the light for shading (never a second march - nebLightTap), and a
// step that grows with distance (nebVolDt). nebVolDt also lengthens every
// step when the budget is low, so a short budget still reaches the far side
// of the cloud and draws it coarser instead of cutting it off. Start the march
// at a per-pixel dither (nebDither) so the step pattern reads as fine grain,
// not as contour bands.
//
// THE CUSTOMIZE MACROS
//
// The app's macros move standard scene params. Every Nebula style answers
// them through the helpers below, and at their defaults each is the identity:
// Speed is already in uTime (nebTime) and uFlowTime (nebFlow): ShaderScene
// integrates both, so neither is ever multiplied by Speed; Complexity is uMorph on octaves
// (nebOctaves); Chaos is uWarp and uTurbulence as a curl-like domain warp
// (nebWarp2, nebWarp3) - a curl field rather than a plain displacement
// because it swirls the gas without pinching it into hard bright knots; uTwist
// is applied by view() on the screen, which keeps it from swinging a
// fly-through cloud around the world origin far off the camera's path; Energy
// is uIntensity as a gain on in-shader audio (nebEnergy); Colour is pal();
// Space is view() for the flat styles and the rig for the marched ones.
//
// The style knobs reach each style through the normalization shell (nebIn),
// read as offsets from 0.5 (nebKnob in the newer ones), so off is the tuned
// look. Pillars, Web, Flight and Storm give
// them lib_flame's, lib_opal's and lib_hollow's roles: k0 PULSE the emission,
// k1 TEXTURE the width of a column, a band or a filament, k2 FLOW added to
// Warp's bend (gNebFlow, which nebChaos reads), k3 TONE
// the palette position, k4 BUILD the glow, k5 SPACE the reach. The older
// eight still spend them their own way.
//
// No sound band turns an orbited cloud or rolls a fly-through's view (owner
// 2026-11-12, no style spins to the music).
//
// INCLUDE ORDER: last, after lib_scene_uniforms, lib_scene_motion (nebFlow and
// nebKeyShift read it) and lib_palette (the colour ramps call pal()). It
// includes nothing itself: the native resolver pastes includes again rather
// than skipping them, so a lib that pulled in another would redeclare it.
//
// SET PIECES. Beyond gas, a world holds THINGS: comets, moons, rocks, rings,
// sparks, shock fronts. Those are not marched. Each is a closed-form
// intersection or closest approach (nebRayPoint, nebRaySeg, nebBall, nebDisc),
// costs a few dozen operations whatever the Detail budget, and moves by a
// closed-form function of time (nebOrbit, nebBallistic), so a re-render gets
// the same frame. A solid body clips the march at its hit and is composited
// behind what was integrated (col = acc.rgb + acc.a * body), which is both
// right and cheaper than marching past it. nebSong() reads the music's clocks
// and envelopes once, so every style maps the same song the same way.
//
// PHOTOSENSITIVITY: no helper here but nebSong() reads a hit or event uniform. Twinkle is
// an argument, and it dims stars around their level rather than lifting the
// frame. What moves on a hit is each style's business, and the rule there is:
// move geometry and hue, keep full-frame brightness on SND_INTENSITY.

#define NEB_TAU 6.2831853
#define NEB_PI 3.14159265
/** Hard cap on 2D fbm octaves. */
#define NEB_MAX_OCT 5
/** Hard cap on octaves per volume sample. */
#define NEB_VOL_OCT 4
/** Star-field layers, compile-time ceiling. */
#define NEB_STAR_LAYERS 3
/** The volume loop's constant bound. A style breaks below it on uSteps. */
#define NEB_VOL_MAX 96
/** Transmittance under which a volume ray is done: what is behind cannot show. */
#define NEB_TRANS_MIN 0.02
/** Lattice wrap of the 3D value noise along z, in cells. Divides the rig's 8192 at any power-of-two scale >= 1/32. */
#define NEB_Z_WRAP 256.0

const mat2 NEB_ROT2 = mat2(0.8, 0.6, -0.6, 0.8);

// ---- hashing ------------------------------------------------------------------
//
// Arithmetic hashes, no sin(): sin of a large argument loses its fraction on
// mediump-leaning mobile GPUs and the noise turns into stripes.

float nebHash(vec2 p) {
    vec3 q = fract(p.xyx * vec3(0.1173, 0.1279, 0.1091));
    q += dot(q, q.yzx + 19.19);
    return fract((q.x + q.y) * q.z);
}

vec2 nebHash22(vec2 p) {
    vec3 q = fract(p.xyx * vec3(0.1173, 0.1279, 0.1091));
    q += dot(q, q.yzx + 19.19);
    return fract((q.xx + q.yz) * q.zy);
}

float nebHash3(vec3 p) {
    p = fract(p * vec3(0.1173, 0.1279, 0.1091));
    p += dot(p, p.zyx + 19.19);
    return fract((p.x + p.y) * p.z);
}

/** A hash of a counter (floor(SND_HIT_TIME), SND_CUT_COUNT), 0..1. */
float nebHash1(float n) {
    return nebHash(vec2(n * 1.618, n * 0.413 + 3.7));
}

mat2 nebRot(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, s, -s, c);
}

// ---- the Customize macros -------------------------------------------------------

/** Animation time under the Speed macro. */
float nebTime() {
    return uTime;  // already integrates Speed (ShaderScene::update)
}

/** Travel under the Speed macro: uFlowPhase only ever advances, loudness sets its rate. */
float nebFlow() {
    return uFlowTime;
}

/** The Energy macro as a gain on in-shader audio, clamped so a high setting cannot fling gas off screen. */
float nebEnergy() {
    return clamp(uIntensity, 0.0, 2.0);
}

// ---- the normalization shell ---------------------------------------------------
//
// Every input a Nebula style is shaped by is read once, normalized, in nebIn()
// (NebIn): from the params and the six knobs and NEVER from the sound frame, so
// what moves on the music is the reaction matrix, which moves those params and
// knobs (the owner's rule: no hardcoded reactions). The sound each style
// already heard stays where it was, on top of the mapped values.
//
//   input    driver      0..1, rest
//   pulse    k0 PULSE    0.5   the emission, a beat's knot or ring
//   texture  k1 TEXTURE  0.5   a column's, band's, sheet's or filament's width, grain
//   flow     k2 FLOW     0.5   added to Warp's share of Chaos (gNebFlow), a spread, a fold
//   tone     k3 TONE     0.5   the palette position
//   build    k4 BUILD    0.5   the glow, the heat, the feed
//   space    k5 SPACE    0.5   the reach, an orbit's radius, a body's size
//   warp     Warp        0     Chaos (nebChaos; read clamped 0..2, as 0..1)
//   chaos    Turbulence  0     Chaos (the same)
//   detail   Morph       0     octaves (nebOctaves)
//   formula  uFormula    0     which of a style's formulas draws (NEB_FORMULA)
//
// Each style calls nebSetup() once in main() and maps every variable it is
// shaped by from those inputs in one block; at rest each is exactly the
// constant it was, so the look the family was tuned at is unchanged.
//
// THE FIELD. A volume style defines its medium as `NebHit nebMap(vec3 p, float
// oct)` (oct: the octave budget of this sample; the light taps ask for fewer),
// with `struct NebHit { float dens; ... }` holding the density the march
// integrates and whatever else the style reads there, and includes
// lib_nebula_field after it: nebField(p, oct) there is the one entry its march
// and its light taps read the medium through. It writes no global. NEB_GROW is
// where lib_grow applies (nebGrow, in lib_nebula_field; it carries the octave
// count, which a volume's light tap lowers, so its hook takes three arguments).

/**
 * GROW AND LAYERS, lib_grow (Spawn, Fractal, Front and Back layer): the style's
 * medium F at p grown by nebGrow (lib_nebula_field, defined after the style's
 * map, where this expands): exactly F(p, oct) while all four rest.
 */
#define NEB_GROW(p, oct, F) nebGrow(p, oct)
/**
 * Formula (uFormula): 0.0, each style's one formula. No Nebula style keeps
 * alternatives yet, so none reads uFormula; a style that grows a second reads
 * uFormula here and joins Catalogue.cpp's formula styles in the same commit.
 */
#define NEB_FORMULA 0.0

/** The normalized inputs (see above): knobs 0..1 resting at 0.5, amounts 0..1 resting at 0. */
struct NebIn {
    float pulse;
    float texture;
    float flow;
    float tone;
    float build;
    float space;
    float warp;
    float chaos;
    float detail;
    float formula;
};

/** Every input from the params and the knobs, never from the sound frame. */
NebIn nebIn() {
    NebIn n;
    n.pulse = clamp(uKnob[0], 0.0, 1.0);
    n.texture = clamp(uKnob[1], 0.0, 1.0);
    n.flow = clamp(uKnob[2], 0.0, 1.0);
    n.tone = clamp(uKnob[3], 0.0, 1.0);
    n.build = clamp(uKnob[4], 0.0, 1.0);
    n.space = clamp(uKnob[5], 0.0, 1.0);
    n.warp = 0.5 * clamp(uWarp, 0.0, 2.0);
    n.chaos = 0.5 * clamp(uTurbulence, 0.0, 2.0);
    n.detail = clamp(uMorph, 0.0, 1.0);
    n.formula = NEB_FORMULA;
    return n;
}

/** This frame's inputs (nebSetup). */
NebIn gNebIn;

/** Reads the inputs once, first thing in main(); the style maps its variables from what it returns. */
NebIn nebSetup() {
    gNebIn = nebIn();
    return gNebIn;
}

/** Knob input i (0 PULSE .. 5 SPACE), 0..1, for a style that reads its knobs by index. */
float nebKnobIn(int i) {
    if (i == 0) return gNebIn.pulse;
    if (i == 1) return gNebIn.texture;
    if (i == 2) return gNebIn.flow;
    if (i == 3) return gNebIn.tone;
    if (i == 4) return gNebIn.build;
    return gNebIn.space;
}

/** A knob input on its range: `rest` exactly at n = 0.5, rest * (1 -+ span) at n = 0 and 1. */
float nebAt(float n, float rest, float span) {
    return rest * (1.0 + span * (2.0 * n - 1.0));
}

/** A knob input as an offset: exactly 0 at n = 0.5, -+ span / 2 at n = 0 and 1. */
float nebShift(float n, float span) {
    return span * (n - 0.5);
}

/**
 * k2 FLOW's offset, set by a style that gives the knobs lib_flame's roles (its
 * nebKnob(2)); 0 in every other style, where nebChaos is what it always was.
 */
float gNebFlow = 0.0;

/** Chaos as one amount, 0 at the defaults: FLOW adds to Warp's share, never below none. */
float nebChaos() {
    return 0.5 * max(2.0 * gNebIn.warp + 0.5 * gNebFlow, 0.0) + 0.35 * (2.0 * gNebIn.chaos);
}

/**
 * The octave count for this frame, as a float (the last octave fades in by
 * its fraction): `full` at the defaults, up to two more with Complexity, one
 * fewer when the Detail budget is low (uSteps < 80). Uniform-only: call it
 * once in main().
 */
float nebOctaves(float full) {
    float n = full + 2.0 * gNebIn.detail;
    n -= uSteps < 80.0 ? 1.0 : 0.0;
    return clamp(n, 1.0, float(NEB_MAX_OCT));
}

/** nebOctaves capped for a volume sample, never past NEB_VOL_OCT. */
float nebVolOctaves(float full) {
    return min(nebOctaves(full), float(NEB_VOL_OCT));
}

/**
 * A palette offset that follows the detected key, gated by how sure the
 * detector is. sin of the hue rather than the hue itself: uKeyHue is circular
 * and pal() is not periodic in 1 unless the hue span happens to be, so the
 * raw value would jump colour when the key crosses 0.
 */
float nebKeyShift(float amount) {
    return amount * uKeyStrength * sin(NEB_TAU * uKeyHue);
}

/** Style knob i as its offset from 0.5: exactly 0 while Note & key reactions are off. */
float nebKnob(int i) {
    return nebKnobIn(i) - 0.5;
}

// ---- noise ---------------------------------------------------------------------

/** 2D value noise, smooth fade, 0..1. Four hashes. */
float nebValue2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = nebHash(i);
    float b = nebHash(i + vec2(1.0, 0.0));
    float c = nebHash(i + vec2(0.0, 1.0));
    float d = nebHash(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

/**
 * 2D gradient noise, quintic fade, about -1..1. Zero on every lattice point,
 * so its zero set is a web of smooth curves: that is what nebRidged2 sharpens
 * into filaments.
 */
float nebGrad2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    vec2 ga = nebHash22(i) * 2.0 - 1.0;
    vec2 gb = nebHash22(i + vec2(1.0, 0.0)) * 2.0 - 1.0;
    vec2 gc = nebHash22(i + vec2(0.0, 1.0)) * 2.0 - 1.0;
    vec2 gd = nebHash22(i + vec2(1.0, 1.0)) * 2.0 - 1.0;
    float va = dot(ga, f);
    float vb = dot(gb, f - vec2(1.0, 0.0));
    float vc = dot(gc, f - vec2(0.0, 1.0));
    float vd = dot(gd, f - vec2(1.0, 1.0));
    return 1.6 * mix(mix(va, vb, u.x), mix(vc, vd, u.x), u.y);
}

/**
 * 3D value noise, 0..1. Eight hashes. The lattice wraps along z every
 * NEB_Z_WRAP cells (see "a flight that does not jump" above).
 */
float nebValue3(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    vec3 u = f * f * (3.0 - 2.0 * f);
    float z0 = mod(i.z, NEB_Z_WRAP);
    float z1 = mod(i.z + 1.0, NEB_Z_WRAP);
    float a = nebHash3(vec3(i.x, i.y, z0));
    float b = nebHash3(vec3(i.x + 1.0, i.y, z0));
    float c = nebHash3(vec3(i.x, i.y + 1.0, z0));
    float d = nebHash3(vec3(i.x + 1.0, i.y + 1.0, z0));
    float e = nebHash3(vec3(i.x, i.y, z1));
    float g = nebHash3(vec3(i.x + 1.0, i.y, z1));
    float h = nebHash3(vec3(i.x, i.y + 1.0, z1));
    float k = nebHash3(vec3(i.x + 1.0, i.y + 1.0, z1));
    float lo = mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
    float hi = mix(mix(e, g, u.x), mix(h, k, u.x), u.y);
    return mix(lo, hi, u.z);
}

/**
 * fbm of value noise, 0..1 with mean 0.5 at any octave count. `oct` from
 * nebOctaves: a float, the last octave weighted by its fraction. Octaves turn
 * as they shrink so the lattice never lines up into a grid.
 */
float nebFbm2(vec2 p, float oct) {
    float s = 0.0;
    float n = 0.0;
    float a = 0.5;
    for (int i = 0; i < NEB_MAX_OCT; i++) {
        float w = clamp(oct - float(i), 0.0, 1.0);
        if (w <= 0.0) break;
        s += a * w * nebValue2(p);
        n += a * w;
        p = NEB_ROT2 * p * 2.03 + vec2(1.7, 9.2);
        a *= 0.5;
    }
    return s / max(n, 1e-4);
}

/**
 * Ridged gradient fbm, 0..1: each octave is (1 - |noise|)^2, a crest along
 * the noise's zero curves. Long thin filaments - shock fronts, the Veil.
 * Stretch p along one axis before the call and the crests run along it.
 */
float nebRidged2(vec2 p, float oct) {
    float s = 0.0;
    float n = 0.0;
    float a = 0.5;
    for (int i = 0; i < NEB_MAX_OCT; i++) {
        float w = clamp(oct - float(i), 0.0, 1.0);
        if (w <= 0.0) break;
        float v = 1.0 - abs(nebGrad2(p));
        s += a * w * v * v;
        n += a * w;
        p = NEB_ROT2 * p * 2.07 + vec2(3.1, -4.7);
        a *= 0.55;
    }
    return s / max(n, 1e-4);
}

/**
 * 3D fbm for a volume sample, 0..1 with mean 0.5. At most NEB_VOL_OCT
 * octaves whatever `oct` says. Lacunarity exactly 2 and no rotation between
 * octaves, so every octave keeps the z wrap (the decorrelating offset is a
 * constant and does not disturb it).
 */
float nebFbm3(vec3 p, float oct) {
    float s = 0.0;
    float n = 0.0;
    float a = 0.5;
    for (int i = 0; i < NEB_VOL_OCT; i++) {
        float w = clamp(oct - float(i), 0.0, 1.0);
        if (w <= 0.0) break;
        s += a * w * nebValue3(p);
        n += a * w;
        p = p * 2.0 + vec3(5.31, 1.73, 3.37);
        a *= 0.5;
    }
    return s / max(n, 1e-4);
}

// ---- Chaos: a curl-like domain warp -----------------------------------------------

/** nebVolOctaves before the Detail budget's cut: what the count would be with the budget to spare. */
float nebVolOctavesFull(float full) {
    return min(clamp(full + 2.0 * gNebIn.detail, 1.0, float(NEB_MAX_OCT)), float(NEB_VOL_OCT));
}

/**
 * How widely nebFbm3 spreads about 0.5 at `oct` octaves, relative units. Fewer octaves spread wider, so a
 * threshold on the fbm passes more of it: scale the fbm about 0.5 by nebFbmSpread(full) / nebFbmSpread(cut)
 * and a budget-cut count fills the share of space the full count does. Uniform-only: call it in main().
 */
float nebFbmSpread(float oct) {
    vec4 w = vec4(0.5, 0.25, 0.125, 0.0625) * clamp(oct - vec4(0.0, 1.0, 2.0, 3.0), 0.0, 1.0);
    return length(w) / max(w.x + w.y + w.z + w.w, 1e-4);
}

/**
 * Chaos in 2D: displace p along the curl of a slow value-noise potential (the
 * gradient turned a quarter turn). A curl field is divergence-free, so the
 * gas swirls and shears instead of piling into bright knots. Three noise
 * taps, all skipped at the default.
 */
vec2 nebWarp2(vec2 p, float t) {
    float k = nebChaos();
    if (k <= 1e-4) return p;
    vec2 q = p * 1.1 + vec2(t * 0.05, -t * 0.04);
    const float e = 0.2;
    float n0 = nebValue2(q);
    float gx = nebValue2(q + vec2(e, 0.0)) - n0;
    float gy = nebValue2(q + vec2(0.0, e)) - n0;
    return p + k * 0.3 * vec2(gy, -gx) / e;
}

/**
 * Chaos in 3D: an analytic swirl in the same spirit. Each component depends
 * only on the other two coordinates, so the field is exactly divergence-free,
 * at six trig calls instead of the six noise taps a differenced curl would
 * cost inside a volume loop. Skipped at the default. (It does not wrap with
 * the rig's travel; at the default amount there is nothing to wrap.)
 */
vec3 nebWarp3(vec3 p, float t) {
    float k = nebChaos();
    if (k <= 1e-4) return p;
    vec3 q = p * 0.9 + vec3(0.0, t * 0.07, t * 0.05);
    return p + k * 0.35 * vec3(sin(q.y * 1.3) + cos(q.z * 1.1),
                               sin(q.z * 1.2) + cos(q.x * 1.4),
                               sin(q.x * 1.1) + cos(q.y * 1.3));
}

// ---- stars ---------------------------------------------------------------------------

/** Star colour from a 0..1 temperature: red-orange through white to blue. */
vec3 nebStarTint(float h) {
    vec3 cool = vec3(1.0, 0.70, 0.46);
    vec3 warm = vec3(1.0, 0.95, 0.88);
    vec3 hot = vec3(0.70, 0.82, 1.0);
    return h < 0.5 ? mix(cool, warm, h * 2.0) : mix(warm, hot, h * 2.0 - 1.0);
}

/**
 * A layered star field, additive colour.
 *
 *   p         plane coordinates (view() units, or nebSky() for a 3D style)
 *   density   cells per unit on the nearest layer; each further layer is finer
 *   layers    1..NEB_STAR_LAYERS
 *   drift     parallax offset: the nearest layer moves by all of it, further
 *             ones by less, so one travel vector reads as depth
 *   size      star size scale, 1 = normal
 *   fill      fraction of cells that hold a star (0..1); vary it across the
 *             plane for a cluster or a disk, evaluated where you like - the
 *             cut-off is soft, so a fill that varies does not slice a star
 *   twinkle   0..1, how far stars scintillate (pass the hats). Dims around
 *             the level rather than adding: no hit lifts the frame.
 *
 * One cell lookup per layer: the star and its halo stay within their cell
 * (see the header), so the field is continuous across every border.
 */
vec3 nebStars(vec2 p, float density, int layers, vec2 drift, float size, float fill, float twinkle, float t) {
    vec3 acc = vec3(0.0);
    float px = 2.0 / max(uResolution.y, 1.0);
    for (int i = 0; i < NEB_STAR_LAYERS; i++) {
        if (i >= layers) break;
        float fi = float(i);
        float depth = 1.0 / (1.0 + fi * 0.9);
        float scale = density * (1.0 + fi * 0.85);
        vec2 q = (p + drift * depth) * scale + fi * vec2(17.3, 41.9);
        vec2 cell = floor(q);
        vec2 f = q - cell - 0.5;
        vec2 h2 = nebHash22(cell);
        float h = nebHash(cell + 71.3);
        float on = 1.0 - smoothstep(fill - 0.02, fill, h);
        float rel = clamp(h / max(fill, 1e-3), 0.0, 1.0);
        float bright = mix(1.0, 0.07, sqrt(rel)) * depth;
        // At least a pixel wide, never so wide that the halo leaves the cell.
        float r = min(max(size * mix(0.10, 0.03, rel), px * scale * 0.9), 0.12);
        vec2 off = (h2 - 0.5) * 2.0 * max(0.45 - 2.5 * r, 0.0);
        float d = length(f - off);
        float core = max(1.0 - d / r, 0.0);
        float halo = max(1.0 - d / (2.5 * r), 0.0);
        float shape = core * core + 0.16 * halo * halo;
        float tw = 1.0 - clamp(twinkle, 0.0, 1.0) * 0.65 * (0.5 + 0.5 * sin(t * (4.0 + 6.0 * h2.y) + h * 40.0));
        tw *= 0.9 + 0.1 * sin(t * (0.7 + h2.x) + h * 17.0);
        acc += nebStarTint(h2.y) * shape * bright * on * tw;
    }
    return acc;
}

/** A sky-plane coordinate for a 3D style's background stars, continuous for any ray not looking straight back. */
vec2 nebSky(vec3 rd) {
    return rd.xy / (1.0 + max(rd.z, -0.9)) * 1.6;
}

// ---- colour ramps ----------------------------------------------------------------------

/** Saturate a colour without changing its peak: k = 0 leaves it alone. */
vec3 nebRich(vec3 c, float k) {
    c = max(c, 0.0);
    float peak = max(c.r, max(c.g, c.b));
    vec3 d = pow(c, vec3(1.0 + max(k, 0.0)));
    return d / max(max(d.r, max(d.g, d.b)), 1e-4) * peak;
}

/**
 * Emission colour of gas at palette position `t` and temperature `heat`
 * (0 cold, 1 white-hot). Emission lines are saturated, so the palette is
 * deepened first; heat then washes it toward white the way an overexposed
 * core does.
 */
vec3 nebEmission(float t, float heat) {
    vec3 c = nebRich(pal(t), 0.6);
    float h = clamp(heat, 0.0, 1.0);
    return mix(c, vec3(1.0, 0.96, 0.92), h * h * 0.8);
}

/**
 * Per-channel extinction of dust, for exp(-tau * nebAbsorption(t)). Real dust
 * reddens - it stops blue more than red - so the base is a reddening law; a
 * quarter of it is the complement of the palette, so the lanes take a tint
 * that belongs to the scene.
 */
vec3 nebAbsorption(float t) {
    return mix(vec3(0.75, 1.0, 1.3), 1.6 - pal(t), 0.25);
}

// ---- spiral arms ------------------------------------------------------------------------

/**
 * The log-spiral arm wave at p (galaxy plane, centre at the origin), -1..1:
 * cos(m * (theta - ln r / tan(pitch)) - phase). `arms` is rounded to a whole
 * number so the atan seam cancels; `pitch` is the arms' pitch angle in
 * radians (0.2 tight, 0.5 open); `phase` turns the PATTERN, not the frame.
 * Near the centre the arms wind infinitely tight, so the wave fades to 0
 * inside r = 0.1: cover that with a bulge.
 */
float nebSpiralWave(vec2 p, float arms, float pitch, float phase) {
    float m = max(floor(arms + 0.5), 1.0);
    float r = max(length(p), 1e-4);
    float th = (abs(p.y) + abs(p.x) > 0.0 ? atan(p.y, p.x) : 0.0);
    float w = cos(m * (th - log(r) / tan(pitch)) - phase);
    return w * smoothstep(0.02, 0.1, r);
}

/** Arm density 0..1 from the wave: `sharp` 1 is a broad sine, higher narrows the arms. */
float nebSpiral(vec2 p, float arms, float pitch, float phase, float sharp) {
    return pow(0.5 + 0.5 * nebSpiralWave(p, arms, pitch, phase), sharp);
}

// ---- the cosmic web ------------------------------------------------------------------------

/**
 * A cheap 3D cell-edge field: x = distance to the nearest edge of the unit
 * cubic lattice, y = distance to the nearest lattice vertex. Every point's
 * distance to its nearest grid plane is continuous, so both fields are
 * continuous across every cell face with no neighbour search - the price of
 * a true Voronoi (27 cells per tap) is out of reach inside a volume loop.
 * Warp q first and union two turned lattices and the regular grid reads as
 * a web of filaments meeting in knots. Both are true distances in q units,
 * so a march may skip empty space by them.
 */
vec2 nebWeb3(vec3 q) {
    vec3 m = 0.5 - abs(fract(q) - 0.5);
    float e = min(min(length(m.xy), length(m.yz)), length(m.xz));
    return vec2(e, length(m));
}

// ---- volume integration ------------------------------------------------------------------

/**
 * One front-to-back step through a medium of extinction `sigma` (per world
 * unit) whose in-scattered plus emitted radiance is `emit`, over length dt.
 * acc.rgb is the colour so far, acc.a the transmittance (start it at 1). The
 * step's opacity is 1 - exp(-sigma dt), exact for any step length, so a
 * longer step at low Detail does not change how opaque the cloud is.
 */
void nebVolStep(inout vec4 acc, vec3 emit, float sigma, float dt) {
    float a = 1.0 - exp(-max(sigma, 0.0) * dt);
    acc.rgb += acc.a * a * emit;
    acc.a *= 1.0 - a;
}

/**
 * The emissive form, for a medium that glows more than it blocks (filaments,
 * hot gas): emission per unit length added in full, extinction applied after.
 */
void nebVolEmit(inout vec4 acc, vec3 emission, float sigma, float dt) {
    acc.rgb += acc.a * emission * dt;
    acc.a *= exp(-max(sigma, 0.0) * dt);
}

/**
 * The step length at distance t: dt0 + t * grow, lengthened when the Detail
 * budget is short so the march still reaches the far side of the volume. Never
 * shortened for a budget past NEB_VOL_MAX: the loop cannot spend those steps,
 * so a shorter step there only stopped the march short of the far side.
 */
float nebVolDt(float t, float dt0, float grow) {
    return (dt0 + t * grow) * clamp(96.0 / max(uSteps, 1.0), 96.0 / float(NEB_VOL_MAX), 2.5);
}

/** A per-pixel 0..1 offset for the first step: banding becomes fine grain. */
float nebDither() {
    return nebHash(gl_FragCoord.xy);
}

/** Ray against a sphere: (enter, exit), enter clamped to 0; exit < 0 is a miss. */
vec2 nebSphere(vec3 ro, vec3 rd, vec3 centre, float radius) {
    vec3 oc = ro - centre;
    float b = dot(oc, rd);
    float h = b * b - (dot(oc, oc) - radius * radius);
    if (h < 0.0) return vec2(-1.0);
    h = sqrt(h);
    return vec2(max(-b - h, 0.0), -b + h);
}

/**
 * Fake lighting from ONE extra density tap toward the light: how much of the
 * light survives the material just ahead of the sample. A real light march
 * inside the volume loop would square its cost; one tap gets the bright rim
 * on the lit side and the dark core, which is most of what the eye reads.
 */
float nebLightTap(float densityTowardLight, float k) {
    return exp(-k * max(densityTowardLight, 0.0));
}

/**
 * Henyey-Greenstein phase, scaled so isotropic is 1. g > 0 scatters forward:
 * dust lit from behind glows at its rim, which is the whole look of a
 * backlit pillar.
 */
float nebPhase(float cosTheta, float g) {
    float d = 1.0 + g * g - 2.0 * g * cosTheta;
    return (1.0 - g * g) / max(d * sqrt(d), 1e-4);
}

// ---- the song -----------------------------------------------------------------------------

/** The music as a style's set pieces hear it: hits as envelopes, time as clocks, form as a few amounts. */
struct NebSong {
    float kick;    // envelopes 0..1
    float snare;
    float hat;
    float beats;   // beats so far, continuous within a beat
    float bars;    // bars so far, continuous within a bar
    float phrase;  // 0..1 across the eight bars of the phrase
    float build;   // 0..1 while a build is under way
    float surge;   // 1 at a drop or surge, falling over about two seconds
    float sect;    // a 0..1 constant per song section; a returning chorus gets its old one back
    float calm;    // 0 in a loud section .. 1 in an intro, breakdown or outro
};

NebSong nebSong() {
    NebSong m;
    m.kick = clamp(SND_KICK_ENV * uSoundDrive, 0.0, 1.0);
    m.snare = clamp(SND_SNARE_ENV * uSoundDrive, 0.0, 1.0);
    m.hat = clamp(SND_HAT_ENV * uSoundDrive, 0.0, 1.0);
    m.beats = SND_BEAT_COUNT + SND_BEAT_PHASE;
    m.bars = SND_BAR_COUNT + SND_BAR_PHASE;
    m.phrase = clamp(SND_PHRASE_PHASE, 0.0, 1.0);
    m.build = clamp(SND_BUILD_UP, 0.0, 1.0);
    m.surge = clamp(SND_HELD_SURGE, 0.0, 1.0);
    m.sect = fract(SND_SECTION_ID * 0.381966 + 0.13);
    // GEODE_SECTION_*: intro 0, verse 1, build 2, drop 3, breakdown 4, outro 5.
    float s = SND_SECTION_STATE;
    m.calm = (s < 0.5 || s > 3.5) ? 1.0 : 0.0;
    return m;
}

// ---- motion -------------------------------------------------------------------------------

/** A fixed unit vector per seed, evenly spread over the sphere. */
vec3 nebDir(float seed) {
    float z = 2.0 * nebHash1(seed) - 1.0;
    float a = NEB_TAU * nebHash1(seed + 17.3);
    return vec3(sqrt(max(1.0 - z * z, 0.0)) * vec2(cos(a), sin(a)), z);
}

/** A point on a circular orbit of radius r: the plane tipped `incl` off xz, its node turned `node`. */
vec3 nebOrbit(float r, float incl, float node, float phase) {
    vec3 p = vec3(cos(phase), 0.0, sin(phase)) * r;
    p.yz = nebRot(incl) * p.yz;
    p.xz = nebRot(node) * p.xz;
    return p;
}

/** Thrown from o at velocity v against drag (per unit age) under a pull g: closed form, so any age is exact. */
vec3 nebBallistic(vec3 o, vec3 v, vec3 g, float drag, float age) {
    float k = max(drag, 1e-3);
    return o + v * (1.0 - exp(-k * age)) / k + 0.5 * g * age * age;
}

/** A front at `front` seen from distance x: 1 on it, falling off with `width`. */
float nebFront(float x, float front, float width) {
    float d = (x - front) / width;
    return exp(-d * d);
}

// ---- set pieces ---------------------------------------------------------------------------

/** The ray's distance from point c; t is where it passes closest. A point behind the eye is far away. */
float nebRayPoint(vec3 ro, vec3 rd, vec3 c, out float t) {
    t = dot(c - ro, rd);
    return t > 0.0 ? length(ro + rd * t - c) : 1e3;
}

/** A point of light of radius r: a hard core at least a pixel wide inside a soft halo. */
float nebPoint(vec3 ro, vec3 rd, vec3 c, float r) {
    float t;
    float d = nebRayPoint(ro, rd, c, t);
    float px = max(t, 0.0) * 2.0 / (max(uCamFocal, 0.1) * max(uResolution.y, 1.0));
    float s = max(r, px);
    float x = d / s;
    return (exp(-x * x) + 0.18 / (1.0 + 0.4 * x * x * x)) * min(1.0, r * r / (s * s) * 2.0);
}

/**
 * A streak from a (bright) to b (faded): a comet's tail, a meteor, a bolt's leg.
 * Returns its brightness where the ray passes, w the width at the head.
 */
float nebStreak(vec3 ro, vec3 rd, vec3 a, vec3 b, float w) {
    vec3 ab = b - a;
    vec3 ao = a - ro;
    float abab = dot(ab, ab);
    float abd = dot(ab, rd);
    float k = clamp((abd * dot(ao, rd) - dot(ao, ab)) / max(abab - abd * abd, 1e-5), 0.0, 1.0);
    vec3 p = a + ab * k;
    float t = dot(p - ro, rd);
    if (t <= 0.0) return 0.0;
    float d = length(ro + rd * t - p);
    float px = t * 2.0 / (max(uCamFocal, 0.1) * max(uResolution.y, 1.0));
    float s = max(w * (1.0 + 2.5 * k), px);
    float x = d / s;
    float fade = 1.0 - k;
    return exp(-x * x) * fade * fade * min(1.0, w * (1.0 + 2.5 * k) / s);
}

/** A solid ball: the ray's hit distance, or -1. */
float nebBall(vec3 ro, vec3 rd, vec3 c, float r) {
    vec3 oc = ro - c;
    float b = dot(oc, rd);
    float h = b * b - dot(oc, oc) + r * r;
    if (h < 0.0) return -1.0;
    float t = -b - sqrt(h);
    return t > 0.0 ? t : -1.0;
}

/**
 * A ball's skin lit from direction L: banded by a cheap noise on its normal
 * (spun by `spin`), dark on the night side with a rim in `rim`.
 */
vec3 nebPlanet(vec3 n, vec3 rd, vec3 L, vec3 base, vec3 rim, float spin) {
    vec3 m = n;
    m.xz = nebRot(spin) * m.xz;
    float band = nebValue3(m * vec3(2.0, 7.0, 2.0)) * 0.7 + nebValue3(m * 6.0) * 0.5;
    float day = smoothstep(-0.15, 0.7, dot(n, L));
    float edge = 1.0 - max(dot(n, -rd), 0.0);
    return base * (0.3 + band) * (0.04 + day) + rim * edge * edge * edge * (0.25 + 0.75 * day);
}

/**
 * A flat annulus round c with normal n between radii r0 and r1: coverage 0..1
 * with soft edges, t the hit distance and x the 0..1 place across it.
 */
float nebDisc(vec3 ro, vec3 rd, vec3 c, vec3 n, float r0, float r1, out float t, out float x) {
    float dn = dot(rd, n);
    x = 0.0;
    t = abs(dn) < 1e-4 ? -1.0 : dot(c - ro, n) / dn;
    if (t <= 0.0) return 0.0;
    float rho = length(ro + rd * t - c);
    x = (rho - r0) / max(r1 - r0, 1e-4);
    return smoothstep(0.0, 0.12, x) * (1.0 - smoothstep(0.8, 1.0, x));
}

/** A thin spherical shell seen through: bright on its limb, where the ray runs along the skin. */
float nebShell(vec3 ro, vec3 rd, vec3 c, float radius, float w) {
    float t;
    float d = nebRayPoint(ro, rd, c, t);
    return nebFront(d, radius, w) + 0.12 * (1.0 - smoothstep(radius - w, radius + w, d)) * step(0.0, t);
}

/** A comet: its head and the tail streaming along `tail`, in colour `col`. */
vec3 nebComet(vec3 ro, vec3 rd, vec3 head, vec3 tail, float r, vec3 col) {
    // A ray that passes nowhere near skips the work: the same picture, far cheaper.
    float t;
    if (nebRayPoint(ro, rd, head, t) > length(tail) + 12.0 * r) return vec3(0.0);
    return mix(col, vec3(1.0), 0.6) * nebPoint(ro, rd, head, r) * 1.4 + col * nebStreak(ro, rd, head, head + tail, r * 0.8);
}

// ---- set pieces along a flight ------------------------------------------------------------
//
// A flown world repeats its landmarks in slabs of `spacing` world units along z.
// spacing divides 8192, and the seed is the slab's number modulo the slabs in one
// wrap, so the rig's wrap never shows.

/** Slab k's landmark: within `spread` of the z axis (x, y), somewhere in its slab. seed is its hash counter. */
vec3 nebAlong(float k, float spacing, vec2 spread, float salt, out float seed) {
    seed = mod(k, 8192.0 / spacing) * 3.71 + salt;
    vec3 h = vec3(nebHash1(seed), nebHash1(seed + 1.3), nebHash1(seed + 2.9));
    return vec3((h.xy - 0.5) * 2.0 * spread, (k + 0.15 + 0.7 * h.z) * spacing);
}

/** A landmark's visibility at dz ahead of the eye: in from the distance, out as it passes. */
float nebAlongFade(float dz, float far) {
    return smoothstep(0.4, 2.0, dz) * (1.0 - smoothstep(far * 0.65, far, dz));
}
