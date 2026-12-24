#version 300 es
precision highp float;
precision highp sampler2D;
// Glow, first step (core/viz/passes/BloomPass): the frame's bright parts at a quarter of the render size. Reads the
// scene textures the composite is about to draw (the outgoing and the layer at the weight they show), in their own
// uv. Four bilinear taps cover the 4 x 4 texels under one output pixel.
in vec2 vUv;
out vec4 fragColor;

uniform sampler2D uTexA;
uniform sampler2D uTexB;
uniform sampler2D uTexL;
uniform float uProgress;  // the incoming picture's share of uTexA against uTexB
uniform float uLayerMix;  // how much of uTexL shows, 0 with no layer
uniform vec2 uTexel;      // one source texel

vec3 pictureAt(vec2 p) {
    // Outside a transition and with no layer, uTexA is the whole picture: four fetches a pixel, not twelve.
    vec3 c = texture(uTexA, p).rgb;
    if (uProgress < 1.0) c = mix(texture(uTexB, p).rgb, c, uProgress);
    if (uLayerMix > 0.0) c = max(c, texture(uTexL, p).rgb * uLayerMix);
    return c;
}

// Keeps what is bright, easing in from a third to nearly white, so a dim frame glows nowhere.
vec3 bright(vec3 c) {
    float top = max(c.r, max(c.g, c.b));
    return clamp(c * smoothstep(0.35, 0.9, top), 0.0, 1.0);
}

void main() {
    // Each tap is keyed on its own, so one bright texel does not flicker in and out of an average.
    vec3 sum = bright(pictureAt(vUv + uTexel * vec2(-1.0, -1.0))) + bright(pictureAt(vUv + uTexel * vec2(1.0, -1.0)))
             + bright(pictureAt(vUv + uTexel * vec2(-1.0, 1.0))) + bright(pictureAt(vUv + uTexel * vec2(1.0, 1.0)));
    fragColor = vec4(sum * 0.25, 1.0);
}
