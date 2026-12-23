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
//#include lib_hollow

// Hollow Bone: a vault of lace.
// FRACTAL: a Menger sponge, its cube holes within cube holes turned a little from size to size and bent by a slow swell,
// so that it reads now as bone, now as lace, now as a coral of boxes. You are inside one great hollow of it. Marble,
// oil and engraved lines flow over all of it without a seam. Two windows are cut through to the outside, each ringed by
// smaller ones and those by smaller: high on one side a cold day with a moon, low on the other a hot dusk with the sun.
// In front of them hangs a bloom, a spiral of petals packed as in a sunflower, always growing outward from its heart.
//
// Music: each bar of the build brings one thing: the two windows melt into one, the bloom winds itself shut to a cone, the
// sponge is eaten away to lace, the moon starts across the sun and every size of the sponge turns on the last, the one
// window opens wide; the drop is the eclipse: a black sun and its corona, the bloom thrown open, the vault a net of light.
// kick - a ring of light runs from the windows through the marble and the bloom swells; notes - the petals' spirals;
// bass - the windows breathe; mids - the marble folds; snare - the petals snap up; hats - dust flashes in the light.
// HOW. Hollow = an ellipsoid shell with the sponge and the windows' flat outlines cut from it. The bloom is one lattice in
// (log r, angle), where 5 and 8 spirals cross at right angles, so a hundred petals cost one. The skies are drawn, and
// the shafts are looks back along the light through the same outlines.
// The knobs: PULSE "Ring of light" how hard the music moves rings, windows and petals; TEXTURE "Marbling" from bare
// ivory to marble running over everything; FLOW "Eclipse" how far sun and moon, and their windows, have closed on each other; TONE "Sky light"
// the hues, and from pale morning to burning dusk; BUILD "Lace" from solid stone to a net; SPACE "Windows" from slits to
// one vast opening.
// Morph opens the bloom and makes it huge; Warp bends the vault; Turbulence shivers it.

float gPulse;
/** The windows: half their spread, their radius, how far they have run together, how square they are. */
vec2 gApart;
float gWindow;
float gMerge;
float gFacet;
vec2 gPaneTurn;
float gLace;
/** Cosine and sine of the turn from one size of the sponge to the next. */
vec2 gLevelTurn;
float gBloom;
float gGrow;
float gEclipse;
float gNotes[12];
/** Bars of build, 0 outside one (boneClimb). */
float gClimb;
/** What the last read hit: 0 the sponge, 1 the bloom. */
float gMat;
/** The bloom: x share of the way to its rim, y across a petal, z along it, w the petal's spiral. */
vec4 gAt;
/** How deep under the vault's inner skin the point is, the outline of the windows there, and the sponge's own size. */
float gDeep;
float gHole;
float gSize;

/**
 * How far the build has climbed: its bars, one after another, each eased in over its first third, so that a
 * tracker's correction later in the bar does not show; it goes on for as long as the build does, and lets go as the drop lands.
 */
float boneClimb() {
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float state = SND_SECTION_STATE;
    if (abs(state - 2.0) < 0.5) return SND_SECTION_BARS + smoothstep(0.0, 0.36, ph);
    return abs(state - 3.0) < 0.5 ? 5.0 * (1.0 - smoothstep(0.0, 0.4, SND_SECTION_BARS + ph)) : 0.0;
}

void boneSetup() {
    gPulse = 1.0 + 2.0 * neonKnob(0);
    for (int i = 0; i < 12; i++) gNotes[i] = sndChroma(float(i)) * gDrive;
    float bars = SND_SECTION_BARS + clamp(SND_BAR_PHASE, 0.0, 1.0);
    float burst = abs(SND_SECTION_STATE - 3.0) < 0.5 ? 1.0 - smoothstep(4.0, 9.0, bars) : 0.0;
    float opened = burst * smoothstep(0.0, 0.3, bars);
    gClimb = boneClimb();
    vec4 stage = clamp(gClimb - vec4(0.0, 1.0, 2.0, 3.0), 0.0, 1.0);
    float last = clamp(gClimb - 4.0, 0.0, 1.0);
    gHollowTone += 0.13 * gClimb;
    float breath = sin(HOLLOW_TAU * hollowPhase(280.0));
    float turn = HOLLOW_TAU * uCamTravel / 16.0;
    float space = neonKnob(5);
    gMerge = clamp(0.9 * max(stage.x, burst) + 1.6 * max(space, 0.0) + 1.8 * max(neonKnob(2), 0.0), 0.0, 1.0);
    gApart = mix(vec2(0.92, 0.42), vec2(0.10, 0.04), gMerge);
    gWindow = 0.52 * (1.0 + 1.0 * min(space, 0.0)) * (1.0 + 0.05 * breath + 0.09 * sndShaped(SND_LOW) * gDrive * gPulse);
    gWindow += 0.36 * gMerge + 0.24 * max(opened, 0.7 * last);
    gFacet = clamp(0.86 + 0.14 * sin(turn * 0.5 + 1.0), 0.0, 1.0);
    gLace = clamp(0.58 + 0.08 * breath + 0.24 * max(stage.z, burst) + 0.12 * opened + 1.1 * neonKnob(4), 0.0, 1.0);
    float pt = 0.5 * turn + 0.3926991 * gClimb;
    gPaneTurn = vec2(cos(pt), sin(pt));
    float lt = 0.05 * sin(turn * 0.5) + 0.30 * stage.w + 0.25 * last + 0.40 * burst + 0.06 * hollowPhrase(41.0);
    gLevelTurn = vec2(cos(lt), sin(lt));
    gBloom = clamp(0.66 + 0.16 * sin(turn) - 0.55 * max(stage.y, burst) * (1.0 - opened) + 0.45 * opened + 0.35 * gHollowForm + 0.14 * gSnareBounce * gPulse, 0.05, 1.35);
    // The petals come out of the heart and travel to the rim.
    gGrow = 0.5 * turn + 0.25 * gBeats + 0.35 * gClimb;
    gEclipse = clamp((0.12 * stage.x + 0.48 * stage.w + 0.25 * last) * (1.0 - burst) + burst + 1.9 * neonKnob(2) + 0.10 * (1.0 - burst) * sin(HOLLOW_TAU * hollowPhase(120.0)), -0.25, 1.0);
}

float boneEll(vec3 p, vec3 r) {
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / max(k1, 1.0e-4);
}

/** A window's outline, from a round one to a star of eight points, two squares laid across each other: under 0 in it. */
float bonePane(vec2 q, float r) {
    q = vec2(gPaneTurn.x * q.x - gPaneTurn.y * q.y, gPaneTurn.y * q.x + gPaneTurn.x * q.y);
    q = abs(q);
    float e = min(max(q.x, q.y), (q.x + q.y) * 0.7071068) * 1.12;
    return mix(length(q), e, gFacet) - r;
}

/** The openings of the vault, a flat outline, negative in them: two windows, and round them smaller, and round those smaller. */
float boneHoles(vec2 p) {
    float d = hollowSmin(bonePane(p - vec2(-gApart.x, 0.28 + gApart.y), gWindow), bonePane(p - vec2(gApart.x, 0.28 - gApart.y), gWindow), 0.05 + 0.25 * gMerge);
    // Folded about the middle: every fold hangs the next size round the last.
    vec2 q = p - vec2(0.0, 0.28);
    q = abs(vec2(0.940 * q.x + 0.342 * q.y, -0.342 * q.x + 0.940 * q.y)) - vec2(1.30, 1.22);
    float small = bonePane(q, 0.25);
    q = abs(vec2(0.819 * q.x + 0.574 * q.y, -0.574 * q.x + 0.819 * q.y)) - vec2(0.34);
    small = min(small, bonePane(q, 0.085));
    return min(d, small);
}

/** The sponge: under 0 in the stone. `open` 0 solid, 1 a net. */
float boneSponge(vec3 p, float open) {
    float wall = mix(1.80, 0.45, open);
    float s = 0.78;
    float d = -1.0e3;
    vec3 q = p * s + vec3(0.35, 0.2, 0.05 * gBars);
    float k = 1.0;
    for (int i = 0; i < 3; i++) {
        vec3 a = abs(1.0 - 3.0 * abs(mod(q, 2.0) - 1.0));
        s *= 3.0;
        // Two of the three past the wall: the square shaft along the third.
        float c = (min(max(a.x, a.y), min(max(a.y, a.z), max(a.z, a.x))) - wall) / s;
        if (c > d) gSize = float(i);
        d = hollowSmax(d, c, 0.07 * k);
        q = q * 3.0 + 1.0;
        q.xy = vec2(gLevelTurn.x * q.x - gLevelTurn.y * q.y, gLevelTurn.y * q.x + gLevelTurn.x * q.y);
        q.yz = vec2(gLevelTurn.x * q.y - gLevelTurn.y * q.z, gLevelTurn.y * q.y + gLevelTurn.x * q.z);
        k *= 0.34;
    }
    return d;
}

/** The bloom, its heart at the origin, facing +z: petals on 5 spirals one way and 8 the other. */
float boneSpiral(vec3 p) {
    float o = min(gBloom, 1.0);
    float r = length(p.xy);
    float rim = mix(0.42, 0.95, o) + 0.35 * max(gBloom - 1.0, 0.0) + 0.05 * gThump * gPulse;
    float share = r / rim;
    float a = r > 1.0e-3 ? atan(p.y, p.x) : 0.0;
    float l = log(r + 0.012) - 0.35 * gGrow;
    // Shut, the spirals are wrung.
    a += (1.0 - o) * 1.8 * share;
    vec2 cell = vec2(5.0 * a + 8.0 * l, 5.0 * l - 8.0 * a) / HOLLOW_TAU;
    vec2 id = floor(cell);
    vec2 f = cell - id - 0.5;
    float along = dot(f, vec2(0.848, 0.530));
    float across = dot(f, vec2(0.530, -0.848));
    // A petal: a leaf's outline, a keel, its tip lifted off the next one.
    float leaf = 1.0 - 3.4 * across * across - 1.6 * along * along;
    float lift = (0.16 + 0.10 * gSnare * gPulse) * r;
    float dome = mix(1.15, 0.30, o) * rim * (1.0 - share * share) + 0.10 * o * share * share;
    float h = dome + lift * (leaf + 1.3 * along - 0.35 * exp(-90.0 * across * across));
    float slope = mix(2.6, 0.8, o) * share;
    float d = (p.z - h) / sqrt(1.0 + slope * slope);
    d = max(d, -(p.z - h + 0.10 + 0.25 * (1.0 - share)));
    d = max(d, r - rim * (0.86 + 0.18 * leaf));
    gAt = vec4(share, across, along, mod(id.x, 12.0));
    return d * 0.55;
}

vec3 boneHead() {
    return vec3(0.40 + 0.10 * sin(gBeats * 0.3926991), -1.12 + 0.10 * gBloom + 0.04 * gKickBounce * gPulse, 0.35);
}

float hollowMap(vec3 p) {
    if (gHollowChaos > 0.0) p += gHollowChaos * 0.05 * sin(p.yzx * 5.0 + uTime * HOLLOW_RATE(2000) + vec3(0.0, 2.1, 4.2));
    vec3 v = p;
    v.xy += uWarp * 0.28 * sin(p.yz * 1.7 + vec2(uTime * HOLLOW_RATE(300), 1.0));
    float cave = boneEll(v - vec3(0.0, 0.1, -0.45), vec3(2.15, 2.55, 3.35));
    float d = max(-cave, cave - 0.85);
    gMat = 0.0;
    gDeep = cave;
    float hole = 1.0;
    if (d < 0.5) {
        hole = p.z > 0.4 ? mix(1.0, boneHoles(v.xy), smoothstep(0.4, 0.9, p.z)) : 1.0;
        // Lace everywhere but at the rims, which stay whole.
        float whole = smoothstep(0.22, 0.05, hole);
        if (d < 0.22) {
            vec3 w = v + 0.06 * sin(v.yzx * 2.1 + vec3(0.0, 1.0, 0.19634954 * gBeats));
            d = hollowSmax(d, boneSponge(w, gLace * (1.0 - 0.9 * whole)) * 0.85, 0.04);
        }
        d = hollowSmax(d, -hole, 0.08);
        // A raised lip runs round every window.
        d = hollowSmin(d, (length(vec2(hole - 0.02, cave)) - 0.030) * 0.9, 0.05);
        d *= 0.85;
    }
    gHole = hole;
    vec3 f = p - boneHead();
    float ball = length(f) - 1.35;
    if (ball > 0.25) return min(d, ball + 0.15);
    // Its face is turned to the eye, and a little up.
    const vec3 w = vec3(-0.268, 0.347, -0.899);
    const vec3 u = vec3(0.958, 0.0, -0.286);
    const vec3 m = vec3(0.099, 0.938, 0.332);
    float petal = boneSpiral(vec3(dot(f, u), dot(f, m), dot(f, w)));
    if (petal < d) {
        gMat = 1.0;
        d = petal;
    }
    return d;
}

float boneField(vec3 p) {
    float m = 0.0;
    // One map call in a loop, as lib_hollow_march's hollowField: the world, then Life's births while they live.
    for (int i = min(int(uLife), 0); i < 4; i++) {
        if (i > 0 && !growBorn(i - 1)) continue;
        float c = hollowMap(i == 0 ? p : growBirthAt(i - 1, p));
        m = i == 0 ? c : min(m, growBirthDist(c));
    }
    return m;
}

/** A range of hills, its outline a sum of folded waves. */
float boneRidge(float x, float seed) {
    float h = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        h += a * abs(sin(x + seed));
        x = x * 1.93 + h * 0.8;
        a *= 0.46;
    }
    return h;
}

/** Where the moon and the sun stand, in the sky's own flat measure: each in its window, then both in the one. */
vec2 boneMoon() { return mix(vec2(-0.170, 0.150), vec2(0.0, 0.065), max(gEclipse, 0.0)) + vec2(0.17, 0.0) * min(gEclipse, 0.0); }
vec2 boneSun() { return mix(vec2(0.170, -0.010), vec2(0.0, 0.065), max(gEclipse, 0.0)) - vec2(0.17, 0.0) * min(gEclipse, 0.0); }

/** Outside: the cold day in the one window, the burning dusk in the other, and where they meet, neither. */
vec3 boneSky(vec3 rd) {
    // The sky hangs not far outside, so sun and moon keep to their windows wherever the eye goes.
    float deep = 2.75 - gEye.z;
    vec2 p = (rd.xy / max(rd.z, 0.15) + 0.75 * gEye.xy / deep) * mix(1.0, deep / 5.5, 0.6);
    float total = smoothstep(0.75, 1.0, gEclipse);
    float side = smoothstep(-0.07 - 0.3 * total, 0.07 + 0.3 * total, p.x + 0.02 * sin(p.y * 9.0));
    float dusk = 1.0 + 1.2 * neonKnob(3);
    float y = p.y;
    vec3 day = mix(vec3(0.45, 0.85, 0.95), vec3(0.01, 0.12, 0.62), smoothstep(-0.12, 0.30, y));
    vec3 hot = mix(vec3(1.0, 0.62, 0.12), vec3(0.78, 0.08, 0.28), smoothstep(-0.2, 0.35, y));
    hot = mix(hot, vec3(0.28, 0.03, 0.42), smoothstep(0.25, 0.8, y));
    day = mix(day, hollowCol(gHollowTone + 0.55 + 0.35 * y), 0.2);
    hot = mix(hot, hollowCol(gHollowTone + 0.05 + 0.35 * y), 0.32) * dusk;
    vec3 col = mix(day, hot, side);
    col = mix(col, vec3(0.06, 0.02, 0.14) + 0.18 * hollowCol(gHollowTone + 0.8 + y), total * 0.85);
    vec2 toSun = p - boneSun();
    float big = mix(0.055, 0.118, smoothstep(0.2, 1.0, gEclipse));
    float rs = length(toSun);
    float a = atan(toSun.y, toSun.x);
    // The sun, with rings of the spectrum round it.
    float ring = abs(fract(rs * 12.0 - gBeats * 0.25) - 0.5);
    float wave = sndSpectrum(clamp(rs * 1.4, 0.0, 1.0));
    col += hollowCol(gHollowTone + 0.1 + rs) * smoothstep(0.30, 0.08, ring) * exp(-3.5 * rs) * (0.18 + 0.9 * wave) * mix(side, 1.0, total);
    float flare = 0.5 + 0.5 * sin(a * 9.0 + 3.0 * sin(a * 4.0 + gBeats * 0.3927));
    col += vec3(1.0, 0.80, 0.55) * total * (0.018 / (0.004 + max(rs - 0.98 * big, 0.0) * (0.35 + 0.4 * flare))) * 0.35 * step(0.93 * big, rs);
    vec3 disc = mix(vec3(1.5, 1.05, 0.35), vec3(1.5, 0.42, 0.16), smoothstep(-0.8, 0.9, -toSun.y / big));
    col = mix(col, disc, smoothstep(1.03 * big, 0.98 * big, rs));
    // The moon, seas on it, a shadow when it stands before the sun.
    vec2 q = (p - boneMoon()) / (1.06 * big);
    float rm = dot(q, q);
    if (rm < 1.05) {
        float z = sqrt(max(1.0 - rm, 0.0));
        float sea = boneRidge(q.x * 2.2 + q.y, 2.0 + q.y * 1.7);
        vec3 moon = mix(vec3(0.97, 0.96, 0.90), vec3(0.66, 0.72, 0.82), smoothstep(0.45, 0.75, sea)) * (0.45 + 0.6 * clamp(dot(vec3(q, z), vec3(-0.45, 0.4, 0.8)), 0.0, 1.0));
        moon = mix(moon, vec3(0.012, 0.0, 0.03), smoothstep(0.55, 0.95, gEclipse));
        col = mix(col, moon, smoothstep(1.03, 0.97, rm));
    }
    // Three ranges of hills under both skies.
    for (int i = 0; i < 3; i++) {
        float f = float(i);
        float top = -0.10 - 0.085 * f + 0.13 * boneRidge(p.x * (3.0 + f) + 0.6 * f, f * 2.3 + 0.35 * sin(HOLLOW_TAU * hollowPhase(30.0))) * (1.0 + 0.25 * gKickBounce * f * 0.4);
        float in2 = smoothstep(0.004, -0.004, y - top);
        float fold = boneRidge((y - top) * 9.0 + p.x * 5.0, p.x * 3.0 + f);
        vec3 land = mix(mix(vec3(0.62, 0.22, 0.20), vec3(0.30, 0.10, 0.36), f * 0.5), mix(vec3(0.55, 0.06, 0.22), vec3(0.16, 0.02, 0.20), f * 0.5), side);
        land = mix(land, hollowCol(gHollowTone + 0.2 * f + 0.3), 0.3) * (0.55 + 0.75 * fold) * mix(1.0, 0.35, total);
        col = mix(col, land, in2);
    }
    return col;
}

/**
 * The marble that runs over everything, bone and window's edge alike, in one field: bands that ring the openings and,
 * further off, are drawn out and folded by a warp that is fed by itself. rgb the colour, a an engraved line, 1 in it.
 */
vec4 boneMarble(vec3 p, float hole, float px) {
    // Left and right fold into one another and out again, phrase by phrase.
    float sym = smoothstep(0.25, 0.75, hollowPhrase(17.0));
    vec3 q = vec3(mix(p.x, sqrt(p.x * p.x + 0.03), sym), p.y, p.z) * 1.15;
    float drift = HOLLOW_TAU * hollowPhase(260.0);
    float wild = 0.62 + 0.05 * min(gClimb, 6.0) + 0.10 * gKickBounce * gPulse + 0.20 * gDrop;
    vec3 o = vec3(drift, 0.7853982 * 0.25 * gBeats, 1.7 + 0.5 * gBars);
    for (int i = 0; i < 4; i++) {
        q += wild * sin(q.yzx * 1.45 + o);
        q = q * 1.22 + 0.4;
        o = o.yzx + 1.3;
        wild *= 0.82;
    }
    float ring = 1.0 - exp(-1.5 * max(hole, 0.0)) + min(hole, 0.0) * 1.4;
    float w = 2.6 * ring + 0.24 * (q.x + q.y + q.z) - 0.125 * gBeats - 0.25 * gClimb;
    // Few hues at a time, each folding into the next, the whole set turning over.
    float s = sin(HOLLOW_TAU * w * 0.5);
    float c = cos(HOLLOW_TAU * w);
    float hue = gHollowTone + 0.10 + 0.27 * s + 0.0625 * gBars;
    vec3 col = hollowCol(hue);
    col = mix(col * col, col, 0.45) * (0.72 + 0.38 * c);
    col = mix(col, hollowCol(hue + 0.45), smoothstep(0.35, 0.95, sin(HOLLOW_TAU * w * 1.5 + q.z)) * 0.75);
    // Oil on top: a sheen between the bands. And ivory, left bare in one vein of every few.
    col += 0.16 * cos(HOLLOW_TAU * (w * 2.0 + vec3(0.0, 0.33, 0.67)));
    float vein = smoothstep(0.80, 0.97, cos(HOLLOW_TAU * (w * 0.5 + 0.21)));
    col = mix(max(col, 0.0), vec3(0.98, 0.93, 0.84), 0.85 * vein);
    float f = abs(fract(w * 4.0) - 0.5) * 2.0;
    float fine = 18.0 * px;
    float line = smoothstep(0.22 + fine, 0.10, f) * smoothstep(0.6, 0.2, fine);
    return vec4(col, line);
}

void main() {
    vec2 uv = view();
    hollowSetup();
    boneSetup();
    vec3 ro;
    vec3 rd;
    camFly(uv, ro, rd);
    ro = hollowEye(ro);
    // The eye wanders round the vault, always looking out through the face.
    float a = HOLLOW_TAU * uCamTravel / 64.0;
    // It walks the width of the vault and up and down its wall, in to the windows and back, its look on them.
    float near = 1.0 - exp(-0.30 * gClimb);
    ro = vec3(ro.xy * 0.4, -2.45) + vec3(0.95 * sin(4.0 * a), 0.48 * cos(4.0 * a) - 0.10, -0.55 * cos(3.0 * a + 1.0));
    ro.z += -0.18 * smoothstep(1.0, 0.6, uSceneView.x) + 1.75 * near - 0.5 * gDrop + 0.12 * gKick * gPulse;
    vec2 look = (vec2(0.0, mix(-0.20, 0.15, near)) - ro.xy) / (2.6 - ro.z);
    rd.xy = hollowRot(0.36 * sin(4.0 * a + 1.2) + 0.09 * gClimb) * rd.xy;
    rd.xz = hollowRot(0.85 * look.x + 0.08 * gPan) * rd.xz;
    rd.yz = hollowRot(0.85 * look.y) * rd.yz;
    gEye = ro;

    float n = HOLLOW_STEPS;
    float t = 0.05 + 0.05 * hollowDither();
    bool hit = false;
    float far = 9.0;
    for (int i = 0; i < HOLLOW_MAX_STEPS; i++) {
        if (float(i) >= n || t > far) break;
        float d = boneField(ro + rd * t);
        if (d < max(0.0014 * (0.5 + t), t / (uResolution.y * uCamFocal))) {
            hit = true;
            break;
        }
        t += d * 0.92;
        if (gDeep > 1.25) break;
    }
    float total = smoothstep(0.75, 1.0, gEclipse);
    float painted = clamp(0.92 + 1.7 * neonKnob(1), 0.12, 1.0);
    vec3 col = vec3(0.0);
    if (!hit) {
        // The marble does not stop at the bone: it runs in over the sky and thins out there.
        vec3 pane = ro + rd * ((2.75 - ro.z) / max(rd.z, 0.15));
        float in3 = boneHoles(pane.xy);
        vec4 m = boneMarble(pane, in3, 0.004);
        float melt = smoothstep(-0.30, 0.02, in3 + 0.10 * (m.g - m.b)) * painted;
        // What is left of the sky is bent by it.
        col = boneSky(rd + 0.022 * vec3(sin(5.0 * pane.y + 0.7853982 * gBeats), sin(4.0 * pane.x + 1.0), 0.0) * smoothstep(-0.36, -0.05, in3));
        col = mix(col, m.rgb * (1.0 - 0.5 * m.a) * mix(1.15, 0.75, total) * mix(1.0, 0.28, smoothstep(0.02, 0.25, in3)), melt);
    }
    vec3 cold = mix(vec3(0.50, 0.75, 1.0), hollowCol(gHollowTone + 0.55), 0.35);
    vec3 warm = mix(vec3(1.0, 0.62, 0.30), hollowCol(gHollowTone + 0.05), 0.35);
    // Light comes in from the sun through the openings.
    vec3 sun = normalize(vec3(boneSun() + vec2(0.10, 0.42), 1.0));
    if (hit) {
        vec3 p = ro + rd * t;
        float mat = gMat;
        vec4 at = gAt;
        float size = gSize;
        float deep = gDeep;
        float hole = gHole;
        // The normal's four reads and the occlusion's one, in a loop the compiler cannot unroll.
        vec2 e = vec2(1.0, -1.0) * 0.0013 * (0.5 + t);
        vec3 g = vec3(0.0);
        vec3 nor = -rd;
        float occ = 1.0;
        for (int i = min(int(uLife), 0); i < 5; i++) {
            if (i == 4 && dot(g, g) > 1.0e-18) nor = normalize(g);
            vec3 k = i == 0 ? e.xyy : i == 1 ? e.yyx : i == 2 ? e.yxy : i == 3 ? e.xxx : nor * 0.14;
            float d = boneField(p + k);
            if (i < 4) g += k * d;
            else occ = clamp(d / 0.14, 0.0, 1.0);
        }
        float px = t / (uResolution.y * 0.5 * uCamFocal);
        float ndv = clamp(dot(nor, -rd), 0.0, 1.0);
        float rim = pow(1.0 - ndv, 3.0);
        // Two windows, two lights.
        vec3 l = vec3(-gApart.x, 0.28 + gApart.y, 2.9) - p;
        vec3 r = vec3(gApart.x, 0.28 - gApart.y, 2.9) - p;
        float ll = dot(l, l);
        float rl = dot(r, r);
        vec3 light = cold * (clamp(dot(nor, l) / sqrt(ll), 0.0, 1.0) + 0.25) * 3.4 / (1.2 + ll);
        light += warm * (clamp(dot(nor, r) / sqrt(rl), 0.0, 1.0) + 0.25) * 3.8 / (1.2 + rl);
        light *= mix(1.0, 0.55, total);
        light += vec3(0.30, 0.27, 0.30) + 0.10 * nor.y;
        // The shaft itself, where the sun reaches through a window.
        float back = (2.75 - p.z) / sun.z;
        float through = boneHoles((p + sun * back).xy);
        float beam = smoothstep(0.03, -0.05, through) * clamp(dot(nor, sun), 0.0, 1.0);
        light += vec3(1.0, 0.86, 0.62) * beam * mix(1.9, 0.5, total);
        vec3 base;
        vec3 glow = vec3(0.0);
        float gloss = 0.25;
        if (mat < 0.5) {
            // Ivory only at the lips of the windows; everywhere else the marble runs, down into the shafts as well.
            float in2 = smoothstep(0.02, 0.40, deep);
            float open2 = mix(1.2, boneHoles(p.xy), smoothstep(-0.6, 1.2, p.z));
            vec4 m = boneMarble(p, open2, px);
            float shade = 0.35 + 0.65 * clamp(dot(nor, normalize(vec3(-0.5, 0.8, 0.1))) * 0.7 + 0.5, 0.0, 1.0);
            float bare = smoothstep(0.055, 0.025, abs(open2 - 0.015)) * smoothstep(0.4, 1.4, p.z);
            vec3 ivory = vec3(0.96, 0.92, 0.84);
            base = mix(ivory, m.rgb, painted * (1.0 - 0.8 * bare));
            base *= 1.0 - 0.62 * m.a * painted * (1.0 - bare);
            // Each size of shaft goes down into a hue of its own.
            base = mix(base, hollowCol(gHollowTone + 0.35 + 0.16 * size + 0.5 * deep) * 0.6, 0.55 * in2);
            // And into the dark.
            base *= mix(1.0, 0.30, in2) * shade;
            // The kick runs out from the windows along the bands.
            float wave = open2 - mix(2.6, -0.2, gKick);
            glow = m.rgb * painted * (0.10 + 0.9 * exp(-9.0 * wave * wave) * gKick * gPulse);
            glow += hollowCol(gHollowTone + 0.15 + 1.2 * deep + 0.125 * gBeats) * in2 * (0.10 + 0.045 * min(gClimb, 5.0) + 0.35 * gDrop + 0.35 * gKick * gPulse);
            occ = 0.30 + 0.70 * occ;
        } else {
            // Petals: hue by the way out, a pale keel, a burning edge; each spiral is a note.
            float note = gNotes[int(at.w)];
            float edge = smoothstep(0.18, 0.46, abs(at.y) + 0.35 * max(at.z, 0.0));
            float hue = gHollowTone + 0.80 + 0.42 * at.x - 0.0625 * gBeats;
            base = mix(hollowCol(hue), hollowCol(hue + 0.30), edge);
            base = mix(base * base, base, 0.4) * (0.45 + 0.75 * smoothstep(-0.45, 0.45, at.z));
            base = mix(base, vec3(1.0, 0.92, 0.76), 0.55 * exp(-500.0 * at.y * at.y));
            float vein = abs(sin(at.y * 60.0 + 14.0 * at.z));
            base *= 0.80 + 0.20 * smoothstep(0.05, 0.35, vein);
            // Thin: the windows shine through it.
            glow = base * base * 0.30 + hollowCol(hue + 0.15) * (note * note * 0.9 + 0.12) * smoothstep(-0.2, 0.5, at.z);
            glow += vec3(1.0, 0.75, 0.25) * exp(-9.0 * at.x) * (0.5 + 0.6 * gThump * gPulse);
            gloss = 0.5;
            occ = 0.35 + 0.65 * occ;
        }
        col = base * light * occ * 0.62;
        col += glow * gHollowGlow;
        vec3 ref = reflect(rd, nor);
        float window = smoothstep(0.05, -0.12, boneHoles((p + ref * ((2.75 - p.z) / max(ref.z, 0.05))).xy)) * step(0.05, ref.z);
        col += mix(cold, warm, step(0.0, ref.x)) * window * (0.15 + 0.85 * rim) * gloss * occ;
        col += mix(cold, warm, smoothstep(-1.0, 1.0, p.x)) * rim * 0.28 * occ;
    } else {
        t = far;
    }
    // Shafts of light standing in the dust: eight looks back along the light through the same outlines.
    float shaft = 0.0;
    float end = min(t, 4.9);
    float dith = hollowDither();
    for (int i = 0; i < 8; i++) {
        float s = end * (float(i) + dith) / 8.0;
        vec3 q = ro + rd * s;
        float h = boneHoles((q + sun * ((2.75 - q.z) / sun.z)).xy);
        shaft += smoothstep(0.02, -0.12, h) * exp(-0.35 * (2.75 - q.z));
    }
    shaft *= end / 8.0;
    vec3 shine = mix(mix(cold, warm, 0.5 + 0.5 * clamp(boneSun().x * 3.0 + rd.x, -1.0, 1.0)), hollowCol(gHollowTone + 0.8), 0.4 * total);
    col += shine * shaft * (0.05 + 0.05 * gBuild + 0.10 * gDrop);
    // Dust that catches it.
    vec2 cell = uv * 9.0 + vec2(0.4 * sin(gBars * 0.5), -HOLLOW_TAU * 4.0 * hollowPhase(20.0));
    vec2 id = floor(cell);
    float hd = hollowHash(mod(id.x, 97.0) * 7.0 + mod(id.y, 89.0) * 13.0);
    vec2 off = fract(cell) - 0.5 - 0.35 * vec2(sin(hd * 40.0 + gBeats * 0.5), cos(hd * 57.0 + gBeats * 0.4));
    float mote = smoothstep(0.045 * hd + 0.012, 0.0, length(off)) * step(0.45, hd);
    col += shine * mote * min(shaft, 1.5) * (0.25 + 1.6 * gHat * gPulse);
    // The grade doubles the finished picture at full Intensity: step back first, so the colours burn and do not bleach.
    fragColor = hollowFinish(col, 0.82 / (1.0 + 2.2 * max(uIntensity - 1.0, 0.0)));
}
