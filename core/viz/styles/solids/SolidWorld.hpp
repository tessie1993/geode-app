#pragma once
#include <array>
#include <cstdint>
#include <memory>
#include <vector>

#include "viz/styles/burst/SurfaceMesh.hpp"

namespace geode::viz::solids {

using burst::kBands;
using burst::Levels;

// What a piece is cut like. kMix deals the first six.
enum class Form { Crystal, Cube, Gem, Splinter, Plate, Chunk, Ball };
constexpr int kForms = 7;
constexpr int kMix = -1;

// A corner of a drawn face: the face's own normal, and 0 at its middle to 1 on its outline.
struct Corner {
    float pos[3];
    float normal[3];
    float rim;
};

// One thing to draw, as the instanced shaders take it (solid_vert.glsl). `tone` is a band, 0..kBands - 1, or between
// two; the caller turns it into a colour.
struct Placed {
    std::array<float, 3> pos{};
    float size = 0.0f;
    std::array<float, 4> turn{0.0f, 0.0f, 0.0f, 1.0f};
    float tone = 0.0f;
    float heat = 0.0f;
    float shade = 1.0f;
    int form = 0;
};

// Solid pieces in a dish of hexagonal columns, moved by Jolt Physics. Every column belongs to a band of the spectrum
// and stands as high as that band is loud, so a band that swells throws what lies on it; the pieces collide, tumble,
// roll back down the dish or fall over its edge, and drop in again from above while there is sound. In silence the
// columns sink, everything comes to rest and sleeps.
//
// Reads levels only. No GL, no clock, no thread and no random numbers of its own: the same steps give the same pieces.
// Lengths are the picture's (the dish is about 1 across from middle to edge); Jolt works in metres inside.
class SolidWorld {
public:
    static constexpr int kMostPieces = 560;
    static constexpr int kColumns = 61;           // five rings of a honeycomb
    static constexpr double kTick = 1.0 / 60.0;

    struct Motion {
        float size = 1.0f;    // Particle size
        float life = 6.0f;    // half the seconds of full sound a piece plays before it makes room for a new one
        float air = 0.5f;     // 0..1, how much the air holds a piece back
        float stir = 0.0f;    // a swirl of wind on what flies
        int form = kMix;      // one Form for all, or kMix
    };

    explicit SolidWorld(int count);
    ~SolidWorld();
    SolidWorld(const SolidWorld&) = delete;
    SolidWorld& operator=(const SolidWorld&) = delete;

    // How many pieces there are; ones too many shrink away, new ones fall in.
    void setCount(int count);
    // Whole ticks, the rest of dt kept for the next call and for place(), which carries the pieces over it.
    void step(float dt, const Levels& levels, const Motion& motion);

    // Everything as it stands now, between the last two ticks: pieces in the order of their form.
    const std::vector<Placed>& pieces();
    const std::array<Placed, kColumns>& columns();

    // The drawn faces, triangles, at size 1; the column's stands with its top at 0.
    static std::vector<Corner> formMesh(Form form);
    static std::vector<Corner> columnMesh();

    // For the tests: pieces that Jolt still moves.
    int awake() const;

private:
    struct Impl;
    std::unique_ptr<Impl> impl_;
};

}  // namespace geode::viz::solids
