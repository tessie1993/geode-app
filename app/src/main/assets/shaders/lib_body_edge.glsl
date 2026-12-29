// The picture of a body that was drawn without multisampling into its own target (BodyPicture), with its edges, outer
// and between facets, smoothed along their own direction (the idea of FXAA's small console form: one look round, then
// four taps along the edge). Alpha is coverage.
uniform sampler2D uTex;
uniform vec2 uTexel;
float bodyWeigh(vec4 c) {
    // Coverage counts too, or a dark facet's outline against the dark would stay a staircase.
    return dot(c.rgb, vec3(0.30, 0.59, 0.11)) + 0.35 * c.a;
}
vec4 bodyAt(vec2 uv) {
    vec4 mid = texture(uTex, uv);
    float nw = bodyWeigh(texture(uTex, uv + uTexel * vec2(-0.5, 0.5)));
    float ne = bodyWeigh(texture(uTex, uv + uTexel * vec2(0.5, 0.5)));
    float sw = bodyWeigh(texture(uTex, uv + uTexel * vec2(-0.5, -0.5)));
    float se = bodyWeigh(texture(uTex, uv + uTexel * vec2(0.5, -0.5)));
    float m = bodyWeigh(mid);
    float lo = min(m, min(min(nw, ne), min(sw, se)));
    float hi = max(m, max(max(nw, ne), max(sw, se)));
    if (hi - lo <= max(0.02, 0.10 * hi)) return mid;
    vec2 dir = vec2((nw + ne) - (sw + se), (nw + sw) - (ne + se));
    float soft = max((nw + ne + sw + se) * 0.03, 0.008);
    dir = clamp(dir / (min(abs(dir.x), abs(dir.y)) + soft), -6.0, 6.0) * uTexel;
    vec4 near = 0.5 * (texture(uTex, uv - dir * 0.1667) + texture(uTex, uv + dir * 0.1667));
    vec4 far = 0.5 * near + 0.25 * (texture(uTex, uv - dir * 0.5) + texture(uTex, uv + dir * 0.5));
    float w = bodyWeigh(far);
    return w < lo || w > hi ? near : far;
}
// Noise under one step of an 8-bit target, so a wide dark gradient shows no bands.
float bodyDither(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
