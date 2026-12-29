#include "viz/modulation/ModCatalog.hpp"

#include <initializer_list>
#include <array>

#include "viz/modulation/ModMatrix.hpp"
#include <array>

#include "viz/modulation/ModTargets.hpp"
#include "viz/modulation/ReactionText.hpp"
#include "viz/panel/CustomizeControls.hpp"
#include "util/TableNumber.hpp"

namespace geode::viz::modcatalog {

namespace {

struct Words {
    const char* name;
    const char* label;
};

constexpr std::array<const char*, kSourceCount> kSourceLabels{{
    "Steady wave", "Bass band", "Mid band", "Treble band", "Level", "Brightness", "Note starts", "Stereo width",
    "L/R movement",
}};
constexpr std::array<const char*, kPolarityCount> kPolarityLabels{{"Both ways", "Up only", "Down only"}};
constexpr std::array<const char*, kCurveCount> kCurveLabels{{"Linear", "Exponential", "Logarithmic", "S-curve"}};
constexpr std::array<const char*, kWaveCount> kWaveLabels{{
    "Sine", "Triangle", "Saw", "Square", "Random steps", "Random glide",
}};
constexpr std::array<Words, kBandCount> kBands{{
    {"BASS", "Bass"},
    {"MID", "Mid"},
    {"TREBLE", "Treble"},
    {"RMS", "Level"},
    {"BRIGHTNESS", "Brightness"},
    {"WIDTH", "Stereo width"},
}};
constexpr std::array<Words, kReactModeCount> kModes{{
    {"FOLLOW", "Follow"}, {"STEP", "Step"}, {"SPIN", "Add up"}, {"JUMP", "Jump"}, {"TOGGLE", "Toggle"}, {"JUMP_SETTLED", "Jump, settled"},
}};

// The reaction sources' groups (ReactSourceInfo::group), in the order the source picker lists them.
constexpr std::array<Words, 11> kGroups{{
    {"LEVELS", "Levels"},
    {"DRUMS", "Drums"},
    {"EVENTS", "Events"},
    {"MELODY", "Melody"},
    {"CLOCKS", "Clocks"},
    {"TEXTURE", "Texture"},
    {"EQ", "EQ bands"},
    {"RHYTHM", "Rhythm"},
    {"HARMONY", "Harmony"},
    {"FORM", "Song form"},
    {"BEAT_GRID", "Beat grid"},
}};

// The moments a wave or an envelope can fire on ("On a moment"), one per Moment in wire order.
constexpr std::array<Words, kSourceMoments> kMoments{{
    {"KICK", "Kick"},
    {"SNARE", "Snare"},
    {"HAT", "Hi-hat"},
    {"BASS", "Bass"},
    {"DROP", "Drop"},
    {"BUILD_UP", "Build-up"},
    {"CHORD_CHANGE", "Chord change"},
    {"NEW_SECTION", "New section"},
    {"NOTE", "Note"},
    {"LOUDNESS", "Loudness"},
}};

constexpr std::array<float, kBeatChoices> kBeats{{0.0f, 1.0f, 2.0f, 4.0f, 8.0f, 16.0f, 32.0f}};

// The ordinal whose name (by nameAt) is `wanted`; -1 when none is.
template <typename NameAt>
int ordinalNamed(int count, std::string_view wanted, NameAt nameAt) {
    if (wanted.empty()) return -1;
    for (int i = 0; i < count; ++i) {
        if (wanted == std::string_view(nameAt(i))) return i;
    }
    return -1;
}

std::string row(const char* kind, int ordinal, const char* name, const char* label) {
    return std::string(kind) + "|" + std::to_string(ordinal) + "|" + name + "|" + label;
}

void countRow(std::string& out, const char* name, int n) {
    out += std::string("count|") + name + "|" + std::to_string(n) + "\n";
}

void rangeRow(std::string& out, const char* name, float def, float lo, float hi) {
    out += std::string("range|") + name + "|" + tableNumber(def) + "|" + tableNumber(lo) + "|" + tableNumber(hi) + "\n";
}

void configRange(std::string& out, const char* name, config::Slot slot) {
    const config::Spec& s = config::spec(slot);
    rangeRow(out, name, s.defaultValue, s.min, s.max);
}

// The modulation matrix's counts, choices and slider reaches (viz/modulation/ModMatrix). The names are the ones a
// saved matrix carries (ModMatrixDocument).
void matrixRows(std::string& out) {
    namespace mm = geode::viz::modmatrix;
    countRow(out, "lfos", mm::kLfos);
    countRow(out, "envs", mm::kEnvs);
    countRow(out, "matrixRows", mm::kRows);
    countRow(out, "shapePoints", mm::kMaxPoints);
    const auto choices = [&out](const char* kind, std::initializer_list<std::array<const char*, 2>> words) {
        int i = 0;
        for (const auto& w : words) out += row(kind, i++, w[0], w[1]) + "\n";
    };
    choices("lfoKind", {{"SHAPE", "Shape"}, {"SAMPLE_HOLD", "Sample & hold"}, {"RANDOM_SMOOTH", "Smooth random"},
                        {"LORENZ", "Lorenz chaos"}, {"ROSSLER", "R\xc3\xb6ssler chaos"}});
    choices("lfoMode", {{"FREE", "Free"}, {"RETRIG", "Retrigger"}, {"ONE_SHOT", "One shot"}});
    choices("lfoFeel", {{"STRAIGHT", "Straight"}, {"TRIPLET", "Triplet"}, {"DOTTED", "Dotted"}});
    choices("lfoShape", {{"TRIANGLE", "Triangle"}, {"SINE", "Sine"}, {"SAW_DOWN", "Saw down"}, {"SAW_UP", "Saw up"},
                         {"SQUARE", "Square"}, {"EXP_DOWN", "Exponential"}});
    const mm::LfoConfig lfo{};
    const mm::EnvConfig env{};
    const auto range = [&out](const char* name, float def, mm::Range r) { rangeRow(out, name, def, r.min, r.max); };
    range("matrix.hz", lfo.hz, mm::kHzRange);
    range("matrix.beats", lfo.beats, mm::kBeatsRange);
    range("matrix.phase", lfo.phase, mm::kUnitRange);
    range("matrix.delay", lfo.delay, mm::kDelayRange);
    range("matrix.rise", lfo.rise, mm::kDelayRange);
    range("matrix.smooth", lfo.smooth, mm::kSmoothRange);
    range("matrix.attack", env.attack, mm::kStageRange);
    range("matrix.hold", env.hold, mm::kStageRange);
    range("matrix.decay", env.decay, mm::kStageRange);
    range("matrix.sustain", env.sustain, mm::kUnitRange);
    range("matrix.release", env.release, mm::kReleaseRange);
    range("matrix.curve", 0.0f, mm::kBendRange);
    range("matrix.threshold", env.threshold, mm::kThresholdRange);
    range("matrix.amount", 0.5f, mm::kAmountRange);
}

std::string build() {
    std::string out = "catalog|" + std::to_string(kTextVersion) + "\n";
    countRow(out, "waves", LfoEngine::kSlots);
    countRow(out, "envelopes", AdsrEngine::kCount);
    countRow(out, "routes", ReactionEngine::kRoutes);
    configRange(out, "lfo.rateSeconds", config::Slot::lfo_rateSeconds);
    configRange(out, "lfo.depth", config::Slot::lfo_depth);
    configRange(out, "adsr.attack", config::Slot::adsr_attack);
    configRange(out, "adsr.decay", config::Slot::adsr_decay);
    configRange(out, "adsr.sustain", config::Slot::adsr_sustain);
    configRange(out, "adsr.release", config::Slot::adsr_release);
    configRange(out, "adsr.amount", config::Slot::adsr_amount);
    configRange(out, "adsr.gateThreshold", config::Slot::adsr_gateThreshold);
    const ReactRoute route{};
    rangeRow(out, "route.amount", route.amount, reactiontext::kMinAmount, reactiontext::kMaxAmount);
    rangeRow(out, "route.attackSeconds", route.attackSeconds, 0.0f, kRouteRiseMaxSeconds);
    rangeRow(out, "route.releaseSeconds", route.releaseSeconds, 0.0f, kRouteFallMaxSeconds);
    for (int i = 0; i < kBeatChoices; ++i) {
        const int beats = static_cast<int>(kBeats[static_cast<size_t>(i)]);
        const std::string label = beats == 0 ? "Free" : std::to_string(beats) + (beats == 1 ? " beat" : " beats");
        out += "beats|" + std::to_string(i) + "|" + std::to_string(beats) + "|" + label + "\n";
    }
    for (int i = 0; i < modtargets::kTargetCount; ++i) {
        const auto t = static_cast<LfoTarget>(i);
        out += row("target", i, modtargets::name(t), targetLabel(t)) + "|" + targetControl(t) + "\n";
    }
    int at = 0;
    for (const auto& c : customize::controls()) {
        if (c.widget != customize::Widget::Piece) out += row("control", at++, c.key, customize::labelOf(c)) + "\n";
    }
    for (int i = 0; i < kSourceCount; ++i) {
        const auto s = static_cast<ModSource>(i);
        out += row("source", i, modtargets::sourceName(s), kSourceLabels[static_cast<size_t>(i)]) + "|" +
               std::to_string(static_cast<int>(modtargets::naturalPolarity(s))) + "\n";
    }
    for (int i = 0; i < kPolarityCount; ++i) {
        const auto p = static_cast<ModPolarity>(i);
        out += row("polarity", i, modtargets::polarityName(p), kPolarityLabels[static_cast<size_t>(i)]) + "\n";
    }
    for (int i = 0; i < kCurveCount; ++i) {
        const auto c = static_cast<ModCurve>(i);
        out += row("curve", i, modtargets::curveName(c), kCurveLabels[static_cast<size_t>(i)]) + "\n";
    }
    for (int i = 0; i < kWaveCount; ++i) {
        const auto w = static_cast<LfoWave>(i);
        out += row("wave", i, modtargets::waveName(w), kWaveLabels[static_cast<size_t>(i)]) + "\n";
    }
    for (int i = 0; i < kBandCount; ++i) {
        const Words& w = kBands[static_cast<size_t>(i)];
        out += row("band", i, w.name, w.label) + "\n";
    }
    for (int i = 0; i < kReactModeCount; ++i) {
        const Words& w = kModes[static_cast<size_t>(i)];
        out += row("mode", i, w.name, w.label) + "\n";
    }
    for (size_t i = 0; i < kGroups.size(); ++i) out += row("group", static_cast<int>(i), kGroups[i].name, kGroups[i].label) + "\n";
    for (int i = 0; i < kReactSourceCount; ++i) {
        const ReactSourceInfo& s = reactSourceInfo(static_cast<ReactSource>(i));
        out += row("react", i, s.name, s.label) + "|" + s.group + (s.event ? "|1\n" : "|0\n");
    }
    for (int i = 0; i < kSourceMoments; ++i) {
        const Words& w = kMoments[static_cast<size_t>(i)];
        out += row("moment", i, w.name, w.label) + "\n";
    }
    matrixRows(out);
    return out;
}

}  // namespace

float beatChoice(int index) { return index >= 0 && index < kBeatChoices ? kBeats[static_cast<size_t>(index)] : 0.0f; }

const char* bandName(EnvBand band) {
    const int i = static_cast<int>(band);
    return i >= 0 && i < kBandCount ? kBands[static_cast<size_t>(i)].name : "";
}

int targetNamed(std::string_view name) {
    return ordinalNamed(modtargets::kTargetCount, name, [](int i) { return modtargets::name(static_cast<LfoTarget>(i)); });
}

int sourceNamed(std::string_view name) {
    return ordinalNamed(kSourceCount, name, [](int i) { return modtargets::sourceName(static_cast<ModSource>(i)); });
}

int polarityNamed(std::string_view name) {
    return ordinalNamed(kPolarityCount, name, [](int i) { return modtargets::polarityName(static_cast<ModPolarity>(i)); });
}

int curveNamed(std::string_view name) {
    return ordinalNamed(kCurveCount, name, [](int i) { return modtargets::curveName(static_cast<ModCurve>(i)); });
}

int waveNamed(std::string_view name) {
    return ordinalNamed(kWaveCount, name, [](int i) { return modtargets::waveName(static_cast<LfoWave>(i)); });
}

int bandNamed(std::string_view name) {
    return ordinalNamed(kBandCount, name, [](int i) { return kBands[static_cast<size_t>(i)].name; });
}

const char* targetLabel(LfoTarget target) {
    // The style knobs read alone under Customize's own heading for them; a picker or a summary names the section too, so
    // "Flow" never reads as Flow strength or Flow curl.
    static constexpr std::array<const char*, catalogue::kStyleKnobs> kKnobLabels{
        {"Style · Pulse", "Style · Texture", "Style · Flow", "Style · Tone", "Style · Build", "Style · Space"}};
    const int i = static_cast<int>(target);
    if (i < 0 || i >= modtargets::kTargetCount) return "";
    const int slot = modtable::slotOf(i);
    if (slot != modtable::kNoSlot) {
        const ParamMeta& meta = SceneParams::meta(static_cast<ParamSlot>(slot));
        const int knob = static_cast<int>(meta.scope) - static_cast<int>(catalogue::Scope::KnobPulse);
        if (knob >= 0 && knob < catalogue::kStyleKnobs) return kKnobLabels[static_cast<size_t>(knob)];
        if (const auto* control = customize::controlOfField(SceneParams::spec(static_cast<ParamSlot>(slot)).name)) return customize::labelOf(*control);
    }
    return i < modtable::kLegacyCount ? modtable::kLegacy[static_cast<size_t>(i)].label : "";
}

const char* targetControl(LfoTarget target) {
    const int slot = modtable::slotOf(static_cast<int>(target));
    if (slot == modtable::kNoSlot) return "";
    const char* field = SceneParams::spec(static_cast<ParamSlot>(slot)).name;
    if (const auto* control = customize::controlOfField(field)) return control->key;
    // The stack's amounts and its place are all the one Palette control's.
    return std::string_view(field).rfind("palette", 0) == 0 ? "Palette" : "";
}

const std::string& text() {
    static const std::string kText = build();
    return kText;
}

}  // namespace geode::viz::modcatalog
