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

// Nebula Dust: the family's plain form, and its free style, now flown through.
// A deep wall of glowing gas fills the view; between it and the eye hang
// sheets of dark dust that wind through space, seen edge-on as long black
// lanes and face-on as a brown veil, with dense dark globules where the dust
// peaks; stars shine through wherever both thin out. The flat style faked
// depth with three drifting layers (stars slowest, gas faster, dust fastest);
// here the parallax is real: the dust is near and slides past quickly, the gas
// is large and slow, the stars are at infinity.
//
// Volume-marched on the rig's path (camFly). One loop (NEB_VOL_MAX, breaking
// on uSteps, the Detail control), two fbm reads of 3D value noise per sample:
// the gas at scale 1/4 (at most three octaves, it is soft), the dust at scale
// 1/2. The gas emits where its fbm crests, in two palette hues that follow its
// height, as the flat style's did. The dust is the same fbm read as ridges
// around its 0.5 contour, which in 3D is a winding SHEET rather than a line,
// plus globules where it peaks. Transmittance is carried per channel, so dust
// extinguishes through nebAbsorption and every lane reddens at its edges
// before it goes black, as real dust does. A bubble around the eye fades the
// dust in from 0.3 to 1.6 units so the camera never flies blind into a lane.
//
// WHY THE FLIGHT NEVER JUMPS: both noise scales are powers of two (1/4, 1/2)
// and nebFbm3's octaves double exactly, so the lattice z wraps with the rig's
// 8192-unit travel (lib_nebula, NEB_Z_WRAP); the drift offsets move only x
// and y; the hue's slow sway along the path has a 64-unit period, which
// divides 8192. There is no distance estimate to trust: a volume is sampled,
// never stepped by a bound, so the only safety needed is the constant loop
// bound and the transmittance break, both below.
//
// ---- the things in it --------------------------------------------------------
//
// PROTOSTARS sit in the cloud, one per 8 units of flight: each lights the gas
// round it, they take turns on the beat, and a kick (or a drop) sends a shell of
// shocked gas out from each. TUMBLING BOULDERS, one per 4 units, are solid and
// lit by the nearest protostar: the near layer that the parallax is read from.
// COMETS cross ahead on two-bar arcs, their tails bent by the pull that draws
// them. The song's section picks the protostars' hue and how crowded the comets are.
//
// ---- audio ------------------------------------------------------------------
//
// Bass (sndShaped(SND_LOW), steadied with the bass band region) DEEPENS THE
// COLOUR, as it did in 2D: the gas threshold drops so the glow spreads into
// more of the cloud, its hue saturates (nebRich), and the dust sheets thicken
// and darken - a heavy low end pulls the whole nebula denser and richer, a
// quiet passage thins it to wisps. The hats set the stars twinkling. The key
// turns the gas hue a little. Overall level follows SND_INTENSITY gently.
//
// ---- macros -----------------------------------------------------------------
//
// Speed: already in uTime and uFlowTime, which drive the gas churn and the
// twinkle (the flight itself is the rig's). Complexity: uMorph adds noise
// octaves (nebVolOctaves, at most four). Chaos: uWarp/uTurbulence swirl gas
// and dust together through nebWarp3; uTwist via view(). Colour: gas, haze and
// dust tint are pal(). Energy: uIntensity scales the bass push. Space: the rig.
//
// Knobs (offsets from 0.5, so off is the tuned look): k0 PULSE the gas glow,
// k1 TEXTURE how thin the dust sheets are, k2 FLOW how far the glow spreads,
// k3 TONE the hue, k4 BUILD the white heat of the gas crests, k5 SPACE the
// dust's opacity.

#define DU_FAR 28.0
/** Extinction of the dust per world unit at full ridge. */
#define DU_SIGMA 0.5
/** Hue sway along the path: a 64-unit period, which divides the rig's 8192 wrap. */
#define DU_Z_FREQ 0.09817477

/** The frame's medium settings, set in main() before the march: the drifts, the gas crest's threshold, the dust ridge's floor, the gas's octaves. */
vec3 gGasDrift;
vec3 gDustDrift;
float gThr;
float gRidgeLo;
float gGasOct;
/** Scales the gas about 0.5 so a trimmed octave count keeps the spread of three, and with it the glow's share of the sky. */
float gGasFit;
/** The dust's fade by the eye this step; where it is 0 the dust is not read. */
float gDustFade;

/**
 * What the field holds at a point (lib_nebula_field): the dust's optical depth (its density here,
 * before the fade by the eye), the gas field and its glowing crests, and the warped point's z (the hue
 * sways along it).
 */
struct NebHit {
    float dens;
    float gas;
    float glow;
    float z;
};

NebHit nebMap(vec3 p, float oct) {
    p = nebWarp3(p, nebTime());
    NebHit h;
    h.z = p.z;
    // Emission: the crests of the gas field.
    h.gas = 0.5 + (nebFbm3(p * 0.25 + gGasDrift, gGasOct) - 0.5) * gGasFit;
    h.glow = smoothstep(gThr, gThr + 0.36, h.gas);
    // Dust: winding sheets along the field's mid contour, globules at its peaks.
    h.dens = 0.0;
    if (gDustFade > 0.0) {
        float dust = nebFbm3(p * 0.5 + gDustDrift, oct);
        float ridge = 1.0 - abs(2.0 * dust - 1.0);
        h.dens = smoothstep(gRidgeLo, 1.0, ridge) + 1.6 * smoothstep(0.66, 0.86, dust);
    }
    return h;
}

//#include lib_nebula_field

void main() {
    vec2 uv = view();
    nebSetup();
    float t = nebTime();
    float flow = nebFlow();
    float e = nebEnergy();
    float bass = clamp(0.6 * sndShaped(SND_LOW) + 0.4 * sndSpectrum(0.23), 0.0, 1.3) * e;
    float swell = clamp(SND_INTENSITY, 0.0, 1.5);
    float hats = clamp(SND_HAT_ENV, 0.0, 1.0);
    float oct = nebVolOctaves(3.0);
    gGasOct = min(oct, 3.0);
    gGasFit = nebFbmSpread(min(nebVolOctavesFull(3.0), 3.0)) / nebFbmSpread(gGasOct);
    float key = nebKeyShift(0.12) + 0.14 * (nebSong().sect - 0.5);

    float kPulse = gNebIn.pulse - 0.5;
    float kTexture = gNebIn.texture - 0.5;
    float kFlow = gNebIn.flow - 0.5;
    float kTone = gNebIn.tone - 0.5;
    float kBuild = gNebIn.build - 0.5;
    float kSpace = gNebIn.space - 0.5;
    key += 0.12 * kTone;

    // The gas crest threshold: bass and FLOW spread the glow lower.
    gThr = 0.46 - 0.08 * bass - 0.06 * kFlow;
    // The dust ridge: TEXTURE thins the sheets, bass thickens them.
    gRidgeLo = 0.90 + 0.12 * kTexture - 0.06 * bass;
    float dustK = DU_SIGMA * (1.0 + 0.8 * bass) * (1.0 + 0.8 * kSpace);
    float gain = 0.23 * (0.85 + 0.25 * bass) * (1.0 + 0.6 * kPulse);
    float heat = 0.18 + 0.3 * kBuild;
    vec3 absorb = nebAbsorption(0.4 + key);

    // The drift of the flat style, kept in x and y only so the z wrap holds:
    // the dust drifts faster than the gas, as its nearer layer did.
    vec2 travel = vec2(0.9, 0.3) * (flow * 0.012 + t * 0.006);
    gGasDrift = vec3(travel * 0.6, 0.0);
    gDustDrift = vec3(travel + vec2(7.3, -2.1), 0.0);

    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);

    // ---- the boulders: solid, nearest hit clips the march ----
    NebSong m = nebSong();
    float tHit = DU_FAR;
    vec3 rock = vec3(0.0);
    float slab = floor(ro.z / 4.0);
    for (int i = 0; i < 4; i++) {
        float seed;
        vec3 c = nebAlong(slab + float(i), 4.0, vec2(3.2, 2.4), 41.0, seed);
        c += vec3(sin(t * 0.13 + seed), cos(t * 0.11 + seed * 2.0), 0.0) * 0.35;
        float r = 0.14 + 0.3 * nebHash1(seed + 7.0) * nebHash1(seed + 8.0);
        float tb = nebBall(ro, rd, c, r * 1.25);
        if (tb < 0.0 || tb > tHit) continue;
        // Lumps: the radius follows a noise of the direction, turning as it tumbles.
        vec3 n = normalize(ro + rd * tb - c);
        n.xy = nebRot(t * 0.3 + seed) * n.xy;
        float lump = nebValue3(n * 2.3 + seed);
        float th = nebBall(ro, rd, c, r * (0.75 + 0.5 * lump));
        if (th < 0.0 || nebAlongFade(c.z - ro.z, 15.0) < nebHash1(seed)) continue;
        tHit = th;
        n = normalize(ro + rd * th - c);
        vec3 L = normalize(vec3(sin(seed), 0.6, cos(seed)));
        float edge = 1.0 - max(dot(n, -rd), 0.0);
        rock = mix(vec3(0.2, 0.13, 0.09), pal(0.2 + key) * 0.2, 0.3) * (0.15 + max(dot(n, L), 0.0)) * (0.4 + 1.6 * nebValue3(n * 7.0 + seed))
             + pal(0.62 + key) * edge * edge * edge * (0.25 + 0.5 * m.kick);
    }

    vec3 col = vec3(0.0);
    vec3 trans = vec3(1.0);
    float tt = 0.1 + nebDither() * 0.12;
    for (int i = 0; i < NEB_VOL_MAX; i++) {
        // uSteps is the user's Detail; this loop's own bound is the constant.
        if (float(i) >= uSteps) break;
        if (tt > tHit) break;
        gDustFade = smoothstep(0.3, 1.6, tt) * (1.0 - smoothstep(3.0, 8.0, tt));
        NebHit at = nebField(ro + rd * tt, oct);
        float dt = nebVolDt(tt, 0.12, 0.035);

        // Emission: the crests of the gas field, two hues by height.
        float glow = at.glow;
        float hue = 0.12 + 0.55 * at.gas + key + 0.06 * sin(at.z * DU_Z_FREQ + 0.7);
        vec3 tint = nebRich(nebEmission(hue, heat * glow), 0.9 * bass);
        vec3 emit = tint * glow * gain * exp(-tt * 0.035);

        // Dust: the field's sheets and globules, faded in past the eye.
        float tau = at.dens;
        tau *= gDustFade;
        // Dust faintly scatters the gas light back, reddened: lanes are brown, not holes.
        emit += tint * absorb.zyx * 0.012 * tau * glow;

        vec3 sigma = absorb * (tau * dustK) + 0.12 * glow;
        col += trans * emit * dt;
        trans *= exp(-sigma * dt);
        if (max(trans.r, max(trans.g, trans.b)) < NEB_TRANS_MIN) break;
        tt += dt;
    }

    // Beyond the cloud: a faint haze in the palette, and stars the emission veils.
    float veil = clamp(dot(col, vec3(0.3, 0.5, 0.2)) * 2.0, 0.0, 1.0);
    vec3 bg = pal(0.62 + key) * 0.035;
    bg += nebStars(nebSky(rd), 7.0, 3, vec2(0.0), 1.0, 0.22, hats, t) * (1.0 - 0.6 * veil);
    col += trans * (tHit < DU_FAR ? rock : bg);

    // ---- protostars and their shocks ----
    vec3 shine = mix(trans, vec3(1.0), 0.45);
    float star = floor(ro.z / 8.0);
    float turn = mod(floor(m.beats), 4.0);
    float flash = exp(-4.0 * SND_BEAT_PHASE);
    float wave = max(m.kick, m.surge);
    for (int i = 0; i < 4; i++) {
        float seed;
        vec3 c = nebAlong(star + float(i), 8.0, vec2(5.0, 3.5), 3.0, seed);
        float fade = nebAlongFade(c.z - ro.z, 26.0);
        if (fade <= 0.0 || length(c - ro) > tHit + 1.0) continue;
        float lit = mod(star + float(i), 4.0) == turn ? flash : 0.0;
        vec3 hue = nebEmission(0.05 + m.sect * 0.6 + 0.17 * float(i) + key, 0.45);
        float tc;
        float d = nebRayPoint(ro, rd, c, tc);
        float halo = exp(-d * 2.4) * (0.22 + 0.3 * lit + 0.35 * m.build);
        col += shine * fade * hue * (nebPoint(ro, rd, c, 0.07 + 0.05 * lit) * 1.5 + halo);
        col += shine * fade * hue * nebShell(ro, rd, c, 0.2 + 2.8 * (1.0 - wave), 0.07 + 0.25 * (1.0 - wave)) * wave * 0.5 * step(0.0, tc);
    }

    // ---- comets ----
    for (int i = 0; i < 3; i++) {
        float run = m.bars * 0.5 + float(i) * 0.333;
        float age = fract(run);
        float seed = floor(run) * 7.0 + float(i) * 31.0;
        if (i == 2 && m.calm > 0.5) continue;
        float side = nebHash1(seed) < 0.5 ? -1.0 : 1.0;
        vec3 from = vec3(side * 4.5, (nebHash1(seed + 1.0) - 0.3) * 4.0, 5.0 + 5.0 * nebHash1(seed + 2.0));
        vec3 vel = vec3(-side * 9.0, -1.0 - 2.0 * nebHash1(seed + 3.0), -1.5);
        vec3 pull = vec3(0.0, -3.0, 0.0);
        vec3 head = ro + from + vel * age + 0.5 * pull * age * age;
        vec3 tail = -normalize(vel + pull * age) * 2.2;
        float on = smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.85, 1.0, age));
        col += shine * on * nebComet(ro, rd, head, tail, 0.035, nebEmission(0.45 + 0.3 * nebHash1(seed + 4.0) + key, 0.3));
    }

    col *= 0.85 + 0.15 * swell;
    col *= 0.8 + 0.2 * (1.0 - smoothstep(0.4, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
