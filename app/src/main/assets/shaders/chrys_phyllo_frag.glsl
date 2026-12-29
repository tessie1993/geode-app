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

// Chrysanthemum Phyllo: a hill of florets that keeps counting its own spirals over again.
//
// Fractal family: Vogel's sunflower. Floret k stands at k times one angle, at a distance that is a power of k; the eye
// joins neighbours into spirals, and which ones are neighbours hangs on that one angle. Here it glides: 8 and 13 arms
// become 13 and 21, or fall straight into 8 bare spokes and curl up the other way, and no floret is ever cut or moved
// by more than a slide. Every floret's crown is such a sunflower again, and every seed on it one more.
//
// The ground is one sheet turned about an axis (relief()): a dome on a plain, a ring of hills, a well. New florets are born at
// the top all the time and travel out and down, to the horizon.
//
// ---- audio ------------------------------------------------------------------
//
//   notes        floret k listens for note k of twelve, so a chord lights whole spirals
//   bass         the dome swells
//   kick         a ridge runs from the top down the hill and out over the plain, and through the sky
//   snare        the dividing angle twitches: all arms whip round, the outer ones farthest
//   mids         glide the dividing angle
//   spectrum     how tall the florets stand, low sounds at the top, high ones far out
//   hats         glints on the seeds
//   build        a stage a bar: 8 spokes, 13, 21, then the florets stretch to quills
//   drop         the hill sinks through itself to a well, all florets open to toothed crowns round a head of seeds, and we go in
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Ridge        how high the kick's ridge runs
//   TEXTURE  Seeds        plain beads to crowns set with seeds set with seeds
//   FLOW     Winding      how far the dividing angle strays from the golden one
//   TONE     Glow         matt clay to florets lit from inside, through other colours
//   BUILD    Quills       flat buttons to beads to tall quills
//   SPACE    Relief       a deep well, a plain, a steep hill
//
// Speed runs the clocks. Complexity (Morph) tilts the florets, Warp and Turbulence roll the land, Intensity the light. Spawn
// opens some florets early, Fractal carries the seeds a generation deeper, Front layer the florets' size, Back layer the sky.
//
// Written from scratch; no code was taken from any published shader. The lattice is reduced as Gauss did it.

#define PH_TAU 6.2831853
#define PH_GOLD 2.39996323
#define PH_STEPS 64
#define PH_INKS 16
#define PH_BINS 14

vec3 gInk[PH_INKS];
// The two shortest steps between florets, for floret numbers 1.65^i: each (difference in number, angle).
vec4 gStep[PH_BINS];
vec4 gSeed[PH_BINS];
float gAngle;      // the dividing angle, on the hill
float gPhase;
float gBorn;       // how many have been born
float gPow;        // distance = gUnit * k^gPow
float gUnit;
float gFat;        // floret radius, half the room it has being 1
vec4 gLand;        // dome height, dome width, ring height, ring radius
float gRoll;
float gWave;
float gHit;
float gTall;
float gCupped;
float gTilt;
float gTide;
float gStir;
float gQuill;
float gOpenSome;
float gThrob;
float gPixel;      // what a pixel covers where we are

// What map() was nearest to.
vec3 gOn;          // where on the floret, its radius being 1, z off the ground
float gK;          // its age
float gId;         // its number
float gSize;
float gWhat;       // 0 a floret, 1 the ground between, 2 the light in a cup

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

/** The shortest two steps of the lattice {(m, m * angle + 2 pi j)} about floret number k, distance going as k^p. */
vec4 reduce(float k, float angle, float p) {
    vec2 A = vec2(1.0, angle), B = vec2(0.0, PH_TAU);
    vec2 m = vec2(p / k, 1.0);
    for (int i = min(int(uLife), 0); i < 12; i++) {
        if (dot(A * m, A * m) > dot(B * m, B * m)) { vec2 t = A; A = B; B = t; }
        float f = floor(dot(A * m, B * m) / dot(A * m, A * m) + 0.5);
        if (f == 0.0) break;
        B -= f * A;
    }
    return vec4(A, B);
}

/** The height of the ground at distance r, and its slope. */
vec2 relief(float r) {
    float a = r / gLand.y;
    float e = exp(-a * a);
    float b = (r - gLand.w) * 1.3;
    float g = exp(-b * b);
    float k = (r - gWave) * 2.2;
    float w = gHit * exp(-k * k);
    return vec2(gLand.x * e + gLand.z * g + w + gRoll * sin(1.7 * r - 0.4 * gTide),
                -2.0 * a / gLand.y * gLand.x * e - 2.6 * b * gLand.z * g - 4.4 * k * w + 1.7 * gRoll * cos(1.7 * r - 0.4 * gTide));
}

float map(vec3 p) {
    float r = max(length(p.xz), 1e-3);
    float ph = atan(p.z, p.x);
    vec2 h = relief(r);
    float lean = 1.0 / sqrt(1.0 + h.y * h.y);
    // Room for one floret here, half of it.
    float k = pow(r / gUnit, 1.0 / gPow);
    float room = 0.5 * r * sqrt(PH_TAU * gPow / max(k, 0.5));
    room = min(room, 0.6 * gUnit + 0.6 * r);
    float ground = (p.y - h.x) * lean;
    gWhat = 1.0;
    gOn = vec3(0.0, 0.0, -1.0);
    gK = k;
    gId = 0.0;
    gSize = room;
    float reach = room * (1.2 + 2.6 * gQuill + 1.2 * gTall);
    if (ground > reach * 1.25) return (ground - reach) * 0.8;
    if (room < gPixel) {
        // Too far off to tell one from the next: a skin.
        gWhat = 0.0;
        gOn = vec3(0.3, 0.2, 0.7);
        gId = floor(k);
        return ground - 0.6 * room;
    }
    float d = ground + 0.10 * room;
    // The place on the ground this point stands over, straight down its normal: the florets stand so.
    float foot = r;
    for (int i = 0; i < 3; i++) {
        foot = max(foot - ((foot - r) + (h.x - p.y) * h.y) / (1.0 + h.y * h.y) * 0.9, 0.02);
        if (i < 2) h = relief(foot);
    }
    k = pow(foot / gUnit, 1.0 / gPow);
    float part = fract(gBorn);
    int bin = int(clamp(log(max(k, 1.0)) * 1.99689 + 0.5, 0.0, float(PH_BINS - 1)));
    vec4 b = gStep[bin];
    float det = b.x * b.w - b.y * b.z;
    vec2 x = vec2(k - part, ph - gPhase - gAngle * part);
    // Near the top the room changes fast from one floret to the next: look one further there.
    bool wide = k < 34.0;
    vec2 n = floor(vec2(b.w * x.x - b.z * x.y, -b.y * x.x + b.x * x.y) / det + (wide ? 0.5 : 0.0));
    float best = 1e3;
    vec3 O = vec3(0.0), Up = vec3(0.0, 1.0, 0.0);
    float bk = 1.0, cR = 1.0;
    for (int i = 0; i < 9; i++) {
        if (i > 3 && !wide) break;
        vec2 c = n + (wide ? vec2(float(i % 3), float(i / 3)) - 1.0 : vec2(float(i & 1), float(i >> 1)));
        vec2 o = c.x * b.xy + c.y * b.zw;
        if (k < 6.0) o = float(i) * vec2(1.0, gAngle);   // about the first few there is no lattice yet
        float age = o.x + part;
        if (age < 0.05) continue;
        float cr = gUnit * pow(age, gPow);
        float ca = o.y + gPhase + gAngle * part;
        vec2 ch = relief(cr);
        vec3 at = p - vec3(cr * cos(ca), ch.x, cr * sin(ca));
        // Its axis stands on the slope; the nearest is the one whose axis is nearest.
        vec2 up = vec2(-ch.y, 1.0) / sqrt(1.0 + ch.y * ch.y);
        vec3 N = vec3(up.x * cos(ca), up.y, up.x * sin(ca));
        vec3 e = at - N * clamp(dot(at, N), 0.0, reach);
        float q = dot(e, e);
        if (q < best) { best = q; O = at; Up = N; bk = age; cR = cr; }
    }
    if (best > 1e2) return d * 0.8;
    vec3 S = normalize(vec3(-O.z + p.z, 0.0, O.x - p.x) + vec3(1e-6, 0.0, 0.0));
    vec3 E = cross(S, Up);
    vec3 q = vec3(dot(O, E), dot(O, S), dot(O, Up));
    float R = 0.5 * cR * sqrt(PH_TAU * gPow / bk);
    // Where they crowd along an arm they are slimmer.
    float close_ = 0.5 * cR * length(b.xy * vec2(gPow / bk, 1.0));
    R = min(min(R, 1.12 * close_), 0.6 * gUnit + 0.6 * cR) * gFat * smoothstep(0.0, 1.2, bk);
    float number = floor(bk - part + 0.5) - floor(gBorn);
    // Each stands as tall as its part of the spectrum is loud.
    float loud = sndSpectrum(clamp(0.05 + 0.115 * log2(1.0 + bk), 0.0, 1.0));
    float tall = 0.55 + gQuill + gTall * loud;
    float flip = clamp(gCupped + gOpenSome * step(0.6, fract(0.618034 * number)), 0.0, 1.0);
    q /= R;
    // Tipped over, outward.
    q.x -= gTilt * max(q.z, 0.0) * 0.5;
    vec3 s = q;
    s.z = q.z < 0.0 ? q.z : max(q.z - tall, 0.0) / 0.8;
    float len = length(s);
    float bead = len - 0.92;
    if (flip > 0.0) {
        // Opened: a flared crown of eight teeth round a smaller dome of seeds.
        float rim = length(q.xy);
        float high = 0.75 + 0.8 * tall;
        float up = q.z / high;
        float teeth = 0.5 + 0.5 * cos(8.0 * atan(q.y, q.x));
        float wall = (abs(rim - 0.58 - 0.46 * up * up) - 0.05) * 0.7;
        wall = max(wall, (up - 0.62 - 0.50 * teeth) * high * 0.6);
        wall = max(wall, -q.z - 0.3);
        float lamp = length(vec3(q.xy, max(q.z - 0.25 * high, 0.0))) - 0.56 - gThrob * sndChroma(number);
        float cup = min(wall, lamp);
        if (flip > 0.5 && lamp < wall) gWhat = 2.0;
        bead = mix(bead, cup, flip);
    }
    float f = bead * R;
    if (f < d) {
        d = f;
        gWhat = gWhat == 2.0 ? 2.0 : 0.0;
    } else gWhat = 1.0;
    gOn = q;
    gK = bk;
    gId = number;
    gSize = R;
    return d * 0.8;
}

/** A flat sunflower at the golden angle in the disc of radius 1, `count` seeds: xy from the seed's middle (its room 1), z its number. */
vec3 seeds(vec2 z, float count, float shift) {
    float r = max(length(z), 1e-4);
    float k = r * r * count;
    int bin = int(clamp(log(max(k, 1.0)) * 1.99689 + 0.5, 0.0, float(PH_BINS - 1)));
    vec4 b = gSeed[bin];
    float det = b.x * b.w - b.y * b.z;
    vec2 x = vec2(k - 0.5, atan(z.y, z.x) - shift);
    vec2 n = floor(vec2(b.w * x.x - b.z * x.y, -b.y * x.x + b.x * x.y) / det);
    vec3 best = vec3(9.0, 9.0, 0.0);
    float near_ = 1e3;
    for (int i = 0; i < 4; i++) {
        vec2 c = n + vec2(float(i & 1), float(i >> 1));
        vec2 o = c.x * b.xy + c.y * b.zw;
        if (k < 3.6) o = float(i) * vec2(1.0, PH_GOLD);
        float age = o.x + 0.5;
        if (age < 0.0) continue;
        float a = o.y + shift;
        vec2 e = (z - sqrt(age / count) * vec2(cos(a), sin(a))) * sqrt(count) * 1.128;
        float q = dot(e, e);
        if (q < near_) { near_ = q; best = vec3(e, floor(o.x + 0.5)); }
    }
    return best;
}

/** The sky: the underside of a sunflower as wide as the world, its light in arms, stirred. */
vec3 sky(vec2 z, float px) {
    z *= 0.8 * (1.0 - 0.3 * uBackLayer);
    float r = length(z);
    float kk = (r - 0.35 * gWave) * 4.0;
    float ring = min(gHit * 4.0, 1.0) * exp(-kk * kk);
    z *= 1.0 - 0.10 * ring;
    for (int i = 0; i < 3; i++) {
        float f = float(i);
        z += gStir * vec2(sin(1.9 * z.y * (1.0 + 0.6 * f) + 0.31 * gTide + f), sin(1.7 * z.x * (1.0 + 0.5 * f) - 0.27 * gTide + 2.0 * f)) * 0.20 / (1.0 + 0.5 * f);
    }
    float shift = 0.05 * gTide;
    vec3 a = seeds(z * 0.5, 210.0, shift);
    float la = length(a.xy);
    float arm = 0.5 + 0.5 * cos(PH_TAU * a.z / 21.0 * 5.0);
    float swirl = 0.5 + 0.5 * sin(3.0 * z.x + 2.0 * sin(2.0 * z.y + 0.2 * gTide) + 0.3 * gTide);
    vec3 c = ink(0.50 + 0.10 * arm + 0.10 * swirl), d = ink(0.66 + 0.06 * swirl);
    vec3 o = c * c * (0.10 + 0.30 * swirl + 0.42 * arm * smoothstep(0.95, 0.2, la));
    float soft = px * 9.0;
    o += d * smoothstep(0.10 + soft, 0.0, abs(la - 0.80)) * (0.25 + 0.5 * arm);
    vec3 b = seeds(a.xy * 1.05, 34.0, -shift * 3.0 + a.z);
    o += c * smoothstep(0.55 + soft * 5.0, 0.30, length(b.xy)) * (0.30 + 0.6 * sndChroma(a.z)) * step(la, 0.86);
    return o + ink(0.10) * ring * 0.35;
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
    for (int i = min(int(uLife), 0); i < PH_INKS; i++) {
        float t = float(i) / float(PH_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(PH_TAU * (vec3(0.05, 0.22, 0.52) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), t);
    }

    // ---- the lattice ----
    // The dividing angle strays round the golden one; in the build it goes to the fractions of a turn that make spokes.
    float stray = 0.010 * sin(0.9 * walk + 0.5) + 0.003 * sin(0.7 * uSoundTimeSped.y) + 0.004 * snare;
    float ang = PH_GOLD + stray * 2.0 * k2;
    ang = mix(ang, PH_TAU * 3.0 / 8.0 + 0.0016 * sin(1.3 * swing), c0 * (1.0 - c1));
    ang = mix(ang, PH_TAU * 5.0 / 13.0 + 0.0009 * sin(1.3 * swing), c1 * (1.0 - c2));
    ang = mix(ang, PH_TAU * 8.0 / 21.0, c2 * (1.0 - c3));
    ang = mix(ang, PH_TAU * 5.0 / 13.0 + 0.0022 + 0.004 * sin(1.1 * past), c3);
    ang = mix(ang, PH_GOLD - 0.0045 * (1.0 + sin(0.7854 * swing)), drop);
    ang += 0.03 * (k2 - 0.5);
    gAngle = ang;
    float beat = SND_BEAT_COUNT + smoothstep(0.0, 0.9, clamp(SND_BEAT_PHASE, 0.0, 1.0));
    gBorn = 0.5 * beat + 1.2 * time;
    // The middle distance stands still while the angle glides: the heart and the rim turn against each other about it.
    gPhase = -60.0 * (ang - PH_GOLD) + 0.10 * time;
    gPow = 0.62;
    gUnit = 0.150;
    for (int i = min(int(uLife), 0); i < PH_BINS; i++) {
        float k = exp(float(i) / 1.99689);
        gStep[i] = reduce(k, ang, gPow);
        gSeed[i] = reduce(k, PH_GOLD, 0.5);
    }
    gFat = (0.98 + 0.12 * drop) * (1.0 + 0.25 * uFrontLayer);

    // ---- the land ----
    float hill = 1.15 + 0.55 * sin(2.1 * walk + 0.4) + 0.35 * (bass - 0.5) * awake;
    hill = mix(hill, 1.7, c0 * (1.0 - c2));
    hill = mix(hill, 0.5, c2 * (1.0 - c3));
    hill = mix(hill, 1.9, c3);
    hill = mix(hill, -2.3 - 0.3 * sin(1.5708 * swing), drop);
    hill += (k5 - 0.5) * 3.2;
    gLand = vec4(hill, 1.25 + 0.2 * sin(0.6 * walk + 1.0) + 0.25 * drop, 0.45 * c2 + 0.55 * drop + 0.12 * (1.0 + sin(0.5 * walk)), 2.6);
    gRoll = 0.10 * neonFlow() + 0.08 * neonChaos() + 0.28 * k0 * k0;
    gWave = mix(6.0, 0.0, sqrt(kick));
    gHit = 0.75 * k0 * k0 * 2.0 * smoothstep(0.02, 0.4, kick) * 0.5;
    gQuill = 1.6 * c3 + 0.10 + (k4 < 0.5 ? -0.9 * (0.5 - k4) : 4.0 * (k4 - 0.5)) + 0.25 * sin(0.7 * walk + 2.0) + 0.2;
    gQuill = max(gQuill, -0.35);
    gTall = 1.5 * (0.4 + 0.6 * k0 * 2.0) * awake;
    gThrob = 0.06 + 0.24 * k0;
    gCupped = drop;
    gOpenSome = clamp(uSpawn, 0.0, 1.0);
    gTilt = 0.35 * sin(0.5 * walk) + 0.8 * neonForm();
    gTide = 1.0 * time + 0.5 * uSoundTimeSped.y;
    gStir = (0.5 + 0.4 * mids) * (0.4 + 0.8 * k2) + 0.6 * neonFlow() + 0.4 * neonChaos();

    // ---- the eye ----
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float up = 0.88 + 0.42 * sin(1.7 * walk + 0.3);
    up = mix(up, 1.30, c0 * (1.0 - c1));
    up = mix(up, 0.55, c1 * (1.0 - c2));
    up = mix(up, 1.15, c2 * (1.0 - c3));
    up = mix(up, 1.22, c3);
    up = mix(up, 1.15 + 0.15 * sin(0.7854 * swing), drop);
    float dist = 3.5 + 0.8 * sin(1.3 * walk + 2.0) - 0.5 * c1 - 0.8 * drop;
    dist *= mix(1.2, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.22 * uCamDolly) * uCamFocal / 1.6;
    float az = 0.25 * time + 0.4 * walk;
    vec3 aim = vec3(0.0, 0.42 * max(hill, -0.8), 0.0);
    vec3 F = -vec3(cos(up) * cos(az), sin(up), cos(up) * sin(az));
    vec3 X = normalize(cross(vec3(0.0, 1.0, 0.0), F));
    vec3 Y = cross(F, X);
    mat3 B = mat3(X, Y, F);
    vec3 ro = aim - F * dist + B * vec3(0.12 * clamp(uCamPos.xy, -1.5, 1.5), 0.0);
    B = B * uCamBasis;
    vec3 rd = normalize(B * vec3(uv, uCamFocal));
    float px = 1.4 / (uResolution.y * max(uCamFocal, 0.2));

    float t = 0.05;
    float end = 16.0;
    bool hit = false;
    int most = int(clamp(uSteps, 24.0, float(PH_STEPS)));
    float lamp = 1e3;
    vec3 n = vec3(0.0);
    vec3 p = ro;
    vec3 on = vec3(0.0);
    vec4 more = vec4(0.0);
    int tap = 0;
    float used = 0.0;
    // The march, and once it has hit the four taps of the normal, through one call of the field.
    for (int i = min(int(uLife), 0); i < PH_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        gPixel = px * t * 1.6;
        float d = map(hit ? p + o * (0.8 * px * t + 0.0006) : ro + rd * t);
        if (hit) {
            n += o * d;
            tap++;
            if (tap == 4) break;
            continue;
        }
        if (gWhat == 2.0) lamp = min(lamp, d / max(gSize, 1e-3));
        if (d < px * t * (0.8 + 0.03 * float(i))) {
            hit = true;
            p = ro + rd * t;
            on = gOn;
            more = vec4(gK, gId, gSize, gWhat);
            used = float(i);
            continue;
        }
        t += d;
        if (t > end || i >= most) break;
    }
    // The sky by direction; what the florets mirror is the same sky.
    vec3 way = rd;
    if (hit) { n = normalize(n); way = reflect(rd, n); }
    vec2 z = way.xz / (0.55 + abs(way.y)) * 1.5;
    vec3 flow = sky(z, px * (hit ? 4.0 : 1.5));
    vec3 col = flow;
    if (hit) {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - ndv, 3.0);
        vec3 key = normalize(B * vec3(-0.5, 0.75, -0.6));
        float dif = max(dot(n, key), 0.0);
        float hot = pow(max(dot(way, key), 0.0), 40.0);
        float note = sndChroma(more.y) * awake;
        float r = length(p.xz);
        float kk = (r - gWave) * 1.6;
        float ring = min(gHit * 2.0, 1.0) * exp(-kk * kk);
        // Colour by arm: every thirteenth is a neighbour, so bands of five run as spirals.
        float arm = 0.5 + 0.5 * cos(PH_TAU * more.y * 5.0 / 13.0);
        float hue = 0.02 + 0.24 * arm + 0.05 * log2(1.0 + more.x);
        vec3 a = ink(hue), b = ink(hue + 0.12), c = ink(hue + 0.40);
        float top = smoothstep(-0.1, 0.9, on.z);
        if (more.w == 1.0) {
            // The bare ground: the spirals the florets stand on, two families of threads that cross where one stands.
            float th = atan(p.z, p.x) - gPhase;
            vec2 l = vec2(8.0 * th - 8.0 * gAngle * more.x, 13.0 * th - 13.0 * gAngle * more.x) / PH_TAU;
            l += vec2(floor(8.0 * gAngle / PH_TAU + 0.5), floor(13.0 * gAngle / PH_TAU + 0.5)) * more.x;
            vec2 g = abs(fract(l) - 0.5);
            float w = px * t * 3.0 / max(r, 0.05);
            vec2 thread = smoothstep(vec2(0.05) + 2.0 * w, vec2(0.0), 0.5 - g);
            float swirl = 0.5 + 0.5 * sin(5.0 * r - 0.8 * gTide + 2.0 * sin(3.0 * th + 0.3 * gTide));
            col = ink(0.62 + 0.10 * swirl) * (0.05 + 0.16 * swirl) + flow * 0.12;
            col += (ink(0.46) * thread.x + ink(0.60) * thread.y) * (0.45 + 0.8 * ring) + ink(0.5) * ring * 0.4;
            col *= 0.45 + 0.55 * clamp(ndv * 1.5, 0.0, 1.0);
        } else {
            float heart = more.w == 2.0 ? 1.0 : 0.0;
            if (heart > 0.5) { hue += 0.42; a = ink(hue); b = ink(hue + 0.12); c = ink(hue + 0.30); top = 0.8; }
            vec3 base = mix(a, b, top) * (0.62 + 0.45 * arm);
            float ao = 0.18 + 0.82 * smoothstep(-0.3, 0.8, on.z + 0.6 * heart);
            ao *= 1.0 - 0.35 * used / float(PH_STEPS);
            float wide = px * t / max(more.z, 1e-4) / max(ndv, 0.15);
            // The crown is a sunflower, and each of its seeds one.
            float show = clamp(2.0 * k1, 0.0, 1.0);
            float lit = 0.0;
            float bump = 0.0;
            vec2 w = on.xy * (heart > 0.5 ? 1.5 : 0.98);
            float many = 20.0 + 90.0 * k1 * k1 + 20.0 * k1;
            float fine = wide * sqrt(many) * 1.128;
            float number = more.y;
            for (int i = min(int(uLife), 0); i < 3; i++) {
                if (fine > 0.9 || (i == 2 && k1 + 0.5 * uFractal < 0.7) || show <= 0.0) break;
                vec3 s = seeds(w, many, 0.12 * gTide * (i == 0 ? 1.0 : -1.0) + number);
                float l = length(s.xy);
                float see = show * (1.0 - smoothstep(0.35, 0.9, fine));
                float in_ = smoothstep(0.95, 0.80 - 0.3 * fine, l);
                float tint = 0.5 + 0.5 * cos(PH_TAU * s.z * 3.0 / 8.0);
                base = mix(base, mix(b * 0.12, mix(i == 0 ? c : a, b, 0.5 * tint), in_), see * (i == 0 ? 0.85 : 0.7));
                bump += see * in_ * dot(s.xy, vec2(0.35, 0.55));
                lit += see * smoothstep(0.45, 0.10, l) * (i == 0 ? 0.5 : 0.35);
                number = s.z;
                w = s.xy * 0.98;
                fine *= sqrt(21.0) * 1.128;
                many = 21.0;
            }
            col = base * base * (0.10 + 0.95 * dif + 0.2 * ndv) * (1.0 + bump) * ao;
            col += flow * (0.10 + 0.9 * fr) * ao;
            col += ink(hue + 0.52) * lit * ao * (0.10 + 0.5 * treb * hat + 0.9 * note + 0.6 * (k3 - 0.3));
            col += b * (0.55 * note + 0.45 * ring + 0.35 * max(k3 - 0.4, 0.0) + 0.3 * heart) * top;
            col += hot * vec3(1.0, 0.95, 0.88) * 0.6 + ink(hue + 0.5 * ndv) * fr * 0.35 * ao;
            float lip = smoothstep(0.12, 0.0, abs(length(on.xy) - 0.98)) * drop * (1.0 - heart);
            col += ink(hue + 0.5) * lip * (0.35 + 0.8 * hat) * top;
        }
        col = mix(col, flow * 0.8 + ink(0.58) * 0.08, smoothstep(4.0, 13.0, t));
        col *= mix(1.0, neonGlow(), 0.7);
    }
    col += ink(0.55) * 0.16 * exp(-lamp * 5.0) * drop;
    fragColor = vec4(neonFinish(col, 1.15), 1.0);
}
