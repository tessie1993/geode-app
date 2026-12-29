#include "viz/director/StyleEnergy.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <unordered_map>

#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/styles/catalogue/StyleCatalog.hpp"

namespace geode::viz::style_energy {

namespace {

using catalogue::Look;

// Where each look group rests (Catalogue::Look order).
constexpr std::array<float, catalogue::kLookCount> kByLook = {
    0.32f,  // Flowing
    0.40f,  // Living
    0.62f,  // Psychedelic
    0.48f,  // Fractals
    0.30f,  // Space
    0.57f,  // FlyThrough
    0.48f,  // Glass
    0.50f,  // Patterns
    0.58f,  // Classic
};

struct Word {
    const char* word;
    float lift;
};

// What an id's words say, one part of it between underscores at a time (hand: the catalogue carries no mood).
constexpr Word kWords[] = {
    {"storm", 0.16f},  {"sporestorm", 0.16f}, {"nova", 0.16f},     {"bolt", 0.16f},    {"burst", 0.16f},
    {"neon", 0.16f},   {"show", 0.16f},       {"volcano", 0.16f},  {"vortex", 0.16f},  {"pulsar", 0.16f},
    {"mosh", 0.16f},   {"drive", 0.16f},      {"outrun", 0.16f},   {"splinter", 0.16f}, {"ember", 0.12f},
    {"predator", 0.12f}, {"rivals", 0.12f},   {"solar", 0.12f},    {"blacklight", 0.12f}, {"particle", 0.12f},
    {"warp", 0.12f},   {"smear", 0.12f},      {"mercury", 0.08f},  {"tunnel", 0.08f},  {"spiral", 0.08f},
    {"kaleido", 0.08f}, {"kaleid", 0.08f},    {"flight", 0.08f},   {"fall", 0.08f},    {"glow", 0.08f},
    {"needles", 0.08f}, {"city", 0.08f},      {"scan", 0.08f},     {"tv", 0.08f},      {"rain", 0.08f},
    {"cycle", 0.08f},  {"serpent", 0.08f},    {"ribbon", 0.08f},
    {"veil", -0.16f},  {"dust", -0.16f},      {"drift", -0.16f},   {"ghost", -0.16f},  {"ghosts", -0.16f},
    {"soap", -0.16f},  {"lotus", -0.16f},     {"willow", -0.16f},  {"bonsai", -0.16f}, {"meadow", -0.16f},
    {"glacier", -0.16f}, {"pool", -0.16f},    {"aurora", -0.16f},  {"ink", -0.16f},    {"sakura", -0.16f},
    {"frost", -0.12f}, {"ice", -0.12f},       {"seed", -0.12f},    {"buds", -0.12f},   {"bells", -0.12f},
    {"moon", -0.12f},  {"isles", -0.12f},     {"dunes", -0.12f},   {"cloth", -0.12f},  {"curtain", -0.12f},
    {"cocoon", -0.12f}, {"pearls", -0.12f},   {"bubbles", -0.12f}, {"melt", -0.12f},   {"nectar", -0.12f},
    {"ocean", -0.12f}, {"ripples", -0.12f},   {"temple", -0.08f},  {"cathedral", -0.08f}, {"lava", -0.08f},
};

struct ByHand {
    const char* id;
    float energy;
};

// Styles the rules misread, set outright (hand).
constexpr ByHand kByHand[] = {
    {"bars", 0.75f},        // spectrum bars that jump on every beat
    {"black_hole", 0.5f},   // a slow, heavy spin, more drama than a calm sky
    {"winter", 0.35f},      // a still, snowy scene under a psychedelic grade
    {"starfield", 0.62f},   // a warp-speed fly through the stars, not a still sky
    {"plasma", 0.55f},      // fast colour cycling, more than a slow flow
    {"nebula_flight", 0.52f},  // a flight through the gas, not a drifting cloud
    {"crystal_tumble", 0.58f},  // every band throws a handful of crystals
};

float wordsOf(std::string_view id) {
    float lift = 0.0f;
    while (!id.empty()) {
        const size_t cut = id.find('_');
        const std::string_view part = id.substr(0, cut);
        for (const Word& w : kWords) {
            if (part == w.word) lift += w.lift;
        }
        if (cut == std::string_view::npos) break;
        id.remove_prefix(cut + 1);
    }
    return lift;
}

// How much of the beat reaches the style, from what its shader reads and how it moves (StyleBandReads, the marched
// view): a style that pumps with the bass and sparkles with the treble runs hotter than one that reads neither, and
// one that flies the camera rig hotter than one held still. Spreads styles within a look group.
float reaction(const std::string& id) {
    float r = 0.0f;
    if (catalogue::shows(catalogue::Scope::BassBand, id)) r += 0.04f;
    if (catalogue::shows(catalogue::Scope::TrebleBand, id)) r += 0.03f;
    if (catalogue::fliesCamera(id)) r += 0.03f;
    // Centred, so a group's base stays its middle.
    return r - 0.05f;
}

// The dedicated renderers' own motion, from their tables; 0 for a shader style.
float tableMotion(const std::string& id) {
    if (const auto* a = styles::acid(id)) return 0.15f * a->overdrive + 1.5f * (a->hueRate - 0.04f) + 3.0f * (a->zoom - 1.01f);
    if (const auto* f = styles::fluid(id)) return 0.15f * (f->curl - 1.0f) + 0.15f * (f->splatForce - 1.0f) + 0.05f * (f->bloom - 1.0f);
    if (const auto* s = styles::silk(id)) return 0.3f * (s->flow - 1.0f) + 0.1f * (s->strokes - 1.0f);
    if (const auto* m = styles::myco(id)) return 0.3f * (m->moveStep - 1.0f) + 0.6f * (m->jitter - 0.06f);
    if (const auto* c = styles::cymatics(id)) return 0.12f * (c->flow - 1.0f) + 0.1f * (c->swirl - 1.0f) + 0.05f * (c->glow - 1.0f);
    return 0.0f;
}

float derive(const std::string& id) {
    for (const ByHand& h : kByHand) {
        if (id == h.id) return h.energy;
    }
    float e = kByLook[static_cast<size_t>(catalogue::lookOf(id))];
    e += 0.08f * std::min(std::fabs(catalogue::spinRate(id)), 1.5f);
    e += tableMotion(id);
    e += reaction(id);
    e += wordsOf(id);
    // Two decimals, so the table pins it exactly.
    return std::round(std::clamp(e, 0.05f, 0.95f) * 100.0f) / 100.0f;
}

const std::unordered_map<std::string, float>& table() {
    static const std::unordered_map<std::string, float> kTable = [] {
        std::unordered_map<std::string, float> out;
        for (const std::string& id : catalogue::allIds()) out.emplace(id, derive(id));
        return out;
    }();
    return kTable;
}

}  // namespace

float of(std::string_view id) {
    const auto& t = table();
    const auto it = t.find(catalogue::resolveId(std::string(id)));
    return it == t.end() ? 0.5f : it->second;
}

Tier tierOf(float energy) {
    if (energy < kCalmBelow) return Tier::Calm;
    return energy >= kIntenseFrom ? Tier::Intense : Tier::Medium;
}

const char* name(Tier tier) {
    switch (tier) {
        case Tier::Calm: return "calm";
        case Tier::Medium: return "medium";
        case Tier::Intense: return "intense";
    }
    return "medium";
}

float weight(float energy, float target, float strength) {
    if (!(target >= 0.0f) || !(strength > 0.0f) || !std::isfinite(energy)) return 1.0f;
    // A bell around the target (a third of the range is far), over a floor that never reaches 0: the music leans the
    // draw, every style stays drawable.
    constexpr float kWidth = 0.18f;
    const float s = std::min(strength, 1.0f);
    const float d = energy - std::min(target, 1.0f);
    const float near = std::exp(-d * d / (2.0f * kWidth * kWidth));
    const float floor = 1.0f - 0.9f * s;
    return floor + (1.0f - floor) * near;
}

std::string text() {
    std::string out;
    char value[16];
    for (const std::string& id : catalogue::allIds()) {
        const float e = of(id);
        std::snprintf(value, sizeof value, "%.2f", static_cast<double>(e));
        out += id;
        out += '|';
        out += name(tierOf(e));
        out += '|';
        out += value;
        out += '\n';
    }
    return out;
}

}  // namespace geode::viz::style_energy
