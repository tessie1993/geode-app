#pragma once

#include <array>
#include <cstddef>
#include <mutex>

#include "sound/AnalysisSettings.hpp"
#include "sound/SoundFrame.h"

namespace geode::sound::interp {

// The frame's waveform (GeodeSoundFrame::waveform), drawn per frame from the audio a surface hears, since a
// published analysis step carries none: the newest ~13 ms of the mono mix as block means, slid over a little
// slack to best match the last drawing so a steady tone stands still (SoundEngine's drawing, at the input rate).
// No allocation. Each call takes the object's own lock, held for microseconds, so the thread that writes (the
// player's) and the one that draws (the frame's) never wait on anything else of each other's.
class Waveform {
public:
    // `settings` are the analysis's (sound/AnalysisSettings): the block is the engine's, n / 512 analysis samples.
    explicit Waveform(AnalysisSettings settings = {});
    // Interleaved PCM in play order; channels past the second are ignored, mono feeds both.
    void write(const float* interleaved, int frames, int channels, int sampleRateHz);
    // `gain` is the automatic input gain the frame's hop was heard through (sound/interp/FrameReader::autoGainDb,
    // linear): the engine's drawing heard it too, so the wave drawn is the wave analysed. The search for the offset
    // that holds the wave still reads the audio before it, so a gain that moves never moves the wave sideways.
    void draw(float* out, float gain = 1.0f);
    // The analysis's input trim (GeodeSoundTuning::inputTrimDb), which the engine's drawing heard too.
    void setTrimDb(float db);
    void reset();

private:
    static constexpr int kPoints = GEODE_SOUND_WAVEFORM_POINTS;
    static constexpr int kSlack = 32;
    static constexpr int kMaxBlock = 32;
    static constexpr int kHistory = (kPoints + kSlack) * kMaxBlock;

    mutable std::mutex lock_;
    std::array<float, kHistory> mono_{};
    int head_ = 0;
    int rateHz_ = 0;
    int fftSize_ = 0;
    int block_ = 1;
    float dcR_ = 0.0f;
    float dcX_ = 0.0f;
    float dcY_ = 0.0f;
    float trim_ = 1.0f;
    std::array<float, kPoints + kSlack> raw_{};
    std::array<float, kPoints> prev_{};
    std::array<float, kPoints> weight_{};
    bool hasPrev_ = false;
};

}  // namespace geode::sound::interp
