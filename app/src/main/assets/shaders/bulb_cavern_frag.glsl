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
//#include lib_bulb

// Bulb Cavern: a flight along the coast of a planet that closes over your head.
//
// Fractal family: the Mandelbulb, turned inside out by sphere inversion.
//
// The land is a Mandelbulb, its lobes and florets standing as islands in a sea that fills its creases. The whole of
// space is then bent by one conformal map (cvBend, a special conformal transformation): it leaves the shore under the
// eye where it is and rolls up everything further out. So the same coast is by turns the round back of a planet, a plain
// without end, a bowl, and a closed cave with land and sea all the way over. What was infinitely far has become a
// point ahead of us, and round it hangs the seed: the bulb again, inverted once more, with a sea of its own.
// On the water the distance to the shore is drawn as lines of light, contour within contour, every bay's own shape.
//
// ---- audio ------------------------------------------------------------------
//
//   bass      the tide: the sea sinks and lays bare the creases, or floods them
//   kick      a ring of light runs out from under the eye over sea, land and the far wall
//   snare     the lines on the water split in two
//   mids      the lobes swirl about their own tips
//   notes     move the light in the veins from one depth of the fractal to another
//   hats      glints on the crests
//   bars      the coast bends to and fro
//   build     bar by bar the coast rises on all sides and closes over us
//   drop      the cave turns inside out: we stand high over the whole planet, the seed grown vast before it
//   section   other lobes, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Tide        still water .. a sea that heaves with the bass
//   TEXTURE  Coastline   smooth islands .. land broken into finest florets
//   FLOW     Swirl       lobes at rest .. lobes wrung into whirls
//   TONE     Water       dark ink sea with lines of light .. a bright painted sea; other hues
//   BUILD    Land        drowned islets .. towering land
//   SPACE    Closing     a round planet .. a plain .. a closed cave
//
// Complexity (Morph) adds a depth of florets, Warp and Turbulence bend the land, Twist wrings it. Spawn, Fractal, Life
// and the layers are the family's (lib_bulb_field). Written from scratch; no code was taken from any published shader.

#define CV_STEPS 96
#define CV_FAR 14.0

float gT;
vec3 gB;         // the bend: its y curves the ground, its whole sets where infinity went
float gRoll;     // the way flown, radians round the planet
float gVeer;
float gK;        // the inversion between land and seed: r on one is gK / r on the other
float gSeaR;     // sea level, bulb radii
vec2 gPhase;
float gN;
int gIters;
float gBendAmp;
float gWring;
float gSwell;
float gSeedTurn;
vec3 gInk[12];

vec3 cvInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat2 cvRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** World to the round planet: the origin keeps its place and scale, the rest is rolled up. s is how much it shrank. */
vec3 cvBend(vec3 p, vec3 b, out float s) {
    float pp = dot(p, p);
    s = max(1.0 + 2.0 * dot(b, p) + dot(b, b) * pp, 1e-5);
    return (p + b * pp) / s;
}

/** The land at world point p; mat 0 on the planet, 1 on the seed. */
BulbHit bulbMap(vec3 p) {
    float s;
    vec3 q = cvBend(p, gB, s);
    q.y += 1.0;
    float r = max(length(q), 1e-4);
    float seed = 0.0;
    float back = 1.0;
    if (r * r > gK) {
        // Past the middle the world is mirrored in a sphere: the seed.
        back = r * r / gK;
        q *= 1.0 / back;
        r = gK / r;
        seed = 1.0;
    }
    q.yz = cvRot(seed > 0.5 ? gSeedTurn : gRoll) * q.yz;
    q.xy = cvRot(seed > 0.5 ? 1.1 : gVeer) * q.xy;
    if (gBendAmp > 0.001) q += gBendAmp * sin(q.yzx * 3.5 + vec3(0.4, 0.3, -0.35) * gT);
    q.yz = cvRot(gWring * q.x) * q.yz;
    vec4 trap = vec4(4.0, 4.0, 4.0, 1.0);
    vec3 z = q;
    float dr = 1.0;
    float m = seed > 0.5 ? 5.0 : 8.0;
    float n = seed > 0.5 ? 5.0 : gN;
    float big = max(m, n);
    float rz = r;
    int most = seed > 0.5 ? max(gIters - 1, 2) : gIters;
    float esc = float(most);
    for (int i = 0; i < 7; i++) {
        rz = max(length(z), 1e-5);
        if (i >= most) break;
        if (rz > 5.0) {
            esc = bulbSmoothEscape(i, rz, 5.0, n);
            break;
        }
        float rn = pow(rz, n - 1.0);
        dr = big * rn * dr + 1.0;
        float th = acos(clamp(z.x / rz, -1.0, 1.0)) * n + gPhase.x;
        float az = atan(z.z, z.y + 1e-9) * m + gPhase.y;
        float sn = sin(th);
        z = rn * rz * vec3(cos(th), sn * cos(az), sn * sin(az)) + q;
        trap.x = min(trap.x, dot(z, z));
        trap.y = min(trap.y, abs(z.x));
        trap.z = min(trap.z, abs(z.y));
    }
    trap.w = esc / float(most);
    float d = 0.5 * log(rz) * rz / dr;
    d /= (1.0 + 6.0 * gBendAmp) * (1.0 + 1.2 * abs(gWring));
    // Back through both maps: a ball round q stays a ball, off its middle by a known amount.
    if (seed > 0.5) d = d * back / (1.0 + max(d, 0.0) / r);
    d = d * s / (1.0 + max(d, 0.0) * length(gB) * sqrt(s));
    return BulbHit(d, trap, seed);
}

//#include lib_bulb_field

/** Where the ray meets the sphere of radius rho about the planet's middle, bent as the world is; -1 if never. */
float cvLevel(vec3 ro, vec3 rd, float rho) {
    float e = 1.0 - rho * rho;
    float A = 1.0 + 2.0 * gB.y + e * dot(gB, gB);
    vec3 L = vec3(0.0, 1.0, 0.0) + e * gB;
    float a = A;
    float b = A * dot(ro, rd) + dot(L, rd);
    float c = A * dot(ro, ro) + 2.0 * dot(L, ro) + e;
    if (abs(a) < 1e-4) {
        float t = -0.5 * c / (abs(b) < 1e-5 ? 1e-5 : b);
        return t > 0.0 ? t : -1.0;
    }
    float h = b * b - a * c;
    if (h < 0.0) return -1.0;
    h = sqrt(h);
    float t0 = (-b - h) / a;
    float t1 = (-b + h) / a;
    float lo = min(t0, t1);
    float hi = max(t0, t1);
    return lo > 1e-3 ? lo : (hi > 1e-3 ? hi : -1.0);
}

/** The one flowing field: warp fed by warp, on a direction or on the planet's round. */
vec3 cvFlow(vec3 w) {
    for (int i = 0; i < 3; i++) {
        w += 0.55 * sin(w.yzx * 1.6 + vec3(0.0, 2.1, 4.2) + vec3(0.23, -0.19, 0.15) * gT * (1.0 + 0.4 * float(i)));
    }
    return w;
}

void main() {
    vec2 uv = view();
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3);
    float drop = SND_IN_DROP;
    float climb = SND_CLIMB;
    float build = climb / sqrt(climb * climb + 5.0);
    float bar = SND_BAR_COUNT + smoothstep(0.0, 1.0, SND_BAR_PHASE);
    float sect = SND_SECTION_GLIDE;

    gT = uSoundTimeSped.x * 0.6 + uSoundTimeSped.y * 0.5;

    // ---- the shape of space ----
    float curl = -0.60 + 0.16 * sin(bar * 0.9 + 0.6) - 0.62 * build;
    curl = mix(curl, -0.22 + 0.05 * sin(bar * 0.8), drop) - 1.0 * (k5 - 0.5);
    float ahead = mix(0.72 + 0.14 * sin(bar * 0.6 + 2.0) - 0.10 * build, 0.45, drop);
    gB = vec3(0.16 * sin(bar * 0.7), curl, -ahead);
    gK = mix(5.6 + 0.6 * sin(0.3 * gT), 6.2, drop) * (1.0 - 0.12 * clamp(uBackLayer, -1.0, 1.0));

    // ---- the land ----
    gRoll = 0.17 * gT;
    gVeer = 0.34 + 0.42 * sin(0.27 * gT - 1.6);
    gSeedTurn = -0.31 * gT;
    gN = 8.0 + 1.4 * sin(0.21 * gT + 2.0 * sect) - 2.6 * drop;
    gPhase = vec2(0.7 * sin(0.23 * gT + sect) + 0.30 * climb, 0.0) + (0.35 * mids + 1.2 * (k2 - 0.5)) * vec2(0.5, 1.0) + vec2(0.0, 0.25 * gT * 0.6);
    gIters = (uSteps < 80.0 ? 2 : 3) + int(3.0 * k1 + clamp(uMorph, 0.0, 1.0) + 0.5) - 1;
    gBendAmp = 0.08 * clamp(uWarp, 0.0, 1.0) + 0.05 * clamp(uTurbulence / 1.5, 0.0, 1.0);
    gWring = 1.2 * max(k2 - 0.5, 0.0) + 0.8 * clamp(uTwist, -1.0, 1.0);
    gSeaR = 1.005 - 0.05 * (bass - 0.5) * 3.6 * k0 - 0.16 * (k4 - 0.5);

    // ---- colour ----
    float tone = 0.9 * (k3 - 0.5) + 0.013 * gT + 0.21 * sect + 0.05 * climb;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        gInk[i] = bulbRamp(t, vec3(0.50, 0.42, 0.52), vec3(0.50, 0.44, 0.48), vec3(1.0), vec3(0.02, 0.34, 0.64));
        gInk[i] = mix(vec3(dot(gInk[i], vec3(0.3, 0.6, 0.1))), gInk[i], 1.35);
        gInk[i] = max(gInk[i], 0.0);
    }

    // ---- the eye ----
    float focal = uCamFocal * mix(0.72, 0.56, drop);
    float high = 0.44 + 0.13 * sin(bar * 1.1) + 0.42 * drop - 0.05 * build;
    vec3 up = vec3(0.0, high, 0.0);
    float sc;
    vec3 ro = cvBend(up, -gB, sc);
    vec3 fwd = normalize(vec3(0.40 * sin(bar * 0.75) * (1.0 - 0.8 * drop), mix(0.40 * build + 0.20 * sin(bar * 1.3 + 0.8), -0.47, drop), 1.0));
    mat3 fr = bulbFrame(fwd, normalize(vec3(0.30 * sin(bar * 0.65) * (1.0 - 0.5 * drop), 1.0, 0.0)));
    vec3 rd = normalize(fr * (uCamBasis * vec3(uv, focal)));
    growSetup(ro, 1.5, false);
    gGrowBasis = fr * uCamBasis;

    // ---- the march: land, then the four taps of its slope, then the depth of the sea, all through one call ----
    float tSea = cvLevel(ro, rd, gSeaR);
    float tTop = cvLevel(ro, rd, gK / gSeaR);
    // Where nothing is met the sky is a vast faint shore of the same land.
    vec3 w = cvFlow(rd * 1.7 + vec3(0.0, 0.0, 0.07 * gT));
    float hs;
    vec3 heaven = cvBend(normalize(w) * 1.13 - vec3(0.0, 1.0, 0.0), -gB, hs);
    float end = CV_FAR;
    float sea = 0.0;
    if (tSea > 0.0 && tSea < end) { end = tSea; sea = 1.0; }
    if (tTop > 0.0 && tTop < end) { end = tTop; sea = 2.0; }
    float px = 1.0 / (uResolution.y * focal);
    float t = 0.01;
    float used = 0.0;
    int mode = 0;
    vec3 n = vec3(0.0);
    vec3 p = ro;
    vec3 o = vec3(0.0);
    BulbHit land = BulbHit(1.0, vec4(1.0), 0.0);
    float depth = 1.0;
    float e = 0.001;
    bool met = false;
    int most = int(min(uSteps, float(CV_STEPS)));
    for (int i = 0; i < CV_STEPS + 6; i++) {
        BulbHit h = bulbField(p + o);
        if (mode == 0) {
            if (h.d < px * t * 1.1 || (i >= most && t < end)) {
                land = h;
                sea = 0.0;
                met = true;
                mode = 1;
                e = max(px * t * 1.2, 4e-4);
            } else {
                t += h.d * 0.92;
                used += 1.0;
                if (t >= end) {
                    t = end;
                    mode = 5;
                }
                p = mode == 5 && sea < 0.5 ? heaven : ro + rd * t;
                continue;
            }
        } else if (mode < 5) {
            n += o * h.d;
            mode++;
            if (mode == 5) break;
        } else {
            depth = h.d;
            land = h;
            break;
        }
        o = e * (2.0 * vec3(float(((mode + 2) >> 1) & 1), float(((mode - 1) >> 1) & 1), float((mode - 1) & 1)) - 1.0);
    }

    // ---- what is there ----
    float s;
    vec3 q = cvBend(p, gB, s);
    float ring = length(q);                       // how far over the ground from under the eye
    q.y += 1.0;
    float run = mix(3.4, 0.0, kick);
    float wave = smoothstep(0.02, 0.25, kick) * exp(-26.0 * (ring - run) * (ring - run)) * 2.0 * k0;
    vec3 hole = -gB / dot(gB, gB);                // where infinity went, the seed's middle
    vec3 L = normalize(hole - p);
    vec3 dir = normalize(q);
    dir.yz = cvRot(gRoll) * dir.yz;
    vec3 col;
    vec3 sky;
    {
        float f = w.x + 0.6 * w.y;
        float c = 0.5 + 0.5 * cos(4.0 * f);
        sky = mix(cvInk(0.62 + 0.06 * f), cvInk(0.84 + 0.08 * w.z), c) * (0.16 + 0.34 * c);
        if (sea < 0.5 && !met) {
            float l = log2(max(depth / hs, 1e-4) * 40.0 + 1.0) * 5.0 - 0.4 * gT;
            float fw = fwidth(l);
            float tri = abs(fract(l) - 0.5) * 2.0;
            sky *= 0.45 + 0.9 * tri;
            float thin = abs(fract(4.0 * l + 0.6 * w.z) - 0.5) * 2.0;
            sky *= 0.75 + 0.5 * mix(0.5, smoothstep(0.3, 0.8, thin), smoothstep(0.35, 0.12, fw));
            sky += cvInk(0.05 + 0.05 * l) * smoothstep(0.72 - fw, 0.95 + fw, tri) * smoothstep(1.2, 0.4, fw) * 0.75;
        }
    }
    float seed = land.mat;
    if (sea > 0.5) {
        // The sea: the distance to the shore as lines of light on dark water.
        float sh = depth / max(s, 1e-3);
        if (sea > 1.5) sh *= gK / dot(q, q) * 1.0;
        w = cvFlow(dir * 2.6);
        float slope = 0.35 * sin(3.0 * w.x + 0.8 * gT) + 0.35 * sin(3.0 * w.y);
        float lev = log2(max(sh, 1e-4) * 40.0 + 1.0);
        float f = lev * mix(1.1, 4.1, k1) - 0.55 * gT + 0.45 * slope;
        float fw = fwidth(f);
        float tri = abs(fract(f) - 0.5) * 2.0;
        float split = mix(tri, abs(fract(2.0 * f) - 0.5) * 2.0, smoothstep(0.1, 0.7, snare));
        float line = smoothstep(0.80 - fw, 0.92 + fw, split) * smoothstep(1.3, 0.4, fw);
        float hue = 0.63 + 0.06 * lev + 0.14 * slope + (sea > 1.5 ? 0.22 : 0.0);
        float shore = exp(-sh * 26.0);
        // Dark water with bright lines on the planet, bright water with dark lines on the seed.
        float paint = sea > 1.5 ? 0.75 : mix(0.16, 0.68, k3 * k3 + 0.12);
        col = cvInk(hue) * paint * (0.45 + 0.75 * tri) * (sea > 1.5 ? 1.0 - 0.8 * line : 1.0);
        if (sea < 1.5) col += cvInk(hue + 0.22) * line * (0.75 + 0.5 * shore) * mix(1.25, 0.8, k3);
        col += mix(cvInk(hue + 0.42), vec3(1.0, 0.95, 0.85), 0.35) * shore * shore * 0.55;
        // The seed's light lies on it as a long path.
        vec3 g0 = normalize(vec3(0.0, 1.0, 0.0) + gB * 0.0 + p * 0.0);
        vec3 gn = normalize(p * (1.0 + 2.0 * gB.y) + g0);
        gn = normalize(gn + 0.05 * vec3(sin(9.0 * w.x), 0.0, cos(8.0 * w.y)));
        float path = pow(max(dot(reflect(rd, gn), L), 0.0), 24.0);
        col += mix(cvInk(0.08), vec3(1.0), 0.4) * path * 0.8;
    } else if (met) {
        n = unitOr(n, -rd);
        float dif = max(dot(n, L), 0.0);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        float ao = clamp(1.1 - used / 62.0, 0.12, 1.0) * smoothstep(0.02, 0.42, sqrt(land.trap.x) );
        float rr = length(q);
        float tall = seed > 0.5 ? gK / rr - gSeaR : rr - gSeaR;
        float hue = 0.05 + 0.85 * sqrt(land.trap.x) * 0.45 + 0.5 * tall + 0.45 * seed + shadeEscape(land.trap.w);
        vec3 base = mix(cvInk(hue), cvInk(hue + 0.33), smoothstep(0.05, 0.5, land.trap.y));
        col = base * (0.30 + 1.5 * dif + 0.35 * max(-n.y, 0.0)) * ao;
        col += cvInk(hue + 0.5) * rim * 0.55 * ao;
        // Veins: where the orbit crossed a plane, the note choosing which depth burns.
        float v = min(land.trap.y, land.trap.z);
        float note = 0.5 + 0.5 * cos(6.0 * sqrt(land.trap.x) - 0.9 * SND_NOTE_TIME - 0.2 * gT);
        col += mix(cvInk(hue + 0.6), vec3(1.0, 0.9, 0.7), 0.3) * smoothstep(0.06, 0.0, v) * (0.15 + 0.85 * note);
        col += vec3(1.0, 0.96, 0.9) * pow(max(dot(reflect(rd, n), L), 0.0), 30.0) * (0.3 + 0.9 * hat) * ao;
        // Wet, just above the water.
        col *= mix(0.45, 1.0, smoothstep(0.0, 0.05, tall));
        col += cvInk(0.80) * exp(-max(tall, 0.0) * 30.0) * 0.35;
    } else {
        col = sky;
        wave = 0.0;
    }
    col += mix(cvInk(0.12), vec3(1.0, 0.95, 0.8), 0.4) * wave * 0.7;
    // Air, and the glow about the seed.
    float air = 1.0 - exp(-0.10 * t * t);
    col = mix(col, sky, air * 0.75);
    float near_ = length(cross(hole - ro, rd));
    col += cvInk(0.10) * 0.022 / (0.05 + near_ * near_) * (0.6 + 0.5 * bass);
    col = col / (1.0 + 0.30 * max(max(col.r, col.g), col.b));
    col *= 1.0 - 0.22 * smoothstep(0.8, 2.0, length(uv));
    fragColor = vec4(grade(col), 1.0);
}
