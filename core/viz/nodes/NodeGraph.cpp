#include "viz/nodes/NodeGraph.hpp"

#include <algorithm>
#include <cmath>
#include <initializer_list>
#include <numbers>
#include <unordered_map>
#include <utility>

#include "sound/OutputPolicy.hpp"
#include "util/Json.hpp"

namespace geode::viz::nodes {

namespace {

namespace policy = sound::policy;

// Far over what a full graph spells, far under what would hurt.
constexpr json::Limits kJsonLimits{.maxArrayItems = 256, .maxObjectMembers = 64, .maxValues = 4096};

std::string quote(std::string_view s) { return "\"" + std::string(s) + "\""; }
// Text from the file inside a message: cut short, so a hostile file cannot make a huge one.
std::string shown(std::string_view s) { return quote(s.size() > 40 ? std::string(s.substr(0, 40)) + "..." : std::string(s)); }

std::string wordsOf(const char* choices) {
    std::string out;
    for (const char* c = choices; *c != '\0'; ++c) out += *c == '|' ? std::string(", ") : std::string(1, *c);
    return out;
}

bool validId(std::string_view id) {
    if (id.empty() || id.size() > kMaxIdBytes) return false;
    return std::all_of(id.begin(), id.end(), [](char c) {
        return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_' || c == '-';
    });
}

// The GeodeSoundFrame field of a name, null for a name with no field or the waveform, which no hop carries.
const policy::Row* soundField(std::string_view name) {
    for (const policy::Row& row : policy::kOutputs) {
        if (name == row.name) return row.params.norm == policy::Norm::Drawn ? nullptr : &row;
    }
    return nullptr;
}

bool finiteNumber(const json::Value& v) { return v.kind() == json::Value::Kind::Number && std::isfinite(v.number()); }

// A bound of the table as the page writes it: 0.05f is a hair over the 0.05 a file gives. No bound has more decimals.
double written(float bound) { return std::round(static_cast<double>(bound) * 1.0e4) / 1.0e4; }

// What is wrong with a setting's value, "" when nothing is.
std::string wrongWith(const SettingInfo& info, const Document::Setting& s) {
    const std::string key = info.key;
    switch (info.kind) {
        case SettingKind::Number:
        case SettingKind::Whole:
            if (!std::isfinite(s.number)) return key + " must be a number";
            if (s.number < written(info.lo) || s.number > written(info.hi)) {
                return key + " is " + json::numberText(s.number) + ", outside " + json::numberText(written(info.lo)) + " to " +
                       json::numberText(written(info.hi)) + (*info.unit != '\0' ? std::string(" ") + info.unit : std::string());
            }
            if (info.kind == SettingKind::Whole && s.number != std::floor(s.number)) return key + " must be a whole number";
            return {};
        case SettingKind::Flag:
            return s.number == 0.0 || s.number == 1.0 ? std::string() : key + " must be true or false";
        case SettingKind::Choice: {
            const bool known = s.number >= 0.0 && s.number < 256.0 && s.number == std::floor(s.number) &&
                               !choiceAt(info.choices, static_cast<int>(s.number)).empty();
            return known ? std::string() : key + " must be one of: " + wordsOf(info.choices);
        }
        case SettingKind::Sound:
        case SettingKind::Target:
            if (s.word.empty()) return key + " must be a name";
            return s.word.size() > kMaxNameBytes ? key + " is too long" : std::string();
        case SettingKind::Text: {
            const bool line = std::none_of(s.word.begin(), s.word.end(), [](char c) { return static_cast<unsigned char>(c) < 0x20 || c == 0x7F; });
            return !s.word.empty() && s.word.size() <= kMaxNameBytes && line
                       ? std::string()
                       : key + " must be one line of 1 to " + std::to_string(kMaxNameBytes) + " bytes";
        }
        case SettingKind::Points:
            if (s.points.size() < 2 || s.points.size() > static_cast<size_t>(kMaxPoints)) {
                return key + " must hold 2 to " + std::to_string(kMaxPoints) + " pairs, not " + std::to_string(s.points.size());
            }
            for (size_t i = 0; i < s.points.size(); ++i) {
                const auto& [x, y] = s.points[i];
                if (!(std::fabs(x) <= 1.0e6 && std::fabs(y) <= 1.0e6)) return "a point is out of range, -1000000 to 1000000";
                // As floats, which is what the curve is read in.
                if (i > 0 && static_cast<float>(x) <= static_cast<float>(s.points[i - 1].first)) return "the points' x must rise from each to the next";
            }
            return {};
    }
    return key + " cannot be read";
}

// "hold takes 2 inputs: the value, then the trigger".
std::string inputsWanted(const NodeInfo& info) {
    const std::string takes = std::string(info.name) + " takes ";
    const std::string least = std::to_string(info.minInputs);
    const std::string most = std::to_string(info.maxInputs);
    if (info.maxInputs == 0) return takes + "no input";
    if (info.minInputs == 0) return takes + "at most " + most + " input: the " + info.inputs;
    const std::string count = info.minInputs == info.maxInputs ? most : least + (info.maxInputs == 2 ? " or " : " to ") + most;
    const std::string_view second = choiceAt(info.inputs, 1);
    return takes + count + (info.maxInputs == 1 ? " input" : " inputs") +
           (second.empty() ? std::string()
                           : ": the " + std::string(choiceAt(info.inputs, 0)) + ", then the " + std::string(second) + (info.maxInputs > 2 ? "s" : ""));
}

// What is wrong with a node by itself, its id apart; "" when nothing is.
std::string wrongWith(const Document::Node& node) {
    if (static_cast<int>(node.type) >= kNodeTypeCount) return "there is no such node type";
    const NodeInfo& info = nodeInfo(node.type);
    if (node.in.size() < static_cast<size_t>(info.minInputs) || node.in.size() > static_cast<size_t>(info.maxInputs)) return inputsWanted(info);
    if (node.pos && !(std::isfinite((*node.pos)[0]) && std::isfinite((*node.pos)[1]))) return "pos must be a pair of numbers, [x, y]";
    std::array<bool, kMaxSettings> given{};
    for (const Document::Setting& s : node.settings) {
        if (s.place < 0 || static_cast<size_t>(s.place) >= info.settings.size()) return "it holds a setting its type does not have";
        const SettingInfo& known = info.settings[static_cast<size_t>(s.place)];
        if (std::exchange(given[static_cast<size_t>(s.place)], true)) return std::string(known.key) + " is given twice";
        if (std::string why = wrongWith(known, s); !why.empty()) return why;
    }
    for (size_t place = 0; place < info.settings.size(); ++place) {
        const SettingKind kind = info.settings[place].kind;
        const bool needed = kind == SettingKind::Sound || kind == SettingKind::Target || kind == SettingKind::Points;
        if (needed && !given[place]) return std::string(info.settings[place].key) + " is missing";
    }
    return {};
}

std::string wrongId(std::string_view id) {
    return "a node's id must be 1 to " + std::to_string(kMaxIdBytes) + " letters, digits, _ or -" + (id.empty() ? std::string() : ", not " + shown(id));
}

// Takes a node out of the JSON: what each part has to be. What it has to say is wrongWith's to judge.
struct Reader {
    Error& error;
    std::string node;

    bool fail(std::string message) {
        error = {node, std::move(message)};
        return false;
    }

    bool setting(const SettingInfo& info, const json::Value& v, Document::Setting& out) {
        const std::string key = info.key;
        switch (info.kind) {
            case SettingKind::Number:
            case SettingKind::Whole:
                if (v.kind() != json::Value::Kind::Number) return fail(key + " must be a number");
                out.number = v.number();
                return true;
            case SettingKind::Flag:
                if (v.kind() != json::Value::Kind::Bool) return fail(key + " must be true or false");
                out.number = v.boolValue() ? 1.0 : 0.0;
                return true;
            case SettingKind::Choice:
                out.number = v.kind() == json::Value::Kind::String ? choiceOf(info.choices, v.string()) : -1;
                return true;
            case SettingKind::Sound:
            case SettingKind::Target:
            case SettingKind::Text:
                if (v.kind() != json::Value::Kind::String) return fail(key + (info.kind == SettingKind::Text ? " must be text" : " must be a name"));
                out.word = v.string();
                return true;
            case SettingKind::Points:
                if (v.kind() != json::Value::Kind::Array) return fail("points must be a list of [x, y] pairs");
                for (const json::Value& pair : v.array()) {
                    if (pair.kind() != json::Value::Kind::Array || pair.array().size() != 2 || !finiteNumber(pair.array()[0]) ||
                        !finiteNumber(pair.array()[1])) {
                        return fail("each point must be a pair of numbers, [x, y]");
                    }
                    out.points.emplace_back(pair.array()[0].number(), pair.array()[1].number());
                }
                return true;
        }
        return fail(key + " cannot be read");
    }

    bool links(const json::Value& v, std::vector<std::string>& out) {
        if (v.kind() == json::Value::Kind::String) {
            out.push_back(v.string());
            return true;
        }
        if (v.kind() != json::Value::Kind::Array) return fail("in must be a node's id or a list of ids");
        for (const json::Value& link : v.array()) {
            if (link.kind() != json::Value::Kind::String) return fail("in must name nodes by their ids");
            out.push_back(link.string());
        }
        return true;
    }

    bool readNode(const json::Value& v, Document::Node& out) {
        if (v.kind() != json::Value::Kind::Object) return fail("each of nodes must be an object");
        const json::Value* id = v.get("id");
        if (id == nullptr || !validId(id->string())) return fail(wrongId(id != nullptr ? id->string() : std::string()));
        node = out.id = id->string();
        const json::Value* type = v.get("type");
        if (type == nullptr || type->kind() != json::Value::Kind::String) return fail("type is missing");
        const NodeInfo* info = findNodeType(type->string());
        if (info == nullptr) return fail("there is no node type " + shown(type->string()));
        out.type = info->type;
        const json::Value* in = v.get("in");
        if (in != nullptr && !links(*in, out.in)) return false;
        if (const json::Value* pos = v.get("pos")) {
            if (pos->kind() != json::Value::Kind::Array || pos->array().size() != 2 || !finiteNumber(pos->array()[0]) ||
                !finiteNumber(pos->array()[1])) {
                return fail("pos must be a pair of numbers, [x, y]");
            }
            out.pos = {pos->array()[0].number(), pos->array()[1].number()};
        }
        for (size_t place = 0; place < info->settings.size(); ++place) {
            const json::Value* given = v.get(info->settings[place].key);
            if (given == nullptr) continue;
            Document::Setting read;
            read.place = static_cast<int>(place);
            if (!setting(info->settings[place], *given, read)) return false;
            out.settings.push_back(std::move(read));
        }
        // A misspelt setting would otherwise play as its default and say nothing.
        for (const std::string& key : v.keys()) {
            const bool known = key == "id" || key == "type" || key == "in" || key == "pos" ||
                               std::any_of(info->settings.begin(), info->settings.end(), [&](const SettingInfo& s) { return key == s.key; });
            if (!known) return fail(std::string(info->name) + " has no setting " + shown(key));
        }
        std::string why = wrongWith(out);
        return why.empty() || fail(std::move(why));
    }
};

// A unit step through an oscillator of natural frequency 1 at rest, `damping` 0..1.
double stepResponse(double t, double damping) {
    if (damping > 0.9999) return 1.0 - (1.0 + t) * std::exp(-t);
    const double beta = std::sqrt(1.0 - damping * damping);
    return 1.0 - std::exp(-damping * t) * (std::cos(beta * t) + damping / beta * std::sin(beta * t));
}

// The oscillator that reaches 90% of a step after `seconds` and passes it by `overshoot` of the step.
void swingOf(float seconds, float overshoot, float& omega, float& damping) {
    double zeta = 1.0;
    if (overshoot > 0.0f) {
        const double l = std::log(static_cast<double>(overshoot));
        zeta = std::min(1.0, -l / std::sqrt(std::numbers::pi * std::numbers::pi + l * l));
    }
    // The response climbs without a turn up to its first peak, which is past 1.
    double lo = 0.0;
    double hi = zeta > 0.9999 ? 20.0 : std::numbers::pi / std::sqrt(1.0 - zeta * zeta);
    for (int i = 0; i < 60; ++i) {
        const double mid = 0.5 * (lo + hi);
        (stepResponse(mid, zeta) < 0.9 ? lo : hi) = mid;
    }
    omega = static_cast<float>(hi / std::max(static_cast<double>(seconds), 1.0e-4));
    damping = static_cast<float>(zeta);
}

// The speed that takes a spring at rest out to 1 at its furthest, whatever its damping.
float pushSpeed(float frequency, float damping) {
    const double omega = 2.0 * std::numbers::pi * static_cast<double>(frequency);
    const double zeta = static_cast<double>(damping);
    const double root = std::sqrt(std::fabs(1.0 - zeta * zeta));
    // How far a push of `omega` gets it.
    double top = std::exp(-1.0);
    if (root > 1.0e-3) top = zeta < 1.0 ? std::exp(-zeta / root * std::acos(zeta)) : std::pow(zeta + root, -zeta / root);
    return static_cast<float>(omega / top);
}

// What a kind's settings must hold between them.
bool checkSettings(Program::Op& op, std::string& why) {
    std::array<float, kMaxSettings>& s = op.set;
    switch (op.type) {
        case NodeType::Band:
        case NodeType::Bands:
            if (s[set::kBandHigh] <= s[set::kBandLow]) why = "high must be above low";
            break;
        case NodeType::Remap:
            if (s[set::kRemapFromHigh] == s[set::kRemapFromLow]) why = "fromLow and fromHigh must differ";
            break;
        case NodeType::Limit:
            if (s[set::kLimitMax] <= s[set::kLimitMin] && static_cast<LimitMode>(s[set::kLimitMode]) != LimitMode::Off) why = "max must be above min";
            break;
        case NodeType::Lag:
            op.overshoot = s[set::kLagOvershootRise] > 0.0f || s[set::kLagOvershootFall] > 0.0f;
            if (op.overshoot) {
                swingOf(s[set::kLagRise], s[set::kLagOvershootRise], op.swing[0], op.swing[1]);
                swingOf(s[set::kLagFall], s[set::kLagOvershootFall], op.swing[2], op.swing[3]);
            }
            break;
        case NodeType::Trigger: {
            float& release = s[set::kTriggerReleaseThreshold];
            if (std::isnan(release)) release = s[set::kTriggerThreshold];
            const bool falling = s[set::kTriggerOn] > 0.5f;
            if (falling ? release < s[set::kTriggerThreshold] : release > s[set::kTriggerThreshold]) {
                why = falling ? "releaseThreshold must not be below threshold on a falling trigger" : "releaseThreshold must not be above threshold";
            } else if (s[set::kTriggerSustain] > s[set::kTriggerPeak]) {
                why = "sustain must not be above peak";
            }
            break;
        }
        case NodeType::Hold: {
            float& release = s[set::kHoldReleaseThreshold];
            if (std::isnan(release)) release = s[set::kHoldThreshold];
            if (release > s[set::kHoldThreshold]) why = "releaseThreshold must not be above threshold";
            break;
        }
        case NodeType::Spring:
            if (static_cast<SpringMode>(s[set::kSpringMode]) == SpringMode::Push) op.swing[0] = pushSpeed(s[set::kSpringFrequency], s[set::kSpringDamping]);
            break;
        case NodeType::Count: {
            float& release = s[set::kCountReleaseThreshold];
            if (std::isnan(release)) release = s[set::kCountThreshold];
            if (release > s[set::kCountThreshold]) why = "releaseThreshold must not be above threshold";
            break;
        }
        case NodeType::Logic: {
            float& release = s[set::kLogicReleaseThreshold];
            if (std::isnan(release)) release = s[set::kLogicThreshold];
            const LogicOp how = static_cast<LogicOp>(s[set::kLogicOp]);
            if (release > s[set::kLogicThreshold]) {
                why = "releaseThreshold must not be above threshold";
            } else if (how == LogicOp::Not && op.inputs != 1) {
                why = "not takes 1 input";
            } else if ((how == LogicOp::Greater || how == LogicOp::Less) && op.inputs != 2) {
                why = "greater and less take 2 inputs: is the first above, or below, the second";
            }
            break;
        }
        case NodeType::Knob: {
            float& rest = s[set::kKnobDefault];
            if (std::isnan(rest)) rest = s[set::kKnobMin];
            if (s[set::kKnobMax] <= s[set::kKnobMin]) {
                why = "max must be above min";
            } else if (rest < s[set::kKnobMin] || rest > s[set::kKnobMax]) {
                why = "default must be between min and max";
            }
            break;
        }
        default:
            break;
    }
    return why.empty();
}

std::string setOf(const std::string& id, int channels) { return quote(id) + " gives " + std::to_string(channels) + (channels == 1 ? " channel" : " channels"); }

// How many channels an op gives, from its inputs' (Program::Op::wide and the rest are set too). 0 and why when they do
// not go together.
int widthOf(const Program& program, const Document::Node& node, Program::Op& op, std::string& why) {
    const auto given = [&](size_t input) { return static_cast<int>(program.ops[op.in[input]].channels); };
    const auto setting = [&](int place) { return static_cast<int>(op.set[static_cast<size_t>(place)]); };
    int widest = 1;
    size_t widestAt = 0;
    int sum = 0;
    for (size_t i = 0; i < op.inputs; ++i) {
        op.from[i] = program.ops[op.in[i]].first;
        if (given(i) > 1) op.wide = static_cast<uint8_t>(op.wide | 1u << i);
        sum += given(i);
        if (given(i) > widest) {
            widest = given(i);
            widestAt = i;
        }
    }
    switch (op.type) {
        case NodeType::Bands: return setting(set::kBandsCount);
        case NodeType::Noise: return setting(set::kNoiseCount);
        case NodeType::Combine: return 1;
        case NodeType::Spread:
            if (widest > 1) why = "spread takes one channel, and " + setOf(node.in[0], widest);
            return widest > 1 ? 0 : setting(set::kSpreadCount);
        case NodeType::Select: {
            const int first = setting(set::kSelectFirst);
            const int count = setting(set::kSelectCount);
            if (first + count <= given(0)) return count;
            why = "first " + std::to_string(first) + " and count " + std::to_string(count) + " go past the end: " + setOf(node.in[0], given(0));
            return 0;
        }
        case NodeType::Merge:
            if (sum <= kMaxChannels) return sum;
            why = "that is " + std::to_string(sum) + " channels, over the limit of " + std::to_string(kMaxChannels) + " on a wire";
            return 0;
        case NodeType::Out:
            // What its target takes is looked at once that is known (compile()).
            return widest;
        default:
            for (size_t i = 0; i < op.inputs; ++i) {
                if (given(i) == 1 || given(i) == widest) continue;
                why = "sizes must match, or be 1: " + setOf(node.in[widestAt], widest) + " and " + setOf(node.in[i], given(i));
                return 0;
            }
            return widest;
    }
}

// Where the values that `word` names lie in SoundDetail::music: "run" is all of a channel, "run[height]" one of its places by
// name, "noteLevel[3]" and "noteLevel[0..5]" by number, as an analysis network's own file has it.
bool findMusic(std::string_view word, int& at, int& width, std::string& why) {
    const size_t open = word.find('[');
    const std::string_view name = word.substr(0, open);
    const auto found = std::find_if(sound::kMusicChannels.begin(), sound::kMusicChannels.end(), [&](const sound::MusicChannel& c) { return c.name == name; });
    if (found == sound::kMusicChannels.end()) {
        why = "there is no music channel " + shown(std::string(name));
        return false;
    }
    at = found->at;
    width = found->width;
    if (open == std::string_view::npos) return true;
    const auto wrong = [&] {
        why = shown(std::string(word)) + " picks nothing: " + quote(name) + " has " +
              (found->places.empty() ? "places 0 to " + std::to_string(found->width - 1) : "the places " + wordsOf(std::string(found->places).c_str()));
        return false;
    };
    if (word.back() != ']') return wrong();
    std::string_view pick = word.substr(open + 1, word.size() - open - 2);
    const auto number = [](std::string_view digits) {
        if (digits.empty() || digits.size() > 3) return -1;
        int n = 0;
        for (const char c : digits) {
            if (c < '0' || c > '9') return -1;
            n = 10 * n + (c - '0');
        }
        return n;
    };
    const size_t dots = pick.find("..");
    int first = number(pick.substr(0, dots));
    int last = dots == std::string_view::npos ? first : number(pick.substr(dots + 2));
    if (first < 0 && dots == std::string_view::npos && !found->places.empty()) first = last = choiceOf(std::string(found->places).c_str(), pick);
    if (first < 0 || last < first || last >= found->width) return wrong();
    at += first;
    width = last - first + 1;
    return true;
}

// How many states a kind keeps.
int statesOf(const Program::Op& op) {
    switch (op.type) {
        case NodeType::Source: return op.at >= kDrumsSource ? 1 : 0;
        case NodeType::Noise:
        case NodeType::Knob: return 1;
        case NodeType::Band:
        case NodeType::Bands:
        case NodeType::Range:
        case NodeType::Lag:
        case NodeType::Envelope:
        case NodeType::Trigger:
        case NodeType::Slope:
        case NodeType::Hold:
        case NodeType::Spring:
        case NodeType::Area:
        case NodeType::Count:
        case NodeType::Wave:
        case NodeType::Logic: return op.channels;
        default: return 0;
    }
}

// How many hops a kind has to remember, 0 for one that remembers none.
int ringOf(const Program::Op& op) {
    // At the shortest hop. One more for the hop itself, one for what rounds up.
    const auto hops = [](double seconds) { return static_cast<int>(std::ceil(seconds * kHopsPerSecond)) + 2; };
    switch (op.type) {
        case NodeType::Envelope:
            return static_cast<int>(op.set[set::kEnvelopeMethod]) == 0 ? std::min(hops(static_cast<double>(op.set[set::kEnvelopeWidth])), kHopsPerSecond) : 0;
        case NodeType::Filter: return std::min(hops(static_cast<double>(op.set[set::kFilterWidth])), kHopsPerSecond);
        case NodeType::Delay: return std::min(hops(static_cast<double>(op.set[set::kDelayTime])), 2 * kHopsPerSecond);
        case NodeType::Echo: return std::min(hops(static_cast<double>(op.set[set::kEchoTime])), 2 * kHopsPerSecond);
        case NodeType::Spread: return std::min(hops(static_cast<double>(op.set[set::kSpreadDelay]) * (op.channels - 1)), 2 * kHopsPerSecond);
        default: return 0;
    }
}

// Whether a node's value comes from its inputs of this moment alone: no sound, no time, nothing remembered.
bool stands(const Program::Op& op) {
    switch (op.type) {
        case NodeType::Constant:
        case NodeType::Knob:
        case NodeType::Math:
        case NodeType::Remap:
        case NodeType::Function:
        case NodeType::Curve:
        case NodeType::Limit:
        case NodeType::Switch:
        case NodeType::Blend:
        case NodeType::Merge:
        case NodeType::Select:
        case NodeType::Combine:
        case NodeType::Out: return true;
        // With one threshold it is on above it and off at it, whatever was before.
        case NodeType::Logic: {
            const LogicOp how = static_cast<LogicOp>(op.set[set::kLogicOp]);
            return how == LogicOp::Greater || how == LogicOp::Less || op.set[set::kLogicReleaseThreshold] == op.set[set::kLogicThreshold];
        }
        default: return false;
    }
}

}  // namespace

std::optional<Document> parse(const std::string& text, Error& error) {
    error = {};
    Reader reader{error, {}};
    const auto fail = [&](std::string message) -> std::optional<Document> {
        reader.node.clear();
        reader.fail(std::move(message));
        return std::nullopt;
    };
    if (text.size() > kMaxTextBytes) return fail("the file is over " + std::to_string(kMaxTextBytes / 1024) + " KB");
    const std::optional<json::Value> root = json::parseStandard(text, kJsonLimits);
    if (!root || root->kind() != json::Value::Kind::Object) return fail("the file is not a JSON object");
    if (root->optString("format") != kFormatName) return fail("format must be " + quote(kFormatName));
    const json::Value* version = root->get("version");
    if (version == nullptr || !version->integral() || version->integer() < 1) return fail("version must be a whole number from 1");
    if (version->integer() > kFormatVersion) {
        return fail("version " + std::to_string(version->integer()) + " is newer than this app reads (" + std::to_string(kFormatVersion) + ")");
    }
    for (const std::string& key : root->keys()) {
        // A style's links file names its particles too: viz/sparks/SparkStreams reads those.
        if (key != "format" && key != "version" && key != "name" && key != "nodes" && key != "particles") return fail("there is no setting " + shown(key));
    }
    Document document;
    if (const json::Value* name = root->get("name")) {
        if (name->kind() != json::Value::Kind::String || name->string().size() > kMaxNameBytes) {
            return fail("name must be text of at most " + std::to_string(kMaxNameBytes) + " bytes");
        }
        document.name = name->string();
    }
    const json::Value* nodes = root->get("nodes");
    if (nodes == nullptr || nodes->kind() != json::Value::Kind::Array) return fail("nodes must be a list");
    if (nodes->array().size() > static_cast<size_t>(kMaxNodes)) {
        return fail(std::to_string(nodes->array().size()) + " nodes, over the limit of " + std::to_string(kMaxNodes));
    }
    for (const json::Value& v : nodes->array()) {
        Document::Node node;
        reader.node.clear();
        if (!reader.readNode(v, node)) return std::nullopt;
        document.nodes.push_back(std::move(node));
    }
    return document;
}

bool check(const Document& document, Error& error) {
    error = {};
    const auto fail = [&](const std::string& node, std::string message) {
        error = {node, std::move(message)};
        return false;
    };
    if (document.name.size() > kMaxNameBytes) return fail("", "name must be text of at most " + std::to_string(kMaxNameBytes) + " bytes");
    if (document.nodes.size() > static_cast<size_t>(kMaxNodes)) {
        return fail("", std::to_string(document.nodes.size()) + " nodes, over the limit of " + std::to_string(kMaxNodes));
    }
    for (const Document::Node& node : document.nodes) {
        if (!validId(node.id)) return fail("", wrongId(node.id));
        if (std::string why = wrongWith(node); !why.empty()) return fail(node.id, std::move(why));
    }
    return true;
}

std::string write(const Document& document) {
    if (Error error; !check(document, error)) return {};
    std::string out = "{\n  \"format\": " + quote(kFormatName) + ",\n  \"version\": " + std::to_string(kFormatVersion);
    if (!document.name.empty()) out += ",\n  \"name\": " + json::quoted(document.name);
    out += ",\n  \"nodes\": [";
    const char* comma = "\n    {";
    for (const Document::Node& node : document.nodes) {
        const NodeInfo& info = nodeInfo(node.type);
        out += comma;
        comma = ",\n    {";
        out += "\"id\": " + json::quoted(node.id) + ", \"type\": " + quote(info.name);
        if (node.in.size() == 1) {
            out += ", \"in\": " + json::quoted(node.in[0]);
        } else if (!node.in.empty()) {
            out += ", \"in\": [";
            for (size_t i = 0; i < node.in.size(); ++i) out += (i > 0 ? ", " : "") + json::quoted(node.in[i]);
            out += "]";
        }
        for (const Document::Setting& s : node.settings) {
            const SettingInfo& known = info.settings[static_cast<size_t>(s.place)];
            out += ", " + quote(known.key) + ": ";
            switch (known.kind) {
                case SettingKind::Number:
                case SettingKind::Whole: out += json::numberText(s.number); break;
                case SettingKind::Flag: out += s.number > 0.5 ? "true" : "false"; break;
                case SettingKind::Choice: out += quote(choiceAt(known.choices, static_cast<int>(s.number))); break;
                case SettingKind::Sound:
                case SettingKind::Target:
                case SettingKind::Text: out += json::quoted(s.word); break;
                case SettingKind::Points:
                    out += "[";
                    for (size_t i = 0; i < s.points.size(); ++i) {
                        out += std::string(i > 0 ? ", " : "") + "[" + json::numberText(s.points[i].first) + ", " + json::numberText(s.points[i].second) + "]";
                    }
                    out += "]";
                    break;
            }
        }
        if (node.pos) out += ", \"pos\": [" + json::numberText((*node.pos)[0]) + ", " + json::numberText((*node.pos)[1]) + "]";
        out += "}";
    }
    out += document.nodes.empty() ? "]\n}\n" : "\n  ]\n}\n";
    return out.size() <= kMaxTextBytes ? out : std::string();
}

std::shared_ptr<const Program> compile(const Document& document, const TargetLookup& targets, Error& error) {
    if (!check(document, error)) return nullptr;
    const auto fail = [&](const std::string& node, std::string message) -> std::shared_ptr<const Program> {
        error = {node, std::move(message)};
        return nullptr;
    };
    const size_t count = document.nodes.size();

    std::unordered_map<std::string_view, size_t> byId;
    for (size_t i = 0; i < count; ++i) {
        if (!byId.emplace(document.nodes[i].id, i).second) return fail(document.nodes[i].id, "another node has this id");
    }
    std::vector<std::vector<size_t>> reads(count);
    for (size_t i = 0; i < count; ++i) {
        const Document::Node& node = document.nodes[i];
        for (const std::string& link : node.in) {
            const auto found = byId.find(link);
            if (found == byId.end()) return fail(node.id, "in names " + shown(link) + ", and there is no such node");
            if (document.nodes[found->second].type == NodeType::Out) return fail(node.id, "in names " + shown(link) + ", an out, which feeds no node");
            reads[i].push_back(found->second);
        }
    }

    // Each node once everything it reads is placed, the file's order kept otherwise.
    std::vector<size_t> order;
    std::vector<int> placeOf(count, -1);
    for (bool moved = true; moved && order.size() < count;) {
        moved = false;
        for (size_t i = 0; i < count; ++i) {
            if (placeOf[i] >= 0) continue;
            if (!std::all_of(reads[i].begin(), reads[i].end(), [&](size_t r) { return placeOf[r] >= 0; })) continue;
            placeOf[i] = static_cast<int>(order.size());
            order.push_back(i);
            moved = true;
        }
    }
    if (order.size() < count) {
        // Every node left reads one that is left: following those links always ends in the loop itself.
        size_t at = static_cast<size_t>(std::find(placeOf.begin(), placeOf.end(), -1) - placeOf.begin());
        const auto back = [&](size_t i) { return *std::find_if(reads[i].begin(), reads[i].end(), [&](size_t r) { return placeOf[r] < 0; }); };
        for (size_t i = 0; i < count; ++i) at = back(at);
        std::string loop = document.nodes[at].id;
        for (size_t i = back(at); i != at; i = back(i)) loop = document.nodes[i].id + " -> " + loop;
        return fail(document.nodes[at].id, "the links run in a loop: " + document.nodes[at].id + " -> " + loop);
    }

    auto program = std::make_shared<Program>();
    program->name = document.name;
    program->ops.reserve(count);
    program->ids.reserve(count);
    int histories = 0;
    int delays = 0;
    for (const size_t from : order) {
        const Document::Node& node = document.nodes[from];
        const NodeInfo& info = nodeInfo(node.type);
        Program::Op op;
        op.type = node.type;
        op.inputs = static_cast<uint8_t>(reads[from].size());
        for (size_t i = 0; i < reads[from].size(); ++i) op.in[i] = static_cast<uint8_t>(placeOf[reads[from][i]]);
        for (size_t i = 0; i < info.settings.size(); ++i) op.set[i] = info.settings[i].fallback;
        const std::string* word = nullptr;
        const std::vector<std::pair<double, double>>* points = nullptr;
        for (const Document::Setting& s : node.settings) {
            const SettingKind kind = info.settings[static_cast<size_t>(s.place)].kind;
            op.set[static_cast<size_t>(s.place)] = static_cast<float>(s.number);
            if (kind == SettingKind::Sound || kind == SettingKind::Text) word = &s.word;
            if (kind == SettingKind::Points) points = &s.points;
        }
        std::string why;
        if (!checkSettings(op, why)) return fail(node.id, why);
        const int width = widthOf(*program, node, op, why);
        if (width == 0) return fail(node.id, why);
        op.channels = static_cast<uint16_t>(width);

        switch (node.type) {
            case NodeType::Band:
            case NodeType::Bands:
                program->needs |= sound::kDetailPoints;
                if (static_cast<BandPart>(op.set[set::kBandPart]) != BandPart::All) program->needs |= sound::kDetailSplit;
                if (static_cast<BandDetect>(op.set[set::kBandDetect]) == BandDetect::Pan) program->needs |= sound::kDetailPan;
                if (node.type == NodeType::Bands) {
                    // Even steps of pitch from low to high.
                    const float low = op.set[set::kBandLow];
                    const float high = op.set[set::kBandHigh];
                    op.at = static_cast<int>(program->edges.size());
                    for (int i = 0; i < width; ++i) {
                        program->edges.push_back(static_cast<float>(static_cast<double>(low) * std::pow(static_cast<double>(high) / static_cast<double>(low), static_cast<double>(i) / width)));
                    }
                    program->edges.push_back(high);
                }
                break;
            case NodeType::Source: {
                const int index = static_cast<int>(op.set[set::kSourceIndex]);
                const bool all = op.set[set::kSourceAll] > 0.5f;
                if (*word == "drums" || *word == "notes") {
                    if (index != 0 || all) return fail(node.id, *word + " is a single value and takes no " + (all ? "all" : "index"));
                    op.at = *word == "drums" ? kDrumsSource : kNotesSource;
                    program->needs |= sound::kDetailPoints | sound::kDetailSplit;
                    break;
                }
                const policy::Row* field = soundField(*word);
                if (field == nullptr) return fail(node.id, "there is no sound source " + shown(*word));
                if (all) {
                    if (field->count == 1) return fail(node.id, *word + " is a single value and takes no all");
                    if (index != 0) return fail(node.id, "index picks one value and all takes every one: give one of them");
                    op.channels = static_cast<uint16_t>(field->count);
                }
                if (index < 0 || index >= field->count) {
                    return fail(node.id, field->count == 1 ? *word + " is a single value and takes no index"
                                                           : "index is " + std::to_string(index) + ", and " + *word + " ends at " + std::to_string(field->count - 1));
                }
                op.at = static_cast<int>(field->offset / sizeof(float)) + index;
                break;
            }
            case NodeType::Channel: {
                int width = 0;
                if (!findMusic(*word, op.at, width, why)) return fail(node.id, why);
                op.channels = static_cast<uint16_t>(width);
                program->needs |= sound::kDetailPoints | sound::kDetailMusic;
                break;
            }
            case NodeType::Curve: {
                Program::Curve curve;
                curve.count = static_cast<int>(points->size());
                for (size_t i = 0; i < points->size(); ++i) {
                    curve.x[i] = static_cast<float>((*points)[i].first);
                    curve.y[i] = static_cast<float>((*points)[i].second);
                }
                op.at = static_cast<int>(program->curves.size());
                program->curves.push_back(curve);
                break;
            }
            case NodeType::Envelope:
            case NodeType::Filter:
                if (histories++ == kMaxHistories) return fail(node.id, "over the limit of " + std::to_string(kMaxHistories) + " envelopes and filters");
                break;
            case NodeType::Delay:
            case NodeType::Echo:
                if (delays++ == kMaxDelays) return fail(node.id, "over the limit of " + std::to_string(kMaxDelays) + " delays and echoes");
                break;
            case NodeType::Spread:
                if (op.set[set::kSpreadDelay] * static_cast<float>(width - 1) > kMaxSpreadSeconds * 1.0001f) {
                    return fail(node.id, "its last channel would be over the limit of " + json::numberText(static_cast<double>(kMaxSpreadSeconds)) + " s late");
                }
                break;
            case NodeType::Knob:
                if (program->knobs.size() == static_cast<size_t>(kMaxKnobs)) return fail(node.id, "over the limit of " + std::to_string(kMaxKnobs) + " knobs");
                // A knob reads nothing, so they come here in the file's order.
                op.at = static_cast<int>(program->knobs.size());
                program->knobs.push_back({node.id, word != nullptr ? *word : node.id, op.set[set::kKnobMin], op.set[set::kKnobMax], op.set[set::kKnobDefault]});
                break;
            default:
                break;
        }
        op.first = static_cast<uint16_t>(program->channels);
        program->channels += op.channels;
        if (program->channels > kMaxGraphChannels) return fail(node.id, "over the limit of " + std::to_string(kMaxGraphChannels) + " channels in all the nodes together");
        op.state = static_cast<uint16_t>(program->states);
        program->states += statesOf(op);
        if (op.type == NodeType::Lag || op.type == NodeType::Spring) op.pace = static_cast<uint16_t>(program->paces++);
        if (const int ring = ringOf(op); ring > 0) {
            op.ring = static_cast<uint16_t>(ring);
            op.at = program->history;
            // A spread's channels read one ring; a filter's weights follow its rings.
            program->history += ring * (op.type == NodeType::Spread ? 1 : op.type == NodeType::Filter ? op.channels + 1 : op.channels);
            if (program->history > kMaxHistory) {
                return fail(node.id, "the graph remembers too much, over the limit of " + std::to_string(kMaxHistory * sizeof(float) / 1024) +
                                         " KB: use fewer channels or shorter times");
            }
        }
        program->ops.push_back(op);
        program->ids.push_back(node.id);
    }

    for (size_t i = 0; i < count; ++i) {
        const Document::Node& node = document.nodes[i];
        if (node.type != NodeType::Out) continue;
        if (program->outs.size() == static_cast<size_t>(kMaxOuts)) return fail(node.id, "over the limit of " + std::to_string(kMaxOuts) + " outs");
        const Program::Op& op = program->ops[static_cast<size_t>(placeOf[i])];
        Program::Out out;
        out.op = placeOf[i];
        for (const Document::Setting& s : node.settings) {
            if (s.place == set::kOutTarget) out.name = s.word;
        }
        out.amount = op.set[set::kOutAmount];
        out.multiply = op.set[set::kOutMode] > 0.5f;
        out.steady = static_cast<OutLevel>(op.set[set::kOutLevel]) == OutLevel::Steady;
        program->steady = program->steady || out.steady;
        if (targets) {
            const std::optional<Target> target = targets(out.name);
            if (!target) return fail(node.id, "there is no target " + shown(out.name));
            if (target->circular && out.multiply) return fail(node.id, out.name + " goes round, so it can only be added to");
            out.target = *target;
        }
        if (op.channels > out.target.width) {
            const int least = std::max(out.target.width, 1);
            return fail(node.id, least == 1 ? "out takes one channel, and " + setOf(node.in[0], op.channels) + ": put a combine or a select before it"
                                            : out.name + " takes " + std::to_string(least) + " channels, and " + setOf(node.in[0], op.channels));
        }
        program->outs.push_back(std::move(out));
    }
    if (!program->steady) return program;

    // Down the links: the first node above each that moves by itself, -1 for none.
    std::vector<int> moving(count, -1);
    for (size_t i = 0; i < count; ++i) {
        const Program::Op& op = program->ops[i];
        if (!stands(op)) moving[i] = static_cast<int>(i);
        for (size_t k = 0; k < op.inputs && moving[i] < 0; ++k) moving[i] = moving[op.in[k]];
    }
    for (const Program::Out& out : program->outs) {
        const int at = moving[static_cast<size_t>(out.op)];
        if (!out.steady || at < 0) continue;
        const Program::Op& by = program->ops[static_cast<size_t>(at)];
        return fail(program->ids[static_cast<size_t>(out.op)], "a steady out takes only knobs, constants and maths that remembers nothing, and " +
                                                                   quote(program->ids[static_cast<size_t>(at)]) + " (" + nodeInfo(by.type).name +
                                                                   (by.type == NodeType::Logic ? " with two thresholds" : "") + ") feeds it");
    }
    // And up them: who reads each. A node nothing reads is stepped by the hops, as in any graph.
    std::vector<bool> read(count, false);
    std::vector<bool> byHops(count, false);
    for (const Program::Out& out : program->outs) program->ops[static_cast<size_t>(out.op)].steady = out.steady;
    for (size_t i = count; i-- > 0;) {
        Program::Op& op = program->ops[i];
        op.heard = op.type == NodeType::Out ? !op.steady : byHops[i] || !read[i];
        for (size_t k = 0; k < op.inputs; ++k) {
            const size_t in = op.in[k];
            read[in] = true;
            byHops[in] = byHops[in] || op.heard;
            program->ops[in].steady = program->ops[in].steady || op.steady;
        }
    }
    return program;
    return program;
}

Loaded load(const std::string& text, const TargetLookup& targets) {
    Loaded loaded;
    if (const std::optional<Document> document = parse(text, loaded.error)) loaded.program = compile(*document, targets, loaded.error);
    return loaded;
}

}  // namespace geode::viz::nodes
