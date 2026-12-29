#include "viz/nodes/GraphPlayer.hpp"

#include <algorithm>
#include <cmath>
#include <utility>

#include "sound/DriveGain.hpp"

namespace geode::viz::nodes {

namespace {

// `value` moved by an out that stands at x, which `reach` scales, and held to its param's range.
float moved(const Program::Out& out, float value, float reach, float x) {
    const float to = out.multiply ? value * (1.0f + reach * (x - 1.0f)) : value + reach * x * out.target.scale;
    const ParamSpec& spec = SceneParams::schema()[static_cast<size_t>(out.target.slot)];
    return std::clamp(to, spec.min, spec.max);
}

}  // namespace

void GraphPlayer::set(Setup setup) {
    setup_ = std::move(setup);
    if (!loaded()) {
        runner_.reset();
        sectionChangeOwed_ = false;
        return;
    }
    runner_ = std::make_unique<NodeRunner>(setup_.program);
    size_t wide = 0;
    for (size_t i = 0; i < setup_.program->outs.size(); ++i) {
        if (const int width = channels(static_cast<int>(i)); width > 1) wide += static_cast<size_t>(width);
    }
    setsBefore_.assign(wide, 0.0f);
    restart();
}

void GraphPlayer::play(std::uint32_t seed) {
    if (seed == seed_) return;
    seed_ = seed;
    restart();
}

void GraphPlayer::restart() {
    heard_ = false;
    heardFor_ = 0.0f;
    if (runner_ != nullptr) runner_->reset(seed_);
}

void GraphPlayer::hop(const GeodeSoundFrame& frame, const HopTime& time, std::int64_t position, std::int64_t length) {
    if (!loaded()) return;
    const int outs = static_cast<int>(setup_.program->outs.size());
    const auto keep = [&] {
        auto to = setsBefore_.begin();
        for (int i = 0; i < outs; ++i) {
            before_[static_cast<size_t>(i)] = runner_->out(i);
            if (channels(i) > 1) to = std::ranges::copy(runner_->outSet(i), to).out;
        }
        gainBefore_ = gain_;
    };
    if (heard_) keep();
    if (sectionChangeOwed_) {
        GeodeSoundFrame told = frame;
        told.sectionChange = 1.0f;
        runner_->step(told, time, &setup_.knobs);
        sectionChangeOwed_ = false;
    } else {
        runner_->step(frame, time, &setup_.knobs);
    }
    gain_ = sound::driveGain(frame);
    if (!heard_) keep();
    heard_ = true;
    heardFor_ = std::min(heardFor_ + time.seconds, 60.0f);
    position_ = position;
    length_ = length;
}

void GraphPlayer::at(std::int64_t position) {
    if (!loaded()) return;
    const double part = length_ > 0 ? static_cast<double>(position - position_) / static_cast<double>(length_) : 1.0;
    part_ = static_cast<float>(std::clamp(part, 0.0, 1.0));
}

std::pair<float, float> GraphPlayer::hops(int i, int channel) const {
    if (!loaded() || i < 0 || i >= static_cast<int>(setup_.program->outs.size()) || channel < 0 || channel >= channels(i)) return {0.0f, 0.0f};
    const float now = channels(i) == 1 ? runner_->out(i) : runner_->outSet(i)[static_cast<size_t>(channel)];
    if (setup_.program->outs[static_cast<size_t>(i)].steady) return {now, now};
    if (!heard_) return {0.0f, 0.0f};
    if (channels(i) == 1) return {before_[static_cast<size_t>(i)], now};
    size_t at = static_cast<size_t>(channel);
    for (int k = 0; k < i; ++k) at += channels(k) > 1 ? static_cast<size_t>(channels(k)) : 0;
    return {setsBefore_[at], now};
}

float GraphPlayer::out(int i) const { return out(i, 0); }

float GraphPlayer::out(int i, int channel) const {
    const auto [from, to] = hops(i, channel);
    return from + (to - from) * part_;
}

float GraphPlayer::turned(int i, int channel, float turns) const {
    const auto [from, to] = hops(i, channel);
    const float gone = (to - from) * turns;
    return from * turns + (gone - std::round(gone)) * part_;
}

void GraphPlayer::apply(SceneParams& p, float reach) const {
    if (!loaded() || !heard_) return;
    const float scale = std::clamp(reach, 0.0f, 1.0f) * std::clamp(p.reactAmount, 0.0f, 2.0f) * gain();
    if (!(scale > 0.0f)) return;
    for (size_t i = 0; i < setup_.program->outs.size(); ++i) {
        const Program::Out& out = setup_.program->outs[i];
        if (out.steady || out.target.slot < 0) continue;
        const float value = p.getSlot(out.target.slot);
        if (out.target.circular) {
            // Not scaled: one turn has to stay one turn, or a hue that goes round jumps at its seam. One that wrapped between
            // the two hops goes on the short way, not back through every colour.
            const float turns = out.amount * out.target.scale;
            p.setSlot(out.target.slot, value + std::clamp(reach, 0.0f, 1.0f) * turned(static_cast<int>(i), 0, turns));
            continue;
        }
        p.setSlot(out.target.slot, moved(out, value, scale * out.amount, this->out(static_cast<int>(i))));
    }
}

void GraphPlayer::settle(float dt) {
    if (steady()) runner_->settle(dt, &setup_.knobs);
}

void GraphPlayer::applySteady(SceneParams& p) const {
    if (!steady()) return;
    for (size_t i = 0; i < setup_.program->outs.size(); ++i) {
        const Program::Out& out = setup_.program->outs[i];
        if (!out.steady || out.target.slot < 0) continue;
        const float x = runner_->out(static_cast<int>(i));
        const float value = p.getSlot(out.target.slot);
        p.setSlot(out.target.slot, out.target.circular ? value + out.amount * x * out.target.scale : moved(out, value, out.amount, x));
    }
}

}  // namespace geode::viz::nodes
