// Host-side checks for the budget a tag read runs under (core/library/Tags.hpp, #1563): the bytes TagLib may take
// from one file, the file's size, its pictures, the length of a text field, and which property
// is its lyrics. TagLib itself is not built here.
#include <cstdio>
#include <string>

#include "library/Tags.hpp"

using namespace geode::library;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

void readBudget() {
    TagReadBudget b;
    check(b.grant(1024) == 1024 && !b.spent, "a block inside the budget is read whole");
    b.charge(1024);
    check(b.left == kMaxTagReadBytes - 1024, "and is taken from it");
    check(b.grant(b.left) == b.left && !b.spent, "the last of the budget may be read");
    // The length an ID3v2 header can claim: 256 MB.
    const size_t huge = size_t{1} << 28;
    check(b.grant(huge) == b.left && b.spent, "a block past the budget is cut to what is left");
    b.charge(b.left);
    check(b.left == 0 && b.grant(1) == 0 && b.grant(huge) == 0, "a spent budget reads nothing more");
    b.charge(10);
    check(b.left == 0, "and never goes below nothing");
    TagReadBudget many;
    for (size_t i = 0; i <= kMaxTagReadBytes / 4096; ++i) many.charge(many.grant(4096));
    check(many.spent && many.left == 0, "small blocks run it out as one large one does");
}

// TagLib rewrites every field it is handed, so an edit may hold only what differs from the file.
void edits() {
    TrackTags held;
    held.title = "Song";
    held.comment = "My own notes";
    held.year = 2004;
    held.track = 3;
    TrackTagEdit edit;
    edit.title = "New name";
    edit.artist = "";
    edit.comment = "My own notes";
    edit.year = 2004;
    edit.track = 4;
    const TrackTagEdit left = changesOnly(edit, held);
    check(left.title == "New name" && left.track == 4, "what differs is written");
    check(!left.comment && !left.year, "what the file already says is not: its date stays whole");
    check(!left.artist, "clearing a field the file does not have writes nothing");
    check(!left.album && !left.genre && !left.albumArtist, "a field nobody asked about stays");
    check(!changesNothing(left) && changesNothing(changesOnly(TrackTagEdit{}, held)), "an edit of nothing is known as one");
    TrackTagEdit clear;
    clear.comment = "";
    clear.year = 0;
    const TrackTagEdit cleared = changesOnly(clear, held);
    check(cleared.comment == "" && cleared.year == 0, "an emptied field is cleared");
}

void sizes() {
    check(tagFileSizeAllowed(0) && tagFileSizeAllowed(kMaxTagFileBytes), "a file up to the limit is read");
    check(!tagFileSizeAllowed(kMaxTagFileBytes + 1) && !tagFileSizeAllowed(-1), "a larger one, or no size, is not");
    check(tagArtAllowed(0, 0) && tagArtAllowed(kMaxTagPictures, kMaxTagArtBytes), "art up to both limits is counted");
    check(!tagArtAllowed(kMaxTagPictures + 1, 0), "too many pictures is over");
    check(!tagArtAllowed(1, kMaxTagArtBytes + 1), "too many bytes of them is over");
    check(kMaxTagArtBytes < kMaxTagReadBytes, "the art fits inside what may be read");
}

void text() {
    std::string shortText = "title";
    clipTagText(shortText);
    check(shortText == "title", "a short field is kept");
    std::string longText(kMaxTagTextBytes + 100, 'a');
    clipTagText(longText);
    check(longText.size() == kMaxTagTextBytes, "a long one is cut to the limit");
    // U+00E9 is two bytes; an odd start puts one across the limit.
    std::string accented = "a";
    while (accented.size() < kMaxTagTextBytes + 8) accented += "\xC3\xA9";
    clipTagText(accented);
    check(accented.size() == kMaxTagTextBytes - 1 && static_cast<unsigned char>(accented.back()) == 0xA9, "the cut falls between characters");
}

void lyrics() {
    check(tagLyricsRank("LYRICS") == 0, "the plain lyrics property comes first");
    check(tagLyricsRank("UNSYNCEDLYRICS") == 1, "then the Vorbis field's other name");
    check(tagLyricsRank("LYRICS:ENGLISH") == 2, "then a described ID3v2 frame");
    check(tagLyricsRank("LYRICSWRITER") == -1 && tagLyricsRank("LYRICIST") == -1 && tagLyricsRank("") == -1,
          "who wrote the words is not the words");
    check(tagLyricsRank("LYRICS:X") < kTagLyricsRanks, "every rank is below the count of them");
    check(!tagLyricsAllowed(0) && tagLyricsAllowed(1) && tagLyricsAllowed(kMaxTagLyricsBytes), "lyrics up to the limit");
    check(!tagLyricsAllowed(kMaxTagLyricsBytes + 1), "longer ones are none");
}

}  // namespace

int main() {
    readBudget();
    edits();
    sizes();
    text();
    lyrics();
    if (failures == 0) std::printf("tags_budget_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
