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

// Hollow Hive: the queen, and the queen inside the queen.
// Deep in the hive someone sits facing you: an insect empress in enamel and gold, hands folded round a drop of
// lit honey, wings of stained glass spread behind her, on a throne that is one six-sided fractal folding and
// unfolding itself. Her face is a mask, and the mask is a door: it parts down the middle, its halves swing
// away, and behind it is another empress, a different one, coming forward to take her place, with another
// behind her. Bee, mantis, owl-moth, ant: four faces, one drawing, melted into each other.
//
// Music: a phrase ends and the mask opens; the drop throws one open every bar, four in a row. kick - the mandibles
// part and a ring of gold runs out through the throne; snare - the feelers whip and the wings clap; hats - the
// filigree in the enamel glints; the twelve notes are twelve sectors of the throne and the eyes' facets; mids fold
// the throne (its angle is the fractal's own parameter); build - one thing a bar: the throne closes and
// turns, the wings rise, the enamel runs, the mask comes ajar, throne and eyes swell round her while the eye closes in;
// silence - she sleeps, everything settles.
// HOW. One field (hollowMap): the throne, a kaleidoscopic fold of six; the figure, a dozen smooth-joined solids,
// read once for each mask that shows. The wings are laid in without marching. Every surface is then engraved by
// a second fractal read only where a ray lands (hiveInlay).
// The knobs: PULSE "Royal pulse" how hard the music moves her; TEXTURE "Filigree" from bare enamel to deep gold
// engraving; FLOW "Honey melt" from crisp to running; TONE "Enamel" the hues, and from lacquer to polished metal;
// BUILD "Mask and wings" from wings folded shut to the mask standing wide open; SPACE "Throne fold" from a tight jewel to a spread star.
// Morph draws the throne forward until it grows out of her, and stretches her face; Warp turns the throne's fold; Turbulence shivers it all.

vec4 gFace;      // the mask's proportions: eye spread, eye size, jaw length, brow width
vec4 gFace2;     // the same for the one behind it
float gOpen;     // 0 shut .. 1 swung clear
float gMask;     // the number of the mask in front, for its colours
float gMelt;
float gClimb;     // bars of build, 0 outside one (hiveClimb)
float gWing;
float gMeld;
vec2 gFoldA;     // cos, sin of the throne's two turns
vec2 gFoldB;
mat2 gThroneTurn;
float gReach;
mat2 gJawTurn;
float gWhip;
float gPulse;
float gNotes[12];
/** Half a pixel at the read, world units: finer rings of the throne are not drawn. */
float gLod;
/** What the last read hit: 0 throne, 1 mask, 2 eye, 3 gold (feelers, jaws, brow), 4 body, 5 the honey drop. */
float gMat;
/** 0 the mask in front, 1 the one behind it. */
float gLevel;
/** The point in the mask's own space, and the throne's orbit trap. */
vec3 gAt;
vec4 gTrap;

/** The four faces, as proportions. */
vec4 hiveFace(float n) {
    n = mod(n, 4.0);
    return n < 0.5 ? vec4(0.80, 0.80, 0.62, 0.92) : n < 1.5 ? vec4(1.12, 0.46, 1.05, 0.78) : n < 2.5 ? vec4(0.54, 0.56, 0.42, 1.12) : vec4(0.98, 0.34, 0.80, 0.98);
}

vec3 hiveInk(vec3 own, float t) {
    return mix(own, hollowCol(gHollowTone + t), 0.4);
}

/**
 * How far the build has climbed: its bars, one after another, each eased in over its first third, so that a
 * tracker's correction later in the bar does not show; it goes on for as long as the build does, and lets go as the drop lands.
 */
float hiveClimb() {
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float state = SND_SECTION_STATE;
    if (abs(state - 2.0) < 0.5) return SND_SECTION_BARS + smoothstep(0.0, 0.36, ph);
    return abs(state - 3.0) < 0.5 ? 5.0 * (1.0 - smoothstep(0.0, 0.4, SND_SECTION_BARS + ph)) : 0.0;
}

void hiveSetup() {
    gPulse = 1.0 + 2.0 * neonKnob(0);
    // Every bar of the build brings something of its own: the throne closes and turns, the wings rise, the enamel
    // runs, the mask comes ajar, the throne grows round her and her eyes with it.
    gClimb = hiveClimb();
    vec4 stage = clamp(gClimb - vec4(0.0, 1.0, 2.0, 3.0), 0.0, 1.0);
    float last = clamp(gClimb - 4.0, 0.0, 1.0);
    gHollowTone += 0.09 * gClimb;
    gWing = 0.42 * stage.y + 0.22 * sin(HOLLOW_TAU * uCamTravel / 16.0);
    for (int i = 0; i < 12; i++) gNotes[i] = sndChroma(float(i)) * gDrive * min(gPulse, 1.4);
    float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float n = gPhraseN;
    gOpen = smoothstep(0.84, 1.0, gPhrasePh);
    // The drop: a mask a bar, four bars, which ends on the face it began with.
    if (abs(SND_SECTION_STATE - 3.0) < 0.5 && bars < 4.0) {
        n += floor(bars);
        gOpen = smoothstep(0.1, 1.0, fract(bars));
    }
    float ajar = max(max(neonKnob(4), 0.0) * 2.0, 0.62 * stage.w * smoothstep(0.0, 0.1, gPhrasePh) * step(1.5, SND_SECTION_STATE));
    gOpen = clamp(max(gOpen * min(1.0 + 2.0 * neonKnob(4), 1.0), ajar * (0.72 + 0.06 * gKickBounce)), 0.0, 1.0);
    gMask = mod(n, 4.0);
    gFace = hiveFace(n);
    gFace2 = hiveFace(n + 1.0);
    gFace = mix(gFace, vec4(1.22, 0.95, 1.1, 0.70), clamp(0.6 * gHollowForm + 0.55 * last, 0.0, 0.8));
    gMelt = clamp(0.12 + 0.62 * stage.z + 1.6 * neonKnob(2), 0.0, 1.4);
    gMeld = min(gHollowForm + 0.5 * last, 1.0);
    float br = sin(HOLLOW_TAU * hollowPhase(330.0));
    float a = 0.16 * br + 0.35 * clamp(uWarp, 0.0, 1.0) + 0.45 * neonKnob(5) + (0.10 * sndShaped(SND_MIDDLE) * gDrive + 0.05 * gKickBounce) * gPulse + 0.10 * gClimb;
    float b = 0.35 + 0.22 * sin(HOLLOW_TAU * hollowPhase(210.0) + 1.0) + 0.25 * stage.x + 0.4 * gDrop;
    gFoldA = vec2(cos(a), sin(a));
    gFoldB = vec2(cos(b), sin(b));
    gThroneTurn = hollowRot(HOLLOW_TAU * uCamTravel / 64.0 + 0.35 * gClimb);
    gReach = 1.0 + 0.45 * neonKnob(5) - 0.30 * stage.x + 0.24 * last + 0.12 * gDrop;
    gJawTurn = hollowRot(0.10 + 0.45 * gKick * gPulse + 0.35 * stage.w);
    gWhip = 0.12 * sin(HOLLOW_TAU * gBeats * 0.25) + 0.3 * gSnareBounce * gPulse;
}

float hiveEll(vec3 p, vec3 r) {
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / max(k1, 1.0e-4);
}

/** Into the thirty degree wedge that a hexagon's mirrors make: 0 <= y <= x tan 30. */
vec2 hiveHexFold(vec2 p) {
    p = abs(p);
    p -= 2.0 * min(dot(p, vec2(0.8660254, -0.5)), 0.0) * vec2(0.8660254, -0.5);
    return p - 2.0 * min(dot(p, vec2(0.5, -0.8660254)), 0.0) * vec2(0.5, -0.8660254);
}

/** The throne: a hexagon of gold with a smaller one at each corner, and at each of theirs, tipped a little more each time. */
float hiveThrone(vec3 p) {
    p.y -= 0.15;
    p.z -= 2.0 - 1.5 * gMeld;
    float r0 = length(p.xy);
    float ring = gKick > 0.0 ? max(1.0 - 1.4 * abs(r0 - mix(5.5, 0.8, gKick)), 0.0) * smoothstep(0.0, 0.3, gKick) * gPulse : 0.0;
    p.z += 0.10 * r0 * r0 - 0.35 * ring;
    p.xy = gThroneTurn * p.xy;
    float s = 1.0 / (2.1 * gReach);
    p *= s;
    vec4 trap = vec4(9.0);
    float d = 9.0;
    float w = 0.075;
    for (int i = 0; i < 6; i++) {
        // Each ring is gone before it is thinner than a pixel.
        float fine = clamp(w / s / gLod - 0.7, 0.0, 1.0);
        if (fine <= 0.0) break;
        p.xy = hiveHexFold(p.xy);
        vec2 q = vec2(p.x - 1.0, p.z);
        // A moulded bar, a bead at the middle of each side, a rib in to the middle.
        float bar = max(abs(q.x) * 0.8660254 + abs(q.y) * 0.5, abs(q.y)) - w;
        float bead = length(vec3(q.x, p.y, q.y)) - 2.0 * w;
        float rib = length(vec3(p.y, max(abs(p.x - 0.72) - 0.28, 0.0), p.z)) - 0.45 * w;
        float c = (min(min(bar, bead), rib) + w * (1.0 - fine)) / s;
        if (c < d) {
            d = c;
            trap.x = float(i);
        }
        trap.y = min(trap.y, abs(q.x) + 0.3 * float(i));
        trap.z = min(trap.z, length(p));
        trap.w = min(trap.w, bead / s);
        p -= vec3(1.0, 0.5773503, 0.0);
        p.xz = vec2(gFoldA.x * p.x - gFoldA.y * p.z, gFoldA.y * p.x + gFoldA.x * p.z);
        p.yz = vec2(gFoldB.x * p.y - gFoldB.y * p.z, gFoldB.y * p.y + gFoldB.x * p.z);
        p *= 2.05;
        s *= 2.05;
    }
    gTrap = trap;
    return d * 0.8;
}

/** One empress's head, f her proportions. p.x is already folded: she is the same on both sides. */
float hiveHead(vec3 p, vec4 f, inout float mat) {
    float skull = hiveEll(p - vec3(0.0, 0.32, 0.05), vec3(f.w, 0.92, 0.78));
    float chin = hiveEll(p - vec3(0.0, -0.55 * f.z - 0.25, -0.12), vec3(0.42, 0.62 * f.z + 0.2, 0.48));
    float d = hollowSmin(skull, chin, 0.45);
    // The ridge of the nose and the hollow each side of it.
    d = hollowSmin(d, hollowCapsule(p, vec3(0.0, 0.75, -0.66), vec3(0.0, -0.35, -0.72), 0.09), 0.16);
    d = hollowSmax(d, 0.20 - length(p - vec3(0.36, -0.28, -0.80)), 0.18);
    mat = 1.0;
    // Eyes: great domes let into the sides of the head.
    vec3 e = p - vec3(f.x, 0.36, -0.30);
    e.xy = mat2(0.949, 0.315, -0.315, 0.949) * e.xy;
    float r = 0.24 + 0.36 * f.y;
    float eye = hiveEll(e, vec3(r, 1.32 * r + 0.1, r * 0.95));
    d = hollowSmin(d, eye + 0.035, 0.12);
    if (eye < d) {
        d = eye;
        mat = 2.0;
    }
    // The brow's three small eyes, the feelers, the mandibles.
    float gold = min(length(p - vec3(0.0, 0.98, -0.62)) - 0.085, length(p - vec3(0.21, 1.10, -0.48)) - 0.065);
    vec3 elbow = vec3(0.50 + 0.3 * gWhip, 1.55, -0.95);
    float feel = hollowCapsule(p, vec3(0.20, 0.80, -0.68), elbow, 0.05);
    vec3 q = p - elbow;
    vec3 tip = vec3(1.05, 0.42 + 0.8 * gWhip, -0.25);
    float h = clamp(dot(q, tip) / dot(tip, tip), 0.0, 1.0);
    // The feeler curls at its end and thickens to a club.
    vec3 c = q - tip * h + vec3(-tip.y, tip.x, 0.0) * 1.7 * h * (h - 1.0) * (0.6 + h);
    feel = min(feel, length(c) - 0.035 - 0.05 * h * h - 0.012 * abs(sin(h * 34.0)));
    gold = min(gold, feel * 0.5);
    vec3 m = p - vec3(0.30, -0.70 - 0.62 * f.z, -0.42);
    m.xy = gJawTurn * m.xy;
    float along = clamp(-m.y / 0.62, 0.0, 1.0);
    m.x += 0.36 * along * along - 0.10 * sin(along * 3.14);
    m.z += 0.18 * along;
    m.y += 0.62 * along;
    gold = min(gold, (length(m) - mix(0.13, 0.015, along)) * 0.7);
    if (gold < d) mat = 3.0;
    return hollowSmin(d, gold, 0.05);
}

float hollowMap(vec3 p) {
    if (gHollowChaos > 0.0) p += gHollowChaos * 0.06 * sin(p.yzx * 5.0 + uTime * HOLLOW_RATE(1500) + vec3(0.0, 2.1, 4.2));
    gLevel = 0.0;
    gAt = p;
    // The throne stands behind: it is only read where nothing nearer hides how far off it is.
    float r2 = dot(p.xy, p.xy);
    float back = (0.8 - 1.5 * gMeld - 0.10 * r2 - p.z) * 0.7;
    float far = length(p - vec3(0.0, -0.5, -0.2)) - 3.35 - 1.4 * gOpen;
    float d = min(back, far) > 0.6 ? back : hiveThrone(p);
    gMat = 0.0;
    if (far > 0.4) return min(d, far);
    // Enamel melts: the figure is drawn downward in runs.
    float run = 0.5 + 0.5 * sin(p.x * 6.0 + 1.3 * sin(p.x * 3.1 + uTime * HOLLOW_RATE(300)) + 0.8 * p.z);
    run = gMelt * (0.75 * run * run + 0.10) * smoothstep(1.3, -1.0, p.y);
    vec3 q = vec3(abs(p.x), p.y + run, p.z);
    // The body: shoulders, a waist, arms folded in front, the drop of honey between the hands.
    // (Above her neck and below her jaws only a bound is read.)
    float body = q.y + 0.75;
    if (q.y < -0.45) {
        body = hiveEll(q - vec3(0.0, -2.55, 0.35), vec3(1.05, 0.95, 0.8));
        body = hollowSmin(body, hollowCapsule(q, vec3(0.0, -1.2, 0.2), vec3(0.0, -2.0, 0.3), 0.30), 0.35);
        float arm = hollowCapsule(q, vec3(0.92, -2.05, 0.1), vec3(1.42, -2.95, -0.75), 0.17);
        arm = hollowSmin(arm, hollowCapsule(q, vec3(1.42, -2.95, -0.75), vec3(0.34, -2.32, -1.45), 0.12), 0.10);
        arm = hollowSmin(arm, hollowCapsule(q, vec3(0.34, -2.32, -1.45), vec3(0.13, -1.75, -1.52), 0.06), 0.08);
        body = hollowSmin(body, arm, 0.14);
    }
    float drop = length(q - vec3(0.0, -2.12, -1.46)) - 0.20 - 0.05 * gThump * gPulse;
    float k = 0.08 + 0.7 * gMeld + 0.15 * min(gMelt, 1.0);
    float mat = body < d ? 4.0 : 0.0;
    d = hollowSmin(d, body, k);
    if (drop < d) mat = 5.0;
    d = min(d, drop);
    // The masks: the one in front parts and swings away on its hinges, the one behind comes forward.
    float shown = gOpen > 0.0 ? 2.0 : q.y < -2.5 ? 0.0 : 1.0;
    if (shown < 0.5) d = min(d, -2.1 - q.y);
    for (float i = 0.0; i < shown; i += 1.0) {
        vec3 a = q;
        float s = 1.0;
        if (i < 0.5) {
            if (gOpen > 0.0) {
                s = 1.0 + 0.9 * gOpen;
                a.xz -= vec2(0.9 + 1.7 * gOpen * gOpen, 0.4 - 1.2 * gOpen);
                a.xz = hollowRot(-2.2 * gOpen) * a.xz;
                a /= s;
                a.xz += vec2(0.9, 0.4);
            }
        } else {
            s = mix(0.55, 1.0, gOpen);
            a.z -= 0.35 * (1.0 - gOpen);
            a /= s;
        }
        // Well clear of the head only a ball round it is read.
        float bound = (length(a - vec3(0.6, 0.25, -0.5)) - 2.7) * s;
        if (bound > 0.5) {
            d = min(d, bound);
            continue;
        }
        float m = 0.0;
        float h = hiveHead(a, i < 0.5 ? gFace : gFace2, m);
        // Open, the front mask is a shell cut down the middle.
        if (i < 0.5 && gOpen > 0.0) h = max(h, max(-a.x, -h - 0.10));
        h *= s;
        if (h < d) {
            mat = m;
            gAt = a;
            gLevel = i;
        }
        d = hollowSmin(d, h, k * 0.4);
    }
    gMat = mat;
    return d / (1.0 + 0.55 * gMelt);
}

float hiveField(vec3 p) {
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
 * The engraving: a small fractal of its own, read once a hit. x how near a line of the inlay runs (0 on it),
 * y a hue for the field between the lines, z a finer line inside that.
 */
vec3 hiveInlay(vec3 p) {
    vec3 t = vec3(9.0, 0.0, 9.0);
    float s = 1.0;
    p = 1.3 - abs(mod(p, 5.2) - 2.6);
    mat2 turn = hollowRot(0.55 + 0.4 * gFoldA.y);
    for (int i = 0; i < 6; i++) {
        p.xy = hiveHexFold(p.xy);
        p.z = abs(p.z);
        p = p * 1.75 - vec3(0.92, 0.30, 0.55);
        p.xz = turn * p.xz;
        s *= 1.75;
        float l = min(abs(p.x), abs(p.y - 0.2)) / s;
        if (i == 2) t.x = l;
        if (i == 4) t.z = l;
        t.y += exp(-3.0 * length(p));
    }
    return t;
}

/** The wings: four panels of leaded glass on a plane behind her. rgb and cover. */
vec4 hiveWings(vec3 ro, vec3 rd, float far) {
    float tw = (1.15 - ro.z) / max(rd.z, 1.0e-3);
    if (rd.z <= 0.0 || tw > far) return vec4(0.0);
    vec2 p = (ro + rd * tw).xy - vec2(0.0, -1.4);
    p.x = abs(p.x);
    float beat = (0.10 * sin(HOLLOW_TAU * gBeats * 0.5) + 0.25 * gSnareBounce) * gPulse;
    vec4 sum = vec4(0.0);
    for (int i = 0; i < 2; i++) {
        float up = i == 0 ? 1.0 : 0.0;
        vec2 q = hollowRot(mix(-0.35, 0.62, up) + beat * (0.6 + up) + gWing * mix(-0.7, 1.0, up) - min(neonKnob(4), 0.0) * mix(-1.1, 1.5, up)) * (p - vec2(0.35, 0.0));
        float x = q.x / mix(3.3, 4.6, up);
        if (x <= 0.0 || x >= 1.0) continue;
        float w = mix(1.0, 1.15, up) * sqrt(x * (1.0 - x) * 4.0) * (0.35 + 0.75 * x);
        float e = w - abs(q.y - 0.35 * x);
        if (e <= 0.0) continue;
        // Leading: cells that split in four and split again, more often toward the rim.
        vec2 c = vec2(x * 3.0, q.y * 1.6);
        c.x += 0.4 * c.y * c.y;
        float lead = 9.0;
        float id = 0.0;
        float s = 1.0;
        for (int j = 0; j < 3; j++) {
            vec2 g = fract(c) - 0.5;
            vec2 n = floor(c);
            float o = hollowHash(n.x * 17.0 + n.y * 31.0 + float(j) * 7.0 + up * 3.0);
            lead = min(lead, (0.5 - max(abs(g.x), abs(g.y))) / s);
            id += o / s;
            if (o < 0.35) break;
            c = c * 2.0 + 0.37;
            s *= 2.0;
        }
        float glass = smoothstep(0.012, 0.04, min(lead, e));
        float n = gNotes[int(mod(floor(id * 7.0), 12.0))];
        vec3 col = hollowCol(gHollowTone + 0.25 + id * 0.45 + 0.3 * x) * (0.35 + 1.1 * n * n + 0.4 * gHat * step(0.7, fract(id * 9.0)));
        col = mix(vec3(0.05, 0.02, 0.06), col, glass);
        sum = mix(sum, vec4(col, mix(1.0, 0.72, glass)), 1.0 - sum.a);
    }
    return sum;
}

/** Behind everything: the comb's far wall, a flat fractal of hexagons with light standing in its cells. */
vec3 hiveBeyond(vec3 rd) {
    vec2 p = rd.xy / max(rd.z, 0.2) * 1.15;
    float r = length(p);
    // Mirrored past its own rim, so the wall has no end.
    p = 1.0 - abs(mod(p + 1.0, 4.0) - 2.0);
    vec3 col = mix(hollowCol(gHollowTone + 0.12) * 0.5, hollowCol(gHollowTone + 0.62) * 0.26, smoothstep(0.0, 1.6, r));
    mat2 turn = hollowRot(0.12 + 0.9 * gFoldA.y);
    float s = 1.0;
    for (int i = 0; i < 5; i++) {
        p = hiveHexFold(p);
        // Rings of light run in along the hexagons on the beat.
        float l = abs(p.x - 0.62);
        float ring = exp(-22.0 * l) + 0.35 * exp(-5.0 * l);
        col += hollowCol(gHollowTone + 0.3 + 0.17 * float(i) + 0.2 * r) * ring * (0.10 + 0.16 * smoothstep(0.75, 1.0, cos(HOLLOW_TAU * (0.25 * gBeats + 0.2 * float(i)))) * gDrive);
        p = turn * (p - vec2(0.62, 0.358)) * 2.0;
        s *= 2.0;
    }
    return col;
}

/** Honey hangs down in front of everything, out of the top of the frame, and thins to a drop. x light, y cover, z depth. */
vec3 hiveHoney(vec2 uv) {
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        float h = hollowHash(float(i) * 3.7 + 1.0);
        float side = mod(float(i), 2.0) * 2.0 - 1.0;
        float x = side * uSceneView.x * (0.70 + 0.09 * float(i));
        float len = 0.20 + 0.45 * h + 0.45 * clamp(gMelt - 0.12, -0.12, 1.2) + 0.10 * sin(HOLLOW_TAU * hollowPhase(260.0 + 60.0 * float(i))) + 0.05 * gKickBounce * gPulse;
        float up = uv.y - (1.0 - len);
        float dx = uv.x - x - 0.015 * sin(uv.y * 5.0 + h * 9.0);
        // A bead on a thread, the thread flaring where it leaves the comb.
        vec2 bead = vec2(dx, up > 0.0 ? up * mix(1.0, 0.35, smoothstep(0.0, 0.1, up)) : up);
        float w = 0.006 + 0.05 * exp(-9.0 * max(1.0 - uv.y, 0.0)) + 0.012 * exp(-7.0 * max(up, 0.0));
        float thread = up > 0.0 ? 1.0 - abs(dx) / w : -1.0;
        float ball = 1.0 - length(bead) / (0.026 + 0.012 * h);
        float in2 = max(thread, ball);
        if (in2 <= 0.0) continue;
        float z = sqrt(in2 * (2.0 - in2));
        vec2 l = (ball > thread ? bead / 0.035 : vec2(dx / w, 0.0)) - vec2(-0.4, 0.4 * step(thread, ball));
        sum = vec3(0.2 + 0.9 * (1.0 - z) + 1.6 * exp(-14.0 * dot(l, l)), smoothstep(0.0, 0.3, z), z);
    }
    return sum;
}

void main() {
    vec2 uv = view();
    hollowSetup();
    hiveSetup();
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    ro = hollowEye(ro);
    // She is always before you: the eye only leans round her.
    float a = HOLLOW_TAU * uCamTravel / 64.0;
    // Round to one side and the other, over her and under, from the whole throne in to her face and out again.
    float yaw = 0.74 * sin(4.0 * a) + 0.2 * (hollowPhrase(11.0) - 0.5);
    float pitch = 0.27 * cos(4.0 * a) - 0.03;
    float roll = 0.13 * sin(3.0 * a + 1.2) + 0.05 * gClimb * cos(0.4 * gClimb);
    float near = 1.0 - exp(-0.30 * gClimb);
    float back = (6.9 - 0.9 * cos(3.0 * a + 1.0)) * mix(1.0, 0.92, smoothstep(1.0, 0.5, uSceneView.x)) * (1.0 - 0.42 * near) + 0.5 * gDrop - 0.25 * gKick * gPulse;
    rd.xy = hollowRot(roll) * rd.xy;
    ro = vec3(ro.xy * 0.4, -back);
    ro.yz = hollowRot(pitch) * ro.yz;
    rd.yz = hollowRot(pitch) * rd.yz;
    ro.xz = hollowRot(yaw) * ro.xz;
    rd.xz = hollowRot(yaw) * rd.xz;
    ro.y -= mix(0.45, -0.10, near);
    gEye = ro;

    float n = HOLLOW_STEPS;
    float t = max(back - 4.2 - 1.2 * gOpen, 0.6) + 0.05 * hollowDither();
    bool hit = false;
    float far = 14.0;
    for (int i = 0; i < HOLLOW_MAX_STEPS; i++) {
        if (float(i) >= n || t > far) break;
        gLod = t / (uResolution.y * 0.5 * uCamFocal);
        float d = hiveField(ro + rd * t);
        // Finer than half a pixel is work nobody sees.
        if (d < max(0.0011 * t, 0.5 * gLod)) {
            hit = true;
            break;
        }
        t += d * 0.86;
    }
    vec3 beyond = hiveBeyond(rd);
    vec3 col = beyond;
    vec3 heart = vec3(0.0, -2.12, -1.46);
    vec3 halo = hiveInk(vec3(1.0, 0.62, 0.16), 0.15);
    if (hit) {
        vec3 p = ro + rd * t;
        float mat = gMat;
        float level = gLevel;
        vec3 at = gAt;
        vec4 trap = gTrap;
        // The normal's four reads and the occlusion's one, in a loop the compiler cannot unroll.
        vec2 e = vec2(1.0, -1.0) * 0.0012 * t;
        vec3 g = vec3(0.0);
        vec3 nor = -rd;
        float occ = 1.0;
        for (int i = min(int(uLife), 0); i < 5; i++) {
            if (i == 4 && dot(g, g) > 1.0e-18) nor = normalize(g);
            vec3 k = i == 0 ? e.xyy : i == 1 ? e.yyx : i == 2 ? e.yxy : i == 3 ? e.xxx : nor * 0.16;
            float d = hiveField(p + k);
            if (i < 4) g += k * d;
            else occ = 0.25 + 0.75 * clamp(d / 0.16, 0.0, 1.0);
        }
        float mask = gMask + level;
        float px = t / (uResolution.y * 0.5 * uCamFocal);
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float deep = clamp(1.0 + 2.0 * neonKnob(1), 0.0, 2.0);
        vec3 inlay = hiveInlay(mat < 0.5 ? p * 0.8 : at * (1.0 + 0.5 * neonKnob(1)));
        float line = 1.0 - smoothstep(0.006 * deep, 0.006 * deep + 0.004 + px, inlay.x);
        float hair = (1.0 - smoothstep(0.002 * deep, 0.002 * deep + 0.002 + px, inlay.z)) * smoothstep(0.014, 0.005, px);
        float gild = clamp(max(line, 0.7 * hair) * min(deep, 1.0), 0.0, 1.0);
        float lacquer = clamp(0.25 + 1.2 * neonKnob(3), 0.0, 0.85);
        vec3 gold = vec3(1.0, 0.70, 0.26);
        vec3 base;
        vec3 glow = vec3(0.0);
        float metal = lacquer;
        if (mat < 0.5) {
            // The throne: coloured by its orbit, gilded on its ridges, its sectors lit by the notes.
            float hue = gHollowTone + 0.21 * trap.x + 0.10 * length(p.xy) - 0.125 * gBeats * gDrive;
            base = mix(hollowCol(hue), hollowCol(hue + 0.4), smoothstep(0.1, 0.9, trap.z));
            base = mix(base, gold, gild * 0.8);
            metal = 0.35 + 0.5 * step(trap.x, 0.5);
            float sector = mod(floor(atan(p.y - 0.25, p.x) * 12.0 / HOLLOW_TAU + 0.5) + 12.0, 12.0);
            float note = gNotes[int(sector)];
            glow = hollowCol(hue + 0.5) * smoothstep(0.05, 0.0, trap.w) * (0.10 + 1.4 * note * note);
            float ring = gKick > 0.0 ? max(1.0 - 1.6 * abs(length(p.xy - vec2(0.0, 0.25)) - mix(5.5, 0.8, gKick)), 0.0) : 0.0;
            glow += gold * ring * ring * 0.9 * gPulse;
        } else if (mat < 1.5 || (mat > 3.5 && mat < 4.5)) {
            // Enamel, a different ground for every mask, veined with gold.
            float hue = gHollowTone + 0.27 * mask + 0.16 * inlay.y + (mat > 3.5 ? 0.45 : 0.0);
            base = hollowCol(hue) * (0.35 + 0.5 * inlay.y);
            base = mix(base, hollowCol(hue + 0.5) * 0.9, smoothstep(0.5, 1.2, inlay.y) * 0.6);
            base = mix(base, gold, gild);
            metal = max(lacquer, gild);
            glow = hollowCol(hue + 0.3) * hair * (0.15 + 1.5 * gHat * gPulse);
        } else if (mat < 2.5) {
            // Facets: hexagons on the dome, a dark pupil that follows you as an insect's does.
            vec2 f = vec2(at.x - 0.8, at.y - 0.36) * 17.0;
            vec2 s = vec2(1.0, 1.7320508);
            vec2 h1 = mod(f, s) - 0.5 * s;
            vec2 h2 = mod(f + 0.5 * s, s) - 0.5 * s;
            vec2 hc = dot(h1, h1) < dot(h2, h2) ? h1 : h2;
            vec2 id = f - hc;
            hc = abs(hc);
            float cell = smoothstep(0.40, 0.47, max(hc.x, dot(hc, vec2(0.5, 0.8660254))));
            float ho = hollowHash(id.x * 3.0 + id.y * 11.0);
            float note = gNotes[int(floor(ho * 11.99))];
            float bands = 0.5 + 0.5 * sin(ndv * 26.0 - HOLLOW_TAU * gBeats * 0.25);
            base = mix(hollowCol(gHollowTone + 0.55 + 0.27 * mask + 0.5 * ndv), hollowCol(gHollowTone + 0.1 + ndv), bands) * 0.8;
            base *= 1.0 - 0.7 * cell * smoothstep(0.010, 0.004, px);
            base *= 1.0 - 0.9 * smoothstep(0.955, 0.985, ndv);
            glow = hollowCol(gHollowTone + 0.55 + ho * 0.5) * (1.0 - cell) * note * note * 0.8;
            metal = 0.6;
        } else if (mat < 3.5) {
            base = gold;
            metal = 1.0;
        } else {
            base = halo;
            glow = halo * (1.2 + 1.5 * gThump * gPulse);
        }
        float rim = pow(1.0 - ndv, 3.0);
        vec3 key = normalize(vec3(-0.55, 0.75, -0.65));
        float dif = clamp(dot(nor, key), 0.0, 1.0);
        vec3 toHeart = heart - p;
        float hl = dot(toHeart, toHeart);
        float warm = clamp(dot(nor, toHeart) / sqrt(hl), 0.0, 1.0) / (0.4 + 0.5 * hl);
        vec3 ref = reflect(rd, nor);
        // A studio for the metal: a bright band above, a coloured one below.
        float band = smoothstep(0.1, 0.5, ref.y) * smoothstep(1.0, 0.6, ref.y);
        vec3 env = vec3(1.0, 0.93, 0.85) * band * 1.3 + hollowCol(gHollowTone + 0.6 + 0.3 * ref.x) * (0.25 + 0.5 * smoothstep(0.0, -0.8, ref.y));
        vec3 film = 0.5 + 0.5 * cos(HOLLOW_TAU * (vec3(0.0, 0.33, 0.67) + 1.2 * ndv + 0.3 * inlay.y));
        col = base * (0.16 + 0.85 * dif + 1.8 * warm * halo) * occ * (1.0 - 0.6 * metal);
        col += base * env * metal * occ;
        col += mix(vec3(1.0), film, 0.7) * rim * 0.55 * occ;
        col += pow(clamp(dot(ref, key), 0.0, 1.0), 50.0) * 0.9 * occ;
        col += glow * gHollowGlow;
        // The light behind the mask spills out as it parts.
        if (gOpen > 0.0) col += halo * exp(-2.2 * length(p - vec3(0.0, 0.1, 0.2))) * gOpen * (1.0 - gOpen) * 5.0;
        col = mix(col, beyond, 1.0 - exp(-0.0035 * max(t - 5.0, 0.0) * t));
    }
    vec4 wing = hiveWings(ro, rd, hit ? t : far);
    col = mix(col, wing.rgb, wing.a * 0.85);
    // The lamp in her hands.
    float hd = length(cross(heart - ro, rd));
    col += halo * (0.02 + 0.03 * gThump * gPulse) / (0.06 + hd * hd);
    vec3 honey = hiveHoney(uv);
    if (honey.y > 0.0) col = mix(col, hiveInk(vec3(1.0, 0.45, 0.05), 0.12) * honey.x + col * vec3(0.9, 0.42, 0.08) * honey.z, honey.y);
    // The grade doubles the finished picture at full Intensity: step back first, so the colours burn and do not bleach.
    fragColor = hollowFinish(col, 0.8 / (1.0 + 1.4 * max(uIntensity - 1.0, 0.0)));
}
