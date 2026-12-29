#include "output/EncodePlan.hpp"

#include <algorithm>
#include <climits>
#include <iterator>

namespace geode::output::encode {

namespace {
constexpr int64_t kUsPerSecond = 1'000'000;
constexpr int64_t kBitsPerByte = 8;

int even(int v) { return v % 2 == 0 ? v : v + 1; }
}  // namespace

int cappedVideoBps(int requestedBps, int64_t durationUs, int64_t audioBytesIn, int64_t limitBytes) {
    if (durationUs <= 0 || requestedBps <= 0) return requestedBps;
    const int64_t videoBytes = std::max<int64_t>(0, limitBytes - std::max<int64_t>(0, audioBytesIn));
    const int64_t fitting = videoBytes * kBitsPerByte * kUsPerSecond / durationUs;
    if (fitting >= requestedBps) return requestedBps;
    return std::max(static_cast<int>(fitting), std::min(kFloorBps, requestedBps));
}

int64_t audioBytes(int64_t durationUs, int bps) {
    return std::max<int64_t>(0, durationUs) * bps / (kBitsPerByte * kUsPerSecond);
}

FrameSize frameSize(int shortSide, int wRatio, int hRatio) {
    if (shortSide <= 0 || wRatio <= 0 || hRatio <= 0) return {};
    const bool landscape = wRatio >= hRatio;
    int longSide = static_cast<int>(static_cast<int64_t>(shortSide) * std::max(wRatio, hRatio) / std::min(wRatio, hRatio));
    int shortOut = shortSide;
    if (longSide > kMaxAvcDim) {
        shortOut = static_cast<int>(static_cast<int64_t>(shortSide) * kMaxAvcDim / longSide);
        longSide = kMaxAvcDim;
    }
    return landscape ? FrameSize{even(longSide), even(shortOut)} : FrameSize{even(shortOut), even(longSide)};
}

int av1Level(int width, int height, int fps, int bitRate) {
    struct Level {
        int64_t picture;  // MaxPicSize
        int64_t rate;     // MaxDisplayRate
        int bitRate;      // MainMbps
        int id;           // AV1Level31, 4, 41, 5, 51, 52
    };
    constexpr Level kLevels[] = {
        {1'065'024, 31'950'720, 10'000'000, 0x20},      {2'359'296, 70'778'880, 12'000'000, 0x100},
        {2'359'296, 141'557'760, 20'000'000, 0x200},    {8'912'896, 267'386'880, 30'000'000, 0x1000},
        {8'912'896, 534'773'760, 40'000'000, 0x2000},   {8'912'896, 1'069'547'520, 60'000'000, 0x4000},
    };
    const int64_t picture = static_cast<int64_t>(width) * height;
    for (const Level& level : kLevels) {
        if (picture <= level.picture && picture * fps <= level.rate && bitRate <= level.bitRate) return level.id;
    }
    return std::end(kLevels)[-1].id;
}

int clampFps(int requestedFps) { return std::clamp(requestedFps, kMinFps, kMaxFps); }

}  // namespace geode::output::encode
