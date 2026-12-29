// Host-side checks for the random wave of core/viz/modulation/Lfo (LfoWave::RandomGlide), one of the shapes the Auto
// Director deals its slow waves. No GL.
//
// Each cycle glides from one value to the next with no step, the first leaving from rest; the values use the whole
// swing, differ per slot and are the same at 30, 60 and 120 fps and from run to run; a wave on brightness or on the
// palette turns no faster than the flash rate; and a step that is no number never stays in a wave.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <string>
#include <vector>

#include "viz/modulation/Lfo.hpp"
#include "viz/modulation/VisualSafety.hpp"

using namespace geode::viz;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

LfoConfig wave(LfoWave shape, float rateSeconds, LfoTarget target = LfoTarget::Zoom) {
    LfoConfig c;
    c.enabled = true;
    c.target = target;
    c.wave = shape;
    c.rateSeconds = rateSeconds;
    c.depth = 1.0f;
    return c;
}

// Slot `slot`'s output at the end of each `period`-second cycle, where the glide has just reached the cycle's value.
std::vector<float> cycleEnds(LfoEngine e, size_t slot, float fps, float period, int cycles) {
    std::vector<float> out;
    const int perCycle = static_cast<int>(std::lround(period * fps));
    for (int i = 1; i <= perCycle * cycles; ++i) {
        const float v = e.tick(1.0f / fps)[slot];
        if (i % perCycle == perCycle - 1) out.push_back(v);
    }
    return out;
}

LfoEngine glides(float period) {
    LfoEngine e;
    for (LfoConfig& c : e.configs) c = wave(LfoWave::RandomGlide, period);
    return e;
}

void aGlideNeverStepsAndUsesTheWholeSwing() {
    LfoEngine e = glides(2.0f);
    float last = 0.0f;
    float worst = 0.0f;
    for (int i = 0; i < 60 * 80; ++i) {  // 40 cycles
        const float v = e.tick(1.0f / 60.0f)[0];
        check(v >= -1.0f && v <= 1.0f, "a random wave stays in -1..1");
        worst = std::max(worst, std::fabs(v - last));
        last = v;
    }
    // A full swing of 2 over a 2 s cycle, at smoothstep's steepest (1.5x the mean).
    check(worst > 0.0f && worst <= 1.5f / 60.0f + 1e-3f, "it glides, leaving from rest: no step anywhere (" + std::to_string(worst) + ")");
    const std::vector<float> values = cycleEnds(glides(2.0f), 0, 60.0f, 2.0f, 40);
    check(*std::min_element(values.begin(), values.end()) < -0.6f && *std::max_element(values.begin(), values.end()) > 0.6f,
          "its values use the whole swing");
}

void sameAtEveryFrameRateAndRun() {
    const LfoEngine e = glides(2.0f);
    const auto at30 = cycleEnds(e, 0, 30.0f, 2.0f, 12);
    const auto at60 = cycleEnds(e, 0, 60.0f, 2.0f, 12);
    const auto at120 = cycleEnds(e, 0, 120.0f, 2.0f, 12);
    for (size_t k = 0; k < at60.size(); ++k) {
        check(std::fabs(at30[k] - at60[k]) < 0.03f && std::fabs(at120[k] - at60[k]) < 0.03f,
              "a random wave is the same at 30, 60 and 120 fps");
    }
    check(at60 == cycleEnds(glides(2.0f), 0, 60.0f, 2.0f, 12), "and from run to run");
    const auto second = cycleEnds(e, 1, 60.0f, 2.0f, 12);
    const auto third = cycleEnds(e, 2, 60.0f, 2.0f, 12);
    check(at60 != second && second != third && at60 != third, "each slot has its own random values");
}

// A wave on a luminance target, or on the palette's position (which swaps the picture's colours), is held to the flash rate.
void lightAndColourTurnNoFasterThanTheFlashRate() {
    check(safety::limitLfoRate(20.0f, LfoTarget::Brightness) <= safety::kWcagFlashesPerSecond &&
              safety::limitLfoRate(20.0f, LfoTarget::PaletteShift) <= safety::kWcagFlashesPerSecond &&
              safety::limitLfoRate(20.0f, LfoTarget::Zoom) == 20.0f,
          "light and colour are held to the flash rate, motion is not");
    LfoEngine e;
    e.configs[0] = wave(LfoWave::Triangle, 0.05f, LfoTarget::Brightness);
    e.configs[1] = wave(LfoWave::Triangle, 0.05f, LfoTarget::Zoom);
    std::array<int, 2> turns{};
    std::array<float, 2> last{};
    std::array<bool, 2> rising{};
    for (int i = 0; i < 240 * 10; ++i) {
        const auto& v = e.tick(1.0f / 240.0f);
        for (size_t k = 0; k < turns.size(); ++k) {
            const bool up = v[k] > last[k];
            if (i > 0 && up && !rising[k]) ++turns[k];
            rising[k] = up;
            last[k] = v[k];
        }
    }
    check(turns[0] <= 31, "a wave on brightness turns at most three times a second (" + std::to_string(turns[0]) + " in 10 s)");
    check(turns[1] >= 190, "the same wave on zoom runs at its own 20 Hz (" + std::to_string(turns[1]) + " in 10 s)");
}

// One step of NaN is a stopped step, and settings that are no number run as numbers: nothing stays in the slot.
void aNonFiniteStepDoesNotLatch() {
    LfoEngine e;
    LfoEngine clean;
    e.configs[0] = clean.configs[0] = wave(LfoWave::Sine, 1.0f);
    e.configs[1] = clean.configs[1] = wave(LfoWave::RandomGlide, 1.0f);
    e.tick(std::nanf(""));
    bool same = true;
    for (int i = 0; i < 120; ++i) same = same && e.tick(1.0f / 60.0f) == clean.tick(1.0f / 60.0f);
    check(same, "a NaN step is a stopped step");
    e.configs[0].depth = std::nanf("");
    e.configs[1].rateSeconds = std::nanf("");
    const auto& out = e.tick(1.0f / 60.0f);
    check(out[0] == 0.0f && std::isfinite(out[1]), "a NaN depth is none and a NaN period is the default one");
}

}  // namespace

int main() {
    aGlideNeverStepsAndUsesTheWholeSwing();
    sameAtEveryFrameRateAndRun();
    lightAndColourTurnNoFasterThanTheFlashRate();
    aNonFiniteStepDoesNotLatch();
    if (failures == 0) std::printf("lfo_random_test: ok\n");
    return failures == 0 ? 0 : 1;
}
