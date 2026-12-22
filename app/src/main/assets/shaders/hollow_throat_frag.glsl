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

/**
 * Throat: a passage of living liquid with a crystal flower opening in it, and the inside of it turning into the outside.
 * Fractal family: icosahedral flakes (a solid standing on its own twelve points), in a passage seen through an inversion.
 *
 * What is there. The Bloom, a solid of the icosahedron's family with itself, smaller, on each of its twelve points, four
 * times over: shut it is a jewel, open it is a star of stars. Round it one unbroken wall, arch behind arch down to the far
 * end, folded by a box fold and a ball inversion. Over wall, Bloom and sky alike one liquid field of swirls fed by
 * swirls, so its bands run across every border. In between, a membrane with the sound's own wave in it, a glass
 * crystal, and a carved jewel carried along.
 *
 * How. The passage is straight, and is seen through one conformal bend (an inversion, a shift, an inversion), so its
 * far end is a star you can see and its walls can be thrown wide until the tunnel is a ring world seen from outside. The
 * distance through the bend is exact, so it can go the whole way without tearing. The wall is one skin with a height,
 * read on its own face, so nothing can come loose of it; its finest folds are colour, not shape.
 *
 * What the music does. Every bar the wall strides toward its next garden, the colours turn on and the Bloom goes over to
 * its next solid: twenty faces, twelve, thirty, and every cut between. A build winds the passage open and the Bloom out
 * by a stage a bar, however long it lasts, and folds the liquid into a mirror. The drop turns the passage inside out,
 * shoots the Bloom into a star and trades their colours; it closes again over the next bars. The kick is a ring
 * through the liquid, and swells wall, bend and Bloom. The snare turns the Bloom and folds the wall another way. The
 * mids reach out along its points and stir the liquid. The hats sharpen every line, and the twelve notes light the veins
 * and the engraving, each note its own. A new phrase moves the star.
 *
 * The six dials.
 *   PULSE    Kick swell      how hard the music moves it all
 *   TEXTURE  Wax to lace     smooth wax, to lace engraved at every size
 *   FLOW     Melt            crisp crystal, to everything running together
 *   TONE     Skin light      turns the colours, matt to wet mirror
 *   BUILD    Bloom           a small shut jewel, to a wide star of stars
 *   SPACE    Inside out      closed throat to a ring world under a sky
 * And the shared ones. Morph walks the wall through its three gardens; Warp and Twist wring the passage; Turbulence
 * shivers it; Fractal folds it deeper; Spawn parts the Bloom into twins; the front layer widens the way, the back
 * layer deepens the walls; Life buds off carved jewels.
 *
 * Cost. About one and a half times the draw time of the tunnel this replaced.
 */

/** Folds that are shape. What is finer is drawn on, not built, so nothing speckles. */
#define THROAT_FOLDS 3
/** Folds read once for the colour. */
#define THROAT_INK 5
/** How many times the Bloom stands on its own points, and how much smaller each time. */
#define THROAT_BLOOMS 4
#define THROAT_LESS 2.15
/** The icosahedral group's third mirror, and its axes of five and of three. */
const vec3 THROAT_MIRROR = vec3(-0.5, -0.809017, 0.309017);
const vec3 THROAT_FIVE = vec3(0.525731, 0.0, 0.850651);
const vec3 THROAT_THREE = vec3(0.0, 0.356822, 0.934172);
/** Life's births hang this many times nearer than elsewhere, as large to the eye: inside the way, not in its walls. */
#define THROAT_NEAR 2.6

/** The bend: the star is at gBend / |gBend|^2 from the eye. */
vec3 gBend;
float gBendB;
/** Unit, toward the star. */
vec3 gLook;
float gTwist;
float gFlowZ;
float gPulse;
float gMelt;
float gRun;
float gLace;
float gSheen;
float gBurst;
float gWound;
/** The flesh's own numbers: the box it folds in, how far it turns inside out, where it moves to after. */
vec3 gBox;
float gInv;
vec3 gJul;
float gCore;
float gFloor;
mat2 gRoll;
/** A pixel at the eye's unit distance, and at the point the map is read, in the passage's own scale. */
float gPixel;
float gFine;
/** Detail below this is waxed over, whatever the distance. */
float gWax;
float gBore;
/** The Bloom: its place ahead of the eye and across the way, how far open it is, its size. */
float gTip;
vec2 gSway;
/** The Bloom's heart in the world as it is seen: the light in it. */
vec3 gLamp;
float gFlare;
float gVoice;
/** How the Bloom is turned, and how each smaller one is turned on the point it stands on. */
mat3 gTurn;
mat3 gTurnOn;
/** How far out its faces stand on their axes of five, three and two, and how far its points reach. */
vec4 gCut;
/** How far out the whole of it goes, in its own size. */
float gHull;
vec3 gHeart;
float gSize;
/** Slow angles the map reads at every step, worked out once. */
float gDrift;
float gWind;
float gSlide;
float gSwing;
float gRise;

// What the last map read saw.
/** Where in the passage, unbent. */
vec3 gAt;
/** How near the orbit came to the middle, to a face, to an edge; how much the folds shrank it. */
vec4 gTrap;
/** On the Bloom: how near an edge or a window, and where on the folded face. */
vec3 gSkin;
float gRing;
float gUnit;
/** From the walls' place in the palette to the Bloom's. */
float gAcross;
/** How deep behind the open way, 0 at the ridges. */
float gDeep;
/** 1 on the crest of an arch, 0 in the hollow between two. */
float gArch;
/** Which side of a pattern a point fell on after two folds: broad, slow colour. */
vec3 gBroad;
float gBroadS;
/** This read is one of Life's births. */
bool gBud;
/** Only the read that will be coloured keeps the orbit; the march and the normal do not need it. */
bool gKeep;

/** A sine, near enough for a shape: one parabola each way, for the map is read at every step. */
vec3 throatWave(vec3 x) {
    x = 2.0 * fract(x / HOLLOW_TAU) - 1.0;
    return -4.0 * x * (1.0 - abs(x));
}

/** A turn by a about unit n. */
mat3 throatTurn(vec3 n, float a) {
    float c = cos(a);
    vec3 k = n * sin(a);
    vec3 m = n * (1.0 - c);
    return mat3(m.x * n + vec3(c, k.z, -k.y), m.y * n + vec3(-k.z, c, k.x), m.z * n + vec3(k.y, -k.x, c));
}

/** A count that steps in the first part of each bar and then holds, so a tracker that slips late in a bar is not seen: something new every bar. */
float throatStep(float bars) {
    return floor(bars) + smoothstep(0.0, 0.4, fract(bars));
}

void throatSetup() {
    gPulse = 2.0 * uKnob[0];
    float breath = 0.5 - 0.5 * cos(HOLLOW_TAU * hollowPhase(310.0));
    // A build winds the passage open as far as a country under a sky. The drop throws it the rest of the way,
    // inside out, and holds it there for some bars before it closes. (The engine zeroes the build-up on the
    // very frame of the drop, so the drop section takes over from where a full build stood.)
    // The build-up saturates within a bar, so the climb is counted in bars, each winding it on by a stage that
    // is smaller than the last and never the end.
    float climb = abs(SND_SECTION_STATE - 2.0) < 0.5 ? throatStep(SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0)) : 0.0;
    float stage = throatStep(gBars);
    gWound = max(0.12 * smoothstep(0.06, 0.62, gBuild), 0.52 * (1.0 - exp(-0.36 * climb)));
    gHollowTone += 0.10 * stage;
    // The walls keep to one half of the palette and the Bloom to the other, always half of it apart.
    gHollowTone = 0.04 + 0.38 * (0.5 - 0.5 * cos(0.5 * HOLLOW_TAU * gHollowTone));
    gBurst = 0.0;
    if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
        float away = 1.0 - smoothstep(5.0, 9.0, bars);
        gBurst = smoothstep(0.0, 0.5, bars) * away;
        gWound = max(gWound, mix(0.46, 1.0, gBurst) * away);
    }
    // The drop trades the two halves, quickly, for half way through the two are one colour.
    float trade = smoothstep(0.3, 0.7, gBurst);
    gHollowTone += 0.50 * trade;
    gAcross = mix(0.42, -0.50, trade);
    gBurst = max(gBurst, gDrop);
    // On a log scale, so every stretch of the way from throat to ring world takes as long as it looks.
    float open = clamp(0.10 + 0.5 * breath * (1.0 - gWound) + 0.85 * gWound + 1.5 * neonKnob(5), 0.0, 1.0);
    float lean = 0.2 + 0.9 * hollowPhrase(11.0) * smoothstep(0.2, 0.9, open);
    float turn = HOLLOW_TAU * (hollowPhase(95.0) + 0.06 * stage);
    gLook = vec3(sin(lean) * cos(turn), sin(lean) * sin(turn), cos(lean));
    gBend = gLook * (0.08 * exp(3.35 * open)) * (1.0 + 0.08 * gKickBounce * gPulse);
    gBendB = dot(gBend, gBend);

    gTwist = 0.22 * sin(HOLLOW_TAU * hollowPhase(170.0)) + 1.3 * gHollowFlow;
    gFlowZ = HOLLOW_PERIOD * hollowPhase(70.0);
    gMelt = clamp(0.40 * min(2.0 * uKnob[2], 1.0) + 1.2 * max(neonKnob(2), 0.0) + 0.3 * gBuild * uKnob[2], 0.0, 1.0);
    gRun = gMelt * gMelt;
    gLace = clamp(uKnob[1], 0.0, 1.0);
    gWax = 0.10 * pow(1.0 - gLace, 5.0) + 0.003 * (1.0 - gLace);
    gPixel *= 1.0 - 0.55 * smoothstep(0.5, 1.0, max(gLace, uFractal));
    gSheen = clamp(uKnob[3], 0.0, 1.0);

    // The flesh walks a loop of three gardens, a phrase's stride at a time and slowly by itself: orchids, bulbs, reeds.
    float walk = 3.0 * fract(hollowPhase(150.0) + 0.45 * hollowPhrase(41.0) + 0.11 * stage + 0.5 * gHollowForm);
    vec3 at = max(1.0 - abs(mod(walk - vec3(0.0, 1.0, 2.0) + 1.5, 3.0) - 1.5), 0.0);
    at = at * at * (3.0 - 2.0 * at);
    float a = HOLLOW_TAU * hollowPhase(120.0);
    gBox = at.x * vec3(0.75, 0.80, 0.90) + at.y * vec3(0.70, 0.70, 1.15) + at.z * vec3(1.0, 0.55, 0.80);
    gInv = dot(at, vec3(1.20, 1.10, 1.15)) + (0.10 * gKick + 0.06 * gHollowSwell) * gPulse + 0.5 * uFractal;
    gJul = at.x * vec3(0.0, 0.3, -0.6) + at.y * vec3(0.0, 0.05, -0.4) + at.z * vec3(0.2, 0.6, -0.4);
    gJul += vec3(0.06 * sin(a), 0.06 * cos(a * 2.0), 0.0) + 0.07 * gSnareBounce * gPulse * vec3(1.0, -1.0, 0.5);
    gCore = mix(0.64, 0.24, gLace) * (1.0 - 0.3 * uFractal) * (0.72 + 0.28 * min(2.0 * uKnob[2], 1.0));
    gRoll = hollowRot(0.6 + 0.12 * sin(a + 1.0));
    gBore = (1.25 + 0.7 * min(neonKnob(5), 0.0)) * (1.0 + 0.28 * uFrontLayer) + 0.05 * gHollowSwell;
    gFloor = 0.34 + 0.22 * uBackLayer;
    gVoice = clamp(0.35 * SND_MID_ATT * uSoundDrive * gDrive + 0.25 * gKick, 0.0, 1.0);
    float bud = 2.0 * uKnob[4];
    gFlare = clamp((0.22 + 0.35 * gVoice * gPulse + 0.60 * gWound + 0.10 * gBurst) * bud, 0.0, 0.92);
    gSize = (0.30 + 0.14 * bud) * (1.0 + 0.10 * gKick * gPulse);
    // The Bloom sails: near and far, and round the way, while the whole view rolls (see main).
    gTip = 1.55 * (1.0 + 0.22 * sin(HOLLOW_TAU * hollowPhase(520.0))) / (1.0 + 1.25 * sqrt(gBendB)) - 0.12 * gKick * gPulse;
    gSway = 0.34 * vec2(sin(HOLLOW_TAU * hollowPhase(410.0)), cos(HOLLOW_TAU * hollowPhase(330.0)));
    gDrift = HOLLOW_TAU * hollowPhase(300.0);
    gWind = HOLLOW_TAU * hollowPhase(140.0);
    gSlide = HOLLOW_TAU * hollowPhase(700.0);
    gSwing = 0.12 * sin(HOLLOW_TAU * hollowPhase(1100.0));
    gRise = HOLLOW_TAU * fract(0.5 * gBeats);
    // An axis of five always looks your way, so it is a flower of fives and never a likeness: it spins on that axis, nods a
    // little, and every smaller one turns on its own.
    gTurn = throatTurn(vec3(0.0, 1.0, 0.0), 0.553574 + 0.30 * sin(gDrift))
        * throatTurn(vec3(1.0, 0.0, 0.0), 0.30 * cos(2.0 * gDrift))
        * throatTurn(vec3(0.0, 0.0, 1.0), gWind + 0.35 * gSnareBounce * gPulse);
    gTurnOn = throatTurn(THROAT_FIVE, 0.9 * sin(gWind) + 0.5 * gVoice * gPulse + 0.3 * stage);
    // Its solid goes round too: twenty faces, twelve, thirty, and every cut between; the drop shoots it out into a star.
    vec3 form = max(1.0 - abs(mod(0.25 * stage + 3.0 * hollowPhase(110.0) - vec3(0.0, 1.0, 2.0) + 1.5, 3.0) - 1.5), 0.0);
    gCut.xyz = vec3(0.95) + 0.28 * (1.0 - form) / (0.35 + form);
    gCut.xyz = min(gCut.xyz, 1.3);
    gCut.w = 0.75 + 0.85 * gFlare + 0.12 * gKick * gPulse + 0.25 * gBurst;
    gHull = 0.0;
    for (int i = 0; i < THROAT_BLOOMS; i++) gHull = gHull / THROAT_LESS + gCut.w;
    gHull = max(gHull, 1.3) + 0.15;
    vec3 y = vec3(gSway * (1.0 - 0.85 * gBurst), gTip + 0.45 * (1.0 - 0.8 * gBurst));
    gHeart = gEye + y;
    // As large as it may be without closing over the eye.
    gSize = min(gSize, (0.44 + 0.16 * bud + 0.28 * gBurst) * length(y) / gHull);
    gLamp = gEye * 1.0 + (y + gBend * dot(y, y)) / (1.0 + 2.0 * dot(gBend, y) + gBendB * dot(y, y));
}

/**
 * The flesh at p: folded back into a box and turned inside out through a ball, over and over, with a vessel laid
 * at every fold and all of them melted together, each into the ones it branched from. A fold whose vessels would be
 * finer than `fine` is left out, so the lace ends where the eye does.
 */
float throatFlesh(vec3 p, float fine) {
    float s = 1.0;
    float d = 1.0e3;
    vec4 trap = vec4(1.0e3);
    for (int i = 0; i < THROAT_INK; i++) {
        if (i >= THROAT_FOLDS && !gKeep) break;
        p = 2.0 * clamp(p, -gBox, gBox) - p;
        float r2 = dot(p, p);
        float k = clamp(gInv / max(r2, 1.0e-4), 0.9, gInv / 0.16);
        p *= k;
        s *= k;
        p += gJul;
        p.xy = gRoll * p.xy;
        float keep = clamp(0.1875 / (s * fine) - 0.5, 0.0, 1.0);
        if (gKeep) {
            trap = min(trap, mix(vec4(1.0e3), vec4(dot(p, p), abs(p.x), abs(p.y), abs(length(p.xz) - 0.7)), step(0.02, keep)));
            if (i == 1) {
                gBroad = p;
                gBroadS = s;
            }
        }
        if (keep <= 0.0) break;
        if (i >= THROAT_FOLDS) continue;
        float e = (length(p.xy) - gCore * keep) / s;
        d = i == 0 ? e : mix(d, hollowSmin(d, e, (0.03 + 0.6 * gMelt + 1.0 * gRun) / s), keep);
    }
    gTrap = trap;
    return d;
}

/** Keeps the nearer, and lets it melt into what is there. */
void throatMeld(inout float d, float e, float mat, float k) {
    if (e < d) gHollowMat = mat;
    d = hollowSmin(d, e, k);
}

/**
 * The passage itself, unbent. gHollowMat 0 flesh, 1 the Bloom, 2 the membrane, 3 the crystal, 4 the seed.
 */
float throatMap(vec3 q) {
    float zr = q.z - gEye.z;
    float z = q.z + gFlowZ;
    float phase = z * HOLLOW_TAU / HOLLOW_PERIOD;
    vec3 w = q;
    w.xy = hollowRot(gTwist * clamp(zr, -30.0, 30.0) * 0.5) * w.xy;
    float r = length(q.xy);
    float swallow = gKick > 0.0 ? hollowKickRing(q.z) * gPulse : 0.0;
    vec2 dir = w.xy / max(r, 1.0e-4);
    float two = 2.0 * dir.x * dir.y;
    float three = dir.x * (dir.x * dir.x - 3.0 * dir.y * dir.y);
    // The arches of the throat: great soft folds, one behind another all the way down, leaning and lobed, no two alike.
    vec3 swell = throatWave(vec3(phase + 2.0 * two, 6.0 * phase + 0.9 * three + 0.8 * two + gDrift, 2.0 * phase + 1.6 * two));
    float arch = 0.5 + 0.5 * swell.y;
    float bore = gBore + 0.20 * swell.x + 0.10 * swell.z * three - 0.55 * arch * arch * arch - 0.30 * swallow;
    // It widens round the Bloom.
    float room = max(1.0 - 0.7 * (q.z - gHeart.z) * (q.z - gHeart.z), 0.0);
    bore += 0.45 * room * room * (0.3 + gFlare);
    gHollowMat = 0.0;
    gSkin = vec3(0.0);
    gArch = arch;
    float wall = bore - r;
    float d = wall - 0.04;
    gDeep = 0.0;

    // The seed: a carved jewel being swallowed, cut from the same folds as the walls.
    float zs = z - 1.0 * gBeats + 5.0;
    vec3 seed = vec3(q.xy - 0.32 * vec2(cos(phase * 2.0), sin(phase * 2.0)), zs - 16.0 * floor(zs / 16.0 + 0.5));
    float ball = max(length(seed) - 0.24, 0.8 - length(q - gEye));
    bool cut = ball < 0.06;
    if (gBud) {
        seed = gGrowBirthR * 0.17;
        ball = length(seed) - 0.24;
        cut = true;
        d = 1.0;
    }
    if (wall < 0.16 || cut) {
        // Read on the wall's own face, so the relief is one skin: it can fold, but nothing can come loose of it.
        vec3 face = vec3(dir * 1.25, abs(mod(z, 16.0) - 8.0) - 4.0);
        face += 0.34 * gRun * throatWave(1.7 * face.yzx + vec3(0.0, 2.0, 4.0) + gSlide);
        float scale = cut ? 5.0 : 0.62;
        float f = throatFlesh((cut ? seed + 0.05 : face) * scale, gFine * scale) / scale;
        if (cut) {
            ball = hollowSmax(ball, min(f, ball + 0.09), 0.02) * 0.8;
        } else {
            float wide = 0.50 + 0.25 * gMelt;
            float down = clamp((f + 0.10) / wide, 0.0, 1.0);
            down = down * down * (3.0 - 2.0 * down);
            gDeep = down;
            d = (wall + gFloor * down) * 0.70;
        }
    }
    if (ball < d) {
        d = ball;
        gHollowMat = 4.0;
    }

    if (gBud) return d / 0.17;

    // The membrane: stretched across the way with the sound's wave in it, parting as the eye comes to it.
    float zf = z - 16.0 * floor(z / 16.0 + 0.5);
    float slab = abs(zf) - 0.35;
    if (slab < d) {
        float part = mix(0.95, 0.22, smoothstep(0.6, 5.0, abs(zr)));
        float hole = length(w.xy * vec2(0.8, 1.3)) - part;
        float lip = exp(-5.0 * max(hole, 0.0));
        float wave = 0.16 * sndWave(clamp(r * 0.5, 0.0, 1.0)) * gDrive * gPulse;
        float fold = abs(zf - wave * smoothstep(0.0, 0.5, hole) - 0.12 * sin(4.0 * w.x) * (1.0 - lip)) - 0.02 - 0.10 * lip;
        throatMeld(d, hollowSmax(fold, -hole, 0.12) * 0.6, 2.0, 0.1 + 0.25 * gMelt);
    }

    // A glass crystal, half way between.
    vec3 h = vec3(w.xy, zf > 0.0 ? zf - 8.0 : zf + 8.0) - vec3(0.62, 0.0, 0.0);
    h.xz = vec2(h.x + gSwing * h.z, h.z - gSwing * h.x);
    float glass = (abs(h.x) + 0.45 * abs(h.y) + abs(h.z) - 0.22) * 0.66;
    if (glass < d) throatMeld(d, glass, 3.0, 0.03);

    // The Bloom: a solid of the icosahedron's family with itself, smaller, on each of its twelve points, and so on.
    // Shut, they are sunk in one another; it opens by reaching out along every axis of five at once.
    vec3 v = q - gHeart;
    // Spawn parts it into twins.
    if (uSpawn > 0.0) v.x = abs(v.x) - 0.6 * uSpawn;
    float hull = length(v) - gSize * gHull;
    if (hull > 0.10) {
        if (hull < d) {
            d = hull;
            gHollowMat = 0.0;
        }
    } else if (hull < d) {
        float bloom = 1.0e3;
        float unit = gSize;
        float soft = 0.03 + 0.8 * gRun;
        vec3 y = gTurn * v / unit;
        for (int i = 0; i < THROAT_BLOOMS; i++) {
            if ((length(y) - gHull) * unit > bloom || unit < 2.5 * (gFine - 0.85 * gWax)) break;
            y = abs(y);
            for (int k = 0; k < 3; k++) {
                y.xy = abs(y.xy);
                y -= 2.0 * min(dot(y, THROAT_MIRROR), 0.0) * THROAT_MIRROR;
            }
            float five = dot(y, THROAT_FIVE);
            vec3 face = vec3(five, dot(y, THROAT_THREE), y.z) - gCut.xyz;
            float e = hollowSmax(hollowSmax(face.x, face.y, soft), face.z, soft);
            // The arm the next one stands on, waisted.
            float arm = max(length(y - five * THROAT_FIVE) - 0.10 - 0.12 * abs(five - 0.5 * gCut.w - 0.5), five - gCut.w);
            e = hollowSmin(e, max(arm, 0.5 - five) * 0.95, 0.10 + 0.25 * gMelt) * unit;
            if (e < bloom) {
                float top = max(face.x, max(face.y, face.z));
                float mid = max(min(face.x, face.y), min(max(face.x, face.y), face.z));
                gSkin = vec3(top - mid, face.y, top);
                gRing = float(i);
                gUnit = unit;
            }
            bloom = i == 0 ? e : hollowSmin(bloom, e, (0.04 + 0.25 * gMelt) * unit);
            y = gTurnOn * (y - gCut.w * THROAT_FIVE) * THROAT_LESS;
            unit /= THROAT_LESS;
        }
        throatMeld(d, bloom * 0.92, 1.0, 0.02 + 0.08 * gMelt);
    }
    return d;
}

/** The passage seen through the bend, at p in the world. */
float hollowMap(vec3 p) {
    vec3 x = p - gEye;
    float x2 = dot(x, x);
    float k = max(1.0 - 2.0 * dot(gBend, x) + gBendB * x2, 1.0e-6);
    gAt = gEye + (x - gBend * x2) / k;
    gFine = gPixel * (0.05 + sqrt(x2)) / k + gWax;
    // Turbulence shivers the passage's own space, so it shrinks toward the star with everything else.
    if (gHollowChaos != 0.0) gAt += gHollowChaos * 0.10 * sin(gAt.yzx * 3.5 + uTime * HOLLOW_RATE(1500) + vec3(0.0, 2.1, 4.2));
    if (gBud) gFine = 0.004;
    float d = throatMap(gAt);
    if (gBud) return d;
    // The nearest point of a ball through an inversion.
    return d * k / (1.0 + max(d, 0.0) * sqrt(gBendB * k));
}

float throatField(vec3 p) {
    float m = 0.0;
    // One map call in a loop: Life's births while they live, buds of the seed's kind, then the world.
    m = 1.0e3;
    float mat = 0.0;
    vec4 trap = vec4(1.0);
    for (int i = min(int(uLife), 0); i < 4; i++) {
        gBud = i < 3;
        if (gBud && !growBorn(i)) continue;
        float c = hollowMap(gBud ? growBirthAt(i, gEye + THROAT_NEAR * (p - gEye)) : p);
        if (gBud) {
            c = growBirthDist(c) / THROAT_NEAR;
            if (c < m) {
                m = c;
                mat = gHollowMat;
                trap = gTrap;
            }
        } else if (c < m) {
            m = c;
        } else {
            gHollowMat = mat;
            gTrap = trap;
        }
    }
    return m;
}

/**
 * The liquid everything here is painted with: a swirl fed by a swirl fed by a swirl, one field through walls, Bloom
 * and sky, so its bands run over every border. p round the eye; px how much of it a pixel covers. x where in the
 * bands, 0..1 and back; y the drawn contour; z how strong the bands may be before they are finer than a pixel.
 */
vec3 throatOil(vec3 p, float px) {
    // A build folds it into a mirror, and lets it go again.
    p.xy = mix(p.xy, abs(p.xy) - 0.3, smoothstep(0.1, 0.4, gWound));
    float stir = 0.50 + 0.9 * gMelt + 0.15 * gVoice;
    p += stir * sin(1.5 * p.yzx + vec3(gSlide, 2.1 - gRise, 4.2 + gDrift));
    p += 0.6 * stir * sin(2.3 * p.zxy + vec3(1.0 + gDrift, 3.0, gSlide - gWind));
    float b = p.x + 0.7 * p.y + 0.5 * p.z + 0.35 * sin(3.1 * p.y - gRise);
    // The kick is a ring that runs out through all of it at once.
    float ring = length(p) - 5.0 * (1.0 - gKick);
    b += 0.45 * gKick * gPulse * exp(-2.0 * ring * ring);
    float keep = smoothstep(0.35, 0.08, px * (2.0 + 2.0 * stir));
    float lines = abs(fract(4.2 / HOLLOW_TAU * 2.0 * b + 0.25) - 0.5);
    float drawn = smoothstep(0.10 + 0.08 * gHat + 2.0 * px, 0.03, lines) * keep;
    return vec3(0.5 + 0.5 * sin(4.2 * b), drawn, keep);
}

/** The sky round the star: a slow aurora of the same folds, laid flat. */
vec3 throatSky(vec3 rd, float lines) {
    rd = growBackdrop(rd, 0.35);
    float x = sqrt(max(0.5 - 0.5 * dot(rd, gLook), 0.0));
    vec3 deep = mix(hollowCol(gHollowTone + 0.22) * 0.75, hollowCol(gHollowTone + 0.26) * 0.30, smoothstep(0.05, 0.40, x));
    deep = mix(deep, hollowCol(gHollowTone + 0.30) * 0.07, smoothstep(0.25, 0.8, x));
    vec2 p = rd.xy * 1.7 / (0.55 + abs(rd.z));
    float glow = 1.0;
    float near = 1.0e3;
    for (int i = 0; i < 5; i++) {
        p = abs(p) / clamp(dot(p, p), 0.12, 4.0) - vec2(0.62 + 0.06 * sin(HOLLOW_TAU * hollowPhase(80.0)), 0.42 + 0.05 * gWound);
        p = gRoll * p;
        near = min(near, abs(p.y));
        glow *= 0.5 + 0.5 * min(length(p), 1.6);
    }
    deep *= 0.55 + 0.6 * smoothstep(0.0, 1.0, glow);
    vec3 oil = throatOil(3.0 * rd, 0.01);
    deep = mix(deep, hollowCol(gHollowTone + 0.20 + 0.14 * oil.x) * (0.10 + 0.50 * oil.x), 0.7);
    deep *= 1.0 - 0.6 * oil.y;
    deep += hollowCol(gHollowTone + 0.24 + 0.08 * glow) * exp(-9.0 * near) * lines * (0.10 + 0.25 * gBurst + 0.2 * gDrive) * (1.0 - 0.7 * smoothstep(0.3, 0.9, x));
    return deep;
}

/** Turns the way ahead (+z) onto unit w, the short way. */
vec3 throatToward(vec3 v, vec3 w) {
    vec3 ax = vec3(-w.y, w.x, 0.0);
    return v * w.z + cross(ax, v) + ax * (dot(ax, v) / (1.0 + max(w.z, -0.9)));
}

/** Filigree: circles in circles. x a line, y a field. */
vec2 throatLace(vec2 p, float px) {
    float s = 1.0;
    float line = 0.0;
    float field = 0.0;
    for (int i = 0; i < 5; i++) {
        p = abs(p - 2.0 * floor(p * 0.5 + 0.5)) - vec2(0.55, 0.45);
        float k = 0.72 / max(dot(p, p), 0.07);
        p *= k;
        s *= k;
        float keep = smoothstep(1.0, 3.0, 0.35 / (s * px));
        float e = min(abs(p.y - 0.25), abs(length(p) - 1.1)) / s;
        line = max(line, keep * smoothstep(1.6 * px, 0.0, e - 0.010 / s));
        field = mix(field, 0.5 + 0.5 * sin(1.7 * p.x), 0.5 * keep);
    }
    return vec2(line, field);
}

void main() {
    vec2 uv = view();
    hollowSetup();
    vec3 ro;
    vec3 rd;
    hollowView(uv, ro, rd);
    growEye(ro);
    gPixel = 1.9 / (uCamFocal * uResolution.y * 0.5);
    throatSetup();
    vec3 way = normalize(mix(vec3(0.0, 0.0, 1.0), gLook, 0.9));
    mat2 roll = hollowRot(HOLLOW_TAU * hollowPhase(230.0));
    rd.xy = roll * rd.xy;
    rd = throatToward(rd, way);
    // Life's births hang on the screen's axes, so those turn with the view.
    for (int i = 0; i < 3; i++) {
        gGrowBasis[i].xy = roll * gGrowBasis[i].xy;
        gGrowBasis[i] = throatToward(gGrowBasis[i], way);
    }
    float n = HOLLOW_STEPS;
    gKeep = false;
    float t = 0.02 + 0.05 * hollowDither();
    bool hit = false;
    float d = 1.0;
    float count = 0.0;
    // Steps are taken a third too long, and taken back when the open space round two stops in a row did not meet.
    float over = 1.35 / (1.0 + 0.5 * gHollowChaos);
    float gone = 0.0;
    float last = 0.0;
    for (int i = 0; i < HOLLOW_MAX_STEPS; i++) {
        if (float(i) >= n || t > 40.0) break;
        d = throatField(ro + rd * t);
        count += 1.0;
        if (over > 1.0 && last + max(d, 0.0) < gone) {
            t += last - gone;
            over = 1.0;
            gone = 0.0;
            continue;
        }
        // The Bloom's engraving shows where on its faces a ray stopped, so it is met closer.
        if (d < (gHollowMat == 1.0 ? 0.0020 : 0.0040) * (0.3 + t)) {
            hit = true;
            break;
        }
        last = d;
        gone = gHollowMat == 1.0 ? 0.95 * d : d * over;
        t += gone;
    }
    if (!hit) t -= gone;
    // Out of steps close to something: a crevice, not the sky.
    bool lost = !hit && d < 0.04 * (0.3 + t);
    if (lost) hit = true;

    vec3 col = vec3(0.0);
    if (!hit) col = throatSky(rd, 1.0);
    // The light in the Bloom's heart.
    vec3 lampHue = hollowCol(gHollowTone + gAcross + 0.10);
    vec3 toLamp = gLamp - ro;
    float along = clamp(dot(toLamp, rd), 0.0, t);
    float miss = length(toLamp - rd * along) / max(length(toLamp), 0.05);
    if (hit) {
        vec3 p = ro + rd * t;
        float e = 0.0020 * (0.3 + t);
        vec3 g = vec3(0.0);
        // One call in a loop: the normal's three taps, against the distance the ray stopped at.
        for (int i = min(int(uLife), 0); i < 3; i++) {
            gKeep = i == 2;
            vec3 k = e * vec3(i == 0, i == 1, i == 2);
            g += k * (throatField(p + k) - d);
        }
        vec4 trap = gTrap;
        vec3 broad = gBroad;
        float broadS = gBroadS * 0.62;
        float deepness = gDeep;
        float arch = gArch;
        vec3 at = gAt;
        vec3 skin = gSkin;
        float mat = lost ? 0.0 : gHollowMat;
        float ring = gRing;
        float unit = gUnit;
        float fine = gFine;
        vec3 nor = length(g) > 1.0e-9 ? normalize(g) : -rd;
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        // A slope steeper than a distance can have straddles a tear between folds: no rim light and no gloss there.
        float whole = smoothstep(2.2, 1.1, length(g) / (e * e));
        float rim = pow(1.0 - ndv, 3.0) * whole;
        float occ = clamp(1.15 - count / n, 0.0, 1.0);
        vec3 key = normalize(vec3(-0.5, 0.75, -0.4));
        float sun = clamp(dot(nor, key), 0.0, 1.0);
        vec3 l = gLamp - p;
        float ll = dot(l, l) / max(dot(toLamp, toLamp), 1.0e-3);
        float lamp = clamp(dot(nor, normalize(l)) * 0.7 + 0.3, 0.0, 1.0) / (0.35 + 1.6 * ll);
        vec3 bounce = reflect(rd, nor);

        // One engraving for all of it: on the Bloom in its folded faces, on the flesh in its own folds.
        vec2 cut = 0.9 * broad.xz;
        float px = 0.6 * fine * broadS;
        if (mat > 0.5 && mat < 1.5) {
            px = 1.6 * fine / unit;
        }
        vec2 lace = throatLace(cut, px);

        // Flesh: broad pools of colour from the first folds, ink in the creases, veins of light along the last.
        // One colour for the walls and its shades, one accent in the lines, and the Bloom against both.
        float hue = gHollowTone + 0.04 * sin(at.z * HOLLOW_TAU / HOLLOW_PERIOD);
        float crease = smoothstep(0.02, 0.55, sqrt(trap.x));
        vec3 round = at - gEye;
        vec3 oil = throatOil(vec3(1.3 * round.xy, 0.8 * round.z), 1.3 * fine);
        float band = mix(0.5, oil.x, oil.z);
        vec3 body = hollowCol(hue + 0.24 * band + 0.05 * ndv);
        vec3 base = mix(body * 0.85 + 0.08, mix(body, hollowCol(hue + 0.12), 0.7) * 0.45, smoothstep(0.0, 0.8, deepness));
        base *= (0.55 + 0.45 * crease) * (0.42 + 0.9 * arch * arch);
        base *= mix(1.0, 0.55 + 0.9 * lace.y, gLace);
        vec3 accent = hollowCol(hue + 0.30);
        base = mix(base, accent * 0.8, lace.x * gLace * 0.35);
        base = mix(base, body * body * 0.12, oil.y * (0.25 + 0.75 * gLace));
        base *= 0.6 + 1.4 * band;
        float note = sndChroma(mod(floor(6.0 * trap.w + 3.0 * abs(broad.y) + 12.0), 12.0)) * gDrive;
        float vein = smoothstep(0.025, 0.0, trap.w) * (0.2 + 0.8 * arch);
        vec3 glow = accent * vein * (0.06 + 1.2 * note * note + 0.5 * gHat) * (0.35 + deepness);
        glow += body * smoothstep(0.75, 1.05, deepness) * (0.10 + 0.5 * gBurst + 0.25 * gKick);
        float wet = 0.15 + 0.8 * gSheen * gSheen;
        glow += body * gSheen * gSheen * (0.05 + 0.55 * rim) * (0.4 + 0.6 * crease);
        if (mat > 3.5) {
            base = mix(vec3(1.0, 0.78, 0.42), hollowCol(hue + 0.30), 0.35) * (0.35 + crease);
            glow = accent * (1.0 - crease) * 1.6;
            wet = 0.8;
        } else if (mat > 2.5) {
            base = hollowCol(hue + 0.6 * ndv) * 0.25;
            glow = throatSky(bounce, 0.25) * 1.3;
            wet = 1.2;
        } else if (mat > 1.5) {
            float strand = 0.5 + 0.5 * sin(30.0 * atan(at.y, at.x) + 8.0 * length(at.xy));
            base = mix(body, accent, 0.35 * strand);
            glow = vec3(0.0);
            wet = 0.9;
        } else if (mat > 0.5) {
            // The same bands in its own half of the palette, darker toward the heart, and every edge a drawn light.
            float deep = clamp(ring / 3.0, 0.0, 1.0);
            vec3 paint = hollowCol(gHollowTone + gAcross + 0.24 * band + 0.10 * deep);
            float fade = smoothstep(0.12, 0.02, fine / unit);
            float edge = fade * (0.8 - 0.55 * deep) * smoothstep(0.028 + 1.5 * fine / unit, 0.0, skin.x);
            base = paint * paint * (0.35 + 1.1 * band) * (1.0 - 0.35 * deep) * mix(1.0, 1.5 - step(1.0, mod(9.0 * skin.y, 2.0)) * 0.9, gLace * smoothstep(0.25, 0.08, 9.0 * fine / unit));
            base = mix(base, body * 0.8, 0.4 * oil.y);
            vec3 light = mix(hollowCol(gHollowTone + 0.30 + 0.10 * deep), vec3(1.0, 0.72, 0.30), 0.6);
            glow = light * edge * (0.55 + 0.5 * gHat + 0.4 * gKick) * (1.0 + gLace * note);
            glow += paint * paint * deep * 0.12;
            wet = 0.25;
        }
        col = base * (0.08 + 0.75 * sun + 0.18 * ndv + 0.12 * clamp(0.5 - 0.5 * nor.y, 0.0, 1.0)) * occ;
        col += base * lampHue * lamp * 1.3 * occ;
        col += glow * gHollowGlow;
        col += mix(body, vec3(1.0), 0.3) * rim * 0.35 * occ;
        if (gSheen > 0.55) col = mix(col, throatSky(bounce, 0.2) + base * 0.4, 0.45 * smoothstep(0.55, 1.0, gSheen) * (0.3 + 0.7 * rim));
        col += (0.5 + 0.5 * lampHue) * wet * (0.3 + 1.4 * gSheen) * (pow(clamp(dot(bounce, key), 0.0, 1.0), 40.0) + 0.7 * pow(clamp(dot(bounce, normalize(l)), 0.0, 1.0), 18.0) / (0.5 + ll)) * occ * whole;
        float fog = 1.0 - exp(-0.04 * t - 0.035 * length(at - gEye));
        col = mix(col, hollowCol(gHollowTone + 0.06) * mix(0.10, 0.9, smoothstep(6.0, 40.0, length(at - gEye))), fog);
    }
    col += lampHue * exp(-5.0 * miss) * 0.22 * (0.5 + gFlare) * step(0.0, dot(toLamp, rd));
    fragColor = hollowFinish(col, 1.0);
}
