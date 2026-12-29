#include "viz/nodes/GraphPlayer.hpp"

#include <algorithm>
#include <cmath>
#include <utility>

#include "sound/DriveGain.hpp"

namespace geode::viz::nodes {

void GraphPlayer::set(std::shared_ptr<const Program> program) {
    program_ = std::move(program);
    if (program_ == nullptr) {
        runner_.reset();
        sectionChangeOwed_ = false;
        return;
    }
    if (runner_ == nullptr) runner_ = std::make_unique<NodeRunner>();
    restart();
}

void GraphPlayer::play(std::uint32_t seed) {
    if (seed == seed_) return;
    seed_ = seed;
    restart();
}

void GraphPlayer::restart() {
    heard_ = false;
    if (runner_ != nullptr) runner_->reset(seed_);
}

void GraphPlayer::hop(const GeodeSoundFrame& frame, const HopTime& time, std::int64_t position, std::int64_t length) {
    if (program_ == nullptr) return;
    const int outs = static_cast<int>(program_->outs.size());
    const auto keep = [&] {
        for (int i = 0; i < outs; ++i) before_[static_cast<size_t>(i)] = runner_->out(i);
        gainBefore_ = gain_;
    };
    if (heard_) keep();
    if (sectionChangeOwed_) {
        GeodeSoundFrame told = frame;
        told.sectionChange = 1.0f;
        runner_->step(*program_, told, time);
        sectionChangeOwed_ = false;
    } else {
        runner_->step(*program_, frame, time);
    }
    gain_ = sound::driveGain(frame);
    if (!heard_) keep();
    heard_ = true;
    position_ = position;
    length_ = length;
}

void GraphPlayer::at(std::int64_t position) {
    if (program_ == nullptr) return;
    const double part = length_ > 0 ? static_cast<double>(position - position_) / static_cast<double>(length_) : 1.0;
    part_ = static_cast<float>(std::clamp(part, 0.0, 1.0));
}

float GraphPlayer::out(int i) const {
    if (!heard_ || i < 0 || i >= static_cast<int>(program_->outs.size())) return 0.0f;
    const float from = before_[static_cast<size_t>(i)];
    return from + (runner_->out(i) - from) * part_;
}

void GraphPlayer::apply(SceneParams& p, float amount) const {
    if (program_ == nullptr || !heard_) return;
    const float scale = amount * std::clamp(p.reactAmount, 0.0f, 2.0f) * (gainBefore_ + (gain_ - gainBefore_) * part_);
    if (!(scale > 0.0f)) return;
    for (size_t i = 0; i < program_->outs.size(); ++i) {
        const Program::Out& out = program_->outs[i];
        if (out.target.slot < 0) continue;
        const size_t slot = static_cast<size_t>(out.target.slot);
        const float value = p.getSlot(out.target.slot);
        const float reach = scale * out.amount;
        if (out.target.circular) {
            // Not scaled: one turn has to stay one turn, or a hue that goes round jumps at its seam. One that wrapped between
            // the two hops goes on the short way, not back through every colour.
            const float turns = out.amount * out.target.scale;
            const float from = before_[i] * turns;
            const float gone = runner_->out(static_cast<int>(i)) * turns - from;
            p.setSlot(out.target.slot, value + from + (gone - std::round(gone)) * part_);
            continue;
        }
        const float x = this->out(static_cast<int>(i));
        const float moved = out.multiply ? value * (1.0f + reach * (x - 1.0f)) : value + reach * x * out.target.scale;
        const ParamSpec& spec = SceneParams::schema()[slot];
        p.setSlot(out.target.slot, std::clamp(moved, spec.min, spec.max));
    }
}

}  // namespace geode::viz::nodes
