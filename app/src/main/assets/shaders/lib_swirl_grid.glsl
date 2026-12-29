// The swirl at a place, read between the eight cells round it (swirl_field_frag); nothing outside the grid.
uniform highp sampler2D uFlowTex;
uniform vec4 uGrid;         // cells a side, tiles a row, half a side in world units, padding
vec3 swirlLayer(vec2 at, float z) {
    vec2 tile = vec2(mod(z, uGrid.y), floor(z / uGrid.y));
    return textureLod(uFlowTex, (tile * uGrid.x + at) / vec2(textureSize(uFlowTex, 0)), 0.0).xyz;
}
vec3 swirlAt(vec3 p) {
    vec3 g = (p / uGrid.z * 0.5 + 0.5) * uGrid.x;
    if (any(lessThan(g, vec3(0.0))) || any(greaterThan(g, vec3(uGrid.x)))) return vec3(0.0);
    vec2 at = clamp(g.xy, 0.5, uGrid.x - 0.5);
    float z = clamp(g.z - 0.5, 0.0, uGrid.x - 1.0);
    float low = min(floor(z), uGrid.x - 2.0);
    return mix(swirlLayer(at, low), swirlLayer(at, low + 1.0), z - low);
}
