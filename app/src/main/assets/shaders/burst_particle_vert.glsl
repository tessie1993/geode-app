#version 300 es
// Surface particles as round points in perspective. A dot behind the body is hidden by the body's depth, read once
// here per dot (five looks across the dot's own size, so it slides behind an edge instead of blinking out).
precision highp float;
precision highp int;
uniform float uHueRange;
uniform float uColorShift;
uniform float uPalBase;
uniform float uPalRange;
//#include lib_palette
//#include lib_particle_common
uniform sampler2D uState;
uniform sampler2D uMeta;
uniform sampler2D uDepthTex;
uniform vec4 uDepthTerms;   // near * far, far, far - near, on when 1
uniform int uSide;
uniform float uOwed;        // seconds the state is behind the frame (SurfaceParticles::kTick)
uniform vec3 uEye;
uniform mat3 uBasis;
uniform mat4 uClip;
uniform vec2 uViewport;
uniform float uPointScale;  // a dot's radius in px at distance 1
uniform float uMaxRadius;   // px
flat out vec4 vTint;        // colour, and how much of it is left
flat out float vHot;
float eyeDepth(vec2 uv) {
    return uDepthTerms.x / max(uDepthTerms.y - textureLod(uDepthTex, uv, 0.0).r * uDepthTerms.z, 1.0e-4);
}
void main() {
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
    gl_PointSize = 1.0;
    vTint = vec4(0.0);
    vHot = 0.0;
    ivec2 at = ivec2(gl_VertexID % uSide, gl_VertexID / uSide);
    vec4 a = texelFetch(uState, at, 0);
    vec4 b = texelFetch(uMeta, at, 0);
    a += vec4(b.xyz, 1.0) * uOwed;
    float band = floor(b.w / 32.0);
    float ttl = b.w - 32.0 * band;
    if (ttl <= 0.0 || a.w >= ttl) return;
    vec3 view = (a.xyz - uEye) * uBasis;
    if (view.z < 0.08) return;
    float life = a.w / ttl;
    uint h = uint(gl_VertexID) * 2654435769u;
    h ^= h >> 15;
    float seed = float((h * 2246822519u) >> 8) / 16777216.0;
    // Few large ones among many small; each shrinks a little as it ages.
    float size = (0.55 + 1.05 * seed * seed * seed + 0.25 * seed) * (1.0 - 0.45 * life * life);
    vec2 held = ptRadiusFade(min(uPointScale * size / view.z, uMaxRadius));
    float left = min(a.w * 14.0, 1.0) * (1.0 - smoothstep(0.45, 1.0, life)) * held.y;
    vec4 clip = uClip * vec4(view, 1.0);
    if (uDepthTerms.w > 0.5) {
        vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
        vec2 e = held.x / uViewport;
        vec4 around = vec4(eyeDepth(uv + vec2(e.x, 0.0)), eyeDepth(uv - vec2(e.x, 0.0)), eyeDepth(uv + vec2(0.0, e.y)), eyeDepth(uv - vec2(0.0, e.y)));
        vec4 seen = clamp((around - view.z) * 40.0 + 1.0, 0.0, 1.0);
        left *= 0.2 * (dot(seen, vec4(1.0)) + clamp((eyeDepth(uv) - view.z) * 40.0 + 1.0, 0.0, 1.0));
    }
    if (left <= 0.004) return;
    gl_Position = clip;
    // The halo reaches past the body of the dot (burst_particle_frag).
    gl_PointSize = 2.0 * held.x * 2.2 + 1.0;
    vHot = 1.0 - smoothstep(0.0, 0.35, life);
    vTint = vec4(pal(0.52 + 0.022 * band + 0.16 * life + 0.05 * (seed - 0.5)), left);
}
