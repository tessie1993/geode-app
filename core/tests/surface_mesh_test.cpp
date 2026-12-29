// Host checks for the low-poly mesh of core/viz/styles/burst/SurfaceMesh: closed (every edge between exactly two
// triangles, run once each way), facing out, every band dealt, weights in range and falling to a region's edge, births on the
// surface and spread by area, the same mesh for the same seed. On a sphere, a box cut off by the grid's sides, two solids in
// one field, and the baked bust the style draws (world_shapes.bin, the only argument). And the bust's one build in the
// process (BustModel): many callers at once get one model, whole, read from the asset once.
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdint>
#include <fstream>
#include <iterator>
#include <map>
#include <optional>
#include <string>
#include <thread>
#include <utility>
#include <vector>

#include "viz/styles/burst/BustModel.hpp"
#include "viz/styles/burst/BustShape.hpp"
#include "viz/styles/burst/SurfaceMesh.hpp"
#include "viz/styles/shader/WorldAssets.hpp"

using namespace geode::viz;
using burst::MeshSpec;
using burst::SurfaceMesh;
using burst::Vec3;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

float dot(const Vec3& a, const Vec3& b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
Vec3 sub(const Vec3& a, const Vec3& b) { return {a[0] - b[0], a[1] - b[1], a[2] - b[2]}; }
Vec3 cross(const Vec3& a, const Vec3& b) { return {a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]}; }
float length(const Vec3& a) { return std::sqrt(dot(a, a)); }

float sphere(float x, float y, float z) { return std::sqrt(x * x + y * y + z * z) - 0.6f; }
float twoBalls(float x, float y, float z) {
    const float a = std::sqrt((x - 0.45f) * (x - 0.45f) + y * y + z * z) - 0.3f;
    const float b = std::sqrt((x + 0.45f) * (x + 0.45f) + y * y + z * z) - 0.35f;
    return std::min(a, b);
}

// Closed: each directed edge once, and its opposite once.
void closed(const SurfaceMesh& m, const std::string& name) {
    std::map<std::pair<uint32_t, uint32_t>, int> edges;
    bool distinct = true;
    for (size_t t = 0; t < m.indices.size(); t += 3) {
        for (size_t k = 0; k < 3; ++k) {
            const uint32_t a = m.indices[t + k], b = m.indices[t + (k + 1) % 3];
            distinct = distinct && a != b && a < m.vertices.size();
            ++edges[{a, b}];
        }
    }
    int bad = 0;
    for (const auto& [e, n] : edges) {
        const auto back = edges.find({e.second, e.first});
        if (n != 1 || back == edges.end() || back->second != 1) ++bad;
    }
    check(distinct, name + ": no triangle uses a point twice");
    check(bad == 0, name + ": every edge lies between two triangles that run it opposite ways (" + std::to_string(bad) + " do not)");
}

// Volume by the divergence theorem: positive only when the triangles face out.
float volume(const SurfaceMesh& m) {
    float v = 0.0f;
    for (size_t t = 0; t < m.indices.size(); t += 3) {
        v += dot(m.vertices[m.indices[t]].pos, cross(m.vertices[m.indices[t + 1]].pos, m.vertices[m.indices[t + 2]].pos)) / 6.0f;
    }
    return v;
}

void sound(const SurfaceMesh& m, const MeshSpec& spec, const std::string& name) {
    closed(m, name);
    check(volume(m) > 0.0f, name + ": the triangles face out");
    check(m.corners.size() == m.indices.size(), name + ": a facet corner for every index");
    check(static_cast<int>(m.births.size()) == spec.births, name + ": as many births as asked for");

    int out = 0, longEdges = 0;
    std::array<int, burst::kBands> bands{};
    bool range = true;
    for (const auto& v : m.vertices) {
        const float h = 0.04f;
        const auto at = [&](float s) { return spec.distance(v.pos[0] + v.normal[0] * s, v.pos[1] + v.normal[1] * s, v.pos[2] + v.normal[2] * s); };
        out += at(h) > at(-h) ? 1 : 0;
        range = range && v.band >= 0 && v.band < burst::kBands && v.weight >= 0.0f && v.weight <= 1.0f && v.spike >= 0.0f && v.spike <= 1.0f &&
                v.open >= 0.0f && v.open <= 1.0f && std::fabs(length(v.normal) - 1.0f) < 1e-3f;
        if (v.weight > 0.3f) ++bands[static_cast<size_t>(v.band)];
    }
    check(range, name + ": band, weight, spike, openness and normal in range");
    check(out > static_cast<int>(m.vertices.size()) * 98 / 100, name + ": the normals point out (" + std::to_string(out) + " of " + std::to_string(m.vertices.size()) + ")");
    for (size_t b = 0; b < bands.size(); ++b) check(bands[b] > 0, name + ": band " + std::to_string(b) + " has a region");

    float border = 0.0f;
    int borders = 0;
    for (size_t t = 0; t < m.indices.size(); t += 3) {
        for (size_t k = 0; k < 3; ++k) {
            const auto& a = m.vertices[m.indices[t + k]];
            const auto& b = m.vertices[m.indices[t + (k + 1) % 3]];
            longEdges += length(sub(a.pos, b.pos)) > spec.edge * 1.001f ? 1 : 0;
            if (a.band != b.band) {
                border += a.weight + b.weight;
                borders += 2;
            }
        }
    }
    check(borders == 0 || border / static_cast<float>(borders) < 0.2f, name + ": weights fall where two bands meet");
    check(longEdges == 0, name + ": no small triangle's edge is longer than asked");

    int off = 0, unborn = 0;
    for (const auto& b : m.births) {
        off += std::fabs(spec.distance(b.pos[0], b.pos[1], b.pos[2])) > 0.05f ? 1 : 0;
        unborn += b.weight < 0.0f || b.weight > 1.0f || std::fabs(length(b.normal) - 1.0f) > 1e-3f ? 1 : 0;
    }
    check(off * 100 < static_cast<int>(m.births.size()), name + ": births lie on the surface (" + std::to_string(off) + " do not)");
    check(unborn == 0, name + ": births in range");
}

bool same(const SurfaceMesh& a, const SurfaceMesh& b) {
    if (a.indices != b.indices || a.vertices.size() != b.vertices.size() || a.births.size() != b.births.size()) return false;
    for (size_t i = 0; i < a.vertices.size(); ++i) {
        const auto &p = a.vertices[i], &q = b.vertices[i];
        if (p.pos != q.pos || p.normal != q.normal || p.band != q.band || p.weight != q.weight || p.spike != q.spike) return false;
    }
    for (size_t i = 0; i < a.births.size(); ++i) {
        if (a.births[i].pos != b.births[i].pos || a.births[i].band != b.births[i].band) return false;
    }
    return true;
}

MeshSpec sphereSpec() {
    MeshSpec s;
    s.distance = sphere;
    s.cells = 28;
    s.facets = 500;
    s.seed = 7;
    return s;
}

void aSphere() {
    const MeshSpec s = sphereSpec();
    const SurfaceMesh m = SurfaceMesh::build(s);
    sound(m, s, "sphere");
    check(m.facetCount <= 500 && m.facetCount > 400, "sphere: decimated to about the facets asked for (" + std::to_string(m.facetCount) + ")");
    float worst = 0.0f;
    for (const auto& v : m.vertices) worst = std::max(worst, std::fabs(sphere(v.pos[0], v.pos[1], v.pos[2])));
    check(worst < 0.03f, "sphere: every vertex near the sphere (worst " + std::to_string(worst) + ")");
    const float full = 4.18879f * 0.216f;
    check(std::fabs(volume(m) - full) < 0.05f * full, "sphere: its volume within 5%");
    // Births by area: each octant holds about an eighth.
    std::array<int, 8> octant{};
    for (const auto& b : m.births) ++octant[static_cast<size_t>((b.pos[0] > 0) | ((b.pos[1] > 0) << 1) | ((b.pos[2] > 0) << 2))];
    for (const int n : octant) check(std::abs(n - s.births / 8) < s.births / 40, "sphere: births spread evenly over the area");
}

void theSameSeedTheSameMesh() {
    MeshSpec s = sphereSpec();
    const SurfaceMesh a = SurfaceMesh::build(s);
    check(same(a, SurfaceMesh::build(s)), "one seed, one mesh");
    s.seed = 8;
    check(!same(a, SurfaceMesh::build(s)), "another seed deals other regions");
}

void hardShapes() {
    MeshSpec s = sphereSpec();
    s.distance = twoBalls;
    sound(SurfaceMesh::build(s), s, "two balls");
    // A solid larger than the box is closed at its sides.
    s.distance = [](float x, float y, float z) { return sphere(x, y, z) - 0.55f; };
    closed(SurfaceMesh::build(s), "past the box");
    s.distance = [](float, float, float) { return 1.0f; };
    const SurfaceMesh none = SurfaceMesh::build(s);
    check(none.vertices.empty() && none.indices.empty() && none.births.empty(), "nothing inside makes an empty mesh");
    s.distance = [](float x, float, float) { return x > 0.3f ? NAN : -1.0f; };
    closed(SurfaceMesh::build(s), "a field with holes in it");
}

void reachHoldsBack() {
    MeshSpec s = sphereSpec();
    s.reach = [](float x, float, float) { return x > 0.0f ? 0.25f : 1.0f; };
    const SurfaceMesh m = SurfaceMesh::build(s);
    bool held = true;
    for (const auto& v : m.vertices) held = held && (v.pos[0] <= 0.0f || v.weight <= 0.25f);
    check(held, "reach limits how far a place is pushed");
}

void theBust(const char* path) {
    std::ifstream in(path, std::ios::binary);
    const std::vector<uint8_t> bytes((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
    check(world::setShapeVolumes(bytes), std::string("the shapes load from ") + path);
    const MeshSpec s = burst::bustSpec();
    const auto t0 = std::chrono::steady_clock::now();
    const SurfaceMesh m = SurfaceMesh::build(s);
    const double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
    sound(m, s, "bust");
    const size_t triangles = m.indices.size() / 3;
    check(triangles > 3000 && triangles < 16000, "bust: " + std::to_string(triangles) + " triangles");
    std::printf("bust: %d facets, %zu triangles, %zu vertices, %.0f ms\n", m.facetCount, triangles, m.vertices.size(), ms);
}

// Kills a build that runs twice, one a frame has to wait for, one shown half done, one that goes on reading the asset
// after finishReading(), and one made before the asset was in.
void oneModelForEveryone(const char* path) {
    using burst::BustModel;
    check(BustModel::ready() == nullptr, "no model before anyone asks");
    BustModel::finishReading();  // nothing started: returns

    std::atomic<int> reads{0}, late{0};
    std::atomic<bool> gone{false};
    const auto read = [&]() -> std::optional<std::string> {
        ++reads;
        std::this_thread::sleep_for(std::chrono::milliseconds(30));
        std::ifstream in(path, std::ios::binary);
        std::string bytes((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
        if (gone) ++late;
        return bytes;
    };
    BustModel::start(read);
    check(BustModel::ready() == nullptr, "start() and ready() do not wait for the build");

    std::vector<const BustModel*> seen(6, nullptr);
    std::vector<std::thread> callers;
    for (size_t i = 0; i < seen.size(); ++i) {
        callers.emplace_back([&, i] {
            BustModel::start(read);
            BustModel::finishReading();
            // Half as a live frame would, half as an export's.
            if (i % 2 == 0) {
                while ((seen[i] = BustModel::ready()) == nullptr) std::this_thread::yield();
            } else {
                seen[i] = &BustModel::wait();
            }
            if (seen[i]->vertices.empty() || seen[i]->dots.births.empty()) seen[i] = nullptr;
        });
    }
    BustModel::finishReading();
    gone = true;
    for (std::thread& t : callers) t.join();
    check(reads == 1 && late == 0, "the asset is read once, and not after finishReading()");
    const BustModel& model = BustModel::wait();
    check(std::all_of(seen.begin(), seen.end(), [&](const BustModel* m) { return m == &model; }), "every caller has the one whole model");

    check(world::hasShapes(), "the build loads the shapes when no style has yet");
    const SurfaceMesh mesh = SurfaceMesh::build(burst::bustSpec());
    bool alike = model.vertices.size() == mesh.indices.size();
    for (size_t i = 0; alike && i < model.vertices.size(); ++i) {
        const Vec3& p = mesh.vertices[mesh.indices[i]].pos;
        alike = p[0] == model.vertices[i].pos[0] && p[1] == model.vertices[i].pos[1] && p[2] == model.vertices[i].pos[2];
    }
    check(alike, "the model is the bust's mesh, not its fallback's");
    const burst::DotSurface dots = burst::DotSurface::bake(mesh, burst::bustDistance);
    check(dots.births == model.dots.births && dots.body == model.dots.body, "and its dots are that mesh's");
    check(dots.births.size() == 8u * 64 * 64 && dots.body.size() == 32u * 32 * 32, "as many texels as the textures take");
    check(burst::DotSurface::bake(SurfaceMesh{}, burst::bustDistance).births.empty(), "an empty mesh bears no dots");
}

}  // namespace

int main(int argc, char** argv) {
    aSphere();
    theSameSeedTheSameMesh();
    hardShapes();
    reachHoldsBack();
    // Before the asset loads the bust is a sphere (world::shapeDistance), and that must hold up too.
    const MeshSpec fallback = burst::bustSpec();
    sound(SurfaceMesh::build(fallback), fallback, "bust without its asset");
    if (argc > 1) {
        oneModelForEveryone(argv[1]);
        theBust(argv[1]);
    } else {
        check(false, "usage: surface_mesh_test <world_shapes.bin>");
    }
    if (failures == 0) std::printf("surface_mesh_test: all checks passed\n");
    return failures == 0 ? 0 : 1;
}
