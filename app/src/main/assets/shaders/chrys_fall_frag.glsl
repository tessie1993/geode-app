#version 300 es
#define VIEW_OWNS_SHAPE
precision highp float;
precision highp int;
precision highp sampler2D;

in vec2 vUv;
out vec4 fragColor;

//#include lib_scene_uniforms
//#include lib_scene_motion
//#include lib_camera
//#include lib_palette
//#include lib_scene_grade
//#include lib_chrys

// Falling Chrysanthemum: a wall of folded spirals that rises into towers, comes loose and falls like blossom.
//
// Family: spidrons. A hexagon holds a smaller, turned hexagon, that one another, and so on for ever; the ring between
// two of them is twelve triangles, and the triangles that follow one another inward make a curling arm. The corners
// go up and down by turns, as when it is folded from paper, so hexagons beside each other share their edges however
// each is folded, and tile a wall. In every triangle turn triangles inside triangles.
// The ring and the triangle under a ray are found directly, so every depth costs the same.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         folds the corners sharper
//   kick         a ring of light runs out along the arms and over the wall
//   snare        every spiral winds a notch tighter and lets go
//   hats         light the edges of the arms
//   notes        each lights the hexagons that have its number
//   mids         turn the lamp and the triangles inside the triangles
//   build        the middles climb out of the wall, higher every bar, until it is a field of towers
//   drop         the wall comes loose: each hexagon turns its face to you and falls, fluttering, past a giant one
//   section      the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Pulse, TEXTURE Inlay, FLOW Winding, TONE Paper to metal, BUILD Folding, SPACE Closeness
//
// Speed runs the clocks. Morph winds the arms, Warp and Turbulence bend the wall, Spawn raises the towers, Fractal draws
// more inlay, Front layer lights the edges, Back layer the giant behind, Detail the search.
//
// Written from the mathematics; no code was taken from any published shader.

#define CF_TAU 6.2831853
#define CF_STEPS 72
#define CF_INKS 24

vec3 gInk[CF_INKS];
float gLive;
float gHat;
float gRingOn;
float gRing;
float gFine;
float gRun;

// How the hexagon under the ray is folded.
float gQ;        // each hexagon is this much smaller than the one round it
float gPsi;      // and turned by this much
float gUp;       // how far the middle stands out of the wall
float gZig;      // the corners go up and down by turns

// What the last look at it found.
float oH;
vec2 oLean;
vec3 oBar;       // where in the triangle
vec3 oFar;       // and how far from its three sides
float oRing;
float oKind;
float oSide;
float oSize;
float oArm;      // to the edge of the spiral arm

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}
vec2 rot(float a) { return vec2(cos(a), sin(a)); }
vec2 mul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
float cross2(vec2 a, vec2 b) { return a.x * b.y - a.y * b.x; }

/**
 * The spidron. Hexagon inside hexagon, each smaller and turned; the ring between two of them is twelve triangles, and
 * the same twelve again, smaller, in every ring down to the middle. Finds the triangle under p and its height.
 */
void nest(vec2 p, float foot) {
    float lq = log(gQ), r = length(p) + 1e-6;
    float k = clamp(floor(log(r) / lq), 0.0, max(floor(log(foot * 2.0 + 1e-6) / lq), 0.0));
    vec2 u = mul(p, rot(-gPsi * k)) * exp(-lq * k);
    vec2 au = abs(u);
    if (k > 0.5 && max(au.y, au.x * 0.8660254 + au.y * 0.5) > 0.8660254) {
        k -= 1.0;
        u = mul(p, rot(-gPsi * k)) * exp(-lq * k);
    }
    float size = exp(lq * k);
    float i = floor(atan(u.y, u.x) / (CF_TAU / 6.0));
    float s = 1.0 - 2.0 * mod(i, 2.0);
    vec2 back = rot(CF_TAU / 6.0 * i);
    u = mul(u, vec2(back.x, -back.y));
    vec2 A = vec2(1.0, 0.0), C = vec2(0.5, 0.8660254), B = gQ * rot(gPsi);
    float hk = gUp * (1.0 - size), hb = gUp * (1.0 - size * gQ);
    float za = hk + s * gZig * size, zc = hk - s * gZig * size;
    float zb = hb + s * gZig * size * gQ, zn = hb - s * gZig * size * gQ;
    oKind = 0.0;
    float arm = 0.0;
    vec2 P = A, Q = C, R = B;
    vec3 z = vec3(za, zc, zb);
    bool first = cross2(B, u) < 0.0;
    if (first && cross2(B - A, u - A) * cross2(B - A, C - A) < 0.0) { oKind = 1.0; Q = gQ * rot(gPsi - CF_TAU / 6.0); z = vec3(za, zn, zb); s = -s; }
    else if (!first && cross2(B - C, u - C) * cross2(B - C, A - C) < 0.0) { oKind = 1.0; P = gQ * rot(gPsi + CF_TAU / 6.0); z = vec3(zn, zc, zb); arm = 1.0; }
    float area = cross2(Q - P, R - P);
    vec3 b = vec3(cross2(Q - u, R - u), cross2(R - u, P - u), 0.0) / area;
    b.z = 1.0 - b.x - b.y;
    oBar = b;
    oFar = b * abs(area) / vec3(length(R - Q), length(P - R), length(Q - P)) * size;
    oArm = arm > 0.5 ? oFar.z : oFar.y;
    oH = dot(b, z);
    vec2 g = (vec2(Q.y - R.y, R.x - Q.x) * z.x + vec2(R.y - P.y, P.x - R.x) * z.y + vec2(P.y - Q.y, Q.x - P.x) * z.z) / area;
    oLean = mul(g, mul(back, rot(gPsi * k))) / size;
    oRing = k; oSide = s; oSize = size;
}

float line(float d, float wide, float foot) {
    return smoothstep(wide + foot, max(wide - foot, 0.0), d) * min(1.0, 1.6 * wide / foot);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    gLive = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = min(sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)), 1.0) * gLive;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * gLive;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * gLive;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * gLive;
    gHat = clamp(0.6 * sndShaped(SND_HAT_ENV) + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * gLive;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float bars = SND_BAR_COUNT + smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;

    float tone = 0.0 + 0.6 * (k3 - 0.5) + 0.11 * sect + 0.04 * sin(0.3 * mt) + 0.04 * held * climb - 0.07 * open_;
    for (int i = 0; i < CF_INKS; i++) {
        float t = float(i) / float(CF_INKS);
        vec3 c = 0.5 + 0.5 * cos(CF_TAU * (vec3(0.0, 0.36, 0.68) + t + tone));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.7);
        gInk[i] = mix(c, pal(t + tone), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
    gFine = 2.0 * k1 + 2.5 * max(k1 - 0.5, 0.0) + uFractal;
    gRing = 6.0 * (1.0 - kick);
    gRingOn = 2.0 * k0 * smoothstep(0.02, 0.4, kick);
    gRun = 0.5 * mt;
    float loose = open_;
    float TALL = 3.4 + 0.8 * loose;     // from one wall to the next

    float rise = smoothstep(0.0, 4.5, climb) * held;
    vec2 walk = vec2(1.4 * sin(0.31 * bars), 0.55 * bars);
    float el = 0.85 + 0.22 * sin(0.9 * bars);
    el = mix(el, 0.55, rise);
    el = mix(el, -0.10 + 0.25 * sin(0.7 * bars), loose);
    float yaw = 0.5 * sin(0.4 * bars) + 0.6 * loose * sin(0.5 * bars);
    float high = mix(1.75, 1.35, rise);
    high = mix(high, 1.7, loose);
    vec3 fw = vec3(sin(yaw) * cos(el), cos(yaw) * cos(el), -sin(el));
    vec3 rt = normalize(cross(fw, vec3(0.0, 0.0, 1.0)));
    vec3 up = cross(rt, fw);
    high *= 0.72 + 0.56 * k5;
    float focal = uCamFocal * (1.45 - 0.9 * k5);
    vec3 ro = vec3(walk, high);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * max(focal, 0.2));

    float zig = 0.40 * k4 * (1.0 + 0.9 * k0 * (bass - 0.4));
    int most = int(clamp(uSteps * 0.75, 28.0, float(CF_STEPS)));
    float t = 0.02;
    bool hit = false, sky = false;
    float foot = 0.0, cellId = 0.0;
    vec2 q = vec2(0.0), cc = vec2(0.0);
    vec3 p = ro;
    float above = 0.0, below = -1.0, halve = 0.0;
    vec3 ax = vec3(1.0, 0.0, 0.0), ay = vec3(0.0, 1.0, 0.0), az = vec3(0.0, 0.0, 1.0);
    for (int i = 0; i <= CF_STEPS + 1; i++) {
        p = ro + rd * t;
        // The hexagon this is in.
        const vec2 CELL = vec2(3.0, 1.7320508);
        vec2 c1 = floor(p.xy / CELL + 0.5) * CELL, c2 = (floor(p.xy / CELL) + 0.5) * CELL;
        cc = dot(p.xy - c1, p.xy - c1) < dot(p.xy - c2, p.xy - c2) ? c1 : c2;
        cellId = fract(sin(dot(floor(cc * 2.0 + 0.5), vec2(12.99, 78.23))) * 43.37);
        float h2 = fract(cellId * 17.3);
        vec3 l = vec3(p.xy - cc, p.z);
        l.z += (0.30 * uWarp * sin(0.8 * p.x + 0.4 * mt) + 0.20 * uTurbulence * sin(1.7 * p.y - 0.5 * mt)) * smoothstep(0.0, 2.0, length(p.xy - ro.xy));
        vec2 al = abs(l.xy);
        float rim = 0.8660254 - max(al.y, al.x * 0.8660254 + al.y * 0.5);
        float size = 1.0, clear_ = 1.0;
        if (loose > 0.001) {
            // Come loose: every hexagon falls at its own place, turning as a leaf turns. A wall that has fallen by a whole
            // storey is the same wall, so on the way back each only has to find the nearest one.
            float fall = 0.10 * bt + h2;
            float whole = floor(fall + 0.5);
            l.z += TALL * (whole + (fall - whole) * loose);
            clear_ = mix(1.0, smoothstep(0.02, 0.14, 0.5 - abs(fall - whole)), min(12.0 * loose * (1.0 - loose), 1.0));
            size = (1.0 - 0.10 * loose) * mix(1.0, smoothstep(0.4, 1.7, length(cc - ro.xy)) * smoothstep(0.26, 0.30, fract(cellId * 31.7)), loose) * clear_ + 1e-3;
        }
        // Every wall is the same wall, one storey up.
        float storey = floor(l.z / TALL + 0.5);
        l.z -= storey * TALL;
        float next = TALL * 0.5 - abs(l.z);
        if (loose > 0.001) {
            vec2 sp = rot(loose * 1.3 * sin(0.35 * mt + 6.3 * h2));
            // They lie flat in the wall; falling they show their faces, and flutter.
            vec2 a = rot(1.3 * bars + 6.3 * cellId);
            az = normalize(vec3(0.0, 0.0, 1.0 - 0.8 * loose) - 0.8 * loose * fw + 0.75 * loose * (rt * a.x + up * a.y * 0.7));
            vec3 e = normalize(vec3(1.0, 0.0, 0.0) - az * az.x), f = cross(az, e);
            ax = e * sp.x + f * sp.y; ay = f * sp.x - e * sp.y;
            l = vec3(dot(l, ax), dot(l, ay), dot(l, az)) / size;
        }
        gPsi = clamp(CF_TAU / 12.0 + 0.36 * sin(0.7 * bars + 6.3 * cellId) + 0.8 * (k2 - 0.5) + 0.18 * k0 * snare + 0.25 * uMorph , 0.05, 0.99);
        gQ = 0.62 + 0.12 * (k2 - 0.5) + 0.08 * sin(0.45 * bars + 4.0 * cellId);
        gUp = mix(0.75 * sin(0.8 * bars + 6.3 * cellId), 0.2 + 0.26 * climb * (0.6 + 0.8 * h2), held);
        gUp = mix(gUp, 0.9 * sin(0.8 * bars + 6.3 * cellId), loose);
        float wave = length(cc - ro.xy - 2.0 * fw.xy) - gRing;
        gUp = (gUp * (1.0 + 1.4 * k0 * (bass - 0.45)) + 0.35 * uSpawn + 0.16 * gRingOn * exp(-0.5 * wave * wave)) * 2.0 * k4;
        gZig = zig;
        foot = px * t / size;
        if (sky) {
            // Behind everything stands one more, too large to have an edge.
            vec3 e = vec3(dot(rd, rt), dot(rd, up), dot(rd, fw));
            l.xy = e.xy / (1.0 + max(e.z, -0.8)) * 0.8;
            foot = px * 0.6;
            gPsi = CF_TAU / 12.0 + 0.42 * sin(0.3 * bars);
            gQ = 0.72;
        }
        nest(l.xy, foot);
        q = l.xy;
        if (sky) break;
        al = abs(l.xy);
        float out_ = max(al.y, al.x * 0.8660254 + al.y * 0.5) - 0.8660254;
        float d = l.z - clamp(oH, -1.6, 1.6), steep = 1.7 * abs(gUp) + 4.5 * gZig + 0.3 * (uWarp + uTurbulence), ease = 0.9 / sqrt(1.0 + steep * steep);
        if (loose > 0.001) d = max((abs(d) - 0.012) * min(ease, 0.46), out_ * 0.9) * size;
        else {
            // Looked at from its own side: a step too far is seen, and taken back.
            d *= storey * TALL < ro.z ? 1.0 : -1.0;
            if (below > 0.0 || d < 0.0) {
                if (d < 0.0) below = t; else above = t;
                t = 0.5 * (above + below);
                halve += 1.0;
                if (halve > 6.0) { hit = true; break; }
                continue;
            }
            above = t;
            d *= ease;
        }
        if (d < 0.6 * px * t + 0.0004) { hit = true; break; }
        if (loose > 0.001) d = min(d, min(rim / max(length(rd.xy), 0.1) + 0.03, next + 0.6));
        if (t > 24.0 || i >= most && below < 0.0) { sky = true; continue; }
        t += d;
    }
    vec3 n = normalize(vec3(-oLean, 1.0));
    n = normalize(ax * n.x + ay * n.y + az * n.z);
    if (dot(n, rd) > 0.0) n = -n;
    if (!hit) { n = -rd; oLean = vec2(0.0); }
    float ndv = clamp(dot(n, -rd), 0.0, 1.0);
    vec3 lamp = normalize(mix(vec3(0.5 * sin(0.4 * mt), 0.6, 0.65), 0.7 * up - fw + 0.4 * rt * sin(0.4 * mt), 0.8 * loose));
    float lit = max(dot(n, lamp), 0.0);
    vec3 refl = reflect(rd, n);
    float wide = foot / sqrt(max(ndv, 0.08));
    float hue = 0.10 + 0.025 * oRing + 0.04 * oKind + 0.10 * (cellId - 0.5) - 0.19 * oSide;
    float dark = 0.5 + 0.5 * oSide;
    // In every triangle, triangles turned inside triangles.
    vec3 b = oBar;
    float turn = 0.20 + 0.10 * sin(0.6 * mt + oRing), scale = 1.0, thin = 0.0, lev = 0.0;
    float det = pow(1.0 - turn, 3.0) + turn * turn * turn;
    float mn = min(oFar.x, min(oFar.y, oFar.z));
    float seam = line(oArm, 0.011 * oSize + 0.001, wide), crease = line(mn, 0.004 * oSize + 0.0006, wide);
    float unit = mn / max(min(b.x, min(b.y, b.z)), 1e-4);
    for (int i = 0; i < 6; i++) {
        float l1 = 1.0 - turn;
        vec3 c = vec3(l1 * l1 * b.x - l1 * turn * b.z + turn * turn * b.y, 0.0, 0.0);
        c.y = l1 * l1 * b.y - l1 * turn * b.x + turn * turn * b.z;
        c.z = l1 * l1 * b.z - l1 * turn * b.y + turn * turn * b.x;
        c /= det;
        float m = min(c.x, min(c.y, c.z));
        scale *= sqrt(1.0 - 3.0 * turn * l1);
        thin += line(abs(m) * unit * scale, 0.006 * oSize * scale + 0.0008, wide) * (1.0 - smoothstep(0.1, 0.5, wide / (unit * scale)));
        if (m < 0.0) break;
        b = c; lev += 1.0;
    }
    float ring = gRingOn * exp(-1.5 * sqr(length(p.xy - ro.xy - 2.0 * fw.xy) - gRing));
    float who = sndChroma(mod(floor(cellId * 12.0), 12.0)); who = who * who * gLive;
    vec3 base = ink(hue + 0.035 * lev * min(gFine, 1.8));
    vec3 c = base * (1.3 - 0.6 * k3) * (0.04 + 0.10 * loose + 0.5 * lit) * (0.35 + 0.25 * loose + 0.9 * dark) * mix(1.0, 0.6 + 0.4 * mod(lev, 2.0), min(gFine, 1.3));
    c += ink(hue + 0.12 * refl.z - 0.06) * pow(max(0.5 + 0.5 * dot(refl, lamp), 0.0), 5.0) * (0.3 + 1.6 * k3);
    c += vec3(1.0, 0.95, 0.85) * pow(max(dot(refl, lamp), 0.0), 40.0) * k3;
    c += ink(hue + 0.2) * pow(1.0 - ndv, 3.0) * 0.45;
    c += ink(hue + 0.36 * oSide) * thin * 0.35 * gFine * (0.4 + lit);
    c += mix(ink(0.92), vec3(1.0, 0.9, 0.7), 0.35) * seam * (0.8 + 0.8 * uFrontLayer + 0.5 * gHat + ring);
    c += ink(hue + 0.3) * crease * 0.35;
    c += base * (0.7 * who + 0.4 * ring) * (0.3 + 1.4 * k0);
    float fog = exp(-(0.010 + 0.006 * loose) * t * t);
    vec3 haze = mix(ink(0.30), ink(0.05), 0.5 + 0.5 * rd.z) * 0.16;
    vec3 col = mix(haze, c, hit ? fog : 0.0);
    if (!hit) col = haze * 0.7 + base * (0.07 + 0.16 * dark) * (1.0 + uBackLayer) + ink(hue + 0.36 * oSide) * (seam * 0.22 + crease * 0.08 + thin * 0.07);
    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    // A soft shoulder: light gathers and never clips.
    col = max(col, 0.0) * 1.35;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.25), 1.0);
}
