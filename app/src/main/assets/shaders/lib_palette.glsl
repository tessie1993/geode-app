// The palette every fullscreen scene colours itself with.
//
// This used to be a `pal()` copied byte-for-byte into all twenty scene
// shaders. It is one file now because it grew a second kind of palette that
// none of them could have carried alone.
//
// TWO FAMILIES, ONE FUNCTION
//
// The built-in palettes are procedural: a cosine ramp around the hue wheel
// from a base and a span (SceneParams.PALETTES). They are cheap, they wrap
// seamlessly - hue is circular by construction - and every one of them is a
// user control away from any other.
//
// What they cannot be is perceptually uniform. A cosine hue ramp swings
// wildly in lightness (yellow is far lighter than blue at the same
// saturation), so a smooth field painted with one grows bright and dark bands
// that are in the PALETTE, not in the data. On a spectrum or a wave field
// that reads as structure the music never played.
//
// uPalLutMix > 0 selects a scientific colour map instead: measured ramps with
// even perceptual steps and no lightness artefacts, and specifically the
// CYCLIC ones, whose two ends join - so they can carry a circular quantity
// (phase, angle, pitch class) with no seam. Their wrap gap is smaller than
// one ordinary step between neighbouring entries, which is what makes them
// safe to use where a linear ramp would show a hard edge at the wrap.
// GLSL ES 3.00 defaults fragment sampler2D to LOWP; declare highp before
// the LUT sampler so an including shader that forgot its own precision
// statement still reads full-precision texels on Mali.
precision highp sampler2D;
uniform sampler2D uPalLut;
/** 0 = the procedural palette, 1 = the colour map on uPalLutRow. */
uniform float uPalLutMix;
/** Which ramp of the atlas, as a texture row centre. */
uniform float uPalLutRow;

// Your colours (Customize › Look): up to eight stops the user picked, packed by ShaderScene into
// linear 0..1 RGB. uPalStopCount 0 keeps the cosine ramp; one or more replace the first slot's
// ramp with the stops spaced evenly round a loop, each blending into the next and the last back into
// the first, so a wrapped t shows no seam (viz/Colour.hpp's ramp() is the same maths for the UI).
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

// The look's own palette when no stack or colour map draws: your colours, else the cosine ramp. The old
// second palette blended over it here is retired; the palette stack draws more than one palette.
vec3 palProcedural(float t) {
    return uPalStopCount > 0.5 ? palStops(t)
        : 0.5 + 0.5 * cos(6.2831 * (uPalBase + uColorShift + t * uPalRange * uHueRange + vec3(0.0, 0.33, 0.67)));
}

vec3 pal(float t) {
    if (uPalLutMix <= 0.001) return palProcedural(t);
    // Hue shift and Palette position stay meaningful on a colour map: they
    // rotate the position along the ramp rather than the hue wheel, which for
    // a CYCLIC map is the same gesture and lands back where it started.
    //
    // uPalRange is deliberately NOT in this expression, unlike in
    // palProcedural above. It is the built-in palette's hue SPAN - table data
    // (SceneParams.PALETTES), not a control - and a colour map has no hue span
    // to narrow: its entries are measured colours, not points on a wheel.
    // Multiplying by it made the map a hostage of whichever built-in happened
    // to be selected, so "Mono" (span 0.02) or "Cyan"/"Cherry" (0.08) swept 2%
    // to 8% of a 256-entry ramp and painted the whole frame one flat tone -
    // the colour map read as broken while the fault was two chip rows above
    // it. uHueRange stays: that one IS the user's "Hue range" control.
    float u = fract(t * uHueRange + uColorShift);
    vec3 mapped = texture(uPalLut, vec2(u, uPalLutRow)).rgb;
    // A whole colour map (ShaderScene sends 0 or 1) leaves nothing of the procedural ramp: skip building it.
    if (uPalLutMix >= 1.0) return mapped;
    return mix(palProcedural(t), mapped, clamp(uPalLutMix, 0.0, 1.0));
}
