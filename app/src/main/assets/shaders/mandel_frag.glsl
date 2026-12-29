#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp int;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_camera
//#include lib_palette
//#include lib_scene_grade

// Mandel: the Mandelbrot set as clockwork. Every bulb is a wheel.
//
// Fractal family: the Mandelbrot set, z -> z*z + c, by its interior coordinates. Inside a bulb the orbit settles into a
// cycle of n steps, and the multiplier of that cycle runs over a round disc exactly once as c runs over the bulb. So each
// bulb, however bent, is a disc in disguise, and on each disc a wheel is cut: n spokes for a cycle of n, which is also the
// number of antennae that stand on it, planet wheels between the spokes and planets between theirs. Outside, the rings
// are the lines of equal escape time: each has twice the teeth of the one round it, down to the edge of the set. The
// ground falls away from the set, and through the gaps lies a second clock, with the light.
//
// THE DROP turns the sphere the plane is wrapped on. The set is first pulled round, so that its heart is a perfect circle
// and the bulb p/q a circle of 1/(q*q) on it; then inside and outside change places. We hang in the middle of a ring of
// wheels whose bulbs point inward, with another wheel rolling in it, over a well of rings.
//
// ---- audio ------------------------------------------------------------------
//
//   beats      the wheels go on by a tooth, a little past it and back; wheels that touch turn against each other
//   bass       how deep the relief is
//   kick       a light runs outward over the works, above and below
//   snare      the light in the gaps
//   mids       sway the lamp
//   notes      light the wheels, one note to each number of spokes
//   hats       the cut edges glint
//   build      every bar we go on to the next bulb, 1/3, 2/5, 3/8, 5/13, each smaller than the last
//   drop       inside out
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Tick, TEXTURE Wheels in wheels, FLOW Travel, TONE Metal, BUILD Openwork, SPACE Closeness
//
// Speed runs the clocks. Morph pulls the set round, Warp and Turbulence bend the plane, Spawn and Fractal cut more planets,
// Detail follows the edge further, Front layer opens the gaps, Back layer lights the works below.
//
// The interior coordinate by Newton's method on the cycle is a published method (Heiland-Allen); the code is written here.

#define MB_TAU 6.2831853
#define MB_INKS 16
#define MB_LNR 2.0943951
#define MB_DEEP 0.85

vec3 gInk[MB_INKS];

// What reading() found at a point of the plane.
int gKind;        // 0 outside, 1 a wheel, 2 too fine to tell
vec2 gAt;         // outside: the ring's own coordinates; a wheel: the multiplier
vec2 gGrad;       // how those turn and grow with c
float gCount;     // outside: the ring's number; a wheel: the length of its cycle

float gTick;
float gHeavy;     // how stout the metal is
float gInlay;     // how large the stones let into it are
float gPlanets;
float gHalf;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}
vec2 mul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 over(vec2 a, vec2 b) { return vec2(a.x * b.x + a.y * b.y, a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-12); }
vec2 root(vec2 z) {
    float r = length(z);
    vec2 s = sqrt(max(vec2(r + z.x, r - z.x) * 0.5, 0.0));
    return vec2(s.x, z.y < 0.0 ? -s.y : s.y);
}
vec2 turned(float a) { return vec2(cos(a), sin(a)); }

/** The two bulbs that have a formula: the heart (1) and the one beside it (2). Leaves the multiplier; 0 elsewhere. */
float plain(vec2 c) {
    vec2 s = root(vec2(1.0, 0.0) - 4.0 * c);
    gAt = vec2(1.0, 0.0) - s;
    if (dot(gAt, gAt) < 1.0) {
        gGrad = over(vec2(2.0, 0.0), s);
        return 1.0;
    }
    gAt = 4.0 * (c + vec2(1.0, 0.0));
    gGrad = vec2(4.0, 0.0);
    return dot(gAt, gAt) < 1.0 ? 2.0 : 0.0;
}

/** Roughly how far c is from the set. */
float away(vec2 c, int most) {
    if (plain(c) > 0.5) return 0.0;
    vec2 z = vec2(0.0), d = vec2(0.0);
    float m = 0.0;
    for (int i = 0; i < 104; i++) {
        if (i >= most) return 0.0;
        d = 2.0 * mul(z, d) + vec2(1.0, 0.0);
        z = mul(z, z) + c;
        m = dot(z, z);
        if (m > 400.0) break;
    }
    if (m <= 400.0) return 0.0;
    return 0.5 * sqrt(m) * log(m) / length(d);
}

/** Everything about c: which ring, or which wheel and where on it. */
void reading(vec2 c, int most) {
    gCount = plain(c);
    gKind = 1;
    if (gCount > 0.5) return;
    vec2 z = vec2(0.0), d = vec2(0.0);
    int step_[6];
    vec2 near_[6];
    int found = 0;
    float least = 1e9;
    gKind = 0;
    for (int i = 0; i < 128; i++) {
        if (i >= most) break;
        d = 2.0 * mul(z, d) + vec2(1.0, 0.0);
        z = mul(z, z) + c;
        float m = dot(z, z);
        if (m > 65.97) {
            // Between R and R squared: one ring, and its logarithm lays it flat without bending an angle.
            float l = 0.5 * log(m) / MB_LNR - 1.0;
            float k = floor(l);
            gAt = vec2(l - k, atan(z.y, z.x) / MB_LNR);
            gCount = float(i) - k;
            gGrad = over(d, z) / MB_LNR;
            return;
        }
        if (m < least && found < 6) {
            least = m;
            step_[found] = i + 1;
            near_[found] = z;
            found++;
        }
    }
    // It stays. The nearest returns to zero name the cycles it can have; Newton finds each one, the first that draws in is it.
    gKind = 2;
    for (int j = 0; j < 6; j++) {
        if (j >= found) break;
        int n = step_[j];
        if (n < 3 || n > 40) continue;
        vec2 w = near_[j], dz, dc, zz, cz;
        for (int k = 0; k < 5; k++) {
            z = w;
            dz = vec2(1.0, 0.0);
            dc = zz = cz = vec2(0.0);
            for (int i = 0; i < 40; i++) {
                if (i >= n) break;
                cz = 2.0 * (mul(z, cz) + mul(dc, dz));
                dc = 2.0 * mul(z, dc) + vec2(1.0, 0.0);
                zz = 2.0 * (mul(dz, dz) + mul(z, zz));
                dz = 2.0 * mul(z, dz);
                z = mul(z, z) + c;
            }
            vec2 by = over(z - w, dz - vec2(1.0, 0.0));
            if (dot(by, by) < 1e-12) break;
            w -= by;
        }
        if (dot(dz, dz) < 1.0) {
            gKind = 1;
            gCount = float(n);
            gAt = dz;
            gGrad = cz + over(mul(zz, dc), vec2(1.0, 0.0) - dz);
            return;
        }
    }
}

/** A wheel in the unit disc: x how far inside the metal (below 0: a gap), y which part, z how small a planet. */
vec3 wheel(vec2 q, float n, float turn) {
    float size = 1.0, sd = -1.0, part = 0.0;
    for (int i = 0; i < 4; i++) {
        float r = length(q), a = (r > 1e-5 ? atan(q.y, q.x) : 0.0) + turn;
        float sector = MB_TAU / n, b = (fract(a / sector) - 0.5) * sector;
        float cogs = n * (i == 0 ? 8.0 : 5.0);
        // Teeth, and on every tooth teeth.
        float teeth = 0.940 + 0.030 * smoothstep(-0.4, 0.4, cos(a * cogs)) + 0.0045 * smoothstep(-0.4, 0.4, cos(a * cogs * 5.0));
        float rim = min(teeth - r, r - 0.80);
        // Stones let into the rim, large and small.
        vec2 st = vec2((fract(a * cogs / MB_TAU + 0.5) - 0.5) * MB_TAU / cogs * r, r - 0.872);
        vec2 st2 = vec2((fract(a * cogs * 5.0 / MB_TAU) - 0.5) * MB_TAU / (cogs * 5.0) * r, abs(r - 0.872) - 0.047);
        float stone = max(0.026 * gInlay - length(st), 0.0070 * gInlay - length(st2));
        if (stone > 0.0) return vec3(stone * size, 3.0, float(i));
        float arm = min(gHeavy * (0.030 + 0.035 * smoothstep(0.25, 0.8, r)) - r * sin(max(0.5 * sector - abs(b), 0.0)), 0.86 - r);
        float hub = 0.225 - r;
        sd = max(rim, max(arm, hub));
        part = rim >= max(arm, hub) ? 0.0 : (arm > hub ? 1.0 : (r < 0.125 ? 3.0 : 2.0));
        if (part == 3.0) sd = 0.125 - r;
        if (part == 2.0) sd = min(max(sd, arm), r - 0.125 + 0.01);
        sd *= size;
        float mid = 0.515, small = min(0.265, mid * sin(min(0.5 * sector, 1.57)) - 0.020 - 0.035 * gHeavy);
        vec2 p = r * vec2(cos(b), sin(b)) - vec2(mid, 0.0);
        float share = clamp(gPlanets - float(i), 0.0, 1.0);
        if (sd > 0.0 || share <= 0.0 || small < 0.06) return vec3(sd, part, float(i));
        small *= share;
        float in_ = small - length(p);
        if (in_ < 0.0) return vec3(max(sd, in_ * size), part, float(i));
        q = p / small;
        size *= small;
        turn = -turn * 1.5 + 0.4 * float(i);
        n = i == 0 ? 5.0 : 4.0;
    }
    return vec3(sd, part, 4.0);
}

/** A ring in its own flat coordinates, one cell wide and one high, three kinds in turn. */
vec3 ring(vec2 q, float number) {
    float kind = mod(number, 3.0), way = mod(number, 2.0) * 2.0 - 1.0;
    float x = fract(q.y + way * gTick * 0.25) - 0.5, y = q.x;
    float band = min(y - 0.05, 0.95 - y);
    if (kind < 0.5) {
        // A toothed ring with slots.
        float t = cos(MB_TAU * 4.0 * x);
        float sd = min(y - 0.10, 0.84 + 0.055 * smoothstep(-0.4, 0.4, t) - y);
        float x2 = abs(fract(2.0 * x + 0.5) - 0.5) * 0.5;
        float slot = length(vec2(x2, max(abs(y - 0.46) - 0.12, 0.0))) - 0.17 + 0.04 * gHeavy;
        return vec3(min(sd, slot), 0.0, 0.0);
    }
    if (kind < 1.5) {
        // Jewels in their settings.
        vec2 p = vec2(x, y - 0.5);
        float r = length(p);
        float set_ = 0.40 - r, stone = 0.17 + 0.10 * gInlay - r;
        float x2 = abs(abs(x) - 0.5), rail = 0.05 - abs(abs(y - 0.5) - 0.39);
        float bead = 0.11 - length(vec2(x2, abs(y - 0.5) - 0.20));
        if (stone > 0.0) return vec3(stone, 3.0, 0.0);
        float sd = max(min(set_, -stone + 0.01), max(rail, bead));
        return vec3(sd, 2.0, 0.0);
    }
    // Two waves plaited.
    float w = 0.27 * cos(MB_TAU * x), a = 0.085 * gHeavy - abs(y - 0.5 - w) * 0.62, b = 0.085 * gHeavy - abs(y - 0.5 + w) * 0.62;
    float gem = 0.15 * gInlay - length(vec2(x, y - 0.5)), rail = 0.045 - abs(abs(y - 0.5) - 0.42);
    float sd = max(max(a, b), rail);
    if (gem > sd) return vec3(gem, 3.0, 0.0);
    return vec3(sd, a > b ? 1.0 : 0.0, 0.0);
}

/** The room the metal mirrors: a warm lamp, a cool floor, strips of light between. */
vec3 room(vec3 r, float hue) {
    float a = 3.0 * r.x + 2.0 * r.z, u = r.y;
    float strip = smoothstep(0.55, 0.95, sin(a * 1.9 + 4.0 * u + 0.3 * gHalf));
    vec3 c = mix(ink(hue + 0.52) * 0.10, ink(hue + 0.05) * 0.55, smoothstep(0.1, 0.95, u));
    c += ink(hue + 0.16 + 0.10 * a) * strip * 0.75;
    c += ink(hue + 0.45) * smoothstep(0.6, 0.98, sin(a * 1.1 - 3.0 * u + 1.7)) * 0.45;
    return c;
}

/** From the round picture to the plane of c; d how much it grows and turns there. */
vec2 chart(vec2 x, float round_, float flip, out vec2 d) {
    float cs = cos(flip), sn = sin(flip);
    vec2 below = vec2(cs, 0.0) - sn * x;
    vec2 m = over(cs * x + vec2(sn, 0.0), below);
    d = over(vec2(1.0, 0.0), mul(below, below));
    float a = 1.0 - 0.5 * round_, b = 0.25 * round_;
    d = mul(d, vec2(a, 0.0) - 2.0 * b * m);
    return a * m - b * mul(m, m);
}
/** Where a point of c lies in the round picture (before it is turned inside out). */
vec2 unchart(vec2 c, float round_) {
    float a = 1.0 - 0.5 * round_, b = 0.25 * round_;
    return over(2.0 * c, vec2(a, 0.0) + root(vec2(a * a, 0.0) - 4.0 * b * c));
}
/** The point of the heart's edge at angle a (in turns), pushed out by e. */
vec2 shore(float a, float e) {
    vec2 m = (1.0 + e) * turned(MB_TAU * a);
    return 0.5 * m - 0.25 * mul(m, m);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = clamp(SND_PRESENCE, 0.0, 1.0), pump = 2.0 * k0;
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * live;
    float mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.45);
    float beat = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    // An escapement: held, released, a little too far, and back.
    float go = smoothstep(0.0, 0.42, beat);
    go += 0.22 * sin(MB_TAU * clamp((beat - 0.12) / 0.75, 0.0, 1.0)) * (1.0 - beat) * k0;
    gTick = SND_BEAT_COUNT + mix(beat, go, 0.35 + 0.5 * k0);
    gHalf = mt;
    float drop = SND_IN_DROP, held = SND_IN_BUILD, climb = min(SND_CLIMB, 6.0), sect = SND_SECTION_GLIDE;

    float tone = 0.09 + 0.60 * (k3 - 0.5) + 0.17 * sect + 0.012 * bars + 0.06 * climb * held + 0.42 * drop;
    for (int i = 0; i < MB_INKS; i++) {
        float x = float(i) / float(MB_INKS);
        float t = tone + 0.12 * sin(MB_TAU * x) + 0.45 * smoothstep(0.30, 0.44, x) * smoothstep(0.88, 0.72, x);
        vec3 c = 0.5 + 0.5 * cos(MB_TAU * (vec3(0.0, 0.31, 0.64) + t));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.9);
        gInk[i] = mix(c, pal(t), mix(0.2, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
    gHeavy = mix(1.9, 0.5, k4) * (1.0 - 0.25 * uFrontLayer);
    gInlay = clamp(2.0 * k1, 0.0, 1.0) * (0.75 + 0.5 * k1);
    gPlanets = 4.2 * k1 + 1.5 * max(uSpawn, uFractal) + 0.15 * climb * held;

    // ---- where we are: the whole set, then bulb after bulb, then inside out -------------------------------------------
    float round_ = clamp(mix(0.02, 1.0, smoothstep(0.0, 3.0, climb) * held) + 1.4 * (k4 - 0.5) + uMorph, 0.02, 1.0);
    round_ = mix(round_, 1.0, drop);
    float flip = (1.5707963 + 0.5 * (k4 - 0.5)) * drop;
    // The bulbs of the build: 1/3, 2/5, 3/8, 5/13, by angle and by size.
    float s = clamp(climb, 0.0, 4.0), at = 0.3333, wide = 0.62;
    at = mix(at, 0.4, smoothstep(0.8, 1.8, s));
    at = mix(at, 0.375, smoothstep(1.9, 2.9, s));
    at = mix(at, 0.3846, smoothstep(3.0, 4.0, s));
    wide = mix(wide, 0.20, smoothstep(0.0, 1.4, s));
    wide = mix(wide, 0.10, smoothstep(1.4, 3.0, s));
    wide = mix(wide, 0.060, smoothstep(3.0, 4.6, climb));
    float trip = 0.62 * bars, sway = 0.3 + 1.4 * k2;
    float near_ = clamp((0.5 + 0.5 * sin(1.9 * bars - 0.8)) * (0.4 + 1.2 * k2), 0.0, 1.2);
    vec2 cv = mix(vec2(-0.50, 0.03), shore(0.35 + 0.05 * sin(1.1 * trip), 0.10), near_);
    float zv = 1.42 * exp(-1.3 * near_);
    vec2 cb = shore(at, 0.80 * wide);
    float in_ = held * smoothstep(0.0, 0.9, climb);
    vec2 aim = mix(unchart(cv, round_), unchart(cb, round_), in_);
    float zoom = exp(mix(log(zv), log(wide), in_));
    aim = mix(aim, 0.42 * turned(1.3 * bars), drop);
    zoom = exp(mix(log(zoom), log(0.72 + 0.12 * sin(1.7 * bars)), drop)) * exp2(-1.8 * (k5 - 0.5)) * (1.0 - 0.15 * uCamDolly);
    float spin = 0.5 + 0.45 * sway * sin(0.9 * trip) + 0.35 * climb * held + 0.55 * drop * bars;
    vec2 frame = zoom * turned(spin);

    // ---- the eye ------------------------------------------------------------------------------------------------------
    float tilt = 0.72 + 0.14 * sin(0.7 * trip) - 0.20 * drop;
    vec3 ro = vec3(0.35 * sin(0.8 * trip), 2.05, -2.05 * tilt);
    vec3 fw = normalize(vec3(0.0, -0.1, -0.12) - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw)), up = cross(fw, rt);
    float focal = uCamFocal * mix(0.85, 1.0, clamp(uSceneView.x, 0.45, 1.0));
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    rd.y = min(rd.y, -0.03);
    float px = 1.3 / (uResolution.y * max(focal, 0.2));

    float bend = 0.05 * uWarp + 0.04 * uTurbulence;
    float steep = (1.0 + 0.5 * pump * (bass - 0.45));
    int fine = 24 + int(clamp(uSteps, 32.0, 128.0) * mix(0.5, 0.75, in_ * (1.0 - drop)));

    // ---- down to the set, which is a table, and past its edge down the slope ---------------------------------------------
    float t = -ro.y / rd.y, floor_ = (-MB_DEEP - ro.y) / rd.y, fall = -rd.y, run = length(rd.xz);
    vec2 d;
    for (int i = 0; i < 34; i++) {
        vec3 p = ro + rd * t;
        vec2 q = p.xz + bend * sin(3.0 * p.zx + 0.4 * mt);
        vec2 c = chart(aim + mul(frame, q), round_, flip, d);
        float far = away(c, fine) / max(length(d) * zoom, 1e-7);
        float gap = p.y + steep * far;
        if (gap < 0.0015 * t || t > floor_) break;
        t += 0.9 * gap / (fall + steep * run);
    }
    t = min(t, floor_);

    // ---- what is there; and where it is a gap, the works below it ------------------------------------------------------
    vec3 L = normalize(vec3(0.55 * sin(0.37 * mt), 0.75, 0.55 * cos(0.31 * mt)));
    vec3 col = vec3(0.0);
    float through = 1.0;
    float wave = 3.2 * (1.0 - sqrt(kick)), waveOn = pump * smoothstep(0.02, 0.5, kick);
    for (int layer = min(int(uSteps), 0); layer < 2; layer++) {
        bool below = layer == 1 || t >= floor_ - 1e-4;
        if (below) t = floor_;
        vec3 p = ro + rd * t;
        vec2 q = p.xz + bend * sin(3.0 * p.zx + 0.4 * mt), c;
        if (below) {
            // The second clock: the same set seen elsewhere, larger, turning the other way.
            vec2 f2 = (0.34 + 0.05 * sin(0.5 * trip)) * turned(-0.6 * spin - 0.8);
            c = growBackdrop(vec3(mul(f2, q) + vec2(-0.45 + 0.2 * sin(0.3 * trip), 0.62 + 0.1 * cos(0.4 * trip)), 0.0), 0.05).xy;
            d = f2;
        } else {
            c = chart(aim + mul(frame, q), round_, flip, d);
            d = mul(d, frame);
        }
        reading(c, below ? 48 : fine + 40);
        vec2 g = mul(gGrad, d);
        float grow = max(length(g), 1e-6), f = px * t * grow / max(abs(rd.y), 0.3);
        vec2 at_ = gAt;
        float number = gCount, out_ = gKind == 0 ? 1.0 : 0.0;
        float spokes = number < 1.5 ? 6.0 : (number < 2.5 ? 4.0 : (number < 9.5 ? number : 5.0 + mod(number, 4.0)));
        float turn = (mod(number, 2.0) * 2.0 - 1.0) * gTick * MB_TAU / spokes * (number < 1.5 ? 0.25 : 0.5);
        // The relief: the form and its slope from three readings.
        vec3 got = vec3(0.0), one = vec3(0.0);
        float e = max(0.6 * f, 0.004);
        if (gKind < 2) {
            for (int i = min(int(uSteps), 0); i < 3; i++) {
                vec2 o = at_ + e * vec2(i == 1 ? 1.0 : 0.0, i == 2 ? 1.0 : 0.0);
                vec3 w = gKind == 1 ? wheel(o, spokes, turn) : ring(o, number);
                if (i == 0) one = w;
                float edge = max(w.x, 0.0);
                float h = w.y > 2.5 ? sqrt(max(edge * 0.5, 0.0)) : 0.09 * (1.0 - exp(-edge / 0.022));
                if (i == 0) got.x = h; else if (i == 1) got.y = h; else got.z = h;
            }
        }
        float keep = smoothstep(0.45, 0.10, f);
        vec2 sl = keep * clamp((got.yz - got.x) / e, -2.5, 2.5);
        // Back to the world: the coordinates are drawn without bending an angle, so only a turn is left.
        vec2 turn_ = vec2(g.x, -g.y) / grow;
        vec2 lean = mul(turn_, sl);
        if (gKind == 0) lean -= turn_ * (below ? 0.12 : min(steep, 1.0) * 0.55);
        vec3 n = normalize(vec3(-lean.x, 1.0, -lean.y));

        float seen = clamp(dot(n, -rd), 0.0, 1.0), fre = pow(1.0 - seen, 4.0);
        vec3 r = reflect(rd, n);
        float dif = max(dot(n, L), 0.0), spec = pow(max(dot(r, L), 0.0), 60.0);
        float lift = below ? 0.45 : 0.0;
        float hue = lift + (gKind == 1 ? 0.13 * mod(number, 5.0) + 0.17 * one.z : 0.08 + 0.055 * number) + 0.10 * one.y;
        float note = sndChroma(mod(gKind == 1 ? number * 7.0 : number, 12.0));
        note *= note * live * pump;
        vec3 metal = mix(ink(hue), vec3(1.0, 0.93, 0.82), 0.16);
        vec3 c0 = metal * (0.05 + 0.50 * dif) + room(r, hue) * mix(metal, vec3(1.0), 0.25 + 0.75 * fre) * 1.15;
        c0 += spec * (0.7 + 1.3 * hat) * vec3(1.0, 0.95, 0.88);
        if (one.y > 2.5) {
            vec3 stone = ink(hue + 0.42);
            c0 = stone * (0.25 + 0.55 * dif + 1.1 * note + 0.5 * fre) + spec * 1.6 + room(r, hue + 0.4) * 0.35;
        }
        // Engraved lines, as fine as can be seen.
        float lines = gKind == 1 ? length(at_) * 60.0 : at_.x * 24.0;
        float fl = f * (gKind == 1 ? 60.0 : 24.0);
        c0 *= 1.0 - 0.45 * k1 * 2.0 * (1.0 - smoothstep(0.12, 0.45, fl)) * smoothstep(0.25, 0.05, abs(fract(lines) - 0.5)) * step(one.y, 2.5) * step(0.03, one.x);
        c0 += metal * note * 0.30;
        // A bevel darkens toward the gap, then the light from below catches its lip.
        float lip = one.x / max(f, 0.004);
        float solid = gKind == 2 ? 1.0 : smoothstep(-0.6, 0.6, lip);
        float rimLight = exp(-abs(one.x) / (min(0.012, 6.0 * f) + f)) * min(1.0, 0.03 / f);
        vec3 glow = ink(hue + 0.33) * rimLight * (0.35 + 0.7 * hat);
        // Too small to see: its mean colour, and the edge of the set as a line of light.
        vec3 mean = ink(hue) * (gKind == 1 ? 0.45 : 0.32);
        // The antennae are finer than any pixel: a line of light where they run, dark close by.
        float fila = gKind == 2 ? 1.0 : smoothstep(0.7, 3.5, f);
        if (gKind != 1) mean = mix(mix(mean, ink(0.04 * number + 0.5) * 0.10, smoothstep(0.12, 0.5, f)), ink(0.36 + lift + 0.012 * number) * 1.15 + 0.08, fila);
        if (gKind == 2) keep = 0.0;
        solid = mix(1.0, solid, keep);
        c0 = mix(mean, c0 + glow, keep);
        // The gap between a wheel and the next is where the light comes up.
        if (gKind == 1) {
            float shore_ = (1.0 - length(at_));
            c0 += ink(hue + 0.38) * exp(-shore_ / (min(0.018, 5.0 * f) + 0.7 * f)) * 0.8 * min(1.0, 0.10 / f + 0.3);
        }
        float rw = length(p.xz) - wave;
        float lamp = 1.0 + 1.6 * waveOn * exp(-7.0 * rw * rw) * smoothstep(3.2, 1.8, wave);
        if (below) {
            float hollow = 0.55 + 0.25 * snare * pump + 0.5 * uBackLayer;
            // Under the second clock only light: ink that runs, in contours.
            vec2 w = 1.6 * p.xz + aim;
            w += 0.55 * sin(1.7 * w.yx + vec2(0.31, -0.23) * mt) + 0.28 * sin(3.9 * w.yx + vec2(-0.4, 0.27) * mt + 1.7);
            float v = 0.5 + 0.5 * sin(2.3 * w.x + 1.9 * w.y + 0.2 * mt), con = 0.5 + 0.5 * cos(MB_TAU * 7.0 * v);
            vec3 pool = mix(ink(0.30 + 0.30 * v) * 0.25, ink(0.42 + 0.30 * v) * 1.1, con * con * con);
            vec3 under = c0 * solid * 0.58 + (1.0 - solid) * pool * 0.60;
            col += through * under * hollow * lamp;
            break;
        }
        // The far side of the table goes into the haze.
        float haze = 1.0 - exp(-0.035 * t * t * 0.4);
        c0 = mix(c0, ink(0.55) * 0.12, clamp(haze - 0.15, 0.0, 0.6));
        col += solid * c0 * lamp;
        through = 1.0 - solid;
        if (through < 0.02) break;
    }

    col *= 1.0 - 0.25 * smoothstep(0.8, 2.1, length(uv));
    col = max(col, 0.0) * 1.35;
    col = col / (1.0 + 0.50 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.25), 1.0);
}
