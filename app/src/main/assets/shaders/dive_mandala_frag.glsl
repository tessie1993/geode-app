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
//#include lib_dive

// Dive Mandala: bar by bar through the heart of one great flower after another.
//
// Family: Calabi-Yau sections, the surface z1^n + z2^n = 1 of two complex numbers, and the Julia sets of its own map.
//
// THE FLOWERS. The plane across our way is z1. Of z2, the n-th root of 1 - z1^n, we see the shadow it casts on the way
// itself, turned by a hidden phase (mdMap). There are n such roots, so a flower is n sheets woven into one another, joined
// at n points, and exactly n-fold whatever the phase does. As the phase turns the sheets pass through each other and the
// flower turns inside out. Each flower has a count of its own: 5, 7, 4, 6, 3, 8. Petals end in a soft fade, never a cut.
// THE NET on the petals is the logarithm of z1^n / (1 - z1^n): square everywhere, closing in on the heart and on every
// joint. Near by, a Julia set of the flower's own power grows between its lines (mdLace).
// THE WALL is a net of the same kind laid round a cylinder.
// THE FLIGHT meets a heart on every bar line, and between two bars sees the next flower whole.
//
// ---- audio ------------------------------------------------------------------
//
//   bar          one flower a bar, quick through the heart, slow while the next one opens before us
//   mids         turn the hidden phase: the flowers turn inside out
//   bass         the petals swell
//   kick         a ring runs out over every petal and away along the wall
//   snare        the sheets of each flower slip through one another
//   notes        each flower has its note and glows when it sounds
//   hats         sparkle in the lace and along the edges
//   build        petals between the petals, then fringes on both, the flowers crowd together and wind into spirals
//   drop         every flower takes the same count and falls into line: one mandala, layer behind layer, without end
//   section      other colours, another lace
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Bloom          how far bass, kick and snare open the flowers
//   TEXTURE  Lace           clear petals .. nets and filigree on them
//   FLOW     Winding        petals wound one way .. straight .. wound the other way, deeper
//   TONE     Glass          thin, glowing film .. solid enamel, and through the hues
//   BUILD    Petals         one ring of slim petals .. three rings full of them
//   SPACE    Depth          flat wide flowers close by .. deep bells in a wide well
//
// Speed runs the clocks. Morph fills in petals, Warp winds them, Turbulence ruffles their edges, Intensity the light.
// Spawn adds the fringe, Fractal feeds the lace back once more, Front layer the flowers' size, Back layer the wall.
//
// Written from scratch; no code was taken from any published shader.

#define MD_TAU 6.2831853
#define MD_STEPS 92
#define MD_INKS 12

vec3 gInk[MD_INKS];
float gLong;       // from flower to flower
float gRun;
float gHidden;     // the phase of z2
float gApart;      // how far the flowers differ in phase and in place
float gSize;
float gTall;       // how deep a flower is
float gWind;
float gHeart;      // the way through
float gRim;
float gSlim;       // how slim a petal is
vec2 gMore;        // how far the petals between the petals, and the fringe, have grown
float gRuffle, gRuffleAt;
float gLine;       // 1 all flowers have one count
float gWallR;
float gWaveAt, gWaveOn;
float gLaceAt;
float gLaces;
float gHere;

// What the field last found.
vec2 gA;           // z1
vec2 gF, gG;       // z1^n, and 1 less it
float gN;
float gCell;
float gRoot;       // the angle of z2
float gLip;        // how far the petals reach here
float gMouth;      // and where they begin

mat2 mdTurn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 ink(float t) {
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

/** z to the n, by its size and angle. */
vec2 cpow(vec2 z, float n) {
    float r2 = dot(z, z) + 1e-12;
    float a = n * atan(z.y, z.x);
    return exp(0.5 * n * log(r2)) * vec2(cos(a), sin(a));
}

/** The petal counts, flower by flower. */
float mdCount(float c) {
    if (gLine > 0.5) return 6.0;
    c = mod(c, 6.0);
    return c < 0.5 ? 5.0 : (c < 1.5 ? 7.0 : (c < 2.5 ? 4.0 : (c < 3.5 ? 6.0 : (c < 4.5 ? 3.0 : 8.0))));
}

float mdMap(vec3 p) {
    float z = p.z / gLong + gRun;
    float cell = floor(z + 0.5);
    float zl = (z - cell) * gLong;
    float n = mdCount(cell);
    float r = length(p.xy);
    vec2 w = mdTurn(gWind * r + gApart * 0.5 * cell) * p.xy;
    vec2 a = w / gSize;
    vec2 F = cpow(a, n);
    vec2 G = vec2(1.0, 0.0) - F;
    gA = a; gF = F; gG = G; gN = n; gCell = cell;
    float la = 0.5 * log(dot(a, a) + 1e-9);
    float lg = 0.5 * log(dot(G, G) + 1e-9);
    float R = exp(lg / n);
    float ph = atan(G.y, G.x) / n + gHidden + gApart * 1.1 * cell;
    // The two roots whose shadow is nearest to where we are.
    float tall = gSize * gTall;
    float h = zl / tall;
    float th = acos(clamp(h / R, -1.0, 1.0));
    float st = MD_TAU / n;
    float t1 = ph + st * floor((th - ph) / st + 0.5);
    float t2 = ph + st * floor((-th - ph) / st + 0.5);
    float d1 = abs(h - R * cos(t1)), d2 = abs(h - R * cos(t2));
    gRoot = d1 < d2 ? t1 : t2;
    // How steep a sheet is, known exactly; it makes the height a distance.
    float steep = min(gTall * exp((n - 1.0) * (la - lg / n)), 6.0);
    float d = min(d1, d2) * tall / sqrt(1.0 + steep * steep + gWind * gWind * r * r);
    float wave = gWaveOn * exp(-3.0 * (r - gWaveAt) * (r - gWaveAt));
    d -= 0.003 + 0.010 * wave;
    // How far the petals reach: long ones at the joints, others between them, and a fringe.
    float half_ = 0.5 * n * atan(w.y, w.x);
    float s = abs(sin(half_)), c = abs(cos(half_));
    float lim = 0.40 + 0.60 * pow(1.0 - s, gSlim);
    lim = max(lim, 0.40 + 0.46 * gMore.x * pow(1.0 - c, gSlim));
    lim = max(lim, 0.40 + 0.34 * gMore.y * (1.0 - abs(sin(2.0 * half_ + 0.7854 * 2.0))));
    gLip = gRim * lim * (1.0 + gRuffle * sin(6.0 * half_ + gRuffleAt));
    d = max(d, (r - gLip) * 0.45);
    // The way through the heart.
    gMouth = gHeart * (1.0 + 0.30 * cos(2.0 * half_));
    return max(d, (0.88 * gMouth - r) * 0.8);
}

/** z to the n plus a number, again and again. Out: how near a ring of the orbit, how near one of its rays. */
vec2 mdLace(vec2 z, float n, float px) {
    float lr = 0.5 * log(dot(z, z) + 1e-6) + 0.18;
    float ring = abs(fract(lr) - 0.5) - 0.25;
    float zoom = exp(ring * 1.2 - 0.12 - lr);
    z *= zoom;
    px *= zoom;
    vec2 o = vec2(1e3);
    float dz = 1.0;
    // Just outside the numbers that hold together: there the set is all lace.
    vec2 k = (n - 1.0) * exp(-n / (n - 1.0) * log(n)) * 1.04 * vec2(cos(gLaceAt), sin(gLaceAt));
    for (int i = 0; i < 7; i++) {
        if (float(i) > gLaces || dz * px > 0.25) break;
        float r2 = dot(z, z);
        float part = clamp(gLaces - float(i), 0.0, 1.0) * smoothstep(0.25, 0.08, dz * px) * (i < 2 ? 0.0 : 1.0);
        o = min(o, vec2(abs(sqrt(r2) - 0.80), abs(z.y)) / dz + 1.0 - part);
        if (r2 > 4.0) break;
        dz *= n * exp(0.5 * (n - 1.0) * log(r2 + 1e-6)) + 0.05;
        z = cpow(z, n) + k;
    }
    return o / px;
}

/** cos^5 + sin^5 - 1 of a complex angle: a net that is square everywhere and closes in on every zero.
 *  Out: the net, how far inside a mesh, the logarithm of its size, its angle in turns. */
vec4 mdNet(vec2 q, float fine, vec2 many) {
    float e = exp(q.y), ie = 1.0 / e;
    vec2 cs = 0.5 * vec2(cos(q.x) * (ie + e), sin(q.x) * (ie - e));
    vec2 sn = 0.5 * vec2(sin(q.x) * (e + ie), cos(q.x) * (e - ie));
    vec2 f = cpow(cs, 5.0) + cpow(sn, 5.0) - vec2(cos(gHidden), sin(gHidden));
    float lr = 0.5 * log(dot(f, f) + 1e-6);
    float an = atan(f.y, f.x) / MD_TAU;
    float x = many.x * lr - 0.25 * gRuffleAt;
    float y = many.y * an + 0.5 * floor(x);
    float lx = abs(fract(x) - 0.5), ly = abs(fract(y) - 0.5);
    float w = 0.05 + 2.0 * fine;
    float web = max(smoothstep(0.5 - w, 0.5, lx), smoothstep(0.5 - w, 0.5, ly)) * 0.05 / w * 1.6;
    return vec4(web, smoothstep(0.5, 0.15, max(lx, ly)), lr, an);
}

/** The wall: the net laid round a cylinder. */
vec3 mdWall(vec3 ro, vec3 rd, out float t) {
    float A = max(dot(rd.xy, rd.xy), 1e-5);
    float B = dot(ro.xy, rd.xy);
    float C = dot(ro.xy, ro.xy) - gWallR * gWallR;
    t = (-B + sqrt(max(B * B - A * C, 0.0))) / A;
    vec3 p = ro + rd * t;
    float th = atan(p.y, p.x) + gWind * 0.6 * p.z;
    float z = p.z / gLong + gRun;
    float zl = z - floor(z + 0.5);
    zl = 0.5 - abs(zl);                 // mirrored from flower to flower
    vec2 q = vec2(3.0 * th, 3.6 * (zl - 0.24));
    q += 0.22 * sin(q.yx * vec2(2.0, 1.0) * vec2(1.0, 2.0) + vec2(gRuffleAt, 1.0 - gRuffleAt));
    vec4 net = mdNet(q, 0.012 * t / sqrt(A) / gWallR, vec2(1.6, 8.0));
    float web = net.x, cell = net.y, lr = net.z, an = net.w;
    vec3 c = ink(0.05 * lr + 0.55 + 0.10 * floor(4.0 * an + 0.5)) * (0.06 + 0.34 * cell * cell);
    c += ink(0.10 + 0.08 * lr) * web * 0.55;
    c += ink(0.35) * 0.5 * exp(-2.5 * max(lr + 1.2, 0.0));
    float wave = gWaveOn * exp(-0.8 * (t - 2.2 * gWaveAt - gWallR) * (t - 2.2 * gWaveAt - gWallR));
    c *= 1.6 + 2.8 * wave;
    return c * exp(-0.045 * t);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gHere = clamp(SND_PRESENCE, 0.0, 1.0);
    float lightUp = clamp(0.4 + 0.6 * uIntensity, 0.0, 1.6);
    float push = 2.0 * k0 * lightUp;
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * gHere;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * gHere;
    float hat = clamp(max(SND_HAT_ENV, 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2), 0.0, 1.0) * gHere;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * gHere;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * gHere;
    vec3 clock = uSoundTimeSped;
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = mod(SND_BAR_COUNT, 480.0);
    float swing = bars + smoothstep(0.0, 1.0, phase);
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.38 * climb);
    float drop = SND_IN_DROP;

    float tone = 0.86 + 0.9 * (k3 - 0.5) + 0.21 * SND_SECTION_GLIDE + 0.05 * climb + 0.36 * drop + 0.018 * clock.y + 0.08 * SND_CHORD_HUE;
    for (int i = 0; i < MD_INKS; i++) {
        float x = float(i) / float(MD_INKS);
        float t = tone + 0.13 * sin(MD_TAU * x) + 0.42 * smoothstep(0.35, 0.50, x) * smoothstep(0.85, 0.72, x);
        vec3 c = 0.5 + 0.5 * cos(MD_TAU * (vec3(0.0, 0.35, 0.65) + t));
        c = mix(c, c * c * 1.35, 0.8);
        gInk[i] = mix(c, pal(t), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    gLine = drop;
    gLong = 4.4 - 1.3 * tight - 2.0 * drop;
    gSize = (1.05 + 0.08 * push * (bass - 0.5)) * (1.0 + 0.4 * uFrontLayer);
    gTall = mix(0.18, 0.62, k5) * (1.0 - 0.45 * drop) * (1.0 - 0.25 * tight);
    gHidden = 0.42 * clock.y + 0.16 * push * snare + 0.4 * SND_SECTION_GLIDE;
    gApart = 1.0 - drop;
    gWind = 0.9 * (k2 - 0.5) + 0.8 * clamp(uWarp, 0.0, 1.5) + 0.10 * sin(0.7854 * swing) + 0.35 * tight + 0.30 * drop * sin(0.7854 * swing + 0.4);
    gHeart = 0.26 + 0.05 * push * bass + 0.50 * drop;
    gRim = (2.55 + 0.20 * sin(0.5236 * swing) + 0.35 * drop) * (1.0 + 0.07 * push * (bass - 0.5));
    gSlim = mix(1.5, 0.45, k4) * (1.0 - 0.25 * sin(1.5708 * swing));
    float more = 1.4 * (k4 - 0.5) + clamp(uMorph, 0.0, 1.0);
    gMore = vec2(0.35 + 0.30 * sin(0.7854 * swing + 1.0) + 0.7 * smoothstep(0.0, 1.0, climb), smoothstep(1.0, 2.0, climb) + 0.6 * clamp(uSpawn, 0.0, 1.0));
    gMore = clamp(gMore + vec2(more, 0.8 * more) + vec2(0.8, 0.7) * drop, 0.0, 1.0);
    gRuffle = 0.015 + 0.12 * clamp(uTurbulence, 0.0, 1.0);
    gRuffleAt = 0.6 * clock.y;
    gWallR = (3.9 + 0.6 * drop) * (1.0 + 0.3 * uBackLayer);
    gWaveAt = 5.0 * (1.0 - kick);
    gWaveOn = 0.6 * push * smoothstep(0.02, 0.6, kick);
    gLaceAt = 0.9 + 0.17 * clock.x + 1.3 * SND_SECTION_GLIDE;
    gLaces = 0.3 + 6.0 * k1 + 1.5 * uFractal;

    // On the bar line we are in a heart; half way to the next the eye drifts a little aside.
    gRun = bars + phase + 0.05 * sin(MD_TAU * phase);
    float between = 0.5 - 0.5 * cos(MD_TAU * phase);
    float at = 0.45 * clock.y + 1.0;
    vec3 ro = vec3(between * 0.30 * (1.0 - drop) * vec2(cos(at), sin(at)), 0.0);
    ro.xy += 0.12 * clamp(uCamPos.xy, -1.5, 1.5);
    ro.z += 0.4 * uCamDolly;
    vec3 fw = normalize(vec3(-0.22 * ro.xy, 1.0));
    float roll = 0.35 * sin(0.3927 * swing) + 0.15 * climb + 0.20 * clock.x;
    vec3 rt = normalize(cross(vec3(sin(roll), cos(roll), 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.78, 0.66, drop) * exp2(0.35 - 0.7 * k5);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));

    float reach;
    vec3 wall = mdWall(ro, rd, reach) * 0.7;
    float open_ = max(rd.z, 0.0);
    // At the end of the way there is a star of light, with as many rays as the drop has petals.
    vec2 fz = rd.xy / max(rd.z, 0.05);
    float fr = length(fz);
    float ray = abs(sin(3.0 * atan(fz.y, fz.x) + 0.25 * clock.y));
    vec3 glow = ink(0.08) * 0.10 * pow(open_, 6.0) + ink(0.12) * 0.55 * exp(-fr * (9.0 + 26.0 * ray)) + ink(0.62) * 0.5 * exp(-fr * (20.0 + 90.0 * ray));
    float far = min(reach, 22.0);
    int most = int(clamp(uSteps * 0.95, 40.0, float(MD_STEPS)));
    vec3 col = vec3(0.0);
    float see = 1.0;
    float t = 0.03 + 0.05 * fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    float used = 0.0;
    int tap = -1;
    int lay = 0;
    float eps = 0.001;
    vec3 n = vec3(0.0), p = ro;
    vec2 A = vec2(0.0), F = vec2(0.0), G = vec2(0.0);
    float N = 5.0, cell = 0.0, root = 0.0, lip = 1.0, mouth = 0.3;
    vec3 L = normalize(up * 0.55 - fw);
    for (int i = 0; i < MD_STEPS + 24; i++) {
        vec3 o = tap < 0 ? vec3(0.0) : (tap == 0 ? vec3(1.0, -1.0, -1.0) : (tap == 1 ? vec3(-1.0, -1.0, 1.0) : (tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0))));
        float d = mdMap((tap < 0 ? ro + rd * t : p) + o * eps);
        if (tap < 0) {
            if (d < px * t * 0.8 + 0.0006) {
                p = ro + rd * t;
                // Where a petal has already faded away there is nothing to look at.
                float r0 = length(p.xy);
                if (r0 > gLip - 0.004 * gRim || r0 < 0.9 * gMouth + 0.01) { t += 0.05 + 2.0 * px * t; used += 1.0; if (t > far || i >= most) break; continue; }
                A = gA; F = gF; G = gG; N = gN; cell = gCell; root = gRoot; lip = gLip; mouth = gMouth;
                eps = 0.7 * px * t + 0.001;
                n = vec3(0.0);
                tap = 0;
                continue;
            }
            used += 1.0;
            t += max(d * 0.85, 0.006 + 0.5 * px * t);
            if (t > far || i >= most) break;
            continue;
        }
        n += o * d;
        if (++tap < 4) continue;
        tap = -1;

        n = unitOr(n, -rd);
        if (dot(n, rd) > 0.0) n = -n;
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float r = length(p.xy);
        float wave = gWaveOn * exp(-3.0 * (r - gWaveAt) * (r - gWaveAt));
        float note = sndChroma(mod(cell * 5.0, 12.0));
        note = note * note * gHere;
        // Every end of a petal fades: out at its tip, in at the heart, and close to the eye.
        float tip = (lip - r) / gRim;
        float in_ = (r - 0.9 * mouth) / 0.26;
        float a = smoothstep(0.0, 0.045, tip) * smoothstep(0.0, 0.25, in_) * smoothstep(0.12, 0.70, t);
        vec3 c = vec3(0.0);
        if (a > 0.01) {
            float la = 0.5 * log(dot(A, A) + 1e-9), lg = 0.5 * log(dot(G, G) + 1e-9);
            float side = 0.5 + 0.5 * sin(root);
            float hue = 0.13 * mod(cell, 3.0) + 0.20 * side + 0.10 * r;
            // The net between the heart and the joints, and how many of its meshes a pixel covers.
            float fine = px * t / gSize / max(ndv, 0.30);
            float mesh = fine * N / (exp(la) * exp(lg) + 0.01);
            float x = 0.955 * (N * la - lg) - 0.20 * gRuffleAt;
            float y = 6.0 * (atan(F.y, F.x) - atan(G.y, G.x)) / MD_TAU;
            // Taken crosswise the meshes are scales in two sets of spirals, as in the head of a sunflower.
            vec2 sp = 0.5 * vec2(x + y, x - y);
            vec2 sc = fract(sp);
            float w = 0.030 + 1.4 * mesh;
            float worn = min(2.0 * k1, 1.0) * smoothstep(0.30, 0.09, mesh);
            float lift = 0.5 * (sc.x + sc.y);
            vec2 so = max(sc, 1.0 - sc);
            float web = smoothstep(1.0 - w, 1.0, max(so.x, so.y)) * worn;
            float eye = lift * lift * (1.0 - 0.75 * smoothstep(0.80, 1.0, max(sc.x, sc.y)));
            float seed_ = smoothstep(0.10 + 2.0 * mesh, 0.0, abs(length(sc - 0.62) - 0.20)) * worn;
            // Near by every scale is itself a head of scales, and each of those once more.
            float small = 0.0, tone_ = 1.0;
            for (int k = 1; k < 3; k++) {
                float m = k == 1 ? 4.0 : 16.0;
                float on = smoothstep(0.30, 0.10, mesh * m) * worn;
                if (on <= 0.0) break;
                vec2 s2 = fract(sp * m);
                vec2 e2 = max(s2, 1.0 - s2);
                float w2 = 0.05 + 1.4 * mesh * m;
                small = max(small, on * smoothstep(1.0 - w2, 1.0, max(e2.x, e2.y)));
                tone_ *= mix(1.0, 0.55 + 0.45 * (s2.x + s2.y), on);
            }
            vec2 lace = mdLace(A * 0.92, N, fine);
            float lw = 1.0 + 0.0022 / fine;
            float thread = max(smoothstep(lw, 0.3 * lw, lace.y), smoothstep(lw, 0.3 * lw, lace.x)) * smoothstep(9.0, 3.0, t) * smoothstep(0.3, 1.8, t);

            float dif = 0.25 + 0.75 * max(dot(n, L), 0.0);
            float ao = clamp(1.1 - 0.014 * used, 0.4, 1.0);
            // A petal deepens toward the heart and brightens to its tip; a rib runs up the middle.
            float up_ = smoothstep(0.0, 1.0, r / lip);
            float rib = exp(-1.6 * abs(atan(F.y, F.x))) * smoothstep(0.2, 0.5, up_);
            vec3 body = mix(ink(hue), ink(hue + 0.22), up_);
            c = body * (0.10 + 0.85 * dif * dif * (0.35 + 0.65 * up_));
            c = mix(c, ink(hue + 0.32 + 0.10 * side) * (0.10 + 0.95 * dif * dif) * (0.15 + 1.5 * eye), 0.78 * worn);
            c += ink(hue + 0.50) * seed_ * 0.35 * dif;
            c *= ao * tone_;
            c += ink(hue + 0.40) * small * 0.22;
            c += ink(hue + 0.55) * web * (0.30 + 0.5 * note);
            c += ink(hue + 0.45) * rib * 0.30;
            c += ink(hue + 0.62) * thread * (0.30 + 0.9 * note + 0.8 * wave + 0.6 * hat);
            // Light gathers at the joints, in the heart, and along the edge.
            c += mix(ink(hue + 0.60), vec3(1.0, 0.95, 0.85), 0.35) * exp(-5.0 * exp(lg)) * (0.55 + 0.8 * wave + 0.4 * bass);
            float edge = max(smoothstep(0.075, 0.03, tip), smoothstep(0.40, 0.20, in_) * 0.7) * smoothstep(0.2, 1.6, t);
            c += mix(ink(hue + 0.55), vec3(1.0, 0.9, 0.75), 0.25) * edge * (0.45 + 0.6 * hat);
            c += body * (wave * 0.8 + note * 0.25 * lightUp);
            c += vec3(1.0, 0.95, 0.88) * 0.25 * pow(max(dot(reflect(rd, n), L), 0.0), 30.0);
            c += body * 0.35 * pow(1.0 - ndv, 3.0);
            a *= clamp(mix(0.40, 1.10, k3) * (1.0 - 0.20 * drop) + 0.35 * sqr(1.0 - ndv) + 0.3 * max(web, thread) + 0.3 * edge, 0.0, 1.0);
            // The one behind stands in the shade of the one before.
            c *= exp(-0.055 * t);
        }
        float fog = exp(-0.006 * t * t);
        col += see * a * mix(wall * 0.5 + glow, c, fog);
        see *= 1.0 - a;
        if (a > 0.01) lay++;
        if (see < 0.04 || lay > 9) { see = lay > 9 ? see * 0.6 : 0.0; break; }
        t += (a > 0.01 ? 0.03 : 0.07) / max(ndv, 0.15) + 2.0 * px * t;
        used *= 0.5;
    }
    col += see * (wall + glow);
    col *= 1.0 - 0.20 * smoothstep(0.7, 2.0, length(uv));
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.25), 0.0);
    col = 1.0 - exp(-col * (1.9 + 0.2 * col));
    fragColor = vec4(grade(col), 1.0);
}
