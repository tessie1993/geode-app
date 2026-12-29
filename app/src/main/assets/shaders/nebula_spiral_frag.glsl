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

// Nebula Spiral: a ladder of lace that winds down into itself for ever, over the galaxy it is made of.
//
// Fractal family: Julia sets, and the logarithmic spiral they wind on.
//
// The hero has no size and no outline of its own (spLadder): space is unrolled by its
// logarithm, so one turn of the spiral is the last turn again, smaller, without end, and
// the whole falls through itself and arrives where it was. On the spiral stands a frieze of
// Julia sets, cut right through a thin slab, a rail along each edge and small eclipsed
// moons between the turns. Bent one way it is a wheel, bent another a whirlwind standing
// on the sea, bent toward the eye a well to fall down.
//
// The sea is the same Julia set (spJulia), wound round its fixed point into ever smaller
// galaxies. In front a dark reef: a forking fan, a boulder cut in meanders, crystals.
// Behind, an eclipse whose corona combs banks of dust.
//
// ---- audio ------------------------------------------------------------------
//
//   notes    move the Julia constant: sea and lace regrow as other curls
//   kick     a swelling runs down the spiral, turn after turn
//   snare    the ribbon wrings, the crystals flare
//   mids     the twist opens; light runs in the lace
//   spectrum each turn of the ladder has its band, bass in the great ones
//   hats     the sea's finest filaments glint
//   build    the wheel bends up into a whirlwind on the sea, falling one whole turn a bar
//   bars     in a build, every bar sets other lace, another pitch and other colours
//   drop     it turns its mouth on us and we fall down the well toward the eclipse
//   section  the palette
//
// ---- the six knobs ----------------------------------------------------------
//
//   0 PULSE    Spiral swell     how far the beat bulges the turns
//   1 TEXTURE  Lace             smooth solid lobes .. the finest cut lace
//   2 FLOW     Twist            a flat ribbon .. a wild corkscrew
//   3 TONE     Pearl to ink     pale pearl .. dark iridescent chrome; turns the hues
//   4 BUILD    Funnel           a spire .. a wheel .. a deep funnel
//   5 SPACE    Pitch            many tight turns .. a few wide ones
//
// Speed is in uTime and uSoundTimeSped. Complexity (uMorph) gives the sea more iterations
// and the fan more forks. Chaos (uWarp, uTurbulence) wrings the sea and the ribbon. Energy
// scales the reactions. Spawn, Fractal, Life and the layers grow more ladders.

#define SP_STEPS 92
#define SP_FAR 15.0
#define SP_SEA -2.0
#define SP_FORKS 8

float gT;
float gKey;
float gPitch;    // from one turn to the next, in the logarithm of the radius
float gCone;     // the angle the wheel is bent up by
float gTwist;
float gFall;     // turns fallen
float gOut;      // where the outermost turn melts away
float gThick;    // how much is left round the lace's own set
int gFine;       // and how finely that is cut
float gSunk;     // the reef, out of the way
float gKick;
float gRun;
float gCarve;
float gInk;
float gWring;
float gClose;
int gForks;
float gLace;
float gPan;       // how far the eclipse keeps up with the eye
float gMoon;      // its size in the sky
vec2 gC;         // the Julia constant
vec2 gFix;       // its fixed point, the galaxy's heart
mat2 gLean;
mat2 gFace;
mat2 gReef;
mat2 gTip;       // wheel facing us .. lying on the sea

// what the last map() found
float gWhat;     // 0 lace, 1 its cut edge, 2 moon, 4 rail, 5 rock, 6 fan, 7 crystal, 8 meander boulder
vec3 gAt;        // lace: the point in the Julia plane, and which turn; else local

vec2 spMul(vec2 a, vec2 b) {
    return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x);
}

/**
 * The Julia set of gC at z, most `most` steps: x the smooth count, y the distance to the set in z's units,
 * z the nearest the orbit came to a turning line (the trap that draws the tails), w the lean of the slope there.
 */
vec4 spJulia(vec2 z, int most) {
    vec2 dz = vec2(1.0, 0.0);
    float trap = 1e3;
    float n = 0.0;
    float m = dot(z, z);
    vec2 line = vec2(cos(0.21 * gT), sin(0.21 * gT));
    for (int i = 0; i < 48; i++) {
        if (i >= most || m > 80.0) break;
        dz = 2.0 * spMul(z, dz);
        z = spMul(z, z) + gC;
        m = dot(z, z);
        trap = min(trap, abs(dot(z, line)) + 0.12 * m);
        n += 1.0;
    }
    float l = max(length(dz), 1e-6);
    float sm = m > 1.0 ? n - log2(max(log2(m) * 0.5, 1e-3)) : n;
    float d = m > 4.0 ? 0.5 * sqrt(m) * log(m) / l : 0.0;
    vec2 u = vec2(z.x * dz.x + z.y * dz.y, z.y * dz.x - z.x * dz.y);
    u /= max(length(u), 1e-6);
    return vec4(sm, d, trap, dot(u, vec2(0.6, 0.8)));
}

vec3 spFrame(vec3 p) {
    p -= vec3(0.0, 0.40 - 1.75 * gClose, 0.0);
    p.xz = gFace * p.xz;
    p.yz = gTip * p.yz;
    p.xy = gLean * p.xy;
    return p;
}

/** The ladder: a ribbon of Julia sets on a logarithmic spiral round z, bent up by gCone. */
float spLadder(vec3 p) {
    float r = length(p);
    gWhat = 0.0;
    if (r > gOut) return r - gOut + 0.05;
    r = max(r, 1e-3);
    float th = atan(p.y, p.x);
    float lat = atan(p.z, max(length(p.xy), 1e-4)) - gCone;
    float v = log(r) / gPitch - th / NEB_TAU - gFall;
    float turn = floor(v + 0.5);
    float a = (v - turn) * gPitch;
    // Along the ribbon, turn after turn.
    float along = th / NEB_TAU + turn;
    float run = sin((along * 0.5 - gRun) * NEB_PI) * 2.2;
    float swell = gKick * exp(-run * run);
    float ends = smoothstep(gOut, 0.55 * gOut, r);
    vec2 c = nebRot(gTwist * sin(2.0 * th + 0.5 * gT)) * vec2(a, lat);
    const float n = 6.0;
    const float hold = NEB_PI / n;
    float b = th * n / NEB_TAU + 0.5;
    float u = (fract(b) - 0.5) * 2.0 * hold;
    if (mod(floor(b), 2.0) > 0.5) u = -u;
    float half_ = 0.040 * (1.0 + 0.8 * swell);
    float slab = abs(c.y) - half_;
    float d = slab;
    vec2 z = vec2(u, c.x) * (1.38 / hold);
    gAt = vec3(z, turn + gFall);
    if (slab < 0.12) {
        // The Julia set of gC, cut out of the slab.
        float m = dot(z, z);
        float dm = 1.0;
        for (int i = 0; i < 20; i++) {
            if (i >= gFine || m > 60.0) break;
            dm *= 4.0 * m;
            z = spMul(z, z) + gC;
            m = dot(z, z);
        }
        float j = m > 4.0 ? 0.25 * log(m) * sqrt(m / max(dm, 1e-6)) : 0.0;
        j = j * hold / 1.38 - gThick * (1.0 + 1.2 * swell) + 0.30 * (1.0 - ends);
        j = max(j, abs(c.x) - 0.47 * gPitch);
        vec2 e = vec2(j, slab);
        d = length(max(e, 0.0)) + min(max(e.x, e.y), 0.0);
        if (j > slab) gWhat = 1.0;
    }
    float rail = length(vec2(abs(c.x) - 0.43 * gPitch, c.y)) - 0.014 * ends * (1.0 + 1.8 * swell);
    if (rail < d) {
        d = rail;
        gWhat = 4.0;
    }
    float moon = length(vec3(0.5 * gPitch - abs(a), lat, abs(u) - hold)) - 0.075 * ends;
    if (moon < d) {
        d = moon;
        gWhat = 2.0;
    }
    return d * r * 0.72 / (1.0 + 0.75 * abs(gTwist));
}

/** The boulder's meander, 0 in the groove. */
float spMeander(vec3 p) {
    vec3 w = p * 7.0 + 0.7 * sin(p.yzx * 6.0 + 1.0);
    return abs(sin(w.x + 1.3 * sin(w.y)) * cos(w.z + 1.1 * sin(w.x * 0.7)) + 0.35 * sin(w.y * 1.6));
}

/** The reef that leans in at the front: a crag with three different growths on it. */
float spReef(vec3 p) {
    // It goes some of the way round with the eye, and ducks as the eye comes in.
    p.xz = gReef * p.xz;
    vec3 q = p - vec3(0.0, -1.70 - 0.30 * gClose - 1.5 * gSunk, -2.9);
    float box = max(q.y - 1.9, abs(q.z) - 0.9);
    gWhat = 5.0;
    if (box > 0.3) return box;
    float base = nebValue2(q.xz * 2.1 + 7.0) * 0.55 + 0.55 * abs(q.x + 0.05) - 0.50;
    float d = q.y - base;
    if (d < 0.35) d += 0.12 * abs(nebValue3(q * 5.0) - 0.5) + 0.05 * abs(nebValue3(q * 12.0) - 0.5);
    d *= 0.62;
    gAt = q;

    // A sea fan, left: a branching fold, flat as a hand, swaying.
    vec3 f = (q - vec3(-0.42, -0.34, 0.16)) * 0.80;
    f.x -= 0.10 * f.y * sin(gT * 0.6 + f.y * 1.4) + 0.12 * gClose * f.y;
    f.z -= 0.09 * sin(f.y * 2.0 + gT * 0.5);
    float e = length(f - vec3(0.0, 0.62, 0.0)) - 0.80;
    if (e < 0.2) {
        vec2 b = f.xy;
        float sc = 1.0;
        e = 1e3;
        for (int i = 0; i < SP_FORKS; i++) {
            if (i >= gForks) break;
            const float h = 0.30;
            e = min(e, (length(vec2(b.x, b.y - clamp(b.y, 0.0, h))) - 0.021) / sc);
            b.y -= h;
            b.x = abs(b.x);
            float a = 0.46 + 0.13 * sin(float(i) * 2.4 + 0.25 * gT);
            b = vec2(cos(a) * b.x - sin(a) * b.y, sin(a) * b.x + cos(a) * b.y) * 1.30;
            sc *= 1.30;
        }
        e = (length(vec2(max(e, 0.0), f.z)) - 0.008) * 0.90;
    }
    if (e < d) {
        d = e;
        gWhat = 6.0;
        gAt = f;
    }
    // Right: one boulder carved in meanders.
    vec3 bc = q - vec3(0.56, -0.10, -0.05);
    float br = length(bc * vec3(1.0, 1.15, 1.0)) - 0.34;
    if (br < 0.12) br = (br + 0.055 * (1.0 - smoothstep(0.0, 0.55, spMeander(bc)))) * 0.6;
    if (br < d) {
        d = br;
        gWhat = 8.0;
        gAt = bc;
    }
    // Crystals between them, each shaft its own lean and height.
    vec3 k = q - vec3(0.14, -0.40, 0.18);
    float near = length(k - vec3(0.0, 0.3, 0.0)) - 0.6;
    if (near > 0.2) return min(d, near) * 0.85;
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        vec3 c = k - vec3(0.13 * (fi - 1.0), 0.0, 0.10 * sin(fi * 2.0));
        c.xy = nebRot(0.42 * (fi - 1.0) + 0.1) * c.xy;
        c.xz = nebRot(fi * 1.3) * c.xz;
        float tall = 0.62 - 0.17 * abs(fi - 0.8) + 0.10 * gClose;
        vec2 o = abs(c.xz);
        float hx = max(o.x * 0.866 + o.y * 0.5, o.y);
        float ek = max(hx - 0.085 + 0.012 * fi, (c.y - tall) * 0.6 + hx * 0.75);
        if (ek < d) {
            d = ek;
            gWhat = 7.0;
            gAt = vec3(c.y / tall, fi, hx);
        }
    }
    return d * 0.85;
}

float spWorld(vec3 p, bool alone) {
    float d = spLadder(spFrame(p));
    if (alone) return d;
    float what = gWhat;
    vec3 at = gAt;
    float e = spReef(p);
    if (d < e) {
        gWhat = what;
        gAt = at;
        return d;
    }
    return e;
}

/** The world with lib_grow's twin, children, layers and births, one map call in a loop; only the ladder is copied. */
float spMap(vec3 p) {
    bool idle = growIdle();
    vec3 q = p;
    float k = 1.0;
    if (!idle) {
        growFrame();
        k = growOpen(p, 0.18);
        q = growOpened(p, k);
    }
    float d = 1e3;
    float first = 1e3;
    vec4 c = vec4(0.0);
    for (int i = min(int(uSpawn), 0), n = growPasses(); i < n; i++) {
        if (i < 0 || (i > 0 && i < 3 && (idle || (i == 1 && !(uSpawn > 0.0)) || (i == 2 && !(uFractal > 0.0)))) || (i > 2 && !growBorn(i - 3))) continue;
        float e = spWorld(i == 0 ? q : (i == 1 ? q - growSpawnShift(vec3(0.0, 0.0, 1.0), 1.0) : (i == 2 ? growChildSpace(q, 3.0, 2.0) : growBirthAt(i - 3, p))), i > 0);
        if (i == 0) {
            e *= k;
            first = e;
        }
        if (i == 2) e = growFractalChild(e / 3.0, first, growFractalReach(0.3));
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

vec3 spInk(float t) {
    return clamp(pal(t + gKey), 0.0, 1.0);
}

/** The inks at the hues asked for most, mixed once a pixel in one loop: every spInk() is a copy of the palette, and many of them make the first draw slow. */
const float HUES[9] = float[9](0.05, 0.12, 0.36, 0.40, 0.42, 0.50, 0.88, 0.90, 0.95);
vec3 gInks[9];

vec3 spSoft(vec3 ink, float k) {
    return mix(vec3(1.0, 0.95, 0.86), ink, k);
}

vec3 spSoft(float t, float k) {
    return spSoft(spInk(t), k);
}

/** The galaxy's plane at g, seen from distance t with a pixel `w` wide there. */
vec3 spSea(vec2 g, float t, float w, float hats) {
    vec2 c = g - vec2(0.1, 3.4);
    float r = length(c);
    c += gWring * 0.35 * vec2(sin(c.y * 1.3 + gT * 0.4), sin(c.x * 1.1 - gT * 0.3));
    // Wound round the heart as well: the tails trail.
    c = nebRot(-0.15 * gT + 0.9 * gClose * exp(-r * 0.3)) * c;
    float zoom = 0.14 + 0.16 * gLace;
    vec4 j = spJulia(gFix + c * zoom, 20 + 8 * (gForks - 6) + int(20.0 * smoothstep(20.0, 3.0, t)));
    float px = w * zoom;
    float core = exp(-r * 0.42);
    float bands = 0.5 + 0.5 * cos(j.x * 0.95 - gT * 0.35);
    float hue = 0.045 * j.x - 0.02 * gT;
    vec3 col = mix(gInks[3] * 0.12, spInk(hue + 0.10), 0.25 + 0.75 * bands * bands);
    col = mix(col, spSoft(hue + 0.45, 0.75), 0.75 * smoothstep(0.35, 0.02, j.z));
    // Lit as relief, the slope of the escape.
    col *= 0.45 + 0.85 * smoothstep(-0.9, 1.0, j.w);
    // What never left: marbled by the trap alone.
    float held = step(j.y, 0.0);
    col = mix(col, mix(spInk(0.13 + 0.25 * log2(j.z + 0.02)), spSoft(0.86, 0.6), 0.5 + 0.5 * cos(24.0 * j.z - gT * 0.4)) * (0.65 + 0.35 * cos(60.0 * j.z)), held);
    float line = (1.0 - held) * (1.0 - smoothstep(0.3, 1.6, j.y / max(px, 0.0009)));
    col = mix(col, spSoft(gInks[6], 0.40), line * 0.85);
    col += spInk(hue + 0.25) * hats * 0.7 * exp(-j.y / max(px, 0.0009) * 0.5);
    col = mix(col, spSoft(gInks[7], 0.45) * 1.1, core * core * 0.85);
    // Beyond the pixel's grasp it settles to its own mean.
    return mix(col, mix(gInks[2], gInks[1], 0.5 + 0.4 * sin(r * 0.6 - gT * 0.1)) * 0.42, smoothstep(9.0, 34.0, t));
}

/** Banks of dust round an eclipse. */
vec3 spSky(vec3 d, float drop) {
    vec3 q = growBackdrop(d, 0.12);
    float up = q.y;
    vec3 c = mix(spInk(0.08) * 0.62, gInks[3] * 0.24 + 0.012, smoothstep(-0.05, 0.50, up));
    // On the drop it stands at the bottom of the well.
    vec3 at = normalize(mix(vec3(0.17, 0.43, 1.0), vec3(0.0, 0.02, 1.0), drop));
    at.xz = nebRot(gPan) * at.xz;
    vec3 e1 = normalize(cross(vec3(0.0, 1.0, 0.0), at));
    vec2 s = vec2(dot(q, e1), dot(q, cross(at, e1))) / max(dot(q, at), 0.05);
    float r = length(s);
    float an = r > 1e-4 ? atan(s.y, s.x) : 0.0;
    float R = gMoon;
    // The corona: petals within petals, each ring of them combed the other way.
    float wind = 2.2 * log(max(r / R, 0.2));
    float comb = 0.5 + 0.5 * sin(an * 5.0 + wind + gT * 0.10);
    float comb2 = 0.5 + 0.5 * sin(an * 10.0 - 2.0 * wind - gT * 0.13);
    float comb3 = 0.5 + 0.5 * sin(an * 30.0 + 4.0 * wind + gT * 0.2);
    float cor = exp(-(r - R) * (7.0 - 4.0 * comb)) * (0.35 + 0.40 * comb * comb2 + 0.35 * comb3 * comb2);
    c += mix(spSoft(gInks[6], 0.45), spInk(0.05 + 0.6 * (r - R)), smoothstep(0.0, 0.35, r - R)) * cor * 1.15;
    vec2 b = vec2(q.x * 1.6, up * 3.2) + vec2(gT * 0.008, 0.0);
    b += 0.5 * (vec2(nebValue2(b * 1.7), nebValue2(b * 1.7 + 9.0)) - 0.5);
    float n1 = nebFbm2(b * 1.5 + 2.0, 4.0);
    float n2 = nebFbm2(b * 1.5 + 2.0 + 0.10 * normalize(at.xy - q.xy + 1e-4), 3.0);
    float bank = smoothstep(0.46, 0.62, n1 + 0.10 - 0.18 * up);
    vec3 cloud = mix(spInk(0.26) * 0.30, spSoft(0.02 + 0.5 * n1, 0.80), clamp(0.35 + 5.0 * (n1 - n2), 0.0, 1.0));
    cloud *= 0.45 + 0.9 * exp(-r * 1.8);
    // Oil on it: contours of the same dust, sliding.
    cloud *= 0.55 + 0.75 * smoothstep(-0.3, 0.6, cos(60.0 * n1 + 5.0 * up - gT * 1.1));
    c *= 0.7 + 0.5 * smoothstep(-0.2, 0.7, cos(44.0 * n1 - gT * 0.8));
    c = mix(c, cloud, bank * 0.80 * smoothstep(R, R + 0.05, r));
    float px = 2.0 / uResolution.y;
    float moon = 1.0 - smoothstep(R - px, R + px, r);
    vec3 face = gInks[2] * (0.05 + 0.12 * nebFbm2(s * 34.0, 3.0)) + 0.01;
    c = mix(c, face, moon);
    c += spSoft(gInks[8], 0.4) * (1.0 - smoothstep(0.0, 0.006, abs(r - R))) * (0.7 + 0.5 * drop);
    return c;
}

/** Mother-of-pearl: the colour goes with the angle it is seen at. */
vec3 spFilm(float seen, float k) {
    return mix(vec3(0.95, 0.90, 0.88), spInk(seen), k);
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
    float mid = clamp(sndShaped(SND_MIDDLE), 0.0, 1.3) * en;
    gKey = nebKeyShift(0.07) + 0.22 * (m.sect - 0.13) + 0.16 * held * sin(S * 2.6) + 0.5 * (in0.tone - 0.5);
    for (int i = min(int(uSpawn), 0); i < 9; i++) gInks[i] = spInk(HUES[i]);
    gInk = smoothstep(0.45, 1.0, in0.tone);
    float n = SND_NOTE_TIME * 0.33 + gT * 0.06;

    // ---- the Julia constant, by the turn its fixed point gives: a half turn winds two arms, less scatters rings ----
    float turn = 2.955 + 0.045 * sin(n * 0.7) - 0.10 * smoothstep(0.55, 1.0, sin(n * 0.9 + 1.0)) - 0.34 * drop + 0.55 * held * sin(S * 1.9);
    gFix = 0.5 * (1.056 + 0.010 * sin(n * 0.53) + 0.02 * drop) * vec2(cos(turn), sin(turn));
    gC = gFix - spMul(gFix, gFix);

    // ---- the ladder: a wheel in the verse, a whirlwind in the build, a well on the drop ----
    gPitch = mix(0.62, 1.25, in0.space) + 0.10 * sin(n) + held * 0.14 * cos(S * NEB_PI) + 0.30 * drop;
    gCone = 0.55 * sin(0.43 * gT + 1.0);
    gCone = mix(gCone, 0.86 + 0.16 * sin(S * 2.2), smoothstep(0.0, 0.6, build));
    gCone = mix(gCone, -0.95, drop) + 1.5 * (in0.build - 0.5) * (1.0 - 0.6 * max(drop, build));
    gTwist = (0.22 + 0.30 * mid + 0.35 * m.snare * en + 0.25 * sin(0.37 * gT)) * 2.0 * in0.flow + 1.6 * max(in0.flow - 0.5, 0.0);
    gTwist += 0.35 * held * sin(S * 1.7) + 0.15 * drop + 1.2 * in0.chaos;
    gFall = 0.13 * gT + 0.06 * uSoundTimeSped.x + (st == 2.0 ? climb : (st == 3.0 ? x : 0.0));
    gOut = 3.3 + 0.4 * sin(0.5 * gT) + 1.5 * build + 7.0 * drop;
    gFine = 4 + int(14.0 * in0.texture + 2.0 * in0.detail + 0.5);
    gThick = in0.texture < 0.5 ? mix(0.060, 0.017, 2.0 * in0.texture) : mix(0.017, 0.006, 2.0 * in0.texture - 1.0);
    gSunk = drop;
    gKick = (1.2 * m.kick * en + 0.25) * 2.4 * in0.pulse * (0.4 + 1.2 * in0.pulse);
    gRun = -fract(m.beats * 0.5) * 2.0;
    gCarve = in0.texture;
    gForks = 6 + int(2.0 * in0.detail + 0.5);
    gLace = in0.detail;
    gWring = 3.0 * max(in0.chaos, in0.warp);
    gClose = build;
    gFace = nebRot((0.45 * sin(gT * 0.41 + 1.0) + 0.30 * held * sin(S * 1.5)) * (1.0 - 0.7 * drop));
    gLean = nebRot(-0.16 * gT);
    float tip = mix(0.80 + 0.45 * sin(gT * 0.47), 1.40 + 0.15 * sin(gT * 0.7), smoothstep(0.0, 0.6, build));
    gTip = nebRot(tip * (1.0 - drop) + 0.12 * drop * sin(gT * 0.8));

    vec3 ro;
    vec3 rd;
    camAround(uv, 5.5 + 0.8 * sin(0.61 * gT + 1.0) - 1.1 * build - 0.4 * drop, CAM_SPIN_UNIT, ro, rd);
    // The rig's circle becomes a slow swing, so the reef stays in front and the eclipse behind.
    float a = uCamTravel * CAM_SPIN_UNIT * CAM_AROUND_GAIN;
    mat2 un = nebRot(a - 0.16 * sin(a));
    ro.xz = un * ro.xz;
    rd.xz = un * rd.xz;
    // The voyage: round the ladder to either side, high over the galaxy and down to the water, never at rest.
    float swing = 0.58 * sin(0.53 * gT) + 0.12 * held * sin(S * 2.3);
    mat2 nod = nebRot(0.13 * cos(0.31 * gT + 1.0) + 0.09 - 0.04 * drop);
    mat2 yaw = nebRot(swing);
    ro.yz = nod * ro.yz;
    rd.yz = nod * rd.yz;
    ro.xz = yaw * ro.xz;
    rd.xz = yaw * rd.xz;
    gPan = mix(0.72, 1.0, drop) * swing;
    gReef = nebRot(-0.45 * swing);
    gMoon = 0.115 + 0.075 * build + 0.012 * sin(gT * 0.5);
    ro.y += 0.35;
    rd.yz = nebRot(0.10) * rd.yz;
    rd.xy = nebRot(0.10 * sin(0.29 * gT + 2.0)) * rd.xy;
    growEye(ro);

    float px = 1.0 / (uCamFocal * uResolution.y);
    float tSea = rd.y < -0.004 ? (SP_SEA - ro.y) / rd.y : 1e3;

    float t = 0.9 + 0.05 * nebDither();
    float hit = 0.0;
    float glow = 0.0;
    float last = min(SP_FAR, tSea);
    // Along the ray to the first thing, and then, in the same loop, the reads about the hit: four for its slope, one
    // along that for its shade. So the field stands once in the program and the first draw is quick.
    float what = 0.0;
    vec3 at = vec3(0.0);
    vec3 p = ro;
    vec3 nn = vec3(0.0);
    float open1 = 1.0;
    float e = 0.0;
    int tap = -1;
    for (int i = min(int(uSpawn), 0); i < SP_STEPS + 5; i++) {
        if (tap < 0 && (i >= SP_STEPS || float(i) >= uSteps)) break;
        vec3 k = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = spMap(tap < 0 ? ro + rd * t : p + (tap < 4 ? k * e : nn * 0.14));
        if (tap < 0) {
            if (gWhat == 2.0) glow += 0.0004 / (0.02 + d);
            if (d < px * t) {
                hit = 1.0;
                what = gWhat;
                at = gAt;
                p = ro + rd * t;
                e = max(0.0014, px * t);
                tap = 0;
                continue;
            }
            t += d;
            if (t > last) break;
        } else if (tap < 4) {
            nn += k * d;
            tap++;
            if (tap == 4) nn = normalize(nn);
        } else {
            open1 = d;
            break;
        }
    }
    // What lies behind, drawn only where it is seen: under the ladder itself nobody looks.
    vec3 back = vec3(0.0);
    vec3 sky = vec3(0.0);
    bool open_ = hit < 0.5 || t > 7.0;
    if (open_ && tSea > 9.0) sky = spSky(rd, drop);
    back = sky;
    if (open_ && tSea < 60.0) {
        vec2 g = ro.xz + rd.xz * tSea;
        vec3 sea = spSea(g, tSea, px * tSea * (1.0 + 0.3 / max(-rd.y, 0.05)), m.hat);
        // The ladder's shade lies on the sea.
        vec2 sh = g - vec2(0.3, 0.5);
        sea *= 1.0 - 0.45 * exp(-dot(sh, sh) * 0.55);
        back = mix(sea, sky + spSoft(gInks[8], 0.5) * 0.12, smoothstep(9.0, 52.0, tSea));
    }
    vec3 col = back;
    if (hit > 0.5) {
        float ao = 0.30 + 0.70 * clamp(open1 / 0.09, 0.0, 1.0);
        vec3 L = normalize(vec3(0.42, 0.72, -0.40));
        vec3 rim = normalize(vec3(0.24, 0.45, 1.0));
        vec3 r = reflect(rd, nn);
        float seen = clamp(dot(nn, -rd), 0.0, 1.0);
        float fre = pow(1.0 - seen, 3.0);
        float dif = max(dot(nn, L), 0.0);
        float wrap = 0.5 + 0.5 * dot(nn, L);
        float back_ = max(dot(nn, rim), 0.0);
        float spec = pow(max(dot(r, L), 0.0), 40.0);
        vec3 base = vec3(0.5);
        vec3 glowC = vec3(0.0);
        float shine = 0.4;
        if (what < 1.5) {
            // The lace: the colours of the sea's own set, another key on every turn, lit in its veins.
            vec4 j = spJulia(at.xy, 22);
            float hue = 0.10 * at.z + 0.055 * j.x - 0.03 * gT;
            float band = 0.5 + 0.5 * cos(2.2 * j.x - gT * 1.2);
            float held_ = step(j.y, 0.0);
            base = mix(spInk(hue), spInk(hue + 0.30), band * band);
            base = mix(base, mix(spInk(hue + 0.45), spSoft(hue + 0.1, 0.7), 0.5 + 0.5 * cos(22.0 * j.z - gT)), held_ * 0.85);
            base = mix(base, base * 0.35 + spFilm(1.4 * seen + 0.3 * at.z, 0.95) * 0.12, gInk);
            // Past the pixel's grasp the set is one line of light.
            float fine = (1.0 - held_) * (1.0 - smoothstep(0.5, 2.5, j.y * length(p) * 0.38 / (px * t)));
            base = mix(base, spSoft(0.88 + 0.08 * at.z, 0.45), 0.85 * max(fine, 0.0));
            float vein = smoothstep(0.10, 0.01, j.z);
            float lamp = sndSpectrum(clamp(0.45 - 0.22 * log(max(length(p), 0.05)), 0.04, 0.9));
            glowC = spInk(hue + 0.15) * (0.10 + 0.50 * lamp + 0.35 * mid * vein) + spSoft(gInks[7], 0.5) * vein * 0.35;
            shine = 0.35 + 0.8 * gInk;
            if (what > 0.5) {
                // Where the slab is cut: lines round the middle, no lace to smear.
                float cutLine = 0.5 + 0.5 * sin(70.0 * log(max(length(p), 0.02)) + 3.0 * gT);
                base = mix(spInk(0.36 + 0.10 * at.z) * 0.35, spInk(0.12 + 0.10 * at.z) * 0.8, cutLine);
                glowC = spInk(0.04 + 0.10 * at.z) * cutLine * (0.05 + 0.40 * lamp);
                shine = 0.9;
            }
        } else if (what < 2.5) {
            // A small eclipse: black, with its corona at the edge.
            base = gInks[2] * 0.05;
            glowC = spSoft(gInks[7], 0.55) * sqr(1.0 - seen) * 1.3;
            shine = 0.3;
        } else if (what < 4.5) {
            base = mix(vec3(0.95, 0.66, 0.22), gInks[4], 0.5 + 0.5 * sin(26.0 * atan(p.y, p.x) + 9.0 * log(length(p)) - 3.0 * gT));
            shine = 1.2;
        } else if (what < 5.5) {
            float gr = nebFbm2(p.xy * 6.0 + p.z, 3.0);
            base = mix(spInk(0.30) * 0.10 + 0.015, spInk(0.18) * 0.32, gr);
            float li = smoothstep(0.55, 0.70, nebValue3(p * 8.0 + 4.0));
            base = mix(base, spInk(0.52) * 0.50, li * smoothstep(0.1, 0.6, nn.y));
            shine = 0.15;
        } else if (what < 6.5) {
            base = mix(gInks[1] * 0.45, spInk(0.02), clamp(at.y * 0.75, 0.0, 1.0));
            glowC = gInks[0] * (0.12 + 0.35 * back_);
        } else if (what < 7.5) {
            base = mix(spInk(0.44) * 0.35, spSoft(gInks[5], 0.65), clamp(at.x, 0.0, 1.0));
            glowC = spInk(0.47) * (0.25 + 0.9 * m.snare) * smoothstep(0.1, 1.0, at.x) + fre * spSoft(0.4, 0.4) * 0.5;
            shine = 1.1;
        } else {
            float me = spMeander(at);
            base = mix(spInk(0.62) * 0.30, spSoft(0.72, 0.75) * 0.75, smoothstep(0.1, 0.6, me));
            glowC = gInks[5] * (0.15 + 0.6 * m.hat) * (1.0 - smoothstep(0.0, 0.25, me));
            shine = 0.2;
        }
        vec3 env = mix(spSoft(gInks[0], 0.75) * 0.55, gInks[4] * 0.45, smoothstep(-0.4, 0.6, r.y));
        col = base * (0.24 + 0.95 * dif + 0.25 * wrap * wrap) * ao * vec3(1.0, 0.97, 0.92);
        col += base * spInk(0.10) * (0.5 - 0.5 * nn.y) * 0.55 * ao;
        col += base * spSoft(gInks[7], 0.6) * back_ * 0.45;
        col += (env * (0.10 + 0.7 * fre) + spec * vec3(1.0, 0.93, 0.8)) * shine * ao;
        col += glowC;
        col = mix(col, back, smoothstep(7.0, 16.0, t) * 0.4);
    }
    col += spSoft(gInks[7], 0.55) * min(glow, 0.35);
    col *= 1.0 - 0.28 * smoothstep(0.7, 2.1, length(uv));
    fragColor = vec4(grade(col), 1.0);
}
