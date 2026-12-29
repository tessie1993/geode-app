#include "viz/knobs/SavedKnobs.hpp"

#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <optional>
#include <utility>

#include "util/TableNumber.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"

namespace geode::viz::knobs {

namespace {

constexpr std::string_view kHeader = "styleknobs|2";
// The longest a float's shortest text is ("-1.17549435e-38"), and some.
constexpr size_t kMaxNumberBytes = 24;

// Letters, digits, '_' and '-', as a node's id (docs/sound-nodes.md) and a style's.
bool isId(std::string_view s, size_t most) {
    return !s.empty() && s.size() <= most && std::all_of(s.begin(), s.end(), [](char c) {
        return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_' || c == '-';
    });
}

// The text up to `mark`, which `rest` then begins after.
std::string_view upTo(char mark, std::string_view& rest) {
    const size_t at = rest.find(mark);
    const std::string_view head = rest.substr(0, at);
    rest = at == std::string_view::npos ? std::string_view() : rest.substr(at + 1);
    return head;
}

// strtof, not from_chars: the NDK's libc++ has no float from_chars on older API levels.
std::optional<float> number(std::string_view s) {
    if (s.empty() || s.size() > kMaxNumberBytes || s.find_first_not_of("0123456789+-.eE") != std::string_view::npos) return std::nullopt;
    const std::string text(s);
    char* end = nullptr;
    const float v = std::strtof(text.c_str(), &end);
    if (end != text.c_str() + text.size() || !std::isfinite(v)) return std::nullopt;
    return v;
}

}  // namespace

SavedKnobs SavedKnobs::parse(std::string_view text) {
    SavedKnobs out;
    if (text.size() > kMaxTextBytes || upTo('\n', text) != kHeader) return out;
    while (!text.empty() && out.styles_.size() < kMaxStyles) {
        std::string_view line = upTo('\n', text);
        const std::string style = catalogue::resolveId(std::string(upTo('|', line)));
        if (!isId(style, kMaxStyleIdBytes) || out.styles_.contains(style)) continue;
        Values values;
        while (!line.empty() && values.size() < kMaxKnobsOfStyle) {
            std::string_view value = upTo('|', line);
            const std::string_view id = upTo('=', value);
            const std::optional<float> v = number(value);
            if (v && isId(id, nodes::kMaxIdBytes)) values.emplace(id, *v);
        }
        if (!values.empty()) out.styles_.emplace(style, std::move(values));
    }
    return out;
}

std::string SavedKnobs::text() const {
    if (styles_.empty()) return "";
    std::string out(kHeader);
    for (const auto& [style, values] : styles_) {
        out += '\n';
        out += style;
        for (const auto& [id, value] : values) {
            out += '|';
            out += id;
            out += '=';
            out += tableNumber(value);
        }
    }
    return out;
}

const SavedKnobs::Values* SavedKnobs::of(const std::string& styleId) const {
    const auto at = styles_.find(catalogue::resolveId(styleId));
    return at == styles_.end() ? nullptr : &at->second;
}

bool SavedKnobs::set(const std::string& styleId, const Knob& knob, float value) {
    const std::string& style = catalogue::resolveId(styleId);
    if (!std::isfinite(value) || !isId(style, kMaxStyleIdBytes) || !isId(knob.id, nodes::kMaxIdBytes)) return false;
    const float held = std::clamp(value, knob.min, knob.max);
    const auto at = styles_.find(style);
    if (held == knob.rest) {
        if (at == styles_.end()) return true;
        at->second.erase(knob.id);
        if (at->second.empty()) styles_.erase(at);
        return true;
    }
    if (at == styles_.end()) {
        if (styles_.size() >= kMaxStyles) return false;
        styles_[style][knob.id] = held;
        return true;
    }
    if (at->second.size() >= kMaxKnobsOfStyle && !at->second.contains(knob.id)) return false;
    at->second[knob.id] = held;
    return true;
}

float SavedKnobs::valueOf(const std::string& styleId, const Knob& knob) const {
    const Values* values = of(styleId);
    if (values == nullptr) return knob.rest;
    const auto at = values->find(knob.id);
    return at == values->end() ? knob.rest : std::clamp(at->second, knob.min, knob.max);
}

void SavedKnobs::reset(const std::string& styleId) { styles_.erase(catalogue::resolveId(styleId)); }

std::vector<std::string> SavedKnobs::styles() const {
    std::vector<std::string> out;
    out.reserve(styles_.size());
    for (const auto& [style, values] : styles_) out.push_back(style);
    return out;
}

void SavedKnobs::turn(const std::string& styleId, nodes::Setup& setup) const {
    if (const Values* values = of(styleId)) {
        for (const auto& [id, value] : *values) setup.turn(id, value);
    }
}

}  // namespace geode::viz::knobs
