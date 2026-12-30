#include "sound/network/Builtins.hpp"

#include <algorithm>
#include <cmath>
#include <numbers>
#include <optional>
#include <vector>

#include "sound/Fft.hpp"

namespace geode::sound::net {

namespace {

// ---- spectrum

enum SpectrumSet { kSpectrumSize };
constexpr std::array kSpectrumSettings{powerOfTwo("size", 2048, 256, kMaxWindow, "samples")};

// The magnitudes of the newest `size` samples under a Hann window, as SoundEngine measures them: a full-scale sine reads 1.
class Spectrum final : public Operator {
public:
    bool configure(const Format&, std::span<const float> settings, std::span<const int> in, std::span<int> out) override {
        const int size = static_cast<int>(settings[kSpectrumSize]);
        if (in[0] < size) return false;
        if (!fft_ || fft_->size() != size) {
            fft_.emplace(size);
            windowed_.assign(static_cast<size_t>(size), 0.0f);
            hann_.resize(static_cast<size_t>(size));
            for (size_t i = 0; i < hann_.size(); ++i) {
                hann_[i] = static_cast<float>(0.5 - 0.5 * std::cos(2.0 * std::numbers::pi * static_cast<double>(i) / size));
            }
        }
        out[0] = size / 2 + 1;
        return true;
    }
    void step(const Hop&, std::span<const std::span<const float>> in, std::span<const std::span<float>> out) override {
        const std::span<const float> newest = in[0].last(hann_.size());
        for (size_t i = 0; i < hann_.size(); ++i) windowed_[i] = newest[i] * hann_[i];
        fft_->magnitudes(windowed_.data(), out[0].data());
        const float scale = 4.0f / static_cast<float>(hann_.size());
        for (float& v : out[0]) v *= scale;
    }
    void reset() override {}

private:
    std::optional<Fft> fft_;
    std::vector<float> hann_;
    std::vector<float> windowed_;
};

// ---- bands

enum BandsSet { kBandsLow, kBandsHigh, kBandsPerOctave };
constexpr std::array kBandsSettings{
    number("low", 27.5f, 10.0f, 20000.0f, "Hz"),
    number("high", 14080.0f, 10.0f, 20000.0f, "Hz"),
    number("perOctave", 12.0f, 0.5f, 48.0f),
};

int bandCount(std::span<const float> settings) {
    const double octaves = std::log2(static_cast<double>(settings[kBandsHigh]) / static_cast<double>(settings[kBandsLow]));
    // A hair over, so that a whole number of octaves is not one band short.
    return static_cast<int>(std::floor(octaves * static_cast<double>(settings[kBandsPerOctave]) + 1.0e-3)) + 1;
}

// A spectrum's magnitudes gathered into bands an equal step of pitch apart, each as wide as the step. How many depends on
// the settings alone, not on the rate; one above half the rate reads 0.
class Bands final : public Operator {
public:
    bool configure(const Format& format, std::span<const float> settings, std::span<const int> in, std::span<int> out) override {
        const int bins = in[0];
        if (bins < 2) return false;
        const double binHz = 0.5 * static_cast<double>(format.rate) / (bins - 1);
        const double step = 1.0 / static_cast<double>(settings[kBandsPerOctave]);
        bands_.clear();
        shares_.clear();
        for (int i = 0; i < bandCount(settings); ++i) {
            const double centre = static_cast<double>(settings[kBandsLow]) * std::exp2(i * step);
            // In bins, each standing for the half bin on either side of it.
            const double from = centre * std::exp2(-0.5 * step) / binHz;
            const double to = std::min(centre * std::exp2(0.5 * step) / binHz, bins - 0.5);
            Band band;
            band.first = std::min(static_cast<int>(std::floor(from + 0.5)), bins - 1);
            const size_t before = shares_.size();
            for (int k = band.first; k < bins && k - 0.5 < to; ++k) {
                shares_.push_back(static_cast<float>(std::max(0.0, std::min(to, k + 0.5) - std::max(from, k - 0.5)) / kHannPower));
            }
            band.count = static_cast<int>(shares_.size() - before);
            bands_.push_back(band);
        }
        out[0] = static_cast<int>(bands_.size());
        return true;
    }
    void step(const Hop&, std::span<const std::span<const float>> in, std::span<const std::span<float>> out) override {
        const float* share = shares_.data();
        for (size_t i = 0; i < bands_.size(); ++i) {
            const float* magnitude = in[0].data() + bands_[i].first;
            float power = 0.0f;
            for (int k = 0; k < bands_[i].count; ++k) power += share[k] * magnitude[k] * magnitude[k];
            share += bands_[i].count;
            out[0][i] = std::sqrt(power);
        }
    }
    void reset() override {}

private:
    // What a sine of amplitude 1 adds up to over the bins of its Hann peak, so a band that holds it reads 1.
    static constexpr double kHannPower = 1.5;
    struct Band {
        int first = 0;
        int count = 0;
    };
    std::vector<Band> bands_;
    std::vector<float> shares_;  // of each bin's power, band after band
};

const char* wrongBands(std::span<const float> settings) {
    return settings[kBandsHigh] > settings[kBandsLow] ? nullptr : "high must be above low";
}

// ---- level

enum LevelSet { kLevelWindow, kLevelScale, kLevelFloor };
enum class LevelScale { Db, Unit, Linear };
constexpr std::array kLevelSettings{
    whole("window", 2048, 1, kMaxWindow, "samples"),
    choice("scale", "db|unit|linear"),
    number("floor", -60.0f, -120.0f, -20.0f, "dB"),
};

// How loud the newest `window` samples are: their RMS and their highest peak.
class Level final : public Operator {
public:
    bool configure(const Format&, std::span<const float> settings, std::span<const int> in, std::span<int> out) override {
        count_ = static_cast<size_t>(std::min(in[0], static_cast<int>(settings[kLevelWindow])));
        scale_ = static_cast<LevelScale>(settings[kLevelScale]);
        floor_ = settings[kLevelFloor];
        out[0] = out[1] = 1;
        return true;
    }
    void step(const Hop&, std::span<const std::span<const float>> in, std::span<const std::span<float>> out) override {
        double squares = 0.0;
        float peak = 0.0f;
        for (const float v : in[0].last(count_)) {
            squares += static_cast<double>(v) * v;
            peak = std::max(peak, std::fabs(v));
        }
        out[0][0] = scaled(static_cast<float>(std::sqrt(squares / static_cast<double>(count_))));
        out[1][0] = scaled(peak);
    }
    void reset() override {}

private:
    float scaled(float amplitude) const {
        if (scale_ == LevelScale::Linear) return amplitude;
        const float db = std::max(floor_, 20.0f * std::log10(std::max(amplitude, 1.0e-6f)));
        return scale_ == LevelScale::Db ? db : std::min(1.0f, 1.0f - db / floor_);
    }

    size_t count_ = 0;
    LevelScale scale_ = LevelScale::Db;
    float floor_ = 0.0f;
};

int samplesOf(const Format&, std::span<const float> settings) { return static_cast<int>(settings[0]); }
static_assert(static_cast<int>(kSpectrumSize) == 0 && static_cast<int>(kLevelWindow) == 0, "samplesOf reads the first setting");

}  // namespace

// ---- audio

bool Audio::configure(const Format& format, std::span<const float>, std::span<const int>, std::span<int> out) {
    for (int i = 0; i < kOutputs; ++i) {
        const bool read = (reads_ >> i & 1u) != 0;
        out[static_cast<size_t>(i)] = !read ? 0 : i < kWindows ? std::max(window_, format.hop) : format.hop;
    }
    hop_ = static_cast<size_t>(format.hop);
    samples_ = {};
    return true;
}

void Audio::step(const Hop&, std::span<const std::span<const float>>, std::span<const std::span<float>> out) {
    for (size_t i = 0; i < out.size(); ++i) {
        std::span<float> wire = out[i];
        if (wire.empty()) continue;
        std::span<float> fresh = wire;
        if (i < kWindows) {
            // The wire still holds the last hop's window: it moves up and the new samples go in behind it.
            std::copy(wire.begin() + static_cast<std::ptrdiff_t>(hop_), wire.end(), wire.begin());
            fresh = wire.last(hop_);
        }
        const size_t have = std::min({fresh.size(), samples_.left.size(), samples_.right.size()});
        std::fill(fresh.begin(), fresh.end() - static_cast<std::ptrdiff_t>(have), 0.0f);
        const float* l = samples_.left.data() + (samples_.left.size() - have);
        const float* r = samples_.right.data() + (samples_.right.size() - have);
        float* to = fresh.data() + (fresh.size() - have);
        switch (i % kWindows) {
            case 0:
                for (size_t k = 0; k < have; ++k) to[k] = 0.5f * (l[k] + r[k]);
                break;
            case 1: std::copy(l, l + have, to); break;
            case 2: std::copy(r, r + have, to); break;
            default:
                for (size_t k = 0; k < have; ++k) to[k] = 0.5f * (l[k] - r[k]);
                break;
        }
    }
    samples_ = {};
}

constexpr OperatorType kAudio{"audio", 0, 0, "", "mono|left|right|side|monoHop|leftHop|rightHop|sideHop", {}, make<Audio>};
constexpr OperatorType kSpectrum{"spectrum", 1, 1, "audio", "magnitude", kSpectrumSettings, make<Spectrum>, samplesOf};
constexpr OperatorType kBands{"bands", 1, 1, "magnitude", "level", kBandsSettings, make<Bands>, nullptr, wrongBands};
constexpr OperatorType kLevel{"level", 1, 1, "audio", "rms|peak", kLevelSettings, make<Level>, samplesOf};

}  // namespace geode::sound::net
