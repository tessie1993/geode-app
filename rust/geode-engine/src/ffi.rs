//! The C ABI the C++ engine calls: the `extern "C"` face of the ported modules.
//!
//! Rules for everything here:
//! - no panic may cross the boundary: every entry that can allocate or index runs inside
//!   `catch_unwind` and answers with its failure value instead;
//! - pointers are checked before they are turned into slices, and a null pointer with a non-zero
//!   length is refused rather than dereferenced;
//! - every allocation handed to C++ is freed by the matching free function, and nothing else.

use std::ffi::c_void;
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::ptr;
use std::slice;

use crate::playlist::{self, Playlist};

/// A borrowed byte range. `data` is never null for a range Rust produced, and is only read when
/// `len > 0`.
#[repr(C)]
pub struct GeodeRsStr {
    pub data: *const u8,
    pub len: usize,
}

#[repr(C)]
pub struct GeodeRsPlaylistEntry {
    pub location: GeodeRsStr,
    pub title: GeodeRsStr,
    pub base_name: GeodeRsStr,
    pub duration_ms: i64,
}

#[repr(C)]
pub struct GeodeRsPlaylist {
    pub ok: i32,
    pub format: i32,
    pub why: GeodeRsStr,
    pub name: GeodeRsStr,
    pub entries: *const GeodeRsPlaylistEntry,
    pub entry_count: usize,
    /// Private: the allocation every pointer above points into. Only `geode_rs_playlist_free` reads it.
    pub owner: *mut c_void,
}

fn str_of(bytes: &[u8]) -> GeodeRsStr {
    GeodeRsStr {
        data: bytes.as_ptr(),
        len: bytes.len(),
    }
}

/// The bytes at `ptr`/`len`, or None for a null pointer with a non-zero length.
///
/// # Safety
/// `ptr` must be null or point to `len` readable bytes for the duration of `'a`.
unsafe fn input<'a>(ptr: *const u8, len: usize) -> Option<&'a [u8]> {
    if len == 0 {
        Some(&[])
    } else if ptr.is_null() {
        None
    } else {
        // SAFETY: the caller guarantees `ptr` is readable for `len` bytes.
        Some(unsafe { slice::from_raw_parts(ptr, len) })
    }
}

/// What `GeodeRsPlaylist` owns: the parsed playlist and the flat entry array C++ reads.
struct Owned {
    playlist: Playlist,
    entries: Vec<GeodeRsPlaylistEntry>,
}

/// Parses a playlist file. Returns 0 and fills `out`, or -1 (and leaves `out` alone) when `out` is
/// null, an input pointer is null with a non-zero length, or an internal failure was caught.
///
/// # Safety
/// `out` must be null or valid for a write of one `GeodeRsPlaylist`; the input pointers must be
/// null or readable for their lengths.
#[no_mangle]
pub unsafe extern "C" fn geode_rs_playlist_parse(
    file_name: *const u8,
    file_name_len: usize,
    bytes: *const u8,
    bytes_len: usize,
    out: *mut GeodeRsPlaylist,
) -> i32 {
    if out.is_null() {
        return -1;
    }
    let parsed = catch_unwind(AssertUnwindSafe(|| {
        // SAFETY: the caller guarantees the input pointers are readable for their lengths.
        let file_name = unsafe { input(file_name, file_name_len) }?;
        let bytes = unsafe { input(bytes, bytes_len) }?;
        let playlist = playlist::parse_playlist(file_name, bytes);
        let entries = playlist
            .entries
            .iter()
            .map(|e| GeodeRsPlaylistEntry {
                location: str_of(&e.location),
                title: str_of(&e.title),
                base_name: str_of(&e.base_name),
                duration_ms: e.duration_ms,
            })
            .collect();
        Some(Box::new(Owned { playlist, entries }))
    }));
    let owned = match parsed {
        Ok(Some(owned)) => owned,
        _ => return -1,
    };
    let format = match owned.playlist.format {
        playlist::PlaylistFormat::None => 0,
        playlist::PlaylistFormat::M3u => 1,
        playlist::PlaylistFormat::Pls => 2,
        playlist::PlaylistFormat::Xspf => 3,
    };
    let owner = Box::into_raw(owned);
    // SAFETY: `owner` is live until freed, so every pointer below stays valid; `out` is valid for
    // one write by the caller's contract.
    unsafe {
        let r = &*owner;
        ptr::write(
            out,
            GeodeRsPlaylist {
                ok: r.playlist.ok as i32,
                format,
                why: str_of(&r.playlist.why),
                name: str_of(&r.playlist.name),
                entries: r.entries.as_ptr(),
                entry_count: r.entries.len(),
                owner: owner.cast::<c_void>(),
            },
        );
    }
    0
}

/// Frees what `geode_rs_playlist_parse` filled. A zeroed struct (or a second call) is a no-op.
///
/// # Safety
/// `playlist` must be null or point to a struct filled by `geode_rs_playlist_parse` and not yet
/// freed.
#[no_mangle]
pub unsafe extern "C" fn geode_rs_playlist_free(playlist: *mut GeodeRsPlaylist) {
    if playlist.is_null() {
        return;
    }
    // SAFETY: the caller guarantees the struct is live and owned by Rust.
    unsafe {
        let owner = (*playlist).owner;
        if owner.is_null() {
            return;
        }
        (*playlist).owner = ptr::null_mut();
        drop(Box::from_raw(owner.cast::<Owned>()));
    }
}

/// The file name inside `location`, as a newly allocated buffer freed with `geode_rs_str_free`.
///
/// # Safety
/// `location` must be null or readable for `len` bytes.
#[no_mangle]
pub unsafe extern "C" fn geode_rs_playlist_base_name(
    location: *const u8,
    len: usize,
) -> GeodeRsStr {
    let result = catch_unwind(AssertUnwindSafe(|| {
        // SAFETY: the caller guarantees the pointer is readable for its length.
        let location = unsafe { input(location, len) }?;
        let name = playlist::playlist_base_name(location).into_boxed_slice();
        Some(name)
    }));
    match result {
        Ok(Some(name)) => {
            let name: Box<[u8]> = name;
            let len = name.len();
            GeodeRsStr {
                data: Box::into_raw(name) as *mut u8,
                len,
            }
        }
        _ => GeodeRsStr {
            data: ptr::null(),
            len: 0,
        },
    }
}

/// Frees a string `geode_rs_playlist_base_name` returned. A null/empty one is a no-op.
///
/// # Safety
/// `s` must be a value returned by `geode_rs_playlist_base_name` and not yet freed.
#[no_mangle]
pub unsafe extern "C" fn geode_rs_str_free(s: GeodeRsStr) {
    if s.data.is_null() {
        return;
    }
    // SAFETY: the pointer and length are exactly the boxed slice the producer leaked.
    drop(unsafe { Box::from_raw(ptr::slice_from_raw_parts_mut(s.data as *mut u8, s.len)) });
}
