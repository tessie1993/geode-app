#version 300 es
// The pieces and columns as the key light sees them, depth alone.
precision highp float;
layout(location = 0) in vec4 aPos;
layout(location = 2) in vec4 iPlace;
layout(location = 3) in vec4 iTurn;
uniform vec4 uLight[3];
vec3 turned(vec3 v, vec4 q) { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
void main() {
    vec4 p = vec4(iPlace.xyz + turned(aPos.xyz * iPlace.w, iTurn), 1.0);
    gl_Position = vec4(dot(uLight[0], p), dot(uLight[1], p), dot(uLight[2], p), 1.0);
}
