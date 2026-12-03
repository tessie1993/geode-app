#pragma once

#include <algorithm>
#include <cmath>

#include "sound/SoundFrame.h"
#include "viz/director/DirectorTuning.hpp"
#include "viz/modulation/BeatGrid.hpp"

// When an automatic change lands (owner: "change on the music"). Auto's new style, a director moment's style or
// a timer tick is asked for at once, so the next style stages while the old one draws; it comes on screen on
// a mark of Rhythm's grid:
//
//   a drop          the next beat (or this one, a quarter beat late at most)
//   a look          the next bar line; the phrase's first bar when it is near (Tune::PhraseNearBars)
//   a timer tick    the phrase's first bar when it comes within the wait, else its fifth, else the next bar line
//
// Never longer than the wait (Tune::ChangeWaitSeconds, held to one phrase). A style not whole at its mark waits for
// the next bar line, or the next beat when the bar is past the wait, rather than land between them. With no tempo
// heard (bpm 0, or the beat not trusted) a change lands as soon as its style is whole, as it always has.
//
// A director moment's change reaches the renderer after the shell's round trip (its poll, the main thread, JNI, the
// next frame): one whose moment fell on its mark lands at once while it is within the moment's grace
// (momentGrace), as if asked on that mark.
//
// Live only: an export never gates (it replays the switches it is given, and Auto's live changes are not recorded
// for one). A pure function of the frames and their steps, with no clock of its own: the same music lands on the
// same frame. Host-tested in core/tests/change_gate_test.cpp.
namespace geode::viz::change_gate {

// The beat is trusted as the director trusts it for its bar (Director::step).
inline constexpr float kTrustedBeat = 0.3f;
// A mark is still on for this share of a beat after it: a change landing then lands on it.
inline constexpr float kLateBeats = 0.25f;
inline constexpr float kSlackSeconds = 1e-3f;
// Auto's change this soon after the director asked for a new style is that moment's (the shell picks within frames).
inline constexpr float kMomentSeconds = 2.0f;
// How late after its moment a moment's change may still land on the moment's own mark: the shell's round trip, held
// to half a beat (a cut later than that reads as off the beat), never under the plain late window.
inline constexpr float kMomentLateSeconds = 0.3f;

enum class Kind { Look, Drop, Timer };
enum class Mark { Now, Beat, Bar, HalfPhrase, Phrase };

struct Rules {
    float waitSeconds = 8.0f;
    float nearBars = 2.0f;
};

inline Rules rulesOf(const director::Tuning& t) {
    return {t[director::Tune::ChangeWaitSeconds], t[director::Tune::PhraseNearBars]};
}

// Rhythm's grid as one frame shows it.
struct Grid {
    bool known = false;
    float beatSeconds = 0.0f;
    int meter = 4;
    int beatInBar = 0;
    int barInPhrase = 0;
    float beatPhase = 0.0f;
    bool beat = false;
    bool downbeat = false;
    bool phrase = false;

    float barSeconds() const { return beatSeconds * static_cast<float>(meter); }
    float phraseSeconds() const { return barSeconds() * static_cast<float>(beat_grid::kBarsInPhrase); }

    static float spanBeats(Mark m, int meter) {
        switch (m) {
            case Mark::Beat: return 1.0f;
            case Mark::Bar: return static_cast<float>(meter);
            case Mark::HalfPhrase: return static_cast<float>(meter * beat_grid::kBarsInPhrase / 2);
            case Mark::Phrase: return static_cast<float>(meter * beat_grid::kBarsInPhrase);
            case Mark::Now: break;
        }
        return 0.0f;
    }
    // Beats since the mark's last one.
    float beatsSince(Mark m) const {
        const float inBar = static_cast<float>(beatInBar) + beatPhase;
        switch (m) {
            case Mark::Beat: return beatPhase;
            case Mark::Bar: return inBar;
            case Mark::HalfPhrase: return static_cast<float>((barInPhrase % (beat_grid::kBarsInPhrase / 2)) * meter) + inBar;
            case Mark::Phrase: return static_cast<float>(barInPhrase * meter) + inBar;
            case Mark::Now: break;
        }
        return 0.0f;
    }
    float secondsTo(Mark m) const { return (spanBeats(m, meter) - beatsSince(m)) * beatSeconds; }
    // Rhythm's own trigger for the mark on this frame.
    bool fired(Mark m) const {
        switch (m) {
            case Mark::Beat: return beat || downbeat;
            case Mark::Bar: return downbeat;
            case Mark::HalfPhrase: return phrase || (downbeat && barInPhrase % (beat_grid::kBarsInPhrase / 2) == 0);
            case Mark::Phrase: return phrase;
            case Mark::Now: return true;
        }
        return false;
    }
    bool on(Mark m) const { return m == Mark::Now || fired(m) || beatsSince(m) <= kLateBeats; }
};

inline float clean01(float v) { return std::isfinite(v) ? std::clamp(v, 0.0f, 1.0f) : 0.0f; }

// The grid of `f`. `meter` is the caller's held metre (beat_grid::meterOf), moved on here.
inline Grid gridOf(const GeodeSoundFrame& f, int& meter) {
    Grid g;
    const float bpm = std::isfinite(f.bpm) ? f.bpm : 0.0f;
    g.known = bpm > 0.0f && std::isfinite(f.beatConf) && f.beatConf > kTrustedBeat;
    if (!g.known) return g;
    const float beatPhase = clean01(f.beatPhase);
    const float barPhase = clean01(f.barPhase);
    meter = beat_grid::meterOf(barPhase, beatPhase, meter);
    const int bars = beat_grid::kBarsInPhrase;
    g.meter = meter;
    g.beatSeconds = 60.0f / bpm;
    // Whole beats from the bar's phase and whole bars from the phrase's, the part beat from the beat's, as the
    // beat-grid sources count them (Reactions' grid).
    g.beatPhase = beatPhase >= 1.0f ? 0.0f : beatPhase;
    const int inBar = static_cast<int>(std::lround(barPhase * static_cast<float>(meter) - g.beatPhase));
    g.beatInBar = ((inBar % meter) + meter) % meter;
    const float barPart = (static_cast<float>(g.beatInBar) + g.beatPhase) / static_cast<float>(meter);
    const int inPhrase = static_cast<int>(std::lround(clean01(f.phrasePhase) * static_cast<float>(bars) - barPart));
    g.barInPhrase = ((inPhrase % bars) + bars) % bars;
    g.beat = f.beat > 0.0f;
    g.downbeat = f.downbeat > 0.0f;
    g.phrase = f.phrase > 0.0f;
    return g;
}

// The longest a change on this grid waits: the rules' wait, held to one phrase.
inline float waitFor(const Grid& g, const Rules& r) {
    return g.known ? std::max(0.0f, std::min(r.waitSeconds, g.phraseSeconds())) : 0.0f;
}

// Whether a look decided on this frame should wait for the phrase's first bar: it is not on it, and it comes within
// the rules' near bars and the wait.
inline bool waitsForPhrase(const Grid& g, const Rules& r) {
    if (!g.known || r.nearBars <= 0.0f || g.on(Mark::Phrase)) return false;
    const float near = std::min(r.nearBars * g.barSeconds(), waitFor(g, r));
    return g.secondsTo(Mark::Phrase) <= near + kSlackSeconds;
}

// The moment's grace on this grid.
inline float momentGrace(const Grid& g) {
    return std::max(kLateBeats * g.beatSeconds, std::min(kMomentLateSeconds, 0.5f * g.beatSeconds));
}

class Gate {
public:
    // An automatic change was asked for on this frame's grid.
    // `sinceMoment`: for a moment's change, seconds since the moment that fell on this kind's mark; -1 for none.
    void request(Kind kind, const Grid& g, const Rules& r, float sinceMoment = -1.0f) {
        waiting_ = true;
        kind_ = kind;
        waited_ = 0.0f;
        onMark_ = false;
        grace_ = sinceMoment >= 0.0f && kind != Kind::Timer && g.known ? momentGrace(g) - sinceMoment : 0.0f;
        wait_ = waitFor(g, r);
        if (!g.known || wait_ <= 0.0f) {
            mark_ = Mark::Now;
            return;
        }
        switch (kind) {
            case Kind::Drop: mark_ = Mark::Beat; break;
            case Kind::Look: mark_ = waitsForPhrase(g, r) ? Mark::Phrase : Mark::Bar; break;
            case Kind::Timer:
                mark_ = Mark::Bar;
                for (const Mark m : {Mark::Phrase, Mark::HalfPhrase}) {
                    if (g.on(m) || fits(g, m)) {
                        mark_ = m;
                        break;
                    }
                }
                break;
        }
    }

    void clear() { waiting_ = false; }
    bool waiting() const { return waiting_; }
    Kind kind() const { return kind_; }
    Mark mark() const { return mark_; }
    float waited() const { return waited_; }
    float wait() const { return wait_; }

    // Whether the change lands on this frame. `ready`: its style was whole before this frame, so the frame it
    // lands on builds nothing. Not waiting: as soon as it is ready. The caller clears the gate once it lands.
    bool step(const Grid& g, float dt, bool ready) {
        if (!waiting_) return ready;
        waited_ += std::isfinite(dt) && dt > 0.0f ? dt : 0.0f;
        if (mark_ == Mark::Now || !g.known || waited_ >= wait_ - kSlackSeconds) return ready;
        if (grace_ > 0.0f) {
            if (ready) return true;
            grace_ -= std::isfinite(dt) && dt > 0.0f ? dt : 0.0f;
            if (grace_ <= 0.0f) onMark_ = true;
        }
        if (g.on(mark_)) {
            if (ready) return true;
            onMark_ = true;
            return false;
        }
        if (onMark_) {
            // Not whole at its mark: the next bar line, or the next beat when the bar is past the wait.
            onMark_ = false;
            if (mark_ != Mark::Beat) mark_ = Mark::Bar;
        }
        // A mark the grid moved past the wait (a re-snapped phrase, a slower tempo): the next one down that fits.
        while (mark_ != Mark::Beat && !fits(g, mark_)) mark_ = static_cast<Mark>(static_cast<int>(mark_) - 1);
        return false;
    }

private:
    bool fits(const Grid& g, Mark m) const { return waited_ + g.secondsTo(m) <= wait_ + kSlackSeconds; }

    bool waiting_ = false;
    Kind kind_ = Kind::Look;
    Mark mark_ = Mark::Now;
    float waited_ = 0.0f;
    float wait_ = 0.0f;
    bool onMark_ = false;
    float grace_ = 0.0f;
};

}  // namespace geode::viz::change_gate
