// The C++ face of the Rust playlist reader (rust/geode-engine/src/playlist.rs), used by
// core/library/Playlist.cpp when GEODE_PLAYLIST_RUST is defined. It converts the Rust C ABI
// (rust/geode-engine/include/geode_engine.h) to and from the C++ types in library/Playlist.hpp;
// the differential test (core/tests/playlist_diff_test.cpp) calls it beside the C++ original.
#pragma once
#include <string>
#include <string_view>

#include "library/Playlist.hpp"

namespace geode::library {

// parsePlaylist over the Rust implementation. On an internal failure (a caught panic, an
// allocation failure) it returns a refused playlist saying so; the Rust reader itself never fails.
Playlist parsePlaylistRust(std::string_view fileName, std::string_view bytes);

// playlistBaseName over the Rust implementation.
std::string playlistBaseNameRust(std::string_view location);

}  // namespace geode::library
