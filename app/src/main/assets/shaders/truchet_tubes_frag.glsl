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
//#include lib_neon

// Truchet Tubes: a free way through a jungle of cables that joins itself up in every direction for ever, and never ends.
//
// Geometry: Truchet's idea in space. Space is filled with truncated octahedra (the shape foam would like to have); through
// the middle of each of its eight hexagons runs a cable, and inside the cell the eight ends are tied in pairs, in one of nine ways.
// Whichever way a cell is tied, it fits all its neighbours, so the cables never end. The fractal is in the cable: seven
// strands, each of seven strands, six round one, and six-sided at every joint, so that all of them join up, every one with its own.
//
// No cable comes to the straight line through the cells' square faces. All space is swept outward from that line, so there is a
// wide free way down it. The four cables nearest to it are never tied otherwise: they go on along it for ever, winding round
// us, and behind them hangs the jungle. In the way hangs one slice of a cable, cut through: discs in discs in discs. At the
// drop the slice is gone and a ball of cells grows in its place.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       near the eye the strands spring apart in the middle of every cell: cables become lanterns
//   kick       a charge runs out along every cable, away from us
//   snare      wrings the cables
//   mids       the corners of the drop's ball slide
//   notes      one strand of the seven for each note, lit
//   hats       glint on the cut ends and the cells' ribs
//   every bar  a quarter of the jungle's cells tie themselves anew, the old cable sinking as the new one swells
//   build      bar by bar the ribs of the cells come out and the way narrows
//   drop       space comes apart along its joints: every cell a floating stone with its own piece of cable; we fly between
//   section    colour and course
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Spring       how far the music throws the strands apart
//   TEXTURE  Strands      smooth hoses .. ropes .. ropes of ropes
//   FLOW     Wringing     straight strands .. tightly wrung, and the jungle winds with them
//   TONE     Colours      turns the hues, from enamel to metal
//   BUILD    Thickness    thin wires in open air .. fat cables that touch
//   SPACE    Clearing     a narrow way .. a wide hall
//
// Morph shows the ribs, Warp and Turbulence bend the jungle, Spawn ties more cells anew, Fractal splits the finest strands,
// Front layer widens the way, Back layer lights the depth, Detail the steps of the search.
//
// Written from the geometry; no code was taken from any published shader.

#define TB_TAU 6.2831853
#define TB_STEPS 110

vec3 gInk[12];
float gThick;      // a cable's radius
float gSpring;
float gWring;
float gApart;      // how far the cells have come apart
float gBore;       // in the drop: no stones nearer the way than this
float gVoid;       // how wide the cables are swept apart round the way
vec3 gEye;
float gRib;
float gHole;       // the holes in the shells: 1 there are no shells
float gFine;       // 0 hoses .. 1 ropes .. 2 ropes of ropes
float gFoot;       // a pixel's width out there
float gTurnOver;   // bars, for tying anew
float gTumble;     // how far the stones have turned, once they are free
float gRings;      // rings round a stone's holes
float gBend;
float gBendAt;
float gWind;       // how far the jungle winds round our way
vec3 gJewel;       // where the jewel is, and
mat3 gJewelTurn;
float gJewelCut;   // cube 0 .. 1 octahedron
float gSlice;      // 1: the jewel is a slice of a cable
float gJewelSize;
float gBig;
// what map() met
float gKind;       // 0 cable, 1 cut end, 2 rib
vec2 gCut;         // the place in the cable's cross section, in cable radii
float gAlong;
float gStrand;     // which of the seven
float gFold;       // which of seven of those
float gCell;
float gIn;         // 1 in the jewel
float gNear;       // on a shell: how far from the middle of the face

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float hash(vec3 p) {
    p = fract(p * vec3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yxz + 33.33);
    return fract((p.x + p.y) * p.z);
}

vec2 course(float z) { return gBend * vec2(sin(0.31 * z + gBendAt), 0.8 * cos(0.23 * z + 0.7 * gBendAt)); }

/** One cell tied in way `way` (0..8): the nearest cable's cross section (xy) and how far along it (z, -1..1). */
vec3 tie(vec3 q, float way) {
    // Three ways run all four cables one way; six run the two above and the two below across each other.
    float w = mod(way, 3.0);
    q = w < 0.5 ? q : (w < 1.5 ? q.yzx : q.zxy);
    if (way > 5.5) q = q.z > 0.0 ? q : q.yxz;
    else if (way > 2.5) q = q.z > 0.0 ? q.yxz : q;
    q.yz = abs(q.yz);
    vec2 v = vec2(q.x, 1.0606602 - 0.7071068 * (q.y + q.z));
    return vec3(length(v) - 0.6123724, 0.7071068 * (q.y - q.z), atan(v.x, v.y) / 0.9553166);
}

/** Nearest our way every cable runs along with it: the four round it straight on without an end, the next in waves. */
vec3 along_(vec3 q, vec2 id) {
    vec3 wave = tie(q, 2.0);
    vec2 a = abs(q.xy), at = abs(id + 0.5 * sign(q.xy));
    if (max(at.x, at.y) > 0.6) return wave;
    return mix(vec3(0.7071068 * (1.0 - a.x - a.y), 0.7071068 * (a.x - a.y), clamp(2.0 * q.z, -1.0, 1.0)), wave, smoothstep(0.0, 0.6, gApart));
}

/** Six round one: into the strand p lies in. */
void seven(inout vec2 p, inout float r, float loose, out float which) {
    vec2 a = abs(p);
    // Folded into the sixty degrees round the x axis.
    float flip = step(0.5773503 * a.x, a.y);
    vec2 b = flip > 0.5 ? abs(vec2(dot(a, vec2(0.5, 0.8660254)), dot(a, vec2(0.8660254, -0.5)))) : a;
    vec2 c = b - vec2(0.6666667 * r * loose, 0.0);
    which = flip > 0.5 ? (p.x * p.y > 0.0 ? 1.0 : 2.0) : 3.0;
    if (p.x < 0.0) which += 3.0;
    if (dot(b, b) < dot(c, c)) { which = 0.0; c = p; }
    p = c;
    r *= 0.3333333;
}

float map(vec3 world) {
    vec3 p = world;
    p.xy -= course(p.z);
    // No cable ever comes to the line down the middle of the cells. Swept outward from it they leave a wide free way, and
    // those that lay nearest run round it in long arcs.
    float rr = length(p.xy), slim = 1.0, sweep = sqrt(rr * rr + gVoid * gVoid);
    float shrink = (sweep - gVoid) / max(rr, 1e-4);
    p.xy *= shrink;
    // And all of it winds, so the nearest pass right across the view.
    float wind = gWind * sin(0.42 * p.z + 0.6) / (1.0 + 0.35 * rr), wc = cos(wind), ws = sin(wind);
    p.xy = vec2(p.x * wc - p.y * ws, p.x * ws + p.y * wc);
    vec3 j = world - gJewel;
    float ball = length(j) - (gSlice > 0.5 ? 1.25 : 1.9) * gJewelSize;
    float size = 1.0, skin = -1e3;
    gIn = 0.0;
    float limit = 1e3;
    bool slice = false;
    if (ball >= 0.05 * gJewelSize) slim = mix(0.22, 1.0, shrink);
    else shrink = 1.0;
    if (ball < 0.05 * gJewelSize) {
        limit = 1.0;
        j = gJewelTurn * j;
        gIn = 1.0;
        if (gSlice > 0.5) {
            // One cable, once, cut through.
            size = gJewelSize / gThick;
            p = j / size;
            skin = abs(p.z) - 0.42 * gThick;
            slice = true;
        } else {
            j /= gJewelSize;
            vec3 a = abs(j);
            float cube = max(a.x, max(a.y, a.z)), octa = (a.x + a.y + a.z) * 0.5773503;
            skin = max(cube - mix(0.95, 1.35, gJewelCut), octa - mix(1.55, 0.95, gJewelCut));
            size = 0.42 * gJewelSize;
            p = j / 0.42 + 0.5;
            skin /= 0.42;
        }
    } else limit = ball;
    // Which cell: of two cubic lattices the nearer point.
    vec3 c0 = 2.0 * floor(0.5 * p + 0.5), c1 = 2.0 * floor(0.5 * p) + 1.0;
    vec3 q0 = p - c0, q1 = p - c1;
    bool odd = dot(q1, q1) < dot(q0, q0);
    vec3 id = odd ? c1 : c0;
    vec3 q = odd ? q1 : q0;
    float k = 1.0 - 0.42 * gApart;
    // Once space has come apart no stone is cut: it hangs there whole or not at all.
    if (gIn < 0.5 && gApart > 0.0) skin = 3.0 * (gBore * 0.9 * smoothstep(0.0, 0.5, gApart) - length(id.xy));
    vec3 aq = abs(q);
    float edge = min(1.0 - max(aq.x, max(aq.y, aq.z)), (1.5 - aq.x - aq.y - aq.z) * 0.5773503);
    float h = hash(id + 7.0);
    if (gTumble != 0.0) {
        float u = gTumble * (h - 0.5), cu = cos(u), su = sin(u);
        q.xy = vec2(q.x * cu - q.y * su, q.x * su + q.y * cu);
        q.yz = vec2(q.y * cu + q.z * su, q.z * cu - q.y * su);
        aq = abs(q);
    }
    q /= k;
    aq /= k;
    float side = max(aq.x, max(aq.y, aq.z)) - 1.0, hex = (aq.x + aq.y + aq.z - 1.5) * 0.5773503;
    float cell = max(side, hex);

    // Tied now this way, now that: the old cable sinks while the new one swells.
    float beat = gTurnOver * 0.25 + h * 4.0;
    float n = floor(beat);
    float w = smoothstep(0.72, 1.0, beat - n);
    bool close_ = dot(id.xy, id.xy) < 2.5;
    if (close_) w = 0.0;
    vec3 now = close_ ? along_(q, id.xy) : tie(q, floor(9.0 * hash(id + 3.1 * mod(n, 32.0))));
    float sunk = w;
    if (w > 0.0) {
        vec3 then = tie(q, floor(9.0 * hash(id + 3.1 * mod(n + 1.0, 32.0))));
        if (length(then.xy) + 0.9 * gThick * (1.0 - w) * smoothstep(0.0, 0.45, 1.0 - then.z * then.z) < length(now.xy) + 0.9 * gThick * w * smoothstep(0.0, 0.45, 1.0 - now.z * now.z)) { now = then; sunk = 1.0 - w; }
    }
    if (slice) { now = vec3(p.xy, 0.3 * p.z / gThick); sunk = 0.0; h = 0.7; }
    float middle = max(1.0 - now.z * now.z, 0.0);
    // Only its middle thins and parts; at the joints it always meets its neighbour.
    float r = gThick * slim * (1.0 - 0.9 * sunk * smoothstep(0.0, 0.45, middle));
    middle *= middle;
    // At the joints every cable lies six-sided the same way; between them it may turn by sixths and be wrung at will.
    float a = 2.0943951 * now.z + gWring * middle;
    vec2 c = now.xy;
    c = vec2(c.x * cos(a) - c.y * sin(a), c.x * sin(a) + c.y * cos(a));
    gCut = c / r;
    gAlong = now.z;
    gCell = h;
    gStrand = 0.0;
    gFold = 0.0;
    // Near the eye the strands come apart; further off they are ribs along the cable.
    float loose = 1.0 + gSpring * middle * (slice ? 0.3 : smoothstep(2.4, 0.5, length(world - gEye)));
    // A lantern stays within its cell.
    loose = min(loose, max(0.30 / r, 1.0));
    float d = length(c) - r * mix(1.0, loose, 0.7);
    if (d < 0.12) {
        float hose = d;
        float rr = r;
        seven(c, rr, loose, gStrand);
        float rope = length(c) - rr * 1.02;
        float b = 6.2831853 * now.z;
        c = vec2(c.x * cos(b) - c.y * sin(b), c.x * sin(b) + c.y * cos(b));
        seven(c, rr, 1.0 + 0.35 * uFractal, gFold);
        float fine = length(c) - rr * 1.05;
        d = mix(mix(length(now.xy) - r, rope, clamp(gFine, 0.0, 1.0)), fine, clamp(gFine - 1.0, 0.0, 1.0) * smoothstep(1.0, 3.0, rr / (gFoot * shrink)));
    }
    gKind = 0.0;
    // Come apart, or cut into the slice: the end shows what is inside.
    float cut = max(skin / k, gApart > 0.002 && !slice ? cell : -1.0);
    if (cut > d) { d = cut; gKind = 1.0; }
    // The stones' shells, each face with a hole for its cable.
    if (gHole < 0.99 && !slice) {
        float mean = 0.3333333 * (aq.x + aq.y + aq.z);
        float onHex = 1.2247449 * max(max(aq.x, max(aq.y, aq.z)) - mean, mean - min(aq.x, min(aq.y, aq.z)));
        vec3 so = aq.x > max(aq.y, aq.z) ? aq : (aq.y > aq.z ? aq.yzx : aq.zxy);
        float open_ = side > hex ? gHole * 0.62 - max(so.y + so.z, 0.0) * 0.7071 : gHole * 0.72 - onHex;
        gNear = side > hex ? so.y + so.z : onHex;
        float shell = max(max(abs(cell + 0.05) - 0.05, open_), skin / k);
        if (shell < d) { d = shell; gKind = side > hex ? 3.0 : 4.0; }
    }
    // The ribs of the cells.
    float lo = min(aq.x, min(aq.y, aq.z));
    float rib = min(length(vec2(side, hex)), length(vec2(hex, lo * 0.9))) - gRib;
    rib = max(rib, skin / k);
    if (gRib > 0.001 && rib < d && !slice) { d = rib; gKind = 2.0; }
    d *= k;
    if (!slice) d = min(d, max(edge, 0.0) + (gRib > 0.001 ? 0.025 : 0.08) + 0.3 * (1.0 - k));
    d *= size * 0.74;
    if (gIn < 0.5) { rr += d; d *= min(sqrt(rr * rr + gVoid * gVoid) / max(rr, 1e-3), 2.2); }
    return min(d, limit);
}

/** Behind everything: dark ink, folded, running along. */
vec3 depth(vec3 d, float t) {
    vec3 w = d * 2.4;
    for (int i = 0; i < 3; i++) w += 0.5 * sin(w.yzx * (1.5 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + (i == 1 ? -0.13 : 0.17) * t);
    float v = w.x + 0.8 * w.y - 0.5 * w.z;
    float e = 0.5 + 0.5 * sin(TB_TAU * v);
    return ink(0.55 + 0.05 * v) * (0.05 + 0.45 * e * e * e) + ink(0.12 + 0.04 * v) * 0.45 * pow(e, 12.0);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(0.7 * neonSparkle() + 0.35 * sndLevel(SND_TREBLE_ATT), 1.1) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    float jump = 2.0 * k0;

    float tone = 0.44 + 0.8 * (k3 - 0.5) + 0.17 * sect - 0.045 * climb + 0.006 * clock.y + 0.08 * SND_CHORD_HUE + 0.49 * drop;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.13 * sin(TB_TAU * x) + mix(-0.25, 0.40, smoothstep(0.0, 0.5, drop)) * smoothstep(0.32, 0.46, x) * smoothstep(0.84, 0.68, x);
        vec3 c = 0.5 + 0.5 * cos(TB_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    gThick = mix(mix(0.065, 0.190, k4), mix(0.10, 0.31, k4), drop) * (1.0 + 0.06 * bass * jump);
    gSpring = clamp(jump * mix(0.05 + 0.42 * bass, 0.15 + 0.9 * bass, drop), 0.0, 2.2) * (1.0 - 0.35 * drop);
    gWring = 4.0 * (k2 - 0.25) * k2 + 0.6 * sin(0.4 * clock.y) + 1.1 * snare;
    gApart = clamp(drop * (mix(0.98, 0.46, k4) + 0.06 * sin(1.1 * clock.x) + jump * (0.12 * kick + 0.16 * (bass - 0.35))), 0.0, 1.0);
    gTumble = smoothstep(0.35, 0.8, drop) * (9.0 * (k2 - 0.5) + 1.2 * sin(0.4 * clock.y) + 1.5 * jump * snare);
    gRings = mix(2.0, 14.0, k1 * k1 * 0.6 + k1 * 0.12);
    gFine = 2.0 * smoothstep(0.0, 0.62, k1);
    gHole = 1.0 - mix(0.30, 0.72, k4) * smoothstep(0.1, 0.9, drop) - 0.25 * uSpawn;
    gTurnOver = bars;
    gRib = 0.024 * smoothstep(0.2, 2.5, climb) + 0.016 * neonForm();
    gBend = mix(0.15, 1.65, k2) + 0.8 * neonFlow() + 0.5 * neonChaos();
    gBendAt = 0.9 * sect;
    gWind = mix(0.8, 1.9, k2) * (1.0 - drop);
    gBore = 1.15 * mix(1.25, 3.6, k5) + 0.5 * uFrontLayer;
    // As the build climbs the free way narrows.
    gVoid = (mix(0.55, 2.75, k5) * mix(1.0, 0.72, held * smoothstep(0.0, 4.0, climb)) + 0.3 * uFrontLayer) * (1.0 - drop * drop);
    float free_ = sqrt((gVoid + 0.2) * (gVoid + 0.2) - gVoid * gVoid);

    // The flight: down the free way, leaning into its bends.
    float gone = 0.65 * clock.x + 0.35 * clock.y;
    float z = gone;
    vec3 ro = vec3(course(z), z);
    float round_ = 0.33 * clock.y + 1.3 * sect;
    ro.xy += mix(0.24 * free_, 0.42 * gBore, drop * drop) * vec2(sin(round_), 0.8 * cos(round_));
    gEye = ro;
    // Ahead hangs a slice of one cable; when space comes apart it is gone, and a ball of cells grows in its place.
    gSlice = drop < 0.3 ? 1.0 : 0.0;
    float ahead = mix(1.9 + 0.35 * sin(0.37 * clock.x) - 0.10 * climb * held, 3.6 + 0.5 * sin(0.37 * clock.x), smoothstep(0.1, 0.5, drop));
    gJewel = vec3(course(z + ahead), z + ahead);
    gJewel.xy -= mix(0.30 * free_, 0.22 * gBore, drop) * vec2(sin(round_), 0.8 * cos(round_));
    float ja = 0.37 * clock.x, jb = 0.29 * clock.y;
    gJewelTurn = mat3(cos(ja), 0.0, sin(ja), 0.0, 1.0, 0.0, -sin(ja), 0.0, cos(ja)) * mat3(1.0, 0.0, 0.0, 0.0, cos(jb), -sin(jb), 0.0, sin(jb), cos(jb));
    gJewelCut = clamp(0.5 + 0.5 * sin(0.31 * clock.y + 0.4) + 0.4 * (mids - 0.5), 0.0, 1.0);
    gJewelSize = (gSlice > 0.5 ? 0.42 * free_ * smoothstep(0.28, 0.05, drop) + 0.001 : 0.60 * gBore * smoothstep(0.32, 0.7, drop)) * (1.0 + 0.10 * jump * kick + 0.16 * jump * (bass - 0.4));

    vec3 fw = normalize(vec3(course(z + 3.0), z + 3.0) + vec3(1.3 * sin(0.3 * clock.y), 1.0 * cos(0.37 * clock.x), 0.0) * (1.0 - 0.4 * held) - ro);
    float bank = 0.35 * sin(0.31 * z + gBendAt) * gBend + 0.35 * sin(0.17 * clock.y);
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.0), fw));
    vec3 up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float focal = uCamFocal * mix(0.50, 0.52, drop) * mix(0.8, 1.0, narrow) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.4 / (uResolution.y * max(focal, 0.2));
    float pitch = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.7 * rt + (0.3 + 0.8 * pitch) * up - 0.45 * fw);

    float t = 0.05;
    bool hit = false;
    int tap = 0, used = 0;
    vec3 n = vec3(0.0);
    float near_ = 0.0, kind = 0.0, along = 0.0, strand = 0.0, fold_ = 0.0, cell = 0.0, in_ = 0.0;
    vec2 cut = vec2(0.0);
    vec3 glow = vec3(0.0);
    float front = 9.0 * (1.0 - kick);
    float charge = jump * smoothstep(0.02, 0.3, kick);
    int most = int(clamp(uSteps, 40.0, float(TB_STEPS)));
    for (int i = min(int(uLife), 0); i < TB_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        gFoot = px * t + 0.0002;
        float d = map(ro + rd * t + o * max(0.6 * px * t, 0.0008));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        if (d < 0.6 * px * t + 0.0004) {
            hit = true;
            kind = gKind; along = gAlong; strand = gStrand; fold_ = gFold; cell = gCell; in_ = gIn; cut = gCut; near_ = gNear;
            continue;
        }
        float wave = charge * exp(-3.0 * (t - front) * (t - front));
        glow += ink(0.52 + 0.4 * gIn) * (0.05 + 0.7 * wave) * d * exp(-14.0 * d) * exp(-0.12 * t);
        if (i >= most || t > 16.0) break;
        t += d;
    }
    vec3 look = rd;
    if (hit) {
        n = normalize(n + 1e-6);
        look = reflect(rd, n);
    }
    vec3 env = depth(look, clock.x);
    // Far down the way all of it runs together in a whirl.
    vec3 v = rd - normalize(vec3(course(z + 14.0), z + 14.0) - ro);
    float far = log(length(v) + 0.03), arm = 0.5 + 0.5 * cos(6.0 * atan(v.y, v.x) + 9.0 * far - 1.3 * clock.x);
    float back = mix(0.10, 0.55, smoothstep(0.0, 0.6, drop));
    vec3 end_ = ink(back + 0.10 * far) * (0.05 + 0.30 * arm * arm * arm) + ink(0.10) * 0.25 * pow(arm, 16.0);
    vec3 col = env * (0.35 + 0.5 * uBackLayer) * mix(0.4, 1.0, drop) + end_;
    if (hit) {
        vec3 at = ro + rd * t;
        float ndv = clamp(-dot(n, rd), 0.0, 1.0), fr = 0.05 + 0.9 * pow(1.0 - ndv, 4.0);
        float lit = max(dot(n, key), 0.0);
        float ao = clamp(1.25 - float(used) / mix(70.0, 115.0, drop), mix(0.15, 0.35, drop), 1.0);
        float wave = charge * exp(-1.5 * (t - front) * (t - front));
        float note = sndChroma(mod(strand * 2.0 + floor(cell * 12.0), 12.0));
        note = note * note * live;
        float hue = (cell > 0.62 ? 0.46 : 0.0) + 0.10 * fract(cell * 7.0) + 0.016 * strand + 0.42 * in_;
        // Along the cables colour only drifts, so that every arc can be followed; the slice wears the other hue.
        float drift = 0.05 * sin(0.8 * at.z) + 0.05 * sin(1.3 * at.x - 0.9 * at.y) + 0.10 * smoothstep(0.8, 3.0, length(at.xy - course(at.z))) + 0.42 * in_;
        hue = mix(drift, hue, smoothstep(0.1, 0.6, drop));
        note *= mix(1.0 - along * along, 1.0, drop);
        vec3 own = ink(hue);
        vec3 c;
        if (kind < 0.5) {
            float pulse = 0.5 + 0.5 * cos(TB_TAU * (along * 1.5 - 0.5 * clock.z));
            c = mix(own, ink(hue + (mod(strand, 3.0) < 0.5 ? 0.40 : 0.16)), (1.0 - in_) * (1.0 - drop) * step(0.5, strand) * step(mod(strand, 3.0), 1.5)) * (0.04 + 0.55 * lit * lit + 0.12 * lit) * (0.75 + 0.25 * step(0.5, fold_));
            c += ink(hue + 0.62) * (0.10 + 0.55 * lit) * (fold_ > 0.5 && fold_ < 1.5 ? 1.0 - drop : 0.0) * smoothstep(0.10, 0.03, px * t / gThick);
            c = mix(c, ink(hue + 0.5) * (0.06 + 0.6 * lit), strand < 0.5 ? mix(0.6 * smoothstep(1.3, 0.5, t), 0.85, max(in_, drop)) * smoothstep(0.05, 0.015, px * t / gThick) : 0.0);
            c += ink(hue + 0.12) * (note * 0.9 + wave * 0.9) * (0.4 + 0.6 * pulse);
        } else if (kind < 1.5) {
            // A cut end: discs in discs.
            float r = length(cut);
            vec2 a = cut; float rr = 1.0; float w1, w2;
            seven(a, rr, 1.0, w1);
            vec2 b = a; float r1 = length(a) / rr;
            seven(b, rr, 1.0, w2);
            float r2 = length(b) / rr;
            float f = px * t / gThick;
            float s1 = smoothstep(1.0, 0.86, r1), s2 = smoothstep(1.0, 0.7 - 3.0 * f, r2) * smoothstep(0.3, 0.05, f);
            c = own * 0.10 + ink(hue + 0.10 + 0.05 * w1) * (0.15 + 0.35 * lit) * s1;
            c += ink(hue + 0.45 + 0.06 * w2) * s2 * s1 * (0.35 + 0.7 * hat + 0.9 * note);
            c += ink(hue + 0.2) * smoothstep(0.10 + 2.0 * f, 0.0, abs(r1 - 0.93)) * 0.5;
            c += own * wave;
        } else if (kind > 2.5) {
            // Stone: rings round the hole, running in.
            float f = px * t * gRings;
            float e = abs(fract(near_ * gRings - 0.4 * clock.x) - 0.5) * 2.0;
            float band = mix(smoothstep(0.5 - f, 0.5 + f, e), 0.5, smoothstep(0.3, 0.9, f));
            float h2 = hue + (kind < 3.5 ? 0.42 : 0.55);
            c = ink(h2) * (0.05 + 0.65 * lit) * (0.30 + 0.70 * band);
            c += ink(h2 + 0.40) * smoothstep(0.80, 1.0, e) * smoothstep(0.5, 0.1, f) * (0.35 + 0.7 * hat + wave);
        } else {
            c = ink(hue + 0.45) * (0.15 + 0.6 * lit) + ink(0.2) * (0.25 + 0.8 * hat + wave);
        }
        c += env * fr * 1.1;
        c += mix(own, vec3(1.0, 0.95, 0.88), 0.6) * pow(max(dot(look, key), 0.0), 36.0) * (0.6 + 0.6 * hat);
        c *= ao;
        // The deeper in the jungle, the darker.
        c *= mix(exp(-mix(0.62, 0.75, drop) * max(length(at.xy - course(at.z)) - mix(free_ + 0.6, gBore, drop), 0.0)), 1.0, max(in_, 0.6 * drop));
        float mist = 1.0 - exp(-mix(0.018, 0.028, drop) * t * t);
        col = mix(c, mix(ink(back + 0.02 * t) * 0.045, end_, smoothstep(5.0, 13.0, t)), clamp(mist, 0.0, 0.92));
    }
    col += 0.8 * glow / (1.0 + 1.5 * max(glow.r, max(glow.g, glow.b)));
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.85 * neonGlow()), 1.0);
}
