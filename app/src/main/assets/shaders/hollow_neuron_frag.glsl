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

// Hollow Neuron: the touch across the gap.
// Two nerve endings reach for each other over a synapse, and each of them is a hand; where a finger should end
// there is a wrist and another, smaller hand, and its fingers end in hands again. One comes down from the cell
// itself, a great folded brain hanging in the dark, the other comes up from where you are. Between them they
// hold a thought: a glass ball with a whole fractal sky inside it.
//
// Music: the hands play it. Every finger has a band (above) or a pair of notes (below) and curls as it sounds, and
// each phrase brings a new gesture. kick - a charge leaves the cell, runs down the arm, out along every finger and on
// through the hands on the fingers; snare - all fingers splay; hats - sparks at the fingertips; build - one
// thing a bar: fists, then the hands turn over and their kids grow, melt into webs, close round the thought, wring
// themselves into a rope; drop - they fly open, lightning stands between them, the
// hands on the hands grow in to a third generation, and the thought swells to fill their reach.
// HOW. A finger is one bent rod (an arc, met in closed form), so its tip and the way it points are known exactly:
// a hand is a palm and five of those, and the next hand is the same function read in the frame of the nearest
// tip. A ball round each tip says when that is needless. The sky, and the one in the ball, is the inversion fold
// p -> |p| / p.p - c.
// The knobs: PULSE "Fingers play" from still hands to wild playing; TEXTURE "Henna" from bare skin to skin written
// all over; FLOW "Boneless" from stiff to fingers that curl and sway like weed; TONE "Skin light" the hues, and from
// matt to lit from inside; BUILD "Hands on hands" from plain fingers to three generations; SPACE "Reach" from hands
// far apart to clasped.
// Morph webs the fingers together; Warp winds the arms; Turbulence makes them tremble.

#define NEURON_KID 0.40

float gPulse;
/** Every finger, five for the upper hand, five for the lower: its curl over its whole length and its splay, as cosines and sines; its root and length; the radius of its bend and the curl. */
vec4 gFing[10];
vec4 gRoot[10];
vec2 gBend[10];
float gSplay;
/** How big the hand on a finger is, a share of its parent; 0 none. */
float gKid;
float gTwirl;
float gWeb;
/** Cosine and sine of each hand's turn about its arm (upper xy, lower zw), and of the twirl from hand to hand. */
vec4 gTurn;
vec2 gTwist;
/** How far each wrist is from the middle; the thought's radius. */
float gAway;
float gBall;
/** The charge: how far down the path it is, and how strong. */
vec2 gCharge;
float gSpark;
/** The drop's opening: 0, then 1 for some bars. */
float gBurst;
/** Bars of build, 0 outside one (neuronClimb). */
float gClimb;
float gNerve;
/** Whether this pixel's ray comes near the upper and the lower hand at all. */
bool gSees[2];
/** What the last read hit. gMat: 0 a hand, 1 the cell, 2 an arm, 3 gold. */
float gMat;
float gWho;
float gLevel;
/** Length along the nerve from the wrist, over all generations; the hand's own frame; on a finger: x across, y share of its length, z which (-1 the palm). */
float gPath;
vec3 gAt;
vec3 gFin;

/**
 * How far the build has climbed: its bars, one after another, each eased in over its first third, so that a
 * tracker's correction later in the bar does not show; it goes on for as long as the build does, and lets go as the drop lands.
 */
float neuronClimb() {
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float state = SND_SECTION_STATE;
    if (abs(state - 2.0) < 0.5) return SND_SECTION_BARS + smoothstep(0.0, 0.36, ph);
    return abs(state - 3.0) < 0.5 ? 5.0 * (1.0 - smoothstep(0.0, 0.4, SND_SECTION_BARS + ph)) : 0.0;
}

void neuronSetup() {
    gPulse = 1.0 + 2.0 * neonKnob(0);
    float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float burst = abs(SND_SECTION_STATE - 3.0) < 0.5 ? smoothstep(0.0, 0.25, bars) * (1.0 - smoothstep(5.0, 9.0, bars)) : 0.0;
    gBurst = burst;
    // Every bar of the build brings something of its own: the hands make fists, turn over with their kids grown,
    // melt into webs, close round the thought, wring themselves into a rope.
    gClimb = neuronClimb();
    vec4 stage = clamp(gClimb - vec4(0.0, 1.0, 2.0, 3.0), 0.0, 1.0);
    float last = clamp(gClimb - 4.0, 0.0, 1.0);
    float wound = 0.75 * stage.x - 0.60 * stage.y + 0.25 * stage.z + 0.25 * stage.w + 0.35 * last;
    gHollowTone += 0.10 * gClimb;
    float soft = clamp(0.5 + neonKnob(2), 0.0, 1.0);
    float curl[10];
    for (int i = 0; i < 10; i++) {
        float n = float(i);
        float f = mod(n, 5.0);
        // The gesture: straight, half shut or curled in, finger by finger, new each phrase.
        float g = hollowPhrase(31.0 + n * 5.0);
        float rest = mix(0.25, 1.35, g * g);
        float play = i < 5 ? sndEq(0.04 + 0.2 * f) * 0.55 : max(sndChroma(f * 2.0), sndChroma(f * 2.0 + 1.0));
        play *= play * gDrive;
        float idle = 0.12 + 0.55 * soft * soft;
        rest += idle * sin(HOLLOW_TAU * (gBeats * 0.125 + hollowPhase(300.0) + 0.13 * f + (i < 5 ? 0.0 : 0.4)));
        rest += play * 0.9 * gPulse + 0.9 * wound;
        curl[i] = clamp(mix(rest, 0.25 + 0.3 * play, burst), 0.06, 2.7) * mix(0.55, 1.2, soft);
    }
    gSplay = 0.75 + 0.55 * burst - 0.35 * wound + 0.35 * gSnareBounce * gPulse;
    for (int i = 0; i < 10; i++) {
        float f = mod(float(i), 5.0);
        bool thumb = f > 3.5;
        float c = curl[i] * (thumb ? 0.6 : 1.0);
        float a = thumb ? 0.62 + 0.35 * gSplay : (0.34 - 0.225 * f) * gSplay;
        float len = thumb ? 0.72 : 0.98 - 0.07 * (f - 1.1) * (f - 1.1);
        gFing[i] = vec4(cos(a), sin(a), cos(c), sin(c));
        gRoot[i] = vec4(thumb ? vec3(-0.30, 0.34, -0.06) : vec3(-0.31 + 0.205 * f, 0.93 - 0.04 * (f - 1.2) * (f - 1.2), 0.0), len);
        gBend[i] = vec2(len / c, c);
    }
    float grown = neonKnob(4) < 0.0 ? 1.0 + 2.0 * neonKnob(4) : 1.0 + 0.55 * neonKnob(4);
    gKid = NEURON_KID * grown * (1.0 + 0.22 * max(burst, stage.y) + 0.05 * gKickBounce * gPulse);
    gTwirl = 0.9 + 0.9 * soft * sin(HOLLOW_TAU * hollowPhase(260.0)) + 0.6 * clamp(uWarp, 0.0, 1.0) + 0.35 * gClimb;
    gTwirl = mix(gTwirl, 0.25, burst);
    gTwist = vec2(cos(gTwirl), sin(gTwirl));
    float ta = HOLLOW_TAU * hollowPhase(150.0);
    vec2 turn = vec2(2.45, 0.55) + 0.18 * vec2(sin(ta), sin(ta + 2.0)) + vec2(1.5, -1.3) * stage.y + vec2(1.2, 1.4) * last;
    // They sway about their arms; flung open at the drop they face the eye.
    turn += mix(0.5 * vec2(sin(HOLLOW_TAU * uCamTravel / 16.0), cos(HOLLOW_TAU * uCamTravel / 16.0)), vec2(0.7, -0.7) * sin(HOLLOW_TAU * uCamTravel / 16.0), burst);
    gTurn = vec4(cos(turn.x), sin(turn.x), cos(turn.y), sin(turn.y));
    gWeb = 0.05 + 0.24 * max(gHollowForm, 0.8 * stage.z * (1.0 - 0.6 * last));
    float breath = sin(HOLLOW_TAU * hollowPhase(400.0));
    gAway = 2.86 + 0.18 * breath - 0.25 * wound - 0.45 * stage.w + 0.30 * burst - 1.1 * neonKnob(5) - 0.10 * gKick * gPulse;
    gBall = 0.36 + 0.04 * breath + 0.05 * wound + 0.20 * stage.w + 0.22 * burst + 0.05 * gThump * gPulse + 0.16 * max(-neonKnob(5), 0.0);
    gCharge = vec2(mix(7.0, -1.5, gKick), smoothstep(0.0, 0.15, gKick) * gPulse);
    gSpark = clamp(0.12 * gClimb + 0.9 * burst + 0.8 * gDrop + 0.5 * gThump * gPulse, 0.0, 1.5);
    gNerve = 1.0 + 1.6 * neonKnob(3);
}

/**
 * One hand, wrist at the origin, fingers up +y, palm toward -z. Leaves the frame of the hand that stands on
 * the finger whose tip is nearest in `kid`, how far that hand's ball is in `near`, and the next one's in `next`.
 * Something `lim` away is known already: a finger farther off than that is only bounded.
 */
float neuronHand(vec3 p, int who, float k, float lim, out vec3 kid, out float near, out float next, out vec3 fin) {
    // The palm: a cushion, narrow at the wrist, with the thumb's mound and the bones of the back.
    vec3 q = p - vec3(0.0, 0.50, 0.0);
    q.x /= 0.74 + 0.30 * smoothstep(-0.5, 0.4, q.y);
    q.z += 0.03 * cos(q.x * 26.0) * smoothstep(0.0, 0.35, q.y) * step(0.0, q.z);
    vec3 b = abs(q) - vec3(0.29, 0.38, 0.015);
    float d = length(max(b, 0.0)) + min(max(b.x, max(b.y, b.z)), 0.0) - 0.125;
    d = hollowSmin(d, length((p - vec3(-0.24, 0.33, -0.09)) * vec3(1.0, 0.75, 1.0)) - 0.17, 0.12) * 0.9;
    d = hollowSmin(d, max(length(p.xz * vec2(0.82, 1.1)) - 0.17, p.y - 0.25), 0.14);
    fin = vec3(0.0, 0.0, -1.0);
    near = 1.0e3;
    next = 1.0e3;
    kid = p;
    for (int i = 0; i < 5; i++) {
        float f = float(i);
        bool thumb = i == 4;
        vec4 root = gRoot[i + 5 * who];
        vec3 e = p - root.xyz;
        // Too far off for the finger or the hand on it to matter here.
        float least = length(e) - root.w - max(0.13, 2.4 * k);
        if (least > min(d, min(lim, 1.0)) + gWeb) {
            next = min(next, least);
            continue;
        }
        vec4 fr = gFing[i + 5 * who];
        vec2 bend = gBend[i + 5 * who];
        e.xy = vec2(fr.x * e.x + fr.y * e.y, -fr.y * e.x + fr.x * e.y);
        // The plane the finger bends in: x ahead, y toward the palm; the bend is a circle's arc.
        vec2 u = vec2(e.y, -e.z);
        vec2 o = vec2(u.x, bend.x - u.y);
        float turn = atan(o.x, o.y);
        vec2 tip = bend.x * vec2(fr.w, 1.0 - fr.z);
        vec2 at = turn <= 0.0 ? vec2(0.0) : turn >= bend.y ? tip : vec2(0.0, bend.x) + vec2(o.x, -o.y) * (bend.x / length(o));
        float share = clamp(turn / bend.y, 0.0, 1.0);
        float r = mix(thumb ? 0.125 : 0.105, 0.068, share);
        // Knuckles, and a soft pad at the end.
        float n1 = (share - 0.42) * 11.0;
        float n2 = (share - 0.74) * 13.0;
        r += 0.014 * exp(-n1 * n1) + 0.010 * exp(-n2 * n2);
        float w = length(vec3(e.x, u - at)) - r;
        if (w < d) fin = vec3(e.x, share, f);
        d = hollowSmin(d, w, gWeb + 0.03);
        // The frame at the tip.
        vec2 h = u - tip;
        vec3 g = vec3(e.x, fr.z * h.x + fr.w * h.y, fr.w * h.x - fr.z * h.y);
        float ball = length(g - vec3(0.0, clamp(g.y, 0.3 * k, 1.4 * k), 0.0)) - 0.95 * k;
        if (ball < near) {
            next = near;
            near = ball;
            kid = g;
        } else {
            next = min(next, ball);
        }
    }
    return d;
}

/** A hand and all the hands on it, p in the wrist's frame. */
float neuronHands(vec3 p, int who, float lim) {
    float all = 1.0e3;
    float s = 1.0;
    float path = 0.0;
    float bound = 1.0e3;
    for (int g = 0; g < 3; g++) {
        vec3 kid;
        vec3 fin;
        float near;
        float next;
        float d = neuronHand(p, who, gKid, min(all, lim) / s, kid, near, next, fin) * s;
        if (d < all) {
            gLevel = float(g);
            gAt = p;
            gFin = fin;
            gPath = path + s * (fin.z < -0.5 ? p.y : 0.93 + 0.95 * fin.y);
        }
        all = hollowSmin(all, d, 0.07 * s);
        if (g == 2 || gKid < 0.03) break;
        // Another finger's hand may be the nearer one: never step past its ball.
        bound = min(bound, max(next * s, 0.0) + 0.03 * s);
        if (near * s > min(all, lim)) {
            bound = min(bound, near * s + 0.02 * s);
            break;
        }
        path += 1.85 * s;
        s *= gKid;
        p = kid / gKid;
        p.y += 0.10;
        p.xz = vec2(gTwist.x * p.x - gTwist.y * p.z, gTwist.y * p.x + gTwist.x * p.z);
    }
    return min(all, bound);
}

/** The cell: a ball folded like a brain, each fold folded again. */
float neuronCell(vec3 p) {
    float r = length(p);
    if (r > 2.6) return r - 2.2;
    vec3 q = p * 3.1;
    float w = 0.0;
    float a = 0.55;
    for (int i = 0; i < 3; i++) {
        q += 0.75 * sin(q.yzx * 1.3 + vec3(0.0, 1.3, 2.6) + 0.10 * gBars);
        // Rounded ridges with a sharp furrow between.
        w += a * abs(sin(q.x + 0.7 * q.y + 0.9 * sin(q.z * 0.8)));
        q = q.zxy * 1.8 + 1.7;
        a *= 0.42;
    }
    gFin.y = w;
    return (r - 1.62 - 0.34 * w - 0.06 * gKickBounce * gPulse) * 0.6;
}

/** From the world to the wrist's frame of the upper (0) or the lower (1) hand. */
vec3 neuronWrist(vec3 p, int who) {
    if (who == 1) p.xy = -p.xy;
    p -= vec3(0.42, gAway, who == 0 ? 0.12 : -0.05);
    p.y = -p.y;
    // Leaning in, and turned about the arm so the upper shows its back, the lower its palm.
    p.xy = mat2(0.985, 0.173, -0.173, 0.985) * p.xy;
    vec2 a = who == 0 ? gTurn.xy : gTurn.zw;
    p.xz = vec2(a.x * p.x - a.y * p.z, a.y * p.x + a.x * p.z);
    return p;
}

const vec3 NEURON_CELL = vec3(1.9, 4.05, 2.7);

float hollowMap(vec3 p) {
    if (gHollowChaos > 0.0) p += gHollowChaos * 0.05 * sin(p.yzx * 6.0 + uTime * HOLLOW_RATE(3000) + vec3(0.0, 2.1, 4.2));
    float d = 1.0e3;
    gMat = 0.0;
    gWho = 0.0;
    for (int who = 0; who < 2; who++) {
        vec3 q = neuronWrist(p, who);
        // The arm comes first: it is cheap, and it leads to the hand.
        float up = -q.y;
        vec3 c = q;
        float sway = 0.10 * up * up * smoothstep(0.0, 0.4, up);
        c.x += who == 0 ? -0.35 * sway : 0.6 * sway * sin(gBeats * 0.3927);
        c.z += who == 0 ? 0.9 * sway : -0.35 * sway;
        float wind = 0.0;
        float arm = -up - 0.12;
        float cuff = arm;
        if (up > -0.45) {
            float round2 = length(c.xz * vec2(0.82, 1.1));
            if (round2 < 0.8 + 0.05 * up) wind = 0.5 + 0.5 * sin(up * 9.0 + atan(c.z, c.x) * 2.0 + 5.0 * gHollowFlow * up);
            arm = max(round2 - 0.165 - 0.045 * up - 0.02 * wind * smoothstep(0.2, 0.8, up), arm + 0.06) * 0.8;
            // A bracelet: three turned rings of gold.
            float ry = q.y + 0.10;
            cuff = (length(vec2(length(q.xz * vec2(0.82, 1.1)) - 0.205, ry - 0.075 * clamp(floor(ry / 0.075 + 0.5), -1.0, 1.0))) - 0.030) * 0.85;
        }
        float ball = gSees[who] ? length(q - vec3(0.0, clamp(q.y, 0.3, 1.5), 0.0)) - 0.95 - 1.1 * gKid : 1.0e3;
        float h = ball > min(0.35, d + 0.05 + 0.25 * gHollowForm) ? ball : neuronHands(q, who, d + 0.05 + 0.25 * gHollowForm);
        if (arm < h) {
            if (arm < d) {
                gMat = 2.0;
                gWho = float(who);
                gPath = -up;
                gAt = c;
                gFin = vec3(0.0, wind, -1.0);
                gLevel = 0.0;
            }
        } else if (h < d) {
            gMat = 0.0;
            gWho = float(who);
        }
        h = hollowSmin(h, arm, 0.08);
        if (cuff < min(h, d)) {
            gMat = 3.0;
            gWho = float(who);
        }
        d = hollowSmin(d, min(h, cuff), 0.02 + 0.25 * gHollowForm);
    }
    vec3 save = gFin;
    float cell = neuronCell(p - NEURON_CELL);
    if (cell < d) {
        gMat = 1.0;
    } else {
        gFin = save;
    }
    return hollowSmin(d, cell, 0.5);
}

float neuronField(vec3 p) {
    float m = 0.0;
    // One map call in a loop, as lib_hollow_march's hollowField: the world, then Life's births while they live.
    for (int i = min(int(uLife), 0); i < 4; i++) {
        if (i > 0 && !growBorn(i - 1)) continue;
        float c = hollowMap(i == 0 ? p : growBirthAt(i - 1, p));
        m = i == 0 ? c : min(m, growBirthDist(c));
    }
    return m;
}

/** The inversion fold's sky: threads and knots of light, x the threads, y the knots, z a hue. */
vec3 neuronSky(vec3 p, float c, int n) {
    float last = 0.0;
    vec3 sum = vec3(0.0);
    for (int i = 0; i < n; i++) {
        p = abs(p) / clamp(dot(p, p), 0.06, 40.0) - c;
        float m = length(p);
        vec3 b = abs(p);
        float l = min(b.x, min(b.y, b.z)) * (14.0 + 5.6 * float(i));
        float k = 7.0 * (m - last);
        sum += vec3(1.0, 1.0, float(i)) / (1.0 + vec3(k * k, l * l, 9.0 * m * m) * vec3(1.6, 1.6, 1.0));
        last = m;
    }
    return sum / float(n);
}

vec3 neuronBeyond(vec3 rd) {
    float drift = HOLLOW_TAU * hollowPhase(40.0);
    vec3 s = neuronSky(rd * 0.9 + vec3(0.35 + 0.05 * sin(drift), 0.62, 0.05 * cos(drift)), 0.62 + 0.05 * gTension - 0.13 * gBurst + 0.035 * gClimb * exp(-0.04 * gClimb), 7);
    vec3 col = mix(hollowCol(gHollowTone + 0.62) * 0.05, hollowCol(gHollowTone + 0.8) * 0.16, 0.5 + 0.5 * rd.y);
    col += hollowCol(gHollowTone + 0.45 + 0.35 * s.z) * s.x * s.x * 1.5;
    col += hollowCol(gHollowTone + 0.95 + 0.5 * s.z) * s.y * s.y * (1.2 + 1.2 * gKick * gPulse);
    return col * (0.62 + 0.5 * gBurst);
}

/** The henna: a rosette on the palm and the back, bands and chevrons round the fingers. 0..1, 1 on a line. */
float neuronHenna(vec3 at, vec3 fin, float px) {
    float w = 0.10 + 2.5 * px;
    if (fin.z > -0.5) {
        float v = fin.y * 9.0 + abs(fin.x) * 7.0;
        float cell = floor(v);
        float f = fract(v) - 0.5;
        float band = smoothstep(w + 0.05, 0.05, abs(f));
        float dots = smoothstep(0.35 + 2.0 * px, 0.25, length(vec2(f * 2.4, (abs(fin.x) - 0.035) * 26.0)));
        return mod(cell, 3.0) < 0.5 ? dots : mod(cell, 3.0) < 1.5 ? band : max(band, smoothstep(w, 0.0, abs(abs(f) - 0.3)));
    }
    vec2 q = at.xy - vec2(0.02, 0.56);
    float r = length(q);
    float a = r > 1.0e-3 ? atan(q.y, q.x) : 0.0;
    float line = 0.0;
    // Petals within petals, each ring twice as many.
    float n = 4.0;
    for (int i = 0; i < 3; i++) {
        float ri = 0.07 + 0.105 * float(i);
        float p = abs(sin(a * n * 0.5 + float(i) * 0.8));
        line = max(line, smoothstep(w * 0.10, 0.0, abs(r - ri - 0.055 * sqrt(p))));
        line = max(line, smoothstep(w * 0.08, 0.0, abs(r - ri)));
        n *= 2.0;
    }
    float lace = abs(fract(q.y * 9.0 + 0.6 * abs(sin(q.x * 14.0))) - 0.5);
    return max(line, smoothstep(w, 0.02, lace) * smoothstep(0.38, 0.42, r));
}

/** The light a crooked thread from a to b throws on the ray, in front of `far`. */
float neuronBolt(vec3 ro, vec3 rd, vec3 a, vec3 b, float far, float salt) {
    // The nearest points of the ray and the straight segment, then the thread's own wander there.
    vec3 u = b - a;
    vec3 w = ro - a;
    float ub = dot(u, rd);
    float uu = dot(u, u);
    float den = max(uu - ub * ub, 1.0e-4);
    float h = clamp((dot(u, w) - ub * dot(rd, w)) / den, 0.0, 1.0);
    float tick = floor(gBeats * 8.0) + salt * 7.0;
    float wild = 0.0;
    float amp = 0.16;
    float fr = 3.0;
    for (int i = 0; i < 4; i++) {
        float x = h * fr + salt;
        float k = floor(x);
        wild += amp * (mix(hollowHash(k + tick), hollowHash(k + 1.0 + tick), fract(x)) - 0.5);
        amp *= 0.55;
        fr *= 2.3;
    }
    vec3 q = a + u * h + vec3(wild, 0.3 * wild, -wild) * 4.0 * h * (1.0 - h) * 1.6;
    float t = dot(q - ro, rd);
    if (t > far + 0.1) return 0.0;
    float d = length(ro + rd * t - q);
    return 0.0022 / (0.0012 + d * d) * 0.05 + exp(-d * 90.0);
}

void main() {
    vec2 uv = view();
    hollowSetup();
    neuronSetup();
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    ro = hollowEye(ro);
    // The eye leans round the thought.
    float a = HOLLOW_TAU * uCamTravel / 64.0;
    // Everything floats: the eye swings round it, over and under, and rolls, and the build draws it in.
    float yaw = 0.85 * sin(4.0 * a) + 0.35 * (hollowPhrase(11.0) - 0.5) + 0.12 * gPan;
    float pitch = 0.40 * cos(4.0 * a);
    float roll = 0.42 * sin(3.0 * a - 0.9) + 0.10 * gClimb;
    float back = 5.0 - 0.7 * cos(3.0 * a + 1.0) - 1.5 * (1.0 - exp(-0.28 * gClimb)) + 0.4 * gDrop - 0.2 * gKick * gPulse;
    rd.xy = hollowRot(roll) * rd.xy;
    ro = vec3(ro.xy * 0.4, -back);
    ro.yz = hollowRot(pitch) * ro.yz;
    rd.yz = hollowRot(pitch) * rd.yz;
    ro.xz = hollowRot(yaw) * ro.xz;
    rd.xz = hollowRot(yaw) * rd.xz;
    gEye = ro;

    // A hand the ray passes well clear of is left out of the whole march (births move things: then none is).
    for (int who = 0; who < 2; who++) {
        vec3 o = neuronWrist(ro, who);
        vec3 v = neuronWrist(ro + rd, who) - o;
        vec3 w = o - vec3(0.0, 0.3, 0.0);
        float h = clamp((w.y - v.y * dot(v, w)) / max(1.0 - v.y * v.y, 1.0e-4), 0.0, 1.2);
        w.y -= h;
        w -= v * min(dot(w, v), 0.0);
        gSees[who] = uLife > 0.0 || length(w) < 1.05 + 1.1 * gKid + 0.3 * gHollowForm + 0.1 * gHollowChaos;
    }
    float n = HOLLOW_STEPS;
    float t = 1.8 + 0.05 * hollowDither();
    bool hit = false;
    float far = 13.0;
    float skim = 0.0;
    for (int i = 0; i < HOLLOW_MAX_STEPS; i++) {
        if (float(i) >= n || t > far) break;
        float d = neuronField(ro + rd * t);
        // Finer than half a pixel is work nobody sees.
        if (d < t * max(0.0014, 1.0 / (uResolution.y * uCamFocal))) {
            hit = true;
            break;
        }
        skim += 0.02 * exp(-9.0 * d);
        t += d * 0.9;
    }
    if (!hit) t = far;
    // The thought, a glass ball in front of whatever is behind it.
    float tb = -dot(ro, rd);
    float hb = gBall * gBall - dot(ro, ro) + tb * tb;
    float ballT = hb > 0.0 ? tb - sqrt(hb) : 1.0e3;
    vec3 warm = mix(vec3(1.0, 0.86, 0.62), hollowCol(gHollowTone + 0.05), 0.35);
    vec3 beyond = neuronBeyond(rd);
    vec3 col = beyond;
    if (hit) {
        vec3 p = ro + rd * t;
        float mat = gMat;
        float who = gWho;
        float level = gLevel;
        float path = gPath;
        vec3 at = gAt;
        vec3 fin = gFin;
        // The normal's four reads and the occlusion's one, in a loop the compiler cannot unroll.
        vec2 e = vec2(1.0, -1.0) * 0.0012 * t;
        vec3 g = vec3(0.0);
        vec3 nor = -rd;
        float occ = 1.0;
        for (int i = min(int(uLife), 0); i < 5; i++) {
            if (i == 4 && dot(g, g) > 1.0e-18) nor = normalize(g);
            vec3 k = i == 0 ? e.xyy : i == 1 ? e.yyx : i == 2 ? e.yxy : i == 3 ? e.xxx : nor * 0.13;
            float d = neuronField(p + k);
            if (i < 4) g += k * d;
            else occ = 0.3 + 0.7 * clamp(d / 0.13, 0.0, 1.0);
        }
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 2.5);
        float grow = level < 0.5 ? 1.0 : level < 1.5 ? gKid : gKid * gKid;
        float px = t / (uResolution.y * 0.5 * uCamFocal) / max(grow, 0.02);
        float hue = gHollowTone + 0.46 * who + 0.17 * level + 0.05 * path;
        vec3 skin = hollowCol(hue);
        vec3 ink = hollowCol(hue + 0.5);
        vec3 base = skin * 0.75;
        vec3 glow = vec3(0.0);
        float gloss = 0.5;
        // The charge on its way out.
        float wave = path - gCharge.x;
        float charge = exp(-2.2 * wave * wave) * gCharge.y;
        if (mat < 0.5) {
            float henna = neuronHenna(at, fin, px * 0.6) * smoothstep(0.05, 0.02, px);
            float written = clamp(0.75 + 1.5 * neonKnob(1), 0.0, 1.5);
            // Past the drawing, a net of scales fills what skin is left.
            vec2 sc = fin.z > -0.5 ? vec2(fin.x * 26.0, fin.y * 15.0) : at.xy * 15.0;
            sc.x += 0.5 * mod(floor(sc.y), 2.0);
            float arcs = abs(length(vec2(fract(sc.x) - 0.5, fract(sc.y))) - 0.56);
            henna = max(henna, smoothstep(0.10 + 14.0 * px, 0.04, arcs) * smoothstep(0.03, 0.012, px) * smoothstep(0.8, 1.4, written));
            base = mix(base, mix(skin, vec3(1.0), 0.35), smoothstep(0.7, 1.0, fin.y) * step(-0.5, fin.z) * 0.6);
            base = mix(base, ink * 0.55, henna * min(written, 1.0));
            glow = ink * henna * (0.30 * min(written, 1.0) + 0.5 * max(written - 0.75, 0.0) + 1.6 * charge);
            // The nerve down the middle of each finger.
            float nerve = fin.z < -0.5 ? 0.0 : exp(-fin.x * fin.x * 900.0);
            glow += warm * nerve * (0.06 + 1.5 * charge) * gNerve;
            glow += warm * smoothstep(0.9, 1.0, fin.y) * step(-0.5, fin.z) * (0.15 + 1.2 * gHat * gPulse);
        } else if (mat < 1.5) {
            // The cell: ridges pale, furrows lit from within.
            float w = fin.y;
            base = mix(hollowCol(gHollowTone + 0.70), hollowCol(gHollowTone + 0.95), smoothstep(0.1, 0.6, w));
            glow = hollowCol(gHollowTone + 0.55 + 0.6 * w) * smoothstep(0.30, 0.02, w) * (0.9 + 1.8 * gKick * gPulse);
            occ *= 0.4 + smoothstep(0.0, 0.4, w);
        } else if (mat < 2.5) {
            base = mix(skin * 0.7, ink * 0.6, smoothstep(0.35, 0.65, fin.y));
            glow = ink * smoothstep(0.15, 0.0, fin.y) * 0.35 + warm * charge * 0.9 * gNerve;
        } else {
            base = vec3(1.0, 0.72, 0.28);
            gloss = 2.0;
        }
        vec3 key = normalize(vec3(-0.6, 0.55, -0.6));
        float dif = clamp(dot(nor, key) * 0.75 + 0.25, 0.0, 1.0);
        vec3 toBall = -p;
        float bl = length(toBall);
        float lamp = clamp(dot(nor, toBall / bl) * 0.6 + 0.4, 0.0, 1.0) * (0.35 + 1.2 * gBall + 0.6 * gSpark) / (0.25 + bl * bl);
        // Thin flesh lets the light behind it through.
        float thin = pow(clamp(dot(rd, toBall / bl), 0.0, 1.0), 3.0) * rim;
        col = base * (0.13 + 0.62 * dif * dif + 2.0 * lamp * warm) * occ;
        col += skin * skin * (thin * 1.2 + 0.22 * max(gNerve - 1.0, 0.0)) * (0.5 + occ);
        vec3 film = 0.5 + 0.5 * cos(HOLLOW_TAU * (vec3(0.0, 0.33, 0.67) + ndv + 0.4 * who));
        col += mix(hollowCol(hue + 0.35), film, 0.5) * rim * 0.75 * occ;
        vec3 ref = reflect(rd, nor);
        float spec = pow(clamp(dot(ref, key), 0.0, 1.0), 36.0) + 0.6 * smoothstep(0.55, 0.75, ref.y) * smoothstep(0.95, 0.8, ref.y);
        col += vec3(1.0, 0.95, 0.9) * spec * 0.35 * gloss * occ;
        if (mat > 2.5) col += base * neuronBeyond(ref) * 2.0;
        col += glow * gHollowGlow;
        col = mix(col, beyond, 1.0 - exp(-0.004 * max(t - 5.0, 0.0) * t));
    }
    col += hollowCol(gHollowTone + 0.3) * skim * 0.25;
    // The thought: a sky of its own, bent by the glass.
    if (ballT < t) {
        vec3 bn = (ro + rd * ballT) / gBall;
        float ndv = clamp(dot(bn, -rd), 0.0, 1.0);
        vec3 in3 = refract(rd, bn, 0.72);
        vec3 far3 = bn - 2.0 * dot(bn, in3) * in3;
        vec3 sum = vec3(0.0);
        float spin = HOLLOW_TAU * hollowPhase(600.0);
        for (int i = 0; i < 3; i++) {
            vec3 q = mix(bn, far3, 0.12 + 0.28 * float(i));
            q.xz = hollowRot(spin) * q.xz;
            vec3 s = neuronSky(q * 0.8 + vec3(0.1, 0.35, 0.2), 0.72 + 0.10 * gTension + 0.04 * gKickBounce, 5);
            sum += hollowCol(gHollowTone + 0.2 * float(i) + 0.7 * s.z) * (s.x * s.x * 1.6 + s.y * s.y * 2.0);
        }
        float rim = pow(1.0 - ndv, 3.0);
        vec3 glass = sum * sum * 1.1 + warm * 0.6 * exp(-14.0 * (1.0 - ndv)) * (0.2 + gSpark);
        glass += neuronBeyond(reflect(rd, bn)) * (0.15 + rim) + hollowCol(gHollowTone + 0.4 + ndv) * rim * 0.8;
        glass += pow(clamp(dot(reflect(rd, bn), normalize(vec3(-0.6, 0.6, -0.5))), 0.0, 1.0), 60.0) * 1.5;
        col = mix(col * 0.3, glass, smoothstep(0.0, 0.12, ndv));
        t = ballT;
    }
    float nb = length(cross(ro, rd));
    col += warm * (0.010 + 0.020 * gSpark) / (0.03 + nb * nb) * smoothstep(-0.2, 0.2, t - tb + gBall + 0.05);
    // Lightning between the two hands, across the thought.
    if (gSpark > 0.3) {
        float power = smoothstep(0.3, 1.0, gSpark);
        for (int i = 0; i < 3; i++) {
            float f = float(i);
            vec3 at = vec3(0.55 * sin(f * 2.3 + gBeats), 0.85 + 0.25 * f * 0.5, 0.3 * cos(f * 1.7));
            col += mix(warm, hollowCol(gHollowTone + 0.5 + 0.2 * f), 0.5) * neuronBolt(ro, rd, at, vec3(-at.x * 0.7, -at.y, -at.z), t, f * 3.1 + 1.0) * power * 3.2;
        }
    }
    // The grade doubles the finished picture at full Intensity: step back first, so the colours burn and do not bleach.
    fragColor = hollowFinish(col, 0.95 / (1.0 + 0.6 * max(uIntensity - 1.0, 0.0)));
}
