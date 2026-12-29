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

// Fold Onion: tori inside tori, every one of them woven of rings, and every ring linked through all the others.
//
// Fractal family: the Hopf fibration, with a rope of ropes for each of its fibres. The round space of four dimensions
// (z1, z2) is filled with circles, one to each point of a ball; circles of latitude on the ball are the tori. So what
// is really drawn is dots on a ball, and the distance to a ring is half that between two dots. Each ring is laid of
// seven strands, each of those of seven, and again as far in as a pixel can tell. What is seen is the shadow of it in
// our space, and to turn it through the fourth dimension makes the inside of a torus its outside without a tear.
//
// Music: the onion grows from its heart: each bar a new shell is born on the core ring and all move a step out, next
// ones turning opposite ways; the kick swells beads that run round every ring, one to a beat, and lights the heart;
// the snare throws the shells round against each other; the bass thickens the rings, the mids bend the lay of the
// strands and make the rings snake, hats glint; sections change how many rings a shell has and the colours. A build unlays the ropes, turns
// the onion inside out through the fourth dimension, grows more shells and draws the eye in. On the drop the eye is on
// the core ring itself: every torus is a tunnel round it, screwing past without an end, for the ring it flies closes.
//
// Morph and Spawn unlay the ropes, Formula turns it inside out, Warp and Turbulence bend the strands, Fractal adds a
// finer strand, Front layer brings the onion nearer, Back layer moves the far rings, Escape colour is how far the hue
// runs from strand to strand. The knobs: 0 PULSE "Heartbeat" how hard it answers; 1 TEXTURE "Strands" few to hair;
// 2 FLOW "Lay" smooth to rumpled; 3 TONE "Skin colour"; 4 BUILD "Weave" open to closed; 5 SPACE "Peel" how near.
// Cost: at most 80 looks at four shells and four strands. Own code from the mathematics.

#define ON_TAU 6.2831853
#define ON_STEPS 80
#define ON_SHELLS 4
#define ON_INKS 8

vec3 gInk[ON_INKS];
float gKick;
float gSnare;
float gBeats;
float gBars;
float gClimb;
float gDrop;
float gTone;
float gPulse;

mat4 gTurn;            // how the round space of four dimensions is turned
vec4 gShell[ON_SHELLS]; // each shell: cosine and sine of where it stands from the core, its rings, their half thickness
vec4 gRing[ON_SHELLS];  // how far it is turned, how its rings are laid, its number, unused
vec3 gHere;            // which ring the eye would be on
vec2 gVoid;            // rings this near to it are none, or thin
float gSpread;         // how far the strands of a ring stand apart
float gWobble;
float gSnake;
float gSwell;
float gFine;
float gPlies;     // how many times over strands are laid of strands

// What the last look saw.
float gPhase;     // how far round its ring
float gWho;       // which shell
vec2 gCut;        // where in the smallest strand's cross section
float gStrand;    // which strand of which strand
float gCrease;
float gLit;       // 1 in the strands that carry light
float gNear;
float gCore;      // how far out from the core ring

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 mul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 8.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0);
    a.x += max(x - 7.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b;
}

/** How far the point X of the round space is from the nearest ring, in that space; grain is a pixel there. */
float rings(vec4 X, float grain) {
    vec2 z1 = X.xy, z2 = X.zw;
    // The ring X is on, as a point of a ball: Hopf's map.
    vec3 q = vec3(2.0 * dot(z1, z2), 2.0 * (z1.y * z2.x - z1.x * z2.y), dot(z1, z1) - dot(z2, z2));
    float lon = atan(q.y, q.x);
    float best = 9.0, next = 9.0, r = 0.1;
    vec3 c = vec3(0.0, 0.0, 1.0);
    vec4 ring = gRing[0];
    vec2 half_ = vec2(1.0, 0.0);
    for (int i = 0; i < ON_SHELLS; i++) {
        vec4 s = gShell[i];
        float step_ = ON_TAU / s.z;
        float l = (floor((lon - gRing[i].x) / step_) + 0.5) * step_ + gRing[i].x;
        vec3 e = vec3(s.y * cos(l), s.y * sin(l), s.x);
        float thick = s.w * smoothstep(gVoid.x, gVoid.y, dot(e, gHere));
        float d = asin(min(0.5 * distance(q, e), 1.0)) - thick * gSpread;
        if (d < best) { next = best; best = d; c = e; r = thick; ring = gRing[i]; }
        else next = min(next, d);
    }
    gNear = best;
    gWho = ring.z;
    gCore = 1.0 - q.z;
    // The nearest ring as the middle of everything: w runs along it, u is how far beside it.
    float ch = sqrt(0.5 + 0.5 * c.z);
    vec2 sh = c.xy / max(2.0 * ch, 1.0e-3);
    vec2 w = ch * z1 + mul(sh, z2);
    vec2 o = ch * z2 - mul(vec2(sh.x, -sh.y), z1);
    float ww = max(dot(w, w), 1.0e-6);
    vec2 u = mul(o, vec2(w.x, -w.y)) / ww;
    gPhase = atan(w.y, w.x);
    gCut = u;
    gStrand = 0.0;
    gCrease = 1.0;
    gLit = 0.0;
    if (r < 1.0e-3) return min(max(best, 0.02), max(next, 0.02));
    // A swelling runs round every ring on the beat.
    float run = 0.5 + 0.5 * cos(gPhase * ring.w - ON_TAU * gBeats + 1.7 * ring.z);
    r *= (0.80 + gSwell * run * run * run) / (0.80 + gSwell);
    // It snakes about where it should lie, and is as much thinner.
    r /= 1.0 + gSnake;
    vec2 v = u / r + gSnake * vec2(cos(3.0 * gPhase + ring.z + ON_TAU * 0.25 * gBeats), sin(5.0 * gPhase - ring.z));
    float size = r;
    float lay = ring.y;
    float d = length(v) * size - size * 0.98;
    for (int i = 0; i < 4; i++) {
        // Each ring is a rope of seven, each of them a rope of seven.
        float seen = smoothstep(0.7, 1.9, size * 0.333 / max(grain, 1.0e-5));
        seen *= clamp(gPlies - float(i), 0.0, 1.0);
        if (seen <= 0.0) break;
        float a = atan(v.y, v.x) + gPhase * lay / 6.0 + gWobble * sin(2.0 * gPhase + 1.3 * ring.z + gBeats * 0.25 * ON_TAU);
        float l = length(v);
        float sect = floor(a * 6.0 / ON_TAU + 0.5);
        a -= sect * ON_TAU / 6.0;
        vec2 f = l * vec2(cos(a), sin(a));
        float out_ = 0.667 * gSpread;
        bool mid = f.x < 0.5 * out_;
        v = (mid ? f : f - vec2(out_, 0.0)) / 0.333;
        gStrand += seen * (mid ? 0.0 : 1.0 + mod(sect + 6.0, 6.0)) * (i == 0 ? 1.0 : i == 1 ? 0.3 : 0.1);
        size *= 0.333;
        lay = -lay;
        if (i == 1) gLit = seen * float(!mid && mod(sect + 6.0, 6.0) == 2.0);
        gCrease *= mix(1.0, 0.25 + 0.75 * smoothstep(0.2, 1.05, l), seen);
        d = mix(d, (length(v) - gFine) * size, seen);
    }
    gCut = v;
    d /= 1.0 + dot(u, u);
    return min(max(d, best), max(next, 0.003));
}

vec4 lift(vec3 p) {
    float b = dot(p, p);
    return gTurn * (vec4(2.0 * p, b - 1.0) / (b + 1.0));
}

void hear() {
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0);
    gPulse = 2.0 * k0 * (0.5 + k0);
    gKick = min(neonKick(), 1.0) * awake;
    gSnare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * awake;
    gBeats = mod(SND_BEAT_COUNT, 256.0) + smoothstep(0.0, 0.8, clamp(SND_BEAT_PHASE, 0.0, 1.0));
    float bar = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float into = smoothstep(0.0, 0.42, bar);
    gBars = SND_BAR_COUNT + into;
    float state = floor(SND_SECTION_STATE + 0.5);
    gClimb = SND_CLIMB;
    float bars = SND_SECTION_BARS + bar;
    gDrop = SND_IN_DROP;
    gTone = 0.9 * neonKnob(3) + 0.13 * SND_SECTION_GLIDE + 0.010 * gBars;
    for (int i = 0; i < ON_INKS; i++) {
        float t = float(i) / float(ON_INKS);
        vec3 own = clamp(vec3(0.55, 0.42, 0.52) + vec3(0.60, 0.42, 0.55) * cos(ON_TAU * (t + vec3(0.02, 0.30, 0.62))), 0.0, 1.0);
        gInk[i] = neonPal(own, t);
    }
}

mat4 plane(int a, int b, float x) {
    mat4 m = mat4(1.0);
    float c = cos(x), s = sin(x);
    m[a][a] = c; m[b][b] = c; m[a][b] = s; m[b][a] = -s;
    return m;
}

void main() {
    vec2 uv = growBirths2(view());
    hear();
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float c0 = clamp(gClimb, 0.0, 1.0);
    float c1 = clamp(gClimb - 1.0, 0.0, 1.0);
    float c2 = clamp(gClimb - 2.0, 0.0, 1.0);
    float c3 = clamp(gClimb - 3.0, 0.0, 1.0);
    float late = max(gClimb - 3.0, 0.0);
    float sect = floor(SND_SECTION_ID + 0.5);

    // The shells: each is born on the core ring, a bar moves it a step out, and it thins away at the last.
    float reach = mix(1.75 + 0.35 * c2, 3.14, gDrop);
    float grow = 0.25 * gBars + 0.05 * uSoundTimeSped.x;
    float gap = reach / float(ON_SHELLS);
    float full = min(0.72 + 0.60 * neonKnob(4) + 0.16 * bass * gPulse, 0.98) / (1.0 + 0.2 * gDrop);
    for (int i = 0; i < ON_SHELLS; i++) {
        float x = (float(i) + fract(grow)) / float(ON_SHELLS);
        float id = floor(grow) - float(i) + 64.0;
        float at = x * reach;
        float n = 5.0 + 2.0 * mod(id * 5.0 + sect, 4.0);
        float way = mod(id, 2.0) < 0.5 ? 1.0 : -1.0;
        float room = min(0.5 * ON_TAU * sin(at) / n, 0.5 * gap) * 0.5;
        float w = smoothstep(0.0, 0.22, x) * smoothstep(1.0, 0.86, x);
        gShell[i] = vec4(cos(at), sin(at), n, max(room, 0.0) * w * full);
        gRing[i] = vec4(way * (0.22 * uSoundTimeSped.y + 0.5 * gSnare * gPulse) + id, way * (6.0 + 6.0 * mod(id, 3.0)), id, 1.0 + mod(id, 3.0));
    }
    gSpread = 1.0 + 0.45 * c0 * (1.0 - gDrop) + 0.5 * neonForm() + 0.35 * uSpawn;
    float k2 = clamp(uKnob[2], 0.0, 1.0);
    gWobble = 0.25 * mids * gPulse + 0.9 * neonFlow() + 0.8 * neonChaos() * sin(1.3 * uSoundTimeSped.x) + 2.6 * k2 * k2;
    gSnake = 1.1 * k2 * k2 + 0.4 * neonFlow() + 0.1 * mids * gPulse;
    gSwell = 0.12 + 0.45 * gPulse * (0.35 + gKick);
    float k1 = clamp(uKnob[1], 0.0, 1.0);
    gFine = 0.98 - 0.42 * k1 * k1;
    gPlies = clamp(1.0 + 3.6 * k1 + uFractal, 1.0, uSteps > 60.0 ? 4.0 : 3.0);

    // The turn through the fourth dimension.
    float t4 = 0.17 * uSoundTimeSped.y;
    float open_ = 0.45 * sin(t4) + 0.55 * c1 + 0.6 * c3 + 0.15 * late + 1.2 * uFormula;
    gTurn = plane(0, 2, 0.35 * sin(0.7 * t4 + 1.0) * (1.0 - gDrop)) * plane(0, 3, open_ * (1.0 - gDrop) + 1.44 * gDrop) * plane(1, 2, 0.3 * t4 * (1.0 - gDrop));

    float yaw = 0.13 * uSoundTimeSped.y + 0.30 * gBars;
    float dist = mix(mix(4.6, 3.8, c1), 2.6, c3) * exp2(1.5 * neonKnob(5) - 0.5 * uFrontLayer);
    float pitch = 0.75 + 0.35 * sin(0.6 * yaw);
    vec3 ro = dist * vec3(cos(pitch) * sin(yaw), cos(pitch) * cos(yaw), sin(pitch));
    vec3 fw = normalize(-ro);
    vec3 pole = vec3(0.0, 0.0, 1.0);
    if (gDrop > 0.0) {
        ro *= 1.0 - gDrop;
        // Along a ring of its own the eye flies on for ever.
        float fly = 0.45 * uSoundTimeSped.x + 0.9 * gBars;
        gTurn = plane(0, 1, fly) * plane(2, 3, fly) * gTurn;
    }
    gVoid = mix(vec2(0.985, 0.80), vec2(0.94, 0.60), gDrop);
    vec4 E = lift(ro);
    gHere = vec3(2.0 * dot(E.xy, E.zw), 2.0 * (E.y * E.z - E.x * E.w), dot(E.xy, E.xy) - dot(E.zw, E.zw));
    if (gDrop > 0.0) {
        vec4 along = vec4(-E.y, E.x, -E.w, E.z) * gTurn;
        vec3 f1 = normalize(along.xyz);
        vec3 sidea = normalize(cross(f1, vec3(0.3, 0.8, 0.5)));
        f1 = normalize(f1 + 0.34 * (sidea * sin(1.7 * gBars) + cross(f1, sidea) * cos(1.7 * gBars)));
        fw = normalize(mix(fw, f1, gDrop));
    }
    vec3 rt = normalize(cross(pole + 0.001, fw));
    vec3 up = cross(fw, rt);
    float focal = mix(uCamFocal, 0.75, gDrop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);

    // The march, and then, in the same loop, the four looks the way it faces is told by.
    int most = int(clamp(uSteps * 0.7, 24.0, float(ON_STEPS)));
    float t = 0.02;
    float d = 0.0;
    int taps = 0;
    bool hit = false;
    vec3 n = vec3(0.0);
    vec3 seen = vec3(0.0);
    float crease = 1.0, phase = 0.0, lit = 0.0, glow = 0.0;
    for (int i = 0; i < ON_STEPS + 4; i++) {
        if (i >= most && !hit) break;
        if (taps >= 4) break;
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((taps + 3) >> 1) & 1), float((taps >> 1) & 1), float(taps & 1)) - 1.0);
        vec3 p = ro + rd * t + o * (px * t + 0.0004);
        float b = dot(p, p);
        float k = 0.5 * (1.0 + b);
        d = rings(lift(p), px * t / k);
        // What is d in the round space is less toward the middle here than it is outward.
        d *= k / (1.0 + 0.5 * sqrt(b) * max(d, 0.0));
        if (hit) { n += o * d; taps++; continue; }
        if (d < 0.6 * px * t) { hit = true; seen = vec3(gWho, gStrand, gNear); crease = gCrease; phase = gPhase; lit = gLit; continue; }
        glow += exp(-12.0 * max(gNear, 0.0)) * min(d, 0.2) * exp(-2.0 * gCore);
        t += d * 0.85;
        if (t > 60.0) break;
    }
    // The sky: the same rings cut through, far off.
    vec3 col = vec3(0.0);
    if (hit) {
        n = unitOr(n, -rd);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float key = max(dot(n, normalize(up + 0.6 * rt - 0.6 * fw)), 0.0);
        float tone = gTone + 0.11 * seen.x + 0.056 * uEscapeColor * seen.y + 0.08 * sin(phase + 2.0 * seen.x);
        vec3 a = ink(tone);
        vec3 b = ink(tone + 0.30);
        float pulse = pow(0.5 + 0.5 * cos(phase - ON_TAU * gBeats + 1.7 * seen.x), 8.0);
        // Bands of dye go round every strand, finer the nearer it is.
        float many = phase * 12.0 + 2.1 * seen.y;
        float wide = 12.0 * px * t / (0.5 * (1.0 + dot(ro + rd * t, ro + rd * t)));
        float band = smoothstep(-0.25, 0.25, sin(many + 3.0 * gBeats)) * smoothstep(1.2, 0.3, wide);
        float fine = smoothstep(0.5, 0.9, sin(6.0 * many)) * smoothstep(0.30, 0.08, wide);
        a = mix(a, b, 0.22 * band);
        col = a * a * (0.06 + 1.15 * key * key + 0.25 * key) * crease * (1.0 - 0.35 * fine);
        col += a.brg * pow(1.0 - ndv, 3.0) * 0.55 * crease;
        col += b * lit * (0.55 + 1.6 * pulse) * (0.4 + 0.6 * ndv);
        col += a * (0.25 + 0.9 * lit) * pulse * smoothstep(0.2, 0.95, sin(6.0 * many)) * smoothstep(0.30, 0.08, wide);
        col += pow(key, 40.0) * (0.25 + 0.6 * neonSparkle()) * crease;
    } else {
        gVoid = vec2(3.0, 2.0);
        float far_ = rings(gTurn * vec4(normalize(growBackdrop(rd, 0.4)) * 0.8, 0.6), 0.004);
        // Outside the rings, a flow that laps round them; inside, strand in strand.
        float v = 3.4 * log(0.03 + max(gNear, 0.0)) + 0.5 * gBeats;
        float band = abs(fract(v) - 0.5) * 2.0;
        float in_ = smoothstep(0.01, -0.01, gNear);
        vec3 a = ink(gTone + 0.20 + 0.16 * gWho);
        col = a * (0.05 + 0.40 * band * band) * (1.0 - in_) + a.brg * smoothstep(0.90, 0.99, band) * 0.35 * (1.0 - in_);
        col += in_ * (a * 0.10 * gCrease + ink(gTone + 0.35 + 0.16 * gWho + 0.045 * gStrand) * smoothstep(0.010, 0.002, abs(far_)) * 0.8);
    }
    col += ink(gTone + 0.92) * min(glow, 1.5) * (1.0 - 0.85 * gDrop) * (0.35 + 0.5 * gKick * gPulse);
    fragColor = vec4(neonFinish(col, 1.25), 1.0);
}
