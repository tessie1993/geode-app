#version 300 es
// The low-poly body of a surface-particle style (core/viz/styles/burst): every point goes out along its normal as
// far as its region's level and its own push say. The displacement reads the point alone, never the triangle, so
// neighbours that share a point stay joined.
precision highp float;
precision highp sampler2D;
// The key light's colour, then each band's, the lowest one's for the rim too (BurstScene::drawBody). While the look's
// palettes draw (uPalLutMix 1) they are places along uPalLut instead, in x.
uniform vec3 uTones[9];
uniform sampler2D uPalLut;
uniform float uPalLutMix;
layout(location = 0) in vec3 aPos;
layout(location = 1) in vec4 aNormal;  // xyz, and how open the sky over it is
layout(location = 2) in vec4 aRegion;  // band / 255, push, and two of the facet's barycentrics
layout(location = 3) in vec4 aTone;    // the facet's tone, the region's weight
uniform float uLevels[8];
uniform float uReach;                  // how far push 1 goes at level 1, world units
uniform vec3 uEye;
uniform mat3 uBasis;                   // right, up, forward
uniform mat4 uClip;                    // view space to clip space
out vec3 vView;
out vec2 vFacet;
out vec3 vHeat;                        // how hot (level x push), the region's own swell, openness
flat out float vTone;
flat out vec3 vKey;
flat out vec3 vRim;
flat out vec3 vGlow;
vec3 tone(int i) {
    return uPalLutMix > 0.5 ? textureLod(uPalLut, vec2(uTones[i].x, 0.5), 0.0).rgb : uTones[i];
}
void main() {
    int band = int(aRegion.x * 255.0 + 0.5);
    float level = uLevels[band];
    float out1 = level * aRegion.y;
    vec3 p = aPos + aNormal.xyz * (out1 * uReach);
    vView = (p - uEye) * uBasis;
    gl_Position = uClip * vec4(vView, 1.0);
    vFacet = aRegion.zw;
    vHeat = vec3(out1, level * aTone.y, aNormal.w);
    vTone = aTone.x;
    vKey = tone(0);
    vRim = tone(1);
    vGlow = tone(1 + band);
}
