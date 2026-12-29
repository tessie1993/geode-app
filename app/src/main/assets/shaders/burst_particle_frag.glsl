#version 300 es
// A small lit bead with a soft halo. The bead covers what is behind it and the halo only adds light (premultiplied),
// so a dense cloud stays a cloud of dots in the palette's colours and never burns out to white.
//#include lib_particle_common
precision highp float;
flat in vec4 vTint;
flat in float vHot;
uniform float uShape;
uniform float uGlow;
uniform float uBrightness;
out vec4 fragColor;
void main() {
    vec2 q = gl_PointCoord * 2.0 - 1.0;
    // lib_particle_common's shapes have radius PT_SHAPE_R; here that is 1 / 2.2 of the sprite.
    vec2 p = q * (PT_SHAPE_R * 2.2);
    float d = ptShapeField(vec2(p.x, -p.y), uShape);
    float aa = max(fwidth(d), 1.0e-4);
    float bead = 1.0 - smoothstep(-aa, aa, d);
    float r2 = dot(q, q);
    float halo = max(1.0 - r2, 0.0);
    halo *= halo * halo;
    float core = clamp(1.0 - 3.6 * dot(q, q), 0.0, 1.0);
    vec3 col = mix(vTint.rgb, vec3(1.0), (0.12 + 0.38 * vHot) * core);
    vec3 light = col * bead * (0.80 + 0.35 * vHot) + vTint.rgb * halo * uGlow * (0.16 + 0.22 * vHot);
    fragColor = vec4(light * (vTint.a * uBrightness), bead * vTint.a * 0.85);
}
