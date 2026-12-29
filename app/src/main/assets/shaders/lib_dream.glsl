// Crystal Tumble's marble of colour: what stands behind the crystals and what is seen through them. Every direction from
// the dish belongs to a place in the spectrum, by a slowly streaming marbling, and to a moment of the last seconds, by
// how far it is from the dish: so the sound runs outward along its own veins, the deep ones apart from the high ones.
// Needs lib_palette. What each uniform is moved by stands in sound_nodes/styles/crystal_tumble.json.
uniform sampler2D uPast;        // the last seconds of the columns: x their place, y time, going round (TumbleScene)
uniform float uPastAt;          // where now is in it, rows
uniform vec3 uFocus;            // from the eye to the dish
uniform vec3 uFieldAt;          // how far in the marble the eye is
uniform float uFlow;            // how far it has streamed
uniform float uBend;            // -1..1, how it is wrung round the dish
uniform float uBroad;           // 0..1, how large and deep its folds are
uniform float uFine;            // 0..1, how many fine veins it has
uniform float uHue;             // turns
// How loud a place (0..1, low to high) was `seconds` ago.
float pastAt(float place, float seconds) {
    float back = clamp(seconds * 60.0, 0.0, 124.0);
    return texture(uPast, vec2((clamp(place, 0.0, 1.0) * 60.0 + 0.5) / 64.0, (uPastAt - back) / 128.0)).r;
}
vec3 dream(vec3 d) {
    float ahead = clamp(dot(d, uFocus), -1.0, 1.0);
    float away = acos(ahead);
    // Wrung about the way to the dish, more the further out.
    float a = uBend * (0.25 + 1.35 * away);
    vec3 p = d * cos(a) + cross(uFocus, d) * sin(a) + uFocus * ahead * (1.0 - cos(a));
    p = p * mix(1.75, 1.05, uBroad) + uFieldAt;
    float fold = 0.45 + 0.80 * uBroad;
    p += 0.62 * fold * sin(p.yzx * 1.7 + vec3(0.0, 1.9, 3.7) + uFlow * vec3(0.23, 0.17, 0.20));
    p += 0.44 * fold * sin(p.zxy * 2.9 + vec3(2.1, 0.4, 5.2) - uFlow * vec3(0.19, 0.29, 0.13));
    p += 0.26 * fold * sin(p.yzx * 5.1 + vec3(4.4, 2.6, 0.9) + uFlow * vec3(0.37, 0.11, 0.31));
    p += 0.085 * uFine * sin(p.zxy * 11.3 + vec3(1.2, 5.1, 3.3) - uFlow * vec3(0.41, 0.53, 0.29));
    float vein = 0.5 + 0.5 * sin(1.5 * p.x + 1.2 * p.y - 1.1 * p.z);
    float depth = 0.5 + 0.5 * sin(1.9 * p.z + 1.3 * p.x + 0.7 * p.y);
    float heard = pastAt(vein, 0.03 + 0.95 * away + 0.10 * depth);
    heard *= 2.0 - heard;
    float x = vein * (3.0 + 11.0 * uFine) + 0.9 * depth;
    float wide = max(fwidth(x), 1.0e-3);
    float line = 1.0 - smoothstep(0.05, 0.05 + 1.5 * wide, abs(fract(x) - 0.5));
    line *= clamp(0.5 / wide, 0.0, 1.0);
    float hollow = 0.30 + 0.70 * depth * depth;
    float t = vein * 0.8 + 0.25 * away + uHue;
    vec3 col = pal(t) * hollow * (0.20 + 0.85 * heard);
    col += pal(t + 0.42) * line * (0.12 + 0.95 * heard) * (0.35 + 0.65 * hollow);
    return col;
}
// The whole sphere of directions on a square (octahedral), its edges under the dish.
vec3 dreamWay(vec2 uv) {
    vec2 e = uv * 2.0 - 1.0;
    vec3 v = vec3(e.x, 1.0 - abs(e.x) - abs(e.y), e.y);
    if (v.y < 0.0) v.xz = (1.0 - abs(v.zx)) * vec2(v.x < 0.0 ? -1.0 : 1.0, v.z < 0.0 ? -1.0 : 1.0);
    return normalize(v);
}
vec2 dreamPlace(vec3 d) {
    d /= abs(d.x) + abs(d.y) + abs(d.z);
    vec2 e = d.y >= 0.0 ? d.xz : (1.0 - abs(d.zx)) * vec2(d.x < 0.0 ? -1.0 : 1.0, d.z < 0.0 ? -1.0 : 1.0);
    return e * 0.5 + 0.5;
}
