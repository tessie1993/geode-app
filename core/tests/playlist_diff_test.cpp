// The playlist reader's differential test: the same input to the C++ original (core/library/Playlist.cpp)
// and to the Rust port (rust/geode-engine/src/playlist.rs, through core/library/PlaylistRust.cpp),
// compared field by field and on the wire text.
//
// The module's own cases come first, then 100,000 generated and mutated files - deterministic
// (splitmix64, one seed, case numbers), a few seconds on a laptop. Any difference is a bug in the
// port unless it is undefined behaviour in the C++: then this prints the input and both outputs and
// fails, so the behaviour is decided with evidence, never silently.
//
// It also prints how long each side took on the whole corpus (the same -O2 for the C++ side; the Rust
// release profile is opt-level 3, see rust/Cargo.toml).
#include <algorithm>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <iterator>
#include <string>
#include <string_view>
#include <vector>

#include "library/Playlist.hpp"
#include "library/PlaylistRust.hpp"

// The Rust C ABI itself, for the raw parse timing (and to keep the header compiled by a test).
#include "geode_engine.h"

namespace {

using geode::library::parsePlaylist;
using geode::library::parsePlaylistRust;
using geode::library::playlistBaseName;
using geode::library::playlistBaseNameRust;
using geode::library::playlistWire;
using geode::library::Playlist;
using geode::library::PlaylistFormat;

constexpr uint32_t kCases = 100000;

int failures = 0;

// ---- A deterministic generator: splitmix64, so the corpus is the same on every platform. ----
struct Rng {
    uint64_t state = 0x67656f64652d7275ull;   // "geode-ru"
    uint64_t next() {
        uint64_t z = (state += 0x9E3779B97F4A7C15ull);
        z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ull;
        z = (z ^ (z >> 27)) * 0x94D049BB133111EBull;
        return z ^ (z >> 31);
    }
    size_t below(size_t n) { return n == 0 ? 0 : static_cast<size_t>(next() % n); }
};

std::string escape(std::string_view s) {
    std::string out;
    for (const unsigned char c : s) {
        if (c == '\\' || c == '"') {
            out += '\\';
            out += static_cast<char>(c);
        } else if (c == '\n') {
            out += "\\n";
        } else if (c == '\r') {
            out += "\\r";
        } else if (c == '\t') {
            out += "\\t";
        } else if (c >= 0x20 && c < 0x7F) {
            out += static_cast<char>(c);
        } else {
            char buf[8];
            std::snprintf(buf, sizeof buf, "\\x%02X", c);
            out += buf;
        }
    }
    return out;
}

const char* formatName(PlaylistFormat f) {
    switch (f) {
        case PlaylistFormat::None: return "none";
        case PlaylistFormat::M3u: return "m3u";
        case PlaylistFormat::Pls: return "pls";
        case PlaylistFormat::Xspf: return "xspf";
    }
    return "?";
}

// Every field of the C++ struct, and the wire text the shell reads.
bool same(const Playlist& cpp, const Playlist& rust, std::string& why) {
    if (cpp.ok != rust.ok) { why = "ok differs"; return false; }
    if (cpp.why != rust.why) { why = "why differs: \"" + escape(cpp.why) + "\" vs \"" + escape(rust.why) + "\""; return false; }
    if (cpp.format != rust.format) {
        why = std::string("format differs: ") + formatName(cpp.format) + " vs " + formatName(rust.format);
        return false;
    }
    if (cpp.name != rust.name) { why = "name differs: \"" + escape(cpp.name) + "\" vs \"" + escape(rust.name) + "\""; return false; }
    if (cpp.entries.size() != rust.entries.size()) {
        why = "entry count differs: " + std::to_string(cpp.entries.size()) + " vs " + std::to_string(rust.entries.size());
        return false;
    }
    for (size_t i = 0; i < cpp.entries.size(); ++i) {
        const auto& a = cpp.entries[i];
        const auto& b = rust.entries[i];
        if (a.location != b.location) {
            why = "entry " + std::to_string(i) + " location: \"" + escape(a.location) + "\" vs \"" + escape(b.location) + "\"";
            return false;
        }
        if (a.title != b.title) {
            why = "entry " + std::to_string(i) + " title: \"" + escape(a.title) + "\" vs \"" + escape(b.title) + "\"";
            return false;
        }
        if (a.durationMs != b.durationMs) {
            why = "entry " + std::to_string(i) + " duration: " + std::to_string(a.durationMs) + " vs " + std::to_string(b.durationMs);
            return false;
        }
        if (a.baseName != b.baseName) {
            why = "entry " + std::to_string(i) + " base name: \"" + escape(a.baseName) + "\" vs \"" + escape(b.baseName) + "\"";
            return false;
        }
    }
    const std::string wa = playlistWire(cpp);
    const std::string wb = playlistWire(rust);
    if (wa != wb) { why = "wire differs: \"" + escape(wa) + "\" vs \"" + escape(wb) + "\""; return false; }
    return true;
}

void checkOne(uint32_t number, const char* kind, std::string_view file, std::string_view bytes) {
    const Playlist cpp = parsePlaylist(file, bytes);
    const Playlist rust = parsePlaylistRust(file, bytes);
    std::string why;
    if (!same(cpp, rust, why)) {
        ++failures;
        std::printf("FAIL case %u (%s), file \"%s\", %zu bytes:\n  %s\n", number, kind, escape(file).c_str(),
                    bytes.size(), why.c_str());
        // The whole input, so the case can be rerun by hand (the corpus is deterministic).
        std::printf("  input: \"%s\"\n", escape(bytes.substr(0, 4096)).c_str());
        if (bytes.size() > 4096) std::printf("  (input cut at 4096 of %zu bytes)\n", bytes.size());
    }
    // The location helper is a public function of its own; hold it to the same bytes.
    const std::string baseCpp = playlistBaseName(bytes);
    const std::string baseRust = playlistBaseNameRust(bytes);
    if (baseCpp != baseRust) {
        ++failures;
        std::printf("FAIL case %u (%s) base name of \"%s\": \"%s\" vs \"%s\"\n", number, kind,
                    escape(bytes.substr(0, 256)).c_str(), escape(baseCpp).c_str(), escape(baseRust).c_str());
    }
}

// ---- The module's own cases: the strings core/tests/playlist_test.cpp pins. ----
struct Case {
    const char* kind;
    std::string_view file;
    std::string_view bytes;
};

std::vector<Case> moduleCases() {
    static const char kBigOpen[] = "<playlist><trackList>";
    std::string open = kBigOpen;
    for (int i = 0; i < 200000; ++i) open += "<track ";
    open += "</trackList></playlist>";
    static const std::string kOpen = open;
    return {
        {"m3u", "mix.m3u", "#EXTM3U\n#PLAYLIST: Road trip \n#EXTINF:215, Song A\nmusic/a.mp3\n\n#EXTINF:-1,Song B\r\nb.flac\n#EXTINF:93\nc.ogg\nd.wav\n"},
        {"m3u-bom", "Evening.M3U8", "\xEF\xBB\xBF" "one.mp3\r\ntwo.mp3\r"},
        {"pls", "list.pls", "[playlist]\nNumberOfEntries=3\nFile2=b.mp3\nTitle2=Beta\nLength2=61\nFile1=a.mp3\nLength1=-1\nFile10=c.mp3\nTitle10= Gamma \nLength10=oops\nVersion=2\n"},
        {"xspf", "x.xspf", "<?xml version=\"1.0\"?><playlist version=\"1\" xmlns=\"http://xspf.org/ns/0/\"><title>Fav &amp; more</title><trackList><track><location>file:///sdcard/Music/Caf%C3%A9.mp3</location><title>A &lt;b&gt; &#65;</title><duration>180000</duration></track><track><title>No place</title></track><x:track><x:location>b.mp3</x:location><x:duration>-5</x:duration></x:track></trackList></playlist>"},
        {"doctype", "x.xspf", "<!DOCTYPE playlist [<!ENTITY e SYSTEM \"file:///x\">]><playlist><trackList/></playlist>"},
        {"no-tracklist", "x.xspf", "<playlist><title>t</title></playlist>"},
        {"unclosed", "x.xspf", "<playlist><trackList><track><location>a</location>"},
        {"endless-open-tags", "x.xspf", kOpen},
        {"plain", "notes.txt", "hello\nworld\n"},
        {"empty", "", ""},
        {"header-wins", "a.txt", "#EXTM3U\nx.mp3"},
        {"pls-wins", "a.m3u", "[Playlist]\nFile1=x.mp3"},
    };
}

// ---- The generated corpus ----
const std::vector<std::string_view>& seeds() {
    static const std::vector<std::string_view> s = [] {
        std::vector<std::string_view> v;
        for (const Case& c : moduleCases()) {
            if (c.bytes.size() < 1 << 16) v.push_back(c.bytes);
        }
        return v;
    }();
    return s;
}

const std::vector<std::string_view>& tokens() {
    static const std::vector<std::string_view> t = {
        "\n", "\r\n", "\r", " ", "\t", "#", "=", ":", "/", "\\", "?", "<", ">", "</", "/>", "&", ";", "%", "&#",
        "#EXTM3U", "#EXTINF:", "#EXTINF:-1,", "#EXTINF:12,T", "#PLAYLIST:", "[playlist]", "[Playlist]",
        "File1=", "File2=", "file10=", "Title1=", "title2=", "Length1=", "Length10=", "NumberOfEntries=3",
        "<playlist>", "</playlist>", "<trackList>", "</trackList>", "<track>", "</track>", "<x:track>",
        "</x:track>", "<location>", "</location>", "<x:location>", "</x:location>", "<title>", "</title>",
        "<duration>", "</duration>", "<!", "<?xml version=\"1.0\"?>", "&amp;", "&lt;", "&gt;", "&quot;",
        "&apos;", "&#65;", "&#0;", "&#55296;", "&#9999999999;", "%41", "%4", "%zz", "%2F",
        "\xEF\xBB\xBF", "\0", "\x1f", "\x1e", "\xC3\xA9", "\xE2\x80\xA8", "\xFF", "\x80",
        // Spaces beyond ASCII, whole and cut (the trim's lenient UTF-8 walk).
        "\xC2\xA0", "\xE1\x9A\x80", "\xE2\x80\x80", "\xE3\x80\x80", "\x80\x80", "\xF0\x9F\x98\x80", "\xF0\x9F",
        // Numbers at the edges parseLong and the PLS int conversion care about.
        "Length9223372036854775808=", "File-9223372036854775808=", "File2147483648=", "File-2147483649=",
        "Title0=", "Length0=", "-", "+", "9223372036854775807",
    };
    return t;
}

// A run of spaces and near-space bytes around text: the trim functions' edge.
std::string spaceSoup(Rng& rng) {
    static const std::string_view pieces[] = {
        " ", "\t", "\r", "\n", "\xC2\xA0", "\xE2\x80\x80", "\xE3\x80\x80", "\x80", "\x80\x80", "\xC3",
        "\xE2\x80", "\xF0\x9F\x98", "x", "#EXTINF:1,T", "<title>", "</title>", "&amp;",
    };
    std::string s;
    const size_t n = 1 + rng.below(32);
    for (size_t i = 0; i < n; ++i) s += pieces[rng.below(std::size(pieces))];
    return s;
}

// A well-formed-looking XSPF with random tags inside: the hand-written scanner's edges (unclosed
// tags, prefixes, nested elements) get far more hits than mutations of one seed.
std::string xmlSoup(Rng& rng) {
    static const std::string_view pieces[] = {
        "<trackList>", "</trackList>", "<track>", "</track>", "<x:track>", "</x:track>",
        "<location>", "</location>", "<title>", "</title>", "<duration>", "</duration>",
        "<x:location>", "</x:location>", "abc", "a.mp3", "&amp;", "&#65;", "&lt;", " ", "\n",
        "<", ">", "</", "/>", "<?xml version=\"1.0\"?>", "<playlist>", "</playlist>", "x:y",
    };
    std::string s = "<playlist>";
    const size_t n = rng.below(48);
    for (size_t i = 0; i < n; ++i) s += pieces[rng.below(std::size(pieces))];
    s += "</playlist>";
    return s;
}

std::string randomBytes(Rng& rng, size_t len) {
    std::string s(len, '\0');
    for (char& c : s) c = static_cast<char>(rng.next());
    return s;
}

std::string tokenSoup(Rng& rng, size_t pieces) {
    std::string s;
    for (size_t i = 0; i < pieces; ++i) {
        const uint64_t pick = rng.next() % 16;
        if (pick == 0) {
            s += static_cast<char>(rng.next());   // a raw byte
        } else {
            s += tokens()[rng.below(tokens().size())];
        }
    }
    return s;
}

std::string mutated(Rng& rng, std::string_view seed) {
    std::string s(seed);
    const size_t edits = 1 + rng.below(12);
    for (size_t e = 0; e < edits; ++e) {
        switch (rng.below(6)) {
            case 0:
                if (!s.empty()) s[rng.below(s.size())] = static_cast<char>(rng.next());
                break;
            case 1:
                if (!s.empty()) s.erase(rng.below(s.size()), 1 + rng.below(std::min<size_t>(64, s.size())));
                break;
            case 2:
                s.insert(rng.below(s.size() + 1), tokenSoup(rng, 1 + rng.below(4)));
                break;
            case 3: {
                const std::string_view other = seeds()[rng.below(seeds().size())];
                const size_t at = rng.below(other.size() + 1);
                s.insert(rng.below(s.size() + 1), std::string(other.substr(at, rng.below(64))));
                break;
            }
            case 4: {
                if (!s.empty()) {
                    const size_t at = rng.below(s.size());
                    const size_t n = 1 + rng.below(std::min<size_t>(32, s.size() - at));
                    s.insert(rng.below(s.size() + 1), s.substr(at, n));
                }
                break;
            }
            default: {
                const std::string junk = randomBytes(rng, rng.below(16));
                s.insert(rng.below(s.size() + 1), junk);
                break;
            }
        }
    }
    return s;
}

const std::vector<std::string>& fileNames() {
    static const std::vector<std::string> n = {
        "mix.m3u", "mix.m3u8", "list.pls", "x.xspf", "a.txt", "noext", "", "dir/sub/x.m3u", "X.PLS",
        "weird.M3U", "a.xspf?x=1", "..", "\xE2\x98\x83.xspf",
    };
    return n;
}

}  // namespace

int main() {
    Rng rng;
    int64_t cppNs = 0;
    int64_t abiNs = 0;
    int64_t rustNs = 0;
    uint64_t checksum = 0;

    // The module's own cases.
    for (const Case& c : moduleCases()) {
        checkOne(0, c.kind, c.file, c.bytes);
        const auto t0 = std::chrono::steady_clock::now();
        const Playlist a = parsePlaylist(c.file, c.bytes);
        const auto t1 = std::chrono::steady_clock::now();
        const Playlist b = parsePlaylistRust(c.file, c.bytes);
        const auto t2 = std::chrono::steady_clock::now();
        cppNs += std::chrono::duration_cast<std::chrono::nanoseconds>(t1 - t0).count();
        rustNs += std::chrono::duration_cast<std::chrono::nanoseconds>(t2 - t1).count();
        checksum += playlistWire(a).size() + playlistWire(b).size();
    }

    // 100,000 generated and mutated files.
    std::vector<std::pair<std::string, std::string>> corpus;
    corpus.reserve(kCases);
    for (uint32_t i = 0; i < kCases; ++i) {
        const std::string& file = fileNames()[rng.below(fileNames().size())];
        std::string bytes;
        switch (i % 7) {
            case 0: bytes = randomBytes(rng, rng.below(256)); break;
            case 1: bytes = tokenSoup(rng, rng.below(64)); break;
            case 2: bytes = mutated(rng, seeds()[rng.below(seeds().size())]); break;
            case 3: bytes = tokenSoup(rng, rng.below(8)) + std::string(seeds()[rng.below(seeds().size())]); break;
            case 4: bytes = spaceSoup(rng); break;
            case 5: bytes = xmlSoup(rng); break;
            default: bytes = mutated(rng, tokenSoup(rng, rng.below(16))); break;
        }
        corpus.emplace_back(file, std::move(bytes));
    }

    size_t formats[4] = {0, 0, 0, 0};   // none, m3u, pls, xspf, as the C++ read them

    for (uint32_t i = 0; i < kCases; ++i) {
        const auto& [file, bytes] = corpus[i];
        const auto t0 = std::chrono::steady_clock::now();
        const Playlist cpp = parsePlaylist(file, bytes);
        const auto t1 = std::chrono::steady_clock::now();
        // The Rust reader alone, through the C ABI (what the shim wraps; no conversion, no wire).
        GeodeRsPlaylist raw{};
        geode_rs_playlist_parse(reinterpret_cast<const uint8_t*>(file.data()), file.size(),
                                reinterpret_cast<const uint8_t*>(bytes.data()), bytes.size(), &raw);
        geode_rs_playlist_free(&raw);
        const auto t2 = std::chrono::steady_clock::now();
        const Playlist rust = parsePlaylistRust(file, bytes);
        const auto t3 = std::chrono::steady_clock::now();
        const std::string cppWire = playlistWire(cpp);
        const std::string rustWire = playlistWire(rust);
        formats[static_cast<int>(cpp.format)]++;
        cppNs += std::chrono::duration_cast<std::chrono::nanoseconds>(t1 - t0).count();
        abiNs += std::chrono::duration_cast<std::chrono::nanoseconds>(t2 - t1).count();
        rustNs += std::chrono::duration_cast<std::chrono::nanoseconds>(t3 - t2).count();
        checksum += cppWire.size() + rustWire.size();
        std::string why;
        if (!same(cpp, rust, why)) {
            ++failures;
            std::printf("FAIL case %u (generated), file \"%s\", %zu bytes:\n  %s\n  input: \"%s\"\n", i,
                        escape(file).c_str(), bytes.size(), why.c_str(), escape(bytes.substr(0, 4096)).c_str());
            if (failures > 10) {
                std::printf("stopping after 10 failures\n");
                break;
            }
        }
        // The location helper on the same bytes.
        if (playlistBaseName(bytes) != playlistBaseNameRust(bytes)) {
            ++failures;
            std::printf("FAIL case %u base name of \"%s\"\n", i, escape(bytes.substr(0, 256)).c_str());
        }
    }

    const double cppMs = static_cast<double>(cppNs) / 1e6;
    const double abiMs = static_cast<double>(abiNs) / 1e6;
    const double rustMs = static_cast<double>(rustNs) / 1e6;
    const double perCase = static_cast<double>(kCases + moduleCases().size());
    std::printf("playlist_diff_test: %u generated + %zu module cases, checksum %llu\n", kCases,
                moduleCases().size(), static_cast<unsigned long long>(checksum));
    std::printf("  formats read: m3u %zu, pls %zu, xspf %zu, unreadable %zu\n", formats[1], formats[2],
                formats[3], formats[0]);
    std::printf("  C++  parse:           %8.2f ms  (%6.0f ns/case)\n", cppMs, cppNs / perCase);
    std::printf("  Rust parse (C ABI):   %8.2f ms  (%6.0f ns/case)  %.2fx\n", abiMs, abiNs / perCase,
                cppMs > 0 ? abiMs / cppMs : 0.0);
    std::printf("  Rust parse + shim:    %8.2f ms  (%6.0f ns/case)  %.2fx\n", rustMs, rustNs / perCase,
                cppMs > 0 ? rustMs / cppMs : 0.0);
    if (failures != 0) {
        std::printf("playlist_diff_test: %d failure(s)\n", failures);
        return 1;
    }
    std::printf("playlist_diff_test: all passed\n");
    return 0;
}
