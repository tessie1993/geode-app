#include "viz/resolver/StyleKnobPlayer.hpp"

#include <algorithm>
#include <array>
#include <bitset>
#include <cmath>
#include <optional>
#include <utility>

namespace geode::signal {

namespace {

using viz::SceneParams;
using viz::nodes::NodeType;
using viz::nodes::Program;
using viz::nodes::Setup;

// Whether a knob off its rest feeds the op.
bool turnedInto(const Setup& setup, int op) {
    const Program& graph = *setup.program;
    std::array<int, viz::nodes::kMaxNodes * viz::nodes::kMaxInputs + 1> open{};
    size_t count = 0;
    std::bitset<viz::nodes::kMaxNodes> seen;
    open[count++] = op;
    while (count > 0) {
        const int at = open[--count];
        if (seen[static_cast<size_t>(at)]) continue;
        seen.set(static_cast<size_t>(at));
        const Program::Op& node = graph.ops[static_cast<size_t>(at)];
        if (node.type == NodeType::Knob) {
            const size_t knob = static_cast<size_t>(node.at);
            if (setup.knobs[knob] != graph.knobs[knob].fallback) return true;
        }
        for (int i = 0; i < node.inputs; ++i) open[count++] = node.in[static_cast<size_t>(i)];
    }
    return false;
}

viz::nodes::KnobValues atRest(const Program& graph) {
    viz::nodes::KnobValues knobs{};
    for (size_t i = 0; i < graph.knobs.size(); ++i) knobs[i] = graph.knobs[i].fallback;
    return knobs;
}

}  // namespace

void StyleKnobPlayer::clear() {
    player_.set(Setup());
    hears_ = false;
    letGo_ = -1.0f;
    set_.reset();
    keeping_.reset();
    hold_.fill(0.0f);
}

void StyleKnobPlayer::aim(const std::shared_ptr<const viz::knobs::TurnedKnobs>& turned, const std::string& styleId) {
    const bool fresh = !aimed_ || styleId != styleId_;
    if (!fresh && turned == turned_) return;
    aimed_ = true;
    turned_ = turned;
    if (fresh) {
        styleId_ = styleId;
        if (playing()) clear();
    }
    std::optional<Setup> to = turned ? turned->of(styleId) : std::nullopt;
    if (!to && !playing()) return;
    set_.reset();
    if (!to) {
        player_.setKnobs(atRest(*player_.program()));
        letGo_ = kLetGoSeconds;
        return;
    }
    letGo_ = -1.0f;
    bool hears = false;
    for (const Program::Out& out : to->program->outs) {
        if (!out.steady) {
            hears = true;
        } else if (out.target.slot >= 0 && turnedInto(*to, out.op)) {
            set_.set(static_cast<size_t>(out.target.slot));
        }
    }
    if (playing()) {
        player_.setKnobs(to->knobs);
        return;
    }
    hears_ = hears;
    const viz::nodes::KnobValues knobs = to->knobs;
    if (fresh) {
        keeping_ = set_;
        for (size_t i = 0; i < hold_.size(); ++i) hold_[i] = set_[i] ? 1.0f : 0.0f;
    } else {
        // It stands at rest first, for the turn to ease out of.
        to->knobs = atRest(*to->program);
    }
    player_.set(std::move(*to));
    player_.settle(0.0f);
    player_.setKnobs(knobs);
}

void StyleKnobPlayer::settle(float seconds) {
    if (!playing()) return;
    if (letGo_ >= 0.0f) {
        letGo_ -= seconds;
        if (letGo_ <= 0.0f) {
            clear();
            return;
        }
    }
    player_.settle(seconds);
    keeping_ |= set_;
    const float step = seconds / kHoldSeconds;
    for (size_t i = 0; i < hold_.size(); ++i) {
        if (!keeping_[i]) continue;
        hold_[i] = std::clamp(hold_[i] + (set_[i] ? step : -step), 0.0f, 1.0f);
        if (!set_[i] && hold_[i] <= 0.0f) keeping_.reset(i);
    }
}

void StyleKnobPlayer::keep(SceneParams& p, const SceneParams& look) const {
    if (keeping_.none()) return;
    for (size_t i = 0; i < hold_.size(); ++i) {
        if (!keeping_[i]) continue;
        const int slot = static_cast<int>(i);
        const float to = look.getSlot(slot);
        const float from = p.getSlot(slot);
        float gap = to - from;
        if (SceneParams::schema()[i].kind == viz::ParamKind::Circular) gap -= std::round(gap);
        p.setSlot(slot, hold_[i] >= 1.0f ? to : from + gap * hold_[i]);
    }
}

void StyleKnobPlayer::lift(SceneParams& p, const SceneParams& bare) const {
    if (keeping_.none()) return;
    for (size_t i = 0; i < hold_.size(); ++i) {
        if (keeping_[i]) p.setSlot(static_cast<int>(i), bare.getSlot(static_cast<int>(i)));
    }
}

}  // namespace geode::signal
