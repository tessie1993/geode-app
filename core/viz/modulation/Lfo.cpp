#include "viz/modulation/Lfo.hpp"

#include <algorithm>
#include <cmath>
#include <cstdint>

#include "viz/modulation/VisualSafety.hpp"

namespace geode::viz {

bool chainOf(LfoTarget target, ModChain& out) {
    const int k = static_cast<int>(target) - static_cast<int>(LfoTarget::Lfo1Rate);
    if (k < 0 || k >= 2 * LfoEngine::kSlots) return false;
    out = {k / 2, k % 2 == 0 ? ModChainField::Rate : ModChainField::Depth};
    return true;
}

bool isLuminanceTarget(LfoTarget target) {
    // The DNA still deals the retired Palette blend. It moves nothing, but the next style's route in its place goes
    // on from its value, so it is smoothed as it always was.
    if (target == LfoTarget::PaletteMix) return true;
    const int slot = paramSlotOf(target);
    return slot >= 0 && (kParamMods[static_cast<size_t>(slot)].flags & kModLight) != 0;
}

float shape(float value, ModCurve curve) {
    const float m = std::clamp(std::fabs(value), 0.0f, 1.0f);
    float shaped = m;
    switch (curve) {
        case ModCurve::Linear: shaped = m; break;
        case ModCurve::Exponential: shaped = m * m; break;
        case ModCurve::Logarithmic: shaped = std::sqrt(m); break;
        case ModCurve::Smooth: shaped = m * m * (3.0f - 2.0f * m); break;
    }
    return value < 0.0f ? -shaped : shaped;
}

void applyLfoTargetInPlace(SceneParams& r, LfoTarget target, float v) {
    const int slot = paramSlotOf(target);
    if (slot < 0) return;
    const ParamSpec& spec = SceneParams::schema()[static_cast<size_t>(slot)];
    const float moved = r.getSlot(slot) + v * kParamMods[static_cast<size_t>(slot)].scale;
    r.setSlot(slot, spec.kind == ParamKind::Circular ? moved : std::clamp(moved, spec.min, spec.max));
}

int paramSlotOf(LfoTarget target) { return modtable::slotOf(static_cast<int>(target)); }

const std::array<float, LfoEngine::kSlots>& LfoEngine::tick(float dt) {
    // A step that is no time is a stopped step: it would stay in the phases for good.
    if (!std::isfinite(dt)) dt = 0.0f;
    for (int i = 0; i < kSlots; i++) {
        out_[i] = 0.0f;
        const LfoConfig& c = configs[i];
        if (!c.enabled || c.target == LfoTarget::None) continue;
        const float depth = config::clampTo(config::Slot::lfo_depth, std::isfinite(c.depth) ? c.depth : 0.0f);
        out_[i] = oscillator(i, c, dt) * depth;
    }
    return out_;
}

void LfoEngine::apply(SceneParams& p, const std::array<float, kSlots>& values) const {
    for (int i = 0; i < kSlots; i++) {
        if (!configs[i].enabled) continue;
        applyLfoTargetInPlace(p, configs[i].target, values[i]);
    }
}

float LfoEngine::held(int i, std::uint32_t cycle) const {
    std::uint32_t h = kSeed ^ (static_cast<std::uint32_t>(i + 1) * 0x85EBCA6Bu) ^ (cycle * 0xC2B2AE35u);
    h ^= h >> 16;
    h *= 0x7FEB352Du;
    h ^= h >> 15;
    h *= 0x846CA68Bu;
    h ^= h >> 16;
    return static_cast<float>(h >> 8) / 8388608.0f - 1.0f;
}

float LfoEngine::oscillator(int i, const LfoConfig& c, float dt) {
    // clamp passes NaN: a period that is no number runs at the default.
    const float period = std::clamp(std::isfinite(c.rateSeconds) ? c.rateSeconds : LfoConfig::kDefaultRateSeconds,
                                    LfoConfig::kMinRateSeconds, LfoConfig::kMaxRateSeconds);
    const float rate = safety::limitLfoRate(std::clamp(1.0f / period, kMinRateHz, kMaxRateHz), c.target);
    const float turned = phases_[i] + rate * dt;
    const float whole = std::floor(turned);
    // The count wraps as an unsigned does. A negative or huge float converted straight to uint32_t is undefined.
    cycle_[i] += static_cast<std::uint32_t>(static_cast<std::int64_t>(std::fmod(whole, 4294967296.0f)));
    const float ph = phases_[i] = turned - whole;
    switch (c.wave) {
        case LfoWave::Sine: return std::sin(ph * kTau);
        case LfoWave::Triangle: return 4.0f * std::fabs(ph - 0.5f) - 1.0f;
        case LfoWave::RandomGlide: {
            // Each cycle glides from its own value to the next one's, so the output is continuous across
            // the wrap; the very first cycle leaves from rest (0).
            const float from = cycle_[i] == 0 ? 0.0f : held(i, cycle_[i]);
            const float t = ph * ph * (3.0f - 2.0f * ph);
            return from + (held(i, cycle_[i] + 1) - from) * t;
        }
    }
    return 0.0f;
}

}  // namespace geode::viz
