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

// Loom Cloth: a silk whose pattern is multiplied out of four numbers, hung in folds that deepen until they are canyons.
//
// Fractal family: Kronecker powers of a two by two matrix, woven. Write the number of a warp thread and that of a weft thread in
// twos, look up each pair of digits in one small matrix, multiply: that says which of the two lies on top. One matrix gives
// Sierpinski's triangles, one Hadamard's and Walsh's checks, one the Thue-Morse plaid, and as its four numbers slide the
// one figure melts into the next across the cloth. As on a Jacquard loom figure and ground are the two faces of one satin, so what
// is warp on this side is weft on the other. The folds are the true ones of a sheet that bends but does not stretch
// (the elastica, near enough: its direction swings as a cosine of the way along), from a ripple to loops laid on loops.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       deepens the folds
//   kick       a gust: one long wave runs out over the cloth
//   snare      the shuttle: a weft of light shot across
//   mids       sway it, and draw the folds aslant
//   notes      stripes of warp, one to a note, light where they lie on top
//   hats       glint along the metal thread
//   build      a stage to a bar: the folds go deeper, and folds come up in the folds
//   drop       we go down into one fold and fly along it, a winding canyon of silk with the light overhead
//   section    the next figure, other dyes
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Gusts        how far the music moves the cloth
//   TEXTURE  Figure       plain satin .. the figure in all its sizes
//   FLOW     Drift        the folds drawn aslant one way .. the other
//   TONE     Dye          turns the hues
//   BUILD    Weave        coarse open net .. fine close satin
//   SPACE    Folds        a smooth sheet .. loop laid on loop
//
// Morph moves the matrix on, Warp and Turbulence crease and flutter, Formula takes another matrix and turns the binding from satin to twill, Spawn lays
// more metal threads, Fractal adds the finest size of the figure, Front layer raises the threads and comes nearer, Back layer lights the gauze.
//
// Written from the mathematics; no code was taken from any published shader.

#define LC_TAU 6.2831853
#define LC_PI 3.1415927
#define LC_STEPS 100
#define LC_THREADS 144.0     // threads to a fold

vec3 gInk[12];
float gFold;       // how deep the folds are at the eye's height
float gPleat;
float gTier;       // flounces, one above the other
float gGather;     // and how much deeper higher up
float gWind;       // how far the folds wander
float gCalm;
float gRoof;       // half way to the other cloth
float gSlant;
float gFly;        // how far we have come along the cloth
float gGust, gGustAt;
float gFlutter;
float gClock;
float gCell;       // from one thread to the next
float gLoose;      // half a thread's width
float gLift;
float gDepth;      // how many sizes the figure has
float gTurnOn;     // which matrix
float gTwill;
float gFoot;
vec3 gEye;
float gClear;
// what map() met
vec4 gAt;          // along the cloth, up it, across the thread, 1 on a warp thread
float gFigure;
float gSize;
float gFace;
float gHollow;
float gOther;      // 1 on the cloth over against us

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

vec4 seed(float n) {
    n = mod(n, 4.0);
    return n < 0.5 ? vec4(1.0, 1.0, 1.0, 0.0) : n < 1.5 ? vec4(1.0, 0.0, 0.0, 1.0) : n < 2.5 ? vec4(0.0, 1.0, 1.0, 1.0) : vec4(0.0, 1.0, 1.0, 0.0);
}

/**
 * The figure at the crossing of warp i and weft j: the product of one small matrix over their digits. 1 warp, 0 weft.
 * Where the matrix has a nought a whole square stays empty; into it goes a diamond in rings. size: which size of square, 0 none.
 */
float figure(int i, int j, vec4 m, float grain, out float size) {
    ivec2 a = ivec2(i, j) & 127;
    a = ivec2(a.x > 63 ? 127 - a.x : a.x, a.y > 63 ? 127 - a.y : a.y);
    float v = 1.0, blur = 0.0, empty_ = 0.0, gem = 0.0;
    size = 0.0;
    float mean = 0.25 * (m.x + m.y + m.z + m.w);
    for (int b = 5; b >= 1; b--) {
        ivec2 d = (a >> b) & 1;
        float e = d.x == 0 ? (d.y == 0 ? m.x : m.y) : (d.y == 0 ? m.z : m.w);
        float seen = clamp(gDepth - float(5 - b), 0.0, 1.0);
        // Sizes too small to see are given their mean.
        float far_ = smoothstep(1.2, 2.4, float(1 << b) * grain);
        v *= mix(1.0, mix(mean, e, far_), seen);
        blur = max(blur, (1.0 - far_) * seen);
        if (size == 0.0 && abs(e) < 0.5 && b > 1) {
            size = float(b);
            float S = float(1 << b);
            vec2 q = abs(vec2(a & ((1 << b) - 1)) + 0.5 - 0.5 * S);
            float r = (q.x + q.y) / S;
            gem = step(abs(fract(r * (b > 3 ? 3.0 : 2.0) + 0.1) - 0.5), 0.25) * step(r, 0.86);
            empty_ = (1.0 - 2.0 * abs(e)) * far_ * seen;
        }
    }
    float part = mix(v, 0.5 + 0.5 * v, clamp(-min(min(m.x, m.y), min(m.z, m.w)), 0.0, 1.0));
    float f = clamp(mix(0.5 + 0.5 * (v - 0.02) / (abs(v) + 0.03), part, blur), 0.0, 1.0);
    return mix(f, gem, empty_);
}

float over(int i, int j, vec4 m, float grain, out float fig, out float size) {
    fig = figure(i, j, m, grain, size);
    float x = float(i), y = float(j);
    float satin = mod(x + 2.0 * y, 5.0) < 0.5 ? 1.0 : 0.0;
    float twill = mod(x + y, 4.0) < 1.5 ? 1.0 : 0.0;
    float b = mix(satin, twill, gTwill);
    return mix(b, 1.0 - b, fig);
}

/** The folds wander as they run. */
vec2 path(float y) {
    y += gFly;
    return gWind * vec2(1.15 * sin(0.52 * y) + 0.5 * sin(0.83 * y + 1.0), 0.55 * sin(0.61 * y + 2.0));
}

float map(vec3 p) {
    float open_ = gClear - length(p - gEye);
    // A second cloth hangs over against the first, face to face with it.
    float gap = abs(p.z - gRoof);
    float other = step(gRoof, p.z);
    if (other > 0.5) p = vec3(1.9 - p.x, p.y + 3.0 + 0.4 * sin(0.3 * gClock), 2.0 * gRoof - p.z);
    gOther = other;
    float A = clamp(gFold + gGather * p.y + gTier * sin(1.25 * p.y - 0.5 * gClock), 0.05, 2.3);
    float q = 0.25 * A * A, ha = 0.5 * A;
    float J0 = 1.0 - q + q * q * (0.25 - q * (0.0277778 - 0.0017361 * q));
    float J1 = ha * (1.0 - q * (0.5 - q * (0.0833333 - 0.0069444 * q)));
    float J2 = 0.5 * q * (1.0 - q * (0.3333333 - 0.0416667 * q));
    float J3 = ha * q / 6.0 * (1.0 - q * (0.25 - 0.025 * q));
    float J4 = q * q / 24.0 * (1.0 - 0.2 * q);
    vec2 c = p.xz - path(p.y);
    c.x += J0 * gSlant * p.y;
    // Wind.
    float g = length(p.xy - gEye.xy) - gGustAt;
    float blow = 0.35 * sin(0.33 * c.x + 0.5 * p.y + 0.8 * gClock) * gCalm + gGust * exp(-0.5 * g * g);
    c.y -= blow + gFlutter * sin(1.7 * p.y + 1.3 * c.x + 2.0 * gClock) * sin(0.9 * p.y - 2.1 * gClock);
    float k0 = floor(c.x / (J0 * LC_PI) + 0.5);
    float zm = 2.0 * J1 + 0.6666667 * J3;
    float best = 1e3, h = 0.0, s_ = 0.0, tilt = 0.0;
    for (int i = -1; i < 2; i++) {
        float k = k0 + float(i);
        float flip = mod(k, 2.0) < 0.5 ? 1.0 : -1.0;
        vec2 e = vec2(c.x - J0 * LC_PI * k, c.y * flip);
        float s = mix(clamp(e.x / J0, -1.5708, 1.5708), asin(clamp(e.y / zm, -1.0, 1.0)), smoothstep(0.4, 1.3, A));
        vec2 o = vec2(0.0), T = vec2(1.0, 0.0);
        for (int n = 0; n < 4; n++) {
            float sn = sin(s), cs = cos(s), s2 = 2.0 * sn * cs, c2 = 1.0 - 2.0 * sn * sn;
            float th = A * cs;
            T = vec2(cos(th), sin(th));
            o = e - vec2(J0 * s - J2 * s2 + J4 * s2 * c2, 2.0 * J1 * sn - 0.6666667 * J3 * sn * (3.0 - 4.0 * sn * sn));
            if (n == 3) break;
            float bend = dot(o, vec2(-T.y, T.x)) * (-A * sn);
            s = clamp(s + dot(o, T) / max(1.0 - bend, 0.4), -1.5708, 1.5708);
        }
        float d = dot(o, o);
        if (d < best) { best = d; h = dot(o, vec2(-T.y, T.x)) * flip; s_ = s + LC_PI * k; tilt = A * cos(s); }
    }
    // Folds in the folds, and folds in those.
    float rib = gPleat * (sin(5.0 * s_ + 0.6 * sin(p.y)) + 0.30 * sin(25.0 * s_ + 1.5 * sin(1.3 * p.y)));
    h -= rib;
    float dist = abs(h);
    if (best > 0.25) dist = min(dist + 0.5, sqrt(best));
    gHollow = c.y / max(zm, 0.2);
    float safe = 0.78 / sqrt(1.0 + gSlant * gSlant * J0 * J0 + 50.0 * gPleat * gPleat + 0.5 * gWind);
    float cell = gCell;
    if (dist > 2.5 * cell) return max(min((dist - 1.3 * cell) * safe, gap + 0.25), open_);
    float grain = cell / gFoot;
    // The way flown is counted in threads of one size, so a finer weave does not race by.
    vec2 u = vec2(s_, p.y) / cell + vec2(0.0, gFly * LC_THREADS / LC_TAU);
    ivec2 ij = ivec2(floor(u));
    vec2 f = fract(u) - 0.5;
    ivec2 nx = ivec2(f.x < 0.0 ? -1 : 1, f.y < 0.0 ? -1 : 1);
    // The matrix moves on along the cloth, so the change comes over it as a front.
    float turn = gTurnOn - 0.035 * s_ - 0.05 * p.y;
    vec4 m = mix(seed(floor(turn)), seed(floor(turn) + 1.0), smoothstep(0.72, 1.0, fract(turn)));
    float fig, size, spare, none_;
    float o0 = over(ij.x, ij.y, m, grain, fig, size);
    float near_ = smoothstep(2.0, 5.0, grain);
    float d = dist - 0.8 * cell;
    gFigure = fig;
    gSize = size;
    gFace = sign(h);
    gAt = vec4(u, f.x, 1.0);
    if (near_ > 0.0) {
        float o1 = over(ij.x, ij.y + nx.y, m, grain, spare, none_);
        float o2 = over(ij.x + nx.x, ij.y, m, grain, spare, none_);
        float hx = 2.0 * mix(o0, o1, smoothstep(0.0, 1.0, abs(f.y))) - 1.0;
        float hy = 1.0 - 2.0 * mix(o0, o2, smoothstep(0.0, 1.0, abs(f.x)));
        float H = h / cell;
        // Warp and weft, each a flattened thread.
        // Where it dives under the next one it narrows, so what lies on top has round ends.
        vec2 end = smoothstep(0.12, 0.5, abs(f.yx)) * vec2(abs(o1 - o0), abs(o2 - o0));
        vec2 wide = gLoose * (1.0 - 0.6 * end * end);
        vec2 a = vec2(abs(f.x) / wide.x, (H - gLift * hx) / 0.34), b = vec2(abs(f.y) / wide.y, (H - gLift * hy) / 0.34);
        float da = (length(a) - 1.0) * 0.34, db = (length(b) - 1.0) * 0.34;
        d = mix(d, min(da, db) * cell, near_);
        gAt = da < db ? vec4(u, f.x / wide.x, 1.0) : vec4(u, f.y / wide.y, 0.0);
    }
    return max(d * safe, open_);
}

/** What the cloth hangs in: light through silk, folded through itself. */
vec3 beyond(vec3 d) {
    vec3 w = d * 2.4;
    for (int i = 0; i < 3; i++) w += 0.55 * sin(w.yzx * (1.4 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + vec3(0.14, -0.12, 0.10) * gClock);
    float v = 0.5 + 0.5 * sin(w.x + w.y + w.z);
    float pleat = 0.5 + 0.5 * cos(6.0 * w.x + 2.0 * w.y);
    return ink(0.55 + 0.16 * v) * (0.05 + 0.5 * v * v * pleat) + ink(0.12) * 0.5 * pow(v * pleat, 6.0);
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
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    float jump = 2.0 * k0;
    float bars = SND_BAR_COUNT + smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));

    float tone = 0.80 + 0.8 * (k3 - 0.5) + 0.17 * sect + 0.05 * climb + 0.012 * clock.y - 0.24 * drop;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.12 * sin(LC_TAU * x) + 0.40 * smoothstep(0.32, 0.48, x) * smoothstep(0.88, 0.72, x);
        vec3 c = 0.5 + 0.5 * cos(LC_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    float in_ = smoothstep(0.0, 1.0, drop);
    gClock = clock.x;
    gFold = 0.75 + 0.22 * min(climb, 4.5) * held + 0.30 * sin(0.45 * bars) + 0.20 * jump * (bass - 0.4) + 2.0 * (k5 - 0.5);
    gFold = clamp(mix(gFold, 1.62 + 0.8 * (k5 - 0.5) + 0.08 * jump * (bass - 0.4), in_), 0.06, 2.1);
    gGather = 0.06 * (1.0 - in_);
    gTier = (0.05 + 0.05 * neonFlow()) * 2.0 * k5;
    gPleat = 0.035 + 0.02 * min(climb, 4.0) * held + 0.05 * in_ + 0.05 * neonFlow() + 0.10 * max(k1 - 0.5, 0.0);
    gPleat *= mix(0.15, 1.85, k5);
    gWind = 0.12 + 0.88 * in_;
    gCalm = 1.0 - in_;
    gRoof = mix(12.0, 2.15, in_);
    gFly = 0.55 * clock.x + 0.45 * clock.y;
    gSlant = 1.3 * (k2 - 0.5) + 0.10 * sin(0.31 * clock.y) + 0.10 * mids * jump * 0.5;
    gSlant *= 1.0 - in_;
    gGust = 0.55 * jump * smoothstep(0.02, 0.35, kick) * (1.0 - 0.6 * in_);
    gGustAt = 13.0 * (1.0 - sqrt(kick));
    gFlutter = 0.12 * neonChaos() + 0.14 * neonFlow();
    gCell = LC_TAU / (LC_THREADS * exp2(1.8 * (k4 - 0.5) + 1.5 * in_));
    gLoose = mix(0.16, 0.56, sqrt(k4));
    gLift = 0.26 * (1.0 + 0.6 * uFrontLayer);
    gDepth = clamp(6.0 * k1 + 2.0 * uFractal, 0.0, 5.0);
    gTurnOn = 0.22 * bars + sect + 2.0 * neonForm() + 1.5 * uFormula + 64.0;
    gTwill = clamp(uFormula, 0.0, 1.0);

    float swing = 0.6 * bars + 1.1 * sect;
    vec3 out_ = vec3(2.0 * sin(0.7 * swing), 0.6 * sin(0.5 * swing), 4.5 + 1.3 * sin(0.8 * swing + 1.0) + 0.25 * climb * held - 1.0 * uFrontLayer);
    vec3 look = vec3(out_.x + 4.6 * cos(0.9 * swing), 0.8 * sin(0.8 * swing + 2.0), 0.0);
    // In the drop we are down in one fold, flying along it, the cloth's edge of light overhead.
    float A = clamp(gFold - gTier * sin(0.5 * gClock), 0.05, 2.3), q = 0.25 * A * A;
    float hollow_ = -1.5708 * (1.0 - q + q * q * (0.25 - q * (0.0277778 - 0.0017361 * q)));
    vec3 ro = mix(out_, vec3(hollow_ + path(0.0).x, 0.0, path(0.0).y + 0.10 + 0.55 * sin(0.7 * bars)), in_);
    vec3 at = mix(look, vec3(hollow_ + path(2.6).x, 2.6, path(2.6).y + 0.75 + 0.5 * sin(0.5 * bars)), in_);
    gEye = ro;
    gClear = mix(0.5, 0.26, in_);
    vec3 fw = normalize(at - ro);
    float bank = mix(1.15 * sin(0.8 * swing + 0.4), 0.3 * sin(0.4 * swing), in_);
    vec3 rt = normalize(cross(fw, normalize(mix(vec3(sin(bank), cos(bank), 0.02), vec3(sin(bank), 0.0, cos(bank)), smoothstep(0.0, 0.7, in_)))));
    vec3 up = cross(rt, fw);
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float focal = uCamFocal * mix(0.95, 0.62, in_) * mix(0.75, 1.0, narrow) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.4 / (uResolution.y * max(focal, 0.2));
    vec3 key = normalize(0.75 * rt + 0.65 * up - 0.45 * fw);

    float t = 0.05;
    bool hit = false;
    int tap = 0, used = 0;
    vec3 n = vec3(0.0);
    vec4 place = vec4(0.0);
    float size = 0.0, fig = 0.0, face = 1.0, hollow = 0.0, other = 0.0, shade = 1.0;
    int most = int(clamp(uSteps, 40.0, float(LC_STEPS)));
    for (int i = min(int(uLife), 0); i < LC_STEPS + 5; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = tap < 4 ? 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0) : key;
        vec3 p = ro + rd * t;
        gFoot = px * t + 0.0002;
        float reach = tap < 4 ? max(0.8 * px * t, 0.0010) : 0.7;
        float d = map(p + o * reach);
        if (hit) {
            if (tap < 4) n += o * d; else { shade = clamp(d / reach * 2.2, 0.0, 1.0); break; }
            tap++;
            continue;
        }
        used = i;
        float tired = float(i) / float(most);
        if (d < px * t * (0.5 + 2.0 * tired * tired * tired) + 0.0002) {
            hit = true;
            place = gAt; fig = gFigure; size = gSize; face = gFace; hollow = gHollow; other = gOther;
            continue;
        }
        if (i >= most || t > 60.0) break;
        t += d;
    }
    vec3 sky = beyond(rd) * (1.0 + 0.6 * uBackLayer);
    vec3 col = sky;
    if (hit) {
        vec3 p = ro + rd * t;
        n = normalize(n + 1e-6);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float lamp = clamp(0.5 + 0.5 * dot(n, key), 0.0, 1.0);
        shade = mix(1.0, shade, 0.2 + 0.8 * uShadow);
        float grain = gCell / (px * t);
        float near_ = smoothstep(2.0, 5.0, grain);
        // Stripes in the warp, eight threads to a note; the weft is one dye with metal shot through it.
        float stripe = floor(place.x / 8.0);
        float note = sndChroma(mod(stripe * 7.0, 12.0));
        float drift = 0.20 * sin(place.x * 0.016 + 0.012 * place.y) + 0.22 * uEscapeColor * sin(stripe * 0.7);
        vec3 warp = ink(0.04 + drift + 0.24 * other);
        vec3 weft = ink(0.55 + 0.06 * sin(place.y * 0.03)) * 0.5;
        // Each size of empty square is dyed for itself.
        if (size > 0.5) { weft = ink(0.62 + 0.11 * size) * 0.55; warp = mix(warp, ink(0.16 * size), 0.6); }
        float metal = step(mod(floor(place.y), 8.0), 0.5 + 2.0 * uSpawn);
        vec3 gold = mix(ink(0.30), vec3(1.0, 0.82, 0.5), 0.45);
        // The other side shows the other thread.
        float top_ = face > 0.0 ? fig : 1.0 - fig;
        float isWarp = mix(mix(0.2, 0.8, top_), place.w, near_);
        vec3 own = mix(mix(weft, gold, metal * near_ + (0.125 + 0.25 * uSpawn) * (1.0 - near_)), warp, isWarp);
        float round_ = mix(1.0, 0.55 + 0.6 * sqrt(max(1.0 - place.z * place.z, 0.0)), near_);
        float deep = smoothstep(-1.3, 0.9, face * hollow);
        col = own * (0.03 + 0.95 * lamp * lamp) * mix(0.25, 1.0, shade) * round_ * mix(0.55, 1.0, deep);
        // Satin: light runs across the threads, so figure and ground shine at different places.
        vec3 along = normalize(vec3(0.0, 1.0, 0.0) - n.y * n), across = cross(n, along);
        vec3 hv = normalize(key - rd);
        float ha = dot(along, hv), hb = dot(across, hv);
        float sheenA = pow(max(1.0 - ha * ha, 0.0), 30.0), sheenB = pow(max(1.0 - hb * hb, 0.0), 30.0);
        col += mix(own, vec3(1.0), 0.35) * mix(sheenB, sheenA, isWarp) * smoothstep(-0.1, 0.6, dot(n, key)) * 0.75 * mix(0.3, 1.0, shade);
        col += gold * metal * near_ * (1.0 - place.w) * (0.10 + 0.9 * hat * pow(0.5 + 0.5 * sin(place.x * 0.21 + 5.0 * clock.z), 6.0));
        col += warp * note * note * isWarp * 0.8 * (0.4 + 0.6 * ndv);
        // The cloth is thin: the light behind it comes through, most between the threads and where one looks into it.
        float back = max(dot(n, -key), 0.0);
        float through = (0.25 + 0.75 * back) * mix(1.0, 0.45, k4) * (0.55 + 0.45 * place.z * place.z * near_);
        vec3 lit = mix(own, ink(0.12 + drift), 0.35) * mix(vec3(1.0, 0.86, 0.66), vec3(1.0), 0.4);
        col += lit * through * mix(0.75, 1.15, in_) * (0.7 + 0.5 * bass * jump) * pow(ndv, 0.6) * (1.0 + 1.3 * uBackLayer);
        // The shuttle.
        float shot = abs(place.y * 0.04 - 6.0 * floor(place.y * 0.04 / 6.0 + 0.5) - 0.0);
        float run = abs(fract(place.x / 288.0 - 1.4 * (1.0 - sqrt(snare))) - 0.5);
        col += gold * jump * smoothstep(0.03, 0.4, snare) * smoothstep(0.10, 0.0, shot) * smoothstep(0.35, 0.5, run) * 1.4;
        float g = length(p.xy - ro.xy) - gGustAt;
        col += own * gGust * 0.7 * exp(-0.5 * g * g);
        col += own.brg * pow(1.0 - ndv, 4.0) * 0.4;
        col = mix(col, sky, 1.0 - exp(-mix(0.0016, 0.006, in_) * t * t));
    }
    fragColor = vec4(neonFinish(col, 1.2), 1.0);
}
