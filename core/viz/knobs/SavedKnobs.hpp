#pragma once
#include <cstddef>
#include <map>
#include <string>
#include <string_view>
#include <vector>

#include "viz/knobs/StyleKnobs.hpp"

// Where a person left the knobs of each style, and its text:
//
//   styleknobs|2
//   kifs|detail=0.8|distance=0.25
//   pool|tilt=1
//
// Only knobs off rest are held, so a style nobody touched has no line and follows any later change to it. Each is named by
// its id, so a graph may move its knobs about or gain one. A style or a knob this build does not know (a newer build's
// text) is kept and written back, and turns nothing.
//
// The version before (styleknobs|1, December 2026) held the six uKnob values alone, by place; its text reads as none.
namespace geode::viz::knobs {

class SavedKnobs {
public:
    // Past these a text is not one of ours, or a style or a knob in it is left out.
    static constexpr size_t kMaxTextBytes = 256 * 1024;
    static constexpr size_t kMaxStyles = 1024;
    static constexpr size_t kMaxKnobsOfStyle = 16;
    static constexpr size_t kMaxStyleIdBytes = 64;

    // Reads what it can: a line, a knob or a number that makes no sense is skipped and the rest stands. The first of two
    // lines for a style, or of two values for a knob, is the one that counts. Nothing at all for another version's text.
    static SavedKnobs parse(std::string_view text);
    // "" when every knob of every style rests. The same knobs give the same text, and parse() reads the same knobs back.
    std::string text() const;

    // Leaves a style's knob at `value`, held to its range; at rest it is forgotten. False, and nothing changed, for a value
    // that is no number, an id no graph could hold, or past the limits above.
    bool set(const std::string& styleId, const Knob& knob, float value);
    // Where a knob stands, held to its range; its rest when it was not turned.
    float valueOf(const std::string& styleId, const Knob& knob) const;
    // Puts a style back as it was built.
    void reset(const std::string& styleId);
    // Turns the knobs of the style's graph to where they were left. The rest of the setup stays as it is.
    void turn(const std::string& styleId, nodes::Setup& setup) const;

    // The styles with a knob off rest.
    std::vector<std::string> styles() const;
    bool empty() const { return styles_.empty(); }
    bool operator==(const SavedKnobs&) const = default;

private:
    using Values = std::map<std::string, float, std::less<>>;  // by knob id; never empty
    const Values* of(const std::string& styleId) const;

    std::map<std::string, Values, std::less<>> styles_;
};

}  // namespace geode::viz::knobs
