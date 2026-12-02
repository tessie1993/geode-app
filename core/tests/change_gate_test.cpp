// Host test of when an automatic change lands (viz/director/ChangeGate) on Rhythm's grid as frames show it: a look on
// the next bar line, or the phrase's first bar when it is near; a timer tick on the phrase (or its fifth bar) within
// the wait; a drop on the beat; with no tempo at once; never past the wait; a style not whole at its mark on the next
// bar line rather than between; the same landing for the same music at any frame rate. In 4/4 and 3/4.
#include <cmath>
#include <cstdio>
#include <string>

#include "viz/director/ChangeGate.hpp"

namespace cg = geode::viz::change_gate;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL %s\n", what.c_str());
        ++failures;
    }
}

// A steady beat grid as Rhythm reports it: the phases, and the beat, downbeat and phrase triggers on the frame that
// crosses them. Time 0 is a phrase's first downbeat.
struct Music {
    float bpm = 0.0f;
    int meter = 4;
    float conf = 0.8f;

    float beat() const { return 60.0f / bpm; }
    float bar() const { return beat() * static_cast<float>(meter); }
    // The time of beat `b` of bar `bar` (bars counted from 0, the phrase's first).
    float at(int barIndex, float beats) const { return (static_cast<float>(barIndex * meter) + beats) * beat(); }

    GeodeSoundFrame frame(float t, float dt) const {
        GeodeSoundFrame f{};
        f.bpm = bpm;
        f.beatConf = conf;
        if (bpm <= 0.0f) return f;
        const double beats = static_cast<double>(t) / beat();
        const double before = static_cast<double>(t - dt) / beat();
        const long index = static_cast<long>(std::floor(beats));
        const float phase = static_cast<float>(beats - static_cast<double>(index));
        const long inBar = index % meter;
        const long barIndex = index / meter;
        const long inPhrase = barIndex % 8;
        f.beatPhase = phase;
        f.barPhase = (static_cast<float>(inBar) + phase) / static_cast<float>(meter);
        f.phrasePhase = (static_cast<float>(inPhrase) + f.barPhase) / 8.0f;
        const bool crossed = t >= 0.0f && std::floor(before) < std::floor(beats);
        f.beat = crossed ? 1.0f : 0.0f;
        f.downbeat = crossed && inBar == 0 ? 1.0f : 0.0f;
        f.phrase = f.downbeat > 0.0f && inPhrase == 0 ? 1.0f : 0.0f;
        return f;
    }
};

struct Landing {
    bool landed = false;
    int frame = -1;
    float t = 0.0f;
    float waited = 0.0f;
    cg::Grid grid;
    cg::Mark mark = cg::Mark::Now;
};

// Plays `music` from time 0 at `fps`; asks for a change of `kind` at `askAt` whose style is whole from `readyAt` on
// (whole before a frame: readyAt earlier than the frame's time).
Landing play(const Music& music, cg::Kind kind, float askAt, float readyAt, float fps = 60.0f, cg::Rules rules = {}) {
    cg::Gate gate;
    int meter = 4;
    const float dt = 1.0f / fps;
    bool asked = false;
    float askedAt = 0.0f;
    Landing out;
    for (int i = 0; i < static_cast<int>(60.0f * fps); ++i) {
        const float t = static_cast<float>(i) * dt;
        const cg::Grid g = cg::gridOf(music.frame(t, dt), meter);
        if (!asked && t >= askAt) {
            gate.request(kind, g, rules);
            out.mark = gate.mark();
            asked = true;
            askedAt = t;
        }
        if (!asked) continue;
        if (gate.step(g, dt, readyAt < t)) {
            out.landed = true;
            out.frame = i;
            out.t = t;
            out.waited = t - askedAt;
            out.grid = g;
            return out;
        }
    }
    return out;
}

bool onBar(const Landing& l) { return l.landed && l.grid.beatsSince(cg::Mark::Bar) <= cg::kLateBeats; }
bool onPhrase(const Landing& l) { return l.landed && l.grid.beatsSince(cg::Mark::Phrase) <= cg::kLateBeats; }
bool onBeat(const Landing& l) { return l.landed && l.grid.beatsSince(cg::Mark::Beat) <= cg::kLateBeats; }

const Music k128{128.0f, 4};
const Music k128Waltz{128.0f, 3};
const Music kSlow{77.0f, 4};

void testLookLandsOnTheNextBar() {
    const float ask = k128.at(2, 1.5f);
    const Landing l = play(k128, cg::Kind::Look, ask, 0.0f);
    check(onBar(l), "a look asked mid-bar lands on a bar line");
    check(l.grid.barInPhrase == 3, "the next one");
    check(l.waited > 0.0f && l.waited <= k128.bar(), "within a bar of the ask");
    const Landing late = play(k128, cg::Kind::Look, k128.at(3, 0.1f), 0.0f);
    check(late.landed && late.waited == 0.0f && late.grid.barInPhrase == 3, "asked just after a downbeat, on it");
}

void testLookWaitsForANearPhrase() {
    const Landing near = play(k128, cg::Kind::Look, k128.at(6, 1.5f), 0.0f);
    check(near.mark == cg::Mark::Phrase && onPhrase(near) && near.grid.barInPhrase == 0, "two bars from the phrase, a look waits for its first bar");
    check(near.waited <= 2.0f * k128.bar(), "no more than those bars");
    const Landing far = play(k128, cg::Kind::Look, k128.at(5, 1.5f), 0.0f);
    check(far.mark == cg::Mark::Bar && onBar(far) && far.grid.barInPhrase == 6, "further off, the next bar line");
    cg::Rules none;
    none.nearBars = 0.0f;
    const Landing never = play(k128, cg::Kind::Look, k128.at(6, 1.5f), 0.0f, 60.0f, none);
    check(onBar(never) && never.grid.barInPhrase == 7, "with no near bars set, the next bar line");
}

void testTimerSnapsToThePhrase() {
    const Landing near = play(k128, cg::Kind::Timer, k128.at(5, 1.5f), 0.0f);
    check(onPhrase(near) && near.grid.barInPhrase == 0, "a tick within the wait of the phrase lands on its first bar");
    const Landing half = play(k128, cg::Kind::Timer, k128.at(0, 1.5f), 0.0f);
    check(onBar(half) && half.grid.barInPhrase == 4, "a tick early in the phrase lands on its fifth bar");
    check(half.waited <= 8.0f, "within the wait");
    const Landing slow = play(kSlow, cg::Kind::Timer, kSlow.at(0, 1.5f), 0.0f);
    check(onBar(slow) && slow.grid.barInPhrase == 1 && slow.waited <= 8.0f, "a slow song's phrase past the wait: the next bar line");
    for (int bar = 0; bar < 8; ++bar) {
        for (const float beat : {0.5f, 1.7f, 3.3f}) {
            const Landing l = play(k128, cg::Kind::Timer, k128.at(bar, beat), 0.0f);
            check(onBar(l) && l.waited <= 8.0f + 1e-3f, "a tick never lands mid-bar, and within the wait");
        }
    }
}

void testThreeFour() {
    const Landing look = play(k128Waltz, cg::Kind::Look, k128Waltz.at(2, 1.5f), 0.0f);
    check(look.grid.meter == 3, "three beats a bar heard");
    check(onBar(look) && look.grid.barInPhrase == 3 && look.grid.beatInBar == 0, "a look lands on the next bar line in 3/4");
    const Landing near = play(k128Waltz, cg::Kind::Look, k128Waltz.at(6, 1.0f), 0.0f);
    check(onPhrase(near) && near.grid.barInPhrase == 0, "and waits for a near phrase");
    const Landing half = play(k128Waltz, cg::Kind::Timer, k128Waltz.at(1, 1.0f), 0.0f);
    check(onBar(half) && half.grid.barInPhrase == 4, "a tick early in a 3/4 phrase lands on its fifth bar");
    const Landing phrase = play(k128Waltz, cg::Kind::Timer, k128Waltz.at(3, 1.0f), 0.0f);
    check(onPhrase(phrase) && phrase.waited <= 8.0f, "a tick later in it, on the phrase within the wait");
    const Landing drop = play(k128Waltz, cg::Kind::Drop, k128Waltz.at(2, 1.4f), 0.0f);
    check(onBeat(drop) && drop.waited <= k128Waltz.beat(), "a drop cuts on the beat in 3/4");
}

void testDropCutsOnTheBeat() {
    const Landing l = play(k128, cg::Kind::Drop, k128.at(2, 1.4f), 0.0f);
    check(onBeat(l), "a drop lands on a beat");
    check(l.waited <= k128.beat(), "within one beat");
    const Landing now = play(k128, cg::Kind::Drop, k128.at(2, 1.1f), 0.0f);
    check(now.landed && now.waited == 0.0f, "asked just after a beat, at once");
    const Landing compiling = play(k128, cg::Kind::Drop, k128.at(2, 1.1f), k128.at(2, 1.5f));
    check(onBeat(compiling) && compiling.grid.beatInBar == 2, "a drop's style whole only mid-beat lands on the next beat");
}

void testNoTempoLandsAtOnce() {
    const Music none{0.0f, 4};
    for (const cg::Kind kind : {cg::Kind::Look, cg::Kind::Timer, cg::Kind::Drop}) {
        const Landing l = play(none, kind, 3.0f, 0.0f);
        check(l.landed && l.waited == 0.0f, "no tempo: the change lands at once");
        const Landing later = play(none, kind, 3.0f, 3.5f);
        check(later.landed && later.t > 3.5f && later.t <= 3.5f + 1.0f / 60.0f + 1e-4f, "and as soon as its style is whole");
    }
    Music unsure = k128;
    unsure.conf = 0.1f;
    const Landing l = play(unsure, cg::Kind::Timer, unsure.at(2, 1.5f), 0.0f);
    check(l.landed && l.waited == 0.0f, "a beat the tracker does not trust: at once");
}

void testWaitIsCapped() {
    const float ask = kSlow.at(0, 1.5f);
    const Landing onTime = play(kSlow, cg::Kind::Timer, ask, ask + 4.0f);
    check(onBar(onTime) && onTime.waited <= 8.0f, "a style whole within the wait lands on a bar line within it");
    const Landing beat = play(kSlow, cg::Kind::Timer, ask, ask + 6.0f);
    check(onBeat(beat) && !onBar(beat) && beat.waited <= 8.0f, "one whole past the last bar line inside the wait lands on a beat");
    const Landing late = play(kSlow, cg::Kind::Timer, ask, ask + 7.95f);
    check(late.landed && late.waited <= 8.0f + 1.0f / 60.0f + 1e-4f, "one whole after its last mark lands at the wait");
    const Landing slower = play(kSlow, cg::Kind::Look, ask, ask + 20.0f);
    check(slower.landed && slower.t > ask + 20.0f && slower.t <= ask + 20.0f + 1.0f / 60.0f + 1e-4f,
          "one whole only past the wait lands as soon as it is whole");
    cg::Rules off;
    off.waitSeconds = 0.0f;
    const Landing now = play(k128, cg::Kind::Timer, k128.at(2, 1.5f), 0.0f, 60.0f, off);
    check(now.landed && now.waited == 0.0f, "a wait of 0: at once");
    // A phrase shorter than the wait holds it: 24 beats of a quick waltz.
    const Music quick{186.0f, 3};
    cg::Gate gate;
    int meter = 3;
    gate.request(cg::Kind::Timer, cg::gridOf(quick.frame(quick.at(1, 0.5f), 1.0f / 60.0f), meter), {});
    check(gate.wait() < 8.0f && std::fabs(gate.wait() - 24.0f * quick.beat()) < 1e-3f, "the wait is one phrase at most");
}

void testMissedMarkWaitsForTheNextBar() {
    const float ask = k128.at(2, 1.5f);
    const Landing l = play(k128, cg::Kind::Look, ask, k128.at(3, 0.5f));
    check(onBar(l) && l.grid.barInPhrase == 4, "a style not whole at its bar line lands on the next, not between");
    const Landing phrase = play(k128, cg::Kind::Look, k128.at(6, 1.5f), k128.at(0, 0.5f) + 8.0f * k128.bar());
    check(onBar(phrase) && phrase.grid.barInPhrase == 1, "one that missed its phrase lands on the bar after");
}

void testSameMusicSameLanding() {
    const float ask = k128.at(5, 2.2f);
    const Landing a = play(k128, cg::Kind::Look, ask, 0.0f);
    const Landing b = play(k128, cg::Kind::Look, ask, 0.0f);
    check(a.frame == b.frame, "the same frames land on the same frame");
    const Landing slow = play(k128, cg::Kind::Look, ask, 0.0f, 30.0f);
    check(onBar(slow) && slow.grid.barInPhrase == a.grid.barInPhrase && std::fabs(slow.t - a.t) <= 1.0f / 30.0f + 1e-4f,
          "and at 30 fps on the same bar line");
}

// A moment's change reaches the renderer after the shell's round trip: one asked `late` seconds after the moment
// (which fell on its mark) lands at once while that is within the moment's grace, as if it had been asked on it.
Landing playMoment(const Music& music, cg::Kind kind, float momentAt, float late, float readyAt) {
    cg::Gate gate;
    int meter = 4;
    const float dt = 1.0f / 60.0f;
    bool asked = false;
    float askedAt = 0.0f;
    Landing out;
    for (int i = 0; i < 60 * 60; ++i) {
        const float t = static_cast<float>(i) * dt;
        const cg::Grid g = cg::gridOf(music.frame(t, dt), meter);
        if (!asked && t >= momentAt + late) {
            gate.request(kind, g, {}, t - momentAt);
            out.mark = gate.mark();
            asked = true;
            askedAt = t;
        }
        if (!asked) continue;
        if (gate.step(g, dt, readyAt < t)) {
            out.landed = true;
            out.frame = i;
            out.t = t;
            out.waited = t - askedAt;
            out.grid = g;
            return out;
        }
    }
    return out;
}

void testMomentOnItsMarkIsOnTime() {
    const float phrase = k128.at(8, 0.0f);
    const Landing look = playMoment(k128, cg::Kind::Look, phrase, 0.15f, 0.0f);
    check(look.landed && look.waited == 0.0f && look.grid.barInPhrase == 0, "a look 150 ms after its phrase downbeat lands at once");
    const Landing drop = playMoment(k128, cg::Kind::Drop, k128.at(2, 0.0f), 0.15f, 0.0f);
    check(drop.landed && drop.waited == 0.0f, "a drop 150 ms after its beat cuts at once");
    const Music fast{174.0f, 4};
    const Landing quick = playMoment(fast, cg::Kind::Drop, fast.at(8, 0.0f), 0.10f, 0.0f);
    check(quick.landed && quick.waited == 0.0f, "and 100 ms late at 174 BPM");
    const Landing stale = playMoment(k128, cg::Kind::Look, phrase, 0.6f, 0.0f);
    check(onBar(stale) && stale.grid.barInPhrase == 1, "a moment long past its grace waits for the next bar line");
    const Landing slow = playMoment(k128, cg::Kind::Drop, k128.at(2, 0.0f), 0.1f, k128.at(2, 0.0f) + 0.4f);
    check(onBeat(slow) && slow.grid.beatInBar == 1, "a style not whole within the grace lands on the next beat");
    const Landing none = play(k128, cg::Kind::Look, phrase + 0.15f, 0.0f);
    check(onBar(none) && none.grid.barInPhrase == 1, "a change from no moment keeps the plain late window");
}

}  // namespace

int main() {
    testMomentOnItsMarkIsOnTime();
    testLookLandsOnTheNextBar();
    testLookWaitsForANearPhrase();
    testTimerSnapsToThePhrase();
    testThreeFour();
    testDropCutsOnTheBeat();
    testNoTempoLandsAtOnce();
    testWaitIsCapped();
    testMissedMarkWaitsForTheNextBar();
    testSameMusicSameLanding();
    if (failures != 0) {
        std::printf("change_gate_test: %d failed\n", failures);
        return 1;
    }
    std::printf("change_gate_test: all passed\n");
    return 0;
}
