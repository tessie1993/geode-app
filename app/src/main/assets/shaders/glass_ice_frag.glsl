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

// Glass Ice: snow crystals growing on one axis like the caps of a column, before a pane of frost.
//
// Family: branching by rule (an L-system solved for the point instead of drawn). An arm grows at its tip. At even
// steps along it a side branch starts, at sixty degrees, and grows for as long as it has been alive; each side branch
// does the same, and so does each of those (icGrow). Four numbers say what kind of crystal it is: how near the
// branches stand, how fast they grow against the arm, how broad the blades are, and how broad they end. With those the
// same rule gives needles, stars, dendrites, sector plates and plain plates, and glides from one to the next.
// The frost on the pane is the same rule once more, on a map that keeps angles (the logarithm of the plane), so its
// ferns wind inward without end.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       breadth of the blades: needles fill out to plates
//   kick       a six-sided ring of light runs out through the crystals and over the frost
//   snare      three arms take the lead and three fall back, turn about
//   notes      each step of side branches is a note, and lights
//   mids       turn the colours that the thickness of the ice makes
//   treble     fine growth lines; hats light the tips
//   pitch      the height of the light
//   build      bar by bar: the next kind of crystal, larger, the caps drawn apart, the eye rising over them
//   drop       the column is hollow and the eye is in it: crystal after crystal opens and goes by, ferns on the walls
//   section    other crystals, other hues
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Growth beat   how far the beat broadens the blades and lights the ring
//   TEXTURE  Branching     bare arms .. branches on branches on branches
//   FLOW     Curl          straight arms .. arms and ferns that curl
//   TONE     Polar light   dark clear ice .. ice in the colours of polarised light; turns the hues
//   BUILD    Crystal kind  runs on through the kinds, needle to plate
//   SPACE    Column        one flat cluster .. caps far apart on a long column
//
// Speed runs the clocks. Complexity (Morph) goes on through the kinds, Warp and Turbulence bend the frost and the
// light, Intensity the light. Spawn brings loose crystals, Fractal branches further, Front layer the size of the
// crystals, Back layer the frost, Detail (steps) the thickness of the ice.
//
// Written from the growth rule; no code was taken from any published shader.

#define IC_INKS 12
#define IC_LAYERS 9
#define IC_CUTS 5

vec3 gInk[IC_INKS];
float gSwim;
float gStir;
vec3 gKey;
float gDeep;      // how much of the finest branching there is

// The kind of crystal.
float gReach;     // length of an arm
float gGap;       // from one side branch to the next
float gSide;      // how fast a side branch grows against the arm
float gBlade;     // breadth of the blades, of half the gap
float gEnd;       // extra breadth toward their ends
float gHeart;     // radius of the plate in the middle
float gPx;        // a pixel there
float gVary;      // how much the side branches differ

// What icGrow found.
vec2 gSlope;      // the way out of the ice
float gRib;       // to the middle line of the blade
float gStep;      // which step of the arm it grew from
float gTip;       // 0 at the foot of the blade .. 1 at its end
float gLevel;

vec3 icInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float icHash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

/**
 * The way to the edge of the ice, below 0 inside. p.x runs along the arm, p.y (0 or more) aside from it; along and
 * across are those two directions in the plane, `room` how long the first side branches may get at most.
 */
float icGrow(vec2 p, vec2 along, vec2 across, float seed, float room) {
    float L = gReach;
    float w = gBlade * gGap * 0.30 * (0.35 + 0.65 * smoothstep(0.0, 1.0, (L - p.x) / max(0.6 * L, 0.01)));
    float side = p.y - w, cap = (p.x - L) * 0.866 + p.y * 0.5;
    float d = max(side, cap);
    gSlope = side > cap ? across : along;
    gRib = p.y;
    gStep = 0.0;
    gTip = clamp(p.x / L, 0.0, 1.0);
    gLevel = 0.0;
    float heart = p.x * 0.866 + p.y * 0.5 - gHeart * 0.866;
    if (heart < d) {
        d = heart;
        gSlope = 0.866 * along + 0.5 * across;
        gTip = 0.0;
    }
    float gap = gGap;
    float first = 0.0;
    for (int l = 0; l < 3; l++) {
        float on = l == 0 ? 1.0 : (l == 1 ? smoothstep(0.0, 0.5, gDeep) : smoothstep(0.5, 1.0, gDeep));
        on *= smoothstep(1.8, 5.0, gap / gPx);
        if (on <= 0.0) break;
        float id = clamp(floor((p.x - p.y * 0.57735) / gap + 0.5), 1.0, max(floor(L / gap), 1.0));
        float root = id * gap;
        if (l == 0) first = id;
        float h = mix(0.5, icHash(mod(id, 408.0) + 17.0 * float(l) + seed), gVary);
        float len = gSide * (L - root) * (0.62 + 0.38 * h);
        len = min(len, l == 0 ? min(root * 0.93, room) : room) * on;
        vec2 e = vec2(p.x - root, p.y);
        vec2 q = vec2(0.5 * e.x + 0.866 * e.y, 0.866 * e.x - 0.5 * e.y);
        vec2 a = 0.5 * along + 0.866 * across, b = 0.866 * along - 0.5 * across;
        if (q.y < 0.0) { q.y = -q.y; b = -b; }
        float grown = clamp(q.x / max(len, 1e-3), 0.0, 1.0);
        float broad = gap * 0.433 * min(gBlade * (0.45 + 0.35 * (1.0 - grown)) + gEnd * smoothstep(0.25, 0.85, grown), 1.06);
        broad = min(broad, 0.6 * len);
        side = q.y - broad;
        cap = (q.x - len) * 0.866 + q.y * 0.5;
        float mine = max(max(side, cap), -q.x - 0.3 * gap);
        if (mine < d) {
            d = mine;
            gSlope = side > cap ? b : 0.866 * a + 0.5 * b;
            gRib = q.y;
            gStep = first;
            gTip = grown;
            gLevel = float(l + 1);
        }
        p = q;
        along = a;
        across = b;
        L = len;
        room = 0.52 * gap;
        gap *= 0.40;
    }
    return d;
}

/** The light behind the ice: curtains folded into each other, bright along the lower hem. */
vec3 icSky(vec3 d) {
    vec3 w = d * 1.6;
    w += gStir * sin(w.yzx * 2.0 + vec3(0.0, 2.0, 4.0) + gSwim);
    w += 0.8 * gStir * sin(w.zxy * 3.1 + vec3(1.0, 5.0, 3.0) - 0.8 * gSwim);
    w += 0.22 * gStir * sin(w.yzx * 5.3 + 0.6 * gSwim);
    float v = 1.5 * (w.x - 0.6 * w.y + 0.8 * w.z) + 0.12 * gSwim;
    float f = fract(v), id = floor(v);
    float rays = 0.6 + 0.4 * sin(19.0 * (w.y + 0.5 * w.x) + 4.0 * w.z);
    vec3 c = icInk(0.11 * id + 0.05 * w.y) * (0.045 + 0.30 * f * f * f * rays);
    c += icInk(0.11 * id + 0.45) * 0.50 * smoothstep(0.93, 0.985, f) * (0.4 + 0.6 * rays);
    float k = max(dot(d, gKey), 0.0);
    c += icInk(0.02) * (0.22 * pow(k, 4.0) + 0.9 * smoothstep(0.965, 0.985, k) * (0.3 + 0.7 * rays));
    return c;
}

/** The kinds: gap, side growth, blade, end, heart. */
void icKind(int i, out vec4 a, out float heart) {
    i = i % 7;
    heart = i == 3 ? 0.50 : (i == 6 ? 0.34 : (i == 1 ? 0.22 : 0.13));
    a = i == 0 ? vec4(0.135, 0.80, 0.24, 0.12) :      // dendrite
        i == 1 ? vec4(0.270, 0.55, 0.36, 0.75) :      // sectors
        i == 2 ? vec4(0.100, 0.40, 0.26, 0.10) :      // fir
        i == 3 ? vec4(0.190, 0.85, 0.75, 0.55) :      // plate with a border
        i == 4 ? vec4(0.150, 1.00, 0.22, 0.45) :      // star of paddles
        i == 5 ? vec4(0.095, 0.62, 0.30, 0.05) :      // fern
                 vec4(0.300, 0.90, 0.30, 0.95);       // broad sectors
}

void main() {
    vec2 uv = growBirths2(view());
    glassSetup();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float here = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * here;
    float snare = clamp(SND_SNARE_ENV, 0.0, 1.0);
    float hat = clamp(SND_HAT_ENV, 0.0, 1.0) * here;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;

    float state = floor(SND_SECTION_STATE + 0.5);
    float sec = floor(SND_SECTION_ID + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float into = smoothstep(0.0, 0.42, phase);
    float bars = SND_SECTION_BARS + phase;
    float build = SND_CLIMB;
    float tight = 1.0 - exp(-0.40 * build);
    float drop = SND_IN_DROP;

    float tone = 0.30 + 0.8 * (k3 - 0.5) - 0.19 * SND_SECTION_GLIDE - 0.050 * build - 0.46 * drop + 0.007 * clock.y + 0.12 * SND_CHORD_HUE;
    for (int i = 0; i < IC_INKS; i++) {
        float a = float(i) / float(IC_INKS);
        float t = tone + 0.15 * sin(GLASS_TAU * a) + (i >= 5 && i <= 7 ? 0.42 : 0.0);
        vec3 c = 0.5 + 0.5 * cos(GLASS_TAU * (vec3(0.0, 0.34, 0.62) + t));
        c = mix(c, c * c * 1.4, 0.7);
        gInk[i] = mix(c, pal(t), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    gSwim = 0.30 * clock.y;
    gStir = 0.30 + 0.45 * k2 + 0.06 * mids + 0.12 * clamp(uWarp, 0.0, 1.5) + 0.08 * clamp(uTurbulence, 0.0, 1.5);
    gDeep = clamp(0.30 + 1.0 * k1 + 0.3 * clamp(uFractal, 0.0, 1.0) + 0.05 * build, 0.0, 1.0) * smoothstep(-0.02, 0.10, k1);
    float curl = 1.5 * (k2 - 0.5) * abs(k2 - 0.5) * 4.0 + 0.10 * sin(0.4 * clock.y);
    float slip = SND_SNARE_TOGGLE > 0.5 ? 1.0 - smoothstep(0.0, 1.0, snare) : smoothstep(0.0, 1.0, snare);
    float lead = (slip * 2.0 - 1.0) * (0.10 + 0.10 * k0);
    float ringAt = 2.6 * (1.0 - kick);
    float ringOn = smoothstep(0.0, 0.2, kick) * (0.3 + 1.0 * k0);
    float kind = 5.0 * k4 + 6.0 * clamp(uMorph, 0.0, 1.0) + mod(SND_BAR_COUNT, 700.0) + into;
    float grow = 1.0 + 0.35 * clamp(uFrontLayer, -1.0, 1.0);

    // The eye: aslant over the caps, then above them, then between them.
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float way = 0.27 * clock.x + 1.3 * SND_SECTION_GLIDE + 0.3 * clamp(uCamPos.x, -1.5, 1.5);
    float lean = mix(0.88 + 0.32 * sin(0.8 * clock.x), 0.35, tight);
    float dist = mix(3.5, 2.7, 0.5 + 0.5 * sin(0.8 * clock.x + 0.8)) * mix(1.45, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 - 0.10 * tight) * (1.0 - 0.22 * uCamDolly);
    vec3 roV = dist * vec3(sin(lean) * cos(way), sin(lean) * sin(way), cos(lean));
    float apart = mix(0.62, 1.60, k5);   // from one crystal of the drop to the next
    float fly = 0.45 * clock.x;
    float beat = 1.0 + 0.55 * k0 * (bass - 0.45) + 0.16 * k0 * kick;
    vec3 roD = vec3(0.16 * sin(0.7 * clock.x), 0.16 * cos(0.55 * clock.x), 0.0);
    vec3 fwD = normalize(vec3(0.20 * sin(0.45 * clock.x), 0.20 * cos(0.38 * clock.x), -1.0));
    vec3 ro = mix(roV, roD, drop);
    vec3 fw = normalize(mix(normalize(-roV), fwD, drop));
    float roll = way + 0.5 * sin(0.3 * clock.x);
    vec3 rt = normalize(cross(fw, vec3(cos(roll) * -1.0, sin(roll) * -1.0, 0.25)));
    vec3 up = cross(rt, fw);
    vec2 aside = vec2(0.28 * narrow * sin(0.7 * clock.x + 1.0), 0.16 * cos(0.6 * clock.x)) * (1.0 - tight) * (1.0 - drop);
    float focal = uCamFocal * mix(1.0, 0.72, drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv - aside, focal)));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));
    gKey = normalize(rt * 0.5 + up * (0.1 + 1.1 * high) + fw * 0.8);

    vec3 col = vec3(0.0);
    vec3 thr = vec3(1.0);
    float loose = 0.55 + 0.45 * clamp(uSpawn, 0.0, 1.0);
    float cuts = clamp(floor(uSteps / 18.0), 2.0, float(IC_CUTS));
    float spread = mix(0.02, 1.15, k5) * (1.0 + 0.8 * tight) + 0.10 * sin(0.6 * clock.x);
    float polar = mix(0.15, 1.15, k3);

    int layer = 0;
    int cut = 0;
    vec4 kindA = vec4(0.0);
    mat3 turn = mat3(1.0);
    vec3 org = vec3(0.0);
    vec3 lo = vec3(0.0), ld = vec3(0.0);
    float spin = 0.0, size = 1.0, seed = 0.0, thick = 0.03, show = 1.0, hole = 0.0, twist = 0.0;
    bool fresh = true;
    // One loop over all the ice, front to back: the crystals, cut by cut through their thickness, then the pane.
    for (int it = 0; it < IC_LAYERS * IC_CUTS; it++) {
        if (layer >= IC_LAYERS) break;
        bool pane = layer == IC_LAYERS - 1;
        if (fresh) {
            fresh = false;
            cut = 0;
            float k = kind;
            show = 1.0;
            hole = 0.0;
            spin = 0.0;
            if (layer == 0 || layer == 7) {
                // Loose crystals, one before the others and one behind.
                float side = layer == 0 ? 1.0 : -1.0;
                float a = 0.5 * clock.x + (layer == 0 ? 0.0 : 2.4);
                org = ro + fw * (layer == 0 ? 1.7 : 5.5) + rt * side * (layer == 0 ? 0.95 * narrow : 2.2) * cos(0.6 * a) + up * (layer == 0 ? 0.70 : 1.7) * sin(0.9 * a + 0.6);
                turn = glassEuler(vec3(0.7 * a, 0.5 * a + 1.0, 0.3 * a));
                size = (layer == 0 ? 0.42 : 1.7) * loose;
                show = 1.0;
                seed = 40.0 + float(layer);
                k += layer == 0 ? 4.0 : 2.0;
                twist = 0.0;
            } else if (!pane) {
                float n = float(layer - 1);
                float gone = fract(fly);
                float zD = -(n + 1.0 - gone) * apart;
                float zV = (2.0 - n) * spread * (n > 3.5 ? 1.3 : 1.0);
                org = vec3(0.0, 0.0, mix(zV, zD, drop));
                float who = floor(fly) + n;
                float big = layer == 1 ? 0.34 : (layer == 2 ? 0.66 : (layer == 3 ? 1.25 : (layer == 4 ? 0.85 : (layer == 5 ? 0.55 : 0.0))));
                size = mix(big * (1.0 + 0.25 * tight), 1.75 + 0.45 * icHash(who + 3.0), drop);
                                float s = drop > 0.5 ? who : n;
                seed = 3.0 * s + 7.0 * sec;
                k += mix(n * 3.0, who * 3.0, drop);
                twist = mix(0.5236 * n + (0.12 + 0.05 * n) * clock.x * (mod(n, 2.0) * 2.0 - 1.0), 0.35 * who + 0.15 * clock.x, drop);
                turn = mat3(1.0);
                hole = 0.62 * drop * smoothstep(4.0, 0.6, -zD / apart);
                spin = (mod(who, 2.0) < 0.5 ? 0.55 : -0.55) * drop * abs(2.0 * drop - 1.0);
                show = mix(1.0, smoothstep(0.12, 0.55, -zD) * smoothstep(4.95, 3.7, -zD / apart), drop);
                // Nothing may jump while the caps and the hall change places.
                show *= mix(1.0, smoothstep(0.0, 0.12, gone) * smoothstep(1.0, 0.88, gone), min(6.0 * drop * (1.0 - drop), 1.0));
                if (size < 0.01) { layer++; fresh = true; continue; }
            } else {
                size = 1.0;
                seed = 91.0;
                twist = 0.0;
            }
            size *= grow * (pane ? 1.0 : beat);
            int i = int(floor(mod(k, 7.0)));
            float f = fract(k);
            vec4 b;
            float h0, h1;
            icKind(i, kindA, h0);
            icKind(i + 1, b, h1);
            kindA = mix(kindA, b, f);
            gHeart = mix(h0, h1, f);
            gVary = pane ? 1.0 : abs(2.0 * drop - 1.0);
            lo = transpose(turn) * (ro - org);
            ld = transpose(turn) * rd;
            thick = 0.035;
        }
        // Where the look meets this cut.
        float sg = ld.z < 0.0 ? 1.0 : -1.0;
        float z = sg * thick * (1.0 - 2.0 * float(cut) / (cuts - 1.0)) * size;
        float t = (z - lo.z) / (abs(ld.z) < 1e-3 ? -1e-3 * sg : ld.z);
        vec2 p = (lo.xy + ld.xy * t) / size;
        float r = length(p);
        float reach = 1.0 + 0.10 * tight;
        bool miss = false;
        vec2 along, across, q;
        float room = 9.0;
        float hexr;
        gGap = kindA.x * mix(1.75, 0.72, sqrt(k1));
        gSide = kindA.y;
        gBlade = kindA.z * (1.0 + 1.5 * k0 * (bass - 0.45));
        gEnd = kindA.w;
        gReach = reach;
        if (!pane) {
            miss = t < 0.05 || r > 1.35;
            gPx = px * t / size / max(abs(ld.z), 0.25);
            float a = atan(p.y, p.x) + twist + (curl + spin) * r;
            r /= 1.0 + lead * cos(3.0 * a);
            float arm = floor(a / 1.0471976 + 0.5) * 1.0471976;
            float b = a - arm;
            q = r * vec2(cos(b), sin(b));
            // The two directions back in the plane of the crystal.
            float c = arm - twist - (curl + spin) * r;
            along = vec2(cos(c), sin(c));
            across = vec2(-along.y, along.x);
            if (q.y < 0.0) { q.y = -q.y; across = -across; }
            hexr = (q.x * 0.866 + q.y * 0.5) * size;
        } else {
            // The pane: the logarithm of the plane, or the walls of the hollow column.
            vec2 m = rd.xy;
            float far = length(m);
            float lg = -log(max(far, 1e-4) / (1.0 + abs(rd.z)));
            float a = atan(m.y, m.x);
            float x = mix(lg * (rd.z > 0.0 ? -1.0 : 1.0), -rd.z / max(far, 0.05), drop);
            a += (0.35 + 1.1 * (k2 - 0.5)) * x * (1.0 - 0.7 * drop) + 0.10 * gStir * sin(3.0 * x + gSwim);
            x += 0.10 * gStir * sin(3.0 * a + 0.7 * gSwim);
            float n = 7.0;
            float lane = floor(a * n / GLASS_TAU + 0.5);
            float y = a - lane * GLASS_TAU / n;
            lane = mod(lane, n);
            x += 0.16 * clock.x + 0.37 * mod(lane, 2.0);
            across = vec2(-m.y, m.x) / far * (y < 0.0 ? -1.0 : 1.0);
            along = -m / far;
            q = vec2(mod(x, 42.84) + 3.0, abs(y));
            gPx = px / max(far, 0.05) * mix(1.0, 1.0 / max(far, 0.05), drop);
            gReach = 200.0;
            gGap = 0.105;   // 408 steps make the 42.84 after which the pane repeats
            gSide = 1.0;
            gBlade = 0.15 + 0.12 * (bass - 0.45);
            gEnd = 0.05;
            gHeart = 0.0;
            room = 0.44 + 0.12 * sin(2.0533 * x) + 0.08 * sin(5.2800 * x + 2.0 * lane);
            hexr = far * 2.4;
        }
        if (miss) { layer++; fresh = true; continue; }
        float d = icGrow(q, along, across, seed, room);
        d = max(d, hole - hexr / size);
        float cover = smoothstep(gPx, -gPx, d) * show;
        float glow = exp(-max(d, 0.0) * 26.0) * show * (cut == 0 ? 1.0 : 0.0);

        vec3 zz = turn * vec3(0.0, 0.0, sg);
        vec3 out_ = turn * vec3(gSlope, 0.0);
        float deep = max(-d, 0.0);
        bool wall = cut > 0;
        float bevel = 1.0 - smoothstep(0.0, 0.030, deep);
        float ridge = exp(-gRib * gRib / 0.00009);
        float lines = 0.5 + 0.5 * cos(deep * 330.0 - 1.5 * gSwim);
        lines *= smoothstep(0.009, 0.003, gPx);
        float rings = 0.5 + 0.5 * cos(hexr / size * 70.0 - 2.0 * gSwim);
        rings = smoothstep(0.75, 1.0, rings) * smoothstep(0.03, 0.01, gPx);
        vec3 n = normalize(zz + out_ * (wall ? 6.0 : 1.1 * bevel + 0.35 * (lines - 0.5) - 0.6 * exp(-gRib * 60.0)));
        float c = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = 0.05 + 0.95 * pow(1.0 - c, 4.0);
        // Seen once a turn: the light bent by the ice, or at the last the light itself.
        vec3 seen = icSky(normalize(pane ? rd + 0.35 * out_ * cover * (0.3 + bevel) : mix(rd, reflect(rd, n), wall ? 0.7 : fr) - 0.45 * n));

        float hue = 0.07 * gLevel + gStep / 24.0 + 1.2 * deep + 0.10 * gSwim;
        vec3 own = icInk(hue + 0.13 * float(layer));
        vec3 film = glassFilm(240.0 + 300.0 * (0.5 + 0.5 * sin(1.0472 * gStep + 14.0 * deep + 2.0 * gTip + 1.3 * gSwim + 1.5 * mids)), 0.9, 1.31);
        float note = sndChroma(mod(gStep * 5.0 + float(layer), 12.0));
        note *= note * note;
        float wave = (hexr - ringAt) * 7.0;
        float ring = exp(-wave * wave) * ringOn;
        float edge = exp(-abs(d) / max(0.006, 0.9 * gPx));
        float tip = smoothstep(0.6, 1.0, gTip);
        vec3 light = own * (0.02 + 0.22 * (1.0 - c)) + mix(own, film * (0.35 + own), 0.8) * polar * (0.08 + 0.22 * lines * (0.3 + 0.7 * treb)) * (0.35 + 0.65 * smoothstep(0.0, 0.04, gRib));
        light += mix(own, vec3(1.0, 0.98, 0.94), 0.45) * ridge * 0.45;
        light += icInk(hue + 0.45) * rings * 0.22;
        light += own * min(note * 0.6 + ring * 0.6, 0.9) + vec3(0.95, 1.0, 1.0) * hat * tip * 0.22;
        light += vec3(1.0) * 1.4 * pow(max(dot(reflect(rd, n), gKey), 0.0), 40.0);
        light /= 1.0 + 0.60 * max(light.x, max(light.y, light.z));
        vec3 rim = mix(own * 1.3, vec3(1.0, 0.98, 0.95), 0.22) * edge * show * (0.55 + 0.22 * ring + 0.3 * hat * tip);

        if (pane) {
            float veil = (0.45 + 0.45 * clamp(uBackLayer, -1.0, 1.0)) * smoothstep(0.02, 0.35, length(rd.xy)) * mix(1.0, 1.25, drop);
            col += thr * (seen * (1.0 - 0.35 * cover * veil) + veil * (light * 0.55 * cover + rim * 0.36 + own * glow * 0.06 + own * ring * 0.20));
            break;
        }
        if (cut == 0) col += thr * (rim + own * glow * (0.10 + 0.28 * ring));
        vec3 body = wall ? seen * own * 1.2 + own * 0.07 : seen * mix(vec3(0.75), own, 0.5) + light;
        col += thr * cover * body;
        thr *= 1.0 - cover * (wall ? 0.70 : 0.54 - 0.12 * k3 + 0.35 * fr);
        cut++;
        if (float(cut) >= cuts || cover > 0.9 || max(thr.x, max(thr.y, thr.z)) < 0.04) { layer++; fresh = true; }
    }

    // The column the caps are grown on.
    vec3 nx = vec3(-rd.y, rd.x, 0.0);
    float ln = max(length(nx), 1e-3);
    float off = abs(dot(ro, nx)) / ln;
    float tz = -dot(ro.xy, rd.xy) / (ln * ln);
    float zc = ro.z + rd.z * tz;
    float inn = smoothstep(2.4 * spread + 0.1, 2.0 * spread, abs(zc)) * (1.0 - drop) * step(0.0, tz);
    float beam = 0.012 / (off + 0.012) * exp(-9.0 * off);
    col += max(thr, 0.2) * mix(icInk(0.5), vec3(1.0), 0.4) * beam * inn * (0.6 + 0.9 * kick);

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.18), 0.0);
    col = mix(col, col * col * 1.6, 0.25);
    col = 1.0 - exp(-(col + 0.08 * dot(col, col)) * 1.55);
    fragColor = vec4(grade(col), 1.0);
}
