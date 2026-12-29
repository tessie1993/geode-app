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

// Lucid Bulge: one living skin that swells into domes and sinks into wells, carved all over with what the brain draws by itself.
//
// Fractal family: Kluever's form constants (tunnels, spirals, honeycombs, cobwebs), each cell of them holding them again.
//
// What people see with their eyes shut is nearly always one of four patterns. The eye's picture reaches the brain
// through a logarithm (buCortex), and there each of the four is only a few plain waves. Here three waves run over the
// skin. One alone is a tunnel or a spiral, two are a cobweb, three together a honeycomb, so their loudness slides one
// form into the next without a cut. The middle of every cell is a new eye, with its own logarithm and its own three waves.
// THE SKIN is the inside of a great ball. Its hubs, where the patterns run together without end, stand out as domes or
// sink as wells, and one line of complex arithmetic joins them, so the spiral that leaves one is the spiral that enters the next.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       the domes fill like lungs
//   kick       a swelling leaves the great dome and runs over the whole skin, wells and all
//   snare      the honeycomb snaps to a single wave, and closes again
//   mids       wind the spirals
//   notes      every cell belongs to a note and is lit from inside while it sounds
//   hats       glint on the ridges
//   build      bar by bar: rays, spirals, cobweb, honeycomb; the relief deepens and the eye comes nearer
//   drop       the skin turns inside out: domes become wells, wells become towers, and we hang over the deepest
//   section    another key of colour, another way round
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE Breath, TEXTURE Eyes in eyes, FLOW Winding, TONE Skin colour, BUILD Relief, SPACE Room
//
// Complexity (Morph) leans to the honeycomb, Warp and Turbulence bend the skin's pattern, Fractal deepens the cells,
// Spawn swells the lesser domes, Front layer the great one, Back layer the ball round it.
//
// Written from Bressloff and Cowan's account of the cortical map; no code was taken from any published shader.

#define BU_TAU 6.2831853
#define BU_STEPS 88
#define BU_HUBS 5

vec3 gInk[12];
vec3 gHub[BU_HUBS];     // where a hub sits on the skin, seen from the ball's middle
vec2 gRoot[BU_HUBS];    // and in the flat picture of it
float gDome[BU_HUBS];   // how far it stands out, below 0 how deep it sinks
float gBall;
float gTall;
float gLean;            // the pattern climbs the domes: + when the great hub is a dome
vec3 gTurnN;            // the three waves: how often each goes round,
vec3 gRiseK;            // how fast it climbs,
vec3 gLoud;             // how loud it is
vec3 gRun;              // and how far it has run
float gRelief;
float gNest;
float gRing;
float gRingK;
float gBend;
float gTime;
// what buSkin() met
vec2 gCell;             // the cell's number
vec2 gIn;               // the place in it
float gHigh;            // relief, -1..1
float gHigh2;
float gHigh3;
float gLog;             // the cortex's depth: the logarithm of the distance from the hubs
float gUp;              // how far it stands off the ball

vec3 buInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

float buHash(vec2 p) {
    vec3 q = fract(p.xyx * vec3(0.1453, 0.1621, 0.1379));
    q += dot(q, q.yzx + 27.71);
    return fract((q.x + q.y) * q.z);
}

float buMin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

vec2 buMul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 buDiv(vec2 a, vec2 b) { return vec2(dot(a, b), a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-9); }

/** The hexagon that a place of the wave lattice lies in: its number, and the place in it, about 1 across. */
vec4 buHex(vec2 q) {
    vec2 s = vec2(1.0, 1.7320508);
    vec4 c = floor(vec4(q, q - vec2(0.5, 0.8660254)) / s.xyxy + 0.5);
    vec4 h = vec4(q - c.xy * s, q - (c.zw * s + vec2(0.5, 0.8660254)));
    return dot(h.xy, h.xy) < dot(h.zw, h.zw) ? vec4(h.xy, c.xy) : vec4(h.zw, c.zw + 0.5);
}

/** Three waves at 120 degrees with their loudness; ridged a little, about -1..1. */
float buWaves(vec3 ph, vec3 loud) {
    float v = dot(cos(ph), loud) / (loud.x + loud.y + loud.z);
    return v;
}

/** The skin's distance at p (the ball's middle at 0), with the carving: the great waves always, the cells' own when fine. */
float buSkin(vec3 p, bool fine) {
    float r = length(p);
    float d = gBall - r;
    float up = d;
    for (int i = 0; i < BU_HUBS; i++) {
        vec3 at = gHub[i];
        float R = gDome[i];
        if (R > 0.02) {
            // A dome is a ball half sunk; in the drop it is drawn out to a tower.
            vec3 e = p - at * (gBall - 0.55 * R);
            e += at * clamp(-dot(e, at), 0.0, gTall * R);
            d = buMin(d, length(e) - R, 0.55 * R + 0.05);
        }
        else if (R < -0.02) {
            // A well is a ball let into the wall, and in the drop a shaft.
            vec3 e = p - at * (gBall - 0.30 * R);
            e -= at * clamp(dot(e, at), 0.0, -0.7 * gTall * R);
            d = -buMin(-d, length(e) + R, -0.7 * R);
        }
    }
    up -= max(d, 0.0);
    gUp = up;
    // The flat picture of the ball, from its top.
    vec2 z = p.xz / max(r - p.y, 0.02 * r);
    z += gBend * 0.10 * sin(3.1 * z.yx + vec2(0.0, 2.0) + 0.31 * gTime);
    vec2 w = vec2(1.0, 0.0), crowd = vec2(0.0);
    for (int i = 0; i < BU_HUBS; i++) {
        vec2 e = z - gRoot[i];
        bool well = (i & 1) == 1;
        w = well ? buDiv(w, e) : buMul(w, e);
        crowd += (well ? -e : e) / max(dot(e, e), 1e-6);
    }
    float l = 0.5 * log(max(dot(w, w), 1e-9)) - gLean * up;
    float a = atan(w.y, w.x);
    gLog = l;
    vec3 ph = gTurnN * a + gRiseK * l - gRun;
    // The kick: a swelling that travels along the logarithm, so it is born at the hub and crosses everything.
    float ring = l - gRing;
    ring = gRingK * exp(-5.0 * ring * ring);
    float h = buWaves(ph, gLoud);
    float small = clamp(1.6 * (abs(d) + 0.25), 0.0, 1.0);
    gHigh = h;
    float scale = clamp(0.60 * gBall / ((1.0 + dot(z, z)) * (0.35 + length(crowd))), 0.0, 1.0);
    if (fine) {
        // The cell, its own eye, its own waves.
        vec2 q = vec2(ph.x, (ph.x + 2.0 * ph.y) * 0.57735) / BU_TAU;
        vec4 c = buHex(vec2(q.y * 0.8660254 * 0.0 + q.x, q.y));
        gCell = c.zw;
        gIn = c.xy;
        float kind = buHash(c.zw + 3.7);
        float li = 0.5 * log(max(dot(c.xy, c.xy), 1e-7));
        float ai = atan(c.y, c.x);
        float spin = kind < 0.5 ? 1.0 : -1.0;
        vec3 ph2 = vec3(6.0, -3.0, -3.0) * ai * spin + vec3(1.5 * spin, 5.2, -5.2) * li + vec3(0.0, 1.0, -1.0) * 0.9 * gTime + BU_TAU * kind;
        vec3 loud2 = vec3(1.0) + 1.5 * cos(BU_TAU * (vec3(0.0, 0.33, 0.67) + kind * 3.0 + 0.05 * gTime));
        float env = smoothstep(0.52, 0.30, length(c.xy));
        gHigh2 = buWaves(ph2, max(loud2, 0.0) + 0.02) * env;
        // And once more, in the cells of the cell.
        vec2 q3 = vec2(ph2.x, (ph2.x + 2.0 * ph2.y) * 0.57735) / BU_TAU;
        vec4 c3 = buHex(q3);
        gHigh3 = cos(26.0 * length(c3.xy) - 1.7 * gTime) * smoothstep(0.5, 0.35, length(c3.xy)) * env;
        h += gNest * (0.40 * gHigh2 + 0.13 * gHigh3);
    }
    return d - gRelief * scale * small * h * 0.62 - 0.35 * ring * scale;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float live = 1.0 - neonQuiet();
    float kick = min(neonKick(), 1.0) * live;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * live;
    float hat = min(neonSparkle(), 1.0) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    vec3 clock = uSoundTimeSped;
    float into = smoothstep(0.0, 0.9, clamp(SND_BAR_PHASE, 0.0, 1.0));
    float bars = mod(SND_BAR_COUNT, 600.0) + into;
    float climb = SND_CLIMB;
    float tight = 1.0 - exp(-0.45 * climb);
    float drop = SND_IN_DROP;
    float sect = SND_SECTION_GLIDE;
    float pulse = 2.0 * k0;
    gTime = 0.7 * clock.x + 0.5 * clock.y;

    float tone = 0.9 * (k3 - 0.5) + 0.93 + 0.19 * sect + 0.045 * climb - 0.22 * drop + 0.008 * clock.y;
    for (int i = 0; i < 12; i++) {
        float x = float(i) / 12.0;
        float t = tone + 0.13 * sin(BU_TAU * x) + 0.46 * smoothstep(0.35, 0.50, x) * smoothstep(0.90, 0.75, x);
        vec3 c = 0.5 + 0.5 * cos(BU_TAU * (vec3(0.0, 0.33, 0.67) + t));
        gInk[i] = neonPal(mix(c, c * c * 1.4, 0.6), t);
    }

    // The hubs: the great one below, four round it, by turns well and dome.
    float round_ = 0.23 * gTime + 0.9 * sect;
    gBall = 6.0 * mix(0.72, 1.45, smoothstep(0.0, 1.0, k5)) * (1.0 + 0.15 * uBackLayer);
    float breath = 1.0 + 0.26 * pulse * (bass - 0.35);
    float flip = smoothstep(0.0, 1.0, drop);
    gTall = 2.2 * flip;
    gLean = 0.75 * (1.0 - 2.0 * flip);
    for (int i = 0; i < BU_HUBS; i++) {
        float fi = float(i);
        float s = mod(fi, 2.0) < 0.5 ? 1.0 : -1.0;
        float around = round_ + BU_TAU * (fi - 0.5) / 4.0 + 0.32 * sin(0.21 * gTime + 2.1 * fi);
        float out_ = mix(0.66, 0.44, flip) + 0.08 * sin(0.17 * gTime + 1.7 * fi);
        vec2 at = i == 0 ? vec2(0.0) : out_ * vec2(cos(around), sin(around));
        gRoot[i] = at;
        // Back from the picture onto the ball.
        float m = dot(at, at);
        gHub[i] = vec3(2.0 * at.x, m - 1.0, 2.0 * at.y) / (m + 1.0);
        float size = i == 0 ? 2.05 * (1.0 + 0.3 * uFrontLayer) : (1.35 + 0.35 * sin(0.33 * gTime + 2.6 * fi)) * (1.0 + 0.4 * uSpawn);
        gDome[i] = size * breath * mix(s, i == 0 ? -1.0 : s * -0.72, flip) * mix(0.35, 1.30, k4) / 0.825;
    }

    // The waves. Their windings are whole numbers and stay; everything else slides.
    gTurnN = vec3(8.0, 13.0, -21.0);
    float squash = mix(0.55, 1.0, 0.5 + 0.5 * sin(0.8 + 1.05 * bars * 0.5));
    squash = mix(squash, 1.0, tight);
    float wind = 5.0 * (k2 - 0.5) + 0.5 * sin(0.23 * gTime) + 0.35 * mids;
    gRiseK = vec3(19.63, -16.74, -2.89) * squash + wind * 0.35 * gTurnN;
    float stage = 0.5 * bars;
    gLoud = 0.62 + 0.75 * cos(BU_TAU * (vec3(0.0, 0.333, 0.667) + 0.21 * stage));
    gLoud = mix(max(gLoud, 0.0) + 0.05, vec3(1.0), clamp(max(tight, uMorph), 0.0, 1.0) * 0.85);
    gLoud *= mix(vec3(1.0), vec3(1.0, 0.25, 0.25), 0.8 * snare * min(pulse, 1.0));
    gRun = vec3(1.0, 0.35, -1.35) * (1.6 * gTime) * 0.9;
    gRelief = mix(0.10, 1.05, k4) * mix(1.0, 0.8, max(2.0 * k4 - 1.0, 0.0)) * (0.70 + 0.55 * tight + 0.45 * drop);
    gNest = mix(0.0, 1.9, k1) * (1.0 + 0.6 * uFractal);
    gBend = 1.2 * k2 + 3.0 * max(k2 - 0.5, 0.0) + 1.2 * neonFlow() + 1.2 * neonChaos();
    gRing = 5.0 * (1.0 - kick) - 2.0;
    gRingK = pulse * smoothstep(0.02, 0.35, kick);

    // The eye goes round the great dome, near and far; in the drop it hangs over the well.
    float high_ = mix(0.80 + 0.26 * sin(0.27 * gTime + 0.6), 0.62, tight);
    float dist = mix(5.6 + 0.7 * sin(0.19 * gTime), 4.1, tight);
    high_ = mix(high_, 0.74 + 0.12 * sin(0.5 * gTime), drop);
    dist = mix(dist, 4.9, drop) * (1.0 + 0.8 * max(k4 - 0.5, 0.0)) * (1.0 - 0.20 * uCamDolly);
    vec3 foot = vec3(0.0, -gBall + 1.5 * (1.0 - flip), 0.0);
    vec3 ro = foot + dist * vec3(cos(round_) * cos(high_), sin(high_), sin(round_) * cos(high_));
    ro *= min(1.0, 0.86 * gBall / length(ro));
    vec3 aim = foot + vec3(0.35 * sin(0.31 * gTime), 0.35, 0.35 * cos(0.27 * gTime));
    vec3 fw = normalize(aim - ro);
    float bank = 0.20 * sin(0.26 * gTime);
    vec3 rt = normalize(cross(fw, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(rt, fw);
    mat2 roll = mat2(cos(bank), -sin(bank), sin(bank), cos(bank));
    float narrow = clamp(uSceneView.x, 0.42, 1.0);
    float focal = uCamFocal * mix(0.92, 0.66, drop) * mix(0.72, 1.0, narrow);
    vec3 rd = uCamBasis * vec3(roll * uv, focal);
    rd = normalize(rt * rd.x + up * rd.y + fw * rd.z);
    float px = 1.4 / (uResolution.y * max(focal, 0.2));
    float pitch = mix(0.5, clamp(SND_PITCH_HEIGHT * 1.5, 0.0, 1.0), clamp(SND_PITCH_CONFIDENCE, 0.0, 1.0));

    float t = 0.02;
    int tap = 0;
    bool hit = false;
    float used = 0.0;
    vec3 n = vec3(0.0);
    float most = clamp(uSteps * 0.85, 40.0, float(BU_STEPS));
    for (int i = min(int(uLife), 0); i < BU_STEPS + 4; i++) {
        vec3 o = vec3(0.0);
        if (hit) o = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
        float d = buSkin(ro + rd * t + o * max(0.8 * px * t, 0.002), hit);
        if (hit) {
            n += o * d;
            if (++tap == 4) break;
            continue;
        }
        if (d < px * t * 1.5 || float(i) >= most) { hit = true; continue; }
        used = float(i);
        t += d * 0.62;
    }
    n = normalize(n + 1e-6);
    vec3 p = ro + rd * t;

    float lamp = sndChroma(mod(floor(gCell.x * 5.0 + gCell.y * 7.0 + 0.5), 12.0));
    lamp = lamp * lamp * live;
    float id = buHash(gCell);
    float ndv = clamp(-dot(n, rd), 0.0, 1.0);
    vec3 key = normalize(rt * 0.7 + up * (0.3 + 1.1 * pitch) - fw * 0.45);
    float lit = max(dot(n, key), 0.0);
    float back = max(dot(n, normalize(-rt + 0.2 * up - 0.1 * fw)), 0.0);
    vec3 look = reflect(rd, n);
    float edge = length(gIn);
    float inside_ = smoothstep(0.52, 0.30, edge) * min(2.0 * k1, 1.0);
    float ao = clamp(1.15 - used / 75.0, 0.2, 1.0) * mix(0.16, 1.0, smoothstep(-0.7, 0.45, gHigh)) * mix(1.0, 0.45 + 0.75 * smoothstep(-0.5, 0.5, gHigh2), inside_);
    float hue = 0.05 * gLog + 0.10 * gHigh;
    vec3 ridge = buInk(0.05 + hue);
    vec3 cell = buInk(0.42 + 0.22 * id + 0.12 * gHigh2);
    float inside = smoothstep(0.50, 0.40, edge) * smoothstep(-0.4, 0.3, gHigh) * min(2.0 * k1, 1.0);
    vec3 base = mix(ridge, cell, inside);
    base = mix(base, buInk(0.75 + hue), smoothstep(0.1, 0.5, gHigh3) * 0.7 * min(2.0 * k1, 1.0));
    // Between the cells the skin is ruled with its own level lines, fine as a banknote.
    float rule = gHigh * 2.0 + 0.35 * gHigh2 * inside_ + 0.5 * gLog - 0.15 * gTime;
    float wide = max(fwidth(rule), 1e-4);
    // Twice as many lines each time they stand twice as far apart, the new ones growing in between.
    float oct = clamp(log2(mix(0.06, 0.22, k1) / wide), 0.0, 6.0);
    float dens = exp2(floor(oct));
    float la = abs(fract(rule * dens) - 0.5) * 2.0;
    float lb = abs(fract(rule * dens * 2.0) - 0.5) * 2.0;
    float line = mix(smoothstep(0.55, 0.15, la), smoothstep(0.55, 0.15, lb), fract(oct)) * smoothstep(0.6, 0.2, wide) * (1.0 - 0.75 * inside);
    base = mix(base, buInk(0.62 + hue) * 0.55, 0.85 * line);
    vec3 col = base * (0.06 + 1.15 * lit + 0.22 * back) * ao;
    // Down a well it is dark, and at the bottom something burns.
    float pit = max(-gUp, 0.0);
    col *= mix(1.0, 0.45, smoothstep(0.3, 2.2, pit) * smoothstep(5.5, 3.5, pit));
    col += buInk(0.32) * smoothstep(2.6, 5.2, pit) * (0.12 + 0.75 * smoothstep(-0.2, 0.7, gHigh)) * (0.4 + 0.7 * bass);
    // Light from inside: the valleys glow, and the cell whose note sounds.
    col += buInk(0.60 + hue) * smoothstep(-0.25, -0.75, gHigh) * (0.10 + 0.45 * bass);
    col += cell * inside * (0.5 + 0.5 * gHigh2) * lamp * (0.1 + 2.6 * k0);
    float spec = pow(max(dot(look, key), 0.0), 36.0);
    col += mix(base, vec3(1.0, 0.95, 0.88), 0.55) * spec * (0.45 + 1.2 * hat);
    col += buInk(0.30 + 0.5 * ndv + hue) * pow(1.0 - ndv, 3.0) * 0.55;
    float ring = gLog - gRing;
    col += buInk(0.9 + hue) * gRingK * 0.6 * exp(-5.0 * ring * ring) * (0.3 + 0.7 * base);
    float mist = 1.0 - exp(-0.010 * t * t);
    col = mix(col, buInk(0.55) * 0.12, mist * 0.7);
    col *= 1.0 - 0.16 * smoothstep(0.7, 2.0, length(uv));
    col /= 1.0 + 0.35 * max(col.r, max(col.g, col.b));
    fragColor = vec4(neonFinish(col, 1.7 * neonGlow()), 1.0);
}
