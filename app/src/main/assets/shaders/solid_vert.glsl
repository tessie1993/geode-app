#version 300 es
// One solid thing of Crystal Tumble (core/viz/styles/solids), placed by the physics: a piece or a column.
precision highp float;
layout(location = 0) in vec4 aPos;      // the corner, and 0 at its face's middle to 1 on the face's outline
layout(location = 1) in vec3 aNormal;   // the face's
layout(location = 2) in vec4 iPlace;    // where, and how large
layout(location = 3) in vec4 iTurn;     // a unit quaternion
layout(location = 4) in vec4 iLook;     // its place in the palette, how lit it is (0..1), its shade, its place in the spectrum (0..1)
uniform vec3 uEye;
uniform mat3 uBasis;                    // right, up, forward
uniform mat4 uClip;                     // view space to clip space
uniform vec4 uLight[3];                 // the world to the shadow picture: across, up, away
uniform float uSpikes;                  // 0..1, how far a piece's points stand out
out vec3 vView;
out vec3 vShade;
out vec3 vOwn;                          // from the thing's middle, as it is turned; its size 1
out float vRim;
out float vDown;                        // how far under the thing's own top or middle, world units
flat out vec3 vNormal;
flat out vec4 vLook;
vec3 turned(vec3 v, vec4 q) { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
void main() {
    // Only what is far from the middle goes further out, so a blunt stone keeps its shape and a point becomes a spike.
    vec3 corner = aPos.xyz * (1.0 + uSpikes * 1.1 * smoothstep(0.62, 1.10, length(aPos.xyz)));
    vOwn = turned(corner, iTurn);
    vec3 own = vOwn * iPlace.w;
    vec3 at = iPlace.xyz + own;
    vNormal = turned(aNormal, iTurn);
    vView = (at - uEye) * uBasis;
    vec4 p = vec4(at, 1.0);
    // A little off the surface, so that no face shades itself.
    p.xyz += vNormal * 0.012;
    vShade = vec3(dot(uLight[0], p), dot(uLight[1], p), dot(uLight[2], p)) * 0.5 + 0.5;
    vRim = aPos.w;
    vDown = -own.y;
    vLook = iLook;
    gl_Position = uClip * vec4(vView, 1.0);
}
