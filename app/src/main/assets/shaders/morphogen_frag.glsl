#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_palette
//#include lib_scene_grade
//#include lib_neon

// Morphogen: growth that outruns its space: a sheet whose rim grows faster than its middle must buckle, wave upon wave.
//
// Fractal family: the buckling cascade of torn plastic, kale and orchid lips. The rim is too long for the place it has,
// so it folds into waves; the rims of the waves are too long as well, so they fold into waves two and a half times as
// fine, and so on, each generation standing square on the last and starting nearer to the rim.
//
// Its skin is laid in cells that halve toward the rim, each split again three by three, so the veins between them fork
// and fork. The rim itself is a thin line of light.
//
// The sheet winds without end round a stem, like a spiral stair, and inside a shaft whose wall is a second such sheet
// with its frill turned inward. The eye circles in the gap between the two frills.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       buckles the sheets harder
//   mids       cup the sheet into a flower and open it
//   treble     the finest frills
//   kick       a ring of lift runs from the stem outward
//   snare      throws the finer waves along the rim
//   spectrum   lights the sheet, lows at the root and highs at the rim
//   hats       glint on the rims
//   build      a finer generation of waves with each bar, from calm bells to torn, spiked kale
//   drop       the stem and its flowers are gone: we fall down the shaft, whose frills close to a throat of three lobes
//              that winds down like the inside of an orchid
//   section    the gaze turns, other colours
//
// ---- the six knobs ----------------------------------------------------------
//
//   0 PULSE    Swell         an even stair .. cups that open and close, and hard kicks
//   1 TEXTURE  Generations   one calm wave .. five generations of frill, and close growth lines
//   2 FLOW     Lean          the waves curl one way .. run straight out .. curl the other
//   3 TONE     Colour        turns all the hues
//   4 BUILD    Growth        a nearly flat stair .. a rim far too long for its place
//   5 SPACE    Storeys       turns packed close .. far apart
//
// Complexity (Morph) buckles more, Warp and Turbulence lean the waves over, Fractal adds a generation, Spawn widens the
// flowers, Front layer thickens the sheet, Back layer sets the shaft farther off.
//
// Written from scratch after papers on the buckling of growing sheets; no code was taken from any published shader.

#define MG_TAU 6.2831853
#define MG_STEPS 96
#define MG_GENS 5

vec3 gInk[12];
float gOn[MG_GENS];     // how far each generation of waves has grown
float gPhase[MG_GENS];
float gStart[MG_GENS];  // where between stem and rim it begins
float gShear;
float gCurl;            // how far the waves curl round on their way to the rim
vec2 gPitch;            // from turn to turn: the column, the shaft
vec4 gCup;              // how the column's sheet cups, and the shaft's; how far each has fallen
vec3 gRad;              // the column's rim; the shaft's rim and back
float gThin;
float gStem;
float gLean;
float gFrill;
vec3 gThroat;           // at the drop the shaft opens in three lobes that wind downward: how deep, their turn, their pitch
float gRing;
float gRingK;
float gTime;
// what mgMap() met
float gPart;            // 0 the column's sheet, 1 the shaft's, 2 the stem
float gU;               // 0 at the root of the sheet .. 1 at its rim
float gVein;            // the crests of the waves, which branch toward the rim
float gVeinGen;
float gCrest;
float gTurn;
float gSide;            // signed: above the nearest turn or below it
float gIn;              // how far inside the rim
float gFunnel;          // how the shaft narrows below the eye
float gEyeY;

vec3 mgInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** One endless winding sheet, buckled; wave upon wave, each laid square to the last. */
float mgMap(vec3 p, float fine) {
    float rho = length(p.xz);
    float way = atan(p.z, p.x);
    float best = rho - gStem * (1.0 + 0.18 * sin(5.0 * way + 3.0 * p.y));
    gPart = 2.0; gU = 0.0; gVein = 1.0; gVeinGen = 0.0; gCrest = 0.0; gTurn = 0.0; gSide = 0.0; gIn = 0.0;
    for (int s = 0; s < 2; s++) {
        float u = s == 0 ? rho / gRad.x : (gRad.z - rho) / (gRad.z - gRad.y);
        float over = s == 0 ? rho - gRad.x : gRad.y - rho;
        if (over - 0.45 > best || (s == 0 && gRad.x < 0.15)) continue;
        float period = s == 0 ? gPitch.x : gPitch.y;
        float hand = s == 0 ? 1.0 : -1.0;
        float y = p.y - (s == 0 ? gCup.z : gCup.w);
        float on_ = (rho - gRing) * 1.6;
        float z = y - hand * period * way / MG_TAU - (s == 0 ? gCup.x : gCup.y) * u * u - gRingK * exp(-on_ * on_);
        float tilt = 2.0 * (s == 0 ? gCup.x / gRad.x : gCup.y / (gRad.z - gRad.y)) * u;
        tilt = inversesqrt(1.0 + tilt * tilt);
        z *= tilt;
        period *= tilt;
        float n = 3.0;
        float vein = 1.0, vg = 0.0, crest = 0.0;
        for (int g = 0; g < MG_GENS; g++) {
            float grown = gOn[g] * smoothstep(gStart[g], gStart[g] + 0.95 * (1.0 - gStart[g]), u);
            float size = rho / n;
            grown *= clamp(size / (fine * 1.6) - 1.0, 0.0, 1.0);
            if (grown < 0.003) break;
            // The waves lean over as they grow.
            float a = n * way + gPhase[g] * hand + gShear * y + (2.0 * float(g) + gCurl) * u;
            float lean = gLean * cos(a);
            a += gLean * sin(a);
            float sn = sin(a), c = cos(a) * grown * (1.0 + lean);
            z -= size * grown * sn;
            float flat_ = inversesqrt(1.0 + c * c);
            z *= flat_;
            period *= flat_;
            // Where two slopes meet, a vein.
            float v = abs(cos(a)) * size / max(0.018 * float(MG_GENS - g) * grown, 1e-3);
            if (v < vein && sn > 0.0) { vein = v; vg = float(g); }
            crest += sn * grown * (g == 0 ? 0.6 : 0.4);
            n = floor(2.45 * n + 0.5);
        }
        if (s == 1) {
            float choke = gFunnel * clamp(gEyeY - p.y, 0.0, 7.5);
            over += gThroat.x * (1.0 - choke / gRad.y) * sin(3.0 * way + gThroat.y + gThroat.z * p.y) * exp(-0.5 * max(rho - gRad.y, 0.0)) - choke;
            u = max(1.0 + over / (gRad.z - gRad.y), 0.0);
        }
        // Each crest reaches farther out than each hollow, so the rim is a frill from above as from the side.
        float reach = gFrill * crest * (s == 0 ? gRad.x : 1.6);
        over -= reach;
        u -= reach * u / (s == 0 ? gRad.x : gRad.z - gRad.y);
        float k = floor(z / period + 0.5);
        z -= k * period;
        float d = length(vec2(z, max(over, 0.0))) - gThin - 0.35 * fine;
        if (d < best) { best = d; gPart = float(s); gU = u; gVein = vein; gVeinGen = vg; gCrest = crest; gTurn = k; gSide = z; gIn = -over; }
    }
    return best * 0.55;
}

vec3 mgFlow(vec3 w) {
    for (int i = 0; i < 3; i++) w += 0.55 * sin(w.yzx * (1.4 + 0.45 * float(i)) + vec3(0.0, 1.9, 4.0) + (i == 1 ? -0.13 : 0.17) * gTime);
    float v = w.x + 0.8 * w.y - 0.7 * w.z;
    float e = 0.5 + 0.5 * sin(MG_TAU * v);
    return mgInk(0.50 + 0.10 * v) * (0.05 + 0.40 * e * e) + mgInk(0.12 + 0.10 * v) * 0.45 * smoothstep(0.86, 1.0, e);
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
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pulse = 2.0 * k0;
    gTime = clock.x + 0.6 * clock.y;

    float tone = 0.8 * (k3 - 0.5) + 0.30 + 0.16 * cos(1.0 + 2.2 * sect + 0.45 * climb + 0.035 * clock.y + 0.5 * SND_CHORD_HUE);
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.15 * sin(MG_TAU * x) + 0.42 * smoothstep(0.30, 0.45, x) * smoothstep(0.82, 0.66, x);
        vec3 c = 0.5 + 0.5 * cos(MG_TAU * (vec3(0.0, 0.32, 0.65) + t));
        c = neonPal(mix(c, c * c * 1.35, 0.65), t);
        gInk[i] = mix(vec3(dot(c, vec3(0.3, 0.5, 0.2))), c, 0.88);
    }

    // Growth: a generation of waves more with every bar of the build.
    float grow = 3.7 + 0.4 * sin(0.4 * clock.x) + 0.55 * climb + 2.0 * drop + 4.6 * (k1 - 0.5) + clamp(uFractal, 0.0, 1.0);
    float buckle = mix(0.22, 1.25, k4) * (0.88 + 0.35 * pulse * (bass - 0.4)) * (1.0 + 0.4 * neonForm());
    for (int g = 0; g < MG_GENS; g++) {
        float x = float(g);
        gOn[g] = buckle * clamp(grow - x, 0.0, 1.0) * (g == 0 ? 1.0 - 0.45 * smoothstep(0.0, 3.0, climb) : 1.0) * (g > 1 ? 0.52 + 0.30 * treb : 0.92);
        gStart[g] = 1.0 - pow(0.70, x + 0.1);
        gPhase[g] = (g % 2 == 0 ? 0.55 : -0.7) * (1.0 + 0.5 * x) * (clock.x * 0.6 + 0.3 * clock.y) + 1.7 * x + 0.8 * snare * x;
    }
    gShear = 0.35 * sin(0.17 * clock.x) + 1.6 * (k2 - 0.5) + 0.5 * neonFlow() + 0.6 * neonChaos();
    gCurl = 7.0 * (k2 - 0.5);
    gRad = vec3((1.75 + 0.5 * clamp(uSpawn, 0.0, 1.0)) * (1.0 - drop), mix(3.7, 1.75, drop) * (1.0 + 0.2 * uBackLayer), mix(7.0, 5.5, drop));
    gPitch = mix(vec2(1.15, 1.7), vec2(1.15, 0.78), drop) * mix(0.7, 1.35, k5);
    float fall = 0.35 * clock.x + 0.2 * clock.y + 1.2 * drop;
    gCup = vec4((0.6 * sin(0.33 * clock.y + 0.5) + 0.35 * mids) * mix(0.4, 1.6, k0) + 0.7 * max(k0 - 0.5, 0.0), 0.8 * sin(0.25 * clock.x + 2.0), -fall, 0.6 * fall);
    gLean = 0.22;
    gFrill = 0.13 + 0.05 * drop;
    gThroat = vec3(0.62 * drop, 0.35 * clock.x + 0.2 * clock.y, 0.85);
    gStem = 0.07 * (1.0 - smoothstep(0.0, 0.6, drop)) - 0.4 * drop;
    gThin = 0.0022 * (1.0 + 1.5 * uFrontLayer * (uFrontLayer < 0.0 ? 0.5 : 1.0));
    gRing = 5.0 * (1.0 - sqrt(kick));
    gRingK = 0.18 * pulse * smoothstep(0.02, 0.35, kick) * smoothstep(5.0, 3.5, gRing);

    float round_ = 0.22 * clock.x + 0.12 * clock.y + 0.8 * sect;
    float far = mix(3.0, 0.75, drop);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    vec3 ro = vec3(far * cos(round_), 0.9 * sin(0.29 * clock.x), far * sin(round_));
    vec3 inward = vec3(-cos(round_), 0.0, -sin(round_));
    float pit = mix(0.55 * sin(0.31 * clock.x + 1.2), -0.80 + 0.20 * sin(0.5 * clock.y + 2.0 * sect), drop);
    float yaw = 0.35 * sin(0.21 * clock.y);
    vec3 side = vec3(-inward.z, 0.0, inward.x);
    vec3 fw = normalize((inward * cos(yaw) + side * sin(yaw)) * cos(pit) + vec3(0.0, sin(pit), 0.0));
    float bank = 0.3 * sin(0.23 * clock.x);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = mix(1.0, 0.8, drop) * mix(0.8, 1.0, narrow);
    vec2 q = mat2(cos(bank), sin(bank), -sin(bank), cos(bank)) * uv;
    vec3 rd = normalize(q.x * rt + q.y * up + focal * fw);
    float px = 1.2 / (uResolution.y * focal);
    gFunnel = 0.17 * drop;
    gEyeY = ro.y;

    float t = 0.05;
    bool hit = false;
    int tap = 0;
    bool crossed = false;
    vec4 was = vec4(-1.0, 0.0, 0.0, 0.0);   // the last sample: which sheet, which turn, which side, and the step from it
    float edge_ = 0.0;
    int used = 0;
    vec3 nor = vec3(0.0);
    vec4 met = vec4(2.0, 0.0, 0.0, 0.0);
    vec2 met2 = vec2(0.0);
    vec3 glow = vec3(0.0);
    int most = int(clamp(uSteps * 0.95, 40.0, float(MG_STEPS)));
    for (int i = min(int(uLife), 0); i < MG_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = mgMap(ro + rd * t + o * max(0.8 * px * t, 0.0015), px * t);
        d = max(d, hit ? -1.0 : 0.25 - t);
        if (hit) {
            nor += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        // Steep folds outrun the step: where the side has changed, go back to the sheet itself.
        if (!crossed && gPart < 1.5 && was.x == gPart && was.y == gTurn && was.z * gSide < 0.0 && gIn > 0.0) {
            t -= was.w * abs(gSide) / (abs(gSide) + abs(was.z));
            crossed = true;
            continue;
        }
        if (crossed || d < px * t || i >= most || t > 14.0) {
            hit = true;
            met = vec4(gPart, gU, gVein, gCrest);
            met2 = vec2(gVeinGen, gTurn);
            edge_ = max(gIn, 0.0);
            continue;
        }
        // Light gathers along the rims.
        glow += mgInk(0.08 + 0.1 * gTurn) * smoothstep(0.90, 1.0, gU) * 0.004 / (0.01 + d * d * 4.0) * min(d * 8.0, 1.0);
        was = vec4(gPart, gTurn, gSide, d);
        t += d;
    }
    nor = normalize(nor + 1e-6);
    if (dot(nor, rd) > 0.0) nor = -nor;
    vec3 p = ro + rd * t;
    float rho = length(p.xz);
    vec3 look = reflect(rd, nor);
    vec3 flow = mgFlow(look * 1.1 + 0.2 * p);
    float u = met.y;
    float lamp = sndSpectrum(clamp(0.05 + 0.75 * u, 0.02, 0.9)) * live;
    vec3 toMid = -vec3(p.x, 0.0, p.z) / max(rho, 1e-3);
    float ndv = clamp(-dot(nor, rd), 0.0, 1.0);
    float fr = pow(1.0 - ndv, 3.0);
    float key = max(dot(nor, normalize(up * 0.8 + rt * 0.5 - 0.5 * fw)), 0.0);
    float back = sqr(max(dot(rd, -toMid), 0.0)) * 0.5 + 0.5 * abs(dot(nor, toMid));
    float hue = met.x * 0.12 + (0.06 + 0.07 * drop) * met2.y;
    // Zones of colour are laid down at the root and wander out to the rim, bent by every wave.
    float zone = 1.6 * u + 0.16 * met.w - 0.22 * gTime * 0.5;
    float zi = floor(zone), zf = smoothstep(0.55, 1.0, fract(zone));
    vec3 base = mix(mgInk(0.56 + hue + 0.31 * zi), mgInk(0.56 + hue + 0.31 * (zi + 1.0)), zf);
    vec3 film = mgInk(0.30 + 0.5 * ndv + 0.25 * u + hue);
    base = mix(base, base * film * 2.0, 0.4);
    vec3 col = base * (0.05 + 0.40 * key + 0.50 * back / (0.4 + 0.25 * rho)) + flow * (0.06 + 0.9 * fr);
    // Growth lines across, veins along.
    float g_ = (u + 0.03 * met.w) * mix(6.0, 40.0, k1);
    float wide = clamp(fwidth(g_), 0.0, 1.0);
    float ln = smoothstep(0.80 - wide, 0.95, abs(fract(g_) - 0.5) * 2.0) * smoothstep(0.5, 0.15, wide);
    col += film * ln * (0.05 + 0.25 * lamp);
    col += mgInk(0.30 + hue) * smoothstep(1.0, 0.2, met.z) * (0.15 + 0.9 * lamp) / (1.0 + 0.4 * met2.x);
    // The skin is laid in cells that halve toward the rim, row on row, so every wall between two cells forks.
    float foot = px * t;
    float row = -log2(max(1.12 - 1.04 * u, 0.02)) + 0.06 * met.w;
    float rn = floor(row), rf = row - rn;
    float around = (met.x < 0.5 ? 11.0 : 17.0) * exp2(rn);
    float cell = MG_TAU * max(rho, 0.05) / around;
    float turnAt = atan(p.z, p.x) / MG_TAU * around + 0.5 * rn + 0.13 * sin(MG_TAU * rf + 2.0 * rn);
    float size = 1.0;
    for (int g = 0; g < 2; g++) {
        // Cells, and in each of them three by three small ones.
        vec2 w = 0.5 - abs(fract(vec2(turnAt, rf) * size) - 0.5);
        float wall = w.x * w.y / (w.x + w.y + 0.02);            // rounded corners
        float seen = smoothstep(4.0, 12.0, cell / size / foot) * (g == 0 ? 1.0 : 0.55);
        float vein = smoothstep(0.035 + 1.3 * foot * size / cell, 0.0, wall) * seen;
        col *= mix(1.0, 0.62 + 2.2 * wall, seen);
        col += mgInk(0.34 + hue + 0.07 * rn + 0.2 * float(g)) * vein * (0.13 + 0.55 * lamp);
        size = 3.0;
    }
    // The rim is a thin line of light, and light falls inward from it.
    float line = smoothstep(2.4 * foot + 0.001, 0.7 * foot, edge_);
    col += mgInk(0.06 + hue) * (line * (1.0 + 1.2 * lamp + 0.9 * hat) + (0.34 + 0.4 * lamp) * exp(-13.0 * edge_));
    col += mgInk(0.90 + hue) * 0.16 * exp(-4.0 * edge_);
    if (met.x > 1.5) col = mgInk(0.30) * (0.5 + 0.6 * ndv) + flow;
    col *= clamp(1.3 - float(used) / 80.0, 0.25, 1.0);
    float mist = 1.0 - exp(-0.014 * t * t);
    col = mix(col, mgFlow(rd * 1.4) * 0.6, mist);
    col += glow * 0.38;
    // Far down the shaft it is light.
    col += mgInk(0.12) * drop * smoothstep(0.2, 1.0, -rd.y) * smoothstep(3.0, 9.0, t) * 0.5;
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col *= mix(0.72, 1.0, smoothstep(0.05, 0.55, max(col.r, max(col.g, col.b))));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.25 * neonGlow()), 1.0);
}
