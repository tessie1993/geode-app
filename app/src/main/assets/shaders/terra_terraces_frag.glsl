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

// Terrain Terraces: drifting over hills cut into rice-paddy terraces on a
// misty morning. The hills are lib_terra's soft fbm; the terraces are its
// contours made flat - twenty-two levels, each a level tread with a short steep
// riser at its outer edge (a smoothstep over the last eighth of the step, so
// it is continuous) - which is exactly how paddies follow a hillside. Each
// tread holds a thin sheet of water that mirrors the pale sky, ringed by a
// grassy bund along its lip; some paddies are planted and show green through
// the water instead. The mist is thick, so far hills fade to layered
// silhouettes.
//
// Risers are steep, so the march steps short (k 0.22).
//
// ---- audio ------------------------------------------------------------------
//
// Beats (SND_KICK_ENV) RIPPLE THE PADDIES: on every beat a ring spreads across
// each paddy's water from a point inside it and settles as the envelope falls
// - a ripple in the mirror's normal, never a flash. The mid band
// (SND_MID_PRESENCE) ripens the rice, sliding the planted paddies from young green
// toward gold. Brightness follows SND_INTENSITY only.
//
// THE WORLD. Paper lanterns lift off the paddies, one for each pitch class,
// rising on their own heat and swaying, bright when their note sounds (chroma).
// Tiered pagodas stand along the way, a window on each floor lit floor by floor
// through the bar. Hats bring rain: a scatter of small drops ringing the water.
// A line of white cranes crosses, beating in time. Bands of mist drift through
// the terraces, lifting through a build, and the misty morning deepens to a
// lantern-lit dusk over the song.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the water's shiver and the Chaos drift. Complexity
// (uMorph) fades in an octave of hillside. Chaos (uWarp, uTurbulence, uTwist)
// bends the hills, and the terraces with them (terraChaos). Energy
// (uIntensity) scales the ripples and the ripening. Colour is terraPal() in the
// rice, the mist and the sky. Space is the rig.

#define TR_MAX_STEPS 128
#define TR_FAR 34.0
#define TR_EYE 2.6
#define TR_AMP 1.7
#define TR_LEVELS 22.0

float gOct;

/** The hill before it is cut: 0..1. */
float hill(vec2 xz) {
    return terraFbm(terraChaos(terraWrap(xz)), gOct);
}

float terraMap(vec2 xz) {
    float s = hill(xz) * TR_LEVELS;
    return TR_AMP * (floor(s) + smoothstep(0.86, 1.0, fract(s))) / TR_LEVELS;
}

//#include lib_terra_field

/** A pagoda: stacked storeys and wide eaves, standing on the hill at its spot. */
void pagoda(vec3 ro, vec3 rd, vec3 sun, vec3 haze, float dusk, inout vec3 col, inout float maxT) {
    float first = floor((ro.z + 2.0) / 16.0);
    for (int p = 0; p < 2; p++) {
        float id = first + float(p);
        vec2 at = vec2(ro.x + (mod(id, 2.0) < 0.5 ? -2.6 : 2.8), 16.0 * id + 10.0);
        if (terraSphere(ro, rd, vec3(at.x, 1.8, at.y), 1.9) < 0.0) continue;
        float base = terraField(at);
        float fog = 1.0 - exp(-length(at - ro.xz) * 0.06);
        for (int i = 0; i < 4; i++) {
            float k = float(i);
            float w = 0.42 - 0.07 * k;
            float y = base + 0.5 * k;
            vec3 n;
            float t = terraBox(ro, rd, vec3(at.x, y + 0.2, at.y), vec3(w * 0.65, 0.2, w * 0.65), n);
            if (t > 0.0 && t < maxT) {
                vec3 q = ro + rd * t - vec3(at.x, y + 0.2, at.y);
                vec3 wall = vec3(0.5, 0.13, 0.09) * (0.35 + 0.8 * max(dot(n, sun), 0.0));
                // The window: lit floor by floor, one a beat.
                float lit = max(dusk * 0.6, 1.0 - step(0.5, abs(mod(floor(SND_BEAT_COUNT), 4.0) - k)));
                if (abs(n.y) < 0.5 && abs(q.y) < 0.1 && abs(q.x + q.z) < w * 0.3) wall = mix(wall, vec3(1.0, 0.74, 0.32), lit);
                col = mix(wall, haze, fog);
                maxT = t;
            }
            t = terraBox(ro, rd, vec3(at.x, y + 0.44, at.y), vec3(w, 0.045, w), n);
            if (t > 0.0 && t < maxT) {
                col = mix(vec3(0.07, 0.11, 0.12) * (0.6 + max(dot(n, sun), 0.0)), haze, fog);
                maxT = t;
            }
        }
    }
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t0 = terraTime();
    float swell = clamp(SND_INTENSITY * uSoundDrive, 0.0, 1.5);
    float energy = terraEnergy();
    float beat = clamp(SND_KICK_ENV * uSoundDrive * energy, 0.0, 1.0);
    float ripe = clamp(SND_MID_PRESENCE * uSoundDrive * energy, 0.0, 1.0);
    gOct = terraOctaves(3.0);

    vec3 ro;
    vec3 rd;
    terraFly(uv, TR_EYE, 0.3, ro, rd);

    float late = gSong.evolve;
    float hat = clamp(SND_HAT_ENV * energy, 0.0, 1.0);
    vec3 sun = normalize(vec3(0.5, 0.32 - 0.2 * late, 0.8));
    vec3 sunCol = mix(vec3(1.0, 0.93, 0.80), vec3(1.0, 0.55, 0.34), late);
    vec3 zenith = mix(vec3(0.30, 0.48, 0.72), terraPal(0.55) * 0.7, 0.2);
    vec3 horizon = mix(vec3(0.95, 0.84, 0.70), terraPal(0.1), 0.12);
    zenith = mix(zenith, vec3(0.08, 0.1, 0.3), 0.75 * late);
    horizon = mix(horizon, vec3(0.74, 0.42, 0.44), 0.75 * late);

    float hitT = -1.0;
    float used = 0.0;
    vec2 span = terraSlab(ro, rd, TR_AMP, TR_FAR);
    if (span.x >= 0.0) {
        float t = span.x;
        float tPrev = t;
        float dyPrev = 1.0;
        for (int i = 0; i < TR_MAX_STEPS; i++) {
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
            t += min(terraStep(dy, t, 0.22), 0.7 + 0.04 * t);
        }
        // Out of budget short of the far end: a grazing ray creeping along a
        // slope. Shade the ground where it got to rather than show sky through it.
        if (hitT < 0.0 && t <= span.y) hitT = t;
    }

    vec3 col = terraSky(rd, sun, zenith, horizon, sunCol);
    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n = terraNormal(p.xz, 0.002 * hitT + 0.006);
        float s = hill(p.xz) * TR_LEVELS;
        float lvl = floor(s);
        float f = fract(s);
        float dif = max(dot(n, sun), 0.0);
        float sky = 0.5 + 0.5 * n.y;
        vec3 grass = mix(vec3(0.22, 0.42, 0.14), terraPal(0.28) * 0.5, 0.25);
        vec3 bank = mix(vec3(0.36, 0.30, 0.20), grass, 0.5);
        col = mix(bank, grass, (1.0 - smoothstep(0.8, 0.86, f))) * (dif * sunCol + sky * zenith * 0.6);
        // The tread: water or rice, inside the bund.
        float tread = (1.0 - smoothstep(0.74, 0.80, f)) * smoothstep(0.9, 0.97, n.y);
        if (tread > 0.0) {
            vec2 wq = terraWrap(p.xz);
            // Ripple rings: one per 2-unit cell, centred in it and dying out
            // before the cell's edge, so the pattern is continuous.
            vec2 cell = fract(wq * 0.5) - 0.5;
            float rr = length(cell);
            float ringD = (rr - 0.08 - 0.34 * (1.0 - beat)) * 22.0;
            float ring = exp(-ringD * ringD) * beat * (1.0 - smoothstep(0.4, 0.5, rr));
            vec2 shiver = 0.012 * vec2(sin(wq.x * 9.0 + t0 * 1.7), sin(wq.y * (TERRA_TAU * 1467.0 / TERRA_PERIOD) - t0 * 1.3));
            vec2 tilt = shiver + 0.12 * ring * cell / max(rr, 1e-3);
            // Rain: a drop per small cell, its ring growing on the drop's own clock.
            vec2 rc = floor(wq * 3.0);
            float rh = terraHash(rc);
            float drop = fract(t0 * 1.4 + rh * 7.0);
            vec2 rq = fract(wq * 3.0) - 0.5;
            float rl = length(rq);
            float rw = (rl - drop * 0.45) * 30.0;
            float rain = exp(-rw * rw) * (1.0 - drop) * step(0.75 - 0.4 * hat, terraHash(rc + 9.0));
            tilt += 0.2 * rain * (0.25 + hat) * rq / max(rl, 1e-3);
            vec3 wn = normalize(vec3(tilt.x, 1.0, tilt.y));
            float fres = 0.06 + 0.94 * pow(max(1.0 - max(dot(wn, -rd), 0.0), 0.0), 5.0);
            vec3 mirror = terraSky(reflect(rd, wn), sun, zenith, horizon, sunCol);
            vec3 water = mix(vec3(0.12, 0.16, 0.10), mirror, 0.45 + 0.55 * fres);
            float planted = step(0.45, terraHash(vec2(lvl, floor(wq.x * 0.25) + 7.0 * floor(wq.y * 0.25))));
            vec3 rice = mix(mix(vec3(0.35, 0.62, 0.18), terraPal(0.25), 0.25), vec3(0.78, 0.66, 0.28), ripe);
            rice *= 0.7 + 0.3 * terraNoise(wq * 12.0);
            water += horizon * rain * (0.1 + 0.3 * hat);
            vec3 tcol = mix(water, rice * (dif * sunCol + sky * zenith * 0.6), planted * 0.85);
            col = mix(col, tcol, tread);
        }
        col *= terraStepAO(used);
        col = terraFog(col, rd, hitT, 0.075, horizon, sun, sunCol);
    }

    float maxT = hitT > 0.0 ? hitT : 1e4;
    pagoda(ro, rd, sun, horizon, late, col, maxT);

    float mist = terraDeck(ro, rd, 1.15 + 0.5 * gSong.build + 0.1 * sin(TERRA_TAU * SND_BAR_PHASE), vec2(t0 * 0.06, t0 * 0.015), 0.45, min(maxT + 0.6, 30.0));
    col = mix(col, horizon * 1.02, 0.65 * mist);

    // Sky lanterns: buoyant, each a pitch class.
    for (int i = 0; i < 12; i++) {
        float k = float(i);
        float z = ro.z + mod(k * 1.9 + 3.0 * terraRand(k, 81.0) - ro.z, 20.0) + 3.0;
        float rise = fract(t0 * (0.022 + 0.012 * terraRand(k, 82.0)) + terraRand(k, 83.0));
        vec3 c = vec3(ro.x + 9.0 * (terraRand(k, 84.0) - 0.5) + 0.3 * sin(t0 * 0.7 + k * 2.0) + 1.5 * SND_STEREO_PAN * rise,
                      1.1 + 3.6 * rise, z);
        float lit = sndChroma(k);
        float flick = 0.85 + 0.15 * sin(t0 * 9.0 + k * 4.0);
        float fade = smoothstep(0.0, 0.08, rise) * (1.0 - smoothstep(0.85, 1.0, rise));
        vec3 paper = mix(vec3(1.0, 0.55, 0.18), terraPal(k / 12.0), 0.35);
        float shade = terraDot(ro, rd, c, 0.11, maxT);
        col = mix(col, paper * (0.7 + 0.45 * lit * flick), smoothstep(0.25, 0.55, shade) * fade);
        col += paper * (terraDot(ro, rd, c - vec3(0.0, 0.07, 0.0), 0.05, maxT) * 0.5 + terraDot(ro, rd, c, 0.35, maxT) * (0.05 + 0.3 * lit * flick)) * fade;
    }

    if (rd.z > 0.3) {
        float cross = fract(t0 * 0.014 + uSpawnSeed + 0.3);
        float cranes = terraFlock(rd.xy / rd.z, vec2(1.0 - 2.0 * cross, 0.09 + 0.03 * sin(t0 * 0.2)), 0.04, TERRA_TAU * gSong.beats * 0.5, 5);
        col = mix(col, vec3(0.99, 0.98, 0.95), cranes);
    }

    col *= 0.84 + 0.18 * swell;
    col *= 0.82 + 0.18 * (1.0 - smoothstep(0.3, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
