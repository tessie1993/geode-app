#include "library/LyricsShow.hpp"

#include <algorithm>

#include "library/Lyrics.hpp"

namespace geode::library {

namespace {

// Shares of the frame's short side, so the text weighs the same on a tall, a square and a wide frame.
constexpr float kTextShare = 0.058f;
constexpr float kMinTextPx = 14.0f;
constexpr float kSizeSteps[kLyricsSizes] = {1.0f, 0.8f, 0.65f};
constexpr float kMaxHeightShare = 0.21f;
constexpr int kMaxLines = 3;
constexpr float kWidthShare = 0.84f;  // of the frame's width: 8 % free at each side
constexpr float kFootShare = 0.145f;  // of its height, under the tile
constexpr float kFootGapShare = 0.01f;

constexpr float kOutlineEm = 0.10f;
constexpr float kShadowEm = 0.14f;
constexpr float kPadEm = 0.36f;

}  // namespace

LyricsCue lyricsCueAt(const long long* timesMs, int count, long long positionMs, bool fades) {
    LyricsCue cue;
    cue.line = lyricsIndexAt(timesMs, count, positionMs);
    if (cue.line < 0) return cue;
    cue.alpha = 1.0f;
    if (!fades) return cue;
    const long long start = timesMs[cue.line];
    const long long fade = cue.line + 1 < count ? std::min(kLyricsFadeMs, (timesMs[cue.line + 1] - start) / 2) : kLyricsFadeMs;
    const long long age = positionMs - start;
    if (age >= fade) return cue;
    cue.alpha = static_cast<float>(age) / static_cast<float>(fade);
    cue.previous = lyricsIndexAt(timesMs, count, start - 1);
    if (cue.previous >= 0) cue.previousAlpha = 1.0f - cue.alpha;
    return cue;
}

LyricsPaint lyricsPaint(int frameWidth, int frameHeight) {
    const auto shortSide = static_cast<float>(std::max(0, std::min(frameWidth, frameHeight)));
    LyricsPaint paint;
    for (int i = 0; i < kLyricsSizes; ++i) paint.sizesPx[i] = std::max(shortSide * kTextShare * kSizeSteps[i], kMinTextPx);
    paint.maxWidth = std::max(1, static_cast<int>(static_cast<float>(frameWidth) * kWidthShare));
    paint.maxHeight = static_cast<int>(shortSide * kMaxHeightShare);
    paint.maxLines = kMaxLines;
    paint.outlineEm = kOutlineEm;
    paint.shadowEm = kShadowEm;
    paint.padEm = kPadEm;
    return paint;
}

LyricsPlace lyricsPlace(int frameWidth, int frameHeight, int tileWidth, int tileHeight, int foot) {
    float under = static_cast<float>(frameHeight) * kFootShare;
    if (foot > 0) {
        under = std::max(under, static_cast<float>(foot) + static_cast<float>(std::min(frameWidth, frameHeight)) * kFootGapShare);
    }
    return {(frameWidth - tileWidth) / 2, std::max(0, frameHeight - static_cast<int>(under) - tileHeight)};
}

}  // namespace geode::library
