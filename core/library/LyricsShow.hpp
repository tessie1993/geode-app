#pragma once
#include <cstdint>

namespace geode::library {

// Timed lyrics over the picture: which line a song position shows and how strongly, how large it is written and
// where it lies. Live and in a video alike, so one song time gives one picture. Pure; the text itself is Android's
// to draw (the shell's LyricsArt), one tile a line.

// The line shown and, while it fades in, the one it takes over from. -1: none.
struct LyricsCue {
    int line = -1;
    float alpha = 0.0f;
    int previous = -1;
    float previousAlpha = 0.0f;
};

// How long a line takes to fade over the one before it; half its own length when that is shorter, so it always gets
// to full strength.
inline constexpr long long kLyricsFadeMs = 200;

// The cue at positionMs for the `count` ascending `timesMs` (lyricsIndexAt's). Of lines with one stamp the last is
// shown, as the panel marks it. The two strengths add up to one, so the text never dips to nothing between lines.
// `fades` false (reduced motion): each line is there at once.
LyricsCue lyricsCueAt(const long long* timesMs, int count, long long positionMs, bool fades);

// How a line is written on a frame that size. The text goes in at the first of the sizes at which all of it fits
// maxLines and maxHeight, else at the last, cut with an ellipsis. The rest is in ems of the size taken: a dark
// outline and a soft shadow, which keep white text readable on any picture, and the room around the text for both.
inline constexpr int kLyricsSizes = 3;
struct LyricsPaint {
    float sizesPx[kLyricsSizes] = {};
    int maxWidth = 0;
    int maxHeight = 0;
    int maxLines = 0;
    float outlineEm = 0.0f;
    float shadowEm = 0.0f;
    float padEm = 0.0f;
};
LyricsPaint lyricsPaint(int frameWidth, int frameHeight);

// The top left corner of a line's tile in the frame, in whole pixels so the text stays sharp: centred, in the lower
// part, clear of a corner wordmark and of an end card (viz/frame/ExportPassMath). `foot` is what the app's own
// controls take off the frame's bottom, 0 in a video: the line stands above them.
struct LyricsPlace {
    int x = 0;
    int y = 0;
};
LyricsPlace lyricsPlace(int frameWidth, int frameHeight, int tileWidth, int tileHeight, int foot);

}  // namespace geode::library
