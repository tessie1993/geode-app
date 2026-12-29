#include "viz/knobs/StyleKnobs.hpp"

#include <algorithm>

#include "viz/knobs/StyleKnobNames.inc"
#include "viz/knobs/StyleKnobWords.inc"
#include "viz/styles/catalogue/Catalogue.hpp"

namespace geode::viz::knobs {

namespace {

constexpr std::string_view kSixKnobs = "six_knobs";
constexpr std::string_view kSixKnobsLight = "six_knobs_light";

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

struct Words {
    std::string_view graph;
    std::string_view id;
    About about;
    std::string_view plain;
    std::string_view caption;
};
constexpr Words kWords[] = {
#define X(graph, id, about, plain, caption) {graph, id, About::about, plain, caption},
    GEODE_KNOB_WORDS(X)
#undef X
};

struct PlainMeaning {
    std::string_view style;
    int k;
    std::string_view plain;
};
constexpr PlainMeaning kPlainMeanings[] = {
#define X(style, k, plain) {style, k, plain},
    GEODE_KNOB_PLAIN_MEANINGS(X)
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

const std::array<std::string_view, 11>& graphNames() {
    static constexpr std::array<std::string_view, 11> kGraphs = {
        kSixKnobs, kSixKnobsLight, "life", "silk", "acid", "mycelium", "cymatics", "fluid", "curl_flow", catalogue::kPool, catalogue::kMorphWorld};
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
        case catalogue::Kind::Shader: break;
    }
    if (id == catalogue::kPool) return catalogue::kPool;
    if (id == catalogue::kMorphWorld) return catalogue::kMorphWorld;
    return std::find(kLightStyles.begin(), kLightStyles.end(), id) == kLightStyles.end() ? kSixKnobs : kSixKnobsLight;
}

std::optional<Knobs> knobsOf(const std::string& styleId, const nodes::Program& graph) {
    const std::string_view name = graphName(styleId);
    if (name.empty() || graph.knobs.size() != static_cast<size_t>(kPerStyle)) return std::nullopt;
    const std::string& style = catalogue::resolveId(styleId);
    const bool own = name == kSixKnobs || name == kSixKnobsLight;
    Knobs out;
    for (int place = 0; place < kPerStyle; ++place) {
        const nodes::Program::Knob& node = graph.knobs[static_cast<size_t>(place)];
        const Words* words = wordsOf(name, node.id);
        if (words == nullptr) return std::nullopt;
        Knob& knob = out[static_cast<size_t>(place)];
        knob = {node.id, node.label, std::string(words->plain), std::string(words->caption), words->about, node.min, node.max, node.fallback};
        // The six between Music and Speed are uKnob[0..5] on these two graphs.
        const int k = place - 1;
        if (!own || k < 0 || k >= catalogue::kStyleKnobs) continue;
        if (const Name* named = rowOf(kNames, style, k)) {
            knob.name = named->name;
            knob.caption = named->caption;
        }
        if (const PlainMeaning* meaning = rowOf(kPlainMeanings, style, k)) knob.plain = meaning->plain;
        if (rowOf(kOneWay, style, k) != nullptr) knob.min = knob.rest;
    }
    return out;
}

}  // namespace geode::viz::knobs
