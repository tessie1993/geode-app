#pragma once
#include <array>
#include <optional>
#include <string>
#include <string_view>

#include "viz/nodes/NodeGraph.hpp"

// The eight knobs of a style, the same eight places on every style: Music and the hits first (what the picture does with
// the sound), then five of the look, then Speed.
//
//   1 Music   2 hits   3 detail   4 movement   5 colour   6 amount   7 distance   8 Speed
//
// A knob is a knob node of a sound graph (viz/nodes, docs/sound-nodes.md), and eleven graphs serve every style: their files
// are app/src/main/assets/sound_nodes/knobs/<graphName>.json. The graph is the one place that says what a knob moves, how
// far it goes, where it rests and, for the styles that share their names, what it is called. The words here are the rest:
// a world's own names (StyleKnobNames.inc) and what each knob means in plain words (StyleKnobWords.inc).
//
// What a turned knob does to a look that holds a value of its own. At rest nothing: every graph adds exactly 0 or multiplies
// by exactly 1. Off rest it moves the look's value, never replaces it, inside the param's range. So where a look stands at
// the end of a param's range already, the knob adds nothing more that way; and a look that sets Reaction strength to 0 stays
// deaf to the music whatever Music says, because Music, Speed, zoom and the sizes multiply.
//
// Pure: no GL, no Android; the caller reads the file.
namespace geode::viz::knobs {

inline constexpr int kPerStyle = 8;
static_assert(kPerStyle <= nodes::kMaxKnobs);

// What a knob is about: how the picture follows the sound, or how it looks without any.
enum class About { Sound, Look };

struct Knob {
    std::string id;       // the knob node's: what a turn and a saved value name it by, never its place
    std::string name;     // the style's own ("Enamel"), or the graph's
    std::string plain;    // what it means in plain words ("Colour"); no two of a style's eight are the same
    std::string caption;  // one line: what a turn does
    About about = About::Look;
    float min = 0.0f;
    float max = 1.0f;
    float rest = 0.0f;  // where the style is as it was built
};
using Knobs = std::array<Knob, kPerStyle>;  // in screen order

// The graph a style's knobs turn, by its file's name without ".json"; "" for a style the catalogue does not know. A
// retired id is the style that replaced it.
std::string_view graphName(const std::string& styleId);
// The names graphName() can give, so an app can read each file once.
const std::array<std::string_view, 11>& graphNames();

// The style's eight, from its graph once loaded. None when the style is unknown or the graph is not the one graphName() names:
// a knob too many or too few, or one without words.
std::optional<Knobs> knobsOf(const std::string& styleId, const nodes::Program& graph);

}  // namespace geode::viz::knobs
