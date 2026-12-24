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

// Arbor Coral: a reef of cones made of cones made of cones.
//
// Fractal family: Romanesco, that is to say logarithmic phyllotaxis. Down the slope of a cone, buds are set one after
// another, each turned by the same angle from the last and each a little larger; every bud is such a cone, and so are its
// buds. All of them lie on one lattice in (logarithm of the distance, angle), so the nearest is found by sums and not by
// search. How many spirals the eye counts is a matter of that lattice's two shortest steps, and as the angle glides
// about the golden one the counts change from 5 and 8 to 8 and 13 and to numbers no plant has, with nothing cut. New
// buds are always being born at the tip and pushed outward.
//
// The hero stands on a sea bed which is itself such a cone, almost flat; the water over it is the same lattice drawn as
// a net of light, in every mesh of it the net again, wound the other way.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         its clock is the growth: buds come up at the tip and travel down; its swing opens the cone
//   kick         a swelling runs from the tip down the slopes, and a ring out through the net of light
//   chroma       every twelfth bud is one note: a note lights a whole spiral of the reef, and the meshes over it
//   spectrum     from the tip, the lows, to the rim, the highs
//   snare        jogs the golden angle, so all the spirals shear at once
//   mids         sharpen and blunt the buds
//   hats         light their tips; treble the glow in the creases
//   build        the cone draws itself up, bar by bar, into a spike
//   drop         it turns inside out: a great chalice, buds within and without, seen from over its rim
//   section      colours, and through the bars the lean of the buds
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Swell, TEXTURE Bud count, FLOW Spiral shear, TONE Colours, BUILD Spike to bowl, SPACE Distance
//
// Morph blunts the buds, Warp leans them, Turbulence rocks them, Twist shears the spirals. Spawn, Fractal, the layers and
// Life are lib_arbor_field's. Detail is the length of the walk.
//
// Cost: at most 80 readings of two cones three deep; a bud under a pixel is not opened. No noise. Written from scratch.

#define CO_TAU 6.2831853
#define CO_STEPS 80
#define CO_FAR 22.0
#define CO_INKS 12

/** What grows on what: the hero, its buds, theirs; the sea bed; the net of light. */
struct Kind {
    vec2 e;        // down the slope, in (out, up)
    vec4 v;        // the lattice's two short steps, in (log distance, way round)
    vec4 inv;      // and the matrix that counts in them
    vec2 n;        // how many buds on each step is
    float s;       // sine of the cone's half angle
    float bud;     // a bud's size, the distance from the tip being 1
    float rise;    // how far its tip stands off the slope
    float step_;   // the logarithm of the growth from one bud to the next
};
#define KINDS 5
Kind gKind[KINDS];
vec3 gInk[CO_INKS];
float gFlow;       // how many buds have been born
vec2 gLean;
float gLevels;
float gApex;
float gSize;
vec2 gRing;
float gHue;
float gClock;
float gRound;
float gPix;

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
 * A cone of half angle `half_` whose buds turn by `gold` from one to the next. All its buds lie on one lattice, and that
 * lattice has two shortest steps; how many buds each skips is how many spirals the eye counts. They are found again for
 * every frame, so the counts change by themselves as the angle glides, and nothing jumps.
 */
Kind grown(float half_, float gold, float step_, float child) {
    Kind k;
    k.step_ = step_;
    k.s = max(sin(half_), 0.05);
    k.e = vec2(sin(half_), -cos(half_));
    vec3 a = vec3(step_, gold * k.s, 1.0);
    vec3 b = vec3(0.0, CO_TAU * k.s, 0.0);
    for (int i = 0; i < 12; i++) {
        if (dot(b.xy, b.xy) < dot(a.xy, a.xy)) { vec3 t = a; a = b; b = t; }
        float m = floor(dot(a.xy, b.xy) / dot(a.xy, a.xy) + 0.5);
        if (abs(m) < 0.5) break;
        b -= m * a;
    }
    k.v = vec4(a.xy, b.xy);
    float det = a.x * b.y - a.y * b.x;
    k.inv = vec4(b.y, -b.x, -a.y, a.x) / det;
    k.n = vec2(a.z, b.z);
    k.bud = 0.64 * sqrt(abs(det)) / max(sin(child), 0.2);
    k.rise = cos(child) * 0.92;
    return k;
}

/** The bud of kind k nearest to a point at q (log distance from the tip, way round times k.s): its place, its number. */
vec3 nearest(Kind k, vec2 q) {
    vec2 c = floor(vec2(dot(k.inv.xy, q), dot(k.inv.zw, q)));
    vec3 best = vec3(0.0);
    float d = 1.0e3;
    for (int i = 0; i < 4; i++) {
        vec2 g = c + vec2(float(i & 1), float(i >> 1));
        vec2 at = g.x * k.v.xy + g.y * k.v.zw;
        vec2 r = at - q;
        float l = dot(r, r);
        if (l < d) { d = l; best = vec3(at, dot(g, k.n)); }
    }
    return best;
}

/** One coral with its tip at the origin and its slope 1 long: kinds `from`, and what grows on it. */
ArborHit coral(vec3 p, int from, float levels, float px) {
    ArborHit hit = arbHit(1.0e3);
    float s = 1.0;
    for (int i = 0; i < 3; i++) {
        float on = min(levels - float(i), 1.0);
        if (on <= 0.0) break;
        Kind k = gKind[from == 1 && i == 0 ? 3 : i];
        float r = length(p.xz);
        float l = max(length(p), 1.0e-4);
        // Its own body: a leaf along the slope, sunk a little where it is overgrown, and overgrown on both its sides.
        float slope = dot(vec2(r, p.y), vec2(-k.e.y, k.e.x));
        bool last = float(i) > levels - 1.5 || s * k.bud < px;
        float leaf = i == 0 ? abs(slope) - 0.015 : slope - (last ? gRound * l : 0.0);
        float d = max(leaf + 0.01 * l, l - (i == 0 ? 0.88 : 1.0)) * s * 0.8;
        if (d < hit.d) {
            hit.d = d;
            hit.level = float(i);
            hit.along = l;
            hit.mat.xyz = p;
            hit.tip = s;
        }
        if (last) break;
        if (i == 0 && slope < 0.0) {
            float to = -2.0 * slope / max(r, 1.0e-4);
            p = vec3(p.x - to * k.e.y * p.x, p.y - 2.0 * slope * k.e.x, p.z - to * k.e.y * p.z);
        }
        vec2 q = vec2(min(log(l), 0.0) - k.step_ * gFlow, atan(p.z, p.x) * k.s);
        vec3 b = nearest(k, q);
        float u = b.x + k.step_ * gFlow;
        float way = b.y / k.s;
        float rho = exp(u);
        if (i == 0) {
            hit.path = b.z;
            hit.mat.w = u;
        }
        // The bud: round to it, up its own slope, off it, and lean it to the tip.
        float grow = smoothstep(0.06, -0.08, u);
        float c = cos(way), sn = sin(way);
        vec3 m = vec3(c * p.x + sn * p.z, p.y, c * p.z - sn * p.x);
        m.xy -= rho * k.e;
        vec2 o = vec2(dot(m.xy, k.e), dot(m.xy, vec2(-k.e.y, k.e.x)));
        o = vec2(gLean.x * o.x + gLean.y * o.y, gLean.x * o.y - gLean.y * o.x);
        float wave = i == 0 ? gRing.y * exp(-14.0 * (rho - gRing.x) * (rho - gRing.x)) : 0.0;
        float big = max(k.bud * rho * grow * on * (1.0 + 0.45 * wave), 1.0e-4);
        p = vec3(o.x, o.y, m.z) / big;
        p.y -= k.rise;
        s *= big;
    }
    return hit;
}

ArborHit arborMap(vec3 p) {
    ArborHit h = arbHit(1.0e3);
    for (int i = min(int(uLife), 0); i < 2; i++) {
        vec3 q = p;
        float big = i == 0 ? gSize : 9.0;
        q.y -= i == 0 ? gApex : -0.45;
        if (i == 0) {
            float ball = length(q) - gSize * 1.25;
            if (ball > 0.5) { h.d = ball; continue; }
        }
        if (i == 1 && q.y > 2.3) { h.d = min(h.d, q.y - 1.9); continue; }
        ArborHit c = coral(q / big, i, gLevels, gPix * length(p) / big);
        c.d *= big;
        // How big the bud is; below 0 for one of the sea bed's.
        c.tip *= i == 0 ? big : -big;
        if (c.d < h.d) h = c;
    }
    return h;
}

//#include lib_arbor_field

/** The water overhead and behind: the reef's own lattice again, drawn flat as a net of light. */
vec3 sea(vec3 d, float px, float loud) {
    vec2 z = d.xz / (1.02 + abs(d.y));
    z = d.y > -0.2 ? z : z * 1.0;
    vec2 w = z + 0.10 * sin(3.1 * z.yx + vec2(0.0, 1.7) + vec2(0.6, -0.5) * gClock);
    w += 0.06 * sin(6.3 * w.yx + vec2(2.0, 0.3) - vec2(0.5, 0.7) * gClock);
    float r = max(length(w), 1.0e-3);
    Kind k = gKind[4];
    float unit = sqrt(k.step_ * CO_TAU * k.s);
    float v = 0.5 + 0.5 * sin(2.5 * w.x + 3.1 * w.y + 0.7 * gClock);
    vec3 col = ink(gHue + 0.52 + 0.10 * v) * (0.04 + 0.08 * v);
    vec2 q = vec2(log(r) - k.step_ * gFlow, atan(w.y, w.x));
    float e = px / r / unit;
    float on = 1.0;
    // The net, and in every mesh of it the net again, wound the other way.
    for (int j = 0; j < 2; j++) {
        vec2 c = floor(vec2(dot(k.inv.xy, q), dot(k.inv.zw, q)));
        float d1 = 1.0e3, d2 = 1.0e3, num = 0.0;
        vec2 to = vec2(0.0);
        for (int i = 0; i < 16; i++) {
            vec2 g = c + vec2(float(i & 3), float(i >> 2)) - 1.0;
            vec2 o = g.x * k.v.xy + g.y * k.v.zw - q;
            float l = dot(o, o);
            if (l < d1) { d2 = d1; d1 = l; num = dot(g, k.n); to = o; }
            else d2 = min(d2, l);
        }
        float edge = (sqrt(d2) - sqrt(d1)) / unit;
        float near_ = sqrt(d1) / unit;
        float web = smoothstep(0.16 + 1.5 * e, 0.02, edge) * min(1.0, 0.2 / (e + 0.05));
        float thread = abs(2.0 * fract(num / 8.0) - 1.0);
        float note = sndChroma(mod(num, 12.0));
        col += ink(gHue + 0.52 + 0.18 * thread + 0.10 * float(j)) * (0.08 + 0.6 * note * note * loud) * smoothstep(0.75, 0.1, near_) * on;
        col += ink(gHue + 0.42 + 0.08 * v + 0.16 * float(j)) * web * (0.30 + 0.7 * v) * on;
        on *= (1.0 - web) * smoothstep(0.70, 0.40, near_) * smoothstep(0.25, 0.08, e);
        if (on < 0.02) break;
        float m = max(near_, 1.0e-3);
        e *= 1.0 / (m * unit) ;
        q = vec2(log(m) + 0.12 * gClock, -atan(to.y, to.x) + 0.7 * num);
        e = min(e * 0.8, 1.0);
    }
    float ring = (r - 1.1 * gRing.x) * 6.0;
    col += ink(gHue + 0.10) * exp(-ring * ring) * gRing.y * 0.5;
    return col + ink(gHue + 0.12) * 0.7 * exp(-6.0 * r);
}

void main() {
    vec2 uv = view();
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
    gClock = 0.35 * uSoundTimeSped.y;
    gHue = 0.04 * bars + 0.17 * part + 0.25 * drop + 0.5 * (k3 - 0.5);
    for (int i = 0; i < CO_INKS; i++) gInk[i] = pal(float(i) / float(CO_INKS));

    // ---- the reef ----
    float gold = 2.3999632 + 0.055 * sin(0.42 * bars + 1.0) + 0.035 * wind_ + 0.006 * snare * pulse + 0.10 * uTwist + 0.30 * (k2 - 0.5);
    float fine = mix(0.15, 0.030, sqrt(k1)) * (1.0 + 0.25 * sin(0.33 * bars));
    gFlow = (0.9 * uSoundTimeSped.x) + 0.8 * bars;
    float half0 = 0.22 * k4 * k4 - 0.055 + 0.62 + 0.16 * sin(0.47 * bars) + 0.10 * bass * pulse - 0.26 * wind_ + 1.75 * drop + 0.9 * (k4 - 0.5) * (1.0 - 0.4 * drop);
    float half1 = 0.74 + 0.16 * sin(0.61 * bars + 2.0) + 0.08 * mids * pulse + 0.25 * uMorph;
    float half2 = 0.70 + 0.2 * sin(0.5 * bars + 1.0);
    gKind[0] = grown(half0, gold, fine, half1);
    gKind[1] = grown(half1, gold, 1.1 * fine, half2);
    gKind[2] = grown(half2, gold, 1.5 * fine, 0.7);
    gKind[3] = grown(1.32, gold, 0.55 * fine, half1);
    gKind[4] = grown(1.5707963, gold, 0.45 * fine, half1);
    float lean = 0.30 + 0.25 * sin(0.4 * bars + 0.5) + 0.3 * uWarp + 0.7 * (k2 - 0.5) + 0.3 * uTurbulence * sin(gClock);
    gLean = vec2(cos(lean), sin(lean));
    gLevels = clamp(3.0 - (uSteps < 80.0 ? 0.5 : 0.0), 1.0, 3.0);
    gRound = 0.10;
    gSize = 2.6 + 0.6 * wind_ + 0.45 * drop;
    float c0 = cos(half0);
    gApex = gSize * 0.5 * (c0 + sqrt(c0 * c0 + 0.02)) + 0.1;
    gRing = vec2(1.3 * (1.0 - kick), smoothstep(0.0, 0.25, kick) * pulse);

    // ---- the eye ----
    float yaw = 0.55 * bars + 0.4 * sin(0.3 * bars) + CAM_SPIN_UNIT * 8.0 * (uCamTravel - uTime);
    float dist = mix(3.4, 7.4, k5) * (1.0 + 0.18 * sin(0.63 * bars + 1.0) - 0.18 * wind_ - 0.16 * drop) * (1.0 - 0.3 * uCamDolly);
    dist /= pow(clamp(uSceneView.x, 0.3, 1.0), 0.45);
    float tilt = mix(0.36 + 0.30 * sin(0.77 * bars + 1.0), 1.08, drop);
    vec3 aim = vec3(0.0, mix(0.55 * gApex + 0.2, 1.1, drop), 0.0);
    vec3 ro = aim + dist * vec3(sin(yaw) * cos(tilt), sin(tilt), -cos(yaw) * cos(tilt));
    // Clear of the sea bed, whose buds are the larger the farther out.
    float high = 0.55 * dist * cos(tilt) - ro.y;
    ro.y += 0.5 * (high + sqrt(high * high + 0.1));
    vec3 fw = normalize(aim - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    mat3 cam = mat3(rt, cross(fw, rt), fw);
    uv = turn(0.12 * sin(0.41 * bars)) * uv;
    vec3 rd = normalize(cam * (uCamBasis * vec3(uv, uCamFocal)));
    growSetup(ro, 3.0, true);
    gGrowBasis = cam;

    float pixel = 1.0 / (uCamFocal * uResolution.y * 0.5);
    gPix = pixel;
    float n = min(uSteps * 0.84, float(CO_STEPS));
    float t = 0.05;
    bool hit = false;
    float used = 0.0;
    float glow = 0.0;
    ArborHit h = arbHit(1.0e3);
    ArborHit got = h;
    vec3 at = vec3(0.0);
    vec3 nor = vec3(0.0);
    int tap = -1;
    for (int i = 0; i < CO_STEPS + 4; i++) {
        vec3 kk = tap == 0 ? vec3(1.0, -1.0, -1.0) : tap == 1 ? vec3(-1.0, -1.0, 1.0) : tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
        float eps = max(0.8 * pixel * t, 0.0008);
        h = arborField(tap < 0 ? ro + rd * t : at + kk * eps);
        if (tap >= 0) {
            nor += kk * h.d;
            tap++;
            if (tap > 3) break;
            continue;
        }
        if (h.d < 1.0 * pixel * t + 0.0004) {
            hit = true;
            got = h;
            at = ro + rd * t;
            tap = 0;
            continue;
        }
        used += 1.0;
        if (used > n || t > CO_FAR) break;
        glow += exp(-14.0 * h.d) * min(h.d, 0.1);
        t += h.d * 0.75;
    }

    float loud = 0.5 + 0.8 * pulse * min(SND_LEVEL, 1.0);
    if (hit) nor = normalize(nor + 1.0e-9);
    vec3 env = sea(hit ? reflect(rd, nor) : rd, hit ? 0.03 : pixel, loud);
    vec3 col = env;
    if (hit) {
        float ndv = clamp(-dot(nor, rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        float arm = mod(got.path, 12.0);
        // Every third, fifth, eighth bud is a neighbour on one spiral: coloured by it, the spirals show.
        float thread = mod(got.path, 8.0) / 8.0;
        float note = sndChroma(arm);
        note *= note;
        float band = min(sndSpectrum(clamp(0.05 - 0.35 * got.mat.w, 0.0, 1.0)), 1.0);
        float occ = clamp(1.25 - 1.5 * used / n, 0.12, 1.0);
        vec3 key = normalize(vec3(-0.5, 0.9, -0.3));
        float dif = clamp(dot(nor, key) * 0.55 + 0.45, 0.0, 1.0);
        float bedded = got.tip < 0.0 ? 1.0 : 0.0;
        float hue = gHue + 0.36 * bedded + 0.22 * abs(2.0 * thread - 1.0) + 0.09 * got.level;
        vec3 base = mix(ink(hue), ink(hue + 0.30), smoothstep(0.35, 0.9, got.along));
        // The last buds wear the next ones as scales: the lattice once more, only drawn.
        Kind k = gKind[2];
        vec3 b = got.mat.xyz;
        float l = max(length(b), 1.0e-3);
        vec2 q = vec2(log(l), atan(b.z, b.x) * k.s);
        vec3 o = nearest(k, q);
        float cell = length(o.xy - q) / sqrt(k.step_ * CO_TAU * k.s);
        float fade = 1.0 - smoothstep(0.10, 0.45, pixel * t / (l * abs(got.tip)));
        float scale_ = mix(0.75, smoothstep(0.62, 0.30, cell), fade);
        float pip = smoothstep(0.20, 0.12, cell) * fade;
        base *= 0.45 + 0.75 * scale_;
        base = mix(base, ink(hue + 0.55), 0.75 * pip);
        col = base * (0.05 + 0.78 * dif * dif) * occ * (1.0 - 0.68 * bedded);
        col += ink(hue + 0.5) * smoothstep(0.35, 0.05, got.along) * (0.25 + 0.8 * hat + 0.5 * band);
        col += base * (1.4 * note * loud + 0.6 * band * band * pulse) * occ;
        col += env * (0.10 + 0.6 * rim) * occ;
        col = mix(col, env * 0.35 + ink(gHue + 0.52) * 0.10, 1.0 - exp(-0.006 * t * t));
    }
    col += ink(gHue + 0.14) * glow * max(0.10 + 0.7 * treb * pulse, 0.0);
    col *= 1.0 - 0.45 * dot(vUv - 0.5, vUv - 0.5);
    col = max(mix(vec3(dot(col, vec3(0.3, 0.6, 0.1))), col, 1.15), 0.0) * 1.6;
    col = col / (1.0 + 0.55 * col);
    fragColor = vec4(grade(col), 1.0);
}
