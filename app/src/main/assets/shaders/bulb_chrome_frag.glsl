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
//#include lib_bulb

// Bulb Chrome: liquid metal that is now a cluster of drops, now a square crystal, now an open frame.
//
// Fractal family: a Mandelbulb crossed with a Mandelbox. One round of the recursion raises the point to the fourth power
// (a bulb), the next folds it back at the walls of a box and turns it inside out in a ball (a box). The first round
// decides the great form, and it glides from the one to the other: round florets, then a square crystal, then three
// square shafts drive through the crystal and through each of its blocks until only the frame stands, and that melts
// back to florets. It stands in a pool, among far pillars. The pool's bed and the sky are one relief of plates within
// plates, square and round, folded by the same box step in the plane; far off both go into one haze. The metal mirrors
// only the great plates, a few broad bands and twelve lamps on the horizon, so that it stays calm. Past half way out space is turned inside out, so there hangs a second body round the first, seen from
// within: where the core is round the shell is square. In the verse it is too far off to see. In the drop it closes round
// us, the pool falls away, and we fly between the two while they trade places.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the metal lies thicker and runs together, or thins until the drops part
//   kick       a swelling runs out over the metal and on through the pool, a round ring or a square one
//   snare      the box folds further in, on the metal and all over the relief, and swings back
//   mids       the storeys wind; the sky sways
//   hats       the lamps burn harder in the metal
//   notes      each of the twelve lamps is a note, and burns as tall and bright as it sounds
//   pitch      lifts all the lamps
//   build      on along the way from form to form with every bar, turning, another key of colour each time
//   drop       the shell closes in, box for bulb
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Pour       how far bass, kick, snare and hats push the metal
//   TEXTURE  Chasing    thick smooth quicksilver .. thin metal, drops upon drops
//   FLOW     Swirl      wound left .. straight .. wound right
//   TONE     Alloy      turns the hues; silver .. coloured metal
//   BUILD    Form       turns the round of forms: florets .. crystal .. frame
//   SPACE    Closeness  a sculpture in a wide pool .. nose to the metal
//
// Complexity (Morph) goes on along the round of forms, Warp and Turbulence dent the metal, Twist winds it, Fractal
// adds half a round, Spawn sets loose drops over the pool, Front layer swells the core, Back layer draws the sky larger.
//
// Written from scratch; no code was taken from any published shader.

#define BM_TAU 6.2831853
#define BM_LEVELS 4
#define BM_INKS 12

float gA[BM_LEVELS];      // the core's rounds: 0 a bulb step .. 1 a box fold
float gB[BM_LEVELS];      // the shell's: the other way about
mat2 gTurn;
mat2 gTurnB;
mat2 gTurnR;              // the relief's
mat3 gPose;
float gCount;
float gScaleA;
float gScaleB;
float gFoldAt;            // where the box folds
float gSkin;              // how thick the metal lies
float gShell;             // the shell's radius
float gPool;              // the pool's height
float gRing;
float gRingK;
float gSquare;            // the pool's rings: 0 round .. 1 square
float gT;
float gWarp;
float gSharp;
float gHigh;
float gHigh2;             // the relief's fold
float gDeep;              // how many plates within plates the relief shows
float gSway;
float gIn;                // how far inside the shell we are
float gNear;
vec3 gInk[BM_INKS];
vec3 gEye;
float gClear;
float gMultA;             // the box step's scale, core and shell
float gMultB;
float gClip;              // how far out the core's body can reach
float gClipB;
float gFrame;             // how wide the square shafts are that open the crystal to a frame
float gPix;               // a pixel's width where we are
float gE;                 // the orbit's least distance from the middle
float gPart;              // 0 core, 1 shell, 2 pool

mat2 bmRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 bmSq(vec2 a) { return vec2(a.x * a.x - a.y * a.y, 2.0 * a.x * a.y); }

vec3 bmInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float map(vec3 p) {
    float r0 = length(p);
    // Past the middle of the way out space is turned inside out: the shell is a body like the core, seen from within.
    float half_ = 0.55 * gShell;
    bool out_ = r0 > half_;
    float s;
    vec3 q;
    if (out_) { s = r0 * r0 / gShell; q = p / s * gScaleB; s /= gScaleB; q.xz = gTurnB * q.xz; }
    else { s = 1.0 / gScaleA; q = gPose * p * gScaleA; }
    q += gWarp * sin(q.yzx * 2.3 + vec3(0.0, 1.7, 3.1) + 0.8 * gT);
    float d;
    float far = length(q) - (out_ ? gClipB : gClip);
    gE = 1.0;
    gPart = out_ ? 1.0 : 0.0;
    if (far > 0.5) d = far;
    else {
        vec3 z = q;
        float hole = -9.0;
        float dr = 1.0;
        float r = length(z);
        float e = 9.0;
        for (int i = 0; i < BM_LEVELS; i++) {
            float on = clamp(gCount - (out_ ? 0.9 : 0.0) - float(i), 0.0, 1.0);
            r = length(z);
            if (on <= 0.0 || r > 40.0) break;
            float w = out_ ? gB[i] : gA[i];
            if (i < 2 && !out_ && gFrame > 0.0) {
                // Three square shafts through the crystal, and through each of its blocks again.
                vec3 h = i == 0 ? abs(z) / gClip : abs(z) / 3.4;
                float e2 = min(min(max(h.x, h.y), max(h.y, h.z)), max(h.z, h.x));
                hole = max(hole, ((i == 0 ? 0.36 : 0.22) * gFrame - e2) * (i == 0 ? gClip : 3.4) / dr);
            }
            vec3 b = z;
            float db = 0.0;
            if (w < 1.0) {
                float l = max(r, 1e-4);
                float f = max(length(z.xz), 1e-5);
                vec2 up = bmSq(bmSq(vec2(z.y, f) / l));
                vec2 ro = bmSq(bmSq(z.xz / f));
                float k = l / 1.2;
                float k3 = k * k * k;
                b = k3 * l * vec3(up.y * ro.x, up.x, up.y * ro.y) + q;
                db = 4.0 * k3 * dr + 1.0;
            }
            vec3 a = z;
            float da = dr;
            if (w > 0.0) {
                a = clamp(z, -gFoldAt, gFoldAt) * 2.0 - z;
                float f = clamp(1.0 / max(dot(a, a), 1e-4), 1.0, 4.0);
                float by = out_ ? gMultB : gMultA;
                a = a * f * -by + q;
                da = dr * f * by + 1.0;
            }
            vec3 n = mix(b, a, w);
            n.xz = gTurn * n.xz;
            z = mix(z, n, on);
            dr = mix(dr, mix(db, da, w), on);
            e = min(e, dot(z, z));
        }
        r = length(z);
        gE = sqrt(e);
        float w = r0 - gRing;
        d = 0.3 * log(max(r, 1.0001)) * r / dr - gSkin * (out_ ? 2.4 : 1.0) * (1.0 + 0.8 * gRingK * exp(-9.0 * w * w));
        d = max(max(d, hole), far - 0.25);
    }
    // Turned inside out, a ball of free space comes out smaller than it went in.
    if (out_) d /= 1.0 + max(d, 0.0) / max(length(q), 0.05);
    d = d * s * 0.9 - 0.8 * gPix;
    d = min(d, abs(r0 - half_) + 0.012 * gShell);
    // Spawn: loose drops, each on a round of its own.
    if (uSpawn > 0.0) {
        float a = floor(atan(p.z, p.x) / BM_TAU * 5.0 + 0.5) / 5.0 * BM_TAU;
        vec3 c = vec3(cos(a), 0.0, sin(a)) * 1.95;
        c.y = 0.6 * sin(1.7 * a + 0.8 * gT);
        float e = (length(p - c) - 0.30 * uSpawn) * 0.8;
        float k = max(0.3 - abs(e - d), 0.0);
        d = min(d, e) - k * k * 0.8;
    }
    // Far out on the pool stand pillars of the same metal, round, square and on the way, with storeys turned on them.
    float l0 = length(p.xz);
    if (l0 > 4.0 && !out_) {
        float a = floor(atan(p.z, p.x) / BM_TAU * 9.0 + 0.5) / 9.0 * BM_TAU;
        float hi = 1.6 + 1.5 * sin(2.6 * a + 1.0) + 0.5 * sin(0.4 * gT + 3.0 * a);
        vec2 c = vec2(cos(a), sin(a));
        c = vec2(dot(p.xz, c) - 8.0, dot(p.xz, vec2(-c.y, c.x)));
        float y = p.y - gPool;
        float u = 0.5 + 0.5 * cos(3.1 * y + 2.0 * a);
        c = bmRot(0.45 * y + a) * c;
        float wide = 0.55 + 0.50 * u * u + 0.07 * cos(12.4 * y) - 0.08 * y;
        float e = max(mix(length(c), max(abs(c.x), abs(c.y)), gSquare) - max(wide, 0.1), y - hi) * 0.55 - gPix;
        if (e < d) { d = e; gE = 0.5 + u; gPart = 3.0; }
    }
    // The pool: its rings are round, or square, or on the way.
    if (p.y < gPool + 0.8) {
        float l2 = length(p.xz);
        float li = max(abs(p.x), abs(p.z));
        float l = mix(l2, li, gSquare);
        float w = l - gRing;
        float h = gRingK * 0.16 * exp(-5.0 * w * w) + (0.012 * sin(5.0 * l - 2.2 * gT) + 0.03 * sin(1.3 * p.x + 0.7 * gT) * sin(1.1 * p.z - 0.6 * gT)) * exp(-0.33 * l);
        // It climbs the metal it touches.
        float e = (p.y - gPool - h) * 0.75;
        float k = max(0.35 - abs(e - d), 0.0);
        if (e < d) gPart = 2.0;
        d = min(d, e) - k * k * 0.7;
    }
    return max(d, gClear - length(p - gEye));
}

/**
 * A relief of plates folded by the box, with round basins where the bulb has its say. `foot` is a pixel's width here:
 * what is finer fades. Out: height, seams, and which plate we are on.
 */
vec3 bmRelief(vec2 q, float foot) {
    // Folded flat into one square first, so the plates run on without end and without a break.
    vec2 z = 1.0 - abs(mod(q, 4.0) - 2.0);
    float dr = 1.0;
    float high = 0.0;
    float seam = 0.0;
    float plate = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 6; i++) {
        float w = 0.010 + foot * dr;
        float on = smoothstep(0.9, 0.25, foot * dr) * clamp(gDeep - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        z = abs(z);
        if (z.y > z.x) z = z.yx;
        z = gTurnR * z * gHigh2 - vec2(1.0, 0.42);
        z = clamp(z, -gFoldAt, gFoldAt) * 2.0 - z;
        dr *= gHigh2;
        float e = mix(length(z) - 0.66, max(abs(z.x), abs(z.y)) - 0.60, i % 2 == 0 ? gSquare : 1.0 - gSquare);
        float a = smoothstep(w, -w, e);
        high += on * amp * a;
        plate += on * a * (i % 2 == 0 ? 0.17 : 0.11);
        float lw = 0.045 + foot * dr;
        seam = max(seam, on * smoothstep(lw, 0.25 * lw, abs(e)) * min(0.06 / lw, 1.0) * (1.0 - 0.1 * float(i)));
        amp *= 0.62;
    }
    return vec3(high, seam, plate);
}

/** The relief with light raked over it: colour, and in `tilt` its slope. */
vec3 bmPlates(vec2 q, float foot, float tone, out vec2 tilt, out float seam) {
    vec3 m = vec3(0.0);
    tilt = vec2(0.0);
    float e = max(0.012, foot);
    for (int i = 0; i < 3; i++) {
        vec3 v = bmRelief(q + e * vec2(float(i == 1), float(i == 2)), foot);
        if (i == 0) m = v;
        else if (i == 1) tilt.x = v.x - m.x;
        else tilt.y = v.x - m.x;
    }
    tilt = clamp(tilt / e * 0.10, -1.0, 1.0);
    seam = m.y;
    float rake = clamp(0.45 + dot(tilt, vec2(0.9, 0.6)), 0.0, 1.6);
    return bmInk(tone + 0.42 * m.z) * rake * (0.55 + 0.75 * m.x) + bmInk(tone + 0.50) * m.y * 1.1;
}

vec3 bmHaze() { return bmInk(0.47) * 0.62 + bmInk(0.92) * 0.10; }

/** What the metal mirrors: a sky of folded plates, and before it on the horizon twelve lamps, one for each note. */
vec3 bmSky(vec3 d, float foot) {
    vec2 q = growBackdrop2(d.xz / (1.15 + abs(d.y)) * 2.1 * (1.0 - 0.4 * uBackLayer), 0.3);
    q *= 1.35;
    q += 0.08 * gSway * sin(q.yx * 2.0 + vec2(0.0, 2.0) + 0.5 * gT);
    vec2 tilt;
    float seam;
    vec3 rel = bmPlates(q, foot * 2.8, 0.44 - 0.10 * d.y - 0.36 * smoothstep(0.05, -0.55, d.y), tilt, seam);
    float v = d.y + 0.1 * tilt.x;
    vec3 col = rel * (0.70 + 1.1 * smoothstep(-0.15, 0.8, v) + (0.7 + 0.8 * gIn) * smoothstep(-0.05, -0.6, v));
    // Under the horizon two or three broad bands, dark and bright, with a crisp line between them.
    float low = smoothstep(-0.02, -0.30, d.y);
    float band = 0.5 + 0.5 * sin(7.0 * d.y + 1.4 * sin(2.0 * d.x + 0.3 * gT) + 1.6 * d.z);
    float lw = 0.03 + 3.0 * foot;
    col *= mix(1.0, 0.16 + 1.05 * band * band, low);
    col += bmInk(0.92) * low * 0.5 * smoothstep(lw, 0.2 * lw, abs(band - 0.42)) * 0.03 / lw;
    // Along the horizon all of it goes into the haze that the pool goes into too.
    col = mix(col, bmHaze(), exp(-max(abs(d.y) - 0.02, 0.0) * 10.0) * (1.0 - gIn));
    // The lamps, tall panels in the notes' order.
    float a = (atan(d.z, d.x) / BM_TAU + 0.5) * 12.0 + 0.15 * gT;
    float id = floor(a);
    float note = sndChroma(mod(id * 7.0, 12.0));
    note *= note;
    float x = abs(fract(a) - 0.5);
    float soft = 0.012 + 2.0 * foot;
    float tall = 0.16 + 0.45 * note + 0.25 * gHigh;
    float lamp = smoothstep(0.09 + soft, 0.09 - soft, x) * smoothstep(tall + soft, tall - soft, d.y) * smoothstep(0.02 - soft, 0.05 + soft, d.y);
    col += mix(bmInk(0.92), vec3(1.0, 0.96, 0.9), 0.5) * lamp * (0.25 + 1.8 * note + 0.8 * gSharp);
    col += vec3(1.0, 0.97, 0.92) * smoothstep(0.88 - soft, 0.92 + soft, d.y) * 1.2;
    return col;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float here = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * here;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * here;
    float hat = clamp(max(SND_HAT_ENV, 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * here;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float sec = SND_SECTION_GLIDE;
    gT = 0.6 * uSoundTimeSped.x + 0.4 * uSoundTimeSped.y;
    gHigh = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));

    float hue = BM_TAU * (0.8 * (k3 - 0.5) + 0.23 * sec + 0.030 * gT + 0.09 * climb + 0.10 * drop + 0.30);
    vec3 axis = vec3(0.57735);
    for (int i = 0; i < BM_INKS; i++) {
        float x = float(i) / float(BM_INKS);
        vec3 c = 0.5 + 0.5 * cos(BM_TAU * (vec3(0.0, 0.20, 0.42) + x));
        c = c * cos(hue) + cross(axis, c) * sin(hue) + axis * dot(axis, c) * (1.0 - cos(hue));
        c = max(mix(vec3(dot(c, vec3(0.33))), c, 1.4), 0.0);
        gInk[i] = mix(c, pal(x + 0.1 * sec), mix(0.12, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // Round florets, then a square crystal, then the crystal opened to a frame, then molten back to florets.
    float form = 0.36 * gT - 4.0 + 1.2 * sec + 0.2 * climb + 4.0 * uMorph + 3.0 * (k4 - 0.5);
    float trade = smoothstep(-0.25, 0.25, sin(form) + 0.3);
    gFrame = smoothstep(0.15, 0.95, sin(form - 0.55)) * trade;
    for (int i = 0; i < BM_LEVELS; i++) {
        gA[i] = i == 0 ? trade : (i == 2 ? mix(0.5 + 0.5 * sin(0.23 * gT + 1.3 * sec + 1.6), 1.0, trade) : 1.0);
        gB[i] = i == 0 ? 1.0 - trade : 1.0;
    }
    gCount = 1.45 + 1.4 * min(2.0 * k1, 1.0) + 0.9 * max(2.0 * k1 - 1.0, 0.0) + 0.5 * clamp(uFractal, 0.0, 1.0) - 0.45 * trade;
    gScaleA = mix(1.05, 1.62, trade) * (1.0 - 0.1 * uFrontLayer);
    gScaleB = mix(2.10, 1.15, trade);
    gMultA = mix(1.5, 2.0, trade);
    gMultB = mix(2.0, 1.5, trade);
    gClip = mix(2.4, 3.6, trade);
    gClipB = mix(3.6, 2.4, trade);
    gHigh2 = 1.90 + 0.16 * sin(0.19 * gT + sec);
    gPix = 0.0;
    gFoldAt = 1.0 + 0.22 * snare * 2.0 * k0;
    gSkin = (0.045 + 0.045 * trade + 0.13 * (bass - 0.4) * k0) * mix(1.5, 0.5, k1);
    gTurn = bmRot(2.2 * (k2 - 0.5) + 0.30 + 0.16 * sin(0.4 * gT) + 0.10 * mids + 0.3 * uTwist);
    gTurnB = bmRot(0.11 * gT);
    gTurnR = bmRot(0.35 * sin(0.21 * gT + sec) + 0.12 * snare * k0);
    gWarp = 0.03 + 0.12 * clamp(uWarp, 0.0, 1.0) + 0.08 * clamp(uTurbulence, 0.0, 1.5);
    gShell = 4.6 * pow(14.0, 1.0 - smoothstep(0.0, 1.0, drop));
    gIn = drop;
    gSway = 0.3 + 1.6 * k2 + 0.3 * mids;
    gPool = mix(-1.15, -3.4, drop);
    gSquare = 0.5 + 0.5 * sin(0.5 * gT + 1.57 * climb);
    gRing = 0.4 + 6.0 * (1.0 - kick);
    gRingK = 2.0 * k0 * smoothstep(0.0, 0.25, kick);
    gSharp = hat * k0 * 2.0;

    float way = 0.40 * gT + 1.3 * sec + 0.15 * climb;
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float dist = mix(5.4, 2.6, k5) * mix(1.35, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.30 * sin(0.85 * gT - 2.6)) * (1.0 - 0.2 * uCamDolly);
    dist = mix(dist, 2.35, drop);
    vec3 ro = dist * normalize(vec3(sin(way), 0.38 + 0.36 * sin(0.62 * gT + 2.0), cos(way)));
    // The metal leans toward the eye and turns about its own axis, so we always look on it from above a corner.
    float lean = 0.64 + 0.26 * sin(0.47 * gT) - asin(clamp(ro.y / dist, -1.0, 1.0));
    vec3 ex = vec3(cos(way), 0.0, -sin(way));
    vec3 ez = vec3(sin(way), 0.0, cos(way));
    vec3 ey = vec3(0.0, cos(lean), 0.0) + ez * sin(lean);
    ez = ez * cos(lean) - vec3(0.0, sin(lean), 0.0);
    float roll = 0.24 * gT - 0.4 * climb + 0.8 * drop;
    gPose = transpose(mat3(ex * cos(roll) + ez * sin(roll), ey, ez * cos(roll) - ex * sin(roll)));
    vec3 ta = vec3(0.7 * cos(way), 0.0, -0.7 * sin(way)) * (1.0 * sin(0.53 * gT + 0.6) * (1.0 - drop) + 1.0 * drop);
    gEye = ro;
    gClear = 0.35;
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.15 * sin(0.23 * gT), 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(1.0, 0.7, drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);

    vec3 o = ro;
    vec3 d = rd;
    float t = 0.0;
    float run = 0.0;
    int tap = -1;
    int bounce = 0;
    int used = 0;
    vec3 n = vec3(0.0);
    vec3 at = vec3(0.0);
    vec3 thr = vec3(1.0);
    vec3 col = vec3(0.0);
    float part = 0.0;
    float orbit = 1.0;
    float wide = 0.02;
    float rough = 0.0;
    vec3 glow = vec3(0.0);
    float river = 1.0;
    float dim = 1.0;
    int most = int(clamp(uSteps, 32.0, 128.0));
    for (int i = 0; i < 220; i++) {
        vec3 p;
        vec3 side = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float eps = px * (run + t) + 2e-4;
        if (tap >= 0) { p = at + side * wide; gPix = 0.0; }
        else {
            if (used >= most || t > 19.0) break;
            p = o + d * t;
            gPix = px * (run + t);
        }
        float e = map(p);
        if (tap >= 0) {
            n += side * e;
            if (++tap < 4) continue;
            tap = -1;
            // Where the four samples disagree the metal bends faster than we can see: mirror softly there.
            float even = clamp(length(n) / (1.3333 * wide), 0.0, 1.0);
            rough = 0.008 + (part > 0.5 && part < 1.5 ? 0.45 : 0.30) * (1.0 - even) + 1.5 * px * (run + t);
            n = unitOr(n, -rd);
            if (part < 1.5) n = normalize(mix(normalize(at) * (part > 0.5 ? -1.0 : 1.0), n, part > 0.5 ? smoothstep(0.2, 0.9, even) : smoothstep(0.0, 0.35, even)));
            float c = clamp(-dot(n, d), 0.0, 1.0);
            float fr = pow(1.0 - c, 4.0);
            float ao = exp(-0.012 * float(used));
            if (part > 1.5 && part < 2.5) {
                // The pool runs in rivers between plates.
                vec2 tilt;
                float seam;
                float out_ = run + t;
                float foot = 0.55 * px * out_ / max(c, 0.08) * (1.0 + 0.10 * out_ * out_);
                gDeep = 2.0 + 2.5 * k1;
                vec3 rel = bmPlates(at.xz * 0.55 + 0.03 * gT, foot, 0.44, tilt, seam);
                n = normalize(n - vec3(tilt.x, 0.0, tilt.y) * 0.10);
                float w = length(at.xz) - gRing;
                river = 0.35 + 0.9 * seam;
                glow = rel * 0.58 + bmInk(0.92) * seam * (0.5 + 2.0 * gRingK * exp(-3.0 * w * w));
                float haze = (1.0 - exp(-0.006 * out_ * out_)) * (1.0 - drop);
                col += thr * mix(glow, bmHaze(), haze);
                dim = 1.0 - haze;
                rough = max(rough, 0.01);
            }
            // Silver, with the heat colours of a thin film on it.
            vec3 metal = part > 1.5 && part < 2.5 ? mix(vec3(0.62), bmInk(0.55), 0.35) * river : mix(vec3(1.0, 1.0, 1.02), bmInk(0.16 + 0.10 * orbit + 0.08 * c + shadeEscape(orbit)) * 1.3, 0.12 + 0.35 * k3);
            thr *= mix(metal, vec3(1.0), fr) * mix(ao, 1.0, 0.35) * dim;
            dim = 1.0;
            // Only the pool sends the eye on to look for the metal; the metal itself mirrors the sky.
            if (++bounce > 1 || part < 1.5 || part > 2.5) { d = reflect(d, n); if (part > 1.5) d.y = abs(d.y); break; }
            run += t;
            o = at + n * (0.02 + 3.0 * px * run);
            d = reflect(d, n);
            d.y = abs(d.y) + 0.02;
            t = 0.02;
            used = most / 2;
            n = vec3(0.0);
            continue;
        }
        used++;
        float tired = float(used) / float(most);
        if (e < eps * (1.0 + 20.0 * tired * tired * tired)) { at = p; part = gPart; orbit = gE; tap = 0; wide = max(mix(0.110, 0.030, k1) * (part > 0.5 && part < 1.5 ? 2.5 : 1.0), 3.0 * eps); continue; }
        t += e;
    }
    // What gave out over the pool still mirrors the sky.
    bool lost = bounce < 1 && d.y < 0.0;
    gDeep = 2.0 + 2.5 * k1;
    if (lost && drop < 0.9) {
        float far = (gPool - o.y) / min(d.y, -1e-3);
        vec2 tilt;
        float seam;
        vec3 rel = bmPlates((o + d * far).xz * 0.55 + 0.03 * gT, 0.55 * px * far / max(-d.y, 0.08) * (1.0 + 0.10 * far * far), 0.44, tilt, seam);
        float haze = 1.0 - exp(-0.006 * far * far);
        col += mix(rel * 0.58 + bmInk(0.92) * seam * 0.5, bmHaze(), haze) * (1.0 - drop);
        thr *= mix(mix(vec3(0.62), bmInk(0.55), 0.35) * (0.35 + 0.9 * seam) * (1.0 - haze), vec3(1.0), drop);
    }
    if (lost) d.y = -d.y;
    // Metal mirrors the sky in its great plates only; the fine relief is the body's own.
    if (bounce > 0 || lost) gDeep = 1.0 + 0.5 * k1;
    if (bounce < 1) rough = lost ? 0.01 : mix(px, 0.15, drop);
    col += thr * bmSky(d, rough);
    col *= 1.0 - 0.16 * smoothstep(0.7, 2.0, length(uv));
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.15), 0.0);
    col = 1.0 - exp(-col * (1.45 + 0.4 * col));
    fragColor = vec4(grade(col), 1.0);
}
