#include "library/PlaylistRust.hpp"

#include "geode_engine.h"

namespace geode::library {
namespace {

std::string toStd(const GeodeRsStr& s) {
    return s.len == 0 ? std::string() : std::string(reinterpret_cast<const char*>(s.data), s.len);
}

}  // namespace

Playlist parsePlaylistRust(std::string_view fileName, std::string_view bytes) {
    GeodeRsPlaylist raw{};
    const auto* file = reinterpret_cast<const uint8_t*>(fileName.data());
    const auto* data = reinterpret_cast<const uint8_t*>(bytes.data());
    if (geode_rs_playlist_parse(file, fileName.size(), data, bytes.size(), &raw) != 0) {
        Playlist failed;
        failed.why = "the Rust playlist reader failed";
        return failed;
    }
    Playlist out;
    out.ok = raw.ok != 0;
    switch (raw.format) {
        case 1: out.format = PlaylistFormat::M3u; break;
        case 2: out.format = PlaylistFormat::Pls; break;
        case 3: out.format = PlaylistFormat::Xspf; break;
        default: out.format = PlaylistFormat::None; break;
    }
    out.why = toStd(raw.why);
    out.name = toStd(raw.name);
    out.entries.reserve(raw.entry_count);
    for (size_t i = 0; i < raw.entry_count; ++i) {
        const GeodeRsPlaylistEntry& e = raw.entries[i];
        out.entries.push_back(PlaylistEntry{toStd(e.location), toStd(e.title), e.duration_ms, toStd(e.base_name)});
    }
    geode_rs_playlist_free(&raw);
    return out;
}

std::string playlistBaseNameRust(std::string_view location) {
    const GeodeRsStr s =
        geode_rs_playlist_base_name(reinterpret_cast<const uint8_t*>(location.data()), location.size());
    std::string out = toStd(s);
    geode_rs_str_free(s);
    return out;
}

}  // namespace geode::library
