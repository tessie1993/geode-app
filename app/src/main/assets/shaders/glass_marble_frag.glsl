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

// Glass Marble: the lace at the heart of a marble, and the way down through it.
//
// Fractal family: McMullen's Julia sets, z -> z^n + a/z^n, where every hole of the lace is ringed by smaller holes.
//
// A glassblower makes a marble's heart by drawing out a cane: a picture that runs the whole length of a rod, twisted as
// it is pulled. Here the picture is a Julia set. The rod is cut into slices, each with its own constant and its own
// symmetry (six, eight or ten), so one is a wheel of holes, the next a snowflake, the next a ring of buds, and each
// goes on changing. Round the rod run latticino ribbons, bands of fine white and coloured thread wound against each
// other. All of it is seen bent through the marble's own curved glass; smaller marbles with coloured vanes go round
// it, and behind stands molten glass, folded into itself, with the threads of a marble so large it holds this one.
//
// ---- audio ------------------------------------------------------------------
//
//   bass     swells the slices, one after another along the rod
//   kick     a wave of light leaves the heart, along the rod, out through the glass and on through the melt
//   snare    the rod is wrung: odd slices one way, even ones the other
//   mids     wind the ribbons
//   hats     glint on the threads and the cut edges
//   notes    each slice listens for three of the twelve and lights when it hears one
//   treble   how fine the threads burn
//   build    a stage a bar: the rod is cut apart, the slices spread like a gyroscope, it leans over to face us,
//            the ribbons wind tight and the marble swells; and on round, for as long as the build lasts
//   drop     we are inside: the slices stand in a row and we fall through the hole in the middle of each
//   bars     every bar the lace takes a step to its next shape and the eye a step round
//
// ---- the six knobs ----------------------------------------------------------
//
//   0 PULSE    Swell         how hard bass and beat push the slices and the light
//   1 TEXTURE  Lace depth    plain wheels .. holes ringed by holes ringed by holes
//   2 FLOW     Twist         straight canes and rings .. everything wrung to a screw
//   3 TONE     Fire          dark smoked glass .. burning from inside
//   4 BUILD    Unstack       one solid rod .. slices flung wide and tilted
//   5 SPACE    Lean          from the side .. straight down the middle
//
// Complexity (uMorph) and Fractal add rounds of holes; Chaos (uWarp, uTurbulence) wrings the rod and folds the melt;
// Energy (uIntensity) scales the reactions; Spawn brings more small marbles, Front layer opens the ribbons, Back layer
// the melt, Life sets small worlds of the same in the air. No clock runs without sound.
//
// Cost: one lace of at most 6 rounds per step and only inside a slice's own slab; at most 72 steps, only in the marble.

#define MB_STEPS 72
#define MB_PI 3.14159265
#define SLICES 6

float gKick;
float gSnare;
float gHat;
float gBass;
float gMid;
float gTreb;
float gBars;      // bars gone by, each one's step taken in its first part
float gClimb;     // bars of the build, the same way; 0 outside one
float gDrop;      // 0 outside .. 1 inside the marble
float gPulse;
float gHue;
float gFire;
float gR;         // the marble's radius
float gGap;       // from slice to slice
float gHalf;      // half a slice's thickness
float gWide;      // a slice's radius
float gTwist;     // turn per unit length
float gBend;
float gFan;       // how far the slices tilt off the rod
float gTurn;
float gForm;
float gSlide;     // how far we have fallen
float gRounds;
float gCage;      // the ribbons' radius
float gWind;      // and their turn per unit length
float gRoll;      // and their own turn
float gClear;     // the way kept open down the middle
float gPx;
float gStirA;
float gStirB;
float gChaos;
float gInvR;
float gFirst;     // the first slice's number
vec4 gSlice[SLICES];   // which way it tilts, and by how much
vec4 gPlate[SLICES];   // its height, radius, half thickness, the way through it
vec4 gConst[SLICES];   // its Julia constant, turn and symmetry

// what the last map() found
float gWhat;      // 0 lace, 1 ribbon
vec3 gFound;      // lace: orbit trap, distance to a hole's edge, slice; ribbon: thread, along, which
vec2 gFlat;       // lace: how much this is a cut face, radius on the slice
bool gDome;       // lace: on the ground end of the rod
vec2 gOut;        // lace: where the orbit left
vec3 gLocal;      // lace: the point in its own slice

/** The palette once round, deepened: read from here, so that the palette itself is written out once. */
vec3 gRamp[12];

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

/** z^n + a/z^n, round and round: x how far z is from the set (0 on it), y the least radius its orbit came to, z the round it left in. */
vec3 lace(vec2 z, int n, vec2 a, float rounds) {
    float dz = 1.0;
    float trap = 4.0;
    float r2 = dot(z, z);
    vec3 res = vec3(0.0, 4.0, 0.0);
    for (int i = min(int(uLife), 0); i < 7; i++) {
        float on = rounds - float(i);
        if (on <= 0.0) break;
        r2 = max(dot(z, z), 1e-5);
        vec2 w = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y);
        if (n == 3) w = vec2(w.x * z.x - w.y * z.y, w.x * z.y + w.y * z.x);
        else {
            w = vec2(w.x * w.x - w.y * w.y, 2.0 * w.x * w.y);
            if (n == 5) w = vec2(w.x * z.x - w.y * z.y, w.x * z.y + w.y * z.x);
        }
        float w2 = max(dot(w, w), 1e-9);
        // a / w
        vec2 v = vec2(a.x * w.x + a.y * w.y, a.y * w.x - a.x * w.y) / w2;
        vec2 e = w - v;
        dz *= float(n) * sqrt(dot(e, e) / r2);
        z = w + v;
        r2 = dot(z, z);
        trap = min(trap, r2 * (1.0 + 0.3 * float(i)));
        if (r2 > 14.0) {
            gOut = z;
            float d = 0.25 * sqrt(r2) * log(r2) / max(dz, 1e-6);
            // The last round fades in: its holes open from nothing.
            res = vec3(d * min(on, 1.0), sqrt(trap), float(i) + 1.0);
            return res;
        }
    }
    res.y = sqrt(trap);
    gOut = z;
    return res;
}

/** Everything about slice i that does not depend on the pixel, once: its place, its tilt, its lace. */
void sliceSetup() {
    gFirst = gDrop > 0.0 ? floor(gSlide / gGap + 0.5) - 4.0 : -2.0;
    for (int i = min(int(uLife), 0); i < SLICES; i++) {
        float k = gFirst + float(i);
        float yk = k * gGap - gSlide;
        float side = mod(k, 2.0) < 0.5 ? 1.0 : -1.0;
        // Tilted about an axis of its own, like a gyroscope's rings.
        float lean = gFan * (0.60 + 0.40 * cos(k * 2.4));
        float az = k * 2.1 + 0.3 * gBars;
        gSlice[i] = vec4(cos(az), sin(az), cos(lean), sin(lean));
        float ends = 1.0 - (yk * yk) / (gR * gR) * 0.92;
        float wide = gWide * sqrt(max(ends, 0.02)) * (1.0 + 0.16 * gPulse * gBass * sin(k * 1.9 - gStirA * 2.0) + 0.05 * gKick * gPulse);
        // One that we are falling through thins and opens out of our way.
        float by = gDrop * (1.0 - smoothstep(0.05, 0.60, abs(yk)));
        gPlate[i] = vec4(yk, wide, gHalf * (1.0 - 0.8 * by), gClear + 0.45 * by);
        // Its constant walks round the origin, in and out, so the lace is wheel, snowflake, buds, wheel.
        float m = mod(k + 40.0, 3.0);
        float n = m < 0.5 ? 3.0 : m < 1.5 ? 5.0 : 4.0;
        float u = gForm + 1.9 * k;
        float r = 0.112 + 0.055 * sin(u * 0.83 + 0.7) + 0.045 * gDrop + 0.02 * gSnare;
        gConst[i] = vec4(r * cos(1.1 * u), r * sin(1.1 * u), gTurn * side + k * 0.7 + 0.45 * gSnare * side * gPulse, n);
    }
}

float mapRod(vec3 p) {
    // Which slice is nearest, by its bare slab: tilted ones reach past one another.
    int i = 0;
    float best = 1e3;
    float next = 1e3;
    vec3 q = p;
    for (int j = min(int(uLife), 0); j < SLICES; j++) {
        vec4 a = gSlice[j];
        vec4 b = gPlate[j];
        vec3 o = p;
        o.y -= b.x;
        float along = dot(o.xz, a.xy);
        vec2 t = vec2(a.z * along + a.w * o.y, a.z * o.y - a.w * along);
        o.xz += (t.x - along) * a.xy;
        // Pulled about while it was hot, a slice is no longer flat.
        o.y = t.y + gBend * (o.x * o.x - o.z * o.z);
        vec2 e = vec2(abs(o.y) - b.z, length(o.xz) - b.y * 1.02);
        float d = length(max(e, 0.0)) + min(max(e.x, e.y), 0.0);
        if (d < best) {
            next = best;
            best = d;
            i = j;
            q = o;
        } else {
            next = min(next, d);
        }
    }
    gFound = vec3(1.0, 1.0, float(i) + gFirst);
    if (best > 0.03) return best;
    vec4 b = gPlate[i];
    float r = length(q.xz);
    float slab = abs(q.y) - b.z;
    vec4 c = gConst[i];
    float turn = c.z + q.y * gTwist;
    float cs = cos(turn);
    float sn = sin(turn);
    float fit = 1.28 / b.y;
    vec2 z = mat2(cs, sn, -sn, cs) * q.xz * fit;
    vec3 l = lace(z, int(c.w + 0.5), c.xy, gRounds - 0.4 * (c.w - 3.0));
    float d2 = (l.x / fit - 0.007 - 0.6 * gPx) / (1.0 + 0.7 * abs(gTwist) * r);
    gLocal = q;
    gFound = vec3(l.y, l.x / fit, float(i) + gFirst);
    gFlat = vec2(slab > d2 ? 1.0 : 0.0, r / b.y);
    // The last slices are ground round to the marble's own curve.
    float dome = length(p) - 0.965 * gR;
    gDome = dome > max(slab, d2);
    return min(max(max(max(slab, d2), b.w - r), dome), max(next, 0.015));
}

/** Bands of thread wound round the rod, two sets against each other. */
float mapRibbon(vec3 p, out vec3 found) {
    float r = length(p.xz);
    float cage = gCage * sqrt(max(1.0 - p.y * p.y * gInvR * gInvR * 0.95, 0.02));
    float d = 1e3;
    found = vec3(0.0);
    float off = abs(r - 0.955 * cage) - 0.045 * cage - 0.065 * gR;
    if (off > 0.0) return off + 0.012 * gR;
    float ang = atan(p.z, p.x);
    for (int i = min(int(uLife), 0); i < 2; i++) {
        float side = i == 0 ? 1.0 : -1.0;
        float sec = i == 0 ? 2.0943951 : 1.5707963;
        float rad = cage * (i == 0 ? 1.0 : 0.91);
        float a = ang + side * (p.y * gWind * (i == 0 ? 1.0 : 0.77) + gRoll);
        float id = floor(a / sec + 0.5);
        a -= id * sec;
        float x = a * rad * inversesqrt(1.0 + rad * rad * gWind * gWind);    // across the band
        float wide = (i == 0 ? 0.109 : 0.052) * gR;
        float threads = i == 0 ? 7.0 : 3.0;
        float w = 2.0 * wide / threads;
        float j = clamp(floor(x / w + 0.5), -0.5 * (threads - 1.0), 0.5 * (threads - 1.0));
        float in_ = x - j * w;
        // The band is itself bowed.
        float bow = r - rad - 0.35 * wide * (1.0 - (x * x) / (wide * wide + 0.01)) * side;
        float e = sqrt(in_ * in_ + bow * bow) - w * 0.23 - 0.35 * gPx;
        if (e < d) {
            d = e;
            found = vec3(j / threads, p.y + id * 0.37, float(i));
        }
    }
    return d * 0.85;
}

float map(vec3 p) {
    float d = mapRod(p) * 0.86;
    gWhat = 0.0;
    vec3 f;
    float e = mapRibbon(p, f);
    if (e < d) {
        d = e;
        gWhat = 1.0;
        gFound = f;
    }
    return d;
}

/**
 * The melt: glass folded into glass, seen in a direction. Bands, a thread of light where two bands meet, and across it
 * the rods of the larger marble this one lies in.
 */
vec3 melt(vec3 d, float ring) {
    vec3 q = d * (1.5 + 0.5 * uBackLayer);
    q += (0.50 + 0.25 * gChaos) * sin(q.yzx * 1.9 + vec3(0.0, 1.7, 3.1) + 0.31 * gStirA);
    q += 0.42 * sin(q.zxy * 2.7 + vec3(2.3, 0.4, 5.1) - 0.37 * gStirB);
    q += (0.20 + 0.14 * gMid) * sin(q.yzx * 5.1 + 0.6 * gStirA);
    float v = sin(q.x * 1.8 + q.y) + sin(q.y * 1.6 - q.z * 1.3) + 0.7 * sin(q.z * 2.4 + q.x);
    float broad = 0.5 + 0.5 * cos(v * 2.3);
    float fine = 0.5 + 0.5 * cos(v * 10.0);
    float mid = 0.5 + 0.5 * cos(v * 5.0 + 1.0);
    vec3 c = mix(ink(0.08 * v + 0.72), ink(0.08 * v + 0.45), mid) * (0.24 + 0.85 * broad * broad) * (0.45 + 0.55 * fine);
    c += ink(0.10 * v + 0.12) * smoothstep(0.90, 1.0, fine) * (0.30 + 0.40 * gTreb) * (0.35 + 0.65 * broad);
    // An oily sheen in the dark of the folds.
    c += ink(0.95 - 0.2 * mid) * pow(1.0 - broad, 3.0) * (0.10 + 0.22 * smoothstep(0.3, 0.9, fine));
    // The great marble's own rods, wound the other way and combed into threads.
    float a = atan(d.x, d.z) * 2.0 + 2.6 * d.y + 0.5 * q.x + 0.12 * gBars;
    float rod = 0.5 + 0.5 * cos(a);
    float comb = 0.5 + 0.5 * cos(a * 14.0);
    float lit = smoothstep(0.80, 0.97, rod) * smoothstep(0.05, 0.45, dot(d.xz, d.xz));
    c = mix(c, c * 0.35, lit * 0.7);
    c += (ink(0.30 + 0.06 * v) * 0.8 + 0.06) * lit * comb * comb * (0.45 + 0.5 * gTreb);
    c += ink(0.02 + 0.1 * v) * ring * (0.35 + 0.65 * broad);
    return c * (0.55 + 0.45 * gFire);
}

/** Where the melt is still to be looked at, and with what weight: through, off the marble, through and off a small one. */
vec4 gAsk[4];

/** A small marble with coloured vanes: light through it, its rim and its lamp; met at n off its middle. */
vec4 small(vec3 rd, vec3 n, float r, float id) {
    vec3 d1 = glassRefract(rd, n, 1.0 / 1.45);
    float chord = max(-2.0 * dot(n, d1), 0.0);
    vec3 acc = vec3(0.0);
    float thru = 1.0;
    mat3 m = glassEuler(vec3(0.7 + id, 0.35 * gStirB + 2.0 * id, 0.5 * id));
    vec3 a = m * n;
    vec3 b = m * d1;
    float prev = 0.0;
    float vanes = 2.0 + mod(id, 3.0);
    for (int i = min(int(uLife), 0); i < 9; i++) {
        vec3 s = a + b * chord * float(i) / 8.0;
        float th = atan(s.z, s.x) + s.y * (1.6 + 0.8 * sin(gForm * 0.7 + id));
        float rr = length(s.xz);
        float g = sin(vanes * th) * rr;
        float sheet = i > 0 && g * prev < 0.0 ? 1.0 : 0.0;
        float edge = 1.0 - smoothstep(0.60, 0.80, length(s) + 0.05 * sin(9.0 * s.y));
        float k = floor(mod(th * vanes / MB_PI + 0.5, 2.0 * vanes));
        vec3 vc = ink(0.21 * k + 0.17 * id + 0.12 * rr);
        float op = sheet * edge * 0.72;
        acc += thru * op * vc * (0.55 + 0.6 * sndChroma(mod(k * 2.0 + id, 12.0)) + 0.35 * cos(rr * 34.0) * smoothstep(0.02, 0.008, gPx / r * 0.2));
        thru *= 1.0 - op;
        prev = g;
    }
    float nd = clamp(-dot(n, rd), 0.0, 1.0);
    float fr = glassFresnel(nd, 1.45);
    vec3 out_ = glassRefract(d1, -(n + d1 * chord), 1.45);
    float aa = smoothstep(0.0, 0.10, nd);
    gAsk[2] = vec4(normalize(out_), thru * 1.2 * aa);
    vec3 col = acc + ink(0.35 + 0.2 * id) * (pow(1.0 - nd, 3.0) * 0.9);
    vec3 rf = reflect(rd, n);
    gAsk[3] = vec4(rf, fr * aa);
    col += smoothstep(0.965, 0.985, dot(rf, normalize(vec3(-0.4, 0.8, -0.45)))) * 0.8;
    return vec4(col, aa);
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

    gStirA = uSoundTimeSped.x * 0.9 + 0.4 * uSoundTimeSped.y;
    gStirB = uSoundTimeSped.y * 0.8 + 0.3 * uSoundTimeSped.z;
    gHue = 0.012 * uSoundTimeSped.y + 0.09 * gBars + 0.23 * SND_SECTION_GLIDE + 0.5 * (k3 - 0.5) + 0.05 * gClimb + 0.33 * gDrop;
    inkSetup();
    gFire = 0.25 + 1.5 * k3 * (0.5 + 0.5 * k3) + 0.25 * c4 + 0.30 * gDrop;

    // ---- the rod
    float un = 2.0 * k4 - 1.0;
    float loose = 0.5 - 0.5 * cos(1.9 * gBars + 0.8);
    float apart = mix(mix(0.22 + 0.63 * loose, 1.0, c1), un > 0.0 ? 1.0 : 0.0, abs(un));
    gRounds = clamp(3.0 + 2.2 * (k1 - 0.5) + 0.8 * glassComplexity() + 0.6 * clamp(uFractal, 0.0, 1.0) - (uSteps < 70.0 ? 0.5 : 0.0), 1.6, 5.0);
    gR = mix(1.0 + 0.06 * c4 * sin(gKick * 3.0), 3.6, gDrop);
    gGap = mix(mix(0.40, 0.46, c1), 0.95, gDrop);
    gHalf = mix(mix(0.5 * gGap - 0.004, 0.055, apart), 0.10, gDrop);
    gWide = mix(0.60 + 0.10 * c2, 1.12, gDrop) * (1.0 + (0.30 * max(un, 0.0) + 0.18 * max(-un, 0.0)) * (1.0 - gDrop));
    gBend = (0.5 * max(2.0 * k2 - 1.0, 0.0) + 0.10 * gChaos) * sin(gStirA * 0.5 + 1.0) + 0.14 * gSnare * gPulse * k2;
    float screw = 2.0 * k2 - 1.0;
    gTwist = (1.5 + 0.8 * gChaos + 1.4 * sin(gForm * 0.31) + 2.5 * c4) * (screw < 0.0 ? 1.0 + screw : 1.0 + 1.6 * screw) * (1.0 - 0.5 * gDrop);
    gFan = (max(0.85 * c2, 0.40 * loose * loose * (1.0 - c1)) * (1.0 - 0.4 * c3) + 0.10 * gSnare) * (1.0 - gDrop) * (1.0 - abs(un)) + 1.5 * max(un, 0.0) * (1.0 - 0.75 * gDrop) + 0.10 * gDrop * sin(gStirA * 0.4);
    gTurn = 0.28 * gBars + 0.10 * gStirB + 0.6 * more;
    gForm = 0.75 * gBars + 0.055 * gStirA + 0.5 * gClimb + 2.2 * gDrop;
    gSlide = gDrop > 0.0 ? -gGap * (0.72 * in_ + 0.25 * ease) : 0.0;
    gClear = 0.30 * gDrop;
    gCage = gR * mix(0.80, 0.42, gDrop) * (1.0 - 0.12 * c4 + 0.10 * uFrontLayer);
    gWind = (1.7 + 2.2 * c4 + 1.5 * sin(1.3 * gBars + 1.0) * (1.0 - gDrop)) * (screw < 0.0 ? 1.0 + screw : 1.0 + 2.0 * screw) / gR;
    gRoll = 0.30 * gStirB + 0.55 * gBars;

    gInvR = 1.0 / gR;
    sliceSetup();

    // ---- the eye
    float narrow = min(uSceneView.x, 1.0);
    float dist = (2.42 - 0.20 * c3 - 0.22 * c4 + 0.30 * sin(gBars * 1.3)) / mix(0.62, 1.0, smoothstep(0.45, 1.0, narrow));
    dist = mix(dist, 0.0, gDrop) * (1.0 - 0.25 * uCamDolly);
    float tip = 0.76 + 0.58 * sin(1.7 * gBars + 0.4);
    tip = mix(tip, 1.40 + 0.14 * sin(0.8 * gBars), max(c3, 0.0));
    tip = mix(tip, k5 > 0.5 ? 1.5 : 0.10, abs(2.0 * k5 - 1.0));
    dist *= 1.0 - 0.30 * (k5 - 0.5);
    tip = mix(tip, 0.5 * MB_PI + 0.16 * sin(0.5 * gStirA), gDrop);
    float yaw = 0.35 * gBars + 0.05 * gStirB + 0.4 * uCamPos.x * 0.1;
    float roll = 0.30 * sin(0.45 * gBars) * (1.0 - gDrop) + 0.22 * gBars * gDrop;
    vec3 fw = vec3(0.0, 0.0, 1.0);
    vec3 rd = normalize(uCamBasis * vec3(uv, uCamFocal * mix(1.0, 0.62 * exp2(1.2 * (0.5 - k5)), gDrop)));
    vec3 ro = vec3(0.0, 0.0, -dist);
    // Off centre, so the small ones have room.
    ro.xy -= vec2(0.16 * sin(0.7 * gBars), 0.10 * cos(0.9 * gBars)) * (1.0 - gDrop) * narrow;
    vec3 roV = ro;
    vec3 rdV = rd;
    mat2 mr = glassRot(roll);
    mat2 mt = glassRot(tip);
    mat2 my = glassRot(yaw);
    ro.xy = mr * ro.xy; rd.xy = mr * rd.xy;
    ro.yz = mt * ro.yz; rd.yz = mt * rd.yz;
    ro.xz = my * ro.xz; rd.xz = my * rd.xz;

    float ringAt = length(uv) - 2.6 * (1.0 - gKick) - 0.2;
    float ring = exp(-22.0 * ringAt * ringAt) * smoothstep(0.02, 0.35, gKick) * min(gPulse, 1.6);
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));

    vec3 col = vec3(0.0);
    for (int i = 0; i < 4; i++) gAsk[i] = vec4(rd, 0.0);
    vec2 h = glassSphere(ro, rd, vec3(0.0), gR);
    bool outside = h.x > 0.0;
    float nd = 1.0;
    vec3 sheen = vec3(0.0);
    float through = 1.0;
    float cover = 1.0;
    vec3 dir = rd;
    if (h.y > 0.0) {
        vec3 p = ro;
        // The glass softens as the eye comes to it, so that going in is no jump.
        float ior = mix(1.0, glassIor(1.42), smoothstep(gR * 1.02, gR * 1.6, length(ro)));
        if (outside) {
            p = ro + rd * h.x;
            vec3 n = p / gR;
            nd = clamp(-dot(n, rd), 0.0, 1.0);
            float fr = glassFresnel(nd, ior);
            vec3 rf = reflect(rd, n);
            vec3 rv = reflect(rdV, (roV + rdV * h.x) / gR);
            gAsk[1] = vec4(rf, max(fr - 0.06, 0.0) * 1.7);
            // Two lamps in the room: a tall window and its small brother.
            vec2 wq = rv.xy / (1.0 + max(-rv.z, 0.0)) - vec2(-0.42, 0.48);
            float win = smoothstep(0.02, 0.0, max(abs(wq.x + 0.25 * wq.y) - 0.05, abs(wq.y) - 0.13));
            sheen += win * 0.55 * smoothstep(0.004, 0.010, abs(wq.x + 0.25 * wq.y));
            sheen += ink(0.35 + 0.25 * nd) * pow(1.0 - nd, 4.0) * 0.9;
            through = 1.0 - fr;
            dir = glassRefract(rd, n, 1.0 / ior);
            cover = smoothstep(0.0, 0.06, nd);
        }
        float chord = glassSphere(p - dir * 0.001, dir, vec3(0.0), gR).y;
        float t = outside ? 0.01 : 0.05;
        float base = outside ? h.x : 0.0;
        bool hit = false;
        vec3 glow = vec3(0.0);   // of the ribbons, of the lace, which slice's
        float used = 0.0;
        // One loop for the march and, once something is met, the four reads its slope takes: the map is written out once.
        int tap = -1;
        vec3 q = p;
        vec3 n = vec3(0.0);
        vec3 f = vec3(0.0);
        vec2 flat_ = vec2(0.0);
        vec2 left = vec2(0.0);
        vec3 local = vec3(0.0);
        float what = 0.0;
        float e = 0.001;
        float most = uSteps * 0.75;
        for (int i = min(int(uLife), 0); i < MB_STEPS + 4; i++) {
            vec3 o = vec3(0.0);
            if (tap >= 0) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
            else if (float(i) >= most || t > chord) break;
            else gPx = px * (t + base);
            float d = map(p + dir * t + o * e);
            if (tap >= 0) {
                n += o * d;
                if (++tap > 3) break;
                continue;
            }
            used = float(i);
            if (d < 0.5 * gPx + 0.0006) {
                hit = true;
                tap = 0;
                what = gWhat;
                f = gFound;
                flat_ = gFlat;
                left = gOut;
                local = gLocal;
                e = 0.7 * gPx + 0.0012;
                // A cut face is flat: its way out is known.
                if (what < 0.5 && flat_.x > 0.5) {
                    vec4 a = gSlice[int(f.z - gFirst + 0.5)];
                    n = gDome ? p + dir * t : vec3(-a.w * a.x, a.z, -a.w * a.y) * (local.y < 0.0 ? -1.0 : 1.0);
                    break;
                }
                continue;
            }
            float near = min(d, 0.05) * exp2(-37.0 * d);
            glow += gWhat > 0.5 ? vec3(near, 0.0, 0.0) : vec3(0.0, near, near * gFound.z);
            t += d;
        }
        q = p + dir * min(t, chord);
        // The light the kick sends out, in the marble's own space.
        float shell = length(q) - gR * 1.3 * (1.0 - gKick);
        float wave = exp(-26.0 * shell * shell / (gR * gR)) * smoothstep(0.02, 0.35, gKick) * min(gPulse, 1.6);
        if (hit) {
            n = normalize(n);
            float ndv = clamp(-dot(n, dir), 0.0, 1.0);
            vec3 key = normalize(vec3(-0.5, 0.75, -0.45));
            key.xy = mr * key.xy; key.yz = mt * key.yz; key.xz = my * key.xz;
            float dif = 0.5 + 0.5 * dot(n, key);
            float spec = pow(max(dot(reflect(dir, n), key), 0.0), 24.0);
            float fre = pow(1.0 - ndv, 3.0);
            float ao = clamp(1.0 - 0.7 * used / float(MB_STEPS), 0.3, 1.0);
            vec3 bent = ink(0.55 + 0.25 * n.y + 0.2 * n.x) * 0.45;
            if (what < 0.5) {
                float k = f.z;
                // Round the slice stand the twelve notes; the hue goes round with them, so no two holes are a pair.
                float hand = atan(local.z, local.x) / (2.0 * MB_PI);
                float at = fract(hand + 0.13 * k) * 12.0;
                float note = mix(sndChroma(floor(at)), sndChroma(floor(at) + 1.0), smoothstep(0.2, 0.8, fract(at)));
                float round_ = 0.17 * sin(2.0 * MB_PI * hand + k) + 0.09 * sin(4.0 * MB_PI * hand - 1.7 * k);
                float tr = clamp(f.x, 0.0, 1.6);
                vec3 own = ink(0.13 * k + 0.32 * tr + round_);
                vec3 two = ink(0.13 * k + 0.45 + 0.20 * flat_.y + 1.6 * round_);
                // The cut face: the orbit in rings of enamel, each hole edged with light.
                float band = 0.5 + 0.5 * cos(tr * 26.0 - 0.7 * gStirB);
                float soft = smoothstep(0.35, 0.05, gPx * 40.0);
                // Which way the orbit pointed in the end: three leaves round, two strands.
                float cf = left.x / sqrt(dot(left, left) + 1e-6);
                float leaf = 0.5 + 0.5 * sin(3.0 * cf * (1.33 * cf * cf - 1.0) + 9.0 * tr - gStirA * 0.6);
                vec3 enamel = mix(own, two, smoothstep(0.35, 0.65, mix(0.5, band, 0.6 * soft)));
                enamel = mix(enamel, ink(0.13 * k + 0.72 + 0.1 * tr) * 0.75, smoothstep(0.55, 0.75, leaf) * 0.75);
                // A hole not yet cut through is a well of dark glass.
                enamel *= 0.10 + 0.90 * smoothstep(0.06, 0.42, tr);
                // Its flank: threads laid both ways round, a net of white over lozenges of colour.
                float laid = hand * 28.0 * MB_PI;
                float up = local.y * 34.0 + 0.8 * gStirB;
                float w1 = cos(laid + up);
                float w2 = cos(laid - up);
                float net = smoothstep(0.80, 0.97, max(w1, w2)) * soft;
                vec3 flank = mix(own, two, smoothstep(-0.15, 0.15, w1 * w2)) * (0.45 + 0.35 * cf * cf);
                flank = mix(flank, mix(two, vec3(1.0, 0.95, 0.85), 0.55), net * 0.9);
                enamel = mix(flank, enamel, flat_.x);
                float line_ = smoothstep(0.0095 + gPx, 0.002, f.y) * smoothstep(0.0, 0.0012, f.y);
                col = enamel * (0.25 + 0.70 * dif) * mix(0.75, 1.0, flat_.x) + bent * 0.35;
                col += own * (0.10 + 1.0 * note * note) * gFire * 0.7 * (0.35 + 0.65 * leaf);
                col += mix(two, vec3(1.0, 0.92, 0.75), 0.25) * line_ * (0.45 + 0.9 * gHat + 0.4 * gTreb) * gFire;
                col += two * fre * 0.6;
                col += spec * mix(0.45, 0.10, flat_.x);
            } else {
                float set = floor(f.z + 0.05);
                vec3 thread = set < 0.5 ? mix(vec3(0.95, 0.92, 0.86), ink(0.3 + 2.0 * f.x), smoothstep(0.15, 0.45, abs(f.x))) : ink(0.62 + 0.5 * f.x);
                col = thread * (0.30 + 0.70 * dif) + bent * 0.2 + spec * 0.6;
                float run = 0.5 + 0.5 * cos(f.y * 9.0 / gR - 2.0 * gStirA + 6.0 * f.x);
                col += thread * pow(run, 6.0) * (0.25 + 0.9 * gHat) * gFire;
            }
            col *= ao;
            col += ink(0.02 + 0.1 * length(q)) * wave * 0.9;
            // Smoke: deep in the marble the melt closes over things.
            float depth = 1.0 - exp(-(gDrop > 0.0 ? 0.22 : 0.10) * t * t);
            depth *= mix(0.4, 0.95, gDrop);
            col *= 1.0 - depth;
            gAsk[0] = vec4(dir, depth * 0.9);
        } else {
            vec3 o2 = dir;
            if (outside) o2 = glassRefract(dir, -(p + dir * chord) / gR, ior);
            gAsk[0] = vec4(normalize(o2), 0.95);
            col = ink(0.5) * wave * 0.25;
        }
        col += (glow.x * vec3(0.32, 0.35, 0.38) + glow.y * ink(0.08 * glow.z / max(glow.y, 1e-4))) * (0.55 + 1.6 * gBass * gPulse * 0.5) * gFire * 0.8;
        col = col * through + sheen;
        gAsk[0].w *= through;
    }
    if (cover < 1.0 || h.y < 0.0 || (outside && nd <= 0.0)) {
        // The very edge gives way to what is behind it.
        col = h.y < 0.0 ? col : col * cover;
        gAsk[0] = h.y < 0.0 || cover < 0.5 ? vec4(rd, h.y < 0.0 ? 1.0 : 1.0 - cover) : gAsk[0] * vec4(1.0, 1.0, 1.0, cover);
        gAsk[1].w *= cover;
    }
    // A soft shadow of light round the great marble.
    if (!outside && h.y < 0.0) {
        float b = length(ro + rd * max(-dot(ro, rd), 0.0)) - gR;
        col += ink(0.35) * exp(-7.0 * b) * 0.35 * gFire + ink(0.1) * exp(-26.0 * b) * 0.4;
    }

    // ---- the small ones, in the eye's own space
    if (gDrop < 0.999) {
        float go = 1.0 - gDrop;
        float near = h.x > 0.0 ? h.x : 1e4;
        float who = -1.0;
        vec4 ball = vec4(0.0);
        for (int i = min(int(uLife), 0); i < 5; i++) {
            float fi = float(i);
            if (i > 2 && fi - 2.0 > 2.0 * uSpawn + 0.001) break;
            float a = 0.42 * gBars * (i == 1 ? -0.7 : 1.0) + 2.1 * fi + 0.10 * gStirA;
            float rad = 1.35 + 0.22 * fi + 0.5 * c2 + 2.5 * gDrop;
            vec3 c = vec3(cos(a) * rad * mix(0.62, 1.0, narrow), (0.75 - 0.35 * fi) * mix(1.5, 1.0, narrow) + 0.25 * sin(a * 1.3 + fi), sin(a) * rad * 0.8);
            if (i == 0) c = vec3(-0.62 * narrow + 0.25 * sin(a), -0.72 * mix(1.35, 1.0, narrow) + 0.10 * cos(a), -1.25);
            float r = (i == 0 ? 0.26 : 0.17 + 0.05 * mod(fi * 1.7, 2.0)) * (1.0 + 0.05 * gBass * gPulse) * (i > 2 ? clamp(2.0 * uSpawn - fi + 3.0, 0.0, 1.0) : 1.0) * go;
            vec3 oc = roV - c;
            float b = dot(oc, rdV);
            float disc = b * b - dot(oc, oc) + r * r;
            if (disc < 0.0 || r < 0.01) continue;
            float at = -b - sqrt(disc);
            if (at > 0.0 && at < near) {
                near = at;
                who = fi;
                ball = vec4(c, r);
            }
        }
        if (who > -0.5) {
            gPx = px * near;
            vec4 s = small(rdV, (roV + rdV * near - ball.xyz) / ball.w, ball.w, who);
            col = col * (1.0 - s.a) + s.rgb * s.a;
            gAsk[0].w *= 1.0 - s.a;
            gAsk[1].w *= 1.0 - s.a;
        }
    }
    for (int i = min(int(uLife), 0); i < 4; i++) {
        if (gAsk[i].w > 0.015) col += melt(gAsk[i].xyz, i == 0 ? ring : 0.0) * gAsk[i].w;
    }

    col *= 0.86 + 0.14 * (1.0 - smoothstep(0.5, 2.1, length(uv)));
    col = col * (1.18 + 0.12 * col) / (1.0 + 0.42 * col);
    fragColor = vec4(grade(col), 1.0);
}
