#version 300 es
precision highp float;
precision highp sampler2D;
// Glow's blur, going down (core/viz/passes/BloomPass): the dual filter's five taps into a target half the size
// (Marius Bjorge, "Bandwidth-efficient rendering", SIGGRAPH 2015).
in vec2 vUv;
out vec4 fragColor;

uniform sampler2D uSource;
uniform vec2 uTexel;  // one source texel

void main() {
    vec3 sum = texture(uSource, vUv).rgb * 4.0;
    sum += texture(uSource, vUv - uTexel).rgb;
    sum += texture(uSource, vUv + uTexel).rgb;
    sum += texture(uSource, vUv + vec2(uTexel.x, -uTexel.y)).rgb;
    sum += texture(uSource, vUv - vec2(uTexel.x, -uTexel.y)).rgb;
    fragColor = vec4(sum * 0.125, 1.0);
}
