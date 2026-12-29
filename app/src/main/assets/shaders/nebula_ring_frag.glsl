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
//#include lib_nebula

// Nebula Ring: a carved wheel over a dark oil sea that turns itself into a gyroscope and
// then into a tunnel, and takes us through it.
//
// Fractal family: KIFS, bent round a ring, and wheels of mirrors inside it.
//
// The wheel's carving is a folding fractal bent round it (riGate): unrolled to a straight
// bar, mirrored and turned and scaled into itself, so arches hold niches that hold smaller
// arches, and stone runs into lace and back. In it hangs a depth of blossoms, each one point
// folded through a wheel of mirrors again and again (riBlossom). It has three lives: an
// iris that breathes; three rings turning against each other on their own axes; and, on
// the drop, a tunnel of itself, wheel behind wheel, that the eye flies down.
//
// A cube folded into itself (from solid to star to burr) goes round it as its moon. Sky
// and sea are one oil, warped by its own warp, and the sea gives all of it back.
//
// ---- audio ------------------------------------------------------------------
//
//   notes    turn the blossom's mirrors: another flower
//   kick     a swelling runs round the wheel, and a ring out over the sea from its foot
//   snare    the blossom wrings itself, the inner rings kick on
//   mids     the blossoms breathe apart in depth
//   bass     the sea heaves; hats glint in the gilt
//   build    the iris shuts, then bursts into a gyroscope that lifts off the sea
//   bars     in a build, every bar turns each ring half about on its own axis, in other colours
//   drop     the wheel becomes a tunnel; we fly through it, one wheel a bar and more
//   section  the palette
//
// ---- the six knobs ----------------------------------------------------------
//
//   0 PULSE    Gate pulse       how strongly the beat swells round the wheel and over the sea
//   1 TEXTURE  Carving          a smooth plain ring .. deep fractal carving
//   2 FLOW     Blossom flow     a still flower .. one that swirls and breathes
//   3 TONE     Dusk to night    turns the hues; glowing dusk .. a lit midnight
//   4 BUILD    Inner rings      one closed gate .. a gyroscope of turning rings
//   5 SPACE    Gate size        small and far .. towering overhead
//
// Speed is in uTime and uSoundTimeSped. Complexity (uMorph) folds gate and blossom once
// more. Chaos (uWarp, uTurbulence) bends the ring and roughens the sea. Energy scales the
// reactions. Fractal folds gate and blossom finer still. Spawn, Life and the layers grow
// more gates.

#define RI_STEPS 80
#define RI_SEA -1.05
#define RI_FAR 13.0

float gT;
float gKey;
float gBig;      // the gate's size
float gKick;
float gRun;
float gCarve;
int gFolds;
float gShut;     // the iris
float gIris;     // and how far its blades have wheeled
float gStage;    // the blossoms' own step in a build
float gStep;     // from wheel to wheel in the tunnel, 0 while there is one
float gSpin;     // and how they counter-turn
float gHole;     // the blossom drawn back from the middle
mat2 gTurnY;     // the wheel itself, on its two axes
mat2 gTurnX;
vec3 gMoonAt;
float gOpen;     // the gyroscope
float gBend;
float gSea;
float gNight;
float gPetals;
float gCarry;    // bars so far, stepped
float gWring;
mat2 gTurnA;     // the carving's turns
mat2 gTurnB;
mat2 gSwing1;
mat2 gSwing2;
mat2 gBloomA;    // the bloom over the stage: how it stands
mat2 gBloomB;    // and how each fold is turned on the last
vec3 gMid;       // the gate's middle

// what the last map() found
float gWhat;     // 0 carving, 1 gilt, 2 scale ring, 3 hoop, 5 moon, 9 iris blade
vec3 gAt;

float riMin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

/** The gate at p, its middle at the origin, its opening facing z; radius 1.5. */
float riGate(vec3 p) {
    float rho = length(p.xy);
    float bound = length(vec2(rho - 1.42, p.z)) - 0.62;
    gWhat = 0.0;
    if (bound > 0.3) return bound;
    float a = atan(p.x, p.y);
    float up = p.y / max(rho, 0.01);
    p.z += gBend * sin(a * 3.0 + gT * 0.4);
    float run = 0.5 + 0.5 * cos(3.0 * a - gRun);
    run *= run;
    float swell = 1.0 + 0.24 * gKick * run * run;
    // Heavy at the crown and the foot, slender at the sides.
    float girth = (0.235 + 0.10 * up * up + 0.05 * up) * swell;
    vec2 s = vec2(rho - 1.5 - 0.02 * gShut, p.z);
    s.x += gShut * 0.10;
    // Unrolled: twelve bays round, each the mirror of the next, the crown's a little wider.
    float bay = a + 0.09 * sin(a);
    bay = abs(fract(bay * 6.0 / NEB_TAU + 0.25) - 0.5) * 2.0 - 0.5;
    vec3 q = vec3(bay * 0.80 * NEB_TAU * 1.5 / 6.0 * 0.5, s) / girth;
    float k = 1.0;
    float trap = 1e3;
    vec3 o = q;
    float reach = length(o.yz) - 1.06;
    // The bare ring sinks back as the carving grows out over it.
    float d = reach + 0.40 * gCarve;
    for (int i = 0; i < 7; i++) {
        if (i >= gFolds) break;
        // Mirrored thrice, turned, scaled about a corner: a bar's edge becomes smaller bars.
        q = abs(q);
        if (q.x < q.y) q.xy = q.yx;
        if (q.y < q.z) q.yz = q.zy;
        q.xy = gTurnA * q.xy;
        q.yz = gTurnB * q.yz;
        q = q * 1.86 - vec3(0.72, 0.56, 0.42);
        k *= 1.86;
        trap = min(trap, dot(q, q));
        // A niche cut at this scale, everywhere.
        float niche = (max(abs(q.y), abs(q.z)) - 0.30) / k;
        d = max(d, -niche * gCarve - (1.0 - gCarve) * 0.4 - 0.02);
        vec3 b = abs(q) - vec3(0.70, 0.30, 0.36);
        float bar = (length(max(b, 0.0)) + min(max(b.x, max(b.y, b.z)), 0.0) - 0.06) / k;
        d = mix(d, min(d, max(bar, reach - 0.10)), gCarve);
    }
    d *= girth;
    gAt = vec3(trap, a, up);
    // Gilt: a rope laid along the inner edge and a bead line on the outer.
    float in_ = length(vec2(rho - 1.5 + girth + 0.03, p.z)) - 0.030 - 0.010 * sin(a * 72.0 + atan(p.z, rho - 1.5 + girth) * 2.0);
    float out_ = length(vec2(rho - 1.5 - girth * 0.97, abs(p.z) - 0.05)) - 0.020;
    float gilt = min(in_, out_);
    float blades = 1e3;
    // The iris: seven blades slid in from the rim.
    if (gShut > 0.01) {
        const float n = 7.0;
        float t = a + gShut * 1.1 + gIris;
        t = (fract(t * n / NEB_TAU) - 0.5) * NEB_TAU / n;
        vec2 e = rho * vec2(sin(t), cos(t));
        float blade = mix(1.45, 0.20, gShut) - (e.y * 0.93 + 0.37 * e.x);
        blade = max(blade, max(abs(p.z + 0.06 * e.x) - 0.016, rho - 1.42));
        blades = blade * 0.8;
        if (blades < min(gilt, d)) {
            gWhat = 9.0;
            gAt = vec3(e, t);
            return blades * 0.66;
        }
    }
    if (gilt < d) {
        d = gilt;
        gWhat = 1.0;
    }
    return d * 0.66;
}

/** The two rings folded away in the rim. */
float riGyro(vec3 p) {
    vec3 a = p;
    a.yz = gSwing1 * a.yz;
    float ra = length(a.xy);
    vec2 s = vec2(abs(ra - 1.13) - 0.055, abs(a.z) - 0.018);
    float d = length(max(s, 0.0)) + min(max(s.x, s.y), 0.0) - 0.008;
    gWhat = 2.0;
    gAt = vec3(atan(a.x, a.y), (ra - 1.13) / 0.055, a.z);
    vec3 b = p;
    b.xz = gSwing2 * b.xz;
    float rb = length(b.xy);
    float an = atan(b.x, b.y);
    float hoop = length(vec2(rb - 0.93, b.z)) - 0.022;
    // One world rides the hoop.
    float w = an - 0.7 * gT;
    vec2 at = 0.93 * vec2(sin(0.7 * gT), cos(0.7 * gT));
    float bead = length(b - vec3(at, 0.0)) - 0.085;
    hoop = min(hoop, bead);
    if (hoop < d) {
        d = hoop;
        gWhat = 3.0;
        gAt = vec3(w, bead < 0.01 ? 1.0 : 0.0, rb);
    }
    return d;
}

/** Its moon: a cube folded into itself, whose turns take it from solid to star to burr. */
float riMoon(vec3 p) {
    vec3 w = p - gMoonAt;
    float near = length(w) - 0.56;
    gWhat = 5.0;
    if (near > 0.12) return near;
    w.xz = gBloomA * w.xz;
    w.xy = gBloomA * w.xy;
    w /= 0.25;
    float k = 0.25;
    float deep = 1e3;
    near = 1e3;
    for (int i = 0; i < 4; i++) {
        w = abs(w);
        if (w.x < w.y) w.xy = w.yx;
        if (w.x < w.z) w.xz = w.zx;
        vec3 b = w - vec3(0.62);
        near = min(near, (length(max(b, 0.0)) + min(max(b.x, max(b.y, b.z)), 0.0) - 0.04) * k);
        w.x -= 1.02;
        w.xy = gBloomB * w.xy;
        w.yz = gBloomB * w.yz;
        w *= 2.05;
        k /= 2.05;
        deep = min(deep, dot(w, w));
    }
    gAt = vec3(deep, k, 0.0);
    return near * 0.8;
}

/** From the world to the wheel's own space; in the tunnel, to the nearest wheel's, each stood a little round from the last. */
vec3 riOwn(vec3 p) {
    vec3 g = p - gMid;
    if (gStep > 0.0) {
        float cell = max(floor(g.z / gStep + 0.5), 0.0);
        g.z -= cell * gStep;
        g.xy = nebRot(0.45 * cell * (mod(cell, 2.0) < 0.5 ? 1.0 : -1.0) + (mod(cell, 2.0) < 0.5 ? gSpin : -gSpin)) * g.xy;
    }
    g.xz = gTurnY * g.xz;
    g.yz = gTurnX * g.yz;
    return g / gBig;
}

float riWorld(vec3 p, bool alone) {
    vec3 g = riOwn(p);
    float d = riGate(g) * gBig;
    float what = gWhat;
    vec3 at = gAt;
    float e = riGyro(g) * gBig;
    if (e < d) {
        d = e;
        what = gWhat;
        at = gAt;
    }
    if (!alone) {
        e = riMoon(p);
        if (e < d) return e;
    }
    gWhat = what;
    gAt = at;
    return d;
}

/** The world with lib_grow's twin, layers and births, one map call in a loop; only the gate is copied. Fractal is read by the carving itself. */
float riMap(vec3 p) {
    bool idle = growIdle();
    vec3 q = p;
    float k = 1.0;
    if (!idle) {
        growFrame();
        k = growOpen(p, 0.18);
        q = growOpened(p, k);
    }
    float d = 1e3;
    vec4 c = vec4(0.0);
    for (int i = min(int(uSpawn), 0), n = growPasses(); i < n; i++) {
        if (i < 0 || i == 2 || (i == 1 && !(uSpawn > 0.0)) || (i > 2 && !growBorn(i - 3))) continue;
        float e = riWorld(i == 0 ? q : (i == 1 ? q - growSpawnShift(vec3(0.0, 0.0, 1.0), 1.0) : growBirthAt(i - 3, p)), i > 0);
        if (i == 0) {
            e *= k;
        }
        if (i > 2) e = growBirthDist(e);
        if (i > 0) e = growClearEye(e, p, 1.2);
        if (e < d) {
            d = e;
            c = vec4(gAt, gWhat);
        }
    }
    gAt = c.xyz;
    gWhat = c.w;
    return d;
}

vec3 riInk(float t) {
    return clamp(pal(t + gKey), 0.0, 1.0);
}

/** The inks at the hues asked for most, mixed once a pixel in one loop: every riInk() is a copy of the palette, and many of them make the first draw slow. */
const float HUES[5] = float[5](0.05, 0.36, 0.40, 0.42, 0.47);
vec3 gInks[5];

/** The oil's inks: deep at dusk, deeper by night. */
vec3 riPearl(vec3 ink, float k) {
    vec3 c = ink;
    c = mix(vec3(dot(c, vec3(0.3, 0.6, 0.1))), c, 1.15);
    return max(c, 0.0) * (0.22 + 0.62 * k) * (1.0 - 0.55 * gNight) + 0.010;
}

vec3 riPearl(float t, float k) {
    return riPearl(riInk(t), k);
}

/** Oil at b: a flow bent by its own bending. x the hue it has there, y its bands, z the thin gold between them. */
vec3 riOil(vec2 b, float px) {
    for (int i = 0; i < 3; i++) {
        float f = float(i);
        b += (0.62 / (1.0 + f)) * sin(b.yx * (1.5 + 0.9 * f) + gT * vec2(0.41 + 0.1 * f, -0.33) + f * 1.7);
    }
    float f = nebFbm2(b * 0.8 + 4.0, 3.0);
    float g = f * 9.0 - gT * 0.35 + 0.5 * gKick * f;
    float w = clamp(px * 9.0, 0.03, 0.4);
    return vec3(f, 0.5 + 0.5 * cos(NEB_TAU * g), 1.0 - smoothstep(0.02, 0.02 + w, abs(fract(g + 0.25) - 0.5)));
}

/** One flower: q folded through a wheel of mirrors, over and over. x its line work, y how deep, z how far out. */
vec3 riBlossom(vec2 q, float n, float turn, int most) {
    float seg = NEB_TAU / n;
    float k = 1.0;
    float line = 1e3;
    float thin = 1.0;
    float deep = 1e3;
    float r0 = length(q);
    for (int i = 0; i < 6; i++) {
        if (i >= most) break;
        float r = length(q);
        float a = r > 1e-5 ? atan(q.x, q.y) : 0.0;
        a = abs(a - seg * floor(a / seg + 0.5));
        q = r * vec2(sin(a), cos(a));
        // A petal's rim, then on out to its tip, turned, to be folded again smaller.
        float rim = abs(length(q - vec2(0.0, 0.52)) - 0.36);
        line = min(line, rim * thin);
        thin *= 1.12;
        deep = min(deep, length(q - vec2(0.10, 0.44)));
        q -= vec2(0.0, 0.66);
        float c = cos(turn);
        float s = sin(turn);
        q = vec2(c * q.x - s * q.y, s * q.x + c * q.y) * 1.72;
        k *= 1.72;
    }
    return vec3(line, deep, r0);
}

/** What stands in the gate: flowers behind flowers, seen at g going in the direction w. */
vec3 riDepth(vec2 g, vec2 w, float px, float hats) {
    vec3 col = riInk(0.30) * 0.20;
    float left = 1.0;
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float deep = (0.10 + fi * 0.55) * (1.0 + gPetals * (0.6 + 0.4 * sin(gT * 0.5 + fi * 1.7)));
        vec2 q = g + w * deep;
        float way = i == 1 || i == 3 ? -1.0 : 1.0;
        float r = length(q);
        q = nebRot(way * (0.10 * gT + gWring * (1.3 - r)) + fi * 0.5) * q;
        q *= (0.78 + 0.42 * fi + 0.5 * uFractal) * (1.0 - 0.10 * min(gKick, 1.5)) * (1.0 - 0.10 * sin(gT * 0.7 - fi) * gPetals);
        float n = i == 0 ? 5.0 : (i == 1 ? 8.0 : (i == 2 ? 6.0 : 13.0));
        float turn = 0.45 + 0.50 * sin(SND_NOTE_TIME * 0.27 + 0.07 * gT + fi * 1.9) + 0.55 * gStage * sin(gCarry * 1.9 + fi);
        vec3 f = riBlossom(q, n, turn, i < 1 ? max(gFolds - 1, 2) : min(gFolds, 5));
        float hue = 0.96 + 0.22 * fi + 0.30 * f.y - 0.10 * f.z - 0.02 * gT;
        float w1 = 0.012 + 6.0 * px * (1.0 + deep);
        float ink = 1.0 - smoothstep(0.014, 0.014 + w1, f.x);
        float fill = smoothstep(0.42, 0.36, f.y) * (1.0 - smoothstep(1.35, 1.75, f.z));
        float band = 0.5 + 0.5 * cos(f.y * 30.0 - gT * 0.9);
        vec3 petal = mix(riInk(hue), riInk(hue + 0.16) * 0.6, band * band) * (1.10 - 0.20 * fi);
        petal = mix(petal, vec3(1.0, 0.93, 0.78), 0.35 * smoothstep(0.35, 0.0, f.y));
        vec3 c = mix(petal, vec3(1.0, 0.88, 0.62), ink * (0.75 + 0.5 * hats));
        float cover = max(fill * 0.94, ink * (1.0 - smoothstep(1.35, 1.75, f.z)));
        // Shade each lays on the one behind.
        sum += left * cover * c;
        left *= 1.0 - cover;
        left *= 1.0 - 0.18 * exp(-f.x * 14.0);
    }
    float r = length(g + w * 2.4);
    col += vec3(1.0, 0.90, 0.70) * exp(-r * r * 2.2) * 0.85 + riInk(0.10) * 0.35 * exp(-r * 1.2);
    return sum + left * col;
}

vec3 riSky(vec3 d, float px) {
    vec3 q = growBackdrop(d, 0.10);
    vec3 o = riOil(vec2(q.x / max(q.z + 1.2, 0.3), q.y) * 3.0, px * 40.0);
    vec3 c = mix(riPearl(gInks[1], 0.14), riPearl(0.16 + 0.9 * (o.x - 0.5), 1.0), o.y * o.y);
    c += mix(vec3(1.0, 0.78, 0.40), gInks[4], 0.4) * o.z * 0.55;
    return c;
}

void main() {
    vec2 uv = view();
    NebIn in0 = nebSetup();
    NebSong m = nebSong();
    float en = nebEnergy();
    gT = nebTime();
    float x = SND_SECTION_BARS + SND_BAR_PHASE;
    float st = floor(SND_SECTION_STATE + 0.5);
    // The build climbs by its bars, a step as each one lands. S counts all bars, so what sways on it finds a
    // new place every bar of a build however long; held lets go of it on the drop.
    float land = mix(smoothstep(0.0, 0.4, SND_BAR_PHASE), SND_BAR_PHASE, 0.35);
    float S = SND_BAR_COUNT + land;
    float climb = SND_SECTION_BARS + land;
    // What only loosens before a build is called; then the build itself, and it unwinds as the drop comes in.
    float hint = 0.9 * smoothstep(0.80, 1.0, m.build) * (1.0 - SND_IN_DROP);
    float held = max(hint, SND_IN_BUILD);
    float build = max(hint, min(1.15 * SND_CLIMB / sqrt(SND_CLIMB * SND_CLIMB + 14.0), 1.0));
    float drop = SND_IN_DROP;
    float bass = clamp(sndShaped(SND_LOW), 0.0, 1.3) * en;
    float mid = clamp(sndShaped(SND_MIDDLE), 0.0, 1.3) * en;
    gKey = nebKeyShift(0.08) + 0.25 * (m.sect - 0.5) + 0.13 * held * sin(S * 2.6) + 0.5 * (in0.tone - 0.5);
    for (int i = min(int(uSpawn), 0); i < 5; i++) gInks[i] = riInk(HUES[i]);
    gNight = mix(0.30, 1.0, smoothstep(0.42, 0.95, in0.tone));
    // Dusk comes down with the build, and the drop gives the day back.
    gNight = mix(gNight, 1.0, 0.75 * build);
    gKick = (m.kick * en + 0.25) * 2.4 * in0.pulse * (0.5 + in0.pulse);
    gRun = NEB_TAU * m.bars * 2.0;
    gBig = mix(0.62, 1.22, in0.space) * (1.0 + 0.05 * drop);
    gCarve = smoothstep(0.0, 0.55, in0.texture) * (0.80 + 0.35 * in0.texture);
    gCarve = min(gCarve + 0.5 * uFractal, 1.0);
    gFolds = 2 + int(4.0 * in0.texture + in0.detail + 1.6 * uFractal + 0.1);
    // Three lives: the iris breathing, then shut; the gyroscope; the tunnel.
    float gyro = smoothstep(1.2, 2.2, SND_CLIMB);
    float tun = SND_IN_DROP;
    gShut = 0.30 + 0.30 * sin(0.62 * gT);
    gShut = mix(gShut, 0.90, smoothstep(0.0, 1.0, SND_CLIMB)) * (1.0 - gyro) * (1.0 - tun);
    // Two blades on with every bar: always back on the same seven when it is let go.
    gIris = 0.25 * gT + (st == 2.0 ? 2.0 * NEB_TAU / 7.0 * climb : 0.0);
    // Half about with every bar, which leaves a wheel as it was.
    float about = st == 2.0 ? NEB_PI * climb : 0.0;
    gTurnY = nebRot((-0.60 * sin(0.47 * gT) + 0.35 * sin(0.83 * gT)) * (1.0 - tun) + gyro * about);
    gTurnX = nebRot((0.40 * sin(0.71 * gT + 1.0)) * (1.0 - tun) + 0.55 * gyro * sin(S * 1.3));
    // The wheels behind come up from far off, and close ranks.
    gStep = tun > 0.02 ? mix(16.0, 2.9, tun) : 0.0;
    gSpin = 0.35 * gT;
    gHole = tun;
    gStage = held;
    gCarry = S;
    gOpen = clamp(max(drop, 0.10 + 0.08 * sin(gT * 0.3)), 0.0, 1.0);
    gOpen = in0.build < 0.5 ? gOpen * 2.0 * in0.build : mix(gOpen, 1.0, 2.0 * in0.build - 1.0);
    gOpen = mix(gOpen * (1.0 - gShut), 1.0, gyro * min(2.0 * in0.build, 1.0));
    gOpen *= 1.0 - 0.45 * tun;
    gBend = 0.25 * max(in0.chaos, in0.warp);
    gSea = (0.4 + 0.8 * bass) * (1.0 + 3.0 * in0.chaos);
    gPetals = (0.35 + 0.6 * mid) * 2.0 * in0.flow;
    gWring = (0.25 * sin(gT * 0.29) + 0.35 * m.snare * en) * 2.0 * in0.flow + 2.2 * max(in0.flow - 0.5, 0.0);
    float carve = gT * 0.11 + 0.12 * SND_NOTE_TIME + 1.5 * held * sin(S * 1.7);
    gTurnA = nebRot(0.10 + 0.22 * sin(carve) + 0.18 * drop);
    gTurnB = nebRot(0.16 * sin(carve * 0.71 + 1.0) - 0.20 * build);
    gBloomA = nebRot(0.5 * gT + 0.6 * m.snare * en);
    gBloomB = nebRot(0.55 * sin(0.43 * gT) + 0.7 * held * sin(S * 1.9) + 0.78 * drop);
    gSwing1 = nebRot(gOpen * (0.75 + 0.65 * sin(0.65 * gT) + 0.4 * m.snare * en) - 2.0 * gyro * about);
    gSwing2 = nebRot(gOpen * (0.70 + 0.70 * sin(0.81 * gT + 1.0)) + gyro * about);
    gMid = vec3(0.0, RI_SEA + 1.42 * gBig + 0.05 * sin(gT * 0.5) + 0.50 * max(gyro, 0.0) + 0.45 * tun, 0.0);

    vec3 ro;
    vec3 rd;
    camAround(uv, 5.0 + 1.0 * sin(0.61 * gT + 1.0) * (1.0 - tun) - 0.5 * build, CAM_SPIN_UNIT, ro, rd);
    // The rig's circle becomes a slow swing before the gate.
    float a = uCamTravel * CAM_SPIN_UNIT * CAM_AROUND_GAIN;
    mat2 un = nebRot(a - 0.22 * sin(a));
    ro.xz = un * ro.xz;
    rd.xz = un * rd.xz;
    ro.y = 0.35 * ro.y;
    // The passage: across the gate from one side to the other, down by the water and up over the steps.
    float swing = (0.62 * sin(0.47 * gT) + 0.14 * held * sin(S * 2.3)) * (1.0 - tun) + 0.10 * tun * sin(0.9 * gT);
    mat2 nod = nebRot((0.13 * cos(0.31 * gT + 1.0) + 0.08) * (1.0 - tun));
    mat2 yaw = nebRot(swing);
    ro.yz = nod * ro.yz;
    rd.yz = nod * rd.yz;
    ro.xz = yaw * ro.xz;
    rd.xz = yaw * rd.xz;
    rd.xy = nebRot(0.09 * sin(0.29 * gT + 2.0) + 0.5 * tun * sin(0.5 * gT)) * rd.xy;
    ro.y += 0.10;
    // Down the tunnel: the axis, a little off it, a wheel a bar and a running start.
    vec2 axis = gMid.xy + 0.22 * vec2(sin(1.1 * gT), cos(0.9 * gT));
    ro.xy = mix(ro.xy, axis, tun);
    if (st == 3.0) ro.z += gStep * (x + 1.4 * smoothstep(0.0, 1.0, x));
    float orb = 0.55 * gT;
    gMoonAt = mix(gMid + gBig * vec3(2.05 * cos(orb), 0.75 * sin(orb * 0.7), 2.05 * sin(orb)), vec3(gMid.xy + 0.5 * vec2(cos(orb * 2.0), sin(orb * 2.0)), ro.z + 3.6), tun);
    growEye(ro);

    float px = 1.0 / (uCamFocal * uResolution.y);
    vec3 col = vec3(0.0);
    float weight = 1.0;
    float gone = 0.0;
    vec3 L = normalize(vec3(0.45, 0.80, -0.55));
    // The first way out, then the sea's mirror of it.
    for (int pass_ = min(int(uSpawn), 0); pass_ < 2; pass_++) {
        float tSea = pass_ == 0 && rd.y < -0.002 ? (RI_SEA - ro.y) / rd.y : 1e3;
        float last = min(RI_FAR, tSea);
        float t = pass_ == 0 ? 0.9 + 0.05 * nebDither() : 0.02;
        vec3 c = vec3(0.0);
        // The blossoms' plane, in the wheel's own space.
        vec3 go = (ro - gMid) / gBig;
        vec3 gd = rd;
        go.xz = gTurnY * go.xz;
        go.yz = gTurnX * go.yz;
        gd.xz = gTurnY * gd.xz;
        gd.yz = gTurnX * gd.yz;
        float through = abs(gd.z) > 1e-3 ? -go.z / gd.z * gBig : -1.0;
        vec2 g = go.xy + gd.xy * through / gBig;
        float gr = length(g) * (1.0 + 0.10 * cos(atan(g.y, g.x) * 5.0 + gT));
        bool gate = through > 0.0 && through < tSea && length(g) < 1.42 && gr >= gHole * 1.65;
        // Along the ray to the first thing, and then, in the same loop, the reads about the hit: four for its slope,
        // one along that for its shade. So the field stands once in the program and the first draw is quick.
        float hit = 0.0;
        float what = 0.0;
        vec3 at = vec3(0.0);
        vec3 p = ro;
        vec3 nn = vec3(0.0);
        float open_ = 1.0;
        float e = 0.0;
        int tap = -1;
        for (int i = min(int(uSpawn), 0); i < RI_STEPS + 5; i++) {
            if (tap < 0 && (i >= RI_STEPS || float(i) * (1.0 + float(pass_)) >= uSteps)) break;
            vec3 k = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
            float d = riMap(tap < 0 ? ro + rd * t : p + (tap < 4 ? k * e : nn * 0.10));
            if (tap < 0) {
                if (d < px * (t + gone) * (1.0 + float(pass_))) {
                    hit = 1.0;
                    // The flowers stand before it: nobody sees it.
                    if (gate && through < t) break;
                    gate = false;
                    what = gWhat;
                    at = gAt;
                    p = ro + rd * t;
                    e = max(0.0014, px * (t + gone));
                    tap = 0;
                    continue;
                }
                t += d;
                if (t > last) break;
            } else if (tap < 4) {
                nn += k * d;
                tap++;
                if (tap == 4) {
                    nn = normalize(nn);
                    if (pass_ > 0) break;
                }
            } else {
                open_ = d;
                break;
            }
        }
        // The flowers, where they are seen: how much of them, where and which way, how wide a pixel is there.
        float lay = 0.0;
        vec4 seenAt = vec4(0.0);
        float wide = 0.0;
        vec3 spill = vec3(0.0);
        if (gate) {
            lay = 1.0;
            seenAt = vec4(g, gd.xy / max(abs(gd.z), 0.25));
            wide = px * (through + gone) / gBig;
        } else if (hit > 0.5) {
            float ao = pass_ > 0 ? 0.8 : 0.30 + 0.70 * clamp(open_ / 0.062, 0.0, 1.0);
            float dif = 0.5 + 0.5 * dot(nn, L);
            float seen = clamp(dot(nn, -rd), 0.0, 1.0);
            float fre = pow(1.0 - seen, 4.0);
            vec3 r = reflect(rd, nn);
            float spec = pow(max(dot(r, L), 0.0), 50.0);
            // The blossom's own light, on whatever faces the gate's middle.
            vec3 toG = gMid - p;
            float far2 = dot(toG, toG);
            float inner = max(dot(nn, toG) / sqrt(far2), 0.0) / (0.5 + far2 / (gBig * gBig)) * (1.0 + 0.8 * gKick + 0.8 * gNight);
            vec3 base = vec3(0.9);
            vec3 add = vec3(0.0);
            float shine = 0.3;
            vec3 gold = mix(vec3(0.98, 0.74, 0.36), riInk(0.88), 0.25);
            if (what < 0.5) {
                float fall = sqrt(max(at.x, 0.0));
                float hue = 0.40 - 0.10 * fall + 0.05 * at.z;
                base = mix(riInk(hue) * 0.62, riInk(hue + 0.16) * 0.85 + 0.10, smoothstep(0.35, 0.95, fall) * (0.80 - 0.35 * gNight));
                base = mix(base, riInk(0.07 + 0.1 * at.z) * 0.9, smoothstep(0.42, 0.22, fall));
                // Inlay that follows the folds: lapis hairs, and gold in the deepest cuts.
                float hair = abs(fract(fall * 7.0) - 0.5);
                float hw = 0.03 + 14.0 * px * (t + gone);
                base = mix(base, gInks[3] * 0.55, (1.0 - smoothstep(0.05, 0.05 + hw, hair)) * 0.75);
                base = mix(base, gold, smoothstep(0.20, 0.10, fall));
                float run = 0.5 + 0.5 * cos(3.0 * at.y - gRun);
                add = riInk(hue + 0.4) * smoothstep(0.45, 0.10, fall) * (0.15 + 0.6 * gKick * pow(run, 6.0) + 0.6 * gNight);
                shine = 0.5;
            } else if (what < 1.5) {
                base = gold;
                shine = 1.1 + 1.2 * m.hat;
            } else if (what < 2.5) {
                // The scale: graduations of three lengths, and the spectrum inlaid along it.
                float deg = at.x * 60.0 / NEB_TAU;
                float w = clamp(px * (t + gone) * 14.0, 0.02, 0.5);
                float tick = 1.0 - smoothstep(0.08, 0.08 + w, abs(fract(deg) - 0.5));
                float long_ = mod(floor(deg), 5.0) < 0.5 ? 0.9 : 0.1;
                float level = sndSpectrum(abs(at.x) / NEB_PI * 0.9);
                base = mix(gInks[1] * 0.55, vec3(0.97, 0.94, 0.88), tick * step(-long_, -abs(at.y - 1.0) + 0.1));
                base = mix(base, riInk(0.02 + abs(at.x) * 0.12), step(at.y * 0.5 + 0.5, level) * 0.8);
                shine = 0.9;
            } else if (what < 3.5) {
                base = mix(gold, mix(riInk(0.48), vec3(1.0), 0.5 + 0.5 * sin(p.y * 60.0 + 3.0 * nebValue2(p.xy * 20.0))), at.y);
                shine = 1.0;
            } else if (what < 5.5) {
                base = mix(riInk(0.02 + 0.10 * at.x), gInks[2], 0.5 + 0.5 * sin(at.x * 7.0 - gT * 1.3));
                base = mix(base, gold, smoothstep(0.35, 0.15, at.x));
                add = riInk(0.06 + 0.2 * at.x) * (0.18 + 0.35 * gKick * exp(-at.x));
                shine = 0.8;
            } else if (what > 8.5) {
                // An iris blade: lacquer, engraved in arcs struck from its own point.
                float r1 = length(at.xy - vec2(0.35, 0.25));
                float cut = abs(fract(r1 * 11.0 - gT * 0.15) - 0.5);
                base = mix(gInks[1] * 0.55, riInk(0.16) * 0.75, smoothstep(0.3, 1.4, at.y));
                base = mix(base, gold, (1.0 - smoothstep(0.03, 0.09, cut)) * 0.9);
                add = gInks[0] * exp(-abs(at.y) * 1.6) * 0.5;
                shine = 0.9;
            }
            float day = mix(1.0, 0.42, gNight);
            c = base * (0.26 + 0.95 * dif * dif) * ao * day;
            c += base * mix(vec3(1.0, 0.80, 0.66), riInk(0.08), 0.4) * inner * 1.5 * ao;
            c += (riPearl(gInks[3], 0.4) * (0.06 + 0.7 * fre) + spec * vec3(1.0, 0.96, 0.9)) * shine * ao * day;
            c += add * ao;
        } else {
            c = riSky(rd, px);
            // In the tunnel the way out is a flower as well.
            if (gStep > 0.0 && rd.z > 0.15) {
                vec2 w = rd.xy / rd.z;
                lay = gHole * smoothstep(0.95, 0.55, length(w));
                seenAt = vec4(w * 1.5, w * 0.8);
                wide = px * 2.0;
            }
            // Light spilling round the rim as the gate shuts or bursts.
            float r = length(g);
            if (through > 0.0) spill = mix(vec3(1.0, 0.86, 0.62), gInks[0], 0.4) * exp(-max(r - 1.4, 0.0) * 3.2) * (0.10 + 0.22 * gNight + 0.30 * drop + 0.25 * min(gKick, 1.0)) * smoothstep(0.0, 0.5, tSea - through);
        }
        if (lay > 0.0) c = mix(c, riDepth(seenAt.xy, seenAt.zw, wide, gate ? m.hat : 0.0), lay);
        c += spill;
        if (pass_ == 0 && tSea < 1e2 && !(hit > 0.5) && !gate) {
            // The sea: what it gives back, tinted, and its own thin rings of light.
            vec3 p = ro + rd * tSea;
            vec2 q = p.xz;
            float far = tSea * px * 60.0;
            float fine = 1.0 / (1.0 + far * far * 0.4);
            vec2 slope = 0.030 * gSea * fine * vec2(cos(q.x * 5.0 + 1.7 * sin(q.y * 3.1 + gT) + gT * 0.9), cos(q.y * 7.0 + 1.4 * sin(q.x * 4.1 - gT * 0.8) - gT * 1.1));
            slope += 0.012 * gSea * fine * vec2(cos(q.x * 17.0 + q.y * 6.0 + gT * 1.7), cos(q.y * 21.0 - q.x * 5.0 - gT * 1.9));
            float r = length(q);
            float ring = r - 5.0 * fract(m.beats);
            float wave = (1.0 - tun) * gKick * exp(-ring * ring * 7.0) * exp(-r * 0.25);
            slope += 0.16 * wave * cos(ring * 9.0) * q / max(r, 0.1);
            vec3 nn = normalize(vec3(-slope.x, 1.0, -slope.y));
            float fre = 0.22 + 0.78 * pow(1.0 - clamp(dot(nn, -rd), 0.0, 1.0), 3.0);
            vec3 o = riOil(q * 0.75, tSea * px * 14.0);
            float bands = mix(0.35, o.y * o.y, fine);
            vec3 body = mix(riPearl(gInks[2], 0.16), riPearl(0.24 + 0.9 * (o.x - 0.5) * fine, 0.85), bands);
            body += mix(vec3(1.0, 0.78, 0.40), gInks[4], 0.4) * o.z * 0.45 * fine;
            col = body * (1.0 - fre) + wave * gInks[0] * 0.25;
            weight = fre;
            ro = p;
            gone = tSea;
            rd = reflect(rd, nn);
            rd.y = max(rd.y, 0.01);
            continue;
        }
        col += c * weight;
        break;
    }
    // On the drop the blossom's light comes past the rim in petals.
    if (drop > 0.01) {
        float r = length(uv - vec2(0.0, 0.05));
        float an = atan(uv.x, uv.y - 0.05);
        float petal = 0.5 + 0.5 * cos(an * 9.0 + 3.0 * sin(r * 4.0 - gT * 1.3) + gT * 0.5);
        col += riInk(0.05 + 0.5 * r - 0.1 * gT) * pow(petal, 5.0) * smoothstep(0.45, 0.62, r) * exp(-r * 1.4) * 0.40 * drop * (1.0 - 0.8 * tun);
    }
    col *= 1.0 - 0.20 * smoothstep(0.7, 2.1, length(uv));
    fragColor = vec4(grade(col), 1.0);
}
