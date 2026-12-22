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

// Terrain Glacier: flying over an ice field broken into terraces and split by
// crevasses, under a pale cold sky with a low white sun. The field is lib_terra's
// fbm, terraced (a smoothstep inside each step, so the steps meet without a
// crack) and mixed most of the way toward the terraced copy, so the ice reads
// as shelves of firn stepping down to the valley. Crevasses are the
// mid-contour of a second, finer noise, cut downward as narrow trenches; they
// glow blue from inside, the colour light takes after travelling through ice.
// The surface is lit with a sharp specular and a strong Fresnel sheen.
//
// Cracks and risers are steep, so the march steps short (k 0.3).
//
// ---- audio ------------------------------------------------------------------
//
// Snare (SND_SNARE_ENV) CRACKS THE ICE: each snare widens the crevasses a little
// (geometry, easing back with the envelope) and strikes glints of light along
// their lips - points of light on the crack edges only, never the frame.
// Bass (sndShaped(SND_LOW)) deepens the blue inside the crevasses. Brightness follows
// SND_INTENSITY only.
//
// THE WORLD. Seracs, blades of ice, stand out of the shelves and grow taller
// in a drop. Columns of light rise out of the ice, one to each pitch class that
// sounds (chroma). The low sun wears a halo with sun dogs that widens with
// harmonic tension. Each snare throws shards off the ice on ballistic arcs,
// and snow drives across on the stereo pan, thicker through a build. The light
// walks from white noon to rose alpenglow and back over the song.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the glints' shimmer and the Chaos drift. Complexity
// (uMorph) fades in an octave of shelf detail. Chaos (uWarp, uTurbulence,
// uTwist) bends the shelves and cracks (terraChaos). Energy (uIntensity)
// scales the snare's crack and glints. Colour is terraPal() in the ice's blues and
// the sky. Space is the rig.

#define GC_MAX_STEPS 120
#define GC_FAR 36.0
#define GC_EYE 2.5
#define GC_AMP 1.7
#define GC_SHELVES 6.0

float gOct;
float gCrackW;
/** The seracs' height (the drop raises them). */
float gSerac;

/** The fine noise both the crevasses (its mid contour) and the seracs (its peaks) are cut from. */
float iceNoise(vec2 xz) {
    return terraNoise(xz * (TERRA_FREQ * 3.0) + vec2(41.0, 17.0));
}

/** 1 at the middle of a crevasse, 0 outside it. */
float crack(float c) {
    return 1.0 - smoothstep(0.0, gCrackW, abs(c - 0.5));
}

float terraMap(vec2 xz) {
    xz = terraChaos(terraWrap(xz));
    float f = terraFbm(xz, gOct);
    float s = f * GC_SHELVES;
    float terr = (floor(s) + smoothstep(0.3, 0.7, fract(s))) / GC_SHELVES;
    float c = iceNoise(xz);
    float spike = max(c - 0.77, 0.0) * 4.6;
    return GC_AMP * mix(f, terr, 0.75) - 0.35 * crack(c) + gSerac * min(spike * spike, 1.0);
}

//#include lib_terra_field

/** Light columns standing on the ice, one per cell along the way, each a pitch class. */
vec3 pillars(vec3 ro, vec3 rd, float maxT, float t0) {
    vec3 acc = vec3(0.0);
    float first = floor(ro.z / 4.0) + 1.0;
    for (int i = 0; i < 5; i++) {
        float id = first + float(i);
        float note = mod(id * 5.0, 12.0);
        float on = sndChroma(note);
        on *= on * on;
        if (on < 0.05) continue;
        vec2 at = vec2(ro.x + 9.0 * (terraRand(id, 1.0) - 0.5), 4.0 * id + 3.0 * terraRand(id, 2.0));
        vec2 d = rd.xz;
        float t = dot(at - ro.xz, d) / max(dot(d, d), 1e-4);
        if (t <= 0.0 || t > maxT) continue;
        float off = length(ro.xz + d * t - at);
        float y = ro.y + rd.y * t;
        float top = 1.6 + 3.5 * on + 1.5 * gSong.drop;
        float shaft = exp(-off * off * 90.0) + 0.25 * exp(-off * off * 8.0);
        float rise = 0.7 + 0.3 * sin(y * 6.0 - t0 * 4.0 + id);
        acc += mix(vec3(0.3, 0.75, 1.0), terraPal(note / 12.0), 0.7) * shaft * rise * on * (1.0 - smoothstep(top * 0.4, top, y)) * exp(-t * 0.04);
    }
    return acc;
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t0 = terraTime();
    float swell = clamp(SND_INTENSITY, 0.0, 1.5);
    float energy = terraEnergy();
    float snare = clamp(SND_SNARE_ENV * energy, 0.0, 1.0);
    float bass = clamp(sndShaped(SND_LOW), 0.0, 1.2);
    // TEXTURE the cracks' width (lib_terra's shell), the snare opening them on top.
    gCrackW = 0.03 * gTerraWidth + 0.02 * snare;
    gOct = terraOctaves(4.0);
    gSerac = 0.4 + 0.35 * gSong.drop + 0.15 * gSong.build;
    float hMax = GC_AMP + gSerac;

    vec3 ro;
    vec3 rd;
    terraFly(uv, GC_EYE, 0.24, ro, rd);

    float late = gSong.evolve;
    vec3 sun = normalize(vec3(-0.4, 0.2 - 0.12 * late, 0.85));
    vec3 sunCol = mix(vec3(1.0, 0.97, 0.92), vec3(1.0, 0.62, 0.55), late);
    vec3 zenith = mix(vec3(0.30, 0.48, 0.70), terraPal(0.58) * 0.6, 0.2);
    vec3 horizon = mix(vec3(0.80, 0.88, 0.95), terraPal(0.52), 0.12);
    zenith = mix(zenith, vec3(0.16, 0.14, 0.36), 0.7 * late);
    horizon = mix(horizon, vec3(0.93, 0.66, 0.68), 0.7 * late);

    float hitT = -1.0;
    float used = 0.0;
    vec2 span = terraSlab(ro, rd, hMax, GC_FAR);
    if (span.x >= 0.0) {
        float t = span.x;
        float tPrev = t;
        float dyPrev = 1.0;
        for (int i = 0; i < GC_MAX_STEPS; i++) {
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
            t += terraStep(dy, t, 0.34);
        }
        // Out of budget short of the far end: a grazing ray creeping along a
        // slope. Shade the ground where it got to rather than show sky through it.
        if (hitT < 0.0 && t <= span.y) hitT = t;
    }

    vec3 col = terraSky(rd, sun, zenith, horizon, sunCol);
    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n = terraNormal(p.xz, 0.003 * hitT + 0.008);
        vec2 w = terraChaos(terraWrap(p.xz));
        float cr = crack(iceNoise(w));
        float dif = max(dot(n, sun), 0.0);
        float sky = 0.5 + 0.5 * n.y;
        float fres = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 5.0);
        float spec = pow(max(dot(reflect(rd, n), sun), 0.0), 40.0);
        vec3 deep = mix(vec3(0.05, 0.30, 0.55), terraPal(0.6) * 0.6, 0.25) * (1.0 + 0.5 * bass);
        vec3 ice = mix(vec3(0.82, 0.90, 0.98), vec3(0.45, 0.70, 0.90), (1.0 - smoothstep(0.5, 0.9, n.y)));
        ice = mix(ice, deep, cr);
        col = ice * (dif * sunCol * 0.9 + sky * zenith * 0.7) * terraStepAO(used);
        col += deep * cr * 0.25;
        col += sunCol * spec * 0.6 + horizon * fres * 0.35;
        // Snare glints: tiny cells on the crack lips catch the light.
        float lip = smoothstep(0.05, 0.4, cr) * (1.0 - smoothstep(0.6, 0.95, cr));
        float g = terraHash3(vec3(floor(w * 30.0), floor(t0 * 6.0)));
        col += vec3(0.85, 0.95, 1.0) * step(0.9, g) * lip * snare * exp(-hitT * 0.08) * 1.5;
        col = terraFog(col, rd, hitT, 0.04, horizon, sun, sunCol);
    } else {
        // The halo and its two dogs.
        float ang = acos(clamp(dot(rd, sun), -1.0, 1.0));
        float rad = 0.36 + 0.07 * SND_TENSION;
        float h = (ang - rad) * 55.0;
        float halo = exp(-h * h);
        vec3 tintH = mix(vec3(1.0, 0.6, 0.4), vec3(0.6, 0.75, 1.0), clamp(h * 0.5 + 0.5, 0.0, 1.0));
        float level = (rd.y - sun.y) * 14.0;
        col += tintH * halo * (0.2 + 0.7 * exp(-level * level));
    }
    float maxT = hitT > 0.0 ? hitT : 1e4;
    col += pillars(ro, rd, maxT, t0);
    // Shards thrown off the ice by the snare.
    if (snare > 0.04) {
        float ev = SND_SNARE_TOGGLE + 2.0 * SND_PHRASE_INDEX;
        float age = 1.0 - snare;
        vec3 from = vec3(ro.x + 5.0 * (terraRand(ev, 3.0) - 0.5), 1.0, ro.z + 5.0 + 4.0 * terraRand(ev, 4.0));
        for (int i = 0; i < 12; i++) {
            float k = float(i);
            float a = TERRA_TAU * terraRand(k + 12.0 * mod(ev, 5.0), 5.0);
            float out2 = 0.6 + 1.8 * terraRand(k, 6.0);
            float v = 3.0 + 2.5 * terraRand(k, 7.0);
            vec3 c = from + vec3(cos(a) * (0.7 + out2 * age), terraArc(age, v, 5.0) + 0.9 * terraRand(k, 8.0), sin(a) * (0.7 + out2 * age));
            vec3 tail = c - 0.12 * vec3(cos(a) * out2, v - 5.0 * age, sin(a) * out2);
            col += vec3(0.8, 0.93, 1.0) * terraStreak(ro, rd, tail, c, 0.022, maxT) * snare * 1.2;
        }
    }
    col = mix(col, vec3(0.97, 0.98, 1.0), min(terraMotes(uv, t0, vec2(0.12 + 0.3 * SND_STEREO_PAN, -0.14), 0.25 + 0.4 * gSong.build), 1.0) * 0.6);

    col *= 0.82 + 0.18 * swell;
    col *= 0.8 + 0.2 * (1.0 - smoothstep(0.3, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
