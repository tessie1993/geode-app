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
//#include lib_hollow

// Hollow Sinew: a knot tied of knots.
//
// Shape: an iterated torus knot. Three strands wind round a ring and close into a knot; each strand is a rope of
// three, wound the other way, and each of those a rope of three again: one fold taken three times over, so that
// it is the same knot at every size. It hangs in a chamber of split fibres before the cleft its light comes from.
// All its strands run through a collar at the top, and there they may slip: so the knot can be wound up or let out by
// any amount, from trefoil to rose to star, without ever being cut. Twelve cords stretched from wall to wall pass
// through the ring, each touching one unseen circle, so that together they draw an iris of straight lines that
// closes to a star and opens to a ring. One liquid of colour (tide) runs through chamber, floor and knot alike.
//
// Music: the twelve notes pluck the twelve cords, the mids open their iris. Each two bars the knot slips to the next
// knot; the lows, mids and hats swell its strands at the foot, the flanks and the collar; the kick runs up the
// strands as light and out through all the colour as a ring; the snare swings it on its cord, the hats run along the
// threads. The build-up climbs a bar at a time: a turn more is wound on, the ring draws in and is hauled up, and the
// strands part fibre from fibre round a burning core; on the drop it all spins out and knits into a wide
// five-petalled rose, and the cords fly open.
// Morph slips the knot on, Warp stirs the tide, Turbulence frays the strands.
// The knobs: 0 PULSE "Pluck" how hard the music moves it; 1 TEXTURE "Sinew weave" smooth strands to deep rope;
// 2 FLOW "Unravel" tight to pulled apart round its core; 3 TONE "Skin" raw, enamel, gilded; 4 BUILD "Knot" which
// knot it is tied in; 5 SPACE "Stage" from close by to a small knot in a great chamber.
// Cost: at most 90 map reads of one strand folded three times, inside its bound only, 4 more on a hit; cords,
// floor and chamber are drawn.

/** The knot: how often it winds (a third of a turn each), how wide, its three-fold and its saddle bend. */
vec4 gKnot;
float gRing;
float gPetals;
float gCord;
/** How far from the ring anything of it reaches. */
float gReach;
/** Its frame: turned about the collar it hangs from. */
mat3 gFace;
vec3 gHang;
float gPulse;
float gWound;
float gFlung;
/** How far the ropes stand apart, how deep they are cut. */
float gApart;
float gWeave;
float gFine;
float gFray;
vec3 gBands;
/** The bars gone by, each one's step taken in its first half: what travels, travels on the downbeat. */
float gStep;
/** The bars of this build-up, stepped the same way, 0 outside one: it goes on rising however long the build is. */
float gClimb;

// What the last map read saw: which strand and rope, how far round the ring, where in the finest rope.
vec2 gWho;
float gAlong;
vec2 gFibre;
vec2 gStrand;
vec2 gAcross;

const float FLOOR = -1.55;

void sinewSteps() {
    float ease = smoothstep(0.0, 0.5, clamp(SND_BAR_PHASE, 0.0, 1.0));
    gStep = max(SND_BAR_COUNT + ease - 1.0, 0.0);
    gClimb = abs(SND_SECTION_STATE - 2.0) < 0.5 ? (SND_SECTION_BARS + ease) * smoothstep(0.0, 0.5, gBuild) : 0.0;
    float early = 0.2 * gBuild;
    gWound = early + (1.0 - early) * (1.0 - exp(-0.5 * gClimb));
    gFlung = 0.0;
    if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
        float open = smoothstep(0.0, 0.45, bars);
        gFlung = open * (1.0 - smoothstep(6.0, 12.0, bars));
        // On the drop all of it is let go at a rush, not at a cut.
        if (bars < 1.0) gClimb = 5.0 * (1.0 - open);
        gWound = max(gWound, 0.92 * (1.0 - open));
    }
}

vec4 knotOf(int i) {
    if (i == 0) return vec4(2.0, 0.37, 0.00, 0.00);
    if (i == 1) return vec4(5.0, 0.30, 0.13, 0.08);
    if (i == 2) return vec4(4.0, 0.42, 0.00, 0.24);
    if (i == 3) return vec4(1.0, 0.34, 0.16, 0.30);
    return vec4(7.0, 0.35, -0.10, 0.00);
}

void sinewSetup() {
    gPulse = 1.0 + (uKnob[0] < 0.5 ? 1.9 : 2.6) * neonKnob(0);
    float walk = mod(0.5 * gStep + 5.0 * hollowPhase(60.0) + 1.2 * hollowPhrase(31.0) + 3.0 * neonKnob(4) + 2.0 * gHollowForm + 5.0, 5.0);
    int a = int(walk);
    gKnot = mix(knotOf(a), knotOf((a + 1) % 5), smoothstep(0.30, 1.0, walk - float(a)));
    // What each bar of the build adds: it is wound a turn on, drawn in, hauled up, and comes apart.
    float drawn = smoothstep(0.3, 3.6, gClimb);
    gKnot = mix(gKnot, vec4(5.0 + 3.0 * sin(0.7854 * (gStep - 10.0)), 0.33, 0.05, 0.20 * sin(1.5708 * gStep)), gFlung);
    gKnot.x = mix(gKnot.x, 3.0, 0.8 * drawn) + 0.9 * gClimb / (1.0 + 0.05 * gClimb);
    gKnot.yzw *= vec3(1.0 - 0.08 * drawn, 1.0 - drawn, 1.0 - 0.7 * drawn);
    gKnot.y *= 1.0 + 0.10 * gHollowSwell * gPulse + 0.10 * gKickBounce * gPulse;
    gPetals = 0.21 * gFlung;
    gRing = 0.94 - 0.05 * drawn + 0.12 * gFlung + 0.03 * gKickBounce * gPulse;
    gCord = 0.158 - 0.012 * drawn;
    gBands = 0.42 * min(gPulse, 2.0) * gDrive * vec3(sndShaped(SND_LOW), sndShaped(SND_MIDDLE), gHat);
    gWeave = clamp(1.7 * uKnob[1], 0.0, 1.0);
    gFine = clamp(2.0 * uKnob[1] - 1.0, 0.0, 1.0);
    gApart = clamp(1.5 * uKnob[2] * uKnob[2] - 0.12, 0.0, 1.3) + 0.72 * smoothstep(0.2, 3.2, gClimb) + 0.10 * gSnare * gPulse;
    gFray = gHollowChaos;
    gReach = gKnot.y + abs(gKnot.z) + abs(gKnot.w) + gPetals + gCord * (1.4 + 1.1 * gApart) * 1.25 + 0.02 + 0.08 * gFray;

    // It turns on its cord as it is wound, and swings.
    float beat = sin(3.14159265 * gBeats) * gDrive;
    float yaw = 0.55 * sin(1.05 * gStep + 0.6) * (1.0 - 0.6 * gFlung) + 0.10 * sin(HOLLOW_TAU * hollowPhase(330.0)) + 0.30 * drawn * sin(1.9 * gStep);
    float roll = 0.05 * beat + 0.10 * gSnareBounce * gPulse;
    float nod = 0.16 * sin(0.77 * gStep + 2.0) - 0.22 * gFlung;
    float cy = cos(yaw), sy = sin(yaw), cz = cos(roll), sz = sin(roll), cx = cos(nod), sx = sin(nod);
    gFace = mat3(cy, 0.0, sy, 0.0, 1.0, 0.0, -sy, 0.0, cy) * mat3(1.0, 0.0, 0.0, 0.0, cx, sx, 0.0, -sx, cx) * mat3(cz, -sz, 0.0, sz, cz, 0.0, 0.0, 0.0, 1.0);
    float lift = 0.30 * smoothstep(1.0, 2.6, gClimb) + 0.05 * sin(3.14159265 * gStep) * smoothstep(2.0, 3.0, gClimb) + 0.10 * gFlung;
    gHang = vec3(0.0, 0.20 + lift + 0.94, 0.0);
}

/** From the world to the knot, whose ring lies about the origin with its collar straight up. */
vec3 toKnot(vec3 p) {
    return (p - gHang) * gFace + vec3(0.0, 0.94, 0.0);
}

vec2 turned(vec2 q, float a) {
    float c = cos(a), s = sin(a);
    return vec2(c * q.x + s * q.y, c * q.y - s * q.x);
}

/** To the nearest of three, by turning alone, so that a strand meets itself all the way round. */
vec2 oneOf3(vec2 q, out float which) {
    which = 0.0;
    vec2 b = vec2(-0.5 * q.x + 0.8660254 * q.y, -0.5 * q.y - 0.8660254 * q.x);
    vec2 c = vec2(-0.5 * q.x - 0.8660254 * q.y, -0.5 * q.y + 0.8660254 * q.x);
    if (b.x > q.x && b.x >= c.x) {
        which = 1.0;
        return b;
    }
    if (c.x > q.x) {
        which = 2.0;
        return c;
    }
    return q;
}

float hollowMap(vec3 p) {
    if (gFray != 0.0) p += gFray * 0.045 * sin(7.0 * p.yzx + 4.0 * sin(3.0 * p.zxy) + uTime * HOLLOW_RATE(1500) + vec3(0.0, 2.1, 4.2));
    float r = length(p.xy);
    vec2 c = vec2(r - gRing, p.z);
    float cl = length(c);
    gHollowMat = 0.0;
    float d = cl - gReach;
    // The collar.
    vec2 k = vec2(abs(p.x) - 0.085 - 0.02 * gFlung, length(vec2(p.y - gRing, p.z)) - gCord * 1.42);
    k.y -= 0.022 * abs(sin(46.0 * p.x));
    float collar = p.y > 0.0 ? length(max(k, 0.0)) + min(max(k.x, k.y), 0.0) - 0.012 : 1.0e3;
    if (d > 0.10) {
        if (collar < d) {
            gHollowMat = 1.0;
            return collar * 0.85;
        }
        return d;
    }
    r = max(r, 1.0e-3);
    float at = atan(p.x, -p.y);
    float s1 = p.x / r;
    float c1 = -p.y / r;
    float c2 = c1 * c1;
    // The collar binds the strands: there, and there alone, they can slip.
    float bind = smoothstep(0.62, 0.08, 3.14159265 - abs(at));
    float free = 1.0 - bind;
    c.x -= free * (gKnot.z * c1 * (4.0 * c2 - 3.0) + gPetals * c1 * (16.0 * c2 * c2 - 20.0 * c2 + 5.0));
    c.y -= free * gKnot.w * 2.0 * s1 * c1;
    float wide = gKnot.y * (1.0 - 0.80 * bind);
    float open = gApart * free;
    float swell = 1.0 + dot(gBands, vec3(max(c1, 0.0) * c2, s1 * s1 * s1 * s1, max(-c1, 0.0) * c2) * free);
    float cord = gCord * swell * (1.0 - 0.10 * bind);

    vec3 who;
    vec2 q = oneOf3(turned(c, at * gKnot.x / 3.0 + 0.4), who.x);
    q.x -= wide;
    // Cut straight across the ring a winding strand is an oval: this makes it round again.
    float steep = gKnot.x * wide * free / 3.0;
    float r2in = 1.0 / max(r * r, 0.16);
    q.y /= min(sqrt(1.0 + steep * steep * r2in), max(0.78 * wide / cord, 1.0));
    steep = 1.6 * abs(gKnot.z) + 1.2 * abs(gKnot.w) + 2.5 * gPetals;
    float lay = 0.90 / sqrt(1.0 + steep * steep * r2in);
    float d1 = length(q) - cord;
    float hull = d1 - cord * open * 1.1;
    d = hull;
    gAcross = q;
    if (hull < 0.05) {
        vec2 mid = q;
        float r1 = cord * (0.52 - 0.16 * open);
        float turns = 5.0 * at;
        q = oneOf3(turned(q, -turns), who.y);
        q.x -= cord * (0.50 + 0.75 * open);
        gStrand = q / r1;
        q = oneOf3(turned(q, 2.4 * turns), who.z);
        float r2 = r1 * (0.54 - 0.10 * open - 0.12 * gFine);
        q.x -= r1 * (0.50 + 0.35 * open + 0.12 * gFine);
        gFibre = q / r2;
        float cut = length(q) - r2;
        d = mix(d1, max(cut, hull), max(gWeave, smoothstep(0.30, 0.60, open)));
        // What burns inside when they part.
        if (open > 0.05) {
            float core = length(mid) - cord * (0.10 + 0.14 * min(open, 1.0));
            if (core < d) {
                d = core;
                gHollowMat = 2.0;
            }
        }
        lay *= 0.92;
    }
    d *= lay;
    gWho = who.xy;
    gAlong = at;
    if (collar < d) {
        d = collar * 0.85;
        gHollowMat = 1.0;
    }
    return d;
}

float sinewField(vec3 p) {
    float m = 0.0;
    // One map call in a loop, as lib_hollow_march's hollowField: the world, then Life's births while they live.
    for (int i = min(int(uLife), 0); i < 4; i++) {
        if (i > 0 && !growBorn(i - 1)) continue;
        float c = hollowMap(i == 0 ? p : growBirthAt(i - 1, p));
        m = i == 0 ? c : min(m, growBirthDist(c));
    }
    return m;
}

/**
 * Fibres that split: round a centre at angle a, twice as many with each doubling of the distance r, each new pair
 * growing out of one. Height 0..1; `px` is how much angle a pixel covers.
 */
float splitting(float a, float r, float n0, float px) {
    float l = log2(max(r, 1.0e-3));
    float gen = floor(l);
    float n = n0 * exp2(gen);
    float one = 0.5 + 0.5 * cos(n * a);
    float two = 0.5 + 0.5 * cos(2.0 * n * a);
    float four = 0.5 + 0.5 * cos(4.0 * n * a);
    float k = smoothstep(0.0, 1.0, l - gen);
    float w = mix(sqrt(one), sqrt(two), k) * (0.72 + 0.28 * mix(two, four, k));
    return mix(0.6, w, clamp(1.5 - px * n * 1.5, 0.0, 1.0));
}

/** The liquid everything is dyed with, at q on the picture: a warp fed by a warp. The band it is in, and how folded it is there. */
vec2 tide(vec2 q) {
    float a = HOLLOW_TAU * hollowPhase(140.0);
    float b = HOLLOW_TAU * hollowPhase(230.0);
    float stir = 0.55 + 0.5 * gHollowFlow + 0.18 * gHollowSwell * gPulse + 0.20 * gWound;
    vec2 p = q * 1.5;
    vec2 w = p + stir * vec2(sin(1.9 * p.y + a) + 0.5 * sin(3.1 * p.x - b), sin(1.7 * p.x - a + 1.0) + 0.5 * sin(2.9 * p.y + b));
    vec2 v = p + stir * vec2(sin(1.6 * w.y - b + 0.35 * gStep), sin(1.8 * w.x + a));
    v += 0.35 * stir * vec2(sin(3.3 * v.y + b), sin(3.7 * v.x - a));
    float band = 0.45 * length(v) + 0.22 * sin(1.3 * v.x + 0.8 * v.y) - 0.25 * gStep;
    return vec2(band, 0.5 + 0.5 * sin(2.0 * w.x + 2.0 * v.y));
}

vec3 gDeep;
vec3 gFlesh;
vec3 gWarm;
vec3 gOdd;
vec3 gLight;

/** The dye itself: three neighbouring colours in smooth bands, a thin vein of the stranger between them. */
vec3 dye(vec2 f, float px) {
    float x = 0.5 + 0.5 * sin(HOLLOW_TAU * f.x);
    vec3 c = mix(gDeep, gFlesh, smoothstep(0.10, 0.55, x));
    c = mix(c, gWarm, smoothstep(0.62, 0.95, x));
    float vein = abs(fract(2.0 * f.x + 0.25) - 0.5);
    c = mix(c, gOdd, smoothstep(0.055 + px, 0.015, vein) * 0.75 * f.y);
    // Oil: fine contours riding on the broad ones.
    float fine = 0.5 + 0.5 * cos(HOLLOW_TAU * 7.0 * f.x);
    return c * mix(1.0, 0.55 + 0.6 * fine, clamp(1.0 - 9.0 * px, 0.0, 1.0));
}

/** Where direction d falls on the picture, mirrored left on right as far as the section wants. */
vec2 onPicture(vec3 d) {
    vec2 q = d.xy / max(0.30, d.z + 0.45) - vec2(0.0, 0.16);
    float mirror = smoothstep(0.35, 0.65, hollowSection(7.0) + 0.6 * gFlung);
    q.x = mix(q.x, sqrt(q.x * q.x + 0.0016), mirror);
    return q;
}

/** The chamber: one iris of muscle round the cleft the light comes from, its stripes running ever outward. */
vec3 chamber(vec3 d, vec2 q, vec2 f, vec3 stain) {
    float r = length(q * vec2(1.0, 0.62));
    float a = atan(q.x, q.y);
    float open = 0.06 + 0.03 * gHollowSwell + 0.06 * gFlung - 0.04 * gWound + 0.04 * gKickBounce * gPulse;
    float px = 1.2 / uResolution.y / max(r, 0.05);
    float h = splitting(a + 0.45 * (f.y - 0.5) * min(r, 1.0), r * 4.0, 22.0, px);
    h = smoothstep(0.15, 1.0, h);
    // Stripes across the fibres, as in muscle: each bows forward over the round of its own fibre.
    float wave = 3.2 * log2(max(r, 0.02)) + 0.55 * h + 1.6 * f.x - 0.5 * gStep - 6.0 * hollowPhase(420.0);
    float band = abs(fract(wave) - 0.5);
    float soft = 0.04 + 5.0 * px;
    float dark = smoothstep(0.17 - soft, 0.17 + soft, band);
    float thread = smoothstep(0.045 + 5.0 * px, 0.0, abs(band - 0.17)) / (1.0 + 60.0 * px);
    float lit = clamp(1.6 * open / (0.05 + r * r * 0.9), 0.0, 1.0);
    vec3 col = stain * stain * (0.10 + 0.75 * lit) * (0.12 + 1.0 * h) * (0.30 + 0.85 * dark);
    col += mix(stain, gOdd, f.y) * thread * h * (0.20 + 0.60 * lit) * gHollowGlow;
    col += gLight * smoothstep(open + 0.08, open - 0.05, r) * (0.35 + 0.55 * h);
    col += gLight * exp(-9.0 * max(r - open, 0.0)) * 0.22 * h;
    // The spectrum runs out along the fibres, low in the middle.
    float s = sndSpectrum(clamp(r * 0.55, 0.0, 1.0)) * gDrive;
    return col + stain * h * h * dark * s * s * 0.6;
}

/**
 * The twelve cords, at q on the ring's own plane: each a straight line touching the circle of radius c. x how near the
 * nearest is, y which, z how far along it from where it touches; `way` picks the half of it, over or under.
 */
vec3 cordAt(vec2 q, float c, float way) {
    float l = max(length(q), 1.0e-3);
    float a = atan(q.y, q.x) + way * acos(min(c / l, 1.0));
    float k = floor(a * 12.0 / HOLLOW_TAU + 0.5);
    float n = k * HOLLOW_TAU / 12.0;
    return vec3(dot(q, vec2(cos(n), sin(n))) - c, mod(k, 12.0), sqrt(max(l * l - c * c, 0.0)));
}

void main() {
    vec2 uv = view();
    hollowSetup();
    sinewSteps();
    float hall = clamp(uKnob[5], 0.0, 1.0);
    // The eye walks round it, a stage a bar.
    float lean = (0.42 * sin(0.57 * gStep + 0.3) + 0.12 * sin(HOLLOW_TAU * hollowPhase(120.0)) + 0.12 * gPan) * (1.0 - 0.5 * gFlung);
    float nod = 0.02 + 0.12 * sin(0.83 * gStep);
    mat3 b = uCamBasis;
    float away = mix(2.3, 7.4, hall * hall * 0.35 + hall * 0.65) * uCamFocal / 1.6 / pow(clamp(uSceneView.x, 0.3, 1.0), 0.62);
    away *= 1.0 - 0.15 * uCamDolly - 0.03 * gKick * gPulse + (0.20 * cos(0.71 * gStep) - 0.10) * (1.0 - gFlung) * (1.0 - 0.6 * gWound) - 0.26 * smoothstep(0.5, 4.5, gClimb);
    vec3 ro = -b[2] * away;
    vec3 rd = b * normalize(vec3(uv, uCamFocal));
    ro.yz = hollowRot(nod) * ro.yz;
    rd.yz = hollowRot(nod) * rd.yz;
    ro.xz = hollowRot(lean) * ro.xz;
    rd.xz = hollowRot(lean) * rd.xz;
    ro.y = max(ro.y + 0.18, FLOOR + 0.35);
    sinewSetup();
    // Everything of the knot is met in the knot's own frame.
    vec3 lo = toKnot(ro);
    vec3 ld = rd * gFace;
    growSetup(lo, 1.5 * away, true);
    gGrowBasis = transpose(gFace) * b;
    gEye = lo;
    float pixel = 1.0 / (uCamFocal * uResolution.y * 0.5);

    // One family of colour and one stranger to it, turning over as the bars go by.
    float tone = gHollowTone + 0.035 * gStep;
    gDeep = hollowCol(tone + 0.70);
    gFlesh = hollowCol(tone + 0.54);
    gWarm = hollowCol(tone + 0.42);
    gOdd = hollowCol(tone + 0.04);
    gLight = mix(vec3(1.0, 0.80, 0.54), gWarm, 0.40) * 1.05;
    vec3 ivory = vec3(1.0, 0.90, 0.76);
    vec3 gold = vec3(1.0, 0.70, 0.30);
    float skin = clamp(uKnob[3], 0.0, 1.0);

    float n = HOLLOW_STEPS;
    float t = 0.05;
    float stride = 0.80 / (1.0 + 0.35 * min(gApart, 1.0) + 0.9 * gFray);
    float tf = rd.y < -1.0e-3 ? (FLOOR - ro.y) / rd.y : 1.0e3;
    float far = min(tf, away + 4.0);
    // Only inside the ball that holds it, unless Life has set others about.
    if (!growBorn(0) && !growBorn(1) && !growBorn(2)) {
        float ball = gRing + gReach;
        float m = dot(lo, ld);
        float h = m * m - dot(lo, lo) + ball * ball;
        h = h > 0.0 ? sqrt(h) : -1.0;
        t = h > 0.0 ? max(-m - h, t) : 1.0e3;
        far = min(far, -m + h);
    }
    t += 0.05 * hollowDither();
    bool hit = false;
    float steps = 0.0;
    for (int i = 0; i < HOLLOW_MAX_STEPS; i++) {
        if (float(i) >= n || t > far) break;
        float d = sinewField(lo + ld * t);
        if (d < 0.8 * pixel * t + 0.0005) {
            hit = true;
            break;
        }
        t += d * stride;
        steps += 1.0;
    }
    vec2 q = onPicture(rd);
    // The kick goes out through all the colour as a ring.
    float ring = length(q) - 1.5 * (1.0 - gKick);
    q *= 1.0 - 0.12 * exp(-26.0 * ring * ring) * gKick * gPulse;
    float grainPx = 1.5 / uResolution.y;
    vec3 col;
    vec3 key = normalize(vec3(-0.55, 0.75, -0.65));
    vec3 cleft = vec3(0.0, 1.0, 6.0);
    if (hit) {
        vec3 p = lo + ld * t;
        float mat = gHollowMat;
        vec2 who = gWho;
        float at = gAlong;
        vec2 fibre = gFibre;
        vec2 strand = gStrand;
        vec2 e = vec2(1.0, -1.0) * max(0.7 * pixel * t, 0.0008);
        vec3 g = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 k = i == 0 ? e.xyy : i == 1 ? e.yyx : i == 2 ? e.yxy : e.xxx;
            g += k * sinewField(p + k);
        }
        vec3 local = length(g) > 1.0e-9 ? normalize(g) : -ld;
        vec3 nor = gFace * local;
        vec3 w = ro + rd * t;
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 2.5);
        // Down between the strands it is dark.
        float occ = clamp(1.05 - steps / 60.0, 0.25, 1.0) * mix(1.0, smoothstep(-1.1, 0.5, strand.x), 0.65 * gWeave * step(mat, 0.5));
        // The way the fibres run: round the ring, and round its tube with the winding.
        float r = max(length(p.xy), 1.0e-3);
        vec3 out1 = vec3(p.xy / r, 0.0);
        vec3 round1 = vec3(-p.y, p.x, 0.0) / r;
        vec2 c = vec2(r - gRing, p.z);
        vec3 grain = normalize(round1 * r + (gKnot.x / 3.0) * (vec3(0.0, 0.0, c.x) - out1 * c.y));
        grain = gFace * normalize(grain - 0.45 * cross(grain, local));
        // Threads finer than the rope is cut: two more splittings, each gone before it is finer than a pixel.
        float a = atan(fibre.y, fibre.x + 1.0e-6);
        float px = pixel * t / (gCord * 0.27);
        float thread = mix(0.5, 0.5 + 0.5 * sin(5.0 * a + 40.0 * at), clamp(1.4 - 2.5 * px, 0.0, 1.0));
        float finer = mix(0.5, 0.5 + 0.5 * sin(13.0 * a + 97.0 * at), clamp(1.2 - 6.0 * px, 0.0, 1.0));
        float fib = 0.6 * thread + 0.4 * finer;
        // One rope in each strand is tendon; the others take the tide, bent by their own roundness.
        float tendon = 0.85 * step(who.y, 0.5) * smoothstep(0.1, 0.6, gWeave) + 0.35 * smoothstep(0.7, 0.2, 3.14159265 - abs(at));
        vec2 f = tide(q + 0.30 * nor.xy * ndv);
        vec3 dyed = dye(f + vec2(0.10 * who.x, 0.0), grainPx * 2.0);
        vec3 base = mix(dyed, ivory, 0.80 * min(tendon, 1.0));
        base = mix(dot(base, vec3(0.4, 0.4, 0.2)) * vec3(1.25, 0.72, 0.62), base, smoothstep(0.0, 0.4, skin));
        float gilt = smoothstep(0.55, 1.0, skin) * (0.4 + 0.6 * fib);
        base = mix(base, gold, gilt);
        base *= 0.25 + 1.05 * fib;
        float gloss = 0.5 + 0.8 * gilt;
        if (mat > 0.5 && mat < 1.5) {
            base = mix(gold, gOdd, 0.25) * (0.5 + 0.5 * abs(sin(46.0 * p.x)));
            grain = gFace * normalize(cross(local, vec3(1.0, 0.0, 0.0)) + vec3(1.0e-3));
            gloss = 1.4;
            occ = 1.0;
        }
        // Light slides off fibres as off hair: bright where they lie across it.
        float kd = clamp(dot(nor, key) * 0.75 + 0.25, 0.0, 1.0);
        vec3 toCleft = normalize(cleft - w);
        float behind = clamp(dot(nor, toCleft) * 0.6 + 0.4, 0.0, 1.0);
        float th = dot(grain, normalize(key - rd));
        float sheen = pow(clamp(1.0 - th * th, 0.0, 1.0), 40.0) * clamp(dot(nor, key) + 0.3, 0.0, 1.0);
        col = base * (ivory * 1.05 * kd + gLight * 1.1 * behind * (0.25 + rim) + gDeep * 0.22) * occ;
        col += mix(gLight, base, 0.4) * sheen * gloss * 0.60 * occ;
        col += gLight * rim * (0.20 + 0.8 * clamp(dot(rd, toCleft), 0.0, 1.0)) * occ;
        // The kick runs up both sides from the foot to the collar; hats run along the threads.
        float climb = abs(at) - 3.6 * (1.0 - gKick);
        col += gOdd * exp(-9.0 * climb * climb) * gKick * gPulse * 0.75 * (0.4 + 0.6 * fib) * gHollowGlow;
        col += ivory * gHat * gPulse * 0.45 * pow(0.5 + 0.5 * cos(4.0 * at + 2.1 * who.x + 1.3 * who.y - HOLLOW_TAU * gBeats), 8.0) * finer;
        // Lit from the core where the ropes have parted.
        float inner = min(gApart, 1.2) * step(mat, 0.5);
        col += (gLight * 0.12 + gOdd * 0.75) * inner * smoothstep(0.2, -0.9, strand.x) * 0.42;
        if (mat > 1.5) col = mix(gOdd * gOdd, gLight * 0.6 + 0.6 * gOdd, 0.8 * ndv * ndv * ndv) * (0.45 + 0.6 * ndv) * (1.0 + 0.6 * gKick * gPulse);
        // What is far, or seen edge on, sinks back into the pattern.
        float gone = max(t - away * 0.95, 0.0);
        col = mix(col, dyed * 0.35, 1.0 - exp(-0.09 * gone * gone));
    } else {
        vec2 f = tide(q);
        col = chamber(rd, q, f, dye(f, grainPx));
        t = 1.0e3;
        if (tf < 40.0) {
            // The floor: roots, splitting as they go out from under it, wet with the light behind, dyed by the same tide.
            t = tf;
            vec3 p = ro + rd * tf;
            float r = length(p.xz);
            float a = atan(p.x, p.z) + 0.16 * sin(2.3 * r + 1.5 * f.y);
            float px = pixel * tf / max(r, 0.2) / max(-rd.y, 0.10);
            float h = splitting(a, r * 1.4, 7.0, px);
            float slope = (h - splitting(a + 0.02, r * 1.4, 7.0, px)) * 1.4;
            // The chamber's own stripes run on across it.
            float wave1 = 2.4 * log2(max(r, 0.05)) + 0.5 * h + 1.6 * f.x - 0.5 * gStep - 6.0 * hollowPhase(420.0);
            float band = abs(fract(wave1) - 0.5);
            float soft = 0.05 + 3.0 * px;
            vec3 nor = normalize(vec3(slope * cos(a), 1.0, -slope * sin(a)));
            vec3 from = vec3(0.0, 1.6, 7.0) - p;
            vec3 l = normalize(from);
            float sheen = pow(clamp(dot(reflect(rd, nor), l), 0.0, 1.0), 14.0);
            // The ring's shadow, thrown toward the eye with its hole of light.
            vec3 so = toKnot(p);
            vec3 sl = l * gFace;
            vec2 s = so.xy - sl.xy * so.z / (abs(sl.z) > 0.05 ? sl.z : 0.05);
            float dark = smoothstep(gReach + 0.10, gReach * 0.4, abs(length(s) - gRing)) * step(so.z * sl.z, 0.0);
            vec3 dyed = dye(vec2(f.x + 0.08 * slope, f.y), grainPx * 2.0);
            vec3 ground = dyed * (0.12 + 0.75 * h) * (0.30 + 5.5 * clamp(dot(nor, l), 0.0, 1.0) / (1.0 + 0.05 * dot(from, from)));
            ground *= 0.35 + 0.80 * smoothstep(0.17 - soft, 0.17 + soft, band);
            ground += mix(dyed, gOdd, f.y) * smoothstep(soft, 0.0, abs(band - 0.17)) * 0.35 * h / (1.0 + 20.0 * px) * gHollowGlow;
            ground += gLight * sheen * (0.25 + 0.75 * h) * 0.75;
            float wave = r - 5.0 * (1.0 - gKick);
            ground += gOdd * exp(-9.0 * wave * wave) * gKick * gPulse * h * 0.8;
            ground *= 1.0 - 0.72 * dark;
            // A pool under it, lit from its core.
            ground += (gLight * 0.4 + gOdd * 0.6) * min(gApart, 1.2) * exp(-1.6 * r * r) * h * 0.5;
            col = mix(ground, col, smoothstep(2.0, 14.0, tf - away * 0.7));
        }
    }
    // The cords, on the ring's own plane, bowed by their notes.
    float tp = -lo.z / (abs(ld.z) > 1.0e-3 ? ld.z : 1.0e-3);
    if (tp > 0.0 && tp < t) {
        vec2 s = lo.xy + ld.xy * tp;
        float quick = HOLLOW_TAU * hollowPhase(42600.0);
        float iris = gRing * clamp(0.42 + 0.34 * sin(0.9 * gStep) + 0.30 * sndShaped(SND_MIDDLE) * gDrive * gPulse - 0.34 * smoothstep(0.3, 3.6, gClimb) + 0.45 * gFlung, 0.03, 0.97);
        float held = sqrt(gRing * gRing - iris * iris);
        float px = pixel * tp / max(abs(ld.z), 0.08);
        float fade = exp(-0.10 * max(tp - away * 0.8, 0.0) * max(tp - away * 0.8, 0.0)) * smoothstep(0.2, 0.9, tp);
        for (int i = min(int(uLife), 0); i < 2; i++) {
            vec3 k = cordAt(s, iris, i == 0 ? 1.0 : -1.0);
            float note = sndChroma(mod(k.y * 7.0, 12.0));
            float loud = min(note * note * gDrive * gPulse, 1.6);
            float past = k.z - held;
            float bow = past < 0.0 ? cos(1.5708 * k.z / held) : sin(min(1.2 * past, 3.14159265));
            float x = k.x - 0.060 * loud * bow * (sin(quick + k.y) + 0.5 * sin(2.0 * quick + 5.0 * k.z));
            // Outside the ring each cord splits, and splits again, into the fibres of the wall.
            float two = 0.075 * smoothstep(0.5, 2.6, past);
            float four = 0.034 * smoothstep(1.5, 3.8, past);
            float y = abs(abs(abs(x) - two) - four);
            float wide = 0.013 * (1.0 - 0.3 * smoothstep(0.5, 2.6, past));
            float soft = max(wide, px);
            float line = smoothstep(soft * 1.4, soft * 0.4, y) * wide / soft;
            vec3 tint = mix(ivory, gOdd, clamp(0.25 + loud, 0.0, 1.0));
            col = mix(col, tint * (0.50 + 1.3 * loud) * (0.6 + 0.4 * sin(90.0 * k.z + 200.0 * x)), 0.9 * line * fade);
            col += tint * smoothstep(0.065 * loud * abs(bow) + 1.0e-3, 0.0, abs(k.x)) * min(loud, 1.0) * 0.40 * gHollowGlow * fade;
            col += gOdd * exp(-30.0 * y) * (0.05 + 0.50 * loud) * gHollowGlow * fade;
        }
    }
    // The cord it hangs by: a cylinder up out of the collar.
    float aa = 1.0 - ld.y * ld.y;
    float tc = -dot(lo.xz, ld.xz) / max(aa, 1.0e-4);
    vec3 h = lo + ld * tc;
    if (tc > 0.0 && tc < t && h.y > gRing) {
        float side = (h.x * ld.z - h.z * ld.x) / sqrt(max(aa, 1.0e-4));
        float x = side / 0.050;
        float cover = smoothstep(1.0 + pixel * tc / 0.05, 1.0 - pixel * tc / 0.05, abs(x));
        float lay = 0.5 + 0.5 * sin(34.0 * h.y + 2.4 * asin(clamp(x, -1.0, 1.0)) + 6.0 * gKnot.x);
        col = mix(col, mix(ivory, gWarm, 0.4) * (0.15 + 0.85 * lay) * (0.25 + 0.75 * sqrt(max(1.0 - x * x, 0.0))) * exp(-0.35 * (h.y - gRing)), cover);
    }
    float edge = dot(vUv - 0.5, vUv - 0.5);
    col *= 1.0 - 0.7 * edge;
    fragColor = hollowFinish(col, 1.05 / (1.0 + 1.1 * max(uIntensity - 1.0, 0.0)));
}
