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

// Paradox Canyon: Escher's endless stair, cut as a gorge. A double staircase winds round a middle it never
// reaches: every time round it arrives one size smaller, so the way down is infinite and the flight never lands.
// Arcades with lit windows line the walls between the turns, a canal runs uphill beside the steps, and houses,
// domes and stepped pyramids stand along the edge. In the middle hang a mirrored ball, holding the whole world
// again, and an impossible triangle.
//
// THE WORLD TURNS INSIDE OUT. One number, gDepth, is the sign of the relief: at +1 the spiral is a gorge falling
// away, at 0 it lies flat and its paving has become a sheet of interlocking birds, at -1 the same stair stands up
// as a tower while the eye swings out beside it. (Concave and Convex, Day and Night, Tower of Babel.) In the drop
// a second tower comes down out of the sky point first, gravity reversed, and the two meet at the ball. All the
// while the plan melts from square to circle to triangle to octagon, and the arms wind up and unwind.
//
// HOW. A height over the plane in log-polar coordinates (spiral()): log radius plus angle gives the turn of the
// stair, whole turns are the terraces, and the height of a terrace is its own radius, so the picture is the same
// at every size and the zoom (gPhase) runs for ever without a seam. Everything is a function of the uniforms and
// position. The hanging world is a fold of the ray's height (no second field), the ball one more, shorter march.
// gPhase wraps at 96 turns and its two clocks wrap at whole multiples of 32: hues and hashes repeat on 32.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         the fall down the gorge runs on the bass clock; the walls steepen and the ball swells
//   spectrum     the stairs are keys: each step stands as high as its band, low notes to high round the turn
//   kick         every other step pistons up, the houses jump, the zoom lurches
//   snare        the paving turns over tile by tile, light side for dark
//   hats         the canal flashes, the birds beat their wings
//   chroma       the windows: each belongs to a note and lights while it sounds
//   build        the gorge flattens and winds up tight, the squares become birds; near the top the tower rises
//   drop         the tower stands, the eye drops to the horizon and the second world descends (hour)
//   section      the hues move round
//
// ---- macros -----------------------------------------------------------------
//
// Speed runs the clocks. Complexity (uMorph) turns the paving to birds in any state. Chaos (uWarp, uTurbulence,
// uTwist) pulls the plan into a star and winds the arms. Energy scales the keys, the pistons and the lurch.
// TEXTURE is the steepness, SPACE the eye's distance, BUILD the relief. Colour is tint(), which leans
// on the user's palette. Grow, layers and Life come through terraField.

#define PC_MAX_STEPS 128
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
float gBuild;    // how tall the houses stand
float gKeys;     // how far the stairs play
float gKick;
float gFine;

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
    float a = (r > 1.1e-4 ? atan(p.y, p.x) : 0.0) + gTwist * l;
    float lg = l + mix(polyLog(a, gShape.x), polyLog(a, gShape.y), gShape.z) + gStar * cos(5.0 * a);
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

/** Where a house cell is: its number, then the place in it, -1..1 each way. */
vec3 houseCell(vec4 s) {
    float c = s.x * PC_CELLS;
    float j = floor(c);
    return vec3(j, 2.0 * (c - j) - 1.0, (s.y - 0.77) / 0.2);
}

float terraMap(vec2 xz) {
    vec4 s = spiral(xz);
    float qs = s.x * PC_STEPS;
    float js = floor(qs);
    float f = s.y;
    float lane = smoothstep(0.10, 0.11, f) * (1.0 - smoothstep(0.42, 0.43, f));
    // The stair lane climbs in steps; everything beside it on a smooth ramp.
    float rs = stairR((js + 0.5) / PC_STEPS);
    float rq = stairR(s.x);
    float h = gDepth * gSlope * mix(rq, rs, lane);
    float size = rq;
    if (lane > 0.0) {
        // The steps are the keys of the music: each one a band of the spectrum, low notes to high round the turn.
        float band = abs(fract(js / (2.0 * PC_STEPS)) * 2.0 - 1.0);
        float key = sndSpectrum(0.04 + 0.8 * band);
        h += lane * size * (gKeys * key * key + gKick * (mod(js, 2.0) < 0.5 ? 1.0 : 0.0));
    }
    // The parapet on the inner edge, crenellated.
    float merlon = step(0.5, fract(qs * 0.5));
    h += size * (0.05 + 0.05 * merlon) * smoothstep(0.015, 0.02, f) * (1.0 - smoothstep(0.075, 0.08, f)) * gFine;
    // The canal beside the stair.
    h -= size * 0.05 * smoothstep(0.455, 0.465, f) * (1.0 - smoothstep(0.555, 0.565, f)) * gFine;
    // Houses, domes, cones and towers along the outer side.
    vec3 c = houseCell(s);
    float kind = cellRand(c.x, 3.0);
    float tall = 0.22 + 0.42 * cellRand(c.x, 4.0);
    float m = max(abs(c.y) * 1.28, abs(c.z));
    if (m < 1.0) {
        float d = length(c.yz * vec2(1.28, 1.0));
        float top;
        if (kind < 0.35) {
            // A block with a dome on it.
            top = tall + (d < 0.8 ? 0.3 * sqrt(1.0 - d * d / 0.64) : 0.0);
        } else if (kind < 0.6) {
            // A stepped pyramid.
            top = tall * (floor((1.0 - m) * 4.0) + 1.0) * 0.33;
        } else if (kind < 0.8) {
            // A round tower with a cone roof.
            top = d < 0.62 ? tall * 1.35 + 0.55 * (0.62 - d) : 0.0;
        } else {
            // A plain house with a pitched roof.
            top = tall * 0.8 + 0.3 * (1.0 - abs(c.z));
        }
        h += size * gBuild * top * (1.0 - smoothstep(2.0, 4.5, s.w));
    }
    return h;
}

//#include lib_terra_field

vec3 gLight;

float gTiles;
float gFlip;
float gHue;
float gWorldHue; // the hanging world's own offset
float gPixel;    // a pixel's width at the hit, world units

/** The world's own colours in a loop (coral, gold, teal, indigo, magenta), leaning on the user's palette. */
vec3 tint(float h) {
    vec3[5] c = vec3[5](vec3(0.98, 0.36, 0.28), vec3(1.0, 0.72, 0.24), vec3(0.08, 0.68, 0.66), vec3(0.22, 0.18, 0.62), vec3(0.84, 0.18, 0.48));
    float x = fract(h) * 5.0;
    int i = int(x);
    return mix(mix(c[i], c[(i + 1) % 5], smoothstep(0.0, 1.0, x - float(i))), terraPal(h), 0.4);
}

/** The way the wall between two turns faces: across the terraces, toward the open side. */
vec3 wallNormal(vec2 xz) {
    float e = 0.004 * length(xz) + 1e-4;
    float a = spiral(xz).z;
    vec2 g = (vec2(spiral(xz + vec2(e, 0.0)).z, spiral(xz + vec2(0.0, e)).z) - a) / e;
    return normalize(vec3(-g.x, 0.0, -g.y) * (gDepth < 0.0 ? -1.0 : 1.0) + vec3(0.0, 1e-4, 0.0));
}

/** A bird on the wing: one mirrored stroke, 0..1, for a flock in two counter-flying layers. */
float gulls(vec2 p, float t, float dir, float beat) {
    float acc = 0.0;
    for (int i = 0; i < 6; i++) {
        float k = float(i) + (dir > 0.0 ? 0.0 : 20.0);
        float s = 0.035 + 0.03 * terraRand(k, 60.0);
        float x = dir * (mod(t * (0.10 + 0.05 * terraRand(k, 61.0)) + 3.0 * terraRand(k, 62.0), 3.0) - 1.5);
        vec2 q = p - vec2(x, 1.6 * terraRand(k, 63.0) - 0.8 + 0.1 * sin(t * 0.5 + k));
        q = vec2(abs(q.x), q.y - 0.3 * q.x * dir) / s;
        float lift = 0.75 * sin(t * 4.0 + k * 2.1 + 2.0 * beat);
        float wing = q.y - lift * q.x + 0.6 * q.x * q.x * lift;
        float w = 0.24 * max(1.0 - q.x, 0.0) + 0.05;
        acc = max(acc, (1.0 - smoothstep(w * 0.8, w, abs(wing))) * (1.0 - smoothstep(0.92, 1.0, q.x)));
    }
    return acc;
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
vec3 paint(vec3 p, inout vec3 n, out vec3 glow) {
    glow = vec3(0.0);
    vec4 s = spiral(p.xz);
    float f = s.y;
    float hue = gHue + 0.1875 * s.x + gWorldHue;
    vec3 warm = tint(hue);
    vec3 cool = tint(hue + 0.55);
    vec3 cream = vec3(0.92, 0.82, 0.68);
    vec3 ink = vec3(0.07, 0.05, 0.16);
    vec3 col;
    float edge = min(f, 1.0 - f);
    float rho = exp(s.z);
    float lo = exp(-gLp);
    float deep = gDepth * gSlope;
    float v = abs(deep) > 0.05 ? (p.y / (deep * rho) - lo) / (1.0 - lo) : -1.0;
    if (gDepth < 0.0) v = 1.0 - v;
    if (n.y < 0.6 && edge < 0.04 && v > 0.0 && v < 1.0) {
        // The wall between two turns: two storeys of arcade.
        n = wallNormal(p.xz);
        float bays = PC_STEPS;
        float u = fract(s.x * bays) - 0.5;
        float storeys = 2.0;
        float y = fract(v * storeys);
        float floorId = floor(v * storeys);
        float arch = y < 0.55 ? abs(u) - 0.33 : length(vec2(u, (y - 0.55) * 0.9)) - 0.33;
        float open = 1.0 - smoothstep(-0.02, 0.02, max(arch, 0.12 - y));
        col = mix(warm, cream, 0.25 + 0.2 * step(0.9, y));
        col *= 0.75 + 0.35 * v;
        float id = floor(s.x * bays) + 7.0 * floorId;
        float lit = sndChroma(mod(id * 5.0, 12.0));
        vec3 room = mix(ink, cool, 0.35 + 0.4 * y);
        glow = open * mix(room * 0.35, vec3(1.0, 0.72, 0.32) * (0.5 + 0.8 * (1.0 - y)), smoothstep(0.35, 0.95, lit) * step(0.35, cellRand(id, 8.0)));
        col *= 1.0 - open;
        return col;
    }
    vec3 c = houseCell(s);
    if (gBuild > 0.02 && max(abs(c.y) * 1.28, abs(c.z)) < 1.03 && (n.y < 0.97 || gBuild > 0.12)) {
        float r = cellRand(c.x, 5.0);
        vec3 wall = mix(tint(hue + 0.1 + 0.15 * r), cream, 0.55);
        vec3 roof = tint(hue + (r < 0.5 ? 0.4 : 0.6));
        return n.y > 0.35 ? roof : wall;
    }
    if (f > 0.46 && f < 0.56) {
        // The canal, running uphill for ever.
        float run = sin(s.x * PC_STEPS * TERRA_TAU * 2.0 + TERRA_TAU * uSoundTimeSped.x * 0.5 + 6.0 * sin(f * 60.0));
        glow = mix(vec3(0.05, 0.45, 0.65), vec3(0.6, 1.0, 1.0), smoothstep(0.3, 1.0, run)) * (0.45 + 0.4 * SND_HAT_ENV);
        return vec3(0.0);
    }
    if (n.y < 0.45) {
        // Risers, parapets, the sides of things: one plain bright band each.
        return mix(warm, cool, 0.5 + 0.5 * sin(s.x * PC_STEPS * 3.14159)) * 0.9;
    }
    // The paving: a checker whose edges bend until every tile is a bird, light flying one way and dark the other.
    // Every edge bends by the same curve as the one across the tile, so the birds always lock together.
    // A beak pushed out of one side is the notch in the next one's tail; a wing swept up is the bay above it.
    vec2 q = vec2(s.x * PC_STEPS, f * 4.0);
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
    float soft = max(6.0 * gPixel / max(s.w, 1e-3), 0.004) * (1.0 + gTiles);
    vec2 k = clamp((0.5 - abs(at)) / soft, 0.0, 1.0);
    float side = (mod(id.x + id.y, 2.0) - 0.5) * (face > 0.0 ? 1.0 : -1.0);
    float e = 0.5 + side * k.x * k.y;
    vec3 dark = mix(ink, tint(hue + 0.5 + 0.09 * f), 0.78);
    vec3 light = mix(cream, tint(hue + 0.22), 0.22 + 0.28 * mod(id.y, 2.0));
    col = mix(dark, light, e);
    // An eye for each, once it has flown out of its square.
    float iris = length((at - vec2(0.27, 0.02)) * vec2(1.0, 0.7));
    col = mix(col, side > 0.0 ? ink : cream, gTiles * (1.0 - smoothstep(0.045, 0.045 + soft, iris)) * step(soft, 0.12));
    col = mix(col, warm * 0.6, smoothstep(0.0, 0.02 + soft, abs(at.x) - 0.5 * abs(face)));
    return col;
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t0 = terraTime();
    float energy = min(terraEnergy(), 1.6);
    float bass = clamp(0.6 * sndLevel(SND_BASS_ATT) + 0.4 * SND_BASS_PRESENCE, 0.0, 1.2);
    float kick = clamp(SND_KICK_ENV, 0.0, 1.0);

    float wave = cos(TERRA_TAU * uTime * 142.0 / 7100.0);
    float b = gSong.build;
    float depth = smoothstep(-0.6, 0.6, wave + 0.7) * 2.0 - 1.0;
    depth = mix(depth, 0.0, smoothstep(0.15, 0.42, b));
    depth = mix(depth, -0.75, smoothstep(0.65, 0.95, b));
    float state = floor(SND_SECTION_STATE + 0.5);
    float inBars = SND_SECTION_BARS + SND_BAR_PHASE;
    // The drop opens in its first bar and a half; a breakdown lets it close over two.
    float hour = state == 3.0 ? smoothstep(0.0, 1.5, inBars) : (state == 4.0 ? 1.0 - smoothstep(0.0, 2.0, inBars) : 0.0);
    depth = state == 3.0 ? mix(-0.75, -1.0, hour) : mix(depth, -1.0, hour);
    gDepth = depth;
    float up = smoothstep(0.0, 0.8, -depth);
    gSlope = (mix(1.25, 1.7, up) + 0.15 * bass) * gTerraWidth;
    gLp = 0.60 + 0.10 * sin(t0 * 0.11);
    gTwist = mix(0.35, 0.75, up) * sin(TERRA_TAU * uTime * 355.0 / 7100.0) + 0.7 * b * (1.0 - up) + 0.5 * uTwist;
    gPhase = mod(uCamTravel * (512.0 / 8192.0) + uSoundTimeSped.x * (704.0 / 7100.0), 96.0) + 0.06 * kick * energy;
    float st = uTime * 570.0 / 7100.0;
    float i0 = floor(st);
    float[6] sides = float[6](4.0, 1.0, 6.0, 3.0, 4.0, 8.0);
    gShape = vec3(sides[int(mod(i0, 6.0))], sides[int(mod(i0 + 1.0, 6.0))], smoothstep(0.4, 1.0, st - i0));
    gStar = 0.10 * gTerraWarp + 0.08 * b;
    gBuild = smoothstep(0.2, 0.7, abs(depth)) * (depth < 0.0 ? 0.6 : 0.85) * (0.9 + 0.35 * kick * energy);
    gKeys = 0.35 * energy;
    gKick = 0.10 * kick * energy;
    gFine = 1.0;
    gTiles = clamp(1.0 - 1.2 * abs(depth) + 0.5 * gTerraIn.detail, 0.0, 1.0);
    gFlip = clamp(SND_SNARE_TOGGLE, 0.0, 1.0);
    gHue = SND_SECTION_ID * 0.2 + t0 * 0.004;

    // The eye looks down the gorge, and swings out to the side as the tower stands up.
    vec3 rigRo;
    vec3 rigRd;
    camFly(uv, rigRo, rigRd);
    float tilt = mix(mix(0.16, 0.95, up), 1.38, hour) + 0.06 * sin(t0 * 0.19);
    float yaw = t0 * 0.05;
    float dist = mix(mix(2.7, 3.6, up), 3.3, hour) * (1.0 - 0.3 * uCamDolly) / gTerraReach;
    vec3 away = vec3(sin(tilt) * cos(yaw), cos(tilt), sin(tilt) * sin(yaw));
    vec3 ro = away * dist;
    vec3 target = vec3(0.0, mix(mix(0.0, -0.55, up), 0.22, hour), 0.0);
    // In the drop a second world comes down out of the sky, the first one's reflection with its own gravity.
    float roof = 0.27 + 5.0 * (1.0 - hour) * (1.0 - hour);
    bool hangs = hour > 0.0;
    vec3 fw = normalize(target - ro);
    vec3 rt = normalize(cross(vec3(-sin(yaw), 0.0, cos(yaw)), vec3(0.0, 1.0, 0.0)));
    rt = normalize(cross(fw, vec3(-cos(yaw), 0.001, -sin(yaw)) * (1.0 - up) + vec3(0.0, up + 0.001, 0.0)));
    vec3 upv = cross(rt, fw);
    mat3 m = mat3(rt, upv, fw);
    vec3 rd = normalize(m * rigRd);
    ro += m * vec3(rigRo.xy * 0.1, 0.0);
    growSetup(ro, 3.0, true);

    gLight = normalize(vec3(0.55, 0.75, 0.35));
    vec3 zenith = mix(vec3(0.07, 0.05, 0.30), tint(gHue + 0.62) * 0.4, 0.4);
    vec3 horizon = mix(vec3(1.0, 0.62, 0.46), tint(gHue + 0.1), 0.3);
    vec3 sunCol = vec3(1.0, 0.93, 0.80);

        vec3 col = vec3(0.0);
    vec3 tintBy = vec3(1.0);
    vec3 orb = vec3(0.0, mix(mix(0.42, 0.22, up), 0.27, hour), 0.0);
    float orbR = 0.17 + 0.035 * bass;
    vec3 eye = ro;
    vec3 look = rd;
    float reach = mix(0.42, 0.30, up);
    float leap = mix(0.5, 0.085, up) * max(96.0 / max(uSteps, 1.0), 1.0);
    for (int bounce = 0; bounce < 2; bounce++) {
    float orbT = bounce == 0 ? terraSphere(ro, rd, orb, orbR) : -1.0;
    float hitT = -1.0;
    float t = 0.05;
    float above = 0.0;
    float dy = 1.0;
    int halved = 0;
    // One loop walks and then, once under the surface (hitT set), halves the last step until the edge is sharp:
    // one read of the field in the code, so the shader stays quick to compile.
    for (int i = 0; i < PC_MAX_STEPS + 7; i++) {
        if (hitT < 0.0 && (float(i) >= uSteps || t > PC_FAR || (bounce > 0 && i > 40) || (orbT > 0.0 && t > orbT))) break;
        vec3 p = ro + rd * t;
        if (hangs && p.y > roof) p.y = 2.0 * roof - p.y;
        dy = p.y - terraField(p.xz);
        if (dy < 0.0) {
            hitT = t;
        } else {
            above = t;
        }
        if (hitT > 0.0) {
            if (++halved > 7) break;
            t = 0.5 * (above + hitT);
        } else {
            // Seen from the side the walls stand across the ray, where a height says little of how near they are:
            // no step longer than a share of the radius, which every feature here scales with.
            t += max(min(dy * reach, 0.02 + leap * length(p.xz)), 0.004 * t);
        }
    }
    // Out of budget creeping along a slope: that is ground, not sky.
    if (hitT < 0.0 && t < PC_FAR && !(orbT > 0.0 && t > orbT) && dy < 0.12 * t) hitT = t;
    if (orbT > 0.0 && hitT < 0.0) {
        // The mirrored ball at the middle: the whole world again, bent round its skin.
        ro += rd * orbT;
        vec3 n = normalize(ro - orb);
        float rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
        rd = reflect(rd, n);
        // Its own colours, like oil on water, sliding with the angle.
        col += rim * 0.5 * horizon + 0.22 * tint(gHue + 1.4 * n.y + 0.6 * n.x + 0.05 * t0);
        tintBy = vec3(0.9, 0.95, 1.0) * (1.0 - 0.6 * rim);
        ro += n * 0.004;
        continue;
    }
    float high = smoothstep(-0.55, 0.12, mix(rd.y, 0.9 * abs(rd.y) - 0.5, hour));
    vec3 c = mix(mix(horizon, tint(gHue + 0.85), smoothstep(0.0, 0.55, high)), zenith, smoothstep(0.35, 1.0, high));
    c += terraStars(rd, 0.02) * smoothstep(-0.35, 0.05, rd.y);
    if (hitT < 0.0) {
        // A ringed world low in the sky, turned with the view so it always stands beside the tower.
        vec3 dir = normalize(m * vec3(-0.45 * min(uSceneView.x, 1.0), 0.70, uCamFocal));
        vec4 body = terraBody(rd, dir, 0.085, normalize(m * vec3(0.7, 0.5, -0.4)), vec3(0.95), vec3(1.05));
        vec2 e = (rd * m).xy - (dir * m).xy;
        c = mix(c, body.rgb * mix(tint(gHue + 0.32), vec3(1.0, 0.90, 0.74), 0.5 + 0.5 * sin(95.0 * (e.y - 0.35 * e.x) + 1.5 * sin(40.0 * e.x + 0.3 * t0))), body.a);
        e = vec2(e.x + 0.35 * e.y, (e.y - 0.35 * e.x) * 4.0);
        float ring = length(e);
        if (body.a < 0.5 || e.y < 0.0) c = mix(c, vec3(1.0, 0.9, 0.75), 0.8 * smoothstep(0.115, 0.12, ring) * (1.0 - smoothstep(0.165, 0.17, ring)) * (0.6 + 0.4 * sin(ring * 380.0)));
    }
    if (hitT > 0.0) {
        vec3 p = ro + rd * hitT;
        gWorldHue = 0.0;
        if (hangs && p.y > roof) {
            p.y = 2.0 * roof - p.y;
            gWorldHue = 0.45;
        }
        // Central differences, in a loop so the field is written into the program once.
        float e = 0.0025 * hitT + 0.0005;
        vec3 n = vec3(0.0, 2.0 * e, 0.0);
        for (int i = min(int(uSpawn), 0); i < 4; i++) {
            float way = i < 2 ? 1.0 : -1.0;
            vec2 to = (i & 1) == 0 ? vec2(way, 0.0) : vec2(0.0, way);
            n.xz -= to * terraField(p.xz + e * to);
        }
        n = normalize(n);
        gPixel = hitT * 2.0 / (uResolution.y * uCamFocal);
        vec3 glow;
        vec3 alb = paint(p, n, glow);
        float dif = max(dot(n, gLight), 0.0);
        float r = length(p.xz);
        float sh = 1.0;
        for (int i = 1; i < 6; i++) {
            float d = 0.09 * r * float(i);
            vec3 q = p + n * 0.025 * r + gLight * d;
            sh = min(sh, 1.0 + 6.0 * (q.y - terraField(q.xz)) / d);
        }
        sh = clamp(sh, 0.0, 1.0);
        c = alb * (sunCol * dif * sh * 1.25 + mix(vec3(0.95, 0.62, 0.60), vec3(0.50, 0.52, 1.0), 0.6 + 0.4 * n.y) * 0.72) + glow;
        float fog = max(1.0 - exp(-hitT * 0.05), smoothstep(2.2, 6.0, r));
        c = mix(c, horizon, fog * up);
        // The far end of the gorge is light.
        c = mix(c, vec3(1.0, 0.85, 0.6), (1.0 - smoothstep(0.05, 0.30, r)) * (1.0 - up));
    }
    col += tintBy * c;
    break;
    }
    // The impossible triangle hangs round the ball, always face on, slowly turning.
    vec3 o = (orb - eye) * m;
    if (o.z > 0.1) {
        vec3 l = look * m;
        vec2 q = (l.xy / max(l.z, 0.05) - o.xy / o.z) * o.z / (orbR * mix(1.15, 1.5, up) * mix(0.62, 1.0, clamp(uSceneView.x, 0.0, 1.0)));
        float a = 0.25 * t0;
        q = mat2(cos(a), sin(a), -sin(a), cos(a)) * q;
        vec4 bar = tribar(q, 0.34, 0.02 * o.z);
        col = mix(col, bar.rgb, bar.a);
    }
    // Day and night: white birds one way, dark ones the other.
    float wings = SND_HAT_ENV;
    col = mix(col, vec3(1.0, 0.97, 0.9), gulls(uv, t0, 1.0, wings));
    col = mix(col, vec3(0.05, 0.03, 0.14), gulls(uv, t0, -1.0, wings));
    fragColor = vec4(grade(col * 0.9), 1.0);
}
