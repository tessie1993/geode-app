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

// Nebula Flight: flying through the inside of a gas cloud. Banks of glowing
// gas loom up, part around the camera and slide past; thin edges glow in the
// palette's hues, dense cores darken and take a lit rim on the side facing a
// distant star; through the gaps, stars.
//
// Volume-marched, flown on the rig's path (camFly). The cloud is one fbm of
// 3D value noise thresholded into banks and voids. Its scale is exactly 1/2
// and its octaves double exactly, so the noise lattice wraps with the rig's
// 8192-unit travel (see lib_nebula) and the flight never jumps. A bubble
// around the eye keeps the camera from flying blind into a bank. One density
// tap toward the light shades each sample (nebLightTap); the step grows with
// distance (nebVolDt), so the near cloud is fine and the far cloud cheap.
//
// ---- the voyage ---------------------------------------------------------------
//
// The cloud is a crossing, not a void. RINGED GIANTS loom out of it, one every
// 32 units, solid, lit by the distant star, each with a moon. A CONVOY of five
// comets flies alongside, weaving in formation on the bar. ICE and rock tumble
// past close to the eye. A kick sends a PRESSURE WAVE away down the flight that
// lights the gas as it passes through; the section re-colours the giants.
//
// ---- audio ------------------------------------------------------------------
//
// The KEY COLOURS THE CLOUD: the detected key (uKeyHue, gated by
// uKeyStrength) slides the whole gas palette, so a change of key re-tints
// the flight over a few seconds (the key hue is eased on the CPU). Mids
// (sndShaped(SND_MIDDLE)) widen the spread of hues between thin and dense gas, so busy
// passages colour the cloud more variously. Bass (SND_BASS_PRESENCE) thickens the
// banks. The hats twinkle the stars. Overall level follows SND_LEVEL gently.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the cloud's slow churn and the twinkle (the flight is
// the rig's). Complexity: uMorph adds a noise octave (nebVolOctaves, at most
// four). Chaos: uWarp/uTurbulence swirl the cloud through nebWarp3; uTwist
// via view(). Colour: every hue is pal(). Energy: uIntensity scales the key's
// pull, the mid spread and the bass thickening. Space: the rig (camFly).
// Knobs (lib_nebula's roles, offsets from 0.5 so off is the tuned look): k0
// PULSE the emission, k1 TEXTURE the width of the banks' soft edge, k2 FLOW
// added to Warp's swirl, k3 TONE the palette position, k4 BUILD the thin gas's
// glow, k5 SPACE the reach.

#define FL_FAR 26.0
#define FL_SIGMA 2.2
/** Hue changes along the path with a 64-unit period, which divides the rig's 8192 wrap. */
#define FL_Z_FREQ 0.09817477

const vec3 FL_LIGHT = vec3(0.32, 0.8, 0.5);

float gT;
float gThresh;
/** k1 TEXTURE: how wide the banks' soft edge is, in noise units. */
float gEdge;
/** The two giants (xyz, radius): each blows a clearing in the cloud round itself. */
vec4 gGiant[2];

float nebDensity(vec3 p, float oct) {
    vec3 q = nebWarp3(p, gT) * 0.5 + vec3(0.0, gT * 0.01, 0.0);
    float n = nebFbm3(q, oct);
    return smoothstep(gThresh, gThresh + gEdge, n);
}

/** What the field holds at a point (lib_nebula_field): the density alone. */
struct NebHit {
    float dens;
};

NebHit nebMap(vec3 p, float oct) {
    NebHit h;
    h.dens = nebDensity(p, oct);
    for (int i = 0; i < 2; i++) {
        vec3 d = p - gGiant[i].xyz;
        // Longer along the flight's way, so the giant is seen from far off.
        d.z *= d.z < 0.0 ? 0.25 : 1.0;
        h.dens *= smoothstep(gGiant[i].w * 1.3, gGiant[i].w * 2.4, length(d));
    }
    return h;
}

//#include lib_nebula_field

void main() {
    vec2 uv = view();
    nebSetup();
    gT = nebTime();
    float e = nebEnergy();
    float swell = clamp(SND_LEVEL, 0.0, 1.5);
    float bass = clamp(SND_BASS_PRESENCE, 0.0, 1.3) * e;
    float mid = clamp(sndShaped(SND_MIDDLE), 0.0, 1.3) * e;
    float hats = clamp(SND_HAT_ENV, 0.0, 1.0);
    float oct = nebVolOctaves(3.0);
    float kPulse = nebKnob(0);
    float kTexture = nebKnob(1);
    float kFlow = nebKnob(2);
    float kTone = nebKnob(3);
    float kBuild = nebKnob(4);
    float kSpace = nebKnob(5);
    gNebFlow = kFlow;
    float key = nebKeyShift(0.3 * clamp(e, 0.0, 1.5)) + 0.6 * kTone;
    gThresh = 0.47 - 0.06 * bass;
    gEdge = 0.3 * (1.0 + kTexture);
    float reach = 1.0 + 0.4 * kSpace;

    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    vec3 L = normalize(FL_LIGHT);
    float spread = 0.25 + 0.2 * mid;

    NebSong m = nebSong();
    float far = FL_FAR * reach;
    float tHit = far;
    vec3 world = vec3(0.0);
    vec4 rings = vec4(0.0);
    float tRing = 1e5;
    // The ringed giants and their moons.
    float slab = floor(ro.z / 32.0);
    for (int i = 0; i < 2; i++) {
        float seed;
        vec3 c = nebAlong(slab + float(i), 32.0, vec2(3.0, 2.0), 9.0, seed);
        float side = nebHash1(seed + 5.0) < 0.5 ? -1.0 : 1.0;
        c.x += side * 3.0;
        float dz = c.z - ro.z;
        float rad = 1.1 + 0.8 * nebHash1(seed + 6.0);
        gGiant[i] = vec4(c, rad);
        if (dz < -4.0 || dz > 34.0) continue;
        vec3 moon = c + nebOrbit(rad * 2.9, 0.35, seed, gT * 0.25 + seed);
        for (int j = 0; j < 2; j++) {
            vec3 at = j == 0 ? c : moon;
            float th = nebBall(ro, rd, at, j == 0 ? rad : rad * 0.2);
            if (th < 0.0 || th > tHit) continue;
            tHit = th;
            vec3 n = normalize(ro + rd * th - at);
            vec3 skin = mix(vec3(0.45, 0.33, 0.24), pal(0.25 + m.sect + 0.3 * float(j) + key), 0.55);
            world = nebPlanet(n, rd, L, skin, nebEmission(0.5 + key, 0.2) * (0.6 + m.kick), gT * 0.04 + seed);
            world *= 1.6 * exp(-th * 0.025);
        }
        float tr;
        float x;
        float ring = nebDisc(ro, rd, c, normalize(vec3(0.3 * side, 1.0, -0.3)), rad * 1.35, rad * 2.2, tr, x);
        if (ring > 0.0 && tr < tRing) {
            tRing = tr;
            float bands = 0.3 + 0.7 * nebValue2(vec2(x * 16.0, seed));
            rings = vec4(mix(pal(0.1 + m.sect + key), vec3(0.85), 0.4) * bands * 0.5 * exp(-tr * 0.025), ring * bands * 0.85);
        }
    }
    // Ice and rock close by.
    float near4 = floor(ro.z / 4.0);
    for (int i = 0; i < 3; i++) {
        float seed;
        vec3 c = nebAlong(near4 + float(i), 4.0, vec2(2.6, 2.0), 23.0, seed);
        float th = nebBall(ro, rd, c, 0.05 + 0.13 * nebHash1(seed + 7.0));
        if (th < 0.0 || th > tHit) continue;
        tHit = th;
        vec3 n = normalize(ro + rd * th - c);
        n.xz = nebRot(gT * 0.6 + seed) * n.xz;
        world = mix(vec3(0.2, 0.26, 0.34), vec3(0.22, 0.14, 0.09), step(0.5, nebHash1(seed + 8.0)))
              * (0.25 + max(dot(n, L), 0.0)) * (0.3 + 1.7 * nebValue3(n * 3.0 + seed));
    }
    // The pressure wave from the last kick.
    float waveAt = 1.0 + 15.0 * (1.0 - m.kick);

    vec4 acc = vec4(0.0, 0.0, 0.0, 1.0);
    float tt = 0.1 + nebDither() * 0.12;
    for (int i = 0; i < NEB_VOL_MAX; i++) {
        if (float(i) >= uSteps) break;
        if (tt > tHit) break;
        if (tRing < tt) {
            acc.rgb += acc.a * rings.a * rings.rgb;
            acc.a *= 1.0 - rings.a;
            tRing = 1e5;
        }
        vec3 p = ro + rd * tt;
        float dt = nebVolDt(tt, 0.115, 0.038);
        float near = smoothstep(0.4, 2.2, tt);
        float dens = near > 0.0 ? nebField(p, oct).dens * near : 0.0;
        if (dens > 0.002) {
            float dl = nebField(p + L * 0.6, 2.0).dens;
            float lit = nebLightTap(dl, 3.0);
            float hue = 0.1 + key + 0.12 * sin(p.z * FL_Z_FREQ + 1.3) + spread * dens;
            vec3 gas = nebEmission(hue, 0.0);
            // Thin gas glows; dense gas scatters the light it gets.
            float edge = 4.0 * dens * (1.0 - dens);
            vec3 emit = gas * (0.1 * edge + 0.02) * (1.0 + kBuild) + mix(gas, vec3(1.0, 0.95, 0.88), 0.4) * lit * 0.22 * dens;
            emit *= exp(-tt * 0.04 / reach) * 2.6;
            emit *= 1.0 + 1.8 * m.kick * nebFront(tt, waveAt, 1.3);
            nebVolStep(acc, emit, dens * FL_SIGMA, dt);
            if (acc.a < 0.1) break;
        }
        tt += dt;
    }

    // Space beyond: a faint glow toward the light, and stars.
    vec2 sky = nebSky(rd);
    vec3 bg = nebEmission(0.6 + key, 0.0) * (0.02 + 0.06 * pow(max(dot(rd, L), 0.0), 4.0));
    bg += nebStars(sky, 6.0, 3, vec2(0.0), 1.0, 0.22, hats, gT);

    if (tHit < far) bg = world;
    // A ring the march never reached: in front of whatever stopped it.
    if (tRing < tHit) bg = mix(bg, rings.rgb, rings.a);
    vec3 col = (acc.rgb + acc.a * bg) * (1.0 + 0.5 * kPulse);
    // The comet convoy, flying alongside.
    float shine = 0.4 + 0.6 * acc.a;
    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float weave = m.bars * NEB_TAU * 0.25 + fi * 1.26;
        vec3 head = ro + vec3(-1.6 + 0.8 * fi + 0.4 * sin(weave), 0.5 * cos(weave * 2.0) - 0.9 + 0.35 * abs(fi - 2.0),
                              3.6 + 1.3 * sin(weave * 0.5 + fi) + 2.0 * m.surge);
        vec3 tail = vec3(-0.25 * cos(weave), 0.25 * sin(weave * 2.0) - 0.35, -1.6 - m.build);
        col += shine * nebComet(ro, rd, head, tail, 0.022, nebEmission(0.35 + 0.08 * fi + key, 0.35)) * (0.7 + 0.5 * m.hat);
    }
    col *= 0.85 + 0.15 * swell;
    col *= 0.78 + 0.22 * (1.0 - smoothstep(0.4, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
