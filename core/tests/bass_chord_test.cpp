// Host test for the bass note and the chord (core/sound/ops/BassChord.hpp), through the engine's own FFT and scale:
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/bass_chord_test.cpp core/sound/Fft.cpp core/sound/Pffft.cpp -o bass_chord_test
//
// Bass: the right note from 35 to 220 Hz, plain, bright, or with its fundamental missing, exact to a few hundredths
// of a semitone; the bass and not the chord above it; and never a kick. Chord: root and quality in all twelve keys,
// inverted, over a bass, off A440; one bright note is not a chord; held through silence; one `changed` a change.
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <functional>
#include <limits>
#include <memory>
#include <numbers>
#include <random>
#include <tuple>
#include <vector>

#include "sound/Fft.hpp"
#include "sound/ops/BassChord.hpp"

using geode::sound::Fft;
using geode::sound::ops::BassChord;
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
constexpr int kSize = 4096;

using Signal = std::function<double(double)>;
using Out = BassChord::Out;
using Each = std::function<void(const Out&, double)>;

double d(float v) { return static_cast<double>(v); }
double hzOf(double midi) { return 440.0 * std::pow(2.0, (midi - 69.0) / 12.0); }

BassChord made(int rate) {
    BassChord op;
    op.configure(SpectrumSpec{static_cast<float>(rate), kSize, static_cast<float>(kHop) / static_cast<float>(rate)});
    return op;
}

// Runs `signal` through `op` hop by hop as the engine does and returns the last answer; `each` sees every one.
Out play(BassChord& op, const Signal& signal, double seconds, int rate, const Each& each = {}) {
    static Fft fft(kSize);
    std::vector<float> ring(kSize, 0.0f), windowed(kSize), mag(kSize / 2 + 1);
    Out out;
    const int hops = static_cast<int>(seconds * rate / kHop);
    for (int h = 0; h < hops; h++) {
        std::move(ring.begin() + kHop, ring.end(), ring.begin());
        float peak = 0.0f;
        for (int i = 0; i < kHop; i++) {
            const float v = static_cast<float>(signal(static_cast<double>(h * kHop + i) / rate));
            ring[static_cast<size_t>(kSize - kHop + i)] = v;
            peak = std::max(peak, std::fabs(v));
        }
        for (size_t i = 0; i < kSize; i++) windowed[i] = ring[i] * static_cast<float>(0.5 - 0.5 * std::cos(kTau * static_cast<double>(i) / kSize));
        fft.magnitudes(windowed.data(), mag.data());
        for (float& m : mag) m *= 4.0f / kSize;
        op.step(mag.data(), peak < 1e-5f, out);
        if (each) each(out, static_cast<double>((h + 1) * kHop) / rate);
    }
    return out;
}

// A note of partials `from` to `to` at 1/h.
double note(double midi, double t, int from, int to) {
    double v = 0.0;
    for (int h = from; h <= to; h++) v += std::sin(kTau * hzOf(midi) * h * t + h) / h;
    return v;
}

double chord(const std::vector<double>& notes, double t) {
    double v = 0.0;
    for (const double m : notes) v += 0.12 * note(m, t, 1, 10);
    return v;
}

// A kick: a sine falling from 160 to `hz` in some 30 ms and dying away, every `every` seconds.
double kick(double t, double every, double hz) {
    const double s = std::fmod(t, every);
    return 0.6 * std::exp(-s / 0.07) * std::sin(kTau * (hz * s + (160.0 - hz) * 0.03 * (1.0 - std::exp(-s / 0.03))));
}

Signal noise(double amp, unsigned seed) {
    auto rng = std::make_shared<std::mt19937>(seed);
    auto normal = std::make_shared<std::normal_distribution<double>>(0.0, amp);
    return [rng, normal](double) { return (*normal)(*rng); };
}

void testBassNotes() {
    struct Voice {
        const char* name;
        int from;
        int to;
    };
    for (const int rate : {22050, 44100, 48000}) {
        for (const Voice voice : {Voice{"sine", 1, 1}, Voice{"saw", 1, 20}, Voice{"no fundamental", 2, 8}}) {
            for (double midi = 25.3; midi < 57.0; midi += rate == 48000 ? 2.6 : 7.8) {  // 35 to 220 Hz, between the keys as well as on them
                BassChord op = made(rate);
                const Out out = play(op, [&](double t) { return 0.2 * note(midi, t, voice.from, voice.to); }, 0.5, rate);
                CHECK(std::fabs(d(out.bassMidi) - midi) < 0.05 && out.bassConfidence > 0.5f, "%s %.1f at %d Hz: heard %.2f, sure %.2f", voice.name, midi,
                      rate, d(out.bassMidi), d(out.bassConfidence));
            }
        }
    }
}

void testBassUnderAChordAndADrum() {
    // C over E, the bass quieter than the chord, with a kick at 52 Hz: the bass is the E.
    BassChord op = made(48000);
    int right = 0;
    int sure = 0;
    play(op, [](double t) { return chord({60, 64, 67}, t) + 0.1 * note(40, t, 1, 8) + kick(t, 0.47, 52.0); }, 4.0, 48000, [&](const Out& out, double t) {
        if (t < 0.5 || out.bassConfidence <= 0.5f) return;
        sure++;
        right += out.bassClass == 4.0f && std::fabs(out.bassMidi - 40.0f) < 0.3f;
    });
    CHECK(sure > 100 && right > sure * 95 / 100, "the bass of C/E with a kick: %d right of %d", right, sure);
}

void testKicksAreNoBass() {
    for (const double hz : {45.0, 55.0, 65.0}) {
        BassChord op = made(48000);
        int sure = 0;
        play(op, [&](double t) { return kick(t, 0.43, hz); }, 4.0, 48000, [&](const Out& out, double) { sure += out.bassConfidence > 0.5f; });
        CHECK(sure == 0, "a kick at %.0f Hz was a bass note for %d hops", hz, sure);
    }
}

void testChords() {
    struct Kind {
        const char* name;
        std::vector<int> notes;
        BassChord::Quality quality;
    };
    const std::vector<Kind> kinds = {{"major", {0, 4, 7}, BassChord::kMajor},          {"minor", {0, 3, 7}, BassChord::kMinor},
                                     {"power", {0, 7}, BassChord::kOpen},              {"suspended", {0, 5, 7}, BassChord::kOpen},
                                     {"diminished", {0, 3, 6}, BassChord::kDiminished}, {"seventh", {0, 4, 7, 10}, BassChord::kDominant7}};
    for (const int rate : {44100, 48000}) {
        for (const Kind& kind : kinds) {
            for (int root = 0; root < 12; root += rate == 48000 ? 1 : 5) {
                // Close above G#3, so the lowest note is as often the third or the fifth, over the root in the bass.
                std::vector<double> notes = {36.0 + root};
                for (const int i : kind.notes) notes.push_back(56 + (root + i + 4) % 12);
                BassChord op = made(rate);
                int changes = 0;
                const Out out = play(op, [&](double t) { return chord(notes, t); }, 0.8, rate, [&](const Out& o, double) { changes += o.changed > 0.0f; });
                CHECK(out.chordRoot == static_cast<float>(root) && out.chordQuality == static_cast<float>(kind.quality), "%s on %d at %d Hz: heard %.0f, quality %.0f",
                      kind.name, root, rate, d(out.chordRoot), d(out.chordQuality));
                CHECK(changes >= 1 && changes <= 2, "%s on %d at %d Hz: %d changes for one chord", kind.name, root, rate, changes);
                CHECK(out.chordConfidence > 0.5f, "%s on %d at %d Hz: sure %.2f", kind.name, root, rate, d(out.chordConfidence));
            }
        }
    }
}

// One bright low note holds its own fifth, third and seventh among its overtones. They are not notes.
void testOneNoteIsNoChord() {
    for (const double midi : {45.0, 48.0, 53.0}) {
        BassChord op = made(48000);
        const Out out = play(op, [&](double t) { return 0.3 * note(midi, t, 1, 16); }, 0.8, 48000);
        const int pc = static_cast<int>(midi) % 12;
        for (int i = 0; i < 12; i++) {
            if (i != pc) CHECK(out.chroma[static_cast<size_t>(i)] < 0.3f, "note %.0f lights class %d: %.2f", midi, i, d(out.chroma[static_cast<size_t>(i)]));
        }
        CHECK(out.chroma[static_cast<size_t>(pc)] == 1.0f, "note %.0f lights its own class", midi);
    }
}

void testTuning() {
    for (const double off : {-0.4, -0.2, 0.2, 0.4}) {
        BassChord op = made(48000);
        const Out out = play(op, [&](double t) { return chord({41 + off, 60 + off, 65 + off, 68 + off}, t); }, 1.5, 48000);
        CHECK(out.chordRoot == 5.0f && out.chordQuality == static_cast<float>(BassChord::kMinor), "F minor %.1f off: root %.0f quality %.0f", off,
              d(out.chordRoot), d(out.chordQuality));
        CHECK(std::fabs(d(out.tuning) - off) < 0.05, "tuning %.2f, heard %.2f", off, d(out.tuning));
        CHECK(out.bassClass == 5.0f && std::fabs(d(out.bassMidi) - 41.0 - off) < 0.05, "bass F %.1f off: class %.0f, %.2f", off, d(out.bassClass), d(out.bassMidi));
    }
}

// The chord is read in the music's own tuning. F minor nearly a quarter tone sharp drifts on over the middle between
// two keys: it stays F minor, where measured against A440 it would turn into F sharp.
void testAChordDriftsPastTheQuarterTone() {
    BassChord op = made(48000);
    int changes = 0;
    const Out out = play(
        op,
        [](double t) {
            const double off = t < 1.5 ? 0.42 : 0.58;
            return chord({60 + off, 65 + off, 68 + off}, t);
        },
        3.0, 48000, [&](const Out& o, double t) { changes += t > 1.0 && o.changed > 0.0f; });
    CHECK(out.chordRoot == 5.0f && out.chordQuality == static_cast<float>(BassChord::kMinor) && changes == 0,
          "F minor drifting sharp: root %.0f quality %.0f, %d changes", d(out.chordRoot), d(out.chordQuality), changes);
}

// C, E and G with a quieter A over them are C major or A minor seventh as much as each other. The bass says which.
// Its note is below what the chord is read from, so it can only tell through the bonus.
void testTheBassSettlesATie() {
    const auto four = [](double t) {
        double v = 0.0;
        for (const double midi : {72.0, 76.0, 79.0}) v += 0.1 * note(midi, t, 1, 1);
        return v + 0.035 * note(81.0, t, 1, 1);
    };
    for (const auto& [bass, root, quality] : {std::tuple{33.0, 9.0f, BassChord::kMinor}, std::tuple{24.0, 0.0f, BassChord::kMajor}}) {
        BassChord op = made(48000);
        const Out out = play(op, [&, low = bass](double t) { return four(t) + 0.2 * note(low, t, 1, 1); }, 1.5, 48000);
        CHECK(out.chordRoot == root && out.chordQuality == static_cast<float>(quality), "over bass %.0f: root %.0f quality %.0f", bass, d(out.chordRoot),
              d(out.chordQuality));
    }
}

void testChangesAndHolds() {
    // A minor to F major at 1 s; F stops at 2 s; the same F again at 2.5 s.
    BassChord op = made(48000);
    std::vector<double> changed;
    const Out out = play(
        op,
        [](double t) {
            if (t < 1.0) return chord({45, 57, 60, 64}, t);
            return t < 2.0 || t >= 2.5 ? chord({41, 57, 60, 65}, t) : 0.0;
        },
        3.0, 48000, [&](const Out& o, double t) {
            if (o.changed > 0.0f) changed.push_back(t);
            if (t > 2.45 && t < 2.5) {
                CHECK(o.chordRoot == 5.0f && o.bassClass == 5.0f, "silence holds F: %.0f %.0f", d(o.chordRoot), d(o.bassClass));
                CHECK(o.chordConfidence < 0.2f && o.bassConfidence < 0.2f, "but is not sure of it: %.2f %.2f", d(o.chordConfidence), d(o.bassConfidence));
            }
        });
    CHECK(changed.size() == 2 && changed[0] < 0.4 && changed[1] > 1.1 && changed[1] < 1.4, "%zu changes, the last at %.2f s", changed.size(),
          changed.empty() ? 0.0 : changed.back());
    CHECK(out.chordRoot == 5.0f && out.chordQuality == static_cast<float>(BassChord::kMajor), "ends on F major");
    // A passing chord shorter than the hold never shows.
    BassChord brief = made(48000);
    int changes = 0;
    play(brief, [](double t) { return t > 1.0 && t < 1.08 ? chord({59, 63, 66}, t) : chord({48, 60, 64, 67}, t); }, 2.0, 48000,
         [&](const Out& o, double t) { changes += t > 0.6 && o.changed > 0.0f; });
    CHECK(changes == 0, "an 80 ms chord changed it %d times", changes);
}

void testNoiseAndSilenceAreNoMusic() {
    BassChord op = made(48000);
    int sure = 0;
    int bad = 0;
    play(op, noise(0.2, 5), 4.0, 48000, [&](const Out& out, double) {
        sure += out.chordConfidence > 0.5f || out.bassConfidence > 0.5f;
        bool ok = std::isfinite(out.bassMidi) && std::isfinite(out.tuning) && out.chordConfidence >= 0.0f && out.chordConfidence <= 1.0f &&
                  out.bassConfidence >= 0.0f && out.bassConfidence <= 1.0f && out.chordRoot >= -1.0f && out.chordRoot < 12.0f;
        for (const float c : out.chroma) ok = ok && c >= 0.0f && c <= 1.0f;
        bad += !ok;
    });
    CHECK(bad == 0 && sure == 0, "noise: %d hops out of range, %d sure", bad, sure);
    BassChord quiet = made(48000);
    const Out out = play(quiet, [](double) { return 0.0; }, 0.5, 48000);
    CHECK(out.chordRoot == -1.0f && out.bassClass == -1.0f && out.chordConfidence == 0.0f && out.bassConfidence == 0.0f, "silence names nothing");
    // A broken spectrum passes through without a mark.
    std::vector<float> mag(kSize / 2 + 1, std::nanf(""));
    Out broken;
    quiet.step(mag.data(), false, broken);
    CHECK(std::isfinite(broken.bassMidi) && std::isfinite(broken.chroma[0]) && broken.chordRoot == -1.0f, "a NaN spectrum");
}

// Huge magnitudes, whose powers overflow, leave no mark either: the chord after them is named as ever.
void testABrokenSpectrumPasses() {
    for (const float bad : {1e30f, 3e38f, std::numeric_limits<float>::infinity()}) {
        BassChord op = made(48000);
        const Signal music = [](double t) { return chord({41, 60, 65, 68}, t); };
        play(op, music, 0.5, 48000);
        std::vector<float> mag(kSize / 2 + 1, 1e-4f);
        mag[40] = mag[80] = mag[107] = bad;
        Out out;
        for (int h = 0; h < 5; h++) op.step(mag.data(), false, out);
        const Out after = play(op, music, 0.8, 48000);
        bool finite = std::isfinite(after.tuning) && std::isfinite(after.bassMidi);
        for (const float c : after.chroma) finite = finite && std::isfinite(c);
        CHECK(finite && after.chordRoot == 5.0f && after.chordConfidence > 0.5f, "after %g: root %.0f, sure %.2f", d(bad), d(after.chordRoot),
              d(after.chordConfidence));
    }
}

void testBeforeConfigure() {
    BassChord op;
    const std::vector<float> mag(kSize / 2 + 1, 0.1f);
    Out out;
    out.changed = out.bassConfidence = 9.0f;
    op.step(mag.data(), false, out);
    CHECK(out.changed == 0.0f && out.bassConfidence == 0.0f && out.chordRoot == -1.0f, "at rest before configure()");
}

std::vector<float> trace(BassChord& op, const Signal& signal) {
    std::vector<float> all;
    play(op, signal, 0.6, 44100, [&](const Out& o, double) {
        all.insert(all.end(), o.chroma.begin(), o.chroma.end());
        all.insert(all.end(), {o.bassMidi, o.bassClass, o.bassConfidence, o.chordRoot, o.chordQuality, o.chordConfidence, o.changed, o.tuning});
    });
    return all;
}

void testVolumeAndReset() {
    const Signal music = [](double t) { return chord({38, 57, 62, 65}, t) + 0.3 * kick(t, 0.41, 50.0); };
    BassChord fresh = made(44100);
    const std::vector<float> loud = trace(fresh, music);
    BassChord soft = made(44100);
    const std::vector<float> quiet = trace(soft, [&](double t) { return 0.25 * music(t); });
    float worst = 0.0f;
    for (size_t i = 0; i < loud.size(); i++) worst = std::max(worst, std::fabs(loud[i] - quiet[i]));
    CHECK(worst < 0.01f, "12 dB quieter differs by %.4f", d(worst));
    BassChord used = made(44100);
    trace(used, [](double t) { return chord({43, 59, 62, 67.3}, t); });
    used.reset();
    CHECK(trace(used, music) == loud, "reset() leaves something behind");
}

}  // namespace

int main() {
    testBassNotes();
    testBassUnderAChordAndADrum();
    testKicksAreNoBass();
    testChords();
    testOneNoteIsNoChord();
    testTuning();
    testAChordDriftsPastTheQuarterTone();
    testTheBassSettlesATie();
    testChangesAndHolds();
    testNoiseAndSilenceAreNoMusic();
    testABrokenSpectrumPasses();
    testBeforeConfigure();
    testVolumeAndReset();
    if (failures == 0) std::printf("bass_chord_test: ok\n");
    return failures == 0 ? 0 : 1;
}
