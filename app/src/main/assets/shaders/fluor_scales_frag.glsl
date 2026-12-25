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
//#include lib_shade

// Fluor Scales: rings, horns and spindles, one turning into the other, covered in scales that are covered in scales.
//
// Fractal family: Dupin's cyclides, the surfaces whose lines of curvature are all circles. Take away one line from space, and the
// rest is a half plane turned round that line; in the half plane's own hyperbolic measure there are three kinds of circle, about
// a point, about a point at infinity, and along a line. Turned round, the first are rings, the second horns that all meet in one
// point, the third spindles from pole to pole. One number leads from kind to kind without a break, and turning space about a
// circle (an inversion, bit by bit) turns each into every other of its kind: thick here, thin there, swallowing the eye.
//
// LIGHT comes from inside. While the shells are rings a rope of light runs through the middle of them; it falls on whatever faces
// it, shines through the thin edges of the scales and leaks out between them.
//
// THE SCALES lie in the two families of circles. Those cross square everywhere, so no scale is ever stretched, only larger near
// and smaller far, down to nothing at the poles; and each carries nine more, and those nine more. Shell stands in shell without
// end, each parted into bodies side by side, the next turning the other way; the eye is always in the clear between two of them.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         the light within: it falls on all that faces the core and leaks out between the scales
//   kick         a wave runs through shell after shell: bodies swell, scales stand up and light
//   snare        the scales bristle
//   mids         the bodies grow stouter
//   notes        each pane has its note and lights with it
//   hats         the edges of the scales, glowing
//   pitch        the height of the light
//   build        a bar at a time the light within rises, the rings close toward horns, and we come nearer
//   drop         the horns part into spindles, seen from between them, toward the pole
//   section      space turns on, the next hues
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Bristle      how hard the beat raises the scales and swells the bodies
//   TEXTURE  Scale in scale   smooth scales .. scales on scales on scales, edged with light
//   FLOW     Twist        bodies side by side .. wound round one another
//   TONE     Season       the hues
//   BUILD    Girth        slender ribs with the next shell between .. stout bodies pressed together
//   SPACE    Nearness     a whole ring seen from afar .. in among the scales
//
// Speed runs the clocks. Formula leads the rings toward horns, Morph and Turbulence turn space further, Warp winds the bodies,
// Fractal goes a scale deeper, Front layer sets the size of the scales, Back layer the light of the far wall, Shadow the dark
// between bodies, Escape colour the hues from shell to shell. Written from scratch.

#define FS_PI 3.14159265
#define FS_TAU 6.2831853
#define FS_STEPS 96
#define FS_INKS 16
#define FS_DEEP 4

vec3 gInk[FS_INKS];
float gT;
float gKind;        // above 0 rings, 0 horns, below 0 spindles
float gRoot;
mat4 gTurn;
float gStep, gGrow;
float gMany, gCover, gThick, gRelief, gDeep, gFlow, gWind, gLift, gSpin;
float gRing, gRingOn, gClear, gShade, gPx, gLive;
vec3 gEye;
bool gNear;

// what map() found
float fShell, fLobe, fSide, fScale, fWave, fCord, fCore, fCoreOff;
vec2 fPat;
vec3 fHit;          // of the coarsest scale: how far from its edge, how near its tip, off its keel
vec2 fId;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    d = d * d * (3.0 - 2.0 * d);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

/** One lay of scales, kite shaped, each over the feet of the next: height; e: from its edge, toward its tip, off its keel. */
float lay(vec2 p, float wide, out vec3 e, out vec2 id) {
    vec2 a = vec2(p.x + p.y, p.y - p.x);
    id = floor(a);
    vec2 f = a - id;
    float edge = min(1.0 - f.x, 1.0 - f.y), foot = min(f.x, f.y);
    float along = 0.5 * (f.x + f.y);
    e = vec3(edge, along, f.x - f.y);
    float keel = smoothstep(0.16, 0.0, abs(e.z)) * smoothstep(0.1, 0.4, foot);
    vec2 b = f * (1.0 - f);
    return (0.10 + 0.50 * along * along + 7.0 * b.x * b.y) * smoothstep(0.0, 0.20 + 1.5 * wide, edge) + 0.12 * keel;
}

/** Where a point of ours lies in the turned space, and how much larger things are there. */
vec4 turned(vec3 p) {
    float pp = dot(p, p);
    vec4 X = gTurn * (vec4(2.0 * p, pp - 1.0) / (pp + 1.0));
    float down = max(1.0 - X.w, 1e-4);
    return vec4(X.xyz / down, 2.0 / ((1.0 + pp) * down));
}

/** Which shell of the family goes through q. */
float shellAt(vec3 q) {
    float f = (dot(q, q) + gKind) / (2.0 * max(length(q.xy), 1e-4));
    return log(max(f + sqrt(max(f * f - gKind, 1e-6)), 1e-6));
}

/** All of space but one line is a half plane turned round that line, and in the half plane's own (hyperbolic) measure the rings,
 *  horns and spindles are the circles of three kinds. gKind goes from kind to kind without a break. */
float map(vec3 p) {
    vec4 there = turned(p);
    vec3 q = there.xyz;
    float grow = there.w;
    float rho = max(length(q.xy), 1e-4), B = dot(q, q), z = q.z;
    float phi = atan(q.y, q.x);
    float w = shellAt(q);
    float v = 2.0 * gRoot * z, u = B - gKind;
    if (gKind > 1e-3) v = atan(v, u) / gRoot;
    else if (gKind < -1e-3) { v = clamp(v / u, -0.99999, 0.99999); v = 0.5 * log((1.0 + v) / (1.0 - v)) / gRoot; }
    else v = 2.0 * z / max(u, 1e-5);

    // Shell in shell, from the core out to the line, set so that the eye is always in the clear between two.
    float n = floor((w - gGrow) / gStep + 0.5);
    float wk = gGrow + n * gStep;
    float id = n;
    float ew = exp(wk);
    float rk = 0.5 * (ew - gKind / ew);
    float off = w - wk;
    float dir = mod(id, 2.0) < 0.5 ? 1.0 : -1.0;
    float unit = rho / grow;
    float wave = gRingOn * exp(-3.0 * (w - gRing) * (w - gRing));
    fWave = wave;

    // Each shell is parted into bodies that run round it side by side, thick in the middle: rings while the shells are rings,
    // horns that meet in one point, spindles from point to point. Between them one sees the next shell, turning the other way.
    float m = 6.0 + mod(id, 3.0);
    float g = 2.0 * z / (B + abs(gKind) + 0.05);
    float turn = phi + dir * gSpin * (1.0 + 0.3 * sin(id)) + gWind * dir * g;
    float lobe = turn * m / FS_TAU;
    float l0 = floor(lobe + 0.5);
    vec2 c = vec2((lobe - l0) * FS_TAU / m, off);
    vec2 ab = vec2(FS_PI / m * gCover * (1.0 + 0.12 * sin(2.4 * id + 1.7 * l0 + 0.17 * gT) + 0.05 * wave), gThick * (1.0 + 0.15 * wave));
    ab *= smoothstep(0.12, 0.34, rk) + 0.001;                // the thinnest shells grow in, they do not appear
    float e0 = length(c / ab), e1 = length(c / (ab * ab));
    float d = e0 < 0.05 ? -min(ab.x, ab.y) : e0 * (e0 - 1.0) / e1;
    bool none = rk < 0.13;                                   // no ring thinner than this about the core
    float next = max(gStep - abs(off) - gThick * 1.3 - 0.04, 0.03);
    // The core: a ring of light, while there is one.
    float core = gKind > 1e-3 ? w - log(gRoot) - 0.028 * (1.0 + 0.30 * sin(3.0 * v * gRoot + 14.0 * phi) + 0.12 * sin(9.0 * v * gRoot - 42.0 * phi)) : 9.0;
    fCoreOff = gKind > 1e-3 ? max(w - log(gRoot), 0.0) : 9.0;
    fSide = c.y / ab.y;
    fCore = none ? 1.0 : 0.0;
    d = none ? min(next, max(core, 0.0)) : min(d, next);
    float open_ = gClear - length(p - gEye);
    if (d > 0.12 && !gNear) return max((d < 0.5 ? d - 0.05 : 0.45 + 0.35 * (d - 0.5)) * unit * 0.72, open_);

    // The scales lie in the bodies' own two families of circles, round them and along them. These cross square, so a scale is as
    // wide as it is long wherever it lies, and only its size changes.
    float round_ = atan(c.x / ab.x, c.y / ab.y) / FS_TAU;
    float along = rk * v;
    vec2 pat = vec2(round_ * gMany, along * gMany / 1.75 + dir * gFlow * 0.25);
    if (none) pat = vec2(v * gRoot, phi);
    fPat = pat; fShell = id; fScale = unit * 1.75 / gMany; fLobe = sin(FS_TAU * 2.0 * l0 / m + 1.3 * id);
    float px = gPx * length(p - gEye) / fScale;
    float h = 0.0, amp = 1.0;
    vec2 s = pat;
    for (int i = 0; i < FS_DEEP; i++) {
        float seen = (i == 0 ? smoothstep(0.42, 0.12, px) : smoothstep(0.26, 0.07, px)) * clamp(gDeep - float(i), 0.0, 1.0);
        if (seen < 0.01 && i > 0) break;
        vec3 e; vec2 who;
        float y = lay(s, px, e, who);
        if (i == 0) { fHit = e; fId = vec2(mod(who.x - who.y, 2.0 * gMany), who.x + who.y); y += gLift * sin(fId.x * 2.1 + fId.y * 1.3) * e.y + 0.8 * wave * e.y; }
        h += seen * amp * y;
        amp *= 0.27; px *= 3.0; s *= 3.0;
    }
    float skin = gRelief * h * 1.75 / gMany * 0.34;
    // Where a ring's rows meet it wears a collar.
    float seam = gKind > 1e-3 ? rk * (FS_PI / gRoot - abs(v)) : 9.0;
    float collar = 0.045 * sqrt(max(1.0 - seam * seam / 0.0016, 0.0));
    fCord = smoothstep(0.042, 0.036, seam);
    d = none ? min(next, core) : min(d - max(skin * (1.0 - fCord), collar) + 0.03, next);
    return max(d * unit * 0.66, open_);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gLive = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * gLive;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * gLive;
    float hat = max(neonSparkle(), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * gLive;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * gLive;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * gLive;
    float climb = SND_CLIMB, held = SND_IN_BUILD, open_ = SND_IN_DROP;
    float swing = SND_BAR_COUNT + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float tight = (1.0 - exp(-0.45 * climb)) * held;
    float over = smoothstep(0.0, 1.0, open_);
    gT = 0.8 * uSoundTimeSped.x + 0.6 * uSoundTimeSped.y;

    float tone = 0.8 * (k3 - 0.5) + 0.012 * gT - 0.10 + 0.16 * SND_SECTION_GLIDE - 0.035 * climb - 0.36 * open_;
    for (int i = 0; i < FS_INKS; i++) {
        float x = float(i) / float(FS_INKS);
        float deep = smoothstep(0.60, 0.68, x) * smoothstep(0.98, 0.90, x);
        float t = mix(tone + 0.76 + 0.60 * (x < 0.60 ? x / 0.55 : (1.0 - x) / 0.40), 1.27 + 0.3 * (k3 - 0.5) + 0.06 * sin(3.0 * tone), deep);
        vec3 c = 0.5 + 0.5 * cos(FS_TAU * (vec3(0.02, 0.35, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), t);
    }

    float high = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    // Rings in the verse; through the build they close to horns; at the drop they come apart as spindles.
    gKind = mix(mix(0.75 + 0.30 * sin(0.21 * gT), 0.03, held * (1.0 - exp(-0.32 * climb))), -0.85, over) - 0.5 * clamp(uFormula, 0.0, 1.0) * (1.0 - over);
    gRoot = sqrt(max(abs(gKind), 1e-3));
    float a1 = 0.13 * gT + 0.8 * SND_SECTION_GLIDE + 0.15 * climb, a2 = (0.35 + 0.5 * neonForm()) * sin(0.11 * gT + 0.7) + 0.35 * neonChaos();
    a1 = mix(a1, 0.35 * sin(0.5 * swing), over); a2 = mix(a2, 0.30 * sin(0.37 * swing + 1.0), over);
    float c1 = cos(a1), s1 = sin(a1), c2 = cos(a2), s2 = sin(a2);
    // Space turned about a circle, as a ball is turned about a line: that is what carries one cyclide into another.
    gTurn = mat4(c1, 0.0, 0.0, s1,  0.0, 1.0, 0.0, 0.0,  0.0, 0.0, 1.0, 0.0,  -s1, 0.0, 0.0, c1)
          * mat4(1.0, 0.0, 0.0, 0.0,  0.0, 1.0, 0.0, 0.0,  0.0, 0.0, c2, s2,  0.0, 0.0, -s2, c2);
    gStep = 1.15;
    gMany = 16.0 - 2.0 * floor(clamp(uFrontLayer, 0.0, 1.0) * 3.0 + 0.5);
    gCover = 0.50 + 0.45 * k4;
    gThick = (0.14 + 0.20 * k4) * (1.0 + 0.15 * (mids - 0.35) * pulse);
    gRelief = 0.3 + 1.4 * k1;
    gDeep = 1.2 + 2.8 * k1 + clamp(uFractal, 0.0, 1.0);
    gFlow = gT;
    gWind = 0.2 + 2.2 * k2 + 0.8 * neonFlow();
    gLift = 0.28 * snare * pulse;
    gSpin = 0.10 * gT;
    gRing = mix(-2.0, 3.5, 1.0 - sqrt(kick));
    gRingOn = pulse * smoothstep(0.02, 0.30, kick) * smoothstep(1.0, 0.75, kick);
    gShade = 0.55 + 0.45 * clamp(uShadow, 0.0, 1.0);

    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float bow = 0.5 - 0.5 * cos(1.0 * swing - 2.6);
    float yaw = 0.12 * gT + 0.6 * SND_SECTION_GLIDE, el = mix(0.55, -0.25, bow);
    float dist = mix(2.7, 1.9, bow);
    dist = mix(dist, 1.55, tight); el = mix(el, 0.35, tight);
    dist *= mix(1.25, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.2 * uCamDolly) * exp2(1.1 * (0.5 - k5));
    vec3 ro = dist * vec3(cos(el) * cos(yaw), cos(el) * sin(yaw), sin(el));
    vec3 ta = vec3(0.25 * sin(0.7 * swing), 0.25 * cos(0.6 * swing), 0.0);
    // The drop: in between the spindles, toward the point where they all meet.
    ro = mix(ro, vec3(0.55 * cos(0.6 * swing), 0.55 * sin(0.6 * swing), -0.35), over);
    ta = mix(ta, vec3(0.1 * sin(swing), 0.1 * cos(swing), 0.95), over);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(fw, vec3(0.3 * sin(0.4 * swing), 0.2 + over, 1.0)));
    vec3 up = cross(rt, fw);
    float foc = uCamFocal * mix(0.80, 0.55, over) * exp2(1.5 * over * (k5 - 0.5));
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, foc)));
    gPx = 2.0 / (uResolution.y * max(foc, 0.2));
    gEye = ro; gClear = 0.03;
    gGrow = shellAt(turned(ro).xyz) + 0.5 * gStep;

    float t = 0.05, d = 0.0, tiny = 0.001;
    int look = 0;
    gNear = false;
    bool hit = false;
    vec3 N = vec3(0.0), P = ro, sc = vec3(0.0);
    vec2 pat = vec2(0.0), who = vec2(0.0);
    float shell = 0.0, lobe = 0.0, side = 0.0, core = 0.0, nearest = 9.0, size = 1.0, wave = 0.0, cord = 0.0, ao = 1.0;
    int most = int(clamp(uSteps * 0.8, 30.0, float(FS_STEPS)));
    for (int i = min(int(uSpawn), 0); i < FS_STEPS + 6; i++) {
        if (look == 0) {
            P = ro + rd * t;
            d = map(P);
            nearest = min(nearest, fCoreOff);
            if (d < 0.7 * gPx * t || i >= most) {
                hit = d < 0.02 * t;
                if (!hit) break;
                look = 1; gNear = true; tiny = max(0.7 * gPx * t, 0.0004);
                continue;
            }
            t += min(d, 1.5);
            if (t > 40.0) break;
        } else if (look < 5) {
            int j = look - 1;
            vec3 e = 2.0 * vec3(float(((j + 3) >> 1) & 1), float((j >> 1) & 1), float(j & 1)) - 1.0;
            d = map(P + e * tiny);
            N += e * d;
            if (look == 1) { shell = fShell; lobe = fLobe; side = fSide; core = fCore; size = fScale; wave = fWave; cord = fCord; pat = fPat; sc = fHit; who = fId; }
            if (look == 4) N = normalize(N);
            look++;
        } else {
            gNear = false;
            ao = clamp(map(P + N * 1.2 * size) / (0.5 * size), 0.0, 1.0);
            break;
        }
    }
    float swell = 0.75 + 0.95 * max(tight, over);            // the light within rises with the build
    vec3 fog = ink(0.80);
    // Beyond the last of them the same scales again, laid out from pole to pole on the far side of everything.
    vec3 sky = vec3(0.0);
    {
        vec3 far3 = (gTurn * vec4(rd, 0.0)).xyz;
        far3 += 0.16 * sin(3.0 * far3.yzx + vec3(0.0, 2.0, 4.0) + 0.1 * gT);
        float flat_ = max(length(far3.xy), 0.03);
        vec2 s = vec2(atan(far3.y, far3.x), asinh(far3.z / flat_) + 0.03 * gT) * 26.0 / FS_TAU;
        float wide = gPx * 26.0 / FS_TAU / flat_, amp = 1.0;
        for (int i = 0; i < 3; i++) {
            vec3 e; vec2 who;
            float y = lay(s, wide, e, who), seen = smoothstep(0.45, 0.12, wide) * amp;
            float tint = 0.80 + 0.06 * sin(1.9 * (who.x + who.y) + float(i)) ;
            sky += seen * (ink(tint) * ink(tint) * 1.0 * y * y * (0.4 + 0.6 * e.y) * (i == 0 ? 1.0 : 0.5) + ink(0.06 + 0.10 * float(i) + 0.16 * sin(0.7 * (who.x + who.y))) * smoothstep(0.10 + wide, 0.0, e.x) * e.y * e.y * e.y * (0.26 + 0.35 * hat));
            s *= 3.0; wide *= 3.0; amp *= 0.55;
        }
    }
    sky *= 0.7 + 0.8 * clamp(uBackLayer, 0.0, 1.0);
    vec3 col = fog * 0.05 + sky;
    if (hit) {
        if (dot(N, rd) > 0.0) N = -N;
        float px = gPx * t / size;
        vec3 L = normalize(vec3(cos(0.21 * gT), sin(0.21 * gT), 0.75 + 0.45 * high));
        float key = 0.5 + 0.5 * dot(N, L);
        key *= key;
        float ndv = clamp(dot(N, -rd), 0.0, 1.0), rim = pow(1.0 - ndv, 3.0);
        float sp = pow(max(dot(N, normalize(L - rd)), 0.0), 60.0);
        float note = sndChroma(mod(floor(who.x + 5.0 * who.y + 7.0 * shell), 12.0));
        note *= note * gLive;
        float own = 0.04 + 0.32 * (0.5 + 0.5 * sin(1.7 * shell + 0.10 * pat.y + 1.7 * lobe + 0.05 * gT)) + shadeEscape(0.5 + 0.5 * sin(0.9 * shell));
        float far0 = smoothstep(0.32, 0.09, px);
        float film = own + far0 * (0.16 * (1.0 - ndv) + 0.05 * sin(who.x * 1.9 + who.y * 1.1));
        vec3 face = ink(film);
        float shade = mix(0.55, 0.34 + 0.66 * sc.y * sc.y, far0);
        col = face * face * (0.05 + 0.42 * key) * shade * mix(1.0, ao, gShade);
        // Fluorescent: every edge gives back more than it takes.
        float w0 = 0.055 + 1.2 * px;
        float line_ = smoothstep(w0, 0.0, sc.x) * smoothstep(0.1, 0.5, sc.y) / (1.0 + 5.0 * px);
        vec2 q3 = fract(3.0 * vec2(pat.x + pat.y, pat.y - pat.x));
        float line3 = smoothstep(0.08 + 3.6 * px, 0.0, min(1.0 - q3.x, 1.0 - q3.y)) * smoothstep(0.4, 0.1, 3.0 * px) * k1;
        vec2 q9 = fract(9.0 * vec2(pat.x + pat.y, pat.y - pat.x));
        float line9 = smoothstep(0.10 + 11.0 * px, 0.0, min(1.0 - q9.x, 1.0 - q9.y)) * smoothstep(0.4, 0.1, 9.0 * px) * k1;
        float lit = 0.6 + 0.5 * hat + 1.3 * wave;
        col += (ink(own + 0.18) * line_ * 0.35 + ink(own + 0.26) * line3 * 0.55 + ink(own + 0.05) * line9 * 0.22) * lit * far0 * mix(1.0, ao, 0.5);
        col += face * (1.2 * note + 0.8 * wave) * sc.y * far0;
        col += sp * (0.35 + 0.3 * hat) * mix(ink(own + 0.2), vec3(1.0), 0.4) * far0 + rim * 0.25 * ink(own + 0.3) * far0;
        col = mix(col, ink(own + 0.16) * (0.10 + 0.5 * key + 0.3 * ndv * ndv + 0.4 * bass + 1.0 * wave) * (0.45 + 0.55 * smoothstep(0.2, 0.6, abs(fract(3.0 * pat.x) - 0.5) * 2.0)), cord);
        // Lit from inside: what faces the core takes its light, it shines through the thin tips, and leaks out between the scales.
        vec3 gold = neonPal(vec3(1.0, 0.40, 0.04), tone);
        vec3 ember = mix(ink(own + 0.26), gold, 0.35 + 0.25 * sin(0.9 * shell + lobe));
        float within = smoothstep(0.7, -0.9, side) * (0.4 + 0.6 * ndv);
        // Each scale is a pane with a lamp behind it: bright in the middle, dark to the leading, and the leading itself catches gold.
        float leak = exp(-14.0 * max(min(sc.x, 1.2 * sc.y), 0.0)) * far0, halo = exp(-4.5 * max(min(sc.x, 1.2 * sc.y), 0.0)) * far0;
        float thin = pow(1.0 - ndv, 1.5) * (0.3 + 0.7 * sc.y) * far0;
        float beat = 0.74 + 0.36 * bass + 0.8 * wave;
        float a0 = sc.y + 0.5 * sc.z, b0 = sc.y - 0.5 * sc.z;
        float lamp = 16.0 * a0 * (1.0 - a0) * b0 * (1.0 - b0);
        lamp = mix(0.4, lamp * lamp, far0) * (0.45 + 0.55 * sin(who.x * 2.4 + who.y * 1.7 + 0.35 * gT) * sin(who.x * 2.4 + who.y * 1.7 + 0.35 * gT));
        col *= mix(1.0, 0.60 + 0.40 * lamp, far0);
        col += beat * mix(1.0, ao, 0.4) * (mix(ink(own + 0.10), gold, 0.35 * lamp) * lamp * (0.50 + 0.40 * within) + swell * (ember * ember * (leak * 1.0 + halo * 0.16) + ember * leak * leak * 0.35 + ink(own + 0.16) * ink(own + 0.16) * thin * 0.35));
        float strand = 0.5 + 0.5 * sin(3.0 * pat.x + 14.0 * pat.y), fibre = 0.5 + 0.5 * sin(12.0 * pat.x - 70.0 * pat.y + 2.0 * gT);
        // Where the scales are too small to tell apart they are one soft glow, bright toward the core.
        float blur = smoothstep(0.16, 0.60, px);
        vec3 veil = mix(ink(own + 0.06), gold, 0.25) * beat * (0.14 + 0.22 * within * swell) * (0.6 + 0.4 * ndv);
        col = mix(col, veil, 0.92 * blur);
        // The rope is nothing but light: white hot along its strands, never dark.
        vec3 rope = gold * gold * (0.50 + 0.60 * strand) + mix(gold, vec3(1.0, 0.88, 0.62), 0.5) * (0.30 + 0.95 * strand * strand * (0.5 + 0.5 * fibre)) * ndv * (0.7 + 0.5 * bass);
        col = mix(col, rope, core);
        float far_ = 1.0 - exp(-0.030 * t * t);
        col = mix(col, fog * 0.14 + sky * 0.8 + col * 0.12, far_);
    }
    // And round the rope the air glows.
    vec3 air = neonPal(vec3(1.0, 0.40, 0.04), tone);
    col += air * air * (0.50 * exp(-16.0 * max(nearest - 0.03, 0.0)) + 0.10 * exp(-5.0 * nearest)) * (0.6 + 0.6 * bass) * (1.0 - core);
    col *= neonGlow();
    fragColor = vec4(neonFinish(col, 1.2), 1.0);
}
