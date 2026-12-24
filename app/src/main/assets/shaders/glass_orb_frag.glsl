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

// Glass Orb: a great glass ball set with pearls, every pearl set with pearls, and the light it throws.
//
// FRACTAL FAMILY: Schottky groups (Indra's pearls), on the Riemann sphere. Caps are laid out on the ball by the mirrors
// of an octahedron. A point inside a cap is sent out of it by an inversion and a turn, lands among the caps again, and
// so on: every cap holds an image of all the others, for ever. The turn makes the images spiral. One number walks the
// first cap about its mirror triangle, so six pearls divide into twenty-four, close up to twelve, open and close to
// eight. A Mobius boost slides the whole pattern from pole to pole.
//
// The ball is modelled (its pearls stand out in the outline), clear between the pearls, with a second ball turning in
// it. The ground is the same ball laid flat by stereographic projection, as if a lamp stood on its north pole, so what
// moves on the ball moves in the light on the ground. A string of beads climbs round it on a loxodrome, and the sky is
// a marbled liquid. In the drop the ground falls away and the sky turns out to be the inside of a greater ball.
//
// ---- audio ------------------------------------------------------------------
//
//   bass      the pearls swell until they kiss
//   kick      a ring climbs the ball from the bottom to the top, and so runs out over the ground
//   snare     the twist within every pearl snaps round and eases back
//   hats      the engraved lines between the pearls glint
//   notes     each bead of the string is a note
//   mids      the string climbs, and the liquid folds
//   pitch     where the lamp stands
//   build     a stage to a bar: the pearls divide into the next arrangement, the ball grows, the eye comes round
//   drop      inside the greater ball, all of it wound into spirals
//   section   the arrangement, the colours and the side it is seen from
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Swell        how far the music swells the pearls and how strong the ring is
//   TEXTURE  Pearls       from a few smooth balls to pearls in pearls in pearls with engraving between them
//   FLOW     Spiral       from pearls at rest to images wound into spirals
//   TONE     Milk or ink  from pale milk glass to black glass with coloured edges, in other colours
//   BUILD    Kiss         from small beads far apart to great caps that press against each other
//   SPACE    Inside out   from a ball far off over the ground to the inside of the greater ball
//
// Speed runs the clocks. Complexity (Morph) and Fractal add depth, Formula walks the arrangement on, Warp and
// Turbulence bend the ball, Spawn adds a second ball, Front layer sizes the ball, Back layer the sky's pearls.
//
// Written from scratch; no code was taken from any published shader.

#define GO_TAU 6.2831853
#define GO_STEPS 64
#define GO_DEEP 8
#define GO_INKS 24
#define GO_BEADS 22

vec3 gInk[GO_INKS];
vec3 gAxis;       // the first cap's middle, in the mirrors' own triangle
vec3 gCap;        // the centre of the sphere that cuts it
float gCapR;
vec2 gWind;       // the turn inside every pearl
vec3 gLean;       // and what it turns about: never the pearl's own middle, so no image sits dead centre
float gBoost;     // the Mobius slide, pole to pole
float gDeep;      // how many pearls in pearls
float gHigh;      // how far they stand out
float gBody;      // the ball's radius
float gBend;
vec2 gRing;       // the kick: which height it has reached, how strong
mat3 gSpin;
float gFold;
float gRun;

// What pearls() found.
float gLvl;       // how many pearls deep
float gEdge;      // distance to the nearest pearl's rim
float gCut;       // distance to the nearest engraved line
float gSize;      // the size of one unit here
vec3 gLast;       // where the walk ended
float gDome;      // how high up its own pearl
float gHand;      // where it stood before each mirror took it, so in the drop no two halves are dressed alike

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 fold(vec3 p) {
    p = abs(p);
    if (p.x < p.y) p.xy = p.yx;
    if (p.x < p.z) p.xz = p.zx;
    if (p.y < p.z) p.yz = p.zy;
    return p;
}

/** The slide from pole to pole; k is what it does to sizes. */
vec3 slide(vec3 n, out float k) {
    k = sqrt(1.0 - gBoost * gBoost) / (1.0 + gBoost * n.y);
    return vec3(n.x * k, (n.y + gBoost) / (1.0 + gBoost * n.y), n.z * k);
}

vec3 inwards(vec3 p, float d2) {
    p = gCap + (p - gCap) * (gCapR * gCapR / d2);
    return p * gWind.x + cross(gLean, p) * gWind.y + gLean * (dot(gLean, p) * (1.0 - gWind.x));
}

/** How far the pearls stand out in direction n, three deep. */
float relief(vec3 n) {
    float s;
    vec3 p = slide(n, s);
    s = 1.0 / s;
    float h = 0.0;
    float r2 = gCapR * gCapR;
    for (int i = 0; i < 3; i++) {
        p = fold(p);
        vec3 d = p - gCap;
        float d2 = dot(d, d);
        if (d2 > r2) break;
        float on = clamp(gDeep - float(i), 0.0, 1.0);
        h += on * gHigh * gCapR / s * (1.0 - d2 / r2) * (i == 0 ? 1.0 : 0.62 - 0.12 * float(i));
        s *= r2 / max(d2, 1e-4);
        p = inwards(p, max(d2, 1e-4));
    }
    float w = (n.y - gRing.x) * 4.0;
    return h + gRing.y * exp(-w * w);
}

/** The walk out of every pearl in direction n (a unit there is `unit` across). */
void pearls(vec3 n, float unit, float px) {
    float s;
    vec3 p = slide(n, s);
    s /= unit;
    s = 1.0 / max(s, 1e-5);
    float r2 = gCapR * gCapR;
    gLvl = 0.0;
    gDome = 0.0;
    gEdge = 1e3;
    gCut = 1e3;
    float w = (n.y - gRing.x) * 4.0;
    r2 *= 1.0 + 2.0 * gRing.y * exp(-w * w);
    gHand = 0.0;
    for (int i = 0; i < GO_DEEP; i++) {
        if (i < 4) gHand += 0.55 * dot(p, vec3(0.75, -0.53, 0.40));
        p = fold(p);
        vec3 d = p - gCap;
        float d2 = max(dot(d, d), 1e-5);
        float on = clamp(gDeep - float(i), 0.0, 1.0);
        gEdge = min(gEdge, abs(sqrt(d2) - sqrt(r2)) / s + (1.0 - on) * 0.2);
        if (d2 > r2 || on <= 0.0 || gCapR / s < 2.2 * px) break;
        gLvl += on;
        gDome = mix(gDome, 1.0 - d2 / r2, on);
        s *= r2 / d2;
        p = inwards(p, d2);
    }
    gCut = min(min(p.x - p.y, p.y - p.z), p.z) / s;
    gSize = 1.0 / s;
    gLast = p;
}

float ball(vec3 p) {
    float r = length(p);
    vec3 q = p + gBend * sin(2.3 * p.yzx + vec3(0.0, 1.7, 3.1) + gRun);
    return (r - gBody * (1.0 + relief(normalize(gSpin * q)))) * 0.52;
}

float map(vec3 p) {
    float d = ball(p);
    if (uSpawn > 0.0) {
        float s = 0.20 + 0.30 * clamp(uSpawn, 0.0, 1.0);
        vec3 q = p - vec3(1.75, 0.55, 0.5);
        float e = length(q) - 1.6 * s;
        d = min(d, e > 0.2 ? e : (length(q) - s * (1.0 + relief(normalize(gSpin * q.yzx)))) * 0.62);
    }
    return d;
}

/** The marbled liquid in direction d: warp fed by warp, drawn in bands. */
vec3 liquid(vec3 d, float dark) {
    vec3 q = d * 1.7;
    q += gFold * 0.60 * sin(1.5 * q.yzx + vec3(0.0, 2.0, 4.0) + 0.6 * gRun);
    q += gFold * 0.42 * sin(2.3 * q.zxy + vec3(1.0, 3.0, 5.0) - 0.5 * gRun);
    q += gFold * 0.26 * sin(3.9 * q.yzx + vec3(2.0, 0.5, 1.5) + 0.8 * gRun);
    float v = q.x + 0.8 * q.y + 0.6 * q.z;
    float s = 2.1 * v - 0.15 * gRun;
    float e = abs(fract(s) - 0.5) * 2.0;
    float at = floor(s) + smoothstep(0.35, 0.65, fract(s));
    float w = 0.5 + 0.5 * sin(at * 2.4 + 1.2 * q.z);
    vec3 c = mix(ink(0.40 + 0.05 * v), ink(0.60 + 0.04 * v), w) * (0.10 + 0.46 * smoothstep(1.0, 0.0, e) * (0.35 + 0.65 * w));
    // Fine grain runs along the bands, and a bright thread where two meet.
    c *= 0.72 + 0.28 * smoothstep(-0.2, 0.5, sin(26.0 * v + 3.0 * q.y));
    c += ink(0.96 + 0.06 * v) * 0.75 * smoothstep(0.86, 0.99, e) * (0.25 + 0.75 * pow(0.5 + 0.5 * sin(2.0 * q.y + 1.0), 2.0));
    return c * dark;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float energy = clamp(uIntensity, 0.0, 2.0);
    float kick = clamp(sndShaped(SND_KICK_ENV), 0.0, 1.0) * min(energy, 1.4);
    float snare = clamp(sndShaped(SND_SNARE_ENV), 0.0, 1.0);
    float hat = clamp(sndShaped(SND_HAT_ENV), 0.0, 1.0);
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * energy;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3);
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_SECTION_BARS + phase;
    float swing = SND_BAR_COUNT + phase;  // the song's bars: what sways on them is not jerked by a new section
    float climb = SND_CLIMB;
    float build = SND_IN_BUILD;
    float more = build * climb / (1.0 + 0.22 * climb);
    float drop = SND_IN_DROP;
    vec3 T = uSoundTimeSped;
    gRun = 0.30 * T.y;

    float tone = 0.8 * (k3 - 0.5) + 0.10 * SND_SECTION_GLIDE + 0.05 * more + 0.30 * drop + 0.03 * SND_NOTE_TIME + 0.62;
    for (int i = 0; i < GO_INKS; i++) {
        vec3 c = clamp(pal(float(i) / float(GO_INKS) + tone), 0.0, 1.0);
        gInk[i] = mix(c, c * c * (1.5 - 0.5 * c), 0.7) + 0.02;
    }
    float ink_ = smoothstep(0.35, 1.0, k3);

    // ---- the pearls: where the first cap stands, how wide it is, how it is wound ----
    float s = SND_SECTION_GLIDE * 1.0 + 0.7 * uMorph + 3.0 * clamp(uFormula, 0.0, 1.0) + 0.12 * T.x + SND_CLIMB;
    s = mod(s + 0.35, 3.0);
    float into = smoothstep(0.15, 0.85, fract(s));
    const vec3 A = vec3(1.0, 0.0, 0.0);
    const vec3 B = vec3(0.7071, 0.7071, 0.0);
    const vec3 C = vec3(0.57735);
    gAxis = normalize(s < 1.0 ? mix(A, B, into) : (s < 2.0 ? mix(B, C, into) : mix(C, A, into)));
    float kiss = s < 1.0 ? mix(0.785, 0.5236, into) : (s < 2.0 ? mix(0.5236, 0.6155, into) : mix(0.6155, 0.785, into));
    float a = kiss * (0.55 + 0.62 * k4) * (0.90 + 0.10 * k0 + 0.55 * k0 * (clamp(bass, 0.32, 1.0) - 0.45)) + 0.05 * drop;
    a = clamp(a, 0.12, 1.05);
    gCap = gAxis / cos(a);
    gCapR = tan(a);
    float w = 3.2 * (k2 - 0.25) * (0.6 + 0.4 * sin(0.23 * T.y)) + 1.1 * snare * (0.3 + k2) + 0.5 * drop * (1.0 + 0.8 * sin(1.5708 * swing)) + 0.35 * more;
    w += 0.9;
    gWind = vec2(cos(w), sin(w));
    gLean = normalize(gAxis + 1.05 * vec3(sin(0.13 * T.x), 0.8, cos(0.13 * T.x)) - 1.05 * gAxis.yzx);
    gBoost = clamp(0.42 * sin(0.21 * T.y + 1.0) + 0.45 * drop * sin(0.7854 * swing), -0.75, 0.75);
    gDeep = clamp(0.9 + 5.2 * k1 + 1.5 * uMorph + 1.5 * uFractal, 1.0, min(2.0 + uSteps / 16.0, float(GO_DEEP)));
    gHigh = 0.36 * (0.7 + 0.6 * k4) * (0.55 + 0.35 * k0 + 0.95 * k0 * min(bass, 1.0)) + 0.24 * drop;
    gFold = 0.55 + 0.6 * k2 + 0.25 * mids + 0.4 * uWarp;
    gBend = 0.05 * (uWarp + uTurbulence) + 0.03 * max(k2 - 0.5, 0.0);
    gRing = vec2(mix(1.25, -1.15, kick), (0.05 + 0.22 * k0) * smoothstep(0.02, 0.35, kick));
    gBody = (0.86 + 0.08 * more + 0.04 * bass) * (1.0 + 0.45 * uFrontLayer) * (1.0 + 0.10 * drop);
    float spin = 0.16 * T.x + 0.4 * SND_SECTION_GLIDE + 0.55 * more;
    float tip = 0.55 * sin(0.17 * T.y) - 0.30 * more + 0.6 * drop;
    mat2 sy = turn(spin), sx = turn(tip);
    mat2 sz = turn(0.62 + 0.25 * sin(0.11 * T.x) + 1.05 * more);
    gSpin = mat3(sz[0][0], sz[0][1], 0.0, sz[1][0], sz[1][1], 0.0, 0.0, 0.0, 1.0)
          * mat3(1.0, 0.0, 0.0, 0.0, sx[0][0], sx[0][1], 0.0, sx[1][0], sx[1][1])
          * mat3(sy[0][0], 0.0, sy[0][1], 0.0, 1.0, 0.0, sy[1][0], 0.0, sy[1][1]);

    // ---- the eye: round the ball, high and low, near and far ----
    float inside = clamp(drop + 2.0 * max(k5 - 0.5, 0.0), 0.0, 1.0);
    float narrow = smoothstep(0.45, 1.0, uSceneView.x);
    float yaw = 0.10 * T.y + 0.9 * SND_SECTION_GLIDE + 0.5 * more;
    float lift = 0.42 + 0.34 * sin(0.27 * T.x + 0.4) - 0.10 * more - 0.55 * drop;
    float dist = mix(4.6, 3.5, min(2.0 * k5, 1.0)) + 0.45 * sin(0.19 * T.y) - 0.18 * more - 0.1 * drop;
    dist *= mix(1.45, 1.0, narrow) * (1.0 - 0.25 * uCamDolly);
    vec3 ro = dist * vec3(sin(yaw) * cos(lift), sin(lift), cos(yaw) * cos(lift));
    float groundY = -mix(1.55, 1.22, min(2.0 * k5, 1.0)) - 0.10 * more;
    ro.y = max(ro.y, groundY + 0.35 - 2.0 * inside);
    vec3 fw = normalize(vec3(0.0, 0.12 - 0.25 * inside, 0.0) - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    vec2 off = vec2(0.24 * sin(0.31 * T.y + 2.0) * narrow, 0.10 * sin(0.23 * T.x));
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv + off, uCamFocal)));
    ro += 0.15 * (uCamPos.x * rt + uCamPos.y * up) / (1.0 + length(uCamPos.xy));
    growSetup(ro, 4.0, true);
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));

    // ---- the ball ----
    float reach = gBody * (1.0 + gHigh * gCapR * 1.25 + gRing.y + 2.0 * gBend) + 0.02;
    if (uSpawn > 0.0) reach = 2.7;
    vec2 span = glassSphere(ro, rd, vec3(0.0), reach);
    float t = max(span.x, 0.02);
    bool hit = false;
    if (span.y > 0.0) {
        int most = int(clamp(uSteps * 0.8, 24.0, float(GO_STEPS)));
        for (int i = 0; i < GO_STEPS; i++) {
            if (i >= most || t > span.y) break;
            float d = map(ro + rd * t);
            if (d < px * t) { hit = true; break; }
            t += d;
        }
    }
    float tG = rd.y < -1e-4 ? (groundY - ro.y) / rd.y : 1e4;
    if (hit && tG < t) hit = false;

    vec3 key = normalize(mix(vec3(0.5, 0.35, 0.3), vec3(-0.2, 1.0, 0.25), clamp(SND_PITCH_HEIGHT, 0.0, 1.0)));
    vec3 lamp = normalize(key + 0.3 * rt - 0.5 * fw);
    float bright = hit ? 1e3 : 0.0;

    // ---- the beads on their loxodrome ----
    float bT = hit ? t : 1e3;
    float bId = -1.0;
    vec3 bN = vec3(0.0);
    float climbB = 0.22 * T.y;
    for (int i = 0; i < GO_BEADS; i++) {
        float u = (float(i) + fract(climbB)) / float(GO_BEADS);
        float l = 5.0 * (u - 0.5);
        float ang = 2.4 * l + 0.2 * T.x;
        float lat = 1.0 / cosh(l);
        float R = 1.62 + 0.55 * drop;
        vec3 c = R * vec3(lat * cos(ang), tanh(l) * 0.92, lat * sin(ang));
        float r = (0.030 + 0.105 * lat) * (1.0 + 0.5 * uFrontLayer) * smoothstep(0.0, 0.06, u) * smoothstep(1.0, 0.94, u);
        r *= smoothstep(1.0, 2.8, length(c - ro));
        r *= 1.0 + 0.9 * (k0 - 0.3) * sndChroma(mod((float(i) - floor(climbB)) * 7.0, 12.0));
        vec2 h = glassSphere(ro, rd, c, r);
        if (h.x > 0.0 && h.x < bT) {
            bT = h.x;
            bId = float(i) - floor(climbB);
            bN = (ro + rd * h.x - c) / r;
        }
    }
    if (bId >= -900.0 && bN != vec3(0.0) && bT < tG) hit = false;
    else bN = vec3(0.0);
    bool bead = bN != vec3(0.0);

    // ---- where this pixel looks: on, into the ball, or off a bead ----
    vec3 n = vec3(0.0);
    vec3 p = ro + rd * t;
    vec3 dir = rd;
    vec3 look = rd;
    vec3 here = vec3(0.0);
    vec4 at0 = vec4(0.0);
    if (hit) {
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 o = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += o * map(p + o * (0.7 * px * t + 0.0015));
        }
        n = normalize(n);
        dir = reflect(rd, n);
        look = glassRefract(rd, n, 1.0 / glassIor(1.28));
        here = normalize(gSpin * p);
    } else if (bead) {
        // Glass beads: the world stands on its head in them.
        dir = normalize(rd - 1.5 * bN * abs(dot(rd, bN)));
    }
    // One liquid for sky, mirror and all.
    vec3 sea = liquid(dir, 1.0);

    // ---- pearls: up to three looks at the same walk ----
    vec3 col = sea;
    vec3 inner = vec3(0.0);
    int looks = hit ? 3 : (bead ? 0 : 1);
    for (int i = 0; i < 3; i++) {
        if (i >= looks) break;
        vec3 q;
        float unit = 1.0;
        float wide = px * t;
        if (hit) {
            if (i == 2) { q = here; unit = gBody; }
            else {
                // The ball within, turning the other way, or the far wall.
                float R = i == 0 ? gBody : gBody * 0.52;
                vec2 h = glassSphere(p, look, vec3(0.0), R);
                float far_ = i == 0 ? h.y : h.x;
                if (far_ <= 0.0) continue;
                q = normalize(p + look * far_);
                q = i == 0 ? gSpin * q : (gSpin * q.zxy) * vec3(-1.0, 1.0, 1.0);
                unit = R;
                wide *= 1.6;
            }
        } else if (tG < 60.0 && inside < 0.999) {
            // The ground: the ball laid flat by its lamp.
            vec2 g = (ro.xz + rd.xz * tG) / (1.9 * (1.0 + 0.35 * more));
            float g2 = dot(g, g);
            q = vec3(2.0 * g.x, g2 - 1.0, 2.0 * g.y) / (1.0 + g2);
            unit = 1.9 * (1.0 + g2) * 0.5;
            wide = px * tG * (1.0 + 0.4 / max(-rd.y, 0.04));
            q.xz = turn(spin) * q.xz;
        } else {
            // The greater ball, from within.
            vec3 e = mix(rd, normalize(rd + 0.35 * ro / dist), inside);
            e.xy = turn(0.13 * T.x) * e.xy;
            e.yz = turn(0.4 + 0.09 * T.y) * e.yz;
            q = growBackdrop(e, 0.2);
            q = normalize(q);
            unit = 1.0 + 0.5 * uBackLayer;
            wide = px * 1.2;
        }
        pearls(q, unit, wide);
        float lv = gLvl;
        float rim = smoothstep(2.2, 0.5, gEdge / max(wide, 0.0035 * unit));
        float glow = exp(-gEdge * 26.0 / unit);
        float cut = smoothstep(1.8, 0.4, gCut / max(wide, 0.002 * unit)) * smoothstep(0.5 * wide, 6.0 * wide, gSize * 0.3);
        // Every other pearl answers in the far colour.
        float odd = 0.5 - 0.5 * cos(3.14159265 * lv);
        float hand = gHand * drop;
        float hue = 0.05 * lv + 0.70 * odd + 0.06 * gLast.x + 0.08 * gLast.z + 0.24 * hand;
        float oil = 0.5 + 0.5 * cos(9.0 * gLast.y + 7.0 * gLast.z + 1.3 * lv - 1.5 * gRun);
        vec3 body = mix(ink(hue), ink(hue + 0.12), oil) * clamp(1.0 - 0.85 * hand, 0.25, 1.6);
        vec3 hot = mix(ink(0.42 - 0.30 * odd + 0.05 * lv), vec3(1.0, 0.95, 0.88), 0.35);
        if (hit && i < 2) {
            vec3 c = body * (0.10 + 0.55 * oil) * min(lv + 0.25, 1.0) + hot * (0.55 * rim + 0.30 * glow) + ink(0.1) * cut * 0.3;
            c *= i == 0 ? 0.42 : 1.05;
            inner = i == 0 ? c : mix(inner, c, 0.86);
        } else if (hit) {
            float ndv = max(-dot(n, rd), 0.0);
            float fr = glassFresnel(ndv, 1.5);
            float dif = 0.5 + 0.5 * dot(n, lamp);
            float solid = clamp(0.30 * lv, 0.0, 0.85) * mix(1.0, 0.55, ink_);
            vec3 film = ink(0.5 * ndv + 0.15 * lv + 0.2 * gRun) ;
            vec3 skin = mix(body, vec3(0.96, 0.93, 0.90), 0.55 * (1.0 - smoothstep(0.0, 0.55, k3))) * (0.16 + 0.95 * dif * dif);
            skin += film * 0.35 * (1.0 - ndv);
            col = mix(inner * (0.55 + 0.45 * ndv) * mix(vec3(1.0), film + 0.4, 0.35), skin, solid);
            col += sea * (0.35 + 2.6 * fr);
            col += hot * rim * (0.35 + 0.35 * dif) + body * glow * 0.18;
            col += ink(0.93) * cut * (0.25 + 1.5 * hat);
            vec3 h = normalize(lamp - rd);
            float sp = max(dot(n, h), 0.0);
            col += vec3(1.0, 0.96, 0.9) * (pow(sp, 160.0) * 1.5 + pow(sp, 24.0) * 0.14);
            col += film * pow(1.0 - ndv, 4.0) * 0.8;
            float w_ = (here.y - gRing.x) * 5.0;
            col += hot * exp(-w_ * w_) * gRing.y * 2.2;
        } else {
            float far_ = tG < 60.0 && inside < 0.999 ? smoothstep(4.0, 30.0, tG) : 0.0;
            float lit = mix(0.90, 1.0, inside);
            vec3 c = body * (0.10 + 0.30 * oil + 0.55 * gDome) * min(0.45 * lv, 1.0) * (0.8 + 0.5 * inside);
            c += hot * 0.30 * pow(gDome, 6.0) * min(lv, 1.0);
            c += hot * (rim * 0.55 + glow * 0.14) * (0.25 + 0.25 * lv) * clamp(1.0 - 0.8 * hand, 0.2, 1.5);
            c += ink(0.93) * cut * (0.10 + 0.8 * hat);
            c += sea * (0.55 - 0.25 * inside);
            float w_ = (q.y - gRing.x) * 6.0;
            c += hot * exp(-w_ * w_) * gRing.y * 1.8;
            if (tG < 60.0 && inside < 0.999) {
                vec2 g = ro.xz + rd.xz * tG;
                float r = length(g);
                // Under the ball: its shade, and in the middle of that the lamp's own heat.
                c *= 0.40 + 0.60 * smoothstep(0.2, 1.7, r) + 0.9 * exp(-10.0 * r * r);
                c = mix(c * 1.45, sea, far_);
            }
            float show = tG < 60.0 && inside < 0.999 ? 1.0 : mix(0.0, 1.0, max(inside, 0.55));
            // Sky and ground both melt into the liquid at the horizon.
            show *= mix(smoothstep(0.02, 0.35, abs(rd.y)), 1.0, inside);
            col = mix(sea, c * lit, show);
        }
    }
    if (bead) {
        float note = sndChroma(mod(bId * 7.0, 12.0));
        note *= note;
        float ndv = max(-dot(bN, rd), 0.0);
        vec3 c = ink(0.02 + 0.05 * mod(bId, 3.0) + 0.70 * mod(bId, 2.0));
        col = sea * (0.8 + 1.4 * ndv) + c * (0.10 + 0.9 * note * ndv);
        float core = smoothstep(0.80, 0.97, ndv);
        col += mix(c, vec3(1.0, 0.95, 0.88), 0.5) * core * (0.25 + 1.2 * note);
        col += vec3(1.0, 0.95, 0.9) * pow(max(dot(bN, normalize(lamp - rd)), 0.0), 120.0) * 1.4;
        col += c * pow(1.0 - ndv, 2.0) * 1.5;
    }
    col *= 1.0 - 0.22 * dot(uv, uv) * 0.35;
    // A soft shoulder: bright stays coloured.
    col = max(col, 0.0) * 1.35;
    float m = max(max(col.r, col.g), col.b);
    col *= (1.0 - exp(-1.5 * m)) / max(m, 1e-3) * mix(1.0, 0.96, m);
    fragColor = vec4(grade(col), 1.0);
}
