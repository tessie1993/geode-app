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

// Terrain Canyon: flying low down a river canyon between sandstone walls. A
// high plateau with a winding channel cut out of it: the channel follows the
// travel axis (the rig flies down +z), meandering by a couple of sines with a
// whole number of bends per tile, and its walls step back in ledges - the
// height is half terraced - so the rock reads as bedded strata. The midday
// sun lights one wall and leaves the other in blue shade; the floor is a
// slow river that mirrors the strip of sky overhead.
//
// The walls are steep, so the march takes small steps (k 0.22): a vertical
// clearance says little about how close a wall is. Chaos warps the walls'
// rock, never the channel's line, so it cannot swing a wall into the eye; and
// in case the user widens the path's wander until the eye leaves the channel,
// the eye is held above the ground under it (one height read per pixel).
//
// ---- audio ------------------------------------------------------------------
//
// Bass (sndLevel(SND_BASS_ATT) with SND_BASS_PRESENCE) DRAWS THE WALLS IN: the channel narrows
// on low notes and opens as they pass, so the canyon squeezes the flight in
// time with the bass. Each kick (SND_KICK_ENV) sends a shimmer racing away down
// the river ahead - a band of light on the water only, never on the frame.
// Brightness follows SND_ENERGY_TREND only.
//
// THE WORLD. Natural rock arches span the channel and you fly under them.
// Waterfalls pour down the walls, running faster on the hats. Hot-air balloons
// drift in the strip of sky, their burners flaring on the snare and their
// colours following the key. Each kick throws spray off the river in ballistic
// arcs ahead. The hour turns with the song: noon to ember to a blue dusk with
// fireflies over the water in the quiet sections.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the river's flow. Complexity (uMorph) fades in an
// octave of rock. Chaos (uWarp, uTurbulence, uTwist) warps the walls' rock
// (terraChaos). Energy (uIntensity) scales the squeeze and the shimmer.
// Colour is terraPal() in the strata bands and the sky. Space is the rig.

#define CY_MAX_STEPS 128
#define CY_FAR 34.0
#define CY_EYE 1.1
#define CY_TOP 4.4

float gOct;
float gHalf;

/** The channel's centre line at world z (wrapped): 3 and 7 bends per tile, so it tiles. */
float channel(float z) {
    return 0.55 * sin(TERRA_TAU * 3.0 * z / TERRA_PERIOD) + 0.3 * sin(TERRA_TAU * 7.0 * z / TERRA_PERIOD + 1.0);
}

float terraMap(vec2 xz) {
    xz = terraWrap(xz);
    vec2 w = terraChaos(xz);
    float f = terraFbm(w, gOct);
    float d = abs(xz.x - channel(xz.y)) + 0.9 * (f - 0.5);
    float carve = smoothstep(gHalf, gHalf + 1.5, d);
    float h = (CY_TOP + 0.6 * f) * carve;
    // Ledges: a terraced copy (continuous: the smoothstep runs 0 to 1 within
    // each step) mixed half in, so the walls step without turning to stairs.
    float s = h * 3.0;
    float terr = (floor(s) + smoothstep(0.25, 0.75, fract(s))) / 3.0;
    return mix(h, terr, 0.5) + 0.04 * f;
}

//#include lib_terra_field

/**
 * The arches: a half ring of rock standing across the channel every 13 units,
 * a slab a few planes deep (the nearest plane that lands in the ring wins).
 * Returns the ray distance, or -1; `edge` is where in the ring's width it hit.
 */
float arches(vec3 ro, vec3 rd, float maxT, out float edge) {
    edge = 0.0;
    if (rd.z < 0.15) return -1.0;
    float first = floor(ro.z / 13.0) + 1.0;
    for (int i = 0; i < 3; i++) {
        float id = first + float(i);
        float z = 13.0 * id - 4.0 * terraRand(id, 6.0);
        for (int j = 0; j < 4; j++) {
            float t = (z + 0.16 * float(j) - ro.z) / rd.z;
            if (t <= 0.0 || t > maxT) continue;
            vec3 p = ro + rd * t;
            vec2 q = vec2(p.x - channel(mod(z, TERRA_PERIOD)), p.y - 1.0);
            if (q.y < -0.4 || abs(q.x) > 3.4) continue;
            float rough = terraNoise(q * 2.3 + id * 7.0) - 0.5;
            float r = length(q * vec2(0.82, 1.0)) + 0.35 * rough;
            float inner = 1.9 + 0.2 * terraRand(id, 7.0);
            float thick = 0.42 + 0.3 * terraRand(id, 8.0);
            if (r > inner && r < inner + thick) {
                edge = (r - inner) / thick;
                return t;
            }
        }
    }
    return -1.0;
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t0 = terraTime();
    float swell = clamp(SND_ENERGY_TREND, 0.0, 1.5);
    float energy = terraEnergy();
    float bass = clamp(0.6 * sndLevel(SND_BASS_ATT) + 0.4 * SND_BASS_PRESENCE, 0.0, 1.2);
    float kick = clamp(SND_KICK_ENV * energy, 0.0, 1.0);
    // TEXTURE the channel's half-width (lib_terra's shell), the bass squeezing it on top.
    gHalf = 1.7 * gTerraWidth - 0.3 * bass * min(energy, 1.5);
    gOct = terraOctaves(3.0);
    float hMax = CY_TOP + 0.65;

    vec3 ro;
    vec3 rd;
    terraFly(uv, CY_EYE, 0.06, ro, rd);
    ro.y = max(ro.y, terraField(ro.xz) + 0.5);

    float late = gSong.evolve;
    vec3 sun = normalize(vec3(0.55, 0.8 - 0.45 * late, 0.25));
    vec3 sunCol = mix(vec3(1.0, 0.9, 0.75), vec3(1.0, 0.5, 0.25), late);
    vec3 zenith = mix(vec3(0.12, 0.30, 0.65), terraPal(0.6) * 0.5, 0.2);
    vec3 horizon = mix(vec3(0.70, 0.62, 0.55), terraPal(0.05) * 0.8, 0.2);
    zenith = mix(zenith, vec3(0.06, 0.07, 0.22), 0.75 * late);
    horizon = mix(horizon, vec3(0.72, 0.34, 0.30), 0.75 * late);

    float hitT = -1.0;
    float used = 0.0;
    vec2 span = terraSlab(ro, rd, hMax, CY_FAR);
    if (span.x >= 0.0) {
        float t = span.x;
        float tPrev = t;
        float dyPrev = 1.0;
        for (int i = 0; i < CY_MAX_STEPS; i++) {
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
            t += min(terraStep(dy, t, 0.22), 0.6 + 0.05 * t);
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
        float ao = terraStepAO(used);
        float wz = mod(p.z, TERRA_PERIOD);
        float strata = 0.5 + 0.5 * sin(p.y * 9.0 + 2.0 * terraNoise(vec2(p.y * 3.0, wz * 0.25)));
        vec3 rock = mix(vec3(0.72, 0.36, 0.20), terraPal(0.04 + 0.12 * strata), 0.2) * (0.75 + 0.35 * strata);
        // The dry floor either side of the river: pale sand and gravel.
        rock = mix(rock, vec3(0.62, 0.52, 0.40), (1.0 - smoothstep(0.1, 0.35, p.y)) * smoothstep(0.8, 0.95, n.y));
        col = rock * (dif * sunCol * 1.3 + sky * zenith * 0.8 + 0.08) * ao;
        // Waterfalls: narrow sheets down the steep rock, one to a stretch of wall.
        float fallId = floor(wz / 8.0);
        float across = (wz - 8.0 * fallId - 2.0 - 4.0 * terraRand(fallId, 4.0)) / (0.3 + 0.25 * terraRand(fallId, 9.0));
        if (abs(across) < 1.0 && n.y < 0.85) {
            float run = terraNoise(vec2(across * 4.0 + 9.0 * fallId, p.y * 2.2 + t0 * (2.6 + 1.5 * SND_HAT_ENV)));
            float sheet = (1.0 - across * across) * smoothstep(0.3, 0.75, run + 0.2);
            col = mix(col, (zenith + vec3(0.5, 0.62, 0.7)) * (0.55 + 0.6 * run), sheet * 0.85 * smoothstep(0.1, 0.3, p.y));
        }
        // The river: the flat floor of the channel, a dark mirror of the sky.
        float water = (1.0 - smoothstep(0.6, 0.9, abs(p.x - channel(wz)))) * (1.0 - smoothstep(0.08, 0.2, p.y));
        if (water > 0.0) {
            float flow = sin(wz * (TERRA_TAU * 244.0 / TERRA_PERIOD) - t0 * 2.0 + 4.0 * terraNoise(vec2(p.x * 2.0, wz)));
            vec3 rn = normalize(vec3(0.03 * flow, 1.0, 0.05 * flow));
            float fres = 0.08 + 0.9 * pow(max(1.0 - max(dot(rn, -rd), 0.0), 0.0), 4.0);
            vec3 refl = terraSky(reflect(rd, rn), sun, zenith, horizon, sunCol);
            vec3 river = mix(vec3(0.03, 0.10, 0.12), refl, fres);
            // The kick's shimmer: a band running away from the eye down the river.
            float ahead = p.z - ro.z;
            float bandD = (ahead - 2.0 - 22.0 * (1.0 - kick)) * 0.35;
            float band = exp(-bandD * bandD) * kick;
            river += terraPal(0.55 + 0.1 * flow) * band * (0.5 + 0.5 * flow) * 0.6;
            col = mix(col, river, water);
        }
        col = terraFog(col, rd, hitT, 0.035, horizon, sun, sunCol);
    }

    float maxT = hitT > 0.0 ? hitT : 1e4;
    float edge;
    float ta = arches(ro, rd, min(maxT, CY_FAR), edge);
    if (ta > 0.0) {
        vec3 p = ro + rd * ta;
        float strata = 0.5 + 0.5 * sin(p.y * 9.0 + 2.0 * terraNoise(vec2(p.x * 3.0, p.y)));
        vec3 rock = mix(vec3(0.66, 0.31, 0.17), terraPal(0.08 + 0.1 * strata), 0.2) * (0.6 + 0.45 * strata);
        // Lit on top, shaded under the span.
        col = terraFog(rock * (sunCol * (0.2 + 0.8 * edge * edge) + zenith * 0.4), rd, ta, 0.035, horizon, sun, sunCol);
        maxT = ta;
    }

    // Balloons over the rim, drifting slowly down-canyon.
    float flare = clamp(SND_SNARE_ENV * energy, 0.0, 1.0);
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        float z = ro.z + mod(17.0 * k + 11.0 - (ro.z - 0.35 * t0), 39.0) + 6.0;
        vec3 c = vec3(channel(mod(z, TERRA_PERIOD)) + 1.3 * sin(k * 2.3 + t0 * 0.07), 4.0 + 1.3 * terraRand(k, 20.0) + 0.3 * sin(t0 * 0.4 + k * 2.0) + 0.5 * flare, z);
        terraBalloon(ro, rd, c, 0.75, terraPal(SND_KEY_HUE + 0.29 * k), terraPal(SND_KEY_HUE + 0.29 * k + 0.5), sun, flare, col, maxT);
    }

    // Spray: drops thrown off the river by the kick, falling back under gravity.
    float age = 1.0 - kick;
    if (kick > 0.04) {
        float beat = floor(SND_KICK_RANDOM * 97.0);
        float z0 = ro.z + 4.0 + 3.0 * terraRand(beat, 30.0);
        float x0 = channel(mod(z0, TERRA_PERIOD)) + 0.9 * (terraRand(beat, 31.0) - 0.5);
        for (int i = 0; i < 14; i++) {
            float k = float(i);
            float a = TERRA_TAU * terraRand(k, 32.0 + mod(beat, 4.0));
            float v = 2.6 + 2.0 * terraRand(k, 33.0);
            vec3 c = vec3(x0 + cos(a) * age * 1.3, 0.1 + terraArc(age, v, 4.5), z0 + sin(a) * age * 1.3);
            col += vec3(0.75, 0.88, 1.0) * terraDot(ro, rd, c, 0.04, maxT) * kick;
        }
    }

    // Fireflies over the water once the sun is low or the song is quiet.
    float night = max(gSong.calm, smoothstep(0.45, 0.9, late));
    if (night > 0.0) {
        for (int i = 0; i < 12; i++) {
            float k = float(i);
            float z = ro.z + mod(k * 1.37 + 7.0 * terraRand(k, 50.0) - ro.z, 11.0) + 1.0;
            vec3 c = vec3(channel(mod(z, TERRA_PERIOD)) + 2.0 * (terraRand(k, 51.0) - 0.5) + 0.25 * sin(t0 * 0.9 + k),
                          0.5 + 0.9 * terraRand(k, 52.0) + 0.2 * sin(t0 * 1.3 + 2.0 * k), z);
            float blink = 0.5 + 0.5 * sin(TERRA_TAU * (0.5 * gSong.beats + terraRand(k, 53.0)));
            col += vec3(0.85, 1.0, 0.35) * terraDot(ro, rd, c, 0.035, maxT) * blink * night;
        }
    }

    col *= 0.84 + 0.18 * swell;
    col *= 0.78 + 0.22 * (1.0 - smoothstep(0.3, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
