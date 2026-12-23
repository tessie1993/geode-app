#include "viz/panel/CustomizeRows.hpp"

#include <algorithm>
#include <array>
#include <cctype>
#include <cmath>

#include "viz/CameraRig.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/panel/ControlRange.hpp"
#include "viz/panel/CustomizeMap.hpp"
#include "viz/looks/LookSnapshot.hpp"
#include "viz/panel/PanelText.hpp"
#include "viz/panel/SliderMap.hpp"
#include "util/TableNumber.hpp"

namespace geode::viz::customize {

namespace {

const Control* find(std::string_view key) {
    for (const auto& c : controls()) {
        if (key == c.key) return &c;
    }
    return nullptr;
}

std::string num(float v) { return tableNumber(v); }

const SceneParams& defaults() {
    static const SceneParams kDefaults;
    return kDefaults;
}

// A row's free text: a '|' or a line end would break it.
std::string cell(std::string_view text) {
    std::string out(text);
    for (char& c : out) {
        if (c == '|' || c == '\n' || c == '\r') c = ' ';
    }
    return out;
}

// A style knob row's name and description on a style that names it; null for every other row.
const catalogue::KnobName* ownName(const Control& c, const std::string& styleId) {
    static constexpr std::array<std::string_view, catalogue::kStyleKnobs> kFields{
        {"knobPulse", "knobTexture", "knobFlow", "knobTone", "knobBuild", "knobSpace"}};
    for (int k = 0; k < catalogue::kStyleKnobs; ++k) {
        if (kFields[static_cast<size_t>(k)] == c.field) return catalogue::knobName(styleId, k);
    }
    return nullptr;
}

// Whether the dive stage draws the tunnel the Ring spacing .. Dive lens rows shape (Renderer::drawDive).
bool tunnelDraws(const SceneParams& p, const std::string& styleId) {
    const bool liquid = p.get("flowEnabled") != 0.0f;
    const bool endless = p.get("endlessZoom") != 0.0f;
    if (styleId.empty()) return endless || liquid || CameraRig::flatDive(p) != 0.0f;
    if (catalogue::fliesCamera(styleId)) return endless || liquid;
    return !liquid && (endless || CameraRig::flatDive(p) != 0.0f);
}

bool ruleHolds(const Control& c, const SceneParams& p, const RowContext& ctx) {
    switch (c.rule) {
        case Rule::Always: return true;
        case Rule::CatchPoints: return p.get("fluidCatchPoints") > 0.0f;
        case Rule::DiveOrLiquid: return p.get("endlessZoom") != 0.0f || p.get("flowEnabled") != 0.0f;
        case Rule::Liquid: return p.get("flowEnabled") != 0.0f;
        case Rule::FluidStyle: return ctx.styleId.empty() || catalogue::has(catalogue::Trait::Fluid, ctx.styleId);
        case Rule::FluidGlow: return p.get("fluidBloom") != 0.0f;
        case Rule::Sunrays: return p.get("fluidSunrays") != 0.0f;
        case Rule::Trails: return live(c.key, p, ctx.styleId);
        case Rule::Tunnel: return tunnelDraws(p, ctx.styleId);
        case Rule::Follow: return p.get("flowEnabled") != 0.0f || tunnelDraws(p, ctx.styleId);
        case Rule::Drive: return !catalogue::deafToAudioDrive(ctx.styleId) || tunnelDraws(p, ctx.styleId);
        case Rule::Unsearched: return ctx.query.find_first_not_of(" \t") == std::string::npos;
        case Rule::Transition: return ctx.transition;
    }
    return true;
}

// Whether a control reaches the style: Dive speed with Liquid on reaches every style, since Liquid dives on any.
bool reachesHere(const Control& c, const SceneParams& p, const RowContext& ctx) {
    if (c.rule == Rule::DiveOrLiquid && p.get("flowEnabled") != 0.0f) return true;
    return reaches(c.key, ctx.styleId);
}

int clampedChoice(const SceneParams& p, const char* field, size_t count) {
    const int at = static_cast<int>(std::lround(p.get(field)));
    return std::clamp(at, 0, std::max(static_cast<int>(count) - 1, 0));
}

void choiceRow(std::string& out, const char* type, const Control& c, const SceneParams& p) {
    const int slot = SceneParams::slotOf(c.field);
    if (slot < 0) return;
    const auto& labels = SceneParams::choices(static_cast<ParamSlot>(slot));
    if (labels.empty()) return;
    out += std::string(type) + "|" + c.key + "|" + c.field + "|" + labelOf(c) + "|" + std::to_string(clampedChoice(p, c.field, labels.size()));
    for (const auto& label : labels) out += "|" + cell(label);
    out += '\n';
}

void sliderRow(std::string& out, const Control& c, const SceneParams& p, const char* label) {
    control::Range range{};
    if (!control::of(c.field, range)) return;
    // A whole-fold control stops on each count by hand, though a knob or a wave still moves it smoothly.
    const int steps = std::string_view(c.field) == "kaleidoFolds"
                          ? slider::intSteps(static_cast<int>(range.min), static_cast<int>(range.max))
                          : 0;
    out += std::string("SLIDER|") + c.key + "|" + c.field + "|" + cell(label) + "|" + num(p.get(c.field)) + "|" + num(range.min) + "|" +
           num(range.max) + "|" + (c.noDefault ? std::string() : num(defaults().get(c.field))) + "|" + std::to_string(c.unit) + "|" +
           std::to_string(steps) + "\n";
}

void intRow(std::string& out, const Control& c, const SceneParams& p) {
    control::Range range{};
    if (!control::of(c.field, range)) return;
    out += std::string("INT|") + c.key + "|" + c.field + "|" + labelOf(c) + "|" + std::to_string(std::lround(p.get(c.field))) + "|" +
           std::to_string(static_cast<int>(range.min)) + "|" + std::to_string(static_cast<int>(range.max)) + "\n";
}

void checkRow(std::string& out, const Control& c, const SceneParams& p) {
    out += std::string("CHECK|") + c.key + "|" + c.field + "|" + labelOf(c) + "|" + (p.get(c.field) != 0.0f ? "1" : "0") + "\n";
}

void pieceRow(std::string& out, std::string_view id, std::string_view lockKey, std::string_view label, std::string_view text) {
    out += "PIECE|" + std::string(id) + "|" + std::string(lockKey) + "|" + cell(label) + "|" + cell(text) + "\n";
}

void piece(std::string& out, const Control& c, const RowContext&) {
    const std::string_view id = c.key;
    if (id == "Reaction DNA") {
        // Found by its key or by its words. The words are the shell's, so the shell does the matching: under a
        // search it keeps this row when the query matches the lock key or the label it resolved.
        pieceRow(out, "@personality", c.key, panel::ref(c.label), panel::ref("customize_new_personality"));
    } else if (id == "@rise_fall") {
        // How fast the picture follows a sound up and lets it go.
        out += std::string("SHELL|Rise|ATTACK|") + panel::ref("customize_rise") + "|0.05|1|-1\n";
        out += std::string("SHELL|Fall|DECAY|") + panel::ref("customize_fall") + "|0.02|0.6|-1\n";
    } else if (id == "@transition_length") {
        out += std::string("SHELL|Transition length|TRANSITION|") + panel::ref(c.label) + "|" + num(kTransitionMsMin / 1000.0f) + "|" +
               num(kTransitionMsMax / 1000.0f) + "|" + std::to_string(c.unit) + "\n";
    } else if (id == "@waves") {
        pieceRow(out, id, id, panel::ref(c.label), panel::ref("customize_randomize_waves"));
    } else {
        pieceRow(out, id, id, panel::ref(c.label), "");
    }
}

void palette(std::string& out, const Control& c, const RowContext& ctx) {
    if (ctx.query.find_first_not_of(" \t") == std::string::npos) {
        const std::string take = panel::ref("customize_palette_from_artwork");
        pieceRow(out, "@art_palette", c.key, take, take);
    }
    if (!matches(ctx.query, c.key)) return;
    // The stack draws on the shader styles; elsewhere the look's own palette is one list.
    const bool stack = ctx.styleId.empty() || catalogue::reaches(catalogue::Scope::ShaderLook, ctx.styleId);
    pieceRow(out, stack ? "@palette_stack" : "@palette_list", c.key, c.key, "");
}

void geometry(std::string& out, const Control& c, const SceneParams& p, const RowContext& ctx) {
    if (!ctx.styleId.empty() && !catalogue::has(catalogue::Trait::Cymatics, ctx.styleId)) return;
    if (const auto held = catalogue::overrideOf(ctx.styleId, c.key)) {
        const int slot = SceneParams::slotOf(c.field);
        if (slot < 0) return;
        const auto& shapes = SceneParams::choices(static_cast<ParamSlot>(slot));
        const int at = static_cast<int>(std::lround(*held));
        if (at >= 0 && at < static_cast<int>(shapes.size())) {
            out += std::string("HINT|") + c.key + "|" + cell(panel::ref("customize_shape_held", {std::string(shapes[static_cast<size_t>(at)])})) + "\n";
            return;
        }
    }
    choiceRow(out, "CHIPS", c, p);
}

void liquid(std::string& out, const Control& c, const SceneParams& p, const RowContext&) { checkRow(out, c, p); }

}  // namespace

bool blank(std::string_view query) { return query.find_first_not_of(" \t") == std::string_view::npos; }

bool matches(std::string_view query, std::string_view text) {
    const size_t first = query.find_first_not_of(" \t");
    if (first == std::string_view::npos) return true;
    const size_t last = query.find_last_not_of(" \t");
    const std::string_view q = query.substr(first, last - first + 1);
    const auto lower = [](char ch) { return static_cast<char>(std::tolower(static_cast<unsigned char>(ch))); };
    const auto it = std::search(text.begin(), text.end(), q.begin(), q.end(), [&](char a, char b) { return lower(a) == lower(b); });
    return it != text.end();
}

std::string rows(std::string_view keys, const SceneParams& p, const RowContext& ctx) {
    std::string out = "rows|" + std::to_string(kRowsVersion) + "\n";
    size_t start = 0;
    while (start < keys.size()) {
        const size_t end = std::min(keys.find('\n', start), keys.size());
        const std::string_view key = keys.substr(start, end - start);
        start = end + 1;
        const Control* c = find(key);
        // A name the map has and this table does not: nothing, rather than a wrong widget.
        if (!c || !reachesHere(*c, p, ctx) || !ruleHolds(*c, p, ctx)) continue;
        switch (c->widget) {
            case Widget::Slider: {
                const catalogue::KnobName* own = ownName(*c, ctx.styleId);
                sliderRow(out, *c, p, own ? own->label : labelOf(*c));
                if (own) {
                    out += std::string("HINT|") + c->key + "|" + cell(own->description) + "\n";
                } else if (c->tip) {
                    out += std::string("HINT|") + c->key + "|" + cell(panel::ref(c->tip)) + "\n";
                }
                break;
            }
            case Widget::IntSlider: intRow(out, *c, p); break;
            case Widget::Check: checkRow(out, *c, p); break;
            case Widget::Chips: choiceRow(out, "CHIPS", *c, p); break;
            case Widget::Pick: choiceRow(out, "PICK", *c, p); break;
            case Widget::Palette: palette(out, *c, ctx); break;
            case Widget::Geometry: geometry(out, *c, p, ctx); break;
            case Widget::Liquid: liquid(out, *c, p, ctx); break;
            case Widget::Piece: piece(out, *c, ctx); break;
        }
    }
    return out;
}

}  // namespace geode::viz::customize
