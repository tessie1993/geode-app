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

// Opal Cells: one cell that has always just divided, skin within skin within skin, and never quite closes.
//
// Fractal family: lemniscates of growing polynomials, the level lines of z -> z z + c done over and over. The outermost
// line goes round everything; the next in pinches to a figure of eight and parts in two; each of those parts again, and
// so on to dust. Every time round is one division. A third direction is carried along and made round with the other two,
// so the lines are skins, closed in space, and each is exactly the ball it was once, folded.
//
// The skins sink inward all the time: what is one cell now is two after a while, then four, then eight, and another skin
// has closed round the lot. On each lies a lace that was drawn once, on the round ball, and comes out twice as fine and
// twice as often with every division. The sky is the same family of lines, flat.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       every skin swells; its clock lets them sink and divide
//   kick       a swelling runs from the innermost cells out through all the skins
//   snare      the plan of the division is twisted, and springs back
//   notes      twelve kinds of skin, one to a note, light up
//   mids       the whole sways like something under water
//   hats       the lace lights up
//   build      bar by bar the cells draw further apart
//   drop       they divide in threes instead of twos, and we are in among them
//   section    another plan of division, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Breath        how far bass, kick and snare move the skins
//   TEXTURE  Lace          bare film .. dense lace
//   FLOW     Sway          straight and still .. swaying, folded through itself
//   TONE     Film          clear .. pearly and thick, in other hues
//   BUILD    Apart         cells grown together in one body .. far apart, small as pearls
//   SPACE    Nearness      the whole from outside, tall .. in among the cells, broad
//
// Complexity (Morph) goes from twos toward threes, Warp and Turbulence sway it, Fractal adds a finer lace, Front layer
// thickens the skins, Back layer opens the sky's lines, Life hangs small worlds in it.
//
// Written from the mathematics; no code was taken from any published shader.

#define CE_TAU 6.2831853
#define CE_STEPS 120
#define CE_HITS 7
#define CE_DENSE 1.5  // skins to a division

vec3 gInk[12];
float gT;
vec2 gC;          // what is added at every squaring
float gCube;      // squaring .. cubing
float gFlow;      // how far the skins have sunk inward
float gFlat;      // how tall the cells are
float gRing;
float gRingK;
float gBend;
vec3 gEye;
// what ceMap met
float gX;         // which skin, and how far to the next
float gGrad;      // skins to a unit of length
vec3 gZ;          // where the point has gone, as a direction
float gFine;      // how much finer things lie there than on the round ball they come from
float gGone;      // after how many turns

mat2 ceRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec3 ceInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}
float ceHash(vec2 c) {
    vec3 q = fract(vec3(c.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

/** Which skin p lies on: the logarithm of the logarithm of how far the polynomial throws it, made round with a third way. */
float ceMap(vec3 p) {
    p += gBend * sin(p.yzx * 1.4 + vec3(0.0, 2.0, 4.0) + 0.2 * gT);
    vec2 z = p.xz;
    float y = p.y * gFlat;
    float dr = 1.0, r = length(vec3(z, y));
    float deg = 1.0;
    gGone = 0.0;
    float ly = log2(2.0 + gCube);
    for (int i = 0; i < 9; i++) {
        if (r > 60.0) break;
        // z z + c, or z z z + c, or any way between.
        vec2 q = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y);
        vec2 m = vec2(1.0 - gCube, 0.0) + gCube * z;
        float a = mix(1.0, r, gCube);
        dr *= (2.0 + gCube) * r * a;
        y *= (2.0 + gCube) * 0.75 * r * a;
        z = vec2(q.x * m.x - q.y * m.y, q.x * m.y + q.y * m.x) + gC;
        r = length(vec3(z, y));
        gGone += 1.0;
    }
    gZ = vec3(z, y) / r;
    gFine = dr / r;
    float l = log(max(r, 1.05));
    gX = CE_DENSE * (log2(l) - gGone * ly) + gFlow;
    float k = gX - gFlow - gRing;
    gX -= gRingK * exp(-0.8 * k * k);
    gGrad = CE_DENSE * dr / (r * l * 0.6931);
    return gX;
}

vec3 ceFire(vec2 g, vec3 n, vec3 v, float hue) {
    vec2 c = floor(g), f = g - c;
    float d1 = 9.0, d2 = 9.0;
    vec2 id = c;
    for (int i = 0; i < 9; i++) {
        vec2 o = vec2(float(i % 3), float(i / 3)) - 1.0;
        vec2 h = vec2(ceHash(c + o), ceHash(c + o + 57.0));
        vec2 r = o + 0.15 + 0.7 * h - f;
        float d = dot(r, r);
        if (d < d1) { d2 = d1; d1 = d; id = c + o; } else d2 = min(d2, d);
    }
    float h1 = ceHash(id + 11.0), h2 = ceHash(id + 23.0), h3 = ceHash(id + 41.0);
    vec3 l = normalize(n + 1.1 * (vec3(h1, h2, h3) - 0.5));
    float x = dot(l, v);
    float lit = 0.25 + 1.2 * pow(0.5 + 0.5 * sin(9.0 * x + 6.0 * h1), 3.0);
    return ceInk(hue + 0.5 * x + 0.20 * (h2 - 0.5)) * lit * (0.5 + 0.5 * smoothstep(0.0, 0.2, sqrt(d2) - sqrt(d1)));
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
        vec3 c = 0.54 + 0.46 * cos(CE_TAU * (vec3(0.10, 0.42, 0.72) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.6), t);
    }
    float px = 1.0 / (uResolution.y * uCamFocal);
    gCube = max(drop, 0.9 * smoothstep(0.35, 1.0, neonForm()));
    // Kept outside the Mandelbrot set, so that the cells do come apart.
    float turn = 1.7 * sin(0.27 * gT + 1.3 * SND_SECTION_GLIDE) + 0.25 * pulse * snare + 1.0 * (k2 - 0.5);
    // Of the drop's three cells one always stands on top and two below it, swaying.
    float yaw = 0.23 * gT;
    float over = -3.0 * yaw - 1.5708 + 0.8 * sin(0.4 * gT);
    vec2 to3 = normalize(mix(vec2(cos(turn), sin(turn)), vec2(cos(over), sin(over)), drop) + 1e-4);
    gC = max(mix(0.80 + 0.16 * turn * turn + 0.07 * climb, 1.50, gCube) + 0.9 * (k4 - 0.5) * (k4 > 0.5 ? 1.6 : 1.0), 0.05) * to3;
    gFlow = 0.35 * gT - 0.7 * pulse * (bass - 0.5);
    gFlat = mix(0.65, 1.5, k5);
    gBend = 0.02 + 0.30 * k2 * k2 + 0.05 * mids + 0.12 * neonFlow() + 0.08 * neonChaos();
    gRing = mix(-8.0, 3.0, 1.0 - kick);
    gRingK = 0.45 * pulse * smoothstep(0.02, 0.3, kick);

    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float dist = 3.6 * mix(1.4, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.3 * uCamDolly) * mix(1.35, 0.65, k5) * (1.0 + 0.27 * sin(0.41 * gT + 1.0));
    dist = mix(dist, 1.9, drop);
    float tip = 0.95 + 0.35 * sin(0.33 * gT);
    vec3 fw = -vec3(cos(tip) * sin(yaw), sin(tip), cos(tip) * cos(yaw));
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    mat3 pose = mat3(rt, cross(fw, rt), fw) * uCamBasis;
    // The look slides from the middle to one of the two first cells and back: the root of -c.
    vec2 root = sqrt(length(gC)) * vec2(cos(0.5 * turn + 1.5708), sin(0.5 * turn + 1.5708));
    float to = 0.75 * smoothstep(-0.2, 0.9, sin(0.55 * gT + 2.2)) * (1.0 - drop);
    vec3 ro = -fw * dist + vec3(root.x, 0.0, root.y) * to, rd = normalize(pose * vec3(uv, uCamFocal));
    gEye = ro;

    float t = 0.15, through = 1.0, eps = 0.001, last = 1e3;
    vec3 col = vec3(0.0), P = ro, n = vec3(0.0);
    vec4 kept = vec4(0.0);
    vec3 z = vec3(0.0);
    int tap = -1, hits = 0;
    float milk = pow(max(k3 - 0.35, 0.0) / 0.65, 2.0);
    float lacy = mix(3.0, 11.0, k1);
    float solid = -5.0 * CE_DENSE + gFlow;
    for (int i = 0; i < CE_STEPS + 4 * CE_HITS; i++) {
        vec3 o = tap < 0 ? vec3(0.0) : 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        vec3 p = tap == -1 ? ro + rd * t : P + o * eps;
        float x = ceMap(p);
        if (tap == -2) {
            // Far off, the same skins again, flat: level lines and the rays across them.
            float f = fract(2.0 * x), id = floor(2.0 * x);
            float w = clamp(2.0 * gGrad * 1.2 * px, 0.0, 1.0);
            float hue = 0.45 + 0.085 * id;
            vec3 c = ceInk(hue) * (0.05 + 0.38 * f * f);
            float a = abs(fract(atan(gZ.y, gZ.x) / CE_TAU * 16.0) - 0.5);
            c += ceInk(hue + 0.3) * smoothstep(0.07, 0.0, a) * 0.35 * f;
            float rim = smoothstep(0.88 - w, 0.95, f) * (1.0 - smoothstep(0.97 - w, 1.0, f));
            c = mix(c, ceInk(hue + 0.14) * 0.7, rim * 0.7);
            c = mix(c, ceInk(hue) * 0.15, smoothstep(0.1, 0.5, w));
            col += c * through;
            break;
        }
        if (tap < 0) {
            float k = floor(x + 0.5);
            float gap = abs(x - k);
            if (gap > 0.3) last = 1e3;
            bool pearl = x < solid;
            if (pearl || (gap < gGrad * px * t * 1.5 && k != last)) {
                P = ro + rd * t; tap = 0; n = vec3(0.0); eps = max(px * t, 0.0008);
                kept = vec4(k, gGone, gFine, pearl ? 1.0 : 0.0); z = gZ;
                last = k;
                continue;
            }
            if (t > 9.0 || i > int(uSteps) + 4 * hits - 8) {
                // One look at the sky, and out.
                tap = -2; eps = 0.0;
                P = rd * 1.25 * (1.0 - 0.3 * uBackLayer);
                P.xz = ceRot(0.1 * gT) * P.xz;
                P.xy = ceRot(0.9) * P.xy;
                continue;
            }
            if (k == last) gap = max(0.5 - gap, 0.1);
            t += min(max(0.65 * gap / gGrad, px * t), 0.5);
        } else {
            n += o * x;
            if (++tap < 4) continue;
            tap = -1;
            n = normalize(n);
            float ndv = abs(dot(n, rd));
            float rim = 1.0 - ndv;
            float lv = kept.x - gFlow;      // how deep a skin, as it lies now
            float hue = 0.085 * kept.x;
            float a = atan(z.y, z.x) / CE_TAU;
            float near_ = smoothstep(0.22, 0.80, t / dist);
            // A lace laid on the round ball each skin comes from, so it comes out twice as fine on every cell further in.
            float w = px * t * kept.z * lacy;
            vec3 u = z * lacy;
            float lace = abs(dot(sin(u + 0.2 * gT), cos(u.yzx)));
            float lines = smoothstep(0.10 + w, 0.03, lace) * smoothstep(0.5, 0.12, w);
            lines = max(lines, (0.7 + 0.6 * uFractal) * smoothstep(0.05 + w, 0.015, abs(lace - 0.55)) * smoothstep(0.35, 0.08, w));
            vec3 film = ceInk(hue + 0.55 * rim + 0.12 * sin(CE_TAU * a));
            float wave = gRingK * exp(-1.2 * (lv - gRing) * (lv - gRing));
            float note = sndChroma(mod(kept.x, 12.0)) * live;
            vec3 c = film * (0.06 + 0.08 * k3 + 1.5 * rim * rim * rim * mix(0.3, 1.0, smoothstep(0.8, 5.0, kept.z))) + ceInk(hue + 0.45) * lines * (0.25 + 0.8 * hat) * min(2.0 * k1, 1.3);
            c = mix(c, vec3(dot(c, vec3(0.4))) + film * 0.35, 0.7 * milk);
            c *= 0.7 + 0.8 * note + 1.2 * wave;
            c += pow(max(dot(reflect(rd, n * -sign(dot(n, rd))), vec3(0.4, 0.75, -0.53)), 0.0), 50.0) * 0.45;
            float veil = clamp(0.06 + 0.16 * k3 + 0.25 * milk + 0.15 * uFrontLayer + 0.6 * rim * rim + 0.35 * lines * min(2.0 * k1, 1.0), 0.0, 1.0);
            if (kept.w > 0.5) {
                float sun = 0.5 + 0.5 * dot(n, vec3(0.4, 0.75, -0.53));
                c = ceFire(vec2(a * 16.0, 5.0 * z.z), n, -rd, hue + 0.5) * (0.2 + 1.3 * sun * sun) + film * rim;
                veil = 1.0;
            }
            col += c * through * near_ * exp(-0.10 * t);
            through *= 1.0 - veil * near_;
            if (++hits >= CE_HITS || through < 0.03) t = 10.0;
            t += 2.0 * px * t;
        }
    }
    fragColor = vec4(neonFinish(col, 1.3), 1.0);
}
