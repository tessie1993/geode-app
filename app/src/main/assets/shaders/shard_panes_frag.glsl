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
//#include lib_neon

// Shard Panes: a gallery of standing glass, each pane cut in one plain pattern of yes and no, and in the light that has come
// through all of them a figure that is on none.
//
// Fractal family: Walsh and Hadamard. Write a place as two binary numbers. The first pane is cut where both numbers have a one
// in the first digit, the second where both have one in the second, twice as fine, and so on. Light turned by an even count of
// cuts goes dark, by an odd count stays bright, and that is Hadamard's matrix: quarters in quarters in quarters, the same at
// every size. It is true only from one spot; from beside it the panes slide over each other and the figure becomes others. The
// colours are those of clear film between two polarisers: each pane adds its own part of a wave.
//
// Music: a pane is an octave. The bass pushes the coarse panes sideways, the mids the middling ones, the highs the finest, so
// the figure is remade by whoever plays; the kick is a light that goes from pane to pane into the depth; the snare slides one
// pane a half step, which turns the figure to its negative there; the hats run along the cut edges; a note lights its pane.
// The figure falls into place every fourth bar. Each bar of the build brings one more pane, half as coarse; on the drop the
// panes bend round and close to drums, one in another, and we stand inside the tower of them, looking up into its rose.
//
// Morph takes the cuts from squares to diamonds, Formula from both-have-a-one to one-or-the-other, Warp ripples the glass,
// Turbulence unsettles the panes, Spawn adds panes, Fractal and TEXTURE etch the finer digits into each, Front layer spaces the
// panes, Back layer is the light behind, Soft shadows the dark of the even counts, Escape colour the spread of the hues.
// The knobs: 0 PULSE how far the music slides the panes; 1 TEXTURE how fine the cuts and the etching are; 2 FLOW the speed; 3 TONE the hues; 4 BUILD how
// many panes; 5 SPACE how wide the gallery is seen.
//
// Cost: no march. Eleven panes are met exactly, each a plane or a drum. Own code.

#define PN_TAU 6.2831853
#define PN_INKS 12
#define PN_MOST 11

vec3 gInk[PN_INKS + 1];
float gTone, gWide, gEtch, gDiamond, gEither, gBend, gHats, gKick, gRing, gAwake;
vec3 gTime;
float gBars;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float chance(float n) { return fract(sin(n * 127.1 + 3.7) * 4375.5453); }

/** The running light behind and in the glass: a warp fed by a warp. */
vec2 field(vec2 p) {
    vec2 a = p + 0.70 * sin(p.yx * vec2(1.3, 1.1) + vec2(0.17, 0.13) * gTime.x + vec2(0.0, 1.7));
    vec2 b = a + (0.45 + 0.5 * gBend) * sin(a.yx * vec2(2.3, 2.7) - vec2(0.19, 0.23) * gTime.y + vec2(2.1, 0.4));
    return vec2(sin(b.x + 0.6 * b.y) + 0.7 * sin(1.7 * b.y - 0.8 * a.x), b.x - a.x);
}

/** One digit of the pattern at u: above 0 where the pane is cut. In units of u, so it is also how far the edge is. */
float digit(vec2 u, float fine) {
    vec2 q = u * fine;
    // One in the digit: the upper half of each period.
    vec2 a = 0.25 - abs(fract(q) - 0.5);
    float both = min(a.x, a.y);
    float one = max(min(a.x, -a.y), min(-a.x, a.y));
    float v = mix(both, one, gEither);
    v = mix(v, 0.62 * (a.x + a.y), gDiamond);
    return v / fine;
}

void main() {
    vec2 uv = growBirths2(view());
    gAwake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0), k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0);
    float pulse = 2.4 * k0 * (0.4 + 1.2 * k0);
    float kick = min(neonKick(), 1.0) * gAwake;
    gRing = 0.5 + 9.0 * (1.0 - sqrt(clamp(kick, 0.0, 1.0)));
    gKick = kick * min(pulse, 1.6) * smoothstep(0.0, 0.10, kick);
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * gAwake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * gAwake;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * gAwake;
    float high = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.3) * gAwake;
    gHats = min(neonSparkle(), 1.0);
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.4);
    gBars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB, drop = smoothstep(0.0, 0.9, SND_IN_DROP), sect = SND_SECTION_GLIDE;
    gTime = uSoundTimeSped * (0.4 + 1.2 * k2);
    float sway = gBars * (0.5 + k2);

    vec3 film[PN_INKS] = vec3[PN_INKS](
        vec3(0.98, 0.74, 0.10), vec3(1.00, 0.44, 0.08), vec3(0.96, 0.16, 0.20), vec3(0.88, 0.05, 0.50),
        vec3(0.58, 0.05, 0.78), vec3(0.26, 0.10, 0.88), vec3(0.04, 0.26, 0.92), vec3(0.00, 0.52, 0.90),
        vec3(0.00, 0.74, 0.76), vec3(0.04, 0.80, 0.48), vec3(0.34, 0.84, 0.18), vec3(0.76, 0.86, 0.08));
    for (int i = 0; i < PN_INKS; i++) gInk[i] = neonPal(film[i], float(i) / float(PN_INKS));
    gInk[PN_INKS] = gInk[0];
    gTone = 0.42 + 0.66 * (k3 - 0.5) + 0.035 * gBars + 0.05 * sect + 0.06 * SND_CHORD_HUE + 0.32 * drop;
    gWide = 0.075 + 0.05 * uEscapeColor;
    gBend = neonFlow() + 0.25 * mids;
    gEtch = (0.2 + 2.6 * k1 + uFractal) * clamp(uSteps / 96.0, 0.3, 1.3);   // the Detail setting takes the finest away
    gDiamond = clamp(0.5 + 0.62 * sin(0.42 * gBars + 1.2) + neonForm(), 0.0, 1.0);
    gEither = clamp(uFormula + 0.18 * drop, 0.0, 1.0);

    float many = clamp(5.0 + 7.0 * (k4 - 0.5) + 1.0 * climb + 5.0 * drop + 2.0 * uSpawn, 2.0, float(PN_MOST));

    // Where we stand: beside the one right spot, and on it every fourth bar.
    float astray = (0.5 - 0.5 * cos(PN_TAU * 0.25 * gBars)) * (1.0 - 0.85 * drop);
    vec3 ro = vec3(0.95 * astray * sin(0.55 * sway + 0.4), 0.05 + 0.16 * sin(0.4 * sway) + 0.35 * astray * sin(0.31 * gBars), 0.45 * astray * cos(0.47 * gBars));
    float yaw = -0.30 * astray * sin(0.55 * sway + 0.4) + 0.12 * sin(0.33 * gBars) * (1.0 - drop) + 0.30 * drop * sin(0.21 * sway);
    float pitch = 0.10 + 0.07 * sin(0.37 * gBars) + drop * (1.02 + 0.20 * sin(0.5 * gBars + 2.0));
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * exp2(1.7 * neonKnob(5)) * mix(0.78, 0.62, drop) * mix(0.8, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.10 * uCamDolly);
    vec3 rd = normalize(uCamBasis * vec3(uv, focal));
    float roll = 0.12 * sin(0.43 * gBars) + 0.35 * drop * sin(0.36 * gBars);
    rd.xy = mat2(cos(roll), -sin(roll), sin(roll), cos(roll)) * rd.xy;
    rd.yz = mat2(cos(pitch), -sin(pitch), sin(pitch), cos(pitch)) * rd.yz;
    rd.xz = mat2(cos(yaw), sin(yaw), -sin(yaw), cos(yaw)) * rd.xz;
    float px = 2.0 / (uResolution.y * focal);

    float ground = -0.95;
    float tGround = rd.y < -1.0e-4 ? (ground - ro.y) / rd.y : 1.0e4;

    vec3 col = vec3(0.0);
    float thr = 1.0, phase = 0.0, wobble = 0.0;
    vec2 bent = vec2(0.0);                                 // how far the light has been thrown aside by the glass
    bool below = false;
    vec3 shed = vec3(0.0);                                  // the pane before: how fine, how far pushed, whether it is there
    vec3 shedInk = vec3(0.0);
    float w = max(drop, 1.0e-3);                           // 0 the panes are flat, 1 they are drums about us
    for (int i = 0; i <= PN_MOST; i++) {
        float n = float(i);
        bool last = i == PN_MOST;
        float on = last ? 1.0 : smoothstep(0.0, 1.0, many - n);
        if (on <= 0.0) continue;
        vec3 h = vec3(chance(n + 1.0), chance(n + 9.0), chance(n + 4.0));
        // How far off this pane stands from the right spot, how it is turned, how large it is.
        float far = mix(1.6 + 0.95 * n, 1.25 + 0.34 * mod(n * 2.0, 5.0), drop) * (1.0 + 0.35 * uFrontLayer) * mix(1.40, 0.60, k4);
        float side_ = 1.0 - mod(n, 2.0) * 2.0;
        vec2 at = vec2((0.20 + 0.50 * h.x) * far * side_ * (1.0 - drop) * (n < 1.0 ? 0.95 : 0.80), far);
        float turned = (-side_ * (0.45 + 0.55 * h.y) + 0.12 * sin(0.3 * sway + n)) * (1.0 - drop);
        float half_ = mix((0.32 + 0.30 * h.z) * far, 90.0, drop * drop);
        float foot = mix(ground - 0.02, -1.9 + 0.62 * n, drop), top = mix(ground + (1.25 + 1.0 * h.y) * (0.62 * far + 0.5), foot + 0.80 + 0.5 * h.z, drop);
        top += (on - 1.0) * (top - foot) * 1.02;           // a new pane comes up out of the floor
        float bow = w / far;
        // A flat pane is a drum of no curvature: one formula does for both.
        mat2 m = mat2(cos(turned), sin(turned), -sin(turned), cos(turned));
        vec2 o = m * (ro.xz - at), d2 = m * rd.xz;
        float A = bow * dot(d2, d2), B = bow * dot(o, d2) + d2.y, C = bow * dot(o, o) + 2.0 * o.y;
        float root = B + sqrt(max(B * B - A * C, 0.0));
        float t = C < 0.0 && root > 1.0e-3 ? -C / root : 1.0e4;
        if (!below && (t > tGround || last)) {
            if (tGround < 40.0) {
                // The floor: dark polished stone, and on it the light that fell through the panes.
                vec3 p = ro + rd * tGround;
                vec2 s = p.xz * 0.5;
                float sum = 0.0;
                for (int j = 0; j < 4; j++) sum += digit(s + vec2(0.13 * sin(0.4 * gBars + float(j)), 0.0), 0.5 * exp2(float(j))) > 0.0 ? 0.5 : 0.0;
                float bright = 0.5 - 0.5 * cos(PN_TAU * sum);
                vec2 f = field(p.xz * 0.6);
                float away = exp(-0.20 * tGround), r = length(p.xz) - gRing;
                col += thr * (ink(gTone + 0.10 + 0.10 * f.x) * (0.03 + 0.16 * bright) + ink(gTone + 0.5) * exp(-3.0 * r * r) * gKick * 0.4) * away;
                thr *= mix(0.45 + 0.40 * pow(1.0 - min(abs(rd.y), 1.0), 3.0), 0.95, drop);
                wobble = 0.025 * f.x;
            }
            below = true;
        }
        if (last) break;
        if (t > 40.0) continue;
        vec3 p = ro + rd * t;
        p.y = abs(p.y - ground) + ground + wobble;
        vec2 l = o + d2 * t;                               // in the pane: along it
        float along = mix(l.x, 0.0, drop);
        float rim = min(half_ - abs(along), min(top - p.y, p.y - foot));
        float slant = clamp(abs(dot(normalize(vec2(l.x * bow, 1.0 + bow * l.y)), d2)), 0.10, 1.0);
        float w1 = px * t / slant;                         // a pixel, on the pane
        if (rim < -2.0 * w1) continue;
        // The two numbers of the place, which are those of the way it is seen from the right spot.
        float out_ = mix(max(p.z, 0.3), length(p.xz), drop);
        vec2 u = vec2(mix(p.x / max(p.z, 0.3), atan(p.x, p.z), drop), (p.y - drop * foot) / out_) * 1.2732395;
        float band = i < 3 ? bass : (i < 6 ? mids : high);
        int which = i % 7;
        float gen = which == 0 ? 1.0 : (which == 1 ? 0.0 : (which == 2 ? 2.0 : (which == 3 ? 1.0 : (which == 4 ? 3.0 : (which == 5 ? 2.0 : 0.0)))));
        float fine = 0.5 * exp2(gen + 2.6 * (k1 - 0.5)), one = 1.0 / fine;
        float slide = one * ((0.04 + 0.64 * k0 * k0) * sin(0.37 * sway * (1.0 + 0.13 * n) + 2.1 * n) * astray + 0.20 * pulse * mix(1.0, 1.8, max(2.0 * k0 - 1.0, 0.0)) * (band - 0.45) * side_);
        slide += one * 0.5 * smoothstep(0.0, 1.0, 0.7 * snare * min(pulse, 1.5)) * (mod(n, 3.0) < 0.5 ? 1.0 : 0.0);
        slide += 0.10 * neonChaos() * sin(1.3 * gTime.y + 1.7 * n);
        slide += drop * 0.12 * gTime.y * side_ * (0.6 + 0.12 * n);     // the drums turn, each against the next
        vec2 v = u + vec2(slide, 0.35 * slide * (1.0 - drop));
        float toU = 1.2732395 / out_;                      // from lengths on the pane to lengths in the numbers
        float d = digit(v, fine) / toU;
        // The back of the glass, seen past the front: where the two differ we look on the cut side of the pane.
        vec2 deep = vec2(d2.x, rd.y) / max(d2.y, 0.15) * (0.05 + 0.012 * far);
        float d_ = digit(v + deep * toU, fine) / toU;
        float inside = smoothstep(-w1, w1, rim);
        float cut_ = smoothstep(-w1, w1, d), wall = abs(cut_ - smoothstep(-w1, w1, d_));
        vec2 f = field(v * 1.6 + 1.9 * n);
        // The part of a wave this pane adds: a half, all but a little, so that two of them all but undo each other.
        phase += inside * (cut_ * (0.5 + 0.05 * sin(1.7 * n)) + 0.05 * f.x * (0.3 + cut_));
        bent += inside * (cut_ * vec2(h.x - 0.5, h.z - 0.5) * 0.13 + 0.02 * f);
        float hue = gTone + 0.5 + gWide * n;
        vec3 own = ink(hue + 0.06 * f.x);
        float ring = exp(-1.6 * (far - gRing) * (far - gRing)) * gKick;
        float note = sndChroma(mod(n * 5.0, 12.0));
        note *= note * gAwake;
        float edge = min(abs(d), abs(rim));
        float line = 1.0 - smoothstep(0.5 * w1, 1.8 * w1 + 0.002, edge);
        vec3 c = mix(own, vec3(1.0), 0.18) * line * (0.60 + 0.6 * gHats + 1.5 * ring + 0.9 * note);
        c += ink(hue + 0.10) * wall * (0.34 + 0.5 * smoothstep(0.0, 0.10, edge) + 1.2 * ring + 0.5 * note);
        c += own * exp(-edge * 14.0) * (0.10 + 0.7 * ring + 0.4 * note);
        c += own * cut_ * (0.05 + 0.05 * f.x + 0.30 * ring + 0.22 * note);
        // Light that fell through the pane before lies on this one, in that one's colour, soft and slantwise.
        float thrown = smoothstep(-0.02, 0.06, digit(u + vec2(shed.y + 0.17, 0.35 * shed.y * (1.0 - drop) - 0.12), max(shed.x, 0.1)));
        c += shedInk * thrown * shed.z * (1.0 - 0.75 * cut_) * mix(0.17, 0.05, drop) * (1.0 + 0.7 * bass);
        c += own * (1.0 - cut_) * (0.02 + 0.04 * f.x * f.x);
        shed = vec3(fine, slide, inside);
        shedInk = own;
        // In the openings the next generation hangs, a window in each window, in the hue next to it.
        float small = digit(v, fine * 2.0) / toU, small2 = digit(v + 0.02, fine * 4.0) / toU;
        float hang = drop * cut_ * inside;
        c += hang * (ink(hue + 0.30) * smoothstep(-w1, w1, small) * (0.13 + 0.07 * f.x + 0.3 * ring) + ink(hue + 0.36) * (1.0 - smoothstep(0.5 * w1, 1.8 * w1 + 0.002, abs(small))) * 0.42 * clamp(0.10 / (fine * w1) - 0.6, 0.0, 1.0));
        c += hang * (ink(hue + 0.55) * smoothstep(-w1, w1, small2) * 0.16 + ink(hue + 0.62) * (1.0 - smoothstep(0.4 * w1, 1.6 * w1, abs(small2))) * 0.34) * smoothstep(-w1, w1, small) * clamp(0.04 / (fine * w1) - 0.6, 0.0, 1.0);
        // The finer digits, etched into what is left standing.
        for (int j = 1; j < 4; j++) {
            float here = clamp(gEtch - float(j) + 1.0, 0.0, 1.0);
            if (here <= 0.0) break;
            float finer = fine * exp2(float(j));
            float e = abs(digit(v, finer)) / toU;
            float seen = clamp(0.030 / (finer * w1) - 0.4, 0.0, 1.0);
            c += own * (1.0 - smoothstep(0.3 * w1, 1.3 * w1, e)) * here * seen * (0.22 + 0.45 * gHats) / float(j) * cut_;
        }
        // Its sheen, where it mirrors the light of the room.
        float gleam = smoothstep(0.35, 1.0, sin(1.3 * l.x + 0.9 * p.y + 0.8 * f.y + 1.7 * n + 1.1 * ro.x));
        c += mix(own, vec3(1.0), 0.35) * gleam * (0.07 + 0.35 * pow(1.0 - slant, 3.0));
        float near = smoothstep(0.25, 0.9, t);
        col += thr * c * inside * exp(-0.07 * t) * near;
        thr *= 1.0 - inside * near * (0.04 + 0.45 * line + 0.45 * wall);
    }

    // The light itself, after all the panes: a rose of the same digits wound about its middle, far down the gallery or at the top
    // of the tower, in a sky of slow marbled light. Its hue turns by how much the panes added; an even count leaves it dim.
    vec3 axis = normalize(mix(vec3(0.14 * sin(0.3 * gBars) - 0.10, 0.34, 1.0), vec3(0.0, 1.0, 0.12), drop));
    if (rd.y < 0.0) rd.y = -rd.y;
    vec3 ax = normalize(cross(vec3(0.0, axis.z, -axis.y), axis)), ay = cross(axis, ax);
    float ahead = max(dot(rd, axis), 0.05);
    vec2 q = vec2(dot(rd, ax), dot(rd, ay)) / ahead + bent;
    float r = length(q) + 1.0e-4;
    // The rose winds as it goes in, so that no side of it mirrors another.
    vec2 u = vec2(atan(q.x, q.y) * 1.2732395 + 0.55 * log(r) + 0.05 * gTime.y, 1.25 * log(r) - 0.10 * gBars);
    float sum = 0.0, edge = 1.0e3;
    for (int j = 0; j < 4; j++) {
        float d = digit(u, 0.5 * exp2(float(j)));
        // Toward the middle the digits are finer than the eye, and go out one after another.
        float seen = clamp(r * exp2(-float(j)) / (px * 8.0) - 0.4, 0.0, 1.0) * clamp(1.6 + 3.0 * k1 - float(j) + 0.6 * drop, 0.0, 1.0);
        sum += d > 0.0 ? (0.5 + 0.03 * float(j)) * seen : 0.0;
        edge = min(edge, abs(d) + 1.0 - seen);
    }
    vec2 f = field(q * 1.5 / (1.0 + 0.45 * r));
    float rose = smoothstep(1.9, 0.6, r);
    float bands = 0.5 + 0.5 * sin(6.0 * f.x + 2.0 * f.y);
    float wide = px / r * 1.6;
    float odd = 0.5 - 0.5 * cos(PN_TAU * phase);
    float lit = 0.5 - 0.5 * cos(PN_TAU * sum);
    float turned = gTone + 0.30 * phase;
    vec3 light = ink(turned + 0.10 * f.x) * (0.18 + 0.75 * bands * bands) + ink(turned + 0.18) * smoothstep(0.93, 1.0, bands) * 0.5;
    light = mix(light, ink(turned + 0.45 + 0.35 * sum) * (0.12 + 0.95 * lit * (0.6 + 0.4 * bands)) + ink(turned + 0.95) * (1.0 - smoothstep(0.4 * wide, 1.4 * wide, edge)) * 0.32, rose);
    light += ink(gTone + 0.55) * (exp(-5.0 * r) + 0.6 * exp(-30.0 * r)) * (0.7 + 0.5 * bass);
    light += ink(gTone + 0.10) * drop * (0.55 + 0.5 * bass) * exp(-2.4 * r) * (0.35 + 0.65 * lit);
    float x = r - 0.22 * gRing;
    light += ink(turned + 0.6) * exp(-26.0 * x * x) * gKick * 0.6;
    light *= mix(0.62 - 0.40 * clamp(uShadow, 0.0, 1.0), 1.0, odd) * (0.60 + 0.70 * exp(-0.7 * r * r));
    col += thr * light * (1.05 + 0.8 * uBackLayer);
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.18), 0.0);
    col = col * col * 1.8 / (col + 0.40);
    col = col / (1.0 + 0.30 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(neonFinish(col, 1.5), 1.0);
}
