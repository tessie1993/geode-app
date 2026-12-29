// Host test of the eight knobs of every style (core/viz/knobs, app/src/main/assets/sound_nodes/knobs), over the real
// catalogue, params and graph files: every file loads by itself, a family's with six knobs and a part's with one; each
// style has its eight, named, explained and short enough for a dial, from a family and two parts that do not do what the
// other knobs do; everything a knob moves reaches the style, by the rule style_reads_test holds the shaders and scenes to;
// at rest no look, whatever its values, changes by a bit, sound or none; both ends of every knob move the picture's params,
// past the flash limits too; no sound turns the view. Then the saved form: round trips, unknown ids, hostile text, the
// bounds.
//
//   style_knob_table_test [app/src/main/assets/sound_nodes/knobs/] [core/tests/style_param_gaps.txt]
//
// Prints the names a small dial may have to shorten.
#include <algorithm>
#include <bit>
#include <cctype>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <limits>
#include <map>
#include <memory>
#include <optional>
#include <random>
#include <set>
#include <sstream>
#include <string>
#include <vector>

#include "viz/knobs/KnobGraphs.hpp"
#include "viz/knobs/SavedKnobs.hpp"
#include "viz/knobs/StyleKnobs.hpp"
#include "viz/modulation/VisualSafety.hpp"
#include "viz/nodes/GraphPlayer.hpp"
#include "viz/nodes/ParamTargets.hpp"
#include "viz/panel/ParamRandomizer.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"

namespace {

using namespace geode::viz;
using knobs::About;
using knobs::Knob;
using knobs::SavedKnobs;

constexpr size_t kDialName = 14;  // letters that fit under a small dial
constexpr size_t kLongestName = 16;
constexpr size_t kMostWords = 3;
constexpr size_t kSameTwoParts = 83;  // a quarter of the styles

int failures = 0;

void check(bool ok, const std::string& what) {
    if (ok) return;
    std::printf("FAIL %s\n", what.c_str());
    ++failures;
}

std::string readFile(const std::string& path) {
    std::ifstream in(path, std::ios::binary);
    std::ostringstream bytes;
    bytes << in.rdbuf();
    return bytes.str();
}

using Graph = std::shared_ptr<const nodes::Program>;

// Every graph file by itself, by its name: the families and the parts.
using Files = std::map<std::string, Graph, std::less<>>;

Files loadFiles(const std::string& root) {
    Files out;
    const auto load = [&](const std::string& folder, std::string_view name, size_t knobCount) {
        const std::string text = readFile(root + folder + std::string(name) + ".json");
        check(!text.empty(), std::string(name) + ".json is there");
        const nodes::Loaded loaded = nodes::loadForParams(text);
        check(loaded.program != nullptr, std::string(name) + ".json loads: " + loaded.error.text());
        if (!loaded.program) return;
        check(loaded.program->knobs.size() == knobCount, std::string(name) + " has " + std::to_string(knobCount) + " knobs");
        check(out.emplace(name, loaded.program).second, std::string(name) + " is one file");
    };
    for (const std::string_view name : knobs::graphNames()) load("", name, knobs::kPerStyle - 2);
    for (const std::string_view name : knobs::partNames()) {
        load("parts/", name, 1);
        if (out.contains(name)) check(out.at(std::string(name))->knobs[0].id == name, std::string(name) + "'s knob has the part's name for an id");
    }
    const auto filesIn = [](const std::string& folder) {
        size_t files = 0;
        for (const auto& entry : std::filesystem::directory_iterator(folder)) files += entry.path().extension() == ".json" ? 1 : 0;
        return files;
    };
    check(filesIn(root) == knobs::graphNames().size() && filesIn(root + "parts/") == knobs::partNames().size(), "no graph file that no style uses");
    return out;
}

// The knobs' graphs as the app reads them.
knobs::KnobGraphs graphsIn(const std::string& root) {
    return knobs::KnobGraphs([root](const std::string& path) -> std::optional<std::string> {
        const std::string folder = "sound_nodes/knobs/";
        check(path.starts_with(folder), path + " is in the knobs' folder");
        const std::string text = readFile(root + path.substr(folder.size()));
        return text.empty() ? std::nullopt : std::optional(text);
    });
}

std::string lower(std::string s) {
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return s;
}

std::vector<std::string> wordsOf(const std::string& name) {
    std::vector<std::string> words;
    std::istringstream in(lower(name));
    for (std::string word; in >> word;) words.push_back(word);
    return words;
}

// What a name says once the case, the order of its words, a plural and the drum that drives it are left out: "Beat opening"
// and "Openings" are one name to a person who looks for a knob. A tune that moves the hue is not: "Melody colours" is no "Colour".
std::set<std::string> gistOf(const std::string& name) {
    static const std::set<std::string> kDrums = {"beat", "kick", "bass", "snare", "note", "hat", "drum", "voice"};
    std::set<std::string> gist;
    const std::vector<std::string> words = wordsOf(name);
    for (size_t i = 0; i < words.size(); ++i) {
        if (i == 0 && words.size() > 1 && kDrums.contains(words[i])) continue;
        std::string word = words[i];
        if (word.size() > 1 && word.back() == 's') word.pop_back();
        gist.insert(word);
    }
    return gist;
}

// Letters, single spaces and a hyphen inside a word, a capital first and nowhere else.
bool plainlyWritten(const std::string& name) {
    if (name.empty() || name.back() == ' ' || name.back() == '-' || std::isupper(static_cast<unsigned char>(name.front())) == 0) return false;
    for (size_t i = 1; i < name.size(); ++i) {
        const bool letter = name[i] >= 'a' && name[i] <= 'z';
        const bool joint = (name[i] == ' ' || name[i] == '-') && name[i - 1] != ' ' && name[i - 1] != '-';
        if (!letter && !joint) return false;
    }
    return true;
}

// Words that do not say what a knob does when they stand alone.
bool vague(const std::string& name) {
    static const std::set<std::string> kVague = {"amount",   "build", "depth", "detail", "distance", "effect", "flow",  "form",    "height", "hits",
                                                 "movement", "music", "pulse", "shape",  "size",     "space",  "style", "texture", "tone",   "width"};
    return kVague.contains(lower(name));
}

// What a loud passage sounds like to a graph, with `hit` on every drum at once.
GeodeSoundFrame frameOf(float hit) {
    GeodeSoundFrame f{};
    f.drive = 1.0f;
    f.kick = f.snare = f.hat = hit;
    f.bass = f.bassAtt = f.rms = 0.8f;
    f.low = f.middle = f.high = f.level = 0.9f;
    f.pitchHeight = 0.8f;
    f.chordHue = 0.25f;
    return f;
}

// `look` after a graph whose knobs stand where `setup` has them, 60 frames after it was set: with `sound`, on the strongest
// frame of a hit; without, before the first sound.
struct Drawn {
    SceneParams look;
    bool sameThroughout = true;  // every frame drew the same
};
Drawn draw(const nodes::Setup& setup, const SceneParams& look, bool sound, int watch = -1) {
    nodes::GraphPlayer player;
    player.set(setup);
    Drawn out;
    out.look = look;
    constexpr std::int64_t kHop = 512;
    for (int i = 0; i < 60; ++i) {
        if (sound) {
            player.hop(frameOf(i == 20 ? 1.0f : 0.0f), {}, (i + 1) * kHop, kHop);
            player.at((i + 1) * kHop);
        }
        player.settle(1.0f / 60.0f);
        SceneParams p = look;
        player.applySteady(p);
        player.apply(p);
        for (int slot = 0; slot < SceneParams::kFieldCount; ++slot) {
            if (std::bit_cast<std::uint32_t>(p.getSlot(slot)) != std::bit_cast<std::uint32_t>(look.getSlot(slot))) out.sameThroughout = false;
        }
        const bool further = watch >= 0 && std::fabs(p.getSlot(watch) - look.getSlot(watch)) > std::fabs(out.look.getSlot(watch) - look.getSlot(watch));
        if (watch < 0 || further) out.look = p;
    }
    return out;
}

nodes::Setup turned(const Graph& graph, const std::string& knob, float value) {
    nodes::Setup setup(graph);
    check(setup.turn(knob, value), "the graph has the knob " + knob);
    return setup;
}

// The knobs an out hears, by their place, and whether it hears a sound.
struct Feeds {
    std::set<int> knobs;
    bool sound = false;
};
Feeds feedsOf(const nodes::Program& graph, int op) {
    Feeds out;
    std::vector<int> todo{op};
    while (!todo.empty()) {
        const nodes::Program::Op& at = graph.ops[static_cast<size_t>(todo.back())];
        todo.pop_back();
        if (at.type == nodes::NodeType::Knob) out.knobs.insert(at.at);
        if (at.type == nodes::NodeType::Source) out.sound = true;
        for (size_t i = 0; i < at.inputs; ++i) todo.push_back(at.in[i]);
    }
    return out;
}

const std::string& labelOf(int slot) {
    static std::vector<std::string> labels = [] {
        std::vector<std::string> all;
        for (int s = 0; s < SceneParams::kFieldCount; ++s) all.emplace_back(SceneParams::meta(static_cast<ParamSlot>(s)).label);
        return all;
    }();
    return labels[static_cast<size_t>(slot)];
}

// The params the knob at `place` moves; with `heard` only those a sound moves.
std::set<int> movedBy(const nodes::Program& graph, int place, bool heard = false) {
    std::set<int> out;
    for (const nodes::Program::Out& o : graph.outs) {
        const Feeds feeds = feedsOf(graph, o.op);
        if (feeds.knobs.contains(place) && (!heard || feeds.sound)) out.insert(o.target.slot);
    }
    return out;
}

bool share(const std::set<int>& a, const std::set<int>& b) {
    return std::any_of(a.begin(), a.end(), [&](int slot) { return b.contains(slot); });
}

// The owner's rule: nothing lights the whole picture on a drum hit. So no file that hears one has an out on the picture's light,
// but for a knob's own steady one. A drum is in the level of its band too: a light that follows one rises over half a second.
void noDrumFlashes(const std::string& root) {
    const auto look = [](const std::string& path) {
        std::istringstream in(readFile(path));
        bool drum = false;
        bool band = false;
        bool eased = false;
        std::vector<std::string> lights;
        for (std::string line; std::getline(in, line);) {
            for (const char* source : {"kick", "snare", "hat", "transient", "onset"}) drum = drum || line.find("\"source\": \"" + std::string(source)) != std::string::npos;
            for (const char* source : {"bass", "mid", "treble", "vol", "low", "middle", "high", "level", "rms", "loudness"}) band = band || line.find("\"source\": \"" + std::string(source)) != std::string::npos;
            eased = eased || (line.find("\"type\": \"lag\"") != std::string::npos && line.find("\"rise\": 0.5,") != std::string::npos);
            for (const char* light : {"intensity", "brightness", "bloom", "exposure"}) {
                if (line.find("\"target\": \"" + std::string(light) + "\"") != std::string::npos && line.find("steady") == std::string::npos) lights.push_back(light);
            }
        }
        check(!drum || lights.empty(), path + ": a drum does not light the picture");
        check(!band || lights.empty() || eased, path + ": a light that follows a band's level rises slowly");
    };
    for (const std::string_view name : knobs::graphNames()) look(root + std::string(name) + ".json");
    for (const std::string_view name : knobs::partNames()) look(root + "parts/" + std::string(name) + ".json");
}

// Extra effects (Settings > Performance) is a switch of its own, on or off for every style. What it turns off is no style's to
// turn: a knob there would do nothing. Silk's trails are its own, not the pass this is about.
void noKnobOnExtraEffects(const std::string& root) {
    const auto look = [](const std::string& path, bool trailsToo) {
        const std::string text = readFile(path);
        for (const std::string extra : {"sharpen", "edgeGlow", "edgeHue", "fluidBloom", "trailZoom", "trailWarp", "trailLength", "trails"}) {
            if (!trailsToo && extra == "trailLength") continue;
            check(text.find("\"target\": \"" + extra + "\"") == std::string::npos, path + ": " + extra + " belongs to Extra effects");
        }
    };
    for (const std::string_view name : knobs::graphNames()) look(root + std::string(name) + ".json", false);
    for (const std::string_view name : knobs::partNames()) look(root + "parts/" + std::string(name) + ".json", true);
}

// The table: 335 styles, eight places each, and every word a person reads.
void everyStyleHasItsEight(const knobs::KnobGraphs& graphs) {
    std::map<std::string, std::string> longNames;
    std::map<std::pair<std::string, std::string>, size_t> pairs;
    std::set<std::string> used;
    size_t styles = 0;
    check(graphs.whole(), "every file is read");
    for (const std::string& id : catalogue::allIds()) {
        const Graph graph = graphs.of(id);
        check(graph != nullptr, id + " has a graph");
        const auto eight = graphs.knobsOf(id);
        check(eight.has_value(), id + " has its eight knobs");
        if (!graph || !eight) continue;
        ++styles;
        std::set<std::string> ids;
        std::set<std::set<std::string>> gists;
        for (int place = 0; place < knobs::kPerStyle; ++place) {
            const Knob& k = (*eight)[static_cast<size_t>(place)];
            const std::string what = id + ", knob " + std::to_string(place + 1) + " (" + k.name + ")";
            ids.insert(k.id);
            gists.insert(gistOf(k.name));
            check(!k.name.empty() && !k.caption.empty(), what + " has a name and a caption");
            check(k.name.size() <= kLongestName && wordsOf(k.name).size() <= kMostWords, what + ": its name fits a dial");
            check(plainlyWritten(k.name), what + ": its name is plain words, a capital first");
            check(!vague(k.name), what + ": its name says what it does");
            check(k.caption.find('\n') == std::string::npos, what + " is one line each");
            check(k.min <= k.rest && k.rest < k.max, what + " rests in its range and turns up");
            check((k.about == About::Sound) == (place < 2), what + ": the first two are about the sound, the rest about the look");
            if (k.name.size() > kDialName) longNames[k.name] = id;
        }
        check(ids.size() == knobs::kPerStyle, id + ": no id twice");
        check(gists.size() == knobs::kPerStyle, id + ": no name twice or nearly so, so the names tell the eight apart");
        const knobs::Parts parts = knobs::partsOf(id);
        check((*eight)[1].id == parts.sound && eight->back().id == parts.look, id + ": its own two are the second and the last");
        used.insert({std::string(parts.sound), std::string(parts.look)});
        ++pairs[{std::string(parts.sound), std::string(parts.look)}];
        const std::set<int> heard = movedBy(*graph, 1, true);
        const std::set<int> last = movedBy(*graph, knobs::kPerStyle - 1);
        check(!share(heard, movedBy(*graph, 0, true)), id + ": its two sound knobs do not answer with the same control");
        for (int place = 0; place + 1 < knobs::kPerStyle; ++place) {
            check(!share(last, movedBy(*graph, place)), id + ": its last knob moves nothing knob " + std::to_string(place + 1) + " moves");
        }
    }
    check(styles == 335 && catalogue::allIds().size() == 335, "all 335 styles, and not " + std::to_string(styles));
    for (const std::string_view part : knobs::partNames()) check(used.contains(std::string(part)), std::string(part) + " is a style's");
    for (const auto& [two, count] : pairs) {
        check(count <= kSameTwoParts, two.first + " with " + two.second + " is on " + std::to_string(count) + " styles, more than a quarter");
    }
    check(knobs::graphName("no_such_style").empty() && knobs::partsOf("no_such_style").look.empty(), "an unknown style has no graph");
    check(knobs::graphName("water") == "pool" && graphs.of("water") == graphs.of("pool"), "a retired id has its successor's");
    if (const Graph fluid = graphs.of("fluid")) {
        check(!knobs::knobsOf("kifs", *fluid).has_value(), "a graph that is not the style's gives none");
        check(!knobs::knobsOf("no_such_style", *fluid).has_value(), "nor does an unknown style");
    }
    std::printf("%zu pairs of parts\nnames over %zu letters:", pairs.size(), kDialName);
    for (const auto& [name, id] : longNames) std::printf(" \"%s\" (%s)", name.c_str(), id.c_str());
    std::printf("\n");
}

// reaches() is what the engine offers a style, and style_reads_test holds every offered field to being read, but for the
// ones its gaps file lists.
void everyTargetReachesItsStyle(const knobs::KnobGraphs& graphs, const std::string& gapsPath) {
    std::set<std::string> gaps;
    std::istringstream lines(readFile(gapsPath));
    check(!lines.str().empty(), "the gaps file is there");
    for (std::string line; std::getline(lines, line);) {
        const size_t colon = line.find(':');
        if (line.empty() || line[0] == '#' || colon == std::string::npos) continue;
        std::istringstream fields(line.substr(colon + 1));
        for (std::string field; fields >> field;) gaps.insert(line.substr(0, colon) + ":" + field);
    }
    for (const std::string& id : catalogue::allIds()) {
        const Graph graph = graphs.of(id);
        if (!graph) continue;
        for (const nodes::Program::Out& out : graph->outs) {
            check(randomizer::reaches(labelOf(out.target.slot), id) && !gaps.contains(id + ":" + out.name), id + " reads " + out.name);
        }
    }
}

void everyOutBelongsToAKnob(const knobs::KnobGraphs& graphs) {
    // What stands the view on its side or swings it round. The owner's rule: no sound turns the view.
    static const std::set<std::string> kTurns = {"rotation", "sway",    "motionDrift", "twist",     "diveTwist", "camYaw",
                                                 "camPitch", "camRoll", "camOrbit",    "camPath",   "camFly",    "camShake"};
    for (const std::string& name : catalogue::allIds()) {
        const Graph graph = graphs.of(name);
        if (!graph) continue;
        std::set<int> moved;
        for (const nodes::Program::Out& out : graph->outs) {
            const Feeds feeds = feedsOf(*graph, out.op);
            check(feeds.knobs.size() == 1, name + ": one knob moves " + out.name);
            check(out.steady == !feeds.sound, name + ": " + out.name + " is steady unless a sound feeds it");
            check(!feeds.sound || !kTurns.contains(out.name), name + ": no sound turns the view by " + out.name);
            check(SceneParams::schema()[static_cast<size_t>(out.target.slot)].kind != ParamKind::Circular || !out.multiply, name + ": a hue is added to");
            moved.merge(std::set<int>(feeds.knobs));
        }
        check(moved.size() == static_cast<size_t>(knobs::kPerStyle), name + ": every knob moves something");
    }
}

// A look for restChangesNoLook: as built, then the ends of every range, then anything between.
SceneParams lookOf(int i, std::mt19937& rng) {
    SceneParams look;
    for (int slot = 0; i > 0 && slot < SceneParams::kFieldCount; ++slot) {
        if (SceneParams::retired(static_cast<ParamSlot>(slot))) continue;
        const ParamSpec& spec = SceneParams::schema()[static_cast<size_t>(slot)];
        std::uniform_real_distribution<float> any(spec.min, spec.max);
        const float v = i == 1 ? spec.min : i == 2 ? spec.max : any(rng);
        look.setSlot(slot, spec.kind == ParamKind::Float || spec.kind == ParamKind::Circular ? v : std::round(v));
    }
    return look;
}

// Every file by itself on many looks, then every style's eight together on a few.
void restChangesNoLook(const Files& files, const knobs::KnobGraphs& graphs) {
    std::mt19937 rng(20261229);
    const auto atRest = [&](const std::string& name, const Graph& graph, int looks) {
        const nodes::Setup rest(graph);
        for (int i = 0; i < looks; ++i) {
            const SceneParams look = lookOf(i, rng);
            check(draw(rest, look, false).sameThroughout, name + " at rest changes no look before a sound (" + std::to_string(i) + ")");
            check(draw(rest, look, true).sameThroughout, name + " at rest changes no look on a hit (" + std::to_string(i) + ")");
        }
    };
    for (const auto& [name, graph] : files) atRest(name, graph, 60);
    for (const std::string& id : catalogue::allIds()) {
        if (const Graph graph = graphs.of(id)) atRest(id, graph, 4);
    }
}

// Each end of each knob moves a param by a twentieth of its range at least, and safety::apply lets all of it through.
void bothEndsChangeSomething(const knobs::KnobGraphs& graphs) {
    const SceneParams built;
    std::set<std::string> done;  // the file, the knob and its end: the same for many styles
    for (const std::string& id : catalogue::allIds()) {
        const Graph graph = graphs.of(id);
        const auto eight = graphs.knobsOf(id);
        if (!eight) continue;
        const knobs::Parts parts = knobs::partsOf(id);
        for (int place = 0; place < knobs::kPerStyle; ++place) {
            const Knob& knob = (*eight)[static_cast<size_t>(place)];
            for (const float end : {knob.min, knob.max}) {
                if (end == knob.rest) continue;  // a knob that only opens upward
                const bool part = knob.id == parts.sound || knob.id == parts.look;
                const std::string what = std::string(part ? "parts" : knobs::graphName(id)) + ", " + knob.id + " at " + std::to_string(end);
                if (!done.insert(what).second) continue;
                float most = 0.0f;
                for (const nodes::Program::Out& out : graph->outs) {
                    const Feeds feeds = feedsOf(*graph, out.op);
                    if (!feeds.knobs.contains(place)) continue;
                    const int slot = out.target.slot;
                    const ParamSpec& spec = SceneParams::schema()[static_cast<size_t>(slot)];
                    const SceneParams p = draw(turned(graph, knob.id, end), built, feeds.sound, slot).look;
                    const float moved = p.getSlot(slot) - built.getSlot(slot);
                    most = std::max(most, std::fabs(moved) / (spec.max - spec.min));
                    check(safety::apply(p).getSlot(slot) == p.getSlot(slot), what + ": the flash limits let " + out.name + " through");
                }
                check(most >= 0.05f, what + " changes something: " + std::to_string(most));
            }
        }
    }
}

// The ends the plan promises (knobs.csv's "moves"), on a look as built.
void theEndsAreThePlans(const Files& files) {
    struct End {
        const char* file;
        const char* knob;
        const char* param;
        float low, high;
    };
    static constexpr End kEnds[] = {
        {"six_knobs", "hits", "knobPulse", 0.0f, 1.0f},
        {"six_knobs", "detail", "knobTexture", 0.0f, 1.0f},
        {"six_knobs", "movement", "knobFlow", 0.0f, 1.0f},
        {"six_knobs", "colour", "knobTone", 0.0f, 1.0f},
        {"six_knobs", "amount", "knobBuild", 0.0f, 1.0f},
        {"six_knobs", "distance", "knobSpace", 0.0f, 1.0f},
        {"six_knobs_light", "amount", "knobBuild", 0.0f, 1.0f},
        {"six_knobs_light", "amount", "knobPulse", 0.0f, 1.0f},
        {"life", "flow", "knobFlow", 0.5f, 1.0f},
        {"life", "distance", "zoom", 0.6f, 2.0f},
        {"silk", "trails", "trailLength", 0.05f, 0.98f},
        {"silk", "ripple", "warp", 0.0f, 0.8f},
        {"silk", "ripple", "ripple", 0.0f, 0.4f},
        {"silk", "spread", "hueRange", 0.2f, 1.5f},
        {"silk", "colour", "colorShift", -0.5f, 0.5f},
        {"acid", "melt", "turbulence", 0.0f, 1.5f},
        {"acid", "twist", "twist", -1.0f, 1.0f},
        {"mycelium", "glow", "bloom", 0.0f, 0.6f},
        {"cymatics", "ring", "cymaticsRing", 0.0f, 1.0f},
        {"cymatics", "size", "cymaticsScale", 1.2f, 7.0f},
        {"cymatics", "lines", "cymaticsLine", 0.2f, 2.0f},
        {"cymatics", "lines", "cymaticsGlow", 0.3f, 2.0f},
        {"cymatics", "shimmer", "cymaticsIridescence", 0.0f, 1.0f},
        {"cymatics", "shimmer", "cymaticsCaustic", 0.0f, 1.5f},
        {"cymatics", "fill", "cymaticsFill", 0.0f, 1.0f},
        {"fluid", "splash", "fluidSplatForce", 0.2f, 3.0f},
        {"fluid", "splash", "fluidRadiusPulse", 0.0f, 1.0f},
        {"fluid", "swirl", "fluidCurl", 0.0f, 50.0f},
        {"fluid", "swirl", "fluidVelocityDissipation", 1.5f, 0.0f},
        {"fluid", "ink", "fluidDensityDissipation", 3.0f, 0.2f},
        {"fluid", "glow", "fluidBloomIntensity", 0.1f, 2.0f},
        {"fluid", "glow", "fluidSunraysWeight", 0.3f, 1.0f},
        {"fluid", "drop", "fluidSplatRadius", 0.04f, 0.3f},
        {"curl_flow", "size", "particleSize", 0.4f, 2.5f},
        {"marble_burst", "size", "particleSize", 0.4f, 2.5f},
        {"marble_burst", "stay", "fluidParticleLife", 1.5f, 15.0f},
        {"marble_burst", "air", "fluidParticleDrag", 0.05f, 0.95f},
        {"marble_burst", "wildness", "turbulence", 0.0f, 1.5f},
        {"crystal_tumble", "size", "particleSize", 0.4f, 2.5f},
        {"crystal_tumble", "stay", "fluidParticleLife", 1.5f, 15.0f},
        {"pool", "tilt", "morph", 0.0f, 1.0f},
        {"pool", "depth", "warp", 0.0f, 1.0f},
        {"morph_world", "view", "camFov", 0.7f, 1.6f},
        {"soft_glow", "soft_glow", "bloom", 0.0f, 0.6f},
        {"repeat_grid", "repeat_grid", "tile", 1.0f, 4.0f},
        {"far_layer", "far_layer", "backLayer", 0.0f, 1.0f},
        {"shape_morph", "shape_morph", "morph", 0.0f, 1.0f},
        {"space_bend", "space_bend", "warp", 0.0f, 0.9f},
        {"side_twist", "side_twist", "twist", -0.85f, 0.85f},
        {"colour_range", "colour_range", "hueRange", 0.1f, 1.5f},
        {"warm_cold", "warm_cold", "temperature", -1.0f, 1.0f},
        {"pale_vivid", "pale_vivid", "saturation", 0.1f, 1.5f},
        {"print_dots", "print_dots", "halftone", 0.0f, 0.9f},
        {"flat_steps", "flat_steps", "posterize", 0.0f, 1.0f},
        {"colour_fringes", "colour_fringes", "chromaAb", 0.0f, 1.0f},
        {"lens_bulge", "lens_bulge", "fisheye", -0.85f, 0.85f},
        {"view_width", "view_width", "camFov", 0.6f, 1.7f},
        {"flight_speed", "flight_speed", "camFly", 0.0f, 2.25f},
        {"moving_speed", "moving_speed", "speed", 0.2f, 2.8f},
        {"endless_dive", "endless_dive", "camFlat", 0.0f, 1.0f},
        {"old_film", "old_film", "scanlines", 0.0f, 0.8f},
        {"other_shape", "other_shape", "formula", 0.0f, 1.0f},
    };
    const SceneParams built;
    for (const End& e : kEnds) {
        const auto graph = files.find(e.file);
        if (graph == files.end()) continue;
        const auto& all = graph->second->knobs;
        const auto knob = std::find_if(all.begin(), all.end(), [&](const auto& k) { return k.id == e.knob; });
        check(knob != all.end(), std::string(e.file) + " has " + e.knob);
        if (knob == all.end()) continue;
        const int slot = SceneParams::slotOf(e.param);
        const float low = draw(turned(graph->second, e.knob, knob->min), built, false).look.getSlot(slot);
        const float high = draw(turned(graph->second, e.knob, knob->max), built, false).look.getSlot(slot);
        const float within = 2e-5f * std::max(1.0f, std::fabs(e.high) + std::fabs(e.low));
        check(std::fabs(low - e.low) <= within && std::fabs(high - e.high) <= within,
              std::string(e.file) + ", " + e.knob + ": " + e.param + " goes from " + std::to_string(low) + " to " + std::to_string(high));
    }
}

void aKnobMovesTheLooksOwnValue(const Files& files) {
    const auto pace = files.find("moving_speed");
    const auto swell = files.find("bass_swell");
    if (pace == files.end() || swell == files.end()) return;
    const int speed = SceneParams::slotOf("speed");
    const int zoom = SceneParams::slotOf("zoom");
    SceneParams look;
    look.setSlot(speed, 0.4f);
    check(std::fabs(draw(turned(pace->second, "moving_speed", 1.0f), look, false).look.getSlot(speed) - 1.12f) < 1e-5f, "a slow look at the top is 2.8 times itself");
    check(draw(turned(swell->second, "bass_swell", 1.0f), look, true, zoom).look.getSlot(zoom) > 1.2f, "the bass moves a look that hears it");
    look.setSlot(SceneParams::slotOf("reactAmount"), 0.0f);
    check(draw(turned(swell->second, "bass_swell", 1.0f), look, true).sameThroughout, "a look that is deaf to the music stays so");
}

void whatIsSavedComesBack(const knobs::KnobGraphs& graphs) {
    if (!graphs.knobsOf("kifs") || !graphs.knobsOf("plasma") || !graphs.knobsOf("pool")) return;
    const auto of = [](const knobs::Knobs& eight, const std::string& id) {
        return *std::find_if(eight.begin(), eight.end(), [&](const Knob& k) { return k.id == id; });
    };
    const knobs::Knobs kifs = *graphs.knobsOf("kifs");
    const knobs::Knobs plasma = *graphs.knobsOf("plasma");
    const knobs::Knobs water = *graphs.knobsOf("pool");
    SavedKnobs saved;
    check(saved.empty() && saved.text().empty(), "nothing turned is no text");
    check(saved.set("kifs", of(kifs, "distance"), 0.25f) && saved.set("kifs", of(kifs, "detail"), 0.8f) && saved.set("water", of(water, "tilt"), 7.0f), "knobs are kept");
    check(saved.text() == "styleknobs|2\nkifs|detail=0.8|distance=0.25\npool|tilt=1", "one line a style, by id, held to the range: " + saved.text());
    check(SavedKnobs::parse(saved.text()) == saved, "the text reads back the same");
    check(saved.valueOf("kifs", of(kifs, "detail")) == 0.8f && saved.valueOf("kifs", of(kifs, "hits")) == 0.5f, "a knob stands where it was left, or at rest");
    check(saved.valueOf("plasma", of(plasma, "detail")) == 0.5f, "one style's knob is not another's");
    nodes::Setup setup(graphs.of("kifs"));
    saved.turn("kifs", setup);
    check(setup.knobs[2] == 0.8f && setup.knobs[6] == 0.25f && setup.knobs[0] == 0.5f, "and the graph's knobs with it");
    check(saved.set("plasma", of(plasma, "movement"), 0.1f) && saved.text().find("plasma") == std::string::npos, "a knob that only opens upward holds nothing below rest");
    check(!saved.set("kifs", of(kifs, "detail"), std::numeric_limits<float>::quiet_NaN()) && saved.valueOf("kifs", of(kifs, "detail")) == 0.8f, "no number changes nothing");
    saved.set("kifs", of(kifs, "detail"), 0.5f);
    check(saved.text() == "styleknobs|2\nkifs|distance=0.25\npool|tilt=1", "a knob back at rest is forgotten");
    saved.reset("kifs");
    saved.set("pool", of(water, "tilt"), 0.0f);
    check(saved.empty(), "and a style with none left is too");

    // Every style, every knob, at values that take all nine digits.
    std::mt19937 rng(7);
    for (const std::string& id : catalogue::allIds()) {
        const auto eight = graphs.knobsOf(id);
        if (!eight) continue;
        for (const Knob& k : *eight) check(saved.set(id, k, std::uniform_real_distribution<float>(k.min, k.max)(rng)), id + " keeps " + k.id);
    }
    const std::string all = saved.text();
    check(SavedKnobs::parse(all) == saved, "all 335 styles read back bit for bit");
    check(all.size() < SavedKnobs::kMaxTextBytes / 4, "in " + std::to_string(all.size()) + " bytes, far under the limit");
}

void aBadTextIsReadAsFarAsItGoes(const Files& files) {
    const std::string kept = "styleknobs|2\nkifs|detail=0.8|glitter=3\nnext_years_style|sparkle=0.1";
    check(SavedKnobs::parse(kept).text() == kept, "a style and a knob this build does not know are kept");
    if (const auto six = files.find("six_knobs"); six != files.end()) {
        nodes::Setup setup(six->second);
        SavedKnobs::parse("styleknobs|2\nkifs|glitter=3|detail=9").turn("kifs", setup);
        check(setup.knobs[1] == 1.0f && setup.knobs[0] == 0.5f, "the unknown turns nothing, and a value past the range stops at its end");
    }
    for (const char* none : {"", "{}", "styleknobs|1\nplasma|0.9|0.5|0.5|0.5|0.5|0.5", "styleknobs|3\nkifs|detail=1", "styleknobs|2", "styleknobs|2\n\n\n", "styleknobs|2\n|\n|||\n=\nkifs\nkifs|"}) {
        check(SavedKnobs::parse(none).empty(), std::string("nothing in: ") + none);
    }
    const SavedKnobs some = SavedKnobs::parse(
        "styleknobs|2\nkifs|detail=x|side_twist=nan|colour=inf|hits=1e999|amount=|=1|co lour=1|distance=0.7\r|movement=0.25=1|movement=0.3|movement=0.4\n"
        "kifs|detail=1\nki fs|detail=1\nwater|tilt=0.5\npool|tilt=1");
    check(some.text() == "styleknobs|2\nkifs|movement=0.3\npool|tilt=0.5", "only what makes sense, the first of two, a retired id as its successor: " + some.text());
    std::string many = "styleknobs|2";
    for (size_t i = 0; i < SavedKnobs::kMaxStyles + 50; ++i) many += "\ns" + std::to_string(i) + "|a=1";
    const std::string held = SavedKnobs::parse(many).text();
    check(static_cast<size_t>(std::count(held.begin(), held.end(), '\n')) == SavedKnobs::kMaxStyles, "no more styles than the limit");
    std::string wide = "styleknobs|2\nkifs";
    for (int i = 0; i < 100; ++i) wide += "|k" + std::to_string(i) + "=1";
    const std::string few = SavedKnobs::parse(wide).text();
    check(static_cast<size_t>(std::count(few.begin(), few.end(), '=')) == SavedKnobs::kMaxKnobsOfStyle, "nor more knobs on one");
    check(SavedKnobs::parse("styleknobs|2\nkifs|detail=0.8\n" + std::string(SavedKnobs::kMaxTextBytes, 'x')).empty(), "a text past the limit is not read");
    std::mt19937 rng(11);
    const std::string letters = "styleknobs|2\nkifs|=.0123e-_\r\t";
    for (int i = 0; i < 20000; ++i) {
        std::string noise = i % 2 == 0 ? "styleknobs|2\n" : "";
        for (size_t n = rng() % 80; n > 0; --n) noise += letters[rng() % letters.size()];
        const SavedKnobs read = SavedKnobs::parse(noise);
        check(SavedKnobs::parse(read.text()) == read, "noise reads back as itself");
    }
}

}  // namespace

int main(int argc, char** argv) {
    const std::string root = argc > 1 ? argv[1] : "app/src/main/assets/sound_nodes/knobs/";
    const std::string gaps = argc > 2 ? argv[2] : "core/tests/style_param_gaps.txt";
    const Files files = loadFiles(root);
    const knobs::KnobGraphs graphs = graphsIn(root);
    noDrumFlashes(root);
    noKnobOnExtraEffects(root);
    everyStyleHasItsEight(graphs);
    everyTargetReachesItsStyle(graphs, gaps);
    everyOutBelongsToAKnob(graphs);
    restChangesNoLook(files, graphs);
    bothEndsChangeSomething(graphs);
    theEndsAreThePlans(files);
    aKnobMovesTheLooksOwnValue(files);
    whatIsSavedComesBack(graphs);
    aBadTextIsReadAsFarAsItGoes(files);
    if (failures == 0) std::printf("style_knob_table_test: ok\n");
    return failures == 0 ? 0 : 1;
}
