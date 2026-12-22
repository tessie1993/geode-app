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

// Nebula Spiral: a nautilus the size of a moon, afloat over the galaxy it is made of.
//
// The galaxy is a Julia set, laid flat as a sea and seen from low over it (spJulia):
// round its fixed point it winds into itself for ever, so every arm is made of smaller
// galaxies. The one constant behind it wanders, and the whole sea melts from sea-horse
// tails to lightning to lace. The same set is burnt into the shell as its scrimshaw.
//
// The hero is that shell: a tube on a logarithmic curve (spShell), and inside it a stair
// of pearl chambers, each with a lamp, that show where the front of the shell melts back.
// The living animal hangs out of its mouth, hood and arms. In front a dark reef leans in:
// a forking sea fan, a carved brain coral, a spray of crystal. Behind, an eclipse whose
// corona combs banks of dust.
//
// ---- audio ------------------------------------------------------------------
//
//   notes    move the Julia constant: the sea and the scrimshaw regrow as other curls;
//            the shell winds tighter or wider with them
//   kick     a swelling runs down the tube from the oldest chamber to the lip
//   snare    the arms snatch in and fling out, the crystals flare
//   mids     the arms reach; light runs along the shell's engraving
//   spectrum the lamps in the chambers, bass in the great ones, treble in the small
//   hats     the sea's finest filaments glint
//   build    the wall melts back to show the chambers, the sea winds tight, the reef closes
//   drop     the shell uncoils into a wide horn and the galaxy streams out of its mouth
//   section  the palette and the eclipse's colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   0 PULSE    Shell swell      how far the beat bulges the shell
//   1 TEXTURE  Engraving        bare porcelain .. deep ribs and burnt filigree all over
//   2 FLOW     Tentacles        short and still .. long, curling and restless
//   3 TONE     Pearl to ink     pale porcelain .. dark iridescent chrome; turns the hues
//   4 BUILD    Open chambers    a whole shell .. cut through to its lit chambers
//   5 SPACE    Coil             a tight snail .. a wide unrolling horn
//
// Speed is in uTime and uSoundTimeSped. Complexity (uMorph) gives the sea more iterations
// and the fan more forks. Chaos (uWarp, uTurbulence) wrings the sea and the arms. Energy
// scales the reactions. Spawn, Fractal, Life and the layers grow more nautiluses.

#define SP_STEPS 92
#define SP_FAR 15.0
#define SP_SEA -2.0
#define SP_FORKS 8

float gT;
float gKey;
float gWiden;    // the shell's growth per radian
float gTube;     // tube over coil radius
float gCut;      // where the front of the shell is cut away
float gKick;
float gRun;
float gSnatch;
float gReach;
float gCurl;
float gRib;
float gCarve;
float gInk;
float gWring;
float gClose;
int gForks;
float gLace;
float gLamp;
float gWalk;      // how far the chambers have walked
vec2 gC;         // the Julia constant
vec2 gFix;       // its fixed point, the galaxy's heart
mat2 gLean;
mat2 gFace;

// what the last map() found
float gWhat;     // 0 shell outside, 1 its inside, 2 lamp, 3 flesh, 4 gold, 5 rock, 6 fan, 7 crystal, 8 brain coral
vec3 gAt;        // shell: angle back from the lip, share of the tube, side; else local

float spMin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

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
    p -= vec3(0.0, 0.42 + 0.10 * sin(gT * 0.31), 0.0);
    p.xz = gFace * p.xz;
    p.xy = gLean * p.xy;
    return p;
}

/** The shell, its chambers, their lamps, and the animal at its mouth. Coils in xy; the lip looks to -y at +x. */
float spShell(vec3 p) {
    float reachOut = length(p - vec3(0.3, -0.6, 0.0)) - 2.5;
    gWhat = 0.0;
    if (reachOut > 0.4) return reachOut;
    float r = max(length(p.xy), 1e-3);
    float th = atan(p.y, p.x);
    // Angle back from the lip, which stands on the +x axis: 0 at the lip, growing older.
    float back = th < 0.0 ? th + NEB_TAU : th;
    float d = 1e3;
    vec3 at = vec3(0.0);
    float rcAt = 1.0;
    for (int i = 0; i < 4; i++) {
        float a = back + NEB_TAU * float(i);
        float rc = exp(-gWiden * a);
        float swell = 1.0 + 0.22 * gKick * exp(-pow(sin((a * 0.32 - gRun) * NEB_PI) * 2.2, 2.0));
        float tube = gTube * rc * swell;
        vec2 q = vec2(r - rc, p.z * 1.12);
        float e = length(q) - tube;
        if (e < d) {
            d = e;
            at = vec3(a, length(q) / tube, atan(q.y, q.x));
            rcAt = rc;
        }
    }
    float ribs = cos(at.x * 26.0 + 1.4 * cos(at.z)) * 0.5 + 0.5;
    d -= rcAt * gRib * ribs * ribs;
    d -= rcAt * 0.045 * exp(-at.z * at.z * 26.0) * (0.6 + 0.4 * cos(at.x * 13.0));
    gAt = at;
    float thick = 0.045 * rcAt + 0.008;
    float hollow = max(d, -(d + thick));
    float inside = 1e3;
    float what = 1.0;
    if (d < 0.05) {
        // Septa: watch-glass walls bowed away from the lip, with one tube strung through them all.
        const float room = 0.40;
        float ph = (at.x - 1.75) / room - gWalk + 0.55 * at.y * at.y;
        float cell = floor(ph + 0.5);
        float sept = at.x < 1.75 ? 1e3 : (abs(ph - cell) * room * rcAt - 0.012 * rcAt - 0.004) * 0.8;
        float cord = at.x < 1.75 ? 1e3 : at.y * gTube * rcAt - 0.045 * rcAt;
        inside = max(min(sept, cord), d);
        // A lamp hangs in every chamber.
        // The chambers walk out along the shell, each born at the heart and let go behind the animal.
        float mid = (floor(ph) + 0.39 + gWalk) * room + 1.75;
        if (at.x > 1.75) {
            float lamp = length(vec2((at.x - mid) * rcAt, at.y * gTube * rcAt)) - 0.13 * exp(-gWiden * mid);
            if (lamp < inside) {
                inside = lamp;
                what = 2.0;
            }
        }
    }
    // The front melts back in a wavering line.
    float cut = -p.z - gCut - 0.05 * sin(at.x * 5.0 + gT * 0.7) * smoothstep(0.0, 0.2, gCut);
    float shell = max(hollow, cut);
    inside = max(inside, cut + 0.02);
    if (d < -0.6 * thick) gWhat = 1.0;
    if (inside < shell) {
        shell = inside;
        gWhat = what;
    }

    // ---- the lip and the animal: m.x out of the mouth, m.y across from the axis, m.z aside ----
    vec3 m = vec3(-p.y, p.x - 1.0, p.z * 1.12);
    float ring = length(m.yz);
    float lip = length(vec2(ring - gTube, m.x)) - 0.040 - 0.012 * cos(atan(m.z, m.y) * 14.0);
    if (lip < shell) {
        shell = lip;
        gWhat = 4.0;
    }
    if (m.x > -0.6) {
        vec3 h = m - vec3(0.10, 0.18, 0.0);
        float hood = (length(h * vec3(0.95, 1.35, 1.25)) - gTube * 1.02) * 0.72;
        hood = max(hood, -(m.y + 0.12 - 0.55 * m.x));
        float body = length((m - vec3(0.05, -0.10, 0.0)) * vec3(0.8, 1.1, 1.1)) - gTube * 0.78;
        float flesh = spMin(hood, body, 0.08);
        flesh += 0.012 * sin(m.x * 22.0) * sin(m.z * 19.0) * smoothstep(0.1, 0.4, m.y);
        // Arms: strands round the mouth, each of its own length and mind.
        const float n = 11.0;
        float u = m.x - 0.25;
        float out_ = max(u, 0.0);
        vec2 c = m.yz + vec2(0.12, 0.0) - gCurl * vec2(-0.16 * out_ * out_ + 0.12 * out_ * sin(out_ * 2.2 - gT * 0.9), 0.12 * out_ * sin(out_ * 1.7 - gT * 0.7));
        float an = atan(c.y, c.x);
        float id = floor(an / NEB_TAU * n + 0.5);
        float rnd = nebHash1(mod(id + n, n) + 3.0);
        float len = (0.75 + 1.1 * rnd) * gReach;
        float s = clamp(u / len, 0.0, 1.0);
        float fan = 0.17 + (0.16 + 0.30 * rnd) * s * s * gReach - 0.10 * gSnatch * s;
        float aim = (id + 0.32 * (0.3 + s) * gCurl * sin(3.0 * s - gT * (0.7 + rnd) + id * 2.1)) * NEB_TAU / n;
        float arm = length(vec3(max(u - len, 0.0), c - fan * vec2(cos(aim), sin(aim)))) - mix(0.060, 0.012, s);
        arm = max(arm, -u - 0.3) - 0.006 * cos(u * 60.0) * (1.0 - s);
        flesh = spMin(flesh, arm * 0.62, 0.07);
        if (flesh < shell) {
            shell = flesh;
            gWhat = 3.0;
            gAt = vec3(s, rnd, ring);
        }
    }
    return shell * 0.70;
}

/** The brain coral's meander, 0 in the groove. */
float spMeander(vec3 p) {
    vec3 w = p * 7.0 + 0.7 * sin(p.yzx * 6.0 + 1.0);
    return abs(sin(w.x + 1.3 * sin(w.y)) * cos(w.z + 1.1 * sin(w.x * 0.7)) + 0.35 * sin(w.y * 1.6));
}

/** The reef that leans in at the front: a crag with three different growths on it. */
float spReef(vec3 p) {
    vec3 q = p - vec3(0.0, -1.66 + 0.20 * gClose, -2.9);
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
    // Brain coral, right: one boulder carved in meanders.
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
    float d = spShell(spFrame(p));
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

/** The world with lib_grow's twin, children, layers and births, one map call in a loop; only the nautilus is copied. */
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
    for (int i = min(int(uSpawn), 0); i < 6; i++) {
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

vec3 spSoft(float t, float k) {
    return mix(vec3(1.0, 0.95, 0.86), spInk(t), k);
}

/** The galaxy's plane at g, seen from distance t with a pixel `w` wide there. */
vec3 spSea(vec2 g, float t, float w, float hats) {
    vec2 c = g - vec2(0.1, 3.4);
    float r = length(c);
    c += gWring * 0.35 * vec2(sin(c.y * 1.3 + gT * 0.4), sin(c.x * 1.1 - gT * 0.3));
    // Wound round the heart as well: the tails trail.
    c = nebRot(-0.05 * gT + 0.9 * gClose * exp(-r * 0.3)) * c;
    float zoom = 0.14 + 0.16 * gLace;
    vec4 j = spJulia(gFix + c * zoom, 20 + 8 * (gForks - 6) + int(20.0 * smoothstep(20.0, 3.0, t)));
    float px = w * zoom;
    float core = exp(-r * 0.42);
    float bands = 0.5 + 0.5 * cos(j.x * 0.95 - gT * 0.35);
    float hue = 0.045 * j.x - 0.02 * gT;
    vec3 col = mix(spInk(0.40) * 0.12, spInk(hue + 0.10), 0.25 + 0.75 * bands * bands);
    col = mix(col, spSoft(hue + 0.45, 0.75), 0.75 * smoothstep(0.35, 0.02, j.z));
    // Lit as relief, the slope of the escape.
    col *= 0.45 + 0.85 * smoothstep(-0.9, 1.0, j.w);
    // What never left: marbled by the trap alone.
    float held = step(j.y, 0.0);
    col = mix(col, mix(spInk(0.13 + 0.25 * log2(j.z + 0.02)), spSoft(0.86, 0.6), 0.5 + 0.5 * cos(24.0 * j.z - gT * 0.4)) * (0.65 + 0.35 * cos(60.0 * j.z)), held);
    float line = (1.0 - held) * (1.0 - smoothstep(0.3, 1.6, j.y / max(px, 0.0009)));
    col = mix(col, spSoft(0.88, 0.40), line * 0.85);
    col += spInk(hue + 0.25) * hats * 0.7 * exp(-j.y / max(px, 0.0009) * 0.5);
    col = mix(col, spSoft(0.90, 0.45) * 1.1, core * core * 0.85);
    // Beyond the pixel's grasp it settles to its own mean.
    return mix(col, mix(spInk(0.36), spInk(0.12), 0.5 + 0.4 * sin(r * 0.6 - gT * 0.1)) * 0.42, smoothstep(9.0, 34.0, t));
}

/** Banks of dust round an eclipse. */
vec3 spSky(vec3 d, float drop) {
    vec3 q = growBackdrop(d, 0.12);
    float up = q.y;
    vec3 c = mix(spInk(0.08) * 0.62, spInk(0.40) * 0.24 + 0.012, smoothstep(-0.05, 0.50, up));
    vec3 at = normalize(vec3(0.17, 0.43, 1.0));
    vec3 e1 = normalize(cross(vec3(0.0, 1.0, 0.0), at));
    vec2 s = vec2(dot(q, e1), dot(q, cross(at, e1))) / max(dot(q, at), 0.05);
    float r = length(s);
    float an = r > 1e-4 ? atan(s.y, s.x) : 0.0;
    const float R = 0.115;
    // The corona: petals within petals, each ring of them combed the other way.
    float wind = 2.2 * log(max(r / R, 0.2));
    float comb = 0.5 + 0.5 * sin(an * 5.0 + wind + gT * 0.10);
    float comb2 = 0.5 + 0.5 * sin(an * 10.0 - 2.0 * wind - gT * 0.13);
    float comb3 = 0.5 + 0.5 * sin(an * 30.0 + 4.0 * wind + gT * 0.2);
    float cor = exp(-(r - R) * (7.0 - 4.0 * comb)) * (0.35 + 0.40 * comb * comb2 + 0.35 * comb3 * comb2);
    c += mix(spSoft(0.88, 0.45), spInk(0.05 + 0.6 * (r - R)), smoothstep(0.0, 0.35, r - R)) * cor * 1.15;
    vec2 b = vec2(q.x * 1.6, up * 3.2) + vec2(gT * 0.008, 0.0);
    b += 0.5 * (vec2(nebValue2(b * 1.7), nebValue2(b * 1.7 + 9.0)) - 0.5);
    float n1 = nebFbm2(b * 1.5 + 2.0, 4.0);
    float n2 = nebFbm2(b * 1.5 + 2.0 + 0.10 * normalize(at.xy - q.xy + 1e-4), 3.0);
    float bank = smoothstep(0.46, 0.62, n1 + 0.10 - 0.18 * up);
    vec3 cloud = mix(spInk(0.26) * 0.30, spSoft(0.02 + 0.5 * n1, 0.80), clamp(0.35 + 5.0 * (n1 - n2), 0.0, 1.0));
    cloud *= 0.45 + 0.9 * exp(-r * 1.8);
    c = mix(c, cloud, bank * 0.80 * smoothstep(R, R + 0.05, r));
    float px = 2.0 / uResolution.y;
    float moon = 1.0 - smoothstep(R - px, R + px, r);
    vec3 face = spInk(0.36) * (0.05 + 0.12 * nebFbm2(s * 34.0, 3.0)) + 0.01;
    c = mix(c, face, moon);
    c += spSoft(0.95, 0.4) * (1.0 - smoothstep(0.0, 0.006, abs(r - R))) * (0.7 + 0.5 * drop);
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
    float build = m.build * m.build * (3.0 - 2.0 * m.build);
    float drop = 0.0;
    if (st == 3.0) {
        build = 1.0 - smoothstep(0.0, 0.6, x);
        drop = smoothstep(0.0, 0.7, x) * (1.0 - 0.5 * smoothstep(8.0, 16.0, x));
    } else if (st > 3.5) {
        drop = 0.5 * (1.0 - smoothstep(0.0, 1.0, x));
    }
    float mid = clamp(sndShaped(SND_MIDDLE), 0.0, 1.3) * en;
    gKey = nebKeyShift(0.07) + 0.22 * (m.sect - 0.13) + 0.5 * (in0.tone - 0.5);
    gInk = smoothstep(0.45, 1.0, in0.tone);
    float n = SND_NOTE_TIME * 0.33 + gT * 0.06;

    // ---- the Julia constant, by the turn its fixed point gives: a half turn winds two arms, less scatters rings ----
    float turn = 2.955 + 0.045 * sin(n * 0.7) - 0.10 * smoothstep(0.55, 1.0, sin(n * 0.9 + 1.0)) - 0.34 * drop;
    gFix = 0.5 * (1.056 + 0.010 * sin(n * 0.53) + 0.02 * drop) * vec2(cos(turn), sin(turn));
    gC = gFix - spMul(gFix, gFix);

    float coil = in0.space - 0.5;
    gWiden = 0.172 + 0.026 * sin(n) - 0.025 * build + 0.080 * drop + (coil > 0.0 ? 0.26 : 0.16) * coil;
    gTube = (0.52 + 0.04 * sin(n * 0.61 + 1.0) - 0.10 * drop) - 0.16 * coil;
    gCut = mix(0.30 + 0.12 * sin(gT * 0.17), 0.0, max(build, 0.9 * drop));
    gCut = in0.build > 0.5 ? mix(gCut, 0.0, 2.0 * in0.build - 1.0) : mix(0.75, gCut, 2.0 * in0.build);
    gKick = (1.2 * m.kick * en + 0.45) * 3.2 * in0.pulse * in0.pulse;
    gLamp = 0.25 + 1.5 * in0.pulse;
    gRun = 1.1 - 1.1 * fract(m.beats);
    gSnatch = m.snare * en;
    gReach = (0.80 + 0.45 * mid + 0.55 * drop - 0.30 * build) * (0.30 + 0.9 * in0.flow + in0.flow * in0.flow);
    gCurl = 0.1 + 0.8 * in0.flow + 2.0 * in0.flow * in0.flow + 1.5 * in0.chaos;
    gWalk = fract(0.10 * gT + 0.12 * uSoundTimeSped.x);
    gCarve = in0.texture;
    gRib = 0.060 * in0.texture * in0.texture + 0.004;
    gForks = 6 + int(2.0 * in0.detail + 0.5);
    gLace = in0.detail;
    gWring = 3.0 * max(in0.chaos, in0.warp);
    gClose = build;
    gFace = nebRot(0.45 * sin(gT * 0.13) + 0.20);
    gLean = nebRot(0.35 + 0.14 * sin(gT * 0.21) - 0.50 * drop + 0.9 * build);

    vec3 ro;
    vec3 rd;
    camAround(uv, 5.6 - 0.4 * build, CAM_SPIN_UNIT, ro, rd);
    // The rig's circle becomes a slow swing, so the reef stays in front and the eclipse behind.
    float a = uCamTravel * CAM_SPIN_UNIT * CAM_AROUND_GAIN;
    mat2 un = nebRot(a - 0.16 * sin(a));
    ro.xz = un * ro.xz;
    rd.xz = un * rd.xz;
    ro.y += 0.35;
    rd.yz = nebRot(0.10) * rd.yz;
    growEye(ro);

    float px = 1.0 / (uCamFocal * uResolution.y);
    vec3 sky = spSky(rd, drop);
    vec3 back = sky;
    float tSea = rd.y < -0.004 ? (SP_SEA - ro.y) / rd.y : 1e3;
    if (tSea < 60.0) {
        vec2 g = ro.xz + rd.xz * tSea;
        vec3 sea = spSea(g, tSea, px * tSea * (1.0 + 0.3 / max(-rd.y, 0.05)), m.hat);
        // The shell's shade lies on the sea.
        vec2 sh = g - vec2(0.3, 0.5);
        sea *= 1.0 - 0.45 * exp(-dot(sh, sh) * 0.55);
        back = mix(sea, sky + spSoft(0.95, 0.5) * 0.12, smoothstep(9.0, 52.0, tSea));
    }
    vec3 col = back;

    float t = 0.9 + 0.05 * nebDither();
    float hit = 0.0;
    float glow = 0.0;
    float last = min(SP_FAR, tSea);
    for (int i = 0; i < SP_STEPS; i++) {
        if (float(i) >= uSteps) break;
        float d = spMap(ro + rd * t);
        if (gWhat == 2.0) glow += 0.0005 / (0.02 + d);
        if (d < px * t) {
            hit = 1.0;
            break;
        }
        t += d;
        if (t > last) break;
    }
    if (hit > 0.5) {
        vec3 p = ro + rd * t;
        float what = gWhat;
        vec3 at = gAt;
        vec3 nn = vec3(0.0);
        float e = max(0.0014, px * t);
        for (int i = min(int(uSpawn), 0); i < 4; i++) {
            vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            nn += k * spMap(p + k * e);
        }
        nn = normalize(nn);
        float ao = 0.30 + 0.70 * clamp(spMap(p + nn * 0.14) / 0.09, 0.0, 1.0);
        vec3 L = normalize(vec3(0.42, 0.72, -0.40));
        vec3 rim = normalize(vec3(0.24, 0.45, 1.0));
        vec3 r = reflect(rd, nn);
        float seen = max(dot(nn, -rd), 0.0);
        float fre = pow(1.0 - seen, 3.0);
        float dif = max(dot(nn, L), 0.0);
        float wrap = 0.5 + 0.5 * dot(nn, L);
        float back_ = max(dot(nn, rim), 0.0);
        float spec = pow(max(dot(r, L), 0.0), 40.0);
        vec3 base = vec3(0.5);
        vec3 glowC = vec3(0.0);
        float shine = 0.4;
        if (what < 0.5) {
            // Porcelain, the Julia set burnt into it; flames from the keel; a gold thread where the set itself runs.
            float side = abs(at.z);
            vec2 z = gFix + 0.30 * vec2(1.6 * sin(at.x * 0.9), side - 1.25);
            vec4 j = spJulia(z, 26);
            float w = 0.30 * px * t * 1.6 / exp(-gWiden * at.x);
            float burn = 0.5 + 0.5 * cos(j.x * 1.7);
            float jag = burn - 0.5;
            float flame = smoothstep(-0.1, 0.1, sin(at.x * 9.0 + 2.0 * jag) - 1.05 + 1.4 * smoothstep(2.1 + jag, 0.0, side));
            base = mix(vec3(0.97, 0.92, 0.83), spFilm(1.4 * seen + 0.15 * at.x, 0.95) * 0.35, gInk);
            base = mix(base, spInk(0.02 + 0.06 * j.x), (0.15 + 0.75 * burn) * smoothstep(0.12, 0.6, gCarve));
            base = mix(base, spInk(-0.03 + 0.10 * jag) * 0.55 + vec3(0.08, 0.015, 0.0), flame * (1.0 - 0.5 * gInk));
            float inlay = (1.0 - smoothstep(0.006, 0.006 + 2.0 * w, j.y)) * smoothstep(0.05, 0.4, gCarve);
            base = mix(base, vec3(0.98, 0.72, 0.30), inlay);
            glowC = spSoft(0.88, 0.5) * inlay * (0.10 + 1.0 * mid * (0.5 + 0.5 * sin(at.x * 3.0 - gT * 2.2)));
            shine = 0.55 + 0.5 * inlay + 0.8 * gInk;
        } else if (what < 1.5) {
            base = spFilm(seen * 1.0 + at.x * 0.10 + 0.2, 0.55);
            float lamp = sndSpectrum(clamp(0.05 + 0.085 * at.x, 0.05, 0.9));
            glowC = spInk(0.90 + 0.07 * at.x) * gLamp * (0.20 + 0.55 * lamp) * smoothstep(1.3, 2.2, at.x);
            shine = 0.7;
        } else if (what < 2.5) {
            float lamp = sndSpectrum(clamp(0.05 + 0.085 * at.x, 0.05, 0.9));
            base = vec3(1.0, 0.95, 0.85);
            glowC = spSoft(0.88 + 0.07 * at.x, 0.65) * (0.55 + 0.9 * lamp);
        } else if (what < 3.5) {
            float spot = nebValue3(p * 13.0);
            base = mix(spInk(0.03) * 0.75 + 0.06, spSoft(0.96, 0.65), smoothstep(0.35, 0.65, spot));
            base = mix(base, spInk(0.12 + 0.35 * at.x), at.x);
            glowC = spInk(0.08 + 0.4 * at.x) * 0.60 * at.x * (0.3 + 0.7 * mid) + spInk(0.02) * fre * 0.35;
        } else if (what < 4.5) {
            base = vec3(0.98, 0.74, 0.34);
            shine = 1.2;
        } else if (what < 5.5) {
            float gr = nebFbm2(p.xy * 6.0 + p.z, 3.0);
            base = mix(spInk(0.30) * 0.10 + 0.015, spInk(0.18) * 0.32, gr);
            float li = smoothstep(0.55, 0.70, nebValue3(p * 8.0 + 4.0));
            base = mix(base, spInk(0.52) * 0.50, li * smoothstep(0.1, 0.6, nn.y));
            shine = 0.15;
        } else if (what < 6.5) {
            base = mix(spInk(0.12) * 0.45, spInk(0.02), clamp(at.y * 0.75, 0.0, 1.0));
            glowC = spInk(0.05) * (0.12 + 0.35 * back_);
        } else if (what < 7.5) {
            base = mix(spInk(0.44) * 0.35, spSoft(0.50, 0.65), clamp(at.x, 0.0, 1.0));
            glowC = spInk(0.47) * (0.25 + 0.9 * m.snare) * smoothstep(0.1, 1.0, at.x) + fre * spSoft(0.4, 0.4) * 0.5;
            shine = 1.1;
        } else {
            float me = spMeander(at);
            base = mix(spInk(0.62) * 0.30, spSoft(0.72, 0.75) * 0.75, smoothstep(0.1, 0.6, me));
            glowC = spInk(0.50) * (0.15 + 0.6 * m.hat) * (1.0 - smoothstep(0.0, 0.25, me));
            shine = 0.2;
        }
        vec3 env = mix(spSoft(0.05, 0.75) * 0.55, spInk(0.42) * 0.45, smoothstep(-0.4, 0.6, r.y));
        col = base * (0.24 + 0.95 * dif + 0.25 * wrap * wrap) * ao * vec3(1.0, 0.97, 0.92);
        col += base * spInk(0.10) * (0.5 - 0.5 * nn.y) * 0.55 * ao;
        col += base * spSoft(0.90, 0.6) * back_ * 0.45;
        col += (env * (0.10 + 0.7 * fre) + spec * vec3(1.0, 0.93, 0.8)) * shine * ao;
        col += glowC;
        col = mix(col, back, smoothstep(7.0, 16.0, t) * 0.4);
    }
    col += spSoft(0.90, 0.55) * min(glow, 0.35);
    // The stream: what the shell pours out on the drop, winding from its mouth down into the sea.
    if (drop > 0.01 && !(hit > 0.5 && t < 4.0)) {
        vec2 q = uv - vec2(0.16, -0.10);
        float dn = clamp(-q.y, 0.0, 1.2);
        float mid_ = 0.16 * sin(dn * 6.0 - gT * 1.1) * dn - 0.25 * dn * dn;
        float s = (q.x - mid_) / (0.02 + 0.13 * dn);
        float threads = 0.5 + 0.5 * sin(s * 5.0 + 9.0 * dn - gT * 5.0 + 3.0 * nebValue2(vec2(s * 2.0, dn * 7.0 - gT * 1.4)));
        float body = exp(-s * s * 1.4) * smoothstep(0.0, 0.08, dn) * smoothstep(0.95, 0.45, dn);
        col += mix(spSoft(0.90, 0.5), spInk(0.12), clamp(dn * 1.3, 0.0, 1.0)) * body * threads * threads * drop * 0.75;
    }
    col *= 1.0 - 0.28 * smoothstep(0.7, 2.1, length(uv));
    fragColor = vec4(grade(col), 1.0);
}
