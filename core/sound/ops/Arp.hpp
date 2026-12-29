#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <span>

#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/NoteSet.hpp"
#include "sound/ops/Ports.hpp"

namespace geode::sound::ops {

// Hears an arpeggio in the notes: a chord played one note at a time, at an even pace, again and again. It reads the
// notes only, no drum hits and no tempo: the pace is the arp's own.
//
//   in    pitch | level | start | age | held   the notes (NoteSet.hpp)
//         flow                                  silence and song changes
//   out   active      0 to 1 while an arp plays
//         step        its loudness on the hop a step is heard, 0 between steps
//         place       0 to 1, how far through its figure it is, 0 at the lowest note
//         height      0 to 1, where the last step lies between its lowest and highest note
//         direction   1 going up, -1 going down, 0 for both ways or no order
//         rate        steps a second
//         size        how many different notes it goes through
//         span        semitones from its lowest to its highest note
//         sure        0 to 1, how much it looks like an arp
//
// How. Every note start opens a line with each of the starts just before it, and goes on with each line that was due a
// step now. So lines at many speeds run side by side through the same notes, and only those that keep finding a note on
// time last. A line is an arp when it leaps rather than walks a scale, comes back to its notes, repeats its moves, uses
// three to about five notes of the octave, and no other notes start in its register that it does not go through.
//
// How well, on held-out pieces: told 0.89 of the time an arp plays alone, 0.87 with drums, 0.77 in a full mix, about 1 s
// after it begins (two times round). Of the time without an arp it wrongly tells one 0.11, 0.13 and 0.21. Trills and
// scales inside a mix fool it most.
class Arp final : public Operator {
public:
    enum Input { kPitch, kLevel, kStart, kAge, kHeld, kFlow, kInputs };
    static_assert(static_cast<int>(kFlow) == static_cast<int>(notes::kChannels));
    enum Output { kActive, kStep, kPlace, kHeight, kDirection, kRate, kSize, kSpan, kSure, kOutputs };
    enum Setting {
        kMinSteps,  // steps before it can be told
        kFastest,   // seconds from step to step, at least
        kSlowest,   // ... and at most
        kIs,        // a figure this good, 0..1, is an arp
        kStays,     // ... and it stays one down to this
        kSettings
    };

    // How uneven the steps may be, as a share (squared) of how far off a step may come.
    static constexpr float kLoose = 0.5f;

    bool configure(const Format& format, std::span<const float> settings, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs || settings.size() != kSettings) return false;
        if (!(std::isfinite(format.rate) && format.rate > 0.0f && format.hop > 0)) return false;
        constexpr int n = notes::kSlots;
        if (!widthsAre(in, {n, n, n, n, n, flow::kWidth})) return false;
        minSteps_ = static_cast<int>(settings[kMinSteps]);
        fastest_ = settings[kFastest];
        slowest_ = settings[kSlowest];
        is_ = settings[kIs];
        stays_ = settings[kStays];
        std::fill(out.begin(), out.end(), 1);
        reset();
        return true;
    }

    void reset() override {
        now_ = 0.0;
        nextEvent_ = 1;
        names_ = 0;
        lines_ = {};
        events_ = {};
        slotEvent_ = {};
        state_ = {};
    }

    void step(const Hop& hop, In in, Out out) override {
        const float dt = hop.seconds;
        now_ += dt;
        const uint32_t before = nextEvent_;
        hear(in);
        // How late a tracker may tell of a note, on top of what the playing is off by.
        const float slack = 2.2f * dt;
        for (Line& l : lines_) {
            if (l.count == 0 || now_ <= l.due + reach(l, slack)) continue;
            // The step did not come. One that went on through a note of its own has a line to follow it already.
            if (l.followed || ++l.misses > kMostMissed) {
                l = {};
                continue;
            }
            l.push(0);
            l.due += l.period;
            l.score = l.score * kForget - 0.5f;
        }
        for (uint32_t id = before; id != nextEvent_; id++) extend(id, slack);
        follow(dt, before);
        write(out);
    }

private:
    // Everything about a line that says whether it is an arp.
    struct Figure {
        float quality = 0.0f;
        float leaps = 0.0f, gaps = 0.0f, reuse = 0.0f, repeat = 0.0f, rivals = 0.0f, missing = 0.0f, error = 0.0f, same = 0.0f;
        int size = 0;
        int back = 0;
        int classes = 0;
        int length = 0;
        float low = 0.0f, high = 0.0f;
        float place = 0.0f;
        int direction = 0;
    };
    static constexpr int kEvents = 64;  // a power of two
    static constexpr int kLines = 96;
    static constexpr int kMemory = 20;
    static constexpr int kMostMissed = 2;
    static constexpr float kForget = 0.9f;

    struct Event {
        double time = 0.0;
        float pitch = 0.0f;
        float level = 0.0f;
        int slot = 0;
    };
    struct Line {
        int count = 0;
        int misses = 0;
        bool followed = false;
        uint32_t name = 0;
        double due = 0.0;
        float period = 0.0f;
        float score = 0.0f;
        float error = 0.0f;
        Figure figure;
        std::array<uint32_t, kMemory> steps{};  // newest first
        void push(uint32_t id) {
            std::copy_backward(steps.begin(), steps.end() - 1, steps.end());
            steps[0] = id;
            count++;
        }
    };

    static constexpr size_t at(int i) { return static_cast<size_t>(i); }
    static float ramp(float x, float from, float to) { return clamp01((x - from) / (to - from)); }
    const Event& event(uint32_t id) const { return events_[id % kEvents]; }
    bool known(uint32_t id) const { return id != 0 && nextEvent_ - id < kEvents; }
    static float reach(const Line& l, float slack) { return std::max(slack, 0.28f * l.period); }

    // Note starts become events. A pitch settles for a moment after the start.
    void hear(In in) {
        for (size_t s = 0; s < notes::kSlots; s++) {
            const float pitch = in[kPitch][s];
            if (in[kStart][s] > 0.0f && pitch > 0.0f && !on(in[kFlow][flow::kSilent])) {
                slotEvent_[s] = nextEvent_;
                events_[nextEvent_ % kEvents] = {now_, pitch, in[kLevel][s], static_cast<int>(s)};
                nextEvent_++;
            } else if (known(slotEvent_[s])) {
                Event& e = events_[slotEvent_[s] % kEvents];
                if (pitch <= 0.0f) slotEvent_[s] = 0;
                else if (now_ - e.time < 0.04) e.pitch = pitch, e.level = std::max(e.level, in[kLevel][s]);
            }
        }
    }

    // A new note goes on with every line that was due now, and opens one with each note just before it.
    void extend(uint32_t id, float slack) {
        const Event& e = event(id);
        for (size_t i = 0; i < lines_.size(); i++) {
            Line& l = lines_[i];
            if (l.count == 0 || l.steps[0] == id) continue;
            const float off = static_cast<float>(now_ - l.due);
            const float most = reach(l, slack);
            if (std::fabs(off) > most) continue;
            Line n = l;
            l.followed = true;
            n.followed = false;
            // The due time and the period follow what is played, less the longer the line is (a line fitted to its steps).
            const float k = static_cast<float>(std::min(l.count, 8));
            const float pull = 2.0f * (2.0f * k - 1.0f) / (k * (k + 1.0f));
            const float bend = 6.0f / (k * (k + 1.0f));
            n.period = std::clamp(l.period + std::min(0.5f, bend) * off, fastest_, slowest_);
            n.due = l.due + std::min(0.7f, pull) * off + n.period;
            const float wrong = off / most;
            n.error += (wrong * wrong - n.error) * 0.15f;
            float worth = 0.6f * (1.0f - wrong * wrong);
            float back = 0.0f;
            for (int j = 1; j < std::min(l.count, 13); j++) {
                if (!known(l.steps[at(j)])) continue;
                const float d = std::fabs(event(l.steps[at(j)]).pitch - e.pitch);
                back = std::max(back, d < 0.6f ? 1.0f : std::fabs(d - 12.0f) < 0.6f ? 0.4f : 0.0f);
            }
            worth += back;
            if (known(l.steps[0])) {
                const float leap = std::fabs(event(l.steps[0]).pitch - e.pitch);
                worth += leap < 0.6f ? -0.5f : leap < 2.5f ? 0.0f : leap < 12.6f ? 0.3f : leap < 16.6f ? 0.0f : -0.8f;
            }
            n.score = l.score * kForget + worth;
            n.misses = 0;
            n.push(id);
            if (n.count >= minSteps_) n.figure = judge(n);
            keep(n);
        }
        for (uint32_t back = 1; back <= 10 && known(id - back); back++) {
            const Event& from = event(id - back);
            const float gap = static_cast<float>(now_ - from.time);
            if (gap > slowest_) break;
            const float leap = std::fabs(from.pitch - e.pitch);
            if (gap < fastest_ || leap < 0.6f || leap > 16.6f) continue;
            Line n;
            n.count = 2;
            n.steps[0] = id;
            n.steps[1] = id - back;
            n.period = gap;
            n.due = now_ + gap;
            n.name = ++names_;
            keep(n);
        }
    }

    // Two lines on the same last note and at the same speed are one: the better stays.
    void keep(const Line& n) {
        Line* room = nullptr;
        for (Line& l : lines_) {
            if (l.count > 0 && l.steps[0] == n.steps[0] && std::fabs(l.period - n.period) < 0.08f * n.period) {
                if (rank(n) > rank(l)) l = n;
                return;
            }
            if (!room || rank(l) < rank(*room)) room = &l;
        }
        if (rank(n) > rank(*room)) *room = n;
    }
    float rank(const Line& l) const {
        if (l.count == 0) return -1e9f;
        return l.score + 6.0f * l.figure.quality - (l.followed ? 1.5f : 0.0f);
    }

    Figure judge(const Line& l) const {
        std::array<float, kMemory> p;       // newest first, 0 where a step was missed
        std::array<float, kMemory> played;  // the same without the gaps
        const int n = std::min(l.count, kMemory);
        int m = 0;
        int missed = 0;
        for (int i = 0; i < n; i++) {
            const uint32_t id = l.steps[at(i)];
            p[at(i)] = known(id) ? event(id).pitch : 0.0f;
            if (known(id)) played[at(m++)] = event(id).pitch;
            else if (i < 12) missed++;
        }
        Figure f;
        f.missing = static_cast<float>(missed) / static_cast<float>(std::min(n, 12));
        f.error = l.error;
        if (m < 4) return f;
        // How many of the last steps are notes it played before.
        const int recent = std::min(m, 8);
        int again = 0;
        for (int i = 0; i < recent; i++) {
            for (int j = i + 2; j < m; j++) {
                if (std::fabs(played[at(i)] - played[at(j)]) < 0.6f) {
                    again++;
                    break;
                }
            }
        }
        f.reuse = static_cast<float>(again) / static_cast<float>(recent);
        // The length after which the figure's moves come back, and how well they do.
        for (int length = 3; length <= std::min(12, n - 3); length++) {
            int same = 0, all = 0;
            for (int i = 0; i + 1 + length < n; i++) {
                const float a = p[at(i)], b = p[at(i + 1)], c = p[at(i + length)], d = p[at(i + length + 1)];
                if (a <= 0 || b <= 0 || c <= 0 || d <= 0) continue;
                all++;
                const float x = a - b, y = c - d;
                if (std::fabs(x - y) < 1.6f && x * y > 0.0f) same++;
            }
            const float share = static_cast<float>(same) / (static_cast<float>(all) + 1.0f);
            if (share > f.repeat + 0.08f) {
                f.repeat = share;
                f.length = length;
            }
        }
        // Leaps, and steps that stay on the same note.
        int leaps = 0, moves = std::min(m - 1, 11);
        for (int i = 0; i < moves; i++) leaps += std::fabs(played[at(i)] - played[at(i + 1)]) > 2.5f;
        for (int i = 0; i < moves; i++) f.same += std::fabs(played[at(i)] - played[at(i + 1)]) < 0.6f ? 1.0f / static_cast<float>(moves) : 0.0f;
        f.leaps = static_cast<float>(leaps) / static_cast<float>(moves);
        // The different notes it goes through, low to high.
        std::array<float, kMemory> set = played;
        const int in = std::min(m, f.length > 0 ? std::max(f.length, 6) : 8);
        std::sort(set.begin(), set.begin() + in);
        int wide = 0;
        f.size = 1;
        f.low = set[0];
        f.high = set[at(in - 1)];
        for (int i = 1; i < in; i++) {
            const float gap = set[at(i)] - set[at(i - 1)];
            if (gap < 0.6f) continue;
            f.size++;
            wide += gap > 2.5f;
        }
        f.gaps = f.size > 1 ? static_cast<float>(wide) / static_cast<float>(f.size - 1) : 0.0f;
        // An octave of the same note may be its overtone: counted once.
        std::array<bool, 12> classes{};
        for (int i = 0; i < in; i++) classes[static_cast<size_t>(static_cast<int>(std::lround(set[at(i)])) % 12)] = true;
        f.classes = static_cast<int>(std::count(classes.begin(), classes.end(), true));
        // Notes that came back: each different one heard at least twice.
        std::array<float, kMemory> all = played;
        std::sort(all.begin(), all.begin() + m);
        for (int i = 0, run = 1; i < m; i++, run++) {
            const bool ends = i + 1 == m || all[at(i + 1)] - all[at(i)] > 0.6f;
            if (!ends) continue;
            if (run >= 2) f.back++;
            run = 0;
        }
        // A line can pick its way through a chord, a scale or a melody and look like an arp: then other notes start in its
        // own register that it does not go through. Asked of the last few steps too, so what follows an arp is told soon.
        f.rivals = std::max(rivals(l, std::min(n, 12), f), rivals(l, std::min(n, 5), f));
        f.quality = ramp(f.leaps, 0.4f, 0.65f) * ramp(f.gaps, 0.3f, 0.6f) * (f.classes >= 3 && f.size <= 10 ? 1.0f - ramp(static_cast<float>(f.classes), 4.5f, 6.5f) : 0.0f) *
                    std::max(ramp(f.reuse, 0.2f, 0.6f), ramp(f.repeat, 0.3f, 0.7f)) * (1.0f - ramp(f.rivals, 0.5f, 1.1f)) * ramp(static_cast<float>(f.back), 1.5f, 3.0f) *
                    (1.0f - ramp(f.same, 0.25f, 0.5f)) * (1.0f - ramp(f.missing, 0.2f, 0.5f)) * (1.0f - ramp(f.error, 0.43f * kLoose, kLoose));
        // Which way it goes, and where in the figure it is.
        int ups = 0, downs = 0, turns = 0;
        float last = 0.0f, first = 0.0f;
        const int span = std::min(m - 1, f.length > 0 ? f.length : 6);
        for (int i = 0; i < span; i++) {
            const float move = played[at(i)] - played[at(i + 1)];
            if (std::fabs(move) < 0.6f) continue;
            move > 0 ? ups++ : downs++;
            if (first == 0.0f) first = move;
            if (last != 0.0f && last * move < 0.0f) turns++;
            last = move;
        }
        if (first * last < 0.0f) turns++;
        if (turns <= 2) f.direction = ups >= 2 * downs ? 1 : downs >= 2 * ups ? -1 : first > 0.0f ? 1 : -1;
        if (f.length > 0) {
            int lowest = 0;
            for (int i = 0; i < std::min(f.length, m); i++) if (played[at(i)] < played[at(lowest)] - 0.3f) lowest = i;
            f.place = static_cast<float>(lowest) / static_cast<float>(f.length);
        }
        return f;
    }

    // How many other notes started in the figure's register over its last steps, for each of them.
    float rivals(const Line& l, int seen, const Figure& f) const {
        int steps = 0;
        uint32_t oldest = 0;
        for (int i = 0; i < seen; i++) {
            if (known(l.steps[at(i)])) oldest = l.steps[at(i)], steps++;
        }
        if (steps < 2) return 0.0f;
        int others = 0;
        for (uint32_t id = oldest; id != nextEvent_; id++) {
            const Event& e = event(id);
            if (e.pitch < f.low - 1.5f || e.pitch > f.high + 1.5f) continue;
            // Its own step, the same note struck again at once, or that step's overtone.
            bool own = false;
            for (int j = 0; j < seen && !own; j++) {
                const uint32_t w = l.steps[at(j)];
                if (!known(w)) continue;
                const double apart = std::fabs(event(w).time - e.time);
                const float over = std::fabs(e.pitch - event(w).pitch);
                own = w == id || (apart < 0.9 * l.period && over < 0.6f) || (apart < 0.05 && std::fabs(over - 12.0f) < 0.6f);
            }
            others += !own;
        }
        return static_cast<float>(others) / static_cast<float>(steps - 1);
    }

    void follow(float dt, uint32_t before) {
        State& s = state_;
        const Line* best = nullptr;
        for (const Line& l : lines_) {
            if (l.count < minSteps_ || l.followed) continue;
            if (!best || l.figure.quality + (l.name == s.name ? 0.1f : 0.0f) > best->figure.quality + (best->name == s.name ? 0.1f : 0.0f)) best = &l;
        }
        s.step = 0.0f;
        s.sinceStep += dt;
        const float q = best ? best->figure.quality : 0.0f;
        if (q >= (s.on ? stays_ : is_)) {
            s.weak = 0.0f;
            s.on = true;
            s.name = best->name;
            s.figure = best->figure;
            s.rate = 1.0f / best->period;
            const uint32_t id = best->steps[0];
            if (id >= before && known(id) && s.sinceStep > 0.5f * best->period) {
                s.step = std::max(0.05f, event(id).level);
                s.sinceStep = 0.0f;
                s.height = s.figure.high > s.figure.low ? clamp01((event(id).pitch - s.figure.low) / (s.figure.high - s.figure.low)) : 0.0f;
            }
        } else if (s.on) {
            s.weak += dt;
            if (s.weak > std::max(0.12f, 2.6f / s.rate)) s.on = false, s.name = 0;
        }
        s.active = ops::lag(s.active, s.on ? 1.0f : 0.0f, 0.03f, 0.15f, dt);
    }

    void write(Out out) const {
        const State& s = state_;
        out[kActive][0] = s.active;
        out[kStep][0] = s.step;
        out[kPlace][0] = s.figure.place;
        out[kHeight][0] = s.height;
        out[kDirection][0] = static_cast<float>(s.figure.direction);
        out[kRate][0] = s.on ? s.rate : 0.0f;
        out[kSize][0] = s.on ? static_cast<float>(s.figure.size) : 0.0f;
        out[kSpan][0] = s.on ? s.figure.high - s.figure.low : 0.0f;
        out[kSure][0] = s.on ? s.figure.quality : 0.0f;
    }

    struct State {
        bool on = false;
        uint32_t name = 0;
        float active = 0.0f, step = 0.0f, sinceStep = 1.0f, height = 0.0f, rate = 0.0f, weak = 0.0f;
        Figure figure;
    };

    double now_ = 0.0;
    uint32_t nextEvent_ = 1;
    uint32_t names_ = 0;
    int minSteps_ = 6;
    float fastest_ = 0.055f;
    float slowest_ = 0.36f;
    float is_ = 0.7f;
    float stays_ = 0.45f;
    std::array<Event, kEvents> events_{};
    std::array<uint32_t, notes::kSlots> slotEvent_{};
    std::array<Line, kLines> lines_{};
    State state_;
};

inline constexpr net::SettingInfo kArpSettings[] = {
    net::whole("minSteps", 6, 4, 16), net::number("fastest", 0.055f, 0.03f, 0.3f, "s"), net::number("slowest", 0.36f, 0.1f, 1.5f, "s"),
    net::number("sureFrom", 0.7f, 0.1f, 1.0f), net::number("sureUntil", 0.45f, 0.05f, 1.0f)};
inline const char* arpWrong(std::span<const float> s) {
    if (s[Arp::kSlowest] <= s[Arp::kFastest]) return "slowest must be more seconds than fastest";
    return s[Arp::kStays] <= s[Arp::kIs] ? nullptr : "sureUntil must not be above sureFrom";
}
inline constexpr net::OperatorType kArpType{
    "arp", Arp::kInputs, Arp::kInputs, "pitch|level|start|age|held|flow", "active|step|place|height|direction|rate|size|span|sure", kArpSettings, net::make<Arp>, nullptr, arpWrong};

}  // namespace geode::sound::ops
