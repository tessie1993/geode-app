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

// Fold Strata: a mountain of agate that is kneaded without end, cut open, with a star-shaped cave going in.
//
// Fractal family: the baker's map, run backwards. Dough is stretched, folded over, stretched and folded again; here
// each point undoes the folds one by one, until it knows which leaf it lies in, how far along and how far across. The
// first fold is a great band that runs up and down through everything; the band is itself a band folded flat, and that
// one again, so there are loops within loops within loops. All the colour is laid down on the unfolded dough, so every
// line of it bends round every fold. The mountain is cut in slabs, one behind the other, each turned against the last.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         the cut goes deeper on it, so the pattern keeps changing; and it fattens the leaves
//   kick         the knife bites deeper for a moment, and a light and a swelling run along the folded band, up one leg,
//                round the bend and down the next
//   snare        the slabs slip against each other like a fault, and back
//   hats         crystals glint along the leaves
//   mids         move the liquid in the walls and behind, and light the brink of the cave
//   notes        every nodule is a pitch class, and its rim lights when that note sounds
//   bar          every fold runs a quarter of the way on to the next place
//   verse        the mountain lies another way every two bars
//   build        a stage to a bar: folded once more; the leaves slide out of the cut; it parts into slabs that wind
//                against each other; all goes thin as paper; and round again, further turned
//   drop         into the cave: star behind star behind star, winding both ways, brink after brink alight
//   section      other minerals, another way to lie
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    how hard the kick, the bass and the snare move it
//   TEXTURE  from a few great folds to leaves folded in leaves folded in leaves, finely banded
//   FLOW     from calm straight beds to beds that sway and folds that wander
//   TONE     other minerals
//   BUILD    from solid rock to thin leaves with light between
//   SPACE    from a crack in close rock to a wide cave through slabs far apart
//
// Complexity (Morph) sends it on through its ways to lie, Formula picks chevrons or long level beds, Warp sways the
// beds, Turbulence crumples them. Spawn opens a second cave, Fractal folds it once more, Front layer brings the
// cut face nearer, Back layer sets the slabs behind further apart, Escape colour bands the leaves from heart to rim; Detail the
// steps. Written from scratch; no code was taken from any published shader.

#define ST_STEPS 72
#define ST_FOLDS 5
#define ST_INKS 12

vec3 gInk[ST_INKS];
float gR;           // half as thick as the great band
float gH;           // how far it runs before it turns back
float gFolds;       // how many times it is folded within itself
float gKnead[ST_FOLDS];
float gFill;        // how much of its room a layer takes: under 1 there is air between
float gFace;        // the cut: nothing stands nearer than this
float gRelief;      // how far the layers stand out of the cut
float gSwell;       // and how much further where the kick goes by
float gPitch;       // from one slab to the next
float gThick;
float gFly;
float gTip;
float gCounter;     // how far each slab is turned against the last
float gSlip;
float gBore;        // the hollow's radius
float gTwinBore;
float gStar;
float gWind;
float gSwing;
float gSwingAt;
float gRough;
vec2 gKick;
float gPx;
float gAt;
float gFine;
float gFlowAt;
float gStir;

// What the last map() found.
float gId;          // which nodule of which band
float gAcross;      // across the layer, -1..1
float gAlong;       // along it
float gHalf;        // its half width in the world
float gCut;         // 1 where the surface is a cut through the layers
float gLight;       // the kick, on its way along the band
float gLip;         // how far from the brink of the hollow
float gGap;         // how near the air between two slabs

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The angle from +x of a point with x >= 0, by a quick curve (within 0.005). */
float angle(vec2 v) {
    float a = abs(v.y), m = max(a, v.x);
    float t = min(a, v.x) / max(m, 1.0e-5);
    float r = t * (0.7853982 + 0.273 * (1.0 - t));
    r = a > v.x ? 1.5707963 - r : r;
    return v.y < 0.0 ? -r : r;
}

/** Where the hollow runs, by depth. */
vec2 way(float z) { return gWind * vec2(0.55 * sin(0.43 * z), 0.45 * sin(0.31 * z + 1.0)); }

float map(vec3 p) {
    float z = p.z + gFly;
    // Slab behind slab, each turned and slipped against the last.
    float slab = floor(z / gPitch);
    float inSlab = abs(z - (slab + 0.5) * gPitch);
    float odd = mod(slab, 2.0) * 2.0 - 1.0;
    vec2 b = p.xy - way(z);
    float br = length(b);
    float turn = atan(b.y, b.x);
    // A star of seven, winding as it goes in, with every second slab wound the other way.
    float lobes = 1.0 + gStar * sin(7.0 * turn + odd * (1.1 * z + gCounter * 7.0)) + 0.10 * sin(2.0 * turn - 0.6 * z);
    float hollow = gBore * lobes - br;
    if (gTwinBore > 0.0) hollow = max(hollow, gTwinBore - length(p.xy - way(z + 5.0) - vec2(1.7, 0.9)));
    vec2 w = p.xy + odd * gSlip * vec2(0.8, -0.6);
    float ang = gTip + gCounter * odd;
    w = foldRot(ang) * w;
    w += gSwing * sin(vec2(0.9, 0.6) * w.yx + vec2(0.50, 0.37) * z + vec2(gSwingAt, 1.6 - gSwingAt));
    if (gRough > 0.0) w += gRough * sin(w.yx * 5.0 + z * 2.0 + gSwingAt);

    // The great band, up and down and up again: a leg to a cell, and a bend round every end.
    float R = gR;
    float full = 2.0 * gH + 3.1415927 * R;
    float leg = floor(w.x / (2.0 * R));
    float even = 1.0 - 2.0 * mod(leg, 2.0);
    vec2 q;
    float bent = abs(w.y) - gH;
    float slope = 1.0;
    if (bent < 0.0) {
        q = vec2(leg * full + even * w.y, even * (w.x - (leg + 0.5) * 2.0 * R));
    } else {
        // Over the top an even leg joins the next, under the bottom an odd one.
        float up = w.y > 0.0 ? 1.0 : -1.0;
        float first = up * even > 0.0 ? leg : leg - 1.0;
        float x = w.x - (first + 1.0) * 2.0 * R;
        float r = length(vec2(x, bent));
        q = vec2((first + 0.5) * full + R * angle(vec2(bent, x)), up * (R - r));
        slope = max(slope, min(R / max(r, 1.0e-3), 2.5));
    }
    float o = fract(q.x / full - gKick.x) - 0.5;
    gLight = gKick.y * exp(-420.0 * o * o);

    // And the band is itself a band folded flat, and that one again: closed loops within loops.
    float id = 0.0;
    float d = abs(q.y) - R * gFill;
    float half_ = R;
    float run = 6.4 * R;
    for (int j = 0; j < ST_FOLDS; j++) {
        float on = clamp(gFolds - float(j), 0.0, 1.0);
        float r2 = 0.5 * half_;
        // Far off, the finest folds close up: a leaf is never thinner than the eye can follow.
        on *= smoothstep(0.7, 1.5, r2 / (gFine * gAt));
        if (on <= 0.0) break;
        float s = q.x / run + gKnead[j];
        float c = floor(s);
        float x = (abs(s - c - 0.5) - 0.5) * run + 2.0 * r2;
        id += on * c * (j == 0 ? 0.31 : 0.17);
        if (x < 0.0) {
            q = vec2((q.y < 0.0 ? -1.0 : 1.0) * (1.5707963 * r2 - x), abs(q.y) - r2);
        } else {
            float r = length(vec2(x, q.y));
            slope = max(slope, min(r2 / max(r, 1.0e-3), 2.5));
            q = vec2(r2 * angle(vec2(x, q.y)), r - r2);
        }
        half_ = mix(half_, r2, on);
        d = mix(d, abs(q.y) - r2 * gFill, on);
        run *= 0.66;
    }
    gId = id;
    gAcross = q.y / half_;
    gAlong = q.x;
    gHalf = half_;
    d /= slope;
    // The layers stand out of the cut by more and less.
    float proud = gRelief * (0.5 + 0.5 * sin(9.0 * id + 0.8 * q.x)) + gSwell * gLight;
    float most = gRelief + gSwell * gKick.y;
    float sides = inSlab - 0.5 * gThick;
    float face = gFace - p.z;
    float cut = max(max(sides, face) - proud, hollow);
    float least = max(max(sides, face) - most, hollow);
    gGap = max(sides, 0.0);
    gLip = -hollow;
    gCut = cut > d ? 1.0 : 0.0;
    float next = max(half_ * (2.0 - gFill) - abs(gAcross) * half_, 0.02) / slope;
    d = max(min(max(d, cut), next), least);
    return min(d, gPitch - inSlab - 0.5 * gThick - most + 0.02) * 0.82;
}

vec2 flow(vec2 q) {
    vec2 w = q;
    for (int i = 0; i < 4; i++) w += gStir * sin(w.yx * 1.6 + vec2(0.0, 1.9) * float(i) + vec2(1.0, -1.0) * gFlowAt * (0.6 + 0.3 * float(i)));
    float v = 0.4 * (w.x + 0.6 * w.y);
    return vec2(v, abs(fract(3.0 * v) - 0.5) * 2.0);
}

/** Four ways it can lie. x its tip, y half thickness, z its run, w the hollow. */
vec4 plan_(float k) {
    k = mod(k, 4.0);
    if (k < 0.5) return vec4(0.15, 0.95, 1.1, 0.75);
    if (k < 1.5) return vec4(1.35, 0.70, 2.1, 1.00);
    if (k < 2.5) return vec4(-0.30, 1.55, 1.6, 0.60);
    return vec4(0.85, 0.80, 0.35, 0.95);
}

void main() {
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

    float tone = 0.52 + 0.012 * clocks.x + 0.23 * SND_SECTION_GLIDE + 0.64 * (k3 - 0.5) + 0.06 * held * climb + 0.66 * burst;
    for (int i = 0; i < ST_INKS; i++) {
        float t = float(i) / float(ST_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(FOLD_TAU * (vec3(0.0, 0.33, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    float g = 1.7 * SND_SECTION_GLIDE + 0.5 * (SND_BAR_COUNT + ease) + 2.4 * gFoldForm;
    vec4 how = mix(plan_(floor(g)), plan_(floor(g) + 1.0), smoothstep(0.45, 1.0, fract(g)));
    how = mix(how, plan_(3.0), gLayerPick.y);
    how = mix(how, vec4(1.45, 0.55, 2.8, 0.80), gLayerPick.z);
    // x how many folds, y how full, z how far the layers stand out, w how much air between the slabs
    vec4 body = vec4(3.7, 0.86, 0.22, 0.30);
    float counter = 0.0;
    if (held > 0.0) {
        // Stage by stage: folded once more; the layers slide out of the cut; it parts into slabs that turn; all goes thin.
        float x = mod(climb, 4.0);
        vec4 a = vec4(4.6, 0.88, 0.12, 0.20);
        vec4 b = vec4(3.4, 0.80, 0.95, 0.30);
        vec4 c = vec4(4.0, 0.84, 0.10, 0.80);
        vec4 d = vec4(3.0, 0.34, 0.45, 0.45);
        vec4 stage = x < 1.0 ? mix(climb < 1.0 ? body : d, a, x) : x < 2.0 ? mix(a, b, x - 1.0) : x < 3.0 ? mix(b, c, x - 2.0) : mix(c, d, x - 3.0);
        body = mix(body, stage, held);
        counter = held * 0.35 * climb;
        how.w = mix(how.w, 0.7 + 0.22 * x, held);
        how.x += 0.3 * climb * held;
    }
    // The drop: the eye goes in, down the hollow, through slab after slab.
    body = mix(body, vec4(3.6, 0.80, 0.06, 0.55), burst);
    how = mix(how, vec4(0.3, 1.05, 0.9, 1.35), burst);
    counter += burst * 0.7854 * bars;

    gR = how.y * mix(1.25, 0.85, k1);
    gH = how.z;
    gFolds = clamp(body.x + 2.8 * (k1 - 0.5) + clamp(uFractal, 0.0, 1.0), 1.0, 5.0);
    gFill = clamp(body.y + (k4 < 0.5 ? 0.22 : 1.1) * (0.5 - k4) + 0.20 * (bass - 0.6) * pulse, 0.16, 0.96);
    gRelief = body.z * (1.0 + 0.8 * uFrontLayer) * mix(0.5, 1.5, k4);
    gFine = mix(0.022, 0.009, k1) / uCamFocal;
    gPitch = mix(3.0, 1.5, burst);
    gThick = gPitch * (1.0 - clamp(body.w * mix(0.6, 1.4, k5) * (1.0 + 0.8 * uBackLayer), 0.08, 0.86));
    // (Never so far that slab meets slab.)
    gRelief = min(gRelief, 0.36 * (gPitch - gThick));
    gSwell = min(0.25, 0.06 * (gPitch - gThick));
    gBore = how.w * mix(0.35, 1.65, k5);
    gTwinBore = 1.1 * uSpawn;
    gWind = 1.0 - 0.45 * burst;
    gStar = mix(0.20, 0.30, burst);
    gTip = how.x;
    gCounter = counter;
    gSlip = 0.75 * snare * pulse;
    gSwing = 0.10 + 0.55 * k2 * k2 + 0.35 * gFoldFlow;
    gSwingAt = 0.45 * clocks.y;
    gRough = 0.14 * gFoldChaos;
    gKick = vec2(1.0 - kick, pulse * smoothstep(0.0, 0.35, kick) / (1.0 + 0.3 * pulse));
    gFlowAt = 0.45 * clocks.y;
    gStir = 0.30 + 0.5 * k2 + 0.18 * mids + 0.25 * gFoldFlow;
    for (int j = 0; j < ST_FOLDS; j++) {
        float k = float(j);
        // The folds run along the bands: on the lows, and one more place at every bar.
        gKnead[j] = 0.37 * k + (mod(k, 2.0) < 0.5 ? 1.0 : -1.0) * (0.05 * clocks.x + 0.25 * bars) + (0.15 + 0.6 * k2) * sin(0.3 * clocks.y + 2.1 * k);
    }

    gFly = 0.16 * clocks.x + burst * (2.2 * since + 0.30 * kick * pulse);
    float far = mix(4.6, 3.7, clamp(uSceneView.x, 0.4, 1.0)) * mix(0.8, 1.25, k5) * (1.0 - 0.2 * uCamDolly);
    gFace = mix(-1.2 - 0.9 * uFrontLayer + 0.45 * kick * pulse, -far - 4.0, burst);
    float yaw = (0.60 * sin(0.85 * bars + 0.5)) * (1.0 - 0.8 * burst) + 0.2 * clamp(uCamPos.x, -1.5, 1.5);
    float pitch = (0.45 * sin(0.65 * bars + 1.0)) * (1.0 - 0.8 * burst) + 0.15 * clamp(uCamPos.y, -1.0, 1.0);
    float roll = 0.35 * sin(0.5 * bars) + 0.25 * burst * since;
    vec3 ro = vec3(0.0, 0.0, -far);
    vec3 rd = normalize(uCamBasis * vec3(uv, uCamFocal));
    mat2 m0 = foldRot(roll), m1 = foldRot(pitch), m2 = foldRot(yaw);
    rd.xy = m0 * rd.xy;
    ro.yz = m1 * ro.yz; rd.yz = m1 * rd.yz;
    ro.xz = m2 * ro.xz; rd.xz = m2 * rd.xz;
    // Inside, the eye keeps to the hollow.
    ro.xy = mix(ro.xy, way(ro.z + gFly), burst);
    gPx = 2.0 / (uResolution.y * uCamFocal);

    gAt = 1.0;
    float t = 0.05;
    float most = clamp(uSteps * 0.70, 28.0, float(ST_STEPS));
    float used = 0.0;
    float reach = 16.0;
    int tap = 0;
    bool met = false;
    vec3 n = vec3(0.0), at = vec3(0.0);
    vec4 seen = vec4(0.0);
    vec4 more = vec4(0.0);
    float air = 0.0;
    for (int i = 0; i < ST_STEPS + 4; i++) {
        vec3 p = ro + rd * t;
        vec3 tet = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        if (met) p = at + tet * (0.8 * gPx * t + 0.0005);
        gAt = max(t, 1.0);
        float d = map(p);
        if (!met) {
            air += min(d, 0.25) * smoothstep(0.0, 0.25, gGap);
            if (d < gPx * t) {
                met = true;
                at = p;
                seen = vec4(gId, gAcross, gAlong, 1.0);
                more = vec4(gHalf, gCut, gLight, gLip);
                continue;
            }
            t += d;
            used += 1.0;
            if (t > reach || used > most) break;
        } else {
            n += tet * d;
            if (++tap > 3) break;
        }
    }
    vec2 fl = flow((m0 * uv * 1.1 + vec2(yaw, pitch)) * (1.0 + 0.4 * uBackLayer));
    vec3 back = ink(0.30 + 0.35 * fl.x) * (0.08 + 0.5 * fl.y * fl.y) + ink(0.55) * 0.5 * smoothstep(0.92, 1.0, fl.y);
    vec3 col = back;
    if (seen.w > 0.0) {
        n = length(n) > 1.0e-9 ? normalize(n) : -rd;
        float occ = clamp(1.15 - 1.1 * used / most, 0.10, 1.0);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - ndv, 3.0);
        vec3 lamp = ro + vec3(1.8, 2.0, 0.8) - at;
        float lit = length(lamp);
        float key = max(dot(n, lamp / lit), 0.0) * 3.6 / (0.8 + 0.25 * lit * lit);
        float px = gPx * t / more.x;
        float hue = 0.12 * sin(7.0 * seen.x) + 0.05 * sin(1.3 * seen.z) + 0.35 * shadeEscape(abs(seen.y));
        float note = sndChroma(mod(floor(seen.x * 13.0), 12.0));
        float bands = mix(1.5, 4.0, k1);
        if (more.y > 0.5) {
            // Agate: bands along the layer, pale seams between, a dark heart.
            float a = abs(seen.y) / max(gFill, 0.1);
            float b = a * bands + 0.10 * sin(2.0 * seen.z);
            float f = fract(b);
            float soft = clamp(4.0 * px * bands, 0.04, 0.5);
            float seam = smoothstep(0.5 - 0.30 - soft, 0.5, abs(f - 0.5)) * smoothstep(0.5, 0.15, px * bands);
            float alt = mod(floor(b), 2.0);
            vec3 stone = ink(hue + 0.05 * floor(b));
            stone *= mix(vec3(1.0), stone, 0.7);
            vec3 gem = ink(hue + 0.45);
            gem *= mix(vec3(1.0), gem, 0.4);
            col = mix(stone, gem, 0.8 * alt) * (0.07 + 0.80 * key) * (0.55 + 0.45 * (1.0 - alt));
            // Each second band is beaded, finer than the folds and folded with them.
            float bead = abs(fract(0.8 * seen.z / more.x + 0.5 * floor(b)) - 0.5) + abs(f - 0.5);
            float fine = smoothstep(0.30, 0.08, px * bands);
            col = mix(col, mix(ink(hue + 0.12), gem, 1.0 - alt) * (0.16 + 0.9 * key), 0.8 * fine * smoothstep(0.42, 0.42 - clamp(6.0 * px * bands, 0.03, 0.2), bead));
            col += ink(hue + 0.18) * seam * (0.06 + 0.45 * key);
            float rim = smoothstep(0.80 - 2.0 * px, 0.98, a);
            col += ink(hue + 0.5) * rim * (0.22 + 0.45 * key + 0.8 * note * note);
        } else {
            // The sheets themselves: marbled, and lit from between.
            float deep = at.z + gFly;
            vec2 m = flow(vec2(seen.z * 0.7 + seen.x, 0.9 * deep));
            float grow = abs(fract(3.0 * deep + 0.9 * m.x + 0.4 * sin(2.0 * seen.z)) - 0.5) * 2.0;
            col = mix(ink(hue + 0.05), ink(hue + 0.40), m.y) * (0.05 + 0.5 * key) * (0.3 + 0.7 * m.y);
            col += ink(hue + 0.15) * smoothstep(0.70, 0.96, grow) * smoothstep(0.30, 0.05, gPx * t * 6.0) * (0.10 + 0.5 * key);
            col += ink(hue + 0.5) * smoothstep(0.86, 0.98, m.y) * (0.35 + 0.5 * mids);
            col += ink(hue + 0.6) * fr * 0.4;
        }
        col *= occ;
        col += ink(hue + 0.52) * more.z * 0.8 * occ;
        // The brink of the hollow burns, slab after slab; in the drop it is what is seen first.
        float lip = max(more.w, 0.0);
        col *= mix(1.0, 0.35 + 0.65 * exp(-1.6 * lip), burst);
        col += ink(0.55 + 0.25 * mod(floor((at.z + gFly) / gPitch), 2.0)) * (0.35 + 0.65 * burst) * exp(-lip / (0.02 + 1.2 * gPx * t)) * (0.7 + 0.5 * mids);
        // Crystals in the seams.
        vec2 gs = vec2(seen.z * 9.0, seen.y * 3.0 + at.z * 9.0);
        float spark = fract(sin(dot(floor(gs), vec2(12.99, 78.23)) + 3.1 * SND_ONSET_COUNT) * 4375.5);
        gs = fract(gs) - 0.5;
        col += ink(hue + 0.3) * 2.0 * hat * step(0.94, spark) * smoothstep(0.3, 0.0, length(gs));
        // The deeper in, the darker, down to a glow.
        col = mix(back * 0.22, col, exp(-mix(0.016, 0.028, burst) * t * t));
    }
    col += ink(0.55) * 0.34 * air / (1.0 + 2.0 * air) * neonGlow();
    fragColor = foldFinish(col / (1.0 + 0.25 * max(col.r, max(col.g, col.b))), 1.10);
}
