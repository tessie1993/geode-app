#include <algorithm>
#include <iterator>
#include <string>
#include <string_view>

#include "api/geode_api.h"
#include "api/geode_text_out.hpp"
#include "library/Lyrics.hpp"
#include "library/LyricsShow.hpp"

extern "C" {

int geode_lyrics_parse(const char* text, int len, char* out, int capacity) try {
    static_assert(GEODE_LYRICS_MAX_BYTES == geode::library::kMaxLyricsTextBytes);
    // Lyrics come from a file or from a track's tags, which no reader caps: longer than any lyrics file is no lyrics.
    if (len > GEODE_LYRICS_MAX_BYTES) return geode::api::textOut(std::string(), out, capacity);
    const std::string_view source = text && len > 0 ? std::string_view(text, static_cast<size_t>(len)) : std::string_view();
    const std::string wire = geode::library::lyricsWire(geode::library::parseLyrics(source));
    return geode::api::textOut(wire, out, capacity);
} catch (...) {
    return geode::api::textOut(std::string(), out, capacity);
}

int geode_lyrics_index_at(const long long* times_ms, int count, long long position_ms) {
    return geode::library::lyricsIndexAt(times_ms, count, position_ms);
}

void geode_lyrics_cue_at(const long long* times_ms, int count, long long position_ms, int fades, geode_lyrics_cue* out) {
    if (!out) return;
    const auto cue = geode::library::lyricsCueAt(times_ms, count, position_ms, fades != 0);
    *out = {cue.line, cue.alpha, cue.previous, cue.previousAlpha};
}

void geode_lyrics_paint_for(int frame_w, int frame_h, geode_lyrics_paint* out) {
    static_assert(GEODE_LYRICS_SIZES == geode::library::kLyricsSizes);
    if (!out) return;
    const auto p = geode::library::lyricsPaint(frame_w, frame_h);
    std::copy(std::begin(p.sizesPx), std::end(p.sizesPx), out->sizes_px);
    out->max_width = p.maxWidth;
    out->max_height = p.maxHeight;
    out->max_lines = p.maxLines;
    out->outline_em = p.outlineEm;
    out->shadow_em = p.shadowEm;
    out->pad_em = p.padEm;
}

void geode_lyrics_place(int frame_w, int frame_h, int tile_w, int tile_h, int foot, int* out_x, int* out_y) {
    const auto at = geode::library::lyricsPlace(frame_w, frame_h, tile_w, tile_h, foot);
    if (out_x) *out_x = at.x;
    if (out_y) *out_y = at.y;
}

}  // extern "C"
