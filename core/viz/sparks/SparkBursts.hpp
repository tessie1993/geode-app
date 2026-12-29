#pragma once
#include <cstdint>
#include <memory>
#include <string>
#include <vector>

#include "viz/sparks/SparkPlaces.hpp"

namespace geode::viz::sparks {

// One corner of a spark as spark_vert.glsl takes it. Places in units (SparkPlaces.hpp).
struct Corner {
    float pos[3];
    float across;     // -1..1 over the spark and along it
    float along;
    float splinter;   // 0 a streak of light, 1 a splinter of the surface
    uint8_t colour[4];
};

// The bursts in the air, moved by Effekseer from one effect file (assets/effects). No GL: Effekseer's core only moves
// the particles, corners() is what there is to draw. Its headers stay out of this one.
class SparkBursts {
public:
    // The bytes of an .efk file. ready() is false when Effekseer cannot read them.
    explicit SparkBursts(const std::string& effect);
    ~SparkBursts();
    SparkBursts(const SparkBursts&) = delete;
    SparkBursts& operator=(const SparkBursts&) = delete;

    bool ready() const;
    // A burst off `place`, `size` times the effect's own; the same seed throws the same burst.
    void play(const Place& place, float size, uint32_t seed);
    // Moves all by dt seconds and gathers the corners anew.
    void step(float dt);
    void clear();
    // Two triangles, six corners a spark.
    const std::vector<Corner>& corners() const;

private:
    struct Impl;
    std::unique_ptr<Impl> impl_;
};

}  // namespace geode::viz::sparks
