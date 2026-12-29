#pragma once
#include <functional>
#include <map>
#include <memory>
#include <optional>
#include <string>
#include <string_view>

#include "viz/knobs/SavedKnobs.hpp"
#include "viz/knobs/StyleKnobs.hpp"
#include "viz/nodes/NodeGraph.hpp"

// The knob graphs loaded, and a person's knobs over them: what a renderer turns a style with.
//
// Pure: the app's assets come in through Read.
namespace geode::viz::knobs {

class KnobGraphs {
public:
    // The text of an asset, by its path under the app's assets; none when it cannot be read.
    using Read = std::function<std::optional<std::string>(const std::string& path)>;

    // Reads every graph. One that is missing or broken is left out, and its styles have no knobs.
    explicit KnobGraphs(const Read& read);
    // The process's own, read by the first call; a set with a graph left out is read again by the next. Any thread.
    static std::shared_ptr<const KnobGraphs> shared(const Read& read);

    // The graph a style's knobs turn; null when there is none.
    std::shared_ptr<const nodes::Program> of(const std::string& styleId) const;
    // The style's eight; none when its graph is missing or is not one graphName() names.
    std::optional<Knobs> knobsOf(const std::string& styleId) const;
    bool whole() const { return graphs_.size() == graphNames().size(); }

private:
    std::map<std::string, std::shared_ptr<const nodes::Program>, std::less<>> graphs_;
};

// A person's knobs of every style as a renderer holds them. Never changes: a turn is a new one, told apart by its pointer.
class TurnedKnobs {
public:
    TurnedKnobs(SavedKnobs saved, std::shared_ptr<const KnobGraphs> graphs) : saved_(std::move(saved)), graphs_(std::move(graphs)) {}
    // From the saved text (SavedKnobs). Null, and nothing read, when every knob rests.
    static std::shared_ptr<const TurnedKnobs> from(std::string_view text, const KnobGraphs::Read& read);

    // The style's graph, its knobs where they were left; none when they all rest.
    std::optional<nodes::Setup> of(const std::string& styleId) const;

private:
    SavedKnobs saved_;
    std::shared_ptr<const KnobGraphs> graphs_;
};

}  // namespace geode::viz::knobs
