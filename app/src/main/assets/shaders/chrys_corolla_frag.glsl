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
//#include lib_chrys

// Chrysanthemum Corolla: a flower of trumpets, every one inlaid with the triangles of its own geometry.
//
// SHAPE: the pseudosphere, Beltrami's trumpet. A ball is curved the same everywhere, and so is this, but the other
// way: it is a piece of the hyperbolic plane rolled up. Wind it (Dini's surface) and the trumpet is a rolled leaf that
// slides over itself. Eleven stand in three whorls on one stem and open like a flower, bud to star to ball.
// FRACTAL: on such a surface a tiling of the hyperbolic plane fits without stretching, so the enamel is one: triangles
// of a Hecke group, reflected in their own sides without end. Every triangle on the trumpet is truly the same size.
// The corner angle glides, so threes turn into fours and fives and the net refolds itself. In the sky the same net is
// drawn flat, and there the triangles do crowd, smaller and smaller, along a ring they never reach.
//
// ---- audio ------------------------------------------------------------------
//
//   bass         fills the trumpets: they flare and stretch
//   kick         a band of light climbs from the throats to the lips and on across the sky
//   snare        the leaves unroll a turn and spring back
//   notes        each trumpet has a note, and lights up from within while it sounds
//   mids         the lips ruffle
//   hats         glints on the gold between the enamels
//   build        the flower opens a stage to a bar, and the corners of the triangles sharpen
//   drop         the eye rises over the flower and looks straight down on it, wide open, with a fourth whorl out
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Breath, TEXTURE Inlay, FLOW Ruffles, TONE Enamel, BUILD Rolled leaves, SPACE Bloom
//
// Speed runs the clocks. Complexity (Morph) opens the flower, Warp bends it, Turbulence tears the lips, Intensity the
// light. Spawn grows more whorls, Fractal finer inlay, Front layer the trumpets' width, Back layer the sky's net, Twist
// the stem, Detail (steps) the march.
//
// Written from the geometry; no code was taken from any shader.

#define CO_TAU 6.2831853
#define CO_INKS 16
#define CO_STEPS 72

vec3 gInks[CO_INKS];
float gHue;
vec4 gWhorl;     // the whorls' lean from the stem
vec4 gLong;      // how long their trumpets are
vec4 gWide;      // and how wide their mouths
float gWind;     // how far a leaf climbs in a turn
float gRuff;
float gRuffAt;
float gThick;
float gLam;      // the net: twice the cosine of its corner
float gAround;   // tiles round a trumpet
float gBend;
float gSeedR;
float gWhorls;
float gTear;

float coSat(float x) { return clamp(x, 0.0, 1.0); }

void coMix() {
    for (int i = 0; i < CO_INKS; i++) {
        float t = float(i) / float(CO_INKS);
        float h = gHue + 0.10 * sin(CO_TAU * 2.0 * t) + 0.45 * smoothstep(0.45, 0.55, t) * smoothstep(1.0, 0.92, t) - 0.16 * smoothstep(0.75, 0.82, t) * smoothstep(1.0, 0.92, t);
        vec3 c = 0.5 + 0.5 * cos(CO_TAU * (vec3(0.0, 0.34, 0.67) + h));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.85);
        gInks[i] = mix(c, pal(h), mix(0.28, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
}

vec3 coInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInks[0], gInks[1], gInks[2], gInks[3]) * a + mat4x3(gInks[4], gInks[5], gInks[6], gInks[7]) * b + mat4x3(gInks[8], gInks[9], gInks[10], gInks[11]) * c + mat4x3(gInks[12], gInks[13], gInks[14], gInks[15]) * d;
}

/** What the march met: distance, side (-1 inside the trumpet, 1 outside), place on it (angle, depth as 1 / radius), whorl, number, mouth's size. */
struct Horn {
    float d;
    float side;
    float th;
    float y;
    float whorl;
    float id;
    float wide;
    float lip;
};

Horn coMap(vec3 p) {
    // The whole plant sways: outer parts later than inner.
    p.xz += gBend * p.y * p.y * vec2(sin(gRuffAt * 0.6 - p.y), cos(gRuffAt * 0.5 - p.y));
    Horn o;
    o.d = length(p) - gSeedR;
    o.side = 1.0;
    o.whorl = -1.0;
    o.th = atan(p.z, p.x);
    o.y = 1.0;
    o.id = 0.0;
    o.wide = gSeedR;
    o.lip = 0.0;
    float az = atan(p.z, p.x);
    for (int j = 0; j < 4; j++) {
        if (float(j) >= gWhorls) break;
        float H = j == 0 ? gLong.x : (j == 1 ? gLong.y : (j == 2 ? gLong.z : gLong.w));
        float R = j == 0 ? gWide.x : (j == 1 ? gWide.y : (j == 2 ? gWide.z : gWide.w));
        float A = j == 0 ? gWhorl.x : (j == 1 ? gWhorl.y : (j == 2 ? gWhorl.z : gWhorl.w));
        float m = j == 0 ? 1.0 : 5.0;
        float off = j == 2 ? 0.5 : 0.0;
        float n = j == 0 ? 0.0 : floor(az / CO_TAU * m - off + 0.5);
        float ph = (n + off) * CO_TAU / m;
        float cA = cos(A), sA = sin(A), cP = cos(ph), sP = sin(ph);
        vec3 ax = vec3(sA * cP, cA, sA * sP);
        vec3 e1 = vec3(cA * cP, -sA, cA * sP);
        vec3 e2 = vec3(-sP, 0.0, cP);
        float h = dot(p, ax);
        vec2 q = vec2(dot(p, e1), dot(p, e2));
        float r = max(length(q), 1e-4);
        float th = atan(q.y, q.x);
        // The tractrix: how deep under the mouth a trumpet of this radius lies.
        float c = min(r / R, 0.9999);
        float deep = R * (log((1.0 + sqrt(1.0 - c * c)) / c) - sqrt(1.0 - c * c));
        float lip = c * c * c;
        float f = H - h - deep + gRuff * R * lip * (sin(5.0 * th + gRuffAt + n) + 0.5 * sin(10.0 * th - 1.4 * gRuffAt) + 0.25 * sin(20.0 * th + 2.0 * gRuffAt));
        // Dini's winding: the leaf climbs as it goes round, and lies three deep.
        float w = gWind * R;
        f += w * th / CO_TAU;
        f -= w * clamp(floor(f / max(w, 1e-4) + 0.5), -1.0, 1.0);
        float d = r < R ? abs(f) * c : length(vec2(r - R, f));
        d = max(d - gThick * R * (0.35 + 0.65 * c), -h);
        d += gTear * lip * 0.03 * sin(37.0 * th) * sin(23.0 * h);
        if (d < o.d) {
            o.d = d;
            o.side = f > 0.0 ? 1.0 : -1.0;
            o.th = th;
            o.y = 1.0 / c;
            o.whorl = float(j);
            o.id = n < 0.0 ? n + m : n;
            o.wide = R;
            o.lip = smoothstep(0.93, 0.995, r / R);
        }
    }
    return o;
}

/** The net at z = x + iy: which triangle (count of mirrors), hyperbolic distance to its nearest side, to its corners' ring, and height in the cusp. */
vec4 coNet(vec2 z) {
    float n = 0.0;
    float half_ = 0.5 * gLam;
    for (int i = 0; i < 14; i++) {
        float x = z.x;
        float cell = floor(x / gLam + 0.5);
        x -= cell * gLam;
        if (x < 0.0) { x = -x; n += 1.0; }
        z.x = x;
        float m = dot(z, z);
        if (m >= 1.0) break;
        z /= m;
        n += 1.0;
    }
    float a = z.x / z.y, b = (half_ - z.x) / z.y, c = (dot(z, z) - 1.0) / (2.0 * z.y);
    return vec4(n, min(a, min(b, c)), length(vec2(z.x, z.y - 1.0)) / sqrt(z.y), z.y);
}

/** Enamel for a triangle: its colour, and in w how much of it is gold wire. px in hyperbolic length. */
vec4 coEnamel(vec4 net, float tone, float inlay, float px, float flow) {
    float odd = mod(net.x, 2.0);
    float big = floor(net.x * 0.5);
    vec3 a = coInk(tone + 0.05 * mod(big, 5.0));
    vec3 b = coInk(tone + 0.48 + 0.04 * mod(big, 3.0));
    vec3 col = mix(a, b * 0.85, odd);
    // Triangles within the triangle.
    float many = 3.0 + 11.0 * min(inlay, 0.5);
    float t = net.y * many;
    float fine = smoothstep(0.35, 0.10, px * many);
    float band = smoothstep(0.30, 0.18, abs(fract(t) - 0.5));
    col = mix(col, mix(col * 0.18, mix(b, a, odd), 0.35 + 0.65 * mod(floor(t), 2.0)), band * fine * coSat(2.0 * inlay));
    // Past the middle of the knob every inner triangle is set in gold wire of its own, and carries one more inside it.
    float rich = smoothstep(0.55, 1.0, inlay);
    float t2 = abs(fract(2.0 * t) - 0.5);
    col = mix(col, coInk(tone + 0.30 + 0.09 * mod(floor(2.0 * t), 4.0)), smoothstep(0.34, 0.22, t2) * fine * rich * 0.9);
    // A star of petals on every corner where the mirrors cross.
    float star = abs(fract(net.z * 5.0) - 0.5);
    col = mix(col, mix(coInk(tone + 0.74), col, 0.35) * 1.1, smoothstep(0.40, 0.28, star) * smoothstep(0.62, 0.50, net.z) * smoothstep(0.12, 0.04, px) * coSat(1.6 * inlay));
    // Down in the cusp nothing is left but rings.
    float ring = log2(max(net.w, 1.0));
    float hoop = smoothstep(0.35, 0.15, abs(fract(3.0 * ring + flow) - 0.5));
    col = mix(col, mix(coInk(tone + 0.70), col * 0.25, hoop), smoothstep(0.35, 1.0, ring) * 0.8);
    col = mix(col, 0.45 * (coInk(tone + 0.1) + coInk(tone + 0.52)), smoothstep(0.35, 1.3, px));
    float wire = smoothstep(0.022 + px, 0.006, net.y) * smoothstep(0.5, 0.12, px);
    float eyelet = smoothstep(0.03 + px, 0.01, abs(net.z - 0.20)) * smoothstep(0.3, 0.08, px);
    float inner = smoothstep(0.09, 0.04, abs(fract(t) - 0.5) * 0.5) * fine * smoothstep(0.03, 0.08, net.y) * rich;
    return vec4(col * (0.62 + 0.38 * smoothstep(0.0, 0.10, net.y)), max(max(wire, 0.6 * inner), 0.8 * eyelet * coSat(3.0 * inlay)));
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = coSat(uKnob[0]), k1 = coSat(uKnob[1]), k2 = coSat(uKnob[2]);
    float k3 = coSat(uKnob[3]), k4 = coSat(uKnob[4]), k5 = coSat(uKnob[5]);
    float kick = coSat(sndShaped(SND_KICK_ENV));
    float snare = coSat(sndShaped(SND_SNARE_ENV));
    float hat = coSat(0.7 * sndShaped(SND_HAT_ENV) + 0.35 * sndLevel(SND_TREBLE_ATT));
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float drop = SND_IN_DROP;
    float climb = 5.0 - abs(mod(SND_CLIMB, 10.0) - 5.0);
    float bars = SND_BAR_COUNT + smoothstep(0.0, 0.7, coSat(SND_BAR_PHASE));
    float verse = 1.0 - max(SND_IN_BUILD, drop);

    gHue = 0.86 + 0.9 * (k3 - 0.5) + 0.010 * mt + 0.19 * SND_SECTION_GLIDE + 0.05 * climb + 0.33 * drop;
    coMix();

    // How far the flower is open: a bud, a goblet, a star, a ball.
    float open = 0.42 + 0.20 * sin(0.7854 * bars) * verse + 0.17 * climb + 0.75 * (k5 - 0.5) + 0.4 * clamp(uMorph, 0.0, 1.0);
    open = mix(clamp(open, 0.0, 1.35), 0.38 + 0.14 * cos(1.5708 * bars), drop);
    float breath = 1.0 + 0.22 * (bass - 0.5) * 2.0 * k0;
    float wideK = (1.0 + 0.35 * uFrontLayer) * breath;
    gWhorl = vec4(0.0, 0.42 + 0.72 * open, 0.75 + 1.25 * open, 1.0 + 1.75 * open);
    gLong = vec4(mix(1.55, 1.75, drop), 1.28, 1.12 + 0.55 * drop, 0.95 + 1.15 * drop) * (0.92 + 0.08 * breath);
    gWide = vec4(mix(0.52, 0.80, drop), 0.48, 0.46 + 0.22 * drop, 0.34 + 0.50 * drop) * wideK;
    float fourth = max(smoothstep(0.0, 0.3, uSpawn), smoothstep(0.02, 0.8, drop));
    gWhorls = 3.0 + step(0.01, fourth);
    gWide.w *= max(fourth, 0.02);
    gWind = 0.52 * k4 * (1.0 + 0.36 * snare * 2.0 * k0) * (1.0 + 0.35 * sin(0.23 * mt)) + 0.5 * drop * k4 + 0.02;
    gRuff = 0.02 + 0.16 * k2 * (0.5 + 0.8 * mids);
    gRuffAt = 0.9 * mt;
    gThick = 0.030;
    gBend = 0.02 + 0.04 * k2 + 0.10 * clamp(uWarp, 0.0, 1.0);
    gSeedR = 0.20 * (1.0 + 0.5 * bass * k0);
    gTear = clamp(uTurbulence, 0.0, 1.0);
    // The net's corner: thirds, quarters, fifths, sixths of a half turn, and everything between.
    float corner = 3.0 + coSat(0.5 + 0.5 * sin(0.17 * mt + 1.3 * SND_SECTION_GLIDE)) * 1.5 + 0.55 * climb + 1.5 * drop;
    gLam = 2.0 * cos(3.14159265 / corner);
    gAround = 2.0;

    // The eye goes round the flower, in and out; in the drop above it, looking straight down on the middle trumpet.
    float ang = 0.20 * mt + 0.35 * bars * 0.7854;
    float hi = 0.60 + 0.62 * sin(0.7854 * bars + 0.6) * verse + 0.25 * (1.0 - verse) * sin(0.3927 * bars) + 0.10 * climb;
    float dist = (3.05 + 0.35 * sin(0.7854 * bars + 2.0) - 0.16 * climb) * mix(1.25, 1.0, smoothstep(0.45, 1.0, uSceneView.x)) * (1.0 - 0.15 * uCamDolly);
    vec3 roA = dist * vec3(cos(hi) * cos(ang), sin(hi), cos(hi) * sin(ang));
    vec3 atA = vec3(0.0, 0.62, 0.0);
    vec3 roB = vec3(0.42 * cos(0.7854 * bars), 3.35 + 0.35 * cos(1.5708 * bars), 0.42 * sin(0.7854 * bars));
    vec3 atB = vec3(0.12 * cos(0.7854 * bars), 1.0, 0.12 * sin(0.7854 * bars));
    float in_ = smoothstep(0.0, 1.0, drop);
    vec3 ro = mix(roA, roB, in_);
    ro.y += 1.2 * in_ * (1.0 - in_);
    vec3 at = mix(atA, atB, in_);
    vec3 fw = normalize(at - ro);
    vec3 side0 = vec3(-sin(ang), 0.0, cos(ang));
    vec3 rt = normalize(mix(normalize(cross(vec3(0.0, 1.0, 0.0), fw) + 1e-4), -side0, 0.5 * in_));
    rt = normalize(rt - fw * dot(rt, fw));
    vec3 up = cross(fw, rt);
    float wide = mix(1.15, 1.30, in_);
    float flowS = 0.35 * mt + 1.5 * drop;
    vec3 cv = uCamBasis * normalize(vec3(uv * wide, uCamFocal));
    vec3 rd = normalize(rt * cv.x + up * cv.y + fw * cv.z);
    float px = 2.0 * wide / (uResolution.y * uCamFocal);

    // March, then four looks for the slope, all through one read of the flower.
    float t = 0.02;
    float bR = 2.1 + 0.6 * drop;
    float bb = dot(ro - vec3(0.0, 0.6, 0.0), rd);
    vec3 oc = ro - vec3(0.0, 0.6, 0.0);
    float disc = bb * bb - dot(oc, oc) + bR * bR;
    float tEnd = -1.0;
    if (disc > 0.0) { float sq = sqrt(disc); t = max(-bb - sq, 0.02); tEnd = -bb + sq; }
    Horn hz;
    Horn hn;
    vec3 p = ro;
    vec3 n = vec3(0.0);
    vec3 glow = vec3(0.0);
    bool hit = false;
    int tap = -1;
    float eps = 0.002;
    int most = int(clamp(uSteps * 0.8, 36.0, float(CO_STEPS)));
    for (int i = min(int(uLife), 0); i < CO_STEPS + 5; i++) {
        vec2 k = vec2(1.0, -1.0);
        vec3 o = vec3(0.0);
        if (tap < 0) {
            if (t > tEnd || i >= most) { if (!(i >= most && t < tEnd && hn.d < 0.02)) break; hit = true; }
            p = ro + rd * t;
        } else o = eps * (tap == 0 ? k.xyy : (tap == 1 ? k.yyx : (tap == 2 ? k.yxy : k.xxx)));
        hn = coMap(p + o);
        if (tap >= 0) {
            n += o * hn.d;
            tap++;
            if (tap > 3) break;
            continue;
        }
        if (hn.d < 0.0007 * t + 0.0004 || hit) {
            hit = true;
            hz = hn;
            tap = 0;
            eps = max(0.0016, px * t);
            continue;
        }
        // Light gathers along the lips and out of the throats.
        float note = hn.whorl < 0.0 ? 0.0 : sndChroma(mod(hn.whorl * 5.0 + hn.id * 2.0, 12.0));
        glow += coInk(0.62 + 0.07 * hn.whorl + 0.05 * hn.id) * exp(-26.0 * hn.d) * (0.010 + 0.055 * note * note) * min(hn.d * 8.0, 1.0);
        t += max(hn.d * 0.62, 0.002);
    }

    // The kick's band: a depth on every trumpet, and the same depth in the sky.
    float band = mix(3.2, -1.6, 1.0 - kick);
    float bandOn = smoothstep(0.02, 0.35, kick) * 2.0 * k0;
    float flow = -0.55 * bt;

    // The sky's net round the axis we look along, so there is always a ring the triangles never reach.
    vec3 axis = normalize(mix(vec3(0.25 * sin(0.11 * mt), 0.75, 0.0) - 0.9 * normalize(vec3(roA.x, 0.0, roA.z)), vec3(0.0, -1.0, 0.0), 0.0));
    vec3 a1 = normalize(cross(axis, vec3(0.31, 0.2, 0.93)));
    vec3 a2 = cross(axis, a1);
    vec2 w = vec2(dot(rd, a1), dot(rd, a2)) / max(1.0 + dot(rd, axis), 0.04);
    w += 0.10 * k2 * sin(3.0 * w.yx + vec2(0.0, 1.7) + 0.3 * mt);
    float rw = max(length(w), 1e-3);
    float spun = 9.0;
    float sS = spun * gLam / CO_TAU;
    float level = -log(rw) + 0.25 + 0.25 * uBackLayer + 0.10 * sin(0.21 * bt);
    // Rings within rings: past a mirror line the net runs down to its next far shore.
    float P = 0.62;
    level = abs(mod(level + 0.12 * flowS, 2.0 * P) - P) - 0.0;
    vec2 zs = vec2((atan(w.y, w.x) + 0.10 * mt + 0.6 * log(rw)) * sS, abs(level) * sS + 1e-4);
    // On the trumpet the net lies true: x round it, y the depth.
    float sH = gAround * gLam / CO_TAU;
    vec2 zh = vec2((hz.th + 0.12 * mt) * sH, hz.y * sH);
    vec4 net = coNet(hit ? zh : zs);
    float inl = coSat(k1 + 0.5 * uFractal) + 0.35 * drop * coSat(2.0 * k1);

    vec3 col;
    float hp = hit ? px * t / max(hz.wide * max(abs(dot(normalize(n), rd)), 0.25), 0.05) : px * 0.6 * (1.0 + rw * rw) / rw * sS / zs.y;
    vec4 en = coEnamel(net, hit ? 0.02 + 0.16 * hz.whorl + (hz.side < 0.0 ? 0.0 : 0.30) : 0.12 + 0.10 * SND_SECTION_GLIDE, inl, hp, flow);
    vec3 gold = mix(coInk(0.84), vec3(1.0, 0.84, 0.58), 0.45);
    // The sky first: it is also the colour of the air.
    float hug = exp(-3.0 * abs(level));
    vec3 air = mix(coInk(0.55), coInk(0.10), coSat(0.5 + 0.5 * level)) ;
    if (!hit) {
        float ringS = exp(-5.0 * (level * 2.0 - band) * (level * 2.0 - band)) * bandOn;
        col = en.rgb * (0.17 + 0.16 * smoothstep(0.0, 1.2, abs(level))) + air * 0.05;
        col += gold * en.a * (0.20 + 0.30 * ringS + 0.12 * hat);
        col += coInk(0.68) * hug * (0.16 + 0.35 * bass) + en.rgb * ringS * 0.16;
    } else {
        n = unitOr(n, -rd);
        if (dot(n, rd) > 0.0) n = -n;
        float inside = hz.side < 0.0 ? 1.0 : 0.0;
        float note = hz.whorl < 0.0 ? bass : sndChroma(mod(hz.whorl * 5.0 + hz.id * 2.0, 12.0));
        note = note * note * (0.5 + k0);
        vec3 L = normalize(vec3(0.45, 0.85, 0.30));
        float key = max(dot(n, L), 0.0);
        float fill = 0.5 + 0.5 * n.y;
        float fres = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 3.0);
        float depth = 1.0 / hz.y;
        // Deep in the throat it is dark but for its own lamp.
        float shade = mix(1.0, mix(0.25, 1.0, smoothstep(0.05, 0.85, depth)), inside);
        col = en.rgb * (0.16 + 0.85 * key + 0.28 * fill) * shade;
        // Thin leaves let the light through.
        col += en.rgb * coInk(0.72) * 0.35 * max(dot(-n, L), 0.0) * smoothstep(0.2, 1.0, depth);
        float lamp = exp(-3.2 * depth) * inside;
        col += coInk(0.62 + 0.05 * hz.id) * (lamp * (0.5 + 1.6 * note + 0.6 * drop) + en.rgb * 1.3 * note * (0.3 + 0.7 * inside));
        vec3 hv = normalize(L - rd);
        float sp = max(dot(n, hv), 0.0);
        vec3 wire = gold * (0.12 + 0.75 * key + 0.30 * fill) + gold * pow(sp, 24.0) * (0.9 + 0.8 * hat);
        col = mix(col, wire * mix(0.6, 1.0, shade), en.a);
        col += (0.5 + 0.5 * coInk(0.30)) * pow(sp, 70.0) * (0.6 + 0.4 * hat);
        col += air * fres * 0.75;
        // The lip is a bead of gold.
        col = mix(col, gold * (0.25 + 0.9 * key + 0.5 * bass), 0.85 * hz.lip);
        float bz = log2(max(hz.y, 1.0)) - band;
        float ringH = exp(-10.0 * bz * bz) * bandOn;
        col += (coInk(0.68) * 0.14 + en.rgb * 0.38 + gold * en.a * 0.7) * ringH;
        if (hz.whorl < 0.0) {
            // The seed they all grow from: rings on a bead, lit by the bass.
            float sr = fract(7.0 * acos(clamp(n.y, -1.0, 1.0)) / 3.14159265 + flow);
            col = mix(coInk(0.66), coInk(0.12), smoothstep(0.3, 0.5, sr) * smoothstep(1.0, 0.8, sr)) * (0.15 + 0.6 * key + 0.5 * bass) + gold * pow(sp, 30.0) + air * fres;
        }
    }
    col += glow * (1.0 + 0.8 * bass);
    col *= 1.0 - 0.08 * dot(uv, uv);
    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.20), 0.0);
    col = 1.0 - exp(-1.9 * col);
    col = mix(col, col * col * (3.0 - 2.0 * col), 0.35);
    fragColor = vec4(grade(col), 1.0);
}
