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

// Hollow Ribs: the wheel that flowers.
//
// Shape: five nested rings, each a closed curve that can bend into a rose of three, five or seven petals, round a
// crystal folded into itself; no two of them turn alike.
//
// Over a floor of triangles that split into triangles hangs a crystal that never stops folding itself, and round it
// five great rings. They cross on five axes as an atom, open into a well, close to a globe of meridians,
// fan out as a rosette, cross as an orrery, or bend into petals: threefold at the heart, fivefold round that,
// sevenfold outside, and on the drop all five fivefold.
// Every ring is a ribbon of lace with a rail on either edge, each with a pattern of its own, and the ribbons turn
// over on themselves as they go round; from the outer rail stand blades cut from the same splitting triangles.
// Behind it, faint and enormous, stand the rings it is itself inside.
//
// Music: each phrase it takes another form. The kick bursts from the crystal and runs out through the rings, each
// swelling as it is passed, and the floor's triangles split where it goes by; the snare jerks odd rings one way round
// and even ones the other; every ring wears the spectrum round its rim as the length and light of its blades; hats
// light the lace. The build-up climbs a bar at a time: the rings come into one plane as nested stars, the blades fold,
// every ribbon turns over, the crystal swells, the rings wind against each other; on the drop they burst into flower,
// ring within ring, and turn against one another. Every bar the eye takes a step round it. The mids fold the crystal.
// Morph moves it on through its forms, Warp writhes the ribbons, Turbulence shakes the lace loose.
// The knobs: 0 PULSE "Core kick" how hard the music strikes it; 1 TEXTURE "Lace blades" bare hoops to long blades and
// thin lace; 2 FLOW "Writhe" flat rings to ribbons turning over and over; 3 TONE "Sky" night, dusk, blazing;
// 4 BUILD "Which form" the form it holds; 5 SPACE "Distance" in among its rings to far across the floor.
// Cost: at most 90 map reads of five rings, a lace of 3 folds only for a ring that is near; no noise.

#define RIBS 5

/** Each rib: middle and radius; half width, own turn, first twist, lace stroke; its frame; its lace. */
vec4 gRib[RIBS];
vec4 gBand[RIBS];
vec3 gFrameX[RIBS];
vec3 gFrameY[RIBS];
/** Its axis, and how far from its middle line anything of it reaches. */
vec4 gAxis[RIBS];
vec4 gLace[RIBS];
/** How long its blades are, in half widths; how they lean; how many. */
vec3 gPlume[RIBS];
/** Its petals: how far out and how far forward they reach, how many, the cosine of where they stand; the share of a step that leaves. */
vec4 gPetal[RIBS];
float gLay[RIBS];
float gSkew;
/** How far forward they lean at the cosine and the sine of that; how far all told; the sine of where they stand. */
vec4 gSway[RIBS];
/** The cosine and sine of its own turn. */
vec2 gSpun[RIBS];
/** The spectrum round its rim: low, middle, high. */
vec3 gLoud;
/** Which rings are looked at, and whether the crystal is: all, but for a normal only what was hit. */
int gFrom;
int gTo;
bool gCore;
/** Where along the ray each ring can be at all, and where the ray is; not used (gFree) off the ray or among Life's births. */
vec2 gSpan[RIBS];
float gAt;
float gLeap;
bool gFree;
bool gPlain;
bool gVoid;
float gThick[RIBS];
float gInner[RIBS];
int gLives;
/** Nearer than this a ring is looked at closely: always more than what counts as a hit. */
float gClose;
float gPulse;
float gOpen;
float gWound;
/** The bars gone by, each one's step taken in its first half: what travels, travels on the downbeat. */
float gStep;
/** The bars of this build-up, stepped the same way, 0 outside one: it goes on rising however long the build is. */
float gClimb;
float gWrithe;
/** How far the spectrum can lengthen a blade. */
float gReach;
/** A ball that holds all of it. */
float gWhole;
/** The light that leaks from each rib, and from the star. */
vec3 gTintA;
vec3 gTintB;
vec3 gMid;
float gStarR;
mat2 gStarA;
mat2 gStarB;
mat2 gStarC;

// What the last map read saw: which rib (or RIBS the star), round it, across it, its orbit.
float gWho;
float gRound;
float gAcross;
float gTrap;
/** Where in a blade: across it -0.5..0.5, along it 0..1; along is -1 on the ribbon itself. */
vec2 gQuill;
/** Light gathered from the rails and the star passed on the way. */
vec3 gGlow;

/** The six forms: yaw and pitch and their steps from ring to ring. */
const vec4 FORM_A[6] = vec4[6](
    vec4(0.10, 0.00, 0.40, 0.19),
    vec4(0.12, 0.05, 0.10, 0.02),
    vec4(1.30, 0.52, 0.12, 0.00),
    vec4(0.10, 0.00, 0.25, 0.00),
    vec4(0.20, 0.00, -0.15, 0.00),
    vec4(0.05, 0.00, 0.35, 0.10));
/** The six forms: roll, its step, how far out, how far up. */
const vec4 FORM_B[6] = vec4[6](
    vec4(0.30, 0.6283185, 0.00, 0.00),
    vec4(0.00, 0.26, 0.00, 0.00),
    vec4(0.00, 0.00, 0.00, 0.00),
    vec4(0.00, 0.00, 0.00, 0.00),
    vec4(0.00, 1.2566371, 0.45, 0.00),
    vec4(0.90, 1.2566371, 0.16, 0.00));
/** The six forms: how far back, ball or barrel, petals out and forward. */
const vec4 FORM_C[6] = vec4[6](
    vec4(0.00, 0.0, 0.00, 0.00),
    vec4(0.40, 0.0, 0.14, 0.00),
    vec4(0.00, 0.8, 0.00, 0.00),
    vec4(0.04, 0.0, 0.20, 0.16),
    vec4(0.02, 0.6, 0.00, 0.10),
    vec4(0.00, 0.9, 0.07, 0.00));

/** Form x of the six, each melting into the next. */
void formAt(float x, out vec4 a, out vec4 b, out vec4 c) {
    x = mod(x, 6.0);
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    x = floor(x) + smoothstep(0.15, 1.0, fract(x));
    vec4 u = max(1.0 - abs(x - vec4(0.0, 1.0, 2.0, 3.0)), 0.0);
    vec2 v = max(1.0 - abs(x - vec2(4.0, 5.0)), 0.0);
    u.x += max(x - 5.0, 0.0);
    a = mat4(FORM_A[0], FORM_A[1], FORM_A[2], FORM_A[3]) * u + mat2x4(FORM_A[4], FORM_A[5]) * v;
    b = mat4(FORM_B[0], FORM_B[1], FORM_B[2], FORM_B[3]) * u + mat2x4(FORM_B[4], FORM_B[5]) * v;
    c = mat4(FORM_C[0], FORM_C[1], FORM_C[2], FORM_C[3]) * u + mat2x4(FORM_C[4], FORM_C[5]) * v;
}

void ribsSetup() {
    gPulse = 1.0 + (uKnob[0] < 0.5 ? 1.9 : 2.6) * neonKnob(0);
    float ease = smoothstep(0.0, 0.5, clamp(SND_BAR_PHASE, 0.0, 1.0));
    gStep = max(SND_BAR_COUNT + ease - 1.0, 0.0);
    gClimb = SND_CLIMB;
    float early = 0.25 * gBuild;
    gWound = early + (1.0 - early) * (1.0 - exp(-0.5 * gClimb));
    gOpen = SND_IN_DROP;
    vec4 a;
    vec4 b;
    vec4 c;
    formAt(6.0 * hollowPhase(50.0) + 0.50 * gStep + 1.5 * hollowPhrase(17.0) + 5.0 * neonKnob(4) + 1.2 * gHollowForm + 0.6, a, b, c);
    // The build-up calls them into one plane, star within star; the drop bursts them into flower.
    a = mix(a, vec4(0.0), gWound);
    b = mix(b, vec4(0.0), gWound);
    c = mix(c, vec4(0.0, 0.0, 0.15, 0.0), gWound);
    a = mix(a, vec4(0.10, 0.0, 0.16, 0.0), gOpen);
    b = mix(b, vec4(0.0), gOpen);
    c = mix(c, vec4(0.03, 0.0, 0.0, 0.0), gOpen);
    // On the way they are plain rings for a moment, and there every one of them turns fivefold.
    c.zw *= 1.0 - smoothstep(0.0, 0.30, gOpen);
    float rose = smoothstep(0.34, 1.0, gOpen);
    bool five = gOpen > 0.32;
    gSkew = five ? 0.0 : 0.9;
    // What each bar of the build adds: the blades fold, the ribbons turn over, the star swallows light, all wheel round.
    float fold = smoothstep(0.6, 1.6, gClimb);
    float flip = smoothstep(1.6, 2.6, gClimb);
    float roll0 = 0.35 * max(gClimb - 2.0, 0.0);
    float beat = sin(HOLLOW_TAU * 0.5 * gBars) * gDrive;
    gWrithe = 1.7 * clamp(uKnob[2], 0.0, 1.0) * clamp(uKnob[2], 0.0, 1.0) + 0.9 * gHollowFlow * gHollowFlow;
    gReach = 1.0 + 0.7 * gPulse * gDrive;
    gLoud = min(vec3(sndSpectrum(0.06), sndSpectrum(0.35), sndSpectrum(0.75)), 1.0);
    float wave = 2.6 * (1.0 - gKick);
    for (int i = min(int(uLife), 0); i < RIBS; i++) {
        float k = float(i);
        float j = k - 2.0;
        float side = i % 2 == 0 ? 1.0 : -1.0;
        float nest = (0.52 + 0.26 * k) * (1.0 - 0.18 * gWound + 0.10 * gOpen);
        float barrel = 1.12 * sqrt(max(1.0 - j * j / 6.2, 0.0));
        float r = mix(nest, barrel, c.y) * (1.0 + (0.05 * gHollowSwell + 0.07 * gThump * side) * gPulse);
        float hitBy = exp(-9.0 * (r - wave) * (r - wave)) * smoothstep(0.0, 0.2, gKick);
        r *= 1.0 + 0.13 * hitBy * gPulse;
        float slow = sin(HOLLOW_TAU * hollowPhase(150.0 + 37.0 * k) + 1.7 * k);
        float yaw = a.x + a.y * k + 0.16 * slow * (1.0 - gWound) + 0.12 * gOpen * beat;
        float pitch = a.z + a.w * k - 0.12 * slow * side * (1.0 - gWound);
        float roll = b.x + b.y * k + roll0 * side + 0.08 * gSnareBounce * gPulse * side;
        float cy = cos(yaw), sy = sin(yaw), cp = cos(pitch), sp = sin(pitch), cr = cos(roll), sr = sin(roll);
        gRib[i] = vec4(cr * b.z * r, sr * b.z * r - b.w * j, c.x * j * 2.0, r);
        // Rows: along the rib's own x, y and axis.
        vec3 ax = vec3(cr * cy, sr, -cr * sy);
        vec3 n0 = vec3(sy, 0.0, cy);
        vec3 up = vec3(-sr * cy, cr, sr * sy);
        vec3 y1 = up * cp + n0 * sp;
        vec3 z1 = n0 * cp - up * sp;
        gFrameX[i] = ax;
        gFrameY[i] = y1;
        gAxis[i] = vec4(z1, 0.0);
        float w = (0.080 + 0.060 * mod(k * 0.618 + 0.8, 1.0)) * (0.75 + 0.35 * r) * (1.0 + 0.5 * hitBy * gPulse);
        float turn = HOLLOW_TAU * hollowPhase(side * (90.0 + 23.0 * k)) + 0.30 * gSnareBounce * gPulse * side;
        gBand[i] = vec4(w, turn, 0.6 * side + 0.9 * slow * (1.0 - gWound) + 1.5707963 * flip * side, mix(0.42, 0.03, sqrt(clamp(uKnob[1], 0.0, 1.0))));
        // Petals: three on the inmost, five on the next two, seven outside; ring turns against ring, a step a bar.
        float many = five ? 5.0 : k < 0.5 ? 3.0 : k < 2.5 ? 5.0 : 7.0;
        float reach = 1.0 + 0.18 * beat * side + 0.35 * hitBy * gPulse;
        vec2 pet = c.zw * vec2(reach, reach) * (k < 0.5 ? 1.25 : k < 2.5 ? 1.0 : 0.72);
        // In the rose the petals of each ring stand between those of the last, the inmost cupped toward the eye.
        pet += rose * reach * vec2(0.21 - 0.015 * k, -0.34 + 0.105 * k);
        float stand = five ? 3.14159265 * k + 0.55 * side * beat + 0.30 * gStep : side * (0.42 * gStep + 0.6 * roll0) + 0.9 * k;
        gPetal[i] = vec4(pet * r, many, cos(stand));
        gSway[i] = vec4(pet.y * r * vec2(cos(gSkew), -sin(gSkew)), (abs(pet.x) + abs(pet.y)) * r, sin(stand));
        pet *= many;
        gLay[i] = 1.0 / sqrt(1.0 + 0.6 * dot(pet, pet));
        gSpun[i] = vec2(cos(turn), sin(turn));
        float plume = (0.7 + 1.5 * mod(k * 0.618 + 0.35, 1.0)) * (1.0 - 0.75 * fold + 0.9 * gOpen) * (1.0 + 0.25 * hitBy * gPulse) * mix(0.12, 1.9, clamp(uKnob[1], 0.0, 1.0));
        gPlume[i] = vec3(plume, 0.30 * side * (1.0 + 0.6 * slow), 16.0 + 4.0 * k);
        gLace[i] = vec4(0.62 + 0.32 * (mod(k * 0.618 + 0.1, 1.0) - 0.5) + 0.06 * slow, 0.40 + 0.40 * (mod(k * 0.382 + 0.6, 1.0) - 0.5) - 0.06 * slow, 0.52 + 0.46 * mod(k * 0.618 + 0.3, 1.0) + 0.02 * slow, 8.0 + 3.0 * mod(k * 2.0, 5.0));
    }
    gWhole = 0.4;
    float loose = 0.08 + 0.06 * gHollowChaos;
    vec3 tint0 = hollowCol(gHollowTone + 0.5);
    vec3 tint1 = hollowCol(gHollowTone + 1.2);
    for (int i = min(int(uLife), 0); i < RIBS; i++) {
        gWhole = max(gWhole, length(gRib[i].xyz) + gRib[i].w + abs(gPetal[i].x) + abs(gPetal[i].y) + gBand[i].x * (1.0 + gPlume[i].x * gReach) + 0.05);
        gAxis[i].w = gBand[i].x * (1.0 + gPlume[i].x * gReach) + 0.02 + gSway[i].z + 0.06 * gHollowChaos;
        // Its height over its own plane, and how far in from its middle line it comes; the leaf may turn over by writhing.
        float lean = min(abs(gBand[i].z) + 1.35 * gWrithe, 1.5707963);
        float leaf = gBand[i].x * (1.0 + gPlume[i].x * gReach);
        gThick[i] = abs(gPetal[i].y) + leaf * min(lean, 1.0) + loose;
        gInner[i] = abs(gPetal[i].x) + (lean > 1.2 ? leaf : gBand[i].x) + loose;
    }
    gTintA = tint0;
    gTintB = tint1;
    gStarR = (0.33 + 0.05 * gKickBounce * gPulse) * (1.0 - 0.30 * fold + 0.75 * flip + 0.55 * gOpen);
    gStarA = hollowRot(0.75 + 0.18 * sin(0.9 * gStep) + 0.3 * sin(HOLLOW_TAU * hollowPhase(160.0)) + 0.35 * clamp(SND_MID_ATT * 0.5, 0.0, 1.0) * gDrive);
    gStarC = hollowRot(0.35 * gStep + HOLLOW_TAU * hollowPhase(130.0) + 0.25 * gSnareBounce * gPulse);
    gStarB = hollowRot(0.95 + 0.4 * sin(HOLLOW_TAU * hollowPhase(97.0) + 1.0) + 0.25 * sin(0.6 * gStep));
}

/** The lace at q (round the rib, across it, a half width being 1): how far from a thread, each fold's threads finer than the last's. */
float lace(vec2 q, vec4 k, float thick) {
    float s = 1.0;
    float trap = 1.0e3;
    float d = 1.0e3;
    vec2 cs = vec2(k.z, sqrt(1.0 - k.z * k.z));
    for (int i = 0; i < 3; i++) {
        q = abs(q) - k.xy;
        q = vec2(cs.x * q.x + cs.y * q.y, cs.x * q.y - cs.y * q.x);
        q *= 1.5;
        s *= 1.5;
        d = min(d, (abs(q.x) - thick) / s);
        trap = min(trap, abs(q.x) + abs(q.y));
    }
    gTrap = trap * trap;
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
    if (gHollowChaos != 0.0) p += gHollowChaos * 0.035 * sin(8.0 * p.yzx + 3.0 * sin(3.0 * p.zxy) + uTime * HOLLOW_RATE(1500) + vec3(0.0, 2.1, 4.2));
    vec3 q = p - gMid;
    float d = 1.0e3;
    float shine = length(q) - gStarR;
    float ball = shine;
    if (!gCore) {
        d = 1.0e3;
    } else if (ball < 0.05) {
        // Folded five times round the way it faces, and turning: a snow crystal from every side the rings show.
        vec3 c = q;
        c.xy = gStarC * c.xy;
        c.x = abs(c.x);
        c.xy -= 2.0 * max(dot(c.xy, vec2(0.80901699, 0.58778525)), 0.0) * vec2(0.80901699, 0.58778525);
        c.xy -= 2.0 * max(dot(c.xy, vec2(-0.80901699, 0.58778525)), 0.0) * vec2(-0.80901699, 0.58778525);
        c.x = abs(c.x);
        vec3 kept = c / gStarR * 0.9;
        c = abs(c);
        float t = max(star(kept) * gStarR, (abs(c.x) + abs(c.y) + c.z) * 0.57735 - 0.66 * gStarR);
        d = t;
        gWho = float(RIBS);
    } else {
        d = ball + 0.02;
        gWho = float(RIBS);
    }
    float trap = gTrap;
    gVoid = false;
    int pick = -1;
    float best = 1.0e3;
    vec2 leaf = vec2(0.0);
    vec2 way = vec2(1.0, 0.0);
    for (int i = gFrom; i < gTo; i++) {
        if (!gFree) {
            vec2 span = gSpan[i];
            if (gAt > span.y) continue;
            if (gAt < span.x) {
                // Not before there: straight to it.
                float leap = (span.x - gAt) * gLeap + 1.2 * gClose;
                if (leap < d) {
                    d = leap;
                    gVoid = true;
                }
                continue;
            }
        }
        vec4 rib = gRib[i];
        vec3 m0 = q - rib.xyz;
        vec4 axis = gAxis[i];
        float wide = axis.w;
        // Too far from the ring's own plane to matter: most of them, most of the time.
        float lz = dot(axis.xyz, m0);
        if (abs(lz) - wide > d) continue;
        // Off its plane squared is off its middle squared, less that: no need of its frame yet.
        float flat1 = sqrt(max(dot(m0, m0) - lz * lz, 1.0e-6));
        vec2 rz = vec2(flat1 - rib.w, lz);
        float near = length(rz) - wide;
        if (near > d) continue;
        if (near > 0.12 && !gPlain) {
            d = near;
            gVoid = false;
            gWho = float(i);
            continue;
        }
        vec4 petal = gPetal[i];
        vec4 sway = gSway[i];
        // Where its petals stand here, by turning a unit vector on itself: no angle needed yet.
        vec2 z = vec2(dot(gFrameX[i], m0), dot(gFrameY[i], m0)) / flat1;
        vec2 z2 = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y);
        vec2 z3 = vec2(z.x * z2.x - z.y * z2.y, z.x * z2.y + z.y * z2.x);
        vec2 zn = z3;
        if (petal.z > 4.0) zn = vec2(zn.x * z2.x - zn.y * z2.y, zn.x * z2.y + zn.y * z2.x);
        if (petal.z > 6.0) zn = vec2(zn.x * z2.x - zn.y * z2.y, zn.x * z2.y + zn.y * z2.x);
        zn = vec2(zn.x * petal.w - zn.y * sway.w, zn.y * petal.w + zn.x * sway.w);
        rz -= vec2(petal.x * zn.x, dot(sway.xy, zn));
        float lay = gLay[i];
        near = (length(rz) - wide + sway.z) * lay;
        if (near > d) continue;
        if (near > 2.0 * gClose && !gPlain) {
            d = near;
            gVoid = false;
            gWho = float(i);
            continue;
        }
        vec4 band = gBand[i];
        vec2 at0 = gSpun[i];
        rz = hollowRot(band.z + gWrithe * (z.y * at0.x + z.x * at0.y + 0.35 * (z3.y * at0.x - z3.x * at0.y))) * rz;
        float w = band.x;
        if (gPlain) {
            // For the way it faces the leaf and its rails will do, whatever is cut in them.
            return min(length(vec2(abs(rz.x) - w, rz.y)) - 0.018, abs(rz.y) - 0.012);
        }
        // It is flat: how far to the leaf that holds ribbon and blades rules out nearly all of the tube round them.
        near = length(max(vec2(max(rz.x - w * (1.0 + gPlume[i].x * gReach), -w - rz.x), abs(rz.y) - 0.012), 0.0)) - 0.010;
        near *= lay;
        if (near > d) continue;
        if (near > gClose) {
            d = near;
            gVoid = false;
            gWho = float(i);
            continue;
        }
        // Close: looked at after the loop, one ring only; another as close as that holds the step short.
        if (pick >= 0) d = min(d, 1.05 * gClose);
        if (near < best) {
            best = near;
            pick = i;
            leaf = rz;
            way = z;
        }
    }
    if (pick >= 0) {
        vec2 rz = leaf;
        vec2 z = way;
        vec4 band = gBand[pick];
        float w = band.x;
        float a = atan(z.y, z.x);
        float v = rz.x / w;
        float n = gLace[pick].w;
        float cell = abs(fract((a + band.y) * n / HOLLOW_TAU) - 0.5) * HOLLOW_TAU / n * gRib[pick].w / w;
        float sheet = max(abs(rz.y) - 0.012, abs(rz.x) - w);
        // The lace itself only where the ribbon is close enough to have holes.
        if (sheet < 0.012) sheet = max(sheet, lace(vec2(cell, v), gLace[pick], band.w) * w);
        float rail = length(vec2(abs(rz.x) - w, rz.y)) - 0.014 - 0.010 * smoothstep(0.2, 0.0, cell);
        float t = min(rail, sheet);
        // The blades, out from the outer rail.
        vec2 quill = vec2(0.0, -1.0);
        if (v > 0.9) {
            vec3 pl = gPlume[pick];
            float m = pl.z;
            float u = (a + band.y) * m / HOLLOW_TAU + pl.y * (v - 1.0);
            float len = pl.x * (0.80 + 0.20 * sin(5.0 * a + 2.0 * float(pick))) * (1.0 + (gReach - 1.0) * dot(gLoud, vec3(max(z.x, 0.0), z.y * z.y, max(-z.x, 0.0))));
            float x = (v - 1.0) / len;
            u = fract(u) - 0.5;
            float pitch = HOLLOW_TAU / m * gRib[pick].w * (1.0 + 0.15 * v);
            // A blade: a long triangle, each edge of it stepped with smaller ones.
            float fin = (abs(u) - (1.0 - x) * (0.36 + 0.24 * abs(fract(3.0 * x) - 0.5))) * pitch * 0.7;
            fin = max(max(fin, abs(rz.y) - 0.007), (x - 1.0) * len * w * 0.7);
            if (fin < t) {
                t = fin;
                quill = vec2(u, clamp(x, 0.0, 1.0));
            }
        }
        t *= gLay[pick];
        if (t < d) {
            gQuill = quill;
            d = t;
            gVoid = false;
            gWho = float(pick);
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
    for (int i = min(int(uLife), 0); i < gLives; i++) {
        if (i > 0 && !growBorn(i - 1)) continue;
        float c = hollowMap(i == 0 ? p : growBirthAt(i - 1, p));
        m = i == 0 ? c : min(m, growBirthDist(c));
    }
    return m;
}

/**
 * Triangles that split into triangles: each of them into four, and each of those, as far as `split` (0..1) has
 * got to there; every one a stone of its own colour with a bright lead round it and its own middle set in it.
 */
vec3 shards(vec2 p, float hue, float split, float px) {
    vec2 g = vec2(p.x - 0.57735 * p.y, 1.1547 * p.y);
    vec3 col = vec3(0.0);
    float w = 1.0;
    float s = 1.0;
    for (int i = 0; i < 4; i++) {
        vec2 c = floor(g * s);
        vec2 f = g * s - c;
        float up = step(f.x + f.y, 1.0);
        vec3 b = up > 0.5 ? vec3(f, 1.0 - f.x - f.y) : vec3(1.0 - f.x, 1.0 - f.y, f.x + f.y - 1.0);
        float edge = min(b.x, min(b.y, b.z));
        float id = hollowHash(mod(c.x + 57.0 * c.y + 23.0 * up + 7.0 * s, 4096.0));
        float soft = 2.0 * px * s;
        vec3 k = hollowCol(hue + 0.55 * id + 0.13 * float(i)) * (0.55 + 0.45 * up);
        // Its middle, pointing the other way.
        k = mix(k, k.brg * 1.15, smoothstep(0.42 + soft, 0.42, max(b.x, max(b.y, b.z))) * 0.9);
        k = mix(k, vec3(1.0, 0.74, 0.36), smoothstep(0.035 + soft, 0.012, edge) * 0.85);
        k *= 0.45 + 0.55 * smoothstep(0.0, 0.14, edge);
        col = mix(col, k, w);
        w *= smoothstep(0.75 * id, 0.75 * id + 0.25, split) * smoothstep(0.30, 0.10, px * s);
        if (w < 0.01) break;
        s *= 2.0;
    }
    return col;
}

float swell(vec2 p) {
    float a = HOLLOW_TAU * hollowPhase(260.0);
    return 0.13 * sin(1.3 * p.x + 1.1 * p.y + a) + 0.10 * sin(2.1 * p.y - 0.9 * p.x - 2.0 * a)
        + 0.10 * gHollowSwell * gPulse * sin(3.0 * length(p - vec2(0.0, gMid.z)) - 3.0 * a);
}

/** The sky in direction d. */
vec3 sky(vec3 d) {
    float tone = clamp(uKnob[3], 0.0, 1.0);
    float up = d.y;
    float glow = exp(-2.6 * length(d.xy - vec2(0.0, 0.05)));
    vec3 high = hollowCol(gHollowTone + 0.62);
    vec3 low = hollowCol(gHollowTone + 0.12);
    vec3 mid = hollowCol(gHollowTone + 0.36);
    vec3 col = mix(low, high, smoothstep(-0.25, 0.55, up + 0.10 * sin(3.0 * d.x + 2.0 * up)));
    col = mix(col, mid, 0.55 * exp(-18.0 * (up - 0.02) * (up - 0.02)));
    col *= mix(0.03, 0.24, tone);
    // High thin cloud, cut into the same lace.
    vec2 c = d.xy / (0.55 + abs(d.z)) * 1.6;
    c += 0.25 * sin(c.yx * 2.7 + HOLLOW_TAU * hollowPhase(60.0));
    float comb = lace(c, vec4(0.55, 0.42 + 0.1 * sin(HOLLOW_TAU * hollowPhase(33.0)), 0.765, 0.0), 0.0);
    col += mid * exp(-9.0 * comb) * exp(-0.8 * gTrap) * mix(0.05, 0.20, tone) * (0.6 + 0.8 * gHollowSwell);
    col += (mid + 0.35) * glow * mix(0.05, 0.24, tone);
    // The rings it is itself inside.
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
    gMid = vec3(0.0, 0.06 * sin(HOLLOW_TAU * hollowPhase(420.0)), gEye.z + mix(1.75, 5.2, clamp(uKnob[5], 0.0, 1.0)) / pow(clamp(uSceneView.x, 0.3, 1.0), 0.45));
    ribsSetup();
    // The eye goes round it, over it and under it, a stage a bar.
    float keep = (1.0 - 0.55 * gOpen) * (1.0 - 0.45 * gWound);
    float round2 = (0.68 * sin(0.62 * gStep) + 0.25 * sin(HOLLOW_TAU * hollowPhase(170.0))) * keep;
    float nod = (0.34 * sin(0.43 * gStep + 0.8) - 0.10) * keep;
    float bank = 0.30 * sin(0.37 * gStep + 2.0) * keep;
    ro = (ro - gMid) * (1.0 + 0.13 * cos(0.81 * gStep) - 0.20 * gWound + 0.10 * gOpen);
    rd.xy = hollowRot(bank) * rd.xy;
    ro.yz = hollowRot(nod) * ro.yz;
    rd.yz = hollowRot(nod) * rd.yz;
    ro.xz = hollowRot(round2) * ro.xz;
    rd.xz = hollowRot(round2) * rd.xz;
    ro += gMid;
    growSetup(ro, 3.0, true);

    // The floor under it all, heaving with the lows.
    float base = -1.50;
    float ts = 1.0e3;
    if (rd.y < -0.01) {
        ts = (base - ro.y) / rd.y;
        for (int i = 0; i < 2; i++) ts = mix(ts, (base + swell((ro + rd * min(ts, 30.0)).xz) - ro.y) / rd.y, 0.7);
    }

    float n = HOLLOW_STEPS;
    float t = 0.05 + 0.05 * hollowDither();
    float stride = 1.25 / (1.0 + 0.30 * gWrithe + 0.9 * gHollowChaos);
    float far = min(9.0, ts);
    // Only the air inside the ball that holds it needs walking, unless Life has set others about.
    bool alone = true;
    for (int i = min(int(uLife), 0); i < 3; i++) if (growBorn(i)) alone = false;
    gLives = alone ? 1 : 4;
    gFrom = 0;
    gTo = RIBS;
    gCore = true;
    gFree = !alone;
    gPlain = false;
    gLeap = 1.0 / stride;
    if (alone) {
        vec3 oc = ro - gMid;
        for (int i = min(int(uLife), 0); i < RIBS; i++) {
            // Between the two planes that hold the ring, and not wholly through its hole or past its rim.
            vec3 o = oc - gRib[i].xyz;
            vec4 axis = gAxis[i];
            float high = min(axis.w, gThick[i]);
            float oz = dot(axis.xyz, o);
            float dz = dot(axis.xyz, rd);
            dz = abs(dz) < 1.0e-4 ? 1.0e-4 : dz;
            vec2 at = (vec2(-high, high) - oz) / dz;
            if (at.x > at.y) at = at.yx;
            float b = dot(o, rd);
            float c = dot(o, o);
            float outer = gRib[i].w + axis.w;
            float h = b * b - c + outer * outer;
            h = h > 0.0 ? sqrt(h) : -1.0;
            if (h < 0.0) at = vec2(1.0e3, -1.0e3);
            else at = vec2(max(at.x, -b - h), min(at.y, h - b));
            vec2 rr = c + 2.0 * b * at + at * at - (oz + dz * at) * (oz + dz * at);
            float inner = gRib[i].w - gInner[i];
            if (at.x > at.y || at.y < 0.0 || (inner > 0.0 && max(rr.x, rr.y) < inner * inner)) at = vec2(1.0e3, -1.0e3);
            gSpan[i] = at;
        }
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
    // The march and the slope of what it meets share one look at the field: every one written out is compiled anew.
    int tap = 0;
    float who = 0.0, round1 = 0.0, across = 0.0, trap = 0.0;
    vec2 quill = vec2(0.0), e = vec2(0.0);
    vec3 g = vec3(0.0);
    for (int i = 0; i < HOLLOW_MAX_STEPS + 4; i++) {
        if (!hit && (float(i) >= n || t > far)) break;
        vec3 k = tap == 0 ? e.xyy : tap == 1 ? e.yyx : tap == 2 ? e.yxy : e.xxx;
        if (!hit) {
            gClose = 0.003 + 2.0 * pixel * t;
            gAt = t;
            k = vec3(0.0);
        }
        float d = ribsField(ro + rd * t + k);
        if (hit) {
            g += k * d;
            if (++tap > 3) break;
            continue;
        }
        if (d < 1.8 * pixel * t + 0.0006) {
            // Four more reads round the place for its slope: only the ring or the star that was met.
            hit = true;
            who = gWho;
            round1 = gRound;
            across = gAcross;
            trap = gTrap;
            quill = gQuill;
            e = vec2(1.0, -1.0) * max(0.8 * pixel * t, 0.0008);
            gFree = true;
            gPlain = who < float(RIBS) - 0.5;
            gCore = who > float(RIBS) - 0.5;
            gFrom = gCore ? 0 : int(who);
            gTo = gCore ? 0 : gFrom + 1;
            continue;
        }
        float s = d * stride;
        if (!gVoid) aura += mix(gTintA, gTintB, gWho / float(RIBS)) * exp(-40.0 * d) * min(s, 0.05);
        t += s;
        steps += 1.0;
    }

    vec3 heart = mix(vec3(1.0, 0.72, 0.42), hollowCol(gHollowTone + 0.12), 0.35) * (1.0 + 0.6 * gOpen + 0.7 * gKick * gPulse);
    vec3 col;
    bool sea = ts < 30.0 && !hit;
    vec3 back = hit ? hollowCol(gHollowTone + 0.4) * mix(0.02, 0.15, clamp(uKnob[3], 0.0, 1.0)) : sky(vec3(rd.x, abs(rd.y), rd.z));
    if (sea) {
        vec2 w = (ro + rd * ts).xz;
        float far2 = length(w - gMid.xz);
        float slope = swell(w + vec2(0.0, 0.05)) - swell(w);
        float ring = exp(-6.0 * (far2 - 3.0 * (1.0 - gKick)) * (far2 - 3.0 * (1.0 - gKick))) * smoothstep(0.0, 0.2, gKick) * gPulse;
        float s = sndSpectrum(clamp(far2 * 0.2, 0.0, 1.0)) * gDrive;
        // It turns slowly under the rings; where the kick and the loud bands go by, its stones split.
        vec2 g = hollowRot(0.12 * gStep + HOLLOW_TAU * hollowPhase(20.0)) * (w - gMid.xz);
        float split = 0.42 + 0.25 * sin(1.7 * far2 - 0.8 * gStep) + 0.45 * ring + 0.5 * s * s;
        vec3 fe = shards(g * 1.15, gHollowTone + 0.05 * far2, split, 1.3 * pixel * ts / max(-rd.y, 0.12));
        col = fe * (heart * (0.9 + 1.2 * ring) / (0.5 + 0.35 * far2 * far2) + hollowCol(gHollowTone + 0.62) * 0.35 + 0.12) * (1.0 - 9.0 * slope);
        col += fe * s * s * 0.8;
        col = mix(back, max(col, vec3(0.0)), exp(-0.015 * ts * ts));
    } else col = back;
    if (hit) {
        vec3 p = ro + rd * t;
        vec3 nor = length(g) > 1.0e-9 ? normalize(g) : -rd;
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        vec3 toStar = gMid - p;
        float sl = length(toStar);
        toStar /= max(sl, 1.0e-3);
        float occ = clamp(1.1 - steps / 90.0, 0.2, 1.0);
        vec3 r = reflect(rd, nor);
        if (who > float(RIBS) - 0.5) {
            // Blades of coloured glass, hotter toward the middle; the middle itself a small sun.
            vec3 glass = hollowCol(gHollowTone + 0.12 + 1.3 * trap);
            glass /= max(max(glass.r, max(glass.g, glass.b)), 0.3);
            col = glass * (0.16 + 0.8 * ndv * ndv + 0.9 * rim) * (0.4 + 0.6 * occ);
            col += heart * heart * 1.5 * exp(-4.5 * sl / gStarR) * (0.3 + 0.7 * ndv);
        } else {
            float edge = smoothstep(0.80, 0.95, abs(across));
            // Mother of pearl: the colour slides with the angle it is seen at.
            float hue = gHollowTone + 0.16 * who + 0.45 * ndv + 0.12 * sin(2.0 * round1);
            vec3 skin = mix(hollowCol(hue), hollowCol(hue + 0.38), smoothstep(0.1, 0.9, trap));
            vec3 bone = mix(vec3(0.95, 0.88, 0.80), hollowCol(hue + 0.2), 0.45);
            vec3 base = mix(skin, bone, edge);
            if (quill.y >= 0.0) {
                base = shards(vec2(quill.x + 0.5, quill.y * 2.0), hue + 0.1, 0.42, pixel * t * 9.0);
                base = mix(base, bone, smoothstep(0.05, 0.02, abs(quill.x)) * 0.35);
            }
            float lit = clamp(dot(nor, toStar) * 0.6 + 0.4, 0.0, 1.0) / (0.35 + 0.7 * sl * sl);
            float inlay = smoothstep(0.10, 0.04, abs(trap - 0.28)) * step(quill.y, -0.5) * (1.0 - edge);
            base = mix(base, vec3(1.0, 0.70, 0.30), inlay);
            col = base * (heart * 1.5 * lit + hollowCol(gHollowTone + 0.62) * 0.22 * (0.5 + 0.5 * nor.y) + 0.03) * occ;
            float spec = pow(clamp(dot(r, normalize(vec3(-0.4, 0.8, -0.45))), 0.0, 1.0), 24.0);
            float sheen = 0.5 + 0.5 * sin(9.0 * r.y + 4.0 * r.x);
            col += (0.6 * spec * (1.0 + 2.0 * inlay) + (0.12 + 0.4 * rim) * sheen * sheen) * mix(vec3(1.0), hollowCol(hue + 0.7), 0.65) * occ * (quill.y >= 0.0 ? 0.35 : 1.0);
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
