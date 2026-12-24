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
//#include lib_shade

// Shard Needles: blades of light that turn right round in almost no space at all, before fans split to slivers.
//
// Fractal family: Kakeya's needle and Besicovitch's sets. A needle turns half round inside a three-cornered curve if its middle
// goes twice round a small circle the other way; let the middle ride on wheels upon wheels and the curve has five corners, or
// seven, or corners upon its corners. All the places of the one needle are here at once. Behind it Perron's tree: a fan cut in two
// and its halves slid over each other, each half cut and slid again, seven times, till fans of fans take up next to no room.
//
// Music: bass - the wheels swell, so the corners reach out; kick - a light runs outward along the blades and on through the
// fans; snare - the halves of the fans slip over each other; mids - the blades tilt out of their plane; treble and hats -
// edges glint; notes - each blade has one and burns with it; pitch - the height of the lamp; bar - a gleam goes from blade to
// blade; build - more corners every bar: three, five, seven, corners upon corners; drop - the star comes apart into gates, a
// tunnel of turning stars that we fly down; section - the hues.
//
// Knobs: 0 PULSE how far the beat bends and lights it; 1 TEXTURE a few broad blades .. many fine; 2 FLOW how fast it turns and
// flies; 3 TONE the hues, dark steel .. deep glass; 4 BUILD a plain turning star .. long hooked corners; 5 SPACE close and flat
// .. far and deep. Morph mixes the wheels, Warp bends the fans, Formula lifts the blades, Turbulence stirs the light, Spawn and
// Fractal cut the fans finer, Detail more needles, Front layer the breadth of the blades, Back layer the fans, Soft shadows the dark between.
// Written from scratch.

#define SN_TAU 6.2831853
#define SN_PI 3.14159265
#define SN_NEEDLES 108
#define SN_GATES 6
#define SN_LAYERS 5
#define SN_INKS 12

vec3 gInk[SN_INKS];
float gFlow, gStir;
float gSlip;        // how far the halves of a fan are slid over each other
float gCuts;        // how many times it is cut
float gLeaf;        // how far inside the outline of its fan the last perron() was: a fan ends well within its cell
float gSpread;      // half the angle of a whole fan

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 cmul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

vec3 flow(vec3 d) {
    vec3 w = d * 1.6;
    for (int i = 0; i < 3; i++) w += gStir * sin(w.yzx * (1.3 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + gFlow * (i == 1 ? -1.0 : 1.0));
    float v = 0.33 * (w.x + w.y - 0.8 * w.z);
    float m = 0.5 + 0.5 * sin(2.7 * w.y + 1.9 * w.x);
    return vec3(v, m * m, w.z);
}

/** Perron's tree, fans side by side, one up and the next down: x how near the edge of a sliver, y which sliver, z how near a tip,
 *  w how near the edge of a whole fan. px is a pixel here. */
vec4 perron(vec2 p, float px) {
    float row = floor(p.y);
    float x = p.x + 0.37 * row;
    float n = floor(x);
    p = vec2(x - n - 0.5, p.y - row);
    if (mod(n + row, 2.0) > 0.5) p.y = 1.0 - p.y;
    float id = fract(0.618 * (n + 5.0 * row));
    gLeaf = 0.46 * pow(max(sin(SN_PI * clamp(p.y * 1.04 - 0.02, 0.0, 1.0)), 0.0), 0.75) * (0.80 + 0.20 * p.y) - abs(p.x);
    p.y = 1.0 - p.y;
    float a = gSpread;
    float near_ = 1.0e3, whole = 1.0e3;
    float slip = gSlip * (0.7 + 0.5 * sin(4.0 * id * SN_TAU));
    for (int k = 0; k < 7; k++) {
        float on = clamp(gCuts - float(k), 0.0, 1.0);
        if (on <= 0.0) break;
        // Cut down the middle; the halves turn about the tip and slide over each other.
        id += (p.x < 0.0 ? 1.0 : 2.0) * 0.21 / float(k + 1);
        float e = abs(p.x);
        near_ = min(near_, e / max(on, 0.02));
        a *= 0.5;
        p.x = e;
        p = turn(-a) * p;
        p.x += slip * (0.35 + p.y);
        slip *= 0.52;
        if (k == 0) whole = abs(p.x);
    }
    return vec4(near_, id, p.y, whole);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bars = SND_BAR_COUNT + smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    vec3 clock = uSoundTimeSped;
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float glide = SND_SECTION_GLIDE;

    float tone = 0.40 + 0.010 * clock.y + 0.27 * glide + 0.7 * (k3 - 0.5) + 0.07 * climb + 0.12 * drop;
    for (int i = 0; i < SN_INKS; i++) {
        float x = float(i) / float(SN_INKS);
        float t = tone + 0.15 * sin(SN_TAU * x) + 0.55 * smoothstep(0.32, 0.45, x) * smoothstep(0.75, 0.62, x);
        vec3 c = 0.5 + 0.5 * cos(SN_TAU * (vec3(0.0, 0.34, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.7), t);
    }
    gFlow = 0.35 * clock.y + 0.12 * clock.x;
    gStir = 0.30 + 0.55 * k2 + 0.12 * mids + 0.3 * neonChaos();
    gCuts = clamp(4.6 + 0.4 * climb + 3.0 * (k1 - 0.5) + uFractal + uSpawn, 2.0, 7.0);
    gSlip = (0.16 + 0.10 * sin(0.7 * bars) + 0.09 * snare * pulse) * (0.6 + 0.8 * k4);
    gSpread = 0.86 + 0.16 * sin(0.5 * bars + 1.0) + 0.3 * neonFlow();

    // The eye: aslant before the star; on the drop, on the axis of the tunnel.
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float dist = mix(3.0, 7.4, k5) * mix(1.35, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.24 * sin(0.8 * bars + 0.5)) * (1.0 - 0.25 * uCamDolly);
    float yaw = 0.62 * sin(0.9 * bars + 0.6), tilt = 0.25 + 0.36 * sin(1.3 * bars + 2.0);
    vec3 fw = vec3(sin(yaw) * cos(tilt), -sin(tilt), cos(yaw) * cos(tilt));
    vec3 ro = -fw * dist + vec3(0.35 * sin(0.7 * bars), 0.30 * sin(1.1 * bars + 2.0), 0.0);
    vec3 roT = vec3(0.34 * sin(0.8 * bars), 0.34 * cos(1.1 * bars), 0.0);
    vec3 fwT = normalize(vec3(0.34 * sin(0.9 * bars + 1.0), 0.30 * sin(1.2 * bars), 1.0));
    ro = mix(ro, roT, drop);
    fw = normalize(mix(fw, fwT, drop));
    float roll = 0.35 * sin(0.45 * bars) + 0.4 * drop * sin(0.8 * bars);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(1.0, 0.66, drop);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float gPx = 2.0 / (uResolution.y * focal);

    // The wheels that carry the middle of the needle: 3 corners, 5, 7, and corners on the corners.
    float reach = mix(0.45, 1.45, k4) * (1.0 + 0.28 * (bass - 0.5) * pulse);
    float wheel = 0.9 * bars + 0.5 * neonForm() * SN_TAU;
    float five = smoothstep(0.4, 1.4, climb), seven = smoothstep(1.6, 2.6, climb);
    vec4 a = vec4(1.0 - 0.92 * five, 0.16 * sin(0.5 * wheel) + 0.62 * five * (1.0 - seven),
                  0.07 * sin(0.37 * wheel + 1.0) + 0.44 * seven, 0.03 + 0.03 * sin(0.6 * wheel) + 0.12 * smoothstep(2.8, 3.8, climb));
    a *= reach * 1.05;
    float long_ = 2.1 + 0.12 * climb;
    float count = clamp((mix(44.0, 108.0, k1) + 6.0 * climb) * clamp(uSteps / 90.0, 0.4, 1.2), 24.0, float(SN_NEEDLES));
    float broad = mix(0.080, 0.032, k1) * mix(1.0, 1.25, drop) * (1.0 + 0.5 * uFrontLayer);
    float spin = 0.22 * clock.y + 1.6 * (k2 - 0.5) * sin(0.6 * bars);
    float open_ = SN_PI;
    float lift = (0.20 + 0.25 * mids + 0.5 * clamp(uFormula, 0.0, 1.0)) * mix(0.5, 1.5, k5);
    float gap = 2.3;
    float travel = 1.25 * clock.x + 0.45 * bars;
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 lamp = normalize(vec3(0.8 * sin(0.4 * bars), high, -0.7));
    float ring_ = 4.6 * (1.0 - sqrt(kick));
    float struck = smoothstep(0.0, 0.35, kick) * pulse;

    vec4 hit[SN_LAYERS];
    vec4 also[SN_LAYERS];
    for (int i = 0; i < SN_LAYERS; i++) { hit[i] = vec4(1.0e3, 0.0, 0.0, 0.0); also[i] = vec4(0.0); }
    vec3 haze = vec3(0.0);
    for (int i = 0; i < SN_NEEDLES; i++) {
        float fi = float(i);
        float here = clamp(count - fi, 0.0, 1.0);
        if (here <= 0.0) break;
        // Laid out in the order of the golden angle, so that more of them come in evenly between the others.
        float turn_ = fract(fi * 0.61803399);
        float ph = open_ * turn_ + spin;
        vec2 e1 = vec2(cos(ph), sin(ph));
        vec2 e2 = cmul(e1, e1), e4 = cmul(e2, e2), e6 = cmul(e4, e2), e8 = cmul(e4, e4), e16 = cmul(e8, e8);
        vec2 mid = a.x * vec2(e2.x, -e2.y) + a.y * vec2(e4.x, -e4.y) + a.z * vec2(e6.x, -e6.y) + a.w * vec2(e16.x, -e16.y);
        vec3 C = vec3(mid, lift * (0.7 * e4.x + 0.3 * e8.y));
        vec3 A = normalize(vec3(e1, 0.55 * lift * e6.y));
        float far_ = 1.0;
        float half_ = long_;
        if (drop > 0.0) {
            // A gate: blades laid round an open middle, each gate turning against the next.
            float g = mod(fi, float(SN_GATES));
            float j = floor(fi / float(SN_GATES));
            float place = mod(g - travel / gap, float(SN_GATES));
            float w = SN_TAU * j / floor(count / float(SN_GATES)) + (mod(g, 2.0) < 0.5 ? 1.0 : -1.0) * (0.6 * spin + 0.18 * snare * pulse) + 0.5 * g;
            vec2 q = vec2(cos(w), sin(w));
            float hole = 1.05 + 0.32 * cos(3.0 * w + 0.7 * bars + g);
            vec3 Cg = vec3(vec2(-q.y, q.x) * hole + 0.5 * q, (place - 0.6) * gap);
            vec3 Ag = normalize(vec3(q, 0.30 * sin(2.0 * w + bars)));
            C = mix(C, Cg, drop);
            A = normalize(mix(A, dot(A, Ag) < 0.0 ? -Ag : Ag, drop));
            far_ = mix(1.0, smoothstep(0.0, 0.5, place) * smoothstep(float(SN_GATES), float(SN_GATES) - 1.2, place), drop);
            half_ = mix(long_, 2.5, drop);
        }
        vec3 r = ro - C;
        float b = dot(rd, A);
        float s = clamp((dot(A, r) - b * dot(rd, r)) / max(1.0 - b * b, 2.0e-3), -half_, half_);
        float t = dot(rd, A * s - r);
        if (t < 0.05) continue;
        vec3 off = r + rd * t - A * s;
        float d = length(off);
        float x = abs(s) / half_;
        float wide = broad * (1.0 - x * x * x) * (0.75 + 0.5 * fract(fi * 0.37)) + 1.0e-4;
        float px = gPx * t;
        float gleam = fract(turn_ - 0.5 * bars);
        gleam = exp(-7.0 * gleam) + exp(-30.0 * (1.0 - gleam));
        float out_ = length(C.xy + A.xy * s);
        float hot = exp(-3.5 * (out_ - ring_) * (out_ - ring_)) * struck;
        float fade = far_ * here * smoothstep(0.6, 1.5, t);
        haze += ink(0.30 * turn_ + 0.04 * s) * fade * (0.05 + 0.35 * gleam + 0.6 * hot) * 0.010 / (0.02 + d * d * (3.0 + 0.3 * t)) * (1.0 - x * x) * 0.55;
        float cover = smoothstep(wide + 0.8 * px, wide - 0.8 * px, d) * min(wide / (0.5 * px), 1.0) * fade;
        if (cover < 0.01) continue;
        float side = clamp(dot(cross(rd, A), off) / wide, -1.0, 1.0);
        vec4 h = vec4(t, side, s / half_, turn_);
        vec4 m = vec4(cover, gleam + 1.4 * hot, wide / px, out_);
        for (int k = 0; k < SN_LAYERS; k++) {
            if (h.x < hit[k].x) { vec4 u = hit[k]; hit[k] = h; h = u; u = also[k]; also[k] = m; m = u; }
        }
    }

    // Behind them all the fans, ring in ring round the place we look at; on the drop they are the wall of the tunnel.
    vec3 f = flow(rd);
    vec3 axis = normalize(mix(fw, vec3(0.0, 0.0, 1.0), drop));
    vec3 ax = normalize(cross(vec3(0.0, 1.0, 0.0), axis)), ay = cross(axis, ax);
    vec2 v = vec2(dot(rd, ax), dot(rd, ay));
    float rr = max(length(v) / max(dot(rd, axis), 0.05), 0.02);
    float petals = 14.0;
    float deep = mix(1.7 * log(rr) - 0.16 * clock.y, -1.1 / rr - 0.45 * travel, drop) * (1.0 + 0.4 * uBackLayer);
    vec2 q = vec2(atan(v.y, v.x) / SN_TAU * petals + 0.06 * clock.y, deep);
    q += (0.05 + 0.06 * (1.0 - drop)) * sin(f.x * 6.0 + q.yx * vec2(2.0, SN_TAU * 0.5));
    float px = gPx * mix(2.2 / rr, 1.1 / (rr * rr) + 1.6 / rr, drop);
    vec4 g = perron(q, px);
    float see = smoothstep(0.40, 0.06, px * 6.0);
    float edge = smoothstep(1.6 * px + 0.004, 0.4 * px, g.x) * see;
    float spine = smoothstep(1.6 * px + 0.012, 0.4 * px, g.w) * see;
    float tip = smoothstep(1.1, 0.1, g.z) * smoothstep(-0.02, 0.10, g.z);
    float beat = exp(-1.8 * pow(2.6 * rr + 0.6 - 1.1 * ring_, 2.0)) * struck;
    float contour = abs(fract(4.0 * f.x + 0.3 * f.z) - 0.5) * 2.0;
    // The ground is one field; the fans lie on it, each whole.
    float leaf = smoothstep(0.0, 0.05, gLeaf) * see;
    vec3 back = ink(0.16 * f.x) * (0.06 + 0.34 * f.y);
    vec3 fan = ink(0.16 * f.x + 0.10 + 0.05 * sin(9.0 * g.y)) * (0.05 + 0.24 * f.y) * (0.45 + 0.75 * fract(g.y * 3.7)) * (0.45 + 0.8 * exp(-9.0 * g.x));
    fan += ink(0.16 * f.x + 0.42 + 0.05 * sin(7.0 * g.y)) * edge * (0.10 + 0.34 * tip) * (0.7 + 0.5 * treb + 1.5 * beat);
    fan += ink(0.16 * f.x + 0.60) * spine * (0.28 + 0.6 * beat);
    back = back * (1.0 - 0.45 * leaf) + fan * leaf;
    back += ink(0.16 * f.x + 0.50) * smoothstep(2.2 * px + 0.012, 0.5 * px, abs(gLeaf - 0.012)) * see * (0.05 + 0.4 * beat);
    back += ink(0.16 * f.x + 0.30) * smoothstep(0.92, 0.99, contour) * (0.05 + 0.16 * f.y);
    back *= 1.0 - 0.5 * clamp(uShadow, 0.0, 1.0) * (1.0 - f.y);
    back = mix(back * mix(0.45, 1.0, smoothstep(0.05, 0.7, rr)), back * smoothstep(0.02, 0.35, rr) + ink(0.50) * 0.75 * exp(-5.0 * rr), drop);

    vec3 col = back + haze;
    for (int k = SN_LAYERS - 1; k >= 0; k--) {
        if (hit[k].x > 900.0) continue;
        float side = hit[k].y, s = hit[k].z, who = hit[k].w;
        float hue = 0.30 * who + 0.10 * abs(s) + shadeEscape(0.4 * abs(s));
        float note = sndChroma(floor(who * 12.0));
        note *= note * live;
        // A blade: two slopes that meet in a ridge, and a keen edge on either side.
        float slope = side > 0.0 ? 1.0 : 0.0;
        float shine = pow(0.5 + 0.5 * sin(SN_TAU * (1.5 * who + 0.8 * s + 0.35 * slope) + 3.0 * dot(lamp, rd) + 0.8 * bars), 3.0);
        vec3 c = ink(hue + 0.10 * slope) * (0.05 + 0.12 * k3 + (0.55 - 0.25 * k3) * shine) + ink(hue + 0.06) * (0.35 * note + 0.7 * also[k].y);
        float w = max(also[k].z, 1.0);
        float keen = smoothstep(1.0 - 2.4 / w, 1.0 - 0.8 / w, abs(side)) + 0.7 * smoothstep(1.8 / w, 0.6 / w, abs(side));
        c += ink(hue + 0.47) * keen * (0.45 + 0.4 * hat + 0.8 * also[k].y) * smoothstep(1.0, 5.0, w);
        c += ink(0.50) * smoothstep(0.80, 1.0, abs(s)) * 0.5;
        c = mix(back * 0.6, c, exp(-mix(0.006, 0.010, drop) * hit[k].x * hit[k].x));
        col = mix(col, c + 0.25 * haze, also[k].x * 0.90);
    }
    col *= neonGlow();
    fragColor = vec4(neonFinish(col / (1.0 + 0.3 * max(col.r, max(col.g, col.b))), 1.35), 1.0);
}
