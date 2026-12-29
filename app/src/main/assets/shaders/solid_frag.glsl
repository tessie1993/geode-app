#version 300 es
// Crystal Tumble's pieces and columns. A piece is cut glass over a dark heart: the key light on its faces, the same
// light bent through it, a rim from behind, and the glow of its last collision along its edges and inside. A column is
// dark stone whose top carries its band's light. Both light and shadow turn with the eye.
precision highp float;
precision highp sampler2DShadow;
in vec3 vWorld;
in vec3 vView;
in vec3 vShade;
in float vRim;
in float vDown;
flat in vec3 vNormal;
flat in vec4 vLook;
uniform sampler2DShadow uShadowTex;
uniform float uShadowTexel;             // 0 without a shadow picture
uniform mat3 uBasis;
uniform vec3 uKeyDir;                   // to the light, in the world
uniform vec3 uKey;                      // its colour
uniform vec3 uRim;
uniform float uGlow;
uniform float uStone;                   // 1 for the columns
out vec4 fragColor;
float lightReaching() {
    if (uShadowTexel <= 0.0 || any(lessThan(vShade, vec3(0.0))) || any(greaterThan(vShade, vec3(1.0)))) return 1.0;
    float r = 0.8 * uShadowTexel;
    return 0.25 * (texture(uShadowTex, vShade + vec3(-r, -r, 0.0)) + texture(uShadowTex, vShade + vec3(r, -r, 0.0)) +
                   texture(uShadowTex, vShade + vec3(-r, r, 0.0)) + texture(uShadowTex, vShade + vec3(r, r, 0.0)));
}
void main() {
    vec3 n = normalize(vNormal);
    vec3 eye = normalize(uBasis * vView);        // from the eye, in the world
    float facing = max(-dot(n, eye), 0.0);
    float sun = max(dot(n, uKeyDir), 0.0);
    float lit = sun * lightReaching();
    float sky = 0.5 + 0.5 * n.y;
    float graze = 1.0 - facing;
    graze *= graze * graze;
    float shine = max(dot(reflect(eye, n), uKeyDir), 0.0);
    shine *= shine;
    shine *= shine;
    shine *= shine;
    float wide = max(fwidth(vRim), 1.0e-4);
    float line = smoothstep(1.0 - 1.6 * wide, 1.0 - 0.3 * wide, vRim);
    float heat = vLook.a;
    vec3 own = vLook.rgb;
    vec3 col;
    float solid = 1.0;
    if (uStone > 0.5) {
        float top = step(0.5, n.y);
        vec3 stone = uKey * 0.10 + own * 0.05;
        col = stone * (1.15 * lit + 0.16 * sky) + uRim * graze * 0.05 * (1.0 - top);
        col += uKey * (0.10 * shine * lit + 0.05 * line * (0.3 + lit));
        // The band's light: a ring on the top that fills inward as the column rises, and spills down its sides.
        float ring = smoothstep(0.55, 1.0, vRim);
        float spill = exp(-9.0 * max(vDown, 0.0));
        col += own * uGlow * heat * mix(0.55 * spill, 0.10 + 0.75 * ring * ring + 0.35 * line, top);
        // The dish has no underside: its columns sink into the dark.
        solid = 1.0 - smoothstep(0.10, 0.62, vDown);
        col *= solid;
    } else {
        // The light that goes in at the far side and comes out here, bent as glass bends it.
        vec3 inside = refract(eye, n, 0.66);
        float through = max(dot(inside, uKeyDir), 0.0);
        through *= through;
        float depth = abs(dot(inside, n));
        // Thick in the middle, so dark there, and clearer towards the edges, as a cut stone is.
        float clear = 0.42 + 0.70 * vRim * vRim;
        vec3 body = own * (0.10 + 0.66 * lit + 0.13 * sky) * (0.45 + 0.55 * depth) * clear;
        col = body + own * (0.55 * through * through + 0.10 * through);
        col += uRim * graze * 0.55 + uKey * shine * (0.25 + 0.75 * lit) * 0.85;
        col += (own * 0.30 + uKey * 0.10) * line * (0.35 + 0.65 * sky);
        col += own * uGlow * heat * (0.40 + 0.75 * line + 0.55 * graze + 0.45 * heat * depth);
    }
    fragColor = vec4(col, solid);
}
