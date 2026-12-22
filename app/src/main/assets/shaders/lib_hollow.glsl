// The Hollows family: flights through the inside of things, sinew tunnels,
// carved caves, ribs, bone; dark walls under blacklight, their carving glowing.
//
// WHAT IS DRAWN. Each style gives one distance to its walls, hollowMap(p),
// positive in the open air, and a relief coordinate beside it. The library
// cuts a fine groove into the wall at every whole number of that coordinate
// and lights the groove, so the carving is real relief that the light catches
// and that glows by itself, the way paint does under a blacklight. The ray is
// sphere-traced to the wall and shaded once: a lamp at the eye that falls off
// with distance, a rim light on every edge that turns away, one cheap
// occlusion tap, the glowing grooves, and a depth haze whose hue runs through
// the palette with distance, so far walls are a different colour to near ones.
//
// COST. One loop of HOLLOW_STEPS steps (72 at the default Detail, 90 at
// most), each one hollowMap; the hit adds four for its normal and one for
// occlusion, so at most 95 hollowMap per pixel. The maps are tubes, lattice
// terms and smooth unions; no noise octaves and no texture. The palette is read five times per pixel before the loop
// (hollowSetup) and mixed after.
// The loose bodies add HOLLOW_MOTES (at most 8) closed-form points per pixel, outside the march.
//
// THE CONTROLS, read normalized through lib_neon:
//
//   Morph       gHollowForm   the place's own metamorphosis, named by each style
//   Warp        gHollowFlow   hollowBend(): the passage twists about the way
//                             ahead and its walls swell and pinch; the way
//                             itself stays open
//   Turbulence  gHollowChaos  a ripple over the walls
//   Intensity   neonGlow()    the emission
//   k0 PULSE the emission, k1 TEXTURE the groove's depth, k2 FLOW the bend,
//   k3 TONE the palette position, k4 BUILD the grooves' glow, k5 SPACE the reach.
//
// THE WORLD each style adds (all closed-form of uTime, the sound frame, uCamPos and position, so a
// re-render of a recording draws the same picture):
//   hollowMap    the walls, and solid things in them (hollowAdd, material 1 and 2)
//   hollowSkin   the surface's own light and material: what the music writes on this place
//   hollowMote   up to HOLLOW_MOTES loose glowing bodies (fish, bees, drops, pulses), drawn
//                along the ray in front of the wall, no march steps
//   hollowBack   the far end of the way
// The shared ear (hollowSetup): kick, snare, hat envelopes; beat, bar and phrase position; section;
// build-up and drop; chroma and EQ through lib_sound. Every one is times SND_DRIVE, so silence rests.
// Two rings travel the passage for every style: the kick's runs away from the eye as its envelope
// falls, the snare's comes toward it.
//
// THE SOUND on the walls' bend, heard the way the older families hear it (lib_dive, lib_neon):
// lib_sound's shaped reads, in hollowSetup(), on the motion only, never on a
// colour, a brightness or a beat.
//
//   gHollowSwell  the low band, sndShaped(SND_LOW), deepens the Warp's swell
//   and pinch of the walls, never past the Warp's own reach.
//
// It is times SND_DRIVE, the music's absolute magnitude (lib_sound): how
// MUCH moves follows how loud and dense the music is, never the song's own
// average, and the band only shapes the push. sndShaped scales it by Audio
// drive (uSoundDrive). Like Dive and Glass, no style here has a spin rate
// (catalogue::spinRate, owner 2026-11-12), so Spin does not turn it.
// No sound band turns it either: the mids' push round the way ahead is gone
// (owner 2026-11-12, no style spins to the music).
//
// The reaction matrix moves the params above; the world's own hits come from the envelopes. uTime
// stops in silence and SND_DRIVE falls to 0, so everything here comes to rest.
//
// The world repeats along z every HOLLOW_PERIOD (16, dividing the rig's 8192),
// and every clock phase is whole cycles per uTime wrap (HOLLOW_RATE). The eye
// is held inside gHollowBore of the axis, where every style keeps open air.
//
// INCLUDE ORDER: after lib_scene_uniforms (with VIEW_OWNS_SHAPE),
// lib_scene_motion, lib_camera, lib_palette, lib_scene_grade and lib_neon.
// The style then defines vec2 hollowMap(vec3 p), its walls at p (x the
// distance to the nearest one, positive in the air, y the relief coordinate,
// a groove at every whole number), and after it includes lib_hollow_march,
// which calls it.

#define HOLLOW_TAU 6.2831853
#define HOLLOW_MAX_STEPS 90
/** uSteps (64..128 by Detail, 102 at its default, less at a lower march scale) on this loop: a cap at 72 left Detail and the march scale dead above it. */
#define HOLLOW_STEPS (min(uSteps * 0.7, float(HOLLOW_MAX_STEPS)))
#define HOLLOW_PERIOD 16.0
/** k whole cycles per uTime wrap (7100 s, ShaderScene). */
#define HOLLOW_RATE(k) (HOLLOW_TAU * float(k) / 7100.0)

float gHollowForm;
float gHollowFlow;
float gHollowChaos;
/** The low band's swell of the bend, 0..1.5 (see the header). */
float gHollowSwell;
/** How far the trace reaches, world units. */
float gHollowFar;
/** The groove's depth in the wall, world units, and how brightly it glows. */
float gHollowGroove;
float gHollowGlow;
float gHollowTone;
/** The share of a step taken: under 1 where a style's distance is only a bound. */
float gHollowStride;
/** How far from the axis the eye may ride. */
float gHollowBore;
vec3 gHollowPal0;
vec3 gHollowPal1;
vec3 gHollowPal2;
vec3 gHollowPal3;
vec3 gHollowPal4;

// A style #defines HOLLOW_MOTES, how many loose bodies its hollowMote draws (at most 8: each is
// computed once per pixel), before the march include.
/** The solid thing the last hollowAdd kept: 0 wall, 1 and 2 the style's own. */
float gHollowMat;

// The shared ear, set by hollowSetup.
float gKick;
float gSnare;
float gHat;
/** The beat's own thump: 1 on a beat the tracker is sure of, gone within the beat. */
float gThump;
/** Beats as one rising number that eases from beat to beat. */
float gBeats;
/** Bars, continuous. */
float gBars;
float gPhraseN;
float gPhrasePh;
float gSection;
/** 0 at a section's start, 1 two bars in: what a section brings grows with it. */
float gSecGrow;
float gBuild;
/** The kick's and the snare's damped bounce (hollowBounce), taken once: maps read them every step. */
float gKickBounce;
float gSnareBounce;
/** A drop or surge: 1, falling over about two seconds. */
float gDrop;
float gTension;
float gPan;
float gWidth;
float gDrive;
/** The eye, after hollowView. */
vec3 gEye;

mat2 hollowRot(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, -s, s, c);
}

float hollowHash(float n) {
    n = fract(n * 0.1031);
    n *= n + 33.33;
    return fract(n * (n + n));
}

/** A clock's phase, `k` whole turns per uTime wrap, 0..1. */
float hollowPhase(float k) {
    return fract(uTime * (k / 7100.0));
}

/** A value 0..1 that is held through a phrase and glides to the next one over its last third. */
float hollowPhrase(float salt) {
    float a = hollowHash(mod(gPhraseN, 512.0) + salt);
    float b = hollowHash(mod(gPhraseN + 1.0, 512.0) + salt);
    return mix(a, b, smoothstep(0.66, 1.0, gPhrasePh));
}

/** A value 0..1 of this section; a section heard again brings the same one. */
float hollowSection(float salt) {
    return hollowHash(gSection * 7.31 + salt);
}

/** Closer of the two, keeping which solid it was. */
void hollowAdd(inout vec2 m, float d, float relief, float mat) {
    if (d < m.x) {
        m = vec2(d, relief);
        gHollowMat = mat;
    }
}

/** A capsule from a to b. */
float hollowCapsule(vec3 p, vec3 a, vec3 b, float r) {
    vec3 pa = p - a;
    vec3 ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

/** Smooth union of two airs' walls: the smaller distance, rounded where they meet. */
float hollowSmin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

float hollowSmax(float a, float b, float k) {
    return -hollowSmin(-a, -b, k);
}

/** The user's palette at t, from the five reads of hollowSetup(): there and back, so no seam. */
vec3 hollowCol(float t) {
    float x = 4.0 * abs(2.0 * fract(0.5 * t) - 1.0);
    vec3 c = mix(gHollowPal0, gHollowPal1, smoothstep(0.0, 1.0, clamp(x, 0.0, 1.0)));
    c = mix(c, gHollowPal2, smoothstep(0.0, 1.0, clamp(x - 1.0, 0.0, 1.0)));
    c = mix(c, gHollowPal3, smoothstep(0.0, 1.0, clamp(x - 2.0, 0.0, 1.0)));
    return mix(c, gHollowPal4, smoothstep(0.0, 1.0, clamp(x - 3.0, 0.0, 1.0)));
}

void hollowSetup() {
    gHollowForm = neonForm();
    gHollowFlow = clamp(neonFlow() + 0.5 * neonKnob(2), 0.0, 1.0);
    gHollowChaos = neonChaos();
    gHollowFar = 12.5 * (1.0 + 0.4 * neonKnob(5));
    gHollowGroove = 0.03 * (1.0 + neonKnob(1));
    gHollowGlow = 1.0 + neonKnob(4);
    gHollowTone = 0.6 * neonKnob(3);
    gHollowStride = 0.82;
    gHollowBore = 0.3;
    // The sound (see the header): the absolute drive sets how much, the band only the shape.
    float drive = clamp(SND_DRIVE, 0.0, 1.0);
    gHollowSwell = sndShaped(SND_LOW) * drive;
    gDrive = drive;
    gKick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)) * drive;
    gKick = min(gKick * 1.4, 1.0);
    gSnare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * drive * 1.4, 1.0);
    gHat = min(sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)) * drive * 1.4, 1.0);
    gKickBounce = gKick * cos((1.0 - gKick) * 14.0);
    gSnareBounce = gSnare * cos((1.0 - gSnare) * 14.0);
    float beatPh = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    gThump = exp(-5.0 * beatPh) * clamp(SND_BEAT_CONF, 0.0, 1.0) * drive;
    gBeats = SND_BEAT_COUNT + smoothstep(0.0, 1.0, beatPh);
    gBars = SND_BAR_COUNT + clamp(SND_BAR_PHASE, 0.0, 1.0);
    gPhraseN = SND_PHRASE_INDEX;
    gPhrasePh = clamp(SND_PHRASE_PHASE, 0.0, 1.0);
    gSection = SND_SECTION_ID;
    gSecGrow = smoothstep(0.0, 2.0, SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0));
    gBuild = clamp(SND_BUILD_UP, 0.0, 1.0) * drive;
    gDrop = clamp(SND_HELD_SURGE, 0.0, 1.0);
    gTension = clamp(SND_TENSION, 0.0, 1.0) * drive;
    gPan = clamp(SND_STEREO_PAN, -1.0, 1.0) * drive;
    gWidth = clamp(SND_STEREO_WIDTH, 0.0, 1.0) * drive;
    gHollowTone += 0.35 * hollowSection(2.0) + 0.12 * hollowPhrase(5.0);
    gHollowPal0 = pal(0.0);
    gHollowPal1 = pal(0.25);
    gHollowPal2 = pal(0.5);
    gHollowPal3 = pal(0.75);
    gHollowPal4 = pal(1.0);
}

/** Warp on space, about the axis so the way ahead stays open: a twist that comes and goes, and a swell and pinch (and the lows'). */
vec3 hollowBend(vec3 p) {
    float zc = p.z * (HOLLOW_TAU / HOLLOW_PERIOD);
    float r = length(p.xy);
    p.xy = hollowRot(gHollowFlow * 1.3 * sin(zc + 0.7 * r + uTime * HOLLOW_RATE(140))) * p.xy;
    p.xy *= 1.0 + 0.35 * min(gHollowFlow + 0.3 * gHollowSwell, 1.0) * sin(3.0 * zc + 2.0 * p.x + uTime * HOLLOW_RATE(190));
    return p;
}

/** How deep in a groove a relief coordinate is, 0..1. */
float hollowCut(float relief) {
    float c = abs(fract(relief) - 0.5);
    return 1.0 - smoothstep(0.0, 0.1, c);
}

/** The eye, held where the air is. */
vec3 hollowEye(vec3 ro) {
    ro.z = mod(ro.z, HOLLOW_PERIOD);
    float r = length(ro.xy);
    if (r > gHollowBore) ro.xy *= gHollowBore / r;
    return ro;
}

/**
 * The rig's eye, held in the air, with the passage's own motion on it: a slow weave across the bore, a
 * glance that moves to somewhere new each phrase and leans with the stereo image, a lunge on the kick.
 */
void hollowView(vec2 uv, out vec3 ro, out vec3 rd) {
    camFly(uv, ro, rd);
    ro = hollowEye(ro);
    float a = HOLLOW_TAU * hollowPhase(310.0);
    ro.xy += gHollowBore * 0.6 * vec2(sin(a), sin(2.0 * a + 1.0) * 0.7);
    ro.z += 0.16 * gKick + 0.3 * gDrop * gDrop;
    float yaw = 0.34 * (hollowPhrase(11.0) - 0.5) + 0.1 * gPan;
    float pitch = 0.26 * (hollowPhrase(23.0) - 0.5);
    rd.xz = hollowRot(yaw) * rd.xz;
    rd.yz = hollowRot(pitch) * rd.yz;
    gEye = ro;
}

/** The kick's ring at z: it leaves the eye with the hit and runs down the passage as the envelope falls. */
float hollowKickRing(float z) {
    float d = max(1.0 - 1.4 * abs(z - gEye.z - mix(0.6, 9.0, 1.0 - gKick)), 0.0);
    return d * d * smoothstep(0.0, 0.25, gKick);
}

/** The snare's ring at z: it starts far off and runs back to the eye. */
float hollowSnareRing(float z) {
    float d = max(1.0 - 2.2 * abs(z - gEye.z - mix(0.8, 7.0, gSnare)), 0.0);
    return d * d * smoothstep(0.0, 0.25, gSnare);
}

/** The colour of pitch class pc, as bright as that note sounds now. */
vec3 hollowNote(float pc) {
    float n = sndChroma(pc) * gDrive;
    return hollowCol(mod(pc, 12.0) / 12.0 * 1.7 + gHollowTone) * (0.12 + 1.2 * n * n);
}

float hollowDither() {
    vec2 f = gl_FragCoord.xy;
    return fract(52.9829189 * fract(dot(f, vec2(0.06711056, 0.00583715))));
}

/** `exposure` is the style's own; Intensity and PULSE scale the emission. */
vec4 hollowFinish(vec3 col, float exposure) {
    col *= exposure * 1.4 * neonGlow() * (1.0 + 0.5 * neonKnob(0));
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.25), 0.0);
    col = grade(neonAces(col));
    // No pixel leaves as a NaN or an infinity: the feedback pass would carry it for good.
    if (any(isnan(col)) || any(isinf(col))) col = vec3(0.0);
    return vec4(col, 1.0);
}
