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
//#include lib_terra

// Terrain Dunes: gliding low over a sea of sand dunes in afternoon sun. The
// dunes are transverse ridges: a long, gentle windward back and a short steep
// slip face, made by one asymmetric wave profile read through a phase that
// runs across the wind and is bent by a soft fbm, so the crests sinuously
// break and rejoin like real ones. The low sun throws the slip faces into
// shade, which is what draws them. Over every surface lie wind ripples, small
// and dense, added to the NORMAL only: they would cost the march dearly and
// add nothing to the silhouette.
//
// The dune phase runs at 48/128 of a cycle per lattice cell along z (an
// integer number of crests per tile) and the ripples at an integer rate, so
// both tile with lib_terra's field (see its header).
//
// ---- audio ------------------------------------------------------------------
//
// Hats (SND_HAT_ENV) SHIMMER THE RIPPLES: each hat deepens the ripple relief and
// scatters glints of mica across the sunlit sand, both fading with the hat's
// envelope - local glitter, never a frame flash. Bass (sndShaped(SND_LOW)) swells
// the dunes a little, slowly. Brightness follows (0.5 * (SND_BASS_PRESENCE + SND_MID_PRESENCE)) only.
//
// THE WORLD. The dunes themselves creep downwind, and each kick sends a ring of
// sand running out over them. Standing stones pass on either side, each capped
// with a light that answers its own pitch class (chroma). A dust devil wanders
// across the way, spinning faster as a build winds up, and blows wide in the
// drop. Hats throw grains hopping along the wind, the pan steering them. The
// sun sinks and a great pale moon climbs as the song goes on; stars follow.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the ripples' wind drift. Complexity (uMorph) fades in
// an octave of the bending field. Chaos (uWarp, uTurbulence, uTwist) bends
// the crests (terraChaos). Energy (uIntensity) scales the hat shimmer and the
// bass swell. Colour is terraPal() in the sand and sky. Space is the rig.

#define DN_MAX_STEPS 112
#define DN_FAR 38.0
#define DN_EYE 2.3
/** The dune wave's phase per lattice cell: x free, z a multiple of 1/128 so it tiles. */
const vec2 DN_WAVE = vec2(0.25, 0.375);
/** The ripples' phase per lattice cell: integers, so they tile. */
const vec2 DN_RIPPLE = vec2(4.0, 6.0);

float gOct;
float gSwellAmp;
/** The kick's ring (centre, envelope) and how far the dunes have crept. */
vec3 gKick;
float gCreep;

float terraMap(vec2 xz) {
    xz = terraChaos(terraWrap(xz));
    float f = terraFbm(xz, gOct);
    float u = fract(dot(xz * TERRA_FREQ, DN_WAVE) + 0.4 * f - gCreep);
    // Windward back up to the crest at 0.78, slip face down to 1: equal (0) at
    // both ends, so the fract leaves no step.
    float w = u < 0.78 ? smoothstep(0.0, 0.78, u) : 1.0 - smoothstep(0.78, 1.0, u);
    return gSwellAmp * (0.85 * w * (0.6 + 0.4 * f) + 0.2 * f);
}

//#include lib_terra_field

/** The ground with the kick's ring on it (terraMap stays the standing dunes). */
float dunes(vec2 xz) {
    return terraField(xz) + 0.2 * terraShock(length(xz - gKick.xy), gKick.z, 10.0, 1.6);
}

/** Standing stones, one to a cell along the way, on alternating sides; the lamp on each is its pitch class. */
void stones(vec3 ro, vec3 rd, vec3 sun, vec3 haze, inout vec3 col, inout float maxT) {
    float first = floor(ro.z / 7.0);
    for (int i = 0; i < 4; i++) {
        float id = first + float(i);
        float side = mod(id, 2.0) < 0.5 ? -1.0 : 1.0;
        vec2 at = vec2(ro.x + side * (2.2 + 3.0 * terraRand(id, 1.0)), 7.0 * id + 5.0 * terraRand(id, 2.0));
        float tall = 1.7 + 1.4 * terraRand(id, 3.0);
        vec3 n;
        float t = terraBox(ro, rd, vec3(at.x, 0.5 * tall, at.y), vec3(0.2, 0.5 * tall, 0.13), n);
        float far = length(at - ro.xz);
        float fog = 1.0 - exp(-far * 0.03);
        if (t > 0.0 && t < maxT) {
            float y = ro.y + rd.y * t;
            float carve = step(0.55, fract(y * 3.0 + terraRand(id, 4.0))) * step(0.5, terraHash3(vec3(floor(y * 3.0), id, 9.0)));
            col = mix(vec3(0.24, 0.13, 0.10) * (0.35 + 1.1 * max(dot(n, sun), 0.0)) * (1.0 - 0.3 * carve), haze, fog);
            maxT = t;
        }
        // The lamp's glow is small: skip it for rays that pass nowhere near.
        if (terraDot(ro, rd, vec3(at.x, tall + 0.22, at.y), 0.9, maxT) < 0.02) continue;
        float note = mod(id * 7.0, 12.0);
        float lit = sndChroma(note);
        vec3 lamp = vec3(at.x, tall + 0.22, at.y);
        col += terraPal(note / 12.0) * (terraDot(ro, rd, lamp, 0.09 + 0.07 * lit, maxT) * (0.25 + lit)
                                         + 0.18 * lit * terraDot(ro, rd, lamp, 0.5, maxT)) * (1.0 - fog);
    }
}

/** A funnel of sand: the ray's nearest pass to a leaning axis, banded by a twist that turns on the clock. */
float devil(vec3 ro, vec3 rd, float maxT, float t0, out float bands) {
    bands = 0.0;
    float run = fract(t0 * 0.021 + uSpawnSeed + 0.55);
    vec2 at = vec2(ro.x - 7.0 + 14.0 * run, ro.z + 12.0 + 2.0 * sin(t0 * 0.11));
    vec2 d = rd.xz;
    float t = dot(at - ro.xz, d) / max(dot(d, d), 1e-4);
    if (t <= 0.0 || t > maxT) return 0.0;
    float y = ro.y + rd.y * t;
    float top = 3.2 + 1.2 * gSong.build;
    if (y < 0.0 || y > top) return 0.0;
    vec2 off = ro.xz + d * t - at - 0.25 * vec2(sin(y * 1.7 + t0 * 1.3), cos(y * 1.3 + t0)) * y * 0.4;
    float rad = (0.18 + 0.17 * y * y * 0.35) * (1.0 + 0.7 * gSong.drop);
    float x = length(off) / rad;
    if (x > 1.6) return 0.0;
    float side = (off.x * d.y - off.y * d.x) > 0.0 ? 1.0 : -1.0;
    bands = 0.5 + 0.5 * sin(y * 8.0 - t0 * (5.0 + 5.0 * gSong.build) + side * asin(clamp(x, 0.0, 1.0)) * 3.0);
    return (1.0 - smoothstep(0.55, 1.5, x)) * (1.0 - smoothstep(top * 0.6, top, y)) * (0.45 + 0.4 * bands);
}

void main() {
    vec2 uv = view();
    terraSetup();
    // This style's own inputs (lib_terra's shell), mapped once: TEXTURE the ripples' relief.
    float ripple = 0.10 * gTerraWidth;
    float t0 = terraTime();
    float swell = clamp((0.5 * (SND_BASS_PRESENCE + SND_MID_PRESENCE)), 0.0, 1.5);
    float energy = terraEnergy();
    float hat = clamp(SND_HAT_ENV * energy, 0.0, 1.0);
    gSwellAmp = 1.0 + 0.15 * clamp(sndShaped(SND_LOW), 0.0, 1.2) * energy;
    gOct = terraOctaves(2.0);
    gKick = vec3(0.0, 0.0, clamp(SND_KICK_ENV * energy, 0.0, 1.0));
    gCreep = t0 * 0.018;
    float hMax = 1.05 * gSwellAmp + 0.2 * gKick.z;

    vec3 ro;
    vec3 rd;
    terraFly(uv, DN_EYE, 0.2, ro, rd);
    gKick.xy = ro.xz + vec2(4.0 * (terraRand(floor(SND_KICK_RANDOM * 97.0), 2.0) - 0.5), 8.0);

    float late = gSong.evolve;
    vec3 sun = normalize(vec3(0.9, 0.34 - 0.2 * late, 0.25));
    vec3 sunCol = vec3(1.0, 0.86, 0.66);
    vec3 zenith = mix(vec3(0.10, 0.28, 0.62), terraPal(0.6) * 0.5, 0.15);
    vec3 horizon = mix(vec3(0.80, 0.74, 0.62), terraPal(0.1), 0.15);
    zenith = mix(zenith, vec3(0.05, 0.05, 0.18), 0.7 * late);
    horizon = mix(horizon, vec3(0.62, 0.34, 0.36), 0.7 * late);
    sunCol = mix(sunCol, vec3(1.0, 0.6, 0.42), 0.6 * late);

    float hitT = -1.0;
    vec2 span = terraSlab(ro, rd, hMax, DN_FAR);
    if (span.x >= 0.0) {
        float t = span.x;
        float tPrev = t;
        float dyPrev = 1.0;
        for (int i = 0; i < DN_MAX_STEPS; i++) {
            if (float(i) >= uSteps) break;
            if (t > span.y) break;
            vec3 p = ro + rd * t;
            float dy = p.y - dunes(p.xz);
            if (dy < terraEps(t)) {
                hitT = terraRefine(tPrev, dyPrev, t, dy);
                break;
            }
            tPrev = t;
            dyPrev = dy;
            t += terraStep(dy, t, 0.5);
        }
        // Out of budget short of the far end: a grazing ray creeping along a
        // slope. Shade the ground where it got to rather than show sky through it.
        if (hitT < 0.0 && t <= span.y) hitT = t;
    }

    vec3 col = terraSky(rd, sun, zenith, horizon, sunCol);
    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n = terraNormal(p.xz, 0.003 * hitT + 0.01);
        float ringD = length(p.xz - gKick.xy);
        float ring = terraShock(ringD, gKick.z, 10.0, 1.6);
        vec2 out2 = (p.xz - gKick.xy) / max(ringD, 0.1);
        n = normalize(n + vec3(out2.x, 0.0, out2.y) * ring * 0.55);
        // Ripples: a bump on the normal across DN_RIPPLE, wandering with a
        // fine noise, drifting downwind, fading out before they would alias.
        vec2 q = terraWrap(p.xz) * TERRA_FREQ;
        float ph = TERRA_TAU * (dot(q, DN_RIPPLE) + 0.8 * terraNoise(q * 4.0)) - t0 * 0.6;
        float fade = exp(-hitT * 0.09) * smoothstep(0.2, 0.7, n.y);
        vec2 dir = normalize(DN_RIPPLE);
        n = normalize(n + vec3(dir.x, 0.0, dir.y) * cos(ph) * (ripple + 0.22 * hat) * fade);

        float dif = max(dot(n, sun), 0.0);
        float sky = 0.5 + 0.5 * n.y;
        vec3 sand = mix(vec3(0.92, 0.58, 0.30), terraPal(0.08 + 0.1 * (p.y / hMax)), 0.12);
        col = sand * dif * sunCol * 1.4;
        col += sand * sky * zenith * 0.3;
        // Mica: a glint per tiny cell, only on hats and only where the sun lands.
        float g = terraHash3(vec3(floor(q * 120.0), 3.0));
        col += sunCol * step(0.992, g) * hat * dif * fade * 1.4;
        col += sunCol * sand * max(ring, 0.0) * 0.5;
        col = terraFog(col, rd, hitT, 0.03, horizon, sun, sunCol);
    } else {
        col += vec3(0.85, 0.9, 1.0) * terraStars(rd, 0.006) * smoothstep(0.3, 0.9, late) * smoothstep(0.08, 0.35, rd.y);
        vec4 moon = terraBody(rd, normalize(vec3(-0.35, 0.03 + 0.3 * late, 1.0)), 0.16, normalize(vec3(0.9, 0.2, -0.3)), vec3(0.98, 0.86, 0.74), vec3(0.7, 0.52, 0.5));
        col = mix(col, mix(moon.rgb, col, 0.45 - 0.25 * late), moon.a * smoothstep(0.0, 0.08, rd.y));
    }

    float maxT = hitT > 0.0 ? hitT : 1e4;
    stones(ro, rd, sun, horizon, col, maxT);
    float bands;
    float funnel = devil(ro, rd, maxT, t0, bands);
    col = mix(col, mix(vec3(0.55, 0.32, 0.2), vec3(0.96, 0.74, 0.5), bands), funnel);
    // Grains hopping along the wind in ballistic skips, thrown by the hats.
    vec2 wind = vec2(0.45 + 0.4 * SND_STEREO_PAN, 0.0);
    float hop = abs(sin(uv.x * 9.0 - t0 * 4.0)) * 0.05;
    float grain = uv.y < 0.05 ? terraMotes(uv * vec2(1.0, 1.8) + vec2(0.0, hop), t0, wind, 0.3) : 0.0;
    col += sunCol * grain * (0.15 + 0.85 * hat) * (1.0 - smoothstep(-0.45, 0.05, uv.y)) * 0.6;

    col *= 0.84 + 0.18 * swell;
    col *= 0.8 + 0.2 * (1.0 - smoothstep(0.3, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
