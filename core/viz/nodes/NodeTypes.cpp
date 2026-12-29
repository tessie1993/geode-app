#include "viz/nodes/NodeTypes.hpp"

#include <array>

namespace geode::viz::nodes {

namespace {

constexpr float kBig = 1.0e6f;
constexpr float kLongSeconds = 60.0f;

constexpr SettingInfo number(const char* key, float fallback, float lo, float hi, const char* unit = "") {
    return {key, SettingKind::Number, fallback, lo, hi, "", unit};
}
constexpr SettingInfo choice(const char* key, const char* choices, float fallback = 0.0f) {
    return {key, SettingKind::Choice, fallback, 0.0f, 0.0f, choices, ""};
}
constexpr SettingInfo flag(const char* key, bool fallback) {
    return {key, SettingKind::Flag, fallback ? 1.0f : 0.0f, 0.0f, 1.0f, "", ""};
}
constexpr SettingInfo whole(const char* key, float fallback, float lo, float hi) { return {key, SettingKind::Whole, fallback, lo, hi, "", ""}; }
constexpr SettingInfo named(const char* key, SettingKind kind) { return {key, kind, kUnset, 0.0f, 0.0f, "", ""}; }

constexpr std::array kSource{
    named("source", SettingKind::Sound),
    whole("index", 0.0f, 0.0f, 63.0f),
    flag("all", false),
};
constexpr std::array kBand{
    number("low", 20.0f, 20.0f, 20000.0f, "Hz"),
    number("high", 20000.0f, 20.0f, 20000.0f, "Hz"),
    choice("detect", "peak|rms|pan"),
    choice("level", "relative|absolute"),
    choice("part", "all|drums|notes"),
};
constexpr std::array kBands{kBand[0], kBand[1], kBand[2], kBand[3], kBand[4], whole("count", 16.0f, 1.0f, kMaxChannels)};
constexpr std::array kChannel{named("channel", SettingKind::Sound)};
constexpr std::array kConstant{number("value", 0.0f, -kBig, kBig)};
constexpr std::array kMath{
    choice("op", "add|subtract|multiply|divide|min|max|average"),
    number("preAdd", 0.0f, -kBig, kBig),
    number("multiply", 1.0f, -kBig, kBig),
    number("postAdd", 0.0f, -kBig, kBig),
};
constexpr std::array kRemap{
    number("fromLow", 0.0f, -kBig, kBig), number("fromHigh", 1.0f, -kBig, kBig),
    number("toLow", 0.0f, -kBig, kBig),   number("toHigh", 1.0f, -kBig, kBig),
    flag("clamp", false),
};
constexpr std::array kRange{number("memory", 10.0f, 0.1f, 300.0f, "s"), number("least", 0.1f, 0.0001f, kBig), choice("from", "lowest|zero")};
constexpr std::array kFunction{
    choice("function", "abs|pow|sqrt|log|sin"),
    number("exponent", 2.0f, -8.0f, 8.0f),
    number("base", 10.0f, 1.1f, 1000.0f),
};
constexpr std::array kCurve{named("points", SettingKind::Points), choice("shape", "linear|smooth|hold")};
constexpr std::array kLag{
    number("rise", 0.1f, 0.0f, kLongSeconds, "s"),
    number("fall", 0.1f, 0.0f, kLongSeconds, "s"),
    number("overshootRise", 0.0f, 0.0f, 0.8f),
    number("overshootFall", 0.0f, 0.0f, 0.8f),
    number("maxRise", 0.0f, 0.0f, kBig),
    number("maxFall", 0.0f, 0.0f, kBig),
};
constexpr std::array kEnvelope{
    choice("detect", "peak|power"),
    choice("method", "window|decay"),
    number("width", 0.1f, 0.0f, 1.0f, "s"),
};
constexpr std::array kTrigger{
    choice("on", "rising|falling"),
    number("threshold", 0.0f, -kBig, kBig),
    number("releaseThreshold", kUnset, -kBig, kBig),
    number("retriggerDelay", 0.0f, 0.0f, kLongSeconds, "s"),
    number("minLength", 0.0f, 0.0f, kLongSeconds, "s"),
    number("delay", 0.0f, 0.0f, kLongSeconds, "s"),
    number("attack", 0.0f, 0.0f, kLongSeconds, "s"),
    number("peak", 1.0f, 0.0f, 100.0f),
    number("peakLength", 0.0f, 0.0f, kLongSeconds, "s"),
    number("decay", 0.2f, 0.0f, kLongSeconds, "s"),
    number("sustain", 0.0f, 0.0f, 100.0f),
    number("release", 0.2f, 0.0f, kLongSeconds, "s"),
    flag("complete", true),
};
constexpr std::array kFilter{
    choice("shape", "gaussian|box"),
    number("width", 0.2f, 0.0f, 1.0f, "s"),
    number("effect", 1.0f, 0.0f, 1.0f),
};
constexpr std::array kLimit{
    choice("mode", "off|clamp|loop|zigzag", static_cast<float>(LimitMode::Clamp)),
    number("min", 0.0f, -kBig, kBig),
    number("max", 1.0f, -kBig, kBig),
    number("step", 0.0f, 0.0f, kBig),
    number("offset", 0.0f, -kBig, kBig),
    choice("rounding", "floor|round|ceil", static_cast<float>(Rounding::Round)),
};
constexpr std::array kHold{number("threshold", 0.0f, -kBig, kBig), number("releaseThreshold", kUnset, -kBig, kBig)};
constexpr std::array kSpring{number("frequency", 2.0f, 0.05f, 20.0f, "Hz"), number("damping", 0.3f, 0.01f, 4.0f), choice("mode", "follow|push")};
constexpr std::array kNoise{
    choice("shape", "smooth|step"),
    number("period", 1.0f, 0.02f, 600.0f, "s"),
    whole("seed", 0.0f, 0.0f, 65535.0f),
    number("amplitude", 1.0f, 0.0f, kBig),
    whole("count", 1.0f, 1.0f, kMaxChannels),
};
constexpr std::array kArea{number("speed", 1.0f, -kBig, kBig), number("wrap", 0.0f, 0.0f, kBig)};
constexpr std::array kCount{
    number("threshold", 0.0f, -kBig, kBig),
    number("releaseThreshold", kUnset, -kBig, kBig),
    number("step", 1.0f, -kBig, kBig),
    number("wrap", 0.0f, 0.0f, kBig),
};
constexpr std::array kDelay{number("time", 0.25f, 0.0f, 2.0f, "s")};
constexpr std::array kEcho{number("time", 0.25f, 0.02f, 2.0f, "s"), number("feedback", 0.5f, 0.0f, 0.9f)};
constexpr std::array kWave{
    choice("shape", "sine|triangle|ramp|square|pulse"),
    choice("timing", "seconds|beats"),
    number("frequency", 1.0f, 0.001f, 20.0f, "Hz"),
    number("beats", 1.0f, 0.25f, 256.0f),
    number("phase", 0.0f, 0.0f, 1.0f),
    number("width", 0.5f, 0.0f, 1.0f),
};
constexpr std::array kLogic{
    choice("op", "and|or|xor|not|greater|less"),
    number("threshold", 0.5f, -kBig, kBig),
    number("releaseThreshold", kUnset, -kBig, kBig),
};
constexpr std::array kSpread{whole("count", 8.0f, 1.0f, kMaxChannels), number("delay", 0.05f, 0.0f, 2.0f, "s")};
constexpr std::array kSelect{whole("first", 0.0f, 0.0f, kMaxChannels - 1), whole("count", 1.0f, 1.0f, kMaxChannels)};
constexpr std::array kCombine{choice("op", "max|min|average|sum|length")};
constexpr std::array kKnob{
    SettingInfo{"label", SettingKind::Text, 0.0f, 0.0f, 0.0f, "", ""},
    number("min", 0.0f, -kBig, kBig),
    number("max", 1.0f, -kBig, kBig),
    number("default", kUnset, -kBig, kBig),
};
constexpr std::array kOut{
    named("target", SettingKind::Target),
    number("amount", 1.0f, -2.0f, 2.0f),
    choice("mode", "add|multiply"),
    choice("level", "sound|steady"),
};

constexpr std::array<NodeInfo, kNodeTypeCount> kNodeTypes{{
    {NodeType::Source, "source", 0, 0, "", kSource},
    {NodeType::Band, "band", 0, 0, "", kBand},
    {NodeType::Bands, "bands", 0, 0, "", kBands},
    {NodeType::Channel, "channel", 0, 0, "", kChannel},
    {NodeType::Constant, "constant", 0, 0, "", kConstant},
    {NodeType::Math, "math", 1, kMaxInputs, "value", kMath},
    {NodeType::Remap, "remap", 1, 1, "value", kRemap},
    {NodeType::Range, "range", 1, 1, "value", kRange},
    {NodeType::Function, "function", 1, 1, "value", kFunction},
    {NodeType::Curve, "curve", 1, 1, "value", kCurve},
    {NodeType::Lag, "lag", 1, 1, "value", kLag},
    {NodeType::Envelope, "envelope", 1, 1, "value", kEnvelope},
    {NodeType::Trigger, "trigger", 1, 1, "value", kTrigger},
    {NodeType::Slope, "slope", 1, 1, "value", {}},
    {NodeType::Filter, "filter", 1, 1, "value", kFilter},
    {NodeType::Limit, "limit", 1, 1, "value", kLimit},
    {NodeType::Hold, "hold", 2, 2, "value|trigger", kHold},
    {NodeType::Spring, "spring", 1, 1, "value", kSpring},
    {NodeType::Noise, "noise", 0, 0, "", kNoise},
    {NodeType::Area, "area", 1, 2, "value|reset", kArea},
    {NodeType::Count, "count", 1, 2, "trigger|reset", kCount},
    {NodeType::Delay, "delay", 1, 1, "value", kDelay},
    {NodeType::Echo, "echo", 1, 1, "value", kEcho},
    {NodeType::Wave, "wave", 0, 1, "reset", kWave},
    {NodeType::Switch, "switch", 3, kMaxInputs, "index|value", {}},
    {NodeType::Blend, "blend", 3, kMaxInputs, "index|value", {}},
    {NodeType::Logic, "logic", 1, kMaxInputs, "value", kLogic},
    {NodeType::Spread, "spread", 1, 1, "value", kSpread},
    {NodeType::Merge, "merge", 1, kMaxInputs, "set", {}},
    {NodeType::Select, "select", 1, 1, "set", kSelect},
    {NodeType::Combine, "combine", 1, 1, "set", kCombine},
    {NodeType::Knob, "knob", 0, 0, "", kKnob},
    {NodeType::Out, "out", 1, 1, "value", kOut},
}};

constexpr bool tableIsWhole() {
    for (size_t i = 0; i < kNodeTypes.size(); ++i) {
        if (static_cast<size_t>(kNodeTypes[i].type) != i || kNodeTypes[i].settings.size() > kMaxSettings) return false;
    }
    return true;
}
static_assert(tableIsWhole(), "kNodeTypes follows NodeType's order, no kind over kMaxSettings");
static_assert(kTrigger.size() == set::kTriggerComplete + 1 && kLimit.size() == set::kLimitRounding + 1 &&
                  kLag.size() == set::kLagMaxFall + 1 && kOut.size() == set::kOutLevel + 1 && kNoise.size() == set::kNoiseCount + 1 &&
                  kSpring.size() == set::kSpringMode + 1 && kArea.size() == set::kAreaWrap + 1 && kCount.size() == set::kCountWrap + 1 &&
                  kEcho.size() == set::kEchoFeedback + 1 && kWave.size() == set::kWaveWidth + 1 &&
                  kLogic.size() == set::kLogicReleaseThreshold + 1 && kKnob.size() == set::kKnobDefault + 1 &&
                  kSource.size() == set::kSourceAll + 1 && kBands.size() == set::kBandsCount + 1 && kSpread.size() == set::kSpreadDelay + 1 &&
                  kSelect.size() == set::kSelectCount + 1 && kRange.size() == set::kRangeFrom + 1,
              "the set:: places follow the rows");

}  // namespace

std::span<const NodeInfo> nodeTypes() { return kNodeTypes; }
const NodeInfo& nodeInfo(NodeType type) { return kNodeTypes[static_cast<size_t>(type)]; }

const NodeInfo* findNodeType(std::string_view name) {
    for (const NodeInfo& info : kNodeTypes) {
        if (name == info.name) return &info;
    }
    return nullptr;
}

int choiceOf(const char* choices, std::string_view word) {
    if (word.empty()) return -1;
    for (int place = 0;; ++place) {
        const std::string_view at = choiceAt(choices, place);
        if (at.empty()) return -1;
        if (at == word) return place;
    }
}

std::string_view choiceAt(const char* choices, int place) {
    std::string_view rest = choices;
    for (; place > 0; --place) {
        const size_t bar = rest.find('|');
        if (bar == std::string_view::npos) return {};
        rest.remove_prefix(bar + 1);
    }
    return rest.substr(0, rest.find('|'));
}

}  // namespace geode::viz::nodes
