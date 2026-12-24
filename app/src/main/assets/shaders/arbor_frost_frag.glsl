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
//#include lib_sdf3
//#include lib_arbor

// Arbor Frost: a mountain of ice in endless terraces, the edge of each one line, folded and folded again.
//
// Fractal family: the Cesaro curve, of which Koch's snowflake is one. Each terrace is a hexagon, and each of its sides a
// line bent up in the middle by some angle, every part of it bent so again, six times over. The angle glides, a wave of
// it running from the peak outward: from a plain hexagon through the snowflake to a shut crystal, and back through the
// hexagon to a star cut inward. Each terrace is larger than the one above it by the same factor, so new ones can be born
// at the peak and pushed outward for ever.
//
// The same line runs along a net of triangles in the sky, and grows as frost over the window in front of it all.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         its clock is the birth of terraces; its swing opens the corners
//   kick         a step runs outward from the peak and lifts the terraces as it passes, with a ring of light
//   snare        bends every other terrace out and the rest in, and the lines of the sky
//   chroma       each terrace is one of the twelve notes and lights when it sounds; the net's cells the same
//   mids         turn the terraces against each other
//   hats         light the edges; treble the haze over them
//   build        the mountain draws itself up and winds, bar by bar, and frost closes in over the window
//   drop         the mountain falls through itself: a pit of the same terraces, seen from its rim, the window clear
//   section      colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Shock wave, TEXTURE Folds, FLOW Wind-up, TONE Colours, BUILD Star to flake, SPACE Distance
//
// Morph folds the line further, Warp opens its corners, Turbulence makes neighbours differ, Twist winds the terraces.
// Spawn, Fractal, the layers and Life are lib_arbor_field's. Detail is the length of the walk.
//
// Cost: at most 72 steps, each at most four readings of six folds. No noise. Written from scratch.

#define FR_TAU 6.2831853
#define FR_STEPS 72
#define FR_FAR 30.0
#define FR_INKS 12
#define FR_FOLDS 6
/** Terraces kept ready, and how much each is larger than the last. */
#define FR_RINGS 22
#define FR_GROW 1.42

vec3 gInk[FR_INKS];
/** Each terrace: how far out its sides stand, how high it is, its own turn, the logarithm of its size. */
vec4 gRing[FR_RINGS];
/** And its corner: the cosine and sine of half what it is bent, the size of one part of the line, in or out. */
vec4 gBend[FR_RINGS];
/** The same for the last, half grown fold. */
vec4 gLast[FR_RINGS];
/** The corner of the lines in the sky and on the window, which is never quite straight. */
vec4 gFar;
vec4 gFarLast;
float gFirst;     // which terrace the first one kept is
float gSpan;      // the logarithm of the growth
float gShift;
float gTall;
float gPit;       // -1 a mountain .. 1 a pit
float gFolds;
float gHue;
float gSwirl;     // how far every edge is swept round as it runs outward
float gStretch;
float gClock;
vec2 gWave;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/**
 * Cesaro's line from (-1/2, 0) to (1/2, 0): a straight line bent up in its middle by any angle, each of its four parts
 * bent so again. x: how far from it, less than 0 below it; y: how far along one of its parts; z: how deep the corners go.
 */
vec3 cesaro(vec2 p, vec4 bend, vec4 last) {
    float s = 1.0;
    p.y *= bend.w;
    float deep = 0.0;
    for (int i = 0; i < FR_FOLDS; i++) {
        float on = min(gFolds - float(i), 1.0);
        if (on <= 0.0) break;
        vec3 b = on < 1.0 ? last.xyz : bend.xyz;
        float r = b.z;
        // Either half is the other's mirror image, and so are the two parts that meet in a corner.
        p.x = 0.5 - abs(p.x);
        vec2 q = p - vec2(r, 0.0);
        float over = dot(q, b.xy);
        if (over > 0.0) { q -= 2.0 * over * b.xy; deep += on; }
        q = vec2(q.x + 0.5 * r, q.y) / r;
        s *= r;
        p = q;
    }
    float d = length(vec2(max(abs(p.x) - 0.5, 0.0), p.y));
    return vec3((p.y * bend.w < 0.0 ? -d : d) * s, p.x, deep);
}

/** Terrace i's outline at p, whose distance from the axis has the logarithm far: how far outside it. */
vec3 outline(vec2 p, int i, float far) {
    vec4 g = gRing[i];
    p = turn(g.z + gSwirl * clamp(far - g.w, -1.2, 1.2)) * p;
    // Into one of its six sides, its middle straight up.
    p = abs(p);
    vec2 m = vec2(0.8660254, -0.5);
    p -= 2.0 * max(dot(p, m), 0.0) * m;
    p.x = abs(p.x);
    float side = 1.1547005 * g.x;
    vec3 c = cesaro(vec2(p.x, p.y - g.x) / side, gBend[i], gLast[i]);
    c.x *= side / gStretch;
    return c;
}

ArborHit arborMap(vec3 p) {
    ArborHit h = arbHit(1.0e3);
    float r = max(length(p.xz), 1.0e-3);
    float far = log(r);
    float k = floor(far / gSpan - gFirst - gShift);
    for (int j = min(int(uLife), 0); j < 4; j++) {
        int i = int(k) + j - 1;
        if (i < 0 || i >= FR_RINGS) continue;
        vec4 g = gRing[i];
        // A mountain: each stands on the larger ones; a pit: each is cut into them.
        float up = p.y - g.y;
        if (up > h.d) continue;
        vec3 c = outline(p.xz, i, far);
        float d = gPit > 0.0 ? -c.x : c.x;
        float e = min(max(d, up), 0.0) + length(max(vec2(d, up), 0.0));
        if (e < h.d) {
            h.d = e;
            h.level = float(i);
            h.along = c.y;
            h.path = c.z;
            h.tip = d;
            h.mat = vec4(up, d, g.x, 0.0);
        }
    }
    return h;
}

//#include lib_arbor_field

/** The far sky: the same line along every edge of a net of triangles, over a slow oil. */
vec3 sky(vec3 d, float px, float loud) {
    vec2 z = d.xz / (0.35 + abs(d.y)) * 0.9;
    vec2 w = z + 0.4 * sin(1.7 * z.yx + vec2(0.0, 1.7) + vec2(0.6, -0.5) * gClock);
    w += 0.25 * sin(2.9 * w.yx + vec2(2.0, 0.3) - vec2(0.5, 0.7) * gClock);
    float v = 0.5 + 0.5 * sin(1.7 * w.x + 2.1 * w.y);
    vec3 c = ink(gHue + 0.50 + 0.12 * v) * (0.05 + 0.28 * v * v);
    // To the nearest of the net's edges.
    vec2 q = z * 1.6 + 0.10 * gClock;
    q = vec2(q.x + 0.57735 * q.y, 1.1547 * q.y);
    vec2 cell = floor(q), f = q - cell;
    float upper = step(1.0, f.x + f.y);
    if (upper > 0.5) f = 1.0 - f;
    vec3 b = vec3(f, 1.0 - f.x - f.y);
    float m = min(b.x, min(b.y, b.z));
    vec2 e = m == b.x ? vec2(b.y - b.z, m) : m == b.y ? vec2(b.z - b.x, m) : vec2(b.x - b.y, m);
    vec3 l = cesaro(vec2(0.5 * e.x, 0.8660254 * e.y), gFar, gFarLast);
    float wide = px * 3.0 / (0.35 + abs(d.y));
    float line = abs(l.x);
    float note = sndChroma(mod(cell.x + 3.0 * cell.y + 6.0 * upper, 12.0));
    // One side of the line is lit from it, the other is the night behind.
    vec3 fill = ink(gHue + 0.45 + 0.05 * mod(cell.x + 2.0 * cell.y, 5.0) + 0.6 * line);
    c += fill * smoothstep(-0.5 * wide, 0.5 * wide + 0.004, l.x) * (0.10 + 0.42 * exp(-9.0 * line) + 0.5 * note * note * loud);
    c += ink(gHue + 0.62 + 0.10 * v) * smoothstep(0.012 + wide, 0.004, line) * 0.7;
    c += ink(gHue + 0.40) * exp(-30.0 * line) * (0.10 + 0.5 * note * note * loud);
    float rule = abs(fract(line * 22.0 - 0.5 * gClock) - 0.5) * 2.0;
    c += ink(gHue + 0.55 + line) * smoothstep(0.75, 1.0, rule) * 0.16 * smoothstep(0.03, 0.008, wide);
    return mix(c, ink(gHue + 0.55) * 0.16, exp(-7.0 * abs(d.y)));
}

/** Frost on the window in front of it all, grown in from the frame: how thick, how bright its lines are. */
vec2 pane(vec2 uv, float grown, float px) {
    vec2 room = uResolution.xy / uResolution.y - abs(uv);
    // Thickest in the corners.
    float in_ = min(room.x, room.y), run = max(room.x, room.y);
    in_ = 0.93 * in_ + 0.37 * run;
    float wide = 0.62;
    float x = abs(mod(run - 0.10, wide) - 0.5 * wide);
    vec3 l = cesaro(vec2(x, in_ - grown) / wide, gFar, gFarLast);
    float d = l.x * wide;
    float rule = abs(fract(-d * 16.0) - 0.5) * 2.0;
    float on = smoothstep(px, -px, d);
    return vec2(on, on * smoothstep(0.70, 1.0, rule) * exp(5.0 * d) * 0.6 + exp(-abs(d) / (1.5 * px + 0.003)));
}

void main() {
    vec2 uv = view();
    vec2 uv0 = uv;
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0 * clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0));
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0));
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0));
    float bass = clamp(SND_BASS_ATT - 1.0, -1.0, 1.0) * uSoundDrive;
    float mids = clamp(SND_MID_ATT - 1.0, -1.0, 1.5) * uSoundDrive;
    float treb = clamp(SND_TREBLE_ATT - 1.0, -1.0, 1.5) * uSoundDrive;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.35);
    float drop = SND_IN_DROP;
    float wind_ = SND_IN_BUILD * (1.0 - exp(-0.45 * SND_CLIMB));
    float part = SND_SECTION_GLIDE;
    gClock = 0.30 * uSoundTimeSped.y;
    gHue = 0.04 * bars + 0.15 * part + 0.30 * drop + 0.5 * (k3 - 0.5);
    for (int i = 0; i < FR_INKS; i++) gInk[i] = pal(float(i) / float(FR_INKS));

    // ---- the ice ----
    gSpan = log(FR_GROW);
    float born = 0.22 * uSoundTimeSped.x + 0.15 * bars;
    float turns = floor(born);
    gShift = born - turns;
    gFirst = -9.0;
    gPit = drop > 0.5 ? 1.0 : -1.0;
    float high = 1.0 - 2.0 * smoothstep(0.1, 0.9, drop);
    gTall = (0.62 + 0.10 * sin(0.5 * bars) + 0.9 * wind_ + 0.75 * drop) * high;
    gFolds = mix(1.0, 7.0, k1) + uMorph;
    gSwirl = 0.18 * sin(0.37 * bars) + 0.45 * wind_ + 2.6 * (k2 - 0.5) + 0.8 * uTwist;
    gStretch = 0.5 * (abs(gSwirl) + sqrt(4.0 + gSwirl * gSwirl));
    gWave = vec2(9.0 * (1.0 - kick), smoothstep(0.0, 0.25, kick) * pulse);
    for (int i = 0; i < FR_RINGS; i++) {
        float n = float(i) - turns;                   // the terrace's own number, for as long as it lives
        float size = exp((float(i) + gFirst + gShift) * gSpan);
        float lag = 0.35 * (float(i) + gShift);
        // The corner runs from a straight line to a shut crystal and through to the other side.
        float a = 1.02 * sin(0.55 * bars - lag) + 0.28 * bass * pulse + 0.30 * snare * pulse * (mod(n, 2.0) - 0.5);
        a += 1.6 * (k4 - 0.5) + 0.3 * uWarp + 0.4 * uTurbulence * sin(2.1 * n);
        a = 1.42 * a / (1.0 + abs(a) * 0.55);
        a = clamp(a, -1.45, 1.45);
        float b = abs(a);
        gBend[i] = vec4(cos(0.5 * b), sin(0.5 * b), 0.5 / (1.0 + cos(b)), a < 0.0 ? -1.0 : 1.0);
        b *= fract(gFolds);
        gLast[i] = vec4(cos(0.5 * b), sin(0.5 * b), 0.5 / (1.0 + cos(b)), 0.0);
        float y = -gTall * size / (1.0 + mix(0.16, 0.05, drop) * size);
        float away = size - gWave.x;
        y += 0.26 * gWave.y * exp(-0.8 * away * away) * min(size, 1.0);
        float w = 0.10 * mids * pulse * sin(0.6 * n) + (0.12 * sin(0.4 * bars) + 0.25 * wind_ + 0.25 * (k2 - 0.5)) * (float(i) + gShift);
        gRing[i] = vec4(size, y, w, log(size));
    }

    float fa = 0.95 + 0.42 * sin(0.45 * bars) + 0.12 * snare * pulse;
    gFar = vec4(cos(0.5 * fa), sin(0.5 * fa), 0.5 / (1.0 + cos(fa)), 1.0);
    fa *= fract(gFolds);
    gFarLast = vec4(cos(0.5 * fa), sin(0.5 * fa), 0.5 / (1.0 + cos(fa)), 1.0);

    // ---- the eye ----
    float yaw = 0.40 * bars + CAM_SPIN_UNIT * 8.0 * (uCamTravel - uTime);
    float dist = mix(2.8, 7.6, k5) * (1.0 + 0.2 * sin(0.63 * bars + 1.0)) * (1.0 - 0.3 * uCamDolly);
    dist /= pow(clamp(uSceneView.x, 0.3, 1.0), 0.45);
    float tilt = mix(max(0.68 + 0.36 * sin(0.8 * bars - 1.2) - 0.22 * wind_, 0.2), 0.80 + 0.22 * sin(0.9 * bars), drop);
    vec3 aim = vec3(0.0, mix(-0.9 - 0.3 * wind_, 1.3, drop), 0.0);
    vec3 ro = aim + dist * vec3(sin(yaw) * cos(tilt), sin(tilt), -cos(yaw) * cos(tilt));
    vec3 fw = normalize(aim - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    mat3 cam = mat3(rt, cross(fw, rt), fw);
    uv = turn(0.12 * sin(0.41 * bars)) * uv;
    vec3 rd = normalize(cam * (uCamBasis * vec3(uv, uCamFocal)));
    growSetup(ro, 3.0, true);
    gGrowBasis = cam;

    float pixel = 1.0 / (uCamFocal * uResolution.y * 0.5);
    float n = min(uSteps * 0.75, float(FR_STEPS));
    float t = 0.05;
    bool hit = false;
    float used = 0.0;
    float glow = 0.0;
    ArborHit h = arbHit(1.0e3);
    ArborHit got = h;
    vec3 at = vec3(0.0), nor = vec3(0.0);
    int tap = -1;
    for (int i = 0; i < FR_STEPS + 4; i++) {
        vec3 kk = tap == 0 ? vec3(1.0, -1.0, -1.0) : tap == 1 ? vec3(-1.0, -1.0, 1.0) : tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
        float eps = max(0.6 * pixel * t, 0.0008);
        h = arborField(tap < 0 ? ro + rd * t : at + kk * eps);
        if (tap >= 0) {
            nor += kk * h.d;
            tap++;
            if (tap > 3) break;
            continue;
        }
        if (h.d < 0.8 * pixel * t + 0.0004) {
            hit = true;
            got = h;
            at = ro + rd * t;
            tap = 0;
            continue;
        }
        used += 1.0;
        if (used > n || t > FR_FAR) break;
        float d = min(h.d * 0.85, 1.5);
        glow += exp(-18.0 * h.d) * min(d, 0.06);
        t += d;
    }
    float loud = 0.5 + 0.8 * pulse * min(SND_LEVEL, 1.0);
    if (hit) nor = normalize(nor + 1.0e-9);
    vec3 env = sky(hit ? reflect(rd, nor) : rd, hit ? 0.02 : pixel, loud);
    vec3 col = env;
    if (hit) {
        float ndv = clamp(-dot(nor, rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        float ring = got.level - turns;
        float size = got.mat.z;
        float note = sndChroma(mod(ring, 12.0));
        note *= note;
        float occ = clamp(1.2 - used / n, 0.25, 1.0);
        float dif = clamp(dot(nor, normalize(vec3(-0.5, 0.7, -0.4))) * 0.55 + 0.45, 0.0, 1.0);
        // How far in from the terrace's edge, its own size being 1.
        float in_ = abs(got.mat.y) / size;
        float e = pixel * t / size;
        float hue = gHue + 0.09 * mod(ring, 2.0) + 0.04 * sin(1.3 * ring);
        vec3 base = mix(ink(hue), ink(hue + 0.14) * 0.6, smoothstep(0.0, 0.30, in_));
        float flat_ = smoothstep(0.6, 0.9, nor.y);
        float rules = mix(16.0, 44.0, k1);
        // Frost ferns: the edge repeated inward, line after line.
        float rule = abs(fract(in_ * rules) - 0.5) * 2.0;
        float fern = smoothstep(0.55, 0.95, rule) * smoothstep(0.035, 0.010, e) * exp(-3.0 * in_);
        float fine = abs(fract(in_ * 5.0 * rules + 0.5 * sin(9.0 * in_ + bars)) - 0.5) * 2.0;
        fern += smoothstep(0.55, 0.95, fine) * smoothstep(0.007, 0.002, e) * 0.5 * exp(-4.0 * in_);
        float edge = smoothstep(0.018 + e, 0.004, in_) * flat_;
        // The walls are clear ice in layers, brightest where they break off at the top.
        float down = -got.mat.x / size;
        float layer = abs(fract(down * 16.0 + 0.6 * sin(1.3 * ring + bars)) - 0.5) * 2.0;
        layer = smoothstep(0.45, 0.95, layer) * smoothstep(0.06, 0.02, e) * (1.0 - flat_);
        edge += (1.0 - flat_) * smoothstep(0.03 + e, 0.0, abs(down));
        base = mix(ink(hue + 0.10 + 0.9 * min(abs(down), 0.4)) * (0.45 + 1.1 * exp(-5.0 * abs(down))), base, flat_);
        col = base * (0.06 + 0.42 * dif * dif) * occ * mix(0.75, 1.0, flat_);
        col += ink(hue + 0.45) * (fern * 0.45 * flat_ + layer * 0.28 + edge * (0.55 + 1.2 * hat));
        col += base * note * loud * 0.9;
        float away = (length(at.xz) - gWave.x) * 1.2;
        col += ink(hue + 0.3) * exp(-away * away) * gWave.y * 0.6;
        col += env * (0.22 + 0.8 * rim) * occ;
        col = mix(col, ink(gHue + 0.55) * 0.16, 1.0 - exp(-0.004 * t * t));
    }
    col += ink(gHue + 0.45) * glow * (0.5 + 1.2 * treb * pulse);
    vec2 ice = pane(uv0, -0.05 + 0.06 * sin(0.7 * bars) + 0.49 * wind_ + 0.02 * kick * pulse, 2.0 / uResolution.y);
    col = mix(col, col.brg * 0.45 + ink(gHue + 0.60) * 0.10, ice.x * 0.8);
    col += ink(gHue + 0.55) * ice.y * (0.5 + 0.8 * hat);
    col *= 1.0 - 0.45 * dot(vUv - 0.5, vUv - 0.5);
    col = max(mix(vec3(dot(col, vec3(0.3, 0.6, 0.1))), col, 1.15), 0.0) * 1.6;
    col = col / (1.0 + 0.55 * col);
    fragColor = vec4(grade(col), 1.0);
}
