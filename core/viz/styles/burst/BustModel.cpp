#include "viz/styles/burst/BustModel.hpp"

#include <algorithm>
#include <atomic>
#include <cmath>
#include <condition_variable>
#include <mutex>
#include <system_error>
#include <thread>
#include <utility>

#include "util/ThreadNice.hpp"
#include "viz/styles/burst/BustShape.hpp"
#include "viz/styles/shader/WorldAssets.hpp"

namespace geode::viz::burst {

namespace {

uint8_t byteOf(float v) { return static_cast<uint8_t>(std::lround(std::clamp(v, 0.0f, 1.0f) * 255.0f)); }
int16_t shortOf(float v) { return static_cast<int16_t>(std::lround(std::clamp(v, -1.0f, 1.0f) * 32767.0f)); }

// Three corners a triangle, none shared: a corner knows its place in its facet, which a shared point cannot.
std::vector<BustModel::Vertex> cornersOf(const SurfaceMesh& mesh) {
    std::vector<BustModel::Vertex> out;
    out.reserve(mesh.indices.size());
    for (size_t i = 0; i < mesh.indices.size(); ++i) {
        const SurfaceMesh::Vertex& v = mesh.vertices[mesh.indices[i]];
        const SurfaceMesh::Corner& c = mesh.corners[i];
        out.push_back({{v.pos[0], v.pos[1], v.pos[2]},
                       {shortOf(v.normal[0]), shortOf(v.normal[1]), shortOf(v.normal[2]), shortOf(v.open)},
                       {static_cast<uint8_t>(v.band), byteOf(SurfaceMesh::push(v.weight, v.spike)), byteOf(c.facet[0]), byteOf(c.facet[1])},
                       {byteOf(c.tone), byteOf(v.weight), 0, 0}});
    }
    return out;
}

// The process's one build. The thread is joined here, so at exit it is over before anything it reads is gone.
class Build {
public:
    ~Build() {
        if (worker_.joinable()) worker_.join();
    }

    void start(BustModel::ReadShapes read) {
        {
            std::lock_guard<std::mutex> hold(lock_);
            if (started_) return;
            started_ = true;
            try {
                worker_ = std::thread([this, read] {
                    // Not the draw thread's own rank, which it would take: no frame waits for this.
                    util::setThreadNice(util::kDefaultNice);
                    run(read);
                });
                return;
            } catch (const std::system_error&) {
                // No thread to be had: built here instead, once.
            }
        }
        run(read);
    }

    void finishReading() {
        if (ready_.load(std::memory_order_acquire)) return;
        std::unique_lock<std::mutex> hold(lock_);
        changed_.wait(hold, [this] { return read_ || !started_; });
    }

    const BustModel* ready() const { return ready_.load(std::memory_order_acquire) ? &model_ : nullptr; }

    const BustModel& wait() {
        std::unique_lock<std::mutex> hold(lock_);
        changed_.wait(hold, [this] { return ready_.load(std::memory_order_acquire); });
        return model_;
    }

private:
    void run(const BustModel::ReadShapes& read) {
        if (!world::hasShapes() && read) {
            if (const auto shapes = read()) world::setShapeVolumes(std::vector<uint8_t>(shapes->begin(), shapes->end()));
        }
        {
            std::lock_guard<std::mutex> hold(lock_);
            read_ = true;
        }
        changed_.notify_all();
        const SurfaceMesh mesh = SurfaceMesh::build(bustSpec());
        model_.vertices = cornersOf(mesh);
        model_.dots = DotSurface::bake(mesh, bustDistance);
        {
            std::lock_guard<std::mutex> hold(lock_);
            ready_.store(true, std::memory_order_release);
        }
        changed_.notify_all();
    }

    std::mutex lock_;
    std::condition_variable changed_;
    bool started_ = false;
    bool read_ = false;
    std::atomic<bool> ready_{false};
    BustModel model_;   // the worker's until ready_, then never written
    std::thread worker_;
};

Build& theBuild() {
    static Build build;
    return build;
}

}  // namespace

void BustModel::start(ReadShapes read) { theBuild().start(std::move(read)); }
void BustModel::finishReading() { theBuild().finishReading(); }
const BustModel* BustModel::ready() { return theBuild().ready(); }
const BustModel& BustModel::wait() { return theBuild().wait(); }

}  // namespace geode::viz::burst
