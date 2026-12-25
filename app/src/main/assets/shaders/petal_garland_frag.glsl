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
//#include lib_shade

// Petal Garland: garlands hung from garlands hung from garlands, ring inside ring for ever.
//
// Fractal family: a substitution of curves. A chain between two nails takes the one shape gravity gives it, the catenary. Drive
// nails into that chain and hang smaller chains from it, and from those smaller ones still; and set the whole ring of them into
// a ring half as large again, without end inward or outward. The flowers at the nails repeat it once more: petals in rows, every
// row a smaller likeness of the one outside it, down to the heart. The curtain behind is gathered by the same law.
//
// GRAVITY is what plays. A chain swings from its nails, and what hangs from it swings after it, later and wider at every step.
// At the drop gravity turns over: a chain that stands instead of hangs is the perfect arch, so the bowl of garlands becomes a
// dome of arcades, and the eye falls through the middle and looks up into it.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         weighs on the chains: they hang deeper
//   kick         throws the chains to one side, the next kick to the other, the small ones after the great; a ring of light runs outward
//   snare        plucks the chains like strings
//   mids         the width of the swing they keep up in the bars' own time
//   notes        each flower has its note and lights with it
//   hats         the lamps and the petals' tips
//   pitch        the height of the light
//   build        a bar at a time down into the bowl, the chains drawn tighter
//   drop         gravity turns over: arches, a dome of them, seen from under it
//   section      another side of the ring, the next hues
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Swell        how hard the beat swells the flowers and plucks the chains
//   TEXTURE  Petal rows   smooth buds on plain cord .. deep rows of petals, strings of florets
//   FLOW     Swing        hanging still .. swinging wide
//   TONE     Season       the hues
//   BUILD    Garlands     a few taut chains .. deep ones with every chain hung from it grown
//   SPACE    Nearness     the whole bowl .. in among the flowers
//
// Speed runs the clocks. Morph deepens the sag, Formula draws the chains to points, Turbulence sets every chain swinging in its
// own time, Warp ripples the curtain, Fractal grows the smallest chains, Front layer the flowers, Back layer the curtain's folds,
// Shadow the dark between things, Escape colour runs the hues from ring to ring. Written from scratch.

#define GA_TAU 6.2831853
#define GA_STEPS 90
#define GA_INKS 16
#define GA_LOG 0.4055        // ln 1.5: each ring is so much smaller than the one outside it
#define GA_SWAGS 6.0

vec3 gInk[GA_INKS];
float gT;
float gGrav;       // 1 hangs, -1 stands
float gRise;       // how steeply ring follows ring
float gCrawl, gCrawlAt;
float gSag;
float gSlack;
float gSwing;
float gFine;       // how much of the last generation has grown
float gPluck;
float gRing, gRingOn;
float gFlower, gBead, gFrill;
float gTurn;
float gFace;       // how the flowers look, up and in or down and in
float gSince, gHit, gBeat;     // since the last hit (0..1), how hard and to which side it threw the chains, and the bars' own swing
float gLamp, gClear, gRelief, gOwn;
vec3 gEye;

// what map() found
float mKind;       // 0 chain, 1 flower, 2 drop
float mName, mGen;
vec3 mAt;
float mSize;
float mScale, mRing, mHalo;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    c = c * c * (3.0 - 2.0 * c);
    d = d * d * (3.0 - 2.0 * d);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c + mat4x3(gInk[12], gInk[13], gInk[14], gInk[15]) * d;
}

/** A chain between two nails one apart, 0 at the nails and 1 at its lowest: its depth there, and how fast that changes. */
vec2 chain(float f) {
    float u = 2.0 * f - 1.0;
    float e = exp(gSlack * u), i = 1.0 / e;
    float c = 0.5 * (e + i), s = 0.5 * (e - i);
    float C = cosh(gSlack);
    return vec2(C - c, -2.0 * gSlack * s) / (C - 1.0);
}

/** A flower that looks along z, full to the heart: rows of petals, each row the one outside it over again, smaller. at: how far out
 *  on its petal, across it, which row, and how deep it lies. */
float flower(vec3 q, float size, float many, float open_, float turn, out vec3 at) {
    q.z *= 1.35;
    float r = length(q);
    float rho = length(q.xy) / max(r + q.z, 1e-5);
    float a = (atan(q.y, q.x + 1e-6) + turn) / GA_TAU * many;
    float K = many * 0.125;
    float v = log(max(rho, 1e-3)) * K;
    float h = 0.0;
    at = vec3(0.0);
    for (int i = 0; i < 2; i++) {
        float fi = 0.5 * float(i);
        float row = floor(v + fi), y = v + fi - row;
        float x = 2.0 * abs(fract(a + fi + 0.25 * row) - 0.5);
        float tip = y + 0.62 * x * x * x;
        // Hollow along the middle, curled up at the tip.
        float e = (0.22 + 0.78 * y * sqrt(y)) * smoothstep(1.0, 0.80, tip) * (0.86 + 0.30 * x * x - 0.34 * x * x * x * x);
        if (e > h) { h = e; at = vec3(tip, x, row - fi); }
    }
    h *= smoothstep(3.2, 1.3, rho);
    float body = size * (mix(0.52, 0.44, open_) + (0.22 + 0.32 * open_) * min(gRelief, 1.2) * h * smoothstep(0.0, 0.45, rho));
    return (r - body) * 0.55;
}

/** Ring in ring in ring of garlands, and on every one of them chains hung from its chain, and chains from those. */
float map(vec3 p) {
    float r = length(p.xz);
    float l = log(max(r, 1e-4)) / GA_LOG - gCrawl;
    float ring = floor(l + 0.5);
    float s = exp((ring + gCrawl) * GA_LOG);
    float id = ring - gCrawlAt;
    float wall = min(r - s * 0.8165, s * 1.2247 - r);
    float wave = gRingOn * exp(-2.5 * (l + gCrawl - gRing) * (l + gCrawl - gRing));

    mHalo = 1e3;
    vec3 q = p / s;
    float R = r / s;
    float ang = atan(p.z, p.x) / GA_TAU + 0.5 / GA_SWAGS * id + gTurn * (mod(id, 2.0) < 0.5 ? 1.0 : -1.0);
    float x = ang * GA_SWAGS;
    float arc = GA_TAU / GA_SWAGS * R;          // how long one swag is, along the ring
    float y = gRise;                            // the ring the first nails are in
    float dr = R - 1.0;
    float slope = 0.0, lean = 0.0;             // how fast the chain above goes down here, and out
    float drop = gSag * (1.0 + 0.5 * wave);
    float many = 1.0;
    float d = 1e3;
    // All of it lies between two cones; far from them no ring need be looked at.
    float deep = 2.0 * abs(gSag);
    float hi = (gRise + 0.24 + deep * max(-gGrav, 0.0)) / 0.80, lo = (gRise - 0.24 - deep * max(gGrav, 0.0)) / 0.80;
    float cone = max((p.y - hi * r) / sqrt(1.0 + hi * hi), (lo * r - p.y) / sqrt(1.0 + lo * lo));
    mKind = -1.0;
    if (cone > 0.12 * s) return cone;
    for (int k = 0; k < 3; k++) {
        float fk = float(k);
        float u = x * many;
        float n = floor(u), f = u - n;
        float grown = k == 2 ? gFine : 1.0;
        vec2 c = chain(f);
        // It swings, and what hangs from it swings after it.
        float name = n + 7.0 * id + 31.0 * fk;
        // A hit throws it to one side, the next to the other, and it swings out; each lesser chain starts later, goes wider and
        // is quicker about it, being shorter.
        float late = gSince - 0.06 * abs(l + gCrawl) - 0.13 * fk;
        float thrown = gHit * (1.0 + 0.7 * fk) * sin((5.5 + 2.5 * fk) * late) * smoothstep(0.0, 0.10, late);
        float sway = gSwing * (1.0 + 0.45 * fk) * (0.55 * sin(GA_TAU * 0.5 * gBeat - 0.9 * fk + 0.5 * id + 0.3 * sin(name)) + 0.45 * sin(1.1 * gT - 0.9 * fk + 1.3 * id + (0.5 + 1.8 * gOwn) * sin(name))) + thrown;
        sway = 1.1 * sin(sway / 1.1);
        float pluck = gPluck * 0.05 * sin(GA_TAU * 1.5 * f) * sin(3.0 * gT + name) / (1.0 + fk);
        float hang = drop * c.x * grown * (1.0 + 0.35 * thrown);
        // First the flower at the nail, on the chain it hangs from.
        float nn = floor(u + 0.5), g = u - nn;
        float size = gFlower * (k == 0 ? 0.215 : k == 1 ? 0.112 : 0.052) * grown * (1.0 + 0.35 * wave);
        if (size > 0.004) {
            float who = nn + 5.0 * id + 13.0 * fk;
            vec3 at = vec3(0.0);
            vec3 e = vec3(g / many * arc, q.y - (k == 0 ? y : y - slope * g / many), dr + (k == 0 ? 0.0 : lean * g / many));
                        float out_ = mod(nn, 2.0) < 0.5 ? 1.0 : -1.0;
            e.xz = mat2(0.93, 0.36 * out_, -0.36 * out_, 0.93) * e.xz;
            float cc = 0.72, ss = 0.69 * gFace;
            e.yz = mat2(cc, -ss, ss, cc) * e.yz;
            float bound = length(e) - size * 1.08;
            float fd = bound > 0.25 * size ? bound + 0.05 * size : flower(e, size, k == 0 ? 11.0 : k == 1 ? 8.0 : 6.0, clamp(0.5 + 0.35 * sin(0.4 * gT + who) + 0.6 * wave, 0.0, 1.0), who + 0.12 * gT, at);
            if (fd < d) { d = fd; mKind = 1.0; mName = who; mGen = fk; mAt = at; mSize = size; }
        }
        float y0 = y - (k == 0 ? 0.0 : slope * (f - 0.5) / many);
        y -= gGrav * hang * cos(sway);
        dr -= hang * sin(sway) + pluck;
        slope += -gGrav * drop * c.y * grown * many * cos(sway);
        lean += drop * c.y * grown * many * sin(sway);
        // The chain runs slantwise here: what counts is how far it is across.
        vec3 run = normalize(vec3(arc, slope, lean));
        vec3 o = vec3(0.0, q.y - y, dr);
        o -= run * dot(o, run);
        float turned = atan(o.z, o.y) / GA_TAU;
        // A string of small blooms: beads, frilled.
        float beads = (k == 0 ? 26.0 : k == 1 ? 11.0 : 6.0);
        float b0 = f * beads, b = abs(fract(b0) - 0.5) * 2.0;
        // Florets all round it, set like the scales of a cone.
        vec2 fl = vec2(b0 * 2.0 + turned * 5.0, b0 * 2.0 - turned * 5.0);
        fl = fract(fl) - 0.5;
        float tuft = sqrt(max(1.0 - 2.2 * dot(fl, fl), 0.0));
        float thick = gBead * (k == 0 ? 0.018 : k == 1 ? 0.0105 : 0.0062) * (0.72 + 0.28 * sqrt(max(1.0 - b * b, 0.0)) + 0.75 * gRelief * tuft) * grown;
        float cd = (length(o) - thick) * 0.80;
        if (cd < d) { d = cd; mKind = 0.0; mName = name; mGen = fk; mAt = vec3(f, b, tuft); mSize = thick; }
        // From its lowest a drop of light.
        if (k < 2) {
            float rad = (k == 0 ? 0.030 : 0.013) * gLamp * (1.0 + 0.3 * wave);
            float low = gGrav * drop * grown * (1.0 + 0.35 * thrown);
            vec3 e = vec3((f - 0.5) / many * arc, q.y - (y0 - low * cos(sway)) + gGrav * rad * 1.9, dr);
            e.y *= 0.75;
            float ld = length(e) - rad;
            mHalo = min(mHalo, ld * s);
            if (ld < d) { d = ld; mKind = 2.0; mName = name; mGen = fk; mAt = e / rad; }
        }
        drop *= k == 0 ? 0.55 : 0.42;
        many *= k == 0 ? 4.0 : 3.0;
    }
    mScale = s; mRing = id;
    d = max(d * s, gClear - length(p - gEye));
    return min(d, max(wall, 0.0) + 0.025 * s);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = max(neonSparkle(), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    float climb = SND_CLIMB, held = SND_IN_BUILD, open_ = SND_IN_DROP;
    float swing = SND_BAR_COUNT + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float tight = 1.0 - exp(-0.45 * climb);
    gT = 0.8 * uSoundTimeSped.x + 0.6 * uSoundTimeSped.y;

    float tone = 0.8 * (k3 - 0.5) + 0.012 * gT - 0.20 + 0.15 * SND_SECTION_GLIDE + 0.030 * climb - 0.34 * open_;
    for (int i = 0; i < GA_INKS; i++) {
        // Flowers and strings from one side of the wheel, the curtains from the other, and those turn slowly.
        float x = float(i) / float(GA_INKS);
        float back_ = smoothstep(0.60, 0.68, x) * smoothstep(0.98, 0.90, x);
        float t = mix(tone + 0.80 + 0.44 * (x < 0.60 ? x / 0.55 : (1.0 - x) / 0.40), 1.33 + 0.3 * (k3 - 0.5) + 0.09 * sin(3.0 * tone + 1.0), back_);
        vec3 c = 0.5 + 0.5 * cos(GA_TAU * (vec3(0.02, 0.35, 0.65) + t));
        c = mix(c, c * c * 1.35, 0.6);
        gInk[i] = neonPal(c, t);
    }

    float high = mix(0.4, clamp(SND_PITCH_HEIGHT, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));
    float over = smoothstep(0.0, 1.0, open_);
    gGrav = mix(1.0, -1.0, over);
    gRise = mix(0.55 + 0.25 * tight, -1.05, over);
    gCrawl = 0.045 * gT + 1.5 * over;
    gCrawlAt = floor(gCrawl); gCrawl -= gCrawlAt;
    gSag = (0.20 + 0.32 * k4) * (0.85 + 0.35 * neonForm()) + 0.10 * (bass - 0.4) * pulse - 0.10 * held * tight;
    gSlack = 1.8 - 0.8 * tight * held + 2.2 * clamp(uFormula, 0.0, 1.0);
    gSwing = (0.10 + 0.30 * k2) * (0.6 + 0.8 * mids);
    gFine = smoothstep(0.0, 0.6, k4 + 0.5 * clamp(uFractal, 0.0, 1.0));
    gRelief = 0.15 + 1.3 * k1;
    gPluck = snare * pulse;
    gSince = 1.0 - sqrt(kick);
    gHit = (0.35 + 0.75 * k2) * pulse * (1.0 - gSince) * smoothstep(0.02, 0.20, kick) * (SND_KICK_TOGGLE < 0.5 ? -1.0 : 1.0);
    gBeat = swing;
    gRing = mix(-6.0, 4.0, 1.0 - sqrt(kick));
    gRingOn = pulse * smoothstep(0.02, 0.30, kick) * smoothstep(1.0, 0.75, kick);
    gFlower = 0.95 + 0.35 * uFrontLayer; gBead = 0.8 + 0.4 * k4; gLamp = 1.0;
    gTurn = 0.006 * gT; gOwn = neonChaos();
    gFace = mix(1.0, -0.6, over);

    float narrow = clamp(uSceneView.x, 0.4, 1.0);
    float way = 0.15 * gT + 0.6 * SND_SECTION_GLIDE;
    float bow = 0.5 - 0.5 * cos(0.62 * swing - 1.6);
    vec3 side = vec3(sin(way), 0.0, cos(way));
    float rad = mix(2.5, 1.5, bow), tallAt = mix(1.85, 2.6, bow), aim = mix(0.95, 0.35, bow), ahead = 0.0;
    // The build: down into the bowl a bar at a time, till the garlands stand all round.
    rad = mix(rad, 1.5 - 1.25 * tight, held);
    tallAt = mix(tallAt, 2.5 - 1.05 * tight, held);
    aim = mix(aim, 0.3 + 0.75 * tight, held);
    ahead = -1.5 * tight * held;
    // The drop: through the middle, and look up.
    float go = smoothstep(0.0, 0.65, open_), turn_ = smoothstep(0.25, 1.0, open_);
    float a2 = way + 0.35 * swing;
    vec3 ro = mix(rad * side + vec3(0.0, tallAt, 0.0), vec3(0.8 * sin(a2), -2.35, 0.8 * cos(a2)), go);
    vec3 ta = mix(ahead * side + vec3(0.25 * sin(1.7 * way), aim, 0.0), vec3(-0.5 * sin(a2), -1.15 + 0.2 * sin(0.8 * swing), -0.5 * cos(a2)), turn_);
    float near_ = exp2(0.9 * (0.5 - k5));
    ro = mix(ta, ro, near_);
    ro *= mix(1.22, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.2 * uCamDolly);
    gEye = ro; gClear = 0.45;
    vec3 fw = normalize(ta - ro);
    vec3 rt = normalize(cross(fw, vec3(0.05, 1.0, 0.1)));
    vec3 up = cross(rt, fw);
    float foc = uCamFocal * 0.7;
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, foc)));
    float px1 = 2.0 / (uResolution.y * max(foc, 0.2));

    float t = 0.02, d = 0.0;
    bool hit = false;
    int look = 0;
    vec3 N = vec3(0.0), P = ro;
    float kind = 0.0, name = 0.0, gen = 0.0, sc = 1.0, ring = 0.0;
    vec3 at = vec3(0.0);
    float halo = 0.0, ao = 1.0, size = 1.0;
    int most = int(clamp(uSteps * 0.7, 30.0, float(GA_STEPS)));
    for (int i = min(int(uSpawn), 0); i < GA_STEPS + 6; i++) {
        vec3 q = P;
        if (look == 0) q = ro + rd * t;
        else {
            int j = look - 1;
            vec3 e = look == 5 ? vec3(0.0) : 2.0 * vec3(float(((j + 3) >> 1) & 1), float((j >> 1) & 1), float(j & 1)) - 1.0;
            d = map(look == 5 ? P + N * 0.09 * sc : P + e * 0.0006 * t);
            N += e * d;
            if (look == 5) { ao = clamp(d / (0.09 * sc), 0.0, 1.0); break; }
            if (look == 4) N = normalize(N);
            look++;
            continue;
        }
        d = map(q);
        if (d < 0.6 * px1 * t) {
            hit = true; P = q; look = 1;
            kind = mKind; name = mName; gen = mGen; at = mAt; sc = mScale; ring = mRing; size = mSize;
            continue;
        }
        halo += 0.0016 / (0.02 + mHalo * mHalo * 60.0) * min(d, 0.3);
        t += d * 0.9;
        if (t > 14.0 || i >= most) break;
    }
    // Behind it all hang curtains, gathered like the garlands: swags of swags, row over row to the zenith and the pit.
    vec3 w = rd;
    for (int i = 0; i < 2; i++) w += (0.05 + 0.13 * k2 + 0.10 * neonFlow()) * sin(w.yzx * (2.2 + 1.7 * float(i)) + vec3(0.0, 2.1, 4.2) + 0.11 * gT * (i == 1 ? -1.0 : 1.0));
    float flat_ = length(w.xz);
    float x6 = atan(w.z, w.x) / GA_TAU * GA_SWAGS + 0.02 * gT;
    float rows = 1.9 * asinh(w.y / max(flat_, 0.02)) - 0.10 * gT * 0.5;
    rows += gGrav * gSag * 1.9 * (chain(fract(x6)).x + 0.42 * chain(fract(4.0 * x6)).x + 0.16 * chain(fract(12.0 * x6)).x * smoothstep(0.1, 0.4, flat_));
    float aw = 1.9 * px1 / max(flat_, 0.02);
    vec3 air = vec3(0.0);
    float lit = 1.0, big = 1.0;
    // Three curtains, one behind the other, each with twice the swags; every one gathered in pleats and hemmed with beads.
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float ry = 0.8 * rows * big + 0.37 * fi + 0.03 * gT * fi, rx = x6 * big;
        ry += 0.30 * gGrav * chain(fract(rx + 0.5 * mod(floor(ry), 2.0))).x * step(0.5, fi);
        float row = floor(ry), fall = ry - row;
        float fold = 5.0 * rx + 0.5 * mod(row, 2.0) + (0.3 + 0.5 * clamp(uBackLayer, 0.0, 1.0)) * sin(2.6 * fall + 1.7 * row);
        float pleat = 0.5 + 0.5 * cos(GA_TAU * fold), fine = 0.5 + 0.5 * cos(GA_TAU * (3.0 * fold + 0.5 * fall));
        float seen = smoothstep(0.6, 0.12, aw * big * 6.0);
        pleat = mix(0.5, pleat, seen); fine = mix(0.5, fine, smoothstep(0.6, 0.12, aw * big * 18.0));
        vec3 a1 = ink(0.72 + 0.035 * sin(1.7 * row + 2.0 * fi) + 0.07 * fall + 0.03 * fi);
        vec3 cloth = a1 * a1 * (0.22 + 0.95 * fall * fall) * (0.30 + 0.70 * pleat) * (0.7 + 0.3 * fine);
        // Embroidery: the same swags in thread, row under row, and a knot at each nail.
        float gx = 4.0 * rx + 0.5 * mod(row, 2.0), gy = 6.0 * fall - 0.9 * chain(fract(gx)).x;
        float thr_ = abs(fract(gy) - 0.5) * 2.0, wide = 7.0 * aw * big;
        float fold2 = smoothstep(0.7, 0.2, wide);
        cloth += ink(0.86 + 0.05 * row - 0.10 * fi) * smoothstep(0.80 - wide, 1.0, thr_) * (0.12 + 0.40 * k1) * (0.4 + 0.6 * pleat) * fold2;
        vec2 knot = vec2((fract(gx + 0.5) - 0.5) * 3.0, fract(gy) - 0.5);
        cloth += ink(0.10 + 0.16 * sin(1.3 * row)) * smoothstep(0.32, 0.10, length(knot)) * 0.35 * k1 * fold2 * (0.5 + 1.5 * hat);
        vec2 pearl = vec2(fract(20.0 * rx) - 0.5, (fall - 0.92) * 8.0);
        float drop_ = sqrt(max(1.0 - 5.0 * dot(pearl, pearl), 0.0)) * seen;
        cloth += ink(0.30 + 0.16 * sin(1.3 * row + fi)) * smoothstep(0.05, 0.45, flat_) * (0.50 * drop_ * drop_ * drop_ + 0.30 * smoothstep(0.03 + aw * big, 0.0, abs(fall - 0.80)) * seen) * (1.0 + 1.2 * hat);
        // It hangs in points; through the gaps the next one shows.
        float solid = i == 2 ? 1.0 : smoothstep(0.0, 0.05 + aw * big, fall - 0.42 - 0.22 * sin(GA_TAU * rx));
        air += lit * solid * cloth;
        lit *= (1.0 - solid) * mix(0.55, 0.9, smoothstep(0.2, -0.2, fall - 0.42 - 0.22 * sin(GA_TAU * rx)));
        big *= 2.0;
    }
    air *= mix(1.0, 0.35, smoothstep(0.25, 0.04, flat_));

    vec3 col = air;
    if (hit) {
        N = normalize(N);
        if (dot(N, rd) > 0.0) N = -N;
        vec3 L = normalize(vec3(cos(0.21 * gT), 0.5 + high, sin(0.21 * gT)));
        float key = 0.5 + 0.5 * dot(N, L);
        key *= key;
        float up_ = 0.5 - 0.5 * N.y * gGrav;            // lit from under, by the lamps
        float ndv = clamp(dot(N, -rd), 0.0, 1.0), rim = pow(1.0 - ndv, 3.0);
        float sp = pow(max(dot(N, normalize(L - rd)), 0.0), 60.0);
        float l = log(length(P.xz)) / GA_LOG;
        float wave = gRingOn * exp(-2.5 * (l - gRing) * (l - gRing));
        float note = sndChroma(mod(name * 7.0, 12.0));
        note *= note * live;
        float own = 0.04 + 0.30 * (0.5 + 0.5 * sin(1.1 * ring + 1.5 * gen + 1.3 * sin(name) + 0.1 * gT)) + shadeEscape(0.5 + 0.5 * sin(0.8 * ring));
        float aa = px1 * t / (max(size, 1e-3) * sc);
        ao = mix(1.0, ao, 0.55 + 0.45 * clamp(uShadow, 0.0, 1.0));
        if (kind < 0.5) {
            float tuft = mix(0.6, at.z, smoothstep(0.8, 0.2, aa));
            vec3 c = ink(own + 0.10 + 0.10 * at.z);
            col = c * c * (0.10 + 0.95 * key + 0.45 * up_) * (0.25 + 0.85 * tuft);
            col += ink(own + 0.20) * (0.30 * rim + 0.7 * wave + 0.35 * tuft * tuft * tuft * smoothstep(0.8, 0.2, aa)) + c * 0.6 * note;
        } else if (kind < 1.5) {
            float y = at.x, x = at.y, row = at.z;
            float hue = own - 0.035 * row;
            vec3 c1 = ink(hue + 0.07), c2 = ink(hue);
            vec3 flesh = mix(c2 * c2 * 0.45, c1, smoothstep(0.10, 0.80, y));
            float ve = abs(fract(x * 2.5 + 0.10 * y) - 0.5) * 2.0;
            flesh *= mix(1.0, 0.55 + 0.45 * smoothstep(0.0, 0.5, ve), k1 * smoothstep(0.10, 0.02, aa));
            col = flesh * (0.10 + 0.95 * key + 0.45 * up_) * (0.30 + 0.70 * smoothstep(0.0, 0.6, y));
            col += c1 * (0.15 + 0.4 * up_) * y * y * y * 0.6 + flesh * (1.6 * note + 1.3 * wave);
            col += mix(ink(hue + 0.14), vec3(1.0, 0.9, 0.75), 0.35) * smoothstep(0.72 - 3.0 * aa, 0.86, y) * (0.28 + 0.8 * hat + 0.6 * wave) * min(gRelief, 1.0);
            col = mix(col, mix(c1, vec3(1.0, 0.8, 0.4), 0.45) * (0.3 + 0.8 * key + 1.2 * note), smoothstep(-4.0, -6.0, row));
        } else {
            vec3 c = mix(ink(own + 0.25), vec3(1.0, 0.9, 0.7), 0.35);
            col = c * (0.5 + 0.7 * ndv + 1.2 * hat + 1.5 * wave) + rim * ink(own + 0.2);
        }
        col *= 0.22 + 0.78 * ao;
        col += sp * 0.35 * mix(ink(own + 0.3), vec3(1.0), 0.4) + ink(0.80) * rim * 0.15;
        float far_ = 1.0 - exp(-0.012 * t * t);
        col = mix(col, air * 0.8 + ink(0.80) * 0.12, far_);
    }
    col += mix(ink(0.30), vec3(1.0, 0.85, 0.6), 0.3) * halo * (0.5 + 0.8 * hat);
    col *= neonGlow();
    fragColor = vec4(neonFinish(col, 1.2), 1.0);
}
