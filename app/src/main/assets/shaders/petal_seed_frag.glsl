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

// Petal Seed: a hill of cogged wheels and seed heads where every seed is five seeds, turning like a counter; on the drop
// the hill falls in and is a well, and we look down it.
//
// Fractal family: the 5-adic numbers. Written in fives, a number is a row of digits, and each digit says into which of five
// seeds to go next: so a whole number is a place in the head, two numbers are near if they agree in many digits, and adding
// one turns the wheels as in an odometer, the small ones often, the great ones seldom. The numbers with places after the
// point as well are the hill: wreath round wreath, each the next one's likeness, without a first or a last. Five times a
// number is one wreath farther out, which is how it flows for ever (map()).
//
// ---- audio ------------------------------------------------------------------
//
//   beat         counts: the smallest heads turn a fifth, every fifth beat the next ones too, every twenty-fifth the great
//   bar          a push outward, wreath into wreath
//   bass         the heads swell and lean out
//   kick         a swell runs out from the middle over all the wreaths, lifts them and lights them
//   snare        each five spring apart and fall together again
//   mids         wind the wreaths against each other
//   notes        each seed has a digit and a note, and glows with it
//   hats         glints on the seeds' points
//   pitch        how high the light stands
//   build        a stage a bar: the hill grows steep, the heads arch over to balls seen from above, a tall cone, a long view down
//   drop         the cone turns inside out: a well of wheels under us, in other colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Spring      how far kick, bass and snare throw the seeds
//   TEXTURE  Counting    whole buds to seeds of seeds of seeds
//   FLOW     Winding     wreaths in rows to wreaths wound in spirals
//   TONE     Lacquer     through the hues, and from matt seeds to seeds lit from within
//   BUILD    Dishes      bare seeds to large heads in deep dishes with beaded rims
//   SPACE    Slope       a flat field to a steep hill, and a shallow bowl to a deep well
//
// Speed runs the clocks. Morph arches the heads, Warp and Turbulence stir the sky, Formula stretches buds to long seeds.
// Spawn swells the pin in every middle, Fractal one more digit, Front layer the heads' size, Back layer the sky.
//
// Written from scratch; no code was taken from any published shader.

#define SD_TAU 6.2831853
#define SD_INKS 12
#define SD_STEPS 84
#define SD_DIGITS 4

vec3 gInk[SD_INKS];
float gSlope;      // of the hill: above 0 a hill, below 0 a well
vec2 gLeanTo;      // cosine and sine of it
vec2 gStand;       // and of how far the heads lean with it
float gFlow;       // how many wreaths have gone by
float gShell;      // log of one wreath against the next
vec4 gTurn;        // the wheels
float gArch;       // how far the heads lean out
vec2 gArchTo;
float gRing;
float gRho;
float gLift;
float gCup;
float gDeep;
float gLong;
float gDigits;
float gHead;
float gWind;
float gBud;
float gTiny;       // how far the wreath is too small to see
float gPx;
float gWaveAt, gWaveOn;

// What map() last found.
float gKind;       // 0 the ground, 1 a seed, 2 gold beads, 3 a dish
vec4 gOn;          // seed: height on it, round it, -, is it a pin; else: from the middle, round it
float gId;
float gLevel;
float gWire;       // near the rim of a ball of numbers
float gOwn;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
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

float map(vec3 p, float away) {
    float r = length(p.xz) + 1e-5;
    // Which wreath, and how large it is.
    float u = log(r / gRing) / gShell + gFlow;
    float j = floor(u + 0.5);
    float scale = exp(gShell * (j - gFlow));
    float wave = gWaveOn * exp(-2.5 * (r - gWaveAt) * (r - gWaveAt));
    float bound = (p.y + gSlope * r) * gLeanTo.x;
    float tall = r * (0.78 * gHead + 0.35 * abs(gSlope)) + 0.12 * wave;
    gKind = 0.0; gLevel = 0.0; gWire = 1e3; gOn = vec4(0.0); gId = 0.0; gOwn = j;
    // Far above the ground there is nothing to look for.
    if (bound > 1.15 * tall) return bound - tall;
    gTiny = smoothstep(26.0, 12.0, scale / (gPx * away));
    vec3 q = p / scale;
    float rr = r / scale, way = mod(j, 2.0) < 0.5 ? 1.0 : -1.0;
    float th = atan(q.z, q.x) + SD_TAU * 0.1 * j + gWind * j + gTurn.w * way;
    float fine = gPx * away / scale;

    // Each wreath stands on a wheel, a step above or below the next; the wheels are cogged.
    float edge = 0.5 * gShell;
    float in_ = gRing * exp(edge), out_ = gRing * exp(-edge);
    float top = -gSlope * gRing;
    float step_ = q.y - top;
    float cog = 0.012 * smoothstep(0.012, 0.004, fine) * smoothstep(-0.6, 0.6, cos(60.0 * th));
    float high = gSlope > 0.0 ? top * exp(gShell) : top * exp(-gShell);
    float side = gSlope > 0.0 ? rr - in_ - 0.034 - cog : out_ - rr - 0.034 - cog;
    float wall = max(side, q.y - high);
    float best = min(step_, wall);
    gOn.x = side < 0.035 ? 1.0 : 0.0;
    gOn.y = rr;
    gOn.z = th;
    // A gold string of beads on the edge of the higher wheel.
    float bead = length(vec2(side - 0.002, q.y - high)) - 0.020 - 0.008 * smoothstep(0.012, 0.004, fine) * cos(60.0 * th);
    if (bead < best) { best = bead; gKind = 2.0; gOn = vec4(1.0, 0.0, 0.0, 0.0); }
    // And a row of studs along either edge.
    float part = SD_TAU / 30.0;
    float c = th - part * floor(th / part + 0.5);
    float row = rr < gRing ? in_ + 0.105 : out_ - 0.085;
    float stud = length(vec3(rr * cos(c) - row, (q.y - top) * 0.8, rr * sin(c))) - 0.030;
    if (stud < best) { best = stud; gKind = 1.0; gOn = vec4(0.8, 0.0, 0.0, 0.0); gId = mod(floor(th / part + 0.5) + 300.0, 5.0); }
    best *= scale;

    // The fifth of the wreath, and the head that stands there.
    // Between every two of the five stands a small one.
    float sec = SD_TAU / 5.0;
    float n = floor(th / sec + 0.5);
    float b = th - n * sec;
    float small = abs(b) > 0.40 ? 1.0 : 0.0;
    if (small > 0.5) { n += b > 0.0 ? 0.5 : -0.5; b = th - n * sec; }
    float at_ = gRing + 0.045 * small;
    q = vec3(rr * cos(b) - at_, q.y - top, rr * sin(b));
    q.xy = mat2(gStand.x, gStand.y, -gStand.y, gStand.x) * q.xy;
    q.y -= (0.095 + 0.30 * wave) * (1.0 - 0.45 * small);
    float size = mix(0.205, 0.105, small) * gHead;
    q /= size;
    scale *= size;
    float id = mod(n * (1.0 + small) + 50.0, 5.0);
    float key = id + 5.0 * j;
    for (int k = min(int(uLife), 0); k < SD_DIGITS; k++) {
        float grown = clamp(gDigits - float(k), 0.0, 1.0);
        rr = length(q.xz);
        float len = length(q);
        // Too small to see: a bud.
        float seen = grown * smoothstep(1.1, 0.5, 7.0 * gPx * away / scale);
        // The seed: round below and pointed above. As the next digit comes in it shrinks to the pin of the wheel.
        float w = mix(1.0, 0.36 + 0.16 * gBud, seen);
        vec2 e = vec2(rr, q.y + 0.25) / w;
        float up = clamp((e.y - 0.1) / gLong, 0.0, 1.0);
        float seed_ = (length(vec2(e.x, e.y - gLong * up)) - mix(0.70, 0.05, up * up)) * w * scale * 0.85;
        if (seed_ < best) { best = seed_; gKind = 1.0; gOn = vec4(up, atan(q.z, q.x), 0.0, seen); gId = id; gOwn = key; gLevel = float(k); }
        if (seen <= 0.0 || k == SD_DIGITS - 1) break;
        float a = atan(q.z, q.x) + (k == 0 ? gTurn.z : (k == 1 ? gTurn.y : gTurn.x));
        // The wheel the five stand on: a dish with a beaded rim.
        if (gCup > 0.0) {
            float dish = q.y + 0.42 - (0.04 + 0.40 * gDeep) * rr * rr;
            dish = max(abs(dish) - 0.05, rr - 0.93) * 0.85;
            float beads = 0.03 * smoothstep(0.05, 0.02, gPx * away / scale) * cos(25.0 * a);
            float rim = length(vec2(rr - 0.96, q.y + 0.38 - 0.40 * gDeep)) - 0.02 - (0.03 + 0.06 * gDeep) * gCup - beads * gCup;
            float d = min(dish, rim) * scale + (1.0 - gCup) * 0.15 * scale;
            if (d < best) { best = d; gKind = rim < dish ? 2.0 : 3.0; gOn = vec4(rr, a, 0.0, 0.0); gId = id; gOwn = key; gLevel = float(k); }
        }
        if (len > 2.4) { best = min(best, (len - 1.9) * scale); break; }
        // Into the nearest of the five.
        float m = floor(a / sec + 0.5);
        a -= m * sec;
        id = mod(m + 250.0, 5.0);
        key = key * 5.0 + id;
        q = vec3(rr * cos(a) - gRing, q.y - gLift, rr * sin(a));
        q.xy = mat2(gArchTo.x, gArchTo.y, -gArchTo.y, gArchTo.x) * q.xy;
        q /= gRho;
        scale *= gRho;
    }
    // The next wreath may be nearer than what we saw of this one.
    best *= 0.78;
    // Wreaths of a few pixels, at the very middle, melt into one smooth point.
    best = mix(best, (bound - 0.10 * r) * 0.8, gTiny);
    float walls = min(out_ * exp(gShell * (j - gFlow)) - r, r - in_ * exp(gShell * (j - gFlow)));
    return min(best, max(walls, 0.0) + max(0.045 * r, 3.0 * gPx * away));
}

/** The sky: the same numbers laid flat, ball in ball, stirred. x light on the rims, y how deep, z which. */
vec3 sky(vec2 z, float px) {
    float r = length(z) + 1e-4;
    float u = log(r / gRing) / gShell + 0.5 * gFlow;
    float j = floor(u + 0.5);
    float s = exp(gShell * (j - 0.5 * gFlow));
    float sec = SD_TAU / 5.0;
    float th = atan(z.y, z.x), turns = th;
    th += 0.628 * j;
    float line = 0.0, deep = 0.0, id = j;
    float size = 1.0;
    for (int k = 0; k < 4; k++) {
        float n = floor(th / sec + 0.5);
        th -= n * sec;
        float part = k == 0 ? 0.22 : 0.345;
        z = (length(z) / (k == 0 ? s : 1.0) * vec2(cos(th), sin(th)) - vec2(gRing, 0.0)) / part;
        size *= (k == 0 ? s : 1.0) * part;
        float l = length(z);
        float w = px / size;
        line = max(line, smoothstep(0.05 + 1.5 * w, 0.0, abs(l - 0.98)) * smoothstep(0.5, 0.1, w) * (1.0 - 0.2 * float(k)));
        id = id * 5.0 + n;
        if (l > 1.0) break;
        deep += smoothstep(1.0, 0.94, l) * smoothstep(0.5, 0.1, w);
        th = atan(z.y, z.x) + (k == 0 ? gTurn.y : gTurn.x);
    }
    // And rays that wind between them.
    float ray = abs(fract(turns * 5.0 / SD_TAU * 3.0 + 2.0 * u) - 0.5);
    line = max(line, smoothstep(0.06 + 20.0 * px, 0.0, ray) * 0.55 * smoothstep(1.0, 0.0, deep));
    return vec3(line, deep, id);
}

/** How far a wheel has turned that moves on once in n beats, and then within one beat. */
float wheel(float beat, float n) {
    float x = beat / n;
    float f = clamp((fract(x) - 1.0) * n + 1.0, 0.0, 1.0);
    // A little past, and back.
    float e = smoothstep(0.0, 0.75, f);
    return floor(x) + e + 0.10 * sin(3.14159 * clamp((f - 0.5) * 2.0, 0.0, 1.0)) * e;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float awake = 1.0 - neonQuiet();
    float push = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * awake;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * awake;
    float hat = min(neonSparkle(), 1.0) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = mod(SND_BAR_COUNT, 500.0);
    float walk = bars + smoothstep(0.0, 1.0, phase);
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP;
    vec3 clock = uSoundTimeSped;
    float c0 = held * smoothstep(0.0, 1.2, climb);
    float c1 = held * smoothstep(1.0, 2.2, climb);
    float c2 = held * smoothstep(2.0, 3.2, climb);
    float c3 = held * smoothstep(3.0, 4.4, climb);

    float tone = 0.9 * (k3 - 0.5) + 0.12 * SND_SECTION_GLIDE + 0.016 * walk + 0.66 * drop;
    for (int i = min(int(uLife), 0); i < SD_INKS; i++) {
        float x = float(i) / float(SD_INKS);
        float t = tone + 0.10 - 0.24 * (1.0 - cos(SD_TAU * x));
        vec3 c = 0.5 + 0.5 * cos(SD_TAU * (vec3(0.0, 0.33, 0.67) - t));
        c = neonPal(mix(c, c * c * 1.35, 0.75), t);
        gInk[i] = max(mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, 1.3), 0.0);
    }

    // ---- the hill ----
    float beat = mod(SND_BEAT_COUNT, 1250.0) + clamp(SND_BEAT_PHASE, 0.0, 1.0);
    float fifth = SD_TAU / 5.0;
    gTurn = fifth * vec4(wheel(beat, 1.0), -wheel(beat, 5.0), wheel(beat, 25.0), 0.0);
    gTurn.w = SD_TAU / 60.0 * wheel(beat, 1.0) + 0.06 * clock.y;
    gTurn.z += 0.12 * clock.y;
    gShell = log(0.5);
    gFlow = 0.35 * (bars + mix(phase, smoothstep(0.0, 1.0, phase), 0.75)) + 0.03 * clock.x;
    float steep = 0.35 + 1.3 * (k5 - 0.5);
    gSlope = steep + 0.18 * sin(0.7 * walk) + 0.45 * c0 - 0.55 * c1 + 0.90 * c2 - 0.35 * c3;
    gSlope = mix(gSlope, -0.85 - 1.1 * (k5 - 0.5) + 0.15 * sin(0.7854 * walk), drop);
    gLeanTo = vec2(1.0, gSlope) / sqrt(1.0 + gSlope * gSlope);
    gStand = vec2(cos(0.35 * gSlope), sin(0.35 * gSlope));
    float open_ = push * (bass - 0.45) * awake;
    gArch = 0.55 + 0.25 * sin(0.8 * walk + 1.0) + 0.8 * c1 - 0.6 * c2 + 0.5 * c3 + 0.9 * neonForm() * 0.5 + 0.22 * open_;
    gArch = mix(gArch, 0.75 + 0.35 * sin(0.7854 * walk), drop);
    gArchTo = vec2(cos(gArch), -sin(gArch));
    gRing = 0.62;
    gRho = 0.345 * (1.0 - 0.10 * snare * push);
    gLift = 0.42 - 0.22 * gArch;
    gCup = smoothstep(0.0, 0.45, k4);
    gDeep = k4;
    gLong = 1.25 + 0.9 * clamp(uFormula, 0.0, 1.0) + 0.2 * c3;
    gDigits = clamp(0.6 + 3.8 * k1 + clamp(uFractal, 0.0, 1.0) + 0.02 * min(uSteps - 90.0, 0.0), 0.6, 4.0);
    gHead = (0.86 + 0.28 * k4) * (1.0 + 0.25 * uFrontLayer) * (1.0 + 0.04 * open_);
    gWind = 1.7 * (k2 - 0.5) + 0.15 * sin(0.45 * walk) + 0.10 * (mids - 0.5) * awake + 0.20 * drop;
    gBud = clamp(uSpawn, 0.0, 1.0);
    gWaveAt = mix(4.5, 0.0, sqrt(kick));
    gWaveOn = push * smoothstep(0.0, 0.5, kick) * smoothstep(4.5, 3.0, gWaveAt);

    // ---- the eye ----
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float up = 0.82 + 0.30 * sin(1.7 * walk + 0.2) * (1.0 - 0.6 * held) - 0.20 * c0 + 0.45 * c1 - 0.35 * c2 + 0.40 * c3;
    up = mix(up, 1.30 + 0.12 * sin(0.7854 * walk), drop);
    float dist = 2.15 + 0.65 * sin(2.1 * walk + 1.0) * (1.0 - 0.5 * held) + 0.35 * c0;
    dist = mix(dist, 1.75, drop) * mix(1.25, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.2 * uCamDolly) * uCamFocal / 1.6;
    float az = 0.35 * walk + 0.10 * clock.y;
    vec3 F = -vec3(cos(up) * cos(az), sin(up), cos(up) * sin(az));
    vec3 X = normalize(cross(vec3(0.0, 1.0, 0.0), F));
    mat3 B = mat3(X, cross(F, X), F);
    float roll = drop * 0.5 * sin(0.5 * walk);
    B = B * mat3(cos(roll), sin(roll), 0.0, -sin(roll), cos(roll), 0.0, 0.0, 0.0, 1.0);
    vec3 aim = vec3(0.0, -0.30 * gSlope * (1.0 - drop) - 0.1, 0.0) + 0.22 * vec3(sin(1.3 * walk), 0.0, cos(1.1 * walk));
    vec3 ro = aim - F * dist + B * vec3(0.12 * clamp(uCamPos.xy, -1.5, 1.5), 0.0);
    float rr = length(ro.xz);
    ro.y = max(ro.y, -gSlope * rr + 0.70 * rr * gHead + 0.1);
    vec3 rd = normalize(B * uCamBasis * vec3(uv, uCamFocal));
    float px = 1.3 / (uResolution.y * max(uCamFocal, 0.2));
    gPx = px;
    vec3 key = normalize(vec3(0.0, 0.55 + 0.6 * clamp(SND_PITCH_HEIGHT, 0.0, 1.0), 0.0) + 0.75 * X - 0.25 * F);

    float t = 0.05, end = 12.0, used = 0.0, lost = 0.0;
    bool hit = false;
    vec3 p = ro, n = vec3(0.0);
    float tiny = 0.0, kind = 0.0, id = 0.0, own = 0.0, level = 0.0, wire = 0.0;
    vec4 on = vec4(0.0);
    int tap = 0;
    int most = int(clamp(uSteps * 0.8, 30.0, float(SD_STEPS)));
    for (int i = min(int(uLife), 0); i < SD_STEPS + 5; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        vec3 at = hit ? p + o * (1.4 * px * t + 0.0006) : ro + rd * t;
        float d = map(at, t);
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        if (d < px * t * (0.7 + 0.02 * float(i))) {
            hit = true;
            p = at;
            kind = gKind; tiny = gTiny; id = gId; own = gOwn; level = gLevel; wire = gWire; on = gOn;
            used = float(i);
            continue;
        }
        t += d;
        if (t > end) break;
        if (i >= most) {
            // The steps ran out just off a surface: it is drawn as far as it was reached.
            lost = smoothstep(2.0, 14.0, d / (px * t));
            if (lost >= 1.0) break;
            hit = true;
            p = at;
            kind = gKind; tiny = gTiny; id = gId; own = gOwn; level = gLevel; wire = gWire; on = gOn;
            used = float(i);
        }
    }

    // ---- the sky, and what it lends to everything bright ----
    vec3 way = rd;
    if (hit) { n = normalize(n + 1e-6); way = reflect(rd, n); }
    vec2 z = way.xz / (0.45 + abs(way.y)) * (1.0 - 0.3 * uBackLayer);
    float stir = 0.2 * clock.y + 0.1 * clock.x;
    for (int i = 0; i < 2; i++) z += (0.10 + 0.25 * neonFlow() + 0.2 * neonChaos()) * sin(2.3 * z.yx + vec2(stir, 1.4 - stir) + float(i));
    vec3 far_ = hit ? vec3(0.0, 1.0, 0.0) : sky(z, 2.5 * px);
    float swirl = hit ? 0.5 + 0.5 * sin(2.6 * way.x + 1.3 * way.y - 1.1 * way.z + stir) : 0.5 + 0.5 * sin(2.1 * z.x + 1.6 * sin(1.7 * z.y + stir));
    vec3 a0 = ink(0.52 + 0.05 * far_.y + 0.10 * swirl);
    vec3 flow = a0 * a0 * (0.10 + 0.16 * swirl + 0.05 * far_.y) + ink(0.35 + 0.06 * far_.y) * far_.x * (0.35 + 0.6 * uBackLayer * 0.5);

    vec3 col = flow * (1.0 + 1.2 * swirl);
    if (hit) {
        float r = length(p.xz);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0), fr = pow(1.0 - ndv, 3.0);
        float dif = max(dot(n, key), 0.0), back = max(-dot(n, key), 0.0);
        float hot = pow(max(dot(way, key), 0.0), 36.0);
        float ao = mix(1.0, 0.35, clamp(used / float(SD_STEPS), 0.0, 1.0));
        float lit = 0.25 + 0.75 * dif;
        float note = sndChroma(mod(own * 2.0 + id, 12.0));
        note = note * note * awake * smoothstep(0.02, 0.35, SND_LEVEL);
        float ring = 0.6 * gWaveOn * exp(-10.0 * (r - gWaveAt) * (r - gWaveAt));
        float hue = 0.035 * (id - 2.0) + 0.05 * mod(own, 7.0) * uEscapeColor;
        float glow = 0.25 + 1.5 * k3;
        // A long lamp and a small one, for the lacquer to show.
        float lamp = smoothstep(0.55, 0.75, dot(way, key)) * smoothstep(0.30, 0.22, abs(dot(way, X) - 0.45));
        float gloss = 0.10 + 0.90 * fr;
        if (kind > 2.5) {
            // A dish, lacquered in rings.
            vec3 c = ink(0.36 + hue);
            float rings = 0.5 + 0.5 * cos(on.x * 28.0);
            float rays = 0.5 + 0.5 * cos(on.y * 25.0);
            col = c * c * (0.10 + 0.60 * lit) * (0.45 + 0.55 * rings) + ink(0.12 + hue) * smoothstep(0.75, 1.0, rings * rays) * 0.35 * lit;
        } else if (kind > 1.5) {
            // Gold.
            vec3 c = ink(0.02);
            col = c * (0.06 + 0.50 * dif * dif + 0.55 * hat * hot);
            gloss = 0.45 + 0.55 * fr;
            col += c * 0.35 * note;
        } else if (kind > 0.5) {
            // A seed: striped from its foot to its point, and lit from within; the pins of the wheels are pale.
            float up_ = on.x;
            float stripe = smoothstep(0.35, 0.65, 0.5 + 0.5 * cos(on.y * 5.0));
            vec3 c1_ = mix(ink(0.26 + hue), ink(0.10 + hue), up_);
            vec3 c2_ = ink(0.44 + hue);
            c1_ = mix(c1_, c2_, on.w);
            col = mix(c1_, c2_ * c2_ * 0.5, 0.75 * stripe * (1.0 - up_)) * (0.05 + 0.85 * lit * lit);
            // A pin is a turned knob, inlaid with a star of five.
            float star = smoothstep(-0.12, 0.12, cos(on.y * 5.0) + 1.1 - 2.6 * up_);
            vec3 dark_ = ink(0.10 + hue);
            col = mix(col, mix(ink(0.02) * 0.9, dark_ * dark_ * 0.5, star) * (0.08 + 0.85 * lit), 0.85 * on.w);
            col += c1_ * c1_ * glow * 0.45 * ndv * ndv;
            col += ink(0.02 + hue) * smoothstep(0.75, 1.0, up_) * (0.10 + 1.0 * hat);
            col += c1_ * note * (0.25 + 0.6 * up_);
        } else {
            // The great wheels: engraved, rank on rank.
            vec3 c = ink(0.50 + 0.05 * mod(own, 3.0));
            float fade = smoothstep(0.03, 0.008, px * t / max(r, 0.01));
            // Brushed round and round, as the dial of a watch: light lies on it in rays.
            vec3 along = normalize(vec3(-p.z, 0.0, p.x) + 1e-5);
            float d = dot(along, normalize(key - rd));
            float sheen = pow(max(1.0 - d * d, 0.0), 14.0);
            float groove = 0.5 + 0.5 * cos(on.y * 120.0);
            col = c * c * (0.05 + 0.16 * lit + 0.55 * sheen) * (1.0 - 0.5 * fade * groove);
            // And engraved with roses.
            float petal = 0.155 * abs(cos(on.z * 7.5)), other = 0.155 * abs(sin(on.z * 7.5));
            float off = abs(on.y - 0.62), rose = min(abs(off - petal), abs(off - other));
            // The petals of the rose are enamel.
            vec3 e = ink(0.27 + 0.05 * mod(own, 3.0)), g = ink(0.70);
            float one = smoothstep(-0.006, 0.006, petal - off), two = smoothstep(-0.006, 0.006, other - off);
            col = mix(col, e * e * (0.10 + 0.40 * lit + 0.5 * sheen) * (0.55 + 0.45 * cos(off * 160.0) * fade), one * 0.85);
            col = mix(col, g * g * (0.08 + 0.34 * lit + 0.5 * sheen), one * two * 0.9);
            col += ink(0.10) * smoothstep(0.012, 0.004, rose) * fade * (0.10 + 0.55 * sheen);
            col += ink(0.40) * smoothstep(0.016, 0.004, abs(abs(on.y - 0.62) - 0.155)) * fade * 0.25;
            gloss = 0.03 + 0.35 * fr;
        }
        col = mix(col, ink(0.06) * (0.10 + 0.75 * lit), tiny);
        gloss = mix(gloss, 0.12, tiny);
        ao = mix(1.0, ao, 0.8 + 0.2 * uShadow);
        col *= ao;
        col += (flow * 1.1 + mix(ink(0.05), vec3(1.0), 0.6) * lamp * 0.75) * gloss * ao;
        col += vec3(1.0, 0.96, 0.88) * hot * (0.25 + 0.6 * gloss) * ao;
        col += ink(0.08) * ring * (0.15 + 0.6 * dif + 0.3 * fr);
        float fog = max(1.0 - exp(-0.045 * t * t), lost);
        col = mix(col, flow * 0.8, fog * (1.0 - drop * 0.5));
    }
    col *= mix(1.0, neonGlow(), 0.8);
    fragColor = vec4(neonFinish(col, 1.15), 1.0);
}
