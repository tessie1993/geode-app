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

// Chrysanthemum Lotus: cups in a ring in a cup, rolling round each other, over still black water.
//
// Fractal family: Steiner's porism. Between two circles, one in the other, stands a ring of circles, each touching both
// and its two neighbours. Push the inner one off its middle and the ring still closes, wherever it is begun: so it can
// roll round for ever, each circle swelling on the wide side and shrinking through the narrow. An inversion of space does
// it (lotus()), so circles may as well be balls. Here each ball is a cup with a hem of pointed petals, a cup stands in the
// middle too, and in every cup rolls a ring of its own, and in those cups again, down to buds.
//
// The pads on the water are the same rings, one outside the other without end; and the sky is the same rings again, folded over.
//
// ---- audio ------------------------------------------------------------------
//
//   beat         the rings roll on, each generation against the last
//   bass         the cups open and close
//   kick         a ring runs out over the water, and lifts the cups as it leaves them
//   snare        the middle cup is knocked off its place, and all the ring squeezes past it
//   mids         push the rings off centre
//   notes        each cup has a note of twelve; its petals and its buds light
//   hats         glints on the petals' edges
//   build        a stage a bar: the cups shut to buds, are drawn up to a tower, thrown off centre, laid open flat
//   drop         seen from above: a wheel of open flowers, the water all rings of light, every innermost cup a bud
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Ripples      how the kick stirs water and cups
//   TEXTURE  Buds         two generations of cups to four
//   FLOW     Off centre   rings that turn evenly to rings that squeeze through a gap
//   TONE     Lamp light   dark lacquer to petals lit from within, through other colours
//   BUILD    Petals       bare bowls to long pointed petals
//   SPACE    Tower        a sunken dish, a flower, a tower of cups
//
// Speed runs the clocks. Complexity (Morph) twists the petals, Warp and Turbulence stir the sky and the water, Intensity the light.
// Spawn floats a second lotus, Fractal adds the last generation, Front layer the lotus's size, Back layer the sky.
//
// Written from scratch; no code was taken from any published shader.

#define LO_TAU 6.2831853
#define LO_STEPS 80
#define LO_INKS 16
#define LO_LEVELS 4

vec3 gInk[LO_INKS];
// For each generation: how many in the ring, the middle one's radius, a ring one's radius, the turn of the ring.
vec4 gRingOf[LO_LEVELS];
// The inversion that pushes it off centre: the point (x, z), its distance squared less one, how high the ring stands.
vec4 gPush[LO_LEVELS];
float gLip;        // where the cups end: -1 a dish, 1 shut
float gPetal;
float gFlare;
float gLift;
float gWry;
float gDepth;      // generations, a part of one growing in
float gPearl;
float gSize;
float gBob;
float gWater;
float gRing;
float gHit;
float gTide;
float gStir;
float gTwin;
int gTwins;

// What map() was nearest to.
float gLev;
vec3 gOn;          // across the petal (0 its middle, 1 the gap), below the lip, inside or out
float gId;
float gBall;       // 1 a bud

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

float lotus(vec3 p) {
    p.y -= gBob;
    p /= gSize;
    float scale = gSize;
    float l0 = length(p);
    if (l0 > 1.75) return (l0 - 1.55) * gSize;
    float best = 1e3;
    float id = 0.0;
    for (int lev = min(int(uLife), 0); lev < LO_LEVELS; lev++) {
        float grown = clamp(gDepth - float(lev), 0.0, 1.0);
        if (grown <= 0.0) break;
        vec4 R = gRingOf[lev];
        float l = max(length(p), 1e-4);
        bool last = float(lev) + 1.0 >= gDepth;
        // The cup: a ball's shell cut off in petals.
        float a = atan(p.z, p.x) + gWry * p.y;
        float f = abs(fract(a * R.x / LO_TAU) - 0.5) * 2.0;     // 1 in the middle of a petal, 0 between two
        float lip = gLip + gPetal * (pow(f, 0.8) - 0.5);
        float up = max(p.y + 0.35, 0.0);
        float wide = 0.95 + gFlare * up * up - 0.05 * (1.0 - f) * smoothstep(-1.0, 0.3, p.y);
        float d = abs(l - wide) - 0.007 - 0.024 * smoothstep(0.0, 0.6, lip - p.y);
        d = max(d, (p.y - lip) * 0.62);
        float ball = 0.0;
        if (last || gPearl > 0.0) {
            // A bud: leaves folded over each other to a point.
            float pearl = l - (0.60 + 0.16 * f + 0.20 * sqr(clamp(p.y, 0.0, 1.0))) * grown;
            if (last) { d = mix(d, pearl, 1.0); ball = 1.0; }
        }
        d *= scale;
        if (d < best) {
            best = d;
            gLev = float(lev);
            gOn = vec3(1.0 - f, lip - p.y, l - wide);
            gId = id;
            gBall = ball;
        }
        if (last) break;
        // Well outside it nothing within can be nearer than the ball that holds it.
        if (l > 1.45) { best = min(best, (l - 1.25) * scale); break; }
        // In to the ring that rolls in it, which stands a little higher, the middle one highest.
        vec4 c = gPush[lev];
        float r2 = dot(p.xz, p.xz);
        p.y -= c.w + gLift * max(1.0 - r2, -0.3);
        p.xz = turn(R.w) * p.xz;
        vec3 e = p - vec3(c.x, 0.0, c.y);
        float k = c.z / dot(e, e);
        p = vec3(c.x, 0.0, c.y) + e * k;
        scale /= k;
        // Rolled: the ring turns in the even picture, where it is a plain wheel.
        p.xz = turn(-2.0 * R.w) * p.xz;
        float r = length(p.xz);
        float sec = LO_TAU / R.x;
        float w = atan(p.z, p.x);
        float n = floor(w / sec + 0.5);
        vec2 q = turn(n * sec) * p.xz;
        float mid = 0.5 * (1.0 + R.y);
        float dm = length(p) - R.y, dr = length(vec3(q.x - mid, p.y, q.y)) - R.z;
        if (dm < dr) {
            p /= R.y;
            scale *= R.y;
            id = id * 5.0 + 3.0;
        } else {
            p = vec3(q.x - mid, p.y, q.y) / R.z;
            scale *= R.z;
            id = id * 5.0 + mod(n + R.x, R.x) + 4.0;
        }
    }
    return best * 0.62;
}

float map(vec3 p) {
    float d = lotus(p);
    if (gTwins > 1) {
        vec4 a = vec4(gOn, gLev);
        vec2 b = vec2(gId, gBall);
        float e = lotus((p - vec3(1.9, gWater * (1.0 - gTwin), 1.1)) / gTwin) * gTwin;
        if (e < d) d = e;
        else { gOn = a.xyz; gLev = a.w; gId = b.x; gBall = b.y; }
    }
    return d;
}

/** The rings laid flat: x light on the circles' lines, y how deep in, z which. Outward ring after ring without end. */
vec4 rings(vec2 z, float px) {
    vec4 R = gRingOf[0];
    float r = max(length(z), 1e-4);
    float j = floor(-log(r) / log(R.y));
    float s = pow(R.y, j + 1.0);
    z *= s;
    px *= s;
    float way = mod(j, 2.0) < 0.5 ? 1.0 : -1.0;
    float line = 0.0, deep = 0.0, id = j;
    float held = 0.0;
    for (int lev = 0; lev < 3; lev++) {
        R = gRingOf[lev];
        float sec = LO_TAU / R.x;
        float w = atan(z.y, z.x) + way * R.w;
        float n = floor(w / sec + 0.5);
        float rr = length(z);
        vec2 q = rr * vec2(cos(w - n * sec), sin(w - n * sec));
        vec2 c = q - vec2(0.5 * (1.0 + R.y), 0.0);
        if (lev > 0 && rr < R.y) {
            z /= R.y;
            px /= R.y;
            id = id * 5.0 + 3.0;
        } else {
            z = c / R.z;
            px /= R.z;
            id = id * 5.0 + mod(n + 16.0 * R.x, R.x) + 4.0;
        }
        float l = length(z);
        float see = 1.0 - smoothstep(0.06, 0.22, px);
        line = max(line, smoothstep(0.045 + 1.2 * px, 0.0, abs(l - 0.93)) * see * (1.0 - 0.18 * float(lev)));
        held = l;
        if (l > 0.93) break;
        deep += 1.0;
        // Pushed off centre inside, as the cups are.
        vec4 g = gPush[lev];
        vec2 e = z - g.xy;
        float k = g.z / dot(e, e);
        z = g.xy + e * k;
        px *= k;
        way = -way;
    }
    return vec4(line, deep, id, held);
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
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float swing = SND_BAR_COUNT + phase;
    float walk = SND_BAR_COUNT + smoothstep(0.0, 0.7, phase);
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP;
    float c0 = held * smoothstep(0.0, 1.0, climb);
    float c1 = held * smoothstep(1.0, 2.0, climb);
    float c2 = held * smoothstep(2.0, 3.0, climb);
    float c3 = held * smoothstep(3.0, 4.0, climb);
    float past = held * max(climb - 4.0, 0.0);
    float time = dot(uSoundTimeSped, vec3(0.28));   // the sound's own clocks: silence stands still

    float tone = 0.8 * (k3 - 0.5) + 0.05 * walk + 0.17 * SND_SECTION_GLIDE + 0.12 * drop;
    for (int i = min(int(uLife), 0); i < LO_INKS; i++) {
        float t = float(i) / float(LO_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(LO_TAU * (vec3(0.02, 0.28, 0.40) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), t);
    }

    // ---- the rings ----
    float beat = SND_BEAT_COUNT + mix(clamp(SND_BEAT_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BEAT_PHASE), 0.7);
    float roll = 0.045 * beat + 0.10 * time;
    float off = (0.30 + 0.16 * sin(0.9 * walk) + 0.16 * (mids - 0.5) * awake) * (0.1 + 1.8 * k2) + 0.14 * snare + 0.30 * c2 * (1.0 - c3);
    off = clamp(off, 0.03, 0.66);
    for (int i = min(int(uLife), 0); i < LO_LEVELS; i++) {
        float n = i == 0 ? 8.0 : i == 1 ? 6.0 : i == 2 ? 5.0 : 6.0;
        float s = sin(3.14159265 / n);
        float rho = (1.0 - s) / (1.0 + s);
        float way = (i & 1) == 0 ? 1.0 : -1.0;
        gRingOf[i] = vec4(n, rho, 0.5 * (1.0 - rho), way * LO_TAU * roll * (1.0 + 0.4 * float(i)));
        float e = off * (i == 0 ? 0.8 : 1.0);
        float a = way * (0.5 * time + 0.35 * walk) + 2.1 * float(i);
        gPush[i] = vec4(cos(a) / e, sin(a) / e, 1.0 / (e * e) - 1.0, 0.20);
    }
    float breath = (bass - 0.5) * awake * (0.3 + 1.4 * k0);
    gLip = -0.02 + 0.22 * sin(0.8 * walk + 1.0) - 0.35 * breath;
    float stirred = 0.5 * (k0 - 0.5);
    gLip = mix(gLip, 0.55, c0 * (1.0 - c1));
    gLip = mix(gLip, 0.10, c1 * (1.0 - c3));
    gLip = mix(gLip, -0.25, c3);
    gLip = mix(gLip, -0.12 - 0.12 * sin(1.5708 * swing), drop) - stirred;
    gPetal = 1.5 * k4 + 0.15 * sin(0.7 * walk) + 0.2 * drop;
    gFlare = 0.16 + 0.10 * sin(0.6 * walk + 0.5) - 0.25 * c0 * (1.0 - c1) + 0.16 * drop;
    gLift = 0.18 + 0.14 * sin(0.7 * walk + 2.0) + 0.45 * c1 * (1.0 - c3) - 0.25 * c3 - 0.10 * drop + 0.10 * kick * k0 + 1.0 * (k5 - 0.5);
    gLift = clamp(gLift, -0.45, 0.85);
    gWry = 0.35 * sin(0.5 * walk) + 1.2 * neonForm() + 0.75 * drop;
    gDepth = clamp(2.0 + 3.2 * k1 + clamp(uFractal, 0.0, 1.0), 2.0, 4.0);
    gPearl = 0.0;
    gSize = 1.30 * (1.0 + 0.30 * uFrontLayer);
    gBob = 0.10 * k0 * sin(1.5708 * swing) + 0.10 * kick * k0;
    gWater = -0.62;
    gRing = mix(4.6, 0.4, sqrt(kick));
    gHit = 1.6 * k0 * smoothstep(0.0, 0.5, kick);
    gTwins = uSpawn > 0.0 ? 2 : 1;
    gTwin = 0.12 + 0.45 * clamp(uSpawn, 0.0, 1.0);
    gTide = 1.0 * time + 0.5 * uSoundTimeSped.y;
    gStir = (0.5 + 0.4 * mids) * (0.4 + 0.8 * k2) + 0.6 * neonFlow() + 0.4 * neonChaos();

    // ---- the eye ----
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float up = 0.52 + 0.24 * sin(1.3 * walk + 0.4);
    up = mix(up, 0.42, c0 * (1.0 - c1));
    up = mix(up, 0.22, c1 * (1.0 - c2));
    up = mix(up, 0.80, c2 * (1.0 - c3));
    up = mix(up, 1.05, c3);
    up = mix(up, 1.16 + 0.16 * sin(0.7854 * swing), drop);
    float dist = (2.75 + 0.5 * sin(1.7 * walk + 2.0) - 0.2 * c2 - 0.65 * drop) * mix(1.25, 1.0, smoothstep(0.45, 1.0, narrow));
    dist *= (1.0 - 0.22 * uCamDolly) * uCamFocal / 1.6;
    float az = 0.30 * time + 0.35 * walk;
    vec3 aim = vec3(0.0, 0.22 + 0.45 * max(gLift, 0.0), 0.0) + 0.28 * vec3(sin(1.1 * walk), 0.0, cos(1.3 * walk)) * (1.0 - 0.5 * held);
    vec3 F = -vec3(cos(up) * cos(az), sin(up), cos(up) * sin(az));
    vec3 X = normalize(cross(vec3(0.0, 1.0, 0.0), F));
    mat3 B = mat3(X, cross(F, X), F);
    // From above there is no upright: the eye rolls, so no pair of cups can sit level.
    float roll_ = drop * (0.75 + 0.35 * sin(0.7854 * swing));
    B = B * mat3(cos(roll_), sin(roll_), 0.0, -sin(roll_), cos(roll_), 0.0, 0.0, 0.0, 1.0);
    vec3 ro = aim - F * dist + B * vec3(0.12 * clamp(uCamPos.xy, -1.5, 1.5), 0.0);
    ro.y = max(ro.y, gWater + 0.35);
    B = B * uCamBasis;
    vec3 rd = normalize(B * vec3(uv, uCamFocal));
    float px = 1.4 / (uResolution.y * max(uCamFocal, 0.2));

    float t = 0.05;
    float end = 9.0;
    float far0 = 0.0;          // the way to the water, once the ray has been thrown back by it
    float wet = 0.0;
    vec3 sea = vec3(0.0);
    vec3 ripple = vec3(0.0, 1.0, 0.0);
    bool hit = false;
    int most = int(clamp(uSteps * 1.25, 30.0, float(LO_STEPS)));
    float near_ = 1e3;
    vec3 n = vec3(0.0);
    vec3 p = ro;
    vec4 on = vec4(0.0);
    vec2 more = vec2(0.0);
    int tap = 0;
    float used = 0.0;
    // The march, thrown back once by the water, and after a hit the four taps of the normal: one call of the field.
    for (int i = min(int(uLife), 0); i < LO_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        vec3 at = hit ? p + o * (0.7 * px * (t + far0) + 0.0005) : ro + rd * t;
        float d = map(at);
        if (hit) {
            n += o * d;
            tap++;
            if (tap == 4) break;
            continue;
        }
        near_ = min(near_, d);
        if (d < px * (t + far0) * (0.8 + 0.03 * float(i))) {
            hit = true;
            p = at;
            on = vec4(gOn, gLev);
            more = vec2(gId, gBall);
            used = float(i);
            continue;
        }
        float down = rd.y < -1e-4 && wet < 0.5 ? (gWater - ro.y) / rd.y : 1e3;
        if (down > end) down = 1e3;
        t += d;
        if (t > down) {
            // The water: a ring runs out over it, and a slow breath crosses it.
            sea = ro + rd * down;
            float r = length(sea.xz);
            float k = (r - gRing) * 2.2;
            float w = gHit * exp(-k * k);
            vec2 out_ = sea.xz / max(r, 1e-3);
            vec2 g = out_ * (-0.35 * k * w + 0.06 * uKnob[0] * sin(9.0 * r - 2.4 * gTide) * exp(-0.35 * r));
            g += (0.036 * uKnob[0] * uKnob[0] + 0.004 + 0.03 * neonChaos()) * vec2(sin(3.1 * sea.z + 0.9 * gTide), sin(2.7 * sea.x - 0.7 * gTide));
            g /= 1.0 + 0.10 * down * down;
            ripple = normalize(vec3(-g.x, 1.0, -g.y));
            wet = 1.0;
            far0 = down;
            ro = sea;
            rd = reflect(rd, ripple);
            rd.y = abs(rd.y) + 1e-3;
            t = 0.01;
        }
        if (t > end || i >= most) break;
    }
    vec3 way = rd;
    if (hit) { n = normalize(n); way = reflect(rd, n); }

    // Water and sky are the same rings: the pads where the ray met the water, the sky where it went after.
    vec3 flow = vec3(0.0), pads = vec3(0.0);
    for (int i = min(int(uLife), 0); i < 2; i++) {
        if (i == 0 && wet < 0.5) continue;
        vec2 z = sea.xz / (1.36 * gSize);
        float fine = px * far0 / (1.36 * gSize) / max(dot(ripple, normalize(ro - (ro - rd))), 0.2);
        if (i == 1) {
            // The sky's rings, seen from below and folded in by a stir.
            z = way.xz / (0.35 + abs(way.y)) * 1.25 * (1.0 - 0.3 * uBackLayer);
            fine = px * (hit ? 7.0 : 3.0);
            for (int j = 0; j < 2; j++) {
                float f = float(j);
                z += gStir * vec2(sin(1.6 * z.y + 0.31 * gTide + f), sin(1.8 * z.x - 0.27 * gTide + 2.0 * f)) * 0.22;
            }
        }
        vec4 g = rings(z, fine);
        float note = sndChroma(g.z) * awake;
        float r = length(z);
        float swirl = 0.5 + 0.5 * sin(2.0 * z.x + 1.7 * sin(1.6 * z.y + 0.2 * gTide) + 0.3 * gTide);
        vec3 c = ink((i == 0 ? 0.60 : 0.50) + 0.05 * g.y + 0.08 * swirl);
        vec3 b = ink((i == 0 ? 0.72 : 0.62) + 0.06 * g.y);
        float dome = max(1.0 - g.w * g.w, 0.0);
        if (i == 0) {
            float k = (r * 1.36 * gSize - gRing) * 1.6;
            float ring = min(gHit, 1.0) * exp(-k * k);
            pads = c * c * (0.03 + 0.10 * step(0.5, g.y) * (0.4 + dome)) + b * g.x * (0.34 + 0.9 * note + 0.5 * drop) + b * ring * (0.20 + 0.6 * g.x);
            pads *= smoothstep(8.0, 2.0, far0 - 1.0);
        } else {
            flow = c * c * (0.10 + 0.34 * swirl + 0.40 * dome * step(0.5, g.y)) + b * g.x * (0.45 + 0.5 * note);
        }
    }
    vec3 col = flow;
    if (hit) {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - ndv, 3.0);
        vec3 key = normalize(B * vec3(-0.5, 0.75, -0.6));
        float dif = max(dot(n, key), 0.0);
        float back = max(-dot(n, key), 0.0);
        float hot = pow(max(dot(way, key), 0.0), 40.0);
        float note = sndChroma(more.x) * awake;
        float lev = on.w;
        float hue = 0.02 + 0.10 * lev + 0.05 * mod(more.x, 3.0);
        vec3 a = ink(hue), b = ink(hue + 0.12), c = ink(hue + 0.42);
        float ao = 1.0 - 0.5 * used / float(LO_STEPS);
        if (more.y > 0.5) {
            // A bud.
            float seam = smoothstep(0.35, 1.0, on.x);
            vec3 q = ink(hue + 0.20 + 0.16 * ndv - 0.14 * seam);
            col = q * q * (0.16 + 0.80 * dif + 0.35 * k3) * ao + ink(hue + 0.62) * fr * 0.55 + flow * 0.25 * fr + hot * 0.6;
            col += ink(hue + 0.42) * seam * (0.16 + 0.5 * hat) * ao;
            col += ink(hue + 0.30) * ndv * ndv * (0.9 * note + 0.22 * drop);
        } else {
            float inner = step(on.z, 0.0);
            float down = clamp(on.y, 0.0, 1.6);
            float mid = 1.0 - on.x;          // 1 on the petal's middle line
            vec3 base = mix(mix(b, a, smoothstep(0.0, 0.7, down)), c * 0.8, 0.55 * (1.0 - inner));
            // Veins run up the petal and draw together at its point; bands cross them.
            float fan = on.x / max(0.25 + 0.75 * smoothstep(0.0, 0.8, down), 0.1);
            float vein = 0.5 + 0.5 * cos(fan * LO_TAU * 4.0);
            float lg = log2(max(down, 0.02)) * 2.2 - 0.10 * gTide;
            float line = smoothstep(0.12, 0.0, abs(fract(lg) - 0.5)) * smoothstep(0.0, 0.10, down);
            base *= 0.70 + 0.30 * vein;
            base = mix(base, ink(hue + 0.24), 0.45 * smoothstep(0.2, 0.0, abs(fract(lg * 0.5) - 0.5)));
            float dark = mix(0.55, 1.0, smoothstep(1.3, 0.1, down)) * ao;
            col = base * base * (0.12 + 0.95 * dif + 0.2 * ndv + 0.7 * back * (0.3 + 1.2 * k3)) * dark;
            col += flow * (0.08 + 0.8 * fr) * dark + ink(hue + 0.5) * line * (0.16 + 0.4 * treb + 0.5 * note) * dark;
            // Light stands in the cups.
            col += ink(0.12 + 0.05 * lev) * inner * smoothstep(0.1, 1.2, down) * (0.06 + 0.42 * k3) * (0.5 + 0.8 * bass);
            float rim = smoothstep(0.09, 0.0, abs(on.y));
            col += ink(hue + 0.50) * rim * (0.24 + 0.7 * hat + 0.6 * note);
            col += b * 0.55 * note + hot * vec3(1.0, 0.95, 0.88) * 0.7;
        }
        col *= mix(1.0, neonGlow(), 0.7);
    }
    col += ink(0.12) * 0.12 * exp(-near_ * 14.0) * (1.0 - wet);
    if (wet > 0.5) {
        float see = 0.20 + 0.80 * pow(1.0 - clamp(dot(ripple, normalize(vec3(-rd.x, rd.y, -rd.z))), 0.0, 1.0), 2.5);
        col = col * (hit ? max(see, 0.42) : see * 0.8) + pads;
        col = mix(col, flow, smoothstep(0.45 * end, 0.95 * end, far0) * (hit ? 0.0 : 1.0));
    }
    fragColor = vec4(neonFinish(col, 1.15), 1.0);
}
