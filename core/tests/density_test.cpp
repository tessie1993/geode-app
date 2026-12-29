// Host test for the spectral density (core/sound/ops/Density): a bass tone fills little and only the bass, a chord
// more, a band with noise nearly all; the same at a tenth of the loudness and at both sample rates; it tells the music
// filling up from thinning out; silence empties it; a broken spectrum never gives a broken number.
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/density_test.cpp core/sound/Fft.cpp core/sound/Pffft.cpp
#include <limits>

#include "NoteBench.hpp"
#include "sound/ops/Density.hpp"

using namespace geode::sound;
using namespace notebench;
using ops::Density;

namespace {

using Line = std::array<float, Density::kWidth>;

class Meter {
public:
    explicit Meter(const net::Format& format) {
        const std::array<int, 2> in = {2049, ops::flow::kWidth};
        std::array<int, Density::kOutputs> widths{};
        CHECK(op_.configure(format, defaults(ops::kDensitySettings), in, widths) && widths[0] == Density::kWidth && widths[1] == Density::kBands, "configure");
    }
    const Line& step(const net::Hop& hop, std::span<const float> mag, std::span<const float> flow) {
        const std::array<std::span<const float>, 2> in = {mag, flow};
        const std::array<std::span<float>, 2> out = {line_, bands_};
        op_.step(hop, in, out);
        for (const float v : bands_) CHECK(v >= 0.0f && v <= 1.0f, "band %f", static_cast<double>(v));
        for (const float v : line_) CHECK(v >= -1.0f && v <= 1.0f, "out %f", static_cast<double>(v));
        return line_;
    }

private:
    Density op_;
    Line line_{};
    std::array<float, Density::kBands> bands_{};
};

// What it reads at `at` seconds.
Line at(const Sound& s, double at) {
    Chain chain(s);
    Meter meter(chain.format());
    Line line{};
    while (chain.next() && chain.seconds() < at) line = meter.step(chain.hop(), chain.longMag(), chain.flow());
    return line;
}

Sound bass(int rate, float level) {
    Sound s(rate, 2.0);
    for (size_t i = 0; i < s.x.size(); i++) s.x[i] = level * static_cast<float>(std::sin(kTau * 70.0 * static_cast<double>(i) / rate));
    return s;
}
Sound chord(int rate, float level) {
    Sound s(rate, 2.0);
    for (const float p : {48.0f, 60.0f, 64.0f, 67.0f}) s.note(0.0, 2.0, p, level, 0.2f);
    return s;
}
Sound wall(int rate, float level) {
    Sound s = chord(rate, level);
    s.noise(0.0, 2.0, 1.5f * level);
    return s;
}

void testLevels(int rate) {
    const Line b = at(bass(rate, 0.3f), 1.8);
    const Line c = at(chord(rate, 0.1f), 1.8);
    const Line w = at(wall(rate, 0.1f), 1.8);
    CHECK(b[Density::kNow] < 0.2f && b[Density::kLow] > 0.15f && b[Density::kMiddle] < 0.02f && b[Density::kHigh] < 0.02f,
          "a bass tone: %.2f, low %.2f middle %.2f", static_cast<double>(b[Density::kNow]), static_cast<double>(b[Density::kLow]), static_cast<double>(b[Density::kMiddle]));
    CHECK(c[Density::kNow] > b[Density::kNow] + 0.15f && c[Density::kMiddle] > 0.5f, "a chord: %.2f, middle %.2f", static_cast<double>(c[Density::kNow]), static_cast<double>(c[Density::kMiddle]));
    CHECK(w[Density::kNow] > c[Density::kNow] + 0.2f && w[Density::kHigh] > 0.8f, "a wall: %.2f, high %.2f", static_cast<double>(w[Density::kNow]), static_cast<double>(w[Density::kHigh]));
    const Line soft = at(chord(rate, 0.01f), 1.8);
    CHECK(std::fabs(soft[Density::kNow] - c[Density::kNow]) < 0.02f, "a tenth as loud: %.2f, not %.2f", static_cast<double>(soft[Density::kNow]), static_cast<double>(c[Density::kNow]));
}

void testChange() {
    Sound s(48000, 9.0);
    s.note(0.0, 9.0, 60.0f, 0.1f, 0.0f);
    s.noise(3.0, 3.0, 0.15f);
    CHECK(std::fabs(at(s, 2.9)[Density::kChange]) < 0.45f, "steady");
    CHECK(at(s, 3.4)[Density::kChange] > 0.5f, "it fills up");
    // The loudest band is forgotten over some seconds, the tone is as loud as before.
    CHECK(at(s, 6.6)[Density::kChange] < -0.3f, "it thins out");
}

void testBroken() {
    Meter meter({48000.0f, 512});
    std::vector<float> mag(2049);
    std::vector<float> flow(ops::flow::kWidth);
    const float bad[] = {0.0f, std::numeric_limits<float>::quiet_NaN(), std::numeric_limits<float>::infinity(), 1e30f, 1e-30f, -1.0f, 5.0f};
    for (int h = 0; h < 700; h++) {
        for (size_t i = 0; i < mag.size(); i++) mag[i] = i % 3 == 0 ? bad[h / 100] : 0.1f;
        flow[ops::flow::kNewSong] = h % 90 == 0 ? 1.0f : 0.0f;
        meter.step({h * 512, 512.0f / 48000.0f}, mag, flow);
    }
    flow[ops::flow::kSilent] = 1.0f;
    Line line{};
    for (int h = 0; h < 100; h++) line = meter.step({0, 512.0f / 48000.0f}, mag, flow);
    CHECK(line[Density::kNow] < 0.01f, "silence is empty: %.2f", static_cast<double>(line[Density::kNow]));
}

}  // namespace

int main() {
    for (const int rate : {44100, 48000}) testLevels(rate);
    testChange();
    testBroken();
    if (failures == 0) std::printf("density_test: ok\n");
    return failures == 0 ? 0 : 1;
}
