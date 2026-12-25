// What moves a style (core/sound/Sheet): every entry of the shipped dictionaries runs in the app, every shipped sheet
// loads and drives exactly the slots its shader reads, each ending does what it says, and a frame rate changes nothing.
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <iterator>
#include <regex>
#include <set>
#include <sstream>
#include <string>
#include <vector>

#include "sound/Sheet.hpp"

using geode::sound::Sheet;
using geode::sound::SheetHops;
using geode::sound::SheetInput;

namespace {

namespace fs = std::filesystem;

int failures = 0;

void check(bool ok, const std::string& what) {
    if (ok) return;
    std::printf("FAIL: %s\n", what.c_str());
    ++failures;
}

std::string read(const fs::path& path) {
    std::ifstream in(path, std::ios::binary);
    return {std::istreambuf_iterator<char>(in), {}};
}

constexpr float kHop = 512.0f / 48000.0f;

// The sheet over one hop a frame, `input` telling what hop i holds.
template <typename Input>
std::vector<std::array<float, Sheet::kSlots>> play(Sheet& sheet, int hops, Input input) {
    std::vector<std::array<float, Sheet::kSlots>> out;
    SheetHops heard;
    heard.hopSeconds = kHop;
    for (int i = 0; i < hops; ++i) {
        heard.clear();
        heard.add(input(i));
        heard.past = 1.0f;
        sheet.step(heard);
        out.push_back(sheet.shown());
    }
    return out;
}

SheetInput note(bool starts, float place) {
    SheetInput in;
    in.note = starts ? 1.0f : 0.0f;
    in.notePlace = starts ? place : 0.0f;
    return in;
}

std::string line(const std::string& id, const std::string& formula, const std::string& gives, const std::string& move) {
    return id + "\tmaths\t" + formula + "\t" + gives + "\t0\t1\t" + move + "\t\n";
}

// Each maths entry on its own sheet, over a second of moving sound: it loads and gives a finite number in its range.
void everyShippedEntryRuns(const std::string& dictionaries) {
    int entries = 0;
    std::istringstream lines(dictionaries);
    for (std::string l; std::getline(lines, l);) {
        const std::size_t tab = l.find('\t');
        if (l.empty() || l.front() == '#' || tab == std::string::npos || l.compare(tab + 1, 6, "maths\t") != 0) continue;
        ++entries;
        const std::string id = l.substr(0, tab);
        const bool hit = l.find("\thit\t") != std::string::npos;
        Sheet sheet;
        const std::string why = sheet.load(dictionaries, line("probe", id + " * 1", hit ? "hit" : "fixed", hit ? "0#" : "0"));
        check(why.empty(), "the entry " + id + " loads: " + why);
        const auto out = play(sheet, 90, [](int i) {
            SheetInput in;
            for (std::size_t k = 0; k < in.rows.level.size(); ++k) {
                in.rows.level[k] = 0.5f + 0.5f * std::sin(0.13f * static_cast<float>(i) + 0.4f * static_cast<float>(k));
                in.rows.sudden[k] = i % 20 == 0 ? in.rows.level[k] : 0.0f;
                in.rows.held[k] = i % 20 == 0 ? 0.0f : in.rows.level[k];
            }
            in.chroma[static_cast<std::size_t>(i / 30)] = 1.0f;
            return in;
        });
        check(std::all_of(out.begin(), out.end(), [](const auto& v) { return std::isfinite(v[0]) && v[0] >= 0.0f && v[0] <= 90.0f; }),
              "the entry " + id + " gives a number");
    }
    check(entries > 400, "the dictionaries are there: " + std::to_string(entries) + " entries");
}

// The slots a shader reads, by the numbers in snd(n), and those its sheet drives, a run of places counted whole.
void everyShippedSheetMovesItsShader(const fs::path& assets, const std::string& dictionaries) {
    static const std::regex reads(R"(\bsnd\(\s*(\d+)\s*\))");
    static const std::regex drives(R"(^(\d+)(?:@(\d*)|[+#~!])?$)");
    for (const auto& entry : fs::directory_iterator(assets / "sound/sheets")) {
        if (entry.path().extension() != ".tsv") continue;
        const std::string id = entry.path().stem().string();
        const std::string text = read(entry.path());
        Sheet sheet;
        const std::string why = sheet.load(dictionaries, text);
        check(why.empty() && !sheet.empty(), "the sheet of " + id + " loads: " + why);
        const std::string shader = read(assets / "shaders" / (id + "_frag.glsl"));
        check(!shader.empty(), id + " has a sheet and a shader");
        std::set<int> read;
        for (std::sregex_iterator m(shader.begin(), shader.end(), reads), end; m != end; ++m) read.insert(std::stoi((*m)[1]));
        std::set<int> driven;
        std::istringstream lines(text);
        for (std::string l; std::getline(lines, l);) {
            if (l.empty() || l.front() == '#') continue;
            for (int tabs = 0; tabs < 6; ++tabs) l.erase(0, l.find('\t') + 1);
            std::smatch m;
            const std::string move = l.substr(0, l.find('\t'));
            if (!std::regex_match(move, m, drives)) continue;
            const int places = m[2].length() > 0 ? std::stoi(m[2]) : 1;
            for (int k = 0; k < places; ++k) driven.insert(std::stoi(m[1]) + k);
        }
        for (const int slot : read) check(driven.count(slot) == 1, id + " reads snd(" + std::to_string(slot) + "), which its sheet does not drive");
        for (const int slot : driven) check(read.count(slot) == 1, id + "'s sheet drives slot " + std::to_string(slot) + ", which its shader does not read");
    }
}

void eachEndingMovesAsItSays() {
    Sheet sheet;
    const std::string text = line("start", "hit(note, .1, .06)", "hit", "") + line("value", "loud", "fixed", "0") + line("flow", "loud", "fixed", "1+") +
                             line("count", "start * 1", "hit", "2#") + line("step", "start * 1", "hit", "3~") +
                             line("slow", "start * 1", "hit", "4!") + line("throw", "start * 1", "hit", "5@7") + line("which", "note_place", "fixed", "5@");
    const std::string why = sheet.load("", text);
    check(why.empty(), "every ending loads: " + why);
    // A note half a second in at the place 0.5, and one a second later at 0.95.
    const int first = static_cast<int>(0.5f / kHop), second = static_cast<int>(1.5f / kHop), hops = static_cast<int>(5.0f / kHop);
    const auto out = play(sheet, hops, [&](int i) {
        SheetInput in = note(i == first || i == second, i == first ? 0.5f : 0.95f);
        in.rows.loud = 0.5f;
        return in;
    });
    const auto at = [&](float seconds, int slot) { return out[static_cast<std::size_t>(seconds / kHop)][static_cast<std::size_t>(slot)]; };
    check(std::fabs(at(1.0f, 0) - 0.5f) < 1e-6f, "a bare slot is the value itself");
    check(std::fabs(at(2.0f, 1) - 0.5f * 2.0f) < 0.02f, "+ adds the value up over time: " + std::to_string(at(2.0f, 1)));
    check(at(0.4f, 2) == 0.0f && at(0.6f, 2) == 1.0f && at(2.0f, 2) == 2.0f, "# counts the events");
    check(at(0.55f, 3) < 0.4f && at(1.2f, 3) > 0.95f && at(1.4f, 3) < 1.0001f && at(4.0f, 3) > 1.99f, "~ walks one step further per event, for good");
    check(at(0.9f, 4) < 0.5f && at(4.9f, 4) > 1.9f, "! takes its time over it");
    float jump = 0.0f;
    for (std::size_t i = 1; i < out.size(); ++i) {
        for (int k = 3; k < 12; ++k) jump = std::max(jump, std::fabs(out[i][static_cast<std::size_t>(k)] - out[i - 1][static_cast<std::size_t>(k)]));
    }
    check(jump < 0.32f, "no event moves a slot in one jump: " + std::to_string(jump));
    check(at(0.6f, 8) > 0.6f && at(0.6f, 11) == 0.0f, "@ lights the place the note lies at");
    check(at(1.6f, 11) > 0.6f && at(1.6f, 8) < 0.1f, "and the next note another one, the first fallen back");
    check(at(3.0f, 11) < 0.03f, "which falls back too");
}

// The same hops, one, two or five to a frame: the same numbers, and between two hops a frame reads between them.
void aFrameRateChangesNothing() {
    const std::string text = line("a", "smooth(mean(A), .05, .3)", "level", "0") + line("b", "hit(mean(sudden), .2, .1)", "hit", "1~") + line("c", "a", "fixed", "2+");
    const auto input = [](int i) {
        SheetInput in;
        in.rows.level.fill(0.5f + 0.5f * std::sin(0.2f * static_cast<float>(i)));
        in.rows.sudden.fill(i % 25 == 0 ? 1.0f : 0.0f);
        return in;
    };
    Sheet one;
    check(one.load("", text).empty(), "a sheet loads");
    const auto base = play(one, 200, input);
    for (const int together : {2, 5}) {
        Sheet many;
        check(many.load("", text).empty(), "it loads again");
        SheetHops heard;
        heard.hopSeconds = kHop;
        bool same = true;
        for (int i = 0; i < 200; i += together) {
            heard.clear();
            for (int k = 0; k < together; ++k) heard.add(input(i + k));
            heard.past = 1.0f;
            many.step(heard);
            same = same && many.shown() == base[static_cast<std::size_t>(i + together - 1)];
        }
        check(same, std::to_string(together) + " hops to a frame read as one");
        heard.clear();
        heard.past = 0.25f;
        many.step(heard);
        const float want = base[198][2] + 0.25f * (base[199][2] - base[198][2]);
        check(std::fabs(many.shown()[2] - want) < 1e-6f, "a frame between two hops reads a value between them");
    }
}

// A note's place stands until the next note, so an entry that hears the note a moment later still finds it.
void aNotesPlaceStands() {
    Sheet sheet;
    check(sheet.load("", line("place", "hold(note_place, hit(note, .1, .06))", "fixed", "0")).empty(), "a sheet that holds the place loads");
    const auto out = play(sheet, 60, [](int i) { return note(i == 20 || i == 40, i == 20 ? 0.3f : 0.2f); });
    check(std::fabs(out[30][0] - 0.3f) < 1e-6f && std::fabs(out[55][0] - 0.2f) < 1e-6f, "the place of the last note, higher or lower than the one before");
}

void aWrongSheetSaysWhy() {
    const auto refuses = [](const std::string& text, const std::string& why) {
        Sheet sheet;
        const std::string said = sheet.load("", text);
        check(said.find(why) != std::string::npos && sheet.empty(), "it says \"" + why + "\": " + said);
        SheetHops heard;
        heard.add(SheetInput{});
        sheet.step(heard);
        check(sheet.shown() == std::array<float, Sheet::kSlots>{}, "and moves nothing");
    };
    refuses(line("a", "loud", "fixed", "32"), "no slot");
    refuses(line("a", "loud", "fixed", "3") + line("b", "peak", "fixed", "3"), "driven already");
    refuses(line("a", "hit(note, .1)", "hit", "3@7"), "which place");
    refuses(line("a", "hit(note, .1)", "hit", "28@7") + line("b", "loud", "fixed", "28@"), "no room");
    refuses(line("a", "loud", "fixed", "3x"), "does not end");
    refuses(line("a", "hit(note, .1)", "hit", "3"), "has to end in");
    refuses(line("a", "nothing_like_it", "fixed", "3"), "a: ");
}

}  // namespace

int main(int argc, char** argv) {
    const fs::path assets = argc > 1 ? argv[1] : "app/src/main/assets";
    std::string dictionaries;
    for (const char* part : {"ranges", "combos", "maths", "notes"}) dictionaries += read(assets / "sound" / (std::string(part) + ".tsv")) + "\n";
    everyShippedEntryRuns(dictionaries);
    everyShippedSheetMovesItsShader(assets, dictionaries);
    eachEndingMovesAsItSays();
    aFrameRateChangesNothing();
    aNotesPlaceStands();
    aWrongSheetSaysWhy();
    if (failures != 0) return 1;
    std::printf("sound_sheet_test OK\n");
    return 0;
}
