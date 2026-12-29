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

// Fold Spire: two cathedrals, one standing and one hanging, whose points meet at a star; and both keep growing out of it.
//
// Fractal family: a tetrahedral KIFS (kaleidoscopic iterated folds), opened up. Three mirrors set three young towers
// round an old one; then all is made larger, turned by one whorl and folded again. The point of the tower is where the
// fold leaves everything as it was, so growing by one fold and turning by one whorl gives the same tower again: it can
// rise and unscrew for ever and never repeat a frame. The tilt of the three mirrors is the whole architecture: nearly
// upright they make a whole city of steeples, tipped further great leaning thorns, at the tetrahedron's own angle a
// pagoda, past it one crocketed steeple. How much smaller the young are, how thick, and the turn between whorls glide as well.
// Every tower has six sides, a buttress to a corner and lancet windows, at every size, and behind it all stands a rose window whose rings
// open outward at the pace of the climb, its glass filled with one marbled liquid.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         the climb runs on it, and it thickens the towers
//   kick         a hoop runs out from the star through towers, rose window and liquid; the points spring apart
//   snare        a quarter turn of the screw, and back
//   mids         stir the liquid and light the edges
//   notes        every generation of towers is a pitch class: its windows burn when that note sounds
//   hats         single windows flash
//   verse        another order of building every two bars; for a while four towers meet in place of two
//   build        a stage to a bar: drawn into needles; screwed tight; hung in chains; thrown wide with four towers; and
//                round again, wound tighter each time
//   drop         six great spires burst out of the star and stand in a ring, seen from beneath, and the climb runs away
//   section      other colours, another order to start from
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    how hard the kick, the bass and the snare move it
//   TEXTURE  from great plain blocks to towers on towers on towers, cut and leaded
//   FLOW     from straight masonry to towers that sway and screw in a wild liquid
//   TONE     from cold stone to glass full of fire, in other colours
//   BUILD    from bare masts to a wood of thorns
//   SPACE    from long thin towers racing into the deep to a wide round clearing about the star
//
// Complexity (Morph) sends it on through its orders, Formula picks the star or the chain, Warp bends the towers and
// stirs the liquid, Turbulence roughens the stone. Spawn sets a second pair beside the first, Fractal draws finer
// towers, Front layer parts the points, Back layer scales the rose window, Soft shadows the lamp's shade, Escape colour
// a second hue toward the star; Detail the steps. Written from scratch; no code was taken from any published shader.

#define SP_MAX_STEPS 64
#define SP_FOLDS 11
#define SP_INKS 24

vec3 gInk[SP_INKS];
vec2 gCone;        // the half angle of a tower, cosine and sine
float gGap;        // from the star in the middle to the first point
vec3 gMirror[3];   // the three mirrors that set young towers round an old one
vec3 gInto;        // the climb: cosine, sine and growth of the first step
vec3 gNext;        // cosine, sine and growth of each fold on
float gTwist;      // the turn from one whorl to the next
float gLogS;
vec2 gArms;        // how many towers meet, now and next
float gArmMix;
vec2 gRing;        // the kick: how far out (octaves), how strong
float gBend;
float gBendAt;
float gRough;
float gInvert;     // 0 as built .. 1 turned inside out; below 0 the middle opens into a clearing
float gCut;        // the smallest tower drawn, by how large it looks: the same on every screen
float gCarve;      // how deep the masonry is cut
float gPx;
float gAt;
int gCopies;
vec3 gTwin;
float gTone;
float gRise;
float gFlowAt;
float gStir;
float gRoseN;

// What the last map() was nearest to.
float gLevel;
vec2 gPlace;       // on that tower: round it, down it (in storeys)
float gDown;       // how far below its point

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}

/** n towers (even) with their points together round the middle, each the mirror of the next: the one p stands by. */
vec2 arms(float a, float r, float n) {
    float u = a * n / FOLD_TAU;
    float k = floor(u + 0.5);
    float f = (u - k) * (mod(k, 2.0) < 0.5 ? 1.0 : -1.0) * FOLD_TAU / n;
    return r * vec2(sin(f), cos(f));
}

float spires(vec3 p) {
    float r = max(length(p), 0.02);
    float back = 1.0;
    if (gInvert != 0.0) {
        // Turned inside out, by way of a shell: what was at the points goes to the far edge of everything.
        float k = pow(r * 0.5, -2.0 * gInvert);
        p *= k;
        back = 1.0 / (k * (1.0 + 2.0 * max(-gInvert, 0.0)));
        r *= k;
    }
    float o = log2(r) - gRing.x;
    p *= 1.0 - gRing.y * exp(-7.0 * o * o);
    p.xz += gBend * sin(vec2(1.1, 0.9) * p.y + vec2(gBendAt, 1.7 - gBendAt)) * smoothstep(0.2, 1.8, r);
    if (gRough > 0.0) p += gRough * sin(p.yzx * 5.0 + vec3(gBendAt, 2.1, 4.2 - gBendAt)) * min(r, 1.0);
    float a = abs(p.x) + abs(p.y) > 1.0e-5 ? atan(p.x, p.y) : 0.0;
    float rr = length(p.xy);
    vec2 h = arms(a, rr, gArms.x);
    if (gArmMix > 0.0) h = mix(h, arms(a, rr, gArms.y), gArmMix);
    vec3 q = vec3(h.x, gGap - h.y, p.z) * gInto.z;
    q.xz = vec2(gInto.x * q.x - gInto.y * q.z, gInto.y * q.x + gInto.x * q.z);
    float s = gInto.z;
    float d = 1.0e3;
    float fine = gAt * gCut;
    vec3 best = q;
    float bs = s;
    for (int i = 0; i < SP_FOLDS; i++) {
        float c = (length(q.xz) * gCone.x + q.y * gCone.y) / s;
        // The same tower is met again at every fold: only a new one counts.
        if (c < d - 0.0005 * gAt) { d = c; gLevel = float(i); best = q; bs = s; }
        if (i > 2 && 1.0 < s * fine) break;
        for (int j = 0; j < 3; j++) q -= 2.0 * min(dot(q, gMirror[j]) + 1.0, 0.0) * gMirror[j];
        q.xz = vec2(gNext.x * q.x - gNext.y * q.z, gNext.y * q.x + gNext.x * q.z);
        q *= gNext.z;
        s *= gNext.z;
    }
    float down = max(-best.y, 1.0e-4);
    gDown = down / bs;
    if (d < 0.12 * gDown) {
        // Six sided, a buttress up every corner and a moulding at every storey: all the same at every size.
        float st = log2(down) / gLogS;
        float th = atan(best.z, best.x) - gTwist * st;
        gPlace = vec2(th, st);
        float side = abs(fract(th * 6.0 / FOLD_TAU) - 0.5) * 2.0;
        d -= gDown * (0.15 * gCone.y * side * side + gCarve * (smoothstep(0.74, 0.90, side) + 0.8 * smoothstep(0.70, 0.95, abs(fract(2.0 * st) - 0.5) * 2.0)));
    }
    return d * back * 0.82;
}

float map(vec3 p) {
    float d = 1.0e3;
    vec4 was = vec4(0.0);
    // The world, and Spawn's second one, its middle elsewhere: one call in a loop.
    for (int i = min(int(uLife), 0); i < gCopies; i++) {
        float e = i == 0 ? spires(p) : 0.5 * spires((p - gTwin) * 2.0);
        if (e < d) { d = e; was = vec4(gLevel, gPlace, gDown); }
    }
    gLevel = was.x; gPlace = was.yz; gDown = was.w;
    return d;
}

/** The one liquid under it all: marbled bands, warp fed by warp. x the band, y how near an edge, z a second hue. */
vec3 flow(vec2 q) {
    float r = length(q);
    float o = log2(max(r, 0.03)) - gRing.x + 1.6;
    q *= 1.0 - 2.0 * gRing.y * exp(-5.0 * o * o);
    vec2 w = q * 1.3;
    for (int i = 0; i < 4; i++) w += gStir * sin(w.yx * 1.6 + vec2(0.0, 2.1) * float(i) + vec2(1.0, -1.0) * gFlowAt * (0.7 + 0.25 * float(i)));
    float v = 0.35 * (w.x - 0.7 * w.y);
    return vec3(v, abs(fract(3.0 * v) - 0.5) * 2.0, 0.2 * (w.y + q.x));
}

/** A lancet window in a cell (x -0.5..0.5, y 0..1): below 0 in the glass. */
float lancet(vec2 c, float wide) {
    float up = max(c.y - 0.5, 0.0);
    float x = abs(c.x) + 1.25 * up * up + 0.55 * up;
    return max(x - wide, 0.10 - c.y);
}

/** The rose window that stands behind it all: rings of lancets that open outward with the climb. */
vec3 rose(vec2 q, vec3 fl) {
    float r = max(length(q), 1.0e-3);
    float a = atan(q.x, q.y) / FOLD_TAU;
    float ring = log2(r) * 1.15 - gRise;
    float row = floor(ring);
    vec2 c = vec2(a * gRoseN + 0.5 * row + 0.12 * fl.x, ring - row);
    float id = floor(c.x);
    c.x = fract(c.x) - 0.5;
    float e = 3.0 / (uResolution.y * r);
    float d = lancet(c, 0.34);
    // Three lights to a window, the middle one taller, with a star over them.
    float mid = abs(c.x) < 0.075 ? 0.0 : 1.0;
    float small = lancet(vec2(abs(c.x) - 0.15 * mid, c.y * (1.55 + 0.45 * mid) - 0.06), 0.052);
    vec3 glass = ink(0.46 + 0.05 * row + 0.25 * fl.x) * (0.30 + 0.55 * fl.y);
    vec3 deep = ink(0.05 + 0.30 * fl.x + 0.5 * fl.z) * (0.14 + 0.42 * fl.y * fl.y);
    vec3 col = mix(deep, glass * 0.55, smoothstep(0.02 + e, -0.02 - e, d) * 0.8);
    col = mix(col, ink(0.62 + 0.3 * fl.x) * 0.9 * fl.y, smoothstep(0.01 + e, -0.01 - e, small));
    col += ink(0.40 + 0.03 * row) * 0.6 * smoothstep(0.035 + e, 0.0, abs(d)) * smoothstep(0.25, 0.05, e);
    col += ink(0.30 + 0.5 * fl.x) * 0.35 * smoothstep(0.93, 1.0, fl.y);
    return col * smoothstep(0.0, 0.3, r) * 0.62;
}

/** The five orders it is built in: how the young lean, how much each is smaller, how thick, how turned. */
vec4 order(float k) {
    k = mod(k, 5.0);
    if (k < 0.5) return vec4(0.955, 2.00, 0.25, 0.70);  // a pagoda
    if (k < 1.5) return vec4(0.70, 2.50, 0.13, 0.80);   // stars on a mast
    if (k < 2.5) return vec4(1.16, 1.90, 0.21, 0.52);   // one great steeple, crocketed
    if (k < 3.5) return vec4(0.25, 2.00, 0.18, 0.20);   // a city of steeples
    return vec4(0.40, 2.30, 0.20, 1.05);                // steeples leaning out from a rock
}

/** x carried through its plateaus: still for most of a step, over to the next in the last part of it. */
vec4 orderAt(float x) {
    return mix(order(floor(x)), order(floor(x) + 1.0), smoothstep(0.45, 1.0, fract(x)));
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

    // A build climbs by its bars, each step done early in its bar; the drop lets go of it at a rush.
    float climb = SND_CLIMB;
    float held = SND_IN_BUILD;
    float since = SND_SECTION_BARS + phase;
    float burst = SND_IN_DROP;

    gTone = 0.15 + 0.012 * clocks.x + 0.23 * SND_SECTION_GLIDE + 0.64 * (k3 - 0.5) + 0.06 * held * climb + 0.70 * burst;
    for (int i = 0; i < SP_INKS; i++) {
        float t = float(i) / float(SP_INKS) + gTone;
        vec3 c = 0.5 + 0.5 * cos(FOLD_TAU * (vec3(0.0, 0.33, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    // The order it is built in: half a step to a bar of verse, another start to each section.
    float g = 1.7 * SND_SECTION_GLIDE + 0.5 * (SND_BAR_COUNT + ease) + 2.6 * gFoldForm + 0.05 * clocks.y;
    vec4 how = orderAt(g);
    // Formula: as the song has it, then the open star, then the chains.
    how = mix(how, order(1.0), gLayerPick.y);
    how = mix(how, vec4(0.955, 1.90, 0.16, 0.40), gLayerPick.z);
    if (held > 0.0) {
        // Stage by stage: drawn into needles, screwed tight, hung in chains, thrown wide, and round again wound tighter.
        float x = mod(climb, 4.0);
        vec4 a = vec4(1.12, 2.0, 0.13, 1.05);
        vec4 b = vec4(0.88, 1.75, 0.20, 1.75);
        vec4 c = vec4(0.955, 2.2, 0.12, 0.35);
        vec4 d = vec4(1.06, 2.1, 0.19, 0.45);
        vec4 stage = x < 1.0 ? mix(climb < 1.0 ? how : d, a, x) : x < 2.0 ? mix(a, b, x - 1.0) : x < 3.0 ? mix(b, c, x - 2.0) : mix(c, d, x - 3.0);
        stage.w += 0.12 * climb;
        how = mix(how, stage, held);
    }
    vec4 open_ = mix(vec4(0.98, 2.00, 0.24, 1.05), vec4(0.60, 2.40, 0.20, 0.80), 0.5 - 0.5 * cos(1.5708 * (SND_BAR_COUNT + ease)));
    how = mix(how, open_, burst);
    // BUILD leans the young ones: from bare masts to a wood of thorns.
    how.x += (k4 < 0.5 ? 0.55 : 0.75) * (0.5 - k4);
    how.x = clamp(how.x, 0.22, 1.35);
    how.z = clamp(how.z * mix(0.65, 1.35, k4) * (1.0 + 0.22 * (bass - 0.5) * pulse), 0.05, 0.5);
    how.w += 0.28 * snare * pulse + (0.05 + 0.9 * k2 * k2) * sin(0.33 * clocks.y);

    gRise = 0.30 * clocks.x + 0.9 * burst * since;
    gFlowAt = 0.45 * clocks.y;
    gStir = 0.30 + 0.45 * k2 + 0.18 * mids + 0.25 * gFoldFlow;
    gRoseN = 12.0;
    gRing = vec2(mix(2.4, -1.6, kick), 0.13 * pulse * smoothstep(0.0, 0.35, kick));
    // How many towers meet: two, tip to tip; four for a while in a verse; six on the drop.
    float four = max(held * smoothstep(3.0, 4.0, climb), (1.0 - held) * (1.0 - smoothstep(0.0, 1.0, abs(mod(SND_BAR_COUNT + ease, 8.0) - 6.0))));
    // (By way of the four, whichever it was at, so none of them comes from nowhere.)
    four = max(four, smoothstep(0.0, 0.3, burst));
    gArms = burst > 0.3 ? vec2(4.0, 6.0) : vec2(2.0, 4.0);
    gArmMix = burst > 0.3 ? smoothstep(0.3, 1.0, burst) : four;
    float many = four;
    gGap = 0.20 + 0.10 * held + 0.16 * burst + 0.14 * kick * pulse;
    gGap *= 1.0 + 0.4 * uFrontLayer;
    gCut = mix(0.24, 0.045, sqrt(k1)) * (1.0 + 1.9 * burst) / (1.0 + clamp(uFractal, 0.0, 1.0)) / uCamFocal;
    gCarve = 0.045 * k1 + 0.012;
    gInvert = (k5 < 0.5 ? 0.62 : 0.80) * (0.5 - k5);
    gBend = 0.95 * k2 * k2 * k2 + 0.35 * gFoldFlow;
    gBendAt = 0.5 * clocks.y;
    gRough = 0.14 * gFoldChaos;
    gCopies = uSpawn > 0.0 ? 2 : 1;
    gTwin = vec3(2.6 - 1.2 * uSpawn, 0.8, 0.6);

    float wide = clamp(uSceneView.x, 0.4, 1.0);
    float far = mix(3.4, 5.7, k5) * (1.0 + 0.16 * sin(0.8 * bars)) * mix(1.25, 1.0, wide) * (1.0 - 0.22 * uCamDolly) * (1.0 - 0.10 * held);
    float pitch = (0.62 * sin(0.9 * bars + 0.4) + 0.15 * clamp(uCamPos.y, -1.0, 1.0)) * (1.0 - 0.75 * many);
    // Between the standing city and the hanging one the eye keeps level, or it would be up among the steeples.
    pitch *= mix(0.25, 1.0, smoothstep(0.25, 0.70, how.x));
    float yaw = mix(0.45 * bars + 0.05 * clocks.y + 0.25 * clamp(uCamPos.x, -1.5, 1.5), 0.35 * sin(0.9 * bars), many);
    float roll = 0.42 * sin(0.75 * bars + 1.0) * (1.0 - 0.5 * held) + 0.5 * burst * since * 0.4;

    gTwist = how.w;
    gLogS = log2(how.y);
    gCone = vec2(cos(how.z), sin(how.z));
    for (int j = 0; j < 3; j++) {
        float a = FOLD_TAU * float(j) / 3.0;
        gMirror[j] = vec3(-cos(a) * cos(how.x), sin(how.x), -sin(a) * cos(how.x));
    }
    float part = fract(gRise);
    gInto = vec3(cos(gTwist * part), -sin(gTwist * part), 0.13 * exp2(-part * gLogS));
    gNext = vec3(cos(gTwist), sin(gTwist), how.y);

    vec3 ro = vec3(0.0, 0.0, -far);
    vec3 rd = normalize(uCamBasis * vec3(uv, uCamFocal));
    mat2 m0 = foldRot(roll), m1 = foldRot(pitch), m2 = foldRot(yaw);
    rd.xy = m0 * rd.xy;
    ro.yz = m1 * ro.yz; rd.yz = m1 * rd.yz;
    ro.xz = m2 * ro.xz; rd.xz = m2 * rd.xz;
    gPx = 2.0 / (uResolution.y * uCamFocal);
    // (Further off while the ring of six is opening, and sweeps past the eye.)
    float t = (0.35 + 1.4 * burst * (1.0 - burst)) * far;
    bool hit = false;
    float used = 0.0;
    float most = clamp(uSteps * 0.62, 24.0, float(SP_MAX_STEPS));
    float near = 1.0;
    for (int i = 0; i < SP_MAX_STEPS; i++) {
        if (t > 2.6 * far || float(i) > most) break;
        gAt = t;
        float d = map(ro + rd * t);
        if (d < gPx * t) { hit = true; break; }
        near = min(near, d / t);
        t += d;
        used += 1.0;
    }
    vec3 heart = mix(vec3(1.0, 0.78, 0.45), ink(0.1), 0.45);
    vec2 sq = m0 * uv + 0.22 * vec2(sin(yaw), pitch);
    vec3 fl = flow(sq);
    vec3 back = rose(sq * (1.0 + 0.4 * uBackLayer), fl);
    // The towers stand in their own shade.
    back *= mix(0.55, 1.0, smoothstep(0.0, 0.05, near));
    vec3 col = back;
    if (hit) {
        float lev = gLevel + floor(gRise);
        vec2 pl = gPlace;
        float down = gDown;
        vec3 p = ro + rd * t;
        vec3 g3 = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 o = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            g3 += o * map(p + o * (0.8 * gPx * t + 0.0005));
        }
        vec3 n = length(g3) > 1.0e-9 ? normalize(g3) : -rd;
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - ndv, 3.0);
        float l = length(p);
        float in_ = max(dot(n, -p / l) * 0.8 + 0.2, 0.0);
        vec3 lamp = vec3(-0.5, 0.65, -0.6);
        lamp.xz = m2 * lamp.xz;
        lamp = normalize(lamp);
        float key = max(dot(n, lamp), 0.0);
        float occ = clamp(1.15 - used / most, 0.15, 1.0);
        if (uShadow > 0.0 && key > 0.0) {
            // Soft shadows: a few strides toward the lamp.
            float open = 1.0;
            float h = 0.03 * t;
            for (int i = min(int(uLife), 0); i < 6; i++) {
                open = min(open, 7.0 * map(p + n * 0.01 * t + lamp * h) / h);
                h *= 1.75;
                if (open < 0.02) break;
            }
            key *= 1.0 - clamp(uShadow, 0.0, 1.0) * (1.0 - clamp(open, 0.0, 1.0));
        }
        // Its windows, six round and three to a storey, stained by the generation of the tower they are in.
        vec2 c = vec2(pl.x * 6.0 / FOLD_TAU, pl.y * 2.0);
        vec2 id = floor(c);
        c = fract(c) - vec2(0.5, 0.0);
        float fine = gPx * t / (0.20 * down);
        float w = lancet(c, 0.28);
        float seen = smoothstep(0.24, 0.07, fine);
        float glass = smoothstep(0.02 + fine, -0.02 - fine, w) * seen;
        float lead = smoothstep(0.05 + fine, 0.0, abs(w)) * seen * smoothstep(0.05, 0.3, k1);
        // Few hues at a time: a generation is a step along the palette, and a pitch class that lights it.
        float hue = 0.10 * sin(1.7 * lev) + 0.05 * sin(1.3 * pl.y + lev) + 0.25 * shadeEscape(1.0 / (1.0 + 0.6 * l));
        float note = sndChroma(mod(lev * 5.0, 12.0));
        vec3 stone = ink(hue);
        stone *= mix(vec3(1.0), stone, 0.5);
        stone *= 0.35 + 0.65 * smoothstep(0.0, 0.6, 1.0 - abs(c.x) * 0.6 * 2.0);
        // TONE: from cold stone with lit seams to towers of solid fire.
        col = (stone * (0.04 + 0.95 * key) + (0.35 * stone + 0.35 * heart * stone) * 2.6 * in_ / (0.5 + 0.9 * l * l)) * occ * occ * mix(1.35, 0.75, k3);
        vec3 fire = ink(0.5 * hue + 0.46 + 0.05 * sin(id.y * 1.7 + lev));
        float blink = hat * step(0.72, fract(sin(dot(id, vec2(12.99, 78.23)) + SND_ONSET_COUNT) * 437.5));
        col = mix(col, fire * (0.25 + 0.65 * ndv) * (0.35 + 1.1 * k3 + 0.9 * note * note + 1.4 * blink), glass * 0.92);
        col += mix(fire, stone, 0.35) * lead * (0.15 + 0.6 * key + 0.6 * note) * occ;
        col += ink(hue + 0.30) * fr * (0.35 + 0.5 * mids) * occ;
        // The kick is a hoop of light going out along them.
        float o = log2(max(l, 0.05)) - gRing.x;
        col += fire * 1.7 * gRing.y * exp(-14.0 * o * o) * occ * (0.3 + 0.7 * ndv);
        col = mix(back * 0.7, col, exp(-0.05 * max(t - far, 0.0) * max(t - far, 0.0)));
        // Nothing lights right at the eye.
        col *= mix(smoothstep(0.3 * far, 0.55 * far, t), 1.0, min(4.0 * burst * (1.0 - burst), 1.0));
    }
    // The star between the points.
    float past = length(cross(rd, ro));
    float size = 0.012 * (1.0 + 1.3 * kick * pulse + 0.8 * burst);
    col += heart * size / (past * past + 0.02) * neonGlow();
    fragColor = foldFinish(col / (1.0 + 0.25 * max(col.r, max(col.g, col.b))), 1.25);
}
