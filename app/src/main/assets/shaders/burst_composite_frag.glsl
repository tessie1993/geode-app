#version 300 es
// The body over its background. The body was drawn without multisampling into its own target; its edges, outer and
// between facets, are smoothed here along their own direction (the idea of FXAA's small console form: one look
// round, then four taps along the edge).
precision highp float;
precision highp sampler2D;
in vec2 vUv;
in vec2 vAt;
flat in vec3 vNear;
flat in vec3 vFar;
uniform sampler2D uTex;
uniform vec2 uTexel;
out vec4 fragColor;
float weigh(vec4 c) {
    // Coverage counts too, or a dark facet's outline against the dark would stay a staircase.
    return dot(c.rgb, vec3(0.30, 0.59, 0.11)) + 0.35 * c.a;
}
float hash12(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
void main() {
    vec4 mid = texture(uTex, vUv);
    float nw = weigh(texture(uTex, vUv + uTexel * vec2(-0.5, 0.5)));
    float ne = weigh(texture(uTex, vUv + uTexel * vec2(0.5, 0.5)));
    float sw = weigh(texture(uTex, vUv + uTexel * vec2(-0.5, -0.5)));
    float se = weigh(texture(uTex, vUv + uTexel * vec2(0.5, -0.5)));
    float m = weigh(mid);
    float lo = min(m, min(min(nw, ne), min(sw, se)));
    float hi = max(m, max(max(nw, ne), max(sw, se)));
    vec4 body = mid;
    if (hi - lo > max(0.02, 0.10 * hi)) {
        vec2 dir = vec2((nw + ne) - (sw + se), (nw + sw) - (ne + se));
        float soft = max((nw + ne + sw + se) * 0.03, 0.008);
        dir = clamp(dir / (min(abs(dir.x), abs(dir.y)) + soft), -6.0, 6.0) * uTexel;
        vec4 near = 0.5 * (texture(uTex, vUv - dir * 0.1667) + texture(uTex, vUv + dir * 0.1667));
        vec4 far = 0.5 * near + 0.25 * (texture(uTex, vUv - dir * 0.5) + texture(uTex, vUv + dir * 0.5));
        float w = weigh(far);
        body = w < lo || w > hi ? near : far;
    }
    // A pool of light behind the body, falling off to the corners.
    float r = length(vAt * vec2(0.80, 0.62) - vec2(-0.10, 0.12));
    vec3 back = mix(vNear, vFar, smoothstep(0.05, 1.25, r));
    vec3 col = back * (1.0 - body.a) + body.rgb;
    // Under one step of an 8-bit target: the wide dark gradient shows no bands.
    col += (hash12(gl_FragCoord.xy) + hash12(gl_FragCoord.xy + 57.0) - 1.0) / 255.0;
    fragColor = vec4(max(col, 0.0), 1.0);
}
