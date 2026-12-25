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

// Shard Rods: bars of cut glass that never touch, hung in taut threads, and every bar is itself a mast of such bars.
//
// Fractal family: tensegrity of tensegrities. Six bars in three pairs, each pair astride the next; twenty-four threads tie
// their ends. Pull all threads tight and nothing can fall: the bars float. Near by, a bar is no bar but a string of the same
// six bars and their threads, a fortieth the size (rdMap runs the same step again on what it found).
// One number says how far the pairs stand apart: at nought an octahedron, then an icosahedron, then a cuboctahedron. In
// eight of the faces hangs a cut pane.
//
// Music: a hit is a blow: a front runs outward through the frame, bars and threads give way, swing past and settle; the
// whole frame is squeezed and rings, heart first and corners last. The
// bass opens and closes the pairs; the mids lean the whole of it, the top after the foot; the snare swings the panes in
// their threads; hats run as light along the threads; twelve corners, twelve notes. Verse: a slalom between frames that
// turn alone. Each bar of the build the bars open into masts and the frames draw nearer. Drop: they lock end to end, one
// frame without end, all panes out, and we fly through.
//
// Morph sets the pairs apart, Formula turns bars to blades, Warp and Turbulence bend the frame, Spawn makes more panes,
// Fractal opens the masts, Front layer the bars' girth, Back layer the light behind, Soft shadows the dark where bars
// crowd, Escape colour how far the light behind parts.
// The knobs: 0 PULSE how hard a hit strikes; 1 TEXTURE solid bars to masts; 2 FLOW how much it leans and turns; 3 TONE the
// hues, and smoke to clear; 4 BUILD bare frame to all panes; 5 SPACE how near the frames stand.
//
// Cost: one march, one call of the map, normals in the same loop. Own code.

#define RD_TAU 6.2831853
#define RD_STEPS 80
#define RD_INKS 12

vec3 gInk[RD_INKS];
vec4 gHue;          // bars, panes, threads and corners, the light behind
vec3 gC;            // where we are among the frames, in frames
float gPitch;       // how far apart they stand
float gLock;        // 1 when they are one
float gApart;       // how far the bars of a pair stand apart
float gGirth;
float gBlade;
float gMast;        // how far the bars have opened into masts
float gPane;
float gSwing;
float gThread;
float gLeanAt, gLean;
float gRingAt, gRingOn;
float gBlow, gBlowOn;    // how long since the blow, how hard
float gTurn;
float gMore;        // how many of the others there are
float gPx;
vec3 gEye;

// What the map last found.
float gKind;        // 0 bar, 1 thread, 2 corner, 3 pane
float gLevel;
vec3 gLocal;        // a bar: across, across, along; a pane: its three heights
vec3 gWho;          // which frame
float gNote;

mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float hash1(vec3 p) { p = fract(p * vec3(0.1031, 0.1137, 0.1379)); p += dot(p, p.yzx + 19.19); return fract((p.x + p.y) * p.z); }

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

/** After a blow the frame is squeezed and rings, its heart first and its corners last. */
float squeeze(float r) {
    float x = max(gBlow - 0.26 * r, 0.0);
    return gBlowOn * sin(1.5 * RD_TAU * x) * exp(-2.2 * x);
}

float ringOf(float r) { float x = r - gRingAt; return gRingOn * exp(-0.5 * x * x); }

float rdMap(vec3 p) {
    float near_ = length(p);
    float give = ringOf(near_);
    // The whole of it leans, the far parts later than the near; a blow pushes it outward as it goes by.
    vec3 w = gC * 3.0 + p;
    p.xy += gLean * vec2(sin(0.35 * w.y + 0.31 * w.z + gLeanAt), 0.6 * cos(0.29 * w.x - 0.27 * w.z + 0.8 * gLeanAt));
    p *= 1.0 - 0.04 * give;
    gKind = 9.0;
    vec3 L = gC + p / gPitch;
    vec3 id = floor(L + 0.5);
    vec3 q = (L - id) * gPitch;
    float wall = 0.5 * gPitch - max(abs(q.x), max(abs(q.y), abs(q.z)));
    float h = hash1(id);
    float free = 1.0 - gLock;
    // The one we are with is always there; the others come out of nothing, one after another.
    float size = 1.0 + free * (0.30 * h - 0.10);
    if (id.x != 0.0 || id.y != 0.0) size *= max(gLock, 0.80 * smoothstep(7.0 * h, 7.0 * h + 1.2, gMore));
    float bound = length(q) - 1.32 * size;
    float clear = wall + max(0.5 * gPitch - 1.30, 0.0) + 0.25;
    if (size < 0.03) return clear;
    if (bound > 0.5) return min(bound, clear);
    // Alone, each frame turns its own way.
    float a = free * (gTurn * (h > 0.5 ? 1.0 : -1.0) + 6.0 * h), b = free * (0.7 * sin(0.6 * gTurn + 9.0 * h));
    float c = cos(a), s = sin(a);
    q.xz = vec2(q.x * c - q.z * s, q.x * s + q.z * c);
    c = cos(b); s = sin(b);
    q.xy = vec2(q.x * c - q.y * s, q.x * s + q.y * c);
    q /= size;
    q *= 1.0 + squeeze(length(q));
    float scale = size, best = 1e3;
    gWho = id;
    float apart = clamp(gApart + free * 0.16 * sin(gTurn * 1.3 + 5.0 * h), 0.12, 0.95);
    for (int l = 0; l < 2; l++) {
        vec3 k = abs(q);
        float A = l == 0 ? apart : 0.5;
        // The three bars.
        vec3 r0 = vec3(k.x - A, k.y, k.z), r1 = vec3(k.y - A, k.z, k.x), r2 = vec3(k.z - A, k.x, k.y);
        float d0 = dot(r0.xy, r0.xy), d1 = dot(r1.xy, r1.xy), d2 = dot(r2.xy, r2.xy);
        vec3 r = r0;
        float which = 0.0, dd = d0 + 4.0 * max(r0.z - 1.0, 0.0);
        d1 += 4.0 * max(r1.z - 1.0, 0.0);
        d2 += 4.0 * max(r2.z - 1.0, 0.0);
        if (d1 < dd) { dd = d1; r = r1; which = 1.0; }
        if (d2 < dd) { dd = d2; r = r2; which = 2.0; }
        float open_ = l == 0 ? gMast * smoothstep(5.5, 2.6, near_) : 0.0;
        float girth = (l == 0 ? gGirth * (1.0 - 0.72 * open_) : 0.13) * (1.0 - 0.45 * r.z * r.z);
        float bar = mix((abs(r.x) + abs(r.y)) * 0.7071, max(abs(r.x) * 0.35, abs(r.y) * 1.8), gBlade) - girth;
        bar = max(bar, r.z - 1.0) * scale;
        if (bar < best) { best = bar; gKind = 0.0; gLevel = float(l); gLocal = vec3(r.xy / girth, r.z); gNote = which + (r.z > 0.5 ? 3.0 : 0.0); }
        // The three threads of this eighth, and the corners.
        vec3 n0 = vec3(A, 0.0, 1.0), n1 = vec3(1.0, A, 0.0), n2 = vec3(0.0, 1.0, A);
        vec3 e = n1 - n0;
        float ee = 1.0 / dot(e, e);
        vec3 v0 = k - n0, v1 = k - n1, v2 = k - n2;
        float t0 = clamp(dot(v0, e) * ee, 0.0, 1.0), t1 = clamp(dot(v1, e.zxy) * ee, 0.0, 1.0), t2 = clamp(dot(v2, e.yzx) * ee, 0.0, 1.0);
        vec3 x0 = v0 - e * t0, x1 = v1 - e.zxy * t1, x2 = v2 - e.yzx * t2;
        float m0 = dot(x0, x0), m1 = dot(x1, x1), m2 = dot(x2, x2);
        float th = min(m0, min(m1, m2));
        float run = th == m0 ? t0 : (th == m1 ? t1 : t2);
        th = (sqrt(th) - (l == 0 ? gThread : 0.055)) * scale;
        if (th < best) { best = th; gKind = 1.0; gLevel = float(l); gLocal = vec3(run, 0.0, 0.0); }
        float c0 = dot(v0, v0), c1 = dot(v1, v1), c2 = dot(v2, v2);
        float co = min(c0, min(c1, c2));
        vec3 vv = abs(co == c0 ? v0 : (co == c1 ? v1 : v2));
        float gem = (max((vv.x + vv.y + vv.z) * 0.57735, max(vv.x, max(vv.y, vv.z)) * 0.85) - (l == 0 ? (0.62 * gGirth + 0.03) * (1.0 - 0.45 * gLock * smoothstep(2.5, 0.8, near_)) : 0.13)) * scale;
        if (gem < best) {
            best = gem; gKind = 2.0; gLevel = float(l); gLocal = vv;
            vec3 sg = step(vec3(0.0), q);
            gNote = co == c0 ? sg.x + 2.0 * sg.z : (co == c1 ? 4.0 + sg.y + 2.0 * sg.x : 8.0 + sg.z + 2.0 * sg.y);
        }
        if (l == 1) break;
        // The pane in its three threads.
        if (gPane > 0.02) {
            vec3 m = vec3((1.0 + A) / 3.0);
            float R = length(n0 - m);
            vec3 ex = (n0 - m) / R, ez = vec3(0.57735), ey = cross(ez, ex);
            vec3 u = vec3(dot(k - m, ex), dot(k - m, ey), dot(k - m, ez));
            float sw = gSwing * (0.6 + 0.8 * fract(7.0 * h + 0.3 * dot(step(vec3(0.0), q), vec3(1.0, 2.0, 4.0))));
            float cs = cos(sw), sn = sin(sw);
            u.yz = vec2(u.y * cs + u.z * sn, u.z * cs - u.y * sn);
            vec3 f = vec3(-u.x, 0.5 * u.x - 0.8660254 * u.y, 0.5 * u.x + 0.8660254 * u.y);
            float in_ = 0.5 * R * gPane;
            float edge = max(f.x, max(f.y, f.z)) - in_;
            // Ground thin at the rim.
            float pane = max(abs(u.z) - 0.028 * clamp(-edge * 9.0, 0.25, 1.0), edge) * 0.9 * scale;
            if (pane < best) { best = pane; gKind = 3.0; gLevel = 0.0; gLocal = (in_ - f) / (3.0 * in_); gNote = dot(step(vec3(0.0), q), vec3(1.0, 2.0, 4.0)); }
        }
        // Into the bar.
        float room = (sqrt(dd) - 0.30) * scale;
        if (open_ < 0.02 || room > 0.10) break;
        float cell = 0.125;
        float at = (min(floor(r.z / (2.0 * cell)), 3.0) + 0.5) * 2.0 * cell;
        q = vec3(r.xy / open_, r.z - at) / cell;
        scale *= cell * mix(0.35, 1.0, open_);
    }
    return max(min(best * (1.0 - 1.2 * gBlowOn), clear), 0.42 - near_);
}

/** Behind: far cables and far bars in the dark, one net folded over and over by direction alone. */
vec3 behind(vec3 d, float soft) {
    d = growBackdrop(d, 0.15);
    vec3 q = d * 1.4;
    q += 0.10 * sin(2.3 * q.yzx + vec3(0.0, 2.1, 4.2) + 0.7 * gLeanAt);
    vec3 col = ink(gHue.w) * (0.016 + 0.02 * d.y * d.y);
    float part = 1.0, sharp = mix(1.0, 0.16, soft);
    for (int i = 0; i < 7; i++) {
        q = abs(q) - vec3(0.52, 0.34, 0.41) * part;
        float a = 0.62 + 0.10 * sin(0.31 * gLeanAt + float(i));
        q.xy = rot(a) * q.xy;
        q.yz = rot(0.9 - 0.4 * a) * q.yz;
        // A bar shows its two edges, a cable is one fine line with light running in it.
        float x = abs(q.x) / part, y = abs(q.y) / part, wide = 0.055;
        float bar = exp(-abs(x - wide) * 130.0 * sharp) + 0.10 * smoothstep(wide, wide - 0.02, x);
        float cable = exp(-y * 170.0 * sharp) * (0.35 + 0.65 * pow(0.5 + 0.5 * cos(7.0 * q.z / part - 2.0 * gLeanAt), 4.0));
        float far = 0.25 + 0.75 * part;
        col += ink(gHue.w + 0.05 * float(i) * (0.6 + 0.8 * uEscapeColor)) * bar * 0.24 * far;
        col += ink(gHue.z + 0.04 * float(i)) * cable * 0.42 * far;
        part *= 0.72;
    }
    return col * (1.0 + 0.9 * uBackLayer);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float here = clamp(SND_PRESENCE, 0.0, 1.0);
    float push = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * here;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * here;
    float hat = clamp(max(neonSparkle(), 0.5 * sndLevel(SND_TREBLE_ATT) - 0.1), 0.0, 1.0) * here;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * here;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * here;
    vec3 clock = uSoundTimeSped;
    float swing = mod(SND_BAR_COUNT, 512.0) + smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float stage = smoothstep(0.0, 4.0, climb);

    for (int i = 0; i < RD_INKS; i++) {
        float t = float(i) / float(RD_INKS);
        vec3 c = 0.5 + 0.5 * cos(RD_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.7), t);
    }
    float tone = 0.9 * (k3 - 0.5) + 0.21 * SND_SECTION_GLIDE + 0.012 * clock.y + 0.05 * SND_CHORD_HUE;
    gHue = tone + vec4(0.86, 0.36, 0.66, 0.10) + 0.05 * climb * (1.0 - drop) * vec4(1.0, -1.0, 1.0, -1.0) + drop * vec4(0.80, 0.02, 0.50, 0.40);

    gPitch = mix(3.3, 2.8, stage);
    gMore = 4.2 + climb;
    gPitch = mix(gPitch, 2.0, drop) * mix(1.0 + 0.25 * (1.0 - drop), 1.0, smoothstep(0.0, 0.5, k5));
    gLock = drop;
    gApart = 0.50 + 0.22 * push * (bass - 0.6) + 0.14 * sin(0.7854 * swing) - 0.10 * stage + 0.38 * uMorph;
    gGirth = 0.105 * (1.0 - 0.22 * drop) * (1.0 + 0.6 * uFrontLayer);
    gBlade = clamp(uFormula, 0.0, 1.0);
    gMast = clamp(2.0 * k1 - 1.0 + 0.88 + 0.12 * smoothstep(0.0, 2.0, climb) + uFractal, 0.0, 1.0) * (1.0 - drop * (1.0 - 0.6 * smoothstep(0.6, 1.0, k1)));
    gPane = clamp(0.45 + 0.12 * sin(0.5236 * swing) + 1.4 * (k4 - 0.5) - 0.05 * drop + 0.4 * uSpawn, 0.0, 0.92);
    gSwing = 0.25 * sin(0.9 * clock.y) + 1.1 * push * snare + 0.4 * drop * sin(0.7854 * swing);
    gThread = 0.008 + 0.006 * hat - 0.001 * drop;
    gLeanAt = 0.5 * clock.y;
    gLean = 0.10 + 0.30 * k2 * (0.5 + mids) + 0.6 * clamp(uWarp, 0.0, 1.0) + 0.4 * neonChaos();
    gRingAt = 14.0 * (1.0 - sqrt(kick));
    gRingOn = push * smoothstep(0.03, 0.35, kick);
    gBlow = 1.0 - sqrt(kick);
    gBlowOn = 0.20 * push * smoothstep(0.0, 0.25, kick);
    gTurn = 0.20 * clock.y + 0.45 * k2 * swing;

    // Round one frame, then on to the next; locked, there is a straight lane.
    float u = 0.5 * swing, hop = floor(u) + smoothstep(0.35, 1.0, fract(u)), aim = floor(u) + smoothstep(0.28, 0.95, fract(u));
    float a = 0.35 * clock.y + 1.2 + 0.6 * k2 * sin(0.3927 * swing);
    vec3 about = vec3(cos(a), 0.45 * sin(0.61 * a + 0.5), sin(a)) * (1.95 + 0.25 * sin(0.7854 * swing));
    vec3 there = about / gPitch + vec3(0.0, 0.0, hop);
    vec3 lane = vec3(0.5, 0.5, u);
    gC = mix(there, lane, drop);
    vec3 fw = normalize(vec3(0.0, 0.0, aim) - there + vec3(0.02, 0.01, 0.0));
    fw = normalize(mix(fw, vec3(0.13 * sin(0.5236 * swing), 0.10 * cos(0.7854 * swing), 1.0), smoothstep(0.0, 1.0, drop)));
    float bank = 0.45 * sin(0.3927 * swing + 1.0) + drop * 0.4 * sin(0.5236 * swing);
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.0), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.72, 0.52, drop) * exp2(0.6 - 1.2 * k5) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    vec3 ro = vec3(0.0);
    gPx = 2.0 / (uResolution.y * max(focal, 0.2));

    float reach = 13.0;
    int most = int(clamp(uSteps * 0.85, 36.0, float(RD_STEPS)));
    float t = 0.25, used = 0.0, glow = 0.0;
    int tap = -1;
    vec3 n = vec3(0.0), p = ro, local = vec3(0.0), who = vec3(0.0);
    float kind = 0.0, level = 0.0, note = 0.0, eps = 0.001;
    for (int i = 0; i < RD_STEPS + 4; i++) {
        vec3 o = tap < 0 ? vec3(0.0) : (tap == 0 ? vec3(1.0, -1.0, -1.0) : (tap == 1 ? vec3(-1.0, -1.0, 1.0) : (tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0))));
        float d = rdMap((tap < 0 ? ro + rd * t : p) + o * eps);
        if (tap >= 0) {
            n += o * d;
            if (++tap > 3) break;
            continue;
        }
        if (d < gPx * t * 0.8 + 0.0006) {
            p = ro + rd * t;
            kind = gKind; level = gLevel; local = gLocal; who = gWho; note = gNote;
            eps = 0.5 * gPx * t + 0.0006;
            tap = 0;
            continue;
        }
        used += 1.0;
        // Taut cables light the air.
        if (gKind == 1.0) glow += exp(-38.0 * d) * min(d, 0.08) * exp(-0.12 * t);
        t += d * 0.88;
        if (t > reach || i >= most) break;
    }

    bool hit = tap > 0;
    vec3 look = rd;
    if (hit) {
        n = unitOr(n, -rd);
        look = normalize(kind > 2.5 ? mix(refract(rd, n, 0.72), reflect(rd, n), 0.45) : reflect(rd, n));
        // Far off the look straightens, or small things would sparkle.
        look = normalize(mix(look, rd, smoothstep(3.5, 9.0, t)));
    }
    vec3 back = behind(look, hit ? 0.35 : 0.0);
    vec3 col = back;
    if (hit) {
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float ring = ringOf(t);
        float h = hash1(who);
        float sounds = sndChroma(mod(note * 7.0 + (kind > 2.5 ? 5.0 : 0.0), 12.0));
        sounds *= sounds * here;
        vec3 L = normalize(up * 0.8 + rt * 0.45 - fw * 0.4);
        float dif = 0.5 + 0.5 * dot(n, L);
        float fr = 0.06 + 0.94 * pow(1.0 - ndv, 4.0);
        float sp = max(dot(reflect(rd, n), L), 0.0);
        float w = gPx * t;
        float clear_ = mix(0.6, 1.5, k3);
        if (kind < 0.5) {
            float hue = gHue.x + 0.06 * mod(note, 3.0) + 0.10 * (h - 0.5) + 0.14 * level;
            vec3 base = ink(hue);
            // Four polished sides, a bright arris between, rings cut round it closer and closer to its ends.
            float arris = min(abs(local.x), abs(local.y));
            float cut = 0.5 + 0.5 * cos(RD_TAU * 14.0 * local.z * local.z);
            float seen = level < 0.5 ? smoothstep(0.05, 0.01, w) : 0.0;
            col = base * (0.10 + 0.9 * dif * dif) * (1.0 - 0.35 * seen * cut) * (1.0 - 0.78 * SND_IN_DROP);
            col += ink(hue + 0.12) * (1.0 - smoothstep(0.04, 0.16 + 12.0 * w, arris)) * (0.4 + 0.6 * hat + 0.7 * SND_IN_DROP);
            col += base * (0.5 + 0.5 * cos(9.0 * local.z - 5.0 * gLeanAt)) * 0.35 * (1.0 - 0.8 * SND_IN_DROP);
            col += ink(hue + 0.08) * (1.2 * ring);
        } else if (kind < 1.5) {
            // Light runs in the threads.
            float bead = 0.5 + 0.5 * cos(RD_TAU * (3.0 * local.x) - 6.0 * gLeanAt);
            bead *= bead; bead *= bead;
            col = mix(ink(gHue.z + 0.05 * h), vec3(1.0), 0.18) * (0.15 + 0.75 * dif * dif * (0.4 + 0.6 * ndv) + 0.9 * bead * (0.3 + hat) + 1.2 * ring) * (1.0 - 0.55 * SND_IN_DROP)
                + ink(gHue.z + 0.05 * h) * SND_IN_DROP * (0.10 + 0.75 * ndv * ndv * ndv * (0.35 + 0.9 * bead));
        } else if (kind < 2.5) {
            col = mix(ink(gHue.z + 0.03 * note), vec3(1.0), 0.15) * (0.25 + 0.6 * dif + 1.5 * sounds + 1.0 * ring);
        } else {
            // A pane: triangles cut in triangles, in a film that turns colour with the look.
            vec3 g = local;
            float lines = 0.0, amp = 0.7, tone_ = 0.0, ww = 0.8 * w, rim = min(g.x, min(g.y, g.z));
            for (int i = 0; i < 4; i++) {
                vec3 g2 = 2.0 * g;
                vec3 big = step(vec3(1.0), g2);
                float mid = 1.0 - max(big.x, max(big.y, big.z));
                g = mix(g2 - big, 1.0 - g2, mid);
                ww *= 2.0;
                lines += amp * (1.0 - smoothstep(0.01, 0.05 + 2.0 * ww, min(g.x, min(g.y, g.z)))) * smoothstep(0.4, 0.1, ww);
                tone_ += amp * mid;
                amp *= 0.65;
            }
            float film = gHue.y + 0.35 * (1.0 - ndv) + 0.14 * tone_ + 0.10 * h;
            vec3 base = ink(film);
            col = base * (0.10 + 0.45 * dif * dif + 0.35 * tone_ * dif) * (1.0 - 0.75 * SND_IN_DROP) + base * lines * (0.30 + 0.5 * hat);
            col += mix(ink(film + 0.1), vec3(1.0), 0.3) * (1.0 - smoothstep(0.01, 0.03 + 2.0 * w, rim)) * (0.6 + ring);
            col += base * (0.8 * sounds + 0.7 * ring);
        }
        if (kind != 1.0) {
            col += back * (0.6 + 1.9 * fr) * clear_;
            col += vec3(1.0, 0.96, 0.9) * (0.5 * pow(sp, 18.0) + (0.4 + hat) * pow(sp, 80.0));
        }
        col *= mix(1.0, exp(-0.012 * used), clamp(1.4 * uShadow, 0.0, 1.0));
        float fog = exp(-mix(0.026, 0.060, drop) * t * t);
        col = mix(mix(0.8, 0.45, drop) * back, col, fog);
    }
    col += ink(gHue.z) * glow * (0.5 + 1.2 * drop + 1.0 * hat);
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    fragColor = vec4(neonFinish(col, 1.25), 1.0);
}
