#version 300 es
// One spark, added to the scene: a streak of light with a hot head, or a splinter of the surface that glints.
precision highp float;
in vec3 vShape;   // across and along, -1..1; 0 a streak, 1 a splinter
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
    } else {
        // A long kite, its rim brighter than its face.
        float rim = 1.0 - abs(x) - abs(y);
        float soft = fwidth(rim) + 1.0e-4;
        light = smoothstep(0.0, soft, rim) * (0.55 + 0.75 * (1.0 - smoothstep(0.0, 0.25 + soft, rim)));
    }
    fragColor = vec4(col * light * vColour.a, 0.0);
}
