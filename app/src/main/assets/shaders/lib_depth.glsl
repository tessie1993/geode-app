// How far away a style's own surface is, for the sparks that are drawn into the scene (core/viz/sparks/SparkLayer).
//
// A style that writes gl_FragDepth with this gets sparks: they come off its surfaces, in its colours, and what stands
// before them hides them. Nothing else has to be told: a source that never writes gl_FragDepth has none.
// Write it once on every way through main(), with the distance of the first surface on the ray, or DEPTH_FAR for none.

/** The nearest and farthest distance kept: SparkPlaces.hpp's kNear and kFar. */
#define DEPTH_NEAR 0.1
#define DEPTH_FAR 100.0

/** gl_FragDepth for a surface `z` in front of the eye, measured straight ahead: the ray's length times the cosine to the
 *  middle of the view, which for a ray of vec3(uv, focal) is focal / length(vec3(uv, focal)). */
float sceneDepth(float z) {
    z = clamp(z, DEPTH_NEAR, DEPTH_FAR);
    return DEPTH_FAR / (DEPTH_FAR - DEPTH_NEAR) * (1.0 - DEPTH_NEAR / z);
}

/** And back. */
float depthDistance(float depth) {
    return DEPTH_NEAR / max(1.0 - depth * (DEPTH_FAR - DEPTH_NEAR) / DEPTH_FAR, DEPTH_NEAR / DEPTH_FAR);
}
