#version 300 es
// The colour field in every direction, small: what the crystals bend and mirror.
precision highp float;
precision highp sampler2D;
in vec2 vUv;
uniform float uHueRange;
uniform float uColorShift;
uniform float uPalBase;
uniform float uPalRange;
//#include lib_palette
//#include lib_dream
out vec4 fragColor;
void main() { fragColor = vec4(dream(dreamWay(vUv)), 1.0); }
