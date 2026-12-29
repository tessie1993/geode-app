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
//#include lib_sdf3
//#include lib_arbor

// Arbor Grove: a tree built of cubes standing on cubes, in an avenue of its own kind.
//
// Fractal family: the Pythagoras tree. On every cube stands a right-angled roof, and on each of the roof's two slopes a
// smaller cube, for ever. The angle of the roof is the tree's whole character: even, it is a broad crown; uneven, it
// curls into a fern; and each cube may take a quarter turn on its slope, which makes a flat fan into a bush.
//
// The ground is Pythagoras's as well: the pavement of squares in two sizes that proves his theorem, its two sides
// sliding against each other, every square paved again inside. The sky is the same pavement rolled up by the complex
// logarithm, so that it runs in a spiral into its own middle without a seam. The ground is a dark mirror.
//
// ---- audio ------------------------------------------------------------------
//
//   kick         a wave runs up the tree, swelling one generation of cubes after another, while a ring of light runs
//                out over the pavement and through the sky
//   spectrum     every generation of cubes is a band, the seed the lows, the twigs the highs: loud, it glows and fills
//                out; quiet, it draws in
//   bass         opens and closes the angle of the roofs; its clock draws the sky inward
//   mids         curl the branches; their clock turns the squares in the panels
//   snare        knocks every cube round on its slope
//   treble, hats light among the twigs, glints on their bars
//   chroma       every paving square is a note and lights when it sounds
//   build        bar by bar the crown winds itself up into a bud, its cubes open into lanterns and it leaves the ground
//   drop         the bud bursts: a tree out of all six faces of the seed cube, hung in the air, the avenue gone
//   section      another turn of the cubes, another colour
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Pulse, TEXTURE Lantern cubes, FLOW Curl, TONE Colours, BUILD Growth, SPACE Distance
//
// Morph grows more generations, Warp curls them, Turbulence gives each generation an angle of its own, Twist turns the
// cubes on their slopes. Spawn, Fractal, the layers and Life are lib_arbor_field's. Detail is the length of the walk.
//
// Cost: at most 84 readings of the tree, one mirror, no noise. A bough is climbed only while something on it could be
// nearer than what is found; the mirror, the avenue and the copies stop at larger cubes. Written from scratch.

#define GR_TAU 6.2831853
#define GR_LEVELS 9
#define GR_STEPS 84
#define GR_FAR 26.0
#define GR_INKS 12

vec3 gInk[GR_INKS];
/** For each generation: cosine and sine of the elbow; cosine and sine of the quarter turn. */
vec4 gElbow[GR_LEVELS];

/**
 * For each generation: how much the wave swells its cubes, its band of the spectrum, and the ball round a cube and all
 * that grows on it, how high its middle and how wide.
 */
vec4 gSwell[GR_LEVELS];
vec2 gCurl;
float gGrow;
float gStar;      // 0 standing on the ground .. 1 a tree out of every face of the seed cube
float gCore;      // how deep the panels lie: a carved block .. a lantern with a loose core
float gBar;       // the width of the frame round a panel
float gLift;
float gFloor;
float gHue;
vec2 gTile;       // the two sides of the pavement's squares
float gZoom;
float gWide;      // how much of the sky's spiral is seen
vec2 gRing;       // the kick's ring: how far out, how strong
float gAvenue;
float gClock;
int gAsked;       // how often the trees have been asked for at this point
float gNearest;   // the nearest found there so far
vec3 gPoint;
float gTrust;     // a bough this near the nearest found, as a share, is not climbed: 0.9 on the way, 1 for the slope
float gWithin = 1.0e3;   // nothing farther than this is asked for
float gSpeck;     // a cube smaller than this is under a pixel

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/**
 * The tree, its seed cube of side 1 standing on the origin. x how far; and in the hit: generation, how far across a
 * frame bar, which panel. Whatever is no nearer than `near` is left out.
 */
ArborHit tree(vec3 p, float grow, float px, float near) {
    ArborHit hit = arbHit(near);
    // A bough well clear of the point is not climbed: the ball round it says how far.
    float clear_ = near;
    float path = 0.0;
    // The two brothers that stand on a roof; first of all the seed, alone.
    vec4 one = vec4(p, 1.0);
    vec4 two = vec4(0.0, 1.0e3, 0.0, 1.0);
    // The branch not taken that comes nearest: its place, size, generation, and how near it can be.
    vec4 other = vec4(0.0);
    vec2 otherAt = vec2(0.0);
    float otherIn = 1.0e3;
    int i = 0;
    for (int walk = 0; walk < 2 * GR_LEVELS; walk++) {
        float fill = i < GR_LEVELS ? 0.5 * min(grow - float(i), 1.0) : 0.0;
        bool over = fill <= 0.0 || max(one.w, two.w) < px;
        if (!over) {
            vec4 sw = gSwell[i];
            fill *= 0.965 + sw.x;
            for (int k = 0; k < 2; k++) {
                vec4 c = k == 0 ? one : two;
                vec3 at = c.xyz - vec3(0.0, fill, 0.0);
                vec3 b = abs(at);
                float m = max(b.x, max(b.y, b.z)) - fill;
                if (m * c.w > hit.d) continue;
                float mid = max(min(b.x, b.y), min(max(b.x, b.y), b.z));
                // A frame of bars, and in it a block set back by gCore.
                float d = max(m, fill * (1.0 - gBar) - mid);
                float in_ = m + fill * gCore;
                float e = min(d, in_);
                if (m > 0.0) e = max(e, length(max(b - fill, 0.0)));
                e *= c.w;
                if (e < hit.d) {
                    hit.d = e;
                    hit.level = float(i);
                    hit.path = path + float(k);
                    hit.along = d < in_ ? 1.0 : 0.0;
                    hit.mat = vec4(at / fill, c.w);
                }
            }
            // Go on up the nearer; the farther is kept in mind.
            {
                float d1 = (length(one.xyz - vec3(0.0, sw.z, 0.0)) - sw.w) * one.w;
                float d2 = (length(two.xyz - vec3(0.0, sw.z, 0.0)) - sw.w) * two.w;
                bool first = d1 < d2;
                float far_ = max(d1, d2);
                float loose = gTrust * hit.d;
                if (far_ > loose) clear_ = min(clear_, far_);
                else if (far_ < otherIn && otherIn < 1.5e3) {
                    otherIn = far_;
                    other = first ? two : one;
                    otherAt = vec2(float(i), path + (first ? 1.0 : 0.0));
                }
                if (!first) { one = two; path += 1.0; }
                float near_ = min(d1, d2);
                over = near_ > loose;
                if (over) clear_ = min(clear_, near_);
            }
        }
        if (over) {
            // The end of this walk. If the branch not taken could hold something nearer, down that one, once.
            if (otherIn >= gTrust * hit.d) {
                if (otherIn < 1.0e3) clear_ = min(clear_, otherIn);
                break;
            }
            otherIn = 2.0e3;
            one = other;
            i = int(otherAt.x);
            path = otherAt.y;
        }
        // Up onto the roof, and out over both its slopes; there each cube tips by the curl and takes its quarter turn.
        vec4 el = gElbow[i];
        vec2 r = one.xy - vec2(el.x * el.x - 0.5, 1.0 + el.x * el.y);
        vec2 rl = r + 0.5 * el.x * el.xy;
        vec2 rr = r - 0.5 * el.y * vec2(el.y, -el.x);
        rl = vec2(dot(rl, el.xy), dot(rl, vec2(-el.y, el.x)));
        rr = vec2(dot(rr, vec2(el.y, -el.x)), dot(rr, el.xy));
        vec3 pl = vec3(gCurl.x * rl.x + gCurl.y * rl.y, gCurl.x * rl.y - gCurl.y * rl.x, one.z) / el.x;
        vec3 pr = vec3(gCurl.x * rr.x - gCurl.y * rr.y, gCurl.x * rr.y + gCurl.y * rr.x, one.z) / el.y;
        float s = one.w;
        one = vec4(el.z * pl.x + el.w * pl.z, pl.y, el.z * pl.z - el.w * pl.x, s * el.x);
        two = vec4(el.z * pr.x + el.w * pr.z, pr.y, el.z * pr.z - el.w * pr.x, s * el.y);
        path *= 2.0;
        i++;
    }
    if (clear_ < hit.d) {
        hit.d = clear_;
        if (hit.mat.w == 0.0) hit.along = -1.0;
    }
    return hit;
}

ArborHit arborMap(vec3 p) {
    // The field asks again for Spawn's twin, for Fractal's children and for each of Life's births. What was found before
    // says how near this one must come to be seen at all, and how small a cube of it is under a pixel.
    float within = gWithin;
    float speck = gSpeck;
    bool twin = gAsked == 1 && uSpawn > 0.0;
    bool child = gAsked > 0 && !twin && gGrowBirthR.x > 1.0e8;
    if (gAsked > 0 && !twin) {
        float small = 1.0 / 3.0;
        if (!child) {
            small = gGrowBirthS;
            within = min(within, gNearest) / small;
            float ball = length(gGrowBirthR) - gGrowBirthBall;
            if (ball > min(within, 0.25)) { ArborHit far_ = arbHit(ball); far_.along = -1.0; return far_; }
        } else {
            // The children live only in a skin on the tree: well outside it that skin is all there is to know.
            if (gNearest > growFractalReach(0.2) + 0.08) { ArborHit skin = arbHit(0.0); skin.along = -1.0; return skin; }
            within = min(within, gNearest) / small;
        }
        // The copies are drawn coarser, and only the first stands in its avenue.
        speck *= 2.5 / small;
    } else if (twin) { within = min(within, gNearest); speck *= 1.6; }
    ArborHit h = arbHit(within);
    float seam = 1.0e3;
    // The hero, then the nearest of the avenue.
    for (int i = min(int(uLife), 0); i < 3; i++) {
        vec3 q = p - vec3(0.0, gLift, 0.0);
        float grow = gGrow;
        float big = 1.0;
        float reach = 3.3;
        float edge = 1.0e3;
        if (i == 1) {
            // After the drop: out of the nearest of the seed cube's five other faces.
            if (gStar < 0.02) continue;
            grow = 1.0 + (grow - 1.0) * gStar;
            q.y -= 0.5;
            vec3 a = abs(q);
            // Never past the plane where the next face takes over; above the seed only the four sides meet.
            edge = a.x > a.z ? a.x - a.z : a.z - a.x;
            if (q.y <= 0.0) edge = min(edge, abs(a.y - max(a.x, a.z)));
            edge = max(0.7 * edge, child ? 0.12 : 0.03);
            if (a.x > a.z && (a.x > a.y || q.y > 0.0)) q = vec3(q.y * sign(q.x), a.x, q.z);
            else if (a.z > a.y || q.y > 0.0) q = vec3(q.x, a.z, q.y * sign(q.z));
            else q = vec3(q.x, a.y, q.z);
            q.y += 0.5;
        }
        if (i == 2) {
            if (gAvenue < 0.02 || gAsked > 0) break;
            big = 1.25;
            float z = q.z - 2.6;
            float cell = clamp(floor(z / 5.0 + 0.5), 0.0, 3.0);
            q = vec3(abs(p.x) - 4.6 - 0.35 * cell, p.y - gFloor, z - 5.0 * cell);
            q.xz = turn(0.5 + 0.7 * cell) * q.xz;
            q /= big;
            grow = gAvenue * 6.5;
            reach = 3.0;
        }
        float ball = max(length(q - vec3(0.0, 1.4, 0.0)) - reach, length(q - vec3(0.0, gSwell[0].z, 0.0)) - gSwell[0].w) * big;
        if (ball > 0.4) {
            if (ball < h.d) { h.d = ball; h.along = -1.0; }
            continue;
        }
        ArborHit c = tree(q, grow, speck / big * (i == 2 ? 3.0 : 1.0), h.d / big);
        seam = min(seam, edge);
        c.d *= big;
        c.mat.w *= big;
        c.tip = i == 2 ? 1.0 : 0.0;
        // A tree that found nothing hands back the limit it was given, rounded: that must not win.
        if (c.d < h.d && (c.mat.w > 0.0 || c.along < 0.0)) h = c;
    }
    if (seam < h.d) {
        h.d = seam;
        h.along = -1.0;
    }
    if (gAsked > 0 && h.mat.w == 0.0 && h.along == 0.0) h.d = 1.0e6;
    if (gAsked == 0) gNearest = h.d;
    else if (twin) gNearest = min(gNearest, gGrowSet ? growClearEye(h.d, gPoint, 0.6) : h.d);
    gAsked++;
    return h;
}

//#include lib_arbor_field

/**
 * The pavement: Pythagoras's own, squares of two sizes, no two of a size sharing an edge. At p, sides ab: the square's
 * number, where in it (-1..1), and in z which size (0 great, 1 small), w how far from its edge.
 */
vec4 pave(vec2 p, vec2 ab, out vec2 id) {
    float l = dot(ab, ab);
    vec2 g = floor(vec2(dot(p, ab), dot(p, vec2(-ab.y, ab.x))) / l);
    vec4 o = vec4(0.0);
    id = vec2(0.0);
    for (int i = 0; i < 4; i++) {
        vec2 c = g + vec2(-float(i & 1), float(i >> 1));
        vec2 q = p - c.x * ab - c.y * vec2(-ab.y, ab.x);
        vec2 e = q - 0.5 * ab.x;
        float d = max(abs(e.x), abs(e.y));
        if (d <= 0.5 * ab.x) { o = vec4(2.0 * e / ab.x, 0.0, 0.5 * ab.x - d); id = c; break; }
        e = q - vec2(ab.x, 0.0) - 0.5 * ab.y;
        d = max(abs(e.x), abs(e.y));
        if (d <= 0.5 * ab.y) { o = vec4(2.0 * e / ab.y, 1.0, 0.5 * ab.y - d); id = c + 0.5; break; }
    }
    return o;
}

float hash2(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

/** Pavement within pavement: every square paved again. */
vec3 mosaic(vec2 p, float hue, float px, float lit, float rings, float deep) {
    vec3 col = vec3(0.0);
    float w = 1.0;
    vec2 ab = gTile;
    for (int i = 0; i < 3; i++) {
        vec2 id;
        vec4 t = pave(p, ab, id);
        float h = hash2(id + 7.0 * float(i));
        float size = mix(ab.x, ab.y, t.z);
        float note = sndChroma(floor(12.0 * h));
        note *= note;
        // Squares in the square, turning as they shrink.
        float line = smoothstep(0.045 + px, 0.012, t.w);
        vec3 body = ink(hue + 0.16 * t.z + 0.06 * h + 0.05 * float(i));
        float bowl = 1.0 - max(abs(t.x), abs(t.y));
        float nest = abs(fract(3.0 * bowl - rings) - 0.5) * 2.0;
        vec3 c = body * (0.16 + 0.40 * bowl * bowl + 0.55 * note * lit) * (0.55 + 0.45 * smoothstep(0.1, 0.5, nest));
        c = mix(c, ink(hue + 0.55 + 0.1 * t.z) * (0.55 + 0.7 * note * lit), line * 0.85);
        col = mix(col, c, w);
        w *= max(deep, smoothstep(0.35, 0.75, 1.1 * abs(2.0 * fract(h * 7.0 + 0.10 * gClock) - 1.0))) * smoothstep(0.30, 0.06, px / size);
        if (w < 0.02) break;
        p = t.xy * 1.5 + 3.0 * h;
        px *= 3.0 / size;
        p = turn(0.3) * p;
    }
    return col;
}

/** The sky: the same pavement, rolled up by the complex logarithm into a spiral that runs into its own middle. */
vec3 sky(vec3 d, float px, float lit) {
    vec2 z = vec2(d.x, d.y - 0.10) / (1.12 + d.z) * gWide;
    float r = max(length(z), 1.0e-3);
    // One slow swell runs through it, warp fed by warp.
    vec2 w = 2.2 * z;
    w += 0.45 * sin(1.7 * w.yx + vec2(0.0, 1.9) + vec2(0.5, -0.4) * gClock);
    w += 0.35 * sin(2.3 * w.yx + vec2(2.6, 0.7) - vec2(0.3, 0.45) * gClock);
    float v = 0.5 + 0.5 * sin(2.6 * w.x + 2.0 * w.y + 1.5 * log(r));
    float ring = (r - 0.55 * gRing.x) * 6.0;
    vec2 lg = vec2(log(r) + 0.10 * gRing.y * ring * exp(-ring * ring) - gZoom, atan(z.y, z.x));
    lg += 0.09 * vec2(sin(3.0 * lg.y + w.x), 0.0);
    // Once round must be a whole step of the pavement: so many squares along one way, so many along the other.
    vec2 u = gTile;
    vec2 step_ = vec2(7.0 * u.x - 3.0 * u.y, 7.0 * u.y + 3.0 * u.x) / GR_TAU;
    vec2 m = vec2(step_.y, -step_.x);
    vec2 p = vec2(lg.x * m.x - lg.y * m.y, lg.x * m.y + lg.y * m.x);
    float e = px / r * length(m);
    vec3 col = mosaic(p, gHue + 0.40 + 0.12 * v, e, lit, gClock * 0.35, smoothstep(0.55, 1.0, r));
    col *= (0.55 + 1.6 * v * v) * (1.0 - 0.35 * gStar);
    col += ink(gHue + 0.72) * 0.14 * (1.0 - v);
    col += ink(gHue + 0.08) * (0.55 * exp(-7.0 * r) + 0.35 * exp(-ring * ring) * gRing.y);
    return col;
}

void main() {
    vec2 uv = view();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0 * clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0));
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0));
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0));
    float bass = clamp(SND_BASS_ATT - 1.0, -1.0, 1.0) * uSoundDrive;
    float mids = clamp(SND_MID_ATT - 1.0, -1.0, 1.5) * uSoundDrive;
    float treb = clamp(SND_TREBLE_ATT - 1.0, -1.0, 1.5) * uSoundDrive;
    float bars = SND_BAR_COUNT + mix(clamp(SND_BAR_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BAR_PHASE), 0.35);
    float drop = SND_IN_DROP;
    float climb = SND_CLIMB;
    float wind_ = SND_IN_BUILD * (1.0 - exp(-0.45 * climb));
    float part = SND_SECTION_GLIDE;
    gClock = 0.20 * uSoundTimeSped.y;
    gHue = 0.045 * bars + 0.13 * part + 0.22 * drop + 0.5 * (k3 - 0.5);
    for (int i = 0; i < GR_INKS; i++) gInk[i] = pal(float(i) / float(GR_INKS));

    // ---- the tree ----
    float sway = sin(0.55 * bars) * (0.5 + k2);
    float elbow = 0.785 + 0.20 * sway * (1.0 - 0.6 * drop) + (0.10 * bass) * pulse + 0.25 * wind_ - 0.10 * drop;
    float quarter = 1.5707963 * (0.5 + 0.5 * sin(0.42 * bars + 0.8 + 1.4 * part)) * (1.0 - 0.8 * wind_) * (1.0 - 0.7 * drop) + 1.1 * drop + 0.35 * snare * pulse + 0.8 * uTwist;
    float curl = 0.10 * sin(0.37 * bars + 1.0) + 0.08 * mids * pulse + 0.55 * wind_ - 0.05 * drop + 0.9 * (k2 - 0.5) + 0.4 * uWarp;
    gCurl = vec2(cos(curl), sin(curl));
    float front = 9.0 * (1.0 - kick);
    float hit_ = smoothstep(0.0, 0.25, kick) * pulse;
    for (int i = 0; i < GR_LEVELS; i++) {
        float f = float(i);
        // The outer cubes answer a little later than the inner ones.
        float e = elbow + 0.10 * sin(0.55 * bars - 0.45 * f) + 0.35 * uTurbulence * sin(2.4 * f + gClock);
        e = clamp(e, 0.50, 1.07);
        float q = quarter + 0.12 * sin(0.42 * bars - 0.5 * f);
        gElbow[i] = vec4(cos(e), sin(e), cos(q), sin(q));
        float away = f - front;
        gSwell[i] = vec4(0.13 * exp(-0.7 * away * away) * hit_, min(sndSpectrum(0.05 + 0.10 * f), 1.0), 0.0, 0.0);
        // Every generation is a band: where its band is quiet its cubes draw in.
        gSwell[i].x -= 0.16 * pulse * (1.0 - smoothstep(0.05, 0.75, gSwell[i].y));
    }
    float detail = uSteps < 80.0 ? 2.0 : uSteps < 104.0 ? 1.0 : 0.0;
    gGrow = clamp(mix(4.0, 11.5, k4) + 2.0 * uMorph - 0.5 * detail, 3.0, float(GR_LEVELS));
    // From the last twigs down: the ball round a cube holds the two balls on its roof.
    vec2 up = vec2(0.5, 0.0);
    for (int i = GR_LEVELS - 1; i >= 0; i--) {
        float fill = 0.5 * clamp(gGrow - float(i), 0.0, 1.0);
        float side = 2.0 * fill * (0.965 + max(gSwell[i].x, 0.0));
        vec2 el = gElbow[i].xy;
        // The middles of the two balls above, each up its own slope, tipped by the curl.
        vec2 l = vec2(el.x * el.x - 0.5, 1.0 + el.x * el.y) - 0.5 * el.x * el + el.x * up.x * vec2(-gCurl.y * el.x - gCurl.x * el.y, gCurl.x * el.x - gCurl.y * el.y);
        vec2 r = vec2(el.x * el.x - 0.5, 1.0 + el.x * el.y) + 0.5 * el.y * vec2(el.y, -el.x) + el.y * up.x * vec2(gCurl.x * el.x + gCurl.y * el.y, gCurl.x * el.y - gCurl.y * el.x);
        float top = up.y > 0.0 ? max(side, max(l.y + el.x * up.y, r.y + el.y * up.y)) : side;
        float mid = 0.5 * top;
        float wide = length(vec3(0.5 * side, 0.5 * side, max(mid, side - mid)));
        if (up.y > 0.0) wide = max(wide, max(length(l - vec2(0.0, mid)) + el.x * up.y, length(r - vec2(0.0, mid)) + el.y * up.y));
        up = vec2(mid, wide);
        gSwell[i].zw = up;
    }
    gStar = max(smoothstep(0.05, 1.0, drop), smoothstep(0.55, 1.0, k4));
    gCore = mix(0.05, 0.42, smoothstep(0.0, 1.0, 0.25 + 0.2 * sin(0.8 * bars) + 0.75 * drop + 0.35 * wind_)) * min(2.0 * k1, 1.0) + 0.5 * max(k1 - 0.5, 0.0) + 0.015;
    gBar = k1 < 0.5 ? mix(0.46, 0.20, 2.0 * k1) : mix(0.20, 0.07, 2.0 * k1 - 1.0);
    float hang = max(max(drop, 0.35 * wind_), 0.8 * gStar);
    gLift = 0.05 + 1.1 * hang + 0.10 * hang * sin(0.9 * bars);
    gFloor = -1.6 * drop - 0.4 * (k5 - 0.5);
    gAvenue = clamp(1.0 - 1.1 * drop, 0.0, 1.0);
    float ratio = 0.52 + 0.22 * sin(0.33 * bars + 0.5) + 0.15 * drop;
    gTile = normalize(vec2(1.0, ratio)) * 1.1;
    gWide = 0.55 + 0.9 * k5 * k5 + 0.45 * k5;
    gZoom = 0.16 * uSoundTimeSped.x;
    gRing = vec2(4.5 * (1.0 - kick), hit_);

    // ---- the eye: one long swing round the tree, low, high, near, far ----
    float yaw = 0.85 * sin(0.52 * bars + 0.2) + 0.5 * drop * sin(0.5 * bars) + CAM_SPIN_UNIT * 8.0 * (uCamTravel - uTime);
    float high = mix(0.9 + 0.75 * sin(0.47 * bars + 2.2), 1.5, 0.6 * wind_ + 0.4 * drop);
    float dist = mix(4.4, 7.8, k5) * (1.0 + 0.20 * sin(0.63 * bars) - 0.22 * wind_ + 0.12 * drop) * (1.0 - 0.3 * uCamDolly);
    dist /= pow(clamp(uSceneView.x, 0.3, 1.0), 0.45);
    vec3 aim = vec3(0.0, mix(1.65, 0.5 + gLift, drop), 0.0);
    vec3 ro = aim + dist * vec3(sin(yaw) * 0.97, 0.0, -cos(yaw));
    ro.y = max(high, gFloor + 0.3);
    vec3 fw = normalize(aim - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    mat3 cam = mat3(rt, cross(fw, rt), fw);
    float roll = 0.14 * sin(0.41 * bars) * (1.0 + drop);
    uv = turn(roll) * uv;
    vec3 rd = normalize(cam * (uCamBasis * vec3(uv, uCamFocal)));
    growSetup(ro, 3.0, true);
    gGrowBasis = cam;

    float pixel = 1.0 / (uCamFocal * uResolution.y * 0.5);
    float n = min(uSteps * 0.875, float(GR_STEPS));
    vec3 eye = ro;
    float t = 0.02;
    float far0 = 0.0;           // what was walked before the pavement threw the ray back
    bool wet = false;
    bool hit = false;
    vec3 pav = vec3(0.0);
    vec2 pavAt = vec2(0.0);
    float glow = 0.0;
    float hot = 0.0;
    float used = 0.0;
    ArborHit h = arbHit(1.0e3);
    ArborHit got = h;
    vec3 at = vec3(0.0);
    vec3 nor = vec3(0.0);
    int tap = -1;
    // One loop for the walk and for the four taps of the slope: one place the field is read.
    for (int i = 0; i < GR_STEPS + 4; i++) {
        vec3 kk = tap == 0 ? vec3(1.0, -1.0, -1.0) : tap == 1 ? vec3(-1.0, -1.0, 1.0) : tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
        float eps = max(0.6 * pixel * (t + far0), 0.0006);
        gSpeck = (uSpawn > 0.0 || uFractal > 0.0 || uLife > 0.0 ? 2.0 : 1.0) * (wet ? 3.5 : 1.3) * pixel * (t + far0);
        gPoint = tap < 0 ? ro + rd * t : at + kk * eps;
        gAsked = 0;
        gTrust = tap < 0 ? 0.9 : 1.0;
        gGrowBirthR = vec3(1.0e9);
        h = arborField(gPoint);
        if (tap >= 0) {
            nor += kk * h.d;
            tap++;
            if (tap > 3) break;
            continue;
        }
        if (h.along >= 0.0 && h.d < 0.9 * pixel * (t + far0) + 0.0004) {
            hit = true;
            got = h;
            at = ro + rd * t;
            tap = 0;
            gWithin = h.d + 6.0 * max(0.6 * pixel * (t + far0), 0.0006);
            continue;
        }
        used += 1.0;
        if (used > n) break;
        float d = h.d * 0.96;
        if (h.along >= 0.0) glow += exp(-16.0 * h.d) * min(d, 0.12) * (h.level > 5.5 ? 1.0 : 0.35);
        t += d;
        if (!wet && rd.y < 0.0) {
            float ts = (gFloor - ro.y) / rd.y;
            if (t > ts) {
                if (ts > GR_FAR) break;
                // The pavement: a dark mirror; the ray goes on, thrown back.
                wet = true;
                far0 = ts;
                ro += rd * ts;
                ro.y += 0.001;
                pavAt = ro.xz;
                rd.y = -rd.y;
                t = 0.02;
            }
        }
        if (t + far0 > GR_FAR) break;
    }

    float lit = 0.5 + 0.8 * pulse * min(SND_LEVEL, 1.0);
    if (hit) nor = normalize(nor + 1.0e-9);
    vec3 env = sky(hit ? reflect(rd, nor) : rd, hit ? 0.03 : pixel, lit);
    vec3 col = env;
    float gone = t + far0;
    if (hit) {
        float ndv = clamp(-dot(nor, rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 4.0);
        float lv = got.level;
        vec3 b = got.mat.xyz;
        vec3 a = abs(b);
        // Which face, and where on it.
        vec2 f = a.x > a.y && a.x > a.z ? b.yz : a.y > a.z ? b.xz : b.xy;
        float hue = gHue + 0.055 * lv + 0.17 * got.tip + 0.06 * fract(got.path * 0.618);
        float band = gSwell[int(lv)].y;
        vec3 key = normalize(vec3(-0.5, 0.75, -0.55));
        float dif = clamp(dot(nor, key) * 0.6 + 0.4, 0.0, 1.0);
        float occ = clamp(1.15 - 1.3 * used / n, 0.25, 1.0);
        vec3 base;
        if (got.along > 0.5) {
            // The bars: metal, bright along their middle.
            base = mix(ink(hue + 0.50), vec3(1.0, 0.82, 0.55), 0.35) * (0.35 + 0.75 * dif);
            col = base * occ + env * (0.35 + 0.8 * rim);
            col += base * (hat * 0.9 * smoothstep(3.0, 7.0, lv) + 6.0 * max(gSwell[int(lv)].x, 0.0));
        } else {
            // The panels: enamel, squares turning inward in squares, lit by this generation's band.
            f /= max(1.0 - gCore, 0.3);
            float w = 1.0;
            float line = 0.0;
            float in_ = 0.0;
            float th = 0.42 * (0.4 + 1.2 * k1) + 0.25 * sin(gClock + lv);
            float k = cos(th) + sin(th);
            mat2 tw = turn(th) * k;
            float e = pixel * gone / (0.5 * got.mat.w);
            for (int i = 0; i < 6; i++) {
                float m = 1.0 - max(abs(f.x), abs(f.y));
                line = max(line, smoothstep(0.10 + 2.0 * e, 0.02, abs(m)) * w);
                if (m > 0.0) in_ = float(i) + 1.0;
                f = tw * f;
                e *= k;
                w *= 0.88 * smoothstep(1.2, 0.3, e);
            }
            base = mix(ink(hue + 0.05 * in_), ink(hue + 0.33), 0.5 * mod(in_, 2.0));
            col = base * (0.12 + 0.55 * dif + 1.5 * band * band * pulse) * occ;
            col += ink(hue + 0.62) * line * (0.35 + 0.9 * band + 0.5 * drop);
            col += env * (0.12 + 0.75 * rim);
        }
        col = mix(col, ink(gHue + 0.45) * 0.10 + env * 0.25, 1.0 - exp(-0.0045 * gone * gone));
    }
    col += ink(gHue + 0.16) * glow * (0.35 + 1.1 * treb * pulse + 0.8 * hat);
    if (wet) {
        float r = length(pavAt);
        float ring = (r - gRing.x) * 1.8;
        float e = pixel * far0 / max(abs(rd.y), 0.08);
        vec3 stone = mosaic(turn(0.10 * bars) * pavAt * 1.25, gHue + 0.05, e * 1.25, lit * 1.3, gClock, 0.0);
        stone *= 0.55 + 1.6 * exp(-ring * ring) * gRing.y + 0.6 * exp(-0.25 * r * r);
        float fr = 0.22 + 0.7 * pow(1.0 - min(abs(rd.y), 1.0), 5.0);
        vec3 seen = mix(stone, col, fr);
        col = mix(seen, col, smoothstep(6.0, 20.0, far0));
    }
    col *= 1.0 - 0.45 * dot(vUv - 0.5, vUv - 0.5);
    // A soft shoulder: light bends over, it never clips.
    col = max(mix(vec3(dot(col, vec3(0.3, 0.6, 0.1))), col, 1.15), 0.0) * 1.6;
    col = col / (1.0 + 0.55 * col);
    fragColor = vec4(grade(col), 1.0);
}
