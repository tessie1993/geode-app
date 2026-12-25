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

// Prism Facet: one great brilliant, turning before a dark cloth on which it throws a net of light. Every facet of it is cut
// again into smaller stones, and those again; on the drop we go in through the table and are among them.
//
// Fractal family: the Cantor cube, all the endless rows of yes and no. A facet is cut across and across: this side or that,
// yes or no, and each piece leans a little its own way; the same again in every piece, smaller and turned by an eighth. A
// piece is its row of answers, and the row says where its light comes from. The stone itself is no picture of a gem but
// its seventy-three planes, met exactly, and the light goes in, back and forth between them, and out in its colours.
//
// Music: the planes slide. The bass drives on those of the point below, the mids those of the crown, each plane in its own
// time, so the facets grow and shrink; the treble and the hats light the small lamps, whose sparks run through the stone;
// the snare flares in them; each crown facet has its note; the kick is light at once, and a ring of it out over the stone
// and on over the net it throws; the pitch lifts the lamp. Each bar of the build cuts every facet finer; the drop is the
// inside: stone within stone, coming on for ever.
//
// Morph makes the stone tall or flat, Formula the depth of its point, Warp winds the small cuts, Turbulence lets the planes
// slide farther, Spawn and Fractal cut deeper, Front layer is the size of the stone, Back layer the light on the cloth,
// Soft shadows the dark between the lights, Escape colour how far the colours part.
// The knobs: 0 PULSE how far the planes slide; 1 TEXTURE how often a facet is cut again; 2 FLOW how fast it turns; 3 TONE
// the hues, and pale or deep; 4 BUILD from the rough crystal to the full brilliant; 5 SPACE how near we stand.
//
// Cost: no march. Two rays to a pixel on the stone, one on the cloth, each past the planes four times at most; inside, five
// shells of six planes. Own code.

#define FC_TAU 6.2831853
#define FC_INKS 8
#define FC_SHELLS 5

vec3 gInk[FC_INKS];
vec4 gFar;           // how far the planes slide: crown, point, upper halves, lower halves
vec4 gWhen;          // and where they are in their time
vec4 gCrown;         // sine and cosine of the crown's lean, and of the star's
vec4 gUpper;
vec4 gPoint;
float gTable;
float gRough;        // 1 the rough crystal: the small planes stand off, and cut nothing
float gDepth;        // how often a facet is cut again
float gLean;         // how far the pieces lean
float gClick;
float gWind;
mat3 gSpin;
vec3 gLamp;
float gTone;
float gHueWide;
float gFire;
float gDark;
float gPale;
float gHats;
float gStars;
vec2 gMiddle;        // where the stone is on the screen
vec2 gRoll;
float gTurn;         // the stone's turn, which the light on the cloth keeps
float gFineNet;
float gTime;

// What the last ray met.
float gNear, gFar_;
vec4 gMet;           // the plane it met: which way it looks, and which it is
float gRim;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

mat3 euler(vec3 a) {
    vec3 c = cos(a), s = sin(a);
    return mat3(c.y * c.z, c.y * s.z, -s.y,
                s.x * s.y * c.z - c.x * s.z, s.x * s.y * s.z + c.x * c.z, s.x * c.y,
                c.x * s.y * c.z + s.x * s.z, c.x * s.y * s.z - s.x * c.z, c.x * c.y);
}

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 8.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0);
    a.x += max(x - 7.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b;
}

// The planes of the stone, four to a row: mains of the crown, stars, mains of the point, upper halves, lower halves, girdle.
#define FC_ROWS 18
vec4 gX[FC_ROWS];
vec4 gY[FC_ROWS];
vec4 gZ[FC_ROWS];
vec4 gD[FC_ROWS];
bool gIsCut = false;
float gReach2 = 1.35;

float kindOf(int row) { return row < 2 ? 1.0 : (row < 4 ? 2.0 : (row < 6 ? 4.0 : (row < 10 ? 3.0 : (row < 14 ? 5.0 : 6.0)))); }

void cutStone() {
    for (int i = 0; i < FC_ROWS; i++) {
        bool halves = i > 5;
        vec4 k = halves ? vec4(0.0, 1.0, 2.0, 3.0) + 4.0 * float((i - 6) & 3)
            : vec4(0.0, 2.0, 4.0, 6.0) + 8.0 * float(i & 1) + ((i == 2 || i == 3) ? 1.0 : 0.0);
        float kind = kindOf(i);
        // How the row leans, how far out it stands, how much it slides, and what the rough crystal lacks of it.
        vec2 lean = vec2(1.0, 0.0);
        vec4 how = vec4(0.985, 0.0, 0.0, 0.10);
        if (kind < 1.5) { lean = gCrown.xy; how = vec4(gCrown.x + 0.03 * gCrown.y, gFar.x, gWhen.x, 0.0); }
        else if (kind < 2.5) { lean = gCrown.zw; how = vec4(0.60 * gCrown.z + gTable * gCrown.w, gFar.x, gWhen.x + 1.5, 0.4); }
        else if (kind < 3.5) { lean = gUpper.xy; how = vec4(0.985 * gUpper.x + 0.03 * gUpper.y, gFar.z, gWhen.z, 0.3); }
        else if (kind < 4.5) { lean = vec2(gPoint.x, -gPoint.y); how = vec4(gPoint.x + 0.03 * gPoint.y, gFar.y, gWhen.y, 0.0); }
        else if (kind < 5.5) { lean = vec2(gPoint.z, -gPoint.w); how = vec4(0.985 * gPoint.z + 0.03 * gPoint.w, gFar.w, gWhen.w, 0.3); }
        // The ways round the axis never change, so they are written down.
        vec4 c, d;
        if (halves) {
            c = vec4(0.980785, 0.831470, 0.555570, 0.195090);
            d = c.wzyx;
            int quarter = (i - 6) & 3;
            if ((quarter & 1) == 1) { vec4 e = c; c = -d; d = e; }
            if (quarter > 1) { c = -c; d = -d; }
        } else {
            bool odd = i == 2 || i == 3;
            c = odd ? vec4(0.923880, 0.382683, -0.382683, -0.923880) : vec4(1.0, 0.707107, 0.0, -0.707107);
            d = odd ? vec4(0.382683, 0.923880, 0.923880, 0.382683) : vec4(0.0, 0.707107, 1.0, 0.707107);
            if ((i & 1) == 1) { c = -c; d = -d; }
        }
        gX[i] = c * lean.x;
        gY[i] = vec4(lean.y);
        gZ[i] = d * lean.x;
        // Each a little before or behind its neighbour.
        gD[i] = how.x + how.w * gRough + how.y * sin(how.z + 0.7 * fract(0.382 * k) - 0.35);
    }
}

/** Which of the four it was: 1 for that one, 0 for the others. */
vec4 pick(vec4 t, float m) {
    vec4 w = vec4(equal(t, vec4(m)));
    w.y *= 1.0 - w.x;
    w.z *= (1.0 - w.x) * (1.0 - w.y);
    w.w = 1.0 - w.x - w.y - w.z;
    return w;
}

/** One ray past all the planes: where it goes in or, from within, where it comes out, and how far its start is from the rim of its facet. */
void meet(vec3 ro, vec3 rd, vec3 from, bool in_) {
    float near = -1.0e3, far = 1.0e3;
    vec4 best = vec4(0.0, 1.0, 0.0, 0.0);
    float t0 = (gTable - ro.y) / (abs(rd.y) < 1.0e-5 ? 1.0e-5 : rd.y);
    if (rd.y < 0.0) near = t0; else far = t0;
    float rim = from.y < 0.999 ? (gTable - ro.y) * inversesqrt(1.0 - from.y * from.y) : 1.0e3;
    for (int i = 0; i < FC_ROWS; i++) {
        vec4 x = gX[i], y = gY[i], z = gZ[i];
        vec4 a = x * rd.x + y * rd.y + z * rd.z;
        vec4 b = gD[i] - x * ro.x - y * ro.y - z * ro.z;
        vec4 goes = step(a, vec4(0.0));
        vec4 t = b / (a + 1.0e-5 - 2.0e-5 * goes);
        vec4 lo = mix(vec4(-1.0e3), t, goes), hi = mix(t, vec4(1.0e3), goes);
        float m = max(max(lo.x, lo.y), max(lo.z, lo.w));
        float o = min(min(hi.x, hi.y), min(hi.z, hi.w));
        vec4 w = pick(in_ ? lo : hi, in_ ? m : o);
        vec4 got = vec4(dot(x, w), y.x, dot(z, w), kindOf(i) + 0.1 * dot(w, vec4(0.0, 1.0, 2.0, 3.0)));
        if (in_ ? m > near : o < far) best = got;
        near = max(near, m);
        far = min(far, o);
        vec4 c = x * from.x + y * from.y + z * from.z;
        vec4 q = mix(b * inversesqrt(max(1.0 - c * c, vec4(1.0e-4))), vec4(1.0e3), step(vec4(0.999), c));
        rim = min(rim, min(min(q.x, q.y), min(q.z, q.w)));
    }
    gNear = near;
    gFar_ = far;
    gMet = best;
    gRim = rim;
}

/** The small cuts of a facet: how the piece at q leans; its row of answers; how near its rim. */
vec4 recut(vec2 q, float salt) {
    vec2 lean = vec2(0.0);
    float size = 0.36, amp = 1.0, row = 0.0, part = 0.5, rim = 1.0e3;
    mat2 back = mat2(1.0, 0.0, 0.0, 1.0);
    float a = 0.35 * salt + gClick;
    for (int i = 0; i < 5; i++) {
        float on = clamp(gDepth - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        mat2 m = turn(a);
        q = m * q;
        back = back * transpose(m);
        vec2 yes = step(vec2(0.0), q);
        rim = min(rim, min(abs(q.x), abs(q.y)) + 0.05 * (1.0 - on));
        lean += on * amp * (back * (2.0 * yes - 1.0)) * vec2(1.0, 0.8);
        row += on * part * (yes.x + 0.5 * yes.y);
        q = abs(q) - size;
        size *= 0.52;
        part *= 0.5;
        amp *= 0.74;
        a = 0.785398 + gWind * float(i + 1);
    }
    return vec4(lean * gLean, row, rim);
}

/** The room the stone stands in: a few broad lights in the dark, and some that are as small as a star. */
vec3 room(vec3 d, float stars) {
    float a = 2.3 * d.x + 1.1 * sin(1.9 * d.y + 0.7 * d.z + 0.13 * gTime);
    float b = 2.1 * d.z + 1.2 * sin(1.7 * d.x - 0.9 * d.y);
    float v = 0.5 + 0.5 * sin(2.2 * a + 1.4 * sin(1.6 * b));
    float w = 0.5 + 0.5 * sin(2.6 * b - 1.3 * a + 1.8 * d.y);
    float key = max(dot(d, gLamp), 0.0);
    float broad = mix(0.16, 1.15, smoothstep(0.40, 0.88, v)) * mix(1.0, smoothstep(0.12, 0.60, w), gDark);
    vec3 c = ink(gTone + gHueWide * (0.9 * d.y + 0.8 * sin(b))) * broad;
    key *= key;
    c += mix(ink(gTone + 0.10), vec3(1.0), 0.55) * 1.1 * key * key;
    // Sparks: small lamps on the points of a lattice of directions.
    vec3 q = d * 3.1;
    vec3 near = q - (floor(q) + 0.5);
    float star = smoothstep(0.075, 0.0, dot(near, near));
    return c + vec3(1.0, 0.96, 0.90) * star * stars * gStars;
}

/** The ring of a kick: light at once, and then outward. */
float ringAt(float r, float kick) { float gone = 1.0 - kick, x = r + 0.2 - 3.0 * gone * sqrt(gone); return exp(-5.0 * x * x) * kick * 0.7; }

/** The light the stone throws on the dark cloth: a net of folds. Where a sheet of light folds over it is bright, with a hard
 *  edge on one side and a soft one on the other; each colour is bent a little farther, so the hard edge is a rainbow. Three
 *  nets, each finer and laid along the bends of the last, and all of them turn as the stone turns. */
vec3 cloth(vec2 p, float kick, float light) {
    p -= gMiddle;
    float r = length(p);
    float ring = ringAt(r, kick);
    vec2 q = turn(-gTurn) * vec2(p.x * gRoll.x - p.y * gRoll.y, (p.x * gRoll.y + p.y * gRoll.x) * 1.15) * 2.1;
    vec3 net = vec3(0.0);
    vec3 part = vec3(-0.10, 0.0, 0.10) * gFire;
    float when = 0.22 * gTime;
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        q += 0.62 * sin(q.yx * vec2(1.3, 1.1) + vec2(when + 1.7 * k, 2.0 - 0.8 * when + k));
        q += 0.34 * sin(q.yx * vec2(2.3, 2.6) + vec2(0.9 - 0.7 * when, when + 2.3 * k));
        vec3 a = sin(q.x + 0.55 * q.y + part), b = sin(q.y - 0.45 * q.x + 1.0 + part);
        a = 1.0 + max(1.9 * a, -12.0 * a);
        b = 1.0 + max(1.9 * b, -12.0 * b);
        vec3 lit = 1.0 / (a * a) + 1.0 / (b * b);
        net += lit * lit * (i == 0 ? 0.42 : (i == 1 ? 0.30 : gFineNet));
        q = mat2(1.343, -0.959, 0.959, 1.343) * q;
    }
    vec3 own = mix(ink(gTone + 0.42), ink(gTone + 0.55), 0.5 + 0.5 * sin(1.3 * p.x - 0.9 * p.y + 0.2 * gTime));
    float fall = 0.45 + 0.55 * exp(-0.35 * r * r);
    return (own * (0.26 + 0.34 * net.g) + net * mix(vec3(0.55), own, 0.55) * 0.54 * (1.0 + 0.45 * kick + 0.9 * ring)) * fall * light + own * ring * 0.10;
}

/** The stone from without. */
vec3 outside(vec3 ro, vec3 rd, vec2 flat_, float px, float kick, float awake, float light, int turns) {
    vec3 col = vec3(0.0);
    vec3 o = ro * gSpin, d = rd * gSpin;
    float mid = dot(o, d);
    // Most of the cloth never comes near the stone.
    bool miss = dot(o, o) - mid * mid > gReach2;
    if (!miss && !gIsCut) { cutStone(); gIsCut = true; }
    vec3 thr = vec3(1.0), p = o, n = vec3(0.0, 1.0, 0.0), first = n, own = vec3(0.0);
    float w = px, f = 0.0, edge = 1.0, small = 1.0, ring = 0.0, note = 0.0;
    for (int i = 0; i < 4; i++) {
        if (miss || i > turns) break;
        bool in_ = i == 0;
        meet(p, d, n, in_);
        if (in_ && (gNear < 0.0 || gNear > gFar_)) { miss = true; break; }
        if (i == 1) edge = gRim;
        float t = max(in_ ? gNear : gFar_, 0.0);
        vec4 met = gMet;
        p += d * t;
        n = met.xyz;
        float id = floor(met.w);
        // The small cuts of this facet.
        vec3 u = abs(n.y) > 0.99 ? vec3(1.0, 0.0, 0.0) : normalize(cross(n, vec3(0.0, 1.0, 0.0)));
        vec3 v = cross(n, u);
        vec4 cut = recut(vec2(dot(p, u), dot(p, v)), id);
        vec3 m = normalize(n + (in_ ? 0.35 : 1.0) * (u * cut.x + v * cut.y));
        float cosine = clamp(in_ ? -dot(n, d) : dot(d, m), 0.0, 1.0);
        vec3 back = reflect(d, in_ ? n : m), share;
        if (in_) {
            first = n;
            w = px * t;
            small = cut.w;
            own = ink(gTone + 0.03 * id);
            f = 0.05 + 0.95 * pow(1.0 - cosine, 5.0);
            // What the skin gives back.
            share = mix(own * 1.4, vec3(1.0), 0.15 + 0.5 * f) * (0.05 + 0.6 * f);
            ring = ringAt(length(p.xz) + 0.4 * max(-p.y, 0.0), kick);
            note = id < 3.5 ? sndChroma(mod(floor(fract(met.w) * 10.0 + 0.5) * 3.0 + id, 12.0)) : 0.0;
        } else {
            // Deep stone drinks a little of the light, and gives it its own colour.
            thr *= mix(vec3(1.0), ink(gTone + 0.02 * id + 0.05 * float(i - 1)) * 1.15 + 0.42, clamp(0.50 * t * (1.2 - gPale), 0.0, 0.80));
            // Light that is caught for good comes back as the stone's own.
            share = i == turns ? vec3(0.9) : vec3(0.0);
        }
        float stay = 0.16 + 0.84 * pow(1.0 - cosine, 3.0);
        // Out of the stone each colour goes its own way; the fourth look goes where the light is thrown back.
        for (int j = 0; j < 4; j++) {
            bool last = j == 3;
            if (last ? share.x <= 0.0 : in_) continue;
            vec3 a = last ? back : refract(d, -m, 2.3 + (float(j) * 0.13 - 0.10) * gFire);
            if (dot(a, a) < 0.5) continue;
            vec3 c = room(gSpin * a, in_ ? 0.0 : 1.0);
            if (last) col += thr * share * c;
            else { col[j] += thr[j] * c[j] * (1.0 - stay) * 1.25; thr[j] *= stay; }
        }
        if (in_) {
            thr *= 1.0 - f;
            back = refract(d, m, 1.0 / 2.3);
            if (dot(back, back) < 0.5) back = -n;
        }
        d = back;
        if (dot(d, n) > -0.02) d = normalize(d - n * (dot(d, n) + 0.05));
        if (max(thr.r, max(thr.g, thr.b)) < 0.06) break;
    }
    if (miss) return cloth(flat_, kick, light);
    // A note or the ring wakes the light that is in a facet; it lays no film on it.
    col *= 1.0 + 0.7 * ring + 0.35 * note * note * awake;
    col += ink(gTone + 0.10) * ring * 0.16;
    // The edges: one line of light, as wide as a pixel or two, and a thinner one where a facet is cut again.
    float fine = 1.2 * w + 0.002;
    float line = 1.0 - smoothstep(0.4 * fine, 1.6 * fine, edge);
    col = mix(col, mix(own, vec3(1.0), 0.45) * (0.55 + 0.5 * max(dot(first, gLamp * gSpin), 0.0) + ring), 0.70 * line);
    float hair = (1.0 - smoothstep(0.2 * w, 1.3 * w, small)) * clamp(gDepth, 0.0, 1.0);
    col += own * hair * 0.12;
    return col;
}

/** The stone from within: shells of it one inside another, coming on out of the light. */
vec3 inside_(vec2 u, float px, float kick, float awake, float bars) {
    float r = length(u) + 1.0e-4;
    vec3 rd = normalize(vec3(u.x, -1.05, u.y));
    vec3 col = vec3(0.0);
    float thr = 1.0;
    float x = 0.5 * bars, whole = floor(x), part = x - whole;
    for (int i = 0; i < FC_SHELLS; i++) {
        float place = float(i) + 1.0 - part;
        float id = float(i) + whole;
        float size = exp2(0.70 * place);
        // We are on the axis, a little above the middle of all of them.
        float high = gTable * 0.92 / size;
        float side = mod(id, 2.0) < 0.5 ? 1.0 : -1.0;
        float a = atan(rd.z, rd.x) + side * (0.09 * bars + 0.05 * gTime) + 0.4 * id;
        // Mirrors: one sector stands for sixteen.
        float wedge = FC_TAU / 8.0;
        float sector = floor(a / wedge + 0.5);
        a = abs(a - wedge * sector);
        float flat_ = length(rd.xz);
        vec3 d = vec3(cos(a) * flat_, rd.y, sin(a) * flat_);
        vec3 o = vec3(0.0, high, 0.0);
        vec4 s = 1.6 * gFar * sin(gWhen + 1.9 * id);
        float spread = 0.10 * sin(1.7 * id);
        float ps = sin(0.72 + spread), pc = cos(0.72 + spread), qs = sin(0.92 + spread), qc = cos(0.92 + spread);
        vec4 wall[6] = vec4[6](
            vec4(ps, -pc, 0.0, 0.92 * ps + s.y),
            vec4(0.980785 * qs, -qc, 0.195090 * qs, 0.94 * qs + s.w),
            vec4(0.831470 * qs, -qc, 0.555570 * qs, 0.94 * qs + s.w),
            vec4(0.388030, -0.907523, 0.160727, 0.53 + s.x),
            vec4(0.923880, 0.0, 0.382683, 1.0 + s.z),
            vec4(0.0, -1.0, 0.0, 0.66 + s.x));
        float t = 1.0e3;
        int hit = 0;
        for (int j = 0; j < 6; j++) {
            float al = dot(wall[j].xyz, d);
            float tj = al > 1.0e-4 ? (wall[j].w - dot(wall[j].xyz, o)) / al : 1.0e3;
            if (tj < t) { t = tj; hit = j; }
        }
        vec3 n = wall[hit].xyz;
        vec2 who = vec2(hit == 0 ? 1.0 : (hit < 3 ? 2.0 : (hit == 5 ? 0.0 : float(hit))), 0.0);
        vec3 p = o + d * t;
        // How near the next plane is, seen from here.
        float edge = 1.0e3;
        for (int j = 0; j < 6; j++) {
            float c = dot(wall[j].xyz, n);
            if (j != hit) edge = min(edge, (wall[j].w - dot(wall[j].xyz, p)) * inversesqrt(max(1.0 - c * c, 1.0e-4)));
        }
        float w = px * t * 1.2;
        vec3 uu = abs(n.y) > 0.99 ? vec3(1.0, 0.0, 0.0) : normalize(cross(n, vec3(0.0, 1.0, 0.0)));
        vec3 vv = cross(n, uu);
        vec4 cut = recut(vec2(dot(p, uu), dot(p, vv)) * (1.15 + 0.10 * place) + vec2(0.11, 0.34), who.x + id);
        vec3 m = normalize(n + 2.2 * (uu * cut.x + vv * cut.y));
        vec3 e = reflect(d, m);
        vec3 got = room(e, 0.0);
        float piece = fract(cut.z * 7.31 + 0.37 * who.x + 0.21 * id);
        float hue = gTone + 0.04 * who.x + 0.08 * mod(id, 3.0) - 0.12 + 0.13 * piece;
        vec3 own = ink(hue);
        float answer = fract(cut.z * 3.0 + 0.23 * who.x + 0.41 * id + 0.04 * gTime);
        float shut = 0.22 + 0.72 * smoothstep(0.25, 0.60, abs(answer - 0.5) * 2.0);
        float key = max(dot(-m, normalize(vec3(0.35, 0.8, 0.45))), 0.0);
        float sunk = mix(0.22, 1.0, smoothstep(0.0, 0.30, edge));
        float live = 0.5 + 0.5 * sin(FC_TAU * piece + 0.8 * gTime + id);
        vec3 c = (own * (0.03 + 0.22 * key * key * key + 0.85 * live * live * live) + got * own * 0.65 * (0.25 + 0.75 * live)) * sunk;
        // A piece that has its answer just now flares.
        float flare = 0.5 + 0.5 * sin(39.0 * cut.z + 11.0 * who.x + 1.1 * gTime);
        flare *= flare; flare *= flare; flare *= flare; flare *= flare;
        c += mix(own, vec3(1.0), 0.35) * flare * (0.55 + 0.25 * gHats);
        float note = sndChroma(mod(who.x * 3.0 + 5.0 * id, 12.0));
        float ring = ringAt(0.55 * place, kick);
        c += own * (note * note * awake * 0.30 + ring * 0.6);
        // Light bursts out between the facets.
        float fine = w + 0.002;
        float line = 1.0 - smoothstep(0.5 * fine, 2.2 * fine, edge);
        // and each colour bursts out a little wider than the last.
        vec3 burst = exp(-edge * vec3(10.0, 14.0, 20.0) / gFire) * (0.45 + 0.30 * kick);
        c = c * (1.0 - 0.5 * line) + mix(ink(hue + 0.12), vec3(1.0), 0.35) * line * 0.65 + ink(hue + 0.12) * burst;
        // A shell comes up out of the light, and goes by us as it opens.
        float here = smoothstep(0.0, 0.45, place) * exp(-0.13 * place);
        float a_ = shut * smoothstep(0.0, 0.45, place);
        col += thr * c * a_ * exp(-0.13 * place);
        thr *= 1.0 - a_;
        if (thr < 0.04) break;
    }
    col += thr * ink(gTone + 0.16) * (0.20 + 0.8 * exp(-3.0 * r));
    col += ink(gTone + 0.14) * exp(-7.0 * r) * (0.45 + 0.35 * kick);
    return col;
}

void main() {
    vec2 uv = growBirths2(view());
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0);
    float pulse = 2.0 * k0 * (0.4 + 1.2 * k0);
    float kick = min(neonKick(), 1.0) * awake;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2);
    gHats = neonSparkle();
    gStars = 0.8 + 0.4 * treb + 0.6 * gHats + 0.5 * snare;
    vec3 clock = uSoundTimeSped;
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.35);
    float bars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pace = 0.4 + 1.2 * k2;
    gTime = clock.y;

    vec3 jewel[FC_INKS] = vec3[FC_INKS](
        vec3(0.02, 0.62, 0.52), vec3(0.00, 0.46, 0.86), vec3(0.10, 0.16, 0.92), vec3(0.42, 0.08, 0.88),
        vec3(0.86, 0.05, 0.62), vec3(0.98, 0.10, 0.22), vec3(0.98, 0.42, 0.05), vec3(0.06, 0.70, 0.26));
    for (int i = 0; i < FC_INKS; i++) gInk[i] = neonPal(jewel[i], float(i) / float(FC_INKS));
    gTone = 0.05 + 0.9 * neonKnob(3) + 0.05 * sect + 0.012 * bars + 0.14 * drop + 0.05 * SND_CHORD_HUE;
    gHueWide = 0.21 + 0.16 * uEscapeColor;
    gFire = 1.0 + 0.8 * uEscapeColor;
    gPale = clamp(uKnob[3], 0.0, 1.0);
    gDark = clamp(uShadow, 0.0, 1.0);

    // The cut.
    gRough = clamp(1.0 - 2.4 * k4, 0.0, 1.0);
    float fullness = clamp(2.0 * k4 - 1.0, 0.0, 1.0);
    float tall = 1.0 + 0.22 * sin(0.5 * bars + 0.7) + 0.6 * neonForm();
    float crown = 0.60 * tall, star = 0.36 * tall, upper = 0.74 * tall;
    float point = 0.72 + 0.10 * sin(0.37 * bars) + 0.22 * clamp(uFormula, 0.0, 1.0), lower = point + 0.06;
    gCrown = vec4(sin(crown), cos(crown), sin(star), cos(star));
    gUpper = vec4(sin(upper), cos(upper), 0.0, 0.0);
    gPoint = vec4(sin(point), cos(point), sin(lower), cos(lower));
    // Not every phone's sines make a true one.
    gCrown /= vec4(vec2(length(gCrown.xy)), vec2(length(gCrown.zw)));
    gUpper.xy = normalize(gUpper.xy);
    gPoint /= vec4(vec2(length(gPoint.xy)), vec2(length(gPoint.zw)));
    float deep = 0.12 + gPoint.z / gPoint.w;
    gReach2 = max(1.35, deep * deep);
    gTable = 0.03 + (0.42 + 0.20 * fullness) * tan(crown);
    float far = 0.022 + (0.030 * pulse) * (1.0 + 1.5 * neonChaos());
    gFar = far * vec4(1.0, 1.1, 0.65, 0.7);
    gWhen = vec4(clock.y, clock.x, clock.y, clock.x) * vec4(0.9, 0.7, 1.2, 1.0) * pace + vec4(0.0, 1.0, 2.0, 3.0);
    gDepth = clamp(0.65 + (k1 > 0.5 ? 4.0 : 1.3) * (k1 - 0.5) + 0.36 * climb * (1.0 - drop) + 3.2 * drop + 1.2 * uFractal + 1.2 * uSpawn, 0.0, 5.0);
    gLean = 0.062 * (1.0 + 0.2 * drop) * (1.0 + 0.3 * sin(0.8 * bars));
    gClick = 0.12 * bars;
    gWind = 0.6 * neonFlow() + 0.05 * sin(0.6 * bars);

    float turn_ = 0.16 * clock.y * pace + 0.62 * bars;
    // How it is held: we see it from over the table, from the side, from under its point.
    float lift = 0.80 + 0.36 * sin(0.80 * bars + 0.3) + 0.10 * sect;
    gSpin = euler(vec3(0.0, turn_, 0.0));
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float away = 2.25 * (1.0 + 0.14 * sin(1.27 * bars + 0.9));
    float dist = max(away * exp2(-1.1 * neonKnob(5)) / (1.0 + 0.3 * uFrontLayer) * mix(1.45, 1.0, smoothstep(0.42, 1.0, narrow)), 1.35);
    vec3 dir = vec3(0.0, sin(lift), cos(lift));
    vec3 ro = dir * dist, ro0 = dir * away;
    float roll = 0.45 * sin(0.5 * bars);
    vec3 look = vec3(0.16 * sin(0.9 * bars), 0.0, 0.0);
    vec3 fw = normalize(look - ro);
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    // How high the stone stands as it is held now: its rim, its table, its point. The lens keeps it at three quarters of the
    // frame, a little more, a little less; only the knob and the narrow frame of a phone change that.
    mat3 eye = mat3(rt, up, fw);
    vec2 high_ = vec2(1.0e3, -1.0e3);
    vec3 at0 = -ro0 * eye;
    for (int i = 0; i < 17; i++) {
        float a = 0.785398 * float(i);
        vec3 c = i == 16 ? vec3(0.0, -0.97 * gPoint.z / gPoint.w, 0.0) : (i < 8 ? vec3(1.01 * cos(a), 0.0, 1.01 * sin(a)) : vec3(0.62 * cos(a), gTable, 0.62 * sin(a)));
        float y = (at0.y + dot(c, up)) / (at0.z + dot(c, fw));
        high_ = vec2(min(high_.x, y), max(high_.y, y));
    }
    float fill = 0.82 + 0.055 * sin(1.27 * bars + 4.0);
    float focal = uCamFocal / 1.6 * fill * 2.0 / (high_.y - high_.x) * (1.0 + 0.12 * uCamDolly);
    fw = normalize(fw + 0.5 * (high_.x + high_.y) * up);
    rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    up = cross(fw, rt);
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    gLamp = normalize(rt * 0.5 + up * (0.3 + 0.8 * high) - fw * 0.6);

    vec3 mid = -ro * mat3(rt, up, fw);
    gMiddle = mid.xy / mid.z * focal;
    gRoll = vec2(cos(roll), sin(roll));
    gTurn = turn_;
    gFineNet = 0.05 + 0.07 * climb;
    float light = (1.0 + 0.9 * uBackLayer) * (0.90 + 0.12 * bass + 0.08 * mids);
    float dot_ = 2.0 / uResolution.y;
    vec3 col = vec3(0.0);
    int rays = uSteps < 60.0 ? 1 : 2;
    // The cloth is soft: where the stone is not near, one ray will do.
    vec3 aim = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float by = dot(ro, aim);
    if (drop <= 0.0 && dot(ro, ro) - by * by > gReach2 * 1.03) rays = 1;
    for (int s = 0; s < rays; s++) {
        vec2 q = uv + (rays == 1 ? vec2(0.0) : (s == 0 ? vec2(0.25, -0.18) : vec2(-0.25, 0.18))) * dot_;
        vec3 v = uCamBasis * vec3(q, focal);
        vec2 flat_ = v.xy / max(v.z, 0.2) * focal;
        // On the drop the stone opens from the middle of the frame, and we are in it.
        float in_ = smoothstep(0.0, 0.25, 3.2 * drop - length(flat_));
        vec3 c = vec3(0.0);
        if (in_ < 1.0) c += (1.0 - in_) * outside(ro, normalize(mat3(rt, up, fw) * v), flat_, dot_ / focal, kick * min(pulse, 1.5), awake, light, 3 - s);
        if (in_ > 0.0) c += in_ * inside_(flat_ * exp2(-0.6 * neonKnob(5)), dot_, 0.5 * kick * min(pulse, 1.5), awake, bars);
        // A spark is bright, but it does not drown its neighbour.
        col += c / (1.0 + 0.25 * max(c.r, max(c.g, c.b)));
    }
    col /= float(rays);
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.14), 0.0);
    col = col * col * 1.6 / (col + 0.45);
    fragColor = vec4(neonFinish(col, 1.45), 1.0);
}
