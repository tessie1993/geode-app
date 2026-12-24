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

// Loom Rope: a hawser wound until it can take no more, and throws loops; the loops wind up and throw loops of their own.
//
// Fractal family: plectonemes, what a twisted cord does with twist it has no room for (Calugareanu: twist and writhe
// add up to one number that cannot change). A loop leaves the cord, its two halves wind about each other like the cord
// they came from, and at its side the same thing happens again, a third as large. Every cord is laid of cords.
// The far wall is wound with rope as a drum is: ropes laid side by side, each a rope of ropes.
//
// ---- audio ------------------------------------------------------------------
//
//   bass       winds the hawser tighter: the lay grows steep and the strands swell
//   kick       a jolt runs along the rope both ways and throws the loops out as it passes; it runs over the wall as well
//   snare      whips the loops round, and they swing back
//   notes      light the strand that has that note
//   mids       swing the loops; hats: glints on the lay of the cords
//   build      bar by bar the loops grow longer, then loops come out of the loops
//   drop       the tension goes: the hawser flies open round us into a lantern of five long strands, and we are inside
//   section    the colours
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Jolt, TEXTURE Lay, FLOW Swing, TONE Dye, BUILD Loops, SPACE Lantern
//
// Morph opens the hawser, Formula turns the loops along the rope instead of out from it, Warp and Turbulence bend the way and fray
// the cords, Spawn sets more loops, Fractal lengthens the loops' loops, Front layer the girth, Back layer the light of
// the wall, Soft shadows the dark between cords, Escape colour how far a loop's hue goes from its cord's, Detail the search.
//
// Own code.

#define RP_TAU 6.2831853
#define RP_STEPS 90
#define RP_STRANDS 5.0
#define RP_SECTOR 1.2566371
#define RP_INKS 8

vec3 gInk[RP_INKS];
float gGo;        // where along the rope we are
float gLay;       // how steep the hawser is laid, radians to a length
float gSpin;
float gOpen;      // 0 shut, 1 a lantern
float gWide;      // how wide the lantern
float gGirth;
float gLong;      // how long the loops are
float gLong2;     // and the loops' loops
float gWind;      // how tight a loop's halves are wound
float gSwing;
float gCell;
float gPly;
float gFray;
float gJolt;      // where the jolt is, and how strong
float gJoltOn;
float gTurn;
vec3 gBend;
vec3 gEye;

// What the last look saw: which strand, which generation; round and along the cord; how deep in.
vec3 gWho;
vec2 gRound;
float gHalo;

vec3 ink(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 8.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0);
    a.x += max(x - 7.0, 0.0);
    a = a * a * (3.0 - 2.0 * a);
    b = b * b * (3.0 - 2.0 * b);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b;
}
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, s, -s, c); }
vec2 way(float z) { return gBend.x * vec2(sin(gBend.y * z), cos(0.8 * gBend.y * z + 1.0)); }
float hash(float n) { return fract(sin(n * 91.345) * 47453.5453); }

/** How far the strands stand from the middle. */
float stand(float z) {
    float s = z - gGo;
    return mix(0.315 * gGirth, 0.34 + gWide * exp(-0.030 * s * s), gOpen);
}
float joltAt(float z) {
    float s = abs(z - gGo) - gJolt;
    return gJoltOn * exp(-0.8 * s * s);
}

/** Two halves of a loop wound round each other: x along it, y the way the cord lay it came from. */
vec4 pair(vec3 q, float len, float wide, float r, float wind) {
    float x = clamp(q.x, 0.0, len);
    float tip = clamp((len - x) / (2.4 * wide), 0.0, 1.0);
    // Open where it leaves the cord, and open again at the tip, where one half turns into the other.
    float eyelet = (len - x) / (2.2 * wide) - 1.0;
    float a = wide * sqrt(tip * (2.0 - tip)) * (1.0 + 0.7 * exp(-x / (1.2 * wide)) + 0.45 * exp(-2.0 * eyelet * eyelet));
    float ph = wind * x;
    q.yz = rot(-ph) * q.yz;
    float side = q.y < 0.0 ? -1.0 : 1.0;
    vec2 c = vec2(q.y * side - a, q.z * side / sqrt(1.0 + wind * wind * a * a));
    float d = length(vec3(c, q.x - x));
    return vec4(d - r, c, x);
}

/** The laid surface of a cord: round it and along it, in turns of its yarns; how far in the valley between two yarns. */
float valley(float x) { return 1.0 - abs(sin(0.5 * x)); }

float map(vec3 p) {
    p.xy -= way(p.z);
    float s = p.z - gGo;
    float A = stand(p.z);
    float rho = length(p.xy);
    float phi = gLay * s + gSpin;
    float a = atan(p.y, p.x) - phi;
    float k = floor(a / RP_SECTOR + 0.5);
    a -= k * RP_SECTOR;
    k = mod(k, RP_STRANDS);
    float jolt = joltAt(p.z);
    float r = 0.185 * gGirth * (1.0 + 0.12 * jolt);
    float d = 1.0e3, out_ = rho - A - 1.9 * r;
    gHalo = 1.0e3;
    if (out_ > 0.12) d = out_;
    else {
        // The strand's own frame: out from the middle, and round.
        vec2 c = vec2(rho * cos(a) - A, rho * sin(a) / sqrt(1.0 + gLay * gLay * A * A));
        // Three cords make a strand, laid against the lay of the hawser; where the strand flies open they part too.
        float puff = gOpen * (0.5 + 0.5 * sin(1.3 * p.z + 1.9 * k));
        float B = r * mix(0.52, 1.45, puff * puff), lay2 = mix(-4.2, -2.1, gOpen);
        float a2 = atan(c.y, c.x) - lay2 * p.z - 0.5 * gSpin;
        float k2 = floor(a2 / 2.0943951 + 0.5);
        a2 -= k2 * 2.0943951;
        k2 = mod(k2, 3.0);
        float l2 = length(c), r2 = 0.50 * r;
        vec2 e = vec2(l2 * cos(a2) - B, l2 * sin(a2) / sqrt(1.0 + lay2 * lay2 * B * B));
        d = length(e) - r2;
        gHalo = d;
        gWho = vec3(k, 0.0, 0.4 * k2);
        float round_ = atan(e.y, e.x) * 4.0 + 17.0 * p.z;
        if (d < 0.05) d += gPly * r2 * valley(round_);
        gRound = vec2(round_, 17.0 * p.z);
    }
    // The heart, a thin cord down the middle: it only shows when the hawser is open.
    float heart = 0.085 * gGirth * (1.0 + 0.25 * jolt) * smoothstep(-0.8, 2.2, s);
    if (gOpen > 0.02 && rho - heart < d) {
        float round_ = atan(p.y, p.x) * 5.0 - 13.0 * p.z;
        float e = rho - heart * gOpen;
        gHalo = min(gHalo, e);
        if (e < 0.05) e += 0.8 * gPly * heart * valley(round_);
        if (e < d) { d = e; gWho = vec3(2.0, 1.0, 0.0); gRound = vec2(round_, 26.0 * p.z); }
    }
    // Loops leave the strands by turns (the heart, when it is bare), every one a little further along and two strands on.
    float base = floor(p.z / gCell + 0.5);
    float side = p.z / gCell > base ? 1.0 : -1.0;
    for (int j = 0; j < 3; j++) {
        float i = base + (j == 0 ? 0.0 : (j == 1 ? side : -side));
        float zi = i * gCell, ki = mod(2.0 * i, RP_STRANDS);
        float h = hash(mod(i, 128.0) + 3.0), jo = joltAt(zi);
        float grow = clamp(0.62 + 0.38 * sin(gTurn + RP_TAU * h) + 0.40 * jo, 0.0, 1.35);
        float len = gLong * grow * mix(1.0, smoothstep(0.1, 1.7, zi - gGo), gOpen);
        if (len < 0.04) continue;
        float th = gLay * (zi - gGo) + gSpin + RP_SECTOR * ki, Ai = mix(stand(zi), 0.05, gOpen);
        vec2 u = vec2(cos(th), sin(th));
        vec3 b = vec3(dot(p.xy, u) - Ai, p.z - zi, dot(p.xy, vec2(-u.y, u.x)));
        if (length(b) - len - 0.55 > d) continue;
        // They swing about the place they leave from.
        float dir = gSwing * 0.45 * sin(gTurn * 0.7 + 6.0 * h);
        b.xz = rot(-dir) * b.xz;
        // They bend as whips do, the tip last.
        float bow = max(b.x, 0.0);
        b.y -= (uFormula + 0.10) * bow * bow * (h > 0.5 ? 0.6 : -0.6);
        b.z -= gSwing * 0.14 * bow * bow * sin(gTurn + 9.0 * h - 1.2 * bow);
        float w = min(0.090, 0.20 * len) * gGirth, r1 = min(0.052, 0.13 * len) * gGirth;
        // A short one is wound as often as a long one, nearly.
        float wind = gWind + 5.0 / (len + 0.22);
        float ball = length(b - vec3(clamp(b.x, 0.0, len), 0.0, 0.0)) - w * 2.7 - 0.9 * gLong2 - r1;
        if (ball > 0.15) { d = min(d, ball); continue; }
        vec4 e = pair(b, len, w, r1, wind);
        gHalo = min(gHalo, e.x);
        float g = atan(e.z, e.y) * 3.0 + 26.0 * e.w;
        if (e.x < 0.03) e.x += gPly * r1 * valley(g);
        if (e.x < d) { d = e.x; gWho = vec3(ki, 1.0, e.w / max(len, 0.01)); gRound = vec2(g, 26.0 * e.w); }
        // And their loops.
        if (gLong2 > 0.02) {
            float c2 = 0.27, i2 = clamp(floor(b.x / c2), 0.0, floor(max(len - 0.12, 0.0) / c2));
            float x0 = (i2 + 0.5) * c2;
            vec3 t = vec3(b.x - x0, b.yz);
            t.yz = rot(-(wind * x0 + 1.5708 * i2)) * t.yz;
            t = vec3(abs(t.y), t.x, t.z);
            float len2 = gLong2 * smoothstep(0.0, 0.45, len - x0 - 0.02) * (0.75 + 0.25 * sin(gTurn * 1.3 + 2.0 * i2 + 5.0 * h));
            vec4 f = pair(t, len2 + 0.02, 0.042, 0.024, gWind * 2.4);
            gHalo = min(gHalo, f.x);
            if (f.x < d) { d = f.x; gWho = vec3(ki, 2.0, f.w / max(len2, 0.01)); gRound = vec2(atan(f.z, f.y) * 2.0 + 60.0 * f.w, 60.0 * f.w); }
        }
    }
    // Loops further along than these have not been looked at.
    d = min(d, 1.5 * gCell - abs(p.z - base * gCell));
    return max(d * 0.82, 0.42 - length(p + vec3(way(p.z), 0.0) - gEye));
}

/** The drum: rope laid by rope, and each of them rope; x round it (it closes after 14 pi), y along. */
vec3 drum(vec2 u, float w, float tone, float light, float jolt) {
    u += 0.30 * vec2(sin(0.9 * u.y + 0.13 * gTurn), sin(0.7142857 * u.x - 0.17 * gTurn)) * (1.0 + uWarp);
    float shade = 1.0, hue = 0.0;
    float size = 1.9;
    // Eight ropes go round, each of 48 strands, those of 133 cords: whole numbers, so there is no seam.
    vec2 q = rot(-0.35289) * u;
    for (int i = 0; i < 3; i++) {
        float x = q.y / size, id = floor(x);
        float o = 2.0 * (x - id) - 1.0;
        id = mod(id, i == 0 ? 8.0 : (i == 1 ? 48.0 : 133.0));
        float fade = smoothstep(0.7, 0.15, w / size);
        float round_ = sqrt(max(1.0 - o * o, 0.0));
        shade *= mix(0.75, 0.12 + 0.88 * round_, fade);
        shade *= 1.0 + 0.45 * o * fade;
        hue += (hash(id + 7.0 * float(i)) - 0.5) * 0.22 * fade;
        // Down into the strands this rope is laid of: they cross it at a slant, bent over its back.
        float back = asin(clamp(o, -0.98, 0.98)) / 1.5708;
        q = vec2(q.x + 0.5 * size * back, q.x * (i == 0 ? 0.79552 : 0.79354) - 0.62 * size * back + 0.21 * id * size);
        if (i == 0) q.y += 0.23 * sin(0.91348 * q.x + id);
        size *= 0.36;
    }
    vec3 own = ink(tone + 0.50 + hue);
    vec3 c = own * shade * (0.18 + 0.55 * shade);
    c += ink(tone + 0.60 + hue) * pow(shade, 5.0) * 0.35;
    c += ink(tone + 0.05) * jolt * shade * 0.8;
    return c * light;
}

void main() {
    vec2 uv = growBirths2(view());
    float awake = 1.0 - neonQuiet();
    float k0 = clamp(uKnob[0], 0.0, 1.0), k1 = clamp(uKnob[1], 0.0, 1.0), k2 = clamp(uKnob[2], 0.0, 1.0);
    float k3 = clamp(uKnob[3], 0.0, 1.0), k4 = clamp(uKnob[4], 0.0, 1.0), k5 = clamp(uKnob[5], 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * awake;
    float snare = min(sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)), 1.0) * awake;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2) * awake;
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2) * awake;
    float hats = clamp(0.6 * neonSparkle() + 0.4 * sndLevel(SND_TREBLE_ATT), 0.0, 1.2) * awake;
    float into = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + mix(into, smoothstep(0.0, 1.0, into), 0.4);
    float climb = min(SND_CLIMB, 5.0), drop = SND_IN_DROP, sect = SND_SECTION_GLIDE;
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;

    float tone = 0.66 * (k3 - 0.5) + 0.12 * sect + 0.012 * bars + 0.10 * drop + 0.04 * SND_CHORD_HUE;
    vec3 jewel[RP_INKS] = vec3[RP_INKS](
        vec3(1.00, 0.72, 0.12), vec3(1.00, 0.36, 0.08), vec3(0.96, 0.10, 0.20), vec3(0.80, 0.06, 0.60),
        vec3(0.32, 0.10, 0.86), vec3(0.04, 0.26, 0.86), vec3(0.00, 0.60, 0.72), vec3(0.30, 0.76, 0.22));
    for (int i = 0; i < RP_INKS; i++) gInk[i] = neonPal(jewel[i], float(i) / float(RP_INKS));

    gOpen = clamp(drop + neonForm(), 0.0, 1.0);
    gWide = mix(1.0, 2.6, k5);
    gGo = 0.55 * bars + 0.22 * bt;
    gSpin = 0.16 * bt + 0.20 * bars;
    gLay = mix(1.4 + 0.26 * climb + 0.22 * pulse * (bass - 0.4), 0.24, gOpen);
    gGirth = (1.0 + 0.07 * pulse * (bass - 0.4)) * (1.0 + 0.35 * uFrontLayer);
    gLong = (1.10 + 0.16 * climb + 0.55 * drop) * mix(0.0, 2.0, k4);
    gLong2 = (0.16 * smoothstep(1.0, 2.5, climb) + 0.10 * smoothstep(2.5, 4.5, climb) + 0.24 * drop + 0.2 * uFractal) * smoothstep(0.0, 0.5, k4) * mix(0.8, 1.4, k4);
    gWind = 10.0 + 0.6 * climb;
    gSwing = 2.0 * k2 * (0.55 + 0.35 * mids) + 0.7 * pulse * snare;
    gCell = mix(0.44, 0.34, uSpawn);
    gPly = 0.36 * smoothstep(0.0, 0.5, k1) * (1.0 + 0.3 * k1);
    gFray = neonChaos();
    gTurn = 0.55 * bars + 0.35 * mt;
    gBend = vec3(0.12 + 0.5 * neonFlow() + 0.62 * k2, 0.42, 0.0);
    gJolt = mix(0.0, 9.0, 1.0 - sqrt(kick));
    gJoltOn = pulse * smoothstep(0.02, 0.30, kick);

    // The eye stands off to one side, always over a gap between two strands, so they part round it when they fly open.
    float narrow = smoothstep(0.42, 1.0, uSceneView.x);
    float off_ = mix(mix(2.9, 2.35, narrow) + 0.45 * sin(0.8 * bars) + 0.16 * climb, 0.95 + 0.25 * sin(0.5 * bars), gOpen);
    float side = gSpin + 0.5 * RP_SECTOR + 0.25 * sin(0.4 * bars);
    vec3 ro = vec3(way(gGo) + off_ * vec2(cos(side), sin(side)), gGo);
    gEye = ro;
    float ahead = mix(1.1 + 1.3 * sin(0.6 * bars + 2.4), 3.6, gOpen);
    vec3 ta = vec3(way(gGo + ahead) * (1.0 - 0.5 * gOpen), gGo + ahead);
    ta.xy += gOpen * 0.9 * vec2(sin(0.7 * bars), cos(0.55 * bars));
    vec3 fw = normalize(ta - ro);
    float roll = 0.7 + 0.8 * sin(0.33 * bars);
    vec3 upv = normalize(mix(vec3(-0.6 * sin(side), 0.6 * cos(side), 1.2 * cos(roll)), vec3(-sin(0.8 * roll), cos(0.8 * roll), 0.05), gOpen));
    vec3 rt = normalize(cross(upv, fw));
    vec3 up = cross(fw, rt);
    float focal = uCamFocal * mix(0.86, 0.62, gOpen) * mix(1.40, 0.72, k5) * 0.96 * (1.0 + 0.12 * uCamDolly);
    vec3 rd = normalize(mat3(rt, up, fw) * (uCamBasis * vec3(uv, focal)));
    float px = 2.0 / (uResolution.y * focal);

    int most = int(clamp(uSteps * 0.85, 40.0, float(RP_STEPS)));
    float t = 0.3, halo = 0.0;
    int tap = 0;
    bool look = false, hit = false;
    vec3 n = vec3(0.0), at = ro, who = vec3(0.0);
    vec2 cord = vec2(0.0);
    for (int i = 0; i < RP_STEPS + 4; i++) {
        vec3 e = vec3(0.0), p = ro + rd * t;
        if (look) {
            e = 0.5773 * (2.0 * vec3(float(((tap + 3) >> 1) & 1), float((tap >> 1) & 1), float(tap & 1)) - 1.0);
            p = at + e * (0.7 * px * t + 0.0010);
        }
        float d = map(p);
        if (!look) {
            if (i >= most) break;
            if (d > 0.5 * px * t + 0.0004) {
                halo += exp(-14.0 * max(gHalo, 0.0)) * min(d, 0.2) * exp(-0.10 * t);
                t += d;
                if (t > 17.0) break;
                continue;
            }
            at = p; who = gWho; cord = gRound;
            look = true; hit = true;
            continue;
        }
        n += e * d;
        if (++tap > 3) break;
    }

    // The far wall, where the ray leaves through it.
    vec2 mid = way(gGo) * 0.5, o = ro.xy - mid;
    float aa = dot(rd.xy, rd.xy) + 1.0e-4, bb = dot(o, rd.xy);
    float far = (-bb + sqrt(max(bb * bb - aa * (dot(o, o) - 49.0), 0.0))) / aa;
    vec2 w = o + rd.xy * far;
    float zz = rd.z * far;
    float js = abs(zz) - gJolt;
    float haze = exp(-0.045 * max(far - 6.0, 0.0));
    vec3 wall = drum(vec2(atan(w.y, w.x) * 7.0, zz + gGo * 0.6), px * far, tone, (0.62 + 0.4 * uBackLayer), gJoltOn * exp(-0.4 * js * js));
    vec3 fog = mix(ink(tone + 0.52), ink(tone + 0.62), 0.5 + 0.5 * sin(3.0 * rd.x + 2.0 * rd.y + 0.2 * mt)) * 0.20;
    fog = mix(fog, ink(tone + 0.12) * 0.55, gOpen * smoothstep(0.80, 1.0, rd.z));
    vec3 col = mix(fog, wall, haze);
    if (hit) {
        n = normalize(n + 1.0e-6);
        float ndv = clamp(-dot(n, rd), 0.0, 1.0);
        vec3 lamp = normalize(rt * 0.6 + up * 0.7 - fw * 0.45);
        float key = 0.5 + 0.5 * dot(n, lamp);
        float gen = who.y;
        float hue = tone + 0.055 * who.x + (0.10 + 0.14 * uEscapeColor) * gen + 0.05 * who.z;
        vec3 own = ink(hue);
        float room = gen < 0.5 ? 0.12 : (gen < 1.5 ? 0.05 : 0.02);
        float seen = smoothstep(0.7, 0.2, px * t / room);
        float groove = 1.0 - valley(cord.x);
        // The yarns that a cord is spun of.
        float fine = 0.5 + 0.5 * cos(7.0 * cord.x + cord.y);
        float yarn = mix(0.5, fine, smoothstep(0.35, 0.08, px * t / room) * k1);
        float sunk = mix(1.0, mix(0.65, 0.22 + 0.78 * groove, seen), clamp(uShadow * 1.3, 0.0, 1.0));
        float note = sndChroma(mod(who.x * 7.0 + 3.0 * gen, 12.0));
        float jolt = joltAt(at.z);
        vec3 c = own * (0.05 + 1.0 * key * key * key) * (0.7 + 0.6 * yarn);
        c += own * own * ndv * ndv * (0.30 + 0.55 * note * note * awake + 1.0 * jolt);
        float edge = 1.0 - ndv;
        c += ink(hue + 0.30) * smoothstep(0.45, 1.0, edge) * 0.85;
        float shine = pow(max(dot(reflect(rd, n), lamp), 0.0), 26.0);
        c += mix(own, vec3(1.0), 0.45) * shine * (0.5 + 0.9 * hats);
        c += ink(hue + 0.08) * pow(groove, 8.0) * (0.10 + 0.8 * hats) * seen * ndv;
        c *= sunk;
        col = mix(col, c, exp(-0.030 * max(t - 2.0, 0.0) - 0.004 * t * t));
    }
    col += ink(tone + 0.10) * halo * (0.35 + 0.5 * kick * pulse);
    float grey = dot(col, vec3(0.3, 0.5, 0.2));
    col = max(mix(vec3(grey), col, 1.12), 0.0);
    fragColor = vec4(neonFinish(col * neonGlow(), 1.35), 1.0);
}
