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
//#include lib_terra

// Paradox Canyon: Escher's endless stair, cut as a gorge and melting. A double staircase winds round a middle it
// never reaches: every time round it arrives one size smaller, so the way down is infinite and the flight never
// lands. The city along it is one fractal, folded a little differently at every step of the way: plazas of square
// turrets melt into coral domes, those into crystal spires, and no two plots are the same width or plan. In the
// middle hang a mirrored ball, holding the whole world again, and an impossible triangle.
//
// THE WORLD TURNS INSIDE OUT. One number, gDepth, is the sign of the relief: at +1 the spiral is a gorge falling
// away, at 0 it lies flat and its paving has become a sheet of interlocking birds, at -1 the same stair stands up
// as a tower while the eye swings out beside it. In the drop a second tower comes down out of the sky point first,
// gravity reversed, and the two meet at the ball. All the while the plan melts from square to circle to triangle
// to octagon, and the arms wind up and unwind.
//
// HOW. A height over the plane in log-polar coordinates (spiral()): log radius plus angle gives the turn of the
// stair, whole turns are the terraces, and the height of a terrace is its own radius, so the picture is the same
// at every size and the zoom (gPhase) runs for ever without a seam. The melt is a swirl of those coordinates, so
// it keeps that property. The buildings are a planar KIFS (plot()), each fold a storey half the size of the last;
// the inlay is an inversion fold (filigree()) drawn by its orbit trap. The hanging world is a fold of the ray's
// height, the ball a turn of the same ray. ONE loop reads the field in ONE place for the march, the edge, the
// normal, the shadow and the reflection, which is what keeps the program small and quick to compile.
// gPhase wraps at 96 turns and its two clocks at whole multiples of 32: hues, hashes and districts repeat on 32.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         the fall runs on the bass clock; the walls steepen and the ball swells
//   spectrum     the stairs are keys: each step stands as high as its band, low notes to high round the turn
//   kick         a wave of rising stairs and roofs runs outward from the middle
//   snare        the paving turns over tile by tile, light side for dark
//   mids         the gold inlay glows, brightest where the fold is deepest
//   hats         the canal flashes, the birds beat their wings
//   chroma       the windows: each belongs to a note and lights while it sounds
//   build        climbs a stage a bar: another impossible triangle unfolds, the gorge fills and winds up, the city
//                folds deeper and melts, the squares become birds, the hues move on by one, the eye screws down in
//   bars         every other bar the plan is a new figure
//   drop         the tower erupts, the eye falls to the horizon and the second world descends
//   section      the hues move round and the city is folded to a new plan
//
// ---- controls ---------------------------------------------------------------
//
//   k0 PULSE   "Stair keys"      how far the stairs and roofs jump to the music
//   k1 TEXTURE "Carving"         from plain blocks to fractal turrets, deep gold inlay
//   k2 FLOW    "Melt"            from ruled stone to a city running like taffy
//   k3 TONE    "Chalk to jewel"  turns the hues, from matt chalk to rainbow glass
//   k4 BUILD   "Gorge or tower"  holds the world down as a gorge or up as a tower
//   k5 SPACE   "Stair coils"     from many tight coils to a few vast terraces
//
// Speed runs the clocks. Complexity (uMorph) turns the paving to birds and lets the plan flow. Fractal grows towers
// on the towers. Chaos (uWarp, uTurbulence, uTwist)
// melts it, pulls the plan into a star and winds the arms. Energy scales every jump. Spawn grows a second row of
// spires out of the stair side; Front and Back layer open the near and the far turns; Life's births are bubbles
// that push the streets up from below. Detail is the march. Colour is tint(), which leans on the user's palette.

#define PC_MAX_STEPS 190
#define PC_FAR 26.0
#define PC_ARMS 2.0
#define PC_STEPS 12.0
#define PC_CELLS 6.0

float gDepth;    // +1 a gorge falling away, 0 a flat mosaic, -1 a tower standing up
float gSlope;    // how steep the gorge or the tower is
float gLp;       // log of how much bigger one turn of the stair is than the last
float gTwist;    // how far the polygon turns per unit of log radius
float gPhase;    // the endless zoom, in turns
vec3 gShape;     // polygon A's sides, polygon B's sides, the blend
float gStar;
float gMelt;
float gBuild;    // how tall the city stands
float gCarve;    // how deep it is folded, 0..2
float gKeys;     // how far the stairs play
float gKick;
float gKickAge;
float gPlan;     // the section's fold angle

/** A polygon's log radius against the circle's at angle a: 0 mid-side, below 0 toward a corner. n < 1.5 is a circle. */
float polyLog(float a, float n) {
    if (n < 1.5) return 0.0;
    float s = TERRA_TAU / n;
    return log(cos(mod(a + 0.5 * s, s) - 0.5 * s));
}

/**
 * The gorge's own coordinates at xz: x the turn along the stair (continuous along it for ever: once round
 * the centre arrives one turn on, one size up), y the place across the terrace (0 its inner edge, 1 its
 * outer), z the log of the shape's radius, w the plain radius.
 */
vec4 spiral(vec2 p) {
    float r = max(length(p), 1e-4);
    float l = log(r);
    float a = r > 1.1e-4 ? atan(p.y, p.x) : 0.0;
    // The melt: whole waves round the turn, and the same at every size.
    float m1 = sin(3.0 * a + 2.1 * l + 0.31 * uTime);
    float m2 = sin(2.0 * a - 3.3 * l - 0.23 * uTime + 1.5 * m1);
    float drip = sin(11.0 * a + 2.5 * m2 + 1.7 * l);
    a += gTwist * l + gMelt * 0.30 * m2;
    float layer = mix(uBackLayer, uFrontLayer, smoothstep(-1.2, 0.8, l));
    float lg = l + mix(polyLog(a, gShape.x), polyLog(a, gShape.y), gShape.z) + gStar * cos(5.0 * a)
        + gMelt * (0.20 * m1 + 0.035 * drip) - 0.35 * layer;
    float turn = PC_ARMS * a / TERRA_TAU;
    float w = lg / gLp + turn - gPhase;
    float n = floor(w);
    return vec4(turn - n, w - n, lg, r);
}

/** The radius (so, the height) of the stair at turn q. */
float stairR(float q) {
    return exp(gLp * (gPhase - q));
}

float cellRand(float j, float salt) {
    return terraRand(mod(j, 96.0), salt);
}

/** The quarter of the city at turn q, four slow waves out of step: how round, how pointed, how tall, how turned. */
vec4 district(float q) {
    return 0.5 + 0.5 * sin(TERRA_TAU / 32.0 * q * vec4(7.0, 11.0, 13.0, 5.0) + vec4(0.0, 2.0, 4.0, 1.0) + 6.0 * gPlan);
}

/** Where a building plot is: its number, the place in it (both ways in the same unit), its half width. */
vec4 plotCell(vec4 s) {
    // Plots of every width, from a turret's to a palace's.
    float bend = TERRA_TAU * s.x;
    float c = s.x * PC_CELLS + 0.30 * sin(bend * 2.0);
    float j = floor(c);
    float wide = 0.78 * PC_CELLS / (PC_CELLS + 0.60 * TERRA_TAU * cos(bend * 2.0));
    return vec4(j, (2.0 * (c - j) - 1.0) * wide, (s.y - 0.775) / 0.205, wide);
}

/** Which fold of its plot the last read of the field stood on: 0 the plinth, 1 the hall, then turrets on turrets. */
float gTier = 0.0;

/**
 * One plot's roofs over its plan z, about 0..1.5: a planar KIFS (fold, step out, turn, shrink). A hall, a tower on
 * each corner of it, a pinnacle on each corner of those; the highest wins, so every edge stays a clean one. d is
 * the quarter: round norms make drums and domes, square ones terraces, pointed ones spires.
 */
float plot(vec2 z, float wide, vec4 d, float seed, float reach) {
    float inset = min(wide - abs(z.x), 1.0 - abs(z.y));
    if (inset <= 0.0) return 0.0;
    gTier = 0.0;
    float size = min(wide, 1.0);
    z /= size;
    // A long plot is a long hall, its towers at the two ends.
    z.x = sign(z.x) * max(abs(z.x) - (wide / size - 1.0), 0.0);
    float turn = 0.785 * smoothstep(0.55, 0.75, d.w) + 0.25 * gPlan;
    vec2 cs = vec2(cos(turn), sin(turn));
    float h = 0.06;
    float base = 0.0;
    float tall = 0.22 + 0.26 * d.z + 0.16 * seed;
    float width = 0.2 * reach * size;
    float out1 = mix(0.66, 0.40, seed);
    for (int i = 0; i < 4; i++) {
        float on = i == 0 ? 1.0 : clamp(1.5 * gCarve - 0.6 * float(i - 1), 0.0, 1.0) * smoothstep(0.008, 0.020, width);
        if (on <= 0.0) break;
        float r = mix(max(abs(z.x), abs(z.y)), length(z), d.x) / 0.82;
        if (r < 1.0) {
            float dome = 0.45 + 0.55 * sqrt(1.0 - r * r);
            float spire = 0.35 + 1.25 * (1.0 - r);
            float steps = 0.5 + 0.17 * floor(4.0 * (1.0 - r));
            float cap = mix(steps, mix(dome, spire, smoothstep(0.5, 0.75, d.y)), smoothstep(0.25, 0.45, d.y));
            float top = base + on * tall * cap;
            if (top > h) {
                h = top;
                gTier = float(i + 1);
            }
        }
        base += 0.55 * tall * on;
        tall *= mix(0.55, 0.95, uFractal);
        width *= 0.36;
        z = abs(z) - vec2(out1 + 0.1 * float(i), 0.52);
        z = mix(2.8, 1.9, uFractal) * vec2(cs.x * z.x + cs.y * z.y, cs.x * z.y - cs.y * z.x);
    }
    return h * smoothstep(0.0, 0.03, inset) * size;
}

float terraMap(vec2 xz) {
    vec4 s = spiral(xz);
    float qs = s.x * PC_STEPS;
    float js = floor(qs);
    float f = s.y;
    float lane = smoothstep(0.10, 0.11, f) * (1.0 - smoothstep(0.42, 0.43, f));
    // The stair lane climbs in steps; everything beside it on a smooth ramp.
    float rq = stairR(s.x);
    float h = gDepth * gSlope * mix(rq, stairR((js + 0.5) / PC_STEPS), lane);
    // The kick runs outward as a swell under everything that stands on the terraces.
    float front = (s.z + 1.6 - 3.2 * gKickAge) * 1.6;
    float swell = gKick * exp(-front * front);
    if (lane > 0.0) {
        // The steps are the keys of the music: each one a band of the spectrum, low notes to high round the turn.
        float band = abs(fract(js / (2.0 * PC_STEPS)) * 2.0 - 1.0);
        float key = sndSpectrum(0.04 + 0.8 * band);
        h += lane * rq * (gKeys * key * key + 0.30 * swell * (0.4 + 0.6 * cellRand(js, 2.0)));
        if (uSpawn > 0.0) {
            // Spawn: a second row, needles and buds sprouting out of the stair, one here, one there.
            float c = s.x * 5.0 + 0.2 * sin(TERRA_TAU * s.x);
            float j = floor(c);
            float r = length(vec2((c - j - 0.5) * 1.5, (f - 0.26) / 0.15));
            float born = smoothstep(0.0, 0.5, uSpawn * 1.5 - cellRand(j, 12.0));
            float bud = max(1.0 - r / (0.45 + 0.35 * cellRand(j, 13.0)), 0.0);
            h += rq * born * (0.5 + 0.6 * cellRand(j, 14.0)) * mix(sqrt(bud), bud * bud * 1.6, cellRand(j, 15.0));
        }
    }
    // The parapet on the inner edge: a melting row of battlements, beads and fins.
    float fin = 0.5 + 0.5 * sin(TERRA_TAU * qs * 0.5 + 1.5 * sin(TERRA_TAU * s.x));
    h += rq * (0.04 + 0.07 * smoothstep(0.3, 0.6, fin)) * smoothstep(0.015, 0.02, f) * (1.0 - smoothstep(0.075, 0.08, f));
    // The canal beside the stair.
    h -= rq * 0.05 * smoothstep(0.455, 0.465, f) * (1.0 - smoothstep(0.545, 0.555, f));
    if (f > 0.57 && f < 0.98 && gBuild > 0.0) {
        vec4 c = plotCell(s);
        h += rq * gBuild * (1.0 + 0.9 * swell) * plot(c.yz, c.w, district(s.x), cellRand(c.x, 4.0), rq) * (1.0 - smoothstep(2.0, 4.5, s.w));
    }
    if (uLife > 0.0) {
        // Life's births: bubbles that lift the streets from below and sink again.
        for (int b = 0; b < 3; b++) {
            if (!growBorn(b)) continue;
            vec4 at = uBirths[2 * b];
            float size = 2.2 * at.w * (1.0 - uBirths[2 * b + 1].y);
            float d = length(xz - 0.8 * at.xy) / max(size, 1e-3);
            h += size * 0.9 * sqrt(max(1.0 - d * d, 0.0));
        }
    }
    return h;
}

vec3 gLight;
float gTiles;
float gFlip;
float gHue;
float gWorldHue; // the hanging world's own offset
float gPixel;    // a pixel's width at the hit, world units
float gGold;     // how the inlay glows
float gJewel;    // 0 chalk, 1 rainbow glass

/** The world's five colours (coral, gold, teal, indigo, magenta), mixed with the user's palette once a pixel. */
vec3 gTints[5];

void tintSetup() {
    gTints[0] = vec3(0.98, 0.36, 0.28);
    gTints[1] = vec3(1.0, 0.72, 0.24);
    gTints[2] = vec3(0.08, 0.68, 0.66);
    gTints[3] = vec3(0.22, 0.18, 0.62);
    gTints[4] = vec3(0.84, 0.18, 0.48);
    for (int i = 0; i < 5; i++) {
        vec3 c = mix(gTints[i], terraPal(0.2 * float(i)), 0.4);
        // The two hues mixed go dull where they oppose: give the colour back. Chalk takes it away again.
        c = clamp(mix(vec3(dot(c, vec3(0.33))), c, mix(0.6, 1.5, smoothstep(0.0, 0.5, gJewel))), 0.02, 1.0);
        gTints[i] = c + 0.10 * (1.0 - smoothstep(0.0, 0.5, gJewel));
    }
}

/** The colours as a loop. */
vec3 tint(float h) {
    float x = fract(h) * 5.0;
    int i = min(int(x), 4);
    float f = x - float(i);
    return mix(gTints[i], gTints[i == 4 ? 0 : i + 1], f * f * (3.0 - 2.0 * f));
}

/**
 * Inlay at z (one motif to two units): an inversion fold, z -> |z| / |z|^2 - c, whose orbit runs through arcs,
 * hooks and rosettes that never repeat a size. x the line's cover, faded where it is finer than px; y a colour;
 * z the groove it lies in, wider and softer.
 */
vec3 filigree(vec2 z, vec2 c, float px) {
    z = abs(mod(z, 2.0) - 1.0) + 0.05;
    float s = 1.0;
    float line = 0.0;
    float hue = 0.0;
    float groove = 0.0;
    for (int i = 0; i < 5; i++) {
        float k = 1.0 / max(dot(z, z), 0.12);
        z = abs(z) * k - c;
        s *= k;
        float d = min(abs(z.x), abs(length(z) - 0.42)) / s;
        float w = i == 0 ? 0.0 : 0.032 * (0.75 + 0.25 * gCarve) / (1.0 + 0.6 * float(i));
        line = max(line, (1.0 - smoothstep(w * 0.5, w * 0.5 + px, d)) * clamp(w / px, 0.0, 1.0));
        if (i > 0) groove = max(groove, (1.0 - smoothstep(w, 3.0 * w + px, d)) * clamp(2.0 * w / px, 0.0, 1.0));
        hue += exp(-3.0 * dot(z, z));
    }
    return vec3(line, hue * 0.35, groove);
}

/** Day and night over col: white birds one way, dark ones the other. */
vec3 gulls(vec3 col, vec2 p, float t, float beat) {
    for (int i = 0; i < 10; i++) {
        float k = float(i);
        float dir = i < 5 ? 1.0 : -1.0;
        float s = 0.03 + 0.035 * terraRand(k, 60.0);
        float x = dir * (mod(t * (0.10 + 0.05 * terraRand(k, 61.0)) + 3.0 * terraRand(k, 62.0), 3.0) - 1.5);
        vec2 q = p - vec2(x, 1.6 * terraRand(k, 63.0) - 0.8 + 0.1 * sin(t * 0.5 + k));
        q = vec2(abs(q.x), q.y - 0.3 * q.x * dir) / s;
        float lift = 0.75 * sin(t * 4.0 + k * 2.1 + 2.0 * beat);
        float wing = q.y - lift * q.x + 0.6 * q.x * q.x * lift;
        float w = 0.24 * max(1.0 - q.x, 0.0) + 0.05;
        float on = (1.0 - smoothstep(w * 0.8, w, abs(wing))) * (1.0 - smoothstep(0.92, 1.0, q.x));
        col = mix(col, i < 5 ? vec3(1.0, 0.97, 0.9) : vec3(0.05, 0.03, 0.14), on);
    }
    return col;
}

/**
 * The impossible triangle at p (inner side at distance 1 from the middle): three square beams, each in front
 * of the next. rgb its shade, a its cover. Side k's inner strip belongs to beam k - 1 and its outer to beam k;
 * at a corner the later side wins, and that cycle is the paradox.
 */
vec4 tribar(vec2 p, float w, float px) {
    vec3 d = vec3(dot(p, vec2(0.0, -1.0)), dot(p, vec2(0.8660254, 0.5)), dot(p, vec2(-0.8660254, 0.5)));
    float inner = max(max(d.x, d.y), d.z) - 1.0;
    float outer = 1.0 + 2.0 * w - max(max(d.x, d.y), d.z);
    float cut = 2.0 + 3.0 * w + min(min(d.x, d.y), d.z);
    float cover = smoothstep(0.0, px, min(min(inner, outer), cut));
    if (cover <= 0.0) return vec4(0.0);
    int k = d.x > 1.0 ? (d.y > 1.0 ? 1 : (d.z > 1.0 ? 0 : 0)) : (d.y > 1.0 ? (d.z > 1.0 ? 2 : 1) : 2);
    float dk = k == 0 ? d.x : (k == 1 ? d.y : d.z);
    int beam = dk < 1.0 + w ? (k + 2) % 3 : k;
    vec3 col = beam == 0 ? mix(tint(gHue + 0.18), vec3(1.0, 0.95, 0.85), 0.6) : (beam == 1 ? tint(gHue) : tint(gHue + 0.6) * 0.75);
    return vec4(col, cover);
}

/** Paint at a hit: the surface colour, with what glows by itself in `glow`. */
vec3 paint(vec3 p, inout vec3 n, vec3 rd, float tier, out vec3 glow) {
    glow = vec3(0.0);
    vec4 s = spiral(p.xz);
    float f = s.y;
    float rq = stairR(s.x);
    float px = 1.5 * gPixel / max(rq, 1e-4);
    vec4 quarter = district(s.x);
    float hue = gHue + 0.1875 * s.x + gWorldHue;
    vec3 warm = tint(hue);
    vec3 cool = tint(hue + 0.55);
    vec3 cream = vec3(0.92, 0.82, 0.68);
    vec3 ink = vec3(0.07, 0.05, 0.16);
    vec3 col;
    vec2 at2;            // where the inlay is read
    float inlay = 1.0;   // how much of it this surface takes
    float scale = 1.0;
    float glass = 0.0;
    float y01 = 0.0;
    float rho = exp(s.z);
    float lo = exp(-gLp);
    float deep = gDepth * gSlope;
    float v = abs(deep) > 0.05 ? (p.y / (deep * rho) - lo) / (1.0 - lo) : -1.0;
    if (gDepth < 0.0) v = 1.0 - v;
    vec2 q = vec2(s.x * PC_STEPS, f * 4.0);
    bool wall = n.y < 0.6 && min(f, 1.0 - f) < 0.04 && v > 0.0 && v < 1.0;
    float flat01 = smoothstep(0.35, 0.6, n.y);
    if (wall) {
        // The wall between two turns: a low arcade under a tall storey of great windows, whose heads run from
        // round to pointed to keyhole with the quarter, and carved stone between.
        float e = 0.004 * s.w + 1e-4;
        vec2 g = vec2(spiral(p.xz + vec2(e, 0.0)).z, spiral(p.xz + vec2(0.0, e)).z) - s.z;
        n = normalize(vec3(-g.x, 0.0, -g.y) * (gDepth < 0.0 ? -1.0 : 1.0) + vec3(0.0, 1e-5, 0.0));
        float tall = step(0.40, v);
        float bays = PC_STEPS * mix(2.0, 1.0, tall);
        float bay = s.x * bays;
        float id = floor(bay);
        float u = bay - id - 0.5;
        float y = tall > 0.5 ? (v - 0.40) / 0.60 : v / 0.40;
        float spring = mix(0.45, 0.6, cellRand(id + 40.0 * tall, 21.0));
        float half1 = 0.22 + 0.14 * cellRand(id, 22.0);
        vec2 head = vec2(abs(u) + mix(0.0, 0.22, quarter.y), (y - spring) * mix(0.9, 0.75, quarter.y));
        float arch = y < spring ? abs(u) - half1 * mix(1.0, 0.7, quarter.x) : length(head) - half1 - mix(0.0, 0.18, quarter.y);
        // Now and then a great rose window instead, its petals turning.
        float rose = tall * step(0.86, cellRand(id * 11.0 + 5.0, 26.0));
        vec2 o = vec2(u, (y - 0.54) * 1.05);
        arch = mix(arch, length(o) - 0.44, rose);
        float petal = rose > 0.0 ? 0.5 + 0.5 * cos((7.0 + 2.0 * floor(3.0 * cellRand(id, 25.0))) * atan(o.y, o.x + 1e-5) + 0.4 * uTime + 14.0 * length(o)) : 1.0;
        float open = 1.0 - smoothstep(-0.02, 0.02 + 0.15 * px * bays, max(arch, 0.12 - y));
        float rim = 1.0 - smoothstep(0.03, 0.05 + 0.15 * px * bays, abs(arch - 0.05));
        col = mix(tint(hue + 0.32 * v), cream, 0.22 + 0.45 * rim) * (0.75 + 0.35 * v);
        float lit = sndChroma(mod(id * 5.0 + 3.0 * tall, 12.0));
        // Tall windows are stained glass, cut by the same fold as the inlay.
        vec3 room = mix(mix(ink, cool, 0.35 + 0.4 * y) * 0.6, vec3(1.0, mix(0.72, 0.85, tall), mix(0.32, 0.75, tall)) * (1.25 - 0.6 * y), smoothstep(0.35, 0.95, lit) * step(0.3, cellRand(id, 8.0)));
        glow = open * room;
        col *= 1.0 - open;
        glass = open * tall;
        y01 = y + 0.5 * petal;
        glow *= mix(1.0, 0.25 + 1.1 * smoothstep(0.2, 0.45, petal), rose);
        inlay = 1.0 - open;
        at2 = vec2(s.x * PC_STEPS, 3.0 * v);
        scale = PC_STEPS;
    } else if (f > 0.57 && f < 0.98 && gBuild > 0.02) {
        vec4 c = plotCell(s);
        float r = cellRand(c.x, 5.0);
        float y = (p.y / rq - deep) / max(gBuild, 0.05);
        // Every fold has colours of its own.
        vec3 roof = tint(hue + 0.30 + 0.21 * tier + 0.3 * r);
        vec3 side = mix(tint(hue + 0.05 + 0.21 * tier + 0.2 * r + 0.55 * y), cream, 0.38);
        // A few lamps in the sides, never a grid: slits of uneven height, each lit by its own note.
        vec2 bay = vec2(c.y * 6.0 + 3.0 * r, y * (5.0 + 3.0 * r));
        vec2 at = fract(bay) - 0.5;
        float pick = cellRand(floor(bay.x) * 7.0 + floor(bay.y) * 13.0 + 5.0 * c.x, 24.0);
        float slit = max(abs(at.x) * 3.0, abs(at.y) * (1.2 + 2.0 * pick)) - 0.42;
        float lamp = (1.0 - flat01) * (1.0 - smoothstep(-0.04, 0.04 + 12.0 * px, slit)) * step(0.66, pick);
        col = mix(side, roof, flat01) * (1.0 - 0.8 * lamp);
        glow = lamp * vec3(1.0, 0.68, 0.28) * smoothstep(0.3, 0.9, sndChroma(floor(pick * 36.0)));
        at2 = mix(vec2(c.y * 1.5, y * 3.0), c.yz * 1.2, flat01);
        inlay = mix(0.5, 1.0, flat01);
        scale = 5.0;
    } else if (f > 0.455 && f < 0.555) {
        // The canal, running uphill for ever.
        float run = sin(s.x * PC_STEPS * TERRA_TAU * 2.0 + TERRA_TAU * uSoundTimeSped.x * 0.5 + 6.0 * sin(f * 60.0));
        glow = mix(vec3(0.05, 0.45, 0.65), vec3(0.6, 1.0, 1.0), smoothstep(0.3, 1.0, run)) * (0.45 + 0.4 * SND_HAT_ENV);
        return vec3(0.0);
    } else {
        // The paving: a checker whose edges bend until every tile is a bird, light flying one way and dark the other.
        // Every edge bends by the same curve as the one across the tile, so the birds always lock together: a beak
        // pushed out of one side is the notch in the next one's tail; a wing swept up is the bay above it.
        vec2 g = q;
        float beak = 1.0 - abs(2.0 * fract(q.y) - 1.0);
        g.x -= gTiles * (0.62 * beak * beak - 0.12);
        float x = fract(g.x);
        float wing = x < 0.42 ? smoothstep(0.0, 0.42, x) : pow((1.0 - x) / 0.58, 1.6);
        g.y -= gTiles * (0.62 * wing - 0.25);
        // The snare turns every tile over like a card, dark side for light, in a ripple.
        vec2 id = floor(g);
        vec2 at = g - id - 0.5;
        float turnOver = clamp(gFlip * 1.8 - 0.8 * cellRand(id.x * 5.0 + id.y, 9.0), 0.0, 1.0);
        float face = cos(3.14159 * turnOver);
        // Edges a pixel soft: far tiles melt to their mean instead of crawling.
        float soft = max(5.0 * px, 0.004) * (1.0 + gTiles);
        vec2 k = clamp((0.5 - abs(at)) / soft, 0.0, 1.0);
        float side = (mod(id.x + id.y, 2.0) - 0.5) * (face > 0.0 ? 1.0 : -1.0);
        float e = 0.5 + side * k.x * k.y;
        vec3 dark = mix(ink, tint(hue + 0.5 + 0.09 * f), 0.78);
        vec3 light = mix(cream, tint(hue + 0.22), 0.22 + 0.28 * mod(id.y, 2.0));
        col = mix(dark, light, e);
        // An eye for each, once it has flown out of its square.
        float iris = length((at - vec2(0.27, 0.02)) * vec2(1.0, 0.7));
        col = mix(col, side > 0.0 ? ink : cream, gTiles * (1.0 - smoothstep(0.045, 0.045 + soft, iris)) * step(soft, 0.12));
        col = mix(warm * 0.6, col, 1.0 - smoothstep(0.0, 0.02 + soft, abs(at.x) - 0.5 * abs(face)));
        // Risers and parapets are plain bright bands.
        col = mix(mix(warm, cool, 0.5 + 0.5 * sin(q.x * 3.14159)) * 0.9, col, flat01);
        at2 = q * vec2(0.5, 0.5);
        // The inlay is feathers on the dark birds and marble veins on the light ones.
        inlay = flat01 * mix(0.75, mix(0.25, 1.0, clamp(gCarve - 1.0, 0.0, 1.0)), e);
        scale = 4.0;
    }
    // Gold in every carved face, drawn by the fold; it runs with the melt and lights with the middle of the music.
    vec2 cut = vec2(0.62 + 0.22 * quarter.x + 0.10 * sin(0.17 * uTime), 0.42 + 0.30 * quarter.w + 0.10 * gMelt * sin(0.23 * uTime));
    vec3 fil = filigree(at2, cut, max(px * scale, 0.004));
    // Leaded: the fold is the dark line between panes, and every pane its own colour.
    glow *= mix(vec3(1.0), (1.0 - 0.85 * fil.x) * 1.7 * tint(hue + 0.25 + 0.8 * y01 + 0.25 * fil.y), 0.7 * glass);
    float gold = fil.x * inlay * clamp(gCarve, 0.0, 1.5);
    vec3 metal = mix(tint(hue + 0.18 + fil.y), vec3(1.0, 0.80, 0.42), 0.65);
    // The cut itself: a dark groove, and past the middle of TEXTURE the ground between glazed in the fold's colours.
    float deepCut = clamp(gCarve - 0.6, 0.0, 1.4);
    col = mix(col, tint(hue + 0.15 + 0.9 * fil.y) * (0.50 + 0.55 * fil.y), 0.78 * inlay * smoothstep(0.35, 1.2, deepCut) * (1.0 - glass));
    col *= 1.0 - inlay * min(0.5 * deepCut, 0.62) * fil.z;
    col = mix(col, metal * (1.0 - 0.25 * min(deepCut, 1.0)), min(gold, 0.85));
    glow += metal * gold * gGold * (0.3 + fil.y) / (1.0 + deepCut);
    // Glass: the angle walks the hue, more the nearer TONE stands to jewel.
    float fres = 1.0 - abs(dot(n, rd));
    col = mix(col, tint(hue + 1.3 * fres + 0.5 * fil.y), max(2.0 * gJewel - 1.0, 0.0) * 0.8 * fres);
    glow += tint(hue + 0.4 + 2.0 * fres) * gJewel * gJewel * 0.35 * pow(fres, 3.0);
    return col;
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t0 = terraTime();
    float k0 = terraKnobN(0);
    float k1 = terraKnobN(1);
    float k2 = terraKnobN(2);
    float k3 = terraKnobN(3);
    float k4 = terraKnobN(4);
    float k5 = terraKnobN(5);
    float energy = min(terraEnergy(), 1.6) * k0 * (2.1 - 0.2 * k0);
    float bass = clamp(0.6 * sndLevel(SND_BASS_ATT) + 0.4 * SND_BASS_PRESENCE, 0.0, 1.2);
    float kick = clamp(SND_KICK_ENV, 0.0, 1.0);

    float wave = cos(TERRA_TAU * uTime * 142.0 / 7100.0);
    float depth = smoothstep(-0.6, 0.6, wave + 0.7) * 2.0 - 1.0;
    float state = floor(SND_SECTION_STATE + 0.5);
    float inBars = SND_SECTION_BARS + SND_BAR_PHASE;
    // The drop erupts out of what the build leaves, over its first bar and a half; a breakdown lets it close.
    float erupt = state == 3.0 ? smoothstep(0.0, 0.7, inBars) : (state == 4.0 ? 1.0 - smoothstep(0.5, 2.0, inBars) : 0.0);
    float hour = state == 3.0 ? smoothstep(0.3, 1.6, inBars) : (state == 4.0 ? 1.0 - smoothstep(0.0, 1.5, inBars) : 0.0);
    // The build is climbed bar by bar, each one a step that lands before the next: stages counts them, rise is how
    // much of the whole it comes to and never quite tops out. The drop unwinds the same two, so it starts unbroken.
    float landed = smoothstep(0.0, 0.7, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float stages = state == 2.0 ? SND_SECTION_BARS + landed : (state == 3.0 ? 5.0 * (1.0 - erupt) : 0.0);
    float rise = 1.0 - exp(-stages / 3.0);
    depth = mix(mix(depth, 0.40, rise), -1.0, erupt);
    // BUILD holds the world to one side of itself.
    depth = mix(depth, k4 < 0.5 ? 1.0 : -1.0, smoothstep(0.0, 0.9, abs(2.0 * k4 - 1.0)));
    hour *= smoothstep(0.0, 0.8, -depth);
    gDepth = depth;
    float up = smoothstep(0.0, 0.8, -depth);
    gSlope = mix(1.25 + 0.55 * max(1.0 - 2.0 * k4, 0.0), 1.7 + 0.5 * max(2.0 * k4 - 1.0, 0.0), up) + 0.15 * bass;
    gLp = (0.60 + 0.08 * sin(t0 * 0.11)) * exp2(1.15 * (2.0 * k5 - 1.0));
    gMelt = min(k2 * k2 * (1.0 + 0.4 * k2) + 0.20 * rise + 0.40 * gTerraIn.detail + 0.35 * gTerraWarp / (1.0 + 0.5 * gTerraWarp), 1.4) * mix(1.0, 0.65, up);
    gTwist = mix(0.35, 0.55, up) * sin(TERRA_TAU * uTime * 355.0 / 7100.0) + (0.7 * rise + 0.35 * sin(1.2566 * stages)) * (1.0 - up) + 0.5 * uTwist;
    gPhase = mod(uCamTravel * (512.0 / 8192.0) + uSoundTimeSped.x * (704.0 / 7100.0), 96.0);
    float st = 0.5 * (SND_BAR_COUNT + landed);
    float i0 = floor(st);
    float leg = mod(i0, 6.0);
    // The plan, a new one every other bar: square, circle, hexagon, triangle, square, octagon.
    vec2 legs = leg < 1.0 ? vec2(4.0, 1.0) : leg < 2.0 ? vec2(1.0, 6.0) : leg < 3.0 ? vec2(6.0, 3.0) : leg < 4.0 ? vec2(3.0, 4.0) : leg < 5.0 ? vec2(4.0, 8.0) : vec2(8.0, 4.0);
    gShape = vec3(legs, smoothstep(0.0, 0.5, st - i0));
    gStar = 0.05 * gTerraWarp + 0.10 * rise;
    gCarve = 2.0 * k1 + 0.7 * clamp(uFractal, 0.0, 1.0) + 0.3 * gTerraIn.detail + 0.5 * rise;
    gPlan = 0.45 * sin(TERRA_TAU * uTime * 71.0 / 7100.0) + 1.3 * gSong.sectionSeed;
    gBuild = mix(0.10 + 0.55 * rise, depth < 0.0 ? 0.75 : 0.95, smoothstep(0.15, 0.7, abs(depth)));
    gKeys = 0.35 * energy;
    gKick = smoothstep(0.0, 0.25, kick) * energy;
    gKickAge = 1.0 - kick;
    gTiles = clamp(1.0 - 1.2 * abs(depth) + 0.6 * rise + 1.2 * gTerraIn.detail + 0.6 * max(2.0 * k2 - 1.0, 0.0), 0.0, 1.0);
    gFlip = clamp(SND_SNARE_TOGGLE, 0.0, 1.0);
    gHue = SND_SECTION_GLIDE * 0.2 + t0 * 0.004 + 0.7 * (k3 - 0.5) + (state == 2.0 ? 0.2 * stages : 0.0);
    gGold = 0.15 + 0.85 * clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * (0.4 + 1.2 * k0) + 0.4 * gSong.build;
    gJewel = k3;
    tintSetup();

    // The eye circles the gorge, leaning from straight down to well over the rim and back; a build winds it in and
    // down, a turn of the screw a bar; and it swings out to the side as the tower stands up.
    vec3 rigRo;
    vec3 rigRd;
    camFly(uv, rigRo, rigRd);
    float lean = 1.0 - cos(TERRA_TAU * uTime * 445.0 / 7100.0);
    // A wall stands as high as it is far out, so how far the eye may lean depends on how steep they are.
    float brink = atan(1.0 / (max(depth, 0.0) * gSlope + 0.85));
    float tilt = mix(mix(brink * (0.35 + 0.32 * lean), 0.95, up), 1.38, hour) + 0.06 * sin(t0 * 0.19);
    float yaw = TERRA_TAU * uTime * 136.0 / 7100.0 + 2.4 * rise;
    float dist = mix(mix(2.35 + 0.45 * lean - 0.45 * rise, 3.6, up), 3.3 - 0.35 * lean, hour) * (1.0 - 0.3 * uCamDolly);
    vec3 away = vec3(sin(tilt) * cos(yaw), cos(tilt), sin(tilt) * sin(yaw));
    vec3 ro = away * dist;
    vec3 target = vec3(0.0, mix(mix(0.0, -0.55, up), 0.22, hour), 0.0);
    // In the drop a second world comes down out of the sky, the first one's reflection with its own gravity.
    float roof = 0.27 + 5.0 * (1.0 - hour) * (1.0 - hour);
    bool hangs = hour > 0.0;
    vec3 fw = normalize(target - ro);
    vec3 rt = normalize(cross(fw, vec3(-cos(yaw), 0.001, -sin(yaw)) * (1.0 - up) + vec3(0.0, up + 0.001, 0.0)));
    mat3 m = mat3(rt, cross(rt, fw), fw);
    vec3 rd = normalize(m * rigRd);
    ro += m * vec3(rigRo.xy * 0.1, 0.0);

    gLight = normalize(vec3(0.55, 0.75, 0.35));
    vec3 zenith = mix(vec3(0.07, 0.05, 0.30), tint(gHue + 0.62) * 0.4, 0.4);
    vec3 horizon = mix(vec3(1.0, 0.66, 0.44), tint(gHue + 0.1), 0.35);
    vec3 sunCol = vec3(1.0, 0.93, 0.80);

    vec3 col = vec3(0.0);
    vec3 tintBy = vec3(1.0);
    vec3 orb = vec3(0.0, mix(mix(0.42, 0.22, up), 0.27, hour), 0.0);
    float orbR = 0.17 + 0.035 * bass;
    vec3 eye = ro;
    vec3 look = rd;
    float reach = mix(0.42, 0.30, up);
    float leap = mix(0.5, 0.085, up) * max(96.0 / max(uSteps, 1.0), 1.0);

    // THE ONE LOOP. what: 0 walk, 1 halve the last step until the edge is sharp, 2 the normal's four reads, 3 the
    // shadow's five. A ray that meets the ball turns there and walks on with a shorter budget.
    float orbT = terraSphere(ro, rd, orb, orbR);
    float hitT = -1.0;
    float t = 0.05;
    float above = 0.0;
    float budget = min(uSteps, 128.0);
    float spent = 0.0;
    int what = 0;
    int count = 0;
    vec3 p = ro;
    vec3 n = vec3(0.0, 1.0, 0.0);
    float e = 0.0;
    float r = 1.0;
    float sh = 1.0;
    float tier = 0.0;
    for (int i = 0; i < PC_MAX_STEPS; i++) {
        vec3 x;
        vec2 to = vec2(0.0);
        float d = 0.0;
        if (what == 0 && orbT > 0.0 && t > orbT) {
            // The mirrored ball: the whole world again, bent round its skin, with oil colours sliding over it.
            ro += rd * orbT;
            vec3 bn = normalize(ro - orb);
            float rim = pow(1.0 - max(dot(bn, -rd), 0.0), 3.0);
            rd = reflect(rd, bn);
            col = rim * 0.5 * horizon + 0.22 * tint(gHue + 1.4 * bn.y + 0.6 * bn.x + 0.05 * t0);
            tintBy = vec3(0.9, 0.95, 1.0) * (1.0 - 0.6 * rim);
            ro += bn * 0.004;
            orbT = -1.0;
            t = 0.05;
            above = 0.0;
            spent = 0.0;
            budget = min(budget, 40.0);
        }
        if (what < 2) {
            x = ro + rd * t;
            if (hangs && x.y > roof) x.y = 2.0 * roof - x.y;
        } else if (what == 2) {
            float way = count < 2 ? 1.0 : -1.0;
            to = (count & 1) == 0 ? vec2(way, 0.0) : vec2(0.0, way);
            x = p + e * vec3(to.x, 0.0, to.y);
        } else {
            d = 0.09 * r * float(count + 1);
            x = p + n * 0.025 * r + gLight * d;
        }
        float dy = x.y - terraMap(x.xz);
        if (what == 0) {
            spent += 1.0;
            if (dy < 0.0) {
                hitT = t;
                what = 1;
                t = 0.5 * (above + hitT);
            } else {
                above = t;
                // Seen from the side the walls stand across the ray, where a height says little of how near they
                // are: no step longer than a share of the radius, which every feature here scales with.
                t += max(min(dy * reach, 0.02 + leap * length(x.xz)), 0.004 * t);
                if (t > PC_FAR) break;
                if (spent >= budget) {
                    // Out of budget creeping along a slope: that is ground, not sky.
                    if (dy > 0.12 * t) break;
                    hitT = t;
                    what = 1;
                    count = 6;
                }
            }
        } else if (what == 1) {
            if (dy < 0.0) hitT = t; else above = t;
            t = 0.5 * (above + hitT);
            count++;
        } else if (what == 2) {
            if (count == 0) tier = gTier;
            n.xz -= to * (x.y - dy);
            count++;
            if (count == 4) {
                n = normalize(n);
                what = 3;
                count = 0;
            }
        } else {
            sh = min(sh, 1.0 + 6.0 * dy / d);
            count++;
            if (count == 5) break;
        }
        if (what == 1 && count >= 6) {
            p = ro + rd * hitT;
            if (hangs && p.y > roof) {
                p.y = 2.0 * roof - p.y;
                gWorldHue = 0.45;
            }
            e = 0.0025 * hitT + 0.0005;
            n = vec3(0.0, 2.0 * e, 0.0);
            r = length(p.xz);
            what = 2;
            count = 0;
        }
    }

    vec3 c;
    if (hitT > 0.0) {
        gPixel = hitT * 2.0 / (uResolution.y * uCamFocal) * (budget < 41.0 ? 6.0 : 1.0);
        vec3 glow;
        vec3 alb = paint(p, n, rd, tier, glow);
        float dif = max(dot(n, gLight), 0.0) * clamp(sh, 0.0, 1.0);
        c = alb * (sunCol * dif * 1.25 + mix(vec3(0.95, 0.62, 0.60), vec3(0.50, 0.52, 1.0), 0.6 + 0.4 * n.y) * 0.72) + glow;
        c += sunCol * gJewel * 0.7 * pow(max(dot(reflect(rd, n), gLight), 0.0), 24.0) * clamp(sh, 0.0, 1.0);
        c = mix(c, horizon, max(1.0 - exp(-hitT * 0.05), smoothstep(2.2, 6.0, r)) * up);
        // The far end of the gorge is light.
        c = mix(c, vec3(1.0, 0.85, 0.6), (1.0 - smoothstep(0.05, 0.30, r)) * (1.0 - up));
    } else {
        float high = smoothstep(-0.55, 0.12, mix(rd.y, 0.9 * abs(rd.y) - 0.5, hour));
        c = mix(mix(horizon, tint(gHue + 0.85), smoothstep(0.0, 0.45, high)), zenith, smoothstep(0.35, 1.0, high));
        // The heavens are folded too: rings of tracery breathing out from behind the ball, thinnest near it.
        vec3 l = rd * m;
        vec2 sky = l.xy / max(l.z, 0.05) - vec2(0.0, 0.10 * up);
        float sr = length(sky) + 1e-4;
        vec3 fold = filigree(vec2(1.9099 * atan(sky.y, sky.x + 1e-5), 2.6 * log(sr) - 0.10 * t0), vec2(0.70 + 0.12 * sin(0.13 * t0), 0.50 + 0.12 * sin(0.19 * t0)), 0.006 / sr);
        float veil = min(gCarve, 1.5) * smoothstep(0.05, 0.5, sr);
        c = mix(c, tint(gHue + 0.55 + 0.5 * fold.y + 0.12 * log(sr)), 0.35 * veil * smoothstep(0.1, 0.9, fold.y));
        c += tint(gHue + 0.2 + fold.y) * fold.x * veil * (0.12 + 0.5 * gGold);
        c += terraStars(rd, 0.02) * smoothstep(-0.35, 0.05, rd.y);
        // A ringed world low in the sky, turned with the view so it always stands beside the tower.
        vec3 dir = normalize(m * vec3(-0.45 * min(uSceneView.x, 1.0), 0.70, uCamFocal));
        vec2 g = (rd * m).xy - (dir * m).xy;
        float disc = length(g) / 0.085;
        float body = 1.0 - smoothstep(0.96, 1.0, disc);
        vec3 ball = vec3(g / 0.085, sqrt(max(1.0 - disc * disc, 0.0)));
        float bands = 0.5 + 0.5 * sin(95.0 * (g.y - 0.35 * g.x) + 1.5 * sin(40.0 * g.x + 0.3 * t0));
        c = mix(c, mix(tint(gHue + 0.32), vec3(1.0, 0.90, 0.74), bands) * (0.08 + smoothstep(-0.1, 0.7, dot(ball, vec3(0.72, 0.52, 0.45)))), body);
        g = vec2(g.x + 0.35 * g.y, (g.y - 0.35 * g.x) * 4.0);
        float ring = length(g);
        if (body < 0.5 || g.y < 0.0) c = mix(c, vec3(1.0, 0.9, 0.75), 0.8 * smoothstep(0.115, 0.12, ring) * (1.0 - smoothstep(0.165, 0.17, ring)) * (0.6 + 0.4 * sin(ring * 380.0)));
    }
    col += tintBy * c;
    // The impossible triangle hangs round the ball, always face on, slowly turning.
    vec3 o = (orb - eye) * m;
    if (o.z > 0.1) {
        vec3 l = look * m;
        vec2 q = (l.xy / max(l.z, 0.05) - o.xy / o.z) * o.z / (orbR * mix(1.15, 1.5, up) * mix(0.62, 1.0, clamp(uSceneView.x, 0.0, 1.0)));
        float a = 0.25 * t0 + stages * TERRA_TAU / 3.0;
        q = mat2(cos(a), sin(a), -sin(a), cos(a)) * q;
        // Each bar of a build unfolds another round the last, turning the other way, and gives them all a third of a turn.
        float grow = 1.0;
        vec4 bar = tribar(q, 0.34, 0.02 * o.z);
        for (int i = 0; i < 3; i++) {
            float open = clamp(stages - float(i), 0.0, 1.0);
            if (bar.a > 0.0 || open <= 0.0) break;
            grow *= 1.0 + 1.25 * open;
            float turn = (3.14159 * open + 2.0 * TERRA_TAU / 3.0 * stages) * (i == 1 ? 1.0 : -1.0);
            q = mat2(cos(turn), sin(turn), -sin(turn), cos(turn)) * q / (1.0 + 1.25 * open);
            bar = tribar(q, 0.34 / (1.0 + 0.6 * float(i + 1)), 0.02 * o.z / grow);
        }
        if (bar.a > 0.0) {
            // Its beams are inlaid too, and melt a little of the sky's colour along them.
            vec3 fil = filigree(q * 1.4, vec2(0.80 + 0.08 * sin(0.2 * t0), 0.62), 0.03);
            bar.rgb = mix(bar.rgb, vec3(1.0, 0.86, 0.55), 0.55 * fil.x * min(gCarve, 1.0));
            bar.rgb = mix(bar.rgb, tint(gHue + 0.5 * length(q) + 0.1 * t0), 0.7 * gJewel * gJewel);
            col = mix(col, bar.rgb, bar.a);
        }
    }
    col = gulls(col, uv, t0, SND_HAT_ENV);
    fragColor = vec4(grade(col * 0.9), 1.0);
}
