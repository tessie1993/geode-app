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

// Hollow Bone: inside the skull, looking out through its eyes.
// You stand in a white vault. The two great windows ahead are eye sockets, the door between them is the nose, the
// row of keys below is the teeth, and everything is painted like a sugar skull, from the inside. The eyes do not agree:
// one looks out on a cold day with a moon in it, the other on a hot dusk with the sun. A trumpet flower has come up
// through the jaw. The bone itself is a sponge, and in the sponge a finer sponge, and a finer one in that.
//
// Music: each bar of the build brings one thing: the two sockets melt into one, the flower winds itself shut and the
// jaw sinks, the bone is eaten away to lace, the moon starts across the sun, the one eye opens wide; the drop is the eclipse: one great eye, a black sun with its corona in
// the middle of it, the flower thrown open, the vault a net of light. Then the bone heals. kick - the jaw drops;
// every tooth is a note and dips and lights as it sounds; bass - the sockets breathe; snare - the petals snap; hats -
// dust flashes in the shafts of light; each phrase the paint changes its figures.
// HOW. A shell of bone with holes cut by flat outlines (boneHoles); its inside is three gyroid-like
// level sets, each half the size of the last and read in space bent by the one before. The skies are drawn, not
// marched, and the shafts are eight looks back along the light through the same outlines.
// The knobs: PULSE "Jaw music" how far jaw, teeth and petals move; TEXTURE "Sugar paint" from bare bone to painted all
// over; FLOW "Eclipse" how far sun and moon have closed on each other; TONE "Sky light" the hues, and from pale
// morning to burning dusk; BUILD "Bone lace" from solid ivory to a net; SPACE "Open eyes" from slits to one vast eye.
// Morph opens the flower and makes it huge; Warp bends the vault; Turbulence shivers it.

float gPulse;
/** The sockets: half their spread, their radii, how far they have run together. */
float gApart;
vec2 gSocket;
float gMerge;
float gLace;
float gJawGap;
float gBloom;
float gEclipse;
/** Bars of build, 0 outside one (boneClimb). */
float gClimb;
float gNotes[12];
/** What the last read hit: 0 bone, 1 a tooth, 2 a petal, 3 stem and bud, 4 the flower's heart. */
float gMat;
/** Teeth: the note. Petals: x share of the way to the rim, y angle. */
vec2 gAt;
/** How deep under the vault's inner skin the point is, and the outline of the holes there. */
float gDeep;
float gHole;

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
    // Every bar of the build brings something of its own: the sockets run together, the flower winds shut and the jaw
    // sinks, the bone goes to lace, the moon starts across the sun, the one eye opens wide.
    gClimb = boneClimb();
    vec4 stage = clamp(gClimb - vec4(0.0, 1.0, 2.0, 3.0), 0.0, 1.0);
    float last = clamp(gClimb - 4.0, 0.0, 1.0);
    gHollowTone += 0.13 * gClimb;
    float breath = sin(HOLLOW_TAU * hollowPhase(280.0));
    float space = neonKnob(5);
    gMerge = clamp(0.85 * max(stage.x, burst) + 1.6 * max(space, 0.0), 0.0, 1.0);
    gApart = mix(0.80, 0.42, gMerge);
    gSocket = vec2(0.56, 0.54) * (1.0 + 0.9 * min(space, 0.0)) * (1.0 + 0.05 * breath + 0.08 * sndShaped(SND_LOW) * gDrive * gPulse);
    gSocket += vec2(0.12, 0.34) * gMerge + 0.22 * max(opened, 0.7 * last);
    gLace = clamp(0.30 + 0.08 * breath + 0.38 * max(stage.z, burst) + 0.25 * opened + 1.1 * neonKnob(4), 0.0, 1.0);
    gJawGap = 0.07 + (0.24 * gKick + 0.05 * gThump) * gPulse + 0.12 * opened + 0.13 * stage.y - 0.10 * stage.z + 0.17 * last;
    gBloom = clamp(0.62 + 0.12 * breath + 0.16 * sin(HOLLOW_TAU * uCamTravel / 16.0) - 0.5 * max(stage.y, burst) * (1.0 - opened) + 0.45 * opened + 0.35 * gHollowForm + 0.12 * gSnareBounce * gPulse, 0.05, 1.35);
    gEclipse = clamp((0.12 * stage.x + 0.48 * stage.w + 0.25 * last) * (1.0 - burst) + burst + 1.9 * neonKnob(2) + 0.10 * (1.0 - burst) * sin(HOLLOW_TAU * hollowPhase(120.0)), -0.25, 1.0);
}

float boneEll(vec3 p, vec3 r) {
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / max(k1, 1.0e-4);
}

/** The openings of the face, a flat outline: negative in the holes. x the eyes and the nose, y the mouth. */
vec2 boneHoles(vec2 p) {
    vec2 q = vec2(abs(p.x), p.y);
    // An orbit: a leaning, squarish round.
    vec2 e = q - vec2(gApart, 0.42);
    e = mat2(0.97, -0.24, 0.24, 0.97) * e;
    vec2 n = e / gSocket;
    // Fuller below and outside than above, as an orbit is.
    n.y *= 1.0 + 0.16 * n.x;
    n = abs(n) + 1.0e-4;
    float eye = (pow(dot(n * n * sqrt(n), vec2(1.0)), 0.4) - 1.0) * min(gSocket.x, gSocket.y);
    // Folded in x, so running together is a rounding at the middle.
    float k = 0.05 + 0.55 * gMerge;
    eye -= k * 0.25 * max(1.0 - abs(2.0 * q.x) / k, 0.0);
    vec2 s = q - vec2(0.12, -0.52);
    s = mat2(0.94, 0.34, -0.34, 0.94) * s;
    float nose = (length(s / vec2(0.13, 0.30)) - 1.0) * 0.13;
    vec2 m = vec2(q.x, abs(p.y + 1.43 + 0.5 * gJawGap - 0.10 * q.x * q.x)) - vec2(0.72, 0.0);
    m.x = max(m.x, 0.0);
    float mouth = length(m) - 0.22 - 0.5 * gJawGap;
    return vec2(hollowSmin(eye, nose, 0.05 + 0.4 * gMerge), mouth);
}

/** Sponge in sponge in sponge: under 0 in the bone. Each size is read where the last one bent space to. */
float boneSponge(vec3 p, float iso) {
    float f = 3.1;
    vec3 q = p * f + vec3(0.3, 1.1, 0.12 * gBars);
    vec3 s = sin(q);
    vec3 c = cos(q);
    float g = dot(s, c.yzx);
    float d = (g - iso) / f;
    q = q * 2.13 + 0.9 * c.zxy + 1.7;
    g = dot(sin(q), cos(q.yzx));
    d = hollowSmax(d, (g - max(iso, 0.45) * 0.92) / (f * 2.4), 0.04);
    q = q * 2.07 + 0.8 * s.yzx * 2.0 + 0.6;
    g = dot(sin(q), cos(q.yzx));
    d = max(d, (g - max(iso, 0.80) * 0.86) / (f * 5.2));
    return d * 0.55;
}

/** The trumpet flower, its throat at the origin, opening along +z. */
float boneFlower(vec3 p) {
    float o = gBloom;
    float r = length(p.xy);
    float len = mix(0.95, 0.42, min(o, 1.0));
    float rim = mix(0.16, 0.78, o);
    float x = clamp(p.z / len, -0.3, 1.3);
    // Shut, the petals are wound round one another.
    float a = (r > 1.0e-3 ? atan(p.y, p.x) : 0.0) + (1.2 - min(o, 1.0)) * 2.6 * x;
    float lobe = cos(5.0 * a);
    float share = clamp(r / rim, 0.0, 1.0);
    float fr = 0.05 * share * share * share;
    // Height of the funnel at this radius, rolled back at the rim, frilled.
    float h = len * (pow(max(share, 0.0), 0.45) - 0.28 * o * share * share * share) + fr * sin(15.0 * a + 2.0 * gBeats * 0.7853982) + 0.035 * lobe * share;
    float slope = len * 0.45 / (rim * pow(max(share, 0.06), 0.55));
    float d = abs(p.z - h) / sqrt(1.0 + slope * slope) - 0.012 - 0.016 * (1.0 - share);
    float edge = r - rim * (0.90 + 0.10 * lobe + 0.05 * max(lobe, 0.0) * max(lobe, 0.0));
    d = max(d, edge) * 0.62;
    gAt = vec2(share, a);
    return d;
}

const vec3 BONE_ROOT = vec3(-0.35, -3.0, 0.95);

vec3 boneHead() {
    return vec3(0.42 + 0.06 * sin(gBeats * 0.3927), -1.30 + 0.16 * gBloom + 0.03 * gKickBounce * gPulse, 0.25);
}

float hollowMap(vec3 p) {
    if (gHollowChaos > 0.0) p += gHollowChaos * 0.05 * sin(p.yzx * 5.0 + uTime * HOLLOW_RATE(2000) + vec3(0.0, 2.1, 4.2));
    vec3 v = p;
    v.xy += uWarp * 0.28 * sin(p.yz * 1.7 + vec2(uTime * HOLLOW_RATE(300), 1.0));
    // The vault, and the jaw under it.
    float cave = boneEll(v - vec3(0.0, 0.45, -0.45), vec3(2.05, 2.35, 3.35));
    cave = hollowSmin(cave, boneEll(v - vec3(0.0, -1.55, 0.7), vec3(1.45, 1.35, 1.9)), 0.5);
    float d = max(-cave, cave - 0.42);
    gMat = 0.0;
    gDeep = cave;
    vec2 holes = vec2(1.0);
    if (d < 0.6) {
        holes = p.z > 0.6 ? boneHoles(v.xy) : vec2(1.0);
        float hole = min(holes.x, holes.y);
        // Lace everywhere but at the rims, which stay whole.
        float whole = smoothstep(0.40, 0.08, holes.x) + smoothstep(0.30, 0.10, holes.y);
        float iso = mix(1.75, 0.10, gLace * (1.0 - 0.85 * min(whole, 1.0)));
        if (d < 0.25) d = hollowSmax(d, boneSponge(v, iso), 0.05);
        d = hollowSmax(d, -hole, 0.10);
        // A raised lip runs round every socket.
        d = hollowSmin(d, length(vec2(holes.x - 0.03, cave)) - 0.055, 0.09);
        if (p.z > 0.6 && abs(holes.y) < 0.6) {
            float i = clamp(floor(v.x / 0.168 + 0.5), -5.0, 5.0);
            bool lower = v.y < -1.43 - 0.5 * gJawGap + 0.10 * v.x * v.x;
            float n = mod(i + (lower ? 5.0 : 11.0), 12.0);
            float note = gNotes[int(n)];
            float dip = 0.09 * note * note * gPulse;
            float y = v.y + 1.43 - 0.10 * v.x * v.x + (lower ? gJawGap + 0.185 - dip : -0.185 + dip);
            vec3 b = abs(vec3(v.x - i * 0.168, y, cave - 0.10)) - vec3(0.050 - 0.012 * abs(y) * 4.0, 0.15, 0.045);
            float tooth = (length(max(b, 0.0)) + min(max(b.x, max(b.y, b.z)), 0.0) - 0.028) * 0.9;
            if (tooth < d) {
                gMat = 1.0;
                gAt = vec2(n, y);
            }
            d = hollowSmin(d, tooth, 0.03);
        }
    }
    gHole = min(holes.x, holes.y);

    // The flower, its stem, a bud on a tendril.
    vec3 head = boneHead();
    float ball = length(p - head) - 1.45;
    if (ball > 0.3) {
        d = min(d, ball + 0.2);
    } else {
        vec3 f = p - head;
        // Its face is turned to the eye, and a little up.
        const vec3 w = vec3(-0.268, 0.447, -0.853);
        const vec3 u = vec3(0.954, 0.0, -0.300);
        const vec3 m = vec3(0.134, 0.894, 0.427);
        vec2 keep = gAt;
        float petal = boneFlower(vec3(dot(f, u), dot(f, m), dot(f, w)));
        if (petal < d) {
            gMat = 2.0;
            d = petal;
        } else {
            gAt = keep;
        }
        vec3 s = f - w * clamp(dot(f, w), -0.1, 0.36 + 0.1 * gBloom);
        float heart = length(s) - 0.022 - 0.045 * smoothstep(0.24, 0.42, dot(f, w));
        if (heart < d) {
            gMat = 4.0;
            d = heart;
        }
    }
    float h = clamp((p.y - BONE_ROOT.y) / (head.y - BONE_ROOT.y), 0.0, 1.0);
    vec3 st = mix(BONE_ROOT, head + vec3(0.02, -0.04, 0.08), h);
    st.x -= 0.45 * sin(3.1416 * h) * h;
    st.z += 0.30 * sin(3.1416 * h);
    float green = (length(p - st) - 0.030 - 0.055 * smoothstep(0.75, 1.0, h)) * 0.7;
    vec3 bud = p - vec3(-0.62, -1.75 + 0.03 * sin(gBeats * 0.7853982), 0.55);
    float hb = clamp((bud.y + 1.2) / 1.2, 0.0, 1.0);
    float tw = 0.02 * sin(6.0 * atan(bud.z, bud.x) + bud.y * 14.0);
    green = min(green, (length(vec3(bud.x - 0.25 * (1.0 - hb) * hb * 2.0 - 0.27 * (1.0 - hb), bud.y - clamp(bud.y, -1.2, 0.0), bud.z)) - 0.020) * 0.7);
    float cup = (length(bud * vec3(1.0, 0.52, 1.0)) - 0.115 - tw * (0.6 + gPulse * gSnare)) * 0.7;
    green = hollowSmin(green, cup, 0.05);
    if (green < d) {
        gMat = 3.0;
        gAt = vec2(h, cup - green);
        d = green;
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

/** Where the moon and the sun stand, in the sky's own flat measure. */
vec2 boneMoon() { return vec2(mix(-0.185, 0.0, gEclipse), mix(0.13, 0.12, gEclipse)); }
vec2 boneSun() { return vec2(mix(0.185, 0.0, gEclipse), mix(0.09, 0.12, gEclipse)); }

/** Outside: the cold day of the left eye, the burning dusk of the right one, and where they meet, neither. */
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

/** The paint: figures that follow the openings' outlines, and a rosette on the brow. rgb and cover. */
vec4 bonePaint(vec3 v, float hole, float px) {
    float amount = clamp(1.0 + 2.0 * neonKnob(1), 0.0, 2.0);
    float w = 0.008 + px;
    float cover = 0.0;
    float hue = 0.0;
    vec2 q = vec2(abs(v.x), v.y);
    bool front = v.z > 0.6;
    float a = atan(q.y - 0.42, q.x - gApart);
    if (front) {
        // Petals round the sockets, then dots, then points.
        float n = 18.0 * a / HOLLOW_TAU;
        float scal = hole - 0.13 - 0.075 * sqrt(abs(cos(3.14159 * n)));
        cover = max(cover, smoothstep(w, -w, scal) * smoothstep(0.075, 0.075 + w, hole));
        hue = 0.0 + 0.5 * mod(floor(n + 0.5), 2.0);
        cover *= 1.0 - smoothstep(0.012 + w, 0.012, abs(scal + 0.035)) * 0.8;
        vec2 dot2 = vec2(hole - 0.275, (fract(n) - 0.5) * 0.30);
        float dots = smoothstep(0.036 + w, 0.036 - w, length(dot2));
        if (dots > cover) { cover = dots; hue = 0.75; }
        float saw = hole - 0.36 - 0.10 * abs(fract(n * 0.5) - 0.5);
        float band = smoothstep(0.016 + w, 0.016 - w, abs(saw));
        if (band > cover) { cover = band; hue = 0.25; }
    }
    // The vault: rosettes that bud smaller rosettes, folded from one drawing.
    vec2 r = front ? vec2(q.x, v.y - 1.75) : vec2(length(v.xz) - 1.2, abs(atan(v.x, v.z)) * 1.2 - 0.7);
    float s = 1.0;
    float far = front ? smoothstep(0.42, 0.52, hole) : 1.0;
    for (int i = 0; i < 4; i++) {
        float rr = length(r);
        float ra = rr > 1.0e-4 ? atan(r.y, r.x) : 0.0;
        float k = 5.0 + 2.0 * floor(3.0 * fract(hollowPhrase(3.0) * 0.999 + 0.34 * floor(gClimb + 0.01)));
        float pet = rr - (0.26 + 0.13 * cos(ra * k)) ;
        float line = smoothstep(0.020 + w * s, 0.012, abs(pet)) + smoothstep(0.018 + w * s, 0.010, abs(rr - 0.10)) + smoothstep(0.05 + w * s, 0.04, rr);
        line = min(line, 1.0) * far * smoothstep(0.09, 0.03, px * s);
        if (line > cover) { cover = line; hue = 0.35 + 0.23 * float(i); }
        r = abs(r) - vec2(0.44, 0.38);
        r = mat2(0.80, 0.60, -0.60, 0.80) * r * 1.75;
        s *= 1.75;
    }
    vec3 ink = hollowCol(gHollowTone + hue + 0.1);
    return vec4(ink * ink * 0.9 + 0.04, clamp(cover * amount, 0.0, 1.0));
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
    // It walks the width of the vault and up and down its wall, in to the teeth and back, its look on the face.
    float near = 1.0 - exp(-0.30 * gClimb);
    ro = vec3(ro.xy * 0.4, -2.45) + vec3(0.95 * sin(4.0 * a), 0.48 * cos(4.0 * a) - 0.10, -0.55 * cos(3.0 * a + 1.0));
    ro.z += -0.18 * smoothstep(1.0, 0.6, uSceneView.x) + 1.75 * near - 0.5 * gDrop + 0.12 * gKick * gPulse;
    vec2 look = (vec2(0.0, mix(-0.35, 0.1, near)) - ro.xy) / (2.6 - ro.z);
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
        if (gDeep > 0.75) break;
    }
    float total = smoothstep(0.75, 1.0, gEclipse);
    vec3 sky = boneSky(rd);
    vec3 col = sky;
    vec3 cold = mix(vec3(0.50, 0.75, 1.0), hollowCol(gHollowTone + 0.55), 0.35);
    vec3 warm = mix(vec3(1.0, 0.62, 0.30), hollowCol(gHollowTone + 0.05), 0.35);
    // Light comes in from the sun through the openings.
    vec3 sun = normalize(vec3(boneSun() + vec2(0.10, 0.42), 1.0));
    if (hit) {
        vec3 p = ro + rd * t;
        float mat = gMat;
        vec2 at = gAt;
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
        vec3 l = vec3(-gApart, 0.42, 2.9) - p;
        vec3 r = vec3(gApart, 0.42, 2.9) - p;
        float ll = dot(l, l);
        float rl = dot(r, r);
        vec3 light = cold * (clamp(dot(nor, l) / sqrt(ll), 0.0, 1.0) + 0.25) * 3.4 / (1.2 + ll);
        light += warm * (clamp(dot(nor, r) / sqrt(rl), 0.0, 1.0) + 0.25) * 3.8 / (1.2 + rl);
        light *= mix(1.0, 0.55, total);
        light += vec3(0.56, 0.50, 0.50) + 0.12 * nor.y;
        // The shaft itself, where the sun reaches through a socket.
        float back = (2.75 - p.z) / sun.z;
        vec2 through = boneHoles((p + sun * back).xy);
        float beam = smoothstep(0.03, -0.05, min(through.x, through.y)) * clamp(dot(nor, sun), 0.0, 1.0);
        light += vec3(1.0, 0.86, 0.62) * beam * mix(1.9, 0.5, total);
        vec3 base;
        vec3 glow = vec3(0.0);
        float gloss = 0.25;
        if (mat < 0.5) {
            // Ivory, darker and redder the deeper into the sponge; the marrow is alight.
            float in2 = smoothstep(0.02, 0.32, deep);
            base = mix(vec3(0.96, 0.92, 0.84), hollowCol(gHollowTone + 0.10 + 0.9 * deep) * 0.8, in2);
            vec4 paint = bonePaint(p, hole, px);
            base = mix(base, paint.rgb, paint.a * (1.0 - in2));
            glow = hollowCol(gHollowTone + 0.15 + 1.6 * deep + 0.125 * gBeats) * in2 * (0.42 + 0.6 * gBuild + 0.8 * gDrop + 0.5 * gKick * gPulse);
            occ = 0.35 + 0.65 * occ;
        } else if (mat < 1.5) {
            float note = gNotes[int(at.x)];
            base = mix(vec3(1.0, 0.97, 0.90), hollowCol(gHollowTone + at.x / 12.0) * 1.1, 0.25 + 0.6 * note);
            glow = hollowCol(gHollowTone + at.x / 12.0) * note * note * 0.9 * gPulse;
            gloss = 1.0;
            occ = 0.4 + 0.6 * occ;
        } else if (mat < 2.5) {
            // Petals: a white throat, a burning rim, veins that fork toward the edge.
            float vein = abs(sin(at.y * 12.5 + 0.6 * sin(at.y * 25.0) * at.x));
            float fine = abs(sin(at.y * 40.0 + 9.0 * at.x));
            vec3 deepc = mix(vec3(0.90, 0.05, 0.16), hollowCol(gHollowTone + 0.92), 0.4);
            base = mix(vec3(1.0, 0.93, 0.80), deepc, smoothstep(0.18, 0.85, at.x + 0.12 * vein));
            base = mix(base, mix(vec3(1.0, 0.55, 0.12), hollowCol(gHollowTone + 0.12), 0.4), smoothstep(0.86, 1.0, at.x));
            base *= 0.72 + 0.28 * smoothstep(0.05, 0.35, vein) * (0.8 + 0.2 * smoothstep(0.0, 0.3, fine));
            // Thin: the windows shine through it.
            glow = base * base * (0.30 + 0.6 * smoothstep(0.0, 1.0, at.x)) * (0.55 + 0.4 * gKick * gPulse);
            glow += vec3(1.0, 0.75, 0.25) * exp(-9.0 * at.x) * 0.9;
            gloss = 0.4;
            occ = 0.55 + 0.45 * occ;
        } else if (mat < 3.5) {
            float budness = smoothstep(0.03, 0.0, at.y);
            base = mix(vec3(0.16, 0.52, 0.22), hollowCol(gHollowTone + 0.35), 0.3);
            base = mix(base, mix(vec3(0.95, 0.25, 0.35), hollowCol(gHollowTone + 0.9), 0.4), budness * smoothstep(-1.85, -1.62, p.y));
            gloss = 0.6;
            occ = 0.5 + 0.5 * occ;
        } else {
            base = vec3(1.0, 0.80, 0.20);
            glow = base * (0.5 + 0.9 * gHat * gPulse);
        }
        col = base * light * occ * 0.62;
        col += glow * gHollowGlow;
        vec3 ref = reflect(rd, nor);
        float window = smoothstep(0.05, -0.12, boneHoles((p + ref * ((2.75 - p.z) / max(ref.z, 0.05))).xy).x) * step(0.05, ref.z);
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
        vec2 h = boneHoles((q + sun * ((2.75 - q.z) / sun.z)).xy);
        shaft += smoothstep(0.02, -0.12, min(h.x, h.y)) * exp(-0.35 * (2.75 - q.z));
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
