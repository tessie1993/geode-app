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

// Prism Rain: rain that splits in four, and in four again, and never quite reaches the water.
//
// Fractal family: a tree that branches for ever in hyperbolic space, the half space over a plane.
//
// THE RAIN runs down threads of light. Half way to the water each thread parts in four, half way again each of those
// does, so there is a whole forest at every height and the drops are always half as big as they were. That is the
// shape of hyperbolic space, and the water is its edge at infinity.
// THE WATER can bend: the same space may be drawn as a ball instead of over a plane, with everything between the two.
// At the drop it closes round us and we are inside one great drop: its bows cross, its caustics cover the walls, light
// goes from wall to wall, and the small drops in it carry the same picture.
// THE SKY has rainbows as they are, by Airy's integral, with the fine bows inside the first; and curtains of light
// that end in cusps, with the same fringes. The drops are clear and turn the sky upside down.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         bends the water up, swells the drops
//   kick         a ring runs out over the water and a flash of light climbs every thread
//   snare        parts every thread in two
//   mids         wind the threads as they branch, stir the sky
//   notes        light the threads, each its own note
//   pitch        opens the rainbows wider
//   hats         sharpen the fringes, glint on the drops
//   bars         the rain falls, half the way to the water in two bars
//   build        a stage to every bar: one more rainbow, more curtains, and caustics that fold harder into cusps
//   drop         the water closes round us: we are inside one great drop, and its walls carry all the light
//   section      the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Swell         how far bass, kick and snare move it
//   TEXTURE  Fringes       one plain bow, bare water .. bows in bows, rings in rings
//   FLOW     Winding       straight threads, round bows .. threads and light that wind
//   TONE     Light         silver rain in a night sky .. every drop its own bright colour
//   BUILD    Drops         thin threads, fine drops .. many fat drops, strong caustics
//   SPACE    Curvature     flat water, bows in one middle .. a bowl round us, bows that cross
//
// Morph bends the water, Spawn plants more rain, Fractal adds fringes, Front and Back layer size drops and sky, Warp stirs, Turbulence shakes the threads, Speed runs the clocks, Detail is how closely the
// rain is followed. Written from scratch; no code was taken from any published shader.

#define PR_TAU 6.2831853
#define PR_INKS 12
#define PR_STEPS 112
#define PR_MANY 1.5

vec3 gInk[PR_INKS + 1];
float gFall;      // how far the rain has come, in halvings of its height
float gBend_;     // one over the width of the ball: 0 is a plane
float gShake;
float gSplit;
float gFat;
float gThread;
float gSpread;
float gWide;      // from one place to the next
float gFour;      // 0 parts in two, 1 in four
vec2 gTurn;
float gTide;
float gStir;
float gFine;
float gFoot;      // a pixel, in the world, where we are
float gLast;      // which of the four the last parting gave
float gSee;       // 0 where the forest is too fine to be seen

// what the forest last found
float gHigh;      // how many halvings down
float gScale;     // how much the bent space is drawn out here
float gBall;
float gCord;
vec2 gCell;
float gDrop;      // which drop
float gNear = 1.0; // drops shrink away from the eye
float gFar = 1.0;  // and are lost in the distance
bool gInside = false;  // looking out through a drop: no more drops
float gDip;       // how steeply the ray climbs
float gFull;      // how much of the ground has its rain

// the light
vec3 gAxis;       // where the sun's shadow falls: the middle of the first bow
float gWideBow;
float gBows;      // how many
float gCross;     // how far their middles lie apart
float gVeils;     // how many curtains
float gLace;      // caustics
float gFold;      // how sharply they fold
float gInner;     // 1 inside the great drop
float gHats;
float gWarp;      // how far the light itself winds
float gPx;
float gArm;       // how far the open bows have turned
float gPale;      // how much weaker each next bow is

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float hash2(vec2 p) { p = fract(p * vec2(0.1031, 0.1130)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.0); }

vec3 ink(float t) {
    t = fract(t) * float(PR_INKS);
    int i = int(t);
    return mix(gInk[i], gInk[i + 1], t - float(i));
}

/** Airy's function squared, close enough: a bright bow at 0, fringes below it, dark above. */
vec3 airy2(vec3 x) {
    vec3 a = abs(x);
    vec3 z = 0.6667 * a * sqrt(a);
    vec3 below = 0.5642 * sin(z + 0.7854) / sqrt(sqrt(a + 1.6 * exp(-a)));
    vec3 above = 0.355 * exp(-z - 0.35 * a);
    vec3 v = mix(below, above, step(0.0, x));
    return 3.4 * v * v;
}

/** From the ball, or the bowl, back to the half space over a plane. */
vec3 unbend(vec3 p) {
    float r2 = dot(p, p);
    gScale = 1.0 / max(1.0 - 2.0 * gBend_ * p.y + gBend_ * gBend_ * r2, 1e-4);
    return gScale * vec3(p.x, p.y - gBend_ * r2, p.z);
}

vec2 sway(vec2 q) { return 0.10 * sin(q.yx * 1.1 + vec2(0.0, 1.7)) + gShake * 0.12 * sin(q.yx * 3.1 + vec2(3.0, -2.0) * gTide); }

/** Down the tree of threads from q, from halving `from` to l: every halving it parts in four, on an arc. s is how far apart. */
vec2 part(vec2 q, float from, float l, inout float s, inout float sig) {
    for (int i = 0; i < 8; i++) {
        float on = l - from;
        if (on <= 0.0 || from > 7.5) break;
        on = min(on, 1.0);
        float way = on * on * (3.0 - 2.0 * on);
        q = vec2(q.x * gTurn.x - q.y * gTurn.y, q.x * gTurn.y + q.y * gTurn.x);
        if (way > 0.5) {
            gLast = (q.x > 0.0 ? 1.0 : 0.0) + (q.y > 0.0 ? 2.0 : 0.0);
            sig = sig * 2.0 + (q.x > 0.0 ? 1.0 : 0.0) + (q.y > 0.0 ? 1.7 : 0.0);
        }
        q = abs(q) - s * way * vec2(1.0, gFour);
        s *= 0.5;
        from += 1.0;
    }
    return q;
}

/** The forest: how far to a thread or a drop. */
float forest(vec3 p) {
    vec3 f = unbend(p);
    float y = max(f.y, 1e-5);
    gSee = smoothstep(20.0 + 10.0 * gInner, 54.0 + 14.0 * gInner, y / (gScale * gFoot)) * gFar;
    float l = -log2(y);
    vec2 q = f.xz + 0.5 * gWide;
    q += sway(q);
    vec2 cell = floor(q / gWide);
    q -= (cell + 0.5) * gWide;
    gHigh = l;
    gBall = 1e3;
    gCord = 1e3;
    float grain = hash2(cell + 5.0);
    bool hero = dot(cell, cell) < 0.5;
    // Not every place has its rain.
    float edge = 0.5 * gWide - max(abs(q.x), abs(q.y)) + 0.12;
    float here = hero ? 1.0 : smoothstep(gFull, gFull - 0.12, grain);
    gSee *= here;
    if (here <= 0.0) return max(edge, 0.15) / gScale;
    if (gSee <= 0.0) return max(0.5 * y, 0.02) / gScale;
    float g = PR_MANY * l - gFall + grain, j = floor(g + 0.5);
    float lj = (j + gFall - grain) / PR_MANY, yj = exp2(-lj);
    // The thread beside us and the one the nearest drop hangs on are the same but for the last halvings.
    float sig = 0.0, s = 0.25 * gWide * gSpread, same = max(floor(min(l, lj)), 0.0);
    q = part(q, 0.0, same, s, sig);
    float s0 = s, sig0 = sig, last0 = gLast;
    vec2 a = part(q, same, l, s, sig);
    a.x = abs(a.x) - 0.05 * y * gSplit;
    float h = length(a);
    gCell = cell + 0.13 * sig;
    gCord = h / gScale;
    float v = y - yj;
    float big = fract(j * 0.618 + 0.37 * grain);
    // A drop runs thin where its thread parts, and gathers again below: no twins.
    float u = lj > 0.0 ? fract(lj) : 0.6;
    float whole = 1.0 - smoothstep(0.0, 0.10, u) * smoothstep(0.62, 0.42, u);
    float r = gSee * gNear * yj * whole * min(gFat * (0.25 + 0.40 * gInner + 1.1 * big * big) * (1.0 + 1.8 * gInner), 0.185);
    // Never wider than the gap to the next one.
    if (lj > 0.0) r = min(r, 0.21 * gWide * gSpread * gFour * exp2(-floor(lj)) * u * u * (3.0 - 2.0 * u));
    v *= v > 0.0 ? 0.72 : 1.0;
    // Too far above or below the drop to touch it: no need to look for its thread.
    float cord = h - gSee * gThread * y, ball = abs(v) - r;
    if (gInside) ball = 1e3;
    else if (ball < max(cord, 0.03 * y)) {
        s = s0; sig = sig0; gLast = last0;
        float far_ = length(part(q, same, lj, s, sig));
        // Of those that part, one keeps most of the water and the one across from it goes dry.
        float own = lj > 0.5 ? abs(gLast - floor(4.0 * fract(0.618 * j + grain))) : 0.0;
        float share = own < 0.5 ? 1.0 : own > 2.5 ? 0.0 : 0.42;
        ball = share < 0.2 ? 1e3 : length(vec2(far_, v)) - r * share;
    }
    gBall = ball / gScale;
    gDrop = sig + 3.7 * j + 0.3 * grain;
    // Drops hang in layers. A level ray stays in its own for long; a steep one soon meets the next.
    float slab = clamp((0.5 - abs(g - j)) * 0.46, 0.17, 0.23) * y / clamp(abs(gDip) + 2.5 * gBend_, 0.25, 1.0);
    return min(min(min(gBall, slab / gScale), cord / gScale), max(edge, 0.12) / gScale);
}

/** How far along a ray the water is. */
float sea(vec3 o, vec3 d) {
    float a = gBend_, b = gBend_ * dot(o, d) - 0.5 * d.y, c = gBend_ * dot(o, o) - o.y;
    float h = b * b - a * c;
    if (h < 0.0) return 1e5;
    h = sqrt(h);
    // c is below 0 on the dry side; the root that lies ahead.
    float t = b > 0.0 ? -c / (b + h) : (h - b) / (abs(a) < 1e-5 ? 1e-5 : a);
    return t < 0.0 ? 1e5 : t;
}

/** The one liquid: warp fed by warp, in bands. */
vec3 tide(vec2 q, float hue) {
    vec2 w = q;
    for (int i = 0; i < 3; i++) w += gStir * sin(w.yx * 1.6 + vec2(0.0, 2.1) * float(i) + vec2(1.0, -1.0) * gTide * (0.6 + 0.3 * float(i)));
    float s = 0.9 * w.y + 0.5 * w.x + 0.3 * sin(w.x * 1.4 + w.y) - 0.35 * gTide;
    float e = abs(fract(s) - 0.5) * 2.0, id = floor(s);
    return ink(hue + 0.06 * sin(2.4 * id) + 0.03 * w.x) * (0.02 + 0.15 * (1.0 - e) * (1.0 - e)) + ink(hue + 0.13 + 0.05 * sin(1.7 * id)) * 0.42 * smoothstep(0.86, 0.99, e);
}

/** Caustics: light through a rippled skin. It is brightest where the map it makes folds over, and fringed there. */
vec3 lace(vec2 x) {
    vec2 q = x, g = vec2(0.0);
    vec3 H = vec3(0.0);
    for (int i = 0; i < 3; i++) {
        g = vec2(0.0);
        H = vec3(0.0);
        for (int j = 0; j < 5; j++) {
            float a = 1.31 * float(j) + 0.4, k = 1.7 + 0.85 * float(j);
            vec2 e = vec2(cos(a), sin(a));
            float w = k * dot(e, q) + gTide * (0.5 + 0.22 * float(j)) * (j % 2 == 0 ? 1.0 : -1.0) + 2.6 * float(j) + 0.8;
            g += e * sin(w) / sqrt(k);
            H += vec3(e.x * e.x, e.y * e.y, e.x * e.y) * cos(w) * sqrt(k);
        }
        if (i < 2) q = x + gFold * g;
    }
    float det = (1.0 + gFold * H.x) * (1.0 + gFold * H.y) - gFold * gFold * H.z * H.z;
    vec3 a = det * vec3(7.0, 7.8, 8.6) * (0.6 + 0.8 * gFine);
    vec3 c = airy2(-a) * exp(-0.16 * abs(a)) * ink(0.10 * q.x + 0.07 * q.y + 0.1) * (1.0 - 0.6 * gInner);
    // Where light comes to a point it draws a star of four cusps, with stars inside it.
    if (gInner > 0.0) for (int l = 0; l < 2; l++) {
        float fl = float(l), size = 1.25 + 1.05 * fl;
        vec2 u = q * size + vec2(0.37, 0.61) * fl + 0.12 * gTide * vec2(1.0, -0.6);
        vec2 cell = floor(u);
        float h = hash2(cell + 3.0 + 11.0 * fl);
        u = turn(6.2831853 * h + (h - 0.5) * gTide) * (u - cell - 0.5);
        u = max(abs(u), 0.008);
        vec2 u3 = pow(u, vec2(0.33333));
        float F = pow(dot(u3 * u3, vec2(1.0)), 1.5);
        float dist = (F - 0.30 - 0.18 * fract(h * 7.3)) / max(length(pow(F, 0.33333) / u3), 1.0);
        vec3 e = dist * vec3(62.0, 68.0, 74.0) * (0.6 + 0.8 * gFine) / (1.0 + 0.4 * fl);
        c += gInner * airy2(e) * exp(-0.10 * abs(e)) * (0.12 + 0.88 * ink(0.3 * h + 0.2 * fl + 0.12 * q.x)) * (0.80 - 0.3 * fl);
    }
    return c;
}

/** All the light there is, in direction d: rainbows, each colour with its own radius, curtains and caustics. */
vec3 heaven(vec3 d) {
    d = normalize(d + gWarp * sin(3.7 * d.yzx + vec3(0.7, -0.5, 0.6) * gTide + vec3(0.0, 2.0, 4.0)));
    float up_ = dot(d, gAxis);
    vec3 s1 = normalize(cross(vec3(0.0, 1.0, 0.0), gAxis)), s2 = cross(gAxis, s1);
    vec2 flat_ = vec2(dot(d, s1), dot(d, s2));
    vec2 q = vec2(atan(d.z, abs(d.x) + 0.25), d.y) * vec2(1.6, 2.2);
    vec3 sky = tide(q + vec2(0.0, 0.3 * gTide), 0.62) * 0.9;
    // Curtains: folds of light that meet in cusps.
    for (int l = 0; l < 4; l++) {
        float on = clamp(gVeils - float(l), 0.0, 1.0);
        if (on <= 0.0) break;
        float a = atan(d.z, d.x) * (1.43 + 0.80 * float(l)) + 0.5 * sin(1.7 * d.y + 0.6 * gTide + 2.0 * float(l)) + 0.13 * gTide * (l % 2 == 0 ? 1.0 : -1.0);
        float id = floor(a), x = fract(a) - 0.5;
        float h = d.y + 0.12 - 0.22 * fract(id * 0.618 + 0.3 * float(l));
        float open_ = h > 0.0 ? 0.42 * pow(h, 1.5) * (1.0 + 0.4 * sin(id * 2.0 + gTide)) : 0.0;
        vec3 e = (abs(x) - open_) * vec3(24.0, 26.5, 29.0) * (0.5 + gFine);
        sky += on * airy2(e) * ink(0.12 * fract(id * 0.381) + 0.18 * float(l) + 0.2 * d.y) * 0.95 * smoothstep(0.0, 0.12, h) * exp(-1.9 * max(h, 0.0)) * smoothstep(0.5, 0.36, abs(x)) * (l == 0 ? 1.0 : 0.6);
    }
    if (gLace > 0.0) sky += gLace * lace(flat_ * ((3.4 + 1.2 * gInner) / (1.15 + up_))) * smoothstep(-0.95, -0.3, up_);
    for (int b = 0; b < 7; b++) {
        float fb = float(b), on = clamp(gBows - fb, 0.0, 1.0);
        if (on <= 0.0) break;
        // Every bow after the first may stand round an axis of its own, so that they cross.
        float turn_ = 2.4 * fb + 0.15 * gTide;
        vec3 mid = normalize(gAxis + (b == 0 ? 0.0 : gCross) * (cos(turn_) * s1 + sin(turn_) * s2));
        float th = acos(clamp(dot(d, mid), -1.0, 1.0));
        if (gInner > 0.0) {
            // Inside the drop no bow closes: each winds outward as it goes round, and fades before its ends could meet.
            vec3 v = d - mid;
            float round_ = atan(dot(v, s2), dot(v, s1)) - 1.9 * fb - gArm;
            round_ = mod(round_ + 3.1415927, PR_TAU) - 3.1415927;
            th += 0.13 * round_ * smoothstep(0.15, 1.0, gInner);
            on *= mix(1.0, 1.25 * smoothstep(3.1, 1.3, abs(round_)), smoothstep(0.0, 0.15, gInner));
        }
        float s = b == 1 || b == 4 ? -1.0 : 1.0;     // some have their colours the other way round
        vec3 at = vec3(gWideBow + 0.27 * fb) + s * vec3(0.042, 0.0, -0.042);
        float fine = (0.6 + 0.8 * gFine) / (1.0 + 0.15 * fb), blur = 40.0 * fine * gPx;
        vec3 x = s * (th - at) * vec3(34.0, 37.0, 40.0) * fine;
        sky += on * airy2(x) * exp(-(0.27 - 0.22 * gFine + 0.7 * blur * blur) * abs(x)) * vec3(1.0, 0.85, 1.0) * (1.5 / (1.0 + gPale * fb)) * (0.75 + 0.5 * gHats);
    }
    float th0 = acos(clamp(up_, -1.0, 1.0));
    sky += ink(0.12) * 0.28 * exp(-3.0 * th0 * th0);
    // So many bows on top of each other would add up to milk: keep what stands out.
    return mix(sky, sky * (0.13 + sky) * 1.35 / (0.55 + dot(sky, vec3(0.3333))), gInner);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float hats = max(neonSparkle(), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP;
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + phase;

    float tone = 0.5 * (k3 - 0.5) + neonKeyTurn() + 0.21 * SND_SECTION_GLIDE + 0.035 * bars + 0.22 * drop;
    for (int i = 0; i <= PR_INKS; i++) {
        float t = float(i) / float(PR_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(PR_TAU * (vec3(0.60, 0.92, 0.22) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), t);
    }
    float vivid = 0.25 + 1.5 * k3;
    gTide = 0.30 * uSoundTimeSped.y;
    gStir = 0.25 + 0.5 * k2 + 0.10 * mids + 0.4 * neonFlow();
    gFall = 1.0 * (bars - 0.10 * sin(PR_TAU * phase)) + 0.05 * uSoundTimeSped.x;
    gShake = neonChaos();
    gSplit = 2.0 * k0 * snare;
    gFat = (0.08 + 0.20 * k4) * (1.0 + 0.4 * uFrontLayer) * (1.0 + 0.9 * k0 * (bass - 0.5));
    gThread = 0.005 + 0.014 * k4;
    gWide = mix(2.6, 1.75, drop);
    gFull = mix(0.62, 0.42 + 1.2 * (k4 - 0.5), max(drop, held)) + 0.5 * uSpawn;
    gFine = min(k1 + 0.4 * uFractal, 1.2);
    gSpread = 0.95 + 0.20 * sin(0.5 * bars) + 0.3 * drop + 0.4 * (k4 - 0.5);
    gFour = clamp(0.72 + 0.40 * sin(0.37 * bars + 1.0) + 0.5 * drop, 0.45, 1.0);
    { float a = 0.35 + 1.5 * (k2 - 0.5) + 0.35 * sin(0.33 * bars) + 0.12 * mids + 0.9 * drop; gTurn = vec2(cos(a), sin(a)); }
    // The water, from a plane to a ball.
    float round_ = 0.012 + 0.05 * k0 * (bass - 0.4) + 0.012 * sin(0.45 * bars) + (k5 < 0.5 ? 0.06 * (k5 - 0.5) : 0.8 * (k5 - 0.5) * (k5 - 0.5) * 2.0) + 0.12 * neonForm();
    round_ = mix(round_, 0.010 + 0.003 * climb + 0.04 * k0 * (bass - 0.5) + 0.12 * max(k5 - 0.5, 0.0), held);
    round_ = mix(round_, 0.44 + 0.05 * sin(0.8 * bars) + 0.06 * k0 * (bass - 0.5) + 0.10 * (k5 - 0.5), smoothstep(0.0, 1.0, drop));
    gBend_ = clamp(round_, 0.0005, 0.56);

    // The eye goes round the rain that hangs in the middle, nearer and farther, up to the bows and down to the water.
    float round_go = 0.30 * bars + 0.04 * uSoundTimeSped.x;
    float away = mix(1.75 + 0.55 * sin(0.62 * bars + 0.4), 2.25 - 0.13 * climb, held);
    away = mix(away, (0.75 + 0.2 * sin(0.8 * bars)) * (0.6 + 0.8 * k5), smoothstep(0.0, 1.0, drop)) * (1.0 - 0.2 * uCamDolly);
    vec3 ro = vec3(away * sin(round_go), mix(0.52 + 0.24 * sin(0.7 * bars + 0.5), 0.95 + 0.15 * sin(0.9 * bars), drop), away * cos(round_go));
    float yaw = round_go + 3.14159 + 0.16 * sin(0.42 * bars + 1.0) + 0.55 * drop * sin(0.6 * bars);
    float pitch = 0.16 + 0.14 * sin(0.62 * bars + 1.1);
    pitch = mix(pitch, 0.14 + 0.085 * min(climb, 5.0), held);
    pitch = mix(pitch, 0.02 + 0.45 * sin(0.75 * bars), smoothstep(0.0, 1.0, drop));
    float roll = 0.12 * sin(0.5 * bars) + 0.5 * drop * sin(0.45 * bars + 1.0);
    // Both the eye and what it looks at are placed in the space over the plane, and bent with it.
    vec3 ta = vec3(0.0, 0.55, 0.0);
    gBend_ = -gBend_;
    ro = unbend(ro);
    ta = unbend(ta);
    gBend_ = -gBend_;
    vec3 fw = normalize(ta - ro);
    yaw = atan(fw.x, fw.z) + yaw - round_go - 3.14159;
    pitch += asin(clamp(fw.y, -1.0, 1.0));
    fw = vec3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw));
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    vec2 cr = vec2(cos(roll), sin(roll));
    vec3 rd = normalize(mat3(cr.x * rt + cr.y * up, cr.x * up - cr.y * rt, fw) * (uCamBasis * vec3(uv, uCamFocal * mix(0.95, 0.75, drop))));
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));

    // The light. Every bar of the build brings a bow, folds the caustics harder and hangs up more curtains.
    gInner = smoothstep(0.0, 1.0, drop);
    gWarp = 0.24 * k2 * k2 * (0.3 + 0.7 * max(held, gInner)) * (0.8 + 0.4 * mids);
    gPx = px;
    gArm = 0.55 * bars + 0.25 * gTide;
    gHats = hats;
    gAxis = normalize(vec3(-sin(round_go + 0.25), -0.10 + 0.08 * climb * held + 0.25 * gInner * sin(0.5 * bars), -cos(round_go + 0.25)));
    gWideBow = 0.60 + 0.16 * clamp(SND_PITCH_HEIGHT, 0.0, 1.0) + 0.05 * sin(0.5 * bars) + 0.12 * k0 * (bass - 0.6) + gInner * (0.17 * sin(1.1 * bars + 1.5) - 0.16);
    float stage_ = held * min(climb, 5.0);
    gBows = mix(1.0 + 2.0 * gFine + stage_, 5.0 + 2.0 * gFine, gInner);
    gPale = mix(0.8, 0.25, max(0.75 * gInner, 0.2 * stage_));
    gCross = max(0.07 * stage_, (0.44 + 0.18 * sin(0.8 * bars)) * gInner) * (0.15 + 1.7 * k5);
    gVeils = 2.0 + max(0.5 * stage_, 0.0);
    gLace = max(0.17 * stage_, (0.7 + 0.8 * k4) * gInner);
    gFold = 0.22 + max(0.07 * stage_, 0.34 * gInner) + 0.16 * k0 * (bass - 0.6) + 0.05 * sin(0.6 * bars);

    // The beat carries the ring outward and the kick only lights it, so it never runs backward as the hit rises.
    float beatAt = clamp(SND_BEAT_PHASE, 0.0, 1.0);
    float wave = 0.2 + 4.6 * beatAt, waveOn = 2.2 * k0 * smoothstep(0.0, 0.6, kick) * smoothstep(1.0, 0.7, beatAt);
    vec3 col = vec3(0.0), see = vec3(1.0);
    float t = 0.05, gone = 0.0, water = sea(ro, rd);
    int most = int(clamp(1.2 * uSteps, 48.0, float(PR_STEPS)));
    int bounces = 0, stage = 0;                       // 0 on the way, 1 to 2 closing in on a drop, 3 to 6 its slope
    bool lens = false;
    vec3 slope = vec3(0.0), hit = vec3(0.0);
    float eps = 0.0, hue = 0.0, lit = 0.0, high = 1.0;
    for (int i = 0; i < PR_STEPS; i++) {
        if (i >= most) break;
        gDip = rd.y;
        vec3 k = stage == 3 ? vec3(1.0, -1.0, -1.0) : stage == 4 ? vec3(-1.0, -1.0, 1.0) : stage == 5 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0);
        vec3 p = stage > 2 ? hit + k * max(1.2 * eps, 0.0015) : ro + rd * t;
        float far = gone + t;
        gFoot = px * (far + 0.3);
        gNear = smoothstep(0.08, 1.5, far);     // slowly, or a drop would open like a cone
        gFar = smoothstep(8.5, 5.0, far);
        float d = forest(p);
        if (stage > 2) {
            slope += k * gBall;
            stage++;
            if (stage < 7) continue;
            // A drop: clear, bright at the rim, and the sky upside down in it.
            stage = 0;
            vec3 n = normalize(slope + 1e-6);
            if (dot(n, rd) > 0.0) { t += 0.05 * gScale * high; continue; }   // grazed, not met
            float c = clamp(-dot(n, rd), 0.0, 1.0), rim = pow(1.0 - c, 3.0);
            vec3 own = ink(hue);
            // The bow inside it, where the light turns back.
            vec3 bow = airy2((vec3(0.50, 0.44, 0.38) - (1.0 - c)) * -(9.0 + 14.0 * gFine));
            // Only an arc of it, over the shoulder: a whole ring would stare.
            bow *= smoothstep(-0.15, 0.55, dot(n, vec3(0.45, 0.85, 0.0)) + 0.15 * sin(9.0 * hue));
            float glint = pow(max(dot(reflect(rd, n), normalize(vec3(0.5, 0.75, -0.3))), 0.0), 60.0);
            float haze = exp(-0.06 * far);
            col += see * haze * (own * (0.04 + 0.10 * k3 + 0.75 * rim + 0.7 * lit) + bow * mix(vec3(0.5), vec3(1.0), min(vivid, 1.0)) * 0.36 + vec3(1.0, 0.95, 0.9) * glint * (0.7 + hats));
            see *= mix(vec3(0.85), own, 0.45 * min(vivid, 1.0)) * (1.0 - 0.8 * rim);
            // Bent twice, going in and coming out: near enough this way.
            rd = normalize(refract(rd, n, 0.75) - n * (0.35 + 0.55 * (1.0 - c)));
            ro = hit + rd * (0.02 + 0.45 * high);
            water = sea(ro, rd);
            gone = far;
            t = 0.0;
            lens = gInside = true;
            continue;
        }
        float y = exp2(-gHigh);
        if (stage > 0) {
            t += gBall;
            hit = ro + rd * t;
            stage++;
            continue;
        }
        eps = 0.7 * px * far + 0.0006;
        float hs = 0.0, note = 0.0, climb_ = 1.6 * gHigh - 1.5 * wave + 2.0;
        float flash = waveOn > 0.0 ? waveOn * exp(-climb_ * climb_ * 0.6) : 0.0;
        float st = clamp((bounces > 0 || lens ? 1.0 : 0.8) * d, 0.8 * eps, 0.9);
        // Threads of light: they shine into the air we look through.
        float cord = gCord * gScale / y, foot_ = gFoot * gScale / y;
        float w2 = gThread * gThread * 0.5 + 0.7 * foot_ * foot_, k_ = w2 / (cord * cord + w2);
        float glow = k_ * k_ * min(st * gScale / y / sqrt(w2), 3.0) * 0.55 * min(1.0, gThread / foot_) * gSee;
        if (glow > 0.0005) {
            hs = hash2(floor(gCell * 8.0));
            note = sndChroma(floor(hs * 12.0));
            vec3 tint = ink(0.05 + 0.10 * gHigh + 0.35 * hs);
            if (vivid < 1.0) tint = mix(ink(0.05 + 0.03 * gHigh), tint, vivid);
            col += see * tint * glow * gNear * (0.35 + 0.35 * drop + 0.9 * note * note * live + 1.2 * flash) * exp(-0.10 * far);
        }
        if (gBall < eps && far > 0.2 && !lens) {
            stage = 1;
            hit = p;
            slope = vec3(0.0);
            high = 2.0 * gFat * y / gScale;
            hs = hash2(vec2(floor(gDrop * 8.0), 3.0));
            note = sndChroma(floor(hs * 12.0));
            hue = 0.10 * gHigh + 0.40 * hs;
            lit = note * note * live + 0.8 * flash;
            continue;
        }
        // A ray that has run out of steps low down goes straight there.
        if ((bounces == 0 && y < 3.0 * gFoot * gScale) || t > water || (i >= most - 7 && bounces == 0 && water < 1e4)) {
            // The water, where the threads have no end. It shows rings at whatever size we can still see.
            t = min(water, 60.0);
            far = gone + t;
            p = ro + rd * t;
            vec3 n = normalize(vec3(0.0, 1.0, 0.0) - 2.0 * gBend_ * p);
            vec3 f = unbend(p);
            float foot = px * far * gScale / max(-dot(rd, n), 0.06);
            vec2 g = f.xz;
            g += sway(g);
            vec3 rings = vec3(0.0);
            for (int j = 0; j < 4; j++) {
                float m = float(j), s = 0.5 * gWide * exp2(-m);
                vec2 cell = floor(g / s), q = g / s - cell - 0.5;
                float h = hash2(cell + 7.0 * m), age = fract(0.5 * gFall * (0.6 + 0.4 * m) + h);
                float on = smoothstep(16.0, 40.0, s / foot) * (j == 0 ? 1.0 : clamp(3.4 * gFine - 0.45 * m + 0.35, 0.0, 1.0));
                float r = length(q);
                if (h < 0.55) rings += on * ink(0.05 + 0.4 * h + 0.1 * m) * airy2(vec3((r - 0.45 * age) * (18.0 + 16.0 * gFine))).x * (1.0 - age) * smoothstep(0.5, 0.42, r) * smoothstep(0.12, 0.40, r / max(age, 0.15)) / (1.0 + 0.3 * m);
            }
            float wv = (1.6 * log2(1.0 + 2.0 * length(f.xz)) - wave) * 4.0;
            float ring = waveOn * airy2(vec3(3.0 * wv)).x * exp(-0.25 * wv * wv);
            float calm = 1.0 / (1.0 + 12.0 * foot);
            n = normalize(n + calm * (0.035 * vec3(sin(9.0 * g.x + 5.0 * gTide), 0.0, cos(8.0 * g.y - 4.0 * gTide)) + 0.07 * vec3(cos(3.0 * g.y), 0.0, sin(3.0 * g.x))));
            float c = clamp(-dot(rd, n), 0.0, 1.0);
            float fog = exp(-far * far / 90.0);
            vec3 bed = tide(g * mix(0.8, 1.9, drop), 0.55) * calm * (0.6 + 0.5 * drop) + rings * (0.75 + 0.5 * hats) * (1.0 - 0.45 * drop) + ink(0.10 + 0.05 * wv) * 0.7 * ring;
            // Inside the great drop its wall carries all the light, and throws it on to the next wall.
            if (gInner > 0.0) bed = mix(bed, 0.35 * bed + heaven(normalize(p - vec3(0.0, 0.5 / gBend_, 0.0))) * (1.0 + 5.0 * gInner * (1.0 - gInner)), gInner);
            col += see * bed * fog;
            see *= mix(1.0, mix(0.22 + 0.78 * pow(1.0 - c, 4.0), 0.30, gInner), fog);
            // Far off the water gives way to the sky.
            rd = normalize(mix(rd, reflect(rd, n), smoothstep(0.03, 0.35, fog)));
            bounces++;
            if (bounces > 1 || fog < 0.2 || gInner > 0.02) break;
            ro = p + n * 0.01;
            water = 1e5;                               // one mirroring is enough
            gone = far;
            t = 0.02;
            continue;
        }
        t += st;
        // Past here no thread is wide enough to be seen: straight on to the water, or out.
        if (far > 8.6 || (lens && gInner > 0.02)) {
            if (water > 1e4) break;
            t = water + 1e-3;
        }
    }

    // The sky, once, wherever the ray ended up.
    if (max(see.x, max(see.y, see.z)) > 0.02) {
        col += see * heaven(normalize(rd)) * (1.0 + 0.6 * uBackLayer);
    }
    // Down to silver at one end of the light, past nature at the other.
    float silver = dot(col, vec3(0.30, 0.50, 0.20));
    col = max(mix(vec3(silver) * vec3(0.90, 0.98, 1.12), col, 0.12 + 1.76 * k3 - 0.70 * k3 * k3 + 0.18 * smoothstep(0.0, 0.5, k3)), 0.0);
    col *= mix(1.0, neonGlow(), 0.7);
    fragColor = vec4(neonFinish(col, 1.35), 1.0);
}
