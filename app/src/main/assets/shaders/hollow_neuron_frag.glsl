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

// Hollow Neuron: the gap, and what crosses it.
// FRACTAL: a braid of braids. A cable is three cables wound round each other, each of those three again, and those
// three once more: twenty-seven threads. Where two cables meet across a synapse they come undone, level by level, and
// the threads belly out into a cage, a lantern, a spindle, a knot, round a thought: a glass ball with a sky of
// its own in it. Everything stands in a tide of oil and light that bends round the cables.
//
// Music: kick - a charge runs down both cables to the gap, out along every thread, and the arcs jump; snare - the cage
// swells and springs back; hats - sparks at the open ends; notes - each brings its own three threads to light; mids wind the
// threads tighter; the ring round the thought is the spectrum itself; each phrase is another way of coming undone.
// build - one thing a bar: the cables wind tight, every strand opens a cage of its own, the threads swell and run
// together, the gap closes and the thought grows, the whole flattens to a spinning knot; drop - it is flung open to a
// great globe of threads that run from pole to pole.
// HOW. A strand is found by turning space with the winding and folding it by three, so twenty-seven threads cost three
// short steps; both cables are one read. The skies are the inversion fold p -> |p| / p.p - c.
// The knobs: PULSE "Firing" how hard the music drives charge, arcs and cage; TEXTURE "Fine threads" from smooth
// cables to threads scored and beaded all over; FLOW "Winding" from straight strands to tight braids; TONE "Inner light"
// the hues, and from matt to lit from inside; BUILD "Unravel" from two closed cables to cages within cages; SPACE
// "Lantern" from a thin spindle to a globe that fills the frame.
// Morph melts the threads together; Warp winds the cables; Turbulence makes them tremble.

float gPulse;
/** How wide the cage is and how far along the cable it reaches; the same for the strands' own cages. */
vec2 gCage;
vec2 gSub;
/** Turns of the three windings: radians a unit, and where they stand. */
vec3 gWind;
vec3 gSpin;
/** Half the gap between the two ends; a thread's radius. */
float gGap;
float gThread;
float gBall;
/** The charge: how far from the gap it is, and how strong. */
vec2 gCharge;
float gSpark;
/** The drop's opening: 0, then 1 for some bars. */
float gBurst;
/** Bars of build, 0 outside one (neuronClimb). */
float gClimb;
float gNerve;
float gNotes[12];
/** What the last read hit: which of the nine strands, how far from the gap, the thread's own frame. */
float gStrand;
float gPath;
vec3 gAt;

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
    for (int i = 0; i < 12; i++) gNotes[i] = sndChroma(float(i)) * gDrive;
    float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float burst = abs(SND_SECTION_STATE - 3.0) < 0.5 ? smoothstep(0.0, 0.3, bars) * (1.0 - smoothstep(6.0, 11.0, bars)) : 0.0;
    gBurst = burst;
    gClimb = neuronClimb();
    vec4 stage = clamp(gClimb - vec4(0.0, 1.0, 2.0, 3.0), 0.0, 1.0);
    float last = clamp(gClimb - 4.0, 0.0, 1.0);
    gHollowTone += 0.10 * gClimb;
    float turn = HOLLOW_TAU * uCamTravel / 16.0;
    float breath = sin(HOLLOW_TAU * hollowPhase(400.0));
    // Each phrase comes undone its own way: a wide flat cage or a long spindle, strands close or flung apart.
    float wide = hollowPhrase(31.0);
    float apart = hollowPhrase(37.0);
    float open = neonKnob(4) * 2.0;
    float space = neonKnob(5) * 2.0;
    gCage = vec2(mix(0.85, 1.30, wide), mix(1.65, 1.0, wide));
    gCage *= vec2(1.0 - 0.45 * stage.x + 0.40 * stage.y + 0.30 * last, 1.0 + 0.10 * stage.y - 0.45 * last);
    gCage = mix(gCage, vec2(1.70, 1.85), burst);
    gCage.x *= (1.0 + 0.10 * breath + 0.16 * gSnareBounce * gPulse) * (1.0 + 0.55 * space) * (1.0 + 0.75 * min(open, 0.0));
    gCage.y *= 1.0 + 0.3 * space;
    gSub = vec2(mix(0.16, 0.34, apart) + 0.22 * stage.y - 0.10 * stage.w + 0.24 * burst + 0.05 * gKickBounce * gPulse, 1.05 + 0.3 * sin(turn));
    gSub.x *= (1.0 + 0.8 * max(open, 0.0)) * (1.0 + 0.9 * min(open, 0.0));
    float wring = 1.0 + 0.9 * neonKnob(2) * 2.0;
    gWind = vec3(0.55 + 0.35 * stage.x - 0.55 * stage.w + 0.75 * last + 0.35 * burst + 0.5 * clamp(uWarp, 0.0, 1.0), 1.5 + 0.35 * sndShaped(SND_MIDDLE) * gDrive * gPulse, 3.2) * wring;
    gSpin = vec3(0.5 * turn + 0.5 * gClimb, -turn - 0.35 * gKickBounce * gPulse, 2.0 * turn);
    gGap = clamp(0.34 + 0.10 * sin(turn + 1.0) - 0.16 * gThump * gPulse - 0.5 * stage.w - 0.9 * burst + 0.25 * max(-open, 0.0), -0.2, 1.0);
    gThread = 0.034 + 0.030 * stage.z - 0.012 * last + 0.045 * gHollowForm;
    gBall = 0.34 + 0.03 * breath + 0.20 * stage.w - 0.12 * last + 0.26 * burst + 0.05 * gThump * gPulse;
    gCharge = vec2(mix(-0.4, 5.0, gKick), smoothstep(0.0, 0.15, gKick) * gPulse);
    gSpark = clamp(0.12 * gClimb + 0.9 * burst + 0.8 * gDrop + 0.5 * gThump * gPulse, 0.0, 1.5);
    gNerve = 1.0 + 1.6 * neonKnob(3);
}

/** Folds the plane by three about the axis: the strand is then the one along +x. Which of the three it was goes to `id`. */
vec2 neuronThree(vec2 q, float a, inout float id) {
    float c = cos(a);
    float s = sin(a);
    q = vec2(c * q.x - s * q.y, s * q.x + c * q.y);
    float up = step(0.0, q.y);
    q.y = abs(q.y);
    float past = dot(q, vec2(0.8660254, -0.5));
    // Past sixty degrees it is a neighbour's.
    float over = step(past, 0.0) * step(q.x, 0.5 * length(q));
    id = id * 3.0 + over * (1.0 + up);
    return over > 0.5 ? vec2(-0.5 * q.x + 0.8660254 * q.y, 0.8660254 * q.x + 0.5 * q.y) : q;
}

float hollowMap(vec3 p) {
    if (gHollowChaos > 0.0) p += gHollowChaos * 0.05 * sin(p.yzx * 6.0 + uTime * HOLLOW_RATE(3000) + vec3(0.0, 2.1, 4.2));
    float y = p.y;
    float a = abs(y);
    // The cables hang in long bends, straight only at the gap.
    float bend = smoothstep(0.8, 3.6, a) * (1.0 - 0.7 * gBurst);
    p.x -= bend * (0.55 * sin(0.75 * y + 0.4) + 0.30 * y * 0.5);
    p.z -= bend * 0.50 * cos(0.65 * y + 0.7853982 * 0.25 * gBeats);
    // How far undone: 1 about the gap, 0 down the cable.
    float u = a / gCage.y;
    u *= u * (1.0 - 0.2 * gBurst);
    float f = 1.0 / (1.0 + u * u);
    // The globe of the drop closes at its poles.
    float r1 = 0.13 + gCage.x * mix(f, 1.0 - min(u, 1.0), gBurst);
    float v = a / gSub.y - 0.55 * (1.0 - gBurst);
    v *= v;
    float g = 1.0 / (1.0 + v * v * 1.5);
    float r2 = 0.062 + gSub.x * g;
    float r3 = 0.030 + 0.30 * gSub.x * g;
    float far = length(p.xz);
    gStrand = 0.0;
    gPath = a;
    // Well outside, or well inside the cage, only its hull is read.
    float hull = abs(far - r1) - r2 - r3 - gThread - 0.05;
    // How much faster than a straight rod's the distance to a strand can change: it winds, and it swells.
    vec3 fast = vec3(r1 * gWind.x, 1.4 * gCage.x / gCage.y * min(2.0 * u, 1.0) * mix(4.0 * f * (1.0 - f) + 0.1, 1.0, gBurst), r2 * gWind.y);
    float sure = inversesqrt(1.0 + dot(fast, fast));
    if (hull > 0.35) return hull * max(sure, 0.5);
    vec2 q = p.xz;
    float id = 0.0;
    q = neuronThree(q, gWind.x * y + gSpin.x, id);
    q.x -= r1;
    q = neuronThree(q, gWind.y * y + gSpin.y, id);
    q.x -= r2;
    q = neuronThree(q, gWind.z * y + gSpin.z, id);
    q.x -= r3;
    // The threads end at the gap, each a little sooner or later than the next.
    float end = gGap * (1.0 + 0.45 * sin(id * 2.4)) - a;
    // Drawn out to a point there.
    float w = gThread * (1.0 + 0.5 * f) * (0.22 + 0.78 * smoothstep(0.0, 0.75, -end));
    float d = hollowSmax(length(q) - w, end, 0.03);
    gStrand = id;
    gAt = vec3(q, end);
    return d * 0.95 * sure;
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

/**
 * What fills the dark: broad bands of oil and light, warped by themselves, that bend round the cables and the
 * thought and take their time from the beat. `ring` 0..1 how near the ray comes to one of them. rgb.
 */
vec3 neuronTide(vec3 rd, float ring) {
    vec3 q = rd * 2.1;
    float drift = HOLLOW_TAU * hollowPhase(180.0);
    vec3 o = vec3(drift, 0.19634954 * gBeats, 2.1 + 0.35 * gBars);
    float wild = 0.70 + 0.05 * min(gClimb, 6.0) + 0.15 * gBurst + 0.08 * gKickBounce * gPulse;
    for (int i = 0; i < 4; i++) {
        q += wild * sin(q.yzx * 1.5 + o);
        q = q * 1.2 + 0.3;
        o = o.yzx + 1.7;
        wild *= 0.8;
    }
    float w = 0.24 * (q.x + q.y + q.z) + 1.5 * ring - 0.125 * gBeats - 0.2 * gClimb;
    float s = sin(HOLLOW_TAU * 0.5 * w);
    float c = cos(HOLLOW_TAU * w);
    vec3 col = hollowCol(gHollowTone + 0.62 + 0.24 * s + 0.0625 * gBars);
    col = col * mix(col, vec3(1.0), 0.25) * (0.55 + 0.45 * c);
    col += hollowCol(gHollowTone + 0.15 + 0.2 * s) * smoothstep(0.55, 1.0, sin(HOLLOW_TAU * 1.5 * w + q.x)) * 0.55;
    col += 0.10 * cos(HOLLOW_TAU * (2.0 * w + vec3(0.0, 0.33, 0.67)));
    // Fine contours, as on a map.
    float f = abs(fract(4.0 * w) - 0.5) * 2.0;
    return max(col, 0.0) * (0.55 + 0.45 * smoothstep(0.05, 0.40, f));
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
    // Everything floats: the eye swings round the thought, over and under, and rolls, and the build draws it in.
    float a = HOLLOW_TAU * uCamTravel / 64.0;
    float yaw = 0.85 * sin(4.0 * a) + 0.35 * (hollowPhrase(11.0) - 0.5) + 0.12 * gPan;
    float pitch = 0.55 * cos(4.0 * a);
    float roll = 0.5 + 0.45 * sin(3.0 * a - 0.9) + 0.14 * gClimb;
    float back = 4.6 - 0.6 * cos(3.0 * a + 1.0) - 1.3 * (1.0 - exp(-0.28 * gClimb)) + 0.4 * gDrop - 0.2 * gKick * gPulse;
    rd.xy = hollowRot(roll) * rd.xy;
    ro = vec3(ro.xy * 0.4, -back);
    ro.yz = hollowRot(pitch) * ro.yz;
    rd.yz = hollowRot(pitch) * rd.yz;
    ro.xz = hollowRot(yaw) * ro.xz;
    rd.xz = hollowRot(yaw) * rd.xz;
    gEye = ro;

    float n = HOLLOW_STEPS;
    float t = max(back - 3.2, 0.3) + 0.05 * hollowDither();
    bool hit = false;
    float far = 11.0;
    float skim = 0.0;
    for (int i = 0; i < HOLLOW_MAX_STEPS; i++) {
        if (float(i) >= n || t > far) break;
        float d = neuronField(ro + rd * t);
        // Finer than half a pixel is work nobody sees.
        if (d < t * max(0.0014, 1.0 / (uResolution.y * uCamFocal))) {
            hit = true;
            break;
        }
        skim += 0.010 * exp(-16.0 * d) * (0.35 + 1.6 * gCharge.y * exp(-3.0 * (gPath - gCharge.x) * (gPath - gCharge.x)));
        t += d;
    }
    if (!hit) t = far;
    // The thought, a glass ball in front of whatever is behind it.
    float tb = -dot(ro, rd);
    float hb = gBall * gBall - dot(ro, ro) + tb * tb;
    float ballT = hb > 0.0 ? tb - sqrt(hb) : 1.0e3;
    vec3 warm = mix(vec3(1.0, 0.86, 0.62), hollowCol(gHollowTone + 0.05), 0.35);
    // The tide rings the thought and the line of the cables.
    vec3 axis = cross(vec3(0.0, 1.0, 0.0), rd);
    float line = abs(dot(ro, axis)) / max(length(axis), 0.05);
    float nb = length(cross(ro, rd));
    vec3 tide = neuronTide(rd, 0.50 * exp(-0.8 * line) + 0.75 * exp(-0.9 * nb));
    vec3 beyond = neuronBeyond(rd) * (0.5 + tide) + tide * (0.26 + 0.08 * gThump * gPulse + 0.06 * gBurst);
    vec3 col = beyond;
    if (hit) {
        vec3 p = ro + rd * t;
        float strand = gStrand;
        float path = gPath;
        vec3 at = gAt;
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
            else occ = 0.3 + 0.7 * clamp(d / 0.09, 0.0, 1.0);
        }
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 2.5);
        float px = t / (uResolution.y * 0.5 * uCamFocal);
        // The big strand sets the hue, the smaller ones step off it; and the tide's colours run on over all of them.
        float big = floor(strand / 9.0);
        float mid = mod(floor(strand / 3.0), 3.0);
        float hue = gHollowTone + 0.24 * big + 0.09 * mid + 0.10 * path - 0.0625 * gBeats;
        vec3 skin = hollowCol(hue);
        vec3 ink = hollowCol(hue + 0.5);
        float note = gNotes[int(mod(strand, 12.0))];
        float wave = path - gCharge.x;
        float charge = exp(-3.0 * wave * wave) * gCharge.y;
        // Scored round and beaded, finer than the thread itself.
        float ang = atan(at.y, at.x);
        float written = clamp(0.7 + 1.4 * neonKnob(1), 0.0, 1.4);
        float turns = path * 14.0 + ang * 0.31830989 + 0.25 * gBeats;
        float score = smoothstep(0.26 + 14.0 * px, 0.10, abs(fract(turns) - 0.5)) * smoothstep(0.05, 0.015, px);
        float bead = smoothstep(0.24, 0.12, length(vec2(fract(turns * 0.5) - 0.5, sin(ang * 2.0) * 0.4)));
        vec3 base = mix(skin * skin * 0.85, ink * ink * 0.6, score * min(written, 1.0));
        vec3 glow = ink * score * written * (0.07 + 0.7 * charge) + warm * bead * score * max(written - 0.6, 0.0) * 0.8;
        glow += skin * (note * note * 0.55 + 0.07) * gNerve;
        glow += mix(warm, skin, 0.6) * charge * 0.45 * gNerve;
        glow += mix(warm, ink, 0.5) * smoothstep(-0.12, 0.0, at.z) * (0.35 + 1.3 * gHat * gPulse + 0.5 * gSpark);
        vec3 key = normalize(vec3(-0.6, 0.55, -0.6));
        float dif = clamp(dot(nor, key) * 0.75 + 0.25, 0.0, 1.0);
        float bl = length(p);
        float lamp = clamp(dot(nor, -p / bl) * 0.6 + 0.4, 0.0, 1.0) * (0.25 + 0.7 * gBall + 0.25 * gSpark) / (0.35 + bl * bl);
        col = base * (0.10 + 0.55 * dif * dif + 1.2 * lamp * warm) * occ;
        vec3 film = 0.5 + 0.5 * cos(HOLLOW_TAU * (vec3(0.0, 0.33, 0.67) + ndv + 0.3 * big));
        col += mix(hollowCol(hue + 0.35), film, 0.5) * rim * 0.7 * occ;
        col += vec3(1.0, 0.95, 0.9) * pow(clamp(dot(reflect(rd, nor), key), 0.0, 1.0), 36.0) * 0.4 * occ;
        // The edge of the thread is made of what flows behind it.
        col = mix(col, tide * 0.7, 0.55 * smoothstep(0.40, 0.05, ndv));
        col += glow * gHollowGlow;
        col = mix(col, beyond, 1.0 - exp(-0.010 * max(t - 4.0, 0.0) * t));
    }
    col += mix(warm, hollowCol(gHollowTone + 0.3), 0.5) * skim;
    // The spectrum, a living ring round the thought.
    float tr = -ro.y / (abs(rd.y) > 1.0e-3 ? rd.y : 1.0e-3);
    if (tr > 0.0 && tr < t && tr < 12.0) {
        vec2 c = (ro + rd * tr).xz;
        float r = length(c);
        float ang = abs(atan(c.y, c.x)) / 3.1415927;
        float amp = sndSpectrum(0.02 + 0.55 * ang) * gDrive;
        float px = tr / (uResolution.y * 0.5 * uCamFocal) / max(abs(rd.y), 0.08);
        float off = abs(r - (gBall + 0.22 + 0.55 * amp));
        col += hollowCol(gHollowTone + 0.1 + 0.8 * ang) * (exp(-off / (0.012 + px)) * 1.3 + 0.10 * exp(-9.0 * off)) * (0.35 + 1.1 * amp) * step(ballT > tr ? 0.0 : 2.0, 1.0);
    }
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
        vec3 glass = sum * sum * 1.1 + warm * 0.45 * exp(-14.0 * (1.0 - ndv)) * (0.2 + gSpark);
        glass += tide * (0.15 + rim) + hollowCol(gHollowTone + 0.4 + ndv) * rim * 0.8;
        glass += pow(clamp(dot(reflect(rd, bn), normalize(vec3(-0.6, 0.6, -0.5))), 0.0, 1.0), 60.0) * 1.5;
        col = mix(col * 0.3, glass, smoothstep(0.0, 0.12, ndv));
        t = ballT;
    }
    col += warm * (0.006 + 0.014 * gSpark) / (0.03 + nb * nb) * smoothstep(-0.2, 0.2, t - tb + gBall + 0.05);
    // Arcs from end to end, across the thought.
    if (gSpark > 0.3) {
        float power = smoothstep(0.3, 1.0, gSpark);
        for (int i = 0; i < 3; i++) {
            float f = float(i);
            float an = f * 2.1 + 0.7853982 * floor(gBeats * 2.0);
            vec3 at = vec3(0.8 * gCage.x * cos(an), max(gGap, 0.0) + 0.12, 0.8 * gCage.x * sin(an));
            col += mix(warm, hollowCol(gHollowTone + 0.5 + 0.2 * f), 0.5) * neuronBolt(ro, rd, at, vec3(at.x * 0.6 - at.z * 0.8, -at.y, at.z * 0.6 + at.x * 0.8), t, f * 3.1 + 1.0) * power * 2.4;
        }
    }
    // The grade doubles the finished picture at full Intensity: step back first, so the colours burn and do not bleach.
    fragColor = hollowFinish(col, 0.95 / (1.0 + 2.0 * max(uIntensity - 1.0, 0.0)));
}
