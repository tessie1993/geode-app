// Host test for the longer changes (core/sound/ops/Passage): a steady groove tells nothing; a climb is a build and a step
// is not; everything back after a build or a breakdown is told at once, a short gap is not; another part is a section; the
// same at a tenth of the loudness and at both sample rates; a new song starts over; a broken spectrum never gives a broken
// number.
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/passage_test.cpp core/sound/Fft.cpp core/sound/Pffft.cpp
#include <limits>

#include "NoteBench.hpp"
#include "sound/ops/Passage.hpp"

using namespace geode::sound;
using namespace notebench;
using ops::Passage;

namespace {

using Line = std::array<float, Passage::kWidth>;

struct Moment {
    double at;
    float worth;
};
struct Heard {
    std::vector<double> t;
    std::vector<Line> lines;
    std::vector<std::array<float, Passage::kBands>> parts;

    std::vector<Moment> told(Passage::Channel c) const {
        std::vector<Moment> all;
        for (size_t i = 0; i < t.size(); i++) {
            if (lines[i][c] > 0.0f) all.push_back({t[i], lines[i][c]});
        }
        return all;
    }
    float most(Passage::Channel c, double from, double to) const {
        float m = -1.0f;
        for (size_t i = 0; i < t.size(); i++) {
            if (t[i] >= from && t[i] < to) m = std::max(m, lines[i][c]);
        }
        return m;
    }
    bool once(Passage::Channel c, double from, double to) const {
        const std::vector<Moment> all = told(c);
        return all.size() == 1 && all[0].at >= from && all[0].at < to;
    }
};

class Ear {
public:
    explicit Ear(const net::Format& format, int width = 2049) {
        const std::array<int, 2> in = {width, ops::flow::kWidth};
        std::array<int, Passage::kOutputs> widths{};
        CHECK(op_.configure(format, defaults(ops::kPassageSettings), in, widths) && widths[0] == Passage::kWidth && widths[1] == Passage::kBands, "configure");
    }
    void step(const net::Hop& hop, std::span<const float> mag, std::span<const float> flow, double t, Heard& heard) {
        const std::array<std::span<const float>, 2> in = {mag, flow};
        const std::array<std::span<float>, 2> out = {line_, parts_};
        op_.step(hop, in, out);
        for (int c = 0; c < Passage::kWidth; c++) {
            const float v = line_[static_cast<size_t>(c)];
            const float least = c == Passage::kTrend || c == Passage::kCourse ? -1.0f : 0.0f;
            const float most = c == Passage::kSince ? 1e6f : 1.0f;
            CHECK(v >= least && v <= most, "channel %d at %.2f: %f", c, t, static_cast<double>(v));
        }
        for (const float v : parts_) CHECK(v >= -1.0f && v <= 1.0f, "part %f", static_cast<double>(v));
        heard.t.push_back(t);
        heard.lines.push_back(line_);
        heard.parts.push_back(parts_);
    }

private:
    Passage op_;
    Line line_{};
    std::array<float, Passage::kBands> parts_{};
};

Heard listen(const Sound& s) {
    Chain chain(s);
    Ear ear(chain.format());
    Heard heard;
    while (chain.next()) ear.step(chain.hop(), chain.longMag(), chain.flow(), chain.seconds(), heard);
    return heard;
}

// Bass notes and chords on a half-second beat with a little noise between them.
void groove(Sound& s, double from, double to, float level, bool bass = true, bool rest = true) {
    int beat = 0;
    for (double t = from; t < to - 0.01; t += 0.5, beat++) {
        if (bass) s.note(t, 0.45, 33.0f + static_cast<float>(beat % 4 == 3 ? 3 : 0), 0.35f * level, 2.0f);
        if (!rest) continue;
        for (const float p : {57.0f, 60.0f, 64.0f}) s.note(t, 0.45, p, 0.08f * level, 2.0f);
        s.noise(t + 0.25, 0.05, 0.1f * level);
    }
}
// Noise that swells, in steps too small to hear.
void riser(Sound& s, double from, double seconds, float level) {
    constexpr int kSteps = 200;
    for (int i = 0; i < kSteps; i++) {
        const float x = static_cast<float>(i) / kSteps;
        s.noise(from + seconds * i / kSteps, seconds / kSteps, level * x * x);
    }
}

void testSteady() {
    Sound s(48000, 40.0);
    groove(s, 0.0, 40.0, 1.0f);
    const Heard h = listen(s);
    CHECK(h.told(Passage::kBack).empty() && h.told(Passage::kDrop).empty() && h.told(Passage::kSection).empty(), "a steady groove: %zu back, %zu drops, %zu sections",
          h.told(Passage::kBack).size(), h.told(Passage::kDrop).size(), h.told(Passage::kSection).size());
    CHECK(h.most(Passage::kBuild, 6.0, 40.0) < 0.1f, "no build in it: %.2f", static_cast<double>(h.most(Passage::kBuild, 6.0, 40.0)));
    CHECK(h.most(Passage::kEmptied, 6.0, 40.0) < 0.1f, "nothing missing");
}

// 20 s of music, 8 s with the bass out and noise rising, then all of it again.
Sound buildAndDrop(int rate, float level) {
    Sound s(rate, 40.0);
    groove(s, 0.0, 20.0, level);
    groove(s, 20.0, 28.0, 0.6f * level, false);
    riser(s, 20.0, 8.0, 0.25f * level);
    groove(s, 28.0, 40.0, level);
    return s;
}

void testBuildAndDrop() {
    for (const int rate : {48000, 44100}) {
        for (const float level : {1.0f, 0.1f}) {
            const Heard h = listen(buildAndDrop(rate, level));
            const float build = h.most(Passage::kBuild, 24.0, 28.0);
            CHECK(build > 0.7f, "%d Hz, level %.1f: the build reads %.2f", rate, static_cast<double>(level), static_cast<double>(build));
            CHECK(h.most(Passage::kBuild, 6.0, 20.0) < 0.1f, "none before it");
            CHECK(h.most(Passage::kBuild, 29.5, 40.0) < 0.1f, "none after it: %.2f", static_cast<double>(h.most(Passage::kBuild, 29.5, 40.0)));
            CHECK(h.once(Passage::kDrop, 28.0, 28.5), "%d Hz, level %.1f: %zu drops, the first at %.2f", rate, static_cast<double>(level), h.told(Passage::kDrop).size(),
                  h.told(Passage::kDrop).empty() ? -1.0 : h.told(Passage::kDrop)[0].at);
        }
    }
}

void testBrighterAtOnceIsNoBuild() {
    Sound s(48000, 30.0);
    groove(s, 0.0, 30.0, 1.0f);
    s.noise(15.0, 15.0, 0.12f);
    const Heard h = listen(s);
    CHECK(h.most(Passage::kBuild, 6.0, 30.0) < 0.25f, "one step up is no climb: %.2f", static_cast<double>(h.most(Passage::kBuild, 6.0, 30.0)));
    CHECK(h.once(Passage::kSection, 15.0, 19.5), "but another part: %zu", h.told(Passage::kSection).size());
}

void testBreakdown() {
    Sound s(48000, 45.0);
    groove(s, 0.0, 20.0, 1.0f);
    groove(s, 20.0, 32.0, 0.15f, false);
    groove(s, 32.0, 45.0, 1.0f);
    const Heard h = listen(s);
    CHECK(h.most(Passage::kEmptied, 22.0, 32.0) > 0.7f, "emptied reads %.2f", static_cast<double>(h.most(Passage::kEmptied, 22.0, 32.0)));
    CHECK(h.most(Passage::kEmptied, 34.0, 45.0) < 0.1f, "full again");
    CHECK(h.once(Passage::kBack, 32.0, 32.5) && h.told(Passage::kBack)[0].worth > 0.4f, "all back: %zu", h.told(Passage::kBack).size());
    CHECK(h.once(Passage::kDrop, 32.0, 32.5), "after a tension");
    const std::vector<Moment> parts = h.told(Passage::kSection);
    CHECK(parts.size() == 2 && parts[0].at > 20.0 && parts[0].at < 24.5 && parts[1].at >= 32.0 && parts[1].at < 32.5, "two new parts: %zu", parts.size());
}

void testGapIsNoReturn() {
    Sound s(48000, 30.0);
    groove(s, 0.0, 19.0, 1.0f);
    groove(s, 20.0, 30.0, 1.0f);
    const Heard h = listen(s);
    CHECK(h.told(Passage::kBack).empty() && h.told(Passage::kDrop).empty(), "a second of nothing: %zu back", h.told(Passage::kBack).size());
}

void testPartsTellWhatLeft() {
    Sound s(48000, 28.0);
    groove(s, 0.0, 20.0, 1.0f);
    groove(s, 20.0, 28.0, 1.0f, false);
    const Heard h = listen(s);
    const auto& p = h.parts.back();
    CHECK(p[0] < -0.5f && p[2] > -0.2f, "the bass has left, the rest has not: %.2f, %.2f", static_cast<double>(p[0]), static_cast<double>(p[2]));
}

// What the front end says beside the sound: another song on this hop, a pause, and numbers no spectrum has.
void testFlow() {
    const Sound s = buildAndDrop(48000, 1.0f);
    Chain chain(s);
    Ear ear(chain.format());
    Heard heard;
    std::vector<float> flow(ops::flow::kWidth);
    std::vector<float> broken(2049, std::numeric_limits<float>::quiet_NaN());
    const std::vector<float> nothing(2049);
    while (chain.next()) {
        const double t = chain.seconds();
        std::copy(chain.flow().begin(), chain.flow().end(), flow.begin());
        // The song that begins as the build ends has had no build.
        flow[ops::flow::kNewSong] = t >= 27.9 && t - chain.hop().seconds < 27.9 ? 1.0f : 0.0f;
        ear.step(chain.hop(), chain.longMag(), flow, t, heard);
        if (t > 10.0 && t < 10.1) ear.step(chain.hop(), broken, flow, t, heard);
        // Three seconds of pause: they never happened.
        if (t > 15.0 && t - chain.hop().seconds <= 15.0) {
            flow[ops::flow::kStarved] = flow[ops::flow::kSilent] = 1.0f;
            for (int i = 0; i < 300; i++) ear.step(chain.hop(), nothing, flow, t, heard);
        }
    }
    CHECK(heard.told(Passage::kDrop).empty() && heard.told(Passage::kBack).empty(), "a new song, a pause: %zu drops, %zu back", heard.told(Passage::kDrop).size(),
          heard.told(Passage::kBack).size());
    CHECK(heard.most(Passage::kEmptied, 14.0, 18.0) < 0.2f, "a pause empties nothing");
    CHECK(heard.most(Passage::kSince, 27.95, 28.2) < 0.4f, "the count starts over");
}

}  // namespace

int main() {
    testSteady();
    testBuildAndDrop();
    testBrighterAtOnceIsNoBuild();
    testBreakdown();
    testGapIsNoReturn();
    testPartsTellWhatLeft();
    testFlow();
    std::printf("%s\n", failures == 0 ? "passage: ok" : "passage: FAILED");
    return failures == 0 ? 0 : 1;
}
