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
//#include lib_dive

// Dive Show: the whole show in one flight. Five worlds on a string - girders, cut stones, caps, gimbals and mandalas -
// flown on five paths - straight past, serpent, helix, breathing accordion, and round the great one in an orbit.
//
// Worlds and paths change together but out of step, two paths on for every world, so all twenty-five pairings come round
// before any repeats. Nothing is cut: every world is a hall, and at either end its forms fold back into the wall, the wall
// goes into pleats within pleats, and out of the pleats the next world unfolds.
//
// Fractal family: likeness on likeness. Each form carries smaller copies of itself: crosses on the tips of crosses, stones on
// the corners of stones, caps under caps, hoops in hoops, whorls in whorls. The walls are carved with the same five figures by
// one rule: a figure in every square, and one in every square turned half round and cut in two, over and over. The halls are
// conformal, so the carving grows with the hall and is never stretched.
//
// ---- audio ------------------------------------------------------------------
//
//   bars, bass   carry the flight: it lingers by the great form in each hall and hurries through the passage
//   bass         opens the caps and petals and swells the great form
//   kick         a ring of light and swelling runs out from the eye, along the walls and over every form
//   snare        knocks the forms a notch round
//   mids         turn the gimbals, the stones and the petals, and make the colours stream along the walls
//   hats         glint on the stones and light the inlaid lines
//   notes        each lights the forms that have its number
//   build        bar by bar a second crowd of forms comes out of the walls and the children on every form grow
//   drop         the walls draw far back and leave two cages of lace, one round the other, in the figures of the next two
//                worlds, turning against each other; the flight falls half a world further
//   drops, sections, runs of sixteen onsets    pass on to the next of the piece's six palettes
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Kick, TEXTURE Carving, FLOW Flight path, TONE Palette, BUILD Forms, SPACE Halls
//
// Speed runs the clocks. Morph opens and turns the forms, Warp and Turbulence wring the walls, Spawn and Fractal grow the
// great form and the children, Front layer adds glow, Back layer lights the distance, Detail the search along the ray.
//
// Written from the geometry; no code was taken from any published shader.

#define SH_TAU 6.2831853
#define SH_STEPS 92
#define SH_INKS 16
#define SH_LONG 7.0
#define SH_CELL 1.40
#define SH_SHELL 2.1

vec3 gInk[2 * SH_INKS];  // this world's stretch of the palette, then the next world's
float gNext;
float gHome;        // the number of the world the flight is in, 0..24
float gWide;        // how far a hall opens past its passage
float gLen;         // the length of one world along the way
float gOpen;        // the drop: how far the walls have drawn back
float gGirth;
float gGrow;        // how large the children on every form have grown
float gPleat;
float gTurn;        // the mids' clock
float gBloom;
float gNotch;
float gBent;        // Warp and Turbulence: how far the walls are wrung
float gHero;
vec2 gLean;         // where the flight is round the middle of this hall, and where it comes into the next
float gCrowd;       // how far the second crowd of forms has come out
float gRing;
float gRingOn;
vec3 gEye;

float oPart;        // 0 wall, 1 body, 2 trim
float oKind;
float oId;
float oSize;
vec3 oAt;

/** The palette a little way t along from its start for this world, 0..0.8, passing into the next world's as gNext goes to 1. */
vec3 ink(float t) {
    t = clamp(t / 0.8, 0.0, 0.999) * float(SH_INKS - 1);
    int i = int(t);
    vec3 a = mix(gInk[i], gInk[i + 1], t - float(i)), b = mix(gInk[SH_INKS + i], gInk[SH_INKS + i + 1], t - float(i));
    return mix(a, b, gNext);
}
/** How far the colours at s worlds on have passed from this world's to the next's: they change in the passage. */
float passed(float s) { return smoothstep(0.5, 1.0, s); }
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, s, -s, c); }
float tri(float x) { return abs(fract(x) - 0.5) * 2.0; }
float hash(vec2 p) {
    vec3 q = fract(p.xyx * vec3(0.1731, 0.3119, 0.2473));
    q += dot(q, q.yzx + 19.71);
    return fract((q.x + q.z) * q.y);
}

/** Where the middle of the way lies, s worlds on from the start of this one. */
vec2 axis(float s) {
    float a = SH_TAU * (gHome + s) / 5.0;
    return vec2(1.05 * sin(2.0 * a), 0.75 * cos(3.0 * a));
}

/** How far out of the wall the forms of a world stand, x of the way through it: at either end they have all folded in. */
float risen(float x) { return smoothstep(0.03, 0.24, x) * smoothstep(0.97, 0.76, x); }

/** The five worlds' figures in a square of half-side 1, g folded into its corner: a frame of girders, a cut stone, a round, linked hoops, a flower. Below 0 inside. */
float figure(vec2 g, float kind) {
    if (kind < 0.5) return 0.80 - max(g.x, g.y);
    if (kind < 1.5) return max((g.x + g.y) * 0.7071, max(g.x, g.y)) - 0.86;
    float r = length(g);
    if (kind < 2.5) return r - 0.88;
    // Hoops so wide that each runs through its neighbours.
    if (kind < 3.5) return min(abs(r - 1.12), min(abs(length(vec2(2.0 - g.x, g.y)) - 1.12), abs(length(vec2(g.x, 2.0 - g.y)) - 1.12))) - 0.13;
    float q = g.x * g.y / max(r * r, 1e-3);
    return r - 0.96 + 0.42 * abs(1.0 - 8.0 * q * q);
}

/**
 * What a wall is carved with: one figure in every square, and in every square turned half round and cut in two again, so the
 * figures stand on one another's middles and in one another's gaps. x: the height, 0..1.6. y: how much of it is small. z: an outline.
 */
vec3 carved(vec2 e, float kind, float foot) {
    float h = 0.0, small = 0.0, line = 0.0, a = 1.0, fr = 1.0;
    for (int i = 0; i < (kind < 0.5 ? 4 : 6); i++) {
        float on = smoothstep(0.42, 0.14, foot * fr);
        if (on <= 0.0) { h += 0.3 * a; break; }
        vec2 g = 2.0 * abs(fract(e) - 0.5);
        float r = length(g), rim = figure(g, kind), f;
        if (kind < 0.5) f = 0.40 * smoothstep(0.40, -0.16, rim);
        else if (kind < 1.5) f = clamp(-1.7 * rim, 0.0, 0.85);
        else if (kind < 2.5) { f = clamp(-1.29 * rim * (r + 0.88), 0.0, 1.0); f *= 2.0 - f; }
        else if (kind < 3.5) f = 0.55 * smoothstep(0.34, -0.13, rim);
        else { f = clamp(-1.6 * rim, 0.0, 1.0); f *= (2.0 - f) * (0.4 + 0.6 * r); }
        h += a * mix(0.4, f, on);
        small = max(small, on * f * float(i) / 5.0);
        line = max(line, on * smoothstep(0.05 + 2.0 * foot * fr, 0.0, abs(rim)) * (1.0 - (kind < 0.5 ? 0.20 : 0.10) * float(i)));
        e = vec2(e.x - e.y, e.x + e.y) + 0.5;
        fr *= 1.4142; a *= kind < 0.5 ? 0.42 : 0.60;
    }
    return vec3(h, small, line);
}

/**
 * One form of the world `kind`, standing on y = 0 and about one unit high, and its smaller likenesses on it. h: its own number, 0..1.
 * part: 1 the body, 2 the trim. at: a place on it, for the colours.
 */
float form(vec3 v, float kind, float h, float foot, out float part, out vec3 at) {
    float d = 1e3, s = 1.0;
    part = 1.0; at = v;
    vec3 c = v - vec3(0.0, 0.5, 0.0);
    if (kind < 0.5) {
        // Girders: a cross, with a cross on each of its tips, and so on.
        c.xz = rot(0.4 * gNotch + 0.25 * gTurn * (h - 0.5)) * c.xz;
        float a = 0.27;
        for (int i = 0; i < 4; i++) {
            c = abs(c);
            if (c.y > c.x) c.xy = c.yx;
            if (c.z > c.x) c.xz = c.zx;
            vec2 b = abs(c.yz) - 0.042 * gGirth;
            float e = max(max(b.x, b.y), c.x - a) / s;
            // The web of the girder is cut out.
            float knot = (c.x + c.y + c.z - 0.125 * gGirth) * 0.57735 / s;
            if (e < d) { d = e; part = 1.0; at = vec3(c.x * 3.0, c.y * 9.0, float(i)); }
            if (knot < d) { d = knot; part = 2.0; at = vec3(c.x * 5.0, c.y * 5.0, float(i)); }
            c.x -= a;
            float k = 2.05 / (i == 0 ? 1.0 : gGrow);
            c *= k; s *= k;
            if (0.30 / s < foot) break;
        }
    } else if (kind < 1.5) {
        // Cut stones: an eight-sided one with its corners off, and a smaller one turned on each corner.
        c.xz = rot(0.5 * gNotch + h * 3.0 + 0.2 * gTurn) * c.xz;
        for (int i = 0; i < 4; i++) {
            c = abs(c);
            if (c.y > c.x) c.xy = c.yx;
            if (c.z > c.x) c.xz = c.zx;
            float oct = (c.x + c.y + c.z - 0.34 * gGirth) * 0.57735;
            float cut = max(c.x - 0.255 * gGirth, (c.x + max(c.y, c.z) - 0.31 * gGirth) * 0.7071);
            float e = max(oct, cut) / s;
            if (e < d) { d = e; part = i == 1 ? 2.0 : 1.0; at = vec3(c.y * 4.0, c.z * 4.0, float(i)); }
            c.x -= 0.31 * gGirth;
            c.yz = rot(0.7854 + 0.35 * sin(0.5 * gTurn + float(i))) * c.yz;
            float k = 2.1 / (i == 0 ? 1.0 : gGrow);
            c *= k; s *= k;
            if (0.30 / s < foot) break;
        }
    } else if (kind < 2.5) {
        // Caps: a stem and its cap, and seven smaller ones leaning out from under it.
        c = v;
        for (int i = 0; i < 3; i++) {
            float tall = 0.66;
            float r = length(c.xz);
            float bend = 0.03 * sin(5.0 * c.y + 6.0 * h);
            float st = length(vec2(r - bend, max(max(c.y - tall, -c.y - 0.05), 0.0))) - (0.040 + 0.045 * (1.0 - smoothstep(0.0, 0.6, c.y))) * gGirth;
            float y = c.y - tall, big = 0.36 * mix(0.85, 1.15, gBloom);
            float dome = length(vec2(r, y * 1.6 - 0.25 * r * r)) - big * (1.0 + 0.055 * cos(8.0 * atan(c.z, c.x) + 9.0 * h));
            float under = 0.06 + 0.35 * r - y * 1.2 - 0.10;
            float cap = max(dome, under * 0.8) * 0.74;
            if (st / s < d) { d = st / s; part = 2.0; at = vec3(c.y * 3.0, atan(c.z, c.x), float(i)); }
            if (cap / s < d) { d = cap / s; part = under * 0.8 > dome ? 2.0 : 1.0; at = vec3(r / big, atan(c.z, c.x), float(i)); }
            float w = SH_TAU / 7.0, a = atan(c.z, c.x) + 1.3 * h + 0.3 * gNotch;
            a -= w * floor(a / w + 0.5);
            c = vec3(r * cos(a) - 0.045, c.y - 0.20, r * sin(a));
            c.xy = rot(0.98) * c.xy;
            float k = 2.35 / (i == 0 ? 1.0 : gGrow);
            c *= k; s *= k;
            if (0.40 / s < foot) break;
        }
        d *= 0.85;
    } else if (kind < 3.5) {
        // Gimbals: hoop within hoop, each on an axle in the last, and a stone at the hub.
        float R = 0.47, sp = gTurn + 6.0 * h;
        for (int i = 0; i < 5; i++) {
            float f = float(i);
            c.xy = rot(1.1) * c.xy;
            c.yz = rot((0.35 + 0.14 * f) * sp + 0.5 * gNotch) * c.yz;
            float r = length(c.xy);
            float big = R / 0.47, band = 0.021 * gGirth * big;
            float w = SH_TAU / 10.0, a = atan(c.y, c.x);
            a -= w * floor(a / w + 0.5);
            // The rim swells between its studs.
            vec2 b = abs(vec2(r - R, c.z)) - vec2(0.010 * big, band * (0.72 + 0.28 * cos(SH_TAU * a / w)));
            float e = length(max(b, 0.0)) + min(max(b.x, b.y), 0.0) - 0.004;
            float rail = length(vec2(r - R, abs(c.z) - band * (0.72 + 0.28 * cos(SH_TAU * a / w)))) - 0.009 * big * (0.4 + 0.6 * gGrow);
            if (e < d) { d = e; part = 1.0; at = vec3(a / w, c.z / (2.0 * band), f); }
            if (rail < d) { d = rail; part = 2.0; at = vec3(a * 4.0, 0.0, f); }
            R *= 0.80;
        }
        c = abs(c);
        float e = (c.x + c.y + c.z - 0.11) * 0.57735;
        if (e < d) { d = e; part = 2.0; at = vec3(c.x * 9.0, 0.0, 5.0); }
    } else {
        // The mandala: whorl in whorl of petals, each smaller and turned half a petal on.
        float r = length(v.xz), a0 = atan(v.z, v.x);
        float R = 0.46, lift = 0.06;
        for (int i = 0; i < 5; i++) {
            float f = float(i), w = SH_TAU / 8.0;
            float a = a0 + 0.5 * w * f + (0.12 * gTurn + 0.3 * gNotch) * (mod(f, 2.0) - 0.5) * 2.0;
            a -= w * floor(a / w + 0.5);
            vec3 q = vec3(r * cos(a), v.y - lift, r * sin(a));
            q.x -= 0.56 * R;
            q.xy = rot(-0.30 - 0.22 * f + 0.55 * (gBloom - 0.5)) * q.xy;
            q.y -= 0.7 * q.x * q.x / R + 0.10 * R * (1.0 - tri(q.z / (0.44 * R) + 0.5)) ;
            vec2 b = vec2(q.x / (0.56 * R), q.z / (0.30 * R * gGirth));
            float e = (length(b) - 1.0) * 0.28 * R;
            e = max(e, abs(q.y) - 0.045 * R) * 0.8;
            if (e < d) { d = e; part = mod(f, 2.0) < 0.5 ? 1.0 : 2.0; at = vec3(b * 0.9, f); }
            lift += 0.20 * R;
            R *= mix(0.60, 0.74, gGrow);
        }
        float core = length(v - vec3(0.0, lift, 0.0)) - 0.35 * R;
        if (core < d) { d = core; part = 2.0; at = vec3(0.0, 0.0, 5.0); }
    }
    return d;
}

float map(vec3 p, float foot) {
    float s = p.z / gLen;
    vec3 q = vec3(p.xy - axis(s), p.z);
    // The way is a string of halls: 1 / R is a plain cosine, so the wall's own ruler has a closed form too.
    float sn = sin(0.5 * SH_TAU * s);
    float R = 1.0 / (1.0 - gWide * sn * sn);
    float u = SH_LONG * (s + gWide / (2.0 * SH_TAU * (1.0 - 0.5 * gWide)) * sin(SH_TAU * s));
    float r = length(q.xy), rho = r / R;
    float th = atan(q.y, q.x) + 0.55 * sin(SH_TAU * s) + gBent * sin(2.0 * SH_TAU * u / SH_LONG + 0.5 * gTurn);
    // The wall, pleated where one world folds into the next, folds in folds.
    float x = fract(u / SH_LONG), folded = 1.0 - risen(x);
    float zig = u * 2.0 + 0.22 * tri(th * 8.0 / SH_TAU + 0.5);
    float pl = (0.11 * tri(zig) + 0.045 * tri(zig * 3.0 + 0.3 * tri(th * 24.0 / SH_TAU)) * smoothstep(0.10, 0.03, foot / R)) * gPleat * (0.12 + 0.88 * folded);
    float wallAt = mix(1.0, 4.3, gOpen);
    float far = log(length(q.xy) + 0.3 + abs(p.z - gEye.z) * 0.5);
    float ringAt = gRingOn * exp(-6.0 * pow(far - gRing, 2.0));
    float best = (wallAt - rho - pl * mix(1.0, 2.5, gOpen)) * R;
    // Its carving, looked at only from near by.
    float deep = 0.10 * mix(1.0, 3.0, gOpen);
    if (best < 3.6 * deep * R) {
        float wk = mod(gHome + floor(u / SH_LONG), 5.0);
        best = (best - deep * risen(x) * R * carved(vec2(th * 8.0 / SH_TAU, u * 1.2857143), wk, foot * 1.27 / (R * wallAt)).x) * 0.66;
    } else best -= 2.5 * deep * R;
    oPart = 0.0; oKind = mod(gHome + floor(s), 5.0); oAt = vec3(u, th, rho); oId = 0.0; oSize = R * wallAt;
    // The drop: the wall draws far back and leaves cages of lace standing, one round the other, each in the figures of another
    // world. The hall of girders has a cage of its own at all times: square bars, braced crosswise, and braced again.
    float hall = mod(gHome + floor(u / SH_LONG), 5.0), frame = hall < 0.5 && rho < 1.5 ? 1.0 : 0.0, stand = max(gOpen, frame * risen(x));
    if (stand > 0.02) {
        float k = rho > 1.5 ? 1.0 : 0.0, sh = k > 0.5 ? SH_SHELL : 1.0 - 0.11 * frame, square = 0.7853982 * sh * R;
        float dr = abs(rho - sh) * R, d = dr - 0.1 * square;
        if (d < 0.10 * square) {
            float ck = frame > 0.5 ? 0.0 : mod(hall + 1.0 + k, 5.0), fr = 1.0, thick = (0.042 - 0.010 * frame) * square * stand * gGirth, was = d;
            vec2 e = vec2(th * 8.0 / SH_TAU + (k - 0.5) * 0.25 * gTurn * (1.0 - frame), u * 1.2857143);
            d = 1e3;
            for (int i = 0; i < 2 + int(2.0 * frame); i++) {
                vec2 g = 2.0 * abs(fract(e) - 0.5);
                float dl = abs(figure(g, ck)) * 0.5 / fr * square * 0.8;
                float th_ = thick * smoothstep(0.4, 1.4, thick / foot);
                float l = mix(length(vec2(dl, dr)), max(dl, dr), frame) - th_;
                if (l < d) { d = l; if (l < best) { oPart = mod(float(i), 2.0) < 0.5 ? 3.0 : 4.0; oAt = vec3(e, float(i)); oKind = ck; oId = 0.1 * float(i); oSize = square * 0.5; } }
                e = vec2(e.x - e.y, e.x + e.y) + 0.5;
                fr *= 1.4142; thick *= mix(0.55, 0.66, frame);
            }
            d = max(d * 0.8, was);
        }
        best = min(best, d);
    }
    float home = floor(s);
    for (int c = 0; c < 3; c++) {
        // The second crowd on the wall comes up bar by bar in a build and goes in again after it.
        if (c == 2 && gCrowd < 0.03) break;
        vec3 v;
        float size, kind, id, edge = 1e3;
        if (c != 1) {
            // The forms on the wall; six or eight round it, every other row half a step on.
            float gap = (0.52 - rho) * R;
            if (gap > 0.03 * R) { best = min(best, gap + 0.10 * R); continue; }
            if (rho > 1.2) { best = min(best, (rho - 1.05) * R); continue; }
            float n = floor((floor(u / SH_CELL) + 0.5) * SH_CELL / SH_LONG);
            kind = mod(gHome + n, 5.0);
            float N = kind > 0.5 && kind < 1.5 ? 8.0 : 6.0;
            float w = SH_TAU / N, sec = floor(th / w + 0.5 * float(c / 2) + 0.5) - 0.5 * float(c / 2), a = th - sec * w;
            sec = mod(sec, N);
            float st = 0.5 * mod(floor(sec), 2.0);
            float zc = floor(u / SH_CELL + st), lz = u / SH_CELL + st - zc - 0.5;
            float up = risen(fract((zc + 0.5 - st) * SH_CELL / SH_LONG));
            if (up < 0.03) { best = min(best, ((0.5 - abs(lz)) * SH_CELL + 0.32) * R); continue; }
            id = hash(vec2(sec, mod(zc + 5.0 * gHome, 125.0)));
            vec2 l = rho * vec2(cos(a), sin(a));
            size = 0.50 * mix(0.75, 1.12, gGirth - 0.4) * up * (0.66 + 0.34 * id) * (c == 2 ? 0.95 * gCrowd : 1.0);
            v = vec3(l.y, 1.02 - l.x, lz * SH_CELL) / size;
            // Caps lean over, down the hall, so their stems and gills are seen.
            if (kind > 1.5 && kind < 2.5) v.yz = rot(0.75 + 0.4 * id) * v.yz;
            size *= R;
            // The forms keep well clear of the borders between them, so a step may go a little over.
            edge = min((0.5 - abs(lz)) * SH_CELL + 0.32, (0.5 * w - abs(a)) * rho + 0.10) * R;
        } else {
            // The great one in the middle of each hall.
            kind = mod(gHome + home, 5.0);
            size = 2.0 * gHero * (kind > 1.5 && kind < 2.5 ? 0.86 : 1.0);
            v = vec3(q.xy, q.z - (home + 0.5) * gLen) / size;
            id = 0.37;
            if (kind > 3.5) v = vec3(v.x, -v.z + 0.12, v.y); else {
                // The tree of caps stands across the line from the flight, so it is always seen from the side.
                float lean = kind > 1.5 && kind < 2.5 ? -(home < 0.5 ? gLean.x : gLean.y) : 0.35 * sin(0.4 * gTurn + kind);
                v.xy = rot(lean) * v.xy; v.y += 0.5;
            }
        }
        float hull = (length(v - vec3(0.0, 0.5, 0.0)) - 0.72) * size;
        if (hull > 0.12 * size) { best = min(best, min(hull, edge)); continue; }
        float part; vec3 at;
        float d = form(v, kind, id, foot / size, part, at) * size * 0.8 - (kind < 0.5 || (kind > 2.5 && kind < 3.5) ? 0.012 : 0.045) * ringAt * size;
        if (d < best) { best = d; oPart = part; oKind = kind; oAt = at; oId = id; oSize = size; }
        best = min(best, edge);
    }
    return max(best * 0.92, 0.07 - length(p - gEye));
}

/** Which of the five paths is flown in hall `num`: it changes from hall to hall, out of step with the worlds. */
float wayOf(float num) { return mod(2.0 * num + floor(num / 5.0), 5.0); }

/** Where the flight is round the middle of hall `num`, f of the way through it. */
float bearing(float num, float f, float flow) {
    num = mod(num, 25.0);
    float way = wayOf(num), a = 2.4 * num;
    if (way > 0.5 && way < 1.5) a += flow * 1.3 * sin(SH_TAU * 1.5 * f);          // the serpent
    else if (way > 1.5 && way < 2.5) a += flow * SH_TAU * (f - 0.5);              // the helix
    else if (way > 3.5) a += flow * SH_TAU * smoothstep(0.22, 0.80, f);           // round the great one
    return a;
}

/** The flight's place, s worlds on. */
vec3 path(float s, float flow) {
    float n = floor(s), f = s - n, num = gHome + n, way = wayOf(num), a = bearing(num, f, flow);
    float swell = sin(0.5 * SH_TAU * f); swell *= swell;
    float w = 0.44 / (1.0 - gWide);
    if (way > 2.5 && way < 3.5) w *= 0.98 + 0.14 * flow * sin(SH_TAU * 3.0 * f);  // the accordion, drawn in and out
    return vec3(axis(s) + w * swell * vec2(cos(a), sin(a)), s * gLen);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float hat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * live;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + SND_BAR_PHASE;
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pump = 2.0 * k0;

    // The dive: it lingers in each hall and hurries through each passage.
    float Z = 0.26 * bars + 0.05 * bt + 0.06 * uCamDolly + 0.55 * open_;
    gHome = floor(Z);
    float f = Z - gHome;
    f += 0.42 * sin(SH_TAU * f) / SH_TAU;
    gHome = mod(gHome, 25.0);

    // The piece's six palettes (lib_dive), changed where they always were: on drops, on sections and after every run of
    // onsets. The place in their order glides, so one passes into the next: over about half a second on a drop or a
    // section, and at the end of a run by an eighth on each of its last eight onsets.
    float runs = SND_ONSET_COUNT / DIVE_PAL_ONSETS;
    float order = floor(runs) + max(2.0 * fract(runs) - 1.0, 0.0) + sect + open_;
    int was = dive_palSlot(floor(order)), now = dive_palSlot(floor(order) + 1.0);
    float glide = fract(order);
    for (int i = 0; i < 2 * SH_INKS; i++) {
        float t = 0.8 * float(i % SH_INKS) / float(SH_INKS - 1) + 0.2 * mod(gHome + float(i / SH_INKS), 5.0) + 0.8 * (k3 - 0.5);
        vec3 c = clamp(mix(dive_cpal(t, was), dive_cpal(t, now), glide), 0.0, 1.0);
        // Their hues, driven to the full: the middle greys go out of them.
        c -= 0.85 * min(c.r, min(c.g, c.b));
        c *= mix(1.0, 0.95 / max(max(c.r, max(c.g, c.b)), 0.2), 0.7);
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.5);
        gInk[i] = mix(c, pal(t), mix(0.15, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    gWide = mix(0.32, 0.72, k5) + 0.055 * (1.0 - abs(2.0 * k5 - 1.0));
    gLen = SH_LONG / (1.0 - 0.5 * gWide);
    gOpen = open_;
    gGirth = mix(0.6, 1.4, k4);
    gGrow = clamp(mix(0.55, 0.95, k4) + 0.10 * climb * held + 0.2 * uFractal + 0.2 * open_, 0.4, 1.12);
    gCrowd = clamp(0.28 * climb * held, 0.0, 1.0);
    gPleat = 2.0 * k1;
    gTurn = 0.6 * mt + 0.4 * bars + 0.6 * pump * (mids - 0.4);
    gBent = 0.22 * (uWarp + uTurbulence);
    gBloom = clamp(0.5 + 0.55 * pump * (bass - 0.45) + 0.5 * uMorph, 0.0, 1.3);
    gNotch = pump * snare + 0.6 * uMorph;
    gHero = (0.62 + 0.04 * climb * held + 0.18 * open_ + 0.05 * uSpawn) / (1.0 - gWide) * 0.40 * mix(0.72, 1.18, k4) * (1.0 + 0.10 * (1.0 - abs(2.0 * k4 - 1.0)) * 0.5) * (1.0 + 0.06 * pump * (bass - 0.4));
    gRing = mix(2.6, -1.2, kick);
    gRingOn = pump * smoothstep(0.02, 0.35, kick);

    float flow = 2.0 * k2;
    gLean = vec2(bearing(gHome, f, flow), bearing(gHome + 1.0, 0.0, flow));
    vec3 ro = path(f, flow);
    ro.xy += 0.05 * vec2(sin(0.9 * bars), cos(0.7 * bars));
    vec3 ahead = path(f + 0.17, flow);
    vec3 great = vec3(axis(0.5), 0.5 * gLen);
    float way = wayOf(gHome);
    float look = smoothstep(0.04, 0.22, f) * smoothstep(way > 3.5 ? 0.74 : 0.54, way > 3.5 ? 0.54 : 0.34, f);
    vec3 fw = normalize(mix(normalize(ahead - ro), normalize(great - ro), 0.8 * look));
    // It leans into the bend.
    vec3 later = path(f + 0.24, flow);
    vec2 bend = (later.xy - ahead.xy) - (ahead.xy - ro.xy) * 0.07 / 0.17;
    float roll = clamp(0.55 * bend.x, -0.6, 0.6) + 0.18 * sin(0.4 * bars);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.80, 0.66, open_);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));
    gEye = ro;

    float most = clamp(uSteps * 0.62, 44.0, float(SH_STEPS));
    float t = 0.08, hitT = -1.0, used = 0.0, eps = 0.001, air = 1.0, halo = 0.0, size = 1.0;
    vec3 nrm = vec3(0.0), p = ro, base = ro, loc = vec3(0.0);
    float part = 0.0, kind = 0.0, id = 0.0;
    int tap = -1;
    for (int i = 0; i < SH_STEPS + 6; i++) {
        vec3 kx = vec3(0.0);
        if (tap >= 0) {
            kx = vec3(tap == 0 || tap == 3 ? 1.0 : -1.0, tap == 2 || tap == 3 ? 1.0 : -1.0, tap == 1 || tap == 3 ? 1.0 : -1.0);
            p = tap == 4 ? base + nrm * 0.10 * size : base + kx * eps;
        } else p = ro + rd * t;
        float d = map(p, px * t);
        if (tap >= 0) {
            // The fifth look is for the open air over the place.
            if (tap == 4) { air = clamp(d / (0.08 * size), 0.0, 1.0); break; }
            nrm += kx * d;
            if (++tap > 3) nrm = normalize(nrm);
            continue;
        }
        used += 1.0;
        if (oPart > 0.5) halo += exp(-max(d, 0.0) / (0.02 + 0.03 * t)) * 0.05;
        // The longer the search has gone on, the sooner it is content: a grazed edge is a surface, not a hole.
        if (d < px * t * 0.6 + min(px * t * 0.10 * max(used - 44.0, 0.0), 0.022) + 0.0002) {
            hitT = t; base = p; tap = 0; eps = 1.5 * px * t + 0.0002;
            loc = oAt; part = oPart; kind = oKind; id = oId; size = min(oSize, 1.5);
            continue;
        }
        t += d;
        if (t > 26.0 || used > most) break;
    }

    float seen = hitT > 0.0 ? hitT : t;
    float s = (ro.z + rd.z * seen) / gLen;
    // What is far off is lost in the light of the world it stands in. That light is a slow whirl, brightest in its heart, and at the drop it is all there is.
    gNext = passed((ro.z + rd.z * min(seen, 7.0)) / gLen) * (1.0 - open_);
    vec3 end = normalize(vec3(axis(f + 0.7), (f + 0.7) * gLen) - ro);
    vec2 to = vec2(dot(rd - end, rt), dot(rd - end, up));
    float tr = length(to) + 0.015, arm = 0.5 + 0.5 * cos(5.0 * atan(to.y, to.x) + 5.0 * log(tr) - 1.2 * gTurn);
    float arm2 = 0.5 + 0.5 * cos(5.0 * atan(to.y, to.x) - 8.0 * log(tr) + 0.8 * gTurn);
    vec3 whirl = mix(ink(0.50), ink(0.10), arm) * (0.25 + 0.75 * arm * arm + 0.35 * arm2 * arm2) * exp(-3.2 * tr) + ink(0.28) * exp(-14.0 * tr) * 1.2;
    vec3 fogc = mix(ink(0.42) * 0.26 + whirl * 0.42, whirl * 0.75 + ink(0.45) * 0.05, open_);
    gNext = passed(s);
    // A look that never came to an end sees the wall's mean through the haze.
    vec3 col = mix((ink(0.44) + ink(0.58)) * 0.16, fogc, 1.0 - exp(-0.0085 * seen * seen - 0.03 * seen));
    if (hitT > 0.0) {
        float ndv = max(dot(nrm, -rd), 0.0);
        vec3 toGreat = vec3(axis(floor(s) + 0.5), (floor(s) + 0.5) * gLen) - base;
        float gd = length(toGreat);
        float key = max(dot(nrm, normalize(-rd + 0.6 * up - 0.3 * rt)), 0.0);
        float lamp = part < 0.5 ? max(dot(nrm, toGreat / gd), 0.0) / (0.6 + 0.30 * gd * gd) : 0.4 * max(dot(nrm, up), 0.0);
        float foot = px * hitT / max(ndv, 0.25);
        float far = log(length(base.xy - axis(s)) + 0.3 + abs(base.z - ro.z) * 0.5);
        float ringAt = gRingOn * exp(-6.0 * pow(far - gRing, 2.0));
        float who = sndChroma(mod(floor(id * 12.0) + 5.0 * kind, 12.0)); who = who * who * live;
        float ao = 0.18 + 0.82 * air;
        float crisp = smoothstep(0.05, 0.01, foot / size);
        vec3 body, trim = ink(0.30);
        float line = 0.0, gloss = 0.35, level = loc.z;
        // Every surface is carved or inlaid with the figures of its world, laid out in its own coordinates.
        vec2 e = loc.xy;
        float fine = foot / size * exp2(level);
        if (part < 0.5) { e = vec2(loc.y * 8.0 / SH_TAU, loc.x * 1.2857143); fine = foot * 1.27 / size; }
        else if (part > 2.5) fine = 1.0;
        else if (kind < 0.5) { e *= vec2(1.2, 0.8); fine *= 7.0; }
        else if (kind < 1.5) { e *= 1.5; fine *= 6.0; }
        else if (kind < 2.5) { e = vec2(loc.y, log(max(loc.x, 0.02))) * 10.0 / SH_TAU; fine *= 4.4 / max(loc.x, 0.05); }
        else if (kind < 3.5) { e += 0.5; fine = foot / size * 13.0 * exp2(0.45 * level); }
        else { e = e * 1.4 + 0.5; fine *= 6.0; }
        vec3 c = carved(e, part > 0.5 && kind > 2.5 && kind < 3.5 ? 1.0 : kind, fine);
        // The rounds on a cap crowd together at its tip, and melt there into its light.
        if (part > 0.5 && kind > 1.5 && kind < 2.5) c.x = mix(0.9, c.x, smoothstep(0.05, 0.22, loc.x));
        if (part < 0.5) {
            float up_ = risen(fract(loc.x / SH_LONG));
            float stream = sin(2.0 * SH_TAU * e.y / 9.0 + 2.0 * sin(SH_TAU * e.x / 4.0 + 0.5 * mt) + 0.6 * mt);
            body = mix(ink(0.40 + 0.05 * stream), ink(0.60), c.y) * mix(0.40, 0.08 + 0.42 * c.x * c.x, up_) * mix(1.0, 0.45, open_);
            body *= mix(1.0, 0.40 + 1.0 * tri(loc.x * 2.0 + 0.22 * tri(loc.y * 8.0 / SH_TAU + 0.5)), 0.8 * (1.0 - up_));
            line = c.z * up_ * min(gPleat, 1.6) * 0.8;
            gloss = 0.25;
            trim = ink(0.36);
        } else if (part > 2.5) {
            body = (kind < 0.5 ? mix(ink(0.46), ink(0.66), part - 3.0) * (1.0 - 0.18 * level) : mix(ink(0.04 + 0.05 * kind), ink(0.26), part - 3.0)) * (0.65 + 0.35 * sin(SH_TAU * (loc.x + loc.y) + mt));
            gloss = 0.5;
        } else {
            body = mix(ink(0.02 + 0.05 * level), ink(0.12), 0.5 + 0.5 * sin(3.0 * loc.x));
            // Every other hoop is of the other metal.
            if (kind > 2.5 && kind < 3.5 && part < 1.5) body = mix(ink(0.10), ink(0.30), mod(level, 2.0)) * 0.8;
            if (part > 1.5) body = mix(ink(0.26), ink(0.34), 0.5 + 0.5 * sin(2.0 * loc.y + level)) * 0.95;
            float gills = part > 1.5 && kind > 1.5 && kind < 2.5 ? sin(40.0 * loc.y) * smoothstep(0.10, 0.03, fine) : 0.0;
            body = mix(body, ink(0.24), 0.6 * c.y * k1 * 2.0 * step(part, 1.5)) * mix(1.0, 0.24 + 0.72 * c.x, min(k1 * 1.6, 1.0)) * (1.0 + 0.4 * gills);
            line = c.z * k1 * 1.1;
            gloss = kind > 0.5 && kind < 1.5 ? 0.9 : 0.5;
        }
        col = body * (0.07 + 0.62 * key + 0.7 * lamp) * ao;
        vec3 v = reflect(rd, nrm);
        float bands = 0.5 + 0.5 * sin(6.0 * v.y + 3.0 * sin(3.0 * v.x + 0.4 * mt) + 2.0 * v.z);
        float fres = pow(1.0 - ndv, 3.0) * mix(0.35, 1.0, crisp);
        vec3 env = ink(0.40 + 0.22 * v.y) * mix(0.35, 0.10 + 0.9 * bands * bands, crisp);
        col += env * (0.4 + 1.2 * k3) * gloss * (0.35 + 1.4 * fres) * mix(body, vec3(1.0), 0.35) * ao;
        col += vec3(1.0, 0.95, 0.86) * pow(max(dot(v, normalize(-rd + 0.6 * up - 0.3 * rt)), 0.0), 40.0) * gloss * (0.5 + 1.0 * hat * step(0.5, part)) * crisp;
        col += trim * line * (0.30 + 0.75 * hat) * ao;
        col += body * (0.6 * who * pump + 0.65 * ringAt);
        float haze = 1.0 - exp(-(0.0085 * hitT * hitT + 0.03 * hitT) * mix(1.0, 0.6, open_)) * (1.0 - 0.92 * smoothstep(mix(6.5, 5.0, open_), mix(12.5, 11.0, open_), hitT));
        col = mix(col, fogc * (1.0 + 0.6 * uBackLayer), haze);
        // The outer cages stand in the dusk.
        col *= 1.0 - 0.6 * open_ * smoothstep(1.3, 2.6, length(base.xy - axis(s)) * (1.0 - gWide * pow(sin(0.5 * SH_TAU * s), 2.0)));
    }
    col += ink(0.05) * min(halo, 1.0) * (0.14 + 0.22 * hat) * (1.0 + 0.8 * uFrontLayer);

    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(col, 0.0) * 1.5;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.25), 1.0);
}
