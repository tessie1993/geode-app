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
//#include lib_fold

// Fold Scaffold: a temple that hangs in the hollow of a greater temple, that hangs in the hollow of a greater one.
//
// Fractal family: the Jerusalem cube and its relatives. A cube is eight smaller cubes at its corners and twelve smaller
// still along its edges, and between them a cross is cut right through. One number, the size of the corner cubes, runs
// from the Menger sponge (all of a size) through the Jerusalem cube to corners that touch and edges that vanish. In the
// hollow of the whole hangs the whole again, turned: so the flight inward never ends, for each temple grows, opens, is
// passed through and becomes the hall in which the next one hangs. The cross that is cut away is drawn as well, as
// prisms of glass; the stone can shrink and the glass can swell until the one has become the other.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         the flight inward runs on it, and it opens the windows
//   kick         a square ring of light goes out through the masonry, which swells as it is passed; the glass swells
//   snare        the blocks jerk apart and round
//   hats         gems spark
//   mids         stir the liquid outside and inside the glass, and light its edges
//   notes        each prism is a pitch class, and brightens when it sounds
//   bar          one generation of cubes makes a quarter turn, and lands where another cube was
//   verse        another of four plans every two bars, seen askew from ever another side
//   build        a stage to a bar: the blocks draw apart; every window opens; light fills the hollows; all of it thins
//                to a frame; and round again, wound further
//   drop         inside out: the stone is gone to gems, the hollows stand as glass, and the eye drops straight down the
//                axis of temple within temple, all turning in one rose
//   section      other colours, another plan to start from
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    how hard the kick, the bass and the snare move it
//   TEXTURE  from a few great blocks to blocks on blocks on blocks, inlaid
//   FLOW     from dead square to a temple that sways and shuffles its blocks in a wild liquid
//   TONE     from dark glass to burning glass, in other colours
//   BUILD    from solid stone to nothing but light
//   SPACE    from close, a great temple nearly filling its hall, to far, a small one deep in a vast hall
//
// Complexity (Morph) sends it on through its plans, Formula picks the sponge or the blocks held apart, Warp bends the
// halls, Turbulence roughens them. Spawn hangs a second temple in the hall, Fractal cuts the blocks finer, Front layer
// swells the glass, Back layer scales the liquid, Soft shadows the lamp's shade, Escape colour a second hue in the
// stone; Detail the steps. Written from scratch; no code was taken from any published shader.

#define SC_STEPS 64
#define SC_LEVELS 6
#define SC_INKS 12

vec3 gInk[SC_INKS];
float gK;           // a corner cube's size in its parent's
float gK2;          // an edge cube's, and half the width of the cross cut through
float gNest;        // the next temple's size in the hollow of this one
mat3 gInto;         // from the world into the hall, already grown and turned by the flight
float gScale;
mat3 gShell;        // the turn from one temple to the next inside it
mat3 gSpin[3];      // what turns in place, by generation
float gStone;       // the cubes: 1 whole .. 0 gone
float gBar;         // the crosses of light in the hollows: 0 none .. 1 filling them
vec2 gRing;
float gBend;
float gBendAt;
float gRough;
float gFine;        // the smallest block cut, by how large it looks: the same on every screen
float gPx;
float gAt;
float gAir;         // the clear air about the eye
float gWhole;       // how whole things are here: 1, and less toward the eye
vec3 gEye;
int gLevels;
int gCopies;
vec3 gTwin;
float gFlowAt;
float gStir;

// What the last map() was nearest to.
float gWhat;        // 0 stone, 1 light
float gLevel;
float gCell;
vec3 gFace;         // where on its cube
float gBarD;        // how far the nearest light is

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

vec3 spun(vec3 v, vec3 axis, float a) { return foldTwist(v, axis, cos(a), sin(a)); }
mat3 turnOf(vec3 axis, float a) { return mat3(spun(vec3(1.0, 0.0, 0.0), axis, a), spun(vec3(0.0, 1.0, 0.0), axis, a), spun(vec3(0.0, 0.0, 1.0), axis, a)); }

float temple(vec3 p) {
    vec3 a = abs(p);
    float m = max(a.x, max(a.y, a.z));
    float o = log2(max(m, 0.02)) - gRing.x;
    p *= 1.0 - gRing.y * exp(-10.0 * o * o);
    p.xy += gBend * sin(vec2(0.8, 0.7) * p.z + vec2(gBendAt, 1.3 - gBendAt));
    if (gRough > 0.0) p += gRough * sin(p.yzx * 6.0 + vec3(gBendAt, 2.0, 4.0));
    vec3 q = gInto * p;
    float s = gScale;
    float bar = 1.0e3;
    float barCell = 0.0;
    float barSize = 1.0;
    vec3 barAt = vec3(0.0);
    bool chain = true;
    float cell = 0.0;
    float lev = 0.0;
    int gen = 0;
    for (int i = 0; i < SC_LEVELS; i++) {
        if (i >= gLevels || (i > 2 && 1.0 < s * gAt * gFine)) break;
        a = abs(q);
        float hi = max(a.x, max(a.y, a.z));
        float lo = min(a.x, min(a.y, a.z));
        float mi = a.x + a.y + a.z - hi - lo;
        // The light in the hollow: a cross with six arms, or only the arms where the next temple hangs.
        float w = gBar * gWhole * gK2;
        // (There it is four columns down the way in, one to a corner of it.)
        float arm = chain ? max(max(abs(lo - 0.80 * gK2), abs(mi - 0.80 * gK2)) - 0.42 * w, abs(hi - 0.62) - 0.34) : max(mi - w, hi - 0.97);
        arm = arm / s + 0.15 * max(0.35 - gWhole, 0.0);
        if (arm < bar) {
            bar = arm;
            barCell = cell;
            barSize = s;
            // Across it, -1..1 at its two edges; and along it.
            barAt = chain ? vec3(abs(abs(vec2(lo, mi) - 0.80 * gK2) / max(0.42 * w, 0.002)), hi) : vec3(lo / max(w, 0.002), mi / max(w, 0.002), hi);
        }
        // Eight corners, twelve edges, and in the hollow the whole again.
        float corner = max(gK2 - lo, hi - 1.0);
        float edge = max(lo - gK2, max(1.0 - 2.0 * gK2 - mi, hi - 1.0));
        float heart = chain ? hi - gNest * 1.5 : 1.0e3;
        float g;
        if (heart < min(corner, edge)) {
            q = gShell * q;
            g = 1.0 / gNest;
            cell += 0.37;
        } else {
            chain = false;
            if (corner < edge) {
                q = a - (1.0 - gK);
                g = 1.0 / gK;
                cell += 0.05;
            } else {
                q = a - (1.0 - gK2) * vec3(a.x > lo, a.y > lo, a.z > lo);
                g = 1.0 / gK2;
                cell += 0.17;
            }
            q = gSpin[gen % 3] * q;
            gen++;
        }
        q *= g;
        s *= g;
        lev += 1.0;
    }
    a = abs(q);
    float hi = max(a.x, max(a.y, a.z));
    float lo = min(a.x, min(a.y, a.z));
    float mi = a.x + a.y + a.z - hi - lo;
    // A cube with its edges planed off.
    float stone = gStone * gWhole;
    float d = max(hi - stone, (hi + mi) * 0.70710678 - 1.30 * stone) / s;
    gFace = vec3(lo, mi, hi) / max(stone, 0.05);
    gCell = cell;
    gLevel = log2(s);
    gBarD = bar;
    gWhat = 0.0;
    if (bar < d) { d = bar; gWhat = 1.0; gCell = barCell; gLevel = log2(barSize); gFace = barAt; }
    return d * 0.86;
}

float map(vec3 p) {
    // Whatever comes near the eye, or before the temple in the middle, shrinks away to nothing: the way in stays open.
    vec3 w = p - gEye;
    float along = clamp(-dot(w, gEye) / dot(gEye, gEye), 0.0, 0.48);
    // (past nothing, in fact, so that no thin wires are left)
    gWhole = 1.3 * smoothstep(0.45 * gAir * (1.0 - 0.8 * along), 1.9 * gAir * (1.0 - 0.8 * along), length(w + gEye * along)) - 0.3;
    float d = 1.0e3;
    vec4 was = vec4(0.0);
    vec4 face = vec4(0.0);
    for (int i = min(int(uLife), 0); i < gCopies; i++) {
        float e = i == 0 ? temple(p) : 0.45 * temple((p - gTwin) / 0.45);
        if (e < d) { d = e; was = vec4(gWhat, gLevel, gCell, gBarD); face.xyz = gFace; }
    }
    gWhat = was.x; gLevel = was.y; gCell = was.z; gBarD = was.w; gFace = face.xyz;
    return d;
}

/** The liquid outside, seen through every window: x its band, y how near an edge. */
vec2 flow(vec2 q) {
    vec2 w = q;
    for (int i = 0; i < 4; i++) w += gStir * sin(w.yx * 1.7 + vec2(0.0, 1.9) * float(i) + vec2(1.0, -1.0) * gFlowAt * (0.6 + 0.3 * float(i)));
    float v = 0.4 * (w.x + 0.6 * w.y);
    return vec2(v, abs(fract(3.0 * v) - 0.5) * 2.0);
}

/** The nested cross as a carpet on a face: x how near a seam, y which generation. */
vec2 carpet(vec2 p, float px) {
    vec2 o = vec2(1.0, 0.0);
    float s = 1.0;
    for (int i = 0; i < 3; i++) {
        p = abs(p);
        float lo = min(p.x, p.y), hi = max(p.x, p.y);
        float cross_ = max(lo - gK2, hi - (1.0 - 2.0 * gK2 * 0.5));
        float l = abs(cross_) / s;
        if (cross_ < 0.0) return vec2(min(o.x, l), float(i) + 1.0);
        o.x = min(o.x, l);
        if (lo > gK2) { p = (p - (1.0 - gK)) / gK; s /= gK; }
        else { p = (p - vec2(p.x > lo ? 1.0 - gK2 : 0.0, p.y > lo ? 1.0 - gK2 : 0.0)) / gK2; s /= gK2; }
        if (1.0 / s < 5.0 * px) break;
    }
    return vec2(o.x, 0.0);
}

/** The four plans it is built to: the corner cubes' size, how whole the stone is, the light in the hollows, the turn. */
vec4 plan_(float k) {
    k = mod(k, 4.0);
    if (k < 0.5) return vec4(0.400, 0.97, 0.16, 0.60);   // the Jerusalem cube
    if (k < 1.5) return vec4(0.345, 0.96, 0.10, 0.30);   // the sponge: all windows
    if (k < 2.5) return vec4(0.425, 0.80, 0.30, 0.95);   // blocks held apart by light
    return vec4(0.372, 0.90, 0.22, 0.45);
}

void main() {
    // Life's births (lib_grow) over the picture; uv itself at Life 0.
    vec2 uv = growBirths2(view());
    foldSetup();
    gLayerPick = layerPickOf(uFormula);
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float ease = smoothstep(0.0, 0.42, phase);
    float bars = SND_BAR_COUNT + ease;
    vec3 clocks = uSoundTimeSped;
    float climb = SND_CLIMB;
    float held = SND_IN_BUILD;
    float since = SND_SECTION_BARS + phase;
    float burst = SND_IN_DROP;

    float tone = 0.08 + 0.012 * clocks.x + 0.27 * SND_SECTION_GLIDE + 0.64 * (k3 - 0.5) + 0.05 * held * climb + 0.28 * burst;
    for (int i = 0; i < SC_INKS; i++) {
        float t = float(i) / float(SC_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(FOLD_TAU * (vec3(0.0, 0.33, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    float g = 1.3 * SND_SECTION_GLIDE + 0.5 * (SND_BAR_COUNT + ease) + 2.4 * gFoldForm;
    vec4 how = mix(plan_(floor(g)), plan_(floor(g) + 1.0), smoothstep(0.45, 1.0, fract(g)));
    how = mix(how, plan_(1.0), gLayerPick.y);
    how = mix(how, vec4(0.448, 0.64, 0.50, 1.20), gLayerPick.z);
    if (held > 0.0) {
        // Stage by stage: the blocks draw apart; every window opens; light fills the hollows; all of it thins to a frame.
        float x = mod(climb, 4.0);
        vec4 a = vec4(0.405, 0.74, 0.20, 0.8);
        vec4 b = vec4(0.340, 0.94, 0.12, 1.4);
        vec4 c = vec4(0.385, 0.84, 0.62, 0.5);
        vec4 d = vec4(0.440, 0.62, 0.40, 1.9);
        vec4 stage = x < 1.0 ? mix(climb < 1.0 ? how : d, a, x) : x < 2.0 ? mix(a, b, x - 1.0) : x < 3.0 ? mix(b, c, x - 2.0) : mix(c, d, x - 3.0);
        stage.w += 0.15 * climb;
        how = mix(how, stage, held);
    }
    // The drop: inside out. What was stone goes, and what was hollow stands there as light.
    how = mix(how, vec4(0.372 + 0.024 * sin(1.5708 * (SND_BAR_COUNT + ease)), 0.46, 0.52, 0.7854), burst);
    // BUILD: from hollow gone to stone, to stone gone to light.
    how.y = clamp(how.y + (k4 < 0.5 ? 0.6 : 1.15) * (0.5 - k4), 0.20, 1.0);
    how.z = clamp(how.z * mix(0.15, 1.0, min(2.0 * k4, 1.0)) + 0.8 * max(k4 - 0.5, 0.0), 0.0, 0.95);
    gK = clamp(how.x - 0.030 * (bass - 0.5) * pulse, 0.32, 0.455);
    gStone = how.y * (1.0 - 0.10 * snare * pulse);
    gBar = how.z * (1.0 + 0.35 * kick * pulse) * (1.0 + 0.5 * uFrontLayer);

    // The flight goes on the lows; each temple grows, opens, is passed through, and the next hangs in it.
    float fly = 0.075 * clocks.x + 0.30 * burst * since;
    // Every bar one generation of cubes makes a quarter turn: a cube is then as it was.
    vec3 spin = vec3(0.0);
    float turn = 1.5707963 * ease;
    float who = mod(SND_BAR_COUNT, 3.0);
    spin += turn * vec3(who < 0.5 ? 1.0 : 0.0, who > 0.5 && who < 1.5 ? 1.0 : 0.0, who > 1.5 ? 1.0 : 0.0);
    spin += 0.30 * snare * pulse * vec3(0.0, 1.0, -1.0) + (0.02 + 1.3 * k2 * k2 * k2) * sin(0.31 * clocks.y + vec3(0.0, 2.1, 4.2));
    gRing = vec2(mix(1.7, -1.5, kick), 0.22 * pulse / (1.0 + 0.4 * pulse) * smoothstep(0.0, 0.35, kick));
    gBend = 0.9 * k2 * k2 * k2 + 0.5 * gFoldFlow;
    gBendAt = 0.5 * clocks.y;
    gRough = 0.11 * gFoldChaos;
    gFine = mix(0.42, 0.08, sqrt(k1)) * (1.0 + 0.6 * held) / (1.0 + clamp(uFractal, 0.0, 1.0)) / uCamFocal;
    gAir = 0.60;
    gLevels = SC_LEVELS;
    gCopies = uSpawn > 0.0 ? 2 : 1;
    gTwin = vec3(2.8 - 1.4 * uSpawn, 1.0, -0.4);
    gFlowAt = 0.45 * clocks.y;
    gStir = 0.30 + 0.5 * k2 + 0.18 * mids + 0.25 * gFoldFlow;
    float shell = how.w;
    float yaw = 0.62 * sin(0.85 * bars + 0.5) + 0.2 * clamp(uCamPos.x, -1.5, 1.5);
    float pitch = 0.55 * sin(0.65 * bars + 1.0) + 0.15 * clamp(uCamPos.y, -1.0, 1.0);
    float roll = 0.45 * sin(0.5 * bars) + 0.35 * burst * since;
    yaw *= 1.0 - 0.93 * burst;
    pitch *= 1.0 - 0.93 * burst;
    float wideness = clamp(uSceneView.x, 0.4, 1.0);
    float far = mix(4.6, 3.6, wideness) * mix(0.72, 1.35, k5) * (1.0 - 0.2 * uCamDolly);
    gK2 = 1.0 - 2.0 * gK;
    gNest = mix(0.80, 0.42, k5) * gK2;
    float part = fract(fly);
    // On the drop every temple turns about the way ahead, so all of them stand in one rose.
    vec3 ax = normalize(mix(vec3(0.35, 1.0, 0.25), vec3(0.0, 0.0, 1.0), burst));
    gShell = turnOf(ax, shell);
    gScale = 0.125 * pow(gNest, part);
    gInto = turnOf(ax, -shell * part) * gScale;
    gSpin[0] = turnOf(vec3(0.0, 1.0, 0.0), spin.x);
    gSpin[1] = turnOf(vec3(1.0, 0.0, 0.0), spin.y);
    gSpin[2] = turnOf(vec3(0.0, 0.0, 1.0), spin.z);

    vec3 ro = vec3(0.0, 0.0, -far);
    vec3 rd = normalize(uCamBasis * vec3(uv, uCamFocal));
    mat2 m0 = foldRot(roll), m1 = foldRot(pitch), m2 = foldRot(yaw);
    rd.xy = m0 * rd.xy;
    ro.yz = m1 * ro.yz; rd.yz = m1 * rd.yz;
    ro.xz = m2 * ro.xz; rd.xz = m2 * rd.xz;
    gEye = ro;
    gPx = 2.0 / (uResolution.y * uCamFocal);

    // One loop: the walk, then four taps for the way the surface faces, then a few strides to the light.
    float t = gAir * 0.9;
    float most = clamp(uSteps * 0.50, 24.0, float(SC_STEPS));
    float used = 0.0;
    float reach = 14.0;
    int stage = 0;
    int tap = 0;
    vec3 n = vec3(0.0);
    vec3 at = vec3(0.0);
    vec3 lamp = vec3(0.0);
    float open = 1.0;
    float h = 0.0;
    float lit = 1.0;
    vec4 seen = vec4(0.0);
    vec3 face = vec3(0.0);
    vec3 aura = vec3(0.0);
    for (int i = 0; i < SC_STEPS + 10; i++) {
        vec3 p = ro + rd * t;
        vec3 tet = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        if (stage == 1) p = at + tet * (0.8 * gPx * t + 0.0005);
        else if (stage == 2) p = at + lamp * h;
        gAt = t;
        float d = map(p);
        if (stage == 0) {
            aura += ink(0.5 + 0.10 * sin(9.0 * gCell)) * exp(-11.0 * gBarD) * min(d, 0.12);
            if (d < 1.3 * gPx * t) {
                stage = 1;
                at = p;
                seen = vec4(gWhat, gLevel, gCell, 1.0);
                face = gFace;
                continue;
            }
            t += d;
            used += 1.0;
            if (t > reach || used > most) break;
        } else if (stage == 1) {
            n += tet * d;
            if (++tap < 4) continue;
            n = length(n) > 1.0e-9 ? normalize(n) : -rd;
            stage = 2;
            // (only the great blocks throw a shade)
            gLevels = 4;
            lamp = 0.62 * ro + vec3(0.7, 0.9, 0.0) - at;
            lit = length(lamp);
            lamp /= lit;
            at += n * 0.012 * t;
            h = 0.04 * t;
            if (uShadow <= 0.0) break;
        } else {
            open = min(open, 6.0 * d / h);
            h *= 2.5;
            if (++tap > 7 || open < 0.02 || h > 0.8 * lit) break;
        }
    }
    vec2 sq = m0 * uv * 1.1 + vec2(yaw, pitch);
    float oq = log2(max(length(sq), 0.05)) - gRing.x + 1.4;
    vec2 fl = flow(sq * (1.0 - 1.6 * gRing.y * exp(-6.0 * oq * oq)) * (1.0 + 0.4 * uBackLayer));
    vec3 back = ink(0.30 + 0.35 * fl.x) * (0.10 + 0.55 * fl.y * fl.y) + ink(0.55) * 0.55 * smoothstep(0.92, 1.0, fl.y);
    vec3 col = back;
    if (seen.w > 0.0) {
        float occ = clamp(1.15 - used / most, 0.15, 1.0);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - ndv, 3.0);
        float cell = seen.z + 0.37 * floor(fly);
        // Few hues at once: the stone keeps near one, the light and the gems hold the other side of the wheel.
        float hue = 0.10 * sin(9.0 * cell) + 0.10 * shadeEscape(clamp(face.x, 0.0, 1.0));
        if (seen.x > 0.5) {
            // Glass prisms: dark in the body with the liquid moving in it, bright at the edges, ringed at every size.
            float note = sndChroma(mod(floor(cell * 20.0) * 5.0, 12.0));
            float px = gPx * t * exp2(seen.y);
            float side = min(max(face.x, face.y), 1.2) < 0.97 ? 0.0 : min(face.x, face.y);
            float edge = smoothstep(0.82 - 4.0 * px, 0.98, side);
            // Its end is a window: the nested cut again.
            float cap = 1.0 - smoothstep(0.96, 0.98, max(face.x, face.y));
            float ps = px / max(gBar * gK2, 0.02);
            // (folded eight ways, into a star)
            vec2 st = vec2(max(face.x, face.y), min(face.x, face.y));
            st = vec2(0.9239 * st.x + 0.3827 * st.y, abs(0.9239 * st.y - 0.3827 * st.x));
            vec2 cw = carpet(st, ps);
            edge = max(edge, cap * (smoothstep(0.05 + 2.0 * ps, 0.01, cw.x) + 0.8 * smoothstep(0.88, 0.95, max(face.x, face.y))));
            float w = log2(max(face.z, 0.02)) * 4.0 - 0.6 * clocks.x;
            float ring = smoothstep(0.80, 0.96, abs(fract(w) - 0.5) * 2.0) * smoothstep(0.4, 0.1, px);
            vec2 in_ = flow(at.xy * 0.9 + n.xy * 0.8 + at.z * 0.7);
            vec3 body = mix(ink(hue + 0.44 + 0.22 * in_.x), ink(hue + 0.05), 0.35 * (1.0 - in_.y));
            col = body * (0.07 + 0.42 * in_.y * in_.y) * (0.5 + 0.7 * ndv) * mix(0.5, 1.4, k3);
            col = mix(col, ink(hue + 0.10 + 0.08 * cw.y) * (0.25 + 0.5 * in_.y), 0.75 * cap * step(0.5, cw.y));
            col += ink(hue + 0.50) * (edge * 0.9 + ring * (1.0 - cap) * 0.55) * (0.6 + 1.3 * note * note + 0.5 * mids);
            col += ink(hue + 0.62) * fr * 0.7;
        } else {
            vec3 stone = ink(hue);
            stone *= mix(vec3(1.0), stone, 0.5);
            vec3 gem = ink(hue + 0.46);
            float px = gPx * t * exp2(seen.y);
            float key = max(dot(n, lamp), 0.0) * mix(1.0, clamp(open, 0.0, 1.0), clamp(uShadow, 0.0, 1.0));
            key *= 3.0 / (0.7 + 0.35 * lit * lit);
            // Every face steps in toward its middle, as a temple steps up; the seams are inlaid, a gem is set in it.
            float step_ = face.y * 3.0;
            float rise = abs(fract(step_ + 0.5) - 0.5);
            float seam = smoothstep(0.10 + 3.0 * px, 0.02, rise) * smoothstep(0.35, 0.08, px);
            vec2 cp = carpet(face.xy, px);
            float cut = cp.y > 0.5 ? 1.0 : 0.0;
            float deep = smoothstep(0.35, 0.10, px);
            col = stone * (0.17 + key) * (0.55 + 0.45 * step(0.5, fract(0.5 * step_ + 0.25)) * deep + 0.25 * (1.0 - deep)) * occ;
            col = mix(col, gem * (0.30 + 0.9 * key + 0.8 * hat * step(0.6, fract(cell * 43.7 + SND_ONSET_COUNT * 0.618))) * (0.4 + 0.6 * ndv) * occ, 0.85 * cut * deep * mix(0.5, 1.0, k3));
            col += gem * seam * (0.25 + 0.55 * key) * occ;
            float rim = smoothstep(0.90 - 1.5 * px, 1.0, face.y) * smoothstep(0.5, 0.15, px);
            col += ink(hue + 0.12) * rim * (0.15 + 0.6 * key) * occ;
            col += ink(hue + 0.35) * fr * (0.25 + 0.5 * mids) * occ;
        }
        // The kick is a square ring of light going out through the masonry.
        float m = max(abs(at.x), max(abs(at.y), abs(at.z)));
        float o = log2(max(m, 0.02)) - gRing.x;
        col += ink(hue + 0.48) * 2.2 * gRing.y * exp(-16.0 * o * o) * occ;
        col = mix(back * 0.35, col, exp(-0.024 * t * t));
    }
    col += aura * 0.42 * neonGlow();
    fragColor = foldFinish(col / (1.0 + 0.25 * max(col.r, max(col.g, col.b))), 1.25);
}
