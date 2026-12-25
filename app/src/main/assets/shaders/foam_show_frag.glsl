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
//#include lib_foam

// Foam Show: the grand tour. One foam, taken through every space that a foam can fill: the round space, where a hundred
// and twenty cells close on themselves, the flat one, and the hyperbolic, where there is room for more at every step.
// Light goes along the straight lines of the space one is in, so in each the same cage bends another way.
//
// FRACTAL: a Coxeter group. Four mirrors make the whole of a space out of one splinter of it; the light is folded back
// into that splinter at every step. In the heart of each cell hangs a crystal made by three of the mirrors taken again
// and again at a smaller size, and the same mirrors draw the inlay on all of it.
//
// ---- audio ------------------------------------------------------------------
//
//   kick         a shell of light and swelling runs outward, cell after cell
//   bass         the windows between the cells open and close
//   snare        the crystals burst into their points and shut again
//   hats         the stripes on the beams glint
//   notes        the cells nearest are the first note, those behind them the fifth to it, and on: each lights with its own
//   mids         the inlay flows
//   verse        a flight through the cells of one space, a new one to each section, a new way to look with each bar
//   build        a new space with every bar: the cage thins to threads, and comes back in the next
//   drop         hyperbolic space with the beams gone: crystals in rose windows, crowding to a horizon all round
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Ripple, TEXTURE Inlay, FLOW Flight, TONE Dusk to neon, BUILD Cage to crystal, SPACE Lens
//
// Speed runs the clocks. Complexity (Morph) opens the crystals, Warp and Turbulence stir the inlay, Intensity the light.
// Spawn makes the crystals larger, Fractal adds a size to them, Front layer the roses in the windows, Back layer the
// light at the far end, Detail (steps) how far one sees.
//
// Written from the geometry (Coxeter; for light in curved spaces see Coulon, Matsumoto, Segerman and Trettel, 2020); no
// code was taken from any published shader.

#define SH_TAU 6.2831853
#define SH_PI 3.14159265
#define SH_STEPS 100
#define SH_INKS 24

vec3 gInks[SH_INKS];
float gHue;
float gKap;      // the space: 1 round, 0 flat, -1 hyperbolic
vec4 gEta;       // and its measure
vec3 gN1;
vec3 gN2;
vec4 gN3;        // the wall between two cells, as a vector and as a reading
vec4 gL3;
vec3 gVdir;      // from a cell's middle to its corner
vec4 gV;         // the corner
float gH;        // from a cell's middle to its wall
float gCosR;     // the angle between the cells round an edge
float gBeam;     // the sizes of things, in units of gH: beams, knots, crystal, window
float gKnot;
float gGem;
float gWin;
float gRose;
float gBurst;
float gGems;
int gDeep;
float gWave;     // the shell the kick has reached
float gWaveOn;
float gFlow;
float gStir;
float gFine;     // the inlay's grain
float gCross;    // walls passed
float gWhat;     // 0 beam, 1 knot, 2 crystal, 3 rose
vec4 gBar;       // the four readings, in units of gH
float gTrap;

float shSat(float x) { return clamp(x, 0.0, 1.0); }
mat2 shRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float shDot(vec4 a, vec4 b) { return dot(a * gEta, b); }

void shMix() {
    for (int i = 0; i < SH_INKS; i++) {
        float t = float(i) / float(SH_INKS);
        float h = gHue + 0.10 * sin(SH_TAU * 2.0 * t) + 0.31 * smoothstep(0.28, 0.38, t) * smoothstep(1.0, 0.94, t) + 0.20 * smoothstep(0.66, 0.74, t) * smoothstep(1.0, 0.94, t);
        vec3 c = 0.5 + 0.5 * cos(SH_TAU * (vec3(0.0, 0.34, 0.66) + h));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.75);
        gInks[i] = mix(c, pal(h), mix(0.28, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
}

vec3 shInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInks[0], gInks[1], gInks[2], gInks[3]) * a + mat4x3(gInks[4], gInks[5], gInks[6], gInks[7]) * b + mat4x3(gInks[8], gInks[9], gInks[10], gInks[11]) * c + mat4x3(gInks[12], gInks[13], gInks[14], gInks[15]) * d + mat4x3(gInks[16], gInks[17], gInks[18], gInks[19]) * e + mat4x3(gInks[20], gInks[21], gInks[22], gInks[23]) * f;
}

/** Set the four mirrors for cells {p,q}, r of them round an edge. */
void shSpace(vec3 pqr) {
    float cp = cos(SH_PI / pqr.x), sp = sin(SH_PI / pqr.x), cq = cos(SH_PI / pqr.y);
    gCosR = cos(SH_PI / pqr.z);
    float z = sqrt(1.0 - cq * cq / (sp * sp));
    gN1 = vec3(-cp, sp, 0.0);
    gN2 = vec3(0.0, -cq / sp, z);
    float m = -gCosR / z;
    float e = 1.0 - m * m;
    gKap = abs(e) < 1e-3 ? 0.0 : sign(e);
    float w = gKap == 0.0 ? 0.6 : sqrt(abs(e));
    gEta = vec4(1.0, 1.0, 1.0, gKap);
    gN3 = vec4(0.0, 0.0, m, gKap == 0.0 ? 0.0 : w * gKap);
    gL3 = vec4(0.0, 0.0, m, w);
    gH = gKap > 0.0 ? asin(w) : (gKap < 0.0 ? log(w + sqrt(w * w + 1.0)) : w);
    vec3 v = normalize(cross(gN1, gN2));
    gVdir = v * sign(v.x + 1e-6);
    float rho = w / (-m * gVdir.z);
    gV = vec4(gVdir * rho, 1.0) / (gKap == 0.0 ? 1.0 : sqrt(abs(gKap * rho * rho + 1.0)));
}

/** One step along a straight line of the space. */
void shGo(inout vec4 p, inout vec4 d, float s) {
    float c = 1.0, n = s;
    if (gKap > 0.0) { c = cos(s); n = sin(s); }
    if (gKap < 0.0) { float a = exp(s); c = 0.5 * (a + 1.0 / a); n = 0.5 * (a - 1.0 / a); }
    vec4 q = c * p + n * d;
    d = c * d - gKap * n * p;
    p = q;
}

/** Fold a place, and a way with it, back into the splinter. */
void shFold(inout vec4 p, inout vec4 d) {
    for (int i = 0; i < 6; i++) {
        float a = step(p.x, 0.0);
        p.x = abs(p.x);
        d.x *= 1.0 - 2.0 * a;
        float b = min(dot(p.xyz, gN1), 0.0);
        if (b < 0.0) { p.xyz -= 2.0 * b * gN1; d.xyz -= 2.0 * dot(d.xyz, gN1) * gN1; }
        float c = min(dot(p.xyz, gN2), 0.0);
        if (c < 0.0) { p.xyz -= 2.0 * c * gN2; d.xyz -= 2.0 * dot(d.xyz, gN2) * gN2; }
        float e = min(dot(p, gL3), 0.0);
        if (e < 0.0) { p -= 2.0 * e * gN3; d -= 2.0 * dot(d, gL3) * gN3; gCross += 1.0; }
        if (a + step(b, -1e-7) + step(c, -1e-7) + step(e, -1e-7) < 0.5) break;
    }
}

/** What stands in the splinter. */
float shBody(vec4 p) {
    float x0 = p.x, x1 = dot(p.xyz, gN1), x2 = dot(p.xyz, gN2), x3 = dot(p, gL3);
    gBar = vec4(x0, x1, x2, x3) / gH;
    float n = gCross - gWave;
    float swell = gWaveOn * exp(-1.2 * n * n);
    float beam = sqrt(max(x2 * x2 + x3 * x3 + 2.0 * x2 * x3 * gCosR, 0.0) / (1.0 - gCosR * gCosR));
    // A beam is fluted, and thinner in its middle.
    beam -= gBeam * gH * (0.75 + 0.45 * smoothstep(0.0, 0.7, gBar.x)) * (1.0 + 0.5 * swell);
    vec4 u = p - gV;
    float knot = sqrt(max(shDot(u, u), 0.0)) - gKnot * gH * (1.0 + 0.8 * swell);
    // The window: a wall with a hole in it, the hole's edge drawn by the mirrors.
    float rad = length(p.xy) / gH;
    float petal = max(gBar.y, 0.0);
    float rose = max(abs(x3) - 0.030 * gH, (gWin * (1.0 + 0.45 * swell) + 0.55 * gRose * (petal - 0.18) - rad) * gH * 0.8);
    rose = max(rose, -(abs(rad - gWin - 0.30) - 0.05) * gH * 0.7);
    float d = beam;
    gWhat = 0.0;
    if (knot < d) { d = knot; gWhat = 1.0; }
    if (rose < d) { d = rose; gWhat = 3.0; }
    // The crystal: the three mirrors through the middle, taken again at every size.
    float far = length(p.xyz);
    float size = gGem * gH * (1.0 + 0.35 * swell);
    float gem = far - size * 1.35;
    if (gem < 0.12 * gH && size > 0.001) {
        vec3 q = p.xyz / size;
        float s = 1.0;
        float k = 1.9 + 0.5 * gBurst;
        vec3 arm = mix(gVdir, vec3(0.0, 0.0, 1.0), gGems) * (0.62 + 0.22 * gBurst);
        gTrap = 1e3;
        for (int i = 0; i < gDeep; i++) {
            for (int j = 0; j < 3; j++) {
                q.x = abs(q.x);
                q -= 2.0 * min(dot(q, gN1), 0.0) * gN1;
                q -= 2.0 * min(dot(q, gN2), 0.0) * gN2;
            }
            gTrap = min(gTrap, length(q - arm));
            q = q * k - arm * k;
            s *= k;
        }
        q = abs(q);
        gem = mix(length(q) - 0.95, max(q.x, max(q.y, q.z)) - 0.72, 0.5) / s * size * 0.8;
    } else gem = max(gem, 0.02 * gH);
    if (gem < d) { d = gem; gWhat = 2.0; }
    return d;
}

/** The inlay: the splinter's own readings folded over and over, so it fits at every mirror. */
vec3 shInlay(vec4 b) {
    vec3 q = (vec3(b.x, b.y, b.z) * 1.6 + 0.35 * b.w) * gFine;
    q += gStir * sin(2.0 * q.yzx + gFlow * vec3(1.0, -0.8, 0.6));
    vec3 tr = vec3(1e3);
    for (int i = 0; i < 4; i++) {
        q = abs(q);
        float r = dot(q, q);
        q = q * 1.35 / clamp(r, 0.25, 1.6) - vec3(0.72, 0.48, 0.60);
        tr = min(tr, vec3(abs(q.x + 0.3 * q.y), abs(r - 0.7), length(q.yz)));
    }
    return tr;
}

vec3 shPlace(float i) {
    if (i < 0.5) return vec3(5.0, 3.0, 3.0);
    if (i < 1.5) return vec3(4.0, 3.0, 4.0);
    if (i < 2.5) return vec3(3.0, 4.0, 3.0);
    if (i < 3.5) return vec3(4.0, 3.0, 5.0);
    if (i < 4.5) return vec3(4.0, 3.0, 3.0);
    if (i < 5.5) return vec3(5.0, 3.0, 4.0);
    return vec3(3.0, 5.0, 3.0);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = shSat(uKnob[0]), k1 = shSat(uKnob[1]), k2 = shSat(uKnob[2]);
    float k3 = shSat(uKnob[3]), k4 = shSat(uKnob[4]), k5 = shSat(uKnob[5]);
    float kick = shSat(sndShaped(SND_KICK_ENV));
    float snare = shSat(sndShaped(SND_SNARE_ENV));
    float hat = shSat(0.7 * sndShaped(SND_HAT_ENV) + 0.35 * sndLevel(SND_TREBLE_ATT));
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;

    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = shSat(SND_BAR_PHASE);
    float ease = smoothstep(0.0, 0.42, phase);
    float bars = SND_BAR_COUNT + ease;
    float sec = floor(SND_SECTION_ID + 0.5);
    float on2 = SND_IN_BUILD;
    float drop = SND_IN_DROP;
    float verse = 1.0 - max(on2, drop);

    // Which space. In a build the next one comes with the bar; round the bar line everything is thin as thread.
    float stop = mod(sec * 2.0, 7.0);
    if (state == 2.0) stop = mod(SND_SECTION_BARS + 1.0 + sec, 7.0);
    if (state == 3.0) stop = 5.0 + mod(sec, 2.0);
    shSpace(shPlace(stop));
    float thin = on2 * (1.0 - smoothstep(0.0, 0.35, phase) * (1.0 - smoothstep(0.88, 1.0, phase)));
    if (state == 3.0 && SND_SECTION_BARS < 0.5) thin = max(thin, 1.0 - smoothstep(0.0, 0.35, phase));
    float grown = 1.0 - 0.85 * thin;

    gHue = 0.08 + 0.9 * (k3 - 0.5) + 0.010 * mt + 0.09 * verse * sin(1.5708 * bars) + 0.23 * SND_CLIMB + 0.21 * SND_SECTION_GLIDE + 0.45 * drop;
    shMix();

    // The body: by turns a cage of beams, a wall of roses, a cloud of crystals.
    float turn = bars + 1.7 * SND_SECTION_GLIDE;
    float a0 = 0.5 + 0.5 * sin(1.5708 * turn), a1 = 0.5 + 0.5 * sin(1.5708 * turn + 2.1), a2 = 0.5 + 0.5 * sin(1.5708 * turn + 4.2);
    float cage = mix(1.35, 0.35, k4), jewel = mix(0.45, 1.5, k4);
    gBeam = (0.055 + 0.085 * a0) * cage * grown * (1.0 - 0.75 * drop);
    gKnot = (0.12 + 0.17 * a1) * cage * grown * mix(1.0, 0.8, drop);
    gGem = (0.25 + 0.15 * a2 + 0.10 * drop) * jewel * (0.9 + 0.25 * uSpawn) * (1.0 - 0.6 * thin) * (1.0 + 0.9 * k0 * (bass - 0.5) + 0.25 * k0 * kick);
    gWin = mix(0.70 - 0.16 * a1, 0.52, drop) - (0.04 + 0.62 * k0) * (bass - 0.45) + 0.5 * thin;
    gRose = 0.35 + 0.5 * a2 + 0.5 * uFrontLayer;
    gBurst = shSat(1.3 * snare * k0 + 0.8 * uMorph + 0.35 * a0 + 0.4 * drop);
    gGems = smoothstep(0.25, 0.75, 0.5 + 0.5 * sin(0.7854 * bars + 0.13 * mt));
    gDeep = 2 + int(1.5 * k1 + 1.0 * clamp(uFractal, 0.0, 1.0) + 0.3);
    gWave = 6.0 * (1.0 - kick);
    gWaveOn = smoothstep(0.02, 0.3, kick) * 2.0 * k0;
    gFlow = (0.25 + 0.9 * k2) * mt;
    gFine = mix(0.55, 1.45, k1);
    gStir = 0.08 + 0.35 * k2 * k2 + 0.10 * mids + 0.25 * clamp(uWarp + uTurbulence, 0.0, 2.0);

    // The flight: from one cell's middle to the next one's, for ever. Two cells and half a turn on, all is as it was.
    float go = (0.10 + 0.40 * k2) * mt + 0.5 * bars + 0.12 * (uCamTravel - uTime);
    float walk = fract(go);
    float narrow = mix(1.0, 0.82, 1.0 - smoothstep(0.45, 1.0, clamp(uSceneView.x, 0.4, 1.0)));
    vec3 v = uCamBasis * normalize(vec3(uv, uCamFocal * narrow * mix(1.35, 0.50, k5) * mix(0.95, 0.75, drop)));
    // Where the eye looks, in the cell: along the flight, or off to a corner or an edge of it.
    float roll = SH_PI * walk + 0.15 * sin(0.21 * mt);
    float yaw = (0.55 + 0.45 * drop) * sin(1.5708 * bars + 0.7 + SND_SECTION_GLIDE) + 0.12 * sin(0.17 * mt);
    float pitch = 0.45 * sin(1.1 * bars + 2.0) + 0.10 * sin(0.23 * mt);
    v.xz = shRot(yaw) * v.xz;
    v.yz = shRot(pitch) * v.yz;
    v.xy = shRot(roll + 0.4) * v.xy;
    vec4 p = vec4(0.0, 0.0, 0.0, 1.0), d = vec4(0.0, 0.0, 1.0, 0.0);
    vec2 aside = 0.60 * gH * vec2(sin(1.5708 * bars + 0.4), cos(1.5708 * bars + 0.4)) * (1.0 - 0.3 * drop);
    // First to the side, then on along the axis; the ray is carried along as the sum of three straight ways.
    vec4 ex = vec4(1.0, 0.0, 0.0, 0.0), ey = vec4(0.0, 1.0, 0.0, 0.0), ez = vec4(0.0, 0.0, 1.0, 0.0);
    shGo(p, ez, (2.0 * walk - 1.0) * gH * (1.0 - 0.2 * uCamDolly));
    d = v.x * ex + v.y * ey + v.z * ez;
    float al = length(aside) + 1e-4;
    vec4 sd = (aside.x * ex + aside.y * ey) / al;
    vec4 s0 = sd;
    shGo(p, sd, al);
    d += dot(aside / al, v.xy) * (sd - s0);
    gCross = 0.0;
    shFold(p, d);
    gCross = 0.0;
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));

    float t = 0.0, FAR = min(gKap > 0.0 ? 6.0 : 7.0, 13.0 * gH);
    int most = int(clamp(uSteps * 1.05, 50.0, float(SH_STEPS) - 5.0));
    int mode = 0;
    float used = 0.0, base = 0.0, what = 0.0, trap = 0.0, id = 0.0, halo = 0.0, corner = 0.0;
    vec4 bar = vec4(0.0), hp = p, hd = d;
    vec4 e1 = vec4(0.0), e2 = vec4(0.0);
    vec3 n = vec3(0.0);
    for (int i = 0; i < SH_STEPS; i++) {
        vec4 q = p, w = d;
        float eps = (0.0015 * gH + 0.8 * px * t);
        if (mode > 0) {
            q = hp + (mode == 1 ? hd : (mode == 2 ? e1 : e2)) * eps;
            w = vec4(0.0);
        }
        shFold(q, w);
        float f = shBody(q);
        if (mode > 0) {
            if (mode == 1) n.x = f - base; else if (mode == 2) n.y = f - base; else n.z = f - base;
            if (mode == 3) break;
            mode++;
            continue;
        }
        p = q;
        d = w;
        f = max(f, 0.60 * gH - t);
        used += 1.0;
        halo += exp(-14.0 * max(f, 0.0) / gH) * (gWhat == 2.0 ? 1.0 : 0.25);
        if (f < eps) {
            mode = 1;
            hp = p; hd = d;
            base = f; what = gWhat; trap = gTrap; id = gCross; bar = gBar;
            vec4 u = p - gV;
            corner = sqrt(max(shDot(u, u), 0.0)) / gH;
            // Two more directions square to the view, for the slope.
            vec4 a = abs(d.z) < 0.8 ? vec4(0.0, 0.0, 1.0, 0.0) : vec4(1.0, 0.0, 0.0, 0.0);
            a -= gKap * shDot(a, p) * p;
            a -= shDot(a, d) * d;
            e1 = a / sqrt(max(shDot(a, a), 1e-6));
            vec4 b = abs(d.y) < 0.8 ? vec4(0.0, 1.0, 0.0, 0.0) : vec4(1.0, 0.0, 0.0, 0.0);
            b -= gKap * shDot(b, p) * p;
            b -= shDot(b, d) * d;
            b -= shDot(b, e1) * e1;
            e2 = b / sqrt(max(shDot(b, b), 1e-6));
            continue;
        }
        if (t > FAR || i >= most) break;
        float s = min(f * 0.92, 0.85 * gH);
        shGo(p, d, s);
        t += s;
        // Keep the numbers on the space.
        if (gKap != 0.0) {
            p *= inversesqrt(max(gKap * shDot(p, p), 1e-6));
            d -= gKap * shDot(p, d) * p;
        }
        d *= inversesqrt(max(shDot(d, d), 1e-6));
    }
    bool hit = mode > 0;
    if (!hit) { bar = gBar; id = gCross; }
    // A knot is drawn by the three mirrors that meet in it, at its own size, so a near one is as rich as a far one.
    if (hit && what > 0.5 && what < 1.5) bar = vec4(bar.yzw * 2.3 / max(gKnot, 0.02), 1.4);
    vec3 lace = vec3(0.0), tiny = vec3(1e3);
    // Once at its own size, and for what is near once more, finer.
    for (int i = min(int(uLife), 0); i < 2; i++) {
        vec3 one = shInlay(i == 0 ? bar : bar * 3.4 + 0.5);
        if (i == 0) lace = one; else tiny = one;
    }
    float cells = t / gH;
    float seen = shSat(1.5 - px * cells * 14.0);
    float veins = exp(-mix(9.0, 21.0, k1) * lace.x) * seen * smoothstep(-0.1, 0.45, k1);
    float pools = mix(0.55, smoothstep(0.5, 0.0, lace.y), smoothstep(-0.1, 0.4, k1)) * seen;
    float close = hit ? smoothstep(1.9, 0.7, cells) * smoothstep(-0.1, 0.5, k1) : 0.0;
    veins = max(veins, 0.8 * close * exp(-12.0 * tiny.x));
    pools = mix(pools, smoothstep(0.55, 0.05, tiny.y), 0.65 * close);
    float hue = 0.075 * id;
    float note = mod(id * 7.0, 12.0);
    float chroma = sndChroma(note);
    float lit = chroma * chroma * (0.3 + 1.2 * k0);
    float wave = gWaveOn * exp(-1.2 * (id - gWave) * (id - gWave));
    vec3 fogc = mix(shInk(0.50), shInk(0.10), 0.5 + 0.5 * sin(2.0 * lace.z + uv.x + 0.2 * mt)) * (0.03 + 0.14 * pools) + shInk(0.85) * veins * 0.12;
    vec3 col = fogc;
    if (hit) {
        n = normalize(n + 1e-7);
        float ndv = clamp(-n.x, 0.0, 1.0);
        // Two lamps carried with the eye, one warm above and one cold below.
        float key = max(dot(n, normalize(vec3(-0.55, 0.65, 0.5))), 0.0);
        float cold = max(dot(n, normalize(vec3(-0.25, -0.7, -0.6))), 0.0);
        float spec = pow(max(dot(n, normalize(vec3(-1.35, 0.55, 0.45))), 0.0), 40.0);
        float fr = pow(1.0 - ndv, 3.0);
        float ao = 1.0 / (1.0 + 0.045 * used);
        vec3 a, b;
        vec3 glow = vec3(0.0);
        if (what < 0.5) {
            // Beams: stripes that wind along them.
            float st = abs(fract(bar.x * 6.0 + 1.2 * atan(bar.w, bar.z + 1e-4) - 0.15 * bt) - 0.5) * 2.0;
            a = shInk(hue + 0.02);
            b = shInk(hue + 0.76);
            float band = mix(0.4, smoothstep(0.45, 0.55, st), seen);
            a = mix(a, b, band);
            glow = mix(shInk(hue + 0.60), vec3(1.0, 0.92, 0.78), 0.5) * smoothstep(0.16, 0.0, abs(st - 0.5)) * (0.25 + 1.0 * hat + lit) * (0.25 + 0.75 * seen);
        } else if (what < 1.5) {
            float rings = abs(fract(4.0 * lace.z + length(bar.xyz) * 1.5 - 0.1 * bt) - 0.5) * 2.0;
            a = mix(shInk(hue + 0.45), shInk(hue + 0.12), pools);
            a = mix(a, shInk(hue + 0.80), smoothstep(0.55, 0.8, rings) * seen * smoothstep(-0.1, 0.4, k1));
            a *= 1.6;
            glow = shInk(hue + 0.30) * (0.12 + 0.9 * lit) * pools;
        } else if (what < 2.5) {
            a = mix(shInk(hue + 0.15 + 0.5 * trap), shInk(hue + 0.82), smoothstep(0.2, 0.7, trap));
            glow = mix(shInk(hue + 0.42), vec3(1.0, 0.86, 0.66), 0.35) * exp(-5.0 * trap) * (0.6 + 0.8 * mids + lit);
        } else {
            // Roses: glass and lead.
            float rings = abs(fract(length(bar.xy) * 5.0 + 0.6 * lace.z - 0.1 * bt) - 0.5) * 2.0;
            a = mix(shInk(hue + 0.50 + 0.2 * lace.z) * 0.22, shInk(hue + 0.88), smoothstep(0.55, 0.9, rings) * (0.35 + 0.65 * pools));
            glow = a * (0.10 + 0.7 * lit + 0.3 * bass) + mix(shInk(hue + 0.14), vec3(1.0, 0.9, 0.7), 0.4) * smoothstep(0.10, 0.0, abs(length(bar.xy) - gWin - 0.05 - 0.3 * gRose * (max(bar.y, 0.0) - 0.18))) * 0.45;
        }
        a *= mix(1.0, 0.30, (1.0 - pools) * (0.45 + 0.5 * k1));
        col = a * (0.06 + 0.85 * key * key + 0.08 * ndv) + shInk(hue + 0.55) * cold * cold * 0.30 + shInk(hue + 0.70) * fr * 0.30;
        col += mix(shInk(hue + 0.36), vec3(1.0, 0.95, 0.85), 0.4) * veins * (0.15 + 0.7 * k1) * (0.6 + 0.8 * k3);
        col += (0.6 + 0.4 * shInk(0.9)) * spec * 0.7;
        col = col * ao * 1.35 + glow;
        col += shInk(hue + 0.25) * wave * (0.35 + 0.8 * fr);
        col = mix(fogc, col, exp(-0.0125 * cells * cells));
    }
    col += shInk(0.18) * min(halo, 10.0) * 0.022 * (0.5 + 0.8 * bass);
    col += shInk(0.62) * smoothstep(0.55, 1.0, t / FAR) * 0.05 * (1.0 + uBackLayer);
    col *= 0.55 + 0.45 * clamp(uIntensity, 0.0, 2.0);
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.18), 0.0);
    col = 1.0 - exp(-1.75 * col);
    col = mix(col, col * col * (3.0 - 2.0 * col), 0.55);
    fragColor = vec4(grade(col), 1.0);
}
