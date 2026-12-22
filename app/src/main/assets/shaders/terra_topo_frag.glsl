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

// Terrain Topo: the atlas that hatches.
//
// A contour map cut out of paper, velvet and foil: a deep box of sheets stood one behind the other, each with the land
// above its own height left in it and the rest cut away, lit from the upper left so every edge drops a shadow on the
// sheet below. The land is a Julia set. Its heights are how long a point lingers under z -> z*z + c (a sum that is
// smooth inside the set and out), so every coast has a coast of its own, and as c walks round the edge of the Mandelbrot
// set the islands bud, spiral, join and dissolve without a cut. The sheets rise through the stack toward the eye,
// each outline closing on the summits until it is gone, while new ones come up from below.
//
// Because a cut edge is only a level of one height field, the land can become anything a field can be: the coast folds
// over a spine, the folded land draws together into a wound chrysalis, and the chrysalis opens into an atlas moth whose
// wings are printed with that same Julia set, laid along the wing. Past the set's own reach the plane
// turns back on itself, so the picture is framed by the same set seen from outside.
//
// ---- audio ------------------------------------------------------------------
//
//   melody   every sheet is a note: a sheet lights up from behind while its note sounds (chroma)
//   kick     a swell runs out through the map, every contour swings over it; the great wings beat down
//   snare    the box is knocked: the sheets slide out of register and settle
//   hats     gold leaf along the cut edges glints, the foil flashes its next colour
//   bass     the box deepens: sheets stand further apart and shadows lengthen
//   mid      c is pushed off its walk, so the whole fractal breathes with the chords
//   build    the coast mirrors, gathers and winds into a chrysalis while the eye sinks into the set and c runs on
//   drop     the chrysalis opens and the country falls back to its whole size
//   section  which engraving is printed on which sheet
//   bars     over sixty-four of them the inks travel round the palette, and the moth drifts from species to species
//
// On its own slow clock the land leans in and out of its mirror, so a song with no drop still sees it come and go.
//
// ---- the style knobs --------------------------------------------------------
//
//   0 PULSE    Wing beat      how hard the kick swells the map and beats the wings, still to frantic
//   1 TEXTURE  Fractal lace   how deep the Julia set is cut, smooth hills to lace
//   2 FLOW     Shape drift    moves the fractal along its walk to other islands and other wing patterns
//   3 TONE     Paper to foil  matt paper at one end, every sheet holographic foil at the other
//   4 BUILD    Hatching       0 keeps the open coast, 1 keeps the moth out whatever the song does
//   5 SPACE    Box depth      a flat print to a deep shadow box
//
// Speed is in uTime. Complexity (uMorph) cuts finer lace. Chaos (uWarp, uTurbulence, uTwist) bends the map
// (terraChaos). Energy (uIntensity) scales the reactions. Detail (uSteps) is how many sheets the box holds. Spawn,
// Fractal, the layers and Life are lib_terra's grow, on the coast and on the wings.

#define TP_MAX_SHEETS 18
/** Paper ids repeat after this many (twelve inks, four prints). */
#define TP_INKS 12.0

float gMirror;   // 0 a coast, 1 mirrored about the spine
float gMoth;     // how far the land has become the animal
float gOpen;     // 0 chrysalis, 1 wings spread
float gKick;
float gSnare;
float gHat;
float gBass;
float gMid;
float gBeat;     // the great wings' foreshortening
float gSize;
vec2 gLean;      // cos, sin of the animal's sway
vec4 gSpecies;   // forewing reach, hindwing reach, tail, hook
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
        float v = on * (0.42 * exp(-1.9 * sqrt(r2 + 0.01)) + 0.60 * stem);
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
    vec2 n = terraWrap(w + vec2(uCamPos.x, uCamPos.z * 0.5)) * TERRA_FREQ;
    vec2 melt = vec2(terraNoise(n), terraNoise(n + vec2(37.0, 11.0))) - 0.5;
    return tpJulia((w / TP_MAP) * gScale + 0.30 * melt);
}

//#include lib_terra_field

/**
 * How far out of a moth q is: 0 at its heart, 1 on its outline, growing outward along the outline's own shape.
 * q in wing lengths, head up; beat foreshortens the wings, open spreads them from the chrysalis.
 */
float tpMoth(vec2 q, float beat, float open, vec4 sp) {
    float x = sqrt(q.x * q.x + 0.0006) / beat;
    float r = length(vec2(x, q.y)) + 1e-4;
    float a = atan(x, q.y);          // 0 at the head, pi at the tail
    a += sp.w * (r - 0.55) * smoothstep(2.0, 1.2, a);
    float f = (a - 1.04) / 0.47;
    float h = (a - 2.06) / 0.42;
    float k = (a - 2.72) / 0.13;
    float wings = 0.17 + sp.x * exp(-f * f) + sp.y * exp(-h * h) + sp.z * exp(-k * k);
    // Scallops along the hem.
    wings *= 1.0 + 0.018 * cos(a * 34.0) * smoothstep(1.4, 2.0, a);
    vec2 e = vec2(x, q.y) / r / vec2(0.24, 0.56);
    float pupa = 1.0 / length(e);
    return r / mix(pupa, wings, open);
}

/** The animal as land: summit along the body, falling to the hem, the set cut into the wings, the outline echoed outside. */
float tpAnimal(vec2 q) {
    q = mat2(gLean.x, gLean.y, -gLean.y, gLean.x) * (q - vec2(0.0, 0.06)) / gSize;
    float v = tpMoth(q, gBeat, gOpen, gSpecies);
    float x = abs(q.x) / gBeat;
    float f = v < 1.0 ? 0.97 - mix(0.55, 0.42, gOpen) * v : 0.42 * exp(-(v - 1.0) * 2.6);
    float inside = smoothstep(1.05, 0.85, v);
    // The wings are printed with the set, laid out along the wing from root to hem; past the hem the map goes on.
    vec2 wing = vec2(x * 1.9 - 0.95, q.y * 2.1 - 0.15 + 0.5 * x);
    vec2 away = vec2(sqrt(q.x * q.x + 0.004), q.y) * gScale * gSize;
    vec2 z = mix(away, wing, inside * gOpen);
    float j = terraField(z / gScale * TP_MAP);
    f += inside * 0.62 * (j - 0.50) * smoothstep(0.02, 0.40, v) * mix(0.45, 1.0, gOpen);
    // The country behind it lies low, so the hem always stands clear of it.
    f = max(f, (1.0 - inside) * mix(0.62, 0.50, gOpen) * j);
    // Veins.
    float a = atan(x, q.y);
    f += 0.012 * cos(a * 21.0) * inside * gOpen * smoothstep(0.2, 0.6, v);
    // The chrysalis is wound: a thread climbing round it.
    f += 0.035 * (1.0 - gOpen) * inside * smoothstep(0.1, 0.4, v) * sin(q.y * 24.0 + 12.0 * q.x + terraTime() * 0.7);
    return f;
}

/** The whole land at q, about 0..1. */
float tpLand(vec2 q) {
    float r = length(q);
    float land = 0.0;
    if (gMoth < 0.995) {
        vec2 c = q;
        // The coast folds over a spine: a soft mirror that closes as gMirror rises.
        c.x = mix(q.x, sqrt(q.x * q.x + 0.004), gMirror);
        land = terraField(c * TP_MAP);
        // Gathered: the shores draw in round the middle.
        land = mix(land, land * 0.55 + 0.62 * exp(-r * r * 1.6), 0.75 * gMirror);
    }
    if (gMoth > 0.005) land = mix(land, tpAnimal(q), gMoth);
    return land + 0.15 * terraShock(r, gKick, 2.6, 4.0);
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
    // Coast, mirror, chrysalis, moth. SND_BUILD_UP falls to 0 on the drop's own frame, so the drop holds the chrysalis itself.
    float bars = SND_SECTION_BARS + SND_BAR_PHASE;
    bool dropped = floor(SND_SECTION_STATE + 0.5) == 3.0;
    float wander = smoothstep(-0.2, 0.9, sin(t * 0.16 + 0.4));
    gMirror = max(wander, smoothstep(0.05, 0.45, gSong.build));
    gMoth = max(0.35 * wander * wander, smoothstep(0.30, 0.95, gSong.build));
    gOpen = 0.55 * wander * (1.0 - smoothstep(0.1, 0.5, gSong.build));
    float wound = smoothstep(0.0, 1.0, gSong.build);
    if (dropped) {
        gMirror = 1.0;
        gMoth = 1.0 - 0.25 * smoothstep(0.93, 1.0, sin(t * 0.16 + 0.4));
        // The wings overshoot as they open, then hold.
        float o = clamp(bars / 0.8, 0.0, 1.0);
        wound = 1.0 - smoothstep(0.0, 1.0, o);
        gOpen = smoothstep(0.0, 1.0, o) * (1.0 + 0.10 * sin(o * 3.14159));
    }
    // The species drifts with the song's bars, so a wing never jumps to another shape.
    // c walks round the edge of the Mandelbrot set, just outside it, where the Julia set is richest.
    float th = t * 0.075 + 1.9 + 1.5 * terraKnobN(2) * 2.0 + 0.22 * gMid * gPulse + 0.10 * sin(t * 0.31) + 0.75 * wound;
    vec2 e1 = vec2(cos(th), sin(th));
    vec2 e2 = vec2(e1.x * e1.x - e1.y * e1.y, 2.0 * e1.x * e1.y);
    gSeed = (0.5 * e1 - 0.25 * e2) * (1.06 + 0.03 * sin(t * 0.23));

    // Hatching: the knob holds the animal back or keeps it out, over whatever the song is doing.
    float hatch = max(gKnob.z, 0.0);
    float held = 1.0 + min(gKnob.z, 0.0);
    gMirror = mix(gMirror * held, 1.0, hatch);
    gMoth = mix(gMoth * held, 1.0, hatch);
    gOpen = mix(gOpen, 1.0, hatch);
    float seed = gSong.bars * 0.011 + t * 0.004;
    gSpecies = vec4(0.76 + 0.12 * sin(seed * 20.0), 0.55 + 0.10 * cos(seed * 31.0), 0.42 + 0.22 * sin(seed * 13.0), 0.26 + 0.16 * cos(seed * 9.0));
    float narrow = min(uSceneView.x, 1.0);
    gScale = mix(1.45, 1.05, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.36 * wound);
    gPx = 2.0 / max(uResolution.y * uZoom, 1.0);
    gSize = mix(0.80, 1.04, smoothstep(0.45, 1.0, narrow)) * (1.0 + 0.05 * gKick);
    gBeat = clamp(0.90 + 0.10 * sin(t * 1.3) - 0.30 * gKick * gOpen, 0.40, 1.05);
    float lean = 0.10 * sin(t * 0.37);
    gLean = vec2(cos(lean), sin(lean));

    // The box: the ray through uv meets sheet i at depth 1 + i * gap, tilted by the rig and the box's own slow sway.
    vec3 rd = camRayDir(uv);
    vec2 slope = rd.xy / max(rd.z, 0.2) * uCamFocal;
    vec2 tilt = 0.34 * vec2(sin(t * 0.29), 0.7 * cos(t * 0.23)) + 0.9 * gSnare * vec2(SND_SNARE_TOGGLE > 0.5 ? 1.0 : -1.0, 0.35);
    tilt *= 1.0 - 0.72 * gMoth * gOpen;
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

    // The great moth's own body and combed antennae, a last cut-out laid on top.
    float whole = gOpen * smoothstep(0.55, 0.95, gMoth);
    if (whole > 0.01) {
        vec2 b0 = mat2(gLean.x, gLean.y, -gLean.y, gLean.x) * (slope * (1.0 + gap * fr) + tilt * gap * (fr - 0.4 * count) - vec2(0.0, 0.06)) / gSize;
        float aa = gPx * 1.5 / gSize;
        for (int i = min(int(uSpawn), 0); i < 2; i++) {
            vec2 b = i == 0 ? b0 + vec2(-0.035, 0.045) : b0;
            float by = clamp(b.y, -0.34, 0.22);
            float ring = cos(b.y * 78.0);
            float d = length(vec2(b.x, b.y - by)) - (0.056 - 0.043 * smoothstep(-0.02, -0.36, by) + 0.016 * smoothstep(0.06, 0.12, by)) * (1.0 + 0.07 * ring * step(b.y, 0.05));
            float al = clamp((b.y - 0.24) / 0.36, 0.0, 1.0);
            float mid = abs(b.x) - 0.03 - 0.30 * al * al;
            float ad = abs(mid) / (1.0 + 1.4 * al);
            float comb = 0.34 + 0.66 * smoothstep(0.35, 0.6, 0.5 + 0.5 * cos((b.y + 0.5 * abs(mid)) * 170.0));
            float an = ad - mix(0.006, 0.040 * sin(3.14159 * clamp(al * 0.95 + 0.03, 0.0, 1.0)), comb);
            if (b.y > 0.24 && b.y < 0.60) d = min(d, an);
            d /= max(whole, 0.05);
            if (i == 0) {
                col *= 1.0 - 0.5 * whole * smoothstep(0.03, -0.01, d);
            } else {
                vec3 fur = mix(tpPaper(mod(turn + 1.0, TP_INKS), 0.0, 0.55), vec3(0.97, 0.90, 0.78), smoothstep(-0.2, 0.7, ring) * step(b.y, 0.05) + step(0.24, b.y));
                // Foil between the bands, a hairy grain over all, and a chevron tooled down the back.
                fur = mix(fur, tpFoil(b * 3.0, 2.0, vec2(b.x * 14.0, ring), 0.0), 0.75 * smoothstep(0.2, -0.5, ring) * step(b.y, 0.20));
                fur *= 0.80 + 0.35 * terraNoise(vec2(b.x * 260.0, (b.y - abs(b.x) * 0.9) * 70.0));
                fur *= 1.0 - 0.45 * (1.0 - smoothstep(0.05, 0.14, abs(fract((b.y + abs(b.x) * 1.3) * 26.0) - 0.5))) * step(b.y, 0.20);
                fur *= 0.62 + 0.62 * smoothstep(0.055, -0.045, b.x + 0.012);
                fur = mix(fur, vec3(1.0, 0.8, 0.4), smoothstep(-0.012, -0.004, d) * 0.7);
                col = mix(col, fur, (1.0 - smoothstep(-aa, aa, d)) * min(whole * 1.5, 1.0));
            }
        }
    }

    col *= 0.94 + 0.08 * clamp(SND_LEVEL, 0.0, 1.5);
    col *= 0.80 + 0.20 * (1.0 - smoothstep(0.7, 2.2, length(uv)));
    fragColor = vec4(grade(col), 1.0);
}
