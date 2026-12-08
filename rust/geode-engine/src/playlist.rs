//! The playlist file reader: a byte-faithful port of core/library/Playlist.cpp.
//!
//! It reads M3U, PLS and XSPF files (UTF-8 bytes; a BOM is skipped), the format taken from the first
//! 512 bytes and then from the file name's extension. A playlist with a DOCTYPE is refused: it can
//! name files the user did not pick.
//!
//! Everything is bytes (`Vec<u8>`), never `String`: the C++ keeps `std::string`, which holds any
//! byte, and a playlist is untrusted input - a lossy UTF-8 conversion would silently change what
//! the shell shows and opens. The C++ original is the specification; every quirk below (the lenient
//! UTF-8 trimming, the strictly-less percent-escape bound, the map order of a PLS, the hand-written
//! XML scan) is reproduced on purpose, and core/tests/playlist_diff_test.cpp holds the two
//! implementations to the same 100,000 inputs.

/// One line of a playlist file.
#[derive(Clone, Debug, Default)]
pub struct PlaylistEntry {
    pub location: Vec<u8>,
    pub title: Vec<u8>,
    pub duration_ms: i64,
    pub base_name: Vec<u8>,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum PlaylistFormat {
    #[default]
    None,
    M3u,
    Pls,
    Xspf,
}

/// The unknown duration, as the C++ `kUnknownDuration`.
pub const UNKNOWN_DURATION: i64 = -1;

#[derive(Clone, Debug, Default)]
pub struct Playlist {
    pub ok: bool,
    pub why: Vec<u8>,
    pub format: PlaylistFormat,
    pub name: Vec<u8>,
    pub entries: Vec<PlaylistEntry>,
}

const DETECT_WINDOW: usize = 512;

// ---- Small text helpers (the C++ anonymous namespace) ----

/// The code point at `i`; a byte that starts no whole sequence reads as U+FFFD and takes one byte.
/// Exactly the C++ `decodeAt`, including its lenient acceptance of a bad leading byte.
fn decode_at(s: &[u8], i: usize) -> (u32, usize) {
    let b0 = s[i];
    let need = if b0 >= 0xF0 {
        4
    } else if b0 >= 0xE0 {
        3
    } else if b0 >= 0xC0 {
        2
    } else {
        1
    };
    if need == 1 {
        return (if b0 < 0x80 { b0 as u32 } else { 0xFFFD }, 1);
    }
    if i + need > s.len() {
        return (0xFFFD, 1);
    }
    let mut c = (b0 as u32) & (0x7F_u32 >> need);
    for k in 1..need {
        c = (c << 6) | (s[i + k] as u32 & 0x3F);
    }
    (c, need)
}

/// Kotlin's `Char.isWhitespace`: Java whitespace or a Unicode space separator.
fn is_space(c: u32) -> bool {
    c == 0x20
        || (9..=13).contains(&c)
        || (0x1C..=0x1F).contains(&c)
        || c == 0xA0
        || c == 0x1680
        || (0x2000..=0x200A).contains(&c)
        || c == 0x2028
        || c == 0x2029
        || c == 0x202F
        || c == 0x205F
        || c == 0x3000
}

fn trim_start(s: &[u8]) -> &[u8] {
    let mut i = 0;
    while i < s.len() {
        let (c, len) = decode_at(s, i);
        if !is_space(c) {
            break;
        }
        i += len;
    }
    &s[i..]
}

fn trim_end(mut s: &[u8]) -> &[u8] {
    while !s.is_empty() {
        let mut start = s.len() - 1;
        while start > 0 && s.len() - start < 4 && (s[start] & 0xC0) == 0x80 {
            start -= 1;
        }
        let (mut c, len) = decode_at(s, start);
        if start + len != s.len() {
            start = s.len() - 1;
            c = decode_at(s, start).0;
        }
        if !is_space(c) {
            break;
        }
        s = &s[..start];
    }
    s
}

fn trim(s: &[u8]) -> &[u8] {
    trim_end(trim_start(s))
}

fn lower_ascii(c: u8) -> u8 {
    if c.is_ascii_uppercase() {
        c + 32
    } else {
        c
    }
}

fn lower(s: &[u8]) -> Vec<u8> {
    s.iter().map(|&c| lower_ascii(c)).collect()
}

fn starts_with_ci(s: &[u8], prefix: &[u8]) -> bool {
    s.len() >= prefix.len()
        && s.iter()
            .zip(prefix)
            .all(|(&a, &b)| lower_ascii(a) == lower_ascii(b))
}

fn contains_ci(s: &[u8], needle: &[u8]) -> bool {
    (0..=s.len().saturating_sub(needle.len())).any(|i| starts_with_ci(&s[i..], needle))
}

fn is_word(c: u8) -> bool {
    c.is_ascii_alphanumeric() || c == b'_'
}

fn is_digit(c: u8) -> bool {
    c.is_ascii_digit()
}

/// Kotlin's `toLongOrNull`: an optional sign, then digits only.
fn parse_long(s: &[u8]) -> Option<i64> {
    if s.is_empty() {
        return None;
    }
    let mut i = 0;
    let mut negative = false;
    if s[0] == b'-' || s[0] == b'+' {
        negative = s[0] == b'-';
        i = 1;
    }
    if i == s.len() {
        return None;
    }
    let mut value: i64 = 0;
    while i < s.len() {
        if !is_digit(s[i]) {
            return None;
        }
        let digit = i64::from(s[i] - b'0');
        if value > (i64::MAX - digit) / 10 {
            return None;
        }
        value = value * 10 + digit;
        i += 1;
    }
    Some(if negative { -value } else { value })
}

fn seconds_to_ms(seconds: Option<i64>) -> i64 {
    match seconds {
        Some(v) if (0..=i64::MAX / 1000).contains(&v) => v * 1000,
        _ => UNKNOWN_DURATION,
    }
}

fn split_lines(s: &[u8]) -> Vec<&[u8]> {
    let mut lines = Vec::new();
    let mut start = 0;
    let mut i = 0;
    while i < s.len() {
        if s[i] != b'\n' && s[i] != b'\r' {
            i += 1;
            continue;
        }
        lines.push(&s[start..i]);
        if s[i] == b'\r' && i + 1 < s.len() && s[i + 1] == b'\n' {
            i += 1;
        }
        start = i + 1;
        i += 1;
    }
    lines.push(&s[start..]);
    lines
}

fn stem_of(file_name: &[u8]) -> Vec<u8> {
    let slash = file_name.iter().rposition(|&c| c == b'/' || c == b'\\');
    let name = match slash {
        Some(s) => &file_name[s + 1..],
        None => file_name,
    };
    match name.iter().rposition(|&c| c == b'.') {
        Some(dot) => name[..dot].to_vec(),
        None => name.to_vec(),
    }
}

fn by_extension(file_name: &[u8]) -> PlaylistFormat {
    let dot = match file_name.iter().rposition(|&c| c == b'.') {
        Some(d) => d,
        None => return PlaylistFormat::None,
    };
    match lower(&file_name[dot + 1..]).as_slice() {
        b"m3u" | b"m3u8" => PlaylistFormat::M3u,
        b"pls" => PlaylistFormat::Pls,
        b"xspf" => PlaylistFormat::Xspf,
        _ => PlaylistFormat::None,
    }
}

fn format_of(file_name: &[u8], text: &[u8]) -> PlaylistFormat {
    let head = trim_start(&text[..text.len().min(DETECT_WINDOW)]);
    if starts_with_ci(head, b"#EXTM3U") {
        return PlaylistFormat::M3u;
    }
    if !head.is_empty() && head[0] == b'<' && contains_ci(head, b"playlist") {
        return PlaylistFormat::Xspf;
    }
    if contains_ci(head, b"[playlist]") {
        return PlaylistFormat::Pls;
    }
    by_extension(file_name)
}

fn hex_value(c: u8) -> i32 {
    match c {
        b'0'..=b'9' => i32::from(c - b'0'),
        b'a'..=b'f' => i32::from(c - b'a') + 10,
        b'A'..=b'F' => i32::from(c - b'A') + 10,
        _ => -1,
    }
}

fn percent_decoded(text: &[u8]) -> Vec<u8> {
    let mut out = Vec::new();
    let mut i = 0;
    while i < text.len() {
        // The C++ tests `i + 2 < text.size()`, strictly: a '%XY' where Y is the last byte decodes.
        let hi = if text[i] == b'%' && i + 2 < text.len() {
            hex_value(text[i + 1])
        } else {
            -1
        };
        let lo = if hi >= 0 { hex_value(text[i + 2]) } else { -1 };
        if lo >= 0 {
            out.push((hi * 16 + lo) as u8);
            i += 2;
        } else {
            out.push(text[i]);
        }
        i += 1;
    }
    out
}

fn find(haystack: &[u8], needle: &[u8]) -> Option<usize> {
    if needle.is_empty() {
        return Some(0);
    }
    haystack.windows(needle.len()).position(|w| w == needle)
}

fn find_from(haystack: &[u8], needle: &[u8], from: usize) -> Option<usize> {
    if from > haystack.len() {
        return None;
    }
    find(&haystack[from..], needle).map(|p| p + from)
}

fn parsed(format: PlaylistFormat, name: Vec<u8>, mut entries: Vec<PlaylistEntry>) -> Playlist {
    for e in &mut entries {
        e.base_name = playlist_base_name(&e.location);
    }
    Playlist {
        ok: true,
        why: Vec::new(),
        format,
        name,
        entries,
    }
}

fn unreadable(why: &[u8]) -> Playlist {
    Playlist {
        ok: false,
        why: why.to_vec(),
        format: PlaylistFormat::None,
        name: Vec::new(),
        entries: Vec::new(),
    }
}

// ---- The three formats ----

fn parse_m3u(file_name: &[u8], text: &[u8]) -> Playlist {
    const EXTINF: &[u8] = b"#EXTINF:";
    const PLAYLIST_NAME: &[u8] = b"#PLAYLIST:";
    let mut name = Vec::new();
    let mut title = Vec::new();
    let mut duration_ms = UNKNOWN_DURATION;
    let mut entries = Vec::new();
    for raw in split_lines(text) {
        let line = trim(raw);
        if line.is_empty() {
            continue;
        }
        if line[0] != b'#' {
            entries.push(PlaylistEntry {
                location: line.to_vec(),
                title: std::mem::take(&mut title),
                duration_ms,
                base_name: Vec::new(),
            });
            duration_ms = UNKNOWN_DURATION;
        } else if starts_with_ci(line, PLAYLIST_NAME) {
            name = trim(&line[PLAYLIST_NAME.len()..]).to_vec();
        } else if starts_with_ci(line, EXTINF) {
            let rest = &line[EXTINF.len()..];
            let comma = find(rest, b",");
            let seconds = match comma {
                Some(c) => &rest[..c],
                None => rest,
            };
            duration_ms = seconds_to_ms(parse_long(trim(seconds)));
            title = match comma {
                Some(c) => trim(&rest[c + 1..]).to_vec(),
                None => Vec::new(),
            };
        }
    }
    parsed(
        PlaylistFormat::M3u,
        if name.is_empty() {
            stem_of(file_name)
        } else {
            name
        },
        entries,
    )
}

fn parse_pls(file_name: &[u8], text: &[u8]) -> Playlist {
    use std::collections::BTreeMap;
    let mut files: BTreeMap<i32, Vec<u8>> = BTreeMap::new();
    let mut titles: BTreeMap<i32, Vec<u8>> = BTreeMap::new();
    let mut lengths: BTreeMap<i32, i64> = BTreeMap::new();
    for line in split_lines(text) {
        let eq = match find(line, b"=") {
            Some(eq) if eq != 0 => eq,
            _ => continue,
        };
        let key = lower(trim(&line[..eq]));
        let mut digits = 0;
        while digits < key.len() && !is_digit(key[digits]) {
            digits += 1;
        }
        let index = match parse_long(&key[digits..]) {
            Some(v) => v,
            None => continue,
        };
        if index > i64::from(i32::MAX) {
            continue;
        }
        let value = trim(&line[eq + 1..]);
        // The C++ static_cast<int> of a negative long long is implementation-defined; GCC (and
        // Rust's `as`) wrap to two's complement, and the differential test holds them together.
        let at = index as i32;
        if key.starts_with(b"file") {
            files.insert(at, value.to_vec());
        } else if key.starts_with(b"title") {
            titles.insert(at, value.to_vec());
        } else if key.starts_with(b"length") {
            lengths.insert(at, parse_long(value).unwrap_or(UNKNOWN_DURATION));
        }
    }
    let mut entries = Vec::new();
    for (&at, location) in &files {
        entries.push(PlaylistEntry {
            location: location.clone(),
            title: titles.get(&at).cloned().unwrap_or_default(),
            duration_ms: match lengths.get(&at) {
                Some(&len) => seconds_to_ms(Some(len)),
                None => UNKNOWN_DURATION,
            },
            base_name: Vec::new(),
        });
    }
    parsed(PlaylistFormat::Pls, stem_of(file_name), entries)
}

// ---- XSPF: the hand-written scan of the C++ (not a general XML parser, on purpose) ----

/// `<[prefix:]tag\b[^>]*>` opening at the '<' at `pos`: the index of its '>'.
fn open_tag_end(t: &[u8], pos: usize, tag: &[u8]) -> Option<usize> {
    let at = |name_start: usize| -> Option<usize> {
        if t.get(name_start..name_start + tag.len()) != Some(tag) {
            return None;
        }
        let after = name_start + tag.len();
        if after < t.len() && is_word(t[after]) {
            return None;
        }
        find_from(t, b">", after)
    };
    let mut q = pos + 1;
    while q < t.len() && is_word(t[q]) {
        q += 1;
    }
    if q > pos + 1 && q < t.len() && t[q] == b':' {
        if let Some(hit) = at(q + 1) {
            return Some(hit);
        }
    }
    at(pos + 1)
}

/// `</[prefix:]tag>` at `pos`: the index just past its '>'.
fn close_tag_end(t: &[u8], pos: usize, tag: &[u8]) -> Option<usize> {
    let at = |name_start: usize| -> Option<usize> {
        if t.get(name_start..name_start + tag.len()) != Some(tag) {
            return None;
        }
        let after = name_start + tag.len();
        if after < t.len() && t[after] == b'>' {
            Some(after + 1)
        } else {
            None
        }
    };
    let mut q = pos + 2;
    while q < t.len() && is_word(t[q]) {
        q += 1;
    }
    if q > pos + 2 && q < t.len() && t[q] == b':' {
        if let Some(hit) = at(q + 1) {
            return Some(hit);
        }
    }
    at(pos + 2)
}

/// The first element named `tag` from `from`, closed by the nearest closing tag (the farthest when
/// `greedy`): (the '<' of the opening tag, just past the closing tag, its content).
#[allow(clippy::type_complexity)]
fn find_element<'a>(
    t: &'a [u8],
    tag: &[u8],
    from: usize,
    greedy: bool,
) -> Option<(usize, usize, &'a [u8])> {
    let mut next_gt = find_from(t, b">", from);
    let mut pos = find_from(t, b"<", from);
    while let Some(p) = pos {
        // No '>' left: no opening tag from here on can end, and each would search to the end for one.
        if let Some(gt) = next_gt {
            if gt < p {
                next_gt = find_from(t, b">", p);
            }
        }
        next_gt?;
        if let Some(gt) = open_tag_end(t, p, tag) {
            let content_start = gt + 1;
            let mut close_start = None;
            let mut close_end = 0;
            let mut c = find_from(t, b"</", content_start);
            while let Some(cc) = c {
                if let Some(e) = close_tag_end(t, cc, tag) {
                    close_start = Some(cc);
                    close_end = e;
                    if !greedy {
                        break;
                    }
                }
                c = find_from(t, b"</", cc + 1);
            }
            // No closing tag after this opening means none after any later opening either.
            let close_start = close_start?;
            return Some((p, close_end, &t[content_start..close_start]));
        }
        pos = find_from(t, b"<", p + 1);
    }
    None
}

fn append_utf8(out: &mut Vec<u8>, c: u32) {
    if c < 0x80 {
        out.push(c as u8);
    } else if c < 0x800 {
        out.push(0xC0 | (c >> 6) as u8);
        out.push(0x80 | (c & 0x3F) as u8);
    } else {
        out.push(0xE0 | (c >> 12) as u8);
        out.push(0x80 | ((c >> 6) & 0x3F) as u8);
        out.push(0x80 | (c & 0x3F) as u8);
    }
}

fn replace_all(text: Vec<u8>, from: &[u8], to: &[u8]) -> Vec<u8> {
    if from.is_empty() {
        return text;
    }
    let mut out = text;
    let mut at = 0;
    while let Some(hit) = find_from(&out, from, at) {
        out.splice(hit..hit + from.len(), to.iter().copied());
        at = hit + to.len();
    }
    out
}

/// Numeric references first (1..65535, never a surrogate), then the five named ones, `&amp;` last.
fn decode_entities(text: &[u8]) -> Vec<u8> {
    let mut out = Vec::new();
    let mut i = 0;
    while i < text.len() {
        if text[i] == b'&' && i + 1 < text.len() && text[i + 1] == b'#' {
            let mut j = i + 2;
            let mut code: i64 = 0;
            while j < text.len() && is_digit(text[j]) && code <= 0xFFFF {
                code = code * 10 + i64::from(text[j] - b'0');
                j += 1;
            }
            let valid = j > i + 2
                && j < text.len()
                && text[j] == b';'
                && (1..=0xFFFF).contains(&code)
                && !(0xD800..=0xDFFF).contains(&code);
            if valid {
                append_utf8(&mut out, code as u32);
                i = j + 1;
                continue;
            }
        }
        out.push(text[i]);
        i += 1;
    }
    let out = replace_all(out, b"&lt;", b"<");
    let out = replace_all(out, b"&gt;", b">");
    let out = replace_all(out, b"&quot;", b"\"");
    let out = replace_all(out, b"&apos;", b"'");
    replace_all(out, b"&amp;", b"&")
}

fn child_text(xml: &[u8], tag: &[u8]) -> Vec<u8> {
    match find_element(xml, tag, 0, false) {
        Some((_, _, content)) => trim(&decode_entities(content)).to_vec(),
        None => Vec::new(),
    }
}

fn parse_xspf(file_name: &[u8], text: &[u8]) -> Playlist {
    if contains_ci(text, b"<!DOCTYPE") {
        return unreadable(
            b"refused: a playlist with a DOCTYPE can name files the user did not pick",
        );
    }
    let list = match find_element(text, b"trackList", 0, true) {
        Some(list) => list,
        None => return unreadable(b"no <trackList> element"),
    };
    let name = child_text(&text[..list.0], b"title");
    let mut entries = Vec::new();
    let mut from = 0;
    while let Some(track) = find_element(list.2, b"track", from, false) {
        from = track.1;
        let location = child_text(track.2, b"location");
        if location.is_empty() {
            continue;
        }
        let duration = parse_long(&child_text(track.2, b"duration"));
        entries.push(PlaylistEntry {
            location,
            title: child_text(track.2, b"title"),
            duration_ms: match duration {
                Some(d) if d >= 0 => d,
                _ => UNKNOWN_DURATION,
            },
            base_name: Vec::new(),
        });
    }
    let name = if name.is_empty() {
        stem_of(file_name)
    } else {
        name
    };
    parsed(PlaylistFormat::Xspf, name, entries)
}

// ---- The public functions of the C++ header ----

/// The file name inside `location` (percent-decoded, a URL's query and fragment cut, folders
/// gone), case kept.
pub fn playlist_base_name(location: &[u8]) -> Vec<u8> {
    let mut path = location;
    if find(location, b"://").is_some() {
        let q = find(path, b"?").unwrap_or(path.len());
        path = &path[..q];
        let h = find(path, b"#").unwrap_or(path.len());
        path = &path[..h];
    }
    let decoded = percent_decoded(path);
    match decoded.iter().rposition(|&c| c == b'/' || c == b'\\') {
        Some(slash) => decoded[slash + 1..].to_vec(),
        None => decoded,
    }
}

/// Reads an M3U, PLS or XSPF file. Never fails: an unreadable file comes back with `ok == false`
/// and the reason in `why`.
pub fn parse_playlist(file_name: &[u8], bytes: &[u8]) -> Playlist {
    let bytes = if bytes.starts_with(b"\xEF\xBB\xBF") {
        &bytes[3..]
    } else {
        bytes
    };
    match format_of(file_name, bytes) {
        PlaylistFormat::M3u => parse_m3u(file_name, bytes),
        PlaylistFormat::Pls => parse_pls(file_name, bytes),
        PlaylistFormat::Xspf => parse_xspf(file_name, bytes),
        PlaylistFormat::None => unreadable(b"not an M3U, PLS or XSPF playlist"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn text(p: &Playlist) -> String {
        String::from_utf8_lossy(&p.name).into_owned()
    }

    #[test]
    fn m3u_keeps_titles_and_durations_per_entry() {
        let p = parse_playlist(
            b"mix.m3u",
            b"#EXTM3U\n#PLAYLIST: Road trip \n#EXTINF:215, Song A\nmusic/a.mp3\n\n#EXTINF:-1,Song B\r\nb.flac\n#EXTINF:93\nc.ogg\nd.wav\n",
        );
        assert!(p.ok && p.format == PlaylistFormat::M3u);
        assert_eq!(text(&p), "Road trip");
        assert_eq!(p.entries.len(), 4);
        assert_eq!(p.entries[0].location, b"music/a.mp3");
        assert_eq!(p.entries[0].title, b"Song A");
        assert_eq!(p.entries[0].duration_ms, 215_000);
        assert_eq!(p.entries[1].duration_ms, UNKNOWN_DURATION);
        assert_eq!(p.entries[2].duration_ms, 93_000);
        assert_eq!(p.entries[3].duration_ms, UNKNOWN_DURATION);
    }

    #[test]
    fn pls_is_ordered_by_its_numbers() {
        let p = parse_playlist(
            b"list.pls",
            b"[playlist]\nNumberOfEntries=3\nFile2=b.mp3\nTitle2=Beta\nLength2=61\nFile1=a.mp3\nLength1=-1\nFile10=c.mp3\nTitle10= Gamma \nLength10=oops\nVersion=2\n",
        );
        assert!(p.ok && p.format == PlaylistFormat::Pls);
        assert_eq!(text(&p), "list");
        assert_eq!(p.entries.len(), 3);
        assert_eq!(p.entries[0].location, b"a.mp3");
        assert_eq!(p.entries[2].location, b"c.mp3");
        assert_eq!(p.entries[2].title, b"Gamma");
        assert_eq!(p.entries[2].duration_ms, UNKNOWN_DURATION);
    }

    #[test]
    fn xspf_reads_tracks_and_decodes_text() {
        let p = parse_playlist(
            b"x.xspf",
            b"<?xml version=\"1.0\"?><playlist version=\"1\" xmlns=\"http://xspf.org/ns/0/\"><title>Fav &amp; more</title><trackList><track><location>file:///sdcard/Music/Caf%C3%A9.mp3</location><title>A &lt;b&gt; &#65;</title><duration>180000</duration></track><track><title>No place</title></track><x:track><x:location>b.mp3</x:location><x:duration>-5</x:duration></x:track></trackList></playlist>",
        );
        assert!(p.ok && p.format == PlaylistFormat::Xspf);
        assert_eq!(text(&p), "Fav & more");
        assert_eq!(p.entries.len(), 2);
        assert_eq!(p.entries[0].title, b"A <b> A");
        assert_eq!(p.entries[0].duration_ms, 180_000);
        assert_eq!(p.entries[0].base_name, b"Caf\xC3\xA9.mp3");
        assert_eq!(p.entries[1].location, b"b.mp3");
        assert_eq!(p.entries[1].duration_ms, UNKNOWN_DURATION);
    }

    #[test]
    fn xspf_refuses_a_doctype() {
        let p = parse_playlist(b"x.xspf", b"<!DOCTYPE playlist [<!ENTITY e SYSTEM \"file:///x\">]><playlist><trackList/></playlist>");
        assert!(!p.ok);
        assert!(String::from_utf8_lossy(&p.why).contains("DOCTYPE"));
    }

    #[test]
    fn base_names_ignore_folders_queries_and_escapes() {
        assert_eq!(playlist_base_name(b"C:\\Music\\Song.MP3"), b"Song.MP3");
        assert_eq!(playlist_base_name(b"/a/b/c.flac"), b"c.flac");
        assert_eq!(
            playlist_base_name(b"http://h/p/My%20Song.mp3?x=1#t"),
            b"My Song.mp3"
        );
        assert_eq!(playlist_base_name(b"odd%2"), b"odd%2");
        assert_eq!(playlist_base_name(b"a?b/c.mp3"), b"c.mp3");
    }

    #[test]
    fn unknown_files_are_unreadable() {
        let p = parse_playlist(b"notes.txt", b"hello\nworld\n");
        assert!(!p.ok);
        assert_eq!(p.why, b"not an M3U, PLS or XSPF playlist");
        assert_eq!(parse_playlist(b"", b"").format, PlaylistFormat::None);
    }

    // A deterministic mutation fuzz loop: arbitrary bytes must never panic or hang, and the
    // result must always be self-consistent (a refused file explains itself, a read one parses).
    // The equivalence with the C++ original is core/tests/playlist_diff_test.cpp's job.
    #[test]
    fn mutation_fuzz_never_panics() {
        let seeds: &[&[u8]] = &[
            b"#EXTM3U\n#PLAYLIST: x\n#EXTINF:12,T\na.mp3\n",
            b"[playlist]\nFile1=a\nLength1=5\n",
            b"<playlist><title>t</title><trackList><track><location>a</location></track></trackList></playlist>",
            b"<!DOCTYPE x><playlist><trackList/></playlist>",
            b"<trackList><track><location>&#65;&amp;</location><duration>7</duration></track></trackList>",
        ];
        let names: &[&[u8]] = &[b"a.m3u", b"a.pls", b"a.xspf", b"", b"x"];
        let mut state: u64 = 0x2545F4914F6CDD1D;
        let mut next = || {
            state ^= state << 13;
            state ^= state >> 7;
            state ^= state << 17;
            state
        };
        for case in 0..20_000u32 {
            let seed = seeds[(next() as usize) % seeds.len()];
            let mut data = seed.to_vec();
            for _ in 0..(next() % 8) {
                let at = if data.is_empty() {
                    0
                } else {
                    (next() as usize) % data.len()
                };
                match next() % 4 {
                    0 if !data.is_empty() => {
                        data[at] = next() as u8;
                    }
                    1 if !data.is_empty() => {
                        data.remove(at);
                    }
                    2 => data.insert(at.min(data.len()), next() as u8),
                    _ => {
                        let other = seeds[(next() as usize) % seeds.len()];
                        let cut = if other.is_empty() {
                            0
                        } else {
                            (next() as usize) % other.len()
                        };
                        data.splice(at..at, other[cut..].iter().copied().take(16));
                    }
                }
            }
            let name = names[(next() as usize) % names.len()];
            let p = parse_playlist(name, &data);
            assert_eq!(
                p.ok,
                p.why.is_empty(),
                "case {case}: a refusal always has its reason"
            );
            for e in &p.entries {
                assert_eq!(
                    e.base_name,
                    playlist_base_name(&e.location),
                    "case {case}: base name"
                );
            }
            // And the whole thing is deterministic.
            let again = parse_playlist(name, &data);
            assert_eq!(p.ok, again.ok);
            assert_eq!(p.name, again.name);
        }
    }
}
