#include "sound/Tuning.hpp"

#include <algorithm>
#include <cmath>
#include <cstring>

#include "sound/OutputPolicy.hpp"

namespace geode::sound::tuning {

namespace {

// The ranges are where the engine stays sensible, not what sounds best; the defaults are the tuned values.
constexpr Slot kGain{1.0f, 0.0f, 4.0f};
constexpr Slot kThreshold{0.0f, 0.0f, 1.0f};
constexpr Slot kOffset{0.0f, -1.0f, 1.0f};
constexpr Slot kAttack{policy::kShaped.attack, 0.0f, 1.0f};
constexpr Slot kRelease{policy::kShaped.release, 0.0f, 2.0f};
// The slots an older save holds that nothing reads any more: this many, from this one on.
constexpr int kGoneSlots = 6;
constexpr int kGoneFrom = GEODE_SOUND_TUNING_REACTIVITY;

constexpr std::array<Slot, kSlots> kTable{{
    kGain, kGain, kGain,
    kThreshold, kThreshold, kThreshold,
    kOffset, kOffset, kOffset,
    kAttack, kAttack, kAttack,
    kRelease, kRelease, kRelease,
    {1.0f, 0.0f, 3.0f},        // reactivity
    {1.0f, 0.0f, 4.0f},        // speed
    {2.0f, 1.0f, 4.0f},        // onsetThreshold
    {2.5f, 1.5f, 4.0f},        // hardCutLevel
    {60.0f, 5.0f, 180.0f},     // hardCutHalfLife, seconds
    {0.35f, 0.1f, 0.9f},       // pitchThreshold
    {0.08f, 0.02f, 0.5f},      // noteHold, seconds
    {-60.0f, -90.0f, -30.0f},  // silenceDb
    {0.0f, -24.0f, 24.0f},     // inputTrimDb
}};

}  // namespace

const std::array<Slot, kSlots>& slots() { return kTable; }

void clamp(float* values, int count) {
    if (!values) return;
    const int n = std::min(count, kSlots);
    for (int i = 0; i < n; ++i) {
        const Slot& s = kTable[static_cast<size_t>(i)];
        values[i] = std::isfinite(values[i]) ? std::clamp(values[i], s.lo, s.hi) : s.def;
    }
}

bool resolve(const float* saved, int count, float* out) {
    if (!out) return false;
    const bool older = count == kSlots + kGoneSlots || count == kSlots + kGoneSlots - 1;
    const bool usable = saved && (count == kSlots || older);
    for (int i = 0; i < kSlots; ++i) {
        const auto slot = static_cast<size_t>(i);
        const int from = older && i >= kGoneFrom ? i + kGoneSlots : i;
        out[i] = !usable ? kTable[slot].def : from < count ? saved[from] : 0.0f;
    }
    if (usable) clamp(out, kSlots);
    return usable;
}

GeodeSoundTuning defaults() {
    float v[kSlots];
    for (int i = 0; i < kSlots; ++i) v[i] = kTable[static_cast<size_t>(i)].def;
    GeodeSoundTuning t;
    std::memcpy(&t, v, sizeof t);
    return t;
}

GeodeSoundTuning clamp(const GeodeSoundTuning& t) {
    float v[kSlots];
    std::memcpy(v, &t, sizeof v);
    clamp(v, kSlots);
    GeodeSoundTuning out;
    std::memcpy(&out, v, sizeof out);
    return out;
}

}  // namespace geode::sound::tuning
