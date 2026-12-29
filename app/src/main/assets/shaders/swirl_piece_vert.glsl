#version 300 es
// One small box for each living piece: the three faces of it that look at the eye, 18 corners, no buffers. It lies
// along its way and is longer the faster it goes.
precision highp float;
precision highp int;
precision highp sampler2D;
uniform float uHueRange;
uniform float uColorShift;
uniform float uPalBase;
uniform float uPalRange;
//#include lib_palette
uniform sampler2D uState;
uniform sampler2D uMeta;
uniform int uSide;
uniform float uOwed;        // seconds the state is behind the frame
uniform vec3 uEye;
uniform mat3 uBasis;
uniform mat4 uClip;
uniform vec4 uSize;         // half a side, how much it varies, slab, bar
uniform vec4 uAges;         // grows in this long, shrinks from this part of its life, smear, the speed of the last colour
uniform vec4 uTones;        // slow colour, fast colour, slow light, fast light
uniform vec2 uDeep;         // light in the middle of the cloud, and the radius that has all of it
flat out vec3 vTint;
flat out float vFast;
flat out mat3 vFrame;       // the box's own axes, the face's normal last
out vec3 vWorld;
out vec2 vFace;             // across the face, -1..1
float part(uint h) { return float(h >> 8) / 16777216.0; }
uint next(uint x) {
    x = (x ^ (x >> 16)) * 0x7feb352du;
    x = (x ^ (x >> 15)) * 0x846ca68bu;
    return x ^ (x >> 16);
}
void main() {
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
    vTint = vec3(0.0);
    vFast = 0.0;
    vFrame = mat3(1.0);
    vWorld = vec3(0.0);
    vFace = vec2(0.0);
    ivec2 at = ivec2(gl_InstanceID % uSide, gl_InstanceID / uSide);
    vec4 b = texelFetch(uMeta, at, 0);
    if (b.w <= 0.0) return;
    vec4 a = texelFetch(uState, at, 0);
    float age = a.w + uOwed;
    if (age >= b.w) return;
    vec3 mid = a.xyz + b.xyz * uOwed;
    float speed = length(b.xyz);

    uint h1 = next(uint(gl_InstanceID) + 77u), h2 = next(h1), h3 = next(h2), h4 = next(h3);
    float life = age / b.w;
    float size = uSize.x * (1.0 - uSize.y * sqrt(part(h1)));
    size *= smoothstep(0.0, max(uAges.x, 1.0e-3), age) * (1.0 - smoothstep(uAges.y, 1.0, life));
    // Three forms: a cube, a slab, a bar.
    uint form = h2 % 3u;
    vec3 half3 = size * (form == 0u ? vec3(1.0) : form == 1u ? vec3(1.0, uSize.z, 1.0) : vec3(0.7, 0.7, uSize.w * 0.7));
    half3.z += size * uAges.z * speed;

    // Along its way; one that hardly moves keeps a way of its own.
    vec3 own = normalize(vec3(part(h2), part(h3), part(h4)) * 2.0 - 1.0 + 1.0e-3);
    vec3 z = normalize(b.xyz + own * 0.12);
    vec3 x = normalize(cross(z, normalize(own.yzx + vec3(0.31, 0.17, 0.05))));
    vec3 y = cross(z, x);
    mat3 box = mat3(x, y, z);

    int face = gl_VertexID / 6;
    int c = gl_VertexID % 6;
    vec2 corner = vec2(c == 1 || c == 2 || c == 4 ? 1.0 : -1.0, c == 2 || c == 4 || c == 5 ? 1.0 : -1.0);
    vec3 toEye = (uEye - mid) * box;
    vec3 on = vec3(0.0);
    int n = face, u = (face + 1) % 3, v = (face + 2) % 3;
    on[n] = toEye[n] < 0.0 ? -1.0 : 1.0;
    on[u] = corner.x;
    on[v] = corner.y;
    vWorld = mid + box * (on * half3);
    vFace = corner;
    vFrame = mat3(box[u], box[v], box[n] * on[n]);
    vec3 view = (vWorld - uEye) * uBasis;
    vFast = clamp(speed / uAges.w, 0.0, 1.0);
    vTint = pal(mix(uTones.x, uTones.y, vFast) + 0.05 * (part(h4) - 0.5)) * mix(uTones.z, uTones.w, vFast);
    vTint *= mix(uDeep.x, 1.0, smoothstep(0.0, uDeep.y, length(mid)));
    gl_Position = uClip * vec4(view, 1.0);
}
