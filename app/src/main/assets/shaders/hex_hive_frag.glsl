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

// Hex Hive: a comb of hexaflexagons, six-sided cells that fold in through their own middle and open on a hidden face.
//
// Fractal family: a flexagon hive that carries itself. On every face of every cell stands a whole small comb, in every cell of
// that a smaller one, and in those a smaller one still.
//
// A flexagon is six stiff triangles hinged in a ring. Every second spoke sinks, the cell draws up into a standing star
// of three leaves, and then it opens again from the middle, and what was hidden lies on top. This is done as paper
// does it: the triangles keep their size and shape at every moment (flex()).
//
// The hive is a vault, lit from within its cells, with a greater hive outside it. With each bar of a build it rolls further over us, until
// it is a closed tube. The drop bursts the tube, and the cells become the walls of rooms: truncated octahedra, eight cells and
// six windows to a room, that fill all of space. The rooms lock shut, and fold open into one another, and lock again, and we
// swim through the windows (rooms()).
//
// Music: the mids fold the cells; a kick runs outward through the hive and every cell it passes gapes and shines; the
// snare turns all the small cells over; the bass swells the small combs; each cell is a note and burns when it sounds; the hats
// glint on the hinges; the bars of a build close the vault.
// Morph leaves the cells further open, Warp winds the tube, Turbulence sets them out of step, Spawn raises the small
// combs, Fractal adds a generation, Front and Back layer swell the near and the far hive.
// Knobs: 0 PULSE how far a kick makes cells gape, 1 TEXTURE small combs and print, 2 FLOW how fast they fold, 3 TONE hues,
// 4 BUILD how far they stand open, 5 SPACE from a low open floor to a closed tube.
// Cost: at most 90 steps; at each one triangle of one great cell and, close to it, one small cell.

#define HX_TAU 6.2831853
#define HX_STEPS 90
/** So many cells go round the tube, and its radius, which follows from that. */
#define HX_ROUND 18.0
#define HX_R 4.9618
/** How many small cells lie along the edge of a triangle. */
#define HX_FINE 4.0
/** The rooms of the drop are so much smaller than the vault's cells would make them. */
#define HX_SMALLER 1.45

const vec2 HX_GRID = vec2(3.0, 1.7320508);

vec3 gRamp[12];
vec3 gGold;
float gPulse;
float gDrop;
float gClimb;
float gFold;
float gFineFold;
float gRest;
/** How far the drop's cells have drawn open, together. */
float gBreath;
float gFront;
float gFrontOn;
float gHeave;
float gLoose;
float gFineHigh;
float gSwell;
float gWind;
/** How far up its sides the vault reaches, as an angle. */
float gReach;
float gPixel;
vec3 gEye;
/** Our own angle in the tube. */
float gEyeTurn;

// What the last map read met.
/** 0 the great faces, 1 the rims of small cells, 2 hinges, 3 the caps of small cells. */
float gPart;
/** The number that names the face shown, the cell's own chance number, the small cell's. */
vec3 gName;
/** Place on what was met, how large that is, how far in from its edge. */
vec4 gSpot;
float gWave;
/** Light that stands in the open cells here. */
float gInner;
/** How far the cell met has come into being; at the vault's brink they fade. */
float gThere;

mat2 hxRot(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, -s, s, c);
}

float chance(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1130, 0.0973) + 0.137);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

vec3 hue(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gRamp[0], gRamp[1], gRamp[2], gRamp[3]) * a + mat4x3(gRamp[4], gRamp[5], gRamp[6], gRamp[7]) * b + mat4x3(gRamp[8], gRamp[9], gRamp[10], gRamp[11]) * c;
}

/** The place in the nearest cell of a honeycomb whose cells reach 1 from middle to corner. id is that cell's middle. */
vec2 comb(vec2 p, out vec2 id) {
    vec2 a = floor(p / HX_GRID + 0.5) * HX_GRID;
    vec2 b = (floor(p / HX_GRID) + 0.5) * HX_GRID;
    vec2 u = p - a;
    vec2 v = p - b;
    bool first = dot(u, u) < dot(v, v);
    id = first ? a : b;
    return first ? u : v;
}

/** How far inside its cell a place is. */
float inside(vec2 p) {
    p = abs(p);
    return 0.8660254 - max(p.y, 0.8660254 * p.x + 0.5 * p.y);
}

/** Folds the cell onto one of its six triangles: three mirrors through the middle. */
vec2 wedge(vec2 p) {
    p.y = abs(p.y);
    float d = min(0.8660254 * p.x - 0.5 * p.y, 0.0);
    p -= 2.0 * d * vec2(0.8660254, -0.5);
    return vec2(p.x, abs(p.y));
}

/** How far outside a triangle of side 1 with corners (0, 0), (1, 0) and (0.5, 0.866). */
float three(vec2 p) {
    return max(-p.y, max(0.5 * p.y - 0.8660254 * p.x, 0.8660254 * (p.x - 1.0) + 0.5 * p.y));
}

/** How far in from its outer side, the one that faces the next cell, a place in that triangle is. */
float outer(vec2 p) {
    float flat6 = 0.8660254 * (1.0 - p.x) - 0.5 * p.y;
    float round6 = 0.94 - length(p);
    float k = max(0.16 - abs(flat6 - round6), 0.0);
    return min(flat6, round6) - k * k * 1.5625;
}

/**
 * One cell, folded F times over (its whole part counts the folds done). Returns the place in the triangle's own frame:
 * along it, across it, out of it. The middle corner and the far corner change places half way through a fold;
 * all three sides stay 1 long all the while.
 */
vec3 flex(vec3 p, float F, out float face, out float open, out float up) {
    float n = floor(F);
    float f = F - n;
    if (mod(n, 2.0) > 0.5) p.xy = -p.xy;
    p.xy = wedge(p.xy);
    float s = 1.0 - abs(2.0 * f - 1.0);
    float v = cos(1.5707963 * s);
    float a = sin(1.5707963 * s);
    float m = (v + 3.4641016 * a * a) / (4.0 - 3.0 * v * v);
    float b = sqrt(max(1.0 - m * m, 0.0));
    up = f < 0.5 ? 1.0 : -1.0;
    vec3 mid = vec3(0.0, 0.0, up * b);
    vec3 far = vec3(0.5 * v, 0.8660254 * v, up * (b - a));
    vec3 x = vec3(m, 0.0, 0.0) - mid;
    vec3 z = cross(x, far - mid) / 0.8660254;
    vec3 q = p - mid;
    vec3 o = vec3(dot(q, x), dot(q, cross(z, x)), dot(q, z));
    // The side we see: this fold's face before the middle opens, the next one after; and the other beneath.
    // Keeps the drawing on a face in place while its corners change their parts.
    if (up < 0.0) o.xy = vec2(0.5 * o.x + 0.8660254 * o.y, 0.8660254 * o.x - 0.5 * o.y);
    face = n + (up * o.z > 0.0 ? 0.0 : 1.0);
    open = s;
    return o;
}

/** The small comb on a face: at is the place on it, h how high over it. Keeps what it met if it is the nearer. */
float small(vec2 at, float h, float d, float seed, float tall, float apart, float px) {
    const float size = 1.0 / (HX_FINE * 1.7320508);
    float seen = smoothstep(0.17, 0.07, px / size) * gFineHigh * tall;
    if (seen < 0.02) return d;
    // No small cell stands higher than this.
    float top = (0.17 + 0.36 * clamp(uKnob[1], 0.0, 1.0) + 1.5 * gSwell) * size * seen;
    if (h > top + 0.03) return min(d, h - top);
    vec2 id;
    vec2 c = comb(at.yx / size, id);
    float edge = inside(c);
    // The next small cell may be another height: go no further than to it.
    float next = max(max(edge, 0.0) * size, h - top) + 0.010 + 2.0 * px;
    d = min(d, next);
    // Only whole cells.
    if (outer(id.yx * size) < 0.17) return d;
    float own = chance(floor(id * vec2(2.0, 1.1547005) + 0.5) + 7.0 * seed);
    float T = gFineFold + own + 0.21 * seed;
    float over = smoothstep(0.5, 1.0, fract(T));
    float high = (0.12 + 0.36 * clamp(uKnob[1], 0.0, 1.0) + gSwell * (0.5 + own)) * seen;
    float lift = h / size;
    float rim = length(max(vec2(abs(edge - 0.13) - 0.035, lift - high), 0.0)) - 0.045;
    // The cap swells in the middle while it turns over.
    float cap = (lift - seen * (0.10 + 0.55 * sin(3.1415927 * over)) * smoothstep(0.15, 0.80, edge)) * 0.6;
    // In a fold two combs face each other: each ends just short of the middle, apart away from here.
    float e = max(min(rim, cap) * size, max(three(at), 0.014 - apart));
    if (e < d) {
        gPart = rim < cap ? 1.0 : 3.0;
        gName = vec3(floor(T) + step(0.8660254 - edge, over), gName.y, own);
        gSpot = vec4(c, size, edge);
        return e;
    }
    return d;
}

/** One great cell with all it carries, folded F times. */
float cell(vec3 p, float F, float seed, float px) {
    float face;
    float open;
    float way;
    vec3 o = flex(p, F, face, open, way);
    float side = outer(o.xy);
    // Lying flat it is a shallow bowl.
    o.z += 0.17 * (1.0 - open * open) * smoothstep(0.0, 0.75, side);
    face = floor(F) + (way * o.z > 0.0 ? 0.0 : 1.0);
    float t = three(o.xy);
    float d = length(max(vec2(max(t, -side) + 0.05, abs(o.z) - 0.025), 0.0)) - 0.012;
    gPart = 0.0;
    gName = vec3(face, seed, 0.0);
    gSpot = vec4(o.xy, 1.0, side);
    gInner = exp(-3.0 * dot(p, p)) * smoothstep(0.05, 0.5, open);
    vec2 g = wedge(p.xy);
    if (mod(floor(F), 2.0) > 0.5) g = wedge(-p.xy);
    d = small(o.xy, abs(o.z) - 0.033, d, seed + face, 1.0 - 0.6 * open, min(g.y, 0.8660254 * g.x - 0.5 * g.y) + 0.02 * (1.0 - smoothstep(0.0, 0.25, open)), px);
    // Hinges and rim; far off they stay as wide as they can be seen.
    float hinge = max(length(vec2(side - 0.05, o.z)) - 0.040 - 0.5 * px, t);
    hinge = min(hinge, max(length(vec2(t + 0.02, o.z)) - (0.014 + 0.3 * px) * smoothstep(0.03, 0.30, open), 0.02 - side));
    if (hinge < d) {
        d = hinge;
        gPart = 2.0;
        gSpot = vec4(o.xy, 1.0, side);
    }
    return d;
}

/** The hive rolled up: q is along the tube, round it, and in from its wall. round_: how many cells go round it. */
float sheet(vec3 q, float seed, float round_, float px) {
    vec2 id;
    vec2 c = comb(q.xy, id);
    vec2 key = floor(id * vec2(0.6666667, 1.1547005) + 0.5);
    key.y = mod(key.y, 2.0 * round_);
    float own = chance(key + 31.0 * seed);
    float turn = id.y * HX_TAU / (round_ * 1.7320508);
    float along = id.x - gEye.x;
    float r = length(vec2(along, 2.0 * HX_R * sin(0.5 * (turn - gEyeTurn)))) - gFront;
    gWave = gFrontOn * exp(-0.7 * r * r) * (1.0 - seed);
    float T = gFold + gLoose * own + 0.5 * sin(0.45 * id.x + turn) + 0.37 * seed;
    float F = floor(T) + smoothstep(0.50, 1.0, fract(T)) + gRest * (0.4 + 1.2 * own) + 0.20 * gWave;
    float edge = inside(c);
    // Cells beyond the vault's brink have not come yet; those at it are just folding in. A drop throws them all off.
    float there = 1.0;
    if (seed < 0.5) {
        there = 1.0 - smoothstep(gReach - 0.45, gReach, abs(turn));
        there *= 1.0 - smoothstep(0.0, 0.5, 1.7 * gDrop - 0.05 * abs(along) - 0.15 * own);
    } else there = 1.0 - smoothstep(0.5, 1.0, gDrop);
    gInner = 0.0;
    gThere = there;
    float gap = max(edge, 0.0) + 0.035 + 2.5 * px;
    if (there < 0.04) return gap;
    float s = mix(0.15, 1.0, there);
    float rise = 0.25 * (seed < 0.5 ? uFrontLayer : uBackLayer) * sin(2.0 * id.x + 6.0 * turn) + 0.14 * gWave - 0.75 * (1.0 - there);
    float d = cell(vec3(c, q.z - rise) / s, F + 0.5 * (1.0 - there), own, px / s) * s;
    return min(d, gap);
}

/** The drop: rooms of eight cells and six windows that fill space. A cell is the wall between two rooms and one for both. */
float rooms(vec3 p, float px) {
    const float wide = 2.8284271;
    vec3 a = p - wide * floor(p / wide + 0.5);
    vec3 b = p - wide * (floor(p / wide) + 0.5);
    bool first = dot(a, a) < dot(b, b);
    vec3 v = first ? a : b;
    vec3 q = abs(v);
    vec3 w = first ? q - 0.70710678 : 0.70710678 - q;
    vec3 f = p - v + 0.70710678 * vec3(v.x < 0.0 ? -1.0 : 1.0, v.y < 0.0 ? -1.0 : 1.0, v.z < 0.0 ? -1.0 : 1.0);
    vec3 key = floor(f * 1.4142136 + 0.5);
    float own = chance(key.xy + 5.0 * key.z);
    vec3 l = vec3(0.70710678 * (w.z - w.x), 0.40824829 * (w.x - 2.0 * w.y + w.z), 0.57735027 * (w.x + w.y + w.z));
    float r = length(f - gEye * HX_SMALLER);
    gWave = gFrontOn * exp(-0.7 * (r - gFront) * (r - gFront));
    // The room we are in is locked shut, so that nothing swings through us; a cell farther off has folded over once, the next
    // twice .. so they fold as we come, and lock as we enter. Bar by bar the whole draws open a little and shuts.
    float off = smoothstep(1.7, 3.4, r);
    float T = 0.34 * max(r - 1.9, 0.0) + off * 0.45 * sin(2.0 * gFold + HX_TAU * own * min(gLoose, 1.0));
    float F = floor(T) + smoothstep(0.25, 1.0, fract(T)) + gBreath * (0.4 + 0.6 * own) + 0.10 * gWave + 0.5 * off * gRest * own;
    float d = cell(l, F, own, px);
    // The rooms' own edges stand fast.
    float edge = inside(l.xy);
    float bar = length(vec2(edge, l.z)) - 0.030 - 0.5 * px;
    if (bar < d) {
        d = bar;
        gPart = 2.0;
        gName = vec3(3.0, own, 0.0);
        gSpot = vec4(l.xy, 1.0, edge);
    }
    return min(d, max(min(min(q.x, min(q.y, q.z)), 1.4142136 - max(q.x, max(q.y, q.z))), 0.0) + 0.04 + 2.0 * px);
}

float map(vec3 p, float px) {
    float d = 1.0e3;
    gThere = 1.0;
    if (gDrop < 0.995) {
        float rho = length(p.yz);
        float phi = atan(p.y, -p.z);
        vec3 q = vec3(p.x, phi * HX_R, HX_R - rho);
        q.y += gWind * p.x;
        q.y -= HX_TAU * HX_R * floor(q.y / (HX_TAU * HX_R) + 0.5);
        q.z -= gHeave * sin(0.8 * p.x + 0.23 * uSoundTimeSped.x) * sin(3.0 * phi + 0.17 * uSoundTimeSped.x);
        const float thick = 0.95;
        if (q.z > thick + 0.25) d = q.z - thick;
        else if (q.z > -1.30) d = min(sheet(q, 0.0, HX_ROUND, px), q.z + 1.36 + 2.5 * px);
        else {
            d = sheet(vec3(q.xy, q.z + 2.70) * 0.5, 1.0, 0.5 * HX_ROUND, 0.5 * px) * 2.0;
            gName.x += 5.0;
        }
        // Round the bend things stand closer together than on the flat.
        d *= 0.80 * clamp(rho / HX_R, 0.3, 1.0);
    }
    if (gDrop > 0.005) {
        vec4 spot = gSpot;
        vec3 name = gName;
        vec3 more = vec3(gPart, gWave, gInner);
        // They close in on us from afar, and always leave us room.
        float yet = max(1.0 - 1.7 * gDrop, 0.0);
        float room = 0.34 + 11.0 * yet * yet - length(p - gEye);
        float e = rooms(p * HX_SMALLER, px * HX_SMALLER) / HX_SMALLER;
        // Where they are still cut off the cut glows.
        if (room > e - 0.012) {
            gPart = 2.0;
            gSpot = vec4(0.0);
            gWave = max(gWave, yet);
        }
        e = max(e, room) * 0.86;
        if (e < d) {
            gThere = 1.0;
            return e;
        }
        gSpot = spot;
        gName = name;
        gPart = more.x;
        gWave = more.y;
        gInner = more.z;
    }
    return d;
}

void setup() {
    float k0 = clamp(uKnob[0], 0.0, 1.0);
    float k1 = clamp(uKnob[1], 0.0, 1.0);
    float k2 = clamp(uKnob[2], 0.0, 1.0);
    float k4 = clamp(uKnob[4], 0.0, 1.0);
    float k5 = clamp(uKnob[5], 0.0, 1.0);
    float drive = clamp(SND_DRIVE * 1.7, 0.0, 1.2);
    float bars = max(SND_BAR_COUNT - 1.0 + smoothstep(0.0, 0.9, SND_BAR_PHASE), 0.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0));
    gPulse = 2.0 * k0;
    gDrop = SND_IN_DROP;
    gClimb = SND_CLIMB;
    gFront = 11.0 * (1.0 - sqrt(kick));
    gFrontOn = smoothstep(0.0, 0.25, kick) * gPulse;
    gFold = (0.03 + 0.22 * k2) * uSoundTimeSped.y + 0.2 * bars;
    gFineFold = (0.04 + 0.24 * k2) * uSoundTimeSped.y + 0.1 * uSoundTimeSped.z + 0.35 * clamp(SND_SNARE_ENV, 0.0, 1.0) * drive * min(gPulse, 1.4);
    gRest = 0.02 + 0.30 * k4 * k4 + 0.02 * min(gClimb, 5.0) + 0.15 * neonForm();
    gBreath = 0.10 * (0.5 - 0.5 * cos(3.1415927 * bars)) + 0.12 * k4 * k4;
    gHeave = 0.10 + 0.08 * SND_MID_ATT * drive * 0.6;
    gLoose = 0.8 + 0.9 * neonChaos();
    gFineHigh = clamp(2.2 * k1 + 0.4 * uSpawn, 0.0, 1.0);
    gSwell = (0.10 + 0.45 * SND_BASS_ATT * drive * 0.6) * (1.0 - 0.6 * gDrop);
    gWind = 0.10 * sin(0.35 * bars) + 0.6 * neonFlow();
    gReach = 1.95 + 0.42 * min(gClimb, 5.0) + 2.6 * (k5 - 0.5);
    float tone = 0.42 + 0.68 * neonKnob(3) - 0.10 * SND_SECTION_GLIDE - 0.006 * uSoundTimeSped.y - 0.050 * min(gClimb, 6.0) + 0.15 * gDrop;
    gGold = mix(neonPal(vec3(1.0, 0.55, 0.12), tone), vec3(1.0, 0.62, 0.22), 0.55);
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0;
        float h = tone + 0.20 * sin(HX_TAU * t) + 0.06 * sin(2.0 * HX_TAU * t);
        vec3 own = 0.5 + 0.5 * cos(HX_TAU * (h + vec3(0.0, 0.33, 0.67)));
        own = neonPal(own * own * (3.0 - 2.0 * own), h);
        // Grass green turns to jade.
        float grass = max(own.g - max(own.r, own.b), 0.0);
        own += grass * vec3(0.10, -0.22, 0.52);
        gRamp[i] = max(mix(vec3(dot(own, vec3(0.299, 0.587, 0.114))), own, 1.15), 0.0);
    }
}

/** The comb as print: in every cell a whole smaller comb. x the rims, y the light in the cells, z which. */
vec3 print(vec2 p, float w, float seed) {
    vec3 sum = vec3(0.0);
    float weight = 1.0;
    for (int i = 0; i < 2 + int(uFractal * 1.5); i++) {
        vec2 id;
        vec2 c = comb(p, id);
        float own = chance(floor(id * vec2(2.0, 1.1547005) + 0.5) + seed + 3.0 * float(i));
        float over = smoothstep(0.4, 1.0, fract(gFineFold * 0.8 + own));
        float e = inside(c);
        float seen = smoothstep(0.35, 0.08, w);
        sum.x += weight * seen * smoothstep(0.09 + 1.2 * w, 0.05, e);
        sum.y += weight * seen * smoothstep(0.10, 0.75, e) * (0.35 + 0.65 * smoothstep(0.02 + w, -0.02 - w, abs(0.8660254 - e - 0.75 * over) - 0.08));
        sum.z += weight * seen * (own - 0.5);
        weight *= 0.6;
        // Turned a twelfth and twice the square root of three finer, the smaller comb fits into every cell alike.
        p = hxRot(0.5235988) * c * 3.4641016;
        w *= 3.4641016;
    }
    return sum;
}

void main() {
    vec2 uv = growBirths2(view());
    setup();
    float bars = max(SND_BAR_COUNT - 1.0 + smoothstep(0.0, 0.9, SND_BAR_PHASE), 0.0);
    float lift = 1.0 - exp(-0.4 * gClimb);
    float go = smoothstep(0.0, 1.0, gDrop);
    // In the vault: now low by its floor, now up along one side; its far end always in sight. The tube's middle is y 0, z 0.
    float sway = sin(1.25 * bars + 2.3);
    gEyeTurn = 0.75 * sin(0.9 * bars + 0.7);
    float off = mix(2.2 + 0.7 * sway, 0.9, lift);
    float swim = 0.60 * uSoundTimeSped.x + 0.35 * bars;
    vec3 eye = vec3(swim, off * sin(gEyeTurn), -off * cos(gEyeTurn));
    float pitch = 0.24 - 0.16 * sway - 0.10 * lift;
    float head = 0.42 * sin(0.7 * bars + 0.5) * (1.0 - 0.4 * lift);
    // In the drop: from window to window along the rooms' middles.
    vec3 eye2 = vec3(swim, 0.12 * sin(0.9 * bars), 0.12 * cos(0.7 * bars));
    eye = mix(eye, eye2, go);
    pitch = mix(pitch, 0.30 * sin(0.6 * bars + 1.0), go);
    head = mix(head, 0.42 + 0.18 * sin(0.5 * bars), go);
    gEye = eye;
    vec3 fwd = vec3(cos(pitch) * cos(head), cos(pitch) * sin(head), -sin(pitch));
    vec3 right = vec3(sin(head), -cos(head), 0.0);
    vec3 upv = cross(right, fwd);
    float roll = 0.30 * sin(0.55 * bars + 1.0) + go * 0.7 * sin(0.09 * uSoundTimeSped.x);
    vec3 rd = normalize(mat3(right, upv, fwd) * camRayDir(hxRot(roll) * uv * mix(1.15, 1.35, go) / pow(clamp(uSceneView.x, 0.3, 1.0), 0.4)));
    gPixel = 2.0 / (uCamFocal * uResolution.y);

    int count = int(clamp(uSteps * 0.85, 30.0, float(HX_STEPS)));
    float t = 0.03;
    float hitAt = -1.0;
    float used = 0.0;
    float e = 0.0;
    float near = 0.0;
    int tap = 0;
    vec3 nor = vec3(0.0);
    vec3 spot = eye;
    vec3 halo = vec3(0.0);
    vec4 at = vec4(0.0);
    vec3 name = vec3(0.0);
    vec3 more = vec3(0.0);
    const float reach = 24.0;
    // One loop: the march, and once it has met something four readings round the place for the way it faces.
    for (int i = 0; i < count + 4; i++) {
        vec3 k = tap == 0 ? vec3(1.0, -1.0, -1.0) : tap == 1 ? vec3(-1.0, -1.0, 1.0) : tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
        vec3 p = eye + rd * t;
        if (hitAt > 0.0) {
            if (tap > 3) break;
            p = spot + e * k;
        } else if (i >= count || t > reach) break;
        float px = gPixel * t;
        float d = map(p, px);
        if (hitAt > 0.0) {
            nor += k * d;
            tap++;
            continue;
        }
        used += 1.0;
        if (d < 0.7 * px) {
            hitAt = t;
            near = px;
            spot = p;
            e = max(0.6 * px, 5.0e-4);
            at = gSpot;
            name = gName;
            // Close by a wave would only wash the drawing out.
            more = vec3(gPart, gWave * smoothstep(0.3, 3.0, t), gThere);
            continue;
        }
        halo += hue(0.17 * gName.y + 0.30) * gInner * min(d, 0.12) * (1.0 + 2.5 * gWave) * exp(-0.12 * t);
        t += d;
    }

    // What lies behind it all: light at the far end, and in it the comb once more, vast and dim, as print.
    vec2 deep = rd.yz / max(abs(rd.x), 0.2) * 8.0 + 0.35 * uSoundTimeSped.yx;
    vec3 pr = print(deep, 10.0 * gPixel / max(abs(rd.x), 0.2), 11.0);
    float end = exp(-4.0 * dot(rd.yz, rd.yz));
    vec3 back = hue(0.55 + 0.35 * pr.z) * (0.04 + (0.14 + 0.45 * end) * pr.y) + hue(0.30) * pr.x * (0.10 + 0.20 * end) + mix(gGold, hue(0.35), 0.4) * end * end * 0.35;
    vec3 col = back;
    if (hitAt > 0.0) {
        nor = normalize(nor + 1.0e-9);
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        float occ = clamp(1.2 - used / float(count), 0.2, 1.0);
        float lit = sndChroma(floor(name.y * 12.0)) * clamp(SND_DRIVE * 1.6, 0.0, 1.0) * min(0.3 + 0.7 * gPulse, 1.5);
        // A lamp goes ahead of us along the middle.
        vec3 lamp = normalize(vec3(eye.x + 2.2, 0.4, 0.6) - spot);
        float light = clamp(dot(nor, lamp), 0.0, 1.0);
        float shine = pow(max(dot(reflect(rd, nor), lamp), 0.0), 22.0);
        float detail = 2.0 * clamp(uKnob[1], 0.0, 1.0);
        float own = 0.13 * name.x + 0.20 * name.y;
        vec3 em;
        if (more.x > 1.5 && more.x < 2.5) {
            // Far off a hinge is drawn wider than it is, and so much fainter.
            float thin = 0.045 / (0.045 + 0.6 * near);
            // Hinges are wound with thread.
            float wound = 0.5 + 0.5 * sin(70.0 * (at.x + 0.6 * at.y) + 5.0 * dot(nor, vec3(1.0, 2.0, 0.5)));
            wound = mix(wound, 0.5, smoothstep(0.006, 0.020, near));
            em = mix(gGold, hue(own + 0.5), 0.35) * (0.08 + (0.25 + 0.6 * wound) * light * light + 1.0 * shine);
            em += hue(own + 0.28 + 0.12 * nor.z + 0.10 * wound) * (0.12 + 0.36 * wound + 0.9 * lit + 1.2 * more.y + 0.5 * rim);
            em += gGold * (SND_HAT_ENV + 0.25 * SND_TREBLE_ATT) * (0.15 + 1.5 * shine);
            em *= thin;
        } else if (more.x > 2.5) {
            // A small cell's cap: skin over light, and the next comb drawn on it.
            float px = 3.4641016 * near / (at.z * max(ndv, 0.3));
            vec3 pt = print(hxRot(0.5235988) * at.xy * 3.4641016, px, name.z * 9.0);
            float tint = own + 0.16 * name.z + 0.08 * pt.z;
            float glow = smoothstep(0.10, 0.80, at.w);
            // In the drop it is glass: dark at its edge, light welling up in the middle.
            em = hue(tint) * (0.10 * (1.0 - 0.6 * go) + (0.30 + 0.35 * name.z) * mix(glow, 1.7 * glow * glow * ndv, go) + 0.25 * light * (1.0 - 0.7 * go)) * (1.0 - 0.55 * pt.x * min(detail, 1.0));
            em += hue(tint + 0.30) * detail * pt.y * (0.10 + 0.20 * glow);
            em += hue(tint + 0.12) * glow * (0.8 * lit + 0.9 * more.y);
            em += mix(hue(tint + 0.3), vec3(1.0), 0.3) * shine * 0.6;
        } else if (more.x > 0.5) {
            // In the drop the small rims are gold: deep in the shade, and yellow only where the light falls.
            vec3 metal = gGold * gGold * mix(vec3(0.9, 0.75, 0.6), vec3(1.4, 1.75, 1.3), light);
            em = mix(hue(own + 0.36), metal, 0.9 * go) * (0.05 + 0.20 * go + 0.42 * light * light + 0.35 * lit + 0.6 * more.y) + hue(own + 0.6) * rim * 0.4;
            em += mix(hue(own + 0.3), vec3(1.0), 0.3) * shine * 0.7;
        } else {
            // The bare face. Where its small comb is too far off to stand out, it is printed in the same places.
            const float grain = 1.7320508 * HX_FINE;
            vec3 pt = print(at.yx * grain, near * grain / max(ndv, 0.25), name.x + 5.0 * name.y);
            float far = smoothstep(0.07, 0.17, near * grain);
            float tint = own + 0.08 * pt.z + 0.10 * nor.x;
            // Outside the small comb the plate goes over into its rim's colour.
            float border = smoothstep(0.22, 0.10, at.w);
            em = mix(hue(tint), hue(own + 0.36), border) * (0.05 + 0.30 * light * light + 0.26 * far);
            // Seen from close by, the bare parts carry the next comb as an engraving.
            vec3 fine = print(hxRot(0.5235988) * at.yx * grain * 3.4641016, 3.4641016 * near * grain / max(ndv, 0.25), name.x);
            em += (1.0 - far) * detail * (hue(tint + 0.30) * fine.x * (0.10 + 0.22 * light) + hue(tint + 0.14) * fine.y * (0.10 + 0.30 * lit + 0.4 * more.y));
            em += far * detail * (hue(tint + 0.12) * pt.y * (0.30 + 0.9 * lit + 1.0 * more.y) + hue(tint + 0.36) * pt.x * 0.30);
            em += hue(tint + 0.3) * shine * 0.4 + hue(tint + 0.6) * rim * 0.45;
        }
        em *= 0.35 + 0.65 * occ;
        float far = max(hitAt - mix(5.0, 2.5, go), 0.0);
        float fog = 1.0 - exp(-mix(0.035, 0.060, go) * far * far / (1.0 + 0.25 * far));
        // What stands outside the vault lies in the dark.
        float out_ = (1.0 - go) * smoothstep(HX_R + 0.4, HX_R + 1.6, length(spot.yz));
        em *= 1.0 - 0.45 * out_;
        em = mix(back, em, smoothstep(0.05, 0.85, more.z));
        col = mix(em, back + hue(0.6) * 0.03, fog);
    }
    col *= 1.0 + 0.3 * go;
    col += halo * (0.7 + 0.4 * SND_VOL_ATT * 0.6);
    col *= 1.75 * neonGlow();
    float peak = max(col.r, max(col.g, col.b));
    col *= (1.0 - exp(-1.35 * peak)) / max(peak, 1.0e-3);
    fragColor = vec4(grade(col), 1.0);
}
