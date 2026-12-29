#version 300 es
// One flying particle (flying_vert): a capsule of light. In focus it has a bright core that falls off; out of focus it is
// an even disc with a slightly brighter rim, as a lens draws one. Laid on with a screen blend.
precision highp float;
in vec2 vAt;
flat in float vLong;
flat in float vSoft;
flat in vec3 vColour;
out vec4 fragColor;
void main() {
    float d = length(vec2(max(abs(vAt.x) - vLong, 0.0), vAt.y));
    if (d >= 1.0) { discard; }
    // The core goes white, the glow round it keeps the colour.
    float glow = (1.0 - d) * (1.0 - d);
    float core = 1.0 - smoothstep(0.10, 0.36, d);
    vec3 sharp = vColour * (0.55 * glow + core) + vec3(dot(vColour, vec3(0.333)) * 0.55 * core);
    float disc = (1.0 - smoothstep(0.82, 1.0, d)) * (0.55 + 0.35 * d * d);
    // The trace thins toward its tail.
    float tail = vLong > 0.01 ? mix(0.25, 1.0, clamp((vAt.x + vLong) / (2.0 * vLong), 0.0, 1.0)) : 1.0;
    fragColor = vec4(clamp(mix(sharp, vColour * disc * 0.7, vSoft) * tail, 0.0, 1.0), 1.0);
}
