#pragma once
#include <array>
#include <cstdint>

#include "sound/network/Registry.hpp"

// The operators that come with the runner: the audio itself, its spectrum, the spectrum in pitch-spaced bands, and a level.
namespace geode::sound::net {

// The newest samples as the caller hands them over, once a hop.
struct Samples {
    std::span<const float> left;
    std::span<const float> right;  // the left's own for a mono source
};

// Where sound enters. Its first four outputs are windows, all as long as the longest any operator asks for, the newest
// sample last; the other four are the hop's new samples alone.
class Audio final : public Operator {
public:
    static constexpr int kOutputs = 8;
    static constexpr int kWindows = 4;

    // Before configure(): the windows' length, and the outputs something reads (a bit each). The rest carry nothing and
    // cost nothing.
    void ask(int window, uint32_t reads) {
        window_ = window;
        reads_ = reads;
    }
    // Before each step(). Fewer samples than the hop are taken as its last, after silence; none is a hop of silence.
    void hear(const Samples& samples) { samples_ = samples; }

    bool configure(const Format& format, std::span<const float> settings, std::span<const int> in, std::span<int> out) override;
    void step(const Hop& hop, std::span<const std::span<const float>> in, std::span<const std::span<float>> out) override;
    void reset() override { samples_ = {}; }

private:
    int window_ = 0;
    size_t hop_ = 0;
    uint32_t reads_ = 0;
    Samples samples_;
};

extern const OperatorType kAudio;
extern const OperatorType kSpectrum;
extern const OperatorType kBands;
extern const OperatorType kLevel;

}  // namespace geode::sound::net
