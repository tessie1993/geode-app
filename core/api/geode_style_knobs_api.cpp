// The style knobs' C ABI (core/viz/knobs): what a style's eight are, and the saved text with one turned. Marshals only.
#include "api/geode_style_knobs_api.h"

#include <memory>
#include <optional>
#include <string>
#include <utility>

#include "util/TableNumber.hpp"
#include "viz/glsl/ShaderSource.hpp"
#include "viz/knobs/KnobGraphs.hpp"

namespace knobs = geode::viz::knobs;

namespace {

std::string textOf(const char* text) { return text ? text : ""; }

std::optional<knobs::Knobs> knobsOf(AAssetManager* assets, const std::string& styleId) {
    const geode::viz::ShaderSource files(assets);
    return knobs::KnobGraphs::shared([&files](const std::string& path) { return files.readAsset(path); })->knobsOf(styleId);
}

}  // namespace

extern "C" {

const char* geode_style_knobs(AAssetManager* assets, const char* scene_id) {
    thread_local std::string out;
    out.clear();
    try {
        const auto eight = knobsOf(assets, textOf(scene_id));
        if (!eight) return out.c_str();
        std::string rows;
        for (const knobs::Knob& k : *eight) {
            for (const std::string& cell : {k.id, k.name, k.caption}) rows += cell + '\t';
            rows += k.about == knobs::About::Sound ? "sound" : "look";
            for (const float number : {k.min, k.max, k.rest}) rows += '\t' + geode::viz::tableNumber(number);
            rows += '\n';
        }
        out = std::move(rows);
    } catch (...) {
        out.clear();
    }
    return out.c_str();
}

int geode_style_knobs_values(AAssetManager* assets, const char* saved, const char* scene_id, float* out, int capacity) {
    if (!out || capacity < knobs::kPerStyle) return 0;
    try {
        const std::string style = textOf(scene_id);
        const auto eight = knobsOf(assets, style);
        if (!eight) return 0;
        const knobs::SavedKnobs turned = knobs::SavedKnobs::parse(textOf(saved));
        int n = 0;
        for (const knobs::Knob& k : *eight) out[n++] = turned.valueOf(style, k);
        return n;
    } catch (...) {
        return 0;
    }
}

const char* geode_style_knobs_turn(AAssetManager* assets, const char* saved, const char* scene_id, const char* knob_id, float value) {
    thread_local std::string out;
    try {
        out = textOf(saved);
        const std::string style = textOf(scene_id);
        const std::string id = textOf(knob_id);
        const auto eight = knobsOf(assets, style);
        if (!eight) return out.c_str();
        knobs::SavedKnobs turned = knobs::SavedKnobs::parse(out);
        for (const knobs::Knob& k : *eight) {
            if (k.id != id) continue;
            if (turned.set(style, k, value)) out = turned.text();
            break;
        }
        return out.c_str();
    } catch (...) {
        return saved ? saved : "";
    }
}

const char* geode_style_knobs_reset(const char* saved, const char* scene_id) {
    thread_local std::string out;
    try {
        knobs::SavedKnobs turned = knobs::SavedKnobs::parse(textOf(saved));
        turned.reset(textOf(scene_id));
        out = turned.text();
        return out.c_str();
    } catch (...) {
        return saved ? saved : "";
    }
}

}  // extern "C"
