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
#define GLASS_ENVS (GLASS_ENV_BIT_FRACTAL)
//#include lib_glass

// Glass Pool: a pool shaken by the music until it stands up in towers.
//
// FRACTAL FAMILY: quasicrystals, as liquids make them (Faraday waves). Shake a dish and standing waves cross it from
// four, five or six sides at once; where they meet the water throws up peaks in patterns that have a symmetry but
// never repeat. Each wave comes again smaller by the golden ratio, so there are towers on the towers. The directions
// of the waves glide, so eightfold melts into tenfold into twelvefold, and every wave slides at its own pace, which
// rebuilds the pattern without ever cutting it.
//
// The floor is a mosaic laid by the same waves, zooming without end, and the light nets on it are what this very
// water would focus there (the light map's own determinant, in three wavelengths). The ceiling is ruled by the same
// directions: a multigrid, the drawing behind Penrose's tiles. Round the pool stand columns of falling water, beaded
// the way a jet is, and drops leap from the peaks. In the drop all the waves fall into step: one great twelvefold crystal
// of water, ring round ring of crests, seen from straight above.
//
// ---- audio ------------------------------------------------------------------
//
//   bass      the height of the towers
//   kick      a ring runs out from the middle through water, nets and ceiling
//   snare     every wave slides half a step, so peaks and hollows change places
//   hats      the light nets sharpen and split into colours
//   notes     each leaping drop is a note
//   mids      the waves slide; the columns run
//   pitch     the lamp behind the ceiling
//   build     a stage to a bar: another symmetry, higher towers, the eye climbs until it looks straight down
//   drop      the pool snaps into the twelvefold crystal; its crests rise ring after ring, outward, once a bar
//   section   the symmetry, the colours, the side
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Shaking      how hard the music drives the water: from near glass to leaping towers
//   TEXTURE  Fine waves   from one smooth set of waves to waves on waves and finer mosaics
//   FLOW     Slide        how far the waves slide apart and how fast the columns run; in the drop, which way it winds
//   TONE     Deep dye     from clear pale water over gold to dark dyed water with lit edges
//   BUILD    Towers       from round swells to thin spires
//   SPACE    Depth        from a shallow dish close by to a deep hall of water
//
// Speed runs the clocks. Complexity (Morph) sharpens and adds waves, Formula glides the symmetry on, Warp and
// Turbulence bend the wave fronts, Fractal strengthens the small waves, Spawn doubles the columns, Front layer lifts
// the water, Back layer raises the ceiling.
//
// Written from scratch; the caustic determinant is the family library's. No code was taken from any published shader.

#define GP_TAU 6.2831853
#define GP_STEPS 72
#define GP_WAVES 6
#define GP_INKS 24
#define GP_DROPS 14
#define GP_GOLD 1.618034
#define GP_RIM 4.3
#define GP_DOME 9.0

vec3 gInk[GP_INKS];
vec2 gDir[GP_WAVES];
float gAmp[GP_WAVES];
float gPh[GP_WAVES];
float gSum;
float gK;
vec3 gBeat;       // the three sizes of wave, each up while another is down
vec3 gEye;
float gHigh;      // over the highest crest
float gLift;      // how high the towers stand
float gSharp;     // how pointed
float gFine;      // the smaller waves
float gStep;      // how stepped the towers are
float gHump;      // the heap in the middle
float gSnap;      // 1 when the waves stand in step
float gCurl;      // how the crystal winds
float gMarch;     // the rings of crests on their way out
vec2 gRing;       // the kick: how far out, how strong
float gBend;
float gRun;
float gZoom;      // the mosaic's endless zoom, 0..1
float gCols;      // columns round the pool
float gColR;
float gColAt;
float gTop;
float gFloor;
float gWhat;      // map(): 0 water, 1 column
float gPast;      // map(): how high over the water, or under it
float gDown = 1.0; // how much longer the ray's way down to the highest crest is than the drop
float gOver = 1.0; // how far beyond the safe step the march dares to go over the water

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a
        + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * max(1.0 - abs(x - 4.0 - k), 0.0)
        + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * max(1.0 - abs(x - 8.0 - k), 0.0)
        + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * max(1.0 - abs(x - 12.0 - k), 0.0)
        + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * max(1.0 - abs(x - 16.0 - k), 0.0)
        + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * max(1.0 - abs(x - 20.0 - k), 0.0);
}

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** The water's height at p. */
float water(vec2 p) {
    float r2 = dot(p, p);
    vec2 q = (p + gBend * sin(1.7 * p.yx + vec2(gRun, 1.3 - gRun))) * gK;
    if (gCurl != 0.0) q = turn(gCurl * sqrt(r2)) * q;
    float a = 0.0;
    float b = 0.0;
    for (int i = 0; i < GP_WAVES; i++) {
        if (gAmp[i] <= 0.0) break;
        float x = dot(q, gDir[i]);
        a += gAmp[i] * cos(x + gPh[i]);
        b += gAmp[i] * cos(x * GP_GOLD * GP_GOLD - 1.7 * gPh[i]);
    }
    a = a / gSum * gBeat.x + b / gSum * gBeat.y;
    b = b / gSum * gBeat.z;
    // Peaks fill out to about one height, so it is a town of towers and not one spire; the middle stays a hollow.
    float e = pow(clamp((a + 0.30) / 1.05, 0.0, 1.0), gSharp) - 0.08;
    float r = sqrt(r2);
    float heap = (0.10 + gHump * exp(-0.13 * r2)) * (1.0 - 0.55 * exp(-2.2 * r2));
    if (gSnap > 0.0) heap = mix(heap, 0.66 + 0.30 * cos(1.9 * r - gMarch), gSnap);
    float h = gLift * heap * (e + gFine * b * (0.14 + e));
    // Terraces, as if the water stood up in storeys.
    h -= gStep * sin(GP_TAU * h * 6.0) / (GP_TAU * 6.0);
    float w = (r - gRing.x) * 2.6;
    h += gRing.y * exp(-w * w);
    // The pool ends in a rim; the hall's floor lies lower.
    return mix(h, -0.55, smoothstep(GP_RIM - 0.05, GP_RIM + 0.12, r));
}

float map(vec3 p) {
    // A sheet's distance: height over slope, taken as a bound.
    // Over every crest there is only the way down to the crests.
    gPast = p.y > gHigh ? 1.0 : p.y - water(p.xz);
    float d = p.y > gHigh ? (p.y - gHigh) * gDown + 0.04 : gOver * abs(gPast) / (1.0 + 1.15 * gLift * gK * mix(exp(-0.16 * dot(p.xz, p.xz)), 0.70, gSnap));
    gWhat = 0.0;
    // The columns: jets that pinch into beads as they fall.
    float l = length(p.xz);
    if ((abs(l - GP_RIM) - 0.145 - 3.2 * gColR) * 0.62 < d) {
        float w = GP_TAU / gCols;
        float a = atan(p.z, p.x) + 0.12 * gRun;
        float id = floor(a / w);
        a = (fract(a / w) - 0.5) * w;
        vec2 c = vec2(l * cos(a) - GP_RIM, l * sin(a));
        float y = p.y * 2.6 + gColAt + id * 1.7;
        // None stands in the eye's way.
        float out_ = length(gEye.xz);
        float near = smoothstep(1.0, 2.4, length(p - gEye));
        near *= 1.0 - smoothstep(1.0, 2.4, out_) * smoothstep(0.35, 0.80, dot(p.xz, gEye.xz) / max(l * out_, 0.01));
        c += 0.10 * vec2(sin(0.7 * y), cos(0.6 * y));
        float e = (length(c) - gColR * (1.0 + 0.42 * sin(y) + 0.16 * sin(2.618 * y + 1.0) + 1.6 * exp(-2.5 * abs(p.y))) * near) * 0.62 + 0.25 * (1.0 - near);
        if (e < d) { d = e; gWhat = 1.0; }
    }
    float e = (length(vec2(l - GP_RIM, p.y - 0.04)) - 0.13) * 0.9;
    if (e < d) { d = e; gWhat = 3.0; }
    return d;
}

/**
 * The plane of the waves at p, `px` across a pixel: x the sum of the waves, y the nearest ruled line, z a tile's
 * number; the sum's second derivatives in `hess`.
 */
vec3 lattice(vec2 p, float px, out vec3 hess) {
    vec3 o = vec3(0.0, 1e3, 0.0);
    hess = vec3(0.0);
    float all = 0.0;
    for (int n = 0; n < 3; n++) {
        // Three sizes at a time, one fading in as one fades out: a zoom that never ends.
        float x = float(n) - gZoom;
        float k = 2.0 * pow(GP_GOLD, x * 1.5);
        float on = smoothstep(-1.0, 0.0, x) * smoothstep(2.0, 1.0, x) * (n == 2 ? min(0.4 + 1.2 * gFine, 1.0) : 1.0);
        on *= smoothstep(2.5, 0.8, k * px);
        if (on <= 0.0) continue;
        for (int i = 0; i < GP_WAVES; i++) {
            if (gAmp[i] <= 0.0) break;
            float y = k * dot(p, gDir[i]) + gPh[i] * (1.0 + 0.3 * float(n));
            float c = cos(y) * gAmp[i] * on;
            o.x += c;
            hess -= c * k * k * 0.10 * vec3(gDir[i].x * gDir[i].x, gDir[i].y * gDir[i].y, gDir[i].x * gDir[i].y);
            float g = y / GP_TAU;
            float at = floor(g);
            o.y = min(o.y, abs(g - at - 0.5) * GP_TAU / k + (1.0 - on * gAmp[i]) * 0.25);
            if (n == 0) o.z += at * gAmp[i];
        }
        all += on * gSum;
    }
    o.x /= max(all, 0.3);
    return o;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float energy = clamp(uIntensity, 0.0, 2.0);
    float kick = clamp(sndShaped(SND_KICK_ENV), 0.0, 1.0) * min(energy, 1.4);
    float snare = clamp(sndShaped(SND_SNARE_ENV), 0.0, 1.0);
    float hat = clamp(sndShaped(SND_HAT_ENV), 0.0, 1.0);
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * energy;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_SECTION_BARS + phase;
    float climb = SND_CLIMB;
    float build = SND_IN_BUILD;
    float more = build * climb / (1.0 + 0.22 * climb);
    gSnap = SND_IN_DROP;
    vec3 T = uSoundTimeSped;
    gRun = 0.35 * T.y;

    float tone = 0.7 * (k3 - 0.5) + 0.14 * SND_SECTION_GLIDE + 0.07 * more + 0.22 * gSnap + 0.025 * SND_NOTE_TIME + 0.45;
    for (int i = 0; i < GP_INKS; i++) {
        vec3 c = clamp(pal(float(i) / float(GP_INKS) + tone), 0.0, 1.0);
        gInk[i] = mix(c, c * c * (1.5 - 0.5 * c), 0.8) + 0.015;
    }

    // ---- the waves: how many sides they come from, and each one's slide ----
    float s = mod(SND_SECTION_GLIDE + 0.14 * T.x + 3.0 * clamp(uFormula, 0.0, 1.0) + climb, 4.0);
    float into = smoothstep(0.2, 0.8, fract(s));
    vec4 sides = vec4(5.0, 4.0, 6.0, 3.0);
    float ma = sides[int(s) % 4];
    float mb = sides[(int(s) + 1) % 4];
    gSum = 0.0;
    for (int i = 0; i < GP_WAVES; i++) {
        float f = float(i);
        float g = 3.14159265 * mix(min(f / ma, 1.0), min(f / mb, 1.0), into) + 0.05 * T.x;
        // In step: six waves, thirty degrees apart, none of them early or late.
        g = mix(g, 3.14159265 * f / 6.0 + 0.05 * T.x, gSnap);
        gDir[i] = vec2(cos(g), sin(g));
        gAmp[i] = mix(mix(step(f, ma - 0.5), step(f, mb - 0.5), into), 1.0, gSnap);
        gSum += gAmp[i];
        gPh[i] = (1.0 - gSnap) * 2.4 * k2 * k2 * sin(T.y * (0.17 + 0.05 * f) + 2.4 * f) + 1.4 * (1.0 - gSnap) * snare * k2 * (mod(f, 2.0) * 2.0 - 1.0);
    }
    gK = mix(3.0, 4.8, k1) + 0.20 * more + (1.0 + 1.2 * k1) * gSnap;
    float swing = 0.55 * T.x + 1.5708 * more;
    gBeat = vec3(0.80 + 0.20 * cos(swing), 0.30 * sin(swing), cos(0.63 * swing + 1.0));
    // The snare turns the small crystal inside out within the great one.
    gBeat = mix(gBeat, vec3(0.86, 0.22 * sin(swing) - 0.55 * snare * k0, 1.0), gSnap);
    gMarch = GP_TAU * phase;
    gCurl = gSnap * 0.36 * (k2 - 0.5);
    gLift = (0.95 + 0.45 * k4) * (0.40 + 0.70 * k0 + (0.12 + 0.92 * k0) * bass) * (1.0 + 0.06 * more + 0.25 * gSnap) * (1.0 + 0.5 * uFrontLayer);
    gLift = clamp(gLift, 0.05 + 0.80 * gSnap, 2.2);
    gSharp = mix(0.6, 4.6, k4) + 1.2 * uMorph;
    gStep = 0.55 + 0.4 * k4;
    gFine = 0.06 + 1.10 * k1 + 0.16 * more + 0.35 * uFractal + 0.15 * uMorph;
    gHump = 1.0 + 0.20 * more;
    gRing = vec2(7.0 * (1.0 - kick), (0.05 + 0.42 * k0) * smoothstep(0.02, 0.4, kick) * (0.35 + 0.65 * kick));
    gBend = 0.10 * (uWarp + uTurbulence) + 0.05 * k2;
    gZoom = fract(0.06 * T.x + 0.02 * T.y);
    gCols = uSpawn > 0.0 ? 24.0 : 12.0;
    gColR = 0.12 * (1.0 + 0.3 * clamp(uSpawn, 0.0, 1.0));
    gColAt = 1.4 * T.y + 2.0 * (k2 - 0.5) * sin(0.6 * T.y);
    gTop = mix(3.0, 5.4, k5) * (1.0 + 0.5 * uBackLayer);
    gFloor = -mix(1.0, 3.2, k5) ;

    // ---- the eye ----
    float narrow = smoothstep(0.45, 1.0, uSceneView.x);
    float yaw = 0.09 * T.y + 1.3 * SND_SECTION_GLIDE + 0.45 * more;
    float lift = mix(0.62 + 0.26 * sin(0.25 * T.x), 1.20, 1.0 - exp(-0.62 * more));
    float dist = mix(3.5, 6.3, k5) + 0.7 * sin(0.21 * T.y + 1.0) + 0.30 * more;
    dist *= mix(1.35, 1.0, narrow) * (1.0 - 0.22 * uCamDolly);
    vec3 ro = dist * vec3(sin(yaw) * cos(lift), sin(lift), cos(yaw) * cos(lift));
    ro.y = max(ro.y, 1.05 * gLift + 0.35);
    // In the drop the eye hangs over the very middle, sinking and rising.
    vec3 over = vec3(sin(yaw) * 0.35, mix(4.0, 6.4, k5) * mix(1.35, 1.0, narrow) + 0.6 * sin(0.30 * T.x), cos(yaw) * 0.35);
    ro = mix(ro, over, gSnap);
    vec3 ta = vec3(0.0, 0.42 * gLift * (1.0 - gSnap), 0.0);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    float roll = 0.10 * sin(0.3 * T.y) + 0.16 * gSnap * T.y;
    uv = turn(roll) * uv;
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv + vec2(0.14 * sin(0.23 * T.y) * narrow * (1.0 - gSnap), 0.0), uCamFocal * mix(1.0, 0.85, gSnap))));
    ro += 0.15 * (uCamPos.x * rt + uCamPos.y * up) / (1.0 + length(uCamPos.xy));
    gEye = ro;
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));

    // ---- the water and the columns ----
    float high = gLift * (0.1 + gHump) * (1.0 + 0.8 * gFine) + gRing.y + 0.05;
    gHigh = high;
    float side = ro.y > water(ro.xz) ? 1.0 : -1.0;
    float t = 0.05;
    float end = 16.0;
    // From above, start at the highest crest or the columns' ring; from below, the basin's wall is the end.
    if (side > 0.0 && rd.y < 0.0) t = max(t, (gTop - ro.y) / rd.y);
    if (side < 0.0) {
        float dd = max(dot(rd.xz, rd.xz), 1e-5), b = dot(ro.xz, rd.xz);
        end = (-b + sqrt(max(b * b - dd * (dot(ro.xz, ro.xz) - 0.96 * GP_RIM * GP_RIM), 0.0))) / dd;
    }
    float what = -1.0;
    gDown = rd.y < 0.0 ? 1.25 / max(-rd.y, 1.0e-3) : 1.0e3;
    gOver = 1.6;
    float back = t, high0 = side;
    int most = int(clamp(uSteps * 0.9, 26.0, float(GP_STEPS)));
    for (int i = 0; i < GP_STEPS; i++) {
        if (i >= most || t > end) break;
        vec3 q = ro + rd * t;
        if (rd.y > 0.0 ? q.y > max(high, gTop) : q.y < gFloor) break;
        float d = map(q);
        if (gPast * side < 0.0 && i > 0) {
            // It went through: back to where the two last heights say the water is, or just before.
            float way = t - back;
            t = back + 0.97 * way * high0 / (high0 - gPast);
            continue;
        }
        back = t;
        high0 = gPast;
        if (d < px * t * 0.8 + 0.0006) { what = gWhat; break; }
        t += d * 0.80;
    }
    // Outside the rim the floor of the hall is solid.
    if (what == 0.0 && dot((ro + rd * t).xz, (ro + rd * t).xz) > 19.0) what = 2.0;

    // ---- the leaping drops ----
    gDown = 1.0;
    gOver = 1.0;
    float dT = what >= 0.0 ? t : 1e3;
    vec3 dN = vec3(0.0);
    float dId = 0.0;
    for (int i = 0; i < GP_DROPS; i++) {
        float f = float(i);
        float u = fract(0.22 * T.x + f * 0.618);
        float R = 0.55 + 1.7 * fract(f * 0.382 + 0.1);
        float g = f * 2.39996 + 0.06 * T.y;
        vec3 c = vec3(R * cos(g), 0.1 + (1.0 + 0.9 * k0) * 3.0 * u * (1.0 - u), R * sin(g));
        if (side < 0.0) c.y = mix(gFloor, 0.0, u);
        float r = (0.05 + 0.055 * fract(f * 0.754)) * smoothstep(0.0, 0.1, u) * smoothstep(1.0, 0.9, u) * smoothstep(0.5, 1.6, length(c - ro));
        vec2 h = glassSphere(ro, rd, c, r);
        if (h.x > 0.0 && h.x < dT) { dT = h.x; dId = f; dN = (ro + rd * h.x - c) / r; }
    }
    bool drop_ = dN != vec3(0.0);

    // ---- what this pixel looks at next ----
    vec3 p = ro + rd * (drop_ ? dT : (what < 0.0 ? 0.0 : t));
    vec3 n = vec3(0.0, 1.0, 0.0);
    vec3 d1 = rd;      // the straighter way
    vec3 d2 = rd;      // the mirrored way
    float fr = 0.0;
    float crest = 0.0;
    if (drop_) {
        n = dN;
        d1 = normalize(rd - 1.4 * n * abs(dot(rd, n)));
        d2 = reflect(rd, n);
        fr = glassFresnel(max(-dot(n, rd), 0.0), 1.33);
    } else if (what >= 0.0) {
        if (what != 2.0) {
            n = vec3(0.0);
            for (int i = min(int(uLife), 0); i < 4; i++) {
                vec3 o = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
                vec3 q = p + o * (0.8 * px * t + 0.003);
                // The sheet's own signed height, not its bound: the way up is always up.
                float d = map(q);
                n += o * (what < 0.5 ? gPast : d);
            }
            n = unitOr(n, -rd);
        }
        if (what < 0.5) n *= side;
        float ndv = max(-dot(n, rd), 0.0);
        fr = glassFresnel(ndv, glassIor(1.33));
        d1 = refract(rd, n, side > 0.0 || what > 0.5 ? 1.0 / 1.33 : 1.33);
        d2 = reflect(rd, n);
        if (dot(d1, d1) < 0.01) { d1 = d2; fr = 0.0; }
        crest = clamp(p.y / max(1.0 * gLift, 0.2), 0.0, 1.0);
    }

    // ---- floor and ceiling: one lattice, looked at twice ----
    float lampY = clamp(SND_PITCH_HEIGHT, 0.0, 1.0);
    vec3 lamp = normalize(vec3(0.5, 0.9 + 0.5 * lampY, 0.35));
    vec3 seen[2];
    for (int i = 0; i < 2; i++) {
        vec3 d = i == 0 ? d1 : d2;
        bool roof = d.y > 0.0 && !(side < 0.0 && what < 0.0);
        bool solid = i == 0 && what == 2.0;
        // The dome over the hall, or the basin: its floor, or its wall unrolled.
        float far_;
        vec2 g;
        float tilt;
        if (solid) {
            far_ = 0.0;
            g = p.xz;
            tilt = abs(rd.y);
            roof = true;
        } else if (roof || side > 0.0 && what < 0.0 || dot(p.xz, p.xz) > 20.0) {
            roof = true;
            vec3 sc = vec3(1.0, GP_DOME / gTop, 1.0);
            vec3 a = p * sc, e = d * sc;
            float ee = dot(e, e), b = dot(a, e);
            far_ = (-b + sqrt(max(b * b - ee * (dot(a, a) - GP_DOME * GP_DOME), 0.0))) / ee;
            vec3 h = a + e * far_;
            g = 1.5 * h.xz / (1.0 + max(h.y, 0.0) / GP_DOME);
            tilt = max(abs(dot(d, normalize(h * sc))), 0.15);
        } else {
            far_ = (gFloor - p.y) / min(d.y, -1e-3);
            float dd = max(dot(d.xz, d.xz), 1e-5), b = dot(p.xz, d.xz);
            float wall = (-b + sqrt(max(b * b - dd * (dot(p.xz, p.xz) - GP_RIM * GP_RIM), 0.0))) / dd;
            vec3 h = p + d * min(far_, wall);
            g = h.xz * (wall < far_ ? 1.0 + (h.y - gFloor) / GP_RIM : 1.0);
            tilt = wall < far_ ? 0.7 : max(-d.y, 0.1);
            far_ = min(far_, wall);
        }
        float all = far_ + (what >= 0.0 || drop_ ? t : 0.0);
        float wide = px * all / tilt * (what >= 0.0 ? 1.8 : 1.0);
        float r = length(g);
        // The kick passes through them too.
        float w = (r - gRing.x) * 1.4;
        float wave = exp(-w * w) * gRing.y;
        g *= 1.0 - 0.35 * wave;
        vec3 hess;
        vec3 l = lattice(g * (roof ? 0.40 : 1.05), wide * (roof ? 0.40 : 1.05), hess);
        float band = 0.5 + 0.5 * cos(7.0 * l.x + 2.0 * gRun);
        float tile = fract(l.z * 0.382);
        float line_ = smoothstep(2.0, 0.5, l.y / max(wide * 0.6, 0.012));
        vec3 c;
        if (roof) {
            // Ruled ribs with glass between them, a lamp behind.
            c = mix(ink(0.02 + 0.10 * tile), ink(0.30 + 0.08 * tile), smoothstep(0.35, 0.65, tile)) * (0.10 + 0.55 * band * smoothstep(0.0, 0.25, l.y));
            c += ink(0.55) * line_ * 0.22 + ink(0.45) * 0.10 * exp(-5.0 * l.y);
            vec2 at = g - 5.0 * vec2(0.6, 0.4) * (1.2 - lampY);
            c *= 0.45 + 1.3 * exp(-0.05 * dot(at, at));
            c *= solid ? 0.8 : 1.0;
        } else {
            // Mosaic, and the net of light this water throws on it.
            float step_ = floor(3.5 * l.x + 0.5);
            float edge = abs(fract(3.5 * l.x) - 0.5) * 2.0;
            c = mix(ink(0.60 + 0.07 * step_ + 0.10 * gSnap * sin(2.2 * r - gMarch)), ink(0.78 + 0.05 * step_ + 0.18 * gSnap), band) * (0.12 + 0.42 * smoothstep(0.05, 0.55, edge));
            float sharp = mix(0.20, 0.10, max(hat, gSnap));
            float focus = 0.8 + 0.4 * bass + 0.8 * wave;
            vec3 net = glassCausticRGB(hess, focus, glassSpread(0.10 + 0.16 * hat), sharp);
            net *= sqrt(net);
            c += net / (1.0 + 1.5 * net) * mix(ink(0.05 + 0.10 * tile), vec3(1.0, 0.92, 0.75), 0.16) * 1.25;
            c *= mix(0.50, 0.95, gSnap) * (0.45 + 0.75 * exp(-0.05 * r * r));
            // Water dyes what is seen through it.
            float deep = far_ * (0.10 + 0.32 * k3);
            c = c * exp(-deep * (1.0 - 0.75 * ink(0.62))) + ink(0.62) * 0.16 * (1.0 - exp(-deep));
        }
        c += ink(0.10) * wave * 0.9;
        seen[i] = c;
    }

    vec3 col;
    if (drop_) {
        float note = sndChroma(mod(dId * 7.0, 12.0));
        float ndv = max(-dot(n, rd), 0.0);
        vec3 c = ink(0.04 + 0.08 * mod(dId, 4.0));
        col = seen[0] * (0.7 + 0.5 * ndv) + seen[1] * fr * 2.0 + c * (sqr(1.0 - ndv) * 1.1 + 0.9 * note * note);
        col += pow(max(dot(n, normalize(lamp - rd)), 0.0), 100.0) * 1.5;
    } else if (what < 0.0 || what == 2.0) {
        col = seen[0];
    } else {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        vec3 film = ink(0.98 + 0.20 * (1.0 - ndv) + 0.22 * crest);
        // Storey by storey the towers change dress, like enamel laid in bands.
        float storey = floor(p.y * 6.0 + 0.5);
        if (what < 0.5) film = mix(film, ink(0.34 + 0.07 * storey), (0.5 - 0.5 * cos(2.4 * storey)) * 0.85 * smoothstep(0.6, 0.15, px * t * 6.0));
        // Inlay: the same waves twice smaller again, drawn as threads on every storey.
        float inlay = 0.0;
        if (what < 0.5) {
            vec2 q = p.xz * gK * 6.854;
            float v = 0.0;
            for (int i = 0; i < GP_WAVES; i++) v += gAmp[i] * cos(dot(q, gDir[i]) + gPh[i]);
            v /= gSum;
            inlay = smoothstep(0.16, 0.05, abs(v - 0.12)) * smoothstep(0.35, 0.08, px * t * gK * 2.2) * smoothstep(0.08, 0.35, crest) * k1 * 1.6;
            film *= 0.45 + 0.85 * max(dot(n, lamp), 0.0) + 0.25 * v;
        }
        float thin = what > 0.5 ? 0.55 : 0.85 * smoothstep(0.05, 0.60, crest);
        col = mix(seen[0], seen[0] * 0.30 + film * (0.20 + 0.45 * ndv), thin);
        col += seen[1] * clamp(fr * 1.7 + 0.10, 0.0, 1.0);
        // Light held in the thin crests, contour after contour.
        float ring = abs(fract(p.y * 6.0 + 0.5) - 0.5) * 2.0;
        float fade = smoothstep(0.35, 0.05, px * t * 6.0);
        if (what < 1.5) col += film * smoothstep(0.75, 0.97, ring) * fade * (0.10 + 0.75 * crest) * (0.5 + 0.8 * mids);
        col += film * pow(1.0 - ndv, 3.0) * (what > 0.5 ? 0.9 : 0.55);
        if (what > 2.5) {
            // The rim carries the spectrum, once up each side.
            float at = abs(atan(p.z, p.x)) / 3.14159265;
            col += ink(0.04 + 0.35 * at) * (0.12 + 1.3 * min(sndSpectrum(0.05 + 0.85 * at), 1.0)) * (0.5 + 0.5 * ndv);
        }
        if (what < 0.5) col += mix(film, vec3(1.0, 0.96, 0.88), 0.5) * pow(crest, 3.0) * (0.35 + 0.8 * bass);
        col = mix(col, mix(ink(0.12), vec3(1.0, 0.95, 0.85), 0.5) * (0.45 + 0.5 * ndv + 0.5 * hat), min(inlay, 1.0) * 0.75);
        vec3 h = normalize(lamp - rd);
        float sp = max(dot(n, h), 0.0);
        col += vec3(1.0, 0.95, 0.86) * (pow(sp, 220.0) * 0.45 + pow(sp, 30.0) * 0.12) * (1.0 - 0.5 * gSnap);
        float w = (length(p.xz) - gRing.x) * 2.6;
        if (what != 1.0) col += film * exp(-w * w) * gRing.y * 1.6;
    }
    col = max(col, 0.0) * 1.8;
    float m = max(max(col.r, col.g), col.b);
    col *= (1.0 - exp(-1.5 * m)) / max(m, 1e-3);
    fragColor = vec4(grade(col), 1.0);
}
