// Host test of the auto-director: the emotion table (tools/music_emotion.py), the live feeling
// (sound/Emotion) and the director's decisions (viz/director/Director): when it decides, that it never touches a colour
// param and holds its look still between decisions, that happy and sad stay apart whatever the seed, and that
// it is deterministic. Then the director's behaviour axes (director::applyAxes, axisMoves), and its musical
// spans: looks on the bar, the feeling's glide, the build's lean and each section's remembered look.
// Built by CI (.github/workflows/native-host-tests.yml) with core/sound/*.cpp and the viz sources
// Director.cpp, Reactions.cpp, Lfo.cpp, CameraRig.cpp, Params.cpp, ParamsFields.cpp and VisualSafety.cpp.
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <set>
#include <string>
#include <vector>

#include "sound/Emotion.hpp"
#include "sound/Form.hpp"
#include "sound/Harmony.hpp"
#include "util/NumberText.hpp"
#include "viz/CameraRig.hpp"
#include "viz/director/Director.hpp"
#include "viz/modulation/VisualSafety.hpp"

using geode::sound::Emotion;
using geode::viz::CameraRig;
using geode::viz::Director;
using geode::viz::DirectorConfig;
using geode::viz::SceneParams;

namespace geode::viz {
// The director's clocks, which no public reading shows alone.
struct DirectorTestAccess {
    static float glide(const Director& d) { return d.glide_; }
    static float presence(const Director& d) { return d.presence_; }
    static float amount(const Director& d) { return d.amount_; }
    static float heard(const Director& d) { return d.heard_; }
    static float sinceCommit(const Director& d) { return d.sinceCommit_; }
};
}  // namespace geode::viz

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL %s\n", what.c_str());
        ++failures;
    }
}

int scaleIndex(const char* id) {
    for (int i = 0; i < geode::sound::scaleCount(); ++i) {
        if (std::strcmp(geode::sound::scaleInfo(i).id, id) == 0) return i;
    }
    std::printf("no scale %s\n", id);
    std::exit(1);
}

struct Song {
    const char* scale;
    int root;
    float loudness;
    float bpm;
    float centroid;
    float onsetEvery;  // seconds between onsets
};

// A steady frame of a song in one key and scale, at time t.
GeodeSoundFrame frame(const Song& s, float t, float dt) {
    GeodeSoundFrame f{};
    f.loudness = s.loudness;
    f.level = 0.6f;
    f.scale = static_cast<float>(scaleIndex(s.scale));
    f.scaleRoot = s.root / 12.0f;
    f.scaleFit = 0.8f;
    f.keyRoot = s.root / 12.0f;
    f.keyClarity = 0.7f;
    f.keyMajor = 1.0f;
    f.bpm = s.bpm;
    f.beatConf = 0.8f;
    f.centroid = s.centroid;
    f.energyTrend = 0.5f;
    f.tension = 0.15f;
    const float phase = std::fmod(t, s.onsetEvery);
    f.onset = phase < dt ? 1.0f : 0.0f;
    const float beat = 60.0f / s.bpm;
    const float bt = std::fmod(t, beat * 4.0f);
    f.downbeat = bt < dt ? 1.0f : 0.0f;
    for (int i = 0; i < 12; ++i) f.chromaFast[i] = 0.2f;
    f.chromaFast[s.root % 12] = 1.0f;
    return f;
}

const Song kHappy{"ionian", 0, 0.85f, 132.0f, 0.6f, 0.2f};
const Song kSad{"aeolian", 9, 0.55f, 72.0f, 0.3f, 1.2f};

constexpr float kDt = 1.0f / 60.0f;

// The renderer's way: the director hears the feeling the engine stepped on the same frames (here a bare
// Emotion), which a new play starts over (SharedAnalysis::newPlay).
// Its epoch is the engine's: a reset, a re-warm or a track boundary moves it on (startOver).
struct Directed : Director {
    Emotion heard;
    uint64_t seed = 0;
    bool seeded = false;
    uint32_t epoch = 1;

    using Director::step;
    void step(const GeodeSoundFrame& f, float dt) {
        heard.step(f, dt);
        Director::step(f, felt(), dt);
    }
    Emotion::State felt() const {
        Emotion::State s = heard.state();
        s.epoch = epoch;
        return s;
    }
    // The engine starts over: Form numbers its sections afresh and the feeling starts again.
    void startOver() {
        heard.reset();
        epoch++;
    }
    void configure(const DirectorConfig& c) {
        newPlay(c);
        Director::configure(c);
    }
    void configure(const DirectorConfig& c, std::shared_ptr<const geode::viz::director::Tuning> t, const std::string& style) {
        newPlay(c);
        Director::configure(c, std::move(t), style);
    }
    void newPlay(const DirectorConfig& c) {
        if (seeded && c.seed != seed) heard.reset();
        seed = c.seed;
        seeded = true;
    }
};

void run(Directed& d, const Song& s, float seconds, float& t) {
    for (float end = t + seconds; t < end; t += kDt) d.step(frame(s, t, kDt), kDt);
}

// Form's name for the section a section event opened: one frame whose sectionId has moved on (Form names
// it on the downbeat after the event; the director decides there).
void name(Directed& d, const Song& s, float& t, int section) {
    GeodeSoundFrame f = frame(s, t, kDt);
    f.sectionId = static_cast<float>(section);
    d.step(f, kDt);
    t += kDt;
}

void testTable() {
    check(Emotion::modeCount() == geode::sound::scaleCount(), "a mode vector per scale");
    const auto v = [](const char* id) { return Emotion::mode(scaleIndex(id)).valence; };
    check(v("ionian") > v("dorian") && v("dorian") > v("aeolian") && v("aeolian") > v("phrygian") && v("phrygian") > v("locrian") - 1e-6f,
          "valence falls as degrees are lowered (Temperley & Tan 2013)");
    check(v("lydian") > 0.3f && v("mixolydian") > 0.0f, "the major-third modes read happy");
    check(Emotion::mode(scaleIndex("locrian")).tension > Emotion::mode(scaleIndex("ionian")).tension, "Locrian is tenser than Ionian");
    check(Emotion::mode(scaleIndex("major_pentatonic")).tension < 0.1f, "the major pentatonic is at rest");
    const auto& lyd = Emotion::mode(scaleIndex("lydian")).gems;
    int top = 0;
    for (int i = 1; i < Emotion::kGems; ++i) top = lyd[i] > lyd[top] ? i : top;
    check(top == Emotion::kWonder, "Lydian's leading feeling is wonder");
    for (int i = 0; i < Emotion::modeCount(); ++i) {
        float sum = 0.0f;
        for (float g : Emotion::mode(i).gems) sum += g;
        check(std::fabs(sum - 1.0f) < 0.01f, "mode GEMS sum to one");
    }
    // Every key + scale is its own feeling.
    std::set<std::string> prints;
    for (int sc = 0; sc < Emotion::modeCount(); ++sc) {
        for (int r = 0; r < 12; ++r) {
            const auto fp = Emotion::fingerprint(sc, r);
            char key[256];
            int n = std::snprintf(key, sizeof key, "%.3f", fp.sharpness);
            for (float g : fp.gems) n += std::snprintf(key + n, sizeof key - n, ",%.4f", g);
            n += std::snprintf(key + n, sizeof key - n, "|%.3f,%.3f", fp.valence, fp.tension);
            prints.insert(key);
        }
    }
    check(static_cast<int>(prints.size()) == Emotion::modeCount() * 12, "552 distinct fingerprints, got " + std::to_string(prints.size()));
    // The key's tradition never moves valence.
    check(Emotion::fingerprint(0, 5).valence == Emotion::fingerprint(0, 2).valence, "the key leaves valence to the mode");
}

void testLiveFeeling() {
    Emotion happy;
    Emotion sad;
    float t = 0.0f;
    for (; t < 20.0f; t += kDt) {
        happy.step(frame(kHappy, t, kDt), kDt);
        sad.step(frame(kSad, t, kDt), kDt);
    }
    const auto& h = happy.state();
    const auto& s = sad.state();
    std::printf("happy v %.2f e %.2f t %.2f | sad v %.2f e %.2f t %.2f\n", h.valence, h.energy, h.tension, s.valence, s.energy, s.tension);
    check(h.valence > 0.2f, "a loud, busy, bright major song reads happy");
    check(s.valence < -0.2f, "a quiet, sparse, dark minor song reads sad");
    check(h.energy > s.energy + 0.2f, "and more energetic");
    check(h.gems[Emotion::kJoy] > s.gems[Emotion::kJoy] && s.gems[Emotion::kSadness] > h.gems[Emotion::kSadness], "joy against sadness");
    check(h.degree == 0 && s.degree == 0, "the leading note is the tonic");
}

// Owner's rule: the tempo never steers or weighs a visual choice. The feeling drives the director's axes, so the
// same song heard at 77, 93, 141 or 174 BPM (the same onsets, loudness and key) feels exactly the same.
void testFeelingIgnoresTheTempo() {
    Song base = kHappy;
    Emotion first;
    base.bpm = 77.0f;
    for (float t = 0.0f; t < 12.0f; t += kDt) first.step(frame(base, t, kDt), kDt);
    for (const float bpm : {93.0f, 141.0f, 174.0f}) {
        Song other = kHappy;
        other.bpm = bpm;
        Emotion e;
        for (float t = 0.0f; t < 12.0f; t += kDt) {
            GeodeSoundFrame f = frame(other, t, kDt);
            f.downbeat = frame(base, t, kDt).downbeat;  // only the tempo fields differ
            e.step(f, kDt);
        }
        check(e.state().energy == first.state().energy && e.state().valence == first.state().valence &&
                  e.state().tension == first.state().tension,
              "the feeling is the same at " + std::to_string(static_cast<int>(bpm)) + " BPM");
    }
}

void testPacing() {
    Directed d;
    d.configure({1.0f, 42});
    float t = 0.0f;
    run(d, kHappy, 3.0f, t);
    check(d.commits() == 0, "no look before four seconds of music");
    run(d, kHappy, 5.0f, t);
    check(d.commits() == 1 && d.lastReason() == Director::Reason::First, "the first look once the key is trusted, on a downbeat");
    run(d, kHappy, 30.0f, t);
    check(d.commits() == 1, "no decisions inside a steady section");
    check(d.weight() > 0.9f, "the director is fully in by now");
    // A new section: decided once Form names it.
    GeodeSoundFrame f = frame(kHappy, t, kDt);
    f.sectionChange = 1.0f;
    d.step(f, kDt);
    t += kDt;
    check(d.commits() == 1 && d.naming(), "a section event waits for Form's name");
    name(d, kHappy, t, 1);
    check(d.commits() == 2 && d.lastReason() == Director::Reason::Section && !d.naming(), "a new section is a decision once named");
    f = frame(kHappy, t, kDt);
    f.sectionId = 1.0f;
    f.sectionChange = 1.0f;
    d.step(f, kDt);
    t += kDt;
    check(d.commits() == 2 && !d.naming(), "a section change right after a decision is not another");
    run(d, kHappy, 1.0f, t);
    f = frame(kHappy, t, kDt);
    f.drop = 1.0f;
    d.step(f, kDt);
    t += kDt;
    check(d.commits() == 3 && d.lastReason() == Director::Reason::Drop, "a drop always decides");
    run(d, kHappy, 0.3f, t);
    check(d.look().axes == d.target().axes && d.look().camSmooth == d.target().camSmooth, "a drop cuts in a quarter second");
    // A modulation that holds.
    run(d, Song{"aeolian", 4, 0.85f, 132.0f, 0.6f, 0.2f}, 10.0f, t);
    check(d.commits() == 4 && d.lastReason() == Director::Reason::Modulation, "a held modulation decides on a downbeat");
    // A new seed is a new play.
    d.configure({1.0f, 43});
    check(d.commits() == 0, "a new seed starts over");
}

// Form owns the event floor (Form::kEventFloor, 0.4) and the director acts on every event Form fires. Before,
// it re-thresholded the strength at 0.5 and missed the events between: a drop after a build that peaked at
// 0.45, or a section change at novelty 0.45, changed nothing on screen.
void testWeakEventsDecide() {
    const float weak = 0.45f;
    check(weak >= geode::sound::Form::kEventFloor, "0.45 is an event Form can fire");
    {
        Directed d;
        d.configure({1.0f, 42});
        float t = 0.0f;
        run(d, kHappy, 20.0f, t);
        check(d.commits() == 1, "one first look before the weak section change");
        GeodeSoundFrame f = frame(kHappy, t, kDt);
        f.sectionChange = weak;
        d.step(f, kDt);
        t += kDt;
        name(d, kHappy, t, 1);
        check(d.commits() == 2 && d.lastReason() == Director::Reason::Section, "a section change at 0.45 commits a look");
    }
    {
        Directed d;
        d.configure({1.0f, 42});
        float t = 0.0f;
        run(d, kHappy, 20.0f, t);
        GeodeSoundFrame f = frame(kHappy, t, kDt);
        f.drop = weak;
        d.step(f, kDt);
        check(d.commits() == 2 && d.lastReason() == Director::Reason::Drop, "a drop at 0.45 commits a look");
    }
    {
        // No event, no decision: the frame between events holds 0, whatever else moves.
        Directed d;
        d.configure({1.0f, 42});
        float t = 0.0f;
        run(d, kHappy, 20.0f, t);
        GeodeSoundFrame f = frame(kHappy, t, kDt);
        check(!geode::sound::dropped(f) && !geode::sound::sectionChanged(f), "a plain frame carries no event");
        d.step(f, kDt);
        check(d.commits() == 1, "and decides nothing");
    }
}

constexpr size_t kEnergy = static_cast<size_t>(Director::Axis::Energy);

bool colourParam(const std::string& name) {
    for (const char* word : {"palette", "Palette", "hue", "Hue", "color", "Color", "saturation", "brightness", "temperature", "contrast", "Tint"}) {
        if (name.find(word) != std::string::npos) return true;
    }
    return false;
}

// The params a look may move. Everything else in SceneParams, every colour among it and Spin
// (motionDrift, #1181), is the style's and the user's.
bool lookParam(const std::string& name) {
    // The two dials, and the song's arc on Detail and the params it names (Director::apply, applyArc).
    return name == "camSmooth" || name == "marchDetail" || name == "fractal" || name == "formula";
}

// The owner's rule, "no colour narrowing": the looks used to draw every style's palette from nine hue
// anchors and one saturation curve, so under Auto every style wore the same few colours. Whatever the
// scale, key, song and seed, a look now leaves every param but its two dials exactly as given (Spin
// among them), and its axes never move a colour param.
void testNeverTouchesColour() {
    const Song songs[] = {{"ionian", 0, 0.85f, 132.0f, 0.6f, 0.2f}, {"aeolian", 0, 0.55f, 72.0f, 0.3f, 1.2f}, {"dorian", 0, 0.7f, 100.0f, 0.45f, 0.5f}};
    SceneParams user;
    user.palette = 6;
    user.paletteBaseOverride = 0.31f;
    user.paletteRangeOverride = 0.22f;
    user.hueRange = 0.7f;
    user.saturation = 0.6f;
    user.brightness = 1.1f;
    user.temperature = -0.2f;
    user.contrast = 0.9f;
    user.colorShift = 0.15f;
    int looks = 0;
    int moved = 0;
    for (int scale = 0; scale < geode::sound::scaleCount(); ++scale) {
        for (int root = 0; root < 12; root += 4) {
            for (const Song& base : songs) {
                Song s = base;
                s.scale = geode::sound::scaleInfo(scale).id;
                s.root = root;
                Directed d;
                d.configure({1.0f, static_cast<uint64_t>(104729 * (scale + 1) + root)});
                float t = 0.0f;
                run(d, s, 17.0f, t);
                GeodeSoundFrame f = frame(s, t, kDt);
                f.drop = 1.0f;
                d.step(f, kDt);
                t += kDt;
                run(d, s, 1.0f, t);
                for (const SceneParams& in : {SceneParams{}, user}) {
                    const SceneParams out = d.apply(in);
                    for (const auto& spec : SceneParams::schema()) {
                        const std::string name(spec.name);
                        const bool same = out.get(name) == in.get(name);
                        if (lookParam(name)) {
                            if (!same) ++moved;
                        } else if (!same) {
                            check(false, "a look moved " + name + " (" + s.scale + " root " + std::to_string(root) + ")");
                            return;
                        }
                    }
                }
                for (const SceneParams& in : {SceneParams{}, user}) {
                    const SceneParams out = d.applyAxes(in);
                    for (const auto& spec : SceneParams::schema()) {
                        const std::string name(spec.name);
                        if (colourParam(name) && out.get(name) != in.get(name)) {
                            check(false, "a look's axes moved " + name + " (" + s.scale + ")");
                            return;
                        }
                    }
                }
                ++looks;
            }
        }
    }
    check(looks > 300 && moved > looks, "the looks tried do drive their own two dials");
}

// "No hardcoded reactions": a look is decided, glided in and then held. Between decisions nothing the
// director hands on (params, axes, camera moves) follows the frame, however hard the drums, the melody
// or a build push: what moves then is the reaction matrix alone.
void testHeldBetweenDecisions() {
    Directed d;
    d.configure({1.0f, 42});
    float t = 0.0f;
    run(d, kHappy, 20.0f, t);
    check(d.commits() == 1 && d.weight() > 0.99f, "one look, fully in");
    const SceneParams p;
    const SceneParams held = d.apply(p);
    const Director::Axes heldAxes = d.axes();
    const CameraRig::Moves heldMoves = d.moves();
    bool still = true;
    float maxAxis = 0.0f;
    for (int i = 0; i < 1200; ++i, t += kDt) {
        GeodeSoundFrame f = frame(kHappy, t, kDt);
        f.kick = f.kickEnv = i % 30 == 0 ? 1.0f : 0.0f;
        f.snare = f.snareEnv = i % 60 == 30 ? 1.0f : 0.0f;
        f.bassAtt = 1.0f + 1.5f * std::fabs(std::sin(0.3f * i));
        f.buildUp = (i % 600) / 600.0f;
        f.energyTrend = 0.5f + 0.5f * std::sin(0.01f * i);
        f.noteChange = i % 20 == 0 ? 1.0f : 0.0f;
        f.pitchHeight = 0.5f + 0.5f * std::sin(0.05f * i);
        f.intensity = 0.5f + 0.5f * std::sin(0.02f * i);
        d.step(f, kDt);
        const SceneParams now = d.apply(p);
        const Director::Axes x = d.axes();
        const CameraRig::Moves m = d.moves();
        for (int j = 0; j < Director::kAxes; ++j) maxAxis = std::max(maxAxis, std::fabs(x[j] - heldAxes[j]));
        still = still && std::fabs(now.camSmooth - held.camSmooth) < 1e-3f &&
                std::fabs(m.shake - heldMoves.shake) < 1e-3f && std::fabs(m.orbit - heldMoves.orbit) < 1e-3f;
    }
    check(d.commits() == 1, "no decision in those twenty seconds");
    check(still && maxAxis < 1e-3f, "between decisions the look holds still under drums, melody and a build (axis drift " + std::to_string(maxAxis) + ")");
}

// A look glides in over bars of the tempo the tracker hears (how many is the feeling's, changeBars). With
// no tempo heard none is assumed (no stand-in tempo, no bar): the glide is the tuning's plain seconds
// (changeSeconds), the same whatever stale bpm the frame carries. Form names the section on the
// frame after the event here (with no beat there is no downbeat to wait for), and the look lands from there.
void testNoTempoAssumed() {
    float glides[3] = {};
    float expected[3] = {};
    const float bpms[3] = {0.0f, 77.0f, 174.0f};
    for (int n = 0; n < 3; ++n) {
        Directed d;
        d.configure({1.0f, 42});
        float t = 0.0f;
        run(d, kHappy, 20.0f, t);
        GeodeSoundFrame f = frame(kHappy, t, kDt);
        f.bpm = bpms[n];
        f.beatConf = 0.0f;
        f.downbeat = 0.0f;
        f.sectionChange = 1.0f;
        d.step(f, kDt);
        t += kDt;
        // Form's name, on the next frame: the decision, which starts the glide.
        f = frame(kHappy, t, kDt);
        f.bpm = bpms[n];
        f.beatConf = 0.0f;
        f.downbeat = 0.0f;
        f.sectionId = 1.0f;
        const Director::Look before = d.look();
        d.step(f, kDt);
        glides[n] = kDt;
        expected[n] = std::max(0.25f, Director::changeSeconds(d.emotion()));
        check(d.commits() == 2, "named, the section is decided");
        check(std::fabs(d.glideSeconds() - expected[n]) < 1e-5f, "the glide is the feeling's seconds from the tuning");
        const float goal = d.target().axes[kEnergy];
        const float start = before.axes[kEnergy];
        for (int i = 0; i < 600 && std::fabs(d.look().axes[kEnergy] - goal) > 1e-4f * (1.0f + std::fabs(goal - start)); ++i) {
            t += kDt;
            f = frame(kHappy, t, kDt);
            f.bpm = bpms[n];
            f.beatConf = 0.0f;
            f.downbeat = 0.0f;
            f.sectionId = 1.0f;
            d.step(f, kDt);
            glides[n] += kDt;
        }
    }
    check(glides[0] == glides[1] && glides[1] == glides[2], "with no beat heard the glide does not depend on a bpm");
    check(std::fabs(glides[0] - expected[0]) < 0.1f, "and is a plain time in seconds (" + std::to_string(glides[0]) + ")");
}

void testFeelingSurvivesTheSeed() {
    // Whatever the seed, a happy look runs hotter than a sad one: the feeling decides, the seed only varies.
    int hotter = 0;
    std::set<int> variety;
    for (uint64_t seed = 1; seed <= 20; ++seed) {
        Directed h;
        Directed s;
        h.configure({1.0f, seed});
        s.configure({1.0f, seed});
        float t1 = 0.0f;
        float t2 = 0.0f;
        run(h, kHappy, 16.0f, t1);
        run(s, kSad, 16.0f, t2);
        if (h.target().axes[kEnergy] > s.target().axes[kEnergy] + 0.3f) ++hotter;
        variety.insert(static_cast<int>(h.target().axes[kEnergy] * 100.0f));
    }
    check(hotter == 20, "happy drives the Energy axis above sad, every seed (" + std::to_string(hotter) + " of 20)");
    check(variety.size() >= 4, "and each play of the same song is its own look");
}

void testDeterministicAndOff() {
    Directed a;
    Directed b;
    a.configure({1.0f, 99});
    b.configure({1.0f, 99});
    float t1 = 0.0f;
    float t2 = 0.0f;
    run(a, kSad, 17.0f, t1);
    run(b, kSad, 17.0f, t2);
    check(std::memcmp(&a.look(), &b.look(), sizeof(Director::Look)) == 0, "same seed and sound, same look");
    // The axes never switch on a motion the user switched off: Camera shake at 0 stays off, and Spin is never theirs.
    SceneParams p;
    SceneParams none = p;
    none.motionAmount = none.motionDrift = 0.0f;
    const SceneParams qNone = a.applyAxes(a.apply(none));
    check(qNone.motionAmount == 0.0f && qNone.motionDrift == 0.0f, "a motion dial at 0 stays off under the look and the axes");
    Directed off;
    off.configure({0.0f, 99});
    float t3 = 0.0f;
    run(off, kSad, 15.0f, t3);
    const SceneParams r = off.apply(p);
    check(std::memcmp(&r, &p, sizeof(SceneParams)) == 0, "off leaves the params alone");
    for (float v : off.axes()) check(v == 0.0f, "off turns no axis");
    const SceneParams ra = off.applyAxes(p);
    check(std::memcmp(&ra, &p, sizeof(SceneParams)) == 0, "and its axes leave the params alone");
    const CameraRig::Moves m = off.moves();
    check(m.orbit == 1.0f && m.lean == 1.0f && m.dolly == 1.0f && m.breath == 1.0f && m.shake == 1.0f && m.reframe == 1.0f &&
              m.cut == 1.0f,
          "and the camera's music moves");
    float t4 = 0.0f;
    run(a, kSad, 5.0f, t4);
    bool turned = false;
    for (float v : a.axes()) {
        check(v >= -1.0f && v <= 1.0f, "an axis stays in -1..1");
        turned = turned || v != 0.0f;
    }
    check(turned, "a director that is in turns its axes");
}

// ---- The director's axes (director::applyAxes, axisMoves) ----
// The rows the old macro knobs moved, kept for the director when the user's knobs became the bank:
// Energy, Speed, Complexity, Space and Chaos (Mood was never the director's).

using Axis = Director::Axis;

Director::Axes axis(Axis which, float v) {
    Director::Axes x{};
    x[static_cast<size_t>(which)] = v;
    return x;
}

void testAxesAtRestChangeNothing() {
    SceneParams p;
    p.speed = 1.7f;
    p.vignette = 0.3f;
    const SceneParams q = geode::viz::director::applyAxes(p, {});
    check(std::memcmp(&q, &p, sizeof(SceneParams)) == 0, "axes at rest leave the look as styled");
    const CameraRig::Moves m = geode::viz::director::axisMoves({});
    check(m.orbit == 1.0f && m.shake == 1.0f && m.cut == 1.0f, "axes at rest leave the camera's music moves as styled");
}

void testAxesTurnTowardTheEnds() {
    namespace dir = geode::viz::director;
    SceneParams p;
    const SceneParams up = dir::applyAxes(p, axis(Axis::Speed, 1.0f));
    check(std::fabs(up.speed - 4.0f) < 1e-5f, "a full Speed turn up reaches the top of the range");
    const SceneParams half = dir::applyAxes(p, axis(Axis::Speed, 0.5f));
    check(half.speed > p.speed && half.speed < up.speed, "half a turn goes part of the way");
    const SceneParams down = dir::applyAxes(p, axis(Axis::Speed, -1.0f));
    check(std::fabs(down.speed - 0.05f) < 1e-5f, "a full turn down reaches the bottom");
    const SceneParams wide = dir::applyAxes(p, axis(Axis::Space, 1.0f));
    check(wide.zoom < p.zoom && wide.vignette <= p.vignette && wide.camFov > p.camFov, "Space up widens: zoom out, less vignette, wider lens");
    SceneParams wild = p;
    wild.bloom = 9.0f;
    check(dir::applyAxes(wild, axis(Axis::Energy, 1.0f)).bloom == wild.bloom, "an axis never pushes a field further past its slider");
    check(dir::applyAxes(p, axis(Axis::Chaos, 1.0f)).speed == p.speed, "an axis only moves its own fields");
    check(dir::applyAxes(p, axis(Axis::Energy, 1.0f)).saturation == p.saturation, "no axis moves the colour: the palette is the look's");
    check(dir::applyAxes(p, axis(Axis::Energy, -1.0f)).reactAmount == p.reactAmount &&
              dir::applyAxes(p, axis(Axis::Energy, 1.0f)).reactAmount == p.reactAmount,
          "no axis turns the reaction matrix up or down: the routes are the user's");
}

// The value it is given is the base and the axis adds to it, so a slider still moves the picture under Auto.
void testAxesAddToTheSlider() {
    namespace dir = geode::viz::director;
    SceneParams low;
    low.speed = 0.4f;
    low.zoom = 0.8f;
    low.camFov = 0.8f;
    SceneParams high = low;
    high.speed = 0.9f;
    high.zoom = 1.3f;
    high.camFov = 1.0f;
    for (float turn : {0.3f, 0.6f, 1.0f, -0.3f}) {
        Director::Axes x{};
        x.fill(turn);
        const SceneParams a = dir::applyAxes(low, x);
        const SceneParams b = dir::applyAxes(high, x);
        check(b.speed > a.speed && b.camFov > a.camFov && b.zoom > a.zoom, "at any turn a higher slider still gives a higher value");
    }
    const Director::Axes quarter = axis(Axis::Speed, 0.25f);
    check(std::fabs((dir::applyAxes(high, quarter).speed - dir::applyAxes(low, quarter).speed) - (high.speed - low.speed)) < 1e-5f,
          "away from the ends the slider's whole step comes through");
    SceneParams back;
    back.camFly = -1.5f;
    check(dir::applyAxes(back, quarter).camFly < 0.0f, "a backward Fly speed still flies backward under a small Speed turn");
    SceneParams stopped;
    stopped.camFly = -1.0f;
    check(dir::applyAxes(stopped, axis(Axis::Speed, -1.0f)).camFly == stopped.camFly, "an axis never drags back a value already past its end");
}

// A slider between the default and the end keeps moving the picture under a turn: Auto's offset shrinks
// with the room left instead of pinning the param at the end, so every step up is still a step up.
void testAxesLeaveTheSliderRoom() {
    namespace dir = geode::viz::director;
    struct Row {
        const char* name;
        Axis axis;
        float SceneParams::*field;
        float from;
        float to;
    };
    const Row rows[] = {{"Intensity", Axis::Energy, &SceneParams::intensity, 1.0f, 1.25f},
                        {"Glow", Axis::Energy, &SceneParams::bloom, 0.0f, 0.25f},
                        {"Speed", Axis::Speed, &SceneParams::speed, 1.0f, 4.0f}};
    for (const Row& r : rows) {
        for (float turn : {0.25f, 0.5f, 0.9f}) {
            float prev = -1e9f;
            bool rises = true;
            for (int i = 0; i < 20; ++i) {
                SceneParams p;
                p.*r.field = r.from + (r.to - r.from) * static_cast<float>(i) / 20.0f;
                const float o = dir::applyAxes(p, axis(r.axis, turn)).*r.field;
                rises = rises && o > prev && o <= r.to;
                prev = o;
            }
            check(rises, std::string(r.name) + ": every step of the slider up to the end still moves it under a turn");
        }
    }
    SceneParams top;
    top.intensity = 1.25f;
    check(dir::applyAxes(top, axis(Axis::Energy, 0.5f)).intensity == 1.25f, "a slider at the end stays there");
}

void testAxesScaleTheCamera() {
    namespace dir = geode::viz::director;
    check(dir::axisMoves(axis(Axis::Chaos, -1.0f)).cut == 0.0f, "Chaos all the way down stops hard cuts");
    check(dir::axisMoves(axis(Axis::Space, 1.0f)).orbit == 2.0f, "Space up doubles the orbit");
    SceneParams p;
    p.camFly = 1.0f;
    CameraRig rig;
    rig.setMoves(dir::axisMoves(axis(Axis::Chaos, -1.0f)));
    GeodeSoundFrame f{};
    f.drive = 1.0f;
    f.presence = 1.0f;
    f.intensity = 1.0f;
    f.bassAtt = 1.0f;
    for (int i = 0; i < 60; ++i) rig.step(p, {}, 1.0f / 60.0f, false, true, &f);
    f.hardCut = 1.0f;
    rig.step(p, {}, 1.0f / 60.0f, false, true, &f);
    check(rig.cuts() == 0, "with Chaos all the way down a big moment does not cut");
    rig.cutOnDrop();
    rig.step(p, {}, 1.0f / 60.0f, false, true, &f);
    check(rig.cuts() == 0, "nor does a drop's change");

    // A drop's style change cuts the camera on the next step, once; never under Reduced Motion, nor right after another.
    f.hardCut = 0.0f;
    const auto stepped = [&](CameraRig& r, bool reduced) {
        for (int i = 0; i < 90; ++i) r.step(p, {}, 1.0f / 60.0f, reduced, true, &f);
    };
    CameraRig drop;
    stepped(drop, false);
    drop.cutOnDrop();
    drop.step(p, {}, 1.0f / 60.0f, false, true, &f);
    check(drop.cuts() == 1, "a drop's change cuts the camera");
    stepped(drop, false);
    check(drop.cuts() == 1, "once");
    drop.cutOnDrop();
    f.hardCut = 1.0f;
    drop.step(p, {}, 1.0f / 60.0f, false, true, &f);
    check(drop.cuts() == 2, "the next drop's, a second and more later, cuts again (one cut, with the music's on that frame)");
    f.hardCut = 0.0f;
    drop.cutOnDrop();
    drop.step(p, {}, 1.0f / 60.0f, false, true, &f);
    check(drop.cuts() == 2, "not again within a second of a cut");
    CameraRig calm;
    stepped(calm, true);
    calm.cutOnDrop();
    calm.step(p, {}, 1.0f / 60.0f, true, true, &f);
    stepped(calm, true);
    check(calm.cuts() == 0, "Reduced Motion: no cut");
}

// The look is an offset on the user's dials, so a slider at either end of its range must not be
// pushed past it.
void testDialsStayInRange() {
    Directed d;
    d.configure({1.0f, 99});
    float t = 0.0f;
    run(d, kSad, 15.0f, t);
    SceneParams low;
    low.camSmooth = low.motionDrift = 0.0f;
    SceneParams high;
    high.camSmooth = high.motionDrift = 1.0f;
    for (const SceneParams& user : {low, high}) {
        const SceneParams o = d.apply(user);
        const auto in = [](float v, float lo, float hi) { return v >= lo && v <= hi; };
        check(in(o.camSmooth, 0.0f, 1.0f) && in(o.motionDrift, 0.0f, 1.0f),
              "the look never pushes a dial past its range");
    }
}

// The beat tracker's downbeat carries its confidence as a strength, and it locks at 0.35. Counting only
// downbeats above 0.5 meant that on a beat held at, say, 0.4 no bar was ever counted and a modulation
// never landed.
void testWeakDownbeatsCount() {
    Directed d;
    d.configure({1.0f, 42});
    float t = 0.0f;
    run(d, kHappy, 8.0f, t);
    check(d.commits() == 1, "one first look before the modulation");
    const Song moved{"aeolian", 4, 0.85f, 132.0f, 0.6f, 0.2f};
    for (float end = t + 10.0f; t < end; t += kDt) {
        GeodeSoundFrame f = frame(moved, t, kDt);
        f.downbeat *= 0.4f;
        d.step(f, kDt);
    }
    check(d.commits() == 2 && d.lastReason() == Director::Reason::Modulation, "a modulation lands on a downbeat of strength 0.4");
}

// A new track is a new play, but the picture must not fall back to the user's bare settings while the
// new play waits to make its first decision: the look on screen is carried, and glided from.
void testLookCarriesAcrossPlays() {
    Directed d;
    d.configure({1.0f, 5});
    float t = 0.0f;
    run(d, kHappy, 15.0f, t);
    const float weight = d.weight();
    const float energy = d.look().axes[kEnergy];
    check(weight > 0.9f, "the look is fully in after fifteen seconds");
    d.configure({1.0f, 6});
    check(d.commits() == 0, "a new seed still starts the decisions over");
    d.step(frame(kSad, t, kDt), kDt);
    t += kDt;
    check(d.weight() >= weight - 1e-3f && std::fabs(d.look().axes[kEnergy] - energy) < 1e-4f, "the look stays on screen into the next track");
    run(d, kSad, 17.0f, t);
    check(d.commits() >= 1 && d.weight() > 0.9f, "and the new play's first look takes over from it");
}

// Music with no sections and no drops (ambient, a steady groove) still gets a new style now and then.
void testLongStretchStepsTheStyle() {
    Directed d;
    d.configure({1.0f, 42});
    float t = 0.0f;
    run(d, kHappy, 8.0f, t);
    check(d.commits() == 1 && !d.styleMoment(), "the first look is not a style change");
    run(d, kHappy, 80.0f, t);
    check(d.commits() == 2 && d.lastReason() == Director::Reason::Long && d.styleMoment(), "75 s with no section steps the style");
}

// With Auto off the director still steps (its feeling is still read) and still commits, but
// none of those commits may step the user's style: that is what once claimed the style.
void testNoStyleMomentWhenOff() {
    for (const float amount : {0.0f, 1.0f}) {
        Directed d;
        d.configure({amount, 42});
        float t = 0.0f;
        run(d, kHappy, 12.0f, t);
        run(d, kHappy, 30.0f, t);
        GeodeSoundFrame f = frame(kHappy, t, kDt);
        f.sectionChange = 1.0f;
        const int before = d.commits();
        d.step(f, kDt);
        t += kDt;
        name(d, kHappy, t, 1);
        check(d.commits() == before + 1 && d.lastReason() == Director::Reason::Section, "a section commits either way");
        check(d.styleMoment() == (amount > 0.0f), amount > 0.0f ? "Auto on: a section steps the style" : "Auto off: a section leaves the style alone");
    }
}

// The owner's report: "almost all visuals have a yin-yang curve and all seem to behave similarly".
// Twist spirals any style about the screen centre, and the director's Complexity axis used to hold
// it bent on every style: toward +1 for a busy feeling, toward -1 for a calm one. Whatever the key,
// scale, song and seed, the look must leave an untouched style untwisted and a twisted one as set.
void testNoLookTwistsEveryStyle() {
    const Song songs[] = {{"ionian", 0, 0.85f, 132.0f, 0.6f, 0.2f}, {"aeolian", 0, 0.55f, 72.0f, 0.3f, 1.2f}, {"dorian", 0, 0.7f, 100.0f, 0.45f, 0.5f}};
    int looks = 0;
    int turned = 0;
    for (int scale = 0; scale < geode::sound::scaleCount(); ++scale) {
        for (int root = 0; root < 12; root += 4) {
            for (const Song& base : songs) {
                Song s = base;
                s.scale = geode::sound::scaleInfo(scale).id;
                s.root = root;
                Directed d;
                d.configure({1.0f, static_cast<uint64_t>(7919 * (scale + 1) + root)});
                float t = 0.0f;
                run(d, s, 17.0f, t);
                const Director::Axes x = d.axes();
                if (std::fabs(x[static_cast<size_t>(Axis::Complexity)]) > 0.2f) ++turned;
                SceneParams styled;
                SceneParams user;
                user.twist = -0.3f;
                const float a = d.applyAxes(d.apply(styled)).twist;
                const float b = d.applyAxes(d.apply(user)).twist;
                if (a != 0.0f || b != -0.3f) {
                    check(false, std::string("a look twists the picture: ") + s.scale + " root " + std::to_string(root) + " twist " + std::to_string(a));
                    return;
                }
                ++looks;
            }
        }
    }
    check(looks > 300 && turned > looks / 10, "the looks tried do turn the Complexity axis, both ways");
}

// The same rule on the axes' pure maths (it was viz_math_test's check on the old macro knobs, whose
// rows the director's axes took over): Twist bends every style's picture the same way, so an axis
// that holds it bent stamps one S-curve on every style. Twist rests in the middle of its range, so
// either direction of Complexity used to twist. Twist is the user's slider and the style's own
// reactions, never an axis's.
void testAxesNeverHoldThePictureTwisted() {
    namespace dir = geode::viz::director;
    SceneParams styled;
    SceneParams turned;
    turned.twist = 0.3f;
    for (int a = 0; a < Director::kAxes; ++a) {
        for (float turn : {-1.0f, -0.4f, 0.4f, 1.0f}) {
            const Director::Axes x = axis(static_cast<Axis>(a), turn);
            check(dir::applyAxes(styled, x).twist == 0.0f, "no axis twists an untwisted style, either way");
            check(dir::applyAxes(turned, x).twist == 0.3f, "and the Twist slider is the user's alone");
        }
    }
}

// ---- Musical spans: the bar, the build, the form and the song ----

namespace vd = geode::viz::director;
using vd::Tune;

bool sameLook(const Director::Look& a, const Director::Look& b) { return std::memcmp(&a, &b, sizeof(Director::Look)) == 0; }

// How far apart two looks are on their axes and camera softness.
float apart(const Director::Look& a, const Director::Look& b) {
    float d = std::fabs(a.camSmooth - b.camSmooth);
    for (int i = 0; i < Director::kAxes; ++i) d += std::fabs(a.axes[i] - b.axes[i]);
    return d;
}

std::shared_ptr<const vd::Tuning> tuned(const char* text) { return std::make_shared<const vd::Tuning>(vd::parseTuning(text)); }

// A song as Form hears it: the frame of `song`, carrying Form's section id and state (and, with `phrases`, a
// phrase on every downbeat, for the arc's count). Steps the director with the engine's feeling (Directed), or with `heard`
// when set; once directed, the renderer's way too: its settings and the style on screen, each frame.
struct Player {
    Player(Directed& director, const Song& s, const Emotion::State* feeling = nullptr) : d(director), song(s), heard(feeling) {}

    Directed& d;
    Song song;
    const Emotion::State* heard;
    float t = 0.0f;
    int section = 0;
    int state = GEODE_SECTION_VERSE;
    bool phrases = false;
    bool styled = false;
    DirectorConfig config;
    std::shared_ptr<const vd::Tuning> tuning;
    std::string style;

    void direct(const DirectorConfig& c, std::shared_ptr<const vd::Tuning> settings, const std::string& shown) {
        styled = true;
        config = c;
        tuning = std::move(settings);
        style = shown;
    }
    GeodeSoundFrame next() const {
        GeodeSoundFrame f = frame(song, t, kDt);
        f.sectionId = static_cast<float>(section);
        f.sectionState = static_cast<float>(state);
        if (phrases && f.downbeat > 0.0f) f.phrase = 1.0f;
        return f;
    }
    void step(const GeodeSoundFrame& f) {
        if (styled) d.configure(config, tuning, style);
        if (heard != nullptr) {
            d.step(f, *heard, kDt);
        } else {
            d.step(f, kDt);
        }
        t += kDt;
    }
    void play(float seconds) {
        for (const float end = t + seconds; t < end;) step(next());
    }
    // Plays up to the next downbeat, which is then next().
    void toDownbeat() {
        while (next().downbeat <= 0.0f) step(next());
    }
};

// Form's report of a new section and then its name: the change fires on a downbeat with the old id, and
// the new id arrives on the next downbeat, once a whole bar of the section is heard. Returns whether the
// look held still and nothing was decided from the report to the name, and one decision was made there.
bool newSection(Player& p, int named) {
    p.toDownbeat();
    const int commits = p.d.commits();
    GeodeSoundFrame f = p.next();
    f.sectionChange = 1.0f;
    p.step(f);
    const Director::Look held = p.d.look();
    bool still = p.d.naming() && p.d.commits() == commits;
    p.step(p.next());
    while (p.next().downbeat <= 0.0f) {
        still = still && sameLook(p.d.look(), held) && p.d.commits() == commits;
        p.step(p.next());
    }
    still = still && sameLook(p.d.look(), held) && p.d.naming();
    p.section = named;
    p.step(p.next());
    return still && p.d.commits() == commits + 1 && !p.d.naming();
}

// A drop that opens a section, as Form fires it: both events on one frame (Form moves the downbeat to the
// drop) with the old id, the new id on the next downbeat. `cut`: the look the drop cut to.
void dropSection(Player& p, int named, Director::Look& cut) {
    p.toDownbeat();
    GeodeSoundFrame f = p.next();
    f.drop = 1.0f;
    f.sectionChange = 1.0f;
    p.step(f);
    cut = p.d.target();
    p.step(p.next());
    p.toDownbeat();
    p.section = named;
    p.step(p.next());
}

// Section memory, the owner's "make it morph and progress": a section Form names keeps the look first chosen
// for it; when it comes back it brings that look back grown, never a copy and never a new draw; each return
// grows on. The decision waits, the look held still, for Form's name, so the look and the style change once,
// knowing whether the section is new.
void testSectionsGrowWhenTheyReturn() {
    const Song song{"ionian", 0, 0.85f, 93.0f, 0.6f, 0.2f};
    const float bar = 240.0f / 93.0f;
    const auto script = [&](Directed& d, bool checks) {
        Player p{d, song};
        p.play(10.0f);
        if (checks) check(d.commits() == 1, "the first look, for the section Form names first");
        const Director::Look verse = d.target();
        p.play(6.0f);
        const bool held1 = newSection(p, 1);
        const Director::Look chorus = d.target();
        if (checks) {
            check(held1, "a section's look holds still until Form names it, then one decision");
            check(d.lastReason() == Director::Reason::Section && !d.returned() && d.styleMoment(), "a new section is a new look and a style moment");
            check(!sameLook(chorus, verse), "unlike the verse's");
        }
        p.play(8.0f);
        if (checks) check(sameLook(d.look(), chorus), "and it lands");
        const bool held2 = newSection(p, 0);
        const Director::Look verse1 = d.target();
        if (checks) {
            check(held2, "a returning section waits for its name too");
            check(d.returned() && d.styleMoment(), "the verse returns, a style moment like any section");
            check(!sameLook(verse1, verse), "grown on, not a copy");
            check(d.glideSeconds() >= bar - 1e-4f, "a return morphs over a bar at least (" + std::to_string(d.glideSeconds()) + ")");
        }
        p.play(8.0f);
        if (checks) check(sameLook(d.look(), verse1), "and lands whole");
        newSection(p, 2);
        const Director::Look bridge = d.target();
        if (checks) check(!d.returned() && !sameLook(bridge, verse) && !sameLook(bridge, chorus), "a third section is its own look");
        p.play(8.0f);
        newSection(p, 0);
        const Director::Look verse2 = d.target();
        if (checks) check(d.returned() && !sameLook(verse2, verse1) && !sameLook(verse2, verse), "the second return grows on again");
        p.play(8.0f);
        return d.look();
    };
    Directed a;
    Directed b;
    a.configure({1.0f, 77});
    b.configure({1.0f, 77});
    const Director::Look la = script(a, true);
    const Director::Look lb = script(b, false);
    check(sameLook(la, lb), "same seed and song, same looks: the memory and its growth are deterministic");

    // A new play forgets the last song's sections.
    a.configure({1.0f, 78});
    Player p{a, song};
    p.play(12.0f);
    newSection(p, 1);
    check(!a.returned(), "a new play starts with no section heard");
}

// Director::grow, pure: no return or no growth is the look itself; more returns go further the way the look
// was heading; seeded; held to each dial's range.
void testGrowth() {
    Director::Look look;
    look.camSmooth = 0.5f;
    Director::Look heading;
    heading.energy = 0.0f;
    heading.camSmooth = 0.0f;
    heading.moves = {0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f};
    heading.axes.fill(0.6f);
    check(sameLook(Director::grow(look, heading, 0, 0.35f, 7, 2), look), "no return: the look itself");
    check(sameLook(Director::grow(look, heading, 2, 0.0f, 7, 2), look), "no growth: the look itself");
    const Director::Look once = Director::grow(look, heading, 1, 0.35f, 7, 2);
    const Director::Look thrice = Director::grow(look, heading, 3, 0.35f, 7, 2);
    // Each axis moves g * (0.6 + 0.25 r), r in -1..1: at most 0.35 * 0.85 once, at least 1.05 * 0.35 three times.
    check(apart(thrice, look) > apart(once, look), "each return grows further (" + std::to_string(apart(once, look)) + " then " + std::to_string(apart(thrice, look)) + ")");
    for (float v : once.axes) check(v > 0.0f, "the way it was heading");
    check(sameLook(Director::grow(look, heading, 1, 0.35f, 7, 2), once), "seeded: the same every time");
    check(!sameLook(Director::grow(look, heading, 1, 0.35f, 8, 2), once) && !sameLook(Director::grow(look, heading, 1, 0.35f, 7, 3), once),
          "its own per play and per section");
    const Director::Look far = Director::grow(look, heading, 9, 1.0f, 7, 2);
    for (float v : far.axes) check(v >= -1.0f && v <= 1.0f, "an axis stays in -1..1");
    check(far.camSmooth >= 0.1f && far.camSmooth <= 0.9f && far.energy == look.energy, "the dials stay in range and the energy is the feeling's");
}

// A section Form never names (Form's name is a bar away; this is the fallback) is decided after two
// downbeats as a new look, and nothing is remembered for it.
void testUnnamedSectionStillLands() {
    Directed d;
    d.configure({1.0f, 5});
    Player p{d, Song{"ionian", 0, 0.85f, 141.0f, 0.6f, 0.2f}};
    p.play(10.0f);
    p.toDownbeat();
    GeodeSoundFrame f = p.next();
    f.sectionChange = 1.0f;
    p.step(f);
    check(d.naming() && d.commits() == 1, "the section waits for its name");
    p.step(p.next());
    p.toDownbeat();
    p.step(p.next());
    check(d.naming() && d.commits() == 1, "still waiting after one downbeat");
    p.toDownbeat();
    p.step(p.next());
    check(!d.naming() && d.commits() == 2 && d.lastReason() == Director::Reason::Section, "decided after two");
    p.play(6.0f);
    check(sameLook(d.look(), d.target()) && !d.returned(), "and the look lands as made");
}

// A drop cuts at once. When it opens a section, the best guess is the section the last drop opened: the
// second drop cuts straight to the first drop's look grown on, and when Form names it so, nothing moves. A
// drop Form names as another known section morphs on into that one's grown look.
void testDropsReturnToTheirSection() {
    Directed d;
    d.configure({1.0f, 11});
    Player p{d, Song{"ionian", 0, 0.85f, 174.0f, 0.6f, 0.2f}};
    p.play(15.0f);
    Director::Look drop1;
    dropSection(p, 3, drop1);
    check(d.lastReason() == Director::Reason::Drop && sameLook(d.target(), drop1) && !d.returned(),
          "the first drop cuts to a new look, and Form's name for it keeps it");
    p.play(8.0f);
    newSection(p, 1);
    p.play(8.0f);
    Director::Look drop2;
    dropSection(p, 3, drop2);
    check(!sameLook(drop2, drop1), "the second drop cuts to the first drop's look, grown");
    check(d.returned() && sameLook(d.target(), drop2), "and Form naming it the same section moves nothing");
    p.play(8.0f);
    Director::Look drop3;
    dropSection(p, 1, drop3);
    check(!sameLook(drop3, drop2) && d.returned() && !sameLook(d.target(), drop3), "a drop named as another known section morphs on to that one's look");
    p.play(8.0f);
    check(sameLook(d.look(), d.target()), "and lands there");
}

// The feeling picks how a look arrives: the calm kinds glide over up to two bars, the driven ones cut in
// over a beat. A return morphs, never cuts: at least a bar, even for driven music. The bar is the tracker's.
void testFeelingPicksTheGlide() {
    Emotion::State calm;
    calm.confidence = 0.9f;
    calm.energy = 0.2f;
    calm.gems[Emotion::kPeace] = 0.6f;
    calm.gems[Emotion::kTenderness] = 0.4f;
    Emotion::State driven;
    driven.confidence = 0.9f;
    driven.energy = 0.9f;
    driven.gems[Emotion::kPower] = 0.6f;
    driven.gems[Emotion::kJoy] = 0.4f;
    Emotion::State wonder;
    wonder.confidence = 0.9f;
    wonder.gems[Emotion::kWonder] = 1.0f;
    check(Director::changeBars(calm) == 2.0f, "peace and tenderness glide over two bars");
    check(Director::changeBars(driven) == 0.25f, "power and joy cut in over a beat");
    check(Director::changeBars(wonder) == 1.0f, "wonder, neither, over one bar");
    Emotion::State between = calm;
    between.gems[Emotion::kPeace] = 0.3f;
    between.gems[Emotion::kJoy] = 0.3f;
    check(Director::changeBars(between) < 2.0f && Director::changeBars(between) > 0.25f, "a mix lands between");
    const vd::Tuning wide = vd::parseTuning("glide_calm_bars=4\nglide_driven_bars=0.5\n");
    check(Director::changeSeconds(calm) == 2.0f * Director::changeBars(calm) &&
              Director::changeSeconds(driven) == 2.0f * Director::changeBars(driven) &&
              Director::changeSeconds(wonder) == 2.0f * Director::changeBars(wonder),
          "with no tempo the default seconds are the old two-second bar's glide, so behaviour does not shift");
    check(Director::changeBars(calm, wide) == 4.0f && Director::changeBars(driven, wide) == 0.5f, "the glide's two ends are settings");

    const float bar = 240.0f / 141.0f;
    float glides[2] = {};
    float returns[2] = {};
    const Emotion::State* states[2] = {&calm, &driven};
    for (int n = 0; n < 2; ++n) {
        Directed d;
        d.configure({1.0f, 3});
        Player p{d, Song{"ionian", 0, 0.85f, 141.0f, 0.6f, 0.2f}, states[n]};
        p.play(15.0f);
        newSection(p, 1);
        glides[n] = d.glideSeconds();
        p.play(8.0f);
        newSection(p, 0);
        returns[n] = d.glideSeconds();
        check(d.returned(), "the first section came back");
    }
    check(std::fabs(glides[0] - 2.0f * bar) < 1e-4f, "a calm section's look glides over two of the bars heard (" + std::to_string(glides[0]) + ")");
    check(std::fabs(glides[1] - 0.25f * bar) < 1e-4f, "a driven one's cuts in over a beat (" + std::to_string(glides[1]) + ")");
    check(std::fabs(returns[0] - 2.0f * bar) < 1e-4f, "a calm return glides as calm music does");
    check(std::fabs(returns[1] - bar) < 1e-4f, "a driven return still morphs over a bar (" + std::to_string(returns[1]) + ")");
}

// The build leans toward its drop: while Form's state is a build the axes go faster, closer and rougher
// over four bars, with no decision (no style step, no new look). The drop takes the lean away at once; a
// build that fades lets go over a bar. It follows Form's state alone: how loud the build is, or the drums,
// move nothing.
void testBuildLeansIn() {
    const Song song{"ionian", 0, 0.85f, 174.0f, 0.6f, 0.2f};
    const float bar = 240.0f / 174.0f;
    const auto ax = [](const Director::Axes& x, Director::Axis a) { return x[static_cast<size_t>(a)]; };
    Directed d;
    d.configure({1.0f, 9});
    Directed twin;
    twin.configure({1.0f, 9});
    Player p{d, song};
    Player q{twin, song};
    const auto both = [&](float seconds, bool drums) {
        for (const float end = p.t + seconds; p.t < end;) {
            GeodeSoundFrame f = p.next();
            p.step(f);
            if (drums) {
                const int i = static_cast<int>(q.t / kDt);
                f.kick = f.kickEnv = i % 20 == 0 ? 1.0f : 0.0f;
                f.buildUp = static_cast<float>(i % 300) / 300.0f;
                f.bassAtt = 1.0f + std::fabs(std::sin(0.2f * static_cast<float>(i)));
            }
            q.step(f);
        }
    };
    both(13.0f, false);
    const int commits = d.commits();
    const Director::Axes held = d.axes();
    p.state = q.state = GEODE_SECTION_BUILD;
    both(0.5f * 4.0f * bar, true);
    check(d.lean() > 0.0f && d.lean() < 1.0f, "half way through four bars the lean is half in");
    both(0.6f * 4.0f * bar, true);
    check(d.lean() == 1.0f, "in after four bars");
    const Director::Axes leant = d.axes();
    check(ax(leant, Director::Axis::Speed) >= ax(held, Director::Axis::Speed) && ax(leant, Director::Axis::Chaos) >= ax(held, Director::Axis::Chaos) &&
              ax(leant, Director::Axis::Space) <= ax(held, Director::Axis::Space),
          "faster, rougher and closer");
    float moved = 0.0f;
    for (int i = 0; i < Director::kAxes; ++i) moved += std::fabs(leant[i] - held[i]);
    check(moved > 0.1f, "and visibly so (" + std::to_string(moved) + ")");
    check(d.commits() == commits, "a build is no decision: no style step, no new look");
    const Director::Axes twinAxes = twin.axes();
    check(std::memcmp(&leant, &twinAxes, sizeof(Director::Axes)) == 0, "the lean hears Form's state, not the build's level or the drums");
    GeodeSoundFrame f = p.next();
    f.drop = 1.0f;
    p.state = GEODE_SECTION_DROP;
    f.sectionState = static_cast<float>(p.state);
    p.step(f);
    check(d.lean() == 0.0f && d.lastReason() == Director::Reason::Drop, "the drop's cut takes the lean away");

    // A build that fades without a drop lets go over a bar, back to the look as it was. (Complexity is the
    // song's arc's, which moves with Form's state on its own time.)
    Directed fade;
    fade.configure({1.0f, 9});
    Player r{fade, song};
    r.play(20.0f);  // long enough for the look to be fully in, so only the lean moves these axes
    const Director::Axes before = fade.axes();
    r.state = GEODE_SECTION_BUILD;
    r.play(4.0f * bar + 0.5f);
    r.state = GEODE_SECTION_VERSE;
    r.play(0.5f * bar);
    check(fade.lean() > 0.0f && fade.lean() < 1.0f, "letting go");
    r.play(0.6f * bar);
    float back = 0.0f;
    for (Director::Axis a : {Director::Axis::Energy, Director::Axis::Speed, Director::Axis::Space, Director::Axis::Chaos}) {
        back = std::max(back, std::fabs(ax(fade.axes(), a) - ax(before, a)));
    }
    check(fade.lean() == 0.0f && back < 1e-3f, "a bar later the look is as it was");

    // The lean's amounts and bars are settings: at 0 a build leans nowhere.
    Directed flat;
    flat.configure({1.0f, 9});
    Player s{flat, song};
    s.direct({1.0f, 9}, tuned("lean_speed=0\nlean_closer=0\nlean_rough=0\nlean_energy=0\n"), "");
    s.play(20.0f);
    const Director::Axes still = flat.axes();
    s.state = GEODE_SECTION_BUILD;
    s.play(4.0f * bar + 0.5f);
    float leaned = 0.0f;
    for (Director::Axis a : {Director::Axis::Energy, Director::Axis::Speed, Director::Axis::Space, Director::Axis::Chaos}) {
        leaned = std::max(leaned, std::fabs(ax(flat.axes(), a) - ax(still, a)));
    }
    check(flat.lean() == 1.0f && leaned < 1e-3f, "a lean set to nothing moves nothing");

    // Auto off: no lean reaches the picture.
    Directed off;
    off.configure({0.0f, 9});
    Player o{off, song};
    o.play(13.0f);
    o.state = GEODE_SECTION_BUILD;
    o.play(8.0f);
    for (float v : off.axes()) check(v == 0.0f, "off, a build turns no axis");
}

// The song's arc: Complexity, Detail (and Fractal and Formula, by name) climb toward the song's peak and
// relax in its breakdowns and outro, from Form's section state and the phrases heard, never a level or a hit.
void testSongArc() {
    const vd::Tuning& T = vd::defaultTuning();
    for (int phrases : {0, 4, 32}) {
        const auto at = [&](int state) { return vd::arcLevel(state, phrases, T); };
        check(at(GEODE_SECTION_DROP) > at(GEODE_SECTION_BUILD) && at(GEODE_SECTION_BUILD) > at(GEODE_SECTION_VERSE) &&
                  at(GEODE_SECTION_VERSE) > at(GEODE_SECTION_INTRO) && at(GEODE_SECTION_INTRO) > at(GEODE_SECTION_BREAKDOWN) &&
                  at(GEODE_SECTION_BREAKDOWN) >= at(GEODE_SECTION_OUTRO),
              "the peak at a drop, rest in a breakdown and an outro");
    }
    check(vd::arcLevel(GEODE_SECTION_DROP, 32, T) > vd::arcLevel(GEODE_SECTION_DROP, 4, T) &&
              vd::arcLevel(GEODE_SECTION_DROP, 4, T) > vd::arcLevel(GEODE_SECTION_DROP, 0, T),
          "the song climbs as its phrases go by");
    check(vd::arcLevel(GEODE_SECTION_DROP, 100000, T) <= 1.0f && vd::arcLevel(-1, 8, T) == 0.0f, "held to 0..1; no state is rest");

    // applyArc: base plus modulation on the params it names, nothing else.
    SceneParams p;
    const SceneParams up = vd::applyArc(p, 1.0f, T);
    const SceneParams down = vd::applyArc(p, -1.0f, T);
    check(up.marchDetail > p.marchDetail && down.marchDetail < p.marchDetail, "Detail climbs at the peak and relaxes at rest");
    check(up.marchDetail <= SceneParams::spec(static_cast<geode::viz::ParamSlot>(SceneParams::slotOf("marchDetail"))).max, "never past its range");
    const SceneParams none = vd::applyArc(p, 0.0f, T);
    check(std::memcmp(&none, &p, sizeof(SceneParams)) == 0, "a turn of 0 moves nothing");
    for (const auto& spec : SceneParams::schema()) {
        const std::string n(spec.name);
        if (n != "marchDetail" && n != "fractal" && n != "formula" && up.get(n) != p.get(n)) check(false, "the arc moved " + n);
    }

    // The director: the arc climbs in the drops and relaxes in a breakdown, without a decision.
    const Song song{"ionian", 0, 0.85f, 174.0f, 0.6f, 0.2f};
    const auto complexity = [](const Director& d) { return d.axes()[static_cast<size_t>(Director::Axis::Complexity)]; };
    Directed d;
    d.configure({1.0f, 17});
    Player s{d, song};
    s.phrases = true;
    s.play(12.0f);
    const int commits = d.commits();
    s.state = GEODE_SECTION_DROP;
    s.play(16.0f);
    const float peak = d.arc();
    const float busy = complexity(d);
    const float fine = d.apply(SceneParams{}).marchDetail;
    s.state = GEODE_SECTION_BREAKDOWN;
    s.play(12.0f);
    check(peak > 0.6f && d.arc() < 0.2f, "up in the drop, down in the breakdown (" + std::to_string(peak) + ", " + std::to_string(d.arc()) + ")");
    check(busy > complexity(d) && fine > d.apply(SceneParams{}).marchDetail, "busier and finer at the peak");
    check(d.commits() == commits, "the arc is no decision");
    // A new song climbs again from its first phrase.
    d.configure({1.0f, 18});
    s.state = GEODE_SECTION_DROP;
    s.phrases = false;
    s.play(20.0f);
    check(d.arc() < peak - 0.1f, "a new song starts the climb again (" + std::to_string(d.arc()) + ")");

    // At depth 0 the arc moves nothing.
    Directed level;
    level.configure({1.0f, 17});
    Player l{level, song};
    l.direct({1.0f, 17}, tuned("arc_depth=0\n"), "");
    l.play(12.0f);
    l.state = GEODE_SECTION_DROP;
    l.play(12.0f);
    const float atPeak = complexity(level);
    const float detailAtPeak = level.apply(SceneParams{}).marchDetail;
    l.state = GEODE_SECTION_BREAKDOWN;
    l.play(12.0f);
    check(std::fabs(complexity(level) - atPeak) < 1e-3f && level.apply(SceneParams{}).marchDetail == detailAtPeak && level.apply(SceneParams{}).marchDetail == SceneParams{}.marchDetail,
          "an arc set to nothing moves nothing");
}

// With no tempo heard there is no bar, and none is made up: the build's lean and the song's arc move over the
// tuning's plain seconds instead, never in one frame (a step of dt over a bar of 0 snapped them, and every
// param they drive jumped). A stale bpm under a beat the tracker does not trust changes nothing.
void testLeanAndArcGlideWithNoTempo() {
    float leanAt[2] = {};
    float arcSteps[2] = {};
    for (int n = 0; n < 2; ++n) {
        const float stale = n == 0 ? 0.0f : 93.0f;
        Directed d;
        d.configure({1.0f, 9});
        Player p{d, Song{"ionian", 0, 0.85f, 141.0f, 0.6f, 0.2f}};
        float leanStep = 0.0f;
        float arcStep = 0.0f;
        const auto unbeaten = [&](float seconds) {
            for (const float end = p.t + seconds; p.t < end;) {
                GeodeSoundFrame f = p.next();
                f.bpm = stale;
                f.beatConf = 0.0f;
                f.downbeat = 0.0f;
                const float lean = d.lean();
                const float arc = d.arc();
                p.step(f);
                leanStep = std::max(leanStep, std::fabs(d.lean() - lean));
                arcStep = std::max(arcStep, std::fabs(d.arc() - arc));
            }
        };
        unbeaten(13.0f);
        p.state = GEODE_SECTION_BUILD;
        unbeaten(1.0f);
        leanAt[n] = d.lean();
        check(d.lean() > 0.0f && d.lean() < 0.5f, "a second into a build with no tempo the lean is coming in, not in (" + std::to_string(d.lean()) + ")");
        unbeaten(30.0f);
        check(d.lean() == 1.0f, "and in, given time");
        p.state = GEODE_SECTION_VERSE;
        unbeaten(30.0f);
        check(d.lean() == 0.0f, "a fading build lets go");
        check(leanStep < 0.05f, "the lean never jumps in a frame (" + std::to_string(leanStep) + ")");
        check(arcStep < 0.05f, "nor the arc (" + std::to_string(arcStep) + ")");
        arcSteps[n] = arcStep;
    }
    check(leanAt[0] == leanAt[1] && arcSteps[0] == arcSteps[1], "a stale bpm under no beat changes nothing");
}

// The style each moment asks for (Director::styleIntent): a new section the next along from the style on
// screen; a returning section its own first style, stepped on by its returns; a drop into a new section a
// leap; Styles progress off says so.
// Match energy and the build-to-drop show, as the director sees them. A new section asks its style for the music's
// energy (a breakdown calm, a verse between), a drop for the top; a build is heard and the drop's moment is foreseen,
// the very intent the drop then makes (what the renderer warms); the build turns the Build knob up and the look a
// little more intense, within the safety caps. With no tempo there is no Form to read: no energy, nothing foreseen.
void testEnergyAndTheDropShow() {
    using Kind = vd::StyleIntent::Kind;
    Directed d;
    d.configure({1.0f, 41});
    Player p{d, Song{"ionian", 0, 0.85f, 128.0f, 0.6f, 0.2f}};
    p.direct({1.0f, 41}, nullptr, "first_style");
    p.play(16.0f);
    check(d.sectionEnergy() > 0.4f && d.energyLean().strength > 0.0f && d.energyLean().target == d.sectionEnergy(),
          "a verse asks for a middling energy, and Auto's draws lean to it (" + std::to_string(d.sectionEnergy()) + ")");
    p.state = GEODE_SECTION_BREAKDOWN;
    newSection(p, 1);
    const float calm = d.styleIntent().energy;
    check(d.styleIntent().kind == Kind::Progress && calm >= 0.0f && calm < 0.4f && d.styleIntent().match > 0.0f,
          "a breakdown's new section asks its style to be calm (" + std::to_string(calm) + ")");
    p.style = "calm_style";
    p.state = GEODE_SECTION_VERSE;
    p.play(8.0f);
    newSection(p, 2);
    check(d.styleIntent().energy > calm + 0.15f, "a verse's asks for more (" + std::to_string(d.styleIntent().energy) + ")");
    p.style = "verse_style";
    p.play(8.0f);
    check(!d.building(), "no build heard yet");

    // The build: heard at once, and the drop's moment foreseen.
    const SceneParams rest;
    const SceneParams before = d.applyAxes(rest);
    p.state = GEODE_SECTION_BUILD;
    p.toDownbeat();
    p.step(p.next());
    check(d.building(), "Form's build is heard");
    const vd::StyleIntent foreseen = d.foreseenDrop();
    check(foreseen.kind == Kind::Leap && foreseen.drop && foreseen.from == "verse_style" && foreseen.energy == vd::kDropEnergy,
          "the drop's moment is foreseen: a leap, a drop, for the top energy");
    p.play(4.0f * 240.0f / 128.0f + 0.5f);
    check(d.lean() == 1.0f && d.foreseenDrop() == foreseen, "through the build it stays the same");
    const SceneParams leant = d.applyAxes(rest);
    check(leant.knobBuild > before.knobBuild + 0.1f && leant.knobBuild <= 1.0f, "the build turns the Build knob up (" + std::to_string(leant.knobBuild) + ")");
    check(leant.intensity > before.intensity && leant.intensity - before.intensity < 0.25f, "and the look a little more intense");
    check(leant.speed > before.speed, "and faster");
    SceneParams turned = rest;
    turned.knobBuild = 0.9f;
    check(d.applyAxes(turned).knobBuild <= 1.0f && d.applyAxes(turned).knobBuild > 0.9f, "a knob turned up keeps its turn, never past the top");
    for (const bool reduced : {false, true}) {
        const SceneParams safe = geode::viz::safety::apply(leant, reduced);
        check(safe.bloom <= geode::viz::safety::kMaxBloom && safe.intensity <= 1.25f, "within the safety caps");
        if (reduced) check(safe.speed <= leant.speed, "and Reduced Motion still turns it down");
    }
    // The drop, opening a section, as Form fires it (dropSection's steps, with Form's state moved to the drop).
    p.toDownbeat();
    p.state = GEODE_SECTION_DROP;
    GeodeSoundFrame dropped = p.next();
    dropped.drop = 1.0f;
    dropped.sectionChange = 1.0f;
    p.step(dropped);
    check(d.styleIntent() == foreseen, "the drop makes the very moment foreseen: its style was warm");
    const float letting = d.applyAxes(rest).knobBuild;
    check(d.lean() == 0.0f && letting > before.knobBuild + 0.05f && letting <= leant.knobBuild,
          "the drop takes the lean away at once, but the Build knob lets go over the drop's fade (" + std::to_string(letting) + ")");
    p.play(0.25f);
    const float half = d.applyAxes(rest).knobBuild;
    check(half < letting && half > before.knobBuild, "gliding down");
    p.play(0.3f);
    check(d.applyAxes(rest).knobBuild == before.knobBuild, "and home within half a second");
    p.toDownbeat();
    p.section = 6;
    p.step(p.next());

    // A build the tuning leaves alone turns no knob.
    Directed flat;
    flat.configure({1.0f, 41});
    Player q{flat, Song{"ionian", 0, 0.85f, 128.0f, 0.6f, 0.2f}};
    q.direct({1.0f, 41}, tuned("lean_build=0\n"), "first_style");
    q.play(16.0f);
    q.state = GEODE_SECTION_BUILD;
    q.play(6.0f);
    check(flat.applyAxes(rest).knobBuild == rest.knobBuild, "lean_build at 0: the Build knob stays");

    // No tempo: Form cannot be read, and the director asks nothing of a style's energy (as before energy was matched).
    Directed none;
    none.configure({1.0f, 41});
    Player n{none, Song{"ionian", 0, 0.85f, 128.0f, 0.6f, 0.2f}};
    n.direct({1.0f, 41}, nullptr, "first_style");
    const auto untimed = [&](float seconds) {
        for (const float end = n.t + seconds; n.t < end;) {
            GeodeSoundFrame f = n.next();
            f.bpm = 0.0f;
            f.beatConf = 0.0f;
            n.step(f);
        }
    };
    untimed(20.0f);
    n.state = GEODE_SECTION_BUILD;
    untimed(4.0f);
    check(none.sectionEnergy() < 0.0f && !none.energyLean().on() && !none.building() && none.foreseenDrop().kind == Kind::None,
          "no tempo: no energy asked, no build heard, nothing foreseen");
    untimed(80.0f);
    check(none.styleIntent().kind == Kind::Progress && none.styleIntent().energy < 0.0f, "and a long stretch's step is the plain one");

    // Auto Director off: nothing leans and nothing is foreseen.
    Directed off;
    off.configure({0.0f, 41});
    Player o{off, Song{"ionian", 0, 0.85f, 128.0f, 0.6f, 0.2f}};
    o.play(16.0f);
    o.state = GEODE_SECTION_BUILD;
    o.play(2.0f);
    check(!off.energyLean().on() && off.foreseenDrop().kind == Kind::None, "off: no lean, nothing foreseen");
}

void testStyleIntents() {
    using Kind = vd::StyleIntent::Kind;
    Directed d;
    d.configure({1.0f, 31});
    Player p{d, Song{"ionian", 0, 0.85f, 141.0f, 0.6f, 0.2f}};
    p.direct({1.0f, 31}, nullptr, "first_style");
    p.play(12.0f);
    check(d.commits() == 1 && d.styleIntent().kind == Kind::None, "the first look asks for no style");
    p.play(4.0f);
    newSection(p, 1);
    check(d.styleIntent().kind == Kind::Progress && d.styleIntent().from == "first_style" && d.styleIntent().progress, "a new section: the next along");
    const uint64_t firstDraw = d.styleIntent().draw;
    {
        // Another play of the same song draws its own (which entry a moment lands on, viz/director/DirectorStyle).
        Directed other;
        other.configure({1.0f, 32});
        Player o{other, Song{"ionian", 0, 0.85f, 141.0f, 0.6f, 0.2f}};
        o.direct({1.0f, 32}, nullptr, "first_style");
        o.play(16.0f);
        newSection(o, 1);
        check(other.styleIntent().kind == Kind::Progress && other.styleIntent().draw != firstDraw, "another play's moment draws anew");
    }
    p.style = "second_style";  // the shell switched
    p.play(8.0f);
    newSection(p, 0);
    check(d.styleIntent().kind == Kind::Return && d.styleIntent().remembered == "first_style" && d.styleIntent().step == 1 &&
              d.styleIntent().from == "second_style",
          "the first section returns: its own first style, one step on");
    check(d.styleIntent().draw != firstDraw, "each moment draws anew");
    p.style = "third_style";
    p.play(8.0f);
    newSection(p, 1);
    check(d.styleIntent().kind == Kind::Return && d.styleIntent().remembered == "second_style" && d.styleIntent().step == 1,
          "the second section remembers the style it was first shown on");
    p.play(8.0f);
    newSection(p, 0);
    check(d.styleIntent().remembered == "first_style" && d.styleIntent().step == 2, "and a section's returns count on");
    p.play(8.0f);
    Director::Look cut;
    dropSection(p, 5, cut);
    check(d.styleIntent().kind == Kind::Leap, "a first drop into a new section leaps");
    p.style = "drop_style";
    p.play(8.0f);
    newSection(p, 1);
    p.play(8.0f);
    dropSection(p, 5, cut);
    check(d.styleIntent().kind == Kind::Return && d.styleIntent().remembered == "drop_style" && d.styleIntent().step == 1,
          "the next drop returns to the last drop's style, one step on");

    Directed stay;
    stay.configure({1.0f, 31});
    Player q{stay, Song{"ionian", 0, 0.85f, 141.0f, 0.6f, 0.2f}};
    q.direct({1.0f, 31}, tuned("styles_progress=0\n"), "first_style");
    q.play(16.0f);
    newSection(q, 1);
    check(stay.styleIntent().kind == Kind::Progress && !stay.styleIntent().progress, "Styles progress off is said with the intent");

    // The long stretch, from its setting.
    Directed patient;
    patient.configure({1.0f, 31});
    Player r{patient, Song{"ionian", 0, 0.85f, 141.0f, 0.6f, 0.2f}};
    r.direct({1.0f, 31}, tuned("long_seconds=30\n"), "first_style");
    r.play(12.0f);
    const int first = patient.commits();
    r.play(32.0f);
    check(patient.commits() == first + 1 && patient.lastReason() == Director::Reason::Long && patient.styleIntent().kind == Kind::Progress,
          "a long stretch of 30 s, set so, steps on");
}

// The Auto Director's settings: a native table with each row's key, label, help, range and default; the
// saved text is read leniently and held to the table.
void testTuningTable() {
    const auto specs = vd::tuneSpecs();
    check(static_cast<int>(specs.size()) == vd::kTunes, "a row per setting");
    std::set<std::string> keys;
    for (const vd::TuneSpec& s : specs) {
        keys.insert(s.key);
        check(s.def >= s.min && s.def <= s.max && s.label[0] != '\0' && s.help[0] != '\0', std::string("a whole row: ") + s.key);
    }
    check(static_cast<int>(keys.size()) == vd::kTunes, "every key its own");
    const vd::Tuning blank = vd::parseTuning("");
    for (int i = 0; i < vd::kTunes; ++i) check(blank.v[static_cast<size_t>(i)] == specs[static_cast<size_t>(i)].def, "empty text is every default");
    check(blank[Tune::LeanSpeed] == 0.3f && blank[Tune::LeanCloser] == 0.4f && blank[Tune::LeanRough] == 0.25f && blank[Tune::LeanInBars] == 4.0f &&
              blank[Tune::LeanOutBars] == 1.0f && blank[Tune::GlideDrivenBars] == 0.25f && blank[Tune::GlideCalmBars] == 2.0f &&
              blank[Tune::LongSeconds] == 75.0f,
          "the defaults are the director's old numbers");
    const vd::Tuning t = vd::parseTuning("lean_speed=0.5\nunknown_row=3\nlean_closer=abc\n long_seconds = 999 \r\nlean_in_bars=3.4\nno equals\n");
    check(t[Tune::LeanSpeed] == 0.5f, "a row is read");
    check(t[Tune::LeanCloser] == blank[Tune::LeanCloser], "a bad number keeps the default");
    check(t[Tune::LongSeconds] == 240.0f, "held to its range");
    check(t[Tune::LeanInBars] == 3.0f, "snapped to its step");
    const std::string longest = "0." + std::string(geode::kMaxNumberChars - 2, '7');
    check(vd::parseTuning("lean_speed=" + longest)[Tune::LeanSpeed] == 7.0f / 9.0f, "the longest number text reads");
    check(vd::parseTuning("lean_speed=" + longest + "7")[Tune::LeanSpeed] == blank[Tune::LeanSpeed], "one longer keeps the default");
    const vd::Tuning again = vd::parseTuning(vd::tuningText(t));
    check(std::memcmp(&again, &t, sizeof(vd::Tuning)) == 0, "the saved text reads back the same");
    const int speed = static_cast<int>(Tune::LeanSpeed);
    check(vd::parseTuning(vd::tuningWith("", speed, 0.7f))[Tune::LeanSpeed] == 0.7f, "one row set, the rest kept");
    check(vd::tuningWith("lean_rough=0.6", -1, 0.1f) == vd::tuningText(vd::parseTuning("lean_rough=0.6")), "a row outside the table changes nothing");
    check(vd::valueText(blank, static_cast<int>(Tune::StylesProgress)) == "On" && vd::valueText(blank, static_cast<int>(Tune::LeanInBars)) == "4 bars",
          "a switch reads On or Off; bars read as bars");
    vd::setTuning("lean_speed=0.1");
    check((*vd::tuning())[Tune::LeanSpeed] == 0.1f, "process-wide: set");
    vd::setTuning("");
    check((*vd::tuning())[Tune::LeanSpeed] == blank[Tune::LeanSpeed], "and back to the defaults");
}

// A look lands on the bar: the first look on a downbeat, and a long stretch's new look on one too (past
// 75 s, when 32 bars of a slow song are longer).
void testLooksLandOnTheBar() {
    Directed d;
    d.configure({1.0f, 21});
    const Song slow{"ionian", 0, 0.85f, 77.0f, 0.6f, 0.2f};
    float t = 0.0f;
    bool firstOnBar = false;
    bool longOnBar = false;
    for (; t < 100.0f; t += kDt) {
        const GeodeSoundFrame f = frame(slow, t, kDt);
        const int before = d.commits();
        d.step(f, kDt);
        if (d.commits() == before) continue;
        if (d.lastReason() == Director::Reason::First) firstOnBar = f.downbeat > 0.0f;
        if (d.lastReason() == Director::Reason::Long) longOnBar = f.downbeat > 0.0f;
    }
    check(d.commits() == 2, "a first look and one long stretch in 100 s at 77 bpm");
    check(firstOnBar, "the first look lands on a downbeat");
    check(longOnBar, "and the long stretch's look too");
}

// A frame of `s` on a whole beat grid of `meter` beats a bar, as Rhythm reports one: the phases and the beat,
// downbeat and phrase triggers on the frames that cross them. `bar`: the bar in the phrase, 0..7.
GeodeSoundFrame gridFrame(const Song& s, int meter, float t, float dt, int& bar) {
    GeodeSoundFrame f = frame(s, t, dt);
    const float beat = 60.0f / s.bpm;
    const double beats = static_cast<double>(t) / beat;
    const long index = static_cast<long>(std::floor(beats));
    const float phase = static_cast<float>(beats - static_cast<double>(index));
    const long inBar = index % meter;
    bar = static_cast<int>((index / meter) % 8);
    f.beatPhase = phase;
    f.barPhase = (static_cast<float>(inBar) + phase) / static_cast<float>(meter);
    f.phrasePhase = (static_cast<float>(bar) + f.barPhase) / 8.0f;
    const bool crossed = std::floor(static_cast<double>(t - dt) / beat) < std::floor(beats);
    f.beat = crossed ? 1.0f : 0.0f;
    f.downbeat = crossed && inBar == 0 ? 1.0f : 0.0f;
    f.phrase = f.downbeat > 0.0f && bar == 0 ? 1.0f : 0.0f;
    return f;
}

// A new look waits for the phrase's first bar when it is near (Tune::PhraseNearBars, two bars): a long stretch
// that runs out on the seventh or eighth bar of a phrase lands on the next phrase instead, still on a downbeat, in
// 4/4 and in 3/4.
void testLooksWaitForANearPhrase() {
    const Song song{"ionian", 0, 0.85f, 128.0f, 0.6f, 0.2f};
    for (const int meter : {4, 3}) {
        int longs = 0;
        int onPhrase = 0;
        bool onBar = true;
        bool nearBar = false;
        for (const int longSeconds : {30, 35, 40, 45, 50, 55, 60}) {
            Directed d;
            const auto tuning = std::make_shared<const vd::Tuning>(vd::parseTuning("long_seconds=" + std::to_string(longSeconds)));
            d.configure({1.0f, 77}, tuning, "a");
            float t = 0.0f;
            for (; t < static_cast<float>(longSeconds) + 22.0f; t += kDt) {
                int bar = 0;
                const GeodeSoundFrame f = gridFrame(song, meter, t, kDt, bar);
                const int before = d.commits();
                d.step(f, kDt);
                if (d.commits() == before || d.lastReason() != Director::Reason::Long) continue;
                longs++;
                onBar = onBar && f.downbeat > 0.0f;
                nearBar = nearBar || bar >= 6;
                onPhrase += bar == 0 ? 1 : 0;
            }
        }
        const std::string in = meter == 4 ? " (4/4)" : " (3/4)";
        check(longs >= 7, "a long stretch's look in every run" + in);
        check(onBar, "each on a downbeat" + in);
        check(!nearBar, "never on the two bars before a phrase" + in);
        check(onPhrase > 0, "those wait for the phrase's first bar" + in);
    }
    // With the near bars set to 0, a look lands on the next downbeat as before.
    int longs = 0;
    bool nearBar = false;
    for (const int longSeconds : {30, 35, 40, 45, 50, 55, 60}) {
        Directed d;
        const auto tuning = std::make_shared<const vd::Tuning>(
            vd::parseTuning("phrase_near_bars=0\nlong_seconds=" + std::to_string(longSeconds)));
        d.configure({1.0f, 77}, tuning, "a");
        for (float t = 0.0f; t < static_cast<float>(longSeconds) + 22.0f; t += kDt) {
            int bar = 0;
            const GeodeSoundFrame f = gridFrame(song, 4, t, kDt, bar);
            const int before = d.commits();
            d.step(f, kDt);
            if (d.commits() == before || d.lastReason() != Director::Reason::Long) continue;
            longs++;
            nearBar = nearBar || bar >= 6;
        }
    }
    check(longs >= 7 && nearBar, "with no near bars a long stretch lands on any bar line");
}

// Spin (motionDrift) is the user's turn of a turning style (#1181): no look, however calm, and no axis
// moves it. A calm look used to turn it up by half again.
void testNeverSpins() {
    Emotion::State calm;
    calm.confidence = 0.9f;
    calm.energy = 0.1f;
    calm.gems[Emotion::kPeace] = 0.4f;
    calm.gems[Emotion::kNostalgia] = 0.3f;
    calm.gems[Emotion::kTranscendence] = 0.3f;
    Directed d;
    d.configure({1.0f, 13});
    Player p{d, Song{"aeolian", 9, 0.55f, 93.0f, 0.3f, 1.2f}, &calm};
    p.play(12.0f);
    check(d.commits() == 1 && d.weight() > 0.9f, "a calm look is in");
    for (float spin : {0.0f, 0.3f, 0.5f, 1.0f}) {
        SceneParams in;
        in.motionDrift = spin;
        check(d.apply(in).motionDrift == spin && d.applyAxes(in).motionDrift == spin, "the look leaves Spin as the user set it");
    }
}

// A held minor frame: the scale detector names A Aeolian once its fit is trusted (from `trusted` s), while the key
// already reads the relative major, C, with the clarity to be trusted from the start.
GeodeSoundFrame minorFrame(float t, float trusted) {
    GeodeSoundFrame f = frame(kSad, t, kDt);
    f.loudness = 0.7f;
    f.keyRoot = 0.0f;
    f.keyMajor = 0.6f;
    f.keyClarity = 0.5f;
    f.scaleFit = t < trusted ? 0.1f : 0.85f;
    return f;
}

// The first reading is not the relative major's: the feeling waits for the scale, so the first look of a minor
// song (about four seconds in) hears it sad.
void testFirstFeelingIsTheScale() {
    for (const float trusted : {0.3f, 0.6f, 0.9f}) {
        Emotion e;
        int first = -1;
        int firstRoot = -1;
        float t = 0.0f;
        for (; t < 4.0f; t += kDt) {
            e.step(minorFrame(t, trusted), kDt);
            if (first < 0 && e.state().scale >= 0) {
                first = e.state().scale;
                firstRoot = e.state().root;
            }
        }
        const std::string at = " (scale trusted at " + std::to_string(trusted) + " s)";
        check(first >= 0 && !Emotion::mode(first).majorThird && firstRoot == 9,
              "the first feeling is a minor mode on A, not the relative major" + at + ": " +
                  (first >= 0 ? geode::sound::scaleInfo(first).id : "none") + " on " + std::to_string(firstRoot));
        check(e.state().valence < 0.0f, "and reads sad by the first look (" + std::to_string(e.state().valence) + ")" + at);
    }
}

// A rival reading must hold a whole second in one run: runs broken by the committed reading do not add up.
void testHoldIsOneRun() {
    const Song x{"ionian", 0, 0.85f, 132.0f, 0.6f, 0.2f};
    const Song y{"aeolian", 9, 0.85f, 132.0f, 0.6f, 0.2f};
    Emotion e;
    float t = 0.0f;
    const auto play = [&](const Song& s, float seconds) {
        for (const float end = t + seconds; t < end; t += kDt) e.step(frame(s, t, kDt), kDt);
    };
    play(x, 5.0f);
    check(e.state().scale == scaleIndex("ionian"), "the first song's scale");
    play(y, 0.6f);
    play(x, 10.0f);
    play(y, 0.45f);
    check(e.state().scale == scaleIndex("ionian") && e.state().root == 0, "two broken runs of 0.6 and 0.45 s do not commit a new scale");
    play(y, 1.2f);
    check(e.state().scale == scaleIndex("aeolian") && e.state().root == 9, "a whole second in one run does");

    // An unsure reading (no trusted scale, no trusted key) breaks a run too: what comes after it starts counting again.
    Emotion u;
    t = 0.0f;
    const auto hear = [&](const Song& s, float seconds, bool sure) {
        for (const float end = t + seconds; t < end; t += kDt) {
            GeodeSoundFrame f = frame(s, t, kDt);
            if (!sure) {
                f.scaleFit = 0.05f;
                f.keyClarity = 0.05f;
            }
            u.step(f, kDt);
        }
    };
    hear(x, 5.0f, true);
    hear(y, 0.6f, true);
    hear(y, 0.2f, false);
    hear(y, 0.45f, true);
    check(u.state().scale == scaleIndex("ionian") && u.state().root == 0,
          "0.6 s of a rival, an unsure moment, then 0.45 s more do not commit it");
    hear(y, 0.7f, true);
    check(u.state().scale == scaleIndex("aeolian") && u.state().root == 9, "a whole second after the unsure moment does");
}

// With no trusted scale ever, the key alone primes the feeling, but only once it has held the same second as any
// rival: not on its first frame, and with no confidence before it lands.
void testKeyAlonePrimesAfterTheHold() {
    Emotion e;
    float landed = -1.0f;
    float before = 0.0f;
    int scaleBefore = -1;
    for (float t = 0.0f; t < 3.0f; t += kDt) {
        GeodeSoundFrame f = frame(kSad, t, kDt);
        f.scaleFit = 0.05f;  // the scale is never trusted
        f.keyRoot = 9.0f / 12.0f;
        f.keyMajor = 0.2f;
        f.keyClarity = 0.7f;
        e.step(f, kDt);
        if (landed < 0.0f && e.state().scale >= 0) landed = t;
        if (landed < 0.0f) {
            before = std::max(before, e.state().confidence);
            scaleBefore = std::max(scaleBefore, e.state().scale);
        }
    }
    check(landed >= 1.0f - 1e-3f && landed <= 1.0f + 3.0f * kDt,
          "the key-only reading lands after one second, not before (" + std::to_string(landed) + " s)");
    check(scaleBefore == -1 && before == 0.0f, "and the feeling has no confidence while it has no scale (" + std::to_string(before) + ")");
    check(e.state().scale == scaleIndex("aeolian") && e.state().root == 9, "A minor, as the key says");
    check(e.state().confidence > 0.1f, "then its confidence rises (" + std::to_string(e.state().confidence) + ")");
}

// Every frame is heard, the ones that move no time too (the frame after a clock restart, a still picture): its
// feeling, its events and its accents. Only what integrates time waits for a step.
void testStillFrameIsHeard() {
    Directed d;
    d.configure({1.0f, 42});
    float t = 0.0f;
    run(d, kHappy, 20.0f, t);
    const int commits = d.commits();
    Emotion::State handed = d.felt();
    handed.valence = -0.75f;
    handed.degreeAccent = 1.0f;
    handed.gems[Emotion::kSadness] += 0.1f;
    GeodeSoundFrame f = frame(kHappy, t, kDt);
    f.drop = 1.0f;
    d.Director::step(f, handed, 0.0f);
    check(d.commits() == commits + 1 && d.lastReason() == Director::Reason::Drop, "a drop on a frame with no time still cuts");
    check(std::memcmp(&d.emotion(), &handed, sizeof(Emotion::State)) == 0, "and the feeling is the one handed in");
    run(d, kHappy, 5.0f, t);
    f = frame(kHappy, t, kDt);
    f.sectionChange = 1.0f;
    d.Director::step(f, d.felt(), 0.0f);
    check(d.naming(), "a section event on one waits for its name");
}

// Verse, chorus, verse: Form's sections 0, 1, 0, the verse a return.
void verseChorusVerse(Player& p) {
    p.play(16.0f);
    newSection(p, 1);
    p.play(8.0f);
    newSection(p, 0);
    check(p.d.returned(), "the verse returns");
    p.play(8.0f);
}

// Form starting over (a seek, a track boundary, the mic's re-warm) numbers its sections afresh, and the engine's epoch
// says so. The old numbers mean nothing now, so the next section named is new, not a return, whatever id Form was in.
void testFormStartsOverForgets() {
    const Song song{"ionian", 0, 0.85f, 93.0f, 0.6f, 0.2f};
    {
        // In section 1: the id falls back to 0.
        Directed d;
        d.configure({1.0f, 77});
        Player p{d, song};
        verseChorusVerse(p);
        newSection(p, 1);
        check(d.returned(), "so does the chorus");
        p.play(8.0f);
        d.startOver();
        p.section = 0;
        p.play(8.0f);
        newSection(p, 1);
        check(!d.returned(), "after Form starts over, its section 1 is a new one");
    }
    {
        // In section 0, where Form's reset leaves it and where it names its first section: the id never moves.
        Directed d;
        d.configure({1.0f, 77});
        Player p{d, song};
        verseChorusVerse(p);
        d.startOver();
        p.play(12.0f);
        newSection(p, 1);
        check(!d.returned(), "a start over in section 0: the new song's section 1 is a new one, not the old chorus");
    }
}

// Paused, the renderer shows where the analysis stands (FrameReader::readStill): a section Form already named past the
// speaker shows its id with no section event, and the speaker's own id comes back on resume. That is not Form starting
// over (the epoch holds), so the song's sections stay, and the section, played, returns as it should.
void testPauseKeepsTheSections() {
    const Song song{"ionian", 0, 0.85f, 93.0f, 0.6f, 0.2f};
    Directed d;
    d.configure({1.0f, 77});
    Player p{d, song};
    verseChorusVerse(p);
    // Paused, ahead: the chorus is named at the head, its event not yet played.
    p.section = 1;
    p.play(3.0f);
    // Resumed: the verse plays out, then the chorus comes as played.
    p.section = 0;
    p.play(2.0f);
    newSection(p, 1);
    check(d.returned(), "after a pause across a pending section change, the chorus still returns");
}

// A frame that moves no time moves nothing that runs on time: not the lean, the arc, the glide, the presence, the
// switch's ease, nor the seconds heard and since the last look.
// With a song map the director plans from the whole song: the look is there at once, each section is decided on its
// first frame knowing whether it is back, a drop goes to its own section's look and is foreseen, a seek lands in the
// section's own look, and the sections outlive the engine starting over.
void testSongMapLeads() {
    namespace songmap = geode::viz::songmap;
    auto map = std::make_shared<songmap::Map>();
    map->durationMs = 150'000;
    const auto add = [&](int64_t ms, int id, float energy, float valence, bool drop, int64_t build) {
        songmap::Section s;
        s.startMs = ms;
        s.id = id;
        s.state = drop ? GEODE_SECTION_DROP : GEODE_SECTION_VERSE;
        s.energy = energy;
        s.drop = drop;
        s.buildMs = build;
        s.valence = valence;
        s.arousal = energy;
        s.gems[id == 1 ? Emotion::kPower : Emotion::kPeace] = 1.0f;
        map->sections.push_back(s);
    };
    add(0, 0, 0.4f, -0.3f, false, 0);
    add(30'000, 1, 1.0f, 0.7f, true, 22'000);
    add(60'000, 0, 0.4f, -0.3f, false, 60'000);
    add(90'000, 1, 1.0f, 0.7f, true, 80'000);
    add(120'000, 2, 0.5f, 0.0f, false, 120'000);

    Directed d;
    songmap::Follower place;
    d.configure({1.0f, 21}, nullptr, "aurora");
    using Kind = geode::viz::director::StyleIntent::Kind;
    int moments = 0;
    std::vector<double> at;
    std::vector<Kind> kinds;
    float drops[2] = {0.0f, 0.0f};
    bool foresaw = false;
    float dt = 1.0f / 60.0f;
    const auto run = [&](double from, double to) {
        for (double ms = from; ms < to; ms += 1000.0 * static_cast<double>(dt)) {
            GeodeSoundFrame f = frame(kSad, static_cast<float>(ms / 1000.0), dt);
            // What Form guesses meanwhile is not heard.
            f.sectionId = 5.0f;
            if (std::fmod(ms, 17'000.0) < 16.0) f.sectionChange = f.drop = 0.9f;
            const auto cue = place.at(map, ms);
            d.heard.step(f, dt);
            d.Director::step(f, d.felt(), dt, cue ? &*cue : nullptr);
            if (d.commits() != moments) {
                moments = d.commits();
                at.push_back(ms);
                kinds.push_back(d.commits() == 1 ? Kind::None : d.styleIntent().kind);
            }
            if (ms > 85'000.0 && ms < 85'020.0) {
                const auto next = d.foreseenDrop();
                foresaw = d.building() && next.kind == Kind::Return && next.drop;
            }
            if (std::fabs(ms - 45'000.0) < 9.0) drops[0] = d.arc();
            if (std::fabs(ms - 75'000.0) < 9.0) drops[1] = d.arc();
        }
    };
    run(0.0, 118'000.0);
    check(at.size() >= 4 && at.front() == 0.0, "the first look is there on the first frame");
    const auto decided = [&](double ms, Kind kind) {
        for (size_t i = 0; i < at.size(); ++i) {
            if (at[i] >= ms && at[i] < ms + 17.0) return kinds[i] == kind;
        }
        return false;
    };
    check(decided(30'000.0, Kind::Leap), "a new drop leaps to another family on its instant");
    check(decided(60'000.0, Kind::Return), "a section that is back is known on its first frame");
    check(decided(90'000.0, Kind::Return), "and so is a drop that is back");
    check(foresaw, "the drop is foreseen while the song builds to it, as the return it will be");
    bool strays = false;
    for (const double ms : at) {
        for (const double start : {30'000.0, 60'000.0, 90'000.0}) strays = strays || (ms > start - 8000.0 && ms < start - 20.0);
    }
    check(!strays, "no other look lands in the seconds before a section");
    check(drops[0] > 0.95f && drops[1] < 0.6f, "the arc is at its top in the song's peak and rests between");

    // A play entered past the start (a seek, an export of one passage) shows the section as the whole play does.
    const auto same = [](const Director::Look& a, const Director::Look& b) {
        return a.axes == b.axes && a.camSmooth == b.camSmooth && std::memcmp(&a.moves, &b.moves, sizeof a.moves) == 0;
    };
    Director whole, part, other;
    songmap::Follower wholeAt, partAt, otherAt;
    whole.configure({1.0f, 21});
    part.configure({1.0f, 21});
    other.configure({1.0f, 22});
    for (double ms = 0.0; ms < 92'000.0; ms += 1000.0 / 60.0) {
        const GeodeSoundFrame f = frame(kSad, static_cast<float>(ms / 1000.0), dt);
        const auto w = wholeAt.at(map, ms);
        whole.step(f, Emotion::State{}, dt, &*w);
        if (ms < 91'000.0) continue;
        const auto p = partAt.at(map, ms);
        const auto o = otherAt.at(map, ms);
        part.step(f, Emotion::State{}, dt, &*p);
        other.step(f, Emotion::State{}, dt, &*o);
    }
    check(same(whole.target(), part.target()), "a play entered in the middle has the look of the play from the start");
    check(whole.moment() == part.moment(), "and rolls its shuffles from the same moment");
    check(!same(whole.target(), other.target()), "another seed is another film of the same song");

    d.startOver();
    const int before = moments;
    run(10'000.0, 12'000.0);
    check(moments == before + 1 && kinds.back() == Kind::Return, "a seek lands in the section's own look, which outlives the engine starting over");
}

void testStillFrameMovesNoTime() {
    const Song song{"ionian", 0, 0.85f, 93.0f, 0.6f, 0.2f};
    Directed d;
    d.configure({1.0f, 21});
    Player p{d, song};
    p.phrases = true;
    p.play(12.0f);
    p.state = GEODE_SECTION_BUILD;
    newSection(p, 1);
    p.play(1.0f);
    p.state = GEODE_SECTION_DROP;  // the arc climbs to the peak; the lean lets go
    p.play(0.3f);
    const float arcBefore = d.arc();
    p.step(p.next());
    using A = geode::viz::DirectorTestAccess;
    const float lean = d.lean();
    const float arc = d.arc();
    check(arc != arcBefore, "mid-way: the arc still moving (" + std::to_string(arcBefore) + " to " + std::to_string(arc) + ")");
    const float glide = A::glide(d);
    const float presence = A::presence(d);
    const float amount = A::amount(d);
    const float heard = A::heard(d);
    const float since = A::sinceCommit(d);
    const Director::Look look = d.look();
    check(lean > 0.0f && lean < 1.0f && glide > 0.0f && glide < 1.0f && presence < 1.0f && amount < 1.0f,
          "mid-way: the lean, the glide, the presence and the switch still moving");
    GeodeSoundFrame f = p.next();
    f.downbeat = 0.0f;
    f.phrase = 0.0f;
    f.onset = 0.0f;
    d.Director::step(f, d.felt(), 0.0f);
    check(d.lean() == lean, "a step of 0 leaves the lean (" + std::to_string(d.lean() - lean) + ")");
    check(d.arc() == arc, "and the arc (" + std::to_string(d.arc() - arc) + ")");
    check(A::glide(d) == glide && sameLook(d.look(), look), "and the glide (" + std::to_string(A::glide(d) - glide) + ")");
    check(A::presence(d) == presence && A::amount(d) == amount, "and the presence and the switch's ease");
    check(A::heard(d) == heard, "and the seconds heard (" + std::to_string(A::heard(d) - heard) + ")");
    check(A::sinceCommit(d) == since, "and the seconds since the last look (" + std::to_string(A::sinceCommit(d) - since) + ")");
}
}  // namespace

int main() {
    testTable();
    testLiveFeeling();
    testFeelingIgnoresTheTempo();
    testPacing();
    testWeakEventsDecide();
    testNeverTouchesColour();
    testHeldBetweenDecisions();
    testNoTempoAssumed();
    testFeelingSurvivesTheSeed();
    testDeterministicAndOff();
    testNoStyleMomentWhenOff();
    testDialsStayInRange();
    testWeakDownbeatsCount();
    testLookCarriesAcrossPlays();
    testLongStretchStepsTheStyle();
    testAxesAtRestChangeNothing();
    testAxesTurnTowardTheEnds();
    testAxesAddToTheSlider();
    testAxesLeaveTheSliderRoom();
    testAxesScaleTheCamera();
    testNoLookTwistsEveryStyle();
    testAxesNeverHoldThePictureTwisted();
    testSectionsGrowWhenTheyReturn();
    testGrowth();
    testUnnamedSectionStillLands();
    testDropsReturnToTheirSection();
    testFeelingPicksTheGlide();
    testBuildLeansIn();
    testSongArc();
    testLeanAndArcGlideWithNoTempo();
    testStyleIntents();
    testEnergyAndTheDropShow();
    testTuningTable();
    testLooksLandOnTheBar();
    testLooksWaitForANearPhrase();
    testNeverSpins();
    testFirstFeelingIsTheScale();
    testHoldIsOneRun();
    testKeyAlonePrimesAfterTheHold();
    testStillFrameIsHeard();
    testFormStartsOverForgets();
    testPauseKeepsTheSections();
    testStillFrameMovesNoTime();
    testSongMapLeads();
    if (failures) {
        std::printf("director_test: %d failed\n", failures);
        return 1;
    }
    std::printf("director_test: all passed\n");
    return 0;
}
