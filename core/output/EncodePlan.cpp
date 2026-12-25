#include "output/EncodePlan.hpp"

#include <algorithm>

namespace geode::output::encode {

namespace {
constexpr int64_t kUsPerSecond = 1'000'000;
constexpr int64_t kBitsPerByte = 8;

int even(int v) { return v % 2 == 0 ? v : v + 1; }
}  // namespace

int64_t audioBytes(int64_t durationUs, int bps) {
    return std::max<int64_t>(0, durationUs) * bps / (kBitsPerByte * kUsPerSecond);
}

int64_t fileBytes(int videoBps, int64_t durationUs) {
    if (videoBps <= 0 || durationUs <= 0) return 0;
    // By the millisecond: bits times microseconds pass 64 bits within three days of 4K.
    return videoBps * (durationUs / 1000) / (kBitsPerByte * 1000) + audioBytes(durationUs);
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

int clampFps(int requestedFps) { return std::clamp(requestedFps, kMinFps, kMaxFps); }

}  // namespace geode::output::encode
