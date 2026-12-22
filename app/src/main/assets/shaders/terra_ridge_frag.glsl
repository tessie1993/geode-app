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

// Terrain Ridge: low flight over ridged mountains at dusk. The family's free
// style and its plain form: one ridged-multifractal field (lib_terra), four
// octaves (three on a low Detail budget), one bounded march, one normal. The
// sun sits low ahead so every crest catches a warm rim and the valleys fall
// into violet shade; snow settles where the slope is gentle and the ground
// high. Haze thickens with distance into a sky that runs from ember at the
// horizon to deep dusk overhead.
//
// ---- audio ------------------------------------------------------------------
//
// Bass (sndLevel(SND_BASS_ATT), steadied with SND_BASS_PRESENCE) LIFTS THE RIDGES: the lift is
// weighted by the height already there, so peaks climb and valleys stay put,
// and the range seems to draw breath on every low note. The lift is clamped,
// and the eye flies above the highest peak it can make. The key (uKeyHue,
// weighted by uKeyStrength) drifts the dusk colours a little. Brightness
// follows SND_LEVEL only.
//
// THE WORLD. Each kick throws a ring of lifted ground running out from a spot
// ahead (SND_KICK_ENV), lit along its crest. A skein of geese crosses the sky,
// wingbeats locked to the beat. Mist lies in the valleys and banks up through
// a build. A moon rises and sets with the song's slow arc while the sun sinks,
// stars come out, and a shooting star marks each new phrase. Snow falls in the
// song's quiet sections.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the palette drift and the Chaos warp's drift.
// Complexity (uMorph) fades in a fifth octave (terraOctaves). Chaos (uWarp,
// uTurbulence, uTwist) bends the ridges sideways (terraChaos). Energy
// (uIntensity) scales the bass lift. Colour is terraPal() in the rock, sky and
// haze. Space is the rig (terraFly over camFly).

#define RG_MAX_STEPS 128
#define RG_FAR 42.0
#define RG_EYE 3.1

float gOct;
float gLift;
/** The kick's ring: its centre on the ground and its envelope. */
vec3 gKick;

float terraMap(vec2 xz) {
    float r = terraRidged(terraChaos(terraWrap(xz)), gOct);
    return 1.5 * r * (1.0 + gLift * r) + 0.34 * terraShock(length(xz - gKick.xy), gKick.z, 12.0, 1.3);
}

//#include lib_terra_field

void main() {
    vec2 uv = view();
    terraSetup();
    // This style's own inputs (lib_terra's shell), mapped once: FLOW lowers or lifts the snow line.
    float snowUp = terraShift(gTerraIn.level, 0.2);
    float swell = clamp(SND_LEVEL, 0.0, 1.5);
    float bass = clamp(0.6 * sndLevel(SND_BASS_ATT) + 0.4 * SND_BASS_PRESENCE, 0.0, 1.2);
    gLift = 0.22 * bass * terraEnergy();
    gOct = terraOctaves(4.0);
    gKick = vec3(0.0, 0.0, clamp(SND_KICK_ENV * terraEnergy(), 0.0, 1.0));
    float hMax = 1.5 * (1.0 + gLift) + 0.34 * gKick.z;

    vec3 ro;
    vec3 rd;
    terraFly(uv, RG_EYE, 0.22, ro, rd);
    gKick.xy = ro.xz + vec2(3.0 * (terraRand(floor(SND_KICK_RANDOM * 97.0), 2.0) - 0.5), 9.0);

    float hue = 0.03 * sin(terraTime() * 0.02) + 0.1 * uKeyStrength * sin(TERRA_TAU * uKeyHue);
    // The sun sinks through the song's slow arc and rises again.
    float late = gSong.evolve;
    vec3 sun = normalize(vec3(0.35, 0.16 - 0.14 * late, 1.0));
    vec3 sunCol = mix(vec3(1.0, 0.55, 0.25), terraPal(hue + 0.05), 0.25);
    vec3 zenith = mix(vec3(0.04, 0.03, 0.13), terraPal(hue + 0.6) * 0.12, 0.3);
    vec3 horizon = mix(vec3(0.85, 0.42, 0.22), terraPal(hue), 0.25);
    zenith *= 1.0 - 0.6 * late;
    horizon = mix(horizon, vec3(0.34, 0.16, 0.34), 0.55 * late);

    float hitT = -1.0;
    float used = 0.0;
    vec2 span = terraSlab(ro, rd, hMax, RG_FAR);
    if (span.x >= 0.0) {
        float t = span.x;
        float tPrev = t;
        float dyPrev = 1.0;
        for (int i = 0; i < RG_MAX_STEPS; i++) {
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
            t += terraStep(dy, t, 0.45);
        }
        // Out of budget short of the far end: a grazing ray creeping along a
        // slope. Shade the ground where it got to rather than show sky through it.
        if (hitT < 0.0 && t <= span.y) hitT = t;
    }

    vec3 col = terraSky(rd, sun, zenith, horizon, sunCol);
    float maxT = hitT > 0.0 ? hitT : 1e4;
    if (hitT < 0.0) {
        col += vec3(0.85, 0.9, 1.0) * terraStars(rd, 0.006) * late * smoothstep(0.08, 0.35, rd.y);
        vec3 moonDir = normalize(vec3(-0.45, 0.02 + 0.34 * late, 1.0));
        vec4 moon = terraBody(rd, moonDir, 0.085, normalize(vec3(0.7, 0.3, -0.5)), vec3(0.95, 0.86, 0.78), vec3(0.55, 0.45, 0.5));
        col = mix(col, moon.rgb, moon.a * smoothstep(0.02, 0.12, rd.y));
        float phraseAge = SND_PHRASE_PHASE * 16.0;
        col += vec3(1.0, 0.95, 0.85) * terraShootingStar(rd, SND_PHRASE_INDEX, phraseAge) * 1.4;
    }
    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n = terraNormal(p.xz, 0.004 * hitT + 0.01);
        float h = p.y / hMax;
        float dif = max(dot(n, sun), 0.0);
        float sky = 0.5 + 0.5 * n.y;
        float rim = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 4.0) * max(dot(rd, sun), 0.0);
        vec3 rock = mix(vec3(0.16, 0.13, 0.15), terraPal(hue + 0.55 + 0.25 * h) * 0.25, 0.35);
        float snow = smoothstep(0.55, 0.8, h + snowUp + 0.25 * (n.y - 0.7)) * smoothstep(0.55, 0.8, n.y);
        vec3 base = mix(rock, vec3(0.85, 0.82, 0.9), snow);
        col = base * dif * sunCol * 1.3;
        col += base * sky * zenith * 1.6;
        col += sunCol * rim * 0.35;
        col *= terraStepAO(used);
        // The ring's crest catches the light as it runs.
        float ring = terraShock(length(p.xz - gKick.xy), gKick.z, 12.0, 1.3);
        col += mix(sunCol, terraPal(hue + 0.3), 0.4) * max(ring, 0.0) * 1.3;
        col = terraFog(col, rd, hitT, 0.06, horizon * 0.8, sun, sunCol);
    }

    // Valley mist: banks up through a build and swells across each bar.
    float mist = terraDeck(ro, rd, 0.62 + 0.25 * gSong.build + 0.08 * sin(TERRA_TAU * SND_BAR_PHASE), vec2(terraTime() * 0.05, terraTime() * 0.02), 0.5 + 0.25 * gSong.build, maxT + 0.4);
    col = mix(col, horizon * 0.9 + vec3(0.06, 0.04, 0.08), 0.55 * mist);

    // The geese: nearer than every ridge, so drawn over sky and land alike.
    if (rd.z > 0.2) {
        float cross = fract(terraTime() * 0.017 + uSpawnSeed + 0.35);
        vec2 lead = vec2(-1.0 + 2.0 * cross, 0.17 + 0.07 * sin(terraTime() * 0.23));
        float geese = terraFlock(rd.xy / rd.z, lead, 0.03, TERRA_TAU * gSong.beats, 9);
        col = mix(col, vec3(0.07, 0.03, 0.06), geese * 0.9);
    }
    // Snow in the quiet sections.
    col += vec3(0.8, 0.8, 0.95) * terraMotes(uv, terraTime(), vec2(0.04 + 0.08 * SND_STEREO_PAN, -0.16), 0.35) * gSong.calm * 0.55;

    col *= 0.82 + 0.2 * swell;
    col *= 0.78 + 0.22 * (1.0 - smoothstep(0.3, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
