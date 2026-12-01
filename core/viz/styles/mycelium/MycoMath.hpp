#pragma once

namespace geode::viz::myco {

/** The agents' step this frame, trail texels, from `per60` tuned per 60 Hz frame. */
inline float moveStep(float per60, float dt) { return per60 * (dt * 60.0f); }

}  // namespace geode::viz::myco
