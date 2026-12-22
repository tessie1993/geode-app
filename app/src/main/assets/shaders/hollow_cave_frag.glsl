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

// Hollow Cave: the cave that keeps remembering it was a palace.
//
// Shape: arches within arches, swept into a groin vault; and a crystal folded into its own corners for a lamp.
//
// You walk down one great hall under the ground: columns either side, an aisle behind them, a vault above, windows
// in the far walls and a gate of light at the end, with a crystal hanging in the way, a solid folded
// three times into its own corners, which goes from octahedron to cube and back as the bars pass. The rest is one curve. The
// curve is the arch; swept along the hall it is the nave and the aisles, swept across it the arcades and the
// groins of the vault, and in every window two arches stand in the arch, two in each of those, two in each of
// those. Bend the curve and the whole palace is another: a gothic nave, a horseshoe-arched mosque, a catenary cave
// on twisted trunks, an ogee pavilion with cusped arches, a low hall of lotus columns. The change comes down the
// hall toward you from the far end, so what you walk toward is always already the next one. One liquid of colour
// (tide) marbles the stone, fills the glass and lights the gate.
//
// Music: each bar is a stride, each two bars the next building begins to arrive. The kick runs down the hall as a ring
// that swells every arch it passes and all the colour with it; the snare flashes the ribs of the vault; the twelve
// notes light the windows, low by the eye and high far off; the hats glint in the inlay; the lows breathe the vault.
// The build-up climbs a bar at a time: the vault sinks, the columns crowd in, the hall winds up like a screw and
// the windows go out one behind another until there is only the crystal. The drop does one thing: the whole hall
// springs back and up to twice its size, in new colours, with every window blazing.
// Morph bends the arch on toward the next building, Warp stirs the marble, Turbulence makes the stone run.
// The knobs: 0 PULSE "Footfall" how hard the music strikes the hall; 1 TEXTURE "Tracery" bare openings to arches in
// arches in arches; 2 FLOW "Unwind" the hall wound like a screw, left or right; 3 TONE "Stone" plain, marbled,
// gilded; 4 BUILD "Architect" which building it is; 5 SPACE "Vault" a crypt to a cathedral.
// Cost: at most 90 map reads of one arch taken three ways, 4 more on a hit and 8 for its shadows.

/** One building: its arch (round, pointed, ogee, hanging chain); nave half width, spring, rise, horseshoe;
    arcade half width, spring, rise, cusps; column radius, capital, flutes, twist; its colour, its stripes. */
struct Hall {
    vec4 arch;
    vec4 nave;
    vec4 side;
    vec4 shaft;
    vec2 look;
};
Hall gHalls[3];
float gAhead;
float gPulse;
float gWound;
float gFlung;
/** The bars gone by, each one's step taken in its first half: what travels, travels on the downbeat. */
float gStep;
/** The bars of this build-up, stepped the same way, 0 outside one: it goes on rising however long the build is. */
float gClimb;
float gWalked;
float gSize;
float gWind;
float gCarve;
/** The lantern: where, how big. */
vec4 gLamp;
/** How it is turned, the corner it is folded to, how square its smallest crystals are; how near its folds a point lies. */
float gTurn;
vec3 gSolid;
float gFacet;
float gTrap;
float gAlight;

// What the last map read saw.
Hall gHere;
vec3 gAirs;
float gColumn;

const float FLOOR = -1.0;

Hall hallOf(int i) {
    // Pointed: a cathedral.
    if (i == 0) return Hall(vec4(0.0, 1.0, 0.0, 0.0), vec4(0.92, 0.50, 1.35, 0.0), vec4(0.74, 0.10, 0.92, 0.0), vec4(0.150, 0.07, 0.030, 0.0), vec2(0.62, 0.0));
    // Horseshoe, striped: a mosque.
    if (i == 1) return Hall(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.88, 0.62, 0.78, 0.16), vec4(0.72, 0.12, 0.62, 0.0), vec4(0.085, 0.10, 0.0, 0.0), vec2(0.36, 1.0));
    // Hanging chains and twisted trunks: a cave that grew.
    if (i == 2) return Hall(vec4(0.0, 0.0, 0.0, 1.0), vec4(1.02, -0.10, 2.00, 0.0), vec4(0.82, -0.40, 1.35, 0.0), vec4(0.130, 0.12, 0.045, 5.0), vec2(0.84, 0.0));
    // Ogee and cusped: a garden pavilion.
    if (i == 3) return Hall(vec4(0.0, 0.0, 1.0, 0.0), vec4(1.02, 0.42, 1.50, 0.0), vec4(0.78, 0.02, 1.05, 0.11), vec4(0.100, 0.13, 0.012, 0.0), vec2(0.12, 0.35));
    // Low, on lotus columns: a temple.
    return Hall(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.84, 1.02, 0.32, 0.0), vec4(0.60, 0.62, 0.30, 0.0), vec4(0.205, 0.17, 0.018, 0.0), vec2(0.50, 0.6));
}

Hall between(Hall a, Hall b, float f) {
    return Hall(mix(a.arch, b.arch, f), mix(a.nave, b.nave, f), mix(a.side, b.side, f), mix(a.shaft, b.shaft, f), mix(a.look, b.look, f));
}

void caveSetup() {
    float ease = smoothstep(0.0, 0.5, clamp(SND_BAR_PHASE, 0.0, 1.0));
    gStep = max(SND_BAR_COUNT + ease - 1.0, 0.0);
    gClimb = abs(SND_SECTION_STATE - 2.0) < 0.5 ? (SND_SECTION_BARS + ease) * smoothstep(0.0, 0.5, gBuild) : 0.0;
    float early = 0.2 * gBuild;
    gWound = early + (1.0 - early) * (1.0 - exp(-0.5 * gClimb));
    gFlung = 0.0;
    if (abs(SND_SECTION_STATE - 3.0) < 0.5) {
        float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
        float open = smoothstep(0.0, 0.5, bars);
        gFlung = open * (1.0 - smoothstep(6.0, 12.0, bars));
        // On the drop all of it is let go at a rush, not at a cut.
        if (bars < 1.0) gClimb = 5.0 * (1.0 - open);
        gWound = max(gWound, 0.92 * (1.0 - open));
    }
    gPulse = 1.0 + (uKnob[0] < 0.5 ? 1.9 : 2.6) * neonKnob(0);

    float walk = mod(0.5 * gStep + 5.0 * hollowPhase(40.0) + 4.0 * neonKnob(4) + gHollowForm + 5.0, 5.0);
    int w = int(walk);
    gAhead = walk - float(w);
    for (int i = min(int(uLife), 0); i < 3; i++) gHalls[i] = hallOf((w + i) % 5);
    gWalked = mod(1.0 * gStep + 8.0 * hollowPhase(500.0), 8.0);
    gSize = mix(0.72, 1.55, clamp(uKnob[5], 0.0, 1.0)) / 1.135 * (1.0 - 0.26 * smoothstep(0.0, 1.6, gClimb)) * (1.0 + 0.75 * gFlung);
    gWind = 0.55 * neonKnob(2) + 0.12 * smoothstep(1.4, 3.4, gClimb) + 0.02 * max(gClimb - 3.4, 0.0);
    gCarve = clamp(uKnob[1], 0.0, 1.0);
    // Windows go out one behind another, the farthest first.
    gAlight = smoothstep(0.6, 4.2, gClimb);
    float r = 0.30 * (1.0 + 0.05 * gKickBounce * gPulse) * (1.0 + 0.8 * gFlung) * mix(0.9, 1.1, uKnob[5]);
    // It turns with the bars, faster as the hall is wound, and each bar it is folded to another crystal.
    gTurn = 0.7 * gStep + HOLLOW_TAU * hollowPhase(200.0) + 0.25 * gSnareBounce * gPulse;
    float cut = 0.5 - 0.5 * cos(0.9 * gStep + 2.0 * gHollowForm);
    gSolid = mix(vec3(1.0, 0.0, 0.0), vec3(0.80, 0.80 * smoothstep(0.0, 0.6, cut), 0.80 * smoothstep(0.5, 1.0, cut)), cut) * (1.0 + 0.10 * gKickBounce * gPulse);
    gFacet = 0.6 * cut;
    gLamp = vec4(0.10 * sin(HOLLOW_TAU * hollowPhase(700.0)), 0.18 + 0.30 * gFlung + 0.04 * gThump * gPulse, gEye.z + 3.3 + 0.7 * sin(0.8 * gStep) * (1.0 - gFlung) + 0.9 * gFlung, r);
}

/** The arch: how wide it still is, of 1, at the height t of its rise. */
vec3 arch3(vec3 t, vec4 k, vec3 cusps) {
    vec3 u = clamp(t, 0.0, 1.0);
    vec3 u2 = u * u;
    vec3 f = k.x * sqrt(1.0 - u2 + 1.0e-5) + k.y * (sqrt(4.0 - 3.0 * u2) - 1.0) + k.z * (1.0 - u2 * (3.0 - 2.0 * u)) + k.w * (1.0 - u2);
    f -= cusps * abs(sin(9.42477796 * u)) * (1.0 - 0.6 * u);
    return f - 1.4 * max(t - 1.0, 0.0);
}

float arch1(float t, vec4 k) {
    float u = clamp(t, 0.0, 1.0);
    float u2 = u * u;
    return k.x * sqrt(1.0 - u2 + 1.0e-5) + k.y * (sqrt(4.0 - 3.0 * u2) - 1.0) + k.z * (1.0 - u2 * (3.0 - 2.0 * u)) + k.w * (1.0 - u2) - 1.4 * max(t - 1.0, 0.0);
}

/** Bars of a window w wide each way at q (from its spring): the arch, two in it, two in each of those, and the roundels between. */
float tracery(vec2 q, float w, float rise, vec4 k, int deep) {
    float d = 1.0e3;
    float bar = 0.045 * gCarve;
    q.x = abs(q.x);
    for (int i = 0; i < 4; i++) {
        if (i >= deep) break;
        float t = max(q.y, 0.0) / rise;
        float a = w * arch1(t, k) - abs(q.x);
        d = min(d, abs(a) * (0.55 + 0.45 * step(q.y, 0.0)) - bar);
        // Between the two a four-pointed star.
        vec2 s = abs(vec2(q.x, q.y - 0.46 * rise)) / w;
        d = min(d, (abs(s.x + s.y - 0.34 + 0.9 * s.x * s.y) - bar * 0.9 / w) * w * 0.7);
        q.x = abs(abs(q.x) - 0.5 * w);
        q.y += 0.30 * rise;
        w *= 0.5;
        rise *= 0.5;
        bar *= 0.62;
    }
    return d;
}

/** The hall wound about its axis; z from the eye. */
vec3 unwound(vec3 p) {
    float zc = p.z - gEye.z;
    p.xy = hollowRot(gWind * zc) * p.xy;
    return p;
}

/** The lantern: a solid folded into itself three times over, each corner a smaller one; the corner it is folded to
    runs from an octahedron's to a cube's, so it is always between two crystals. */
float lantern(vec3 l) {
    l.xz = hollowRot(gTurn) * l.xz;
    l.xy = hollowRot(0.6 * gTurn) * l.xy;
    float k = 1.0;
    float trap = 9.0;
    for (int i = 0; i < 3; i++) {
        l = abs(l);
        if (l.x < l.y) l.xy = l.yx;
        if (l.x < l.z) l.xz = l.zx;
        if (l.y < l.z) l.yz = l.zy;
        trap = min(trap, abs(l.y - l.z) / k);
        l = l * 2.0 - gSolid;
        k *= 2.0;
    }
    gTrap = trap;
    l = abs(l);
    return (mix((l.x + l.y + l.z) * 0.57735, max(l.x, max(l.y, l.z)), gFacet) - mix(0.50, 0.50, gFacet)) / k;
}

float hollowMap(vec3 p) {
    vec3 l = (p - gLamp.xyz) / gLamp.w;
    float ball = length(l) - 1.10;
    float lamp = min(ball < 0.05 ? lantern(l) * 0.9 : ball, max(length(l.xz) - 0.020, -l.y)) * gLamp.w;
    // Which building this stretch of the hall is: farther along is farther on.
    vec3 q = unwound(p);
    float zc = p.z - gEye.z;
    float x = gAhead + 0.055 * zc;
    Hall h = gHalls[0];
    if (x >= 1.0) h = gHalls[1];
    else if (x > 0.45) h = between(h, gHalls[1], smoothstep(0.45, 1.0, x));
    if (x > 1.45) h = between(h, gHalls[2], smoothstep(1.45, 2.0, x));
    gHere = h;
    // The kick passes, and what it passes swells.
    float swell = gSize * (1.0 + 0.09 * hollowKickRing(p.z) * gPulse * gDrive + 0.03 * gHollowSwell * gPulse);
    q.xy /= swell;
    q.z = gEye.z + zc / gSize;
    q.y = (q.y * swell - FLOOR) / swell + FLOOR;
    float ax = abs(q.x);
    float bay = abs(mod(q.z + gWalked, 2.0) - 1.0);
    // The same arch three ways: down the hall, across it bay by bay, down the aisle.
    float wall = h.nave.x + 0.95;
    float orders = 2.0 * clamp((ax - h.nave.x) * 4.0, 0.0, 1.0);
    vec3 across = vec3(ax, bay, abs(ax - h.nave.x - 0.62));
    vec3 wide = vec3(h.nave.x, h.side.x - 0.035 * orders, 0.34);
    vec3 spring = vec3(h.nave.y, h.side.y, h.side.y);
    vec3 rise = vec3(h.nave.z, h.side.z - 0.04 * orders, h.side.z * 0.9);
    vec3 cusps = vec3(0.0, h.side.w, 0.0);
    vec3 t = max(vec3(q.y) - spring, 0.0) / rise;
    vec3 f = vec3(1.0);
    vec3 g = vec3(0.0);
    if (t.x + t.y > 0.0) {
        f = arch3(t, h.arch, cusps);
        g = (arch3(t + 0.02, h.arch, cusps) - f) * 50.0 * wide / rise * step(1.0e-5, t);
    }
    // A horseshoe comes in again below the spring.
    vec3 below = h.nave.w * smoothstep(0.0, 0.34, spring - q.y) * vec3(0.0, 1.0, 0.0);
    vec3 air = (wide * (f - below) - across) / sqrt(1.0 + min(g * g, vec3(40.0)));
    air.y = min(air.y, wall - ax);
    // Ribs stand where two vaults meet, and over each column.
    float up1 = q.y - spring.x;
    float stem = clamp((up1 + 0.35) * 4.0, 0.0, 1.0);
    // Halfway between them two lighter ones lean over and cross at the crown.
    float lean1 = abs(bay - 1.0 + min(t.x, 1.0));
    float rib = (0.055 * smoothstep(0.90, 0.94, bay) + 0.030 * smoothstep(0.050, 0.025, lean1)) * stem + 0.045 * smoothstep(0.075, 0.045, ax) * smoothstep(0.5, 0.8, t.x);
    float open = max(air.x - rib, max(air.y, air.z));
    // Below the arcade the pier is a column.
    float cap = h.side.y + 0.02;
    vec2 c = vec2(ax - h.nave.x - 0.14, bay - 1.0);
    c.y = abs(c.y);
    float cl = length(c);
    float up = clamp((q.y - FLOOR) / (cap - FLOOR), 0.0, 1.0);
    float r = h.shaft.x * (1.08 - 0.16 * up) + h.shaft.y * (smoothstep(0.80, 1.0, up) * smoothstep(0.80, 1.0, up) + 0.45 * smoothstep(0.08, 0.03, up));
    if (cl - r < 0.12 && h.shaft.z > 0.001) {
        float a = atan(c.y, c.x + 1.0e-6);
        r += h.shaft.z * (abs(cos(4.0 * a + h.shaft.w * q.y)) - 0.6) * smoothstep(0.93, 0.80, up) * smoothstep(0.05, 0.10, up);
    }
    float shaft = min(cap - q.y, min((cl - r) * (1.0 - 5.0 * h.shaft.z), wall - ax));
    gColumn = step(open, shaft);
    gAirs = air;
    open = max(open, shaft);
    open = min(open, q.y - FLOOR) * gSize;
    if (gHollowChaos != 0.0) {
        vec3 s = sin(p * 6.0 + uTime * HOLLOW_RATE(1500) + vec3(0.0, 2.1, 4.2));
        open += gHollowChaos * 0.035 * (s.x * s.y + s.z);
    }
    gHollowMat = lamp < open ? 1.0 : 0.0;
    return min(lamp, open);
}

float caveField(vec3 p) {
    float m = 0.0;
    // One map call in a loop, as lib_hollow_march's hollowField: the world, then Life's births while they live.
    for (int i = min(int(uLife), 0); i < 4; i++) {
        if (i > 0 && !growBorn(i - 1)) continue;
        float c = hollowMap(i == 0 ? p : growBirthAt(i - 1, p));
        m = i == 0 ? c : min(m, growBirthDist(c));
    }
    return m;
}

/** The liquid everything is dyed with, at q on the picture: a warp fed by a warp. The band it is in, and how folded it is there. */
vec2 tide(vec2 q) {
    float a = HOLLOW_TAU * hollowPhase(130.0);
    float b = HOLLOW_TAU * hollowPhase(210.0);
    float stir = 0.45 + 0.6 * gHollowFlow + 0.15 * gHollowSwell * gPulse;
    vec2 p = q * 1.7;
    vec2 w = p + stir * vec2(sin(1.9 * p.y + a) + 0.5 * sin(3.1 * p.x - b), sin(1.7 * p.x - a + 1.0) + 0.5 * sin(2.9 * p.y + b));
    vec2 v = p + stir * vec2(sin(1.6 * w.y - b + 0.35 * gStep), sin(1.8 * w.x + a));
    v += 0.35 * stir * vec2(sin(3.3 * v.y + b), sin(3.7 * v.x - a));
    return vec2(0.5 * length(v) + 0.2 * sin(1.3 * v.x + 0.8 * v.y) - 0.25 * gStep, 0.5 + 0.5 * sin(2.0 * w.x + 2.0 * v.y));
}

vec3 dye(vec2 f, vec3 dark, vec3 body, vec3 near, vec3 odd, float px) {
    float x = 0.5 + 0.5 * sin(HOLLOW_TAU * 1.5 * f.x);
    vec3 c = mix(mix(dark, body, smoothstep(0.10, 0.55, x)), near, smoothstep(0.60, 0.95, x));
    float vein = abs(fract(1.5 * f.x + 0.25) - 0.5);
    c = mix(c, odd, smoothstep(0.045 + px, 0.012, vein) * 0.85 * f.y);
    float fine = smoothstep(0.15, 0.6, 0.5 + 0.5 * cos(HOLLOW_TAU * 12.0 * f.x));
    return c * mix(1.0, 0.45 + 0.65 * fine, clamp(1.0 - 9.0 * px, 0.0, 1.0));
}

void main() {
    vec2 uv = view();
    hollowSetup();
    gHollowBore = 0.10;
    vec3 ro;
    vec3 rd;
    hollowView(uv, ro, rd);
    caveSetup();
    // The walker looks about a little, never so far as to lose the way down the hall.
    float still = 1.0 - 0.6 * gFlung;
    rd.xy = hollowRot(0.16 * sin(0.47 * gStep) * still) * rd.xy;
    rd.yz = hollowRot((0.10 * sin(1.3 * gStep + 1.6) - 0.05) * still - 0.05 * gFlung) * rd.yz;
    rd.xz = hollowRot(0.24 * sin(0.9 * gStep + 0.4) * still) * rd.xz;
    ro.x += 0.26 * sin(0.7 * gStep) * gSize * still;
    ro.y += (0.12 * sin(1.1 * gStep) - 0.12) * gSize;

    float n = HOLLOW_STEPS;
    float t = 0.03 + 0.06 * hollowDither();
    float stride = 0.93 / (1.0 + 1.1 * abs(gWind) + 0.5 * gHollowChaos);
    float far = 17.0;
    bool hit = false;
    float pixel = 1.0 / (uCamFocal * uResolution.y * 0.5);
    for (int i = 0; i < HOLLOW_MAX_STEPS; i++) {
        if (float(i) >= n || t > far) break;
        float d = caveField(ro + rd * t);
        if (d < 1.3 * pixel * t + 0.0008) {
            hit = true;
            break;
        }
        t += d * stride;
    }
    if (!hit && t < far * 0.75) hit = true;

    // The kick's ring, met on the picture too, so the colour bulges where the stone does.
    vec2 q = rd.xy / max(rd.z, 0.25);
    float rq = length(q);
    float ring = exp(-30.0 * (rq - 1.6 * (gKick - 0.1)) * (rq - 1.6 * (gKick - 0.1))) * gKick * gPulse;
    q *= 1.0 - 0.10 * ring;
    float grainPx = 1.5 / uResolution.y;
    vec2 f = tide(q);

    float hue0 = gHollowTone + 0.26 * gFlung;
    vec3 col = vec3(0.0);
    // The gate at the end: rays and rings in the next building's colours.
    float hueFar = hue0 + mix(gHalls[1].look.x, gHalls[2].look.x, smoothstep(0.55, 1.0, gAhead));
    vec3 gateNear = hollowCol(hueFar + 0.08);
    vec3 gate = mix(vec3(1.0, 0.84, 0.60), gateNear, 0.45);
    float beam = 0.6 + 0.4 * sin(16.0 * atan(q.x, q.y) + 5.0 * f.y + HOLLOW_TAU * hollowPhase(90.0));
    float dim = 1.0 - 0.85 * gAlight;
    vec3 fog = gate * dim * (0.10 + 0.50 * exp(-5.0 * rq) * (0.6 + 0.4 * beam) + 0.80 * exp(-34.0 * rq * rq)) * (1.0 + 0.35 * gFlung);
    fog += dye(f, hollowCol(hueFar + 0.16), hollowCol(hueFar), gateNear, hollowCol(hueFar + 0.5), grainPx) * 0.16 * dim;
    vec3 lampCol = mix(vec3(1.0, 0.70, 0.34), hollowCol(hue0 + gHalls[0].look.x + 0.5), 0.25) * (1.0 + 0.35 * gKick * gPulse + 0.4 * gFlung);

    if (hit) {
        vec3 p = ro + rd * t;
        float mat = gHollowMat;
        Hall h = gHere;
        vec3 air = gAirs;
        float column = gColumn;
        float trap = gTrap;
        vec2 e = vec2(1.0, -1.0) * max(0.7 * pixel * t, 0.0010);
        vec3 g = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 k = i == 0 ? e.xyy : i == 1 ? e.yyx : i == 2 ? e.yxy : e.xxx;
            g += k * caveField(p + k);
        }
        vec3 nor = length(g) > 1.0e-9 ? normalize(g) : -rd;
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        float occ = clamp(0.45 + 0.55 * caveField(p + nor * 0.15) / 0.15, 0.40, 1.0);

        float hue = hue0 + h.look.x;
        vec3 dark = hollowCol(hue + 0.16);
        vec3 body = hollowCol(hue);
        vec3 near = hollowCol(hue + 0.08);
        vec3 odd = hollowCol(hue + 0.52);
        vec3 gold = vec3(1.0, 0.70, 0.30);
        vec3 dyed = dye(tide(q + 0.22 * nor.xy * ndv), dark * 0.6, body, near, odd, grainPx * 2.0);
        float tone = clamp(uKnob[3], 0.0, 1.0);
        float detail = exp(-0.05 * t * t);

        vec3 w = unwound(p);
        w.xy /= gSize;
        w.z = gEye.z + (p.z - gEye.z) / gSize;
        w.y = (w.y * gSize - FLOOR) / gSize + FLOOR;
        float ax = abs(w.x);
        float zz = w.z + gWalked;
        float bay = abs(mod(zz, 2.0) - 1.0);
        float wall = h.nave.x + 0.95;
        // Which stretch of the song's spectrum, and which note, this bay has.
        float bayN = floor(zz * 0.5);
        float note = sndChroma(mod(bayN * 7.0 + (w.x > 0.0 ? 3.0 : 0.0), 12.0)) * gDrive;
        float out1 = smoothstep(0.0, 1.0, 1.0 - gAlight * 1.4 + 0.4 * (1.0 - t / 14.0));
        float shine = (0.55 + 1.5 * note * note * gPulse + 0.5 * gFlung) * out1 * gHollowGlow;

        // The lantern's light, and what stands in it.
        vec3 toLamp = gLamp.xyz - p;
        float ll = length(toLamp);
        toLamp /= max(ll, 1.0e-3);
        float shade = 1.0;
        if (mat < 0.5 && ll < 7.0 && dot(nor, toLamp) > 0.0) {
            float s = 0.12;
            for (int i = 0; i < 7; i++) {
                float d = caveField(p + nor * 0.05 + toLamp * s);
                if (gHollowMat > 0.5 || s > ll) break;
                shade = min(shade, 7.0 * d / s);
                s += clamp(1.2 * d, 0.08, 0.60);
            }
            shade = clamp(shade, 0.0, 1.0);
        }
        float lit = clamp(dot(nor, toLamp), 0.0, 1.0) * shade * (1.0 + 0.8 * gWound) / (0.35 + 0.42 * ll * ll);
        float spec = pow(clamp(dot(reflect(rd, nor), toLamp), 0.0, 1.0), 30.0) * shade / (0.5 + 0.3 * ll);

        if (mat > 0.5) {
            // Gold at its edges, and in its folds the light it is made of.
            float deep = smoothstep(0.92, 0.38, length(p - gLamp.xyz) / gLamp.w);
            vec3 fire = mix(odd, lampCol * 1.5, deep * deep);
            float edges = smoothstep(0.045, 0.015, trap);
            col = mix(dyed, gold, 0.25 + 0.75 * edges) * (0.12 + 0.55 * ndv * ndv + 0.9 * rim);
            col += fire * (0.10 + 1.25 * deep) * (0.4 + 0.6 * ndv);
        } else {
            // Stone: pale and plain, marbled by the tide, then gilded.
            float grey = 0.55 + 0.12 * sin(5.0 * f.x);
            vec3 stone = mix(vec3(grey) * mix(vec3(1.0, 0.93, 0.86), near, 0.45), dyed, 0.78 * smoothstep(0.0, 0.5, tone));
            // Courses of cut stone, and a band of engraving at the spring of every arch.
            float up = w.y - h.side.y;
            float course = abs(fract(w.y * 5.0) - 0.5);
            float joint = smoothstep(0.035, 0.012, 0.5 - course) * detail * (1.0 - column * 0.0);
            stone *= 1.0 - 0.45 * joint * step(abs(nor.y), 0.8);
            float edge = smoothstep(0.075, 0.055, abs(air.y)) * step(h.nave.x - 0.02, ax);
            // The voussoirs of the arcade, striped where the building is striped.
            float ang = atan(bay, max(up, 0.0) + 0.02);
            float stripe = smoothstep(-0.12, 0.12, sin(ang * 15.0)) * step(-0.02, up);
            stone = mix(stone, mix(odd, vec3(1.0, 0.93, 0.82), stripe), 0.85 * edge * h.look.y * step(-0.02, up));
            float frieze = smoothstep(0.075, 0.06, abs(up + 0.04)) * step(abs(nor.y), 0.7);
            float weave = abs(sin(18.0 * (nor.x * nor.x > 0.5 ? zz : w.x) + 0.6 * sin(40.0 * w.y)) * cos(42.0 * up));
            float inlay = max(frieze * smoothstep(0.35, 0.6, weave), 0.0) * detail;
            // The groins and transverse ribs of the vault.
            float tv = max(w.y - h.nave.y, 0.0) / h.nave.z;
            bool vault = ax < h.nave.x + 0.01 && w.y > h.side.y && abs(air.x) < min(0.10, abs(air.y) + 0.01);
            float groin = 0.0;
            vec3 vault1 = vec3(0.0);
            if (vault) {
                groin = max(smoothstep(0.88, 0.90, bay), smoothstep(0.065, 0.045, abs(bay - 1.0 + min(tv, 1.0)))) * smoothstep(-0.4, -0.1, w.y - h.nave.y);
                // The field between the ribs is painted with the window it has no room for.
                float drawn = tracery(vec2(bay, (tv - 0.10) * 1.5), 0.80, 1.15, h.arch, gCarve > 0.35 ? 4 : 2);
                float line = smoothstep(0.012 + pixel * t, 0.0, drawn) * exp(-0.02 * t * t);
                stone = mix(stone, mix(odd, gold, 0.35), 0.80 * line * smoothstep(0.0, 0.3, gCarve));
                // Cut right through, it is a window after all.
                float cut = smoothstep(0.0, 0.03 + pixel * t, drawn) * (1.0 - groin) * smoothstep(0.08, 0.14, tv);
                stone = mix(stone, stone * 0.45, cut * 0.7 * smoothstep(0.0, 0.4, gCarve));
                groin = max(groin, smoothstep(0.070, 0.058, ax));
                vault1 = mix(dyed, near, 0.3) * cut * shine * smoothstep(0.5, 1.0, gCarve) * (0.6 + 0.6 * f.y);
            }
            float metal = max(inlay, max(groin * 0.85, smoothstep(0.6, 1.0, tone) * (0.35 + 0.65 * smoothstep(0.4, 0.7, f.y))));
            stone = mix(stone, gold, metal);

            bool ground = nor.y > 0.8 && w.y < FLOOR + 0.03;
            float flame = 0.0;
            vec3 glow = vault1;
            if (ax > wall - 0.02 && w.y > FLOOR + 0.1) {
                // The windows: glass in the tide's colours, leaded by arches in arches.
                float bars = tracery(vec2(bay, up - 0.02), h.side.x * 0.80, h.side.z * 0.86, h.arch, gCarve > 0.35 ? 4 : 3);
                float inside = h.side.x * 0.80 * arch1(max(up - 0.02, 0.0) / (h.side.z * 0.86), h.arch) - bay;
                float glass = smoothstep(0.0, 0.010 + pixel * t, bars) * smoothstep(0.0, 0.02, inside) * smoothstep(0.25, 0.35, w.y - FLOOR);
                vec3 pane = dye(tide(vec2(zz * 0.6, w.y * 0.7)), body, near, vec3(1.0, 0.86, 0.62), odd, grainPx);
                glow = pane * glass * shine * 2.6;
                stone = mix(stone, dark * 0.2, glass);
            } else if (ground) {
                // Polished, with the windows lying across it where their light falls.
                vec2 tile = abs(fract(vec2(w.x, zz) * 2.5) - 0.5);
                float lead = smoothstep(0.47, 0.49, max(tile.x, tile.y)) * detail;
                float star = smoothstep(0.02, 0.0, abs(tile.x + tile.y - 0.36) - 0.02) * detail;
                stone = mix(stone * 0.55, gold, max(star * 0.6, lead * 0.35));
                float h1 = (wall - ax) * 0.85 - 0.75 - h.side.y;
                float fall = smoothstep(0.0, 0.04, tracery(vec2(bay, h1), h.side.x * 0.80, h.side.z * 0.86, h.arch, 3))
                    * smoothstep(0.0, 0.05, h.side.x * 0.80 * arch1(max(h1, 0.0) / (h.side.z * 0.86), h.arch) - bay);
                glow = mix(near, vec3(1.0, 0.85, 0.6), 0.35) * fall * shine * 0.55 * stone * 2.0;
                // The gate and the lantern in the polish.
                vec3 m = reflect(rd, nor);
                glow += gate * dim * exp(-9.0 * length(m.xy / max(m.z, 0.2)) ) * 0.5;
                vec3 off = cross(m, gLamp.xyz - p);
                glow += lampCol * exp(-length(off * vec3(0.45, 1.0, 1.0)) * 7.0) * 0.40 * (0.5 + 0.5 * f.y);
            }
            vec3 sideLight = near * shine * clamp(nor.x * sign(-w.x) * -1.0, 0.0, 1.0) * 0.0;
            // From the gate, along the hall; from the windows, across it; from the lantern.
            float along = clamp(0.35 + 0.65 * nor.z * -1.0, 0.0, 1.0);
            float fromGate = clamp(nor.z * 0.7 + 0.3, 0.0, 1.0) * dim / (1.0 + 0.02 * (far - t) * (far - t));
            col = stone * (lampCol * 2.3 * lit + gate * fromGate * 1.5 + mix(body, near, 0.5) * (0.20 + 0.22 * shine) * (0.7 + 0.3 * nor.y) + 0.06 * along) * occ;
            col += mix(lampCol, gold, metal) * spec * (0.25 + 1.2 * metal) * occ + sideLight;
            col += glow;
            // Light along the ribs on the snare, the footfall over everything, glints in the inlay on the hats.
            col += mix(odd, gold, 0.4) * groin * (0.06 + 0.7 * gSnare * gPulse) * gHollowGlow;
            col += mix(lampCol, stone, 0.5) * hollowKickRing(p.z) * gPulse * 0.30 * (0.3 + 0.7 * occ);
            col += gold * inlay * gHat * gPulse * step(0.6, fract(3.0 * zz + gBeats * 0.5)) * 0.8;
            col += dyed * rim * 0.12;
        }
        float mist = 1.0 - exp(-0.0062 * t * t * (1.0 + 0.5 * gAlight));
        col = mix(col, fog, mist);
    } else col = fog;
    // The lantern in the air.
    float past = length(cross(rd, gLamp.xyz - ro));
    float seen = t < gLamp.z - ro.z - 0.4 ? 0.0 : 1.0;
    col += lampCol * gLamp.w * gLamp.w / (0.5 * gLamp.w * gLamp.w + past * past) * 0.045 * seen;
    float edge = dot(vUv - 0.5, vUv - 0.5);
    col *= 1.0 - 0.8 * edge;
    fragColor = hollowFinish(col, 1.25 / (1.0 + 1.3 * max(uIntensity - 1.0, 0.0)));
}
