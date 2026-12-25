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
//#include lib_bulb

// Bulb Hybrid: a cathedral that is round at one size and square at the next, and keeps changing its mind which.
//
// Fractal family: alternating formulas. A Mandelbulb step (raise the point to the fourth power, add the place it came
// from) makes domes, apses and ribbed vaults; a Menger step (fold, grow three times, shift) makes square halls and
// windows. Every storey of the recursion holds a number from 0, round, to 1, square, and the two steps are mixed by it,
// so roundness and squareness wander through the building from the great masses down to the smallest window and back.
// The dome of the sky and the paving are the same recursion in the plane; hoops that go from circle to square stand
// about it, pierced by windows that go from square to circle. In the drop we go in and stand at the crossing.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the domes bulge, and the lamps in the deep places burn
//   kick       a ring of light runs out through building, hoops, paving and sky
//   snare      every storey turns against the one below it and swings back
//   mids       the sky swims
//   hats       the veins of light on the stone flash
//   notes      each hoop is lit by two notes of its own
//   build      another building to every bar: round, square, round in square, and nearer each time
//   drop       in through the wall to the hollow crossing, lit by one lamp at its middle
//   section    other storeys change over, and the whole key of colour turns
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Swing        how far bass, kick, snare and hats move and light it
//   TEXTURE  Masonry      bare great masses .. six storeys of ever finer windows and veins
//   FLOW     Twist        the storeys wound one way, straight, or the other; a still sky .. a swimming one
//   TONE     Colour       turns every hue
//   BUILD    Dome to block  all round .. all square
//   SPACE    Closeness    far off among the hoops .. against the wall
//
// Complexity (Morph) shifts which storeys are round, Warp and Turbulence bend the walls, Fractal adds a storey, Spawn
// two small buildings, Front layer widens the hoops, Back layer opens the sky's rose, Escape colour runs the ramp by depth.
//
// Written from scratch; no code was taken from any published shader.

#define BH_TAU 6.2831853
#define BH_LEVELS 6
#define BH_INKS 12
#define BH_FLOOR -1.18

float gV[5];                // the same for sky and paving
float gW[BH_LEVELS];      // each storey: 0 round .. 1 square
mat2 gTurn[BH_LEVELS];    // how far each storey is turned on the one before
float gCount;             // storeys, with a fraction
float gC;                 // the radius the round step bulges about
float gT;                 // the slow clock
float gSwirl;
float gWarp;
vec3 gInk[BH_INKS];
vec3 gEye;
float gClear;
float gHoop;              // the hoops' shape: 2 a circle .. 8 a square
float gHoopR;
float gHoopAt;
float gRing;              // the kick: how far out, and how strong
float gRingK;
vec4 gTrap;               // what map() met on the way
float gPart;              // 0 the building, 1 a hoop

mat2 bhRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 bhSq(vec2 a) { return vec2(a.x * a.x - a.y * a.y, 2.0 * a.x * a.y); }

vec3 bhInk(float t) {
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

/** The building: `count` storeys, each a round step and a square step mixed by gW. */
float bhBody(vec3 p, out vec4 trap) {
    vec3 z = p;
    float dr = 1.0;
    float r = length(z);
    trap = vec4(9.0);
    for (int i = 0; i < BH_LEVELS; i++) {
        float on = clamp(gCount - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        r = length(z);
        if (r > 6.0) break;
        float w = gW[i];
        vec3 b = z;
        float db = 0.0;
        if (w < 1.0) {
            // z to the fourth power about the pole y, by squaring twice: no angle is ever taken.
            float s = max(r, 1e-4);
            float flat_ = max(length(z.xz), 1e-5);
            vec2 up = bhSq(bhSq(vec2(z.y, flat_) / s));
            vec2 round_ = bhSq(bhSq(z.xz / flat_));
            float k = s / gC;
            float k3 = k * k * k;
            b = k3 * s * vec3(up.y * round_.x, up.x, up.y * round_.y) + p;
            db = 4.0 * k3 * dr + 1.0;
        }
        vec3 a = abs(z);
        if (w > 0.0) {
            if (a.x < a.y) a.xy = a.yx;
            if (a.x < a.z) a.xz = a.zx;
            if (a.y < a.z) a.yz = a.zy;
            a = a * 3.0 - 2.0;
            a.z = abs(a.z + 1.0) - 1.0;
        }
        vec3 n = mix(b, a, w);
        n.xz = gTurn[i] * n.xz;
        z = mix(z, n, on);
        dr = mix(dr, mix(db, 3.0 * dr, w), on);
        trap = min(trap, vec4(abs(z), dot(z, z)));
    }
    r = length(z);
    return 0.25 * log(max(r, 1.0001)) * r / dr;
}

float map(vec3 p) {
    vec3 q = p;
    q += gWarp * sin(q.yzx * 3.1 + vec3(0.0, 1.7, 3.1) + 0.7 * gT);
    float d;
    // Spawn sets a small one of its own kind over each of two corners.
    float small = 1.0;
    if (uSpawn > 0.0) {
        vec3 v = vec3(abs(p.x) - 1.55, p.y - 1.05, p.z);
        if (length(v) < length(p) - 1.0) { small = 0.05 + 0.33 * uSpawn; q = v / small; }
    }
    float far = length(q) - 1.75;
    gTrap = vec4(1.0);
    gPart = 0.0;
    if (far > 0.4) d = far;
    else d = bhBody(q, gTrap) / (1.0 + 3.0 * gWarp);
    d *= small;
    // The hoops: six about the building, no two alike, each four rails and rungs.
    float a = atan(p.z, p.x) + 0.09 * gT;
    float sec = BH_TAU / 6.0;
    float id = floor(a / sec);
    a = a - (id + 0.5) * sec;
    id = mod(id, 6.0);
    float r = length(p.xz);
    float size = gHoopR * (0.78 + 0.42 * fract(id * 0.618));
    float shape = 2.0 + 5.5 * smoothstep(-0.7, 0.7, sin(gHoop + 2.4 * id));
    vec3 h = vec3(r * sin(a), p.y - 0.25 - 0.35 * sin(0.4 * gT + 1.9 * id), r * cos(a) - gHoopAt - 0.45 * sin(2.4 * id));
    vec2 u = abs(h.xy) / size;
    float l = (pow(pow(u.x, shape) + pow(u.y, shape), 1.0 / shape) - 1.0) * size;
    // A thin band, pierced by a row of windows that are round where the hoop is square, and the other way about.
    float turn = atan(h.y, h.x) * 44.0 / BH_TAU + 0.6 * gT * (mod(id, 2.0) - 0.5);
    vec2 v = abs(vec2((fract(turn) - 0.5) * size * BH_TAU / 44.0, l));
    float inv = 10.0 - shape;
    float win = pow(pow(v.x, inv) + pow(v.y, inv), 1.0 / inv) - 0.044;
    float rim_ = max(abs(abs(l) - 0.078), abs(h.z)) - 0.013;
    float e = min(max(max(abs(h.z) - 0.010, abs(l) - 0.075), -win), rim_);
    e = min(e, max(abs(win) - 0.007, abs(h.z) - 0.024)) * 0.6;
    if (e < d) { d = e; gPart = 1.0 + id; gTrap = vec4(abs(l), abs(h.z), fract(turn), win); }
    return max(d, gClear - length(p - gEye));
}

/** The same recursion in the plane: the sky's rose and the paving. `px` is the width of a pixel at q. */
vec3 bhGlass(vec2 q, float px, float lit) {
    vec2 z = q;
    vec2 c = q;
    float dr = 1.0;
    float lead = 1.0;
    float hue = 0.0;
    float deep = 0.0;
    vec2 trap = vec2(9.0);
    for (int i = 0; i < 5; i++) {
        float w = gV[i];
        vec2 b = bhSq(z);
        float r2 = dot(z, z);
        if (r2 > 9.0) break;
        b = bhSq(b) / 1.728 + c;
        float db = 4.0 * r2 * sqrt(r2) / 1.728 * dr + 1.0;
        vec2 a = abs(z);
        if (a.x < a.y) a = a.yx;
        a = a * 3.0 - 2.0;
        a.y = abs(a.y + 1.0) - 1.0;
        z = gTurn[i] * mix(b, a, w);
        dr = mix(db, 3.0 * dr, w);
        float e = abs(max(abs(z.x), abs(z.y)) - 1.0) / dr;
        float wide = 0.010 / (1.0 + float(i)) + px;
        lead = min(lead, mix(1.0, smoothstep(0.3 * wide, wide, e), smoothstep(0.5, 0.1, px * dr)));
        hue += 0.13 * smoothstep(1.4, 0.2, length(z));
        deep += exp(-3.0 * dot(z, z)) * smoothstep(1.0, 0.2, px * dr);
        trap = min(trap, abs(z));
    }
    vec3 col = bhInk(0.55 + hue + 0.2 * trap.x) * (0.10 + 0.55 * deep);
    col += bhInk(0.2 + hue) * 0.35 * exp(-9.0 * trap.y);
    float tide = 0.5 + 0.5 * sin(2.1 * q.x + 1.7 * sin(1.3 * q.y + 0.5 * gT) - 0.6 * gT);
    col += bhInk(0.58 + 0.16 * tide) * (0.08 + 0.26 * tide * tide);
    return mix(bhInk(0.1) * 0.9 * lit, col, lead);
}

/** Which storeys are round in the building of bar `k` of a build. */
float bhPlan(float k, int i) {
    if (i > 3) return 1.0;
    vec4 w = k < 0.5 ? vec4(0.5, 1.0, 1.0, 1.0) : (k < 1.5 ? vec4(1.0, 0.5, 1.0, 1.0) : (k < 2.5 ? vec4(1.0, 0.0, 1.0, 0.0)
           : (k < 3.5 ? vec4(0.2, 1.0, 0.5, 1.0) : vec4(1.0, 0.3, 0.3, 1.0))));
    return w[i];
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float here = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * here;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * here;
    float hat = clamp(max(SND_HAT_ENV, 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * here;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float sec = SND_SECTION_GLIDE;
    gT = 0.6 * uSoundTimeSped.x + 0.4 * uSoundTimeSped.y;

    // One ramp, dark to ember to cream to cool and back, its hues turned as a whole by the song.
    float hue = BH_TAU * (0.8 * (k3 - 0.5) + 0.19 * sec + 0.012 * gT + 0.06 * climb - 0.12 * drop);
    vec3 axis = vec3(0.57735);
    for (int i = 0; i < BH_INKS; i++) {
        float x = float(i) / float(BH_INKS);
        vec3 c = 0.5 + 0.5 * cos(BH_TAU * (vec3(0.0, 0.17, 0.33) + x + 0.55));
        c = c * cos(hue) + cross(axis, c) * sin(hue) + axis * dot(axis, c) * (1.0 - cos(hue));
        c = max(mix(vec3(dot(c, vec3(0.33))), c, 1.35), 0.0);
        gInk[i] = mix(c, pal(x + 0.1 * sec), mix(0.12, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
    // Which storeys are round and which square: gliding in the verse, another building to every bar of a build, and in
    // the drop one whose middle is hollow.
    float go = smoothstep(0.0, 0.9, climb);
    float bar = clamp(climb - 0.5, 0.0, 5.0);
    float b0 = floor(bar);
    float bf = smoothstep(0.0, 1.0, bar - b0);
    for (int i = 0; i < BH_LEVELS; i++) {
        float f = float(i);
        float w = 0.5 + 0.8 * sin(0.21 * gT - 1.9 * f + 2.1 * sec + 5.0 * uMorph);
        if (i > 3) w = max(w, 0.6);
        w = mix(w, mix(bhPlan(b0, i), bhPlan(b0 + 1.0, i), bf), go);
        w = mix(w, i == 1 ? 0.25 + 0.25 * sin(0.4 * gT) : (i == 2 ? 0.7 + 0.3 * sin(0.3 * gT + 1.0) : 1.0), drop);
        gW[i] = clamp(w + 1.6 * (k4 - 0.5), 0.0, 1.0);
        // While the great masses change over, the small storeys hold square, or the walls would come apart.
        if (i > 1) gW[i] = mix(gW[i], 1.0, 3.6 * gW[0] * (1.0 - gW[0]));
        float way = mod(f, 2.0) < 0.5 ? 1.0 : -1.0;
        gTurn[i] = bhRot((0.16 + 0.10 * sin(0.17 * gT + 1.3 * f) + 0.5 * (k2 - 0.5) + 0.22 * snare * k0 * 2.0 + 0.12 * uTwist) * way * (1.0 - 0.5 * drop));
        if (i < 5) gV[i] = clamp(0.35 + 0.7 * sin(0.13 * gT - 1.4 * f + 1.7 * sec) + 1.2 * (k4 - 0.5), 0.0, 1.0);
    }
    gCount = mix(2.0, 4.4, min(2.0 * k1, 1.0)) + 1.6 * max(2.0 * k1 - 1.0, 0.0) + clamp(uFractal, 0.0, 1.0);
    gC = 1.20 + 0.40 * (bass - 0.45) * k0;
    gWarp = 0.10 * clamp(uWarp, 0.0, 1.0) + 0.06 * clamp(uTurbulence, 0.0, 1.5);
    gHoop = 0.31 * gT + 2.0 * sec;
    gHoopR = 1.05 * (1.0 + 0.35 * uFrontLayer);
    gHoopAt = 2.9;
    gRing = 5.5 * (1.0 - kick);
    gRingK = 2.0 * k0 * smoothstep(0.0, 0.25, kick);

    float way = 0.17 * gT + 0.9 * sec;
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float dist = mix(5.2, 2.2, k5) * mix(1.4, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.22 * sin(0.4 * gT)) * (1.0 - 0.05 * min(climb, 4.0)) * (1.0 - 0.2 * uCamDolly);
    vec3 ro = vec3(dist * sin(way), 0.55 + 0.75 * sin(0.33 * gT), dist * cos(way));
    vec3 ta = vec3(0.0, 0.05, 0.0);
    ro = mix(ro, 0.30 * vec3(sin(3.0 * way), 0.4 * sin(gT), cos(3.0 * way)), drop);
    ta = mix(ta, ro + vec3(cos(way), 0.3, -sin(way)), drop);
    gEye = ro;
    gClear = mix(0.5, 0.10, drop);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(1.0, 0.6, drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);

    float t = 0.0;
    float run = 0.0;
    int tap = -1;
    int used = 0;
    vec3 n = vec3(0.0);
    vec4 trap = vec4(1.0);
    float part = -1.0;
    vec3 thr = vec3(1.0);
    vec3 col = vec3(0.0);
    vec3 o = ro;
    vec3 d = rd;
    int most = int(clamp(uSteps, 32.0, 128.0) * 1.15);
    vec3 at = vec3(0.0);
    bool wet = false;
    float tf = d.y < -1e-3 ? (BH_FLOOR - o.y) / d.y : 1e4;
    for (int i = 0; i < 160; i++) {
        vec3 p;
        float eps = px * (run + t) * 0.8 + 1e-4;
        if (tap >= 0) p = at + 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0) * eps * 1.5;
        else {
            if (i >= most) break;
            p = o + d * t;
        }
        float e = map(p);
        if (tap >= 0) {
            n += 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0) * e;
            if (++tap > 3) break;
            continue;
        }
        used++;
        if (e < eps) { trap = gTrap; part = gPart; at = p; tap = 0; continue; }
        t += e;
        if (t > tf) {
            // The paving: lay down its colour, and go on along the mirrored ray.
            vec3 f = o + d * tf;
            float r = length(f.xz);
            float far = exp(-0.10 * r);
            float ring = exp(-6.0 * (r - gRing) * (r - gRing)) * gRingK;
            vec3 g = bhGlass(f.xz * 0.36, px * tf * 0.36 / max(-d.y, 0.05), 1.0);
            float fr = 0.25 + 0.6 * pow(max(1.0 + d.y, 0.0), 3.0);
            col += thr * g * far * (0.7 + 1.5 * ring);
            thr *= fr;
            run += tf;
            o = f;
            d.y = -d.y;
            t = 0.02;
            tf = 1e4;
            wet = true;
        }
        if (t > 9.0) break;
    }
    if (part >= 0.0) {
        n = unitOr(n, -rd);
        vec3 key = normalize(mix(normalize(rt * 0.7 + vec3(0.0, 0.9, 0.0) - fw * 0.5), -at / max(length(at), 0.05), drop));
        float r = length(at);
        float ao = exp(-0.024 * float(used));
        float sun = max(dot(n, key), 0.0);
        float rim = pow(1.0 - clamp(-dot(n, d), 0.0, 1.0), 3.0);
        vec3 c;
        float ring = exp(-9.0 * (r - gRing) * (r - gRing)) * gRingK;
        float cool = 0.5 - 0.5 * dot(n, key);
        if (part > 0.5) {
            float note = sndChroma(part * 2.0 - 1.0);
            c = bhInk(0.30 + 0.05 * part) * (0.10 + 0.9 * sun) + bhInk(0.62) * (0.25 * cool + 0.8 * rim);
            c += bhInk(0.42) * smoothstep(0.02, 0.0, abs(trap.w)) * (0.5 + 1.6 * note * note + 1.5 * ring);
            ao = max(ao, 0.5);
        } else {
            float e = sqrt(trap.w);
            vec3 stone = bhInk(0.04 + 0.62 * e + 0.16 * trap.z + shadeEscape(e));
            stone *= stone * 0.6 + 0.55;
            sun *= mix(1.0, 0.35 / (0.25 + r * r * 1.6), drop);
            c = stone * (0.05 + 1.35 * sun * sqrt(sun)) + bhInk(0.62) * 0.35 * cool * cool * cool + bhInk(0.50) * 0.8 * rim;
            float gloss = pow(max(dot(reflect(d, n), key), 0.0), 24.0);
            c += (bhInk(0.45) + 0.25) * gloss * 0.8 * (1.0 - 0.6 * drop);
            // Veins of light, and lamps in the deep places.
            c += bhInk(0.40) * exp(-30.0 * trap.y) * (0.05 + 0.5 * k1 + 2.8 * k0 * hat);
            float deep = smoothstep(0.55, 0.95, 1.0 - ao);
            c += bhInk(0.86) * deep * (0.7 + 1.5 * bass) / max(ao, 0.12);
            c += bhInk(0.46) * ring * 0.8;
        }
        col += thr * c * ao * 1.2;
    } else {
        vec2 q = growBackdrop2(d.xz / (1.05 + d.y) * 1.25 * (1.0 - 0.4 * uBackLayer), 0.3);
        // The sky swims: warp fed by warp.
        for (int i = 0; i < 2; i++) q += (0.05 + 0.16 * k2 + 0.05 * mids) * sin(q.yx * (2.3 + 1.3 * float(i)) + vec2(0.0, 2.1) + 0.6 * gT);
        // The kick goes out over it too.
        float w = length(q) - (1.7 - 0.28 * gRing);
        col += thr * bhInk(0.45) * exp(-30.0 * w * w) * gRingK * 0.25;
        col += thr * bhGlass(q, px * 1.0, 1.0);
    }
    col *= 1.0 - 0.16 * smoothstep(0.7, 2.0, length(uv));
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.25), 0.0);
    col = 1.0 - exp(-col * (1.2 + 0.35 * col));
    fragColor = vec4(grade(col), 1.0);
}
