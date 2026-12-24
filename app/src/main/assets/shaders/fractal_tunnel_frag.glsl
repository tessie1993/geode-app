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

// Fractal Tunnel: a bundle of tunnels walled with Herman rings, bright bands that turn for ever between two fractal shores.
//
// Fractal family: the Julia set of a rational map of degree three that keeps the unit circle, z -> u z^2 (z - a) / (1 - a z).
// With the right u the map turns a whole ring round that circle by the golden mean of a turn, and all beyond the ring's two
// ragged shores falls to zero or to infinity. In the logarithm of z the plane is a pipe, and that pipe is the tunnel: ring,
// shore, canyon, shore, ring. Where a canyon is deep enough it breaks through to the next tunnel. Every bay of a shore
// holds a smaller copy of the ring with shores and bays of its own.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       widens the rings: the shores draw back
//   kick       a swell of the walls runs in from afar, brightening them
//   snare      the coastlines light up
//   mids       turn the streams of the rings (their clock), light the lines down which the canyons fall
//   notes      six streams wind round each ring, a note to each
//   treble     sends light along the streams; hats draw the gaps between them
//   build      the rings close bar by bar till the two shores all but meet
//   drop       the tunnel opens into a hall with a pillar down the middle of it, both carved by rings, and the eye rides round it
//   section    the colours; the bars change the ring's width and carry the eye round
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Swell        how far kick, bass and snare move and light the walls
//   TEXTURE  Canyons      shallow cuts .. deep canyons with high cliffs
//   FLOW     Screw        the walls wound one way .. straight .. the other way
//   TONE     Colours      turns the colours round
//   BUILD    Ring width   shores that touch .. broad turning rings
//   SPACE    View width   close to the walls .. a wide view
//
// Speed runs the clocks. Morph widens the rings, Warp winds the walls, Turbulence sways them, Spawn deepens the canyons,
// Fractal draws more streams, Front layer brings the eye to the wall, Back layer clears the distance.
//
// Written from scratch from the published mathematics of Herman rings; no code was taken from any published shader.

#define FT_TAU 6.2831853
#define FT_GOLD 0.61803399
#define FT_STEPS 72
#define FT_INKS 12
#define FT_HALF 2.1        // from a ring to the middle of the canyon beyond its shore

vec3 gInk[FT_INKS];
float gA;                  // the map's one number: 3, the shores meet on the ring; larger, the ring is wide
float gWidest;
float gDeep;               // how deep the canyons are
float gCoast;              // how far their walls lean
float gTwist;
float gBore;               // the tunnel's radius
float gCore;               // the column's
float gSway;
float gBundle;             // how far apart the tunnels lie
float gShake;
float gWaveAt, gWaveK;
float gEyeS;
vec3 gClock;
float gPix;

// what ftMap() met
vec2 gW;                   // place on the wall: log radius and angle
float gMapA;
float gSide;               // +1 the basin of infinity, -1 that of zero, 0 the ring and all its copies
float gFar;                // distance to the shore
vec2 gZ;                   // where the map had taken it when it was caught, and after how many rounds
float gTurns;
float gMid;                // 1 in mid canyon
float gOnCore;
float gWave;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0);
    a.x += max(x - 11.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}
vec2 cmul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 cdiv(vec2 a, vec2 b) { return vec2(a.x * b.x + a.y * b.y, a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-12); }

/** The turn that gives the ring the golden mean for its rotation number, whatever a is (fitted to values found by bisection). */
vec2 ftTurn(float a, out float back) {
    float u = 1.0 / (a * a);
    float t = FT_GOLD - u * (0.0595261 + u * (-0.2763039 + u * 0.8510817));
    back = t;
    return vec2(cos(FT_TAU * t), sin(FT_TAU * t));
}
/** z -> turn z^2 (z - a) / (1 - a z). It keeps the unit circle; zero and infinity draw in all that is not of the ring. */
vec2 ftStep(vec2 z, float a, vec2 turn) {
    return cmul(turn, cmul(cmul(z, z), cdiv(z - vec2(a, 0.0), vec2(1.0, 0.0) - a * z)));
}

/** Distance to the shore from w = log z. What else is to be told of the place, ftTell() finds from where the point got to. */
float ftShore(vec2 w, float a, int most) {
    float turn_, bb = 1.0 - a * a;
    vec2 turn = ftTurn(a, turn_);
    vec2 z = exp(w.x) * vec2(cos(w.y), sin(w.y));
    float m = dot(z, z), dz = sqrt(m);           // |dz/dw|
    gSide = 0.0;
    for (int i = min(int(uLife), 0); i < most; i++) {
        // The step and its derivative, z / q^2 (2 s q + (1 - a^2) z), for one division.
        vec2 q = vec2(1.0 - a * z.x, -a * z.y), s = vec2(z.x - a, z.y);
        float over = 1.0 / max(dot(q, q), 1e-12);
        vec2 l = 2.0 * cmul(s, q) + bb * z;
        dz *= sqrt(m * dot(l, l)) * over;
        z = cmul(turn, cmul(cmul(z, z), vec2(s.x * q.x + s.y * q.y, s.y * q.x - s.x * q.y))) * over;
        m = dot(z, z);
        if (m > 4e4 || m < 1.0 / 4e4) {
            float r = sqrt(m);
            // Seen from zero, 1/z does what z does seen from infinity.
            gSide = m > 1.0 ? 1.0 : -1.0;
            gZ = z; gTurns = float(i + 1);
            return log(m > 1.0 ? r / a : 1.0 / (r * a)) * r / max(dz, 1e-9);
        }
        // So near a shore that no step can tell.
        if (m < 25.0 && m > 0.04 && dz * gPix > 40.0) return 0.0;
    }
    return 0.0;
}
/** The level, counted in rounds of the map; the angle; the potential within one round, and how far through the round. */
void ftTell(vec2 z, float a, float side, float turns, out float pot, out float arg, out vec2 round_) {
    float r = length(z), g = log(side > 0.0 ? r / a : 1.0 / (r * a)), g0 = log(200.0 / a), turn_;
    ftTurn(a, turn_);
    pot = turns - log2(max(g, 1e-3));
    round_ = vec2(g / g0, clamp(2.0 - g / g0, 0.0, 1.0));
    // The angle that exactly doubles with every round, so that the lines of one level run on into the next.
    arg = side * (atan(z.y, z.x) + FT_TAU * turn_) + 0.5 * FT_TAU;
}

vec2 ftAxis(float s) { return gSway * vec2(sin(0.62 * s), cos(0.47 * s + 1.0)); }

float ftMap(vec3 p) {
    // Not one tunnel but a bundle: each has six neighbours, so near that the canyons break through to them.
    vec2 c = p.xy - ftAxis(p.z);
    float apart = 2.0 * gBore * gBundle;
    vec2 per = apart * vec2(1.0, 1.7320508);
    vec2 a0 = floor(c / per + 0.5) * per, b0 = (floor(c / per) + 0.5) * per;
    vec2 mid0 = dot(c - a0, c - a0) < dot(c - b0, c - b0) ? a0 : b0;
    c -= mid0;
    // The two neighbours that are nearest.
    vec2 c0 = c, m0 = mid0;
    float an0 = atan(c.y, c.x) / (FT_TAU / 6.0);
    float to = floor(an0 + 0.5), then = to + (an0 > to ? 1.0 : -1.0);
    float s = p.z - gEyeS;
    float ring = abs(s) - gWaveAt;
    gWave = gWaveK * exp(-3.0 * ring * ring);
    float best = 0.0;
    vec4 k0 = vec4(0.0), k1 = vec4(0.0);
    vec3 k4 = vec3(0.0);
    float lean = 0.56 / (1.0 + 0.5 * abs(gTwist)), soft = 0.073 * gBore;
    for (int i = 0; i < 3; i++) {
        if (i > 0) {
            float way = (i == 1 ? to : then) * FT_TAU / 6.0;
            vec2 next = apart * vec2(cos(way), sin(way));
            if (0.5 * apart - dot(c0, next) / apart > 0.32 * gBore) break;
            k0 = vec4(gW, gMapA, gSide); k1 = vec4(gFar, gZ, gOnCore); k4 = vec3(gTurns, gMid, 0.0);
            c = c0 - next; mid0 = m0 + next;
        }
        float own = fract(0.618034 * floor(mid0.x / (0.5 * apart) + 0.5) + 0.35 * floor(mid0.y / (0.5 * per.y) + 0.5));
        float rho = length(c), an = atan(c.y, c.x);
        // No tunnel is quite round.
        float lobes = 0.11 * sin(3.0 * an + 0.9 * p.z / gBore + 6.0 * own) + 0.05 * sin(5.0 * an - 1.3 * p.z / gBore);
        float wall = gBore * (1.0 + lobes) - rho, core = rho - gCore;
        gOnCore = core < wall ? 1.0 : 0.0;
        float d0 = min(wall, core);
        float rad = gOnCore > 0.5 ? max(gCore, 0.3) : gBore;
        float along = p.z / rad + gOnCore * 1.3 + 4.2 * own;
        float cell = floor(along / (2.0 * FT_HALF) + 0.5);
        float x = along - 2.0 * FT_HALF * cell;
        // From ring to ring the wall is turned on by the golden angle, and each has a width of its own.
        float odd = mod(cell, 2.0) < 0.5 ? 1.0 : -1.0;
        float th = an + gTwist * s + FT_TAU * (FT_GOLD * cell + own) + gShake * sin(3.0 * along + gClock.y);
        gMapA = clamp(gA + 0.7 * sin(2.4 * cell + 1.0) * clamp(gA - 3.1, 0.0, 1.0), 3.0, gWidest);
        gW = vec2(x * odd, th);
        gSide = 0.0; gFar = 0.0; gMid = 0.0;
        float d;
        // Far from the wall there is no need to know it.
        if (d0 > gDeep * 0.5 + 0.35) d = (d0 - 0.2) * 0.8;
        // Nor that of a neighbour that does not come through to here even where it is deepest.
        else if (i > 0 && (d0 + (gDeep + 0.13) * rad) * lean < best - soft) d = -1e3;
        else {
            // Above the land a rough shore will do: one that is not found makes the way shorter, never too long.
            gFar = ftShore(gW, gMapA, d0 > 0.05 ? 6 : 14);
            // In mid canyon the walls of two neighbours meet: the floor is even there.
            float mid = smoothstep(1.75, 2.06, abs(x));
            gMid = mid;
            float h = gDeep * (1.0 - exp(-gFar / gCoast) * (1.0 - mid));
            // The land is a dish: highest along the shores, so that these are the rims of every mouth.
            float land = -0.13 * cos(min(abs(x), 1.2) * 1.3);
            d = (d0 + h * rad - land * rad * exp(-6.0 * gFar) - 0.10 * gWave) * lean;
        }
        if (i == 0) best = d;
        else {
            // Two tunnels run into one another with a rolled lip.
            float m = max(soft - abs(best - d), 0.0) / soft;
            if (d < best) { gW = k0.xy; gMapA = k0.z; gSide = k0.w; gFar = k1.x; gZ = k1.yz; gOnCore = k1.w; gTurns = k4.x; gMid = k4.y; }
            best = max(best, d) + 0.25 * soft * m * m;
        }
    }
    return best;
}

/** Where on its stream a point of the ring is: a smoothly weighted mean of its way round, turned back by what the ring turns. */
vec2 ftStream(vec2 w, float a) {
    float back;
    vec2 turn = ftTurn(a, back);
    vec2 z = exp(w.x) * vec2(cos(w.y), sin(w.y));
    vec2 sum = vec2(0.0);
    float all = 0.0;
    for (int i = min(int(uLife), 0); i < 34; i++) {
        float k = (float(i) + 1.0) / 35.0;
        float wt = exp(-0.5 / (k * (1.0 - k)));
        float m = dot(z, z);
        if (m > 1e4 || m < 1e-4) return vec2(0.0);
        float an = -FT_TAU * fract(FT_GOLD * float(i));
        sum += wt * cmul(z, vec2(cos(an), sin(an)));
        all += wt;
        z = ftStep(z, a, turn);
    }
    return sum / all;
}

vec3 ftSky(vec3 d) {
    vec3 w = d * 2.0;
    for (int i = 0; i < 2; i++) w += 0.5 * sin(w.yzx * (1.4 + 0.5 * float(i)) + vec3(0.0, 2.1, 4.2) + vec3(0.3, 0.2, 0.25) * gClock);
    float e = 0.5 + 0.5 * sin(1.6 * w.x + 1.4 * w.y - w.z);
    return mix(ink(0.90 + 0.05 * w.x), ink(0.45 + 0.05 * w.z), e) * (0.10 + 0.35 * e * e);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = max(min(neonSparkle(), 1.0), 0.6 * clamp(sndLevel(SND_TREBLE_ATT), 0.0, 1.0) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * live;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * live;
    vec3 clock = uSoundTimeSped;
    gClock = clock;
    float swing = mod(SND_BAR_COUNT, 600.0) + smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float drop = SND_IN_DROP, open = smoothstep(0.0, 1.0, drop);
    float sect = SND_SECTION_GLIDE;
    float held = 1.0 - exp(-0.5 * SND_CLIMB);
    float pulse = 2.0 * k0;

    float tone = 0.9 * (k3 - 0.5) + 0.00 - 0.13 * sect - 0.03 * SND_CLIMB - 0.145 * drop + 0.05 * SND_CHORD_HUE;
    for (int i = 0; i < FT_INKS; i++) {
        float x = float(i) / float(FT_INKS);
        float t = tone + 0.13 * sin(FT_TAU * x) + 0.45 * smoothstep(0.30, 0.45, x) * smoothstep(0.85, 0.68, x);
        vec3 c = 0.5 + 0.5 * cos(FT_TAU * (vec3(0.0, 0.34, 0.63) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.35, 0.6), t);
    }

    gA = mix(3.65 + 0.35 * sin(FT_TAU * 47.0 / 600.0 * swing), 3.16, min(1.25 * held, 1.0));
    gA = mix(gA, 5.4, open) + 0.5 * pulse * bass * (1.0 - 0.7 * held) + 2.0 * neonForm();
    // BUILD runs from shores that touch to rings that all but fill the canyons.
    gA = clamp(gA, 3.0, 6.5);
    gWidest = mix(5.8, 9.0, max(2.0 * k4 - 1.0, 0.0));
    gA = k4 < 0.5 ? mix(3.02, gA, 2.0 * k4) : mix(gA, 9.0, 2.0 * k4 - 1.0);
    gDeep = 0.42 * (1.0 + 0.4 * clamp(uSpawn, 0.0, 1.0)) * mix(0.35, 1.6, k1);
    gCoast = 0.16;
    gTwist = 1.0 * (k2 - 0.5) + 0.10 * sin(0.17 * clock.y) + 0.4 * neonFlow() + 0.14 * drop + 0.30 * held * (1.0 - drop);
    gShake = 0.10 * neonChaos();
    gBore = mix(1.0, 2.3, open);
    gCore = mix(-0.8, 0.62, open);
    gSway = mix(0.85, 0.6, open);
    gBundle = mix(1.24, 3.0, open);
    gWaveAt = mix(9.0, -1.0, sqrt(kick));
    gWaveK = pulse * smoothstep(0.02, 0.5, kick) * 0.7;

    float go = mod(0.42 * clock.x + 0.5 * clamp(uCamPos.z, -2.0, 2.0) + 0.6 * uCamDolly, 5000.0);
    gEyeS = go;
    float ride = 0.19 * clock.x + 0.8 * sin(FT_TAU * 61.0 / 600.0 * swing);
    vec2 off = vec2(cos(ride), sin(ride)) * mix(0.26 * (1.0 + 0.5 * clamp(uFrontLayer, 0.0, 1.0)), 1.42 + 0.2 * clamp(uFrontLayer, 0.0, 1.0), open);
    vec3 ro = vec3(ftAxis(go) + off, go);
    float ahead = mix(1.5, 2.2, open);
    vec3 fw = normalize(vec3(ftAxis(go + ahead) - off * mix(0.35, 0.33, open) + 0.75 * vec2(cos(0.23 * clock.x), sin(0.19 * clock.x)), go + ahead) - ro);
    vec3 rt = normalize(cross(fw, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(rt, fw);
    float bank = 0.3 + 0.35 * sin(0.15 * clock.x);
    float cb = cos(bank), sb = sin(bank);
    vec3 rd = normalize(mat3(rt * cb + up * sb, up * cb - rt * sb, fw) * (uCamBasis * vec3(uv * mix(0.7, 1.4, k5), uCamFocal)));
    float px = 1.3 / (uResolution.y * max(uCamFocal, 0.2));
    vec3 key = normalize(0.6 * up - 0.5 * rt - 0.5 * fw);

    float t = 0.05;
    bool hit = false;
    int tap = 0;
    float used = 0.0, was = 0.0, over = 0.0;
    vec3 n = vec3(0.0);
    vec2 w = vec2(0.0), at = vec2(1.0), round_ = vec2(1.0);
    float a = 4.0, side = 0.0, far_ = 0.0, pot = 0.0, arg = 0.0, turns = 0.0, mid = 0.0, core = 0.0, crest = 0.0;
    int most = int(clamp(uSteps * 0.75, 36.0, float(FT_STEPS)));
    for (int i = min(int(uLife), 0); i < FT_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = vec3(float(tap == 0), float(tap == 1), float(tap == 2));
        gPix = px * t;
        float d = ftMap(ro + rd * t + o * max(0.9 * px * t, 0.0004));
        if (hit) {
            n += o * (d - was);
            if (++tap == 3) break;
            continue;
        }
        // A step is longer than the way that is known to be free, and taken back when the next one reaches less far back.
        if (over > 0.0 && d + was < over) { t += was - over; over = 0.0; was = 0.0; continue; }
        used += 1.0;
        if (d < (0.7 + 0.025 * used) * px * t || i == most) {
            hit = true; was = d;
            w = gW; at = gZ; turns = gTurns; mid = gMid; a = gMapA; side = gSide; far_ = gFar; core = gOnCore; crest = gWave;
            continue;
        }
        over = 1.25 * d; was = d;
        t += over;
        if (t > 24.0) break;
    }
    vec3 beyond = ftSky(rd) + mix(ink(0.03), vec3(1.0, 0.85, 0.7), 0.10 * (1.0 - open)) * mix(0.65, 0.25, open);
    vec3 col = beyond;
    if (hit) {
        n = normalize(n + 1e-9);
        vec3 look = reflect(rd, n);
        float lit = max(dot(n, key), 0.0), back = max(dot(n, -key), 0.0);
        float c1 = clamp(-dot(n, rd), 0.0, 1.0);
        float fr = pow(1.0 - c1, 4.0);
        float foot = px * t / (core > 0.5 ? gCore : gBore) / max(c1, 0.25);
        vec3 c;
        if (side == 0.0) {
            vec2 h = ftStream(w, a);
            float r = length(h), an = atan(h.y, h.x);
            // Six streams wind round the ring together, and so round every one of its copies in the bays.
            float lane = log(max(r, 1e-3)) * (2.2 + 6.0 * clamp(uFractal, 0.0, 1.0)) + 6.0 / FT_TAU * an - 0.7 * clock.y;
            float id = floor(lane), f = lane - id;
            id = mod(id, 6.0);
            float fw_ = clamp(foot * 9.0, 0.0, 0.5);
            float note = sndChroma(mod(id * 7.0, 12.0));
            note = note * note * live;
            float bank_ = smoothstep(0.0, 0.10 + fw_, f) * smoothstep(1.0, 0.90 - fw_, f);
            float run = 0.5 + 0.5 * sin(4.0 * an + 1.3 * clock.z * (mod(id, 2.0) < 0.5 ? 1.0 : -1.0) + id);
            float seen = step(1e-3, r);
            c = ink(0.30 + 0.02 * id) * (0.06 + 0.45 * lit);
            c = mix(c, ink(0.36 + 0.045 * id) * (0.05 + 0.45 * lit + 0.5 * run * run * run + 1.4 * note), bank_ * seen * 0.9);
            c += ink(0.55) * (1.0 - bank_) * seen * (0.08 + 0.7 * hat) * smoothstep(0.35, 0.1, fw_);
        } else {
            ftTell(at, a, side, turns, pot, arg, round_);
            round_.x *= 1.0 - mid;
            float hue = side > 0.0 ? 0.93 : 0.06;
            // The lines down which everything falls, each forking in two.
            float vis = smoothstep(0.14, 0.03, foot / max(far_, 1e-4)) * smoothstep(0.02, 0.2, round_.x);
            // Angle and height double together, so curves that wind down the slope run on from round to round, and fork.
            float wind = (arg + 0.9 * round_.x * log(200.0 / a) * side);
            float old = abs(sin(wind)), new_ = abs(cos(wind));
            float thick = 0.07 * round_.x;
            float soft = 0.05 + 2.0 * foot / max(far_, 1e-4);
            float tree = max(smoothstep(thick + soft, 0.0, old), smoothstep(thick + soft, 0.0, new_) * round_.y) * vis;
            c = ink(hue + 0.02 * pot) * (0.10 + 0.75 * lit + 0.25 * back);
            c *= 1.0 + 0.45 * mix(cos(2.0 * wind), cos(4.0 * wind), round_.y) * vis;
            c += ink(0.50) * tree * (0.25 + 0.9 * mids);
            c *= 0.35 + 0.65 * exp(-1.2 * far_);
        }
        float shore = exp(-far_ * 26.0) * (side == 0.0 ? 0.0 : 1.0);
        c += ink(0.55) * shore * (0.35 + 1.4 * snare);
        c += ftSky(look) * (0.15 + 1.0 * fr);
        c += mix(ink(0.4), vec3(1.0, 0.95, 0.88), 0.6) * pow(max(dot(look, key), 0.0), 30.0) * 0.4;
        c *= 1.0 + 0.9 * crest;
        c *= 1.0 - 0.5 * smoothstep(20.0, 70.0, used);
        // The light comes from the far end.
        c *= mix(0.38, 1.5, smoothstep(0.1, 4.5, t / gBore));
        // Deeper in, what faces away from the light falls into shade, so that the mouths stay clear.
        c *= mix(1.0, 0.35 + 0.95 * smoothstep(-0.5, 0.8, dot(n, key)), smoothstep(1.0, 4.0, t / gBore));
        col = mix(c, beyond, 1.0 - exp(-0.0025 * (1.0 - 0.6 * uBackLayer) * t * t));
    }
    col /= 1.0 + 0.35 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.6 * neonGlow()), 1.0);
}
