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

// Lucid Mandala: a flower of seven flowers of seven flowers, opening ring by ring over a sea of islands made of islands.
//
// Fractal family: Gosper's island, the tile that seven copies of itself fill without a gap, each copy smaller by the
// root of seven and turned by nineteen degrees.
//
// THE FLOWER (maFlower) is that rule in space: one tile in the middle and six round it, hinged on the first and lifting
// like petals, every one of them the same seven again. How far each size of petal is open, lifted and turned is its own.
// THE SEA (maSea) is the rule in the plane, done in whole numbers: which island, and which island in that, and so on up,
// each point belongs to is read off by dividing by one complex number, so every coast is the true fractal coast. It is laid
// inside a ball round us by the map that keeps shapes, so it is floor, wall and roof at once, and it grows for ever.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the petals lift
//   kick       a ring runs outward over flower and sea, tiles rising in it
//   snare      every ring turns against the one inside it and springs back
//   mids       the sea grows outward and the flower turns
//   notes      the seven tiles of every island light with the notes that sound
//   hats       the coasts glint
//   pitch      the height of the light
//   build      one more size of petal opens with every bar, from the great ones to the smallest
//   drop       the flower lies wide open under us, face to face, wheels turning in wheels, and the sea closes to a ball
//   section    another key of colour, another way round
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Bloom        how far the music lifts and turns the petals
//   TEXTURE  Coastline    broad calm islands .. islands within islands, every coast inlaid
//   FLOW     Whirl        petals in line .. every ring wound against the next
//   TONE     Enamel       turns the hues
//   BUILD    Petals       a flat snowflake .. a deep cup of upright petals
//   SPACE    Height       low over the petals .. high above the whole
//
// Morph and Turbulence loosen the hinges, Warp bends the sea, Fractal grows the tiles, Spawn raises the hearts, Front layer
// enlarges the flower, Back layer the ball round it.
//
// Written from scratch from Gosper's and Mandelbrot's description of the tile; no code was taken from any published shader.

#define MA_TAU 6.2831853
#define MA_ROOT 2.6457513
/** Nineteen degrees: the turn from one size to the next. */
#define MA_TURN 0.3334732
#define MA_LN 0.9729551
#define MA_STEPS 88
#define MA_SIZES 4

vec3 gInk[12];
vec3 gEye;
float gOpen[MA_SIZES];
mat2 gTip[MA_SIZES];
float gLift[MA_SIZES];
mat2 gSpin[MA_SIZES];
float gPlate[MA_SIZES + 1];
float gLeave;     // the great petals, once grown past, wither to nothing
float gAge;       // how far this size is on its way to become the next
mat2 gFace;
float gRise;
float gFull;
float gThick;
float gGrow;
float gRing;
float gRingK;
float gTime;
float gBall;
float gFloor;
float gBevel;
// what maFlower() met
float gSize;
float gWay;
vec2 gTile;
float gHeart;

vec3 maInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat2 maRot(float a) {
    float c = cos(a), s = sin(a);
    return mat2(c, -s, s, c);
}

/** To the edge of a six-sided tile whose flats are 0.5 from its middle, below 0 inside. */
float maHex(vec2 p) {
    p = abs(p);
    return max(p.x, dot(p, vec2(0.5, 0.8660254))) - 0.5;
}

float maFlower(vec3 p) {
    float s = 1.0 / gGrow;
    p *= s;
    float far = length(p.xy) * gGrow;
    float ring = gRingK * exp(-5.0 * (far - gRing) * (far - gRing));
    p.z -= 0.10 * ring + gRise;
    p.xy = gFace * p.xy;
    float best = 1e3;
    gWay = 0.0;
    float way = 0.0, hearts = 0.0;
    for (int i = 0; i <= MA_SIZES; i++) {
        // The plate this size stands on: every size is there, the smaller on the backs of the larger.
        float rim = maHex(p.xy) + 0.5 - 0.5 * gFull * gPlate[i];
        float slab = max(rim, abs(p.z) - gThick * (i == MA_SIZES ? 1.0 : 0.55));
        float bevel = (rim * 0.7 + abs(p.z) - gThick - 0.02) * 0.8;
        float d = max(slab, bevel) / s;
        if (gPlate[i] > 0.02 && d < best) {
            best = d;
            gSize = float(i);
            gTile = p.xy;
            gWay = way;
            gHeart = hearts;
        }
        if (i == MA_SIZES) break;
        // Which of the six is it, or the middle one.
        float a = floor(atan(p.y, p.x) / (MA_TAU / 6.0) + 0.5);
        float an = a * MA_TAU / 6.0;
        float c = cos(an), sn = sin(an);
        vec2 q = vec2(c * p.x + sn * p.y, -sn * p.x + c * p.y);
        float out_ = 1.0 / MA_ROOT;
        way *= 0.5;
        if (q.x > out_ * 0.5 * (1.0 + 0.35 * gOpen[i])) {
            p.xy = q;
            // The hinge is on the edge of the middle tile.
            p.x -= 0.5 * out_;
            p.xz = gTip[i] * p.xz;
            p.x -= (0.5 + 0.35 * gOpen[i]) * out_;
            p.z -= 0.6 * gThick;
            if (i == 0) {
                p /= gLeave;
                s /= gLeave;
            }
            way += (a + 3.0) / 6.0;
        } else {
            p.z -= gLift[i];
            hearts += 1.0;
        }
        p *= MA_ROOT;
        s *= MA_ROOT;
        p.xy = gSpin[i] * p.xy;
    }
    return best;
}

float maMap(vec3 p) {
    float bound = length(p) - 0.78 * gGrow;
    if (bound > 0.3) return bound;
    return max(maFlower(p) * 0.72, 0.25 - length(p - gEye));
}

/** The nearest whole number of the six-sided lattice, as (a, b) in a + b w. */
vec2 maRound(vec2 p) {
    float b = p.y / 0.8660254;
    float a = p.x - 0.5 * b;
    float c = -a - b;
    vec3 r = floor(vec3(a, b, c) + 0.5);
    vec3 e = abs(r - vec3(a, b, c));
    if (e.x > e.y && e.x > e.z) r.x = -r.y - r.z;
    else if (e.y > e.z) r.y = -r.x - r.z;
    return r.xy;
}

vec2 maUnit(float k) {
    k = mod(k, 6.0);
    return k < 0.5 ? vec2(1.0, 0.0) : k < 1.5 ? vec2(0.0, 1.0) : k < 2.5 ? vec2(-1.0, 1.0)
         : k < 3.5 ? vec2(-1.0, 0.0) : k < 4.5 ? vec2(0.0, -1.0) : vec2(1.0, -1.0);
}

/** The island z lies in, one size up; seat: which of its seven tiles z is, 0 the middle, 1 to 6 round it. */
vec2 maUp(vec2 z, out float seat) {
    float r = mod(z.x + 5.0 * z.y, 7.0);
    seat = r < 0.5 ? 0.0 : r < 1.5 ? 1.0 : r < 2.5 ? 5.0 : r < 3.5 ? 6.0 : r < 4.5 ? 3.0 : r < 5.5 ? 2.0 : 4.0;
    if (seat > 0.5) z -= maUnit(seat - 1.0);
    return floor(vec2(3.0 * z.x + z.y, 2.0 * z.y - z.x) / 7.0 + 0.5);
}

/**
 * The sea of islands at q, seen with pixels wide units across. x how high it stands, y a coast, z hue, w what sounds there.
 */
vec4 maSea(vec2 q, float wide, float zoom, float fine) {
    float lod = log(max(wide, 1e-5) * fine) / MA_LN + zoom;
    float n = floor(lod);
    float f = lod - n;
    float e = n - zoom;
    q = maRot(e * MA_TURN) * q * exp(-e * MA_LN);
    vec2 z = maRound(q);
    vec2 l = q - vec2(z.x + 0.5 * z.y, 0.8660254 * z.y);
    float turn = atan(l.y, l.x) / (MA_TAU / 6.0);
    float k = floor(turn + 0.5);
    float k2 = k + (turn > k ? 1.0 : -1.0);
    vec2 z1 = z + maUnit(k), z2 = z + maUnit(k2);
    float e1 = 0.5 - dot(l, vec2(cos(k * MA_TAU / 6.0), sin(k * MA_TAU / 6.0)));
    float e2 = 0.5 - dot(l, vec2(cos(k2 * MA_TAU / 6.0), sin(k2 * MA_TAU / 6.0)));
    float high = 0.0, hue = 0.0, coast = 0.0, sound = 0.0;
    // Each tile is a cushion, lit from one side.
    gBevel = dot(l, vec2(0.8, 0.6)) * dot(l, l) * 4.0 * (1.0 - f);
    float w = 1.0 - f;
    for (int i = 0; i < 6; i++) {
        float d1 = any(greaterThan(abs(z - z1), vec2(0.1))) ? 1.0 : 0.0;
        float d2 = any(greaterThan(abs(z - z2), vec2(0.1))) ? 1.0 : 0.0;
        // How many sizes above the smallest that shows, without a jump where the next size takes over.
        float over = float(i) - f;
        float broad = min((0.055 + 0.036 * over) * exp(MA_LN * f), 0.45);
        float line = max(d1 * smoothstep(broad, 0.25 * broad, e1), d2 * smoothstep(broad, 0.25 * broad, e2));
        coast = max(coast, w * line * (0.38 + 0.16 * over));
        float seat, x;
        vec2 up = maUp(z, seat);
        z1 = maUp(z1, x);
        z2 = maUp(z2, x);
        float level = n + float(i);
        float big = 0.42 + 0.25 * over;
        high += w * big * (seat < 0.5 ? 1.0 : 0.35 * mod(seat, 2.0));
        hue += w * (seat < 0.5 ? 0.16 : 0.028 * seat) * (mod(level, 2.0) < 0.5 ? 1.0 : -1.0);
        sound += w * big * (seat < 0.5 ? 0.0 : sndChroma(2.0 * seat - 2.0 + mod(level, 2.0)) * 0.5);
        z = up;
        w = i == 4 ? f : 1.0;
    }
    return vec4(high, coast, hue, sound);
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
    float into = smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float barsIn = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.35 * climb);
    float drop = smoothstep(0.0, 1.0, SND_IN_DROP);
    float sect = SND_SECTION_GLIDE;
    float pulse = 2.0 * k0;
    gTime = clock.x + 0.5 * clock.y;

    float tone = 0.70 * (k3 - 0.5) + 0.88 + 0.19 * sect + 0.05 * climb + 0.28 * drop + 0.006 * clock.y;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.13 * sin(MA_TAU * x) + 0.44 * smoothstep(0.32, 0.46, x) * smoothstep(0.86, 0.70, x);
        vec3 c = 0.5 + 0.5 * cos(MA_TAU * (vec3(0.0, 0.31, 0.64) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    float loose = 0.25 * neonForm() + 0.25 * neonChaos();
    // The flower grows from its heart for ever: when a petal has grown by the root of seven it is the next size up.
    float grow = 0.16 * clock.y + 0.05 * clock.x + 0.12 * climb + 0.5 * drop;
    gAge = fract(grow);
    gLeave = max(smoothstep(1.0, 0.45, gAge), 0.012);
    float turn0 = 0.0;
    for (int j = 0; j <= MA_SIZES; j++) {
        // The last one round is the size that has just gone.
        int i = j < MA_SIZES ? j : 0;
        float x = j < MA_SIZES ? float(j) - gAge : -1.0;
        // The build opens one size after another; between builds they breathe, the small ones a little behind the great.
        float breath = 0.5 + 0.5 * sin(MA_TAU * 61.0 / 600.0 * barsIn - 0.8 * x + 1.0);
        float open = mix(0.15 + 0.55 * breath, 1.0, smoothstep(x, x + 1.0, climb));
        open = mix(open, 0.12 + 0.12 * sin(0.5 * gTime - x), drop);
        open *= 0.6 + loose;
        float tip = mix(0.05, 1.25, k4) * (0.25 + 0.75 * open) * mix(1.0, 0.62, clamp(x, 0.0, 1.0)) + 0.40 * pulse * (bass - 0.15) / (1.0 + 0.5 * max(x, 0.0));
        tip = mix(tip, 0.05 + 0.55 * k4 * (0.5 + 0.5 * sin(0.45 * gTime - 1.1 * x)), drop);
        float lift = mix(0.05 + 0.10 * open * k4 + 0.06 * uSpawn, 0.03 - 0.05 * k4, drop);
        float dir = cos(0.5 * MA_TAU * x);
        float whirl = (k2 - 0.5) * 1.6 + 0.35 * k2 * sin(0.27 * gTime - 0.7 * x) + pulse * (0.22 * snare + 0.12 * (mids - 0.4)) * dir + 0.9 * drop * dir * sin(0.25 * clock.y);
        if (j < MA_SIZES) {
            gOpen[i] = open;
            gTip[i] = maRot(tip);
            gLift[i] = lift;
            gSpin[i] = maRot(-MA_TURN - whirl);
        } else {
            gFace = maRot(gAge * (MA_TURN + whirl));
            gRise = -gAge * lift;
        }
    }
    for (int i = 0; i <= MA_SIZES; i++) gPlate[i] = smoothstep(0.9, 1.8, float(i) - gAge) * (i == MA_SIZES ? smoothstep(0.0, 0.6, gAge) : 1.0);
    gFull = 0.90 + 0.08 * uFractal;
    gThick = 0.085;
    gGrow = 1.75 * (1.0 + 0.2 * uFrontLayer) * mix(1.0, 2.0, drop) * exp(MA_LN * gAge);
    gRing = 5.0 * pow(1.0 - sqrt(kick), 1.5);
    gRingK = pulse * smoothstep(0.02, 0.6, kick);
    gBall = mix(7.5, 4.2, max(drop, 0.45 * tight)) * (1.0 + 0.25 * uBackLayer);
    gFloor = -1.15;

    // Where we look from: a slow spiral stair over the flower.
    float round_ = 0.23 * clock.x + 0.12 * clock.y + 1.7 * sect + 0.4 * climb;
    // It stays turned to us; once in a long while we swoop past the rim.
    float swoop = smoothstep(0.80, 1.0, sin(MA_TAU * 31.0 / 600.0 * barsIn + 3.4)) * (1.0 - min(climb, 1.0));
    float height = 1.00 + 0.17 * sin(MA_TAU * 113.0 / 600.0 * barsIn + 0.2) - 0.22 * swoop + 0.25 * (k5 - 0.5) + 0.12 * tight;
    height = mix(height, 1.40 + 0.10 * sin(0.3 * gTime), drop);
    float dist = mix(1.5, 3.3, k5) + 0.28 * sin(0.55 * clock.x + 1.9) - 0.15 * tight + 0.75 * drop;
    dist *= 1.0 - 0.25 * uCamDolly;
    vec3 ro = dist * vec3(cos(round_) * cos(height), sin(round_) * cos(height), sin(height));
    gEye = ro;
    vec3 aim = vec3(0.0, 0.0, 0.18 * (1.0 - drop)) + 0.18 * vec3(sin(0.31 * gTime), cos(0.27 * gTime), 0.0) * (1.0 - drop);
    vec3 fw = normalize(aim - ro);
    vec3 rt = normalize(cross(fw, vec3(-0.0 * cos(round_), 0.0, 1.0) + 1e-3));
    vec3 up = cross(rt, fw);
    float bank = 0.25 * sin(0.17 * gTime) + 0.2 * uCamPos.x;
    vec3 r2 = cos(bank) * rt + sin(bank) * up;
    up = cross(r2, fw);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(1.0, 0.85, drop) * mix(0.72, 1.0, narrow);
    vec3 rd = normalize(mat3(r2, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.3 / (uResolution.y * max(focal, 0.2));
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.8 * r2 + 0.3 * up + vec3(0.0, 0.0, 0.25 + 0.9 * high));

    float t = 0.05;
    bool hit = false;
    int tap = 0;
    int used = 0;
    float air = 1.0;
    vec3 n = vec3(0.0);
    float size = 0.0, way = 0.0, hearts = 0.0;
    vec2 tile = vec2(0.0);
    float glow = 0.0;
    int most = int(clamp(uSteps * 0.85, 40.0, float(MA_STEPS)));
    for (int i = min(int(uLife), 0); i < MA_STEPS + 5; i++) {
        vec3 o = vec3(0.0);
        if (hit && tap < 4) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        bool open = hit && tap == 4;
        float d = maMap(ro + rd * t + (open ? n * 0.10 : o * max(0.6 * px * t, 0.0009)));
        if (open) {
            air = clamp(d / 0.068, 0.0, 1.0);
            break;
        }
        if (hit) {
            n += o * d;
            if (++tap == 4) n = normalize(n + 1e-6);
            continue;
        }
        used = i;
        glow += 0.006 / (0.02 + d);
        if (d < px * t) { hit = true; size = gSize; way = gWay; tile = gTile; hearts = gHeart; continue; }
        if (i >= most || t > dist + 2.6) break;
        t += d;
    }
    vec3 from = ro, look = rd;
    if (hit) {
        from = ro + rd * t;
        look = reflect(rd, n);
    }
    // The ball of the sea: a flat plane bent up until it closes over us.
    vec3 mid = vec3(0.0, 0.0, gFloor + gBall);
    vec3 at = from - mid;
    float b = dot(at, look);
    float go = -b + sqrt(max(b * b - dot(at, at) + gBall * gBall, 0.0));
    vec3 s = at + look * go;
    float open_ = max(gBall - s.z, 0.004);
    vec2 q = 2.0 * gBall * s.xy / open_;
    q += (0.10 + 0.5 * neonFlow()) * sin(0.8 * q.yx + vec2(0.0, 2.0) + 0.3 * gTime) / (1.0 + 0.1 * dot(q, q));
    // The sea is wound up with the petals: a spiral that keeps every angle.
    float wound = 1.5 * (k2 - 0.5);
    q = maRot(wound * log(length(q) + 0.05)) * q;
    float zoom = 0.10 * clock.y + 0.05 * clock.x + 0.6 * drop + 0.10 * climb;
    float slant = max(dot(look, s / gBall), 0.15);
    float wide = (hit ? 0.05 : px * (go + (hit ? t : 0.0)) / slant) * 2.0 * gBall / open_ * sqrt(1.0 + wound * wound);
    // Great soft islands, and through the straits between them others, deeper down and larger still, drifting under them.
    vec4 sea = maSea(q, wide, zoom, mix(110.0, 26.0, k1));
    float bevel = gBevel;
    vec2 under = 0.42 * (q + 1.6 * look.xy / max(slant, 0.35)) + 0.5 * vec2(sin(0.11 * gTime), cos(0.09 * gTime));
    vec4 deep = maSea(under, 0.42 * wide, 0.6 * zoom + 0.4, mix(150.0, 50.0, k1));
    float strait = smoothstep(1.15, 0.75, sea.x);
    float dist2 = length(s.xy);
    float wave = gRingK * exp(-3.0 * (dist2 - gRing) * (dist2 - gRing));
    float level = sea.x + 0.8 * wave;
    float light = clamp(0.50 + 1.1 * bevel, 0.05, 1.4);
    if (hit) light = 0.5;
    vec3 col = maInk(0.52 + sea.z + 0.05 * dist2) * (0.03 + 0.10 * sea.x) * (0.15 + 1.5 * light);
    col += maInk(0.10 + 0.5 * sea.z) * sea.y * (0.30 + 0.45 * hat + 0.7 * wave) ;
    col += maInk(0.34 + sea.z) * sea.w * sea.w * 0.12 * live;
    vec3 below = maInk(0.60 + deep.z) * (0.02 + 0.07 * deep.x) + maInk(0.16 + 0.5 * deep.z) * deep.y * deep.y * 0.16;
    col = mix(col, below * (0.55 + 0.45 * smoothstep(0.75, 0.2, sea.x)), 0.92 * strait * (1.0 - sea.y * sea.y));
    if (!hit) {
        col *= 0.85;
        // As wide as the flower is once its great petals have withered.
        float spread = gGrow * mix(1.0, 1.0 / MA_ROOT, smoothstep(0.4, 1.0, gAge));
        // The flower's shade on the water under it, and the air between.
        col *= 1.0 - 0.75 * exp(-0.9 * dot(s.xy, s.xy) / (spread * spread)) * smoothstep(0.3, -0.5, s.z / gBall);
        col *= mix(1.0, 0.55, smoothstep(2.0, 12.0, go));
    } else {
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - c1, 4.0);
        float lit = max(dot(n, key), 0.0);
        float ao = clamp(1.2 - float(used) / 80.0, 0.25, 1.0) * (0.22 + 0.78 * air);
        float far = length(from.xy);
        float ring = gRingK * exp(-5.0 * (far - gRing) * (far - gRing));
        float scale = pow(MA_ROOT, size) / gGrow;
        float fine = px * t * scale;
        float seat = mod(floor(way * 64.0 * 6.0 + 0.5), 12.0);
        float note = sndChroma(seat) * live;
        note *= note;
        float odd = 0.5 + 0.5 * cos(0.5 * MA_TAU * (hearts - gAge));
        vec3 own = maInk(0.02 + 0.50 * smoothstep(0.35, 0.65, odd) + 0.07 * (size - gAge) + 0.05 * (hearts - gAge) + 0.10 * way + 0.16 * log2(far + 0.15));
        vec3 deep = maInk(0.50 + 0.50 * smoothstep(0.35, 0.65, odd) + 0.06 * (size - gAge) + 0.10 * (hearts - gAge));
        // Every tile is inlaid with its own outline, smaller and smaller, turned as the sizes are.
        float rim = -maHex(tile);
        float lines = abs(fract(rim * mix(4.0, 11.0, k1) + 0.15) - 0.5) * 2.0;
        float inlay = smoothstep(0.55 - 8.0 * fine, 0.65 + 8.0 * fine, lines) * smoothstep(0.12, 0.03, fine) * smoothstep(0.0, 0.4, k1);
        vec3 c = mix(own, deep, inlay * 0.85) * (0.05 + 1.15 * lit * lit + 0.10 * (0.5 + 0.5 * n.z));
        c += col * (0.35 + 2.5 * fr);
        c += own * note * (0.4 + 0.5 * inlay);
        c += maInk(0.40 + 0.05 * (size - gAge)) * smoothstep(0.10, 0.02, rim) * smoothstep(0.10, 0.02, fine) * (0.12 + 0.6 * hat);
        c += mix(own, vec3(1.0, 0.95, 0.9), 0.55) * pow(max(dot(look, key), 0.0), 34.0) * (0.8 + 0.8 * hat);
        c += own * ring * 0.5;
        col = c * ao;
    }
    col += maInk(0.36) * glow * 0.045 * (0.5 + bass * k0);
    col *= 1.0 - 0.20 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.8 * neonGlow()), 1.0);
}
