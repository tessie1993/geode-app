#pragma once
#include <cctype>
#include <memory>
#include <span>
#include <string>
#include <string_view>
#include <vector>

#include "viz/nodes/GraphPlayer.hpp"
#include "viz/nodes/NodeGraph.hpp"
#include "viz/params/Params.hpp"

// What the music moves in one style: a sound graph of the style's own, app/src/main/assets/sound_nodes/styles/<style id>.json.
// The renderer loads it with the style, whatever kind of style it is, and one without a file has none.
//
//   its hops ─► the graph ─► outs ─┬► controls every style has (SceneParams), into the style's look
//                                  └► the style's own properties, by name ─► its shader's uniforms, its scene
//
// Which sound moves what, how far and how fast stands in that file and nowhere else. The style only says what can be moved:
// its properties, each with a range and where it rests. docs/sound-nodes.md, "A style's own links".
namespace geode::viz::nodes {

// A named value of a style that its links may move.
struct Property {
    std::string name;
    float lo = 0.0f;
    float hi = 1.0f;
    float rest = 0.0f;     // where it stands when nothing moves it
    int width = 1;         // how many values it is: 16 bars, one number
    bool light = false;    // it changes the picture's light: held to the flash floors, as a light control is
    bool turns = false;    // it goes round, 1 being 0 again
};

// The properties a fragment style's source declares, one a line, in the source's order:
//
//   uniform float uRise;      //#property -1 1 0          from -1 to 1, resting at 0
//   uniform float uGlowing;   //#property 0 1 0 light
//   uniform float uBars[16];  //#property 0 1 0
//
// The name a file uses is the uniform's without its u: "rise", "glowing", "bars". A line that is not whole is left out, with
// what is wrong with it in `why`.
std::vector<Property> propertiesIn(std::string_view source, std::string* why = nullptr);
// "rise" to "uRise".
inline std::string uniformOf(const Property& property) {
    std::string name = "u" + property.name;
    name[1] = static_cast<char>(std::toupper(static_cast<unsigned char>(name[1])));
    return name;
}

class StyleLinks {
public:
    // Null with `why` when the graph is refused.
    static std::unique_ptr<StyleLinks> load(const std::string& text, std::vector<Property> properties, std::string* why);
    // The properties where they rest, for a style whose graph was refused: it draws as if nothing moved it.
    static std::unique_ptr<StyleLinks> resting(std::vector<Property> properties);

    // Its hops and its restarts, as any graph's; without a graph when it only rests.
    GraphPlayer& player() { return player_; }
    // Its graph moves the style itself: what the music moves in it stands there, and the reactions dealt to it by its id do
    // not play (viz/resolver). False when it only rests, or moves nothing but its particles ("sparks.rate").
    bool playing() const { return movesStyle_; }
    std::uint32_t needs() const { return player_.loaded() ? player_.program()->needs : 0u; }

    // One drawn frame, once player() knows where it is: works out the properties for a look with this Reaction strength, by
    // the music's drive too, as any reaction. What the links do comes in over the first kEase seconds they hear, or
    // a style that comes up mid-song would jump.
    void frame(float reactAmount, float dt);
    // The outs on the look's own controls, scaled as a sound graph's.
    void apply(SceneParams& p) const { player_.apply(p, eased_); }

    std::span<const Property> properties() const { return properties_; }
    // Where property `place` stands: `width` values.
    std::span<const float> values(size_t place) const { return std::span(values_).subspan(at_[place], static_cast<size_t>(properties_[place].width)); }

    static constexpr float kEase = 0.8f;

private:
    explicit StyleLinks(std::vector<Property> properties);

    std::vector<Property> properties_;
    std::vector<size_t> at_;      // where each one's values begin
    std::vector<float> values_;
    GraphPlayer player_;
    float eased_ = 0.0f;
    bool movesStyle_ = false;
};

}  // namespace geode::viz::nodes
