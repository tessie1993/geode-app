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

// Opal Domes: a plain of domes, with domes in every gap between them and in every gap between those, that rolls itself up.
//
// Fractal family: Ford spheres, one ball for every fraction of whole complex numbers, set by the size of its denominator.
//
// Over each fraction p/q stands a ball just as wide as 1/|q|^2, and by a small miracle none ever cuts another: they only
// kiss. The verse uses Gauss's whole numbers, which lie in squares; the drop Eisenstein's, which lie in triangles. All
// of it is two folds taken over and over (doFold): back into one tile of the floor, and through a mirror ball. Those
// mirrors see every dome as an endless flat tiled floor, so each dome can be a cage of the same tracery, hollow, with a
// lit pearl in it, and near the point where it stands the tracery grows infinitely fine.
// THE PLAIN is bent by one number, its curvature, without tearing a single kiss: flat, or the back of a small planet,
// or, the other way, a bowl that closes over our heads into the inside of a ball.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the domes fill until they press on each other
//   kick       a ring runs out over the plain, domes rising in it, pearls flaring
//   snare      the tracery opens
//   spectrum   the pearls: lows light the great domes, highs the smallest between them
//   mids       twist the mirrors against each other
//   hats       glint on the tracery
//   pitch      the height of the light
//   build      the plain bends further with every bar, from bowl to planet, and we fly lower
//   drop       squares become triangles and the plain shuts round us: domes on every side, above too
//   section    another key of colour, another heading
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Rise         how far bass and kick lift the domes
//   TEXTURE  Tracery      closed domes with a drawn net .. open cages of fine bars
//   FLOW     Twist        strict and still .. mirrors turned against each other
//   TONE     Glass colour turns the hues, from smoky to clear
//   BUILD    Domes        small apart beads .. great domes pressed together
//   SPACE    Horizon      the back of a little planet .. flat .. the inside of a ball
//
// Complexity (Morph) and Turbulence loosen the tiles, Warp bends the way, Fractal adds folds, Spawn enlarges the pearls,
// Front layer thickens the bars, Back layer brings the sky's rose nearer.
//
// Written from scratch from Ford's and Rieger's spheres; no code was taken from any published shader.

#define DO_TAU 6.2831853
#define DO_STEPS 96
#define DO_FOLDS 9

vec3 gInk[12];
vec3 gCurl;       // the bend: y the curvature of the plain, xz the whirl that gathers it to one point
vec2 gGo;         // how far we have flown
vec3 gEye;
mat2 gHead;
float gTile;      // half a tile
mat2 gTwist;
float gH[2];      // the height every dome is cut at: its width is 1 over this
float gOpen;
float gBar;
float gPearl;
float gRing;
float gRingK;
float gTime;
int gFolds;
// what doMap() met
float gPart;      // 0 cage, 1 pearl
float gScale;     // how many times magnified
float gDepth;     // how many mirrors deep
vec2 gTileAt;
float gNet;

vec3 doInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** Into one tile of the floor: squares (0) or triangles (1), by mirrors, so nothing tears. */
vec2 doTile(vec2 q, int kind) {
    if (kind == 0) return abs(mod(q + gTile, 2.0 * gTile) - gTile);
    float a = 2.0 * gTile;
    q = abs(vec2(mod(q.x + 0.5 * a, a) - 0.5 * a, mod(q.y + 0.8660254 * a, 1.7320508 * a) - 0.8660254 * a));
    float over = max(dot(q, vec2(0.5, 0.8660254)) - 0.5 * a, 0.0);
    return abs(q - 2.0 * over * vec2(0.5, 0.8660254));
}

/** Tile, mirror ball, tile, mirror ball, until the point lies outside the ball. s: how much larger it has become. */
vec3 doFold(vec3 p, int kind, out float s, out float deep, out float trap) {
    s = 1.0;
    deep = 0.0;
    trap = 1.0;
    for (int i = 0; i < DO_FOLDS; i++) {
        if (i >= gFolds) break;
        p.xz = doTile(p.xz, kind);
        float r2 = dot(p, p);
        trap = min(trap, r2);
        if (r2 >= 1.0) break;
        r2 = max(r2, 1e-6);
        p /= r2;
        s /= r2;
        p.xz = gTwist * p.xz;
        deep += 1.0;
    }
    return p;
}

/**
 * The bend: carries the flat plain to a ball and back, keeping every ball a ball. Laid flat it still gathers the plain:
 * all that lies far off is drawn into one point ahead, so that no two domes in sight are of one size. s: how much it magnifies.
 */
vec3 doBend(vec3 p, out float s) {
    float r2 = dot(p, p);
    float k = max(1.0 - 2.0 * dot(gCurl, p) + dot(gCurl, gCurl) * r2, 1e-3);
    s = 1.0 / k;
    return (p - gCurl * r2) * s;
}

float doMap(vec3 world) {
    float bend;
    vec3 p = doBend(world, bend);
    float away = length(p.xz);
    // The wave is born a little way off, so that no dome swells over the eye.
    float ring = gRingK * exp(-1.4 * (away - gRing) * (away - gRing)) * smoothstep(1.2, 3.0, away);
    p.xz = gHead * p.xz + gGo;
    float best = 1e3;
    for (int kind = 0; kind < 2; kind++) {
        if (gH[kind] > 7.5) continue;
        float s, deep, trap;
        vec3 q = doFold(p, kind, s, deep, trap);
        float h = gH[kind] / (1.0 + 0.30 * ring);
        // Two domes can be near: the one this fold opened into a floor, and the one standing on the tile's corner.
        float y = q.y;
        vec2 at = q.xz;
        float inv = 1.0;
        float r2 = max(dot(q, q), 1e-6);
        float foot = q.y / r2;
        if (deep < 0.5 || foot * 1.0 > y) { y = foot; at = doTile(q.xz / r2, kind); inv = r2; }
        // In the dome's own space: the floor at h is its skin, and higher is deeper inside.
        float to = (h - y) * inv;
        vec2 c = kind == 0 ? vec2(gTile) : vec2(gTile, 0.57735 * gTile);
        float net;
        if (kind == 0) net = min(min(gTile - at.x, gTile - at.y), abs(length(at) - 0.62 * gTile));
        else net = min(abs(length(at - c) - 0.42 * gTile), min(at.y, abs(length(at) - 0.60 * gTile)));
        float bar = gBar * gTile;
        float cage = max(max(h - y, y - h - 0.10), (net - bar) * gOpen + (1.0 - gOpen) * -1.0);
        float pearl = h * gPearl - y;
        float d = min(cage, pearl) * inv;
        d /= s;
        if (d < best) {
            best = d;
            gPart = cage < pearl ? 0.0 : 1.0;
            gScale = s / inv;
            gDepth = deep;
            gTileAt = at;
            gNet = net / gTile;
        }
    }
    // The floor under them all.
    float ground = max(p.y - 0.004, 0.0);
    if (ground < best) { best = ground; gPart = 2.0; }
    return max(best / bend * 0.80, 0.42 - length(world - gEye));
}

/** The sky: the same mirrors, a level cut through them, in rose windows over marbled dark. */
vec3 doSky(vec3 d, float rough) {
    vec3 w = d * 1.7;
    for (int i = 0; i < 3; i++) w += 0.5 * sin(w.yzx * (1.5 + 0.4 * float(i)) + vec3(0.0, 1.9, 4.0) + (i == 1 ? -0.12 : 0.16) * gTime);
    float v = 1.1 * w.x + 0.9 * w.y - 0.6 * w.z;
    float e = mix(fract(v), 0.5 + 0.5 * sin(DO_TAU * v), rough);
    float n = floor(v);
    float px = max(clamp(fwidth(v) * 1.2, 0.02, 0.5), rough);
    vec3 c = doInk(0.55 + 0.05 * n) * (0.04 + 0.36 * e * e);
    c += doInk(0.12 + 0.05 * n) * 0.5 * smoothstep(1.0 - 2.0 * px - 0.04, 1.0 - 0.3 * px, e) * smoothstep(0.5, 0.2, px);
    if (rough > 0.5) return c;
    vec2 q = d.xz / (0.45 + abs(d.y)) * 1.5 * (1.0 - 0.4 * uBackLayer) + 0.06 * (w.xz - 1.7 * d.xz);
    float s, deep, trap;
    vec3 f = doFold(vec3(q.x, 0.13, q.y), gH[1] < gH[0] ? 1 : 0, s, deep, trap);
    float wide = clamp(fwidth(q.x) + fwidth(q.y), 0.0, 0.2) * s;
    float l = min(abs(f.y - 1.0) / 1.6, abs(length(f.xz) - 0.5));
    float on = smoothstep(0.05 + wide, 0.3 * wide, l) * smoothstep(0.5, 0.1, wide);
    c = mix(c * (0.55 + 0.45 * smoothstep(0.9, 1.6, f.y)), doInk(0.18 + 0.13 * deep) * 0.75, on * 0.8);
    // The hollow of every rose is filled with the whole lace again, finer, in another ink.
    float heart = smoothstep(1.05, 1.5, f.y);
    if (heart > 0.0) {
        q = q.yx * 1.7 + 0.31;
        float s2, deep2, trap2;
        vec3 g = doFold(vec3(q.x, 0.13, q.y), gH[1] < gH[0] ? 1 : 0, s2, deep2, trap2);
        wide = clamp(wide / s * 1.7, 0.0, 0.3) * s2;
        l = min(abs(g.y - 1.0) / 1.6, abs(length(g.xz) - 0.5));
        on = smoothstep(0.05 + wide, 0.3 * wide, l) * smoothstep(0.5, 0.1, wide);
        c = mix(c, doInk(0.52 + 0.13 * deep + 0.13 * deep2) * mix(0.10, 0.65, on), heart);
    }
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float barsIn = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.4 * climb);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    gTime = clock.x + 0.6 * clock.y;

    float tone = 0.62 * (k3 - 0.5) + 0.72 + 0.16 * sect + 0.05 * climb + 0.006 * clock.y + 0.08 * SND_CHORD_HUE;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.17 * sin(DO_TAU * x) + 0.44 * smoothstep(0.30, 0.45, x) * smoothstep(0.82, 0.66, x);
        vec3 c = 0.5 + 0.5 * cos(DO_TAU * (vec3(0.0, 0.32, 0.65) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    float pulse = 2.0 * k0;
    gFolds = 7 + int(2.0 * clamp(uFractal, 0.0, 1.0) + 0.5);
    float loose = 0.10 * neonChaos() + 0.12 * neonForm();
    gTile = 0.5 * (1.0 + loose + 0.10 * max(k2 - 0.5, 0.0) + 0.03 * sin(DO_TAU * 76.0 / 600.0 * barsIn));
    float a = 1.5 * (k2 - 0.40) * (0.65 + 0.35 * sin(0.33 * gTime + DO_TAU * 57.0 / 600.0 * barsIn)) + 0.10 * mids * k2;
    gTwist = mat2(cos(a), -sin(a), sin(a), cos(a));
    float h = 1.0 / (mix(0.62, 1.12, k4) * (1.0 + 0.13 * pulse * (bass - 0.35)));
    gH[0] = h / max(smoothstep(0.85, 0.15, drop), 0.02);
    gH[1] = h * 0.95 / max(smoothstep(0.10, 0.80, drop), 0.02);
    gOpen = 1.0;
    gBar = mix(mix(1.1, 0.26, smoothstep(0.0, 0.5, k1)), 0.05, smoothstep(0.5, 1.0, k1)) * (1.0 + 0.8 * uFrontLayer) * (1.0 - 0.35 * snare);
    gPearl = 1.42 - 0.18 * clamp(uSpawn, 0.0, 1.0);
    gRing = 9.0 * (1.0 - kick);
    gRingK = pulse * smoothstep(0.02, 0.3, kick);
    // Curvature: over the bars from a shallow bowl to a little planet; the drop shuts the bowl.
    float curl = 0.70 * (k5 - 0.5) + 0.12 * sin(DO_TAU * 67.0 / 600.0 * barsIn + 0.8) * (1.0 - tight) + 0.13 * tight;
    curl = mix(curl, 0.26 + 0.30 * (k5 - 0.5), drop);
    float eddy = 0.33 + 0.07 * sin(0.29 * clock.x);
    float where_ = 0.55 * sin(0.37 * clock.x + 0.9 + 2.0 * sect) + 1.3 * (k2 - 0.5);
    gCurl = vec3(eddy * sin(where_), curl, eddy * cos(where_));

    float way = 0.35 * sin(0.21 * clock.x) + 0.8 * sect + 0.25 * clamp(uCamPos.x, -1.5, 1.5);
    gHead = mat2(cos(way), -sin(way), sin(way), cos(way));
    float gone = 0.42 * clock.x + 0.22 * clock.y;
    gGo = vec2(0.31 + 0.5 * sin(0.17 * gone) + 0.10 * neonFlow() * sin(0.9 * gone), gone);
    float high_ = mix(1.55 + 0.45 * sin(0.42 * clock.x + 1.2), 1.12, tight);
    high_ = mix(high_, 1.55, drop) * (1.0 - 0.2 * uCamDolly);
    vec3 ro = vec3(0.0, high_, 0.0);
    gEye = ro;
    float tilt = mix(-0.56 - 0.12 * sin(0.35 * clock.x), -0.62, tight);
    tilt = mix(tilt, -0.10 + 0.22 * sin(0.5 * clock.y), drop);
    float turn = 0.30 * sin(0.27 * clock.x + 2.0) + 0.5 * drop * sin(0.4 * clock.y);
    vec3 fw = vec3(sin(turn) * cos(tilt), sin(tilt), cos(turn) * cos(tilt));
    float bank = 0.22 * sin(0.31 * clock.x);
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.0), fw));
    vec3 up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.92, 0.62, drop) * mix(0.8, 1.0, narrow);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.3 / (uResolution.y * max(focal, 0.2));
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.75 * rt + (0.35 + 0.9 * high) * vec3(0.0, 1.0, 0.0) - 0.25 * fw);

    float t = 0.05;
    bool hit = false;
    int tap = 0;
    int used = 0;
    vec3 n = vec3(0.0);
    float part = 0.0, scale = 1.0, deep = 0.0, net = 0.0;
    vec2 tile = vec2(0.0);
    vec3 glow = vec3(0.0);
    int most = int(clamp(uSteps * 0.92, 40.0, float(DO_STEPS)));
    for (int i = min(int(uLife), 0); i < DO_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = doMap(ro + rd * t + o * max(0.7 * px * t, 0.0006));
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        if (gPart > 0.5 && gPart < 1.5) {
            float lamp = sndSpectrum(clamp(0.05 + 0.10 * log2(max(gScale, 1.0)), 0.02, 0.9)) * live;
            glow += doInk(0.10 + 0.13 * gDepth) * (0.2 + 1.6 * lamp) * 0.016 / (0.04 + d * gScale) * min(d * 6.0, 1.0) * exp(-0.12 * t);
        }
        if (d < px * t) { hit = true; part = gPart; scale = gScale; deep = gDepth; net = gNet; tile = gTileAt; continue; }
        if (i >= most || t > 26.0) break;
        t += d;
    }
    vec3 look = rd;
    if (hit) {
        n = normalize(n + 1e-6);
        look = reflect(rd, n);
    }
    vec3 col = doSky(look, hit ? 1.0 : 0.0);
    if (hit) {
        vec3 p = ro + rd * t;
        float bend;
        vec3 q = doBend(p, bend);
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - c1, 4.0);
        float lit = max(dot(n, key), 0.0);
        float ao = clamp(1.3 - float(used) / 60.0, 0.15, 1.0);
        float lamp = sndSpectrum(clamp(0.05 + 0.10 * log2(max(scale, 1.0)), 0.02, 0.9)) * live;
        float fine = px * t * scale * bend;
        float seen = smoothstep(0.35, 0.05, fine);
        float away = length(q.xz);
        float ring = gRingK * exp(-1.4 * (away - gRing) * (away - gRing));
        float rank = 0.075 * log2(max(scale, 0.05));
        vec3 own = doInk(0.05 + 0.9 * rank + 0.10 * c1);
        vec3 c;
        if (part < 0.5) {
            c = own * (0.07 + 0.75 * lit + 0.12 * (0.5 + 0.5 * n.y)) + col * (0.25 + 0.9 * fr);
            // Threads of light down the middle of every bar.
            float mid_ = smoothstep(0.35, 0.0, net / max(gBar, 0.03));
            c += doInk(0.45 + rank) * mid_ * seen * (0.25 + 0.7 * hat + 0.5 * lamp) * min(0.25 + 1.5 * k1, 1.0);
            // And the net again, finer, chased into the skin.
            vec2 sm = abs(fract(tile / gTile * mix(1.0, 5.0, k1)) - 0.5);
            float chase = smoothstep(0.10 + 5.0 * fine, 0.02, abs(length(sm) - 0.36)) * smoothstep(0.10, 0.02, fine);
            c = mix(c, doInk(0.62 + rank) * (0.25 + 0.8 * lit), chase * 0.7 * smoothstep(0.1, 0.7, k1));
            c += mix(own, vec3(1.0, 0.96, 0.9), 0.5) * pow(max(dot(look, key), 0.0), 30.0) * (0.8 + hat);
        } else if (part < 1.5) {
            // The pearl: a star of open bands, never a ring, and its own light.
            float r = abs(fract(3.2 * (tile.x * tile.x - tile.y * tile.y) / (gTile * gTile) - 0.15 * gTime) - 0.5) * 2.0;
            vec3 fire = doInk(0.36 + rank + 0.12 * r * seen);
            c = fire * (0.18 + 0.35 * lit + 1.2 * lamp) + col * 0.5 * fr;
            c = mix(c, doInk(0.60 + 0.13 * deep) * (0.3 + 0.5 * lamp), smoothstep(0.6, 0.9, r) * seen * min(2.0 * k1, 1.0) * 0.7);
            c += vec3(1.0, 0.95, 0.88) * pow(max(dot(look, key), 0.0), 40.0) * 0.6;
        } else {
            c = doInk(0.62 + 0.3 * log2(max(scale, 1.0)) * 0.1) * 0.10;
        }
        c += own * ring * 0.55;
        c *= ao * mix(0.7, 1.0, seen);
        float mist = 1.0 - exp(-0.030 * t * t * (1.0 - 0.55 * drop));
        vec3 air = doInk(0.55 + 0.1 * rd.y) * 0.14;
        col = mix(c, air, clamp(mist, 0.0, 0.92));
    }
    // The point where the whole far plain is gathered burns, a star of as many rays as there are roads into it.
    vec3 hub = gCurl / dot(gCurl, gCurl) - ro;
    float hubT = length(hub);
    hub /= hubT;
    float off = length(cross(hub, rd)) + (dot(hub, rd) < 0.0 ? 2.0 : 0.0);
    if (t > hubT * 0.82) {
        vec3 side = normalize(cross(hub, vec3(0.0, 1.0, 0.1)));
        float round_ = atan(dot(rd, cross(hub, side)), dot(rd, side));
        float rays = 0.5 + 0.5 * cos(round_ * 12.0 + 0.4 * gTime) * cos(round_ * 5.0 - 0.3 * gTime);
        // No dark hole in the middle: where the domes are too small to see they are light.
        col = mix(col, doInk(0.40 + 0.5 * off) * (0.35 + 0.35 * rays), hit ? smoothstep(0.10, 0.02, off) : smoothstep(0.30, 0.10, off));
        float size = 0.030 * (1.0 + 0.6 * k0 * kick + 0.5 * bass);
        float star = size * size / (off * off * (0.6 + 1.6 * rays) + size * size * 0.4);
        col = mix(col, doInk(0.38), clamp(star, 0.0, 1.0) * 0.6) + mix(doInk(0.38), vec3(1.0, 0.92, 0.8), clamp(star * 0.5, 0.0, 0.8)) * star * 0.55;
    }
    col += glow * 0.30;
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.75 * neonGlow()), 1.0);
}
