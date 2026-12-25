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

// Flame Spiral: a flower of balls packed on spirals that never ends inward, and closes into a globe of itself.
//
// Fractal family: Doyle spirals. Balls sit on a logarithmic spiral so that each touches its neighbours and every ring
// is the last ring again, smaller, for ever. On each ball the same packing is drawn again, and in its discs again.
//
// THE PACKING is one lattice in the logarithm of space: ball k stands k rises out and k turns round. Let the rise
// shrink and the arms you see go 3 and 5, 5 and 8, 8 and 13, 13 and 21, without a ball being cut or a frame being
// changed: the lattice only finds itself other neighbours. It is laid on a cone, which opens from a horn to a wheel,
// and a second, finer one winds the other way inside it. THE INVERSION: a bend of space that keeps every ball a ball
// brings what is infinitely far to a point, so the endless wheel closes over itself into a globe with a spiral at
// either pole. THE BALLS are shells cut by loxodromes, lines that cross every meridian at one angle, with a light in
// each. Braided cables run out along the arms. Behind it all the same spiral flows as marbled liquid.
//
// ---- audio ------------------------------------------------------------------
//
//   kick         a swelling runs outward, ball after ball, and on through the liquid behind
//   notes        ball k is note k of twelve: the notes that sound open their shells and light them
//   snare        the arms shear: the packing slips against itself
//   bass         the cone opens and closes
//   mids         stir the liquid, turn the balls
//   hats         glints on the rims of the shells
//   beat         one ball's step along the spiral
//   build        a stage a bar: the horn draws in, the arms double, the pitch reverses, it starts to close, it doubles
//                again; past that it goes on breathing between them
//   drop         it is turned inside out into the globe, every shell open
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Ripple       how far the kick swells the balls it passes
//   TEXTURE  Inlay        plain enamel to discs in discs in discs
//   FLOW     Unwinding    how far the arms shear and the liquid is stirred
//   TONE     Lamp light   dark lacquer to balls full of light, through other colours
//   BUILD    Crowding     a few great balls to swarms of small ones
//   SPACE    Closing      from the open wheel to the closed globe
//
// Speed runs the clocks. Complexity (Morph) tips the cone, Warp and Turbulence stir, Intensity the light. Spawn grows a
// second flower, Fractal cuts the inlay one generation deeper, Front layer the cables, Back layer the liquid.
//
// Written from scratch; no code was taken from any published shader.

#define FS_TAU 6.2831853
#define FS_RATE(k) (FS_TAU * float(k) / 7100.0)
#define FS_STEPS 60
#define FS_INKS 24

vec3 gInk[FS_INKS];
// The two packings (0 the great cone, 1 the one inside it).
vec4 gBase[3];     // the two shortest steps of the lattice, each (log radius, angle)
mat2 gInv[3];      // back from there to whole steps
vec2 gStepNo[3];   // how many balls each step counts
vec2 gFrom[3];     // where ball 0 is
float gRho[3];     // a ball's radius, its distance from the tip being 1
vec2 gSin;         // sine of either cone
vec2 gCos;
float gMid;        // the angle half way between the cones
vec2 gAl;
float gCount;      // which ball is at 0
float gPull;       // how far space is closed over itself
mat3 gFrame;
vec3 gAt;
float gRim;        // the log radius at which balls bud
float gRing;       // the kick: how far out
float gHit;        // and how strong
vec2 gWave;        // the ripple that is always there: how high, how far on
float gOpen;       // how wide the shells are cut
float gSpin;
float gCable;
float gArm;        // the cables' pitch
float gBraid;
float gTwin;
int gTwins;
float gTide;
float gStir;
float gPx;
vec3 gEye;
float gFar;

// What map() was nearest to.
float gWhat;       // 0 a shell, 1 the light in it, 2 a cable
vec3 gOn;          // where on the ball
float gId;
float gSize;       // the ball's radius in the world
float gLog;        // log radius
float gEdge;       // how near the cut

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}

/** Packing i: each ball `rise` further out and `round_` further round than the last, on a cone of sine sa, cosine ca. */
void pack(int i, float rise, float round_, float sa, float ca, float count, float home) {
    vec2 A = vec2(rise, round_), B = vec2(0.0, FS_TAU);
    float na = 1.0, nb = 0.0;
    vec2 m = vec2(1.0, sa);
    for (int k = 0; k < 14; k++) {
        if (dot(A * m, A * m) > dot(B * m, B * m)) {
            vec2 t = A; A = B; B = t;
            float n = na; na = nb; nb = n;
        }
        float f = floor(dot(A * m, B * m) / dot(A * m, A * m) + 0.5);
        if (f == 0.0) break;
        B -= f * A;
        nb -= f * na;
    }
    gBase[i] = vec4(A, B);
    gStepNo[i] = vec2(na, nb);
    float det = A.x * B.y - A.y * B.x;
    gInv[i] = mat2(B.y, -A.y, -B.x, A.x) / det;
    float part = fract(count);
    gFrom[i] = vec2(-part * rise, -part * round_ + mod(count, 4096.0) * home);
    float rho = 1e3;
    for (int k = 0; k < 4; k++) {
        vec2 d = k == 0 ? A : (k == 1 ? B : (k == 2 ? A + B : A - B));
        float e = exp(d.x);
        rho = min(rho, length(vec3(e * sa * cos(d.y) - sa, e * sa * sin(d.y), (e - 1.0) * ca)) / (1.0 + e));
    }
    gRho[i] = rho;
}

/** How big the ball at log radius l is beside its neighbours: it buds at the rim, and swells as the kick goes by. */
float swell(float l) {
    float k = (l - gRing) * 1.6;
    return smoothstep(gRim, gRim - 0.55, l) * (0.95 + gHit * exp(-k * k) + gWave.x * (cos(2.6 * l - gWave.y) - 0.8));
}

float flower(vec3 p) {
    vec3 q = gFrame * (p - gAt);
    float q2 = dot(q, q);
    float s = max(1.0 - 2.0 * gPull * q.z + gPull * gPull * q2, 1e-5);
    vec3 w = (q - vec3(0.0, 0.0, gPull * q2)) / s;
    float r = max(length(w), 1e-5);
    float lr = log(r);
    w /= r;
    float flat_ = max(length(w.xy), 1e-5);
    float th = atan(flat_, w.z);
    float ph = atan(w.y, w.x);
    // The nearer cone, and how far at least the other is.
    int i = th > gMid ? 0 : 1;
    float far_ = sin(min(abs(th - (i == 0 ? gAl.y : gAl.x)), 1.5708)) - 1.35 * gRho[1 - i];
    float sa = i == 0 ? gSin.x : gSin.y, ca = i == 0 ? gCos.x : gCos.y;
    vec2 x = vec2(lr, i == 0 ? ph : -ph) - gFrom[i];
    vec2 n = floor(gInv[i] * x);
    vec4 b = gBase[i];
    vec3 P = vec3(flat_, 0.0, w.z);
    float d = 1e3;
    vec3 at = vec3(0.0);
    float turn_ = 0.0;
    float size = 1.0;
    for (int k = 0; k < 4; k++) {
        vec2 c = n + vec2(float(k & 1), float(k >> 1));
        vec2 o = c.x * b.xy + c.y * b.zw - x;
        float e = exp(o.x);
        float R = gRho[i] * e * swell(lr + o.x);
        vec3 C = e * vec3(sa * cos(o.y), sa * sin(o.y), ca);
        float f = length(P - C) - R;
        if (f < d) {
            d = f;
            at = P - C;
            turn_ = o.y;
            size = max(R, 1e-4);
            gId = dot(c, gStepNo[i]);
        }
    }
    gId += floor(gCount) + 0.5 * float(i);
    gWhat = 0.0;
    gLog = lr;
    gSize = size * r;
    gEdge = 1.0;
    // The ball's own frame: round the cone, outward, off the cone.
    float cs = cos(turn_), sn = sin(turn_);
    vec3 e1 = vec3(-sn, cs, 0.0);
    vec3 e2 = vec3(sa * cs, sa * sn, ca);
    vec3 e3 = vec3(-ca * cs, -ca * sn, sa);
    at = vec3(dot(at, e1), dot(at, e2), dot(at, e3)) / max(size, 1e-5);
    gOn = at;
    if (i == 1) {
        // The inner cone is of crystals.
        at = abs(at);
        d = max((at.x + at.y + at.z - 1.25) * 0.577, max(max(at.x, at.y), at.z) - 0.92) * size;
        gWhat = 3.0;
    } else if (d < 0.25 * size && size * r * s > 5.0 * gPx) {
        // A shell cut by loxodromes, and the light inside.
        float len = max(length(at), 1e-4);
        float z = clamp(at.z / len, -0.999, 0.999);
        float up = 0.5 * log((1.0 + z) / (1.0 - z));
        float lon = atan(at.y, at.x);
        float note = sndChroma(gId);
        float wide = clamp(gOpen * (0.25 + 1.1 * note), 0.0, 0.72);
        const float bands = 5.0;
        const float lean = 6.0;
        float f = abs(fract((bands * lon + lean * up) / FS_TAU + gSpin + 0.382 * gId) - 0.5);
        gEdge = (f - 0.5 * (1.0 - wide)) * FS_TAU / 7.81 * sqrt(1.0 - z * z);
        float shell = max(abs(len - 0.95) - 0.05, gEdge * len * 0.9);
        float lamp = len - 0.56 - 0.10 * note;
        if (lamp < shell) gWhat = 1.0;
        d = min(shell, lamp) * size;
    }
    d = min(d, max(far_, 0.05));
    // The cables, three of them, each a braid of two.
    if (gCable > 0.0) {
        float al = min(gAl.x + 1.15 * gRho[0] + 0.12, 2.9);
        float g = fract((ph - gArm * lr) * 5.0 / FS_TAU) - 0.5;
        vec2 c = vec2(g * FS_TAU / 5.0 * sin(al) / sqrt(1.0 + gArm * gArm * sin(al) * sin(al)), th - al);
        float k = (lr - gRing) * 1.6;
        float thick = gCable * smoothstep(0.25, 0.9, length(p - gEye) / gFar) * (1.0 + 2.0 * gHit * exp(-k * k)) * smoothstep(gRim + 1.6, gRim + 0.2, lr);
        float a = gBraid * lr * 6.0 + gTide;
        c = turn(a) * c;
        c.x = abs(c.x) - thick;
        float e = (length(c) - thick) * 0.8;
        if (e < d) {
            d = e;
            gWhat = 2.0;
            gOn = vec3(c / max(thick, 1e-4), a);
            gSize = thick * r;
            gEdge = 1.0;
        }
    }
    d *= r;
    // Back through the inversion: never more than the true distance.
    return d * s / (1.0 + max(d, 0.0) * gPull * sqrt(s)) * 0.92;
}

float map(vec3 p) {
    float d = 1e3;
    vec4 a = vec4(0.0), b = vec4(0.0);
    for (int i = 0; i < gTwins; i++) {
        float s = i == 0 ? 1.0 : gTwin;
        float e = flower(i == 0 ? p : (p - vec3(1.5, 1.1, -0.6)) / s) * s;
        if (e < d) {
            d = e;
            a = vec4(gOn, gWhat);
            b = vec4(gId, gSize * s, gLog, gEdge);
        }
    }
    gOn = a.xyz; gWhat = a.w;
    gId = b.x; gSize = b.y; gLog = b.z; gEdge = b.w;
    return d;
}

/** The packing drawn flat, at (log radius, angle): xy where in the disc, z how far in (1 the middle, 0 the rim), w its number. */
vec4 discs(vec2 x) {
    x -= gFrom[2];
    vec2 n = floor(gInv[2] * x);
    vec4 b = gBase[2];
    vec4 o = vec4(0.0, 0.0, -1.0, 0.0);
    for (int k = 0; k < 4; k++) {
        vec2 c = n + vec2(float(k & 1), float(k >> 1));
        vec2 d = x - c.x * b.xy - c.y * b.zw;
        // As the plane has it: a disc is a disc.
        vec2 e = (exp(d.x) * vec2(cos(d.y), sin(d.y)) - vec2(1.0, 0.0)) / gRho[2];
        float in_ = 1.0 - length(e);
        if (in_ > o.z) o = vec4(e, in_, dot(c, gStepNo[2]));
    }
    return o;
}

/** The liquid behind: the spiral again, as arms of marble round the place z = 0. `lit` how the kick lights it. */
vec3 tide(vec2 z, float px, float drop) {
    z *= 1.0 - 0.35 * uBackLayer;
    // The same closing over as the flower's own: a second pole comes in from far away.
    vec2 c = vec2(0.10, 0.34) * (0.4 + 1.3 * drop);
    vec2 t = vec2(1.0 + c.x * z.x - c.y * z.y, c.x * z.y + c.y * z.x);
    vec2 w = vec2(dot(z, t), z.y * t.x - z.x * t.y) / max(dot(t, t), 1e-4);
    float r = max(length(w), 1e-3);
    vec2 L = vec2(log(r), atan(w.y, w.x));
    float fine = px / max(length(z), 0.02);
    float k = (L.x - gRing + 0.7) * 2.2;
    float ring = gHit * exp(-k * k);
    L.x -= 0.7 * ring;
    vec2 q = vec2(L.x - 0.16 * gTide, L.y + 0.5 * L.x);
    for (int i = 0; i < 3; i++) {
        float f = float(i);
        q += gStir * vec2(0.42 * sin((2.0 + f) * q.y + 1.7 * q.x + 0.35 * gTide + 2.0 * f), 0.34 * sin(2.6 * q.x - (1.0 + f) * q.y - 0.27 * gTide + f));
    }
    // Broad arms, then the grain in them.
    float arm = (3.0 * q.y + 2.2 * q.x) / FS_TAU;
    float across = 1.9 * q.x - 1.0 * q.y * 2.0 / FS_TAU;
    float v = 0.5 + 0.5 * sin(FS_TAU * arm);
    float grain = 0.5 + 0.5 * sin(FS_TAU * (2.0 * arm + across) + 3.0 * v);
    vec3 a = ink(0.52 + 0.16 * v + 0.09 * q.x + 0.03 * gTide);
    vec3 b = ink(0.84 + 0.12 * grain + 0.09 * q.x);
    vec3 o = mix(a * 0.09, a * 0.42, v * v) + b * 0.30 * pow(grain, 4.0) * (0.3 + 0.7 * v);
    // Two families of thread, crossing as the arms do.
    float soft = 1.0 - smoothstep(0.02, 0.12, fine);
    float l1 = abs(fract(4.0 * arm) - 0.5), l2 = abs(fract(3.0 * across) - 0.5);
    o += b * 0.75 * smoothstep(0.055, 0.0, l1) * soft * (0.25 + 0.75 * grain);
    o += a * 0.55 * smoothstep(0.05, 0.0, l2) * soft * v;
    // And far off, faint, the packing itself.
    vec4 far_ = discs(q);
    float seen = 1.0 - smoothstep(0.05, 0.30, fine * 2.0);
    o *= 1.0 - 0.45 * seen * smoothstep(0.02, 0.35, far_.z);
    o += b * 0.30 * seen * smoothstep(0.10 + 6.0 * fine, 0.0, abs(far_.z - 0.10)) * (0.3 + 0.7 * grain);
    o *= 0.72 + 0.28 * smoothstep(-2.0, 0.5, L.x);
    return o + ink(0.10 + 0.1 * L.x) * ring * 0.34;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float awake = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * awake;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * awake;
    float hat = neonSparkle();
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3);
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.3);
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float into = smoothstep(0.0, 0.40, phase);
    float bars = SND_SECTION_BARS + phase;
    float swing = SND_BAR_COUNT + phase;  // the song's bars: what sways on them is not jerked by a new section
    float walk = SND_BAR_COUNT + into;
    // The build, a stage to a bar; after the fifth the last two go on trading places.
    float climb = SND_CLIMB;
    float held = SND_IN_BUILD;
    float c0 = held * clamp(climb, 0.0, 1.0);
    float c1 = held * clamp(climb - 1.0, 0.0, 1.0);
    float c2 = held * clamp(climb - 2.0, 0.0, 1.0);
    float c3 = held * clamp(climb - 3.0, 0.0, 1.0);
    float c4 = held * clamp(climb - 4.0, 0.0, 1.0);
    float past = held * max(climb - 5.0, 0.0);
    float cyc = sin(1.9 * past);
    float drop = SND_IN_DROP;
    float time = uTime * 0.9;

    float tone = 0.8 * (k3 - 0.5) + 0.045 * walk + 0.17 * SND_SECTION_GLIDE + 0.10 * drop + 0.04 * sin(time * 0.21);
    for (int i = 0; i < FS_INKS; i++) {
        float t = float(i) / float(FS_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(FS_TAU * (vec3(0.02, 0.36, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), t);
    }

    // ---- the flower ----
    float form = neonForm();
    float sway = sin(0.37 * time + 0.8 * walk);
    float al = 1.06 + 0.42 * sin(0.9 * walk + 0.4) + 0.12 * (bass - 0.5) + 0.35 * form * sin(0.31 * time);
    al = mix(al, 0.62, c0 * (1.0 - c2));
    al = mix(al, 1.45, c2 * (1.0 - 0.5 * c3));
    al = mix(al, 0.80 + 0.35 * cyc, c4);
    al = mix(al, 1.42 + 0.16 * sin(1.5708 * swing), drop);
    // SPACE past its middle draws the globe out into a pod.
    al = mix(al, 0.62, 1.6 * max(k5 - 0.5, 0.0));
    gAl = vec2(al, al * (0.50 + 0.05 * sway));
    gSin = sin(gAl);
    gCos = cos(gAl);
    // The rise from ball to ball: every halving shows the next pair of arms.
    float dense = 3.85 + 0.45 * sin(0.83 * walk + 1.0) + 0.55 * c1 - 0.45 * c2 + 0.75 * c4 + 0.3 * cyc;
    dense = mix(dense, 3.95 + 0.25 * sin(1.5708 * swing), drop);
    dense += (k4 < 0.5 ? 3.4 : 2.4) * (k4 - 0.5);
    float rise = exp(-clamp(dense, 1.4, 5.4)) * 1.12;
    float shear = 2.0 * k2;
    // The angle between two balls: the golden one, or for a stage the one of Lucas' numbers.
    float lucas = clamp(c2 * (1.0 - c4), 0.0, 1.0);
    float home = 2.39996;
    float ang = mix(home, 1.73702, lucas) + (0.012 * sway + 0.030 * snare) * shear * rise * 20.0 + 0.10 * (k2 - 0.5) * sin(0.23 * time);
    float beat = SND_BEAT_COUNT + smoothstep(0.0, 0.7, clamp(SND_BEAT_PHASE, 0.0, 1.0));
    gCount = 1.1 * beat + 0.6 * uSoundTimeSped.x + 0.4 * time;
    pack(0, rise, ang, gSin.x, gCos.x, gCount, home);
    pack(1, rise * 0.8, home, gSin.y, gCos.y, gCount * 1.3, home);
    pack(2, 0.13, home, 1.0, 0.0, 0.35 * time, 0.0);
    float mid0 = gAl.x - 1.2 * gRho[0], mid1 = gAl.y + 1.2 * gRho[1];
    gMid = 0.5 * (mid0 + mid1);
    float close_ = drop;
    close_ = clamp(close_ + 0.9 * max(k5 - 0.5, 0.0) * 2.0 - 1.2 * max(0.5 - k5, 0.0) * 2.0 * close_, 0.0, 1.05);
    gPull = 0.62 * close_ * close_;
    gRim = 0.80 + 0.25 * sin(0.7 * walk) + 0.25 * c0 + 1.35 * c3 * (1.0 - c4) + 5.0 * close_ * close_;
    // The kick starts at the heart and runs out.
    gRing = mix(2.6, -2.4, kick);
    gHit = 0.62 * k0 * smoothstep(0.02, 0.35, kick);
    gWave = vec2((0.01 + 0.36 * k0 * k0) * (0.4 + 0.8 * bass) * awake, 0.5 * FS_TAU * mod(beat, 256.0));
    gOpen = clamp(0.36 + 0.25 * sin(0.6 * walk + 2.0) + 0.45 * drop - 0.25 * c0 * (1.0 - c2), 0.05, 0.9);
    gSpin = 0.10 * time + 0.10 * uSoundTimeSped.y;
    gCable = 0.013 * (1.0 + 0.9 * uFrontLayer) * (1.0 + 0.5 * drop);
    gArm = 1.25 + 0.5 * sin(0.5 * walk) - 2.4 * lucas;
    gBraid = 1.0;
    gTwins = uSpawn > 0.0 ? 2 : 1;
    gTwin = 0.15 + 0.35 * clamp(uSpawn, 0.0, 1.0);
    gTide = 0.8 * time + 0.5 * uSoundTimeSped.y;
    gStir = (0.35 + 0.25 * mids) * (0.3 + 1.4 * k2) + 0.5 * neonFlow() + 0.5 * neonChaos();

    // How large it is now, and where its middle is.
    float R = exp(gRim);
    float den = 1.0 + 2.0 * gPull * R * gCos.x + gPull * gPull * R * R;
    float ext = R * gSin.x / den;
    if (gPull * R > 1.0) ext = 0.5 * gSin.x / (gPull * (1.0 + gCos.x));
    float high = (R * gCos.x + gPull * R * R) / den;
    ext = max(ext, 0.55 * high) + 0.10;

    ext = min(ext, 2.3);

    // ---- the eye ----
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float tip = 0.78 + 0.52 * sin(1.3 * walk + 1.0) + 0.10 * sin(0.4 * time);
    tip = mix(tip, 1.15, c0 * (1.0 - c1));
    tip = mix(tip, 0.30, c1 * (1.0 - c3));
    tip = mix(tip, 1.22, c3 * (1.0 - c4));
    tip = mix(tip, 0.45 + 0.2 * cyc, c4);
    tip = mix(tip, 1.0 + 0.5 * bars, drop);
    float az = 0.35 * time + 0.5 * walk;
    vec3 Z = vec3(sin(tip) * cos(az), sin(tip) * sin(az), -cos(tip));
    vec3 X = normalize(cross(vec3(0.3, 0.95, 0.1), Z));
    vec3 Y = cross(Z, X);
    gFrame = transpose(mat3(X, Y, Z));
    vec3 aim = vec3(0.16 * sin(0.33 * time), 0.12 * cos(0.27 * time), 0.0) * ext * (1.0 - 0.5 * drop);
    gAt = aim - Z * (0.5 * min(high, 1.8)) * mix(0.55, 1.0, drop);
    float dist = ext * (1.75 + 0.45 * sin(0.7 * walk + 2.0) - 0.35 * c1 + 0.2 * c3 + 0.35 * drop * sin(2.2 * swing + 0.6)) * mix(1.35, 1.0, smoothstep(0.45, 1.0, narrow));
    dist *= (1.0 - 0.22 * uCamDolly) * uCamFocal / 1.6 * 1.25;
    vec3 ro = vec3(0.10 * clamp(uCamPos.x, -1.5, 1.5) * ext, 0.10 * clamp(uCamPos.y, -1.5, 1.5) * ext, -dist);
    dist = max(dist, 1.45 * ext);
    ro.z = -dist;
    gEye = ro;
    gFar = dist;
    vec3 rd = normalize(uCamBasis * vec3(uv, uCamFocal));
    gPx = 1.0 / (uResolution.y * max(uCamFocal, 0.2)) * dist;
    float px = 1.4 / (uResolution.y * max(uCamFocal, 0.2));

    float t = 0.25 * dist;
    float end = 2.4 * dist + ext;
    bool hit = false;
    int most = int(clamp(uSteps, 24.0, float(FS_STEPS)));
    float near_ = 1e3;
    for (int i = 0; i < FS_STEPS; i++) {
        if (i >= most || t > end) break;
        float d = map(ro + rd * t);
        if (gWhat == 1.0) near_ = min(near_, d);
        if (d < px * t * (1.0 + 0.03 * float(i))) { hit = true; break; }
        t += d;
    }
    // Where the heart of it stands on the screen: the liquid turns round the same place.
    vec3 h = transpose(uCamBasis) * (gAt - ro);
    vec2 heart = h.xy / max(h.z, 0.1) * uCamFocal;
    vec3 n = vec3(0.0);
    vec2 bend = vec2(0.0);
    if (hit) {
        vec3 p = ro + rd * t;
        float what = gWhat, id = gId, size = gSize, lr = gLog, edge = gEdge;
        vec3 on = gOn;
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 o = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += o * map(p + o * (0.9 * px * t + 0.0004));
        }
        n = unitOr(n, -rd);
        gWhat = what; gId = id; gSize = size; gLog = lr; gEdge = edge; gOn = on;
        vec3 bent = transpose(uCamBasis) * reflect(rd, n);
        bend = 0.9 * bent.xy;
    }
    vec3 flow = tide(uv - heart + bend, 2.0 / uResolution.y * (hit ? 3.0 : 1.0), drop);
    vec3 col = flow;
    if (hit) {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - ndv, 3.0);
        vec3 key = normalize(vec3(-0.5, 0.75, -0.6));
        float dif = max(dot(n, key), 0.0);
        float hot = pow(max(dot(reflect(rd, n), key), 0.0), 36.0);
        float note = sndChroma(gId);
        float ringAt = (gLog - gRing) * 1.6;
        float ring = min(gHit * 1.6, 1.0) * exp(-ringAt * ringAt);
        // Eight arms, and a broad wave of colour from arm to arm.
        float wave = 0.5 + 0.5 * cos(FS_TAU * 0.375 * floor(gId) - 0.35 * gTide);
        float hue = 0.28 * wave + 0.07 * gLog - 0.10 - 0.03 * gTide;
        // Where the balls touch it is dark.
        float ao = 0.25 + 0.75 * smoothstep(0.0, 0.85, abs(gOn.z));
        if (gWhat == 3.0) {
            // A crystal: the liquid seen through it, in its own colour.
            vec3 a = abs(gOn);
            float facet = max(max(a.x, a.y), a.z);
            col = flow * 0.7 + ink(hue + 0.45) * (0.06 + 1.0 * dif * dif + 0.25 * fr) * (0.45 + 0.55 * fract(0.618 * gId));
            col += ink(hue + 0.58) * fr * 0.8 + hot * 1.4 + ink(hue + 0.5) * 1.1 * note * facet + ink(hue + 0.5) * ring * 0.4;
        } else if (gWhat == 2.0) {
            // A cable: two strands of gold and enamel, a light running out along them.
            float stripe = smoothstep(-0.2, 0.2, sin(3.0 * atan(gOn.y, gOn.x) + 24.0 * gLog));
            vec3 a = mix(vec3(1.0, 0.62, 0.22), ink(0.30), 0.55), b = ink(0.62 + 0.05 * gLog);
            col = mix(b * 0.5, a, stripe) * (0.06 + 0.40 * dif) + flow * (0.25 + 0.7 * fr) + hot * 0.35;
            col += a * exp(-8.0 * abs(fract(0.5 * gLog - 0.22 * gTide) - 0.5)) * (0.5 + 0.9 * treb) + a * ring * 1.6;
        } else if (gWhat == 1.0) {
            // The light in the ball: its note, over a whirl.
            float w = 0.5 + 0.5 * sin(3.0 * atan(gOn.y, gOn.x) + 9.0 * gOn.z - 2.0 * gTide);
            col = mix(ink(hue + 0.42), ink(hue + 0.55), w) * (0.35 + 1.5 * note + 0.8 * ring) * (0.5 + 1.0 * k3);
            col += vec3(1.0, 0.93, 0.8) * (0.25 + 0.6 * note) * ndv * ndv * w;
        } else {
            // The shell: enamel, and on it the packing again, and in the discs again.
            float len = max(length(gOn), 1e-3);
            vec3 u = gOn / len;
            u.xy = turn(0.9 * sin(gId) + 0.25 * gTide) * u.xy;
            float wide = px * t / max(gSize, 1e-5);   // a pixel, beside the ball
            vec3 a = ink(hue), b = ink(hue + 0.10), c = ink(hue + 0.24);
            vec3 base = mix(a, b, 0.5 + 0.5 * u.z) * mix(1.0, 0.8, k1);
            float lines = 0.0;
            float depth = 0.0;
            if (k1 > 0.02) {
                vec2 x = vec2(0.5 * log((1.0 + clamp(u.z, -0.995, 0.995)) / (1.0 - clamp(u.z, -0.995, 0.995))), atan(u.y, u.x));
                float fine = wide * 2.2 / max(sqrt(1.0 - u.z * u.z), 0.1);
                float on = min(2.0 * k1, 1.0);
                int deep = 1 + int(k1 * 2.0 + clamp(uFractal, 0.0, 1.0) + 0.5);
                for (int i = 0; i < 3; i++) {
                    if (i >= deep || fine > 0.45) break;
                    vec4 o = discs(x);
                    float see = on * (1.0 - smoothstep(0.12, 0.45, fine));
                    float in_ = smoothstep(0.0, 0.10 + fine * 4.0, o.z);
                    float tint = fract(0.382 * o.w);
                    base = mix(base, mix(b * 0.25, mix(c, a, tint), in_), see * (i == 0 ? 0.9 : 0.75));
                    // Embossed: each disc a dome, lit from above.
                    base *= 1.0 + see * in_ * (0.5 + 1.1 * k1) * dot(o.xy, vec2(0.45, 0.65));
                    lines = max(lines, see * smoothstep(0.16 + fine * 3.0, 0.02, abs(o.z - 0.14)));
                    if (o.z < 0.0) break;
                    depth += in_ * see;
                    // On into the disc: its middle is another tip.
                    float m = max(length(o.xy), 1e-3);
                    x = vec2(log(m) - 0.12 * gTide, atan(o.y, o.x));
                    fine = fine / gRho[2] / m;
                }
            }
            float film = 0.55 * ndv + 0.12 * depth + 0.04 * gId;
            col = base * base * (0.10 + 0.95 * dif + 0.22 * ndv) * (0.55 + 0.6 * k3) * ao * (0.40 + 0.65 * wave);
            col += flow * (0.16 + 1.1 * fr) * ao + ink(film) * fr * 0.65;
            col += lines * ink(hue + 0.30) * ao * (0.12 + 0.30 * mids + 0.8 * note) + hot * vec3(1.0, 0.95, 0.88) * 0.9;
            // The cut edge glows with what is inside.
            float rim = smoothstep(0.10, 0.0, abs(gEdge) - 0.01) * smoothstep(1.02, 0.90, len) + smoothstep(0.07, 0.0, abs(gEdge));
            col += ink(hue + 0.5) * min(rim, 1.3) * (0.18 + 1.0 * note + 0.9 * hat);
            col += base * ring * 0.35 + ink(hue + 0.5) * ring * 0.16;
        }
        // Depth: what is far down the spiral sinks into the liquid's own colour, and then is only light.
        float deep = smoothstep(-1.6, -4.2, gLog);
        col = mix(col, ink(0.12) * 0.9 + 0.25, deep * 0.8);
        col = mix(col, flow, 0.55 * smoothstep(1.15 * dist, 2.3 * dist, t));
        col *= mix(1.0, neonGlow(), 0.7);
    }
    // The heart, a lamp.
    float hr = length(uv - heart);
    col += mix(ink(0.12), vec3(1.0, 0.9, 0.75), 0.4) * (0.030 / (hr * hr * 9.0 + 0.045)) * (0.25 + 0.6 * bass) * (1.0 - 0.75 * drop);
    col += ink(0.5) * 0.10 * exp(-near_ * 26.0 / ext);
    fragColor = vec4(neonFinish(col, 1.15), 1.0);
}
