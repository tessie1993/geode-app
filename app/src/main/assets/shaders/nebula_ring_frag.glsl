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

// Nebula Ring: a carved gate standing in a pearl sea, and what is opening inside it.
//
// The gate is a ring whose carving is a folding fractal bent round it (riGate): the ring
// is unrolled to a straight bar, the bar mirrored and turned and scaled into itself, so
// arches hold niches that hold smaller arches; it is heavy at the crown and the foot and
// slender at the sides, and the folds turn all the time, so stone runs into lace and back.
//
// In the gate hangs not a picture but a depth: blossoms behind blossoms, each one point
// folded through a wheel of mirrors again and again (riBlossom), breathing through one
// another. Folded away in the gate's rim are two more rings, an enamelled scale and a
// thin gold hoop, that swing out and turn it into a gyroscope.
//
// A small robed watcher sits on the landing stage before it; a lantern leans on a bent
// stem over the water; far off an island hangs in the haze with its falls. The sea gives
// the whole of it back.
//
// ---- audio ------------------------------------------------------------------
//
//   notes    turn the blossom's mirrors: another flower
//   kick     a swelling runs round the gate, and a ring out over the water from its foot
//   snare    the blossom wrings itself, the inner rings kick on
//   mids     the blossoms breathe apart in depth
//   bass     the sea heaves; hats glint in the gilt
//   build    the carving crowds inward and closes the gate like an iris, light leaking out
//   drop     it is flung open, the inner rings swing out and the blossom pours past the rim
//   section  the palette
//
// ---- the six knobs ----------------------------------------------------------
//
//   0 PULSE    Gate pulse       how strongly the beat swells round the gate and over the sea
//   1 TEXTURE  Carving          a smooth plain ring .. deep fractal carving
//   2 FLOW     Blossom flow     a still flower .. one that swirls and breathes
//   3 TONE     Pearl to night   turns the hues; pearl daylight .. a lit midnight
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
float gOpen;     // the gyroscope
float gBend;
float gSea;
float gNight;
float gPetals;
float gSway;
float gWring;
mat2 gTurnA;     // the carving's turns
mat2 gTurnB;
mat2 gSwing1;
mat2 gSwing2;
vec3 gMid;       // the gate's middle

// what the last map() found
float gWhat;     // 0 carving, 1 gilt, 2 scale ring, 3 hoop, 4 stage, 5 watcher, 6 lantern, 7 its flame, 8 island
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
        float t = a + gShut * 1.1;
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

/** The near things: landing stage, watcher, lantern; and the far island. */
float riShore(vec3 p) {
    // The stage: three worn steps, their corners rounded, a spiral cut in the top one.
    vec3 q = p - vec3(0.10, RI_SEA, -2.05);
    float r = length(q.xz * vec2(0.80, 1.0));
    float d = 1e3;
    float an = atan(q.z, q.x);
    r += 0.02 * sin(an * 5.0 + 1.0);
    d = max(r - 0.78 + 0.16 * floor(clamp(q.y / 0.085, 0.0, 2.0)) , q.y - 0.24);
    float s1 = max(r - 0.80, q.y - 0.07);
    float s2 = max(r - 0.64, q.y - 0.15);
    float s3 = max(r - 0.48, q.y - 0.23);
    d = min(s1, min(s2, s3)) * 0.8 - 0.012;
    if (d < 0.05) {
        float sp = abs(fract(r * 9.0 - an / NEB_TAU) - 0.5);
        d += 0.010 * smoothstep(0.18, 0.05, sp) * step(0.2, q.y);
    }
    gWhat = 4.0;
    gAt = q;
    // The watcher: a robe, a head, a wide thin hat; it leans with the music.
    vec3 w = q - vec3(-0.06, 0.23, -0.04);
    float near = length(w - vec3(0.0, 0.25, 0.0)) - 0.45;
    if (near < d) {
        if (near < 0.15) {
            w.x -= 0.10 * w.y * gSway;
            float wy = clamp(w.y, 0.0, 0.31);
            float robe = length(vec3(w.x, w.y - wy, w.z * 1.15)) - mix(0.190, 0.030, pow(wy / 0.31, 0.65));
            robe += 0.008 * cos(atan(w.z, w.x) * 11.0) * smoothstep(0.25, 0.0, w.y);
            robe = max(robe, -w.y - 0.02) * 0.8;
            float head = length(w - vec3(0.0, 0.350, 0.0)) - 0.052;
            // The hat: two long horns with a pearl on each.
            vec3 h = vec3(abs(w.x), w.y - 0.385, w.z);
            float s = clamp(h.x / 0.17, 0.0, 1.0);
            float hat = length(vec3(h.x - 0.17 * s, h.y - 0.13 * sin(s * 2.6) * (1.0 - 0.35 * s), h.z)) - mix(0.036, 0.008, s);
            hat = min(hat, length(h - vec3(0.175, 0.040, 0.0)) - 0.019);
            near = riMin(robe, head, 0.05);
            near = min(near, hat * 0.8) * 0.8;
        }
        if (near < d) {
            d = near;
            gWhat = 5.0;
            gAt = w;
        }
    }
    // The lantern: a stem out of the water that bends over, and what hangs from it.
    vec3 l = (p - vec3(-0.86, RI_SEA, -2.0)) / 0.62;
    float ln = (length(l - vec3(0.12, 0.75, 0.0)) - 1.0) * 0.62;
    if (ln < d) {
        if (ln < 0.15) {
            float y = clamp(l.y, -0.1, 1.45);
            float bend = 0.10 * sin(y * 2.2) + 0.30 * smoothstep(0.8, 1.55, y) * (y - 0.8);
            float stem = length(vec3(l.x - bend, l.y - y, l.z)) - 0.022 * (1.3 - 0.6 * y) - 0.004 * sin(y * 40.0);
            // The crook, a part ring at the top.
            vec3 c = l - vec3(0.33, 1.42, 0.0);
            float cr = length(vec2(length(c.xy) - 0.17, c.z)) - 0.013;
            cr = max(cr, -c.y - 0.02);
            vec3 b = l - vec3(0.50 + 0.03 * gSway, 1.22, 0.0);
            float br = length(b.xz);
            float bell = 0.095 * sqrt(max(1.0 - pow(b.y / 0.15, 2.0), 0.0)) * (1.0 + 0.10 * cos(atan(b.z, b.x) * 6.0));
            float shell = max(abs(br - bell) - 0.008, abs(b.y) - 0.13);
            shell = max(shell, 0.018 - abs(sin(atan(b.z, b.x) * 3.0)) * br);
            float cord = max(length(b.xz) - 0.005, abs(b.y - 0.16) - 0.07);
            ln = min(min(stem, cr), min(shell, cord)) * 0.43;
            float flame = length(b * vec3(1.0, 0.7, 1.0)) * 0.62 - 0.028;
            if (flame < min(ln, d)) {
                gWhat = 7.0;
                gAt = b;
                return flame;
            }
        }
        if (ln < d) {
            d = ln;
            gWhat = 6.0;
            gAt = l;
        }
    }
    return d;
}

float riWorld(vec3 p, bool alone) {
    vec3 g = (p - gMid) / gBig;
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
        e = riShore(p);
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
    for (int i = min(int(uSpawn), 0); i < 6; i++) {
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

/** Pearl by day, deep lacquer by night. */
vec3 riPearl(float t, float k) {
    vec3 c = riInk(t);
    return mix(mix(vec3(0.97, 0.94, 0.93), c, k), c * (0.10 + 0.55 * k) + 0.015, gNight);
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
        float turn = 0.45 + 0.50 * sin(SND_NOTE_TIME * 0.27 + 0.07 * gT + fi * 1.9);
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

vec3 riSky(vec3 d) {
    vec3 q = growBackdrop(d, 0.10);
    float up = q.y;
    vec3 c = mix(riPearl(0.05, 0.42), riPearl(0.42, 0.48), smoothstep(-0.02, 0.42, up));
    c = mix(c, riPearl(0.24, 0.55), smoothstep(0.35, 0.95, up));
    // Nacre: thin bands of colour, folded like shell.
    vec2 b = vec2(q.x / max(q.z + 1.2, 0.3), up) * 2.2;
    b += 0.35 * vec2(sin(b.y * 2.3 + gT * 0.05), sin(b.x * 1.9 - gT * 0.04));
    float f = nebFbm2(b * 1.3 + 3.0, 4.0);
    float sheen = 0.5 + 0.5 * cos(46.0 * f + 3.0 * up);
    c = mix(c, riPearl(0.10 + 1.6 * f, 0.62), 0.50 * sheen * smoothstep(0.02, 0.25, up));
    // Cloud mountains on the sea's edge, one range behind another.
    float x = atan(q.x, q.z);
    for (int i = 0; i < 2; i++) {
        float fi = float(i);
        float h = 0.05 + 0.16 * nebFbm2(vec2(x * (2.2 + 1.6 * fi) + 7.0 * fi, 3.0 + 0.01 * gT), 4.0) - 0.035 * fi;
        float m = smoothstep(0.0, 0.004, h - up);
        float lit = smoothstep(0.10, 0.0, h - up);
        vec3 mc = mix(riPearl(0.36 - 0.12 * fi, 0.50), riPearl(0.95, 0.35), 0.75 * lit);
        c = mix(c, mc, m * step(-0.02, up) * 0.85);
    }
    // The island hung in the haze: a cap of land, its root, and the falls.
    vec2 s = vec2(x - 0.17, up - 0.47 - 0.008 * sin(gT * 0.4)) * 1.7;
    float top = 0.012 + 0.030 * nebValue2(vec2(s.x * 26.0, 1.0)) + 0.045 * exp(-pow((s.x + 0.02) * 26.0, 2.0));
    float half_ = 0.125 - abs(s.x);
    float root = -(0.02 + 1.7 * max(half_, 0.0) * (0.55 + 0.55 * nebValue2(vec2(s.x * 38.0, 5.0))));
    float land = step(0.0, half_) * smoothstep(0.0, 0.004, top * smoothstep(0.0, 0.03, half_) - s.y) * smoothstep(0.0, 0.004, s.y - root);
    float seam = smoothstep(-0.012, 0.004, s.y);
    vec3 lc = mix(mix(riPearl(0.30, 0.75), riPearl(0.12, 0.65), nebFbm2(vec2(s.x * 60.0, s.y * 22.0), 4.0)) * 0.8, riPearl(0.62, 0.75), seam);
    c = mix(c, lc, land * 0.92);
    float fallX = abs(s.x - 0.055) - 0.007;
    float falls = smoothstep(0.004, 0.0, fallX) * step(s.y, 0.006) * smoothstep(-0.34, -0.02, s.y);
    c = mix(c, riPearl(0.45, 0.05) + 0.1, falls * (0.55 + 0.35 * nebValue2(vec2(s.x * 300.0, s.y * 40.0 + gT * 2.0))));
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
    float build = m.build * m.build * (3.0 - 2.0 * m.build);
    float drop = 0.0;
    if (st == 3.0) {
        build = 1.0 - smoothstep(0.0, 0.4, x);
        drop = smoothstep(0.0, 0.7, x) * (1.0 - 0.5 * smoothstep(8.0, 16.0, x));
    } else if (st > 3.5) {
        drop = 0.5 * (1.0 - smoothstep(0.0, 1.0, x));
    }
    float bass = clamp(sndShaped(SND_LOW), 0.0, 1.3) * en;
    float mid = clamp(sndShaped(SND_MIDDLE), 0.0, 1.3) * en;
    gKey = nebKeyShift(0.08) + 0.25 * (m.sect - 0.5) + 0.5 * (in0.tone - 0.5);
    gNight = smoothstep(0.42, 0.95, in0.tone);
    gKick = (m.kick * en + 0.25) * 2.4 * in0.pulse * (0.5 + in0.pulse);
    gRun = NEB_TAU * m.bars * 2.0;
    gBig = mix(0.62, 1.22, in0.space) * (1.0 + 0.05 * drop);
    gCarve = smoothstep(0.0, 0.55, in0.texture) * (0.80 + 0.35 * in0.texture);
    gCarve = min(gCarve + 0.5 * uFractal, 1.0);
    gFolds = 2 + int(4.0 * in0.texture + in0.detail + 1.6 * uFractal + 0.1);
    gShut = build * 0.92;
    gOpen = clamp(max(drop, 0.10 + 0.08 * sin(gT * 0.3)), 0.0, 1.0);
    gOpen = in0.build < 0.5 ? gOpen * 2.0 * in0.build : mix(gOpen, 1.0, 2.0 * in0.build - 1.0);
    gOpen *= 1.0 - build;
    gBend = 0.25 * max(in0.chaos, in0.warp);
    gSea = (0.4 + 0.8 * bass) * (1.0 + 3.0 * in0.chaos);
    gPetals = (0.35 + 0.6 * mid) * 2.0 * in0.flow;
    gWring = (0.25 * sin(gT * 0.29) + 0.35 * m.snare * en) * 2.0 * in0.flow + 2.2 * max(in0.flow - 0.5, 0.0);
    gSway = sin(gT * 0.8) + 0.8 * m.kick * en;
    float carve = gT * 0.11 + 0.12 * SND_NOTE_TIME;
    gTurnA = nebRot(0.10 + 0.22 * sin(carve) + 0.18 * drop);
    gTurnB = nebRot(0.16 * sin(carve * 0.71 + 1.0) - 0.20 * build);
    gSwing1 = nebRot(gOpen * (1.15 + 0.85 * sin(0.45 * gT) + 0.4 * m.snare * en));
    gSwing2 = nebRot(gOpen * (1.05 + 0.95 * sin(0.61 * gT + 1.0)));
    gMid = vec3(0.0, RI_SEA + 1.42 * gBig + 0.03 * sin(gT * 0.5), 0.0);

    vec3 ro;
    vec3 rd;
    camAround(uv, 5.0 - 0.35 * build, CAM_SPIN_UNIT, ro, rd);
    // The rig's circle becomes a slow swing before the gate.
    float a = uCamTravel * CAM_SPIN_UNIT * CAM_AROUND_GAIN;
    mat2 un = nebRot(a - 0.22 * sin(a));
    ro.xz = un * ro.xz;
    rd.xz = un * rd.xz;
    ro.y = 0.35 * ro.y + 0.10;
    growEye(ro);

    float px = 1.0 / (uCamFocal * uResolution.y);
    vec3 col = vec3(0.0);
    float weight = 1.0;
    float gone = 0.0;
    vec3 L = normalize(vec3(0.45, 0.80, -0.55));
    // The first way out, then the sea's mirror of it.
    for (int pass_ = 0; pass_ < 2; pass_++) {
        float tSea = pass_ == 0 && rd.y < -0.002 ? (RI_SEA - ro.y) / rd.y : 1e3;
        float last = min(RI_FAR, tSea);
        float t = pass_ == 0 ? 0.9 + 0.05 * nebDither() : 0.02;
        float hit = 0.0;
        float halo = 0.0;
        for (int i = 0; i < RI_STEPS; i++) {
            if (float(i) * (1.0 + float(pass_)) >= uSteps) break;
            float d = riMap(ro + rd * t);
            if (gWhat == 7.0) halo += 0.0016 / (0.004 + d * d) * 0.10;
            if (d < px * (t + gone) * (1.0 + float(pass_))) {
                hit = 1.0;
                break;
            }
            t += d;
            if (t > last) break;
        }
        vec3 c = vec3(0.0);
        float through = -(ro.z - gMid.z) / rd.z;
        vec2 g = (ro.xy + rd.xy * through - gMid.xy) / gBig;
        bool gate = through > 0.0 && through < min(hit > 0.5 ? t : 1e3, tSea) && length(g) < 1.42;
        if (gate) {
            c = riDepth(g, rd.xy / max(abs(rd.z), 0.2), px * (through + gone) / gBig, m.hat);
        } else if (hit > 0.5) {
            vec3 p = ro + rd * t;
            float what = gWhat;
            vec3 at = gAt;
            vec3 nn = vec3(0.0);
            float e = max(0.0014, px * (t + gone));
            for (int i = min(int(uSpawn), 0); i < 4; i++) {
                vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
                nn += k * riMap(p + k * e);
            }
            nn = normalize(nn);
            float ao = pass_ > 0 ? 0.8 : 0.30 + 0.70 * clamp(riMap(p + nn * 0.10) / 0.062, 0.0, 1.0);
            float dif = 0.5 + 0.5 * dot(nn, L);
            float seen = max(dot(nn, -rd), 0.0);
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
                float fall = sqrt(at.x);
                float hue = 0.40 - 0.10 * fall + 0.05 * at.z;
                base = mix(riInk(hue) * 0.62, vec3(0.98, 0.93, 0.88), smoothstep(0.35, 0.95, fall) * (0.88 - 0.55 * gNight));
                base = mix(base, riInk(0.07 + 0.1 * at.z) * 0.9, smoothstep(0.42, 0.22, fall));
                // Inlay that follows the folds: lapis hairs, and gold in the deepest cuts.
                float hair = abs(fract(fall * 7.0) - 0.5);
                float hw = 0.03 + 14.0 * px * (t + gone);
                base = mix(base, riInk(0.42) * 0.55, (1.0 - smoothstep(0.05, 0.05 + hw, hair)) * 0.75);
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
                base = mix(riInk(0.36) * 0.55, vec3(0.97, 0.94, 0.88), tick * step(-long_, -abs(at.y - 1.0) + 0.1));
                base = mix(base, riInk(0.02 + abs(at.x) * 0.12), step(at.y * 0.5 + 0.5, level) * 0.8);
                shine = 0.9;
            } else if (what < 3.5) {
                base = mix(gold, mix(riInk(0.48), vec3(1.0), 0.5 + 0.5 * sin(p.y * 60.0 + 3.0 * nebValue2(p.xy * 20.0))), at.y);
                shine = 1.0;
            } else if (what < 4.5) {
                float vein = nebRidged2(at.xz * 4.0 + at.y * 3.0 + 5.0, 3.0);
                base = mix(riPearl(0.22, 0.30), riInk(0.30) * 0.6, smoothstep(0.62, 0.85, vein));
                base = mix(base, gold, smoothstep(0.018, 0.008, abs(at.y - 0.07)) + smoothstep(0.018, 0.008, abs(at.y - 0.15)));
                shine = 0.5;
            } else if (what < 5.5) {
                base = mix(riInk(0.36) * 0.50, riInk(0.02), smoothstep(0.02, 0.0, abs(fract(at.y * 11.0) - 0.5) - 0.16) * step(at.y, 0.27));
                base = at.y > 0.30 ? vec3(0.97, 0.90, 0.80) : base;
                base = at.y > 0.385 ? riInk(0.97) : base;
                base = mix(base, gold, smoothstep(0.012, 0.004, abs(at.y - 0.055)));
                shine = 0.15;
            } else if (what < 6.5) {
                base = mix(riInk(0.42) * 0.35, gold, smoothstep(1.0, 1.25, at.y));
            } else if (what > 8.5) {
                // An iris blade: lacquer, engraved in arcs struck from its own point.
                float r1 = length(at.xy - vec2(0.35, 0.25));
                float cut = abs(fract(r1 * 11.0 - gT * 0.15) - 0.5);
                base = mix(riInk(0.36) * 0.55, riInk(0.16) * 0.75, smoothstep(0.3, 1.4, at.y));
                base = mix(base, gold, (1.0 - smoothstep(0.03, 0.09, cut)) * 0.9);
                add = riInk(0.05) * exp(-abs(at.y) * 1.6) * 0.5;
                shine = 0.9;
            } else {
                add = mix(vec3(1.0, 0.85, 0.55), riInk(0.95), 0.3) * 1.2;
                base = vec3(0.0);
            }
            float day = mix(1.0, 0.42, gNight);
            c = base * (0.26 + 0.95 * dif * dif) * ao * day;
            c += base * mix(vec3(1.0, 0.80, 0.66), riInk(0.08), 0.4) * inner * 1.5 * ao;
            c += (riPearl(0.42, 0.4) * (0.06 + 0.7 * fre) + spec * vec3(1.0, 0.96, 0.9)) * shine * ao * day;
            c += add * ao;
        } else {
            c = riSky(rd);
            // Light spilling round the rim as the gate shuts or bursts.
            float r = length(g);
            if (through > 0.0) c += mix(vec3(1.0, 0.86, 0.62), riInk(0.05), 0.4) * exp(-max(r - 1.4, 0.0) * 3.2) * (0.10 + 0.22 * gNight + 0.30 * drop + 0.25 * min(gKick, 1.0)) * smoothstep(0.0, 0.5, tSea - through);
        }
        c += vec3(1.0, 0.80, 0.50) * min(halo, 0.5);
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
            float wave = gKick * exp(-ring * ring * 7.0) * exp(-r * 0.25);
            slope += 0.16 * wave * cos(ring * 9.0) * q / max(r, 0.1);
            vec3 nn = normalize(vec3(-slope.x, 1.0, -slope.y));
            float fre = 0.22 + 0.78 * pow(1.0 - max(dot(nn, -rd), 0.0), 3.0);
            float curl = nebFbm2(q * 0.9 + 0.6 * vec2(sin(q.y * 1.3 + 0.1 * gT), cos(q.x * 1.1)), 3.0);
            vec3 body = mix(riPearl(0.44, 0.62), riPearl(0.12, 0.45), smoothstep(0.35, 0.65, curl)) * 0.80;
            float vein = abs(fract(curl * 9.0 - gT * 0.05) - 0.5);
            body = mix(body, riPearl(0.90, 0.25) * 1.05, 0.5 * (1.0 - smoothstep(0.03, 0.10 + far * 0.2, vein)));
            col = body * (1.0 - fre) + wave * riInk(0.05) * 0.25;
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
        col += riInk(0.05 + 0.5 * r - 0.1 * gT) * pow(petal, 5.0) * smoothstep(0.45, 0.62, r) * exp(-r * 1.4) * 0.40 * drop;
    }
    col *= 1.0 - 0.20 * smoothstep(0.7, 2.1, length(uv));
    fragColor = vec4(grade(col), 1.0);
}
