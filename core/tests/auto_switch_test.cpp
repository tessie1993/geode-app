// Host test of one renderer's hold on Auto's changes (viz/director/AutoSwitch), driven in the order
// Renderer::renderFrame calls it: the crash quarantine's frame (StyleQuarantine, real, on a temp dir) with the style
// the hold guards, the request heard with what Auto's mark says brought it (transition_choice), the style staged
// over a few frames and armed while it is, the hold's verdict, the switch, the draw, and the params latch with its
// morph. What is pinned:
// - the cause picks the mark: a tick on the phrase (or its fifth bar), a look on the bar, a drop on the beat; a change
//   by hand or with no Auto mark lands on the frame it is whole;
// - the frame Auto's change lands on builds nothing, and until then the old look's params (and a preset's morph) hold;
// - the style held for its mark stays guarded by the quarantine until its first draws (#1442);
// - a failed build, or a style still not whole past the wait, lets the hold go; a pick by hand of the very style that
//   waits lands it, one of another style replaces it;
// - a saved look of the style on screen holds its params to the mark too;
// - a moment's change arriving after the shell's round trip lands on the moment's own mark.
#include <cmath>
#include <cstdio>
#include <filesystem>
#include <set>
#include <string>

#include <unistd.h>

#include "viz/director/AutoSwitch.hpp"
#include "viz/gl/StyleQuarantine.hpp"

namespace cg = geode::viz::change_gate;
namespace tc = geode::viz::transition_choice;
using geode::viz::SceneParams;
using geode::viz::StyleQuarantine;
using geode::viz::auto_switch::Switch;
namespace fs = std::filesystem;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL %s\n", what.c_str());
        ++failures;
    }
}

constexpr float kBpm = 128.0f;
constexpr float kBeat = 60.0f / kBpm;
constexpr float kDt = 1.0f / 60.0f;

GeodeSoundFrame gridAt(float t, float bpm = kBpm, float conf = 0.8f) {
    GeodeSoundFrame f{};
    f.bpm = bpm;
    f.beatConf = conf;
    if (bpm <= 0.0f) return f;
    const float beat = 60.0f / bpm;
    const double beats = static_cast<double>(t) / beat;
    const long index = static_cast<long>(std::floor(beats));
    const float phase = static_cast<float>(beats - static_cast<double>(index));
    const long bar = (index / 4) % 8;
    f.beatPhase = phase;
    f.barPhase = (static_cast<float>(index % 4) + phase) / 4.0f;
    f.phrasePhase = (static_cast<float>(bar) + f.barPhase) / 8.0f;
    const bool crossed = std::floor(static_cast<double>(t - kDt) / beat) < std::floor(beats);
    f.beat = crossed ? 1.0f : 0.0f;
    f.downbeat = crossed && index % 4 == 0 ? 1.0f : 0.0f;
    f.phrase = f.downbeat > 0.0f && bar == 0 ? 1.0f : 0.0f;
    return f;
}

float at(int bar, float beats) { return (static_cast<float>(bar * 4) + beats) * kBeat; }

SceneParams paramsWith(float speed) {
    SceneParams p;
    p.speed = speed;
    return p;
}

// One renderer, as renderFrame steps it.
struct Renderer {
    struct Frame {
        bool switched = false;
        bool built = false;  // a scene's build finished in this frame
        float t = 0.0f;
        cg::Grid grid;
    };

    Switch sw;
    StyleQuarantine* quarantine = nullptr;
    // The shell's side: the style and the params it asks for, what Auto's mark says brought the request.
    std::string asked = "first";
    SceneParams askedParams = paramsWith(1.0f);
    int cause = tc::kNotAuto;
    bool morphAsked = false;
    bool live = true;
    // The renderer's: what it has built, what stages and how many frames it still needs, what draws.
    std::set<std::string> built;
    std::set<std::string> failed;
    std::string staging;
    int buildFrames = 3;
    int stagingLeft = 0;
    std::string active;
    SceneParams drawn;
    bool morphed = false;
    int meter = 4;
    float t = 0.0f;
    float bpm = kBpm;
    uint64_t hands = 0;
    uint64_t handsSeen = 0;

    bool stage(const std::string& id) {
        if (built.count(id) != 0) return true;
        if (failed.count(id) != 0) return false;
        if (staging != id) {
            staging = id;
            stagingLeft = buildFrames;
        }
        if (quarantine != nullptr) quarantine->arm(id);
        if (--stagingLeft > 0) return false;
        built.insert(id);
        staging.clear();
        return true;
    }

    Frame frame(bool moment = false) {
        Frame out;
        out.t = t;
        if (quarantine != nullptr) quarantine->frame(sw.guarding(staging), t);
        const cg::Grid grid = cg::gridOf(gridAt(t, bpm), meter);
        out.grid = grid;
        sw.frame(kDt);
        if (hands != handsSeen) {
            handsSeen = hands;
            sw.handPick();
        }
        const std::string onScreen = active;
        // As Renderer::hearRequest: a new request, or Auto's mark on the style on screen (a mark is read once).
        const bool fresh = !sw.heard(asked);
        if (fresh || (live && asked == onScreen)) {
            const int mark = live ? cause : tc::kNotAuto;
            cause = tc::kNotAuto;
            if (fresh || mark != tc::kNotAuto) sw.hear(asked, mark, onScreen, grid, {});
        }
        const bool wholeBefore = built.count(asked) != 0;
        const bool ready = stage(asked);
        out.built = ready && !wholeBefore;
        const bool lands = sw.lands(grid, kDt, wholeBefore, ready, failed.count(asked) != 0, active.empty());
        if (ready && asked != active && lands) {
            active = asked;
            out.switched = true;
        }
        if (quarantine != nullptr && !active.empty()) quarantine->drew(active);
        drawn = sw.params(askedParams);
        if (morphAsked && !sw.holdsMorph()) {
            morphed = true;
            morphAsked = false;
        }
        sw.drew(drawn);
        if (moment) sw.moment(grid);
        t += kDt;
        return out;
    }

    void until(float when) {
        while (t < when) frame();
    }

    // Plays on until the asked style comes on screen (or `limit` seconds): the frame it did.
    Frame untilSwitched(float limit = 20.0f) {
        const float end = t + limit;
        while (t < end) {
            const Frame f = frame();
            if (f.switched) return f;
        }
        return Frame{};
    }
};

bool onBar(const Renderer::Frame& f) { return f.switched && f.grid.beatsSince(cg::Mark::Bar) <= cg::kLateBeats; }
bool onBeat(const Renderer::Frame& f) { return f.switched && f.grid.beatsSince(cg::Mark::Beat) <= cg::kLateBeats; }

// A renderer with "first" on screen, at `when`.
Renderer started(float when) {
    Renderer r;
    r.until(when);
    check(r.active == "first", "the first style comes on screen");
    return r;
}

void testTheCausePicksTheMark() {
    {
        Renderer r = started(at(1, 1.5f));
        r.asked = "tick";
        r.cause = tc::kTick;
        const auto f = r.untilSwitched();
        check(onBar(f) && f.grid.barInPhrase == 4, "a tick lands on the phrase's fifth bar");
        check(!f.built, "on a frame that builds nothing");
    }
    {
        Renderer r = started(at(1, 1.5f));
        r.asked = "look";
        r.cause = tc::kLook;
        const auto f = r.untilSwitched();
        check(onBar(f) && f.grid.barInPhrase == 2, "a look on the next bar line");
    }
    {
        Renderer r = started(at(1, 1.4f));
        r.asked = "drop";
        r.cause = tc::kDrop;
        const auto f = r.untilSwitched();
        check(onBeat(f) && f.t - at(1, 1.4f) <= 2.0f * kBeat, "a drop on a beat, once its style is whole");
    }
    {
        Renderer r = started(at(1, 1.5f));
        r.asked = "hand";
        const auto f = r.untilSwitched();
        check(f.switched && f.built, "a change by hand lands on the frame its build finishes");
    }
    {
        Renderer r = started(at(1, 1.5f));
        r.live = false;
        r.asked = "export";
        r.cause = tc::kTick;
        const auto f = r.untilSwitched();
        check(f.switched && f.built, "an export never waits");
    }
    {
        Renderer r = started(at(1, 1.5f));
        r.bpm = 0.0f;
        r.asked = "ambient";
        r.cause = tc::kTick;
        const auto f = r.untilSwitched();
        check(f.switched && f.built, "with no tempo Auto's change lands on its build frame, as before");
        check(r.sw.automatic(), "and still fades as Auto's");
    }
}

void testParamsHoldUntilTheChangeLands() {
    Renderer r = started(at(1, 1.5f));
    r.asked = "preset";
    r.askedParams = paramsWith(2.0f);
    r.morphAsked = true;
    r.cause = tc::kTick;
    bool heldEveryFrame = true;
    Renderer::Frame f;
    while (r.t < 20.0f) {
        f = r.frame();
        if (f.switched) break;
        heldEveryFrame = heldEveryFrame && r.drawn.speed == 1.0f && !r.morphed;
    }
    check(heldEveryFrame, "the old look's params and the preset's morph hold until the change lands");
    check(f.switched && r.drawn.speed == 2.0f && r.morphed, "and come in on the frame it does");
}

void testHandPicks() {
    {
        Renderer r = started(at(1, 1.5f));
        r.asked = "auto";
        r.askedParams = paramsWith(2.0f);
        r.cause = tc::kTick;
        r.until(at(2, 1.0f));
        check(r.sw.waiting(), "Auto's change waits");
        r.hands++;
        r.frame();
        r.asked = "mine";
        r.askedParams = paramsWith(3.0f);
        const auto f = r.untilSwitched();
        check(f.switched && f.built && r.active == "mine" && r.drawn.speed == 3.0f, "a style picked by hand replaces it, at once");
    }
    {
        Renderer r = started(at(1, 1.5f));
        r.asked = "auto";
        r.cause = tc::kTick;
        r.until(at(2, 1.0f));
        r.hands++;
        const float picked = r.t;
        const auto f = r.untilSwitched();
        check(f.switched && f.t - picked <= Switch::kHandSettleSeconds + 2.0f * kDt && !onBar(f),
              "a pick by hand of the very style Auto waits for lands it at once");
    }
}

void testItLetsGo() {
    {
        Renderer r = started(at(1, 1.5f));
        r.asked = "broken";
        r.askedParams = paramsWith(2.0f);
        r.failed.insert("broken");
        r.cause = tc::kTick;
        r.frame();
        check(!r.sw.waiting() && r.drawn.speed == 2.0f && r.active == "first", "a failed build lets the hold go: the user's params are drawn");
    }
    {
        Renderer r = started(at(1, 1.5f));
        r.buildFrames = 60 * 12;
        r.asked = "slow";
        r.askedParams = paramsWith(2.0f);
        r.cause = tc::kTick;
        const float asked = r.t;
        r.until(asked + 8.2f);
        check(!r.sw.waiting() && r.drawn.speed == 2.0f, "a style still not whole past the wait lets the hold go");
        const auto f = r.untilSwitched();
        check(f.switched && f.built, "and lands when it is whole");
    }
    {
        Renderer r = started(at(1, 1.5f));
        r.asked = "auto";
        r.cause = tc::kTick;
        r.frame();
        r.active.clear();
        const auto f = r.untilSwitched();
        check(f.switched && f.built, "with nothing on screen the change lands as soon as it is whole");
    }
}

void testSameStyleSavedLook() {
    Renderer r = started(at(1, 1.5f));
    r.askedParams = paramsWith(2.0f);
    r.cause = tc::kTick;
    bool held = true;
    float landed = -1.0f;
    cg::Grid grid;
    while (r.t < 12.0f) {
        const auto f = r.frame();
        if (r.drawn.speed == 2.0f) {
            landed = f.t;
            grid = f.grid;
            break;
        }
        held = held && r.drawn.speed == 1.0f;
    }
    check(held && landed > 0.0f, "a saved look of the style on screen holds its params");
    check(grid.beatsSince(cg::Mark::Bar) <= cg::kLateBeats && grid.barInPhrase == 4, "and lands them on its mark");
}

void testMomentArrivesLate() {
    Renderer r = started(at(7, 3.0f));
    r.built.insert("next");  // resident from before
    r.until(at(8, 0.0f));
    r.frame(true);  // the director's moment, on the phrase's first downbeat
    r.until(at(8, 0.0f) + 0.15f);
    r.asked = "next";
    r.cause = tc::kLook;
    const auto f = r.frame();
    check(f.switched, "a look's change 150 ms after its moment lands on that moment's mark at once");
    Renderer stale = started(at(7, 3.0f));
    stale.built.insert("next");
    stale.until(at(8, 0.0f) + 0.15f);
    stale.asked = "next";
    stale.cause = tc::kLook;
    const auto g = stale.untilSwitched();
    check(onBar(g) && g.grid.barInPhrase == 1, "with no moment behind it, the next bar line");
}

std::string freshDir() {
    const fs::path dir = fs::temp_directory_path() / ("auto_switch_test-" + std::to_string(::getpid()));
    std::error_code ec;
    fs::remove_all(dir, ec);
    return (dir / "gl-quarantine" / "drv").string();
}

bool armedOnDisk(const std::string& dir, const std::string& id) {
    std::error_code ec;
    for (const auto& e : fs::directory_iterator(dir, ec)) {
        if (e.path().filename().string() == "building-" + id) return true;
    }
    return false;
}

// #1442: a style held for its mark stays guarded through the hold: its sentinel is on disk at its first draw, as it
// is on a style switched in on its build frame.
void testTheHeldStyleStaysGuarded() {
    for (const bool gated : {false, true}) {
        const std::string dir = freshDir();
        StyleQuarantine q;
        q.open(dir, "test", 0);
        Renderer r = started(at(1, 1.5f));
        r.quarantine = &q;
        r.asked = "guarded";
        r.cause = gated ? tc::kTick : tc::kNotAuto;
        bool firstDrawGuarded = false;
        int held = 0;
        while (r.t < 20.0f) {
            const auto f = r.frame();
            if (!f.switched && r.built.count("guarded") != 0) held++;
            if (f.switched) {
                firstDrawGuarded = armedOnDisk(dir, "guarded");
                break;
            }
        }
        if (gated) check(held > 30, "Auto's change was held for its mark");
        check(firstDrawGuarded, gated ? "a style held for its mark is still guarded at its first draw" : "one switched in at once is guarded");
        r.frame();
        check(armedOnDisk(dir, "guarded"), "and the frame after");
        r.quarantine = nullptr;
        q.release();
        std::error_code ec;
        fs::remove_all(fs::path(dir).parent_path().parent_path(), ec);
    }
}

}  // namespace

int main() {
    testTheCausePicksTheMark();
    testParamsHoldUntilTheChangeLands();
    testHandPicks();
    testItLetsGo();
    testSameStyleSavedLook();
    testMomentArrivesLate();
    testTheHeldStyleStaysGuarded();
    if (failures != 0) {
        std::printf("auto_switch_test: %d failed\n", failures);
        return 1;
    }
    std::printf("auto_switch_test: all passed\n");
    return 0;
}
