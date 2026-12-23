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

// Hollow Hive: cells inside cells.
// FRACTAL: a polytope whose faces are hexaflakes (a hexagon ringed by smaller hexagons, ringed by smaller ones), nested in itself.
// One great comb hangs in the dark: a solid with fractal hexagons for faces, bars of enamel and gold with panes of
// stained glass between them. Each face has an iris; through it you see a second comb turning the other way, and in that a
// core of liquid honey glass that wells up through both. The solid itself is not fixed: its faces slide
// from the eight of a truncated octahedron to the twelve of a rhombic dodecahedron to the six of a cube.
// Twelve cells, the notes, circle it in a belt.
//
// Music: each phrase draws the solid toward another polytope; mids turn every ring of the comb about its corner (the
// fractal's own fold angle); kick - the irises snap wide and a wave of gold runs in across the faces; snare - the faces
// clap open like petals; hats - the filigree glints; the twelve notes swell and light the twelve cells of the belt
// and the panes; build - one thing a bar: the comb draws tight and turns, its faces lift like petals, the honey runs, the
// irises open and the inner comb swells, the solid turns over into the next one; drop - the outer comb bursts to a wide
// shell of petals and the inner one stands free in it.
// HOW. Symmetry folds: |p| and a sort bring every face to one, the hexagon fold every ring to one side, so both
// solids cost two short loops. The engraving is a second small fractal read once a hit; the far wall is a flat one.
// The knobs: PULSE "Cell pulse" how hard the music moves irises, petals and rings; TEXTURE "Filigree" from bare enamel
// to deep gold engraving; FLOW "Honey melt" from crisp bars to a comb drowned in honey; TONE "Enamel" the hues, and soft
// lacquer to polished metal; BUILD "Petals" from a sealed solid to one flung wide open; SPACE "Comb fold" folds the
// fractal tight or spreads it past the frame.
// Morph turns the solid into the next polytope; Warp folds the rings; Turbulence shivers them.

float gNotes[12];
float gPulse;
float gClimb;    // bars of build, 0 outside one (hiveClimb)
float gMelt;
float gIris;
/** The outer solid's radius and the inner one's, a share of it. */
float gOuter;
float gInner;
/** Each solid's face: the way it looks and the two axes in it, and how wide the face is for its distance. */
vec3 gN[2];
vec3 gU[2];
vec3 gV[2];
float gWide[2];
mat3 gTurn[2];
mat3 gBelt;
vec3 gBeltEye;
vec2 gTip;       // cosine and sine of the petals' lift
vec2 gFoldA;     // cos, sin of the comb's two turns
vec2 gFoldB;
/** Half a pixel at the read, world units: finer rings of the comb are not drawn. */
float gLod;
/** What the last read hit: 0 a bar, 1 a pane, 2 honey, 3 a cell of the belt. */
float gMat;
/** 0 the outer comb, 1 the inner; the cell's number on the belt. */
float gLevel;
/** The point in the face's own frame, and the comb's orbit trap. */
vec3 gAt;
vec4 gTrap;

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

mat3 hiveTurn(float a, float b) {
    float ca = cos(a);
    float sa = sin(a);
    float cb = cos(b);
    float sb = sin(b);
    return mat3(ca, 0.0, -sa, 0.0, 1.0, 0.0, sa, 0.0, ca) * mat3(1.0, 0.0, 0.0, 0.0, cb, sb, 0.0, -sb, cb);
}

/** The solid's face for m: 0 the eight hexagons of a truncated octahedron, 1 a rhombic dodecahedron's twelve, 2 a cube's six. */
void hiveFace(int i, float m) {
    m = 1.0 - abs(mod(m + 1.0, 4.0) - 2.0);
    m = m + 1.0;
    vec3 n = normalize(vec3(1.0, clamp(2.0 - m, 0.0, 1.0), clamp(1.0 - m, 0.0, 1.0)));
    gN[i] = n;
    gV[i] = normalize(vec3(-n.y, n.x, 0.0));
    gU[i] = cross(gV[i], n);
    gWide[i] = m < 1.0 ? mix(0.69, 0.66, m) : mix(0.66, 0.84, m - 1.0);
}

void hiveSetup() {
    gPulse = 1.0 + 2.0 * neonKnob(0);
    for (int i = 0; i < 12; i++) gNotes[i] = sndChroma(float(i)) * gDrive * min(gPulse, 1.4);
    gClimb = hiveClimb();
    vec4 stage = clamp(gClimb - vec4(0.0, 1.0, 2.0, 3.0), 0.0, 1.0);
    float last = clamp(gClimb - 4.0, 0.0, 1.0);
    gHollowTone += 0.09 * gClimb;
    float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    // The drop: thrown open at once, and drawn together again over eight bars.
    float burst = abs(SND_SECTION_STATE - 3.0) < 0.5 ? smoothstep(0.0, 0.35, bars) * (1.0 - smoothstep(5.0, 10.0, bars)) : 0.0;
    float br = sin(HOLLOW_TAU * hollowPhase(330.0));
    float petal = neonKnob(4);
    float a = 0.05 * br + 0.35 * clamp(uWarp, 0.0, 1.0) + 0.40 * neonKnob(5) + (0.10 * sndShaped(SND_MIDDLE) * gDrive + 0.04 * gKickBounce) * gPulse + 0.05 * gClimb;
    float b = 0.05 * sin(HOLLOW_TAU * hollowPhase(210.0) + 1.0) + 0.06 * stage.y - 0.16 * last + 0.22 * burst + 0.3 * neonKnob(5);
    gFoldA = vec2(cos(a), sin(a));
    gFoldB = vec2(cos(b), sin(b));
    gMelt = clamp(0.14 + 0.26 * stage.z + 1.5 * neonKnob(2), 0.0, 1.0);
    gIris = clamp(0.46 + 0.10 * br + (0.28 * gKick + 0.10 * gThump) * gPulse + 0.35 * stage.w + 0.25 * burst + 0.7 * petal, 0.04, 0.93);
    float lift = 0.10 + 0.10 * sin(HOLLOW_TAU * uCamTravel / 16.0) + 0.34 * gSnareBounce * gPulse + 0.55 * stage.y - 0.25 * last + 0.45 * burst + 1.3 * max(petal, 0.0);
    lift *= 1.0 + 2.0 * min(petal, 0.0);
    gTip = vec2(cos(lift), sin(lift));
    gOuter = 1.80 * (1.0 + 0.35 * neonKnob(5)) * (1.0 - 0.16 * stage.x + 0.10 * stage.y + 0.06 * last + 0.42 * burst + 0.30 * max(petal, 0.0)) + 0.05 * gThump * gPulse;
    gInner = 0.50 + 0.16 * stage.w + 0.10 * last + 0.06 * burst;
    float shape = 2.0 * hollowPhrase(19.0) + gHollowForm + 0.9 * last + 0.9 * burst;
    hiveFace(0, shape);
    hiveFace(1, shape + 1.0);
    float turn = HOLLOW_TAU * uCamTravel / 32.0;
    gTurn[0] = hiveTurn(turn + 0.45 * gClimb, 0.5 + 0.35 * sin(turn));
    gTurn[1] = hiveTurn(-2.0 * turn - 0.6 * gClimb, 0.9 + 0.5 * sin(turn + 1.0));
    gBelt = hiveTurn(-turn, 0.45 + 0.25 * sin(turn * 2.0));
}

vec2 hiveHexFold(vec2 p) {
    p = abs(p);
    p -= 2.0 * min(dot(p, vec2(0.8660254, -0.5)), 0.0) * vec2(0.8660254, -0.5);
    return p - 2.0 * min(dot(p, vec2(0.5, -0.8660254)), 0.0) * vec2(0.5, -0.8660254);
}

/** A face of the comb, p in its frame (z out of the face), one hexagon and all the smaller ones at its corners. Distance; the pane's share in `pane`. */
float hiveComb(vec3 p, float size, int deep, out float pane) {
    float s = 1.0 / size;
    p *= s;
    vec4 trap = vec4(9.0);
    float d = 9.0;
    pane = 9.0;
    float w = 0.062;
    for (int i = 0; i < deep; i++) {
        // Each ring is gone before it is thinner than a pixel.
        float fine = clamp(w / s / gLod - 0.7, 0.0, 1.0);
        if (fine <= 0.0) break;
        p.xy = hiveHexFold(p.xy);
        vec2 q = vec2(p.x - 1.0, p.z);
        // A moulded bar, a bead at the middle of each side, a rib in to the iris.
        float bar = max(abs(q.x) * 0.8660254 + abs(q.y) * 0.5, abs(q.y)) - w;
        float bead = length(vec3(q.x, p.y, q.y)) - (i < 1 ? 1.6 : i < 2 ? 1.2 : 0.9) * w;
        float inner = max(gIris, 0.3);
        float rib = length(vec3(p.y, max(abs(p.x - 0.5 * (1.0 + inner)) - 0.5 * (1.0 - inner), 0.0), p.z)) - 0.45 * w;
        float c = (min(min(bar, bead), rib) + w * (1.0 - fine)) / s;
        if (c < d) {
            d = c;
            trap.x = float(i);
        }
        if (i < 2) {
            // Glass from the frame in to the iris.
            float g = max(max(gIris - p.x, p.x - 1.0), abs(p.z + 0.10 * (1.0 - p.x)) - 0.018) / s;
            if (g < pane) {
                pane = g;
                trap.y = float(i);
            }
        }
        trap.z = min(trap.z, length(p));
        trap.w = min(trap.w, bead / s);
        p -= vec3(1.0, 0.5773503, 0.0);
        p.xz = vec2(gFoldA.x * p.x - gFoldA.y * p.z, gFoldA.y * p.x + gFoldA.x * p.z);
        p.yz = vec2(gFoldB.x * p.y - gFoldB.y * p.z, gFoldB.y * p.y + gFoldB.x * p.z);
        p *= 2.05;
        s *= 2.05;
    }
    gTrap = trap;
    return d;
}

/** One whole solid of radius r, all its faces brought to one by the folds. */
float hiveSolid(vec3 p, int i, float r, out float pane) {
    p = abs(p);
    if (p.y > p.x) p.xy = p.yx;
    if (p.z > p.y) p.yz = p.zy;
    if (p.y > p.x) p.xy = p.yx;
    vec3 l = vec3(dot(p, gU[i]), dot(p, gV[i]), dot(p, gN[i]) - r);
    // The petal swings up about its side.
    float hinge = r * gWide[i];
    float lift = i == 0 ? 1.0 : 0.0;
    vec2 tip = mix(vec2(1.0, 0.0), gTip, lift);
    l.x = hinge - abs(l.x);
    l.xz = vec2(tip.x * l.x - tip.y * l.z, tip.y * l.x + tip.x * l.z);
    l.z -= 2.0 * hinge * tip.y * 0.25;
    l.x = hinge - l.x;
    gAt = l;
    return hiveComb(l, r * gWide[i], i == 0 ? 4 : 3, pane);
}

float hollowMap(vec3 p) {
    if (gHollowChaos > 0.0) p += gHollowChaos * 0.06 * sin(p.yzx * 5.0 + uTime * HOLLOW_RATE(1500) + vec3(0.0, 2.1, 4.2));
    // Honey runs down over everything it reaches, and draws it out.
    float run = 0.5 + 0.5 * sin(p.x * 5.0 + 1.3 * sin(p.z * 3.1 + uTime * HOLLOW_RATE(300)));
    p.y += gMelt * gMelt * 0.55 * run * run;
    float r = length(p);
    gMat = 0.0;
    gLevel = 0.0;
    // The belt of twelve: far from it only its ring is read.
    vec3 q = gBelt * p;
    float ringR = gOuter * 1.95;
    float ra = length(q.xz);
    float d = length(vec2(ra - ringR, q.y)) - 0.42;
    float mat = 3.0;
    float level = 0.0;
    vec3 at = q;
    if (d < 0.25) {
        float n = atan(q.z, q.x) * 12.0 / HOLLOW_TAU;
        float id = floor(n + 0.5);
        vec2 cs = vec2(cos(id * HOLLOW_TAU / 12.0), sin(id * HOLLOW_TAU / 12.0));
        q.xz = vec2(cs.x * q.x + cs.y * q.z, -cs.y * q.x + cs.x * q.z);
        level = mod(id + 12.0, 12.0);
        float note = gNotes[int(level)];
        q.x -= ringR;
        q.y -= 0.22 * note;
        vec2 h = hiveHexFold(q.zy);
        // Those that swing by close to the eye draw themselves small.
        float size = (0.11 + 0.14 * note) * smoothstep(1.0, 4.2, length(gBeltEye - vec3(cs.x * ringR, 0.0, cs.y * ringR))) + 0.01;
        float cell = max(h.x - size, abs(q.x) - 0.03 - 0.05 * note);
        cell = max(cell, 0.55 * size - h.x);
        d = (min(cell, length(q) - 0.22 * size) - 0.012) * 0.9;
        at = q;
    }
    // Outside the ball it fills, the comb is that ball.
    float out2 = r - gOuter * 1.38;
    if (out2 > 0.3) {
        if (out2 < d) d = out2;
        gMat = mat;
        gLevel = level;
        gAt = at;
        return d;
    }
    float k = 0.012 + 0.22 * gMelt;
    float pane;
    float c = hiveSolid(gTurn[0] * p, 0, gOuter, pane);
    vec4 trap = gTrap;
    vec3 where = gAt;
    if (c < d) {
        mat = 0.0;
        level = 0.0;
        at = where;
    }
    c -= 0.045 * gMelt * gMelt;
    d = min(d, c);
    if (pane < d) {
        mat = 1.0;
        level = 0.0;
        at = where;
        d = pane;
    }
    float ri = gOuter * gInner;
    float in2 = r - ri * 1.36;
    if (in2 < d) {
        if (in2 > 0.25) {
            d = in2;
        } else {
            c = hiveSolid(gTurn[1] * p, 1, ri, pane);
            c = min(c, pane);
            if (c < d) {
                mat = pane <= c ? 1.0 : 0.0;
                level = 1.0;
                at = gAt;
                trap = gTrap;
            }
            d = min(d, c);
        }
    }
    // The honey: a lump that never settles, wells up through the inner comb and at last the outer, and joins what it touches.
    float wob = sin(3.1 * p.x + gBeats * 0.7853982) * sin(2.7 * p.y - gBeats * 0.3926991) * sin(3.3 * p.z + 1.0);
    float drop = (r - mix(ri * 0.46, gOuter * 0.84, gMelt * gMelt) - 0.10 * gThump * gPulse * ri - 0.18 * wob * (0.35 + gMelt)) * 0.8;
    if (drop < d) mat = 2.0;
    d = hollowSmin(d, drop, k + 0.06);
    gTrap = trap;
    gMat = mat;
    gLevel = level;
    gAt = at;
    return d * (0.86 - 0.25 * gMelt * gMelt);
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

/** Behind everything: the comb's far wall, a flat fractal of hexagons with light standing in its cells. */
vec3 hiveBeyond(vec3 rd) {
    vec2 p = rd.xy / max(rd.z, 0.2) * 1.15;
    float r = length(p);
    // Mirrored past its own rim, so the wall has no end.
    // It swims: warped by itself, and drawn in round the comb.
    p += 0.16 * sin(p.yx * 2.3 + vec2(gBeats * 0.3926991, 1.0)) + 0.10 * sin(p.yx * 5.1 + 1.7);
    p *= hollowRot(0.35 * exp(-r * r) * sin(HOLLOW_TAU * uCamTravel / 32.0));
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
    // Round it, over it and under, from the whole comb in to one face of it and out again.
    float a = HOLLOW_TAU * uCamTravel / 64.0;
    float yaw = 0.74 * sin(4.0 * a) + 0.2 * (hollowPhrase(11.0) - 0.5);
    float pitch = 0.34 * cos(4.0 * a);
    float roll = 0.25 * sin(3.0 * a + 1.2) + 0.08 * gClimb;
    float near = 1.0 - exp(-0.30 * gClimb);
    float back = (6.2 - 0.9 * cos(3.0 * a + 1.0)) * mix(1.0, 1.10, smoothstep(1.0, 0.5, uSceneView.x)) * (1.0 - 0.36 * near) + 0.4 * gDrop - 0.3 * gKick * gPulse;
    rd.xy = hollowRot(roll) * rd.xy;
    ro = vec3(ro.xy * 0.4, -back);
    ro.yz = hollowRot(pitch) * ro.yz;
    rd.yz = hollowRot(pitch) * rd.yz;
    ro.xz = hollowRot(yaw) * ro.xz;
    rd.xz = hollowRot(yaw) * rd.xz;
    gEye = ro;
    gBeltEye = gBelt * ro;

    float n = HOLLOW_STEPS;
    float t = max(back - gOuter * 2.4, 0.4) + 0.05 * hollowDither();
    bool hit = false;
    float far = back + gOuter * 2.4;
    for (int i = 0; i < HOLLOW_MAX_STEPS; i++) {
        if (float(i) >= n || t > far) break;
        gLod = t / (uResolution.y * 0.5 * uCamFocal);
        float d = hiveField(ro + rd * t);
        // Finer than half a pixel is work nobody sees.
        if (d < max(0.0011 * t, 0.5 * gLod)) {
            hit = true;
            break;
        }
        t += d;
    }
    vec3 beyond = hiveBeyond(rd);
    vec3 col = beyond;
    vec3 halo = mix(vec3(1.0, 0.62, 0.16), hollowCol(gHollowTone + 0.15), 0.4);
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
        float px = t / (uResolution.y * 0.5 * uCamFocal);
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rad = length(p);
        float deep = clamp(1.0 + 2.0 * neonKnob(1), 0.0, 2.0);
        vec3 inlay = hiveInlay(mat > 2.5 ? at * 2.0 : at * (1.0 + level) * (1.0 + 0.5 * neonKnob(1)));
        float line = 1.0 - smoothstep(0.011 * deep * deep, 0.011 * deep * deep + 0.004 + px, inlay.x);
        float hair = (1.0 - smoothstep(0.004 * deep, 0.004 * deep + 0.002 + px, inlay.z)) * smoothstep(0.014, 0.005, px);
        float gild = clamp(max(line, 0.7 * hair) * min(deep, 1.0), 0.0, 1.0);
        float lacquer = clamp(0.25 + 1.2 * neonKnob(3), 0.0, 0.85);
        vec3 gold = vec3(1.0, 0.70, 0.26);
        vec3 base;
        vec3 glow = vec3(0.0);
        float metal = lacquer;
        // The hue runs over the solids and on into the wall behind them.
        float hue = gHollowTone + 0.16 * rad + 0.40 * level * step(mat, 2.5) - 0.125 * gBeats;
        float wave = length(at.xy) / max(gOuter, 0.1) - mix(1.5, 0.0, gKick);
        vec3 ref = reflect(rd, nor);
        if (mat < 0.5) {
            // Enamel bars, a colour for every ring, gold where they are engraved.
            base = mix(hollowCol(hue + 0.08 * trap.x), hollowCol(hue + 0.08 * trap.x + 0.22), smoothstep(0.1, 0.9, trap.z)) * (0.55 + 0.45 * exp(-0.5 * trap.x));
            base = mix(base, gold, gild * 0.85);
            metal = max(lacquer, 0.35 + 0.5 * step(trap.x, 0.5));
            glow = hollowCol(hue + 0.5) * smoothstep(0.05, 0.0, trap.w) * (0.15 + 1.4 * gHat * gPulse);
            glow += gold * exp(-60.0 * wave * wave) * gKick * gPulse * 0.55;
        } else if (mat < 1.5) {
            // Stained glass: every facet of the engraving another colour, leaded, lit from inside by the honey and the notes.
            float cell = floor(inlay.y * 7.0);
            float note = gNotes[int(mod(cell * 5.0 + 3.0 * trap.y, 12.0))];
            vec3 tint = hollowCol(hue + 0.45 + 0.07 * cell + 0.15 * trap.y);
            base = tint * tint;
            glow = tint * (0.16 + 0.75 * exp(-1.6 * rad) + 0.9 * note * note) * (0.35 + 0.65 * ndv);
            glow += tint * exp(-60.0 * wave * wave) * gKick * gPulse * 0.6;
            float lead = max(line, 0.6 * hair) * min(deep, 1.0);
            // More engraving, finer panes.
            tint = mix(tint, hollowCol(hue + 0.2 * trap.y + 0.45 * fract(inlay.y * 3.0)), 0.5 * max(deep - 1.0, 0.0));
            base *= 1.0 - 0.9 * lead;
            glow = glow * (1.0 - lead) + gold * lead * 0.10;
            metal = 0.45;
            base = mix(base, halo, 0.5 * gMelt * gMelt);
        } else if (mat < 2.5) {
            // Honey: what is behind it, bent and stained.
            vec3 in3 = refract(rd, nor, 0.75);
            base = halo;
            glow = halo * (hiveBeyond(in3) * 1.6 + 0.30 * ndv * ndv + 0.5 * gThump * gPulse);
            metal = 0.25;
        } else {
            float note = gNotes[int(level)];
            base = mix(hollowCol(gHollowTone + level / 12.0), gold, gild);
            glow = hollowCol(gHollowTone + level / 12.0) * note * note * 0.9;
            metal = 0.5;
        }
        float rim = pow(1.0 - ndv, 3.0);
        vec3 key = normalize(vec3(-0.55, 0.75, -0.65));
        float dif = clamp(dot(nor, key), 0.0, 1.0);
        float warm = clamp(dot(nor, -p) / max(rad, 0.01), 0.0, 1.0) / (0.35 + 0.7 * rad * rad);
        // A studio for the metal: a bright band above, a coloured one below.
        float band = smoothstep(0.1, 0.5, ref.y) * smoothstep(1.0, 0.6, ref.y);
        vec3 env = vec3(1.0, 0.93, 0.85) * band * 1.2 + hollowCol(gHollowTone + 0.6 + 0.3 * ref.x) * (0.25 + 0.5 * smoothstep(0.0, -0.8, ref.y));
        vec3 film = 0.5 + 0.5 * cos(HOLLOW_TAU * (vec3(0.0, 0.33, 0.67) + 1.2 * ndv + 0.3 * inlay.y));
        col = base * (0.14 + 0.80 * dif + 1.8 * warm * halo) * occ * (1.0 - 0.6 * metal);
        col += base * env * metal * occ;
        col += mix(hollowCol(hue + 0.3), film, 0.6) * rim * 0.55 * occ;
        col += pow(clamp(dot(ref, key), 0.0, 1.0), 50.0) * 0.8 * occ;
        col += glow * gHollowGlow;
        col = mix(col, beyond, 1.0 - exp(-0.0035 * max(t - 5.0, 0.0) * t));
    }
    // The heart shines out through every opening.
    float hd = length(cross(ro, rd));
    col += halo * (0.014 + 0.03 * gThump * gPulse) / (0.05 + hd * hd) * (hit ? 0.5 : 1.0);
    vec3 honey = hiveHoney(uv);
    if (honey.y > 0.0) col = mix(col, mix(vec3(1.0, 0.45, 0.05), hollowCol(gHollowTone + 0.12), 0.4) * honey.x + col * vec3(0.9, 0.42, 0.08) * honey.z, honey.y);
    // The grade doubles the finished picture at full Intensity: step back first, so the colours burn and do not bleach.
    fragColor = hollowFinish(col, 0.8 / (1.0 + 1.4 * max(uIntensity - 1.0, 0.0)));
}
