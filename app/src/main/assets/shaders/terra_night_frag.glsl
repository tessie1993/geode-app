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

// Terrain Night: the seed under the hills.
//
// Shape and family: an Apollonian lace body (sphere inversion in a repeated box) that is ball, octahedron, cube and star.
//
// By night the land looks like any land: dark rolling hills with a reef growing on them, an aurora, a carved moon. One
// of the hills is not a hill. It is the top of a great carved seed, and what this world does is one number, how far it
// has come up (gLift): the ground melts over it, lets it go, turns to glass under it, and it hangs before the moon and
// bursts into its eight corners round a lit heart, closes, and parts again. All the while its outline passes from
// shape to shape and the lace in it is cut from another place in the fold.
//
// One fractal runs through all of it (ntFold): cut by the height of the land it is the reef, a country of arches, towers
// and shells no two alike; rolled slowly through the moon it is the moon's carving; it is the seed's lace; and from
// inside it is the vault that comes out of the dark sky as the seed rises.
//
// ---- audio ------------------------------------------------------------------
//
//   melody   every ball of the fold has a note: seed, moon and reef light theirs (chroma)
//   kick     the seed swells and turns, light runs out through its lace, a ring runs out through ground and sky
//   snare    the corners jolt apart and sparks fly out along the axes
//   hats     the gilt seams glint, lamps and stars twinkle
//   bass     the swell in the ground, the fold's balls swelling into columns
//   mid      the lace opens and closes; the liquid swirls harder
//   treble   the aurora's height, band by band across the sky
//   build    bar by bar the seed rises, the ground starts to roll, the moon swells, the aurora is drawn into it, and
//            the seed is drawn out into a star
//   drop     it lets go of the ground and bursts, the reef sinks and the land goes to glass
//   section  other lamps are lit
//   bars     the eye goes round the seed; over sixty-four of them the night's hue leans and comes back
//
// ---- the style knobs --------------------------------------------------------
//
//   0 PULSE    Seed pulse     how hard the beat swells the seed and shakes the land
//   1 TEXTURE  Reef growth    a bare dark land to a tall reef folded into fine detail, moon and seed with it
//   2 FLOW     Ball to star   the seed's outline, from a round ball to a needled star
//   3 TONE     Inner glow     dark shapes by moonlight, or everything alight from inside
//   4 BUILD    Rising         asleep under the hills, or aloft before the moon, whatever the song does
//   5 SPACE    Moon size      a small far moon to one that fills the sky
//
// Speed is in uTime. Complexity (uMorph) and Fractal add folds. Chaos (uWarp, uTurbulence, uTwist) bends the hills
// (terraChaos). Energy (uIntensity) scales the reactions. Spawn, the layers and Life are lib_terra's grow on the land.
//
// Sky, land, reef and seed are all dipped in one liquid pattern (ntLiquid) that runs on across their edges.
//
// The fold is public mathematics (sphere inversion in a repeated box); the code is this file's own.

#define NT_MAX_STEPS 96
#define NT_FAR 34.0

float gLift;     // 0 asleep, 1 leaping, 2 aloft
bool gGrown;     // lib_grow is at work on the land
float gGlassy;   // how far the ground has become water
float gKick;
float gSnare;
float gHat;
float gBass;
float gSwell;
float gHue;
float gAlong;    // the song's own way, never jumping
float gMidA;
float gLoudN;
float gSize;     // the seed's radius
vec2 gForm;      // toward an octahedron, toward a cube
float gSpike;
float gSplit;
float gCage;     // 0 one star on the heart, 1 eight of them standing round it
float gLace;     // folds to a radius
float gSwirl;    // how hard the fold inverts
float gWork;     // its lace: 0 filaments, 1 standing mirrors
mat3 gTurn;
vec3 gHub;       // the seed's middle, eye-relative in x and z
float gOct;
float gTop;      // the ground's ceiling this frame
float gMelt;     // blend radius of ground and seed
float gGather;   // how far a build has come
float gCeil;     // the most the reef stands over the ground
float gDeep;     // folds, fractional
float gCoarse;   // how many of them are too fine to see here
float gTall;     // the reef's height
float gInk;      // how much of the light is the world's own

// ---- what the last map() call found
float gSkin;     // 0 ground .. 1 the seed
vec3 gQ;         // the seed's own space
float gHeart;    // 1 on its heart, 2 on a needle
float gLand;
float gReef;     // 1 on the reef
float gStand;    // which stand of it
vec3 gFrom;      // the eye
vec3 gEyeAt;     // the point asked for, from the eye
vec2 gTrap;      // its orbit traps

float ntSmin(float a, float b, float k, out float h) {
    h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

/**
 * Value noise on lib_terra's lattice and tile, its four corners hashed together from terms they share: the march
 * reads the ground at most of its steps, so this is a good part of the frame.
 */
float ntNoise(vec2 q) {
    vec2 i = floor(q);
    vec2 f = q - i;
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    vec4 c = mod(vec4(i, i + 1.0), TERRA_CELLS);
    c = fract(c * vec4(0.1193, 0.1427, 0.1193, 0.1427)) * vec4(43.1, 31.3, 43.1, 31.3) + 4.37;
    vec4 h = fract(c.xzxz * c.yyww * 0.6931 + c.xzxz * 0.271);
    vec2 r = mix(h.xz, h.yw, u.x);
    return mix(r.x, r.y, u.y);
}

float terraMap(vec2 xz) {
    vec2 w = terraChaos(terraWrap(xz));
    vec2 q = w * TERRA_FREQ;
    float n = ntNoise(q) * 0.76 + ntNoise(TERRA_OCT * q + 7.0) * 0.24;
    float fine = clamp(gOct - 2.0, 0.0, 3.0);
    if (fine > 0.0 && gGlassy < 0.9) n += 0.035 * fine * (ntNoise(w * 1.5 + 3.0) - 0.5);
    float hills = 2.5 * n * n * n + 0.5 * n;
    // Whole turns to the tile (64 and 32), so the roll of the ground meets itself.
    float roll = sin(w.y * TERRA_TAU * 64.0 / TERRA_PERIOD + w.x * 0.35 - terraTime() * 1.7)
               + 0.6 * sin(w.y * TERRA_TAU * 32.0 / TERRA_PERIOD - w.x * 0.8 - terraTime());
    return hills * (1.0 - 0.86 * gGlassy) + gSwell * (roll + 1.6) * 0.5;
}

//#include lib_terra_field

/**
 * The Apollonian fold, the one fold everything here is carved with: wrap space into a ball's box, turn it inside out
 * through the ball, again and again. Spheres stay spheres, so it is domes on domes and the arches between them. s from
 * about 1 (bubbles) to 1.4 (columns); gDeep is how many times, the last fading in. trap: x how near the orbit came to
 * a ball's middle, y to a mirror.
 */
float ntFold(vec3 z, float s, out vec2 trap) {
    float k = 1.0;
    float d = 1.0;
    trap = vec2(4.0);
    for (int i = 0; i < 6; i++) {
        float on = min(gDeep - gCoarse - float(i), 1.0);
        if (on <= 0.0) break;
        z -= 2.0 * floor(0.5 * z + 0.5);
        float r2 = max(dot(z, z), 1e-3);
        trap = min(trap, mix(trap, vec2(r2 + 0.10 * float(i), abs(z.x) + 0.08 * float(i)), on));
        float f = s / r2;
        z *= f;
        k *= f;
        d = mix(d, 0.25 * abs(z.y) / k, on);
    }
    return d;
}

/** The reef: that fold standing on a surface, q its point there (y the height), cut off at tall, at scale fit. */
float ntReef(vec3 q, float tall, float salt, float fit) {
    vec2 tr;
    float cut = q.y - tall;
    // Over its roof the roof itself is the distance; the fold is only asked for inside.
    if (tall < 0.03) return max(cut * 0.62, 0.0) + 0.25;
    if (cut > 0.04) return cut * 0.62 + 0.06;
    // Its balls swell into columns and back from place to place, and lean with the current.
    float s = 1.16 + 0.13 * sin(q.x * 0.7 + salt + 0.23 * terraTime()) + 0.05 * gBass;
    q.x += 0.12 * q.y * sin(q.z * 1.3 + terraTime() * 0.6);
    gCoarse = min(0.24 * max(length(gEyeAt) - 4.0, 0.0), gDeep - 2.0);
    float d = ntFold(q * fit + vec3(salt, 0.42, 0.0), s, tr) / fit;
    gCoarse = 0.0;
    d = max(d - 0.006, cut);
    if (d < 0.02) gTrap = tr;
    return d;
}

/**
 * The seed's own lace: the same fold set square on the seed's middle, so it is a figure and not a slice, drawn as the
 * filaments where two mirrors meet. trap: x as in ntFold, y which
 * turn of the fold it was drawn at.
 */
float ntLace(vec3 z, float s, out vec2 trap) {
    float k = 1.0;
    float d = 1e3;
    trap = vec2(4.0);
    for (int i = 0; i < 5; i++) {
        float on = min(gDeep + 0.35 - float(i), 1.0);
        if (on <= 0.0) break;
        z -= 2.0 * floor(0.5 * z + 0.5);
        float r2 = max(dot(z, z), 1e-3);
        trap.x = min(trap.x, mix(trap.x, r2 + 0.12 * float(i), on));
        float f = s / r2;
        z *= f;
        k *= f;
        // Worked one way it is tubes along the three edges and a bead where they cross; the other, the mirrors stand.
        vec3 a = z * z;
        float edge = sqrt(min(a.x + a.y, min(a.y + a.z, a.z + a.x))) - 0.12;
        float bead = 0.5 * (sqrt(r2) * f - 0.45);
        float wall = 0.5 * sqrt(min(a.x, min(a.y, a.z))) - 0.015;
        float here = mix(min(edge, bead), wall, gWork) / k;
        if (i > 0) {
            float was = d;
            d = mix(d, min(d, here), on);
            if (d < was - 1e-4) trap.y = float(i);
        }
    }
    return d;
}

/**
 * The seed: a ball of that lace round a lit heart. q is its own space, about unit size. Its outline is one field with
 * its own dials (gForm: ball, octahedron, cube), needles grow out of it along the axes (gSpike), and gSplit parts its
 * eight corners.
 */
float ntSeed(vec3 q) {
    vec3 b = abs(q);
    vec3 a = b - gSplit;
    float wide = 1.0 + 0.30 * gCage;
    float cutBy = -min(a.x, min(a.y, a.z));
    a = max(a, 0.0);
    float ball = length(a) - wide;
    float octa = (a.x + a.y + a.z - 1.42 * wide) * 0.577;
    float cube = length(max(a - 0.66 * wide, 0.0)) - 0.12;
    float hull = mix(mix(ball, octa, gForm.x), cube, gForm.y);
    if (gSplit > 0.004) hull = max(hull, cutBy);
    // Needles, fluted, turned down like something off a lathe.
    float m = max(b.x, max(b.y, b.z));
    float side = sqrt(max(dot(b, b) - m * m, 0.0));
    float u = m / (1.0 + 1.25 * gSpike);
    float pin = (side - (0.10 - 0.045 * gCage) * min(gSpike * 2.0, 1.0) * max(1.0 - u, 0.0) * (1.0 + 0.22 * cos(m * 17.0 - 2.0 * terraTime()))) * 0.7;
    pin = max(pin, m - 1.0 - 1.25 * gSpike);
    float heart = max((b.x + b.y + b.z) * 0.577 - 0.24 * (1.0 + 0.15 * gKick), m - 0.33);
    float d = min(heart, pin);
    gHeart = heart < pin ? 1.0 : 2.0;
    if (hull > 0.10) return min(d, hull);
    vec2 tr;
    float lace = max(hull, ntLace(a * gLace - gCage, gSwirl, tr) / gLace * 0.88);
    if (lace < d) {
        d = lace;
        gHeart = 0.0;
        gTrap = tr;
    }
    return d;
}

float ntMap(vec3 p) {
    gEyeAt = p - gFrom;
    vec3 c = p - gHub;
    c = gTurn * c;
    float bound = length(c) - gSize * (1.10 + 0.40 * max(max(gForm.x, gForm.y), gCage) + 1.1 * gSpike + 1.2 * gSplit);
    float d = max(bound, 0.0) + 0.25;
    gReef = 0.0;
    if (bound < 0.25) d = ntSeed(c / gSize) * gSize * 0.80;
    gQ = c / gSize;
    gSkin = 1.0;
    gLand = 1e3;
    if (p.y < gTop + max(gMelt, 0.7)) {
        vec2 xz = p.xz + uCamPos.xz;
        // terraField is the map times the relief until a grow control wakes; the map alone skips its birth loop.
        float land = gGrown ? terraField(xz) : gTerraRelief * terraMap(xz);
        // The kick's ring, out through the ground from under the seed.
        land += 0.34 * terraShock(length(p.xz - gHub.xz), gKick, 11.0, 0.9);
        gLand = land;
        float g = (p.y - land) * 0.62 / (0.6 + 0.4 * terraChaosLip());
        float h;
        float wood = 1e3;
        float up = p.y - land;
        // Past this the haze has it, and it would only be specks.
        float off = length(p.xz - gFrom.xz);
        if (gGlassy < 0.95 && off < 10.5 && min(up - gCeil, g) < d) {
            wood = max(up - gCeil, 0.0) + 0.10;
            if (wood < 0.30) {
                // It grows in groves, towers and parasols in the heart and shells at the edge, and sinks as the ground
                // turns to water. The seed keeps its own ground clear.
                vec2 w = terraWrap(xz);
                float bend = ntNoise(w * 0.375 + 50.0);
                float stand = ntNoise(w * 0.5 + 21.0);
                vec2 lane = p.xz - gHub.xz;
                float grove = smoothstep(0.40, 0.68, ntNoise(w * 0.375 + 80.0)) * (1.0 - 0.85 * exp(-dot(lane, lane) * 0.075));
                float size = (2.6 * grove * (0.62 + 0.9 * stand) + 0.04) * smoothstep(0.10, 0.45, land + 0.5 * grove) * smoothstep(2.2, 4.4, off) * smoothstep(10.0, 6.0, off) * (1.0 - gGlassy);
                // The fold repeats; the ground it stands on is bent so that no two stands ever cut it alike.
                vec2 at = w + 3.4 * vec2(bend, stand) + 0.35 * up * vec2(stand - 0.5, bend - 0.5);
                gStand = stand + bend;
                wood = ntReef(vec3(at.x, up * (0.75 + 0.6 * bend), at.y), min(size * gTall - 0.30, gCeil), 3.0, 1.05) * 0.95;
            }
        }
        d = ntSmin(d, g, gMelt, h);
        gSkin = h;
        if (wood < d) {
            d = wood;
            gReef = 1.0;
        }
    } else {
        d = min(d, p.y - gTop);
    }
    return d;
}

vec3 ntNormal(vec3 p, float e) {
    vec3 n = vec3(0.0);
    for (int i = min(int(uSpawn), 0); i < 4; i++) {
        vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
        n += k * ntMap(p + k * e);
    }
    return normalize(n);
}

// ---- colour -----------------------------------------------------------------

/** The palette as ink: deep and saturated, so the night stays dark between lights. */
vec3 ntInk(float t) {
    vec3 c = clamp(terraPal(gHue + t), 0.0, 1.0);
    return c * c * 0.95 + 0.015;
}

/**
 * The one liquid everything here is dipped in: a warp fed by a warp, in bands. p is the place on the screen, bent by
 * whatever surface is there; the bend dies at a silhouette, so the bands run on from the subject into the world
 * behind it. a is how much of the light it lets by, light bands to dark. Mirrored for a while, then not.
 */
vec4 ntLiquid(vec2 p) {
    float t = terraTime() * 0.55;
    float fold = smoothstep(0.1, 0.8, sin(gAlong * 0.8 + 0.6));
    p.x = mix(p.x, sqrt(p.x * p.x + 0.01), fold);
    vec2 q = p * 1.5 + 0.60 * sin(p.yx * vec2(2.6, 2.1) + vec2(t * 0.7, -t * 0.5));
    q += (0.45 + 0.35 * gMidA) * sin(q.yx * vec2(2.3, 3.1) + vec2(-t * 0.6, t * 0.8) + 1.7);
    q += 0.22 * sin(q.yx * 4.7 + t);
    float v = sin(q.x * 1.9 + t * 0.4) + sin(q.y * 2.3 - t * 0.5) + 0.8 * sin(length(q) * 2.6 - t - 1.8 * gKick);
    float fine = 0.5 + 0.5 * cos(v * 11.0);
    float broad = 0.5 + 0.5 * cos(v * 2.4 + 1.0);
    vec3 c = ntInk(0.20 + 0.17 * v + 0.10 * broad);
    float a = (0.30 + 0.70 * broad) * (0.45 + 0.55 * smoothstep(0.15, 0.75, fine));
    // An oil sheen in the dark seams.
    c += ntInk(0.62 + 0.17 * v) * pow(1.0 - fine, 6.0) * 0.5;
    return vec4(c, a);
}

vec3 gMoonDir;
float gMoonR;

/** The moon: an engraved coin, its craters rings that slowly turn through one another. a is coverage. */
vec4 ntMoon(vec3 rd) {
    vec3 ex = normalize(cross(vec3(0.0, 1.0, 0.0), gMoonDir));
    vec3 ey = cross(gMoonDir, ex);
    vec2 e = vec2(dot(rd, ex), dot(rd, ey)) / gMoonR;
    float r = length(e);
    if (r > 1.0 || dot(rd, gMoonDir) < 0.0) return vec4(0.0);
    // Carved with the same fold, a slice of it that rolls slowly through: seas and craters are its balls, and the
    // lines between them are inlaid.
    float t = terraTime() * 0.05 + 0.9;
    float bulge = sqrt(max(1.0 - r * r, 0.0));
    vec3 m = vec3(0.86 * e.x + 0.51 * e.y, -0.51 * e.x + 0.86 * e.y, -bulge);
    m.xz = mat2(cos(t), sin(t), -sin(t), cos(t)) * m.xz;
    vec2 tr;
    float d = ntFold(m * (1.90 + 0.12 * sin(t * 3.1)) + vec3(0.0, 0.35 * sin(t * 2.0), 1.0), 1.12 + 0.10 * sin(t * 2.6), tr);
    float aa = clamp(0.002 / gMoonR, 0.004, 0.2);
    float px = 0.0030 / gMoonR;
    // Not along the fold's own floor, which would belt the moon.
    float belt = m.y * (1.90 + 0.12 * sin(t * 3.1)) + 0.35 * sin(t * 2.0);
    float open = smoothstep(0.02, 0.35, abs(belt - 2.0 * floor(0.5 * belt + 0.5)));
    vec3 stone = mix(vec3(1.0, 0.93, 0.80), ntInk(0.93) + 0.35, 0.30);
    // Coloured by the mirrors it passes, never by its balls, which would ring it like targets.
    float calm = smoothstep(0.10, 0.55, tr.x);
    tr.y = mix(0.45, tr.y, calm);
    float k = clamp(0.75 * tr.y + 0.22 * (e.y - 0.6 * e.x) + 0.35, 0.0, 1.2);
    vec3 c = mix(ntInk(0.10 + 0.55 * k) * 1.1 + 0.10, stone, 0.45 + 0.40 * cos(tr.y * 11.0 + 7.0 * k - 2.0 * t));
    float line = 1.0 - smoothstep(0.006, 0.012 + px, d);
    c = mix(c, ntInk(0.50 + 0.5 * tr.y) * 1.5 + 0.25, line * open * calm * 0.8 / (1.0 + 20.0 * px));
    // A note lights the balls it belongs to.
    float note = sndChroma(floor(clamp(k, 0.0, 0.999) * 12.0));
    c += ntInk(0.05 + 0.8 * k) * note * note * 0.45 * gInk;
    c *= 0.40 + 0.46 * bulge;
    return vec4(c, 1.0 - smoothstep(1.0 - aa, 1.0, r));
}

/** Aurora: three hung curtains, each hem a wandering line, each ray a pleat; the spectrum pulls them tall. */
vec3 ntAurora(vec3 rd) {
    if (rd.y < -0.02) return vec3(0.0);
    float t = terraTime();
    vec2 s = vec2(rd.x, rd.y) / (max(rd.z, 0.0) + 0.55);
    // In a build the curtains are drawn in toward the moon.
    vec2 m = vec2(gMoonDir.x, gMoonDir.y) / (gMoonDir.z + 0.55);
    float pull = 0.75 * gGather * exp(-3.0 * length(s - m));
    s = mix(s, m, pull);
    vec3 c = vec3(0.0);
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        float x = s.x * (1.6 + 0.5 * k) + 0.45 * sin(s.x * 2.3 + t * (0.13 + 0.05 * k) + k * 1.9) + k * 3.7;
        float fold = sin(x * 5.0 + 1.4 * sin(x * 2.1 - t * 0.21) + t * 0.17);
        float hem = 0.12 + 0.12 * k + 0.07 * sin(x * 2.0 - t * 0.19) + 0.035 * fold;
        float tall = 0.20 + 0.26 * sndSpectrum(0.12 + 0.22 * k + 0.18 * abs(s.x));
        float y = (s.y - hem) / tall;
        float pleat = (0.30 + 0.70 * sqr(0.5 + 0.5 * sin(x * 31.0 + 6.0 * fold))) * (0.55 + 0.45 * sin(x * 11.0 - 3.0 * fold)) * (0.75 + 0.25 * fold) + 0.12;
        float body = smoothstep(-0.10, 0.06, y) * (0.35 * exp(-5.0 * max(y, 0.0)) + 0.85 * exp(-1.1 * max(y, 0.0)));
        c += ntInk(0.60 - 0.13 * k - 0.16 * clamp(y, 0.0, 2.0)) * body * pleat * (0.62 - 0.12 * k);
    }
    return c * gTerraEmit * (0.55 + 0.55 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2));
}

vec3 ntSky(vec3 rd, bool full) {
    float h = clamp(rd.y, 0.0, 1.0);
    vec3 c = mix(ntInk(0.18) * 0.30 + ntInk(0.36) * 0.20, ntInk(0.31) * 0.055, pow(h, 0.42));
    c += ntAurora(rd);
    vec4 m = ntMoon(rd);
    float off = acos(clamp(dot(rd, gMoonDir), -1.0, 1.0)) / gMoonR;
    // Its halo: soft light and a set of fine rings that open out on the kick.
    c += (ntInk(0.95) * 0.5 + 0.1) * exp(-1.5 * max(off - 1.0, 0.0)) * (0.35 + 0.25 * min(gLift, 1.0)) * (1.0 - m.a) * gTerraGlow;
    float ring = pow(0.5 + 0.5 * cos((off - 1.0) * 15.0 - 5.0 * gKick), 12.0);
    c += ntInk(0.08 + 0.12 * off) * ring * exp(-1.1 * max(off - 1.0, 0.0)) * 0.35 * min(gLift, 1.0) * (1.0 - m.a);
    // The vault: the fold again, seen from inside, coming out of the dark as the seed rises.
    if (rd.y > -0.05) {
        vec2 tr;
        float vt = terraTime() * 0.017;
        float vd = ntFold(rd * 1.35 + vec3(0.2, 0.5 + vt, 1.0 + 0.3 * sin(vt * 2.0)), 1.18 + 0.08 * sin(vt * 5.0), tr);
        float web = exp(-vd * 95.0) + 0.35 * exp(-vd * 22.0);
        c += ntInk(0.45 + 0.75 * tr.x + 0.1 * tr.y) * web * (0.10 + 0.42 * min(gLift, 1.0) * min(gLift, 1.0)) * gInk * (1.0 - m.a) * smoothstep(-0.05, 0.25, rd.y);
    }
    if (full) c += terraStars(rd, 0.02) * (1.0 - m.a) * (0.5 + 0.5 * h);
    return mix(c, m.rgb, m.a);
}

/** Lights scattered on a surface: cells of q, a share of them lit, each with its own pitch. */
vec3 ntLamps(vec2 q, float share, float size) {
    vec2 i = floor(q);
    float h = terraHash(i + floor(gSong.sectionSeed * 61.0));
    if (h > share) return vec3(0.0);
    vec2 o = q - i - 0.3 - 0.4 * vec2(fract(h * 91.0), fract(h * 173.0));
    float d = length(o) / size;
    float pc = floor(fract(h * 57.0) * 12.0);
    float on = 0.35 + 0.9 * sndChroma(pc) + 0.7 * gHat * step(0.5, fract(h * 23.0 + SND_ONSET_COUNT * 0.381));
    return mix(vec3(1.0, 0.72, 0.34), ntInk(0.88 + 0.25 * fract(h * 31.0)) * 1.6, 0.4) * (exp(-d * d * 1.2) + 0.12 * exp(-d * 0.8)) * on;
}

/** The seed's surface at its own point q: each ball of the fold an ink and a note, gilt seams, the heart alight. */
void ntHide(vec3 q, vec2 trap, float heart, float fre, float aa, out vec3 base, out vec3 emit) {
    float r = length(q);
    float k = clamp(trap.x, 0.0, 1.3);
    float n12 = floor(mod(k * 9.0 + r * 5.0, 12.0));
    float note = sndChroma(n12);
    vec3 own = ntInk(0.05 + 0.85 * k + 0.40 * r + 0.13 * trap.y - 0.05 * terraTime());
    base = own * 0.9 + 0.04;
    emit = own * gInk * (0.10 + 1.0 * note * note + 0.45 * fre);
    // The coarse ribs are gilt, the fine ones ink.
    float rib = smoothstep(2.5, 0.5, trap.y);
    base = mix(base, vec3(1.0, 0.72, 0.34) * 0.7, 0.6 * rib);
    emit += mix(vec3(1.0, 0.78, 0.40), ntInk(0.42 + r), 0.5) * (0.10 + 0.5 * gHat * (1.0 - rib)) * gInk;
    // The heart lights the lace from inside; the kick's light runs outward through it.
    emit += ntInk(0.92 + 0.10 * r) * exp(-3.0 * max(r - 0.42, 0.0)) * (0.35 + 0.6 * gKick) * gInk;
    float run = (r - (1.0 - min(gKick, 1.0)) * 2.4) * 5.0;
    emit += (ntInk(0.45) + 0.05) * exp(-run * run) * min(gKick, 1.0) * 0.6;
    if (heart > 1.5) {
        base = vec3(1.0, 0.74, 0.36) * 0.75;
        emit = ntInk(0.30 + 0.35 * r - 0.1 * terraTime()) * (0.25 + 0.8 * fre + 0.5 * gSnare) * gInk;
    } else if (heart > 0.5) {
        float v = sin(q.x * 9.0 + 2.0 * sin(q.y * 7.0 + terraTime())) + sin(q.z * 8.0 - terraTime() * 1.3);
        base = ntInk(0.90 + 0.10 * v);
        emit = base * (0.55 + 0.35 * gLoudN);
    }
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t = terraTime();
    float en = min(terraEnergy(), 1.5);
    gKick = clamp(sndShaped(SND_KICK_ENV) * en, 0.0, 1.0);
    gSnare = clamp(sndShaped(SND_SNARE_ENV) * en, 0.0, 1.0);
    gHat = clamp(sndShaped(SND_HAT_ENV) * en, 0.0, 1.0);
    gBass = clamp(0.5 * sndLevel(SND_BASS_ATT) + 0.5 * SND_BASS_PRESENCE, 0.0, 1.2);
    float pulse = 2.0 * terraKnobN(0) * (0.4 + 1.2 * terraKnobN(0));
    gKick = min(gKick * pulse, 2.0);
    float mid = clamp(0.5 * sndLevel(SND_MID_ATT) + 0.5 * SND_MID_PRESENCE, 0.0, 1.0);

    // The build is climbed by its bars, not by SND_BUILD_UP, which is full within a second: climb rises for as long as
    // the build lasts and never quite ends, and the drop starts from about where any build leaves it. What the world
    // and the eye do over the whole song turns on gSong.bars (along), which runs on through every change of section.
    float bars = SND_SECTION_BARS + SND_BAR_PHASE;
    float state = floor(SND_SECTION_STATE + 0.5);
    float climb = 1.0 - exp(-SND_CLIMB / 2.6);
    // Half of it plain time: the bar clock hurries when the tempo tracker catches up, and the eye must not.
    float along = 0.45 * gSong.bars + 0.28 * terraTime();
    gAlong = along;
    gMidA = mid;
    // How far up it is.
    float breathe = 0.62 + 0.09 * sin(along * 0.6 - 0.9);
    float lift = mix(breathe, 0.875, smoothstep(0.0, 0.88, climb));
    float aloft = 0.0;
    lift = mix(lift, 1.0, SND_IN_DROP);
    aloft = SND_IN_DROP * (state == 3.0 ? smoothstep(0.7, 3.0, bars) : 1.0);
    float breach = 2.0 * terraKnobN(4) - 1.0;
    lift = breach < 0.0 ? mix(lift, 0.34, -breach) : mix(lift, 1.0, min(breach * 1.6, 1.0));
    aloft = breach < 0.0 ? aloft * (1.0 + breach) : mix(aloft, 1.0, smoothstep(0.5, 1.0, breach));
    gDeep = clamp(3.6 + 3.4 * (terraKnobN(1) - 0.5) + 1.0 * clamp(uMorph, 0.0, 1.0) + 0.6 * clamp(uFractal, 0.0, 1.0), 2.0, 6.0);
    gTall = 0.35 + 1.3 * terraKnobN(1);
    gInk = 1.5 * terraKnobN(3) * terraKnobN(3) + 1.25 * terraKnobN(3);
    gLift = lift + aloft;
    gGather = climb;
    gGrown = !growIdle() || uLife > 0.0;
    gGlassy = smoothstep(0.88, 0.99, lift);
    float awake = smoothstep(0.58, 1.0, lift);
    // The eye goes round the seed, and up and down over the reef.
    float az = 0.62 * sin(along * 0.55 - 1.0) * (1.0 - 0.6 * aloft);
    float crane = 0.5 + 0.5 * sin(along * 0.62 + 2.6);

    gOct = terraOctaves(3.0);
    gSwell = 0.10 + 0.26 * gBass * min(en, 1.2) * mix(0.8, 0.45, gGlassy) + 0.30 * smoothstep(0.66, 0.86, lift) * (1.0 - gGlassy);
    gTop = gTerraRelief * (2.9 * (1.0 - 0.86 * gGlassy) + gSwell * 1.6) + 0.36 * gKick + (gGrown ? 1.2 : 0.0);
    gCeil = 1.30 * min(0.4 + 0.6 * gTall, 1.35) * (1.0 - gGlassy);
    gTop += max(gCeil - 0.5, 0.0);
    gMelt = mix(1.0, 0.20, smoothstep(0.48, 0.80, lift));
    gLoudN = clamp(SND_LEVEL, 0.0, 1.5);
    // The seed's outline goes from shape to shape on its own long clock; the build draws it out into a star.
    float shape = along * 0.5 + 0.4;
    float knob = 2.0 * terraKnobN(2) - 1.0;
    gForm = vec2(smoothstep(-0.2, 0.7, sin(shape)), smoothstep(0.1, 0.8, sin(shape * 0.73 + 3.6)));
    gForm = mix(gForm, vec2(0.0), abs(knob));
    float drop = SND_IN_DROP;
    gSpike = clamp(0.95 * smoothstep(0.45, 0.85, gGather) + 0.5 * drop * (0.5 + 0.5 * sin(along * 1.3)) + 0.9 * max(knob, 0.0) - max(-knob, 0.0) + 0.10 * gKick, 0.0, 1.4);
    // It bursts into its eight corners, and they come back and part again.
    gSplit = drop * (0.13 + 0.12 * cos(along * 1.7)) + 0.05 * gSnare;
    // The lace opens from a ball of standing mirrors to filaments and closes again; a build draws it all out to
    // filaments, and at the drop the fold slides half a cell: the one star on the heart is eight standing round it.
    gWork = smoothstep(-0.1, 0.9, sin(along * 0.66 + 0.2)) * (1.0 - smoothstep(0.1, 0.6, gGather)) * (1.0 - 0.7 * drop);
    gWork = mix(gWork, knob < 0.0 ? 1.0 : 0.0, abs(knob));
    gLace = 1.0 + 0.16 * (0.5 + 0.5 * sin(along * 0.43)) + 0.30 * smoothstep(0.5, 0.9, gGather) + drop * (0.42 + 0.22 * sin(along * 0.52));
    gCage = drop;
    gSwirl = 1.10 + 0.10 * sin(along * 0.51) + 0.14 * gGather * (1.0 - drop) + 0.10 * (mid - 0.4) + 0.05 * gBass;
    float a1 = along * 0.62 + 0.10 * gKick;
    float a2 = 0.55 + 0.45 * sin(along * 0.37);
    mat3 ry = mat3(cos(a1), 0.0, -sin(a1), 0.0, 1.0, 0.0, sin(a1), 0.0, cos(a1));
    mat3 rx = mat3(1.0, 0.0, 0.0, 0.0, cos(a2), sin(a2), 0.0, -sin(a2), cos(a2));
    gTurn = rx * ry;
    gHue = 0.10 * gGather + 0.05 * sin(t * 0.027) - 0.06 * gSong.evolve;

    float narrow = min(uSceneView.x, 1.0);
    gSize = mix(2.0, 2.45, smoothstep(0.45, 1.0, narrow)) * (1.0 + 0.05 * gKick + 0.10 * gGather);
    // Asleep it is a hill among hills; it comes up through the ground, and at the drop it lets go of it.
    gHub = vec3(0.0, mix(mix(-1.6, 3.3, smoothstep(0.30, 1.0, lift)), 4.7, aloft), 8.4 + 0.8 * aloft);

    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    ro = vec3(0.0, (2.9 + 0.25 * ro.y + 0.12 * sin(t * 0.17)) * gTerraSteep + 0.3 * gSwell, 0.0);
    float tip = mix(0.07, -0.03, awake) - 0.20 * aloft - 0.10 * (1.0 - narrow);
    rd.yz = mat2(cos(tip), sin(tip), -sin(tip), cos(tip)) * rd.yz;
    ro.y += 1.25 * crane * (1.0 - 0.5 * gGlassy);
    vec2 ar = vec2(cos(az), sin(az));
    float dolly = gHub.z * (1.0 - 0.20 * gGather);
    ro.xz = gHub.xz + dolly * vec2(-ar.y, -ar.x);
    float dip = -0.08 * crane * (1.0 - 0.6 * gGlassy);
    rd.yz = mat2(cos(dip), sin(dip), -sin(dip), cos(dip)) * rd.yz;
    float bank = 0.13 * sin(along * 0.55 + 0.4);
    rd.xy = mat2(cos(bank), sin(bank), -sin(bank), cos(bank)) * rd.xy;
    rd.xz = vec2(ar.x * rd.x + ar.y * rd.z, -ar.y * rd.x + ar.x * rd.z);
    gFrom = ro;
    growEye(vec3(uCamPos.x + ro.x, ro.y, uCamPos.z + ro.z));

    gMoonR = mix(0.085, 0.36 * mix(narrow, 1.0, 0.22), awake * awake) * (1.0 + 0.03 * gKick) * exp(1.35 * (terraKnobN(5) - 0.5));
    gMoonDir = normalize(mix(vec3(0.24 * narrow + 0.02, 0.36, 1.0), vec3(0.0, 0.25, 1.0), awake));
    gMoonDir.xz = vec2(cos(az * 0.85) * gMoonDir.x + sin(az * 0.85) * gMoonDir.z, -sin(az * 0.85) * gMoonDir.x + cos(az * 0.85) * gMoonDir.z);

    // The march: ground under its ceiling, the seed inside its bound.
    float tt = 0.0;
    float hitT = -1.0;
    float used = 0.0;
    float glow = 0.0;
    float reachTop = gHub.y + gSize * (1.6 + 1.1 * gSpike + 1.2 * gSplit);
    float far = rd.y > 0.0 ? min(NT_FAR, max(reachTop, gTop) > ro.y ? (max(reachTop, gTop) - ro.y) / rd.y : 0.0) : NT_FAR;
    for (int i = 0; i < NT_MAX_STEPS; i++) {
        if (float(i) >= uSteps || tt > far) break;
        used = float(i);
        float d = ntMap(ro + rd * tt);
        if (hitT > 0.0) break;
        if (d < 0.0022 * tt + 0.001) {
            hitT = tt + d;
            tt = hitT;
            continue;
        }
        glow += gSkin * exp(-9.0 * d) * min(d, 0.3);
        tt += max(d * (1.0 + 0.012 * tt), 0.006 + 0.0045 * tt);
    }
    if (hitT < 0.0 && tt < far) hitT = tt;
    vec3 p = ro + rd * hitT;
    vec3 q = gQ;
    float heart = gHeart;
    float skin = smoothstep(0.25, 0.75, gSkin);
    float land = gLand;
    float tree = gReef;
    vec2 trap = gTrap;
    float stand = gStand;
    vec3 n = vec3(0.0);
    if (hitT > 0.0) n = ntNormal(p, 0.0016 * hitT + 0.004);
    float ndv = clamp(dot(n, -rd), 0.0, 1.0);
    vec2 xz = p.xz + uCamPos.xz;

    // The sky is read once: behind, or where the ground is water, in its mirror. What stands before it hides it.
    vec3 look = rd;
    bool water = hitT > 0.0 && gGlassy > 0.01;
    if (water) {
        vec2 rp = terraWrap(xz) * 2.0;
        vec2 chop = vec2(terraNoise(rp + t * 0.35), terraNoise(rp.yx - t * 0.3 + 7.0)) - 0.5;
        look = reflect(rd, normalize(n + 0.20 / (1.0 + 0.10 * hitT) * vec3(chop.x, 0.0, chop.y)));
        look.y = abs(look.y) + 0.02;
    }
    vec3 sky = vec3(0.0);
    if (water || hitT <= 0.0) sky = ntSky(look, hitT < 0.0);
    vec3 pool = sky;
    // The night itself is liquid: the sky's bands run down into the land and over the seed. Read for what is behind,
    // and once more for what is hit, bent by the form.
    vec4 back = vec4(0.0);
    vec4 wet = vec4(0.0);
    for (int i = 0; i < (hitT > 0.0 ? 2 : 1); i++) {
        vec4 w = ntLiquid(i < 1 ? uv : uv + (skin > 0.5 ? 0.5 : 0.28) * n.xy * ndv * ndv);
        if (i < 1) back = w;
        else wet = w;
    }
    float clear = smoothstep(0.98, 1.10, acos(clamp(dot(rd, gMoonDir), -1.0, 1.0)) / gMoonR);
    sky += back.rgb * back.a * (0.16 + 0.22 * gInk) * clear;
    vec3 col = sky;
    if (hitT > 0.0) {
        float fre = pow(1.0 - ndv, 3.0);
        float dif = clamp(0.35 + 0.65 * dot(n, normalize(gMoonDir + vec3(0.0, 0.3, -0.5))), 0.0, 1.0);
        float aa = hitT * 0.0022 / (ndv + 0.2);

        // Ground: ink hills combed with lines of light that follow the lie of the land, lamps in the folds.
        vec3 gb = mix(ntInk(0.24) * 0.20, ntInk(0.40) * 0.12, clamp(land * 0.6, 0.0, 1.0));
        // The ground is thin: stars show through the hillsides, sliding under the surface as the flight passes.
        vec3 ge = vec3(0.0);
        vec3 sp = vec3(xz, land).xzy * 5.0 + rd * 1.5;
        vec3 sc = floor(sp);
        float sh = terraHash3(vec3(sc.xy, mod(sc.z, 512.0)));
        float sd = length(sp - sc - 0.5);
        ge += step(0.80, sh) * exp(-sd * sd * (30.0 / (1.0 + 60.0 * aa))) * (0.35 + gHat * fract(sh * 57.0)) * mix(vec3(0.8, 0.9, 1.0), ntInk(0.4 + sh), 0.6) * (1.0 - gGlassy);
        // A tide of light combed along the slopes, rolling with the bass.
        float tide = 0.5 + 0.5 * sin(land * 5.0 + 1.5 * ntNoise(terraWrap(xz) * 0.5) * 2.0 - t * 0.8);
        ge += ntInk(0.50 - 0.16 * tide) * pow(tide, 5.0) * (0.10 + 0.32 * gBass) * (1.0 - 0.6 * gGlassy);
        ge += ntLamps(terraWrap(xz) * 3.0, 0.42 * (1.0 - gGlassy), 0.10 + aa * 2.5) * smoothstep(0.55, 0.30, land) * smoothstep(0.45, 0.7, ntNoise(terraWrap(xz) * 0.5 + 60.0));
        float ringAt = terraShock(length(p.xz - gHub.xz), gKick, 11.0, 0.9);
        ge += (ntInk(0.44) + 0.05) * max(ringAt - 0.15, 0.0) * 0.55;
        if (water) ge += pool * gGlassy * (0.22 + 0.7 * fre);

        gb = mix(gb, wet.rgb * wet.a * 0.55, 0.7);
        ge += wet.rgb * wet.a * (0.06 + 0.16 * gInk) * (1.0 - 0.35 * gGlassy);
        vec3 hb;
        vec3 he;
        ntHide(q, trap, heart, fre, aa, hb, he);
        hb = mix(hb, wet.rgb * (0.25 + 0.9 * wet.a), 0.40 * (1.0 - min(heart, 1.0)));
        he += wet.rgb * wet.a * 0.20 * gInk;
        vec3 base = mix(gb, hb, skin);
        vec3 emit = mix(ge, he, skin);
        if (tree > 0.5) {
            // Reef: each ball of the fold its own ink and its own note, gilt where the orbit grazes a mirror.
            float k = clamp(trap.x, 0.0, 1.3);
            float note = sndChroma(floor(mod(k * 14.0 + 0.7 * land, 12.0)));
            vec3 own = ntInk(0.06 + 0.60 * k + 0.12 * p.y + 0.9 * stand);
            float grain = 0.62 + 0.38 * mix(smoothstep(0.02, 0.10, aa), 1.0,  smoothstep(0.2, 0.6, abs(fract(trap.x * 5.0 + trap.y * 1.5) - 0.5) * 2.0));
            own = mix(own, wet.rgb * (0.3 + 0.9 * wet.a), 0.5);
            base = own * 0.62 * grain;
            emit = own * min(gInk, 1.9) * grain * (0.09 + 0.85 * note * note + 0.5 * fre) + mix(vec3(1.0, 0.75, 0.35), own, 0.4) * smoothstep(0.16, 0.0, trap.y) * (0.16 + 0.8 * gHat) * gInk;
        }

        vec3 moonC = vec3(1.0, 0.92, 0.80);
        col = base * (moonC * dif * (0.9 + 0.5 * awake) + ntInk(0.45) * 0.5 * (0.5 + 0.5 * n.y));
        col += (ntInk(0.46 - 0.30 * ndv) * 0.9 + 0.05) * fre * mix(0.55, 1.0, skin);
        vec3 hv = normalize(gMoonDir - rd);
        col += moonC * pow(max(dot(n, hv), 0.0), 60.0) * mix(0.15, 0.5, skin);
        col *= terraStepAO(used);
        col += emit;
        // Mist lies in the low ground.
        float mist = 1.0 - exp(-pow(hitT * 0.052 / gTerraReach, 1.8));
        mist = max(mist * mix(1.0, 0.55, skin * awake), 0.30 * smoothstep(0.7, 0.0, p.y) * (1.0 - gGlassy) * smoothstep(2.0, 9.0, hitT));
        vec3 air = back.rgb * back.a * (0.16 + 0.22 * gInk) + ntInk(0.18) * 0.30 + ntInk(0.36) * 0.20 + ntInk(0.95) * 0.25 * pow(max(dot(rd, gMoonDir), 0.0), 8.0);
        col = mix(col, air, mist);
    }
    col += ntInk(0.42) * glow * 0.28 * (0.4 + 0.6 * awake);

    // The snare throws sparks out of the seed along its own axes.
    if (gSnare > 0.02) {
        float maxT = hitT > 0.0 ? hitT : 1e4;
        for (int i = 0; i < 6; i++) {
            float sg = i < 3 ? 1.0 : -1.0;
            int k = i < 3 ? i : i - 3;
            vec3 ax = vec3(k == 0, k == 1, k == 2) * gTurn * sg;
            float out_ = gSize * (1.1 + 1.0 * gSpike + 2.2 * (1.0 - min(gSnare, 1.0)));
            vec3 A = gHub + ax * out_;
            if (A.y < gTop * 0.5) continue;
            col += (ntInk(0.50 + 0.08 * float(i)) + 0.25) * terraStreak(ro, rd, A, A + ax * 0.9, 0.05 + 0.06 * (1.0 - min(gSnare, 1.0)), maxT) * gSnare * 0.8;
        }
    }

    col *= 0.92 + 0.10 * clamp(SND_LEVEL, 0.0, 1.5);
    col *= 0.80 + 0.20 * (1.0 - smoothstep(0.6, 2.2, length(uv)));
    col *= 1.22;
    col = col * (1.0 + 0.15 * col) / (1.0 + 0.35 * col);
    fragColor = vec4(grade(col), 1.0);
}
