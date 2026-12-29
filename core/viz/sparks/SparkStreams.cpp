#include "viz/sparks/SparkStreams.hpp"

#include <algorithm>
#include <cmath>
#include <optional>

#include "util/Json.hpp"
#include "viz/sparks/SparkPlaces.hpp"

namespace geode::viz::sparks {

namespace {

constexpr size_t kLongestName = 24;

bool plainName(const std::string& s) {
    return !s.empty() && s.size() <= kLongestName && s[0] >= 'a' && s[0] <= 'z' &&
           std::ranges::all_of(s, [](char c) { return (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_'; });
}

std::string shown(float v) {
    std::string s = std::to_string(v);
    s.erase(s.find_last_not_of('0') + 1);
    if (s.back() == '.') s.pop_back();
    return s;
}

// What is wrong with it, "" for nothing.
std::string readJob(const json::Value& v, const JobInfo& info, Range& out) {
    const auto name = std::string(info.name);
    const auto within = [&](const json::Value& x) {
        return x.kind() == json::Value::Kind::Number && std::isfinite(x.number()) && x.number() >= static_cast<double>(info.least) && x.number() <= static_cast<double>(info.most);
    };
    const std::string limits = name + " goes from " + shown(info.least) + " to " + shown(info.most);
    if (v.kind() == json::Value::Kind::Number) {
        if (!within(v)) return limits;
        out = {static_cast<float>(v.number()), static_cast<float>(v.number()), 0.0f, false};
        return {};
    }
    const std::vector<json::Value>& list = v.array();
    if (v.kind() != json::Value::Kind::Array || list.size() < 2 || list.size() > 3) return name + " is a number, or [at 0, at 1] and where it rests";
    if (!std::ranges::all_of(list, within)) return limits;
    out = {static_cast<float>(list[0].number()), static_cast<float>(list[1].number()), 0.0f, true};
    if (out.from == out.to) return name + " goes nowhere: give one number";
    if (list.size() == 3) out.rest = (static_cast<float>(list[2].number()) - out.from) / (out.to - out.from);
    if (out.rest < 0.0f || out.rest > 1.0f) return name + " rests between its ends";
    return {};
}

std::string readStream(const json::Value& v, Stream& out) {
    if (v.kind() != json::Value::Kind::Object) return "each of particles is an object";
    out.name = v.optString("name");
    out.effect = v.optString("effect");
    if (!plainName(out.name)) return "a stream's name is small letters, digits and _";
    if (!plainName(out.effect)) return out.name + ": its effect is the name of a file in effects";
    for (size_t j = 0; j < kJobs; ++j) out.jobs[j] = {kJobInfo[j].rest, kJobInfo[j].rest, 0.0f, false};
    for (const std::string& key : v.keys()) {
        if (key == "name" || key == "effect") continue;
        const auto job = std::ranges::find(kJobInfo, std::string_view(key), &JobInfo::name);
        if (job == kJobInfo.end()) return out.name + ": there is no job " + key;
        const std::string wrong = readJob(*v.get(key), *job, out.jobs[static_cast<size_t>(job - kJobInfo.begin())]);
        if (!wrong.empty()) return out.name + ": " + wrong;
    }
    const Range& rate = out.jobs[static_cast<size_t>(Job::Rate)];
    if (std::max(rate.from, rate.to) <= 0.0f) return out.name + ": its rate says how many come, so it cannot be 0 or left out";
    return {};
}

}  // namespace

std::vector<Stream> streamsIn(const std::string& links, std::string* why) {
    const auto wrong = [why](std::string said) {
        if (why != nullptr) *why = "particles: " + said;
        return std::vector<Stream>{};
    };
    const std::optional<json::Value> root = json::parseStandard(links);
    // A file that is no graph at all is the graph's to refuse.
    const json::Value* list = root ? root->get("particles") : nullptr;
    if (list == nullptr) return {};
    if (list->kind() != json::Value::Kind::Array || list->array().size() > kMostStreams) return wrong("a list of at most " + std::to_string(kMostStreams));
    std::vector<Stream> streams;
    for (const json::Value& v : list->array()) {
        Stream s;
        if (std::string said = readStream(v, s); !said.empty()) return wrong(std::move(said));
        if (std::ranges::any_of(streams, [&](const Stream& other) { return other.name == s.name; })) return wrong("two are named " + s.name);
        streams.push_back(std::move(s));
    }
    return streams;
}

std::vector<nodes::Property> propertiesOf(std::span<const Stream> streams) {
    std::vector<nodes::Property> all;
    for (const Stream& s : streams) {
        for (size_t j = 0; j < kJobs; ++j) {
            if (!s.jobs[j].moved) continue;
            nodes::Property p;
            p.name = s.name + "." + std::string(kJobInfo[j].name);
            p.rest = s.jobs[j].rest;
            p.light = static_cast<Job>(j) == Job::Light;
            all.push_back(std::move(p));
        }
    }
    return all;
}

JobReader::JobReader(const Stream& stream, const nodes::StyleLinks& links) : ranges_(stream.jobs) {
    places_.fill(-1);
    const std::span<const nodes::Property> all = links.properties();
    for (size_t j = 0; j < kJobs; ++j) {
        if (!ranges_[j].moved) continue;
        const std::string name = stream.name + "." + std::string(kJobInfo[j].name);
        const auto it = std::ranges::find(all, name, &nodes::Property::name);
        if (it != all.end()) places_[j] = static_cast<int>(it - all.begin());
    }
}

Jobs JobReader::read(const nodes::StyleLinks& links) const {
    Jobs now{};
    for (size_t j = 0; j < kJobs; ++j) {
        const Range& r = ranges_[j];
        const float x = places_[j] < 0 ? r.rest : links.values(static_cast<size_t>(places_[j]))[0];
        now[j] = r.from + (r.to - r.from) * x;
    }
    return now;
}

// Half to one and a half: even over a second, never even from one to the next.
float Emitter::gapAfter(uint32_t number) { return 0.5f + chance(number * 2654435761u); }

}  // namespace geode::viz::sparks
