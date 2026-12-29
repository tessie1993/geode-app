#include "viz/styles/swirl/SwirlSetup.hpp"

#include <array>
#include <span>

#include "util/Json.hpp"

namespace geode::viz::swirl {

namespace {

struct Row {
    const char* name;
    float least;
    float most;
    float* at;
};

// One group of the file into its settings; what is wrong, "" for nothing.
std::string take(const json::Value& from, const std::string& group, std::span<const Row> rows) {
    if (from.kind() != json::Value::Kind::Object) return group + " is not a group of settings";
    for (const std::string& key : from.keys()) {
        const Row* row = nullptr;
        for (const Row& r : rows) {
            if (key == r.name) row = &r;
        }
        const std::string named = group + "." + key;
        if (row == nullptr) return named + " is no setting";
        const json::Value& value = *from.get(key);
        const double number = value.number();
        if (value.kind() != json::Value::Kind::Number || !(number >= static_cast<double>(row->least) && number <= static_cast<double>(row->most))) {
            return named + " is not from " + json::numberText(static_cast<double>(row->least)) + " to " + json::numberText(static_cast<double>(row->most));
        }
        *row->at = static_cast<float>(number);
    }
    return {};
}

}  // namespace

std::optional<SwirlSetup> SwirlSetup::read(const std::string& text, std::string* why) {
    SwirlSetup s;
    const auto refuse = [why](std::string said) {
        if (why != nullptr) *why = std::move(said);
        return std::nullopt;
    };
    const auto file = json::parseStandard(text);
    if (!file || file->kind() != json::Value::Kind::Object) return refuse("not a JSON object");
    if (file->optString("format") != "geode-swirl-setup") return refuse("its format is not geode-swirl-setup");
#define X(name, least, most, standard) {#name, least, most, &group.name},
    for (const std::string& key : file->keys()) {
        const json::Value& value = *file->get(key);
        std::string wrong;
        if (key == "source") {
            auto& group = s.source;
            const std::array rows = std::to_array<Row>({GEODE_SWIRL_SOURCE(X)});
            wrong = take(value, key, rows);
        } else if (key == "field") {
            auto& group = s.field;
            const std::array rows = std::to_array<Row>({GEODE_SWIRL_FIELD(X)});
            wrong = take(value, key, rows);
        } else if (key == "motion") {
            auto& group = s.motion;
            const std::array rows = std::to_array<Row>({GEODE_SWIRL_MOTION(X)});
            wrong = take(value, key, rows);
        } else if (key == "look") {
            auto& group = s.look;
            const std::array rows = std::to_array<Row>({GEODE_SWIRL_LOOK(X)});
            wrong = take(value, key, rows);
        } else if (key == "show") {
            s.show = value.string();
            if (!s.show.empty() && s.show != "source" && s.show != "field") wrong = "show is source, field or empty";
        } else if (key != "format" && key != "name") {
            wrong = key + " is no part of a setup";
        }
        if (!wrong.empty()) return refuse(wrong);
    }
#undef X
    if (s.source.fullAbove <= s.source.emptyBelow) return refuse("source.fullAbove is over source.emptyBelow");
    if (s.motion.pullFull <= s.motion.pullAfter) return refuse("motion.pullFull is over motion.pullAfter");
    return s;
}

}  // namespace geode::viz::swirl
