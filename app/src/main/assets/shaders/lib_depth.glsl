// How far away a style's own surface is, for the particles that are drawn into the scene (core/viz/sparks/SparkLayer).
//
// Which particles a style has stands in its links file (docs/sound-nodes.md, "Particles"). A style that writes gl_FragDepth
// with this has them come off its surfaces and fly behind what stands before them. One that does not is taken as flat.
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
