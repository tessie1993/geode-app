// Host test for the arpeggios, slides and note runs heard in the notes (core/sound/ops/Arp, Glide and Runs), from sound to figure through
// the real spectra: arps at several speeds are told, with their speed, direction and steps; a chord struck again and
// again, a scale, a trill and a repeated note are none; a slide is told with its direction and length; a melody in
// steps and a vibrato are none. No tempo is given or expected.
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/arp_glide_test.cpp core/sound/Fft.cpp core/sound/Pffft.cpp
#include "NoteBench.hpp"
#include "sound/ops/Arp.hpp"
#include "sound/ops/Glide.hpp"
#include "sound/ops/Runs.hpp"

using namespace geode::sound;
using namespace notebench;

namespace {

// Arp, Glide or Runs behind the notes.
template <class Op>
class After {
public:
    explicit After(const Chain& chain, std::span<const net::SettingInfo> settings) : chain_(chain) {
        std::vector<float> set;
        for (const net::SettingInfo& s : settings) set.push_back(s.fallback);
        const int n = ops::notes::kSlots;
        const std::array<int, 6> in = {n, n, n, n, n, ops::flow::kWidth};
        std::array<int, Op::kOutputs> widths{};
        CHECK(op_.configure(chain.format(), set, in, widths), "configure");
        for (const int w : widths) wires_.emplace_back(static_cast<size_t>(w), 0.0f);
        for (std::vector<float>& w : wires_) outs_.push_back(w);
    }
    void step() {
        std::array<std::span<const float>, 6> in;
        for (int c = 0; c < ops::notes::kChannels; c++) in[static_cast<size_t>(c)] = chain_.wire(c);
        in[5] = chain_.flow();
        op_.step(chain_.hop(), in, outs_);
        for (const std::vector<float>& w : wires_) {
            for (const float v : w) CHECK(std::isfinite(v), "not finite");
        }
    }
    float out(int output, size_t channel = 0) const { return wires_[static_cast<size_t>(output)][channel]; }

private:
    const Chain& chain_;
    Op op_;
    std::vector<std::vector<float>> wires_;
    std::vector<std::span<float>> outs_;
};

struct Heard {
    double on = 0.0;     // share of the time from `from` on that an arp is told
    double rate = 0.0;   // the mean speed told, steps a second
    double way = 0.0;    // the mean direction told
    int steps = 0;
};

Heard arpIn(const Sound& s, double from, double to) {
    Chain chain(s);
    After<ops::Arp> arp(chain, ops::kArpSettings);
    Heard h;
    int hops = 0;
    int on = 0;
    while (chain.next()) {
        arp.step();
        if (chain.seconds() < from || chain.seconds() > to) continue;
        hops++;
        if (arp.out(ops::Arp::kStep) > 0.0f) h.steps++;
        if (arp.out(ops::Arp::kActive) < 0.5f) continue;
        on++;
        h.rate += static_cast<double>(arp.out(ops::Arp::kRate));
        h.way += static_cast<double>(arp.out(ops::Arp::kDirection));
    }
    h.on = static_cast<double>(on) / hops;
    h.rate /= std::max(1, on);
    h.way /= std::max(1, on);
    return h;
}

Sound line(const std::vector<float>& figure, double rate, double seconds = 5.0) {
    Sound s(48000, seconds);
    for (int i = 0; 0.4 + i / rate < seconds - 0.2; i++) s.note(0.4 + i / rate, 0.85 / rate, figure[static_cast<size_t>(i) % figure.size()], 0.2f, 4.0f);
    return s;
}

void testArps() {
    // Uneven speeds, so none is a round tempo.
    for (const double rate : {5.3, 7.9, 11.7}) {
        const Heard up = arpIn(line({57, 60, 64, 69}, rate), 2.2, 4.8);
        CHECK(up.on > 0.9, "an arp at %.1f a second is told %.2f of the time", rate, up.on);
        CHECK(std::fabs(up.rate - rate) < 0.05 * rate, "%.1f a second reads %.2f", rate, up.rate);
        CHECK(up.way > 0.5, "up reads %.2f", up.way);
        const int played = static_cast<int>(2.6 * rate);
        CHECK(std::abs(up.steps - played) <= 2 + played / 6, "%d steps of %d", up.steps, played);
    }
    const Heard down = arpIn(line({76, 72, 67, 64, 60}, 8.7), 2.2, 4.8);
    CHECK(down.on > 0.9 && down.way < -0.5, "down: %.2f of the time, direction %.2f", down.on, down.way);
}

void testNoArps() {
    Sound chords(48000, 5.0);
    for (int i = 0; i < 10; i++) {
        for (const float p : {57.0f, 60.0f, 64.0f}) chords.note(0.4 + 0.43 * i, 0.36, p, 0.12f, 3.0f);
    }
    CHECK(arpIn(chords, 1.0, 4.8).on < 0.05, "a chord struck again is no arp");
    CHECK(arpIn(line({60, 62, 64, 65, 67, 69, 71, 72, 71, 69, 67, 65, 64, 62}, 8.0), 1.0, 4.8).on < 0.05, "a scale is no arp");
    CHECK(arpIn(line({64, 67}, 9.0), 1.0, 4.8).on < 0.05, "a trill is no arp");
    CHECK(arpIn(line({62}, 7.0), 1.0, 4.8).on < 0.05, "a repeated note is no arp");
}

struct Slides {
    int count = 0;
    float way = 0.0f;
    float travel = 0.0f;
    double at = 0.0;
};

Slides slidesIn(const Sound& s) {
    Chain chain(s);
    After<ops::Glide> glide(chain, ops::kGlideSettings);
    Slides r;
    while (chain.next()) {
        glide.step();
        if (glide.out(ops::Glide::kGlide, ops::Glide::kBegin) > 0.0f) {
            r.count++;
            r.at = chain.seconds();
        }
        r.way = glide.out(ops::Glide::kGlide, ops::Glide::kDirection);
        r.travel = glide.out(ops::Glide::kGlide, ops::Glide::kTravel);
    }
    return r;
}

void testSlides() {
    struct Case {
        float from, to;
        double seconds;
    };
    for (const Case c : {Case{57, 64, 0.4}, Case{72, 60, 0.6}, Case{50, 52, 0.25}, Case{60, 84, 1.5}}) {
        Sound s(48000, 3.5);
        s.note(0.4, 0.5 + c.seconds + 0.3, c.from, 0.2f, 0.5f, c.to, c.seconds);
        const Slides r = slidesIn(s);
        const float by = c.to - c.from;
        CHECK(r.count == 1, "%.0f to %.0f: %d slides", static_cast<double>(c.from), static_cast<double>(c.to), r.count);
        CHECK(r.way * by > 0.0f, "%.0f to %.0f: the wrong way", static_cast<double>(c.from), static_cast<double>(c.to));
        CHECK(std::fabs(r.travel - by) < 0.5f + 0.1f * std::fabs(by), "%.0f semitones read %.1f", static_cast<double>(by), static_cast<double>(r.travel));
        CHECK(r.at < 0.9 + c.seconds + 0.12, "told at %.2f", r.at);
    }
}

void testNoSlides() {
    const int steps = slidesIn(line({60, 62, 59, 64, 65, 60, 67}, 3.1)).count;
    CHECK(steps == 0, "%d slides in steps", steps);
    Sound s(48000, 4.0);
    s.note(0.4, 3.2, 67.0f, 0.2f, 0.3f, 0.0f, 0.0, 0.4f);
    const int wobbles = slidesIn(s).count;
    CHECK(wobbles <= 1, "%d slides in a vibrato", wobbles);
}

struct Path {
    double on = 0.0;  // share of the time from 1.5 to 4.6 s that a run is told
    int steps = 0;
    int right = 0;    // steps whose move is the one played
    float way = 0.0f;
    float distance = 0.0f;
    bool onwards = true;  // the distance never went back
};

Path runIn(const Sound& s, const std::vector<float>& figure) {
    Chain chain(s);
    After<ops::Runs> runs(chain, ops::kRunsSettings);
    const auto out = [&](int channel) { return runs.out(ops::Runs::kRun, static_cast<size_t>(channel)); };
    Path p;
    int hops = 0;
    int on = 0;
    while (chain.next()) {
        runs.step();
        CHECK(out(ops::Runs::kHeight) >= 0.0f && out(ops::Runs::kHeight) <= 1.0f, "height");
        p.onwards = p.onwards && out(ops::Runs::kDistance) >= p.distance - 1e-4f;
        p.distance = out(ops::Runs::kDistance);
        if (chain.seconds() < 1.5 || chain.seconds() > 4.6) continue;
        hops++;
        on += out(ops::Runs::kActive) > 0.5f;
        p.way += out(ops::Runs::kDirection);
        if (out(ops::Runs::kStep) <= 0.0f) continue;
        p.steps++;
        for (size_t i = 0; i < figure.size(); i++) {
            if (std::fabs(figure[(i + 1) % figure.size()] - figure[i] - out(ops::Runs::kMove)) > 0.5f) continue;
            if (std::fabs(figure[(i + 1) % figure.size()] - runs.out(ops::Runs::kTrailOut)) > 0.5f) continue;
            p.right++;
            break;
        }
    }
    p.on = static_cast<double>(on) / hops;
    p.way /= static_cast<float>(hops);
    return p;
}

void testRuns() {
    const std::vector<float> tune{60, 62, 59, 64, 65, 60, 67};
    for (const double rate : {2.3, 5.9}) {
        const Path p = runIn(line(tune, rate), tune);
        const int played = static_cast<int>(3.1 * rate);
        CHECK(p.on > 0.9, "a tune at %.1f notes a second is a run %.2f of the time", rate, p.on);
        CHECK(std::abs(p.steps - played) <= 1 + played / 5 && p.right >= p.steps * 4 / 5, "%d steps, %d right, of %d", p.steps, p.right, played);
        CHECK(p.onwards && p.distance > 0.6f * static_cast<float>(4.4 * rate), "it went %.1f notes on", static_cast<double>(p.distance));
    }
    const std::vector<float> scale{48, 50, 52, 53, 55, 57, 59, 60, 62, 64, 65, 67, 69, 71, 72, 74, 76, 77, 79, 81, 83, 84, 86, 88};
    const Path up = runIn(line(scale, 5.2), scale);
    CHECK(up.on > 0.9 && up.way > 0.6f, "a rising scale: %.2f of the time, direction %.2f", up.on, static_cast<double>(up.way));

    const Path same = runIn(line({62}, 5.0), {62});
    CHECK(same.on < 0.05 && same.steps == 0, "a repeated note goes nowhere: %.2f", same.on);
    Sound chords(48000, 5.0);
    for (int i = 0; i < 10; i++) {
        for (const float p : {57.0f, 60.0f, 64.0f}) chords.note(0.4 + 0.43 * i, 0.36, p, 0.12f, 3.0f);
    }
    const double struck = runIn(chords, {57}).on;
    CHECK(struck < 0.1, "a chord struck again is no run: %.2f", struck);
}

}  // namespace

int main() {
    testRuns();
    testArps();
    testNoArps();
    testSlides();
    testNoSlides();
    if (failures == 0) std::printf("arp_glide_test: ok\n");
    return failures == 0 ? 0 : 1;
}
