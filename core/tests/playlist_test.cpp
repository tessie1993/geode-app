// Host-side checks for the playlist file reader (core/library/Playlist): M3U, PLS and XSPF, the names, the
// durations and the DOCTYPE refusal, then the C ABI's wire text. Built and run by CI ("Native host tests").
#include <chrono>
#include <cstdio>
#include <string>

#include "api/geode_api.h"
#include "library/Playlist.hpp"

using geode::library::kUnknownDuration;
using geode::library::parsePlaylist;
using geode::library::Playlist;
using geode::library::PlaylistFormat;
using geode::library::playlistBaseName;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

void m3uKeepsTitlesAndDurationsPerEntry() {
    const Playlist p = parsePlaylist("mix.m3u",
                                     "#EXTM3U\n#PLAYLIST: Road trip \n#EXTINF:215, Song A\nmusic/a.mp3\n"
                                     "\n#EXTINF:-1,Song B\r\nb.flac\n#EXTINF:93\nc.ogg\nd.wav\n");
    check(p.ok && p.format == PlaylistFormat::M3u, "m3u read");
    check(p.name == "Road trip", "#PLAYLIST names it");
    check(p.entries.size() == 4, "four entries");
    check(p.entries[0].location == "music/a.mp3" && p.entries[0].title == "Song A", "title is trimmed");
    check(p.entries[0].durationMs == 215000, "seconds become ms");
    check(p.entries[1].title == "Song B" && p.entries[1].durationMs == kUnknownDuration, "-1 is unknown");
    check(p.entries[2].title.empty() && p.entries[2].durationMs == 93000, "an EXTINF with no comma has no title");
    check(p.entries[3].title.empty() && p.entries[3].durationMs == kUnknownDuration, "info is used once");
}

void m3uWithoutAHeaderOrNameUsesTheFileName() {
    const Playlist p = parsePlaylist("Evening.M3U8", "\xEF\xBB\xBF" "one.mp3\r\ntwo.mp3\r");
    check(p.ok && p.format == PlaylistFormat::M3u, "the extension picks m3u when the text says nothing");
    check(p.name == "Evening", "the name is the file's stem");
    check(p.entries.size() == 2 && p.entries[0].location == "one.mp3", "a BOM and CR line ends are skipped");
}

void plsIsOrderedByItsNumbers() {
    const Playlist p = parsePlaylist("list.pls",
                                     "[playlist]\nNumberOfEntries=3\nFile2=b.mp3\nTitle2=Beta\nLength2=61\n"
                                     "File1=a.mp3\nLength1=-1\nFile10=c.mp3\nTitle10= Gamma \nLength10=oops\nVersion=2\n");
    check(p.ok && p.format == PlaylistFormat::Pls, "pls read");
    check(p.name == "list", "a pls is named by its file");
    check(p.entries.size() == 3, "three entries");
    check(p.entries[0].location == "a.mp3" && p.entries[0].durationMs == kUnknownDuration, "file 1 first");
    check(p.entries[1].location == "b.mp3" && p.entries[1].title == "Beta" && p.entries[1].durationMs == 61000,
          "file 2 second");
    check(p.entries[2].location == "c.mp3" && p.entries[2].title == "Gamma" && p.entries[2].durationMs == kUnknownDuration,
          "file 10 after 2, a bad length unknown");
}

void xspfReadsTracksAndDecodesText() {
    const Playlist p = parsePlaylist(
        "x.xspf",
        "<?xml version=\"1.0\"?><playlist version=\"1\" xmlns=\"http://xspf.org/ns/0/\"><title>Fav &amp; more</title>"
        "<trackList><track><location>file:///sdcard/Music/Caf%C3%A9.mp3</location><title>A &lt;b&gt; &#65;</title>"
        "<duration>180000</duration></track><track><title>No place</title></track>"
        "<x:track><x:location>b.mp3</x:location><x:duration>-5</x:duration></x:track></trackList></playlist>");
    check(p.ok && p.format == PlaylistFormat::Xspf, "xspf read");
    check(p.name == "Fav & more", "the playlist title is decoded");
    check(p.entries.size() == 2, "a track with no location is dropped");
    check(p.entries[0].title == "A <b> A" && p.entries[0].durationMs == 180000, "entities and ms");
    check(p.entries[0].baseName == "Caf\xC3\xA9.mp3", "the base name is percent-decoded");
    check(p.entries[1].location == "b.mp3" && p.entries[1].durationMs == kUnknownDuration, "prefixed tags, negative unknown");
}

// 4 MB of entities took a minute when each was replaced in place; in one pass it is a blink.
void xspfDecodesATitleMadeOfEntities() {
    std::string title;
    const size_t count = 800'000;
    for (size_t i = 0; i < count; ++i) title += "&amp;";
    const auto began = std::chrono::steady_clock::now();
    const Playlist p = parsePlaylist("x.xspf", "<playlist><trackList><track><location>a.mp3</location><title>" + title +
                                                   "</title></track></trackList></playlist>");
    const auto took = std::chrono::steady_clock::now() - began;
    check(p.ok && p.entries.size() == 1 && p.entries[0].title == std::string(count, '&'), "every entity is decoded");
    check(took < std::chrono::seconds(10), "in time that grows with the text, not with its square");
    const Playlist twice = parsePlaylist("x.xspf",
                                         "<playlist><trackList><track><location>a</location><title>&amp;lt;</title>"
                                         "</track></trackList></playlist>");
    check(twice.entries.size() == 1 && twice.entries[0].title == "&lt;", "a decoded & does not start another entity");
}

void xspfRefusesWhatCannotBeTrusted() {
    const Playlist doctype = parsePlaylist("x.xspf", "<!DOCTYPE playlist [<!ENTITY e SYSTEM \"file:///x\">]><playlist><trackList/></playlist>");
    check(!doctype.ok && doctype.why.find("DOCTYPE") != std::string::npos, "a DOCTYPE is refused");
    const Playlist none = parsePlaylist("x.xspf", "<playlist><title>t</title></playlist>");
    check(!none.ok && none.why == "no <trackList> element", "no trackList");
    const Playlist unclosed = parsePlaylist("x.xspf", "<playlist><trackList><track><location>a</location>");
    check(!unclosed.ok, "an unclosed trackList is not read");
    // Opening tags with no '>' after them: one pass, not a search to the end from each (it would not finish).
    std::string open = "<playlist><trackList>";
    for (int i = 0; i < 200000; ++i) open += "<track ";
    open += "</trackList></playlist>";
    const Playlist endless = parsePlaylist("x.xspf", open);
    check(endless.entries.empty(), "opening tags that never end hold no tracks");
}

void unknownFilesAreUnreadable() {
    const Playlist p = parsePlaylist("notes.txt", "hello\nworld\n");
    check(!p.ok && p.why == "not an M3U, PLS or XSPF playlist", "plain text is refused");
    check(parsePlaylist("", "").format == PlaylistFormat::None, "empty is none");
}

void contentBeatsTheExtension() {
    check(parsePlaylist("a.txt", "#EXTM3U\nx.mp3").format == PlaylistFormat::M3u, "header wins over .txt");
    check(parsePlaylist("a.m3u", "[Playlist]\nFile1=x.mp3").format == PlaylistFormat::Pls, "[playlist] wins over .m3u");
}

void baseNamesIgnoreFoldersQueriesAndEscapes() {
    check(playlistBaseName("C:\\Music\\Song.MP3") == "Song.MP3", "windows folders");
    check(playlistBaseName("/a/b/c.flac") == "c.flac", "unix folders");
    check(playlistBaseName("http://h/p/My%20Song.mp3?x=1#t") == "My Song.mp3", "url query, fragment, escape");
    check(playlistBaseName("odd%2") == "odd%2", "a broken escape stays");
    check(playlistBaseName("a?b/c.mp3") == "c.mp3", "a question mark outside a url is part of the path");
}

void cAbiHandsOverTheWireText() {
    const std::string file = "#EXTM3U\n#EXTINF:77,T\nf/a.mp3\n";
    const auto* data = reinterpret_cast<const unsigned char*>(file.data());
    char tiny[4];
    const int need = geode_playlist_parse("p.m3u", data, static_cast<int>(file.size()), tiny, sizeof tiny);
    std::string text(static_cast<size_t>(need) + 1, '\0');
    check(geode_playlist_parse("p.m3u", data, static_cast<int>(file.size()), text.data(), static_cast<int>(text.size())) == need,
          "the same length twice");
    text.resize(static_cast<size_t>(need));
    check(text == std::string("O\x1f") + "p\x1e" + "f/a.mp3\x1f" + "T\x1f" + "77000\x1f" + "a.mp3", "the wire text");
    const int refused = geode_playlist_parse(nullptr, nullptr, 0, nullptr, 0);
    check(refused > 0, "null arguments read as an empty, unreadable file");
    std::string bad(static_cast<size_t>(refused) + 1, '\0');
    geode_playlist_parse(nullptr, nullptr, 0, bad.data(), static_cast<int>(bad.size()));
    check(bad[0] == 'E', "an unreadable file starts with E");
}

}  // namespace

// #1542: a file is refused by its length, by its entries and by its wire text, each before the next is built.
void limitsRefuseTheWholeFile() {
    using geode::library::kMaxPlaylistBytes;
    using geode::library::kMaxPlaylistEntries;
    using geode::library::playlistWire;
    const auto refused = [](const Playlist& p) { return !p.ok && p.entries.empty() && !p.why.empty(); };

    std::string m3u = "#EXTM3U\n";
    for (size_t i = 0; i < kMaxPlaylistEntries; ++i) m3u += "a\n";
    check(parsePlaylist("x.m3u", m3u).entries.size() == kMaxPlaylistEntries, "an m3u of the most entries reads");
    check(refused(parsePlaylist("x.m3u", m3u + "a\n")), "one more entry is refused");
    check(parsePlaylist("x.m3u", m3u + "\n#comment\n\n").ok, "lines that are no entry do not count");

    std::string pls = "[playlist]\n";
    for (size_t i = 1; i <= kMaxPlaylistEntries; ++i) pls += "File" + std::to_string(i) + "=a\n";
    check(parsePlaylist("x.pls", pls).entries.size() == kMaxPlaylistEntries, "a pls of the most entries reads");
    check(refused(parsePlaylist("x.pls", pls + "File0=a\n")), "one more file is refused");
    std::string titles = "[playlist]\n";
    for (size_t i = 0; i < kMaxPlaylistEntries + 2; ++i) titles += "Title" + std::to_string(i) + "=a\n";
    check(refused(parsePlaylist("x.pls", titles)), "titles with no file are counted too");

    std::string xspf = "<playlist><trackList>";
    for (size_t i = 0; i < kMaxPlaylistEntries; ++i) xspf += "<track><location>a</location></track>";
    check(parsePlaylist("x.xspf", xspf + "</trackList></playlist>").entries.size() == kMaxPlaylistEntries,
          "an xspf of the most tracks reads");
    check(refused(parsePlaylist("x.xspf", xspf + "<track><location>a</location></track></trackList></playlist>")),
          "one more track is refused");

    std::string big = "#EXTM3U\n" + std::string(kMaxPlaylistBytes, 'a');
    check(refused(parsePlaylist("x.m3u", big)), "a file over the byte limit is refused");
    big.resize(kMaxPlaylistBytes);
    check(parsePlaylist("x.m3u", big).entries.size() == 1, "one at the limit reads");

    Playlist wide;
    wide.ok = true;
    wide.entries.assign(4, {std::string(geode::library::kMaxPlaylistWireBytes / 4, 'a'), "", kUnknownDuration, ""});
    const std::string wire = playlistWire(wide);
    check(wire.rfind("E\x1f", 0) == 0 && wire.find('\x1e') == std::string::npos, "a wire text over its limit is the refusal alone");

    char out[64];
    const std::string over(static_cast<size_t>(GEODE_PLAYLIST_MAX_BYTES) + 1, '\n');
    geode_playlist_parse("x.m3u", reinterpret_cast<const unsigned char*>(over.data()), static_cast<int>(over.size()), out, sizeof out);
    check(out[0] == 'E', "the C ABI refuses a longer input");
}

int main() {
    limitsRefuseTheWholeFile();
    m3uKeepsTitlesAndDurationsPerEntry();
    m3uWithoutAHeaderOrNameUsesTheFileName();
    plsIsOrderedByItsNumbers();
    xspfReadsTracksAndDecodesText();
    xspfDecodesATitleMadeOfEntities();
    xspfRefusesWhatCannotBeTrusted();
    unknownFilesAreUnreadable();
    contentBeatsTheExtension();
    baseNamesIgnoreFoldersQueriesAndEscapes();
    cAbiHandsOverTheWireText();
    if (failures == 0) std::printf("playlist_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
