#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp int;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_palette
//#include lib_scene_grade
//#include lib_neon

// Curl Bloom: a flower made of nothing but closed loops, each of them linked once through every other.
//
// Fractal family: Hopf's fibration. Space, with one point added at infinity, falls apart into circles, one for each point of an
// ordinary sphere, and any two of them are linked. So a drawing on that sphere becomes a body here: a spot turns into a tube, a
// stroke into a petal that curls round once and closes on itself. The drawing is six spots with eight strokes from each: loops with
// petals. Along every rim curls open into small blooms, with smaller ones on the tips of their petals, and in the heart stands a
// flower whose whorls come out of the middle without end, a bloom on every petal and in that bloom the next. Behind it the same.
//
// Music: the bass fills the six great loops; the mids open the petals; notes run round the loops as light, each loop its own
// notes; the snare turns the curls; the kick is a shell that swells from the heart outward; the highs draw the petals' edges.
// Each bar of the build pushes a second law further into the first, and loops touch, part and join again in a new order, while the
// flower in the heart grows out between them; at the drop it opens past us and we are in it, its petals and its pollen
// streaming by, while the loops, each by now linked twice, thin out to nothing.
//
// Morph turns the sphere, Formula rounds the petals to tubes, Warp bends the backdrop, Turbulence unsettles the loops, Spawn
// widens the great loops, Fractal opens the curls, Front layer the size, Back layer the light behind.
// The knobs: 0 PULSE how strongly the music fills and lights it; 1 TEXTURE the small blooms and engraving; 2 FLOW how far it turns;
// 3 TONE the hues; 4 BUILD how thick loops and petals are; 5 SPACE from far outside to deep within.
//
// Cost: one march, one call site of the field. Own code.

#define CB_TAU 6.2831853
#define CB_INKS 12
#define CB_STEPS 100

vec3 gInk[CB_INKS + 1];
mat3 gBall;
vec2 gOver;                 // the turn through the fourth direction
float gRim;                  // how far out the flower is still a flower; beyond, its loops are threads
float gClear;                // 0 close to the eye, 1 away from it: loops draw thin to let us by
float gSecond, gTone, gThick, gReach, gRound, gPx, gBig;
vec2 gCurl;
mat3 gFace;                  // the flower in the heart, z toward the eye
float gOut, gFlow, gCone, gOpen;     // how far it reaches, how far its petals have come, the angle they stand at, how open the curls
float gCells, gHung;           // blooms to a loop; 1 when the loops have gone

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}
vec2 mul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

struct Loop { float kind; float who; float along; vec2 at; vec4 z; };

/** A curl opened into a bloom, size 1, facing along x; at the tip of each petal sits the next, and there the next again. */
float curl(vec3 p, float pad, out vec2 who) {
    float d = length(p) - 0.17, s = 1.0;
    who = vec2(0.0);
    for (int g = 0; g < 2; g++) {
        p.yz = abs(p.yz);
        if (p.y < p.z) p.yz = p.zy;
        p.yz = vec2(0.924 * p.y + 0.383 * p.z, 0.924 * p.z - 0.383 * p.y);
        float x = p.x - 0.45 * p.y * p.y;
        if (g == 1 && pad > 0.025) break;                         // the last ones only where they are more than a few pixels
        float e = (length(vec3(x * 1.35, (p.y - 0.56) * 0.42, p.z)) - 0.21) * 0.62 * s - pad;
        if (e < d) { d = e; who = vec2(float(g) + clamp(p.y, 0.0, 0.99), length(vec2((p.y - 0.56) * 0.42, p.z)) / 0.21); }
        p = vec3(x - 0.02, p.y - 0.92, p.z) / 0.40;
        s *= 0.40;
    }
    return d;
}

/** The flower in the heart: whorl after whorl of petals, each a size larger, that come out of the middle without end. */
float heart(vec3 p, out vec3 at) {
    float r = length(p);
    at = vec3(0.0);
    if (r > gOut * 1.5) return r - gOut * 1.25;
    vec3 q = gFace * p;
    r = max(r, 1.0e-4);
    float s = log(r) / 0.66 - gFlow, first = floor(s - 0.06), d = 0.35 * r, a = atan(q.y, q.x), rho = length(q.xy);
    for (float j = 0.0; j < 2.0; j++) {
        float n = first + j, c = exp(0.66 * (n + 0.5 + gFlow)), m = smoothstep(gOut * 1.15, gOut * 0.70, c);
        if (m <= 0.02) continue;
        float b = (fract((a + 2.4 * n) * 7.0 / CB_TAU) - 0.5) * CB_TAU / 7.0;
        vec3 A = vec3(rho * cos(b), rho * sin(b), q.z) / c;
        float sb = sin(gCone), cb = cos(gCone), t = A.x * sb + A.z * cb, h = A.x * cb - A.z * sb;
        float e = max(t - 0.95, 0.0);
        h += 0.55 * A.y * A.y - 0.9 * e * e;
        float rim = length(vec2((t - 0.98) * 0.74, A.y * (1.0 + 0.25 * t))) - 0.37 * m;
        float k = (length(max(vec2(rim, abs(h) - 0.012), 0.0)) + min(max(rim, abs(h) - 0.012), 0.0) - 0.012) * 0.55 * c;
        if (k < d) { d = k; at = vec3(t, A.y, n); }
    }
    return d;
}

/** How far p is from the flower. */
float bloom(vec3 p, out Loop l) {
    vec3 g;
    float e = heart(p, g) * 0.8;
    if (gHung > 0.97) { l.kind = 6.0; l.at = g.xy; l.who = g.z; return e; }
    float r2 = dot(p, p), k = 1.0 / (1.0 + r2);
    vec4 X = vec4(2.0 * p, r2 - 1.0) * k;
    X.xw = vec2(gOver.x * X.x - gOver.y * X.w, gOver.y * X.x + gOver.x * X.w);
    vec2 a = X.xy, b = X.zw;
    // The law: a / b is Hopf's own; the second term links every loop twice when it has taken over.
    vec2 f = vec2(1.0 - gSecond, 0.0) + 1.55 * gSecond * a, P = mul(a, f), dP = f + 1.55 * gSecond * a;
    float pp = dot(P, P), qq = dot(b, b), all = pp + qq + 1.0e-6;
    vec3 h = vec3(2.0 * mul(P, vec2(b.x, -b.y)), pp - qq) / all;
    float steep = 2.0 * sqrt(qq * dot(dP, dP) + pp) / all;
    l.z = X;
    h = gBall * h;
    // Fold the ball into one of the forty-eight corners of the octahedron.
    vec3 s = sign(h);
    h = abs(h);
    float who = 0.0;
    if (h.x < h.y) { h.xy = h.yx; who = 1.0; s.xy = s.yx; }
    if (h.x < h.z) { h.xz = h.zx; who = 2.0; s.xz = s.zx; }
    if (h.y < h.z) h.yz = h.zy;
    l.who = who * 2.0 + (s.x > 0.0 ? 1.0 : 0.0);
    // Everything is drawn on the ball in the angle from the nearest of the six middles.
    vec2 u = h.yz * (1.0 + 0.18 * dot(h.yz, h.yz));
    float thin = (0.10 + 0.90 * smoothstep(gRim, 0.35 * gRim, sqrt(r2))) * gClear, th = gThick * thin;
    // The great loop, fluted.
    float len = length(u), core = len - gBig * thin * (1.0 + 0.10 * (u.x * u.x - u.y * u.y) / max(len * len, 1.0e-4));
    float d = core;
    l.kind = 0.0; l.at = u;
    float best = 9.0;
    vec2 edge = vec2(9.0);
    // Two petals in the corner: along its two mirrors, so eight round every loop, curling.
    for (int i = 0; i < 2; i++) {
        vec2 dir = i == 0 ? vec2(1.0, 0.0) : vec2(0.7071, 0.7071);
        float far = gReach * (0.12 + 0.88 * smoothstep(gRim * 1.2, 0.45 * gRim, sqrt(r2))) * (i == 0 ? 1.0 : 0.78) * (0.15 + 0.85 * gClear);
        vec2 v = vec2(dot(u, dir), abs(dot(u, vec2(-dir.y, dir.x))));
        float x = clamp(v.x, 0.0, far), taper = x / far;
        float bend = v.y - (0.05 + 0.10 * gRound) * sin(3.14159 * taper) * thin;
        float petal = length(vec2(v.x - x, bend)) - th * (0.030 + 0.05 * gRound) * (1.15 - 0.6 * taper);
        if (petal < d) { d = petal; l.kind = 1.0 + 0.4 * float(i); l.at = vec2(taper, v.y); }
        // At its tip a smaller loop, and four about that.
        vec2 w = vec2(v.x - far, v.y);
        float small = length(w) - 0.034 * th;
        if (small < d) { d = small; l.kind = 2.0; l.at = w; }
        float o = dot(w, w);
        if (i == 0) { best = o; edge = vec2(v.x - far, dot(u, vec2(-dir.y, dir.x))); }
    }
    // Along every rim, at even steps round the loop, a curl opens into a bloom.
    float size = 0.33 * thin * gOpen * (1.0 - gHung);
    size *= smoothstep(0.24, 0.12, gPx * steep * k / max(size, 1.0e-4));        // too small to be seen round: gone
    float env = sqrt(best) - 1.35 * size;
    if (env > 0.05) d = min(d, env);
    else if (size > 0.02) {
        vec2 z = mul(a, vec2(0.8, 0.0)) + mul(b, vec2(0.36, 0.48));
        size *= smoothstep(0.42, 0.72, length(z));
        if (size > 0.02) {
            vec2 who1;
            float way = (fract(atan(z.y, z.x) * gCells / CB_TAU + 0.35 * l.who) - 0.5) * CB_TAU / gCells * steep;
            vec3 c = vec3(edge, way);
            c.yz = vec2(gCurl.x * c.y - gCurl.y * c.z, gCurl.y * c.y + gCurl.x * c.z);
            float f = curl(c / size, 0.7 * gPx * steep * k / size, who1) * size * 0.65;
            if (f < d) { d = f; l.kind = 4.0; l.at = who1; }
        }
    }
    d = min(d, 0.22) / steep / k * 0.36;
    if (e < d) { d = e; l.kind = 6.0; l.at = g.xy; l.who = g.z; }
    return d;
}

vec3 flow(vec3 a) {
    a += (0.55 + 0.7 * neonFlow()) * sin(a.yzx * 1.7 + vec3(0.13, 0.17, 0.11) * uSoundTimeSped.y);
    a += 0.42 * sin(a.zxy * 2.9 - vec3(0.12, 0.10, 0.15) * uSoundTimeSped.x + 1.0);
    float v = sin(a.x + 0.8 * a.y) + sin(1.3 * a.z - 0.7 * a.x);
    float x = abs(fract(0.9 * v) - 0.5) * 2.0;
    return ink(gTone + 0.50 + 0.08 * v) * (0.10 + 0.34 * x * x) + ink(gTone + 0.62 + 0.05 * v) * 0.6 * smoothstep(0.84, 0.98, x);
}

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

void main() {
    vec2 uv = growBirths2(view());
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0), k3 = clamp(uKnob[3], 0.0, 1.0);
    float k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * awake;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * awake * pulse;
    float bass = clamp(sndLevel(SND_BASS_ATT) - 0.5, -0.5, 0.8) * awake * pulse;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * awake;
    float highs = clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.3) * awake * pulse;
    float hats = min(neonSparkle(), 1.0) * awake * pulse;
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.35);
    float bars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB, sect = SND_SECTION_GLIDE;
    float drop = smoothstep(0.0, 1.0, SND_IN_DROP);

    // Hibiscus on deep water.
    vec3 dawn[CB_INKS] = vec3[CB_INKS](
        vec3(0.98, 0.12, 0.48), vec3(1.00, 0.34, 0.40), vec3(1.00, 0.52, 0.20), vec3(1.00, 0.68, 0.22),
        vec3(0.96, 0.84, 0.44), vec3(0.34, 0.84, 0.60), vec3(0.02, 0.70, 0.70), vec3(0.00, 0.46, 0.82),
        vec3(0.06, 0.22, 0.86), vec3(0.28, 0.10, 0.84), vec3(0.62, 0.08, 0.82), vec3(0.94, 0.08, 0.56));
    for (int i = 0; i < CB_INKS; i++) gInk[i] = neonPal(dawn[i], float(i) / float(CB_INKS));
    gInk[CB_INKS] = gInk[0];
    gTone = 0.96 + (k3 - 0.5) + 0.025 * bars + 0.07 * sect + 0.05 * SND_CHORD_HUE + 0.36 * drop;

    gSecond = clamp(0.13 * climb + 0.10 * sin(0.37 * bars) * (1.0 - drop), 0.0, 0.62);
    gSecond = mix(max(gSecond, 0.0), 1.0, drop);
    float over = 0.35 * sin(0.33 * bars) + 0.10 * climb * (1.0 - drop) + 1.35 * drop;
    gOver = vec2(cos(over), sin(over));
    float roam = 0.4 + 1.2 * k2;
    mat2 s1 = turn(0.31 * bars + 0.03 * uSoundTimeSped.y), s2 = turn(roam * 0.9 * sin(0.29 * bars + 0.6) + 1.2 * neonForm()), s3 = turn(0.7 * roam * sin(0.23 * bars) + 0.10 * neonChaos() * sin(2.3 * bars));
    gBall = mat3(s1[0].x, s1[0].y, 0.0, s1[1].x, s1[1].y, 0.0, 0.0, 0.0, 1.0) * mat3(1.0, 0.0, 0.0, 0.0, s2[0].x, s2[0].y, 0.0, s2[1].x, s2[1].y)
        * mat3(s3[0].x, 0.0, s3[0].y, 0.0, 1.0, 0.0, s3[1].x, 0.0, s3[1].y);
    gThick = (0.45 + 0.9 * k4 + 0.5 * k4 * k4);
    gBig = (0.058 + 0.05 * uSpawn) * (0.2 + 1.2 * k4 + 0.8 * k4 * k4) * (1.0 + 0.35 * bass);
    gReach = clamp(0.40 + 0.30 * (k4 - 0.5) + 0.10 * sin(0.61 * bars) + 0.16 * (mids - 0.5) * min(pulse, 1.5) + 0.04 * climb, 0.16, 0.66) * (1.0 - 0.85 * smoothstep(0.0, 0.70, drop));
    gHung = smoothstep(0.0, 0.70, drop);
    // In the drop the loops are wires that thin out to nothing: the flower and its pollen are left.
    gThick *= 1.0 - gHung;
    gBig *= 1.0 - gHung;
    gRound = clamp(uFormula + 0.20 + 0.20 * sin(0.47 * bars + 2.0), 0.0, 1.0);
    float cu = 0.5 * bars + 0.5 * snare;
    gCurl = vec2(cos(cu), sin(cu));

    // The eye goes round on one long path, now from above, now from the side; on the drop it is within.
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float apart = (4.9 - 2.6 * k5) * (1.0 - 0.20 * uFrontLayer) * (1.0 + 0.10 * sin(0.7 * bars)) * mix(1.0, 0.62, drop) / mix(0.80, 1.0, smoothstep(0.42, 1.0, narrow));
    float az = 0.36 * bars + 0.4 * sect, el = 0.75 + 0.55 * sin(0.44 * bars);
    vec3 ro = apart * vec3(cos(az) * cos(el), sin(az) * cos(el), sin(el));
    vec3 aim = 0.22 * vec3(sin(0.6 * bars), cos(0.5 * bars), 0.6 * sin(0.4 * bars));
    vec3 fw = normalize(aim - ro), rt = normalize(cross(fw, vec3(0.0, 0.0, 1.0)));
    gRim = mix(2.0, 2.3, drop);
    // The flower in the heart looks at us, a little aside; the build brings it out, at the drop it opens past us and we are in it.
    vec3 fz = normalize(ro + 0.9 * vec3(sin(0.41 * bars), cos(0.37 * bars), sin(0.53 * bars + 1.0)) * (1.0 - 0.75 * drop)), fx = normalize(cross(fz, vec3(0.31, 0.2, 0.93)));
    mat2 spin = turn(0.30 * bars);
    vec3 fy = cross(fz, fx);
    gFace = transpose(mat3(fx * spin[0].x + fy * spin[0].y, fx * spin[1].x + fy * spin[1].y, fz));
    gOut = (0.34 + 0.75 * climb * (1.0 - drop) + 0.12 * bass) * (0.6 + 0.8 * k4) + 7.0 * drop * drop;
    gFlow = 0.62 * bars + 1.6 * drop;
    gCone = 0.95 + 0.12 * sin(0.7 * bars) + 0.12 * mids - 0.25 * drop;
    gOpen = clamp(0.65 + 0.35 * mids + 0.35 * climb + 0.3 * uFractal, 0.0, 1.3) * min(0.25 + 1.5 * k1, 1.25);
    gCells = 9.0;
    float roll = 0.35 * sin(0.27 * bars);
    rt = normalize(rt * cos(roll) + cross(rt, fw) * sin(roll));
    float focal = 1.45;
    vec3 rd = normalize(mat3(rt, cross(rt, fw), fw) * vec3(uv, focal));
    float px = 2.0 / (uResolution.y * focal);

    float most = clamp(uSteps * 0.90, 40.0, float(CB_STEPS)), t = 0.04, d = 1.0, last = 0.0, spent = 0.0;
    float gone = 1.0 - sqrt(clamp(kick, 0.0, 1.0)), front = 0.1 + 3.2 * gone;
    float ringOn = kick * min(pulse, 1.5) * smoothstep(0.0, 0.10, kick) * smoothstep(0.0, 0.18, gone);
    vec3 n = vec3(0.0), hitAt = ro, glow = vec3(0.0);
    Loop l, at;
    bool hit = false;
    int tap = -1;
    float held = 0.0;
    for (float i = 0.0; i < most + 5.0; i++) {
        vec3 e = vec3(0.0), p = ro + rd * t;
        if (tap >= 0) {
            e = 0.5773 * vec3(tap == 0 || tap == 1 ? 1.0 : -1.0, tap == 0 || tap == 2 ? 1.0 : -1.0, tap == 0 || tap == 3 ? 1.0 : -1.0);
            p = hitAt + e * last;
        }
        gClear = smoothstep(mix(0.05, 0.4, drop), mix(0.7, 3.0, drop), length(p - ro));
        gPx = px * length(p - ro);
        d = bloom(p, l);
        if (tap >= 0) {
            n += e * d;
            if (++tap > 3) break;
            continue;
        }
        if (d < 0.0006 + 0.5 * px * t) {
            hit = true;
            at = l;
            hitAt = p;
            tap = 0;
            last = 0.0008 + 0.5 * px * t;
            continue;
        }
        if (i >= most || t > 11.0) break;
        float r = length(p) - front;
        glow += ink(gTone + 0.05 * l.who) * min(d, 0.12) * exp(-18.0 * d) * exp(-0.16 * t);
        glow += ink(gTone + 0.16) * min(d, 0.12) * ringOn * exp(-7.0 * r * r) * 0.9;
        t += d * 0.80;
        spent = i;
    }
    // Behind it the same bloom, vast and dim, seen from its heart: whorls of petals, each with veins and a curl at its tip.
    vec3 air = flow(rd * 2.3 + vec3(0.0, 0.0, 0.12 * bars)), far = air * 0.40;
    vec3 bz = normalize(-ro + 1.1 * rt + 0.7 * cross(rt, fw)), bx = normalize(cross(bz, vec3(0.2, 0.93, 0.31)));
    vec2 q2 = vec2(dot(rd, bx), dot(rd, cross(bz, bx))) / (1.02 + dot(rd, bz)) * 3.0;
    float r2 = max(length(q2), 1.0e-3), a2 = atan(q2.y, q2.x) - 0.11 * bars, n0 = floor(log(r2) / 0.40 - 0.20 * bars - 1.0);
    for (float j = 0.0; j < 3.0; j++) {
        float n1 = n0 + j, c = r2 * exp(-0.40 * (n1 + 0.5 + 0.20 * bars)), b = (fract((a2 + 2.4 * n1) * 9.0 / CB_TAU) - 0.5) * CB_TAU / 9.0;
        vec2 A = c * vec2(cos(b), sin(b));
        float tip = (A.x - 0.55) / 0.95, edge = 0.40 * pow(max(sin(3.14159 * clamp(tip, 0.0, 1.0)), 0.0), 0.7) * (0.6 + 0.5 * tip) - abs(A.y);
        if (edge <= 0.0) continue;
        float vein = pow(0.5 + 0.5 * cos(60.0 * (abs(A.y) - 0.55 * tip)), 5.0), line = smoothstep(0.045, 0.0, edge), mid = exp(-abs(A.y) * 40.0);
        vec2 z = A - vec2(1.18, 0.0);
        float ro2 = length(z), fl = ro2 - 0.13 * (0.72 + 0.28 * cos(8.0 * atan(z.y, z.x))), bud = smoothstep(0.02, 0.0, abs(fl)) + 0.5 * smoothstep(0.015, 0.0, abs(fl * 2.0 + ro2)) ;
        vec3 leaf = ink(gTone + 0.42 + 0.05 * n1 + 0.22 * tip) * (0.05 + 0.26 * tip * tip + 0.22 * vein * (1.0 - tip) + 0.20 * mid) + ink(gTone + 0.62 + 0.05 * n1) * (0.55 * line + 0.45 * bud);
        far = leaf * smoothstep(0.0, 0.10, edge + 0.05) + air * 0.15;
        break;
    }
    far *= (0.95 + 0.6 * uBackLayer) * (1.0 + 0.25 * ringOn);
    vec3 col = far;
    if (hit) {
        n = normalize(n + 1.0e-9);
        vec3 p = hitAt;
        // How far along its loop a point lies: the angle against a loop that never moves.
        vec2 z = mul(at.z.xy, vec2(0.8, 0.0)) + mul(at.z.zw, vec2(0.36, 0.48));
        float along = atan(z.y, z.x), kind = at.kind;
        float note = max(sndChroma(at.who * 2.0), sndChroma(at.who * 2.0 + 1.0));
        note *= note * awake * min(pulse, 1.6);
        float hue = gTone + 0.055 * at.who;
        float facing = abs(dot(n, rd)), rim = 0.04 + 0.96 * pow(1.0 - facing, 4.0);
        vec3 lamp = normalize(vec3(0.45, -0.35, 0.8));
        float lit = max(dot(n, lamp), 0.0), back = max(-dot(n, lamp), 0.0);
        float run = 0.5 + 0.5 * cos(along - 0.9 * bars * 2.0 - 1.05 * at.who), w = px * t;
        run = pow(run, 7.0);
        vec3 mat, own = vec3(0.0);
        float seen = clamp(1.5 - 26.0 * w, 0.0, 1.0) * min(2.0 * k1, 1.6);
        if (kind < 0.5) {
            // The great loops: wound with a fine thread.
            float th = sin(along * 26.0 + 4.0 * atan(at.at.y, at.at.x + 1.0e-4));
            mat = ink(hue + 0.46) * (1.0 - 0.6 * seen * smoothstep(0.5, -0.6, th));
            own = ink(hue + 0.36) * (0.10 + (0.35 + 1.8 * note) * run + 0.25 * seen * smoothstep(0.75, 0.98, th));
        } else if (kind < 1.7) {
            // The petals: veined, dark at the loop and bright toward the rim.
            float u = at.at.x, lean = along * 32.0 + (u - 0.5) * 9.0, vein = sin(lean), rib = sin(u * 30.0);
            // Finer veins branch off the coarse ones toward the rim, and theirs again.
            float small1 = sin(lean * 3.0 + 5.0 * u * vein), small2 = sin(lean * 9.0 + 6.0 * u * small1);
            float net1 = smoothstep(0.86, 0.99, small1) * clamp(1.4 - 34.0 * w, 0.0, 1.0), net2 = smoothstep(0.82, 0.99, small2) * clamp(1.3 - 90.0 * w, 0.0, 1.0);
            mat = ink(hue + 0.22 * u + (kind > 1.2 ? 0.07 : 0.0));
            mat *= (0.30 + 0.80 * u) * (1.0 - 0.50 * seen * smoothstep(0.55, 0.95, vein) - 0.18 * seen * smoothstep(0.6, 0.95, rib));
            own = mat * (0.20 + 0.9 * back) + ink(hue + 0.30) * (0.5 * highs + 0.8 * hats + 0.35) * smoothstep(0.86, 0.99, u);
            own += ink(hue + 0.12) * note * run * (0.3 + u);
            // A mail of small rings lies over them, each through its neighbours; the drop brings it out.
            vec2 cell = vec2(along * 120.0 / CB_TAU, u * 5.0);
            float ringA = abs(length(fract(cell) - 0.5) - 0.40), ringB = abs(length(fract(cell + 0.5) - 0.5) - 0.40);
            float mail = (smoothstep(0.07, 0.02, ringA) + smoothstep(0.07, 0.02, ringB)) * clamp(1.4 - 50.0 * w, 0.0, 1.0) * min(2.0 * k1, 1.6);
            mat *= 1.0 - 0.35 * drop * smoothstep(0.40, 0.10, min(ringA, ringB)) * step(0.10, min(ringA, ringB));
            own += ink(hue + 0.12 + 0.30 * u) * mail * (0.08 + 0.42 * drop) * (0.6 + 0.6 * mids);
            own += ink(hue + 0.16 + 0.22 * u) * (0.45 * net1 + 0.30 * net2) * min(2.0 * k1, 1.6) * (0.35 + 0.65 * u + 0.5 * mids);
        } else if (kind > 5.0) {
            // The flower in the heart: petals veined like the others, each whorl a little on in hue.
            float u = clamp((at.at.x - 0.45) / 1.05, 0.0, 1.0), y = at.at.y, vein = cos(120.0 * (abs(y) - 0.45 * u)), fine = cos(190.0 * (abs(y) + 0.30 * u) + 0.8 * vein);
            // Violet to rose, edged in teal; in the drop teal, edged in rose.
            hue = mix(0.69, 0.54 + 0.05 * sin(1.7 * bars), drop) + (k3 - 0.5) + 0.05 * sin(1.3 * at.who) + 0.05 * SND_CHORD_HUE;
            lit = max(lit, 0.55 * facing + 0.2);
            float room = clamp(1.4 - 24.0 * w / max(length(p), 0.05), 0.0, 1.0) * min(2.0 * k1, 1.6);
            mat = ink(hue + 0.20 * u) * (0.30 + 0.85 * u) * (1.0 - 0.30 * room * smoothstep(0.2, 0.95, vein));
            float edge = 0.37 - length(vec2((at.at.x - 0.98) * 0.74, y * (1.0 + 0.25 * at.at.x)));
            own = mat * (0.22 + 0.8 * back) + ink(hue + mix(0.83, 0.40, drop)) * smoothstep(0.045, 0.005, edge) * (0.45 + 0.6 * hats + 0.4 * highs);
            float lace = abs(fract(edge * 26.0) - 0.5), lap = smoothstep(0.17, 0.03, edge) * room;
            own += ink(hue + 0.42 + 0.5 * edge) * smoothstep(0.36, 0.47, lace) * lap * (0.45 + 0.5 * highs);
            // On its tip the bloom is drawn again, in that one the next, and in that one the next.
            vec2 z = vec2(at.at.x - 1.02, y);
            float ang = 8.0 * atan(z.y, z.x), len = length(z) / 0.20, soft = 6.0 * w / max(length(p), 0.05);
            for (float g = 0.0; g < 4.0; g++) {
                float fl = len - 0.70 - 0.30 * cos(ang + 3.14159 * g), in_ = smoothstep(0.03 + soft, -0.03 - soft, fl);
                mat = mix(mat, ink(hue + 0.36 + 0.17 * g + 0.12 * len) * (0.35 + 0.75 * len), in_);
                own = mix(own, mat * 0.35 + ink(hue + 0.55 + 0.17 * g) * smoothstep(0.10 + soft, 0.0, abs(fl)) * (0.5 + 0.7 * note + 0.5 * hats), in_);
                len *= 2.3; soft *= 2.3;
            }
            own += ink(hue + 0.14 + 0.2 * u) * room * (0.30 * smoothstep(0.7, 1.0, fine) + 0.35 * exp(-abs(y) * 60.0)) * (0.4 + 0.6 * mids);
        } else if (kind > 3.5) {
            // The curls that opened: bright, their petals paler toward the tip and the next bloom on it in the next hue.
            float g = floor(at.at.x), u = fract(at.at.x);
            lit = max(lit, 0.55 * facing + 0.15);
            mat = ink(0.72 + (k3 - 0.5) + 0.05 * at.who / 5.0 + 0.36 * g + 0.26 * u) * (0.16 + 0.95 * u) * (1.0 - 0.35 * smoothstep(0.75, 0.2, at.at.y) * u);
            own = mat * (0.20 + 0.4 * hats + 0.7 * back) + ink(hue + 0.88) * smoothstep(0.30, 0.0, u) * (0.45 + 0.9 * note);
            own += ink(hue + 0.90) * smoothstep(0.78, 0.98, at.at.y) * step(at.at.y, 1.3) * 0.40;
        } else {
            mat = ink(hue + (kind > 2.5 ? 0.56 : 0.40));
            own = mat * (0.18 + 0.5 * hats) + ink(hue + 0.62) * run * (0.35 + 1.2 * note);
        }
        float film = 0.5 + 0.5 * sin(7.0 * facing + 3.0 * along + 4.0 * dot(n, lamp));
        vec3 away = reflect(rd, n);
        col = mat * (0.05 + 0.70 * lit * lit + 0.12 * facing) * (0.55 + 0.6 * film);
        col += own;
        col += flow(away * 2.0 + 0.3 * p) * (0.10 + 0.85 * rim);
        col += mix(mat, vec3(1.0), 0.55) * pow(max(dot(away, lamp), 0.0), 34.0) * 0.8;
        float r = length(p) - front;
        col += ink(gTone + 0.16) * ringOn * exp(-7.0 * r * r) * (0.25 + 0.7 * rim);
        col *= 1.0 - 0.55 * clamp(spent / most, 0.0, 1.0);
        col = mix(far * 0.8 + mat * 0.05, col, exp(-0.016 * t * t));
    }
    col += glow * (0.20 + 0.25 * mids);
    // Pollen: specks of light that come out of the heart and stream past us, few in the build and many in the drop.
    float pollen = (0.14 * climb * (1.0 - drop) + 0.9 * drop) * awake * (0.55 + 0.5 * mids + 0.6 * hats);
    if (pollen > 0.01) {
        vec3 hc = -ro;
        vec2 pq = uv - focal * vec2(dot(hc, rt), dot(hc, cross(rt, fw))) / max(dot(hc, fw), 0.2);
        float pr = max(length(pq), 1.0e-3), pa = atan(pq.y, pq.x) / CB_TAU;
        for (float j = 0.0; j < 3.0; j++) {
            float lanes = 22.0 + 9.0 * j, way = log(pr) * 2.2 - (1.6 + 0.7 * j) * bars * 1.3 - 3.0 * drop, lane = pa * lanes + 0.31 * j + 1.0 * sin(0.8 * log(pr) + j);
            float ln = mod(floor(lane), lanes), h1 = fract(sin(ln * 12.9898 + j * 4.7) * 43758.547);
            way += h1 * 7.0;
            float cn = floor(way), h2 = fract(sin(cn * 7.23 + ln * 3.17 + j) * 24634.63);
            vec2 z = vec2(fract(lane) - 0.5 - 0.5 * (h2 - 0.5), fract(way) - 0.5) * vec2(CB_TAU / lanes, 0.45) * pr;      // about as long as wide on the screen
            float big = (0.0035 + 0.011 * pr * h2) + 0.5 * px * focal;
            z.y *= z.y > 0.0 ? 1.0 : 0.30;                                                       // a tail toward the heart
            float o = dot(z, z) / (big * big);
            col += ink(gTone + 0.30 * h2 + 0.55) * (exp(-o) * 1.6 + 0.10 / (1.0 + o)) * step(0.45, h2) * pollen * smoothstep(0.03, 0.25, pr);
        }
    }
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.18), 0.0);
    col = col * col * 1.7 / (col + 0.34);
    col = col / (1.0 + 0.30 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(neonFinish(col, 1.4), 1.0);
}
