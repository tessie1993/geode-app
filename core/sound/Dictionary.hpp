#pragma once
#include <array>
#include <cstdint>
#include <span>
#include <string>
#include <string_view>
#include <vector>

namespace geode::sound {

// The dictionaries: every value a style can follow, as amplitude x frequency x time formulas written in data.
//
//   ranges.tsv + combos.tsv + maths.tsv + notes.tsv ─► load() ─► one list of steps, equal parts shared
//   select(what the style uses) ─► step(rows, dt) once per hop ─► value(slot)
//
// One line of data is one entry, eight columns with a tab between: id, kind, formula, gives, lo, hi, move, says.
// '#' starts a comment. A formula may use every id above it, so entries are built from entries.
//   kind    range   formula is "40..160", in Hz
//           tones   a combination of frequencies: "0:1 4:.8 7:.9", semitones above the lowest and how strong
//           sound   the fingerprint of a sound: one level per sub-band, lowest first
//           maths   a formula: "ratio(mean(A[low]), mean(A[high]))"
//   gives   level (0..1), place (0..1 along the range), signed (-1..1), hit (0, or its strength for one step),
//           fixed (0..1, never fitted to the song)
//   lo, hi  what the formula gives on real music, stretched to the full 0..1 or -1..1
//
// lo and hi are only the start: every value but a fixed one then follows the song's own 5 % and 95 %, so a pressed song
// moves as far as an open one. That range never gets narrower than kLeastSpan of the measured one: silence stays still.
//
// Every time in a formula is in seconds and holds at any dt. load() allocates and belongs outside the audio thread;
// select(), step() and reset() don't, and belong to one thread.
class Dictionary {
public:
    enum class Kind : std::uint8_t { kRange, kTones, kSound, kMaths };
    enum class Gives : std::uint8_t { kLevel, kPlace, kSigned, kHit, kFixed };
    enum class Scale : std::uint8_t { kNone, kErb, kOctaves, kCircle };

    // One row the host hands over every step. The scale places its channels between lo and hi Hz (first and last
    // channel's centre), which is what a range such as [low] picks from. kCircle: the 12 notes, where the last lies next
    // to the first. kNone: channels that are no neighbours, such as a few lines.
    struct Input {
        std::string_view name;
        int channels = 1;
        Scale scale = Scale::kNone;
        float loHz = 0.0f;
        float hiHz = 0.0f;
    };
    struct Entry {
        std::string id, move, says;
        Kind kind = Kind::kMaths;
        Gives gives = Gives::kLevel;
        float lo = 0.0f, hi = 1.0f;
        std::uint32_t inputs = 0;  // bit i: needs input i
        int cost = 0;              // floats touched per step, everything it needs included
    };
    struct Error {
        int line = 0;  // 0: all well
        std::string why;
        explicit operator bool() const { return line != 0; }
    };

    static constexpr int kMaxChannels = 320;
    static constexpr int kMaxInputs = 32;
    static constexpr float kFitSpeed = 0.5f;    // of the measured range, a second: about 20 s to settle on a song
    static constexpr float kLeastSpan = 0.25f;

    // Replaces everything. On an error the dictionary is empty.
    Error load(std::string_view text, std::span<const Input> inputs);
    int size() const { return static_cast<int>(entries_.size()); }
    const Entry& entry(int slot) const { return entries_[static_cast<std::size_t>(slot)]; }
    int find(std::string_view id) const;  // -1: no such entry

    // What runs from the next step on. An entry that stays keeps its memory; a new one starts from the sound as it is.
    void select(std::span<const int> slots);
    // rows: one pointer per input, in load()'s order; null reads as silence.
    void step(std::span<const float* const> rows, float dt);
    void reset();  // a new song

    float value(int slot) const { return read(slot, true); }  // 0..1 or -1..1, 0 when it doesn't run
    float raw(int slot) const { return read(slot, false); }   // before lo and hi

private:
    enum class Op : std::uint8_t;
    struct OpInfo;
    struct Compiler;
    friend struct Compiler;

    struct Node {
        Op op{};
        int n = 1;
        int out = 0;                       // into values_
        int memory = 0, memorySize = 0;    // into memory_
        int weights = -1;                  // into weights_: how much of each channel is inside the range
        int table = -1, tableSize = 0;     // into tables_: (channel offset, strength) pairs, or levels
        std::array<int, 3> in{-1, -1, -1};
        std::array<float, 4> p{};
        int cost = 0;
        bool on = false;
        bool event = false;                // 0 but for the one step something happens
        Scale axis = Scale::kNone;         // whether its channels are neighbours
        bool fresh = true;                 // no memory yet
    };
    struct Slot {
        int raw = -1, scaled = -1;  // nodes; -1: not a formula
        int range = -1, table = -1;
        int tableSize = 0;
    };

    void run(Node& node, float dt);
    float read(int slot, bool scaled) const;

    std::vector<Entry> entries_;
    std::vector<Slot> slots_;
    std::vector<std::array<float, 2>> ranges_;
    std::vector<Node> nodes_;
    std::vector<int> order_;
    std::vector<float> values_, memory_, weights_, tables_;
    std::span<const float* const> rows_;
};

}  // namespace geode::sound
