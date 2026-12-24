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

// Julia: a column without end in which every height is another Julia set, sawn into drums that lift apart so that the cut
// faces show, each an agate of its own.
//
// Fractal family: the Julia stack. A Julia set belongs to one constant c. Here c is the height: going up, it walks round the
// Mandelbrot set, so the walls pass from circle to rabbit to dendrite to dust and back to circle. Outside the wall the
// potential, how fast a point flees, is known exactly with its slope, and that gives distance and light without probing.
//
// Music: bass - the drums lift apart, the nearest most; kick - a sheet of light runs outward along the lines of equal flight,
// off the walls and on over the sky; snare - the drums twist against each other; mids - c walks on, so every drum changes
// its set; notes - each drum has one and its face lights; pitch - the lamp; hats - the sawn rims glint; build - the walls
// fray finer each bar; drop - c steps outside the Mandelbrot set, which opens a shaft down the middle, and we fall in.
//
// Knobs: 0 PULSE how far a beat moves and lights it; 1 TEXTURE smooth lobes .. finest lace; 2 FLOW how fast the sets change;
// 3 TONE the hues, dark stone .. lit enamel; 4 BUILD one whole column .. thin plates far apart; 5 SPACE at the wall .. far off.
// Morph moves the walk from the still rabbits to the fraying shore, Warp leans the column, Turbulence shakes the drums,
// Spawn saws more plates, Fractal adds lace, Front layer the column's size, Back layer the sky's. Written from scratch.

#define JU_TAU 6.2831853
#define JU_STEPS 110
#define JU_ITER 15
#define JU_INKS 12

vec3 gInk[JU_INKS];
float gPeriod;      // height of one whole walk round the Mandelbrot set
float gWalk;        // where on it height 0 is
float gShore;       // 0 well inside .. 1 on the shore and beyond
float gOut;         // 0 the walk on the shore .. 1 the walk outside it
float gRho;         // how far outside
float gBore;        // how far the shaft down the middle is bored
float gDrum;        // height of a drum
float gLift;        // half the cut between two drums
float gNear;        // the height at which the cuts open widest
float gFlat;        // how far every drum keeps to one single set
float gTwist, gShake;
float gSkin;        // the potential of the wall
float gBlur;        // nothing finer than this can be seen from here
float gBelt;        // how far the drums step out round their waist, along the lines of equal flight
float gHold;         // no column is wider than this
float gCourt;       // from one column to the next
float gLean;
int gMost;          // iterations

// What the last map() left behind.
vec3 gN;            // slope of the potential, a unit vector
float gPot;         // the potential's logarithm to base 2
float gSteep;       // and its slope
float gTrap, gBar;  // the orbit's nearest approach to the middle, and to the axis
float gFine;        // how much a step is stretched after the first few iterations
vec2 gHome;         // where it was then
vec2 gNet;          // where the orbit was after three steps, a map of the wall that keeps every angle
float gNetFine;
vec2 gNet2;         // and after six
float gNet2Fine;
vec2 gLast;         // where the orbit ended
float gFace;        // above 0: on the sawn face; how far in from the rim
float gCell;        // which drum
float gCount;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 mul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** An orbit that never flees, as a colour: whirls of petals round every place that comes back to the middle. */
vec3 agate(float trap, vec2 home, float bar, float wide, float flow, float note) {
    float s = max(sqrt(trap), 1.0e-3);
    float v = log2(s);
    float a = atan(home.y, home.x) / JU_TAU;
    float soft = smoothstep(1.0, 0.15, 3.0 * wide / s);
    float w = abs(fract(0.45 * v + 3.0 * a + flow) - 0.5) * 2.0;
    float w2 = abs(fract(0.8 * v - 5.0 * a - flow) - 0.5) * 2.0;
    vec3 c = ink(0.56 + 0.09 * v + 0.10 * w * soft) * (0.16 + 0.55 * mix(0.4, w * w, soft));
    c += ink(0.72 + 0.08 * v) * smoothstep(0.74, 1.0, w2) * soft * (0.35 + 1.4 * note);
    c += ink(0.98) * exp(-16.0 * bar) * 0.7;
    return c * (0.55 + 0.45 * smoothstep(0.0, 0.25, s));
}

/** The constant at height y (xy), and how it changes with the height (zw). */
vec4 constantAt(float y) {
    float k = JU_TAU / gPeriod;
    float a = k * y + gWalk;
    vec2 e = vec2(cos(a), sin(a));
    vec2 e2 = mul(e, e);
    // Along the shore of the great heart, in and out of the bulbs that sit on it.
    float s = 0.5 - 0.5 * e.x;
    float bulb = mix(0.36, 0.27, gShore);
    float r = mix(0.90, 1.015, gShore) + bulb * s * s * s;
    float rs = bulb * 1.5 * s * s * e.y;
    vec2 c = 0.5 * e - 0.25 * e2;
    vec2 d = 0.5 * vec2(e2.y - e.y, e.x - e2.x);
    vec4 on = vec4(r * c, r * d + rs * c);
    // Outside it: the curve of equal flight, from the first terms of its Laurent series.
    vec2 w = gRho * e;
    vec2 v = vec2(e.x, -e.y) / gRho;
    vec2 v2 = mul(v, v), v3 = mul(v2, v);
    vec2 co = w - vec2(0.5, 0.0) + 0.125 * v - 0.25 * v2 + 0.117 * v3;
    vec2 g = w - 0.125 * v + 0.5 * v2 - 0.351 * v3;
    vec4 off = vec4(co, -g.y, g.x);
    vec4 m = mix(on, off, gOut);
    m.zw *= k;
    return m;
}

float map(vec3 p) {
    // A court of columns, each a stretch further along the walk.
    vec2 yard = floor(p.xz / gCourt + 0.5);
    p.xz -= yard * gCourt;
    float far_ = length(p.xz);
    float wall = 0.5 * gCourt - max(abs(p.x), abs(p.z));
    p.y += 1.7 * yard.x - 2.3 * yard.y;
    // The far ones are sawn as well.
    bool own = dot(yard, yard) < 0.5;
    float tall = own ? gDrum : 1.25 * gDrum;
    float k = floor(p.y / tall + 0.5);
    float mid = k * tall;
    float q = p.y - mid;
    gCell = k;
    float lift = gLift * (0.35 + 1.3 * exp(-1.2 * (mid - gNear) * (mid - gNear) / (gDrum * gDrum * 4.0)));
    if (!own) lift = 0.17 * tall;
    // Each drum is turned and pushed a little on its own.
    float a = gTwist * sin(1.9 * k + 0.6) + 0.10 * p.y;
    mat2 m = turn(a);
    vec2 o = gShake * vec2(sin(2.4 * k), cos(3.1 * k)) + gLean * vec2(sin(0.35 * p.y), cos(0.27 * p.y));
    vec2 z = m * (p.xz - o);
    vec4 c = constantAt(mid + q * (1.0 - gFlat));
    c.zw *= 1.0 - gFlat;
    vec2 dz = vec2(1.0, 0.0), dy = vec2(0.0);
    float m2 = dot(z, z), n = 0.0, scale = 1.0;
    gTrap = 1.0e3;
    gBar = 1.0e3;
    gFine = 1.0;
    for (int i = 0; i < JU_ITER; i++) {
        if (i >= gMost || m2 > 1.0e6) break;
        dy = 2.0 * mul(z, dy) + c.zw;
        dz = 2.0 * mul(z, dz);
        z = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + c.xy;
        m2 = dot(z, z);
        if (m2 < gTrap) { gTrap = m2; gHome = z; gFine = dot(dz, dz); }
        if (i == 2) { gNet = z; gNetFine = dot(dz, dz); }
        if (i == 5) { gNet2 = z; gNet2Fine = dot(dz, dz); }
        gBar = min(gBar, abs(z.y) + 0.1 * abs(z.x));
        scale *= 2.0;
        n += 1.0;
    }
    gLast = z;
    gCount = n;
    float L = 0.5 * log(max(m2, 1.0e-12));
    vec2 u = mul(dz, vec2(z.x, -z.y)) / max(m2, 1.0e-12);
    vec2 h = vec2(u.x, -u.y) * m;
    // The waist steps out in terraces.
    float half_ = 0.5 * tall;
    float e = 3.0 * max(1.0 - q * q / (half_ * half_), 0.0);
    float ef = clamp(own ? fract(e) * 2.0 - 1.0 : fract(e), 0.0, 1.0);
    float skin = max(gSkin, gBlur) * exp2((own ? gBelt : 0.7) * (floor(e) + ef * ef * (3.0 - 2.0 * ef)) / 3.0);
    float slope = skin * 0.693 * (own ? gBelt : 0.7) / 3.0 * 12.0 * ef * (1.0 - ef) * (own ? -6.0 : -3.0) * q / (half_ * half_);
    vec3 g = vec3(h.x, dot(dy, z) / max(m2, 1.0e-12) - slope * scale, h.y);
    float len = length(g) + 1.0e-9;
    gN = g / len;
    float G = max(L, 1.0e-9) / scale;
    gPot = log2(G);
    gSteep = 1.44 * len / max(L, 1.0e-3);
    // Koebe's quarter theorem: how far the wall is at least.
    float away = (L / scale - skin) * scale / len;
    away *= 0.75 / (1.0 + 1.6 * max(G, 0.0));
    float saw = abs(q) - (half_ - lift);
    float d = max(away, saw);
    gFace = saw > away ? (q > 0.0 ? 2.0 : 1.0) : 0.0;
    if (own && gBore > 0.0) {
        // The shaft, wider in one drum and narrower in the next; its wall is a cut down through all the sets.
        // Round it every drum has a whole rim, and the rims draw in toward the light.
        float wide = gBore * (0.76 + 0.13 * sin(2.2 * k)) * mix(1.0, 0.5, smoothstep(1.0, 9.0, gNear - mid));
        float rim = max(far_ - wide - 0.17, abs(q) - (half_ - lift) * 0.6) + 2.0 * (1.0 - gBore);
        if (rim < d) { d = rim; gFace = far_ - wide > 0.165 ? 4.0 : (q > 0.0 ? 2.0 : 1.0); }
        float bore = wide - far_;
        if (bore > d) { d = bore; gFace = 3.0; }
    }
    d = min(d, max(away * 0.85, half_ - abs(q) + 0.5 * lift + 0.004));
    // Between the columns there is nothing to look for.
    if (far_ > gHold) d = max(d, far_ - gHold);
    return min(d, max(wall, 0.0) + 0.45 * gCourt - gHold);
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
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + mix(ph, smoothstep(0.0, 1.0, ph), 0.6);
    vec3 clock = uSoundTimeSped;
    float climb = SND_CLIMB;
    float drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float glide = SND_SECTION_GLIDE;
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));

    // Three hues at a time: the stone, the fire in the cut, and a pale one between for the lines. They turn with the song.
    float tone = 0.30 + 0.004 * clock.y + 0.19 * glide + 0.8 * (k3 - 0.5) + 0.02 * climb;
    for (int i = 0; i < JU_INKS; i++) {
        float x = float(i) / float(JU_INKS);
        float fire = smoothstep(0.30, 0.50, x) * smoothstep(0.95, 0.80, x);
        float pale = smoothstep(0.60, 0.72, x) * smoothstep(0.95, 0.82, x);
        float t1 = tone + 0.05 * sin(JU_TAU * x), t2 = tone + 0.56 + 0.03 * sin(2.0 * JU_TAU * x);
        vec3 a = 0.5 + 0.5 * cos(JU_TAU * (vec3(0.0, 0.33, 0.67) + t1));
        vec3 b = 0.5 + 0.5 * cos(JU_TAU * (vec3(0.0, 0.33, 0.67) + t2));
        a = neonPal(mix(a, a * a * 1.2, 0.7), t1);
        b = neonPal(mix(b, b * b * 1.2, 0.6), t2);
        gInk[i] = mix(mix(a, b, fire), mix(b, vec3(1.0, 0.95, 0.85), 0.45), pale);
    }

    gPeriod = 7.0;
    gWalk = 0.9 + 0.10 * clock.y + 0.12 * (clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) - 0.5) * pulse * live + 0.35 * sin(0.4 * bars) + 2.6 * (k2 - 0.5) * sin(0.33 * bars) + 0.08 * clock.x;
    gShore = clamp(0.45 + 0.35 * sin(0.7 * bars + 1.2) + 0.10 * climb + 0.7 * neonForm(), 0.0, 1.0);
    gOut = 0.22 * drop;
    gBore = drop;
    gRho = 1.10 + 0.04 * sin(0.9 * bars) + 0.05 * (bass - 0.5) * pulse;
    gDrum = mix(0.95, 0.40, drop) * mix(1.9, 0.6, k4) * 0.82 / (1.0 + 0.8 * uSpawn);
    gLift = gDrum * clamp(0.10 + 0.10 * k4 + 0.16 * (bass - 0.4) * pulse + 0.02 * climb, 0.015, 0.34);
    gFlat = 0.55;
    gTwist = (0.10 + 0.05 * climb + 0.22 * snare * pulse) * (1.0 - 0.4 * drop);
    gShake = 0.05 + 0.25 * neonChaos();
    gLean = 0.5 * neonFlow();
    float lace = 6.5 + 0.8 * climb + 11.0 * (k1 - 0.5) + 1.5 * uFractal + 0.6 * drop;
    gSkin = exp2(-clamp(lace, 1.6, 11.5));
    gMost = int(clamp(ceil(lace + 3.5 + 3.0 * drop), 6.0, uSteps < 80.0 ? 12.0 : float(JU_ITER)));

    // The eye goes up round the column; at the drop it goes in and down the shaft.
    gBelt = (2.6 + 0.5 * sin(1.1 * bars)) * smoothstep(0.0, 0.5, k4 + 0.2) * (1.0 - 0.85 * drop);
    gCourt = 10.0;
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float way = 0.16 * clock.x + 0.55 * bars;
    float rise = 0.55 * bars + 0.10 * clock.y;
    float lift = 0.20 + 0.70 * sin(bars - 1.35);
    float dist = mix(1.9, 5.0, k5) * mix(1.35, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.16 * sin(0.8 * bars + 2.0)) * (1.0 - 0.25 * uCamDolly) / (1.0 + 0.25 * uFrontLayer);
    vec3 ta = vec3(0.35 * sin(0.6 * bars), rise, 0.35 * cos(0.6 * bars));
    vec3 ro = vec3(dist * cos(way) * cos(lift), rise + dist * sin(lift), dist * sin(way) * cos(lift));
    float fall = rise + 2.0 - 1.5 * (0.35 * clock.x + 0.6 * bars);
    vec3 roW = vec3(-0.16 * cos(way), fall, -0.16 * sin(way));
    vec3 taW = roW + vec3(0.42 * cos(way * 1.3), -1.0, 0.42 * sin(way * 1.3));
    ro = mix(ro, roW, drop);
    ta = mix(ta, taW, drop);
    gNear = mix(rise - 0.1, fall - 2.0, drop);
    vec3 fw = normalize(ta - ro);
    vec3 side = normalize(cross(fw, normalize(mix(vec3(0.12 * sin(0.5 * bars), 1.0, 0.0), vec3(cos(way), 0.1, sin(way)), drop))));
    vec3 up = cross(side, fw);
    vec3 rd = normalize(mat3(side, up, fw) * (uCamBasis * vec3(uv, uCamFocal * mix(1.0, 0.62, drop))));
    float px = 2.0 / (uResolution.y * uCamFocal);

    gHold = 2.3 + 0.5 * neonFlow() + gShake;
    float t0 = 0.02, t1 = 34.0;
    // Light at the far end of the shaft.
    float well = drop * smoothstep(0.80, 1.0, -rd.y);
    float most = clamp(uSteps * 1.05, 40.0, float(JU_STEPS));
    float t = t0, before = t0, used = 0.0;
    float sheet = 0.0;
    // The kick's sheet of light: how far out it is, as the potential's logarithm.
    float front = mix(-7.0, 2.6, 1.0 - sqrt(kick));
    float shine = smoothstep(0.0, 0.3, kick) * pulse;
    bool met = false, sky = false, lost = false;
    vec3 at = vec3(0.0), n = vec3(0.0);
    float trap = 0.0, bar = 0.0, fine = 0.0, face = 0.0, cell = 0.0, pot = 0.0, fled = 0.0;
    vec2 home = vec2(0.0), net = vec2(0.0), net2 = vec2(0.0);
    float netFine = 0.0, net2Fine = 0.0, steep = 0.0;
    vec3 look = rd;
    for (int i = 0; i < JU_STEPS + 2; i++) {
        vec3 p = ro + rd * t;
        if (!sky && (met || t >= t1 || used > most)) {
            // One more reading, of the set as it lies over the whole sky.
            sky = true;
            lost = !met && t < t1;
            look = met ? reflect(rd, n) : rd;
            float r = exp(1.15 * look.y * (1.0 + 0.4 * uBackLayer) + 0.12);
            float a = atan(look.z, look.x) + 0.05 * clock.y;
            p = vec3(r * cos(a), 0.0, r * sin(a));
            p.y = floor((rise + 2.0) / gDrum) * gDrum;
            gFlat = 0.0;
            gTwist = 0.0;
            p.y = rise * 0.5 + 0.6;
            gDrum = 1.0e3;
            gCourt = 1.0e3;
        }
        gBlur = sky ? 0.0 : mix(1.5, 0.5, drop) * px * t;
        float d = map(p);
        if (sky) break;
        used += 1.0;
        float clear_ = 0.30 * smoothstep(0.02, 0.3, drop) - length(p - ro);
        d = max(d, clear_);
        if (d < 0.6 * px * t) {
            met = true;
            at = p;
            n = gFace > 2.5 ? (gFace > 3.5 ? 1.0 : -1.0) * vec3(p.x, 0.0, p.z) / max(length(p.xz), 1.0e-3) : gFace > 0.0 ? vec3(0.0, gFace > 1.5 ? 1.0 : -1.0, 0.0) : gN;
            trap = gTrap; bar = gBar; fine = gFine; face = gFace; cell = gCell; pot = gPot; home = gHome; net = gNet; netFine = gNetFine; net2 = gNet2; net2Fine = gNet2Fine; steep = gSteep; fled = length(gLast);
            continue;
        }
        float e = gPot - front;
        sheet += min(d, 0.25) * exp(-30.0 * e * e);
        t += d;
    }

    // ---- the sky: the set at the eye's height -------------------------------------
    float skyPot = gPot;
    float skyTrap = sqrt(gTrap);
    float inside = step(gCount, float(gMost) - 0.5) < 0.5 && dot(gLast, gLast) < 16.0 ? 1.0 : 0.0;
    float line = abs(fract(1.5 * skyPot - 0.10 * clock.x) - 0.5) * 2.0;
    float ray_ = 0.5 + 0.5 * sin(atan(gNet.y, gNet.x) * 3.0 + 1.5 * skyPot);
    ray_ *= ray_;
    float e = skyPot - front;
    float wave = exp(-5.0 * e * e) * shine;
    vec3 heaven = inside > 0.5
        ? 0.45 * agate(gTrap, gHome, gBar, 0.0, 0.08 * clock.y, 0.0) + ink(0.08 + 0.45 * ray_) * (0.10 + 0.16 * ray_ * ray_)
        : ink(0.05 + 0.05 * skyPot) * (0.09 + 0.10 * ray_ + 0.10 * smoothstep(-5.0, 1.0, skyPot)) + ink(0.55 + 0.04 * skyPot) * smoothstep(0.80, 1.0, line) * 0.30;
    heaven += ink(0.6) * (0.5 * exp(-0.6 * abs(skyPot + 5.0)) + 0.8 * wave);

    // Far columns stand in coloured air.
    vec3 air = ink(0.12 + 0.10 * rd.y + 0.03 * t) * (0.24 + 0.12 * rd.y);
    vec3 col = lost ? air : heaven;
    if (met) {
        float ndv = max(-dot(n, rd), 0.0);
        vec3 lamp = normalize(vec3(cos(way + 1.0), 0.3 + 1.2 * high, sin(way + 1.0)));
        float key = clamp(0.5 + 0.5 * dot(n, lamp), 0.0, 1.0);
        float note = sndChroma(mod(cell, 12.0));
        note *= note * live;
        float s = sqrt(trap);
        if (face > 0.0) {
            vec3 stone = agate(trap, home, bar, sqrt(fine) * px * t, 0.12 * clock.y, note);
            // Between the lace and the wall: lines of equal flight.
            float free_ = smoothstep(2.0, 12.0, fled);
            float often = mix(2.0, 4.0, drop);
            float band = abs(fract(often * pot - 0.25 * clock.x) - 0.5) * 2.0;
            float plain = smoothstep(0.10, 0.35, often * steep * px * t);
            band = mix(band, 0.5, plain);
            float rise_ = fract(0.35 * pot - 0.06 * clock.x);
            vec3 shore = ink(0.98 + 0.05 * pot) * (0.10 + 0.40 * rise_ * rise_ + 0.25 * band * band) + ink(0.66 + 0.04 * pot) * smoothstep(0.80, 0.98, band) * 0.6;
            stone = mix(stone, shore, free_);
            col = stone * (0.45 + 0.8 * key + 0.9 * note) * (1.0 + 0.6 * (bass - 0.5) * pulse) + heaven * 0.15;
        } else {
            // The set's own field lines: they run down the wall, and where the lace begins each one forks.
            float nr = length(net) + 1.0e-4, nr2 = length(net2) + 1.0e-4;
            float ang = atan(net.y, net.x) / JU_TAU, ang2 = atan(net2.y, net2.x) / JU_TAU;
            float wide = sqrt(netFine) * px * t / nr, wide2 = sqrt(net2Fine) * px * t / nr2;
            float on1 = smoothstep(0.9, 0.2, wide), on2 = smoothstep(0.7, 0.1, wide2) * smoothstep(0.0, 0.5, k1);
            float f1 = abs(fract(2.0 * ang + 0.12 * log(nr)) - 0.5) * 2.0;
            float f2 = abs(fract(2.0 * ang2 + 0.20 * log(nr2) + 0.05 * clock.y) - 0.5) * 2.0;
            float lines_ = smoothstep(0.90 - wide, 0.985, f1) * on1;
            float stitch = smoothstep(0.84 - wide2, 0.97, f2) * on2;
            float glaze = mix(0.5, f1 * f1, on1);
            float swirl = 0.5 + 0.5 * sin(2.2 * log(nr) + JU_TAU * ang + 2.0 * at.y + 0.3 * clock.y);
            vec3 body = ink(0.02 + 0.20 * glaze * swirl);
            col = body * (0.03 + 0.12 * k3 + 0.72 * key * key * key) * (0.30 + 0.70 * glaze);
            col += ink(0.52) * swirl * swirl * (1.0 - glaze) * on1 * (0.10 + 0.35 * key + 1.0 * note);
            col += ink(0.72) * lines_ * (0.35 + 0.35 * key + 0.8 * hat) + ink(0.60) * stitch * (0.10 + 0.35 * key);
            col += ink(0.66) * exp(-7.0 * bar) * 0.35;
            col += heaven * (0.10 + 0.9 * pow(1.0 - ndv, 4.0)) * exp(-0.15 * t);
        }
        col *= clamp(1.25 - used / most, 0.25, 1.0);
        float below = max(ro.y - at.y, 0.0);
        col *= mix(1.0, 0.55 + 0.45 * smoothstep(0.0, 5.0, below), drop);
        col = mix(col, ink(0.72) * 1.1, drop * smoothstep(3.0, 13.0, below) * smoothstep(2.0, 0.5, length(at.xz)));
        col = mix(air, col, exp(-0.05 * max(t - 4.0, 0.0)));
    }
    if (!met) col = mix(col, ink(0.72) * 1.2, smoothstep(0.5, 1.0, well));
    col += ink(0.70) * 0.35 * pow(max(well, 0.0), 6.0);
    col += ink(0.62) * sheet * shine * 0.65;
    col *= neonGlow();
    fragColor = vec4(neonFinish(col / (1.0 + 0.3 * max(col.r, max(col.g, col.b))), 1.35), 1.0);
}
