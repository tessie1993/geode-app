// The C ABI of the Rust engine library (rust/geode-engine), linked into libgeode.so.
//
// Hand-written, and held to the Rust side by tools/rust-header-gate.sh: every `#[no_mangle]
// extern "C"` function in the Rust sources must be declared here, and every declaration here must
// exist there. The layout is the C ABI's: Rust declares the same types `#[repr(C)]`, so a field
// added on one side without the other is a gate failure (and a compile error where the C++ uses it).
//
// Ownership: a function that returns a pointer or a GeodeRsStr allocates it in Rust, and the
// caller frees it with the matching geode_rs_*_free, exactly once. GeodeRsStr ranges are only
// read when len > 0; data is never null for a range Rust produced.
#ifndef GEODE_ENGINE_H
#define GEODE_ENGINE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// A borrowed byte range. The bytes are not NUL-terminated and are not text in any encoding.
typedef struct GeodeRsStr {
    const uint8_t* data;
    size_t len;
} GeodeRsStr;

// One playlist entry (core/library/Playlist.hpp's PlaylistEntry).
typedef struct GeodeRsPlaylistEntry {
    GeodeRsStr location;
    GeodeRsStr title;
    GeodeRsStr base_name;
    int64_t duration_ms; // -1 when unknown
} GeodeRsPlaylistEntry;

// A playlist file read (core/library/Playlist.hpp's Playlist). The ranges point into `owner`, so
// the whole struct stays valid until geode_rs_playlist_free is called on it.
typedef struct GeodeRsPlaylist {
    int32_t ok;     // 1 read, 0 refused (why says why)
    int32_t format; // 0 none, 1 m3u, 2 pls, 3 xspf
    GeodeRsStr why;
    GeodeRsStr name;
    const GeodeRsPlaylistEntry* entries;
    size_t entry_count;
    void* owner; // private: only geode_rs_playlist_free reads it
} GeodeRsPlaylist;

// Parses a playlist file (any bytes; a BOM is skipped). Returns 0 and fills `out`, or -1 when
// `out` is null, an input pointer is null with a non-zero length, or an internal failure was
// caught: `out` is then untouched. Never panics across the boundary.
int32_t geode_rs_playlist_parse(const uint8_t* file_name, size_t file_name_len,
                                const uint8_t* bytes, size_t bytes_len, GeodeRsPlaylist* out);

// Frees what geode_rs_playlist_parse filled. A zeroed struct, or a second call, is a no-op.
void geode_rs_playlist_free(GeodeRsPlaylist* playlist);

// The file name inside a location (percent-decoded, a URL's query and fragment cut, folders
// gone), case kept. Free the result with geode_rs_str_free.
GeodeRsStr geode_rs_playlist_base_name(const uint8_t* location, size_t len);

// Frees a string geode_rs_playlist_base_name returned. A null/empty one is a no-op.
void geode_rs_str_free(GeodeRsStr s);

#ifdef __cplusplus
} // extern "C"
#endif

#endif // GEODE_ENGINE_H
