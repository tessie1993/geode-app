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
#define GLASS_ENVS (GLASS_ENV_BIT_FRACTAL)
//#include lib_glass

// Glass Prism: one beam goes into a prism made of prisms, and the song's spectrum comes out.
//
// FRACTAL FAMILY: the Sierpinski triangle, hinged. A cut glass triangle stands in the middle; on each of its sides sits
// the whole thing again at half the size, and so on inward to splinters. Every generation hangs on the one before by a
// hinge along the shared edge, one leaf forward and one back, so the flat gasket folds up like paper into a crown, a
// cup, a shut tetrahedron, or screws into three-armed spirals, and opens again, with no piece ever cut.
//
// A white beam enters from the side. What leaves is a fan of colour, and the fan is the music's spectrum, bass at one
// edge and treble at the other. Behind stands a wall of light folded by the same triangle, tile in tile, fans in every
// tile, growing for ever out of the point behind the stone; a basket of glass threads, every one straight, bends round it
// all as a hyperboloid. In the drop we are inside the prism: a three-sided shaft, and across it gate after gate, each a
// whole gasket whose petals fold open as we come.
//
// ---- audio ------------------------------------------------------------------
//
//   spectrum  the fan: each colour's reach and brightness is its own band
//   bass      how thick the stones are cut
//   kick      a ring runs out through the wall and swells the stones as it passes
//   snare     the hinges snap, every generation at once, and ease back
//   hats      the cut edges glint
//   notes     each thread of the basket is a note
//   mids      the spiral turn of the generations
//   pitch     where the beam comes in
//   build     a stage to a bar: the hinges fold it further, another fan opens, the eye moves in
//   drop      inside, down the shaft, a gate to every two beats
//   section   the way it is hinged, the colours, the side
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Snap           how far the hits move the hinges and swell the stones
//   TEXTURE  Splinters      from one great stone to prisms on prisms down to splinters
//   FLOW     Spiral         from strict triangles to three-armed whirls
//   TONE     Dispersion     from clear white glass to glass that burns in every colour
//   BUILD    Fold           from a flat window to a shut crown
//   SPACE    Way in         from a stone far off to close against it; in the drop, how wide the shaft opens
//
// Speed runs the clocks. Complexity (Morph) and Fractal add generations, Formula folds on, Warp and Turbulence bend the
// wall of light, Spawn doubles the threads, Front layer sizes the prism, Back layer the wall.
//
// Written from scratch; no code was taken from any published shader.

#define GR_TAU 6.2831853
#define GR_STEPS 72
#define GR_DEEP 6
#define GR_INKS 24
#define GR_WIDE 2.7
#define GR_GATE 2.7

vec3 gInk[GR_INKS];
vec2 gHinge[GR_DEEP];
vec2 gTurn[GR_DEEP];
float gDeep;
float gSize;      // how much of its place a stone fills
float gCut;       // how steep its faces are
float gBody;
float gInside;    // 0 before the prism .. 1 in it
float gFly;
float gWind;      // how the shaft winds
float gOpen;      // how far its gates fold open
float gBars;
float gBarR;
mat3 gPose;
vec2 gRing;
float gRun;
float gBend;
float gWall;
float gZoom;

// What map() was nearest to.
float gLvl;       // generation, 9 a bar
float gRidge;     // distance to its nearest cut edge
float gId;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** p folded into the sector of a triangle's upper corner. */
vec2 third(vec2 p) {
    p.x = abs(p.x);
    p -= 2.0 * max(dot(p, vec2(0.5, -0.8660254)), 0.0) * vec2(0.5, -0.8660254);
    p.x = abs(p.x);
    return p;
}

/** The plane tiled by mirrored triangles (corners at distance 1): where p lies in its own. */
vec2 tile(vec2 p) {
    const vec2 r = vec2(1.7320508, 3.0);
    vec2 a = mod(p, r) - 0.5 * r;
    vec2 b = mod(p - 0.5 * r, r) - 0.5 * r;
    a = dot(a, a) < dot(b, b) ? a : b;
    // Six triangles meet at a corner.
    a = abs(a);
    float k = a.x * 0.5 + a.y * 0.8660254;
    float q = a.x * 0.8660254 - a.y * 0.5;
    if (abs(q) > 0.57735 * k) { k = a.x; q = a.y; }
    return vec2(abs(q), 1.0 - k);
}

/** The prism of prisms, its outer triangle's corners at distance 1. from: the first generation that is there. */
float prism(vec3 p, int from, float open) {
    float d = 1e3;
    float s = 1.0;
    float nrm = 1.0 / sqrt(1.0 + gCut * gCut);
    for (int i = 0; i < GR_DEEP; i++) {
        float on = clamp(gDeep - float(i), 0.0, 1.0);
        if (on <= 0.0) break;
        if (i >= from) {
            // The stone: a triangle with three faces rising from its girdle on either side, and a table on top.
            float up = p.y;
            float si = 0.8660254 * abs(p.x) - 0.5 * p.y;
            float a = max(up, si);
            float z = abs(p.z);
            float r = 0.25 * gSize * (0.3 + 0.7 * on);
            float e = (a - r + z * gCut) * nrm;
            float tab = z - 0.62 * r / gCut;
            float f = max(e, tab) / s;
            if (f < d) {
                d = f;
                gLvl = float(i);
                gRidge = min(min(abs(e - tab), up > si ? up - si : min(si - up, abs(p.x) * 1.4)), z) / s;
            }
        }
        // On to the generation on its sides, one leaf folded forward and one back.
        p.xy = third(p.xy);
        if (from == 0) p.z = -abs(p.z);
        // The great stone bears branches on its corners as well, six in all.
        if (from == 0 && i == 0) p.xy -= 2.0 * max(dot(p.xy, vec2(0.8660254, -0.5)), 0.0) * vec2(0.8660254, -0.5);
        p.y -= 0.25;
        vec2 h = i == 0 && from > 0 ? vec2(cos(open), sin(open)) : gHinge[i];
        p.yz = vec2(p.y * h.x - p.z * h.y, p.y * h.y + p.z * h.x);
        p.y -= 0.25;
        p *= 2.0;
        s *= 2.0;
        p.xy = vec2(p.x * gTurn[i].x - p.y * gTurn[i].y, p.x * gTurn[i].y + p.y * gTurn[i].x);
    }
    return d * 0.92;
}

float map(vec3 p) {
    float d;
    if (gInside < 0.5) {
        d = prism(gPose * p / gBody, 0, 0.0) * gBody;
        // The basket: straight threads, the ruling of a hyperboloid.
        float w = GR_TAU / gBars;
        vec2 q = p.xy;
        float l2 = dot(q, q);
        // At height z the ruling has turned by atan(z tan / R); its radius grows with it.
        float R = 2.35;
        float lean = p.z * 0.9 / R;
        float r = R * sqrt(1.0 + lean * lean);
        float a = atan(q.y, q.x) - atan(lean) + 0.10 * gRun;
        float id = floor(a / w);
        a = (fract(a / w) - 0.5) * w;
        float l = sqrt(l2);
        float e = length(vec2((l - r) * 0.80, l * sin(a) * 0.74)) - gBarR;
        e *= 0.8;
        if (e < d) { d = e; gLvl = 9.0; gId = id; gRidge = 1.0; }
    } else {
        // A shaft of three sides that winds as it goes.
        p.xy = turn(gWind * p.z) * p.xy;
        float z = p.z + gFly;
        float k = floor(z / GR_GATE);
        // Near gates stand open, far ones are shut.
        // They fold away from the eye, and stay within their own stretch of the shaft.
        z -= k * GR_GATE;
        float open = -gOpen * smoothstep(4.0, 0.4, k * GR_GATE + 0.4 - gFly) - abs(gHinge[0].y) * 0.3;
        d = prism(vec3(p.xy, z - 0.4) / GR_WIDE, 1, open) * GR_WIDE;
        d = min(d, GR_GATE - z + 0.12);
        gId = k;
        // Its walls: panes with the pattern sunk in them.
        float e = GR_WIDE * 0.5 - max(-p.y, 0.8660254 * abs(p.x) + 0.5 * p.y);
        if (e < d) { d = e; gLvl = 8.0; gRidge = 1.0; }
        d *= 0.85;
    }
    return d;
}

/** The colours a prism sorts light into, s 0 red .. 1 violet, as the palette has them. */
vec3 rainbow(float s) {
    return ink(0.02 + 0.80 * s) * smoothstep(-0.02, 0.10, s) * smoothstep(1.02, 0.90, s);
}

/** The wall of light at g: triangles in triangles growing for ever out of the middle, a fan of colour in every one. */
vec3 wall(vec2 g, float px) {
    g += gBend * sin(1.1 * g.yx + vec2(gRun, 1.7 - 0.8 * gRun)) + 0.4 * gBend * sin(2.3 * g.yx + vec2(2.0, -gRun));
    float r = length(g);
    float w = (r - gRing.x) * 1.3;
    float wave = exp(-w * w) * gRing.y;
    float f_ = fract(gZoom);
    float first = floor(gZoom);
    float k = gWall * exp2(-f_) * (1.0 - 0.14 * wave);
    vec2 q = tile(turn(0.12 * gRun) * g * k);
    px *= k;
    vec3 c = vec3(0.0);
    float s = 1.0;
    float keep = 1.0;
    for (int i = 0; i < 5; i++) {
        float e = float(i) - f_;
        float on = smoothstep(-1.0, 0.2, e) * clamp(gDeep + 0.5 - e, 0.0, 1.0) * smoothstep(0.30, 0.08, px * s);
        float id = float(i) + first;
        // A fan of colour from the corner, combed fine.
        vec2 f = vec2(q.x, 1.0 - q.y);
        float a = atan(f.x, max(f.y, 1e-3)) / 0.5236;
        float comb = 0.5 + 0.5 * sin(a * 14.0 + 2.0 * gRun + id);
        float l = length(f);
        float at = 0.52 + 0.10 * id + 0.20 * a;
        vec3 fan = ink(at) * (exp(-1.6 * l) + 0.12) * (0.45 + 0.55 * comb);
        // The pane in the middle holds the light back, and its rim carries it.
        float t = max(q.y, 0.8660254 * abs(q.x) - 0.5 * q.y) - 0.25;
        float pane = smoothstep(px * s, -px * s, t);
        c += keep * on * fan * (0.30 + 0.9 * wave);
        c = mix(c, c * 0.25 + ink(0.40 + 0.07 * id) * (0.03 + 0.14 * smoothstep(-0.25, 0.0, t)), pane * on * keep);
        float line_ = smoothstep(1.6 * px * s + 0.010, 0.4 * px * s, abs(t));
        c += keep * on * line_ * ink(0.60 + 0.10 * id) * (0.32 + 0.6 * wave);
        keep *= 1.0 - 0.85 * pane * on;
        q = third(q);
        q.y -= 0.5;
        q *= 2.0;
        s *= 2.0;
    }
    return c;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float energy = clamp(uIntensity, 0.0, 2.0);
    float kick = clamp(sndShaped(SND_KICK_ENV), 0.0, 1.0) * min(energy, 1.4);
    float snare = clamp(sndShaped(SND_SNARE_ENV), 0.0, 1.0);
    float hat = clamp(sndShaped(SND_HAT_ENV), 0.0, 1.0);
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * energy;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_SECTION_BARS + phase;
    float climb = SND_CLIMB;
    float build = SND_IN_BUILD;
    float more = build * climb / (1.0 + 0.16 * climb);
    float drop = SND_IN_DROP;
    vec3 T = uSoundTimeSped;
    gRun = 0.35 * T.y;
    gInside = drop > 0.5 ? 1.0 : 0.0;
    gWind = 0.64 * k2 * k2;
    gOpen = k4 < 0.5 ? 0.3 + 1.9 * k4 : 0.95 + 0.6 * k4;

    float tone = 0.5 * (k3 - 0.5) + 0.17 * SND_SECTION_GLIDE + 0.06 * more + 0.20 * drop + 0.02 * SND_NOTE_TIME;
    float burn = mix(0.25, 1.0, min(2.0 * k3, 1.0));
    for (int i = 0; i < GR_INKS; i++) {
        vec3 c = clamp(pal(float(i) / float(GR_INKS) + tone), 0.0, 1.0);
        c = mix(c, c * c * (1.5 - 0.5 * c), 0.7 + 0.3 * k3) + 0.015;
        gInk[i] = mix(vec3(dot(c, vec3(0.35, 0.45, 0.2)) + 0.12), c, burn);
    }

    // ---- the hinges ----
    float form = 0.9 * SND_SECTION_GLIDE + 0.16 * T.x + 2.0 * clamp(uFormula, 0.0, 1.0) + 0.8 * uMorph;
    float fold_ = (0.06 + 1.10 * k4) * (0.52 + 0.36 * sin(form)) + 0.36 * more;
    fold_ += (0.10 + 0.75 * k0) * snare * 0.6;
    if (gInside > 0.5) fold_ = 0.75 * (0.4 + 1.2 * k4) * sin(0.5 * form + 1.5708 * floor(bars)) * smoothstep(0.0, 0.5, phase) + 0.35 * snare * k0;
    float whirl = 2.6 * max(k2 - 0.18, 0.0) * (0.45 * sin(0.21 * T.y + SND_SECTION_GLIDE) + 0.40 * mids + 0.42) + 0.30 * uWarp;
    for (int i = 0; i < GR_DEEP; i++) {
        float f = float(i);
        float h = fold_ * (i == 0 ? 1.0 : 0.50 + 0.30 * sin(1.7 * f + form) + 0.10 * more);
        gHinge[i] = vec2(cos(h), sin(h));
        float g = whirl * (0.45 + 0.35 * f);
        gTurn[i] = vec2(cos(g), sin(g));
    }
    gDeep = clamp(0.95 + 5.3 * k1 + 1.2 * uMorph + 1.2 * uFractal, 1.0, min(1.5 + uSteps / 20.0, float(GR_DEEP)));
    gSize = 1.06 + 0.10 * k0 * (bass - 0.4) + 0.10 * (1.0 - k1);
    gRing = vec2(6.0 * (1.0 - kick), k0 * 2.0 * smoothstep(0.02, 0.4, kick) * (0.3 + 0.7 * kick));
    gCut = mix(1.30, 0.62, clamp(0.30 + (0.15 + 0.7 * k0) * bass, 0.0, 1.0));
    gBend = 0.04 + 0.16 * k2 + 0.20 * (uWarp + uTurbulence);
    gWall = mix(0.42, 0.28, k5) / (1.0 + 0.5 * uBackLayer) * (1.0 + 0.15 * sin(0.17 * T.y));
    gBody = (2.15 + 0.14 * more + 0.05 * kick * k0) * (1.0 + 0.4 * uFrontLayer);
    gBars = uSpawn > 0.0 ? 36.0 : 18.0;
    gBarR = 0.016 + 0.010 * clamp(uSpawn, 0.0, 1.0);
    gFly = 2.0 * GR_GATE * bars + 0.2 * T.x;
    gZoom = 0.10 * T.x + 0.35 * climb + 0.5 * k5;

    // ---- the pose and the eye ----
    float narrow = smoothstep(0.45, 1.0, uSceneView.x);
    mat2 a1 = turn(0.38 * sin(0.23 * T.y) + 0.35 * more);
    mat2 a2 = turn(0.24 * sin(0.19 * T.x + 1.0) - 0.08 * more);
    mat2 a3 = turn(0.30 * T.x + 1.25 + 1.05 * SND_SECTION_GLIDE + 0.75 * more);
    gPose = mat3(a3[0][0], a3[0][1], 0.0, a3[1][0], a3[1][1], 0.0, 0.0, 0.0, 1.0)
          * mat3(1.0, 0.0, 0.0, 0.0, a2[0][0], a2[0][1], 0.0, a2[1][0], a2[1][1])
          * mat3(a1[0][0], 0.0, a1[0][1], 0.0, 1.0, 0.0, a1[1][0], 0.0, a1[1][1]);
    // The way it leans goes round, so no side of it is ever its top.
    mat2 a4 = turn(0.9 + 0.13 * T.y + 0.5 * more);
    gPose = gPose * mat3(a4[0][0], a4[0][1], 0.0, a4[1][0], a4[1][1], 0.0, 0.0, 0.0, 1.0);
    float yaw = 0.30 * sin(0.17 * T.y + 0.5) + 0.15 * more;
    float lift = 0.28 * sin(0.21 * T.x);
    float dist = (mix(6.2, 2.7, k5) + 0.5 * sin(0.27 * T.y) - 0.18 * more) * mix(1.42, 1.0, narrow) * (1.0 - 0.22 * uCamDolly);
    vec3 ro = dist * vec3(sin(yaw) * cos(lift), sin(lift), -cos(yaw) * cos(lift));
    vec3 ta = vec3(0.18 * sin(0.31 * T.y) * narrow, 0.0, 0.0);
    if (gInside > 0.5) {
        ro = vec3(0.22 * sin(0.33 * T.y), 0.18 * sin(0.41 * T.x), 0.0);
        ta = ro + vec3(0.25 * sin(0.27 * T.x), 0.20 * cos(0.31 * T.y), 1.6);
    }
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
    vec3 up = cross(fw, rt);
    uv = turn(gInside > 0.5 ? 0.16 * T.y : 0.10 * sin(0.3 * T.y)) * uv;
    // The drop goes in through its wall: the eye is drawn onto it, and falls out wide on the other side.
    float focal = gInside > 0.5 ? mix(0.92, 0.36, k5) * (1.0 + 6.0 * (1.0 - drop) * (1.0 - drop)) : 1.0 + 6.0 * drop * drop;
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, uCamFocal * focal)));
    ro += 0.12 * (uCamPos.x * rt + uCamPos.y * up) / (1.0 + length(uCamPos.xy));
    float px = 2.0 / (uResolution.y * max(uCamFocal * focal, 0.2));

    // ---- the march ----
    float t = 0.05;
    float end = 13.0;
    if (gInside < 0.5) {
        vec2 h = glassSphere(ro, rd, vec3(0.0), 4.2);
        t = max(h.x, 0.05);
        end = h.y;
    }
    bool hit = false;
    
    int most = int(clamp(uSteps * 0.85, 26.0, float(GR_STEPS)));
    for (int i = 0; i < GR_STEPS; i++) {
        if (i >= most || t > end) break;
        float d = map(ro + rd * t);
        if (d < px * t * 0.7 + 0.0004) { hit = true; break; }
        t += d;
    }
    vec3 p = ro + rd * t;
    vec3 n = vec3(0.0, 0.0, -1.0);
    vec3 d1 = rd;
    vec3 d2 = rd;
    float lvl = 0.0, ridge = 1.0, id = 0.0;
    if (hit) {
        lvl = gLvl; ridge = gRidge; id = gId;
        n = vec3(0.0);
        for (int i = min(int(uLife), 0); i < 4; i++) {
            vec3 o = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += o * map(p + o * (0.5 * px * t + 0.0006));
        }
        n = normalize(n);
        d1 = glassRefract(rd, n, 1.0 / glassIor(1.45));
        d2 = reflect(rd, n);
    }

    // ---- the wall, seen straight, bent, and mirrored ----
    vec3 seen[2];
    seen[1] = vec3(0.0);
    for (int i = 0; i < 2; i++) {
        if (i == 1 && !hit) break;
        vec3 d = i == 0 ? d1 : d2;
        vec2 g;
        float all;
        if (gInside < 0.5) {
            // It curves round behind, so no way out is dark.
            float z = 2.6 - p.z * float(hit);
            vec3 o = hit ? p : ro;
            vec3 q = o + d * ((i == 0 ? 2.6 - o.z : 3.0) / max(abs(d.z), 0.35));
            g = q.xy + (i == 1 ? 3.0 * n.xy : vec2(0.0));
            all = 6.0;
        } else {
            g = d.xy / max(abs(d.z), 0.12) * 2.2 + (hit ? 0.7 * p.xy : vec2(0.0));
            all = 3.0;
        }
        seen[i] = wall(g, px * all * (hit ? 5.0 : 1.0));
    }
    vec3 col = seen[0] * (hit ? 1.0 : mix(0.85, 1.2, gInside));

    float beamY = 0.35 * (clamp(SND_PITCH_HEIGHT, 0.0, 1.0) - 0.4);
    if (hit) {
        float ndv = max(-dot(n, rd), 0.0);
        float fr = glassFresnel(ndv, 1.6);
        vec3 lamp = normalize(vec3(-0.6, 0.75, -0.6));
        float dif = max(dot(n, lamp), 0.0);
        float wide = px * t;
        float w = (length(p.xy) - gRing.x) * 1.8;
        float wave = exp(-w * w) * gRing.y;
        vec3 white = vec3(1.0, 0.97, 0.92);
        float sp = max(dot(n, normalize(lamp - rd)), 0.0);
        if (lvl > 8.5) {
            // A thread, lit along its length by its note.
            float note = sndChroma(mod(id * 7.0, 12.0));
            vec3 c = ink(0.06 + 0.5 * abs(fract(id / 9.0) * 2.0 - 1.0));
            col = c * (0.30 + 0.6 * ndv + 1.5 * note * note + wave) + white * pow(sp, 40.0) * 0.8 + seen[1] * 0.3;
        } else if (lvl > 7.5) {
            // The shaft's own walls, unrolled.
            vec2 q = turn(gWind * p.z) * p.xy;
            float along = p.z + gFly;
            float side = -q.y > 0.8660254 * abs(q.x) + 0.5 * q.y ? 0.0 : sign(q.x);
            vec2 e = side == 0.0 ? vec2(1.0, 0.0) : vec2(-0.5 * side, 0.8660254);
            float u = dot(q, e);
            vec2 g = vec2(u, along) * 1.15;
            vec3 c = wall(g, wide * 1.6 / max(ndv, 0.15));
            float corner = GR_WIDE * 0.8660254 - abs(u);
            float band = min(sndSpectrum(0.04 + 0.88 * abs(u) / (GR_WIDE * 0.87)), 1.0);
            col = c * 1.7 + seen[1] * fr * 1.5;
            col += ink(0.10 + 0.08 * floor(along / GR_GATE)) * (1.1 * exp(-corner * 14.0) + 0.35 * exp(-corner * 2.5) * (0.4 + band)) ;
        } else {
            // Each face sorts the light by the way it leans.
            float s = 0.5 + 0.5 * dot(n, normalize(vec3(0.8, 0.5, 0.35)));
            float gate = gInside > 0.5 ? 0.17 * id : 0.0;
            vec3 fire = rainbow(clamp(0.06 + 0.88 * fract(0.7 * s + 0.31 * lvl + 0.12 * lvl * lvl * 0.5 + 0.10 * gRun + gate), 0.0, 1.0));
            fire *= 0.35 + 1.0 * fire;
            float step_ = exp2(lvl) / (gInside > 0.5 ? GR_WIDE : gBody);
            // Deep glass: dark in the heart, lit where the face catches, the wall bent through it.
            col = seen[0] * mix(1.6, 0.9, k3) * (0.25 + 0.75 * ndv);
            col = mix(col, fire * (0.05 + 1.05 * dif * dif + 0.30 * pow(1.0 - ndv, 2.0)), 0.40 + 0.30 * k3);
            col += seen[1] * (0.15 + 1.6 * fr);
            // Triangles in triangles, cut into every face.
            float c = abs(fract(ridge * step_ * 9.0 - 0.6 * gRun) - 0.5) * 2.0;
            col += fire * smoothstep(0.84, 0.99, c) * smoothstep(0.30, 0.06, wide * step_ * 9.0) * (0.22 + 0.6 * mids);
            float line_ = smoothstep(1.6 * wide + 0.005 / step_, 0.3 * wide, ridge);
            vec3 edge = mix(ink(0.10 + 0.14 * lvl + gate), white, 0.40);
            col += edge * line_ * (0.80 + 1.2 * hat);
            col += edge * 0.22 * exp(-ridge * step_ * 16.0);
            col += white * (pow(sp, 120.0) * 1.3 + pow(sp, 14.0) * 0.14) + fire * wave * 0.5;
        }
    }
    if (gInside > 0.5) {
        // The far end burns.
        float far_ = hit ? 1.0 - exp(-0.010 * t * t) : 1.0;
        float axis = length(ro.xy + rd.xy / max(rd.z, 0.1) * 9.0);
        col = mix(col, ink(0.05 + 0.03 * gFly) * 0.55 + vec3(1.0, 0.94, 0.84) * exp(-1.6 * axis * axis), far_);
    }

    // ---- the beam and the fan: light in the plane the prism stands in ----
    if (gInside < 0.5) {
        float tp = -ro.z / rd.z;
        float front = hit && t < tp ? 0.22 : 1.0;
        vec2 q = (ro + rd * tp).xy;
        // In from the left, straight, white.
        vec2 b = turn(0.22 + beamY) * (q - vec2(0.0, 0.0));
        float w = 0.020 + 0.018 * kick;
        float on = smoothstep(0.25, -0.35, b.x);
        float hum = b.y - 0.05 * sndWave(clamp(-b.x * 0.18, 0.0, 1.0)) * on;
        col += vec3(1.0, 0.98, 0.94) * on * front * (exp(-hum * hum / (w * w)) * 1.3 + 0.22 * exp(-abs(hum) * 7.0));
        // Out to the right, sorted; in a build, one more fan to a bar.
        int fans = 1 + int(min(more, 2.0) + 0.98);
        for (int i = 0; i < 3; i++) {
            if (i >= fans) break;
            float grown = i == 0 ? 1.0 : clamp(more - float(i) + 1.0, 0.0, 1.0);
            vec2 f = turn(-0.10 + beamY + 2.0944 * float(i)) * q;
            float r = length(f);
            float s = atan(f.y, f.x) / (0.80 + 0.35 * k3) + 0.5;
            if (s < 0.0 || s > 1.0 || f.x < 0.0) continue;
            float band = min(sndSpectrum(0.04 + 0.88 * s), 1.0);
            float reach = 0.9 + 4.5 * band;
            float ray = 0.55 + 0.45 * sin(s * 95.0 + 1.6 * gRun);
            float in_ = smoothstep(0.30, 1.0, r) * exp(-r / reach);
            col += rainbow(1.0 - s) * in_ * ray * (0.35 + 1.5 * band) * grown * front;
        }
    }
    col = max(col, 0.0) * 1.4;
    float m = max(max(col.r, col.g), col.b);
    col *= (1.0 - exp(-1.5 * m)) / max(m, 1e-3);
    // The glass itself goes by, dark, as the eye passes through it.
    float through = 9.0 * (drop - 0.5);
    col *= 1.0 - 0.75 * exp(-through * through);
    fragColor = vec4(grade(col), 1.0);
}
