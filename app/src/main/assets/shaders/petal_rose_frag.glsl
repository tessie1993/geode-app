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
//#include lib_petal

// Petal Rose: a rose of saddles whose petals pass through one another, with a rose in its heart, and a rose in that.
//
// Family: Enneper's minimal surfaces of rising order, films that bend one way as much as the other at every point.
//
// Each rose is a handful of powers of one complex number z: five of them, for three great petals or four. Its films cross themselves again and again, and where they cross runs a seam of light. The Bonnet turn
// bends the film without stretching it, and a second film, the catenoid, can be added to the first: at the drop the
// flower draws itself into a trumpet with ruffled lips, and the eye goes down over its mouth. Roses are born in the
// heart, one every second bar, each with other petals than the last, and grow out past us. A net is pressed into the petals,
// squares within squares that stay square however the petal bends. The ground is the same map of the plane taken again
// and again, a fractal of flow lines, running over into a vortex at the drop.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       how far out the petals unroll
//   kick       a wave from the heart that lifts the petals and runs on over the ground
//   snare      the Bonnet turn: the petals swing through one another and back
//   notes      twelve of them stand round the rose; the petal whose note sounds is lit through
//   pitch      the height of the lamp in the heart
//   mids       light on the contour lines of the ground
//   hats       the hems of the petals
//   bars       the roses grow, one place every two bars
//   build      the eye comes down and in among the petals
//   drop       the rose becomes a trumpet of three crossing films, the ground a vortex
//   section    other colours, another side
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Unrolling    how far bass, kick and snare move the petals
//   TEXTURE  Lace         plain silk .. petals of cut lace
//   FLOW     Bonnet turn  bends every petal into its neighbour's place
//   TONE     Dye          turns the hues of petals and ground
//   BUILD    Petals       short stiff petals .. long ones that wind through each other
//   SPACE    Nearness     the whole rose .. in between its petals
//
// Morph brings the trumpet, Formula turns the nested roses against each other, Turbulence frays the hems, Warp stirs
// the ground, Fractal adds lace in the lace, Spawn a fifth rose, the layers move flower and ground.
//
// How it is drawn: no marching. For every ray the places where it meets a rose are found by Newton's method in z, from
// the angles where the film comes nearest to it. Written from scratch from Weierstrass' formulas.

#define RO_KEEP 7
#define RO_SEEDS 22
#define RO_ROUNDS 9

vec3 gInk[12];
float gTime;
float gRingAt;
float gRingK;
// one rose: its order, how much of it is Enneper's and how much the trumpet, the Bonnet turn, size, spin, edge
float gN;
vec2 gMix;
vec2 gBon;
vec2 gOdd;
float gSize;
vec2 gSpin;
vec3 gLift;
float gEdge;
float gReach;
float gFrill;
int gRounds;
vec2 gDrift;
// what is kept along the ray, nearest first: distance, ln r, angle, which rose
vec4 gHit[RO_KEEP];
float gCov[RO_KEEP];

/** Two rings of six inks: the petals' (0) and, from the other side of the wheel, the ground's (6). */
vec3 roInk(float t, int ring) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 6.0;
    vec3 a = max(1.0 - abs(x - vec3(0.0, 1.0, 2.0)), 0.0), b = max(1.0 - abs(x - vec3(3.0, 4.0, 5.0)), 0.0);
    a.x += max(x - 5.0, 0.0);
    return ring == 0 ? mat3(gInk[0], gInk[1], gInk[2]) * a + mat3(gInk[3], gInk[4], gInk[5]) * b
        : mat3(gInk[6], gInk[7], gInk[8]) * a + mat3(gInk[9], gInk[10], gInk[11]) * b;
}

mat2 roTurn(float a) {
    float c = cos(a), s = sin(a);
    return mat2(c, -s, s, c);
}

vec2 roMul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

/** The rose at w = ln z, and its two slopes. All of it is powers of z, and a power's slope is the power again. */
void roAt(vec2 w, out vec3 s, out vec3 sr, out vec3 sa) {
    float r = exp(w.x), rn = exp(gN * w.x);
    vec2 z = r * vec2(cos(w.y), sin(w.y));
    vec2 zn = rn * vec2(cos(gN * w.y), sin(gN * w.y));
    vec2 up = roMul(z, zn);
    vec2 far = roMul(up, zn);
    float m = 2.0 * gN + 1.0;
    vec2 a = gMix.x * roMul(gBon, z);
    a.y = -a.y;
    vec2 b = gMix.x * roMul(gBon, far) / m;
    vec2 out_ = zn / gN * gMix.y;
    vec2 in_ = zn / (rn * rn * gN) * gMix.y;
    vec2 c = 2.0 * gMix.x * roMul(gBon, up) / (gN + 1.0);
    // one petal is never quite like the next: a second, weaker film one power further on
    vec2 e = gMix.x * roMul(gOdd, z);
    vec2 a2 = 0.5 * roMul(e, z), b2 = roMul(e, far) / (m + 1.0), c2 = 2.0 * roMul(e, up) / (gN + 2.0);
    a2.y = -a2.y;
    s = vec3(a - b - out_ - in_, c.x + 2.0 * gMix.y * w.x);
    sr = vec3(a - m * b - gN * out_ + gN * in_, (gN + 1.0) * c.x + 2.0 * gMix.y);
    vec2 da = vec2(a.y, -a.x) - m * vec2(-b.y, b.x) - gN * vec2(-out_.y - in_.y, out_.x + in_.x);
    sa = vec3(da, -(gN + 1.0) * c.y);
    s += vec3(a2 - b2, c2.x);
    sr += vec3(2.0 * a2 - (m + 1.0) * b2, (gN + 2.0) * c2.x);
    sa += vec3(2.0 * vec2(a2.y, -a2.x) - (m + 1.0) * vec2(-b2.y, b2.x), -(gN + 2.0) * c2.y);
    // the kick's ring lifts the petals as it runs out
    float x = (w.x - gRingAt) * 4.0;
    float lift = gRingK * exp(-x * x);
    s.z += lift;
    sr.z -= 8.0 * x * lift;
    s *= gSize; sr *= gSize; sa *= gSize;
    mat2 t = mat2(gSpin.x, gSpin.y, -gSpin.y, gSpin.x);
    s.xy = t * s.xy; sr.xy = t * sr.xy; sa.xy = t * sa.xy;
    s += gLift;
}

/** Rose l of the four in sight: the youngest is in the heart, each older one is larger and lies outside it. */
float roRose(int l, float conv, float bonnet, vec2 mixed) {
    float age = fract(conv) + float(l);
    float id = floor(conv) - float(l);
    gN = 2.0 + mod(id, 2.0);
    gMix = mixed;
    float b = bonnet + (0.8 + 2.4 * clamp(uFormula, 0.0, 1.0)) * age;
    gBon = vec2(cos(b), sin(b));
    gOdd = 0.30 * vec2(cos(b + 1.9 * id + 0.21 * gTime), sin(b + 1.9 * id + 0.21 * gTime));
    float r = 1.16, m = 2.0 * gN + 1.0;
    gReach = mixed.x * (r + pow(r, m) / m) + 2.0 * mixed.y / gN;
    gSize = 1.25 * exp(0.85 * (age - 1.72 + 0.35 * clamp(uFrontLayer, -1.0, 1.0))) / gReach;
    gReach *= 1.25;
    float curl = 0.7 * id + 0.15 * gTime;
    gSpin = vec2(cos(curl), sin(curl));
    gLift = vec3(0.0, 0.0, 0.45 - 0.28 * age);
    return smoothstep(0.0, 0.5, age) * smoothstep(3.75 + clamp(uSpawn, 0.0, 1.0), 2.75 + clamp(uSpawn, 0.0, 1.0), age);
}

/** Where a petal ends, in ln r: ruffles on ruffles on ruffles. */
float roEdge(float a) {
    float k = gN + 1.0;
    return gEdge + gFrill * (0.028 * cos(2.0 * k * a) + 0.012 * cos(6.0 * k * a + 1.0) + 0.004 * cos(18.0 * k * a));
}

/** From a guess at w to the point where the ray goes through the rose, by Newton's steps; then it is kept in order. */
void roMeet(vec2 w, vec3 ro, vec3 rd, vec3 p1, vec3 p2, float px, float seen, float who) {
    vec3 s, sr, sa;
    vec2 f = vec2(0.0);
    for (int i = 0; i < RO_ROUNDS; i++) {
        roAt(w, s, sr, sa);
        vec3 o = s - ro;
        f = vec2(dot(o, p1), dot(o, p2));
        if (i >= gRounds) break;
        vec2 jr = vec2(dot(sr, p1), dot(sr, p2));
        vec2 ja = vec2(dot(sa, p1), dot(sa, p2));
        float g11 = dot(jr, jr), g12 = dot(jr, ja), g22 = dot(ja, ja);
        float lam = 0.003 * (g11 + g22) + 1e-6;
        g11 += lam; g22 += lam;
        vec2 b = -vec2(dot(jr, f), dot(ja, f));
        vec2 dw = vec2(g22 * b.x - g12 * b.y, g11 * b.y - g12 * b.x) / (g11 * g22 - g12 * g12);
        w += dw * min(1.0, 0.4 / (length(dw) + 1e-6));
    }
    float t = dot(s - ro, rd);
    float miss = length(f) / (px * t);
    if (t < 0.15 || miss > 2.5 || w.x > roEdge(w.y)) return;
    if (gMix.y * exp(-gN * w.x) / gN > 1.1) return;
    w.y = mod(w.y, PETAL_TAU);
    vec4 h = vec4(t, w, who);
    float cov = seen * smoothstep(2.5, 0.8, miss);
    for (int j = 0; j < RO_KEEP; j++) {
        vec4 g = gHit[j];
        if (g.w == h.w && abs(g.x - h.x) < 0.02 * gSize && abs(g.y - h.y) < 0.06 && abs(sin(0.5 * (g.z - h.z))) < 0.04) return;
    }
    for (int j = 0; j < RO_KEEP; j++) {
        if (h.x < gHit[j].x) {
            vec4 g = gHit[j]; float c = gCov[j];
            gHit[j] = h; gCov[j] = cov;
            h = g; cov = c;
        }
    }
}

/** Ornament in w: a net of squares that stay square on the petal, each with the net again inside it. */
vec3 roInlay(vec2 q, float px) {
    float line = 1e3, s = 1.0, trap = 1e3;
    mat2 t = roTurn(0.785398 + 0.25 * sin(0.21 * gTime));
    for (int i = 0; i < 5 + int(uFractal + 0.5); i++) {
        if (px * s > 0.45) break;
        q = abs(mod(q + 1.0, 2.0) - 1.0);
        float d = abs(length(q) - 0.86) / s;
        d = min(d, abs(length(q - 1.0) - 0.42) / s) + 0.4 * smoothstep(0.12, 0.40, px * s);
        line = min(line, d * (1.0 + 0.7 * float(i)));
        // a square too small to be seen gives way before it breaks into dots
        if (i < 4) trap = min(trap, mix(0.5, abs(q.x - q.y), smoothstep(0.16, 0.05, px * s)));
        q = t * (q - vec2(0.5, 0.42)) * 1.9;
        s *= 1.9;
    }
    return vec3(line, trap, s);
}

/** The ground: Enneper's own map of the plane, taken again and again; what flies out comes back in through a mirror circle. */
vec3 roGround(vec2 z) {
    float d = 1.0, sum = 0.0, deep = 1.0;
    for (int i = 0; i < 4; i++) {
        float r2 = dot(z, z);
        if (r2 > 1.44) { float k = 1.44 / r2; z *= k; d *= k; }
        // z -> conj(z) - z^5 / 5, turned a little further each time
        vec2 z2 = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y);
        vec2 z4 = vec2(z2.x * z2.x - z2.y * z2.y, 2.0 * z2.x * z2.y);
        float r4 = dot(z2, z2);
        z = 1.42 * (vec2(z.x, -z.y) - 0.42 * roMul(z4, z)) + gDrift;
        d *= 1.42 * (1.0 + 2.1 * r4);
        sum += deep * exp(-1.6 * dot(z, z));
        deep *= 0.72;
    }
    return vec3(0.0, sum, d);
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
    float bars = mod(SND_BAR_COUNT, 600.0) + into;
    float drop = SND_IN_DROP;
    float climb = 1.0 - exp(-0.35 * SND_CLIMB);
    float sect = SND_SECTION_GLIDE;
    gTime = clock.x + 0.5 * clock.y;

    float tone = 0.8 * (k3 - 0.5) + 0.17 * sect + 0.05 * climb + 0.004 * clock.y;
    for (int i = 0; i < 12; i++) {
        float x = PETAL_TAU * float(i) / 6.0;
        float hue = tone + (i < 6 ? 0.96 + 0.21 * sin(x) : 0.45 + 0.09 * sin(x) + 0.10 * drop);
        vec3 c = 0.5 + 0.5 * cos(PETAL_TAU * (vec3(0.0, 0.34, 0.63) + hue));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.6), 0.16 * hue);
    }

    // The eye: over the rose, down its flank, and at the drop in the trumpet's mouth.
    float lon = 0.35 * gTime * 0.5 + 0.7 * sect;
    float lat = mix(1.12 + 0.16 * sin(0.31 * gTime + 0.6), 0.88, climb);
    lat = mix(lat, 1.05, drop);
    float back = mix(3.2, 2.7, climb) * exp(1.0 * (0.5 - k5));
    back = mix(back, 2.1 * exp(1.0 * (0.5 - k5)), drop) * (1.0 - 0.2 * uCamDolly);
    vec3 at = vec3(0.0, 0.0, 0.15);
    vec3 ro = at + back * vec3(cos(lat) * cos(lon), cos(lat) * sin(lon), sin(lat));
    vec3 fw = normalize(at - ro);
    float bank = 0.3 * sin(0.23 * gTime);
    vec3 rt = normalize(cross(fw, vec3(sin(bank) * sin(lon), -sin(bank) * cos(lon), cos(bank))));
    vec3 up = cross(rt, fw);
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    float focal = uCamFocal * mix(0.65, 1.0, narrow);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.4 / (uResolution.y * max(focal, 0.2));
    vec3 p1 = normalize(cross(rd, abs(rd.z) < 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)));
    vec3 p2 = cross(rd, p1);

    for (int i = 0; i < RO_KEEP; i++) { gHit[i] = vec4(1e3); gCov[i] = 0.0; }
    float glow = 0.0;
    gRingAt = -1.4 + 2.4 * (1.0 - sqrt(kick));
    gRingK = 0.45 * k0 * smoothstep(0.0, 0.3, kick) * smoothstep(1.0, 0.8, kick);

    gEdge = 0.17 + 0.27 * (k4 - 0.5) + 0.26 * (bass - 0.5) * k0;
    gFrill = 1.0 + 1.6 * neonChaos();
    float bonnet = 0.5 * sin(0.27 * gTime) + 3.0 * (k2 - 0.5) + 0.5 * k0 * snare;
    float trumpet = clamp(drop + neonForm(), 0.0, 1.0);
    vec2 mixed = vec2(1.0 - 0.74 * trumpet, 0.85 * trumpet);
    float conv = bars * 0.5;
    gRounds = int(clamp(uSteps / 15.0, 4.0, 8.0));
    for (int l = 0; l < (uSpawn > 0.0 ? 5 : 4); l++) {
        float seen = roRose(l, conv, bonnet, mixed);
        if (seen < 0.01) continue;
        // a ball round this rose: most rays never come near the small ones
        vec3 oc = gLift - ro;
        float al = dot(oc, rd);
        float ball = gSize * gReach;
        if (dot(oc, oc) - al * al > ball * ball || al < -ball) continue;
        int own = 4 * int(gN) + 4;
        float step_ = PETAL_TAU / float(own);
        for (int ring = 0; ring < 2; ring++) {
            float rho = ring == 0 ? -0.30 : 0.20;
            float d0 = 1e6, d1 = 1e6, first = 1e6;
            for (int k = 0; k < RO_SEEDS; k++) {
                if (k > own + 1) break;
                vec3 s, sr, sa;
                vec2 w = vec2(rho, step_ * float(k));
                float here;
                if (k == own + 1) here = first;
                else {
                    roAt(w, s, sr, sa);
                    vec3 o = s - ro;
                    o -= rd * dot(o, rd);
                    here = dot(o, o);
                }
                if (k == 1) first = here;
                bool low = k > 1 && d1 <= d0 && d1 < here;
                d0 = d1; d1 = here;
                if (!low) continue;
                w.y -= step_;
                roMeet(w, ro, rd, p1, p2, px, seen, float(l));
            }
        }
    }

    float high = mix(0.3, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    vec3 col = vec3(0.0);
    float through = 1.0;
    vec3 sun = normalize(vec3(cos(lon + 1.1), sin(lon + 1.1), 1.0));
    for (int j = 0; j < RO_KEEP; j++) {
        vec4 h = gHit[j];
        if (h.x > 100.0 || through < 0.02) break;
        roRose(int(h.w), conv, bonnet, mixed);
        float id_ = floor(conv) - h.w;
        float order = gN;
        vec3 s, sr, sa;
        roAt(h.yz, s, sr, sa);
        vec3 n = normalize(cross(sr, sa));
        float side = dot(n, rd) > 0.0 ? -1.0 : 1.0;
        n *= side;
        float ndv = clamp(-dot(n, rd), 0.02, 1.0);
        float fine = px * h.x / (length(sr) + 1e-4);
        float many = (order + 1.0) * 4.0 / PETAL_TAU;
        vec3 lace = roInlay(vec2(h.y - 0.05 * gTime, h.z) * many, fine * many / max(ndv, 0.2));
        float wide = 0.02 + 1.2 * fine * many / max(ndv, 0.25);
        float line = smoothstep(wide * 1.8, wide * 0.6, lace.x) * mix(0.35, 1.0, k1);
        vec3 lamp = gLift + vec3(0.0, 0.0, (0.15 + 0.5 * high) * gSize) - s;
        float dl = length(lamp) / gSize;
        lamp /= dl * gSize;
        float near = 1.0 / (1.0 + 3.0 * dl * dl);
        float front = max(dot(n, lamp), 0.0), behind = max(-dot(n, lamp), 0.0);
        float room = roEdge(h.z) - h.y;
        if (gMix.y > 0.0) room = min(room, 0.5 * (1.1 - gMix.y * exp(-gN * h.y) / gN));
        // heart to hem runs through the whole family of inks, gold, coral, crimson, violet; the two faces differ
        float along = clamp((h.y + 1.1) / (1.1 + gEdge), 0.0, 1.0);
        float hue = -0.25 + 0.22 * smoothstep(0.1, 0.85, along) + 0.15 * smoothstep(0.80, 1.0, along) + 0.05 * side + 0.07 * sin(2.1 * h.w + id_) + 0.4 * shadeEscape(lace.y);
        vec3 own = roInk(hue, 0);
        // the net is pressed into the film: its threads stand up and take the light
        float press = 0.35 * min(1.4 * k1, 1.0) * smoothstep(0.5, 0.1, fine * many * 3.0);
        float day = dot(n, sun);
        float key = smoothstep(-0.15, 1.0, day);
        float glass = max(-day, 0.0);
        // deep in the cup little sky is seen, and the petals outside lie in the shade of those within
        float sky_ = mix(0.25, 1.0, smoothstep(0.0, 0.9, along)) * (0.55 + 0.45 * n.z * side * sign(n.z * side));
        float shade = 1.0;
        for (int m = 0; m < j; m++) shade *= 1.0 - 0.6 * gCov[m] * exp(-2.6 * (h.x - gHit[m].x));
        shade = mix(1.0, shade, clamp(1.6 * uShadow, 0.0, 1.0));
        vec3 c = own * own * (0.07 * sky_ + 0.80 * key * key * shade + 0.8 * front * near);
        // light from behind comes through, warmer than the film is by day
        c += roInk(hue - 0.13, 0) * (0.50 * glass * shade + 0.8 * behind * near) * (0.4 + 0.6 * ndv);
        c *= 0.22 + 0.78 * ndv;
        // pleats run from the heart to the hem and spread as the petal does
        float pleat = 0.5 + 0.5 * cos(h.z * (order + 1.0) * 10.0 + 1.5 * sin(4.0 * h.y + h.z * (order + 1.0)));
        c *= mix(1.0, 0.35 + 0.80 * pleat, smoothstep(0.0, 0.5, along) * smoothstep(0.5, 0.15, fine * (order + 1.0) * 10.0 / ndv));
        // the older a rose the further out it stands, and the light is in the middle
        c *= (1.0 - 0.45 * smoothstep(0.75, 1.0, along)) * mix(1.0, 0.18, smoothstep(1.3, 2.6, fract(conv) + h.w));
        c *= 1.0 - press * (1.0 - smoothstep(0.0, 0.35, lace.y));
        c = mix(c, roInk(hue + 0.16, 0) * (0.10 + 0.8 * key * shade + 0.7 * glass + 0.8 * near) * mix(1.0, 0.35, smoothstep(1.3, 2.6, fract(conv) + h.w)), line * 0.55 * (0.3 + 0.7 * ndv));
        // satin: a broad sheen that lies along the curve, and a small hard light on it
        vec3 mid_ = normalize(sun - rd);
        vec3 grain = normalize(sr);
        float th = dot(grain, mid_);
        float satin = pow(max(1.0 - th * th, 0.0), 14.0) * smoothstep(-0.1, 0.6, day);
        c += mix(own, vec3(1.0, 0.85, 0.75), 0.45) * satin * 0.28 * shade;
        c += vec3(1.0, 0.93, 0.85) * pow(max(dot(n, mid_), 0.0), 90.0) * 0.55 * shade;
        float rim = smoothstep(0.022 * min(1.0, 1.1 / gSize) + 2.0 * fine, 0.010 * min(1.0, 1.1 / gSize), room);
        c = mix(c, mix(roInk(0.75, 0), vec3(1.0, 0.86, 0.62), 0.45) * (0.25 + 0.55 * key + 0.3 * glass + 0.9 * hat), rim);
        c += roInk(hue + 0.25, 0) * pow(1.0 - ndv, 4.0) * 0.8;
        // the twelve notes stand round every rose, and the petal whose note sounds is lit through
        float pc = h.z * 12.0 / PETAL_TAU;
        float note = mix(sndChroma(floor(pc)), sndChroma(floor(pc) + 1.0), smoothstep(0.0, 1.0, fract(pc))) * live;
        c += own * note * note * (0.10 + 0.8 * near) * (0.6 + 0.8 * line);
        // where two petals pass through one another there is a lit seam
        float gap = min(j > 0 ? h.x - gHit[j - 1].x : 1.0, j < RO_KEEP - 1 ? gHit[j + 1].x - h.x : 1.0);
        c += roInk(hue + 0.5, 0) * smoothstep(0.03, 0.0, gap) * 0.5;
        // where the film is drawn out thin toward its end it fades, so that no splinter is left standing
        float thin = smoothstep(1.2, 2.5, max(length(sr), length(sa)) / (gSize * gReach)) * smoothstep(0.10, 0.02, room);
        float a = 1.0 - pow(0.05, 1.0 / ndv);
        a = max(a, max(line, rim) * 0.95) * gCov[j] * smoothstep(0.55, 1.15, h.x) * (1.0 - thin);
        col += through * a * c;
        through *= 1.0 - a;
    }
    if (through > 0.02) {
        // the ground: the way each ray leaves is laid flat, so the pattern lies round us on every side
        vec3 d = rd;
        vec2 z = d.xy / (1.05 - d.z) * 1.9;
        z = roTurn(0.05 * gTime) * z;
        z *= mix(1.0, 0.75 / (0.12 + dot(z, z)), 0.85 * drop);
        z *= 1.0 - 0.45 * clamp(uBackLayer, -1.0, 1.0);
        z += (0.10 + 0.25 * neonFlow()) * sin(z.yx * 3.1 + 0.31 * gTime) + 0.05 * sin(z.yx * 7.3 - 0.23 * gTime);
        float ring = gRingK * exp(-6.0 * (length(z) - 0.9 * (gRingAt + 1.4)) * (length(z) - 0.9 * (gRingAt + 1.4)));
        gDrift = 0.30 * vec2(sin(0.11 * gTime + 1.0), cos(0.13 * gTime)) + 0.25 * drop;
        vec3 g = roGround(z * 1.35);
        float v = g.y * 6.0 + 0.12 * gTime;
        float w = max(fwidth(v), 1e-4);
        float calm = smoothstep(0.35, 0.08, w);
        // hills of deep colour, and on them the flow lines, thin and lit
        float hill = 0.5 + 0.5 * cos(PETAL_TAU * 0.5 * v);
        float thread = smoothstep(2.2 * w + 0.03, 0.6 * w, abs(fract(v) - 0.5)) * calm;
        vec3 b = roInk(0.45 + 0.35 * g.y, 6);
        b = b * b * (0.015 + 0.10 * hill * hill * calm + 0.03 * g.y);
        b += roInk(0.75 + 0.3 * g.y, 6) * thread * (0.16 + 0.30 * mids) * (0.35 + 0.65 * hill);
        b += roInk(0.62, 6) * ring * 1.2;
        col += through * b;
    }
    col /= 1.0 + 0.4 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.7 * neonGlow()), 1.0);
}
