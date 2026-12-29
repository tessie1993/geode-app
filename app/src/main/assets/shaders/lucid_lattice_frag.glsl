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

// Lucid Lattice: a grain of quasicrystal growing in the middle of a far larger one that streams past for ever.
//
// Fractal family: an icosahedral quasicrystal, cut and projected out of a six-dimensional lattice of cubes.
//
// Six axes run through the corners of an icosahedron. Round the six coordinates of a point along them and you hold one
// corner of a cube in six dimensions; three of its six dimensions say where that corner lies in our space, the other
// three how far it lies outside a window. Inside the window stands a star, the bigger the nearer the middle: that alone
// gives stars of every size, never in the same pattern twice, and the same crystal again at 4.236 times the size (the
// golden ratio cubed). Slide the window and stars shrink here while others swell there. Struts run where two families of
// planes cross, and live only where the crystal is dense.
// The great crystal is drawn at two of its sizes at once and always opens outward, the next size growing in the gaps.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the stars swell
//   kick       a shell runs outward from the heart, through grain and great crystal, stars and struts swelling in it
//   snare      the window slides aside and springs back: stars go out and others light
//   notes      twelve pitch classes are the twelve five-fold directions: the struts that point there burn
//   mids       open the great crystal outward and bend its beams
//   hats       threads of light along the struts
//   pitch      the height of the light
//   build      with every bar the grain grows another layer and its stars draw out into spikes
//   drop       the grain opens into a hollow cage, perfect symmetry falls into place and we hang inside the crystal
//   section    another axis of symmetry to look along, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Swell        how far bass, kick and snare move the crystal
//   TEXTURE  Inlay        plain polished faces .. faces cut with the pattern again and again
//   FLOW     Slip         the window at rest, perfect symmetry .. sliding far, no two alike
//   TONE     Minerals     turns the hues, from smoky to clear
//   BUILD    Stars        round gems on thick beams .. long needles on wires
//   SPACE    Distance     close among the stars .. far off, the whole grain in view
//
// Morph and Turbulence loosen the window, Warp bends the beams, Fractal and Front layer grow the grain, Spawn sets more
// stars, Back layer opens the great crystal.
//
// Written from scratch from the cut-and-project construction; no code was taken from any published shader.

#define LA_TAU 6.2831853
#define LA_PHI 1.6180340
#define LA_STEPS 84
/** One over the length of (1, golden ratio). */
#define LA_N 0.5257311

vec3 gInk[12];
vec3 gEye;
vec3 gSlip;       // where the window stands: 0 is perfect symmetry about the heart
float gBig[2];    // the great crystal's two sizes
float gHere[2];   // and how much of each is there
float gGrain;     // the grain's radius
float gHollow;    // and that of the hole in it
float gRoom;      // the clearing in the great crystal that it hangs in
float gFine;      // the grain's own size
float gStar;
float gSpike;
float gBeam;
float gKeep;      // how dense the crystal must be for a strut to live
float gRing;
float gRingK;
float gWarp;
vec3 gAxis;       // the five-fold line we look along when the cages open
float gCages;     // how far the nest of cages has opened, out from the heart
float gNest;      // where along it we are: one cage further out for every whole number
float gTurn;      // how much each cage is turned against the one inside it
float gNear;      // how far the point is from the eye
vec3 gJoin;       // the thickness of the three kinds of bar: from star to corner, star to middle, corner to middle
float gTime;
// what laMap() met
float gPart;      // 0 strut or vault, 1 star
float gLevel;
float gRank;
vec3 gLocal;
float gDense;     // the sum of the crystal's waves there

vec3 laInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** A point's six coordinates along the icosahedron's axes. */
void laSix(vec3 p, out vec3 a, out vec3 b) {
    a = LA_N * (p + LA_PHI * p.yzx);
    b = LA_N * (LA_PHI * p.yzx - p);
}

/** The same in the three dimensions we do not see. */
void laSixHid(vec3 p, out vec3 a, out vec3 b) {
    a = LA_N * (LA_PHI * p - p.yzx);
    b = -LA_N * (LA_PHI * p + p.yzx);
}

float laMax(vec3 a) { return max(a.x, max(a.y, a.z)); }
float laMin(vec3 a) { return min(a.x, min(a.y, a.z)); }

/** Squared distance to the line where two families of planes cross: s the sign of their angle, three pairs at once. */
vec3 laLine(vec3 x, vec3 y, float s) { return (x * x + y * y - s * 0.8944272 * x * y) * 1.25; }

/** The crystal as light: its waves summed, drawn in contours. The far field, and the inlay of every face. */
float laWaves(vec3 q) {
    vec3 a, b;
    laSix(q, a, b);
    a = cos(LA_TAU * a);
    b = cos(LA_TAU * b);
    return a.x + a.y + a.z + b.x + b.y + b.z;
}

/** The crystal at p, in its own units: thick and there scale its struts and stars. x the struts' distance, y the stars'. */
vec2 laCrystal(vec3 p, float there, float swell, float keep, out float rank, out vec3 at, out float dense6) {
    vec3 u, v, gu, gv;
    laSix(p, u, v);
    laSixHid(gSlip, gu, gv);
    u += gu;
    v += gv;
    vec3 dense = cos(LA_TAU * u) + cos(LA_TAU * v);
    u -= floor(u + 0.5);
    v -= floor(v + 0.5);
    float wall = 0.5 - max(laMax(abs(u)), laMax(abs(v)));
    vec3 m = u - v, s = u + v;
    vec3 a = 0.5 * LA_N * (m + LA_PHI * s.zxy);
    vec3 b = 0.5 * LA_N * (LA_PHI * m - s.zxy);
    float off = length(b);
    float in_ = smoothstep(0.30, 0.03, off);
    laSixHid(b, gu, gv);
    // Near a star the beams bend in to meet at its middle.
    float far = length(a);
    float pull = in_ * smoothstep(0.42, 0.10, far);
    vec3 us = u - gu, vs = v - gv;
    u -= pull * gu;
    v -= pull * gv;
    float l = laMin(laLine(u, u.yzx, 1.0));
    l = min(l, laMin(laLine(v, v.yzx, -1.0)));
    l = min(l, laMin(laLine(u, v, 1.0)));
    l = min(l, laMin(laLine(u, v.yzx, -1.0)));
    l = min(l, laMin(laLine(u, v.zxy, 1.0)));
    float d6 = (dense.x + dense.y + dense.z) / 6.0;
    float beam = sqrt(max(l, 0.0)) - gBeam * there * (0.8 + 0.5 * swell) * clamp(2.2 * (d6 - keep), -0.6, 1.8);
    float die = max(laMax(abs(us)), laMax(abs(vs)));
    float r = gStar * there * in_ * (1.0 + swell);
    dense6 = 6.0 * d6;
    float star = (mix(die, far, -gSpike) - 0.72 * r) / (1.0 + 1.6 * max(gSpike, 0.0));
    if (r < 0.01) star = 1.0;
    // Never further than the edge of this cell, beyond which another star may stand.
    float reach = max(wall, 0.0) + 0.10;
    rank = in_;
    at = a;
    return vec2(beam, min(star, reach));
}

float laRod(vec3 p, vec3 a, vec3 b) {
    p -= a;
    b -= a;
    return length(p - b * clamp(dot(p, b) / dot(b, b), 0.0, 1.0));
}

/** Cage in cage for ever, each the golden ratio larger: the twelve stars, twenty corners and thirty edges of the crystal's own axes. */
float laCages(vec3 p, float r, out float where_) {
    r = max(r, 1e-3);
    float x = log2(r) * 1.4404201 - gNest;
    float k = floor(x);
    // Each a little turned about the line we look along.
    float a = gTurn * x;
    float c = cos(a), s = sin(a);
    p = p * c + cross(gAxis, p) * s + gAxis * dot(gAxis, p) * (1.0 - c);
    // Into one of the hundred and twenty wedges the fifteen mirrors make.
    const vec3 m = vec3(0.3090170, -0.8090170, -0.5);
    for (int i = 0; i < 3; i++) {
        p = abs(p);
        p -= 2.0 * min(0.0, dot(p, m)) * m;
    }
    p = abs(p);
    float near = smoothstep(0.35, 1.5, gNear);
    float best = 1e3;
    where_ = k;
    for (int i = 0; i < 2; i++) {
        float n = k + float(i);
        float size = exp2((n + gNest) * 0.6942419);
        vec3 q = p / size;
        // The cage breathes between its three solids: which of the three points stands out.
        float w = 0.5 + 0.5 * sin(0.9 * n + 0.35 * gTime);
        vec3 A = vec3(0.8506508, 0.0, 0.5257311) * mix(1.12, 0.98, w);
        vec3 B = vec3(0.9341724, 0.3568221, 0.0) * mix(0.96, 1.10, w);
        vec3 C = vec3(1.0, 0.0, 0.0) * 0.98;
        vec3 ab = 0.5 * (A + B), bc = 0.5 * (B + C), ca = 0.5 * (C + A);
        vec3 bar = gJoin * near;
        float d = min(laRod(q, A, B) - bar.x, min(laRod(q, A, C) - bar.y, laRod(q, B, C) - bar.z));
        // The same triangle again inside every triangle, and once more.
        float fine = min(laRod(q, ab, bc), min(laRod(q, bc, ca), laRod(q, ca, ab))) - 0.30 * bar.x;
        d = min(d, fine);
        vec3 o = q - A;
        d = min(d, mix(length(o), max(abs(o.x) + 0.0, max(abs(o.y), abs(o.z))), 0.4) - 0.085 * near);
        d *= size;
        if (d < best) { best = d; where_ = n; }
    }
    return best * 0.9;
}

float laMap(vec3 p) {
    gNear = length(p - gEye);
    float r = length(p);
    vec3 w = p + gWarp * sin(1.3 * p.yzx + vec3(0.0, 2.1, 4.2) + 0.25 * gTime);
    float ring = gRingK * exp(-3.0 * (r - gRing) * (r - gRing));
    float best = 1e3;
    // The grain's skin follows the die's twelve faces a little, so it is a crystal and not a ball.
    float die = max(laMax(abs(LA_N * (p + LA_PHI * p.yzx))), laMax(abs(LA_N * (LA_PHI * p.yzx - p))));
    float skin = mix(r, die, 0.75);
    float edge = max(skin - gGrain, gHollow - r);
    for (int i = 0; i < 3; i++) {
        float size = i == 2 ? gFine : gBig[i];
        float there = i == 2 ? 1.0 : gHere[i];
        float cut;
        if (i == 2) cut = edge;
        else cut = max(gRoom, gCages) - r;
        // Outside its own part of the world a crystal thins away to nothing.
        if (cut > 0.25 * size) { best = min(best, cut - 0.12 * size); continue; }
        if (there < 0.02) continue;
        there *= smoothstep(0.25 * size, -0.35 * size, cut);
        float rank;
        vec3 at;
        float dense;
        vec2 c = laCrystal((i == 2 ? p : w) / size, there, ring, i == 2 ? gKeep : gKeep + 0.10, rank, at, dense);
        float d = min(c.x, c.y) * size;
        if (d < best) {
            best = d;
            gPart = c.x < c.y ? 0.0 : 1.0;
            gLevel = float(i);
            gRank = rank;
            gLocal = c.x < c.y ? at : at;
            gDense = dense;
        }
    }
    if (gCages > 0.02) {
        float where_;
        float d = max(laCages(p, r, where_), r - gCages);
        if (d < best) {
            best = d;
            gPart = 2.0;
            gLevel = where_;
            gRank = 0.0;
            gLocal = p;
        }
    }
    return max(best * 0.86, 0.55 - gNear);
}

vec3 laSky(vec3 d, float rough) {
    vec3 q = d * 1.35 + 0.10 * sin(2.6 * d.yzx + vec3(0.0, 2.0, 4.0) + 0.22 * gTime);
    float open = 1.0 + 0.25 * uBackLayer;
    float v = laWaves(q * open + 0.4 * gSlip);
    float w = laWaves(q * open * (rough > 0.5 ? 1.0 : LA_PHI * LA_PHI) + 0.07 * v + 0.05 * gTime * vec3(0.3, 0.2, 0.1));
    float f = 0.42 * v + 0.30 * w - 0.10 * gTime;
    float e = abs(fract(f) - 0.5) * 2.0;
    float px = clamp(fwidth(f) * 2.0, 0.02, 1.0);
    vec3 c = laInk(0.55 + 0.045 * v + 0.05 * floor(f)) * (0.02 + 0.22 * e * e);
    if (rough > 0.5) return c * 1.2;
    c += laInk(0.10 + 0.06 * w) * smoothstep(1.0 - 1.5 * px - 0.05, 1.0, e) * 0.45 * smoothstep(1.0, 0.3, px);
    // The spots an X-ray leaves behind such a crystal.
    float spot = smoothstep(3.4, 5.6, w);
    c += laInk(0.35 + 0.05 * v) * spot * 0.8;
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
    float into = smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float barsIn = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.35 * climb);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pulse = 2.0 * k0;
    gTime = clock.x + 0.5 * clock.y;

    float tone = 0.70 * (k3 - 0.5) + 0.02 + 0.17 * sect + 0.045 * climb + 0.30 * drop + 0.006 * clock.y;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.14 * sin(LA_TAU * x) + 0.46 * smoothstep(0.30, 0.45, x) * smoothstep(0.85, 0.68, x);
        vec3 c = 0.5 + 0.5 * cos(LA_TAU * (vec3(0.0, 0.30, 0.62) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.65), t);
    }

    float loose = (0.10 + 0.30 * abs(2.0 * k2 - 1.0) * step(0.5, k2) + 0.10 * neonForm() + 0.10 * neonChaos()) * min(2.0 * k2, 1.0);
    loose *= 1.0 - 0.95 * smoothstep(0.1, 0.9, drop);
    gSlip = loose * vec3(sin(0.31 * gTime), sin(0.23 * gTime + 2.0), sin(0.27 * gTime + 4.0));
    gSlip += 0.10 * pulse * snare * vec3(0.6, -0.5, 0.62) * min(2.0 * k2, 1.0);

    // The great crystal opens outward for ever: one turn of the golden ratio cubed, then the next size takes its place.
    float zoom = 0.055 * clock.y + 0.035 * clock.x + 0.30 * drop + 0.05 * climb;
    float f = fract(zoom);
    float s0 = 2.1 * exp2(2.0826 * f);
    gBig[0] = s0;
    gBig[1] = s0 / 4.2360680;
    gHere[0] = smoothstep(1.0, 0.62, f);
    gHere[1] = smoothstep(0.10, 0.75, f);

    gFine = 1.20 * exp2(-0.13 * min(climb, 6.0));
    gGrain = (1.40 + 0.07 * min(climb, 6.0) + 0.10 * sin(LA_TAU * 41.0 / 600.0 * barsIn)) * (1.0 + 0.25 * uFrontLayer + 0.20 * uFractal);
    gGrain = mix(gGrain, 0.60, drop);
    gHollow = 0.0;
    gStar = (mix(0.54, 0.38, k4) + 0.06 * uSpawn) * (0.80 + 0.55 * pulse * bass);
    gSpike = mix(-0.95, 0.95, k4) + 0.45 * sin(LA_TAU * 53.0 / 600.0 * barsIn + 2.5) * (1.0 - tight) + 0.55 * tight - 0.25 * drop;
    gSpike = clamp(gSpike, -1.0, 1.15);
    gCages = 12.0 * smoothstep(0.0, 0.8, drop) * smoothstep(0.0, 0.8, drop);
    gNest = 0.13 * clock.y + 0.10 * clock.x;
    gTurn = 2.2 * (k2 - 0.5) + 0.35 * sin(0.21 * gTime);
    gJoin = mix(0.070, 0.011, k4) * (0.72 + 0.75 * pulse * bass) * (1.0 + 0.6 * sin(0.3 * gTime + vec3(0.0, 2.1, 4.2)));
    gBeam = mix(0.105, 0.050, k4) * (0.78 + 0.60 * pulse * bass);
    gKeep = 0.12 - 0.08 * uSpawn + (k4 < 0.5 ? 0.80 : 0.24) * (0.5 - k4);
    gRing = 5.5 * (1.0 - kick);
    gRingK = 0.9 * pulse * smoothstep(0.02, 0.35, kick);
    gWarp = 0.05 + 0.10 * pulse * mids + 0.16 * neonFlow() + 0.06 * neonChaos();

    // Where we look from: from one axis of symmetry to the next, never by the straight way.
    vec3 axes[5];
    axes[0] = normalize(vec3(0.35, 1.0, 0.9));
    axes[1] = normalize(vec3(0.0, 1.0, LA_PHI));
    axes[2] = normalize(vec3(1.0, 0.75, 0.25));
    axes[3] = normalize(vec3(1.0, 1.0, 1.0));
    axes[4] = normalize(vec3(-0.25, 0.30, 1.0));
    float go = 0.40 * barsIn + 0.9 * sect;
    float gi = floor(go), gf = smoothstep(0.0, 1.0, go - gi);
    vec3 from = normalize(mix(axes[int(mod(gi, 5.0))], axes[int(mod(gi + 1.0, 5.0))], gf));
    from += 0.12 * vec3(sin(0.21 * gTime), cos(0.17 * gTime), sin(0.13 * gTime + 1.0));
    from = normalize(mix(from, axes[1] + 0.035 * vec3(sin(0.4 * gTime), 0.0, cos(0.33 * gTime)), smoothstep(0.0, 1.0, drop) * 0.92));
    float dist = mix(2.4, 5.0, k5) + 0.55 * sin(0.24 * clock.x + 0.5) + 0.5 * tight;
    dist = mix(dist, mix(1.9, 3.4, k5), drop) * (1.0 - 0.25 * uCamDolly);
    gRoom = mix(0.98 * dist + 0.25 * sin(0.2 * clock.x), 0.70, drop) * (1.0 + 0.25 * uBackLayer);
    vec3 ro = from * dist;
    gEye = ro;
    gAxis = from;
    vec3 aim = 0.35 * vec3(sin(0.3 * gTime + 1.0), sin(0.23 * gTime), cos(0.27 * gTime)) * (1.0 - 0.8 * drop);
    vec3 fw = normalize(aim - ro);
    float bank = 0.35 * sin(0.19 * gTime) + 0.22 * uCamPos.x + 0.6 * sect;
    vec3 side = normalize(cross(vec3(0.0, 1.0, 0.02), fw));
    vec3 over = cross(fw, side);
    vec3 rt = cos(bank) * side + sin(bank) * over;
    vec3 up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.92, 0.66, drop) * mix(0.72, 1.0, narrow);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.3 / (uResolution.y * max(focal, 0.2));
    float high = mix(0.5, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 key = normalize(0.7 * rt + (0.2 + 1.1 * high) * up - 0.6 * fw);

    float t = 0.05;
    bool hit = false;
    int tap = 0;
    int used = 0;
    vec3 n = vec3(0.0);
    float part = 0.0, level = 0.0, rank = 0.0, dense = 0.0;
    vec3 local = vec3(0.0);
    float air = 1.0;
    float glow = 0.0, haze = 0.0;
    int most = int(clamp(uSteps * 0.78, 36.0, float(LA_STEPS)));
    for (int i = min(int(uLife), 0); i < LA_STEPS + 5; i++) {
        vec3 o = vec3(0.0);
        if (hit && tap < 4) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        bool open = hit && tap == 4;
        float d = laMap(ro + rd * t + (open ? n * 0.16 : o * max(0.7 * px * t, 0.0012)));
        if (open) {
            // How open the air is above this point: corners lie in their own shade.
            air = clamp(d / 0.16, 0.0, 1.0);
            break;
        }
        if (hit) {
            n += o * d;
            if (++tap == 4) n = normalize(n + 1e-6);
            continue;
        }
        used = i;
        if (gLevel > 1.5) glow += 0.010 / (0.05 + d) * smoothstep(0.9, 0.2, length(ro + rd * t));
        haze += 0.012 / (0.03 + d) * exp(-0.25 * t) * (gPart < 0.5 ? 1.0 : 0.3);
        if (d < px * t) { hit = true; part = gPart; level = gLevel; rank = gRank; local = gLocal; dense = gDense; continue; }
        if (i >= most || t > 11.0) break;
        t += d;
    }
    vec3 look = rd;
    if (hit) look = reflect(rd, n);
    vec3 col = laSky(look, hit ? 1.0 : 0.0);
    if (hit) {
        vec3 p = ro + rd * t;
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - c1, 4.0);
        float lit = max(dot(n, key), 0.0);
        float ao = clamp(1.25 - float(used) / 70.0, 0.25, 1.0) * (0.22 + 0.78 * air);
        float r = length(p);
        float ring = gRingK * exp(-3.0 * (r - gRing) * (r - gRing));
        // Which of the twelve five-fold directions this lies in, and whether its note sounds.
        vec3 a, b;
        laSix(p / max(r, 1e-3), a, b);
        float to = 0.0, note = 0.0;
        for (int i = 0; i < 6; i++) {
            float x = i < 3 ? a[i] : b[i - 3];
            float e = smoothstep(0.70, 0.97, abs(x));
            note += e * sndChroma(float(i) + (x < 0.0 ? 6.0 : 0.0));
            to += e * float(i);
        }
        note *= note * live;
        float base = level < 1.5 ? 0.06 : 0.48;
        if (part > 1.5) base = fract(0.17 * level);
        vec3 own = laInk(base + 0.10 * rank + 0.05 * to + 0.05 * r);
        vec3 c;
        // The crystal's waves cut into its own faces.
        float size = part > 1.5 ? exp2((level + gNest) * 0.6942419) : level < 0.5 ? gBig[0] : (level < 1.5 ? gBig[1] : gFine);
        if (part < 0.5) local = p / size;
        float grain = (part > 1.5 ? 1.2 : 1.6) * LA_PHI * LA_PHI;
        float fine = px * t / size * grain;
        float wave = laWaves(local * grain) + (0.10 + 0.7 * k1) * laWaves(local * grain * LA_PHI * LA_PHI) * smoothstep(0.045, 0.012, fine);
        float cut = abs(fract(0.55 * wave) - 0.5) * 2.0;
        float inlay = smoothstep(0.62 - 4.0 * fine, 0.72 + 4.0 * fine, cut) * smoothstep(0.13, 0.045, fine) * smoothstep(0.0, 0.5, k1);
        // The grain's middle burns.
        float heart = level > 1.5 || part > 1.5 ? smoothstep(0.75, 0.0, r) : 0.0;
        own = mix(own, laInk(0.30 + 0.05 * wave), heart);
        if (part > 1.5) local /= size;
        if (part < 0.5) {
            own = mix(own, laInk(base + 0.22), inlay * 0.75);
            c = own * (0.14 + 1.05 * lit + 0.20 * (0.5 + 0.5 * n.y)) + col * (0.35 + 1.1 * fr);
            c += laInk(base + 0.36 + 0.06 * to) * (0.12 + 1.5 * note + 0.5 * hat) * pow(c1, 3.0);
            c += laInk(base + 0.34) * inlay * max(k1 - 0.4, 0.0) * 1.1;
        } else {
            vec3 deep = laInk(base + 0.20 + 0.08 * wave * 0.3);
            c = mix(own, deep, inlay * 0.85) * (0.12 + 0.95 * lit) + col * (0.35 + 1.2 * fr);
            c += laInk(base + 0.34) * inlay * (0.10 + 0.8 * k1 * (0.2 + note)) + own * (0.9 * note + 0.04);
        }
        c += mix(own, vec3(1.0, 0.95, 0.9), 0.55) * pow(max(dot(look, key), 0.0), 36.0) * (0.9 + 0.9 * hat);
        c += own * ring * 0.45;
        c *= ao;
        float mist = 1.0 - exp(-0.030 * t * t);
        col = mix(c, laSky(rd, 1.0) * 0.40, clamp(mist, 0.0, 0.95));
    }
    col += laInk(0.34) * glow * (0.10 + 0.25 * bass * k0);
    col += laInk(0.12 + 0.03 * t) * haze * 0.03;
    col *= 1.0 - 0.20 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.8 * neonGlow()), 1.0);
}
