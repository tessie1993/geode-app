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
//#include lib_nebula

// Nebula Veil: flying along the rim of an old supernova remnant, where the
// shock front lies edge-on to us and the gas is a lace of thin, twisted
// filaments. The flat style drew that lace as ridged noise on the screen;
// here it is a real shell of gas in a volume, and the threads are what a
// thin sheet of glowing gas looks like when you see it edge-on.
//
// ---- the scene ----------------------------------------------------------------
//
// The remnant's centre is an axis parallel to the flight, off to the lower
// left (VV_C), so the front is a broad cylindrical shell that arcs across the
// upper right of the frame and runs away to the vanishing point. Inside the
// shell's band, the gas sits on the iso-sheets of one 3D fbm (nebFbm3),
// squeezed across the front so the sheets lie mostly along it, as a shock
// lays them down. A volume integral of a thin emitting sheet is faint where
// the ray crosses it face-on and bright where the ray runs along it, so the
// folds of the sheets light up as long threads: limb brightening, the reason
// the real Veil is a lace and not a haze. Two strands come from the same
// noise at two iso-levels, a warm palette hue on the outer side of the front
// and a cool one on the inner side, the way the hot and cooler gas separate
// across a real shock. A faint diffuse glow fills the band, a glow sits
// toward the remnant's centre and stars lie behind it all.
//
// ---- camera -------------------------------------------------------------------
//
// camFly: the eye rides the rig's path down the front, so the lace streams
// past one side and arcs over. The eye's z is rebased by VV_ZWRAP (512).
// Every z term has a period dividing it: the noise samples z at exactly 1/2,
// so 512 world units are 256 lattice cells, NEB_Z_WRAP (lib_nebula), and its
// octaves double exactly; the front's folds and the Chaos swirl turn a whole
// number of times per 512 (VV_ZF times an integer). 512 divides the rig's
// 8192 travel wrap, so neither the rebase nor the wrap ever shows. A bubble
// around the eye fades the gas so the camera never flies blind into a sheet.
//
// ---- what the blast left ------------------------------------------------------
//
// The exploded star's ember, a PULSAR, rides the remnant's axis abreast of the
// flight, sweeping two beams round once a bar. EJECTA BULLETS, the shrapnel,
// fly outward from the axis through the front, each trailing its bow wake, one
// volley a bar. A ringed GIANT PLANET drifts past every 64 units, solid, lit
// by the pulsar. A snare runs a bright kink along the lace; the hats throw
// sparks off the shock close to the eye.
//
// ---- audio --------------------------------------------------------------------
//
// Highs (sndShaped(SND_HIGH)) LIGHT THE FILAMENTS, as in the flat style: they
//                       thin the sheets and brighten them, so the threads
//                       sharpen and glitter; the diffuse glow and the dark
//                       between them stay where they are.
// Hats (SND_HAT_ENV)    twinkle the stars.
// Kick (SND_KICK_ENV)   sends a shock ripple down the front: a bulge that
//                       leaves just ahead of the eye on the hit and runs away
//                       as the envelope falls. It moves the gas, never its light.
// Key (uKeyHue)         turns both strand hues (nebKeyShift).
// SND_ENERGY_TREND      overall level, gently.
//
// ---- macros and knobs ---------------------------------------------------------
//
// Speed: the gas drifts along the front on nebFlow and churns on nebTime
// (the flight is the rig's). Complexity: uMorph adds noise octaves
// (nebVolOctaves, at most four). Chaos: uWarp/uTurbulence swirl the gas
// (vvWarp, the family's divergence-free swirl made periodic in z); uTwist via
// view(). Colour: both strands and the glows are pal(). Energy: uIntensity
// scales how much the highs light the threads and the kick's ripple. Detail:
// uSteps bounds the march and the step grows when it is low (nebVolDt).
// Knobs, as offsets from 0.5 so off is the tuned look: k0 PULSE the kick
// ripple, k1 TEXTURE the sheet thickness, k2 FLOW how deeply the front folds,
// k3 TONE the strand hues, k4 BUILD the diffuse glow, k5 SPACE how far the
// front stands from the flight path.
//
// ---- why the march is safe ----------------------------------------------------
//
// This is a volume march, not a sphere trace: inside the band it takes
// bounded steps (nebVolDt, dithered), at most NEB_VOL_MAX of them and fewer on
// uSteps. Outside the band it skips: |length(p.xy - C) - R0| is the exact
// distance to the front's rest cylinder (1-Lipschitz), and no gas lies
// farther from it than the band's reach plus VV_WOB, a bound on every fold
// and the ripple at their largest knob settings, so a skip by that gap can
// never jump over gas. Every emission term is bounded and the opacity of a
// step is exact for any length (lib_nebula), so a coarse budget draws the
// lace coarser, never brighter. No atan is taken: the along-front coordinate
// is linear, so there is no seam.

#define VV_FAR 24.0
/** Rebase period of the eye's z; divides 8192 and is 256 noise cells at z scale 1/2. */
#define VV_ZWRAP 512.0
/** TAU / 512: one turn per rebase period; multiply by an integer. */
#define VV_ZF 0.012271846
/** Half-width (1/e) of the front's band of gas. */
#define VV_W 1.1
/** The band's reach: past this the gas is under exp(-4.8). */
#define VV_REACH 2.4
/** Bound on |frontShift|: folds 0.5 * 1.8 plus the ripple's 0.3. */
#define VV_WOB 1.2

/** The remnant's centre, world xy: lower left of the path. */
const vec2 VV_C = vec2(-7.0, -5.5);
/** Unit tangent of the front where it passes the path: perpendicular to -VV_C. */
const vec2 VV_TAN = vec2(-0.6178, 0.7863);

float gT;
float gR0;
float gFold;
float gRipZ;
float gRipA;

/**
 * The front's offset from its rest radius at along-front `v` and rebased z:
 * slow folds, plus the kick's ripple pulling it toward the centre. Bounded by
 * VV_WOB at the largest knob settings.
 */
float frontShift(float v, float z) {
    float f = gFold * (0.32 * sin(z * VV_ZF * 20.0 + v * 0.41) + 0.18 * sin(v * 0.93 - z * VV_ZF * 44.0 + 1.7));
    float dz = z - gRipZ;
    return f - gRipA * exp(-dz * dz * 0.08);
}

/**
 * Chaos as a swirl of the noise coordinates: each component depends only on
 * the other two, so it is divergence-free like nebWarp3, and its z terms turn
 * a whole number of times per VV_ZWRAP, so it keeps the rebase invisible.
 * Skipped at the default.
 */
vec3 vvWarp(vec3 p, float t) {
    float k = nebChaos();
    if (k <= 1e-4) return p;
    float zq = p.z * VV_ZF;
    return p + k * 0.3 * vec3(sin(p.y * 1.3 + t * 0.07) + cos(zq * 90.0),
                              sin(zq * 98.0 + t * 0.05) + cos(p.x * 1.4),
                              0.5 * (sin(p.x * 1.1) + cos(p.y * 1.3 + t * 0.06)));
}

/** The frame's gas motion, set in main() before the march: the drift along the front and the churn along z. */
float gDrift;
float gChurn;
/** Scales the fbm about 0.5 so a budget-cut octave count keeps the full count's spread, and the threads their share of the sheet. */
float gFit;

/**
 * What the field holds at a point (lib_nebula_field): the band across the shock front (its density
 * here), the distance across the front, and the lace's noise there (0.5 off the band).
 */
struct NebHit {
    float dens;
    float across;
    float n;
};

NebHit nebMap(vec3 p, float oct) {
    vec2 rel = p.xy - VV_C;
    float R = length(rel);
    float v = dot(rel, VV_TAN);
    NebHit h;
    h.across = R - gR0 - frontShift(v, p.z);
    h.dens = exp(-(h.across * h.across) / (VV_W * VV_W));
    h.n = 0.5;
    if (h.dens > 0.004) {
        vec3 q = vvWarp(vec3(h.across * 1.1, v * 0.32 + gDrift, p.z + gChurn), gT);
        h.n = 0.5 + (nebFbm3(vec3(q.xy, q.z * 0.5), oct) - 0.5) * gFit;
    }
    return h;
}

//#include lib_nebula_field

void main() {
    vec2 uv = view();
    nebSetup();
    gT = nebTime();
    float flow = nebFlow();
    float e = nebEnergy();
    float hi = clamp(sndShaped(SND_HIGH), 0.0, 1.3) * e;
    float hiN = clamp(hi, 0.0, 1.0);
    float swell = clamp(SND_ENERGY_TREND, 0.0, 1.5);
    float hats = clamp(SND_HAT_ENV, 0.0, 1.0);
    float kick = clamp(SND_KICK_ENV, 0.0, 1.0);
    float oct = nebVolOctaves(3.0);
    gFit = nebFbmSpread(nebVolOctavesFull(3.0)) / nebFbmSpread(oct);
    float key = nebKeyShift(0.1) + 0.18 * (nebSong().sect - 0.5);

    float kPulse = clamp(1.0 + 2.0 * (gNebIn.pulse - 0.5), 0.0, 2.0);
    float kTex = clamp(1.0 + 1.2 * (gNebIn.texture - 0.5), 0.4, 1.6);
    gFold = clamp(1.0 + 1.6 * (gNebIn.flow - 0.5), 0.2, 1.8);
    float tone = 0.2 * (gNebIn.tone - 0.5);
    float kBuild = clamp(1.0 + 2.0 * (gNebIn.build - 0.5), 0.0, 2.0);
    gR0 = length(VV_C) + 2.4 + 2.0 * (gNebIn.space - 0.5);

    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    // Every z term below has a period dividing VV_ZWRAP (see the header).
    ro.z = mod(ro.z, VV_ZWRAP);
    // Grow and layers (lib_grow) measure from the eye in the frame the world is read in.
    growEye(ro);

    // The kick's ripple: born just ahead of the eye, running away as it fades.
    gRipZ = ro.z + 2.0 + 16.0 * (1.0 - kick);
    gRipA = min(0.3, 0.22 * kick * kPulse * min(e, 1.5));

    // Gas drifts along the front on the flow clock; it churns along z slowly.
    gDrift = flow * 0.01 + gT * 0.008;
    gChurn = gT * 0.15;

    // Highs thin the sheets (sharper threads) and brighten them.
    float w0 = mix(0.06, 0.036, hiN) * kTex;
    float gain = (0.42 + 0.62 * hi) * mix(1.0, 1.3, hiN) * (1.0 + 0.25 * nebSong().build);

    vec3 warm = nebEmission(0.02 + key + tone, 0.15);
    vec3 cool = nebEmission(0.52 + key + tone, 0.15);
    vec3 haze = mix(warm, cool, 0.5);

    NebSong m = nebSong();
    // The planet: solid, lit by the pulsar, clipping the march.
    float tHit = VV_FAR;
    vec3 world = vec3(0.0);
    vec4 ringLit = vec4(0.0);
    float slab = floor(ro.z / 64.0);
    for (int i = 0; i < 2; i++) {
        float seed;
        vec3 c = nebAlong(slab + float(i), 64.0, vec2(1.5, 1.0), 5.0, seed);
        c.xy += vec2(-3.6, 1.4) + 1.2 * VV_TAN * (nebHash1(seed + 6.0) - 0.5);
        float dz = c.z - ro.z;
        if (dz < -3.0 || dz > 60.0) continue;
        vec3 L = normalize(vec3(VV_C - c.xy, -3.0));
        float th = nebBall(ro, rd, c, 1.15);
        if (th > 0.0) {
            tHit = th;
            vec3 n = normalize(ro + rd * th - c);
            world = nebPlanet(n, rd, L, mix(vec3(0.5, 0.36, 0.25), pal(0.3 + m.sect + key), 0.45),
                              cool * 0.8, gT * 0.05 + seed);
        }
        float tr;
        float x;
        float ring = nebDisc(ro, rd, c, normalize(vec3(0.35, 1.0, -0.25)), 1.5, 2.5, tr, x);
        if (ring > 0.0 && (th < 0.0 || tr < th)) {
            float bands = 0.35 + 0.65 * nebValue2(vec2(x * 14.0, seed));
            ringLit = vec4(mix(warm, vec3(0.8), 0.4) * bands * 0.55, ring * bands * 0.8);
        }
    }

    vec4 acc = vec4(0.0, 0.0, 0.0, 1.0);
    float tt = 0.1 + nebDither() * 0.1;
    for (int i = 0; i < NEB_VOL_MAX; i++) {
        if (float(i) >= uSteps) break;
        if (tt > tHit) break;
        vec3 p = ro + rd * tt;
        float dt = nebVolDt(tt, 0.06, 0.035);
        vec2 rel = p.xy - VV_C;
        float R = length(rel);
        // Empty space: skip by the exact distance to the band's outer reach.
        float gap = abs(R - gR0) - (VV_REACH * VV_W + VV_WOB);
        if (gap > 0.0) {
            tt += max(gap, dt);
            continue;
        }
        NebHit at = nebField(p, oct);
        float across = at.across;
        float band = at.dens;
        if (band > 0.004) {
            float n = at.n;
            // Far sheets are drawn wider: the steps there are longer.
            float w = w0 * (1.0 + 0.05 * tt);
            // The snare's kink: a bright stretch racing along the lace.
            float kink = m.snare * nebFront(p.z - ro.z, 1.0 + 12.0 * (1.0 - m.snare), 0.8);
            float sa = (n - 0.5) / w;
            float sb = (n - 0.43) / w;
            float threadA = exp(-sa * sa);
            float threadB = exp(-sb * sb);
            // Warm on the outer side of the front, cool on the inner.
            float side = smoothstep(-VV_W, VV_W, across);
            vec3 emit = (warm * threadA * (0.35 + 0.65 * side) + cool * threadB * (1.0 - 0.65 * side)) * 1.2 * gain;
            emit *= 1.0 + 1.6 * kink;
            emit += haze * 0.012 * kBuild * (0.5 + n);
            emit *= band * smoothstep(0.3, 1.4, tt) * exp(-tt * 0.05);
            nebVolEmit(acc, emit, 0.06 * band, dt);
            if (acc.a < NEB_TRANS_MIN) break;
        }
        tt += dt;
    }

    // Beyond: a faint glow toward the remnant's centre, and stars, dimmed
    // behind bright lace.
    vec3 toC = normalize(vec3(VV_C - ro.xy, 0.0));
    vec3 bg = cool * (0.012 + 0.03 * kBuild * pow(max(dot(rd, toC), 0.0), 3.0));
    float lace = clamp(dot(acc.rgb, vec3(0.3, 0.5, 0.2)), 0.0, 1.0);
    bg += nebStars(nebSky(rd), 8.0, 2, vec2(0.0), 1.0, 0.2, hats, gT) * (1.0 - 0.4 * lace);

    if (tHit < VV_FAR) bg = world;
    bg = mix(bg, ringLit.rgb, ringLit.a);
    vec3 col = acc.rgb + acc.a * bg;

    float shine = 0.35 + 0.65 * acc.a;
    // The pulsar on the axis, abreast of the flight, and its two sweeping beams.
    vec3 pc = vec3(VV_C * 0.55, ro.z + 12.0);
    float turn = m.bars * NEB_TAU * 0.5;
    vec3 beam = normalize(vec3(cos(turn), sin(turn), 0.45 * sin(turn * 0.5)));
    vec3 white = mix(cool, vec3(1.0), 0.5);
    col += shine * white * nebPoint(ro, rd, pc, 0.09 + 0.04 * m.kick) * 1.4;
    for (int i = 0; i < 2; i++) {
        vec3 end = pc + beam * (i == 0 ? 5.0 : -5.0);
        col += shine * white * nebStreak(ro, rd, pc, end, 0.09) * (0.4 + 0.5 * m.kick);
    }
    // Ejecta bullets: launched from the axis, braking as they cross the front.
    for (int i = 0; i < 7; i++) {
        float run = m.bars * 0.5 + float(i) / 7.0;
        float age = fract(run);
        float seed = floor(run) * 13.0 + float(i) * 5.0;
        float a = 0.67 + 1.5 * (nebHash1(seed) - 0.5);
        vec3 dir = vec3(cos(a), sin(a), 0.0);
        float launch = ro.z + 3.0 + 9.0 * nebHash1(seed + 2.0);
        float R = (gR0 + 1.0) * (1.0 - exp(-2.6 * age)) / (1.0 - exp(-2.6));
        vec3 head = vec3(VV_C + dir.xy * R, launch - age * 3.0);
        float on = smoothstep(0.05, 0.2, age) * (1.0 - smoothstep(0.8, 1.0, age));
        col += shine * on * nebComet(ro, rd, head, -dir * (0.5 + 2.2 * (1.0 - age)) + vec3(0.0, 0.0, 0.3), 0.05,
                                     mix(warm, cool, nebHash1(seed + 4.0)));
    }
    // Sparks off the shock, near the eye, on the hats.
    for (int i = 0; i < 6; i++) {
        float fi = float(i);
        float run = gT * 0.35 + fi / 6.0;
        float seed = floor(run) * 3.0 + fi * 11.0;
        vec3 at = vec3(ro.xy, ro.z) + vec3((nebHash1(seed) - 0.3) * 3.0, (nebHash1(seed + 1.0) - 0.3) * 2.4,
                                          1.0 + 3.0 * (1.0 - fract(run)));
        at.xy += vec2(0.62, 0.78) * fract(run) * 0.8;
        float on = sin(3.14159 * fract(run));
        col += shine * warm * nebPoint(ro, rd, at, 0.007) * on * (0.25 + 1.3 * m.hat);
    }
    col *= 0.85 + 0.15 * swell;
    col *= 0.8 + 0.2 * (1.0 - smoothstep(0.4, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
