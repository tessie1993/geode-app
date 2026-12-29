#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>

#include "sound/MusicChannels.hpp"

namespace geode::sound {

// What a loaded sound graph hears of a hop beyond GeodeSoundFrame (viz/nodes, docs/sound-nodes.md). Apart from the frame
// on purpose: nothing computes, stores or copies it until a graph asks (AnalysisThread::askDetail), and no frame field,
// shader or style knows of it.

// What an asker needs, one bit each: the points (always), the drums/notes split, the points' left/right position, and what
// the music network hears (notes, slides, arps, runs, density).
enum DetailNeed : uint32_t { kDetailPoints = 1u, kDetailSplit = 2u, kDetailPan = 4u, kDetailMusic = 8u };
inline constexpr int kDetailNeeds = 4;

struct SoundDetail {
    // The spectrum from about 6 Hz up in points: first kFinePoints of one bin of the long FFT each (11.7 Hz at 48 kHz, so
    // two bass notes read apart), then kWidePoints of an even step of pitch each (about 11 an octave) from the short one.
    static constexpr int kFinePoints = 32;
    static constexpr int kWidePoints = 64;
    static constexpr int kPoints = kFinePoints + kWidePoints;

    uint32_t has = 0;     // the needs this hop answers
    float fineHz = 0.0f;  // a bin of the long FFT
    float topHz = 0.0f;   // where the last point ends: 20 kHz, or half a slower track's rate
    // The hop's loudness that is drums, and that is held notes, every octave counted the same, against the loudest hop
    // of the last seconds: 0..1, their squares adding up to the whole's.
    float drums = 0.0f;
    float notes = 0.0f;
    std::array<float, kPoints> level{};  // the loudest bin, scaled as the frame's spectrum is: 0..1 against the recent peak
    std::array<float, kPoints> power{};  // all the sound in the point; a full-scale sine is 1
    std::array<float, kPoints> drum{};   // the share of that power that is drums, 0..1
    std::array<float, kPoints> pan{};    // -1 all left, 0 middle or nothing, 1 all right

    std::array<float, kMusicValues> music{};  // the music network's channels side by side, as kMusicChannels lists them

    // Where point `i` begins, in Hz; kPoints is where the last one ends.
    static float edgeHz(int i, float fineHz, float topHz) {
        if (i <= kFinePoints) return (static_cast<float>(i) + 0.5f) * fineHz;
        const float from = (static_cast<float>(kFinePoints) + 0.5f) * fineHz;
        return from * std::pow(std::max(topHz / from, 1.0f), static_cast<float>(i - kFinePoints) / kWidePoints);
    }
};

}  // namespace geode::sound
