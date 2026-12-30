// Host test for the partial tracker (core/sound/ops/Partials.hpp), built with the runner's own compiler in CI:
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/partials_test.cpp core/sound/Fft.cpp core/sound/Pffft.cpp -o partials_test
//
// Synthetic sound goes through the engine's own FFT, window and scale, hop by hop, at 44.1 and 48 kHz: a steady tone
// reads its pitch to a cent or two and is born once; a vibrato, a close neighbour, a chord change and two tones
// that cross keep their slots; noise, clicks and silence make no tones.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <functional>
#include <limits>
#include <numbers>
#include <random>
#include <vector>

#include "sound/Fft.hpp"
#include "sound/ops/Partials.hpp"

using geode::sound::Fft;
using geode::sound::ops::Partials;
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
constexpr int kSize = 4096;
constexpr int kHop = 512;

using Signal = std::function<double(double)>;
using Seen = std::function<void(double, const Partials::Out&)>;

double cents(double hz, double of) { return 1200.0 * std::log2(hz / of); }
double midiHz(double midi) { return 440.0 * std::exp2((midi - 69.0) / 12.0); }

// The engine's long spectrum and a tracker reading it.
class Rig {
public:
    explicit Rig(int rate) : rate_(rate), fft_(kSize), hann_(kSize), ring_(kSize, 0.0f), windowed_(kSize), mag_(kSize / 2 + 1) {
        for (int i = 0; i < kSize; i++) hann_[i] = static_cast<float>(0.5 - 0.5 * std::cos(kTau * i / kSize));
        SpectrumSpec spec;
        spec.rate = static_cast<float>(rate);
        spec.size = kSize;
        spec.dt = static_cast<float>(kHop) / static_cast<float>(rate);
        partials.configure(spec);
    }
    // Plays on from where it is; `seen` gets the time at the end of each hop.
    void play(const Signal& signal, double seconds, const Seen& seen) {
        const int hops = static_cast<int>(seconds * rate_ / kHop);
        for (int h = 0; h < hops; h++) {
            std::move(ring_.begin() + kHop, ring_.end(), ring_.begin());
            double power = 0.0;
            for (int i = 0; i < kHop; i++) {
                const float x = static_cast<float>(signal(static_cast<double>(samples_++) / rate_));
                ring_[kSize - kHop + i] = x;
                power += static_cast<double>(x) * x;
            }
            for (int i = 0; i < kSize; i++) windowed_[i] = ring_[i] * hann_[i];
            fft_.magnitudes(windowed_.data(), mag_.data());
            for (float& m : mag_) m *= 4.0f / kSize;
            partials.step(mag_.data(), power / kHop < 1e-10, out);
            check();
            seen(static_cast<double>(samples_) / rate_, out);
        }
    }
    // How far in the past the middle of the window is.
    double lag() const { return 0.5 * kSize / rate_; }

    Partials partials;
    Partials::Out out;
    int births = 0;

private:
    // What holds after every hop, whatever is played.
    void check() {
        int active = 0;
        for (int s = 0; s < Partials::kSlots; s++) {
            births += out.birth[s];
            active += out.active[s];
            const bool finite = std::isfinite(out.hz[s]) && std::isfinite(out.pitch[s]) &&
                                std::isfinite(out.level[s]) && std::isfinite(out.age[s]);
            CHECK(finite, "slot %d is not finite", s);
            CHECK(out.level[s] >= 0.0f && out.level[s] <= 1.0f, "slot %d level %.3f", s, static_cast<double>(out.level[s]));
            CHECK(!out.birth[s] || (out.active[s] && !was_[s] && out.age[s] == 0.0f), "slot %d was given away while in use", s);
            if (out.active[s]) CHECK(out.hz[s] >= 50.0f && out.hz[s] <= 5000.0f, "slot %d at %.1f Hz", s, static_cast<double>(out.hz[s]));
            if (!out.active[s]) CHECK(out.hz[s] == 0.0f && out.level[s] == 0.0f && out.age[s] == 0.0f, "slot %d is not at rest", s);
            if (was_[s] && !out.active[s]) CHECK(level_[s] < 0.15f, "slot %d popped out at level %.2f", s, static_cast<double>(level_[s]));
            was_[s] = out.active[s];
            level_[s] = out.level[s];
        }
        CHECK(out.count >= 0 && out.count <= active, "count %d of %d", out.count, active);
        CHECK(out.tonalness >= 0.0f && out.tonalness <= 1.0f, "tonalness %.3f", static_cast<double>(out.tonalness));
    }

    int rate_;
    Fft fft_;
    std::vector<float> hann_;
    std::vector<float> ring_;
    std::vector<float> windowed_;
    std::vector<float> mag_;
    long samples_ = 0;
    std::array<bool, Partials::kSlots> was_{};
    std::array<float, Partials::kSlots> level_{};
};

// The active slot nearest a frequency, within `within` cents; -1 when none is.
int slotAt(const Partials::Out& out, double hz, double within) {
    int best = -1;
    for (int s = 0; s < Partials::kSlots; s++) {
        if (!out.active[s]) continue;
        const double off = std::fabs(cents(out.hz[s], hz));
        if (off <= within) {
            within = off;
            best = s;
        }
    }
    return best;
}

// The pitch comes from the window's own shape, not from the nearest bin (up to 170 cents off at 55 Hz) or a parabola
// (3 to 5 cents off there): the check that fails without the closed form.
void testSteadyTones(int rate) {
    for (const double hz : {55.0, 82.41, 110.0, 220.0, 440.0, 987.77, 2000.0, 4000.0}) {
        for (const bool noisy : {false, true}) {
            Rig rig(rate);
            std::mt19937 random(7);
            std::normal_distribution<double> noise(0.0, 0.3 * std::sqrt(0.5 / 100.0));  // 20 dB under the tone
            double worst = 0.0;
            double sum = 0.0;
            int hops = 0;
            const auto tone = [&](double t) { return 0.3 * std::sin(kTau * hz * t) + (noisy ? noise(random) : 0.0); };
            rig.play(tone, 2.0, [&](double t, const Partials::Out& out) {
                if (t < 0.4) return;
                const int s = slotAt(out, hz, 50.0);
                CHECK(s >= 0, "%d: %.0f Hz has no slot at %.2f s", rate, hz, t);
                if (s < 0) return;
                worst = std::max(worst, std::fabs(cents(out.hz[s], hz)));
                sum += std::fabs(cents(out.hz[s], hz));
                hops++;
                CHECK(std::fabs(midiHz(out.pitch[s]) / hz - 1.0) < 0.01, "the pitch is the frequency's");
                CHECK(out.level[s] > 0.95f, "the loudest tone reads %.2f", static_cast<double>(out.level[s]));
            });
            const double mean = sum / std::max(1, hops);
            const char* how = noisy ? "in noise" : "clean";
            CHECK(mean < (noisy ? 60.0 / hz : 20.0 / hz), "%d: %.0f Hz %s: %.2f cents off", rate, hz, how, mean);
            CHECK(worst < (noisy ? 300.0 / hz : 20.0 / hz), "%d: %.0f Hz %s: %.2f cents off at worst", rate, hz, how, worst);
            CHECK(rig.births == 1, "%d: %.0f Hz was born %d times", rate, hz, rig.births);
            CHECK(rig.out.count == 1, "%d: %d tones, not one", rate, rig.out.count);
            CHECK(rig.out.tonalness > (noisy ? 0.8f : 0.98f), "tonalness %.2f", static_cast<double>(rig.out.tonalness));
        }
    }
}

// Half a semitone either way six times a second, as a singer's: one slot that follows it, overtones included.
void testVibratoIsOneTone(int rate) {
    for (const double hz : {110.0, 440.0, 880.0, 1760.0, 3000.0}) {
        Rig rig(rate);
        const auto at = [&](double t) { return hz * std::exp2(0.5 / 12.0 * std::sin(kTau * 6.0 * t)); };
        double phase = 0.0;
        double sum = 0.0;
        int hops = 0;
        rig.play(
            [&](double t) {
                phase += at(t) / rate;
                return 0.3 * std::sin(kTau * phase);
            },
            3.0,
            [&](double t, const Partials::Out& out) {
                if (t < 0.5) return;
                const int s = slotAt(out, at(t - rig.lag()), 90.0);
                CHECK(s >= 0, "%d: a vibrato at %.0f Hz is lost at %.2f s", rate, hz, t);
                if (s < 0) return;
                sum += std::fabs(cents(out.hz[s], at(t - rig.lag())));
                hops++;
            });
        CHECK(rig.births == 1, "%d: a vibrato at %.0f Hz was born %d times", rate, hz, rig.births);
        CHECK(sum / std::max(1, hops) < 8.0, "%d: a vibrato at %.0f Hz is followed to %.1f cents", rate, hz, sum / std::max(1, hops));
    }
}

// Two notes a semitone apart: each its own slot and its own pitch from 440 Hz up (each is read from the side away
// from the other). At 220 Hz they are one peak, and must stay one steady object, not a flicker of births.
void testSemitoneApart(int rate) {
    for (const double low : {440.0, 880.0}) {
        Rig rig(rate);
        const double high = low * std::exp2(1.0 / 12.0);
        const auto both = [&](double t) { return 0.2 * std::sin(kTau * low * t) + 0.2 * std::sin(kTau * high * t); };
        rig.play(both, 3.0, [&](double t, const Partials::Out& out) {
            if (t < 0.5) return;
            CHECK(slotAt(out, low, 5.0) >= 0 && slotAt(out, high, 5.0) >= 0,
                  "%d: a semitone at %.0f Hz is not two exact tones at %.2f s", rate, low, t);
        });
        CHECK(rig.births == 2, "%d: a semitone at %.0f Hz: %d births", rate, low, rig.births);
    }
    Rig rig(rate);
    const auto pair = [](double t) { return 0.2 * std::sin(kTau * 220.0 * t) + 0.2 * std::sin(kTau * 233.08 * t); };
    rig.play(pair, 3.0, [&](double t, const Partials::Out& out) {
        if (t > 0.5) CHECK(slotAt(out, 226.4, 150.0) >= 0, "%d: a beating pair is lost at %.2f s", rate, t);
    });
    CHECK(rig.births <= 2, "%d: a beating pair was born %d times", rate, rig.births);
}

// One tone glides up through another that holds still or glides down: no slot changes hands, and most often both
// tones come out in the slot they went in with (else one of them is born again on the far side).
void testCrossingKeepsSlots(int rate) {
    int kept = 0;
    int swapped = 0;
    int all = 0;
    for (const double seconds : {0.6, 1.2}) {
        for (const double middle : {440.0, 700.0, 1500.0}) {
            for (const double loud : {0.06, 0.12, 0.2, 0.34}) {
                for (const double fall : {0.0, -4.0}) {
                    Rig rig(rate);
                    // Four semitones under the middle to four over it, or as `span` says.
                    const auto pitch = [&](double t, double span) {
                        const double along = std::clamp((t - 0.5) / seconds, 0.0, 1.0) * 2.0 - 1.0;
                        return middle * std::exp2(along * span / 12.0);
                    };
                    double a = 0.0;
                    double b = 0.0;
                    int slotA = -1;
                    int slotB = -1;
                    rig.play(
                        [&](double t) {
                            a += pitch(t, fall) / rate;
                            b += pitch(t, 4.0) / rate;
                            return 0.2 * std::sin(kTau * a) + loud * std::sin(kTau * b + 1.0);
                        },
                        seconds + 1.0,
                        [&](double t, const Partials::Out& out) {
                            if (t > 0.45) return;
                            slotA = slotAt(out, pitch(t, fall), 20.0);
                            slotB = slotAt(out, pitch(t, 4.0), 20.0);
                        });
                    const int endA = slotAt(rig.out, pitch(9.0, fall), 20.0);
                    const int endB = slotAt(rig.out, pitch(9.0, 4.0), 20.0);
                    CHECK(slotA >= 0 && slotB >= 0 && endA >= 0 && endB >= 0 && slotA != slotB && endA != endB,
                          "%d: a tone near %.0f Hz has no slot", rate, middle);
                    const float whole = static_cast<float>(seconds + 0.6);  // the age of a tone that was never lost
                    kept += endA == slotA && endB == slotB && rig.births == 2;
                    swapped += (endA == slotB && rig.out.age[endA] > whole) || (endB == slotA && rig.out.age[endB] > whole);
                    all++;
                }
            }
        }
    }
    CHECK(swapped <= 1, "%d: %d of %d crossings swapped their slots", rate, swapped, all);
    CHECK(kept >= all * 3 / 4, "%d: %d of %d crossings kept both slots", rate, kept, all);
}

// Four-note chords that share a note: each new note is one birth, the shared note stays where it is, and each birth
// comes soon after its note. A second track of the same tone would be a birth too many.
void testChordsBirthOncePerNote(int rate) {
    const std::vector<std::vector<double>> chords = {{60, 64, 69, 76}, {60, 67, 72, 79}, {60, 64, 69, 76}, {60, 55, 67, 74}};
    Rig rig(rate);
    constexpr double kLong = 0.7;
    int shared = -1;
    double lastBirth = 0.0;
    rig.play(
        [&](double t) {
            double v = 0.0;
            for (size_t c = 0; c < chords.size(); c++) {
                const double on = t - kLong * static_cast<double>(c) - 0.1;
                if (on < 0.0 || on > kLong) continue;
                const double shape = std::min({1.0, on / 0.01, (kLong - on) / 0.01});
                // The shared notes are played through, so the chord's change is only the others'.
                for (const double note : chords[c]) {
                    if (note != 60.0) v += 0.1 * shape * std::sin(kTau * midiHz(note) * t);
                }
            }
            return v + 0.1 * std::sin(kTau * midiHz(60) * t);
        },
        0.1 + kLong * 4 - 0.02,
        [&](double t, const Partials::Out& out) {
            for (int s = 0; s < Partials::kSlots; s++) {
                if (!out.birth[s]) continue;
                lastBirth = std::fmod(t - 0.1, kLong);
                CHECK(t < 0.2 || lastBirth < 0.12, "%d: a birth %.0f ms into a chord", rate, 1000.0 * lastBirth);
            }
            const int c = static_cast<int>((t - 0.1) / kLong);
            if (t > 0.3 && t - 0.1 - c * kLong > 0.25) {
                for (const double note : chords[static_cast<size_t>(c)]) {
                    CHECK(slotAt(out, midiHz(note), 20.0) >= 0, "%d: note %.0f of chord %d is missing", rate, note, c);
                }
                CHECK(out.count == 4, "%d: chord %d has %d tones", rate, c, out.count);
            }
            const int s = slotAt(out, midiHz(60), 30.0);
            if (t > 0.3) {
                if (shared < 0) shared = s;
                CHECK(s == shared, "%d: the held note moved from slot %d to %d", rate, shared, s);
            }
        });
    CHECK(rig.births == 13, "%d: %d births for 13 notes", rate, rig.births);
}

// The loudness is the tone's own, wherever it falls between two bins: 20 dB under the loudest reads a quarter, both on
// a bin and half way to the next, where the peak bin alone is 1.4 dB down. So it holds as a pitch slides.
void testLevelIsExact(int rate) {
    const double bin = static_cast<double>(rate) / kSize;
    for (const double off : {0.0, 0.25, 0.5}) {
        Rig rig(rate);
        rig.play([&](double t) { return 0.4 * std::sin(kTau * 60.0 * bin * t) + 0.04 * std::sin(kTau * (150.0 + off) * bin * t); }, 1.0,
                 [](double, const Partials::Out&) {});
        const int s = slotAt(rig.out, (150.0 + off) * bin, 2.0);
        CHECK(s >= 0 && std::fabs(rig.out.level[s] - 0.2512f) < 0.003f, "%d: 20 dB down, %.2f bins off, reads %.4f", rate, off,
              s >= 0 ? static_cast<double>(rig.out.level[s]) : -1.0);
    }
}

// Noise, white and dark, has peaks at every hop and tones never; so has a click.
void testNoiseIsNoTone(int rate) {
    for (const double dark : {0.0, 0.97}) {
        Rig rig(rate);
        std::mt19937 random(3);
        std::normal_distribution<double> noise(0.0, dark > 0.0 ? 0.03 : 0.1);
        double y = 0.0;
        int tones = 0;
        rig.play([&](double) { return y = dark * y + noise(random); }, 10.0, [&](double, const Partials::Out& out) { tones += out.count; });
        CHECK(rig.births <= 1 && tones < 20, "%d: noise made %d tones over %d hops", rate, rig.births, tones);
        CHECK(rig.out.tonalness < 0.05f, "%d: noise reads %.2f tonal", rate, static_cast<double>(rig.out.tonalness));
    }
    Rig rig(rate);
    const auto clicks = [](double t) { return std::fmod(t, 0.31) < 0.0003 ? 0.8 : 1e-4 * std::sin(kTau * 9000.0 * t); };
    rig.play(clicks, 3.0, [](double, const Partials::Out&) {});
    CHECK(rig.births == 0, "%d: clicks made %d tones", rate, rig.births);
}

// More tones than slots: the faintest are left out, and a loud newcomer gets a slot once a faint one has faded.
void testLoudNewcomerFindsRoom(int rate) {
    Rig rig(rate);
    rig.play(
        [](double t) {
            double v = 0.0;
            for (int i = 0; i < 20; i++) v += (0.02 + 0.001 * i) * std::sin(kTau * (300.0 + 150.0 * i) * t);
            return v + (t > 1.0 ? 0.2 * std::sin(kTau * 4000.0 * t) : 0.0);
        },
        1.6,
        [&](double t, const Partials::Out& out) {
            if (t > 0.5 && t < 1.0) CHECK(out.count == Partials::kSlots, "%d: %d of 16 slots in use", rate, out.count);
        });
    CHECK(slotAt(rig.out, 4000.0, 5.0) >= 0, "%d: a loud newcomer has no slot", rate);
}

// Silence: nothing is born, what sounded fades to rest within the hold, and music coming back is born anew once.
void testSilence(int rate) {
    Rig rig(rate);
    rig.play([](double) { return 0.0; }, 0.5, [](double, const Partials::Out& out) {
        CHECK(out.count == 0 && out.tonalness == 0.0f, "silence holds tones");
    });
    CHECK(rig.births == 0, "silence made a tone");
    const auto tone = [](double t) { return t < 1.5 || t > 2.5 ? 0.3 * std::sin(kTau * 440.0 * t) : 0.0; };
    rig.play(tone, 2.4 - 0.5, [&](double t, const Partials::Out& out) {
        if (t < 1.5 + 0.12 + 0.03) return;
        CHECK(std::none_of(out.active.begin(), out.active.end(), [](bool a) { return a; }), "%d: a tone is still there %.2f s after", rate, t - 1.5);
    });
    CHECK(rig.births == 1, "one tone, %d births", rig.births);
    CHECK(rig.out.tonalness < 0.01f, "tonalness rests at %.3f", static_cast<double>(rig.out.tonalness));
    rig.play(tone, 1.0, [](double, const Partials::Out&) {});
    CHECK(rig.births == 2 && slotAt(rig.out, 440.0, 1.0) >= 0, "%d: the tone's return: %d births", rate, rig.births);
}

// Four notes of five partials each, that fade out and in again two semitones up.
double busy(double t) {
    const double fade = std::min(1.0, std::fabs(t - 0.8) / 0.1);
    double v = 0.0;
    double loud = 0.05;
    for (const double note : {48.0, 55.0, 64.0, 71.0}) {
        loud *= 1.23;  // no two partials equally loud, so none is ranked by rounding
        for (int h = 1; h <= 5; h++) v += loud / h * std::sin(kTau * midiHz(note + (t > 0.8 ? 2.0 : 0.0)) * h * t);
    }
    return fade * v;
}

// How many slots read differently.
int differing(const Partials::Out& a, const Partials::Out& b, float within) {
    int n = 0;
    for (int s = 0; s < Partials::kSlots; s++) {
        n += a.active[s] != b.active[s] || a.birth[s] != b.birth[s] || std::fabs(a.pitch[s] - b.pitch[s]) > within ||
             std::fabs(a.level[s] - b.level[s]) > within || std::fabs(a.age[s] - b.age[s]) > within;
    }
    return n;
}

// 11 dB down is the same picture, slot for slot, but for a rare peak right at a threshold (the floor is counted in
// steps, which another volume rounds otherwise); and reset() is as good as new.
void testVolumeAndReset(int rate) {
    std::vector<Partials::Out> loud;
    Rig(rate).play(busy, 1.6, [&](double, const Partials::Out& out) { loud.push_back(out); });
    size_t i = 0;
    int differ = 0;
    const auto quiet = [](double t) { return 0.28 * busy(t); };
    Rig(rate).play(quiet, 1.6, [&](double, const Partials::Out& out) { differ += differing(out, loud[i++], 0.02f); });
    const int all = static_cast<int>(loud.size()) * Partials::kSlots;
    CHECK(differ < all / 20, "%d: %d of %d slots differ 11 dB down", rate, differ, all);

    Rig used(rate);
    used.play([](double t) { return 0.4 * std::sin(kTau * 333.0 * t); }, 1.0, [](double, const Partials::Out&) {});
    used.partials.reset();
    Rig fresh(rate);
    std::vector<float> mag(kSize / 2 + 1, 1e-6f);
    Partials::Out a;
    Partials::Out b;
    differ = 0;
    for (int h = 0; h < 60; h++) {
        for (int k = 0; k < 3; k++) {
            const int at = 40 + 37 * k;
            mag[at] = 0.2f;
            mag[at - 1] = mag[at + 1] = 0.1f;
        }
        used.partials.step(mag.data(), false, a);
        fresh.partials.step(mag.data(), false, b);
        differ += differing(a, b, 0.0f) + (a.count != b.count) + (a.tonalness != b.tonalness);
    }
    CHECK(differ == 0 && a.count == 3, "%d: %d hops differ after reset(), %d tones", rate, differ, a.count);
}

// A spectrum made by hand: a flat floor, and at bin 60 a peak `rise` times over it with a steady tone's shape.
std::vector<float> peakOver(float floor, float rise) {
    std::vector<float> mag(kSize / 2 + 1, floor);
    mag[60] = rise * floor;
    mag[59] = mag[61] = 0.5f * rise * floor;
    return mag;
}

// A tone that sinks until only a bump of the floor is left where it was: the bump carries it for a moment and no
// longer. Without the limit on doubt, noise would keep a dead tone sounding for ever.
void testABumpDoesNotKeepATone(int rate) {
    Partials op;
    op.configure({static_cast<float>(rate), kSize, static_cast<float>(kHop) / static_cast<float>(rate)});
    Partials::Out out;
    const std::vector<float> tone = peakOver(1e-3f, 100.0f);
    const std::vector<float> bump = peakOver(1e-3f, 3.0f);
    for (int h = 0; h < 40; h++) op.step(tone.data(), false, out);
    CHECK(out.count == 1, "%d: %d tones, not one", rate, out.count);
    const auto play = [&](double seconds) {
        for (int h = 0; h < static_cast<int>(seconds * rate / kHop); h++) op.step(bump.data(), false, out);
    };
    play(0.15);
    CHECK(out.count == 1, "%d: the bump does not carry the tone at all", rate);
    play(Partials::kDoubtSeconds + Partials::kHoldSeconds);
    CHECK(std::none_of(out.active.begin(), out.active.end(), [](bool a) { return a; }), "%d: a bump of the floor still sounds", rate);
}

// Infinite or huge magnitudes pass, and the next good spectra read as they did.
void testABrokenSpectrumPasses(int rate) {
    for (const float bad : {std::numeric_limits<float>::infinity(), 1e30f, std::nanf("")}) {
        Partials op;
        op.configure({static_cast<float>(rate), kSize, static_cast<float>(kHop) / static_cast<float>(rate)});
        Partials::Out out;
        const std::vector<float> tone = peakOver(1e-4f, 1000.0f);
        for (int h = 0; h < 40; h++) op.step(tone.data(), false, out);
        std::vector<float> broken = tone;
        broken[61] = broken[200] = bad;
        for (int h = 0; h < 3; h++) {
            op.step(broken.data(), false, out);
            CHECK(std::isfinite(out.tonalness), "%d: %g reaches the tonalness", rate, static_cast<double>(bad));
        }
        for (int h = 0; h < 60; h++) op.step(tone.data(), false, out);
        CHECK(out.count == 1 && out.tonalness > 0.98f, "%d: after %g, %d tones, tonalness %.2f", rate, static_cast<double>(bad), out.count,
              static_cast<double>(out.tonalness));
    }
}

// 46 dB under the last song's, a tone is no tone until the last song is forgotten, which newSong() does; one that
// is still in its slot stays there.
void testNewSong() {
    for (const bool told : {false, true}) {
        Partials op;
        op.configure({48000.0f, kSize, static_cast<float>(kHop) / 48000.0f});
        Partials::Out out;
        const std::vector<float> loud = peakOver(1e-5f, 40000.0f);
        const std::vector<float> soft = peakOver(1e-6f, 2000.0f);
        for (int h = 0; h < 40; h++) op.step(loud.data(), false, out);
        if (told) op.newSong();
        op.step(loud.data(), false, out);
        CHECK(out.count == 1 && !std::count(out.birth.begin(), out.birth.end(), true) && *std::max_element(out.level.begin(), out.level.end()) > 0.99f,
              "a tone held into the new song goes on");
        for (int h = 0; h < 40; h++) op.step(loud.data(), true, out);
        if (told) op.newSong();
        for (int h = 0; h < 10; h++) op.step(soft.data(), false, out);
        CHECK(out.count == (told ? 1 : 0), "%s: %d tones", told ? "a new song" : "the same song", out.count);
    }
}

void testBeforeConfigure() {
    Partials op;
    Partials::Out out;
    const std::vector<float> tone = peakOver(1e-4f, 1000.0f);
    for (int h = 0; h < 10; h++) op.step(tone.data(), h == 5, out);
    CHECK(out.count == 0 && out.tonalness == 0.0f && !out.active[0], "at rest before configure()");
}

}  // namespace

int main() {
    for (const int rate : {44100, 48000}) {
        testSteadyTones(rate);
        testVibratoIsOneTone(rate);
        testSemitoneApart(rate);
        testCrossingKeepsSlots(rate);
        testChordsBirthOncePerNote(rate);
        testLevelIsExact(rate);
        testNoiseIsNoTone(rate);
        testLoudNewcomerFindsRoom(rate);
        testSilence(rate);
        testVolumeAndReset(rate);
        testABumpDoesNotKeepATone(rate);
        testABrokenSpectrumPasses(rate);
    }
    testNewSong();
    testBeforeConfigure();
    if (failures == 0) std::printf("partials_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
