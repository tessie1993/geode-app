#include "viz/nodes/LinkedStyles.hpp"

#include <algorithm>

#include "viz/nodes/HopFeed.hpp"

namespace geode::viz::nodes {

std::shared_ptr<StyleLinks> LinkedStyles::of(const std::string& styleId) {
    if (styleId.empty()) return nullptr;
    if (const auto it = std::ranges::find(known_, styleId, &Entry::id); it != known_.end()) return it->links;
    // One nobody draws any more goes, so a long play does not keep every style it passed.
    std::erase_if(known_, [](const Entry& e) { return e.links != nullptr && e.links.use_count() == 1; });
    Entry entry{styleId, nullptr};
    if (const std::optional<std::string> text = read_(pathOf(styleId))) {
        std::vector<Property> properties = propertiesOf_(styleId);
        std::string why;
        entry.links = StyleLinks::load(*text, properties, &why);
        if (entry.links == nullptr) {
            report_(pathOf(styleId) + ": " + why);
            entry.links = StyleLinks::resting(std::move(properties));
        }
    }
    return known_.emplace_back(std::move(entry)).links;
}

bool LinkedStyles::play(std::span<const std::string> styleIds) {
    const auto wanted = [&](const Entry& e) { return std::ranges::find(styleIds, e.id) != styleIds.end(); };
    std::erase_if(playing_, [&](const Entry& e) { return !wanted(e); });
    for (const std::string& id : styleIds) {
        if (std::ranges::find(playing_, id, &Entry::id) != playing_.end()) continue;
        std::shared_ptr<StyleLinks> links = of(id);
        if (links == nullptr) continue;
        links->player().restart();
        playing_.push_back({id, std::move(links)});
    }
    std::uint32_t needs = 0;
    for (const Entry& e : playing_) needs |= e.links->needs();
    return std::exchange(needs_, needs) != needs;
}

void LinkedStyles::listen(const SceneParams& look, const sound::DetailRing* detail, std::uint32_t seed) {
    look_ = &look;
    detail_ = detail;
    for (const Entry& e : playing_) e.links->player().play(seed);
}

void LinkedStyles::hop(const sound::AnalysisThread::Heard& heard) {
    for (const Entry& e : playing_) HopFeed(e.links->player(), *look_, detail_).hop(heard);
}

void LinkedStyles::at(std::int64_t position) {
    for (const Entry& e : playing_) e.links->player().at(position);
}

void LinkedStyles::frame(float reactAmount, float dt) {
    for (const Entry& e : playing_) e.links->frame(reactAmount, dt);
}

void LinkedStyles::restart() {
    for (const Entry& e : playing_) e.links->player().restart();
}

void LinkedStyles::oweSectionChange() {
    for (const Entry& e : playing_) e.links->player().oweSectionChange();
}

}  // namespace geode::viz::nodes
