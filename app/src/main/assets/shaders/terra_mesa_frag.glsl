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

// Terrain Mesa: high flight over desert table-lands. The height is lib_terra's
// fbm QUANTISED into four tiers: each tier is a flat top, and the step to the
// next is a short steep cliff (a smoothstep over the last third of the step,
// so it is continuous and the march can follow it). A fine noise added before
// quantising frays the cliff lines into buttes and promontories. The cliff
// faces carry strata - horizontal bands keyed to world height, so a layer
// lines up across every mesa as real bedding does - and the tops are darker
// varnished caprock under a hard, high sun.
//
// The cliffs are the steepest ground in the family, so the march steps short
// (k 0.2); rays from this high mostly land on flat tops in a few steps.
//
// ---- audio ------------------------------------------------------------------
//
// Bass (sndShaped(SND_LOW) with sndSpectrum(0.23)) RAISES THE TABLES: each tier stands
// taller on low notes, the upper ones most, so the skyline lifts and settles
// with the bass. The rise is clamped below the eye. The mid band
// (SND_MID_PRESENCE) slides the strata's colours through the palette. Brightness
// follows (0.5 * (SND_BASS_PRESENCE + SND_MID_PRESENCE)) only.
//
// THE WORLD. The skyline is an equaliser: each stretch of country rises with
// its own EQ band, so the tables stand up and sit down across the frame.
// Hot-air balloons float past, burners roaring on the snare. An eagle wheels on
// the wing, beating once a beat. Tumbleweed hops across the tops, bouncing
// higher on each kick. A rain cloud trails its shaft across the distance,
// thickening through a build, and a double bow stands in it during the drop.
// The sun goes down the sky over the song, the strata turning red.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the Chaos drift. Complexity (uMorph) fades in an
// octave of fraying along the cliff lines. Chaos (uWarp, uTurbulence,
// uTwist) bends the table-lands (terraChaos). Energy (uIntensity) scales the
// rise and the strata's slide. Colour is terraPal() in the strata and sky. Space is
// the rig.

#define MS_MAX_STEPS 128
#define MS_FAR 44.0
#define MS_EYE 4.0
#define MS_TIERS 4.0
#define MS_AMP 2.2

float gOct;
float gRise;
/** Four EQ bands, read once (the map is called per march step). */
vec4 gEq;
/** Where a tier's riser starts in its step (0.62 at rest): TEXTURE widens or narrows the cliff. */
float gEdge;

float terraMap(vec2 xz) {
    float f = terraFbm(terraChaos(terraWrap(xz)), gOct);
    float s = clamp((f - 0.3) / 0.42, 0.0, 1.0) * MS_TIERS;
    float tier = (floor(s) + smoothstep(gEdge, 1.0, fract(s))) / MS_TIERS;
    // Each stretch of country answers one EQ band.
    float at = fract(xz.x * 0.11 + xz.y * 0.043) * 4.0;
    vec4 w = max(1.0 - abs(mod(at - vec4(0.0, 1.0, 2.0, 3.0) + 2.0, 4.0) - 2.0), 0.0);
    float eq = dot(w, gEq);
    return MS_AMP * tier * (1.0 + (gRise + 0.6 * gRise * eq) * tier) + 0.15 * f;
}

//#include lib_terra_field

void main() {
    vec2 uv = view();
    terraSetup();
    // This style's own inputs (lib_terra's shell), mapped once.
    gEdge = terraAt(gTerraIn.width, 0.62, 0.2);
    float swell = clamp((0.5 * (SND_BASS_PRESENCE + SND_MID_PRESENCE)), 0.0, 1.5);
    float energy = terraEnergy();
    float bass = clamp(0.5 * sndShaped(SND_LOW) + 0.5 * sndSpectrum(0.23), 0.0, 1.2);
    gRise = 0.16 * bass * energy;
    gEq = clamp(vec4(sndEq(0.1), sndEq(0.35), sndEq(0.6), sndEq(0.85)) - 0.6, 0.0, 1.0);
    gOct = terraOctaves(4.0);
    float hMax = MS_AMP * (1.0 + 1.6 * gRise) + 0.15;
    float hue = 0.25 * clamp(SND_MID_PRESENCE, 0.0, 1.0) * min(energy, 1.5);

    vec3 ro;
    vec3 rd;
    terraFly(uv, MS_EYE, 0.32, ro, rd);

    float t0 = terraTime();
    float late = gSong.evolve;
    vec3 sun = normalize(vec3(0.7, 0.55 - 0.38 * late, 0.35));
    vec3 sunCol = mix(vec3(1.0, 0.92, 0.78), vec3(1.0, 0.52, 0.26), late);
    vec3 zenith = mix(vec3(0.22, 0.42, 0.72), terraPal(0.6) * 0.5, 0.2);
    vec3 horizon = mix(vec3(0.88, 0.78, 0.64), terraPal(0.08), 0.15);
    zenith = mix(zenith, vec3(0.13, 0.11, 0.32), 0.65 * late);
    horizon = mix(horizon, vec3(0.93, 0.5, 0.36), 0.65 * late);
    float kick = clamp(SND_KICK_ENV * energy, 0.0, 1.0);
    float snare = clamp(SND_SNARE_ENV * energy, 0.0, 1.0);

    float hitT = -1.0;
    float used = 0.0;
    vec2 span = terraSlab(ro, rd, hMax, MS_FAR);
    if (span.x >= 0.0) {
        float t = span.x;
        float tPrev = t;
        float dyPrev = 1.0;
        for (int i = 0; i < MS_MAX_STEPS; i++) {
            if (float(i) >= uSteps) break;
            if (t > span.y) break;
            used = float(i);
            vec3 p = ro + rd * t;
            float dy = p.y - terraField(p.xz);
            if (dy < terraEps(t)) {
                hitT = terraRefine(tPrev, dyPrev, t, dy);
                break;
            }
            tPrev = t;
            dyPrev = dy;
            t += min(terraStep(dy, t, 0.2), 0.8 + 0.04 * t);
        }
        // Out of budget short of the far end: a grazing ray creeping along a
        // slope. Shade the ground where it got to rather than show sky through it.
        if (hitT < 0.0 && t <= span.y) hitT = t;
    }

    vec3 col = terraSky(rd, sun, zenith, horizon, sunCol);
    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n = terraNormal(p.xz, 0.003 * hitT + 0.008);
        float dif = max(dot(n, sun), 0.0);
        float sky = 0.5 + 0.5 * n.y;
        // Strata keyed to world height, wobbled a little so they are not ruled lines.
        float wob = terraNoise(terraWrap(p.xz) * (TERRA_FREQ * 4.0));
        float band = p.y * 5.5 + 0.6 * wob;
        float stripe = 0.5 + 0.5 * sin(band * 3.1);
        vec3 face = mix(vec3(0.74, 0.36, 0.20), terraPal(0.05 + hue + 0.08 * floor(band)), 0.15);
        face = mix(face, vec3(0.92, 0.80, 0.62), 0.35 * stripe);
        vec3 cap = mix(vec3(0.45, 0.28, 0.18), terraPal(0.02 + hue) * 0.5, 0.1);
        vec3 base = mix(face, cap, smoothstep(0.8, 0.95, n.y));
        col = base * (dif * sunCol * 1.1 + sky * zenith * 0.45) * terraStepAO(used);
        col = terraFog(col, rd, hitT, 0.03, horizon, sun, sunCol);
    }

    float maxT = hitT > 0.0 ? hitT : 1e4;

    // The rain shaft: a wandering column in the far country, streaked.
    float rx = -0.35 + 0.25 * sin(t0 * 0.03);
    float ax = rd.x / max(rd.z, 0.2) - rx;
    if (rd.z > 0.3 && maxT > 14.0 && abs(ax) < 0.4) {
        float ay = rd.y / rd.z;
        float body = exp(-ax * ax * 30.0) * (1.0 - smoothstep(0.1, 0.16, ay));
        float streak = terraNoise(vec2((ax + ay * 0.3 * (1.0 + SND_STEREO_PAN)) * 90.0, ay * 14.0 + t0 * 5.0));
        col = mix(col, horizon * 0.55, body * (0.35 + 0.35 * streak + 0.25 * gSong.build));
        float c = (ay - 0.14) * 22.0;
        float cloud = exp(-c * c - ax * ax * 16.0) * (0.7 + 0.3 * terraNoise(vec2(ax * 18.0 + t0 * 0.2, ay * 30.0)));
        col = mix(col, vec3(0.34, 0.28, 0.34), clamp(cloud * (0.9 + 0.5 * gSong.build), 0.0, 0.92));
    }
    // A double bow opposite in the drop.
    if (hitT < 0.0 && gSong.drop > 0.0) {
        float r = length(vec2(rd.x / max(rd.z, 0.2) - 0.25, rd.y / max(rd.z, 0.2) + 0.16));
        float b1 = (r - 0.42) * 30.0;
        float b2 = (r - 0.52) * 30.0;
        col += (terraPal(b1 * 0.3) * exp(-b1 * b1) + 0.4 * terraPal(-b2 * 0.3) * exp(-b2 * b2)) * 0.45 * gSong.drop;
    }

    // The balloons fly over the tables: rays well below the horizon skip them.
    for (int i = 0; i < 4 && rd.y > -0.2; i++) {
        float k = float(i);
        float z = ro.z + mod(8.0 * k + 3.0 - (ro.z - 0.3 * t0), 32.0) + 7.0;
        vec3 c = vec3(ro.x + 9.0 * (terraRand(k, 21.0) - 0.5) + 1.5 * sin(t0 * 0.05 + k), 3.6 + 1.7 * terraRand(k, 22.0) + 0.25 * sin(t0 * 0.5 + k * 3.0) + 0.4 * snare, z);
        terraBalloon(ro, rd, c, 0.62, terraPal(0.29 * k + SND_KEY_HUE), terraPal(0.29 * k + 0.45), sun, snare, col, maxT);
    }

    // Tumbleweed: rolling across on beat-length hops, the kick throwing them higher.
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        float run = fract(t0 * (0.05 + 0.015 * k) + terraRand(k, 23.0));
        vec2 at = vec2(ro.x - 6.0 + 12.0 * run, ro.z + 6.0 + 3.0 * k);
        float hop = abs(sin(3.14159 * (gSong.beats + 0.33 * k))) * (0.3 + 0.9 * kick);
        // Cull before the height read: the column the weed can hop in.
        float tw = (at.y - ro.z) / max(rd.z, 0.2);
        if (tw > maxT + 0.5 || abs(ro.x + rd.x * tw - at.x) > 0.4 || abs(ro.y + rd.y * tw - 1.8) > 2.4) continue;
        vec3 c = vec3(at.x, terraField(at) + 0.22 + hop, at.y);
        if (terraSphere(ro, rd, c, 0.24) > 0.0 && length(c - ro) < maxT) {
            vec3 q = (ro + rd * dot(c - ro, rd) - c) / 0.24;
            float spin = run * 40.0;
            vec2 w = mat2(cos(spin), sin(spin), -sin(spin), cos(spin)) * q.xy;
            float twig = smoothstep(0.42, 0.62, terraNoise(w * 4.0 + 3.0 * k));
            col = mix(col, vec3(0.34, 0.2, 0.08) * (0.7 + 0.7 * max(q.y, 0.0)), twig * (1.0 - smoothstep(0.7, 1.0, length(q))));
        }
    }

    // The eagle.
    if (rd.z > 0.3) {
        vec2 lead = vec2(0.34 * sin(t0 * 0.12 + 1.0), 0.1 + 0.07 * cos(t0 * 0.12));
        float bird = terraFlock(rd.xy / rd.z, lead, 0.05, TERRA_TAU * gSong.beats * 0.5, 1);
        col = mix(col, vec3(0.1, 0.05, 0.04), bird);
    }

    col *= 0.84 + 0.18 * swell;
    col *= 0.8 + 0.2 * (1.0 - smoothstep(0.3, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
