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
//#include lib_foam

// Foam Coral: the spiral reef. One endless frilled sheet winds up out of the sea bed round a throat with no bottom, and
// a living pattern crawls over it: spots that stretch to stripes, stripes that close to a labyrinth.
//
// GEOMETRY: Dini's surface, the pseudosphere drawn out along a screw. It is curved like a saddle everywhere, which is
// the shape of coral and lettuce, whose edge grows faster than the middle; past its rim it has to ruffle, and the
// ruffles ruffle again, twice as many at each step out.
// FRACTAL: Turing's pattern at three sizes at once, each living in the gaps of the last. A reaction needs a memory, so
// here it is a sum of waves of one length, which is what such a pattern is: all directions give a labyrinth, one
// direction stripes, a raised threshold spots. It is one field in space, so reef, floor and water share it.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         the cups open and the frill swells
//   kick         a wave runs up the throat and out over every rim, and on through the sea bed and the water
//   snare        the frill gathers into twice as many folds and lets go
//   hats         the tips of the frill light up
//   notes        each turn of the screw is a note of the octave and glows while it sounds
//   mids         the pattern crawls, the screw turns
//   verse        the pattern goes from spots to stripes, a step to a bar, and the eye goes round
//   build        a stage to a bar: the sheet unwinds and stretches tall; the labyrinth closes; the eye goes under the
//                rims; the frill doubles; the cups shut to horns; and round again
//   drop         the eye is over the throat looking in: the screw is a rose without end, turning down into itself
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Surge, TEXTURE Skin pattern, FLOW Current, TONE Flesh and glow, BUILD Frill, SPACE Winding
//
// Speed runs the clocks. Complexity (Morph) moves the pattern on from spots to labyrinth, Warp and Turbulence bend the
// current, Intensity the light. Spawn grows a second reef beside the first, Fractal deepens the small patterns, Front
// layer opens the cups, Back layer the domes on the sea bed, Detail the steps.
//
// Written from the equations; no code was taken from any published shader.

#define CO_TAU 6.2831853
#define CO_STEPS 80
#define CO_INKS 24
#define CO_FAR 16.0

vec3 gInks[CO_INKS];
float gHue;
float gPitch;    // the screw's climb in one turn
float gCup;      // how deep the cups are
float gEdge;     // where the sheet ends
float gFrill;
float gFolds;    // 0 seven folds .. 1 fourteen
float gSpin;
float gTop;
float gLow;
float gTaper;
float gSwell;    // the kick's wave: where it is, how strong
float gSwellOn;
float gAlign;    // the pattern: 0 every direction .. 1 one
float gSpots;
float gFine;
float gSize;
float gCurl;     // how far the current drags the frill round
float gCrawl;
float gWarpA;
float gDomes;
float gTwin;
float gSway;
vec3 gHit;       // rho, turn, which body

float coSat(float x) { return clamp(x, 0.0, 1.0); }
mat2 coRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** The inks, once round, worked out once a pixel. */
void coMix() {
    for (int i = 0; i < CO_INKS; i++) {
        float t = float(i) / float(CO_INKS);
        float h = gHue + 0.11 * sin(CO_TAU * t) + 0.40 * smoothstep(0.52, 0.62, t) * smoothstep(0.98, 0.88, t);
        vec3 c = 0.5 + 0.5 * cos(CO_TAU * (vec3(0.0, 0.35, 0.66) + h));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.75);
        gInks[i] = mix(c, pal(h), mix(0.28, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
}

vec3 coInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInks[0], gInks[1], gInks[2], gInks[3]) * a + mat4x3(gInks[4], gInks[5], gInks[6], gInks[7]) * b + mat4x3(gInks[8], gInks[9], gInks[10], gInks[11]) * c + mat4x3(gInks[12], gInks[13], gInks[14], gInks[15]) * d + mat4x3(gInks[16], gInks[17], gInks[18], gInks[19]) * e + mat4x3(gInks[20], gInks[21], gInks[22], gInks[23]) * f;
}

/** The living pattern at x: value (about -1..1, its zero line the border) and slope, at three sizes. px fades the small. */
vec4 coSkin(vec3 x, float px, out float fine) {
    // The current: warp fed by warp.
    x += gWarpA * sin(1.3 * x.yzx + vec3(0.0, 2.0, 4.0) + 0.7 * gCrawl);
    x += 0.5 * gWarpA * sin(2.9 * x.zxy + vec3(1.0, 5.0, 3.0) - 0.5 * gCrawl);
    vec4 sum = vec4(0.0);
    float size = gSize;
    float keep = 1.0;
    fine = 0.0;
    for (int k = 0; k < 3; k++) {
        vec4 s = vec4(0.0);
        for (int i = 0; i < 7; i++) {
            float fi = float(i);
            // Directions spread evenly over a half ball, gathered toward one axis for stripes.
            float z = (fi + 0.5) / 7.0;
            float a = 2.39996 * fi + float(k);
            vec3 d = vec3(sqrt(1.0 - z * z) * vec2(cos(a), sin(a)), z);
            d = normalize(mix(d, vec3(0.25, 0.95, 0.15) * sign(d.y + 0.01), gAlign * (k == 0 ? 1.0 : 0.4)));
            float ph = size * dot(d, x) + 1.7 * fi * fi + gCrawl * (0.35 + 0.13 * fi) * (mod(fi, 2.0) * 2.0 - 1.0);
            s.x += cos(ph);
            s.yzw -= d * sin(ph);
        }
        s *= vec4(0.42, vec3(0.42 * size));
        float seen = keep * smoothstep(0.75, 0.25, px * size);
        if (k == 0) {
            s.x -= gSpots;
            sum = s;
        } else {
            // The small ones live inside the plates of the large.
            float room = smoothstep(0.25, 0.9, abs(sum.x));
            fine += s.x * seen * room;
            sum.yzw += s.yzw * seen * room * 0.22;
        }
        keep *= gFine;
        size *= 2.9;
        if (keep < 0.05 || px * size > 0.8) break;
    }
    return sum;
}

/** One reef: Dini's surface with a frill, standing at the origin. Its distance, and where on it. */
float coReef(vec3 p, out vec3 at) {
    float r = length(p.xz);
    float a = atan(p.z, p.x) + gSpin;
    float rho = max(r / 1.15, 0.02);
    float in_ = min(rho, 0.999);
    float q = sqrt(1.0 - in_ * in_);
    // The tractrix, and past its rim a lip that rolls out.
    float f = gCup * (q + log((1.0 - q) / in_ + 1e-5));
    float over = max(rho - 0.85, 0.0);
    f -= 0.55 * over * over;
    float g = gCup * q / in_ + 1.1 * over;
    // The frill: seven folds, on them fourteen, on them twenty-eight, each beginning farther out.
    float w1 = smoothstep(0.25, 1.35, rho), w2 = smoothstep(0.60, 1.50, rho), w3 = smoothstep(0.95, 1.65, rho);
    float b = a + (0.05 + 0.35 * gCurl) * sin(3.0 * rho + gSway) + gCurl * max(rho - 0.4, 0.0);
    float s7 = sin(7.0 * b), s14 = sin(14.0 * b + 1.0), s28 = sin(28.0 * b + gSway), s56 = sin(56.0 * b - gSway);
    float fr = w1 * w1 * 0.26 * s7 * (1.0 - 0.6 * gFolds) + w2 * (0.09 + 0.12 * gFolds) * s14 + w3 * (0.060 * s28 + 0.022 * w3 * s56);
    fr *= gFrill;
    float x0 = rho - gSwell;
    fr += gSwellOn * 0.22 * exp(-30.0 * x0 * x0);
    // Which turn of the screw is nearest.
    float turn = a / CO_TAU;
    float y = p.y - f - fr;
    float n = floor(y / gPitch - turn + 0.5);
    n = clamp(n, ceil(gLow - turn), floor(gTop - turn));
    float th = n + turn;
    float d = y - gPitch * th;
    // The turns grow smaller to the top and end in a point.
    float whole = smoothstep(gTop, gTop - 0.45, th) * smoothstep(gLow, gLow + 0.45, th);
    float edge = gEdge * mix(1.0, 1.0 - gTaper, smoothstep(gLow + 0.8, gTop, th)) * sqrt(whole) + 0.05 * s14 + 0.03 * s28 + 0.012 * s56;
    float steep = sqrt(1.0 + g * g + 2.6 * gFrill * gFrill * w1 * w1 + 0.03 / (r * r + 0.02));
    float thick = mix(0.024, 0.006, smoothstep(edge - 0.30, edge, rho));
    d = abs(d) / steep - thick;
    at = vec3(rho / edge, th, sign(y - gPitch * th));
    return max(d, (rho - edge) * 0.8);
}

float coFloor(vec2 q) {
    vec2 w = q + 0.5 * sin(0.7 * q.yx + vec2(0.0, 1.3));
    float h = sin(1.05 * w.x) * sin(0.95 * w.y + 0.6) + 0.45 * sin(2.3 * w.x + 1.0) * sin(2.1 * w.y);
    h = h > 0.0 ? sqrt(h + 0.01) - 0.1 : 0.6 * h;
    float r = length(q);
    float ring = r - gSwell * 3.4;
    return -2.05 + gDomes * h * smoothstep(0.7, 3.0, r) + 0.20 * gSwellOn * exp(-5.0 * ring * ring);
}

float coMap(vec3 p) {
    float d = (p.y - coFloor(p.xz)) * 0.72;
    gHit = vec3(0.0, 0.0, 2.0);
    for (int i = 0; i < 2; i++) {
        if (i == 1 && gTwin <= 0.0) break;
        float s = i == 0 ? 1.0 : 0.62 * gTwin;
        vec3 q = (p - (i == 0 ? vec3(0.0) : vec3(2.6, -1.0, 1.4))) / s;
        // Its bounding barrel.
        float out_ = max(length(q.xz) - 2.35 * gEdge / 1.5, max(q.y - gPitch * gTop - 0.7, gPitch * gLow - 2.0 - q.y)) * s;
        if (out_ > 0.25) { d = min(d, out_); continue; }
        vec3 at;
        float e = coReef(q, at) * s * 0.62;
        if (e < d) { d = e; gHit = vec3(at.xy, at.z * 0.5); }
    }
    return d;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = coSat(uKnob[0]), k1 = coSat(uKnob[1]), k2 = coSat(uKnob[2]);
    float k3 = coSat(uKnob[3]), k4 = coSat(uKnob[4]), k5 = coSat(uKnob[5]);
    float kick = coSat(sndShaped(SND_KICK_ENV));
    float snare = coSat(sndShaped(SND_SNARE_ENV));
    float hat = coSat(0.7 * sndShaped(SND_HAT_ENV) + 0.35 * sndLevel(SND_TREBLE_ATT));
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;

    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = coSat(SND_BAR_PHASE);
    float ease = smoothstep(0.0, 0.42, phase);
    float bars = SND_BAR_COUNT + ease;
    float on2 = SND_IN_BUILD;
    // Each stage of the build swells in and gives way; past the last they are gone through backwards.
    float at5 = 4.0 - abs(mod(SND_CLIMB, 8.0) - 4.0);
    float c0 = on2 * coSat(SND_CLIMB);
    float c1 = on2 * coSat(SND_CLIMB - 1.0);
    float c2 = on2 * smoothstep(1.0, 2.0, at5) * (1.0 - smoothstep(3.0, 4.0, at5));
    float c3 = on2 * smoothstep(2.0, 3.0, at5);
    float c4 = on2 * smoothstep(3.0, 4.0, at5);
    float drop = SND_IN_DROP;
    float verse = 1.0 - max(on2, drop);

    gHue = 0.02 + 0.9 * (k3 - 0.5) + 0.010 * mt + 0.09 * verse * sin(1.5708 * bars) + 0.21 * SND_SECTION_GLIDE + 0.13 * c1 + 0.16 * c3 + 0.36 * drop;
    coMix();

    // The screw and its frill.
    float wind = mix(0.42, 1.25, k5);
    gPitch = wind * (1.0 + 0.75 * c0 - 0.35 * c2 + 0.35 * c4) * (1.0 - 0.72 * drop) + 0.05 * sin(0.5 * bt) * (1.0 - drop);
    gCup = (0.34 + 0.16 * bass * (0.3 + 1.4 * k0) + 0.5 * c4 + 0.45 * drop) * (1.0 + 0.5 * uFrontLayer);
    gEdge = 1.55 + 0.12 * bass - 0.25 * c4 + 0.25 * drop;
    gFrill = (0.25 + 1.5 * k4) * (0.85 + 0.35 * bass) * (1.0 - 0.55 * c4);
    gFolds = coSat(0.9 * c3 + 0.9 * snare * (0.3 + k0) + max(k4 - 0.6, 0.0));
    gSpin = 0.20 * mt + 0.10 * bt + (1.0 + drop) * 0.12 * mids;
    gSway = 0.9 * mt;
    gTop = 1.9 + 0.8 * c0 + 0.6 * drop;
    gLow = -3.0 - 4.0 * drop;
    gTaper = 0.55 + 0.33 * drop;
    gSwell = 1.9 * (1.0 - kick);
    gSwellOn = smoothstep(0.02, 0.4, kick) * 2.0 * k0;
    gTwin = coSat(uSpawn);
    gDomes = 0.55 * (1.0 + 0.8 * uBackLayer);

    // The pattern: spots, stripes, labyrinth, and on.
    float form = verse * (0.5 + 0.5 * sin(1.5708 * bars + 0.8)) + on2 * (0.4 + 0.6 * coSat(SND_CLIMB - 0.5)) + 1.4 * uMorph;
    gSpots = 0.62 * (1.0 - coSat(form)) + 0.25 * drop * sin(1.5708 * bars);
    gAlign = coSat(0.95 * exp(-16.0 * (fract(0.5 * form) - 0.25) * (fract(0.5 * form) - 0.25)) - 0.2 * drop);
    gFine = coSat(0.10 + 1.0 * k1 + 0.3 * uFractal);
    gSize = mix(8.0, 19.0, k1);
    gCurl = 1.9 * k2 * k2;
    gCrawl = 0.55 * mt + 0.25 * bt;
    gWarpA = 0.02 + 0.62 * k2 * k2 + 0.10 * clamp(uWarp + uTurbulence, 0.0, 2.0) + 0.05 * mids;

    // The eye goes round the reef, high and low; under the rims in the third stage; over the throat in the drop.
    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float yaw = 0.21 * mt + 0.5 * SND_SECTION_GLIDE + 0.15 * (uCamTravel - uTime);
    float high = 0.85 + 0.75 * sin(0.37 * bt + 0.5) - 0.3 * c0 - 1.7 * c2 + 0.9 * c3 * (1.0 - c4);
    float dist = (3.6 + 0.7 * sin(0.29 * mt) - 0.9 * c2 - 0.6 * c3 + 0.9 * c4) * mix(1.35, 1.0, smoothstep(0.45, 1.0, narrow));
    vec3 ro = vec3(dist * sin(yaw), high, dist * cos(yaw));
    vec3 ta = vec3(0.0, 0.25 * gPitch * gTop - 0.30 + 0.5 * c2, 0.0);
    float over = 2.15 + 0.45 * cos(1.5708 * bars);
    float lean = 0.55 + 0.45 * sin(1.5708 * bars);
    vec3 roD = vec3(lean * sin(yaw * 1.7), over, lean * cos(yaw * 1.7)) * mix(1.25, 1.0, smoothstep(0.45, 1.0, narrow));
    ro = mix(ro, roD, drop);
    ta = mix(ta, vec3(0.0, 0.0, 0.0), drop);
    ro.y = max(ro.y, coFloor(ro.xz) + 0.35);
    ro *= 1.0 - 0.15 * uCamDolly;
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(normalize(vec3(-0.6 * drop * sin(yaw), 1.0, -0.6 * drop * cos(yaw))), fw));
    vec3 up = cross(fw, rt);
    float roll = 0.18 * sin(0.23 * mt) + 0.35 * c3 * (1.0 - c4);
    vec3 v = uCamBasis * normalize(vec3(uv, uCamFocal * mix(0.95, 0.72, drop)));
    v.xy = coRot(roll) * v.xy;
    vec3 rd = normalize(mat3(rt, up, fw) * v);
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));

    float t = 0.05;
    bool hit = false;
    float haze = 0.0;
    int most = int(clamp(uSteps * 0.85, 36.0, float(CO_STEPS)));
    for (int i = 0; i < CO_STEPS; i++) {
        if (i >= most || t > CO_FAR) break;
        float d = coMap(ro + rd * t);
        if (d < 0.0008 + 0.7 * px * t) { hit = true; break; }
        haze += exp(-9.0 * d) * step(gHit.z, 1.5);
        t += min(d, 1.2);
    }
    vec3 at = gHit;
    vec3 p = ro + rd * t;
    vec3 n = vec3(0.0, 1.0, 0.0);
    if (hit) {
        n = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 o = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += o * coMap(p + o * (0.9 * px * t + 0.0015));
        }
        n = normalize(n + 1e-6);
    }
    bool bed = at.z > 1.5;

    // The one pattern, on whatever this pixel came to: the sheet, the bed, or the far water.
    vec3 x = !hit ? rd * vec3(1.0, 0.8, 1.0) * 1.5 + vec3(0.0, 0.12 * gCrawl, 0.0) : (bed ? p * 0.62 : p);
    float fine;
    vec4 skin = coSkin(x, hit ? px * t * (bed ? 1.6 : 1.0) : 0.55 * px, fine);
    float w = 0.05 + 9.0 * px * (hit ? t : 1.0);
    float plate = smoothstep(-w, w, skin.x);
    float line = smoothstep(0.16 + w, 0.02, abs(skin.x));
    float dots = smoothstep(0.15, 0.5, fine) * gFine;
    float thread = smoothstep(0.30, 0.04, abs(fine - 0.15)) * step(1e-4, abs(fine)) * gFine;
    float cuts = smoothstep(-0.12, -0.45, fine) * gFine;

    vec3 col;
    vec3 sun = normalize(vec3(-0.45, 0.8, 0.35));
    vec3 deep = coInk(0.70) * vec3(0.05, 0.07, 0.12);
    // The water: the pattern far off, in slow light, and beams from above.
    float beams = pow(0.5 + 0.5 * sin(9.0 * atan(rd.x, rd.z) + 2.0 * sin(3.0 * rd.y + 0.4 * gCrawl) + 0.6 * gCrawl), 3.0) * smoothstep(-0.3, 0.7, rd.y);
    if (!hit) {
        float rise = smoothstep(-0.5, 0.8, rd.y);
        col = mix(coInk(0.72), coInk(0.05), plate) * (0.07 + 0.30 * plate * rise);
        col += coInk(0.62) * line * 0.45;
        col += coInk(0.80) * (dots * 0.08 + thread * 0.20 * (0.3 + plate)) + coInk(0.66) * beams * 0.22;
        float wave = length(vec2(atan(rd.x, rd.z), rd.y)) - 2.2 * (1.0 - kick);
        col += coInk(0.15) * gSwellOn * 0.30 * exp(-22.0 * wave * wave) * (0.4 + line);
    } else {
        // Relief: plates stand up, valleys between them.
        vec3 g = skin.yzw - dot(skin.yzw, n) * n;
        float bump = (0.016 + 0.030 * k1) * exp(-1.5 * skin.x * skin.x);
        vec3 nb = normalize(n - g * bump * 2.2);
        float ndv = clamp(-dot(nb, rd), 0.0, 1.0);
        float fr = pow(1.0 - ndv, 3.0);
        float key = max(dot(nb, sun), 0.0);
        float wrap = 0.5 + 0.5 * dot(nb, sun);
        float thin = sqr(max(dot(rd, sun), 0.0));
        vec3 h = normalize(sun - rd);
        float spec = pow(max(dot(nb, h), 0.0), 48.0);
        if (bed) {
            float r = length(p.xz);
            vec3 a = mix(coInk(0.72) * 0.18, coInk(0.03 + 0.05 * p.y) * 0.75, plate);
            col = a * (0.20 + 0.75 * wrap) + coInk(0.60) * line * (0.35 + 0.5 * mids) + coInk(0.85) * dots * 0.45 * plate;
            col *= 1.0 - 0.45 * cuts * plate;
            // The reef's own shade, and light through the water.
            col *= 0.35 + 0.65 * smoothstep(0.4, 2.8, r);
            col *= 0.65 + 0.9 * pow(0.5 + 0.5 * sin(3.0 * p.x + 2.0 * sin(2.0 * p.z + gCrawl)) * sin(2.6 * p.z - gCrawl), 3.0);
            float ring = r - gSwell * 3.4;
            col += coInk(0.15) * gSwellOn * 0.8 * exp(-9.0 * ring * ring) * (0.3 + line);
            col += (0.4 + coInk(0.6)) * spec * 0.35;
        } else {
            float rho = coSat(at.x), turn = at.y;
            float chroma = sndChroma(mod(floor(turn * 3.0 + 24.0), 12.0));
            float lit = chroma * chroma * (0.3 + 1.4 * k0);
            bool under = at.z < 0.0;
            float hue = 0.17 * turn + 0.34 * rho * rho + (under ? 0.45 : 0.0);
            vec3 a = coInk(hue);
            vec3 b = coInk(hue + 0.62);
            vec3 body = mix(b * 0.26, a, plate * (0.75 + 0.25 * k3));
            body = mix(body, coInk(hue + 0.30), dots * plate * 0.75);
            body *= 1.0 - 0.55 * cuts * plate;
            // The underside is all gills, twice as many past the middle.
            if (under) {
                float a7 = (atan(p.z, p.x) + gSpin) * 7.0 * 4.0 * (rho > 0.55 ? 2.0 : 1.0);
                float gill = 0.5 + 0.5 * cos(a7 + 3.0 * sin(6.0 * rho + 0.5 * gCrawl));
                body = mix(b * 0.10, mix(a, coInk(hue + 0.2), rho), gill * gill);
                line *= 0.25;
            }
            col = body * (0.13 + 0.60 * wrap * wrap + 0.35 * key);
            // Light comes through the sheet, more of it where it is thin.
            col += body * mix(a, vec3(1.0, 0.6, 0.4), 0.4) * thin * (0.4 + 1.2 * rho) * (0.4 + k3);
            col *= mix(0.16, 1.0, smoothstep(0.05, 0.75, rho));
            // The borders of the pattern glow, more in the turn whose note sounds.
            vec3 glow = mix(coInk(hue + 0.75), vec3(1.0, 0.95, 0.85), 0.25);
            col += glow * line * (0.22 + 0.45 * mids + 1.5 * lit) * (0.35 + 0.9 * k3);
            col += a * lit * 0.35;
            // The tips.
            float tip = smoothstep(0.955, 0.985, at.x);
            float pearl = 0.55 + 0.45 * cos(56.0 * (atan(p.z, p.x) + gSpin));
            col = mix(col, mix(coInk(hue + 0.70), vec3(1.0, 0.92, 0.80), 0.35) * (0.25 + 0.35 * pearl + 1.2 * hat * pearl), tip * 0.9);
            float ring = (at.x * gEdge - gSwell);
            col += glow * gSwellOn * 1.1 * exp(-60.0 * ring * ring) * (0.35 + line);
            col += (0.35 + 0.65 * a) * (fr * 0.35 + spec * 0.8);
            // The throat burns.
            col += coInk(0.95) * 1.3 * exp(-13.0 * at.x) * (0.4 + 0.8 * bass);
        }
        float fog = 1.0 - exp(-0.0075 * t * t);
        col = mix(col, deep * 1.6 + coInk(0.66) * (0.06 + 0.10 * beams), fog);
    }
    col += coInk(0.05) * 0.010 * min(haze, 14.0) * (0.4 + 0.8 * bass);
    col *= 0.55 + 0.45 * clamp(uIntensity, 0.0, 2.0);
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.15), 0.0);
    col = 1.0 - exp(-1.75 * col);
    col = mix(col, col * col * (3.0 - 2.0 * col), 0.5);
    fragColor = vec4(grade(col), 1.0);
}
