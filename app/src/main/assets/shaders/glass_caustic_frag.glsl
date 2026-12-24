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
#define GLASS_ENVS (GLASS_ENV_BIT_FRACTAL)
//#include lib_glass

// Glass Caustic: light folded until it stands by itself.
//
// Fractal family: the deltoid map z -> z^2 - 2 k conj(z) + c, the lens whose caustic is the three-cusped star, sent through
// itself again and again: where each lens folds the light there is a sheet, and in the folds of the sheet, sheets.
//
// Light falls through water and where it folds over itself it burns. Here the folds are not lines on the sea floor, they
// stand up: a tower of sheets of solid light from the floor to the surface, waisted to a point and spreading again (the
// elliptic umbilic), three-cusped however it is cut, every sheet folded into smaller ones. Below lies the floor with its
// net of light, above the skin of the water with the same net seen from beneath. On the drop the star unfolds: the map is
// the shadow of an endless pavement of triangles, and the tower opens out into that, a hall of light without walls, its
// pillars flaring into vaults and we going down the nave.
//
// ---- audio ------------------------------------------------------------------
//
//   bass     swells the lanterns of the tower; in the hall, the pillars
//   kick     a ring of light runs up the sheets, and a wave out over the floor
//   snare    strikes the lens: all folds shiver out of true and ring back
//   mids     bend the lens, so the folds inside the folds change places
//   hats     burn in the cusps
//   notes    twelve heights of the tower, each lit by its own note
//   treble   fine rays combed into the sheets
//   build    a stage a bar: the tower is wrung, the lens is laid through itself once more, the waists rise and close, the
//            sheets fan apart; and on round for as long as the build lasts
//   drop     the star unfolds into the hall
//   bars     every bar the eye takes a step round and the tower a turn
//
// ---- the six knobs ----------------------------------------------------------
//
//   0 PULSE    Struck light   how hard kick, snare and bass strike the sheets
//   1 TEXTURE  Folds          two bare sheets .. folds in the folds of the folds
//   2 FLOW     Wringing       hanging straight .. wrung like a cloth
//   3 TONE     Dispersion     one colour of light .. split through the whole rainbow
//   4 BUILD    Lens bend      the pure star .. bent till it breaks into three-armed curls
//   5 SPACE    Depth          far off, the whole tower .. in between the sheets
//
// Complexity (uMorph) and Fractal lay the lens through itself again; Chaos (uWarp, uTurbulence) roughens the water; Energy
// (uIntensity) scales the reactions; Spawn sets more swallowtails swimming, Front layer swells them, Back layer deepens the
// net on floor and surface, Life sets small worlds of the same in the air. No clock runs without sound.
//
// The map and its caustic are public mathematics; the code is this file's own. Cost: at most 84 steps of at most 6 lenses.

#define CS_STEPS 84
#define CS_TAILS 5
#define CS_PI 3.14159265

float gKick;
float gSnare;
float gHat;
float gBass;
float gMid;
float gTreb;
float gBars;
float gClimb;
float gDrop;
float gPulse;
float gHue;
float gChaos;
float gStirA;
float gStirB;
float gPx;
float gRainbow;

float gPitch;      // lanterns up the tower
float gRise;       // how far they have risen
float gWide;       // how wide a lantern is
float gWaist;      // and how narrow its waist
float gTwist;
float gSpin;
float gOpen;       // how far the star has unfolded into the pavement
float gHall;       // the pavement's size
vec3 gLens;        // the lens: its strength, how that goes with height, at what rate
vec4 gShift;       // what is added: how much, how it turns with height, its angle, its steady part
float gLenses;     // how many times through
vec4 gTail[CS_TAILS];   // the swallowtails: where, one over how large
vec4 gTurn[CS_TAILS];   // how they are turned: yaw, and roll
float gMany;
float gMeets;      // how many of them, from the last, this ray comes near

// what the last map() found
vec3 gN;
vec2 gZ;
float gSheet;      // which lens folded this
float gNext;       // how far the next sheet is

vec3 gRamp[12];

/** The palette once round, deepened: read from here, so that the palette itself is written out once. */
void inkSetup() {
    for (int i = min(int(uLife), 0); i < 12; i++) {
        vec3 c = clamp(pal(gHue + gRainbow * (float(i) < 6.5 ? float(i) : float(i) - 12.0) / 12.0), 0.0, 1.0);
        gRamp[i] = c * c * (1.15 - 0.15 * c) + 0.012;
    }
}

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gRamp[0], gRamp[1], gRamp[2], gRamp[3]) * a + mat4x3(gRamp[4], gRamp[5], gRamp[6], gRamp[7]) * b + mat4x3(gRamp[8], gRamp[9], gRamp[10], gRamp[11]) * c;
}

vec2 mul(vec2 a, vec2 b) {
    return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x);
}

/**
 * How far p is from the nearest sheet. Place goes to a point z of the star, with how z changes along x, height and depth
 * carried along through every step, so the way out of a sheet comes out exact and nothing has to be asked twice.
 */
float map(vec3 p) {
    float ph = p.y * gPitch - gRise;
    float a = gWide * (gWaist + (1.0 - gWaist) * (0.5 - 0.5 * cos(ph)));
    float ah = gWide * (1.0 - gWaist) * 0.5 * sin(ph) * gPitch * (1.0 - gOpen);
    a = mix(a, gHall, gOpen);
    float s = 1.0 / a;
    float at = gTwist * p.y + gSpin;
    float c = cos(at) * s;
    float n = sin(at) * s;
    vec2 sway = 0.13 * (1.0 - gOpen) * vec2(sin(1.1 * p.y + 0.3 * gStirA), cos(0.9 * p.y - 0.23 * gStirA));
    vec2 o = p.xz - sway;
    vec2 q = vec2(c * o.x - n * o.y, n * o.x + c * o.y);
    vec2 qx = vec2(c, n);
    vec2 qz = vec2(-n, c);
    vec2 qh = -ah * s * q + gTwist * vec2(-q.y, q.x);

    // The star is the pavement's shadow: three waves at a third of a turn. Near a triangle's middle it is a plain copy.
    // While nothing has unfolded it is the copy alone, a quarter turn on, and the waves are left out.
    vec2 z = vec2(-q.y, q.x);
    vec2 zx = vec2(-qx.y, qx.x);
    vec2 zh = vec2(-qh.y, qh.x);
    vec2 zz = vec2(-qz.y, qz.x);
    if (gOpen > 0.0) z = zx = zh = zz = vec2(0.0);
    for (int j = min(int(uLife), 0); j < 3; j++) {
        if (gOpen <= 0.0) break;
        vec2 k = j == 0 ? vec2(1.0, 0.0) : vec2(-0.5, j == 1 ? 0.8660254 : -0.8660254);
        float u = dot(k, q) * 0.6666667;
        float cu = cos(u);
        float su = sin(u);
        z += mul(k, vec2((cu - 1.0) * gOpen, mix(u, su, gOpen)));
        vec2 e = mul(k, vec2(-su * gOpen, mix(1.0, cu, gOpen))) * 0.6666667;
        zx += e * dot(k, qx);
        zh += e * dot(k, qh);
        zz += e * dot(k, qz);
    }

    // The lens there: how strong, how it goes on changing with height.
    float w = gLens.z * p.y + 0.21 * gStirA;
    float lam = gLens.x + gLens.y * sin(w);
    float lamh = gLens.y * cos(w) * gLens.z;
    float hall = smoothstep(-1.1, 1.5, p.y);
    lam = mix(lam, 0.34 + 2.5 * hall * hall, gOpen);
    lamh = mix(lamh, 5.0 * hall * 0.4, gOpen);
    float g = gShift.y * p.y + gShift.z;
    vec2 add = gShift.x * vec2(cos(g), sin(g)) + vec2(gShift.w, 0.0);
    vec2 addh = gShift.x * gShift.y * vec2(-sin(g), cos(g));

    float best = 1e3;
    gNext = 1e3;
    gSheet = 0.0;
    for (int i = min(int(uLife), 0); i < 6; i++) {
        if (float(i) >= gLenses) break;
        float m = max(length(z), 1e-4);
        vec3 grad = vec3(dot(z, zx), dot(z, zh), dot(z, zz)) / m;
        if (i == 0 && m > 4.6) {
            best = (m - 4.3) / length(grad);
            break;
        }
        if (m > 5.0) break;
        // The lens folds the light where |z| is its strength.
        grad.y -= lamh;
        float l = max(length(grad), 1e-3);
        float d = abs(m - lam) / l;
        if (d < best) {
            gNext = best;
            best = d;
            gN = grad / l;
            gZ = z / m;
            gSheet = float(i);
        } else {
            gNext = min(gNext, d);
        }
        // Through the lens.
        zx = 2.0 * (mul(z, zx) - lam * vec2(zx.x, -zx.y));
        zz = 2.0 * (mul(z, zz) - lam * vec2(zz.x, -zz.y));
        zh = 2.0 * (mul(z, zh) - lam * vec2(zh.x, -zh.y) - lamh * vec2(z.x, -z.y)) + addh;
        z = mul(z, z) - 2.0 * lam * vec2(z.x, -z.y) + add;
    }
    // The swallowtails: where x^4 + a x^2 + b x + c has two roots in one. Two cusps, and the sheet passing through itself.
    for (int j = min(int(uLife), 0); j < CS_TAILS; j++) {
        if (float(j) >= gMeets) break;
        vec4 e = gTurn[j];
        vec3 l = p - gTail[j].xyz;
        float big = 1.0 / gTail[j].w;
        float r = length(l) * gTail[j].w;
        if (r > 1.0) {
            best = min(best, (r - 0.97) * big);
            continue;
        }
        l.xz = vec2(e.x * l.x - e.y * l.z, e.y * l.x + e.x * l.z);
        l.xy = vec2(e.z * l.x - e.w * l.y, e.w * l.x + e.z * l.y);
        vec3 v = vec3(l.y * gTail[j].w * 1.30 - 0.75, l.x * gTail[j].w * 1.05, l.z * gTail[j].w * 0.60 + 0.03);
        float aa = v.x * v.x;
        float bb = v.y * v.y;
        float disc = 16.0 * aa * aa * v.z - 4.0 * aa * v.x * bb - 128.0 * aa * v.z * v.z + 144.0 * v.x * bb * v.z - 27.0 * bb * bb + 256.0 * v.z * v.z * v.z;
        vec3 u = vec3(64.0 * aa * v.x * v.z - 12.0 * aa * bb - 256.0 * v.x * v.z * v.z + 144.0 * bb * v.z,
            v.y * (-8.0 * aa * v.x + 288.0 * v.x * v.z - 108.0 * bb),
            16.0 * aa * aa - 256.0 * aa * v.z + 144.0 * v.x * bb + 768.0 * v.z * v.z);
        u = vec3(u.y * 1.05, u.x * 1.30, u.z * 0.60);
        float slope = length(u) + 1e-4;
        float d = 0.8 * big * abs(disc) / sqrt(slope * slope + 2.5 * abs(disc));
        if (d < best) {
            gNext = 1.0;
            best = d;
            u /= slope;
            u.xy = vec2(e.z * u.x + e.w * u.y, e.z * u.y - e.w * u.x);
            u.xz = vec2(e.x * u.x + e.y * u.z, e.x * u.z - e.y * u.x);
            gN = u;
            // Which point of the curve it is: the double root itself.
            gZ = vec2(r, 2.2 * v.y / (abs(v.x) + 0.35) + 1.3 * v.x);
            gSheet = 8.0 + float(j);
        }
    }
    return best;
}

/** The net of light on the floor and on the skin of the water: waves on waves, and where they focus. */
vec3 net(vec2 x, float px, float far) {
    vec3 hess = vec3(0.0);
    float k = 1.25;
    float g = 0.62 + 0.10 * gChaos + 0.25 * uBackLayer;
    vec2 dir = vec2(0.8, 0.6);
    for (int i = min(int(uLife), 0); i < 6; i++) {
        float f = dot(dir, x) * k + (0.55 + 0.21 * float(i)) * gStirA * (i % 2 == 0 ? 1.0 : -1.0) + 2.4 * float(i);
        float on = g * (1.0 - smoothstep(0.15, 0.6, px * k));
        hess += on * sin(f) * vec3(dir.x * dir.x, dir.x * dir.y, dir.y * dir.y);
        x += dir * on * cos(f) / k;
        dir = mat2(-0.7374, 0.6755, -0.6755, -0.7374) * dir;
        k *= 1.55;
        g *= 0.90;
    }
    vec3 reach = 1.0 + vec3(-0.07, 0.0, 0.07) * (0.3 + 1.4 * gRainbow);
    vec3 det = abs((1.0 + reach * hess.x) * (1.0 + reach * hess.z) - reach * reach * hess.y * hess.y);
    vec3 lit = 0.055 / (0.035 + det * det + 0.12 * det);
    vec3 c = ink(0.30 + 0.12 * hess.x + 0.10 * hess.z);
    return c * (0.05 + 0.10 * (hess.x + hess.z + 1.0)) * far + lit * mix(vec3(0.6), 2.2 * ink(0.5 + 0.22 * hess.z - 0.1 * hess.x), 0.85) * far * 0.62;
}

void main() {
    vec2 uv = growBirths2(view());
    glassSetup();
    float k0 = gGlassIn.pulse;
    float k1 = gGlassIn.texture;
    float k2 = gGlassIn.flow;
    float k3 = gGlassIn.tone;
    float k4 = gGlassIn.build;
    float k5 = gGlassIn.space;
    float en = min(glassEnergy(), 1.5);
    gPulse = 2.0 * k0 * (0.4 + 1.2 * k0);
    gKick = clamp(sndShaped(SND_KICK_ENV) * en, 0.0, 1.0);
    gSnare = clamp(sndShaped(SND_SNARE_ENV) * en, 0.0, 1.0);
    gHat = clamp(sndShaped(SND_HAT_ENV) * en, 0.0, 1.0);
    gBass = clamp(sndLevel(SND_BASS_ATT) * en, 0.0, 1.3);
    gMid = clamp(sndLevel(SND_MID_ATT) * en, 0.0, 1.3);
    gTreb = clamp(sndLevel(SND_TREBLE_ATT) * en, 0.0, 1.2);
    gChaos = min(glassChaos(), 2.0);

    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float ease = smoothstep(0.0, 0.42, phase);
    float state = floor(SND_SECTION_STATE + 0.5);
    float in_ = SND_SECTION_BARS + phase;
    gBars = SND_BAR_COUNT + ease;
    gClimb = SND_CLIMB;
    gDrop = SND_IN_DROP;
    float c1 = clamp(gClimb, 0.0, 1.0);
    float c2 = clamp(gClimb - 1.0, 0.0, 1.0);
    float c3 = clamp(gClimb - 2.0, 0.0, 1.0);
    float c4 = clamp(gClimb - 3.0, 0.0, 1.0);
    float more = max(gClimb - 4.0, 0.0);

    gStirA = uSoundTimeSped.x * 0.9 + 0.5 * uSoundTimeSped.y;
    gStirB = uSoundTimeSped.y * 0.8 + 0.3 * uSoundTimeSped.z;
    gHue = 0.012 * uSoundTimeSped.y + 0.07 * gBars + 0.23 * SND_SECTION_GLIDE + 0.35 * gDrop;
    gRainbow = mix(0.16, 1.0, min(1.25 * k3, 1.0)) + 0.10 * gDrop * k3;
    inkSetup();

    // ---- the tower, the lens
    gPitch = 2.35;
    gRise = 0.30 * gStirA + 0.9 * gBars * k2 + 1.2 * c3 + 1.1 * more;
    gWide = (0.40 + 0.05 * gBass * gPulse) * (1.0 + 0.25 * c4);
    gWaist = mix(0.16, 0.05, c3);
    float screw = 2.0 * k2;
    gTwist = (0.55 * sin(0.8 * gBars + 0.6) + 1.25 * c1 + 0.8 * c4) * screw * (1.0 - gDrop) + 0.22 * gDrop * (k2 - 0.5);
    gSpin = 0.35 * gBars + 0.07 * gStirB;
    gOpen = gDrop;
    gHall = 0.30 * (1.0 + 0.06 * gBass * gPulse);
    float bend = k4 * (0.6 + 0.8 * k4);
    gLens = vec3(1.0 + 0.10 * sin(0.9 * gBars), 0.24 * (0.5 + bend) + 0.12 * c4, 1.4);
    gShift = vec4(0.62 * bend * (0.55 + 0.45 * sin(1.3 * gBars + 0.5) * (1.0 - 0.6 * k4) + 0.45 * k4 * k4) + 0.20 * gSnare * gPulse, 1.1 + 0.6 * c1, 0.5 * gBars + 0.35 * gStirB, 0.10 * gMid);
    gShift.x *= 1.0 - 0.25 * gDrop;
    gLenses = clamp(1.6 + 3.2 * k1 + 1.0 * glassComplexity() + 0.8 * clamp(uFractal, 0.0, 1.0) + 1.0 * c2 * (1.0 - c4) - 0.8 * gDrop, 1.5, uSteps < 70.0 ? 4.0 : 6.0);

    // ---- the swallowtails
    gMany = 2.0 + 3.0 * clamp(uSpawn, 0.0, 1.0);
    for (int j = min(int(uLife), 0); j < CS_TAILS; j++) {
        float f = float(j);
        float a = 2.4 * f + 0.55 * gBars + 0.09 * gStirB;
        float big = (0.74 + 0.18 * sin(1.7 * f + 0.8 * gBars) + 0.10 * gBass * gPulse) * (1.0 + 0.4 * uFrontLayer) * clamp(gMany - f, 0.05, 1.0);
        vec3 c = vec3(sin(a) * 1.75, 0.55 * sin(1.3 * a + f), cos(a) * 1.75);
        gTail[j] = vec4(c * mix(1.0, 0.75, gDrop), (1.0 + 0.5 * gDrop) / big);
        float y = a * 0.7 + 0.4 * sin(0.21 * gStirA + f);
        float b = 0.9 * sin(0.5 * a + 0.13 * gStirA) + 0.35 * gSnare * gPulse;
        gTurn[j] = vec4(cos(y), sin(y), cos(b), sin(b));
    }

    // ---- the eye
    float narrow = min(uSceneView.x, 1.0);
    float dist = (2.55 + 0.75 * sin(1.9 * gBars + 0.3) - 0.3 * c2) * exp2(1.5 * (0.5 - k5)) * (1.0 - 0.25 * uCamDolly);
    dist /= mix(0.70, 1.0, smoothstep(0.45, 1.0, narrow));
    float yaw = 0.42 * gBars + 0.05 * gStirB;
    vec3 ro = vec3(sin(yaw), 0.0, -cos(yaw)) * dist;
    ro.y = 0.75 * sin(1.1 * gBars + 0.9);
    vec3 ta = vec3(0.35 * sin(2.1 * gBars) * cos(yaw), -0.35 * ro.y + 0.3 * sin(1.6 * gBars), 0.35 * sin(2.1 * gBars) * sin(yaw));
    // In the hall: down the nave.
    float go = 0.75 * in_ + 0.45 * ease;
    float way = 0.5236;
    vec3 nave = vec3(sin(way), 0.0, cos(way));
    vec3 roH = nave * go * 1.4 + vec3(0.25 * sin(gBars), -0.25 + 0.30 * sin(1.2 * gBars), 0.25 * cos(gBars));
    for (int j = min(int(uLife), 0); j < CS_TAILS; j++) gTail[j].xyz += (roH + nave * 3.6) * gDrop - normalize(ro) * vec3(1.0, 0.0, 1.0) * (0.9 - 0.9 * gDrop);
    ro = mix(ro, roH, gDrop);
    ta = mix(ta, roH + nave * 2.0 + vec3(nave.z, 0.0, -nave.x) * (0.85 + 0.45 * sin(0.9 * gBars)) + vec3(0.0, 0.25 + 0.4 * sin(0.7 * gBars), 0.0), gDrop);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float bank = 0.42 * sin(1.3 * gBars + 0.2) * (1.0 - 0.6 * gDrop);
    vec3 r1 = cos(bank) * rt + sin(bank) * up;
    up = cos(bank) * up - sin(bank) * rt;
    rt = r1;
    vec3 lens = uCamBasis * vec3(uv, uCamFocal * mix(1.0, 0.66, gDrop));
    vec3 rd = normalize(rt * lens.x + up * lens.y + fw * lens.z);
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));

    // ---- floor and surface
    float floorY = mix(-1.75, -1.10, gDrop);
    float roofY = mix(1.95, 1.55, gDrop);
    float end = ((rd.y < 0.0 ? floorY : roofY) - ro.y) / (abs(rd.y) < 1e-3 ? (rd.y < 0.0 ? -1e-3 : 1e-3) : rd.y);
    float reach = min(end, mix(dist + 3.0, 15.0, gDrop));

    // ---- through the sheets
    gMeets = 0.0;
    for (int j = 0; j < CS_TAILS; j++) {
        if (float(j) >= gMany) break;
        vec3 q = gTail[j].xyz - ro;
        q -= rd * max(dot(q, rd), 0.0);
        if (length(q) < 1.0 / gTail[j].w + 0.22) gMeets = float(j + 1);
    }
    vec3 col = vec3(0.0);
    float thru = 1.0;
    float t = max(dist - 2.9, 0.02) * (1.0 - gDrop) + 0.02 + 0.5 * gDrop;
    float ringAt = mix(-2.0, 2.4, 1.0 - gKick);
    float whole = floor(gLenses);
    float glow = 0.0;
    int hits = 0;
    for (int i = min(int(uLife), 0); i < CS_STEPS; i++) {
        if (t > reach || thru < 0.04 || hits > 13 || float(i) > uSteps) break;
        vec3 x = ro + rd * t;
        gPx = px * t;
        float d = map(x);
        float eps = 0.0010 + 0.6 * gPx;
        if (d > eps) {
            float s = min(d * 0.56, 0.4);
            glow += thru * s * exp2(-d * 22.0);
            t += max(s, eps);
            continue;
        }
        hits++;
        float nd = abs(dot(gN, rd));
        float graze = 1.0 - nd;
        bool tail = gSheet > 7.0;
        float an = tail ? 1.1 * gZ.y : atan(gZ.y, gZ.x);
        float id = gSheet;
        // The cusps of a sheet are where three times its angle comes round: there the light piles up.
        float cusp = 0.5 + 0.5 * cos(3.0 * an);
        cusp *= cusp;
        cusp *= cusp;
        float comb = 0.5 + 0.5 * cos(an * (tail ? 9.0 : 27.0) + 6.0 * sin(2.0 * x.y + an) + 0.5 * gStirB);
        comb = comb * comb * comb * smoothstep(0.012, 0.003, gPx * exp2(min(id, 3.0)));
        float seam = exp2(-gNext * 130.0 / (1.0 + 60.0 * gPx));
        float key = mod(x.y * 5.0 + 60.0, 12.0);
        float note = mix(sndChroma(floor(key)), sndChroma(mod(floor(key) + 1.0, 12.0)), smoothstep(0.2, 0.8, fract(key)));
        float hue = 0.23 * (tail ? 2.0 * id : id) + 0.12 * sin(an + 0.7 * x.y) + 0.16 * x.y;
        float g3 = graze * graze * graze;
        vec3 c = ink(hue) * ((tail ? 0.06 : 0.045) + 0.16 * graze + 0.95 * g3 + (0.10 + 0.55 * gHat) * cusp);
        c += ink(hue + 0.36) * seam * (0.16 + 0.75 * note);
        c += ink(hue + 0.14) * comb * ((tail ? 0.12 : 0.05) + 0.25 * gTreb);
        // On the broad sheets lies the net the waves would have thrown.
        vec3 y = x * 3.1 + 0.8 * sin(x.yzx * 2.3 + 0.17 * gStirA);
        y += 0.55 * sin(y.zxy * 2.1 - 0.13 * gStirB);
        float web = abs(sin(y.x) + sin(y.y + 1.0) + sin(y.z + 2.0));
        web = 0.045 / (0.045 + web * web) * (tail ? 1.0 : id < 0.5 ? 0.9 : 0.25);
        c = c * (1.15 + 0.9 * web) + ink(hue + 0.42 + 0.1 * y.x) * web * (0.26 + 0.35 * gMid);
        float ring = x.y - ringAt;
        c += ink(hue + 0.5) * exp(-14.0 * ring * ring) * smoothstep(0.02, 0.35, gKick) * gPulse * (0.12 + 0.60 * graze);
        float op = (tail ? 0.16 : 0.30) + 0.25 * web + 0.45 * g3 + 0.10 * cusp + 0.15 * seam;
        // The last lens comes in slowly.
        float part = tail ? 1.0 - smoothstep(0.55, 0.98, gZ.x) : id >= whole ? gLenses - whole : 1.0;
        // In the hall no sheet hangs right before the eye.
        part *= mix(tail ? smoothstep(0.9, 2.2, t) : 1.0, smoothstep(0.55, 1.3, t), gDrop);
        float haze = exp(-0.012 * t * t);
        col += thru * c * part * haze;
        thru *= 1.0 - clamp(op, 0.0, 0.9) * part;
        t += 2.6 * eps / max(nd, 0.25);
    }
    // ---- and what they stand in
    vec2 at = ro.xz + rd.xz * end;
    float wash = length(at - ro.xz) - 7.0 * (1.0 - gKick);
    wash = exp(-0.8 * wash * wash) * smoothstep(0.02, 0.35, gKick) * gPulse;
    float far = exp(-0.030 * end * end * mix(1.0, 0.5, gDrop));
    vec3 back = net(at * 1.3 + vec2(0.0, rd.y < 0.0 ? 0.0 : 5.0), px * end / max(abs(rd.y), 0.05) * 1.3, far) * (rd.y < 0.0 ? 1.0 : 0.7) * (1.0 + 0.8 * wash);
    float level = exp(-26.0 * rd.y * rd.y);
    // Shafts of light hang where neither is near: bundles of rays, each a bundle of finer ones.
    float az = atan(rd.x, rd.z);
    float hang = az + 0.10 * rd.y * sin(3.0 * az + 1.0);
    float shaft = 0.5 + 0.5 * sin(hang * 5.0 + 0.11 * gStirA + 1.3 * sin(hang * 3.0 - 0.09 * gStirB));
    float fine = 0.5 + 0.5 * sin(hang * 23.0 - 0.17 * gStirA + 2.0 * shaft);
    float hair = 0.5 + 0.5 * sin(hang * 97.0 + 0.3 * gStirB + 3.0 * fine);
    float rays = shaft * shaft * (0.35 + 0.65 * fine * fine * (0.4 + 1.2 * hair * hair * hair));
    back += (ink(0.62 + 0.15 * rd.x) * (0.05 + 0.10 * level) + ink(0.40 + 0.25 * shaft + 0.2 * rd.y) * rays * (0.22 + 0.22 * gMid)) * (1.0 - 0.8 * far);
    col += thru * back;
    col += ink(0.08) * (1.0 - exp(-3.0 * glow)) * (1.0 - gDrop) * (0.07 + 0.13 * gBass * gPulse);

    col *= 0.86 + 0.14 * (1.0 - smoothstep(0.5, 2.1, length(uv)));
    col = col * (1.55 - 0.25 * gDrop + 0.12 * col) / (1.0 + 0.46 * col);
    fragColor = vec4(grade(col), 1.0);
}
