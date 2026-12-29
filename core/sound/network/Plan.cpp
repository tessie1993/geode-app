#include "sound/network/Plan.hpp"

#include <algorithm>
#include <bit>
#include <cmath>
#include <cstdio>
#include <optional>
#include <string_view>
#include <unordered_map>

#include "sound/network/Builtins.hpp"
#include "sound/network/Engine.hpp"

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

// What stands in brackets after a wire's name, read against the channels it can name.
struct Picked {
    int first = 0;
    int count = 0;
};

// One end of it: a place, or a name out of `names`. -1 when it is neither.
int channelPlace(std::string_view word, std::string_view names) {
    int place = 0;
    for (const char c : word) {
        if (c < '0' || c > '9') return placeOf(names, word);
        place = std::min(place * 10 + (c - '0'), kMaxWidth);
    }
    return word.empty() ? -1 : place;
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

    // Takes the brackets off the end of `link`: "x.out[3]" is "x.out" and "3", "x.out" itself and "".
    bool cut(const std::string& node, const std::string& where, const std::string& link, std::string_view& name, std::string_view& inside) {
        name = link;
        inside = {};
        const size_t open = name.find('[');
        if (open == std::string_view::npos) return true;
        if (name.back() != ']' || name.size() < open + 3) return fail(node, where + shown(link) + ", and channels are written [3], [0..11] or [name]");
        inside = name.substr(open + 1, name.size() - open - 2);
        name = name.substr(0, open);
        return true;
    }

    // "3", "0..11", "kick" or "kick..hat", both ends included. `names` are the channels' own, "" when they have none; whether
    // that many are there is then configure's to say.
    bool pick(const std::string& node, const std::string& where, const std::string& link, std::string_view inside, std::string_view names, Picked& out) {
        const size_t dots = inside.find("..");
        const int first = channelPlace(inside.substr(0, dots), names);
        const int last = dots == std::string_view::npos ? first : channelPlace(inside.substr(dots + 2), names);
        const int most = names.empty() ? kMaxWidth : wordCount(names);
        if (first < 0 || last < 0 || first >= most || last >= most) {
            return fail(node, where + shown(link) + ", and its channels are " + (names.empty() ? "picked by place, from 0" : "only: " + listed(names)));
        }
        if (last < first) return fail(node, where + shown(link) + ", and that ends before it starts");
        out = {first, last - first + 1};
        return true;
    }

    // What `link` names; `where` says who asks, before the message ("in names ").
    bool wire(const std::string& node, const std::string& where, const std::string& link, Program::Wire& out) {
        std::string_view name;
        std::string_view inside;
        if (!cut(node, where, link, name, inside)) return false;
        const size_t dot = name.find('.');
        const auto found = byId.find(name.substr(0, dot));
        if (found == byId.end()) return fail(node, where + shown(link) + ", and there is no such node");
        out = {found->second};
        const OperatorType& type = *ops[static_cast<size_t>(out.op)].type;
        if (dot != std::string_view::npos) {
            out.output = placeOf(type.outputs, name.substr(dot + 1));
            if (out.output < 0) return fail(node, where + shown(link) + ", and " + type.name + " gives only: " + listed(type.outputs));
        }
        if (inside.empty()) return true;
        if (&type == &kAudio && out.output < Audio::kWindows) {
            return fail(node, where + shown(link) + ", and a window of audio has no fixed places: it is as long as its readers ask");
        }
        Picked picked;
        if (!pick(node, where, link, inside, channelNames(type, out.output), picked)) return false;
        out.first = picked.first;
        out.count = picked.count;
        return true;
    }

    bool readNode(const Document::Node& node, Registry registry) {
        if (!validId(node.id)) return fail("", wrongId("a node's id", node.id));
        if (!byId.emplace(node.id, static_cast<int>(ops.size())).second) return fail(node.id, "another node has this id");
        Program::Op op;
        op.id = node.id;
        op.type = findOperator(registry, node.type);
        if (op.type == nullptr) return fail(node.id, "there is no operator " + shown(node.type));
        const OperatorType& type = *op.type;
        if (op.type == &kAudio || op.type == &kEngine) {
            const auto other = std::find_if(ops.begin(), ops.end(), [&](const Program::Op& o) { return o.type == op.type; });
            if (other != ops.end()) return fail(node.id, std::string("there is an ") + type.name + " node already, " + shown(other->id));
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
            for (const Document::Input& input : document.nodes[i].in) {
                Program::Wire from;
                if (!wire(ops[i].id, "in names ", input.from, from)) return false;
                from.before = input.before;
                ops[i].in.push_back(from);
            }
        }
        return true;
    }

    // Each node once everything it reads is placed, the document's order kept otherwise. A wire from the hop before gives
    // the same values wherever its source runs, so it may be broken: but only when nothing else can be placed, since a
    // source that is placed first has told its width.
    bool sort(std::vector<int>& order) {
        std::vector<bool> placed(ops.size());
        const auto unplaced = [&](const Program::Wire& w) { return !placed[static_cast<size_t>(w.op)]; };
        const auto waits = [&](const Program::Wire& w) { return !w.before && unplaced(w); };
        for (bool moved = true; moved && order.size() < ops.size();) {
            moved = false;
            for (size_t i = 0; i < ops.size(); ++i) {
                if (placed[i] || std::any_of(ops[i].in.begin(), ops[i].in.end(), unplaced)) continue;
                placed[i] = moved = true;
                order.push_back(static_cast<int>(i));
            }
            for (size_t i = 0; i < ops.size() && !moved; ++i) {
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
        return fail(ops[at].id, "the links run in a loop: " + ops[at].id + " -> " + loop + R"(. One of them must be {"before": ...}, the hop before's value)");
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
        std::vector<bool> filled(static_cast<size_t>(policy::kOutputRows));
        for (const Document::Fill& fill : document.frame) {
            if (fill.fields.empty()) return fail("", "an entry of frame names no field");
            Program::Fill out;
            for (const std::string& name : fill.fields) {
                const std::string field = "frame field " + shown(name);
                const auto* row = std::find_if(std::begin(policy::kOutputs), std::end(policy::kOutputs), [&](const policy::Row& r) { return name == r.name; });
                if (row == std::end(policy::kOutputs)) return fail("", "there is no " + field);
                if (row->params.norm == policy::Norm::Drawn) return fail("", field + " is drawn for each picture from the samples; no channel fills it");
                if (row->params.norm == policy::Norm::Told) return fail("", field + " is what the player says; no channel fills it");
                const auto place = static_cast<size_t>(row - std::begin(policy::kOutputs));
                if (filled[place]) return fail("", field + " is filled twice");
                filled[place] = true;
                out.fields.push_back(row);
            }
            const std::string where = "frame field " + shown(fill.fields.front()) + " is from ";
            std::string_view name;
            std::string_view inside;
            if (!cut("", where, fill.channel, name, inside)) return false;
            const auto from = std::find_if(program.published.begin(), program.published.end(), [&](const Program::Published& p) { return p.name == name; });
            if (from == program.published.end()) return fail("", where + shown(fill.channel) + ", and no channel is published as that");
            out.channel = static_cast<int>(from - program.published.begin());
            if (!inside.empty()) {
                std::string_view names = channelNames(*ops[static_cast<size_t>(from->from.op)].type, from->from.output);
                // Published by a part, it has only that part's names.
                if (!names.empty() && from->from.count > 0) names = wordsFrom(names, from->from.first, from->from.count);
                Picked picked;
                if (!pick("", where, fill.channel, inside, names, picked)) return false;
                out.first = picked.first;
                out.count = picked.count;
            }
            program.frame.push_back(std::move(out));
        }
        return true;
    }

    // Keeps what a published channel depends on, in `order`, and points every wire at its op's new place.
    void keep(const std::vector<int>& order, Program& program) {
        std::vector<bool> read(ops.size());
        std::vector<int> follow;
        const auto reads = [&](const Program::Wire& w) {
            if (read[static_cast<size_t>(w.op)]) return;
            read[static_cast<size_t>(w.op)] = true;
            follow.push_back(w.op);
        };
        for (const Program::Published& p : program.published) reads(p.from);
        while (!follow.empty()) {
            const auto at = static_cast<size_t>(follow.back());
            follow.pop_back();
            for (const Program::Wire& w : ops[at].in) reads(w);
        }
        std::vector<int> placeOfOp(ops.size(), -1);
        for (const int from : order) {
            if (!read[static_cast<size_t>(from)]) continue;
            placeOfOp[static_cast<size_t>(from)] = static_cast<int>(program.ops.size());
            program.ops.push_back(std::move(ops[static_cast<size_t>(from)]));
        }
        for (Program::Op& op : program.ops) {
            for (Program::Wire& w : op.in) w.op = placeOfOp[static_cast<size_t>(w.op)];
        }
        for (Program::Published& p : program.published) p.from.op = placeOfOp[static_cast<size_t>(p.from.op)];
    }

    // An operator is told its inputs' widths before a source that runs after it has any. The file has to say them there, by
    // the channels it picks, or the operator's type, by naming all of them.
    bool widthsAhead(Program& program) {
        for (size_t i = 0; i < program.ops.size(); ++i) {
            for (Program::Wire& w : program.ops[i].in) {
                if (static_cast<size_t>(w.op) < i || w.count > 0) continue;
                const Program::Op& from = program.ops[static_cast<size_t>(w.op)];
                w.count = wordCount(channelNames(*from.type, w.output));
                if (w.count > 0) continue;
                const std::string link = from.id + "." + std::string(wordAt(from.type->outputs, w.output));
                return fail(program.ops[i].id, "reads " + shown(link) + " a hop before, and its width depends on this node's own: say which channels, as in " +
                                                   shown(link + "[0..11]"));
            }
        }
        return true;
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
    if (!compiler.widthsAhead(*program)) return nullptr;
    return program;
}

}  // namespace geode::sound::net
