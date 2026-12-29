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

// Mandelbox Cathedral: a church of light that nobody drew. All of it, vault, rose window and pillar, is one number at work.
//
// Fractal family: the Mandelbox. A point is folded back at the walls of a box, turned inside out at a ball, enlarged and
// set down again, a few times over. Seen from inside, the ball is a round chamber, the ball in the next fold a ring of round
// windows in its wall, the next one the beading round each window. The enlargement (the scale) is the architect: at 2.4 the
// walls are smooth with a few windows, toward 3 ribs, galleries and roses step out of them, beyond 3 the walls part and let
// the light through.
//
// THE NAVE is that box mirrored along one line for ever: chamber behind chamber, joined by round gates, with a polished floor
// laid through. THE DOME (the drop) is the same box with the ways round its middle folded into twelve: the chamber's wall
// becomes ring over ring of windows up to an open eye.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the scale itself: with every swell the mouldings step out of the wall
//   kick       a light that runs from window to window, down the nave, or down the dome from its eye
//   snare      the windows open wider
//   spectrum   which windows burn: the lows near the floor, the highs in the crown
//   mids       a turn inside every fold, so that the tracery leans
//   hats       glints on the gilded edges
//   pitch      the height the shafts of light come from
//   build      one step of the scale a bar: the walls open, the eye climbs and looks up
//   drop       the nave draws together into the dome and we turn slowly under it
//   section    other colours in the glass, another scale to start from
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    how far bass, kick and snare move the walls and the light
//   TEXTURE  bare masonry .. tracery down to the finest beading
//   FLOW     straight folds and a straight walk .. folds that lean and a swaying one
//   TONE     turns the colours of glass and stone, from cold to warm light
//   BUILD    the scale: closed smooth walls .. walls parted into ribs
//   SPACE    narrow and high .. wide and low, and how much of it the eye takes in
//
// Morph and Turbulence unsettle the folds, Warp bends the way, Fractal adds folds, Spawn widens the windows, Front layer
// thickens the tracery, Back layer brings on the light behind the walls.
//
// Written from scratch; the folds are Tom Lowe's published formula. No code was taken from any published shader.

#define MC_TAU 6.2831853
#define MC_STEPS 110
#define MC_FOLDS 7
#define MC_FLOOR -0.56

vec3 gInk[12];
float gScale;
float gMinR;
mat2 gLean;
float gCount;
float gNet;       // how far the largest net shows
float gThick;
float gPx;
float gAt;        // how far along the ray
float gDome;      // 0 nave, 1 dome
float gHalf;      // half the width of the nave
vec3 gHub;        // the middle of the dome
vec3 gTrap;
float gGlass;    // how near the middle of a window
float gLine;     // on a line of the tracery, 0..1
float gLineAt;   // and which fold drew it
vec3 gPane;      // where in that window

vec3 mcInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The chambers stand 2 apart along z; every other one is a mirror image, so nothing ever tears. */
float mcBay(float z) { return abs(mod(z + 1.0, 4.0) - 2.0) - 1.0; }

float mcMap(vec3 w) {
    // One room: along the nave the way is mirrored from bay to bay; in the dome the ways round the middle fold into twelve.
    float l0 = length(w.xy);
    float a0 = l0 > 1e-5 ? atan(w.x, w.y) : 0.0;
    a0 = abs(mod(a0 + MC_TAU / 16.0, MC_TAU / 8.0) - MC_TAU / 16.0);
    vec3 p = vec3(l0 * sin(a0), l0 * cos(a0), mcBay(w.z));
    vec2 q = vec2(abs(w.x) + 0.35 * gHalf, max(w.y - 0.10, 0.0));
    float room = 1.35 * gHalf - length(q);
    if (gDome > 0.0) {
        vec3 s = w - gHub;
        float l = length(s.xz);
        float a = l > 1e-5 ? atan(s.z, s.x) : 0.0;
        a = abs(mod(a, MC_TAU / 12.0) - MC_TAU / 24.0);
        vec3 in12 = vec3(l * cos(a), s.y, l * sin(a));
        // The hall itself, and the loose corner stones between the galleries taken out.
        float hall = max(0.78 - length(s), 0.17 - length(in12 - vec3(1.449, 0.74, 0.388)));
        room = mix(room, hall, gDome);
        p = mix(p, in12, gDome);
    }
    vec3 c = p;
    float dr = 1.0;
    float ext = 2.0 * (gScale + 1.0) / (gScale - 1.0);
    float d = 0.0;
    gTrap = vec3(1e3);
    gGlass = 1e3;
    gLine = 0.0;
    gLineAt = 0.0;
    for (int i = 0; i < MC_FOLDS; i++) {
        float on = clamp(gCount - float(i), 0.0, 1.0) * smoothstep(1.5, 5.0, ext / (dr * gPx * gAt));
        if (i > 0 && on <= 0.0) break;
        p = clamp(p, -1.0, 1.0) * 2.0 - p;
        if (i > 0) p.xy = gLean * p.xy;
        // The third ball is drawn out along the piers of the nave: slots there, round windows in the dome.
        vec3 drawn = i == 2 ? p * vec3(mix(0.4, 1.0, gDome), 1.0, 1.0) : p;
        float r2 = dot(drawn, drawn);
        float wide = max(0.028, 1.3 * gPx * gAt * dr);
        float line = min(i == 0 ? 1.0 : (i == 1 ? 1.0 - gNet : 0.0) + min(abs(p.x), abs(p.y)), i < 2 || (i == 2 && gDome < 0.5) ? 0.5 * abs(r2 - 1.0) : 1.0);
        line = smoothstep(wide, 0.3 * wide, line) * on * smoothstep(0.35, 0.05, wide);
        if (line > gLine) { gLine = line; gLineAt = float(i); }
        if (i < 3) {
            gTrap = min(gTrap, abs(p));
            if (r2 < gGlass && (i < 2 || gDome < 0.5)) { gGlass = r2; gPane = p; }
        }
        float k = clamp(1.0 / max(r2, 1e-5), 1.0, 1.0 / gMinR);
        p = p * k * gScale + c;
        dr = dr * k * gScale + 1.0;
        vec3 q3 = abs(p) - ext;
        d = mix(d, max(q3.x, max(q3.y, q3.z)) / dr, i == 0 ? 1.0 : on);
    }
    return max(d - gThick, room) * (1.0 - 1.6 * gDome * (1.0 - gDome));
}

/** The pavement: the same folds once more, flat, inlaid in polished stone. Its light, and in a how much of it mirrors. */
vec4 mcPavement(vec2 at, float px) {
    vec2 p = vec2(at.x, mcBay(at.y));
    vec2 c = p;
    float dr = 1.0, line = 0.0, tint = 0.0;
    for (int i = 0; i < 3; i++) {
        p = clamp(p, -1.0, 1.0) * 2.0 - p;
        p = gLean * p;
        float r2 = dot(p, p);
        float wide = max(i == 0 ? 0.008 : 0.024, 1.3 * px * dr);
        line = max(line, smoothstep(wide, 0.3 * wide, min(min(abs(p.x), abs(p.y)), 0.5 * abs(r2 - 1.0))) * smoothstep(0.35, 0.05, wide));
        tint += (r2 < 1.0 ? 1.0 : 0.0) * smoothstep(0.5, 0.1, wide);
        float k = clamp(1.0 / max(r2, 1e-5), 1.0, 4.0);
        p = p * k * 2.2 + c;
        dr = dr * k * 2.2 + 1.0;
    }
    return vec4(mcInk(0.05 + 0.02 * tint) * 0.06 + mcInk(0.35 + 0.07 * tint) * 0.05 * line, 1.0 - 0.25 * line);
}

/** What lies behind the walls: leaves of light, one behind another, with a bright hem to each. */
vec3 mcBeyond(vec3 d, float t) {
    vec3 w = d * 2.3;
    for (int i = 0; i < 3; i++) w += 0.55 * sin(w.yzx * (1.6 + 0.6 * float(i)) + vec3(0.0, 1.9, 4.0) + (i == 1 ? -0.13 : 0.17) * t);
    float v = 1.6 * w.x + 1.2 * w.y - 0.9 * w.z;
    float e = fract(v), id = floor(v);
    float px = clamp(fwidth(v) * 1.5, 0.03, 0.5);
    vec3 c = mcInk(0.78 + 0.11 * sin(id * 1.7)) * (0.08 + 0.75 * e * e * e);
    return c * smoothstep(0.0, px, 1.0 - e) + mcInk(0.45) * 0.6 * smoothstep(1.0 - 2.0 * px, 1.0 - px, e) * smoothstep(1.0, 1.0 - px, e);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = min(SND_CLIMB, 8.0);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    gDome = smoothstep(0.0, 1.0, drop);

    // Twelve inks: four of stone, four of gilding, four of glass, three hues that turn together.
    float tone = 0.40 + 0.8 * (k3 - 0.5) + 0.17 * sect + 0.022 * climb - 0.13 * drop + 0.05 * SND_CHORD_HUE;
    for (int i = 0; i < 12; i++) {
        float x = float(i % 4) / 3.0;
        float t = tone + (i < 4 ? mix(-0.09, 0.11, x) : i < 8 ? mix(0.44, 0.56, x) : mix(0.66, 0.84, x));
        vec3 c = 0.5 + 0.5 * cos(MC_TAU * (vec3(0.0, 0.32, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    float sway = sin(MC_TAU * bars * 71.0 / 600.0);
    float grow = 0.09 * pulse * (bass - 0.4) + 0.08 * neonForm();
    gScale = mix(mix(2.60, 3.36, k4) + 0.07 * sway + 0.028 * climb, mix(2.65, 3.45, k4) + 0.12 * sin(MC_TAU * bars * 61.0 / 600.0 + 1.0), gDome) + grow;
    gMinR = 0.25 * (1.0 + 0.25 * pulse * snare + 0.5 * clamp(uSpawn, 0.0, 1.0));
    float lean = (k2 - 0.5) * 1.1 + 0.10 * k2 * sin(0.37 * clock.y) + 0.05 * mids * k2 + 0.12 * neonChaos();
    gLean = mat2(cos(lean), -sin(lean), sin(lean), cos(lean));
    gCount = mix(2.0, 6.0, k1) + 1.0 * clamp(uFractal, 0.0, 1.0);
    gNet = smoothstep(0.5, 0.9, k1);
    gThick = 0.012 * uFrontLayer;
    gHalf = mix(0.22, 0.52, k5);

    float go = 0.30 * clock.x + 0.10 * clock.y + 0.25 * SND_CLIMB;
    // In the middle of a chamber there is room to swing out and look about; at the gates the way is narrow.
    float room = 0.5 + 0.5 * cos(0.5 * MC_TAU * go);
    vec3 ro = vec3((0.10 + 0.24 * room) * sin(0.83 * go) * (0.5 + k2) + 0.05 * neonFlow() * sin(1.3 * go), -0.24 + 0.22 * room * sin(0.61 * go + 0.6), go);
    gHub = vec3(0.0, 0.0, go);
    float turn = 0.40 * clock.y + 0.24 * clock.x;
    float lift = sin(0.62 * clock.y + 0.8);
    vec3 under = gHub + vec3((0.34 - 0.12 * lift) * cos(turn), -0.26 + 0.26 * lift, (0.34 - 0.12 * lift) * sin(turn));
    ro = mix(ro, under, gDome);
    float yaw = -(0.22 + 0.75 * room) * sin(0.83 * go + 0.5) + 0.2 * clamp(uCamPos.x, -1.5, 1.5);
    float tilt = 0.12 + 0.42 * room * sin(1.31 * go + 0.4) + 0.05 * climb;
    float bank = 0.22 * sin(0.41 * go + 2.0);
    vec3 fw = vec3(sin(yaw) * cos(tilt), sin(tilt), cos(yaw) * cos(tilt));
    float lean2 = 0.75 + 0.45 * lift;
    vec3 upw = vec3(-cos(turn + 0.35) * lean2, 1.0, -sin(turn + 0.35) * lean2);
    fw = normalize(mix(fw, normalize(upw), gDome));
    vec3 side = mix(vec3(sin(bank), cos(bank), 0.0), vec3(cos(turn), 0.35, sin(turn)), gDome);
    vec3 rt = normalize(cross(side, fw));
    vec3 up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(mix(1.25, 0.62, smoothstep(0.0, 0.5, k5)), 0.36, smoothstep(0.5, 1.0, k5)) * mix(0.8, 1.0, narrow) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    gPx = 1.5 / (uResolution.y * max(focal, 0.2));

    float high = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    float ringAt = 5.0 * (1.0 - sqrt(kick));
    float ringK = pulse * smoothstep(0.02, 0.35, kick);

    // The dome closes from the rim of the picture inward, so that no half-made vault is ever seen whole.
    gDome = smoothstep(0.0, 1.0, 2.2 * drop - 1.2 * (1.0 - smoothstep(0.0, 1.3, length(uv) + 0.12 * sin(5.0 * atan(uv.y, uv.x + 1e-4) + turn))));
    vec3 first = ro, look = rd;
    float t = 0.02;
    float gone = 0.0;      // the way already behind us when the floor has mirrored the ray
    float share = 1.0;
    vec3 col = vec3(0.0);
    vec3 air = vec3(0.0);
    vec3 n = vec3(0.0);
    bool hit = false;
    int tap = 0, used = 0;
    vec3 trap = vec3(0.0);
    float glass = 0.0, line = 0.0, lineAt = 0.0;
    vec3 pane3 = vec3(0.0);
    int most = int(clamp(uSteps, 40.0, float(MC_STEPS)));
    for (int i = min(int(uLife), 0); i < MC_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        gAt = gone + t;
        float d = mcMap(ro + rd * t + o * max(0.8 * gPx * gAt, 0.0004));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        if (d < 0.6 * gPx * gAt) { hit = true; trap = gTrap; glass = gGlass; line = gLine; lineAt = gLineAt; pane3 = gPane; continue; }
        if (i >= most || gAt > 14.0) break;
        air += mcInk(0.78) * exp(-14.0 * d) * smoothstep(0.35, 0.0, gGlass) * d;
        float down = rd.y < 0.0 ? (MC_FLOOR - ro.y) / rd.y : 1e3;
        if (gone == 0.0 && t + 0.9 * d > down && gDome < 0.5) {
            vec3 f = ro + rd * down;
            vec4 stone = mcPavement(f.xz, gPx * down * 1.5);
            float shine = 0.42 + 0.45 * pow(max(1.0 + rd.y, 0.0), 3.0);
            col += stone.rgb;
            share = shine * stone.a;
            gone = down;
            ro = f;
            rd.y = -rd.y;
            t = 0.01;
            continue;
        }
        t += 0.9 * d;
    }
    vec3 back = mcBeyond(rd, clock.x + 0.7 * clock.y) * (0.8 + 0.5 * uBackLayer);
    vec3 c = back;
    float far = gone + t;
    float pane = 0.0;
    if (hit) {
        n = normalize(n + 1e-6);
        vec3 p = ro + rd * t;
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float ao = pow(clamp(1.15 - float(used) / 100.0, 0.05, 1.0), 1.6);
        vec3 key = normalize(mix(vec3(0.4, 0.5 + high, -0.5), 0.6 * rt - fw + (high - 0.3) * up, gDome));
        float lit = max(dot(n, key), 0.0);
        float seam = min(trap.x, min(trap.y, trap.z));
        // Stone, dark and veined; the tracery gilded; in every window a rose of its own.
        vec3 vein = p * 3.0;
        for (int i = 0; i < 2; i++) vein += 0.6 * sin(vein.yzx * 1.7 + vec3(0.3, 2.0, 4.1));
        float marble = 0.5 + 0.5 * sin(2.5 * vein.x + 1.8 * vein.y - 2.0 * vein.z);
        vec3 stone = mcInk(0.16 * trap.x + 0.10 * marble) * (0.55 + 0.75 * marble * marble);
        c = stone * (0.06 + (0.55 + 0.35 * gDome) * lit + 0.10 * (0.5 + 0.5 * n.y)) + back * 0.40 * pow(1.0 - c1, 3.0);
        c = mix(c, mcInk(0.34 + 0.06 * lineAt) * (0.25 + 0.6 * lit + 0.9 * hat), line * mix(0.45, 0.9, clamp(lineAt, 0.0, 1.0)));
        pane = smoothstep(0.30, 0.16, glass);
        float height = clamp(0.5 + 0.5 * (p.y - gHub.y), 0.0, 1.0);
        float lamp = sndSpectrum(0.05 + 0.75 * height) * live;
        if (pane > 0.0) {
            vec3 na = abs(pane3);
            vec2 g = na.x > max(na.y, na.z) ? pane3.yz : na.y > na.z ? pane3.xz : pane3.xy;
            float gr = length(g) * 2.0;
            float ga = gr > 1e-4 ? atan(g.y, g.x) : 0.0;
            float petal = gr - (0.52 + 0.20 * cos(8.0 * ga));
            float inner = gr - (0.26 + 0.09 * cos(8.0 * ga + 3.1416));
            float lead = min(min(abs(petal), abs(inner)), min(abs(gr - 0.86), 0.35 * gr * abs(sin(4.0 * ga))));
            float w2 = clamp(fwidth(gr) * 1.5, 0.02, 0.4);
            float hue = inner < 0.0 ? 0.42 : petal < 0.0 ? 0.70 : gr < 0.86 ? 0.88 : 0.08;
            vec3 rose = mcInk(hue + 0.04 * sin(3.0 * p.z)) * (0.40 + 1.5 * lamp) * (0.65 + 0.6 * smoothstep(1.0, 0.0, gr));
            c = mix(c, rose * mix(1.0, smoothstep(0.3 * w2, w2 + 0.03, lead), smoothstep(0.4, 0.15, w2)), pane);
        }
        c += vec3(1.0, 0.94, 0.85) * pow(max(dot(reflect(rd, n), key), 0.0), 24.0) * (0.3 + hat) * 0.6;
        float away = gDome > 0.5 ? 2.0 * (1.0 - height) : far;
        c += mcInk(0.42) * ringK * exp(-3.0 * (away - ringAt) * (away - ringAt)) * (0.25 + pane);
        c *= ao;
        // The near piers stand in the light, the far ones in the dark, and only their windows burn.
        float depth_ = smoothstep(0.7, 3.6, far) * (1.0 - gDome);
        c *= mix(1.25, 0.20 + 0.75 * pane * smoothstep(0.3, 0.1, line), depth_);
        c = mix(c, back * 0.35, 1.0 - exp(-0.012 * far * far));
    }
    // Shafts of coloured light: in every chamber a curtain, let in through the windows of one side.
    float near = gone > 0.0 ? gone : far;
    vec3 beam = vec3(0.0);
    if (gDome < 0.99) {
        for (int i = 0; i < 4; i++) {
            float at = 2.0 * (floor(0.5 * go) + float(i));
            float way = (at - first.z) / (abs(look.z) > 1e-3 ? look.z : 1e-3);
            if (way < 0.05 || way > near) continue;
            vec2 q = first.xy + look.xy * way;
            float from = mod(0.5 * at, 2.0) < 0.5 ? 1.0 : -1.0;
            vec2 v = q - vec2(1.15 * from, 0.95);
            float a = atan(v.y, -v.x * from);
            float fan = 0.5 + 0.5 * sin(a * 34.0 + 0.35 * clock.y + float(i));
            fan = fan * fan * (0.6 + 0.4 * sin(a * 13.0 - 0.2 * clock.x));
            float body = smoothstep(-0.25, -0.45, a) * smoothstep(-1.25, -0.85, a) * exp(-0.55 * dot(v, v));
            beam += mcInk(0.78 + 0.12 * sin(a * 9.0 + at)) * fan * body * smoothstep(0.05, 0.6, way);
        }
        beam *= (1.0 - gDome) * (0.35 + 0.7 * high);
    }
    if (gDome > 0.01) {
        // Under the dome they fall from the open eye.
        vec3 eyeWay = normalize(gHub + vec3(0.0, 1.0, 0.0) - first);
        vec3 sx = normalize(cross(eyeWay, vec3(1.0, 0.0, 0.2)));
        float a = atan(dot(look, cross(eyeWay, sx)), dot(look, sx));
        float off = length(look - eyeWay * dot(look, eyeWay)) + (dot(look, eyeWay) < 0.0 ? 2.0 : 0.0);
        float fan = 0.5 + 0.5 * sin(12.0 * a + 0.3 * clock.y);
        fan = fan * fan * (0.55 + 0.45 * sin(5.0 * a - 0.4 * clock.y));
        beam += gDome * mcInk(0.78 + 0.12 * sin(3.0 * a)) * fan * smoothstep(0.10, 0.30, off) * exp(-2.2 * off) * (0.5 + 0.8 * high);
    }
    col += beam * 1.3;
    col += c * share + air * 0.9 * share;
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.75 * neonGlow()), 1.0);
}
