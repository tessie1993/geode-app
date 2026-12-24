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

// Metaballs: threads of liquid glass that draw in to beads and necks, pinch, and flow together again.
//
// Fractal family: drops hung on drops. The threads are Delaunay's unduloids, the round shapes that a liquid's skin takes
// when it presses alike everywhere: a straight thread, a string of beads, and at the end a row of balls that only touch. One
// number, how far the thread has drawn in, leads through all of them (thread()). From every bead hang six smaller
// drops, from those six smaller ones, and so on; where two meet, their skins flow into one another. Every drop is a
// lens: the ray is bent through it and followed on, so its neighbours stand in it small and upside down; the rim mirrors them.
// A film of oil lies on the skin, gold, rose, violet and steel blue by its thickness; a cool window and a warm strip light it.
//
// In a verse the threads hang side by side, each drawing in at its own time. In a build a new generation of drops
// buds with every bar, and the beads put out arms to each other, which touch and flow together on the beat. On the drop all
// of them are one net that fills all of space, and we swim through it; a loose drop floats in every room of it.
//
// Music: bass fills the beads and gathers the light in them; a kick sends a ring out through every thread, which swells and
// glows where it passes and goes on ringing, as a drop does that was struck; the snare pinches the necks; the mids
// turn the hanging drops; the notes light the beads, each its own; the hats glint on the wet skin.
// Morph pinches the threads, Warp sways them, Turbulence shivers the skin, Spawn buds more drops, Fractal adds
// a generation, Front layer swells the beads, Back layer the light behind them.
// Knobs: 0 PULSE how strongly a hit rings, 1 TEXTURE clear glass to a thick film of oil, 2 FLOW how much threads sway,
// drops turn and the net bends, 3 TONE hues, 4 BUILD bare threads to drops on drops,
// 5 SPACE close beside one thread to the full net.
// Cost: at most 72 steps to the first drop and 16 beyond it, all through one reading of the map.

#define MB_TAU 6.2831853
#define MB_STEPS 72
#define MB_MORE 16

vec3 gRamp[12];
float gPulse;
float gDrop;
float gNet;
/** How far the beads have reached out sideways to each other: 0 not at all, 1 they touch. */
float gReach;
float gClimb;
float gFront;
float gRing;
float gNeck;
float gBuds;
float gFat;
float gChild;
float gSway;
float gShiver;
mat2 gTurnA;
mat2 gTurnB;
float gPixel;
vec3 gEye;
/** Where we are, and how much room the liquid leaves us there. */
vec4 gRoom;
/** How the lanes of the net bend away, far ahead of us. */
vec2 gBend;

// What the last map read met.
/** Which generation, blended; the bead's own chance number; how far round its profile; how thin the liquid is there. */
vec4 gMet;
/** The place in the frame of the drop met, and that drop's size. */
vec4 gAt;
float gWave;
/** How round the skin is there: the radius of the drop met, blended where two join. */
float gBall;

mat2 mbRot(float a) {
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

/** Joins two skins; the seam is k wide. */
float melt(float a, float b, float k, out float share) {
    share = clamp(0.5 + 0.5 * (a - b) / k, 0.0, 1.0);
    return mix(a, b, share) - k * share * (1.0 - share);
}

/**
 * How far a place r beside the axis and u along it lies outside an unduloid whose beads are 1 apart, one of them at 0.
 * e: 0 a straight thread, 1 balls that touch. A ball rolled along a line draws the profile: its place along the line is
 * an elliptic integral, which is held here as a short sum of waves fitted to it (within a hundredth), and turned round
 * by two steps of Newton. Above 1 the balls let go of each other. round: 0 at the bead, pi at the neck.
 */
float thread(float r, float u, float e, out float round_, out float wide) {
    // Far off its outline does not matter: no bead is wider than half.
    if (r > 0.95) {
        round_ = 0.0;
        wide = 0.5;
        return r - 0.5;
    }
    // The cap is soft: a hard one would leave a crease round the bead.
    float cap = max(0.16 - abs(e - 0.955), 0.0);
    float held = max(min(e, 0.955) - 1.5625 * cap * cap, 0.0);
    float gap = 1.0 - 0.22 * (e > 0.6 ? e - held : 0.0);
    e = held;
    float l = 0.9978 + e * (0.0793 + e * (-0.7388 + e * (0.9837 - 0.6795 * e)));
    float b1 = e * (-0.1200 + e * (0.9400 + e * (-1.7400 + 1.3440 * e)));
    float a2 = e * (-0.1250 + e * (0.7000 + e * (-2.0100 + 1.5190 * e)));
    float b3 = e * (0.1400 + e * (-1.0800 + e * (2.6100 - 1.7060 * e)));
    float x = abs(u - floor(u + 0.5)) * MB_TAU * l;
    float t = x / l;
    for (int i = 0; i < 2; i++) {
        float s = sin(t);
        float c = cos(t);
        float s2 = 2.0 * s * c;
        float c2 = c * c - s * s;
        float s3 = s2 * c + c2 * s;
        float z = l * t + b1 * s - 0.5 * a2 * s2 - b3 * s3 / 3.0;
        float slope = l + b1 * c - a2 * c2 - b3 * (c2 * c - s2 * s);
        t = clamp(t - (z - x) / max(slope, 0.25), 0.0, 3.1415927);
    }
    float w = sqrt(max(1.0 + e * e + 2.0 * e * cos(t), 1.0e-5));
    float a = 1.0 / (MB_TAU * l);
    float lean = clamp((w * w + 1.0 - e * e) / (2.0 * w), 0.0, 1.0);
    round_ = t;
    wide = w * a;
    return (r - wide * gap) * max(lean, 0.2);
}

/** The drops that hang on a bead: q from the bead's middle, size its radius, way
 * the way from it to us. d is the skin found so far; held: 0 where the thread that would hold them is not there yet. */
float drops(vec3 q, vec3 way, float size, float d, float own, float held, float px) {
    if (length(q) - 2.6 * size > d + 0.05) return d;
    // Close by us they draw in, so that none is cut open by the room we keep.
    held *= smoothstep(gRoom.w + 0.25, gRoom.w + 1.0, length(way));
    float s = size;
    mat2 a = gTurnA;
    for (int i = 0; i < 3; i++) {
        float grown = held * clamp(gBuds - 0.8 * float(i), 0.0, 1.0);
        grown *= smoothstep(9.0, 21.0, s / px);
        if (grown < 0.02) break;
        if (i > 0) {
            q.xz = a * q.xz;
            way.xz = a * way.xz;
            q.xy = gTurnB * q.xy;
            way.xy = gTurnB * way.xy;
        }
        vec3 sgn = abs(q);
        // The six ways out of a drop; the greatest part says which.
        if (sgn.z > sgn.x) {
            q = q.zyx;
            way = way.zyx;
            sgn = sgn.zyx;
        }
        if (i > 0 && sgn.y > sgn.x) {
            q = q.yxz;
            way = way.yxz;
            sgn = sgn.yxz;
        }
        float side = q.x < 0.0 ? -1.0 : 1.0;
        q.x = abs(q.x);
        way.x *= side;
        // One that would point straight at us draws in.
        grown *= 1.0 - smoothstep(0.40, 0.75, way.x / max(length(way), 1.0e-3));
        float child = s * gChild;
        // It buds from inside, swells, and is held by a neck.
        q.x -= mix(0.55, 1.34, grown) * s;
        // It hangs aside of the middle, so that no drop sits square on another.
        q.yz -= s * grown * vec2(0.20, -0.13) * side;
        s = child * mix(0.3, 1.0, grown);
        float ball = length(q) - s;
        if (ball > 2.2 * s + 0.12 && ball > d + 0.3) break;
        float share;
        d = melt(d, ball, 0.42 * s + 0.004, share);
        gMet.x = mix(gMet.x, float(i) + 1.0, share);
        if (share > 0.5) gAt = vec4(q / s, s);
        gMet.w = mix(gMet.w, 0.3, share);
        gBall = mix(gBall, s, share);
        gMet.z = mix(gMet.z, 0.0, share);
        gMet.y = mix(gMet.y, fract(own + 0.17 * side + 0.37 * float(i)), share);
    }
    return d;
}

float map(vec3 p, float px) {
    float ahead = p.z - gRoom.z;
    p.xy += gBend * ahead * ahead / (5.0 + abs(ahead));
    // Threads stand 2 apart; their beads 1.
    vec2 id = floor(p.xz * 0.5 + 0.5);
    float own = chance(id);
    vec3 q = p;
    float hang = 1.0 - smoothstep(0.0, 0.35, gReach);
    float t1 = 0.31 * uSoundTimeSped.x;
    float t2 = 0.23 * uSoundTimeSped.y;
    q.xz -= 2.0 * id;
    float edge = 1.0 - max(abs(q.x), abs(q.z));
    q.x += gSway * hang * sin(0.9 * p.y + t1 + 6.0 * own);
    q.z += gSway * hang * cos(0.7 * p.y + t2 + 9.0 * own);
    float slide = hang * (own - 0.5 + 0.35 * sin(0.7 * t2 + 11.0 * own));
    float y = p.y + slide;
    // A struck drop rings: the ring runs out from the middle and leaves waves behind it.
    float far = length(p - gEye * vec3(1.0, 1.0, 1.0)) - gFront;
    gWave = gRing * exp(-1.1 * far * far);
    float ringing = gRing * 0.020 * sin(13.0 * far) * exp(-0.5 * abs(far)) + gShiver * 0.006 * sin(21.0 * y + t1 * 9.0) * sin(17.0 * q.x + 15.0 * q.z);
    float e = gNeck + hang * 0.42 * sin(t2 * 1.7 + 6.2831 * own + 0.6 * y) - 0.22 * gWave;
    float bead = floor(y + 0.5);
    vec3 away = gRoom.xyz - p;
    vec3 way = away;
    vec3 c = vec3(q.x, y - bead, q.z);
    float held = 1.0;
    float d = 9.0;
    // The drawing on the threads runs on from bead to bead.
    gAt = vec4(vec3(p.x, y, p.z) / 0.4 + 9.0 * own * hang, 0.4);
    // The net: threads along the other two ways through every second bead. They begin as
    // arms with round ends that grow out of the beads, farther with every beat, till they meet half way and flow into one.
    float level = floor(y * 0.5 + 0.5) * 2.0;
    float v = y - level;
    int ways = gReach > 0.01 ? 3 : 1;
    for (int j = 0; j < 3; j++) {
        if (j >= ways) break;
        float along = j == 0 ? y : j == 1 ? q.x : q.z;
        float r = length(j == 0 ? q.xz : j == 1 ? vec2(v, q.z) : vec2(v, q.x));
        // The round end of an arm that has not met the other yet.
        if (j > 0) r = length(vec2(r, max(1.0 - abs(abs(along) - 1.0) - 1.15 * gReach - 0.25 * gWave, 0.0)));
        float around;
        float wide;
        float d1 = thread(r, along, j == 0 ? e : gNeck * smoothstep(0.25, 1.0, gNet), around, wide);
        if (j == 0) {
            d = d1;
            gMet = vec4(0.0, fract(own + 0.29 * bead), around, wide);
            continue;
        }
        float share;
        d = melt(d, d1, 0.10 + 0.08 * (1.0 - gNet), share);
        if (share <= 0.5) continue;
        held = smoothstep(0.70, 1.0, gNet);
        float k = floor(along + 0.5);
        // A bead where threads cross belongs to all of them; the others are each one's own.
        bool lone = abs(along) > 0.5;
        float node = lone ? chance(j == 1 ? vec2(2.0 * id.x + k, 2.0 * id.y + 31.0 * level) : vec2(2.0 * id.x + 7.0 + 31.0 * level, 2.0 * id.y + k)) : fract(own + 0.29 * level);
        gMet = vec4(0.0, node, around, wide);
        c = !lone ? vec3(q.x, v, q.z) : j == 1 ? vec3(v, q.x - k, q.z) : vec3(q.x, q.z - k, v);
        way = !lone ? away : j == 1 ? away.yxz : away.xzy;
    }
    if (gNet > 0.3) {
        // A drop floats in every room of the net, aside of its middle, so that no lane stands open to the end.
        vec3 room3 = 2.0 * floor(p * 0.5) + 1.0;
        float r3 = chance(room3.xy + 7.0 * room3.z);
        vec3 o = p - room3 - 0.22 * sin(6.2831853 * vec3(r3, 1.7 * r3, 2.9 * r3) + vec3(t1, t2, t1 + t2));
        float size = (0.20 + 0.16 * r3) * smoothstep(0.45, 0.95, gNet) * smoothstep(1.3, 2.6, length(room3 - gRoom.xyz));
        float share;
        d = melt(d, length(o) - size + 0.25 * (1.0 - smoothstep(0.0, 0.1, size)), 0.08, share);
        if (share > 0.5) {
            gMet = vec4(1.0, r3, 0.0, max(size, 0.05));
            gAt = vec4(o / max(size, 0.05), max(size, 0.05));
            held = 0.0;
        }
    }
    d -= ringing + gFat;
    gBall = clamp(gMet.w + gFat, 0.06, 0.34);
    // Every bead turns its drops another way, so that no two sides are alike.
    float at_ = c.y;
    way += c;
    mat2 m1 = mbRot(6.2831853 * gMet.y + 0.3 * t2);
    mat2 m2 = mbRot(0.7 * fract(5.3 * gMet.y) - 0.35);
    c.xz = m1 * c.xz;
    way.xz = m1 * way.xz;
    c.xy = m2 * c.xy;
    way.xy = m2 * way.xy;
    d = drops(c, way, 0.30 + gFat, d, gMet.y, held, px);
    d = min(d, max(0.62 - abs(at_), 0.0) + 0.06 + px);
    d = min(d, max(edge, 0.0) + 0.12 + px);
    // The liquid draws back from the place we are at.
    float room = gRoom.w - length(p - gRoom.xyz);
    float k = max(0.30 - abs(d - room), 0.0);
    return max(d, room) + k * k * 0.8333333;
}

void setup() {
    float k0 = clamp(uKnob[0], 0.0, 1.0);
    float k2 = clamp(uKnob[2], 0.0, 1.0);
    float k4 = clamp(uKnob[4], 0.0, 1.0);
    float k5 = clamp(uKnob[5], 0.0, 1.0);
    float drive = clamp(SND_DRIVE * 1.7, 0.0, 1.2);
    float bars = max(SND_BAR_COUNT - 1.0 + smoothstep(0.0, 0.9, SND_BAR_PHASE), 0.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0));
    gPulse = 2.0 * k0;
    gDrop = SND_IN_DROP;
    gClimb = SND_CLIMB;
    gNet = clamp(smoothstep(0.0, 1.0, gDrop) + smoothstep(0.55, 1.0, k5), 0.0, 1.0) * mix(smoothstep(0.0, 0.4, k5), 1.0, 0.3);
    float reachOut = smoothstep(0.6, 4.6, gClimb) * smoothstep(0.0, 0.4, k5);
    gReach = max(gNet, 0.86 * reachOut);
    gFront = 8.0 * (1.0 - sqrt(kick));
    gRing = smoothstep(0.0, 0.25, kick) * gPulse;
    gNeck = 0.72 + 0.18 * sin(0.8 * bars + 0.6) + 0.35 * neonForm() + 0.22 * clamp(SND_SNARE_ENV, 0.0, 1.0) * drive * min(gPulse, 1.5) - 0.12 * gDrop - 0.20 * reachOut * (1.0 - gDrop);
    float budding = k4 < 0.5 ? 3.4 * k4 : 1.7 + 3.0 * (k4 - 0.5);
    gChild = k4 < 0.5 ? 0.34 + 0.24 * k4 : 0.42 + 0.08 * k4;
    gBuds = budding + 0.42 * min(gClimb, 5.0) + 1.2 * uSpawn + 1.0 * uFractal + 0.35 * sin(0.9 * bars);
    gBuds = mix(gBuds, 0.8 * budding + 1.2 * uSpawn + uFractal, gDrop);
    // While the net forms the drops draw in, and bud anew from it.
    gBuds *= (1.0 - 3.6 * gDrop * (1.0 - gDrop)) * min(4.0 * k4, 1.0);
    gFat = 0.012 + 0.035 * SND_BASS_ATT * drive * 0.6 * min(gPulse, 1.5) + 0.05 * uFrontLayer;
    gSway = 0.5 * k2 * k2 + 0.10 * neonFlow() + 0.05;
    gShiver = neonChaos();
    float turn = (0.2 + 1.6 * k2) * (0.15 * uSoundTimeSped.y + 0.2 * bars);
    gTurnA = mbRot(0.5 + 0.7 * sin(turn));
    gTurnB = mbRot(0.4 + 0.6 * sin(0.7 * turn + 1.0));
    float tone = 1.09 + 0.6 * neonKnob(3) + 0.03 * sin(0.9 * SND_SECTION_GLIDE + 0.03 * uSoundTimeSped.y) + 0.012 * min(gClimb, 4.5) * (1.0 - gDrop) - 0.10 * gDrop;
    float warm = mix(-0.17, -0.10, gDrop);
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0;
        float h = tone + 0.05 * sin(MB_TAU * t) + 0.37 * smoothstep(0.30, 0.45, t) * smoothstep(0.82, 0.66, t) + warm * smoothstep(0.40, 0.25, t);
        vec3 own = 0.5 + 0.5 * cos(MB_TAU * (h + vec3(0.0, 0.33, 0.67)));
        own = neonPal(own * own * (3.0 - 2.0 * own), h);
        gRamp[i] = max(mix(vec3(dot(own, vec3(0.299, 0.587, 0.114))), own, 0.90), 0.0);
    }
}

/** The liquid far behind: lines of like pressure round drops that wander, and finer ones between them. */
vec3 deep(vec2 p) {
    float t = 0.16 * uSoundTimeSped.x;
    vec2 q = p + 0.25 * sin(2.1 * p.yx + vec2(0.0, 2.0) + 0.7 * t);
    float f = 0.0;
    for (int i = 0; i < 6; i++) {
        float k = float(i);
        vec2 c = 1.5 * vec2(sin(2.4 * k + 0.5 * t + 0.3 * sin(t + k)), cos(3.7 * k - 0.4 * t));
        vec2 v = q - c;
        f += (0.10 + 0.05 * mod(k, 3.0)) / (dot(v, v) + 0.015);
    }
    float v = log2(f) * 1.6 - 0.25 * uSoundTimeSped.x;
    float w = fwidth(v) + 1.0e-4;
    float line = smoothstep(0.10 + w, 0.02, abs(fract(v) - 0.5)) * smoothstep(0.8, 0.2, w);
    float fine = smoothstep(0.16 + 4.0 * w, 0.05, abs(fract(4.0 * v) - 0.5)) * smoothstep(0.25, 0.05, w);
    float body = 0.5 + 0.5 * cos(MB_TAU * v);
    float light = (0.8 + 0.8 * uBackLayer);
    return light * (hue(0.54 + 0.09 * sin(1.3 * floor(v))) * (0.02 + 0.07 * body) + hue(0.50 + 0.14 * sin(1.3 * floor(v))) * (0.26 * line + 0.07 * fine));
}

/** The lights a wet skin mirrors, bent as the skin bends them. */
vec3 lamps(vec3 re, float own) {
    float bent = 0.10 * sin(3.0 * re.x + 2.0 * re.z + 4.0 * own);
    // A tall cool window above on the left, barred; a long warm strip low on the right.
    vec2 a = vec2(re.x + 0.45 + bent, re.y - 0.55) * vec2(3.2, 2.0);
    float pane = smoothstep(1.0, 0.82, abs(a.x)) * smoothstep(1.0, 0.82, abs(a.y)) * smoothstep(0.03, 0.09, abs(a.x + 0.1));
    vec2 b = vec2(re.x - 0.55, re.y + 0.25 + 0.5 * bent + 0.25 * re.x);
    float strip = smoothstep(0.42, 0.34, abs(b.x)) * smoothstep(0.085, 0.045, abs(b.y));
    return vec3(0.62, 0.86, 1.0) * pane * (0.55 + 0.30 * a.y) + vec3(1.0, 0.72, 0.38) * strip;
}

/** The colours of a thin film of oil; thick: how many waves of light it holds. */
vec3 oil(float thick) {
    // Gold, rose, violet, steel blue and round again, with some of the style's own colours in it.
    vec3 c = vec3(0.52, 0.46, 0.66) + vec3(0.44, 0.24, 0.32) * cos(MB_TAU * (thick + vec3(0.0, 0.15, 0.45)));
    return c * mix(vec3(1.0), 1.5 * hue(0.1 + 0.45 * (0.5 - 0.5 * cos(MB_TAU * thick))), 0.35);
}

/** The film of oil on a drop. a: how much of the glass it hides. */
vec4 dye(vec4 met, vec4 at, float light, float foot, float film, float lit) {
    vec3 g = at.xyz * mix(0.9, 2.3, 0.5 * film) + 5.0 * met.y * min(met.x, 1.0);
    float tm = 0.12 * uSoundTimeSped.y;
    g += 0.6 * sin(1.7 * g.yzx + tm + vec3(0.0, 2.0, 4.0));
    g += 0.35 * sin(3.1 * g.zxy - tm);
    float v = 0.16 * g.x + 0.62 * g.y + 0.12 * g.z;
    float w = 2.6 * foot / at.w;
    float body = 0.5 + 0.5 * cos(MB_TAU * v);
    float flat_ = smoothstep(0.30, 0.08, w);
    // The film thins and thickens in swirls; its colours turn with it and with the slant of the look.
    vec3 c = oil(0.7 * v + 0.35 * met.y + 0.8 * (1.0 - light));
    float sheet = body * body * flat_;
    c = c * c * (0.05 + 0.32 * light * light) * (0.35 + 1.1 * sheet) + c * lit * sheet * 0.5;
    return vec4(c * film, clamp((0.12 + 0.20 * sheet) * film, 0.0, 0.6));
}

void main() {
    vec2 uv = growBirths2(view());
    setup();
    float bars = max(SND_BAR_COUNT - 1.0 + smoothstep(0.0, 0.9, SND_BAR_PHASE), 0.0);
    float lift = 1.0 - exp(-0.4 * gClimb);
    // Between the threads: now close to one, now back where many are seen; in the drop we swim along the open lanes of the net.
    float sway = sin(1.25 * bars + 2.3);
    float head = 0.5 + 0.30 * sin(0.6 * bars) + 0.02 * uSoundTimeSped.x;
    vec3 aim = vec3(0.45 * cos(head), 0.5 * sin(0.5 * bars) + 0.12 * uSoundTimeSped.x, -0.45 * sin(head));
    float away = (2.1 + 0.8 * sway + 0.6 * lift) * mix(0.55, 1.0, min(2.0 * clamp(uKnob[5], 0.0, 1.0), 1.0));
    float pitch = 0.45 * sin(0.9 * bars + 1.0) + 0.35 * lift;
    vec3 back0 = vec3(sin(head) * cos(pitch), sin(pitch), cos(head) * cos(pitch));
    vec3 eye = aim + away * back0;
    float swim = 0.55 * uSoundTimeSped.x + 0.30 * bars;
    vec3 eye2 = vec3(1.0, 1.0, -swim);
    vec3 look2 = normalize(vec3(0.55 + 0.3 * sin(0.5 * bars), 0.45 * cos(0.4 * bars), -1.0));
    float go = max(smoothstep(0.0, 1.0, gDrop), smoothstep(0.55, 1.0, clamp(uKnob[5], 0.0, 1.0)));
    eye = mix(eye, eye2, go);
    vec3 fwd = normalize(mix(-back0, look2, go));
    gEye = mix(aim, eye2 + 2.0 * look2, go);
    gRoom = vec4(eye, 0.50 + 1.8 * go * (1.0 - go));
    gBend = go * mix(0.10, 0.58, clamp(uKnob[2], 0.0, 1.0)) * vec2(sin(0.21 * uSoundTimeSped.x + 0.6), cos(0.17 * uSoundTimeSped.x));
    float roll = 0.25 * sin(0.7 * bars + 1.0) + 1.2 * clamp(uKnob[2], 0.0, 1.0) * go * sin(0.10 * uSoundTimeSped.x);
    vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
    vec3 upv = cross(right, fwd);
    vec3 rd = normalize(mat3(right, upv, fwd) * camRayDir(mbRot(roll) * uv * mix(1.0, 1.2, go) / pow(clamp(uSceneView.x, 0.3, 1.0), 0.4)));
    gPixel = 2.0 / (uCamFocal * uResolution.y);

    int count = int(clamp(uSteps * 0.72, 28.0, float(MB_STEPS)));
    // One loop: the way to the first skin, four readings round that place for the way it faces; then on through the drop, as
    // through a lens, or back off its rim, to what stands behind or beside it, and four readings there.
    vec3 from = eye;
    vec3 way = rd;
    float t = 0.05;
    float reach = mix(12.0, 9.0, go);
    float base = 0.0;
    int left = count;
    int tap = -1;
    int leg = 0;
    float e = 0.0;
    float used = 0.0;
    float close = 1.0;
    bool free = true;
    vec3 sum = vec3(0.0);
    vec3 spot = eye;
    vec3 spots[2] = vec3[2](eye, eye);
    vec3 nors[2] = vec3[2](-rd, -rd);
    vec4 mets[2] = vec4[2](vec4(0.0), vec4(0.0));
    vec4 ats[2] = vec4[2](vec4(1.0), vec4(1.0));
    vec3 dirs[2] = vec3[2](rd, rd);
    float feet[2] = float[2](0.0, 0.0);
    float balls = 0.1;
    float waves = 0.0;
    float chord = 0.0;
    float mirror = 0.0;
    vec2 found = vec2(0.0);
    for (int i = 0; i < MB_STEPS + MB_MORE + 8; i++) {
        vec3 k = tap <= 0 ? vec3(1.0, -1.0, -1.0) : tap == 1 ? vec3(-1.0, -1.0, 1.0) : tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
        float px = gPixel * (base + t) * (leg == 0 ? 1.0 : 2.0);
        float d = map(tap >= 0 ? spot + e * k : from + way * t, px);
        if (tap < 0) {
            left--;
            if (leg == 0) { used += 1.0; close = min(close, d / (0.02 + 0.03 * t)); }
            if (!free) {
                // Still in the neighbour it flows into: go on till the way is clear.
                free = d > 0.01;
                t += max(abs(d), 0.06);
            } else if (d < 0.7 * px) {
                spot = from + way * t;
                e = max(0.8 * px, 1.0e-3);
                spots[leg] = spot; mets[leg] = gMet; ats[leg] = gAt; feet[leg] = px;
                if (leg == 0) { balls = gBall; waves = gWave; found.x = 1.0; } else found.y = 1.0;
                sum = vec3(0.0);
                tap = 0;
                continue;
            } else t += d * (leg == 0 ? 0.9 : 1.0) + 0.35 * px;
            if (left <= 0 || t > reach) break;
            continue;
        }
        sum += k * d;
        if (++tap < 4) continue;
        nors[leg] = normalize(sum + 1.0e-9);
        if (leg == 1) break;
        leg = 1;
        vec3 n = nors[0];
        float facing = clamp(dot(n, -rd), 0.0, 1.0);
        mirror = smoothstep(0.50, 0.36, facing);
        base = t;
        if (facing < 0.43) {
            way = reflect(rd, n);
            from = spot + n * 0.02;
            free = true;
        } else {
            // In through the skin, across the drop and out at its far side.
            vec3 in_ = refract(rd, n, 0.72);
            chord = 2.0 * balls * max(dot(in_, -n), 0.0);
            vec3 far_ = normalize(in_ * chord + n * balls);
            vec3 out_ = refract(in_, -far_, 1.0 / 0.72);
            way = dot(out_, out_) > 0.5 ? out_ : reflect(in_, -far_);
            from = spot + in_ * chord + far_ * 0.01;
            free = false;
        }
        dirs[1] = way;
        t = 0.02;
        reach = 3.5;
        left = MB_MORE;
        tap = -1;
        if (base > 5.5 || balls < 16.0 * gPixel * base) break;    // too small or far to see into
    }

    float film = 2.0 * clamp(uKnob[1], 0.0, 1.0);
    float notes = clamp(SND_DRIVE * 1.6, 0.0, 1.0) * min(0.3 + 0.7 * gPulse, 1.5);
    vec3 lamp = normalize(vec3(-0.4, 0.8, 0.35));
    vec3 roam = 0.4 * vec3(head, pitch, 0.0);
    // The far liquid, seen past the drops and through them.
    vec3 seen = found.x > 0.5 ? dirs[1] : rd;
    vec3 grounds[2] = vec3[2](vec3(0.0), vec3(0.0));
    for (int i = 0; i < 2; i++) {
        vec3 to = i == 0 ? rd : seen;
        grounds[i] = deep(vec2(dot(to, right), dot(to, upv)) / max(abs(dot(to, fwd)), 0.35) * 1.2 + roam.xy);
    }
    vec3 behind = grounds[0];
    vec3 back = grounds[1];
    vec2 lane = rd.xy / max(-rd.z, 0.05) + 0.55 * gBend;
    // A light wanders behind the threads.
    vec2 glim = vec2(dot(rd, right), dot(rd, upv)) / max(dot(rd, fwd), 0.2) - 0.45 * vec2(sin(0.8 * bars + 0.5), cos(0.6 * bars));
    behind += (1.0 - go) * mix(hue(0.55), hue(0.04), 0.25 + 0.25 * sin(0.7 * bars)) * (0.30 + 0.20 * uBackLayer) * exp(-2.6 * dot(glim, glim)) * (0.8 + 0.5 * clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2));
    behind += go * (mix(hue(0.12), vec3(1.0, 0.72, 0.38), 0.7) * 0.80 * exp(-3.6 * length(lane)) + hue(0.38) * 0.17 * exp(-0.9 * length(lane)));
    vec3 col = behind;
    if (found.x > 0.5) {
        vec4 dyes[2] = vec4[2](vec4(0.0), vec4(0.0));
        vec3 shine[2] = vec3[2](vec3(0.0), vec3(0.0));
        float bead = 0.5 + 0.5 * cos(mets[0].z);
        float lit = bead * sndChroma(floor(mets[0].y * 12.0)) * notes;
        for (int i = 0; i < 2; i++) {
            if (i == 1 && found.y < 0.5) break;
            float light = 0.5 + 0.5 * dot(nors[i], lamp);
            dyes[i] = dye(mets[i], ats[i], light, feet[i], film, i == 0 ? lit : 0.0);
            shine[i] = lamps(reflect((i == 0 ? rd : dirs[1]), nors[i]), mets[i].y);
        }
        // What the lens or the mirror shows.
        vec3 past = back * 1.3;
        if (found.y > 0.5) {
            vec3 n = nors[1];
            float f = pow(1.0 - clamp(dot(n, -dirs[1]), 0.0, 1.0), 3.0);
            float light = 0.5 + 0.5 * dot(n, lamp);
            float own = 0.05 * mets[1].x + 0.10 * (mets[1].y - 0.5);
            past = hue(0.72 - 0.18 * cos(3.1415927 * min(mets[1].x, 1.0)) + own) * (0.03 + 0.45 * light * light * light) + dyes[1].rgb * 1.3 + shine[1] * 0.9 + hue(0.10 + own) * f * 0.9;
            past = mix(past, back, 1.0 - exp(-0.10 * distance(spots[0], spots[1])));
        }
        vec3 n = nors[0];
        vec4 met = mets[0];
        float ndv = clamp(dot(n, -rd), 0.0, 1.0);
        float light = 0.5 + 0.5 * dot(n, lamp);
        float occ = clamp(1.20 - used / float(count), 0.25, 1.0);
        float own = 0.05 * met.x + 0.10 * (met.y - 0.5) * bead;
        vec4 skin = dyes[0];
        // The liquid takes its colour from how much of it the light has crossed.
        float kind = 0.72 - 0.16 * cos(3.1415927 * min(met.x, 1.0));
        vec3 tint = mix(vec3(1.0), hue(kind + own) * 1.25 + 0.04, 1.0 - exp(-0.30 - 4.5 * chord - 1.2 * min(met.x, 1.0)));
        // Great drops have rims of one colour, the small ones of another.
        float gild = 0.10 - 0.21 * min(met.x, 1.0);
        float sized = smoothstep(4.0, 14.0, ats[0].w / feet[0]);
        float skinny = pow(1.0 - ndv, 2.4) * mix(0.5, 1.0, sized);
        vec3 sheen = oil(0.9 + 1.3 * ndv + 0.4 * met.y + 0.10 * sin(5.0 * ats[0].y + 0.3 * uSoundTimeSped.y));
        vec3 glass = past * tint * 1.25;
        // Light gathers opposite the lamp, as in any ball of water.
        float focus = pow(clamp(0.5 - 0.5 * dot(n, lamp) + 0.25 * ndv, 0.0, 1.0), 5.0);
        glass += hue(0.10 + own) * focus * (0.45 + 0.7 * clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2)) + hue(0.62 + own) * lit * ndv * 0.6;
        vec3 em = glass * mix(1.0, 0.85, skinny) * (1.0 - skin.a) + skin.rgb;
        vec3 off = mix(back, past, mirror);
        em = mix(em, off * (0.45 + 0.9 * sheen) + sheen * sheen * 0.24, 0.80 * skinny);
        em += shine[0] * (0.80 + 0.9 * SND_HAT_ENV + 0.15 * SND_TREBLE_ATT) * (0.4 + 0.6 * occ);
        // A thin line of light where the skin turns away.
        em += hue(gild + own) * sized * smoothstep(0.30, 0.10, ndv) * (0.50 + 1.1 * waves);
        em += hue(0.12 + own) * waves * 0.20;
        em *= 0.30 + 0.70 * occ;
        float far = max(distance(spots[0], eye) - 2.6, 0.0);
        col = mix(em, behind, 1.0 - exp(-(0.11 + 0.10 * go) * far * far / (1.0 + 0.25 * far)));
    } else {
        col += hue(0.10) * exp(-3.0 * close) * 0.30;
    }
    col *= 1.55 * neonGlow();
    float peak = max(col.r, max(col.g, col.b));
    col *= (1.0 - exp(-1.35 * peak)) / max(peak, 1.0e-3);
    fragColor = vec4(grade(col), 1.0);
}
