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

// Flame Veil: silk folded by a strange attractor, sheet within sheet without end.
//
// Fractal family: strange attractors (Ikeda's whirl, with the sine folds of Clifford's and de Jong's maps).
//
// Such a map takes the plane, turns it more the nearer the middle it is, shakes it into waves, shrinks it and moves it
// on; done over and over everything is drawn on to one endlessly folded thread. Here it is run backward. The number of
// steps a place takes to be thrown out is a smooth height, and its level lines are the edges of the cloth after one
// fold, two folds, three. The map's numbers change slowly along the third direction, so the level lines are swept into
// sheets: scrolls, fans and pleats that never cross, narrow at one end and flaring at the other. Each sheet is silk: it
// lets light through square on, shows its sheen along its threads, and thickens to a bright line where it turns edge on
// to the eye. Some sheets are embroidered. Twelve pearls lie on the attractor itself, each where the map sends the last.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         billows: how deep the waves in the cloth are
//   mids         wind the whirl tighter
//   kick         a bulge passes outward through every sheet in turn
//   snare        the pleats slip along
//   notes        the twelve pearls, and the embroidery of every twelfth sheet
//   hats         glints in the gold thread
//   build        a stage a bar: the whirl tightens, the pleats double, the cloth closes into a scroll, it opens in fans;
//                after that it goes on between pleats and fans
//   drop         the cloth falls into a rose: the same fold in five, six or eight petals round one heart, flaring at us
//   section      how many petals, which colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Billow       how hard the bass and the kick fill the cloth
//   TEXTURE  Embroidery   bare silk to cloth thick with gold thread
//   FLOW     Pleats       smooth scrolls to deep crumpled waves
//   TONE     Sheen        matt velvet dark to wet shining silk, through other colours
//   BUILD    Layers       a few wide veils to very many
//   SPACE    Distance     from close among the folds to the whole cloth from afar
//
// Speed runs the clocks. Complexity (Morph) winds the whirl, Warp and Turbulence crumple, Intensity the light. Spawn
// lays more sheets between, Fractal folds once more, Front layer the near veils, Back layer the far ones.
//
// Written from scratch; no code was taken from any published shader.

#define FV_TAU 6.2831853
#define FV_RATE(k) (FV_TAU * float(k) / 7100.0)
#define FV_STEPS 72
#define FV_INKS 24
#define FV_FOLDS 6

vec3 gInk[FV_INKS];
float gShrink;     // the map: how much smaller each time
vec2 gMove;        // how far on
float gTurn;       // how far round, and how much more in the middle
float gWhirl;
float gWave;       // the pleats: how deep, how many
float gMany;
float gSlip;
float gFolds;
float gAlong;      // where we are along the third direction
float gLay;        // how many sheets to a fold
vec2 gRing;        // the kick: which sheet it is at, how strong
float gPetals;     // the rose
int gPetalNo;
float gFlare;
float gWring;
float gEnds;
float gMid;
vec2 gBlow;        // the wind in it, running down its length: how strong, how far on

// What cloth() found.
vec3 gUp;          // the way across the sheets, as long as they are close
vec2 gEnd;         // where the place came from: a chart of the cloth itself
float gFine;       // how fast that chart runs

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 mul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}

/** The height whose every whole number is a sheet, at p; X, Y and Z carry its slope along. */
float cloth(vec3 p) {
    float h = p.z + gAlong;
    // Flared, and wrung about its own length.
    float soft = 1.0 / sqrt(1.0 + 0.12 * p.z * p.z);
    float big = exp(-gFlare * p.z * soft);
    float a = gWring * p.z;
    float cs = cos(a) * big, sn = sin(a) * big;
    vec2 z = vec2(cs * p.x - sn * p.y, sn * p.x + cs * p.y);
    vec2 X = vec2(cs, sn), Y = vec2(-sn, cs), Z = -gFlare * soft * soft * soft * z + gWring * vec2(-z.y, z.x);
    if (gPetals > 0.0) {
        // Round and round: one turn of the plane is laid over itself n times.
        float r = max(length(z), 0.02);
        vec2 e = z / r;
        vec2 en = e;
        for (int i = 1; i < 8; i++) { if (i >= gPetalNo) break; en = mul(en, e); }
        float n = float(gPetalNo);
        vec2 zz = r * en;
        vec2 ej = vec2(e.x, -e.y);
        vec2 q = mul(ej, X); X = mix(X, mul(en, vec2(q.x, n * q.y)), gPetals);
        q = mul(ej, Y); Y = mix(Y, mul(en, vec2(q.x, n * q.y)), gPetals);
        q = mul(ej, Z); Z = mix(Z, mul(en, vec2(q.x, n * q.y)), gPetals);
        z = mix(z, zz, gPetals);
    }
    // What changes along the length.
    vec2 mv = gMove + vec2(0.30 * sin(0.47 * h), 0.34 * cos(0.39 * h));
    vec2 dmv = vec2(0.141 * cos(0.47 * h), -0.1326 * sin(0.39 * h));
    float tu = gTurn + 0.55 * sin(0.31 * h);
    float dtu = 0.1705 * cos(0.31 * h);
    float sl = gSlip + 0.60 * h;
    float un = 1.0 / gShrink;
    float n = 0.0;
    for (int i = 0; i < FV_FOLDS; i++) {
        float on = clamp(gFolds - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        vec2 w = (z - mv) * un;
        vec2 A = X * un, B = Y * un, C = (Z - dmv) * un;
        float m = 1.0 / (1.0 + dot(w, w));
        float t = tu - gWhirl * m;
        float k = 2.0 * gWhirl * m * m;
        vec2 e = vec2(cos(t), -sin(t));
        vec2 v = mul(w, e);
        vec2 iv = vec2(v.y, -v.x);   // turning the other way
        A = mul(A, e) + iv * k * dot(w, A);
        B = mul(B, e) + iv * k * dot(w, B);
        C = mul(C, e) + iv * (k * dot(w, C) + dtu);
        float s1 = gMany * v.x + sl;
        v.y += gWave * sin(s1);
        float d = gWave * cos(s1);
        A.y += d * gMany * A.x; B.y += d * gMany * B.x; C.y += d * (gMany * C.x + 0.60);
        float s2 = gMany * v.y + 1.0 - 0.7 * sl;
        v.x += gWave * sin(s2);
        d = gWave * cos(s2);
        A.x += d * gMany * A.y; B.x += d * gMany * B.y; C.x += d * (gMany * C.y - 0.42);
        z = mix(z, v, on);
        X = mix(X, A, on); Y = mix(Y, B, on); Z = mix(Z, C, on);
        n += on;
    }
    float r2 = dot(z, z) + 0.03;
    float l = 0.5 / log(un);
    gUp = -2.0 * l * gLay * vec3(dot(z, X), dot(z, Y), dot(z, Z)) / r2;
    gEnd = z;
    gFine = length(vec2(length(X), length(Y)));
    // The far ends are drawn in, so that the whole hangs in the air as one body.
    float f = n - log(r2) * l - gEnds * (p.z - gMid) * (p.z - gMid) + gBlow.x * sin(1.7 * p.z - gBlow.y);
    gUp.z += (1.7 * gBlow.x * cos(1.7 * p.z - gBlow.y) - 2.0 * gEnds * (p.z - gMid)) * gLay;
    float ring = (f - gRing.x) * 0.9;
    return (f + gRing.y * exp(-ring * ring)) * gLay;
}

/** Where the map sends z, forward: the way the pearls go. */
vec2 send(vec2 z, float h) {
    float sl = gSlip + 0.60 * h;
    z.x -= gWave * sin(gMany * z.y + 1.0 - 0.7 * sl);
    z.y -= gWave * sin(gMany * z.x + sl);
    float t = gTurn + 0.55 * sin(0.31 * h) - gWhirl / (1.0 + dot(z, z));
    z = mul(z, vec2(cos(t), sin(t)));
    return z * gShrink + gMove + vec2(0.30 * sin(0.47 * h), 0.34 * cos(0.39 * h));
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
    float sec = floor(SND_SECTION_ID + 0.5);
    float climb = SND_CLIMB;
    float held = SND_IN_BUILD;
    float c0 = held * clamp(climb, 0.0, 1.0);
    float c1 = held * clamp(climb - 1.0, 0.0, 1.0);
    float c2 = held * clamp(climb - 2.0, 0.0, 1.0);
    float c3 = held * clamp(climb - 3.0, 0.0, 1.0);
    float c4 = held * clamp(climb - 4.0, 0.0, 1.0);
    float cyc = held * sin(1.7 * max(climb - 5.0, 0.0));
    float drop = SND_IN_DROP;
    float time = uTime * 0.9;

    float tone = 0.8 * (k3 - 0.5) + 0.085 * walk + 0.19 * SND_SECTION_GLIDE + 0.12 * drop;
    for (int i = 0; i < FV_INKS; i++) {
        float t = float(i) / float(FV_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(FV_TAU * (vec3(0.95, 0.27, 0.55) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.75), t);
    }

    // ---- the map ----
    float form = neonForm();
    float s = sin(0.9 * walk + 0.7);
    gShrink = 0.62 + 0.05 * sin(0.21 * time);
    gMove = vec2(0.55 + 0.15 * sin(0.17 * time), 0.10);
    gTurn = 0.5 + 0.35 * sin(0.7 * walk) + 0.10 * uSoundTimeSped.y;
    gWhirl = 2.6 + 1.6 * s + 1.0 * mids + 3.0 * form + 3.5 * c0 * (1.0 - c1) - 2.0 * c1 * (1.0 - c2) + 5.0 * c2 * (1.0 - c3) - 2.0 * c3 + 2.0 * cyc;
    gWhirl = mix(gWhirl, 2.0 + 1.0 * sin(1.5708 * swing), drop);
    gWave = (0.34 - 0.08 * s - 0.10 * held + 0.22 * c1 * (1.0 - c2) - 0.15 * c2 * (1.0 - c3) + 0.08 * c3 - 0.10 * drop) * (0.15 + 1.7 * k2);
    gWave += (0.05 + 0.70 * k0) * 0.40 * (bass - 0.45) * awake + 0.35 * neonFlow() + 0.35 * neonChaos();
    gWave = max(gWave, 0.0);
    gMany = 1.6 + 0.4 * sin(0.5 * walk + 1.0) + 0.7 * c1 - 0.4 * c3;
    gSlip = 0.30 * time + 0.8 * k0 * snare + 0.12 * uSoundTimeSped.x;
    gFolds = mix(1.9 + 0.6 * k4 + 0.4 * c4, 1.0 + 0.4 * k4, drop) + clamp(uFractal, 0.0, 1.0);
    gEnds = mix(0.50, 0.16, drop);
    gMid = 0.9 * (1.0 - drop);
    gLay = (1.05 + 2.4 * max(k4 - 0.5, 0.0) + 0.6 * clamp(uSpawn, 0.0, 1.0)) * mix(0.45, 1.0, min(2.0 * k4, 1.0));
    gLay *= 1.0 + 0.5 * drop;
    float beat = SND_BEAT_COUNT + smoothstep(0.0, 0.8, clamp(SND_BEAT_PHASE, 0.0, 1.0));
    gBlow = vec2((0.03 + 0.75 * k0 * k0) * (0.35 + 0.8 * bass) * awake, 0.25 * FV_TAU * mod(beat, 256.0));
    gRing = vec2(mix(4.8, -1.0, 1.0 - kick), 0.0);
    gRing.y = 0.9 * k0 * smoothstep(0.02, 0.35, kick);
    gPetals = drop;
    gPetalNo = 5 + int(mod(sec, 3.0)) + int(mod(sec, 3.0) > 1.5);
    gFlare = mix(0.36 + 0.12 * sin(0.7 * walk) - 0.14 * c3, -0.09, drop);
    gWring = 0.10 * sin(0.6 * walk) + 0.30 * c2 * (1.0 - c4) + 0.12 * drop;
    gAlong = 0.55 * time + 0.10 * uSoundTimeSped.x;

    // ---- the eye ----
    // The cloth widens along z; from the side it is a fan, from the end the whole fold.
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float side = 0.62 + 0.50 * sin(1.25 * walk + 2.4) + 0.35 * c0 * (1.0 - c1) - 0.3 * c2;
    side = mix(side, 0.16 * sin(0.9 * swing), drop);
    float round_ = 0.22 * time + 0.45 * walk;
    float dist = (6.2 + 0.9 * sin(0.8 * walk) - 0.6 * c1 + 1.5 * c3 + drop * (2.6 - 1.6 * sin(1.7 * swing))) * mix(mix(0.45, 1.0, min(2.0 * k5, 1.0)), 1.9, max(2.0 * k5 - 1.0, 0.0));
    dist *= mix(1.25, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.22 * uCamDolly) * uCamFocal / 1.6;
    vec3 F = vec3(sin(side) * cos(round_), sin(side) * sin(round_), cos(side));
    vec3 U0 = vec3(-sin(0.13 * time), cos(0.13 * time), 0.0);
    vec3 R = normalize(cross(U0, F));
    vec3 U = cross(F, R);
    vec3 ta = vec3(0.45, 0.0, 0.6) * (1.0 - drop) + 0.12 * vec3(clamp(uCamPos.xy, -1.5, 1.5), 0.0);
    vec3 ro = ta - F * dist;
    vec3 rd = mat3(R, U, F) * normalize(uCamBasis * vec3(uv, uCamFocal));
    float px = 1.6 / (uResolution.y * max(uCamFocal, 0.2));

    // ---- through the cloth ----
    vec3 L = normalize(mat3(R, U, F) * vec3(-0.45, 0.70, -0.35));
    vec3 col = vec3(0.0);
    float through = 1.0;
    float far_ = dist + 4.6;
    float t = max(0.35, dist - 4.6);
    float was = 0.0;
    float tWas = t;
    int most = int(clamp(uSteps * 0.8, 24.0, float(FV_STEPS)));
    for (int i = 0; i < FV_STEPS; i++) {
        if (i >= most || t > far_ || through < 0.03) break;
        vec3 p = ro + rd * t;
        float f = cloth(p);
        float rate = dot(gUp, rd);
        if (i > 0) {
            float over = abs(floor(f) - floor(was));
            if (over > 0.0) {
                // One sheet or more between here and the last look. Draw the nearest of them.
                float level = f > was ? floor(was) + 1.0 : floor(was);
                float back_ = clamp((level - was) / (abs(f - was) < 1e-5 ? 1e-5 : f - was), 0.0, 1.0);
                float at = mix(tWas, t, back_);
                float close_ = max(length(gUp), 1e-3);
                vec3 n = gUp / close_;
                float nv = abs(dot(n, rd));
                if (dot(n, rd) > 0.0) n = -n;
                float id = level;
                float pick = fract(id * 0.618 + 0.3);
                // Silk: its threads run along the length of the cloth.
                float hue = 0.075 * id + 0.05 * sin(gEnd.x * 0.8);
                vec3 a = ink(hue), b = ink(hue + 0.30);
                vec3 T = normalize(vec3(0.0, 0.0, 1.0) - n * n.z + 1e-4);
                vec3 H = normalize(L - rd);
                float th = dot(T, H);
                float satin = pow(max(1.0 - th * th, 0.0), 24.0) * pow(max(dot(n, H), 0.0), 2.0);
                float lit = 0.5 + 0.5 * dot(n, L);
                lit *= lit;
                // Sheets closer than a stride run together to one velvet.
                float crowd = smoothstep(0.35, 1.1, close_ * max(abs(dot(n, rd)), 0.25) * (t - tWas));
                lit = mix(lit, 0.42, crowd);
                satin *= 1.0 - crowd;
                float edge = pow(1.0 - nv, 4.0) * (1.0 - 0.7 * crowd);
                hue = mix(hue, 0.075 * f + 0.0, crowd);
                a = mix(a, ink(hue), crowd);
                vec3 c = a * a * (0.10 + 0.85 * lit) * (0.8 + 0.4 * (1.0 - k3));
                c += b * edge * (0.40 + 0.5 * k3) + mix(a, vec3(1.0, 0.95, 0.9), 0.35) * satin * (0.35 + 1.1 * k3);
                // Its weave: fine pleats, seen as streaks of light.
                float weave = px * at * gFine / max(nv, 0.25);
                float streak = 0.5 + 0.5 * sin(9.0 * gEnd.x + 4.0 * sin(3.0 * gEnd.y + 1.5 * p.z));
                float fine = 0.5 + 0.5 * sin(37.0 * gEnd.x + 11.0 * gEnd.y);
                c *= 1.0 + (0.9 * (streak * streak - 0.4) * (1.0 - smoothstep(0.05, 0.25, weave)) + 0.45 * (fine - 0.5) * (1.0 - smoothstep(0.015, 0.06, weave))) * (0.3 + 1.0 * k1);
                // A lantern at the heart, seen through it.
                vec2 in_ = p.xy - 0.6 * gMove;
                c += ink(hue + 0.14) * (0.10 + 0.40 * bass) * exp(-2.2 * dot(in_, in_)) * (1.0 - 0.6 * drop);
                // Where the sheets crowd, less light comes in.
                c *= 0.35 + 0.65 / (1.0 + 0.10 * close_);
                // Embroidery on some of them: a chart of where the cloth came from, sewn in gold.
                float note = sndChroma(id);
                float sewn = smoothstep(-0.02, 0.10, pick - 1.0 + 1.05 * k1 * k1) * step(0.01, k1) * (1.0 - crowd);
                float w = weave;
                float fade = 1.0 - smoothstep(0.10, 0.45, w * 1.2);
                float alpha = 1.0 - exp(-(0.42 + 0.35 * pick) / max(nv, 0.12));
                if (sewn * fade > 0.0) {
                    vec2 g = vec2(gEnd.x + gEnd.y, gEnd.x - gEnd.y) * 1.2;
                    g += 0.25 * sin(g.yx * 2.0 + vec2(0.0, 1.0) + 2.0 * (p.z + gAlong));
                    vec2 q = abs(fract(g) - 0.5);
                    float line_ = min(q.x, q.y) * 1.2;
                    float th2 = smoothstep(0.012 + 1.0 * w, 0.003, line_) * sewn * fade;
                    vec3 gold = mix(vec3(1.0, 0.62, 0.20), b, 0.65);
                    c = mix(c, gold * (0.16 + 0.5 * lit + 0.6 * satin + 1.3 * note + 0.8 * hat * step(0.5, fract(7.3 * g.x + 3.1 * g.y + 0.3 * time))), th2);
                    alpha = mix(alpha, 0.9, th2);
                }
                float ring = gRing.y * exp(-0.8 * pow(id / gLay - gRing.x, 2.0));
                c += b * ring * 0.35;
                // More than one sheet at once is simply thicker.
                alpha = 1.0 - pow(1.0 - alpha, min(over, 3.0));
                float layer = at < dist ? uFrontLayer : uBackLayer;
                alpha *= smoothstep(-1.6, -0.2, id / gLay - 0.7 * gPetals) * smoothstep(0.4, 1.5, at) * clamp(1.0 + layer, 0.0, 1.0) * (1.0 - smoothstep(0.75 * far_, far_, at));
                c = mix(c, c * 0.35 + ink(0.62) * 0.05, smoothstep(0.6 * dist, far_, at));
                col += through * alpha * c;
                through *= 1.0 - alpha;
            }
        }
        // On to where the next sheet should be.
        float to = rate > 0.0 ? floor(f) + 1.0 - f : f - floor(f);
        float hop = (to + 0.06) / max(abs(rate), 1e-3);
        was = f;
        tWas = t;
        t += clamp(hop, 0.030, f < -2.0 * gLay ? 0.6 : 0.16);
    }
    // Behind it a deep glow, warm at the heart.
    vec3 h = vec3(dot(ta - ro, R), dot(ta - ro, U), dot(ta - ro, F));
    vec2 heart = uv - (transpose(uCamBasis) * h).xy / max(h.z, 0.1) * uCamFocal;
    float hr = dot(heart, heart);
    if (through > 0.02) {
        // The same folds, enormous, far off: the way the air moves.
        vec2 q = uv * 0.9 + 0.35 * vec2(sin(0.11 * time), cos(0.09 * time));
        gEnds = 0.0;
        gFolds = 1.6;
        float f = cloth(vec3(q * 1.5, 0.5 * sin(0.2 * time)));
        float wide = px * 1.6 * 2.4 * length(gUp.xy);
        float v = 0.5 + 0.5 * cos(FV_TAU * f);
        float fine = 1.0 - smoothstep(0.15, 0.6, wide);
        vec3 a = ink(0.42 + 0.05 * f), b = ink(0.60 + 0.05 * f);
        vec3 g = mix(a * a * 0.03, a * a * 0.11, mix(0.3, v * v * v, fine));
        for (int i = 0; i < 3; i++) {
            // Threads of three weights, the lesser ones breathing in and out.
            float k = exp2(float(i));
            float on = i == 0 ? 1.0 : 0.5 + 0.5 * sin(0.8 * f + 2.0 * gEnd.x + 0.6 * time + float(i));
            g += mix(b, a, 0.4 * float(i)) * (0.34 / k) * on * smoothstep(0.030 * k + k * wide, 0.0, abs(fract(k * f) - 0.5)) * (1.0 - smoothstep(0.10, 0.45, k * wide));
        }
        float away = (f / gLay - gRing.x) * 0.9;
        g += b * gRing.y * 0.4 * exp(-away * away);
        col += through * (g * (1.0 - 0.3 * uBackLayer) + ink(0.45) * (0.05 + 0.22 * bass) * exp(-2.0 * hr));
    }

    // The pearls, strung along the attractor itself down the length of the cloth.
    vec2 z = vec2(0.4, 0.2);
    float shown = mix(0.45, 1.0, through) * (1.0 - gPetals);
    if (shown > 0.0) {
        for (int i = 0; i < 14; i++) {
            float k = float(i - 2);
            float at = (max(k, 0.0) - 5.5) * 0.40;
            z = send(z, at + gAlong);
            z = send(z, at + gAlong);
            if (i < 2) continue;
            vec3 o = vec3(turn(gWring * at) * z * exp(gFlare * at / sqrt(1.0 + 0.12 * at * at)), at) - ro;
            float b = dot(o, rd);
            float d2 = max(dot(o, o) - b * b, 0.0);
            float note = sndChroma(k);
            float R0 = 0.030 + 0.045 * note;
            float ball = 1.0 - smoothstep(0.7 * R0, R0, sqrt(d2));
            col += mix(ink(0.083 * k), vec3(1.0, 0.95, 0.85), 0.35) * shown * (0.10 + 1.0 * note * note) * (0.0016 / (d2 + 0.0024) + 0.7 * ball);
        }
    }
    col *= mix(1.0, neonGlow(), 0.8);
    fragColor = vec4(neonFinish(col, 1.6), 1.0);
}
