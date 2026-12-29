#include "soundfile/NetworkFile.hpp"

#include <string_view>
#include <utility>

#include "util/Json.hpp"

namespace geode::sound::net {

namespace {

using Kind = json::Value::Kind;

// Over what a full network spells, far under what would hurt.
constexpr json::Limits kJsonLimits{.maxArrayItems = 256, .maxObjectMembers = 64, .maxValues = 8192};

std::string quote(std::string_view s) { return "\"" + std::string(s) + "\""; }
// Text from the file inside a message: cut short, so a hostile file cannot make a huge one.
std::string shown(std::string_view s) { return quote(s.size() > 40 ? std::string(s.substr(0, 40)) + "..." : std::string(s)); }

struct Reader {
    Error& error;
    std::string node;

    bool fail(std::string message) {
        error = {node, std::move(message)};
        return false;
    }

    bool links(const json::Value& v, std::vector<std::string>& out) {
        if (v.kind() == Kind::String) {
            out.push_back(v.string());
            return true;
        }
        if (v.kind() != Kind::Array) return fail("in must be a node's id or a list of ids");
        for (const json::Value& link : v.array()) {
            if (link.kind() != Kind::String) return fail("in must name nodes by their ids");
            out.push_back(link.string());
        }
        return true;
    }

    bool readNode(const json::Value& v, Document::Node& out) {
        if (v.kind() != Kind::Object) return fail("each of nodes must be an object");
        const json::Value* id = v.get("id");
        if (id == nullptr || id->kind() != Kind::String) return fail("a node has no id");
        out.id = id->string();
        node = out.id.substr(0, kMaxIdBytes);
        const json::Value* type = v.get("type");
        if (type == nullptr || type->kind() != Kind::String) return fail("type is missing");
        out.type = type->string();
        for (const std::string& key : v.keys()) {
            const json::Value& given = *v.get(key);
            // pos: where an editor drew it, as in a style graph.
            if (key == "id" || key == "type" || key == "pos") continue;
            if (key == "in") {
                if (!links(given, out.in)) return false;
                continue;
            }
            Document::Setting setting;
            setting.key = key;
            switch (given.kind()) {
                case Kind::Number: setting.value = given.number(); break;
                case Kind::Bool: setting.value = given.boolValue(); break;
                case Kind::String: setting.value = given.string(); break;
                default: return fail(shown(key) + " must be a number, a word, true or false");
            }
            out.settings.push_back(std::move(setting));
        }
        return true;
    }

    // `what`: a list of objects that hold exactly the two names `a` and `b`. Lists, since an object would drop the first of
    // two entries for one name without a word.
    template <class T>
    bool pairs(const json::Value& root, const char* what, const char* a, const char* b, std::vector<T>& out) {
        const json::Value* list = root.get(what);
        if (list == nullptr) return true;
        const std::string wanted = std::string(what) + " must be a list of {" + quote(a) + ": name, " + quote(b) + ": name}";
        if (list->kind() != Kind::Array) return fail(wanted);
        for (const json::Value& entry : list->array()) {
            const json::Value* first = entry.get(a);
            const json::Value* second = entry.get(b);
            if (entry.keys().size() != 2 || first == nullptr || second == nullptr || first->kind() != Kind::String || second->kind() != Kind::String) return fail(wanted);
            out.push_back({first->string(), second->string()});
        }
        return true;
    }
};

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
    if (!root || root->kind() != Kind::Object) return fail("the file is not a JSON object");
    if (root->optString("format") != kFormatName) return fail("format must be " + quote(kFormatName));
    const json::Value* version = root->get("version");
    if (version == nullptr || !version->integral() || version->integer() < 1) return fail("version must be a whole number from 1");
    if (version->integer() > kFormatVersion) {
        return fail("version " + std::to_string(version->integer()) + " is newer than this app reads (" + std::to_string(kFormatVersion) + ")");
    }
    for (const std::string& key : root->keys()) {
        if (key != "format" && key != "version" && key != "name" && key != "nodes" && key != "publish" && key != "frame") {
            return fail("there is no setting " + shown(key));
        }
    }
    Document document;
    if (const json::Value* name = root->get("name")) {
        if (name->kind() != Kind::String) return fail("name must be text");
        document.name = name->string();
    }
    const json::Value* nodes = root->get("nodes");
    if (nodes == nullptr || nodes->kind() != Kind::Array) return fail("nodes must be a list");
    for (const json::Value& v : nodes->array()) {
        Document::Node node;
        reader.node.clear();
        if (!reader.readNode(v, node)) return std::nullopt;
        document.nodes.push_back(std::move(node));
    }
    reader.node.clear();
    if (!reader.pairs(*root, "publish", "name", "from", document.publish)) return std::nullopt;
    if (!reader.pairs(*root, "frame", "field", "from", document.frame)) return std::nullopt;
    return document;
}

Loaded load(const std::string& text, Registry registry) {
    Loaded loaded;
    if (const std::optional<Document> document = parse(text, loaded.error)) loaded.program = compile(*document, loaded.error, registry);
    return loaded;
}

}  // namespace geode::sound::net
