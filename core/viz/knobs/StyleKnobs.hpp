#pragma once
#include <array>
#include <optional>
#include <span>
#include <string>
#include <string_view>

#include "viz/nodes/NodeGraph.hpp"

// The eight knobs of a style, all its own: the first two say what the picture does with the sound, the other six how it looks.
//
//   1 hits   2 the style's second sound knob   3 detail   4 movement   5 colour   6 amount   7 distance   8 its last look knob
//
// A knob is a knob node of a sound graph (viz/nodes, docs/sound-nodes.md), and a style's graph is three files joined into one:
// its family's six knobs (app/src/main/assets/sound_nodes/knobs/<graphName>.json) and the two parts StyleKnobParts.inc
// picks for the style, one knob each (.../knobs/parts/<part>.json). The graph is the one place that says what a knob moves,
// how far it goes and where it rests. The words are here: the names of a style's own six (StyleKnobNames.inc) and of its
// two parts (StyleKnobParts.inc), and a line on what each other knob does (StyleKnobWords.inc). A knob has one name, and it
// says what turning it does.
//
// What a turned knob does to a look that holds a value of its own. At rest nothing: every graph adds exactly 0 or multiplies
// by exactly 1. Off rest it moves the look's value, never replaces it, inside the param's range. So where a look stands at
// the end of a param's range already, the knob adds nothing more that way; and on a look that sets Reaction strength to
// 0 a knob that answers the sound does nothing, because the engine scales every such answer by it.
//
// Pure: no GL, no Android; the caller reads the file.
namespace geode::viz::knobs {

inline constexpr int kPerStyle = 8;
static_assert(kPerStyle <= nodes::kMaxKnobs);

// What a knob is about: how the picture follows the sound, or how it looks without any.
enum class About { Sound, Look };

struct Knob {
    std::string id;       // the knob node's: what a turn and a saved value name it by, never its place
    std::string name;     // what turning it does ("Kick spikes"); no two of a style's eight are alike
    std::string caption;  // one line: what a turn does
    About about = About::Look;
    float min = 0.0f;
    float max = 1.0f;
    float rest = 0.0f;  // where the style is as it was built
};
using Knobs = std::array<Knob, kPerStyle>;  // in screen order

// The graph of a style's family, by its file's name without ".json": six of its knobs. "" for a style the catalogue does not
// know. A retired id is the style that replaced it.
std::string_view graphName(const std::string& styleId);
// The names graphName() can give, so an app can read each file once.
const std::array<std::string_view, 13>& graphNames();

// The other two, each a graph of one knob, by its file's name; "" for an unknown style. No two styles need the same pair.
struct Parts {
    std::string_view sound;
    std::string_view look;
};
Parts partsOf(const std::string& styleId);
// The names partsOf() can give.
std::span<const std::string_view> partNames();

// The three files of a style as one graph, its knobs in the order above. The parts name their nodes after themselves, so no
// id is there twice.
nodes::Document joined(const nodes::Document& family, const nodes::Document& sound, const nodes::Document& look);

// The style's eight, from its joined graph. None when the style is unknown or the graph is not its own: a knob too many or
// too few, or one without words.
std::optional<Knobs> knobsOf(const std::string& styleId, const nodes::Program& graph);

}  // namespace geode::viz::knobs
