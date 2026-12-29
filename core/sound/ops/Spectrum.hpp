#pragma once
#include <algorithm>
#include <cmath>

// What a sound operator (core/sound/ops) is told about the spectra it is handed. Every operator has the same
// shape: configure() once, which is the only place it may allocate, then step() once per analysis hop, and
// reset() on a seek or a new source. It reads magnitudes the sound engine already has, in the engine's scale (a
// full-scale sine reads 1), so the live path and an export, which hand it the same hops, get the same answer.
namespace geode::sound::ops {

struct SpectrumSpec {
    float rate = 48000.0f;       // of the samples the spectrum was made from
    int size = 2048;             // the FFT's length: size / 2 + 1 magnitudes
    float dt = 512.0f / 48000.0f;  // seconds from one hop to the next

    int bins() const { return size / 2 + 1; }
    float binHz() const { return rate / static_cast<float>(size); }
    // The bin nearest a frequency, inside the spectrum.
    int bin(float hz) const { return std::clamp(static_cast<int>(std::lround(hz / binHz())), 0, bins() - 1); }
};

}  // namespace geode::sound::ops
