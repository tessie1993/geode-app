// The style DNA's resting look (R4b review): what every catalogue style's own DNA (seed 0) adds to the default params in
// silence and at typical levels (every relative level at its song's mean, no hit, no beat) is what main shipped, so a
// default look stays identical. The fixture was written by this test's --write built against origin/main before R4b.
// It reads only what main has (buildStyleDna, ReactionEngine, the catalogue), so the same file builds on both.
#include <cmath>
#include <cstdio>
#include <fstream>
#include <map>
#include <string>

#include "viz/modulation/ReactionDna.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"

using namespace geode::viz;

namespace {

int failures = 0;

GeodeSoundFrame typical() {
    GeodeSoundFrame f{};
    f.drive = 0.8f;
    f.presence = 1.0f;
    f.bass = f.mid = f.treble = f.vol = 1.0f;
    f.bassAtt = f.midAtt = f.trebleAtt = f.volAtt = 1.0f;
    f.sub = f.subAtt = f.midHigh = f.midHighAtt = 1.0f;
    f.flux = f.fluxLow = f.fluxMid = f.fluxHigh = f.hfc = 1.0f;
    for (float& e : f.eq) e = 1.0f;
    return f;
}

// "style|input|field" -> value, for every field the DNA moved off its default after two seconds of the input.
std::map<std::string, float> rest() {
    std::map<std::string, float> out;
    const SceneParams defaults;
    float base[SceneParams::kFieldCount];
    defaults.toWire(base);
    for (const std::string& id : catalogue::allIds()) {
        const StyleDna dna = buildStyleDna(id, 0, StyleTraits{catalogue::spinRate(id), catalogue::isShaderStyle(id)});
        for (int input = 0; input < 2; ++input) {
            ReactionEngine e;
            e.reset();
            for (int i = 0; i < dna.count; ++i) e.routes[static_cast<size_t>(i)] = dna.routes[static_cast<size_t>(i)];
            const GeodeSoundFrame f = input == 0 ? GeodeSoundFrame{} : typical();
            for (int n = 0; n < 120; ++n) e.tick(f, 1.0f / 60.0f);
            SceneParams p;
            e.apply(p);
            float wire[SceneParams::kFieldCount];
            p.toWire(wire);
            for (int s = 0; s < SceneParams::kFieldCount; ++s) {
                if (std::fabs(wire[s] - base[s]) < 1e-6f) continue;
                out[id + (input == 0 ? "|silence|" : "|typical|") + SceneParams::fieldNames()[static_cast<size_t>(s)]] = wire[s];
            }
        }
    }
    return out;
}

}  // namespace

int main(int argc, char** argv) {
    if (argc == 3 && std::string(argv[1]) == "--write") {
        std::ofstream o(argv[2]);
        o.precision(9);
        for (const auto& [key, value] : rest()) o << key << '|' << value << '\n';
        return 0;
    }
    if (argc != 2) {
        std::printf("usage: dna_rest_test FIXTURE | --write FIXTURE\n");
        return 2;
    }
    std::map<std::string, float> want;
    std::ifstream in(argv[1]);
    std::string line;
    while (std::getline(in, line)) {
        const size_t bar = line.rfind('|');
        if (bar == std::string::npos) continue;
        want[line.substr(0, bar)] = std::stof(line.substr(bar + 1));
    }
    if (want.empty()) {
        std::printf("FAIL: no fixture read from %s\n", argv[1]);
        return 1;
    }
    const std::map<std::string, float> got = rest();
    for (const auto& [key, value] : want) {
        const auto it = got.find(key);
        const float now = it == got.end() ? NAN : it->second;
        if (!(std::fabs(now - value) <= 1e-4f * std::max(1.0f, std::fabs(value)))) {
            std::printf("FAIL: %s rests at %g, main %g\n", key.c_str(), static_cast<double>(now), static_cast<double>(value));
            ++failures;
        }
    }
    for (const auto& [key, value] : got) {
        if (!want.count(key)) {
            std::printf("FAIL: %s rests at %g, main left it at its default\n", key.c_str(), static_cast<double>(value));
            ++failures;
        }
    }
    if (failures) {
        std::printf("dna_rest_test: %d failure(s)\n", failures);
        return 1;
    }
    std::printf("dna_rest_test: ok (%zu resting fields)\n", got.size());
    return 0;
}
