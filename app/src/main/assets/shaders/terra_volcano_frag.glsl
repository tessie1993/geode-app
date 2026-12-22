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

// Terrain Volcano: one volcano at night, framed whole on the shared rig
// (camAround, spin 0) from out on the plain, its cone standing against
// the sky. The cone is an
// exponential profile (concave flanks, as ash cones settle) with a bowl
// smooth-minned into its summit, ridged gullies running down its flanks and a
// rough lava plain around its foot. Glowing veins run down the slopes: the
// mid-contour of a noise read in a frame stretched along the downhill
// direction, so the lines run radially from the crater the way flows do. The
// crater glows from below; that glow lights the cone's upper flanks, and a
// faint red ash haze sits low over the plain under a starry sky.
//
// The cone stays near the origin, so this style ignores lib_terra's z tile.
// The radial direction is xz / r: no atan, so no seam.
//
// ---- audio ------------------------------------------------------------------
//
// Kicks (SND_KICK_ENV) PULSE THE LAVA: each kick swells the veins (wider and
// hotter, easing back) - light on the veins and in the crater only, never the
// frame. Bass (SND_BASS_PRESENCE) keeps the crater's glow breathing between kicks.
// The key (uKeyHue, gated by uKeyStrength) drifts the lava's hue a little.
// Brightness follows SND_ENERGY_TREND only.
//
// THE WORLD. The mountain is erupting: lava bombs leave the crater on every
// half beat and fall back on ballistic arcs, thrown higher by the kick and
// much higher in the drop. An ash column boils upward and leans with the stereo
// pan, lit orange from below, and volcanic lightning forks inside it on the
// snare. Three side vents spit fountains on their own beats. The kick sends a
// ring of heat down the flanks. The flows creep farther out across the plain
// as the song goes on, and embers drift over everything as a build winds up.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the lava's crawl. Complexity (uMorph) fades in an
// octave of gully. Chaos (uWarp, uTurbulence, uTwist) bends the flanks and
// the veins (terraChaos). Energy (uIntensity) scales the kick's pulse. Colour
// is terraPal() in the lava, rock and sky. Space is the rig (camAround), its
// radius the k5 SPACE reach; the other knobs as lib_terra.

#define VC_MAX_STEPS 112
#define VC_FAR 26.0
#define VC_CAM_R 11.0
#define VC_LIFT 0.5
/** Bound on the cone's height, rim and gullies included (terraSlab). */
#define VC_PEAK 2.3

float gOct;
/** How far out the flows have crept. */
float gReachLava = 2.8;

float terraMap(vec2 xz) {
    vec2 w = terraChaos(xz);
    float r = length(w);
    float cone = 3.6 * exp(-0.8 * r) - 0.4;
    float bowl = 1.6 + 1.2 * r * r;
    float h = -log(exp(-cone * 8.0) + exp(-bowl * 8.0)) / 8.0;
    float g = terraRidged(w * 1.5, gOct);
    return h + 0.32 * (g - 0.4) * smoothstep(0.4, 1.4, r);
}

//#include lib_terra_field

/** The lava veins at xz: 1 on a vein, 0 off it. */
float vein(vec2 xz, float width, float t) {
    vec2 w = terraChaos(xz);
    float r = max(length(w), 1e-3);
    vec2 dir = w / r;
    float n = terraNoise(dir * 7.0 + vec2(0.0, r * 0.7 - t * 0.05));
    return (1.0 - smoothstep(0.0, width, abs(n - 0.5))) * smoothstep(0.45, 0.75, r) * (1.0 - smoothstep(gReachLava * 0.57, gReachLava, r));
}

/** Lava bombs: one per half beat, each in flight for up to 2.5 beats, with a short burning trail. */
vec3 bombs(vec3 ro, vec3 rd, float maxT, float power) {
    vec3 acc = vec3(0.0);
    float clock = gSong.beats * 2.0;
    float ev = floor(clock);
    for (int i = 0; i < 12; i++) {
        float n = ev - float(i);
        float age = (clock - n) * 0.22;
        float a = TERRA_TAU * terraRand(n, 1.0);
        float out2 = 0.6 + 1.4 * terraRand(n, 2.0);
        float v = (2.6 + 1.8 * terraRand(n, 3.0)) * power;
        vec3 c = vec3(cos(a) * out2 * age, 1.7 + terraArc(age, v, 4.0), sin(a) * out2 * age);
        if (c.y < 0.2) continue;
        vec3 tail = c - 0.14 * vec3(cos(a) * out2, v - 4.0 * age, sin(a) * out2);
        float cool = exp(-age * 1.1);
        acc += mix(vec3(0.8, 0.12, 0.02), vec3(1.0, 0.72, 0.3), cool) * terraStreak(ro, rd, tail, c, 0.085, maxT) * (0.6 + 1.6 * cool);
    }
    return acc;
}

/** The ash column: puffs rising from the crater, swelling and leaning downwind. */
void ash(vec3 ro, vec3 rd, float maxT, float t0, vec3 lava, inout vec3 col) {
    float lean = 0.45 + 0.9 * SND_STEREO_PAN;
    for (int i = 0; i < 9; i++) {
        float age = fract(t0 * 0.07 + float(i) / 9.0);
        float n = floor(t0 * 0.07 + float(i) / 9.0) * 9.0 + float(i);
        vec3 c = vec3(lean * age * age * 4.0 + 0.3 * (terraRand(n, 4.0) - 0.5), 2.0 + 3.6 * age, 0.3 * (terraRand(n, 5.0) - 0.5));
        vec3 v = c - ro;
        float t = dot(v, rd);
        if (t <= 0.0 || t > maxT + 0.5) continue;
        float rad = 0.3 + 1.1 * age;
        float d = length(v - rd * t) / rad;
        if (d > 1.4) continue;
        vec3 q = (rd * t - v) / rad;
        float billow = terraNoise(q.xy * 3.0 + vec2(n * 7.0, -t0 * 0.5));
        float body = (1.0 - smoothstep(0.5, 1.15, d + 0.6 * (billow - 0.5))) * smoothstep(0.0, 0.12, age) * (1.0 - age);
        vec3 smoke = vec3(0.13, 0.10, 0.12) + vec3(0.15, 0.14, 0.18) * billow * max(q.y - q.x, 0.0) + lava * (1.0 - age) * (1.0 - age) * max(0.6 - q.y, 0.0) * 0.7;
        col = mix(col, smoke, body * 0.9);
    }
}

/** Volcanic lightning: a forked path inside the column, one per snare event. */
float bolt(vec3 ro, vec3 rd, float maxT, float ev) {
    float lean = 0.45 + 0.9 * SND_STEREO_PAN;
    vec3 a = vec3(lean * 0.3, 2.3, 0.0);
    float acc = 0.0;
    for (int i = 0; i < 5; i++) {
        float k = float(i + 1) / 5.0;
        vec3 b = vec3(lean * (0.3 + 2.4 * k * k), 2.3 + 2.4 * k, 0.0) + vec3(terraRand(ev, 6.0 + float(i)) - 0.5, 0.0, terraRand(ev, 20.0 + float(i)) - 0.5) * 0.9;
        acc = max(acc, terraStreak(ro, rd, a, b, 0.022, maxT + 0.6) + terraStreak(ro, rd, b, a, 0.022, maxT + 0.6));
        a = b;
    }
    return min(acc, 1.0);
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t0 = terraTime();
    float swell = clamp(SND_ENERGY_TREND * uSoundDrive, 0.0, 1.5);
    float energy = terraEnergy();
    float kick = clamp(SND_KICK_ENV * uSoundDrive * energy, 0.0, 1.0);
    float bass = clamp(SND_BASS_PRESENCE * uSoundDrive, 0.0, 1.2);
    gOct = terraOctaves(3.0);
    float hue = 0.02 + 0.08 * uKeyStrength * sin(TERRA_TAU * uKeyHue);

    vec3 ro;
    vec3 rd;
    camAround(uv + vec2(0.0, 0.08), terraAt(gTerraIn.reach, VC_CAM_R, 0.2), 0.0, ro, rd);
    ro.y += VC_LIFT;

    vec3 moon = normalize(vec3(-0.6, 0.5, -0.4));
    vec3 lava = mix(vec3(1.0, 0.32, 0.06), terraPal(hue), 0.3);
    gReachLava = 2.4 + 1.6 * gSong.evolve + 1.0 * gSong.drop;
    float snare = clamp(SND_SNARE_ENV * energy, 0.0, 1.0);
    vec3 zenith = vec3(0.01, 0.01, 0.03);
    vec3 horizon = mix(vec3(0.20, 0.05, 0.04), terraPal(hue + 0.9) * 0.15, 0.3);

    float hitT = -1.0;
    float used = 0.0;
    vec2 span = terraSlab(ro, rd, VC_PEAK, VC_FAR);
    if (span.x >= 0.0) {
        float t = span.x;
        float tPrev = t;
        float dyPrev = 1.0;
        for (int i = 0; i < VC_MAX_STEPS; i++) {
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
            t += terraStep(dy, t, 0.4);
        }
        // Out of budget short of the far end: a grazing ray creeping along a
        // slope. Shade the ground where it got to rather than show sky through it.
        if (hitT < 0.0 && t <= span.y) hitT = t;
    }

    vec3 col = mix(horizon, zenith, pow(clamp(rd.y + 0.05, 0.0, 1.0), 0.4));
    col += vec3(0.8, 0.85, 1.0) * terraStars(rd, 0.004) * smoothstep(0.05, 0.3, rd.y);
    // The crater's glow on the haze above it.
    vec3 toTop = normalize(vec3(0.0, 1.9, 0.0) - ro);
    col += lava * pow(max(dot(rd, toTop), 0.0), 60.0) * (0.25 + 0.15 * bass);

    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n = terraNormal(p.xz, 0.003 * hitT + 0.008);
        float r = length(p.xz);
        float dif = max(dot(n, moon), 0.0);
        vec3 rock = mix(vec3(0.07, 0.06, 0.07), terraPal(hue + 0.7) * 0.06, 0.4);
        float rim = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 3.0);
        col = rock * (dif * vec3(0.9, 1.0, 1.3) * 1.6 + 0.2) * terraStepAO(used);
        col += horizon * rim * 0.35;
        // Crater light falls on the upper flanks and the bowl.
        float up = smoothstep(0.4, 1.9, p.y);
        col += lava * rock * up * (3.0 + 1.5 * bass) * (0.5 + 0.5 * n.y);
        float inBowl = (1.0 - smoothstep(0.3, 0.6, r)) * (1.0 - smoothstep(1.7, 2.1, p.y));
        col += lava * inBowl * (0.6 + 0.3 * bass + 0.4 * kick);
        float v = vein(p.xz, 0.035 * gTerraWidth + 0.03 * kick, t0);
        float heat = 0.35 + 0.9 * kick + 0.2 * bass;
        col += mix(lava, vec3(1.0, 0.8, 0.4), v * 0.5) * v * heat;
        // The kick's ring of heat running down the flanks.
        col += lava * max(terraShock(r, kick, 4.5, 3.5), 0.0) * 0.45;
        col = mix(col, horizon * 0.6, 1.0 - exp(-hitT * 0.04 / gTerraReach));
    }
    float maxT = hitT > 0.0 ? hitT : 1e4;
    ash(ro, rd, maxT, t0, lava, col);
    if (snare > 0.3) col += vec3(0.75, 0.72, 1.0) * bolt(ro, rd, maxT, SND_SNARE_TOGGLE + 2.0 * SND_PHRASE_INDEX) * (snare - 0.3) * 1.8;
    float power = 0.85 + 0.45 * kick + 0.5 * gSong.drop + 0.2 * gSong.build;
    col += bombs(ro, rd, maxT, power);
    // Three side vents, each spitting on its own beat of the bar.
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        float a = TERRA_TAU * (terraRand(k, 30.0) + k / 3.0);
        vec3 vent = vec3(cos(a) * 3.1, 0.25, sin(a) * 3.1);
        float clock = (gSong.beats + k * 1.33) * 0.25;
        float age = fract(clock) * 4.0;
        col += lava * terraDot(ro, rd, vent, 0.14, maxT + 0.4) * (0.35 + 0.8 * max(1.0 - age, 0.0));
        if (age > 1.2) continue;
        for (int j = 0; j < 5; j++) {
            float b = TERRA_TAU * terraRand(float(j) + 5.0 * floor(clock), 31.0 + k);
            vec3 c = vent + vec3(cos(b) * 0.4 * age, terraArc(age, 2.4 + 0.8 * terraRand(float(j), 34.0), 4.0), sin(b) * 0.4 * age);
            col += mix(lava, vec3(1.0, 0.8, 0.4), 0.4) * terraDot(ro, rd, c, 0.045, maxT + 0.4) * (1.0 - age / 1.2);
        }
    }
    col += lava * terraMotes(uv, t0, vec2(0.05 + 0.1 * SND_STEREO_PAN, 0.09), 0.1 + 0.18 * gSong.build) * (0.25 + 0.5 * gSong.build);
    // Ash haze hugging the plain.
    col += horizon * 0.25 * exp(-max(rd.y + 0.1, 0.0) * 8.0);

    col *= 0.84 + 0.18 * swell;
    col *= 0.78 + 0.22 * (1.0 - smoothstep(0.3, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
