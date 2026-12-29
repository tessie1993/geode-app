#include "viz/knobs/KnobGraphs.hpp"

#include <utility>

#include "viz/nodes/ParamTargets.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"

namespace geode::viz::knobs {

namespace {

std::string pathOf(std::string_view part) { return "parts/" + std::string(part); }

}  // namespace

KnobGraphs::KnobGraphs(const Read& read) {
    const auto keep = [&](const std::string& path) {
        const std::optional<std::string> text = read("sound_nodes/knobs/" + path + ".json");
        nodes::Error error;
        std::optional<nodes::Document> file = text ? nodes::parse(*text, error) : std::nullopt;
        if (file && nodes::compile(*file, &nodes::paramTarget, error)) files_.emplace(path, std::move(*file));
    };
    for (const std::string_view name : graphNames()) keep(std::string(name));
    for (const std::string_view name : partNames()) keep(pathOf(name));
}

std::shared_ptr<const KnobGraphs> KnobGraphs::shared(const Read& read) {
    static std::mutex lock;
    static std::shared_ptr<const KnobGraphs> kept;
    std::lock_guard<std::mutex> hold(lock);
    if (kept == nullptr || !kept->whole()) kept = std::make_shared<const KnobGraphs>(read);
    return kept;
}

std::shared_ptr<const nodes::Program> KnobGraphs::of(const std::string& styleId) const {
    const std::string& style = catalogue::resolveId(styleId);
    std::lock_guard<std::mutex> hold(lock_);
    if (const auto at = joined_.find(style); at != joined_.end()) return at->second;
    const Parts parts = partsOf(style);
    const auto family = files_.find(graphName(style));
    const auto sound = files_.find(pathOf(parts.sound));
    const auto look = files_.find(pathOf(parts.look));
    if (family == files_.end() || sound == files_.end() || look == files_.end()) return nullptr;
    nodes::Error error;
    return joined_.emplace(style, nodes::compile(joined(family->second, sound->second, look->second), &nodes::paramTarget, error)).first->second;
}

std::optional<Knobs> KnobGraphs::knobsOf(const std::string& styleId) const {
    const std::shared_ptr<const nodes::Program> graph = of(styleId);
    return graph == nullptr ? std::nullopt : knobs::knobsOf(styleId, *graph);
}

TurnedKnobs::TurnedKnobs(const SavedKnobs& saved, const KnobGraphs& graphs) {
    for (const std::string& style : saved.styles()) {
        nodes::Setup setup(graphs.of(style));
        const nodes::KnobValues rest = setup.knobs;
        saved.turn(style, setup);
        if (setup.program != nullptr && setup.knobs != rest) turned_.emplace(style, std::move(setup));
    }
}

std::shared_ptr<const TurnedKnobs> TurnedKnobs::from(std::string_view text, const KnobGraphs::Read& read) {
    const SavedKnobs saved = SavedKnobs::parse(text);
    if (saved.empty()) return nullptr;
    return std::make_shared<const TurnedKnobs>(saved, *KnobGraphs::shared(read));
}

std::optional<nodes::Setup> TurnedKnobs::of(const std::string& styleId) const {
    const auto at = turned_.find(catalogue::resolveId(styleId));
    return at == turned_.end() ? std::nullopt : std::optional(at->second);
}

}  // namespace geode::viz::knobs
