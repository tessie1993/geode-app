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

// Fluor Weave: rods in four directions that lock through one another and never touch, each a rope of glowing tubes.
//
// Fractal family: the cubic rod packings, wound. Four families of parallel rods run along the four long ways of a cube, each
// in a net of triangles, and every rod passes every other at the same distance (wvMap finds the nearest in each family; the
// four are one, seen in a mirror). A rod is three tubes wound round each other, a tube three threads.
// Space may be drawn out along the way we go: no rod ever meets another however far it is drawn, so the weave shears from a
// flat cloth through the cube to a sheaf of long cables, all of one piece.
// Far off, rods that run one way meet in a point: the sky is four fans of threads, over and under.
//
// Music: each direction is an instrument. Bass runs as slow broad light up the first, mids up the second, the melody lights
// its own rods in the third, treble and hats bead the fourth. The kick is a front that runs outward and swells every rope;
// the snare lets the threads spring. Verse: two directions burn, two only glimmer. The build presses the cloth flat and
// lights another direction; drop: it is drawn out into cables and three mirrors close round our way, so every cable meets its own
// reflection and the weave is one great star that we fly down.
//
// Morph draws the weave out, Formula winds the other way, Warp and Turbulence bend the rods, Spawn thickens the tubes,
// Fractal winds the threads finer, Front layer the ropes' girth, Back layer the fans, Soft shadows how dark dark glass is,
// Escape colour how far the four hues stand apart.
// The knobs: 0 PULSE how strongly light runs and ropes swell; 1 TEXTURE smooth tubes to threads; 2 FLOW how the rods bend and
// we drift; 3 TONE the hues, neon to haze; 4 BUILD tight rope to open coil; 5 SPACE from close among the rods to far back.
//
// Cost: one march with its glow, one call of the map, normals in the same loop. Own code.

#define WV_TAU 6.2831853
#define WV_STEPS 90
#define WV_INKS 12

vec3 gInk[WV_INKS];
vec4 gHue;          // the four directions
float gHaze;        // and the dark between them
vec3 gC;            // where we are, in cells
float gCell;
float gLong;        // how far the weave is drawn out
vec3 gA, gB, gD;    // a rod's own frame: across, across, along
vec2 gNet;          // the net its family stands in
float gStep;        // one turn of the count, along
float gRope;        // how far out the tubes lie
float gTube;
float gTurns, gTurnsAt;
float gFine;        // how far a tube is parted into threads
float gSpring;
vec4 gLit;          // how much of each direction burns
vec4 gRun;          // how strongly its light runs now
vec4 gAtRun;        // and where
float gRingAt, gRingOn;
float gBend, gBendAt;
float gPx;
float gMirror;      // how far off the mirrors stand

// What the map last found.
float gWay;         // which direction
vec4 gLocal;        // across the tube, along the rod, and which rod
float gStrand;
float gAhead;       // how far along the rod from us

mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float hash2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float frontOf(float r) { float x = r - gRingAt; return gRingOn * exp(-0.6 * x * x); }

/** How brightly a rod burns, at `s` along it and `ahead` of us; when the ropes are drawn out the light runs closer together. */
float burning(float way, float rod, float s, float ahead) {
    s += 2.6 * SND_IN_DROP * ahead;
    vec4 w = vec4(equal(vec4(way), vec4(0.0, 1.0, 2.0, 3.0)));
    float lit = dot(w, gLit);
    float on = smoothstep(rod - 0.10, rod + 0.10, lit * 1.2 - 0.1);
    float x = fract(0.5 * s + dot(w, gAtRun) + rod * 7.0) - 0.5;
    float broad = way < 0.5 ? 10.0 : (way < 1.5 ? 26.0 : (way < 2.5 ? 14.0 : 60.0));
    float run = exp(-broad * x * x) + (way > 2.5 ? 0.6 * pow(0.5 + 0.5 * cos(WV_TAU * 6.0 * (0.5 * s + dot(w, gAtRun))), 6.0) : 0.0);
    float note = way > 1.5 && way < 2.5 ? sndChroma(floor(rod * 12.0)) : 0.0;
    on = mix(0.24, 1.0, on);
    return on * (mix(0.34, 0.16, SND_IN_DROP) + mix(1.5, 2.0, SND_IN_DROP) * dot(w, gRun) * run + 0.8 * note * note * SND_PRESENCE);
}

/** At the drop three mirrors slide in from far off and close round our way: the cables meet their own reflections. */
vec2 mirrors(vec2 p, float w) {
    p = w - abs(w - p);
    float over = max(p.x - p.y - 1.4 * w, 0.0);
    return p - vec2(over, -over);
}

float wvMap(vec3 p) {
    float near_ = length(p);
    float swell = frontOf(near_);
    p.xy = mirrors(p.xy, gMirror);
    p += gBend * sin(vec3(0.41, 0.37, 0.29) * p.yzx + vec3(0.0, 2.0, 4.0) + gBendAt);
    vec3 at = (gC * vec3(1.0, 1.0, gLong)) * gCell;
    float d1 = 1e3, d2 = 1e3;
    vec4 found = vec4(0.0);
    float way = 0.0, along = 0.0;
    for (int i = 0; i < 4; i++) {
        // The four directions are one, seen in two mirrors.
        vec2 m = vec2((i & 1) == 0 ? 1.0 : -1.0, (i & 2) == 0 ? 1.0 : -1.0);
        vec3 o = i == 0 ? vec3(0.0) : (i == 1 ? vec3(0.0, 0.5, 0.0) : (i == 2 ? vec3(0.0, 0.0, 0.5) : vec3(0.5, 0.0, 0.0)));
        vec3 q = p + at - o * vec3(1.0, 1.0, gLong) * gCell;
        q.xy *= m;
        vec2 x = vec2(dot(q, gA), dot(q, gB)) / gNet;
        vec2 c0 = floor(x + 0.5), c1 = floor(x) + 0.5;
        vec2 x0 = (x - c0) * gNet, x1 = (x - c1) * gNet;
        bool first = dot(x0, x0) < dot(x1, x1);
        vec2 e = first ? x0 : x1, id = first ? c0 : c1;
        float r = length(e) - (gRope + 1.6 * gTube) * (1.0 + 0.20 * swell);
        if (r < d1) {
            d2 = d1; d1 = r; way = float(i);
            found = vec4(e, id);
            vec3 pm = vec3(p.xy * m, p.z), cm = vec3(gC.xy * m, gC.z);
            along = dot(pm, gD) / gStep;
            gAhead = along;
            gLocal.z = along + (cm.x + cm.y + cm.z) / 3.0;
        } else d2 = min(d2, r);
    }
    gWay = way;
    float rod = hash2(found.zw + 17.0 * way);
    gLocal.w = rod;
    // Close to the eye every rope is drawn thin, so nothing is cut open by it.
    float thin = smoothstep(0.2, 2.2, near_);
    if (d1 > 0.30) return min(d1, max(d2, 0.02));
    vec2 e = found.xy;
    float R = gRope * (1.0 + 0.22 * swell) * (0.3 + 0.7 * thin);
    float ph = WV_TAU * (gTurns * along + gTurnsAt) + 6.0 * rod;
    float a = atan(e.y, e.x) - ph, w = WV_TAU / 3.0;
    float k = floor(a / w + 0.5);
    a -= k * w;
    gStrand = mod(k + 30.0, 3.0);
    float r = length(e);
    float slope = WV_TAU * gTurns * R / gStep;
    vec2 t = vec2(r * cos(a) - R, r * sin(a) * inversesqrt(1.0 + slope * slope));
    // A tube is three threads again.
    float R2 = gFine * gTube * (1.0 + gSpring) * thin;
    float b = atan(t.y, t.x) + WV_TAU * 5.0 * gLocal.z + 2.0 * gStrand;
    float kb = floor(b / w + 0.5);
    b -= kb * w;
    float l = length(t);
    vec2 h = vec2(l * cos(b) - R2, l * sin(b));
    float d = length(h) - gTube * mix(1.0, 0.42, min(gFine, 1.0)) * thin;
    gLocal.xy = h / gTube;
    return max(min(d * 0.85, max(d2, 0.02)), 0.12 - near_);
}

/** The sky: rods without end meet where they lead, so each direction is a fan of threads about one point. */
vec3 fans(vec3 d, float soft) {
    d = growBackdrop(d, 0.12);
    d.xy = mirrors(d.xy, gMirror * 0.15);
    d += gBend * 0.35 * sin(2.3 * d.yzx + vec3(0.0, 2.0, 4.0) + gBendAt);
    vec3 col = ink(gHaze + 0.10 * d.y) * (0.022 + 0.03 * d.y * d.y);
    float top = -1.0;
    for (int i = 0; i < 4; i++) {
        vec2 m = vec2((i & 1) == 0 ? 1.0 : -1.0, (i & 2) == 0 ? 1.0 : -1.0);
        vec3 q = vec3(d.xy * m, d.z);
        vec2 e = vec2(dot(q, gA), dot(q, gB));
        float s = dot(q, gD), r = length(e) + 1e-4;
        float a = atan(e.y, e.x) + 0.35 * log(r) * (i < 2 ? 1.0 : -1.0) + 0.04 * gBendAt;
        float u = a * 21.0 / WV_TAU, rod = floor(u), x = abs(fract(u) - 0.5);
        float h = hash2(vec2(mod(rod, 21.0), 3.0 + float(i)));
        // Over and under.
        float lift = cos(5.0 * s / r * 0.25 + WV_TAU * h);
        float line = exp(-x * mix(34.0, 8.0, soft)) + 0.35 * exp(-abs(x - 0.22) * mix(60.0, 12.0, soft));
        float hot = exp(-5.0 * r);
        float lit = i == 0 ? gLit.x : (i == 1 ? gLit.y : (i == 2 ? gLit.z : gLit.w));
        float run = 0.5 + 0.5 * cos(3.0 * log(r) - 1.3 * gBendAt - 9.0 * h);
        vec3 own = ink((i == 0 ? gHue.x : (i == 1 ? gHue.y : (i == 2 ? gHue.z : gHue.w))) + 0.04 * h);
        float over = 0.55 + 0.45 * lift;
        col = mix(col, col * 0.35, line * over * 0.7);
        col += own * (0.10 + 0.55 * lit) * (line * over * (0.12 + 0.45 * run * run) * smoothstep(0.03, 0.25, r) + 0.06 * hot * hot) * 0.34;
    }
    return col * (1.0 + 0.9 * uBackLayer);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float here = clamp(SND_PRESENCE, 0.0, 1.0);
    float push = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * here;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * here;
    float hat = neonSparkle() * here;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * here;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * here;
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * here;
    vec3 clock = uSoundTimeSped;
    float swing = mod(SND_BAR_COUNT, 512.0) + smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float stage = smoothstep(0.0, 4.0, climb);

    for (int i = 0; i < WV_INKS; i++) {
        float t = float(i) / float(WV_INKS);
        vec3 c = 0.5 + 0.5 * cos(WV_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.75), t);
    }
    float tone = 0.9 * (k3 - 0.5) + 0.21 * SND_SECTION_GLIDE + 0.012 * clock.y + 0.05 * SND_CHORD_HUE + 0.30 * drop;
    float part = 0.6 + 0.8 * uEscapeColor;
    gHue = tone + 0.45 + part * vec4(0.42, 0.0, 0.49, -0.08);
    gHaze = tone + 0.27;

    // The weave: pressed to a cloth, a cube, drawn out to cables.
    gLong = 1.0 + 0.22 * sin(0.5236 * swing) - 0.42 * stage;
    gLong = mix(gLong, 2.7 + 0.3 * sin(0.7854 * swing), drop) + 1.2 * uMorph;
    gCell = 2.7 * exp2(0.7 - 1.4 * k5);
    float L = sqrt(2.0 + gLong * gLong);
    gD = vec3(1.0, 1.0, gLong) / L;
    gA = vec3(0.70710678, -0.70710678, 0.0);
    gB = vec3(-gLong, -gLong, 2.0) / sqrt(2.0 * gLong * gLong + 4.0);
    gNet = gCell * vec2(1.41421356, 2.0 * gLong / sqrt(2.0 * gLong * gLong + 4.0));
    gStep = L * gCell;
    // As thick as the closest pass allows.
    float room = 0.5 * gCell * min(0.35355, 0.5 * gLong / sqrt(1.0 + gLong * gLong)) * 0.93;
    float open_ = clamp(0.50 + 0.9 * (k4 - 0.5) + 0.20 * push * (bass - 0.6) + 0.12 * sin(0.7854 * swing + 1.0) + 0.20 * drop, 0.0, 1.0);
    float all_ = mix(0.55, 0.98, open_) * room / (1.0 + 0.18 * push) * (1.0 + 0.10 * uFrontLayer);
    gTube = all_ * mix(0.30, 0.085, sqrt(open_)) * (1.0 - 0.15 * drop) * (1.0 + 0.35 * uSpawn);
    gRope = max(all_ - 1.6 * gTube, 0.4 * gTube);
    gTurns = (mix(2.4, 3.6, open_) + 1.0 * stage - 0.6 * drop + 0.3 * k2 * (mids - 0.6)) * (1.0 - 2.0 * smoothstep(0.0, 1.0, uFormula));
    gFine = 1.15 * smoothstep(0.0, 0.8, k1) + 0.2 * uFractal;
    gSpring = 0.7 * push * snare;
    gLit = vec4(0.80, 0.68, 0.36, 0.28) + vec4(0.0, 0.15, 0.40, 0.0) * smoothstep(0.3, 1.5, climb) + vec4(0.1, 0.1, 0.15, 0.5) * smoothstep(1.7, 3.2, climb) + 0.18 * sin(0.7854 * swing + vec4(0.0, 2.0, 4.0, 1.0));
    gLit = clamp(mix(gLit, vec4(0.90, 0.68, 0.80, 0.60), drop), 0.0, 1.0);
    gRun = (0.35 + push * vec4(bass, mids, 0.6 * mids + 0.3, max(treb, hat)));
    gAtRun = -vec4(0.22 * clock.x, 0.30 * clock.y, 0.18 * clock.y, 0.16 * clock.z);

    // The way goes on between the rods; it leans and rolls.
    float go = 0.26 * swing + 0.030 * clock.x + 0.020 * clock.y;
    gC = vec3(0.25 + 0.16 * sin(0.3927 * swing), 0.02 + 0.16 * cos(0.5236 * swing), go);
    gTurnsAt = 1.5 * (gC.x + gC.z) + 0.05 * clock.y;
    gBendAt = 0.45 * clock.y;
    gBend = (0.02 + 0.42 * k2 * k2 + 0.10 * k2 * mids + 0.7 * clamp(uWarp, 0.0, 1.0) + 0.5 * neonChaos()) * (1.0 - 0.75 * drop);
    gRingAt = 11.0 * (1.0 - sqrt(kick));
    gRingOn = push * smoothstep(0.03, 0.35, kick);

    float turnBy = (0.55 * sin(0.3927 * swing + 0.8) + 0.25 * sin(0.21 * clock.y)) * (1.0 - 0.75 * drop);
    float nod = (0.40 * cos(0.5236 * swing) + 0.15) * (1.0 - 0.75 * drop) + 0.25 * stage * (1.0 - drop);
    vec3 fw = normalize(vec3(sin(turnBy), sin(nod), cos(turnBy) * cos(nod)));
    float bank = 0.5 * sin(0.2618 * swing) + 0.12 * clock.y * k2 + 0.4 * drop;
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.05), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.68, 0.50, drop) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    vec3 ro = vec3(0.0);
    gPx = 2.0 / (uResolution.y * max(focal, 0.2));

    gMirror = 20.0 * (1.0 - drop) * (1.0 - drop);
    float reach = 19.0;
    int most = int(clamp(uSteps * 0.95, 40.0, float(WV_STEPS)));
    float t = 0.20 + 0.10 * fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    float used = 0.0;
    int tap = -1;
    vec3 n = vec3(0.0), p = ro, glow = vec3(0.0);
    vec4 local = vec4(0.0);
    float ahead = 0.0, way = 0.0, strand = 0.0, eps = 0.001;
    for (int i = 0; i < WV_STEPS + 4; i++) {
        vec3 o = tap < 0 ? vec3(0.0) : (tap == 0 ? vec3(1.0, -1.0, -1.0) : (tap == 1 ? vec3(-1.0, -1.0, 1.0) : (tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0))));
        float d = wvMap((tap < 0 ? ro + rd * t : p) + o * eps);
        if (tap >= 0) {
            n += o * d;
            if (++tap > 3) break;
            continue;
        }
        float late = float(i) / float(most);
        late *= late;
        if (d < gPx * t * (0.9 + 3.5 * late * late) + 0.0008) {
            p = ro + rd * t;
            local = gLocal; ahead = gAhead; way = gWay; strand = gStrand;
            eps = 0.5 * gPx * t + 0.0008;
            tap = 0;
            continue;
        }
        used += 1.0;
        float go_ = d * 0.9;
        if (d < 0.6) {
            // The air round a burning rope is lit by it.
            float b = burning(gWay, gLocal.w, gLocal.z, gAhead);
            float h = gWay < 0.5 ? gHue.x : (gWay < 1.5 ? gHue.y : (gWay < 2.5 ? gHue.z : gHue.w));
            glow += ink(h) * b * exp(-24.0 * d) * min(go_, 0.10) * exp(-0.22 * t) * smoothstep(0.3, 1.5, t);
        }
        t += go_;
        if (t > reach || i >= most) break;
    }

    bool hit = tap > 0;
    vec3 look = rd;
    if (hit) { n = normalize(n); look = reflect(rd, n); }
    vec3 back = fans(look, hit ? 0.4 : 0.0);
    vec3 col = back;
    if (hit) {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float b = burning(way, local.w, local.z, ahead);
        float ring = frontOf(t);
        float hue = (way < 0.5 ? gHue.x : (way < 1.5 ? gHue.y : (way < 2.5 ? gHue.z : gHue.w))) + 0.045 * (strand - 1.0);
        vec3 own = ink(hue);
        float fr = 0.05 + 0.95 * pow(1.0 - ndv, 3.0);
        vec3 L = normalize(up * 0.8 + rt * 0.4 - fw * 0.5);
        float sp = max(dot(look, L), 0.0);
        // A tube burns brightest where we look straight into it; a dark one is glass.
        float core = ndv * ndv;
        vec3 dark = back * (0.20 + 1.6 * fr) * mix(1.3, 0.7, clamp(uShadow, 0.0, 1.0)) + own * (0.05 + 0.16 * fr);
        vec3 light = own * (0.10 + 0.75 * core) + mix(own, vec3(1.0), 0.6) * pow(core, 5.0) * 0.75;
        float grain = 0.80 + 0.20 * cos(WV_TAU * 24.0 * local.z + 3.0 * local.x);
        col = dark + light * b * grain * 1.15 + ink(hue + 0.08) * ring * (0.18 + 0.45 * core);
        col += vec3(0.95, 0.95, 1.0) * (0.45 + 0.6 * hat) * pow(sp, 60.0);
        col *= exp(-0.006 * used);
        col = mix(back * 0.45, col, exp(-mix(0.030, 0.014, drop) * t * t));
    }
    glow *= mix(0.5, 1.7, k3);
    col += glow / (1.0 + 1.6 * max(glow.x, max(glow.y, glow.z)));
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    fragColor = vec4(neonFinish(col, 1.30), 1.0);
}
