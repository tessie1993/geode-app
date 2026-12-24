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
//#include lib_neon

// Orb Lattice: balls stacked like oranges, smaller balls in every hole, and smaller ones in the holes that those leave.
//
// Fractal family: balls on balls. One slide takes Kepler's face-centred stacking to the body-centred one and on to the
// cubic one with fillers. The holes between hold smaller balls; every ball carries twelve more, on the ways to its
// neighbours in Kepler's stacking, and those again. Its skin is drawn in circles that touch, seven smaller ones in each,
// and so on. In the drop the same stacking is hollow: the balls are rooms, and what lies between them is their walls.
//
// ---- audio ------------------------------------------------------------------
//
//   kick       a swell runs inward through the lattice and lights the balls it lifts
//   notes      each ball glows from within for a note of its own; the strings of pearls round the way play the scale
//   bass       the balls breathe; in the drop, the doors
//   snare      the lines of the skins light up
//   mids       roll the balls (their clock), and light those lines too
//   hats       the smallest balls glint
//   build      balls swell till they nearly touch, one more generation grows on them, all settling into Kepler's stacking
//   drop       the lattice turns inside out: every ball is a room now, its walls drawn on like the balls were,
//              with round doors from room to room, a lamp in each, and five strings of pearls winding through them
//   section    the colours; the bars slide the stacking and turn the view
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Breath       how far kick, bass and snare move and light the balls
//   TEXTURE  Skin         plain pearls and walls .. circles in circles in circles
//   FLOW     Wring        space wrung one way .. straight .. the other way
//   TONE     Colours      turns the colours round
//   BUILD    Ball size    small balls far apart .. full ones, nearly touching; in the drop the doors
//   SPACE    View width   close by .. a wide view
//
// Speed runs the clocks. Morph slides the stacking back to the cubic one, Warp wrings, Turbulence shakes, Spawn enlarges the
// balls in the holes, Fractal adds a generation, Front layer makes room for the big balls, Back layer clears the distance.
//
// Written from scratch from the published mathematics of sphere packings; no code was taken from any published shader.

#define OL_TAU 6.2831853
#define OL_STEPS 64
#define OL_INKS 12

vec3 gInk[OL_INKS];
vec3 gH;          // half a cell: a ball at 0, its rival at gH
float gRa, gRb;   // their radii when all touch
float gRho;       // how full the balls are, 1 touching
float gDeep;      // how many generations of them
float gDoor;      // the round doors where two rooms touch
float gOpen;      // how far the rooms overlap: the windows between them
float gFront;     // the drop: how near its rooms have come
float gTwist, gShake;
float gWaveAt, gWaveK, gWaveW;
float gPix;
vec3 gEye;
vec3 gClock;

// what olMap() met
float gLevel;     // how many mirrors deep, smooth
float gKind;      // which of the two stackings a ball belongs to; 2 a pearl of the strings
float gLace;      // 0 a ball, 1 the wall of a room
float gScale;
float gSpare;     // how much further than told it is at least, where only the reach of a ball was looked at
float gWave;
vec3 gQ;
float gNote;
float gRoll;      // the balls roll
vec2 gFill;       // the balls in the wide holes and in the narrow ones
float gTint;      // its colour: that of the other stacking's rooms
float gLamp;      // light in the middle of a room
float gMore;      // the drop's further strings
float gString;    // how far from the eye's path the two strings of pearls wind
float gAlong;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** About exp(-14 x x), and cheap. */
float olBump(float x) { float b = max(1.0 - 4.6 * x * x, 0.0); return b * b * b; }

vec3 olTurn(vec3 q, float an) {
    float c = cos(an), s = sin(an);
    q.xy = mat2(c, s, -s, c) * q.xy;
    q.yz = mat2(c, s, -s, c) * q.yz;
    return q;
}
/** The nearest of the twelve ways to a neighbour in Kepler's stacking becomes (1, 1, 0). */
vec3 olWays(vec3 q) {
    q = abs(q);
    if (q.y < q.x) q.xy = q.yx;
    if (q.z > q.x) q.xz = q.zx;
    if (q.y < q.x) q.xy = q.yx;
    return q;
}

/** A ball, on each of its twelve ways a smaller one, and on those again. */
float olBall(vec3 q, float r, float turn, float hue) {
    float best = 1e3;
    for (int i = 0; i < 4; i++) {
        q = olTurn(q, turn);
        float l = length(q), d = l - r;
        if (d < best) { best = d; gSpare = 0.0; gQ = q / max(l, 1e-5); gScale = r; gKind = mod(hue + float(i), 2.0); gLevel = float(i); }
        // Far enough from all that grows on it, that need not be known.
        float reach = l - 1.95 * r;
        if (reach > best) break;
        if (reach > max(0.3 * r, 3.0 * gPix)) { best = reach; gSpare = 0.95 * r; break; }
        // The next ones grow out of it, unless they would be too small to see.
        float g = clamp(gDeep - float(i), 0.0, 1.0);
        float next = r * 0.36 * g * smoothstep(2.5, 5.0, r * 0.36 * g / gPix);
        if (next < gPix) break;
        q = olWays(q) - 0.70710678 * vec3(1.0, 1.0, 0.0) * (r + 0.85 * next);
        r = next;
        turn = -1.4 * turn;
    }
    return best;
}

float olMap(vec3 p) {
    vec3 e = p - gEye;
    float r = length(e);
    float an = gTwist * e.x;
    an *= 0.5;
    float cs = (1.0 - an * an) / (1.0 + an * an), sn = 2.0 * an / (1.0 + an * an);
    float ring = r - gWaveAt;
    gWave = gWaveK * olBump(ring);
    p.yz = gEye.yz + mat2(cs, sn, -sn, cs) * e.yz;
    if (gShake > 0.0001) p += gShake * sin(3.0 * p.yzx + gClock.yzx);
    float soft = 1.0 / (1.0 + 0.6 * abs(gTwist) * min(r, 4.0) + 2.0 * gShake);
    // The drop comes in from afar: beyond gFront the balls have gone and the rooms stand.
    float w = smoothstep(-0.7, 0.3, r - gFront);

    float best = 1e3;
    gLace = 0.0; gLevel = 0.0; gKind = 0.0; gScale = 1.0; gQ = p; gNote = 0.0; gLamp = 0.0; gSpare = 0.0;
    vec3 c = 2.0 * gH;
    if (w < 0.98) {
        // The two stackings and the holes between them: the nearest ball of each of six kinds, and of the two big kinds
        // the next one too: what grows on those reaches over into its neighbour's cell. First only how near each could be:
        // with all that grows on it a ball is 1.95 times as large. Then the nearest, and more only if they can be nearer still.
        vec3 u0 = p - c * floor(p / c + 0.5), s0 = step(0.0, u0) * 2.0 - 1.0, u1 = u0 - gH * s0, f = abs(u0), g = gH - f;
        float z4 = p.z - 0.5 * gH.z;
        z4 -= gH.z * floor(z4 / gH.z + 0.5);
        vec3 n1 = f.x * c.x <= min(f.y * c.y, f.z * c.z) ? vec3(1.0, 0.0, 0.0) : (f.y * c.y <= f.z * c.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
        vec3 n0 = g.x * c.x <= min(g.y * c.y, g.z * c.z) ? vec3(1.0, 0.0, 0.0) : (g.y * c.y <= g.z * c.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
        vec3 u6 = u0 - n0 * c * s0, u7 = u1 + n1 * c * s0;
        vec3 u2 = vec3(u1.xy, u0.z), u3 = vec3(u0.xy, u1.z), u4 = vec3(u1.x, u0.y, z4), u5 = vec3(u0.x, u1.y, z4);
        float grown = 1.95 * (1.0 + 0.16 * gWaveK);
        vec4 big = sqrt(vec4(dot(u0, u0), dot(u1, u1), dot(u6, u6), dot(u7, u7))) - grown * gRho * vec4(gRa, gRb, gRa, gRb);
        vec4 small = sqrt(vec4(dot(u2, u2), dot(u3, u3), dot(u4, u4), dot(u5, u5))) - grown * gFill.xxyy;
        float own = 0.0;
        for (int j = min(int(uLife), 0); j < 8; j++) {
            float mb = min(min(big.x, big.y), min(big.z, big.w)), ms = min(min(small.x, small.y), min(small.z, small.w)), m0 = min(mb, ms);
            if (m0 >= best) break;
            if (m0 > max(0.02, 3.0 * gPix)) { best = m0; gSpare = 0.2; break; }
            vec3 u;
            float full;
            bool of = mb <= ms;
            if (of) {
                bvec4 is = lessThanEqual(big, vec4(mb));
                u = is.x ? u0 : (is.y ? u1 : (is.z ? u6 : u7));
                full = gRho * (is.x || (is.z && !is.y) ? gRa : gRb);
                big = mix(big, vec4(1e3), is);
            } else {
                bvec4 is = lessThanEqual(small, vec4(ms));
                u = is.x ? u2 : (is.y ? u3 : (is.z ? u4 : u5));
                full = is.x || is.y ? gFill.x : gFill.y;
                small = mix(small, vec4(1e3), is);
            }
            // One that the eye comes too near to draws itself in.
            float off = length(p - u - gEye);
            full *= (1.0 + 0.16 * gWaveK * olBump(off - gWaveAt)) * (1.0 - smoothstep(-1.2, -0.2, off - gFront));
            full = min(full, 0.5 * max(off - 0.08, 0.0));
            float d = length(u) - 1.95 * full;
            if (d > best) continue;
            if (d > max(0.02, 3.0 * gPix)) { best = d; gSpare = 0.95 * full; continue; }
            if (full < 0.004) continue;
            vec3 m = p - u;
            m.x = mod(m.x + gAlong + 0.01, 8.0);
            float mine = sin(dot(m, vec3(2.3, 5.1, 7.7)));
            vec3 q0 = gQ; vec4 k0 = vec4(gScale, gKind, gLevel, own); float s0 = gSpare;
            d = olBall(u, full, gRoll + 3.0 * mine, of ? 0.0 : 1.0);
            own = mine;
            if (d < best) best = d; else { gQ = q0; gScale = k0.x; gKind = k0.y; gLevel = k0.z; own = k0.w; gSpare = s0; }
        }
        gNote = mod(floor(6.0 + 5.9 * own) * 7.0 + 5.0 * gLevel, 12.0);
    }
    if (w > 0.02) {
        // Turned inside out: every ball a room, what was left between them its walls.
        vec3 cell = floor(p / c + 0.5);
        cell.x = mod(cell.x + gAlong, 8.0);
        p = abs(p - c * floor(p / c + 0.5));
        vec3 q = p;
        float a = length(p), b = length(p - gH);
        float open = gOpen + 1.0 - smoothstep(0.04, 0.22, r) + 0.05 * gWave;
        float d = max(gRa * open - a, gRb * open - b);
        // Round doors where two rooms touch.
        vec3 u = q - 0.5 * gH, y = q - vec3(gH.x, 0.0, 0.0), z = q - vec3(0.0, gH.y, 0.0);
        d = max(d, gFront - r);
        d = max(d, gDoor - sqrt(min(dot(u, u), min(dot(y, y), dot(z, z)))));
        float room = min(dot(q, q), dot(q - gH, q - gH));
        gTint = dot(q, q) < dot(q - gH, q - gH) ? 0.0 : 1.0;
        gLamp = w * exp(-22.0 * room) * smoothstep(0.55, 0.95, r);
        if (d < best) { best = d; gSpare = 0.0; gLace = 1.0; gLevel = a - gRa < b - gRb ? 0.0 : 1.0; gScale = gRa; gQ = a - gRa < b - gRb ? p / max(a, 1e-4) : (p - gH) / max(b, 1e-4); gNote = mod(5.0 * (cell.x + 3.0 * cell.y + 2.0 * cell.z) + 7.0 * gLevel, 12.0); }
    }
    best *= soft;
    // Two strings of pearls wind round the way ahead; in the drop two wider ones the other way, and a fine one close by.
    float bead = 1e3, off = length(e.yz), x = e.x + gEye.x + gAlong, beadR = 0.0, beadN = 0.0;
    vec3 beadQ = vec3(0.0);
    int beads = gMore > 0.01 ? 6 : ((abs(off - gString) - 0.075) * 0.8 > best ? 0 : 2);
    for (int i = 0; i < beads; i++) {
        int row = i >> 1;
        vec3 how = row == 0 ? vec3(gString, 0.375, 1.0) : (row == 1 ? vec3(0.27, -0.25, 1.25 * gMore) : vec3(0.085, 0.5, 0.40 * gMore));
        // A string too far off to matter is passed over.
        if ((abs(off - how.x) - 0.075 * how.z) * 0.8 > best) continue;
        float k = floor(x * 8.0) + float(i & 1);
        float at = how.y * OL_TAU * k / 8.0 + 1.1 * float(row);
        float c = cos(at), z = sin(at);
        vec3 v = vec3(x - k / 8.0, mat2(c, -z, z, c) * e.yz);
        float side = v.y < 0.0 && row < 2 ? -1.0 : 1.0;
        v.y = (row < 2 ? abs(v.y) : v.y) - how.x;
        float size = how.z * (0.034 + 0.014 * cos(OL_TAU * k / 8.0)) * smoothstep(0.05, 0.22, r) * (1.0 + 0.5 * gWave);
        float d = length(v) - size;
        if (d < bead) { bead = d; beadR = size; beadQ = v / max(length(v), 1e-4); beadN = mod(k * 7.0 + 3.0 * side + 4.0 * float(row) + 12.0, 12.0); }
    }
    if (bead * 0.8 < best) { best = bead * 0.8; gSpare = 0.0; gLace = 0.0; gKind = 2.0; gLevel = 0.0; gNote = beadN; gQ = beadQ; gScale = beadR; }
    return best;
}

/** Circles in circles on a ball: x which of two tones, y the lines. fine: a pixel, on a ball of radius 1. */
vec2 olSkin(vec3 q, float fine, float many) {
    q = olWays(q);
    // Twelve that touch, eight in the threefold gaps between those, six in the fourfold ones.
    vec3 e = vec3(0.70710678, 0.70710678, 0.0), u = vec3(0.0);
    float size = 0.5;
    vec2 v = vec2((q.y - q.x) * 0.70710678, q.z);
    if (dot(v, v) > 0.25) {
        vec3 g = vec3(0.57735027);
        vec2 t = vec2((q.y - q.x) * 0.70710678, (2.0 * q.z - q.x - q.y) * 0.40824829);
        v = t; size = 0.0917;
        if (dot(t, t) > size * size) { v = q.xz; size = 0.2588; }
    }
    v /= size; fine /= size;
    float tone = 0.0, line = 0.0;
    for (int i = min(int(uLife), 0); i < 4; i++) {
        float vis = smoothstep(0.22, 0.07, fine) * clamp(4.0 * many + 0.6 - float(i), 0.0, 1.0);
        if (vis <= 0.0) break;
        float d = 1.0 - length(v);
        line = max(line, smoothstep(0.05 + fine, 0.0, abs(d - 0.05)) * vis);
        tone = mix(tone, 1.0 - tone, smoothstep(0.0, 0.03 + fine, d) * vis);
        if (d < 0.0) break;
        // Seven in one: one in the middle, six round it.
        if (d < 0.6667) {
            v = abs(v);
            v -= 0.6667 * (v.y > 0.57735027 * v.x ? vec2(0.5, 0.8660254) : vec2(1.0, 0.0));
        }
        v *= 3.3; fine *= 3.3;
    }
    return vec2(tone, line);
}

vec3 olSky(vec3 d) {
    vec3 w = d * 2.0;
    for (int i = 0; i < 2; i++) w += 0.5 * sin(w.yzx * (1.4 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + vec3(0.3, 0.2, 0.25) * gClock);
    float v = 0.8 * w.x + 0.7 * w.y - 0.5 * w.z;
    float e = 0.5 + 0.5 * sin(2.0 * v);
    return ink(0.95 + 0.05 * v) * (0.04 + 0.22 * e * e);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = max(min(neonSparkle(), 1.0), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    vec3 clock = uSoundTimeSped;
    gClock = clock;
    float swing = mod(SND_BAR_COUNT, 600.0) + smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float held = 1.0 - exp(-0.5 * SND_CLIMB);
    float pulse = 2.0 * k0;

    float tone = 0.9 * (k3 - 0.5) + 0.02 - 0.13 * sect - 0.03 * SND_CLIMB + 0.05 * SND_CHORD_HUE;
    for (int i = 0; i < OL_INKS; i++) {
        float x = float(i) / float(OL_INKS);
        float t = tone + 0.07 * sin(OL_TAU * x) + 0.45 * smoothstep(0.30, 0.45, x) * smoothstep(0.85, 0.68, x);
        vec3 c = 0.5 + 0.5 * cos(OL_TAU * (vec3(0.0, 0.34, 0.63) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), t);
    }

    // The stacking: 0 cubic with a filler, 1 body-centred, 2 face-centred.
    float st = 1.0 + 0.95 * sin(OL_TAU * 47.0 / 600.0 * swing + 0.4);
    st = mix(st, 2.0, max(min(1.5 * held, 1.0), drop));
    st = clamp(st - 0.9 * neonForm(), 0.0, 2.0);
    float up_ = smoothstep(1.0, 2.0, st), in_ = smoothstep(0.0, 1.0, st);
    gH = vec3(0.5, 0.5, mix(0.5, 0.70710678, up_));
    float hh = length(gH);
    gRa = st < 1.0 ? mix(0.5, 0.4330127, in_) : 0.5 * hh;
    gRb = hh - gRa;
    float xy = 0.5, z2 = gH.z * gH.z, a2 = gRa * gRa, b2 = gRb * gRb;
    gDeep = 1.6 + 1.0 * held + clamp(uFractal, 0.0, 1.0);
    gMore = smoothstep(0.3, 1.0, drop);
    gString = mix(0.21, 0.15, smoothstep(0.0, 1.0, drop));
    float big = (1.0 + 0.09 * pulse * bass) * mix(0.62, 1.3, k4);
    gRho = mix(0.62, 0.80, held) * big;
    // In a hole a ball fills what the big ones leave.
    vec2 gap = sqrt(vec2(min(min(xy, z2), min(z2, xy)), 0.25 + 0.25 * z2)) - max(gRa, gRb) * mix(0.62, 0.80, held);
    gFill = max(gap, 0.03) * vec2(0.62, 0.55) * mix(0.7, 1.15, k4) * (1.0 + 0.4 * clamp(uSpawn, 0.0, 1.0)) * (1.0 - 0.4 * clamp(uFrontLayer, 0.0, 1.0));
    gRoll = 0.25 * clock.y;
    gOpen = 1.065 + 0.03 * pulse * bass + (k1 < 0.5 ? 0.09 : 0.04) * (k1 - 0.5);
    gFront = drop < 0.001 ? 99.0 : mix(8.0, -1.0, pow(drop, 0.6));
    gDoor = mix(0.12, 0.27, k4) * (1.0 + 0.12 * pulse * bass);
    gTwist = 1.2 * (k2 - 0.5) + 0.12 * sin(0.17 * clock.y) + 0.5 * neonFlow();
    gShake = 0.03 * neonChaos();
    gWaveAt = mix(3.4, -0.4, sqrt(kick));
    gWaveK = pulse * smoothstep(0.02, 0.5, kick) * 0.7;

    float go = 0.16 * clock.x + 0.1 * clamp(uCamPos.z, -2.0, 2.0) + 0.3 * uCamDolly;
    vec2 lane = mix(vec2(0.5, 0.25 * gH.z), vec2(0.05 + 0.03 * sin(0.21 * clock.x), -0.05 + 0.03 * cos(0.17 * clock.x)), smoothstep(0.0, 1.0, drop));
    vec3 ro = vec3(mod(go, 1.0), lane);
    gAlong = mod(floor(go), 8.0);
    gEye = ro;
    float yaw = 0.42 + 0.30 * sin(OL_TAU * 71.0 / 600.0 * swing + 2.4), el = 0.3 + 0.35 * sin(OL_TAU * 53.0 / 600.0 * swing + 2.2);
    // In the drop the eye looks ahead, through one door after another.
    float ahead = smoothstep(0.0, 1.0, drop);
    yaw = mix(yaw, 0.20 + 0.10 * sin(0.13 * clock.x), ahead) + uRotation;
    el = mix(el, 0.12 + 0.10 * sin(0.17 * clock.x), ahead);
    vec3 fw = vec3(cos(el) * cos(yaw), cos(el) * sin(yaw), sin(el));
    vec3 rt = normalize(cross(fw, vec3(0.0, 0.0, 1.0)));
    vec3 up = cross(rt, fw);
    float bank = 0.3 + 0.2 * sin(0.21 * clock.x) + 0.6 * smoothstep(0.0, 1.0, drop);
    float cb = cos(bank), sb = sin(bank);
    vec3 rd = normalize(mat3(rt * cb + up * sb, up * cb - rt * sb, fw) * (uCamBasis * vec3(uv * mix(0.7, 1.4, k5), uCamFocal)));
    float px = 1.3 / (uResolution.y * max(uCamFocal, 0.2));
    vec3 key = normalize(0.7 * up - 0.5 * rt - 0.35 * fw);

    vec3 light = mix(ink(0.55), vec3(1.0, 0.92, 0.80), 0.6);     // the one accent beside the pair of colours
    float t = 0.05, t2 = 0.02, seen = 0.0;
    bool hit = false;
    int tap = 0, echo = 0;
    float used = 0.0, was = 0.0, over = 0.0;
    vec3 n = vec3(0.0), q = vec3(0.0), at0 = vec3(0.0), look = rd;
    float level = 0.0, kind = 0.0, laced = 0.0, scale = 1.0, crest = 0.0;
    float kind2 = 0.0, tuned = 0.0;
    vec3 glow = vec3(0.0);     // x the swell, y and z the lamps of either stacking's rooms
    int most = int(clamp(0.65 * uSteps, 40.0, float(OL_STEPS)));
    for (int i = min(int(uLife), 0); i < OL_STEPS + 24; i++) {
        // One loop: first the ray, then three taps for the normal, then the reflection.
        vec3 o = vec3(0.0);
        if (hit) o = vec3(float(tap == 0), float(tap == 1), float(tap == 2));
        gPix = tap == 3 ? px * (t + 3.0 * t2) : px * t;
        float d = olMap(tap == 3 ? at0 + look * t2 : ro + rd * t + o * max(0.8 * px * t, 0.0002));
        if (tap == 3) {
            // A few steps do: how far the last one still had to go says how surely something is met there.
            kind2 = gKind;
            seen = (1.0 - smoothstep(0.02, 0.5, (d + gSpare) / t2)) * (1.0 - smoothstep(0.4, 0.8, t2));
            t2 += d;
            if (++echo > 3 || d < 0.004 || t2 > 0.8) break;
            continue;
        }
        if (hit) {
            n += o * (d - was);
            if (++tap == 3) {
                if (laced > 0.5) break;
                n = normalize(n + 1e-9);
                look = reflect(rd, n);
                at0 = ro + rd * t + n * max(1.5 * px * t, 0.004);
            }
            continue;
        }
        // A step is longer than the way that is known to be free, and taken back when the next ball reaches less far back.
        if (over > 0.0 && d + was < over) { t += was - over; over = 0.0; was = 0.0; continue; }
        used += 1.0;
        float far_ = exp(-0.5 * t);
        glow += vec3(gWave * 0.15, vec2(1.0 - gTint, gTint) * gLamp * 7.0 * far_) * min(d, 0.1);
        if (i == most && d > 6.0 * px * t) break;
        if (d < (0.7 + 0.025 * used) * px * t || i == most) {
            hit = true; was = d;
            level = gLevel; kind = gKind; laced = gLace; scale = gScale; crest = gWave; q = gQ; tuned = gNote;
            continue;
        }
        over = 1.35 * d; was = d;
        t += over;
        if (t > 6.5) break;
    }
    // Through the last door there is light too, in the scene's own colours.
    vec3 inkA = ink(0.02), inkB = ink(0.52);
    glow = inkB * glow.x + mix(inkB, light, 0.12) * glow.y + mix(inkA, light, 0.12) * glow.z;
    vec3 beyond = olSky(rd) + drop * mix(inkB, inkA, 0.5 + 0.5 * sin(5.0 * rd.y + 3.0 * rd.z)) * 0.55;
    vec3 col = beyond;
    if (hit) {
        n = normalize(n + 1e-9);
        look = reflect(rd, n);
        float lit = max(dot(n, key), 0.0), wrap = 0.5 + 0.5 * dot(n, key);
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - c1, 3.0);
        bool pearl = kind > 1.5;
        float note = sndChroma(tuned);
        note = note * note * live;
        // The scene has two colours: one stacking wears the one, its rival the other, and each is drawn on in the other's.
        float shade = 0.02 * min(level, 4.0);
        vec3 one = ink(0.02 + shade), two = ink(0.52 + shade);
        vec3 c;
        float fine = px * t / max(scale, 1e-4);
        // The stacking stands an eighth of a turn round to the skin's own axes: turned so, a circle frames every door.
        if (laced > 0.5) q.xy = 0.70710678 * vec2(q.x + q.y, q.y - q.x);
        vec2 skinned = olSkin(q, fine, k1);
        if (laced > 0.5) {
            // Every dent of the wall is the inside of a ball, and wears its skin.
            float whole = smoothstep(0.30, 0.08, fine);
            float s1 = level;
            float pit = 1.0 - 0.6 * skinned.x;
            vec3 stone = mix(mix(one, two, s1), mix(two, one, s1), 0.85 * skinned.x);
            c = stone * (0.03 + 0.75 * lit + 0.22 * wrap * wrap) * (0.35 + 0.75 * pit);
            c += light * pow(max(dot(look, key), 0.0), 24.0) * 0.35 * whole;
            c += mix(two, light, 0.3) * skinned.y * (0.16 + 0.3 * mids + 1.2 * snare * k0) * (0.3 + 0.7 * c1);
            c += two * hat * skinned.x * 0.30 * c1 * c1;
            c += stone * note * 0.6;
            // The room the eye is in lies in half light; there is a lamp in every other.
            c *= mix(0.70, 1.5, smoothstep(0.45, 0.95, t)) * exp(-0.20 * t);
            c += light * fr * 0.10;
        } else {
            if (kind > 0.5 && !pearl) { vec3 h = one; one = two; two = h; }
            if (pearl) { one = light * 0.8; two = inkA; }
            float line = skinned.y;
            vec3 skin = mix(one, two, 0.7 * skinned.x);
            c = skin * (0.02 + 0.70 * lit + 0.22 * wrap * wrap);
            // Pearl: light from within, a rim, and the neighbours mirrored.
            c += mix(one, light, 0.15) * pow(c1, 3.0) * (0.10 + 0.9 * note * (pearl ? 1.6 : (level < 0.5 ? 0.25 : 1.0)) + (level > 1.5 && !pearl ? 0.6 * hat : 0.0));
            c += mix(two, light, 0.3) * line * (0.22 + 0.35 * mids + 1.4 * snare * k0) * (0.3 + 0.7 * c1);
            vec3 other = kind2 > 1.5 ? light : (kind2 > 0.5 ? inkB : inkA);
            vec3 mirror = mix(olSky(look) * 1.6, other * (0.25 + 0.45 * exp(-3.0 * t2)), seen);
            c = mix(c, mirror, 0.05 + 0.55 * fr);
            c += mix(two, light, 0.4) * fr * fr * 0.55;
            c += light * (pow(max(dot(look, key), 0.0), 60.0) * 0.9 + 0.06 * pow(max(dot(look, key), 0.0), 8.0));
            c *= 1.0 - 0.45 * seen * exp(-14.0 * t2);
        }
        c *= 1.0 + 0.6 * crest;
        c *= 1.0 - 0.75 * smoothstep(12.0, 70.0, used);
        col = mix(c, beyond, 1.0 - exp(-mix(0.17, 0.10, drop) * (1.0 - 0.6 * uBackLayer) * t * t));
    }
    col += glow;
    col /= 1.0 + 0.35 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.6 * neonGlow()), 1.0);
}
