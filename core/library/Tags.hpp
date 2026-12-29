#pragma once
#include <cstddef>
#include <optional>
#include <string>
#include <string_view>

namespace geode::library {

// What geode_tags_read hands back: the common text fields, ReplayGain, and the embedded art's size.
struct TrackTags {
    std::string title;
    std::string artist;
    std::string album;
    std::string albumArtist;
    std::string genre;
    std::string comment;
    std::string lyrics;  // as the tag holds them: plain, or the text of an .lrc
    int year = 0;
    int track = 0;
    bool hasTrackGain = false;
    float trackGainDb = 0.0f;
    bool hasTrackPeak = false;
    float trackPeak = 0.0f;
    bool hasAlbumGain = false;
    float albumGainDb = 0.0f;
    bool hasAlbumPeak = false;
    float albumPeak = 0.0f;
    size_t artBytes = 0;
    int durationMs = 0;
};

// A field left as std::nullopt is left unchanged by writeTags; an engaged empty string (or 0) clears it.
struct TrackTagEdit {
    std::optional<std::string> title;
    std::optional<std::string> artist;
    std::optional<std::string> album;
    std::optional<std::string> albumArtist;
    std::optional<std::string> genre;
    std::optional<std::string> comment;
    std::optional<int> year;  // 0 clears it
    std::optional<int> track;
};

// `edit` without the fields the file already holds. TagLib rewrites a whole frame for each field it is handed: setting
// the year again turns "2004-05-12" into "2004", and the track number again turns "3/12" into "3".
inline TrackTagEdit changesOnly(TrackTagEdit edit, const TrackTags& held) {
    if (edit.title == held.title) edit.title.reset();
    if (edit.artist == held.artist) edit.artist.reset();
    if (edit.album == held.album) edit.album.reset();
    if (edit.albumArtist == held.albumArtist) edit.albumArtist.reset();
    if (edit.genre == held.genre) edit.genre.reset();
    if (edit.comment == held.comment) edit.comment.reset();
    if (edit.year == held.year) edit.year.reset();
    if (edit.track == held.track) edit.track.reset();
    return edit;
}
inline bool changesNothing(const TrackTagEdit& e) {
    return !e.title && !e.artist && !e.album && !e.albumArtist && !e.genre && !e.comment && !e.year && !e.track;
}

// What one read may cost. The file is whatever the user's storage holds, and TagLib takes a tag's length from the
// file: without these a few header bytes ask it for hundreds of megabytes. A file past any of them reads as one
// TagLib cannot parse, and plays without its tags.
constexpr long long kMaxTagFileBytes = 4LL << 30;
// Every byte TagLib reads from the file, tags, pictures and the frames it measures the length by together.
constexpr size_t kMaxTagReadBytes = size_t{64} << 20;
constexpr size_t kMaxTagPictures = 64;
constexpr size_t kMaxTagArtBytes = size_t{32} << 20;

// The bytes one read may still take from the file: each block asked for is cut to what is left.
struct TagReadBudget {
    size_t left = kMaxTagReadBytes;
    bool spent = false;  // a block was cut short: what was parsed is not the file

    // How much of a block of `wanted` bytes may be read.
    size_t grant(size_t wanted) {
        if (wanted > left) spent = true;
        return wanted < left ? wanted : left;
    }
    void charge(size_t read) { left -= read < left ? read : left; }
};

// The most of one text field that is handed on: a title or a comment longer than this is cut at a character's edge.
constexpr size_t kMaxTagTextBytes = size_t{64} << 10;
inline void clipTagText(std::string& text) {
    if (text.size() <= kMaxTagTextBytes) return;
    size_t end = kMaxTagTextBytes;
    while (end > 0 && (static_cast<unsigned char>(text[end]) & 0xC0) == 0x80) --end;
    text.resize(end);
}

// The longest lyrics handed on. Longer ones are none, as an .lrc file of that size is, and are never cut.
constexpr size_t kMaxTagLyricsBytes = size_t{1} << 20;
inline bool tagLyricsAllowed(size_t bytes) { return bytes > 0 && bytes <= kMaxTagLyricsBytes; }

// Where a TagLib property (its keys are upper case) stands among those that hold lyrics: 0 first, -1 for any other.
// LYRICS is an ID3v2 USLT frame, an MP4 lyrics atom, or the usual Vorbis field; UNSYNCEDLYRICS is that field's other
// name; "LYRICS:..." is a USLT frame its tagger described.
constexpr int kTagLyricsRanks = 3;
inline int tagLyricsRank(std::string_view key) {
    if (key == "LYRICS") return 0;
    if (key == "UNSYNCEDLYRICS") return 1;
    return key.substr(0, 7) == "LYRICS:" ? 2 : -1;
}

inline bool tagFileSizeAllowed(long long bytes) { return bytes >= 0 && bytes <= kMaxTagFileBytes; }
inline bool tagArtAllowed(size_t pictures, size_t bytes) { return pictures <= kMaxTagPictures && bytes <= kMaxTagArtBytes; }

// Both take a file descriptor they own; it is closed before they return. readTags is false for a file TagLib cannot
// parse and for one past the limits above. writeTags touches only the fields that differ from the file's.
bool readTags(int fd, TrackTags& out);
bool writeTags(int fd, const TrackTagEdit& edit);

}  // namespace geode::library
