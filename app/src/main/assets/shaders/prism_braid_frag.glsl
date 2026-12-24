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

// Prism Braid: three strands of light plaited over and under one another, each of them a plait of three, each of those a
// twisted cord; and the whole is itself one strand of a greater plait, that draws together as the music builds.
//
// Fractal family: a braid of braids. One rule serves every size: three dancers go through a figure of eight, a third of the
// way apart, and what they leave behind them in time is the plait. A strand is not smooth but the same dance, a third as
// large and three times as quick. Behind it hangs the template of Lorenz, the sheet on which all his knots are drawn: it
// winds about a hole, doubles its width in every turn, splits, and folds over on itself.
//
// Music: the dance goes in steps, one to a beat, quick at first and then settling. The kick is a ring of light that runs
// down the plait and over the sheet behind; the snare lets the strands stand apart; the bass is their girth; the mids twist
// the cords; each strand has its note; the hats run as sparks along the cords; the pitch leads the lamp. In the build we
// draw back bar by bar, and two more braids come out of the haze and plait themselves with the first. On the drop we look
// down the heart of the knot: plaited rings of thread, one within another without end, opening outward like a rose.
//
// Morph makes the figure of eight flat or deep, Formula the pace of the plait, Warp winds the way, Turbulence frets the
// strands, Spawn brings the other two braids in, Fractal parts the small plait, Front layer is the girth, Back layer the
// light of the sheet, Soft shadows the dark between strands, Escape colour how far the hue goes from strand to strand.
// The knobs: 0 PULSE how hard it answers; 1 TEXTURE smooth strands, or strands plaited and corded; 2 FLOW the pace and the
// winding; 3 TONE the hues and how much light is in the strands; 4 BUILD one braid, or three together; 5 SPACE how near.
//
// Cost: one loop of at most 84 looks; a braid is opened only near by. The rose of the drop is drawn without a march. Own
// code.

#define BR_TAU 6.2831853
#define BR_THIRD 2.0943951
#define BR_STEPS 84
#define BR_INKS 8
#define BR_RINGS 7

vec3 gInk[BR_INKS];
float gPulse;
float gKick;
float gKickAt;
float gTone;
float gBars;
float gStep;       // the dance: how far on

float gGo;         // how far down the braid we are
vec4 gCoil;        // how the way winds: how far and how fast, twice
vec2 gWide;        // the figure of eight, across and deep
float gPace;       // turns of it to a length
float gGirth;
float gFine;       // 0 a strand is smooth, 1 it is a plait
float gCord;       // how deep the twist of a cord is cut
float gTwist;
float gFray;
float gSpread;     // how far off the other two braids are
vec3 gEye;

// What the last look saw.
vec3 gWho;         // which braid, which strand, which cord
vec2 gRound;       // where on the cord: round it, and along it
float gSunk;       // how deep between the others
float gGlow;       // how far the nearest strand is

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

/** Where the middle of the braid is at z. */
vec2 way(float z) {
    return gCoil.x * vec2(sin(gCoil.y * z), cos(gCoil.y * z) - 1.0) + gCoil.z * vec2(cos(gCoil.w * z + 1.0), sin(gCoil.w * z));
}

/** The figure of eight: where the dancer is, and which way the dancer goes. */
vec4 eight(float f, vec2 wide) {
    float c = cos(f), s = sin(f);
    return vec4(wide * vec2(s, 2.0 * s * c), wide * vec2(c, 2.0 - 4.0 * s * s));
}

/** How far c is from a line that leans by v: seen square on, not along the slice. */
float off(vec2 c, vec2 v) {
    float along = dot(c, v);
    return sqrt(max(dot(c, c) - along * along / (1.0 + dot(v, v)), 1.0e-8));
}

float braid(vec3 p) {
    float wa = gCoil.y * p.z, wb = gCoil.w * p.z;
    vec4 wind = vec4(sin(wa), cos(wa), cos(wb + 1.0), sin(wb));
    vec2 mid = gCoil.x * vec2(wind.x, wind.y - 1.0) + gCoil.z * wind.zw;
    float z = p.z - gGo;
    float wave = z - 16.0 * gKickAt;
    float girth = gGirth * (1.0 + 0.16 * gKick * gPulse * exp(-0.5 * wave * wave));
    float f0 = 0.17 * p.z + 0.12 * gStep;
    vec4 us = eight(f0, vec2(2.6, 1.42));
    vec2 vm = gCoil.x * gCoil.y * vec2(wind.y, -wind.x) + gCoil.z * gCoil.w * vec2(-sin(wb + 1.0), cos(wb));
    float d = 1.0e3;
    gGlow = 1.0e3;
    for (int b = 0; b < 3; b++) {
        vec2 c0 = p.xy - mid;
        vec2 v0 = vm;
        if (b > 0) {
            vec4 e0 = (eight(f0 + BR_THIRD * float(b), vec2(2.6, 1.42)) - us) * gSpread;
            c0 -= e0.xy;
            v0 += 0.17 * e0.zw;
        }
        float air = off(c0, v0) - 1.34;
        if (air > d) continue;
        if (air > 0.35) { d = min(d, air * 0.85); continue; }
        float f1 = gPace * p.z + gStep + 1.3 * float(b);
        for (int i = 0; i < 3; i++) {
            float f = f1 + BR_THIRD * float(i);
            vec4 e1 = eight(f, gWide);
            vec2 v1 = v0 + e1.zw * gPace;
            vec2 c1 = c0 - e1.xy;
            float l1 = off(c1, v1);
            gGlow = min(gGlow, l1);
            float near = l1 - 0.40 * girth;
            if (near - 0.03 > d) continue;
            if (near > 0.16) { d = min(d, (near - 0.03) * 0.90); continue; }
            // The small plait: a third as large, and quicker.
            float pace2 = 3.0 * gPace;
            for (int j = 0; j < 3; j++) {
                float g = 3.0 * f + 0.5 * gStep + gFray * sin(2.0 * p.z + float(i)) + BR_THIRD * float(j);
                vec4 e2 = eight(g, vec2(0.215, 0.118) * girth * gFine);
                vec2 v2 = v1 + e2.zw * pace2;
                vec2 c2 = c1 - e2.xy;
                float l2 = off(c2, v2);
                float thick = mix(0.31, 0.128, gFine) * girth;
                float t = l2 - thick;
                if (t > d + 0.02) continue;
                float cut = 0.5;
                if (t < 0.06) {
                    cut = 0.5 + 0.5 * cos(5.0 * atan(c2.y, c2.x) + gTwist * p.z * 9.0);
                    t += gCord * (1.0 - cut) * thick * smoothstep(0.06, 0.03, t);
                }
                t *= 0.92 / sqrt(1.0 + 0.55 * dot(v2, v2) * smoothstep(0.0, 0.1, abs(t)));
                if (t < d) {
                    d = t;
                    gWho = vec3(float(b), float(i), float(j));
                    gRound = vec2(cut, g);
                    gSunk = clamp(length(c1) / (0.36 * girth), 0.0, 1.0) * mix(0.55, 1.0, clamp(length(c0) / 0.95, 0.0, 1.0));
                }
                if (gFine < 0.02) break;
            }
        }
    }
    return max(d, 0.8 - length(p - gEye));
}

/** The template of Lorenz on the far wall: threads that wind about a hole and are twice as far apart after every turn. */
vec3 sheet(vec2 u, float w, float bright) {
    // The holes stand on a slope, no two at one height; once round, the slope has gone up by one whole pair of them.
    u = vec2(u.x + 0.45 * u.y, u.y + u.x / 3.0);
    u += vec2(0.17, 0.24) * vec2(sin(3.14159265 * u.y + 0.11 * gBars), sin(1.04719755 * u.x - 0.09 * gBars));
    vec2 q = abs(fract(u * 0.5) * 2.0 - 1.0) - vec2(0.30, 0.62);
    float r = length(q) + 1.0e-4;
    float turn_ = atan(q.y, q.x) / BR_TAU;
    // The width doubles in a turn, so the same thread comes round to its neighbour's place.
    float x = 0.42 * log2(r) - turn_ + 0.05 * gStep;
    float lane = x * 5.0;
    float silk = 0.5 + 0.5 * sin(BR_TAU * x);
    float fine = 5.0 * w / (r * 0.7);
    float line = smoothstep(0.12 + fine, 0.02, abs(fract(lane) - 0.5) * 2.0) * smoothstep(1.2, 0.3, fine);
    float fade = smoothstep(0.03, 0.30, r);
    vec3 c = mix(ink(gTone - 0.22), ink(gTone - 0.12), silk) * (0.22 + 0.42 * silk * silk) * (0.35 + 0.65 * fade);
    c += ink(gTone - 0.14 + 0.05 * sin(floor(lane))) * line * 0.55 * fade;
    c += ink(gTone + 0.10) * 0.34 * exp(-5.0 * r);
    return c * bright;
}

/** The rose of the drop: rings of thread, each a plait closed on itself, one in another without end. */
vec4 rose(vec2 u, float px, float hats, float awake, out float left) {
    vec3 col = vec3(0.0);
    float thr = 1.0;
    float x = 0.5 * gBars;
    float whole = floor(x), part = x - whole;
    for (int i = 0; i < BR_RINGS; i++) {
        float place = float(i) - part;
        float size = 1.75 * exp2(-0.92 * place);
        float id = float(i) + whole;
        // The farther in, the farther off: they lie along a horn that sways.
        vec2 q = (u - 0.10 * (place + 1.0) * vec2(sin(0.43 * gBars), cos(0.37 * gBars))) / size;
        float r = length(q);
        float m = 3.0 + mod(2.0 * id, 3.0);
        float deep = (0.33 + 0.05 * sin(0.7 * gBars + 1.9 * id)) * sqrt(3.0 / m);
        if (abs(r - 1.0) > deep + 0.24 || thr < 0.03) continue;
        float a = atan(q.y, q.x);
        float way_ = mod(id, 2.0) < 0.5 ? 1.0 : -1.0;
        float w = 1.2 * px / size;
        float thick = 0.070 * gGirth;
        float fog = exp(-0.16 * (place + 1.0)) * smoothstep(-1.0, 0.0, place);
        float band = exp(-1.6 * (6.0 - 7.0 * gKickAt - place) * (6.0 - 7.0 * gKickAt - place)) * gKick * gPulse;
        float top = -1.0e3, cover = 0.0, dusk = 0.0;
        vec3 best = vec3(0.0);
        for (int j = 0; j < 3; j++) {
            float f = m * a + BR_THIRD * float(j) + way_ * gStep;
            float rho = 1.0 + deep * sin(f);
            float lean = 1.0 / sqrt(1.0 + deep * deep * m * m * cos(f) * cos(f) / (rho * rho));
            float c = (r - rho) * lean;
            float high = sin(2.0 * f);
            dusk = max(dusk, smoothstep(2.6, 0.8, abs(c) / thick));
            if (abs(c) > thick * 1.15 + w) continue;
            for (int k = 0; k < 3; k++) {
                float g = 4.0 * f + 0.5 * gStep + BR_THIRD * float(k);
                float slim = thick * mix(0.9, 0.40, gFine);
                float o = (c - thick * 0.62 * gFine * sin(g)) / slim;
                float in_ = smoothstep(1.0 + w / slim, 1.0 - w / slim, abs(o));
                float h = high + 0.35 * sin(2.0 * g) + 0.1 * sqrt(max(1.0 - o * o, 0.0));
                if (in_ > 0.02 && h > top) {
                    top = h;
                    cover = in_;
                    float round_ = sqrt(max(1.0 - o * o, 0.0));
                    float twist = 0.5 + 0.5 * cos(3.0 * asin(clamp(o, -1.0, 1.0)) + 3.0 * g);
                    twist = mix(0.7, twist, smoothstep(0.5, 0.08, w / slim) * clamp(gCord * 9.0, 0.0, 1.0));
                    float lamp = 0.5 + 0.5 * dot(q / r, vec2(0.5, 0.86)) * o + 0.35 * round_;
                    float hue = gTone + 0.07 * float(j) + 0.02 * float(k) + 0.035 * mod(id, 3.0);
                    vec3 own = ink(hue);
                    float note = sndChroma(mod(floor(id) * 5.0 + 4.0 * float(j), 12.0));
                    float under = mix(0.40, 1.0, smoothstep(-1.1, 0.7, h));
                    vec3 c3 = own * (0.14 + 0.95 * lamp * lamp) * (0.6 + 0.4 * twist) + own * own * round_ * round_ * 0.5;
                    // Light leaves the rim of a thread a little later for every colour.
                    vec3 rim = smoothstep(vec3(0.50, 0.62, 0.74), vec3(0.78, 0.86, 0.94), vec3(abs(o))) * smoothstep(1.05, 0.9, abs(o));
                    c3 += rim.rgb * mix(vec3(1.0), ink(hue + 0.15), 0.6) * 0.42;
                    c3 += mix(own, vec3(1.0), 0.45) * pow(round_, 14.0) * (0.22 + 0.4 * band);
                    float spark = 0.5 + 0.5 * cos(2.0 * f - 3.0 * gStep);
                    spark *= spark; spark *= spark; spark *= spark;
                    c3 += ink(hue + 0.10) * (spark * (0.25 + 0.9 * hats) + 0.55 * band + 0.4 * note * note * awake) * (0.3 + 0.7 * round_);
                    best = c3 * under;
                }
                if (gFine < 0.02) break;
            }
        }
        col += thr * best * cover * fog;
        thr *= (1.0 - cover) * (1.0 - 0.45 * dusk);
    }
    left = thr;
    return vec4(col, 1.0 - thr);
}

void main() {
    vec2 uv = growBirths2(view());
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    gPulse = 2.0 * k0 * (0.4 + 1.2 * k0);
    gKick = min(neonKick(), 1.0) * awake;
    gKickAt = 1.0 - gKick;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2);
    float hats = neonSparkle();
    vec3 clock = uSoundTimeSped;
    // A dance step to a beat: off quickly, and settled.
    float ph = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    float step_ = mix(ph, 1.0 - (1.0 - ph) * (1.0 - ph) * (1.0 + 0.6 * ph), 0.55);
    float beats = mod(SND_BEAT_COUNT, 240.0) + step_;
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.35);
    gBars = SND_BAR_COUNT + into;
    float drop = SND_IN_DROP;
    float c0 = smoothstep(0.0, 1.0, SND_CLIMB), c1 = smoothstep(1.0, 2.0, SND_CLIMB), c2 = smoothstep(2.0, 3.0, SND_CLIMB), c3 = smoothstep(3.0, 4.0, SND_CLIMB);
    float sect = SND_SECTION_GLIDE;

    gTone = 0.12 + 0.9 * neonKnob(3) + 0.06 * sect + 0.016 * gBars + 0.05 * drop + 0.05 * SND_CHORD_HUE;
    vec3 jewel[BR_INKS] = vec3[BR_INKS](
        vec3(0.00, 0.62, 0.66), vec3(0.02, 0.30, 0.88), vec3(0.24, 0.12, 0.86), vec3(0.58, 0.06, 0.78),
        vec3(0.90, 0.06, 0.46), vec3(0.98, 0.24, 0.14), vec3(0.96, 0.55, 0.06), vec3(0.20, 0.64, 0.28));
    for (int i = 0; i < BR_INKS; i++) {
        float t = float(i) / float(BR_INKS);
        gInk[i] = neonPal(jewel[i], t);
    }

    gCoil = vec4(0.8 * (0.3 + 1.4 * k2) * (1.0 - 0.4 * c2), 0.23, 0.30 * (0.4 + k2) + 0.4 * neonFlow(), 0.41);
    gWide = vec2(0.78 + 0.05 * snare * gPulse, 0.44 + 0.04 * snare * gPulse) * (1.0 + vec2(-0.3, 0.45) * neonForm());
    gPace = 1.0 + 0.35 * neonKnob(2) + 0.4 * clamp(uFormula, 0.0, 1.0);
    gStep = BR_THIRD * 0.25 * beats;
    gGirth = (0.94 + 0.10 * bass * gPulse) * (1.0 + 0.3 * uFrontLayer);
    gFine = smoothstep(0.0, 0.4, k1) * (1.0 + 0.25 * uFractal);
    gCord = 0.24 * smoothstep(0.2, 0.8, k1) + 0.02;
    gTwist = 1.0 + 0.8 * smoothstep(0.4, 1.0, k1);
    gFray = 0.8 * neonChaos();
    float met_ = clamp(0.25 * (c0 + c1 + c2 + c3) + 1.6 * (clamp(uKnob[4], 0.0, 1.0) - 0.5) + uSpawn, 0.0, 1.0);
    gSpread = mix(2.7, 1.0, met_);

    // The way: round the braid and off to its side, now along it and now across; in the build farther off, bar by bar.
    gGo = (0.5 + 0.7 * k2) * clock.x + 0.7 * gBars;
    float round_ = 0.62 * gBars + 0.9 * sect + 0.10 * clock.y;
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float stand = (2.75 + 0.45 * sin(1.1 * gBars + 0.6)) * exp2(-0.9 * neonKnob(5)) + 2.6 * met_;
    vec3 ro = vec3(way(gGo) + stand * vec2(cos(round_), sin(round_)), gGo);
    gEye = ro;
    float ahead = 2.3 + 1.7 * sin(0.95 * gBars + 0.4);
    vec3 ta = vec3(way(gGo + ahead), gGo + ahead);
    if (met_ > 0.0) {
        // Three together: we look at the middle of the three.
        ta.xy -= eight(0.17 * ta.z + 0.12 * gStep, vec2(2.6, 1.42)).xy * met_ * met_;
        vec2 mid_ = eight(0.17 * gGo + 0.12 * gStep, vec2(2.6, 1.42)).xy * met_ * met_;
        ro.xy -= mid_;
        gEye = ro;
    }
    vec3 fw = normalize(ta - ro);
    float roll = 0.9 * sin(0.37 * gBars + 0.8);
    vec3 up0 = normalize(vec3(sin(roll) * 0.4, cos(roll) * 0.4, 0.9 * sin(0.21 * gBars) + 0.2));
    vec3 rt = normalize(cross(up0, fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * 0.70 * mix(0.80, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.15 * uCamDolly);
    vec3 view_ = uCamBasis * vec3(uv, focal);
    vec3 rd = normalize(mat3(rt, up, fw) * view_);
    float px = 2.0 / (uResolution.y * focal);
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 lamp = normalize(rt * 0.55 + up * (0.4 + 0.6 * high) - fw * 0.55);
    float light = clamp(0.5 + neonKnob(3), 0.0, 1.0);
    float back = 1.0 + 0.8 * uBackLayer;

    vec3 col = vec3(0.0);
    float left = 1.0;
    // The rose opens from the middle of the frame outward.
    vec2 flat_ = view_.xy / max(view_.z, 0.2) * focal;
    float open_ = drop * 3.2 - length(flat_);
    float in_ = smoothstep(0.0, 0.35, open_);
    float leave = 1.0;
    if (in_ > 0.0) {
        float thr;
        vec2 u = flat_ * exp2(-0.6 * neonKnob(5)) / mix(0.78, 1.0, smoothstep(0.42, 1.0, narrow));
        vec4 c = rose(u, 2.0 / uResolution.y, hats, awake, thr);
        // Behind the threads the sheet goes down as a horn into the light.
        u -= 0.55 * vec2(sin(0.43 * gBars), cos(0.37 * gBars));
        float r = length(u) + 1.0e-3;
        vec2 w = vec2(atan(u.y, u.x) * 6.0 / BR_TAU, 1.6 * log2(r) - 0.6 * gBars);
        vec3 wall = sheet(w, 2.4 / (uResolution.y * r), 1.3 * back) * smoothstep(0.0, 0.5, r);
        wall += ink(gTone + 0.24) * (0.75 + 0.7 * gKick * gPulse) * exp(-3.2 * r);
        col = c.rgb + thr * wall;
        col *= in_;
        leave = 1.0 - in_;
    }
    if (leave > 0.0) {
        int most = int(clamp(uSteps, 40.0, float(BR_STEPS)));
        float reach = 19.0;
        float t = 0.4, least = 1.0e3;
        int tap = 0;
        bool look = false, hit = false;
        vec3 n = vec3(0.0), at = ro, who = vec3(0.0), halo = vec3(0.0);
        vec3 seen = vec3(0.0);
        for (int i = 0; i < BR_STEPS + 4; i++) {
            vec3 e = vec3(0.0);
            vec3 p = ro + rd * t;
            if (look) {
                e = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
                p = at + e * (0.7 * px * t + 0.0012);
            }
            float d = braid(p);
            if (!look) {
                if (i >= most) break;
                if (d > 0.45 * px * t + 0.0003) {
                    halo += ink(gTone + 0.09 * gWho.y) * min(d, 0.3) * exp(-3.0 * max(gGlow - 0.3, 0.0) - 0.12 * t);
                    t += d;
                    if (t > reach) break;
                    continue;
                }
                at = p;
                who = gWho;
                seen = vec3(gRound, gSunk);
                look = true;
                hit = true;
                continue;
            }
            n += e * d;
            if (++tap > 3) break;
        }
        // The far wall, where the ray goes out through it.
        vec2 mid = way(gGo);
        vec2 o = ro.xy - mid;
        float aa = dot(rd.xy, rd.xy) + 1.0e-4, bb = dot(o, rd.xy);
        float far = (-bb + sqrt(max(bb * bb - aa * (dot(o, o) - 121.0), 0.0))) / aa;
        vec2 w = o + rd.xy * far;
        float zz = rd.z * far;
        float haze = exp(-0.022 * max(far - 9.0, 0.0));
        float wave = abs(zz) - 16.0 * gKickAt;
        float band = exp(-0.10 * wave * wave) * gKick * gPulse;
        vec3 wall = sheet(vec2(atan(w.y, w.x) * 6.0 / BR_TAU, (zz + 0.35 * gGo) * 0.10), px * far * 0.10, (0.85 + 1.3 * band) * back);
        wall = mix(ink(gTone - 0.12) * 0.28, wall, haze);
        vec3 c = wall;
        if (hit) {
            n = normalize(n + 1.0e-6);
            float ndv = clamp(-dot(n, rd), 0.0, 1.0);
            float wave2 = at.z - gGo - 16.0 * gKickAt;
            float ring = exp(-0.5 * wave2 * wave2) * gKick * gPulse;
            float hue = gTone + (0.125 + 0.10 * uEscapeColor) * who.y + 0.022 * who.z + 0.05 * who.x;
            vec3 own = ink(hue);
            float key = 0.5 + 0.5 * dot(n, lamp);
            float sunk = mix(1.0, 0.10 + 0.90 * smoothstep(0.25, 1.0, seen.z), clamp(uShadow, 0.0, 1.0));
            float note = sndChroma(mod(5.0 * who.x + 4.0 * who.y + who.z, 12.0));
            c = own * (0.06 + (0.55 + 0.3 * light) * key * key * key) * (0.45 + 0.55 * seen.x);
            // There is light in the strand: it shows where one looks straight in.
            c += own * own * ndv * ndv * (0.35 + 0.55 * light + 0.6 * ring);
            float edge = 1.0 - ndv;
            vec3 rim = smoothstep(vec3(0.46, 0.56, 0.66), vec3(0.95), vec3(edge));
            c += rim * mix(vec3(1.0), ink(hue + 0.16), 0.55) * (0.42 + 0.25 * treb);
            vec3 r = reflect(rd, n);
            float shine = pow(max(dot(r, lamp), 0.0), 22.0);
            c += mix(own, vec3(1.0), 0.5) * shine * 0.55;
            // Sparks run along the cords.
            float spark = 0.5 + 0.5 * cos(seen.y - 2.0 * gStep);
            spark *= spark; spark *= spark; spark *= spark; spark *= spark;
            c += ink(hue + 0.10) * (spark * (0.20 + 1.1 * hats) + 0.6 * ring + 0.45 * note * note * awake) * (0.25 + 0.75 * ndv);
            c *= sunk;
            c = mix(ink(gTone - 0.12) * 0.28, c, exp(-0.055 * max(t - 3.0, 0.0)));
        }
        c += halo * (0.10 + 0.22 * gKick * gPulse);
        col += leave * c;
    }
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.10), 0.0);
    col = col * col * 1.6 / (col + 0.45);
    fragColor = vec4(neonFinish(col, 1.45), 1.0);
}
