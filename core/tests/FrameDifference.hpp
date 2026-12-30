#pragma once
// How far two runs of sound frames are apart, field by field: what a field is judged by before it moves from
// SoundEngine to the analysis network (docs/analysis-network.md).
#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdio>
#include <cstring>
#include <limits>
#include <span>
#include <vector>

#include "sound/OutputPolicy.hpp"
#include "sound/SoundFrame.h"

namespace geode::sound::test {

struct FieldDifference {
    const char* name;
    float max = 0.0f;   // infinite where a value of either run is no number
    float rms = 0.0f;   // over every frame, and every value of an array
    size_t frame = 0;   // where the max is
};

// One entry a field, in the frame's order. The runs are compared as far as the shorter goes, so check their lengths too.
// A field that goes round (beatPhase, keyHue) is compared as a plain number: near its seam it reads far apart.
inline std::vector<FieldDifference> frameDifferences(std::span<const GeodeSoundFrame> a, std::span<const GeodeSoundFrame> b) {
    std::vector<FieldDifference> out;
    const size_t frames = std::min(a.size(), b.size());
    for (const policy::Row& row : policy::kOutputs) {
        FieldDifference d{row.name};
        double squares = 0.0;
        for (size_t f = 0; f < frames; ++f) {
            for (int i = 0; i < row.count; ++i) {
                float x = 0.0f;
                float y = 0.0f;
                const size_t at = row.offset + static_cast<size_t>(i) * sizeof(float);
                std::memcpy(&x, reinterpret_cast<const char*>(&a[f]) + at, sizeof x);
                std::memcpy(&y, reinterpret_cast<const char*>(&b[f]) + at, sizeof y);
                const float apart = std::isfinite(x) && std::isfinite(y) ? std::fabs(x - y) : std::numeric_limits<float>::infinity();
                if (apart > d.max) {
                    d.max = apart;
                    d.frame = f;
                }
                squares += static_cast<double>(apart) * apart;
            }
        }
        if (frames > 0) d.rms = static_cast<float>(std::sqrt(squares / (static_cast<double>(frames) * row.count)));
        out.push_back(d);
    }
    return out;
}

// The fields that differ at all.
inline void printDifferences(std::span<const FieldDifference> differences) {
    for (const FieldDifference& d : differences) {
        if (d.max > 0.0f) std::printf("  %-18s max %.3g at frame %zu, rms %.3g\n", d.name, static_cast<double>(d.max), d.frame, static_cast<double>(d.rms));
    }
}

}  // namespace geode::sound::test
