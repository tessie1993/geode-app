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

// Jelly Abyss: lanterns of glass, spun as fine as radiolaria, drift in deep water. Each is a sphere of hexagonal openwork
// with a smaller sphere in it, and a smaller one in that, held together by long glass spines that stand far out into the
// dark. We are inside such a lantern ourselves: its walls are the far edge of the sea.
//
// Fractal family: Goldberg polyhedra, one in another. All directions are folded by the mirrors of the icosahedron onto one
// small triangle, and that is paved with hexagons; in every hexagon lies a net three times as fine, and in that one more.
// At the drop the same symmetry is used at the next size up: every spine bears a lantern, whose spines bear lights.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the shells breathe, one out as the next goes in, and the light in the heart swells
//   kick       a sphere of light leaves the heart, passes out through shell after shell and away into the water
//   snare      the knots of the net flash
//   hats       the tips of the spines
//   notes      groups of pores, twelve ways alike round the sphere, fill with a film of light
//   mids       turn the shells against each other
//   treble     the finest net inside the pores
//   pitch      where the lamp stands
//   beat       other points of light flash in the water at each
//   build      each bar one more shell grows inside, and we sink in through the outer net
//   drop       it opens: twelve lanterns ride out on the twelve spines of the first, buds that open into petals, and a
//              stream of others passes close by; other colours
//
// Morph rounds the pores from hexagons to rings, Warp drives the currents, Turbulence tumbles the lanterns, Spawn adds
// lanterns far off, Fractal brings out the nets within nets, Front layer thickens the glass, Back layer lights the water.
// Knobs: PULSE how the shells breathe and flash; TEXTURE open rings to nets in nets; FLOW drift and turning; TONE the hues;
// BUILD hair-thin glass to heavy tracery; SPACE from afar to close.
//
// Cost: nothing is marched: spheres and spines are met exactly, and sorted. Own code.

#define JA_TAU 6.2831853
#define JA_HITS 16
#define JA_LANTERNS 25
#define JA_VAST 5

const vec3 JA_M = vec3(-0.5, -0.8090170, 0.3090170);      // with x = 0 and y = 0 the mirrors of the icosahedron
const vec3 JA_F3 = vec3(0.0, 0.3568221, 0.9341724);       // where three meet: the middle of the triangle
const vec3 JA_F5 = vec3(0.5257311, 0.0, 0.8506508);       // where five meet: its corner

vec3 gInk[12];
float gT;
float gTone;
float gOther;
float gAccent;
float gPx;
float gAwake;
float gRound;
float gFat;
float gNet;
float gSnare;
float gTreb;
float gFront;
float gRingOn;
int gNets;
vec3 gLamp;

vec4 gHit[JA_HITS];
float gAt[JA_HITS];
int gHits;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** Puts a hit in its place among the others, the nearest first. */
void put(float t, vec4 c) {
    if (c.a <= 0.003) return;
    int i = min(gHits, JA_HITS - 1);
    if (gHits == JA_HITS && t > gAt[i]) return;
    for (int k = 0; k < JA_HITS; k++) {
        if (i == 0 || gAt[i - 1] <= t) break;
        gAt[i] = gAt[i - 1];
        gHit[i] = gHit[i - 1];
        i--;
    }
    gAt[i] = t;
    gHit[i] = c;
    gHits = min(gHits + 1, JA_HITS);
}

mat3 turnBy(vec3 a) {
    vec3 c = cos(a), s = sin(a);
    return mat3(c.y * c.z, c.y * s.z, -s.y,
                s.x * s.y * c.z - c.x * s.z, s.x * s.y * s.z + c.x * c.z, s.x * c.y,
                c.x * s.y * c.z + s.x * s.z, c.x * s.y * s.z - s.x * c.z, c.x * c.y);
}

/** Folds the direction p onto the one triangle, and takes two more directions with it. */
void fold(inout vec3 p, inout vec3 a, inout vec3 b) {
    for (int i = 0; i < 5; i++) {
        vec2 s = vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0);
        p.xy *= s; a.xy *= s; b.xy *= s;
        float d = dot(p, JA_M);
        if (d >= 0.0) break;
        p -= 2.0 * d * JA_M;
        a -= 2.0 * dot(a, JA_M) * JA_M;
        b -= 2.0 * dot(b, JA_M) * JA_M;
    }
}

/** The hexagon g lies in: x, y the ways to its nearest and next side, z a number of its own; side the way to the nearest. */
vec3 hexes(vec2 g, out vec2 side) {
    const vec2 s = vec2(1.7320508, 1.0);
    vec2 a = mod(g, s) - 0.5 * s, b = mod(g + 0.5 * s, s) - 0.5 * s;
    vec2 a2 = mod(g + 0.5 * s, s) - 0.5 * s;
    vec2 h = dot(a, a) < dot(a2, a2) ? a : a2;
    vec2 c = g - h;
    vec2 q = abs(h);
    vec3 v = vec3(q.y, dot(q, vec2(0.8660254, 0.5)), abs(dot(q, vec2(0.8660254, -0.5))));
    float top = max(v.x, max(v.y, v.z)), low = min(v.x, min(v.y, v.z)), mid = v.x + v.y + v.z - top - low;
    vec2 u = v.y >= top ? vec2(0.8660254, 0.5) : (v.x >= top ? vec2(0.0, 1.0) : vec2(0.8660254, -0.5));
    side = u * vec2(h.x < 0.0 ? -1.0 : 1.0, h.y < 0.0 ? -1.0 : 1.0);
    // Round pores: the way to the side bends into the way to a circle.
    float ring = length(h);
    float d = mix(0.5 - top, 0.5 - ring * 0.97, gRound);
    side = normalize(mix(side, h / max(ring, 1.0e-3), gRound));
    return vec3(d, 0.5 - mid, fract(sin(dot(floor(c * 4.0 + 0.5), vec2(12.98, 78.23))) * 43758.5));
}

/** Glass: clear in the middle, bright at its rims. n the way it faces. */
vec4 glass(vec3 n, vec3 rd, vec3 lamp, vec3 dye, vec3 rimDye) {
    float f = 1.0 - abs(dot(n, rd));
    vec3 e = reflect(rd, n);
    float shine = pow(max(dot(e, lamp), 0.0), 26.0);
    float sheen = smoothstep(0.3, 0.95, 0.5 + 0.5 * sin(4.0 * e.x + 5.0 * e.y));
    float key = max(dot(n, lamp), 0.0);
    vec3 c = dye * (0.015 + 0.34 * key * key * key + 0.16 * sheen) + mix(dye, rimDye, 0.6) * f * f * f * 1.25 + (0.25 + 0.75 * dye) * shine * 0.6;
    return vec4(c, 0.62 + 0.38 * f);
}

/** One shell, seen at p (a direction from its middle). many: how many hexagons along the triangle's side. */
vec4 shell(vec3 p, vec3 rd, vec3 lamp, float many, float px, bool front, float near, vec3 dye, vec3 rimDye, float hue, float wave, float seed) {
    fold(p, rd, lamp);
    vec3 e1 = normalize(JA_F5 / dot(JA_F5, JA_F3) - JA_F3), e2 = cross(JA_F3, e1);
    float w = dot(p, JA_F3);
    vec2 q = vec2(dot(p, e1), dot(p, e2)) / w;
    float unit = 1.3231 / many;                                  // the side of a triangle of the paving
    vec2 g = (q - vec2(0.7639, 0.0)) / unit;
    float slant = max(abs(dot(p, rd)), 0.10);
    float foot = px / unit / slant * 0.8;
    vec4 sum = vec4(0.0);
    vec3 out_ = front ? p : -p;
    float film = 0.0, scale = 1.0;
    for (int i = 0; i < 3; i++) {
        if (i >= gNets) break;
        float on = i == 0 ? 1.0 : gNet * (i == 1 ? 1.0 : 0.8) * (1.0 - smoothstep(0.12, 0.35, foot * scale));
        if (on <= 0.01) break;
        vec2 side;
        vec3 h = hexes(g * scale, side);
        // Thicker where three struts meet.
        float knot = exp(-(h.x + h.y) * 9.0);
        float fat = (i == 0 ? 0.105 : 0.060) * gFat * (1.0 + 0.9 * knot);
        float f = foot * scale;
        float edge = smoothstep(fat + f, max(fat - f, 0.0), h.x) * on * min(1.0, fat / max(f, 1.0e-4));
        if (i == 0) {
            float note = sndChroma(floor(h.z * 12.0)) * gAwake;
            film = note * note * smoothstep(0.0, 0.45, h.x);
        }
        float x = clamp(h.x / fat, 0.0, 1.0);
        vec3 n = normalize(out_ * sqrt(max(1.0 - x * x, 0.03)) - (e1 * side.x + e2 * side.y) * x);
        vec4 c = glass(n, rd, lamp, i == 0 ? dye : mix(dye, rimDye, 0.35), rimDye);
        c.rgb *= i == 0 ? 1.0 : 0.55 + 0.7 * gTreb;
        c.rgb += (rimDye + 0.35) * knot * gSnare * (i == 0 ? 0.6 : 0.2);
        c.rgb += (dye + 0.10) * wave * (i == 0 ? 0.8 : 0.4);
        if (i > 0) c *= 0.48;
        c *= edge;
        sum += (1.0 - sum.a) * c;
        scale *= 3.0;
    }
    // A film of light stands in the pores that sound.
    float thin = 1.0 - slant;
    vec3 soap = ink(hue + 0.16 * thin + 0.10 * seed);
    sum += (1.0 - sum.a) * vec4(soap * (0.50 * film * (0.4 + thin) + 0.03 * thin * thin + 0.12 * wave), 0.25 * film + 0.06 * thin);
    // What is near the eye is clear, not milky.
    return sum * near;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gAwake = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * gAwake;
    gSnare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * gAwake * (0.3 + 1.4 * k0);
    float hat = min(neonSparkle(), 1.0) * gAwake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    gTreb = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2);
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.6);
    float bars = SND_BAR_COUNT + into;
    float climb = min(SND_CLIMB, 5.0);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pace = 0.3 + 1.4 * k2;
    float dive = drop * drop * (3.0 - 2.0 * drop);
    gT = 0.5 * (uSoundTimeSped.x + uSoundTimeSped.y) * pace;

    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0;
        vec3 c = 0.5 + 0.5 * cos(JA_TAU * (vec3(0.0, 0.36, 0.64) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.8), t);
    }
    gTone = 0.50 * (k3 - 0.5) + 0.006 * bars + 0.03 * sect + 0.41 - 0.27 * dive;     // the glass
    gOther = -0.13 + 0.33 * dive;                                                    // the water
    gAccent = 0.43 + 0.32 * dive;                                                    // the light in the heart
    gRound = clamp(0.35 + 0.45 * sin(0.9 * bars) * 0.6 + 0.6 * neonForm(), 0.0, 1.0);
    gFat = exp2(2.2 * (k4 - 0.5)) * (1.0 + 0.6 * uFrontLayer);
    gNet = clamp(2.0 * k1 - 0.15 + 0.6 * uFractal, 0.0, 1.0);
    gFront = 7.0 * (1.0 - sqrt(kick));
    gRingOn = smoothstep(0.0, 0.25, kick) * (1.0 - 0.75 * smoothstep(0.55, 1.0, kick)) * (0.4 + 1.2 * k0);

    // ---- the eye ----
    float a = 0.36 * bars * pace + 0.5, lift = 0.35 * sin(0.55 * bars + 0.4);
    float level_ = 2.0 + 0.62 * sin(1.35 * bars + 1.2);
    level_ = mix(level_, 1.95 - 0.25 * climb, SND_IN_BUILD);
    float dist = mix(level_, 2.45 + 0.45 * sin(0.8 * bars), dive) * exp2(-0.9 * (k5 - 0.5)) / mix(1.0, clamp(uSceneView.x, 0.6, 1.0), 0.8);
    vec3 dir = normalize(vec3(cos(a), lift, sin(a)));
    vec3 ro = dir * dist;
    vec3 aim = 0.62 * vec3(sin(0.8 * bars), 0.6 * cos(0.63 * bars), cos(0.8 * bars)) * mix(1.0, 1.6, dive);
    vec3 fw = normalize(aim - ro);
    vec3 up0 = normalize(vec3(0.25 * sin(0.5 * bars), 1.0, 0.0));
    vec3 rt = normalize(cross(up0, fw)), up = cross(fw, rt);
    float focal = uCamFocal * 0.80 * (1.0 + 0.10 * uCamDolly);
    vec3 look = uCamBasis * vec3(uv, focal);
    vec3 rd = normalize(rt * look.x + up * look.y + fw * look.z);
    gPx = 1.4 / uResolution.y / focal;
    float high = mix(0.6, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    gLamp = normalize(-0.5 * fw + 0.7 * rt * sin(0.6 * bars) + up * (0.2 + 1.1 * high));

    // ---- the water, and the walls of the lantern we are in ----
    vec3 q = rd * 2.4 + vec3(0.0, -0.10, 0.06) * gT;
    float bend = 0.55 + 0.5 * neonFlow();
    vec3 w1 = q + bend * sin(q.yzx * 1.7 + vec3(0.13, 0.17, 0.11) * gT);
    vec3 w2 = w1 + 0.6 * bend * sin(w1.zxy * 2.9 - 0.15 * gT);
    float s1 = sin(w2.x * 2.1 + w2.y * 1.3), s2 = sin(w2.y * 4.3 - w2.z * 3.1 + 2.0 * s1);
    float vein = pow(1.0 - abs(s1), 5.0), vein2 = pow(1.0 - abs(s2), 7.0);
    float above = 0.5 + 0.5 * rd.y;
    float around = atan(rd.z, rd.x);
    float shaft = (0.5 + 0.5 * sin(9.0 * around + 2.0 * s1 + 0.2 * gT)) * (0.5 + 0.5 * sin(23.0 * around - 0.3 * gT + s1));
    shaft *= smoothstep(-0.3, 0.9, rd.y);
    vec3 sea = ink(gTone + gOther), sea2 = ink(gTone + gOther - 0.10);
    float flash = exp(-0.8 * (6.5 - gFront) * (6.5 - gFront)) * gRingOn;
    vec3 sky = mix(sea2 * 0.05, sea * 0.17, above) + sea * (0.22 * vein + 0.20 * vein2 * (0.3 + vein) + 0.30 * shaft * (0.4 + 0.6 * high));
    sky *= 1.0 + 0.9 * uBackLayer;

    gHits = 0;
    vec3 col = vec3(0.0);
    // Points of light drift in the water, near and far; at every beat others of them flash.
    vec3 motes = vec3(0.0);
    float beat_ = 0.25 * (SND_BEAT_COUNT + clamp(SND_BEAT_PHASE, 0.0, 1.0));
    for (int i = 0; i < 6; i++) {
        float L = 1.0 * pow(1.45, float(i)), cell = 0.32 * pow(1.36, float(i));
        vec3 q3 = (ro + rd * L + vec3(0.05, -0.09, 0.03) * gT + 7.0 * float(i)) / cell, id = floor(q3);
        vec3 h = fract(sin(vec3(dot(id, vec3(12.9, 78.2, 37.7)), dot(id, vec3(39.3, 11.1, 83.1)), dot(id, vec3(73.1, 52.2, 9.1)))) * 43758.5);
        vec3 to_ = (id + 0.5 + 0.30 * (h - 0.5) - q3);
        float deep = dot(to_, rd), px3 = gPx * L / cell;
        float d2 = max(dot(to_, to_) - deep * deep, 0.0);
        float size = 0.010 + 0.014 * h.x;
        float spark = pow(0.5 + 0.5 * cos(JA_TAU * (beat_ + h.y)), 6.0);
        float s3 = size + px3;
        motes += ink(gTone + (h.z < 0.6 ? gOther + 0.12 : gAccent)) * (exp(-d2 / (s3 * s3)) * size / s3 * 2.0 + 0.10 * exp(-d2 / (30.0 * size * size)))
               * smoothstep(0.35, 0.12, abs(deep)) * step(0.45, h.x + 0.2 * uSpawn) * (0.10 + 1.3 * spark * (0.4 + 0.6 * k0)) * exp(-0.08 * L);
    }
    float stay = 0.12 + 0.45 * neonChaos();
    float beat = (bass - 0.4) * k0;
    // ---- the lanterns: the first, the twelve on its spines, and those that drift far off ----
    float size0 = mix(1.0, 0.82, dive);
    mat3 M0 = turnBy(vec3(0.21, 0.27, 0.13) * gT * 0.5 + 0.10 * bars + stay * sin(vec3(0.31, 0.23, 0.27) * gT));
    int far = (uSteps < 50.0 ? 2 : 4) + int(3.0 * uSpawn + 0.01), nets = uSteps < 50.0 ? 2 : 3;
    gNets = nets;
    float glow = 0.0;
    vec3 lamp0 = gLamp;
    for (int n = -1 - JA_VAST; n < JA_LANTERNS; n++) {
        vec3 c;
        float R, there = 1.0;
        int shells = 3;
        float many = 4.0;
        mat3 M;
        vec3 P, D, cup = vec3(0.0);
        bool wall_ = n < 0, vast = n < -1;
        if (vast) {
            // Lanterns as big as cathedrals, far down in the dark and all about.
            float f = float(-2 - n), b = f * 1.2566 + 0.02 * gT;
            float dip = mod(f, 2.0) < 0.5 ? -0.62 : 0.10;
            c = 17.0 * normalize(vec3(cos(b), dip, sin(b))); R = 4.6 + 1.6 * sin(2.3 * f + 1.0); shells = 3; many = 3.0;
        } else if (wall_) {
            c = vec3(0.0); R = 11.0; shells = 1; many = 5.0;
        } else if (n == 0) {
            c = vec3(0.0); R = size0; shells = 4;
        } else if (n < 13) {
            if (dive <= 0.0) continue;
            int k = n - 1, j = k % 6;
            float s = k < 6 ? 1.0 : -1.0;
            vec3 v = j == 0 ? vec3(0.5257, 0.0, 0.8507) : (j == 1 ? vec3(-0.5257, 0.0, 0.8507) : (j == 2 ? vec3(0.8507, 0.5257, 0.0)
                   : (j == 3 ? vec3(0.8507, -0.5257, 0.0) : (j == 4 ? vec3(0.0, 0.8507, 0.5257) : vec3(0.0, 0.8507, -0.5257)))));
            float lag = smoothstep(0.0, 1.0, clamp(dive * 1.5 - 0.04 * float(k), 0.0, 1.0));
            c = s * (v * M0) * mix(0.6, 1.72 + 0.10 * sin(0.4 * gT + float(k)), lag);
            R = (0.60 + 0.10 * sin(2.4 * float(k))) * lag;
            cup = c / max(length(c), 1.0e-3);
            many = 3.0;
            there = smoothstep(0.0, 0.4, lag);
            if (R < 0.02) continue;
        } else {
            int k = n - 13;
            if (n > 19) {
                // At the drop a stream of others comes the other way and passes close by.
                if (dive <= 0.0) break;
                float f = float(n - 20), b = a - 0.55 * bars * pace + f * 1.2566, y = 0.62 * sin(2.4 * f + 0.7);
                c = vec3(cos(b) * 2.75, y + (y > 0.0 ? 0.30 : -0.30) + 0.12 * sin(0.5 * gT + f), sin(b) * 2.75);
                R = 0.42 + 0.12 * sin(2.9 * f);
                many = 3.0;
                there = smoothstep(0.25 + 0.08 * f, 0.60 + 0.08 * f, dive);
                if (f != 1.0) cup = normalize(vec3(0.5 * sin(3.0 * f + 0.2 * gT), y > 0.0 ? 1.0 : -1.0, 0.5 * cos(2.0 * f + 0.2 * gT)));
            } else {
            if (k >= far) continue;
            float f = float(k);
            float b = f * 1.55 + 0.05 * gT + 0.8;
            c = vec3(cos(b) * (4.4 + 0.7 * sin(2.0 * f)), 1.7 * sin(1.9 * f + 0.09 * gT), sin(b) * (4.4 + 0.7 * sin(2.0 * f)));
            R = 0.85 + 0.30 * sin(3.1 * f);
            many = 3.0;
            }
        }
        vec3 o = ro - c;
        float b = dot(o, rd), off2 = dot(o, o) - b * b, reach = R * (wall_ ? 1.0 : 2.1);
        if (off2 > reach * reach || (b > 0.0 && dot(o, o) > reach * reach)) continue;
        float seed = fract(float(n + 1) * 0.618);
        float far_ = max(-b, 0.0);
        float hue = gTone + 0.10 * (seed - 0.5) * (n > 0 ? 1.0 : 0.0);
        vec3 dye = ink(hue), rimDye = ink(hue + 0.13), fire = ink(gTone + gAccent);
        // The light in the heart.
        if ((!wall_ || vast) && b < 0.0) {
            float h2 = off2 / (R * R);
            if (vast) sky += fire * 0.10 * (0.4 + bass) * exp(-5.0 * h2);
            else col += fire * there * exp(-0.10 * far_) * (0.020 / (0.012 + h2) * exp(-2.0 * h2)) * (0.35 + 0.9 * bass);
        }
        float thr0 = there;
        for (int s = 0; s < 4; s++) {
            if (s >= shells) break;
            // One more shell grows inside with every bar of the build.
            float grown = n == 0 ? clamp(2.6 + climb + 2.0 * dive - float(s), 0.0, 1.0) : 1.0;
            if (grown <= 0.0) break;
            float r = R * pow(0.56, float(s)) * (1.0 + (wall_ ? 0.0 : 0.22) * beat * ((s & 1) == 0 ? -0.6 : 1.0)) * mix(0.6, 1.0, grown);
            if (off2 >= r * r) continue;
            float half_ = sqrt(r * r - off2);
            float sg = (s & 1) == 0 ? 1.0 : -1.0;
            float mine = gT * (0.10 + 0.06 * float(s)) * sg + 1.3 * float(s) + 5.0 * seed;
            M = n == 0 && s == 0 ? M0 : turnBy(vec3(mine, 0.7 * mine + 0.3 * sg * bars * 0.4, 0.4 * mine + stay * sin(0.3 * gT + float(s))));
            if (wall_ && !vast) M = turnBy(vec3(0.3, 0.05 * bars, 0.2));
            D = M * rd;
            vec3 L = M * lamp0;
            for (int e = 0; e < 2; e++) {
                float t = -b + (e == 0 ? -half_ : half_);
                if (t < 0.02) continue;
                P = M * (o + rd * t) / r;
                float fog = (vast ? 0.42 * exp(-0.03 * t) * (0.7 + 0.8 * sndSpectrum(0.1 + 0.15 * float(-2 - n))) : exp(-(wall_ ? 0.10 : 0.13) * t));
                float gone = length(o + rd * t) - gFront * (n > 0 ? 0.6 : 1.0);
                float wave = exp(-7.0 * gone * gone) * gRingOn;
                if (wall_) wave = flash * 1.5;
                float near = smoothstep(0.03, 0.30, t) * thr0 * grown;
                // From the outer shell inward the glass goes over into another hue.
                if (!wall_) { dye = ink(hue - (0.14 - 0.08 * dive) * float(s)); rimDye = ink(hue - (0.14 - 0.08 * dive) * float(s) + 0.12); }
                float rim = 0.0, lat_ = 0.0;
                if (dot(cup, cup) > 0.5 && s < 2) {
                    // These open like buds: five petals round the mouth, the inner shell a little less than the outer.
                    vec3 pw = (o + rd * t) / r;
                    vec3 c1 = normalize(cross(cup, vec3(0.31, 0.84, 0.44))), c2 = cross(cup, c1);
                    float lon = 2.5 * atan(dot(pw, c1), dot(pw, c2)) + 0.6 * float(s) + 0.15 * gT, up_ = dot(pw, cup);
                    float bud = 0.5 + 0.5 * sin(0.45 * gT + 2.0 * float(n)) + 0.8 * (bass - 0.4) * k0;
                    // A bud that turns its mouth to us closes: else it would be rings round one bright spot.
                    float shut = smoothstep(0.62, 0.92, dot(cup, dir));
                    float edge = mix(-0.25, 0.10, float(s)) - 0.30 * bud + 1.6 * shut + 0.90 * sqrt(abs(cos(lon)) + 0.02);
                    float steep = 0.90 * 2.5 * 0.5 * abs(sin(lon)) / sqrt(abs(cos(lon)) + 0.02) / max(sqrt(1.0 - up_ * up_), 0.2);
                    float pr = gPx * t / r;
                    lat_ = (up_ - edge) / sqrt(1.0 - min(up_ * up_, 0.9) + steep * steep);
                    rim = smoothstep(0.022 + pr, max(0.022 - pr, 0.0), abs(lat_)) * min(1.0, 0.022 / pr);
                    near *= smoothstep(0.02 + pr, 0.02 - pr, lat_);
                    if (near <= 0.0) continue;
                }
                vec4 g = shell(P, D, L, max(many - float(s) * (n == 0 ? 1.0 : 1.0), 1.0), gPx * t / r, e == 0, near, dye, rimDye, hue + 0.10 * float(s), wave, seed);
                if (wall_) { sky += g.rgb * mix(sea, vec3(1.0), 0.15) * 0.55 * fog * 2.2; continue; }
                // The far side of a shell stands in the water behind it.
                if (e == 1) g.rgb *= 0.38;
                // Lit from within: the inner shells are the brighter.
                g.rgb += g.a * fire * (0.10 + 0.25 * bass) * exp(-3.0 * r / R) * 0.9;
                g = mix(g, vec4(mix(rimDye, fire, 0.4) * (0.35 + 0.5 * clamp(1.0 - abs(lat_) / 0.022, 0.0, 1.0)), 1.0) * near, rim);
                put(t, vec4(g.rgb * fog, g.a * (0.35 + 0.65 * fog)));
            }
        }
        if (wall_) continue;
        // ---- its spines ----
        mat3 A = n == 0 ? M0 : turnBy(vec3(1.0, 0.7, 0.4) * (gT * 0.10 + 5.0 * seed) + vec3(0.0, 0.12 * bars, stay * sin(0.3 * gT)));
        vec3 ol = A * o, dl = A * rd, ll = A * lamp0;
        float long_ = R * (n == 0 ? mix(1.75, 2.2, dive) : (n < 13 ? 0.98 : 1.75)) * (1.0 + 0.15 * beat);
        for (int j = 0; j < 6; j++) {
            vec3 v = j == 0 ? vec3(0.5257, 0.0, 0.8507) : (j == 1 ? vec3(-0.5257, 0.0, 0.8507) : (j == 2 ? vec3(0.8507, 0.5257, 0.0)
                   : (j == 3 ? vec3(0.8507, -0.5257, 0.0) : (j == 4 ? vec3(0.0, 0.8507, 0.5257) : vec3(0.0, 0.8507, -0.5257)))));
            float cg = dot(dl, v), s2 = max(1.0 - cg * cg, 1.0e-4);
            float od = dot(ol, dl), ov = dot(ol, v);
            float t = (cg * ov - od) / s2, l = ov + t * cg;
            float al = abs(l);
            if (t < 0.03 || al > long_ * 1.05 || al < 0.16 * R) continue;
            vec3 x3 = ol + dl * t - v * l;
            float d = length(x3), px = gPx * t;
            float y = al / long_;
            float w = R * 0.030 * gFat * (1.0 - 0.85 * y * y);
            // Collars on the spine, closer and closer to its tip.
            float beads = 0.5 + 0.5 * cos(9.0 * log(max(1.06 - y, 0.02)) - 0.4 * gT);
            beads = pow(beads, 6.0) * smoothstep(0.35, 0.6, y);
            w *= 1.0 + 1.1 * beads;
            float on = smoothstep(w + px, max(w - px, 0.0), d) * min(1.0, w / px) * smoothstep(1.0, 0.97, y);
            float fog = exp(-0.13 * t);
            vec3 sideV = x3 / max(d, 1.0e-5);
            vec3 toEye = normalize(cross(v, cross(v, dl)));
            if (dot(toEye, dl) > 0.0) toEye = -toEye;
            float x = clamp(d / w, 0.0, 1.0);
            vec3 nn = normalize(sideV * x + toEye * sqrt(max(1.0 - x * x, 0.0)));
            vec4 g = glass(nn, dl, ll, dye, rimDye);
            float gone = al - gFront * (n > 0 ? 0.6 : 1.0);
            g.rgb += (dye + 0.2) * exp(-7.0 * gone * gone) * gRingOn;
            float near = smoothstep(0.03, 0.30, t) * there * fog;
            float tip = exp(-pow((y - 0.99) * long_ / (0.05 * R), 2.0)) * exp(-d * d / (0.0016 * R * R + px * px));
            put(t, vec4(g.rgb * on * near + (fire + 0.1) * tip * near * (0.25 + 1.3 * hat), g.a * on * near));
        }
    }

    vec3 lit = vec3(0.0);
    float thr = 1.0;
    for (int i = 0; i < JA_HITS; i++) {
        if (i >= gHits || thr < 0.01) break;
        lit += thr * gHit[i].rgb;
        thr *= 1.0 - clamp(gHit[i].a, 0.0, 1.0);
    }
    col = lit + col * (0.35 + 0.65 * thr) + thr * sky + motes * (0.25 + 0.75 * thr) * (0.3 + 0.7 * gAwake);
    fragColor = vec4(neonFinish(col, 1.2 + 0.3 * dive), 1.0);
}
