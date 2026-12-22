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

// Terrain Night: gliding over dark rolling hills under an aurora. The hills
// are lib_terra's softest field (fbm, eased toward rounded crowns), almost
// black, lit only from above by the aurora's green and a little starlight, so
// their crests read as soft edges against the sky. The aurora is a curtain
// of three sheets hung across the sky ahead, each standing on its own wavy
// line far out over the land - bright and green at its hem, fading through
// violet as it rises - and striated by fine vertical rays that drift along
// it. It is a sky object: it is placed
// relative to the eye, as something far away is, so the flight never passes
// under it.
//
// ---- audio ------------------------------------------------------------------
//
// Highs (sndLevel(SND_MID_HIGH_ATT) and y, with SND_TREBLE_PRESENCE) LIGHT THE AURORA: its glow
// follows the upper bands, so bright treble passages set the curtain blazing
// and a quiet one leaves a faint ghost. That is a band level, continuous, not
// a hit, and it lights the sky band only. Mids (SND_MID_PRESENCE) ripple the
// curtain's folds faster. Brightness otherwise follows (0.5 * (SND_BASS_PRESENCE + SND_MID_PRESENCE)) only.
//
// THE WORLD. Pine woods stand in ranks across the hills and pass with the
// flight, their tops leaning with the stereo pan. Villages lie in the folds,
// their windows lit by pitch class (chroma). The aurora stands taller where the
// spectrum is strong, band by band across the sky, and turns toward the key's
// hue. Fireflies pulse on the beat; shooting stars cross on onsets; a low
// crescent moon drifts up over the song, and the drop fills the sky.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the curtain's drift. Complexity (uMorph) fades in an
// octave of hill. Chaos (uWarp, uTurbulence, uTwist) bends the hills
// (terraChaos). Energy (uIntensity) scales how far the highs light the
// aurora. Colour is terraPal() in the aurora and the night sky. Space is the rig.

#define NT_MAX_STEPS 100
#define NT_FAR 40.0
#define NT_EYE 2.0
#define NT_AMP 1.2
#define NT_SHEETS 3

float gOct;

float terraMap(vec2 xz) {
    float f = terraFbm(terraChaos(terraWrap(xz)), gOct);
    return NT_AMP * f * f * (3.0 - 2.0 * f);
}

//#include lib_terra_field

/**
 * The aurora seen along rd (eye-relative): NT_SHEETS curtains, each a vertical
 * sheet standing on a wavy line z = Z(x) ahead. The ray meets a sheet where
 * its own z equals Z at its own x; two fixed-point steps find that well enough
 * for a soft curtain. The height of the meeting point picks the colour (green
 * hem, violet top) and the fade, so the curtain is continuous in elevation.
 */
vec3 aurora(vec3 rd, float t, float glow, float fold) {
    if (rd.y < 0.02 || rd.z < 0.05) return vec3(0.0);
    vec2 slope = rd.xy / rd.z;
    vec3 acc = vec3(0.0);
    for (int i = 0; i < NT_SHEETS; i++) {
        float k = float(i);
        float z = 16.0 + 9.0 * k;
        float x = 0.0;
        for (int j = 0; j < 2; j++) {
            x = slope.x * z;
            z = 16.0 + 9.0 * k + 4.0 * sin(x * 0.08 + t * 0.07 + 2.0 * k) + 3.0 * terraNoise(vec2(x * 0.1 + t * fold, 4.0 + 7.0 * k));
        }
        float v = slope.y * z - 4.5;
        float prof = smoothstep(-0.6, 0.4, v) * exp(-max(v, 0.0) / 3.0);
        float rays = 0.5 + 0.5 * sin(x * 1.3 + 3.0 * terraNoise(vec2(x * 0.4 - t * 0.2, 11.0 + k)));
        vec3 c = mix(mix(vec3(0.15, 1.0, 0.45), terraPal(0.38), 0.3), mix(vec3(0.6, 0.2, 0.9), terraPal(0.8), 0.3), smoothstep(0.0, 5.0, v));
        // Each stretch of curtain answers one band of the spectrum.
        float band = sndSpectrum(0.08 + 0.7 * abs(fract(x * 0.035 + 0.3 * k) * 2.0 - 1.0));
        c = mix(c, terraPal(SND_KEY_HUE), 0.25 * clamp(v * 0.3, 0.0, 1.0));
        acc += c * prof * exp(max(v, 0.0) * min(band, 1.0) * 0.18) * (0.6 + 0.8 * band) * (0.35 + 0.65 * rays) * (1.0 - 0.25 * k);
    }
    return acc * glow * 0.45 * smoothstep(0.02, 0.1, rd.y);
}

/**
 * Ranks of pines: vertical planes every 2.5 units along the way, a tree to a
 * cell of each. The nearest rank that the ray meets inside a tree wins.
 */
float pines(vec3 ro, vec3 rd, float maxT, out float high) {
    high = 0.0;
    if (rd.z < 0.2) return -1.0;
    float first = floor(ro.z / 2.5) + 1.0;
    for (int i = 0; i < 6; i++) {
        float row = first + float(i);
        float t = (2.5 * row - ro.z) / rd.z;
        if (t > maxT + 0.3) break;
        vec3 p = ro + rd * t;
        if (p.y > NT_AMP + 1.0) continue;
        float cell = floor(p.x / 0.55);
        float id = cell + 37.0 * mod(row, 64.0);
        // Woods, not a picket fence: whole stands are bare.
        if (terraHash(vec2(floor(cell / 4.0), mod(row, 64.0))) > 0.55 || terraRand(id, 1.0) > 0.85) continue;
        float cx = (cell + 0.3 + 0.4 * terraRand(id, 2.0)) * 0.55;
        float tall = 0.35 + 0.45 * terraRand(id, 3.0);
        // Cull before the height read: outside the widest the tree could be, or above any treetop.
        if (abs(p.x - cx) > 0.2 + 0.06 + 0.2 * abs(SND_STEREO_PAN) || p.y > NT_AMP * gTerraRelief + tall || p.y < -0.05) continue;
        float base = terraField(vec2(cx, 2.5 * row)) - 0.05;
        float u = (p.y - base) / tall;
        if (u < 0.0 || u > 1.0) continue;
        float lean = (0.06 * sin(terraTime() * 1.1 + id) + 0.2 * SND_STEREO_PAN) * u * u;
        float wide = 0.2 * (1.0 - u) * (0.65 + 0.35 * fract(u * 4.0));
        if (abs(p.x - cx - lean) < wide) {
            high = u;
            return t;
        }
    }
    return -1.0;
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t0 = terraTime();
    float swell = clamp((0.5 * (SND_BASS_PRESENCE + SND_MID_PRESENCE)), 0.0, 1.5);
    float energy = terraEnergy();
    float highs = clamp(0.35 * (sndLevel(SND_MID_HIGH_ATT) + sndSpectrum(0.80)) + 0.3 * SND_TREBLE_PRESENCE, 0.0, 1.2);
    float glow = (0.25 + 1.6 * highs * energy) * 1.4;
    float fold = 0.08 + 0.12 * clamp(SND_MID_PRESENCE, 0.0, 1.0);
    gOct = terraOctaves(3.0);

    vec3 ro;
    vec3 rd;
    terraFly(uv, NT_EYE, 0.12, ro, rd);

    vec3 zenith = mix(vec3(0.005, 0.01, 0.03), terraPal(0.65) * 0.02, 0.4);
    vec3 horizon = mix(vec3(0.02, 0.04, 0.07), terraPal(0.55) * 0.05, 0.4);
    vec3 col = mix(horizon, zenith, pow(clamp(rd.y, 0.0, 1.0), 0.5));
    col += vec3(0.85, 0.9, 1.0) * terraStars(rd, 0.006) * smoothstep(0.0, 0.25, rd.y);
    col += aurora(rd, t0, glow * gTerraEmit * (1.0 + 0.6 * gSong.drop), fold);
    // A crescent moon, climbing with the song.
    vec4 moon = terraBody(rd, normalize(vec3(-0.45, 0.08 + 0.22 * gSong.evolve, 1.0)), 0.045, normalize(vec3(0.95, 0.2, 0.25)), vec3(1.0, 0.95, 0.82), vec3(0.8, 0.76, 0.7));
    col = mix(col, moon.rgb + col * 0.6, moon.a);
    // Shooting stars: one a phrase, and one on a strong onset.
    col += vec3(0.95, 0.97, 1.0) * (terraShootingStar(rd, SND_PHRASE_INDEX, SND_PHRASE_PHASE * 14.0) * 1.2
                                     + terraShootingStar(rd, SND_ONSET_COUNT, 1.0 - SND_ONSET_ENV));
    // The aurora's light on the land: its colour, straight down.
    vec3 skyLight = mix(vec3(0.15, 1.0, 0.45), terraPal(0.38), 0.3) * glow * 0.12 + vec3(0.02, 0.03, 0.05);

    float hitT = -1.0;
    vec2 span = terraSlab(ro, rd, NT_AMP, NT_FAR);
    if (span.x >= 0.0) {
        float t = span.x;
        float tPrev = t;
        float dyPrev = 1.0;
        for (int i = 0; i < NT_MAX_STEPS; i++) {
            if (float(i) >= uSteps) break;
            if (t > span.y) break;
            vec3 p = ro + rd * t;
            float dy = p.y - terraField(p.xz);
            if (dy < terraEps(t)) {
                hitT = terraRefine(tPrev, dyPrev, t, dy);
                break;
            }
            tPrev = t;
            dyPrev = dy;
            t += terraStep(dy, t, 0.55);
        }
        // Out of budget short of the far end: a grazing ray creeping along a
        // slope. Shade the ground where it got to rather than show sky through it.
        if (hitT < 0.0 && t <= span.y) hitT = t;
    }

    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n = terraNormal(p.xz, 0.004 * hitT + 0.01);
        float top = max(n.y, 0.0);
        float rim = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.0);
        vec3 ground = vec3(0.10, 0.11, 0.11);
        col = ground * skyLight * (0.4 + 2.2 * top * top) * 6.0;
        col += ground * vec3(0.25, 0.3, 0.45) * max(dot(n, normalize(vec3(0.6, 0.5, -0.3))), 0.0);
        col += skyLight * rim * 0.25;
        // Villages: clusters of window lights in the low ground, each a pitch class.
        vec2 wq = terraWrap(p.xz);
        vec2 town = floor(wq / 4.0);
        if (terraHash(town + vec2(3.0, 8.0)) > 0.35 && p.y < 0.8) {
            vec2 cell = floor(wq * 5.0);
            float h = terraHash(cell + vec2(19.0, 5.0));
            float near = 1.0 - smoothstep(0.5, 1.6, length(wq - 4.0 * town - 2.0));
            if (h > 0.8) {
                float note = mod(floor(h * 997.0), 12.0);
                float dotm = 1.0 - smoothstep(0.2, 0.48, length(fract(wq * 5.0) - 0.5));
                col += mix(vec3(1.0, 0.72, 0.32), terraPal(note / 12.0), 0.25) * dotm * near * (0.8 + 1.2 * sndChroma(note));
            }
        }
        col = mix(col, horizon, 1.0 - exp(-hitT * 0.05 / gTerraReach));
    }

    float maxT = hitT > 0.0 ? hitT : NT_FAR;
    float high;
    float tp = pines(ro, rd, min(maxT, 20.0), high);
    if (tp > 0.0) {
        vec3 needle = vec3(0.004, 0.012, 0.012) + skyLight * 0.12 * high * high;
        col = mix(needle, horizon, 1.0 - exp(-tp * 0.05 / gTerraReach));
        maxT = tp;
    }
    for (int i = 0; i < 9; i++) {
        float k = float(i);
        float z = ro.z + mod(k * 0.83 + 3.0 * terraRand(k, 50.0) - ro.z, 10.0) + 1.0;
        vec3 c = vec3(ro.x + 7.0 * (terraRand(k, 51.0) - 0.5) + 0.35 * sin(t0 * 0.7 + k * 3.0), 0.8 + 1.0 * terraRand(k, 52.0) + 0.2 * sin(t0 * 1.1 + k), z);
        float blink = max(0.0, sin(TERRA_TAU * (0.25 * gSong.beats + terraRand(k, 53.0))));
        col += vec3(0.8, 1.0, 0.3) * terraDot(ro, rd, c, 0.028, maxT) * blink * blink;
    }

    col *= 0.85 + 0.17 * swell;
    col *= 0.8 + 0.2 * (1.0 - smoothstep(0.3, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
