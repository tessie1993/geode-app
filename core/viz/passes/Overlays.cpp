#include "viz/passes/Overlays.hpp"

namespace geode::viz {

void Overlays::recreate() {
    release();
    wanted_ = true;
}

fluid::FlowField* Overlays::useFlow() {
    if (!flow_ && wanted_) {
        flow_.emplace(loader_);
        building_ = true;
        ticket_ = programs_.requestSet(
            "the flow field", [this] { flow_->create(); }, [this] { flow_->release(); },
            [this](bool built) {
                building_ = false;
                if (built && width_ > 0 && height_ > 0) flow_->resize(width_, height_);
            });
    }
    return flow();
}

void Overlays::resize(int width, int height) {
    width_ = width;
    height_ = height;
    if (flow_ && !building_) flow_->resize(width, height);
}

void Overlays::release() {
    programs_.cancel(ticket_);
    ticket_ = 0;
    building_ = false;
    if (flow_) flow_->release();
    flow_.reset();
    wanted_ = false;
}

void Overlays::stepFlow(const GeodeSoundFrame& features, float dt, const SceneParams& p, bool live) {
    if (flow()) flow_->step(features, dt, p, live);
}

}  // namespace geode::viz
