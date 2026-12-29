// lib_rig: stage dressing any raymarched or ray-traced style can hang in its own space: neon tubes, slack cables,
// sparks, spikes that stand as tall as a band is loud, light shafts, contour lines and sliced slabs.
// Include it after lib_scene_uniforms.
//
// Everything is worked out from the ray itself (its nearest approach to a line or a point), nothing is marched, so a
// style pays for what it calls and no more. All of it takes `far`, how far the ray runs before it meets the style's own
// surface, and draws only what is nearer. `px` is how wide a pixel is at distance 1: a thing thinner than a pixel is
// drawn a pixel wide and dimmer, so it does not crawl.
//
// Light here follows levels and envelopes the caller hands in; none of it covers the whole picture at once, so a hit
// can never flash the frame. Nothing here turns or shakes the view: the camera rig does that, and keeps to Motion and
// reduced motion. Only rigSlab slides strips of the picture sideways, so hand it little. Written from scratch, after the ideas in audio-driven Houdini scenes.

float rigHash(float n) { return fract(sin(n * 12.9898 + 4.1414) * 43758.5453); }

/** A direction on the ball, the i-th of n spread evenly. */
vec3 rigSpread(float i, float n) {
    float y = 1.0 - 2.0 * (i + 0.5) / n, a = 2.3999632 * i, r = sqrt(max(1.0 - y * y, 0.0));
    return vec3(r * cos(a), y, r * sin(a));
}

/** Where a ray comes nearest to the segment a..b: x how near, y how far along the ray, z how far along the segment, 0..1. */
vec3 rigNear(vec3 ro, vec3 rd, vec3 a, vec3 b) {
    vec3 u = b - a, w = ro - a;
    float uu = max(dot(u, u), 1.0e-8), ud = dot(u, rd), uw = dot(u, w), dw = dot(rd, w);
    float s = clamp((uw - ud * dw) / max(uu - ud * ud, 1.0e-6 * uu), 0.0, 1.0);
    float t = max(s * ud - dw, 0.0);
    s = clamp((uw + t * ud) / uu, 0.0, 1.0);
    return vec3(length(w + rd * t - u * s), t, s);
}

/** A neon tube from a to b, w thick: a white-hot core in a coloured haze. lit 0 is a dead tube, 1 a bright one. at: how far away it is. */
vec3 rigTube(vec3 ro, vec3 rd, float far, vec3 a, vec3 b, float w, float px, vec3 dye, float lit, out float at) {
    vec3 k = rigNear(ro, rd, a, b);
    at = k.y;
    float t = max(k.y, 0.05), wide = max(w, px * t);
    float seen = smoothstep(far, far - 4.0 * w, k.y) * smoothstep(0.05, 0.5, k.y);
    float core = smoothstep(wide + px * t, max(wide - px * t, 0.0), k.x) * w / wide;
    float haze = w / (w + 0.9 * max(k.x - w, 0.0));
    vec3 c = mix(dye, vec3(1.0), 0.65 * lit) * core * (0.10 + 1.7 * lit) + dye * haze * haze * 0.75 * lit;
    return c * seen;
}

/** A slack cable from a to b, hanging by `sag` in its middle: xyz its light, w how much it covers. at: how far away it is.
 *  A bead of light sits `bead` of the way along it, coming up at one end and going out at the other (below 0: none). */
vec4 rigCable(vec3 ro, vec3 rd, float far, vec3 a, vec3 b, vec3 sag, float w, float px, vec3 dye, float bead, out float at) {
    // The whole cable lies within half its sag of the line half way down it: most rays are done here.
    vec3 best = rigNear(ro, rd, a + 0.5 * sag, b + 0.5 * sag), was = a;
    at = best.y;
    if (best.x > 0.5 * length(sag) + 14.0 * max(w, px * best.y)) return vec4(0.0);
    best = vec3(1.0e3, 1.0e3, 0.0);
    for (int i = 1; i <= 5; i++) {
        float s = float(i) * 0.2;
        vec3 now = mix(a, b, s) + sag * 4.0 * s * (1.0 - s), k = rigNear(ro, rd, was, now);
        if (k.x < best.x) best = vec3(k.xy, s - 0.2 + 0.2 * k.z);
        was = now;
    }
    at = best.y;
    float t = max(best.y, 0.05), wide = max(w, px * t);
    float seen = smoothstep(far, far - 4.0 * w, best.y) * smoothstep(0.05, 0.4, best.y);
    float on = smoothstep(wide + px * t, max(wide - px * t, 0.0), best.x) * w / wide * seen;
    float run = smoothstep(0.0, 0.1, bead) * smoothstep(1.0, 0.9, bead) * exp(-220.0 * (best.z - bead) * (best.z - bead));
    float rim = clamp(best.x / wide, 0.0, 1.0);
    vec3 c = dye * (0.42 + 0.60 * rim * rim) * on + (dye + 0.35) * run * (on + 0.35 * seen * w / (w + 3.0 * best.x));
    return vec4(c, on);
}

/** Sparks thrown off a ball of radius r round `heart`, out to `reach`, bending down as they go. clock carries them on. */
vec3 rigSparks(vec3 ro, vec3 rd, float far, vec3 heart, float r, float reach, float clock, float px, vec3 dye, float on) {
    vec3 sum = vec3(0.0), v0 = heart - ro;
    float m = dot(v0, rd), all = r + 1.55 * reach;
    if (on <= 0.01 || dot(v0, v0) - m * m > all * all) return sum;
    for (int i = 0; i < 20; i++) {
        float fi = float(i), life = clock * (0.35 + 0.30 * rigHash(fi + 7.0)) + rigHash(fi), age = fract(life);
        vec3 way = rigSpread(mod(fi * 7.0 + 13.0 * floor(life), 97.0), 97.0);
        vec3 v = v0 + way * (r + reach * age * (1.6 - 0.6 * age)) - vec3(0.0, 0.55 * reach * age * age, 0.0);
        float t = dot(v, rd);
        if (t < 0.05 || t > far) continue;
        float d = sqrt(max(dot(v, v) - t * t, 0.0)), w = 0.016 * (1.0 - 0.6 * age), wide = max(w, 1.2 * px * t);
        float dim = w / wide;
        sum += mix(dye, vec3(1.0), 0.6 * (1.0 - age)) * (smoothstep(wide * 1.6, 0.0, d) * dim * 2.2 + 0.30 * exp(-d / (2.5 * wide)) * dim) * (1.0 - age) * smoothstep(0.0, 0.06, age);
    }
    return sum * on;
}

/** Thin spikes standing out of a ball of radius r, each as tall as its own band of the spectrum. */
vec3 rigSpikes(vec3 ro, vec3 rd, float far, vec3 heart, float r, float tall, float px, vec3 dye, vec3 tip) {
    vec3 sum = vec3(0.0), v0 = heart - ro;
    float m = dot(v0, rd), all = r + tall;
    if (tall <= 0.01 || dot(v0, v0) - m * m > all * all) return sum;
    // The spread of rigSpread(i, 40), turned on by the golden angle each time.
    const mat2 GOLD = mat2(-0.7373689, 0.6754903, -0.6754903, -0.7373689);
    vec2 c = vec2(1.0, 0.0);
    for (int i = 0; i < 40; i++) {
        float y = 1.0 - (float(i) + 0.5) / 20.0;
        vec2 q = sqrt(1.0 - y * y) * c;
        vec3 way = vec3(q.x, y, q.y), cr = cross(rd, way);
        c = GOLD * c;
        // Too far from the line it stands on to be seen: before the sound is read.
        float o = dot(v0, cr);
        if (o * o > 0.0225 * dot(cr, cr)) continue;
        float band = clamp(sndSpectrum(0.04 + 0.86 * rigHash(float(i) + 3.0)), 0.0, 1.0), h = tall * band;
        if (h < 0.01) continue;
        vec3 k = rigNear(ro, rd, heart + way * r, heart + way * (r + h));
        if (k.y > far || k.y < 0.05) continue;
        float w = 0.013 * (1.0 - 0.75 * k.z), wide = max(w, px * k.y);
        sum += mix(dye, tip, k.z * k.z) * (smoothstep(wide * 1.8, 0.2 * wide, k.x) * w / wide + 0.07 * exp(-k.x / (4.0 * wide))) * (0.40 + 1.1 * k.z) * smoothstep(0.15, 0.6, k.y);
    }
    return sum;
}

/** Shafts of light coming down from `lamp`: how much of them the ray goes through before `far`. turn walks them round. */
float rigShafts(vec3 ro, vec3 rd, float far, vec3 lamp, float deep, float turn) {
    float sum = 0.0, mid = max(dot(lamp - vec3(0.0, 0.5 * deep, 0.0) - ro, rd), 0.0);
    float t0 = max(mid - 0.8 * deep, 0.0), t1 = min(mid + 0.8 * deep, far);
    if (t1 <= t0) return 0.0;
    for (int i = 0; i < 6; i++) {
        vec3 q = ro + rd * mix(t0, t1, (float(i) + 0.5) / 6.0) - lamp;
        float down = -q.y / deep;
        if (down <= 0.0) continue;
        float out_ = length(q.xz) / (0.12 * deep + 0.75 * max(-q.y, 0.0)), a = atan(q.z, abs(q.x) < 1.0e-5 ? 1.0e-5 : q.x);
        float comb = 0.5 + 0.5 * sin(5.0 * a + turn + 1.5 * sin(3.0 * a - 0.7 * turn));
        sum += comb * comb * exp(-2.0 * out_ * out_) * exp(-1.4 * down);
    }
    return sum * (t1 - t0) / (6.0 * deep);
}

/** Contour lines: slices through a body at height h, n of them to a unit; wide is how much of h a pixel spans. 0..1. */
float rigContour(float h, float n, float thick, float wide) {
    float l = abs(fract(h * n) - 0.5) / n, w = max(thick, wide);
    return smoothstep(w * 1.7, w * 0.3, l) * min(1.0, thick / w) * smoothstep(0.7, 0.2, wide * n);
}

/** The picture cut in slabs that slide sideways: how far the slab at height y slides. `hit` picks which, on how far. */
float rigSlab(float y, float hit, float on) {
    float id = floor(y * 9.0) + 31.0 * mod(hit, 64.0), pick = rigHash(id);
    return on * step(0.62, pick) * (rigHash(id + 0.5) - 0.5);
}
