#version 300 es
// Crystal Tumble's pieces and columns. A piece is glass with a thin film on it: the marble bent through it and split,
// the marble mirrored on it, bands of colour that slide over it as it turns, the key light, and the glow of its last
// knock. Soft sound makes it a smooth drop, hard sound a cut and hammered stone. A column is dark stone that its part of
// the spectrum runs through: out over the top and down the sides, so the last second can be read off it.
precision highp float;
precision highp sampler2D;
precision highp sampler2DShadow;
in vec3 vView;
in vec3 vShade;
in vec3 vOwn;
in float vRim;
in float vDown;
flat in vec3 vNormal;
flat in vec4 vLook;
uniform float uHueRange;
uniform float uColorShift;
uniform float uPalBase;
uniform float uPalRange;
//#include lib_palette
//#include lib_dream
uniform sampler2D uDream;               // dream() in every direction
uniform sampler2DShadow uShadowTex;
uniform float uShadowTexel;             // 0 without a shadow picture
uniform mat3 uBasis;
uniform vec3 uKeyDir;                   // to the light, in the world
uniform vec3 uKey;                      // its colour
uniform vec3 uRim;
uniform float uGlow;
uniform float uStone;                   // 1 for the columns
uniform float uSpikes;                  // 0..1, smooth to sharp
uniform float uRough;                   // 0..1, polished to hammered
uniform float uShine;                   // 0..1, how strongly the film lights up
uniform float uSplit;                   // how far the glass splits the colours, 0 for not at all
out vec4 fragColor;
float lightReaching() {
    if (uShadowTexel <= 0.0 || any(lessThan(vShade, vec3(0.0))) || any(greaterThan(vShade, vec3(1.0)))) return 1.0;
    float r = 0.8 * uShadowTexel;
    return 0.25 * (texture(uShadowTex, vShade + vec3(-r, -r, 0.0)) + texture(uShadowTex, vShade + vec3(r, -r, 0.0)) +
                   texture(uShadowTex, vShade + vec3(-r, r, 0.0)) + texture(uShadowTex, vShade + vec3(r, r, 0.0)));
}
vec3 field(vec3 way) { return textureLod(uDream, dreamPlace(way), 0.0).rgb; }
void main() {
    vec3 n = normalize(vNormal);
    vec3 eye = normalize(uBasis * vView);        // from the eye, in the world
    if (uStone < 0.5) {
        n = normalize(mix(n, normalize(vOwn), 0.80 * (1.0 - uSpikes) * (1.0 - 0.6 * uRough)));
        vec3 q = vOwn * 8.0 + 1.9 * sin(vOwn.zxy * 5.3 + 4.0 * vLook.x) + 1.1 * sin(vOwn.yzx * 11.0);
        n = normalize(n + uRough * 0.38 * sin(q.yzx + 1.3 * sin(q.zxy)));
    }
    float facing = max(-dot(n, eye), 0.0);
    float lit = max(dot(n, uKeyDir), 0.0) * lightReaching();
    float sky = 0.5 + 0.5 * n.y;
    float graze = 1.0 - facing;
    float edge = graze * graze * graze;
    vec3 mirror = reflect(eye, n);
    float shine = max(dot(mirror, uKeyDir), 0.0);
    shine *= shine;
    shine *= shine;
    shine *= shine;
    shine *= shine;
    float wide = max(fwidth(vRim), 1.0e-4);
    float line = smoothstep(1.0 - 1.6 * wide, 1.0 - 0.3 * wide, vRim);
    float heat = vLook.y;
    vec3 col;
    float solid = 1.0;
    if (uStone > 0.5) {
        float top = step(0.5, n.y);
        vec3 own = pal(vLook.x + uHue);
        col = (uKey * 0.07 + own * 0.05) * vLook.z * (1.15 * lit + 0.16 * sky) + uRim * edge * 0.05 * (1.0 - top);
        col += uKey * (0.10 * shine * lit + 0.05 * line * (0.3 + lit));
        // Its sound as it was: now in the middle of the top, a quarter of a second ago at its rim, a second ago far down.
        float gone = mix(0.24 + 1.15 * max(vDown, 0.0), 0.24 * vRim, top);
        float heard = pastAt(vLook.w, gone);
        vec3 run = pal(vLook.x + uHue + 0.30 * gone);
        col += run * uGlow * heard * mix(0.95 * exp(-1.9 * max(vDown, 0.0)), 0.80, top);
        col += run * line * (0.05 + 0.55 * heat) * mix(exp(-6.0 * max(vDown, 0.0)), 1.0, top);
        // The dish has no underside: its columns sink into the dark.
        solid = 1.0 - smoothstep(0.16, 0.95, vDown);
        col *= solid;
    } else {
        // Hard glass shows where its faces meet, soft glass does not.
        line *= 0.15 + 0.85 * uSpikes;
        // The film: thicker towards the middle of a face, and longer to cross at a slant, so its colour runs in bands that
        // slide as the piece turns.
        float film = (0.9 + 1.5 * uFine) * (0.95 * graze + 0.30 * vRim * uSpikes) + uHue;
        vec3 own = pal(vLook.x + uHue);
        vec3 sheen = pal(vLook.x + film);
        vec3 inside;
        float bent = 0.70;
        if (uSplit > 0.0) {
            inside.r = field(refract(eye, n, bent - uSplit)).r;
            inside.g = field(refract(eye, n, bent)).g;
            inside.b = field(refract(eye, n, bent + uSplit)).b;
        } else {
            inside = field(refract(eye, n, bent));
        }
        // Thick in the middle, so dark there, and clearer towards the edges, as a cut stone is.
        float clear = 0.40 + 0.75 * graze;
        col = mix(own, sheen, 0.45) * (0.05 + 0.42 * lit + 0.10 * sky) * clear * vLook.z;
        col += inside * (0.75 + 0.9 * own) * (0.55 + 0.45 * facing);
        col += (field(mirror) * 1.3 + sheen * (0.30 + 0.55 * uShine)) * (0.10 + 0.90 * edge);
        col += uKey * shine * (0.25 + 0.75 * lit) * 0.75;
        col += mix(sheen, vec3(1.0), 0.15) * line * (0.22 + 0.25 * sky);
        col += mix(own, sheen, 0.35) * uGlow * heat * (0.30 + 0.65 * line + 0.55 * edge + 0.40 * heat * facing);
    }
    fragColor = vec4(col, solid);
}
