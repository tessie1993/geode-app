// Host test of each style's energy (viz/director/StyleEnergy), what Auto matches the music's energy by.
//
//   style_energy_test core/tests/style_energy.txt             checks, including text() against the table
//   style_energy_test --update [core/tests/style_energy.txt]  rewrites the table after a deliberate change
//
// The table is the one place the tags are read: every catalogue style once, its tier and its energy.
#include <cstdio>
#include <cstring>
#include <fstream>
#include <map>
#include <set>
#include <sstream>
#include <string>
#include <vector>

#include "viz/director/StyleEnergy.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"

namespace catalogue = geode::viz::catalogue;
namespace energy = geode::viz::style_energy;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL %s\n", what.c_str());
        ++failures;
    }
}

std::vector<std::string> lines(const std::string& text) {
    std::vector<std::string> out;
    std::istringstream in(text);
    for (std::string line; std::getline(in, line);) out.push_back(line);
    return out;
}

// Every style is tagged, once, in the catalogue's order, and the table says what native derives.
void everyStyleIsTaggedAsTheTableSays(const char* path) {
    std::ifstream in(path, std::ios::binary);
    check(in.good(), std::string("the table is at ") + path);
    std::stringstream buf;
    buf << in.rdbuf();
    const std::vector<std::string> want = lines(buf.str());
    const std::vector<std::string> got = lines(energy::text());
    const auto& ids = catalogue::allIds();
    check(got.size() == ids.size(), "a row per catalogue style");
    std::set<std::string> seen;
    for (size_t i = 0; i < got.size() && i < ids.size(); ++i) {
        const std::string id = got[i].substr(0, got[i].find('|'));
        check(id == ids[i], "row " + std::to_string(i + 1) + " is " + ids[i]);
        check(seen.insert(id).second, id + " is tagged once");
    }
    check(want.size() == got.size(), "the table has " + std::to_string(got.size()) + " rows (it has " + std::to_string(want.size()) + ")");
    for (size_t i = 0; i < want.size() && i < got.size(); ++i) {
        if (want[i] != got[i]) {
            check(false, "row " + std::to_string(i + 1) + ": table [" + want[i] + "] native [" + got[i] +
                             "]; after a deliberate change run style_energy_test --update " + path);
            return;
        }
    }
}

// The tags spread over all three tiers, and agree with the energy each row carries.
void theTiersSpread() {
    std::map<energy::Tier, int> count;
    for (const std::string& id : catalogue::allIds()) {
        const float e = energy::of(id);
        check(e >= 0.0f && e <= 1.0f, id + " is 0..1");
        ++count[energy::tierOf(e)];
    }
    const int n = static_cast<int>(catalogue::allIds().size());
    for (const energy::Tier t : {energy::Tier::Calm, energy::Tier::Medium, energy::Tier::Intense}) {
        check(count[t] * 8 >= n, std::string("at least an eighth of the styles are ") + energy::name(t) + " (" + std::to_string(count[t]) + ")");
    }
    check(energy::tierOf(0.39f) == energy::Tier::Calm && energy::tierOf(0.4f) == energy::Tier::Medium &&
              energy::tierOf(0.6f) == energy::Tier::Intense,
          "the tiers' edges");
    check(energy::of("no_such_style") == 0.5f, "an unknown id is medium");
    check(energy::of("water") == energy::of(catalogue::kPool), "a retired id is the style that replaced it");
}

// The words and the data agree with what a viewer would say: a storm runs hotter than a veil, and its family's
// rest, and the group a style is in sets where it starts.
void theDerivationReadsTheCatalogue() {
    check(energy::of("nebula_storm") > energy::of("nebula_veil") + 0.2f, "a nebula's storm is hotter than its veil");
    check(energy::of("acid_mosh") > energy::of("acid_well"), "acid's overdriven mosh is hotter than its slow well");
    check(energy::of("fluid_neon") > energy::of("fluid_lava"), "fluid's neon is hotter than its slow lava");
    check(energy::of("silk_curl") > energy::of("silk_hyper"), "silk's fast curl is hotter than its slow hyper");
    check(energy::of("lucid_vortex") > energy::of("lucid_weave"), "a fast spin lifts a style");
    check(energy::tierOf(energy::of("aurora")) == energy::Tier::Calm && energy::tierOf(energy::of("outrun_drive")) == energy::Tier::Intense,
          "an aurora is calm, an outrun drive intense");
}

// The weighting: near the music's energy is likelier, far is never impossible, and with no music asked nothing moves.
void theWeightLeansWithoutFiltering() {
    check(energy::weight(0.1f, -1.0f, 1.0f) == 1.0f && energy::weight(0.9f, 0.9f, 0.0f) == 1.0f, "no target or no strength: every style 1");
    check(energy::weight(0.9f, 0.9f, 0.7f) > 0.99f, "on the target: 1");
    const float far = energy::weight(0.1f, 0.9f, 0.7f);
    check(far > 0.3f && far < 0.4f, "far from it: down to the floor, never 0 (" + std::to_string(far) + ")");
    check(energy::weight(0.1f, 0.9f, 1.0f) > 0.0f, "at full strength still drawable");
    check(energy::weight(0.7f, 0.9f, 0.7f) > energy::weight(0.5f, 0.9f, 0.7f), "nearer is heavier");
    const energy::Lean off;
    check(!off.on() && off.weightOf("aurora") == 1.0f, "a lean with no target weighs nothing");
}

}  // namespace

int main(int argc, char** argv) {
    if (argc >= 2 && std::strcmp(argv[1], "--update") == 0) {
        const char* path = argc > 2 ? argv[2] : "core/tests/style_energy.txt";
        std::ofstream(path, std::ios::binary) << energy::text();
        std::printf("wrote %s\n", path);
        return 0;
    }
    everyStyleIsTaggedAsTheTableSays(argc > 1 ? argv[1] : "core/tests/style_energy.txt");
    theTiersSpread();
    theDerivationReadsTheCatalogue();
    theWeightLeansWithoutFiltering();
    if (failures != 0) {
        std::printf("%d style energy check(s) failed\n", failures);
        return 1;
    }
    std::printf("style_energy_test: all checks passed\n");
    return 0;
}
