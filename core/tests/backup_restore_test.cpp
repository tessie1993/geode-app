// Host-side checks for the backup's migration and restore decisions (core/backup): old backups still restoring, version 1
// and 2, whatever they hold that no build reads any more, and the restore plan (which sections, which
// files, which prefs keys are removed and written, what the phone keeps).
//
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/backup_restore_test.cpp core/backup/*.cpp
//     core/util/Json.cpp -o backup_restore_test && ./backup_restore_test
#include <algorithm>
#include <cstdio>
#include <map>
#include <string>
#include <vector>

#include "backup/Backup.hpp"

using namespace geode::backup;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

PrefEntry text(const std::string& key, const std::string& v) {
    PrefEntry e{key, {}};
    e.value.type = PrefType::String;
    e.value.text = v;
    return e;
}
PrefEntry flag(const std::string& key, bool v) {
    PrefEntry e{key, {}};
    e.value.type = PrefType::Boolean;
    e.value.flag = v;
    return e;
}
PrefEntry number(const std::string& key, int64_t n) {
    PrefEntry e{key, {}};
    e.value.type = PrefType::Int;
    e.value.integer = n;
    return e;
}

std::string prefsText(const std::vector<PrefEntry>& v) {
    std::string out;
    encodePrefs(v, out);
    return out;
}

bool has(const std::vector<PrefEntry>& v, const std::string& key) {
    return std::any_of(v.begin(), v.end(), [&](const PrefEntry& e) { return e.key == key; });
}

std::string manifestOf(int version, const std::vector<std::string>& sections, const std::vector<EntryRecord>& entries) {
    Manifest m;
    m.format = kFormatId;
    m.version = version;
    m.appVersionCode = 20;
    m.createdAtMs = 5;
    m.sections = sections;
    m.entries = entries;
    return encodeManifest(m);
}

// Every key of geode-prefs an older build wrote and none reads now, as such a build backed them up.
std::vector<PrefEntry> retiredKeys() {
    return {text("macro_bank", "bank"),    text("macro_knobs", "k"),         text("macro_locks", "ml"),  text("macro_presets", "mp"),
            text("lfos", "l"),             text("adsrs", "a"),               text("reactions", "r"),     number("reactions_hand", 2),
            flag("reactions_unread", true), text("palette_stack", "ps"),     text("customize_layer", "cl"),
            text("customize_open_groups", "g"), text("customize_tab", "MOTION"), number("gui_knob_size", 1)};
}

std::vector<PrefEntry> with(std::vector<PrefEntry> v, const PrefEntry& e) {
    v.push_back(e);
    return v;
}

const std::string kOldPrefs = prefsText(with(retiredKeys(), flag("gui_reduced_motion", true)));
const std::string kOldViz = prefsText({text("live_state", "{}"), text("style_knobs", "k"), text("transition_id", "melt"),
                                       number("transition_duration_sec", 2), text("look", "{\"scene\":\"bloom\"}")});

// A backup of every kind of file an older build wrote, version 1 with all keys in Settings' file, version 2 with
// Creative's in a slice of their own.
std::vector<EntryRecord> oldEntries(int version) {
    std::vector<EntryRecord> e = {{"presets/a.json", 3, "aa"},   {"palettes/p.json", 3, "ab"},   {"prefs/geode-prefs.json", 10, "bb"},
                                  {"prefs/geode-viz.json", 5, "bc"}, {"prefs/geode-mod.json", 6, "cc"}};
    if (version == 2) e.push_back({"prefs/creative/geode-prefs.json", 7, "cd"});
    return e;
}

void migration() {
    for (const int version : {1, 2}) {
        const std::string at = " (version " + std::to_string(version) + ")";
        const std::vector<EntryRecord> entries = oldEntries(version);
        const FinishResult r = finishUnpack(manifestOf(version, {"settings", "creative"}, entries),
                                            {{"prefs/geode-prefs.json", kOldPrefs}, {"prefs/geode-viz.json", kOldViz}});
        check(r.failure.ok(), "an old backup opens, its retired files unread" + at);
        check(r.manifest.version == 2 && r.manifest.entries == entries, "walks up to the current version, its files as they were" + at);
        check(r.writes.empty(), "nothing is rewritten" + at);
        check(r.sections == std::vector<std::string>({"settings", "creative"}) && r.createdAtMs == 5 && r.appVersionCode == 20,
              "the preview" + at);
    }
    // A listed prefs file that is not readable as prefs.
    check(finishUnpack(manifestOf(1, {"settings"}, {{"prefs/geode-prefs.json", 10, "bb"}}), {{"prefs/geode-prefs.json", "not json"}})
                  .failure.problem == Problem::Damaged,
          "a damaged prefs file is damage");
    // An older backup may carry a file the current allowlist refuses: refused after migration, as before.
    const FinishResult odd = finishUnpack(manifestOf(1, {"settings"}, {{"visuals-v2/x.json", 1, "dd"}}), {});
    check(odd.failure.problem == Problem::UnsafePath, "version 1 paths are checked against today's allowlist");
    // Version 1 with every old directory still restores.
    const FinishResult old = finishUnpack(
        manifestOf(1, {"creative"}, {{"editor/a.json", 1, "x"}, {"project-takes/t.json", 1, "x"}, {"templates/t.json", 1, "x"}}), {});
    check(old.failure.ok(), "old creative directories still restore");
    // Version 0 and a manifest the unpack never saw.
    check(finishUnpack("{\"format\":\"muzviz-backup\",\"version\":0}", {}).failure.problem == Problem::Damaged, "version 0");
    check(finishUnpack("nope", {}).failure.problem == Problem::NotABackup, "not a manifest");
}

RestoreRequest base() {
    RestoreRequest r;
    r.hasStaged = true;
    r.stagedSections = {"settings", "creative", "music"};
    r.requested = {"settings", "creative", "music"};
    r.stagedPrefs = {{"prefs/geode-prefs.json", prefsText({flag("gui_reduced_motion", true), flag("gui_tutorial_seen", true)})}};
    r.currentKeys = {{"geode-prefs", {"gui_reduced_motion", "gui_tutorial_seen", "macro_bank", "lfos", "perf_fps_cap", "other"}}};
    return r;
}

const SectionRestore* find(const RestorePlan& p, const std::string& id) {
    for (const auto& s : p.sections) {
        if (s.id == id) return &s;
    }
    return nullptr;
}

void restore() {
    check(planRestore(RestoreRequest{}).failure.problem == Problem::IoFailed, "nothing staged");
    RestoreRequest req = base();
    const RestorePlan plan = planRestore(req);
    check(plan.failure.ok() && plan.sections.size() == 3, "three sections in order");
    check(plan.sections[0].id == "settings" && plan.sections[1].id == "creative" && plan.sections[2].id == "music",
          "sections in layout order");
    const SectionRestore* settings = find(plan, "settings");
    const SectionRestore* creative = find(plan, "creative");
    check(settings && creative, "settings and creative planned");
    check(settings->targets.empty() && settings->prefs.size() == 1 && settings->prefs[0].file == "geode-prefs", "settings has no files, one staged prefs file");
    const PrefsRestore& sp = settings->prefs[0];
    check(has(sp.put, "gui_reduced_motion") && !has(sp.put, "gui_tutorial_seen"), "settings writes its keys, never a device-local one");
    check(std::find(sp.removeKeys.begin(), sp.removeKeys.end(), "gui_reduced_motion") != sp.removeKeys.end() &&
              std::find(sp.removeKeys.begin(), sp.removeKeys.end(), "other") != sp.removeKeys.end(),
          "settings removes its present keys first");
    for (const char* kept : {"gui_tutorial_seen", "macro_bank", "lfos", "perf_fps_cap"}) {
        check(std::find(sp.removeKeys.begin(), sp.removeKeys.end(), kept) == sp.removeKeys.end(), std::string("settings leaves ") + kept);
    }
    check(creative->prefs.empty(), "creative has no prefs");
    check(creative->targets.size() == 6 && creative->targets[0] == "presets" && creative->ensureDirs == creative->targets, "creative's directories");
    check(creative->carryOver.empty(), "no cache under creative");
    const SectionRestore* music = find(plan, "music");
    check(music->targets == std::vector<std::string>({"music-playlists", "smart-playlists", "library.json", "history.json"}) &&
              music->ensureDirs.size() == 2 && music->prefs.empty(),
          "music: dirs then files, only the dirs are re-created, favourites file not staged");

    // Only what was asked for and staged.
    req.requested = {"creative", "bogus"};
    req.stagedSections = {"settings", "creative"};
    RestorePlan some = planRestore(req);
    check(some.failure.ok() && some.sections.size() == 1 && some.sections[0].id == "creative", "only requested sections");
    req.requested = {"music", "settings"};
    some = planRestore(req);
    check(some.sections.size() == 1 && some.sections[0].id == "settings", "a section the backup lacks is skipped");
    req.requested = {};
    check(planRestore(req).sections.empty(), "nothing asked, nothing planned");

    // A staged prefs file that is not there leaves the phone's keys alone.
    RestoreRequest absent = base();
    absent.stagedPrefs.clear();
    const RestorePlan a = planRestore(absent);
    check(find(a, "settings")->prefs.empty(), "an absent file is skipped, so no key is removed");
    // A staged prefs file that no longer decodes stops the whole plan, before any file moves.
    RestoreRequest broken = base();
    broken.stagedPrefs["prefs/geode-prefs.json"] = "not json";
    const RestorePlan b = planRestore(broken);
    check(b.failure.problem == Problem::Damaged && b.sections.empty(), "damaged staged prefs: nothing is planned");
    // Every Settings file in order.
    RestoreRequest all = base();
    all.requested = {"settings"};
    const auto sections = layout();  // held: a range-for over a temporary's member dangles
    for (const auto& info : sections[0].prefsEntries) all.stagedPrefs[info.path] = "{}";
    const RestorePlan s = planRestore(all);
    check(s.sections[0].prefs.size() == 6 && s.sections[0].prefs[5].file == "geode-background", "settings' six files in order");
    // A key the phone has in a device-local slot is never removed even when the backup holds a value for it.
    RestoreRequest local = base();
    local.requested = {"settings"};
    local.stagedPrefs["prefs/geode-prefs.json"] = prefsText({flag("gui_tutorial_seen", false), number("perf_fps_cap", 30)});
    const RestorePlan l = planRestore(local);
    check(l.sections[0].prefs[0].put.empty(), "device-local values in a backup are ignored");
    // An older backup's keys and files that no build reads: ignored, and what this phone still holds of them stays.
    RestoreRequest old = base();
    old.stagedPrefs = {{"prefs/geode-prefs.json", kOldPrefs},
                       {"prefs/geode-viz.json", kOldViz},
                       {"prefs/creative/geode-prefs.json", "not json"},
                       {"prefs/geode-mod.json", "not json"}};
    old.currentKeys["geode-viz"] = {"look", "live_state", "style_knobs", "transition_id", "transition_duration_sec"};
    const RestorePlan o = planRestore(old);
    check(o.failure.ok() && find(o, "creative")->prefs.empty() && find(o, "settings")->prefs.size() == 2, "an older backup restores without its retired files");
    if (!o.failure.ok() || find(o, "settings")->prefs.size() != 2) return;
    const PrefsRestore& general = find(o, "settings")->prefs[0];
    const PrefsRestore& viz = find(o, "settings")->prefs[1];
    check(general.put.size() == 1 && general.put[0].key == "gui_reduced_motion", "of its settings only the live ones are written");
    check(viz.file == "geode-viz" && viz.put.size() == 2 && has(viz.put, "look") && has(viz.put, "live_state"), "and of the visuals' the look, old and new");
    check(viz.removeKeys == std::vector<std::string>({"look", "live_state"}), "in place of this phone's own");
}

}  // namespace

int main() {
    migration();
    restore();
    if (failures == 0) std::printf("backup_restore_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
