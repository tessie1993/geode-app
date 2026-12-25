// The 32 sub-bands (core/sound/BandBank): a tone sits in its own sub-band at any rate, what rings on is held and what
// starts is sudden, each stereo row tells its own case apart, silence reads as nothing, and the eight ranges hand a
// gliding tone on without a gap.
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <functional>
#include <numbers>

#include "sound/BandBank.hpp"

using geode::sound::BandBank;
using geode::sound::BandRows;

namespace {

constexpr double kTau = 2.0 * std::numbers::pi;
int failures = 0;

void check(bool ok, const char* what, double value) {
    if (ok) return;
    std::printf("FAIL %s (%.4g)\n", what, value);
    ++failures;
}

int subOf(double hz) {
    int best = 0;
    for (int k = 1; k < BandBank::kSubs; k++) {
        if (std::fabs(std::log(BandBank::centreHz(k) / hz)) < std::fabs(std::log(BandBank::centreHz(best) / hz))) best = k;
    }
    return best;
}

int loudest(const BandRows& rows) {
    return static_cast<int>(std::max_element(rows.level.begin(), rows.level.end()) - rows.level.begin());
}

using Signal = std::function<void(double t, float& l, float& r)>;

struct Bench {
    static constexpr int kHopSamples = 512;
    int rate;
    BandBank bank;
    BandRows rows{};
    int64_t at = 0;

    explicit Bench(int hz) : rate(hz) { bank.configure(hz, static_cast<float>(kHopSamples) / static_cast<float>(hz)); }
    void run(double seconds, const Signal& signal, const std::function<void()>& eachHop = {}) {
        const auto hops = static_cast<int>(seconds * rate / kHopSamples);
        for (int h = 0; h < hops; h++) {
            for (int i = 0; i < kHopSamples; i++, at++) {
                float l = 0.0f;
                float r = 0.0f;
                signal(static_cast<double>(at) / rate, l, r);
                bank.process(l, r);
            }
            bank.hop(false, rows);
            if (eachHop) eachHop();
        }
    }
};

Signal tone(double hz, double left, double right, double turn = 0.0) {
    return [=](double t, float& l, float& r) {
        l = static_cast<float>(left * std::sin(kTau * hz * t));
        r = static_cast<float>(right * std::sin(kTau * hz * t - turn));
    };
}

void testATonesOwnSubBand() {
    check(std::fabs(BandBank::centreHz(0) - 40.0f) < 0.01f, "the first sub-band is at 40 Hz", BandBank::centreHz(0));
    check(std::fabs(BandBank::centreHz(31) - 16000.0f) < 2.0f, "the last at 16 kHz", BandBank::centreHz(31));
    for (int rate : {44100, 48000}) {
        for (double hz : {55.0, 220.0, 1000.0, 5000.0, 12000.0}) {
            Bench b(rate);
            b.run(1.0, tone(hz, 0.5, 0.5));
            check(std::abs(loudest(b.rows) - subOf(hz)) <= 1, "a tone is loudest in its own sub-band, or the next when it lies between two", hz);
            check(b.rows.level[static_cast<size_t>(subOf(hz))] > 0.95f, "and it is the top of the scale", hz);
            const int far = subOf(hz) < 16 ? subOf(hz) + 10 : subOf(hz) - 10;
            check(b.rows.level[static_cast<size_t>(far)] < 0.4f, "ten sub-bands on it is far quieter", b.rows.level[static_cast<size_t>(far)]);
        }
    }
    Bench low(8000);  // a rate that cannot carry the upper half
    low.run(0.5, tone(500.0, 0.5, 0.5));
    check(loudest(low.rows) == subOf(500.0) && low.rows.level[31] == 0.0f, "a low rate leaves the top empty", low.rows.level[31]);
}

void testHeldAndSudden() {
    const auto k = static_cast<size_t>(subOf(440.0));
    Bench b(48000);
    float first = 0.0f;
    b.run(0.05, tone(440.0, 0.5, 0.5), [&] { first = std::max(first, b.rows.sudden[k]); });
    check(first > 0.8f && b.rows.held[k] < 0.05f, "a tone's start is sudden, not held", first);
    b.run(1.0, tone(440.0, 0.5, 0.5));
    check(b.rows.held[k] > 0.95f && b.rows.sudden[k] < 0.1f, "half a second on it is held, not sudden", b.rows.sudden[k]);

    // A short ping over a hum in the same place: the hum stays held, the ping is sudden each time.
    Bench p(48000);
    float held = 1.0f;
    float sudden = 0.0f;
    p.run(3.0,
          [](double t, float& l, float& r) {
              const double ago = std::fmod(t, 0.5);
              l = r = static_cast<float>((0.05 + 0.6 * std::exp(-ago / 0.02)) * std::sin(kTau * 440.0 * t));
          },
          [&] {
              if (p.at < 2 * 48000) return;
              held = std::min(held, p.rows.held[k]);
              sudden = std::max(sudden, p.rows.sudden[k]);
          });
    check(held > 0.5f, "the hum under a ping stays held", held);
    check(sudden > 0.5f, "the ping over a hum is sudden", sudden);
}

void testStereo() {
    const auto k = static_cast<size_t>(subOf(1000.0));
    const auto after = [&](const Signal& s) {
        Bench b(48000);
        b.run(1.5, s);
        return b.rows;
    };
    const BandRows middle = after(tone(1000.0, 0.5, 0.5));
    check(std::fabs(middle.pan[k] - 0.5f) < 0.01f && middle.wide[k] < 0.01f && middle.agree[k] > 0.99f && middle.clear[k] > 0.99f &&
              std::fabs(middle.first[k] - 0.5f) < 0.01f, "the same in both is middle, narrow, together", middle.pan[k]);
    const BandRows right = after(tone(1000.0, 0.25, 0.75));
    check(std::fabs(right.pan[k] - 0.75f) < 0.01f && right.clear[k] > 0.99f, "three times louder right sits at three quarters", right.pan[k]);
    const BandRows against = after(tone(1000.0, 0.5, -0.5));
    check(against.wide[k] > 0.99f && against.agree[k] < 0.01f && against.clear[k] > 0.99f, "opposite channels are wide and still clear", against.wide[k]);
    const BandRows late = after(tone(1000.0, 0.5, 0.5, 0.25 * kTau));
    check(late.first[k] < 0.05f, "a quarter turn late on the right: left comes first", late.first[k]);
    const BandRows alone = after(tone(1000.0, 0.5, 0.0));
    check(alone.pan[k] < 0.01f && alone.agree[k] == 1.0f && alone.first[k] == 0.5f, "one channel alone has nothing to disagree with", alone.pan[k]);

    // Two unrelated noises: half wide, unclear.
    uint32_t seed = 7;
    const auto noise = [&seed] {
        seed = seed * 1664525u + 1013904223u;
        return static_cast<float>(seed) / 4294967296.0f - 0.5f;
    };
    float clear = 0.0f;
    float wide = 0.0f;
    int n = 0;
    Bench b(48000);
    b.run(4.0, [&](double, float& l, float& r) { l = noise(); r = noise(); }, [&] {
        if (b.at < 48000) return;
        clear += b.rows.clear[k];
        wide += b.rows.wide[k];
        n++;
    });
    check(clear / static_cast<float>(n) < 0.4f, "unrelated channels are not clear", clear / static_cast<float>(n));
    check(std::fabs(wide / static_cast<float>(n) - 0.5f) < 0.1f, "and half wide", wide / static_cast<float>(n));
}

void testSilence() {
    Bench b(48000);
    b.run(1.0, tone(1000.0, 0.5, 0.2));
    b.bank.hop(true, b.rows);
    for (size_t k = 0; k < b.rows.level.size(); k++) {
        check(b.rows.level[k] == 0.0f && b.rows.held[k] == 0.0f && b.rows.sudden[k] == 0.0f && b.rows.pan[k] == 0.5f &&
                  b.rows.wide[k] == 0.0f && b.rows.agree[k] == 1.0f && b.rows.clear[k] == 1.0f && b.rows.first[k] == 0.5f,
              "a closed gate reads as nothing, in the middle", static_cast<double>(k));
    }
    check(b.rows.peak == 0.0f, "and has no peak", b.rows.peak);
    // Quiet noise is not stretched to full scale.
    Bench quiet(48000);
    quiet.run(1.0, tone(1000.0, 0.001, 0.001));
    check(quiet.rows.level[static_cast<size_t>(subOf(1000.0))] < 0.7f, "a whisper does not read as the loudest", quiet.rows.level[static_cast<size_t>(subOf(1000.0))]);
}

void testRangesOverlap() {
    BandRows::Row even{};
    even.fill(1.0f);
    for (int b = 0; b < BandBank::kRanges; b++) check(std::fabs(BandBank::overRange(even, b) - 1.0f) < 1e-5f, "a range's weights add up to one", b);
    // One loud sub-band anywhere: some range hears it, and between two ranges both do.
    for (size_t k = 0; k < even.size(); k++) {
        BandRows::Row one{};
        one[k] = 1.0f;
        float sum = 0.0f;
        int heard = 0;
        for (int b = 0; b < BandBank::kRanges; b++) {
            const float v = BandBank::overRange(one, b);
            sum += v;
            heard += v > 0.01f;
        }
        check(sum > 0.15f && sum < 0.35f, "no gap between the ranges", sum);
        check(heard >= 1 && heard <= 2, "a sub-band belongs to one range or to two neighbours", heard);
    }
}

}  // namespace

int main() {
    testATonesOwnSubBand();
    testHeldAndSudden();
    testStereo();
    testSilence();
    testRangesOverlap();
    if (failures == 0) std::printf("band_bank_test: all checks passed\n");
    return failures == 0 ? 0 : 1;
}
