#version 300 es
// One triangle over the screen, and the background's colours read from the palette once.
precision highp float;
uniform float uHueRange;
uniform float uColorShift;
uniform float uPalBase;
uniform float uPalRange;
//#include lib_palette
uniform float uAspect;
out vec2 vUv;
out vec2 vAt;
flat out vec3 vNear;
flat out vec3 vFar;
void main() {
    vec2 at = vec2(gl_VertexID == 1 ? 3.0 : -1.0, gl_VertexID == 2 ? 3.0 : -1.0);
    vUv = at * 0.5 + 0.5;
    // The short side spans -1..1.
    vAt = at * vec2(max(uAspect, 1.0), max(1.0 / uAspect, 1.0));
    vec3 a = pal(0.08);
    vec3 b = pal(0.52);
    vNear = b * 0.125 + a * 0.020 + 0.006;
    vFar = b * 0.030 + 0.002;
    gl_Position = vec4(at, 0.0, 1.0);
}
