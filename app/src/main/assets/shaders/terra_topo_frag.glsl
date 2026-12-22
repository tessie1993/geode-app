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

// Terrain Topo: the family's mountains as a survey relief model, flown over.
// The same ridged field as Terrain Ridge, now marched in 3D and seen from high
// and steep, the way you lean over a raised-relief map: the ground is painted
// with the chart's hypsometric tints (green lowland, tan uplands, brown
// heights, pale summits), the contour lines are draped over the real slopes
// with every fifth one an index contour drawn heavier, the valleys below the
// lowest level fill with flat lakes ringed by a blue shoreline, and a faint
// graticule is ruled across land and water alike. The sun stands high in the
// north-west, the cartographer's light, so the hill-shade reads as it did on
// the flat map. With distance the survey fades into blank paper: the fog and
// the sky are the sheet's own colour.
//
// The contours are lines of a value, not of the plane: fwidth() of the level
// sets their width in pixels, so they stay one weight near and far and over
// any slope. Where one pixel would span more than about half a level the lines
// fade out instead of crawling into moire. Every fwidth() here is called at
// the top level of main(), in uniform control flow; only the values it reads
// are set inside the hit branch.
//
// ---- camera -----------------------------------------------------------------
//
// terraFly over camFly: the eye TP_EYE units up, tipped TP_TILT down so the
// land fills most of the frame and the horizon sits near the top. The rig's
// travel is the flight north across the chart. The field tiles in z with
// TERRA_PERIOD (512, which divides the rig's 8192 wrap), so the wrap never
// jumps the land; the graticule is ruled on unwrapped world xz every 8 units,
// and 8 divides 8192, so it does not jump either.
//
// ---- the distance estimate --------------------------------------------------
//
// It is a heightfield march (lib_terra's pattern): the step is the vertical
// clearance above the field (terraMap = max(land, lake level)), scaled by k = 0.45 for
// the ridged field's steepest slopes and divided by the Chaos warp's stretch
// (terraStep). The max() with a flat water plane can only lower the slope, so
// the same k is safe for it. terraSlab skips every ray above the highest peak,
// and that peak is a true bound: 1.5 * relief * (1 + bass lift), all three
// clamped. The eye flies above it for every input (min eye 4.4 - 0.42 against
// a peak of at most 2.23). A step that lands under the surface is pulled back
// by terraRefine. The loop is bounded by TP_MAX_STEPS and the Detail budget.
//
// ---- audio ------------------------------------------------------------------
//
// Beats (SND_KICK_TOGGLE) THICKEN THE ISOLINES: every contour swells on the beat
// and thins back as the envelope falls, so the whole relief pulses its ink in
// time - line weight, not brightness. Bass (SND_BASS_PRESENCE) raises the land
// a little, so contours crowd up the slopes and the lakes shrink on low notes.
// The key (uKeyHue, gated by uKeyStrength) drifts the tints. Brightness
// follows SND_ENERGY_TREND only.
//
// THE WORLD. The map is being surveyed as you watch. A survey plane flies the
// route ahead, its shadow sliding over the relief and a dashed track behind it.
// Marker flags drop onto the sheet at the start of a bar and settle with a
// damped bounce, each a pitch class that sizes its pennant (chroma). A scan
// ring sweeps out from the middle once a bar; each kick sends an inked wave
// running out along the ground. Cloud shadows cross the country, thickening
// through a build, and the light goes round from morning to evening.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the Chaos drift and the tint drift. Complexity
// (uMorph) fades in an octave of ground (terraOctaves). Chaos (uWarp,
// uTurbulence, uTwist) bends the ridges (terraChaos). Energy (uIntensity)
// scales the beat's ink and the bass lift. Colour is terraPal() in the tints, the
// lines and the water. Space is the rig.
//
// ---- knobs (uKnob, read through lib_terra's normalization shell) ----------------
//
// k0 PULSE how much the beat thickens the lines. k1 TEXTURE the contour
// interval (7 to 13 levels over the range). k2 FLOW the lake level. k3 TONE
// shifts the tints' hue (terraPal). k4 BUILD exaggerates the relief (0.85 to
// 1.15: lib_terra's relief, on the field). k5 SPACE thickens the paper haze and
// the graticule.

#define TP_MAX_STEPS 128
#define TP_FAR 38.0
#define TP_EYE 4.4
#define TP_TILT 0.42
#define TP_LEVELS 10.0
#define TP_LAKE 0.16

float gOct;
float gK;
/** The lake's level in the map's units (before lib_terra's relief). */
float gLake;

/** The land: the ridged field, scaled by the bass lift (the relief is the field's). */
float land(vec2 xz) {
    return 1.5 * gK * terraRidged(terraChaos(terraWrap(xz)), gOct);
}

/** What the ray meets: the land, or the lake's flat water where the land dips under it. */
float terraMap(vec2 xz) {
    return max(land(xz), gLake);
}

//#include lib_terra_field

/** Where the survey plane is: weaving ahead of the eye, over every peak. */
vec3 planeAt(vec3 ro, float t) {
    return vec3(ro.x + 2.4 * sin(t * 0.31), 3.0 + 0.2 * sin(t * 0.8), ro.z + 6.0 + 1.2 * cos(t * 0.23));
}

void main() {
    vec2 uv = view();
    terraSetup();
    // This style's own inputs (lib_terra's shell), mapped once: PULSE the beat's ink, TEXTURE the
    // contour interval, FLOW the lake, SPACE the haze and the graticule.
    float inkGain = 1.4 + terraShift(gTerraIn.emit, 1.6);
    float levels = TP_LEVELS + terraShift(gTerraIn.width, 6.0);
    float lakeAt = TP_LAKE + terraShift(gTerraIn.level, 0.06);
    float gridInk = 0.3 + terraShift(gTerraIn.reach, 0.3);
    float haze = 0.045 * terraAt(gTerraIn.reach, 1.0, 0.4);

    float swell = clamp(SND_ENERGY_TREND * uSoundDrive, 0.0, 1.5);
    float energy = terraEnergy();
    float beat = clamp(SND_KICK_TOGGLE * energy, 0.0, 1.0);
    float lift = 0.12 * clamp(SND_BASS_PRESENCE * uSoundDrive, 0.0, 1.2) * energy;
    gOct = terraOctaves(3.0);
    gK = 1.0 + lift;
    // The drawn range and lake carry lib_terra's relief, as the field does.
    float range = 1.5 * gTerraRelief;
    // The lake is set against the unlifted range, so the bass lift drains it.
    gLake = lakeAt * 1.5;
    float lake = gLake * gTerraRelief;
    float hMax = 1.5 * gK;
    float hue = 0.03 * sin(terraTime() * 0.02) + 0.1 * uKeyStrength * sin(TERRA_TAU * uKeyHue);

    vec3 ro;
    vec3 rd;
    terraFly(uv, TP_EYE, TP_TILT, ro, rd);

    // The cartographer's light, high in the north-west; the sky is the sheet.
    float t0 = terraTime();
    float kick = clamp(SND_KICK_ENV * energy, 0.0, 1.0);
    vec3 sun = normalize(vec3(-0.6 + 1.0 * gSong.evolve, 0.7 - 0.25 * gSong.evolve, 0.4));
    vec3 sunCol = mix(vec3(1.0, 0.96, 0.88), terraPal(hue + 0.1), 0.12);
    vec3 paper = mix(vec3(0.88, 0.86, 0.80), terraPal(hue + 0.3), 0.08);
    vec3 zenith = mix(vec3(0.52, 0.64, 0.80), terraPal(hue + 0.6) * 0.8, 0.15);

    float hitT = -1.0;
    float used = 0.0;
    vec2 span = terraSlab(ro, rd, hMax, TP_FAR);
    if (span.x >= 0.0) {
        float t = span.x;
        float tPrev = t;
        float dyPrev = 1.0;
        for (int i = 0; i < TP_MAX_STEPS; i++) {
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

    float tt = hitT > 0.0 ? hitT : TP_FAR;
    vec3 p = ro + rd * tt;
    float th = lake;
    vec3 n = vec3(0.0, 1.0, 0.0);
    if (hitT > 0.0) {
        th = gTerraRelief * land(p.xz);
        if (th > lake) n = terraNormal(p.xz, 0.003 * hitT + 0.01);
    }

    // Derivatives first, in uniform control flow: the contour level, the
    // shoreline and the graticule all measure themselves in pixels.
    float hn = th / range;
    float v = hn * levels;
    float fw = max(fwidth(v), 1e-4);
    float fwShore = max(fwidth(th), 1e-4);
    vec2 fwGrid = max(fwidth(p.xz), vec2(1e-4));

    vec3 col = terraSky(rd, sun, zenith, paper, sunCol * 0.5);
    if (hitT > 0.0) {
        float wet = th > lake ? 0.0 : 1.0;

        // Hypsometric tints, each pulled a little toward the palette.
        vec3 tint = mix(vec3(0.42, 0.58, 0.38), vec3(0.80, 0.72, 0.52), smoothstep(0.25, 0.55, hn));
        tint = mix(tint, vec3(0.62, 0.46, 0.34), smoothstep(0.55, 0.78, hn));
        tint = mix(tint, vec3(0.94, 0.93, 0.90), smoothstep(0.8, 0.95, hn));
        tint = mix(tint, terraPal(hue + 0.6 * hn), 0.22);
        float dif = max(dot(n, sun), 0.0);
        float sky = 0.5 + 0.5 * n.y;
        vec3 ground3 = tint * (0.3 + 0.9 * dif) * sunCol + tint * sky * zenith * 0.3;
        ground3 *= terraStepAO(used);
        // Cloud shadows drifting over the sheet.
        float shade = terraNoise(terraWrap(p.xz) * TERRA_FREQ * 0.75 + vec2(t0 * 0.09, t0 * 0.03));
        ground3 *= 1.0 - (0.35 + 0.15 * gSong.build) * smoothstep(0.55 - 0.15 * gSong.build, 0.75, shade);

        // The lakes: flat water, the sheet's sky in it at grazing angles, a glint.
        vec3 water = mix(vec3(0.42, 0.62, 0.78), terraPal(hue + 0.6) * 0.7, 0.2);
        vec3 rr = reflect(rd, vec3(0.0, 1.0, 0.0));
        float fres = 0.08 + 0.6 * pow(max(1.0 - max(-rd.y, 0.0), 0.0), 5.0);
        water = mix(water * 0.9, terraSky(rr, sun, zenith, paper, sunCol * 0.5), fres);
        water += sunCol * 0.6 * pow(max(dot(rr, sun), 0.0), 80.0);
        col = mix(ground3, water, wet);

        // Contours: distance to the nearest level, in pixels of that level,
        // faded where the levels crowd under one pixel.
        float dl = abs(fract(v - 0.5) - 0.5) / fw;
        float di = abs(fract(v / 5.0 - 0.5) - 0.5) * 5.0 / fw;
        float wid = 0.6 + inkGain * beat;
        float line = 1.0 - smoothstep(wid, wid + 1.0, dl);
        float index = 1.0 - smoothstep(wid * 1.9, wid * 1.9 + 1.0, di);
        float crowd = 1.0 - smoothstep(0.3, 0.7, fw);
        vec3 ink = mix(vec3(0.36, 0.22, 0.12), terraPal(hue + 0.05) * 0.3, 0.25);
        col = mix(col, ink, max(line * 0.55, index * 0.85) * crowd * (1.0 - wet));
        float shore = 1.0 - smoothstep(0.8, 1.8, abs(th - lake) / fwShore);
        col = mix(col, vec3(0.16, 0.36, 0.58), shore * 0.8 * (1.0 - smoothstep(0.3, 0.8, fwShore / range * levels)));

        // The graticule: a grid every 8 world units, faded where it would alias.
        vec2 g = abs(fract(p.xz / 8.0 - 0.5) - 0.5) * 8.0 / fwGrid;
        float gFade = 1.0 - smoothstep(0.6, 1.6, max(fwGrid.x, fwGrid.y));
        col = mix(col, vec3(0.2, 0.3, 0.45), (1.0 - smoothstep(0.4, 1.2, min(g.x, g.y))) * gridInk * gFade);

        // The scan ring, one a bar, and the kick's inked wave.
        vec2 mid = vec2(ro.x, ro.z + 8.0);
        float away = length(p.xz - mid);
        float scan = (away - 14.0 * SND_BAR_PHASE) * 3.0;
        col += mix(vec3(0.3, 0.9, 0.85), terraPal(hue + 0.5), 0.3) * (scan < 0.0 ? exp(-scan * scan * 0.08) : exp(-scan * scan)) * 0.3 * (1.0 - SND_BAR_PHASE);
        float wave = terraShock(away, kick, 10.0, 2.2);
        col = mix(col, ink * 0.5, clamp(wave, 0.0, 1.0) * 0.7);
        // The plane's shadow.
        vec2 sq = p.xz - planeAt(ro, t0).xz - vec2(0.8, -0.3);
        float sh = min(max(abs(sq.x) - 0.5, abs(sq.y) - 0.07), max(abs(sq.x) - 0.08, abs(sq.y + 0.08) - 0.34));
        col *= 1.0 - 0.45 * (1.0 - smoothstep(0.0, 0.05, sh));

        // The survey fades into blank paper with distance.
        col = terraFog(col, rd, hitT, haze, paper, sun, sunCol * 0.4);
    }

    float maxT = hitT > 0.0 ? hitT : 1e4;
    // Flags: one set a bar, falling and settling.
    float bar = floor(SND_BAR_COUNT);
    for (int i = 0; i < 5; i++) {
        float k = float(i);
        float n = bar * 5.0 + k;
        vec2 at = vec2(ro.x + 9.0 * (terraRand(n, 1.0) - 0.5), ro.z + 5.0 + 9.0 * terraRand(n, 2.0));
        if (terraSphere(ro, rd, vec3(at.x, 2.4, at.y), 2.8) < 0.0) continue;
        float age = SND_BAR_PHASE * 4.0 - 0.18 * k;
        if (age < 0.0) continue;
        float drop = age < 0.5 ? 2.5 * (1.0 - 4.0 * age * age) : 0.45 * terraBounce(age - 0.5, 8.0, 2.5);
        vec3 foot = vec3(at.x, terraField(at) + drop, at.y);
        vec3 top = foot + vec3(0.0, 0.8, 0.0);
        float note = mod(n * 7.0, 12.0);
        float big = 0.6 + 0.9 * sndChroma(note);
        col = mix(col, vec3(0.16, 0.1, 0.08), min(terraStreak(ro, rd, top, foot, 0.028, maxT + 0.2) * 3.0, 1.0));
        // The pennant: a triangle on the plane facing the eye.
        float tp = (at.y - ro.z) / max(rd.z, 0.2);
        vec3 q = ro + rd * tp - top;
        float u = q.x / (0.55 * big);
        if (tp > 0.0 && tp < maxT + 0.2 && u > 0.0 && u < 1.0 && abs(q.y + 0.15 + 0.06 * sin(u * 7.0 - t0 * 6.0) * u) < 0.18 * big * (1.0 - u)) {
            col = mix(terraPal(note / 12.0), vec3(0.85, 0.15, 0.1), 0.35);
        }
    }
    // The plane, its propeller and its dashed track.
    vec3 pl = planeAt(ro, t0);
    if (terraSphere(ro, rd, pl - vec3(0.0, 0.0, 0.6), 2.0) > 0.0) {
        float body = terraStreak(ro, rd, pl - vec3(0.0, 0.0, 0.4), pl + vec3(0.0, 0.0, 0.25), 0.07, maxT)
                   + terraStreak(ro, rd, pl, pl + vec3(0.55, 0.0, 0.0), 0.04, maxT) * 2.0
                   + terraStreak(ro, rd, pl, pl - vec3(0.55, 0.0, 0.0), 0.04, maxT) * 2.0;
        col = mix(col, mix(vec3(0.75, 0.16, 0.1), terraPal(hue + 0.05), 0.2), smoothstep(0.15, 0.5, body));
    }
    for (int i = 1; i < 8; i++) {
        vec3 back = planeAt(ro, t0 - 0.45 * float(i));
        back.z -= 0.55 * float(i);
        col = mix(col, vec3(0.6, 0.12, 0.1), min(terraDot(ro, rd, back, 0.045, maxT), 1.0) * (1.0 - float(i) / 8.0));
    }

    col *= 0.85 + 0.17 * swell;
    col *= 0.8 + 0.2 * (1.0 - smoothstep(0.4, 2.4, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
