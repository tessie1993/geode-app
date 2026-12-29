#version 300 es
precision highp float;
in vec3 vTone;
out vec4 fragColor;
void main() { fragColor = vec4(vTone, 1.0); }
