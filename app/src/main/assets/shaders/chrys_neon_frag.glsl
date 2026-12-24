#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp int;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_camera
//#include lib_palette
//#include lib_scene_grade
//#include lib_chrys

// Neon Chrysanthemum: straight threads of light strung across roses, web inside web inside web.
//
// Family: Maurer roses. Every point of a rose curve is joined by a straight chord to the point a fixed stride further
// round, and as the stride glides the web turns from a net to petals to a star. The chords are taken as one sweep of
// lines, so a ray finds all it crosses by looking for the zeros of one function: silk is spun between them, and rungs
// that crowd for ever toward the ends. In the hole of each web lies the next one, 0.56 times as large and turned by the
// golden angle, and the whole stack grows outward without an end, so there is structure at every scale.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         lifts the rims of the petals and steepens the stack
//   kick         a ring of light runs outward over every web and over the ground
//   snare        the stride snaps wider, so all the webs tighten to stars and let go
//   hats         light the ends of the threads
//   notes        each lights its own twelfth of the threads
//   mids         turn the view and carry the net along
//   build        the stack sinks flat, seen from above, and grows one more petal every bar
//   drop         the far end of each web is tied to the rim of the next: a well of twisted strings
//   section      the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Pulse, TEXTURE Lace, FLOW Stride, TONE Thread to silk, BUILD Petals, SPACE Stack to well
//
// Speed runs the clocks. Morph moves the stride, Warp lifts the rims, Turbulence turns the webs against each other,
// Spawn adds petals, Fractal draws more lace, Front layer thickens the silk, Back layer lights the ground, Detail the
// search.
//
// Written from the mathematics; no code was taken from any published shader.

#define CN_TAU 6.2831853
#define CN_MOST 90
#define CN_INKS 24

vec3 gInk[CN_INKS];
float gLive;
float gHat;
float gRingOn;
float gRing;     // how far out the kick is, as a log
float gFine;
float gSilk;
float gWire;
float gRun;
vec3 gAway;      // where the web being drawn stands

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}
vec2 mul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 rot(float a) { return vec2(cos(a), sin(a)); }

/** One web: a rose, and the chords across it. */
struct Web {
    vec2 petals;    // two whole numbers of petals
    float blend;    // from the one to the other
    float stride;   // a chord joins every point of the rose to the point this much further round
    float deep;     // how far the rose dips between its petals
    float wave;     // the rim rises and falls with the petals
    float turn;
    float size;
    float low;      // the height it lies at
    float size2;    // the same for the far ends of the chords: one web's end can be the next one's rim
    float low2;
    float cords;
    float tint;
    float here;     // how much of it there is
};

vec3 onCurve(Web w, vec2 a, vec2 b, vec2 c, float size, float low) {
    vec2 r = mix(b, c, w.blend);
    return vec3(a * (1.0 - w.deep * (0.5 - 0.5 * r.x)) * size, w.wave * r.y * size + low);
}

float line(float x, float wide) {
    // A line on every whole number, never thinner than a pixel, gone where they would crowd into grey.
    float d = 0.5 - abs(fract(x) - 0.5);
    return smoothstep(1.3 * wide, 0.3 * wide, d) * (1.0 - smoothstep(0.10, 0.35, wide));
}

vec3 gGlow;      // light added
vec4 gFilm;      // silk, weighed by nearness
float gBare;     // what still shows through

/**
 * A web along a ray. The chords sweep a sheet of straight lines, one for every angle: the ray meets the sheet where
 * one function of the angle is zero, so the zeros are looked for once round the rose.
 */
void web(Web w, vec3 ro, vec3 rd, float px, int most) {
    vec3 e1 = normalize(cross(rd, abs(rd.z) < 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)));
    vec3 e2 = cross(rd, e1);
    float dt = CN_TAU / float(most);
    vec2 s1 = rot(dt), sb = rot(dt * w.petals.x), sc = rot(dt * w.petals.y);
    vec2 a = rot(w.turn), b = vec2(1.0, 0.0), c = b;
    vec2 a2 = rot(w.turn + w.stride), b2 = rot(w.stride * w.petals.x), c2 = rot(w.stride * w.petals.y);
    float g1 = 0.0, clear_ = 0.35 + 0.65 * gBare;
    vec3 P1 = vec3(0.0), Q1 = P1;
    for (int i = 0; i <= CN_MOST; i++) {
        if (i > most) break;
        vec3 p = onCurve(w, a, b, c, w.size, w.low) - ro, q = onCurve(w, a2, b2, c2, w.size2, w.low2) - ro;
        vec3 P = vec3(dot(p, e1), dot(p, e2), dot(p, rd));
        vec3 Q = vec3(dot(q, e1), dot(q, e2), dot(q, rd));
        float g = P.x * Q.y - P.y * Q.x;
        if (i > 0 && g1 * g < 0.0) {
            float f = g1 / (g1 - g);
            vec3 U = mix(P1, P, f), V = mix(Q1, Q, f);
            vec3 along = V - U;
            float len = length(along.xy) + 1e-5;
            float s = -dot(U.xy, along.xy) / (len * len);      // how far along the chord
            float t = mix(U.z, V.z, s);
            if (s > 0.0 && s < 1.0 && t > 0.05) {
                vec3 side = mix(P - P1, Q - Q1, s) / dt;
                vec3 n = cross(along, side);
                float lie = abs(n.z) / (length(n) + 1e-6);       // 1 flat to the eye .. 0 edge on: there it folds over
                float slope = abs(n.z) / len + 1e-6;             // across, from one angle to the next
                float th = (float(i) - 1.0 + f) * dt;
                float wide = px * t;
                float id = th / CN_TAU * w.cords;
                float gap = slope * CN_TAU / w.cords;           // from one cord to the next, as seen
                float near = floor(id + 0.5);
                float off = abs(id - near) * gap;
                float big = step(mod(near, 4.0), 0.5);
                float tube = min(0.0030 * w.size, 0.0045 * t) * (0.4 + 1.0 * big);
                float seen = max(tube, 0.7 * wide);
                float core = smoothstep(1.4 * seen, 0.4 * seen, off) * (tube / seen) * (1.0 - smoothstep(0.25, 0.8, wide / gap));
                float halo = seen / (off + seen);
                halo = halo * halo * smoothstep(0.0, 6.0 * seen, gap) * (0.3 + 0.7 * tube / seen);
                float rim = min(s, 1.0 - s);
                float rung = log(s / (1.0 - s));                // ever closer toward the ends
                float rw = 1.6 * wide / (len * s * (1.0 - s) + 1e-5);
                float hair = line(id * 4.0, 5.0 * wide / gap);
                float net = line(rung * 1.6 + 0.35 * gRun, 1.6 * rw);
                float net2 = line(rung * 6.4 - 0.35 * gRun, 6.4 * rw);
                float note = sndChroma(mod(near, 12.0));
                note = note * note * gLive;
                float R = length(ro + rd * t + gAway);
                float ring = gRingOn * exp(-6.0 * pow(log(R + 1e-3) - gRing, 2.0));
                float fold = 1.0 - lie;
                float hue = w.tint + 0.16 * fold + 0.13 * cos(th * mix(w.petals.x, w.petals.y, step(0.5, w.blend))) * abs(2.0 * w.blend - 1.0) + 0.16 * abs(2.0 * s - 1.0);
                vec3 lit = ink(hue), other = ink(hue + 0.33);
                float close = smoothstep(0.25, 1.1, t);
                float fog = w.here * exp(-0.07 * t) * clear_ * close;
                float lamp = 0.25 + 0.75 * pow(abs(dot(normalize(n), normalize(vec3(0.5, 0.6, 0.62)))), 3.0);
                // The silk between the cords.
                vec3 silk = lit * (0.10 + 1.1 * lamp) * (0.35 + 0.65 * abs(2.0 * s - 1.0));
                silk += other * (hair * 0.35 + net * 0.8 + net2 * 0.35) * gFine * (0.4 + lamp);
                silk += lit * (note * 0.7 + ring * 0.45);
                float al = clamp(gSilk * (0.30 + 0.70 * fold * fold) + 0.3 * gFine * net, 0.0, 0.94) * w.here * close;
                float weigh = al * exp(-1.8 * t);
                gFilm += vec4(silk * exp(-0.07 * t), 1.0) * weigh;
                gBare *= 1.0 - al;
                // The cords themselves.
                vec3 hot = mix(lit, vec3(1.0), 0.12);
                gGlow += fog * gWire * hot * core * (0.22 + 0.5 * big + 0.9 * note + 1.0 * ring);
                gGlow += fog * gWire * lit * halo * (0.05 + 0.10 * big + 0.3 * note + 0.5 * ring);
                gGlow += fog * gWire * mix(other, vec3(1.0), 0.4) * (0.30 + 0.6 * gHat) * halo * smoothstep(0.03, 0.0, rim);
            }
        }
        g1 = g; P1 = P; Q1 = Q;
        a = mul(a, s1); b = mul(b, sb); c = mul(c, sc);
        a2 = mul(a2, s1); b2 = mul(b2, sb); c2 = mul(c2, sc);
    }
}

/** Under the webs lies one more surface, inlaid with roses inside roses, each drawn round the last, for ever. */
vec3 inlay(vec2 q, float foot, float K) {
    vec3 col = ink(0.62) * (0.035 + 0.30 * exp(-2.5 * length(q)));
    float lr = log(length(q) + 1e-4), an = atan(q.y, q.x);
    float turn = 0.0;
    for (int i = 0; i < 4; i++) {
        // A rose of twice the petals grows on the bends of the last one.
        float two = exp2(float(i)), wob = cos(K * two * an + turn * 2.0 + 0.3 * gRun);
        turn += 0.42 * wob / (1.0 + 0.5 * float(i));
        float v = lr * (0.9 * two) + turn * (1.0 + 0.25 * float(i)) - 0.16 * gRun;
        float w = abs(fract(v) - 0.5) * 2.0;
        float f = foot * two * (2.2 + K * 0.4) / (length(q) + 1e-4);
        col += ink(0.55 + 0.09 * float(i) + 0.10 * w) * (0.10 * w * w + (0.34 - 0.09 * float(i)) * smoothstep(1.0 - min(0.03 * two, 2.5 * f) - 2.0 * f, 1.0, w)) * (1.0 - smoothstep(0.05, 0.28, f));
    }
    // Two families of spirals weave a net over them.
    float net = 0.0, f = foot * 4.0 / (length(q) + 1e-4);
    for (int i = 0; i < 2; i++) {
        float side = i == 0 ? 1.0 : -1.0;
        net += line(an * 12.0 / CN_TAU + side * (lr * 2.5 + 0.8 * turn) + 0.10 * gRun, 1.2 * f + 0.015);
    }
    col += ink(0.30 + 0.05 * turn) * net * 0.26;
    float ring = gRingOn * exp(-6.0 * pow(lr - gRing, 2.0));
    return col * (0.8 + 1.2 * ring) * (1.0 + 0.8 * uBackLayer);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gLive = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * gLive;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * gLive;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * gLive;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * gLive;
    gHat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * gLive;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;

    float tone = 0.72 + 0.6 * (k3 - 0.5) + 0.13 * sect + 0.05 * sin(0.3 * mt) + 0.05 * held * climb + 0.3 * open_;
    for (int i = 0; i < CN_INKS; i++) {
        float t = float(i) / float(CN_INKS);
        vec3 c = 0.5 + 0.5 * cos(CN_TAU * (vec3(0.0, 0.36, 0.68) + t + tone));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.7);
        gInk[i] = mix(c, pal(t + tone), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
    float beat = 2.0 * k0 + 4.0 * max(k0 - 0.5, 0.0);    // 1 as designed, 4 at the end of the slider
    gFine = 2.0 * k1 + uFractal;
    gSilk = 0.72 * (1.0 - 0.8 * smoothstep(0.5, 0.0, k3)) + 0.25 * smoothstep(0.5, 1.0, k3) + 0.3 * uFrontLayer;
    gWire = 1.0 + 0.8 * smoothstep(0.5, 0.0, k3) - 0.65 * smoothstep(0.5, 1.0, k3);
    gWire *= (1.0 + 0.4 * (beat - 1.0) * step(1.0, beat) * (bass - 0.4)) / (1.0 + 0.2 * held * climb);
    gRing = 1.7 - 3.6 * kick;
    gRingOn = (1.0 - 0.4 * open_) * beat * smoothstep(0.02, 0.5, kick);
    gRun = 0.5 * mt;

    const float STEP = 0.56;                        // from one web to the next one in
    float yaw = 0.16 * mt, el = 0.84 + 0.24 * sin(1.1 * bars);
    el = mix(el, 1.30, held * smoothstep(0.0, 4.0, climb));
    el = mix(el, 1.45 + 0.07 * sin(1.7 * bars), open_);
    float dist = mix(mix(2.1, 2.5, held), 1.9, open_) * (1.0 - 0.5 * (k5 - 0.5));
    float flat_ = held * smoothstep(0.0, 4.0, climb);
    float cone = mix(-0.46 + 0.16 * sin(0.8 * bars), 0.0, flat_);
    cone = mix(cone, 1.9, open_) + (k5 - 0.5) * (0.9 + 0.8 * open_);
    cone *= 1.0 + (0.20 - 0.10 * open_) * beat * (bass - 0.45);
    vec3 fw = -vec3(sin(yaw) * cos(el), cos(yaw) * cos(el), sin(el));
    vec3 rt = normalize(cross(fw, vec3(0.0, 0.0, 1.0)));
    vec3 up = cross(rt, fw);
    // In the verse it stands to one side and looks across; the build brings it over the middle.
    float aside = (1.0 - 0.75 * held * smoothstep(0.0, 4.0, climb)) * (1.0 - 0.6 * open_);
    vec3 ro = vec3(0.0, 0.0, 0.6 * min(cone, 0.0)) - fw * dist + aside * 0.62 * (rt * mix(0.4, 1.0, clamp(uResolution.x / uResolution.y, 0.0, 1.0)) * sin(0.9 * bars + 0.6) + normalize(vec3(up.xy, 0.0)) * (0.7 * open_ - 0.35));
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, uCamFocal)));
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));

    vec3 heart = normalize(vec3(0.0, 0.0, -0.12) - ro);
    float off = acos(clamp(dot(rd, heart), -1.0, 1.0));
    // Over the stack hangs a flat canopy of the same webs: a ray that climbs meets that one.
    float sky = rd.z > 0.0 ? 1.0 : 0.0;
    if (sky > 0.5) { ro.z = 0.52; rd.z = -rd.z; cone = 0.0; }
    float count = 4.4 + 0.9 * sin(0.45 * bars) + 0.9 * held * climb + 1.6 * open_ * sin(1.1 * bars) + 2.0 * uSpawn + (k4 - 0.5) * (k4 < 0.5 ? 3.0 : 7.0);
    count = max(count, 1.0);
    float go = 0.10 * bt;
    float whole = floor(go), part = go - whole;
    int most = int(clamp(uSteps * 0.6, 32.0, float(CN_MOST)));
    // The ground: a floor, or in the drop the wall of the well.
    float sl = max(cone, 0.0), zc = ro.z + 0.12 - 3.0 * min(cone, 0.0);
    float A = sl * sl * dot(rd.xy, rd.xy) - rd.z * rd.z, B = sl * sl * dot(ro.xy, rd.xy) - zc * rd.z, C = sl * sl * dot(ro.xy, ro.xy) - zc * zc;
    float disc = max(B * B - A * C, 0.0);
    float t1 = (-B - sqrt(disc)) / A, t2 = (-B + sqrt(disc)) / A;
    float tg = min(t1, t2) > 0.0 ? min(t1, t2) : max(t1, t2);
    vec2 q = tg > 0.0 ? ro.xy + rd.xy * tg : normalize(rd.xy) * 60.0;
    float squeeze = 0.6 + 0.35 / max(abs(rd.z), 0.03);
    gBare = 1.0; gFilm = vec4(0.0); gGlow = vec3(0.0);
    for (int i = 0; i < 9; i++) {
        gAway = vec3(0.0);
        vec3 o = ro, d = rd;
        float p = px;
        float at = float(i) - part - 0.6 * sky, J = float(i) + whole + 3.0 * sky;       // where it is now, and which one it is
        Web w;
        w.petals = floor(count) + vec2(0.0, 1.0);
        w.blend = smoothstep(0.0, 1.0, fract(count));
        w.stride = mix(2.0, 1.35, open_) + (0.25 + 0.9 * k2) * mix(1.0, 0.75, open_) * sin(0.7 * bars + 0.8 * at)
                 + 1.6 * (k2 - 0.5) + 0.6 * uMorph + (0.15 * beat) * (1.0 - 0.6 * open_) * snare + 0.05 * (mids - 0.5);
        w.deep = 0.70 + 0.18 * sin(0.8 * bars + 0.5 * at) + 0.3 * (k4 - 0.5);
        w.wave = 0.11 * (1.0 + 0.65 * beat * (bass - 0.4)) + 0.2 * uWarp;
        w.turn = 2.4 * J + (0.10 + 0.5 * uTurbulence) * sin(0.4 * mt + 0.7 * at);
        w.size = 5.0 * pow(STEP, at);
        w.low = cone * w.size;
        w.size2 = w.size * mix(1.0, STEP, open_);
        w.low2 = cone * w.size2;
        w.cords = 120.0;
        w.tint = 0.13 * J;
        w.here = smoothstep(0.0, 0.8, at) * smoothstep(7.0, 6.2, at);
        if (i == 8) {
            // On the floor lies a meadow of lesser webs, each at a stride of its own.
            const vec2 CELL = vec2(1.0, 1.7320508) * 1.9;
            vec2 c1 = floor(q / CELL + 0.5) * CELL, c2 = (floor(q / CELL) + 0.5) * CELL;
            vec2 c = dot(q - c1, q - c1) < dot(q - c2, q - c2) ? c1 : c2;
            float h = fract(sin(dot(c, vec2(1.71, 2.93))) * 43.7);
            w.stride = 1.9 + 0.75 * sin(0.7 * bars + 6.3 * h);
            w.size = 1.05; w.size2 = 1.05; w.low = 0.0; w.low2 = 0.0; w.wave = 0.0;
            w.turn = 6.3 * h + 0.2 * mt * (h > 0.5 ? 1.0 : -1.0);
            w.cords = 60.0;
            w.tint = 0.42 + 0.30 * h + 0.13 * go;
            gAway = vec3(c, 0.0);
            o = vec3(q - c, tg); d = vec3(0.0, 0.0, -1.0);
            p = px * squeeze;
            w.here = 0.75 * (1.0 - open_) * step(0.0, tg) * (1.0 - smoothstep(0.02, 0.09, p * tg));
        }
        if (w.here < 0.002 || gBare < 0.04) continue;
        // Where the ray goes through the slab that the web lies in: most webs are missed.
        float top = w.wave * w.size, z0 = min(w.low, w.low2) - top, z1 = max(w.low, w.low2) + top;
        float ta = (z0 - o.z) / d.z, tb = (z1 - o.z) / d.z;
        float tn = max(min(ta, tb), 0.0), tx = max(ta, tb);
        if (tx < 0.0) continue;
        vec2 dir = d.xy;
        float tc = clamp(-dot(o.xy, dir) / max(dot(dir, dir), 1e-6), tn, tx);
        if (length(o.xy + dir * tc) > w.size) continue;
        web(w, o, d, p, most);
    }
    // Seen flat it is squeezed, so a pixel covers more of it.
    vec3 back = inlay(q, px * max(tg, 0.1) * squeeze, 3.0) * exp(-0.05 * max(tg, 0.0));
    back += (ink(0.62) * 0.16 + ink(0.13 * go + 0.1) * 0.10) * exp(-9.0 * abs(rd.z)) * (1.0 - open_);
    back *= smoothstep(0.03, 0.22, off);
    gGlow /= 1.0 + 0.75 * max(gGlow.r, max(gGlow.g, gGlow.b));
    vec3 film = gFilm.rgb / max(gFilm.a, 1e-5);
    vec3 col = mix(film, back, gBare) + gGlow;
    col += (ink(0.13 * (go + 6.5)) * 0.9 * exp(-14.0 * off) + ink(0.13 * (go + 5.0)) * 0.16 * exp(-4.0 * off)) * (0.7 + 0.5 * bass);
    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    // A soft shoulder: light gathers and never clips.
    col = max(col, 0.0) * 1.35;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.25), 1.0);
}
