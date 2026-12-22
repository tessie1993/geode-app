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

// Terrain Wire: a neon wireframe landscape, flown down a valley toward a
// striped sun on the horizon. The ground is solid and black; what shows is a
// glowing grid drawn ON the marched surface - a line every world unit in x
// and z, its width set by fwidth() so every line is the same few pixels wide
// near and far, fading to an even glow where the cells get smaller than a
// pixel. The valley floor under the flight path is flat; the slopes either
// side rise from lib_terra's fbm, so the grid bends up over hills on both
// hands. The grid's z lines run on a whole-unit lattice and the field tiles,
// so lib_terra's z wrap leaves no seam in the grid either.
//
// ---- audio ------------------------------------------------------------------
//
// The SPECTRUM (the spectrum) PUSHES THE ROWS: each row of the grid ahead is lifted
// by one band of the spectrum, bass on the nearest rows through to the air
// band on the far ones, so the hills either side become a running spectrum
// display that the flight sweeps along. The rows' colour follows their band
// through the palette. Brightness follows SND_INTENSITY only.
//
// THE WORLD. A city of light stands on the horizon, its towers the EQ bands.
// Glass octahedra float beside the way, turning, their neon edges lit by their
// pitch class (chroma). Light cycles race the grid lines, their trails longer
// on the hats. Each kick sends a swell running out through the grid, and the
// snare runs a bright bar down the columns. The sun's bars scroll with the
// bar, it sinks through the song, and shooting stars mark each phrase.
//
// ---- macros -----------------------------------------------------------------
//
// Speed scales the Chaos drift. Complexity (uMorph) fades in an
// octave of hill. Chaos (uWarp, uTurbulence, uTwist) bends the hills under
// the grid (terraChaos). Energy (uIntensity) scales the spectrum's push.
// Colour is terraPal() in the grid and the sky. Space is the rig.

#define WR_MAX_STEPS 112
#define WR_FAR 40.0
#define WR_EYE 1.1
/** World units ahead over which the spectrum is spread, bass nearest. */
#define WR_SPAN 26.0

float gOct;
float gPush;
vec3 gEye;
/** The kick's envelope, for the swell it sends through the grid. */
float gKickW;

/** Where along the spectrum a row at world z sits: 0 at the eye, 1 at WR_SPAN ahead. */
float rowBand(float z) {
    return clamp((z - gEye.z) / WR_SPAN, 0.0, 1.0);
}

float terraMap(vec2 xz) {
    float f = terraFbm(terraChaos(terraWrap(xz)), gOct);
    float side = smoothstep(0.6, 2.8, abs(xz.x - gEye.x));
    float band = sndSpectrum(0.02 + 0.7 * rowBand(xz.y));
    return 0.25 * f + side * (0.35 + 0.9 * f) * (0.4 + gPush * clamp(band, 0.0, 1.0))
         + 0.22 * terraShock(xz.y - gEye.z, gKickW, 16.0, 1.4);
}

//#include lib_terra_field

/**
 * A floating octahedron at c, size r, turned by a: solved as the slab of its
 * four face pairs. Returns the distance or -1; edge is near 0 on an edge.
 */
float octa(vec3 ro, vec3 rd, vec3 c, float r, float a, out float edge) {
    edge = 1.0;
    if (terraSphere(ro, rd, c, r * 1.05) < 0.0) return -1.0;
    mat2 m = mat2(cos(a), sin(a), -sin(a), cos(a));
    vec3 o = ro - c;
    vec3 d = rd;
    o.xz = m * o.xz;
    d.xz = m * d.xz;
    float tn = -1e9;
    float tf = 1e9;
    for (int i = 0; i < 4; i++) {
        vec3 n = vec3(i < 2 ? 1.0 : -1.0, mod(float(i), 2.0) < 0.5 ? 1.0 : -1.0, 1.0);
        float dn = dot(d, n);
        dn = abs(dn) < 1e-5 ? 1e-5 : dn;
        float a0 = (-r - dot(o, n)) / dn;
        float a1 = (r - dot(o, n)) / dn;
        tn = max(tn, min(a0, a1));
        tf = min(tf, max(a0, a1));
    }
    if (tn > tf || tn <= 0.0) return -1.0;
    vec3 q = abs(o + d * tn) / r;
    edge = min(q.x, min(q.y, q.z));
    return tn;
}

void main() {
    vec2 uv = view();
    terraSetup();
    float swell = clamp(SND_INTENSITY, 0.0, 1.5);
    float t0 = terraTime();
    float energy = terraEnergy();
    gPush = min(0.8 * energy, 1.0);
    gKickW = clamp(SND_KICK_ENV * energy, 0.0, 1.0);
    gOct = terraOctaves(3.0);
    float hMax = 0.25 + 1.25 * (0.4 + gPush) + 0.22 * gKickW;

    vec3 ro;
    vec3 rd;
    terraFly(uv, WR_EYE, 0.08, ro, rd);
    gEye = ro;

    // Sky: indigo overhead to a hot horizon, and the striped sun ahead.
    vec3 sky = mix(mix(vec3(0.9, 0.25, 0.45), terraPal(0.95), 0.3), mix(vec3(0.05, 0.02, 0.15), terraPal(0.7) * 0.1, 0.3), pow(clamp(rd.y * 2.5, 0.0, 1.0), 0.6));
    vec3 sunDir = normalize(vec3(0.0, 0.13 - 0.09 * gSong.evolve, 1.0));
    vec3 sx = normalize(cross(vec3(0.0, 1.0, 0.0), sunDir));
    vec2 s = vec2(dot(rd, sx), dot(rd, cross(sunDir, sx))) / 0.22;
    vec3 col = sky + vec3(0.02) * terraStars(rd, 0.004) * 20.0 * smoothstep(0.15, 0.4, rd.y);
    if (dot(s, s) < 1.0 && dot(rd, sunDir) > 0.0) {
        float cut = s.y < 0.15 ? step(0.35 + 0.25 * s.y, fract(s.y * 6.0 + gSong.bars * 0.5)) : 1.0;
        col = mix(col, mix(vec3(1.0, 0.85, 0.3), vec3(1.0, 0.3, 0.6), 0.5 - 0.5 * s.y), cut);
    }
    col += vec3(1.0, 0.4, 0.6) * 0.25 * pow(max(dot(rd, sunDir), 0.0), 12.0);
    col += vec3(0.8, 0.95, 1.0) * terraShootingStar(rd, SND_PHRASE_INDEX, SND_PHRASE_PHASE * 14.0);
    // The city: towers on the horizon either side of the sun, each tall as its EQ band.
    if (rd.z > 0.3) {
        vec2 h = rd.xy / rd.z;
        float cell = floor(h.x * 22.0);
        float inCell = fract(h.x * 22.0);
        float level = clamp(sndEq((abs(cell + 0.5) + 0.5) / 18.0) * 0.6, 0.0, 1.4);
        float tall = (0.03 + 0.07 * terraRand(cell + 100.0, 1.0)) * (0.55 + 0.6 * level) * smoothstep(1.0, 4.0, abs(cell + 0.5));
        if (h.y < tall && inCell > 0.08 && inCell < 0.92) {
            vec3 neon = terraPal(0.55 + 0.03 * cell);
            float win = step(0.6, fract(h.y * 90.0)) * step(0.5, fract(inCell * 3.0)) * step(0.45, terraHash3(vec3(cell + 40.0, floor(h.y * 90.0), floor(inCell * 3.0))));
            float roof = 1.0 - smoothstep(0.0, 0.006, tall - h.y);
            col = vec3(0.06, 0.02, 0.12) + neon * (0.55 * win + 0.9 * roof);
        }
    }

    float hitT = -1.0;
    vec2 span = terraSlab(ro, rd, hMax, WR_FAR);
    if (span.x >= 0.0) {
        float t = span.x;
        float tPrev = t;
        float dyPrev = 1.0;
        for (int i = 0; i < WR_MAX_STEPS; i++) {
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
            t += terraStep(dy, t, 0.45);
        }
        // Out of budget short of the far end: a grazing ray creeping along a
        // slope. Shade the ground where it got to rather than show sky through it.
        if (hitT < 0.0 && t <= span.y) hitT = t;
    }

    // The footprint is taken out here: a derivative inside the branch is undefined (GLSL ES 3.00, 8.9).
    vec2 fw = max(fwidth((ro + rd * max(hitT, 0.0)).xz), vec2(1e-4));
    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        vec3 n = terraNormal(p.xz, 0.003 * hitT + 0.01);
        vec2 wq = terraWrap(p.xz);
        vec2 d = abs(fract(wq - 0.5) - 0.5) / (fw * gTerraWidth);
        // Core and halo of each line, in pixels; fade to an even glow once a
        // cell is under a few pixels.
        vec2 lit = exp(-d * d * 0.35) + 0.25 * exp(-d * 0.35);
        vec2 fade = (1.0 - smoothstep(0.15, 0.45, fw));
        lit = lit * fade + (1.0 - fade) * 0.18;
        float band = rowBand(p.z);
        vec3 rowCol = mix(vec3(1.0, 0.2, 0.75), terraPal(0.85 + 0.5 * band), 0.45);
        vec3 colCol = mix(vec3(0.2, 0.8, 1.0), terraPal(0.55), 0.35);
        vec3 ground = vec3(0.02, 0.0, 0.04) * (0.4 + 0.6 * max(n.y, 0.0));
        col = ground + rowCol * lit.y + colCol * lit.x * 0.8;
        // The snare's bar runs away down the columns.
        float run = (p.z - ro.z - 2.0 - 20.0 * (1.0 - SND_SNARE_ENV)) * 0.8;
        col += colCol * lit.x * exp(-run * run) * clamp(SND_SNARE_ENV * energy, 0.0, 1.0) * 1.5;
        col += rowCol * lit.y * max(terraShock(p.z - ro.z, gKickW, 16.0, 1.4), 0.0) * 1.2;
        col = mix(col, sky, 1.0 - exp(-hitT * 0.06 / gTerraReach));
    }

    float maxT = hitT > 0.0 ? hitT : 1e4;
    // Light cycles on the column lines.
    float hat = clamp(SND_HAT_ENV * energy, 0.0, 1.0);
    for (int i = 0; i < 4; i++) {
        float k = float(i);
        float x = floor(ro.x) + (k < 2.0 ? -1.0 - k : k - 1.0);
        float way = mod(k, 2.0) < 0.5 ? 1.0 : -1.0;
        float z = ro.z + mod(way * t0 * (5.0 + k) + 9.0 * k - ro.z * (way > 0.0 ? 1.0 : 0.0), 26.0) + 1.0;
        // Cull before the height read: a sphere round the whole trail at any height the hill has there.
        if (terraSphere(ro, rd, vec3(x, 1.0, z - 0.5 * way * (1.0 + 2.0 * hat)), 1.2 + 0.5 * (1.0 + 2.0 * hat)) < 0.0) continue;
        float y = terraField(vec2(x, z)) + 0.08;
        vec3 head = vec3(x, y, z);
        vec3 tail = head - vec3(0.0, 0.0, way * (1.0 + 2.0 * hat));
        vec3 glow = terraPal(0.2 + 0.23 * k);
        col += glow * terraStreak(ro, rd, tail, head, 0.05, maxT + 0.5) * 1.3 + vec3(1.0) * terraDot(ro, rd, head, 0.05, maxT + 0.5);
    }
    // The floating octahedra.
    float first = floor(ro.z / 6.0) + 1.0;
    for (int i = 0; i < 4; i++) {
        float id = first + float(i);
        float note = mod(id * 7.0, 12.0);
        float on = sndChroma(note);
        vec3 c = vec3(ro.x + (mod(id, 2.0) < 0.5 ? -1.0 : 1.0) * (1.8 + 1.2 * terraRand(id, 2.0)), 2.0 + 0.8 * terraRand(id, 3.0) + 0.2 * sin(t0 * 1.3 + id), 6.0 * id);
        float edge;
        float to = octa(ro, rd, c, 0.45 + 0.2 * on, t0 * 0.6 + id, edge);
        vec3 neon = mix(terraPal(note / 12.0), vec3(1.0), 0.15);
        if (to > 0.0 && to < maxT) {
            col = col * 0.25 + neon * ((1.0 - smoothstep(0.02, 0.09, edge)) * (0.7 + 0.8 * on) + 0.1 * on);
            maxT = to;
        }
        col += neon * terraDot(ro, rd, c, 0.9, maxT + 1.0) * 0.12 * on;
    }

    col *= 0.85 + 0.17 * swell;
    col *= 0.8 + 0.2 * (1.0 - smoothstep(0.3, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
