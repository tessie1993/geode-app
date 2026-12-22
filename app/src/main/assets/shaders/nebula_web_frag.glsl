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

// Nebula Web: flying through the cosmic web, the largest structure there is
// - thin glowing filaments of gas strung between bright knots where galaxy
// clusters gather, around great dark voids. Filaments come out of the dark
// ahead, thicken as they pass, and knots slide by like lanterns.
//
// Volume-marched, flown on the rig's path (camFly). The web is nebWeb3: the
// distance to the edges and vertices of a cubic lattice, warped by slow
// sines and unioned with a second lattice turned about the travel axis, so
// the grid reads as an irregular web. That field is a true distance, so the
// march skips the empty voids in long strides and spends its steps on the
// filaments; it needs no noise to find them, which is what makes a long
// fly-through affordable. One octave of value noise clumps the filaments
// along their length. The medium is emissive (nebVolEmit): the web glows,
// and only the dense knots block what is behind them. Every z frequency in
// the warp is a multiple of pi/2 on a half-scale lattice, so the whole web
// repeats exactly with the rig's 8192-unit travel wrap.
//
// ---- what the web carries ------------------------------------------------------
//
// LIGHT PACKETS run along the filaments, one wave every two beats, brighter as
// a build goes on. SPIRAL GALAXIES hang in the voids, one per 6 units of flight,
// each a real tilted disk turning at its own rate, its arms counted by hash;
// one in three is a QUASAR throwing two beams, full length on a drop. MATTER
// falls down the filaments as fast sparks on the hats. A kick sends a WAVE away
// down the flight that swells the web where it passes.
//
// ---- audio ------------------------------------------------------------------
//
// Bass (SND_BASS_PRESENCE with the bass band region) THICKENS THE FILAMENTS: the
// web swells on the low end and thins to threads in quiet passages. Each
// onset (SND_ONSET_ENV, SND_ONSET_COUNT) re-picks the knots' hue, sliding to it as the
// onset envelope falls rather than stepping. The key turns the filaments'
// hue. The hats twinkle the stars beyond. Overall level follows SND_ENERGY_TREND
// gently.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the web's slow undulation and the twinkle (the flight
// is the rig's). Complexity: uMorph adds a second clumping octave
// (nebVolOctaves). Chaos: uWarp/uTurbulence bend the web through nebWarp3;
// uTwist via view(). Colour: filaments and knots from pal(). Energy:
// uIntensity scales the bass thickening. Space: the rig (camFly). Knobs
// (lib_nebula's roles, offsets from 0.5 so off is the tuned look): k0 PULSE
// the emission, k1 TEXTURE the filaments' width, k2 FLOW added to Warp's
// bend, k3 TONE the palette position, k4
// BUILD the knots' fire, k5 SPACE how far the glow reaches.

#define WB_FAR 20.0
/** World units per lattice cell: q = p * WB_SCALE, a power of two so the lattice wraps with the rig. */
#define WB_SCALE 0.5
#define WB_HALF_PI 1.5707963

/** The second lattice, turned about z: z is left alone, so its period survives. */
const mat2 WB_TURN = mat2(0.7071068, 0.7071068, -0.7071068, 0.7071068);

float gT;
float gWidth;
float gOct;

/** x = distance to the nearest filament, y = to the nearest knot, both in world units. */
vec2 web(vec3 p) {
    vec3 q = nebWarp3(p, gT) * WB_SCALE;
    q += 0.22 * vec3(sin(q.y * 1.31 + gT * 0.05) + sin(q.z * WB_HALF_PI),
                     sin(q.x * 1.17 - gT * 0.04) + sin(q.z * 3.1415927 + 1.3),
                     sin(q.x * 0.93 + 0.7) + sin(q.y * 1.53 + gT * 0.03));
    vec2 a = nebWeb3(q);
    vec3 q2 = vec3(WB_TURN * q.xy * 1.0 + vec2(0.37, 0.61), q.z + 0.5);
    vec2 b = nebWeb3(q2);
    // The sine warp stretches space by under 2 (row sums of its Jacobian):
    // divide so the skip stays a lower bound.
    return min(a, b) / (WB_SCALE * 2.0);
}

/**
 * What the field holds at a point (lib_nebula_field): the distances to the nearest filament and knot
 * (world units, lower bounds the march skips by), and the filaments' density at their base width.
 */
struct NebHit {
    float dens;
    float edge;
    float knot;
};

NebHit nebMap(vec3 p, float oct) {
    vec2 d = web(p);
    NebHit h;
    h.edge = d.x;
    h.knot = d.y;
    h.dens = exp(-(d.x * d.x) / (gWidth * gWidth));
    return h;
}

//#include lib_nebula_field

void main() {
    vec2 uv = view();
    nebSetup();
    gT = nebTime();
    float e = nebEnergy();
    float swell = clamp(SND_ENERGY_TREND, 0.0, 1.5);
    float bass = clamp(0.6 * SND_BASS_PRESENCE + 0.4 * sndLevel(SND_BASS_ATT), 0.0, 1.3) * e;
    float hats = clamp(SND_HAT_ENV, 0.0, 1.0);
    float kPulse = nebKnob(0);
    float kTexture = nebKnob(1);
    float kFlow = nebKnob(2);
    float kTone = nebKnob(3);
    float kBuild = nebKnob(4);
    float kSpace = nebKnob(5);
    float key = nebKeyShift(0.1) + 0.6 * kTone;
    gOct = nebVolOctaves(1.0);
    gWidth = 0.03 * (1.0 + 0.7 * bass) * (1.0 + 0.5 * kTexture);
    gNebFlow = kFlow;

    // Knot hue: re-picked per onset, sliding to the new value as the envelope falls.
    float env = clamp(SND_ONSET_ENV, 0.0, 1.0);
    env = env * env * (3.0 - 2.0 * env);
    float seed = mod(floor(SND_ONSET_COUNT), 512.0);
    float knotHue = mix(nebHash1(seed), nebHash1(seed - 1.0), env);

    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);

    vec3 filCol = nebEmission(0.6 + key, 0.1);
    vec3 knotCol = nebEmission(0.08 + 0.35 * knotHue, 0.55);

    NebSong m = nebSong();
    key += 0.18 * (m.sect - 0.5);
    float waveAt = 1.0 + 16.0 * (1.0 - m.kick);
    float packK = 1.5 + 2.0 * m.build;

    // The galaxies: thin disks met exactly, painted on the way by the march.
    vec3 galLight = vec3(0.0);
    float galCover = 0.0;
    float tGal = 1e5;
    vec3 flare = vec3(0.0);
    float slab = floor(ro.z / 6.0);
    for (int i = 0; i < 3; i++) {
        float seed;
        vec3 c = nebAlong(slab + float(i), 6.0, vec2(3.2, 2.6), 57.0, seed);
        float fade = nebAlongFade(c.z - ro.z, 22.0);
        if (fade <= 0.0) continue;
        float glowT;
        float d = nebRayPoint(ro, rd, c, glowT);
        float rad = 0.45 + 0.6 * nebHash1(seed + 5.0);
        // Nothing of a galaxy or its beams lies farther than this.
        if (d > rad * 4.0) continue;
        vec3 n = normalize(nebDir(seed + 9.0) + vec3(0.0, 0.0, -0.7));
        vec3 hue = nebEmission(0.05 + 0.6 * nebHash1(seed + 6.0) + key, 0.35);
        float tg;
        float x;
        nebDisc(ro, rd, c, n, 0.0, rad, tg, x);
        if (tg > 0.0 && x < 1.0) {
            vec3 off = ro + rd * tg - c;
            vec3 u = normalize(cross(n, vec3(0.0, 1.0, 0.0)));
            vec2 g = vec2(dot(off, u), dot(off, cross(n, u))) / rad;
            float arms = 2.0 + floor(3.0 * nebHash1(seed + 7.0));
            float wave = 0.5 + 0.5 * nebSpiralWave(g * 1.4, arms, 0.35, gT * (0.5 + nebHash1(seed + 8.0)));
            float r2 = dot(g, g);
            float disk = exp(-r2 * 3.5) * (1.0 - smoothstep(0.7, 1.0, r2));
            vec3 light = hue * disk * wave * wave * 1.7 + mix(hue, vec3(1.0), 0.6) * exp(-r2 * 30.0) * 1.3;
            if (tg < tGal) tGal = tg;
            galLight += light * fade * (1.0 - galCover);
            galCover += clamp(disk * fade, 0.0, 0.9) * (1.0 - galCover);
        }
        flare += hue * fade * exp(-d * d * 22.0) * 0.3 * (1.0 + m.kick * step(mod(slab + float(i), 3.0), 0.5));
        if (mod(slab + float(i), 3.0) < 0.5) {
            float len = rad * (1.2 + 0.8 * m.build + 2.0 * m.surge);
            for (int j = 0; j < 2; j++) {
                vec3 d2 = n * (j == 0 ? 1.0 : -1.0);
                flare += mix(hue, vec3(0.6, 0.75, 1.0), 0.6) * fade * nebStreak(ro, rd, c, c + d2 * len, 0.03);
                float run = fract(m.beats * 0.5);
                flare += fade * vec3(0.9) * nebPoint(ro, rd, c + d2 * len * run, 0.025) * (1.0 - run);
            }
        }
    }

    vec4 acc = vec4(0.0, 0.0, 0.0, 1.0);
    float tt = 0.1 + nebDither() * 0.08;
    for (int i = 0; i < NEB_VOL_MAX; i++) {
        if (float(i) >= uSteps) break;
        if (tt > WB_FAR || float(i) >= uSteps * 0.7) break;
        if (tGal < tt) {
            acc.rgb += acc.a * (galLight + flare);
            acc.a *= 1.0 - galCover;
            tGal = 1e5;
            galCover = -1.0;
        }
        vec3 p = ro + rd * tt;
        NebHit at = nebField(p, gOct);
        vec2 d = vec2(at.edge, at.knot);
        // Filaments widen a little with distance, so far ones stay sampled.
        float w = gWidth * (1.0 + tt * 0.05);
        float dt = nebVolDt(tt, 0.03, 0.012);
        if (d.x < 3.0 * w || d.y < 7.0 * w) {
            // Inside a filament's or knot's glow: never step past its width.
            dt = min(dt, 1.8 * w);
            float clump = 0.45 + 1.1 * nebFbm3(p * 1.0 + vec3(1.3, 4.1, 0.0), gOct);
            float fil = exp(-(d.x * d.x) / (w * w)) * clump;
            float knot = exp(-(d.y * d.y) / (w * w * 9.0));
            float fade = exp(-tt * 0.06 / (1.0 + 0.4 * kSpace)) * smoothstep(0.5, 2.2, tt) * (1.0 - smoothstep(13.0, WB_FAR, tt));
            // Packets of light running along the threads; the kick's wave.
            float pk = 0.5 + 0.5 * cos((p.x + p.y + p.z) * (NEB_PI * 0.75) - m.beats * NEB_PI);
            pk *= pk;
            pk *= pk;
            float wave = m.kick * nebFront(tt, waveAt, 1.2);
            fil *= 1.0 + packK * pk * pk + 1.4 * wave;
            vec3 emission = (filCol * fil * 0.9 + knotCol * knot * (1.8 * (1.0 + kBuild))) * fade / (1.0 + tt * 0.05);
            nebVolEmit(acc, emission * 1.9, knot * 6.0 + clump * exp(-(d.x * d.x) / (w * w)) * 0.5, dt);
            if (acc.a < 0.08) break;
        } else {
            dt = max(dt, min(d.x - 2.5 * w, d.y - 6.5 * w) * 0.9);
        }
        tt += dt;
    }

    vec3 bg = pal(0.66 + key) * 0.012 + nebStars(nebSky(rd), 7.0, 2, vec2(0.0), 0.8, 0.16, hats, gT) * 0.7;
    // Galaxies and beams the march never reached.
    if (tGal < 1e5) {
        bg = bg * (1.0 - galCover) + galLight + flare;
    } else if (galCover >= 0.0) {
        bg += flare;
    }
    vec3 col = (acc.rgb + acc.a * bg) * (1.0 + 0.5 * kPulse);
    // Matter falling down the threads, past the eye.
    for (int i = 0; i < 8; i++) {
        float fi = float(i);
        float run = gT * (0.25 + 0.2 * nebHash1(fi)) + fi * 0.21;
        float seed = floor(run) * 5.0 + fi * 19.0;
        vec3 at = ro + vec3((nebHash1(seed) - 0.5) * 4.0, (nebHash1(seed + 1.0) - 0.5) * 3.0, 6.0 * (1.0 - fract(run)) + 0.6);
        vec3 fall = normalize(nebDir(seed + 2.0));
        at += fall * fract(run) * 1.5;
        col += acc.a * filCol * nebStreak(ro, rd, at, at - fall * 0.35, 0.008) * sin(NEB_PI * fract(run)) * (0.4 + 1.8 * m.hat);
    }
    col *= 0.85 + 0.15 * swell;
    col *= 0.78 + 0.22 * (1.0 - smoothstep(0.4, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
