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
//#include lib_bulb

// Bulb Prism: a jewel cut by Klein's icosahedral map, that throws its own cut back through itself.
//
// Fractal family: rational maps of the sphere with the symmetry of the icosahedron, and their Julia sets. Felix Klein
// found the maps that carry a ball onto itself so that all sixty turns of the icosahedron are kept; Peter Doyle and Curt
// McMullen gave the whole family of degree 31, with one free number, which goes from the map of degree 11 at one end to
// that of degree 19 at the other. Every face of the ball holds, through the map, the pattern of the whole ball, thirty
// one times, and in each of those again. So a jeweller cuts it: twenty stars, then a football of hexagons, and at every
// seam the whole jewel again, smaller. Each facet leans toward the middle of its own cell, at every size, and bends the
// light: through it we see the heart, a second ball cut by the opposite map, the back wall, and the sky, which is the
// same ball seen from its middle. The jewel puts out twelve buds, or twenty; along its twelve axes run beams of light, and
// on their ends hang twelve beads. In the drop it swells over us and we are inside it with the heart.
//
// ---- audio ------------------------------------------------------------------
//
//   notes      each of the twelve beads is a note: it grows and lights, and its beam with it
//   bass       the buds push out, and the heart swells
//   kick       a ring of light runs round the jewel and round the sky, and a pulse out along every beam
//   snare      the facets are cut over, from twelve sided toward twenty or back
//   hats       the leads between the facets flash
//   mids       the heart turns
//   build      each bar the map walks on, the buds change from twelve to twenty, the beads are thrown wider
//   drop       the jewel opens and closes round us
//   section    another map, another key of colour, seen from another side
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Fire       how far bass, kick, snare and hats swell and light it
//   TEXTURE  Facets     a few great faces .. facets within facets, deep cut
//   FLOW     Tumble     hangs nearly still .. tumbles, the heart whirling in it
//   TONE     Colour     turns every hue
//   BUILD    Cut        stars and fine lace .. great hexagons
//   SPACE    Closeness  a small jewel in a wide sky .. eye against the glass
//
// Complexity (Morph) walks the map on, Warp and Turbulence dent the ball, Twist turns the jewel, Fractal adds a level,
// Spawn adds twenty beads over the faces, Front layer swells jewel and beads, Back layer turns the sky to a finer cut.
//
// The forms of degree 12, 20 and 30 are Klein's; the maps are written out from the formulas in Doyle and McMullen,
// "Solving the quintic by iteration" (1989). Written from scratch; no code was taken from any published shader.

#define BP_TAU 6.2831853
#define BP_INKS 12

vec3 g5[6];               // the six axes through the corners of an icosahedron
vec3 g3[10];              // the ten through its faces
vec3 gInk[BP_INKS];
float gBud5;              // how far the twelve and the twenty swell or sink
float gBud3;
float gDent;
float gSize;
float gKite;              // the facets: 0 twelve sided cut .. 1 twenty
float gCut;               // how deep
float gLevels;
float gT;
float gRing;              // the kick: how far round from the pole, and how strong
float gRingK;
float gGlint;
float gVeins;

vec3 bpInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat3 bpTurn(vec3 a) {
    vec3 c = cos(a), s = sin(a);
    return mat3(c.y * c.z, c.y * s.z, -s.y, s.x * s.y * c.z - c.x * s.z, s.x * s.y * s.z + c.x * c.z, s.x * c.y,
                c.x * s.y * c.z + s.x * s.z, c.x * s.y * s.z - s.x * c.z, c.x * c.y);
}

// The ball as pairs of complex numbers (z, w), a point being their ratio.
vec2 bpMul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 bpSq(vec2 a) { return vec2(a.x * a.x - a.y * a.y, 2.0 * a.x * a.y); }
vec4 bpTo(vec3 v) { float s = sqrt(0.5 * (1.0 + abs(v.z))); vec2 w = v.xy / (2.0 * s); return v.z >= 0.0 ? vec4(s, 0.0, w.x, -w.y) : vec4(w, s, 0.0); }
vec3 bpOf(vec4 z) { return vec3(2.0 * bpMul(z.xy, vec2(z.z, -z.w)), dot(z.xy, z.xy) - dot(z.zw, z.zw)) / dot(z, z); }
vec4 bpMap(vec4 z, float lam) {
    vec2 a = bpMul(bpSq(bpSq(z.xy)), z.xy), b = bpMul(bpSq(bpSq(z.zw)), z.zw);
    vec2 a2 = bpSq(a), b2 = bpSq(b), ab = bpMul(a, b);
    vec2 fx = bpMul(z.zw, 11.0 * a2 + 66.0 * ab - b2);
    vec2 fy = bpMul(z.xy, a2 + 66.0 * ab - 11.0 * b2);
    vec2 a4 = bpSq(a2), b4 = bpSq(b2), q = bpSq(ab);
    vec2 H = -(a4 + b4) + 228.0 * bpMul(ab, a2 - b2) - 494.0 * q;
    vec2 T = bpMul(a2 + b2, a4 - q + b4) + 522.0 * bpMul(ab, a4 - b4) - 10005.0 * bpMul(q, a2 + b2);
    vec4 r = vec4(bpMul(H, -fy), bpMul(H, fx)) - lam * vec4(bpMul(T, z.xy), bpMul(T, z.zw));
    return r * inversesqrt(max(dot(r, r), 1e-20));
}

/** The jewel's radius in direction v: a ball that puts out twelve buds, or twenty. */
float bpRadius(vec3 v) {
    float a = 0.0;
    float b = 0.0;
    for (int i = 0; i < 6; i++) { float d = dot(v, g5[i]); d *= d; d *= d; a += d * d * d; }
    for (int i = 0; i < 10; i++) { float d = dot(v, g3[i]); d *= d; d *= d; b += d * d * d; }
    return gSize * (1.0 + gBud5 * (a - 0.35) + gBud3 * (b - 0.55) + gDent * sin(3.0 * v.x + gT) * sin(4.0 * v.y - 0.7 * gT + 2.0 * v.z));
}

/**
 * The cut at v: each level is the jewel's own face pattern, pulled back once more through the map. `lam` chooses the map,
 * `px` is a pixel's width on the ball. Out: the light in the cut, and in `tilt` how the facets lean.
 */
vec3 bpCut(vec3 v, float lam, float px, float most, float tone, out vec3 tilt, out float lead) {
    const float H = 2e-3;
    vec3 e1 = normalize(cross(v, abs(v.y) < 0.8 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
    vec3 e2 = cross(v, e1);
    vec3 u = v;
    vec3 t1 = e1;
    float s = 1.0;
    float hue = tone + shadeEscape(0.5 + 0.5 * v.z);
    tilt = vec3(0.0);
    lead = 0.0;
    vec3 col = vec3(0.0);
    float body = 0.12;
    for (int i = 0; i < 5; i++) {
        float on = clamp(most - float(i), 0.0, 1.0) * smoothstep(0.55, 0.16, px * s);
        if (on <= 0.0) break;
        vec3 t2 = cross(u, t1);
        // The nearest corner and the nearest face, and how near the next ones are.
        float a = 0.0, a2 = 0.0, b = 0.0, b2 = 0.0;
        vec3 c5 = u, c3 = u;
        int k3 = 0, k5 = 0;
        for (int j = 0; j < 6; j++) {
            float d = dot(u, g5[j]);
            float m = abs(d);
            if (m > a) { a2 = a; a = m; c5 = sign(d) * g5[j]; k5 = j; } else a2 = max(a2, m);
        }
        for (int j = 0; j < 10; j++) {
            float d = dot(u, g3[j]);
            float m = abs(d);
            if (m > b) { b2 = b; b = m; c3 = sign(d) * g3[j]; k3 = j; } else b2 = max(b2, m);
        }
        vec3 n = normalize(mix(c5, c3, gKite));
        n -= u * dot(n, u);
        float deep = i == 0 ? 0.55 : 1.0;
        tilt += on * deep * (e1 * dot(n, t1) + e2 * dot(n, t2));
        // The leads run between the faces, and between the corners.
        float wide = 0.009 + 0.9 * px * s;
        float l = min((b - b2) * 1.5, mix((a - a2), 1.0, 0.0));
        float line_ = 0.009 / wide * 1.2 * smoothstep(wide, 0.25 * wide, l);
        lead = max(lead, on * line_);
        hue += on * (0.085 * float(k3 % 5) - 0.17) / (1.0 + 0.6 * float(i));
        float gem = smoothstep(0.80, 1.0, b);
        float eye5 = smoothstep(0.955, 1.0, a);
        body = mix(body, 0.10 + 0.75 * gem * gem, on * 0.62);
        // Rings round every middle, closer and closer: how soon the map brings a point there.
        float well = -1.6 * log2(1.0 - b + 1e-4) - 0.25 * gT;
        float fine = 3.0 * px * s / max(sqrt(2.0 * (1.0 - b)), 0.02);
        float rings = smoothstep(0.30 + fine, 0.10, abs(fract(well) - 0.5)) * smoothstep(0.5, 0.15, fine);
        body *= 1.0 - 0.45 * on * rings * gVeins;
        col += bpInk(hue + 0.10) * on * rings * gem * 0.16 * gVeins;
        col += bpInk(hue + 0.45) * on * eye5 * eye5 * 0.9 / (1.0 + 0.5 * float(i));
        col += bpInk(hue + 0.22) * on * line_ * gVeins * (1.0 + 1.5 * gGlint) / (1.0 + 0.35 * float(i));
        if (i == 4) break;
        vec4 z = bpMap(bpTo(u), lam);
        vec4 zc = bpMap(bpTo(normalize(u + t1 * H)), lam);
        u = bpOf(z);
        t1 = bpOf(zc) - u;
        float g = max(length(t1), 1e-6);
        t1 /= g;
        t1 = normalize(t1 - u * dot(t1, u));
        s *= g / H;
    }
    // The kick goes round the ball from the pole.
    float w = acos(clamp(v.z, -1.0, 1.0)) - gRing;
    float ring = exp(-22.0 * w * w) * gRingK;
    return col * (1.0 + 1.5 * ring) + bpInk(hue) * body * (1.0 + 0.8 * ring) + bpInk(hue + 0.3) * ring * 0.25;
}

/** Soft light from every side, for what the facets throw back. */
vec3 bpLight(vec3 d, vec3 key) {
    float k = max(dot(d, key), 0.0);
    float band = 0.5 + 0.5 * sin(5.0 * d.y + 2.0 * sin(2.0 * d.x + 0.4 * gT));
    return bpInk(0.10 + 0.25 * band) * (0.10 + 0.5 * band * band) + vec3(1.0, 0.96, 0.9) * (2.2 * smoothstep(0.90, 0.95, k) + 0.3 * k * k * k * k);
}

/** Axis i: the twelve corners, then the twenty faces. */
vec3 bpAxis(int i) {
    if (i < 12) return g5[i % 6] * (i < 6 ? 1.0 : -1.0);
    i -= 12;
    return g3[i % 10] * (i < 10 ? 1.0 : -1.0);
}

vec2 bpBall(vec3 o, vec3 d, float r) {
    float b = dot(o, d);
    float h = b * b - dot(o, o) + r * r;
    if (h < 0.0) return vec2(-1.0);
    h = sqrt(h);
    return vec2(-b - h, -b + h);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float here = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * here;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * here;
    float hat = clamp(max(SND_HAT_ENV, 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * here;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float sec = SND_SECTION_GLIDE;
    gT = 0.6 * uSoundTimeSped.x + 0.4 * uSoundTimeSped.y;

    float hue = BP_TAU * (0.8 * (k3 - 0.5) + 0.27 * sec + 0.022 * gT + 0.07 * climb + 0.12 * drop + 0.62);
    vec3 axis = vec3(0.57735);
    for (int i = 0; i < BP_INKS; i++) {
        float x = float(i) / float(BP_INKS);
        vec3 c = 0.5 + 0.5 * cos(BP_TAU * (vec3(0.0, 0.24, 0.46) + x));
        c = c * cos(hue) + cross(axis, c) * sin(hue) + axis * dot(axis, c) * (1.0 - cos(hue));
        c = max(mix(vec3(dot(c, vec3(0.33))), c, 1.4), 0.0);
        gInk[i] = mix(c, pal(x + 0.1 * sec), mix(0.12, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
    g5[0] = vec3(0.0, 0.0, 1.0);
    for (int k = 0; k < 5; k++) { float t = BP_TAU * float(k) / 5.0; g5[k + 1] = vec3(0.8944272 * cos(t), 0.8944272 * sin(t), 0.4472136); }
    for (int k = 0; k < 5; k++) {
        g3[k] = normalize(g5[0] + g5[k + 1] + g5[(k + 1) % 5 + 1]);
        g3[k + 5] = normalize(g5[k + 1] + g5[(k + 1) % 5 + 1] - g5[(k + 3) % 5 + 1]);
    }

    // Which map: 0 is Klein's of degree 11, 1 the one of degree 19, between them all are of degree 31.
    float walk = 0.5 - 0.5 * cos(0.26 * gT + 1.9 * sec + 0.9 * climb + 4.0 * uMorph);
    float lam = mix(-0.12, 1.05, clamp(walk + 1.2 * (k4 - 0.5), 0.0, 1.0));
    float lamIn = mix(-0.12, 1.05, 1.0 - walk);
    gKite = clamp(0.5 + 0.5 * sin(0.33 * gT + 1.0 + 1.2 * climb) + 0.5 * snare * k0 * 2.0 * (walk - 0.5), 0.0, 1.0);
    gCut = 0.34 * mix(0.3, 1.5, k1);
    gLevels = mix(1.6, 4.6, k1) + 0.6 * clamp(uFractal, 0.0, 1.0);
    gVeins = 0.35 + 0.9 * k1;
    float bud = sin(0.29 * gT + 1.1 * climb + sec);
    gBud5 = 0.31 * max(bud, 0.0) * (0.6 + 0.9 * bass * 2.0 * k0) - 0.10;
    gBud3 = 0.30 * max(-bud, 0.0) * (0.6 + 0.9 * bass * 2.0 * k0) - 0.08;
    gSize = mix(1.0, 3.4, smoothstep(0.0, 1.0, drop)) * (1.0 + 0.25 * uFrontLayer);
    gDent = 0.25 * clamp(uWarp, 0.0, 1.0) + 0.15 * clamp(uTurbulence, 0.0, 1.5);
    gRing = 4.0 * (1.0 - kick);
    gRingK = 2.0 * k0 * smoothstep(0.0, 0.25, kick);
    gGlint = hat * 2.0 * k0;

    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float dist = mix(4.4, 1.75, k5) * mix(1.35, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.27 * sin(0.8 * gT - 1.9)) * (1.0 - 0.2 * uCamDolly);
    dist = mix(dist, 1.75, drop);
    float way = 0.21 * gT + 1.1 * sec;
    vec3 ro = dist * normalize(vec3(sin(way), 0.45 * sin(0.31 * gT), cos(way)));
    vec3 ta = 0.75 * vec3(cos(way), 0.4 * sin(0.4 * gT), -sin(way)) * (sin(0.37 * gT) * (1.0 - drop) + drop);
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.2 * sin(0.23 * gT), 1.0, 0.0), fw));
    vec3 upv = cross(fw, rt);
    float focal = uCamFocal * mix(1.0, 0.62, drop);
    vec3 rd = normalize(mat3(rt, upv, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);
    // Everything is worked out in the jewel's own frame.
    float turn = gT * (0.25 + 1.5 * k2);
    mat3 pose = bpTurn(vec3(0.7 + 0.13 * turn, 0.21 * turn, 0.09 * turn + 0.5 * uTwist));
    mat3 spin = bpTurn(vec3(0.4 * turn, -0.3 * turn, 0.35 * turn + 0.6 * mids));
    mat3 far_ = bpTurn(vec3(0.05 * gT, 0.3 + 0.07 * gT, 0.04 * gT));
    vec3 key = normalize(rt * 0.6 + upv * 0.7 - fw * 0.45) * pose;
    vec3 o = ro * pose;
    vec3 d = rd * pose;

    vec3 col = vec3(0.0);
    vec3 thr = vec3(1.0);
    // Along the twelve axes: beams, and on the end of each a small ball, one for each note.
    float reach = gSize * mix(2.05, 1.45, 0.5 + 0.5 * sin(0.35 * gT)) + 0.15 * climb;
    float tb = 1e4;
    int who = 0;
    float ballR = 0.16 * (1.0 + 0.6 * uFrontLayer);
    vec3 beams = vec3(0.0);
    for (int i = 0; i < 32; i++) {
        if (i > 11 && uSpawn <= 0.0) break;
        vec3 a = bpAxis(i);
        float note = sndChroma(mod(float(i) * 7.0, 12.0));
        note *= note;
        float r = ballR * (0.65 + 0.9 * note * here) * (i < 12 ? 1.0 : 0.8 * uSpawn);
        // One that comes too near the eye draws in.
        r *= smoothstep(0.25, 1.3, length(o - a * reach));
        vec2 h = bpBall(o - a * reach, d, r);
        if (h.x > 0.0 && h.x < tb) { tb = h.x; who = i; }
        if (i > 11) continue;
        float nd = dot(d, a);
        float den = max(1.0 - nd * nd, 1e-4);
        float od = dot(o, d), oa = dot(o, a);
        float ta_ = clamp((oa - od * nd) / den, 0.9 * gSize, reach);
        float tr = max(ta_ * nd - od, 0.0);
        float q = length(o + d * tr - a * ta_);
        float pulse = exp(-14.0 * sqr(ta_ / gSize - 0.8 - 0.55 * gRing)) * gRingK;
        beams += bpInk(0.30 + 0.02 * float(i)) * (0.10 + 0.6 * note + 1.4 * pulse) * 0.012 / (0.012 + q * q * 14.0) * smoothstep(0.35, 0.0, q);
    }

    // The way of the light: into the jewel, through its heart, out at the back, and off to the sky.
    float inside = dot(o, o) < sqr(bpRadius(normalize(o))) ? 1.0 : 0.0;
    float t = 1e4;
    if (inside < 0.5) {
        vec2 h = bpBall(o, d, gSize * 1.45);
        if (h.y > 0.0) {
            float s = max(h.x, 0.0);
            int most = int(clamp(0.6 * uSteps, 24.0, 80.0));
            for (int i = 0; i < most; i++) {
                vec3 p = o + d * s;
                float l = length(p);
                float e = (l - bpRadius(p / l)) * 0.6;
                if (e < px * s) { t = s; break; }
                s += e;
                if (s > h.y) break;
            }
        }
    }
    if (tb < t) {
        // A small ball: a clear bead that turns the sky upside down.
        vec3 a = bpAxis(who);
        float note = sndChroma(mod(float(who) * 7.0, 12.0));
        vec3 n = normalize(o + d * tb - a * reach);
        float c = clamp(-dot(n, d), 0.0, 1.0);
        col += bpInk(0.30 + 0.02 * float(who)) * (0.08 + 1.2 * note * note * c) + bpLight(reflect(d, n), key) * (0.15 + 0.85 * pow(1.0 - c, 4.0));
        thr *= 0.55;
        d = normalize(d - 1.1 * n * c);
        t = 1e4;
        inside = 0.0;
        beams *= 0.3;
    }
    float run = 0.0;
    int stage = inside > 0.5 ? 1 : (t < 1e3 ? 0 : 3);
    float heart = gSize * mix(0.46, 0.30, drop) * (1.0 + 0.3 * (bass - 0.4) * 2.0 * k0);
    for (int i = 0; i < 4; i++) {
        vec3 v;
        float lay, tone, most, foot;
        vec3 n;
        float R = 1.0;
        if (stage == 0) {
            vec3 p = o + d * t;
            run = t;
            v = normalize(p);
            vec3 g = vec3(0.0);
            for (int j = 0; j < 4; j++) {
                vec3 k = 0.5773 * (2.0 * vec3(float(((j + 3) >> 1) & 1), float((j >> 1) & 1), float(j & 1)) - 1.0);
                vec3 q = p + k * 0.01;
                float l = length(q);
                g += k * (l - bpRadius(q / l));
            }
            n = normalize(g);
            o = p;
            R = length(p);
            lay = lam; tone = 0.05; most = gLevels;
        } else if (stage == 1) {
            vec2 h = bpBall(o, d, heart);
            if (h.x > 0.0) { t = h.x; stage = 2; }
            else t = max(bpBall(o, d, gSize * 0.97).y, 0.0);
            o += d * t;
            run += t;
            v = normalize(o);
            R = length(o);
            n = stage == 2 ? v : -v;
            if (stage == 2) v = spin * v;
            lay = stage == 2 ? lamIn : lam; tone = stage == 2 ? 0.50 : 0.12; most = gLevels - (stage == 2 ? 0.4 : 1.0 - drop);
        } else {
            v = far_ * d; n = -v; lay = lamIn; tone = 0.58; most = 1.8 + 1.6 * k1 + uBackLayer;
        }
        float c = max(-dot(n, d), 0.0);
        foot = stage == 3 ? px * (i > 0 ? 3.0 : 1.0) : px * run / (R * max(c, 0.25)) * (i > 0 ? 1.6 : 1.0);
        vec3 tilt;
        float lead;
        vec3 cut = bpCut(v, lay, foot, most, tone, tilt, lead);
        if (stage == 2) tilt = tilt * spin;
        if (stage == 3) { col += thr * cut * mix(0.42, 0.65, drop); break; }
        vec3 m = normalize(n + gCut * tilt * (stage == 1 ? -1.0 : 1.0));
        c = clamp(-dot(m, d), 0.0, 1.0);
        float fr = 0.05 + 0.95 * pow(1.0 - c, 5.0);
        col += thr * bpLight(reflect(d, m), key) * fr * (stage == 1 ? 0.3 : 1.0);
        if (stage == 0) {
            col += thr * cut * (0.40 + 1.1 * max(dot(m, key), 0.0));
            thr *= (1.0 - fr) * mix(vec3(0.75), bpInk(0.10) * 0.9 + 0.1, 0.55) * (1.0 - 0.85 * lead);
            d = refract(d, m, 1.0 / 1.5);
            o -= n * 0.01;
            stage = 1;
        } else if (stage == 2) {
            col += thr * cut * (0.40 + 0.55 * c);
            thr *= 0.0;
            break;
        } else {
            col += thr * cut * mix(0.45, 0.8, drop);
            thr *= 0.55 * (1.0 - 0.8 * lead);
            d = normalize(d + 0.5 * gCut * tilt);
            stage = 3;
        }
    }
    col += beams;
    col *= 1.0 - 0.16 * smoothstep(0.7, 2.0, length(uv));
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.2), 0.0);
    col = 1.0 - exp(-col * (1.2 + 0.35 * col));
    fragColor = vec4(grade(col), 1.0);
}
