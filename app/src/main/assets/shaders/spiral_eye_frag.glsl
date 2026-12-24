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

// Spiral Eye: loxodromes, the lines that keep one bearing on a sphere: a double spiral with two poles, band within band.
//
// Fractal family: iterated conformal maps. The logarithm of (z - p) / (z - q) unrolls the sphere between two poles into
// a flat strip; slanted bands on that strip come back as spirals that leave one pole and sink into the other. Every
// band carries a ladder of panes, great and small by turns, bent only as the map bends them; each holds a whirl about a pole of its own, and the same map
// is laid into it again,
// wound the other way, and again into the panes of that.
//
// We float inside up to five such spheres, one round the other, wound by turns left and right and cut open between
// their bands, so each is seen through the last. A slow Moebius turn carries the poles through the picture: one a hot
// star, the other a cold dark well, never the same size.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       widens the bands and lights the hot poles
//   mids       brighten the spectrum's light
//   treble     fire in the rails
//   kick       a ring of light runs out over all the shells
//   snare      the shells jolt against each other
//   spectrum   lights the picture from the middle outward, lows to highs
//   hats       glint on rails and wires
//   beat time  panes stream along the bands from pole to pole; each bar a push
//   build      the bands wind tighter bar by bar and thin so that the depth opens; shells and poles draw together
//   drop       new pairs of poles spring out of nothing and run apart: spirals between spirals, bands torn from one to
//              the next with stars where they part
//   section    the poles swing round, other colours
//
// ---- the six knobs ----------------------------------------------------------
//
//   0 PULSE    Push          steady bands .. bands that swell with the bass, poles that swing, hard rings of light
//   1 TEXTURE  Bands         two broad bands .. seven narrow ones side by side
//   2 FLOW     Bearing       wound far to the left .. wound far to the right
//   3 TONE     Colour        turns all the hues
//   4 BUILD    Lacquer       thin rails with open depth between .. closed enamelled spheres
//   5 SPACE    Poles         the poles close together .. far apart
//
// Complexity (Morph) moves the poles within the panes, Warp and Turbulence bend the shells, Fractal adds a depth, Spawn
// adds light, Front layer widens the bands, Back layer sets the shells farther apart.
//
// Written from scratch from the textbook maps; no code was taken from any published shader.

#define SE_TAU 6.2831853
#define SE_SHELLS 5
#define SE_DEEP 3
#define SE_PAIRS 4
#define SE_STEP 0.88      // from one great pane to the next, along a band whose width with its gap is 1

vec3 gInk[12];
float gTime;
vec4 gPole[SE_PAIRS];   // pairs of poles: every line runs from .xy to .zw
float gArms;            // how many bands wind side by side
float gWind;            // how far a band runs on while it goes round once: its bearing
float gFlow;
float gHalf;            // half a band's width, 0.5 closes all gaps
vec2 gLamp;
float gHot;             // light in the rails
float gFine;            // how many depths of band within band
vec4 gIn;               // the two poles inside every pane
vec3 gGlow;
float gShade;           // the shadow a band throws past its edge on what lies behind

vec3 seInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

vec2 cMul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 cInv(vec2 a) { return vec2(a.x, -a.y) / max(dot(a, a), 1e-9); }

/** A lacquered, domed surface that leans by `lean` out of the shell. */
vec3 seLit(vec3 ink, vec3 film, vec2 lean, float shine) {
    vec3 n = vec3(lean, sqrt(max(1.0 - dot(lean, lean), 0.02)));
    float key = max(dot(n, normalize(vec3(gLamp, 0.75))), 0.0);
    float side = 1.0 - n.z;
    return ink * (0.06 + 0.62 * key) + film * (0.55 * side + 0.05) + vec3(1.0, 0.95, 0.88) * pow(key, 26.0) * shine;
}

/** A pane, square with eased corners or round, h from its middle to its side: how far from its edge, and the way out. */
vec3 sePane(vec2 q, float h, float round_) {
    float ease = mix(0.22, 1.0, round_) * h;
    vec2 a = abs(q) - h + ease, side = vec2(q.x < 0.0 ? -1.0 : 1.0, q.y < 0.0 ? -1.0 : 1.0);
    if (a.x > 0.0 && a.y > 0.0) { float l = length(a); return vec3(l - ease, a / max(l, 1e-5) * side); }
    return a.x > a.y ? vec3(a.x - ease, side.x, 0.0) : vec3(a.y - ease, 0.0, side.y);
}

/** One shell of bands at the point z of its plane: colour, and how much of it is there. */
vec4 seShell(vec2 z, float wide, float hue, float hand) {
    // The lines of constant bearing: the logarithm of the way from pole to pole, turned by the bearing.
    vec2 l = vec2(0.0), dl = vec2(0.0);
    float core = 1e9, tail = 1e9;
    for (int i = 0; i < SE_PAIRS; i++) {
        vec2 a = z - gPole[i].xy, b = z - gPole[i].zw;
        float aa = dot(a, a) + 1e-7, bb = dot(b, b) + 1e-7;
        l += vec2(0.5 * log(aa / bb), atan(a.y * b.x - a.x * b.y, a.x * b.x + a.y * b.y));
        dl += cInv(a) - cInv(b);
        core = min(core, aa); tail = min(tail, bb);
    }
    float run = l.x;
    float arms = gArms, wind = gWind * hand, flow = gFlow;
    vec2 c = vec2(arms, -wind) / SE_TAU;
    vec2 at = cMul(l, c), d = cMul(dl, c);
    vec3 col = vec3(0.0);
    float left = 1.0, seen = 0.0;
    gShade = 1.0;
    float half_ = gHalf;
    for (int k = 0; k < SE_DEEP; k++) {
        float size = length(d);
        float w = wide * size;
        float clear_ = smoothstep(0.55, 0.16, w) * clamp(gFine - float(k), 0.0, 1.0);
        vec2 back = vec2(d.x, -d.y) / max(size, 1e-6);
        float n = floor(at.y);
        float v = at.y - n - 0.5;
        float x = at.x - n * wind / arms - flow;
        float j = floor(x / SE_STEP);
        float u = x - (j + 0.5) * SE_STEP;
        float arm = mod(n, arms);
        float mine = hue + 0.24 * arm / max(arms - 1.0, 1.0) + 0.05 * run + 0.21 * float(k);
        vec3 ink = seInk(mine), film = seInk(mine + 0.38);
        // Too fine to draw: the bands' mean.
        float gone = left * (1.0 - clear_);
        col += gone * (0.35 * ink + 0.12 * film) * 1.6 * half_; seen += gone * 2.0 * half_;
        left *= clear_;
        if (left < 0.02) break;
        // The band, open to the shells behind on both sides.
        float on_ = smoothstep(w, -w, abs(v) - half_);
        if (k == 0) gShade = 1.0 - 0.6 * exp(-14.0 * max(abs(v) - half_, 0.0)) * clear_;
        // A wire runs down the middle of every gap.
        float wire = smoothstep(0.018 + w, 0.018 - w, 0.5 - abs(v)) * step(half_, 0.47);
        col += left * (1.0 - on_) * wire * film * (0.5 + 0.8 * gHot); seen += left * (1.0 - on_) * wire;
        left *= on_;
        float rail = smoothstep(-w, w, abs(v) - half_ + 0.055);
        float lean = clamp((abs(v) - half_ + 0.0275) / 0.0275, -0.95, 0.95) * sign(v);
        vec3 gold = seInk(mine + 0.62);
        vec3 rl = seLit(gold, ink, cMul(back, vec2(0.0, lean)), 0.7) * (1.0 + 1.6 * gHot);
        // Square panes, one great and then a column of three small ones, the middle one round.
        float tall = min(half_ - 0.070, 0.31);
        vec2 q = vec2(u, v);
        vec3 pane = sePane(q, tall, 0.0);
        float third = clamp(floor(v / (0.70 * tall) + 0.5), -1.0, 1.0);
        vec2 q2 = vec2(u - (u < 0.0 ? -0.5 : 0.5) * SE_STEP, v - third * 0.70 * tall);
        vec3 small = sePane(q2, (third == 0.0 ? 0.34 : 0.27) * tall, third == 0.0 ? 1.0 : 0.0);
        bool tiny = small.x < pane.x;
        if (tiny) { q = q2; pane = small; j += (u < 0.0 ? 0.37 : 1.37) + 0.21 * third; }
        float rad = (tiny ? (third == 0.0 ? 0.34 : 0.27) : 1.0) * tall;
        float r = 1.0 + pane.x / rad;
        float wr = w / rad;
        vec2 out_ = cMul(back, pane.yz);
        q /= rad;
        // Between the panes the lacquer carries grooves that echo them.
        float groove = pow(0.5 + 0.5 * cos(SE_TAU * pane.x * 26.0), 6.0);
        groove = mix(0.2, groove, smoothstep(0.022, 0.006, w));
        vec3 body = seLit(ink, film, cMul(back, vec2(0.0, 0.85 * v / half_)) * 0.8 + out_ * 0.2 * groove, 0.25) * 0.50 + mix(gold, film, 0.5 + 0.5 * sin(3.0 * r)) * groove * (0.16 + 0.35 * gHot) * smoothstep(3.2, 1.0, r);
        // The pane's own frame.
        float ring = smoothstep(1.0 + wr, 1.0 - wr, r);
        vec3 rg = seLit(film, gold, out_ * clamp((pane.x + 0.016) / 0.016, -0.95, 0.95), 0.6);
        float inside = smoothstep(-0.032 + w, -0.032 - w, pane.x);
        vec3 c3 = mix(mix(body, rl, rail), rg, ring * (1.0 - rail));
        inside *= 1.0 - rail;
        col += left * (1.0 - inside) * c3; seen += left * (1.0 - inside);
        left *= inside;
        if (left < 0.02) break;
        // Within the pane another pair of poles, wound the other way.
        float h = fract(sin(j * 7.13 + arm * 3.71) * 437.58);
        float ca = cos(SE_TAU * h + 0.35 * gTime), sa = sin(SE_TAU * h + 0.35 * gTime);
        q = mat2(ca, sa, -sa, ca) * q;
        d = cMul(d, vec2(ca, sa)) / rad;
        vec2 a = q - gIn.xy, b = q - gIn.zw;
        l = vec2(0.5 * log((dot(a, a) + 1e-7) / (dot(b, b) + 1e-7)), atan(a.y * b.x - a.x * b.y, a.x * b.x + a.y * b.y));
        run = l.x;
        arms = 3.0; wind = -wind * 0.6; flow = 0.4 * gFlow;
        c = vec2(arms, -wind) / SE_TAU;
        d = cMul(d, cMul(cInv(a) - cInv(b), c));
        at = cMul(l, c);
        half_ = mix(gHalf, 0.40, 0.6);
    }
    // What lies deepest in a pane is dark glass.
    col += left * seInk(hue + 0.5) * 0.24; seen += left * 0.75;
    // One end of the lines is a hot star, the other a cold well.
    gGlow = seInk(hue + 0.12) * 0.010 / (0.004 + core * 14.0);
    float well = smoothstep(0.0, 0.012, tail);
    return vec4(col * mix(0.25, 1.0, well), clamp(seen, 0.0, 1.0));
}

vec3 seFlow(vec3 w) {
    for (int i = 0; i < 3; i++) w += 0.55 * sin(w.yzx * (1.4 + 0.45 * float(i)) + vec3(0.0, 1.9, 4.0) + (i == 1 ? -0.13 : 0.17) * gTime);
    float v = w.x + 0.8 * w.y - 0.7 * w.z;
    float e = 0.5 + 0.5 * sin(SE_TAU * v);
    return seInk(0.52 + 0.10 * v) * (0.03 + 0.25 * e * e) + seInk(0.10 + 0.10 * v) * 0.3 * smoothstep(0.88, 1.0, e);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float c1 = clamp(climb, 0.0, 1.0), c2 = clamp(climb - 1.0, 0.0, 1.0), c3 = clamp(climb - 2.0, 0.0, 1.0);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pulse = 2.0 * k0;
    gTime = clock.x + 0.6 * clock.y;

    float tone = 0.8 * (k3 - 0.5) + 1.38 + 0.12 * cos(1.0 + 2.2 * sect + 0.45 * climb + 0.035 * clock.y + 0.5 * SND_CHORD_HUE);
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.12 * sin(SE_TAU * x) - 0.46 * smoothstep(0.30, 0.45, x) * smoothstep(0.82, 0.66, x);
        vec3 c = 0.5 + 0.5 * cos(SE_TAU * (vec3(0.0, 0.32, 0.65) + t));
        c = neonPal(mix(c, c * c * 1.35, 0.65), t);
        gInk[i] = mix(vec3(dot(c, vec3(0.3, 0.5, 0.2))), c, 0.87);
    }

    gArms = 2.0 + floor(5.99 * k1);
    gWind = (5.0 * (k2 - 0.5) + 3.0 * sign(k2 - 0.499)) * 0.5 + 0.5 * sin(0.23 * clock.x) + 0.8 * climb * (1.0 - drop) + 0.4 * neonFlow();
    gFlow = 0.35 * clock.x + 0.15 * clock.y + 0.4 * bars;
    gHalf = clamp(mix(0.20, 0.46, k4) - 0.05 * c2 + 0.045 * pulse * (bass - 0.5) + 0.05 * uFrontLayer, 0.14, 0.47);
    gFine = 2.2 + 0.4 * climb + drop + clamp(uFractal, 0.0, 1.0);
    gLamp = 0.8 * vec2(cos(0.4 * clock.y), sin(0.4 * clock.y));
    gHot = live * (0.6 * treb + 0.5 * hat);
    // One pole in the pane, off its middle, and one well outside, so a pane holds a single whirl.
    float br = 0.30 + 0.12 * sin(0.3 * clock.y) + 0.35 * neonForm();
    gIn = vec4(br, -0.22, -2.1, 1.7);

    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.95, 0.80, drop) * mix(0.8, 1.0, narrow);
    vec3 rd = normalize(uCamBasis * vec3(uv, focal));
    float px = 1.0 / (uResolution.y * max(focal, 0.2));
    vec3 ro = 0.22 * vec3(sin(0.31 * clock.x), sin(0.23 * clock.x + 1.0), 0.6 * sin(0.17 * clock.x)) + vec3(0.2 * clamp(uCamPos.xy, -1.5, 1.5), 0.0);

    // The pair of poles: one near the middle, one toward a corner, carried round each other by a Moebius turn.
    float go = 0.32 * clock.x + 0.10 * clock.y + 0.9 * sect + 1.8 * (k0 - 0.5) * sin(0.45 * clock.x + 0.6);
    float apart = mix(1.0, 0.72, c3) * mix(0.6, 1.4, k5);
    float shells = clamp(uSteps / 20.0, 2.0, 4.0) + 1.0 * drop;
    vec3 col = vec3(0.0);
    float clear_ = 1.0;
    vec3 light = vec3(0.0);
    for (int i = min(int(uLife), 0); i < SE_SHELLS; i++) {
        float k = float(i);
        float there = clamp(shells - k, 0.0, 1.0);
        if (there <= 0.0 || clear_ < 0.03) break;
        float R = 1.0 + 0.55 * k * (1.0 + 0.4 * uBackLayer) * mix(1.0, 0.7, c3);
        float b = dot(ro, rd);
        float t = -b + sqrt(max(b * b - dot(ro, ro) + R * R, 0.0));
        vec3 at = (ro + rd * t) / R;
        vec2 z = at.xy / max(1.0 + at.z, 0.05);
        z += (0.04 * neonFlow() + 0.05 * neonChaos()) * sin(7.0 * z.yx + gTime);
        float wide = px * t / R * 0.5 * (1.0 + dot(z, z)) / max(dot(rd, at), 0.3);
        float g = go - 0.35 * k + 0.12 * snare * k;
        vec2 e = vec2(cos(g), sin(g));
        vec2 m = 0.06 * vec2(sin(0.19 * clock.x + k), cos(0.27 * clock.x));
        gPole[0] = vec4(m - 0.20 * apart * e, m + mix(0.34, 0.42, drop) * apart * vec2(e.x * 0.9 - e.y * 0.35, e.y * 0.9 + e.x * 0.35));
        for (int p = 1; p < SE_PAIRS; p++) {
            // At the drop pairs that lay on one another, and so did nothing, run apart.
            float a = SE_TAU * float(p) / 3.0 + 0.7 - 0.6 * go + 0.4 * k;
            vec2 o = 0.46 * vec2(cos(a), sin(a));
            vec2 s = (0.24 + 0.05 * sin(0.5 * clock.y + float(p))) * drop * vec2(cos(2.1 * a + gTime * 0.3), sin(2.1 * a + gTime * 0.3));
            gPole[p] = vec4(o - s, o + s);
        }
        vec4 s = seShell(z, wide, 0.08 + 0.23 * k, i % 2 == 0 ? 1.0 : -1.0);
        float dim = 1.0 / (1.0 + 0.6 * k);
        col += clear_ * there * s.rgb * dim;
        light += clear_ * gGlow * dim * there;
        clear_ *= (1.0 - there * s.a) * mix(1.0, gShade, there);
    }
    col += clear_ * seFlow(rd * 1.6);
    col += light * (0.4 + 0.6 * bass);
    float ring = length(uv) - 2.2 * (1.0 - sqrt(kick));
    col *= 1.0 + 0.9 * pulse * exp(-12.0 * ring * ring) * smoothstep(0.02, 0.35, kick);
    col *= 1.0 + 0.6 * sndSpectrum(clamp(0.1 + 0.5 * length(uv), 0.02, 0.9)) * live * (1.0 + 0.4 * mids);
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col *= 1.0 + 0.3 * clamp(uSpawn, 0.0, 1.0);
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.4 * neonGlow()), 1.0);
}
