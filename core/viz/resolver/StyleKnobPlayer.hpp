#pragma once
#include <array>
#include <bitset>
#include <memory>
#include <string>

#include "viz/knobs/KnobGraphs.hpp"
#include "viz/nodes/GraphPlayer.hpp"
#include "viz/params/Params.hpp"

namespace geode::signal {

// The eight knobs of the style on screen, playing (viz/knobs, viz/nodes): the engine picks the style's graph by its id, so
// a style brings its own knobs however it came up. Beside the graph a person sets (Resolver::soundGraph), which knows
// nothing of it.
//
// While a style's knobs all rest there is no graph here and every call is a test of a pointer or two: the picture is the
// one of an app without knobs, bit for bit.
//
// One thread. aim() allocates, on the frame a style with turned knobs comes up or leaves rest; nothing else does.
class StyleKnobPlayer {
public:
    // How long a knob takes to come out of the director's hands, or go back.
    static constexpr float kHoldSeconds = 0.4f;
    // A graph whose knobs are all back at rest plays on this long, for the last turn to ease out.
    static constexpr float kLetGoSeconds = 1.0f;

    // The style drawn and everyone's knobs, null while they all rest. A new style starts with its knobs where they were
    // left; a turn on the same style is eased. Free to call again with the same two.
    void aim(const std::shared_ptr<const viz::knobs::TurnedKnobs>& turned, const std::string& styleId);
    bool playing() const { return player_.loaded(); }
    // Its graph, for the hops; loaded only while playing().
    viz::nodes::GraphPlayer& graph() { return player_; }
    // Whether it does anything with a hop.
    bool hears() const { return hears_; }
    // At rest until the next hop: a seek, a new source. The knobs stay where they are.
    void restart() { player_.restart(); }

    // One drawn frame, `seconds` on the clock the params glide on.
    void settle(float seconds);
    // What the knobs set, into the look. Ahead of everything that reads it.
    void applySteady(viz::SceneParams& look) const { player_.applySteady(look); }
    // Takes the controls the turned knobs set out of the director's hands: `p` after the director, `look` as applySteady()
    // left it. A knob that only answers a hit sets none.
    void keep(viz::SceneParams& p, const viz::SceneParams& look) const;
    // What the knobs do with the sound.
    void apply(viz::SceneParams& p) const { player_.apply(p); }

    // Whether a turned knob sets this param.
    bool sets(viz::ParamSlot slot) const { return set_[static_cast<size_t>(slot)]; }
    // `p`, resolved for this style from the look `bare`, without what its knobs set: what another style starts from.
    void lift(viz::SceneParams& p, const viz::SceneParams& bare) const;

private:
    using Slots = std::bitset<static_cast<size_t>(viz::SceneParams::kFieldCount)>;

    void clear();

    std::shared_ptr<const viz::knobs::TurnedKnobs> turned_;
    std::string styleId_;
    bool aimed_ = false;
    viz::nodes::GraphPlayer player_;
    bool hears_ = false;
    float letGo_ = -1.0f;  // what is left of kLetGoSeconds; below 0 while a knob is turned
    Slots set_;            // the params the turned knobs set
    Slots keeping_;        // those with some hold on them, coming or going
    std::array<float, viz::SceneParams::kFieldCount> hold_{};
};

}  // namespace geode::signal
