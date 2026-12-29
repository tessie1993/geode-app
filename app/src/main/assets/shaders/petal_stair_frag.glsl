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

// Petal Stair: a rose that is one single petal. Follow it round its middle and you are on the next floor.
//
// Fractal family: Riemann surfaces, the shape of functions with more than one answer. Over every place of the plane the fourth
// root has four values, and they are four sheets of one surface; go round the middle and you pass from each to the next. The
// function here is the root of a product, z (1 - z^5/a) (1 - z^5/b) .., and wherever that is nothing the sheets wind together:
// a rose, and round it five, and round those five more, each as large as its neighbours let it be. With the logarithm in place
// of the root the sheets never come back: a stair without end. On its steps lie rows of petals, and on those finer rows.
//
// Music: bass - the cups open and close; kick - a light runs out from every middle along the petals; snare - the rims curl;
// mids - the light behind it all; treble and hats - veins and rims glint; notes - each petal has one and glows with it; pitch -
// the height of the lamp; bar - the sheets move up a place, the outer petals turn in and the inner out; build - a new ring of
// roses comes in from far away each bar; drop - the root becomes the logarithm and we climb round and round between the
// floors; section - the hues.
//
// Knobs: 0 PULSE how far the beat opens and lights it; 1 TEXTURE broad plain petals .. many, frilled and veined; 2 FLOW how fast
// it turns and we climb; 3 TONE the hues, pearl or deep; 4 BUILD flat water lilies .. tall cups; 5 SPACE close .. far.
// Morph moves the rings of roses, Warp twists them, Formula closes the cups, Turbulence stirs the light, Spawn and Fractal
// bring more roses, Front layer the size of the petals, Back layer the flowers that hang over us, Soft shadows the dark between.
// Written from scratch.

#define PS_TAU 6.2831853
#define PS_PI 3.14159265
#define PS_STEPS 84
#define PS_SHEETS 4
#define PS_RINGS 3
#define PS_INKS 12

vec3 gInk[PS_INKS];
vec2 gRing[PS_RINGS];   // one over the fifth power of where a ring of roses stands
float gPhase;       // the sheets move up through the flower
float gTall;        // how high it stands
float gSize;        // how far a petal reaches from its middle
float gCup;         // how much the petals turn up
float gWider;       // and how much further when they all open
float gFrill;       // how much their rims wave
float gMany;        // petals to a turn, times four
float gFloor;       // the logarithm's rise, for one radian
float gStair;       // 0 the root .. 1 the logarithm
float gClimbed;     // how far up it we are, in radians
float gStepsRound;  // how many steps to a turn
float gFlow, gStir;

// What the last map() found: which way round, how near the rim, how far out from the middle, and the logarithm there.
float gHole;        // how far from the inner edge of a step
float gWay, gRim, gOut_, gKind;   // kind: 0 petal, 1 bud, 2 water
vec2 gLog;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 cmul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 cdiv(vec2 a, vec2 b) { return vec2(a.x * b.x + a.y * b.y, a.y * b.x - a.x * b.y) / max(dot(b, b), 1.0e-9); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The product at z: xy its logarithm (size, angle), z how far it is to the nearest middle. */
vec3 product(vec2 z) {
    vec2 z2 = cmul(z, z), z4 = cmul(z2, z2), z5 = cmul(z4, z);
    vec2 P = z;
    vec2 L = cdiv(vec2(1.0, 0.0), z);
    for (int j = 0; j < PS_RINGS; j++) {
        vec2 f = vec2(1.0, 0.0) - cmul(z5, gRing[j]);
        L -= cdiv(5.0 * cmul(z4, gRing[j]), f);
        P = cmul(P, f);
    }
    return vec3(0.5 * log(max(dot(P, P), 1.0e-12)), atan(P.y, P.x), 1.0 / max(length(L), 1.0e-3));
}

float map(vec3 p) {
    vec3 l = product(p.xz);
    float e = l.z;
    float s = e / (1.0 + 0.55 * e);
    gLog = l.xy;
    gOut_ = e;
    gKind = 0.0;
    float whole = floor(gMany), part = fract(gMany);
    float d = 1.0e3;
    float closing = 1.0 - smoothstep(0.0, 0.65, gStair);
    if (closing > 0.0) {
        for (int k = 0; k < PS_SHEETS; k++) {
            float way = l.y + PS_TAU * float(k);
            float x = way / float(PS_SHEETS) + gPhase;
            float up = sin(x);
            // The higher a sheet the nearer its petals stay to the middle, and the more they stand up.
            float petal = mix(abs(sin(0.125 * whole * way)), abs(sin(0.125 * (whole + 1.0) * way)), part);
            float R = closing * gSize * gWider * (0.95 - 0.52 * up) * (0.66 + 0.34 * sqrt(petal));
            float o = min(e / R, 1.1);
            float h = gTall * (sqrt(s) * (0.55 * up + 0.30) + gCup * s * s * (0.8 + 0.9 * up));
            h += gFrill * o * o * o * (sin(way * 6.0 + 2.0 * l.x) + 0.5 * sin(way * 13.0 - 3.0 * l.x));
            float g = gTall * (0.45 / sqrt(max(s, 0.02)) + 0.14 / sqrt(max(s, 0.02)) + 2.0 * gCup * s * 1.4) + 8.0 * gFrill * o * o / max(e, 0.1);
            // Where the ways round two middles meet, the lowest sheet closes and leaves no hole.
            float e2 = e * e * 0.75;
            float cut = mix(e, e / (1.0 + e2 * e2), smoothstep(-0.10, -0.55, up)) - R;
            float c = max(abs(p.y - h) / sqrt(1.0 + g * g) - 0.012 * max(1.0 - 0.6 * o, 0.3), cut * 0.45);
            if (c < d) { d = c; gWay = way; gRim = -cut; }
        }
    }
    if (closing > 0.0) {
        // In every middle a bud, and under them all the water.
        float bud = (length(vec2(e, 0.55 * (p.y - 0.10 * gTall))) - 0.085 * closing) * 0.8;
        if (bud < d) { d = bud; gKind = 1.0; gRim = 1.0; }
        float pond = (p.y + 0.30 * gTall + 0.02 * sin(9.0 * s - gFlow * 3.0) * smoothstep(0.0, 0.4, e) * smoothstep(1.1, 0.5, e)) * 0.8 + 12.0 * gStair;
        if (pond < d) { d = pond; gKind = 2.0; gRim = 1.0; }
    }
    if (gStair > 0.0) {
        // Each petal is a step, all but level, and the way goes from one up to the next.
        float bowl = 0.7 * gCup * s * s - 0.12;
        float f0 = (p.y - bowl) / gFloor + gClimbed;
        float first = floor((f0 - l.y) / PS_TAU);
        float opening = smoothstep(0.10, 0.90, gStair);
        for (int k = 0; k < 2; k++) {
            float way = l.y + PS_TAU * (first + float(k));
            float x = way * gStepsRound / PS_TAU;
            float petal = abs(sin(PS_PI * x));
            float full = pow(petal, 0.7);
            float R = 1.9 * gSize * (0.45 + 0.55 * full);
            float hole = 0.46 + 0.42 * (1.0 - full);
            float o = e / R;
            float h = gFloor * (mix(way, (floor(x) + 0.5) * PS_TAU / gStepsRound, 0.75 * smoothstep(0.0, 0.5, petal)) - gClimbed) + bowl - 0.10 * (1.0 - petal);
            h += gFrill * o * o * o * (sin(way * 6.0 + 2.0 * l.x) + 0.5 * sin(way * 13.0 - 3.0 * l.x));
            float g = (1.6 * gFloor + 0.05 * gStepsRound) / max(e, 0.05) + (1.4 * gCup * s / ((1.0 + 0.55 * e) * (1.0 + 0.55 * e)) + 3.0 * gFrill * o * o) * (1.0 + 2.6 * e * e) + 4.0 * gFrill * o * o / max(e, 0.1);
            // Between the middles e runs up steeply, and the outline swings in and out: both are divided out, for clean edges.
            float brim = mix(hole, R, opening);
            float swing = 0.35 * gStepsRound / max(e, 0.2) * pow(max(petal, 0.04), -0.3);
            float cutOut = (e - brim) * e / (max(brim, 0.2) * (1.0 + 3.0 * e * e)) / sqrt(1.0 + swing * swing);
            float cutIn = (hole - e) * 0.62 / sqrt(1.0 + 0.18 * swing * swing);
            float leaf = max(abs(p.y - h) / sqrt(1.0 + g * g) - 0.014 * (1.0 - 0.5 * o), max(cutOut, cutIn) * 0.8);
            if (leaf < d) { d = leaf; gWay = way; gRim = min(brim - e, e - hole); gHole = e - hole; gKind = 0.0; }
        }
        // Up through every other opening goes a lit stem, with a bud at each floor.
        float stem = (e - (0.040 + 0.045 * pow(0.5 + 0.5 * cos(f0 - l.y), 6.0)) * smoothstep(0.88, 1.0, gStair)) * 0.6 + 2.0 * smoothstep(0.75, 0.60, length(p.xz));
        if (stem < d) { d = stem; gKind = 1.0; gRim = 1.0; }
    }
    return d;
}

/** Rows of small petals laid over each other like tiles, n to a turn: x how near an edge, y how far up its petal, z which, w its midrib. */
vec4 rows(vec2 l, float n) {
    vec2 q = l * n / PS_TAU;
    float row = floor(q.x);
    vec2 u = vec2(q.x - row, fract(q.y + 0.5 * mod(row, 2.0)) - 0.5);
    float tip = 1.0 - 3.2 * u.y * u.y;
    float edge = abs(u.x - tip) * 0.6;
    float id = floor(q.y + 0.5 * mod(row, 2.0)) + 7.0 * row;
    if (u.x > tip) {
        // Past its tip we see the next row, that lies under it.
        id = floor(q.y + 0.5 * mod(row + 1.0, 2.0)) + 7.0 * (row + 1.0);
        u = vec2(u.x - 1.0, fract(q.y + 0.5 * mod(row + 1.0, 2.0)) - 0.5);
    }
    return vec4(edge, 0.5 + 0.5 * u.x, id, abs(u.y));
}

vec3 flow(vec3 d) {
    vec3 w = d * 1.5;
    for (int i = 0; i < 3; i++) w += gStir * sin(w.yzx * (1.3 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + gFlow * (i == 1 ? -1.0 : 1.0));
    float v = 0.33 * (w.x + w.y - 0.8 * w.z);
    float m = 0.5 + 0.5 * sin(2.7 * w.y + 1.9 * w.x);
    return vec3(v, m * m, w.z);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bars = SND_BAR_COUNT + smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    vec3 clock = uSoundTimeSped;
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float glide = SND_SECTION_GLIDE;

    float tone = 0.12 + 0.010 * clock.y + 0.27 * glide + 0.7 * (k3 - 0.5) + 0.05 * climb + 0.10 * drop;
    for (int i = 0; i < PS_INKS; i++) {
        float x = float(i) / float(PS_INKS);
        float t = tone + 0.16 * sin(PS_TAU * x) + 0.52 * smoothstep(0.32, 0.45, x) * smoothstep(0.75, 0.62, x);
        vec3 c = 0.5 + 0.5 * cos(PS_TAU * (vec3(0.0, 0.34, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.7), t);
    }
    gFlow = 0.35 * clock.y + 0.12 * clock.x;
    gStir = 0.30 + 0.55 * k2 + 0.12 * mids + 0.3 * neonChaos();
    gStair = drop;
    gPhase = 0.5 * bars + 0.10 * clock.x + 1.5 * (k2 - 0.5) * sin(0.6 * bars);
    gTall = mix(0.55, 1.75, k4) * (1.0 + 0.10 * (bass - 0.5) * pulse);
    gSize = 0.80 * (1.0 + 0.10 * sin(0.7 * bars)) * (1.0 + 0.2 * uFrontLayer);
    gWider = mix(0.70, 1.0, smoothstep(1.0, 2.4, climb));
    gTall *= 1.0 + 0.45 * smoothstep(2.4, 3.8, climb);
    gCup = 0.55 + 0.30 * sin(0.8 * bars + 1.0) + 0.35 * (bass - 0.5) * pulse + 0.5 * clamp(uFormula, 0.0, 1.0);
    gFrill = mix(0.0, 0.050, k1) * (1.0 + 0.8 * snare * pulse);
    gMany = mix(5.0, 13.0, k1);
    gStepsRound = mix(4.236, 6.236, k1);
    gClimbed = 2.2 * bars + 0.5 * clock.x;
    gFloor = mix(0.05, 0.14, k4);
    // The rings of roses: each comes in from far away to its place, and they turn against each other.
    float more_ = climb + 2.3 + uSpawn + uFractal + 3.0 * drop;
    for (int j = 0; j < PS_RINGS; j++) {
        float in_ = smoothstep(0.0, 1.0, (more_ - 1.1 * float(j)) / 1.4);
        float at_ = (1.42 + 0.14 * sin(0.6 * bars + float(j)) + 0.3 * neonForm()) * pow(1.72, float(j));
        float r = mix(at_ * 5.0, at_, in_);
        float a = (j % 2 == 0 ? 1.0 : -1.0) * (0.25 * bars + 0.10 * clock.y) + 2.0 * float(j) + neonFlow();
        gRing[j] = vec2(cos(a), -sin(a)) / pow(r, 5.0);
    }

    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float dist = mix(1.6, 4.8, k5) * mix(1.35, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.24 * sin(0.9 * bars)) * (1.0 - 0.25 * uCamDolly) + 0.45 * climb;
    float way = 0.45 * bars + 0.12 * clock.x;
    float tilt = 0.82 + 0.26 * sin(1.2 * bars + 0.6) + 0.05 * climb;
    vec3 ta = vec3(0.45 * cos(0.7 * bars), 0.35 * gTall, 0.45 * sin(0.7 * bars));
    vec3 ro = ta + dist * vec3(cos(way) * cos(tilt), sin(tilt), sin(way) * cos(tilt));
    // On the stair: up the open middle, looking up and round.
    float w = 0.55 * bars + 0.12 * clock.x;
    vec3 roS = vec3(0.20 * cos(0.8 * bars), 0.4, 0.20 * sin(0.8 * bars));
    float lean = 0.36 + 0.26 * sin(0.9 * bars + 0.5);
    vec3 fwS = vec3(cos(w) * sin(lean), cos(lean), sin(w) * sin(lean));
    vec3 fw = normalize(mix(normalize(ta - ro), fwS, drop));
    ro = mix(ro, roS, drop);
    float roll = 0.30 * sin(0.45 * bars) + 0.2 * drop * sin(0.8 * bars);
    vec3 rt = normalize(cross(mix(vec3(sin(roll), cos(roll), 0.0), vec3(-sin(w), 0.3, cos(w)), drop), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(1.0, 0.66, drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float gPx = 2.0 / (uResolution.y * focal);
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));

    float t = 0.02, reach = mix(dist + 7.5, 16.0, drop), used = 0.0;
    float most = clamp(uSteps * 0.82, 32.0, float(PS_STEPS));
    vec3 at = vec3(0.0), n = vec3(0.0);
    vec4 what = vec4(0.0);
    vec2 lg = vec2(0.0);
    int tap = 0;
    bool met = false;
    float close_ = 1.0e3, inner = 1.0;
    for (int i = 0; i < PS_STEPS + 4; i++) {
        vec3 tet = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        vec3 p = met ? at + tet * (0.7 * gPx * t + 0.001) : ro + rd * t;
        float d = map(p);
        if (!met) {
            if (d < 0.6 * gPx * t) {
                met = true;
                at = p;
                what = vec4(gWay, gRim, gOut_, gKind);
                lg = gLog;
                inner = gHole;
                continue;
            }
            close_ = min(close_, d / t);
            t += d * 0.85;
            used += 1.0;
            if (t > reach || used > most) break;
        } else {
            n += tet * d;
            if (++tap > 3) break;
        }
    }
    if (met) n = normalize(n + 1.0e-9);
    float back_ = met && dot(n, rd) > 0.0 ? -1.0 : 1.0;
    n *= back_;
    vec3 look = met ? reflect(rd, n) : rd;
    vec3 f = flow(look);
    float px = gPx * t;
    // The flower once more: far off, its lines are the sky.
    if (!met) {
        vec2 z = mix(1.75, 1.5, drop) * (1.0 + 0.5 * uBackLayer) * rd.xz / (mix(0.62, 0.42, drop) + abs(rd.y));
        vec3 l = product(z);
        lg = l.xy;
        what = vec4(l.y, 1.0, l.z, 0.0);
        px = 3.0 * gPx;
    }
    // Veins: they fork as they go outward.
    float u = clamp(log2(max(what.z, 0.02)) + 0.35 * (gMany - 9.0) * 0.25 + 1.3 * drop, -3.0, 3.5);
    float cell = PS_TAU / (20.0 * exp2(floor(u)));
    float v0 = abs(fract(lg.y / cell + 0.5) - 0.5) * cell;
    float v1 = abs(fract(2.0 * lg.y / cell + 0.5) - 0.5) * 0.5 * cell;
    float vein = min(v0, v1 + (1.0 - smoothstep(0.0, 0.6, fract(u))) * 0.25 * cell) * what.z;
    float bar_ = abs(fract(1.2 * lg.x - 0.35 * bars) - 0.5) * what.z / 1.2;
    float wide = 1.4 * px + 0.0025;
    float veins = smoothstep(wide, 0.3 * wide, vein) * smoothstep(3.0, 9.0, cell * what.z / px);
    float arcs = smoothstep(wide, 0.3 * wide, bar_);
    float fibre = 0.5 + 0.5 * cos(PS_TAU * 8.0 * lg.y / cell);
    fibre = fibre * fibre * smoothstep(3.0, 9.0, 0.125 * cell * what.z / px);
    if (what.w > 1.5) { veins *= smoothstep(1.3, 0.7, what.z); arcs *= smoothstep(1.3, 0.7, what.z); }
    float run = what.z - 2.2 * (1.0 - sqrt(kick)) + 0.15;
    float hot = exp(-14.0 * run * run) * smoothstep(0.0, 0.35, kick) * pulse;
    float contour = abs(fract(4.0 * f.x + 0.3 * f.z) - 0.5) * 2.0;
    vec3 sky = ink(0.5 * f.x) * (0.02 + 0.26 * f.y) * (0.45 + 0.55 * contour) + ink(0.5 * f.x + 0.35) * smoothstep(0.90, 0.99, contour) * (0.06 + 0.22 * f.y);
    vec3 col = sky;
    if (met) {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = 0.06 + 0.94 * pow(1.0 - ndv, 4.0);
        vec3 lamp = normalize(vec3(0.8 * sin(0.4 * bars), 0.45 + high, 0.7));
        float key = 0.5 + 0.5 * dot(n, lamp);
        float through = 0.5 - 0.5 * dot(n, lamp);
        float who = drop > 0.5 ? floor(what.x * gStepsRound / PS_TAU) : floor(0.125 * floor(gMany + 0.5) * what.x / PS_PI);
        float note = sndChroma(mod(who * 7.0, 12.0));
        note *= note * live;
        float reachOut = clamp(what.z / gSize, 0.0, 1.3);
        float hue = 0.10 * reachOut + 0.12 * sin(who * 2.4) + shadeEscape(0.3 * reachOut);
        bool water = what.w > 1.5;
        // A petal: deep at its root, light in its body, lit through from behind.
        vec3 body = mix(ink(hue + 0.12), ink(hue), smoothstep(0.0, 0.7, reachOut));
        col = body * (0.03 + 0.27 * key * key + 0.17 * through * through) * mix(0.07 + 0.36 * reachOut * reachOut, 0.60 / (1.0 + 3.0 * what.z * what.z), drop) * mix(0.6, 1.25, k3);
        col *= 0.75 + 0.55 * fibre;
        col += body * 0.8 * note * reachOut;
        if (drop > 0.0 && what.w < 0.5) {
            // On the great steps lie rows of petals, and on those finer ones.
            float wave = lg.x * 1.0 - 0.12 * bars;
            float world = max(what.z, 0.05) * PS_TAU;
            vec4 a = rows(vec2(wave, lg.y), 15.0), b = rows(vec2(wave, lg.y), 60.0);
            float seeA = smoothstep(4.0, 12.0, world / 15.0 / px), seeB = smoothstep(4.0, 12.0, world / 60.0 / px);
            float la = smoothstep(1.8 * px + 0.004, 0.5 * px, a.x * world / 15.0) * seeA;
            float lb = smoothstep(1.5 * px + 0.001, 0.4 * px, b.x * world / 60.0) * seeB;
            float mid = smoothstep(1.4 * px + 0.001, 0.4 * px, a.w * world / 15.0) * seeA * a.y;
            vec3 small = ink(hue + 0.10 * sin(1.7 * a.z) + 0.10 * a.y) * (0.05 + 0.60 * a.y * a.y * a.y) * (0.45 + 0.9 * key);
            small *= 0.62 + 0.55 * b.y;
            small += ink(hue + 0.40 + 0.05 * sin(a.z)) * (la * (0.42 + 0.3 * treb + 0.6 * hot) + mid * 0.20);
            small += ink(hue + 0.30) * lb * 0.16;
            col = mix(col, 0.35 * col + small * (0.55 + 0.9 * note), drop);
            // The inner edge is lit from the stem in the opening.
            col += ink(0.52) * drop * (0.55 * exp(-14.0 * max(inner, 0.0)) + 0.9 * smoothstep(3.0 * px + 0.014, 0.9 * px, inner)) * (0.6 + 0.5 * bass);
        }
        if (water) col = ink(0.30 + 0.5 * f.x) * 0.10;
        col += sky * (water ? 0.8 : fr) * mix(2.4, 1.2, k3);
        col += ink(hue + 0.08) * pow(1.0 - ndv, 2.5) * 0.24;
        col += ink(hue + 0.45) * veins * (0.16 + 0.35 * note + 0.2 * treb + 0.5 * hot) * smoothstep(0.05, 0.3, reachOut);
        col += ink(hue + 0.30) * arcs * (0.10 + 0.8 * hot);
        // Deep between the petals it is dark; in the very middle it glows.
        col *= 1.0 - 0.75 * clamp(uShadow, 0.0, 1.0) * smoothstep(0.55, 0.05, reachOut) * (1.0 - drop);
        if (what.w > 0.5 && !water) col = mix(ink(0.52) * (0.25 + 0.7 * ndv + 0.5 * bass), ink(0.52) * (0.10 + 0.75 * ndv * ndv) * (0.55 + 0.45 * cos(26.0 * at.y + 3.0 * lg.y)), drop);
        col += ink(0.52) * exp(-9.0 * what.z) * (0.45 + 0.8 * bass);
        float rim = smoothstep(2.2 * px + 0.012, 0.8 * px, what.y);
        col += ink(hue + 0.48) * (rim * (0.75 + 0.6 * hat + 1.2 * hot) + 0.16 * exp(-26.0 * max(what.y, 0.0)));
        col += ink(0.5) * hot * 0.22;
        col = mix(sky * 0.6, col, exp(-mix(0.006, 0.05, drop) * t * t) * mix(smoothstep(dist + 7.5, dist + 6.0, t), 1.0, drop));
    } else {
        // Over us hangs another tier of the same flowers.
        float tier = 1.0 - drop;
        if (tier > 0.0) {
            vec4 tiles = rows(vec2(lg.x - 0.12 * bars, lg.y), 20.0);
            for (int k = 0; k < PS_SHEETS; k++) {
                float way = lg.y + PS_TAU * float(k);
                float up = -0.9 + 0.6 * float(k);
                float petal = abs(sin(0.125 * floor(gMany + 0.5) * way + 0.4 * float(k)));
                float R = gSize * 1.15 * (0.62 - 0.42 * up) * (0.62 + 0.38 * sqrt(petal));
                // The lowest has no end, so there is no gap between them.
                float in_ = k == 0 ? 1.0e3 : R - what.z;
                float ow = clamp(what.z / R, 0.0, 1.0);
                float wide_ = 1.2 * px * (1.0 + 2.2 * what.z * what.z);
                float cover = smoothstep(-wide_, wide_, in_) * tier;
                float hue = 0.10 * ow + 0.09 * float(k) + 0.30;
                vec3 c = ink(hue) * (0.03 + 0.48 * ow * ow * ow) * (0.6 + 0.6 * fibre) + ink(hue + 0.45) * (veins * 0.28 + arcs * 0.10);
                if (k == 0 || k == 2) c += ink(hue + 0.30) * smoothstep(0.10, 0.02, tiles.x) * (0.05 + 0.22 * ow) + ink(hue + 0.12) * tiles.y * tiles.y * 0.16;
                c += ink(hue + 0.48) * smoothstep(0.02 + 2.5 * wide_, wide_, in_) * (0.50 + 0.4 * hat + hot);
                col = mix(col, c, cover * 0.92);
            }
            col += ink(0.52) * exp(-7.0 * what.z) * tier * (0.4 + 0.6 * bass);
        }
        col += ink(0.35 * f.x + 0.40) * (veins * 0.30 + arcs * 0.18) * drop * smoothstep(0.03, 0.25, what.z) * (0.4 + f.y + 1.5 * hot);
        col += ink(0.5) * exp(-60.0 * close_) * 0.12;
        col += ink(0.5) * drop * 0.8 * exp(-9.0 * length(rd.xz));
    }
    // Dark stays dark, so that rims and veins stand out.
    float lit = max(col.r, max(col.g, col.b));
    col *= 0.86 * (0.40 + 0.60 * smoothstep(0.0, 0.75, lit));
    col *= neonGlow();
    fragColor = vec4(neonFinish(col / (1.0 + 0.3 * max(col.r, max(col.g, col.b))), 1.35), 1.0);
}
