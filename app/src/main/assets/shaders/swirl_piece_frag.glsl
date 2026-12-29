#version 300 es
// A face of a small box with soft edges: a key light, the sky all round, a shine, and light of its own when it is fast.
precision highp float;
flat in vec3 vTint;
flat in float vFast;
flat in mat3 vFrame;
in vec3 vWorld;
in vec2 vFace;
uniform vec3 uEye;
uniform vec3 uKeyDir;       // to the light
uniform vec2 uFinish;       // bevel, how much light of its own the fastest has
out vec4 fragColor;
void main() {
    vec2 edge = sign(vFace) * smoothstep(1.0 - uFinish.x, 1.0, abs(vFace));
    vec3 n = normalize(vFrame * vec3(edge * 0.8, 1.0));
    vec3 eye = normalize(uEye - vWorld);
    float sun = max(dot(n, uKeyDir), 0.0);
    float sky = 0.5 + 0.5 * n.y;
    float shine = pow(max(dot(n, normalize(uKeyDir + eye)), 0.0), 28.0);
    float rim = pow(1.0 - max(dot(n, eye), 0.0), 3.0);
    vec3 col = vTint * (0.95 * sun + 0.38 * sky + 0.35 * rim) + vec3(0.16) * shine * (0.3 + vFast);
    col += vTint * (uFinish.y * vFast * vFast);
    fragColor = vec4(col, 1.0);
}
