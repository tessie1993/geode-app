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

// Petal Fern: a jungle of fronds that unroll out of their coils, and on the drop throw themselves open into one great crown.
//
// Fractal family: Barnsley's fern. A frond is its own copy, a little smaller and a little turned, over and over up the stem,
// and one small copy on either side. Small turns give a straight fern, great ones a coil: seen in the logarithm about its
// tip a frond is one and the same strip again and again, so coil and fern are a single formula, met exactly, with nothing
// counted out (frond()). Each leaflet is a frond, and each of its leaflets. Steep close leaflets make a feather, and with
// the gaps grown over it is a leaf.
//
// Each frond lies on a bent sheet of its own, and a ray meets the sheets in turn. Behind them all are crowns without end.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         arches the fronds, the young tips a little later than the stems
//   kick         light runs up every stem, and out through the crowns behind
//   snare        the leaflets fold up along their stems, as a mimosa's do, and spring open again
//   mids         the air: the fronds sway, the crowns behind wind and unwind
//   notes        each leaflet has a note of twelve; the seeds on its back glow
//   hats         dew at the leaflets' tips
//   pitch        how high the light stands
//   build        a stage a bar: the great coil opens, the others after it, ferns turn to feathers, feathers to leaves
//   drop         the fronds swing round into one crown, seen from above, crown in crown behind it
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Spring       how far kick, bass and snare move the fronds
//   TEXTURE  Leaflets     whole leaves to fronds of fronds of fronds
//   FLOW     Unroll       tight coils to long open fronds
//   TONE     Season       through the hues, and from shade to light shining through
//   BUILD    Kind         fern, feather, leaf
//   SPACE    Nearness     in among the leaflets to a view of the whole
//
// Speed runs the clocks. Morph curls the leaflets, Warp and Turbulence stir the air, Formula slides the kind as BUILD does.
// Spawn brings more fronds, Fractal the finest leaflets, Front layer the fronds' size, Back layer the crowns behind.
// Soft shadows deepen the shade under each frond, Escape colour parts the hues from leaflet to leaflet.
//
// Written from scratch; no code was taken from any published shader.

#define FN_TAU 6.2831853
#define FN_INKS 12
#define FN_SHEETS 9
#define FN_LEVELS 4

vec3 gInk[FN_INKS];
// The sheets: where the stem starts, the way it goes, across it, off it; how long it is and how the sheet is bent.
vec3 gO[FN_SHEETS];
vec3 gX[FN_SHEETS];
vec3 gY[FN_SHEETS];
vec3 gZ[FN_SHEETS];
vec4 gBent[FN_SHEETS];      // length, bend along, bend across, which way it coils
vec4 gKind[FN_SHEETS];      // coil, where the stalk ends and the coil begins, kind 0..2, the hue

float gDeep;
float gFold;
float gCurl;
float gRipe;

// What frond() found.
float gCell;       // which leaflet of the stem
float gAlong;      // how far down the stem, 0 the tip
float gStem;       // on a stem or a vein
float gBack;       // across the smallest leaf, -1..1
float gTip;        // near the end of a leaflet
float gSpot;       // on a seed
float gOut;        // how far out along the leaflet, 0 at the stem
float gInner;      // how far from the leaflets within, where a leaf has grown over them
float gRound;      // on a stem, how far to its side
float gSlim;
vec2 gLean;        // which way the surface leans

mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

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

/** The outline of a frond: 0 at its tip (x 0) and at its foot (x 1), 1 about two thirds down. */
float outline(float x) {
    x = clamp(x, 0.0, 1.0);
    return 1.5 * pow(x, 0.62) * sqrt(max(1.0 - x * x * x, 0.0)) * (1.0 - 0.22 * x);
}

/**
 * A frond with its tip at 0 and its foot at (1, 0): how far p is from it, less than 0 on it. px is a pixel.
 * coil: how fast it turns about its tip. stalk: the logarithm of the distance from the tip where the coil lets go.
 */
float frond(vec2 p, float px, float coil, float stalk, float kind, float deep) {
    float feather = 1.0 - abs(clamp(kind, 0.0, 2.0) - 1.0), leaf = smoothstep(1.0, 2.0, kind);
    float scale = 1.0;
    float best = 1e3, stems = 1e3, inner = 1e3;
    float high = mix(0.50, 0.34, feather) * gSlim;
    mat2 M = mat2(1.0, 0.0, 0.0, 1.0);
    float grown = 1.0, seen = 1.0;
    gCell = 0.0; gAlong = 0.0; gBack = 0.0; gTip = 0.0; gSpot = 0.0; gStem = 0.0; gOut = 0.0; gRound = 0.0;
    float across = 0.0;
    for (int i = min(int(uLife), 0); i < FN_LEVELS; i++) {
        // Unroll it: the logarithm about the tip, with the turning taken out.
        float r2 = max(dot(p, p), 1e-9);
        float L = 0.5 * log(r2);
        float th = atan(p.y, p.x);
        float k = 0.35;
        float e = exp(clamp((L - stalk) / k, -30.0, 30.0));
        float b = coil / (1.0 + e);
        float g = coil * ((L - k * log(1.0 + e)) + k * log(1.0 + exp(-stalk / k)));
        float ph = th - g;
        ph -= FN_TAU * floor(ph / FN_TAU + 0.5);
        float wide = 1.0 + b * b;
        float nu = ph / wide;
        float sg = L + b * nu;
        float m = exp(min(sg, 3.0));
        p = m * vec2(cos(nu), sin(nu));
        scale *= exp(min(sg, 3.0) - L) / sqrt(wide);
        M = turn(-(nu - th - atan(b))) * M;
        float side = p.y < 0.0 ? -1.0 : 1.0;
        M = mat2(1.0, 0.0, 0.0, side) * M;
        p.y = abs(p.y);
        float room = 0.94 * tan(min(3.14159 / wide, 1.2)) * max(p.x, 0.0);

        // Its own whole outline, for as long as what is within it is too small to see.
        float h = high;
        float edge = min(h * outline(p.x), max(room, 0.02));
        if (i > 0) {
            // A coil wound finer than the pixels is only a colour.
            float sharp = smoothstep(0.9, 0.35, px * scale / min(h, tan(min(3.14159 / wide, 1.2)) * max(abs(p.x), 0.05)));
            seen *= sharp;
            grown *= sharp;
        }
        float own = max(p.y - edge, max(-p.x, p.x - 1.0)) / scale;
        best = i == 0 ? own : mix(best, own, grown);
        inner = i == 0 ? own : mix(inner, own, seen);
        across = i == 0 ? side * min(p.y / max(edge, 1e-3), 1.0) : mix(across, side * min(p.y / max(edge, 1e-3), 1.0), seen);
        // The stem.
        float thick = (i == 0 ? mix(0.017, 0.011, feather) : 0.020) * (0.25 + p.x);
        float st = max(p.y - thick, max(-p.x, i == 0 ? -1.0 : p.x - 1.06)) / scale;
        st += (1.0 - seen) * 0.05;
        if (st < stems) { stems = st; gRound = side * min(p.y / thick, 1.0); }
        if (i == 0) gAlong = p.x;
        if (i == 1) gOut = clamp(1.0 - p.x, 0.0, 1.0);

        // The leaflets: they stand along the stem at even steps of the logarithm, slanting to the tip.
        float slant = i == 0 ? mix(1.05, 0.62, feather) : 1.0;
        slant = mix(slant, 0.22, gFold * (0.4 + 0.6 * clamp(p.x, 0.0, 1.0)));
        float rho = i == 0 ? mix(mix(0.865, 0.945, feather), 0.90, leaf) : (i == 1 ? 0.84 : 0.80);
        vec2 cs = vec2(cos(slant), sin(slant));
        float lr = log(rho);
        float off = side < 0.0 ? 0.5 : 0.0;
        float r = max(p.x + p.y * cs.x / cs.y, 1e-4);
        float n = max(floor(log(r) / lr - off + 0.5), 1.0);
        float rn = exp(lr * (n + off));
        float roomy = 0.94 * tan(min(3.14159 / wide, 1.2)) * rn;
        float len = max(min(h * outline(rn), roomy), 0.02 * rn) / cs.y;
        if (i == 0) gCell = n + 0.5 * step(side, 0.0) * 13.0;
        // Can the next ones be seen, and are they grown?
        float fine = px * scale / max((1.0 - rho) * rn, 1e-4);
        float more = smoothstep(0.30, 0.10, fine) * clamp(deep - float(i), 0.0, 1.0);
        float next = seen * more;
        if (next <= 0.004 || i == FN_LEVELS - 1) {
            gTip = i > 0 ? smoothstep(0.25, 0.0, p.x) : 0.0;
            // Seeds stand in two rows beside the rib.
            float lx = log(max(p.x, 1e-3)) / log(0.72);
            vec2 s = vec2(0.33 * (fract(lx) - 0.5), (p.y - 0.5 * edge) / max(p.x, 1e-3));
            gSpot = smoothstep(0.10, 0.07, length(s)) * smoothstep(0.10, 0.04, px * scale / max(p.x, 1e-3)) * smoothstep(0.12, 0.2, edge / max(p.x, 1e-3));
            break;
        }
        // Into the leaflet's own frame, its tip at 0.
        vec2 q = p - vec2(rn - cs.x * len, cs.y * len);
        p = vec2(q.x * cs.x - q.y * cs.y, q.x * cs.y + q.y * cs.x) / len;
        M = mat2(cs.x, cs.y, -cs.y, cs.x) * M;
        scale /= len;
        high = mix(0.98, 1.0, leaf) * 0.5 * (1.0 - rho) * rn * cs.y / len;
        high *= i == 0 ? mix(1.0, 0.9, feather) : 0.92;
        // The young ones, near the tip, are still curled.
        coil = gCurl * (i == 0 ? 1.0 : 0.6) * (0.35 + 1.3 * exp(-2.5 * rn)) * (1.0 - 0.8 * feather);
        // They curl only at their very ends, inside the room they have between their neighbours.
        stalk = -1.75;
        seen = next;
        // A leaf is grown over: what is within shows only as its veins.
        grown *= more * (i == 0 ? 1.0 - leaf : 1.0);
    }
    gStem = smoothstep(0.7, -0.7, stems / px);
    gInner = inner;
    gBack = across;
    gLean = vec2(0.0, mix(across, gRound, gStem)) * M;
    return min(best, stems);
}

void plant(int i, vec3 foot, vec3 tip, vec3 face, float bend, float cup, float hand) {
    vec3 x = tip - foot;
    float l = length(x);
    x /= l;
    vec3 y = normalize(face - x * dot(face, x));
    gO[i] = foot;
    gX[i] = x;
    gY[i] = y;
    gZ[i] = cross(x, y);
    gBent[i] = vec4(l, bend / l, cup / l, hand);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float awake = 1.0 - neonQuiet();
    float push = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * awake;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * awake;
    float hat = min(neonSparkle(), 1.0) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float walk = mod(SND_BAR_COUNT, 480.0) + smoothstep(0.0, 1.0, phase);
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP;
    vec3 clock = uSoundTimeSped;
    float c0 = held * smoothstep(0.0, 1.2, climb);
    float c1 = held * smoothstep(1.0, 2.2, climb);
    float c2 = held * smoothstep(2.0, 3.2, climb);
    float c3 = held * smoothstep(3.0, 4.4, climb);

    float tone = 0.9 * (k3 - 0.5) + 0.13 * SND_SECTION_GLIDE - 0.018 * walk + 0.38 * drop;
    for (int i = min(int(uLife), 0); i < FN_INKS; i++) {
        float x = float(i) / float(FN_INKS);
        // Out to the other side of the wheel and back: neighbours are always neighbours in hue.
        float t = tone + 0.62 - 0.21 * (1.0 - cos(FN_TAU * x));
        vec3 c = 0.5 + 0.5 * cos(FN_TAU * (vec3(0.0, 0.33, 0.67) + t));
        c = neonPal(mix(c, c * c * 1.35, 0.75), t);
        gInk[i] = max(mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, 1.55), 0.0);
    }

    // ---- the fronds ----
    gDeep = clamp(0.4 + 3.6 * k1 + clamp(uFractal, 0.0, 1.0) + 0.02 * min(uSteps - 90.0, 0.0), 0.0, 4.0);
    gFold = clamp(0.55 * push * snare, 0.0, 0.9);
    gCurl = 1.4 + 1.2 * sin(0.6 * walk) + 2.0 * neonForm() - 1.0 * c1 - 0.8 * drop;
    float open_ = 2.0 * (k2 - 0.5);
    float slide = 2.0 * clamp(uFormula, 0.0, 1.0) + 3.0 * (k4 - 0.5);
    float air = (0.05 + 0.10 * k0 + 0.10 * mids) * (1.0 + 2.0 * neonFlow());
    float size = (1.0 + 0.35 * uFrontLayer);
    float wheel = 0.25 * clock.y + 0.20 * walk;
    int many = uSpawn > 0.0 ? FN_SHEETS : FN_SHEETS - 1;
    for (int i = min(int(uLife), 0); i < FN_SHEETS; i++) {
        if (i >= many) break;
        float f = float(i);
        vec3 foot, tip, face = vec3(0.0, 0.0, -1.0);
        float hand = 1.0, coil = 5.0, kind = 0.0;
        if (i == 0)      { foot = vec3(-0.55, -1.9, 0.0);  tip = vec3(0.10, 0.30, -0.1); face = vec3(0.25, 0.0, -1.0); coil = 5.2; }
        else if (i == 1) { foot = vec3(1.5, -1.8, 0.5);    tip = vec3(0.95, -0.35, 0.3); face = vec3(-0.5, 0.2, -1.0); hand = -1.0; coil = 4.2; }
        else if (i == 2) { foot = vec3(-2.4, 0.3, -0.7);   tip = vec3(0.2, 1.35, -0.6);  face = vec3(0.1, -0.9, -0.7); hand = -1.0; coil = 3.2; kind = 0.9; }
        else if (i == 3) { foot = vec3(2.6, -0.4, 0.9);    tip = vec3(0.5, 1.3, 1.1);    face = vec3(-0.6, -0.4, -1.0); coil = 2.4; kind = 0.2; }
        else if (i == 4) { foot = vec3(-1.6, -1.6, 1.5);   tip = vec3(-1.25, 1.2, 1.4);  face = vec3(0.6, 0.2, -1.0); coil = 3.4; hand = -1.0; kind = 0.1; }
        else if (i == 5) { foot = vec3(0.6, -1.9, -0.9);   tip = vec3(-1.5, -1.0, -1.0); face = vec3(0.0, 0.8, -0.8); coil = 3.8; hand = -1.0; kind = 0.7; }
        else if (i == 6) { foot = vec3(2.2, 2.0, 2.0);     tip = vec3(0.3, 0.2, 2.2);    face = vec3(-0.2, 0.1, -1.0); coil = 2.8; kind = 0.0; }
        else if (i == 7) { foot = vec3(1.75, -1.75, 0.25);  tip = vec3(-0.05, -1.15, 0.35); face = vec3(0.0, 0.35, -1.0); coil = 2.6; kind = 0.0; }
        else             { foot = vec3(1.9, 1.6, -0.6);    tip = vec3(0.6, 0.55, -0.5);  face = vec3(-0.4, -0.4, -1.0); coil = 4.4; hand = -1.0; }
        // The air: each a little after the one before it.
        float lag = 0.55 * f;
        vec3 sway = air * vec3(sin(0.8 * clock.y - lag), 0.6 * sin(0.63 * clock.y + 1.7 - lag), 0.8 * cos(0.7 * clock.y - lag));
        tip += sway;
        float bend = 0.35 + 0.10 * f * 0.3 + 0.50 * push * (bass - 0.45) * awake;
        // The build unrolls them, the great one first.
        float mine = i == 0 ? c0 : (i < 4 ? c1 : c2);
        coil = coil * (1.0 - 0.30 * open_) - open_ * 0.6 + (i == 0 ? 1.5 : 0.6) * sin(1.5 * walk + 2.6 + f) * (1.0 - mine);
        coil = mix(coil, (i == 0 ? 0.25 : (i == 2 || i == 5 || i == 1 ? 3.4 : 0.9)) + (i == 0 ? 0.15 : 0.5) * sin(0.9 * walk + 2.0 * f) - 1.9 * open_, (i == 0 ? 1.0 : 0.80) * mine);
        kind += slide + (i == 0 ? 0.35 : (i == 2 || i == 5 ? 0.25 : 0.9)) * mix(c2, c3, float(i & 1));
        // The drop: all round one middle.
        float d = smoothstep(0.0, 1.0, clamp(1.5 * drop - 0.055 * f, 0.0, 1.0));
        if (d > 0.0) {
            bool in_ = (i & 1) == 1;
            float a = FN_TAU * f / float(many) + wheel;
            vec3 way = vec3(cos(a), sin(a), 0.0);
            float lift = in_ ? 0.55 : 0.15;
            lift += 0.20 * sin(1.5708 * walk) + 0.2 * push * (bass - 0.45) * awake;
            foot = mix(foot, 0.10 * way + vec3(0.0, 0.0, in_ ? 0.25 : 0.55), d);
            tip = mix(tip, (in_ ? 1.55 : 2.05) * way + vec3(0.0, 0.0, -lift) + 0.6 * sway, d);
            face = mix(face, vec3(0.45 * way.xy, -1.0), d);
            coil = mix(coil, (in_ ? 2.6 : 1.3) + (0.4 + k0) * sin(0.7854 * walk + 1.5 * f) - 1.8 * open_, d);
            kind = mix(kind, slide + (in_ ? 0.9 : 0.0), d);
            bend = mix(bend, 0.55, d);
            hand = mix(hand, 1.0, d) < 0.0 ? -1.0 : 1.0;
        }
        foot *= size; tip *= size;
        plant(i, foot, tip, face, bend, 0.25, hand);
        gKind[i] = vec4(max(coil, 0.0), -0.25 - 0.55 * (1.0 - mine) * (1.0 - d), clamp(kind, 0.0, 2.0), (i % 3 == 1 ? 0.36 : (i % 3 == 2 ? 0.14 : 0.0)) + 0.012 * f);
    }

    // ---- the eye ----
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float az = 0.62 * sin(0.85 * walk + 0.10 * clock.y) * (1.0 - 0.7 * drop);
    float el = 0.24 * sin(0.95 * walk + 1.0) * (1.0 - 0.5 * drop);
    float dist = (2.85 + 0.75 * sin(1.9 * walk + 1.9) * (1.0 - 0.6 * drop) - 0.35 * c1 + 0.5 * c3 + 0.10 * drop) * exp2(1.5 * (k5 - 0.5));
    dist *= mix(1.30, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.22 * uCamDolly) * uCamFocal / 1.6;
    vec3 aim = vec3(0.50 * sin(1.5 * walk + 2.2), 0.10 + 0.32 * sin(1.2 * walk + 1.0), 0.0) * (1.0 - drop);
    vec3 F = vec3(sin(az) * cos(el), sin(el), cos(az) * cos(el));
    vec3 X = normalize(cross(vec3(0.0, 1.0, 0.0), F));
    mat3 B = mat3(X, cross(F, X), F);
    vec3 ro = aim - F * dist + 0.12 * vec3(clamp(uCamPos.xy, -1.5, 1.5), 0.0);
    vec3 rd = normalize(B * uCamBasis * vec3(uv, uCamFocal));
    float px = 1.3 / (uResolution.y * max(uCamFocal, 0.2));
    // The light.
    vec3 sun = normalize(vec3(-0.55, 0.35 + 0.8 * clamp(SND_PITCH_HEIGHT, 0.0, 1.0), -0.35 + 0.9 * k3 * 0.6));

    // Where the ray meets each sheet.
    float T[FN_SHEETS];
    for (int i = min(int(uLife), 0); i < FN_SHEETS; i++) {
        T[i] = 1e3;
        if (i >= many) continue;
        vec3 w = ro - gO[i];
        vec3 o = vec3(dot(w, gX[i]), dot(w, gY[i]), dot(w, gZ[i]));
        vec3 d = vec3(dot(rd, gX[i]), dot(rd, gY[i]), dot(rd, gZ[i]));
        vec4 s = gBent[i];
        float h = o.x - 0.5 * s.x;
        // y + bend (x - l/2)^2 - bend l^2/4 + cup z^2 = 0
        float A = s.y * d.x * d.x + s.z * d.z * d.z;
        float Bq = d.y + 2.0 * s.y * h * d.x + 2.0 * s.z * o.z * d.z;
        float C = o.y + s.y * (h * h - 0.25 * s.x * s.x) + s.z * o.z * o.z;
        float q = Bq * Bq - 4.0 * A * C;
        if (q < 0.0) continue;
        q = -0.5 * (Bq + (Bq < 0.0 ? -1.0 : 1.0) * sqrt(q));
        float t = C / q;
        if (t < 0.15) t = 1e3;
        vec2 at = o.xz + t * d.xz;
        if (at.x < -0.35 * s.x || at.x > 1.75 * s.x || abs(at.y) > 0.95 * s.x) continue;
        T[i] = t;
    }

    vec3 col = vec3(0.0);
    float see = 1.0, last = 0.0;
    float run = sqrt(kick);
    int crown = 0;
    float stir = 0.25 * clock.y + 0.1 * clock.x;
    // Each sheet, the nearest first; then the two crowns behind.
    for (int j = min(int(uLife), 0); j < FN_SHEETS + 2; j++) {
        float t = 1e3;
        int who = -1;
        for (int i = 0; i < FN_SHEETS; i++) if (T[i] > last && T[i] < t) { t = T[i]; who = i; }
        vec2 p;
        float w = px, turns = 1.0;
        vec4 kind = vec4(0.0);
        float deep = gDeep;
        float far_ = 0.0, share = 1.0, ringAt = 0.0;
        vec3 n = -rd, sx = X, sz = B[1];
        if (who >= 0) {
            last = t;
            vec3 at = ro + rd * t - gO[who];
            vec4 s = gBent[who];
            kind = gKind[who];
            vec2 z = vec2(dot(at, gX[who]), dot(at, gZ[who]));
            // A sheet's own way up; the coil swings the way of its hand.
            n = normalize(gY[who] + 2.0 * s.y * (z.x - 0.5 * s.x) * gX[who] + 2.0 * s.z * z.y * gZ[who]);
            p = vec2(s.x - z.x, z.y * s.w) / s.x;
            w = px * t / s.x / sqrt(max(abs(dot(n, rd)), 0.15));
            sx = -gX[who];
            sz = gZ[who] * s.w;
        } else {
            // Crowns behind crowns, without end, coming nearer.
            if (see < 0.02) break;
            far_ = 1.0;
            last = 1e4;
            float k = 0.5 * float(crown);
            crown++;
            float zoom = fract(0.055 * walk + 0.02 * clock.x + k);
            share = smoothstep(0.0, 0.35, zoom) * smoothstep(1.0, 0.65, zoom);
            vec2 q = rd.xy / max(rd.z, 0.25);
            for (int e = 0; e < 2; e++) q += (0.05 + 0.14 * neonFlow() + 0.10 * neonChaos()) * sin(2.6 * q.yx + vec2(stir, 1.3 - stir) + float(e));
            ringAt = length(q);
            float s = exp2(3.0 * zoom - 1.6) * (1.0 + 0.4 * uBackLayer);
            q /= s;
            float r = length(q);
            q = turn(0.5 * r * sin(0.5 * walk) + (k - 0.25) * 2.0 * wheel) * q;
            float a = atan(q.y, q.x), sec = FN_TAU / 7.0;
            float id = floor(a / sec + 0.5);
            q = r * vec2(cos(a - id * sec), sin(a - id * sec));
            p = vec2(1.0 - q.x, q.y);
            w = 2.0 * px / s;
            kind = vec4(0.30 + 0.25 * sin(0.45 * walk + 3.0 * k), -0.6, clamp(slide + 0.55 + 0.45 * sin(0.5 * walk + 6.0 * k), 0.0, 1.9), 0.66 + 0.08 * k);
            deep = min(gDeep, 2.0);
            // Two fronds side by side fade before they would cut each other.
            share *= smoothstep(0.0, 0.10, r * (0.5 * sec - abs(a - id * sec)));
        }
        gSlim = far_ > 0.5 ? 0.85 : 1.0;
        float d = frond(p, w, kind.x, kind.y, kind.z, deep);
        float a = smoothstep(0.8, -0.8, d / w);
        vec3 c = vec3(0.0);
        float hue = kind.w + 0.10 * gAlong + 0.018 * sin(1.9 * gCell) + uEscapeColor * (0.16 * gOut + 0.10 * gBack);
        float note = sndChroma(mod(gCell, 12.0));
        note = note * note * note * awake * smoothstep(0.02, 0.35, SND_LEVEL);
        // The kick's light: up the stem from the foot, and out through the crowns.
        float rr = far_ > 0.5 ? ringAt : 1.25 - length(p);
        float ring = rr - 1.9 * (1.0 - run);
        ring = exp(-14.0 * ring * ring) * smoothstep(0.0, 0.5, kick) * push;
        if (a > 0.003) {
            // The leaflets are rounded, so each has a light and a dark side.
            vec3 m = normalize(n + 0.75 * (gLean.x * sx + gLean.y * sz) * (dot(n, rd) < 0.0 ? 1.0 : -1.0));
            if (dot(m, rd) > 0.0) m = -m;
            float ndl = dot(m, sun);
            float lit = max(ndl, 0.0), through = max(-ndl, 0.0);
            float ndv = max(-dot(m, rd), 0.0);
            // Dark at the stem, bright to the tip, and the two halves of a leaf not quite one colour.
            float in_ = smoothstep(1.0, -1.0, gInner / w);
            float out_ = smoothstep(0.0, 0.9, gOut);
            float glow_ = through * (0.4 + 1.2 * k3);
            lit = 0.36 + 0.74 * lit;
            vec3 deep_ = ink(hue - 0.05 + 0.05 * gBack), gay = ink(hue + 0.13 + 0.06 * gBack);
            vec3 body = mix(deep_ * deep_ * 0.7, gay, out_);
            c = body * (0.95 * lit + 0.65 * glow_) * mix(0.55, 1.0, out_);
            c = mix(deep_ * deep_ * (0.35 * lit + 0.55 * glow_), c, in_);
            float edge = smoothstep(-2.6, -0.5, max(gInner, d) / w) * (1.0 - gStem);
            c += ink(hue + 0.33) * edge * (0.08 + 0.42 * lit);
            float ribs = 0.72 + 0.28 * cos(34.0 * log(max(gAlong, 1e-3)));
            c = mix(c, ink(hue + 0.36) * (0.06 + 0.78 * lit) * ribs, 0.94 * gStem);
            c += ink(hue + 0.36) * gSpot * (0.15 + 1.6 * note);
            c += gay * note * out_ * (0.10 + 0.40 * edge);
            c += mix(ink(hue + 0.36), vec3(1.0, 0.97, 0.9), 0.35) * gTip * (0.05 + 0.9 * hat);
            c += vec3(1.0, 0.97, 0.9) * 0.35 * pow(max(dot(reflect(rd, m), sun), 0.0), 24.0);
            c += ink(hue + 0.40) * ring * (0.5 + 0.9 * gStem);
        }
        if (far_ > 0.5) {
            c *= 0.75 * (1.0 + 0.5 * uBackLayer);
            a *= share;
            col += see * a * c;
            see *= 1.0 - 0.85 * a;
            if (crown > 1) break;
        } else {
            float fog = exp(-0.10 * max(t - dist + 0.8, 0.0) * max(t - dist + 0.8, 0.0));
            c = mix(ink(0.62) * 0.10, c, fog);
            col += see * a * c;
            // What is just behind a frond stands in its shade.
            float shade = 1.0 - (0.22 + 0.5 * uShadow) * smoothstep(0.10, -0.02, d);
            see *= (1.0 - a) * shade;
        }
    }
    // The light between: a slow glow in the air.
    vec2 q = rd.xy / max(rd.z, 0.25) * 1.5;
    for (int e = 0; e < 3; e++) q += (0.55 + 0.4 * neonFlow()) * sin(1.7 * q.yx + vec2(stir + float(e), 1.7 - 0.8 * stir));
    float v = sin(2.0 * q.x) * sin(1.7 * q.y);
    float line = abs(fract(3.0 * v + 0.2 * stir) - 0.5);
    col += see * (ink(0.70 + 0.10 * v) * (0.16 + 0.14 * v) + ink(0.84) * 0.30 * smoothstep(0.12, 0.0, line));
    col *= mix(1.0, neonGlow(), 0.8);
    fragColor = vec4(neonFinish(col, 1.15), 1.0);
}
