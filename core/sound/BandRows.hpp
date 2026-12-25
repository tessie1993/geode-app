#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>

namespace geode::sound {

// What the 32 sub-bands hold at one analysis hop, 40 Hz to 16 kHz in even steps on the ear's (ERB) scale: the rows the
// dictionary (sound/Dictionary) computes on. Written by BandBank, carried by every published hop.
struct BandRows {
    static constexpr int kSubs = 32;
    static constexpr float kLoHz = 40.0f;     // the first sub-band's centre
    static constexpr float kHiHz = 16000.0f;  // and the last one's
    using Row = std::array<float, kSubs>;

    // Where a frequency lies on the rows: 0 at the first sub-band's centre, 1 at the last one's.
    static float erb(float hz) { return 21.4f * std::log10(1.0f + 0.00437f * hz); }
    static float placeOf(float hz) { return std::clamp((erb(hz) - erb(kLoHz)) / (erb(kHiHz) - erb(kLoHz)), 0.0f, 1.0f); }
    static float placeOfNote(float midi) { return placeOf(440.0f * std::exp2((midi - 69.0f) / 12.0f)); }

    Row level{};   // loudness on one scale over the whole row, 0..1
    Row held{};    // the part that rings on: at most the median of the last 0.2 s
    Row sudden{};  // the part above it: sqrt(level^2 - held^2)
    // The stereo image, each smoothed 0.12 s. A silent sub-band reads pan 0.5, wide 0, agree 1, clear 1, first 0.5.
    Row pan{};     // where it sits, 0 left .. 1 right
    Row wide{};    // the side's share of its energy, 0 mono .. 1 opposite
    Row agree{};   // whether left and right move together: 0 opposite, 0.5 unrelated, 1 the same
    Row clear{};   // near and dry 1 .. all echo 0: the share left and right have in common, whatever the phase
    Row first{};   // which side leads, 0.5 neither
    float loud = 0.0f;  // momentary loudness, -60..0 LUFS as 0..1
    float peak = 0.0f;  // the hop's highest sample, -60..0 dBFS as 0..1
};

// What a style's sheet (sound/Sheet) computes on at one hop: the sub-bands, the notes sounding in them, and the lead
// melody. Its place is on the rows' own scale, 0 at 40 Hz and 1 at 16 kHz.
struct SheetInput {
    BandRows rows;
    std::array<float, 12> chroma{};  // the fast chroma, loudest 1: the entries smooth it themselves
    float melodyPlace = 0.0f;        // held while there is no pitch
    float melodySure = 0.0f;
    float note = 0.0f;       // this hop starts a note of the melody, new or struck again: how sure, else 0
    float notePlace = 0.0f;  // and where that note lies
    float chord = 0.0f;      // this hop changes the harmony: how much, else 0
};

// The hops one drawn frame heard since the last one, oldest first: a sheet steps once for each, so it reads the same at
// 30, 60 or 120 frames a second.
struct SheetHops {
    // Longer than any frame that is not a stall; after a stall the newest are kept.
    static constexpr int kMost = 32;
    std::array<SheetInput, kMost> hop{};
    int count = 0;
    float hopSeconds = 0.0f;
    float past = 0.0f;     // how far the frame is past the newest hop heard, 0..1 of the way to the next
    bool restart = false;  // another song: what the entries remember is not about this one

    void clear() { count = 0, past = 0.0f, restart = false; }
    void add(const SheetInput& in) {
        if (count == kMost) std::copy(hop.begin() + 1, hop.end(), hop.begin()), --count;
        hop[static_cast<std::size_t>(count++)] = in;
    }
};

}  // namespace geode::sound
