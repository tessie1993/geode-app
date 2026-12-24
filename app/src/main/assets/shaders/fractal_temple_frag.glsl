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

// Fractal Temple: a court of curved temple towers, each one built of towers, at lamplight.
//
// Fractal family: the shekhari spire of northern India. A tower swells and draws in to a ribbed stone and a finial;
// on its faces and its corners stand smaller towers, whole, half sunk in it, row above row; and on theirs again. Its
// plan is square upon square turned against each other, so it passes from a stepped cross to a star.
//
// The court goes on for ever, great and small towers by turns, over a pavement of the towers' own ground plan drawn
// again and again round them. The ground is not flat: a conformal bend (it keeps every angle, and a tower stays a
// tower) curls the whole court up, a little more with every bar of a build, until in the drop it has closed over us
// into a globe, all its spires pointing inward, crowding to one point overhead where all that is endless comes together.
//
// Music: the twelve notes light twelve storeys on every tower; the bass fills their bellies; each kick runs over the
// pavement from the great tower and lifts what it passes; the snare turns the star of the plan; the mids wind the
// towers; the hats spark the finials; each bar of a build sets another row of towers out and bends the ground further.
// Morph sharpens the plan to a star, Warp winds the towers, Turbulence sways them.
// Spawn raises the towers in the lanes, Fractal sets out the last rows, Front and Back layer swell near and far ones.
// Knobs: 0 PULSE bellies and kick, 1 TEXTURE mouldings and small towers, 2 FLOW the winding, 3 TONE hues, 4 BUILD
// slender single spires to heaps of them, 5 SPACE flat endless court to closed globe.
// Cost: at most 84 steps; at each the nearest tower's body and, only where near, five smaller ones, three times over.

#define FT_TAU 6.2831853
#define FT_STEPS 84

/** Where the smaller towers stand on a tower of height 1: out, aside, how high their foot, how large. */
const vec4 KIDS[5] = vec4[5](
    vec4(0.180, 0.000, 0.00, 0.60),
    vec4(0.160, 0.000, 0.27, 0.50),
    vec4(0.145, 0.145, 0.00, 0.44),
    vec4(0.118, 0.118, 0.31, 0.37),
    vec4(0.118, 0.000, 0.50, 0.34));

vec3 gRamp[12];
/** Half the way from one great tower to the next. */
float gCell;
vec3 gGold;
float gGrown[5];
float gCurve;
float gBelly;
float gStar;
vec2 gTurn;
float gWind;
float gSway;
float gCourse;
float gPulse;
float gKick;
float gFront;
float gFrontOn;
float gDrop;
float gClimb;
float gBent;
float gPixel;
/** The great tower's height, the lane towers', the corner ones'. */
vec3 gTall;

// What the last map read met: how high up its own tower, which generation, what part, how near a seam of the plan.
float gUp;
float gGen;
float gPart;
float gSeam;
/** The width of the tower met at the height met; what tower() last found; the one kept for shading. */
float gWide;
float gWideNow;
float gWideHit;
float gSize;
vec3 gLocal;

mat2 ftRot(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, -s, s, c);
}

vec3 hue(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gRamp[0], gRamp[1], gRamp[2], gRamp[3]) * a + mat4x3(gRamp[4], gRamp[5], gRamp[6], gRamp[7]) * b + mat4x3(gRamp[8], gRamp[9], gRamp[10], gRamp[11]) * c;
}

/** The conformal bend: b 0 leaves the court flat, more curls it up into a globe 1 / b high. -b undoes it. */
vec3 bend(vec3 q, float b, out float scale) {
    float q2 = dot(q, q);
    scale = 1.0 / max(1.0 + 2.0 * b * q.y + b * b * q2, 1.0e-4);
    return (q + vec3(0.0, b * q2, 0.0)) * scale;
}

float plate(vec2 q, vec2 b) {
    vec2 d = abs(q) - b;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

/** One tower of height 1 with its foot at the origin. detail 0..1: whether its mouldings can be seen. */
float tower(vec3 p, float detail, out vec4 mark) {
    float y = p.y;
    float t = clamp(y / 0.86, 0.0, 1.0);
    float w = 0.20 * (1.0 + gBelly * t * (1.0 - t) - gCurve * t - (0.80 - gCurve) * t * t * t);
    float course = abs(fract(y * 18.0) - 0.5);
    w += (0.016 * detail * gCourse) * (course * course * 4.0 - 0.6) * w * 5.0;
    // A plinth of three steps, rounded.
    w += 0.035 * smoothstep(0.075, 0.0, y) * detail;
    vec2 q = abs(p.xz);
    if (q.y > q.x) q = q.yx;
    float a = plate(q, vec2(w, 0.34 * w));
    gWideNow = w;
    float b = plate(q, vec2(0.85 * w, 0.62 * w));
    vec2 r = vec2(gTurn.x * p.x + gTurn.y * p.z, gTurn.x * p.z - gTurn.y * p.x);
    float c = plate(r, vec2(gStar * w));
    float body = min(min(a, b), c) - 0.014;
    float seam = min(max(abs(a - b), min(a, b) - body - 0.03), max(abs(min(a, b) - c), 0.0));
    float d = max(body, y - 0.86) * 0.80;
    // The ribbed stone on its neck, and the finial.
    float rho = length(p.xz);
    float stone = length(vec2(rho - 0.045, (y - 0.905) * 1.5)) - 0.036;
    if (stone < 0.06) stone += 0.008 * sin(18.0 * atan(p.z, p.x)) * detail;
    float neck = max(rho - 0.055, abs(y - 0.88) - 0.05);
    float jar = min(length(p - vec3(0.0, 0.985, 0.0)) - 0.034, max(rho - 0.020 * clamp((1.13 - y) * 8.0, 0.0, 1.0), abs(y - 1.05) - 0.08));
    float crown = min(min(stone, jar), neck) * 0.85;
    mark = vec4(clamp(y, 0.0, 1.2), crown < d ? 1.0 : 0.0, seam, course);
    return min(d, crown);
}

/** The towers' distance from p in a tower of height 1; near: how small a thing can be seen here. */
float spire(vec3 p, float near) {
    vec4 mark;
    float d = tower(p, smoothstep(0.03, 0.006, near), mark);
    gUp = mark.x;
    gPart = mark.y;
    gSeam = mark.z;
    gGen = 0.0;
    gWide = gWideNow;
    gLocal = p;
    gSize = 1.0;
    float s = 1.0;
    for (int i = 0; i < 3; i++) {
        if (near / s > 0.09) break;
        p.xz = abs(p.xz);
        if (p.z > p.x) p.xz = p.zx;
        int best = -1;
        float least = 1.0e3;
        for (int k = 0; k < 5; k++) {
            vec4 kid = KIDS[k];
            float size = kid.w * gGrown[k];
            if (size < 0.03) continue;
            vec3 c = p - kid.xzy;
            // A capsule holds each: farther than what is found already, it need not be looked at.
            c.y -= clamp(c.y, 0.0, size);
            float hold = length(c) - 0.33 * size;
            if (hold < least) {
                least = hold;
                best = k;
            }
        }
        if (best < 0 || least * s > d) break;
        vec4 kid = KIDS[best];
        float size = kid.w * gGrown[best];
        p = (p - kid.xzy) / size;
        s *= size;
        float e = tower(p, smoothstep(0.03, 0.006, near / s), mark) * s;
        if (e < d) {
            d = e;
            gUp = mark.x;
            gPart = mark.y;
            gSeam = mark.z * s;
            gGen = float(i) + 1.0;
            gLocal = p;
            gWide = gWideNow;
            gSize = s;
        }
    }
    return d;
}

/** The court, unbent: towers on a mirrored lattice, and the pavement. */
float court(vec3 q, float near) {
    // g is measured from the nearest great tower.
    vec2 g = q.xz - 2.0 * gCell * floor(q.xz / (2.0 * gCell) + 0.5);
    vec2 at = abs(g);
    if (at.y > at.x) at = at.yx;
    // Nearest: the great one at 0, the lane's at (1, 0), the small one at (1, 1).
    vec2 to = vec2(g.x < 0.0 ? -gCell : gCell, g.y < 0.0 ? -gCell : gCell);
    vec3 p = vec3(g.x, q.y, g.y);
    float tall = gTall.x;
    vec2 lane = at - vec2(gCell, 0.0);
    vec2 corner = at - vec2(gCell);
    float a = length(at) - 0.55 * gTall.x;
    float b = length(lane) - 0.55 * gTall.y;
    float c = length(corner) - 0.55 * gTall.z;
    if (b < a && b < c) {
        p.xz = abs(g.y) > abs(g.x) ? vec2(g.x, g.y - to.y) : vec2(g.x - to.x, g.y);
        tall = gTall.y;
    } else if (c < a) {
        p.xz = g - to;
        tall = gTall.z;
    }
    float ring = length(q.xz) - gFront;
    float lift = 0.07 * gFrontOn * exp(-1.6 * ring * ring);
    float ground = q.y - lift;
    p.y -= lift;
    float up = clamp(p.y / tall, 0.0, 1.2);
    float wind = gWind * up;
    if (abs(wind) > 1.0e-3) p.xz = ftRot(wind) * p.xz;
    p.x += gSway * up * up * sin(q.z * 1.3 + q.x + 0.8 * uSoundTimeSped.y);
    float d = spire(p / tall, near / tall) * tall;
    d /= 1.0 + 0.45 * abs(gWind);
    // Leave room to walk to the next tower: never leap past the middle between two.
    if (ground < d) {
        d = ground;
        gPart = 2.0;
    }
    return d;
}

void setup() {
    float k0 = clamp(uKnob[0], 0.0, 1.0);
    float k1 = clamp(uKnob[1], 0.0, 1.0);
    float k2 = clamp(uKnob[2], 0.0, 1.0);
    float k4 = clamp(uKnob[4], 0.0, 1.0);
    float drive = clamp(SND_DRIVE * 1.7, 0.0, 1.2);
    float bars = max(SND_BAR_COUNT - 1.0 + smoothstep(0.0, 0.9, SND_BAR_PHASE), 0.0);
    gPulse = 2.0 * k0;
    gKick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0));
    gDrop = SND_IN_DROP;
    gClimb = SND_CLIMB;
    gFront = 7.0 * (1.0 - sqrt(gKick));
    gFrontOn = smoothstep(0.0, 0.3, gKick) * gPulse;
    gCurve = 0.02 + 0.20 * (0.5 + 0.5 * sin(0.6 * bars)) * (1.0 - gDrop);
    gBelly = -0.15 + 0.40 * gPulse + 0.35 * SND_BASS_ATT * drive * gPulse + 0.2 * gDrop;
    float star = 0.35 + 0.35 * sin(0.45 * bars + 0.5) + 0.5 * neonForm() + 0.4 * gDrop;
    gStar = mix(0.70, 0.80, clamp(star, 0.0, 1.0));
    float turn = 0.7853982 * clamp(star, 0.0, 1.0) + 0.5 * clamp(SND_SNARE_ENV, 0.0, 1.0) * drive * gPulse * 0.6;
    gTurn = vec2(cos(turn), sin(turn));
    gWind = (0.30 + 0.5 * neonFlow() + 0.25 * SND_MID_ATT * drive * 0.6) * (3.0 * k2 * k2) * sin(0.33 * bars + 0.4) + 1.1 * k2 * k2 * gDrop;
    gSway = 0.10 * neonChaos();
    gCourse = 3.4 * k1 * k1 + 0.2;
    // Each bar of a build sets out another row.
    float heap = 0.35 + 1.9 * k4 + 1.1 * gClimb + 3.0 * gDrop + 2.0 * uFractal + 0.5 * sin(0.7 * bars + 1.0);
    for (int i = 0; i < 5; i++) {
        float g = smoothstep(0.0, 1.0, (heap - 0.62 * float(i)) * 0.9);
        gGrown[i] = g * (0.85 + 0.30 * k4) * (i < 2 ? 1.0 : min(1.15, 0.1 + 1.8 * k1));
    }
    gCell = mix(2.8, 1.55, gDrop);
    gTall = vec3(2.6, 0.62 + 1.1 * uSpawn, 1.5) * vec3(1.0 + 0.2 * uFrontLayer, 1.0 + 0.25 * uFrontLayer, 1.0 + 0.3 * uBackLayer);
    gTall.y += 0.12 * sin(0.8 * bars);
    gTall = mix(gTall, vec3(2.5, 1.9, 2.1) * gTall / vec3(2.6, 0.62, 1.5), gDrop);
    float k5 = clamp(uKnob[5], 0.0, 1.0);
    gBent = (0.02 + 0.055 * min(gClimb, 5.0) * 0.4) + 0.16 * max(k5 - 0.5, 0.0);
    gBent = mix(gBent, 0.14 + 0.16 * k5, smoothstep(0.0, 1.0, gDrop)) * mix(0.0, 1.0, smoothstep(0.0, 0.5, k5));
    float tone = 0.18 + 0.68 * neonKnob(3) + 0.13 * SND_SECTION_GLIDE + 0.008 * uSoundTimeSped.y + 0.03 * min(gClimb, 6.0) + 0.04 * gDrop;
    gGold = mix(neonPal(vec3(1.0, 0.55, 0.12), tone - 0.2), vec3(1.0, 0.60, 0.18), 0.6);
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0;
        float h = tone + 0.18 * sin(FT_TAU * t) + 0.05 * sin(2.0 * FT_TAU * t);
        vec3 own = 0.5 + 0.5 * cos(FT_TAU * (h + vec3(0.0, 0.33, 0.67)));
        own = neonPal(own * own * (3.0 - 2.0 * own), h);
        gRamp[i] = max(mix(vec3(dot(own, vec3(0.299, 0.587, 0.114))), own, 1.4), 0.0);
    }
}

/** How far q is outside a petal standing in a cell: as wide as the cell at its foot, y 0, and pointed at y 1. */
float petal(vec2 q) {
    float y = clamp(q.y, 0.0, 1.0);
    return abs(q.x) - 0.5 * sqrt(1.0 - y) * (1.0 - 0.45 * y * (1.0 - y) * 2.0);
}

/** The night behind the towers: streams of light folded into streams, and round the great tower's head a wheel of lotus rings. */
vec3 night(vec2 p) {
    float t = 0.05 * uSoundTimeSped.x;
    vec2 a = p + 0.35 * sin(1.9 * p.yx + vec2(0.0, 2.0) + t * vec2(3.0, -2.0));
    a += 0.22 * sin(3.7 * a.yx + vec2(1.0, 4.0) - 2.0 * t);
    a += 0.10 * sin(8.1 * a.yx + vec2(2.0, 0.5) + 3.0 * t);
    float v = 0.5 * a.x + 0.7 * a.y;
    float w = fwidth(v) + 1.0e-4;
    vec2 e = abs(fract(v * vec2(3.0, 12.0)) - 0.5) / vec2(3.0, 12.0);
    vec2 line = exp(-e * e / ((vec2(0.010, 0.004) + w) * (vec2(0.010, 0.004) + w))) * min(vec2(1.0), vec2(0.02, 0.008) / w);
    float cloud = 0.5 + 0.5 * sin(a.x * 3.0 + 2.0 * a.y);
    vec3 col = hue(0.55 + 0.2 * v) * (0.02 + 0.12 * cloud * cloud);
    col += hue(0.80 + 0.2 * v) * (line.x * 0.28 + line.y * 0.10 * cloud);
    // The lotus wheel, ring outside ring, each a third as wide again; behind every ring's petals stand narrower ones.
    float r = max(length(p), 1.0e-3);
    float turn = atan(p.y, p.x) / FT_TAU;
    float lr = log(r) * 20.0 / FT_TAU + 0.18 * uSoundTimeSped.x;
    float ring = floor(lr);
    vec2 c = vec2(fract(20.0 * turn + 0.5 * ring) - 0.5, fract(lr));
    float px = 20.0 * fwidth(r) / (FT_TAU * r) + 1.0e-4;
    float o = petal(c);
    float o2 = petal(vec2(0.5 - abs(c.x), c.y * 1.35));
    float lit = sndChroma(mod(floor(20.0 * turn + 0.5 * ring), 12.0)) * clamp(SND_DRIVE * 1.6, 0.0, 1.0);
    float front = smoothstep(px, -px, o);
    float rim = smoothstep(0.045 + px, 0.0, abs(o)) + 0.6 * smoothstep(0.035 + px, 0.0, abs(o2)) * (1.0 - front);
    float veins = smoothstep(0.16 + 6.0 * px, 0.02, abs(fract(o * 11.0) - 0.5)) * front * smoothstep(0.12, 0.03, px);
    float fill = front * (0.08 + 0.34 * c.y * c.y) + (1.0 - front) * smoothstep(px, -px, o2) * (0.04 + 0.16 * c.y);
    float wheel = smoothstep(0.08, 0.22, r) * exp(-0.9 * r);
    col += (gGold * rim * (0.17 + 1.0 * lit) + hue(0.34 + 0.05 * ring + 0.3 * c.y) * (fill * (1.0 + 1.5 * lit) + 0.16 * veins)) * wheel * 1.5;
    return col;
}

/** Arches within a storey: one in the middle, a smaller one on either side, smaller ones between; x the edge, y the inside. */
vec2 arches(vec2 q, float px) {
    float edge = 0.0;
    float inside = 0.0;
    float s = 1.0;
    q.x = abs(q.x);
    for (int i = 0; i < 3; i++) {
        vec2 c = vec2(q.x, max(q.y - 0.10, 0.0)) / vec2(0.30, 0.42);
        float o = (length(c) - 1.0) * 0.30;
        float w = 0.030 + px * s;
        edge = max(edge, smoothstep(w, 0.3 * w, abs(o)) * min(1.0, 0.05 / w));
        inside = max(inside, smoothstep(0.0, -0.08, o));
        q = vec2(abs(q.x - 0.62), q.y) * 1.7;
        s *= 1.7;
        if (px * s > 0.3) break;
    }
    return vec2(edge, inside);
}

float note(float storey) {
    return sndChroma(storey) * clamp(SND_DRIVE * 1.6, 0.0, 1.0) * min(0.3 + 0.7 * gPulse, 1.5);
}

void main() {
    vec2 uv = growBirths2(view());
    setup();
    float bars = max(SND_BAR_COUNT - 1.0 + smoothstep(0.0, 0.9, SND_BAR_PHASE), 0.0);
    // The eye's place in the court, unbent: along the lanes, rising as the song climbs; in the drop out in the hollow.
    float lift = 1.0 - exp(-0.4 * gClimb);
    float way = 0.55 * bars + 0.04 * uSoundTimeSped.x + 0.5;
    float r0 = 2.95 + 0.55 * sin(1.25 * bars + 2.2) * (1.0 - 0.6 * lift);
    vec3 eye = vec3(r0 * sin(way), 0.95 + 0.42 * sin(1.25 * bars + 2.6) + 1.5 * lift, r0 * cos(way));
    float aside = 0.75 * sin(0.95 * bars + 0.4) * (1.0 - 0.5 * lift);
    vec3 aim = vec3(aside * sin(way + 1.6), 1.2 + 0.2 * lift, aside * cos(way + 1.6));
    vec3 eye2 = vec3(1.5 * sin(0.5 * way), 3.6 + 0.5 * sin(0.5 * bars), 1.5 * cos(0.5 * way));
    vec3 aim2 = vec3(0.0, 5.0, 0.0) - 9.0 * vec3(sin(0.8 * way + 0.6), 0.0, cos(0.8 * way + 0.6));
    eye = mix(eye, eye2, gDrop);
    eye.y += 2.4 * gDrop * (1.0 - gDrop);
    aim = mix(aim, aim2, gDrop);
    float s0;
    float s1;
    vec3 ro = bend(eye, gBent, s0);
    vec3 fwd = normalize(bend(aim, gBent, s1) - ro);
    vec3 upv = normalize(bend(eye + vec3(0.0, 0.05, 0.0), gBent, s1) - ro);
    float roll = 0.20 * sin(0.6 * bars + 2.0) + 0.5 * gDrop * sin(0.10 * uSoundTimeSped.x);
    vec3 right = normalize(cross(upv, fwd));
    upv = cross(fwd, right);
    uv = ftRot(roll) * uv;
    vec3 rd = normalize(mat3(right, upv, fwd) * camRayDir(uv * mix(1.0, 1.2, gDrop) / pow(clamp(uSceneView.x, 0.3, 1.0), 0.4)));
    gPixel = 2.0 / (uCamFocal * uResolution.y);

    int count = int(clamp(uSteps * 0.8, 30.0, float(FT_STEPS)));
    float t = 0.02;
    float hitAt = -1.0;
    float d = 0.0;
    float near = 0.0;
    float scale = 1.0;
    float used = 0.0;
    vec3 q = eye;
    vec3 nor = vec3(0.0);
    vec3 halo = vec3(0.0);
    vec4 mark = vec4(0.0);
    vec4 more = vec4(0.0);
    // One loop: the march, and once it has met something four readings round the place for the way it faces.
    int tap = 0;
    float e = 0.0;
    vec3 spot = ro;
    for (int i = 0; i < count + 4; i++) {
        vec3 p = ro + rd * t;
        if (hitAt > 0.0) {
            if (tap > 3) break;
            vec3 k = tap == 0 ? vec3(1.0, -1.0, -1.0) : tap == 1 ? vec3(-1.0, -1.0, 1.0) : tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
            p = spot + e * k;
        } else if (i >= count || t > 26.0) break;
        vec3 q1 = bend(p, -gBent, scale);
        float px = gPixel * t * scale;
        float c = court(q1, px);
        d = c / (scale * (1.0 + gBent * c));
        if (hitAt > 0.0) {
            nor += (tap == 0 ? vec3(1.0, -1.0, -1.0) : tap == 1 ? vec3(-1.0, -1.0, 1.0) : tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0)) * d;
            tap++;
            continue;
        }
        used += 1.0;
        if (d < 0.8 * gPixel * t) {
            hitAt = t;
            q = q1;
            near = px;
            spot = p;
            e = max(0.7 * gPixel * t, 4.0e-4);
            mark = vec4(gUp, gGen, gPart, gSeam);
            more = vec4(gLocal, gSize);
            gWideHit = gWide;
            continue;
        }
        // Light that hangs round the finials.
        halo += gGold * exp(-60.0 * c) * step(0.5, gPart) * step(gPart, 1.5) * min(d, 0.1);
        t += min(d * 0.92, 0.25 + 0.25 * t);
    }

    vec3 head = normalize(bend(mix(vec3(0.0, 2.1, 0.0), aim, gDrop), gBent, s1) - ro);
    vec3 hx = normalize(cross(upv, head));
    vec3 back = night(vec2(dot(rd, hx), dot(rd, cross(head, hx))) / max(0.35 + dot(rd, head), 0.25) * 1.3);
    vec3 col = back;
    if (hitAt > 0.0) {
        nor = normalize(nor + 1.0e-9);
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        float occ = clamp(1.15 - used / float(count), 0.15, 1.0);
        vec3 qn = nor;
        float ring = length(q.xz) - gFront;
        float wave = gFrontOn * exp(-2.2 * ring * ring);
        // Two lights: the moon, cool, and the lamps low in the court, warm.
        float moon = clamp(dot(nor, normalize(vec3(-0.55, 0.65, 0.35))), 0.0, 1.0);
        float lamp = exp(-1.1 * max(q.y, 0.0)) ;
        vec3 em;
        if (mark.z > 1.5) {
            // The pavement: the great tower's plan, drawn outward again and again.
            vec2 g = q.xz - 2.0 * gCell * floor(q.xz / (2.0 * gCell) + 0.5);
            vec2 a = abs(g);
            if (a.y > a.x) a = a.yx;
            float w = 0.20 * gTall.x;
            float plan = min(plate(a, vec2(w, 0.34 * w)), plate(vec2(gTurn.x * g.x + gTurn.y * g.y, gTurn.x * g.y - gTurn.y * g.x), vec2(gStar * w)));
            vec2 h = a - vec2(gCell);
            plan = min(plan, length(h) - 0.25) + 0.06 * sin(5.0 * a.x) * sin(5.0 * a.y);
            float f = plan * 9.0 - 0.35 * uSoundTimeSped.x;
            float wide = near * 9.0 / max(ndv, 0.15);
            float line = smoothstep(0.10 + wide, 0.04, 0.5 - abs(fract(f) - 0.5)) * smoothstep(0.7, 0.2, wide);
            float band = floor(f);
            float bead = abs(fract((a.x - a.y) * 9.0) - 0.5) + abs(fract(f) - 0.5);
            float dot1 = smoothstep(0.30 + wide, 0.22, bead) * smoothstep(0.5, 0.1, wide);
            em = hue(0.08 * band + 0.1) * (0.03 + 0.10 * lamp + 0.35 * wave) * (0.4 + 0.6 * occ);
            em += hue(0.08 * band + 0.45) * line * (0.35 + 1.6 * wave) + gGold * dot1 * (0.28 + 0.8 * wave);
            em += hue(0.6) * rim * 0.25;
        } else {
            float up = mark.x;
            float carve = 2.0 * clamp(uKnob[1], 0.0, 1.0);
            float lit = note(floor(up * 12.0));
            float storey = fract(up * 18.0);
            vec3 stone = hue(0.06 + 0.16 * up + 0.08 * mark.y + 0.16 * nor.x + 0.10 * nor.y);
            em = stone * (0.03 + 0.80 * moon * moon * occ + 0.10 * lamp) * (0.45 + 0.55 * sin(FT_TAU * 0.5 * storey));
            // The lamps on the pavement, warm, from below.
            float low = exp(-2.4 * max(q.y, 0.0));
            em += mix(gGold, stone, 0.35) * low * (0.16 + 0.34 * clamp(0.6 - 0.8 * nor.y, 0.0, 1.0) * occ) * (0.7 + 0.5 * SND_VOL_ATT * 0.6);
            // Fine fluting between the storeys' arches.
            float flute = abs(fract(min(abs(more.x), abs(more.z)) / max(gWideHit, 0.02) * 9.0 + abs(storey - 0.5)) - 0.5);
            em += hue(0.40 + 0.2 * up) * smoothstep(0.34, 0.46, flute) * smoothstep(0.35, 0.08, near / more.w * 18.0) * (0.10 + 0.35 * moon) * (1.0 - mark.z) * carve;
            // Arches, row over row, a lamp in each: the storeys answer to the notes.
            vec2 f = abs(more.xz);
            float fine = near / more.w * 18.0;
            vec2 arch = arches(vec2(min(f.x, f.y) / max(gWideHit, 0.02) * 1.6, storey), fine);
            float body = step(0.02, up) * step(up, 0.84) * (1.0 - mark.z) * smoothstep(0.5, 0.14, fine);
            em *= 1.0 - 0.6 * arch.y * body;
            em += (mix(gGold, hue(0.55 + 0.1 * mark.y), 0.3) * arch.x * carve * (0.30 + 1.6 * lit) + gGold * arch.y * (0.16 + 0.75 * lit)) * body;
            // The edges of the plan and of each storey, in light.
            float edge = smoothstep(0.012 + 1.5 * near, 0.002, mark.w) * smoothstep(0.5, 0.1, fine);
            float course = smoothstep(0.42, 0.5, abs(storey - 0.5)) * smoothstep(0.4, 0.1, fine);
            em += hue(0.62 + 0.15 * up) * (edge * 0.5 + course * (0.18 + 1.1 * lit)) * (1.0 - mark.z);
            float gleam = pow(max(dot(reflect(rd, nor), normalize(vec3(-0.55, 0.65, 0.35))), 0.0), 18.0) * occ;
            em += mix(hue(0.7), vec3(1.0, 0.85, 0.6), 0.5 + 0.5 * mark.z) * gleam * (0.25 + 1.3 * mark.z);
            em += gGold * mark.z * (0.06 + 1.0 * moon * moon + 0.7 * SND_HAT_ENV + 0.12 * SND_TREBLE_ATT + 0.5 * lit) / (1.0 + 0.5 * mark.y);
            em += hue(0.62 + 0.15 * up) * wave * (0.12 + 0.9 * edge + 0.9 * course + 0.7 * rim);
            em += hue(0.78) * rim * (0.55 + 0.4 * gDrop);
            em *= 0.35 + 0.65 * occ;
        }
        float far = max(hitAt - 4.5, 0.0);
        float fog = 1.0 - exp(-0.05 * far * far / (1.0 + 0.2 * far));
        // Toward the point where the endless court runs together it turns to light.
        float melt = smoothstep(0.10, 0.9, near);
        em = mix(em, gGold * 0.55 + back * 1.6, melt);
        col = mix(em, back + hue(0.7) * 0.05, fog * (1.0 - gDrop));
    }
    col += halo * (0.8 + 1.6 * SND_HAT_ENV);
    col *= 1.7 * neonGlow();
    float peak = max(col.r, max(col.g, col.b));
    col *= (1.0 - exp(-1.35 * peak)) / max(peak, 1.0e-3);
    fragColor = vec4(grade(col), 1.0);
}
