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

// Flame Orb: a ringing sphere. Everything here is one standing wave, shown as a body, a cage, sand on a drum and a sky.
//
// Fractal family: spherical harmonics and Chladni figures, set on themselves.
//
// THE WAVE is the way a sphere rings: Legendre's zonal waves of ten degrees, sent out together from the six axes of
// an icosahedron. How loud each degree is comes straight from the spectrum, low sounds the broad swellings, high sounds
// the fine ones, round a ruling degree that climbs with the bars. The six axes can slide together, from the icosahedron
// through the cuboctahedron to the octahedron, so the figure changes its symmetry without a cut.
// THE CORE is a body swollen by the wave, solid light in level lines. THE CAGE round it stands only where the wave is
// still: Chladni's lines on a sphere, in metal. On its twelve corners sit twelve lesser orbs that ring in the same way
// and carry the figure again. Under it a drum, where sand has gathered along the still lines of the same degree; and the
// sky, seen from inside, rings as well.
//
// ---- audio ------------------------------------------------------------------
//
//   spectrum     degree l of the wave is band l: the shape of the core is the shape of the sound
//   notes        the twelve orbs are the twelve notes, C to B: each swells and lights with its own
//   kick         a crest runs over the core from pole to pole, and out across the drum and the sky
//   snare        the cage jerks round against the core
//   bass         the core's size and the light within
//   mids         turn the sky
//   hats         the sand glitters
//   build        a stage a bar: the ruling degree climbs by two, the lines crowd, cage and core wind apart; past the top it
//                falls back and climbs again
//   drop         the cage flies out past us until we are inside it, and the core opens into the lobes of an orbital
//   section      which symmetry, which colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Resonance     how far the sound pushes the shape about
//   TEXTURE  Overtones     one pure broad wave to a dense net of fine ones
//   FLOW     Spin          how fast core, cage and sky turn against each other
//   TONE     Afterglow     dark metal to a body of light, through other colours
//   BUILD    Lobes         a smooth ball to a deep-lobed flower
//   SPACE    Cage          the cage tight about the core to so wide that we stand in it
//
// Speed runs the clocks. Complexity (Morph) slides the axes, Warp and Turbulence bend the wave, Intensity the light.
// Spawn grows a second orb, Fractal the lesser orbs, Front layer the cage, Back layer the sky.
//
// Written from scratch; no code was taken from any published shader.

#define FO_TAU 6.2831853
#define FO_RATE(k) (FO_TAU * float(k) / 7100.0)
#define FO_STEPS 80
#define FO_INKS 24
#define FO_TOP 10

vec3 gInk[FO_INKS];
float gDeg[FO_TOP + 1];   // how loud each degree is
float gAx;                // the axes: 0 three, 1 a cuboctahedron's six, 1.618 an icosahedron's
float gNorm;
float gSlope;             // how steep the wave can be
float gSwell;             // the core
float gCoreR;
float gReach;     // no part of the core is further out
float gLobe;
float gPump;              // how far the lobes reach: the kick throws them out, then they sink back
float gCageR;
float gWire;
float gLittle;            // the twelve
float gSing;              // how far a note draws one out
mat3 gCoreTurn;
mat3 gCageTurn;
vec2 gCrest;              // the kick: where from the pole, how high
float gBend;
float gBendAt;
vec3 gEye;
int gTwins;
float gTwin;
float gTime;

// What map() was nearest to.
float gWhat;      // 0 core, 1 cage, 2 one of the twelve
float gVal;       // the wave there
float gId;
vec3 gOn;
float gBest;      // which axis is nearest, from the last wave()

mat3 spin(vec3 a) {
    vec3 c = cos(a), s = sin(a);
    return mat3(c.y * c.z, c.y * s.z, -s.y, s.x * s.y * c.z - c.x * s.z, s.x * s.y * s.z + c.x * c.z, s.x * c.y,
                c.x * s.y * c.z + s.x * s.z, c.x * s.y * s.z - s.x * c.z, c.x * c.y);
}

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}

/** The six axes: 0 to 5. */
vec3 axis(int k) {
    vec3 a = vec3(0.0, 1.0, (k & 1) == 0 ? gAx : -gAx) * gNorm;
    return k < 2 ? a : (k < 4 ? a.zxy : a.yzx);
}

/** The wave in direction n, about -1..1: Clenshaw's sum of Legendre's polynomials along all six axes at once. */
float wave(vec3 n) {
    vec3 a = vec3(n.y + gAx * n.z, n.z + gAx * n.x, n.x + gAx * n.y) * gNorm;
    vec3 b = vec3(n.y - gAx * n.z, n.z - gAx * n.x, n.x - gAx * n.y) * gNorm;
    vec3 a1 = vec3(0.0), a2 = vec3(0.0), b1 = vec3(0.0), b2 = vec3(0.0);
    for (int l = FO_TOP; l > 0; l--) {
        float f = float(l);
        float p = (2.0 * f + 1.0) / (f + 1.0), q = (f + 1.0) / (f + 2.0);
        vec3 t = gDeg[l] + p * a * a1 - q * a2;
        a2 = a1; a1 = t;
        t = gDeg[l] + p * b * b1 - q * b2;
        b2 = b1; b1 = t;
    }
    // The nearest axis, for whatever sits on it: 0..5, and 6 more for its other end.
    vec3 A = abs(a), B = abs(b);
    float m = max(max(max(A.x, A.y), A.z), max(max(B.x, B.y), B.z));
    gBest = m == A.x ? (a.x > 0.0 ? 0.0 : 6.0) : m == B.x ? (b.x > 0.0 ? 1.0 : 7.0) : m == A.y ? (a.y > 0.0 ? 2.0 : 8.0)
          : m == B.y ? (b.y > 0.0 ? 3.0 : 9.0) : m == A.z ? (a.z > 0.0 ? 4.0 : 10.0) : (b.z > 0.0 ? 5.0 : 11.0);
    float v = dot(a * a1 - 0.5 * a2 + b * b1 - 0.5 * b2, vec3(1.0));
    return v / sqrt(1.0 + 0.4 * v * v);
}

float orb(vec3 p) {
    float r = max(length(p), 1e-4);
    // ---- the core ----
    float d = r - gReach;
    gWhat = 0.0;
    gOn = p;
    gId = 0.0;
    if (d < 0.15) {
        vec3 n = gCoreTurn * (p / r);
        n = normalize(n + gBend * sin(n.yzx * 3.0 + gBendAt));
        float v = wave(n);
        float c = (acos(clamp(n.y, -1.0, 1.0)) - gCrest.x) * 2.6;
        float R = gCoreR + gSwell * v + gCrest.y * exp(-c * c);
        // An orbital: how far out it reaches is how strong the wave is there.
        R = mix(R, 0.16 + gPump * sqrt(v * v + 0.004), gLobe);
        gVal = v;
        gOn = n;
        d = (r - R) * mix(1.0 / (1.0 + gSwell * gSlope * 0.9), 0.42, gLobe);
    }
    // ---- the cage, and the twelve on it ----
    float e = abs(r - gCageR) - 0.24 * gCageR;
    if (e > 0.03) {
        if (e < d) { d = e; gWhat = 1.0; }
        return d;
    }
    vec3 n = gCageTurn * (p / r);
    float v = wave(n);
    float best = gBest;
    float web = (abs(v) - gWire) / gSlope * r;
    float shell = abs(r - gCageR) - 0.022 * gCageR;
    float k = clamp(0.5 - 0.5 * (web - shell) / 0.03, 0.0, 1.0);
    e = (mix(web, shell, k) + 0.03 * k * (1.0 - k)) * 0.8;
    e = max(e, 0.75 - length(p - gEye));
    if (e < d) {
        d = e;
        gWhat = 1.0;
        gVal = v;
        gOn = n;
    }
    // Through the middle of each opening goes one of the twelve, a crystal, as long as its note is loud.
    float note = sndChroma(best);
    float size = gLittle * gCageR;
    vec3 at = axis(int(mod(best, 6.0))) * (best > 5.5 ? -1.0 : 1.0);
    vec3 q = n * r;
    float h = dot(q, at) - gCageR;
    vec3 e1 = normalize(cross(at, vec3(0.31, 0.52, 0.79)));
    vec2 c = abs(vec2(dot(q, e1), dot(q, cross(at, e1))));
    float hex = max(c.x * 0.866 + c.y * 0.5, c.y);
    float tall = size * (2.0 + gSing * note);
    e = max(hex - size * 0.33, hex * 0.9 + abs(h) * 0.36 - tall * 0.36) * 0.9;
    if (e < d) { gVal = h / tall; gOn = vec3(c, h) / size; }
    e = max(e, 0.75 - length(p - gEye));
    if (e < d) {
        d = e;
        gWhat = 2.0;
        gId = best;
    }
    return d;
}

float map(vec3 p) {
    float d = 1e3;
    vec4 a = vec4(0.0);
    vec2 b = vec2(0.0);
    for (int i = 0; i < gTwins; i++) {
        float s = i == 0 ? 1.0 : gTwin;
        float e = orb(i == 0 ? p : (p - vec3(1.9, 1.0, 0.8)) / s) * s;
        if (e < d) {
            d = e;
            a = vec4(gOn, gVal);
            b = vec2(gWhat, gId);
        }
    }
    gOn = a.xyz; gVal = a.w;
    gWhat = b.x; gId = b.y;
    return d;
}

/** The sky in direction n: the wave again, stirred, as marble with its still lines alight. */
vec3 sky(vec3 n, float px) {
    n += 0.30 * uBackLayer * sin(n.yzx * 2.6 + vec3(0.0, 1.7, 3.1));
    vec3 q = n;
    q += 0.34 * sin(q.yzx * 2.1 + 0.21 * gTime + vec3(0.0, 2.0, 4.0));
    q += 0.22 * sin(q.zxy * 3.7 - 0.17 * gTime + vec3(1.0, 3.0, 5.0));
    q = normalize(q);
    float v = wave(q);
    float c = (acos(clamp(n.y, -1.0, 1.0)) - gCrest.x) * 2.2;
    float ring = gCrest.y * exp(-c * c);
    v += 2.0 * ring;
    float flow = 0.5 + 0.5 * sin(3.0 * v + 2.0 * q.x + 1.3 * q.y + 0.25 * gTime);
    float fine = 0.5 + 0.5 * sin(16.0 * v + 5.0 * q.z - 0.3 * gTime);
    vec3 a = ink(0.55 + 0.14 * flow + 0.05 * q.y), b = ink(0.80 + 0.08 * v);
    vec3 o = mix(a * a * 0.05, a * 0.22, flow * flow) * (0.55 + 0.45 * fine);
    // Its still line, and level lines beside it, each set finer and fainter, coming and going.
    float w = px * gSlope * 1.8;
    o += b * 0.75 * smoothstep(0.035 + w, 0.0, abs(v)) * (0.25 + 0.75 * flow);
    for (int i = 0; i < 3; i++) {
        float m = 2.5 * exp2(float(i));
        float l = abs(fract(m * v + 0.5 - 0.08 * gTime) - 0.5) / m;
        float on = 0.5 + 0.5 * sin(4.0 * q[i] + 2.0 * v + 0.3 * gTime + float(i));
        o += mix(a, b, 0.4 * float(i)) * (0.55 - 0.12 * float(i)) * on * on * smoothstep(0.030 / m + w, 0.0, l) * (1.0 - smoothstep(0.12, 0.45, w * m));
    }
    return o + b * ring * 1.2;
}

/** The drum at q: x the height of the sand, y the wave itself. */
vec2 drum(vec2 q, float degree) {
    float r = length(q);
    float a = r > 1e-4 ? atan(q.y, q.x) : 0.0;
    float k0 = floor(degree * 0.5), f = smoothstep(0.0, 1.0, fract(degree * 0.5));
    float w = 0.0;
    for (int i = 0; i < 2; i++) {
        float n = 2.0 + k0 + float(i);
        float many = 3.0 + 0.9 * (k0 + float(i));
        // A drum's own modes, near enough: still at the middle, cosine outside.
        float in_ = 1.0 - exp(-r * r * many * 0.5);
        float m = cos(many * r - 1.5708 * n) * cos(n * a + 0.05 * gTime) * in_ + 0.55 * cos(many * 0.72 * r + 0.6) * cos((n + 3.0) * a - 0.04 * gTime) * in_;
        w += m * (i == 0 ? 1.0 - f : f);
    }
    return vec2(exp(-26.0 * w * w), w);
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
    float climb = SND_CLIMB;
    float held = SND_IN_BUILD;
    float drop = SND_IN_DROP;
    float time = uTime * 0.9;
    gTime = time + 0.6 * uSoundTimeSped.y;

    float tone = 0.8 * (k3 - 0.5) + 0.075 * walk + 0.17 * SND_SECTION_GLIDE + 0.12 * drop;
    for (int i = 0; i < FO_INKS; i++) {
        float t = float(i) / float(FO_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(FO_TAU * (vec3(0.10, 0.44, 0.72) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), t);
    }

    // ---- the wave ----
    // The ruling degree: up and down with the bars, up by two a bar in a build, and round again past the top.
    float rule = 5.2 + 2.4 * sin(1.1 * walk + 0.4);
    rule = mix(rule, 10.5 - abs(mod(1.8 * climb + 1.0, 16.0) - 8.0), held);
    rule = mix(rule, 4.6 + 1.6 * sin(1.5708 * swing), drop);
    rule = clamp(rule + 5.0 * (k1 - 0.5) + 2.0 * clamp(uFractal, 0.0, 1.0), 1.5, float(FO_TOP) - 0.5);
    // Three axes, six, or the golden six.
    gAx = 1.618 - 0.62 * (0.5 + 0.5 * sin(0.45 * walk + 1.7 * SND_SECTION_GLIDE + 2.0)) - 0.9 * neonForm() * (0.5 + 0.5 * sin(0.19 * time));
    gAx = mix(gAx, 1.618, 0.8 * drop);
    gNorm = inversesqrt(1.0 + gAx * gAx);
    float wide = 0.9 + 1.4 * k1;
    float sum = 0.0;
    float slope = 0.0;
    for (int l = 0; l <= FO_TOP; l++) {
        float f = float(l);
        float g = (f - rule) / wide;
        float even = (l & 1) == 0 ? 1.0 : 0.45;
        float a = exp(-g * g) * even;
        // The sound itself, band by band.
        if (l > 0) a += (0.03 + 0.25 * k0 + 0.75 * k0 * k0) * even * min(sndSpectrum(0.05 + 0.085 * f), 1.0) * awake * (0.4 + 0.05 * f);
        gDeg[l] = l == 0 ? 0.0 : a;
        sum += gDeg[l];
        slope += gDeg[l] * f;
    }
    // Six waves together may add or cancel; brought to one strength whatever the axes are doing.
    float x1 = (1.0 - gAx * gAx) * gNorm * gNorm, x2 = gAx * gNorm * gNorm;
    vec2 pa = vec2(1.0), pb = vec2(x1, x2);
    float power = 0.0;
    for (int l = 1; l <= FO_TOP; l++) {
        float f = float(l);
        float all = (l & 1) == 0 ? max(1.0 + pb.x + 4.0 * pb.y, 0.05) : 1.0;
        power += gDeg[l] * gDeg[l] * 6.0 * all / (2.0 * f + 1.0);
        vec2 pc = ((2.0 * f + 1.0) * vec2(x1, x2) * pb - f * pa) / (f + 1.0);
        pa = pb;
        pb = pc;
    }
    for (int l = 0; l <= FO_TOP; l++) gDeg[l] *= 0.42 / sqrt(max(power, 1e-4));
    gSlope = 0.8 + 0.62 * slope / max(sum, 0.2);

    float turn_ = 0.25 + 1.5 * k2;
    float twist = 0.5 * snare * awake + 0.9 * held * climb;
    gCoreTurn = spin(vec3(0.31 * time, 0.43 * time + 0.12 * uSoundTimeSped.x, 0.17 * time) * turn_);
    gCageTurn = spin(vec3(0.13 * time, -0.27 * time - twist, 0.21 * time) * turn_ + vec3(0.4 * walk, 0.0, 0.0));
    gBend = 0.03 + 0.30 * neonFlow() + 0.25 * neonChaos();
    gBendAt = 1.1 * time;
    gCrest = vec2(mix(3.6, -0.4, kick), 0.36 * k0 * smoothstep(0.02, 0.35, kick));
    gCoreR = 0.60 + 0.08 * bass - 0.05 * drop;
    gSwell = (0.05 + 0.66 * k4 * k4 + 0.16 * k0 * bass) * (1.0 + 0.4 * sin(0.8 * walk));
    gLobe = clamp(drop + 2.6 * max(k4 - 0.55, 0.0), 0.0, 1.0);
    gReach = mix(gCoreR + 1.58 * gSwell + 0.36 * k0 * kick, 2.05, step(0.001, gLobe)) + 0.02;
    float room = smoothstep(0.55, 1.0, k5);
    gCageR = (1.28 + 0.12 * sin(0.7 * walk) + 0.22 * held) * mix(0.72, 1.0, min(2.0 * k5, 1.0)) * (1.0 + 0.3 * uFrontLayer);
    gCageR = mix(gCageR, 5.2, max(drop, room));
    gWire = (0.105 + 0.03 * sin(0.9 * walk)) * (1.0 + 0.3 * drop) * (k4 < 0.5 ? 2.6 - 3.2 * k4 : 1.45 - 0.9 * k4);
    gLittle = 0.15 + 0.06 * clamp(uFractal, 0.0, 1.0);
    gPump = 1.10 - 0.42 * k0 * (1.0 - smoothstep(0.0, 0.8, kick));
    gSing = 0.4 + 4.6 * k0;
    gTwins = uSpawn > 0.0 ? 2 : 1;
    gTwin = 0.15 + 0.35 * clamp(uSpawn, 0.0, 1.0);

    // ---- the eye ----
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float yaw = 0.30 * time + 0.5 * walk;
    float high = 0.30 + 0.34 * sin(0.95 * walk + 1.2);
    high = mix(high, 0.12 + 0.3 * sin(1.3 * swing), drop);
    float dist = (3.7 + 0.7 * sin(0.85 * walk + 2.0) + 0.5 * held + 0.3 * drop * sin(2.0 * swing)) * mix(1.42, 1.0, smoothstep(0.45, 1.0, narrow));
    dist *= (1.0 - 0.22 * uCamDolly) * uCamFocal / 1.6;
    vec3 F = -vec3(sin(yaw) * cos(high), sin(high), cos(yaw) * cos(high));
    vec3 R = normalize(cross(vec3(0.0, 1.0, 0.0), F));
    vec3 U = cross(F, R);
    float roll = 0.12 * sin(0.23 * time);
    vec3 R1 = R * cos(roll) + U * sin(roll);
    U = U * cos(roll) - R * sin(roll);
    R = R1;
    vec3 ta = vec3(0.0, -0.28 + 0.28 * drop, 0.0) + 0.1 * vec3(clamp(uCamPos.xy, -1.5, 1.5), 0.0);
    vec3 ro = ta - F * dist;
    mat3 eye = mat3(R, U, F);
    vec3 rd = eye * normalize(uCamBasis * vec3(uv, uCamFocal));
    gEye = ro;
    float px = 1.5 / (uResolution.y * max(uCamFocal, 0.2));

    float floor_ = -1.72 - 3.0 * drop - 2.5 * room;
    float tF = rd.y < -0.001 ? (floor_ - ro.y) / rd.y : 1e4;
    const float rim = 4.2;
    bool onDrum = false;
    if (tF < 1e3) onDrum = length((ro + rd * tF).xz) < rim * (1.0 + drop + room);
    float end = min(max(dist, gCageR) + gCageR * 1.3, onDrum ? tF : 1e4);
    float t = max(dist - gCageR * 1.3 - 0.3, 0.02);
    bool hit = false;
    float light = 0.0;
    int most = int(clamp(uSteps, 24.0, float(FO_STEPS)));
    for (int i = 0; i < FO_STEPS; i++) {
        if (i >= most || t > end) break;
        vec3 p = ro + rd * t;
        float d = map(p);
        if (gWhat == 0.0) light += 0.012 / (0.05 + max(d, 0.0));
        if (d < px * t) { hit = true; break; }
        t += d;
    }
    vec3 L = normalize(vec3(0.45, 0.85, 0.0) - 0.5 * F + 0.3 * R);
    vec3 lamp = ink(0.12) * (0.5 + 1.0 * bass);
    vec3 col = vec3(0.0);
    vec3 dir = rd;
    vec3 n = vec3(0.0);
    float what = gWhat, val = gVal, id = gId;
    vec3 on = gOn, p = ro + rd * t;
    if (hit) {
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 o = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += o * map(p + o * (0.9 * px * t + 0.0005));
        }
        n = unitOr(n, -rd);
        dir = reflect(rd, n);
    } else if (onDrum) {
        p = ro + rd * tF;
        t = tF;
        dir = vec3(rd.x, -rd.y, rd.z);
    }
    // A second reading of the wave, from another side: what is drawn on the surfaces.
    float other = hit && what < 1.5 ? wave(normalize(vec3(0.8 * on.x - 0.6 * on.z, on.y, 0.6 * on.x + 0.8 * on.z).zxy + 0.35 * sin(on.yzx * 4.0 + 0.3 * gTime))) : 0.0;
    vec3 seen = sky(dir, px * (hit ? 4.0 : 1.0));
    if (hit) {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - ndv, 4.0);
        float dif = max(dot(n, L), 0.0);
        float hot = pow(max(dot(dir, L), 0.0), 40.0);
        // The core lights everything round it.
        vec3 to = -normalize(p);
        float warm = max(dot(n, to), 0.0) / (0.4 + dot(p, p));
        if (what == 0.0) {
            // The core: level lines on a body of light, the crests bright and the troughs deep.
            float v = val;
            float wide = px * t * gSlope / max(length(p), 0.1);
            vec3 a = ink(0.05 + 0.05 * v + 0.20 * other), b = ink(0.40 + 0.13 * v);
            float up_ = smoothstep(-0.5, 0.9, gLobe > 0.5 ? abs(v) : v);
            col = a * (0.10 + 0.55 * dif) * (0.35 + 0.65 * up_) + a * a * up_ * (0.15 + 0.75 * k3) + seen * (0.18 + 0.9 * fr);
            for (int i = 0; i < 2; i++) {
                float m = i == 0 ? 5.0 : 20.0;
                float line_ = abs(fract(m * (0.10 * v + 1.0 * other) - 0.3 * gTime) - 0.5) / m;
                col += b * (i == 0 ? 0.85 : 0.35) * smoothstep(0.012 / float(i * 2 + 1) + wide, 0.0, line_) * (1.0 - smoothstep(0.25, 0.8, wide * m)) * (0.3 + 0.7 * up_);
            }
            // The still line itself, white hot.
            col += mix(b, vec3(1.0, 0.95, 0.85), 0.6) * smoothstep(0.022 + wide, 0.0, abs(v)) * (0.5 + 0.7 * mids);
            float c = (acos(clamp(on.y, -1.0, 1.0)) - gCrest.x) * 2.6;
            col += b * gCrest.y * 3.0 * exp(-c * c);
            col += hot * 0.7;
        } else if (what == 1.0) {
            // The cage: metal, chased with the wave itself, coloured by what it mirrors.
            float across = val / gWire;
            vec3 a = mix(vec3(1.0, 0.70, 0.32), ink(0.30 + 0.10 * on.y), 0.60);
            float wide = px * t * gSlope / (gCageR * max(ndv, 0.12));
            float bead = abs(fract(4.0 * other + 1.5 * across) - 0.5) * 2.0;
            float groove = smoothstep(0.75, 0.95, bead) * (1.0 - smoothstep(0.05, 0.2, wide));
            float two = abs(fract(17.0 * other) - 0.5) * 2.0;
            groove = max(groove, 0.6 * k1 * smoothstep(0.7, 0.95, two) * (1.0 - smoothstep(0.012, 0.05, wide)));
            col = a * (0.07 + 0.55 * dif) * (0.6 + 0.6 * bead) * (1.0 - 0.55 * groove) + a * (seen * (0.55 + 1.2 * fr) + 0.22 * fr) + hot * 0.8;
            col += lamp * a * warm * 1.5;
            col += ink(0.12) * groove * (0.12 + 0.55 * treb + 0.4 * drop);
        } else {
            // One of the twelve: glass, lit from its root to its points by its note.
            float note = sndChroma(id);
            vec3 a = ink(0.30 + id / 24.0), b = ink(0.62 + id / 24.0);
            float tipped = abs(val);
            col = mix(a, b, tipped) * (0.08 + 0.7 * dif + 0.9 * note * (1.0 - 0.6 * tipped)) + seen * (0.35 + 1.0 * fr) + hot * 1.1;
            col += b * smoothstep(0.75, 1.0, tipped) * (0.3 + 1.2 * note + 0.8 * hat);
            col += lamp * a * warm;
        }
        float haze = smoothstep(dist, dist + 2.2 * gCageR, t) * (1.0 - drop) * 0.35;
        col = mix(col, ink(0.6) * 0.10, haze);
    } else if (onDrum) {
        // The drum: a dark mirror, and the sand on it.
        float big = 1.0 + drop + room;
        vec2 q = p.xz / big;
        float r = length(q);
        float deg = rule;
        float shove = (r - 0.9 * gCrest.x) * 2.0;
        vec2 s = drum(q * (1.0 + 0.35 * gCrest.y * exp(-shove * shove)), deg);
        float grain = motionHash(floor(q * 170.0));
        float fine = 1.0 - smoothstep(0.002, 0.012, px * t);
        vec3 sand = mix(vec3(1.0, 0.75, 0.42), ink(0.22 + 0.10 * s.y), 0.55);
        float lift = 0.5 + 0.5 * s.y;
        col = seen * (0.55 + 0.35 * lift) * mix(0.55, 0.9, smoothstep(0.0, rim, r));
        // The orb seen in it.
        vec3 o = vec3(p.x, floor_, p.z);
        float b = dot(o, dir);
        float h = b * b - dot(o, o) + gCoreR * gCoreR * 1.3;
        float close_ = sqrt(max(dot(o, o) - b * b, 0.0));
        col += lamp * 0.9 * exp(-3.0 * max(close_ - gCoreR, 0.0)) * (0.35 + 0.65 * lift);
        col = mix(col, sand * (0.16 + 0.55 / (1.0 + 0.5 * dot(p, p) * 0.25)) * mix(1.0, 0.55 + 0.9 * grain, fine), s.x * 0.92);
        col += sand * s.x * step(0.93, grain) * fine * (0.3 + 1.5 * hat);
        col += sand * gCrest.y * 2.0 * exp(-shove * shove) * (0.2 + s.x);
        // Its edge, a hoop.
        col += mix(sand, vec3(1.0), 0.2) * smoothstep(0.06, 0.0, abs(r - rim + 0.06)) * 0.8;
        // Shade under the cage.
        col *= 1.0 - 0.45 * exp(-1.2 * r * r) * (1.0 - drop);
    } else {
        col = seen;
    }
    col += ink(0.12) * min(light, 1.6) * (0.05 + 0.13 * bass + 0.10 * k3);
    col *= mix(1.0, neonGlow(), 0.8);
    fragColor = vec4(neonFinish(col, 1.35), 1.0);
}
