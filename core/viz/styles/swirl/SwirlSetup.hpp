#pragma once
#include <optional>
#include <string>

#include "viz/styles/swirl/SwirlSetup.inc"

namespace geode::viz::swirl {

// Everything about the setup that no sound moves, by name (SwirlSetup.inc), as its file says it. What sound moves are the
// style's properties (SwirlProperties.hpp), and which sound does it stands in sound_nodes/styles/chord_swirl.json.
struct SwirlSetup {
#define X(name, least, most, standard) float name = standard;
    struct Source {
        GEODE_SWIRL_SOURCE(X)
    } source;
    struct Field {
        GEODE_SWIRL_FIELD(X)
    } field;
    struct Motion {
        GEODE_SWIRL_MOTION(X)
    } motion;
    struct Look {
        GEODE_SWIRL_LOOK(X)
    } look;
#undef X
    // Draws one step of the setup for a person to look at: "" the finished picture, "source" the ball and its dense
    // places, "field" the changing ball and the grid's arrows.
    std::string show;

    // None with `why` for text that is no setup: a name nobody knows, a number out of its range.
    static std::optional<SwirlSetup> read(const std::string& text, std::string* why);
};

}  // namespace geode::viz::swirl
