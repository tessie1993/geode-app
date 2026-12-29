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

// Fluor Filigree: glowing wire lace over domes, where every dome of the lace carries the whole lace again; on the drop we
// fall through the hole in its middle, sheet after sheet.
//
// Fractal family: the Julia sets of z^n + c/z^n (Sierpinski's carpet, laid in rings). The map throws a ring of holes out to
// infinity, round that a ring of smaller ones that land in those, and so on. Here a point that is thrown out is brought
// back in by an inversion, so that each hole holds a whole new set, with another number of holes to a ring (lace()). How
// far a place is stretched on the way tells how large its hole is, and that is how high its dome stands: an open crown,
// pleated, with a dip at its heart. Outward the rings begin again and again, larger, without end.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         the domes swell and sink; its clock carries the fall through the sheets
//   kick         a ring of light runs outward over every sheet and lifts the domes it passes
//   snare        every wire parts into two and closes again
//   mids         the lace on each dome turns against the lace under it
//   notes        each hole of a ring is a note, and fills with light when it sounds
//   hats         the beads on the wires swell with the treble and glint
//   pitch        how high the light stands
//   build        a stage a bar: rings open to carpets, the eye climbs, the domes rise to bells, it leans over the middle
//   drop         through the middle: a shaft of lace plates coming up past us
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE    Swell       how far kick, bass and snare move the lace
//   TEXTURE  Mesh        a few bold rings to lace within lace within lace
//   FLOW     Twist       rings wound to spirals, one way or the other, each lace turned against the next
//   TONE     Glow        through the hues, and from fine cold wire to broad neon tube
//   BUILD    Holes       plain rings, through carpets of holes, to lace that breaks open
//   SPACE    Bells       flat sheets close together to tall bells far apart
//
// Speed runs the clocks. Morph opens the holes with Holes, Warp and Turbulence bend the sheets, Formula puts more holes to a
// ring, Spawn swells the beads, Fractal adds one more round, Front layer the domes, Back layer the plates below,
// Escape colour parts the hues of lace and lace, Shadow darkens the feet of the domes.
//
// Written from scratch; no code was taken from any published shader.

#define FF_TAU 6.2831853
#define FF_INKS 12
#define FF_R 1.2
#define FF_MARCH 46
#define FF_PLATES 7

vec3 gInk[FF_INKS];
float gOpen;       // from plain rings to carpets
float gTurnBy;     // a turn between one lace and the next
float gClock;
float gWind;       // how far the rings are wound to spirals
float gDome;       // how high domes stand
float gRounds;
float gWide;       // of the wire
float gPart;       // the wires' parting
float gBeads;
float gMore;       // more holes to a ring
float gWaveAt, gWaveOn;
float gNoteOn;

// What lace() found.
float gHigh;       // the height of the sheet
vec2 gSlant;       // and its slope
vec3 gLight;       // of the wires
float gWire;       // how much of the pixel is wire
float gDoor;       // 1 in the hole in the middle
float gDeep;       // how many laces deep
float gHue;
float gNote;
float gSector;
float gInner;      // how near the middle of the last hole

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    t = fract(t) * 12.0;
    vec3 x = vec3(0.0, 4.0, 8.0) - floor(t) - smoothstep(0.0, 1.0, fract(t));
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

vec2 mul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

/** The constant c for n holes: from the size where the set is only rings, to where it falls apart. */
vec2 constant(float n, float which) {
    float least = -2.0 * n / (n - 2.0);     // as a power of two; and 0.24 is 2 to the -2.0589
    float size = exp2(least + (-2.0588937 - least) * clamp(gOpen + 0.16 * sin(gClock * 0.9 + 2.1 * which), 0.0, 0.92));
    // Its angle sways, but keeps clear of the place where two holes run into one: such a pair looks like a mask.
    float a = 1.4 / (n - 1.0) * sin(0.5 * gClock + 1.7 * which);
    return size * vec2(cos(a), sin(a));
}

void lace(vec2 z, float seed, int rounds, float px, bool drawn) {
    vec2 D = vec2(1.0, 0.0);
    float n = 3.0 + mod(seed, 3.0) + gMore, first = length(z);
    float outside = step(FF_R, first), whole = first, far_ = 1e3, grown = 1.0;
    if (outside > 0.5) {
        // Outward the rings go on for ever: past the last string of beads the same land begins again, larger.
        float m = 3.0 + mod(seed + 2.0, 3.0) + gMore;
        far_ = 1.22 * FF_R * FF_R * pow(FF_R / length(constant(m, seed + 1.0)), 1.0 / m);
        float k = floor(log(first / FF_R) / log(far_ / FF_R));
        grown = pow(far_ / FF_R, k);
        vec2 e = vec2(cos(0.7 * k), sin(0.7 * k)) / grown;
        z = mul(z, e);
        D = e;
        first /= grown;
    }
    vec2 c = constant(n, seed);
    float depth = 0.0, fresh = 0.0, stretch = 1.0 / grown, wide = mix(1.0, 4.0 * grown, outside), tall = wide, folds = 1.0, in_ = 1.0;
    // Heights begin at nothing along the rim of the lace they stand on, so that no two laces meet in a step.
    float amp = smoothstep(0.08, 0.30, outside > 0.5 ? min(1.0 - FF_R / first, far_ / first - 1.0) : 1.0 - first / FF_R);
    gHigh = 0.0; gSlant = vec2(0.0); gLight = vec3(0.0); gWire = 0.0; gDoor = 0.0; gNote = 0.0; gHue = 0.0; gInner = 0.0; gDeep = 0.0;
    float wave = gWaveOn * exp(-5.0 * (whole - gWaveAt) * (whole - gWaveAt));
    for (int i = min(int(uLife), 0); i < rounds; i++) {
        float r = max(length(z), 0.012);
        if (r > FF_R) {
            // Thrown out: brought back in, to a new lace.
            depth += 1.0;
            vec2 back = vec2(z.x, -z.y) / (r * r);
            z = FF_R * FF_R * back;
            D = -mul(mul(z, back), D);
            float a = (gTurnBy + 0.22 * gClock) * (mod(depth, 2.0) < 0.5 ? 1.0 : -1.0) + depth + seed;
            vec2 spin = vec2(cos(a), sin(a));
            z = mul(z, spin);
            D = mul(D, spin);
            stretch = length(D);
            r = max(FF_R * FF_R / r, 1e-7);
            // A hole is wound round its middle as often as the pole that made it, so the way in from its rim is this root.
            folds = i == 0 ? 1.0 : n;
            in_ = pow(r / FF_R, 1.0 / folds);
            // How large the hole is; never more than a share of the one it lies in.
            float per = in_ / (folds * r);
            wide = 1.0 / (per * stretch + (outside > 0.5 && depth < 2.5 ? 0.7 : 2.4) / wide);
            // Where two holes run into one, the way between them would count as endlessly wide: there the height goes down.
            float steep = per * stretch, cap = 2.4 / tall, two = steep / cap;
            tall = 1.0 / (steep + cap);
            if (depth < 2.5 + outside) {
                float h = gDome * (1.0 + 0.7 * wave) * tall / (1.0 + 1.2 * tall) * (i == 0 ? 0.12 : smoothstep(0.10, 0.035, px / tall) * two * two / (two * two + 0.12));
                h *= (1.0 - gDoor) * (depth - outside > 1.5 ? 0.35 : 1.0);
                // It is an open crown: pleated walls lean out from the foot, lean in to a rim of points, and dip to the heart.
                float heart = 0.75 * exp(-in_ * in_ * 9.0), wall = 1.0 - in_ * in_;
                vec2 two_ = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) / (r * r);     // cosine and sine of twice the angle
                float ply = i == 0 ? 0.0 : 0.30 * in_ * wall * wall * (1.0 - heart);
                float low = 1.0 - heart;
                h *= amp;
                gHigh += h * (wall * low + ply * two_.x);
                float down = -2.0 * in_ * low + wall * 18.0 * in_ * heart;
                gSlant += h * down * per / r * vec2(dot(z, D), dot(z, vec2(-D.y, D.x)));
                gSlant -= h * ply * 2.0 * two_.y / (r * r) * vec2(z.x * D.y - z.y * D.x, dot(z, D));
            }
            // Laces too small to see count for nothing in the colours either.
            float shown = smoothstep(0.13, 0.045, px / wide);
            gDeep += shown; gHue = max(gHue, shown); gInner = mix(gInner, 1.0 - in_, shown);
            amp *= smoothstep(1.0, 0.86, in_);
            // Asked for the height alone: no further lace adds to it.
            if (!drawn && (depth > 1.5 + outside || amp < 0.002)) break;
            n = 3.0 + mod(seed + 2.0 * depth, 3.0) + gMore;
            c = constant(n, seed + depth);
            fresh = 1.0;
        }
        float a = 0.0;
        if (drawn) {
            a = angleOf(z);
            float fine = px * max(stretch, (depth < 0.5 ? 0.0 : 1.2) / wide);
            float seen = smoothstep(0.32, 0.08, fine) * clamp(gRounds - depth, 0.0, 1.0);
            // The wire round the hole.
            float off = FF_R - r;
            float broad = gWide;
            float wire = smoothstep(broad + fine, max(broad * 0.75 - fine, 0.0), abs(off - gPart * fresh));
            float halo = exp(-off * 9.0) * 0.22;
            vec3 hue = ink(0.02 + 0.17 * depth);
            gLight += (hue * (1.5 * wire * (1.0 - gWire) + halo * (0.6 + 2.0 * wave))) * seen;
            gWire = max(gWire, wire * seen);
            if (fresh > 0.5) {
                // On the dome, measured from its top: a net of threads that wind up it both ways and cross,
                float small = px / wide, clear = smoothstep(0.15, 0.05, small) * clamp(gRounds - depth, 0.0, 1.0);
                float many = i == 0 ? 24.0 : 4.0;
                float reach = log(max(in_, 0.02)) * 1.1 * folds;
                vec2 net = vec2(a + reach, a - reach) * many / FF_TAU;
                net = abs(net - floor(net + 0.5)) * FF_TAU * in_ / (many * folds) * 0.7;
                float thread = smoothstep(0.012 + small, 0.003, min(net.x, net.y)) * 0.75;
                thread *= (i == 0 ? smoothstep(0.45, 0.35, in_) : smoothstep(0.92, 0.85, in_)) * (i == 0 ? smoothstep(0.02, 0.06, in_) : smoothstep(0.30, 0.42, in_)) * (1.0 - gDoor);
                // Where they crowd they fade.
                thread *= smoothstep(3.0, 7.0, FF_TAU * in_ / (many * folds) / (0.012 + small));
                gLight += ink(0.90 + 0.17 * depth) * thread * clear * (1.0 - gWire);
                gWire = max(gWire, thread * clear);
                // a string of beads round its foot,
                many = 7.0;
                float part = FF_TAU / many, b = (a - part * floor(a / part + 0.5)) / folds;
                float ball = length(vec2(in_ - 0.885, b * in_)) - 0.042 * gBeads;
                float bead = smoothstep(0.010 + small, -0.012, ball) * clear * (i == 0 ? 0.0 : 1.0);
                gLight += ink(0.12 + 0.17 * depth) * bead * (1.0 + 0.9 * wave) * (1.0 - gWire);
                gWire = max(gWire, bead);
                // and a flower on its top.
                float petal = 0.27 + 0.07 * cos((i == 0 ? 9.0 : 2.0) * a) - in_;
                float bloom = smoothstep(-0.01 - small, 0.01 + small, petal) * smoothstep(0.35, 0.1, small) * (1.0 - gDoor) * (i == 0 ? 0.0 : 1.0);
                gLight += mix(ink(0.02 + 0.17 * depth), ink(0.24 + 0.17 * depth), smoothstep(0.02, 0.26, petal)) * bloom * (0.30 + 1.1 * smoothstep(0.05, 0.0, petal) + 0.9 * smoothstep(0.16, 0.24, petal)) * (1.0 - gWire);
                gWire = max(gWire, 0.85 * bloom);
            }
        }
        fresh = 0.0;
        if (gDoor > 0.5) break;
        // The map itself: z to the n and c over z to the n, and how far it stretches.
        r = max(r, 0.012);
        // n is 3, 4, 5 or 6, so its powers are multiplied out.
        vec2 d1 = z / max(length(z), 1e-6), d2 = mul(d1, d1), d3 = mul(d2, d1);
        vec2 e = n < 3.5 ? d3 : n < 4.5 ? mul(d2, d2) : n < 5.5 ? mul(d2, d3) : mul(d3, d3);
        float r2 = r * r, r3 = r2 * r, up = n < 3.5 ? r3 : n < 4.5 ? r2 * r2 : n < 5.5 ? r2 * r3 : r3 * r3;
        vec2 zn = up * e, zi = mul(c, vec2(e.x, -e.y)) / up;
        vec2 f = zn + zi;
        if (i == 0 && first < 0.6 && dot(f, f) > FF_R * FF_R) gDoor = 1.0;
        if (drawn && depth < 1.5) { gNote = mod(floor(a * n / FF_TAU * 2.0 + 24.0) + 5.0 * depth, 12.0); gSector = 0.5 - 0.5 * cos(a * n * 2.0); }
        D = mul(D, n / r * mul(zn - zi, vec2(d1.x, -d1.y)));
        z = f;
        stretch = length(D);
        if (px * stretch > 1.5 * max(1.0, dot(z, z) / (FF_R * FF_R))) break;
    }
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
    float bars = mod(SND_BAR_COUNT, 500.0);
    float walk = bars + smoothstep(0.0, 1.0, phase);
    float climb = SND_CLIMB, held = SND_IN_BUILD, drop = SND_IN_DROP;
    vec3 clock = uSoundTimeSped;
    float c0 = held * smoothstep(0.0, 1.2, climb);
    float c1 = held * smoothstep(1.0, 2.2, climb);
    float c2 = held * smoothstep(2.0, 3.2, climb);
    float c3 = held * smoothstep(3.0, 4.4, climb);

    float c4 = held * smoothstep(4.2, 6.0, climb);

    float tone = 0.55 + 0.9 * (k3 - 0.5) + 0.12 * SND_SECTION_GLIDE + 0.018 * walk + 0.02 * drop;
    for (int i = min(int(uLife), 0); i < FF_INKS; i++) {
        float x = float(i) / float(FF_INKS);
        float t = tone + 0.30 - 0.24 * (1.0 - cos(FF_TAU * x));
        vec3 c = 0.5 + 0.5 * cos(FF_TAU * (vec3(0.0, 0.33, 0.67) - t));
        c = neonPal(mix(c, c * c * 1.35, 0.75), t);
        gInk[i] = max(mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, 1.4), 0.0);
    }

    float open_ = push * (bass - 0.45) * awake;
    gClock = 0.35 * walk + 0.10 * clock.y;
    gOpen = 1.1 * (k4 - 0.5) + 0.48 + 0.25 * neonForm() + 0.16 * c0 + 0.10 * c2;
    gWind = 1.5 * (k2 - 0.5) + 0.10 * sin(0.45 * walk);
    gTurnBy = 2.4 * (k2 - 0.5) + 0.30 * (mids - 0.5) * awake;
    gDome = (0.30 + 1.3 * k5) * (1.0 + 0.3 * uFrontLayer) * (1.0 + 0.22 * open_ + 0.45 * c2);
    gRounds = 1.0 + 4.2 * k1 + clamp(uFractal, 0.0, 1.0) + 0.02 * min(uSteps - 90.0, 0.0);
    gWide = 0.016 + 0.045 * k3;
    gPart = 0.09 * push * snare;
    gBeads = 0.8 + 0.5 * clamp(uSpawn, 0.0, 1.0) + 0.35 * hat + 0.25 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * awake;
    gMore = clamp(uFormula, 0.0, 1.0) > 0.5 ? 1.0 : 0.0;
    gWaveAt = mix(4.0, 0.0, sqrt(kick));
    gWaveOn = push * smoothstep(0.0, 0.5, kick) * smoothstep(4.0, 2.6, gWaveAt);
    gNoteOn = awake * smoothstep(0.02, 0.35, SND_LEVEL);

    // ---- the eye ----
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float up = 0.94 + 0.20 * sin(1.7 * walk + 0.4) * (1.0 - 0.7 * held) - 0.15 * c0 + 0.30 * c1 - 0.40 * c2 + 0.75 * c3;
    up = mix(up, 1.50, drop);
    float dist = 2.25 + 0.65 * sin(2.1 * walk) * (1.0 - 0.6 * held) - 0.5 * c0 + 0.9 * c1 - 1.1 * c2 + 0.6 * c3 - 1.1 * c4;
    dist *= mix(1.25, 1.0, smoothstep(0.45, 1.0, narrow)) * (1.0 - 0.2 * uCamDolly) * uCamFocal / 1.6;
    dist = mix(dist, -0.15, drop);
    float az = 0.35 * walk + 0.08 * clock.y;
    vec3 F = -vec3(cos(up) * cos(az), sin(up), cos(up) * sin(az));
    vec3 X = normalize(vec3(F.z, 0.0, -F.x));
    mat3 B = mat3(X, cross(F, X), F);
    vec3 aim = mix(mix(1.0, 0.35, max(c1 - c2, c3)), 0.12, drop) * 1.0 * vec3(sin(1.3 * walk), 0.0, cos(1.1 * walk));
    vec3 ro = aim - F * dist + B * vec3(0.12 * clamp(uCamPos.xy, -1.5, 1.5), 0.0);
    vec3 rd = normalize(B * uCamBasis * vec3(uv, uCamFocal * mix(1.0, 0.72, drop)));
    float px = 1.3 / (uResolution.y * max(uCamFocal, 0.2));
    vec3 key = normalize(vec3(0.0, 0.5 + 0.6 * clamp(SND_PITCH_HEIGHT, 0.0, 1.0), 0.0) + 0.35 * X + 0.75 * normalize(vec3(F.x, 0.0, F.z)));

    // The dark behind it all flows.
    vec2 z = rd.xz / (0.35 + abs(rd.y));
    float stir = 0.2 * clock.y + 0.1 * clock.x;
    for (int i = 0; i < 2; i++) z += (0.15 + 0.3 * neonFlow()) * sin(2.3 * z.yx + vec2(stir, 1.4 - stir) + float(i));
    float swirl = 0.5 + 0.5 * sin(2.1 * z.x + 1.6 * sin(1.7 * z.y + stir));
    vec3 dark = ink(0.45 + 0.12 * swirl);
    dark = dark * dark * (0.05 + 0.15 * swirl);

    // First the domed sheet, found by walking the ray down to it; then the plates under it, one after another.
    float apart = 0.9 + 0.7 * k5;
    float fall = 0.30 * walk + 0.10 * clock.x;
    float passed = fract(fall), plateNo = floor(fall);
    float t = 0.02, high = 0.60 * gDome * (1.0 + 0.7 * gWaveOn) + 0.02;
    if (ro.y > high && rd.y < -0.001) t = (high - ro.y) / rd.y;
    int state = rd.y < -0.001 && drop < 0.98 ? 0 : 2;
    int most = int(clamp(uSteps * 0.5, 20.0, float(FF_MARCH)));
    int plate = 0, tries = 0;
    float deep = t, under = 1.0, stride = 1.03 * high / max(-rd.y, 0.05) / float(most);
    float before = t, gap = 1.0, over = 0.0;
    vec3 col = vec3(0.0);
    float left = 1.0;
    float lift = 0.0;
    // Above the horizon hang more plates, going up.
    bool above = rd.y > -0.001;
    for (int i = min(int(uLife), 0); i < FF_MARCH + 9 + 2 * FF_PLATES; i++) {
        if (left < 0.03) break;
        float level = 0.0, seed = 0.0;
        if (state >= 2) {
            if (plate >= FF_PLATES) break;
            level = above ? 2.6 + apart * (float(plate) + passed) : -apart * (float(plate) + 1.0 - passed);
            seed = plateNo + float(plate) + 1.0;
            t = (level + (above ? -lift : lift) - ro.y) / (abs(rd.y) < 1e-3 ? 1e-3 : rd.y);
            if (t < 0.02) { plate++; lift = 0.0; state = 2; continue; }
            // Where the sheet above hides all but a trace, how high this one stands cannot be told: drawn flat, and coarser.
            if (left < 0.2) state = 3;
        }
        vec3 p = ro + rd * t;
        bool drawn = state == 1 || state == 3;
        vec2 q = p.xz - (state >= 2 ? drop : 0.0) * (vec2(sin(1.1 * level), cos(0.8 * level)) * 0.45 - vec2(0.0, 0.45));
        q += (0.05 * neonFlow() + 0.05 * neonChaos()) * sin(2.0 * q.yx + stir + seed);
        // The rings can be wound to spirals.
        float wind = gWind * log(0.25 + dot(q, q));
        q = mat2(cos(wind), sin(wind), -sin(wind), cos(wind)) * q;
        lace(q, seed, drawn ? (left < 0.2 ? 6 : 13) : (state == 0 ? 6 : 5), px * t / sqrt(max(abs(rd.y), 0.05)), drawn);
        if (state == 0) {
            float d = p.y - gHigh;
            if (d < 0.0 && over < 0.5) over = 1.0;
            if (tries >= most || (over < 0.5 && d < 0.001 * t)) { state = 1; continue; }
            if (over > 0.5) {
                // Past it: the place is closed in on between the last one above and the first one below.
                if (d < 0.0) { deep = t; under = -d; } else { before = t; gap = d; }
                over += 1.0;
                t = mix(before, deep, clamp(gap / max(gap + under, 1e-6), 0.2, 0.8));
                if (over > 5.5) state = 1;
                continue;
            }
            before = t; gap = d;
            t += max(d / (1.0 + 0.7 * length(gSlant)), stride);
            tries++;
            continue;
        }
        if (state == 2) { lift = gHigh * 0.8; state = 3; continue; }

        // ---- a sheet of lace ----
        vec3 n = normalize(vec3(-gSlant.x, 1.0, -gSlant.y));
        float ndv = clamp(-dot(n, rd), 0.0, 1.0), fr = pow(1.0 - ndv, 3.0);
        float dif = max(dot(n, key), 0.0);
        float hot = pow(max(dot(reflect(rd, n), key), 0.0), 28.0);
        float note = sndChroma(gNote);
        note = note * note * gNoteOn * gSector;
        vec3 skin = ink(0.34 + (0.13 + 0.12 * uEscapeColor) * gDeep + 0.10 * gInner);
        vec3 film = skin * skin * (0.02 + 0.45 * dif * dif + 0.6 * note * (0.3 + gInner)) + ink(0.62 + 0.1 * gDeep) * fr * 0.35;
        vec3 here = film * (1.0 - gWire) + gLight * (0.65 + 0.5 * dif) * mix(1.0, neonGlow(), 0.8);
        here += vec3(1.0, 0.95, 0.85) * hot * (0.25 + 0.5 * gWire);
        // Domes shade the ground at their feet.
        here *= 1.0 - 0.45 * uShadow * (1.0 - dif) * (1.0 - gWire);
        float solid = mix(mix(0.92, 0.55, min(gHue, 1.0)), 1.0, gWire);
        if (state == 1) {
            solid *= (1.0 - gDoor * (1.0 - gWire)) * (1.0 - drop);
            float fog = 1.0 - exp(-0.02 * t * t);
            here = mix(here, dark * 1.3, fog);
            state = 2;
        } else {
            float far_ = above ? 1.0 + float(plate) + passed : float(plate) + 1.0 - passed;
            float fog = 1.0 - exp(-0.012 * t * t);
            here = mix(here, dark * 1.3, fog * (1.0 - drop));
            solid *= (1.0 - gDoor * (1.0 - gWire)) * smoothstep(0.05, 0.5, t) * smoothstep(float(FF_PLATES), float(FF_PLATES) - 1.5, far_);
            // The one that comes up under the domed sheet fades before it gets there.
            solid *= mix(smoothstep(0.0, 1.0, far_), 1.0, drop);
            here *= exp(-0.16 * t * mix(1.6, 0.8, drop)) * (0.75 + 0.5 * uBackLayer) * mix(1.3, 1.15, drop);
            plate++;
            lift = 0.0;
            state = 2;
        }
        col += left * solid * here;
        left *= 1.0 - solid;
    }
    col += left * dark;
    fragColor = vec4(neonFinish(col, 1.15), 1.0);
}
