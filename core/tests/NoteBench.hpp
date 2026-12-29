#pragma once
// What notes_test and arp_glide_test share: sounds made note by note, heard through the engine's own two spectra and
// ops::Notes, and the notes told compared with the ones played.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <memory>
#include <numbers>
#include <span>
#include <vector>

#include "sound/Fft.hpp"
#include "sound/ops/Notes.hpp"

namespace notebench {

inline int failures = 0;

#define CHECK(cond, ...)                                                          \
    do {                                                                          \
        if (!(cond)) {                                                            \
            notebench::failures++;                                                \
            std::printf("FAIL %s:%d %s: ", __FILE__, __LINE__, #cond);            \
            std::printf(__VA_ARGS__);                                             \
            std::printf("\n");                                                    \
        }                                                                         \
    } while (0)

namespace ops = geode::sound::ops;
constexpr double kTau = 2.0 * std::numbers::pi;

// Every setting at its default.
inline std::vector<float> defaults(std::span<const geode::sound::net::SettingInfo> settings) {
    std::vector<float> set;
    for (const auto& s : settings) set.push_back(s.fallback);
    return set;
}

struct Sound {
    int rate;
    std::vector<float> x;
    uint32_t seed = 1;

    Sound(int r, double seconds) : rate(r), x(static_cast<size_t>(seconds * r)) {}

    // A plucked saw of ten overtones. `to` and `slide`: it slides there over the last `slide` seconds but 0.3.
    void note(double at, double seconds, float pitch, float level, float decay = 1.5f, float to = 0.0f, double slide = 0.0, float wobble = 0.0f) {
        const auto first = static_cast<size_t>(at * rate);
        const auto n = static_cast<size_t>(seconds * rate);
        double phase = 0.0;
        for (size_t i = 0; i < n && first + i < x.size(); i++) {
            const double t = static_cast<double>(i) / rate;
            double p = pitch;
            if (slide > 0.0) p += (to - pitch) * std::clamp((t - (seconds - 0.3 - slide)) / slide, 0.0, 1.0);
            if (wobble > 0.0f) p += wobble * std::sin(kTau * 5.5 * t);
            const double hz = 440.0 * std::exp2((p - 69.0) / 12.0);
            phase += kTau * hz / rate;
            double v = 0.0;
            for (int h = 1; h <= 10 && hz * h < 0.45 * rate; h++) v += std::sin(h * phase) / h;
            const double edge = std::min({1.0, t / 0.003, (seconds - t) / 0.01});
            x[first + i] += static_cast<float>(level * v * edge * std::exp(-decay * t));
        }
    }

    void noise(double at, double seconds, float level) {
        const auto first = static_cast<size_t>(at * rate);
        const auto n = static_cast<size_t>(seconds * rate);
        for (size_t i = 0; i < n && first + i < x.size(); i++) {
            seed = seed * 1664525u + 1013904223u;
            x[first + i] += level * (static_cast<float>(seed >> 8) / 8388608.0f - 1.0f);
        }
    }
};

// The front end's two spectra and ops::Notes behind them.
class Chain {
public:
    static constexpr int kHop = 512;
    explicit Chain(const Sound& s)
        : sound_(s), format_{static_cast<float>(s.rate), kHop}, longFft_(kLong), shortFft_(kLong / 2), window_(kLong), longMag_(kLong / 2 + 1),
          mag_(kLong / 4 + 1), flow_(ops::flow::kWidth) {
        const std::array<int, 3> in = {static_cast<int>(longMag_.size()), static_cast<int>(mag_.size()), ops::flow::kWidth};
        std::array<int, ops::Notes::kOutputs> widths{};
        CHECK(notes_.configure(format_, defaults(ops::kNotesSettings), in, widths), "configure");
        for (const int w : widths) wires_.emplace_back(static_cast<size_t>(w), 0.0f);
        for (std::vector<float>& w : wires_) outs_.push_back(w);
    }

    bool next() {
        end_ += kHop;
        if (end_ > sound_.x.size()) return false;
        const double power = window(longFft_, kLong, longMag_, 1.0f);
        window(shortFft_, kLong / 2, mag_, 8.0f / kLong);
        flow_[ops::flow::kSilent] = power < 1e-9 ? 1.0f : 0.0f;
        hop_ = {static_cast<std::int64_t>(end_), static_cast<float>(kHop) / format_.rate};
        const std::array<std::span<const float>, 3> in = {longMag_, mag_, flow_};
        notes_.step(hop_, in, outs_);
        return true;
    }
    void restart() {
        end_ = 0;
        notes_.reset();
    }

    double seconds() const { return static_cast<double>(end_) / format_.rate; }
    float note(int channel, size_t slot) const { return wires_[static_cast<size_t>(channel)][slot]; }
    const std::vector<float>& wire(int output) const { return wires_[static_cast<size_t>(output)]; }
    const std::vector<float>& flow() const { return flow_; }
    const std::vector<float>& longMag() const { return longMag_; }
    const geode::sound::net::Hop& hop() const { return hop_; }
    const geode::sound::net::Format& format() const { return format_; }

private:
    static constexpr int kLong = 4096;

    double window(geode::sound::Fft& fft, int n, std::vector<float>& mag, float scale) {
        double power = 0.0;
        for (int i = 0; i < n; i++) {
            const auto from = static_cast<std::int64_t>(end_) - n + i;
            const float v = from < 0 ? 0.0f : sound_.x[static_cast<size_t>(from)];
            power += static_cast<double>(v) * v / n;
            window_[static_cast<size_t>(i)] = v * static_cast<float>(0.5 - 0.5 * std::cos(kTau * i / n));
        }
        fft.magnitudes(window_.data(), mag.data());
        for (float& m : mag) m *= scale;
        return power;
    }

    const Sound& sound_;
    geode::sound::net::Format format_;
    geode::sound::Fft longFft_;
    geode::sound::Fft shortFft_;
    std::vector<float> window_;
    std::vector<float> longMag_;
    std::vector<float> mag_;
    std::vector<float> flow_;
    ops::Notes notes_;
    std::vector<std::vector<float>> wires_;
    std::vector<std::span<float>> outs_;
    geode::sound::net::Hop hop_;
    size_t end_ = 0;
};

struct Played {
    double at;
    float pitch;
};
struct Told {
    double at;
    float pitch;
    float start;
};

inline std::vector<Told> hear(const Sound& s) {
    Chain chain(s);
    std::vector<Told> told;
    while (chain.next()) {
        for (size_t i = 0; i < ops::notes::kSlots; i++) {
            const float start = chain.note(ops::notes::kStart, i);
            if (start > 0.0f) told.push_back({chain.seconds(), chain.note(ops::notes::kPitch, i), start});
        }
    }
    return told;
}

struct Score {
    int found = 0;
    int extra = 0;
    double latest = 0.0;
    float off = 0.0f;
};

inline Score compare(const std::vector<Played>& played, const std::vector<Told>& told) {
    Score s;
    std::vector<bool> used(told.size());
    for (const Played& p : played) {
        for (size_t i = 0; i < told.size(); i++) {
            const double late = told[i].at - p.at;
            const float off = std::fabs(told[i].pitch - p.pitch);
            if (used[i] || late < 0.0 || late > 0.15 || off > 0.5f) continue;
            used[i] = true;
            s.found++;
            s.latest = std::max(s.latest, late);
            s.off = std::max(s.off, off);
            break;
        }
    }
    s.extra = static_cast<int>(std::count(used.begin(), used.end(), false));
    return s;
}

}  // namespace notebench
