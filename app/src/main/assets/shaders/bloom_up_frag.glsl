#version 300 es
precision highp float;
precision highp sampler2D;
// Glow's blur, going up (core/viz/passes/BloomPass): the dual filter's eight taps of the smaller level, blended half
// and half over the level above (alpha 0.5), so the sum of the levels never clips.
in vec2 vUv;
out vec4 fragColor;

uniform sampler2D uSource;
uniform vec2 uTexel;  // one source texel

void main() {
    vec3 sum = texture(uSource, vUv + vec2(-uTexel.x * 2.0, 0.0)).rgb;
    sum += texture(uSource, vUv + vec2(uTexel.x * 2.0, 0.0)).rgb;
    sum += texture(uSource, vUv + vec2(0.0, -uTexel.y * 2.0)).rgb;
    sum += texture(uSource, vUv + vec2(0.0, uTexel.y * 2.0)).rgb;
    sum += texture(uSource, vUv + vec2(-uTexel.x, uTexel.y)).rgb * 2.0;
    sum += texture(uSource, vUv + vec2(uTexel.x, uTexel.y)).rgb * 2.0;
    sum += texture(uSource, vUv + vec2(uTexel.x, -uTexel.y)).rgb * 2.0;
    sum += texture(uSource, vUv + vec2(-uTexel.x, -uTexel.y)).rgb * 2.0;
    fragColor = vec4(sum / 12.0, 0.5);
}
