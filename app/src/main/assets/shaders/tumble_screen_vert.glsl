#version 300 es
// One triangle over the target.
precision highp float;
out vec2 vUv;
void main() {
    vec2 at = vec2(gl_VertexID == 1 ? 3.0 : -1.0, gl_VertexID == 2 ? 3.0 : -1.0);
    vUv = at * 0.5 + 0.5;
    gl_Position = vec4(at, 0.0, 1.0);
}
