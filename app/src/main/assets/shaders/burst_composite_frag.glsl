#version 300 es
// The body over its background.
precision highp float;
precision highp sampler2D;
in vec2 vUv;
in vec2 vAt;
flat in vec3 vNear;
flat in vec3 vFar;
//#include lib_body_edge
out vec4 fragColor;
void main() {
    vec4 body = bodyAt(vUv);
    // A pool of light behind the body, falling off to the corners.
    float r = length(vAt * vec2(0.80, 0.62) - vec2(-0.10, 0.12));
    vec3 back = mix(vNear, vFar, smoothstep(0.05, 1.25, r));
    vec3 col = back * (1.0 - body.a) + body.rgb;
    col += (bodyDither(gl_FragCoord.xy) + bodyDither(gl_FragCoord.xy + 57.0) - 1.0) / 255.0;
    fragColor = vec4(max(col, 0.0), 1.0);
}
