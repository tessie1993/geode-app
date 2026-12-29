// Host test for spectral contrast (core/sound/ops/Contrast.hpp), through the engine's own FFT and window scale:
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/contrast_test.cpp core/sound/Fft.cpp core/sound/Pffft.cpp -o contrast_test
//
// What a look may lean on: noise reads near 0 and a clean tone near 1 in EVERY band, at every rate and FFT size;
// noise over a chord lies between; an empty band and silence hold still; and volume changes nothing.
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <functional>
#include <memory>
#include <numbers>
#include <random>
#include <vector>

#include "sound/Fft.hpp"
#include "sound/ops/Contrast.hpp"

using geode::sound::Fft;
using geode::sound::ops::Contrast;
using geode::sound::ops::SpectrumSpec;

namespace {

int failures = 0;

#define CHECK(cond, ...)                                               \
    do {                                                               \
        if (!(cond)) {                                                 \
            failures++;                                                \
            std::printf("FAIL %s:%d %s: ", __FILE__, __LINE__, #cond); \
            std::printf(__VA_ARGS__);                                  \
            std::printf("\n");                                         \
        }                                                              \
    } while (0)

constexpr double kTau = 2.0 * std::numbers::pi;
constexpr int kHop = 512;
constexpr int kBands = Contrast::kBands;

using Signal = std::function<double(double)>;
using Each = std::function<void(const Contrast::Out&, double)>;

double d(float v) { return static_cast<double>(v); }

SpectrumSpec specOf(int rate, int size) { return {static_cast<float>(rate), size, static_cast<float>(kHop) / static_cast<float>(rate)}; }

// Runs `signal` through `op` hop by hop as the engine does; `each` sees every hop's answer and its time.
void play(Contrast& op, const Signal& signal, double seconds, int rate, int size, const Each& each) {
    Fft fft(size);
    const size_t n = static_cast<size_t>(size);
    std::vector<float> ring(n, 0.0f), windowed(n), mag(n / 2 + 1);
    Contrast::Out out;
    const int hops = static_cast<int>(seconds * rate / kHop);
    for (int h = 0; h < hops; h++) {
        std::move(ring.begin() + kHop, ring.end(), ring.begin());
        float peak = 0.0f;
        for (int i = 0; i < kHop; i++) {
            const float v = static_cast<float>(signal(static_cast<double>(h * kHop + i) / rate));
            ring[n - kHop + static_cast<size_t>(i)] = v;
            peak = std::max(peak, std::fabs(v));
        }
        for (size_t i = 0; i < n; i++) windowed[i] = ring[i] * static_cast<float>(0.5 - 0.5 * std::cos(kTau * static_cast<double>(i) / size));
        fft.magnitudes(windowed.data(), mag.data());
        for (float& m : mag) m *= 4.0f / static_cast<float>(size);
        op.step(mag.data(), peak < 1e-5f, out);
        each(out, static_cast<double>((h + 1) * kHop) / rate);
    }
}

struct Mean {
    std::vector<double> band = std::vector<double>(kBands, 0.0);
    std::vector<double> most = std::vector<double>(kBands, 0.0);
    double overall = 0.0;
};

// The average (and the largest) reading after the first half second.
Mean average(const Signal& signal, double seconds, int rate, int size) {
    Contrast op;
    op.configure(specOf(rate, size));
    Mean mean;
    int n = 0;
    play(op, signal, seconds, rate, size, [&](const Contrast::Out& out, double t) {
        if (t < 0.5) return;
        n++;
        for (size_t b = 0; b < static_cast<size_t>(kBands); b++) {
            mean.band[b] += d(out.band[b]);
            mean.most[b] = std::max(mean.most[b], d(out.band[b]));
        }
        mean.overall += d(out.overall);
    });
    for (double& v : mean.band) v /= n;
    mean.overall /= n;
    return mean;
}

Signal noise(double amp, unsigned seed) {
    auto rng = std::make_shared<std::mt19937>(seed);
    auto normal = std::make_shared<std::normal_distribution<double>>(0.0, amp);
    return [rng, normal](double) { return (*normal)(*rng); };
}

// One sine in every octave, `place` of the way through it (1..2).
Signal tones(double place) {
    return [place](double t) {
        double v = 0.0;
        for (int b = 0; b < kBands; b++) v += 0.1 * std::sin(kTau * 100.0 * (1 << b) * place * t + b);
        return v;
    };
}

double chord(double t) {
    double v = 0.0;
    for (const double hz : {261.63, 329.63, 392.0}) {
        for (int h = 1; h <= 20; h++) v += 0.1 / h * std::sin(kTau * hz * h * t + h);
    }
    return v;
}

// The core of it: each band's zero is what noise reads with that band's number of bins. Read raw, noise's contrast
// is 10 to 20 dB and differs by band, and this fails.
void testNoiseIsZeroAndTonesAreOneInEveryBand() {
    for (const int rate : {22050, 44100, 48000}) {
        for (const int size : {2048, 4096}) {
            const Mean hiss = average(noise(0.1, 7), 6.0, rate, size);
            for (size_t b = 0; b < static_cast<size_t>(kBands); b++) {
                CHECK(hiss.band[b] < 0.04, "noise, %d Hz, %d, band %zu reads %.3f", rate, size, b, hiss.band[b]);
                CHECK(hiss.most[b] < 0.3, "noise, %d Hz, %d, band %zu peaks at %.3f", rate, size, b, hiss.most[b]);
            }
            CHECK(hiss.overall < 0.03, "noise, %d Hz, %d: %.3f overall", rate, size, hiss.overall);
        }
    }
    for (const int rate : {44100, 48000}) {
        for (const double place : {1.1, 1.3, 1.5, 1.7}) {
            const Mean clean = average(tones(place), 1.5, rate, 4096);
            for (size_t b = 0; b < static_cast<size_t>(kBands); b++) {
                CHECK(clean.band[b] > 0.9, "a tone at %.1f of octave %zu, %d Hz: %.3f", place, b, rate, clean.band[b]);
            }
        }
    }
}

void testNoiseOverAChordLiesBetween() {
    const Mean clean = average(chord, 2.0, 48000, 4096);
    CHECK(clean.overall > 0.8, "a clean chord: %.2f", clean.overall);
    double before = clean.overall;
    for (const double amp : {0.01, 0.03, 0.2}) {
        const Signal hiss = noise(amp, 3);
        const Mean rough = average([&](double t) { return chord(t) + hiss(t); }, 2.0, 48000, 4096);
        CHECK(rough.overall < before - 0.05, "more noise (%.2f) is rougher: %.2f after %.2f", amp, rough.overall, before);
        before = rough.overall;
    }
    CHECK(before < 0.25, "a chord buried in noise: %.2f", before);
}

void testBandsAnswerApart() {
    // A low tone under a hiss that starts at 3.2 kHz: clean below, rough above, at the same time.
    const Signal hiss = noise(0.1, 5);
    double x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
    const Signal both = [&](double t) {
        // A 4 kHz second-order high-pass (the usual bilinear biquad, Q 0.707).
        static const double w = kTau * 4000.0 / 48000.0, al = std::sin(w) / 1.414, c = std::cos(w), a0 = 1.0 + al;
        const double x = hiss(t);
        const double y = ((1.0 + c) / 2.0 * (x - 2.0 * x1 + x2) + 2.0 * c * y1 - (1.0 - al) * y2) / a0;
        x2 = x1, x1 = x, y2 = y1, y1 = y;
        return 0.3 * std::sin(kTau * 150.0 * t) + y * 0.05;
    };
    const Mean mean = average(both, 2.0, 48000, 4096);
    CHECK(mean.band[0] > 0.9 && mean.band[5] < 0.1 && mean.band[6] < 0.1, "bass %.2f, highs %.2f %.2f", mean.band[0], mean.band[5], mean.band[6]);
}

void testEmptyBandsAndSilenceHold() {
    Contrast op;
    op.configure(specOf(48000, 4096));
    // A lone 300 Hz tone with rounding noise 90 dB under it, then digital silence. Its sudden start is a click, which
    // does sound in every octave; after that only its own does, and the others must not follow the rounding noise.
    const Signal floor = noise(1e-5, 9);
    std::vector<float> empty;
    std::vector<float> held;
    play(op, [&](double t) { return t < 1.0 ? 0.3 * std::sin(kTau * 300.0 * t) + floor(t) : 0.0; }, 2.0, 48000, 4096, [&](const Contrast::Out& out, double t) {
        if (t > 0.3 && t < 1.0) {
            CHECK(out.present[1] == 1.0f && out.band[1] > 0.9f, "the tone's octave at %.2f s: %.2f", t, d(out.band[1]));
            for (size_t b = 3; b < static_cast<size_t>(kBands); b++) {
                if (empty.size() < b - 2) empty.push_back(out.band[b]);
                CHECK(out.present[b] == 0.0f && out.band[b] == empty[b - 3], "empty octave %zu holds: %.2f", b, d(out.band[b]));
            }
        }
        if (t > 1.2) {
            if (held.empty()) held.assign(out.band.begin(), out.band.end());
            CHECK(std::equal(held.begin(), held.end(), out.band.begin()) && out.present[1] == 0.0f, "silence holds at %.2f s", t);
        }
    });

    // Never any sound: rest, everywhere.
    op.reset();
    play(op, [](double) { return 0.0; }, 0.3, 48000, 4096, [](const Contrast::Out& out, double) {
        CHECK(out.overall == Contrast::kRest && out.band[0] == Contrast::kRest, "rest before any sound: %.2f", d(out.overall));
    });
}

void testVolumeChangesNothing() {
    std::vector<float> loud, quiet;
    for (const double gain : {1.0, 0.25}) {
        Contrast op;
        op.configure(specOf(44100, 4096));
        const Signal hiss = noise(0.02, 11);
        play(op, [&](double t) { return gain * (chord(t) + hiss(t)); }, 1.0, 44100, 4096, [&](const Contrast::Out& out, double) {
            (gain == 1.0 ? loud : quiet).insert((gain == 1.0 ? loud : quiet).end(), out.band.begin(), out.band.end());
        });
    }
    float worst = 0.0f;
    for (size_t i = 0; i < loud.size(); i++) worst = std::max(worst, std::fabs(loud[i] - quiet[i]));
    CHECK(worst < 0.02f, "12 dB quieter differs by %.3f", d(worst));
}

void testSmoothedInSeconds() {
    // From noise to a tone: the step response takes the same time at every rate.
    for (const int rate : {22050, 48000}) {
        Contrast op;
        op.configure(specOf(rate, 2048));
        const Signal hiss = noise(0.1, 13);
        double reached = 0.0;
        play(op, [&](double t) { return t < 1.0 ? hiss(t) : 0.3 * std::sin(kTau * 600.0 * t); }, 2.0, rate, 2048, [&](const Contrast::Out& out, double t) {
            if (reached == 0.0 && t > 1.0 && out.band[2] > 0.9f) reached = t - 1.0;
        });
        CHECK(reached > 0.04 && reached < 0.3, "%d Hz: clean %.3f s after the noise stops", rate, reached);
    }
}

void testResetIsFresh() {
    Contrast used, fresh;
    used.configure(specOf(48000, 4096));
    fresh.configure(specOf(48000, 4096));
    play(used, noise(0.2, 17), 0.5, 48000, 4096, [](const Contrast::Out&, double) {});
    used.reset();
    std::vector<float> a, b;
    play(used, chord, 0.3, 48000, 4096, [&](const Contrast::Out& out, double) { a.insert(a.end(), out.band.begin(), out.band.end()), a.push_back(out.overall); });
    play(fresh, chord, 0.3, 48000, 4096, [&](const Contrast::Out& out, double) { b.insert(b.end(), out.band.begin(), out.band.end()), b.push_back(out.overall); });
    CHECK(a == b, "reset() leaves something behind");
}

void testAlwaysInRange() {
    Contrast op;
    op.configure(specOf(48000, 4096));
    std::vector<float> mag(2049);
    std::mt19937 rng(19);
    std::uniform_real_distribution<float> exponent(-14.0f, 1.0f);
    Contrast::Out out;
    const auto inRange = [&] {
        bool ok = out.overall >= 0.0f && out.overall <= 1.0f;
        for (const float v : out.band) ok = ok && v >= 0.0f && v <= 1.0f;
        return ok;
    };
    for (int i = 0; i < 500; i++) {
        for (float& m : mag) m = std::pow(10.0f, exponent(rng));
        if (i % 7 == 0) std::fill(mag.begin(), mag.end(), 0.0f);
        op.step(mag.data(), i % 11 == 0, out);
        CHECK(inRange(), "out of range at hop %d", i);
    }
    // A broken spectrum must not write outside its own tables or stay in the smoothing.
    std::fill(mag.begin(), mag.end(), std::nanf(""));
    op.step(mag.data(), false, out);
    for (float& m : mag) m = 0.1f;
    op.step(mag.data(), false, out);
    CHECK(inRange(), "a NaN spectrum leaves a mark");
}

}  // namespace

int main() {
    testNoiseIsZeroAndTonesAreOneInEveryBand();
    testNoiseOverAChordLiesBetween();
    testBandsAnswerApart();
    testEmptyBandsAndSilenceHold();
    testVolumeChangesNothing();
    testSmoothedInSeconds();
    testResetIsFresh();
    testAlwaysInRange();
    if (failures == 0) std::printf("contrast_test: ok\n");
    return failures == 0 ? 0 : 1;
}
