#include "viz/nodes/NodeGraph.hpp"

#include <algorithm>
#include <cmath>
#include <initializer_list>
#include <numbers>
#include <unordered_map>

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

struct Reader {
    Error& error;
    std::string node;

    bool fail(std::string message) {
        error = {node, std::move(message)};
        return false;
    }

    bool points(const json::Value& v, Document::Setting& out) {
        if (v.kind() != json::Value::Kind::Array) return fail("points must be a list of [x, y] pairs");
        const std::vector<json::Value>& pairs = v.array();
        if (pairs.size() < 2 || pairs.size() > static_cast<size_t>(kMaxPoints)) {
            return fail("points must hold 2 to " + std::to_string(kMaxPoints) + " pairs, not " + std::to_string(pairs.size()));
        }
        for (const json::Value& pair : pairs) {
            if (pair.kind() != json::Value::Kind::Array || pair.array().size() != 2 || !finiteNumber(pair.array()[0]) ||
                !finiteNumber(pair.array()[1])) {
                return fail("each point must be a pair of numbers, [x, y]");
            }
            const double x = pair.array()[0].number();
            const double y = pair.array()[1].number();
            if (std::fabs(x) > 1.0e6 || std::fabs(y) > 1.0e6) return fail("a point is out of range, -1000000 to 1000000");
            // As floats, which is what the curve is read in.
            if (!out.points.empty() && static_cast<float>(x) <= static_cast<float>(out.points.back().first)) {
                return fail("the points' x must rise from each to the next");
            }
            out.points.emplace_back(x, y);
        }
        return true;
    }

    bool setting(const SettingInfo& info, const json::Value& v, Document::Setting& out) {
        const std::string key = info.key;
        switch (info.kind) {
            case SettingKind::Number:
            case SettingKind::Whole:
                if (!finiteNumber(v)) return fail(key + " must be a number");
                if (v.number() < written(info.lo) || v.number() > written(info.hi)) {
                    return fail(key + " is " + json::numberText(v.number()) + ", outside " + json::numberText(written(info.lo)) + " to " +
                                json::numberText(written(info.hi)) + (*info.unit != '\0' ? std::string(" ") + info.unit : std::string()));
                }
                if (info.kind == SettingKind::Whole && v.number() != std::floor(v.number())) return fail(key + " must be a whole number");
                out.number = v.number();
                return true;
            case SettingKind::Flag:
                if (v.kind() != json::Value::Kind::Bool) return fail(key + " must be true or false");
                out.number = v.boolValue() ? 1.0 : 0.0;
                return true;
            case SettingKind::Choice: {
                const int place = v.kind() == json::Value::Kind::String ? choiceOf(info.choices, v.string()) : -1;
                if (place < 0) return fail(key + " must be one of: " + wordsOf(info.choices));
                out.number = place;
                return true;
            }
            case SettingKind::Sound:
            case SettingKind::Target:
                if (v.kind() != json::Value::Kind::String || v.string().empty()) return fail(key + " must be a name");
                if (v.string().size() > kMaxNameBytes) return fail(key + " is too long");
                out.word = v.string();
                return true;
            case SettingKind::Points:
                return points(v, out);
        }
        return fail(key + " cannot be read");
    }

    bool links(const json::Value& v, const NodeInfo& info, std::vector<std::string>& out) {
        if (v.kind() == json::Value::Kind::String) {
            out.push_back(v.string());
        } else if (v.kind() == json::Value::Kind::Array) {
            for (const json::Value& link : v.array()) {
                if (link.kind() != json::Value::Kind::String) return fail("in must name nodes by their ids");
                out.push_back(link.string());
                if (out.size() > static_cast<size_t>(kMaxInputs)) break;
            }
        } else {
            return fail("in must be a node's id or a list of ids");
        }
        const int n = static_cast<int>(out.size());
        if (n < info.minInputs || n > info.maxInputs) return fail(inputsWanted(info));
        return true;
    }

    static std::string inputsWanted(const NodeInfo& info) {
        const std::string name = info.name;
        if (info.maxInputs == 0) return name + " takes no input";
        if (info.type == NodeType::Hold) return name + " takes 2 inputs: the value, then the trigger";
        if (info.minInputs == info.maxInputs) return name + " takes 1 input";
        return name + " takes " + std::to_string(info.minInputs) + " to " + std::to_string(info.maxInputs) + " inputs";
    }

    bool readNode(const json::Value& v, Document::Node& out) {
        if (v.kind() != json::Value::Kind::Object) return fail("each of nodes must be an object");
        const json::Value* id = v.get("id");
        if (id == nullptr || id->kind() != json::Value::Kind::String || !validId(id->string())) {
            return fail("a node's id must be 1 to " + std::to_string(kMaxIdBytes) + " letters, digits, _ or -" +
                        (id != nullptr && id->kind() == json::Value::Kind::String ? ", not " + shown(id->string()) : std::string()));
        }
        node = out.id = id->string();
        const json::Value* type = v.get("type");
        if (type == nullptr || type->kind() != json::Value::Kind::String) return fail("type is missing");
        const NodeInfo* info = findNodeType(type->string());
        if (info == nullptr) return fail("there is no node type " + shown(type->string()));
        out.type = info->type;
        const json::Value* in = v.get("in");
        if (in != nullptr) {
            if (!links(*in, *info, out.in)) return false;
        } else if (info->minInputs > 0) {
            return fail(inputsWanted(*info));
        }
        if (const json::Value* pos = v.get("pos")) {
            if (pos->kind() != json::Value::Kind::Array || pos->array().size() != 2 || !finiteNumber(pos->array()[0]) ||
                !finiteNumber(pos->array()[1])) {
                return fail("pos must be a pair of numbers, [x, y]");
            }
            out.pos = {pos->array()[0].number(), pos->array()[1].number()};
        }
        for (size_t place = 0; place < info->settings.size(); ++place) {
            const SettingInfo& known = info->settings[place];
            const json::Value* given = v.get(known.key);
            if (given == nullptr) {
                if (known.kind == SettingKind::Sound || known.kind == SettingKind::Target || known.kind == SettingKind::Points) {
                    return fail(std::string(known.key) + " is missing");
                }
                continue;
            }
            Document::Setting read;
            read.place = static_cast<int>(place);
            if (!setting(known, *given, read)) return false;
            out.settings.push_back(std::move(read));
        }
        // A misspelt setting would otherwise play as its default and say nothing.
        for (const std::string& key : v.keys()) {
            const bool known = key == "id" || key == "type" || key == "in" || key == "pos" ||
                               std::any_of(info->settings.begin(), info->settings.end(), [&](const SettingInfo& s) { return key == s.key; });
            if (!known) return fail(std::string(info->name) + " has no setting " + shown(key));
        }
        return true;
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

// What a kind's settings must hold between them.
bool checkSettings(Program::Op& op, std::string& why) {
    std::array<float, kMaxSettings>& s = op.set;
    switch (op.type) {
        case NodeType::Band:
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
        default:
            break;
    }
    return why.empty();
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
        if (key != "format" && key != "version" && key != "name" && key != "nodes") return fail("there is no setting " + shown(key));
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

std::string write(const Document& document) {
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
                case SettingKind::Target: out += json::quoted(s.word); break;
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
    return out;
}

std::shared_ptr<const Program> compile(const Document& document, TargetLookup targets, Error& error) {
    error = {};
    const auto fail = [&](const std::string& node, std::string message) -> std::shared_ptr<const Program> {
        error = {node, std::move(message)};
        return nullptr;
    };
    const size_t count = document.nodes.size();
    if (count > static_cast<size_t>(kMaxNodes)) return fail("", std::to_string(count) + " nodes, over the limit of " + std::to_string(kMaxNodes));

    std::unordered_map<std::string_view, size_t> byId;
    for (size_t i = 0; i < count; ++i) {
        if (!byId.emplace(document.nodes[i].id, i).second) return fail(document.nodes[i].id, "another node has this id");
    }
    std::vector<std::vector<size_t>> reads(count);
    for (size_t i = 0; i < count; ++i) {
        const Document::Node& node = document.nodes[i];
        const NodeInfo& info = nodeInfo(node.type);
        const int n = static_cast<int>(node.in.size());
        if (n < info.minInputs || n > info.maxInputs) return fail(node.id, Reader::inputsWanted(info));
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
            if (s.place < 0 || static_cast<size_t>(s.place) >= info.settings.size()) return fail(node.id, "it holds a setting its type does not have");
            const SettingKind kind = info.settings[static_cast<size_t>(s.place)].kind;
            op.set[static_cast<size_t>(s.place)] = static_cast<float>(s.number);
            if (kind == SettingKind::Sound || kind == SettingKind::Target) word = &s.word;
            if (kind == SettingKind::Points) points = &s.points;
        }
        std::string why;
        if (!checkSettings(op, why)) return fail(node.id, why);

        switch (node.type) {
            case NodeType::Source: {
                const policy::Row* field = word != nullptr ? soundField(*word) : nullptr;
                if (field == nullptr) return fail(node.id, "there is no sound source " + shown(word != nullptr ? *word : std::string()));
                const int index = static_cast<int>(op.set[set::kSourceIndex]);
                if (index < 0 || index >= field->count) {
                    return fail(node.id, field->count == 1 ? *word + " is a single value and takes no index"
                                                           : "index is " + std::to_string(index) + ", and " + *word + " ends at " + std::to_string(field->count - 1));
                }
                op.at = static_cast<int>(field->offset / sizeof(float)) + index;
                break;
            }
            case NodeType::Curve: {
                if (points == nullptr || points->size() < 2 || points->size() > static_cast<size_t>(kMaxPoints)) return fail(node.id, "points is missing");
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
                if (program->histories == kMaxHistories) {
                    return fail(node.id, "over the limit of " + std::to_string(kMaxHistories) + " envelopes and filters");
                }
                op.at = program->histories++;
                break;
            default:
                break;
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
        if (targets != nullptr) {
            const std::optional<Target> target = targets(out.name);
            if (!target) return fail(node.id, "there is no target " + shown(out.name));
            if (target->circular && out.multiply) return fail(node.id, out.name + " goes round, so it can only be added to");
            out.target = *target;
        }
        program->outs.push_back(std::move(out));
    }
    return program;
}

Loaded load(const std::string& text, TargetLookup targets) {
    Loaded loaded;
    if (const std::optional<Document> document = parse(text, loaded.error)) loaded.program = compile(*document, targets, loaded.error);
    return loaded;
}

}  // namespace geode::viz::nodes
