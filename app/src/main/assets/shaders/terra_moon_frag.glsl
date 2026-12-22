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

// Terrain Moon: skimming a grey cratered moonscape under a black, starry sky,
// with the Earth hanging low ahead. The ground is a gentle fbm with craters
// laid on it at three sizes. A crater is a bowl inside its radius and a
// raised rim just outside it, and each lives wholly inside one cell of a
// grid (its radius and its offset from the cell's centre are bounded so its
// outer slope reaches zero before the cell's edge), so one lookup per size
// finds it and the field is continuous across every cell border. The grids
// are integer multiples of lib_terra's lattice, so they tile with it. Light
// is the raw sun from low on one side: hard terminator shading, no air, no
// haze. The Earth is drawn in the sky as a lit sphere - oceans, land, cloud,
// a thin blue limb - with its night side dark.
//
// ---- audio ------------------------------------------------------------------
//
// Onsets DROP NEW CRATERS. Every onset bumps SND_ONSET_COUNT, and a fresh set of
// cells, hashed from the count, gets a crater: it sinks in over the onset's
// envelope (SND_ONSET_ENV) with a glowing ring of ejecta spreading from its rim,
// while the craters from three onsets ago fill back in at the same rate.
// Three generations are alive at once and every change eases, so the ground
// is reshaped by the rhythm without a single crater popping. Bass
// (SND_BASS_PRESENCE) turns the Earth's clouds faster. Brightness follows SND_LEVEL
// only.
//
// THE WORLD. A moon base passes: pressure domes with lit ports and a mast
// whose lamp blinks on the beat. Meteors streak in, one a bar, and where each
// lands a fan of dust flies out on long low-gravity arcs. A survey satellite
// crosses overhead, its panels flashing on the hat. A ringed giant climbs the
// sky over the song and comets pass at each new phrase. Each kick sends a dust
// ring running across the regolith.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the Earth's clouds and its slow rise. Complexity
// (uMorph) fades in an octave of ground. Chaos (uWarp, uTurbulence, uTwist)
// bends the ground and its craters (terraChaos). Energy (uIntensity) scales
// the ejecta's glow. Colour is terraPal() in the regolith and the Earth. Space is
// the rig.

#define MN_MAX_STEPS 112
#define MN_FAR 36.0
#define MN_EYE 2.0
/** Fbm plus every rim that could stack in one spot, so a true bound for terraSlab. */
#define MN_HMAX 1.25

float gOct;
vec3 gGen;
vec3 gWeight;

/**
 * The crater of one cell, at grid `scale` (an integer multiple of the
 * octave-0 lattice) and seed: (height in world units, distance from its
 * centre in radii). `chance` is the share of cells that hold one.
 */
vec2 crater(vec2 xz, float scale, vec2 seed, float chance) {
    vec2 q = xz * (TERRA_FREQ * scale);
    vec2 c = floor(q) + seed;
    if (terraHash(c) > chance) return vec2(0.0, 9.0);
    float rr = 0.12 + 0.1 * terraHash(c + vec2(37.0, 11.0));
    float room = 0.5 - 1.8 * rr;
    vec2 ctr = 0.5 + (vec2(terraHash(c + vec2(5.0, 71.0)), terraHash(c + vec2(83.0, 29.0))) - 0.5) * 2.0 * room;
    float d = length(fract(q) - ctr) / rr;
    float prof = min(d * d - 1.0, 0.0) * 0.9 + 0.35 * exp(-(d - 1.0) * (d - 1.0) * 10.0);
    prof *= (1.0 - smoothstep(1.4, 1.8, d));
    return vec2(prof * rr * 2.0 / scale, d);
}

float terraMap(vec2 xz) {
    xz = terraChaos(terraWrap(xz));
    float h = 0.45 * terraFbm(xz, gOct);
    h += crater(xz, 1.0, vec2(0.0), 0.4).x;
    h += crater(xz, 2.0, vec2(3.0, 9.0), 0.5).x;
    h += crater(xz, 4.0, vec2(7.0, 2.0), 0.55).x;
    // The onset craters, on a grid offset by half a cell from the big one.
    vec2 o = xz + 2.0;
    h += gWeight.x * crater(o, 1.0, vec2(gGen.x * 17.0, gGen.x * 31.0), 0.12).x;
    h += gWeight.y * crater(o, 1.0, vec2(gGen.y * 17.0, gGen.y * 31.0), 0.12).x;
    h += gWeight.z * crater(o, 1.0, vec2(gGen.z * 17.0, gGen.z * 31.0), 0.12).x;
    return h;
}

//#include lib_terra_field

/** Domes, ports and a mast, a cluster to a stretch of the way. */
void base(vec3 ro, vec3 rd, vec3 sun, inout vec3 col, inout float maxT) {
    float id = ceil((ro.z - 8.0) / 24.0);
    vec2 at = vec2(ro.x + (mod(id, 2.0) < 0.5 ? -3.2 : 3.4), 24.0 * id + 11.0);
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        float r = 0.75 - 0.2 * k;
        vec3 c = vec3(at.x + 1.1 * k * (mod(id, 2.0) < 0.5 ? 1.0 : -1.0), 0.2, at.y + 0.6 * k);
        float t = terraSphere(ro, rd, c, r);
        if (t < 0.0 || t > maxT) continue;
        vec3 n = (ro + rd * t - c) / r;
        float seam = step(0.9, fract(n.y * 4.0)) + step(0.92, fract(atan(n.x, n.z + 1e-4) * 2.55));
        col = vec3(0.55, 0.57, 0.6) * (max(dot(n, sun), 0.0) * 1.2 + 0.05) * (1.0 - 0.35 * min(seam, 1.0));
        // Ports: a row of lit windows, each a pitch class.
        float a = atan(n.x, -n.z) * 4.0;
        if (abs(n.y - 0.25) < 0.09 && abs(fract(a) - 0.5) < 0.25) {
            float note = mod(floor(a) + 4.0 * k, 12.0);
            col = mix(vec3(1.0, 0.8, 0.45), terraPal(note / 12.0), 0.35) * (0.35 + 0.9 * sndChroma(note));
        }
        maxT = t;
    }
    vec3 foot = vec3(at.x - 0.9, 0.2, at.y - 0.4);
    vec3 top = foot + vec3(0.0, 1.8, 0.0);
    col = mix(col, vec3(0.3), min(terraStreak(ro, rd, top, foot, 0.025, maxT) * 2.0, 1.0));
    col += vec3(1.0, 0.25, 0.15) * terraDot(ro, rd, top, 0.07, maxT) * (0.2 + max(1.0 - 3.0 * SND_BEAT_PHASE, 0.0));
}

/** One meteor a bar: it comes down over the first third, then its dust flies. */
vec3 meteor(vec3 ro, vec3 rd, float maxT) {
    float ev = floor(SND_BAR_COUNT);
    float ph = SND_BAR_PHASE;
    vec3 hit = vec3(ro.x + 7.0 * (terraRand(ev, 1.0) - 0.5), 0.25, ro.z + 8.0 + 7.0 * terraRand(ev, 2.0));
    vec3 from = vec3(1.5 * (terraRand(ev, 3.0) - 0.5) * 6.0, 7.0, 3.0);
    vec3 acc = vec3(0.0);
    if (ph < 0.3) {
        float left = 1.0 - ph / 0.3;
        vec3 head = hit + from * left;
        acc += vec3(1.0, 0.82, 0.55) * (terraStreak(ro, rd, head + from * 0.22, head, 0.07, maxT + 1.0) * 1.6 + terraDot(ro, rd, head, 0.14, maxT + 0.5));
        return acc;
    }
    float age = (ph - 0.3) * 2.6;
    float fade = 1.0 - smoothstep(0.6, 1.8, age);
    acc += vec3(1.0, 0.7, 0.4) * terraDot(ro, rd, hit, 0.35 + age, maxT + 0.6) * exp(-age * 6.0);
    for (int i = 0; i < 16; i++) {
        float k = float(i);
        float a = TERRA_TAU * terraRand(k, 4.0);
        float out2 = 0.5 + 1.3 * terraRand(k + mod(ev, 7.0), 5.0);
        float v = 1.2 + 2.0 * terraRand(k, 6.0);
        float y = terraArc(age, v, 1.8);
        if (y < 0.0) continue;
        acc += vec3(0.75, 0.72, 0.68) * terraDot(ro, rd, hit + vec3(cos(a) * out2 * age, y, sin(a) * out2 * age), 0.05, maxT + 0.3) * fade;
    }
    return acc;
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t0 = terraTime();
    float swell = clamp(SND_LEVEL * uSoundDrive, 0.0, 1.5);
    float energy = terraEnergy();
    float onset = clamp(SND_ONSET_ENV * uSoundDrive, 0.0, 1.0);
    float n0 = floor(SND_ONSET_COUNT);
    gGen = mod(vec3(n0, n0 - 1.0, n0 - 2.0), 64.0);
    // Newest sinks in as the envelope falls, the oldest fills as it does.
    gWeight = vec3(1.0 - onset, 1.0, onset);
    gOct = terraOctaves(3.0);

    vec3 ro;
    vec3 rd;
    terraFly(uv, MN_EYE, 0.22, ro, rd);

    vec3 sun = normalize(vec3(-0.85, 0.28 + 0.2 * (gSong.evolve - 0.5), 0.3));
    vec3 col = vec3(0.0);
    col += vec3(0.9, 0.92, 1.0) * terraStars(rd, 0.007);

    // The ringed giant, climbing with the song.
    vec3 gDir = normalize(vec3(0.42, 0.04 + 0.2 * gSong.evolve, 1.0));
    vec4 giant = terraBody(rd, gDir, 0.075, sun, vec3(0.82, 0.66, 0.46), mix(vec3(0.62, 0.42, 0.34), terraPal(0.1), 0.25));
    vec3 gx = normalize(cross(vec3(0.0, 1.0, 0.0), gDir));
    vec2 g2 = vec2(dot(rd, gx), dot(rd, cross(gDir, gx))) / 0.075;
    g2 = mat2(0.94, -0.34, 0.34, 0.94) * g2;
    float rr = length(vec2(g2.x, g2.y * 3.6));
    float ringBand = smoothstep(1.25, 1.35, rr) * (1.0 - smoothstep(2.0, 2.15, rr)) * (0.6 + 0.4 * sin(rr * 30.0));
    col = mix(col, giant.rgb, giant.a);
    if (dot(rd, gDir) > 0.0 && (g2.y < 0.0 || giant.a < 0.5)) col = mix(col, vec3(0.72, 0.65, 0.55), ringBand * 0.7);
    // A comet at each new phrase.
    col += vec3(0.7, 0.85, 1.0) * terraShootingStar(rd, SND_PHRASE_INDEX, SND_PHRASE_PHASE * 12.0) * 1.3;

    // The Earth: a lit sphere drawn on the sky, rising very slowly.
    vec3 earthDir = normalize(vec3(-0.09, 0.2 + 0.03 * sin(t0 * 0.004), 1.0));
    float er = 0.085;
    vec3 ex = normalize(cross(vec3(0.0, 1.0, 0.0), earthDir));
    vec3 ey = cross(earthDir, ex);
    vec2 e = vec2(dot(rd, ex), dot(rd, ey)) / er;
    float e2 = dot(e, e);
    if (e2 < 1.0 && dot(rd, earthDir) > 0.0) {
        vec3 en = normalize(e.x * ex + e.y * ey - sqrt(1.0 - e2) * earthDir);
        float lit = smoothstep(-0.05, 0.25, dot(en, sun));
        vec2 sp = e * 2.5;
        float land = smoothstep(0.52, 0.58, terraNoise(sp + vec2(t0 * 0.01, 3.0)));
        float cloud = smoothstep(0.5, 0.8, terraNoise(sp * 2.0 + vec2(t0 * (0.02 + 0.03 * SND_BASS_PRESENCE), 9.0)));
        vec3 surf = mix(mix(vec3(0.05, 0.18, 0.45), terraPal(0.6) * 0.5, 0.2), vec3(0.25, 0.38, 0.18), land);
        surf = mix(surf, vec3(0.95), cloud * 0.8);
        float limb = pow(e2, 3.0);
        col = surf * lit + vec3(0.3, 0.55, 1.0) * limb * lit * 0.6;
    }

    float hitT = -1.0;
    float used = 0.0;
    vec2 span = terraSlab(ro, rd, MN_HMAX, MN_FAR);
    if (span.x >= 0.0) {
        float t = span.x;
        float tPrev = t;
        float dyPrev = 1.0;
        for (int i = 0; i < MN_MAX_STEPS; i++) {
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

    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n = terraNormal(p.xz, 0.003 * hitT + 0.008);
        vec2 w = terraChaos(terraWrap(p.xz));
        float dif = max(dot(n, sun), 0.0);
        float albedo = 0.32 + 0.12 * terraNoise(w * 3.0);
        vec3 grey = mix(vec3(albedo), terraPal(0.6) * albedo, 0.08);
        col = grey * dif * 1.6 + grey * vec3(0.3, 0.4, 0.6) * 0.04 * (0.5 + 0.5 * n.y);
        col *= terraStepAO(used);
        // Ejecta: a bright ring spreading from the newest craters' rims.
        float d = crater(w + 2.0, 1.0, vec2(gGen.x * 17.0, gGen.x * 31.0), 0.12).y;
        float ringR = 1.0 + 0.6 * (1.0 - onset);
        float ringD = (d - ringR) * 7.0;
        float ring = exp(-ringD * ringD) * (1.0 - smoothstep(1.55, 1.8, d)) * onset;
        col += mix(vec3(1.0, 0.85, 0.6), terraPal(0.08), 0.3) * ring * 0.7 * min(energy, 1.5);
        // The kick's dust ring.
        float kick = clamp(SND_KICK_ENV * energy, 0.0, 1.0);
        vec2 from = vec2(ro.x + 3.0 * (terraRand(floor(SND_KICK_RANDOM * 97.0), 9.0) - 0.5), ro.z + 7.0);
        col += vec3(0.6, 0.57, 0.52) * max(terraShock(length(p.xz - from), kick, 8.0, 2.5), 0.0) * 0.45;
        col *= exp(-hitT * 0.025 / gTerraReach);
    }
    float maxT = hitT > 0.0 ? hitT : 1e4;
    base(ro, rd, sun, col, maxT);
    col += meteor(ro, rd, maxT);
    // The satellite: a body and two panels crossing the sky.
    if (hitT < 0.0 && rd.z > 0.3) {
        float run = fract(t0 * 0.023 + uSpawnSeed + 0.4);
        vec2 q = rd.xy / rd.z - vec2(-0.9 + 1.8 * run, 0.2 + 0.05 * sin(run * 3.0));
        vec2 r2 = mat2(0.96, 0.28, -0.28, 0.96) * q;
        float body = step(max(abs(r2.x) - 0.008, abs(r2.y) - 0.012), 0.0);
        float panel = step(max(abs(abs(r2.x) - 0.033) - 0.02, abs(r2.y) - 0.008), 0.0);
        float grid = step(0.2, fract(r2.x * 150.0));
        col = mix(col, vec3(0.75, 0.7, 0.55), body);
        col = mix(col, vec3(0.15, 0.25, 0.6) * (0.7 + 0.3 * grid) + vec3(0.8, 0.9, 1.0) * SND_HAT_ENV * grid, panel);
    }

    col *= 0.85 + 0.17 * swell;
    fragColor = vec4(grade(col), 1.0);
}
