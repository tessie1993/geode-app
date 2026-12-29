#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <span>

#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"

// Passage: where the music is going, over seconds to a minute. Builds, breakdowns, the moment everything comes back, and
// one part giving way to another. Mostly slow curves that say how much, which way and how fast; a few moments beside them.
//
//   |X| ─► power in 4 bands, ten times a second ─► level, brightness, how much starts ─┬─► slopes ─► trend, course, build
//                                                                                     ├─► against the song's usual ─► energy, emptied, parts
//                                                                                     ├─► against its own last seconds ─► back, drop
//                                                                                     └─► last seconds against the ones before ─► change, section
//
//   port         width     meaning
//   in  longMag  n/2 + 1   the long spectrum
//   in  flow     flow::    kSilent, kStarved and kNewSong are read
//   out passage  Channel   see below
//   out parts    kBands    -1..1 each band against what the song usually has there: gone, 0 as usual, more than usual
//
// It hears no drums, knows no tempo and compares nothing with a fixed loudness: the song's own levels are the measure, so
// a loud master and a quiet recording read alike.
//
// A build is a climb of the highs, or of the highs against the bass, that goes on: a line has to fit it better than one
// step does, or every part that comes in brighter would be a build. `back` is a return to something that was missing in
// every one of the last seconds, so a fill or a short gap is none.
//
// How well: on 608 songs whose parts people marked, none of them used for tuning, 0.48 of the marks are told as a
// `section`, 2.5 s after the part begins, and 0.54 of the sections told are marks, where guessing gives 0.26. A lift of
// 3 dB or more at a mark is told as `back` 0.69 of the time, after 0.2 s. In 30 free songs, 68 of the 78 `drop`s are marked
// or a lift that lasts. Weak: a part that changes its chords or its tune but not its sound is not told, and a drop that is no
// fuller than its build is missed.
namespace geode::sound::ops {

class Passage final : public Operator {
public:
    enum Input { kLongMag, kFlow, kInputs };
    enum Output { kPassage, kParts, kOutputs };
    enum Channel {
        kEnergy,   // 0..1 how full this moment is between the quietest and the fullest the song has been lately
        kTrend,    // -1..1 falling or rising over the last `rise` seconds, and how surely
        kCourse,   // -1..1 the same over four times as long
        kBuild,    // 0..1 a build: the highs climb, by themselves or against the bass, and go on climbing
        kEmptied,  // 0..1 how much has been taken away from what the song usually has
        kChange,   // 0..1 how different the last seconds are from the ones before
        kBack,     // on one hop: what was missing is back at once, 0..1 how much came back
        kDrop,     // on one hop: the same after a build or a breakdown, 0..1 how tense that was, never under `tense`
        kSection,  // on one hop: another part has begun. At once with a strong `back`, else once it has played a while;
                   // `change` goes on to say how different it is
        kSince,    // seconds since the last kSection
        kWidth
    };
    static constexpr int kBands = 4;  // 30 to 200 Hz, to 800, to 3000, to 11000

    enum Setting {
        kUsual,      // seconds over which the song's usual levels are learnt
        kRise,       // seconds that a trend and a build look back over
        kMissing,    // seconds something must have been missing before its return counts
        kBackAt,     // decibels of return that count
        kBefore,     // seconds a part is compared with
        kAfter,      // seconds the new part must have played
        kSectionAt,  // how different it must be, in spreads of the music itself
        kRest,       // seconds between two returns, at least; twice that between two parts
        kTense,      // how much build or emptiness makes a return a drop
        kHolds,      // seconds until a tension that has ended is forgotten
        kOpens,      // how strong a return opens a part at once
        kSettings
    };

    bool configure(const Format& format, std::span<const float> settings, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs || settings.size() != kSettings) return false;
        std::copy(settings.begin(), settings.end(), set_.begin());
        const int width = in[kLongMag];
        if (!spectrumFits(format, width) || !widthsAre(in, {width, flow::kWidth})) return false;
        out[kPassage] = kWidth;
        out[kParts] = kBands;
        const SpectrumSpec spec = spectrumOf(format, width);
        for (size_t b = 0; b < kBands; b++) bins_[b] = bins(spec, kEdges[b], kEdges[b + 1]);
        hops_ = std::max(1, static_cast<int>(std::lround(kSlice / spec.dt)));
        slice_ = static_cast<float>(hops_) * spec.dt;
        reset();
        return true;
    }

    void reset() override {
        begin();
        out_ = {};
        parts_ = {};
    }

    void step(const Hop& hop, In in, Out out) override {
        const float dt = hop.seconds;
        if (on(in[kFlow][flow::kNewSong])) begin();
        out_[kBack] = out_[kDrop] = out_[kSection] = 0.0f;
        // A pause is not the music going quiet, and what comes before the first sound is no part of it.
        const bool silent = on(in[kFlow][flow::kSilent]);
        if (!on(in[kFlow][flow::kStarved]) && !(silent && heard_ == 0)) {
            for (size_t b = 0; b < kBands; b++) {
                float power = 0.0f;
                for (int k = bins_[b].from; k < bins_[b].to; k++) {
                    const float m = in[kLongMag][static_cast<size_t>(k)];
                    power += m * m;
                }
                if (std::isfinite(power)) power_[b] += power;
            }
            out_[kSince] += dt;
            if (++gathered_ >= hops_) slice(silent);
        }
        constexpr float kEase = 0.15f;
        for (const Channel c : {kEnergy, kTrend, kCourse, kBuild, kEmptied, kChange}) out_[c] = follow(out_[c], to_[c], kEase, dt);
        for (size_t b = 0; b < kBands; b++) parts_[b] = follow(parts_[b], partsTo_[b], kEase, dt);
        std::copy(out_.begin(), out_.end(), out[kPassage].begin());
        std::copy(parts_.begin(), parts_.end(), out[kParts].begin());
    }

private:
    static constexpr std::array<float, kBands + 1> kEdges = {30.0f, 200.0f, 800.0f, 3000.0f, 11000.0f};
    static constexpr std::array<float, kBands> kWeight = {0.4f, 0.2f, 0.2f, 0.2f};
    static constexpr float kSlice = 0.1f;    // seconds; a whole number of hops near it
    static constexpr int kPast = 512;        // slices kept, about 50 s
    static constexpr int kHalf = 5;          // slices, half a second: a beat of nearly any music, so its level does not swing with the kick
    static constexpr int kSecond = 10;
    static constexpr int kJust = 2;          // slices: how loud it is at this moment
    static constexpr int kSettled = 60;      // slices before the usual levels say something
    static constexpr float kMost = 12.0f;    // decibels: a band that leaves or comes back whole counts as this much
    static constexpr float kTrendFull = 6.0f;   // decibels over `rise` seconds
    static constexpr float kCourseFull = 9.0f;  // ... and over kCourseTimes as long
    static constexpr float kCourseTimes = 4.0f;
    static constexpr float kRearm = 0.6f;    // of its threshold: a moment can be told again once it has been under this
    static constexpr float kQuietest = 1e-10f;

    enum Feature { kAll, kBass, kLowMiddle, kHighMiddle, kTop, kBright, kActivity, kFeatures };
    using Row = std::array<float, kFeatures>;

    void begin() {
        power_ = {};
        gathered_ = 0;
        heard_ = 0;
        head_ = 0;
        raw_ = {};
        second_ = {};
        row_ = {};
        usual_ = {};
        high_ = low_ = 0.0f;
        to_ = {};
        partsTo_ = {};
        sinceBack_ = sinceSection_ = 1e6f;
        sinceDrop_ = kPast;
        backArmed_ = sectionArmed_ = true;
        activity_ = 0.0f;
        tension_ = tensionAge_ = 0.0f;
        out_[kSince] = 0.0f;
    }

    static float db(float power) { return 10.0f * std::log10(std::max(power, kQuietest)); }
    size_t at(int age) const { return static_cast<size_t>((head_ - 1 - age + 2 * kPast) % kPast); }
    int slices(Setting s, float times = 1.0f) const { return std::clamp(static_cast<int>(std::lround(set_[s] * times / slice_)), 2, kPast - 1); }

    // The mean power of a band over the last `n` slices.
    float mean(size_t b, int n) const {
        n = std::min(n, heard_);
        float sum = 0.0f;
        for (int i = 0; i < n; i++) sum += raw_[at(i)][b];
        return sum / static_cast<float>(n);
    }

    struct Slope {
        float change;  // over the whole stretch
        float sure;    // 0..1 how much of the movement it explains
        float ramp;    // 0..1 it goes on all the way, 0 when it is one step
    };
    Slope slope(Feature f, int n) const {
        n = std::min(n, heard_);
        if (n < 8) return {0.0f, 0.0f, 0.0f};
        float y = 0.0f;
        for (int i = 0; i < n; i++) y += row_[at(i)][f];
        y /= static_cast<float>(n);
        const float mid = 0.5f * static_cast<float>(n - 1);
        float xy = 0.0f;
        float yy = 0.0f;
        for (int i = 0; i < n; i++) {
            const float d = row_[at(i)][f] - y;
            xy += (mid - static_cast<float>(i)) * d;
            yy += d * d;
        }
        const float xx = static_cast<float>(n) * (static_cast<float>(n) * static_cast<float>(n) - 1.0f) / 12.0f;
        if (yy < 1e-6f) return {0.0f, 0.0f, 0.0f};
        // What the best single step leaves over, against what the line leaves over.
        float step = 0.0f;
        float left = 0.0f;
        for (int i = 0; i + 1 < n; i++) {
            left += row_[at(i)][f] - y;
            const float k = static_cast<float>(i + 1);
            step = std::max(step, left * left * static_cast<float>(n) / (k * (static_cast<float>(n) - k)));
        }
        const float line = xy * xy / xx;
        const float overStep = std::max(yy - step, 1e-6f);
        const float overLine = std::max(yy - line, 1e-6f);
        return {xy / xx * static_cast<float>(n), clamp01(line / yy), clamp01(kRampGain * (overStep / (overStep + overLine) - kRampFrom))};
    }

    void slice(bool silent) {
        std::array<float, kBands> p{};
        for (size_t b = 0; b < kBands; b++) p[b] = power_[b] / static_cast<float>(gathered_);
        power_ = {};
        gathered_ = 0;
        const size_t now = static_cast<size_t>(head_);
        const std::array<float, kBands> before = raw_[at(0)];
        raw_[now] = p;
        head_ = (head_ + 1) % kPast;
        heard_ = std::min(heard_ + 1, kPast);
        sinceBack_ += slice_;
        sinceSection_ += slice_;
        sinceDrop_ = std::min(sinceDrop_ + 1, kPast);

        Row& r = row_[now];
        float total = 0.0f;
        float stepUp = 0.0f;
        for (size_t b = 0; b < kBands; b++) {
            const float m = mean(b, kHalf);
            total += m;
            r[kBass + b] = db(m);
            second_[now][b] = db(mean(b, kSecond));
            if (heard_ > 1) stepUp += std::clamp(db(p[b]) - db(before[b]), 0.0f, kMost) / static_cast<float>(kBands);
        }
        r[kAll] = db(total);
        r[kBright] = r[kTop] - r[kBass];
        activity_ = follow(activity_, stepUp, 0.7f, slice_);
        r[kActivity] = activity_;

        if (!silent || heard_ <= 1) learn();
        measure();
        trends();
        back();
        change();
    }

    // What the song usually has: the level each band is over a fifth of the time, and the ends of the whole mix's range.
    // It settles within the first seconds.
    void learn() {
        const Row& r = row_[at(0)];
        if (heard_ <= 1) {
            for (size_t b = 0; b < kBands; b++) usual_[b] = r[kBass + b];
            high_ = low_ = r[kAll];
            return;
        }
        const float age = static_cast<float>(heard_) * slice_;
        const float pace = std::min(1.0f, 4.0f * slice_ / (age + 1.0f) + 3.0f * slice_ / set_[kUsual]);
        // `y` is over `x` for the share `under` of the time.
        const auto settle = [pace](float& y, float x, float under) {
            const float d = std::clamp(x - y, -kMost, kMost);
            y += pace * d * (d > 0.0f ? under : 1.0f - under);
        };
        for (size_t b = 0; b < kBands; b++) settle(usual_[b], r[kBass + b], 0.8f);
        settle(high_, r[kAll], 0.95f);
        settle(low_, r[kAll], 0.05f);
    }

    void measure() {
        const size_t now = at(0);
        // A song that hardly moves is not stretched to fill the range.
        constexpr float kNarrowest = 9.0f;
        // A band this far under its usual level begins to count as gone.
        constexpr float kGoing = 3.0f;
        // With the bass and one other band gone the music is as good as empty.
        constexpr float kEnough = 1.6f;
        const float span = std::max(high_ - low_, kNarrowest);
        to_[kEnergy] = clamp01((row_[now][kAll] - (high_ - span)) / span);
        float gone = 0.0f;
        for (size_t b = 0; b < kBands; b++) {
            const float d = second_[now][b] - usual_[b];
            partsTo_[b] = std::clamp(d / kMost, -1.0f, 1.0f);
            gone += kWeight[b] * clamp01((-d - kGoing) / (kMost - kGoing));
        }
        to_[kEmptied] = clamp01(kEnough * gone);
    }

    void trends() {
        const auto weigh = [](Slope s, float full) { return std::clamp(s.change * s.sure / full, -1.0f, 1.0f); };
        to_[kTrend] = weigh(slope(kAll, slices(kRise)), kTrendFull);
        to_[kCourse] = weigh(slope(kAll, slices(kRise, kCourseTimes)), kCourseFull);
        // Builds are short and long: the one that shows best. What came before a drop is no part of the next one.
        float climb = 0.0f;
        // The first seconds of anything climb from nothing.
        for (const float share : heard_ < kSettled ? std::span<const float>() : std::span<const float>(kStretches)) {
            for (const Feature f : {kTop, kBright}) {
                const Slope s = slope(f, std::min(slices(kRise, share), sinceDrop_));
                climb = std::max(climb, weigh(s, kTrendFull) * s.ramp);
            }
        }
        to_[kBuild] = clamp01((climb - kSwell) / (1.0f - kSwell));
        // The most of the last seconds: many a build ends in a moment of nothing.
        const float tense = std::max(to_[kBuild], to_[kEmptied]);
        tensionAge_ += slice_;
        if (tense >= tension_ || tensionAge_ > set_[kHolds]) {
            tension_ = tense;
            tensionAge_ = 0.0f;
        }
    }

    // How far every band stands over the best second of the last few: only what was missing all along can be back.
    void back() {
        if (heard_ < kSettled) return;
        const Row& r = row_[at(0)];
        const int past = std::min(slices(kMissing) + kHalf - kSecond, heard_ - 1);
        float lift = 0.0f;
        float moment = 0.0f;
        float under = 0.0f;
        float bass = 0.0f;
        for (size_t b = 0; b < kBands; b++) {
            float was = db(0.0f);
            for (int i = kHalf; i <= past; i += kHalf) was = std::max(was, second_[at(i)][b]);
            const float up = std::clamp(r[kBass + b] - was, -0.5f * kMost, kMost);
            lift += kWeight[b] * up;
            moment += kWeight[b] * std::clamp(db(mean(b, kJust)) - was, -0.5f * kMost, 1.5f * kMost);
            under += kWeight[b] * std::min(r[kBass + b] - usual_[b], 0.0f);
            if (b == 0) bass = up;
        }
        // The bass alone is enough. While something else stays under what the song usually has, it is not all back.
        lift = std::max(lift, 0.5f * bass) * clamp01(1.0f + 2.0f * under / kMost);
        if (lift < kRearm * set_[kBackAt]) backArmed_ = true;
        if (lift < set_[kBackAt] || !backArmed_ || sinceBack_ < set_[kRest]) return;
        backArmed_ = false;
        sinceBack_ = 0.0f;
        out_[kBack] = std::clamp(moment / kMost, kLeast, 1.0f);
        if (tension_ >= set_[kTense]) {
            out_[kDrop] = std::clamp(tension_, kLeast, 1.0f);
            sinceDrop_ = 0;
            tension_ = to_[kBuild] = 0.0f;
        }
        if (out_[kBack] >= set_[kOpens] && rested()) open();
    }

    void change() {
        const int after = slices(kAfter);
        const int before = std::min(slices(kBefore), heard_ - after);
        if (before < after) return;
        struct Look {
            float mean;
            float spread;  // squared
        };
        const auto look = [&](size_t f, int from, int n) {
            float m = 0.0f;
            float v = 0.0f;
            for (int i = from; i < from + n; i++) m += row_[at(i)][f];
            m /= static_cast<float>(n);
            for (int i = from; i < from + n; i++) v += (row_[at(i)][f] - m) * (row_[at(i)][f] - m);
            return Look{m, v / static_cast<float>(n)};
        };
        float sum = 0.0f;
        for (size_t f = 0; f < kFeatures; f++) {
            const Look a = look(f, 0, after);
            const Look b = look(f, after, before);
            // Decibels that nobody would call a change, however steady the music is.
            const float least = f == kActivity ? 0.6f : 1.2f;
            const float d = a.mean - b.mean;
            sum += d * d / (0.5f * (a.spread + b.spread) + least * least);
        }
        const float differs = std::sqrt(sum / static_cast<float>(kFeatures));
        to_[kChange] = clamp01(0.5f * differs / set_[kSectionAt]);
        // A part opened by a return shows here only later: it is the same change, not the next one.
        if (differs < kRearm * set_[kSectionAt] && sinceSection_ > set_[kAfter]) sectionArmed_ = true;
        if (differs >= set_[kSectionAt] && sectionArmed_ && rested()) open();
    }

    bool rested() const { return sinceSection_ >= 2.0f * set_[kRest]; }
    void open() {
        sectionArmed_ = false;
        sinceSection_ = 0.0f;
        out_[kSince] = 0.0f;
        out_[kSection] = std::clamp(to_[kChange], kLeast, 1.0f);
    }

    static constexpr float kLeast = 0.05f;  // a moment that is told is never 0
    // Of `rise`: builds are short and long.
    static constexpr std::array<float, 3> kStretches = {0.6f, 1.0f, 1.8f};
    static constexpr float kSwell = 0.23f;  // a climb up to this is no build
    // A line leaves over this share of what a step does before it counts as a ramp, and how fast it then does.
    static constexpr float kRampFrom = 0.4f;
    static constexpr float kRampGain = 6.0f;

    std::array<BinRange, kBands> bins_{};
    std::array<float, kSettings> set_{};
    std::array<float, kBands> power_{};
    int gathered_ = 0;  // hops of this slice
    int hops_ = 1;      // hops a slice
    float slice_ = kSlice;
    std::array<std::array<float, kBands>, kPast> raw_{};     // power
    std::array<std::array<float, kBands>, kPast> second_{};  // dB over a second
    std::array<Row, kPast> row_{};                           // dB over half a second
    int head_ = 0;
    int heard_ = 0;
    std::array<float, kBands> usual_{};
    float high_ = 0.0f;
    float low_ = 0.0f;
    float activity_ = 0.0f;
    float tension_ = 0.0f;
    float tensionAge_ = 0.0f;
    float sinceBack_ = 0.0f;
    float sinceSection_ = 0.0f;
    int sinceDrop_ = 0;  // slices
    bool backArmed_ = true;
    bool sectionArmed_ = true;
    std::array<float, kWidth> to_{};
    std::array<float, kWidth> out_{};
    std::array<float, kBands> partsTo_{};
    std::array<float, kBands> parts_{};
};

inline constexpr net::SettingInfo kPassageSettings[] = {
    net::number("usual", 60.0f, 10.0f, 600.0f, "s"),  net::number("rise", 5.0f, 1.0f, 12.0f, "s"),       net::number("missing", 4.0f, 1.0f, 30.0f, "s"),
    net::number("backAt", 2.0f, 0.5f, 12.0f, "dB"),   net::number("before", 8.0f, 2.0f, 40.0f, "s"),    net::number("after", 4.0f, 1.0f, 10.0f, "s"),
    net::number("sectionAt", 0.9f, 0.1f, 10.0f, "spreads"), net::number("rest", 4.0f, 0.5f, 60.0f, "s"),
    net::number("tense", 0.4f, 0.05f, 1.0f), net::number("holds", 4.0f, 0.1f, 30.0f, "s"), net::number("opens", 0.2f, 0.0f, 1.0f)};

inline constexpr net::OperatorType kPassageType{"passage", Passage::kInputs, Passage::kInputs, "longMag|flow", "passage|parts", kPassageSettings,
                                                net::make<Passage>, nullptr, nullptr,
                                                "energy|trend|course|build|emptied|change|back|drop|section|since;low|lowMiddle|highMiddle|top"};

}  // namespace geode::sound::ops
