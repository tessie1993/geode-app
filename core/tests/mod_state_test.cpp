// Host-side checks for the modulation the app holds while it runs (core/viz/modulation/ModState, api/geode_mod_state_api.cpp):
// a panel event applies the same rules as the document's own edits, the routes go back to Auto when none is the
// user's, the keep set is normalised and toggled, and the hand mask and the keep set reach the process-wide
// setters. geode_hand_set and geode_director_keep_set are recorded here instead of reaching a director.
// Built and run by CI (.github/workflows/native-host-tests.yml, "Modulation document host tests"); no GL.
#include <cstdio>
#include <optional>
#include <string>
#include <vector>

#include "api/geode_modulation_api.h"
#include "viz/params/Config.hpp"
#include "viz/modulation/ModDocument.hpp"
#include "viz/modulation/ModState.hpp"
#include "viz/panel/ParamRandomizer.hpp"
#include "viz/modulation/Reactions.hpp"

using namespace geode::viz;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

struct HandPush {
    unsigned mask;
    int user;
};

std::vector<HandPush> handPushes;
std::vector<std::string> keepPushes;

// A text the C ABI hands out, in full.
std::string textOf(int which) {
    const int need = geode_mod_state_text(which, nullptr, 0);
    std::vector<char> out(static_cast<size_t>(need) + 1);
    geode_mod_state_text(which, out.data(), need + 1);
    return std::string(out.data());
}

std::string matrixEdit(const std::string& matrix, int op, int index, int field, float value) {
    const int need = geode_mod_matrix_edit(matrix.c_str(), op, index, field, value, nullptr, 0);
    std::vector<char> out(static_cast<size_t>(need) + 1);
    geode_mod_matrix_edit(matrix.c_str(), op, index, field, value, out.data(), need + 1);
    return std::string(out.data());
}

void aLoadHoldsTheSavedTextsAsTheyAre() {
    modstate::ModState state;
    state.load("", "", std::nullopt, GEODE_HAND_ALL);
    check(state.matrix().empty(), "nothing saved holds nothing");
    state.load(R"([{"enabled":true,"target":"ZOOM"}])", "", std::nullopt, GEODE_HAND_ALL);
    check(state.matrix().find("\"matrix\":1") != std::string::npos && state.matrix().find("\"dest\":\"ZOOM\"") != std::string::npos,
          "waves saved before the matrix are held converted");
    check(!state.reactions().has_value(), "no saved routes: Auto");
    check(state.hand().mask == 0u && !state.hand().user, "Auto holds no mask, whatever was saved");

    state.load("", "", std::string("reactions/2"), GEODE_HAND_ALL);
    check(state.reactions() == std::optional<std::string>("reactions/2"), "the user's routes are held");
    check(state.hand().mask == GEODE_HAND_ALL && state.hand().user, "the user's routes keep their mask");
}

// A list the retired Moments page saved (a mask of moment bits alone, no GEODE_HAND_UNCLAIMED) loads as Auto: the
// style's routes play, its own routes are gone from what is held and saved next, its Song events stay.
void aRetiredMomentsListLoadsAsAuto() {
    const std::string moments = "reactions/2\ntrue|KICK|ZOOM|FOLLOW|0.3|LINEAR|0.05|0.3\nrow|KICK|true";
    modstate::ModState state;
    state.load("", "", moments, 1u);
    check(!state.hand().user && state.hand().mask == 0u, "the style's routes play");
    check(state.reactions() == std::optional<std::string>("reactions/2\nroutes|auto\nrow|KICK|true"),
          "the Song events are held without the Moments routes: " + state.reactions().value_or("(none)"));

    state.load("", "", std::string("reactions/2\ntrue|KICK|ZOOM|FOLLOW|0.3|LINEAR|0.05|0.3"), 1u);
    check(!state.reactions().has_value() && !state.hand().user, "with no Song events nothing is left: Auto");
}

void anEventAppliesTheDocumentsOwnEdit() {
    modstate::ModState state;
    state.load("", "", std::nullopt, 0u);
    state.editMatrix(GEODE_MATRIX_EDIT_LFO_SET, 1, GEODE_MATRIX_LFO_HZ, 999.0f);
    check(state.matrix() == matrixEdit("", GEODE_MATRIX_EDIT_LFO_SET, 1, GEODE_MATRIX_LFO_HZ, 999.0f),
          "a matrix event is geode_mod_matrix_edit's edit");
    const std::string before = state.matrix();
    state.editMatrix(GEODE_MATRIX_EDIT_LFO_SET, 99, GEODE_MATRIX_LFO_HZ, 2.0f);
    check(state.matrix() == before, "an unknown LFO changes nothing");
    state.loadMatrix("");
    check(state.matrix().empty(), "nothing put back holds nothing");
    state.loadMatrix(before);
    check(state.matrix() == before, "a matrix put back is held as it was");
}

void reactionEventsMakeTheListTheUsersAndClearToAuto() {
    const StyleDna none{};
    modstate::ModState state;
    state.load("", "", std::nullopt, 0u);
    state.editReactions(none, static_cast<int>(ReactionEdit::RouteAdd), 0, 0, 0.0f);
    check(state.reactions().has_value() && !state.reactions()->empty(), "adding a route makes a list of the user's");
    check(state.hand().user && state.hand().mask == hand::kAll, "a list of the user's owns the matrix");

    ModDocument doc;
    doc.editReactions(none, static_cast<int>(ReactionEdit::RouteAdd), 0, 0, 0.0f);
    check(*state.reactions() == doc.reactionsText(), "the event is the document's edit");

    state.editReactions(none, -1, 0, 0, 0.0f);
    check(*state.reactions() == doc.reactionsText(), "an edit that names nothing changes nothing");

    state.editReactions(none, static_cast<int>(ReactionEdit::Clear), 0, 0, 0.0f);
    check(!state.reactions().has_value() && state.hand().mask == 0u && !state.hand().user, "clearing is Auto again, no mask");
}

void theKeepSetIsNormalisedAndToggled() {
    const std::string key = randomizer::rolledKeys().front().key;
    modstate::ModState state;
    state.loadKeep(key + "\nno_such_control\n#PRO\n" + key);
    check(state.keep() == key + "\n", "a saved keep set is held normalised");
    state.toggleKeep(key);
    check(state.keep().empty(), "a tap on a kept control lets it go");
    state.toggleKeep("#LOOK");
    check(state.keep() == "#LOOK\n", "a tap on a category keeps it");
    state.toggleKeep("no_such_control");
    check(state.keep() == "#LOOK\n", "a tap on an unknown key changes nothing");
}

void theAbiHoldsOneStateAndPushesItsSetters() {
    handPushes.clear();
    keepPushes.clear();
    geode_mod_state_load("", "", nullptr, GEODE_HAND_ALL);
    check(handPushes.size() == 1 && handPushes[0].mask == 0u && handPushes[0].user == 0, "a load with no routes pushes Auto");
    check(textOf(GEODE_MOD_STATE_REACTIONS).empty() && geode_mod_state_hand_mask() == 0u, "Auto reads as no routes, no mask");

    geode_mod_state_load("", "", "reactions/2", GEODE_HAND_ALL);
    check(handPushes.size() == 2 && handPushes[1].mask == GEODE_HAND_ALL && handPushes[1].user == 1,
          "a load with routes pushes their mask");
    check(textOf(GEODE_MOD_STATE_REACTIONS) == "reactions/2" && geode_mod_state_hand_mask() == GEODE_HAND_ALL,
          "the routes read back");

    geode_mod_state_matrix_edit(GEODE_MATRIX_EDIT_ENV_SET, 0, GEODE_MATRIX_ENV_HOLD, 0.25f);
    const std::string held = matrixEdit("", GEODE_MATRIX_EDIT_ENV_SET, 0, GEODE_MATRIX_ENV_HOLD, 0.25f);
    check(textOf(GEODE_MOD_STATE_LFOS) == held, "a matrix event reads back as the edit");
    geode_mod_state_matrix_edit(GEODE_MATRIX_EDIT_ROUTE_ADD, 0, 0, 1.0f);
    check(textOf(GEODE_MOD_STATE_LFOS) == matrixEdit(held, GEODE_MATRIX_EDIT_ROUTE_ADD, 0, 0, 1.0f), "events build on what is held");
    check(textOf(GEODE_MOD_STATE_ADSRS).empty(), "envelopes live in the matrix");

    const std::string key = randomizer::rolledKeys().front().key;
    geode_mod_state_keep_load((key + "\n#NOPE\n").c_str());
    check(textOf(GEODE_MOD_STATE_KEEP) == key + "\n", "the saved keep set reads back normalised");
    check(keepPushes.size() == 1 && keepPushes[0] == key + "\n", "the director gets the keep set at load");
    geode_mod_state_keep_toggle(key.c_str());
    check(textOf(GEODE_MOD_STATE_KEEP).empty(), "a Keep tap reads back");
    check(keepPushes.size() == 2 && keepPushes[1].empty(), "the director gets the set after a tap");
    geode_mod_state_keep_toggle(nullptr);
    check(keepPushes.size() == 3 && keepPushes[2].empty(), "a tap on nothing keeps the set as it was");

    check(textOf(99).empty(), "an unknown text reads empty");
    char shortBuffer[4] = {'x', 'x', 'x', 'x'};
    const int need = geode_mod_state_text(GEODE_MOD_STATE_LFOS, shortBuffer, 4);
    check(need == static_cast<int>(textOf(GEODE_MOD_STATE_LFOS).size()) && shortBuffer[3] == '\0',
          "a short buffer gets what fits and the length");
}

}  // namespace

// The process-wide setters, recorded.
extern "C" void geode_hand_set(unsigned mask, int has_user) { handPushes.push_back({mask, has_user}); }
extern "C" void geode_director_keep_set(const char* keys) { keepPushes.emplace_back(keys ? keys : ""); }

int main() {
    aLoadHoldsTheSavedTextsAsTheyAre();
    aRetiredMomentsListLoadsAsAuto();
    anEventAppliesTheDocumentsOwnEdit();
    reactionEventsMakeTheListTheUsersAndClearToAuto();
    theKeepSetIsNormalisedAndToggled();
    theAbiHoldsOneStateAndPushesItsSetters();
    if (failures) {
        std::printf("%d modulation state check(s) failed\n", failures);
        return 1;
    }
    std::printf("modulation state checks passed\n");
    return 0;
}
