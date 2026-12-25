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

// Chrysanthemum Bloom: a flower that never stops opening, with a flower in the cup of every petal.
//
// Fractal family: log-spherical self-similarity. Space is read by the logarithm of its distance from the heart, so one
// ring of petals is every ring: each is the last one again, larger and wider open, and new ones are always being born
// in the middle. In the cup of each petal the petal's own coordinates are such a space once more, and there the same
// flower opens, and on its petals it is drawn again.
//
// ---- audio ------------------------------------------------------------------
//
//   kick         a wave runs from the heart outward, throwing each ring open as it passes, and on through the veil behind
//   bass         how deep the petals are cupped
//   snare        every petal is pinched along its middle, and springs back
//   mids         wind the rings against one another
//   notes        petal n listens for note n of twelve: the flower in its cup opens and lights
//   hats         glints along the petals' edges
//   beat         a new ring is born at the heart
//   build        a stage a bar: the flower draws shut to a bud, is wrung, opens to a star of narrow petals, shuts again
//   drop         it is thrown past flat and closes behind itself into a globe, and the flowers in the cups take over
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Burst        how far the kick throws the rings open
//   TEXTURE  Filigree     plain porcelain to petals drawn within petals
//   FLOW     Whirl        how far the rings are swept round into a spiral
//   TONE     Lantern      dark enamel to petals with light in them, through other colours
//   BUILD    Cup flowers  how large the flowers in the cups grow
//   SPACE    Opening      from a tall shut bud to a flower bent back over itself
//
// Speed runs the clocks. Complexity (Morph) frills the petals, Warp and Turbulence stir the veil and ruffle the edges,
// Intensity the light. Spawn grows a second flower, Fractal draws the filigree finer, Front layer the cup flowers, Back
// layer the veil.
//
// Written from scratch; no code was taken from any published shader.

#define BL_TAU 6.2831853
#define BL_STEPS 64
#define BL_INKS 16

vec3 gInk[BL_INKS];
vec2 gSlide[2];    // where ring 0 stands (log radius), and how many have gone by
float gRim[2];
float gP;          // from ring to ring, in log radius
vec4 gOpen;        // heart's opening, rim's opening, the log radii between
float gCurl;
float gCup;
float gPinch;
float gWhirl;
float gSweep;
float gSlim;
float gFrill;
float gRing;
float gHit;
vec2 gWave;        // the swell that is always there: how high, how far on
float gKid;        // size of the cup flowers
float gTwin;
int gTwins;
mat3 gFrame;
vec3 gAt;
float gPx;
float gTide;
float gStir;

// What map() was nearest to.
float gLev;        // 0 a petal, 1 a petal of a cup flower
vec2 gOn;          // along (0..1), across (-1..1)
float gSide;       // which face
float gId;         // petal
float gRk;         // log radius of its ring
float gSize;

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

float flower(vec3 p) {
    vec3 q = gFrame * (p - gAt);
    float best = 1e3;
    float scale = 1.0;
    vec3 cup = vec3(1e3);
    float note = 0.0;
    float opened = 0.0;
    float full = 1.0;
    for (int lev = min(int(uLife), 0); lev < 2; lev++) {
        if (lev == 1) {
            float s = gKid * (0.55 + 0.45 * opened) * (0.9 + 0.25 * note) * full;
            q = cup / s;
            scale *= s;
            float far_ = length(q) - 1.1;
            if (far_ > 0.25) { best = min(best, (far_ + 0.05) * scale); break; }
        }
        float r = max(length(q), 1e-4);
        float rho = log(r);
        float th = atan(length(q.xy), q.z);
        float ph = atan(q.y, q.x);
        vec2 sl = gSlide[lev];
        float k0 = floor((rho - sl.x) / gP);
        int most = lev == 0 ? 4 : 3;
        // Never step further than the next ring could stand, or, from outside, than the outermost one.
        if (lev == 0) best = max(r - exp(gRim[0]), 0.16 * r);
        float own = 1e3;
        for (int j = 0; j < 5; j++) {
            if (j >= most) break;
            float k = k0 + float(j);
            float rk = k * gP + sl.x;
            float grow = smoothstep(gRim[lev], gRim[lev] - 0.55, rk);
            if (grow <= 0.0) break;
            float K = k - sl.y;
            float x = exp(rho - rk) / mix(0.35, 1.0, grow);
            float n = lev == 0 ? 8.0 : 6.0;
            float sec = BL_TAU / n;
            // How wide open this ring is: more, the larger it has grown.
            float w = lev == 0 ? smoothstep(gOpen.z, gOpen.w, rk) : smoothstep(-2.0, 0.0, rk);
            float kk = (rk - gRing) * 1.5;
            float hit = lev == 0 ? gHit * exp(-kk * kk) + gWave.x * sin(2.6 * rk - gWave.y) : 0.0;
            float O = lev == 0 ? mix(gOpen.x, gOpen.y, w) + hit : mix(0.45, 1.45, w * (0.5 + 0.5 * opened) + 0.2 * note);
            float T = O + gCurl * (x - 0.6);
            float sT = max(sin(clamp(T, 0.03, 3.11)), 0.03);
            float a = ph - K * 0.5 * sec - gWhirl * rk - gSweep * (x - 0.5);
            float id = floor(a / sec + 0.5);
            a -= id * sec;
            float xx = clamp(x, 0.0, 1.0);
            // Narrow at the base, broad past the middle, a pointed end.
            float prof = (0.22 + 0.95 * smoothstep(0.05, 0.62, xx)) * pow(max(1.0 - xx * xx * xx, 0.0), gSlim);
            float h = max(0.49 * sec * sT * min(prof, 1.0), 0.004);
            float e = abs(a * sT) - h;
            float v = clamp(a * sT / h, -1.15, 1.15);
            T -= (gCup * v * v + gPinch * (1.0 - abs(v))) * h * 1.3;
            T += gFrill * v * v * sin(19.0 * xx + 3.0 * K) * 0.05;
            float side = th - T;
            // How steep the sheet stands across the ray of space it is measured on.
            float steep = 2.6 * (gCup * v - 0.5 * gPinch * sign(v));
            float slope = gCurl * xx;
            float slab = (abs(side) - 0.018 - 0.022 * (1.0 - xx) * (1.0 - v * v)) / sqrt(1.0 + steep * steep + slope * slope);
            e = max(e, x - 1.0);
            vec2 g = vec2(slab, e) + 0.008;
            float d = length(max(g, 0.0)) + min(max(g.x, g.y), 0.0) - 0.008;
            d *= r * scale;
            if (d < own) {
                own = d;
                if (lev == 0) {
                    float pet = id + 3.0 * K;
                    full = grow * min(1.0, sT * 1.6);
                    note = sndChroma(pet) * uSoundDrive;
                    opened = clamp(w * 1.3, 0.0, 1.0);
                    cup = vec3(log(max(x, 1e-3) / 0.66), a * sT, -(side - 0.0) - 0.03);
                }
                if (d < best) {
                    best = d;
                    gLev = float(lev);
                    gOn = vec2(xx, v);
                    gSide = side;
                    gId = id + 3.0 * K;
                    gRk = rk;
                    gSize = r * scale;
                }
            }
        }
        scale *= r;
        if (gKid < 0.02) break;
    }
    return best * 0.85;
}

float map(vec3 p) {
    float d = flower(p);
    if (gTwins > 1) {
        vec4 a = vec4(gOn, gLev, gSide);
        vec3 b = vec3(gId, gRk, gSize);
        float e = flower((p - vec3(1.35, 0.95, -0.2)) / gTwin) * gTwin;
        if (e < d) d = e;
        else { gOn = a.xy; gLev = a.z; gSide = a.w; gId = b.x; gRk = b.y; gSize = b.z; }
    }
    return d;
}

/** The veil behind: the same flower flat, rings of petals with rings of petals in them, stirred. */
vec3 veil(vec2 z, float px) {
    z *= 1.0 - 0.3 * uBackLayer;
    float kk = (log(max(length(z), 1e-3)) - gRing + 0.4) * 1.8;
    float ring = gHit * exp(-kk * kk);
    z *= 1.0 - 0.25 * ring;
    for (int i = 0; i < 3; i++) {
        float f = float(i);
        z += gStir * vec2(sin(1.7 * z.y * (1.0 + 0.6 * f) + 0.31 * gTide + f), sin(1.9 * z.x * (1.0 + 0.5 * f) - 0.27 * gTide + 2.0 * f)) * 0.30 / (1.0 + 0.5 * f);
    }
    vec3 o = vec3(0.0);
    float fine = px;
    float amp = 1.0;
    float hue = 0.0;
    for (int i = 0; i < 3; i++) {
        float r = max(length(z), 1e-3);
        fine /= r;
        vec2 L = vec2(log(r) - 0.10 * gTide * (i == 1 ? -1.0 : 1.0), atan(z.y, z.x));
        float n = i == 1 ? 5.0 : 8.0;
        float P = 2.0 * BL_TAU / n * 0.5;
        float row = floor(L.x / P);
        vec2 c = vec2(L.x / P - row - 0.5, 0.0);
        float a = (L.y + 0.35 * L.x) / BL_TAU * n + 0.5 * row;
        c.y = fract(a) - 0.5;
        // A petal in its cell: pointed outward, broad below.
        float edge = 0.46 * sqrt(max(1.0 - sqr(abs(c.x * 2.0)), 0.0)) - abs(c.y);
        float ln = smoothstep(0.05 + fine * 2.0, 0.0, abs(edge)) * (1.0 - smoothstep(0.1, 0.5, fine));
        float in_ = smoothstep(0.0, 0.25, edge);
        vec3 k = ink(0.55 + 0.05 * float(i) + 0.03 * sin(1.3 * row) + 0.09 * c.x + hue);
        o = mix(o, k * k * (0.04 + 0.60 * in_ * (0.6 + 0.8 * c.x)), i == 0 ? 1.0 : 0.55 * in_);
        o += k * ln * (i == 0 ? 0.75 : i == 1 ? 0.34 : 0.20);
        hue += 0.05 * in_;
        z = c * 2.6;
        fine *= 2.6 * n / BL_TAU;
    }
    return o + ink(0.08) * ring * 0.28;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float awake = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * awake;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * awake;
    float hat = neonSparkle();
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3);
    float treb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.3);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float swing = SND_BAR_COUNT + phase;
    float walk = SND_BAR_COUNT + smoothstep(0.0, 0.9, phase);
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP;
    float c0 = held * smoothstep(0.0, 1.0, climb);
    float c1 = held * smoothstep(1.0, 2.0, climb);
    float c2 = held * smoothstep(2.0, 3.0, climb);
    float c3 = held * smoothstep(3.0, 4.0, climb);
    float c4 = held * smoothstep(4.0, 5.0, climb);
    float past = held * max(climb - 5.0, 0.0);
    float time = dot(uSoundTimeSped, vec3(0.28));   // the sound's own clocks: silence stands still

    float tone = 0.8 * (k3 - 0.5) + 0.05 * walk + 0.17 * SND_SECTION_GLIDE + 0.12 * drop;
    for (int i = min(int(uLife), 0); i < BL_INKS; i++) {
        float t = float(i) / float(BL_INKS) + tone;
        vec3 c = 0.5 + 0.5 * cos(BL_TAU * (vec3(0.94, 0.30, 0.58) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.7), t);
    }

    float beat = SND_BEAT_COUNT + mix(clamp(SND_BEAT_PHASE, 0.0, 1.0), smoothstep(0.0, 1.0, SND_BEAT_PHASE), 0.4);
    float out_ = 0.16 * beat + 0.24 * time;
    gP = mix(0.47 + 0.05 * sin(0.8 * walk), 0.62, drop) + 0.08 * c2 * (1.0 - c3);
    gSlide[0] = vec2(fract(out_) * gP, floor(out_));
    float out1 = 0.7 * out_ + 0.3;
    gSlide[1] = vec2(fract(out1) * gP, floor(out1));
    gRim[0] = mix(1.05, 1.15, drop);
    gRim[1] = 0.12;

    float shut = 0.5 + 0.5 * sin(0.9 * walk + 0.6);
    float o0 = 0.22 + 0.25 * shut, o1 = 1.72 + 0.25 * sin(0.7 * walk + 2.0);
    o1 = mix(o1, 1.05, c0 * (1.0 - c2));
    o0 = mix(o0, 0.12, c0 * (1.0 - c2));
    o1 = mix(o1, 1.55, c2 * (1.0 - c3));
    o0 = mix(o0, 0.75, c2 * (1.0 - c3));
    o1 = mix(o1, 1.0 + 0.4 * sin(1.7 * past), c4);
    o1 = mix(o1, 1.32 + 0.10 * sin(1.5708 * swing), drop);
    o0 = mix(o0, 0.55, drop);
    o1 += (k5 - 0.5) * (k5 < 0.5 ? 1.7 : 1.5);
    o0 += (k5 - 0.5) * (k5 < 0.5 ? 0.3 : 0.9);
    gOpen = vec4(o0, clamp(o1, 0.35, 3.0), -2.3, 0.75);
    gCurl = 0.35 + 0.35 * sin(0.6 * walk) - 0.9 * c0 * (1.0 - c2);
    gCurl = mix(gCurl, 0.25 + 0.25 * sin(0.7854 * swing), drop);
    gCup = 0.45 + 0.65 * bass * (0.4 + 0.6 * awake) - 0.1 * drop;
    gPinch = 0.45 * snare + 0.6 * c1 * (1.0 - c4);
    gWhirl = (0.55 * sin(0.45 * walk + 1.0) + 0.25 * sin(0.8 * uSoundTimeSped.y) + 1.3 * c1 * (1.0 - c3) + 0.5 * drop) * 2.0 * k2 + 1.5 * (k2 - 0.5);
    gSweep = 0.45 * gWhirl + 0.2 * (k2 - 0.5);
    gSlim = mix(0.55, 1.5, clamp(c2 * (1.0 - c4) + 0.35 * (0.5 - 0.5 * sin(1.1 * walk)), 0.0, 1.0));
    gFrill = 2.0 * neonForm() + 1.2 * neonChaos();
    gRing = mix(1.6, -2.4, kick);
    gHit = 0.74 * k0 * smoothstep(0.0, 0.6, kick);
    gWave = vec2((0.02 + 0.55 * k0 * k0) * (0.25 + 0.75 * bass) * awake, 1.5708 * swing);
    gKid = (0.25 + 0.10 * drop + 0.03 * sin(0.8 * walk)) * (0.15 + 1.7 * k4) * (1.0 + 0.4 * uFrontLayer);
    gTwins = uSpawn > 0.0 ? 2 : 1;
    gTwin = 0.12 + 0.4 * clamp(uSpawn, 0.0, 1.0);
    gTide = 0.9 * time + 0.5 * uSoundTimeSped.y;
    gStir = (0.5 + 0.4 * mids) * (0.3 + 1.0 * k2) + 0.6 * neonFlow() + 0.4 * neonChaos();

    // ---- the eye ----
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float tip = 0.62 + 0.42 * sin(1.1 * walk + 0.6) + 0.06 * sin(0.4 * time);
    tip = mix(tip, 0.80, c0 * (1.0 - c2));
    tip = mix(tip, 0.25, c2 * (1.0 - c3));
    float az = 1.45 + 1.5 * sin(0.16 * time + 0.40 * walk);
    vec3 Z = vec3(sin(tip) * cos(az), sin(tip) * sin(az), -cos(tip));
    // The drop: down close over the flower, a country of petals running out past us from the heart.
    float low = 0.42 + 0.16 * sin(0.7854 * swing);
    Z = mix(normalize(Z), vec3(0.30 * sin(0.55 * swing), sin(low), -cos(low)), drop);
    Z = normalize(Z);
    vec3 X = normalize(cross(vec3(0.3, 0.95, 0.1), Z));
    vec3 Y = cross(Z, X);
    gFrame = transpose(mat3(X, Y, Z));
    float dist = (2.35 + 0.40 * sin(0.7 * walk + 2.0) - 0.10 * c0 - 0.35 * c2) * mix(1.25, 1.0, smoothstep(0.45, 1.0, narrow));
    // The fourth stage leans in over one side of it.
    float lean = c3 * (1.0 - c4) * (1.0 - drop);
    dist = mix(dist, 1.55, lean);
    dist = mix(dist, 1.62 + 0.22 * sin(0.7854 * swing + 1.0), drop);
    dist += 1.5 * max(0.5 - k5, 0.0);
    dist *= (1.0 - 0.22 * uCamDolly) * uCamFocal / 1.6 * 1.15;
    gAt = vec3(0.12 * sin(0.33 * time) + 0.42 * lean, 0.10 * cos(0.27 * time) + 0.30 * lean, 0.0) - Z * 0.35 * (1.0 - drop) + drop * vec3(0.30 * cos(0.55 * swing), 0.24, 0.0) * min(2.0 * k5, 1.0);
    vec3 ro = vec3(0.10 * clamp(uCamPos.x, -1.5, 1.5), 0.10 * clamp(uCamPos.y, -1.5, 1.5), -dist);
    vec3 rd = normalize(uCamBasis * vec3(uv, uCamFocal));
    float px = 1.4 / (uResolution.y * max(uCamFocal, 0.2));
    gPx = px;

    float t = max(dist - 2.6, 0.06);
    float end = dist + 3.2;
    bool hit = false;
    int most = int(clamp(uSteps, 24.0, float(BL_STEPS)));
    float near_ = 1e3;
    vec3 n = vec3(0.0);
    vec3 p = ro;
    vec4 what = vec4(0.0);
    vec3 more = vec3(0.0);
    int tap = 0;
    float used = 0.0;
    // The march, and once it has hit the four taps of the normal, through one call of the field.
    for (int i = min(int(uLife), 0); i < BL_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = map(hit ? p + o * (0.8 * px * t + 0.0006) : ro + rd * t);
        if (hit) {
            n += o * d;
            tap++;
            if (tap == 4) break;
            continue;
        }
        near_ = min(near_, d);
        if (d < px * t * (0.8 + 0.03 * float(i))) {
            hit = true;
            p = ro + rd * t;
            what = vec4(gOn, gLev, gSide);
            more = vec3(gId, gRk, gSize);
            used = float(i);
            continue;
        }
        t += d;
        if (t > end || i >= most) break;
    }
    vec3 hv = transpose(uCamBasis) * (gAt - ro);
    vec2 heart = hv.xy / max(hv.z, 0.1) * uCamFocal;
    vec2 bend = vec2(0.0);
    if (hit) {
        n = unitOr(n, -rd);
        bend = 0.8 * (transpose(uCamBasis) * reflect(rd, n)).xy;
    }
    vec3 flow = veil(uv - heart + bend, 2.0 / uResolution.y * (hit ? 4.0 : 1.0));
    vec3 col = flow;
    if (hit) {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - ndv, 3.0);
        vec3 key = normalize(vec3(-0.5, 0.75, -0.6));
        float dif = max(dot(n, key), 0.0);
        float back = max(-dot(n, key), 0.0);
        float hot = pow(max(dot(reflect(rd, n), key), 0.0), 40.0);
        float u = what.x, v = what.y, lev = what.z;
        float inner = step(what.w, 0.0);
        float note = sndChroma(more.x) * awake;
        float kk = (more.y - gRing) * 1.5;
        float ring = lev < 0.5 ? min(gHit, 1.0) * exp(-kk * kk) : 0.0;
        float wide = px * t / max(more.z, 1e-4) / max(ndv, 0.12);
        float hue = lev < 0.5 ? 0.02 + 0.10 * more.y + 0.10 * u : 0.40 + 0.12 * u + 0.05 * more.y;
        hue += inner > 0.5 ? 0.0 : 0.20;
        vec3 a = ink(hue), b = ink(hue + 0.12), c = ink(hue + 0.32);
        vec3 base = mix(a, b, u * u);
        // Petals drawn within the petal: outlines that crowd toward its edge.
        float m = min(1.0 - abs(v), 1.6 * (1.0 - u));
        float bands = 1.8 + 3.2 * k1 + 1.5 * clamp(uFractal, 0.0, 1.0);
        float lg = log2(max(m, 0.004)) * bands * 0.5;
        float fw = wide * 14.0 * bands / max(m, 0.02) * 0.4;
        float show = clamp(2.0 * k1, 0.0, 1.0) * (1.0 - smoothstep(0.25, 0.9, fw));
        float f = abs(fract(lg - 0.05 * gTide) - 0.5);
        float line = smoothstep(0.13 + fw, 0.03, abs(f - 0.25));
        float vein = 0.5 + 0.5 * cos(v * 16.0 * (1.0 + k1));
        base = mix(base, mix(c, b, f * 2.0), 0.55 * show * step(0.25, f));
        base *= 0.75 + 0.25 * vein * show;
        float ao = 0.25 + 0.75 * smoothstep(0.0, 0.55, u);
        ao *= 1.0 - 0.45 * used / float(BL_STEPS);
        col = base * base * (0.12 + 1.0 * dif + 0.2 * ndv + 0.55 * back * (0.4 + 1.2 * k3)) * ao;
        col += base * 0.25 * k3 * (1.0 - u) * ao;
        col += flow * (0.12 + 0.9 * fr) * ao;
        col += ink(hue + 0.45) * line * show * (0.18 + 0.35 * treb + 0.6 * note) * (0.4 + 1.2 * k1) * ao;
        if (lev > 0.5) {
            // And on the petals of the cup flower, the flower once more, drawn.
            vec2 z = vec2((u - 0.64) * 2.6, v * 0.8);
            float zr = length(z);
            float star = 0.42 + 0.20 * cos(5.0 * atan(z.y, z.x) + 0.4 * gTide) - zr;
            float see = 1.0 - smoothstep(0.10, 0.45, wide);
            base = mix(base, c, smoothstep(0.0, 0.06 + wide, star) * see * 0.8);
            col += c * see * (smoothstep(0.0, 0.05 + wide, star) * 0.30 + smoothstep(0.16, 0.05, zr) * 0.5) * ao;
        }
        float rim = smoothstep(0.80, 1.0, max(abs(v), 1.0 - 4.0 * (1.0 - u)));
        col += ink(hue + 0.5) * rim * (0.18 + 0.9 * hat + 0.6 * note + 0.8 * ring);
        col += hot * vec3(1.0, 0.95, 0.88) * 0.7 + ink(0.55 * ndv + hue) * fr * 0.4;
        if (lev > 0.5) col += b * note * 0.7;
        col += b * ring * 0.5;
        col = mix(col, ink(0.12) * 0.8 + 0.2, smoothstep(-1.7, -3.2, more.y) * step(lev, 0.5));
        col = mix(col, flow, 0.6 * smoothstep(dist + 0.6, dist + 2.6, t));
        col *= mix(1.0, neonGlow(), 0.7);
    }
    float hr = length(uv - heart);
    col += mix(ink(0.12), vec3(1.0, 0.9, 0.75), 0.4) * (0.02 / (hr * hr * 9.0 + 0.05)) * (0.2 + 0.6 * bass) * (1.0 - 0.8 * drop);
    col += ink(0.5) * 0.10 * exp(-near_ * 26.0);
    fragColor = vec4(neonFinish(col, 1.15), 1.0);
}
