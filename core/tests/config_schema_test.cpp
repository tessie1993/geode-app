// Host-side checks for the config params schema (core/viz/params/ConfigTable.inc, expanded by core/viz/params/Config.hpp
// and written out by core/viz/params/ConfigFields.cpp, #423): a slow wave's period and depth, the look's envelope
// and the preset morph. The rows are well formed, viz/modulation/Lfo clamps exactly as its old literals did, and the
// text reads back to the rows.
// Built and run by CI (.github/workflows/android.yml, "Native host tests") with the system compiler; no GL.
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <limits>
#include <set>
#include <sstream>
#include <string>
#include <vector>

#include "viz/params/Config.hpp"
#include "viz/modulation/Lfo.hpp"

using namespace geode::viz;
using config::Kind;
using config::Slot;
using config::Spec;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

bool near(float a, float b) { return std::fabs(a - b) <= 1e-5f; }

bool integral(float v) { return std::floor(v) == v; }

std::string label(const Spec& s) { return std::string(s.group) + "." + s.name; }

void everyRowIsWellFormed() {
    std::set<std::string> seen;
    std::set<std::string> groupsDone;
    std::string lastGroup;
    for (int i = 0; i < config::kCount; ++i) {
        const Spec& s = config::kTable[static_cast<size_t>(i)];
        const std::string name = label(s);
        check(std::string(s.name).size() > 0, "row " + std::to_string(i) + " has a name");
        check(seen.insert(name).second, name + " is named once");
        // A group's rows sit together, so indexInGroup counts them from its first.
        if (s.group != lastGroup) {
            check(groupsDone.insert(s.group).second, name + ": its group's rows are contiguous");
            lastGroup = s.group;
        }
        check(s.min <= s.max, name + ": min <= max");
        check(s.defaultValue >= s.min && s.defaultValue <= s.max, name + ": the default lies within [min, max]");
        if (s.kind == Kind::Int || s.kind == Kind::Bool) {
            check(integral(s.min) && integral(s.max) && integral(s.defaultValue), name + ": a count has whole bounds");
        }
        if (s.kind == Kind::Bool) check(s.min == 0.0f && s.max == 1.0f, name + ": a flag is 0..1");
    }
}

// The literals Lfo held before it read the table.
void theOldLiteralsHold() {
    check(LfoConfig::kDefaultRateSeconds == 2.0f, "LFO default period 2 s");
    check(LfoConfig::kMinRateSeconds == 0.05f, "LFO shortest period 0.05 s");
    check(LfoConfig::kMaxRateSeconds == 60.0f, "LFO longest period 60 s");
    const LfoConfig lfo{};
    check(lfo.rateSeconds == 2.0f && lfo.depth == 0.3f, "LfoConfig{} is 2 s at depth 0.3");
}

// One frame of slot 0 as a triangle on Zoom (not a luminance target, so no flash cap), from phase 0: 1 at the start of a
// cycle, down to -1 at its middle.
float triangleAfter(float rateSeconds, float depth, float dt) {
    LfoEngine engine;
    LfoConfig& c = engine.configs[0];
    c.enabled = true;
    c.target = LfoTarget::Zoom;
    c.wave = LfoWave::Triangle;
    c.rateSeconds = rateSeconds;
    c.depth = depth;
    return engine.tick(dt)[0];
}

void lfoClampsAsBefore() {
    // 0.01 s is held to 0.05 s (20 Hz): 0.01 s in, the triangle is at phase 0.2, so 0.2.
    check(near(triangleAfter(0.01f, 1.0f, 0.01f), triangleAfter(0.05f, 1.0f, 0.01f)), "a period under 0.05 s runs at 0.05 s");
    check(near(triangleAfter(0.05f, 1.0f, 0.01f), 0.2f), "0.05 s is 20 Hz");
    check(near(triangleAfter(600.0f, 1.0f, 1.0f), triangleAfter(60.0f, 1.0f, 1.0f)), "a period over 60 s runs at 60 s");
    // Depth: never past the row's top, 1, never below 0.
    check(near(triangleAfter(0.05f, 5.0f, 0.01f), 0.2f), "depth 5 runs at 1");
    check(near(triangleAfter(0.05f, 0.5f, 0.01f), 0.1f), "depth 0.5 runs at 0.5");
    check(near(triangleAfter(0.05f, -1.0f, 0.01f), 0.0f), "a negative depth runs at 0");
}

void clampHelpers() {
    check(config::clampTo(Slot::look_decay, 10.0f) == 1.5f && config::clampTo(Slot::look_decay, 0.0f) == 0.01f, "clampTo holds the range");
    check(config::clampTo(Slot::look_attack, 0.3f) == 0.3f, "clampTo keeps a value inside");
    check(std::isnan(config::clampTo(Slot::look_attack, std::nanf(""))), "clampTo lets a NaN through, as coerceIn does");
    check(config::sanitized(Slot::look_attack, std::nanf("")) == 0.6f, "sanitized reads a NaN as the default");
    check(config::sanitized(Slot::look_decay, 9.0f) == 1.5f, "sanitized clamps a finite value");
}

std::vector<std::string> split(const std::string& line) {
    std::vector<std::string> out;
    std::stringstream in(line);
    for (std::string part; std::getline(in, part, '|');) out.push_back(part);
    return out;
}

void theTextReadsBack() {
    std::istringstream in(config::schemaText());
    std::string line;
    std::getline(in, line);
    check(line == "configs|" + std::to_string(config::kTextVersion) + "|" + std::to_string(config::kCount), "the header names the version and count");
    int row = 0;
    while (std::getline(in, line)) {
        const auto f = split(line);
        check(f.size() == 9 && f[0] == "config", "line " + std::to_string(row) + " is a config row: " + line);
        if (f.size() != 9 || row >= config::kCount) {
            ++row;
            continue;
        }
        const Slot slot = static_cast<Slot>(row);
        const Spec& s = config::spec(slot);
        const std::string name = label(s);
        check(f[1] == s.group && f[3] == s.name, name + ": group and name");
        check(f[2] == std::to_string(config::indexInGroup(slot)), name + ": index in group");
        const char* kind = s.kind == Kind::Float ? "FLOAT" : s.kind == Kind::Int ? "INT" : "BOOL";
        check(f[4] == kind, name + ": kind");
        check(std::strtof(f[5].c_str(), nullptr) == s.defaultValue, name + ": the default reads back");
        check(std::strtof(f[6].c_str(), nullptr) == s.min, name + ": min reads back");
        check(std::strtof(f[7].c_str(), nullptr) == s.max, name + ": max reads back");
        ++row;
    }
    check(row == config::kCount, "one line per row");
    const std::string text = config::schemaText();
    check(text.find("config|lfo|0|rateSeconds|FLOAT|2|0.05|60|SECONDS\n") != std::string::npos, "the wave's period row as the shell reads it");
    check(text.find("config|theme|0|presetMorphSeconds|FLOAT|2|0|8|SECONDS\n") != std::string::npos, "and the preset morph's");
}

}  // namespace

int main() {
    everyRowIsWellFormed();
    theOldLiteralsHold();
    lfoClampsAsBefore();
    clampHelpers();
    theTextReadsBack();
    if (failures) {
        std::printf("%d config schema check(s) failed\n", failures);
        return 1;
    }
    std::printf("config schema: %d rows OK\n", config::kCount);
    return 0;
}
