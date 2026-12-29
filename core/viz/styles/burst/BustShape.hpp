#pragma once
#include <algorithm>

#include "viz/styles/burst/SurfaceMesh.hpp"
#include "viz/styles/shader/WorldAssets.hpp"

// The solid Marble Burst draws: the baked CC0 model "Marble Bust 01", stood up, without its plinth and centred.
namespace geode::viz::burst {

constexpr int kBustModel = 16;
constexpr float kBustCut = -0.60f;   // the plinth lies below, on the model's own axis (z is its up)
constexpr float kBustMiddle = 0.17f;

// World space as the camera rig has it: x right, y up, z away from the eye; the bust looks at the eye.
inline float bustDistance(float x, float y, float z) {
    const float up = y + kBustMiddle;
    return std::max(world::shapeDistance(kBustModel, x, z, up), kBustCut - up);
}

// 1 on the face, 0 away from it.
inline float bustFace(float x, float y, float z) {
    const float dx = (x + 0.07f) / 0.24f, dy = (y - 0.17f) / 0.30f, dz = (z + 0.42f) / 0.22f;
    return std::clamp(1.6f - (dx * dx + dy * dy + dz * dz), 0.0f, 1.0f);
}

inline MeshSpec bustSpec() {
    MeshSpec s;
    s.distance = bustDistance;
    // The face keeps more facets and moves less than the rest, so it stays a face.
    s.reach = [](float x, float y, float z) { return 1.0f - 0.70f * bustFace(x, y, z); };
    s.detail = [](float x, float y, float z) { return 1.0f + 14.0f * bustFace(x, y, z); };
    s.lo = {-0.66f, -0.84f, -0.66f};
    s.hi = {0.66f, 0.84f, 0.66f};
    s.facets = 1500;
    s.seed = 16;
    return s;
}

}  // namespace geode::viz::burst
