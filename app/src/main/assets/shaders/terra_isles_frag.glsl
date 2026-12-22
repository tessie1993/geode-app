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

// Terrain Isles: an archipelago at sunset, which is a herd. Villages, towers and round trees stand on green
// plates of land, and the land is the shell of a sea turtle. What the song changes is where the sea is:
//
//   low      islands: domes of land with lights in the windows, resting on a painted sea
//   rising   a build brings the water up over the lens. Under the line across the glass the rest of the island comes
//            into view: a head, four flippers, a belly, rowing
//   gone     the drop pulls the sea out from under the herd. It keeps swimming, through stars, the last of the
//            water falling from its rims, its plates lifting off the light inside
//
// On the great one's back stands the world tree, a coral that branches into itself: every limb ends in two limbs, turned
// and smaller, six times over, and the angles never stop drifting, so the crown knots, opens into a fan, melts
// together and comes apart. The drop flings it open. Shell and skin are inlaid with circles packed in circles.
//
// HOW. The tree is one limb read once a level: fold space on the fork's mirror, turn, scale, and it stands for
// twice as many. The inlay is a circle packing by inversion. One turtle's distance (turtle()), read for the great one that swims before the eye and for the herd, one to
// a cell of a grid. One walk down the ray finds the nearest of them; the water is a plane laid over the answer
// afterwards (what is behind it is seen through that much water), so the sea costs no second march, not even
// with the lens half in it. Falling water is a texture on a cylinder.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the bass clock rows the flippers, so the herd swims in the rhythm and glides in the quiet; the great
//              one breathes in on low notes
//   kick       a stroke: the bodies surge, a ring runs out over the sea, the plates jump off the shell
//   snare      a band of light runs down the shell from head to tail
//   spectrum   the land: each plate stands as high as its own band, an equaliser with houses on
//   chroma     the seams between the plates: each glows while its note sounds
//   mid        the trees swell and the heads look up
//   highs      chop on the sea; hats send up bubbles and light the windows
//   build      the sea rises over the eye
//   drop       the sea falls away and the herd flies
//   section    the herd's colours
//
// Without a marked drop the sea leaves by itself for a while, every couple of minutes.
//
// ---- style knobs ------------------------------------------------------------
//
//   0 Swimming      how hard the music moves the herd, land and tree
//   1 Inlay         plain shell and skin .. circles inside circles, and a finer country
//   2 Tide          the sea far down, whole turtles showing .. a flood over the shell
//   3 Reef colour   misty and pale .. neon
//   4 World tree    a sprout on low land .. a huge crown on tall cliffs
//   5 Distance      close under the crown .. far off, the herd spread to the horizon
//
// Speed is the clock. Complexity (uMorph) opens the plates and curls the tree. Chaos (uWarp, uTurbulence, uTwist) makes the
// bodies roll and the branches writhe. Energy scales the reactions. Spawn brings the herd closer, Fractal gives the tree
// another forking and a finer country on the plates, the layers move the great one and the herd, Life sends up
// glass bubbles.

#define IS_MAX_STEPS 100
#define IS_FAR 36.0
#define IS_HEX 0.30
/** The herd's grid: the depth divides lib_terra's z tile, so the herd tiles with it. */
const vec2 IS_CELL = vec2(6.4, 8.0);

float gFly;      // 0 the sea is here .. 1 gone
float gSea;      // its level
float gRow;      // the rowing clock, radians
float gStroke;   // the kick's surge
float gLand;     // how far the spectrum plays the plates
float gOpen;     // how far the plates stand off the shell
float gTrees;
float gLook;
float gHue;
float gRoll;
float gCountry;
float gScroll;
float gSeam;
float gFine = 1.0;   // 0 for a turtle so far off that its houses are dots
float gInlay;
float gCrown;    // the tree's size
float gSpread;   // how wide its forks open
float gCurlUp;
float gForks;
float gPale;
float gNeon;
float gTreeTime;
mat2[8] gForkA;  // the tree's forks: how each leans out and turns
mat2[8] gForkB;
float gLevel;    // which forking the last tree() read was nearest to
float gPulse;
// What the last turtle() read was nearest to: the shader paints from these.
vec3 gQ;         // the point in the turtle's own frame
float gSeed;
float gMat;      // 0 plate, 1 inner light, 2 skin, 3 leaf, 4 wall, 5 roof

mat2 rot(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, s, -s, c);
}

float smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - 0.25 * k * h * h;
}

/** An ellipsoid of radii e, near enough to a distance. */
float egg(vec3 p, vec3 e) {
    float a = length(p / e);
    float b = length(p / (e * e));
    return a * (a - 1.0) / max(b, 1e-4);
}

/** The hexagon p is in: the place in it (sides one apart), then its middle. */
vec4 hexes(vec2 p) {
    const vec2 s = vec2(1.0, 1.7320508);
    vec4 c = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
    vec4 h = vec4(p - c.xy * s, p - (c.zw + 0.5) * s);
    return dot(h.xy, h.xy) < dot(h.zw, h.zw) ? vec4(h.xy, c.xy * s) : vec4(h.zw, (c.zw + 0.5) * s);
}

float hexR(vec2 p) {
    p = abs(p);
    return max(dot(p, vec2(0.5, 0.8660254)), p.x);
}

float idRand(vec2 id, float salt) {
    return terraHash3(vec3(id * 3.7 + 40.0, salt + 31.0 * gSeed));
}

/** How far the plate at `id` stands above the shell. */
float plateUp(vec2 id) {
    float r = idRand(id, 1.0);
    float band = sndSpectrum(0.03 + 0.80 * fract(r * 7.0));
    return 0.03 + 0.10 * r * gCountry + 0.26 * gLand * band * band + gOpen * (0.10 + 0.10 * r);
}

/** What stands on the plate at `id`: q from the middle of its top. Sets m. */
float village(vec3 q, vec2 id, inout float m) {
    float kind = idRand(id, 2.0);
    float big = 0.85 + 0.4 * idRand(id, 3.0);
    q /= big;
    float d;
    float r = length(q.xz);
    if (kind < 0.42) {
        // Round trees, swelling with the tune.
        float ball = length(q - vec3(0.0, 0.125, 0.0)) - 0.062 * gTrees;
        float ball2 = length(q - vec3(0.045, 0.075, 0.03)) - 0.040 * gTrees;
        d = min(ball, ball2);
        float trunk = max(r - 0.010, abs(q.y - 0.05) - 0.06);
        m = d < trunk ? 3.0 : 4.0;
        d = min(d, trunk);
    } else if (kind < 0.74) {
        // A house, turned its own way.
        q.xz = rot(6.0 * idRand(id, 4.0)) * q.xz;
        vec3 b = abs(q - vec3(0.0, 0.04, 0.0)) - vec3(0.045, 0.045, 0.060);
        float wall = max(b.x, max(b.y, b.z));
        float roof = max(max(0.72 * abs(q.x) + 0.69 * (q.y - 0.135), 0.078 - q.y), abs(q.z) - 0.070);
        m = wall < roof ? 4.0 : 5.0;
        d = min(wall, roof);
    } else {
        // A tower under a pointed cap.
        float wall = max(r - 0.028 - 0.010 * smoothstep(0.17, 0.19, q.y), abs(q.y - 0.10) - 0.12);
        float roof = max(0.92 * r + 0.38 * (q.y - 0.33), 0.215 - q.y);
        m = wall < roof ? 4.0 : 5.0;
        d = min(wall, roof);
    }
    return d * big;
}

/** The world tree, its foot at the origin, about one unit tall: x the wood, y the fruit at the tips. */
vec2 tree(vec3 p) {
    float size = 1.0;
    float d = 1e3;
    float fruit = 1e3;
    gLevel = 0.0;
    for (int i = 0; i < 8; i++) {
        float on = clamp(gForks - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        // One limb, thinning upward, swelling at its foot, ringed.
        float len = 0.255 * on;
        float y = clamp(p.y, 0.0, len);
        float limb = length(p - vec3(0.0, y, 0.0)) - (0.050 - 0.070 * y) * (0.4 + 0.6 * on) - 0.003 * sin(y * 110.0);
        limb /= size;
        if (limb < d) gLevel = float(i);
        d = smin(d, limb, 0.040 / size);
        p.y -= len;
        // Fork: mirror, lean out, turn, grow.
        p.x = sqrt(p.x * p.x + 1e-4);
        p.xy = gForkA[i] * p.xy;
        p.xz = gForkB[i] * p.xz;
        float k = mix(1.0, 1.30, on);
        p *= k;
        size *= k;
    }
    fruit = (length(p) - 0.15 * gTrees) / size;
    return vec2(d, fruit) * 0.8;
}

/** Circles packed in circles at p: x how near a rim, y how deep in the packing. */
vec2 packing(vec2 p) {
    float k = 1.0;
    float rim = 9.0;
    float deep = 9.0;
    for (int i = min(int(uSpawn), 0); i < 6; i++) {
        p = 2.0 * fract(0.5 * p + 0.5) - 1.0;
        float r2 = max(dot(p, p), 0.02);
        float m = (1.12 + 0.14 * sin(0.13 * gTreeTime)) / r2;
        p *= m;
        k *= m;
        deep = min(deep, r2);
        rim = min(rim, abs(p.y) / k + abs(sqrt(r2) - 0.9) * 0.6 / k);
    }
    return vec2(rim, deep);
}

/** The turtle at p in its own frame: nose along +z, shell one unit long each way. */
float turtle(vec3 p, float phase) {
    vec3 q = p;
    float d = 1e3;
    float m = 0.0;
    if (gSeed < 0.5 && p.y > 1.02) {
        d = p.y - 0.80;
        vec3 c = p - vec3(0.0, 0.50 + gOpen * 0.05, -0.02);
        c.xy = rot(0.10 * sin(gRow + phase) * gRoll) * p.xy - vec2(0.0, 0.50 + gOpen * 0.05);
        vec2 w = tree(c / gCrown) * gCrown;
        gQ = c + vec3(0.0, 0.50 + gOpen * 0.05, -0.02);
        gMat = w.x < w.y ? 6.0 + gLevel : 20.0;
        return min(d, min(w.x, w.y));
    }
    // The body bends as it rows, and rolls where Chaos is up.
    q.xy = rot(0.10 * sin(gRow + phase) * gRoll) * q.xy;
    // The shell.
    const vec3 e = vec3(0.84, 0.54, 1.04);
    vec3 s = vec3(q.x, q.y < 0.0 ? q.y * 2.4 : q.y, q.z);
    float shell = egg(s, e) * (q.y < 0.0 ? 0.55 : 1.0);
    if (shell < 0.75) {
        vec4 h = hexes(q.xz / IS_HEX);
        float in1 = hexR(h.xy);
        vec2 at = h.zw * IS_HEX;
        float r2 = dot(at / e.xz, at / e.xz);
        float top = smoothstep(-0.02, 0.10, q.y);
        float up = plateUp(h.zw) * top;
        // Smaller plates on the plates: a country in steps.
        float step2 = 0.0;
        if (gCountry * gFine > 0.0) {
            vec4 g = hexes(q.xz / (IS_HEX * 0.2) + 0.3);
            step2 = 0.011 * gCountry * floor(3.0 * idRand(g.zw, 6.0)) * (1.0 - smoothstep(0.40, 0.49, hexR(g.xy))) * top;
        }
        float plate = max(shell - up - step2, (in1 - 0.455 + 0.05 * gSeam) * IS_HEX * 0.9);
        plate = max(plate, -(shell - up + 0.10));
        float core = shell + 0.035;
        d = min(plate, core);
        m = plate < core ? 0.0 : 1.0;
        if (r2 < 0.62 && gFine > 0.5 && (gSeed > 0.5 || r2 > 0.02)) {
            float y0 = e.y * sqrt(1.0 - r2) + up;
            float mv = 3.0;
            float v = village(vec3(q.x - at.x, q.y - y0 + 0.012, q.z - at.y), h.zw, mv);
            if (v < d) {
                d = v;
                m = mv;
            }
        }
        d *= 0.72;
    } else {
        d = shell - 0.45;
    }
    if (gSeed < 0.5) {
        vec3 c = q - vec3(0.0, 0.50 + gOpen * 0.05, -0.02);
        float ball = length(c - vec3(0.0, 0.62 * gCrown, 0.0)) - 0.95 * gCrown;
        if (ball < 0.12) {
            vec2 w = tree(c / gCrown) * gCrown;
            float wood = smin(d, w.x, 0.05);
            if (w.x < d) m = 6.0 + gLevel;
            d = wood;
            if (w.y < d) {
                d = w.y;
                m = 20.0;
            }
        } else {
            d = min(d, ball);
        }
    }
    // Head and neck, looking up with the tune and round with its own mind.
    // Each limb is worked out only near the ball it lies in; further off the ball will do.
    float x = abs(q.x);
    float skin = length(q - vec3(0.0, 0.02, 1.28)) - 0.62;
    if (skin < min(d, 0.25)) {
    vec3 a = q - vec3(0.0, -0.10, 0.92);
    a.yz = rot(-0.10 - 0.45 * gLook) * a.yz;
    a.xz = rot(0.30 * sin(0.23 * gRow + 2.0 * phase)) * a.xz;
    float neck = length(a - vec3(0.0, 0.0, clamp(a.z, -0.25, 0.32))) - 0.125;
    float head = egg(a - vec3(0.0, 0.03, 0.46), vec3(0.165, 0.145, 0.235));
    head = smin(head, egg(a - vec3(0.0, -0.02, 0.62), vec3(0.10, 0.085, 0.13)), 0.08);
    skin = smin(neck, head, 0.10);
    }
    // Fore flippers: long blades that lead at the root and trail at the tip.
    float limb = length(vec3(x - 1.08, q.y + 0.10, q.z - 0.20)) - 1.12;
    if (limb < min(min(d, skin), 0.25)) {
    float beat = gRow + phase + 0.25 * sign(q.x) * gRoll * sin(0.2 * gRow);
    float swing = sin(beat) + 0.28 * sin(2.0 * beat);
    vec3 f = vec3(x - 0.55, q.y + 0.13, q.z - 0.56);
    float out1 = clamp(f.x, 0.0, 1.5);
    f.xy = rot(-(0.42 * swing + 0.10) - 0.36 * out1 * sin(beat - 0.9)) * f.xy;
    f.z += 0.55 * out1 * out1 - 0.12 * out1 + 0.10 * cos(beat);
    float fore = 0.62 * egg(f - vec3(0.58, 0.0, 0.0), vec3(0.72, 0.055, 0.21 - 0.05 * out1));
    skin = smin(skin, fore, 0.07);
    } else {
        skin = min(skin, limb);
    }
    limb = length(vec3(x - 0.64, q.y + 0.12, q.z + 1.02)) - 0.52;
    if (limb < min(min(d, skin), 0.25)) {
    float beat = gRow + phase + 0.25 * sign(q.x) * gRoll * sin(0.2 * gRow);
    vec3 g = vec3(x - 0.42, q.y + 0.14, q.z + 0.86);
    g.xz = rot(0.75 + 0.25 * sin(beat + 1.3)) * g.xz;
    g.y += 0.18 * g.x * sin(beat + 1.8);
    skin = smin(skin, 0.7 * egg(g - vec3(0.22, 0.0, 0.0), vec3(0.34, 0.05, 0.15)), 0.06);
    } else {
        skin = min(skin, limb);
    }
    if (skin < d) {
        d = skin;
        m = 2.0;
    }
    gQ = q;
    gMat = m;
    return d;
}

/** Where the great one is, and how it leans. */
vec3 gHero;
vec3 gEye;
mat3 gLean;
float gHeroSize;

/** The nearest of the herd at p; sets gQ, gSeed and gMat for it. */
float herd(vec3 p) {
    vec3 a = gLean * (p - gHero) / gHeroSize;
    float reach = length(a);
    float d = (min(reach - 1.9, length(a - vec3(0.0, 0.5 + 0.62 * gCrown, 0.0)) - 1.05 * gCrown)) * gHeroSize;
    vec3 bq = a;
    float bm = 0.0;
    float bs = 0.0;
    if (d < 0.2 * gHeroSize) {
        gSeed = 0.0;
        gFine = 1.0;
        d = turtle(a, 0.0) * gHeroSize;
        bq = gQ;
        bm = gMat;
    }
    // The others, one to a cell, keeping clear of the great one's way.
    vec2 w = vec2(p.x, p.z + gScroll) / IS_CELL;
    vec2 id = floor(w);
    vec2 l = (w - id - 0.5) * IS_CELL;
    vec2 k = vec2(id.x, mod(id.y, TERRA_PERIOD / IS_CELL.y));
    float r1 = terraRand(k.x * 17.0 + k.y + 9.0, 71.0);
    float r2 = terraRand(k.x * 17.0 + k.y + 9.0, 72.0);
    float r3 = terraRand(k.x * 17.0 + k.y + 9.0, 73.0);
    vec3 c = vec3(l.x - 1.0 * (r2 - 0.5) - sign(id.x + 0.5) * 0.25 * (1.0 - clamp(uSpawn, 0.0, 1.0)), p.y - (r3 - 0.42) * 8.0 * gFly - 0.12 * sin(gRow * 0.5 + 9.0 * r2), l.y - 2.0 * (r3 - 0.5));
    // None comes up against the lens: it shrinks out of the way.
    vec3 eye = c + gEye - p;
    float size = (0.62 + 0.30 * r1) * smoothstep(1.2, 4.0, length(eye)) * smoothstep(IS_FAR, 0.8 * IS_FAR, length(eye));
    gFine = length(eye) < 17.0 ? 1.0 : 0.0;
    if (size < 0.05) c.y += 50.0;
    size = max(size, 0.05);
    float far = length(c) - 1.9 * size;
    float edge = min(0.5 * IS_CELL.x - abs(l.x), 0.5 * IS_CELL.y - abs(l.y)) + 0.35;
    if (far < 0.2) {
        gSeed = 1.0 + floor(5.0 * r1);
        c.xy = rot(0.30 * gFly * sin(0.31 * gRow + 20.0 * r1)) * c.xy;
        far = turtle(c / size, 6.0 * r2) * size;
        if (far < d) {
            bq = gQ;
            bm = gMat;
            bs = gSeed;
        }
    }
    gQ = bq;
    gMat = bm;
    gSeed = bs;
    return min(d, min(far, edge));
}

vec3[5] gTint;

/** Mixes the five colours once a pixel. */
void tintSetup() {
    vec3[5] c = vec3[5](vec3(0.06, 0.66, 0.50), vec3(1.0, 0.36, 0.34), vec3(1.0, 0.72, 0.22), vec3(0.50, 0.26, 0.90), vec3(0.10, 0.62, 0.95));
    for (int i = min(int(uSpawn), 0); i < 5; i++) {
        vec3 own = mix(c[i], terraPal(0.2 * float(i)), 0.18);
        float l = dot(own, vec3(0.35, 0.5, 0.15));
        own = mix(own, mix(vec3(0.42, 0.40, 0.55), vec3(1.0, 0.90, 0.84), smoothstep(0.15, 0.75, l)), gPale);
        gTint[i] = max(mix(vec3(l), own, 1.0 + 0.7 * gNeon), 0.0) * (1.0 + 0.35 * gNeon);
    }
}

/** The herd's loop of colour: jade, coral, gold, violet, sky; leaning on the user's palette. */
vec3 tint(float h) {
    float x = fract(h) * 5.0;
    int i = int(x);
    return mix(gTint[i], gTint[(i + 1) % 5], smoothstep(0.0, 1.0, x - float(i)));
}

/** Lays the packing into `col`: gold rims, each circle's floor its own colour, lit by the notes. */
void inlay(vec2 p, float hue, float pixel, float much, inout vec3 col, inout vec3 glow) {
    much *= gInlay * clamp(1.4 - pixel * 90.0, 0.0, 1.0);
    if (much < 0.01) return;
    vec2 c = packing(p);
    float ring1 = 1.0 - smoothstep(0.010, 0.022 + 3.0 * pixel, c.x);
    float deep = -0.7 * log2(max(c.y, 0.01));
    vec3 floor1 = tint(hue + 0.23 * deep + 0.02 * gTreeTime);
    col = mix(col, floor1 * (0.45 + 0.35 * deep), clamp(0.75 * much, 0.0, 0.9));
    col = mix(col, vec3(1.0, 0.86, 0.52), clamp(ring1 * much, 0.0, 0.9));
    glow += floor1 * smoothstep(0.4, 1.0, sndChroma(mod(floor(3.0 * deep), 12.0))) * much * 0.35 * gPulse;
}

/** The surface under the last herd() read; what shines by itself in `glow`. */
vec3 paint(float t, float px, out vec3 glow) {
    glow = vec3(0.0);
    vec3 q = gQ;
    float hue = gHue + 0.2 * gSeed;
    if (gMat > 5.5) {
        // The tree: a colour to a forking, each lit by its own band; the fruit are lamps.
        float n = gMat - 6.0;
        if (gMat > 19.5) {
            glow = tint(hue + 0.55 + 0.35 * q.x + 0.25 * q.y) * (0.45 + 0.9 * clamp(SND_HAT_ENV, 0.0, 1.0) * gPulse + 0.5 * gFly);
            return tint(hue + 0.55 + 0.35 * q.x + 0.25 * q.y);
        }
        float wave = 0.5 + 0.5 * sin(16.0 * length(q - vec3(0.0, 0.5, 0.0)) - 2.0 * gTreeTime);
        vec3 col = mix(tint(hue + 0.24 + 0.13 * n), tint(hue + 0.52 + 0.13 * n), wave);
        glow = tint(hue + 0.24 + 0.13 * n) * (0.08 + 0.7 * sndSpectrum(clamp(0.05 + 0.13 * n, 0.0, 0.95)) * gPulse + 0.35 * gStroke * wave);
        return col;
    }
    vec4 h = hexes(q.xz / IS_HEX);
    float run = gStroke;
    float band = 1.0 - clamp(SND_SNARE_ENV, 0.0, 1.0);
    float sweep = exp(-30.0 * (q.z - 1.2 + 2.8 * band) * (q.z - 1.2 + 2.8 * band)) * (1.0 - band) * 0.9;
    if (gMat < 0.5) {
        float r = idRand(h.zw, 5.0);
        float side = smoothstep(0.425, 0.45, hexR(h.xy));
        // Fields on top in their small steps, layered rock down the side.
        vec4 g = hexes(q.xz / (IS_HEX * 0.2) + 0.3);
        vec3 grass = mix(tint(hue + 0.10 * r), tint(hue + 0.10 + 0.25 * idRand(g.zw, 7.0)), 0.45);
        // The small fields melt to one green before they are smaller than a pixel.
        float near = clamp(0.045 / (t * px) - 1.0, 0.0, 1.0);
        grass *= 1.0 + near * (0.4 * idRand(g.zw, 6.0) - 0.25 - 0.3 * smoothstep(0.40, 0.48, hexR(g.xy)));
        float strata = 0.5 + 0.5 * sin(q.y * 38.0 + 4.0 * r) * clamp(1.6 - 38.0 * px * t, 0.0, 1.0);
        vec3 rock = mix(vec3(0.98, 0.76, 0.58), mix(tint(hue + 0.25), vec3(0.55, 0.25, 0.35), 0.5), 0.85 * strata);
        vec3 col = mix(grass, rock, side);
        // Underneath, where no land grows, the shell is bare and scored.
        col = mix(mix(tint(hue + 0.62), vec3(1.0, 0.86, 0.66), 0.45), col, smoothstep(-0.06, 0.04, q.y));
        inlay(q.y < 0.0 ? q.xz * 2.2 : vec2(q.x + q.z, q.y * 1.4 + 0.5 * (q.z - q.x)) * 1.05, hue, t * px, 1.0, col, glow);
        glow += tint(hue + 0.4) * sweep;
        return col;
    }
    if (gMat < 1.5) {
        float note = floor(12.0 * idRand(h.zw, 8.0));
        float lit = smoothstep(0.35, 1.0, sndChroma(note));
        glow = mix(vec3(1.0, 0.55, 0.20), tint(hue + note / 12.0), 0.55) * (0.25 + 1.3 * lit + 0.7 * gOpen + 0.5 * run) + sweep;
        return vec3(0.05);
    }
    if (gMat < 2.5) {
        // Skin: pale nets between dark scales, finer on the head.
        vec4 s = hexes(vec2(q.x + 0.3 * q.y, q.z) * 9.0);
        float net = smoothstep(0.36, 0.44, hexR(s.xy)) * exp(-0.06 * t);
        vec3 col = mix(tint(hue + 0.75 + 0.08 * terraHash3(vec3(s.zw + 50.0, 2.0))) * 0.75, vec3(1.0, 0.88, 0.70), net * 0.85);
        col = mix(col, vec3(1.0, 0.87, 0.68), smoothstep(-0.10, -0.24, q.y) * 0.6);
        inlay(vec2(q.x, q.z) * 1.7 + 0.3, hue + 0.3, t * px, 0.75, col, glow);
        // A small dark bead of an eye, with a light in it.
        vec3 a = q - vec3(0.0, -0.10, 0.92);
        a.yz = rot(-0.10 - 0.45 * gLook) * a.yz;
        a.xz = rot(0.30 * sin(0.23 * gRow)) * a.xz;
        if (gSeed < 0.5) {
            vec2 e = vec2(a.y - 0.075, a.z - 0.52);
            float bead = length(e);
            if (abs(a.x) > 0.06) {
                col = mix(col, vec3(1.0, 0.80, 0.35), 1.0 - smoothstep(0.045, 0.050, bead));
                col = mix(col, vec3(0.02, 0.01, 0.05), 1.0 - smoothstep(0.034, 0.038, bead));
                glow += vec3(1.0) * (1.0 - smoothstep(0.008, 0.012, length(e - vec2(0.014, 0.010))));
            }
        }
        glow += tint(hue + 0.4) * sweep * 0.7;
        return col;
    }
    float r = idRand(h.zw, 9.0);
    if (gMat < 3.5) return mix(tint(hue + 0.22 + 0.4 * r), vec3(1.0, 0.45, 0.60), 0.10) * 1.15;
    if (gMat < 4.5) {
        // Lit windows.
        vec2 w = abs(fract(vec2(atan(q.x - h.z * IS_HEX, q.z - h.w * IS_HEX) * 1.6, q.y * 17.0)) - 0.5);
        glow = vec3(1.0, 0.66, 0.24) * step(max(w.x * 1.2, w.y), 0.24) * (0.7 + 0.8 * clamp(SND_HAT_ENV, 0.0, 1.0));
        return vec3(1.0, 0.90, 0.78);
    }
    return tint(hue + (r < 0.5 ? 0.25 : 0.65)) * 0.95;
}

/** Sunset over the sea, or the deep of space once the sea has gone. */
vec3 heavens(vec3 rd, vec3 sun) {
    float h = rd.y;
    vec3 dusk = mix(vec3(1.0, 0.60, 0.34), vec3(0.96, 0.32, 0.46), smoothstep(0.0, 0.22, h));
    dusk = mix(dusk, vec3(0.30, 0.20, 0.62), smoothstep(0.15, 0.55, h));
    dusk = mix(dusk, vec3(0.05, 0.14, 0.42), smoothstep(0.45, 1.0, h));
    // Reef colour turns the evening too: milk at one end, a violet and lime afterglow at the other.
    float l = dot(dusk, vec3(0.35, 0.5, 0.15));
    dusk = mix(dusk, mix(vec3(0.62, 0.66, 0.80), vec3(1.0, 0.93, 0.88), smoothstep(0.2, 0.7, l)), 0.85 * gPale);
    dusk = mix(dusk, mix(mix(vec3(0.10, 1.0, 0.75), vec3(1.0, 0.10, 0.75), smoothstep(0.0, 0.20, h)), vec3(0.22, 0.05, 0.85), smoothstep(0.15, 0.5, h)), 0.75 * gNeon);
    vec3 c = dusk;
    if (gFly > 0.0) {
        // Curtains of light in the dark, wound round the way ahead.
        float a = rd.x * 3.0 + 1.5 * rd.y;
        float veil = terraNoise(vec2(a * 2.0 + 0.05 * terraTime() + 40.0, rd.y * 3.0 + 7.0));
        veil = smoothstep(0.35, 0.95, veil) * (0.55 + 0.45 * sin(rd.y * 60.0 + 14.0 * veil));
        vec3 deep = mix(vec3(0.02, 0.01, 0.10), vec3(0.10, 0.03, 0.26), smoothstep(-0.8, 0.6, h));
        deep += mix(tint(gHue + 0.75), tint(gHue + 0.15), 0.5 + 0.5 * sin(a * 2.0)) * veil * 0.40;
        deep += vec3(0.9, 0.95, 1.0) * terraStars(rd, 0.02);
        c = mix(c, deep, gFly);
    }
    // One great sun low ahead, a moon once the sky is dark.
    float off = acos(clamp(dot(rd, sun), -1.0, 1.0));
    vec3 disc = mix(vec3(1.0, 0.90, 0.60), vec3(1.0, 0.82, 0.86), gFly);
    float bars = mix(1.0, smoothstep(-0.2, 0.2, sin((rd.y - sun.y) * 95.0) + 1.0 + 6.0 * (rd.y - sun.y)), 1.0 - gFly);
    float r = 0.27;
    if (off < r && gInlay > 0.0) {
        // The disc is a packing of circles too.
        vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), sun));
        vec2 c = packing(vec2(dot(rd, side), dot(rd, cross(sun, side))) * 4.2 + 0.02 * gTreeTime);
        float deep = -0.7 * log2(max(c.y, 0.01));
        disc = mix(disc, disc * (0.45 + tint(gHue + 0.2 + 0.2 * deep)), min(0.75 * gInlay, 1.0));
        disc = mix(disc, vec3(1.0, 0.97, 0.88), (1.0 - smoothstep(0.015, 0.05, c.x)) * min(gInlay, 1.0));
    }
    c += disc * 0.35 * exp(-5.0 * max(off - r, 0.0)) * gTerraEmit;
    c = mix(c, disc * mix(1.0, 0.80 + 0.16 * terraNoise(rd.xy * 9.0 + 0.6 * rd.yx + 9.0) + 0.10 * terraNoise(rd.yx * 27.0 + rd.xy * 9.0 + 40.0), gFly), (1.0 - smoothstep(r - 0.004, r, off)) * bars);
    return c;
}

/** The sea's skin at xz: its slope. Long swells, chop on the highs, the kick's ring. */
vec2 ripples(vec2 xz, float t, float ring) {
    float z = xz.y + gScroll;
    vec2 q = vec2(xz.x, z) * TERRA_TAU / 16.0;
    float w = terraTime();
    float chop = 0.6 + 1.3 * sndShaped(SND_HIGH);
    vec2 g = 0.09 * vec2(1.0, 2.0) * cos(q.x + 2.0 * q.y + 1.1 * w) + 0.07 * vec2(-3.0, 4.0) * 0.4 * cos(-3.0 * q.x + 4.0 * q.y - 1.7 * w);
    vec2 n = vec2(terraNoise(vec2(xz.x * 3.0 + w, z * 5.0)), terraNoise(vec2(xz.x * 3.0 + 60.0, z * 5.0 - w))) - 0.5;
    g += 0.45 * chop * n / (1.0 + 0.08 * t * t);
    vec2 o = xz - gHero.xz;
    float d = max(length(o), 0.05);
    g += o / d * terraShock(d, ring, 9.0, 1.6) * 0.9;
    return g;
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t0 = terraTime();
    gPulse = 2.0 * gTerraIn.emit;
    float energy = min(terraEnergy(), 1.6) * gPulse;
    float kick = clamp(SND_KICK_ENV * energy, 0.0, 1.4);
    float state = floor(SND_SECTION_STATE + 0.5);
    float inBars = SND_SECTION_BARS + SND_BAR_PHASE;
    float burst = state == 3.0 ? smoothstep(0.0, 1.1, inBars) : (state == 4.0 ? 1.0 - smoothstep(0.0, 2.5, inBars) : 0.0);
    // The way the song has come, in bars, each eased: it never starts over, so what travels on it never jumps.
    float way = SND_BAR_COUNT + smoothstep(0.0, 1.0, SND_BAR_PHASE);
    // A build climbs bar by bar as long as it lasts; the first signs of one count for a third.
    float climb = state == 2.0 ? SND_SECTION_BARS + smoothstep(0.0, 1.0, SND_BAR_PHASE) : 0.0;
    float build = (state == 2.0 ? 0.3 + 0.7 * (1.0 - exp2(-0.6 * climb)) : (state == 3.0 ? 0.91 * (1.0 - burst) : 0.3 * smoothstep(0.0, 0.8, gSong.build)));
    // By itself the sea comes up for a while and goes away for a while, once in 142 s.
    float alone = uTime * TERRA_TAU / 142.0;
    float wash = smoothstep(0.55, 0.95, sin(alone - 2.4)) * (1.0 - build);
    gFly = max(burst, smoothstep(0.70, 0.97, sin(alone + 2.2)) * (1.0 - build));

    gRow = uSoundTimeSped.x * 1.7 + 0.35 * t0;
    gStroke = kick;
    float grown = gTerraIn.relief - 0.5;
    gLand = energy * exp2(2.2 * grown);
    gTreeTime = t0;
    gCrown = 2.35 * exp2((grown < 0.0 ? 2.4 : 0.8) * grown) * (1.0 + 0.05 * kick);
    gForks = clamp(6.0 + 2.0 * grown + 1.1 * build + clamp(uFractal, 0.0, 1.0) - (uSteps < 80.0 ? 1.0 : 0.0), 3.0, 8.0);
    gSpread = 0.46 + 0.10 * sin(t0 * 0.19) + 0.16 * clamp(sndLevel(SND_MID_ATT) * energy, 0.0, 1.2) + 0.30 * gFly - 0.22 * build;
    gCurlUp = 0.16 + 0.35 * gTerraIn.detail + 0.22 * gTerraWarp + 0.12 * gFly;
    gInlay = clamp(1.8 * gTerraIn.width * gTerraIn.width, 0.0, 1.3);
    gPale = 1.0 - smoothstep(0.0, 0.45, gTerraIn.tone);
    gNeon = smoothstep(0.5, 1.0, gTerraIn.tone);
    gCurlUp += 0.10 * (0.5 - 0.5 * cos(1.4 * way));
    for (int i = min(int(uSpawn), 0); i < 8; i++) {
        float n = float(i);
        gForkA[i] = rot(gSpread + 0.05 * sin(gRow * 0.5) * (1.0 + 0.5 * n) + gCurlUp * sin(0.31 * t0 + 0.9 * way + 1.7 * n));
        gForkB[i] = rot(1.15 + 0.5 * gCurlUp * sin(0.23 * t0 + 0.7 * way + n));
    }
    tintSetup();
    float space = 2.0 * (gTerraIn.reach - 0.5);
    gOpen = clamp(0.75 * gFly + 0.6 * gTerraIn.detail, 0.0, 1.0) * (0.55 + 0.45 * sin(t0 * 0.8)) + 0.35 * kick;
    gTrees = 0.75 + 0.6 * clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * energy;
    gLook = clamp(sndLevel(SND_MID_ATT) * energy, 0.0, 1.0);
    gHue = 0.4 * SND_SECTION_ID + 0.004 * t0 + 0.06 * way;
    gRoll = 0.5 + 1.6 * gTerraWarp + abs(gTerraTwist);
    gCountry = clamp(2.0 * gTerraIn.width, 0.0, 1.6) + clamp(uFractal, 0.0, 1.0);
    gScroll = mod(uCamPos.z - 0.25 * t0, TERRA_PERIOD);
    gSeam = gTerraWidth;

    // The eye keeps astern of the great one, swinging round it as it flies.
    float wide = min(uSceneView.x, 1.0);
    float away = mix(3.7, 4.3, gFly) * mix(1.42, 1.0, smoothstep(0.5, 1.0, wide)) * (1.0 - 0.16 * uCamDolly) * (1.0 - 0.15 * uFrontLayer) * exp2(space > 0.0 ? 0.85 * space : 0.30 * space) * (1.04 + 0.12 * (gCrown - 2.35));
    away *= 1.0 + 0.14 * sin(0.9 * way + 1.0);
    float yaw = 1.35 + 0.34 * way + 0.3 * sin(t0 * 0.16);
    float high = mix(1.45 + 0.75 * sin(0.8 * way), 0.35 + 1.2 * sin(t0 * 0.27 + 1.0), gFly);
    high = mix(high * (1.0 + 0.5 * max(space, 0.0)), 0.55 + 0.55 * sin(1.1 * way), max(build, wash) * (1.0 - gFly));
    gHero = vec3(0.0, 0.10 * sin(gRow * 0.5) + 0.12 * kick * gFly, 0.0);
    gHeroSize = 1.0 + 0.07 * clamp(sndShaped(SND_LOW), 0.0, 1.2) * energy;
    float bank = gFly * 0.42 * sin(t0 * 0.33 + 0.5) + 0.05 * sin(t0 * 0.4) + 0.6 * gTerraTwist * sin(t0 * 0.5);
    float nod = gFly * 0.22 * sin(t0 * 0.41) + 0.04 * sin(gRow);
    gLean = mat3(1.0);
    gLean = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(nod), sin(nod)), vec3(0.0, -sin(nod), cos(nod))) * mat3(vec3(cos(bank), sin(bank), 0.0), vec3(-sin(bank), cos(bank), 0.0), vec3(0.0, 0.0, 1.0));
    vec3 ro = vec3(-sin(yaw) * away, high + 0.12 * uCamPos.y, -cos(yaw) * away) + vec3(0.0, 0.05, 0.0);
    vec3 fw = normalize(gHero + vec3(0.0, 0.36 + 0.30 * gCrown - 0.10 * wide, 0.25) - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    rt = normalize(rt + vec3(0.0, 0.16 * sin(0.7 * way + 1.0), 0.0));
    vec3 rd = mat3(rt, cross(fw, rt), fw) * camRayDir(uv);
    gEye = ro;
    growSetup(ro, 3.0, false);

    // The sea: up over the lens in a build, dropped out of the world in the drop.
    gSea = 0.02 + (gTerraIn.level < 0.5 ? 1.5 : 1.1) * (gTerraIn.level - 0.5) + 0.05 * sin(t0 * 0.6);
    gSea = mix(gSea, ro.y + 2.1, smoothstep(0.30, 1.0, max(build, wash)));
    gSea -= 26.0 * gFly * gFly;
    // The lens has a height of its own, so the water climbs the picture as a line with waves on it.
    float line = ro.y + 0.42 * uv.y - gSea - 0.035 * sin(uv.x * 5.0 + 2.1 * t0) - 0.02 * sin(uv.x * 11.0 - 3.0 * t0);
    bool under = line < 0.0;

    vec3 sun = normalize(vec3(sin(yaw + 0.12), 0.20 + 0.16 * gFly, cos(yaw + 0.12)));
    vec3 key = normalize(vec3(0.55 * cos(yaw) - 0.60 * sin(yaw), 0.85, -0.55 * sin(yaw) - 0.60 * cos(yaw)));
    vec3 sky = heavens(rd, sun);
    float px = 2.0 / (uResolution.y * uCamFocal);

    // Where the ray meets the sea's skin.
    float tw = 1e4;
    if (under ? rd.y > 0.002 : rd.y < -0.002) tw = max((gSea - ro.y) / rd.y, 0.0);
    if (under && ro.y > gSea) tw = rd.y > 0.002 ? 0.6 / rd.y : 1e4;

    float t = 0.3;
    float d = 1.0;
    bool hit = false;
    float reach = min(IS_FAR, under ? min(tw, 24.0) : tw + 7.0);
    float shine = 0.0;
    for (int i = 0; i < IS_MAX_STEPS; i++) {
        if (float(i) >= uSteps || t > reach) break;
        d = herd(ro + rd * t);
        if (d < (0.7 * px + 0.0003) * t) {
            hit = true;
            break;
        }
        if (gMat > 0.5 && gMat < 1.5) shine += 0.02 * exp(-14.0 * d);
        t += max(d * 0.92, 0.0015 * t);
    }
    vec3 col = sky;
    float at = 1e4;
    if (hit) {
        at = t;
        vec3 p = ro + rd * t;
        float e = 0.0008 + 0.0006 * t;
        vec3 n = vec3(0.0);
        vec3 glow;
        vec3 alb = paint(t, px, glow);
        for (int i = min(int(uSpawn), 0); i < 4; i++) {
            vec3 k = 0.5773 * (2.0 * vec3((((i + 3) >> 1) & 1), ((i >> 1) & 1), (i & 1)) - 1.0);
            n += k * herd(p + e * k);
        }
        n = normalize(n);
        // Two taps up the light and up the normal: shade and nook.
        float nook = clamp(0.35 + 0.65 * herd(p + n * 0.09) / 0.07, 0.0, 1.0);
        float sh = clamp(0.25 + 3.2 * herd(p + n * 0.02 + key * 0.16) / 0.16, 0.0, 1.0);
        float wet = under || p.y < gSea ? 1.0 : 0.0;
        float dif = max(dot(n, key), 0.0) * sh;
        float back = max(dot(n, sun), 0.0);
        float rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
        vec3 lit = mix(vec3(1.0, 0.80, 0.62), vec3(0.86, 0.84, 1.0), gFly);
        vec3 fill = mix(vec3(0.62, 0.42, 0.66), vec3(0.50, 0.38, 0.85), gFly);
        vec3 edge = mix(vec3(1.0, 0.55, 0.32), tint(gHue + 0.15) * 1.2, gFly);
        if (wet > 0.0) {
            // Caustics: light through the skin above, webbed.
            vec2 c = p.xz * 2.2 + key.xz * p.y;
            float web = abs(sin(c.x + 1.3 * sin(c.y * 1.3 + t0)) + sin(c.y * 1.4 + 1.2 * sin(c.x * 1.2 - 1.1 * t0)));
            lit = mix(vec3(0.62, 1.05, 1.0), vec3(1.2, 1.5, 1.2), exp(-3.0 * web) * smoothstep(0.0, 0.6, n.y) * 1.4);
            fill = vec3(0.22, 0.52, 0.72);
            edge = vec3(0.25, 0.95, 0.95);
        }
        col = alb * (lit * dif * 1.45 + fill * (0.75 + 0.35 * n.y) * (0.35 + 0.65 * nook) + edge * back * 0.35 * nook) + glow;
        col += edge * rim * 0.55 * nook;
        if (!under) {
            float fog = 1.0 - exp(-max(t - 5.0, 0.0) * 0.045 * exp2(-1.2 * space) * (1.0 - 0.4 * uBackLayer));
            col = mix(col, sky, fog);
        }
    }
    col += shine * mix(vec3(1.0, 0.6, 0.25), tint(gHue + 0.35), 0.5) * (0.4 + gOpen);

    // The water off its rims, falling out of the sky.
    if (gFly > 0.02) {
        vec3 a = gLean * (ro - gHero) * vec3(1.0 / 0.80, 1.0, 1.0);
        vec3 b = gLean * rd * vec3(1.0 / 0.80, 1.0, 1.0);
        float A = dot(b.xz, b.xz);
        float B = dot(a.xz, b.xz);
        float disc = B * B - A * (dot(a.xz, a.xz) - 0.98);
        if (disc > 0.0) {
            for (int i = 0; i < 2; i++) {
                float s = (-B + (i == 0 ? sqrt(disc) : -sqrt(disc))) / A;
                if (s < 0.0 || s > at) continue;
                vec3 w = a + b * s;
                float down = -0.04 - w.y;
                if (down < 0.0 || down > 3.2) continue;
                float ang = atan(w.x, w.z);
                float streams = smoothstep(0.35, 0.8, sin(ang * 21.0 + 1.5 * sin(ang * 5.0)));
                float fall = terraNoise(vec2(ang * 60.0 + 200.0, 5.0 * sqrt(down + 0.05) - 5.0 * mod(t0, 512.0 / 5.0 * 0.25)));
                float body = streams * smoothstep(0.25, 0.75, fall) * (1.0 - smoothstep(0.6, 3.2, down)) * gFly;
                col = mix(col, mix(vec3(0.35, 0.85, 1.0), vec3(1.0), fall), 0.6 * body * smoothstep(-0.3, 0.6, fall));
            }
        }
    }

    // The sea, laid over what the walk found.
    float ring = clamp(SND_KICK_ENV, 0.0, 1.0);
    vec3 deep = mix(vec3(0.0, 0.10, 0.28), vec3(0.02, 0.22, 0.40), 0.5 + 0.5 * rd.y);
    if (!under && tw < 40.0 && tw < at) {
        vec3 p = ro + rd * tw;
        vec2 g = ripples(p.xz, tw, ring * (1.0 - gFly));
        vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
        vec3 r = reflect(rd, n);
        r.y = abs(r.y);
        float fres = 0.05 + 0.95 * pow(1.0 - max(dot(n, -rd), 0.0), 4.0);
        float thick = hit ? at - tw : 9.0;
        vec3 shallow = vec3(0.10, 0.78, 0.72);
        vec3 body = hit ? mix(mix(deep * 1.4, shallow, exp(-1.1 * thick)), col, 0.75 * exp(-0.9 * thick)) : deep * 1.4 + shallow * 0.12;
        // Foam where the land goes under, in rings that lap at it.
        float foam = hit ? exp(-7.0 * thick) + 0.5 * smoothstep(0.55, 0.9, sin(24.0 * thick - 2.5 * t0)) * exp(-3.0 * thick) : 0.0;
        vec3 c = mix(body, heavens(normalize(r), sun), clamp(fres, 0.0, 1.0) * 0.85) + vec3(1.0, 0.95, 0.9) * foam * 0.7;
        c = mix(c, sky, 1.0 - exp(-max(tw - 6.0, 0.0) * 0.04));
        col = mix(c, col, smoothstep(6.0, 22.0, ro.y - gSea));
    } else if (under) {
        float s = min(at, tw);
        if (!hit || tw < at) {
            // The skin from beneath: bright straight up, a mirror further out.
            if (tw < 40.0) {
                vec3 p = ro + rd * tw;
                vec2 g = ripples(p.xz, tw, ring);
                float gl = 0.5 + 0.5 * sin(6.0 * (g.x + 1.4 * g.y) + 3.0 * p.x);
                col = mix(vec3(0.02, 0.38, 0.62), mix(vec3(0.35, 0.95, 0.95), vec3(1.0, 0.78, 0.55), smoothstep(0.75, 1.0, gl)), gl * smoothstep(0.0, 0.45, rd.y));
            } else {
                col = deep;
            }
        }
        col = mix(deep * 1.5, col, exp(-0.085 * s));
        // Shafts of light leaning down through it.
        float ray = uv.x * 1.6 + 0.5 * uv.y;
        float shaft = pow(0.5 + 0.5 * sin(ray * 5.0 + 0.5 * t0 + 1.6 * sin(ray * 2.3 - 0.3 * t0)), 3.0);
        col += vec3(0.20, 0.75, 0.75) * shaft * 0.30 * smoothstep(-0.9, 1.0, uv.y);
        float bubbles = terraMotes(uv, t0, vec2(0.02, 0.35), 0.16 + 0.3 * clamp(SND_HAT_ENV * energy, 0.0, 1.0));
        col += vec3(0.6, 1.0, 1.0) * bubbles * 0.45;
    }
    // The line on the glass itself.
    float film = abs(line) / 0.42;
    if (gSea > ro.y - 1.0) col += vec3(0.75, 1.0, 1.0) * (0.55 * exp(-film * 90.0) + 0.12 * exp(-film * 14.0));

    // Life: bubbles of glass that swell, drift and fold.
    if (uLife > 0.0) {
        for (int b = 0; b < 3; b++) {
            if (!growBorn(b)) continue;
            vec3 c = ro + rt * uBirths[2 * b].x + cross(fw, rt) * uBirths[2 * b].y + fw * 2.6;
            float s = terraSphere(ro, rd, c, 0.7 * growBirthScale(uBirths[2 * b], uBirths[2 * b + 1]));
            if (s <= 0.0 || s > at) continue;
            vec3 n = normalize(ro + rd * s - c);
            float rim = pow(1.0 - max(dot(n, -rd), 0.0), 2.5);
            col = mix(col, tint(gHue + 1.5 * rim + 0.4 * n.y), 0.12 + 0.75 * rim);
        }
    }
    float dust = terraMotes(uv, t0, vec2(0.05 + 0.2 * SND_STEREO_PAN, 0.03), 0.18) * (under ? 0.0 : 1.0);
    col += mix(vec3(1.0, 0.8, 0.5), vec3(0.8, 0.9, 1.0), gFly) * dust * (0.12 + 0.4 * clamp(SND_HAT_ENV, 0.0, 1.0)) * 0.6;
    col *= 0.94 + 0.12 * SND_LEVEL;
    col = max(mix(vec3(dot(col, vec3(0.3, 0.55, 0.15))), col, 1.0 + 0.35 * gNeon - 0.35 * gPale), 0.0);
    // Energy is for the reactions: grade() lifts the light with it, and most of that is taken back.
    col /= 1.0 + 0.85 * max(uIntensity - 1.0, 0.0);
    fragColor = vec4(grade(col), 1.0);
}
