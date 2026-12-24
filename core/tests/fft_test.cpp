// Host test for the sound engine's FFT (core/sound/Fft, on PFFFT) at every size the engine can build: its window
// (AnalysisSettings: 256 … 16384) and the pitch window twice as long. Built with the runner's own compiler in CI:
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/fft_test.cpp core/sound/*.cpp -o fft_test
//
// One: a sine on a bin reads half the size times its amplitude there and nothing elsewhere, a constant reads in bin 0
// and an alternating sign in bin size/2, so the scale and the order of the output are what the engine reads. Two: a
// mixed signal's magnitudes are a plain double DFT's. Three: forward then backward gives the signal back, times the
// size. Four: the samples' address changes nothing.
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <memory>
#include <numbers>
#include <vector>

#include "../../third_party/pffft/pffft.h"
#include "sound/AnalysisSettings.hpp"
#include "sound/Fft.hpp"

using geode::sound::AnalysisSettings;
using geode::sound::Fft;

namespace {

int failures = 0;

#define CHECK(cond, ...)               \
    do {                               \
        if (!(cond)) {                 \
            failures++;                \
            std::printf("FAIL ");      \
            std::printf(__VA_ARGS__);  \
            std::printf("\n");         \
        }                              \
    } while (0)

constexpr double kTau = 2.0 * std::numbers::pi;
constexpr double kTolerance = 1e-5;  // of the largest magnitude (-100 dB): float rounding is ~1e-6
constexpr int kSmallest = AnalysisSettings{1, 4}.checked().fftSize;
constexpr int kLargest = 2 * AnalysisSettings{1 << 20, 4}.checked().fftSize;
static_assert(kSmallest == 256 && kLargest == 32768);

std::vector<float> magnitudes(int n, const std::vector<float>& x) {
    Fft fft(n);
    std::vector<float> out(static_cast<size_t>(n / 2 + 1));
    fft.magnitudes(x.data(), out.data());
    return out;
}

// A tone between bins, a constant, an alternating sign and noise from a fixed generator.
std::vector<float> mixed(int n) {
    std::vector<float> x(static_cast<size_t>(n));
    uint32_t state = 0x5EED6E0Du;
    for (int i = 0; i < n; i++) {
        state = state * 1664525u + 1013904223u;
        const double noise = static_cast<double>(state >> 8) / 8388608.0 - 1.0;
        x[static_cast<size_t>(i)] =
            static_cast<float>(0.5 * std::sin(kTau * 20.37 * i / n + 0.4) + 0.2 + (i % 2 == 0 ? 0.1 : -0.1) + 0.1 * noise);
    }
    return x;
}

void knownSignals(int n) {
    const int tone = n / 8 + 3;
    std::vector<float> sine(static_cast<size_t>(n));
    std::vector<float> constant(static_cast<size_t>(n), 0.25f);
    std::vector<float> alternating(static_cast<size_t>(n));
    for (int i = 0; i < n; i++) {
        const int64_t phase = static_cast<int64_t>(tone) * i % n;
        sine[static_cast<size_t>(i)] = static_cast<float>(0.8 * std::sin(kTau * static_cast<double>(phase) / n));
        alternating[static_cast<size_t>(i)] = i % 2 == 0 ? 0.5f : -0.5f;
    }
    struct Known {
        const char* name;
        const std::vector<float>& signal;
        int bin;
        double magnitude;
    };
    const Known known[] = {{"sine", sine, tone, 0.4 * n}, {"constant", constant, 0, 0.25 * n}, {"alternating", alternating, n / 2, 0.5 * n}};
    for (const Known& c : known) {
        const std::vector<float> got = magnitudes(n, c.signal);
        double worst = 0.0;
        for (int k = 0; k <= n / 2; k++) {
            const double want = k == c.bin ? c.magnitude : 0.0;
            worst = std::max(worst, std::fabs(got[static_cast<size_t>(k)] - want) / c.magnitude);
        }
        CHECK(worst < kTolerance, "%d, %s: off by %.3g of its bin", n, c.name, worst);
    }
}

void againstDft(int n) {
    const std::vector<float> x = mixed(n);
    const std::vector<float> got = magnitudes(n, x);
    std::vector<double> cosine(static_cast<size_t>(n));
    std::vector<double> sine(static_cast<size_t>(n));
    for (int i = 0; i < n; i++) {
        cosine[static_cast<size_t>(i)] = std::cos(kTau * i / n);
        sine[static_cast<size_t>(i)] = std::sin(kTau * i / n);
    }
    // Every bin of the small sizes; of the large ones every 17th, and all of those round the tone and at the top.
    const int step = n <= 4096 ? 1 : 17;
    double worst = 0.0;
    double largest = 0.0;
    int worstBin = 0;
    for (int k = 0; k <= n / 2; k++) {
        if (k % step != 0 && k > 40 && k < n / 2 - 2) continue;
        double re = 0.0;
        double im = 0.0;
        for (int i = 0; i < n; i++) {
            const size_t at = static_cast<size_t>(static_cast<int64_t>(k) * i % n);
            re += x[static_cast<size_t>(i)] * cosine[at];
            im -= x[static_cast<size_t>(i)] * sine[at];
        }
        const double want = std::sqrt(re * re + im * im);
        const double off = std::fabs(got[static_cast<size_t>(k)] - want);
        largest = std::max(largest, want);
        if (off > worst) {
            worst = off;
            worstBin = k;
        }
    }
    std::printf("  %5d: worst bin %d, %.3g of the largest\n", n, worstBin, worst / largest);
    CHECK(worst < kTolerance * largest, "%d: bin %d is %.3g of the largest away from the DFT", n, worstBin, worst / largest);
}

void roundTrip(int n) {
    const std::vector<float> x = mixed(n);
    const std::unique_ptr<PFFFT_Setup, decltype(&pffft_destroy_setup)> setup(pffft_new_setup(n, PFFFT_REAL), pffft_destroy_setup);
    using Buffer = std::unique_ptr<float, decltype(&pffft_aligned_free)>;
    const auto buffer = [n] {
        return Buffer(static_cast<float*>(pffft_aligned_malloc(static_cast<size_t>(n) * sizeof(float))), pffft_aligned_free);
    };
    const Buffer signal = buffer();
    const Buffer bins = buffer();
    const Buffer work = buffer();
    std::copy(x.begin(), x.end(), signal.get());
    pffft_transform_ordered(setup.get(), signal.get(), bins.get(), work.get(), PFFFT_FORWARD);
    pffft_transform_ordered(setup.get(), bins.get(), signal.get(), work.get(), PFFFT_BACKWARD);
    double worst = 0.0;
    for (int i = 0; i < n; i++) {
        worst = std::max(worst, std::fabs(static_cast<double>(signal.get()[i]) / n - x[static_cast<size_t>(i)]));
    }
    CHECK(worst < kTolerance, "%d: a sample came back %.3g away", n, worst);
}

void anyAddress(int n) {
    const std::vector<float> x = mixed(n);
    const std::vector<float> want = magnitudes(n, x);
    std::vector<float> shifted(x.size() + 1);
    std::copy(x.begin(), x.end(), shifted.begin() + 1);
    std::vector<float> got(want.size() + 1);
    Fft fft(n);
    fft.magnitudes(shifted.data() + 1, got.data() + 1);
    CHECK(std::equal(want.begin(), want.end(), got.begin() + 1), "%d: one float further on reads another spectrum", n);
}

}  // namespace

int main() {
    for (int n = kSmallest; n <= kLargest; n *= 2) {
        knownSignals(n);
        againstDft(n);
        roundTrip(n);
        anyAddress(n);
    }
    if (failures > 0) {
        std::printf("%d failure(s)\n", failures);
        return 1;
    }
    std::printf("fft_test: all passed\n");
    return 0;
}
