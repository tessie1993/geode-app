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

// Glass Drops: three liquids that will not mix, thrown up in one splash.
//
// Fractal family: Newton's method for the three roots of a cubic. Every point of the plane falls to one of the roots, and
// near a root the method is a plain squaring: so round each root lie rings, each with twice the drops of the last, and at
// every pinch between two countries the whole of it again, smaller.
//
// Those are the drops: one in the middle of each country, rings of ever finer ones round it, and the same at every pinch.
// The net of them is not flat: it is stretched over the shape a soap film takes between two rings, a waist with a trumpet
// above and one below. The rings move inward, and on the way every drop runs together with its neighbour, two and two,
// for ever. The three roots wander, so the countries change shape. Big loose drops sink into the net and tear out of it
// again. Behind it hangs the same fractal as neon; a drop near the eye carries a foam of small ones. On the drop the film
// goes over into the one shape it can be bent to without being stretched: the waist tears open into a spiral stair
// without end, and we go down it.
//
// ---- audio ------------------------------------------------------------------
//
//   bass     swells the drops until neighbours run together
//   kick     a wave runs out from the waist through the net, up and down, and lights it as it goes
//   snare    strikes one of the roots: its drops jerk and settle
//   mids     lead the roots about
//   hats     glints on the drops
//   notes    each ring of the net has its note and glows with it
//   treble   the neon behind burns finer
//   build    a stage a bar: the waist draws in, the drops let go of each other, the net billows into petals, the waist
//            begins to turn; and on round, for as long as the build lasts
//   drop     the net tears open into the spiral stair
//   bars     every bar the eye takes a step round and the net a turn
//
// ---- the six knobs ----------------------------------------------------------
//
//   0 PULSE    Splash         how hard kick, bass and snare strike the liquid
//   1 TEXTURE  Droplets       a few fat drops .. drops down to spray
//   2 FLOW     Wander         the roots hold still .. the drops never stop changing hands
//   3 TONE     Dye            clear water .. deep dyed glass
//   4 BUILD    Belly          flat lenses, wide apart .. round and running into each other
//   5 SPACE    Nearness       the whole splash .. right up against the net
//
// Complexity (uMorph) and Fractal add spray; Chaos (uWarp, uTurbulence) billows the net; Energy (uIntensity) scales the
// reactions; Spawn throws up more loose drops, Front layer swells them, Back layer deepens the neon, Life sets small
// worlds of the same in the air. No clock runs without sound.
//
// Newton's method, the catenoid and the helicoid are public mathematics; the code is this file's own. Cost: at most 96
// looks at the net, each at most 11 rounds of the method.

#define DR_STEPS 96
#define DR_LOOSE 6
#define DR_PI 3.14159265
/** A ring's width and a pair of drops round it, in logarithms; the drop in the middle. */
#define DR_RING 1.1
#define DR_PAIR 2.0943951
#define DR_POOL 0.094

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
float gPx;

float gWaist;      // half the width of the waist
float gTear;       // how far the film has gone over into the stair
float gTurn;
float gLift;       // where along the film the fractal's middle lies
float gFold;       // how many times round
float gBelly;      // how round the drops are
float gFill;       // how nearly they touch
float gMost;       // no drop is larger than this
vec3 gEye;         // near the eye they are small, so that none hangs before it like a plate
float gRim;        // towards the rims the drops dwindle to spray
float gFlow;       // how far the rings have moved in
float gPetal;
float gRounds;
float gWave;       // where the kick's wave has got to
vec2 gRoot[3];
vec2 gLead[3];     // near a root the method squares: by this much
vec3 gLead2;       // squared
vec4 gLoose[DR_LOOSE];
float gMany;
float gMeets;      // how many of the loose drops, from the last, this leg of the ray comes near

// what the last newton() and map() found
float gOwner;      // whose drop
float gDeep;       // 0 at its border, 1 in its middle
vec2 gAim;         // the way z lies from the root at the end
float gLate;       // after how many rounds
float gRing;       // which ring, which drop of it
float gThick;
float gAlong;      // how far along the film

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

vec2 mul(vec2 a, vec2 b) {
    return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x);
}

vec2 over(vec2 a, vec2 b) {
    return vec2(a.x * b.x + a.y * b.y, a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-12);
}

/**
 * How far a point is from the nearest drop: z on the film, `off` above it. Newton's method for (z-a)(z-b)(z-c); near a
 * root it is a plain squaring, w -> w^2, so round each root lie rings, each ring one squaring from the next, and what has
 * n drops in one ring has 2n in the ring outside it. With gFlow all rings move in by one: every drop runs together with
 * its neighbour on the way, and at the end the picture is the first one again.
 */
float newton(vec2 z, float off) {
    float slope2 = 1.0;     // squared, as all lengths are until the ring is found
    float near = 0.0;
    float big = DR_RING * exp2(gFlow);
    float stop = exp(-big), stop2 = stop * stop;
    float size = 0.25 * length(z);
    gLate = gRounds;
    gDeep = 0.0;
    gRing = 9.0;
    for (int i = min(int(uLife), 0); i < 13; i++) {
        vec2 a = z - gRoot[0];
        vec2 b = z - gRoot[1];
        vec2 c = z - gRoot[2];
        float aa = dot(a, a);
        float bb = dot(b, b);
        float cc = dot(c, c);
        int k = aa < bb ? (aa < cc ? 0 : 2) : (bb < cc ? 1 : 2);
        float r2 = k == 0 ? aa * gLead2.x : k == 1 ? bb * gLead2.y : cc * gLead2.z;
        if (r2 < stop2) {
            vec2 w = mul(gLead[k], k == 0 ? a : k == 1 ? b : c);
            float r = max(sqrt(r2), 1e-6), slope = sqrt(slope2);
            // On the ring: how far along, how far round, in units of its own drops.
            float lens = 1.0 / max(length(gLead[k]) * slope, 1e-9);
            float unit = r * lens;
            float o = off / (unit * gBelly);
            float turn = atan(w.y, w.x) / DR_PAIR;
            float cell = floor(turn);
            vec2 q = vec2(log(r) + 1.5 * big, (turn - cell - 0.5) * DR_PAIR);
            float apart = 0.25 * DR_PAIR * (1.0 - gFlow);
            float fat = 0.5 * DR_RING * gFill * gRim * exp2(gFlow);
            fat = min(fat, gMost / unit);
            q.y = sqrt(q.y * q.y + 0.004) - apart;
            float d = length(vec3(q, o)) - fat;
            // The next ring's and the next cell's drops may be nearer than this one's: no further than just over the wall.
            float wall = min(0.5 * big - abs(q.x), 0.5 * DR_PAIR * (1.0 - 2.0 * abs(turn - cell - 0.5)));
            d = min(d, max(length(vec2(max(wall, 0.0), o)) - 0.35 * fat, 0.12)) * unit;
            gOwner = float(k);
            gLate = float(i);
            gRing = near + 0.31 * cell;
            gDeep = clamp(1.0 - length(q) / fat, 0.0, 1.0);
            gAim = q / fat;
            size = fat * unit;
            if (near < 0.5) {
                // In the middle of all the rings lies one drop, and takes in what comes.
                float m = min(DR_POOL * lens * gRim, gMost);
                float e = length(vec2(r * lens, off / gBelly)) - m;
                float h = max(0.35 * m - abs(d - e), 0.0);
                if (e < d) {
                    gRing = 0.0;
                    gDeep = clamp(1.0 - r / DR_POOL, 0.0, 1.0);
                    gAim = w / DR_POOL;
                    size = m;
                }
                d = min(d, e) - h * h / (1.4 * m);
            }
            gThick = size * gBelly;
            return d * min(gBelly, 1.0);
        }
        if (float(i) >= gRounds) break;
        near = r2 < 0.7225 ? near + 1.0 : 0.0;
        // One round: z - p / p', and its slope p p'' / p'^2.
        vec2 ab = mul(a, b);
        vec2 p = mul(ab, c);
        vec2 p1 = ab + mul(c, a + b);
        vec2 p2 = 2.0 * (a + b + c);
        float down = 1.0 / max(dot(p1, p1), 1e-12);
        z -= vec2(dot(p, p1), p.y * p1.x - p.x * p1.y) * down;
        slope2 = clamp(slope2 * dot(p, p) * dot(p2, p2) * down * down, 1e-18, 1e24);
    }
    gThick = 0.0;
    return size + abs(off);
}

float map(vec3 p) {
    float r = max(length(p.xz), 1e-3);
    float an = atan(p.z, p.x);
    // The film between two rings: waist and trumpets. Straight up it, v; round it, the angle.
    float v0 = p.y / gWaist;
    float rr = r / (1.0 + gPetal * sin(3.0 * an + 0.7 * clamp(v0, -2.0, 2.0) + 0.23 * gStirA) * smoothstep(0.0, 1.5, abs(v0)));
    float v = (v0 < 0.0 ? -1.0 : 1.0) * min(abs(v0), acosh(max(rr / gWaist, 1.0) + 0.02));
    float ch = 1.0;
    float sh = 0.0;
    for (int i = min(int(uLife), 0); i < 4; i++) {
        // The foot of the way from p down to the film.
        float ex = 0.5 * exp(v), en = 0.25 / ex;
        ch = ex + en;
        sh = ex - en;
        if (i == 3) break;
        float move = ((rr / gWaist - ch) * sh + v0 - v) / (ch * ch);
        if (abs(move) < 2e-4) break;
        v += move;
    }
    float off = (rr - gWaist * ch) / ch - (p.y - gWaist * v) * sh / ch;
    float unit = gWaist * ch;
    float turn = an;
    float half_ = 1e3;
    if (gTear > 0.0) {
        // The stair: two ramps wound about each other, the film's other half.
        float k = floor((p.y / gWaist - an) / DR_PI + 0.5);
        float hv = asinh(r / gWaist) * (mod(k, 2.0) < 0.5 ? 1.0 : -1.0);
        float hoff = (p.y - gWaist * (an + DR_PI * k)) * r / sqrt(r * r + gWaist * gWaist);
        off = mix(off, hoff, gTear);
        // Half way to the next ramp, which may be nearer from there.
        half_ = (0.5 * DR_PI * gWaist - abs(p.y - gWaist * (an + DR_PI * k))) * r / sqrt(r * r + gWaist * gWaist);
        v = mix(v, hv, gTear);
        unit = mix(unit, sqrt(r * r + gWaist * gWaist), gTear);
        turn += DR_PI * k * gTear;
    }
    gAlong = v;
    gRim = 1.0 - 0.94 * smoothstep(1.35 + 0.9 * gTear, 2.3 + 1.1 * gTear, abs(v));
    float wave = abs(v) - gWave;
    off -= 0.10 * unit * exp(-5.0 * wave * wave) * smoothstep(0.02, 0.35, gKick) * gPulse;
    float d = abs(off) - (0.62 - 0.26 * gTear) * unit * max(gBelly, 0.6) / gFold;
    gThick = 0.0;
    if (d < 0.06) {
        float m = exp(clamp((mix(v, abs(v) - 1.35, gTear) + gLift) * gFold, -7.0, 7.0));
        float ph = (turn + gTurn) * gFold;
        float per = unit / (m * gFold);
        // Half torn, the two ways up work against each other, and the drops would swell to plates.
        float steep = 1.0 + 10.0 * gTear * (1.0 - gTear);
        gMost = clamp(0.15 * length(p - gEye) - 0.02, 0.004, 0.30 * (1.0 - 2.6 * gTear * (1.0 - gTear))) / per;
        d = newton(m * vec2(cos(ph), sin(ph)), off * steep / per) * per / sqrt(steep);
        gThick *= per;
        d *= d > 0.0 ? 0.70 : 1.0;
    }
    d = min(d, max(half_, 0.0) + 0.05);
    // Loose drops run into the net, and out of it.
    for (int j = min(int(uLife), 0); j < DR_LOOSE; j++) {
        if (float(j) >= gMeets) break;
        vec4 b = gLoose[j];
        float e = length(p - b.xyz) - b.w;
        float soft = clamp(0.7 * b.w, 0.001, 0.10);
        float h = max(soft - abs(d - e), 0.0);
        if (e < d) {
            gOwner = mod(float(j), 3.0);
            gThick = b.w;
            gDeep = 0.5;
            gRing = 0.0;
            gLate = 1.0;
        }
        d = min(d, e) - h * h * 0.25 / soft;
    }
    return d;
}

/** The same fractal behind it all, as neon: lit borders, and in every country the lines that run to its middle. */
vec3 neon(vec3 d) {
    vec2 z = vec2(d.x + 0.35 * sin(2.0 * d.y + 0.11 * gStirA), d.z + 0.35 * sin(2.3 * d.x - 0.09 * gStirB)) * 1.25 / (1.12 - 0.86 * d.y);
    float c = cos(0.19 * gBars + 0.03 * gStirB);
    float s = sin(0.19 * gBars + 0.03 * gStirB);
    z = mat2(c, s, -s, c) * z;
    gRim = 1.0;
    gMost = 1e6;
    gRounds = 11.5;
    float far = abs(newton(z, 0.0)) / (0.35 + length(z));
    float edge = 0.0035 / (0.0035 + far * far * 6.0 + 0.10 * far);
    float ring = 0.5 + 0.5 * cos(12.0 * gDeep - 0.6 * gStirB);
    float hue = 0.10 * gOwner + 0.02 * gRing + 0.12 * d.y + 0.5;
    vec3 col = ink(hue) * (0.015 + 0.05 * gDeep + 0.05 * ring * ring * ring * gDeep) + ink(hue + 0.4) * max(gAim.y, 0.0) * 0.05;
    col += ink(hue + 0.18) * edge * (0.26 + 0.34 * gTreb) * (1.0 + 0.6 * uBackLayer);
    return col;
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
    gHue = 0.012 * uSoundTimeSped.y + 0.065 * gBars + 0.23 * SND_SECTION_GLIDE + 0.30 * gDrop + 0.40 * (k3 - 0.5);
    inkSetup();

    // ---- the roots, and what stands near them
    float roam = 0.12 + 0.62 * k2;
    for (int j = 0; j < 3; j++) {
        float f = float(j);
        float a = 2.0943951 * f + roam * 0.75 * sin(0.9 * gBars + 2.3 * f + 0.21 * gStirA * k2 * 2.0);
        float m = 1.0 + roam * 0.55 * sin(1.3 * gBars * (0.5 + k2) + 1.7 * f + 0.17 * gStirB) + 0.08 * gMid * sin(f + gStirB);
        if (j == int(mod(SND_BAR_COUNT, 3.0))) m += 0.40 * gSnare * gPulse;
        gRoot[j] = m * vec2(cos(a), sin(a));
    }
    for (int j = 0; j < 3; j++) {
        vec2 a = gRoot[j];
        vec2 b = gRoot[j == 2 ? 0 : j + 1];
        vec2 c = gRoot[j == 0 ? 2 : j - 1];
        gLead[j] = over(2.0 * a - b - c, mul(a - b, a - c));
        gLead2[j] = dot(gLead[j], gLead[j]);
    }

    // ---- the net
    gRounds = clamp(2.0 + 7.0 * k1 + 1.5 * glassComplexity() + clamp(uFractal, 0.0, 1.0), 2.0, uSteps < 70.0 ? 6.0 : 10.0);
    gTear = gDrop;
    gWaist = mix((0.50 + 0.10 * sin(0.8 * gBars)) * (1.0 - 0.45 * c1 + 0.20 * c3), 0.62, gDrop);
    gTurn = 0.45 * gBars + 0.06 * gStirB + 1.2 * more;
    gLift = 0.75 * sin(0.7 * gBars + 0.4) + 0.12 * sin(0.3 * gStirA);
    gFold = 1.0;
    gBelly = mix(0.35, 1.75, k4) * (1.0 + 0.20 * gBass * gPulse);
    gFill = (0.80 + 0.24 * k4 + 0.10 * gBass * gPulse) * (1.0 - 0.30 * c2 * (1.0 - 0.6 * c4));
    // With each bar the drops run a step further together, two and two, and slowly between.
    gFlow = fract(k2 * (gBars * 1.0 + 0.10 * gStirA) + 0.05 * gStirB);
    gPetal = 0.10 + 0.10 * gChaos + 0.22 * c3 + 0.05 * gSnare * gPulse;
    gWave = 3.2 * (1.0 - gKick);

    // ---- loose drops
    gMany = 3.0 + 3.0 * clamp(uSpawn, 0.0, 1.0);
    for (int j = min(int(uLife), 0); j < DR_LOOSE; j++) {
        float f = float(j);
        float a = 2.3 * f + 0.6 * gBars + 0.10 * gStirB;
        float y = 1.15 * sin(0.47 * gStirA * (0.5 + k2) + 2.1 * f + 0.5 * gBars);
        float r = mix(gWaist * cosh(min(abs(y) / gWaist, 2.2)), 1.5, gDrop) + 0.42 * sin(0.9 * gBars + 1.9 * f + 0.2 * gStirA);
        float big = (0.17 + 0.07 * sin(f * 2.7)) * (1.0 + 0.5 * uFrontLayer) * clamp(gMany - f, 0.0, 1.0);
        gLoose[j] = vec4(r * cos(a), y, r * sin(a), big);
    }

    // ---- the eye
    float narrow = min(uSceneView.x, 1.0);
    float dist = (2.60 + 0.60 * sin(1.9 * gBars + 0.2) - 0.25 * c2) * (1.0 - 0.24 * c1 * (1.0 - 0.5 * c3)) * exp2(1.4 * (0.5 - k5)) * (1.0 - 0.25 * uCamDolly);
    dist /= mix(0.75, 1.0, smoothstep(0.45, 1.0, narrow));
    float yaw = 0.44 * gBars + 0.05 * gStirB;
    // Now level with the waist, now looking down into the trumpet.
    float high = 0.50 * sin(1.7 * gBars + 0.9) + 0.35 * c1;
    vec3 ro = dist * vec3(sin(yaw) * cos(high), sin(high), -cos(yaw) * cos(high));
    vec3 ta = vec3(0.25 * sin(2.1 * gBars), 0.10 * sin(1.3 * gBars), 0.0);
    // On the stair: between two ramps, looking down along them.
    float go = -(0.62 * in_ + 0.35 * ease);
    float rad = 1.45 * exp2(0.7 * (0.5 - k5));
    vec3 roS = vec3(rad * cos(go), gWaist * (go + 0.5 * DR_PI), rad * sin(go));
    float look = go - 0.95;
    vec3 taS = vec3(0.75 * rad * cos(look), gWaist * (look + 0.42 * DR_PI), 0.75 * rad * sin(look));
    ro = mix(ro, roS, gDrop);
    ta = mix(ta, taS, gDrop);
    for (int j = min(int(uLife), 0); j < DR_LOOSE; j++) gLoose[j].xyz += (taS - 0.2 * roS) * gDrop;
    gEye = ro;
    for (int j = min(int(uLife), 0); j < DR_LOOSE; j++) gLoose[j].w = min(gLoose[j].w, max(0.12 * length(gLoose[j].xyz - ro) - 0.02, 0.002));
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float bank = 0.40 * sin(1.1 * gBars + 0.5);
    vec3 r1 = cos(bank) * rt + sin(bank) * up;
    up = cos(bank) * up - sin(bank) * rt;
    rt = r1;
    vec3 lens = uCamBasis * vec3(uv, uCamFocal * mix(1.0, 0.70, gDrop));
    vec3 rd = normalize(rt * lens.x + up * lens.y + fw * lens.z);
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));
    vec3 key = normalize(rt * -0.45 + up * 0.75 - fw * 0.48);

    // ---- through the net, drop after drop
    vec3 col = vec3(0.0);
    vec3 thru = vec3(1.0);
    float t = max(dist - 3.2, 0.0) * (1.0 - gDrop) + 0.05;
    float gone = 0.0;
    float end = mix(dist + 3.4, 9.0, gDrop);
    int tap = -1;
    int hits = 0;
    bool inside = false;
    vec3 n = vec3(0.0);
    vec3 at = ro;
    vec4 kept = vec4(0.0);
    float along = 0.0;
    bool turned = true;
    for (int i = min(int(uLife), 0); i < DR_STEPS; i++) {
        if (turned) {
            // Which loose drops can this leg of the ray come near at all?
            turned = false;
            gMeets = 0.0;
            for (int j = 0; j < DR_LOOSE; j++) {
                if (float(j) >= gMany) break;
                vec3 q = gLoose[j].xyz - ro;
                q -= rd * max(dot(q, rd), 0.0);
                float room = gLoose[j].w + min(0.7 * gLoose[j].w, 0.10) + 0.02;
                if (dot(q, q) < room * room) gMeets = float(j + 1);
            }
        }
        if (t + gone > end || hits > 2 || float(i) > uSteps) break;
        vec3 e = tap < 0 ? vec3(0.0) : tap == 0 ? vec3(1.0, -1.0, -1.0) : tap == 1 ? vec3(-1.0, -1.0, 1.0) : tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
        gPx = px * (t + gone);
        float eps = 0.0010 + 0.7 * gPx;
        vec3 x = tap < 0 ? ro + rd * t : at + e * eps;
        float d = map(x);
        if (tap < 0) {
            if (inside) {
                // Out of the far side before looking for the next.
                if (d > 1.5 * eps) inside = false;
                t += max(abs(d), 1.5 * eps);
                continue;
            }
            if (d > eps) {
                t += min(d, 0.45);
                continue;
            }
            at = x;
            n = vec3(0.0);
            tap = 0;
            kept = vec4(gOwner, gDeep, gThick, gRing);
            along = gAlong;
            continue;
        }
        n += e * d;
        tap++;
        if (tap < 4) continue;
        tap = -1;
        hits++;
        n = normalize(n);
        float nd = max(-dot(n, rd), 0.0);
        float edge = 1.0 - nd;
        float fr = 0.03 + 0.97 * edge * edge * edge * edge * edge;
        vec3 rf = reflect(rd, n);
        float hue = 0.16 * kept.x + 0.03 * kept.w + 0.07 * along;
        vec3 dye = ink(hue);
        // A window above, a warm floor below: enough of a room for a drop to look wet.
        float win = smoothstep(0.955, 0.975, dot(rf, key));
        float low = pow(max(dot(rf, -up), 0.0), 3.0);
        vec3 c = win * vec3(1.3, 1.27, 1.2) * (0.55 + 0.9 * gHat) + ink(hue + 0.45) * low * 0.35;
        // Light gathers on the side away from the lamp.
        float focus = pow(max(dot(n, -key), 0.0), 2.0) + 0.6 * pow(max(dot(refract(rd, n, 0.75), -key), 0.0), 6.0);
        float ringNote = sndChroma(mod(floor(3.0 * along + 24.0), 12.0));
        c += mix(vec3(dot(dye, vec3(0.33))), dye, min(2.0 * k3, 1.0)) * (0.4 + 1.2 * k3) * (0.03 + 0.45 * focus + 0.8 * ringNote * ringNote * (0.3 + 0.7 * nd));
        c += ink(hue + 0.18) * edge * edge * edge * (0.45 + 0.4 * gBass);
        float wave = abs(along) - gWave;
        c += ink(hue + 0.5) * exp(-7.0 * wave * wave) * smoothstep(0.02, 0.35, gKick) * gPulse * 0.55;
        // A drop that looms large carries small ones: circles within circles, seen through its face.
        float looms = smoothstep(0.05, 0.16, kept.z / (t + gone));
        if (looms > 0.0) {
            vec2 q = vec2(dot(n, rt), dot(n, up)) * (1.1 + 0.5 * edge) + 0.05 * vec2(sin(0.31 * gStirA), cos(0.27 * gStirB)) + 0.37 * kept.w;
            float sc = 1.0;
            float trap = 1e3;
            float late = 0.0;
            for (int j = min(int(uLife), 0); j < 5; j++) {
                q = 2.0 * fract(0.5 * q + 0.5) - 1.0;
                float q2 = max(dot(q, q), 1e-3);
                if (q2 < trap) {
                    trap = q2;
                    late = float(j);
                }
                float k = 1.12 / q2;
                q *= k;
                sc *= k;
            }
            float wall = 0.25 * abs(q.y) / sc;
            float fine = 1.4 * px / max(kept.z / (t + gone), 0.02);
            float rim = 0.010 / (0.010 + wall) * smoothstep(0.5, 0.05, fine);
            float ball = 1.0 - min(trap, 1.0);
            c *= 1.0 - 0.72 * looms;
            c += looms * nd * (ink(hue + 0.22 + 0.13 * late) * (0.75 * rim + 0.30 * ball * ball) + ink(hue + 0.5) * rim * ringNote * 0.5);
        }
        float haze = exp(-0.018 * (t + gone) * (t + gone) * (1.0 + gDrop));
        col += thru * c * haze;
        // Through it: dyed by how thick it is, and bent as by a lens.
        float deep = clamp(2.0 * kept.z * (0.3 + 0.7 * nd), 0.0, 1.0);
        vec3 stain = mix(vec3(1.0), clamp(dye * 1.6 + 0.04, 0.0, 1.0), clamp(k3 * (0.6 + 0.8 * k3) * (0.65 + 3.2 * deep), 0.0, 0.96) * (1.0 - 0.65 * looms));
        thru *= stain * (1.0 - fr) * 0.94;
        vec3 bent = normalize(rd - n * (0.18 + 0.55 * nd * edge * 2.0));
        if (max(thru.r, max(thru.g, thru.b)) < 0.06) { thru = vec3(0.0); break; }
        gone += t;
        ro = at;
        rd = bent;
        t = max(1.4 * kept.z * nd, 2.5 * eps);
        inside = true;
        turned = true;
    }
    if (thru.r + thru.g + thru.b > 0.0) col += thru * neon(rd);

    col *= 0.86 + 0.14 * (1.0 - smoothstep(0.5, 2.1, length(uv)));
    col = col * (1.45 + 0.12 * col) / (1.0 + 0.46 * col);
    fragColor = vec4(grade(col), 1.0);
}
