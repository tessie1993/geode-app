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
#define GLASS_ENVS (GLASS_ENV_BIT_FRACTAL)
//#include lib_glass

// Glass Bubbles: every gap between bubbles is a bubble.
//
// Fractal family: the Apollonian packing of the sphere (six kissing balls in a seventh), carried along by the motions
// of hyperbolic space, which turn spheres only into spheres.
//
// Six soap bubbles sit in a great one, each touching four others; in every gap left between them there is another, and
// in the gaps round that another, down to pearls. None of it stands still: the packing flows through itself, bubbles
// born from nothing at one pole of the great one, swelling to the middle and dwindling away at the other, for ever. Each
// skin wears the colours of its thickness. Behind hangs a sheet of soap film as large as the sky; loose bubbles drift by.
// On the drop the great bubble opens out flat. Its skin is now a floor without end, the bubbles stand on it as domes, the
// far ones vast, and all of them keep growing out of one point before us and past us.
//
// ---- audio ------------------------------------------------------------------
//
//   bass     thickens the skins, and draws the near side of the ball out towards us
//   kick     a ring of thickness runs out over every skin, over the floor and over the sheet of film behind
//   snare    the poles of the flow are knocked aside and swing back
//   mids     drive the flow, and stir the film
//   hats     sparkle where the skins meet
//   notes    the pearls: each size has its note
//   treble   how thin the film is drawn, so how fast its colours turn
//   build    a stage a bar: the skins thicken to froth, the stream turns to face us, the great bubble bulges at us, thins to
//            black and gold; and on round, for as long as the build lasts
//   drop     the great bubble opens into a plain of domes
//   bars     every bar the eye takes a step round and the poles another place
//
// ---- the six knobs ----------------------------------------------------------
//
//   0 PULSE    Breath         how hard the music swells and strikes the skins
//   1 TEXTURE  Pearls         a few great bubbles .. bubbles in every gap down to dust
//   2 FLOW     Stream         stately .. bubbles pouring through
//   3 TONE     Film           thin pale film .. thick oily rainbow
//   4 BUILD    Open out       a closed ball .. halfway to a plain, whatever the song does
//   5 SPACE    Closeness      from across the room .. in among them
//
// Complexity (uMorph) and Fractal add generations; Chaos (uWarp, uTurbulence) wobbles the skins; Energy (uIntensity)
// scales the reactions; Spawn sets more bubbles loose, Front layer swells them, Back layer stirs the film sheet, Life sets
// small worlds of the same in the air. No clock runs without sound.
//
// The packing is public mathematics (reflections in the spheres orthogonal to four neighbours); the code is this file's
// own. Cost: at most 84 steps of at most 8 reflections, no noise.

#define BB_STEPS 84
#define BB_LAYERS 11
#define BB_PI 3.14159265
/** One step of the packing's own translation along (1,1,1): after it, the packing is itself again. */
#define BB_PERIOD 2.6339

float gKick;
float gSnare;
float gHat;
float gBass;
float gMid;
float gTreb;
float gBars;
float gClimb;
float gDrop;
float gPulse;
float gHue;
float gChaos;
float gStirA;
float gStirB;
float gPole;      // how near the pole the ball is opened from: 3 far (a ball), 1 on it (a plain)
float gTop;       // where the great bubble ends above
float gGens;      // reflections allowed
float gPress;     // how thick the skins stand where they are seen aslant
vec3 gA;          // the flow's translation, in the ball
float gA2;
vec3 gFar;        // where the infinitely far goes under all that: how near it is tells how fast the scale changes
mat3 gFace;       // the ball turned so that the flow runs from pole to pole
float gThin;
float gSet;       // how many of the bubbles have set to enamel
float gPx;

// what the last map() found
float gScale;     // the packing's scale there
vec3 gN;
vec3 gBow;
float gBend;      // with `want`: one over the bubble's true radius

/** Skins met along the way: the way out of each and how far; what it is (0 skin, 1 pearl, 2 floor), scale, side. */
vec4 gSkin[BB_LAYERS];
vec4 gKind[BB_LAYERS];
int gCount;

vec3 gRamp[12];

/** The palette once round, deepened: read from here, so that the palette itself is written out once. */
void inkSetup() {
    for (int i = min(int(uLife), 0); i < 12; i++) {
        vec3 c = clamp(pal(gHue + float(i) / 12.0), 0.0, 1.0);
        gRamp[i] = c * c * (1.15 - 0.15 * c) + 0.012;
    }
}

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gRamp[0], gRamp[1], gRamp[2], gRamp[3]) * a + mat4x3(gRamp[4], gRamp[5], gRamp[6], gRamp[7]) * b + mat4x3(gRamp[8], gRamp[9], gRamp[10], gRamp[11]) * c;
}

/** Newton's colours, tinted by the look's own palette: v is the thickness, one turn an order of the rainbow. */
vec3 film(float v) {
    vec3 two = 0.5 - 0.5 * cos(2.0 * BB_PI * v * vec3(0.86, 1.0, 1.19));
    return mix(two * two, ink(0.55 * v) * 1.25, 0.62) * (0.25 + 0.75 * smoothstep(0.0, 0.5, v));
}

/** The axes carried through a reflection, u from its middle, s the scale so far; gBow gathers how the scale changes, the bend a skin takes from it. */
void turn(inout vec3 x, inout vec3 y, inout vec3 z, vec3 u, float s) {
    float m = 1.0 / max(dot(u, u), 1e-9);
    vec3 g = 2.0 * m * vec3(dot(x, u), dot(y, u), dot(z, u));
    gBow -= s * g;
    x -= g.x * u;
    y -= g.y * u;
    z -= g.z * u;
}

/**
 * How far x is from the nearest skin. World to ball (a reflection in a sphere round the pole: near it, the ball is a
 * plain), along the flow, then folded by the packing's own mirrors until it lies between the first seven spheres. With
 * `want`, also the way out (gN), by carrying the axes along through every reflection.
 */
float map(vec3 x, bool want) {
    vec3 ex = vec3(1.0, 0.0, 0.0);
    vec3 ey = vec3(0.0, 1.0, 0.0);
    vec3 ez = vec3(0.0, 0.0, 1.0);
    vec3 o = x + vec3(0.0, 3.0, 0.0);
    float o2 = max(dot(o, o), 1e-4);
    float k = 2.0 * (gPole + 1.0) / o2;
    float s = k;
    vec3 p = o * k - vec3(0.0, gPole, 0.0);
    gBow = vec3(0.0);
    if (want) turn(ex, ey, ez, o, 1.0);
    p = gFace * p;
    // The flow: a reflection in the sphere round a / |a|^2 and one in the plane across a.
    vec3 q = p - gA;
    float q2 = dot(q, q);
    float den = 1.0 / max(1.0 - 2.0 * dot(gA, p) + gA2 * dot(p, p), 1e-4);
    if (want) {
        ex = gFace * ex;
        ey = gFace * ey;
        ez = gFace * ez;
        turn(ex, ey, ez, p - gA / gA2, s);
        turn(ex, ey, ez, gA, 0.0);
    }
    p = ((1.0 - gA2) * q - q2 * gA) * den;
    s *= (1.0 - gA2) * den;

    vec3 far = gFar;
    float n = 0.0;
    float inner = 0.0;
    for (int i = min(int(uLife), 0); i < 9; i++) {
        vec3 f = vec3(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0, p.z < 0.0 ? -1.0 : 1.0);
        p *= f;
        far *= f;
        if (want) {
            ex *= f;
            ey *= f;
            ez *= f;
        }
        // Bubbles of a few pixels are the last.
        if (n >= gGens || s * gPx > 0.075) break;
        vec3 c = p - 1.0;
        float m = dot(c, c);
        float r = 2.0;
        if (m >= 2.0) {
            c = p;
            m = dot(p, p);
            r = 0.1715729;
            if (m >= r) break;
            inner = 1.0;
        }
        float g = r / max(m, 1e-6);
        if (want) turn(ex, ey, ez, c, s);
        vec3 mid = p - c;
        p = mid + c * g;
        c = far - mid;
        far = mid + c * (r / max(dot(c, c), 1e-6));
        s *= g;
        n += 1.0;
    }
    // The seven: the great one, and the one of the six on the nearest axis.
    float l = length(p);
    vec3 c = p.x > p.y ? (p.x > p.z ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0)) : (p.y > p.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
    c = p - 0.5857864 * c;
    float b = length(c);
    float big = l - 1.0;
    float six = b - 0.4142136;
    gScale = s;
    // The great one itself is met by the ray's own sum in main; here it counts only where it is a small one's image.
    bool isBig = inner > 0.5 && abs(big) < abs(six);
    if (want) {
        vec3 g = isBig ? p / l : c / b;
        gN = normalize(vec3(dot(ex, g), dot(ey, g), dot(ez, g)));
        gBend = abs(s / (isBig ? 1.0 : 0.4142136) - dot(gBow, gN));
    }
    // The least it can be: the scale may grow on the way there, by as much as the infinitely far is near.
    float d = isBig ? abs(big) : abs(six);
    return d / (s * (1.0 + d / max(length(p - far), 1e-4)));
}

/** The sheet of film behind everything: it drains, it is stirred, and its bands crowd where it is thin. */
vec3 sheet(vec3 d, float ring) {
    vec2 p = vec2(d.x * 1.15 + 0.55 * sin(1.7 * d.z + 0.6 * d.y), d.y * 1.25 + 0.45 * sin(1.5 * d.z + 1.1 * d.x)) * (1.25 + 0.35 * uBackLayer);
    float t = gStirA * 0.23;
    vec2 q = p + (0.42 + 0.20 * gChaos) * sin(p.yx * vec2(2.3, 1.9) + vec2(t, -0.7 * t));
    q += (0.30 + 0.16 * gMid) * sin(q.yx * vec2(3.1, 3.7) + vec2(-1.3 * t, t) + 1.3);
    q += 0.16 * sin(q.yx * 7.3 + vec2(0.31 * gStirB, 1.7));
    float v = 1.1 - 0.55 * q.y + 0.30 * sin(q.x * 2.1 + 0.2 * gStirB) + 0.22 * sin(length(q - vec2(0.3, 0.2)) * 5.0 - t) + 0.35 * ring;
    float lam = v * (2.1 + 0.8 * gThin);
    float fold = 0.5 + 0.5 * cos(2.0 * BB_PI * v * 1.4);
    vec3 c = film(lam * 0.55 + 0.4) * (0.12 + 0.62 * fold * fold);
    float ripple = 0.5 + 0.5 * cos(2.0 * BB_PI * (lam * 3.0 + 0.4 * q.x));
    c *= 0.55 + 0.45 * ripple;
    c += ink(0.55 * lam + 0.75) * 0.26 * (1.0 - fold) * (0.45 + 0.55 * ripple) + ink(0.40 * q.x + 0.25 * q.y + 0.1) * 0.11;
    float hair = smoothstep(0.80, 1.0, cos(2.0 * BB_PI * lam * 2.0));
    c += ink(0.55 * v + 0.45) * hair * (0.30 + 0.35 * gTreb);
    // Where it is thinnest it goes black, and there the light comes through in curls.
    float hole = smoothstep(0.35, 0.75, sin(q.x * 1.7 + 1.0) * sin(q.y * 1.9 - 0.6));
    c *= 1.0 - 0.45 * hole;
    return c;
}

/** The room a skin mirrors: two tall windows, a warm floor of light, the palette from top to bottom. */
vec3 room(vec3 d) {
    vec2 w = d.xy / (0.35 + abs(d.z));
    vec2 a = w - vec2(-0.75, 0.95);
    a.x += 0.25 * a.y * a.y;
    float win = smoothstep(0.03, -0.03, max(abs(a.x) - 0.24, abs(a.y) - 0.42));
    win *= smoothstep(0.015, 0.045, abs(a.x)) * smoothstep(0.015, 0.045, abs(a.y + 0.05));
    vec2 b = w - vec2(1.05, -0.75);
    float low = exp(-3.5 * dot(b, b));
    vec3 c = ink(0.35 + 0.28 * d.y + 0.12 * d.x) * (0.20 + 0.30 * smoothstep(-0.6, 0.8, d.y));
    return c * 0.7 + win * vec3(1.6, 1.55, 1.45) + low * (ink(0.05) + 0.10);
}

void keep(vec3 n, float t, float kind, float scale, float side, float inside) {
    if (gCount >= BB_LAYERS) return;
    gSkin[gCount] = vec4(n, t);
    gKind[gCount] = vec4(kind, scale, side, inside);
    gCount++;
}

void main() {
    vec2 uv = growBirths2(view());
    glassSetup();
    float k0 = gGlassIn.pulse;
    float k1 = gGlassIn.texture;
    float k2 = gGlassIn.flow;
    float k3 = gGlassIn.tone;
    float k4 = gGlassIn.build;
    float k5 = gGlassIn.space;
    float en = min(glassEnergy(), 1.5);
    gPulse = 2.0 * k0 * (0.4 + 1.2 * k0);
    gKick = clamp(sndShaped(SND_KICK_ENV) * en, 0.0, 1.0);
    gSnare = clamp(sndShaped(SND_SNARE_ENV) * en, 0.0, 1.0);
    gHat = clamp(sndShaped(SND_HAT_ENV) * en, 0.0, 1.0);
    gBass = clamp(sndLevel(SND_BASS_ATT) * en, 0.0, 1.3);
    gMid = clamp(sndLevel(SND_MID_ATT) * en, 0.0, 1.3);
    gTreb = clamp(sndLevel(SND_TREBLE_ATT) * en, 0.0, 1.2);
    gChaos = min(glassChaos(), 2.0);

    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float ease = smoothstep(0.0, 0.42, phase);
    float state = floor(SND_SECTION_STATE + 0.5);
    float in_ = SND_SECTION_BARS + phase;
    gBars = SND_BAR_COUNT + ease;
    gClimb = SND_CLIMB;
    gDrop = SND_IN_DROP;
    float c1 = clamp(gClimb, 0.0, 1.0);
    float c2 = clamp(gClimb - 1.0, 0.0, 1.0);
    float c3 = clamp(gClimb - 2.0, 0.0, 1.0);
    float c4 = clamp(gClimb - 3.0, 0.0, 1.0);
    float more = max(gClimb - 4.0, 0.0);

    gStirA = uSoundTimeSped.x * 0.9 + 0.5 * uSoundTimeSped.y;
    gStirB = uSoundTimeSped.y * 0.8 + 0.3 * uSoundTimeSped.z;
    gHue = 0.010 * uSoundTimeSped.y + 0.055 * gBars + 0.23 * SND_SECTION_GLIDE + 0.35 * (k3 - 0.5) + 0.30 * gDrop;
    inkSetup();
    gSet = 0.4 + 0.6 * smoothstep(0.1, 0.6, k1);
    gThin = mix(-0.6, 1.6, k3) + 0.4 * gTreb + 0.5 * c4;

    // ---- the packing
    gGens = clamp(1.0 + 7.0 * k1 + 1.5 * glassComplexity() + 1.0 * clamp(uFractal, 0.0, 1.0), 1.0, uSteps < 70.0 ? 5.0 : 8.0);
    gGens = floor(gGens);
    gPress = 0.35 * gBass * gPulse + 0.9 * c1 * (1.0 - 0.6 * c3);
    float open_ = max(gDrop, max(2.0 * k4 - 1.0, 0.0) * 0.75);
    gPole = mix(3.0 - 1.25 * c3 - 0.25 * c4 - 0.5 * (0.5 + 0.5 * sin(0.9 * gBars)) - 0.40 * gBass * gPulse - 0.12 * gChaos * sin(gStirA), 1.03, open_);
    gPole = max(mix(gPole, 4.5, max(1.0 - 2.0 * k4, 0.0) * (1.0 - 0.6 * gDrop)), 1.03);
    gTop = -3.0 + 2.0 * (gPole + 1.0) / (gPole - 1.0);
    float rBall = 0.5 * (gTop + 1.0);
    vec3 cBall = vec3(0.0, rBall - 1.0, 0.0);
    // The way of the flow: from pole to pole, or across, or at us. (0,1,0) in the ball goes to it.
    float speed = mix(0.05, 0.42, k2);
    float s = speed * (0.55 * uSoundTimeSped.x + 0.75 * uSoundTimeSped.y) + 0.33 * gBars * k2 * 2.0 + 0.5 * gClimb;
    s = mod(s, BB_PERIOD) - 0.5 * BB_PERIOD;
    float th = 0.5 * s;
    float ta = (exp(2.0 * th) - 1.0) / (exp(2.0 * th) + 1.0);
    vec3 diag = vec3(0.5773503);
    gA = -diag * (abs(ta) < 0.02 ? (ta < 0.0 ? -0.02 : 0.02) : ta);
    gA2 = dot(gA, gA);
    float lean = mix(1.15 * sin(1.1 * gBars + 0.7), 1.35, c2) * (1.0 - gDrop) + 0.30 * gSnare * gPulse * sin(gBars * 2.0) * (1.0 - 0.6 * gDrop);
    float spin = 0.37 * gBars + 0.06 * gStirB;
    // Rows of a turn that takes the lean direction to the diagonal: first upright, then about it.
    vec3 e1 = normalize(vec3(1.0, -1.0, 0.0));
    vec3 e2 = cross(diag, e1);
    mat3 toDiag = mat3(e1, diag, e2);
    mat3 rx = mat3(1.0, 0.0, 0.0, 0.0, cos(lean), sin(lean), 0.0, -sin(lean), cos(lean));
    mat3 ry = mat3(cos(spin), 0.0, -sin(spin), 0.0, 1.0, 0.0, sin(spin), 0.0, cos(spin));
    gFace = toDiag * ry * rx;
    vec3 pole = gFace * vec3(0.0, -gPole, 0.0);
    vec3 qf = pole - gA;
    gFar = ((1.0 - gA2) * qf - dot(qf, qf) * gA) / max(1.0 - 2.0 * dot(gA, pole) + gA2 * dot(pole, pole), 1e-4);

    // ---- the eye
    float narrow = min(uSceneView.x, 1.0);
    float fit = mix(0.60, 1.0, smoothstep(0.45, 1.0, narrow));
    float dist = (2.45 + 0.75 * sin(1.7 * gBars + 1.4) - 0.35 * c2 - 0.15 * c4) / fit;
    dist *= exp2(1.3 * (0.5 - k5)) * (1.0 - 0.25 * uCamDolly);
    dist = mix(dist, (2.1 - 0.16 * gBass * gPulse) * exp2(1.1 * (0.5 - k5)), gDrop);
    float yaw = 0.31 * gBars + 0.05 * gStirB;
    float high = mix(0.35 * sin(0.8 * gBars) + 0.5 * (rBall - 1.0), -0.42 + 0.22 * sin(0.9 * gBars), gDrop);
    vec3 ta_ = mix(vec3(0.34 * sin(1.9 * gBars) * (1.0 - c1), mix(min(cBall.y, 0.35) + 0.22 * sin(2.3 * gBars), -0.22, max(c2, 0.4 * c1)), 0.0), vec3(0.0, -0.40, 0.0), gDrop);
    vec3 ro = vec3(sin(yaw), 0.0, -cos(yaw)) * dist + vec3(0.0, high, 0.0);
    ro.y = max(ro.y, mix(-0.9, -0.82, gDrop));
    vec3 fw = normalize(ta_ - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float bank = 0.22 * sin(0.7 * gBars + 0.4);
    vec3 r1 = cos(bank) * rt + sin(bank) * up;
    up = cos(bank) * up - sin(bank) * rt;
    rt = r1;
    vec3 lens = uCamBasis * vec3(uv, uCamFocal * mix(1.0, 0.66, gDrop));
    vec3 rd = normalize(rt * lens.x + up * lens.y + fw * lens.z);
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));

    float ringAt = length(uv) - 2.6 * (1.0 - gKick) - 0.2;
    float ring = exp(-16.0 * ringAt * ringAt) * smoothstep(0.02, 0.35, gKick) * min(gPulse, 1.6);

    // ---- loose bubbles: which one, if any, this ray meets
    gCount = 0;
    float nearT = 1e5;
    vec4 ball = vec4(0.0);
    float who = 0.0;
    for (int i = min(int(uLife), 0); i < 6; i++) {
        float fi = float(i);
        if (i > 2 && fi - 2.0 > 3.0 * uSpawn + 0.001) break;
        float a = 0.33 * gBars + 2.2 * fi + 0.07 * gStirA;
        vec3 c = vec3(sin(a) * (0.95 + 0.25 * fi) * mix(0.55, 1.0, narrow), 0.95 * sin(a * 0.71 + 1.9 * fi) * mix(1.6, 1.0, narrow), 1.25 + 0.55 * fi + 0.5 * cos(a));
        if (i == 0) c = vec3((0.78 + 0.12 * sin(a)) * narrow, -0.62 + 0.12 * cos(a), 1.05);
        float r = (0.13 + 0.07 * mod(fi * 1.618 + 0.7, 1.0) + (i == 0 ? 0.12 : 0.0)) * (1.0 + 0.06 * gBass * gPulse + 0.35 * uFrontLayer);
        r *= i > 2 ? clamp(3.0 * uSpawn - fi + 3.0, 0.0, 1.0) : 1.0;
        c = c.x * rt + c.y * up + c.z * fw;
        float b = dot(c, rd);
        float h = b * b - dot(c, c) + r * r;
        if (h < 0.0 || b < 0.0 || r < 0.01) continue;
        float t = b - sqrt(h);
        if (t > 0.0 && t < nearT) {
            nearT = t;
            ball = vec4(c, r);
            who = fi;
        }
    }

    // ---- the great one
    vec2 h = glassSphere(ro, rd, cBall, rBall);
    float t = max(h.x, 0.0) + 0.001;
    float end = h.y;
    if (nearT < 1e4 && (nearT < t || h.y < 0.0)) {
        vec3 n = (rd * nearT - ball.xyz) / ball.w;
        float far = -2.0 * dot(n, rd) * ball.w;
        keep(n, nearT, 0.0, 1.0 / ball.w, 1.0, who + 2.0);
        keep((rd * (nearT + far) - ball.xyz) / ball.w, nearT + far, 0.0, 1.0 / ball.w, -1.0, who + 2.0);
        nearT = 1e5;
    }
    float glow = 0.0;
    float solid = 0.0;
    float reach = mix(1e3, 60.0, gDrop);
    if (h.y > 0.0) {
        float most = uSteps * 0.9;
        bool want = false;
        t = max(t - 0.004, 0.0);
        bool out_ = false;
        if (h.x > 0.0) keep((ro + rd * h.x - cBall) / rBall, h.x, 0.0, 1.0 / rBall, 1.0, 0.0);
        for (int i = min(int(uLife), 0); i < BB_STEPS; i++) {
            if (float(i) >= most || out_ || t > reach) break;
            if (t >= end) {
                // The way out, through the great skin; opened flat, it is the floor.
                t = end;
                out_ = true;
                want = true;
            }
            vec3 x = ro + rd * t;
            gPx = px * t;
            float d = map(x, want);
            if (want) {
                want = false;
                float size = 1.0 / max(gBend, 1e-3);
                if (out_) {
                    bool flat_ = gDrop > 0.05 && rd.y < 0.0 && x.y < 0.0;
                    keep((x - cBall) / rBall, t, flat_ ? 2.0 : 0.0, flat_ ? gScale : 1.0 / rBall, 1.0, 0.0);
                    solid = flat_ && gDrop > 0.4 ? 1.0 : 0.0;
                    break;
                }
                float kind = max(smoothstep(0.075, 0.040, size), gSet * smoothstep(0.45, 0.75, sin(BB_PI * log2(size) + 1.1 + 0.25 * gBars)) * smoothstep(0.42, 0.25, size));
                keep(gN, t, kind, gBend, 1.0, 1.0);
                if (kind > 0.96) { solid = 1.0; break; }
                if (gCount >= BB_LAYERS - 2) break;
                t += 0.003 * max(1.0 / gScale, 0.3) + 2.4 * gPx;
                continue;
            }
            float eps = 0.0008 + 0.6 * gPx;
            if (d < eps) {
                want = true;
                continue;
            }
            glow += exp2(-d * gScale * 26.0) * min(d * gScale, 0.05);
            t += max(d * 0.96, eps * 0.7);
        }
    }
    if (nearT < 1e4 && solid < 0.5) {
        vec3 n = (rd * nearT - ball.xyz) / ball.w;
        float far = -2.0 * dot(n, rd) * ball.w;
        keep(n, nearT, 0.0, 1.0 / ball.w, 1.0, who + 2.0);
        keep((rd * (nearT + far) - ball.xyz) / ball.w, nearT + far, 0.0, 1.0 / ball.w, -1.0, who + 2.0);
    }

    // ---- through the skins, from the front
    vec3 col = vec3(0.0);
    float thru = 1.0;
    // Smoke in the great bubble: what lies deep in it goes over into dark colour.
    vec3 smoke = ink(0.55 + 0.12 * uv.y) * 0.16;
    float last = max(h.x, 0.0);
    float thick = 0.62 / (rBall * rBall) * (h.x > 0.0 ? 1.0 : 0.35);
    for (int i = min(int(uLife), 0); i < BB_LAYERS; i++) {
        if (i >= gCount || thru < 0.03) break;
        vec4 a = gSkin[i];
        vec4 b = gKind[i];
        vec3 n = a.xyz;
        vec3 x = ro + rd * a.w;
        if (h.y > 0.0 && b.w < 1.5) {
            float dim = exp(-thick * max(a.w - last, 0.0));
            col += thru * (1.0 - dim) * smoke;
            thru *= dim;
            last = a.w;
        }
        float side = dot(n, rd) > 0.0 ? -1.0 : 1.0;
        n *= side;
        float nd = max(-dot(n, rd), 0.0);
        float edge = 1.0 - nd;
        float e2 = edge * edge;
        vec3 vn = vec3(dot(n, rt), dot(n, up), dot(n, fw));
        vec3 rf = reflect(vec3(dot(rd, rt), dot(rd, up), dot(rd, fw)), vn);
        // Thicker below, thinner above; stirred; and thicker again seen aslant.
        float drain = 0.55 - 0.40 * vn.y + 0.10 * sin(7.0 * vn.x + 3.0 * vn.y + 0.5 * gStirA + b.y) + 0.07 * sin(13.0 * vn.y - 6.0 * vn.x - 0.4 * gStirB);
        float v = (1.0 + 0.5 * gThin) * drain * (1.0 + 0.9 * e2) + 0.09 * log2(max(b.y, 0.05)) + 0.5 * ring * edge;
        vec3 skin = film(v);
        vec3 light = room(rf);
        float fog = gDrop * (1.0 - exp(-0.045 * a.w * a.w));
        if (b.x > 1.5) {
            // The floor: the great bubble's own skin, laid out flat, its bands running out from where the bubbles rise.
            float r = length(x.xz);
            float lr = log(max(r, 1e-3));
            float an = atan(x.z, x.x);
            float lg = log2(max(b.y, 1e-3));
            float w = 0.42 * lg + lr * 1.7 - s + 0.16 * sin(3.0 * an + lr * 2.0 + 0.3 * gStirA) + 0.05 * sin(7.0 * an - lr * 5.0 + 3.0 * lg);
            float band = 0.5 + 0.5 * cos(2.0 * BB_PI * w);
            float shock = lr - 3.0 * (1.0 - gKick) + 0.8;
            shock = exp(-9.0 * shock * shock) * smoothstep(0.02, 0.35, gKick) * gPulse;
            vec3 c = film(w * 0.55 + 1.2) * (0.03 + 0.62 * band * band * band * band) + ink(0.5 + 0.3 * w) * 0.16 * (1.0 - band) + ink(0.2 + 0.1 * w) * smoothstep(0.80, 1.0, cos(2.0 * BB_PI * w * 5.0)) * smoothstep(0.03, 0.006, px * a.w) * 0.8;
            c += light * (0.10 + 0.75 * e2 * edge) + ink(0.08) * shock * 0.9;
            // Far off the floor thins out and the sheet of film shows through it.
            float lay = smoothstep(0.05, 0.40, gDrop) * (1.0 - clamp(fog, 0.0, 1.0));
            col += thru * c * lay;
            thru *= 1.0 - lay;
        } else {
            // Pearls: too small to look through. Each size has its note.
            float at = mod(3.0 * log2(b.y) + 24.0, 12.0);
            float note = mix(sndChroma(floor(at)), sndChroma(mod(floor(at) + 1.0, 12.0)), smoothstep(0.3, 0.7, fract(at)));
            // Enamel, drawn round in two arms from pole to pole, each arm feathered.
            vec3 m = vec3(0.8 * n.x + 0.6 * n.y, 0.8 * n.y - 0.6 * n.x, n.z);
            float arm = 2.0 * atan(m.x, m.z + 1e-4) + 1.7 * log((1.02 + m.y) / (1.02 - m.y)) + 0.5 * gStirB;
            arm += 0.45 * sin(5.0 * m.y + arm) + 0.22 * sin(3.0 * arm + 9.0 * m.x);
            float swirl = 0.5 + 0.5 * sin(arm);
            vec3 body = mix(ink(0.27 * log2(b.y) + 0.10 * vn.y), ink(0.27 * log2(b.y) + 0.38), smoothstep(0.40, 0.60, swirl)) * (0.45 + 0.55 * abs(2.0 * swirl - 1.0));
            vec3 pearl = body * (0.16 + 0.70 * max(dot(vn, vec3(-0.45, 0.75, -0.48)), 0.0) + 1.0 * note * note) + ink(0.1 + 0.2 * v) * 0.7 * e2 + pow(max(dot(rf, vec3(-0.45, 0.75, -0.48)), 0.0), 20.0) * 0.45;
            float outer = b.w < 0.5 ? 0.75 : 1.0;
            float rim = e2 * e2;
            float op = clamp((0.05 + (0.62 + 0.3 * gPress) * mix(rim, e2, 0.45 * min(gPress, 1.0)) + 0.16 * e2) * outer, 0.0, 0.92);
            vec3 c = skin * (0.03 + 0.40 * e2 + 0.75 * rim) * outer;
            c += light * mix(0.08, 0.55, rim) * (side > 0.0 ? 1.0 : 0.6) * outer;
            c += ink(0.1 + 0.2 * v) * rim * (0.15 + 0.6 * gHat) * outer;
            c = mix(c, pearl, min(b.x, 1.0));
            op = mix(op, 1.0, min(b.x, 1.0));
            // Far off, all of it goes over into the colour of the air.
            fog = clamp(fog, 0.0, 0.92);
            c = mix(c, op * ink(0.55 + 0.1 * rd.y) * 0.45, fog);
            col += thru * c;
            thru *= 1.0 - op;
        }
    }
    if (thru > 0.02) col += thru * sheet(rd, ring);
    // Light gathers in the gaps.
    col += ink(0.12) * min(glow, 1.5) * (0.05 + 0.16 * gHat + 0.08 * gBass * gPulse);

    col *= 0.86 + 0.14 * (1.0 - smoothstep(0.5, 2.1, length(uv)));
    col = col * (1.20 + 0.12 * col) / (1.0 + 0.46 * col);
    fragColor = vec4(grade(col), 1.0);
}
