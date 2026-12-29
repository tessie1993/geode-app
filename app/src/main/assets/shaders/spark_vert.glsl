#version 300 es
// The corners of the sparks (core/viz/sparks/SparkBursts), already turned to the eye, through the lens they fly in.
precision highp float;
//#include lib_depth
layout(location = 0) in vec3 aPos;
layout(location = 1) in vec3 aShape;
layout(location = 2) in vec4 aColour;
uniform vec2 uSparkLens;       // one unit at distance one, as a part of half the picture
uniform float uSparkDistance;  // the scene's own length of one unit
out vec3 vShape;
out vec4 vColour;
void main() {
    vShape = aShape;
    vColour = aColour;
    float z = -aPos.z * uSparkDistance;
    // sceneDepth(z) once divided by w.
    float clip = 2.0 * DEPTH_FAR / (DEPTH_FAR - DEPTH_NEAR) * (z - DEPTH_NEAR) - z;
    gl_Position = vec4(aPos.xy * uSparkDistance * uSparkLens, clip, z);
}
