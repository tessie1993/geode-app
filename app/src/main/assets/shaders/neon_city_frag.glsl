#version 300 es
precision highp float;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_camera
//#include lib_palette
//#include lib_scene_grade
//#include lib_sdf3
//#include lib_shell

// Neon City: a synthwave flyover. An endless grid of blocks below the eye has
// neon-edged roofs and lit windows, the streets are glowing grid lines, and a
// full moon hangs over a cold horizon straight down the travel axis. It is a
// NIGHT city on purpose: Grid and Outrun Drive already set a striped sunset
// on a neon horizon, and with a third one the three read as one picture.
//
// The camera is the shared rig (camFly). The block hash repeats every 1024
// world units along z, which divides the rig's 8192 wrap.
//
// Over the blocks it is alive: traffic in the streets and in the air, a maglev
// crossing on its viaduct, an airship with a spectrum on its flank,
// searchlights and fireworks. All of it is analytic (planes, an ellipsoid,
// lines), drawn in front of the march's hit, from the clocks and envelopes
// alone.
//
// ---- audio ------------------------------------------------------------------
//
// Each block is assigned one of the eight band regions (vec4(sndLevel(SND_SUB_ATT), sndSpectrum(0.23), sndShaped(SND_LOW), sndSpectrum(0.57)), vec4(sndLevel(SND_MID_HIGH_ATT), sndSpectrum(0.80), sndLevel(SND_TREBLE_ATT), sndLevel(SND_FLUX))) by
// its hash, and its height follows that band, so the skyline is a spectrum
// laid out at random. A snare (SND_SNARE_ENV) sends a ring of window light outward
// from under the eye through the blocks: it is a moving band, not a flash. A
// drop (SND_HELD_SURGE) stretches every building and lifts the moon and the horizon
// glow higher in the sky; they move, they do not brighten. Overall level
// rides SND_INTENSITY.
//
//   kick         a swell runs out through the district, lifting each block it
//                passes and ringing the streets, as SND_KICK_ENV falls.
//   traffic      SND_BUSY fills the lanes.
//   maglev       its window lights run on the beat; the stereo pan tilts the
//                searchlights.
//   airship      crosses over 32 bars; its flank is a ten-band spectrum.
//   searchlights sweep on the bar; the build-up stands them up and together.
//   fireworks    one each fourth bar, a volley on the drop.
//   sections     a new section turns the district's colours and moves the
//                small second moon.
//
// ---- knobs ------------------------------------------------------------------
//
// Flame's, Opal's and Hollow's roles, each read as its offset from 0.5 so off
// is the tuned look: k0 PULSE the emission, k1 TEXTURE the neon edges' and
// street lines' width, k2 FLOW bends the avenues (a sideways shear of the whole
// city along z, period 64 so the 1024 tile holds), k3 TONE the palette
// position and the skyline (a high melody raises more towers out of the
// blocks, a low one cuts them down to a low-rise sprawl; no roof passes the
// tallest one the bound allows), k4 BUILD the horizon's glow, k5 SPACE the
// reach (far plane, haze).
//
// ---- shape inputs (lib_shell) ----------------------------------------------
//
// Every tunable of the city is a normalized input, mapped to its range in one
// place (the top of main) and read from globals. 0.5 is the look as tuned: the
// knobs rest there exactly while Note & key is off. Only knobs drive them here:
// this style leaves Morph, Warp and Turbulence to view(), which already bends
// its picture with them. Music reaches these only through the knobs (the
// reaction matrix); none reads the sound.
//
//   input       driver           lo .. rest .. hi
//   sLit        k0 PULSE         the share of windows lit 0.1 .. 0.22 .. 0.4
//   sRows       k1 TEXTURE       window rows per unit of height 1.4 .. 2.2 .. 3.4
//   gBend       k2 FLOW          the avenues' bend -1 .. 0 .. 1
//   gTone       k3 TONE          palette and skyline -0.3 .. 0 .. 0.3
//   gGlow       k4 BUILD         the horizon band's glow 0.5 .. 1 .. 1.5
//   sBlockH     k4 BUILD         the blocks' height 0.5 .. 1 .. 1.4
//   sFoot       k5 SPACE         a block's footprint 1.2 .. 1 .. 0.7
//   sMoonR      k5 SPACE         the moon's radius 0.12 .. 0.085 .. 0.06
//   reach       k5 SPACE         far plane and haze 0.8 .. 1 .. 1.2
//
// The cell (2), its hash wrap (512 cells) and the window columns (3 per unit,
// wrapping at 3072) stay constants: each is the 1024 tile the eye's rebase
// relies on. The roof bound gHiMax grows with sBlockH. The city goes through
// its shell wrapper, so the shell's spawn, fractal, front and back hooks reach it.
//
// ---- why the estimate is safe ----------------------------------------------
//
// Each cell measures only its own box. Below the tallest possible roof the
// distance is clamped to the cell boundary, so a taller neighbour is never
// stepped over. Every roof is capped NC_CLEAR below the eye, and a sphere
// around the eye is carved out as well. FLOW's shear slopes at most
// 1 x 2pi / 64 = 0.098, which stretches a distance by under 0.5 %, inside the
// 0.95 step.

#define NC_MAX_STEPS 96
#define NC_FAR 80.0
#define NC_GROUND -9.0
#define NC_CELL 2.0
/** Cells along z before the hash repeats: 1024 world units. */
#define NC_ZWRAP 512.0
/** Window columns along z repeat every 3072, also 1024 world units. */
#define NC_WINWRAP 3072.0
/** Tallest a building can be before the drop stretch. */
#define NC_MAX_HEIGHT 7.1
#define NC_CLEAR 0.9
#define NC_BUBBLE 0.8

float gStretch;
float gCap;
float gHiMax;

float gTop;
float gBand;
float gH;
vec2 gCentre;
vec2 gHalf;
float gMat;
/** k4 BUILD: the horizon band's glow, 0.5..1.5 (1 at rest). */
float gGlow = 1.0;
/** The eye, z rebased into 0..1024 (see main). */
vec3 gEye;
/** k2 FLOW: how far the avenues bend sideways, world units (0 at rest); k3 TONE's palette offset. */
float gBend = 0.0;
float gTone = 0.0;
/** Shape inputs (see the header). */
float sLit;
float sRows;
float sBlockH;
float sFoot;
float sMoonR;

/** The kick swell's front (distance from the eye) and strength; the bar clock; the section id. */
float gFront = 1.0e3;
float gKickA = 0.0;
float gBar;
float gSec;

/** The kick swell's strength at `dist` from the eye. */
float swellAt(float dist) {
    float x = (dist - gFront) * 0.33;
    return gKickA * exp(-x * x);
}

/** The city's own frame: the world sheared sideways along z by FLOW's bend. */
vec3 cityP(vec3 p) {
    return vec3(p.x - gBend * sin(p.z * (6.2831853 / 64.0)), p.y, p.z);
}

/** The eight band regions' levels, read once per pixel by bandLevels() rather than per map(). */
vec4 gBandLo;
vec4 gBandHi;

void bandLevels() {
    gBandLo = vec4(sndLevel(SND_SUB_ATT), sndSpectrum(0.23), sndShaped(SND_LOW), sndSpectrum(0.57));
    gBandHi = vec4(sndLevel(SND_MID_HIGH_ATT), sndSpectrum(0.80), sndLevel(SND_TREBLE_ATT), sndLevel(SND_FLUX));
}

/** One of the eight band regions, picked by h in 0..1. */
float bandPick(float h) {
    float k = floor(h * 8.0);
    vec4 lo = vec4(equal(vec4(k), vec4(0.0, 1.0, 2.0, 3.0)));
    vec4 hi = vec4(equal(vec4(k), vec4(4.0, 5.0, 6.0, 7.0)));
    return dot(lo, gBandLo) + dot(hi, gBandHi);
}

float mapField(vec3 w) {
    vec3 p = cityP(w);
    vec2 cell = floor(p.xz / NC_CELL);
    vec2 centre = (cell + 0.5) * NC_CELL;
    vec2 f = p.xz - centre;
    uint u = uhash3(uvec3(ivec3(int(cell.x), 7, int(mod(cell.y, NC_ZWRAP)))));
    float h = uhashUnit(u);
    uint u2 = uhash(u);
    float hb = uhashUnit(u2);
    float hw = uhashUnit(uhash(u2));

    float band = clamp(bandPick(hb), 0.0, 1.0);
    // TONE: more towers for a high melody (each fades in on its own hash), shorter for a low one.
    float tower = step(0.88, h);
    if (gTone > 0.0) tower = max(tower, smoothstep(0.88 - 1.2 * gTone, 0.92 - 1.2 * gTone, h));
    tower *= 1.0 + 2.6 * min(gTone, 0.0);
    float height = ((0.8 + 3.2 * h) * (0.45 + 0.7 * band) * sBlockH + 2.5 * tower) * gStretch;
    // The kick's swell lifts the whole block as it passes (bounded in gHiMax).
    height += 1.1 * swellAt(length(centre - gEye.xz));
    float top = min(NC_GROUND + height, gCap);
    // Footprint at most 0.8 of the 1.0 half-cell (0.96 at SPACE's widest): the rest is street.
    vec2 hs = vec2(0.55 + 0.25 * hw, 0.55 + 0.25 * fract(hw * 7.13)) * sFoot;
    // The box runs one unit below the ground so there is no seam at its foot.
    float yc = 0.5 * (top + NC_GROUND - 1.0);
    float hy = 0.5 * (top - NC_GROUND + 1.0);
    float db = sdBox(vec3(f.x, p.y - yc, f.y), vec3(hs.x, hy, hs.y));

    vec2 af = abs(f);
    float toEdge = NC_CELL * 0.5 - max(af.x, af.y);
    float d = min(db, max(toEdge + 0.02, p.y - gHiMax));
    float dg = p.y - NC_GROUND;
    gMat = dg < db ? 1.0 : 0.0;
    d = min(d, dg);
    d = max(d, NC_BUBBLE - length(w - gEye));

    gTop = top;
    gBand = band;
    gH = h;
    gCentre = centre;
    gHalf = hs;
    return d;
}

/** mapField through lib_shell's hooks: exactly mapField(p) at rest, and mapField read once, in a loop the compiler cannot unroll. */
float mapFieldGrown(vec3 p) {
    shellStart3(p, SHELL_SPAWN, SHELL_FRACTAL, SHELL_FRONT, SHELL_BACK);
    float r = 0.0;
    for (int i = SHELL_FROM; i < SHELL_PASSES(7); i++) {
        if (shellPass3(i)) r = shellKeep3(i, mapField(shellAt3(i)));
    }
    return r;
}

/** The city as the shell sees it: spawn, fractal, front and back route through here (identity at rest). */
float map(vec3 p) {
    return mapFieldGrown(p);
}

vec3 normalAt(vec3 p, float eps) {
    vec2 k = vec2(1.0, -1.0);
    return normalize(k.xyy * map(p + k.xyy * eps) + k.yyx * map(p + k.yyx * eps)
                   + k.yxy * map(p + k.yxy * eps) + k.xxx * map(p + k.xxx * eps));
}

/** A firework round `c` (in rd.xy over rd.z) at age 0..1: thrown out, slowed by air, pulled down. */
vec3 burst(vec2 sp, vec2 c, float age, float seed) {
    if (age <= 0.0 || age >= 1.0 || length(sp - c + vec2(0.0, 0.07)) > 0.34) return vec3(0.0);
    float reach = 0.24 * (1.0 - exp(-4.0 * age));
    vec2 centre = c - vec2(0.0, 0.14 * age * age);
    float sum = 0.0;
    for (int i = 0; i < 16; i++) {
        float fi = float(i);
        float a = fi * 2.39996 + seed;
        vec2 dir = vec2(cos(a), sin(a)) * (0.45 + 0.55 * sqrt(hash11(fi + seed * 7.0)));
        vec2 q = sp - centre - dir * reach;
        float back = clamp(dot(-q, dir) / max(dot(dir, dir), 1e-4), 0.0, 0.05 * (1.0 - age));
        q += dir * back;
        sum += exp(-dot(q, q) * 26000.0) + 0.12 * exp(-dot(q, q) * 2500.0);
    }
    return pal(0.1 + 0.19 * seed + gTone) * sum * (1.0 - age) * (1.0 - age) * 1.5;
}

/** A firework each fourth bar, a volley of three as the drop's held surge falls, and the section's second moon. */
vec3 skyShow(vec3 rd) {
    if (rd.z <= 0.3 || rd.y <= 0.0) return vec3(0.0);
    vec2 sp = rd.xy / rd.z;
    float four = floor(gBar / 4.0);
    vec3 col = burst(sp, vec2(1.0 * hash11(four + 0.5) - 0.5, 0.26 + 0.2 * hash11(four + 8.0)), gBar - 4.0 * four, mod(four, 5.0));
    float surge = clamp(SND_HELD_SURGE, 0.0, 1.0);
    if (surge > 0.05) {
        for (int i = 0; i < 3; i++) {
            float fi = float(i);
            vec2 c = vec2(0.42 * (fi - 1.0) + 0.1 * hash11(fi + SND_CUT_COUNT), 0.3 + 0.14 * mod(fi, 2.0));
            col += burst(sp, c, clamp((1.0 - surge) * 1.3 - 0.12 * fi, 0.0, 1.0), fi + 1.0);
        }
    }
    vec2 mq = (sp - vec2(-0.62 + 0.3 * hash11(gSec + 4.0), 0.3 + 0.2 * hash11(gSec + 6.0))) / 0.028;
    float r = length(mq);
    float disc = 1.0 - smoothstep(0.92, 1.05, r);
    col += pal(0.15 + gTone) * disc * (0.35 + 0.45 * clamp(0.5 - 0.6 * mq.x, 0.0, 1.0));
    return col;
}

/** Night sky: a cold gradient, a thin glow band at glowY (in rd.y) and the moon above it. */
vec3 skyColour(vec3 rd, float glowY) {
    float y = rd.y;
    // The gradient itself stays put, so a drop moves the glow without
    // brightening the sky as a whole. Deep blue night, the palette only tints.
    vec3 night = mix(vec3(0.03, 0.05, 0.12), pal(0.6 + gTone) * 0.08, 0.35);
    vec3 col = mix(night * 2.2, night * 0.4, smoothstep(-0.03, 0.57, y));
    float by = (y - glowY) / 0.07;
    col += mix(pal(0.55 + gTone), vec3(0.4, 0.6, 1.0), 0.5) * 0.18 * exp(-by * by) * gGlow;

    // The moon: pale, unstriped, a little above the glow, mottled with maria.
    vec3 md = normalize(vec3(0.12, glowY + 0.26, 1.0));
    float r = sqrt(max(2.0 * (1.0 - dot(rd, md)), 0.0));
    float disc = 1.0 - smoothstep(sMoonR, sMoonR + 0.005, r);
    vec2 mq = (rd.xy - md.xy) * 24.0;
    float maria = 0.6 + 0.4 * sin(mq.x * 1.3 + 1.3) * sin(mq.y * 1.6 - 0.4);
    col += mix(vec3(0.95, 0.96, 1.0), pal(0.6), 0.12) * disc * (0.72 + 0.22 * maria);
    col += vec3(0.5, 0.6, 0.9) * 0.12 * (1.0 - smoothstep(0.1, 0.5, r));

    vec3 sp = rd * 150.0;
    float s = hashCell(ivec3(floor(sp)));
    float star = (1.0 - smoothstep(0.0, 0.3, length(fract(sp) - 0.5))) * step(0.99, s);
    col += vec3(0.7) * star * smoothstep(glowY + 0.15, glowY + 0.4, y);
    return col + skyShow(rd);
}

/** Light streaks on the level y = h: lanes `gap` apart along the axis `alongX` picks, both ways. */
vec3 traffic(vec3 ro, vec3 rd, float tMax, float h, float gap, bool alongX, float fill, float aa) {
    if (abs(rd.y) < 1e-4) return vec3(0.0);
    float t = (h - ro.y) / rd.y;
    if (t <= 0.0 || t > tMax || t > 60.0) return vec3(0.0);
    vec3 p = cityP(ro + rd * t);
    float across = alongX ? p.z : p.x;
    float along = alongX ? p.x : p.z;
    float lane = floor(across / gap + 0.5);
    float off = across - lane * gap;
    float id = mod(lane, NC_ZWRAP * NC_CELL / gap);
    // Keep to the right: two streams a lane, one each way.
    float way = off > 0.0 ? 1.0 : -1.0;
    float w = 0.05 + t * aa;
    float line = exp(-pow((abs(off) - 0.22) / w, 2.0)) * min(1.0, 0.09 / w);
    // 4096 cycles a uTime wrap over a car every 8 units: whole, so the wrap is invisible.
    float x = along / 8.0 - way * uTime * (4096.0 / 7100.0) * (hash11(id + 3.0) < 0.5 ? 1.0 : 2.0) + hash11(id * 3.0 + way);
    float car = floor(x);
    float there = step(1.0 - fill, hash11(mod(car, 128.0) + id * 17.0 + way * 5.0));
    float f = fract(x);
    float body = smoothstep(0.0, 0.45, f) * (1.0 - smoothstep(0.45, 0.5, f));
    if (way < 0.0) body = smoothstep(0.5, 0.55, f) * (1.0 - smoothstep(0.55, 1.0, f));
    vec3 lamp = way > 0.0 ? pal(0.02 + gTone) + vec3(0.25, 0.02, 0.02) : vec3(0.75, 0.85, 1.0);
    return lamp * line * body * there * exp(-t * 0.035) * 2.2;
}

/** The viaducts cross every 64 units along z; the nearest one ahead and its train, over col. */
vec3 maglev(vec3 col, vec3 ro, vec3 rd, float tMax, float aa) {
    if (rd.z <= 0.1) return col;
    float z = ro.z + mod(23.0 - ro.z, 64.0) + 5.0;
    float t = (z - ro.z) / rd.z;
    if (t > tMax) return col;
    vec3 p = ro + rd * t;
    float y = p.y - (NC_GROUND + 5.6);
    if (y < -5.0 || y > 1.3) return col;
    float w = t * aa;
    float haze = exp(-t * 0.02);
    // The viaduct: a lit deck on slim piers.
    float deck = 1.0 - smoothstep(0.1, 0.1 + w, abs(y));
    float pier = (1.0 - smoothstep(0.12, 0.12 + w, abs(fract(p.x / 7.0) - 0.5) * 7.0)) * step(y, 0.0);
    col = mix(col, vec3(0.02, 0.025, 0.06), max(deck, pier) * haze);
    col += pal(0.8 + gTone) * (exp(-abs(y - 0.1) / (0.03 + w)) * 0.5 + pier * 0.12) * haze;
    // Five cars, crossing the whole view and coming round again.
    float x = p.x - (mod(uTime * 9.0 + z, 90.0) - 45.0);
    if (abs(x) < 9.0 && y > 0.1) {
        float car = abs(fract(x / 3.6 + 0.5) - 0.5) * 3.6;
        // The end cars taper to a nose.
        float roof = 0.85 - 0.5 * smoothstep(7.2, 9.0, abs(x));
        float body = (1.0 - smoothstep(1.68, 1.68 + w, car)) * (1.0 - smoothstep(roof, roof + w, y));
        float win = step(0.4, y) * step(y, 0.65) * step(0.3, fract(x * 1.7)) * step(y, roof - 0.12);
        float run = 0.65 + 0.35 * sin(x * 0.7 - 6.2831853 * SND_BEAT_PHASE);
        vec3 shell_ = pal(0.6 + gTone) * 0.1 + pal(0.55 + gTone) * (exp(-abs(y - roof) * 22.0) + 0.6 * exp(-abs(y - 0.2) * 30.0));
        col = mix(col, mix(shell_, vec3(1.0, 0.9, 0.7) * run, win), body * haze);
    }
    return col;
}

/** The airship: a finned ellipsoid with a ten-band spectrum on its flank, crossing over 32 bars. */
vec3 airship(vec3 col, vec3 ro, vec3 rd, float tMax) {
    float a = 6.2831853 * gBar / 32.0;
    vec3 c = vec3(ro.x - 9.0 * cos(a), 2.6 + 0.35 * sin(a * 3.0), ro.z + 30.0 + 5.0 * sin(a));
    vec3 radii = vec3(4.6, 1.35, 1.35);
    vec3 o = (ro - c) / radii;
    vec3 v = rd / radii;
    float A = dot(v, v);
    float B = dot(o, v);
    float disc = B * B - A * (dot(o, o) - 1.0);
    float t = disc > 0.0 ? (-B - sqrt(disc)) / A : -1.0;
    // Tail fins and gondola: flat shapes in the plane through its axis.
    float tf = (c.z - ro.z) / max(rd.z, 0.1);
    vec2 q = (ro + rd * tf).xy - c.xy;
    float dir = sin(a) >= 0.0 ? 1.0 : -1.0;
    float tx = q.x * dir;
    float fin = step(-5.6, tx) * step(tx, -3.2) * step(abs(q.y), (-3.0 - tx) * 0.62);
    float gondola = step(abs(q.x), 1.1) * step(-1.75, q.y) * step(q.y, -1.2);
    if (tf > 0.0 && tf < tMax && (t < 0.0 || tf < t) && fin + gondola > 0.0) {
        col = vec3(0.02, 0.025, 0.06) + pal(0.75 + gTone) * (0.12 + 0.5 * gondola * step(0.5, fract(q.x * 2.0)));
    }
    if (t > 0.0 && t < tMax) {
        vec3 lp = ro + rd * t - c;
        vec3 n = normalize(lp / (radii * radii));
        float rim = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 2.0);
        vec3 hull = vec3(0.025, 0.03, 0.075) + vec3(0.12, 0.14, 0.24) * max(dot(n, normalize(vec3(0.2, 0.8, -0.4))), 0.0)
                  + pal(0.85 + gTone) * rim * 0.7;
        // The flank's screen: ten bars.
        vec2 sc = vec2(lp.x / 3.0 * 0.5 + 0.5, lp.y / 0.75 * 0.5 + 0.5);
        if (sc.x > 0.0 && sc.x < 1.0 && sc.y > 0.0 && sc.y < 1.0) {
            float cell = floor(sc.x * 10.0);
            float level = 0.08 + 0.9 * clamp(0.5 * sndEq((cell + 0.5) / 10.0), 0.0, 1.0);
            float lit = step(sc.y, level) * step(0.18, fract(sc.x * 10.0)) * step(0.3, fract(sc.y * 6.0));
            hull = mix(vec3(0.015, 0.02, 0.05), pal(0.1 + 0.07 * cell + gTone) * 1.1, lit);
        }
        // Running stripes along the belly and a slow nose lamp.
        hull += pal(0.55 + gTone) * exp(-abs(lp.y + 0.95) * 14.0) * step(0.45, fract(lp.x * 0.9 - dir * gBar * 2.0)) * 0.8;
        col = hull;
    }
    return col;
}

/** Four searchlights standing among the blocks ahead. */
vec3 searchlights(vec3 ro, vec3 rd, float tMax) {
    float build = clamp(SND_BUILD_UP, 0.0, 1.0);
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float side = mod(fi, 2.0) < 0.5 ? -1.0 : 1.0;
        float zr = mod(fi * 16.0 + 7.0 - ro.z, 64.0) + 6.0;
        vec3 foot = vec3(side * (5.0 + 3.0 * fi), NC_GROUND + 3.0, ro.z + zr);
        float swing = sin(6.2831853 * (gBar * (i < 2 ? 0.25 : 0.125) + 0.29 * fi));
        float lean = mix(0.65 * swing + 0.25 * clamp(SND_STEREO_PAN, -1.0, 1.0), -0.3 * side, build);
        vec3 axis = normalize(vec3(lean, 1.0, 0.18 * cos(gBar + fi * 2.0) * (1.0 - build)));
        // Closest approach of the view ray and the beam's line.
        vec3 w = ro - foot;
        float b = dot(rd, axis);
        float d = dot(rd, w);
        float e = dot(axis, w);
        float den = max(1.0 - b * b, 1e-3);
        float t = (b * e - d) / den;
        float h = (e - b * d) / den;
        if (t <= 0.0 || t > tMax || h <= 0.0 || h > 16.0) continue;
        float miss = length(w + rd * t - axis * h);
        float wide = 0.16 + 0.07 * h;
        sum += pal(0.2 + 0.2 * fi + gTone) * exp(-miss * miss / (wide * wide)) * (1.0 - h / 16.0) * smoothstep(70.0, 50.0, zr)
             * (0.36 + 0.2 * build);
    }
    return sum;
}

void main() {
    // ---- shape inputs: each normalized input mapped to its range, here only (see the header).
    sLit = shellMap(shellKnob(0), 0.1, 0.22, 0.4);
    sRows = shellMap(shellKnob(1), 1.4, 2.2, 3.4);
    gBend = shellMap(shellKnob(2), -1.0, 0.0, 1.0);
    gTone = shellMap(shellKnob(3), -0.3, 0.0, 0.3);
    gGlow = shellMap(shellKnob(4), 0.5, 1.0, 1.5);
    sBlockH = shellMap(shellKnob(4), 0.5, 1.0, 1.4);
    sFoot = shellMap(shellKnob(5), 1.2, 1.0, 0.7);
    sMoonR = shellMap(shellKnob(5), 0.12, 0.085, 0.06);
    float reach = shellMap(shellKnob(5), 0.8, 1.0, 1.2);
    bandLevels();
    gSec = floor(SND_SECTION_ID + 0.5);
    gTone += 0.11 * mod(gSec, 5.0);
    gBar = floor(SND_BAR_COUNT) + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0));
    gKickA = smoothstep(0.02, 0.5, kick);
    gFront = 2.0 + 34.0 * (1.0 - min(kick, 1.0));

    vec2 uv = view();
    float kPulse = clamp(uKnob[0], 0.0, 1.0) - 0.5;
    float kTexture = clamp(uKnob[1], 0.0, 1.0) - 0.5;
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    // Every z term tiles with a period dividing 1024, so this shift is
    // invisible and exact (power of two). Without it, far down the 8192
    // travel a highp z has ~0.001 of fraction left: every sample and the
    // finite-difference normals quantise into speckle.
    ro.z = mod(ro.z, NC_ZWRAP * NC_CELL);
    gEye = ro;
    // The grow hooks (lib_shell) open round this eye, in the rebased frame the world is read in.
    shellSetup3(ro, 3.0, 0.5 * NC_CELL, false);

    float swell = clamp(SND_INTENSITY, 0.0, 1.5);
    float energy = clamp(((SND_BASS_PRESENCE + SND_MID_PRESENCE + SND_TREBLE_PRESENCE) / 3.0), 0.0, 1.5);
    float drop = clamp(SND_HELD_SURGE, 0.0, 1.0);
    float snare = clamp(SND_SNARE_ENV, 0.0, 1.0);

    gStretch = 1.0 + 0.55 * drop;
    gCap = uCamPos.y - NC_CLEAR;
    gHiMax = min(NC_GROUND + NC_MAX_HEIGHT * gStretch * max(sBlockH, 1.0) + 1.1 * gKickA, gCap);
    float glowY = 0.02 + 0.16 * drop;

    // The roof the march gives up above, widened by lib_shell's slack while a grow hook is on (a layer
    // drawn in lifts the roofs toward the eye, children reach above them); exactly gHiMax + 0.1 at rest.
    float roofY = gHiMax + 0.1 + SHELL_SLACK(abs(gHiMax - ro.y));
    float t = 0.05;
    float hitT = -1.0;
    // What map() leaves at the hit, kept so the shading needs no extra map(pw) after the normal taps.
    float hitTop = 0.0;
    float hitBand = 0.0;
    float hitH = 0.0;
    vec2 hitCentre = vec2(0.0);
    vec2 hitHalf = vec2(0.0);
    float hitMat = 0.0;
    for (int i = 0; i < NC_MAX_STEPS; i++) {
        // uSteps is the user's Detail; this loop's own bound is the constant.
        if (float(i) >= uSteps) break;
        vec3 p = ro + rd * t;
        // Above every roof and climbing: nothing left to hit.
        if (rd.y >= 0.0 && p.y > roofY) break;
        float d = map(p);
        if (d < 0.0015 + 0.0008 * t) {
            hitT = t;
            hitTop = gTop;
            hitBand = gBand;
            hitH = gH;
            hitCentre = gCentre;
            hitHalf = gHalf;
            hitMat = gMat;
            break;
        }
        t += d * 0.95;
        if (t > NC_FAR * reach) break;
    }

    vec3 sky = skyColour(rd, glowY);
    vec3 col = sky;
    if (hitT > 0.0) {
        vec3 pw = ro + rd * hitT;
        vec3 n = normalAt(pw, max(0.0015, 0.001 * hitT));
        gTop = hitTop;
        gBand = hitBand;
        gH = hitH;
        gCentre = hitCentre;
        gHalf = hitHalf;
        gMat = hitMat;
        // The streets, edges and windows are drawn in the city's own (bent) frame.
        vec3 p = cityP(pw);
        float fres = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 3.0);
        // One pixel's width here, world units: detail finer than this settles on its average, not speckle.
        float px = hitT * 2.0 / (max(uCamFocal, 0.2) * uResolution.y);
        float far_ = smoothstep(0.04, 0.15, px);
        vec3 horizon = pal(0.92 + gTone) * 0.30;
        float hue = 0.55 + 0.35 * gH + gTone;

        if (gMat > 0.5) {
            // Streets: neon grid lines on the cell boundaries.
            vec2 g = abs(fract(p.xz / NC_CELL + 0.5) - 0.5) * NC_CELL;
            float w = (0.03 + 0.0025 * hitT) * (1.0 + kTexture);
            float line = (1.0 - smoothstep(0.0, w, min(g.x, g.y)));
            line = mix(line, w * 0.8, far_);
            col = pal(0.70 + gTone) * 0.02 + pal(0.85 + gTone) * line * 0.8 + horizon * fres * 0.3;
            float ring = swellAt(length(pw.xz - gEye.xz));
            col += pal(0.1 + gTone) * ring * (0.06 + line * 1.2);
        } else {
            vec3 L = normalize(vec3(0.3, 0.7, -0.6));
            vec3 facade = pal(hue + 0.6) * (0.035 + 0.05 * max(dot(n, L), 0.0)) + horizon * fres * 0.25;

            // Box edges are where two face distances are both near zero.
            vec3 lp = p - vec3(gCentre.x, 0.0, gCentre.y);
            float ex = gHalf.x - abs(lp.x);
            float ez = gHalf.y - abs(lp.z);
            float et = gTop - p.y;
            float second = max(min(ex, ez), min(max(ex, ez), et));
            float ew = (0.025 + 0.002 * hitT) * (1.0 + kTexture);
            float edge = (1.0 - smoothstep(0.0, max(ew, px), second)) * (1.0 - 0.88 * far_);

            // Windows on the side faces.
            float sideFace = 1.0 - step(0.5, n.y);
            float along = abs(n.x) > abs(n.z) ? p.z : p.x;
            vec2 wc = vec2(along * 3.0, p.y * sRows);
            vec2 wf = fract(wc);
            float shape = smoothstep(0.18, 0.26, wf.x) * (1.0 - smoothstep(0.74, 0.82, wf.x))
                        * smoothstep(0.25, 0.33, wf.y) * (1.0 - smoothstep(0.77, 0.85, wf.y));
            float wid = hashCell(ivec3(int(mod(floor(wc.x), NC_WINWRAP)), int(floor(wc.y)), int(gH * 4096.0)));
            float lit = step(wid, sLit + 0.35 * gBand);
            // A slow sweep keeps the lights moving in silence.
            float dist = length(pw.xz - gEye.xz);
            float sweep = 0.5 + 0.5 * sin(dist * 0.35 - uTime * 1.2 + gH * 6.0);
            // The snare ring: it starts under the eye and runs outward as the
            // envelope falls, lighting nearly every window it passes.
            float front = 3.0 + 42.0 * (1.0 - snare);
            float dr = (dist - front) / 3.5;
            float wave = snare * exp(-dr * dr) * step(wid, 0.9);
            vec3 win = pal(hue + 0.12) * lit * (0.45 + 0.45 * sweep)
                     + mix(pal(hue + 0.4), vec3(1.0), 0.35) * wave * 1.3;

            float cover = mix(shape, 0.3, smoothstep(0.08, 0.3, px));
            col = facade + mix(win, win * vec3(0.7) + facade, far_) * cover * sideFace + pal(hue) * edge * 1.1;
            // The roof of a lifted block catches the swell.
            col += pal(0.1 + gTone) * swellAt(length(gCentre - gEye.xz)) * (1.0 - sideFace) * 0.3;
        }
        col = mix(col, sky, 1.0 - exp(-hitT * 0.028 / reach));
    }

    // ---- the life over the blocks, in front of the march's hit.
    float tMax = hitT > 0.0 ? hitT : 1.0e4;
    float aa = 2.0 / (max(uCamFocal, 0.2) * uResolution.y);
    col = maglev(col, ro, rd, tMax, aa);
    col = airship(col, ro, rd, tMax);
    float fill = 0.2 + 0.55 * clamp(SND_BUSY, 0.0, 1.0);
    col += traffic(ro, rd, tMax + 0.1, NC_GROUND + 0.05, NC_CELL * 2.0, false, fill, aa);
    col += traffic(ro, rd, tMax, -2.6, 8.0, false, fill * 0.7, aa);
    col += traffic(ro, rd, tMax, -3.8, 16.0, true, fill, aa);
    col += searchlights(ro, rd, tMax);

    col *= 0.80 + 0.30 * swell + 0.08 * energy;
    col *= 0.72 + 0.28 * (1.0 - smoothstep(0.5, 2.2, length(uv)));
    fragColor = vec4(grade(col * (1.0 + 0.5 * kPulse)), 1.0);
}
