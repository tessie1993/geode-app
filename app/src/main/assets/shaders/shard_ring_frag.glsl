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

// Shard Ring: closed chains of four-sided stones that turn inside out for ever, ring within ring within ring.
//
// Fractal family: kaleidocycles. An even number of tetrahedra, each hinged to the next along an edge, close to a ring that
// can turn through its own middle without end. All its hinges stand in planes through the axis, so one stone between two
// planes is the whole ring (cutRing finds it, exactly, for any moment of the turn; rgMap folds space onto it).
// Round the waist of every stone sits a smaller ring of the same make, and that turns too.
// A stone has four faces, each inlaid its own way: triangles in triangles, rays, waves of rings, a chequer. Each quarter
// turn brings up another, so the whole ring changes its picture four times before it comes home.
//
// Music: the rings turn a quarter on every half bar, with weight, the inner before the outer; the bass pushes them on; the
// kick is a front that runs outward from ring to ring and over the wall; the snare parts the stones at their hinges; the
// mids tilt ring against ring like a gimbal; hats glint on the edges; each stone has its note. Verse: one great ring and the
// ones within it. Each bar of the build one more quarter is wound up in all of them, and they stand closer. Drop: the winding
// lets go, the rings line up one behind another and we fall through their open hearts.
//
// Morph makes the stones needles or blocks, Formula twists each ring against the next, Warp and Turbulence bend the wall,
// Spawn widens the small rings, Fractal cuts the inlay finer, Front layer the stones' girth, Back layer the wall's light, Soft
// shadows the dark where stones meet, Escape colour how far the wall's colours part.
// The knobs: 0 PULSE how hard the music turns them; 1 TEXTURE plain faces to inlay and small rings; 2 FLOW how freely they
// tilt; 3 TONE the hues, and enamel to mirror; 4 BUILD how thick the stones are; 5 SPACE how near we are.
//
// Cost: one march, one call of the map, normals in the same loop. Own code.

#define RG_TAU 6.2831853
#define RG_STEPS 76
#define RG_INKS 12
#define RG_RINGS 5

vec3 gInk[RG_INKS];
vec4 gHue;                 // stones, small rings and hinges, the wall, the light within
// The rings, and last the small one that all stones wear.
vec3 gX[RG_RINGS + 1];     // the stone's own frame: along it, and its two hinges
vec3 gY[RG_RINGS + 1];
vec3 gZ[RG_RINGS + 1];
vec3 gMid[RG_RINGS + 1];
vec4 gCut[RG_RINGS + 1];   // half its length, half a hinge, the sector's angle, the spin
vec4 gPut[RG_RINGS];       // where the ring stands, and its size
mat3 gTilt[RG_RINGS];
float gName[RG_RINGS];
float gPart;
float gCollar;
float gRingAt, gRingOn;
float gSway;
float gWarpBy;
float gPx;
vec3 gEye;

// What the map last found.
float gKind;               // 0 a stone, 1 a stone of a small ring, 2 a hinge
vec3 gAt;                  // where in the stone, of its half length and half hinge
float gFace;
float gRing_;
float gSector;

mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
mat3 euler(vec3 a) {
    vec3 c = cos(a), s = sin(a);
    return mat3(c.y * c.z, c.y * s.z, -s.y,
                s.x * s.y * c.z - c.x * s.z, s.x * s.y * s.z + c.x * c.z, s.x * c.y,
                c.x * s.y * c.z + s.x * s.z, c.x * s.y * s.z - s.x * c.z, c.x * c.y);
}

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

/** The one stone that is the ring: `many` stones round, turned `a` of the way through itself, `fat` thick, `spin` round. */
void cutRing(int m, float many, float a, float fat, float spin) {
    float be = RG_TAU / many, cb = cos(be), sb = sin(be);
    float len = 2.0 * tan(0.5 * be);
    float ca = cos(a), sa = sin(a);
    // The far hinge stands square to the near one: that is all it takes.
    vec2 cs = normalize(vec2(sa, -cb * ca));
    vec3 u = vec3(ca, 0.0, sa), v = vec3(cs.x * cb, cs.x * sb, cs.y);
    vec3 x = cross(u, v);
    float r1 = len * x.y / sb, r0 = r1 * cb - len * x.x;
    vec3 m0 = vec3(r0, 0.0, -0.5 * len * x.z);
    // It may stand the wrong way out; then the other way round is the ring.
    float s = r0 + r1 < 0.0 ? -1.0 : 1.0;
    gX[m] = x * s;
    gY[m] = u;
    gZ[m] = v;
    gMid[m] = vec3(m0.xy * s, m0.z * s) + 0.5 * len * x * s;
    gCut[m] = vec4(0.5 * len, fat * len, be, spin);
}

/** Space folded onto the one stone: where we are in its own frame, and which it was. */
vec4 ontoStone(vec3 q, int m) {
    float be = gCut[m].z;
    float th = atan(q.y, q.x) + gCut[m].w;
    float sector = floor(th / be);
    float f = th - sector * be;
    if (mod(sector, 2.0) > 0.5) f = be - f;
    float r = length(q.xy);
    vec3 v = vec3(r * cos(f), r * sin(f), q.z) - gMid[m];
    return vec4(dot(v, gX[m]), dot(v, gY[m]), dot(v, gZ[m]), sector);
}

float rgMap(vec3 p) {
    float best = 1e3;
    for (int i = 0; i < RG_RINGS; i++) {
        float size = gPut[i].w;
        if (size < 0.01) continue;
        vec3 q = (p - gPut[i].xyz) * gTilt[i] / size;
        float l = gCut[i].x, h = gCut[i].y;
        float bound = length(vec2(length(q.xy) - 1.0, q.z)) - (h + 0.25 * l + 0.02);
        if (bound * size > best) continue;
        if (bound > 0.25) { best = min(best, bound * size); continue; }
        vec4 v = ontoStone(q, i);
        float g = 0.5 * h / l, half_ = 0.5 * h - gPart * h, norm = inversesqrt(1.0 + g * g);
        float a = abs(v.y) + g * v.x - half_, b = abs(v.z) - g * v.x - half_;
        float d = max(a, b) * norm * size;
        if (d < best) {
            best = d; gKind = 0.0; gRing_ = float(i); gSector = v.w;
            gAt = vec3(v.x / l, v.yz / h);
            gFace = a > b ? (v.y > 0.0 ? 0.0 : 1.0) : (v.z > 0.0 ? 2.0 : 3.0);
        }
        // The hinges, one at each end, across one another.
        vec3 e = vec3(abs(v.x) - l, v.x < 0.0 ? v.yz : v.zy);
        float pin = length(vec3(e.x, max(abs(e.y) - h, 0.0), e.z)) - 0.035 * l * 2.0;
        pin *= size;
        if (pin < best) { best = pin; gKind = 2.0; gRing_ = float(i); gSector = v.w; gAt = vec3(0.0, e.y / h, 0.0); }
        // And round its waist the small ring.
        float s2 = gCollar * h;
        if (s2 > 0.01) {
            vec3 k = vec3(v.y, v.z, v.x) / s2;
            float near_ = length(vec2(length(k.xy) - 1.0, k.z)) - 0.42;
            if (near_ > 0.25) best = min(best, max(near_ * s2 * size, 0.0) + 0.0);
            else {
                vec4 w = ontoStone(k, RG_RINGS);
                float l2 = gCut[RG_RINGS].x, h2 = gCut[RG_RINGS].y, g2 = 0.5 * h2 / l2;
                float a2 = abs(w.y) + g2 * w.x - 0.46 * h2, b2 = abs(w.z) - g2 * w.x - 0.46 * h2;
                float d2 = max(a2, b2) * inversesqrt(1.0 + g2 * g2) * s2 * size;
                if (d2 < best) {
                    best = d2; gKind = 1.0; gRing_ = float(i); gSector = w.w;
                    gAt = vec3(w.x / l2, w.yz / h2);
                    gFace = a2 > b2 ? (w.y > 0.0 ? 0.0 : 1.0) : (w.z > 0.0 ? 2.0 : 3.0);
                }
            }
        }
    }
    return max(best, 0.18 - length(p - gEye));
}

/** A face's inlay at its three heights f: x how deep in the pattern, y how near a line. Four kinds, one to a face. */
vec2 inlay(vec3 f, float face, float w, float many) {
    vec2 r = vec2(0.0);
    if (face < 0.5 || face > 2.5) {
        float amp = 0.55;
        for (int i = 0; i < 4; i++) {
            float on = clamp(many - float(i), 0.0, 1.0);
            vec3 t = 2.0 * f;
            vec3 big = step(vec3(1.0), t);
            float mid = 1.0 - max(big.x, max(big.y, big.z));
            f = mix(t - big, 1.0 - t, mid);
            w *= 2.0;
            float e = min(f.x, min(f.y, f.z));
            // The fourth face keeps corners where the first keeps middles.
            r.x += on * amp * (face < 0.5 ? mid : big.x);
            r.y += on * amp * (1.0 - smoothstep(0.008, 0.035 + 2.0 * w, e)) * smoothstep(0.5, 0.1, w);
            amp *= 0.62;
        }
        return r;
    }
    if (face < 1.5) {
        // Rays from the corners, crossing.
        vec3 a = abs(fract(vec3(f.x / (f.x + f.y), f.y / (f.y + f.z), f.z / (f.z + f.x)) * (2.0 + floor(many))) - 0.5);
        float m = min(a.x, min(a.y, a.z));
        r.x = step(0.25, a.x) * 0.4 + step(0.25, a.y) * 0.3 + step(0.25, a.z) * 0.3;
        r.y = (1.0 - smoothstep(0.015, 0.05 + 6.0 * w, m)) * smoothstep(0.12, 0.03, w);
        return r;
    }
    // Rings round each corner, one through another.
    vec3 c = sqrt(max(vec3(dot(f.yz, f.yz) + f.y * f.z, dot(f.zx, f.zx) + f.z * f.x, dot(f.xy, f.xy) + f.x * f.y), 0.0));
    vec3 a = abs(fract(c * (2.0 + many)) - 0.5);
    float m = min(a.x, min(a.y, a.z));
    r.x = fract(0.5 * (floor(c.x * (2.0 + many)) + floor(c.y * (2.0 + many)) + floor(c.z * (2.0 + many)))) * 1.4 + 0.2 * a.x;
    r.y = (1.0 - smoothstep(0.03, 0.09 + 9.0 * w, m)) * smoothstep(0.10, 0.03, w);
    return r;
}

float frontOf(float r) { float x = r - gRingAt; return gRingOn * exp(-2.0 * x * x); }

/** The wall: a net of triangles that turn over, each about its own side, on a spiral toward the light. */
vec3 wall(vec3 d, float blur) {
    d = growBackdrop(d, 0.12);
    d += gWarpBy * sin(2.7 * d.yzx + vec3(0.0, 2.0, 4.0) + gSway);
    float r = length(d.xy) + 1e-4;
    float lr = log(r / (1.03 * length(d) + d.z));
    float th = atan(d.y, d.x) / RG_TAU;
    vec2 g = vec2(6.0 * th + 0.5 * lr, 6.0 / RG_TAU * 1.1547 * lr - 0.16 * gSway);
    g.x -= 0.5 * g.y;
    vec3 col = vec3(0.0);
    float amp = 1.0;
    for (int i = 0; i < 2; i++) {
        vec2 f = fract(g), id = floor(g);
        float up = 0.0;
        if (f.x + f.y > 1.0) { f = 1.0 - f; up = 1.0; }
        vec3 b = vec3(f, 1.0 - f.x - f.y);
        // It turns over about the side its number names.
        float seed = fract(0.618 * mod(id.x, 6.0) + 0.371 * mod(id.y, 12.0) + 0.5 * up);
        float over = cos(0.8 * gSway + RG_TAU * seed + 1.5 * lr);
        float high = seed < 0.33 ? b.x : (seed < 0.67 ? b.y : b.z);
        float shown = high / max(abs(over), 0.02);
        float in_ = smoothstep(1.0, 0.985 - blur, shown + (1.0 - high) * 0.0) * smoothstep(0.0, 0.01 + blur, min(b.x, min(b.y, b.z)) - 0.02);
        vec2 pat = inlay(clamp(b, 0.001, 1.0), over > 0.0 ? 0.0 : 3.0, blur + 0.004, 2.0 + 2.0 * uKnob[1]);
        float line = 1.0 - smoothstep(0.0, 0.03 + blur, min(b.x, min(b.y, b.z)));
        vec3 own = ink(gHue.z + (0.05 + 0.10 * uEscapeColor) * (over > 0.0 ? 1.0 : -1.0) + 0.06 * seed);
        float lit = 0.15 + 0.85 * abs(over);
        col += amp * own * (in_ * lit * (0.10 + 0.42 * pat.x + 0.30 * pat.y) + 0.30 * line);
        // The same net again, finer, behind it.
        g = mat2(1.0, 2.0, -2.0, 3.0) * g * 0.7071 + 0.37;
        g = vec2(12.0 * th - 0.8 * lr, 12.0 / RG_TAU * 1.1547 * lr + 0.10 * gSway);
        g.x -= 0.5 * g.y;
        amp = 0.42 * (1.0 - in_);
    }
    float ring = frontOf(lr + 3.0);
    col *= 1.0 + 1.6 * ring;
    float ahead = exp(-1.2 * max(lr + 2.3, 0.0));
    col += ink(gHue.w) * (0.55 * smoothstep(0.3, 1.0, ahead) + 0.12 * ahead);
    return col * (1.0 + 0.9 * uBackLayer) * 0.75;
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
    float bar = mod(SND_BAR_COUNT, 512.0) + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float swing = floor(bar) + smoothstep(0.0, 1.0, fract(bar));
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;
    float stage = smoothstep(0.0, 4.0, climb);

    for (int i = 0; i < RG_INKS; i++) {
        float t = float(i) / float(RG_INKS);
        vec3 c = 0.5 + 0.5 * cos(RG_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.3, 0.7), t);
    }
    float tone = 0.9 * (k3 - 0.5) + 0.21 * SND_SECTION_GLIDE + 0.012 * clock.y + 0.05 * SND_CHORD_HUE;
    gHue = tone + vec4(0.72, 0.95, 0.30, 0.88) + 0.04 * climb * (1.0 - drop) * vec4(1.0, 1.0, -1.0, 1.0) + drop * vec4(0.55, 0.35, 0.55, 0.40);

    // How the rings follow on one another: they grow out of the middle, and on the drop they stand in a line.
    float flow = 0.16 * clock.x + 0.05 * clock.y + 0.10 * swing;
    float whole = floor(flow), part = flow - whole;
    float fat = clamp(0.50 + 0.60 * (k4 - 0.5) + 0.05 * push * (bass - 0.6) + 0.22 * uMorph * sin(0.7 * clock.y) , 0.16, 0.72) * (1.0 + 0.3 * uFrontLayer);
    float gap = mix(0.50, 0.60, stage);
    for (int i = 0; i < RG_RINGS; i++) {
        float k = float(i) + part;             // 0 the newest and smallest
        float name = mod(whole - float(i) + 512.0, 512.0);
        gName[i] = name;
        float which = mod(name, 3.0);
        float many = which < 0.5 ? 8.0 : (which < 1.5 ? 12.0 : 10.0);
        // A quarter turn on every half bar; the outer rings come after the inner.
        float at = 2.0 * bar - 0.22 * float(RG_RINGS - 1 - i);
        float turn_ = 0.25 * RG_TAU * (floor(at) + smoothstep(0.0, 0.85, fract(at)) + 0.10 * sin(RG_TAU * 0.5 * fract(at)) * fract(at));
        turn_ = turn_ * (mod(name, 2.0) < 0.5 ? 1.0 : -1.0) * 0.5 + 0.25 * RG_TAU * climb + 0.9 * name + 0.5 * uFormula * float(i) + 0.35 * push * (bass - 0.6);
        // The largest thins to nothing before it reaches us.
        float gone = mix(smoothstep(float(RG_RINGS) - 1.75, float(RG_RINGS) - 1.05, k), smoothstep(float(RG_RINGS) - 0.25, float(RG_RINGS) - 0.02, k), drop);
        float size = 1.72 * pow(gap, float(RG_RINGS) - 2.05 - k) * smoothstep(0.0, 0.8, k);
        size = mix(size * step(k, float(RG_RINGS) - 0.9), 1.45, drop);
        float line_ = (float(RG_RINGS) - 0.35 - k) * 1.55;
        gPut[i] = vec4(0.0, 0.0, 0.0, size);
        gPut[i].z = drop * line_;
        gPut[i].xy = drop * 0.35 * vec2(sin(0.35 * line_ + 0.7 * clock.y), cos(0.3 * line_ + 0.6 * clock.y));
        cutRing(i, many, turn_, fat * (1.0 - 0.96 * gone), 0.25 * clock.y * (mod(name, 2.0) < 0.5 ? 1.0 : -1.0) + name);
        float lean = (0.18 + 0.9 * k2 * (0.35 + 0.5 * mids)) * (1.0 - 0.65 * drop);
        gTilt[i] = euler(lean * vec3(sin(0.7 * clock.y - 0.8 * float(i)), cos(0.6 * clock.y - 0.8 * float(i) + 1.0), 0.0));
    }
    cutRing(RG_RINGS, 8.0, 1.1 * clock.y + 1.2 * push * snare, 0.44, 0.3 * clock.y);
    gCollar = mix(0.0, 0.74, smoothstep(0.1, 0.5, k1)) * (0.75 + 0.25 * stage + 0.2 * uSpawn);
    gPart = 0.03 + 0.09 * push * snare;
    gRingAt = 4.6 * (1.0 - sqrt(kick));
    gRingOn = push * smoothstep(0.03, 0.35, kick);
    gSway = 0.55 * clock.y;
    gWarpBy = 0.05 + 0.10 * k2 + 0.25 * clamp(uWarp, 0.0, 1.0) + 0.2 * neonChaos();

    // The eye goes round the great ring, now over it, now low across it; on the drop it is on the axis.
    float a = 0.30 * clock.y + 0.5, high = 0.95 + 0.38 * sin(0.7854 * swing + 0.6);
    float away = 3.55 * exp2(0.9 - 1.8 * k5) * mix(1.4, 1.0, smoothstep(0.42, 1.0, uSceneView.x));
    vec3 ro = away * vec3(cos(a) * cos(high), sin(a) * cos(high), -sin(high));
    ro = mix(ro, vec3(0.18 * sin(0.6 * clock.y), 0.18 * cos(0.5 * clock.y), 0.0), smoothstep(0.0, 1.0, drop));
    vec3 to = mix(vec3(0.25 * sin(0.5236 * swing), 0.20 * cos(0.7854 * swing), 0.0), vec3(0.3 * sin(0.7 * clock.y), 0.3 * cos(0.6 * clock.y), 3.0), smoothstep(0.0, 1.0, drop));
    vec3 fw = normalize(to - ro);
    float bank = 0.35 * sin(0.3927 * swing);
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.12), fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(1.0, 0.55, drop) * (1.0 + 0.15 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    gEye = ro;
    gPx = 2.0 / (uResolution.y * max(focal, 0.2));

    float reach = 13.0;
    int most = int(clamp(uSteps * 0.8, 36.0, float(RG_STEPS)));
    float t = 0.15, used = 0.0;
    int tap = -1;
    vec3 n = vec3(0.0), p = ro, at = vec3(0.0);
    float kind = 0.0, face = 0.0, ringI = 0.0, sector = 0.0, eps = 0.001;
    for (int i = 0; i < RG_STEPS + 4; i++) {
        vec3 o = tap < 0 ? vec3(0.0) : (tap == 0 ? vec3(1.0, -1.0, -1.0) : (tap == 1 ? vec3(-1.0, -1.0, 1.0) : (tap == 2 ? vec3(-1.0, 1.0, -1.0) : vec3(1.0))));
        float d = rgMap((tap < 0 ? ro + rd * t : p) + o * eps);
        if (tap >= 0) {
            n += o * d;
            if (++tap > 3) break;
            continue;
        }
        if (d < gPx * t * 0.8 + 0.0005) {
            p = ro + rd * t;
            kind = gKind; face = gFace; ringI = gRing_; sector = gSector; at = gAt;
            eps = 0.5 * gPx * t + 0.0005;
            tap = 0;
            continue;
        }
        used += 1.0;
        t += d * 0.9;
        if (t > reach || i >= most) break;
    }

    bool hit = tap > 0;
    vec3 look = rd;
    if (hit) {
        n = unitOr(n, -rd);
        look = reflect(rd, n);
    }
    // The wall is hung square to our way, whichever way that is.
    vec3 back = wall(vec3(dot(look, rt), dot(look, up), hit ? abs(dot(look, fw)) : dot(look, fw)), hit ? 0.10 : 0.006);
    vec3 col = back;
    if (hit) {
        int ri = int(ringI);
        float name = gName[ri];
        float size = gPut[ri].w;
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        float ring = mix(frontOf(size * 1.5), frontOf(0.6 * t), drop);
        float note = sndChroma(mod(sector * 7.0 + 3.0 * name, 12.0));
        note *= note * here;
        vec3 L = normalize(up * 0.8 + rt * 0.45 - fw * 0.55);
        float dif = 0.5 + 0.5 * dot(n, L);
        float fr = 0.05 + 0.95 * pow(1.0 - ndv, 4.0);
        float sp = max(dot(look, L), 0.0);
        float mirror = mix(0.4, 1.8, k3);
        if (kind > 1.5) {
            col = mix(ink(gHue.y), vec3(1.0), 0.2) * (0.2 + 0.9 * dif * dif + 1.2 * ring + 0.3 * step(0.5, fract(6.0 * at.y))) + back * 0.5;
        } else {
            // The face's three heights.
            bool first = face < 1.5;
            float top = first ? 0.5 - 0.5 * at.x : 0.5 + 0.5 * at.x;
            float side = first ? at.z : at.y;
            vec3 f = clamp(vec3(top, 0.5 * (1.0 - top) + 0.5 * side, 0.5 * (1.0 - top) - 0.5 * side), 0.0, 1.0);
            float w = gPx * t / (size * gCut[ri].y * (kind < 0.5 ? 1.0 : 0.33));
            float rim = min(f.x, min(f.y, f.z));
            float hue = (kind < 0.5 ? gHue.x : gHue.y) + 0.085 * face + 0.07 * mod(name, 3.0);
            vec2 pat = kind < 0.5 ? inlay(max(f, 0.001), face, w, 1.4 + 3.6 * k1 + uFractal) * smoothstep(0.0, 0.5, k1) : vec2(0.3, 0.0);
            vec3 base = ink(hue), alt = ink(hue + 0.17);
            float bed = 0.18 + 0.82 * dif * dif;
            col = mix(base * 0.42, alt * 1.05, clamp(pat.x, 0.0, 1.0)) * bed;
            col += mix(alt, vec3(1.0), 0.25) * pat.y * (0.30 + 0.35 * dif + 0.6 * hat);
            float line = 1.0 - smoothstep(0.015, 0.04 + 1.5 * w, rim);
            col = mix(col, mix(ink(gHue.w), vec3(1.0), 0.3) * (0.45 + 0.6 * dif + 0.7 * hat + ring), 0.85 * line);
            col += alt * (0.9 * note + 0.9 * ring) * (0.35 + 0.65 * pat.x);
            col += back * (0.30 + 2.0 * fr) * mirror * (1.0 - 0.6 * pat.y);
        }
        col += vec3(1.0, 0.96, 0.9) * (0.35 * pow(sp, 16.0) + (0.5 + hat) * pow(sp, 70.0));
        col *= mix(1.0, exp(-0.014 * used), clamp(1.4 * uShadow, 0.0, 1.0));
        col = mix(back, col, exp(-0.012 * t * t * mix(0.4, 1.6, drop)));
    }
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    fragColor = vec4(neonFinish(col, 1.25), 1.0);
}
