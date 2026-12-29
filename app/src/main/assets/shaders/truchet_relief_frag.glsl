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

// Truchet Relief: squares of squares cut in jewelled stone, stepped towers and stepwells, with a low light raking over them.
//
// FRACTAL: the nested squares of Robinson's aperiodic Wang tiles. Squares of every size, each twice the last, and the four
// corners of each stand in the middle of four squares of half its size (stRelief). Every square is a stepped tower or a
// stepped well, and the heights of all sizes are added up, so there are terraces on the terraces.
// THE CARRIER: the stone is the inside of a great drum, 64 of the smallest whole squares round, which is just what the
// pattern needs to close without a seam. The land curls up at both sides and shuts overhead.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the great squares rise
//   kick       a wave runs away over the land and lifts the small squares
//   snare      the rims of the squares flash
//   hats       glints on the treads
//   spectrum   the inlaid rims: lows light the great squares, highs the small ones
//   mids       turn the raking light
//   bar        towers sink to wells and wells rise to towers, each size in its own time
//   pitch      the hue of the light
//   build      steeper and more finely cut, bar by bar, and the drum starts to wind
//   drop       the drum closes to a point: every square turns to a spire, and we fall down the winding well between them
//   section    another key of colour, another side to look at
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Lift       how far bass and kick move the stone
//   TEXTURE  Chisel     plain great blocks .. steps upon steps
//   FLOW     Winding    the drum wound one way .. the other
//   TONE     Mineral    turns the colours of stone and light
//   BUILD    Relief     shallow carving .. deep wells and tall towers
//   SPACE    Lens       close to one wall .. the whole drum
//
// Complexity (Morph) turns squares towards lozenges, Warp and Turbulence bend the plan, Fractal cuts finer squares, Spawn
// sets a spire on the small squares, Front layer raises the near land, Back layer the far.
//
// Written from scratch from Robinson's tiling; no code was taken from any published shader.

#define ST_TAU 6.2831853
#define ST_SIZES 7
#define ST_MARCH 60
#define ST_SHADE 13
const float ST_ROUND = 10.1859164;   // squares to one radius: 64 / TAU

// Where the squares of each size stand: every one half a step from the last, this way or that.
const vec2 ST_AT[ST_SIZES] = vec2[ST_SIZES](vec2(0.0), vec2(0.5, -0.5), vec2(-0.5, 0.5), vec2(1.5, 2.5), vec2(5.5, -1.5), vec2(-2.5, 6.5), vec2(13.5, 22.5));

vec3 gInk[12];
float gTall[ST_SIZES];   // height of the squares of each size, below 0 a well
float gLamp[ST_SIZES];
float gMorph;
float gBend;
float gShake;
float gClock;
float gWave;             // where the kick's wave has got to, and how strong it is
float gWaveK;
float gSteps;
// what stRelief() found, for the ink
vec3 gGlow;
float gRim;
float gWho;
float gTread;
float gOn;

vec3 stInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** Height of the stone at q, in smallest squares; blur is the size below which nothing can be seen. */
float stRelief(vec2 q, float blur, bool ink) {
    float a = ST_TAU / 64.0 * q.x;
    q += gBend * vec2(sin(3.0 * a + 0.31 * q.y + 0.5 * gClock), sin(4.0 * a - 0.23 * q.y + 1.7)) + gShake * sin(vec2(1.0, 1.3) * q.y + 12.0 * a + vec2(0.0, 2.0) + 2.0 * gClock);
    float wave = gWaveK * exp(-0.12 * (q.y - gWave) * (q.y - gWave));
    float high = 0.0;
    float unit = 0.5;
    for (int n = 0; n < ST_SIZES; n++) {
        float span = 2.0 * unit;
        float seen = smoothstep(1.0, 4.0, unit / blur);
        if (seen > 0.0 && abs(gTall[n]) > 0.001) {
            vec2 c = q - ST_AT[n];
            vec2 id = floor(c / span + 0.5);
            c = abs(c - span * id);
            float d = mix(max(c.x, c.y), 0.72 * (c.x + c.y), gMorph) / (0.5 * unit);
            float x = clamp((1.0 - d) / 0.62, 0.0, 1.0) * gSteps;
            float f = fract(x);
            float up = (floor(x) + smoothstep(0.0, clamp(1.6 * blur * gSteps / (0.31 * unit), 0.30, 1.0), f)) / gSteps;
            high += seen * unit * (gTall[n] + 0.5 * wave * (n < 3 ? 1.0 : 0.25)) * up;
            if (ink) {
                float w = 0.028 / sqrt(unit);
                float line = abs(d - 1.0) * 0.5 * unit;
                float wide = w * unit * 0.8;
                float g = smoothstep(wide + blur, max(wide - blur, 0.0), line) * min(1.0, wide / blur + 0.2);
                float halo = 0.35 * exp(-line / (3.0 * wide + blur));
                gGlow += seen * (g + halo) * gLamp[n] * stInk(0.10 * float(n) + 0.06);
                gRim = max(gRim, seen * g);
                if (d < 1.0) { gWho += 0.17 * float(n) + 0.31 * mod(id.x + id.y, 2.0); gTread = mix(1.0, f, smoothstep(0.30, 0.12, blur * gSteps / (0.31 * unit))); gOn = 1.0; }
            }
        }
        unit = span;
    }
    return high;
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
    gClock = clock.x;
    float into = smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float barsIn = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.45 * climb);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pulse = 2.0 * k0;

    float tone = 0.62 * (k3 - 0.5) + 0.79 + 0.23 * sect + 0.05 * climb + 0.006 * clock.y + 0.08 * SND_CHORD_HUE + 0.36 * drop;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.13 * sin(ST_TAU * x) + 0.42 * smoothstep(0.35, 0.50, x) * smoothstep(0.92, 0.76, x);
        vec3 c = 0.5 + 0.5 * cos(ST_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), t);
    }

    // Every size sinks and rises in its own time; in the drop they all stand up.
    float deepen = mix(0.12, 1.78, k4) * (1.0 + 0.35 * tight);
    for (int n = 0; n < ST_SIZES; n++) {
        float x = float(n);
        float turn = sin(ST_TAU * (47.0 + 13.0 * mod(3.0 * x, 5.0)) / 600.0 * barsIn + 2.4 * x);
        turn = turn / sqrt(0.25 + turn * turn);
        float tall = mix(0.42 * turn, 0.50 + 0.10 * turn, drop);
        if (n > 3) tall *= 1.0 - 0.55 * drop;
        if (n == 6) tall *= 0.25;
        else if (n == 5) tall *= 0.55;
        tall *= 1.0 + (n > 2 ? 0.5 : 0.2) * pulse * sqrt(pulse) * (bass - 0.4);
        // The finer squares come with the knob, with Fractal, and bar by bar in the build.
        float cut = 3.4 * (1.0 - k1) + 0.2 - 1.2 * uFractal - 0.7 * tight;
        tall *= smoothstep(cut - 0.5, cut + 0.5, x);
        if (n == 1) tall += 0.55 * uSpawn;
        tall *= deepen;
        // No tower reaches the eye.
        float most = 5.0 / exp2(x - 1.0);
        gTall[n] = most * tanh(tall / most);
        gLamp[n] = (0.05 + 0.8 * sndSpectrum(clamp(0.66 - 0.10 * x, 0.03, 0.8)) * live + 0.3 * snare) * smoothstep(cut - 0.5, cut + 0.5, x);
    }
    gMorph = clamp(0.8 * neonForm(), 0.0, 1.0);
    gBend = 1.4 * neonFlow();
    gShake = 0.10 * neonChaos();
    gSteps = 4.0;

    // The eye hangs near the middle of the drum and looks across it; in the drop it looks straight down.
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(1.15, 0.65, k5) * mix(1.0, 0.72, drop) * mix(0.8, 1.0, narrow);
    float px = 1.3 / (uResolution.y * max(focal, 0.2));
    float close = 0.44 * drop;
    float side = 0.9 * sect + ST_TAU * 83.0 / 600.0 * barsIn;
    float lean = mix(0.92 + 0.26 * sin(ST_TAU * 131.0 / 600.0 * barsIn + 1.0), 0.06, max(drop, 0.0));
    vec3 ro = vec3(-mix(0.34, 0.05, drop) * vec2(cos(side), sin(side)) + vec2(0.10 * uCamPos.x, 0.0), 0.0);
    vec3 rd = normalize(uCamBasis * vec3(uv, focal));
    float roll = side + 1.57 + 0.12 * clock.x * drop;
    rd.xy = mat2(cos(roll), sin(roll), -sin(roll), cos(roll)) * rd.xy;
    vec3 ahead = vec3(sin(lean) * vec2(cos(side), sin(side)), cos(lean));
    vec3 rt = vec3(-sin(side), cos(side), 0.0);
    vec3 up = cross(ahead, rt);
    vec2 flat_ = vec2(dot(rd.xy, rt.xy), dot(rd.xy, vec2(cos(side), sin(side))));
    rd = normalize(rt * flat_.x - up * flat_.y * -1.0 + ahead * rd.z);
    float wind = 4.4 * (k2 - 0.5) + 0.25 * tight + 0.55 * drop;
    float go = 1.15 * clock.x + 0.5 * clock.y + 3.0 * uCamDolly;
    float slant = 1.0 / sqrt(1.0 + close * close);

    gWave = go * 1.0 + 34.0 * (1.0 - kick);
    gWaveK = pulse * sqrt(pulse) * kick;
    // One loop for the march, the slopes and the shadow.
    float an = 0.35 * clock.x + 1.2 * (mids - 0.4) + 2.0 * sect;
    vec3 sun = normalize(vec3(cos(an), sin(an), mix(0.27, 0.42, drop)));
    float t = 0.06;
    vec2 q = vec2(0.0);
    float high = 0.0, blur = 0.05, R = 1.0, lit = 1.0, along = 0.2, reach = 0.0;
    vec3 slope = vec3(0.0);
    int far = ST_MARCH * clamp(int(uSteps), 40, 100) / 100 + 14;
    int mode = 0, k = 0;
    bool hit = false;
    float turnBack = 1.0;
    for (int i = min(int(uLife), 0); i < ST_MARCH + 34; i++) {
        vec2 at = q;
        bool ink = false;
        if (mode == 0) {
            vec3 p = ro + rd * t;
            R = 1.0 - close * p.z;
            if (R < 0.012 || t > 14.0) break;
            float v = close > 0.004 ? -log(R) / close : p.z;
            q = vec2(atan(p.y, p.x), v) * ST_ROUND;
            q.x += wind * v * 2.5;
            q.y += go;
            blur = max(px * t * ST_ROUND / R, 0.012);
            reach = length(p.xy);
            at = q;
        } else if (mode == 1) {
            vec2 e = k == 0 ? vec2(1.0, 0.0) : (k == 1 ? vec2(-1.0, 0.0) : (k == 2 ? vec2(0.0, 1.0) : vec2(0.0, -1.0)));
            at = q + e * max(0.6 * blur, 0.012);
        } else if (mode == 2) ink = true;
        else at = q + sun.xy * along;
        float h = stRelief(at, mode == 3 ? max(blur, 0.05 * along) : blur, ink);
        if (mode == 0) {
            float z = t;
            h += 2.6 * uFrontLayer * exp(-0.45 * z * z) + 2.6 * uBackLayer * smoothstep(0.6, 2.2, z);
            float gap = (R - reach) * slant - h * R / ST_ROUND;
            if (gap < 0.6 * px * t + 0.0004 || i >= far) { mode = 1; k = 0; high = h; hit = true; continue; }
            t += 0.48 * gap;
        } else if (mode == 1) {
            float w = 2.0 * max(0.6 * blur, 0.012);
            if (k < 2) slope.x += (k == 0 ? -h : h) / w; else slope.y += (k == 2 ? -h : h) / w;
            if (++k == 4) mode = 2;
        } else if (mode == 2) {
            mode = 3;
            high = h;
            k = 0;
        } else {
            lit = min(lit, 0.5 + 3.0 * (high + 0.04 + sun.z / length(sun.xy) * along * length(sun.xy) - h) / (0.4 + along));
            along *= 1.42;
            if (++k == ST_SHADE || lit < 0.0) break;
        }
    }
    vec3 col = vec3(0.0);
    float deep = exp(-0.22 * t);
    vec3 haze = stInk(0.62) * (0.03 + 0.10 * bass);
    if (hit) {
        vec3 n = normalize(vec3(slope.xy, 1.0));
        lit = smoothstep(0.0, 1.0, lit);
        float sunny = max(dot(n, sun), 0.0) * lit;
        float tall = high * 0.10;
        float wall = 1.0 - n.z;
        // Stone in layers, each square of its own mineral; the light is of the other colour.
        vec3 stone = stInk(mix(0.62 + 0.3 * tall, 0.98 + 0.30 * fract(gWho) + 0.3 * tall, gOn));
        vec3 light = stInk(0.02 + 0.12 * n.x);
        // Sunbeams wander over the land, and the plains between the squares are engraved with the squares to come.
        float a = ST_TAU / 64.0 * q.x;
        vec2 b = vec2(3.0 * a, 0.21 * q.y);
        b += sin(b.yx * vec2(1.0, 2.0) + vec2(0.3, -0.2) * clock.x);
        float beam = 0.5 + 0.5 * sin(b.x + 2.0 * sin(b.y + 0.3 * clock.y));
        float cutIn = 0.0;
        for (int i = 0; i < 3; i++) {
            float s = i == 0 ? 0.5 : (i == 1 ? 1.0 : 2.0);
            vec2 c = abs(fract((q - ST_AT[i + 1] * (i < 2 ? 1.0 : 1.0)) / s + 0.5) - 0.5) * 2.0;
            float d = abs(max(c.x, c.y) - 0.5) * 0.5 * s;
            float w = 0.012 + 0.008 * float(i);
            cutIn = max(cutIn, smoothstep(w + blur, max(w - blur, 0.0), d) * min(1.0, w / blur) * (0.4 + 0.3 * float(i)));
        }
        float layers = 0.6 + 0.4 * sin(9.0 * high + 2.0 * sin(0.7 * q.x + 0.4 * q.y));
        col = stone * (0.015 + 0.05 * n.z * smoothstep(-0.6, 0.8, tall)) * layers;
        col += mix(0.15 * light + 0.85 * stone, 0.55 * light + 0.45 * stone, gOn) * sunny * (0.75 + 0.25 * layers) * (0.35 + 1.5 * beam * beam);
        col += stInk(0.04 + 0.2 * beam) * cutIn * (1.0 - 0.6 * wall) * (0.05 + 0.35 * beam * beam + 0.3 * mids * beam) * mix(1.0, 0.5, gOn);
        // The polished treads mirror the bands of the land across the drum.
        vec3 mir = reflect(vec3(rd.xy, rd.z), vec3(0.0, 0.0, 1.0));
        float sheen = 0.5 + 0.5 * sin(5.0 * n.x + 4.0 * n.y + 3.0 * mir.z + 0.25 * q.y + 0.6 * clock.x);
        col += stInk(0.55 + 0.4 * sheen) * sheen * sheen * sheen * (0.04 + 0.16 * wall);
        // Nosing of the steps, and what shines out of the wells.
        float nose = smoothstep(0.16, 0.30, gTread) * smoothstep(0.48, 0.32, gTread) * smoothstep(0.5, 0.1, blur);
        col += light * nose * (0.04 + 0.45 * lit + 0.9 * hat);
        col += stInk(0.80) * smoothstep(-0.10, -0.75, tall) * (0.25 + 0.8 * bass);
        col += gGlow * 1.25;
        float w = q.y - gWave;
        col += stInk(0.3) * gWaveK * exp(-0.12 * w * w) * 0.5;
        col = mix(haze, col, deep);
    } else {
        col = haze + stInk(0.05) * (0.35 + 0.8 * kick) * drop;
    }
    col *= 1.25;
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.75 * neonGlow()), 1.0);
}
