#version 300 es
// One spark, added to the scene: a streak of light with a hot head, a splinter of the surface that glints, a soft mote or a
// bubble with a bright rim.
precision highp float;
in vec3 vShape;   // across and along, -1..1; which one, as SparkBursts.hpp's Shape
in vec4 vColour;
out vec4 fragColor;
void main() {
    float x = vShape.x, y = vShape.y;
    vec3 col = vColour.rgb;
    float light;
    if (vShape.z < 0.5) {
        // Thin at the tail, full at the head, gone at every edge of its quad.
        float body = exp(-5.0 * x * x) - 0.0067;
        float head = 0.5 + 0.5 * y;
        light = body * head * head * (1.0 - smoothstep(0.75, 1.0, y));
        col = mix(col, vec3(1.0), 0.55 * smoothstep(0.35, 0.9, light));
        light *= 1.6;
    } else if (vShape.z > 1.5) {
        float r = length(vec2(x, y)), edge = 1.0 - smoothstep(0.82, 1.0, r);
        if (vShape.z < 2.5) {
            // A small core in a wide, weak glow.
            light = edge * (exp(-14.0 * r * r) + 0.22 * (1.0 - r) * (1.0 - r));
            col = mix(col, vec3(1.0), 0.5 * exp(-24.0 * r * r));
        } else {
            // A thin film: the rim, and the light's own spot on its upper left.
            float rim = r / 0.86, spot = length(vec2(x + 0.34, y - 0.38));
            light = edge * (0.75 * smoothstep(0.55, 1.0, rim) * (1.0 - smoothstep(1.0, 1.12, rim)) + 0.05 + 0.8 * exp(-60.0 * spot * spot));
        }
    } else {
        // A long kite, its rim brighter than its face.
        float rim = 1.0 - abs(x) - abs(y);
        float soft = fwidth(rim) + 1.0e-4;
        light = smoothstep(0.0, soft, rim) * (0.55 + 0.75 * (1.0 - smoothstep(0.0, 0.25 + soft, rim)));
    }
    // The alpha is half the light (SparkBursts.cpp).
    fragColor = vec4(col * light * 2.0 * vColour.a, 0.0);
}
