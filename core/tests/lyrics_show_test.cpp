// Host-side checks for the lyrics over the picture (core/library/LyricsShow): which line a song position shows and how
// strongly, the size a line is written at and where it lies. Built and run by CI ("Native host tests"); no device.
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <vector>

#include "api/geode_api.h"
#include "library/Lyrics.hpp"
#include "library/LyricsShow.hpp"
#include "output/EncodePlan.hpp"
#include "output/FrameClock.hpp"
#include "viz/frame/ExportPassMath.hpp"

using geode::library::kLyricsFadeMs;
using geode::library::LyricsCue;
using geode::library::lyricsCueAt;
using geode::library::lyricsIndexAt;
using geode::library::lyricsPaint;
using geode::library::lyricsPlace;
namespace watermark = geode::viz::frame::exportmath::watermark;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

bool near(float a, float b) { return std::fabs(a - b) < 1e-4f; }

const std::vector<long long> kSong = {1000, 4000, 4000, 4100, 9000};

LyricsCue at(long long ms, bool fades = true) { return lyricsCueAt(kSong.data(), static_cast<int>(kSong.size()), ms, fades); }

void lines() {
    check(at(0).line == -1 && at(0).alpha == 0.0f && at(0).previous == -1, "nothing before the first line");
    check(lyricsCueAt(nullptr, 0, 5000, true).line == -1, "nothing without timed lines");
    check(at(2000).line == 0 && at(2000).alpha == 1.0f && at(2000).previous == -1, "a line stands alone after its fade");
    check(at(9000 + 60 * 60 * 1000).line == 4, "the last line stays to the end");
    bool same = true;
    for (long long ms = -50; ms < 10000; ms += 7) {
        const int panel = lyricsIndexAt(kSong.data(), static_cast<int>(kSong.size()), ms);
        same = same && at(ms).line == panel && at(ms, false).line == panel;
    }
    check(same, "the line is the one the panel marks");
}

void fades() {
    const LyricsCue half = at(9000 + kLyricsFadeMs / 2);
    check(half.line == 4 && half.previous == 3 && near(half.alpha, 0.5f) && near(half.previousAlpha, 0.5f), "half way, both at half");
    const LyricsCue first = at(1000 + kLyricsFadeMs / 4);
    check(first.line == 0 && first.previous == -1 && near(first.alpha, 0.25f) && first.previousAlpha == 0.0f, "the first line fades in over nothing");
    check(at(9000 + kLyricsFadeMs).alpha == 1.0f && at(9000 + kLyricsFadeMs).previous == -1, "the fade ends on time");
    // 4000 is stamped twice and lasts 100 ms: the later of the two over line 0, at full strength after 50.
    check(at(4025).line == 2 && at(4025).previous == 0 && near(at(4025).alpha, 0.5f), "two lines with one stamp are one step");
    check(at(4050).alpha == 1.0f, "a short line gets to full strength");
    bool steady = true;
    bool instant = true;
    for (long long ms = 1000 + kLyricsFadeMs; ms < 10000; ++ms) {
        const LyricsCue cue = at(ms);
        steady = steady && near(cue.alpha + (cue.previous >= 0 ? cue.previousAlpha : 0.0f), 1.0f);
        instant = instant && at(ms, false).alpha == 1.0f && at(ms, false).previous == -1;
    }
    check(steady, "the text never dips between two lines");
    check(instant, "with reduced motion each line is there at once");
}

// A video of a part of the song shows, at each frame, what a video of the whole song shows at that place in the song.
void partialVideo() {
    const geode::output::FrameClock whole(60, 0);
    const geode::output::FrameClock part(60, 0);
    constexpr int64_t kStartMs = 4000;
    bool same = true;
    for (int64_t frame = 0; frame < 60 * 6; ++frame) {
        const LyricsCue a = at(kStartMs + part.frameTimeMs(frame));
        const LyricsCue b = at(whole.frameTimeMs(frame + kStartMs * 60 / 1000));
        same = same && a.line == b.line && a.alpha == b.alpha && a.previous == b.previous && a.previousAlpha == b.previousAlpha;
    }
    check(same, "a part of a song shows the same lines as the whole");
    check(at(kStartMs).line == 2, "a part starts with the line sung there");
}

void place() {
    const int ratios[][2] = {{16, 9}, {9, 16}, {1, 1}, {4, 5}, {4, 3}, {21, 9}};
    bool inside = true;
    bool clearOfCorner = true;
    bool clearOfCard = true;
    bool sizes = true;
    bool centred = true;
    bool overControls = true;
    for (const auto& ratio : ratios) {
        for (const int quality : {720, 1080, 2160}) {
            const auto size = geode::output::encode::frameSize(quality, ratio[0], ratio[1]);
            const int w = size.width;
            const int h = size.height;
            const auto shortSide = static_cast<float>(std::min(w, h));
            const auto paint = lyricsPaint(w, h);
            sizes = sizes && paint.sizesPx[0] > paint.sizesPx[1] && paint.sizesPx[1] > paint.sizesPx[2] &&
                    paint.sizesPx[2] > 0.03f * shortSide && paint.maxLines == 3 &&
                    paint.padEm >= paint.outlineEm / 2.0f + paint.shadowEm;
            // The largest tile there can be, and a small one.
            const int pad = static_cast<int>(std::ceil(paint.padEm * paint.sizesPx[0]));
            for (const int tileH : {paint.maxHeight + 2 * pad, 2 * pad + static_cast<int>(paint.sizesPx[0])}) {
                const int tileW = paint.maxWidth + 2 * pad;
                const auto p = lyricsPlace(w, h, tileW, tileH, 0);
                inside = inside && p.x + pad >= w * 7 / 100 && p.y > h / 3 && p.y + tileH <= h * 9 / 10;
                centred = centred && std::abs(2 * p.x + tileW - w) <= 1;

                const auto mark = watermark::paint(std::min(w, h), watermark::kCorner);
                const auto raster = watermark::raster(mark.textPx * 7.0f, -mark.textPx, mark.textPx * 0.25f, mark.textPx, watermark::kCorner);
                for (const int corner : {watermark::kTopLeft, watermark::kBottomRight}) {
                    const auto at = watermark::layout(watermark::kCorner, corner, w, h, raster.width, raster.height);
                    const int markTop = static_cast<int>(at.originV * static_cast<float>(h));
                    clearOfCorner = clearOfCorner && (p.y + tileH <= markTop || markTop + raster.height <= p.y);
                }
                const auto card = watermark::paint(std::min(w, h), watermark::kEndCard);
                const auto cardTile = watermark::raster(card.textPx * 7.0f, -card.textPx, card.textPx * 0.25f, card.textPx, watermark::kEndCard);
                const auto cardAt = watermark::layout(watermark::kEndCard, 0, w, h, cardTile.width, cardTile.height);
                clearOfCard = clearOfCard && static_cast<int>(cardAt.originV * static_cast<float>(h)) + cardTile.height <= p.y + pad;

                const int foot = h * 3 / 10;
                overControls = overControls && lyricsPlace(w, h, tileW, tileH, foot).y + tileH < h - foot;
                overControls = overControls && lyricsPlace(w, h, tileW, tileH, h / 50).y == p.y;
            }
        }
    }
    check(sizes, "three sizes, all readable, with room for the outline and the shadow");
    check(inside, "a line stays inside the safe margins in every ratio");
    check(centred, "a line is centred");
    check(clearOfCorner, "a line and a corner wordmark never overlap");
    check(clearOfCard, "a line stays under an end card");
    check(overControls, "a line stands above the controls, and does not move for low ones");
    check(lyricsPlace(300, 100, 200, 90, 80).y == 0, "a line too tall for what is left starts at the top");
    check(lyricsPaint(0, 0).maxWidth >= 1 && lyricsPaint(0, 0).sizesPx[0] > 0.0f, "no frame yet is no crash");
}

void abi() {
    geode_lyrics_cue cue{};
    geode_lyrics_cue_at(kSong.data(), static_cast<int>(kSong.size()), 9100, 1, &cue);
    check(cue.line == 4 && cue.previous == 3 && near(cue.alpha, 0.5f) && near(cue.previous_alpha, 0.5f), "the C ABI's cue");
    geode_lyrics_paint paint{};
    geode_lyrics_paint_for(1920, 1080, &paint);
    const auto native = lyricsPaint(1920, 1080);
    check(paint.sizes_px[2] == native.sizesPx[2] && paint.max_width == native.maxWidth && paint.pad_em == native.padEm, "the C ABI's paint");
    int x = -1;
    int y = -1;
    geode_lyrics_place(1920, 1080, 400, 100, 0, &x, &y);
    check(x == lyricsPlace(1920, 1080, 400, 100, 0).x && y == lyricsPlace(1920, 1080, 400, 100, 0).y, "the C ABI's place");
}

}  // namespace

int main() {
    lines();
    fades();
    partialVideo();
    place();
    abi();
    if (failures == 0) std::printf("lyrics_show_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
