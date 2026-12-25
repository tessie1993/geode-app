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
//#include lib_arbor

// Arbor Canopy: flat on your back under a forest with no top, and rising through it.
//
// FRACTAL: the Kali set, z -> abs(z) / dot(z, z) - c. Each round folds the plane into a corner and turns it inside out,
// so one leaf set down after every round is a crown of leaves: a few great ones, and in every gap smaller ones, and in
// theirs smaller still. Roof stands over roof without end, each with its own c. The pillars' bark, the lace inlaid in the
// leaves and the light that slants down through the gaps are the same set again.
//
// ---- audio ------------------------------------------------------------------
//
//   bass      the leaves fatten, and the slanting light swells
//   kick      a ring of light climbs from roof to roof, away from the eye
//   snare     every leaf turns on its stalk and swings back
//   hats      the leaves' rims flash
//   notes     each size of leaf in each roof has a pitch class; its ribs light when that note sounds
//   mids      the sap: the bark's veins and the lace in the leaves
//   verse     the eye leans and looks about under slanting roofs, a sway of nine bars
//   build     a stage to a bar: the gaze goes up to the zenith, the leaves shut to needles and open again, the set moves on
//   drop      every leaf swells into a round window of star tracery and the roofs wind themselves into sevenfold roses
//   section   another lean, another key of colour
//
// ---- the six knobs ----------------------------------------------------------
//
//   PULSE    Leaf swell   how far bass, kick and snare move the leaves
//   TEXTURE  Lacework     plain great leaves .. leaves inlaid with leaves
//   FLOW     Wind         roofs in line and still .. roofs wound on each other, leaves blown about
//   TONE     Season       round the colours
//   BUILD    Leaf shape   needles .. broad round leaves
//   SPACE    Height       a close view of few leaves .. a wide view of many roofs
//
// Complexity (Morph) adds a round, Warp and Turbulence ripple the roofs, Spawn grows a second leaf across each, Fractal
// the lace, Front layer opens the near roofs and Back layer the far ones, Detail the number of roofs.
//
// Written from scratch; no code was taken from any published shader.

#define CA_TAU 6.2831853
#define CA_LAYERS 10
#define CA_ROUNDS 7
#define CA_BEAMS 7

vec3 gInk[12];
float gMt;        // the slow clock of the leaves' growth
float gPx;        // one pixel, as an angle
float gWide;      // how broad the leaves are
float gStir;
float gRounds;
vec2 gC;

mat2 caRot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

vec3 caInk(float t) {
    // Fixed reads and weights, no computed index: that is much quicker to compile.
    vec3 x = vec3(0.0, 4.0, 8.0) - fract(t) * 12.0;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x.x + k), 0.0), b = max(1.0 - abs(x.y + k), 0.0), c = max(1.0 - abs(x.z + k), 0.0);
    a.x += max(-x.z - 3.0, 0.0);
    return mat4x3(gInk[0], gInk[1], gInk[2], gInk[3]) * a + mat4x3(gInk[4], gInk[5], gInk[6], gInk[7]) * b + mat4x3(gInk[8], gInk[9], gInk[10], gInk[11]) * c;
}

/** A leaf from (0, -1) to (0, 1), w broad: two arcs that meet at its tips. As w goes the arcs hollow into a star's arm. */
float caLeaf(vec2 p, float w) {
    float r = (1.0 + w * w) / (2.0 * w);
    float arc = length(vec2(abs(p.x) + r - w, p.y)) - r;
    return arc;
}

/** How much light falls through the roof at q: the same set, three rounds deep and soft. */
float caGap(vec2 q) {
    q = q * 0.42 + vec2(0.31, 0.17);
    float s = 1.0;
    float e = 9.0;
    for (int i = 0; i < 4; i++) {
        float r2 = max(dot(q, q), 0.02);
        q = abs(q) / r2 - gC;
        s /= r2;
        e = min(e, abs(length(q) - 0.45) / sqrt(s));
    }
    return smoothstep(0.10, 0.03, e);
}

void main() {
    vec2 uv = growBirths2(view());
    float k0 = uKnob[0], k1 = uKnob[1], k2 = uKnob[2], k3 = uKnob[3], k4 = uKnob[4], k5 = uKnob[5];
    float live = clamp(SND_PRESENCE, 0.0, 1.0);
    float pulse = 2.0 * k0;
    float kick = sndShaped(clamp(SND_KICK_ENV, 0.0, 1.0)) * live;
    float snare = sndShaped(clamp(SND_SNARE_ENV, 0.0, 1.0)) * live;
    float hat = max(sndShaped(clamp(SND_HAT_ENV, 0.0, 1.0)), 0.7 * sndLevel(SND_TREBLE_ATT) - 0.3) * live;
    float bass = clamp(sndLevel(SND_BASS_ATT), 0.0, 1.2);
    float mids = clamp(sndLevel(SND_MID_ATT), 0.0, 1.2);
    float drop = SND_IN_DROP;
    float climb = SND_CLIMB;
    float place = SND_SECTION_GLIDE;
    float ph = clamp(SND_BAR_PHASE, 0.0, 1.0);
    float bars = SND_BAR_COUNT + ph * ph * (3.0 - 2.0 * ph);
    float bt = uSoundTimeSped.x, mt = uSoundTimeSped.y;
    gMt = 0.6 * mt + 0.4 * bt;

    float tone = 0.8 * (k3 - 0.5) + 0.015 * gMt + 0.21 * place + 0.06 * climb;
    for (int i = 0; i < 12; i++) {
        float t = float(i) / 12.0 + tone;
        vec3 c = 0.5 + 0.5 * cos(CA_TAU * (vec3(0.02, 0.30, 0.55) + t * vec3(1.0, 1.0, 1.0)));
        gInk[i] = mix(c * c, pal(t), mix(0.35, 0.85, clamp(uPalLutMix, 0.0, 1.0)));
    }

    gWide = mix(clamp(0.40 + 0.20 * (bass - 0.5) * pulse + 0.62 * (k4 - 0.5) + 0.12 * sin(1.57 * climb), 0.12, 0.8), 0.98, smoothstep(0.0, 0.8, drop));
    gRounds = 3.6 + 2.6 * k1 + 1.0 * clamp(uMorph, 0.0, 1.0);
    gStir = 0.40 * k2 * k2 + 0.4 * clamp(uWarp + uTurbulence, 0.0, 2.0);
    gC = vec2(0.72 + 0.10 * sin(0.11 * gMt + place), 0.60 + 0.10 * cos(0.13 * gMt) + 0.05 * sin(1.3 * climb));

    // The way up, and where the eye looks on it.
    float high = 0.55 * gMt + 0.55 * climb + 3.0 * drop;
    float lean = 0.42 + 0.48 * sin(0.7 * bars + 0.8 * place);
    lean *= 1.0 - 0.75 * smoothstep(0.5, 3.0, climb);
    lean = mix(lean, 0.12 * sin(0.4 * gMt), max(drop, 0.0));
    float turn = 0.23 * gMt + place + 0.5 * sin(0.45 * bars) + 0.4 * climb;
    vec3 ro = vec3(0.5 * cos(0.21 * gMt), 0.5 * sin(0.26 * gMt), high);
    vec3 rd = uCamBasis * normalize(vec3(uv, uCamFocal * mix(1.15, 0.65, k5) * (1.0 + 0.22 * sin(0.55 * bars + 1.0)) * mix(1.0, 0.75, drop)));
    rd.yz = caRot(lean) * rd.yz;
    rd.xy = caRot(turn) * rd.xy;
    gPx = 1.6 / (uResolution.y * uCamFocal);
    vec3 sun = normalize(vec3(0.22, 0.13, 1.0));

    float space = mix(1.7, 0.9, k5);
    float first = floor(ro.z / space) + 1.0;
    vec3 col = vec3(0.0);
    float thru = 1.0;
    float shade = 1.0;
    float front = 14.0 * (1.0 - kick);
    float up = max(rd.z, 0.02);
    // The trunks: three round pillars that stand through every roof.
    float trunkT = 1e3;
    vec3 trunkN = vec3(0.0);
    vec2 trunkQ = vec2(0.0);
    float trunkPx = 1.0;
    for (int i = 0; i < 3; i++) {
        float a = float(i) * 2.4 + 0.7;
        vec2 at = (2.1 + 0.9 * float(i)) * vec2(cos(a), sin(a)) * (1.0 + 0.6 * drop);
        float R = 0.42 + 0.10 * float(i);
        vec2 o = ro.xy - at;
        float A = max(dot(rd.xy, rd.xy), 1e-5);
        float t = 0.0;
        float rr = R;
        for (int j = 0; j < 3; j++) {
            float B = dot(o, rd.xy);
            float h = B * B - A * (dot(o, o) - rr * rr);
            if (h < 0.0) { t = 1e3; break; }
            t = (-B - sqrt(h)) / A;
            vec3 e = ro + rd * t;
            rr = R * (1.0 + 0.10 * sin(1.3 * e.z + 2.0 * float(i)));
        }
        if (t > 0.1 && t < trunkT) {
            trunkT = t;
            vec3 e = ro + rd * t;
            vec2 m = e.xy - at;
            trunkN = vec3(normalize(m), 0.0);
            trunkQ = vec2(atan(m.y, m.x) * 2.0 / 3.14159 * 1.5, e.z * 0.75);
            trunkPx = gPx * t / R / max(-dot(trunkN, rd), 0.15);
        }
    }
    for (int k = 0; k < CA_LAYERS; k++) {
        if (thru < 0.03) break;
        float id = first + float(k);
        float t = (id * space - ro.z) / up;
        if (trunkT < min(t, 40.0)) {
            // Bark: the set again, cut the other way, so its veins run up the pillar.
            vec2 z = trunkQ;
            z.y += 0.25 * sin(z.x * 2.0);
            z.y = abs(mod(z.y, 4.0) - 2.0);
            float s = 1.0, e = 9.0, m = 9.0, n = 0.0;
            for (int i = 0; i < 5; i++) {
                float r2 = max(dot(z, z), 1e-3);
                z = abs(z) / r2 - gC;
                s /= r2;
                float f = abs(z.x) / s;
                float w = trunkPx / 1.0;
                float l = smoothstep(0.02 + w, 0.0, f) * min(0.05 / (0.02 + w), 1.0);
                e = min(e, f);
                n = max(n, l);
                m = min(m, dot(z, z));
            }
            float ndv = clamp(-dot(trunkN, rd), 0.0, 1.0);
            float ring = exp(-0.6 * (trunkT - front) * (trunkT - front)) * kick * pulse;
            vec3 cc = caInk(0.62 + 0.25 * sqrt(m)) * (0.12 + 0.65 * ndv * exp(-7.0 * e));
            cc += caInk(0.15 + 0.2 * trunkQ.y) * n * (0.6 + 0.6 * mids + 1.2 * ring);
            cc += caInk(0.42) * pow(1.0 - ndv, 3.0) * 0.7;
            cc *= shade * (0.2 + 0.8 * exp(-0.12 * trunkT));
            float a = smoothstep(0.0, 0.10, ndv);
            col += thru * a * cc;
            thru *= 1.0 - a;
            trunkT = 1e3;
        }
        if (t > 40.0 || float(k) > 4.0 + uSteps / 16.0) break;
        vec2 q = ro.xy + rd.xy * t;
        float px = gPx * t / up;
        float gone = length(q - ro.xy);
        float near_ = smoothstep(0.10, 0.45, t);
        // Front layer opens the near roofs, Back layer the far ones; FLOW winds each a little against the last.
        q = ro.xy + caRot(0.55 * (k2 - 0.5) * t) * (q - ro.xy) * (1.0 - 0.35 * mix(uFrontLayer, uBackLayer, smoothstep(1.0, 5.0, t)));
        float far = exp(-0.10 * t);
        q += gStir * sin(q.yx * 1.3 + vec2(0.3, 0.2) * gMt + id);
        // The drop: every roof is wound to a rose about the way up.
        if (drop > 0.001) {
            float r = length(q - ro.xy);
            float a = atan(q.y - ro.y, q.x - ro.x + 1e-6) + drop * 0.5 * log(r + 0.05) + id * 0.4 * drop;
            float w = CA_TAU / 7.0;
            float f = abs(mod(a, w) - 0.5 * w);
            q = mix(q, vec2(cos(f), sin(f)) * r + vec2(0.0, 0.1), smoothstep(0.2, 0.8, drop));
        }
        vec2 z = caRot(id * 2.4 + 0.03 * gMt) * (q * 0.55) + vec2(0.37 * sin(id * 1.7 + 0.6), 0.31 * cos(id * 2.3 + 0.4));
        vec2 c = gC + 0.10 * vec2(sin(id * 1.9), cos(id * 2.7));
        float s = 0.55;
        float hue = 0.09 * id;
        for (int i = 0; i < CA_ROUNDS; i++) {
            if (float(i) >= gRounds) break;
            float r2 = max(dot(z, z), 1e-3);
            // The first round turns the plane inside out without folding it, so no roof is a mirror image of itself.
            z = (i == 0 ? z : abs(z)) / r2 - c;
            s /= r2;
            if (i == 0) continue;
            float fi = float(i);
            vec2 l = caRot(0.8 + fi * 1.1 + (0.05 + 0.40 * k2 * k2) * sin(0.5 * gMt + id + fi) + 0.5 * snare * pulse) * (z - vec2(0.42, -0.38));
            float size = 0.62;
            l /= size;
            float w = px * s / size;
            float fade = smoothstep(0.5, 0.12, w) * clamp(gRounds - fi, 0.0, 1.0);
            fade *= smoothstep(0.35, 0.80, s);   // no leaf so great that it is the whole roof
            if (fade <= 0.0) continue;
            float d = caLeaf(l, gWide);
            // Spawn: a second leaf grows across the first.
            if (uSpawn > 0.0) d = min(d, caLeaf(caRot(1.3) * (l + vec2(0.0, 0.7)) / 0.8, gWide) * 0.8 + 0.5 * (1.0 - uSpawn));
            float stem = abs(l.x) - 0.02 * (1.0 + smoothstep(0.0, 3.0, -l.y));
            float dd = min(d, stem);
            float a = smoothstep(w, -w, dd) * fade * near_;
            float halo = exp(-max(dd, 0.0) * 7.0) * 0.9 * fade * near_;
            if (a > 0.002) {
                float rib = smoothstep(0.03 + w, 0.0, abs(l.x));
                float v = (l.y + abs(l.x) * 1.3) * (3.0 + 13.0 * k1);
                float vw = clamp(w * 14.0, 0.1, 1.0);
                float vein = smoothstep(1.0 - vw - 0.12, 1.0, abs(fract(v) - 0.5) * 2.0) * min(0.2 / vw, 1.0);
                // TEXTURE and Fractal: between the veins the leaf is a roof of leaves again.
                float inlay = 0.0;
                float deep = clamp(1.6 * k1 - 0.8 + uFractal, 0.0, 1.0);
                if (deep > 0.0 && fi < 4.0) {
                    vec2 y = l * 1.6 + 0.2;
                    float g = 1.6;
                    float e = 9.0;
                    for (int j = 0; j < 4; j++) {
                        float y2 = max(dot(y, y), 1e-3);
                        y = abs(y) / y2 - c;
                        g /= y2;
                        e = min(e, abs(length(y) - 0.45) / g);
                    }
                    inlay = deep * smoothstep(0.03 + 1.5 * w, 0.0, e) * smoothstep(0.12, 0.03, w);
                }
                float edge = smoothstep(0.07 + 1.5 * w, 0.0, abs(d));
                float note = sndChroma(mod(fi * 5.0 + id, 12.0));
                float body = 0.5 + 0.5 * clamp(-d / gWide, 0.0, 1.0);
                float ring = exp(-0.6 * (t - front) * (t - front)) * kick * pulse;
                float h = hue + 0.13 * fi;
                vec3 ink = caInk(h + 0.12 * body);
                float side = 0.65 + 0.35 * sign(l.x);
                // The sun behind it: a leaf glows where the light is.
                float glow = 0.4 + 0.9 * pow(max(dot(rd, sun), 0.0), 6.0);
                vec3 cc = ink * mix(vec3(1.0), ink, 0.5) * (0.10 + 0.62 * body * side * glow);
                if (drop > 0.0) {
                    // A round window: a star of tracery in rings.
                    float rr = length(l);
                    float g = atan(l.y, l.x + 1e-5);
                    float star = rr * cos(mod(g + 0.2 * gMt, CA_TAU / 6.0) - CA_TAU / 12.0);
                    float e1 = abs(abs(fract(3.0 * star - 0.1 * gMt) - 0.5) - 0.25) / 3.0;
                    float e2 = abs(abs(fract(2.5 * rr) - 0.5) - 0.25) / 2.5;
                    float lace = smoothstep(0.03 + w, 0.0, min(e1, e2)) * min(0.05 / (0.03 + w), 1.0);
                    vec3 rose = mix(ink, caInk(h + 0.5), smoothstep(0.25 - w - 0.04, 0.25 + w + 0.04, abs(fract(3.0 * star - 0.1 * gMt) - 0.5))) * (0.10 + 0.35 * glow * body) + caInk(h + 0.35) * lace * (0.5 + note);
                    cc = mix(cc, rose, drop);
                    vein *= 1.0 - drop;
                    rib *= 1.0 - drop;
                }
                cc += caInk(h + 0.38) * inlay * (0.35 + 0.5 * mids);
                cc += caInk(h + 0.30) * (0.35 * vein + 0.7 * rib) * (0.4 + 0.9 * note);
                cc += caInk(h + 0.45) * edge * (0.75 + 1.2 * hat + 1.8 * ring);
                cc *= shade;
                cc = mix(caInk(0.5 + hue) * 0.10, cc, far * 0.9 + 0.1);
                col += thru * a * cc;
                thru *= 1.0 - a;
            }
            shade *= 1.0 - halo * 0.5;
        }
        shade = mix(shade, 1.0, 0.5);
    }
    // The sky over all of it.
    vec3 w = rd * 2.0;
    for (int i = 0; i < 3; i++) w += 0.5 * sin(w.yzx * 1.6 + vec3(0.0, 2.1, 4.2) + 0.15 * gMt);
    float sd = max(dot(rd, sun), 0.0);
    col += thru * (caInk(0.5 + 0.1 * w.x) * (0.12 + 0.3 * abs(fract(w.y * 1.5) - 0.5)) + caInk(0.62) * pow(sd, 12.0) * 0.6 + pow(sd, 90.0) * 1.0);
    // Light that falls through the gaps.
    float light = 0.0;
    for (int i = 0; i < CA_BEAMS; i++) {
        float t = (float(i) + 0.5) * 1.1;
        vec3 p = ro + rd * t;
        light += caGap(p.xy - sun.xy / sun.z * p.z) * exp(-0.14 * t);
    }
    col += caInk(0.58) * light * (0.05 + 0.09 * bass * pulse) * (0.5 + 1.4 * pow(sd, 3.0));

    col *= 0.5 + 0.5 * clamp(uIntensity, 0.0, 2.0);
    col = max(mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.2), 0.0);
    col = 1.0 - exp(-1.7 * col);
    col = mix(col, col * col * (3.0 - 2.0 * col), 0.6);
    fragColor = vec4(grade(col), 1.0);
}
