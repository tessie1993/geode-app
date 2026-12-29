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

// Lava: a crust of plates adrift on a molten sea, that breaks up and becomes a planet coming apart.
//
// Fractal family: plate tectonics, a mosaic of nearest points (Voronoi) set into itself. Every plate has a centre that
// drifts, and owns the ground nearer to it than to any other. In its own frame, which it carries along, its worn borders are
// broken in the same way into small plates, and all of it by hair cracks again. Where two centres part, the seam between them
// opens to a river; where they close, one plate eats into the next, tips, dives under and melts. The roof is the same crust.
//
// THE SEA is one flat floor that can be bent into a ball without a tear. In the verse we fly low over the cooling plain; by the
// drop it has closed to a globe, its crust has come off and hangs over the burning heart, plate by plate.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       a long swell under the crust, which lifts and tips the plates
//   kick       heat that runs outward along the seams
//   snare      the small cracks spring open
//   mids       the melt churns, the plates drift and tip
//   notes      every plate is one pitch and glows from its cracks while that sounds
//   highs      embers over the seams, thick near by and fine far off
//   pitch      how high the cold light stands
//   build      each bar the rivers are wider, the plates rise and tip, and a dome swells ahead of us
//   drop       the dome bursts: a globe, its crust thrown off, and small balls of the same plates flying from it
//   section    another fire and another sky
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    how far bass and kick move and heat the crust
//   TEXTURE  smooth plates .. ropes, small cracks and grain
//   FLOW     a stiff crust .. plates that drift and tip
//   TONE     turns the colours of fire, crust and sky
//   BUILD    a closed crust .. narrow rafts on an open sea
//   SPACE    a flat plain close by .. a small round world
//
// Morph and Turbulence tip the plates, Warp bends the flow, Fractal opens the small cracks, Spawn throws more sparks, Front
// layer thickens the plates, Back layer lights the sky.
//
// Written from scratch. No code was taken from any published shader.

#define LV_TAU 6.2831853
#define LV_STEPS 100

vec3 gInk[12];
float gFine;        // how many plates to the same ground
float gBall;        // how round the floor is
vec2 gGo;
mat2 gHead;
float gDrift;       // the clock of the plates
float gTip;
float gRoam;        // how far the centres of the plates stray
float gSeam, gCrack;
float gThick;
float gLift;
float gSwell;
float gRope;
float gRingAt, gRingK;
float gTop;
float gDome;        // the swelling ahead of us, before it bursts
float gPx;
float gAt;
vec3 gWay;         // which way the ray runs, as the floor sees it: it need not go slower than it falls
// what lvMap() met
float gPart;        // 0 crust, 1 melt
vec2 gId, gSub;
float gEdge, gInner;
vec2 gLoc;
float gHeight;
vec2 gFlat;
float gScale;

vec3 lvInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

vec2 lvHash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.xx + q.yz) * q.zy);
}

/** To and fro, once for every whole step of x. */
vec2 lvSway(vec2 x) {
    x = 2.0 * fract(x) - 1.0;
    return -4.0 * x * (1.0 - abs(x));
}

/** The plate q lies on: its name, the way from its centre to q, and how far the nearest seam is at the very least. */
float lvNear(vec2 q, float roam, float clock, out vec2 id, out vec2 loc) {
    vec2 b = floor(q), f = q - b;
    float d1 = 1e9, d2 = 1e9;
    loc = vec2(0.0);
    id = b;
    for (int i = 0; i < 9; i++) {
        vec2 g = vec2(float(i % 3), float(i / 3)) - 1.0;
        vec2 h = lvHash(b + g);
        vec2 at = f - g - 0.5 - roam * lvSway(h + clock * (0.0955 + 0.1273 * h.yx));
        float d = dot(at, at);
        if (d < d1) { d2 = d1; d1 = d; loc = at; id = b + g; }
        else d2 = min(d2, d);
    }
    return 0.5 * (sqrt(d2) - sqrt(d1));
}

/** The same seam exactly: the line half way to each neighbour, seen from a point loc off the centre of plate id. */
float lvSeam(vec2 id, vec2 loc, float roam, float clock) {
    vec2 h0 = lvHash(id), a = roam * lvSway(h0 + clock * (0.0955 + 0.1273 * h0.yx));
    float edge = 1e9;
    for (int i = 0; i < 9; i++) {
        if (i == 4) continue;
        vec2 g = vec2(float(i % 3), float(i / 3)) - 1.0;
        vec2 h = lvHash(id + g);
        vec2 w = g + roam * lvSway(h + clock * (0.0955 + 0.1273 * h.yx)) - a;
        edge = min(edge, dot(0.5 * w - loc, w) * inversesqrt(dot(w, w)));
    }
    return edge;
}

/** The floor bent to a ball, by angles only; s how much larger things are down there. */
vec3 lvBend(vec3 p, out float s) {
    vec3 c = vec3(0.0, -gBall, 0.0);
    float r2 = dot(p, p);
    s = 1.0 / max(1.0 - 2.0 * dot(c, p) + dot(c, c) * r2, 1e-3);
    return (p - c * r2) * s;
}

float lvMap(vec3 world) {
    float s;
    vec3 p = lvBend(world, s);
    gScale = s;
    gPart = 1.0;
    gHeight = 9.0;
    float calm = 1.0 / (1.0 + 0.10 * max(s - 2.0, 0.0));
    float lift = gLift * calm, lean = gTip * calm;
    vec2 to = p.xz - vec2(0.2, 1.7);
    float dome = gDome * exp(-0.42 * dot(to, to));
    float over = p.y - gTop - dome;
    float fall = -gWay.y, room = 0.35 / gBall;
    if (over > 0.10) return fall < -0.02 && gDome < 0.01 ? 1e3 : min((over - 0.02) / max(fall + (gDome > 0.01 ? 0.45 : 0.05), 0.15), room) / s;
    float away = length(p.xz);
    vec2 q = gHead * p.xz * gFine + gGo;
    gFlat = q;
    float wave = gSwell * sin(1.1 * q.x + 0.7 * q.y + 0.8 * gDrift) + 0.5 * gSwell * sin(1.9 * q.y - 0.9 * q.x - 1.1 * gDrift);
    wave += dome;
    float ring = gRingK * exp(-2.5 * (away - gRingAt) * (away - gRingAt));
    vec2 id, loc;
    float edge = lvNear(q, gRoam, gDrift, id, loc);
    vec2 h = lvHash(id + 17.0);
    gId = id;
    gLoc = loc;
    vec2 tip = lean * sin(LV_TAU * h + vec2(0.5, 0.6) * gDrift);
    // Well above this plate, its small ones do not matter yet.
    float high = p.y - (gThick * (0.7 + 0.6 * h.x) + dot(tip, loc) + wave + 0.10 * ring + lift * (1.05 + 0.7 * h.y)) - 0.30 * lean * (0.4 + 2.0 * lift) - 0.03 * gRope;
    if (high > 0.08) {
        gHeight = p.y - wave;
        gEdge = edge;
        float flat2 = length(gWay.xz);
        float down = high / max(fall + (lean + 0.3 * gDome + 0.12) * flat2, 0.12), across = (max(edge, 0.0) + 0.04) / max(flat2, 0.2);
        return min(min(down, across), room) / s;
    }
    edge = lvSeam(id, loc, gRoam, gDrift);
    // Its own frame: turned as it was when it broke off, and carried along.
    float a = LV_TAU * h.x + 0.25 * sin(gDrift * 0.7 + 6.0 * h.y);
    vec2 own = mat2(cos(a), -sin(a), sin(a), cos(a)) * loc;
    // Only along the seams is it broken up; its middle stays whole.
    vec2 sub = vec2(0.0), sl = own;
    float worn = smoothstep(0.22, 0.09, edge), inner = 1e2;
    if (worn > 0.0) inner = lvNear(own * 4.2 + 9.0 * h, 0.30, 0.25 * gDrift + 6.0 * h.x, sub, sl) / 4.2 + 0.25 * (1.0 - worn);
    vec2 hs = mix(h.yx, lvHash(sub + 71.0 * h), worn);
    gSub = hs;
    // Ragged edges.
    float rag = 0.014 * sin(13.0 * q.x + 3.0 * sin(9.0 * q.y) + 21.0 * p.y) + 0.010 * sin(23.0 * q.y + 2.0 * sin(17.0 * q.x) - 33.0 * p.y);
    edge += rag * gRope;
    float seam = edge - gSeam * (0.6 + 0.8 * h.y) * (1.0 + 0.5 * ring);
    float crack = inner + 0.4 * rag * gRope - gCrack * (0.4 + 1.2 * hs.x);
    gEdge = seam;
    gInner = crack;
    // One plate rides up at one end and dives at the other; the small ones in it follow, each a little out of step.
    vec2 tip2 = 0.8 * lean * sin(LV_TAU * hs + vec2(0.7, 0.5) * gDrift);
    float top = gThick * (0.7 + 0.6 * h.x) + dot(tip, loc) + worn * dot(tip2, sl) / 4.2 * (0.6 + lift * 2.0) + wave + 0.10 * ring;
    top += lift * (0.7 + 0.7 * h.y + 0.35 * hs.y);
    // Ropes: the skin wrinkled while it was soft, in bows across the flow.
    float bow = length(own - 1.1 * vec2(cos(LV_TAU * h.y), sin(LV_TAU * h.y))) * 26.0 + 2.2 * sin(3.0 * own.x + 5.0 * h.x) + 1.5 * sin(7.0 * own.y);
    float fine = smoothstep(0.10, 0.03, gPx * gAt * s);
    float rope = (0.5 + 0.5 * sin(bow)) * smoothstep(0.25, 0.75, h.y);
    top += 0.022 * gRope * fine * (rope - 0.5) - 0.030 * smoothstep(0.05, 0.0, crack) - 0.05 * smoothstep(0.08, 0.0, seam);
    float side = 0.012 - min(seam, mix(1.0, crack, smoothstep(0.02, 0.2, lift)));
    float d = max(p.y - top, side);
    // Hanging free it has an underside as well.
    if (lift > 0.02) d = max(d, top - (0.055 + 0.05 * hs.x) * smoothstep(0.02, 0.2, lift) - 1.0 * smoothstep(0.2, 0.02, lift) - p.y);
    float melt = p.y - wave - 0.012 * sin(9.0 * q.x + 2.0 * sin(5.0 * q.y + gDrift)) * fine;
    // The next plate is at least as far as the seam.
    d = min(d, max(min(edge, lift > 0.02 ? max(inner, 0.0) : 1e3), 0.0) + max(0.02, 1.5 * gPx * gAt * s));
    gHeight = p.y - wave;
    if (melt < d) return melt / s * 0.7;
    gPart = 0.0;
    return d / s * 0.7;
}

/** The melt: heat turning over in rolls, bright where it wells up. 0..1 */
float lvMelt(vec2 q, float t, out float hue) {
    vec2 w = q * 1.7;
    for (int i = 0; i < 4; i++) w += 0.55 * sin(w.yx * (1.5 + 0.35 * float(i)) + vec2(0.0, 2.1) + (i == 1 ? -0.4 : 0.5) * t);
    float v = 1.3 * w.x + 0.9 * w.y;
    hue = 0.5 + 0.5 * sin(0.5 * v + w.x);
    float e = abs(fract(v * 0.5) - 0.5) * 2.0;
    // On the cooler back of every roll a skin forms, wrinkled across the flow, and breaks into threads.
    float px = clamp(fwidth(v) * 3.0, 0.0, 1.0);
    float skin = 0.5 + 0.5 * sin(7.0 * w.x - 5.0 * w.y + 2.0 * sin(2.0 * v));
    skin = pow(skin, 3.0) * (1.0 - px);
    return clamp(0.10 + 0.90 * e * e - 0.16 * (1.0 - e) * (1.0 - px) + 0.75 * skin * (1.0 - 0.6 * e), 0.0, 1.0);
}

/**
 * The same crust, seen from outside or from below: the roof over the sea, and the skin of every ball that flies off.
 * d: the way to it from its middle; go: how far it has slid by; near: how near it is, for its finest cracks.
 */
vec3 lvCrust(vec3 d, vec2 go, float t, float px) {
    vec3 w = d * 2.0;
    for (int i = 0; i < 3; i++) w += 0.55 * sin(w.yzx * (1.5 + 0.5 * float(i)) + vec3(0.0, 1.9, 4.0) + (i == 1 ? -0.12 : 0.16) * t);
    float v = 0.5 + 0.5 * sin(1.7 * w.x + 1.3 * w.y);
    float flat_ = 0.28 + abs(d.y);
    vec2 q = d.xz / flat_ * 1.15 + 0.20 * w.xy + go;
    px *= 2.0 / flat_;
    float hem = 0.0, tone = 0.0, glow = 0.0, film = 0.0;
    float size = 1.0;
    for (int k = 0; k < 2; k++) {
        vec2 id, loc;
        float e = lvNear(q, 0.36, 0.4 * t, id, loc);
        vec2 h = lvHash(id + 5.0);
        float a = LV_TAU * h.x + 0.2 * t;
        float seen = smoothstep(0.30, 0.06, px);
        // Each plate hangs tipped its own way over the fire, and its border is broken off round.
        tone += (dot(loc, vec2(cos(a), sin(a))) * 1.1 + 0.35 * (h.y - 0.5) - 0.5 * exp(-14.0 * e)) * seen * (k == 0 ? 1.0 : 0.6);
        film += (h.x + 1.5 * e) * seen;
        float wide = (k == 0 ? 0.045 : k == 1 ? 0.030 : 0.022) * (0.3 + 1.2 * h.y);
        hem = max(hem, smoothstep(wide + 1.5 * px, wide * 0.3, e) * seen * (k == 0 ? 1.0 : k == 1 ? 0.75 : 0.5));
        glow += exp(-e * (k == 0 ? 7.0 : 11.0)) * seen * (k == 0 ? 0.5 : 0.25);
        q = mat2(0.8, 0.6, -0.6, 0.8) * loc * 3.6 + 7.0 * h;
        px *= 3.6;
    }
    float lit = clamp(0.42 + 0.9 * tone, 0.03, 1.3);
    // The fire below lights it in slow rolls.
    vec3 c = lvInk(0.35 + 0.25 * (0.5 + 0.5 * sin(4.0 * film + 2.0 * w.z))) * (0.05 + 0.55 * lit * lit);
    c += mix(lvInk(0.80), lvInk(0.06), v) * lit * (0.10 + 0.26 * v);
    c += lvInk(0.05) * glow * (0.10 + 0.40 * v);
    return mix(c, lvInk(0.02 + 0.22 * v) * (0.45 + 0.75 * v) * (1.0 + 0.7 * uBackLayer), hem * (0.45 + 0.55 * v));
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float highs = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = min(SND_CLIMB, 8.0);
    float shut = 1.0 - exp(-0.55 * climb);
    float drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float sect = SND_SECTION_GLIDE;

    float tone = 0.02 + 0.8 * (k3 - 0.5) + 0.12 * sect - 0.012 * climb - 0.04 * drop + 0.05 * SND_CHORD_HUE;
    for (int i = 0; i < 12; i++) {
        float x = float(i % 4) / 3.0;
        // Four of fire, four of crust, four of sky.
        float t = tone + (i < 4 ? mix(0.04, -0.125, x) : i < 8 ? mix(0.28, 0.50, x) : mix(0.12, 0.34, x));
        vec3 c = 0.5 + 0.5 * cos(LV_TAU * (vec3(0.0, 0.32, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    gBall = mix(mix(0.03, 0.07, shut), 0.30, drop) * mix(0.3, 1.0, smoothstep(0.0, 0.5, k5)) * mix(1.0, mix(3.2, 1.4, drop), smoothstep(0.5, 1.0, k5));
    gFine = 0.62 + 0.85 * drop;
    gDrift = (0.55 * clock.y + 0.25 * clock.x);
    gDome = 0.95 * shut * shut * (1.0 - drop) * (0.85 + 0.3 * pulse * bass);
    gTip = (0.17 + 0.30 * shut * (1.0 - drop) + 0.16 * drop) * mix(2.0 * k2, 4.4 * k2 - 1.2, step(0.5, k2)) * (0.85 + 0.3 * mids + 0.5 * neonForm() + 0.5 * neonChaos());
    gSeam = mix(mix(0.006, 0.085, smoothstep(0.0, 0.5, k4)), 0.22, smoothstep(0.5, 1.0, k4)) * mix(mix(0.60, 1.7, shut), 1.0, drop);
    gCrack = (0.006 + 0.012 * shut + 0.022 * drop + 0.012 * snare * pulse) * mix(0.5, 1.5, k4) * (1.0 + clamp(uFractal, 0.0, 1.0));
    gThick = mix(0.15, 0.10, drop) + 0.10 * max(0.5 - k4, 0.0) - 0.16 * max(k4 - 0.5, 0.0) + 0.05 * uFrontLayer;
    gLift = mix(0.13 * smoothstep(0.15, 0.8, shut), 0.24, drop) * (1.0 + 0.2 * pulse * (bass - 0.4));
    gRoam = mix(0.24, 0.46, k2);
    gSwell = 0.020 + 0.06 * pulse * bass;
    gRope = 2.0 * k1;
    gRingAt = 5.0 * (1.0 - sqrt(kick));
    gRingK = pulse * smoothstep(0.02, 0.35, kick);
    gTop = gThick * 1.3 + gTip * 1.6 + 1.5 * gSwell + 0.10 * gRingK + gLift * 1.85;

    float way = 0.5 * sin(0.13 * clock.x) + 0.8 * sect + 0.25 * clamp(uCamPos.x, -1.5, 1.5);
    gHead = mat2(cos(way), -sin(way), sin(way), cos(way));
    float gone = 0.34 * clock.x + 0.22 * clock.y;
    gGo = vec2(0.8 * sin(0.31 * gone) + 0.2 * neonFlow() * sin(1.1 * gone), gone);

    float swing = sin(0.26 * clock.x + 0.34 * clock.y + 0.2);
    float radius = 0.5 / gBall;
    float high = mix(0.90 + 0.45 * swing, 1.95, shut);
    high *= mix(0.62, 1.0, smoothstep(0.0, 0.5, k5)) * mix(1.0, 1.6, smoothstep(0.5, 1.0, k5));
    vec3 ro = vec3(0.0, high, -1.0);
    float tilt = mix(-0.34 - 0.30 * swing, -0.42, shut);
    vec3 fw = vec3(0.25 * sin(0.21 * clock.y), sin(tilt), cos(tilt));
    // The globe, seen from beside and a little above its near pole, where the plates are largest.
    float round_ = 0.6 * sin(0.7 * clock.y);
    // Round and round it, now with the whole globe in sight, now close along its broken edge.
    float nearer = sin(1.3 * clock.y - 0.9);
    vec3 out_ = normalize(vec3(sin(round_), 0.95 + 0.2 * sin(0.5 * clock.x), -cos(round_)));
    vec3 mid_ = vec3(0.0, -radius, 0.0);
    vec3 eye2 = mid_ + out_ * radius * (2.12 + 0.50 * nearer);
    ro = mix(ro, eye2, drop);
    fw = normalize(mix(normalize(fw), normalize(mid_ + radius * vec3(0.30 * sin(0.5 * clock.x + 1.0) + 0.45 * (1.0 - nearer) * 0.5, 0.12 + 0.35 * (1.0 - nearer) * 0.5, 0.0) - eye2), drop));
    float bank = 0.34 * sin(0.21 * clock.x + 0.17 * clock.y) * (1.0 - 0.5 * drop);
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.0), fw));
    vec3 up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.75, 0.95, drop) * mix(mix(1.35, 1.0, smoothstep(0.0, 0.5, k5)), 0.72, smoothstep(0.5, 1.0, k5)) * mix(0.75, 1.0, narrow) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    gPx = 1.5 / (uResolution.y * max(focal, 0.2));
    float pitch = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.8 * rt + (0.35 + 0.8 * pitch) * up - 0.2 * fw);

    float t = 0.05;
    bool hit = false;
    int tap = 0, used = 0, tight = 0;
    float was = 0.0, hi = 0.0;
    vec3 n = vec3(0.0);
    float part = 0.0, edge = 0.0, inner = 0.0, tall = 0.0, scale = 1.0;
    vec2 id = vec2(0.0), sub = vec2(0.0), loc = vec2(0.0), flat_ = vec2(0.0);
    vec3 glow = vec3(0.0);
    int most = int(clamp(uSteps, 40.0, float(LV_STEPS)));
    for (int i = min(int(uLife), 0); i < LV_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        gAt = t;
        if (!hit) {
            float s1, s2;
            vec3 p1 = lvBend(ro + rd * t, s1);
            gWay = normalize(lvBend(ro + rd * (t + 0.02), s2) - p1);
        }
        float d = lvMap(ro + rd * t + o * max(0.8 * gPx * t, 0.0006));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        // Overshot into the wall of a plate: halve the way back until the wall is found.
        if (tight == 0 && d < -0.4 * gPx * t && t > was) { hi = t; tight = 5; t = 0.5 * (was + hi); continue; }
        if (tight > 1) {
            if (d < 0.0) hi = t; else was = t;
            t = --tight == 1 ? hi : 0.5 * (was + hi);
            continue;
        }
        if (tight == 1 || d < 0.6 * gPx * t) {
            hit = true; part = gPart; edge = gEdge; inner = gInner; tall = gHeight; scale = gScale;
            id = gId; sub = gSub; loc = gLoc; flat_ = gFlat;
            continue;
        }
        if (i >= most || t > 16.0) break;
        // Heat standing over the seams.
        glow += lvInk(0.08) * exp(-9.0 * max(gHeight, 0.0)) * d * step(gHeight, 1.0) / gScale * smoothstep(0.10, -0.05, gEdge);
        was = t;
        t += d;
    }
    // What broke off flies out from the globe: small balls of the same plates, born at its skin and burnt out far off.
    float far_ = hit ? t : 1e3;
    float slow = clock.x + 0.6 * clock.y;
    vec3 look = rd, ball = vec3(0.0);
    float lone = 0.0, burn = 0.0;
    if (drop > 0.01) {
        for (int k = 0; k < 20; k++) {
            float f = float(k);
            float life = f / 20.0 + 0.11 * clock.y + 0.03 * clock.x;
            float gen = floor(life);
            life -= gen;
            vec2 h = lvHash(vec2(f + 3.0, mod(gen, 64.0)));
            float z = 1.0 - 2.0 * fract(h.x + 0.618 * f), a = LV_TAU * h.y;
            vec3 dir = vec3(sqrt(max(1.0 - z * z, 0.0)) * vec2(cos(a), sin(a)), z);
            dir = normalize(dir + 0.55 * out_);
            vec3 mid2 = mid_ + dir * radius * (0.85 + 1.25 * life);
            float size = radius * (0.07 + 0.22 * h.x * h.x) * drop * smoothstep(0.0, 0.15, life) * smoothstep(1.0, 0.6, life);
            vec3 oc = ro - mid2;
            float b = dot(oc, rd), c = dot(oc, oc) - size * size, g = b * b - c;
            if (g > 0.0) {
                float tb = -b - sqrt(g);
                if (tb > 0.05 && tb < far_) { far_ = tb; ball = normalize(oc + rd * tb); lone = 1.0 + f; burn = life; }
            }
        }
    }
    float spin = 0.0;
    if (lone > 0.0) {
        spin = 0.5 * clock.y + 2.1 * lone;
        look = ball;
        look.xz = mat2(cos(spin), -sin(spin), sin(spin), cos(spin)) * look.xz;
        look.xy = mat2(0.8, 0.6, -0.6, 0.8) * look.xy;
        hit = false;
    }
    float px = lone > 0.0 ? 1.6 * gPx * far_ / (radius * 0.2) : gPx;
    vec2 slid = lone > 0.0 ? vec2(3.7 * lone) : 0.3 * gGo;
    // Behind a plate only its glow is wanted.
    vec3 back = lvInk(0.80) * 0.10 + lvInk(0.05) * 0.04;
    if (!hit) back = lvCrust(look, slid, slow, px);
    if (lone > 0.0) {
        float c1 = clamp(-dot(ball, rd), 0.0, 1.0);
        back *= 0.30 + 1.3 * max(dot(ball, key), 0.0) + 0.9 * max(dot(ball, normalize(mid_ - ro - rd * far_)), 0.0);
        back += lvInk(0.05) * (pow(1.0 - c1, 3.0) * 0.6 + 0.10 * (1.0 - burn));
    } else if (!hit) {
        back *= mix(0.72, 0.50, drop);
        // Smoke, lit from the sea: it lies thick at the horizon and goes up in wisps.
        vec3 w = rd * 2.6 + vec3(0.0, -0.22 * slow, 0.05 * slow);
        for (int i = 0; i < 3; i++) w += 0.5 * sin(w.zxy * (1.4 + 0.7 * float(i)) + vec3(0.3, 2.0, 4.4) + 0.1 * slow);
        float wisp = 0.5 + 0.5 * sin(2.3 * w.x + 1.7 * w.y);
        float low = exp(-6.0 * abs(rd.y)) * (1.0 - 0.7 * drop);
        float smoke = clamp(0.55 * low * (0.4 + 0.6 * wisp) + 0.50 * wisp * wisp * wisp, 0.0, 0.85);
        back = mix(back, mix(lvInk(0.76), lvInk(0.03), clamp(1.2 * low, 0.0, 1.0)) * (0.05 + 0.40 * low + 0.05 * wisp), smoke);
    }
    vec3 col = back;
    if (hit) {
        n = normalize(n + 1e-6);
        vec3 p = ro + rd * t;
        float s;
        vec3 fl = lvBend(p, s);
        float away = length(fl.xz);
        float ring = gRingK * exp(-2.5 * (away - gRingAt) * (away - gRingAt));
        float hue;
        float roll = lvMelt(flat_ + 1.4 * max(tall, 0.0) * vec2(0.8, -0.6), gDrift, hue);
        vec3 fire = mix(lvInk(0.02 + 0.10 * hue), lvInk(0.22), roll * roll) * (0.22 + 1.15 * roll) * min(0.55 + 0.15 * shut + 0.25 * drop + 0.4 * bass + 0.9 * ring, 1.02);
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - c1, 3.0);
        vec3 c;
        if (part > 0.5) {
            c = fire * (0.55 + 0.45 * smoothstep(0.0, 0.10, -edge)) + back * 0.4 * fr;
        } else {
            vec2 h = lvHash(id + 17.0);
            float lit = max(dot(n, key), 0.0);
            float note = sndChroma(floor(12.0 * h.x)) * live;
            note *= note;
            // Glassy basalt: near black, with the colours of a film that shift with the angle.
            float film = 0.5 + 0.5 * sin(7.0 * c1 + 5.0 * sub.x + 9.0 * h.y + 2.0 * length(loc));
            vec3 stone = lvInk(0.35 + 0.25 * film);
            c = stone * (0.015 + 0.34 * lit * lit + 0.22 * fr) * (0.45 + 0.6 * sub.y) + back * (0.15 + 0.6 * fr);
            c += mix(stone, vec3(1.0, 0.95, 0.9), 0.4) * pow(max(dot(reflect(rd, n), key), 0.0), 22.0) * (0.35 + 0.6 * hat);
            vec2 fid, floc;
            float grain = lvNear((flat_ + 1.4 * max(tall, 0.0) * vec2(0.8, -0.6)) * 13.0 + 5.0 * id, 0.36, 0.0, fid, floc);
            float fpx = gPx * t * scale * 13.0;
            float fseen = smoothstep(0.5, 0.12, fpx) * min(gRope, 1.5);
            c *= mix(1.0, 0.45 + 0.95 * lvHash(fid + 3.0).x, fseen * 0.8);
            float thread = smoothstep(0.022 + fpx, 0.004, grain) * fseen * (0.25 + 0.75 * smoothstep(0.35, 0.08, edge));
            // Still hot near the melt, along every crack, and all through while its note sounds.
            float hot = exp(-22.0 * max(tall, 0.0));
            float cracks = smoothstep(0.045, 0.0, inner) * mix(0.35, 1.0, clamp(note + ring + 0.5 * drop, 0.0, 1.0));
            float rim = smoothstep(0.10, 0.0, edge);
            c = mix(c, fire, clamp(hot * 0.75 + cracks * 0.9 + thread * (0.10 + 0.7 * note + 0.5 * ring) + rim * mix(0.35, 0.12, drop), 0.0, 1.0));
            // From beneath, the light of the sea.
            c += fire * max(-dot(n, normalize(p - mid_)), 0.0) * drop * 0.8;
        }
        c *= clamp(1.25 - float(used) / 110.0, 0.3, 1.0);
        float mist = 1.0 - exp(-0.011 * t * t * (1.0 - 0.8 * drop));
        col = mix(c, back * 0.7 + lvInk(0.06) * 0.05, mist);
    }
    if (lone < 0.5) col += glow * 0.55;
    // Sparks, torn up out of the seams: they rise, sway and go out.
    for (int k = 0; k < 4; k++) {
        float size = 1.7 * exp2(0.75 * float(k));
        vec2 g = uv * size + vec2(0.35 * sin(uv.y * 2.0 + 0.6 * clock.y + float(k)), -(0.55 + 0.2 * float(k)) * clock.y - 0.3 * clock.z);
        vec2 cell = floor(g);
        vec2 h = lvHash(cell + 31.0 * float(k));
        vec2 at = fract(g) - 0.5 - 0.32 * sin(LV_TAU * h + vec2(0.9, 0.6) * clock.z);
        float on = smoothstep(0.62 - 0.3 * clamp(uSpawn, 0.0, 1.0), 0.75, h.x) * live;
        float born = 0.5 + 0.5 * sin(1.7 * clock.z + LV_TAU * h.y);
        float r2 = dot(at, at);
        col += lvInk(0.10 + 0.12 * h.y) * on * born * (0.20 + 0.35 * highs + 1.1 * hat) * (0.0016 / (r2 + 0.0008)) * smoothstep(0.03, 0.0, r2) * (k == 0 ? 0.7 : 1.1);
    }
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.75 * neonGlow()), 1.0);
}
