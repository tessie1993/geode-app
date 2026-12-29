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

// Menger Core: the sponge of holes, never seen as cubes: it is only ever cut across, where every hole is a star.
//
// Fractal family: the Menger sponge cut square to its body diagonal: six-pointed stars ringed by smaller stars, and those
// by smaller. Move the cut a little and every star opens into a triangle, three blades, three kites, and closes to a star.
//
// Five thin sheets are cut out of one endless sponge, storey behind storey, so you look through the stars of each into the
// lit stars of the next, down to a wall of flowing marble. Each sheet is cut at its own depth and the cuts travel, a
// little later in every sheet, so stars bloom and split from front to back. The stone keeps falling into its own middle:
// as large stars grow a finer size opens between them, without end.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       opens every bore and raises the light that stands in the stars
//   kick       a swell of light runs out from the middle through all the sheets
//   snare      sizes of star turn against each other
//   spectrum   lights the rims: lows the great stars, highs the smallest
//   hats       glint on all rims
//   mids       twist
//   build      a stage a bar: the flat sheets bend into a bowl round us, draw apart, twist and close in, so that star
//              stands inside star towards one middle
//   drop       the bowl folds along eight facets, and the stars swell into blossoms that open outward from the middle
//   section    other colours, the stone turned
//
// ---- the six knobs ----------------------------------------------------------
//
//   0 PULSE    Travel        a still cut .. a cut that swings through all its shapes, and harder kicks
//   1 TEXTURE  Stars in stars   great plain stars .. five sizes and fine inlay
//   2 FLOW     Twist         the sizes turned one way .. all in line .. turned the other
//   3 TONE     Colour        turns all the hues
//   4 BUILD    Openness      solid lacquer with small stars .. a thin scaffold
//   5 SPACE    Depth         sheets close together and near .. far apart and wide
//
// Complexity (Morph) rounds the stars into petals, Warp and Turbulence buckle the sheets, Fractal adds a size of star,
// Spawn opens the front sheet wider, Front layer thickens the sheets, Back layer sets the marble farther off.
//
// Written from scratch from the well-known section of the sponge; no code was taken from any published shader.

#define MC_TAU 6.2831853
#define MC_STEPS 88
#define MC_LEVELS 5
#define MC_SHELLS 5.0

vec3 gInk[12];
mat3 gLat[MC_LEVELS];   // each size of hole: the turn and the scale that carry the world to its cells
float gCell[MC_LEVELS]; // half a cell of it
float gWide[MC_LEVELS]; // half a hole of it, in cells
float gRound;           // square bores .. round ones: straight stars .. blossoms
float gR0;              // the innermost sheet's radius
float gGap;             // from sheet to sheet
float gThick;
float gFar;
vec4 gSwell;            // how the sheets are bent: height and three phases
float gRing;            // the kick's ring: how far it has run from the pole, how strong
float gRingK;
float gTime;
// what mcMap() met
float gPart;            // 0 a sheet, 2 the last wall
float gRim;             // the same in widths of that bore's own rim
float gLevel;
float gBands;            // how many bands from star to star
mat3 gFacet;             // the frame of the eight facets the sheets fold into at the drop
float gFold;
float gBloom;           // how far the blooming has run out from the pole, its ripple, and how much of it there is
float gBloomAt;
float gBlooms;
float gFront;           // how much wider the front sheet stands open
vec4 gLay[5];            // how each sheet lies in the stone: along its face, and how deep the cut goes
float gBig;              // how far from the nearest great star
float gSheet;           // which sheet, and how deep in it
float gDeep;

vec3 mcInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** The sponge: how far to its stone (below 0 inside it). */
float mcSponge(vec3 p, float fine, float open_) {
    float d = -9.0;
    float rim = 9.0;
    float big = -9.0;
    gLevel = 0.0;
    for (int i = 0; i < MC_LEVELS; i++) {
        float seen = clamp(gCell[i] / (fine * 9.0) - 1.0, 0.0, 1.0);
        if (seen <= 0.0) break;
        vec3 a = abs(mod(gLat[i] * p + 1.0, 2.0) - 1.0);
        float lo = min(a.x, min(a.y, a.z));
        float hi = max(a.x, max(a.y, a.z));
        float mid = a.x + a.y + a.z - lo - hi;
        float e = (gWide[i] * open_ * seen - 0.4 * (1.0 - seen) - mix(mid, 0.92 * sqrt(mid * mid + lo * lo), gRound)) * gCell[i];
        // A clear, straight frame stays round every larger star: no smaller one cuts into it.
        if (i > 0) e = min(e, -d - 0.16 * gCell[i] - 0.02);
        if (i < 2) big = max(big, e);
        d = max(d, e);
        e = -e / (min(0.045 * gCell[i], 0.055) + 1.5 * fine);
        if (e < rim) { rim = e; gLevel = float(i); }
    }

    gRim = rim;
    gBig = -big;
    return d;
}

float mcMap(vec3 p, float px) {
    float r = length(p);
    vec3 u = p / max(r, 1e-3);
    // The sheets are cut curved: a slow swell, and the kick's ring running out from the pole.
    float away = acos(clamp(u.z, -1.0, 1.0));
    float on_ = (away * gR0 - gRing) * 1.5;
    float bump = gSwell.x * (sin(3.1 * u.x + gSwell.y) * sin(2.7 * u.y + gSwell.z) + 0.5 * sin(5.3 * u.y - 4.1 * u.x + gSwell.w));
    bump += gRingK * exp(-on_ * on_);
    vec3 f = abs(gFacet * p);
    float h = mix(r, 0.57735 * (f.x + f.y + f.z), gFold) + bump - gR0;
    float k = clamp(floor(h / gGap + 0.5), 0.0, MC_SHELLS - 1.0);
    float sheet = h - k * gGap;
    float shell = abs(sheet) - gThick;
    // The front sheet is cut widest, so the storeys behind stand open; at the drop the stars bloom outward from the middle.
    float open_ = (1.14 - 0.05 * k + gFront * step(k, 0.5)) * mix(1.0, 0.45 + 0.75 * smoothstep(-0.5, 0.5, gBloom - away) + 0.16 * sin(3.0 * away - gBloomAt - 0.5 * k), gBlooms);
    float best = gFar - r;
    gPart = 2.0;
    if (shell > 0.35 || shell > best) return min(best, max(shell, 0.05)) * 0.82;
    vec4 lay = gLay[int(k)];
    float s = mcSponge(p * lay.w + lay.xyz, px, open_);
    // Rounded where the cut meets the bore.
    float m = max(0.022 - abs(shell - s), 0.0) / 0.022;
    float d = max(shell, s) + m * m * 0.0055;
    if (d < best) { best = d; gPart = 0.0; gSheet = k; gDeep = sheet; }
    return best * 0.82;
}

/** The one flowing field: marbled, warp fed by warp. x its bands, y a slow value. */
vec3 mcFlow(vec3 w, float rough) {
    for (int i = 0; i < 3; i++) w += 0.55 * sin(w.yzx * (1.4 + 0.45 * float(i)) + vec3(0.0, 1.9, 4.0) + (i == 1 ? -0.13 : 0.17) * gTime);
    float v = 1.0 * w.x + 0.8 * w.y - 0.7 * w.z;
    float e = 0.5 + 0.5 * sin(MC_TAU * v);
    vec3 c = mcInk(0.50 + 0.10 * v) * (0.05 + 0.40 * e * e);
    return c + mcInk(0.12 + 0.10 * v) * 0.45 * smoothstep(0.86, 1.0, e) * (1.0 - rough);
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
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float c1 = clamp(climb, 0.0, 1.0), c2 = clamp(climb - 1.0, 0.0, 1.0), c3 = clamp(climb - 2.0, 0.0, 1.0), c4 = clamp(climb - 3.0, 0.0, 1.0);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pulse = 2.0 * k0;
    gTime = clock.x + 0.6 * clock.y;

    float tone = 0.8 * (k3 - 0.5) + 0.92 + 0.12 * cos(0.5 + 2.4 * sect + 0.42 * climb + 0.035 * clock.y + 0.5 * SND_CHORD_HUE);
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.05 + 0.10 * sin(MC_TAU * x) + 0.42 * smoothstep(0.30, 0.45, x) * smoothstep(0.82, 0.66, x);
        vec3 c = 0.5 + 0.5 * cos(MC_TAU * (vec3(0.0, 0.32, 0.65) + t));
        c = neonPal(mix(c, c * c * 1.35, 0.65), t);
        gInk[i] = mix(vec3(dot(c, vec3(0.3, 0.5, 0.2))), c, 0.86);
    }

    // The stone. The world is always falling into its own middle: a size of bore closes as a finer one opens.
    float fall = 0.03 * clock.x + 0.02 * clock.y + 0.03 * bars + 0.6 * drop;
    float fr = fract(fall);
    float bowl = max(smoothstep(0.0, 1.0, 0.5 * (c1 + c2)), 0.0) * (1.0 - drop);
    vec3 n = vec3(0.57735);
    vec3 e1 = normalize(vec3(1.0, -1.0, 0.0));
    vec3 e2 = cross(n, e1);
    float ta = 0.07 * sin(0.21 * clock.x + 0.7), tb = 0.06 * sin(0.17 * clock.x + 0.13 * clock.y);
    float roll = 0.52 + 0.05 * gTime + 0.5 * sect + 0.36 * climb * (1.0 - drop);
    mat3 tilt = mat3(1.0, 0.0, 0.0, 0.0, cos(ta), sin(ta), 0.0, -sin(ta), cos(ta))
              * mat3(cos(tb), 0.0, -sin(tb), 0.0, 1.0, 0.0, sin(tb), 0.0, cos(tb));
    float split = 1.5 * (k2 - 0.5) + 0.10 * (mids - 0.4) + 0.10 * snare + 0.12 * c2 * (1.0 - c4) + 0.35 * drop * sin(0.5 * clock.y);
    float size = mix(4.0, 3.0, drop);
    float full = 1.4 + 2.8 * k1 + clamp(uFractal, 0.0, 1.0);
    float bore = (k4 < 0.5 ? mix(0.16, 0.333, 2.0 * k4) : mix(0.333, 0.45, 2.0 * k4 - 1.0)) + 0.045 * pulse * (bass - 0.6);
    for (int i = 0; i < MC_LEVELS; i++) {
        float x = fr + float(i);
        float a = roll + split * sin(2.4 * x);
        float c = cos(a), s = sin(a);
        float f = exp2(1.5849625 * x) / size;
        gLat[i] = mat3(e1, e2, n) * tilt * mat3(c, s, 0.0, -s, c, 0.0, 0.0, 0.0, 1.0) * f;
        gCell[i] = 1.0 / f;
        float on = smoothstep(0.0, 1.0, x) * clamp(full + 1.0 - x, 0.0, 1.0);
        gWide[i] = min(bore, 0.46) * on - 0.02 * (1.0 - on);
    }
    gRound = clamp(0.8 * drop * (0.5 + 0.5 * sin(0.7 * clock.y)) + 0.6 * neonForm(), 0.0, 1.0);

    gFold = smoothstep(0.0, 1.0, drop);
    gBlooms = drop;
    gBloom = 3.4 * drop;
    gBloomAt = 1.6 * clock.x + 0.8 * clock.y;
    gFacet = mat3(e1, e2, n) * tilt * mat3(cos(roll), sin(roll), 0.0, -sin(roll), cos(roll), 0.0, 0.0, 0.0, 1.0);
    gR0 = mix(14.0, 6.0, c1);
    gR0 = mix(gR0, 4.4, c2);
    gR0 = mix(gR0, 3.2, c3);
    gR0 = mix(gR0, 2.3, drop) * (k5 < 0.5 ? mix(0.62, 1.0, 2.0 * k5) : mix(1.0, 1.7, 2.0 * k5 - 1.0));
    gGap = mix(0.95, 1.5, max(c2, 0.4 * drop)) * mix(0.35, 1.65, k5);
    gBands = 1.5 + 5.0 * k1;
    gThick = 0.055 * (1.0 + 0.5 * uFrontLayer);
    gFar = gR0 + MC_SHELLS * gGap + 1.5 + 2.5 * uBackLayer * (uBackLayer < 0.0 ? 0.5 : 1.0);
    gSwell = vec4((0.05 + 0.35 * neonFlow() + 0.3 * neonChaos()) * (0.6 + 0.8 * k2), 0.31 * clock.x, 0.23 * clock.y, 0.27 * gTime);
    gRing = 5.0 * (1.0 - sqrt(kick));
    gRingK = 0.09 * pulse * smoothstep(0.02, 0.35, kick) * smoothstep(5.0, 3.5, gRing);

    float high_ = mix(2.6, 2.3, c1);
    vec3 ro = vec3(0.0, 0.0, max(gR0 - high_, 0.15));
    float yaw = (1.0 - 0.7 * bowl) * 0.26 * sin(0.33 * clock.x + 1.0) + 0.2 * clamp(uCamPos.x, -1.5, 1.5);
    float pit = (1.0 - 0.7 * bowl) * 0.24 * sin(0.27 * clock.x + 0.4 * sin(0.2 * clock.y)) + 0.2 * clamp(uCamPos.y, -1.5, 1.5);
    vec3 fw = normalize(vec3(sin(yaw) * cos(pit), sin(pit), cos(yaw) * cos(pit)));
    float bank = 0.25 * sin(0.23 * clock.x);
    vec3 rt = normalize(cross(vec3(sin(bank), cos(bank), 0.0), fw));
    vec3 up = cross(fw, rt);
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.95, 0.68, drop) * mix(0.8, 1.0, narrow);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 1.2 / (uResolution.y * max(focal, 0.2));

    gFront = 0.25 * clamp(uSpawn, 0.0, 1.0);
    for (int i = 0; i < 5; i++) {
        float k = float(i);
        // Cut through the middle of the cells every star has six points; a little off, and it splits.
        float off = 0.30 * size * sin(0.55 * clock.x + 0.3 * clock.y - 0.8 * k) * (0.25 + 1.5 * k0) * (1.0 - 0.6 * bowl);
        gLay[i] = vec4((1.0 - drop) * (1.0 - bowl) * 0.6 * sin(0.19 * clock.x + 0.8 * k), (1.0 - drop) * (1.0 - bowl) * 0.6 * cos(0.16 * clock.x + 0.05 * gTime + 1.3 * k), (off - gR0 - k * gGap) * (1.0 - drop), 1.0 + (0.03 + 0.16 * k0) * drop * sin(0.8 * clock.x + 1.3 * k));
    }
    float t = 0.05;
    bool hit = false;
    int tap = 0;
    int used = 0;
    vec3 nor = vec3(0.0);
    float big = 0.0;
    float part = 2.0, rimAt = 0.0, lvl = 0.0, sheet = 0.0, deep = 0.0;
    vec3 glow = vec3(0.0);
    int most = int(clamp(uSteps * 0.85, 40.0, float(MC_STEPS)));
    for (int i = min(int(uLife), 0); i < MC_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = mcMap(ro + rd * t + o * max(0.8 * px * t, 0.0015), px * t);
        if (hit) {
            nor += o * d;
            if (++tap == 4) break;
            continue;
        }
        used = i;
        if (d < px * t || i >= most) {
            hit = true;
            part = gPart; big = gBig; rimAt = gRim; lvl = gLevel; sheet = gSheet; deep = gDeep;
            continue;
        }
        // Light stands in every star the ray goes through, brighter from storey to storey.
        if (gPart < 0.5) glow += mcInk(0.13 + 0.06 * gSheet) * d * exp(-7.0 * abs(gDeep)) * (0.4 + 0.35 * gSheet);
        t += d;
    }
    nor = normalize(nor + 1e-6);
    vec3 p = ro + rd * t;
    // One lamp hangs in the middle of the bowl, before the sheets.
    vec3 toLamp = ro + fw * 1.2 + rt * 0.5 * sin(0.4 * clock.x) + up * 0.4 * cos(0.32 * clock.x) - p;
    float dc = length(toLamp);
    vec3 look = reflect(rd, nor);
    bool wall = part > 1.5 && part < 2.5;
    vec3 flow = mcFlow(wall ? p * 0.6 : look * 1.2 + 0.25 * p, wall ? 0.0 : 0.7);
    vec3 col = flow;
    float lamp = sndSpectrum(clamp(0.08 + 0.16 * lvl, 0.02, 0.9)) * live;
    if (part < 0.5) {
        float ndv = clamp(-dot(nor, rd), 0.0, 1.0);
        float fr_ = pow(1.0 - ndv, 4.0);
        float lit = max(dot(nor, toLamp / dc), 0.0) / (0.5 + 0.12 * dc * dc);
        float key = max(dot(nor, normalize(0.6 * rt + 0.7 * up - 0.5 * fw)), 0.0);
        float wide = px * t;
        // The cut face, or the inside of a bore.
        float face = smoothstep(0.45 * gThick, 0.95 * gThick, abs(deep));
        float hue = 0.15 * sheet;
        // Inlay: round every great star lies another, and another, out across the whole stone.
        float x = big / gCell[0] * gBands * 1.5;
        float w9 = wide / gCell[0] * gBands * 1.5;
        float n9 = floor(x);
        float f9 = fract(x);
        float ln = smoothstep(0.80 - 2.0 * w9, 0.92, f9) * smoothstep(1.0, 0.98 - w9, f9) * smoothstep(0.5, 0.15, w9);
        vec3 tint = mcInk(0.56 + hue + 0.03 * n9);
        vec3 fire = mcInk(0.10 + hue + 0.03 * lvl + 0.02 * n9);
        // Dark lacquer that carries the flow, lit from below through every star.
        vec3 c = tint * (0.02 + 0.035 * sheet + 0.10 * key + 0.18 * lit + 0.10 * f9) + flow * (0.32 + 1.3 * fr_);
        c += fire * (0.06 + 0.12 * lamp) * exp(-1.1 * rimAt) + fire * ln * (0.22 + 0.5 * lamp);
        // The rim of every bore burns, the great stars the most.
        float ring = (acos(clamp(p.z / max(length(p), 1e-3), -1.0, 1.0)) * gR0 - gRing) * 1.3;
        ring = 7.0 * gRingK * exp(-ring * ring);
        float rim = smoothstep(1.0, 0.35, rimAt);
        c += fire * rim * (0.45 + 0.12 * sheet + ring + 0.9 * lamp + 0.6 * hat) * (lvl < 1.5 ? 1.0 : 0.5);
        vec3 side = fire * (0.08 + 0.10 * sheet + 0.4 * lit + 0.35 * key + 0.35 * lamp) + flow * 0.3;
        col = mix(side, c, face);
        col += vec3(1.0, 0.93, 0.85) * pow(max(dot(look, toLamp / dc), 0.0), 30.0) * 0.22 / (1.0 + 0.1 * dc * dc);
        col *= clamp(1.35 - float(used) / 70.0, 0.25, 1.0);
        col = mix(col, mcInk(0.70 + 0.05 * sheet) * 0.10, 0.10 * sheet);
    }
    col += glow * (0.45 + 0.55 * drop) * (0.7 + 0.5 * bass);
    col *= 1.0 - 0.18 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.40 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.32 * neonGlow()), 1.0);
}
