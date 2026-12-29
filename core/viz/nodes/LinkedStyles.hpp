#pragma once
#include <cstdint>
#include <functional>
#include <memory>
#include <optional>
#include <span>
#include <string>
#include <utility>
#include <vector>

#include "sound/DetailRing.hpp"
#include "sound/interp/FrameBlend.hpp"
#include "viz/nodes/StyleLinks.hpp"
#include "viz/params/Params.hpp"

namespace geode::viz::nodes {

// The links of the styles a renderer draws at once: the one on screen, the one leaving, the one coming up. Each hears every
// hop while it is among them and stands by itself, so a style fades in with its links already moving.
//
// One thread.
class LinkedStyles final : public sound::interp::HopListener {
public:
    // The text of an asset, by its path under the app's assets; none when there is no such file.
    using Read = std::function<std::optional<std::string>(const std::string& path)>;
    // What a style can have moved.
    using PropertiesOf = std::function<std::vector<Property>(const std::string& styleId)>;
    // Told once a load what is wrong with a file.
    using Report = std::function<void(const std::string& wrong)>;

    LinkedStyles(Read read, PropertiesOf propertiesOf, Report report)
        : read_(std::move(read)), propertiesOf_(std::move(propertiesOf)), report_(std::move(report)) {}

    static std::string pathOf(const std::string& styleId) { return "sound_nodes/styles/" + styleId + ".json"; }

    // A style's links, read by the first call for it and kept while anyone holds them or it plays; null for a style without.
    std::shared_ptr<StyleLinks> of(const std::string& styleId);
    // The styles from here on, "" for none; one that was not among them starts at rest. True when needs() changed.
    bool play(std::span<const std::string> styleIds);
    // What they hear beyond the frame, all together (sound::DetailNeed).
    std::uint32_t needs() const { return needs_; }
    bool any() const { return !playing_.empty(); }

    // Before a read's hops: the look they are heard through, where the detail is, and the play's seed.
    void listen(const SceneParams& look, const sound::DetailRing* detail, std::uint32_t seed);
    void hop(const sound::AnalysisThread::Heard& heard) override;
    // The sample the drawn frame is at.
    void at(std::int64_t position);
    void frame(float reactAmount, float dt);
    void restart();
    void oweSectionChange();

private:
    struct Entry {
        std::string id;
        std::shared_ptr<StyleLinks> links;  // null: the style has none
    };
    Read read_;
    PropertiesOf propertiesOf_;
    Report report_;
    std::vector<Entry> known_;
    std::vector<Entry> playing_;
    std::uint32_t needs_ = 0;
    const SceneParams* look_ = nullptr;
    const sound::DetailRing* detail_ = nullptr;
};

}  // namespace geode::viz::nodes
