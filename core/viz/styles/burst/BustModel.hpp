#pragma once
#include <cstdint>
#include <functional>
#include <optional>
#include <string>
#include <vector>

#include "viz/styles/burst/SurfaceMesh.hpp"

namespace geode::viz::burst {

// Marble Burst's bust, ready to upload: about a tenth of a second of work on a desktop, so it is built once in the
// process, on a thread of its own, and every scene, staging attempt and lost context after that shares it. No GL.
struct BustModel {
    struct Vertex {
        float pos[3];
        int16_t normal[4];   // xyz, openness
        uint8_t region[4];   // band, push, the facet's first two barycentrics
        uint8_t tone[4];     // the facet's tone, the region's weight
    };
    static_assert(sizeof(Vertex) == 28);

    std::vector<Vertex> vertices;   // three a triangle, none shared
    DotSurface dots;

    // The bytes of shaders/world_shapes.bin. Without them the shape is a sphere (world::shapeDistance).
    using ReadShapes = std::function<std::optional<std::string>()>;

    // Any thread. The first call starts the build; later ones do nothing, and their `read` is never called.
    static void start(ReadShapes read);
    // Returns once `read` will not be called any more, so whatever it reads from may go.
    static void finishReading();
    // The model, or null while it is not built. Never blocks.
    static const BustModel* ready();
    // Waits for the model; start() must have been called.
    static const BustModel& wait();
};

}  // namespace geode::viz::burst
