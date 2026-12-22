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

// Hollow Ribs: the seraph, wheels within wheels.
//
// In a bright heaven hangs something with no face: a burning star that never stops folding itself, and round it
// six great ribs. They are wheels when they close and wings when they part, and it cannot decide what it is: a
// gyroscope, a ribcage breathing round its heart, a melon of meridians, a deep well of hoops, a mandala, six pairs
// of wings. Every rib is a ribbon of bone lace with a rail on either edge, each with a pattern of its own, and
// the ribbons turn over on themselves as they go round. Behind it, faint and enormous, stand the wheels it is
// itself a rib of, and under it a sea of feathers.
//
// Music: each phrase it takes another form. The kick bursts from the heart and runs out through the ribs, each
// swelling as it is passed; the snare jerks odd ribs one way round and even ones the other; every rib wears the
// spectrum round its rim as the length and light of its feathers; hats light the lace. The build-up climbs
// a bar at a time: the ribs come into one plane, the feathers fold, every ribbon turns over, the star swells, the
// wheels wind against each other; on the drop they fly open as wings and beat with the bars. Every bar the eye
// takes a step round it. The mids fold the star. In silence it hangs nearly still.
// Morph moves it on through its forms, Warp writhes the ribbons, Turbulence shakes the lace loose.
// The knobs: 0 PULSE "Heart kick" how hard the music strikes it; 1 TEXTURE "Plumage" bare hoops to long plumage and thin lace;
// 2 FLOW "Writhe" flat wheels to ribbons turning over and over; 3 TONE "Heaven" dusk, day, blazing pearl;
// 4 BUILD "Which form" the form it holds; 5 SPACE "Distance" among its ribs to far across the sea.
// Cost: at most 90 map reads of six ribs, a lace of 4 folds only for a rib that is near; no noise.

#define RIBS 6

/** Each rib: middle and radius; half width, own turn, first twist, lace stroke; its frame; its lace. */
vec4 gRib[RIBS];
vec4 gBand[RIBS];
vec3 gFrameX[RIBS];
vec3 gFrameY[RIBS];
vec3 gAxis[RIBS];
vec4 gLace[RIBS];
/** How long its feathers are, in half widths; how they lean; how many. */
vec3 gPlume[RIBS];
float gPulse;
float gOpen;
float gWound;
/** The bars gone by, each one's step taken in its first half: what travels, travels on the downbeat. */
float gStep;
/** The bars of this build-up, stepped the same way, 0 outside one: it goes on rising however long the build is. */
float gClimb;
float gWrithe;
/** How far the spectrum can lengthen a feather. */
float gReach;
/** A ball that holds all of it. */
float gWhole;
/** The light that leaks from each rib, and from the star. */
vec3 gTint[RIBS + 1];
vec3 gMid;
float gStarR;
mat2 gStarA;
mat2 gStarB;

// What the last map read saw: which rib (or 6 the star), round it, across it, its orbit.
float gWho;
float gRound;
float gAcross;
float gTrap;
/** Where in a feather: across it -0.5..0.5, along it 0..1; along is -1 on the ribbon itself. */
vec2 gQuill;
/** Light gathered from the rails and the star passed on the way. */
vec3 gGlow;

/** Form x of the six: yaw and pitch and their steps from rib to rib; roll, its step, how far out, how far up; how far back, ball or barrel. */
void formAt(float x, out vec4 a, out vec4 b, out vec2 c) {
    x = mod(x, 6.0);
    int i = int(x);
    float f = smoothstep(0.15, 1.0, x - float(i));
    int j = (i + 1) % 6;
    vec4 ta[6];
    ta[0] = vec4(0.50, 0.55, 0.30, 0.62);
    ta[1] = vec4(0.00, 0.00, 1.32, 0.05);
    ta[2] = vec4(0.30, 0.05, 0.10, 0.06);
    ta[3] = vec4(1.30, 0.52, 0.12, 0.00);
    ta[4] = vec4(0.12, 0.05, 0.10, 0.02);
    ta[5] = vec4(0.45, -0.10, 0.60, -0.42);
    vec4 tb[6];
    tb[0] = vec4(0.00, 0.10, 0.00, 0.00);
    tb[1] = vec4(0.00, 0.00, 0.10, 0.33);
    tb[2] = vec4(0.30, 0.50, 0.95, 0.00);
    tb[3] = vec4(0.00, 0.00, 0.00, 0.00);
    tb[4] = vec4(0.00, 0.26, 0.10, 0.00);
    tb[5] = vec4(0.70, 0.30, 0.55, 0.10);
    vec2 tc[6];
    tc[0] = vec2(0.0, 0.0);
    tc[1] = vec2(0.0, 1.0);
    tc[2] = vec2(0.05, 0.6);
    tc[3] = vec2(0.0, 0.7);
    tc[4] = vec2(0.42, 0.0);
    tc[5] = vec2(0.0, 0.4);
    a = mix(ta[i], ta[j], f);
    b = mix(tb[i], tb[j], f);
    c = mix(tc[i], tc[j], f);
}

void ribsSetup() {
    gPulse = 1.0 + (uKnob[0] < 0.5 ? 1.9 : 2.6) * neonKnob(0);
    float ease = smoothstep(0.0, 0.5, clamp(SND_BAR_PHASE, 0.0, 1.0));
    gStep = max(SND_BAR_COUNT + ease - 1.0, 0.0);
    gClimb = abs(SND_SECTION_STATE - 2.0) < 0.5 ? (SND_SECTION_BARS + ease) * smoothstep(0.0, 0.5, gBuild) : 0.0;
    // On the drop all of it unwinds at a rush, not at a cut.
    if (abs(SND_SECTION_STATE - 3.0) < 0.5 && SND_SECTION_BARS < 0.5) gClimb = 5.0 * (1.0 - smoothstep(0.0, 0.45, clamp(SND_BAR_PHASE, 0.0, 1.0)));
    float early = 0.25 * gBuild;
    gWound = early + (1.0 - early) * (1.0 - exp(-0.5 * gClimb));
    gOpen = 0.0;
    if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
        gOpen = smoothstep(0.0, 0.35, bars) * (1.0 - smoothstep(6.0, 12.0, bars));
        gWound = max(gWound, 1.0 - smoothstep(0.0, 0.35, bars));
    }
    gOpen = max(gOpen, gDrop);
    vec4 a;
    vec4 b;
    vec2 c;
    formAt(6.0 * hollowPhase(50.0) + 0.42 * gStep + 1.5 * hollowPhrase(17.0) + 5.0 * neonKnob(4) + 1.2 * gHollowForm + 0.6, a, b, c);
    // The build-up calls them into one plane, the drop throws them open as wings.
    a = mix(a, vec4(0.0), gWound);
    b = mix(b, vec4(0.0), gWound);
    c = mix(c, vec2(0.0), gWound);
    a = mix(a, vec4(0.42, 0.04, 0.05, 0.05), gOpen);
    b = mix(b, vec4(-0.62, 0.46, 1.06, 0.0), gOpen);
    c = mix(c, vec2(0.06, 0.45), gOpen);
    gMid.y -= 0.30 * b.z * max(sin(b.x + 2.5 * b.y), 0.0);
    // What each bar of the build adds: the feathers fold, the ribbons turn over, the star swallows light, all wheel round.
    float fold = smoothstep(0.6, 1.6, gClimb);
    float flip = smoothstep(1.6, 2.6, gClimb);
    float roll0 = 0.35 * max(gClimb - 2.0, 0.0);
    float beat = sin(HOLLOW_TAU * 0.5 * gBars) * gDrive;
    gWrithe = 1.7 * clamp(uKnob[2], 0.0, 1.0) * clamp(uKnob[2], 0.0, 1.0) + 0.9 * gHollowFlow * gHollowFlow;
    gReach = 1.0 + 0.7 * gPulse * gDrive;
    float wave = 2.6 * (1.0 - gKick);
    for (int i = min(int(uLife), 0); i < RIBS; i++) {
        float k = float(i);
        float j = k - 2.5;
        float side = i % 2 == 0 ? 1.0 : -1.0;
        float nest = (0.52 + 0.21 * k) * (1.0 - 0.22 * gWound);
        float barrel = 1.12 * sqrt(max(1.0 - j * j / 9.5, 0.0));
        float r = mix(nest, barrel, c.y) * (1.0 + (0.05 * gHollowSwell + 0.07 * gThump * side) * gPulse);
        float hitBy = exp(-9.0 * (r - wave) * (r - wave)) * smoothstep(0.0, 0.2, gKick);
        r *= 1.0 + 0.13 * hitBy * gPulse;
        float slow = sin(HOLLOW_TAU * hollowPhase(150.0 + 37.0 * k) + 1.7 * k);
        float yaw = a.x + a.y * k + 0.16 * slow * (1.0 - gWound) + 0.22 * gOpen * beat;
        float pitch = a.z + a.w * k + 0.12 * sin(HOLLOW_TAU * hollowPhase(110.0 + 29.0 * k) + k) * (1.0 - gWound);
        float roll = b.x + b.y * k + roll0 * side + 0.10 * gOpen * beat * (1.0 - 0.3 * k) + 0.08 * gSnareBounce * gPulse * side;
        vec2 out2 = vec2(cos(roll), sin(roll)) * b.z * r;
        gRib[i] = vec4(out2.x, out2.y - b.w * j, c.x * j * 2.0, r);
        float cy = cos(yaw), sy = sin(yaw), cp = cos(pitch), sp = sin(pitch), cr = cos(roll), sr = sin(roll);
        // Rows: along the rib's own x, y and axis.
        vec3 ax = vec3(cr * cy, sr, -cr * sy);
        vec3 n0 = vec3(sy, 0.0, cy);
        vec3 up = vec3(-sr * cy, cr, sr * sy);
        vec3 y1 = up * cp + n0 * sp;
        vec3 z1 = n0 * cp - up * sp;
        gFrameX[i] = ax;
        gFrameY[i] = y1;
        gAxis[i] = z1;
        float w = (0.105 + 0.035 * sin(2.3 * k + 1.0)) * (0.75 + 0.35 * r) * (1.0 + 0.5 * hitBy * gPulse);
        float turn = HOLLOW_TAU * hollowPhase(side * (90.0 + 23.0 * k)) + 0.30 * gSnareBounce * gPulse * side;
        gBand[i] = vec4(w, turn, 0.6 * side + 0.9 * slow * (1.0 - gWound) + 1.5707963 * flip * side, mix(0.42, 0.03, sqrt(clamp(uKnob[1], 0.0, 1.0))));
        float s = hollowPhase(80.0 + 11.0 * k) * HOLLOW_TAU;
        float plume = (0.7 + 1.5 * mod(k * 0.618 + 0.35, 1.0)) * (1.0 - 0.75 * fold + 0.9 * gOpen) * (1.0 + 0.25 * hitBy * gPulse) * mix(0.12, 1.9, clamp(uKnob[1], 0.0, 1.0));
        gPlume[i] = vec3(plume, 0.30 * side * (1.0 + 0.6 * slow), 16.0 + 4.0 * k);
        gLace[i] = vec4(0.62 + 0.16 * sin(s + 2.0 * k), 0.40 + 0.20 * cos(s + 1.3 * k), 0.55 + 0.5 * sin(1.7 * k + 0.5 * sin(s)), 8.0 + 3.0 * mod(k * 2.0, 5.0));
    }
    gWhole = 0.4;
    for (int i = min(int(uLife), 0); i < RIBS; i++) {
        gWhole = max(gWhole, length(gRib[i].xyz) + gRib[i].w + gBand[i].x * (1.0 + gPlume[i].x * gReach) + 0.05);
        gTint[i] = hollowCol(gHollowTone + 0.5 + 0.13 * float(i));
    }
    gTint[RIBS] = hollowCol(gHollowTone + 0.5 + 0.13 * 6.0);
    gStarR = (0.33 + 0.05 * gKickBounce * gPulse) * (1.0 - 0.30 * fold + 0.75 * flip + 0.55 * gOpen);
    gStarA = hollowRot(0.75 + 0.18 * sin(0.9 * gStep) + 0.3 * sin(HOLLOW_TAU * hollowPhase(160.0)) + 0.35 * clamp(SND_MID_ATT * 0.5, 0.0, 1.0) * gDrive);
    gStarB = hollowRot(0.95 + 0.4 * sin(HOLLOW_TAU * hollowPhase(97.0) + 1.0) + 0.25 * sin(0.6 * gStep));
}

/** The lace at q (round the rib, across it, a half width being 1): how far from a thread, each fold's threads finer than the last's. */
float lace(vec2 q, vec4 k, float thick) {
    float s = 1.0;
    float trap = 1.0e3;
    float d = 1.0e3;
    vec2 cs = vec2(cos(k.z), sin(k.z));
    for (int i = 0; i < 4; i++) {
        q = abs(q) - k.xy;
        q = vec2(cs.x * q.x + cs.y * q.y, cs.x * q.y - cs.y * q.x);
        q *= 1.5;
        s *= 1.5;
        d = min(d, (abs(q.x) - thick) / s);
        trap = min(trap, dot(q, q));
    }
    gTrap = trap;
    return d;
}

float star(vec3 p) {
    // A cross of blades, folded five times: everything from a thistle to a cut diamond.
    float s = 1.0;
    float trap = 1.0e3;
    for (int i = 0; i < 4; i++) {
        p = abs(p);
        p.xy = gStarA * p.xy;
        p.yz = gStarB * p.yz;
        p.x = abs(p.x) - 0.34;
        p *= 1.42;
        s *= 1.42;
        trap = min(trap, abs(p.y) + 0.4 * abs(p.z));
    }
    gTrap = trap;
    return (max(abs(p.y), abs(p.z)) - 0.16 + 0.06 * abs(p.x)) / s;
}

float hollowMap(vec3 p) {
    vec3 q = p - gMid;
    float d = 1.0e3;
    float shine = length(q) - gStarR;
    float ball = shine;
    if (ball < 0.05) {
        float t = min(max(star(q / gStarR * 0.9) * gStarR, ball), shine + 0.62 * gStarR);
        d = t;
        gWho = 6.0;
    } else {
        d = ball + 0.02;
        gWho = 6.0;
    }
    float trap = gTrap;
    q.x = abs(q.x);
    for (int i = 0; i < RIBS; i++) {
        vec4 rib = gRib[i];
        vec4 band = gBand[i];
        vec3 m0 = q - rib.xyz;
        float wide = band.x * (1.0 + gPlume[i].x * gReach) + 0.02;
        // Too far from the rib's own plane to matter: most of them, most of the time.
        float lz = dot(gAxis[i], m0);
        if (abs(lz) - wide > d) continue;
        // Off its plane squared is off its middle squared, less that: no need of its frame yet.
        vec2 rz = vec2(sqrt(max(dot(m0, m0) - lz * lz, 0.0)) - rib.w, lz);
        float near = length(rz) - wide;
        if (near > d) continue;
        if (near > 0.10) {
            d = near;
            gWho = float(i);
            continue;
        }
        float a = atan(dot(gFrameY[i], m0), dot(gFrameX[i], m0) + 1.0e-6);
        rz = hollowRot(band.z + gWrithe * sin(a + band.y) + 0.35 * gWrithe * sin(3.0 * a - band.y)) * rz;
        float w = band.x;
        float v = rz.x / w;
        float n = gLace[i].w;
        float cell = abs(fract((a + band.y) * n / HOLLOW_TAU) - 0.5) * HOLLOW_TAU / n * rib.w / w;
        float sheet = max(abs(rz.y) - 0.012, abs(rz.x) - w);
        // The lace itself only where the ribbon is close enough to have holes.
        if (sheet < 0.012) sheet = max(sheet, lace(vec2(cell, v), gLace[i], band.w) * w);
        float rail = length(vec2(abs(rz.x) - w, rz.y)) - 0.014 - 0.010 * smoothstep(0.2, 0.0, cell);
        float t = min(rail, sheet);
        // The feathers, out from the outer rail.
        vec2 quill = vec2(0.0, -1.0);
        if (v > 0.9) {
            vec3 pl = gPlume[i];
            float m = pl.z;
            float u = (a + band.y) * m / HOLLOW_TAU + pl.y * (v - 1.0);
            float len = pl.x * (0.80 + 0.20 * sin(5.0 * a + 2.0 * float(i))) * (1.0 + (gReach - 1.0) * min(sndSpectrum(0.04 + 0.3 * abs(a)), 1.0));
            float x = (v - 1.0) / len;
            u = fract(u) - 0.5;
            float pitch = HOLLOW_TAU / m * rib.w * (1.0 + 0.15 * v);
            float fin = (abs(u) - 0.47 * sqrt(max(1.0 - x, 0.0)) * (0.75 + 0.25 * x)) * pitch * 0.7;
            fin = max(max(fin, abs(rz.y) - 0.007), (x - 1.0) * len * w * 0.7);
            if (fin < t) {
                t = fin;
                quill = vec2(u, clamp(x, 0.0, 1.0));
            }
        }
        if (t < d) {
            gQuill = quill;
            d = t;
            gWho = float(i);
            gRound = a;
            gAcross = v;
            trap = gTrap;
        }
    }
    gTrap = trap;
    return d;
}

float ribsField(vec3 p) {
    float m = 0.0;
    // One map call in a loop: the world, then Life's births while they live.
    for (int i = min(int(uLife), 0); i < 4; i++) {
        if (i > 0 && !growBorn(i - 1)) continue;
        float c = hollowMap(i == 0 ? p : growBirthAt(i - 1, p));
        m = i == 0 ? c : min(m, growBirthDist(c));
    }
    if (gHollowChaos != 0.0) {
        vec3 s = sin(p * 9.0 + uTime * HOLLOW_RATE(1500) + vec3(0.0, 2.1, 4.2));
        m += gHollowChaos * 0.02 * (s.x * s.y + s.z);
    }
    return m;
}

/** A feather of the peacock at q: barbs, a quill, and the bright rings near its tip. */
vec3 feather(vec2 q, float hue, float fine) {
    float barbs = 0.5 + 0.5 * sin(70.0 * (q.y - 0.8 * abs(q.x)));
    float e = length((q - vec2(0.0, 0.70)) * vec2(1.7, 1.25));
    vec3 col = hollowCol(hue + 0.35 * q.y) * mix(0.75, 0.35 + 0.65 * barbs, fine);
    col = mix(col, hollowCol(hue + 0.55), smoothstep(0.36, 0.33, e));
    col = mix(col, vec3(1.0, 0.72, 0.32), smoothstep(0.29, 0.26, e));
    col = mix(col, hollowCol(hue + 0.85), smoothstep(0.21, 0.18, e));
    col = mix(col, hollowCol(hue + 0.6) * 0.15, smoothstep(0.11, 0.08, e));
    return mix(col, vec3(1.0, 0.92, 0.80), smoothstep(0.035, 0.012, abs(q.x)) * step(0.29, e) * 0.7);
}

float swell(vec2 p) {
    float a = HOLLOW_TAU * hollowPhase(260.0);
    return 0.13 * sin(1.3 * p.x + 1.1 * p.y + a) + 0.10 * sin(2.1 * p.y - 0.9 * p.x - 2.0 * a)
        + 0.10 * gHollowSwell * gPulse * sin(3.0 * length(p - vec2(0.0, gMid.z)) - 3.0 * a);
}

/** The heaven in direction d. */
vec3 heaven(vec3 d) {
    float tone = clamp(uKnob[3], 0.0, 1.0);
    float up = d.y;
    float glow = exp(-2.6 * length(d.xy - vec2(0.0, 0.05)));
    vec3 high = hollowCol(gHollowTone + 0.62);
    vec3 low = hollowCol(gHollowTone + 0.12);
    vec3 mid = hollowCol(gHollowTone + 0.36);
    vec3 col = mix(low, high, smoothstep(-0.25, 0.55, up + 0.10 * sin(3.0 * d.x + 2.0 * up)));
    col = mix(col, mid, 0.55 * exp(-18.0 * (up - 0.02) * (up - 0.02)));
    col *= mix(0.03, 0.24, tone);
    // High thin cloud, combed into feathers too.
    vec2 c = d.xy / (0.55 + abs(d.z)) * 1.6;
    c += 0.25 * sin(c.yx * 2.7 + HOLLOW_TAU * hollowPhase(60.0));
    float comb = lace(c, vec4(0.55, 0.42 + 0.1 * sin(HOLLOW_TAU * hollowPhase(33.0)), 0.7, 0.0), 0.0);
    col += mid * exp(-9.0 * comb) * exp(-0.8 * gTrap) * mix(0.05, 0.20, tone) * (0.6 + 0.8 * gHollowSwell);
    col += (mid + 0.35) * glow * mix(0.05, 0.24, tone);
    // The wheels it is itself a rib of.
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        float t = HOLLOW_TAU * hollowPhase(40.0 + 13.0 * k) + 2.1 * k;
        vec3 n = normalize(vec3(0.35 * sin(t), 0.10 + 0.25 * cos(t) + 0.12 * k, 1.0));
        float w = 0.055 + 0.03 * k;
        float v = (acos(clamp(dot(d, n), -1.0, 1.0)) - 0.40 - 0.27 * k - 0.05 * gKickBounce * gPulse) / w;
        if (abs(v) > 1.15) continue;
        vec3 e = normalize(cross(n, vec3(0.0, 0.0, 1.0)));
        float a = atan(dot(d, cross(n, e)), dot(d, e)) + 0.25 * t;
        float m = 10.0 + 4.0 * k;
        float cell = abs(fract(a * m / HOLLOW_TAU) - 0.5) * HOLLOW_TAU / m / w;
        float th = lace(vec2(cell, v), gLace[i], 0.0);
        float line = smoothstep(0.09, 0.02, th) * step(abs(v), 1.0) + smoothstep(0.10, 0.03, abs(abs(v) - 1.0));
        float s = sndSpectrum(abs(fract(a / HOLLOW_TAU) - 0.5) * 2.0) * gDrive;
        col += hollowCol(gHollowTone + 0.3 * k + 0.2 * v) * line * (0.10 + 0.55 * s) * mix(0.6, 1.1, tone);
    }
    return col;
}

void main() {
    vec2 uv = view();
    hollowSetup();
    gHollowBore = 0.12;
    vec3 ro;
    vec3 rd;
    hollowView(uv, ro, rd);
    gMid = vec3(0.0, 0.06 * sin(HOLLOW_TAU * hollowPhase(420.0)), gEye.z + mix(1.75, 5.2, clamp(uKnob[5], 0.0, 1.0)) / pow(clamp(uSceneView.x, 0.3, 1.0), 0.45) - 0.2 * gDrop);
    ribsSetup();
    // The eye goes round it, over it and under it, a stage a bar.
    float keep = (1.0 - 0.55 * gOpen) * (1.0 - 0.45 * gWound);
    float round2 = (0.95 * sin(0.62 * gStep) + 0.25 * sin(HOLLOW_TAU * hollowPhase(170.0))) * keep;
    float nod = (0.34 * sin(0.43 * gStep + 0.8) - 0.10) * keep;
    float bank = 0.30 * sin(0.37 * gStep + 2.0) * keep;
    ro = (ro - gMid) * (1.0 + 0.22 * cos(0.81 * gStep) - 0.20 * gWound + 0.10 * gOpen);
    rd.xy = hollowRot(bank) * rd.xy;
    ro.yz = hollowRot(nod) * ro.yz;
    rd.yz = hollowRot(nod) * rd.yz;
    ro.xz = hollowRot(round2) * ro.xz;
    rd.xz = hollowRot(round2) * rd.xz;
    ro += gMid;
    growSetup(ro, 3.0, true);

    // The sea of feathers under it all, row over row, heaving with the lows.
    float base = -1.50;
    float ts = 1.0e3;
    if (rd.y < -0.01) {
        ts = (base - ro.y) / rd.y;
        for (int i = 0; i < 3; i++) ts = mix(ts, (base + swell((ro + rd * min(ts, 30.0)).xz) - ro.y) / rd.y, 0.7);
    }

    float n = HOLLOW_STEPS;
    float t = 0.05 + 0.05 * hollowDither();
    float stride = 0.95 / (1.0 + 0.30 * gWrithe + 0.4 * gHollowChaos);
    float far = min(9.0, ts);
    // Only the air inside the ball that holds it needs walking, unless Life has set others about.
    bool alone = true;
    for (int i = min(int(uLife), 0); i < 3; i++) if (growBorn(i)) alone = false;
    if (alone) {
        vec3 oc = ro - gMid;
        float bq = dot(oc, rd);
        float h = bq * bq - dot(oc, oc) + gWhole * gWhole;
        if (h < 0.0) far = 0.0;
        else {
            h = sqrt(h);
            t = max(t, t - bq - h);
            far = min(far, h - bq);
        }
    }
    bool hit = false;
    float pixel = 1.0 / (uCamFocal * uResolution.y * 0.5);
    float steps = 0.0;
    vec3 aura = vec3(0.0);
    for (int i = 0; i < HOLLOW_MAX_STEPS; i++) {
        if (float(i) >= n || t > far) break;
        float d = ribsField(ro + rd * t);
        if (d < 1.2 * pixel * t + 0.0006) {
            hit = true;
            break;
        }
        float s = d * stride;
        aura += gTint[int(gWho)] * exp(-40.0 * d) * min(s, 0.05);
        t += s;
        steps += 1.0;
    }

    vec3 heart = mix(vec3(1.0, 0.72, 0.42), hollowCol(gHollowTone + 0.12), 0.35) * (1.0 + 0.6 * gOpen + 0.7 * gKick * gPulse);
    vec3 col;
    bool sea = ts < 30.0 && !hit;
    vec3 back = heaven(vec3(rd.x, abs(rd.y), rd.z));
    if (sea) {
        vec2 w = (ro + rd * ts).xz;
        float size = 0.46;
        vec2 g = w / size;
        g.y *= 1.7;
        vec3 fe = vec3(0.0);
        for (int i = -2; i <= 0; i++) {
            // Like shingles: each tip lies over the feet of the row before it.
            float row = floor(g.y) + float(i);
            float shift = 0.5 * mod(row, 2.0);
            float cx = floor(g.x + shift);
            float id = hollowHash(mod(cx + 37.0 * row, 911.0));
            // Its tip points at the eye; it reaches three rows back.
            vec2 q = vec2(g.x + shift - cx - 0.5, 1.0 - (g.y - row + 0.9 * id * 0.3) / 2.3);
            float tip = max(q.y - 0.55, 0.0) / 0.45;
            float shape = abs(q.x) / (0.5 * sqrt(max(1.0 - tip * tip, 0.0)) + 1.0e-4);
            if (shape > 1.0 || q.y < 0.0 || q.y > 1.0) continue;
            vec3 f = feather(vec2(q.x * 0.9, q.y), gHollowTone + 0.22 * id + 0.04 * row, smoothstep(6.0, 2.0, ts));
            fe = f * (0.25 + 0.75 * smoothstep(1.0, 0.75, shape)) * smoothstep(-0.05, 0.75, q.y);
        }
        float far2 = length(w - gMid.xz);
        float slope = swell(w + vec2(0.0, 0.05)) - swell(w);
        float ring = exp(-6.0 * (far2 - 3.0 * (1.0 - gKick)) * (far2 - 3.0 * (1.0 - gKick))) * smoothstep(0.0, 0.2, gKick) * gPulse;
        col = fe * (heart * (0.9 + 1.2 * ring) / (0.5 + 0.35 * far2 * far2) + hollowCol(gHollowTone + 0.62) * 0.35 + 0.12) * (1.0 - 9.0 * slope);
        float s = sndSpectrum(clamp(far2 * 0.2, 0.0, 1.0)) * gDrive;
        col += fe * s * s * 0.8;
        col = mix(back, max(col, vec3(0.0)), exp(-0.015 * ts * ts));
    } else col = back;
    if (hit) {
        vec3 p = ro + rd * t;
        float who = gWho;
        float round1 = gRound;
        float across = gAcross;
        float trap = gTrap;
        vec2 quill = gQuill;
        vec2 e = vec2(1.0, -1.0) * max(0.8 * pixel * t, 0.0008);
        vec3 g = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 k = i == 0 ? e.xyy : i == 1 ? e.yyx : i == 2 ? e.yxy : e.xxx;
            g += k * ribsField(p + k);
        }
        vec3 nor = length(g) > 1.0e-9 ? normalize(g) : -rd;
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        vec3 toStar = gMid - p;
        float sl = length(toStar);
        toStar /= max(sl, 1.0e-3);
        float occ = clamp(1.1 - steps / 90.0, 0.2, 1.0);
        vec3 r = reflect(rd, nor);
        if (who > 5.5) {
            // Blades of coloured glass, hotter toward the middle; the middle itself a small sun.
            vec3 glass = hollowCol(gHollowTone + 0.12 + 1.3 * trap);
            glass /= max(max(glass.r, max(glass.g, glass.b)), 0.3);
            float core = smoothstep(0.42, 0.36, sl / gStarR);
            col = glass * (0.10 + 0.5 * ndv * ndv + 0.9 * rim + 0.9 * exp(-2.5 * sl / gStarR)) * (0.3 + 0.7 * occ);
            col = mix(col, heart * heart * (0.35 + 1.1 * ndv * ndv) + glass * rim, core);
        } else {
            float edge = smoothstep(0.80, 0.95, abs(across));
            // Mother of pearl: the colour slides with the angle it is seen at.
            float hue = gHollowTone + 0.16 * who + 0.45 * ndv + 0.12 * sin(2.0 * round1);
            vec3 skin = mix(hollowCol(hue), hollowCol(hue + 0.38), smoothstep(0.1, 0.9, trap));
            vec3 bone = mix(vec3(0.95, 0.88, 0.80), hollowCol(hue + 0.2), 0.45);
            vec3 base = mix(skin, bone, edge);
            if (quill.y >= 0.0) base = feather(quill, hue + 0.1, smoothstep(5.0, 1.5, t));
            float lit = clamp(dot(nor, toStar) * 0.6 + 0.4, 0.0, 1.0) / (0.35 + 0.7 * sl * sl);
            float inlay = smoothstep(0.10, 0.04, abs(trap - 0.28)) * step(quill.y, -0.5) * (1.0 - edge);
            base = mix(base, vec3(1.0, 0.70, 0.30), inlay);
            col = base * (heart * 1.5 * lit + hollowCol(gHollowTone + 0.62) * 0.22 * (0.5 + 0.5 * nor.y) + 0.03) * occ;
            float spec = pow(clamp(dot(r, normalize(vec3(-0.4, 0.8, -0.45))), 0.0, 1.0), 24.0);
            float sheen = 0.5 + 0.5 * sin(9.0 * r.y + 4.0 * r.x);
            col += (0.6 * spec * (1.0 + 2.0 * inlay) + (0.12 + 0.6 * rim) * sheen * sheen) * mix(vec3(1.0), hollowCol(hue + 0.7), 0.65) * occ;
            float s = sndSpectrum(0.04 + 0.9 * abs(round1) / 3.14159265) * gDrive;
            col += skin * (1.3 * s * s + 0.8 * gHat * smoothstep(0.35, 0.05, trap)) * gHollowGlow;
        }
        col = mix(col, back, 1.0 - exp(-0.007 * t * t));
    }
    float past = length(cross(rd, gMid - ro));
    col += heart * heart * gStarR * gStarR / (0.6 * gStarR * gStarR + past * past) * 0.05;
    col += aura * (1.2 + 1.5 * gKick * gPulse) * gHollowGlow;
    float edge2 = dot(vUv - 0.5, vUv - 0.5);
    col *= 1.0 - 0.6 * edge2;
    fragColor = hollowFinish(col, 1.0 / (1.0 + 0.7 * max(uIntensity - 1.0, 0.0)));
}
