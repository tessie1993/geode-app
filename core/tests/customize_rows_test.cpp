// Host-side checks for what Customize draws (core/viz/panel/CustomizeRows, PanelText, StyleNames): every control the
// map places draws as one widget over a live param its meta row names, hides where the panel hid it, and carries
// the range, default, unit and steps the shell used to hold; the panel's own words cross as ids. Built and run by CI
// (.github/workflows/native-host-tests.yml, "Customize rows host tests"); no GL.
#include <algorithm>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <map>
#include <set>
#include <sstream>
#include <string>
#include <vector>

#include "api/geode_api.h"
#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/panel/CustomizeMap.hpp"
#include "viz/panel/CustomizeRows.hpp"
#include "viz/panel/PanelText.hpp"
#include "viz/styles/catalogue/StyleNames.hpp"

using namespace geode::viz;

namespace {

int failures = 0;

// What parts a word's id from what fills it (viz/panel/PanelText `ref`).
const std::string kUnit = "\x1f";

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

std::vector<std::string> split(const std::string& line, char by) {
    std::vector<std::string> out;
    std::string cell;
    std::istringstream in(line);
    while (std::getline(in, cell, by)) out.push_back(cell);
    if (!line.empty() && line.back() == by) out.emplace_back();
    return out;
}

std::vector<std::vector<std::string>> rowsOf(const std::string& keys, const SceneParams& p, const customize::RowContext& ctx) {
    std::vector<std::vector<std::string>> out;
    std::istringstream lines(customize::rows(keys, p, ctx));
    for (std::string line; std::getline(lines, line);) out.push_back(split(line, '|'));
    return out;
}

const std::vector<std::string>* rowFor(const std::vector<std::vector<std::string>>& rows, const std::string& type, const std::string& key) {
    for (const auto& r : rows) {
        if (r.size() > 1 && r[0] == type && r[1] == key) return &r;
    }
    return nullptr;
}

customize::RowContext on(const std::string& styleId) {
    customize::RowContext ctx;
    ctx.styleId = styleId;
    return ctx;
}

// The map and this table name the same controls, and each control's field is a live row its meta labels.
void everyPlacedControlHasOneWidget() {
    std::set<std::string> placed;
    for (const auto& section : customize::sections()) placed.insert(section.controls.begin(), section.controls.end());
    std::set<std::string> drawn;
    for (const auto& c : customize::controls()) {
        check(drawn.insert(c.key).second, std::string("one widget per control: ") + c.key);
        check(placed.count(c.key) == 1, std::string("a drawn control is placed: ") + c.key);
        if (c.widget == customize::Widget::Piece) {
            check(c.label != nullptr && (std::strlen(c.label) == 0 || panel::has(c.label)),
                  std::string("a piece's words are a PanelText id: ") + c.key);
            continue;
        }
        const int slot = SceneParams::slotOf(c.field);
        check(slot >= 0 && !SceneParams::retired(static_cast<ParamSlot>(slot)), std::string("a live field: ") + c.field);
        if (slot >= 0) {
            check(std::strcmp(SceneParams::meta(static_cast<ParamSlot>(slot)).label, c.key) == 0,
                  std::string(c.key) + " is the meta label of " + c.field);
        }
    }
    for (const auto& key : placed) check(drawn.count(key) == 1, "a placed control draws: " + key);
}

void slidersCarryTheirRangeDefaultUnitAndSteps() {
    const SceneParams p;
    const auto rows = rowsOf("Kaleidoscope\nGlide time\nFundamental (Hz)\nBloom\nSpawn points", p, on(""));
    check(rows.size() == 6 && rows[0][0] == "rows" && rows[0][1] == std::to_string(customize::kRowsVersion), "header and five rows");
    const auto* k = rowFor(rows, "SLIDER", "Kaleidoscope");
    check(k && (*k)[2] == "kaleidoFolds" && (*k)[4] == "1" && (*k)[5] == "1" && (*k)[6] == "16" && (*k)[7] == "1" && (*k)[8] == "-1" &&
              (*k)[9] == "14",
          "Kaleidoscope: 1..16 whole folds, 14 ticks between");
    const auto* g = rowFor(rows, "SLIDER", "Glide time");
    check(g && (*g)[8] == "2", "Glide time reads in seconds");
    const auto* f = rowFor(rows, "SLIDER", "Fundamental (Hz)");
    check(f && (*f)[3] == "Base note (Hz)" && (*f)[7].empty(), "Fundamental: its words, no default");
    const auto* b = rowFor(rows, "SLIDER", "Bloom");
    check(b && (*b)[3] == "Glow" && (*b)[6] == "0.6", "Bloom reads Glow, stops at the bloom cap");
    const auto* s = rowFor(rows, "INT", "Spawn points");
    check(s && s->size() == 7, "Spawn points is a whole-number slider");
}

// Shape › Style: six sliders over the style knobs, 0..1 at 0.5, each with a short tip (shown with Show tips), on a
// style whose shader reads uKnob and nowhere else.
void theStyleKnobsAreOneGroup() {
    const char* const keys[] = {"Pulse", "Texture", "Flow", "Tone", "Build", "Space"};
    const char* const fields[] = {"knobPulse", "knobTexture", "knobFlow", "knobTone", "knobBuild", "knobSpace"};
    const char* const words[] = {"customize_knob_pulse", "customize_knob_texture", "customize_knob_flow",
                                 "customize_knob_tone", "customize_knob_build", "customize_knob_space"};
    std::vector<std::string> placed;
    for (const auto& section : customize::sections()) {
        if (std::string(section.id) == "style_knobs") {
            check(std::string(customize::name(section.category)) == "SHAPE", "the Style group is Shape's");
            placed.assign(section.controls.begin(), section.controls.end());
        }
    }
    check(placed == std::vector<std::string>(std::begin(keys), std::end(keys)), "the Style group holds the six knobs in role order");
    check(customize::sectionTitle("style_knobs") == "Made for this style", "the group says whose controls these are");
    const SceneParams p;
    const std::string list = "Pulse\nTexture\nFlow\nTone\nBuild\nSpace";
    const auto rows = rowsOf(list, p, on("plasma"));
    check(rows.size() == 13, "a slider and a tip per knob on plasma");
    for (int k = 0; k < 6; ++k) {
        const auto* r = rowFor(rows, "SLIDER", keys[k]);
        check(r && (*r)[2] == fields[k] && (*r)[3] == keys[k] && (*r)[4] == "0.5" && (*r)[5] == "0" && (*r)[6] == "1" && (*r)[7] == "0.5",
              std::string(keys[k]) + ": its field, 0..1, at its 0.5 default");
        const auto* tip = rowFor(rows, "HINT", keys[k]);
        check(tip && (*tip)[2] == std::string("id:") + words[k] && panel::has(words[k]) && panel::argCount(words[k]) == 0,
              std::string(keys[k]) + ": a tip by its word");
        check(r && tip && tip == r + 1, std::string(keys[k]) + ": the tip sits under its slider");
    }
    check(rowsOf(list, p, on("silk_web")).size() == 1 && rowsOf(list, p, on("morph_world")).size() == 1,
          "no knob where the style reads none");
    // Only the knobs a style reads: Pool reads Tone alone, the Bulb family every knob but Build, Mandala Dome all but Flow.
    const auto pool = rowsOf(list, p, on("pool"));
    check(pool.size() == 3 && rowFor(pool, "SLIDER", "Tone") && rowFor(pool, "HINT", "Tone"), "Pool shows Tone alone");
    const auto bulb = rowsOf(list, p, on("bulb_glow"));
    check(bulb.size() == 11 && !rowFor(bulb, "SLIDER", "Build") && !rowFor(bulb, "HINT", "Build"), "a Bulb style shows no Build");
    const auto dome = rowsOf(list, p, on("mandala_dome"));
    check(dome.size() == 11 && !rowFor(dome, "SLIDER", "Flow") && rowFor(dome, "SLIDER", "Space"), "Mandala Dome shows no Flow");
}

// Effects › Stylise: the screen effects, each amount then its detail, sliders 0..1 at their defaults (both effects off,
// Dot size in the middle), a tip under each amount and under Edge hue, on every style kind (the composite draws them).
void theScreenEffectsAreOneGroup() {
    const char* const keys[] = {"Edge glow", "Edge hue", "Halftone", "Dot size"};
    const char* const fields[] = {"edgeGlow", "edgeHue", "halftone", "halftoneSize"};
    const char* const labels[] = {"Edge glow", "Edge colour", "Print dots", "Dot size"};
    const char* const defaults[] = {"0", "0", "0", "0.5"};
    const char* const words[] = {"customize_edge_glow", "customize_edge_hue", "customize_halftone", nullptr};
    std::vector<std::string> placed;
    for (const auto& section : customize::sections()) {
        if (std::string(section.id) == "stylise") {
            check(std::string(customize::name(section.category)) == "EFFECTS", "the Stylise group is Effects'");
            placed.assign(section.controls.begin(), section.controls.end());
        }
    }
    check(placed == std::vector<std::string>(std::begin(keys), std::end(keys)), "the Stylise group holds the four, each amount then its detail");
    check(customize::sectionTitle("stylise") == "Stylise", "the group reads Stylise");
    const SceneParams p;
    const std::string list = "Edge glow\nEdge hue\nHalftone\nDot size";
    for (const char* id : {"plasma", "fluid_marble", "cymatics", "silk_web", "morph_world", "life_bug"}) {
        const auto rows = rowsOf(list, p, on(id));
        check(rows.size() == 8, std::string("the header, four sliders and three tips on ") + id);
        for (int k = 0; k < 4; ++k) {
            const auto* r = rowFor(rows, "SLIDER", keys[k]);
            check(r && (*r)[2] == fields[k] && (*r)[3] == labels[k] && (*r)[4] == defaults[k] && (*r)[5] == "0" && (*r)[6] == "1" &&
                      (*r)[7] == defaults[k],
                  std::string(keys[k]) + ": its field, 0..1, at its default on " + id);
            const auto* tip = rowFor(rows, "HINT", keys[k]);
            if (words[k] == nullptr) {
                check(tip == nullptr, std::string(keys[k]) + ": no tip");
                continue;
            }
            check(tip && (*tip)[2] == std::string("id:") + words[k] && panel::has(words[k]) && panel::argCount(words[k]) == 0,
                  std::string(keys[k]) + ": a tip by its word");
            check(r && tip && tip == r + 1, std::string(keys[k]) + ": the tip sits under its slider");
        }
    }
}

void switchesHideWhatTheyGate() {
    SceneParams p;
    const std::string catches = "Catch points\nCatch pull\nCatch radius";
    p.fluidCatchPoints = 0;
    check(!rowFor(rowsOf(catches, p, on("fluid")), "SLIDER", "Catch pull"), "no Catch pull without catch points");
    p.fluidCatchPoints = 2;
    check(rowFor(rowsOf(catches, p, on("fluid")), "SLIDER", "Catch pull") != nullptr, "Catch pull with catch points");

    const std::string liquid = "Flow field on\nFlow strength\nFlow force\nFlow curl";
    p.flowEnabled = false;
    auto rows = rowsOf(liquid, p, on("julia"));
    check(rowFor(rows, "CHECK", "Flow field on") && (*rowFor(rows, "CHECK", "Flow field on"))[3] == "Liquid mode", "Liquid's switch, worded");
    check(!rowFor(rows, "SLIDER", "Flow strength"), "Liquid's sliders hide with Liquid off");
    p.flowEnabled = true;
    check(rowFor(rowsOf(liquid, p, on("julia")), "SLIDER", "Flow curl") != nullptr, "Liquid's sliders with Liquid on");

    p.endlessZoom = false;
    p.flowEnabled = false;
    check(!rowFor(rowsOf("Dive speed", p, on("julia")), "SLIDER", "Dive speed"), "no Dive speed with nothing diving");
    p.flowEnabled = true;
    check(rowFor(rowsOf("Dive speed", p, on("julia")), "SLIDER", "Dive speed") != nullptr, "Liquid dives on any style");

    p.fluidBloom = false;
    check(!rowFor(rowsOf("Fluid glow", p, on("fluid")), "SLIDER", "Fluid glow"), "no glow amount with Fluid's glow off");
    p.fluidSunrays = true;
    check(rowFor(rowsOf("Sunrays weight", p, on("fluid")), "SLIDER", "Sunrays weight") != nullptr, "Sunray strength with sunrays");
}

void theStyleDecidesWhatShows() {
    const SceneParams p;
    check(rowFor(rowsOf("Fluid curl", p, on("fluid")), "SLIDER", "Fluid curl") != nullptr, "Fluid curl on Fluid");
    check(!rowFor(rowsOf("Fluid curl", p, on("julia")), "SLIDER", "Fluid curl"), "no Fluid curl on a shader style");
    check(rowsOf("Geometry", p, on("julia")).size() == 1, "no plate on a shader style");
    for (const char* id : {"cymatics", "chladni_sand", "bessel_drum"}) {
        const auto rows = rowsOf("Geometry", p, on(id));
        const bool held = catalogue::overrideOf(id, "Geometry").has_value();
        check(held ? rowFor(rows, "HINT", "Geometry") != nullptr : rowFor(rows, "CHIPS", "Geometry") != nullptr,
              std::string(id) + ": a held plate is a tip, a free one a pick");
    }
    const auto plate = rowsOf("Geometry", p, on("chladni_sand"));
    const auto* hint = rowFor(plate, "HINT", "Geometry");
    check(hint && (*hint)[2] == std::string("id:customize_shape_held") + kUnit + "Chladni plate", "the tip names its word and the plate");
    // The stack draws on the shader styles; elsewhere the look's palette is one list.
    check(rowFor(rowsOf("Palette", p, on("julia")), "PIECE", "@palette_stack") != nullptr, "the stack on a shader style");
    check(rowFor(rowsOf("Palette", p, on("fluid")), "PIECE", "@palette_list") != nullptr, "the palette list on Fluid");
}

void searchHidesWholePagesAndMatchesWords() {
    const SceneParams p;
    customize::RowContext ctx = on("julia");
    const std::string keys = "Palette\n@waves\n@palette_maker\nReaction DNA";
    auto rows = rowsOf(keys, p, ctx);
    check(rowFor(rows, "PIECE", "@art_palette") && rowFor(rows, "PIECE", "@waves") && rowFor(rows, "PIECE", "@palette_maker") &&
              rowFor(rows, "PIECE", "@personality"),
          "every piece with no search");
    const auto* waves = rowFor(rows, "PIECE", "@waves");
    check(waves && (*waves)[3] == "id:customize_waves" && (*waves)[4] == "id:customize_randomize_waves", "Waves and its button, by word id");
    const auto song = rowsOf("@song_events", p, ctx);
    const auto* events = rowFor(song, "PIECE", "@song_events");
    check(events && (*events)[2] == "@song_events" && (*events)[3] == "id:customize_song_events", "Song events is a piece, worded");
    ctx.query = "pers";
    rows = rowsOf(keys, p, ctx);
    check(!rowFor(rows, "PIECE", "@art_palette") && !rowFor(rows, "PIECE", "@waves") && !rowFor(rows, "PIECE", "@palette_maker"),
          "a search hides the whole pages");
    // The words are the shell's, so the shell matches a search to them: the row is there under any search.
    const auto* personality = rowFor(rows, "PIECE", "@personality");
    check(personality && (*personality)[2] == "Reaction DNA" && (*personality)[3] == "id:customize_personality",
          "Personality stays in the rows, with its lock key and its word");
    ctx.query = "zoom";
    check(rowFor(rowsOf(keys, p, ctx), "PIECE", "@personality") != nullptr, "and under a search that is not its own");
    ctx.query = "pers";
    check(!rowFor(rows, "PIECE", "@palette_stack"), "Palette is not found by 'pers'");
    check(customize::matches("\tpal\t", "Palette") && customize::matches("  ", "") && !customize::matches("Palettes", "Palette") &&
              customize::matches("Look", "Look") && customize::matches(" a b ", "Make a b"),
          "match trims the query, blank matches all, whole query is one substring");
    check(customize::matches(" PAL ", "Palette") && !customize::matches("xyz", "Palette") && customize::matches("", "x"), "case-blind match");
}

void shellSlidersAndNotes() {
    const SceneParams p;
    customize::RowContext ctx = on("");
    check(!rowFor(rowsOf("@transition_length", p, ctx), "SHELL", "Transition length"), "no length without a transition");
    ctx.transition = true;
    const auto length = rowsOf("@transition_length", p, ctx);
    const auto* t = rowFor(length, "SHELL", "Transition length");
    check(t && (*t)[2] == "TRANSITION" && (*t)[4] == "0.3" && (*t)[5] == "5" && (*t)[6] == "2", "the length: 0.3..5 s");
    const auto rise = rowsOf("@rise_fall", p, ctx);
    check(rowFor(rise, "SHELL", "Rise") && rowFor(rise, "SHELL", "Fall"), "rise and fall");
    ctx.liquidMode = 1;
    check(!rowFor(rowsOf("Flow field on", p, ctx), "NOTE", "Flow field on"), "no note under Liquid");
}

void wordsAndNames() {
    check(panel::ref("palette_stop", {"2", "5", "#FF8800"}) == std::string("id:palette_stop") + kUnit + "2" + kUnit + "5" + kUnit + "#FF8800",
          "a word and what fills it");
    check(panel::ref("palette_save") == "id:palette_save" && panel::ref("").empty(), "a word alone, and none");
    check(panel::ref("palette_stack_remove", {std::string("a") + kUnit + "b"}) == std::string("id:palette_stack_remove") + kUnit + "a b",
          "an argument cannot split the cell");
    check(panel::has("palette_save") && !panel::has("no_such_id") && !panel::has(""), "the ids the panel has");
    check(panel::argCount("palette_stop") == 3 && panel::argCount("palette_save") == 0 && panel::argCount("no_such_id") == -1,
          "each word's placeholder count");
    check(panel::ref("palette_stop", {"2"}) == std::string("id:palette_stop") + kUnit + "2" + kUnit + kUnit,
          "a missing argument is blank, so the shell's format never runs short");
    check(panel::ref("palette_stack_up", {"Fire", "extra"}) == std::string("id:palette_stack_up") + kUnit + "Fire",
          "an extra argument is dropped");
    check(panel::ref("palette_save", {"extra"}) == "id:palette_save", "a word with no placeholders takes no argument");
    std::istringstream ids(panel::ids());
    std::set<std::string> seen;
    for (std::string line; std::getline(ids, line);) {
        const size_t space = line.find(' ');
        check(space != std::string::npos, "a line is an id and a count: " + line);
        const std::string id = line.substr(0, space);
        check(line.substr(space + 1) == std::to_string(panel::argCount(id)), "a line carries the word's count: " + line);
        check(seen.insert(id).second, "a word listed once: " + id);
        check(!id.empty() && id.find_first_not_of("abcdefghijklmnopqrstuvwxyz0123456789_") == std::string::npos,
              "an id a string resource can be named: " + id);
    }
    check(catalogue::styleLabel("silk_web") == "Halvorsen Web", "a named style");
    check(catalogue::styleLabel("neon_city") == "Neon City", "an id in words");
    check(catalogue::familyLabel("foam") == "Sphere Foam" && catalogue::familyLabel("arbor") == "Trees" &&
              catalogue::familyLabel("glass") == "Glass", "family names");
    check(std::string(geode_style_label("fluid")) == "Dye", "the C ABI's style name");
    // No name shows a raw family id: every family the picker lists reads as a name of its own.
    std::set<std::string> families;
    for (const auto& family : catalogue::pickerFamilies()) {
        check(families.insert(catalogue::familyLabel(family.name)).second, "a family named once: " + family.name);
    }
    check(geode_customize_query_blank(nullptr) == 1 && geode_customize_query_blank("") == 1 && geode_customize_query_blank(" \t ") == 1,
          "a blank search");
    check(geode_customize_query_blank(" x ") == 0, "a search with something in it");
}

// The panel's tab titles and group headers, which the shell used to hold.
void titlesAreTheMapsOwn() {
    check(std::string(customize::title(customize::Category::QuickKnobs)) == "Quick knobs", "Quick knobs' title");
    check(customize::sectionTitle("colour_detail") == "Colour detail", "a section title");
    check(customize::sectionTitle("fluid_layers") == "Fluid: layers", "Fluid: layers");
    check(customize::sectionTitle("some_new_one") == "Some new one", "an untitled section reads as its words");
    check(std::string(customize::title(customize::Category::Look)) == "Colour" &&
              std::string(customize::name(customize::Category::Look)) == "LOOK",
          "Colour keeps the saved name LOOK");
    check(std::string(customize::title(customize::Category::Engine)) == "Style extras", "Style extras' title");
    // Every section has words of its own in the table: none falls back to its id.
    for (const auto& section : customize::sections()) {
        const std::string title = customize::sectionTitle(section.id);
        check(!title.empty() && title.find('_') == std::string::npos && title.find('|') == std::string::npos,
              std::string("a titled section: ") + section.id);
        // A folded group says what is inside; Basics is drawn open and the modulation screens replace the other two.
        const std::string id = section.id;
        const std::string what = customize::sectionWhat(id);
        check(what.empty() == (id == "basics" || id == "waves" || id == "envelopes"), "a folded group's line: " + id);
        check(what.find('|') == std::string::npos && what != title, "a line of its own: " + id);
    }
    check(std::string(customize::sectionWhat("song_events")) == "Kick, snare, hats, drops", "what is inside What each sound does");
    std::istringstream text(customize::text());
    std::string head;
    std::getline(text, head);
    check(head == "customize|" + std::to_string(customize::kTextVersion), "the map's header");
    std::string row;
    std::getline(text, row);
    check(row == "category|QUICK_KNOBS|ALWAYS|Quick knobs", "a category row carries its title");
    // The tabs, in the order a listener reaches for them.
    for (const char* tab : {"LOOK", "MUSIC", "SHAPE", "MOTION", "EFFECTS", "CAMERA", "DIVE", "LIQUID", "ENGINE", "EXPERT"}) {
        std::getline(text, row);
        check(row.rfind(std::string("category|") + tab + "|", 0) == 0, std::string("the next tab is ") + tab);
    }
}

// The owner's layout (was the shell's CustomizeMapTableTest): the Basics a listener reaches for first.
void theOwnersLayoutHolds() {
    const auto controlsOf = [](const char* category, const char* id) {
        std::vector<std::string> out;
        for (const auto& section : customize::sections()) {
            if (std::string(customize::name(section.category)) == category && std::string(section.id) == id) {
                out.assign(section.controls.begin(), section.controls.end());
            }
        }
        return out;
    };
    check(controlsOf("LOOK", "basics") == std::vector<std::string>{"Palette", "Brightness", "Saturation", "Bloom"}, "Look's Basics");
    check(controlsOf("MOTION", "basics") == std::vector<std::string>{"Speed", "Zoom", "Rotation"}, "Motion's Basics");
    check(controlsOf("CAMERA", "basics") == std::vector<std::string>{"Camera path", "Fly speed"}, "Camera's Basics");
    check(controlsOf("SHAPE", "stirrers") == std::vector<std::string>{"Stirrers", "Stirrer speed"}, "Shape's stirrers");
    const auto colour = controlsOf("LOOK", "colour_detail");
    check(std::find(colour.begin(), colour.end(), "Hue shift") != colour.end(), "Hue shift in Look's colour detail");
}

}  // namespace

// The ids as the shell's tests read them (PanelWordsTest holds a string resource for each).
void wordIdsEqualTheFixture(const char* path) {
    std::ifstream in(path, std::ios::binary);
    std::stringstream fixture;
    fixture << in.rdbuf();
    check(in.good() || in.eof(), std::string("the fixture opens: ") + path);
    check(fixture.str() == panel::ids(),
          std::string("PanelText's ids differ from ") + path + "; after a deliberate change run customize_rows_test --write " + path);
}

void noTwoRowsReadAlike() {
    std::map<std::string, std::string> keyOf;
    std::map<std::string, std::string> shown;
    for (const auto& c : customize::controls()) {
        if (c.widget == customize::Widget::Piece) continue;
        keyOf[c.key] = c.key;
    }
    for (const auto& c : customize::controls()) {
        if (c.widget == customize::Widget::Piece) continue;
        const std::string words = c.label ? c.label : c.key;
        const auto first = shown.emplace(words, c.key);
        check(first.second, "two rows read \"" + words + "\": " + first.first->second + ", " + c.key);
        const auto other = keyOf.find(words);
        check(other == keyOf.end() || other->second == c.key, std::string(c.key) + " reads as another control's name: " + words);
    }
    int shakes = 0;
    for (const auto& c : customize::controls()) {
        const std::string words = c.label ? c.label : c.key;
        if (words.find("shake") != std::string::npos) ++shakes;
    }
    check(shakes == 1, "one row is called a shake");
}

int main(int argc, char** argv) {
    if (argc == 3 && std::strcmp(argv[1], "--write") == 0) {
        std::ofstream(argv[2], std::ios::binary) << panel::ids();
        return 0;
    }
    wordIdsEqualTheFixture(argc > 1 ? argv[1] : "core/tests/panel_words.txt");
    theOwnersLayoutHolds();
    everyPlacedControlHasOneWidget();
    slidersCarryTheirRangeDefaultUnitAndSteps();
    theStyleKnobsAreOneGroup();
    theScreenEffectsAreOneGroup();
    switchesHideWhatTheyGate();
    theStyleDecidesWhatShows();
    searchHidesWholePagesAndMatchesWords();
    shellSlidersAndNotes();
    wordsAndNames();
    titlesAreTheMapsOwn();
    noTwoRowsReadAlike();
    if (failures == 0) std::printf("customize_rows_test: all checks passed\n");
    return failures;
}
