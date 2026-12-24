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
//#include lib_sdf3
//#include lib_bulb

// Bulb Ink: a flower of fractal petals, engraved, on marbled paper that is still wet.
//
// Fractal family: a quadratic body in three numbers. Squaring turns y and z by twice x, as the complex square does,
// and lets them pull at one another by a "cross" that can be anything (at 1 it is the product known as the
// Bristorbrot). One such body is laid in one petal and mirrored round the pole.
//
// There is no shading in the usual sense. Every tone is ruled: the engraver's lines are the angle lines of the orbit
// after so many turns, always the same distance apart on the sheet, new ones born where they spread, and light and
// shade is only how wide each is cut. The paper round it is ruled by the same body from afar, contours of the distance
// to it, pulled about like ink on water.
//
// ---- audio ------------------------------------------------------------------
//
//   bass      how much ink the lines carry
//   kick      a swelling of every line that runs from the edge of the sheet in to the heart
//   snare     a second hand hatches across the shadows
//   mids      the second ink on the paper
//   hats      fine white scratches in the lights
//   build     the bud opens petal by petal and the lines are read one turn deeper with every bar
//   drop      black ink floods the sheet from the middle; under it is another flower, a ring of leaves round a
//             crystal, and every line that was ink is now light
//   section   other petals, another pair of inks
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Ink load     fine dry lines .. heavy ones that swell with bass and kick
//   TEXTURE  Engraving    few broad cuts .. a dense web read many turns deep
//   FLOW     Twist        petals turned one way .. straight .. the other
//   TONE     Ink colours  the pair of inks and the washes, all round the wheel
//   BUILD    Bloom        shut bud .. wide open
//   SPACE    Distance     the whole flower far off .. in among the petals

#define BI_STEPS 84
#define BI_SHADE 12
#define BI_TURNS 8
#define BI_TAU 6.2831853

float gT;
vec3 gC;         // the constant of the body
float gMand;     // how much each point adds itself as well
float gCross;    // the product: 0 turns evenly, 1 Bristor's, beyond it a corkscrew
mat3 gPose;
float gStir;
float gWedge;    // half the angle of one petal
float gOut;      // how far out along its petal the body sits
float gDeep;     // after how many turns the lines are read
vec3 gZa;        // the orbit there
vec3 gZb;
vec3 gInk[12];

vec3 biInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

mat2 biRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

/** The body: z times z in three numbers, a product that is not quite a rotation, plus a constant. */
BulbHit bulbMap(vec3 p) {
    vec3 q = gPose * p;
    // One petal, mirrored round the pole: the body becomes a rosette.
    float an = atan(q.z, q.x) + gWedge;
    an = abs(an - 2.0 * gWedge * floor(an / (2.0 * gWedge)) - gWedge);
    q = vec3(length(q.xz) * vec2(cos(an), sin(an)), q.y).xzy;
    q.xz -= vec2(gOut, 0.17);
    if (gStir > 0.001) q += gStir * sin(q.yzx * 2.7 + vec3(0.6, -0.5, 0.7) * gT);
    vec3 z = q;
    vec3 c = gC + gMand * q;
    float dr = 1.0;
    float m = dot(z, z);
    vec4 trap = vec4(m, abs(z.y), 4.0, 1.0);
    float n = 0.0;
    float k0 = floor(gDeep);
    gZa = z;
    gZb = z;
    for (int i = 0; i < BI_TURNS; i++) {
        float f = float(i);
        if (f == k0) gZa = z;
        if (f == k0 + 1.0) gZb = z;
        if (m > 40.0 && f > k0) break;
        dr = dr * 2.0 * sqrt(m) * (1.0 + 0.16 * abs(gCross)) + gMand;
        z = vec3(z.x * z.x - z.y * z.y - z.z * z.z, z.y * (2.0 * z.x - gCross * z.z), z.z * (2.0 * z.x + gCross * z.y)) + c;
        m = dot(z, z);
        trap.x = min(trap.x, m);
        trap.y = min(trap.y, abs(z.y));
        trap.z = min(trap.z, abs(z.x + 0.5));
        n += 1.0;
    }
    trap.w = clamp((n - log2(max(log2(max(m, 1.01)), 0.02))) / float(BI_TURNS), 0.0, 1.0);
    float r = sqrt(m);
    float d = m > 4.0 ? 0.5 * r * log(r) / max(dr, 1e-6) : -0.002;
    return BulbHit(d * 0.72 / (1.0 + 2.7 * gStir), trap, 0.0);
}

//#include lib_bulb_field

/**
 * Ruled lines along an angle, as an engraver cuts them: v points at the angle, cover is how much ink the place wants
 * (0..1), gap the space between lines in pixels. Where they spread, new lines are born between them.
 */
float biRule(vec2 v, float phase, float cover, float gap) {
    v /= max(length(v), 1e-6);
    float g = max(length(vec2(length(dFdx(v)), length(dFdy(v)))) / BI_TAU, 1e-7);
    float th = atan(v.y, v.x) / BI_TAU + phase;
    float l = clamp(log2(1.0 / (gap * g)), 0.0, 14.0);
    float n = exp2(floor(l));
    float k = fract(l);
    float px = 1.0 / (n * g);
    float a = abs(fract(th * n + 0.5) - 0.5) * px;
    float b = abs(fract(th * n) - 0.5) * px;
    float w = 0.5 * cover * gap * (1.0 + k);
    float ink = smoothstep(w + 0.6, w - 0.6, a);
    ink = max(ink, smoothstep(w + 0.6, w - 0.6, b + (1.0 - k) * (w + 0.6)));
    // Where even one line will not fit, a flat tone.
    return mix(ink, cover, smoothstep(0.5, 1.1, gap * g));
}

/** Lines at whole values of f. */
float biLevel(float f, float cover) {
    float w = fwidth(f);
    float a = abs(fract(f) - 0.5) * 2.0;
    float ink = smoothstep(1.0 - cover - w * 1.5, 1.0 - cover + w * 1.5, a);
    return mix(ink, cover, smoothstep(0.35, 0.8, w));
}

vec3 biFlow(vec3 w) {
    for (int i = 0; i < 3; i++) w += 0.5 * sin(w.yzx * 1.7 + vec3(0.0, 2.1, 4.2) + vec3(0.23, -0.19, 0.15) * gT * (1.0 + 0.4 * float(i)));
    return w;
}

void main() {
    vec2 uv = view();
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = clamp(SND_PRESENCE, 0.0, 1.0);
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.3);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.3);
    float drop = SND_IN_DROP;
    // On the drop black ink floods the sheet from the middle. Under it is another body, and every line turns to light.
    float front = 3.2 * drop - 0.45 - length(uv) + 0.16 * sin(5.0 * uv.x + 3.0 * sin(4.0 * uv.y)) * sin(4.0 * uv.y + 1.0) + 0.05 * sin(17.0 * uv.x + 4.0 * sin(9.0 * uv.y));
    float flood = step(0.0, front);
    float climb = SND_CLIMB;
    float build = climb / sqrt(climb * climb + 6.0);
    float bar = SND_BAR_COUNT + smoothstep(0.0, 1.0, SND_BAR_PHASE);
    float sect = SND_SECTION_GLIDE;
    gT = uSoundTimeSped.x * 0.6 + uSoundTimeSped.y * 0.5;

    // A closed bud whose petals open as the build climbs; under the flood, a ring of leaves round a crystal.
    float a = 0.23 * gT + 1.4 * sect;
    float s = 0.5 + 0.5 * sin(a);
    float open = min(build * (1.0 - drop) + 1.1 * (k4 - 0.5), 1.05);
    if (flood > 0.5) {
        gWedge = BI_TAU / 14.0;
        gC = vec3(-0.82 + 0.08 * sin(a), 0.05 + 0.13 * sin(0.7 * a), -0.46 + 0.07 * cos(0.9 * a));
        gMand = 0.0;
        gCross = 0.05 + 0.25 * sin(0.6 * a) + 0.9 * (k2 - 0.5);
        gOut = 1.10 + 0.14 * sin(0.5 * a + 1.0) + 0.5 * (k4 - 0.5);
    } else {
        gWedge = BI_TAU / 10.0;
        gC = mix(mix(vec3(-0.40, 0.10, 0.0), vec3(-0.30, 0.52, 0.0), s), vec3(-0.60, 0.20, -0.42), open);
        gMand = clamp(mix(mix(0.92, 0.58, s), 0.32, open), 0.0, 1.0);
        gCross = 0.22 + 0.15 * sin(0.8 * a) + 1.6 * (k2 - 0.5);
        gOut = mix(mix(0.80, 1.0, s), 1.20, open);
    }
    gDeep = clamp(1.6 + 0.35 * climb + 3.2 * (k1 - 0.5) + 0.6 * flood + clamp(uMorph, 0.0, 1.0), 0.0, 5.0);
    gStir = 0.10 * clamp(uWarp, 0.0, 1.0) + 0.07 * clamp(uTurbulence / 1.5, 0.0, 1.0);

    float tone = 0.9 * (k3 - 0.5) + 0.013 * gT + 0.21 * sect + 0.05 * climb;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        gInk[i] = bulbRamp(t, vec3(0.55, 0.42, 0.46), vec3(0.47, 0.42, 0.46), vec3(1.0), vec3(0.02, 0.18, 0.52));
        gInk[i] = max(mix(vec3(dot(gInk[i], vec3(0.3, 0.6, 0.1))), gInk[i], 1.35), 0.0);
    }

    float focal = uCamFocal * mix(0.95, 0.75, drop);
    float yaw = 0.35 * sin(bar * 0.4);
    float tip = 0.06 + 0.13 * sin(bar * 0.7);
    float dist = 3.3 + 0.4 * sin(bar * 0.55) - 0.5 * build - 0.9 * drop - 1.4 * (k5 - 0.5);
    vec3 fwd = -vec3(sin(yaw) * cos(tip), sin(tip), cos(yaw) * cos(tip));
    mat3 V = bulbFrame(fwd, vec3(0.15 * sin(bar * 0.45), 1.0, 0.0)) * uCamBasis;
    vec3 ro = -fwd * dist;
    vec3 rd = normalize(V * vec3(uv, focal));
    float px = 1.0 / (uResolution.y * focal);
    mat2 r1 = biRot(0.21 * gT);
    // The pole leans to the eye.
    mat2 r2 = biRot(-1.40 + 0.17 * sin(0.17 * gT + 0.7 * sect));
    gPose = mat3(r1[0][0], 0.0, r1[0][1], 0.0, 1.0, 0.0, r1[1][0], 0.0, r1[1][1]) * mat3(1.0, 0.0, 0.0, 0.0, r2[0][0], r2[0][1], 0.0, r2[1][0], r2[1][1]);
    growSetup(ro, 1.5 * dist, true);

    // The paper is a bowl round the body: the far side of a sphere.
    float mid = -dot(ro, rd);
    float tPaper = mid + sqrt(max(7.3 - dot(ro, ro) + mid * mid, 0.0));
    float end = tPaper;
    float t = max(dist - 2.4, 0.1);
    float near_ = 1e3;
    float tNear = t;
    bool hit = false;
    int mode = 0;
    vec3 n = vec3(0.0);
    vec3 p = ro + rd * t;
    vec3 o = vec3(0.0);
    BulbHit got = BulbHit(1.0, vec4(1.0), 0.0);
    float e = 0.001;
    vec3 za = vec3(1.0);
    vec3 zb = vec3(1.0);
    vec3 L = normalize(vec3(-0.6, 0.75, 0.0) - 0.75 * fwd);
    float lit = 1.0;
    float tl = 0.03;
    int most = int(min(uSteps, float(BI_STEPS)));
    int shade = uShadow > 0.0 ? int(clamp(uSteps * 0.12, 1.0, float(BI_SHADE))) : 0;
    int used = 0;
    // One loop for everything the field is asked: the ray, the four taps of the normal, the shadow and the paper.
    for (int i = 0; i < BI_STEPS + 6 + BI_SHADE; i++) {
        BulbHit h = bulbField(p + o);
        if (mode == 0) {
            if (h.d < px * t * 1.2) {
                got = h;
                za = gZa;
                zb = gZb;
                hit = true;
                mode = 1;
                e = max(px * t * 1.5, 1e-3);
            } else {
                float s = h.d / t;
                if (s < near_) { near_ = s; tNear = t; }
                t += h.d;
                p = ro + rd * t;
                if (t > end || i >= most) {
                    // The paper, its ink pulled about as if it were wet.
                    p = ro + rd * tPaper;
                    p += 0.35 * (biFlow(1.1 * p) - 1.1 * p);
                    mode = 6;
                }
                continue;
            }
        } else if (mode == 6) {
            got = h;
            za = gZa;
            zb = gZb;
            break;
        } else if (mode == 5) {
            lit = min(lit, 7.0 * h.d / tl);
            tl += clamp(h.d, 0.03, 0.25);
            used++;
            if (used >= shade || lit < 0.02) break;
            o = n * 0.02 + L * tl;
            continue;
        } else {
            n += o * h.d;
            mode++;
            if (mode == 5) {
                n = normalize(n);
                if (shade == 0) break;
                o = n * 0.02 + L * tl;
                continue;
            }
        }
        o = e * (2.0 * vec3(float(((mode + 2) >> 1) & 1), float(((mode - 1) >> 1) & 1), float((mode - 1) & 1)) - 1.0);
    }

    float gap = min(uResolution.x, uResolution.y) / mix(44.0, 146.0, k1);
    float load = 0.75 + 0.55 * bass * (0.2 + 1.6 * k0) + 0.5 * (k0 - 0.5);
    float far = length(p);
    float ring = kick > 0.02 ? exp(-9.0 * pow(far - mix(4.5, 0.4, kick), 2.0)) * 2.0 * k0 : 0.0;
    vec3 w = biFlow(rd * 2.0 + vec3(0.0, 0.0, 0.1 * gT));
    vec3 paper = vec3(0.93, 0.88, 0.78);
    vec3 wash = paper;
    float dark = 0.0;    // the first ink
    float red = 0.0;     // the second
    float scratch = 0.0; // bare white
    float part = fract(gDeep);
    float phase = 0.02 * gT;
    vec3 inkA = biInk(0.62) * 0.22;
    vec3 inkB = mix(biInk(0.02), biInk(0.80), 0.5 + 0.5 * sin(0.21 * gT + sect)) * 0.9;
    if (hit) {
        float dif = clamp(dot(n, L) * 0.65 + 0.35, 0.0, 1.0) * (1.0 - 0.6 * uShadow * (1.0 - smoothstep(0.0, 1.0, lit)));
        float ndv = max(-dot(n, rd), 0.0);
        float ao = smoothstep(0.0, 0.35, sqrt(got.trap.x));
        float cover = clamp(0.98 - 1.15 * dif * (0.45 + 0.55 * ao), 0.05, 0.86);
        cover = mix(cover, 0.08 + 0.75 * dif * dif * ao, flood);
        cover = clamp(cover * load + 0.4 * ring, 0.05, 0.95);
        float la = biRule(za.xy, phase, cover, gap);
        float lb = biRule(zb.xy, 2.0 * phase, cover, gap);
        dark = mix(la, lb, smoothstep(0.2, 0.8, part));
        float cross_ = clamp((cover - 0.45) * 1.6 + 0.5 * snare, 0.0, 0.8);
        red = biRule(za.zx, -phase, cross_, gap * 1.2) * step(0.02, cross_);
        scratch = hat > 0.02 ? biRule(zb.yz, 0.0, 0.5 * hat * smoothstep(0.45, 0.8, dif), 0.7 * gap) : 0.0;
        dark = mix(max(dark, smoothstep(0.30, 0.12, ndv)), max(dark * smoothstep(0.05, 0.3, ndv), smoothstep(0.24, 0.08, ndv)), flood);
        float hue = 0.04 + 0.12 * got.trap.w + 0.20 * sqrt(got.trap.y) + 0.10 * got.trap.z + shadeEscape(got.trap.x);
        wash = mix(paper, biInk(hue), 0.90) * (0.60 + 0.55 * dif);
    } else {
        // Contours round the body, wide as they leave it, and the angle lines crossing them.
        float d = max(got.d, 1e-4);
        float f = 7.0 * d - 0.4 * gT;
        float tone_ = 0.5 + 0.5 * sin(1.3 * w.x + 1.7 * w.y);
        float cover = clamp((0.10 + 0.42 * tone_) * load + 0.5 * ring, 0.03, 0.9);
        dark = biLevel(f, cover * 0.8);
        red = biRule(za.xy, phase, clamp((0.30 + 0.45 * mids) * (1.0 - tone_), 0.0, 0.7), gap * 1.3);
        dark = max(dark, smoothstep(5.0 * px, 2.0 * px, near_));
        wash = mix(paper, biInk(0.47 + 0.05 * w.z), 0.35 + 0.35 * tone_);
    }
    vec3 col = wash;
    col = mix(col, inkB, red * 0.85);
    col = mix(col, inkA, dark);
    if (flood > 0.001) {
        vec3 lamp = hit ? biInk(0.10 + 0.3 * sqrt(got.trap.y)) : biInk(0.52 + 0.08 * w.z);
        vec3 night = inkA * 0.30 * (0.4 + 0.6 * wash);
        night = mix(night, inkB * 0.5, red * 0.6);
        night = mix(night, lamp * 1.15, dark);
        col = mix(col, night, flood);
    }
    col = mix(col, mix(paper, biInk(0.1), 0.25) * 1.1, scratch);
    // The edge of the flood: a wet rim, and the wash drawn dark toward it.
    float rim = drop > 0.001 && drop < 0.999 ? exp(-abs(front) * 26.0) : 0.0;
    col = mix(col, biInk(0.08) * 1.1, rim);
    fragColor = vec4(grade(col), 1.0);
}
