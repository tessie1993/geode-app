#include "sound/network/Plan.hpp"

#include <algorithm>
#include <bit>
#include <cmath>
#include <cstdio>
#include <optional>
#include <string_view>
#include <unordered_map>

#include "sound/network/Builtins.hpp"

namespace geode::sound::net {

namespace {

// Text from the file inside a message: cut short, so a hostile file cannot make a huge one.
std::string shown(std::string_view s) { return "\"" + std::string(s.substr(0, 40)) + (s.size() > 40 ? "...\"" : "\""); }

std::string text(double v) {
    char buffer[32];
    std::snprintf(buffer, sizeof buffer, "%.7g", v);
    return buffer;
}

std::string listed(std::string_view words) {
    std::string out;
    for (const char c : words) out += c == '|' ? std::string(", ") : std::string(1, c);
    return out;
}

bool validId(std::string_view id) {
    if (id.empty() || id.size() > kMaxIdBytes) return false;
    return std::all_of(id.begin(), id.end(), [](char c) {
        return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_' || c == '-';
    });
}

std::string wrongId(const char* what, std::string_view id) {
    return std::string(what) + " must be 1 to " + std::to_string(kMaxIdBytes) + " letters, digits, _ or -" +
           (id.empty() ? std::string() : ", not " + shown(id));
}

std::string over(size_t count, const char* what, int limit) {
    return std::to_string(count) + " " + what + ", over the limit of " + std::to_string(limit);
}

// Reads a setting's value as configure() is given it. What is wrong with it, "" when nothing is.
std::string readSetting(const SettingInfo& info, const Document::Setting& setting, float& out) {
    const std::string key = info.key;
    switch (info.kind) {
        case SettingKind::Flag: {
            const bool* on = std::get_if<bool>(&setting.value);
            if (on == nullptr) return key + " must be true or false";
            out = *on ? 1.0f : 0.0f;
            return {};
        }
        case SettingKind::Choice: {
            const std::string* word = std::get_if<std::string>(&setting.value);
            const int place = word != nullptr ? placeOf(info.choices, *word) : -1;
            if (place < 0) return key + " must be one of: " + listed(info.choices);
            out = static_cast<float>(place);
            return {};
        }
        case SettingKind::Number:
        case SettingKind::Whole:
        case SettingKind::Power: {
            const double* given = std::get_if<double>(&setting.value);
            if (given == nullptr || !std::isfinite(*given)) return key + " must be a number";
            // As floats, or the 0.05 a file gives would lie under the 0.05f of the table.
            const float v = static_cast<float>(std::clamp(*given, -1.0e30, 1.0e30));
            if (v < info.lo || v > info.hi) {
                return key + " is " + text(*given) + ", outside " + text(static_cast<double>(info.lo)) + " to " + text(static_cast<double>(info.hi)) +
                       (*info.unit != '\0' ? std::string(" ") + info.unit : std::string());
            }
            if (info.kind != SettingKind::Number && *given != std::floor(*given)) return key + " must be a whole number";
            // Within the table's range, so it fits.
            if (info.kind == SettingKind::Power && !std::has_single_bit(static_cast<uint32_t>(v))) return key + " is " + text(*given) + ", not a power of two";
            out = v;
            return {};
        }
    }
    return key + " cannot be read";
}

// "blend takes 2 or 3 inputs (value, by, gate), not 1".
std::string inputsWanted(const OperatorType& type, size_t given) {
    std::string takes = std::string(type.name) + " takes ";
    if (type.maxInputs == 0) return takes + "no input";
    if (type.minInputs < type.maxInputs) takes += std::to_string(type.minInputs) + (type.maxInputs == type.minInputs + 1 ? " or " : " to ");
    return takes + std::to_string(type.maxInputs) + (type.maxInputs == 1 ? " input (" : " inputs (") + listed(type.inputs) + "), not " + std::to_string(given);
}

struct Compiler {
    const Document& document;
    Error& error;
    std::unordered_map<std::string_view, int> byId;
    std::vector<Program::Op> ops;  // as the document orders them, their wires too

    bool fail(const std::string& node, std::string message) {
        error = {node, std::move(message)};
        return false;
    }

    // What `link` names; `where` says who asks, before the message ("in names ").
    bool wire(const std::string& node, const std::string& where, const std::string& link, Program::Wire& out) {
        const size_t dot = link.find('.');
        const auto found = byId.find(std::string_view(link).substr(0, dot));
        if (found == byId.end()) return fail(node, where + shown(link) + ", and there is no such node");
        out = {found->second, 0};
        if (dot == std::string::npos) return true;
        const OperatorType& type = *ops[static_cast<size_t>(out.op)].type;
        out.output = placeOf(type.outputs, std::string_view(link).substr(dot + 1));
        return out.output >= 0 || fail(node, where + shown(link) + ", and " + type.name + " gives only: " + listed(type.outputs));
    }

    bool readNode(const Document::Node& node, Registry registry) {
        if (!validId(node.id)) return fail("", wrongId("a node's id", node.id));
        if (!byId.emplace(node.id, static_cast<int>(ops.size())).second) return fail(node.id, "another node has this id");
        Program::Op op;
        op.id = node.id;
        op.type = findOperator(registry, node.type);
        if (op.type == nullptr) return fail(node.id, "there is no operator " + shown(node.type));
        const OperatorType& type = *op.type;
        if (op.type == &kAudio) {
            const auto other = std::find_if(ops.begin(), ops.end(), [](const Program::Op& o) { return o.type == &kAudio; });
            if (other != ops.end()) return fail(node.id, "there is an audio node already, " + shown(other->id));
        }
        if (node.in.size() < static_cast<size_t>(type.minInputs) || node.in.size() > static_cast<size_t>(type.maxInputs)) {
            return fail(node.id, inputsWanted(type, node.in.size()));
        }
        std::vector<bool> given(type.settings.size());
        for (const SettingInfo& info : type.settings) op.settings.push_back(info.fallback);
        for (const Document::Setting& setting : node.settings) {
            const auto info = std::find_if(type.settings.begin(), type.settings.end(), [&](const SettingInfo& s) { return setting.key == s.key; });
            // A misspelt setting would otherwise play as its default and say nothing.
            if (info == type.settings.end()) return fail(node.id, std::string(type.name) + " has no setting " + shown(setting.key));
            const auto place = static_cast<size_t>(info - type.settings.begin());
            if (given[place]) return fail(node.id, setting.key + " is given twice");
            given[place] = true;
            if (std::string why = readSetting(*info, setting, op.settings[place]); !why.empty()) return fail(node.id, std::move(why));
        }
        if (const char* why = type.wrong != nullptr ? type.wrong(op.settings) : nullptr) return fail(node.id, why);
        ops.push_back(std::move(op));
        return true;
    }

    bool readLinks() {
        for (size_t i = 0; i < ops.size(); ++i) {
            for (const std::string& link : document.nodes[i].in) {
                Program::Wire from;
                if (!wire(ops[i].id, "in names ", link, from)) return false;
                ops[i].in.push_back(from);
            }
        }
        return true;
    }

    // Each node once everything it reads is placed, the document's order kept otherwise.
    bool sort(std::vector<int>& order) {
        std::vector<bool> placed(ops.size());
        const auto waits = [&](const Program::Wire& w) { return !placed[static_cast<size_t>(w.op)]; };
        for (bool moved = true; moved && order.size() < ops.size();) {
            moved = false;
            for (size_t i = 0; i < ops.size(); ++i) {
                if (placed[i] || std::any_of(ops[i].in.begin(), ops[i].in.end(), waits)) continue;
                placed[i] = moved = true;
                order.push_back(static_cast<int>(i));
            }
        }
        if (order.size() == ops.size()) return true;
        // Every node left reads one that is left: following those links always ends in the loop itself.
        const auto back = [&](size_t i) { return static_cast<size_t>(std::find_if(ops[i].in.begin(), ops[i].in.end(), waits)->op); };
        auto at = static_cast<size_t>(std::find(placed.begin(), placed.end(), false) - placed.begin());
        for (size_t i = 0; i < ops.size(); ++i) at = back(at);
        std::string loop = ops[at].id;
        for (size_t i = back(at); i != at; i = back(i)) loop = ops[i].id + " -> " + loop;
        return fail(ops[at].id, "the links run in a loop: " + ops[at].id + " -> " + loop);
    }

    bool readPublished(Program& program) {
        if (document.publish.size() > static_cast<size_t>(kMaxPublished)) return fail("", over(document.publish.size(), "published channels", kMaxPublished));
        for (const Document::Publish& publish : document.publish) {
            if (!validId(publish.name)) return fail("", wrongId("a published name", publish.name));
            for (const Program::Published& other : program.published) {
                if (other.name == publish.name) return fail("", "two channels are published as " + shown(publish.name));
            }
            Program::Published out{publish.name, {}};
            if (!wire("", "published channel " + shown(publish.name) + " is from ", publish.from, out.from)) return false;
            program.published.push_back(std::move(out));
        }
        return true;
    }

    bool readFrame(Program& program) {
        for (const Document::Fill& fill : document.frame) {
            const std::string field = "frame field " + shown(fill.field);
            const auto* row = std::find_if(std::begin(policy::kOutputs), std::end(policy::kOutputs), [&](const policy::Row& r) { return fill.field == r.name; });
            if (row == std::end(policy::kOutputs)) return fail("", "there is no " + field);
            if (row->params.norm == policy::Norm::Drawn) return fail("", field + " is drawn for each picture from the samples; no channel fills it");
            if (row->params.norm == policy::Norm::Told) return fail("", field + " is what the player says; no channel fills it");
            for (const Program::Fill& other : program.frame) {
                if (other.field == row) return fail("", field + " is filled twice");
            }
            const auto from = std::find_if(program.published.begin(), program.published.end(), [&](const Program::Published& p) { return p.name == fill.channel; });
            if (from == program.published.end()) return fail("", field + " is from " + shown(fill.channel) + ", and no channel is published as that");
            program.frame.push_back({row, static_cast<int>(from - program.published.begin())});
        }
        return true;
    }

    // Keeps what a published channel depends on, in `order`, and points every wire at its op's new place.
    void keep(const std::vector<int>& order, Program& program) {
        std::vector<bool> read(ops.size());
        for (const Program::Published& p : program.published) read[static_cast<size_t>(p.from.op)] = true;
        for (auto at = order.rbegin(); at != order.rend(); ++at) {
            if (!read[static_cast<size_t>(*at)]) continue;
            for (const Program::Wire& w : ops[static_cast<size_t>(*at)].in) read[static_cast<size_t>(w.op)] = true;
        }
        std::vector<int> placeOfOp(ops.size(), -1);
        for (const int from : order) {
            if (!read[static_cast<size_t>(from)]) continue;
            placeOfOp[static_cast<size_t>(from)] = static_cast<int>(program.ops.size());
            Program::Op op = std::move(ops[static_cast<size_t>(from)]);
            for (Program::Wire& w : op.in) w.op = placeOfOp[static_cast<size_t>(w.op)];
            program.ops.push_back(std::move(op));
        }
        for (Program::Published& p : program.published) p.from.op = placeOfOp[static_cast<size_t>(p.from.op)];
    }
};

}  // namespace

std::shared_ptr<const Program> compile(const Document& document, Error& error, Registry registry) {
    error = {};
    Compiler compiler{document, error, {}, {}};
    if (document.name.size() > kMaxNameBytes) {
        compiler.fail("", "name must be text of at most " + std::to_string(kMaxNameBytes) + " bytes");
        return nullptr;
    }
    if (document.nodes.size() > static_cast<size_t>(kMaxNodes)) {
        compiler.fail("", over(document.nodes.size(), "nodes", kMaxNodes));
        return nullptr;
    }
    for (const Document::Node& node : document.nodes) {
        if (!compiler.readNode(node, registry)) return nullptr;
    }
    auto program = std::make_shared<Program>();
    program->name = document.name;
    std::vector<int> order;
    if (!compiler.readLinks() || !compiler.sort(order) || !compiler.readPublished(*program) || !compiler.readFrame(*program)) return nullptr;
    compiler.keep(order, *program);
    return program;
}

}  // namespace geode::sound::net
