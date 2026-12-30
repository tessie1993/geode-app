#pragma once
#include <cstdint>
#include <memory>
#include <span>
#include <string>
#include <vector>

#include "viz/sparks/SparkPlaces.hpp"

namespace geode::viz::sparks {

// How one is drawn (spark_frag.glsl). An effect file says it by the way it turns its sprites: along its way a streak of
// light, freely in space a splinter, to the eye a mote, to the eye and about it a bubble.
enum class Shape { Streak, Splinter, Mote, Bubble };

// One corner of a spark as spark_vert.glsl takes it. Places in units (SparkPlaces.hpp).
struct Corner {
    float pos[3];
    float across;     // -1..1 over the spark and along it
    float along;
    float shape;      // Shape
    uint8_t colour[4];
};

// One puff: a few sparks of one effect, thrown together.
struct Puff {
    size_t stream = 0;     // which effect, and whose Air it is in
    Place place;
    Vec3 way{};            // set out along this
    float speed = 1.0f;    // of the effect's own, each without touching the others
    float life = 1.0f;
    float size = 1.0f;
    float white = 0.25f;   // how far the place's own colour goes to white
    uint32_t seed = 0;     // the same seed throws the same puff
    float ago = 0.0f;      // seconds before the end of the next step() that it was born
};

// What goes on around all sparks of one stream.
struct Air {
    float light = 1.0f;    // up to 2
    float flow = 1.0f;     // how fast their time runs
    float lift = 0.0f;     // units a second up, and to the right
    float wind = 0.0f;
    float end = 0.0f;      // the share of them that ends early, a second
};

// The sparks in the air, moved by Effekseer from the streams' effect files (assets/effects). No GL: Effekseer's core only
// moves the particles, corners() is what there is to draw. Its headers stay out of this one.
class SparkBursts {
public:
    static constexpr int kMostSparks = 1200;
    // One step at most, in seconds: a longer one is cut to this.
    static constexpr float kLongestStep = 0.25f;

    // The bytes of each stream's .efk file. ready() is false when Effekseer can read none of them.
    explicit SparkBursts(const std::vector<std::string>& effects);
    ~SparkBursts();
    SparkBursts(const SparkBursts&) = delete;
    SparkBursts& operator=(const SparkBursts&) = delete;

    bool ready() const;
    void play(const Puff& puff);
    // Moves all by dt seconds, `airs` by stream, and gathers the corners anew.
    void step(float dt, std::span<const Air> airs);
    void clear();
    // Two triangles, six corners a spark.
    const std::vector<Corner>& corners() const;

private:
    struct Impl;
    std::unique_ptr<Impl> impl_;
};

}  // namespace geode::viz::sparks
