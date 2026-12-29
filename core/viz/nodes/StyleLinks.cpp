#include "viz/nodes/StyleLinks.hpp"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdlib>
#include <utility>

#include "viz/nodes/ParamTargets.hpp"

namespace geode::viz::nodes {

namespace {

constexpr std::string_view kMark = "//#property";

// The next word of `rest`, which moves on past it; "" at the end.
std::string_view word(std::string_view& rest) {
    const size_t from = rest.find_first_not_of(" \t\r");
    if (from == std::string_view::npos) return rest = {};
    rest.remove_prefix(from);
    const std::string_view found = rest.substr(0, rest.find_first_of(" \t\r"));
    rest.remove_prefix(found.size());
    return found;
}

bool number(std::string_view text, float& out) {
    const std::string own(text);
    char* end = nullptr;
    out = std::strtof(own.c_str(), &end);
    return !own.empty() && end == own.c_str() + own.size() && std::isfinite(out);
}

// "float uBars[16];" and "-1 1 0 light" as a property; what is wrong, "" for nothing.
std::string read(std::string_view declared, std::string_view said, Property& out) {
    if (word(declared) != "uniform") return "a property is a uniform";
    std::string_view type = word(declared);
    if (type == "highp" || type == "mediump" || type == "lowp") type = word(declared);
    if (type != "float") return "a property is a float or an array of them";
    std::string_view name = word(declared);
    if (name.empty() || name.back() != ';') return "one uniform a line, its ; right after it";
    name.remove_suffix(1);
    if (const size_t open = name.find('['); open != std::string_view::npos) {
        float width = 0.0f;
        if (name.back() != ']' || !number(name.substr(open + 1, name.size() - open - 2), width) || width != std::floor(width) || width < 2.0f ||
            width > static_cast<float>(kMaxChannels)) {
            return "an array has a plain size of 2 to " + std::to_string(kMaxChannels);
        }
        out.width = static_cast<int>(width);
        name = name.substr(0, open);
    }
    if (name.size() < 2 || name[0] != 'u' || std::isupper(static_cast<unsigned char>(name[1])) == 0) return "its name is u and a capital letter on";
    out.name = std::string(name.substr(1));
    out.name[0] = static_cast<char>(std::tolower(static_cast<unsigned char>(out.name[0])));
    if (!number(word(said), out.lo) || !number(word(said), out.hi) || !number(word(said), out.rest)) return "it gives its least, its most and where it rests";
    if (out.lo >= out.hi || out.rest < out.lo || out.rest > out.hi) return "it rests between its least and its most";
    for (std::string_view more = word(said); !more.empty(); more = word(said)) {
        if (more == "light") {
            out.light = true;
        } else if (more == "turns") {
            out.turns = true;
        } else {
            return "it knows light and turns, not " + std::string(more);
        }
    }
    return {};
}

}  // namespace

std::vector<Property> propertiesIn(std::string_view source, std::string* why) {
    std::vector<Property> found;
    while (!source.empty()) {
        const size_t end = source.find('\n');
        const std::string_view line = source.substr(0, end);
        source.remove_prefix(end == std::string_view::npos ? source.size() : end + 1);
        const size_t mark = line.find(kMark);
        if (mark == std::string_view::npos) continue;
        Property property;
        std::string wrong = read(line.substr(0, mark), line.substr(mark + kMark.size()), property);
        if (wrong.empty() && std::ranges::any_of(found, [&](const Property& p) { return p.name == property.name; })) wrong = "another has its name";
        if (wrong.empty()) {
            found.push_back(std::move(property));
        } else if (why != nullptr) {
            *why = std::string(line) + ": " + wrong;
        }
    }
    return found;
}

StyleLinks::StyleLinks(std::vector<Property> properties) : properties_(std::move(properties)) {
    for (const Property& p : properties_) {
        at_.push_back(values_.size());
        values_.insert(values_.end(), static_cast<size_t>(p.width), p.rest);
    }
}

std::unique_ptr<StyleLinks> StyleLinks::resting(std::vector<Property> properties) {
    return std::unique_ptr<StyleLinks>(new StyleLinks(std::move(properties)));
}

std::unique_ptr<StyleLinks> StyleLinks::load(const std::string& text, std::vector<Property> properties, std::string* why) {
    std::unique_ptr<StyleLinks> links = resting(std::move(properties));
    const auto refuse = [why](std::string said) {
        if (why != nullptr) *why = std::move(said);
        return nullptr;
    };
    // The style's own names first: one that is a control's too is the style's. No set for a light: its floors are for one
    // value (NodeRunner::outSet), which then goes to every place.
    const Loaded loaded = nodes::load(text, [&](std::string_view name) -> std::optional<Target> {
        for (size_t i = 0; i < links->properties_.size(); ++i) {
            const Property& p = links->properties_[i];
            if (p.name == name) return Target{-1, 1.0f, p.light, p.turns, p.light ? 1 : p.width, static_cast<int>(i)};
        }
        return paramTarget(name);
    });
    if (loaded.program == nullptr) return refuse(loaded.error.text());
    for (const Program::Out& out : loaded.program->outs) {
        if (out.steady && out.target.property < 0) return refuse("an out on a control of the look hears no sound: the look itself says where it stands");
    }
    links->movesStyle_ = std::ranges::any_of(loaded.program->outs, [&](const Program::Out& out) {
        const int property = out.target.property;
        return property < 0 || links->properties_[static_cast<size_t>(property)].name.find('.') == std::string::npos;
    });
    links->player_.set(loaded.program);
    return links;
}

void StyleLinks::frame(float reactAmount, float dt) {
    if (!player_.loaded()) return;
    if (!std::isfinite(dt) || dt < 0.0f) dt = 0.0f;
    player_.settle(dt);
    eased_ = std::min(player_.heardFor() / kEase, 1.0f);
    const float react = eased_ * std::clamp(std::isfinite(reactAmount) ? reactAmount : 1.0f, 0.0f, 2.0f) * player_.gain();
    for (size_t i = 0; i < properties_.size(); ++i) {
        std::fill_n(values_.begin() + static_cast<std::ptrdiff_t>(at_[i]), properties_[i].width, properties_[i].rest);
    }
    const std::vector<Program::Out>& outs = player_.program()->outs;
    for (size_t o = 0; o < outs.size(); ++o) {
        const Program::Out& out = outs[o];
        if (out.target.property < 0) continue;
        const Property& p = properties_[static_cast<size_t>(out.target.property)];
        float* const to = values_.data() + at_[static_cast<size_t>(out.target.property)];
        const int from = static_cast<int>(o);
        const int set = player_.channels(from);
        // A set fills its first places, one value goes to all of them. A steady out is a setting, so Reaction strength is not
        // its; and a turn has to stay one turn, or it jumps where it goes round.
        const float reach = out.steady ? 1.0f : react;
        for (int c = 0; c < (set > 1 ? std::min(set, p.width) : p.width); ++c) {
            const int channel = set > 1 ? c : 0;
            if (p.turns) {
                to[c] += (out.steady ? 1.0f : eased_) * player_.turned(from, channel, out.amount);
                continue;
            }
            const float x = player_.out(from, channel);
            to[c] = out.multiply ? to[c] * (1.0f + reach * out.amount * (x - 1.0f)) : to[c] + reach * out.amount * x;
        }
    }
    for (size_t i = 0; i < properties_.size(); ++i) {
        const Property& p = properties_[i];
        for (float& v : std::span(values_).subspan(at_[i], static_cast<size_t>(p.width))) {
            v = p.turns ? v - std::floor(v) : std::clamp(v, p.lo, p.hi);
        }
    }
}

}  // namespace geode::viz::nodes
