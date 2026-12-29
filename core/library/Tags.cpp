#include "library/Tags.hpp"

#include <fileref.h>
#include <tag.h>
#include <tfilestream.h>
#include <tpropertymap.h>
#include <tvariant.h>

#include <sys/stat.h>
#include <unistd.h>

#include <algorithm>
#include <cstdlib>
#include <utility>

namespace geode::library {

namespace {

std::string utf8(const TagLib::String& s) {
    std::string text = s.toCString(true);
    clipTagText(text);
    return text;
}

TagLib::String fromUtf8(const std::string& s) { return TagLib::String(s, TagLib::String::UTF8); }

// ReplayGain text is "+1.23 dB" or "0.98"; strtof stops at the unit.
bool parseFloat(const TagLib::PropertyMap& map, const char* key, float& out) {
    if (!map.contains(key)) return false;
    const TagLib::StringList& values = map[key];
    if (values.isEmpty()) return false;
    const std::string text = utf8(values.front());
    char* end = nullptr;
    const float value = std::strtof(text.c_str(), &end);
    if (end == text.c_str()) return false;
    out = value;
    return true;
}

// TagLib closes the descriptor with the stream only once fdopen succeeded; a failed open leaves it to us.
bool opened(const TagLib::FileStream& stream, int fd) {
    if (stream.isOpen()) return true;
    ::close(fd);
    return false;
}

std::string firstOf(const TagLib::PropertyMap& map, const char* key) {
    if (!map.contains(key)) return {};
    const TagLib::StringList& values = map[key];
    return values.isEmpty() ? std::string() : utf8(values.front());
}

// The lyrics the file carries, by tagLyricsRank; "" with none. The length is checked before the text is converted
// (UTF-8 takes at least a byte a character) and again as UTF-8.
std::string lyricsOf(const TagLib::PropertyMap& map) {
    std::string best;
    int bestRank = kTagLyricsRanks;
    for (const auto& [key, values] : map) {
        const int rank = tagLyricsRank(key.to8Bit(true));
        if (rank < 0 || rank >= bestRank || values.isEmpty()) continue;
        if (!tagLyricsAllowed(values.front().size())) continue;
        std::string text = values.front().to8Bit(true);
        if (!tagLyricsAllowed(text.size())) continue;
        best = std::move(text);
        bestRank = rank;
    }
    return best;
}

// The pictures' bytes together; false when there are more of them, or more bytes, than a track's art may be.
bool pictureBytes(const TagLib::FileRef& ref, size_t& total) {
    total = 0;
    const TagLib::List<TagLib::VariantMap> pictures = ref.complexProperties("PICTURE");
    if (pictures.size() > kMaxTagPictures) return false;
    for (const TagLib::VariantMap& picture : pictures) {
        if (picture.contains("data")) total += picture["data"].toByteVector().size();
    }
    return tagArtAllowed(pictures.size(), total);
}

// The file as TagLib reads it for readTags: every block comes out of the budget, so a length field in the file
// cannot make TagLib allocate or scan more than the budget holds.
class BudgetedStream : public TagLib::FileStream {
public:
    explicit BudgetedStream(int fd) : TagLib::FileStream(fd, true) {}

    TagLib::ByteVector readBlock(size_t length) override {
        TagLib::ByteVector block = TagLib::FileStream::readBlock(budget_.grant(length));
        budget_.charge(block.size());
        return block;
    }

    bool spent() const { return budget_.spent; }

private:
    TagReadBudget budget_;
};

bool sizeAllowed(int fd) {
    struct stat st {};
    return ::fstat(fd, &st) == 0 && tagFileSizeAllowed(static_cast<long long>(st.st_size));
}

}  // namespace

bool readTags(int fd, TrackTags& out) {
    if (!sizeAllowed(fd)) {
        ::close(fd);
        return false;
    }
    BudgetedStream stream(fd);
    if (!opened(stream, fd)) return false;
    TagLib::FileRef ref(&stream, true, TagLib::AudioProperties::Average);
    if (ref.isNull() || stream.spent()) return false;
    size_t artBytes = 0;
    if (!pictureBytes(ref, artBytes)) return false;
    if (const TagLib::Tag* tag = ref.tag()) {
        out.title = utf8(tag->title());
        out.artist = utf8(tag->artist());
        out.album = utf8(tag->album());
        out.genre = utf8(tag->genre());
        out.comment = utf8(tag->comment());
        out.year = static_cast<int>(tag->year());
        out.track = static_cast<int>(tag->track());
    }
    const TagLib::PropertyMap map = ref.properties();
    out.albumArtist = firstOf(map, "ALBUMARTIST");
    out.lyrics = lyricsOf(map);
    out.hasTrackGain = parseFloat(map, "REPLAYGAIN_TRACK_GAIN", out.trackGainDb);
    out.hasTrackPeak = parseFloat(map, "REPLAYGAIN_TRACK_PEAK", out.trackPeak);
    out.hasAlbumGain = parseFloat(map, "REPLAYGAIN_ALBUM_GAIN", out.albumGainDb);
    out.hasAlbumPeak = parseFloat(map, "REPLAYGAIN_ALBUM_PEAK", out.albumPeak);
    out.artBytes = artBytes;
    if (const TagLib::AudioProperties* props = ref.audioProperties()) out.durationMs = props->lengthInMilliseconds();
    return true;
}

bool writeTags(int fd, const TrackTagEdit& wanted) {
    TagLib::FileStream stream(fd, false);
    if (!opened(stream, fd)) return false;
    if (stream.readOnly()) return false;
    TagLib::FileRef ref(&stream, false, TagLib::AudioProperties::Fast);
    if (ref.isNull()) return false;
    TagLib::Tag* tag = ref.tag();
    if (!tag) return false;
    TrackTags held;
    held.title = utf8(tag->title());
    held.artist = utf8(tag->artist());
    held.album = utf8(tag->album());
    held.genre = utf8(tag->genre());
    held.comment = utf8(tag->comment());
    held.year = static_cast<int>(tag->year());
    held.track = static_cast<int>(tag->track());
    if (wanted.albumArtist) held.albumArtist = firstOf(ref.properties(), "ALBUMARTIST");
    const TrackTagEdit edit = changesOnly(wanted, held);
    if (changesNothing(edit)) return true;
    if (edit.title) tag->setTitle(fromUtf8(*edit.title));
    if (edit.artist) tag->setArtist(fromUtf8(*edit.artist));
    if (edit.album) tag->setAlbum(fromUtf8(*edit.album));
    if (edit.genre) tag->setGenre(fromUtf8(*edit.genre));
    if (edit.comment) tag->setComment(fromUtf8(*edit.comment));
    if (edit.year) tag->setYear(static_cast<unsigned int>(std::max(0, *edit.year)));
    if (edit.track) tag->setTrack(static_cast<unsigned int>(std::max(0, *edit.track)));
    if (edit.albumArtist) {
        TagLib::PropertyMap map = ref.properties();
        if (edit.albumArtist->empty()) {
            map.erase("ALBUMARTIST");
        } else {
            map.replace("ALBUMARTIST", TagLib::StringList(fromUtf8(*edit.albumArtist)));
        }
        ref.setProperties(map);
    }
    if (!ref.save()) return false;
    return true;
}

}  // namespace geode::library
