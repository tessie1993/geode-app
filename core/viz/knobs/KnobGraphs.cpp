#include "viz/knobs/KnobGraphs.hpp"

#include <mutex>
#include <utility>

#include "viz/nodes/ParamTargets.hpp"

namespace geode::viz::knobs {

KnobGraphs::KnobGraphs(const Read& read) {
    for (const std::string_view name : graphNames()) {
        const std::optional<std::string> text = read("sound_nodes/knobs/" + std::string(name) + ".json");
        if (!text) continue;
        if (auto program = nodes::loadForParams(*text).program) graphs_.emplace(name, std::move(program));
    }
}

std::shared_ptr<const KnobGraphs> KnobGraphs::shared(const Read& read) {
    static std::mutex lock;
    static std::shared_ptr<const KnobGraphs> kept;
    std::lock_guard<std::mutex> hold(lock);
    if (kept == nullptr || !kept->whole()) kept = std::make_shared<const KnobGraphs>(read);
    return kept;
}

std::shared_ptr<const nodes::Program> KnobGraphs::of(const std::string& styleId) const {
    const auto at = graphs_.find(graphName(styleId));
    return at == graphs_.end() ? nullptr : at->second;
}

std::optional<Knobs> KnobGraphs::knobsOf(const std::string& styleId) const {
    const std::shared_ptr<const nodes::Program> graph = of(styleId);
    return graph == nullptr ? std::nullopt : knobs::knobsOf(styleId, *graph);
}

std::shared_ptr<const TurnedKnobs> TurnedKnobs::from(std::string_view text, const KnobGraphs::Read& read) {
    SavedKnobs saved = SavedKnobs::parse(text);
    if (saved.empty()) return nullptr;
    return std::make_shared<const TurnedKnobs>(std::move(saved), KnobGraphs::shared(read));
}

std::optional<nodes::Setup> TurnedKnobs::of(const std::string& styleId) const {
    nodes::Setup setup(graphs_->of(styleId));
    if (setup.program == nullptr) return std::nullopt;
    const nodes::KnobValues rest = setup.knobs;
    saved_.turn(styleId, setup);
    if (setup.knobs == rest) return std::nullopt;
    return setup;
}

}  // namespace geode::viz::knobs
