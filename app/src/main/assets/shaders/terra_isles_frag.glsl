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

// Terrain Isles: skimming an archipelago of low green islands set in a calm,
// reflective sea. The land is lib_terra's fbm sunk so most of it lies under
// water; the sea is an analytic plane, so the ray stops at it for the price
// of one division and the march never runs out over open water. Where the
// sea meets the land the water runs from deep blue through turquoise
// shallows (the depth is one extra height read) to a line of surf. Waves are
// a normal on the plane only: two crossing swells with a whole number of
// crests per tile, wandering with a noise. Beaches give way to green, green
// to bare rock on the few high tops.
//
// ---- audio ------------------------------------------------------------------
//
// Bass (sndSpectrum(0.10) and y, steadied with SND_BASS_PRESENCE) is the TIDE: the sea
// level rises over the beaches on low notes and draws back as they fade, so
// shallows flood and the islands shrink and grow with the music. The rise is
// clamped below the eye. Highs (sndShaped(SND_HIGH)) roughen the swell. Brightness
// follows SND_LEVEL only.
//
// THE WORLD. A lighthouse passes, its lamp sweeping once a bar. Sailing boats
// ride the swell, bobbing and heeling. Dolphins leap in ballistic arcs, a leap
// every four beats. Each kick drops a ring on the sea that runs outward and is
// mirrored in the waves. Cumulus drift overhead and lie reflected on the water,
// gathering through a build; the day goes down to a starry evening over the
// song's slow arc.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the swell's drift. Complexity (uMorph) fades in an
// octave of coastline. Chaos (uWarp, uTurbulence, uTwist) bends the islands
// (terraChaos). Energy (uIntensity) scales the tide and the chop. Colour is
// terraPal() in the sea, the foliage and the sky. Space is the rig.

#define IS_MAX_STEPS 112
#define IS_FAR 40.0
#define IS_EYE 1.9
#define IS_AMP 2.4
#define IS_SINK 0.56
/** The two swells' phase per lattice cell: integers, so they tile. */
const vec2 IS_SWELL_A = vec2(3.0, 5.0);
const vec2 IS_SWELL_B = vec2(-4.0, 3.0);

float gOct;
/** How far the land sinks under the sea: IS_SINK at rest, FLOW raising or lowering the sea. */
float gSink;

float terraMap(vec2 xz) {
    float f = terraFbm(terraChaos(terraWrap(xz)), gOct);
    return IS_AMP * (f - gSink);
}

//#include lib_terra_field

/** The nearest hit on a flat triangle, or -1: the boats' sails. */
float tri(vec3 ro, vec3 rd, vec3 a, vec3 b, vec3 c) {
    vec3 e1 = b - a;
    vec3 e2 = c - a;
    vec3 pv = cross(rd, e2);
    float det = dot(e1, pv);
    if (abs(det) < 1e-5) return -1.0;
    vec3 tv = ro - a;
    float u = dot(tv, pv) / det;
    vec3 qv = cross(tv, e1);
    float v = dot(rd, qv) / det;
    if (u < 0.0 || v < 0.0 || u + v > 1.0) return -1.0;
    return dot(e2, qv) / det;
}

/** Boats, one to a cell along the way, riding the swell. */
void boats(vec3 ro, vec3 rd, float sea, vec3 sun, vec3 haze, float t0, inout vec3 col, inout float maxT) {
    float first = floor(ro.z / 9.0);
    for (int i = 0; i < 4; i++) {
        float id = first + float(i);
        float bob = 0.04 * sin(t0 * 1.7 + id * 2.0);
        vec3 at = vec3(ro.x + 8.0 * (terraRand(id, 61.0) - 0.5) + 0.6 * sin(t0 * 0.09 + id), sea + bob, 9.0 * id + 6.0 * terraRand(id, 62.0));
        if (terraSphere(ro, rd, at + vec3(0.0, 0.45, 0.0), 0.75) < 0.0) continue;
        float heel = 0.1 * sin(t0 * 1.1 + id) + 0.15 * SND_STEREO_PAN;
        vec3 mast = at + vec3(heel, 1.0, 0.0);
        float fog = 1.0 - exp(-length(at - ro) * 0.03);
        float ts = tri(ro, rd, mast, at + vec3(0.0, 0.16, 0.0), at + vec3(0.5, 0.16, 0.12));
        float tj = tri(ro, rd, mix(at, mast, 0.85), at + vec3(-0.04, 0.16, 0.0), at + vec3(-0.34, 0.16, -0.08));
        if (ts > 0.0 && ts < maxT) {
            col = mix(mix(vec3(0.97, 0.95, 0.9), terraPal(terraRand(id, 63.0)), 0.45) * (0.75 + 0.3 * sun.y), haze, fog);
            maxT = ts;
        }
        if (tj > 0.0 && tj < maxT) {
            col = mix(vec3(0.92, 0.9, 0.86), haze, fog);
            maxT = tj;
        }
        vec3 n;
        float th = terraBox(ro, rd, at + vec3(0.06, 0.08, 0.0), vec3(0.45, 0.09, 0.13), n);
        if (th > 0.0 && th < maxT) {
            col = mix(vec3(0.3, 0.1, 0.07) * (0.5 + max(dot(n, sun), 0.0)), haze, fog);
            maxT = th;
        }
    }
}

/** A striped tower on its rock, its lamp throwing a beam that turns once a bar. */
void lighthouse(vec3 ro, vec3 rd, vec3 sun, vec3 haze, float dusk, inout vec3 col, inout float maxT) {
    float id = ceil((ro.z - 16.0) / 32.0);
    vec2 at = vec2(ro.x + (mod(id, 2.0) < 0.5 ? -3.5 : 3.5), 32.0 * id + 19.0);
    float rad = 0.28;
    vec2 d = rd.xz;
    vec2 o = ro.xz - at;
    float a = max(dot(d, d), 1e-5);
    float b = dot(o, d);
    float h = b * b - a * (dot(o, o) - rad * rad);
    float fog = 1.0 - exp(-length(o) * 0.03);
    if (h > 0.0) {
        float t = (-b - sqrt(h)) / a;
        float y = ro.y + rd.y * t;
        if (t > 0.0 && t < maxT && y > 0.0 && y < 2.3) {
            vec3 n = vec3((o + d * t) / rad, 0.0).xzy;
            vec3 paint = mix(vec3(0.95, 0.93, 0.88), vec3(0.75, 0.16, 0.12), step(0.5, fract(y * 1.3)));
            paint = mix(paint, vec3(0.12), step(2.0, y));
            col = mix(paint * (0.35 + 0.8 * max(dot(n, sun), 0.0)), haze, fog);
            maxT = t;
        }
    }
    vec3 lamp = vec3(at.x, 2.45, at.y);
    float turn = TERRA_TAU * gSong.bars;
    vec3 way = vec3(cos(turn), -0.04, sin(turn));
    float beam = terraStreak(ro, rd, lamp + way * 6.0, lamp, 0.22, maxT + 0.3);
    col += vec3(1.0, 0.92, 0.65) * (beam * (0.2 + 0.5 * dusk) + terraDot(ro, rd, lamp, 0.2, maxT + 0.3));
}

/** Two dolphins leaping: an arc every four beats, body laid along its own velocity. */
void dolphins(vec3 ro, vec3 rd, float sea, inout vec3 col, float maxT) {
    for (int i = 0; i < 2; i++) {
        float k = float(i);
        float clock = gSong.beats * 0.25 + 0.5 * k + 0.3;
        float ev = floor(clock);
        float age = fract(clock) * 1.7;
        if (age > 1.0) continue;
        vec3 from = vec3(ro.x + 4.0 * (terraRand(ev, 70.0 + k) - 0.5), sea, ro.z + 5.0 + 4.0 * terraRand(ev, 72.0 + k));
        float way = terraRand(ev, 74.0 + k) > 0.5 ? 1.0 : -1.0;
        vec3 v = vec3(1.6 * way, 3.4, 0.0);
        vec3 c = from + vec3(v.x * age, terraArc(age, v.y, 6.8), 0.0);
        vec3 along = normalize(vec3(v.x, v.y - 6.8 * age, 0.0));
        float body = max(terraDot(ro, rd, c, 0.11, maxT),
                         max(terraDot(ro, rd, c - along * 0.16, 0.08, maxT), terraDot(ro, rd, c + along * 0.16, 0.06, maxT)));
        col = mix(col, vec3(0.16, 0.24, 0.34), smoothstep(0.3, 0.5, body));
        // The splash where it left and where it lands.
        float in0 = max(1.0 - age * 5.0, 0.0);
        float in1 = max((age - 0.85) * 6.0, 0.0);
        col += vec3(0.8, 0.9, 1.0) * (in0 * terraDot(ro, rd, from, 0.16, maxT) + in1 * terraDot(ro, rd, from + vec3(v.x, 0.0, 0.0), 0.16, maxT));
    }
}

void main() {
    vec2 uv = view();
    terraSetup();
    // This style's own inputs (lib_terra's shell), mapped once: FLOW the sea level, TEXTURE the surf's width.
    gSink = IS_SINK + terraShift(gTerraIn.level, 0.1);
    float surfW = 0.05 * gTerraWidth;
    float t0 = terraTime();
    float swell = clamp(SND_LEVEL, 0.0, 1.5);
    float energy = terraEnergy();
    float bass = clamp(0.3 * (sndSpectrum(0.10) + sndLevel(SND_BASS_ATT)) + 0.4 * SND_BASS_PRESENCE, 0.0, 1.2);
    float chop = clamp(sndShaped(SND_HIGH) * energy, 0.0, 1.0);
    float sea = 0.02 + 0.07 * bass * min(energy, 1.5);
    gOct = terraOctaves(4.0);
    float hMax = IS_AMP * (1.0 - gSink);

    vec3 ro;
    vec3 rd;
    terraFly(uv, IS_EYE, 0.2, ro, rd);

    float late = gSong.evolve;
    vec3 sun = normalize(vec3(0.6, 0.45 - 0.33 * late, 0.7));
    vec3 sunCol = mix(vec3(1.0, 0.94, 0.82), vec3(1.0, 0.56, 0.3), late);
    vec3 zenith = mix(vec3(0.15, 0.40, 0.78), terraPal(0.6) * 0.6, 0.2);
    vec3 horizon = mix(vec3(0.72, 0.84, 0.92), terraPal(0.5), 0.12);
    zenith = mix(zenith, vec3(0.05, 0.08, 0.26), 0.75 * late);
    horizon = mix(horizon, vec3(0.9, 0.52, 0.42), 0.75 * late);
    float kick = clamp(SND_KICK_ENV * energy, 0.0, 1.0);
    float cloudCover = 0.4 + 0.25 * gSong.build;
    vec2 cloudDrift = vec2(t0 * 0.04, t0 * 0.013);

    // The sea plane caps the march: past it the ray is in the water.
    float tSea = rd.y < 0.0 ? (sea - ro.y) / rd.y : IS_FAR;
    float hitT = -1.0;
    vec2 span = terraSlab(ro, rd, hMax, min(IS_FAR, tSea));
    if (span.x >= 0.0) {
        float t = span.x;
        float tPrev = t;
        float dyPrev = 1.0;
        for (int i = 0; i < IS_MAX_STEPS; i++) {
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
        float above = p.y - sea;
        float dif = max(dot(n, sun), 0.0);
        float sky = 0.5 + 0.5 * n.y;
        vec3 sand = vec3(0.86, 0.78, 0.58);
        vec3 green = mix(vec3(0.16, 0.38, 0.12), terraPal(0.3) * 0.4, 0.3);
        vec3 rock = vec3(0.42, 0.40, 0.36);
        vec3 base = mix(sand, green, smoothstep(0.03, 0.10, above) * smoothstep(0.55, 0.8, n.y));
        base = mix(base, rock, smoothstep(0.45, 0.7, above / hMax));
        col = base * (dif * sunCol + sky * zenith * 0.45);
        col = terraFog(col, rd, hitT, 0.03, horizon, sun, sunCol);
    } else if (rd.y < 0.0 && tSea < IS_FAR) {
        vec3 p = ro + rd * tSea;
        vec2 q = terraWrap(p.xz) * TERRA_FREQ;
        float wob = terraNoise(q * 2.0);
        float pa = TERRA_TAU * (dot(q, IS_SWELL_A) + 0.7 * wob) - t0 * 1.3;
        float pb = TERRA_TAU * (dot(q, IS_SWELL_B) + 0.5 * wob) - t0 * 1.1;
        float amp = (0.05 + 0.08 * chop) * exp(-tSea * 0.05);
        vec2 slope = amp * (normalize(IS_SWELL_A) * cos(pa) + normalize(IS_SWELL_B) * cos(pb));
        // The kick's ring on the water.
        vec2 from = vec2(ro.x + 3.0 * (terraRand(floor(SND_KICK_RANDOM * 97.0), 2.0) - 0.5), ro.z + 7.0);
        float rd2 = length(p.xz - from);
        float ring = terraShock(rd2, kick, 7.0, 3.0);
        slope += (p.xz - from) / max(rd2, 0.1) * ring * 0.35;
        vec3 wn = normalize(vec3(-slope.x, 1.0, -slope.y));
        float depth = sea - terraField(p.xz);
        float fres = 0.04 + 0.96 * pow(max(1.0 - max(dot(wn, -rd), 0.0), 0.0), 5.0);
        vec3 rr = reflect(rd, wn);
        vec3 refl = terraSky(rr, sun, zenith, horizon, sunCol);
        refl = mix(refl, sunCol * 0.95, 0.75 * terraDeck(p, rr, 7.0, cloudDrift, cloudCover, 1e4));
        vec3 deepC = mix(vec3(0.02, 0.10, 0.22), terraPal(0.62) * 0.2, 0.3);
        vec3 shallowC = mix(vec3(0.10, 0.62, 0.60), terraPal(0.48) * 0.7, 0.2);
        vec3 water = mix(deepC, shallowC, exp(-max(depth, 0.0) * 5.0));
        col = mix(water, refl, fres);
        // Surf: a broken white line where the water is thinnest.
        float surf = (1.0 - smoothstep(0.0, surfW, depth)) * (0.6 + 0.4 * sin(pa * 2.0 + wob * 6.0));
        col = mix(col, vec3(0.92, 0.96, 1.0), clamp(surf, 0.0, 1.0) * 0.8);
        col += sunCol * max(ring, 0.0) * 0.35;
        col = terraFog(col, rd, tSea, 0.03, horizon, sun, sunCol);
    }

    float maxT = hitT > 0.0 ? hitT : (rd.y < 0.0 && tSea < IS_FAR ? tSea : 1e4);
    if (maxT > 9999.0) {
        col += vec3(0.85, 0.9, 1.0) * terraStars(rd, 0.006) * smoothstep(0.5, 0.95, late) * smoothstep(0.1, 0.4, rd.y);
        float cl = terraDeck(ro, rd, 7.0, cloudDrift, cloudCover, 1e4);
        col = mix(col, mix(sunCol, horizon, 0.25), 0.85 * cl);
    }
    boats(ro, rd, sea, sun, horizon, t0, col, maxT);
    lighthouse(ro, rd, sun, horizon, late, col, maxT);
    dolphins(ro, rd, sea, col, maxT);

    col *= 0.84 + 0.18 * swell;
    col *= 0.8 + 0.2 * (1.0 - smoothstep(0.3, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
