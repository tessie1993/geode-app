#pragma once

#include <optional>
#include <string>
#include <vector>

// The Presets list's rules, ported from Kotlin model/PresetShelf.kt (PresetFilter, PresetFiltering): which
// filter chips show, which rows a chip leaves and in what order, and the one row that gets the check. The
// list never needs the look itself, only what decides which rows show and with which marks; the page builds
// the entries (forThisStyle is worked out by the page, since the style families live in the catalogue;
// onStage says the stage shows this preset's look right now). Host-tested in core/tests/shell_lists_test.cpp.
namespace geode::shell {

struct PresetEntry {
    std::string name;
    std::string sceneId;
    bool builtIn = false;
    std::string folder;
    bool forThisStyle = false;
    bool onStage = false;
    bool locked = false;  // its style is one this person may not keep
};

// One filter chip: a shelf, or one of the user's folders (name set).
struct PresetFilter {
    enum class Kind { All, ThisStyle, Mine, BuiltIn, Folder };
    Kind kind = Kind::All;
    std::string name;
    bool operator==(const PresetFilter& o) const { return kind == o.kind && name == o.name; }
};

// The chips in order: the four shelves, then the user's folders as the store lists them (blank ones dropped,
// each once). (PresetFiltering.filters)
std::vector<PresetFilter> presetFilters(const std::vector<std::string>& folders);

// The rows the filter leaves, as indices into `entries`, in list order: the user's own first, then the
// built-ins, those made for the style on stage ahead of the rest; a name shows once (its first row), and
// rows of equal rank keep their order (Kotlin's sortedWith is stable). (PresetFiltering.apply)
std::vector<int> presetApply(const std::vector<PresetEntry>& entries, const PresetFilter& filter);

// The built-ins of one other style: the page draws them as one picture with their number.
struct PresetGroup {
    std::string sceneId;
    bool locked = false;
    std::vector<int> rows;
};

// The page as it is drawn, in this order: the built-ins made for the style on stage (names), the user's own (pictures),
// then every other style that has built-ins (a picture each). Rows are indices into the entries.
struct PresetSections {
    std::vector<int> forStyle;
    std::vector<int> mine;
    std::vector<PresetGroup> styles;
};

// The rows the filter leaves (presetApply), sorted into the page's sections. The styles stand in the entries' order,
// the ones the person may keep before the locked ones, since a list that starts on what cannot be used reads as
// a list of nothing. openStyle ("" for none) is the style whose presets are open among the others: it stays there after
// one of them has put it on stage, so the list does not move under the finger.
PresetSections presetSections(const std::vector<PresetEntry>& entries, const PresetFilter& filter,
                              const std::string& openStyle);

// The one row that gets the check, as an index into `entries`, or -1: the preset the user last tapped wins
// while the stage still shows its look; otherwise the first preset whose look the stage shows. -1 when none
// is on stage. (PresetFiltering.applied)
int presetApplied(const std::vector<PresetEntry>& entries, const std::optional<std::string>& lastTapped);

}  // namespace geode::shell
