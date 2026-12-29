#pragma once
#include <array>
#include <cstdint>
#include <functional>
#include <vector>

// A low-poly triangle mesh from any solid given as a signed distance (negative inside), cut into regions that each
// follow one band of the sound, with points on it to be born at. Pure CPU, no GL; the same input and seed always
// give the same mesh.
//
// How it is made: marching tetrahedra over a coarse grid (always closed, two triangles on every edge, which naive
// surface nets do not promise where two sheets share a cell), then quadric edge collapse down to `facets` large flat
// facets, denser where the shape bends, then each facet is split into small triangles in its own plane. At rest only
// the large facets show; when a region is pushed out, the small ones have the points to make spikes with.
namespace geode::viz::burst {

using Vec3 = std::array<float, 3>;
using Distance = std::function<float(float, float, float)>;

constexpr int kBands = 8;
// How awake each band is, 0..1.
using Levels = std::array<float, kBands>;

struct MeshSpec {
    Distance distance;
    // How far a place may be pushed out, 0..1; empty is 1 everywhere (a face stays readable under a lower one).
    Distance reach;
    // How much the collapse should care about a place, 1 where empty: a face at 4 keeps smaller facets than a back at 1.
    Distance detail;
    // The box the grid covers. A solid that leaves it is closed off flat at its sides.
    Vec3 lo{-1.0f, -1.0f, -1.0f};
    Vec3 hi{1.0f, 1.0f, 1.0f};
    int cells = 46;       // grid cells along the box's longest side
    int facets = 1300;    // the large facets kept, about
    float edge = 0.055f;  // no small triangle's edge is longer
    int sites = 24;       // regions, dealt to the bands in turn; at least kBands
    int births = 4096;
    uint32_t seed = 1;
};

struct SurfaceMesh {
    struct Vertex {
        Vec3 pos;
        Vec3 normal;            // outward, unit
        int band = 0;           // 0 (lowest) .. kBands - 1
        float weight = 0.0f;    // 1 in the middle of a region, 0 at its edge, so neighbours part without a step
        float spike = 0.0f;     // 0..1: how much further than its region this vertex goes
        float open = 1.0f;      // 1 under open sky, toward 0 in a fold
    };
    // One per index: where the corner lies in its large facet (barycentric) and that facet's own tone.
    struct Corner {
        Vec3 facet;
        float tone = 0.0f;  // 0..1
    };
    struct Birth {
        Vec3 pos;
        Vec3 normal;
        int band = 0;
        float weight = 0.0f;
        float spike = 0.0f;
    };

    std::vector<Vertex> vertices;
    std::vector<uint32_t> indices;  // three a triangle, anticlockwise from outside in a right-handed space
    std::vector<Corner> corners;
    std::vector<Birth> births;      // spread evenly over the area
    int facetCount = 0;

    // How far a place goes out along its normal at band level 1, 0..1. The mesh and the births share it.
    static float push(float weight, float spike) { return weight * (kSwell + (1.0f - kSwell) * spike); }
    static constexpr float kSwell = 0.14f;

    static SurfaceMesh build(const MeshSpec& spec);
};

// What SurfaceParticles uploads for a mesh: where dots are born, and the body they bounce off.
struct DotSurface {
    static constexpr int kBirthSide = 64;
    static constexpr int kBodyRes = 32;
    // What the body texture's 0 and 1 stand for, as the baked shapes keep it.
    static constexpr float kBodyLo = -0.25f;
    static constexpr float kBodyHi = 0.75f;

    // RGBA, two kBirthSide squares one over the other: position and band, then normal and push. Empty without a birth.
    std::vector<float> births;
    std::vector<uint8_t> body;  // kBodyRes cubed over -1..1, x fastest

    static DotSurface bake(const SurfaceMesh& mesh, const Distance& body);
};

}  // namespace geode::viz::burst
