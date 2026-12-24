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

// Chrysanthemum Ink: one brush that never leaves the page, painting flower after flower.
//
// SHAPE: epitrochoids, the harmonograph's curves: a circle carried round on a circle, and a third on that. One stroke goes
// round and round and comes home after so many petals. The brush lays it as a ribbon of wet paint, over itself and
// under itself, so every flower is a weave. When it is done the page sinks towards us and through us, and the
// brush is already at work on the next one behind it, with another number of petals.
// FRACTAL: circles on circles on circles. The paint of every stroke is itself drawn through by three finer strokes that
// plait round each other, those by finer still, and the paper is engraved with the same curves, ring in ring.
//
// ---- audio ------------------------------------------------------------------
//
//   bars         a flower takes two; then we go through it to the next
//   bass         presses the brush down: the stroke is fat and stands up from the page
//   kick         a swell runs outward along every ribbon and through the engraving
//   snare        the bristles part, and the paper shows between them
//   notes        each petal is a note, and its paint glows while it sounds
//   mids         turn the small circles, so the loops open and close
//   hats         the wet gleams
//   build        a third circle joins and grows a loop on every petal, bigger with each bar; the page tilts
//   drop         the paper is gone: flower behind flower behind flower, and we fall through them all
//
// ---- controls ---------------------------------------------------------------
//
//   PULSE Pressure, TEXTURE Bristles, FLOW Swirl, TONE Ink and paper, BUILD Loops, SPACE Pages
//
// Speed runs the clocks. Complexity (Morph) grows the loops, Warp bends the page, Turbulence shakes the hand, Intensity
// the light. Spawn adds beads of ink, Fractal finer plaits, Front layer the near flower, Back layer the engraving,
// Detail (steps) how finely the strokes are followed.
//
// Written from the curves; no code was taken from any shader.

#define NK_TAU 6.2831853
#define NK_INKS 16
#define NK_PAGES 3
#define NK_SEGS 30

vec3 gInks[NK_INKS];
float gHue;
float gLoop;
float gPhase;
float gPress;
float gRing;
float gRingOn;
float gPart;
float gShake;
int gSegs;

float nkSat(float x) { return clamp(x, 0.0, 1.0); }
mat2 nkRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float nkHash(float n) { return fract(sin(n * 127.1 + 3.7) * 4375.5453); }

void nkMix() {
    for (int i = 0; i < NK_INKS; i++) {
        float t = float(i) / float(NK_INKS);
        float h = gHue + 0.10 * sin(NK_TAU * 2.0 * t) + 0.40 * smoothstep(0.40, 0.50, t) * smoothstep(1.0, 0.92, t) - 0.22 * smoothstep(0.72, 0.80, t) * smoothstep(1.0, 0.92, t);
        vec3 c = 0.5 + 0.5 * cos(NK_TAU * (vec3(0.0, 0.34, 0.67) + h));
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.85);
        gInks[i] = mix(c, pal(h), mix(0.28, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }
}

vec3 nkInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    float x = fract(t) * 16.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0), b = max(1.0 - abs(x - 4.0 - k), 0.0), c = max(1.0 - abs(x - 8.0 - k), 0.0), d = max(1.0 - abs(x - 12.0 - k), 0.0);
    a.x += max(x - 15.0, 0.0);
    return mat4x3(gInks[0], gInks[1], gInks[2], gInks[3]) * a + mat4x3(gInks[4], gInks[5], gInks[6], gInks[7]) * b + mat4x3(gInks[8], gInks[9], gInks[10], gInks[11]) * c + mat4x3(gInks[12], gInks[13], gInks[14], gInks[15]) * d;
}

/** Flower number m: how often the great circle turns, how often the small one, how big the small one is. */
vec3 nkKind(float m) {
    int k = int(mod(m, 8.0));
    if (k == 0) return vec3(2.0, -5.0, 0.62);
    if (k == 1) return vec3(3.0, 8.0, 0.55);
    if (k == 2) return vec3(3.0, -8.0, 0.78);
    if (k == 3) return vec3(1.0, -5.0, 0.42);
    if (k == 4) return vec3(4.0, -5.0, 0.72);
    if (k == 5) return vec3(2.0, 9.0, 0.48);
    if (k == 6) return vec3(5.0, -8.0, 0.70);
    return vec3(3.0, -4.0, 0.60);
}

/** Where the brush laid paint at a point: how much, across the ribbon (-1..1), along the whole stroke (0..1), which petal, the way it ran, the shade of a ribbon above. */
struct Stroke {
    float on;
    float across;
    float along;
    float petal;
    vec2 dir;
    float shade;
    float wide;
    float near;
};

/** Flower m at p, painted up to `head` of its length; px a pixel. */
Stroke nkFlower(vec2 p, float m, float head, float px) {
    Stroke o;
    o.on = 0.0; o.across = 0.0; o.along = 0.0; o.petal = 0.0; o.dir = vec2(1.0, 0.0); o.shade = 0.0; o.wide = 1.0; o.near = 9.0;
    vec3 kd = nkKind(m);
    float a = kd.x, b = kd.y;
    float n = abs(b - a);
    float c = b + (b - a);
    // Which pass over the page belongs to which petal.
    float inv = 1.0;
    for (int i = 1; i < 12; i++) if (mod(a * float(i), n) < 0.5) { inv = float(i); break; }
    float sg = b > a ? 1.0 : -1.0;
    float r1 = kd.z * (1.0 + 0.12 * sin(gPhase + m)), r2 = gLoop * (0.6 + 0.4 * sin(0.7 * gPhase + 2.0 * m));
    float size = 1.0 / (1.0 + r1 + 0.6 * r2);
    float pr = length(p);
    float base = 0.074 * gPress;
    float reach = 1.0 + 3.0 * base;
    if (pr > 1.9) return o;
    float pa = atan(p.y, p.x);
    float bestRank = -1.0, bestD = 9.0, shadeRank = -1.0;
    float seg = NK_TAU / n / float(gSegs);
    float ph2 = 0.8 * sin(0.6 * gPhase + m);
    vec2 A = vec2(0.0), Ad = vec2(0.0);
    for (int j = 0; j <= NK_SEGS; j++) {
        if (j > gSegs) break;
        float t = seg * float(j);
        vec2 B = size * (vec2(cos(a * t), sin(a * t)) + r1 * vec2(cos(b * t), sin(b * t)) + r2 * vec2(cos(c * t + ph2), sin(c * t + ph2)));
        vec2 Bd = -a * vec2(sin(a * t), -cos(a * t)) - r1 * b * vec2(sin(b * t), -cos(b * t)) - r2 * c * vec2(sin(c * t + ph2), -cos(c * t + ph2));
        if (j > 0) {
            vec2 M = 0.5 * (A + B);
            float k = floor((pa - atan(M.y, M.x)) * n / NK_TAU + 0.5);
            float ra = k * NK_TAU / n;
            float cr = cos(ra), sr = sin(ra);
            vec2 q = vec2(cr * p.x + sr * p.y, cr * p.y - sr * p.x);
            vec2 e = B - A, w = q - A;
            float h = nkSat(dot(w, e) / max(dot(e, e), 1e-7));
            vec2 off = w - e * h;
            // Between two stations the hand moves on a curve, not a chord.
            vec2 run = normalize(mix(Ad, Bd, h) + 1e-6);
            vec2 nor = vec2(-run.y, run.x);
            vec2 en = vec2(-e.y, e.x) / max(length(e), 1e-6);
            float bow = h * (1.0 - h) * 0.5 * (dot(Ad, en) - dot(Bd, en)) * seg * size;
            float gap = dot(off, en) - bow;
            float past = dot(w, e) / max(dot(e, e), 1e-7);
            float d = past == h ? abs(gap) : length(off);
            float km = mod(k * inv, n);
            float along = (t - seg * (1.0 - h)) / NK_TAU + km / n;
            along = fract(along);
            // The hand: pressed hard on the outer bend, light through the middle, tapered where it lands and lifts.
            float rr = length(M);
            float ringHere = gRingOn * exp(-24.0 * (rr - gRing) * (rr - gRing));
            float wide = base * (0.26 + 0.44 * rr) * (1.0 + 0.55 * ringHere + 0.20 * sin(NK_TAU * along * 5.0 + m) + 0.35 * gShake * sin(90.0 * along + 3.0 * sin(41.0 * along)));
            wide *= smoothstep(0.0, 0.012, along) * smoothstep(1.0, 0.985, along);
            float left = head - along;
            wide *= smoothstep(0.0, 0.03, left);
            float side = sign(gap);
            if (left > 0.0) {
                o.near = min(o.near, d - wide);
                if (d < wide) {
                    bool newer = along > bestRank + 0.06;
                    if (newer || (along > bestRank - 0.06 && d < bestD)) {
                        o.on = max(smoothstep(wide, wide - 1.5 * px, d), newer ? o.on : 0.0);
                        bestRank = along;
                        bestD = d;
                        o.across = side * d / max(wide, 1e-4);
                        o.along = along;
                        o.petal = km;
                        vec2 dd = run;
                        o.dir = vec2(cr * dd.x - sr * dd.y, sr * dd.x + cr * dd.y);
                        o.wide = wide;
                    }
                } else {
                    // A ribbon that lies above throws a shade beside it.
                    float s = smoothstep(wide + 0.055, wide, d);
                    if (s > 0.0 && along > shadeRank + 0.02) { shadeRank = along; o.shade = s; }
                    else if (abs(along - shadeRank) <= 0.02) o.shade = max(o.shade, s);
                }
            }
        }
        A = B;
        Ad = Bd;
    }
    if (shadeRank < bestRank + 0.05) o.shade = 0.0;
    return o;
}

/** The engraving in the paper: rings that are flowers too, two sets across each other, bent by a slow swirl. */
vec3 nkPaper(vec2 p, float mt, float flow, float ring, float px, float tight, out float lineOut) {
    vec2 q = p;
    q += 0.22 * flow * sin(1.7 * q.yx + vec2(0.0, 1.9) + 0.23 * mt);
    q += 0.13 * flow * sin(3.3 * q.yx + vec2(2.0, 0.3) - 0.31 * mt);
    float r = length(q) + 1e-4, a = atan(q.y, q.x);
    float lr = log(r);
    float f1 = lr + 0.16 * sin(7.0 * a + 1.5 * sin(2.0 * lr + 0.2 * mt)) - 0.05 * mt;
    float f2 = lr - 0.16 * sin(5.0 * a - 2.0 * lr + 0.3 * mt) + 0.06 * sin(12.0 * a) + 0.03 * mt;
    f1 += ring;
    f2 += ring;
    float k = 5.0 * tight;
    float w = px * k / r * 1.6;
    float g1 = abs(fract(f1 * k) - 0.5), g2 = abs(fract(f2 * k) - 0.5);
    float l1 = smoothstep(0.10 + w, 0.03, g1) * smoothstep(0.8, 0.2, w), l2 = smoothstep(0.10 + w, 0.03, g2) * smoothstep(0.8, 0.2, w);
    float g3 = abs(fract(f1 * 4.0 * k) - 0.5);
    float l3 = smoothstep(0.16 + 4.0 * w, 0.05, g3) * smoothstep(0.35, 0.08, w);
    float cell = nkSat(0.5 + 1.6 * sin(3.14159265 * f1 * k) * sin(3.14159265 * f2 * k) * smoothstep(1.0, 0.3, w));
    vec3 wash = mix(nkInk(0.08 + 0.12 * f1), nkInk(0.30 + 0.10 * f2), 0.5 + 0.5 * sin(2.0 * f1 + 3.0 * f2));
    vec3 col = wash * mix(0.12, 0.38, cell);
    col += nkInk(0.55 + 0.1 * f2) * 0.12 * l3;
    lineOut = max(l1, l2);
    col += nkInk(0.62 + 0.08 * f1) * (0.34 * l1) + nkInk(0.80) * 0.28 * l2;
    return col;
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = nkSat(uKnob[0]), k1 = nkSat(uKnob[1]), k2 = nkSat(uKnob[2]);
    float k3 = nkSat(uKnob[3]), k4 = nkSat(uKnob[4]), k5 = nkSat(uKnob[5]);
    float kick = nkSat(sndShaped(SND_KICK_ENV));
    float snare = nkSat(sndShaped(SND_SNARE_ENV));
    float hat = nkSat(0.7 * sndShaped(SND_HAT_ENV) + 0.35 * sndLevel(SND_TREBLE_ATT));
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    float drop = SND_IN_DROP;
    float climb = 5.0 - abs(mod(SND_CLIMB, 10.0) - 5.0);

    gHue = 0.40 + 0.9 * (k3 - 0.5) + 0.010 * mt + 0.18 * SND_SECTION_GLIDE + 0.05 * climb + 0.28 * drop;
    nkMix();
    gLoop = 0.05 + 0.75 * k4 * k4 + 0.075 * climb + 0.12 * drop + 0.4 * clamp(uMorph, 0.0, 1.0);
    gPhase = 0.35 * mt + 0.5 * mids;
    gPress = (0.90 + 0.9 * bass * k0) * (1.0 + 0.04 * climb);
    gRing = 1.25 * (1.0 - kick);
    gRingOn = smoothstep(0.02, 0.35, kick) * 2.0 * k0;
    gPart = nkSat(snare * 2.0 * k0);
    gShake = clamp(uTurbulence, 0.0, 1.0);
    gSegs = uSteps < 60.0 ? 16 : NK_SEGS;

    // The pile of pages. In a verse one lies before us two bars, then we go through it; in the drop they never stop.
    float beatsOn = 0.5 * (SND_BAR_COUNT + nkSat(SND_BAR_PHASE)) + 1.5 * drop;
    float whole = floor(beatsOn), part = beatsOn - whole;
    float glide = smoothstep(0.52, 1.0, part);
    float go = mix(glide, part, drop);
    float first = mod(whole, 64.0);

    // The eye leans over the page and turns.
    float lean = 0.20 + 0.10 * climb;
    vec2 tip = lean * vec2(sin(0.23 * mt), cos(0.19 * mt + 0.5)) * (1.0 - 0.5 * drop);
    vec3 ray = uCamBasis * normalize(vec3(uv, uCamFocal));
    vec2 s = ray.xy / max(ray.z, 0.2) * uCamFocal;
    s *= mix(1.22, 1.0, smoothstep(0.45, 1.0, uSceneView.x));
    s = nkRot(0.10 * mt + 0.4 * SND_SECTION_GLIDE + 0.5 * drop) * s;
    float sink = 1.0 / max(1.0 + dot(tip, s) * 0.55, 0.3);
    vec2 pg = s * sink;
    pg += clamp(uWarp, 0.0, 1.0) * 0.10 * sin(2.5 * pg.yx + vec2(0.0, 1.3) + 0.5 * mt);
    float zoom = mix(1.30, 0.88, k5) * (1.0 - 0.10 * uCamDolly) * (1.0 + 0.08 * sin(0.17 * bt));
    float px = 2.0 / uResolution.y * sink * zoom;

    // The paper under everything, and in the drop the walls of the well.
    float deep = mix(1.0, 2.2, drop);
    vec2 pp = pg * zoom * deep * (1.0 + 0.35 * go * (1.0 - drop));
    float wave = log(length(pg) + 1e-3) - (1.4 - 3.4 * kick);
    float lines;
    float tight = (1.0 + 0.16 * climb + 0.5 * k5) * (1.0 - 0.25 * uBackLayer);
    vec3 col = nkPaper(pp, mt, 0.2 + 1.8 * k2, -0.10 * gRingOn * exp(-5.0 * wave * wave), px * deep, tight, lines);
    col *= mix(1.0, smoothstep(0.0, 0.9, length(pg)) + 0.25, drop);
    col += nkInk(0.68) * lines * gRingOn * 0.5 * exp(-5.0 * wave * wave);
    // TONE's low end turns the page to pale paper.
    float pale = smoothstep(0.35, 0.0, k3);
    col = mix(col, vec3(0.93, 0.88, 0.78) * (0.62 - 0.35 * lines) + 0.6 * col, 0.75 * pale);

    float swirl = 0.9 * (k2 - 0.5);
    vec3 L = normalize(vec3(-0.55, 0.70, 0.55));
    vec3 cream = mix(nkInk(0.82), vec3(1.0, 0.92, 0.78), 0.5);
    // Back to front.
    for (int i = min(int(uLife), 0); i < NK_PAGES; i++) {
        float lay = float(NK_PAGES - 1 - i);
        float z = lay + 1.0 - go;
        float m = first + lay;
        float seen = smoothstep(0.16, 0.45, z) * smoothstep(3.0, 2.7, z);
        if (seen <= 0.0) continue;
        float zz = pow(z, mix(0.75, 1.25, k5) + 0.45 * drop) * (lay < 0.5 ? 1.0 + 0.2 * uFrontLayer : 1.0);
        vec2 way = 0.13 * (z - 1.0) * vec2(cos(0.9 * m + 0.2 * mt), sin(0.9 * m + 0.2 * mt)) * (1.0 + 1.5 * drop);
        vec2 p = (pg * zoom + way) * zz * 1.02;
        float r = length(p);
        p = nkRot(0.8 * m + 0.10 * mt * (mod(m, 2.0) * 2.0 - 1.0) + swirl * (r - 0.4)) * p;
        // The brush: it has been at this page since the last one was in front of us.
        float age = part - lay;
        float head = age < 0.0 ? 0.05 + 0.40 * nkSat(age + 1.0) : 0.45 + 0.62 * smoothstep(0.0, 0.55, age);
        head = mix(head, 1.05, smoothstep(0.0, 0.5, drop));
        if (lay > 1.5) head = mix(0.05, 1.05, drop);
        float ppx = px * zz;
        Stroke k = nkFlower(p, m, head, ppx);
        float under = smoothstep(0.10, 0.0, k.near) * (1.0 - k.on);
        col *= 1.0 - 0.60 * under * seen;
        float far = mix(1.0, 0.45, nkSat(z - 1.0) * (1.0 - 0.75 * drop));
        if (k.on > 0.0) {
            float v = k.across;
            float note = sndChroma(mod(k.petal * 7.0 + m * 2.0, 12.0));
            note = note * note * (0.4 + 1.2 * k0);
            // Relief: the ribbon is round, and grooved by the bristles.
            float fade = smoothstep(1.2, 5.0, k.wide / ppx);
            float br = sin(v * (9.0 + 16.0 * k1) + 2.0 * sin(31.0 * k.along) + m);
            float nv = v * 0.85 + 0.30 * k1 * br * fade;
            vec2 across = vec2(-k.dir.y, k.dir.x);
            vec3 nrm = normalize(vec3(across * nv, sqrt(max(1.0 - 0.75 * v * v, 0.05))));
            float key = max(dot(nrm, L), 0.0);
            // Two inks on one brush, and both change along the stroke.
            float hue = 0.12 * m + 0.06 + 0.9 * k.along;
            vec3 inkA = nkInk(hue), inkB = nkInk(hue + 0.44);
            vec3 body = mix(inkA, inkB, smoothstep(-0.35, 0.45, v + 0.35 * sin(17.0 * k.along * NK_TAU / 6.0)));
            // Three fine strokes plaited in it, and finer ones round those.
            float turns = 46.0 * k.along * NK_TAU / 3.0 - 0.8 * bt;
            float plait = 9.0, thin = 9.0;
            for (int j = 0; j < 3; j++) {
                float fj = float(j) * NK_TAU / 3.0;
                float c = 0.52 * sin(turns + fj) + 0.10 * sin(2.0 * turns - fj);
                plait = min(plait, abs(v - c));
                thin = min(thin, abs(v - c - 0.17 * sin(5.0 * turns + fj)));
            }
            float cord = smoothstep(0.13, 0.05, plait) * fade;
            float hair = smoothstep(0.07, 0.02, thin) * smoothstep(5.0, 14.0, k.wide / ppx) * nkSat(k1 + uFractal);
            body = mix(body, body * 0.35, 0.7 * smoothstep(0.24, 0.13, plait) * fade * nkSat(1.6 * k1));
            body = mix(body, mix(nkInk(hue + 0.66), cream, 0.35) * 1.1, cord * nkSat(1.6 * k1));
            body += cream * hair * 0.45;
            // Paint thins toward the end of a stroke, and the snare parts the bristles.
            float dry = nkSat(smoothstep(0.45, 1.0, k.along) * 0.55 * k1 + 0.9 * gPart);
            float gap = smoothstep(0.2, 0.9, 0.5 + 0.5 * br) * dry * fade;
            float wet = smoothstep(0.16, 0.0, head - k.along) * (1.0 - nkSat(drop));
            vec3 lit = body * (0.22 + 1.0 * key) + body * note * 0.7;
            vec3 hv = normalize(L + vec3(0.0, 0.0, 1.0));
            float sp = max(dot(nrm, hv), 0.0);
            lit += cream * (pow(sp, 60.0) * (0.35 + 1.1 * hat) + 0.14 * pow(sp, 12.0)) * (1.0 + 1.6 * wet);
            float rim = smoothstep(0.80, 0.97, abs(v));
            lit = mix(lit, mix(cream, inkB, 0.4) * (0.20 + 0.75 * key + 0.4 * bass), 0.75 * rim * fade);
            float ringHere = gRingOn * exp(-24.0 * (r - gRing) * (r - gRing));
            lit += (nkInk(hue + 0.66) * 0.30 + body * 0.6) * ringHere;
            lit *= 1.0 - 0.62 * k.shade;
            lit += nkInk(0.70) * wet * 0.35;
            col = mix(col, lit * far, k.on * seen * (1.0 - 0.80 * gap));
        }
        // Ink floats out from every stroke in rings, each ring the outline of the flower again.
        if (k.on < 1.0 && k.near < 1.5) {
            float q = sqrt(max(k.near, 0.0) + 0.004);
            float f = q * (11.0 + 12.0 * k1 + 8.0 * uFractal) - 0.30 * bt - 0.5 * m;
            float w = (11.0 + 12.0 * k1 + 8.0 * uFractal) * 0.5 / q * ppx;
            float ln = smoothstep(0.17 + w, 0.05, abs(fract(f) - 0.5)) * smoothstep(0.7, 0.2, w);
            float band = mod(floor(f), 2.0);
            float ebb = exp(-3.2 * k.near) * smoothstep(0.0, 0.02, k.near);
            float noteR = sndChroma(mod(floor(f) * 5.0 + m, 12.0));
            vec3 ringInk = nkInk(0.54 + 0.05 * mod(floor(f), 5.0) + 0.12 * mod(m, 2.0));
            float swell = gRingOn * exp(-18.0 * (r - gRing) * (r - gRing));
            float mine = (1.0 - k.on) * seen * far * ebb;
            col = mix(col, nkInk(0.12 * m + 0.12 + 0.25 * band) * (0.10 + 0.24 * band), (0.38 + 0.30 * lay) * (1.0 - 0.5 * drop) * mine);
            col += ringInk * ln * mine * (0.40 + 0.9 * noteR * noteR + 0.5 * hat + 0.9 * swell);
        }
        // Light at the heart of each page as it goes by.
        col += nkInk(0.70 + 0.05 * m) * exp(-11.0 * r) * (0.10 + 0.45 * bass) * seen * far;
        // Wet paint shines a little on the paper beside it.
        col += nkInk(0.10 * m + 0.6) * 0.10 * exp(-16.0 * max(k.near, 0.0)) * (1.0 - k.on) * seen * far * (0.4 + mids);
    }

    // Beads of ink thrown off the brush: they hang before the page, a flower in each.
    float many = 5.0 + 7.0 * clamp(uSpawn, 0.0, 1.0);
    for (int j = 0; j < 12; j++) {
        float fj = float(j);
        if (fj >= many) break;
        float ph = fract(0.045 * mt + 0.03 * bt + fj * 0.618034 + 0.6 * drop);
        float zb = mix(2.6, 0.25, ph);
        float an = fj * 2.39996 + 0.12 * mt;
        vec2 c = vec2(cos(an), sin(an)) * (0.55 + 0.45 * nkHash(fj)) / zb * 1.15;
        float rad = (0.035 + 0.045 * nkHash(fj + 9.0)) / zb;
        vec2 o = (pg - c) / rad;
        float lo = length(o);
        if (lo > 1.6) continue;
        float show = smoothstep(0.0, 0.2, ph) * smoothstep(1.0, 0.85, ph);
        float note = sndChroma(fj);
        float in_ = smoothstep(1.0, 1.0 - 2.0 * px / rad / zoom - 0.02, lo);
        float h = sqrt(max(1.0 - lo * lo, 0.0));
        vec3 nb = vec3(o, h);
        float petals = abs(fract(2.5 * (lo + 0.16 * sin(5.0 * atan(o.y, o.x) + 3.0 * lo + 0.5 * mt))) - 0.5);
        vec3 inkB = mix(nkInk(0.6 + 0.05 * fj), nkInk(0.1 + 0.05 * fj), smoothstep(0.18, 0.30, petals));
        vec3 bead = inkB * (0.18 + 0.75 * max(dot(nb, L), 0.0) + 1.1 * note * note) + cream * pow(max(dot(nb, normalize(L + vec3(0.0, 0.0, 1.0))), 0.0), 50.0) + inkB * pow(1.0 - h, 3.0) * 0.6;
        col *= 1.0 - 0.5 * show * smoothstep(1.5, 0.9, lo) * (1.0 - in_);
        col = mix(col, bead, in_ * show);
    }

    col *= 1.0 - 0.10 * dot(uv, uv);
    col *= 0.6 + 0.4 * clamp(uIntensity, 0.0, 2.0);
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.20), 0.0);
    col = 1.0 - exp(-1.9 * col);
    col = mix(col, col * col * (3.0 - 2.0 * col), 0.35);
    fragColor = vec4(grade(col), 1.0);
}
