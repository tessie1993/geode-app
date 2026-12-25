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
//#include lib_neon

// Hexgrid: a floor of exact hexagons, polished like glass, whose great tiles split into seven, and each of those into seven.
//
// Fractal family: the flowsnake, Bill Gosper's tile, in the whole numbers of the hexagon grid (Eisenstein's). One hexagon and the
// six round it are nearly a hexagon again, the root of seven larger and nineteen degrees askew; seven of those are one more, and so
// on for ever. Dividing by 3 + w (w a third of a turn) and taking the nearest whole number tells of every hexagon which seven
// it is in, and which forty-nine (tileAt()). A great tile is all its hexagons standing flush, so its edge is the flowsnake.
//
// The floor grows without end: ring by ring from the middle outward the tiles come apart into seven. On the drop it rises as a
// dome of terraces, each tile at one height with the six others that lie round the middle as it does.
//
// Music: the rings are the keys of an instrument, low notes in the middle and high ones outside, and each rises with its part of
// the spectrum; the bass lifts the great tiles; the kick is a wave that runs outward; the snare lights the lattice; the hats
// light its knots; tiles that bear the sounding note glow; each bar of the build raises them higher.
//
// Morph tilts the tops, Warp makes the floor swell, Turbulence shakes the tiles, Spawn sets tall ones among them, Fractal engraves
// deeper, Front layer brings us nearer, Back layer is the light at the horizon.
// The knobs: 0 PULSE how far the music lifts the tiles; 1 TEXTURE the lattice within the lattice, engraved on the tops; 2 FLOW
// the speed; 3 TONE the hues; 4 BUILD how high they stand; 5 SPACE from near over the tiles to high above.
//
// Cost: the way goes from hexagon to hexagon and meets every wall and top exactly; then once more for the mirror. Own code.

#define HX_TAU 6.2831853
#define HX_INKS 12
#define HX_STEPS 60
#define HX_MIRROR 7
#define HX_L 4
#define HX_LN 0.97295507             // of the root of seven
#define HX_ASKEW 0.33347317          // the angle of 3 + w

vec3 gInk[HX_INKS + 1];
float gPart, gWhole, gCell, gEven, gBars, gHeave, gKeys, gLift, gMore, gShake, gBend, gTide, gRingAt, gRingOn, gDome, gBowl, gSpectrum;
vec3 gBand;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float chance(vec3 n) { n = fract(n * vec3(0.1031, 0.1030, 0.0973)); n += dot(n, n.yzx + 33.33); return fract((n.x + n.y) * n.z); }
mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 place(vec2 e) { return vec2(e.x - 0.5 * e.y, 0.8660254 * e.y); }

/** The nearest whole number of the hexagon grid, a + c w with w a third of a turn. */
vec2 nearest(vec2 p) {
    vec2 q = vec2(p.x + p.y * 0.57735027, p.y * 1.15470054), f = floor(q), r = q - f;
    // The rhomb's nearest corner: one of the two on its short diagonal, or the one beyond.
    float over = r.x + r.y;
    vec2 o = r.x > r.y ? (over > 1.0 ? vec2(1.0, r.x < 2.0 * r.y ? 1.0 : 0.0) : vec2(2.0 * r.x - r.y > 1.0 ? 1.0 : 0.0, 0.0))
                       : (over > 1.0 ? vec2(r.y < 2.0 * r.x ? 1.0 : 0.0, 1.0) : vec2(0.0, 2.0 * r.y - r.x > 1.0 ? 1.0 : 0.0));
    return f + o;
}

/** The tile of seven that hexagon e is in: e divided by 3 + w, to the nearest whole. */
vec2 parent(vec2 e) {
    vec2 p = place(e);
    return nearest(vec2(2.5 * p.x + 0.8660254 * p.y, 2.5 * p.y - 0.8660254 * p.x) / 7.0);
}

/** How far each generation of tiles stands apart from the next, from the finest (0) to the greatest (3), r from the middle. */
vec4 apart(float r) {
    float split = smoothstep(0.0, 0.30, gPart * 1.45 - 1.10 * min(r / 2.6, 1.0) - 0.02);
    return vec4(mix(split, 1.0, smoothstep(0.97, 1.0, gPart)), 1.0, 1.0, 1.0 - smoothstep(0.0, 1.0, gPart));
}

/** How high hexagon e stands: x the height, y its hue among the great tiles, z its note, w how much its ring sounds. */
vec4 tileAt(vec2 e) {
    float s = gCell, h = 0.0, hue = 0.0, note = 0.0, key = 0.0;
    vec2 at = place(e) * s;
    vec2 e1 = parent(e);
    // Where its seven have their middle: the same for all seven, so they stay together.
    mat2 seven = mat2(2.5, 0.8660254, -0.8660254, 2.5);
    vec2 mid1 = seven * place(e1) * s, e2 = parent(e1), mid2 = seven * (seven * place(e2)) * s;
    vec4 w = apart(length(mid1));
    float r = length(mix(mid1, at, w.x));
    float run = gRingOn * exp(-9.0 * (r - gRingAt) * (r - gRingAt));
    for (int i = 0; i < HX_L; i++) {
        float level = float(i) - gWhole;
        float c = chance(vec3(mod(e, 251.0), mod(level, 61.0)));
        // On the dome all tiles that lie alike round the middle are one.
        float ring = e.x * e.x + e.y * e.y - e.x * e.y;
        c = mix(c, fract(0.618034 * ring + 0.37 * mod(level, 61.0)), gEven);
        float wave = sin(HX_TAU * c + gBars * (0.5 + 0.7 * fract(7.0 * c)) + gShake * 3.0 * gTide);
        float amp = w[i] * (i > 1 ? gHeave : gLift) * s;
        h += amp * (0.55 + 0.45 * wave + (i > 1 ? 0.4 : 1.5) * smoothstep(0.90, 0.97, c + gMore));
        hue += w[i] * (c - 0.5) * (i == 2 ? 0.7 : 0.35);
        if (i == 1) note = c;
        e = i == 0 ? e1 : i == 1 ? e2 : parent(e);
        s *= 2.6457513;
    }
    // The smoothed bands carry it, bass within, mids round that, treble outside; the spectrum itself only ripples on them.
    float out_ = clamp(r * 0.8, 0.0, 2.0);
    key = mix(mix(gBand.x, gBand.y, min(out_, 1.0)), gBand.z, max(out_ - 1.0, 0.0)) * (0.55 + 0.45 * sin(5.0 * r - 1.6 * gBars));
    key = (key + 0.12 * sndSpectrum(clamp(r * 0.36, 0.02, 0.9)) * gSpectrum) * smoothstep(5.0, 1.5, r);
    h += gKeys * key + 0.06 * run;
    h += gDome * exp(-0.85 * r * r) + gBowl * min(r * r, 9.0);
    h += 0.16 * gBend * sin(1.6 * r - 1.5 * gTide + 1.2 * sin(at.x + 0.7 * gTide));
    return vec4(h, hue, note, key + run);
}

/** The light over the floor, that the tops mirror: a clear height, a bright horizon, and great soft rings of light. */
vec3 heaven(vec3 d) {
    float up = clamp(d.y, 0.0, 1.0), rings = 0.5 + 0.5 * cos(11.0 * acos(up) - 1.3 * gBars);
    float rays = 0.5 + 0.5 * cos(6.0 * atan(d.z, d.x) + 0.5 * gBars + 3.0 * up);
    vec3 deep = ink(0.62);
    rings *= rings * rings;
    return (1.0 + 0.8 * uBackLayer) * (deep * deep * (0.05 + 0.10 * up) + ink(0.10) * (0.35 + 0.35 * uBackLayer) * exp(-9.0 * up)
         + (ink(0.42) * 1.5 * rings * (0.25 + 0.75 * rays) + ink(0.68) * 0.9 * rays * rays * (1.0 - rings)) * smoothstep(0.04, 0.45, up));
}

void main() {
    vec2 uv = growBirths2(view());
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = clamp(neonKick(), 0.0, 1.0) * awake;
    float snare = clamp(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 0.0, 1.0) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT) - 0.4, -0.3, 0.9) * awake;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3) * awake;
    float hats = clamp(neonSparkle() + 0.3 * sndLevel(SND_TREBLE_ATT) - 0.15, 0.0, 1.0) * awake;
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    into = mix(into, smoothstep(0.0, 1.0, into), 0.4);
    gBars = SND_BAR_COUNT + into;
    float climb = SND_CLIMB, sect = SND_SECTION_GLIDE;
    float drop = smoothstep(0.0, 0.8, SND_IN_DROP);
    vec3 clock = uSoundTimeSped * (0.4 + 1.2 * k2);
    gTide = 0.5 * clock.y;

    // Clear, light colours.
    vec3 own[HX_INKS] = vec3[HX_INKS](
        vec3(1.00, 0.56, 0.20), vec3(1.00, 0.36, 0.28), vec3(1.00, 0.18, 0.46), vec3(0.96, 0.14, 0.76),
        vec3(0.66, 0.18, 1.00), vec3(0.34, 0.24, 1.00), vec3(0.12, 0.40, 1.00), vec3(0.02, 0.64, 1.00),
        vec3(0.00, 0.84, 0.92), vec3(0.06, 0.92, 0.70), vec3(0.42, 0.52, 1.00), vec3(1.00, 0.42, 0.62));
    float tone = 0.9 * (k3 - 0.5) + 0.030 * gBars + 0.10 * sect - 0.20 * (1.0 - drop) + 0.07 * SND_CHORD_HUE + 0.25 * drop;
    for (int i = 0; i < HX_INKS; i++) {
        float t = float(i) / float(HX_INKS) + tone, x = fract(t) * float(HX_INKS);
        int j = int(x);
        gInk[i] = neonPal(mix(own[j % HX_INKS], own[(j + 1) % HX_INKS], x - float(j)), t);
    }
    gInk[HX_INKS] = gInk[0];

    gEven = smoothstep(0.0, 0.5, SND_IN_DROP);
    float grow = 0.30 * gBars * (0.4 + 1.2 * k2) + 0.03 * clock.x + 0.2;
    gWhole = floor(grow);
    gPart = grow - gWhole;
    gCell = 0.085 * exp(HX_LN * gPart);
    float tall = (0.10 + 1.8 * k4);
    gHeave = (0.10 + 0.016 * climb + 0.11 * bass * pulse) * tall * mix(1.0, 0.35, gEven);
    gLift = (0.34 + 0.05 * climb) * tall * mix(1.0, 0.6, gEven);
    gKeys = 0.27 * pulse * tall;
    gSpectrum = awake;
    gBand = clamp(vec3(sndLevel(SND_BASS_ATT), sndLevel(SND_MID_ATT), sndLevel(SND_TREBLE_ATT)), 0.0, 1.2) * awake;
    gMore = 0.10 * uSpawn;
    gShake = neonChaos();
    gBend = neonFlow();
    gRingAt = 3.4 * (1.0 - sqrt(kick));
    gRingOn = smoothstep(0.0, 0.12, kick) * pulse;
    gDome = drop * (0.55 + 0.75 * k4 + 0.20 * bass * pulse);
    gBowl = (1.0 - drop) * 0.06;

    // Over the floor in a wide turn; on the drop round the dome, from higher.
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.80, 1.0, smoothstep(0.42, 1.0, narrow)) * (1.0 + 0.12 * uCamDolly);
    float az = 0.30 * gBars + 0.4, far_ = exp2(1.1 * (k5 - 0.5)) * (1.0 - 0.2 * uFrontLayer);
    float el = mix(0.90 + 0.13 * sin(0.63 * gBars), 0.96 + 0.12 * sin(0.7 * gBars), drop), dist = mix(1.95 + 0.25 * sin(0.8 * gBars + 1.0), 2.45, drop) * far_;
    vec3 ro = dist * vec3(cos(el) * sin(az), sin(el), cos(el) * cos(az));
    vec3 to = vec3(0.35 * sin(0.7 * gBars), 0.12, 0.35 * cos(0.55 * gBars)) * (1.0 - drop) + vec3(0.0, 0.30, 0.0) * drop;
    vec3 fw = normalize(to - ro), rt = normalize(cross(fw, vec3(0.0, 1.0, 0.0))), up = cross(rt, fw);
    float roll = 0.16 * sin(0.47 * gBars);
    vec2 rr = vec2(cos(roll), sin(roll));
    vec3 rd = normalize(mat3(rt * rr.x + up * rr.y, up * rr.x - rt * rr.y, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);
    float ceiling_ = gCell * (gLift * 2.5 * 3.65 + gHeave * 2.5 * (7.0 + 18.5 * (1.0 - smoothstep(0.0, 1.0, gPart)))) + gKeys * 0.9 + 0.10 * gRingOn + gDome + gBowl * 9.0 + 0.16 * gBend;

    mat2 lay = turn(HX_ASKEW * gPart);
    vec3 lamp = normalize(vec3(sin(az + 2.0), 0.95, cos(az + 2.0)));
    vec3 lines = mix(ink(0.10), vec3(1.0), 0.08), col = vec3(0.0), share = vec3(1.0), o = ro, d = rd;
    float gone = 0.0, most = clamp(uSteps * 0.60, 32.0, float(HX_STEPS));
    vec2 start = vec2(0.0);
    for (int pass = 0; pass < 2; pass++) {
        // From hexagon to hexagon. In each it is known where the way comes in, where it goes out, and how high the tile stands.
        float t = 0.0;
        if (pass == 0) t = o.y > ceiling_ && d.y < 0.0 ? (o.y - ceiling_) / -d.y : 0.0;
        vec2 u0 = lay * o.xz / gCell, du = lay * d.xz / gCell;
        vec2 e = pass == 0 ? nearest(u0 + du * t) : start, side = vec2(0.0);
        vec4 tile = vec4(0.0);
        bool top = false, hit = false;
        float worn = 0.0;                      // how much of the way there is to spend is spent: the last of it lies in haze
        float limit = pass == 0 ? most : float(HX_MIRROR);
        for (int i = 0; i < HX_STEPS; i++) {
            if (float(i) >= limit) break;
            tile = tileAt(e);
            worn = float(i) / limit;
            float y = o.y + d.y * t;
            // Under its top already where the way comes in: this is its wall.
            if (y < tile.x && (i > 0 || pass == 0)) { hit = true; top = i == 0; break; }
            vec2 in_ = u0 - place(e);
            vec3 go = vec3(du.x, 0.5 * du.x + 0.8660254 * du.y, 0.5 * du.x - 0.8660254 * du.y);
            vec3 here = vec3(in_.x, 0.5 * in_.x + 0.8660254 * in_.y, 0.5 * in_.x - 0.8660254 * in_.y);
            vec3 way = sign(go), out_ = (0.5 - way * here) / max(abs(go), vec3(1.0e-6));
            float leave = min(out_.x, min(out_.y, out_.z));
            float land = d.y < 0.0 ? (o.y - tile.x) / -d.y : 1.0e9;
            if (land <= leave) { t = max(land, t); hit = true; top = true; break; }
            t = max(leave, t);
            vec2 step_ = leave == out_.x ? vec2(way.x, 0.0) : leave == out_.y ? vec2(way.y) : vec2(0.0, -way.z);
            side = -place(step_);
            e += step_;
            if (d.y > 0.0 && o.y + d.y * t > ceiling_) break;
        }
        if (!hit) {
            // Beyond the last tile one can make out, the floor is one light; over it, the height.
            vec3 haze = ink(0.62) * ink(0.62) * 0.16 + ink(0.10) * 0.05;
            col += share * mix(haze, heaven(d), smoothstep(0.0, 0.10, d.y));
            break;
        }
        vec3 p = o + d * t;
        gone += t;
        vec2 in_ = u0 + du * t - place(e);
        float w = px * gone / gCell;
        // The two nearest edges, and who lies over them.
        vec3 here = vec3(in_.x, 0.5 * in_.x + 0.8660254 * in_.y, 0.5 * in_.x - 0.8660254 * in_.y), away = abs(here);
        vec3 s3 = vec3(here.x < 0.0 ? -1.0 : 1.0, here.y < 0.0 ? -1.0 : 1.0, here.z < 0.0 ? -1.0 : 1.0);
        float one = max(away.x, max(away.y, away.z)), least = min(away.x, min(away.y, away.z)), two = away.x + away.y + away.z - one - least;
        vec2 n1 = one == away.x ? vec2(s3.x, 0.0) : one == away.y ? vec2(s3.y) : vec2(0.0, -s3.z);
        vec2 n2 = two == away.x ? vec2(s3.x, 0.0) : two == away.y ? vec2(s3.y) : vec2(0.0, -s3.z);
        float rim = 0.5 - one;
        // The knot: how far to the corner between those two edges.
        float corner = length(in_ - (place(n1) + place(n2)) / 3.0);
        // How great the tiles are that part over either edge.
        vec2 a = e, b = e + n1, c = e + n2;
        vec4 apart_ = apart(length(mat2(2.5, 0.8660254, -0.8660254, 2.5) * place(parent(e))) * gCell);
        float seam1 = 0.0, seam2 = 0.0, great = 0.0, greatKnot = 0.0;
        for (int i = 0; i < HX_L; i++) {
            float par1 = any(greaterThan(abs(a - b), vec2(0.25))) ? 1.0 : 0.0, par2 = any(greaterThan(abs(a - c), vec2(0.25))) ? 1.0 : 0.0;
            seam1 = max(seam1, par1 * apart_[i]);
            seam2 = max(seam2, par2 * apart_[i]);
            if (i > 0) { great = max(great, par1 * apart_[i] * float(i) / 3.0); greatKnot = max(greatKnot, max(par1, par2) * apart_[i] * float(i) / 3.0); }
            a = parent(a);
            b = parent(b);
            c = parent(c);
        }
        float thin = 0.0035 / gCell;                             // one width for all lines, in the measure of the floor
        float note = sndChroma(floor(tile.z * 11.99));
        note *= note * awake;
        float high_ = clamp(tile.x / max(0.6 * ceiling_, 0.05), 0.0, 1.0);
        vec3 body = ink(0.52 + 0.24 * tile.y + 0.10 * high_ + 0.07 * cos(2.2 * length(p.xz) - 0.8 * gBars));
        vec3 now = vec3(0.0);
        float glint = 0.0;
        if (top) {
            vec2 lean = place(n1) * smoothstep(2.5 * thin + w, 0.0, rim - thin) * 0.55 * seam1;
            vec2 tip = neonForm() * 0.30 * vec2(cos(HX_TAU * tile.z), sin(HX_TAU * tile.z));
            vec3 n = vec3(0.0, 1.0, 0.0);
            n.xz += (lean + tip) * lay;
            n = unitOr(n, -rd);
            float lit = max(dot(n, lamp), 0.0);
            // Shade at the foot of a taller neighbour.
            float over = pass == 0 ? max(tileAt(e + n1).x - tile.x, 0.0) : 0.0;
            float shade = 1.0 - 0.80 * smoothstep(0.0, 0.16, over) * exp(-5.0 * rim);
            // Engraved: the grid the tile will come apart into next, and in that the next again.
            float engraved = 0.0, much = 1.0;
            vec2 v = in_;
            float ww = w;
            for (int i = 0; i < 2; i++) {
                v = mat2(2.5, 0.8660254, -0.8660254, 2.5) * v;
                ww *= 2.6457513;
                vec2 f = abs(v - place(nearest(v)));
                float m = 0.5 - max(f.x, 0.5 * f.x + 0.8660254 * f.y);
                engraved += much * smoothstep(0.035 + 1.2 * ww, 0.010, m) * smoothstep(0.30, 0.08, ww);
                much *= clamp(2.0 * k1 - 0.35 + 0.8 * uFractal, 0.0, 1.0);
            }
            engraved *= clamp(3.2 * k1 * k1 + 0.6 * uFractal, 0.0, 3.2);
            now = body * body * (0.03 + 0.20 * lit * lit) * (0.25 + 1.10 * high_);
            now += body * 0.30 * smoothstep(0.20, 0.0, rim) * seam1 * (0.3 + 0.7 * high_);
            now += mix(body, lines, 0.35) * engraved * (0.09 + 0.25 * hats * pulse + 0.5 * note);
            now += body * (0.7 * note + 0.28 * tile.w * tile.w * pulse);
            now *= shade;
            // The lattice: light in the joints, one width, crisp; the knots small and round.
            float line = smoothstep(thin + 1.2 * w, thin * 0.4, rim) * seam1 * min(1.0, 1.6 * thin / max(w, 1.0e-4));
            now += lines * (exp(-rim * 0.22 / thin) * great * 0.35 + 0.0) * (0.6 + 0.8 * snare * pulse);
            now += lines * line * (0.35 + 0.85 * great + 0.6 * snare * pulse + 0.4 * mids * pulse);
            float knot = smoothstep(3.6 * thin + w, 2.2 * thin, corner) * max(seam1, seam2) * greatKnot * min(1.0, 3.0 * thin / max(w, 1.0e-4));
            now += mix(lines, vec3(1.0), 0.3) * knot * (0.9 + 1.4 * hats * pulse);
            now += lines * exp(-corner * 0.35 / thin) * greatKnot * (0.25 + 0.6 * hats * pulse);
            glint = 0.42 + 0.55 * pow(1.0 - clamp(dot(n, -d), 0.0, 1.0), 4.0);
            glint *= 1.0 - line;
            // Then on, mirrored.
            vec3 r = reflect(d, n);
            r.y = max(r.y, 0.05);
            now = mix(now, now * 0.75, glint);
            float fog = max(1.0 - exp(-0.035 * gone * gone), smoothstep(0.55, 0.97, worn));
            col += share * mix(now, ink(0.62) * ink(0.62) * 0.16 + ink(0.10) * 0.05, fog);
            share *= glint * shade * (1.0 - fog) * mix(vec3(1.0), body, 0.65);
            o = p;
            d = normalize(r);
            start = e;
            if (pass == 1) break;
            continue;
        }
        // A wall: clear at the rim, deep at the foot, where the light of the joint rises.
        vec2 out2 = side * lay;
        vec3 n = vec3(out2.x, 0.0, out2.y);
        float down = (tile.x - p.y), lit = max(dot(n, lamp), 0.0);
        now = body * mix(body, vec3(1.0), 0.05) * (0.10 + 0.60 * lit) * (0.12 + 0.88 * exp(-down * 6.0));
        now = mix(now, lines * (0.75 + 0.6 * snare * pulse), smoothstep(0.0040 + 2.5 * px * gone, 0.0015 + 1.2 * px * gone, down));
        now += body * (0.6 * note + 0.22 * tile.w * tile.w * pulse) * exp(-down * 7.0);
        now += lines * lines * 0.10 * smoothstep(0.04, 0.45, down) * (0.6 + 1.0 * mids * pulse);
        float fog = max(1.0 - exp(-0.035 * gone * gone), smoothstep(0.55, 0.97, worn));
        col += share * mix(now, ink(0.62) * ink(0.62) * 0.16 + ink(0.10) * 0.05, fog);
        break;
    }
    col *= mix(1.0, neonGlow(), 0.7);
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.25), 0.0);
    col = col / (1.0 + 0.30 * max(col.r, max(col.g, col.b)));
    fragColor = vec4(neonFinish(col, 1.5), 1.0);
}
