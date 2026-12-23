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
//#include lib_terra

// Terrain Topo: the atlas that folds.
//
// Shape and family: a quadratic Julia set as a contour map in paper and foil, folded into a mirror rosette.
//
// A deep box of cut sheets stands one behind the other, each with the land above its own height left in it and the rest
// cut away, lit from the upper left so every edge drops a shadow on the sheet below. The land is a Julia set. Its heights
// are two orbit traps (tpJulia), smooth inside the set and out, so every coast has a coast of its own, and as c walks
// round the edge of the Mandelbrot set the islands bud, spiral, join and dissolve without a cut. The sheets rise through
// the stack toward the eye, each outline closing on the summits until it is gone, while new ones come up from below.
//
// Because a cut edge is only a level of one height field, the land can become anything a field can be: the coast folds
// over a spine, the folded land draws together into a wound bud, and the bud unwinds into a rosette whose arms are cut
// from that same Julia set. The mirrors that make the arms never stop turning, so it re-folds from five arms to six to
// eight and through every figure between. Past the set's own reach the plane turns back on itself, so the picture is
// framed by the same set seen from outside.
//
// ---- audio ------------------------------------------------------------------
//
//   melody   every sheet is a note: a sheet lights up from behind while its note sounds (chroma)
//   kick     a swell runs out through the map, every contour swings over it; the rosette swells and its mirrors jump
//   snare    the box is knocked: the sheets slide out of register and settle
//   hats     gold leaf along the cut edges glints, the foil flashes its next colour
//   bass     the box deepens: sheets stand further apart and shadows lengthen
//   mid      c is pushed off its walk, so the whole fractal breathes with the chords
//   build    bar by bar: the coast mirrors, gathers, winds into a bud and starts to unwind, while the eye sinks into
//            the set and c runs on
//   drop     the bud unwinds into the rosette and the country falls back to its whole size
//   section  which engraving is printed on which sheet
//   bars     the eye rolls and drifts over the map, the mirrors turn; over sixty-four of them the inks travel round the
//            palette
//
// On its own slow clock the land leans in and out of its mirror, so a song with no drop still sees it come and go.
//
// ---- the style knobs --------------------------------------------------------
//
//   0 PULSE    Contour surge  how hard the kick swells the map and swings its contours, still to frantic
//   1 TEXTURE  Fractal lace   how deep the Julia set is cut, smooth hills to lace
//   2 FLOW     Shape drift    moves the fractal along its walk to other islands and other arms
//   3 TONE     Paper to foil  matt paper at one end, every sheet holographic foil at the other
//   4 BUILD    Folding        0 keeps the open coast, 1 keeps the rosette out whatever the song does
//   5 SPACE    Box depth      a flat print to a deep shadow box
//
// Speed is in uTime. Complexity (uMorph) cuts finer lace. Chaos (uWarp, uTurbulence, uTwist) bends the map
// (terraChaos). Energy (uIntensity) scales the reactions. Detail (uSteps) is how many sheets the box holds. Spawn,
// Fractal, the layers and Life are lib_terra's grow, on the coast and on the arms.

#define TP_MAX_SHEETS 18
/** Paper ids repeat after this many (twelve inks, four prints). */
#define TP_INKS 12.0
#define TP_SWELL 48.0

float gMirror;   // 0 a coast, 1 mirrored about the spine
float gRose;     // how far the land has become the rosette
float gOpen;     // 0 a wound bud, 1 unwound
float gKick;
float gSnare;
float gHat;
float gBass;
float gMid;
float gBeat;     // the rosette's swell
float gSize;
vec2 gLean;      // cos, sin of the rosette's turn
vec4 gMirrors;   // the first two mirrors' normals
vec2 gMirror3;
vec3 gArms;      // an arm's thinness, its shortness, its cusp
vec2 gLay;       // where on the set the arms are cut from
float gPx;       // a pixel, in the units of q
vec2 gSeed;      // Julia's c
float gLace;     // iterations, fractional: the last one fades in
float gTint;      // which steps of the orbit made the height here, a smooth orbit-trap colour
float gPulse;
float gScale;    // units of the set to one of the picture
vec4 gKnob;      // the knobs off their rest, -1..1: texture, tone, build, space

/**
 * The height of z under z*z + c, about 0..1. Two orbit traps, both smooth: how long the orbit lingers near the middle
 * (broad land) and how close it passes the axes (stems, which every step of the orbit bends into finer tendrils). A
 * stem thinner than a pixel is faded out by the orbit's own derivative; the last step fades in with gLace.
 */
float tpJulia(vec2 z) {
    // Past the set's own reach the plane turns back on itself (an inversion), so the frame is lined with the set too.
    float o2 = dot(z, z);
    float turned = max(o2 / 1.35, 1.0);
    z /= turned;
    float sum = 0.0;
    float w = 1.0;
    float dz = gScale / turned;
    float tint = 0.0;
    for (int i = 0; i < 10; i++) {
        float on = clamp(gLace - float(i), 0.0, 1.0) * w;
        if (on <= 0.0) break;
        float r2 = dot(z, z);
        if (r2 > 40.0) break;
        vec2 a = abs(z);
        float stem = exp(-6.5 * min(a.x, a.y)) * exp(-0.45 * r2) * clamp(0.10 / (gPx * dz) - 0.4, 0.0, 1.0);
        float v = on * (0.42 * exp(-1.9 * sqrt(r2 + 0.01)) + (i == 0 ? 0.22 : 0.60) * stem);
        sum += v;
        tint += v * float(i);
        dz *= 2.0 * sqrt(r2) + 0.02;
        w *= 0.80;
        z = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + gSeed;
    }
    gTint = tint / (sum + 0.05);
    return 1.08 * (1.0 - exp(-0.62 * sum));
}

/** Map units to one unit of the picture. */
#define TP_MAP 5.2

/** The land, 0..1, at map point xz round the eye's own. A slow swell of the ground (its noise tiles) melts the set as it passes. */
float terraMap(vec2 xz) {
    vec2 w = terraChaos(xz);
    // Whole turns to lib_terra's tile, so the swell meets itself.
    vec2 n = terraWrap(w + vec2(uCamPos.x, uCamPos.z * 0.5)) * TERRA_TAU / TERRA_PERIOD;
    vec2 melt = 0.30 * sin(n.yx * TP_SWELL + 1.6 * sin(n * TP_SWELL * 2.0 + vec2(0.0, 2.1)));
    return tpJulia((w / TP_MAP) * gScale + 0.30 * melt);
}

//#include lib_terra_field

/**
 * The plane folded again and again on mirrors that turn: any angle is seamless, so the figure re-folds from five arms
 * to six to eight without a cut. Returns the folded point, y outward along an arm.
 */
vec2 tpFold(vec2 q) {
    q.x = abs(q.x);
    for (int i = 0; i < 3; i++) {
        vec2 m = i == 0 ? gMirrors.xy : (i == 1 ? gMirrors.zw : gMirror3);
        q -= 2.0 * min(dot(q, m), 0.0) * m;
    }
    return q;
}

/**
 * The whole land at p, about 0..1: the coast, its mirrored shores, and the rosette (a summit in the middle, falling to
 * a cusped hem, the set cut into every arm and the hem echoed outside). They are one place on the set moving to
 * another, never two pictures crossed, so the set is asked for once.
 */
float tpLand(vec2 p) {
    float r0 = length(p);
    // The coast folds over a spine: a soft mirror that closes as gMirror rises ...
    vec2 c = p;
    c.x = mix(p.x, sqrt(p.x * p.x + 0.004), gMirror);
    // ... and over a second that stands across it, so it is a wheel of shores and never a pair.
    c -= 2.0 * gMirror * min(dot(c, gMirrors.zw), 0.0) * gMirrors.zw;
    // The two sides are never quite each other's: the unfolded place leans on the folded one.
    c += 0.17 * gMirror * sin(p.yx * vec2(2.3, 2.9) + vec2(0.5, 1.9) + 0.2 * terraTime());
    float open = min(gOpen, 1.0);
    vec2 at = c * gScale;
    vec2 q = p;
    float r = 0.0;
    float v = 0.0;
    float inside = 0.0;
    if (gRose > 0.005) {
        q = mat2(gLean.x, gLean.y, -gLean.y, gLean.x) * p / gSize;
        r = length(q) + 1e-4;
        // Wound up while it is a bud, unwinding as it opens.
        float wind = (1.0 - open) * 2.4 * r + 0.25 * gKick * (1.0 - r);
        vec2 cs = vec2(cos(wind), sin(wind));
        vec2 z = tpFold(mat2(cs.x, cs.y, -cs.y, cs.x) * q);
        // Its hem: how far out along an arm, against how far aside; half round, half cornered.
        float arm = 0.45 * length(vec2(z.x * gArms.x, z.y * gArms.y)) + 0.55 * (z.y * gArms.y + 0.55 * abs(z.x) * gArms.x) + gArms.z * abs(z.x) * r;
        // The bud: five arms wound tight, more turned the further out, so it is a screw of terraces and not a target.
        float turnBy = 5.0 * atan(q.x, q.y) + 11.0 * r - 0.9 * terraTime();
        float bud = r / ((0.34 + 0.40 * gOpen) * (1.0 + (0.34 * cos(turnBy) + 0.10 * cos(2.0 * turnBy)) * smoothstep(0.0, 0.10, r)));
        v = mix(bud, arm, open) / gBeat;
        inside = smoothstep(1.05, 0.85, v);
        // The set, laid out along each folded arm; past the hem the country goes on, folded by the same mirrors.
        vec2 away = mix(at, (z * 0.60 + gLay * 0.30) * gScale * gSize, open * gRose);
        at = mix(away, z * 1.75 + gLay, inside * open * gRose);
    }
    float j = terraField(at / gScale * TP_MAP);
    // Folded, its lakes silt up, so no shore is left with a pair of holes in it. Gathered: the shores draw in.
    float land = mix(j, 0.27 + max(j - 0.27, 0.14 * (j - 0.27)), max(gMirror, 0.75));
    land = mix(land, land * 0.55 + 0.62 * exp(-r0 * r0 * 1.6), 0.75 * gMirror);
    if (gRose > 0.005) {
        float f = v < 1.0 ? 0.97 - mix(0.55, 0.42, gOpen) * v : 0.42 * exp(-(v - 1.0) * 2.6);
        f += inside * 0.62 * (j - 0.50) * smoothstep(0.02, 0.40, v) * mix(0.25, 1.0, smoothstep(0.55, 1.0, gOpen));
        // The country behind it lies low, so the hem always stands clear of it.
        f = max(f, (1.0 - inside) * 0.80 * j);
        // The bud is wound: a thread climbing round it.
        f += 0.035 * (1.0 - gOpen) * inside * smoothstep(0.1, 0.4, v) * sin(q.y * 24.0 + 12.0 * q.x + terraTime() * 0.7);
        land = mix(land, f, gRose);
    }
    return land + 0.15 * terraShock(r0, gKick, 2.6, 4.0);
}

// ---- paper ------------------------------------------------------------------

/** Ink n of the box as paper: chalky, never black, and lit from inside while its note sounds. */
vec3 tpPaper(float n, float tint, float shade) {
    float t = 0.90 + 0.34 * gSong.evolve + n * 0.075 + tint + 0.05 * sin(terraTime() * 0.05);
    vec3 ink = clamp(terraPal(t), 0.0, 1.0);
    float g = dot(ink, vec3(0.3, 0.55, 0.15));
    // Every third sheet is pale stock, so neighbours always part.
    float pale = step(mod(n, 3.0), 0.5);
    vec3 c = mix(mix(vec3(g), ink, 0.86) * 0.80 + 0.06, vec3(0.96, 0.90, 0.80) * (0.75 + 0.25 * ink), 0.72 * pale);
    return c * shade;
}

/** Holographic foil: its colour runs with the way the sheet leans and the eye's place over it. */
vec3 tpFoil(vec2 q, float n, vec2 dir, float e) {
    float ph = 0.55 * dot(q, vec2(0.8, 0.6)) + 0.16 * dir.x + 0.10 * dir.y + 2.2 * e + 0.05 * terraTime() + n * 0.31 + 0.10 * gHat;
    vec3 a = clamp(terraPal(ph), 0.0, 1.0);
    float band = 0.5 + 0.5 * cos(TERRA_TAU * (ph * 3.0 + 0.4 * dir.y));
    return a * (0.55 + 0.65 * band) + vec3(0.9, 0.95, 1.0) * pow(band, 7.0) * 0.38;
}

/** What is printed on sheet n at p: hachures, stipple, waves or a graticule, as a darkening 0..1. */
float tpPrint(vec2 p, float n, float e, float a) {
    float kind = mod(n + floor(gSong.sectionSeed * 4.0), 4.0);
    float px = gPx * 1.5;
    if (kind < 0.5) {
        // Hachures: strokes that follow the edge's fall and thin out away from it.
        float s = abs(fract(a * 23.0) - 0.5);
        return (1.0 - smoothstep(0.06, 0.16, s)) * smoothstep(0.055, 0.0, e) * smoothstep(0.03, 0.012, px * 3.0);
    }
    if (kind < 1.5) {
        vec2 g = p * 52.0;
        g.x += 0.5 * mod(floor(g.y), 2.0);
        float d = length(fract(g) - 0.5);
        float r = 0.32 * smoothstep(0.10, 0.0, e) + 0.06;
        return 0.8 * (1.0 - smoothstep(r - 52.0 * px, r + 52.0 * px, d));
    }
    if (kind < 2.5) {
        float w = p.y * 58.0 + 1.3 * sin(p.x * 21.0 + 0.6 * terraTime());
        return 0.55 * (1.0 - smoothstep(0.10, 0.14 + 58.0 * px, abs(fract(w) - 0.5)));
    }
    vec2 g = abs(fract(p * 6.0) - 0.5);
    float l = max(1.0 - smoothstep(0.0, 9.0 * px + 0.008, 0.5 - g.x), 1.0 - smoothstep(0.0, 9.0 * px + 0.008, 0.5 - g.y));
    // Echo lines inside the edge.
    float c = 1.0 - smoothstep(0.10, 0.22, abs(fract(e * 60.0) - 0.5));
    return max(0.35 * l, 0.5 * c * smoothstep(0.075, 0.05, e) * smoothstep(0.02, 0.008, px * 2.0));
}

void main() {
    vec2 uv = view();
    terraSetup();
    float t = terraTime();
    float en = min(terraEnergy(), 1.5);
    gKick = clamp(sndShaped(SND_KICK_ENV) * en, 0.0, 1.0);
    gSnare = clamp(sndShaped(SND_SNARE_ENV) * en, 0.0, 1.0);
    gHat = clamp(sndShaped(SND_HAT_ENV) * en, 0.0, 1.0);
    gBass = clamp(0.5 * sndLevel(SND_BASS_ATT) + 0.5 * SND_BASS_PRESENCE, 0.0, 1.2);
    gMid = clamp(0.5 * sndLevel(SND_MID_ATT) + 0.5 * SND_MID_PRESENCE, 0.0, 1.2) * en;
    gPulse = 2.0 * terraKnobN(0) * (0.4 + 1.2 * terraKnobN(0));
    gKnob = 2.0 * vec4(terraKnobN(1), terraKnobN(3), terraKnobN(4), terraKnobN(5)) - 1.0;
    gKick = min(gKick * gPulse, 2.4);
    gLace = clamp(6.0 + 2.6 * gKnob.x + 1.6 * clamp(uMorph, 0.0, 1.0) - (uSteps < 80.0 ? 1.0 : 0.0), 2.6, 9.0);
    // The build is climbed by its bars, not by SND_BUILD_UP, which is full within a second: climb rises for as long as
    // the build lasts and never quite ends, and the drop starts from about where any build leaves it. What the world
    // and the eye do over the whole song turns on gSong.bars (along), which runs on through every change of section.
    float bars = SND_SECTION_BARS + SND_BAR_PHASE;
    float state = floor(SND_SECTION_STATE + 0.5);
    float climb = state == 2.0 ? 1.0 - exp(-bars / 2.6) : 0.0;
    // Half of it plain time: the bar clock hurries when the tempo tracker catches up, and the eye must not.
    float along = 0.45 * gSong.bars + 0.28 * terraTime();
    bool dropped = state == 3.0 || state == 4.0;
    // Coast, mirror, bud, rosette, a bar or so to each.
    float wander = smoothstep(-0.2, 0.9, sin(t * 0.16 + 0.4)) * (1.0 - smoothstep(0.0, 0.3, climb));
    gMirror = max(wander, smoothstep(0.02, 0.36, climb));
    gRose = max(0.35 * wander * wander, smoothstep(0.30, 0.82, climb));
    // Late in the build it starts to unwind, working with the beat.
    gOpen = max(0.55 * wander, (0.30 + 0.10 * sin(TERRA_TAU * gSong.beats * 0.5)) * smoothstep(0.66, 0.90, climb));
    float wound = climb;
    if (dropped) {
        float o = state == 3.0 ? clamp(bars / 0.8, 0.0, 1.0) : 1.0 - smoothstep(0.0, 2.5, bars);
        wound = state == 3.0 ? 0.88 * (1.0 - smoothstep(0.0, 1.0, o)) : 0.0;
        gMirror = state == 3.0 ? 1.0 : max(o, wander);
        gRose = state == 3.0 ? 1.0 : max(o, 0.35 * wander * wander);
        // The arms overshoot as they open, then hold.
        gOpen = state == 3.0 ? mix(0.30, 1.0, smoothstep(0.0, 1.0, o)) + 0.10 * sin(o * 3.14159) : o;
    }
    // c walks round the edge of the Mandelbrot set, just outside it, where the Julia set is richest.
    float th = t * 0.075 + 1.9 + 1.5 * terraKnobN(2) * 2.0 + 0.22 * gMid * gPulse + 0.10 * sin(t * 0.31) + 0.55 * wound + 0.13 * along;
    vec2 e1 = vec2(cos(th), sin(th));
    vec2 e2 = vec2(e1.x * e1.x - e1.y * e1.y, 2.0 * e1.x * e1.y);
    gSeed = (0.5 * e1 - 0.25 * e2) * (1.06 + 0.03 * sin(t * 0.23));

    // Folding: the knob holds the rosette back or keeps it out, over whatever the song is doing.
    float folded = max(gKnob.z, 0.0);
    float held = 1.0 + min(gKnob.z, 0.0);
    gMirror = mix(gMirror * held, 1.0, folded);
    gRose = mix(gRose * held, 1.0, folded);
    gOpen = mix(gOpen, 1.0, folded);
    // The mirrors turn at their own rates; the kick kicks them on.
    vec3 fa = vec3(1.5 + 0.14 * sin(along * 0.61), 0.785 + 0.15 * sin(along * 0.47 + 1.3), 0.39 + 0.16 * sin(along * 0.83 + 2.1)) + 0.05 * gKick;
    gMirrors = vec4(-cos(fa.x), sin(fa.x), cos(fa.y), -sin(fa.y));
    gMirror3 = vec2(-cos(fa.z), sin(fa.z));
    gArms = vec3(1.55 + 0.60 * sin(along * 0.53 + 0.7), 1.02 + 0.12 * sin(along * 0.71), 0.8 + 0.7 * sin(along * 0.39 + 2.0));
    gLay = vec2(-0.55 + 0.35 * sin(along * 0.29), -0.75 + 0.30 * cos(along * 0.41));
    float narrow = min(uSceneView.x, 1.0);
    gScale = mix(1.45, 1.05, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.14 * wound) * (1.0 + 0.16 * sin(along * 0.62 + 0.6) * (1.0 - gRose));
    gPx = 2.0 / max(uResolution.y * uZoom, 1.0);
    gSize = mix(0.92, 1.16, smoothstep(0.45, 1.0, narrow)) * (1.0 + 0.05 * gKick);
    gBeat = clamp(0.98 + 0.05 * sin(t * 1.3) + 0.16 * gKick * gOpen, 0.8, 1.35);
    float lean = 0.7 * along;
    gLean = vec2(cos(lean), sin(lean));

    // The box: the ray through uv meets sheet i at depth 1 + i * gap, tilted by the rig and the box's own slow sway.
    vec3 rd = camRayDir(uv);
    vec2 slope = rd.xy / max(rd.z, 0.2) * uCamFocal;
    // The eye travels over the map, rolling and drifting from shore to shore; it steadies as the rosette comes out.
    float roam = 1.0 - 0.55 * gRose * gOpen;
    float roll = 0.95 * sin(along * 0.40 - 0.7) * roam;
    vec2 rl = vec2(cos(roll), sin(roll));
    slope = mat2(rl.x, rl.y, -rl.y, rl.x) * slope;
    slope += vec2(0.30 * narrow, 0.34) * vec2(sin(along * 0.53), cos(along * 0.71)) * roam * (1.0 - 0.7 * gRose);
    vec2 tilt = 0.34 * vec2(sin(t * 0.29), 0.7 * cos(t * 0.23)) + 0.9 * gSnare * vec2(SND_SNARE_TOGGLE > 0.5 ? 1.0 : -1.0, 0.35);
    tilt *= 1.0 - 0.72 * gRose * gOpen;
    float gap = 0.040 * (1.0 + 0.85 * gKnob.w + 0.6 * max(gKnob.w, 0.0)) * (0.8 + 0.7 * gBass);
    growEye(uCamPos);

    float count = clamp(floor(uSteps * 0.15), 8.0, float(TP_MAX_SHEETS));
    float flow = t * 0.32;
    float fr = fract(flow);
    float turn = floor(flow);
    float dl = 1.02 / count;

    // From the front sheet back: the first with paper at this ray.
    vec2 q = slope;
    float f = 0.0;
    float tint = 0.0;
    float lvl = 0.0;
    float idx = count;
    float slide = 2.4 * gap * (length(slope) + length(tilt));
    for (int i = 0; i < TP_MAX_SHEETS; i++) {
        float k = float(i) + fr;
        idx = float(i);
        q = (slope * (1.0 + gap * k)) + tilt * gap * (k - 0.4 * count);
        lvl = 1.0 - k * dl;
        f = tpLand(q);
        tint = gTint;
        if (f > lvl || idx >= count - 1.0) break;
        // Sheets whose level the land cannot reach in the little way the ray slides between them are passed over.
        i += min(int(max((lvl - f) / (dl + 2.2 * slide) - 1.0, 0.0)), int(count) - 2 - i);
    }
    float k = idx + fr;
    float n = mod(turn - idx + 1200.0, TP_INKS);

    // Slope of the land here, for the distance to the cut edge in screen units.
    float eps = 0.004;
    vec2 g = vec2(tpLand(q + vec2(eps, 0.0)) - f, tpLand(q + vec2(0.0, eps)) - f) / eps;
    float gl = max(length(g), 0.05);
    float e = (f - lvl) / gl;          // from this sheet's own edge, inward
    float up = max(lvl + dl - f, 0.0) / gl;    // to the edge of the sheet above
    vec2 dir = g / gl;

    // The shadow of the sheet above, and a longer softer one from the stack over that.
    vec2 light = normalize(vec2(-0.62, 0.78));
    float reach = gap * (1.1 + 0.4 * gBass);
    float fs = tpLand(q + light * reach);
    float near_ = smoothstep(-0.5, 0.7, (fs - lvl - dl) / (gl * reach * 0.6));
    float long_ = smoothstep(-2.2, 1.2, (fs - lvl - 1.6 * dl) / (gl * reach));
    float contact = exp(-max(up, 0.0) / (reach * 0.35));

    float depth = k / count;
    float note = sndChroma(n);
    vec3 col = tpPaper(n, 0.16 * tint, mix(1.06, 0.50, depth));
    float ang = atan(dir.y, dir.x);
    // Every fourth sheet is foil as designed; the knob takes the rest with it.
    float foil = mod(n, 4.0) < 0.5 ? 0.5 + 0.5 * gKnob.y : max(gKnob.y, 0.0);
    foil = min(foil * 1.7, 0.92);
    col = mix(col, tpFoil(q, n + 0.5 * tint, dir, clamp(e, 0.0, 0.5)) * mix(1.08, 0.50, depth), foil);
    float print = tpPrint(q, n, idx >= count - 1.0 ? 1.0 : max(e, 0.0), ang);
    col *= 1.0 - mix(0.38, 0.22, foil) * print;
    // Fibres, and the sheet's own slight cockle catching the light.
    col *= 0.965 + 0.07 * terraNoise(q * vec2(210.0, 70.0) + n * 7.0);
    col *= 1.0 + 0.07 * dot(dir, light) * smoothstep(0.05, 0.0, e);
    // Its note, from behind the paper, strongest near the edge.
    col += tpPaper(n, 0.16 * tint, 1.0) * note * note * (0.22 + 0.75 * exp(-max(e, 0.0) * 34.0)) * 0.62;
    if (idx > 0.5) col *= 1.0 - 0.58 * near_ - 0.22 * long_ * (1.0 - near_) - 0.20 * contact;

    // The cut: paper's bright core on the lit side, then leaf.
    if (idx < count - 1.0) {
        float w = max(0.0035, gPx * 1.2);
        float lit = 0.5 + 0.5 * dot(-dir, light);
        float core = 1.0 - smoothstep(w * 0.5, w * 1.5, e);
        col = mix(col, vec3(1.0, 0.97, 0.90) * mix(0.55, 1.05, lit), core * 0.72);
        float leafAt = 1.0 - smoothstep(w * 0.6, w * 1.8, abs(e - 0.011));
        float glint = pow(0.5 + 0.5 * sin(ang * 3.0 + q.x * 9.0 - q.y * 7.0 + t * 1.1 + 5.0 * gHat), 5.0);
        vec3 gold = mix(vec3(1.0, 0.76, 0.34), clamp(terraPal(0.92), 0.0, 1.0), 0.25);
        col = mix(col, gold * (0.55 + 1.3 * glint * (0.35 + 1.4 * gHat)), leafAt * step(mod(n, 3.0), 0.5) * 0.85 * gTerraEmit * (1.0 - 0.5 * near_));
    }

    col *= 0.94 + 0.08 * clamp(SND_LEVEL, 0.0, 1.5);
    col *= 0.80 + 0.20 * (1.0 - smoothstep(0.7, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
