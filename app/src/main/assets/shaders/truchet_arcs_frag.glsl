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
//#include lib_truchet

// Truchet Arcs: a carved scroll that never stops rolling itself up, every tile of it a card that can turn over.
//
// Fractal family: multi-scale Truchet tiles (Carlson's winged tiles). A tile carries quarter arcs a third of its side
// wide; it can be split in four, and in the four what was solid is hole and what was hole is solid, so that arcs of every
// size join into one lace. Here a tile splits by turning over in space like a card: the great arcs are on its face, the
// four small tiles on its back, and each of those can turn over again.
//
// The lace is a ribbon, and the ribbon is rolled up into a scroll round a burning axis. Its inside is another colour than
// its outside. Pulled out along its axis the scroll is a cone, a ladder, a spiral stair. All round stands one great bowl,
// floor and sky in one, inlaid with the same tiles laid out by stereographic projection.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       its clock feeds the ribbon through the scroll; its swing fattens the arcs and loosens the roll
//   kick       a wave of tilting cards runs along the ribbon from the heart out, and a ring over the bowl
//   snare      pulls the scroll out along its axis, and it springs back
//   mids       which cards turn over
//   spectrum   the inlay lights along the ribbon, lows at the heart, highs at the free end
//   notes      each size of tile has notes of its own that light its faces
//   hats       the cut edges glint
//   build      every bar the cards split once more and the scroll winds tighter
//   drop       we go in at the open end: the ribbon is a stair winding round us, and runs
//   section    the colours, and the side we see it from
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Card wave, TEXTURE Tile sizes, FLOW Rolling, TONE Enamel, BUILD Unrolling, SPACE Distance
//
// Morph splits more cards, Warp bends the ribbon, Turbulence flutters it, Twist wrings the view, Spawn fattens the arcs,
// Fractal adds the smallest tiles, Front layer opens the scroll, Back layer the bowl. Detail is the length of the walk.
//
// Technique: C. Carlson, "Multi-Scale Truchet Patterns", Bridges 2018. Code written from scratch.

#define TA_PI 3.14159265
#define TA_TAU 6.2831853
#define TA_STEPS 88
#define TA_INKS 12
/** Half the ribbon's width, and a tile's side: three tiles across. */
#define TA_HALF 0.9
#define TA_CELL 0.6
#define TA_BOWL 11.0

vec3 gInk[TA_INKS];
float gT;        // the cards' clock
float gFeed;     // how far the ribbon has run
float gSplit;    // how many sizes down the cards have turned over
int gMost;       // the smallest size drawn
float gLod;      // cards far off keep to their large faces
float gFat;      // added to every arc
vec4 gRoll;      // the scroll: first radius, its growth and its climb by the angle, how far it is wound
float gTurned;   // its turn about its axis
vec3 gWave;      // the kick's wave along the ribbon: place, height, 1/width
vec2 gBend;
vec3 gEye;
// what cards() met
float gLevel;
float gSolid;    // depth into the arc, in tiles of its own size; below 0 in a hole
float gSize;
float gBox;      // above 0 where a turned card has left a gap
float gPitch;    // how far its card is turned, -1..1
vec3 gAt;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

float hash(vec2 c, float lev) { return truchetHash3(vec3(floor(c * 64.0 + 0.5), lev)); }

/** How far the card about c at size `lev` has turned over, 0..1: a slow tide with a grain of chance to it. */
float over(vec2 c, float lev) {
    float w = 0.5 * sin(0.9 * c.x + 0.8 * sin(0.7 * c.y + 0.31 * gT) + 0.23 * gT) + 0.5 * sin(1.1 * c.y - 0.6 * c.x - 0.19 * gT + 1.3);
    return smoothstep(-0.30, 0.30, 0.85 * w + 0.9 * (hash(c, lev) - 0.5) + gSplit - gLod - lev);
}

/**
 * The cards at q (x along the ribbon, y across it, z off it, in tiles). `flat_`: seen straight on, as a picture.
 * Returns the distance to the solid; the globals above say what is there.
 */
float cards(vec3 q, bool flat_, float thick) {
    float size = 1.0, sgn = 1.0, box = -1.0;
    float f = 0.0;
    gPitch = 0.0;
    for (int i = 0; i < 5; i++) {
        float lev = float(i);
        vec2 c = (floor(q.xy / size) + 0.5) * size;
        vec2 u = q.xy - c;
        float g = i >= gMost ? 0.0 : over(c, lev);
        float h = hash(c, lev + 7.0);
        float a = TA_PI * g;
        if (g < 0.5) {
            float w = (c.x - gWave.x) * gWave.z;
            a += gWave.y * exp(-w * w) * (h > 0.5 ? 1.0 : -1.0);
        }
        if (abs(a) > 0.002) {
            float ca = cos(a), sa = sin(a);
            if (h > 0.5) u = u.yx;
            if (flat_) {
                u.x /= (abs(ca) < 0.02 ? 0.02 : ca) * (1.0 + 0.5 * sa * u.y / size);
            } else {
                vec2 r = vec2(ca * u.x + sa * q.z, ca * q.z - sa * u.x);
                u.x = r.x;
                q.z = r.y;
            }
            if (h > 0.5) u = u.yx;
            vec2 e = abs(u) - 0.5 * size;
            box = max(box, max(e.x, e.y));
            gPitch = sa;
            u = clamp(u, -0.4995 * size, 0.4995 * size);
        }
        if (g < 0.5) {
            vec2 v = u / size;
            vec2 k = vec2(v.x < 0.0 ? -0.5 : 0.5, v.y < 0.0 ? -0.5 : 0.5);
            float dc = length(v - k);
            float kind = hash(c, lev + 13.0);
            vec2 m = kind < 0.36 ? vec2(-v.x, v.y) : v;
            if (kind < 0.72) f = 0.166667 - abs(min(length(m - 0.5), length(m + 0.5)) - 0.5);
            else if (kind < 0.86) f = min(dc - 0.333333, 0.30);
            else {
                vec2 w = abs(v);
                f = 0.166667 - min(length(w - vec2(0.5, 0.0)), length(w - vec2(0.0, 0.5)));
                f = max(f, 0.12 - length(v));
            }
            // The wings: a neighbour that has split reaches over the corner it shares.
            float wing = 0.0;
            vec2 at = c + k * size;
            for (int j = 0; j < 3; j++) {
                vec2 o = k * vec2(j == 1 ? -1.0 : 1.0, j == 2 ? -1.0 : 1.0);
                wing = max(wing, over(at + o * size, lev));
            }
            if (i < gMost) f = max(f, 0.166667 * smoothstep(0.5, 0.8, wing) - dc - 0.001);
            gLevel = lev;
            break;
        }
        q.xy = c + u;
        sgn = -sgn;
        size *= 0.5;
    }
    f = sgn * f * size + gFat;
    gSolid = f / size;
    gSize = size;
    gBox = box;
    gAt = q;
    if (flat_) return max(-f, box);
    float th = thick * (0.45 + 0.55 * size);
    float x = -f, y = abs(q.z) - th;
    float r = 0.5 * th;
    float o = max(r - abs(x - y), 0.0) / r;
    return max(max(x, y) + o * o * r * 0.25, box);
}

/** The scroll at p: where it is unrolled (along, across, off, all in tiles), and in w how far beyond its edges. */
vec4 unroll(vec3 p) {
    p.xy += gBend.x * sin(0.9 * p.z + vec2(0.4, 0.5) * gT + vec2(0.0, 1.6));
    p.xy = turn(gTurned) * p.xy;
    float r = length(p.xy);
    float th = atan(p.y, p.x);
    float z = p.z + 0.5 * gRoll.z * gRoll.w;
    float want = (gRoll.y * (r - gRoll.x) + gRoll.z * z) / (gRoll.y * gRoll.y + gRoll.z * gRoll.z);
    float k0 = floor((clamp(want, 0.0, gRoll.w) - th) / TA_TAU + 0.5);
    vec4 best = vec4(0.0, 0.0, 0.0, 1.0e3);
    float least = 1.0e3;
    for (int i = -1; i < 2; i++) {
        float ph = th + TA_TAU * (k0 + float(i));
        float c = clamp(ph, 0.0, gRoll.w);
        float rho = gRoll.x + gRoll.y * c;
        float off = r - rho, along = 0.0;
        if (c != ph) {
            vec2 e = vec2(cos(ph - c), sin(ph - c)) * r;
            off = e.x - rho;
            along = e.y;
        }
        float v = z - gRoll.z * c + gBend.y * sin(3.0 * c - 0.7 * gT);
        vec2 e = max(vec2(abs(along), abs(v) - TA_HALF), 0.0);
        float d = length(vec3(e, max(abs(off) - 0.03, 0.0)));
        if (d < least) {
            least = d;
            float m = c - 0.5 * gRoll.w;
            best = vec4(gRoll.x * c + 0.5 * gRoll.y * (c * c), v + TA_HALF, off, max(e.x, abs(v) - TA_HALF));
            best.x += along - (gRoll.x + 0.25 * gRoll.y * gRoll.w) * 0.5 * gRoll.w;
            gAt.x = c / gRoll.w;
        }
    }
    best /= TA_CELL;
    best.x -= gFeed;
    return best;
}

float gWind;     // where along the ribbon, 0 its heart .. 1 its free end
float gRim;

float map(vec3 p) {
    vec4 s = unroll(p);
    gWind = gAt.x;
    gLod = 0.9 * log2(1.0 + max(length(p - gEye) - 2.0, 0.0) * 0.35);
    float room = length(max(vec2(s.w, abs(s.z) - 0.5), 0.0));
    if (room > 0.12) return (room + 0.02) * TA_CELL * 0.85;
    s.y = clamp(s.y, 0.001, 2.999);
    float d = max(cards(s.xyz, false, 0.055), s.w);
    // Two rails hold the lace.
    float e = min(abs(s.y), abs(3.0 - s.y));
    vec2 b = vec2(min(max(s.w, 0.0) + e, 9.0), s.z);
    gRim = length(b) - 0.045;
    d = min(d, max(gRim, s.w - 0.05));
    d = max(d, 0.8 - length(p - gEye) / TA_CELL);
    return d * TA_CELL * 0.62;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0 * clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0));
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0));
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0));
    float bass = clamp(SND_BASS_ATT - 1.0, -1.0, 1.0) * uSoundDrive;
    float mids = clamp(SND_MID_ATT - 1.0, -1.0, 1.5) * uSoundDrive;
    float treb = clamp(SND_TREBLE_ATT - 1.0, -1.0, 1.5) * uSoundDrive;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.4);
    float drop = SND_IN_DROP;
    float climb = SND_IN_BUILD * (1.0 - exp(-0.4 * SND_CLIMB));
    float part = SND_SECTION_GLIDE;
    float hue = 0.03 * bars + 0.21 * part + 0.33 * drop + 0.7 * (k3 - 0.5);
    for (int i = 0; i < TA_INKS; i++) gInk[i] = pal(float(i) / float(TA_INKS));

    gT = 1.1 * uSoundTimeSped.y + 0.6 * bars;
    gFeed = -(0.55 * uSoundTimeSped.x + 0.35 * bars);
    gSplit = 0.35 + 0.35 * sin(0.5 * bars) + 0.12 * mids * pulse + 1.15 * climb + 0.05 * drop + 3.0 * (k1 - 0.5) + 0.8 * uMorph;
    gMost = 3 + (k1 > 0.75 || uFractal > 0.01 ? 1 : 0);
    gFat = 0.008 * bass * pulse + 0.02 * uSpawn;
    float open_ = k4 + 0.35 * uFrontLayer;
    float wound = mix(3.1 + 0.5 * sin(0.45 * bars) + 1.0 * climb, 6.6, drop) * TA_TAU;
    gRoll.x = mix(0.42 + 0.10 * sin(0.37 * bars) - 0.12 * climb, 0.62, drop) + 0.5 * (open_ - 0.5);
    gRoll.y = mix(0.088 + 0.010 * bass * pulse - 0.018 * climb, 0.026, drop);
    gRoll.z = mix(0.055 + 0.05 * sin(0.6 * bars + 0.6) + 0.035 * snare * pulse + 0.05 * climb, 0.34 + 0.01 * snare * pulse, drop) + 0.28 * max(open_ - 0.5, 0.0) * (1.0 - drop);
    gRoll.w = wound;
    gTurned = 0.30 * bars + 2.6 * (k2 - 0.5) * sin(0.4 * bars) * 2.0;
    gFeed -= 5.0 * (k2 - 0.5) * sin(0.21 * bars) * 2.0;
    gBend = vec2(0.02 + 0.35 * uWarp + 0.04 * k2 + 1.1 * max(k2 - 0.5, 0.0), 0.04 + 0.12 * uTurbulence);
    float len = 0.5 * (2.0 * gRoll.x + gRoll.y * wound) * wound / TA_CELL;
    gWave = vec3((1.05 - 1.3 * kick) * len * 0.75 - gFeed - 0.35 * len, 0.75 * pulse * smoothstep(0.0, 0.3, kick), 0.32);

    // ---- the eye ----
    float side = 0.85 + 0.45 * sin(0.55 * bars + 0.8 + part);
    float lift = 0.35 + 0.30 * sin(0.43 * bars + 2.0);
    float dist = mix(2.7, 6.1, k5) * (1.0 + 0.14 * sin(0.7 * bars) - 0.12 * climb) * (1.0 - 0.3 * uCamDolly);
    dist /= pow(clamp(uSceneView.x, 0.3, 1.0), 0.5);
    vec3 out_ = dist * vec3(sin(side) * cos(lift), sin(lift), -cos(side) * cos(lift));
    vec3 in_ = vec3(0.45 * cos(0.5 * bars), 0.45 * sin(0.5 * bars), 5.2 + 3.0 * (k5 - 0.5));
    vec3 ro = mix(out_, in_, drop);
    vec3 aim = mix(vec3(0.0), vec3(0.5 * cos(0.5 * bars + 1.4), 0.5 * sin(0.5 * bars + 1.4), 0.8), drop);
    gEye = ro;
    vec3 fw = normalize(aim - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    mat3 cam = mat3(rt, cross(fw, rt), fw);
    uv = turn(0.25 * sin(0.33 * bars) + 0.5 * drop * sin(0.5 * bars)) * uv;
    vec3 rd = normalize(cam * (uCamBasis * vec3(uv, uCamFocal)));
    float pixel = 1.0 / (uCamFocal * uResolution.y * 0.5);

    // ---- the walk, and the four taps for the normal ----
    float reach = mix(gRoll.x + gRoll.y * wound, 0.0, 0.0) + 0.4;
    float tall = 0.5 * gRoll.z * wound + TA_HALF + 0.4;
    float ball = length(vec2(reach, tall));
    float b = dot(ro, rd), disc = b * b - dot(ro, ro) + ball * ball;
    float t = disc > 0.0 ? max(-b - sqrt(disc), 0.02) : 1.0e3;
    float end = disc > 0.0 ? -b + sqrt(disc) : 0.0;
    float n = min(uSteps * 0.92, float(TA_STEPS)), used = 0.0;
    bool hit = false;
    vec3 at = vec3(0.0), nor = vec3(0.0);
    vec4 got = vec4(0.0);
    vec4 got2 = vec4(0.0);
    int tap = -1;
    float lamp = 0.0;
    for (int i = 0; i < TA_STEPS + 4; i++) {
        vec3 kk = tap == 0 ? vec3(1.0, -1.0, -1.0) : tap == 1 ? vec3(-1.0, -1.0, 1.0) : tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
        float eps = max(0.8 * pixel * t, 0.0015);
        if (tap < 0 && (t > end || used > n)) break;
        vec3 p = tap < 0 ? ro + rd * t : at + kk * eps;
        float d = map(p);
        if (tap >= 0) {
            nor += kk * d;
            if (++tap > 3) break;
            continue;
        }
        if (d < 0.7 * pixel * t + 0.0005) {
            hit = true;
            at = p;
            got = vec4(gSolid, gLevel, mod(gLevel, 2.0) > 0.5 ? -gAt.z : gAt.z, gWind);
            got2 = vec4(gRim, gSize, gPitch, abs(gAt.z) - 0.5 * 0.055 * (0.45 + 0.55 * gSize));
            tap = 0;
            continue;
        }
        used += 1.0;
        t += d;
    }

    // ---- the bowl: floor and sky in one ----
    vec3 c0 = ro - vec3(0.0, 1.5, 0.0);
    float bb = dot(c0, rd);
    float tb = -bb + sqrt(max(bb * bb - dot(c0, c0) + TA_BOWL * TA_BOWL, 0.0));
    vec3 s = (c0 + rd * tb) / TA_BOWL;
    s = growBackdrop(s, 0.25);
    float up = 1.0 / max(1.06 - s.y, 0.04);
    vec2 w = s.xz * up;
    w = turn(0.06 * gT) * w;
    w += 0.10 * sin(2.3 * w.yx + vec2(0.3, -0.25) * gT);
    float ringAt = length(w) - 2.6 * (1.0 - kick);
    float ring = exp(-9.0 * ringAt * ringAt) * smoothstep(0.0, 0.3, kick) * pulse;
    float keep = gSplit;
    gSplit = 0.75 + 0.45 * sin(0.4 * bars + 2.0) + 0.5 * climb + 1.2 * (k1 - 0.5);
    gWave = vec3(0.0);
    gFat = 0.0;
    gLod = 0.0;
    vec2 bw = w * 2.6 + vec2(0.05, 0.03) * gT;
    float bpx = pixel * tb / TA_BOWL * up * 2.6;
    vec3 rel = vec3(0.0);
    float gap_ = 0.0, bs = 0.0, bl = 0.0, bz = 1.0, bp = 0.0;
    for (int i = 0; i < 3; i++) {
        if (hit) break;
        float d = cards(vec3(bw + (i == 1 ? vec2(0.012, 0.0) : i == 2 ? vec2(0.0, 0.012) : vec2(0.0)), 0.0), true, 0.0);
        float dome = min(max(-d, 0.0) / gSize, 0.16);
        rel[i] = sqrt(dome * (0.32 - dome)) * gSize;
        if (i == 0) { bs = max(-d / gSize, -0.3); gap_ = smoothstep(0.0, 2.0 * bpx, gBox); bl = gLevel; bz = gSize; bp = gPitch; }
    }
    vec2 slope = (rel.yz - rel.x) / 0.012;
    vec3 bn = normalize(vec3(-slope, 1.0));
    float e = bpx / bz;
    float bin = smoothstep(-e, e, bs);
    float note = sndChroma(mod(3.0 * bl + 2.0, 12.0));
    float bh = hue + 0.45 + 0.13 * bl + 0.05 * sin(2.0 * w.x + gT * 0.2);
    float lit = clamp(dot(bn, normalize(vec3(-0.6, 0.5, 0.55))), 0.0, 1.0);
    vec3 back = ink(bh) * (0.05 + 0.42 * lit * lit) * bin;
    back += ink(bh + 0.3) * pow(clamp(dot(bn, normalize(vec3(0.5, -0.3, 0.8))), 0.0, 1.0), 12.0) * 0.35 * bin;
    float rings = 0.5 + 0.5 * cos(TA_TAU * (9.0 * bs - 0.35 * gT));
    back += ink(bh + 0.55) * (1.0 - bin) * (0.05 + 0.30 * rings * smoothstep(0.12, 0.03, e)) * (0.6 + 0.5 * note);
    back += ink(bh + 0.18) * smoothstep(0.035 + 1.5 * e, 0.0, abs(bs)) * (0.45 + 0.6 * ring + 0.35 * hat);
    back *= 0.75 + 0.9 * ring + 0.25 * sin(1.7 * w.x + 0.9 * w.y + 0.3 * gT);
    float stream = 0.5 + 0.5 * sin(9.0 * w.x + 3.0 * sin(5.0 * w.y + 0.5 * gT) + 0.4 * gT);
    back = mix(back * (1.0 - 0.45 * abs(bp)), ink(hue + 0.62 + 0.2 * stream) * (0.13 + 0.42 * stream * stream), gap_);
    back *= mix(1.0, 0.25, smoothstep(0.35, 0.95, s.y));

    vec3 col = back;
    vec3 a = vec3(ro.xy, 0.0);
    if (hit) {
        nor = normalize(nor + 1.0e-9);
        float wall = smoothstep(0.03, 0.0, got.x) ;
        bool rail = got2.x < 0.02;
        float face = got.z > 0.0 ? 1.0 : 0.0;
        float lev = got.y;
        float nt = sndChroma(mod(2.0 + 5.0 * lev + 3.0 * face, 12.0));
        float band = min(sndSpectrum(0.05 + 0.75 * got.w), 1.0);
        float h = hue + 0.055 * lev + 0.36 * face + 0.16 * got.w;
        float occ = clamp(1.2 - 0.9 * used / n, 0.15, 1.0);
        vec3 key = normalize(vec3(0.5, 0.8, -0.55));
        float dif = clamp(0.5 + 0.5 * dot(nor, key), 0.0, 1.0);
        dif *= dif;
        // The burning axis lights whatever faces it.
        vec3 toAxis = -vec3(at.xy, 0.0);
        float ra = length(toAxis);
        float hot = clamp(dot(nor, toAxis / max(ra, 1.0e-3)), 0.0, 1.0) / (0.5 + 0.8 * ra * ra);
        float q = got.x;
        vec3 base = ink(h);
        float fine = smoothstep(3.6, 1.2, pixel * t / (TA_CELL * got2.y) * 60.0);
        float line_ = smoothstep(0.35, 0.85, cos(TA_TAU * (q * 13.0 - 0.25)));
        base = mix(base, ink(h + 0.22) * 0.45, line_ * fine * 0.8);
        float inlay = smoothstep(0.018, 0.006, abs(q - 0.105)) * fine;
        vec3 ref = reflect(rd, nor);
        float fres = pow(1.0 - clamp(-dot(nor, rd), 0.0, 1.0), 4.0);
        col = base * (0.10 + 0.85 * dif) * occ;
        col += base * ink(hue + 0.12) * hot * (1.6 + 1.0 * drop) * occ;
        col += ink(h + 0.5) * inlay * (0.35 + 1.5 * band * band + 1.2 * nt * nt);
        col = mix(col, ink(h + 0.08) * (0.35 + 0.65 * dif + 0.9 * hat), rail ? 0.85 : wall * 0.75);
        col += mix(ink(h + 0.3), vec3(1.0), 0.4) * pow(clamp(dot(ref, key), 0.0, 1.0), 24.0) * (0.35 + 0.8 * hat) * occ;
        col += ink(hue + 0.62) * fres * 0.45;
        col = mix(col, ink(hue + 0.5) * 0.11, 1.0 - exp(-0.004 * t * t * t * 0.3));
    }
    // The heart of the scroll, a fire at the far end of the stair.
    vec3 heart = vec3(0.0, 0.0, 0.3 - tall) - ro;
    vec3 hc = cross(rd, heart);
    float hq = length(hc), hz = dot(rd, heart);
    // Five tongues of fire that wind outward, so the end of the stair is a blaze and no round disc.
    float tongue = 0.5 + 0.5 * cos(5.0 * atan(hc.y, hc.x) + 4.0 * log(hq + 0.03) - 0.8 * uSoundTimeSped.y);
    tongue = mix(0.35, tongue * tongue, smoothstep(0.0, 0.22, hq));
    col += ink(hue + 0.12 + 0.16 * tongue) * step(0.0, hz) * (0.16 / (0.16 + hq * hq)) * (0.12 + 1.5 * tongue) * (1.5 + 0.5 * max(bass, 0.0) * pulse) * drop;
    // The axis itself, a thread of light seen through the holes.
    vec3 rx = cross(rd, vec3(0.0, 0.0, 1.0));
    float gap = abs(dot(ro, rx)) / max(length(rx), 1.0e-3);
    float ta = -dot(ro.xy, rd.xy) / max(dot(rd.xy, rd.xy), 1.0e-3);
    float za = abs(ro.z + rd.z * ta);
    float seen = (hit && t < ta) ? 0.0 : 1.0;
    float core = 0.010 / (0.010 + gap * gap) * step(0.0, ta) * smoothstep(tall + 0.6, 0.2, za);
    col += ink(hue + 0.12) * core * seen * (0.55 + 0.4 * max(treb, 0.0) * pulse) * (1.0 - 0.8 * drop);
    col += ink(hue + 0.12) * 0.07 / (0.12 + gap) * smoothstep(tall + 1.5, 0.0, za) * (1.0 - 0.7 * drop);

    col *= 1.0 - 0.5 * dot(vUv - 0.5, vUv - 0.5);
    col = max(mix(vec3(dot(col, vec3(0.3, 0.6, 0.1))), col, 1.18), 0.0) * 1.7;
    col = col / (1.0 + 0.55 * col);
    fragColor = vec4(grade(col), 1.0);
}
