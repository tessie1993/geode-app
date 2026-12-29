// Host test of the scene params resolver (viz/resolver/Resolver), the chain as a whole rather than each stage
// alone: that a reaction route moves on top of the director's look, that reduced motion is applied exactly once,
// that a resolver given explicit engine settings never hears the process
// globals, that an export's settings latch (viz/resolver/EngineSettings, #350) holds its pin while the globals flip
// and decides the export's director as the free-taste rule says, that two resolvers given the same inputs
// give the same bits over 600 frames, and that no stage can push the luminance past safety::apply, which
// runs last. Behaviour, not golden numbers: the stages' own maths is pinned by viz_math_test and director_test.
// Then, for #528's mutants: parity with the old chain (main's Renderer::resolveParams before #344) bit for
// bit over seeded random setups, the preset morph and param fade by hand-worked frames, the style moments, disabled stages as exact identity, and live beside export.
// Built by CI (.github/workflows/android.yml, "Native host tests") with core/viz/resolver/Resolver.cpp,
// core/viz/resolver/EngineSettings.cpp, core/sound/*.cpp and the GL-free stage sources it links (no GL header anywhere).
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <limits>
#include <memory>
#include <random>
#include <string>
#include <vector>

#include "sound/PlayerSignals.hpp"
#include "viz/resolver/Resolver.hpp"
#include "sound/Harmony.hpp"
#include "viz/director/Director.hpp"
#include "viz/panel/ParamRandomizer.hpp"
#include "viz/modulation/Slew.hpp"
#include "viz/modulation/Reactions.hpp"
#include "viz/modulation/VisualSafety.hpp"

using geode::signal::EngineSettings;
using geode::signal::Resolver;
using geode::signal::StyleContext;
using geode::viz::LfoTarget;
using geode::viz::ReactionEngine;
using geode::viz::ReactRoute;
using geode::viz::ReactSource;
using geode::viz::SceneParams;
namespace safety = geode::viz::safety;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL %s\n", what.c_str());
        ++failures;
    }
}

constexpr float kDt = 1.0f / 60.0f;
const std::string kStyle = "neon_chrome_sea";
const std::string kOtherStyle = "glow_vortex";

int scaleIndex(const char* id) {
    for (int i = 0; i < geode::sound::scaleCount(); ++i) {
        if (std::strcmp(geode::sound::scaleInfo(i).id, id) == 0) return i;
    }
    std::printf("no scale %s\n", id);
    std::exit(1);
}

// A steady, loud, major song at 132 bpm (director_test's happy song), with a kick on every onset so the
// envelopes and the reactions all have something to hear.
GeodeSoundFrame frame(float t) {
    GeodeSoundFrame f{};
    f.loudness = 0.85f;
    f.level = 0.6f;
    f.drive = 0.8f;  // a loud, dense song: full reach
    f.scale = static_cast<float>(scaleIndex("ionian"));
    f.scaleRoot = 0.0f;
    f.scaleFit = 0.8f;
    f.keyRoot = 0.0f;
    f.keyClarity = 0.7f;
    f.keyMajor = 1.0f;
    f.bpm = 132.0f;
    f.beatConf = 0.8f;
    f.centroid = 0.6f;
    f.energyTrend = 0.5f;
    f.tension = 0.15f;
    const float phase = std::fmod(t, 0.2f);
    const bool hit = phase < kDt;
    f.onset = hit ? 1.0f : 0.0f;
    f.onsetEnv = std::exp(-phase / 0.08f);
    f.bass = 1.0f + 1.5f * f.onsetEnv;
    f.bassAtt = f.bass;
    f.mid = f.midAtt = 1.0f;
    f.treble = f.trebleAtt = 1.0f;
    f.vol = f.volAtt = 1.0f;
    f.low = std::min(1.0f, 0.4f + 0.6f * f.onsetEnv);
    f.middle = 0.5f;
    f.high = 0.4f;
    const float beat = 60.0f / f.bpm;
    f.downbeat = std::fmod(t, beat * 4.0f) < kDt ? 1.0f : 0.0f;
    // A melody: one note per beat, walking the scale.
    const int step = static_cast<int>(t / beat);
    static constexpr int kMelody[] = {0, 2, 4, 5, 7, 9, 11, 12};
    const int note = kMelody[step % 8];
    f.pitchClass = static_cast<float>(note % 12) / 12.0f;
    f.pitchHeight = 0.4f + 0.02f * static_cast<float>(note);
    f.pitch = 60.0f + static_cast<float>(note);
    f.pitchConfidence = 0.8f;
    f.noteChange = std::fmod(t, beat) < kDt ? 1.0f : 0.0f;
    for (int i = 0; i < 12; ++i) f.chromaFast[i] = 0.2f;
    f.chromaFast[0] = 1.0f;
    return f;
}

StyleContext style(const std::string& id, bool /*switched: a style change no longer reaches the chain*/) {
    StyleContext s;
    s.id = &id;
    return s;
}

using Wire = std::array<float, SceneParams::kFieldCount>;
Wire wire(const SceneParams& p) {
    Wire w{};
    p.toWire(w.data());
    return w;
}
bool sameBits(const Wire& a, const Wire& b) { return std::memcmp(a.data(), b.data(), sizeof(float) * a.size()) == 0; }

ReactRoute route(ReactSource source, LfoTarget target, float amount) {
    ReactRoute r;
    r.enabled = true;
    r.source = source;
    r.target = target;
    r.amount = amount;
    return r;
}

// The director's look under a reaction route (base plus modulation): the look moves the camera's smoothing and leaves
// the saturation the preset's, and the route shows on top of it, on its target alone.
void testOrder() {
    EngineSettings s;
    s.director = {1.0f, 42};
    auto plain = std::make_unique<Resolver>();
    auto routed = std::make_unique<Resolver>();
    std::array<ReactRoute, ReactionEngine::kRoutes> routes{};
    routes[0] = route(ReactSource::Level, LfoTarget::Saturation, 0.6f);
    routed->setReactionRoutes(routes);
    const SceneParams requested;
    float t = 0.0f;
    float moved = 0.0f;
    bool lookInPlace = true;
    bool onlyItsTarget = true;
    const int frames = static_cast<int>(40.0f / kDt);
    for (int i = 0; i < frames; ++i, t += kDt) {
        const GeodeSoundFrame f = frame(t);
        const StyleContext st = style(kStyle, i == 0);
        const SceneParams& a = plain->step(requested, f, kDt, s, st).params;
        SceneParams b = routed->step(requested, f, kDt, s, st).params;
        if (t >= 38.0f) {
            moved = std::max(moved, std::fabs(b.saturation - a.saturation));
            lookInPlace = lookInPlace && a.camSmooth != requested.camSmooth && a.saturation == requested.saturation;
            b.saturation = a.saturation;
            onlyItsTarget = onlyItsTarget && sameBits(wire(a), wire(b));
        }
    }
    check(plain->director().commits() >= 1 && plain->director().weight() > 0.9f, "the director is fully in");
    check(lookInPlace, "the director's look reaches the final params, and leaves the saturation the preset's");
    check(moved > 0.1f, "a route moves on top of the director (peak " + std::to_string(moved) + ")");
    check(onlyItsTarget, "and on its target alone: the look under it stands");
}

// A style with links of its own plays them and none of the routes its id is dealt; one whose links only rest, or move
// nothing but its particles, keeps the routes.
void testLinksInPlaceOfRoutes() {
    const EngineSettings s;
    std::array<ReactRoute, ReactionEngine::kRoutes> routes{};
    routes[0] = route(ReactSource::Level, LfoTarget::Zoom, 0.6f);
    std::string why;
    const auto playing = geode::viz::nodes::StyleLinks::load(
        R"({"format":"geode-sound-nodes","version":1,"nodes":[{"id":"n","type":"constant","value":0},{"id":"o","type":"out","in":"n","target":"warp"}]})", {}, &why);
    check(playing != nullptr, "the links load: " + why);
    if (playing == nullptr) return;
    const auto resting = geode::viz::nodes::StyleLinks::resting({});
    const auto particles = geode::viz::nodes::StyleLinks::load(
        R"({"format":"geode-sound-nodes","version":1,"nodes":[{"id":"n","type":"constant","value":0},{"id":"o","type":"out","in":"n","target":"sparks.rate"}]})",
        {{.name = "sparks.rate"}}, &why);
    check(particles != nullptr, "links of particles load: " + why);
    const auto zooms = [&](const geode::viz::nodes::StyleLinks* links) {
        auto r = std::make_unique<Resolver>();
        r->setReactionRoutes(routes);
        const SceneParams requested;
        float most = 0.0f;
        for (int i = 0; i < 300; ++i) {
            StyleContext st = style(kStyle, i == 0);
            st.links = links;
            most = std::max(most, std::fabs(r->step(requested, frame(static_cast<float>(i) * kDt), kDt, s, st).params.zoom - requested.zoom));
        }
        return most;
    };
    check(zooms(nullptr) > 0.01f && zooms(resting.get()) > 0.01f, "a style without links plays the routes it is dealt");
    check(zooms(playing.get()) == 0.0f, "one with links plays those and not the routes");
    check(zooms(particles.get()) > 0.01f, "one whose links move only its particles keeps the routes");
}

// The owner's two rules, held on the whole chain with Auto on.
//
// "No colour narrowing": every colour param the scene is drawn with is the one asked for, through a
// song with kicks, a melody, a drop and a new section.
//
// "No hardcoded reactions": with no route set and the Motion dials at 0, the params do not hear the
// frame at all. Two resolvers get the same feeling and the same decisions (key, sections, a drop) but
// one hears drums, a melody, a build and chord changes and the other a flat tone: their params are equal
// bit for bit. One reaction route of the style's DNA is what makes the picture move.
GeodeSoundFrame flat(float t) {
    GeodeSoundFrame f = frame(t);
    f.onset = f.onsetEnv = 0.0f;
    f.bass = f.bassAtt = 1.0f;
    f.low = 0.5f;
    f.pitchClass = 0.0f;
    f.pitchHeight = 0.5f;
    f.pitch = 60.0f;
    f.noteChange = 0.0f;
    return f;
}

GeodeSoundFrame busy(float t, int i) {
    GeodeSoundFrame f = frame(t);
    f.kick = f.onset;
    f.kickEnv = f.onsetEnv;
    f.snare = i % 24 == 12 ? 1.0f : 0.0f;
    f.snareEnv = f.snare;
    f.hat = i % 6 == 0 ? 0.7f : 0.0f;
    f.kickRandom = 0.37f * static_cast<float>(i % 7);
    f.interval = i % 2 == 0 ? 0.6f : -0.2f;
    f.harmonicChange = i % 150 == 75 ? 0.8f : 0.0f;
    f.buildUp = static_cast<float>(i % 600) / 600.0f;
    f.tension = 0.5f + 0.4f * std::sin(0.01f * static_cast<float>(i));
    f.intensity = 0.5f + 0.5f * std::sin(0.02f * static_cast<float>(i));
    f.stereoWidth = 0.6f;
    f.stereoPan = 0.5f * std::sin(0.03f * static_cast<float>(i));
    f.treble = f.trebleAtt = 1.0f + 0.8f * std::fabs(std::sin(0.2f * static_cast<float>(i)));
    f.mid = f.midAtt = 1.0f + 0.6f * std::fabs(std::sin(0.13f * static_cast<float>(i)));
    f.vol = f.volAtt = 1.0f + 0.5f * f.onsetEnv;
    f.hardCut = i % 400 == 399 ? 1.0f : 0.0f;
    f.presence = 1.0f;
    return f;
}

void testNoColourNarrowingNoFixedReactions() {
    EngineSettings s;
    s.director = {1.0f, 42};
    SceneParams requested;
    requested.palette = 6;
    requested.hueRange = 0.7f;
    requested.saturation = 0.6f;
    requested.brightness = 1.1f;
    requested.temperature = -0.2f;
    requested.contrast = 0.9f;
    requested.colorShift = 0.15f;
    requested.motionHue = 0.0f;
    requested.paletteStop0 = 0x2244FF;
    requested.paletteStop1 = 0xFF8800;
    requested.paletteStop2 = 0x10E0A0;
    requested.paletteShift = 0.2f;
    static const char* const kColour[] = {"palette", "paletteBaseOverride", "paletteRangeOverride", "hueRange", "saturation",
                                          "brightness", "temperature", "contrast", "colorShift",
                                          "paletteStop0", "paletteStop1", "paletteStop2", "paletteShift"};
    geode::sound::Emotion::State feeling;
    feeling.valence = 0.5f;
    feeling.energy = 0.8f;
    feeling.tension = 0.4f;
    feeling.confidence = 0.9f;
    feeling.gems[geode::sound::Emotion::kJoy] = 0.6f;
    feeling.gems[geode::sound::Emotion::kPower] = 0.4f;

    auto coloured = std::make_unique<Resolver>();
    std::string strayed;
    const int frames = static_cast<int>(40.0f / kDt);
    float t = 0.0f;
    for (int i = 0; i < frames; ++i, t += kDt) {
        GeodeSoundFrame f = busy(t, i);
        if (i == 1200) f.drop = 1.0f;
        if (i == 1800) f.sectionChange = 1.0f;
        const SceneParams& p = coloured->step(requested, f, kDt, s, style(kStyle, i == 0), &feeling).params;
        for (const char* name : kColour) {
            if (strayed.empty() && p.get(name) != requested.get(name)) strayed = name;
        }
    }
    check(coloured->director().commits() >= 3 && coloured->director().weight() > 0.9f, "the director decided, at the drop and the section too");
    check(strayed.empty(), "with Auto on every colour param is the one asked for (strayed: " + strayed + ")");

    SceneParams still = requested;
    still.motionAmount = still.motionBreath = still.motionDrift = still.motionHue = 0.0f;
    for (const bool routed : {false, true}) {
        auto heard = std::make_unique<Resolver>();
        auto deaf = std::make_unique<Resolver>();
        if (routed) {
            std::array<ReactRoute, ReactionEngine::kRoutes> routes{};
            routes[0] = route(ReactSource::Bass, LfoTarget::Zoom, 0.6f);
            heard->setReactionRoutes(routes);
            deaf->setReactionRoutes(routes);
        }
        bool same = true;
        std::string moved;
        t = 0.0f;
        for (int i = 0; i < frames; ++i, t += kDt) {
            GeodeSoundFrame a = busy(t, i);
            GeodeSoundFrame b = flat(t);
            // The decisions are the same in both: the hard cut, the drop and the section are what a look is made at.
            b.hardCut = a.hardCut;
            if (i == 1200) a.drop = b.drop = 1.0f;
            if (i == 1800) a.sectionChange = b.sectionChange = 1.0f;
            const Resolver::Frame& fa = heard->step(still, a, kDt, s, style(kStyle, i == 0), &feeling);
            const Resolver::Frame& fb = deaf->step(still, b, kDt, s, style(kStyle, i == 0), &feeling);
            if (!sameBits(wire(fa.params), wire(fb.params))) {
                if (same) {
                    for (const auto& spec : SceneParams::schema()) {
                        if (fa.params.get(spec.name) != fb.params.get(spec.name)) moved += std::string(spec.name) + " ";
                    }
                }
                same = false;
            }
            same = same && std::memcmp(&fa.cameraMoves, &fb.cameraMoves, sizeof(fa.cameraMoves)) == 0;
        }
        if (routed) {
            check(!same && moved == "zoom ", "a reaction route is what moves the picture, and only its target (moved: " + moved + ")");
        } else {
            check(heard->director().commits() >= 3, "the director decided through it");
            check(same, "with no route and the Motion dials at 0 no param hears the drums, the melody or a build (moved: " + moved + ")");
        }
    }
}

// Reduced motion scales the forward speeds once, by kReducedMotionScale (0.4), never 0.4 x 0.4.
void testReducedMotionOnce() {
    EngineSettings off;
    EngineSettings on;
    on.reducedMotion = true;
    auto a = std::make_unique<Resolver>();
    auto b = std::make_unique<Resolver>();
    SceneParams requested;
    requested.camFly = 1.0f;
    requested.endlessZoomSpeed = 1.0f;
    float t = 0.0f;
    bool once = true;
    for (int i = 0; i < 300; ++i, t += kDt) {
        const GeodeSoundFrame f = frame(t);
        const StyleContext st = style(kStyle, i == 0);
        const SceneParams& pa = a->step(requested, f, kDt, off, st).params;
        const SceneParams& pb = b->step(requested, f, kDt, on, st).params;
        once = once && pa.camFly > 0.0f && pa.endlessZoomSpeed > 0.0f &&
               std::fabs(pb.camFly - pa.camFly * safety::kReducedMotionScale) < 1e-6f &&
               std::fabs(pb.endlessZoomSpeed - pa.endlessZoomSpeed * safety::kReducedMotionScale) < 1e-6f;
    }
    check(once, "reduced motion scales the fly-through and the dive exactly once");
}

// A rich setup, so every stage runs: the director and the reaction routes.
EngineSettings richSettings() {
    EngineSettings s;
    s.director = {1.0f, 7};
    return s;
}

void configureRich(Resolver& r) {
    std::array<ReactRoute, ReactionEngine::kRoutes> routes{};
    routes[0] = route(ReactSource::Bass, LfoTarget::Twist, 0.6f);
    routes[1] = route(ReactSource::Level, LfoTarget::Bloom, 0.5f);
    r.setReactionRoutes(routes);
}

// A resolver hears only the settings it is given: flipping every process global between frames changes
// nothing in a run against one where they never moved.
void testPinnedAgainstGlobals() {
    const EngineSettings s = richSettings();
    const SceneParams requested;
    std::vector<Wire> calm;
    {
        auto r = std::make_unique<Resolver>();
        configureRich(*r);
        float t = 0.0f;
        for (int i = 0; i < 600; ++i, t += kDt) calm.push_back(wire(r->step(requested, frame(t), kDt, s, style(kStyle, i == 0)).params));
    }
    auto r = std::make_unique<Resolver>();
    configureRich(*r);
    float t = 0.0f;
    bool same = true;
    for (int i = 0; i < 600; ++i, t += kDt) {
        geode::viz::director::setGlobal(i % 2 != 0, i % 2 == 0 ? 0.0f : 1.0f, static_cast<uint64_t>(i));
        same = same && sameBits(calm[static_cast<size_t>(i)], wire(r->step(requested, frame(t), kDt, s, style(kStyle, i == 0)).params));
    }
    geode::viz::director::setGlobal(false, 0.0f, 0);
    check(same, "changing the process globals mid-run never reaches a resolver's frames");
}

// An export's director (#350), the rule: off with the switch
// off; Pro and the trial throughout; free throughout only when the whole export fits the free taste (60 s),
// else not at all. Never the live amount, and always the play's seed.
void testDirectorForExport() {
    namespace director = geode::viz::director;
    check(director::kFreeTasteMs == 60'000, "the free taste is a minute");
    bool off = true;
    for (bool entitled : {false, true})
        for (long long ms : {0LL, 30'000LL, 60'000LL, 300'000LL}) off = off && director::forExport(false, 9, entitled, ms).amount == 0.0f;
    check(off, "the switch off directs no export, Pro or free, short or long");
    check(director::forExport(true, 9, true, 300'000).amount == 1.0f, "Pro and the trial direct a long export throughout");
    check(director::forExport(true, 9, false, 0).amount == 1.0f, "free directs an empty export");
    check(director::forExport(true, 9, false, 60'000).amount == 1.0f, "free directs an export of exactly the taste");
    check(director::forExport(true, 9, false, 60'001).amount == 0.0f, "free does not direct an export a millisecond past the taste");
    check(director::forExport(true, 9, false, 300'000).amount == 0.0f, "free does not direct a long export");
    check(director::forExport(true, 0xDEADBEEFull, true, 1).seed == 0xDEADBEEFull, "an export keeps the play's seed");

    // The live amount (was the shell's AutoDirectorPolicy.amount): off is off for everyone; entitled directs
    // the whole song and any source; free gets the first minute only while the player plays.
    bool liveOff = true;
    for (bool entitled : {false, true})
        for (bool playing : {false, true}) liveOff = liveOff && director::liveAmount(false, entitled, 0, playing) == 0.0f;
    check(liveOff, "the switch off drives no live look, entitled or free, playing or not");
    check(director::liveAmount(true, true, 600'000, true) == 1.0f, "Pro and the trial direct the whole song");
    check(director::liveAmount(true, true, 0, false) == 1.0f, "Pro and the trial keep directing the mic and other apps' audio");
    check(director::liveAmount(true, false, 0, true) == 1.0f, "free directs the start of a song");
    check(director::liveAmount(true, false, director::kFreeTasteMs - 1, true) == 1.0f, "free directs up to the last millisecond of the taste");
    check(director::liveAmount(true, false, director::kFreeTasteMs, true) == 0.0f, "free is not directed from the end of the taste");
    check(director::liveAmount(true, false, 0, false) == 0.0f, "free gets no taste when the player is not the source");
    check(director::liveAmount(true, false, -1, true) == 0.0f, "free gets no taste from a position before the song");
}

// The song playing now, analysed ahead: the director drives nothing without it.
geode::viz::songmap::MapPtr analysedSong() {
    auto map = std::make_shared<geode::viz::songmap::Map>();
    map->durationMs = 300'000;
    for (int i = 0; i < 4; ++i) {
        geode::viz::songmap::Section s;
        s.startMs = 30'000 * i;
        s.id = i % 2;
        s.energy = i % 2 == 0 ? 0.3f : 0.9f;
        s.valence = i % 2 == 0 ? -0.4f : 0.6f;
        s.gems.fill(1.0f / 9.0f);
        map->sections.push_back(s);
    }
    return map;
}

// The director works from an analysed track only: live, the one the app's own player plays; in an export, its own.
void testDirectorNeedsTheSong() {
    using geode::signal::SettingsLatch;
    namespace director = geode::viz::director;
    namespace songmap = geode::viz::songmap;
    namespace player = geode::sound::player;
    const songmap::MapPtr song = analysedSong();
    director::setGlobal(true, 1.0f, 5);
    SettingsLatch live;
    check(live.latch(false).director.amount == 0.0f, "a track not analysed yet is not directed");
    songmap::setLive(song);
    check(live.latch(false).director.amount == 0.0f, "nor one whose place in it is not known");
    songmap::tell(31'000.0, false, 1.0f);
    const EngineSettings on = live.latch(false);
    check(on.director.amount == 1.0f && on.songMap == song && on.songMs == 31'000.0, "an analysed one is, from where it is");
    player::setPlayerIsSource(false);
    check(live.latch(false).director.amount == 0.0f, "another app's audio is not the player's track");
    player::setPlayerIsSource(true);
    player::setMicSource(player::GainSource::kMic);
    check(live.latch(false).director.amount == 0.0f, "nor is the mic while the player stands");
    songmap::tell(31'000.0, true, 1.0f);
    check(live.latch(false).director.amount == 1.0f, "a mic layered over the playing track leaves it directed");
    player::setMicSource(player::GainSource::kNone);

    SettingsLatch pinned;
    pinned.pinSong(song, 1000);
    check(live.latch(false).songMs >= 31'000.0 && !pinned.pinned(), "a latch that is not pinned takes no song");
    pinned.pinForExport(true, 10'000);
    check(pinned.latch(false, 1.0).director.amount == 0.0f, "an export of a track not analysed is not directed, whatever plays");
    pinned.pinSong(song, 40'000);
    pinned.pinSeed(99);
    songmap::setLive(nullptr);
    const EngineSettings e = pinned.latch(false, 2.5);
    check(e.director.amount == 1.0f && e.songMap == song && e.songMs == 42'500.0, "an export hears its own song from where its range is");
    check(e.director.seed == 99 && pinned.directorSeed() == 99, "and can be another play of it");
    director::setGlobal(false, 0.0f, 0);
}

// A pinned latch (an export, #350) keeps the director it was pinned with while the process globals flip each frame;
// a live latch follows them. Reduced motion is the renderer's own and passes through either way.
void testLatchPinnedAgainstGlobals() {
    using geode::signal::SettingsLatch;
    namespace director = geode::viz::director;
    const auto song = analysedSong();
    geode::viz::songmap::setLive(song);
    geode::viz::songmap::tell(1000.0, true, 1.0f);
    // The live free taste has run out (amount 0), but a 30 s free export is still directed throughout.
    director::setGlobal(true, 0.0f, 42);
    SettingsLatch pinned;
    check(!pinned.pinned(), "a latch starts live");
    pinned.pinForExport(false, 30'000);
    check(pinned.pinned(), "pinForExport pins the latch");
    pinned.pinSong(song, 0);
    SettingsLatch live;
    bool held = true;
    bool followed = true;
    for (int i = 0; i < 120; ++i) {
        director::setGlobal(i % 2 != 0, i % 2 == 0 ? 0.0f : 1.0f, static_cast<uint64_t>(i + 100));
        const bool reduced = i % 2 == 0;
        const EngineSettings p = pinned.latch(reduced);
        held = held && p.director.amount == 1.0f && p.director.seed == 42 && p.reducedMotion == reduced;
        const EngineSettings l = live.latch(reduced);
        followed = followed && l.director.amount == (i % 2 == 0 ? 0.0f : 1.0f) &&
                   l.director.seed == static_cast<uint64_t>(i + 100) && l.reducedMotion == reduced;
    }
    director::setGlobal(false, 0.0f, 0);
    check(held, "a pinned latch never hears the process globals again");
    check(followed, "a live latch follows the process globals every frame");

    // A pinned free export longer than the taste is not directed, whatever the live amount says.
    director::setGlobal(true, 1.0f, 7);
    SettingsLatch longFree;
    longFree.pinForExport(false, 120'000);
    longFree.pinSong(song, 0);
    check(longFree.latch(false).director.amount == 0.0f, "a free export past the taste is not directed, even mid-taste live");
    director::setGlobal(false, 0.0f, 0);
    geode::viz::songmap::setLive(nullptr);
}

// Same inputs, same bits: params and camera moves, over 600 frames
// with a style switch halfway.
void testDeterministic() {
    const EngineSettings s = richSettings();
    auto a = std::make_unique<Resolver>();
    auto b = std::make_unique<Resolver>();
    configureRich(*a);
    configureRich(*b);
    SceneParams requested;
    requested.paramFadeSec = 0.5f;
    float t = 0.0f;
    bool same = true;
    int moments = 0;
    geode::sound::Emotion feeling;
    for (int i = 0; i < 600; ++i, t += kDt) {
        GeodeSoundFrame f = frame(t);
        if (i == 400) f.sectionChange = 1.0f;
        if (i == 300) requested.zoom = 1.6f;
        const std::string& id = i < 300 ? kStyle : kOtherStyle;
        const StyleContext st = style(id, i == 0 || i == 300);
        feeling.step(f, kDt);
        const Resolver::Frame& fa = a->step(requested, f, kDt, s, st, &feeling.state());
        const Resolver::Frame& fb = b->step(requested, f, kDt, s, st, &feeling.state());
        moments += fa.styleMoments;
        same = same && sameBits(wire(fa.params), wire(fb.params)) && fa.styleMoments == fb.styleMoments &&
               std::memcmp(&fa.cameraMoves, &fb.cameraMoves, sizeof(fa.cameraMoves)) == 0;
    }
    check(same, "two resolvers given the same inputs give bit-identical frames over 600 frames");
    check(a->director().commits() >= 1, "the director decided (moments this run: " + std::to_string(moments) + ")");
}

// Every stage pushes the luminance up as hard as it can; the clamp still holds, because it runs last.
void testSafetyLast() {
    EngineSettings s;
    s.director = {1.0f, 3};
    auto r = std::make_unique<Resolver>();
    std::array<ReactRoute, ReactionEngine::kRoutes> routes{};
    routes[0] = route(ReactSource::Level, LfoTarget::Brightness, 2.0f);
    routes[1] = route(ReactSource::Bass, LfoTarget::Intensity, 2.0f);
    routes[2] = route(ReactSource::BassAtt, LfoTarget::Bloom, 2.0f);
    r->setReactionRoutes(routes);
    SceneParams requested;
    requested.brightness = 3.0f;
    requested.intensity = 3.0f;
    requested.contrast = 3.0f;
    requested.bloom = 2.0f;
    const float top = 1.0f + safety::kMaxFlashDepth + 1e-6f;
    float t = 0.0f;
    bool held = true;
    for (int i = 0; i < 600; ++i, t += kDt) {
        const SceneParams& p = r->step(requested, frame(t), kDt, s, style(kStyle, i == 0)).params;
        held = held && p.brightness <= top && p.intensity <= top && p.contrast <= top &&
               p.bloom <= safety::kMaxBloom + 1e-6f &&
               p.brightness >= 0.0f && p.intensity >= 0.0f && p.contrast >= 0.0f;
    }
    check(held, "no stage pushes brightness, intensity, contrast or bloom past safety::apply");
}

// ---- The chain against its own spec (tests for #528) ------------------------------------------------------
// Each case below names the mutants of viz/resolver/Resolver.cpp it kills. Expected values come from hand-worked
// literals, the safety module's published caps, or the old chain as it stood in Renderer::resolveParams
// on main before #344 (the move this PR makes); never from the resolver itself.

namespace viz = geode::viz;

// A seeded source of raw mt19937 output (its sequence is fixed by the standard; no distribution is used,
// since those differ between standard libraries).
struct Rng {
    std::mt19937 g;
    explicit Rng(std::uint32_t seed) : g(seed) {}
    std::uint32_t raw() { return static_cast<std::uint32_t>(g()); }
    std::uint64_t raw64() {
        const std::uint64_t hi = raw();
        return (hi << 32) ^ raw();
    }
    float unit() { return static_cast<float>(raw() >> 8) * (1.0f / 16777216.0f); }  // [0, 1)
    float range(float lo, float hi) { return lo + (hi - lo) * unit(); }
    int below(int n) { return static_cast<int>(raw() % static_cast<std::uint32_t>(n)); }
    bool coin() { return (raw() & 1u) != 0u; }
};

// The per-frame chain as Renderer::resolveParams ran it before #344, the stages called in that order on
// stages of its own, less what changed since: the owner's rules took out the director's palette and routes, the
// note layer's params, the note and motion stages and every stage a user set by hand; the director's axes came in after
// its look; the camera's moves are director.moves(); the matrix hears the feeling the director heard. The
// parity property below holds the resolver to it bit for bit.
struct OldChain {
    viz::ReactionEngine reactions;
    viz::Director director;
    int directorCommitsSeen = 0;
    SceneParams displayedParams;
    float morphFadeSec = 0.0f;
    float morphRemainSec = 0.0f;
    SceneParams params;
    int styleMoments = 0;
    viz::CameraRig::Moves cameraMoves{};

    // Renderer::beginParamMorph.
    void beginParamMorph(float seconds) {
        if (seconds <= 0.0f) return;
        morphFadeSec = seconds;
        morphRemainSec = seconds * 3.0f;
    }
    // Renderer::onSurfaceCreated's resets.
    void surfaceCreated() {
        reactions.reset();
        director.reset();
    }
    void resolve(const SceneParams& requested, const GeodeSoundFrame& soundFrame, const geode::sound::Emotion::State& heard,
                 float dt, const EngineSettings& s, float spin) {
        float morph;
        if (morphRemainSec > 0.0f) {
            morphRemainSec -= dt;
            morph = morphFadeSec;
        } else {
            morph = 0.0f;
        }
        const float fade = std::max(requested.paramFadeSec, morph);
        displayedParams = fade <= 0.01f ? requested : viz::lerpParams(displayedParams, requested, viz::slew::alpha(dt, fade));
        const viz::DirectorConfig directorConfig = s.director;
        director.configure(directorConfig);
        director.step(soundFrame, heard, dt);
        styleMoments = 0;
        if (director.commits() != directorCommitsSeen) {
            directorCommitsSeen = director.commits();
            // A section or drop the director commits at, only while it drives (Director::styleMoment).
            if (director.styleMoment()) styleMoments += 1;
        }
        reactions.tick(soundFrame, dt, &director.emotion());
        SceneParams p = director.applyAxes(director.apply(displayedParams));
        reactions.apply(p);
        // Spin: a steady turn at 0.5 rad/s x the style's rate x Spin x Speed, on a style that turns.
        if (spin != 0.0f) p.rotation = std::clamp(p.rotation + 0.5f * spin * std::clamp(p.motionDrift, 0.0f, 1.0f) * p.speed, -3.0f, 3.0f);
        p = safety::apply(p, s.reducedMotion);
        params = p;
        // Renderer::stepCamera, after the chain.
        cameraMoves = director.moves();
    }
};

// Targets the random setups draw from: the director's axis routes' own (Bloom, Speed, Morph, DriftX, Twist,
// ChromaAb) and Temperature, the luminance ones, the camera and dive speeds,
// so stages overlap on one field and run into its clamp, where their order shows.
constexpr std::array<LfoTarget, 15> kTargets = {
    LfoTarget::Speed,      LfoTarget::Zoom,       LfoTarget::Rotation,  LfoTarget::Twist,    LfoTarget::Morph,
    LfoTarget::Saturation, LfoTarget::Brightness, LfoTarget::Intensity, LfoTarget::Bloom,    LfoTarget::Temperature,
    LfoTarget::ChromaAb,   LfoTarget::DriftX,     LfoTarget::CamFly,    LfoTarget::EndlessZoomSpeed, LfoTarget::Warp,
};
LfoTarget anyTarget(Rng& g) { return kTargets[static_cast<size_t>(g.below(static_cast<int>(kTargets.size())))]; }

std::array<ReactRoute, ReactionEngine::kRoutes> randomRoutes(Rng& g) {
    std::array<ReactRoute, ReactionEngine::kRoutes> out{};
    for (ReactRoute& r : out) {
        r.enabled = g.coin();
        r.source = static_cast<ReactSource>(g.below(viz::kReactSourceCount));
        r.target = anyTarget(g);
        r.mode = static_cast<viz::ReactMode>(g.below(viz::kReactModeCount));
        r.amount = g.range(-2.0f, 2.0f);
        r.curve = static_cast<viz::ModCurve>(g.below(4));
        r.attackSeconds = g.range(0.0f, 0.3f);
        r.releaseSeconds = g.range(0.02f, 0.8f);
    }
    return out;
}

EngineSettings randomSettings(Rng& g) {
    EngineSettings s;
    static constexpr float kAmounts[] = {0.0f, 0.5f, 1.0f, 1.0f};
    s.director.amount = kAmounts[g.below(4)];
    s.director.seed = g.raw64();
    s.reducedMotion = g.below(4) == 0;
    return s;
}

// Requests in and past every range, so the clamps of each stage are reached.
SceneParams randomRequested(Rng& g) {
    SceneParams p;
    p.speed = g.range(0.0f, 6.0f);
    p.zoom = g.range(0.2f, 3.5f);
    p.rotation = g.range(-4.0f, 4.0f);
    p.sway = g.range(0.0f, 1.2f);
    p.warp = g.range(0.0f, 1.2f);
    p.morph = g.range(0.0f, 1.2f);
    p.twist = g.range(-1.2f, 1.2f);
    p.saturation = g.range(0.0f, 2.0f);
    p.brightness = g.range(0.0f, 3.0f);
    p.intensity = g.range(0.0f, 3.0f);
    p.contrast = g.range(0.0f, 3.0f);
    p.bloom = g.range(0.0f, 2.0f);
    p.temperature = g.range(-1.2f, 1.2f);
    p.chromaAb = g.unit();
    p.driftX = g.range(-1.2f, 1.2f);
    p.camFly = g.range(0.0f, 3.0f);
    p.endlessZoomSpeed = g.range(0.0f, 1.5f);
    p.motionAmount = g.unit();
    p.motionBreath = g.unit();
    p.motionDrift = g.unit();
    p.motionHue = g.unit();
    p.reactAmount = g.range(0.0f, 2.0f);
    p.noteColor = g.range(0.0f, 2.0f);
    p.notePitch = g.range(0.0f, 2.0f);
    p.noteIntervals = g.range(0.0f, 2.0f);
    p.noteTension = g.range(0.0f, 2.0f);
    p.noteChords = g.range(0.0f, 2.0f);
    p.noteDrums = g.range(0.0f, 2.0f);
    p.paramFadeSec = g.coin() ? 0.0f : g.range(0.0f, 0.6f);
    return p;
}

// frame(t) with the bands, level and brightness shaken, and now and then a drop or a new section.
GeodeSoundFrame noisyFrame(float t, Rng& g) {
    GeodeSoundFrame f = frame(t);
    const float k = g.range(0.5f, 2.0f);
    f.bass *= k;
    f.bassAtt *= k;
    f.level = g.unit();
    f.mid = f.midAtt = g.range(0.5f, 2.0f);
    f.treble = f.trebleAtt = g.range(0.5f, 2.0f);
    f.centroid = g.unit();
    if (g.below(200) == 0) f.drop = 0.8f;
    if (g.below(200) == 0) f.sectionChange = 1.0f;
    return f;
}

// Live frame times: 60, 30 and 120 fps, and jittered ones between.
float randomDt(Rng& g) {
    switch (g.below(4)) {
        case 0: return 1.0f / 60.0f;
        case 1: return 1.0f / 30.0f;
        case 2: return 1.0f / 120.0f;
        default: return g.range(0.004f, 0.06f);
    }
}

// Parity: the resolver gives the old chain's frames bit for bit (params, style moments, camera moves)
// over 16 seeded runs of 900 frames, with configs, settings, requests,
// style switches, preset morphs and new surfaces changing at random. Kills any two stages swapped (director/
// axes nesting, axes/reactions, reactions/safety), any stage dropped, the morph's x3 and <= 0, the fade's 0.01 cut, max, slew and dt/fade,
// the style moments' Section || Drop and their reset each frame, the
// camera moves read from the director's axes, reducedMotion passed to the clamp, and every reset() of a stage.
// The same frames also hold the flash caps (safety last).
void testParityWithTheOldChain() {
    static const std::array<std::string, 3> kIds = {"neon_chrome_sea", "glow_vortex", "black_hole"};
    const float top = 1.0f + safety::kMaxFlashDepth + 1e-6f;
    int mismatchRuns = 0;
    int capBreaks = 0;
    int moments = 0;
    int switches = 0;
    int morphs = 0;
    int resets = 0;
    static constexpr float kSpins[] = {1.0f, 0.0f, -0.5f};
    for (std::uint32_t seed = 1; seed <= 16; ++seed) {
        Rng g(seed);
        auto now = std::make_unique<Resolver>();
        auto old = std::make_unique<OldChain>();
        EngineSettings s = randomSettings(g);
        SceneParams requested = randomRequested(g);
        const std::string* id = nullptr;
        geode::sound::Emotion feeling;
        float spin = 0.0f;
        float t = 0.0f;
        bool same = true;
        for (int i = 0; i < 900; ++i) {
            if (i == 0 || g.below(100) == 0) {
                const auto routes = randomRoutes(g);
                now->setReactionRoutes(routes);
                old->reactions.routes = routes;
            }
            if (g.below(100) == 0) s = randomSettings(g);
            if (g.below(50) == 0) requested = randomRequested(g);
            // A new surface first, as the renderer resets on surface creation before it resolves the scene.
            if (g.below(300) == 0) {
                now->reset();
                old->surfaceCreated();
                ++resets;
            }
            if (i == 30 || g.below(120) == 0) {
                id = &kIds[static_cast<size_t>(g.below(3))];
                spin = kSpins[g.below(3)];
                ++switches;
            }
            if (g.below(200) == 0) {
                const float sec = g.range(-0.5f, 2.0f);
                now->beginMorph(sec);
                old->beginParamMorph(sec);
                ++morphs;
            }
            const float dt = randomDt(g);
            const GeodeSoundFrame f = noisyFrame(t, g);
            StyleContext st;
            st.id = id;
            st.spin = spin;
            // The engine's feeling, stepped on the same frames (the renderer hands its own in).
            feeling.step(f, dt);
            const Resolver::Frame& a = now->step(requested, f, dt, s, st, &feeling.state());
            old->resolve(requested, f, feeling.state(), dt, s, spin);
            moments += a.styleMoments;
            same = same && sameBits(wire(a.params), wire(old->params)) && a.styleMoments == old->styleMoments &&
                   std::memcmp(&a.cameraMoves, &old->cameraMoves, sizeof(a.cameraMoves)) == 0;
            const SceneParams& p = a.params;
            const bool capped = p.brightness <= top && p.intensity <= top && p.contrast <= top &&
                                p.bloom <= safety::kMaxBloom + 1e-6f &&
                                p.brightness >= 0.0f && p.intensity >= 0.0f && p.contrast >= 0.0f;
            if (!capped) ++capBreaks;
            t += dt;
        }
        if (!same) {
            ++mismatchRuns;
            std::printf("  parity broke in seed %u\n", seed);
        }
    }
    check(mismatchRuns == 0, "the resolver gives the old chain's frames bit for bit (" + std::to_string(mismatchRuns) + " of 16 runs differ)");
    check(capBreaks == 0, "no random setup passes the flash caps (" + std::to_string(capBreaks) + " frames)");
    // Not vacuous: the runs crossed every event the chain treats specially.
    check(moments > 0 && switches > 16 && morphs > 0 && resets > 0,
          "the parity runs saw style moments, switches, morphs and resets (" + std::to_string(moments) + ", " +
              std::to_string(switches) + ", " + std::to_string(morphs) + ", " + std::to_string(resets) + ")");
}

// A preset morph: a 1 s morph from saturation 0 to 1 closes the gap with a 1 s time constant, 1 - exp(-t)
// (0.0952 at 0.1 s, 0.1813, 0.6321, 0.9179 at 2.5 s, 0.9450 at 2.9 s), for three times its length, then the params land on
// the request exactly. A new surface (reset) mid-glide keeps it. Every stage is off, and saturation is a
// field only the routes write, so it shows the fade alone.
// Kills: x3 -> x1 or x2 (lands by 2.9 s), max -> min of the style's fade and the morph (cuts at once),
// dt / fade inverted, beginMorph ignored, the morph clock never running out (still gliding at 3.2 s),
// reset() clearing the fade or the faded params.
void testPresetMorphGlidesForThreeTimesItsLength() {
    const EngineSettings off;
    auto r = std::make_unique<Resolver>();
    SceneParams from;
    from.saturation = 0.0f;
    SceneParams to;
    to.saturation = 1.0f;
    const float dt = 0.1f;
    const float first = r->step(from, frame(0.0f), dt, off, style(kStyle, true)).params.saturation;
    check(first == 0.0f, "with no fade the params cut to the request (got " + std::to_string(first) + ")");
    r->beginMorph(1.0f);
    struct Expect {
        int k;
        float sat;
    };
    static constexpr Expect kGlide[] = {{1, 0.0951626f}, {2, 0.1812692f}, {10, 0.6321206f}, {25, 0.9179150f}, {29, 0.9449774f}};
    float t = dt;
    bool glide = true;
    bool landed = true;
    for (int k = 1; k <= 40; ++k, t += dt) {
        if (k == 10) r->reset();
        const float sat = r->step(to, frame(t), dt, off, style(kStyle, false)).params.saturation;
        for (const Expect& e : kGlide) {
            if (e.k == k && std::fabs(sat - e.sat) > 1e-4f) {
                glide = false;
                std::printf("  morph frame %d: %f, want %f\n", k, static_cast<double>(sat), static_cast<double>(e.sat));
            }
        }
        if (k >= 32) landed = landed && sat == 1.0f;
    }
    check(glide, "a 1 s preset morph closes the gap with a 1 s time constant for its three seconds, through a reset");
    check(landed, "after three times its length the morph ends and the params sit exactly on the request");
}

// The style's own param fade, from the default saturation 1 toward 0. A fade of 10 ms or less is a cut; a
// fade shorter than the frame keeps exp(-dt / fade) of the gap, never past it; a 0.5 s fade has a 0.5 s
// time constant, the same in seconds at 30, 60 and 120 fps.
// Kills: <= 0.01 -> < 0.01, dt / fade inverted (cuts), a fixed fraction a frame (the three rates differ),
// the lerp's ends swapped (0.2), the fade restarting from the request instead of the last faded params.
void testParamFadeCutsLandsAndGlides() {
    const EngineSettings off;
    auto run = [&](float fadeSec, float dt, int frames) {
        auto r = std::make_unique<Resolver>();
        SceneParams requested;
        requested.saturation = 0.0f;
        requested.paramFadeSec = fadeSec;
        std::vector<float> out;
        float t = 0.0f;
        for (int i = 0; i < frames; ++i, t += dt) out.push_back(r->step(requested, frame(t), dt, off, style(kStyle, i == 0)).params.saturation);
        return out;
    };
    const std::vector<float> cut = run(0.01f, 0.001f, 1);
    check(cut[0] == 0.0f, "a 10 ms param fade is a cut (got " + std::to_string(cut[0]) + ")");
    const std::vector<float> lands = run(0.05f, 0.1f, 1);
    check(std::fabs(lands[0] - std::exp(-2.0f)) < 1e-6f, "a fade shorter than the frame keeps exp(-dt / fade) of the gap (got " + std::to_string(lands[0]) + ")");
    const std::vector<float> glide = run(0.5f, 0.1f, 2);
    check(std::fabs(glide[0] - std::exp(-0.2f)) < 1e-6f && std::fabs(glide[1] - std::exp(-0.4f)) < 1e-6f,
          "a 0.5 s fade at dt 0.1 goes 1 -> exp(-0.2) -> exp(-0.4) (got " + std::to_string(glide[0]) + ", " + std::to_string(glide[1]) + ")");
    const float at30 = run(0.5f, 1.0f / 30.0f, 30).back();
    check(std::fabs(run(0.5f, 1.0f / 60.0f, 60).back() - at30) < 1e-5f && std::fabs(run(0.5f, 1.0f / 120.0f, 120).back() - at30) < 1e-5f,
          "a 0.5 s fade is the same after 1 s at 30, 60 and 120 fps (got " + std::to_string(at30) + ")");
}

// The style knobs mean another thing on every style: a preset morph into a new style glides the rest of the look and
// starts the six on the new style's own values; on the style itself they glide as everything does.
// Kills: the knobs gliding from the last style's, any one of the six left out, the cut on every frame.
void testANewStyleStartsOnItsOwnKnobs() {
    const EngineSettings off;
    const auto knobs = [](const SceneParams& p) {
        return std::array<float, 6>{p.knobPulse, p.knobTexture, p.knobFlow, p.knobTone, p.knobBuild, p.knobSpace};
    };
    SceneParams from;
    from.saturation = 0.0f;
    from.knobPulse = from.knobTexture = from.knobFlow = from.knobTone = from.knobBuild = from.knobSpace = 1.0f;
    SceneParams to;
    to.saturation = 1.0f;
    to.knobPulse = 0.1f;
    to.knobTexture = 0.2f;
    to.knobFlow = 0.3f;
    to.knobTone = 0.4f;
    to.knobBuild = 0.6f;
    to.knobSpace = 0.7f;
    const float dt = 0.1f;
    Resolver r;
    r.step(from, frame(0.0f), dt, off, style(kStyle, true));
    r.beginMorph(1.0f);
    const SceneParams first = r.step(to, frame(dt), dt, off, style(kOtherStyle, true)).params;
    check(knobs(first) == knobs(to), "a new style's first frame has its own knobs");
    check(first.saturation > 0.0f && first.saturation < 0.5f, "while the rest of the look glides");
    const SceneParams next = r.step(from, frame(2.0f * dt), dt, off, style(kOtherStyle, false)).params;
    check(next.knobPulse > 0.1f && next.knobPulse < 0.5f && next.knobSpace > 0.7f && next.knobSpace < 1.0f,
          "on the style itself the knobs glide");
}

// In silence the renderer's step is 0 (no sound, no movement), but a look put up then still arrives: the
// glide runs on the wall step the renderer hands over beside it.
void testAStoppedClockStillGlidesToTheRequest() {
    const EngineSettings off;
    Resolver r;
    SceneParams requested;
    requested.saturation = 0.0f;
    requested.paramFadeSec = 0.5f;
    const float first = r.step(requested, frame(0.0f), 0.0f, off, style(kStyle, true), nullptr, 0.1f).params.saturation;
    const float second = r.step(requested, frame(0.0f), 0.0f, off, style(kStyle, false), nullptr, 0.1f).params.saturation;
    check(std::fabs(first - std::exp(-0.2f)) < 1e-6f && std::fabs(second - std::exp(-0.4f)) < 1e-6f,
          "a stopped clock glides on the wall step (got " + std::to_string(first) + ", " + std::to_string(second) + ")");
    Resolver held;
    const float stuck = held.step(requested, frame(0.0f), 0.0f, off, style(kStyle, true)).params.saturation;
    check(stuck == 1.0f, "with no wall step the glide follows dt (got " + std::to_string(stuck) + ")");
}

// Spin turns a style that turns at a steady rate, in silence and in music alike: 0.5 rad/s x the style's rate x the
// Spin dial x Speed. A style that holds still, or the dial at 0, turns nothing. No sound sets it.
// Kills: a spin that follows the sound, ignores Speed, the dial or the style's rate.
void testSpinIsASteadyTurn() {
    const EngineSettings s;
    GeodeSoundFrame silent{};
    const auto rotation = [&](float spin, float dial, float speed) {
        Resolver r;
        SceneParams requested;
        requested.paramFadeSec = 0.0f;
        requested.rotation = 0.0f;
        requested.motionDrift = dial;
        requested.speed = speed;
        StyleContext st;
        st.id = &kStyle;
        st.spin = spin;
        float out = 0.0f;
        for (int i = 0; i < 30; ++i) out = r.step(requested, silent, kDt, s, st).params.rotation;
        return out;
    };
    check(std::fabs(rotation(1.0f, 0.5f, 1.0f) - 0.25f) < 1e-6f, "a turning style turns at a steady rate in silence");
    check(std::fabs(rotation(1.0f, 0.5f, 2.0f) - 0.5f) < 1e-6f, "the turn scales with Speed");
    check(std::fabs(rotation(-0.5f, 1.0f, 1.0f) + 0.25f) < 1e-6f, "the style's rate signs and scales it, the dial scales it");
    check(rotation(0.0f, 0.5f, 1.0f) == 0.0f && rotation(1.0f, 0.0f, 1.0f) == 0.0f, "a style that holds still, or Spin at 0, turns nothing");
}

// Reduced motion is applied to speed exactly once, by the clamp that runs last: Speed's top, 4, reaches the
// scene as 4 x 0.4 = 1.6 (4 without it). Every other stage off.
// Kills: the safety clamp handed reducedMotion = false, the scale applied twice.
void testReducedMotionHasTheLastWordOnSpeed() {
    EngineSettings on;
    on.reducedMotion = true;
    const EngineSettings off;
    auto a = std::make_unique<Resolver>();
    auto b = std::make_unique<Resolver>();
    SceneParams requested;
    requested.speed = 4.0f;
    float t = 0.0f;
    bool reduced = true;
    bool full = true;
    for (int i = 0; i < 300; ++i, t += kDt) {
        const GeodeSoundFrame f = frame(t);
        reduced = reduced && std::fabs(a->step(requested, f, kDt, on, style(kStyle, i == 0)).params.speed - 1.6f) < 1e-6f;
        full = full && std::fabs(b->step(requested, f, kDt, off, style(kStyle, i == 0)).params.speed - 4.0f) < 1e-6f;
    }
    check(reduced, "under reduced motion Speed's top 4 reaches the scene as exactly 1.6");
    check(full, "without reduced motion the top speed stays 4");
}

// Auto's style moments: one on the frame the director commits a look at a drop or a new section, none for
// its first look and none on any other frame. A steady song: the first look by 12 s, a drop at 14 s and a
// new section reported at 20 s (6 s after the drop, past the director's 4 s floor) and named by Form on the
// next frame give exactly two moments: at the drop, and where the named section is decided (a section waits
// for its name, to know whether it is back).
// Kills: Section || Drop -> && (no moments), a reason test inverted (the first look counts), the moment
// count not reset each frame (a moment every frame after), commits() != seen -> == .
void testStyleMomentsOnlyAtDropsAndSections() {
    EngineSettings s;
    s.director = {1.0f, 11};
    auto r = std::make_unique<Resolver>();
    const SceneParams requested;
    constexpr int kDropFrame = 840;      // 14 s
    constexpr int kSectionFrame = 1200;  // 20 s
    constexpr int kNamedFrame = kSectionFrame + 1;
    int total = 0;
    int firstLookMoments = 0;
    bool firstLookSeen = false;
    bool onlyThere = true;
    int atDrop = -1;
    int atSection = -1;
    for (int i = 0; i < 1500; ++i) {
        GeodeSoundFrame f = frame(static_cast<float>(i) * kDt);
        if (i == kDropFrame) f.drop = 0.8f;
        if (i == kSectionFrame) f.sectionChange = 1.0f;
        if (i >= kNamedFrame) f.sectionId = 1.0f;
        const int before = r->director().commits();
        const int m = r->step(requested, f, kDt, s, style(kStyle, i == 0)).styleMoments;
        if (i < kDropFrame && r->director().commits() > before) {
            firstLookSeen = true;
            firstLookMoments += m;
        }
        total += m;
        if (i == kDropFrame) {
            atDrop = m;
        } else if (i == kNamedFrame) {
            atSection = m;
        } else {
            onlyThere = onlyThere && m == 0;
        }
    }
    check(firstLookSeen && firstLookMoments == 0, "the director's first look is no style moment");
    check(atDrop == 1, "a drop the director commits at is one style moment (got " + std::to_string(atDrop) + ")");
    check(atSection == 1, "a new section the director commits at is one style moment (got " + std::to_string(atSection) + ")");
    check(onlyThere && total == 2, "no other frame is a style moment (total " + std::to_string(total) + ")");
}

// A disabled stage is an exact identity: routes set to full strength on brightness but switched off give the same
// bits as none set.
// Kills: a disabled route still applied.
void testDisabledStagesAreExactIdentity() {
    const EngineSettings s = richSettings();
    auto bare = std::make_unique<Resolver>();
    auto off = std::make_unique<Resolver>();
    std::array<ReactRoute, ReactionEngine::kRoutes> routes{};
    for (ReactRoute& r : routes) {
        r = route(ReactSource::Level, LfoTarget::Brightness, 2.0f);
        r.enabled = false;
    }
    off->setReactionRoutes(routes);
    const SceneParams requested;
    float t = 0.0f;
    bool same = true;
    for (int i = 0; i < 600; ++i, t += kDt) {
        const GeodeSoundFrame f = frame(t);
        const StyleContext st = style(kStyle, i == 0);
        const Resolver::Frame& a = bare->step(requested, f, kDt, s, st);
        const Resolver::Frame& b = off->step(requested, f, kDt, s, st);
        same = same && sameBits(wire(a.params), wire(b.params));
    }
    check(same, "routes switched off change no bit of the params");
}

// A live renderer and an export render share one process: three resolvers stepped in turn (live at
// jittered frame times; the export at a fixed 1/30 s with its own pinned settings; and a live one whose
// frames happen to come at that same fixed 1/30 s, given the export's settings) each give exactly the
// frames they give alone, and the steady live one equals the export bit for bit.
// Kills: any state the step keeps outside the resolver (a static commit counter, a shared stage).
void testLiveAndExportNeverHearEachOther() {
    const EngineSettings live = richSettings();
    EngineSettings pinned = richSettings();
    pinned.director.amount = 1.0f;
    pinned.director.seed = 99;
    pinned.reducedMotion = true;
    constexpr int kFrames = 600;
    Rng g(2026);
    std::vector<float> liveDt(kFrames);
    for (float& d : liveDt) d = g.range(0.008f, 0.038f);
    const float exportDt = 1.0f / 30.0f;
    auto sound = [](int i, float t) {
        GeodeSoundFrame f = frame(t);
        if (i == 450) f.drop = 0.8f;
        return f;
    };
    const SceneParams requested;
    std::vector<Wire> liveSolo;
    std::vector<Wire> exportSolo;
    {
        auto r = std::make_unique<Resolver>();
        configureRich(*r);
        float t = 0.0f;
        for (int i = 0; i < kFrames; ++i) {
            const float dt = liveDt[static_cast<size_t>(i)];
            liveSolo.push_back(wire(r->step(requested, sound(i, t), dt, live, style(kStyle, i == 0)).params));
            t += dt;
        }
    }
    {
        auto r = std::make_unique<Resolver>();
        configureRich(*r);
        for (int i = 0; i < kFrames; ++i) {
            const float t = static_cast<float>(i) * exportDt;
            exportSolo.push_back(wire(r->step(requested, sound(i, t), exportDt, pinned, style(kOtherStyle, i == 0)).params));
        }
    }
    auto a = std::make_unique<Resolver>();
    auto b = std::make_unique<Resolver>();
    auto c = std::make_unique<Resolver>();
    configureRich(*a);
    configureRich(*b);
    configureRich(*c);
    float ta = 0.0f;
    bool liveSame = true;
    bool exportSame = true;
    bool steadySame = true;
    for (int i = 0; i < kFrames; ++i) {
        const size_t n = static_cast<size_t>(i);
        const float te = static_cast<float>(i) * exportDt;
        liveSame = liveSame && sameBits(liveSolo[n], wire(a->step(requested, sound(i, ta), liveDt[n], live, style(kStyle, i == 0)).params));
        exportSame = exportSame && sameBits(exportSolo[n], wire(b->step(requested, sound(i, te), exportDt, pinned, style(kOtherStyle, i == 0)).params));
        steadySame = steadySame && sameBits(exportSolo[n], wire(c->step(requested, sound(i, te), exportDt, pinned, style(kOtherStyle, i == 0)).params));
        ta += liveDt[n];
    }
    check(liveSame, "a live resolver stepped beside others gives the frames it gives alone");
    check(exportSame, "an export resolver stepped beside a live one gives the frames it gives alone");
    check(steadySame, "live frames at a fixed 1/30 s with the export's settings equal the export's, bit for bit");
}

}  // namespace

// A look's colours end to end through the chain: every Color control of the roll table names schema
// fields, and moving its first field (within what the safety clamp lets show) moves the resolved value,
// with the director off and at full weight (base plus modulation: it must never replace the look's own).
void testEveryColourControlReachesTheResolvedParams() {
    namespace randomizer = geode::viz::randomizer;
    const auto resolved = [](const SceneParams& req, float amount) {
        Resolver r;
        EngineSettings s;
        s.director = {amount, 7};
        StyleContext style;
        style.id = &kStyle;
        SceneParams out;
        for (int i = 0; i < 600; ++i) {
            out = r.step(req, frame(static_cast<float>(i) * kDt), kDt, s, style, nullptr).params;
        }
        return out;
    };
    int controls = 0;
    for (const auto& control : randomizer::rolledKeys()) {
        if (control.tab != randomizer::Tab::Color) continue;
        ++controls;
        const std::string key = control.key;
        check(control.fields[0] != nullptr, key + ": a Color control with no schema field");
        if (control.fields[0] == nullptr) continue;
        const std::string field = control.fields[0];
        const int slot = SceneParams::slotOf(field);
        check(slot >= 0, key + ": " + field + " is not in the params schema");
        if (slot < 0) continue;
        const auto& spec = SceneParams::schema()[static_cast<size_t>(slot)];
        const float hi = std::min(spec.max, spec.min + 1.0f + safety::kMaxFlashDepth);
        SceneParams a;
        SceneParams b;
        a.set(field, spec.min + 0.1f * (hi - spec.min));
        b.set(field, spec.min + 0.9f * (hi - spec.min));
        for (float amount : {0.0f, 1.0f}) {
            const SceneParams ra = resolved(a, amount);
            const SceneParams rb = resolved(b, amount);
            const bool moved = field == "palette" ? ra.paletteBase() != rb.paletteBase() : ra.get(field) != rb.get(field);
            check(moved, key + " does not move " + field + (amount > 0.0f ? " with the director" : ""));
        }
    }
    check(controls >= 10, "a look has its colour controls (" + std::to_string(controls) + ")");
}

// The screen effects' flash cap (safety::limitSwing): the reaction routes at their largest amount move Edge glow and
// Halftone at most their swing from what the look set, the depth the composite's renders keep inside the relative flash depth (glslcheck --flash).
void testScreenEffectsSwingAtMostTheirCap() {
    check(safety::kMaxEdgeGlowSwing > 0.0f && safety::kMaxEdgeGlowSwing < 1.0f && safety::kMaxHalftoneSwing > 0.0f &&
              safety::kMaxHalftoneSwing <= 1.0f,
          "both effects have a swing below their full range");
    SceneParams base;
    base.edgeGlow = 0.4f;
    base.halftone = 0.2f;
    SceneParams asked = base;
    asked.edgeGlow = 1.0f;
    asked.halftone = 0.0f;
    asked.edgeHue = 0.9f;
    asked.halftoneSize = 0.0f;
    const SceneParams held = safety::limitSwing(asked, base);
    check(std::fabs(held.edgeGlow - (0.4f + safety::kMaxEdgeGlowSwing)) < 1e-6f, "edge glow up: held to its swing above the look's");
    check(std::fabs(held.halftone - std::max(0.2f - safety::kMaxHalftoneSwing, 0.0f)) < 1e-6f, "halftone down: held to its swing below");
    check(held.edgeHue == 0.9f && held.halftoneSize == 0.0f, "the details are not luminance depths: left alone");
    check(safety::limitSwing(base, base).edgeGlow == base.edgeGlow, "no modulation, nothing held");

    for (const float user : {0.0f, 0.5f, 1.0f}) {
        SceneParams requested;
        requested.edgeGlow = user;
        requested.halftone = user;
        EngineSettings s;
        auto r = std::make_unique<Resolver>();
        std::array<ReactRoute, ReactionEngine::kRoutes> routes{};
        routes[0] = route(ReactSource::Level, static_cast<LfoTarget>(89), 2.0f);
        routes[1] = route(ReactSource::Bass, static_cast<LfoTarget>(91), -2.0f);
        r->setReactionRoutes(routes);
        float edgeMove = 0.0f, dotMove = 0.0f, edgeAway = 0.0f, dotAway = 0.0f;
        float t = 0.0f;
        for (int i = 0; i < 600; ++i, t += kDt) {
            GeodeSoundFrame f = frame(t);
            f.kick = (i % 20) == 0 ? 1.0f : 0.0f;
            const SceneParams& p = r->step(requested, f, kDt, s, style(kStyle, i == 0)).params;
            edgeMove = std::max(edgeMove, std::fabs(p.edgeGlow - user));
            dotMove = std::max(dotMove, std::fabs(p.halftone - user));
            edgeAway = std::max(edgeAway, std::fabs(p.edgeGlow - user) - safety::kMaxEdgeGlowSwing);
            dotAway = std::max(dotAway, std::fabs(p.halftone - user) - safety::kMaxHalftoneSwing);
        }
        const std::string at = " (the look's at " + std::to_string(user) + ")";
        check(edgeAway <= 1e-5f && dotAway <= 1e-5f, "no modulation moves edge glow or halftone past its swing" + at);
        check(user == 1.0f || (edgeMove > 0.5f * safety::kMaxEdgeGlowSwing), "and the music still moves edge glow" + at);
        check(user == 0.0f || dotMove > 0.25f, "and the halftone" + at + " moved " + std::to_string(dotMove));
    }
}

void testABadStepIsAStoppedStep() {
    const EngineSettings s = richSettings();
    const float nan = std::nanf("");
    const float inf = std::numeric_limits<float>::infinity();
    auto bad = std::make_unique<Resolver>();
    auto control = std::make_unique<Resolver>();
    configureRich(*bad);
    configureRich(*control);
    SceneParams requested;
    requested.paramFadeSec = 0.5f;
    requested.zoom = 1.4f;
    const float badDts[] = {nan, inf, -inf, -1.0f};
    float t = 0.0f;
    bool finite = true;
    bool same = true;
    for (int i = 0; i < 400; ++i) {
        const GeodeSoundFrame f = frame(t);
        const StyleContext st = style(kStyle, i == 0);
        float dt = kDt;
        float fadeDt = -1.0f;
        float controlFade = -1.0f;
        SceneParams asked = requested;
        if (i >= 100 && i < 104) dt = badDts[i - 100];
        if (i == 150) fadeDt = nan;
        if (i == 151) fadeDt = inf;
        if (i == 200) asked.saturation = nan;
        if (i == 201) asked.paramFadeSec = nan;
        const bool stopped = i >= 100 && i < 104;
        const Resolver::Frame& fb = bad->step(asked, f, dt, s, st, nullptr, fadeDt);
        const Wire wb = wire(fb.params);
        for (float v : wb) finite = finite && std::isfinite(v);
        const Resolver::Frame& fc = control->step(requested, f, stopped ? 0.0f : kDt, s, st, nullptr, controlFade);
        if (i != 200 && i != 201) same = same && sameBits(wb, wire(fc.params));
        if (!stopped) t += kDt;
    }
    check(finite, "no NaN or infinite dt, wall step or requested value leaves a non-finite param");
    check(same, "a non-finite or negative dt is a stopped step and a non-finite wall step is none: the frames after match bit for bit");
}

int main() {
    testEveryColourControlReachesTheResolvedParams();
    testOrder();
    testLinksInPlaceOfRoutes();
    testNoColourNarrowingNoFixedReactions();
    testReducedMotionOnce();
    testPinnedAgainstGlobals();
    testDirectorForExport();
    testDirectorNeedsTheSong();
    testLatchPinnedAgainstGlobals();
    testDeterministic();
    testSafetyLast();
    testParityWithTheOldChain();
    testPresetMorphGlidesForThreeTimesItsLength();
    testParamFadeCutsLandsAndGlides();
    testANewStyleStartsOnItsOwnKnobs();
    testAStoppedClockStillGlidesToTheRequest();
    testReducedMotionHasTheLastWordOnSpeed();
    testSpinIsASteadyTurn();
    testStyleMomentsOnlyAtDropsAndSections();
    testDisabledStagesAreExactIdentity();
    testLiveAndExportNeverHearEachOther();
    testScreenEffectsSwingAtMostTheirCap();
    testABadStepIsAStoppedStep();
    if (failures) {
        std::printf("resolver_test: %d failed\n", failures);
        return 1;
    }
    std::printf("resolver_test: all passed\n");
    return 0;
}
