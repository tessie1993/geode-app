// Host test of the style knobs in the engine (viz/resolver/StyleKnobPlayer in viz/resolver/Resolver, viz/knobs/KnobGraphs,
// api/geode_style_knobs_api), over the real catalogue and graph files. Pinned: with a style's knobs at rest every frame is
// the bit-identical one of an engine without knobs, on every style, the director and the hits included; a style comes up on
// its own knobs at once and the one it replaces keeps its own; a turn is eased and a knob put back ends on the untouched
// picture; the director leaves alone what a turned knob sets and still moves the rest; an export that starts on the knobs
// draws what the screen does; the C API's text turns the same knobs the renderer plays.
#include <algorithm>
#include <array>
#include <bit>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <memory>
#include <optional>
#include <sstream>
#include <string>
#include <vector>

#include "api/geode_style_knobs_api.h"
#include "viz/knobs/KnobGraphs.hpp"
#include "viz/resolver/Resolver.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"

// The APK's asset store: the repository's own files.
struct AAssetManager {};
struct AAsset {
    std::string bytes;
};
namespace {
int opened = 0;
}
extern "C" {
AAsset* AAssetManager_open(AAssetManager*, const char* name, int) {
    ++opened;
    const std::string root = std::string(__FILE__).substr(0, std::string(__FILE__).rfind("core/tests/"));
    std::ifstream in(root + "app/src/main/assets/" + name, std::ios::binary);
    if (!in) return nullptr;
    std::ostringstream text;
    text << in.rdbuf();
    return new AAsset{text.str()};
}
off_t AAsset_getLength(AAsset* asset) { return static_cast<off_t>(asset->bytes.size()); }
int AAsset_read(AAsset* asset, void* to, size_t n) {
    const size_t k = std::min(n, asset->bytes.size());
    std::memcpy(to, asset->bytes.data(), k);
    return static_cast<int>(k);
}
void AAsset_close(AAsset* asset) { delete asset; }
}

namespace {

using namespace geode::viz;
using geode::signal::EngineSettings;
using geode::signal::Resolver;
using geode::signal::StyleContext;
using knobs::KnobGraphs;
using knobs::TurnedKnobs;
using Turned = std::shared_ptr<const TurnedKnobs>;

constexpr float kDt = 1.0f / 60.0f;
constexpr std::int64_t kHop = 735;  // a frame's samples at 44.1 kHz

int failures = 0;
void check(bool ok, const std::string& what) {
    if (ok) return;
    std::printf("FAIL %s\n", what.c_str());
    ++failures;
}

AAssetManager manager;

std::optional<std::string> readAsset(const std::string& path) {
    AAsset* asset = AAssetManager_open(&manager, path.c_str(), 0);
    if (asset == nullptr) return std::nullopt;
    std::string text = asset->bytes;
    AAsset_close(asset);
    return text;
}

Turned knobsFrom(const std::string& text) { return TurnedKnobs::from(text, readAsset); }

// Every knob of the style at the end of its range that is not its rest.
std::string allTurned(const std::string& style, const std::string& saved = "") {
    std::string text = saved;
    const auto eight = KnobGraphs::shared(readAsset)->knobsOf(style);
    check(eight.has_value(), style + " has knobs");
    if (!eight) return text;
    for (const knobs::Knob& k : *eight) {
        text = geode_style_knobs_turn(&manager, text.c_str(), style.c_str(), k.id.c_str(), k.rest < k.max ? k.max : k.min);
    }
    return text;
}

// A loud song with a kick twice a second.
GeodeSoundFrame heardAt(int i) {
    GeodeSoundFrame f{};
    f.loudness = 0.85f;
    f.level = 0.6f;
    f.drive = 0.8f;
    f.beatConf = 0.8f;
    f.energyTrend = 0.5f;
    f.bass = f.bassAtt = f.rms = 1.0f;
    f.mid = f.midAtt = f.treble = f.trebleAtt = f.vol = f.volAtt = 1.0f;
    f.low = 0.6f;
    f.middle = 0.5f;
    f.high = 0.4f;
    f.kick = f.onset = i % 30 == 0 ? 1.0f : 0.0f;
    return f;
}

EngineSettings directed() {
    EngineSettings s;
    s.director.amount = 1.0f;
    s.director.seed = 7;
    s.reach = director::Reach::Modulate;
    return s;
}

// A renderer as far as the params go: each frame its hops first, as beginFrame reads them, then the step.
struct Screen {
    Resolver resolver;
    EngineSettings settings;
    SceneParams look;
    int frame = 0;

    const SceneParams& draw(const std::string& style, const Turned& turned) {
        auto& player = resolver.styleKnobs();
        player.aim(turned, style);
        const GeodeSoundFrame sound = heardAt(frame);
        const std::int64_t at = (frame + 1) * kHop;
        if (player.hears()) player.graph().hop(sound, {}, at, kHop);
        player.graph().at(at);
        ++frame;
        StyleContext context;
        context.id = &style;
        context.knobs = turned;
        return resolver.step(look, sound, kDt, settings, context).params;
    }
};

int firstDifference(const SceneParams& a, const SceneParams& b) {
    for (int slot = 0; slot < SceneParams::kFieldCount; ++slot) {
        if (std::bit_cast<std::uint32_t>(a.getSlot(slot)) != std::bit_cast<std::uint32_t>(b.getSlot(slot))) return slot;
    }
    return -1;
}
bool same(const SceneParams& a, const SceneParams& b) { return firstDifference(a, b) < 0; }
std::string nameOf(int slot) { return SceneParams::schema()[static_cast<size_t>(slot)].name; }

float farthest(const SceneParams& a, const SceneParams& b) {
    float most = 0.0f;
    for (int slot = 0; slot < SceneParams::kFieldCount; ++slot) {
        const ParamSpec& spec = SceneParams::schema()[static_cast<size_t>(slot)];
        if (spec.max > spec.min) most = std::max(most, std::fabs(a.getSlot(slot) - b.getSlot(slot)) / (spec.max - spec.min));
    }
    return most;
}

void nothingIsReadForNothing() {
    check(knobsFrom("") == nullptr && knobsFrom("styleknobs|2") == nullptr && knobsFrom("hello") == nullptr, "no turned knob is no knobs");
    check(opened == 0, "and reads no file");
    const int files = static_cast<int>(knobs::graphNames().size() + knobs::partNames().size());
    check(knobsFrom("styleknobs|2\nkifs|detail=1") != nullptr && opened == files, "a turned one reads every file");
    knobsFrom("styleknobs|2\npool|colour=0.3");
    check(opened == files, "once a process");
    const KnobGraphs none([](const std::string&) { return std::nullopt; });
    check(!none.whole() && none.of("kifs") == nullptr && !none.knobsOf("kifs"), "without the files a style has no knobs");
    const TurnedKnobs bare(knobs::SavedKnobs::parse("styleknobs|2\nkifs|detail=1"), none);
    check(!bare.of("kifs"), "and nothing turns");
}

void atRestNothingChanges() {
    size_t styles = 0;
    for (const std::string& style : catalogue::allIds()) {
        // Another style's knobs are all turned; this one's rest.
        static const Turned kifs = knobsFrom(allTurned("kifs"));
        static const Turned pool = knobsFrom(allTurned("pool"));
        Screen plain, resting;
        plain.settings = resting.settings = directed();
        for (int i = 0; i < 90; ++i) {
            const SceneParams was = plain.draw(style, nullptr);
            const int slot = firstDifference(resting.draw(style, style == "kifs" ? pool : kifs), was);
            if (slot < 0) continue;
            check(false, style + " at rest moves " + nameOf(slot) + " on frame " + std::to_string(i));
            break;
        }
        check(!resting.resolver.styleKnobs().playing(), style + " at rest plays no graph");
        ++styles;
    }
    check(styles == catalogue::allIds().size() && styles > 300, "every style");
}

void eachStyleKeepsItsOwn() {
    // One text for both; the screen changes from one style to the other and back.
    const std::string text = allTurned("pool", allTurned("kifs"));
    const Turned both = knobsFrom(text);
    const Turned onlyKifs = knobsFrom(allTurned("kifs"));
    const Turned onlyPool = knobsFrom(allTurned("pool"));
    Screen screen, kifs, pool;
    SceneParams leaving;
    for (int i = 0; i < 40; ++i) {
        leaving = screen.draw("kifs", both);
        const SceneParams alone = kifs.draw("kifs", onlyKifs);
        check(same(leaving, alone), "kifs has its own knobs, whatever pool's say");
        pool.draw("pool", onlyPool);
    }
    // The fade draws `leaving` as it stands; the new style is on its own knobs from its first frame.
    screen.draw("pool", both);
    pool.draw("pool", onlyPool);
    const SceneParams arrived = screen.draw("pool", both);
    check(farthest(arrived, leaving) > 0.05f, "the two differ");
    const SceneParams alone = pool.draw("pool", onlyPool);
    for (int slot = 0; slot < SceneParams::kFieldCount; ++slot) {
        if (screen.resolver.styleKnobs().sets(static_cast<ParamSlot>(slot))) {
            check(arrived.getSlot(slot) == alone.getSlot(slot), "pool starts where its knobs stand, with no glide: " + nameOf(slot));
        }
    }
    Screen bare;
    check(same(screen.draw("plasma", both), bare.draw("plasma", nullptr)), "a style nobody touched starts as it was built");

    // A style drawn beside the one on screen: the look without the other's knobs, then its own.
    SceneParams beside = screen.draw("kifs", both);
    screen.resolver.liftStyleKnobs(beside);
    check(beside.chromaAb == screen.look.chromaAb && beside.knobTexture == screen.look.knobTexture, "and none of its knobs reach a style beside it");
}

void aTurnIsEased() {
    Screen screen, plain;
    const Turned fast = knobsFrom("styleknobs|2\nkaleido|moving_speed=1");
    const float built = screen.look.speed;
    for (int i = 0; i < 10; ++i) screen.draw("kaleido", nullptr);
    float last = screen.draw("kaleido", fast).speed;
    check(last > built && last < built + 0.5f * (2.8f * built - built), "a turn begins from rest");
    for (int i = 0; i < 60; ++i) {
        const float now = screen.draw("kaleido", fast).speed;
        check(now >= last, "it goes one way");
        last = now;
    }
    check(std::fabs(last - 2.8f * built) < 1e-3f, "and gets there");
    screen.draw("kaleido", nullptr);
    check(screen.resolver.styleKnobs().playing(), "back at rest it eases out");
    for (int i = 0; i < 90; ++i) screen.draw("kaleido", nullptr);
    check(!screen.resolver.styleKnobs().playing(), "then the graph is gone");
    for (int i = plain.frame; i < screen.frame; ++i) plain.draw("kaleido", nullptr);
    check(same(screen.draw("kaleido", nullptr), plain.draw("kaleido", nullptr)), "and the picture is the untouched one");
}

void theDirectorLeavesItAlone() {
    // The params the graph's hits move, whose own outs scale with what the director does to the reactions.
    const auto hit = [](const std::string& style, int slot) {
        const auto graph = KnobGraphs::shared(readAsset)->of(style);
        return std::any_of(graph->outs.begin(), graph->outs.end(), [&](const auto& out) { return !out.steady && out.target.slot == slot; });
    };
    size_t held = 0;
    bool movedOne = false;
    bool movesTheRest = false;
    for (const std::string style : {"kifs", "pool", "silk_web", "fluid", "curlflow", "marble_burst", "crystal_tumble", "cymatics", "plasma"}) {
        const Turned turned = knobsFrom(allTurned(style));
        // A minute, for it to commit and roll more than once.
        Screen still, driven, untouched;
        driven.settings = untouched.settings = directed();
        for (int i = 0; i < 60 * 60; ++i) {
            const SceneParams a = still.draw(style, turned);
            const SceneParams b = driven.draw(style, turned);
            const SceneParams c = untouched.draw(style, nullptr);
            for (int slot = 0; slot < SceneParams::kFieldCount; ++slot) {
                const auto param = static_cast<ParamSlot>(slot);
                if (!driven.resolver.styleKnobs().sets(param)) {
                    movesTheRest = movesTheRest || a.getSlot(slot) != b.getSlot(slot);
                    continue;
                }
                if (i == 0) ++held;
                movedOne = movedOne || c.getSlot(slot) != untouched.look.getSlot(slot);
                if (a.getSlot(slot) == b.getSlot(slot) || hit(style, slot)) continue;
                check(false, style + ": the director moves " + nameOf(slot) + ", which a turned knob sets, on frame " + std::to_string(i));
                i = 60 * 60;
                break;
            }
        }
    }
    check(held > 20 && movedOne, "it does move some of them while no knob does");
    check(movesTheRest, "and goes on with every other control");

    // A knob turned under it: no jump out of its hands.
    Screen screen;
    screen.settings = directed();
    const Turned slow = knobsFrom("styleknobs|2\nkaleido|moving_speed=0.45");
    float last = 0.0f;
    for (int i = 0; i < 60 * 20; ++i) last = screen.draw("kaleido", nullptr).speed;
    for (int i = 0; i < 60; ++i) {
        const float now = screen.draw("kaleido", slow).speed;
        check(std::fabs(now - last) < 0.2f, "the control is taken from it over a moment, not in a frame");
        last = now;
    }
}

void anExportDrawsTheScreen() {
    // The screen has had its knobs for a while, turned there by hand; the export starts on them.
    const Turned turned = knobsFrom(allTurned("silk_web"));
    Screen screen, video;
    for (int i = 0; i < 30; ++i) screen.draw("silk_web", nullptr);
    for (int i = 0; i < 150; ++i) screen.draw("silk_web", turned);
    for (int i = 0; i < 360; ++i) {
        const SceneParams live = screen.draw("silk_web", turned);
        const SceneParams rendered = video.draw("silk_web", turned);
        if (i < 180) continue;  // the pre-roll: its first kick is cut in two, and light falls slowly from one to the next
        const float apart = farthest(live, rendered);
        check(apart < 1e-4f, "frame " + std::to_string(i) + " of an export is the screen's, not " + std::to_string(apart) + " away");
        if (apart >= 1e-4f) break;
    }
    // Rendered twice, and from the text rather than from the screen's own knobs: the same bits.
    Screen again;
    const Turned read = knobsFrom(allTurned("silk_web"));
    video = Screen();
    for (int i = 0; i < 120; ++i) check(same(video.draw("silk_web", turned), again.draw("silk_web", read)), "every render is the same");
}

void theHitsPlay() {
    const Turned hits = knobsFrom("styleknobs|2\nplasma|hits=1");
    Screen turned, plain;
    float most = 0.0f;
    for (int i = 0; i < 60; ++i) most = std::max(most, farthest(turned.draw("plasma", hits), plain.draw("plasma", nullptr)));
    const auto graph = KnobGraphs::shared(readAsset)->of("plasma");
    const bool has = graph != nullptr && std::any_of(graph->outs.begin(), graph->outs.end(), [](const auto& out) { return !out.steady; });
    check(!has || most > 0.01f, "a kick moves the picture once its knob is up: " + std::to_string(most));
}

void theTextTurnsThem() {
    const std::string rows = geode_style_knobs(&manager, "kifs");
    check(std::count(rows.begin(), rows.end(), '\n') == 8 && std::count(rows.begin(), rows.end(), '\t') == 8 * 6, "eight lines of seven");
    check(rows.starts_with("hits\t") && rows.find("\nkick_bulge\t") != std::string::npos, "its hits first, then its second sound knob");
    check(std::string(geode_style_knobs(&manager, "no_such_style")).empty() && std::string(geode_style_knobs(&manager, nullptr)).empty(),
          "an unknown style has none");
    const std::string one = geode_style_knobs_turn(&manager, "", "kifs", "detail", 0.75f);
    check(one == "styleknobs|2\nkifs|detail=0.75", "one knob turned: " + one);
    const std::string two = geode_style_knobs_turn(&manager, one.c_str(), "pool", "chop", 9.0f);
    check(two == "styleknobs|2\nkifs|detail=0.75\npool|chop=1", "held to its range: " + two);
    check(geode_style_knobs_turn(&manager, two.c_str(), "kifs", "nothing", 1.0f) == two, "an unknown knob changes nothing");
    check(geode_style_knobs_turn(&manager, two.c_str(), "kifs", "detail", std::nanf("")) == two, "nor does no number");
    check(std::string(geode_style_knobs_turn(&manager, one.c_str(), "kifs", "detail", 0.5f)).empty(), "at rest it is forgotten");
    check(geode_style_knobs_reset(two.c_str(), "pool") == one, "a reset leaves the other styles");
    std::array<float, 8> values{};
    check(geode_style_knobs_values(&manager, two.c_str(), "kifs", values.data(), 8) == 8 && values[2] == 0.75f && values[0] == 0.5f,
          "where each stands, in order");
    check(geode_style_knobs_values(&manager, two.c_str(), "kifs", values.data(), 7) == 0, "never past the room given");
    check(geode_style_knobs_values(&manager, nullptr, "no_such_style", values.data(), 8) == 0, "none for an unknown style");
}

}  // namespace

int main() {
    nothingIsReadForNothing();
    atRestNothingChanges();
    eachStyleKeepsItsOwn();
    aTurnIsEased();
    theDirectorLeavesItAlone();
    anExportDrawsTheScreen();
    theHitsPlay();
    theTextTurnsThem();
    if (failures > 0) {
        std::printf("%d check(s) failed\n", failures);
        return 1;
    }
    std::printf("style knobs in the engine: all checks passed\n");
    return 0;
}
