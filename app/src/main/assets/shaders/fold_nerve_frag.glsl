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

// Fold Nerve: a tree of light in a ball that has no edge.
//
// Fractal family: hyperbolic space, drawn as the Poincare ball, and the limit set of the reflections that make the tree.
// Every node has six branches and eight twigs, each ends in a node like it, and all are the same size: that they shrink
// toward the skin is the shape of this space. One fold does it: a ball stands across each branch half way along, and a
// point inside one is turned inside out through it until it lies in none; then only one node is left to draw. The same
// fold paints the ball's glass skin and the sky (which is the skin of a ball without end): discs within discs, each
// holding the whole of one marbled liquid again. Close to, a branch is three strands wound round each other.
//
// The node's lines melt from a cross to a wheel to a sheaf to a propeller, and the balls always stand as close as they
// can without touching, so it stays a tree. The branches sway and wind by turns that keep every point at its depth.
//
// Music: signals run out along every branch, one to a beat, and light it as they pass; the kick swells the nodes and
// sends a ring over skin and sky; the snare winds the strands and turns each node on its branch; the bass draws the
// nodes together; the mids make it writhe; hats glint on the strands; each bar the node takes another step in its shape
// and the eye one round it. A build comes closer, thickens, winds the whole ball up, and grows every node's twigs to
// branches till the ball is full; on the drop the eye is inside, in the space of the tree itself where straight lines
// are straight, and goes from gap to gap, a gap a bar.
//
// Morph and Formula move the node on through its shapes, Warp turns node against node, Turbulence shakes the branches,
// Spawn grows the twigs into branches, Fractal another round of nodes, Front layer the ball, Back layer the sky, Escape
// colour how far the hue runs on from node to node. The knobs: 0 PULSE "Signals" how hard it answers; 1 TEXTURE "Fibre"
// roots to hair; 2 FLOW "Writhe" straight to wound; 3 TONE "Charge"; 4 BUILD "Branching" sparse to crowded;
// 5 SPACE "Closeness" in the skin to far off.
// Cost: at most 64 looks of at most 9 folds, only in the ball; a skin read or two. Own code from the mathematics.

#define NV_TAU 6.2831853
#define NV_STEPS 60
#define NV_LEVELS 9
#define NV_INKS 8

vec3 gInk[NV_INKS];
float gKick;
float gSnare;
float gWave;
float gBeats;
float gBars;
float gClimb;
float gDrop;
float gTone;
float gPulse;
vec3 gFrom;       // where on the skin the kick strikes

/** The three lines a node branches along, both ways (xyz), and in w how far off the ball that turns this node into the next stands. */
vec4 gWay[3];
/** The eight thinner ones, one out between each three of those: a line for each pair of octants. */
vec4 gTwig[4];
vec4 gTwigAt;
vec4 gAt;         // where in the tree the ball's middle is, and one less its square
vec2 gTwist;      // the turn from a node to the next
float gThin;      // a branch's half thickness, and a node's
float gBody;
float gCoil;
vec3 gSway;       // how far the branches bend, how hard all of it is wound, and when
int gLevels;

// What the last look saw.
float gLevel;
float gAlong;
float gSide;
vec2 gRound;
float gEdge;       // how steeply gWall rises at that ball's rim
float gFat;        // 1 in a branch, less in a twig
float gWall;      // how far it is, in its own node, from the next one's ball
vec3 gLocal;
float gScale;
vec3 gIn;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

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

/** From p to its place in the one node all nodes are: thrown out of the ball it lies in, till it lies in none. */
void home(vec3 p, float grain) {
    // It sways: turns that differ from place to place, and never move a point nearer the skin.
    p.xz *= turn(gSway.x * sin(2.4 * p.y + gSway.z) + gSway.y * dot(p, p));
    p.xy *= turn(gSway.x * sin(2.1 * p.z - 1.3 * gSway.z));
    float a = dot(gAt.xyz, p);
    float b = dot(p, p);
    float k = 1.0 + 2.0 * a + (1.0 - gAt.w) * b;
    k = 1.0 / max(k, 1.0e-4);
    p = ((1.0 + 2.0 * a + b) * gAt.xyz + gAt.w * p) * k;
    b = dot(p, p);
    gIn = p;
    float s = gAt.w * k;
    float n = 0.0;
    vec4 w = gWay[0];
    float al = 0.0;
    for (int i = 0; i < NV_LEVELS; i++) {
        vec3 q = vec3(dot(gWay[0].xyz, p), dot(gWay[1].xyz, p), dot(gWay[2].xyz, p));
        vec3 deep = abs(q) * vec3(gWay[0].w, gWay[1].w, gWay[2].w);
        float m = deep.x;
        w = gWay[0];
        al = q.x;
        if (deep.y > m) { m = deep.y; w = gWay[1]; al = q.y; }
        if (deep.z > m) { m = deep.z; w = gWay[2]; al = q.z; }
        w.xyz *= al < 0.0 ? -1.0 : 1.0;
        al = abs(al);
        gFat = 1.0;
        vec4 z = vec4(dot(gTwig[0].xyz, p), dot(gTwig[1].xyz, p), dot(gTwig[2].xyz, p), dot(gTwig[3].xyz, p));
        vec4 y = abs(z) * gTwigAt;
        if (max(max(y.x, y.y), max(y.z, y.w)) > m) {
            m = y.x;
            al = z.x;
            w = gTwig[0];
            if (y.y > m) { m = y.y; w = gTwig[1]; al = z.y; }
            if (y.z > m) { m = y.z; w = gTwig[2]; al = z.z; }
            if (y.w > m) { m = y.w; w = gTwig[3]; al = z.w; }
            w.xyz *= al < 0.0 ? -1.0 : 1.0;
            al = abs(al);
            gFat = 0.75 + 0.42 * uSpawn;
        }
        gWall = b + 1.0 - 2.0 * m;
        if (gWall >= 0.0 || i >= gLevels || grain * s > 0.22) break;
        float c2 = w.w * w.w;
        float f = (c2 - 1.0) / max(gWall + c2 - 1.0, 1.0e-5);
        p = w.xyz * w.w * (1.0 - f) + p * f;
        s *= f;
        // Turned about the branch it came by.
        p = p * gTwist.x + cross(w.xyz, p) * gTwist.y + w.xyz * dot(p, w.xyz) * (1.0 - gTwist.x);
        b = dot(p, p);
        n += 1.0;
    }
    gLevel = n;
    gEdge = 2.0 * sqrt(w.w * w.w - 1.0);
    gScale = s;
    gLocal = p;
    gAlong = al;
    vec3 o = p - w.xyz * al;
    gSide = length(o);
    // Round the branch, for the strands it is wound of.
    vec3 e1 = normalize(cross(w.xyz, vec3(0.31, 0.52, 0.79)));
    gRound = vec2(dot(o, e1), dot(o, cross(w.xyz, e1)));
}

float tree(vec3 p, float grain) {
    home(p, grain);
    float al = gAlong;
    float slim = 1.0 - al * al;
    float r = gThin * gFat * slim * (1.0 + 0.5 * smoothstep(0.75, 1.0, sin(NV_TAU * (5.0 * al - 0.5 * gBeats))));
    float d = gSide - r;
    if (d < 0.5 * r && grain * gScale < 0.2 * r) {
        // Close to, a nerve is three strands wound round each other.
        vec2 q = turn(22.0 * al * gCoil) * gRound;
        float a = atan(q.y, q.x);
        a = (fract(a * 3.0 / NV_TAU) - 0.5) * NV_TAU / 3.0;
        d = length(gSide * vec2(cos(a), sin(a)) - vec2(0.56 * r, 0.0)) - 0.46 * r;
    }
    float node = length(gLocal) - gBody;
    float k = 0.8 * gThin;
    float h = max(k - abs(d - node), 0.0);
    d = min(d, node) - h * h * 0.25 / k;
    return d / gScale;
}

/**
 * What is painted on the ball's skin at its point p, and on the sky, which is the skin of a ball without end: one
 * liquid, folded home as the tree is, so every disc holds the whole of it again. In w the rims of the discs.
 */
vec4 skin(vec3 p, float grain) {
    home(p, grain);
    float w = max(1.6 * grain * gScale, 0.007);
    float fine = smoothstep(1.2, 0.3, 2.0 * grain * gScale);
    float rim = smoothstep(0.16, 0.03, w) * smoothstep(w * 2.4, w * 0.4, abs(gWall) / gEdge) * (0.3 + 0.7 * fine);
    vec3 q = gLocal * 2.2;
    float t = 0.35 * uSoundTimeSped.x;
    for (int i = 0; i < 3; i++) q += (0.55 + 0.5 * neonKnob(2)) * sin(q.yzx * (1.4 + 0.3 * float(i)) + vec3(0.0, 1.7, 3.1) + t * vec3(1.0, -0.8, 0.6));
    float v = 0.35 * (q.x + q.y + q.z) + 0.8 * gWall;
    float far_ = length(p - gFrom);
    float ring = exp(-26.0 * (far_ - gWave) * (far_ - gWave)) * gKick * gPulse;
    v += 0.22 * ring;
    float band = abs(fract(2.0 * v - 0.25 * gBeats) - 0.5) * 2.0;
    float thin_ = abs(fract(12.0 * v) - 0.5) * 2.0;
    float line_ = smoothstep(0.88, 0.99, band) * fine;
    vec3 c = ink(gTone + 0.40 - 0.07 * gLevel + 0.12 * sin(1.7 * v + 0.5 * gLevel)) * (0.06 + 0.42 * band * band * fine + 0.16 * (1.0 - fine));
    c *= 1.0 - 0.55 * smoothstep(0.55, 1.0, thin_) * fine;
    c += c.brg * line_ * 1.3 + ink(gTone - 0.02) * 0.30 * ring;
    c *= 0.35 + 0.65 * smoothstep(0.0, 0.25, gWall);
    return vec4(c, rim);
}

void hear() {
    float awake = 1.0 - neonQuiet();
    gFrom = vec3(0.0, 0.6, -0.8);
    float k0 = clamp(uKnob[0], 0.0, 1.0);
    gPulse = 2.0 * k0 * (0.5 + k0);
    gKick = min(neonKick(), 1.0) * awake;
    gWave = 2.2 * (1.0 - gKick);
    gSnare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * awake;
    gBeats = mod(SND_BEAT_COUNT, 256.0) + smoothstep(0.0, 0.8, clamp(SND_BEAT_PHASE, 0.0, 1.0));
    float bar = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float into = smoothstep(0.0, 0.42, bar);
    gBars = SND_BAR_COUNT + into;
    float state = floor(SND_SECTION_STATE + 0.5);
    gClimb = SND_CLIMB;
    float bars = SND_SECTION_BARS + bar;
    gDrop = SND_IN_DROP;
    gTone = 0.9 * neonKnob(3) + 0.12 * SND_SECTION_GLIDE + 0.010 * gBars;
    for (int i = 0; i < NV_INKS; i++) {
        float t = float(i) / float(NV_INKS);
        vec3 own = clamp(vec3(0.55, 0.42, 0.52) + vec3(0.60, 0.42, 0.55) * cos(NV_TAU * (t + vec3(0.02, 0.30, 0.62))), 0.0, 1.0);
        gInk[i] = neonPal(own, t);
    }
}

/** Four shapes for a node's three lines: a cross in space, a wheel, a sheaf, a propeller. */
vec3 wayAt(int form, int i) {
    float a = NV_TAU * float(i) / 3.0;
    if (form == 0) return vec3(float(i == 0), float(i == 1), float(i == 2));
    if (form == 1) return vec3(cos(0.5 * a + 0.5), sin(0.5 * a + 0.5), 0.06 * float(i - 1));
    if (form == 2) return vec3(0.78 * cos(a), 0.626, 0.78 * sin(a));
    return i == 0 ? vec3(0.0, 0.0, 1.0) : vec3(cos(a), sin(a), 0.35);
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

    // The node: one form melts into the next.
    float g = 0.5 * gBars + 3.0 * neonForm() + 4.0 * uFormula + SND_SECTION_GLIDE + 2.0 * neonKnob(4);
    int fa = int(mod(floor(g), 4.0));
    int fb = (fa + 1) % 4;
    float ff = smoothstep(0.0, 1.0, fract(g));
    // The build ends in the cross and the drop keeps it: it has most room for twigs, and a flower of discs in every gap.
    float cross_ = max(gDrop, c3);
    float close_ = 0.0;
    for (int i = 0; i < 3; i++) {
        vec3 a = wayAt(fa, i), c = wayAt(fb, i);
        gWay[i].xyz = normalize(mix(a, c * (dot(a, c) < 0.0 ? -1.0 : 1.0), ff) + 0.02 * vec3(1.0, 2.0, 3.0));
        c = wayAt(0, i);
        gWay[i].xyz = normalize(mix(gWay[i].xyz, c * (dot(gWay[i].xyz, c) < 0.0 ? -1.0 : 1.0), cross_) + 1.0e-4);
        for (int j = 0; j < i; j++) close_ = max(close_, abs(dot(gWay[i].xyz, gWay[j].xyz)));
    }
    // As near together as the branches may come and the tree still be a tree: the balls just touch.
    float touch = inversesqrt(max(0.5 * (1.0 + close_), 0.05));
    float slack = clamp(0.20 + 0.16 * (1.0 - bass) * gPulse * 0.5 - 0.40 * neonKnob(4) - 0.03 * c1, 0.03, 0.7) * (1.0 - 0.35 * gDrop);
    for (int i = 0; i < 3; i++) gWay[i].w = max(1.0 + (touch - 1.0) * (1.0 - slack * (1.0 + 0.8 * sin(float(i) * 2.1 + 0.3 * uSoundTimeSped.x))), 1.02);
    // The twigs take what room is left between.
    for (int i = 0; i < 4; i++) {
        vec3 sg = vec3(1.0, (i & 1) == 1 ? 1.0 : -1.0, (i & 2) == 2 ? 1.0 : -1.0);
        vec3 e = normalize(gWay[0].xyz + sg.y * gWay[1].xyz + sg.z * gWay[2].xyz + 1.0e-4);
        float room = 1.5;
        for (int j = 0; j < 3; j++) room = min(room, acos(min(abs(dot(e, gWay[j].xyz)), 0.9999)) - acos(1.0 / gWay[j].w));
        gTwig[i] = vec4(e, room);
    }
    for (int i = 0; i < 4; i++) for (int j = 0; j < i; j++) {
        float half_ = 0.5 * acos(min(abs(dot(gTwig[i].xyz, gTwig[j].xyz)), 0.9999));
        gTwig[i].w = min(gTwig[i].w, half_);
        gTwig[j].w = min(gTwig[j].w, half_);
    }
    for (int i = 0; i < 4; i++) {
        gTwig[i].w = 1.0 / cos(clamp(0.95 * gTwig[i].w, 0.03, 1.0));
        gTwigAt[i] = gTwig[i].w;
    }
    float tw = 0.25 * sin(0.4 * uSoundTimeSped.y) + 0.5 * mids * gPulse * 0.3 + 0.6 * gSnare * gPulse + 0.8 * c2 + 1.2 * neonFlow();
    gTwist = vec2(cos(tw), sin(tw));
    float t1 = 0.23 * uSoundTimeSped.x;
    vec3 at = vec3(sin(t1), sin(1.31 * t1 + 1.0), sin(0.77 * t1 + 2.0));
    at = 0.26 * at * (1.0 - 0.5 * c0) * (1.0 - gDrop);
    gAt = vec4(at, 1.0 - dot(at, at));
    gThin = 0.034 * exp2(-2.2 * neonKnob(1)) * (1.0 + 0.15 * c1) * (1.0 - 0.45 * gDrop);
    gBody = gThin * 1.7 + 0.018 * gKick * gPulse;
    gCoil = 1.0 + 0.5 * c2 + 0.5 * gSnare * gPulse;
    float k2 = clamp(uKnob[2], 0.0, 1.0);
    gSway = vec3((0.44 + 0.2 * mids * gPulse) * 2.0 * k2 * (1.0 - 0.6 * gDrop) + 0.5 * neonChaos(), 3.2 * k2 * k2 * (0.35 + 0.5 * sin(0.21 * uSoundTimeSped.y)) + 0.9 * c2 * (1.0 - gDrop), 0.8 * uSoundTimeSped.x);
    gLevels = int(clamp(uSteps / 16.0 + 3.0 * uFractal, 3.0, float(NV_LEVELS)));

    // The eye: round the ball, then in through its skin.
    float yaw = 0.16 * uSoundTimeSped.y + 0.35 * gBars;
    float dist = mix(mix(mix(2.35, 2.05, c0), 1.62, c2), 1.30, c3) * exp2(1.4 * neonKnob(5) - 0.6 * uFrontLayer);
    vec3 ro = normalize(vec3(sin(yaw), 0.45 * sin(0.7 * yaw), cos(yaw))) * dist;
    vec3 fw = normalize(-ro);
    if (gDrop > 0.0) {
        // Inside, the eye goes from one gap between the branches to the next, a gap a bar.
        float k = floor(gBars), f = fract(gBars);
        float j = mod(k, 3.0);
        vec3 o0 = j < 0.5 ? vec3(1.0, 1.0, 0.0) : j < 1.5 ? vec3(0.0, 1.0, 1.0) : vec3(1.0, 0.0, 1.0);
        vec3 o1 = j < 0.5 ? vec3(0.0, 1.0, 1.0) : j < 1.5 ? vec3(1.0, 0.0, 1.0) : vec3(1.0, 1.0, 0.0);
        vec3 o = mix(o0, o1, f);
        vec3 in_ = normalize(gWay[0].xyz * o.x + gWay[1].xyz * o.y + gWay[2].xyz * o.z + 1.0e-3) * 0.52;
        // Seen from the ball's own middle every straight line of this space is straight: the tree is moved, not the eye.
        gAt = vec4(mix(gAt.xyz, in_, gDrop), 0.0);
        gAt.w = 1.0 - dot(gAt.xyz, gAt.xyz);
        ro *= 1.0 - gDrop;
        fw = normalize(mix(fw, normalize(-in_ + 0.22 * vec3(sin(1.7 * yaw), cos(1.3 * yaw), sin(yaw))), gDrop));
    }
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = mix(uCamFocal * (1.0 - 0.36 * c3), 0.80, gDrop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);

    float b = dot(ro, rd);
    float h = b * b - dot(ro, ro) + 1.0;
    float t = max(-b - sqrt(max(h, 0.0)), 0.0);
    float end = -b + sqrt(max(h, 0.0));
    float start = t;
    vec3 col = vec3(0.0);
    vec2 glow = vec2(0.0);
    bool hit = false;
    vec3 n = vec3(0.0);
    // The march, and then, in the same loop, the four looks the way it faces is told by.
    int most = h > 0.0 ? int(clamp(uSteps * 0.6, 20.0, float(NV_STEPS))) : 0;
    int taps = 0;
    float lv = 0.0, al = 0.0, deep = 0.0;
    t += 0.004;
    for (int i = 0; i < NV_STEPS + 4; i++) {
        if (i >= most && !hit) break;
        if (taps >= 4) break;
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((taps + 3) >> 1) & 1), float((taps >> 1) & 1), float(taps & 1)) - 1.0);
        float d = tree(ro + rd * t + o * (1.0 * px * t + 0.0006), hit ? 0.0 : px * t);
        if (hit) { n += o * d; taps++; continue; }
        lv = gLevel; al = gAlong; deep = dot(gIn, gIn);
        if (d < 0.6 * px * t) { hit = true; continue; }
        float spark = 0.5 + 0.5 * cos(9.0 * deep - NV_TAU * gBeats);
        glow += vec2(1.0, 0.5 * lv) * exp(-d * 75.0) * (0.15 + spark * spark * spark) * min(d, 0.04);
        t += d * 0.72;
        if (t > end - 0.004) break;
    }
    if (hit) {
        n = unitOr(n, -rd);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float key = max(dot(n, normalize(up + 0.6 * rt - 0.5 * fw)), 0.0);
        vec3 a = ink(gTone - 0.04 + 0.18 * uEscapeColor * lv);
        float D = 2.0 * atanh(min(sqrt(deep), 0.9999));
        float pulse = pow(0.5 + 0.5 * cos(3.2 * D - NV_TAU * gBeats), 10.0);
        float cell = exp(-300.0 * al * al);
        col = a * (0.08 + 0.70 * key * key + 0.15 * key) + a.brg * pow(1.0 - ndv, 2.5) * 0.9;
        col += mix(a, vec3(1.0, 0.9, 0.78), 0.6) * (pulse * 0.75 * smoothstep(0.15, 0.9, D) + 0.5 * cell * gKick);
        col += vec3(1.0) * pow(key, 40.0) * (0.3 + 0.6 * neonSparkle());
    }
    // The skin: near side, thin as glass; far side, or the sky past the ball, solid.
    for (int i = hit ? 1 : 0; i < 2; i++) {
        if (i == 1 && start <= 0.0) break;
        if (i == 1 && h <= 0.0) break;
        vec4 c = skin(i == 0 ? (h > 0.0 ? ro + rd * end : normalize(growBackdrop(rd, 0.5))) : ro + rd * start, px * (i == 0 ? (h > 0.0 ? end : 1.4) : start));
        vec3 line_ = ink(gTone + 0.56 - 0.12 * gLevel) * c.w;
        if (i == 0) col = c.rgb + 0.75 * line_;
        else {
            float fr = pow(1.0 - clamp(sqrt(h), 0.0, 1.0), 3.0);
            col = col * (1.0 - 0.6 * fr) + c.rgb * (0.15 + 0.8 * fr) + 0.35 * line_ + ink(gTone + 0.3) * fr * 0.5;
        }
    }
    col += (ink(gTone - 0.04) * max(glow.x - 0.7 * glow.y, 0.0) + ink(gTone + 0.14) * glow.y) * mix(9.0, 5.0, gDrop);
    fragColor = vec4(neonFinish(col, 1.25), 1.0);
}
