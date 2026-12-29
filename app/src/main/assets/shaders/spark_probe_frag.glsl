#version 300 es
// A small copy of a style's picture for the processor (core/viz/sparks/SparkPlaces reads it): the lower half its colours, the
// upper half how far away each cell is, on a log scale in two bytes, and which way the surface there leans. A style without
// distances is a relief: its bright parts stand out toward the eye.
precision highp float;
precision highp sampler2D;
//#include lib_depth
uniform sampler2D uPicture;
uniform sampler2D uDepth;
uniform ivec2 uCells;
uniform vec2 uSparkLens;
uniform float uFlat;      // how far away a style without distances is, 0 for one that has them
out vec4 fragColor;

float at(vec2 p) {
    if (uFlat > 0.0) {
        vec3 c = textureLod(uPicture, p, 0.0).rgb;
        return uFlat * (1.0 - 0.12 * max(c.r, max(c.g, c.b)));
    }
    return depthDistance(textureLod(uDepth, p, 0.0).r);
}
vec3 place(vec2 p, float z) { return vec3((2.0 * p - 1.0) / uSparkLens * z, -z); }

void main() {
    ivec2 cell = ivec2(gl_FragCoord.xy);
    vec2 p = (vec2(cell.x, cell.y % uCells.y) + 0.5) / vec2(uCells);
    if (cell.y < uCells.y) {
        vec2 q = 0.25 / vec2(uCells);
        vec3 c = textureLod(uPicture, p + q, 0.0).rgb + textureLod(uPicture, p - q, 0.0).rgb
            + textureLod(uPicture, p + vec2(q.x, -q.y), 0.0).rgb + textureLod(uPicture, p + vec2(-q.x, q.y), 0.0).rgb;
        fragColor = vec4(0.25 * c, 1.0);
        return;
    }
    float z = at(p);
    // The slope from the nearer neighbour on either side, so an edge does not lend it the background's.
    vec2 e = 0.12 / vec2(uCells);
    float l = at(p - vec2(e.x, 0.0)), r = at(p + vec2(e.x, 0.0)), d = at(p - vec2(0.0, e.y)), u = at(p + vec2(0.0, e.y));
    vec3 here = place(p, z);
    vec3 x = abs(r - z) < abs(l - z) ? place(p + vec2(e.x, 0.0), r) - here : here - place(p - vec2(e.x, 0.0), l);
    vec3 y = abs(u - z) < abs(d - z) ? place(p + vec2(0.0, e.y), u) - here : here - place(p - vec2(0.0, e.y), d);
    vec3 n = normalize(cross(x, y) + vec3(0.0, 0.0, 1.0e-9));
    float code = floor(65535.0 * clamp(log(z / DEPTH_NEAR) / log(DEPTH_FAR / DEPTH_NEAR), 0.0, 1.0) + 0.5);
    fragColor = vec4(floor(code / 256.0) / 255.0, mod(code, 256.0) / 255.0, 0.5 + 0.5 * n.xy);
}
