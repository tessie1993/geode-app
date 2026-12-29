// The palette every fullscreen scene colours itself with: one pal(), in one
// file, instead of a copy in every scene shader.
//
// The built-in palettes are procedural: a cosine ramp around the hue wheel
// from a base and a span (SceneParams.PALETTES). They are cheap, they wrap
// seamlessly - hue is circular by construction - and every one of them is one
// index away from any other.

// A look's own colours: up to eight stops, packed by ShaderScene into linear 0..1 RGB. uPalStopCount 0 keeps
// the cosine ramp; one or more replace it with the stops spaced evenly round a loop, each blending into the
// next and the last back into the first, so a wrapped t shows no seam (viz/Colour.hpp's ramp() is the same
// maths for the UI).
uniform vec3 uPalStops[8];
uniform float uPalStopCount;

// Fixed reads and weights, no computed index: pal() is copied in at every call, and an index there made first draws several times longer.
vec3 palStops(float t) {
    float n = floor(uPalStopCount + 0.5);
    float x = fract(t * uHueRange + uColorShift) * n;
    const vec4 k = vec4(0.0, 1.0, 2.0, 3.0);
    vec4 a = max(1.0 - abs(x - k), 0.0) * step(k + 0.5, vec4(n));
    vec4 b = max(1.0 - abs(x - 4.0 - k), 0.0) * step(k + 4.5, vec4(n));
    a.x += max(x - n + 1.0, 0.0);
    return mat4x3(uPalStops[0], uPalStops[1], uPalStops[2], uPalStops[3]) * a
        + mat4x3(uPalStops[4], uPalStops[5], uPalStops[6], uPalStops[7]) * b;
}

vec3 pal(float t) {
    return uPalStopCount > 0.5 ? palStops(t)
        : 0.5 + 0.5 * cos(6.2831 * (uPalBase + uColorShift + t * uPalRange * uHueRange + vec3(0.0, 0.33, 0.67)));
}
