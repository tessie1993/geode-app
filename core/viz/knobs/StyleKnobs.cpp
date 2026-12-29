#include "viz/knobs/StyleKnobs.hpp"

#include <algorithm>
#include <iterator>

#include "viz/knobs/StyleKnobNames.inc"
#include "viz/knobs/StyleKnobParts.inc"
#include "viz/knobs/StyleKnobWords.inc"
#include "viz/styles/catalogue/Catalogue.hpp"

namespace geode::viz::knobs {

namespace {

constexpr std::string_view kSixKnobs = "six_knobs";
constexpr std::string_view kSixKnobsLight = "six_knobs_light";

// Where the two parts stand among the eight, from 0.
constexpr int kSoundPlace = 1;
constexpr int kLookPlace = kPerStyle - 1;

// The shader styles that spend uKnob[0] on light and not on a hit.
constexpr std::array<std::string_view, 4> kLightStyles = {"aurora", "aurora_ocean", "spectrum_terrain", "ringed_planet"};

struct Name {
    std::string_view style;
    int k;
    std::string_view name;
    std::string_view caption;
};
constexpr Name kNames[] = {
#define X(style, k, name, caption) {style, k, name, caption},
    GEODE_STYLE_KNOB_NAMES(X)
#undef X
};

struct Added {
    std::string_view style;
    std::string_view sound, soundName, soundCaption;
    std::string_view look, lookName, lookCaption;
};
constexpr Added kAdded[] = {
#define X(style, sound, soundName, soundCaption, look, lookName, lookCaption) {style, sound, soundName, soundCaption, look, lookName, lookCaption},
    GEODE_STYLE_KNOB_PARTS(X)
#undef X
};

constexpr std::string_view kPartNames[] = {
#define X(name) name,
    GEODE_KNOB_PARTS(X)
#undef X
};

struct Words {
    std::string_view graph;
    std::string_view id;
    About about;
    std::string_view caption;
};
constexpr Words kWords[] = {
#define X(graph, id, about, caption) {graph, id, About::about, caption},
    GEODE_KNOB_WORDS(X)
#undef X
};

struct OneWay {
    std::string_view style;
    int k;
};
constexpr OneWay kOneWay[] = {
#define X(style, k) {style, k},
    GEODE_ONE_WAY_KNOBS(X)
#undef X
};

template <class Row, size_t N>
const Row* rowOf(const Row (&rows)[N], std::string_view style, int k) {
    const Row* const end = rows + N;
    const Row* const at = std::find_if(rows, end, [&](const Row& r) { return r.k == k && r.style == style; });
    return at == end ? nullptr : at;
}

const Added* addedTo(const std::string& styleId) {
    const std::string& style = catalogue::resolveId(styleId);
    const Added* const end = std::end(kAdded);
    const Added* const at = std::find_if(std::begin(kAdded), end, [&](const Added& a) { return a.style == style; });
    return at == end ? nullptr : at;
}

const Words* wordsOf(std::string_view graph, std::string_view id) {
    const Words* shared = nullptr;
    for (const Words& w : kWords) {
        if (w.id != id) continue;
        if (w.graph == graph) return &w;
        if (w.graph.empty()) shared = &w;
    }
    return shared;
}

}  // namespace

const std::array<std::string_view, 13>& graphNames() {
    static constexpr std::array<std::string_view, 13> kGraphs = {
        kSixKnobs, kSixKnobsLight, "life", "silk", "acid", "mycelium", "cymatics", "fluid", "curl_flow", "marble_burst", "crystal_tumble", catalogue::kPool, catalogue::kMorphWorld};
    return kGraphs;
}

std::string_view graphName(const std::string& styleId) {
    const std::string& id = catalogue::resolveId(styleId);
    if (!catalogue::knows(id)) return "";
    switch (catalogue::kindOf(id)) {
        case catalogue::Kind::Silk: return "silk";
        case catalogue::Kind::Life: return "life";
        case catalogue::Kind::Mycelium: return "mycelium";
        case catalogue::Kind::Acid: return "acid";
        case catalogue::Kind::Fluid: return "fluid";
        case catalogue::Kind::CurlFlow: return "curl_flow";
        case catalogue::Kind::Cymatics: return "cymatics";
        case catalogue::Kind::Burst: return "marble_burst";
        case catalogue::Kind::Solids: return "crystal_tumble";
        case catalogue::Kind::Shader: break;
    }
    if (id == catalogue::kPool) return catalogue::kPool;
    if (id == catalogue::kMorphWorld) return catalogue::kMorphWorld;
    return std::find(kLightStyles.begin(), kLightStyles.end(), id) == kLightStyles.end() ? kSixKnobs : kSixKnobsLight;
}

Parts partsOf(const std::string& styleId) {
    const Added* added = addedTo(styleId);
    return added == nullptr ? Parts{} : Parts{added->sound, added->look};
}

std::span<const std::string_view> partNames() { return kPartNames; }

nodes::Document joined(const nodes::Document& family, const nodes::Document& sound, const nodes::Document& look) {
    nodes::Document out;
    out.name = family.name;
    int knobs = 0;
    for (const nodes::Document::Node& node : family.nodes) {
        // The family's first knob stays first; the style's other sound knob goes in ahead of the second.
        if (node.type == nodes::NodeType::Knob && ++knobs == kSoundPlace + 1) out.nodes.insert(out.nodes.end(), sound.nodes.begin(), sound.nodes.end());
        out.nodes.push_back(node);
    }
    out.nodes.insert(out.nodes.end(), look.nodes.begin(), look.nodes.end());
    return out;
}

std::optional<Knobs> knobsOf(const std::string& styleId, const nodes::Program& graph) {
    const std::string_view name = graphName(styleId);
    const Added* added = addedTo(styleId);
    if (name.empty() || added == nullptr || graph.knobs.size() != static_cast<size_t>(kPerStyle)) return std::nullopt;
    const std::string& style = catalogue::resolveId(styleId);
    const bool own = name == kSixKnobs || name == kSixKnobsLight;
    Knobs out;
    for (int place = 0; place < kPerStyle; ++place) {
        const nodes::Program::Knob& node = graph.knobs[static_cast<size_t>(place)];
        Knob& knob = out[static_cast<size_t>(place)];
        knob = {node.id, node.label, "", About::Look, node.min, node.max, node.fallback};
        if (place == kSoundPlace || place == kLookPlace) {
            const bool sound = place == kSoundPlace;
            // A part's one knob has its name for an id.
            if (node.id != (sound ? added->sound : added->look)) return std::nullopt;
            knob.name = sound ? added->soundName : added->lookName;
            knob.caption = sound ? added->soundCaption : added->lookCaption;
            knob.about = sound ? About::Sound : About::Look;
            continue;
        }
        const Words* words = wordsOf(name, node.id);
        if (words == nullptr) return std::nullopt;
        knob.caption = words->caption;
        knob.about = words->about;
        if (!own) continue;
        // The family's six are uKnob[0..5] on these two graphs.
        const int k = place < kSoundPlace ? place : place - 1;
        if (const Name* named = rowOf(kNames, style, k)) {
            knob.name = named->name;
            knob.caption = named->caption;
        }
        if (rowOf(kOneWay, style, k) != nullptr) knob.min = knob.rest;
    }
    return out;
}

}  // namespace geode::viz::knobs
