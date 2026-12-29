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

// Chrysanthemum Kaleido: a bloom of folded silk that passes from the symmetry of a cube to that of a dodecahedron and on,
// in a pavilion hung with the same silk.
//
// Family: Farris' symmetric wave functions, taken into space. Six standing waves are added, along six axes
// that swing together by one number: at 0 they are the edges of a cube, at 0.618 the axes of an icosahedron, at 1 the
// diagonals of a cube's faces, and between them a crystal nobody has named. Where the sum has one value is a sheet of
// silk: cut round, the sheets are the petals of the bloom. The walls and the floor are another cut through the
// same crystal, so its rosettes of three, five and six open and close there as it turns.
// THE FRACTAL: the three pairs of waves are three numbers, and those are a place in the crystal again. Put back in, over
// and over, they weave the silk: a pattern in every thread of the pattern, with the symmetry of the whole. Going
// round a threefold axis the colours go round as well (Farris' colour wheel). Finer still, the waves cut lace into the hems.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         opens the petals wider apart
//   kick         a ring leaves the heart and parts the silk as it goes by, over the floor and up the walls
//   snare        pleats the silk
//   hats         glint along the threads
//   notes        each lights its own spoke of the colour wheel
//   mids         turn the crystal over
//   pitch        lights the heart
//   build        every bar the six axes swing on to the next symmetry and the eye comes closer
//   drop         the bloom has grown past the eye: one flies down its fivefold axis, rosette behind rosette
//   section      the colours, and the axis the crystal is seen along
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Beat ring, TEXTURE Lace, FLOW Wringing, TONE Dye, BUILD Petals, SPACE Bloom size
//
// Speed runs the clocks. Morph swings the axes, Warp and Turbulence let the silk billow, Spawn lines every petal with a
// second one, Fractal weaves deeper, Front layer sizes the bloom, Back layer the pavilion, Detail the search.
//
// Written from the mathematics; no code was taken from any published shader.

#define KD_TAU 6.2831853
#define KD_STEPS 80
#define KD_INKS 24

vec3 gInk[KD_INKS];
float gSwing;      // the one number of the crystal
float gK;          // waves to a unit of length
float gLevel;      // which value of the sum is silk
float gStack;      // from one sheet to the next
float gSide;
float gThick;
float gBall;       // how far the bloom reaches
float gFly;        // 0 a bloom .. 1 a world round the eye
float gAir;        // 0..1, the clear way down the middle of it
float gLoose;
float gWring;
float gBore;
float gRun;
float gWeave;
float gPleat;
float gFlow;
float gRing;
float gRingOn;
float gHoles;      // 7 none .. 0 more hole than silk
float gLace;       // how deep the border of lace is
float gHat;
float gLive;
float gLift;
float gDeep;
vec3 gGo;
mat3 gTurn;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 24.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0), e = max(1.0 - abs(x - 16.0 - k), 0.0), f = max(1.0 - abs(x - 20.0 - k), 0.0);
    a.x += max(x - 23.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d + mat4x3(gInk[16], gInk[17], gInk[18], gInk[19]) * e + mat4x3(gInk[20], gInk[21], gInk[22], gInk[23]) * f;
}

vec3 billow(vec3 p) {
    // Wrung about its axis, and blown.
    float a = gWring * p.z;
    p.xy = vec2(cos(a) * p.x - sin(a) * p.y, sin(a) * p.x + cos(a) * p.y);
    return p + gLoose * sin(1.7 * p.yzx + vec3(gRun, 1.3 - gRun, 0.7 * gRun));
}

/** The bloom at p: xyz the way its silk faces (not unit), w how far off it is. gLift: how deep below the rim. */
vec4 bloom(vec3 p) {
    vec3 q = gTurn * billow(p) * gK + gGo;
    vec3 u = gSwing * q.yzx;
    vec3 a = cos(q), b = cos(u);
    vec3 da = sin(q), db = sin(u);
    float s = 2.0 * dot(a, b);
    vec3 g = -2.0 * (da * b + gSwing * (a * db).zxy);
    vec3 gw = g * gTurn;
    // The way down the middle: near the axis the sum is let down, so no sheet can cross there.
    float bore = 7.5 * gAir * exp(-gBore * dot(p.xy, p.xy));
    gw.xy += bore * 2.0 * gBore / gK * p.xy;
    float l = length(gw);
    // Sheet behind sheet, gStack apart in the sum. The slope and the sharpest bend the waves can make (4) tell how far
    // the nearest must at least be.
    // The kick's ring opens the silk as it goes by.
    float away = mix(length(p), abs(p.z - 1.5), gFly) - gRing;
    float f = s - gLevel - bore + 1.5 * gRingOn * exp(-7.0 * away * away);
    f -= gStack * min(floor(f / gStack + 0.5), 0.0);
    float e = abs(f);
    if (uSpawn > 0.0) e = min(e, abs(e - 0.45 * uSpawn));
    float d = ((sqrt(l * l + 10.0 * e) - l) * 0.20 - gThick) / gK;
    gSide = sign(f);
    float r = length(p);
    // The rim goes in and out with the waves, so the bloom has petals and not the edge of a ball.
    gLift = gBall * (1.0 + 0.085 * s) - r;
    d = max(d, -0.35 * gLift);
    return vec4(gw * gSide, d);
}

/**
 * The silk at q, a place in the crystal; w how wide a pixel is there. rgb its colour, a where thread lies.
 * It is a brocade: bands of plain satin and bands of weave, and in the weave the same again, for the three pairs of
 * waves are taken as a place in the crystal and looked up there.
 */
vec4 silk(vec3 q, float w, float tint) {
    vec3 col = vec3(0.0);
    float thread = 0.0, left = 1.0;
    int most = 2 + int(gDeep);
    float grow_ = 1.25 + 0.75 * gWeave + 0.6 * gPleat;
    for (int i = 0; i < 5; i++) {
        if (i > most) break;
        float fi = float(i);
        vec3 u = gSwing * q.yzx;
        vec3 a = 2.0 * cos(q) * cos(u);
        vec3 j = 2.0 * (abs(sin(q) * cos(u)) + gSwing * abs(cos(q) * sin(u)));
        w *= 0.2 + 0.5 * length(j);
        float s = a.x + a.y + a.z;
        vec2 g = vec2(a.x - 0.5 * (a.y + a.z), 0.8660254 * (a.y - a.z));
        float m = length(g);
        float ang = atan(g.y, g.x) / KD_TAU;
        float soft = clamp(1.4 * w, 0.0, 1.0);
        float wheel = abs(2.0 * fract(ang + 0.5) - 1.0);        // folded in two, so that few hues are met
        float v = 0.42 * s + 0.35 * m + (i == 0 ? 0.10 : -0.16) * gRun;
        float e = abs(fract(v) - 0.5) * 2.0;                    // 1 on the seam between two bands
        float plain = smoothstep(0.5 - soft, 0.5 + soft, abs(fract(0.5 * v) - 0.5) * 2.0);
        float spoke = floor(12.0 * fract(ang + 1.0));
        float note = sndChroma(spoke);
        note = note * note * gLive * smoothstep(0.5, 1.5, m);
        float h = tint + 0.07 * fi + 0.10 * wheel;
        float fold = 0.25 + 0.75 * (1.0 - e) * (1.0 - e);
        vec3 c = mix(ink(h) * 0.62 * fold, ink(h + 0.07) * 0.16 * fold, plain);
        c += ink(h + 0.12) * note * 0.55 * (1.0 - e);
        // Couched threads: on every seam, along the spokes of the wheel, and fine ones following the bands.
        float ln = smoothstep(0.05 + 1.2 * w, 0.5 * w, 1.0 - e) / (1.0 + 1.5 * w);
        float sp = abs(fract(6.0 * ang) - 0.5) * 2.0;
        ln = max(ln, 0.75 * smoothstep(0.14 + 2.5 * w / (m + 0.1), 0.02, (1.0 - sp) * min(m, 1.0)) * smoothstep(0.6, 0.1, w));
        float fine = abs(fract(5.0 * v) - 0.5) * 2.0;
        c *= 1.0 - 0.5 * min(gWeave, 1.3) * smoothstep(0.45, 0.8, fine) * smoothstep(0.16, 0.03, w);
        thread += left * ln * min(1.6 * gWeave, 1.3) * (i == 0 ? 1.0 : 0.45);
        float into = (1.0 - 0.80 * plain) * smoothstep(1.6, 0.5, w) * (i == most ? 0.0 : clamp(0.55 + 0.35 * gWeave, 0.0, 0.92));
        col += left * c * (1.0 - into) + left * into * ink(h) * 0.05;
        left *= into;
        if (left < 0.03) break;
        q = a * grow_ + 0.4 * gRun * (i == 0 ? 1.0 : -0.6);
        w *= grow_;
    }
    return vec4(col, min(thread, 1.3));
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
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y, tt = uSoundTimeSped.z;
    float bars = SND_BAR_COUNT + smoothstep(0.0, 1.0, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float held = SND_IN_BUILD, climb = SND_CLIMB, open_ = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float verse = (1.0 - held) * (1.0 - open_);

    float tone = 0.86 + 0.9 * (k3 - 0.5) + 0.12 * sect + 0.05 * sin(0.35 * mt) + 0.045 * held * climb + 0.58 * open_;
    for (int i = 0; i < KD_INKS; i++) {
        float t = float(i) / float(KD_INKS);
        vec3 c = 0.5 + 0.5 * cos(KD_TAU * (vec3(0.0, 0.34, 0.64) + t + tone));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.7);
        // One stretch of the wheel is undyed silk.
        c = mix(c, vec3(1.0, 0.90, 0.74), 0.8 * smoothstep(0.14, 0.02, abs(t - 0.30)));
        gInk[i] = mix(c, pal(t + tone), mix(0.25, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    // The crystal.
    float way = 0.5 - 0.5 * cos(1.05 * bars + 0.6);
    gSwing = mix(way, clamp(0.22 * climb, 0.0, 1.0), held);
    gSwing = mix(gSwing, 0.618 + 0.10 * sin(0.5 * bars), open_);
    gSwing = clamp(gSwing + 0.4 * uMorph * (1.0 - gSwing), 0.0, 1.0);
    gRun = 0.42 * mt + 0.25 * bt;
    gLoose = 0.02 + 0.05 * k2 * k2 + 0.10 * clamp(uWarp, 0.0, 1.0) + 0.05 * clamp(uTurbulence, 0.0, 1.5);
    gWring = (1.9 * k2 * k2 - 0.10) * mix(0.8, 0.55, open_) + 0.12 * (mids - 0.5) * k2;
    gBore = 3.4 * exp2(-3.2 * (k5 - 0.5));
    gWeave = 0.2 + 1.6 * k1;
    gPleat = 0.8 * snare * (0.3 + k0);
    gDeep = step(0.25, k1) + step(0.5, uFractal);
    gFlow = k2;
    gFly = smoothstep(0.0, 1.0, open_);
    gK = mix(5.0, 6.6, held * smoothstep(0.0, 5.0, climb)) * exp2(1.1 * (k4 - 0.5));
    gK = mix(gK, 6.8 * exp2(0.7 * (k4 - 0.5)), gFly);
    gLevel = mix(1.1, 0.5, held) - (bass - 0.5) * (0.1 + 2.4 * k0) + 0.5 * sin(0.7 * bars) * verse;
    gLevel = mix(gLevel, 1.3 - 1.9 * (bass - 0.35) * (0.1 + 1.8 * k0), gFly);
    gLace = 0.10 + 0.40 * k1;
    gHoles = mix(0.7, k1 < 0.5 ? 6.5 : -1.1, abs(2.0 * k1 - 1.0) * abs(2.0 * k1 - 1.0));
    gStack = mix(2.9 - 0.6 * sin(0.8 * bars + 1.0), 3.6 - 0.36 * climb, held);
    gStack = mix(gStack, 40.0, gFly);
    gThick = 0.014;
    float size = 1.34 * exp2(0.75 * (k5 - 0.5)) * (1.0 + 0.3 * uFrontLayer) * (1.0 + 0.10 * (bass - 0.5) * (0.5 + k0));
    gBall = mix(size, 14.0, gFly * gFly);
    gAir = smoothstep(0.1, 0.7, gFly);

    // How it lies: it rolls over slowly, and the build and the drop bring an axis of its symmetry to the eye.
    float a1 = 0.23 * mt + 0.6 * sect, a2 = 0.4 + 0.7 * sin(0.17 * bt + 0.9 * sect);
    vec3 ax = normalize(vec3(sin(a1) * cos(a2), sin(a2), cos(a1) * cos(a2)));
    // The axis the first pair of waves runs along: fourfold in the cube, fivefold in the icosahedron, twofold beyond.
    vec3 main_ = normalize(vec3(1.0, gSwing, 0.0));
    ax = normalize(mix(main_ + (0.45 * ax + 0.22 * vec3(0.0, 0.4, 1.0)) * verse, main_, max(0.6 * held, gFly)));
    vec3 sx = normalize(cross(vec3(0.21, 0.33, 0.92), ax));
    vec3 sy = cross(ax, sx);
    float sp = 0.9 + 0.16 * mt;
    // Rows of the turn: world x, y and z (toward the eye) go to sx, sy and the axis.
    gTurn = mat3(cos(sp) * sx + sin(sp) * sy, cos(sp) * sy - sin(sp) * sx, ax);
    // The crystal streams along that axis toward the eye, so petals are born behind and open in front.
    gGo = -main_ * (1.5 * bt + 0.5 * mt);

    gRing = 6.0 * (1.0 - kick);
    gRingOn = 1.6 * k0 * smoothstep(0.02, 0.4, kick);

    // The eye goes round it on one slow path, down over the floor and up; the drop leaves it where the way is clear.
    float narrow = mix(1.35, 1.0, smoothstep(0.45, 1.0, clamp(uSceneView.x, 0.4, 1.0)));
    float yaw = 0.9 * sin(0.31 * mt) + 0.25 * uCamPos.x;
    float el = 0.16 + 0.34 * sin(0.83 * bars + 0.4);
    el = mix(el, 0.05 + 0.10 * climb, held);
    float dist = mix(3.5 + 0.7 * cos(0.9 * bars), 4.0 - 0.36 * climb, held) * narrow;
    dist *= clamp(uCamFocal / 1.5, 0.6, 1.4) * (1.0 - 0.2 * uCamDolly);
    yaw *= 1.0 - gFly; el *= 1.0 - gFly;
    dist = mix(dist, 1.5, gFly);
    vec3 fw = -vec3(sin(yaw) * cos(el), sin(el), cos(yaw) * cos(el));
    vec3 rt = normalize(cross(fw, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(rt, fw);
    vec3 ro = -fw * dist;
    ro.xy += gFly * 0.25 * vec2(sin(0.6 * bt), cos(0.5 * bt));
    float roll = 0.25 * sin(0.27 * mt) + 0.35 * gFly * sin(0.5 * bars);
    rt = cos(roll) * rt + sin(roll) * up;
    up = cross(rt, fw);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, uCamFocal * mix(1.0, 0.7, gFly))));
    float px = 2.0 / (uResolution.y * max(uCamFocal, 0.2));
    vec3 key = normalize(vec3(-0.5, 0.8, 0.45));

    vec3 col = vec3(0.0);
    float see = 1.0;
    float reach = gBall * 1.4;
    float B = dot(ro, rd), disc = B * B - dot(ro, ro) + reach * reach;
    float t = 0.02, end = -1.0;
    if (disc > 0.0) { disc = sqrt(disc); t = max(-B - disc, 0.02); end = min(-B + disc, 13.0); }
    int most = int(clamp(uSteps * 0.75, 30.0, float(KD_STEPS)));
    float dith = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    t += 0.04 * dith;
    float halo = 0.0;
    for (int i = 0; i < KD_STEPS; i++) {
        if (i >= most || t > end || see < 0.05) break;
        vec3 p = ro + rd * t;
        vec4 f = bloom(p);
        float wide = px * t;
        if (f.w < 0.35 * wide + 0.001 && gLift > -0.3 * wide) {
            float lift = gLift;
            // Lace: toward the hem (in the drop, everywhere) the same waves, finer by the golden ratio four times over, cut the silk
            // through, and where a hole is the ray goes on.
            vec3 ql = (gTurn * p * gK + gGo) * 6.854;
            float eye_ = 2.0 * dot(cos(ql), cos(gSwing * ql.yzx));
            float border = max(smoothstep(gLace, 0.6 * gLace, lift) * smoothstep(0.02, 0.05, lift), 0.75 * gFly);
            float cut = eye_ - mix(7.0, gHoles, border);
            float ew = 6.854 * 2.2 * gK * wide;
            if (cut > 0.0 && ew < 2.5) { t += 0.05; continue; }
            float stitch = smoothstep(0.55 + ew, 0.1, -cut) * smoothstep(3.0, 1.0, ew);
            vec3 n = normalize(f.xyz + 1e-5);
            float side = gSide;
            if (dot(n, rd) > 0.0) n = -n;
            float r = length(p);
            float ndv = -dot(n, rd);
            vec4 s = silk((gTurn * p * gK + gGo) * 1.618, 1.618 * wide * gK / max(ndv, 0.3), (side > 0.0 ? 0.0 : 0.30) + 0.10 * r / max(gBall, 0.1) * (1.0 - gFly) + 0.05 * gFly * t);
            float shade = clamp(bloom(p + 0.16 * n).w / 0.12, 0.0, 1.0);
            s.rgb *= 0.25 + 0.75 * shade;
            float ring = gRingOn * exp(-10.0 * (r - gRing) * (r - gRing));
            // Satin: a broad sheen that slides over the folds, brightest where the silk turns away.
            float lit = 0.5 + 0.5 * dot(n, mix(key, vec3(0.0, 0.0, -1.0), gFly));
            vec3 hv = normalize(key - rd);
            float sheen = pow(max(dot(n, hv), 0.0), 9.0);
            float turnAway = pow(max(1.0 - ndv, 0.0), 2.5);
            s.a *= 1.0 + 0.9 * gFly;
            float cave = mix(smoothstep(-0.2, 1.0, r / gBall), 1.0, gFly);
            vec3 c = s.rgb * (0.30 + 1.25 * lit) * (1.0 + 0.9 * gFly) * (0.25 + 0.85 * cave);
            c += (0.35 * s.rgb + 0.25 * ink(0.30)) * (sheen * 0.9 + 0.7 * turnAway * lit);
            c += ink(0.30 + 0.12 * ndv) * s.a * (0.10 + 0.25 * lit * shade + 0.75 * gHat * (0.3 + turnAway) + 1.2 * ring);
            c += ink(0.55) * ring * 0.7;
            c += gFly * (0.45 * turnAway + 0.25 * bass * s.a) * ink(side > 0.0 ? 0.12 : 0.40);
            c = mix(c, ink(0.30) * (0.20 + 0.45 * lit * shade + 0.7 * gHat + ring), 0.8 * stitch);
            // The hem.
            float hem = smoothstep(0.020 + wide, 0.006, lift) * (1.0 - gFly);
            c = mix(c, ink(0.30) * (0.35 + 0.5 * lit + 0.6 * gHat + ring), 0.85 * hem);
            // The light at the heart of it, through the folds.
            c += ink(0.92) * exp(-3.4 * r) * (0.8 + 1.4 * bass) * (1.0 - gFly);
            float fog = exp(-(0.01 + 0.20 * gFly) * t * 1.0);
            col += see * c * fog;
            col += see * (1.0 - fog) * ink(0.90) * 0.16;
            see = 0.0;
            break;
        }
        halo += exp(-14.0 * max(f.w, 0.0)) * 0.012;
        t += max(f.w * 0.92, 0.35 * wide + 0.0015);
    }

    if (see > 0.03) {
        // The pavilion: an egg about it all, cut from the same crystal.
        vec3 R = vec3(6.2, 3.1, 6.2) * (1.0 + 0.25 * uBackLayer);
        vec3 c0 = vec3(0.0, 1.0, 0.0);
        vec3 o = (ro - c0) / R, dd = rd / R;
        float A = dot(dd, dd), b = dot(o, dd), C = dot(o, o) - 1.0;
        float tw = (-b + sqrt(max(b * b - A * C, 0.0))) / A;
        vec3 p = ro + rd * tw;
        vec3 n = -normalize((p - c0) / (R * R));
        float ndv = max(-dot(n, rd), 0.12);
        // Every point looks up the crystal where its own spoke from the heart leaves a ball in it: so the rosettes stand
        // round the bloom in full symmetry. The cloth hangs in folds of the same waves.
        float k = 14.0 * exp2(-0.5 * uBackLayer);
        vec3 q = gTurn * p / length(p) * k;
        vec3 a = cos(q) * cos(gSwing * q.yzx);
        float fall = a.x + a.y + a.z;
        q = normalize(q + gTurn * rd * 0.05 * fall / (0.4 + ndv)) * k;
        vec4 s = silk(q, px * tw * k / (length(p) * ndv), 0.52);
        s.rgb *= 0.55 + 0.35 * fall;
        float r = length(p);
        float ring = gRingOn * exp(-3.0 * (r - gRing) * (r - gRing));
        float under = exp(-0.55 * dot(p.xz, p.xz)) * step(p.y, 0.0);
        vec3 c = s.rgb * (0.30 + 0.35 * smoothstep(-2.0, 3.0, p.y));
        c += ink(0.60) * s.a * (0.16 + 0.8 * ring + 0.2 * gHat);
        c += (ink(0.92) * 0.35 + s.rgb) * under * (0.4 + bass);
        c += ink(0.55) * ring * 0.35;
        col += see * c * mix(1.0, 0.4, gFly);
    }
    col += halo * ink(0.95) * (0.3 + bass);
    // The way out, far down the axis.
    float off = acos(clamp(-rd.z, -1.0, 1.0));
    col += gFly * mix(ink(0.30), ink(0.92), smoothstep(0.0, 0.3, off)) * (0.9 * exp(-14.0 * off) + 0.16 * exp(-3.0 * off)) * (0.7 + 0.8 * bass);
    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    // A soft shoulder: light gathers and never clips.
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.15), 0.0) * 1.35;
    col = col / (1.0 + 0.55 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(grade(col * 1.25), 1.0);
}
