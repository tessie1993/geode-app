#version 300 es
precision highp float;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

// The shape controls are spent on the metal itself, not on the rays.
#define VIEW_OWNS_SHAPE
//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_camera
//#include lib_palette
//#include lib_scene_grade
//#include lib_neon

// Neon Chrome Sea: the pearl and the knot. Shape: a budding octahedral drop fractal inside a gold torus knot.
//
// A sea of mercury at a holographic dusk; over it hangs a pearl of liquid chrome that never keeps a shape, and round
// the pearl runs one endless golden cord, knotted through itself, in and out of the mirror. A
// banded giant of a planet stands on the horizon, neon snowflakes come up out of it over the water and over the eye,
// and every surface mirrors all of it.
//
// THE FRACTAL is the pearl: a drop that buds, and the buds bud, and theirs. One round of mirrors brings all of a drop's
// buds together, one drop is set there on a neck, everything is turned and shrunk, and round again; since every join
// is a soft one it stays one skin of liquid at every size. Where the buds sit (on axes, edges or corners), how far
// out, and how each round is turned all glide, so it pours from berry to star to crown to coral with nothing cut.
// The neon rings are snowflake curves, no two with the same count of sides, a level deeper as the music rises.
//
// THE SKY IS LIQUID TOO: one film of oil in swirls, warp fed by warp, with the hours of dusk poured together in it. The
// sea, the pearl and the knot are mirrors, so the same swirls run across all of them, bent round every form.
//
// THE PHYSICS IS THE SHOW. In the build-up gravity lets go, a stage to the bar: beads draw up out of the sea; the
// pearl opens into lace; the knot leaves the water and hangs in the air; the sea itself is pulled up in a hill
// of spines under the pearl; the rings close and the planet goes into eclipse. The drop gives the weight back: the
// beads fall and the sea answers with a coronet, the crown of a splash, which leaps again on every kick.
//
// HOW. One distance field (map), joined by a smooth minimum, so whatever comes near pulls out a neck. The ray is
// followed through up to three mirrors by one loop, so the field is written into the program once. The rings are
// planes the ray crosses, met by the mirrored rays too. Far out the swell fades and the sea is a true plane.
// Everything is a function of the uniforms and the position.
//
// ---- audio ------------------------------------------------------------------
//
//   kick         a ring of ferrofluid spines races out through the sea from the pearl; the coronet leaps
//   snare        a shiver runs up the pearl
//   hats         fine capillary ripples on the metal
//   beat         the knot runs on through itself, a length at a time
//   bass         the pearl's size and the swell
//   mids         how far the pearl's petals part
//   chroma       twelve swellings along the knot: each fills while its note sounds
//   waveform     the neon rings are the trace of it, bent out of round
//   bar          the pearl is poured into its next shape
//   build        gravity goes, a stage to a bar (above)
//   drop         gravity returns: the coronet, the rings thrown wide, the pearl flung open
//   section      the hour of the sky
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Spikes        from a calm mirror to spines that tear up out of the sea on every kick
//   TEXTURE  Lace          from a smooth drop and a sleek cord to buds on buds and engraved gold
//   FLOW     Swell         from glass to a heaving sea, a wringing pearl and a knot that writhes
//   TONE     Oil film      from bare silver to a rainbow of oil on the metal
//   BUILD    Splash        from a drop in a flat sea to a towering crown, big beads and a great knot
//   SPACE    Lens          from nose to nose with the pearl to a wide sea with rings on rings
//
// Speed runs the clocks. Complexity (Morph) pushes the pearl on through its shapes, Warp heaves the swell, Turbulence
// roughens sea and pearl, Intensity lights the rings. Spawn splits a second pearl off, Fractal deepens pearl and
// rings, Front layer swells the pearl, Back layer the rings and the planet; Life is lib_grow's births.
//
// Written from scratch from general techniques (sphere tracing, polynomial smooth minimum, mirror folds,
// thin-film cosine tint); no code was taken from any published shader.

#define MC_TAU 6.2831853
/** k whole turns per wrap of uTime and the sound clocks (7100 s). */
#define MC_RATE(k) (MC_TAU * float(k) / 7100.0)
#define MC_STEPS 88
#define MC_FAR 26.0
#define MC_HOOPS 5
#define MC_CELL 1.5
/** How far out the knot runs. */
#define MC_SWIM 2.45

float gT;       // uTime
float gKick;
float gRing;    // where the kick's ring of spines has run to
float gSpine;   // how high it stands
float gLift;    // 0 the beads lie in the sea .. 1 they hang in the air
float gCrown;   // the coronet's height, 0 none
float gSwell;
float gBody;    // the body's scale, 0 gone
float gRise;    // its height over the sea
vec4 gPower;    // the pearl: where its buds sit (0 axes, 1 edges, 2 corners), how far out, how each round is turned, how fat
vec3 gBud;      // the way to the bud nearest
vec4 gTurnA;
float gCore;    // the first drop's radius
float gDeep;    // how many rounds of it
float gWring;
float gHead;    // the knot: how far it has run, how high it hangs, how wide its strands stand apart, how thick they are
float gKnotY;
float gCoil;
float gThick;
float gHill;    // the sea drawn up under the pearl
float gKoch;
float gLace;
float gYaw;
float gMoon;
float gWet;
float gMirror;  // the film: how far mirrored, how hard stirred, how far run
float gStir;
vec2 gWave;     // the kick in it: how far out, how strong
float gTide;
float gBig;
int gWhat;      // 0 sea and beads, 1 pearl, 2 knot
vec2 gSkin;     // along the knot, and round it
float gShiver;
float gRipple;
float gTone;
float gRough;
float gSpin;
vec3 gEye;
vec3 gSkyA;
vec3 gSkyB;
vec3 gSkyC;
float gHoopR;
float gLens;    // from ring to ring
bool gNear;     // whether the body and the beads are worth measuring on this leg

float smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

float hash2(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

mat2 turn(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, -s, s, c);
}

/** The pearl, about its own middle, near unit size: a drop that carries drops that carry drops. */
float body(vec3 p) {
    p += 0.08 * gRough * sin(p.yzx * 5.0 + gT * MC_RATE(1500));
    // The shiver: a ring wave running up the skin.
    float shiver = gShiver * sin(p.y * 16.0 - 14.0 * gShiver);
    p.xz *= turn(gSpin + gWring * p.y);
    p.yz *= turn(0.5 * sin(gSpin * 2.0));
    float d = length(p) - gCore;
    float s = 1.0;
    for (int i = 0; i < 6; i++) {
        float on = min(gDeep - float(i), 1.0);
        if (on <= 0.0) break;
        p = abs(p);
        if (p.x < p.y) p.xy = p.yx;
        if (p.x < p.z) p.xz = p.zx;
        if (p.y < p.z) p.yz = p.zy;
        // The bud's place, on a neck that thins as it goes out.
        float far_ = gPower.y * (0.35 + 0.65 * on);
        vec3 c = gBud * far_;
        float h = clamp(dot(p, gBud) / far_, 0.0, 1.0);
        float neck = (length(p - c * h) - mix(0.34, 0.55 * gPower.w, h) * on) / s;
        d = smin(d, neck, 0.20 / s);
        p = (p - c) * 2.15;
        s *= 2.15;
        d = smin(d, (length(p) - 2.15 * gPower.w * on) / s, 0.24 / s);
        p.xy = vec2(dot(p.xy, gTurnA.xy), dot(p.xy, vec2(-gTurnA.y, gTurnA.x)));
        p.yz = vec2(dot(p.yz, gTurnA.zw), dot(p.yz, vec2(-gTurnA.w, gTurnA.z)));
    }
    return d + shiver;
}

/** The knot: two strands of one cord wound round a ring, three half turns to a round, so that it closes as a trefoil. */
float knot(vec3 p) {
    float r = length(p.xz);
    float a = atan(p.z, p.x);
    float R = MC_SWIM + 0.22 * sin(2.0 * a + gT * MC_RATE(600));
    vec2 q = vec2(r - R, p.y - gKnotY - 0.22 * gCoil * sin(3.0 * a + gT * MC_RATE(500)));
    float w = 1.5 * a + gHead;
    q *= turn(w);
    // Half a turn on is the other strand.
    q.x = abs(q.x);
    float far_ = 0.24 + 0.62 * gCoil;
    // The swellings: a note to each of twelve, soft from one to the next.
    float k = (a / MC_TAU + 0.5) * 12.0;
    float i = floor(k);
    float bump = sin(3.14159265 * (k - i));
    float note = sndChroma(i);
    float th = gThick * (0.72 + 0.95 * note * note * bump * bump);
    q.x -= far_;
    gSkin = vec2(a * 6.0, atan(q.x, q.y) + w);
    float slope = 1.5 * (far_ + 0.2) / R;
    return (length(q) - th) * 0.85 / sqrt(1.0 + slope * slope);
}

/** The splash's crown: a flaring wall, its rim drawn up into points, a bead thrown off each. */
float coronet(vec3 p) {
    float r = length(p.xz);
    float a = (r > 1e-4 ? atan(p.z, p.x) : 0.0) + 0.3 * gSpin;
    float s = MC_TAU / 15.0;
    float w = mod(a, s) - 0.5 * s;
    float point_ = 0.5 + 0.5 * cos(w * 15.0);
    float top = gCrown * (0.52 + 0.48 * point_ * point_ * point_);
    float y = clamp(p.y, -0.3, top);
    float wall = 0.85 + 0.12 * gCrown + 0.30 * y * y;
    float thick = 0.05 + 0.05 * smoothstep(0.5 * gCrown, gCrown, y) * point_;
    float d = 0.62 * (length(vec2(r - wall, p.y - y)) - thick);
    float tip = gCrown * 1.0 + 0.30 * gCrown;
    float tr = 0.92 + 0.12 * gCrown + 0.30 * tip * tip;
    vec3 q = vec3(r * cos(w) - tr, p.y - tip, r * sin(w));
    return smin(d, length(q) - 0.085, 0.12);
}

/** The sea's surface at xz, and how steep it may be there (y). */
vec2 sea(vec2 p) {
    float r = length(p);
    float calm = 1.0 - smoothstep(9.0, 20.0, r);
    if (calm <= 0.0) return vec2(0.0, 1.0);
    float h = gSwell * (sin(p.x * 0.9 + gT * MC_RATE(900)) * cos(p.y * 0.7 - gT * MC_RATE(700)) + 0.5 * sin(dot(p, vec2(1.3, 1.7)) - gT * MC_RATE(1300)));
    h += 0.045 * gRough * sin(p.x * 5.0 + 3.0 * h) * sin(p.y * 6.0 - gT * MC_RATE(1700));
    // Rings standing round the body, as on a bowl that is being sung to.
    // The hill: the sea drawn up under the pearl, spined all over, small spines on the great ones.
    float pull = gHill * exp(-0.55 * r * r);
    h += 1.25 * pull;
    h += 0.045 * sin(r * 5.5 - gT * MC_RATE(1420)) * exp(-0.22 * r) * gSwell * 12.0;
    float steep = 1.0;
    float x = (r - gRing) / (0.55 + 0.1 * gRing);
    float at = gSpine * exp(-x * x) * (1.0 - smoothstep(4.5, 7.5, r)) + 0.40 * gHill * exp(-0.35 * r * r) * (0.5 + 0.8 * gSpine) - 0.01;
    if (at > 0.0) {
        // Six-sided cells, a spine in the middle of each.
        const vec2 s = vec2(1.0, 1.7320508);
        vec2 q = p / 0.42;
        vec2 u = mod(q, s) - 0.5 * s;
        vec2 v = mod(q - 0.5 * s, s) - 0.5 * s;
        float d2 = min(dot(u, u), dot(v, v));
        h += at * exp(-9.0 * d2);
        q = mod(p / 0.14 + 0.5, 1.0) - 0.5;
        h += 0.22 * at * gLace * exp(-14.0 * dot(q, q)) * smoothstep(0.02, 0.2, d2);
        steep = 1.0 / (1.0 + 4.0 * at);
    }
    if (gHill > 0.0) {
        steep = min(steep, 1.0 / (1.0 + 1.1 * gHill));
    }
    return vec2(h * calm, steep);
}

/** The beads: one to a cell, drawn up out of the sea as gravity goes, never past `d` cells away unseen. */
float beads(vec3 p, float d) {
    float r = length(p.xz);
    if (gLift > 0.001 && r > 2.6 && r < 12.0) {
        vec2 c = floor(p.xz / MC_CELL);
        float h = hash2(c);
        vec2 at = (c + 0.5 + 0.44 * (vec2(h, hash2(c + 17.0)) - 0.5)) * MC_CELL;
        float up = gLift * gLift * (0.4 + 3.6 * hash2(c + 5.0)) - 0.28 + 0.08 * sin(h * 40.0 + gT * MC_RATE(1100));
        float rad = gBig * (0.07 + 0.24 * h * h) * smoothstep(1.2, 3.6, length(at - gEye.xz));
        // None where the round field of them would cut one through.
        float from = length(at);
        if (from < 3.0 || from > 11.5) rad = -0.4;
        vec3 q = p - vec3(at.x, up, at.y);
        // Drawn long as it leaves, round once it hangs.
        q.y *= mix(0.55, 1.0, smoothstep(0.2, 0.7, gLift));
        d = smin(d, 0.9 * (length(q) - rad), 0.34);
        // Never step over the neighbour's bead.
        vec2 e = abs(p.xz - (c + 0.5) * MC_CELL);
        d = min(d, 0.5 * MC_CELL - max(e.x, e.y) + 0.09);
    } else if (gLift > 0.001 && r <= 2.6) {
        d = min(d, 2.7 - r);
    }
    return d;
}

float map(vec3 p) {
    vec2 s = sea(p.xz);
    float d = (p.y - s.x) * 0.72 * s.y;
    gWhat = 0;
    if (!gNear) return d;
    d = beads(p, d);
    float e = knot(p);
    if (e < d) gWhat = 2;
    d = smin(d, e, 0.22);
    if (gBody > 0.01) {
        for (int i = min(int(uLife), 0); i < 2; i++) {
            if (i == 1 && uSpawn == 0.0) break;
            vec3 q = p - vec3(float(i) * 2.1 * uSpawn, gRise - 0.3 * float(i), 0.0);
            float b = length(q) - 1.45 * gBody;
            if (b < 0.35) b = min(body(q / gBody) * gBody * 0.88, b + 0.4);
            if (b < d) gWhat = 1;
            d = smin(d, b, 0.38);
        }
    }
    if (gCrown > 0.01) {
        float b = length(p - vec3(0.0, 0.6 * gCrown, 0.0)) - 1.6 - 1.2 * gCrown;
        if (b < 0.3) b = coronet(p);
        d = smin(d, b, 0.3);
    }
    return d;
}

vec3 neon(float t) {
    vec3 c = 0.5 + 0.5 * cos(MC_TAU * (t + gTone + vec3(0.02, 0.36, 0.62)));
    return neonPal(c * c * 1.5, t + gTone);
}

/** Distance to a snowflake curve of n sides, unit size: the edge is folded in three and in three again. */
float flake(vec2 q, float n, float deep) {
    float s = MC_TAU / n;
    float a = mod(atan(q.x, q.y) + 0.5 * s, s) - 0.5 * s;
    q = length(q) * vec2(sin(a), cos(a));
    float edge = tan(0.5 * s);
    q.y -= 1.0;
    q /= edge;           // the side runs from -1 to 1 along x now
    float d = length(vec2(max(abs(q.x) - 1.0, 0.0), q.y));
    float k = edge;
    float k_ = k;
    for (int i = 0; i < 4; i++) {
        float on = clamp(deep - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        // The middle third is raised to a tent, by as much as this level has grown. Whichever piece is nearer, the
        // slope or the flat third beside it, becomes the side.
        q.x = abs(q.x);
        vec2 b = vec2(-1.0 / 3.0, 0.5774 * on);
        float len = length(b);
        vec2 t = b / len;
        vec2 u = q - vec2(1.0 / 3.0, 0.0) - 0.5 * b;
        u = vec2(dot(u, t), dot(u, vec2(t.y, -t.x)));
        vec2 v = q - vec2(2.0 / 3.0, 0.0);
        float du = length(vec2(max(abs(u.x) - 0.5 * len, 0.0), u.y));
        float dv = length(vec2(max(abs(v.x) - 1.0 / 3.0, 0.0), v.y));
        if (du < dv) { q = u * 2.0 / len; d = du; k_ = k; k *= 0.5 * len; }
        else { q = v * 3.0; d = dv; k_ = k; k /= 3.0; }
    }
    return d * k_;
}

/** The waveform read as a smooth line: the texture itself steps from sample to sample. */
float wave(float x) {
    float q = clamp(x, 0.0, 1.0) * 40.0;
    float i = floor(q);
    return mix(sndWave((i + 0.5) / 42.0), sndWave((i + 1.5) / 42.0), smoothstep(0.0, 1.0, q - i));
}

/** The neon rings the ray crosses before tMax: snowflakes, each of its own count of sides. */
vec3 hoops(vec3 ro, vec3 rd, float tMax, float soft) {
    vec3 sum = vec3(0.0);
    // They come along the line of sight, wherever the eye has gone round to.
    ro.xz *= turn(gYaw);
    rd.xz *= turn(gYaw);
    if (abs(rd.z) < 0.02) return sum;
    float flow = mod(uCamTravel * (1024.0 / 8192.0) + gT * 568.0 / 7100.0, float(MC_HOOPS));
    for (int i = 0; i < MC_HOOPS; i++) {
        float k = mod(float(i) - flow, float(MC_HOOPS));
        float z = -5.0 + gLens * k;
        float t = (z - ro.z) / rd.z;
        if (t < 0.02 || t > tMax) continue;
        vec2 q = ro.xy + rd.xy * t - vec2(0.0, 0.9);
        float id = float(i);
        float R = gHoopR * (1.0 + 0.07 * k) * (1.0 + 0.45 * uBackLayer) * (0.86 + 0.09 * mod(id * 2.0, 5.0));
        float r = length(q);
        if (r > 2.3 * R + 2.0) continue;   // a triangle reaches out to twice its R
        float a = atan(q.x, q.y);
        float trace = wave(abs(a) / MC_TAU * 2.0) * smoothstep(0.0, 0.35, abs(a));
        q *= 1.0 - 0.08 * trace;
        float lean = 0.30 * sin(gT * MC_RATE(300) + id * 1.3);
        float w = 0.014 + soft * t;
        float n = id < 0.5 ? 3.0 : (id < 1.5 ? 6.0 : (id < 2.5 ? 4.0 : (id < 3.5 ? 8.0 : 5.0)));
        float d = flake(turn(lean) * q / R, n, min(gKoch, 1.0 + max(log2(0.6 * R / (w * n)), 0.0) * 0.63)) * R;
        // A ring seen edge on, or passing the eye itself, has gone.
        float shown = smoothstep(0.02, 0.30, abs(rd.z)) * smoothstep(1.2, 4.2, t) * smoothstep(0.0, 0.5, k) * (1.0 - smoothstep(float(MC_HOOPS) - 1.2, float(MC_HOOPS), k));
        float band = sndSpectrum(0.08 + 0.15 * id);
        vec3 c = neon(0.17 * id);
        sum += shown * (0.55 + 0.9 * band) * (mix(c, vec3(1.0), 0.35) * 1.9 * (1.0 - smoothstep(w, w * 2.2 + 0.012, d)) + c * (0.45 * exp(-d * 9.0) + 0.10 * exp(-d * 2.2)));
    }
    return sum * neonGlow();
}

/** The sky at dusk, all of it one oil film in slow swirls, so that everything that mirrors it runs with them too. */
vec3 sky(vec3 d, float soft) {
    float y = clamp(d.y, 0.0, 1.0);
    vec3 e = d;
    e.xz *= turn(gYaw);
    vec2 q = e.xy / (0.45 + abs(e.z)) * 1.3;
    // Mirrored about the middle, more or less as the music has it.
    q.x = mix(q.x, sqrt(q.x * q.x + 0.01), gMirror);
    float r = length(q);
    // The kick: one swelling that runs out through all of it.
    float on_ = (r - gWave.x) * 3.6;
    q *= 1.0 + gWave.y * on_ * exp(-on_ * on_) / max(r, 0.15);
    vec2 w = q * 1.5;
    for (int i = 0; i < 4; i++) {
        w += gStir * sin(w.yx * 1.45 + vec2(0.0, 2.1) * float(i) + vec2(1.0, -1.0) * gTide * (0.6 + 0.3 * float(i)));
    }
    // Rings that well up out of the middle, one inside another, under it all.
    float v = 0.30 * (w.x + w.y) + 0.45 * log2(r + 0.3) - 0.4 * gTide;
    // The hours of dusk, poured together instead of lying one over another.
    float h = clamp(y + 0.22 * sin(5.0 * v), 0.0, 1.0);
    vec3 c = mix(gSkyA, gSkyB, smoothstep(0.0, 0.26, h));
    c = mix(c, gSkyC, smoothstep(0.18, 0.55, h));
    c = mix(c, gSkyC * 0.16 + vec3(0.02, 0.0, 0.05), smoothstep(0.55, 0.85, h));
    float s = 5.0 * v;
    float band = smoothstep(0.5 - 0.32 - soft, 0.5 + 0.32 + soft, abs(fract(s) - 0.5) * 2.0);
    vec3 film = neon(0.35 * v + 0.05 * gTide) * 1.15;
    c = mix(c, mix(c * 0.45, film, band), 0.62);
    // Lamps overhead, seen only in the metal: long bars that make its curves read.
    float bar = smoothstep(0.70, 0.74 + soft, y) * smoothstep(0.1 - soft, 0.3 + soft, sin(d.x * 7.0 + 1.5 * d.z));
    c = mix(c, vec3(1.0, 0.97, 1.0) * 1.35, bar);
    // The giant on the horizon: bands that run into each other, and its shadow side.
    vec2 g = vec2(d.x * cos(gMoon) - d.z * sin(gMoon), d.y);
    float ahead = d.x * sin(gMoon) + d.z * cos(gMoon);
    float R = 0.33 * (1.0 + 0.5 * uBackLayer) * (1.0 + 0.30 * gWet);
    q = (g - vec2(0.12, 0.21)) / R;
    float l = length(q);
    if (ahead > 0.0 && l < 1.0 + soft) {
        float dome = sqrt(max(1.0 - l * l, 0.0));
        vec2 m = turn(0.32) * q;
        float lat = asin(clamp(m.y, -1.0, 1.0));
        vec2 w = vec2(m.x / max(dome + 0.4, 0.2) + gT * MC_TAU * 14.0 / 7100.0, lat * 3.0);
        float a = 0.5;
        for (int i = 0; i < 4; i++) {
            w += a * sin(w.yx * vec2(3.0, 2.0) + vec2(1.7, 0.6) * float(i) + gT * MC_RATE(110));
            w *= 1.5;
            a *= 0.8;
        }
        float band = 0.5 + 0.5 * sin(w.y * 1.7 + 0.6 * w.x);
        vec3 pl = mix(neon(0.05 + 0.25 * band), gSkyA, 0.35 + 0.35 * band) * (0.5 + 0.5 * band);
        float sun = clamp(0.35 + 0.9 * dot(normalize(vec3(q, dome)), normalize(vec3(-0.6, 0.6, 0.5))), 0.0, 1.2);
        // Eclipse: a black disc slides over it, and leaves a burning rim.
        float dark = 1.0 - smoothstep(0.93 - soft, 0.97 + soft, length(q - vec2(2.4 * (1.0 - gWet), 0.6 * (1.0 - gWet))));
        pl = mix(pl * sun, gSkyC * 0.04, dark * step(0.001, gWet));
        c = mix(c, pl, 1.0 - smoothstep(1.0 - soft - 0.01, 1.0 + soft, l));
    }
    c += neon(0.12) * gWet * 1.3 * exp(-14.0 * abs(l - 1.0)) * step(0.0, ahead);
    // Long thin clouds.
    float cl = sin(d.x * 5.0 + 9.0 * y + gT * MC_RATE(90)) * sin(y * 46.0 + 2.0 * sin(d.x * 3.0));
    c += 0.13 * smoothstep(0.35, 0.95, cl) * (1.0 - smoothstep(0.18, 0.45, y)) * vec3(1.0, 0.75, 0.8);
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    gT = uTime;
    float quiet = neonQuiet();
    float drive = 0.55 + 0.6 * clamp(SND_DRIVE, 0.0, 1.0);
    gKick = neonKick() * (1.0 - quiet);
    float state = floor(SND_SECTION_STATE + 0.5);
    float inBars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float build = neonBuild();

    // Gravity goes a stage to a bar, each done well inside its bar so that a corrected bar phase moves nothing:
    // c0 beads, c1 the pearl opens to lace, c2 the knot takes the air, c3 the hill of spines, c4 the eclipse.
    float bp = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float into = smoothstep(0.0, 0.29, bp);
    float climb = SND_CLIMB;
    float held = SND_IN_BUILD;
    float c0 = held * clamp(climb, 0.0, 1.0);
    float c1 = held * clamp(climb - 1.0, 0.0, 1.0);
    float c2 = held * clamp(climb - 2.0, 0.0, 1.0);
    float c3 = held * clamp(climb - 3.0, 0.0, 1.0);
    float c4 = held * clamp(climb - 4.0, 0.0, 1.0);
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gLift = 0.62 * c0 + 0.12 * (c1 + c2 + c3);
    float drop = SND_IN_DROP;
    drop = max(drop, neonSurge());
    float bob = 0.62 + 0.75 * exp(-1.1 * inBars) + 0.55 * gKick;
    // The splash stands lower and higher by turns, a bar to each.
    bob *= mix(1.0, 0.8 + 0.35 * cos(3.14159265 * (SND_BAR_COUNT + into)), drop);
    gCrown = 1.05 * drop * bob * (0.25 + 1.5 * k4) + 1.6 * max(k4 - 0.5, 0.0) * (1.0 - held) * (0.7 + 0.5 * gKick);
    gBig = 0.4 + 1.2 * k4;
    gLace = k1;

    gRing = 0.7 + 7.5 * (1.0 - min(gKick, 1.0));
    gSpine = smoothstep(0.02, 0.35, gKick) * (0.90 * k0 + 0.10 * k0 * k0) * drive * (1.0 - 0.6 * gLift);
    gHill = 0.9 * c3 * (0.9 + 0.2 * gKick);
    gSwell = 0.010 + 0.12 * k2 + 0.22 * max(k2 - 0.5, 0.0) + 0.10 * neonFlow() + 0.035 * clamp(neonWeight(), 0.0, 1.2);
    gRough = neonChaos();

    // The pearl's shapes: a power and two phases to a bar, each held, then poured into the next.
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float turnOf = floor(mod(SND_BAR_COUNT, 720.0)) + smoothstep(0.0, 0.29, bp) + 3.0 * neonForm() + gT * 284.0 / 7100.0;
    float i0 = floor(turnOf);
    vec4 shapes[5] = vec4[5](vec4(0.0, 0.92, 0.0, 0.30), vec4(2.0, 1.12, 0.6, 0.13), vec4(1.0, 0.78, 1.3, 0.22), vec4(0.1, 1.25, 0.45, 0.17), vec4(1.7, 0.86, 2.2, 0.32));
    vec4 shapeA = shapes[int(mod(i0, 5.0))];
    vec4 shapeB = shapes[int(mod(i0 + 1.0, 5.0))];
    gPower = mix(shapeA, shapeB, smoothstep(0.0, 1.0, turnOf - i0));
    gPower.x = clamp(gPower.x + 0.25 * sin(gT * MC_RATE(330)), 0.0, 2.0);
    gPower.y *= 0.88 + 0.22 * mids + 0.20 * drop - 0.18 * c0 * (1.0 - c1);
    gPower.z += 0.30 * sin(gT * MC_RATE(410) + 1.0) + 0.5 * drop * sin(gT * MC_RATE(900));
    gBud = normalize(gPower.x < 1.0 ? mix(vec3(1.0, 0.0, 0.0), vec3(1.0, 1.0, 0.0), gPower.x) : mix(vec3(1.0, 1.0, 0.0), vec3(1.0), gPower.x - 1.0));
    gTurnA = vec4(cos(gPower.z), sin(gPower.z), cos(0.7 * gPower.z), sin(0.7 * gPower.z));
    gDeep = 0.3 + 2.4 * k1 + 1.4 * max(k1 - 0.5, 0.0) + 0.7 * c1 + 0.5 * drop + 1.2 * clamp(uFractal, 0.0, 1.0) - 0.6 * (1.0 - c1) * c0 + 0.9 * neonForm();
    gDeep = min(gDeep, 1.0 + max(uSteps, 20.0) / 16.0);
    gCore = mix(0.78, 0.46, min(0.65 * gDeep, 1.0));
    gBody = (0.62 + 0.60 * k4) * (0.94 + 0.14 * bass + 0.10 * c1 - 0.18 * c4) * (1.0 + 0.45 * uFrontLayer) * (1.0 - 0.18 * drop);
    gRise = 1.55 + 0.35 * c0 + 0.45 * c3 + 0.08 * sin(gT * MC_RATE(760)) + 1.10 * drop;
    gWring = 1.4 * (k2 - 0.5) * abs(k2 - 0.5) * 4.0 * sin(gT * MC_RATE(350)) + 1.6 * c4 + 1.5 * neonForm() + 0.7 * neonFlow() * sin(gT * MC_RATE(260));
    // The knot: a length to the beat, on top of its own slow way.
    float bt = mod(SND_BEAT_COUNT, 64.0) + smoothstep(0.0, 0.9, clamp(SND_BEAT_PHASE, 0.0, 1.0));
    gHead = MC_TAU * fract(-gT * 142.0 / 7100.0 - bt / 16.0);
    gThick = 0.07 + 0.34 * k4;
    gCoil = (0.20 + 0.75 * k2) * (1.0 + 0.7 * drop - 0.35 * c2) + 0.10 * bass;
    gKnotY = 0.05 + 0.45 * k4 + 1.75 * c2 + 0.5 * c3 + 0.35 * drop;
    gShiver = 0.05 * sndShaped(SND_SNARE_ENV);
    gRipple = (0.010 + 0.05 * neonSparkle()) * (0.4 + 1.2 * k1);
    gSpin = MC_TAU * mod(gT * 355.0 / 7100.0 + uSoundTimeSped.y * 142.0 / 7100.0, 1.0);

    float hour = 0.21 * SND_SECTION_GLIDE + 0.9 * (k3 - 0.5) + 0.07 * (c1 + c3) + (0.10 * max(SND_CLIMB - 4.0, 0.0));
    gTone = hour + neonKeyTurn();
    // Two evenings, turn about: cream and coral under blue, then mint and violet under wine.
    float eve = 0.5 - 0.5 * cos(3.14159265 * SND_SECTION_GLIDE);
    gSkyA = mix(mix(vec3(1.25, 0.95, 0.55), vec3(0.80, 1.25, 0.95), eve), neon(0.10), 0.18);
    gSkyB = mix(mix(vec3(1.25, 0.33, 0.42), vec3(0.35, 0.45, 1.25), eve), neon(0.30), 0.22);
    gSkyC = mix(mix(vec3(0.16, 0.20, 1.0), vec3(0.75, 0.06, 0.50), eve), neon(0.62), 0.22);

    gLens = 2.2 + 2.8 * k5;
    gKoch = 0.6 + 1.6 * k1 + 0.5 * held * climb + 0.8 * drop + 1.2 * clamp(uFractal, 0.0, 1.0);
    gHoopR = 3.3 - 0.35 * c0 - 1.2 * c4 + 1.5 * drop * exp(-0.35 * inBars) + 0.10 * gKick;

    // The eye stands off the body and sways; a tall screen steps back so the hoops fit.
    float tall = 1.0 - clamp(uSceneView.x, 0.45, 1.0);
    float dist = (6.4 + 1.9 * tall) * (0.56 + 0.88 * k5) * (1.0 - 0.25 * uCamDolly);
    // It goes round in half a minute, near and far, from skimming the water to looking down on it.
    dist *= (1.0 + 0.17 * sin(gT * MC_RATE(330) + 0.4)) * (1.0 - 0.16 * c1 + 0.12 * c2 + 0.10 * c4);
    float yaw = gT * MC_RATE(213) + 0.9 * c3 * 0.4 + 0.5 * drop;
    float crane = 0.5 + 0.5 * sin(gT * MC_RATE(450) + 1.1);
    float high = 0.85 + 2.6 * crane * crane * (1.0 - 0.7 * c3) + 0.5 * quiet;
    gYaw = yaw;
    gMoon = -yaw - 0.45 * sin(gT * MC_RATE(170));
    gWet = c4;
    gTide = gT * 710.0 / 7100.0 + uSoundTimeSped.x * 852.0 / 7100.0 + 1.6 * neonForm();
    gStir = 0.42 + 0.35 * k2 + 0.18 * bass + 0.14 * gKick + 0.25 * neonFlow();
    gWave = vec2(1.7 * (1.0 - min(gKick, 1.0)), 0.34 * k0 * smoothstep(0.02, 0.4, gKick));
    gMirror = clamp(0.5 - 0.5 * cos(3.14159265 * SND_SECTION_GLIDE) + c1, 0.0, 1.0);
    vec3 ro = vec3(sin(yaw) * dist, high, -cos(yaw) * dist);
    vec3 look = vec3(0.0, 1.20 + 0.45 * c2 + 0.35 * drop, 0.0);
    vec3 fw = normalize(look - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    mat3 m = mat3(rt, cross(fw, rt), fw);
    vec3 rd = normalize(m * (uCamBasis * vec3(uv, uCamFocal)));
    ro += m * vec3(clamp(uCamPos.xy, -1.5, 1.5) * 0.25, 0.0);
    ro.y = max(ro.y, 0.75);
    gEye = ro;

    float px = 1.0 / (uResolution.y * max(uCamFocal, 0.2));
    vec3 col = vec3(0.0);
    vec3 through = vec3(1.0);
    float gone = 0.0;
    int budget = int(min(uSteps, float(MC_STEPS)));
    // What the ray sees at its very end: the sky, and for some the hoops in it. Looked up once, after the last leg.
    vec3 lastRd = rd;
    float lastSoft = 0.0, lastHoops = 0.0;
    for (int leg = 0; leg < 3; leg++) {
        // Up to the first thing that can be met: nothing stands above `lid`.
        float lid = 0.35 + 3.0 * gSwell + gSpine + max(max(gLift * 4.2, max(gRise + 1.35 * gBody, gKnotY + 1.1 * gCoil + 0.3 + 2.0 * gThick)), 2.4 * gCrown);
        float t = leg == 0 ? 0.0 : 0.03;
        float tEnd = MC_FAR;
        if (ro.y > lid) t = rd.y < 0.0 ? (lid - ro.y) / rd.y : tEnd;
        else if (rd.y > 0.0) tEnd = min(tEnd, (lid - ro.y) / rd.y);
        // A mirrored ray that passes clear of everything standing needs only the sky.
        vec3 mid = vec3(0.0, gRise, 0.0) - ro;
        float along = max(dot(mid, rd), 0.0);
        float miss = length(mid - rd * along);
        gNear = true;
        bool hit = false;
        if (leg > 0 && rd.y > 0.0 && gLift < 0.001 && miss > 4.3 + gCrown + 2.1 * uSpawn) t = tEnd;
        int most = leg == 0 ? budget : budget / 3;
        for (int i = 0; i < MC_STEPS; i++) {
            if (i >= most || t >= tEnd) break;
            float d = map(ro + rd * t);
            if (d < 0.0012 * (gone + t) + 0.0006) {
                hit = true;
                break;
            }
            t += d;
        }
        // Out of steps while skimming the water, or past the swell: the sea is flat there.
        if (!hit && rd.y < -0.001) {
            t = max(-ro.y / rd.y, 0.02);
            hit = true;
            gNear = false;
        }
        col += through * hoops(ro, rd, hit ? t : 1e4, px * (1.0 + float(leg) * 4.0));
        if (!hit) {
            lastRd = rd;
            lastSoft = 0.25 * float(leg);
            break;
        }
        vec3 p = ro + rd * t;
        // Metal looking closely at itself: one soft tone, not a mirror in a mirror gone to dust.
        if (leg > 0 && t < 0.5 && p.y > 0.12) {
            col += through * gSkyB * 0.35 * (0.75 - t);
            through *= 0.25 + t;
            lastRd = vec3(rd.x, abs(rd.y), rd.z);
            lastSoft = 0.5;
            break;
        }
        gone += t;
        float e = (gWhat == 1 ? 0.0055 : 0.0030) * gone + 0.0015 + 0.014 * float(leg);
        vec3 n = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += k * map(p + k * e);
        }
        n = unitOr(n, -rd);
        int what = gWhat;
        vec2 skin = gSkin;
        // Capillary ripples, finer than the field carries, gone before they alias.
        float fine = gRipple * (1.0 - smoothstep(5.0, 13.0, gone)) * (leg == 0 ? 1.0 - 0.75 * smoothstep(0.1, 0.4, p.y) : 0.0);
        n = normalize(n + fine * sin(p.yzx * vec3(31.0, 27.0, 35.0) + 4.0 * sin(p.zxy * 9.0) + gT * MC_RATE(2840)));
        // Diamonds, cut into the metal.
        if (what == 2 && leg == 0) {
            vec2 g = vec2(skin.x * 7.0, skin.y * 3.5);
            g.x += 0.5 * mod(floor(g.y), 2.0);
            vec2 f = fract(g) - 0.5;
            float show = 1.0 - smoothstep(0.02, 0.09, px * gone * 16.0);
            n = normalize(n + 0.42 * k1 * show * exp(-5.0 * dot(f, f)) * (f.x * vec3(-sin(atan(p.z, p.x)), 0.0, cos(atan(p.z, p.x))) + f.y * vec3(0.0, 1.0, 0.0)));
        }
        if (dot(n, rd) > 0.0) n = normalize(n - 1.02 * dot(n, rd) * rd);
        float c = clamp(-dot(n, rd), 0.0, 1.0);
        float standing = smoothstep(0.05, 0.6, p.y);
        // Oil on the metal: the colours of a film whose depth runs down the shape.
        vec3 film = 0.5 + 0.5 * cos(MC_TAU * (0.85 * c + 0.16 * p.y + 0.06 * p.x + (what == 2 ? 0.10 * skin.x : 0.0) + gTone + vec3(0.0, 0.33, 0.67)));
        float f = pow(1.0 - c, 4.0);
        through *= mix(mix(what == 2 ? vec3(1.10, 0.74, 0.34) : vec3(0.90, 0.88, 0.96), 0.55 + 0.75 * film, min(mix(0.12, 1.0, standing) * (0.04 + 0.9 * k3) * (what == 1 ? 1.1 : 0.85), 1.0)), vec3(1.0), f);
        col += through * film * 0.10 * standing * k3;
        // The last mirror shows only the sky; far water melts into it.
        rd = reflect(rd, n);
        if (rd.y < 0.0 && standing < 0.5) rd.y = -rd.y;
        ro = p + n * (0.004 + 0.002 * gone);
        // Nor is a pearl of many buds: each shows the open sky, not its neighbours' specks.
        if (gone > 14.0 || leg == 2 || (what == 1 && (leg > 0 || gDeep > 1.6))) {
            lastRd = vec3(rd.x, abs(rd.y), rd.z);
            float near_ = what == 1 ? 0.45 + 0.55 * smoothstep(-0.5, 0.3, rd.y) : 1.0;
            through *= near_;
            lastSoft = 0.4;
            lastHoops = 1.0;
            break;
        }
    }
    col += through * sky(lastRd, lastSoft);
    if (lastHoops > 0.0) col += through * hoops(ro, lastRd, 1e4, px * 6.0);
    fragColor = vec4(neonFinish(col, 0.70), 1.0);
}
