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
//#include lib_opal

// Opal Lava: a stone still molten, sawn open: light and heavy opal changing places in plumes that roll up on themselves.
//
// Fractal family: Rayleigh-Taylor plumes. Where a light layer lies under a heavy one it rises in columns whose caps roll
// over like mushrooms, and on every cap and stem stand smaller ones, and smaller on those. It is done backwards: each
// point is unrolled and let down again, from the great plume to the small, and what lay there before anything moved, a
// pile of level layers, says what is there now. So every band of the agate is true to the skin it ends in.
//
// The layers go round in shells, stone and hollow by turns on the logarithm of the distance, each a copy of the one round
// it, and all of them grow outward for ever. A saw cut goes through the lot and shows the bands.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the plumes rise higher
//   kick       a heave runs from the heart outward through every shell
//   snare      the caps roll over further and spring back
//   notes      twelve kinds of band, one to a note, light up in the cut
//   mids       the shells slump and bulge
//   hats       the white seams flash
//   build      bar by bar the saw goes deeper and layers come away from layers
//   drop       the ball is drawn out into a pipe and sawn into slices, and we fall down it through ring after ring
//   section    another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Heave         how far bass, kick and snare throw the plumes
//   TEXTURE  Banding       a few broad bands .. fine agate, small plumes on the great
//   FLOW     Overturn      plain swells .. caps wound into scrolls, in lumpy shells
//   TONE     Mineral       dark stone .. pale stone, in other hues
//   BUILD    Plumes        nearly level layers .. plumes that reach across the hollow
//   SPACE    Saw Depth     from outside, barely cut .. close to, cut far past the heart
//
// Complexity (Morph) parts the layers, Warp and Turbulence slump the shells, Fractal raises the smallest plumes, Front layer
// the greatest, Back layer widens the hollows, Life hangs small worlds in it.
//
// Written from scratch; no code was taken from any published shader.

#define LV_TAU 6.2831853
#define LV_STEPS 110
#define LV_SLICE 1.3
#define LV_H 1.15     // from the middle of a hollow to the middle of the stone round it

vec3 gInk[12];
float gT;
float gRise[4];    // how high the plumes of each size stand
float gCurl[4];    // how far their caps have rolled up
float gGap;        // between the floor of light opal and the ceiling of heavy
float gRing;
float gRingK;
float gPhase;
vec3 gEye;
vec4 gCut;         // the plane the stone is sawn along: its way, and how far
float gHollow;    // how far the layers have come apart
float gPix;
float gFlow;
float gBend;
vec3 gMid;
float gShell;
float gLift;
mat2 gTurn;
float gTwist;
float gPipe;
float gSlab;
float gGone;
float gClear;
// what lvMap met
vec3 gQ;           // where that bit of stone lay before anything moved
float gRolled;
float gSide;
float gOnCut;

mat2 lvRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec3 lvInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}
float lvHash(vec2 c) {
    vec3 q = fract(vec3(c.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

/** Undo the overturning: smaller plumes stand on the skins of the greater, so the greatest is undone first. */
vec3 lvStill(vec3 p, float far, float seed) {
    float L = 1.0;
    gRolled = 0.0;
    for (int i = 0; i < 3; i++) {
        float fine = 1.0 - smoothstep(0.015, 0.045, far / L);
        if (fine <= 0.0) break;
        vec2 c = floor(p.xz / L) + 0.5;
        vec2 l = p.xz / L - c;
        float h = lvHash(c * 2.0 + 17.0 * float(i) + seed);
        float up = h > 0.2 || i > 0 ? 1.0 : -0.6;
        float age = 0.72 + 0.38 * sin(gPhase * (0.7 + 0.5 * h) + 39.0 * h);
        if (i > 0) age *= smoothstep(0.35, 0.65, fract(h * 7.31));
        float rise = gRise[i] * age * fine;
        float r = length(l), y = p.y / L;
        vec2 e = vec2(r - 0.26, y - up * rise * 0.72);
        float a = up * gCurl[i] * age * fine * exp(-dot(e, e) / 0.022) * smoothstep(0.0, 0.14, r) * smoothstep(0.5, 0.36, r);
        float s = sin(a), k = cos(a);
        e = vec2(k * e.x - s * e.y, s * e.x + k * e.y);
        gRolled += abs(a);
        float r1 = e.x + 0.26;
        y = e.y + up * rise * 0.72;
        float b = cos(3.14159 * min(abs(r1), 0.5));
        y -= up * rise * b * b * exp(-0.5 * y * y / (0.4 + rise * rise));
        l = c + l * (r1 / max(r, 1e-4));
        p = vec3(l.x, y, l.y) * L;
        L /= 3.0;
    }
    return p;
}

/** The pipe winds, so that its far end is never a round hole: how far its middle has left the straight line ahead. */
vec2 lvWind(float z) {
    float e = gEye.z;
    vec2 w = vec2(0.45, 0.37);
    return vec2(1.1, 0.9) * (sin(w * z + vec2(0.0, 1.3)) - sin(w * e + vec2(0.0, 1.3)) - w * cos(w * e + vec2(0.0, 1.3)) * (z - e));
}

float lvMap(vec3 p) {
    float c = gCut.w - dot(p - gEye, gCut.xyz);
    float far = gPix * length(p - gEye);
    if (gPipe > 0.0) p.xy += gPipe * lvWind(p.z);
    // The drop saws the stone into slices.
    float saw = abs(p.z - LV_SLICE * floor(p.z / LV_SLICE + 0.5)) - gSlab;
    // A clear way down the pipe, so that no slice comes close enough to fill the frame.
    c = max(max(c, saw), gClear - length(p.xy - gEye.xy));
    p -= gMid;
    p.xz = gTurn * p.xz;
    p.xy = lvRot(gTwist * p.z) * p.xy;
    // The ball is drawn out into a pipe, and keeps before us while it is: what counted as depth counts no more.
    vec3 w = vec3(p.xy, (p.z - gGone) * (1.0 - gPipe));
    float r = max(length(w), 1e-3);
    // Lumps, as large in a small hollow as in a great one for their size.
    float o = log(r) - gFlow;
    vec3 v = w / r + vec3(0.0, 0.0, 0.7 * gPipe * p.z);
    w += r * gBend * sin(v.yzx * 2.3 + vec3(1.0, 1.7, -1.3) * o + vec3(0.0, 2.0, 4.0) + 0.15 * gT) * vec3(1.0, 1.0, 1.0 - gPipe);
    r = max(length(w), 1e-3);
    // Shell in shell on the logarithm of the distance: hollow, stone, hollow, stone, for ever.
    float y = max(log(r) - gFlow, -9.0 * (1.0 - gPipe));
    y -= gRingK * exp(-3.0 * (y - gRing) * (y - gRing));
    float k = floor(y / (2.0 * LV_H) + 0.5);
    y -= 2.0 * LV_H * k;
    gSide = y > 0.0 ? 1.0 : 0.0;
    // The six faces of a cube, blown up into a ball, carry the rows of plumes.
    vec3 a = abs(w);
    vec2 g;
    float face, on = 1.1 * gPipe * p.z;
    if (a.x > a.y && a.x > a.z) { g = atan(w.yz / a.x) * 1.27324 + vec2(0.0, on); face = w.x > 0.0 ? 0.0 : 1.0; }
    else if (a.y > a.z) { g = atan(w.xz / a.y) * 1.27324 + vec2(0.0, on); face = w.y > 0.0 ? 2.0 : 3.0; }
    else { g = atan(w.xy / max(a.z, 1e-4)) * 1.27324; face = w.z > 0.0 ? 4.0 : 5.0; }
    float seed = 7.0 * face + 50.0 * gSide;
    vec3 q = lvStill(vec3(g.x, (gGap - abs(y)) * 1.27324, g.y), far / r * 1.27324, seed);
    gQ = vec3(q.x + seed, q.y, q.z);
    gShell = k;
    gLift = (gGap - abs(y)) * 1.27324 - q.y;
    float d = q.y;
    // Layer from layer.
    if (gHollow > 0.0) {
        float h = 0.22;
        float z = abs(q.y - h * floor(q.y / h + 0.5));
        d = max(d, min(0.5 * h * gHollow - z, -q.y));
    }
    d *= 0.42 * 0.785 * r / (1.0 + 0.6 * gRolled);
    gOnCut = c > d ? 1.0 : 0.0;
    return max(d, c);
}

vec3 lvFire(vec2 g, vec3 n, vec3 v, float hue) {
    vec2 c = floor(g), f = g - c;
    float d1 = 9.0, d2 = 9.0;
    vec2 id = c;
    for (int i = 0; i < 9; i++) {
        vec2 o = vec2(float(i % 3), float(i / 3)) - 1.0;
        vec2 h = vec2(lvHash(c + o), lvHash(c + o + 57.0));
        vec2 r = o + 0.15 + 0.7 * h - f;
        float d = dot(r, r);
        if (d < d1) { d2 = d1; d1 = d; id = c + o; } else d2 = min(d2, d);
    }
    float h1 = lvHash(id + 11.0), h2 = lvHash(id + 23.0), h3 = lvHash(id + 41.0);
    vec3 l = normalize(n + 1.1 * (vec3(h1, h2, h3) - 0.5));
    float x = dot(l, v);
    float lit = 0.25 + 1.2 * pow(0.5 + 0.5 * sin(9.0 * x + 6.0 * h1), 3.0);
    float edge = smoothstep(0.0, 0.25, sqrt(d2) - sqrt(d1));
    return lvInk(hue + 0.5 * x + 0.20 * (h2 - 0.5)) * lit * (0.6 + 0.4 * edge);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = neonSparkle() * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float climb = SND_CLIMB, drop = SND_IN_DROP;
    gT = uSoundTimeSped.x * 0.7 + uSoundTimeSped.y * 0.5;
    float tone = 0.7 * (k3 - 0.5) + 0.015 * gT + 0.17 * SND_SECTION_GLIDE + 0.05 * climb;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        vec3 c = 0.54 + 0.46 * cos(LV_TAU * (vec3(0.75, 0.13, 0.40) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.6), t);
    }
    float px = 1.0 / (uResolution.y * uCamFocal);
    gPix = px;
    gPhase = 0.5 * gT;
    gGap = 0.50 * (1.0 + 0.25 * uBackLayer);
    float up_ = mix(0.25, 1.7, k4) * (1.0 + 0.45 * pulse * (bass - 0.5));
    gRise[0] = 0.85 * up_ * (1.0 + 0.4 * uFrontLayer) * (1.0 - 0.3 * drop);
    gRise[1] = 0.6 * min(up_, 1.3);
    gRise[2] = 0.4 * min(up_, 1.3) * 2.0 * k1 * (1.0 + uFractal);
    gHollow = 0.2 * smoothstep(0.4, 1.4, climb) + 0.2 * smoothstep(2.4, 3.4, climb);
    gHollow = max(gHollow, 0.45 * smoothstep(0.35, 0.9, neonForm()));
    float curl = (0.05 + 1.9 * k2) * (1.0 + 0.25 * pulse * snare);
    gCurl[0] = 3.6 * curl;
    gCurl[1] = 2.8 * curl;
    gCurl[2] = 1.8 * curl;
    gRing = mix(-3.0, 3.0, 1.0 - kick);
    gRingK = 0.16 * pulse * smoothstep(0.02, 0.3, kick);
    gFlow = mix(0.10 * gT - 1.32, -0.62, drop);
    gPipe = drop;
    gGone = 0.9 * gT * drop;
    gClear = 0.80 * smoothstep(0.0, 0.35, drop) - 0.01;
    gTwist = 0.35 * drop;
    gSlab = mix(0.5 * LV_SLICE + 0.01, 0.16, smoothstep(0.3, 1.0, drop));
    gBend = 0.05 + 0.10 * k2 + 0.24 * k2 * k2 + 0.08 * mids + 0.10 * neonFlow() + 0.08 * neonChaos();
    gMid = vec3(0.45 * sin(0.3 * gT), -0.25, 0.0) * (1.0 - drop);
    gTurn = lvRot(1.2 * sin(0.21 * gT) * (1.0 - drop));
    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float far_ = mix(1.3, 0.75, k5) * mix(1.3, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.3 * uCamDolly);
    vec3 ro = vec3(0.0, 0.0, mix(-3.4 * far_, 0.9 * gT, drop));
    ro.xy += 0.22 * vec2(sin(0.7 * gT), cos(0.5 * gT)) * drop;
    vec3 rd = normalize(uCamBasis * vec3(uv, uCamFocal));
    gEye = ro;
    // Measured from the heart, and never far from it: a cut that only shaves the inner stone leaves round nests side by
    // side, which look back at you. Through the heart it shows ring in ring.
    vec3 way = normalize(vec3(0.35 * sin(0.4 * gT), 0.3 * cos(0.3 * gT), 1.0));
    float sweep = dot(gMid - ro, way) + 0.10 * sin(0.45 * gT) + 0.03 * climb + 0.30 * (k5 - 0.5);
    gCut = vec4(way, mix(sweep, -1.5, drop));
    float t = 0.05, eps = 0.001;
    vec3 P = ro, n = vec3(0.0), q = ro;
    float rolled = 0.0, side = 0.0, onCut = 0.0, lift = 0.0;
    int tap = -1, used = 0;
    for (int i = 0; i < LV_STEPS + 4; i++) {
        vec3 o = tap < 0 ? vec3(0.0) : 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = lvMap(tap < 0 ? ro + rd * t : P + o * eps);
        if (tap < 0) {
            q = gQ; rolled = gRolled; side = gSide + gShell; onCut = gOnCut; lift = gLift;
            if (d < px * t * (1.0 + float(i * i) * 0.0012)) { P = ro + rd * t; tap = 0; eps = max(px * t, 0.001); used = i; continue; }
            if (i > int(uSteps) || t > 14.0) break;
            t += max(d, 0.002 * t);
        } else {
            n += o * d;
            if (++tap == 4) break;
        }
    }
    vec3 col;
    float many = mix(2.0, 5.0, min(2.0 * k1, 1.0)) * mix(1.4, 3.6, max(2.0 * k1 - 1.0, 0.0));
    float band = q.y * many;
    float f = fract(band), id = floor(band);
    float soft = clamp(1.5 * fwidth(band), 0.001, 1.0);    // bands to a pixel
    float base = 0.33 * side;
    vec3 agate = lvInk(0.05 * id + base) * (0.12 + 0.8 * f * f);
    if (tap == 4) {
        n = n == vec3(0.0) ? -rd : normalize(n);
        float sun = clamp(0.5 + 0.5 * dot(n, vec3(0.4, 0.65, -0.65)), 0.0, 1.0);
        float fr = pow(1.0 - min(abs(dot(n, rd)), 1.0), 3.0);
        float up = smoothstep(-0.1, 0.9, lift);
        float hue = base + 0.35 * up;
        vec3 fire = lvFire(q.xz * mix(3.0, 13.0, k1), n, -rd, hue);
        // An oily film on the skin, its colour turned by the look; the grains lie under it.
        float film = hue + 0.55 * abs(dot(n, rd)) + 0.05 * rolled;
        col = lvInk(film) * 0.55 + fire * 0.45;
        col *= (0.22 + 1.5 * sun * sun) * (0.45 + 1.0 * up);
        col += lvInk(hue + 0.4) * fr * (0.2 + 0.8 * up);
        col += pow(max(dot(reflect(rd, n), vec3(0.4, 0.65, -0.65)), 0.0), 40.0) * 0.8;
        col *= clamp(1.2 - float(used) / 130.0, 0.35, 1.0);
        if (onCut > 0.5) {
            float g = fract(4.0 * band);
            g *= 1.0 - smoothstep(1.0 - min(4.0 * soft, 1.0), 1.0, g);
            col = agate * (0.75 + 0.4 * g * g) + lvInk(0.05 * id + base + 0.45) * smoothstep(0.86, 0.97, f) * (0.7 + 0.8 * hat);
            col *= 0.75 + 0.9 * pulse * 0.5 * live * sndChroma(mod(id, 12.0));
            col += sqr(max(k3 - 0.35, 0.0) / 0.65) * 0.45 * vec3(0.95, 0.92, 1.0);
            // Into the next band over a pixel, not with a step.
            col = mix(col, lvInk(0.05 * (id + 1.0) + base) * 0.09, smoothstep(1.0 - soft, 1.0, f));
            // Close to, every band is seen to be made of bands.
            float close = smoothstep(1.6, 0.4, t);
            float g2 = fract(20.0 * band);
            col *= mix(1.0, 0.55 + 0.9 * g2 * g2, close);
            col += lvInk(0.05 * id + base + 0.3 + 0.1 * floor(4.0 * band)) * smoothstep(0.8, 0.95, g) * 0.5 * close;
            col += 0.5 * lvFire(q.xz * 5.0 + id * 3.7, n, -rd, 0.05 * id + base) * f;
            float rim = soft / many;
            col += lvInk(base + 0.6) * 1.2 * smoothstep(0.05 + rim, rim, -q.y);
            col = mix(col, lvInk(base + 0.15) * 0.35, smoothstep(-rim, 0.0, q.y));
        }
    } else col = agate * 0.2;
    col = mix(lvInk(base + 0.5) * 0.10, col, exp(-0.010 * t * t));
    fragColor = vec4(neonFinish(col, 1.2), 1.0);
}
