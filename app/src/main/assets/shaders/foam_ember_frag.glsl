#version 300 es
#define VIEW_OWNS_SHAPE
/*
 * Ember: a well of burning coastlines, page behind page of coal, each burnt through to the next for ever.
 *
 * Family: Koch curves and percolation. Every page has a hole whose rim is Koch's coastline round a polygon,
 * roughened by how hard the coal is, a warped sum of waves at six sizes. Small islands burn round it, and rings
 * where earlier fronts stopped crowd closer and closer to the edge. The steepness of the capes is never still,
 * so the holes melt from polygon to snowflake to bays.
 *
 * Music: the song's clock is the dive; the bass burns the holes wider; a kick runs a ring of fresh fire outward
 * over every page; the snare flashes the fine cracks; hats are the glints on the coal; each note lights the
 * rings of one page and swells its islands. Every page has its own colour, and every bar the colours move on by
 * one page. A build burns through one page a bar. At the drop a new world burns in from the heart: Steiner's
 * rings of touching circles, ring inside ring without end, each circle a burning well of its own.
 *
 * Knobs: PULSE how hard the music fans it, TEXTURE from clean snowflakes to ragged coasts, FLOW wind and how fast
 * we dive, TONE the colours of the fire, BUILD from small holes in whole coal to thin burnt lace, SPACE how much
 * of the well is seen at once.
 */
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

#define EM_TAU 6.2831853
#define EM_SHEETS 8
#define EM_IN 0.58          /* each hole so much smaller than the one before it */
#define EM_OCTAVES 6

vec3 gInk[12];
float gT;
float gRough;    // how ragged the coastlines are, down the sizes
float gWarp;
mat2 gStep[EM_OCTAVES];
vec2 gShift[EM_OCTAVES];

mat2 emRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float emHash(vec2 p) { p = fract(p * vec2(0.1031, 0.1137)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.13); }

vec3 emInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** Heat 0..1 as colour, round the hue h: black, deep, bright, pale. */
vec3 emHeat(float x, float h) {
    x = clamp(x, 0.0, 1.4);
    return emInk(h + 0.13 * x) * smoothstep(0.0, 0.7, x) * (0.35 + 0.9 * x) + vec3(1.0, 0.85, 0.62) * 0.30 * smoothstep(0.85, 1.4, x);
}

/**
 * How hard the coal is at q: x its value, yz its slope. The burning front is a level line of this, a coastline
 * with capes on its capes. w: how near q is to a crack, at any size; gLit says how bright each size glows.
 */
float gLit[EM_OCTAVES];
vec4 emCoal(vec2 q, float px) {
    mat2 j = mat2(1.0);
    float a = 1.0, v = 0.0, crack = 0.0;
    vec2 g = vec2(0.0);
    for (int i = 0; i < EM_OCTAVES; i++) {
        vec2 s = sin(q), c = cos(q);
        float n = s.x * s.y;
        vec2 dn = vec2(c.x * s.y, s.x * c.y) * j;      // slope back in the sheet's own measure
        float size = length(dn) + 1e-3;
        float seen = smoothstep(1.2, 0.25, px * sqrt(abs(determinant(j))));
        v += a * n * seen;
        g += a * dn * seen;
        float d = abs(n) / size;
        float w = 0.4 * px + 0.006 / float(1 + i);
        crack += (i < 4 ? 1.0 : 0.35) * seen * gLit[i] * (1.0 - smoothstep(w, w + 1.2 * px, d) + 0.22 * exp(-d / (5.0 * w)));
        vec2 b = gWarp * cos(q.yx * 1.3 + gShift[i]);
        vec2 bent = gWarp * -1.3 * sin(q.yx * 1.3 + gShift[i]);
        mat2 k = gStep[i] * mat2(1.0, bent.y, bent.x, 1.0);
        q = gStep[i] * (q + b) + gShift[i];
        j = k * j;
        a *= gRough;
    }
    return vec4(v, g, crack);
}

/**
 * Koch's coastline round a polygon of n sides, folded five times. a is how steep its capes are: 0 a plain polygon,
 * 1.05 Koch's own snowflake, below 0 the capes turn into bays. Below zero inside.
 */
float emKoch(vec2 p, float n, float a, float size) {
    float half_ = 0.5 * EM_TAU / n;
    float t = atan(p.x, p.y);
    t = mod(t + half_, 2.0 * half_) - half_;
    p = length(p) * vec2(sin(t), cos(t)) - vec2(0.0, size * cos(half_));
    float s = size * sin(half_);
    p /= s;
    float x0 = cos(a) / (1.0 + cos(a)), l = 0.5 / (1.0 + cos(a));
    vec2 m = vec2(cos(0.5 * a), -sin(0.5 * a));
    for (int i = 0; i < 5; i++) {
        p.x = abs(p.x);
        p -= 2.0 * m * min(dot(p - vec2(x0, 0.0), m), 0.0);
        p = (p - vec2(x0 + l, 0.0)) / l;
        s *= l;
    }
    return length(vec2(max(abs(p.x) - 1.0, 0.0), p.y)) * (p.y < 0.0 ? -s : s);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = 1.0 - neonQuiet();
    float pulse = 2.0 * k0;
    float kick = min(neonKick(), 1.0) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = max(neonSparkle(), 0.6 * sndLevel(SND_TREBLE_ATT) - 0.2) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float state = floor(SND_SECTION_STATE + 0.5);
    float phase = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_SECTION_BARS + phase;
    float sec = floor(SND_SECTION_ID + 0.5);
    float into = smoothstep(0.0, 0.42, phase);
    float climb = SND_CLIMB;
    float drop = SND_IN_DROP;

    gT = uSoundTimeSped.x * 0.6 + uSoundTimeSped.y * 0.6;
    float tone = 0.66 * (k3 - 0.5) - 0.10 + 0.04 * sin(0.11 * gT + 1.0) - 0.14 * abs(fract(SND_SECTION_GLIDE / 3.0) * 2.0 - 1.0);
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        vec3 c = 0.5 + 0.5 * cos(EM_TAU * (t - vec3(0.04, 0.26, 0.55)));
        gInk[i] = neonPal(c * c * 1.35, t);
    }
    gRough = 0.42 + 0.26 * k1 + 0.05 * uFractal;
    gWarp = 0.30 + 0.35 * k2 + 0.25 * neonFlow() + 0.08 * mids;
    float was = floor(SND_SECTION_GLIDE);  // the notes the sizes glow on pass from one section's to the next's
    for (int i = 0; i < EM_OCTAVES; i++) {
        float f = float(i);
        gStep[i] = emRot(0.9 + 0.7 * f + 0.5 * neonForm()) * (1.75 + 0.06 * sin(f * 2.4));
        gShift[i] = vec2(1.7, 4.1) * f + vec2(0.11, -0.09) * gT * (1.0 + 0.3 * f) + 0.6 * neonChaos() * sin(gT * 0.7 + f);
        gLit[i] = 0.10 + 1.1 * mix(sndChroma(mod(f * 5.0 + was, 12.0)), sndChroma(mod(f * 5.0 + was + 1.0, 12.0)), SND_SECTION_GLIDE - was) + 0.9 * snare * pulse * step(2.0, f);
    }

    // Where we look: a page tilted slowly this way and that.
    float narrow = clamp(uSceneView.x, 0.45, 1.0);
    vec3 rd = uCamBasis * vec3(uv, 1.3);
    vec2 z = 1.3 * rd.xy / max(rd.z, 0.3);
    vec2 tilt = 0.20 * vec2(sin(0.23 * gT + SND_SECTION_GLIDE), cos(0.19 * gT)) * (1.0 - 0.5 * drop);
    z /= max(1.0 + dot(z, tilt), 0.4);
    z = emRot(0.07 * gT) * z / mix(narrow, 1.0, 0.35) * exp2(1.5 * (0.5 - k5));
    float px = 2.2 / (uResolution.y * mix(narrow, 1.0, 0.35)) * exp2(1.5 * (0.5 - k5));
    float eye = length(z);

    // The drop burns in from the heart: rings of wells inside rings of wells, each well rolling between its neighbours.
    float cover = drop * 3.4;
    float wipe = eye - cover + 0.12 * sin(5.0 * atan(z.y, z.x) + 7.0 * eye);
    bool sun = drop > 0.0 && wipe < 0.0;
    float lens = 9.0, seam = 9.0, ringId = 0.0;
    vec2 mid = 0.42 * vec2(sin(0.31 * gT), cos(0.27 * gT + SND_SECTION_GLIDE));
    if (sun) {
        float many = 8.0;
        float sn = sin(0.5 * EM_TAU / many);
        // Leaning the whole plane through a circle keeps every ring a ring, but swells one side of it.
        vec2 c = 0.22 * vec2(sin(0.4 * gT), cos(0.33 * gT));
        z *= 0.62;
        px *= 0.62;
        vec2 den = vec2(1.0 - dot(c, z), c.y * z.x - c.x * z.y);
        vec2 num = z - c;
        px *= (1.0 - dot(c, c)) / dot(den, den);
        z = vec2(dot(num, den), num.y * den.x - num.x * den.y) / dot(den, den);
        float lr = log((1.0 + sn) / (1.0 - sn));
        float l = log(length(z) + 1e-5) / lr - 0.10 * gT;
        ringId = floor(l + 0.5);
        float k = exp(-(ringId + 0.10 * gT) * lr) * cos(0.5 * EM_TAU / many);
        float side = mod(ringId, 2.0) < 0.5 ? 1.0 : -1.0;
        z = emRot(side * (0.16 * gT + 0.5 * snare * pulse / many) + 1.3 * ringId) * z * k;
        px *= k;
        seam = min((1.0 + sn) - length(z), length(z) - (1.0 - sn));
        seam = max(seam, 0.0) / px;
        float sect = EM_TAU / many;
        float t = mod(atan(z.y, z.x) + 0.5 * sect, sect) - 0.5 * sect;
        z = (length(z) * vec2(cos(t), sin(t)) - vec2(1.0, 0.0)) / sn;
        px /= sn;
        lens = length(z);
        z = emRot(-side * 0.3 * gT) * z;
        mid *= 0.6;
    }

    float pass = 0.13 * gT * (0.5 + k2) + climb + 3.0 * ringId;
    float at = fract(pass), page0 = floor(pass);
    float turned = SND_BAR_COUNT + into;
    float rough = 0.04 + 0.14 * k1;
    vec3 key = normalize(vec3(-0.5, 0.7, 0.55));
    float front = 2.6 * (1.0 - kick);
    vec3 col = vec3(0.0);
    float through = 1.0;
    int most = int(clamp(uSteps / 8.0, 4.0, float(EM_SHEETS)));
    float w0 = pow(EM_IN, -at - 1.0);
    for (int i = 0; i < EM_SHEETS; i++) {
        if (i >= most || through < 0.02) break;
        float s = w0 * pow(EM_IN, float(i));
        float id = page0 + float(i);
        vec2 q = (z - mid * (1.0 - s / w0) * (s / w0 + 0.35)) / s;
        float pq = px / s;
        if (pq > 0.35) break;
        // Each page is its own colour, and every bar the colours move on by one page.
        float h = 0.02 - (id + turned) / 3.0;
        float odd = mod(id, 2.0) < 0.5 ? 1.0 : -1.0;
        float n = 4.0 + mod(id * 2.0 + sec, 5.0);
        if (n > 7.5) n = 3.0 + 3.0 * step(0.5, mod(id, 2.0));
        float cape = 0.62 + 0.42 * sin(0.23 * gT + 1.9 * id) + 0.25 * neonForm();
        float size = 0.74 * (1.0 + 0.16 * (bass - 0.6) * pulse) + 0.55 * (k4 - 0.5);
        vec2 u = emRot(odd * 0.11 * gT + 0.7 * id) * q;
        float r = length(u);
        // Small islands burn on their own, all round the great one.
        float ring = 1.17 + 0.45 * (k4 - 0.5), small = 0.17 + 0.05 * uSpawn;
        float sect = EM_TAU / n;
        float t = mod(atan(u.x, u.y), sect) - 0.5 * sect;
        vec2 u2 = emRot(-odd * 0.4 * gT) * (r * vec2(sin(t), cos(t)) - vec2(0.0, ring));
        small *= 1.0 + 0.4 * sndChroma(mod(id * 7.0, 12.0));
        float d = 9.0;
        for (int k = 0; k < 2; k++) d = min(d, emKoch(k == 0 ? u : u2, n, cape, k == 0 ? size : small));
        vec4 c = emCoal(q * 3.1 + id * vec2(7.3, 3.1), pq * 3.5);
        d += rough * c.x;
        vec2 g = c.yz;
        d /= 1.0 + 1.8 * rough * length(g);
        if (sun && i < 3) d = max(d, (lens - 0.96) / s);
        float note = sndChroma(mod(id * 7.0, 12.0));
        float show = i == 0 ? 1.0 - smoothstep(0.45, 0.95, at) : 1.0;
        if (sun) show = 1.0;
        float wave = eye - front;
        wave = exp(-9.0 * wave * wave) * pulse * smoothstep(0.02, 0.3, kick);
        float solid = smoothstep(-pq, pq, d);
        // The front: a white thread, flame licking into the hole, and on the coal the rings where earlier fronts stopped.
        float w = 0.005 + 0.7 * pq;
        float thread = 1.0 - smoothstep(w, w + 1.4 * pq, abs(d));
        float lick = 0.5 + 0.5 * sin(9.0 * c.x + 14.0 * r - 2.0 * gT);
        float halo = exp(-max(-d, 0.0) / ((0.03 + 0.07 * lick * (0.5 + k2)) * (1.0 + wave)));
        float lg = log2(max(d, 1e-3)) * 1.5 + 0.25 * gT;
        float lpx = 2.2 * pq / max(d, pq);
        float rings = smoothstep(0.84 - 1.4 * lpx, 1.0 - 0.8 * lpx, abs(fract(lg) - 0.5) * 2.0) * smoothstep(1.2, 0.3, lpx) * exp(-4.2 * d);
        float close_ = exp(-7.0 * max(d, 0.0));
        vec3 nn = normalize(vec3(-g * 1.3, 1.0));
        float lam = max(dot(nn, key), 0.0);
        float sp = pow(max(dot(reflect(-key, nn), vec3(0.0, 0.0, 1.0)), 0.0), 18.0);
        vec3 coal = emInk(h + 0.45) * (0.025 + 0.13 * pow(lam, 4.0)) + emInk(h + 0.62) * sp * (0.10 + 0.4 * hat);
        coal += emHeat(0.95 * exp(-d * 19.0) + 0.30 * wave, h) * 0.75;
        coal += emHeat(0.55 + 0.5 * note, h - 0.05) * rings * (0.35 + 0.7 * note + 1.2 * wave);
        coal += emHeat(0.35 + 0.35 * min(c.w, 1.5), h + 0.08) * min(c.w, 1.6) * (0.045 + 0.75 * close_ + 0.8 * wave);
        float deep = 0.50 + 0.45 * exp(-0.35 * abs(float(i) - 2.0)) + 0.5 * uBackLayer * step(2.5, float(i)) + 0.5 * uFrontLayer * step(float(i), 1.5);
        col += through * show * deep * (coal * solid + emHeat(1.25, h) * thread * 1.1 + emHeat(0.85 * halo, h) * halo * (1.0 - solid) * 0.75);
        through *= 1.0 - solid * show;
    }
    // At the bottom of every well, the fire they all burn in.
    col += through * emHeat((sun ? 0.62 : 0.78) + 0.2 * bass, 0.02 - turned / 3.0);
    if (drop > 0.0 && drop < 1.0) col += emHeat(1.3 * exp(-abs(wipe) * 14.0), 0.02);
    // Where one ring of wells ends and the next begins, a burning wire.
    if (sun) col += emHeat(1.2, 0.06 - turned / 3.0) * (0.9 * exp(-0.6 * seam) + 0.15 * exp(-0.08 * seam));
    fragColor = vec4(neonFinish(col, 1.0), 1.0);
}
