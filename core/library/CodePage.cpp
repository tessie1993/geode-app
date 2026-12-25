#include "library/CodePage.hpp"

#include <cstddef>

namespace geode::library {
namespace {

constexpr bool within(unsigned b, unsigned low, unsigned high) { return b >= low && b <= high; }

struct Bytes {
    std::string_view text;
    size_t size() const { return text.size(); }
    // 0 past the end, which no letter's second byte is.
    unsigned operator[](size_t i) const { return i < text.size() ? static_cast<unsigned char>(text[i]) : 0u; }
};

// The bytes of the UTF-8 letter at `i`, 0 when none starts there.
size_t utf8Length(const Bytes& b, size_t i) {
    const auto follows = [&](size_t n) {
        for (size_t k = 1; k <= n; ++k) {
            if (!within(b[i + k], 0x80, 0xBF)) return false;
        }
        return true;
    };
    if (within(b[i], 0xC2, 0xDF) && follows(1)) return 2;
    // Those that could be shorter, the surrogates and what lies past the last letter are not UTF-8.
    const unsigned low = b[i] == 0xE0 ? 0xA0 : b[i] == 0xF0 ? 0x90 : 0x80;
    const unsigned high = b[i] == 0xED ? 0x9F : b[i] == 0xF4 ? 0x8F : 0xBF;
    if (!within(b[i + 1], low, high)) return 0;
    if (within(b[i], 0xE0, 0xEF) && follows(2)) return 3;
    if (within(b[i], 0xF0, 0xF4) && follows(3)) return 4;
    return 0;
}

// A file cut off or damaged in a place is still UTF-8: another code page's letters hardly ever read as it.
bool readsAsUtf8(const Bytes& b) {
    size_t letters = 0, stray = 0;
    for (size_t i = 0; i < b.size();) {
        const size_t n = b[i] < 0x80 ? 1 : utf8Length(b, i);
        if (n > 1) ++letters;
        if (n == 0) ++stray;
        i += n == 0 ? 1 : n;
    }
    return stray == 0 || letters > 4 * stray;
}

// What the bytes past ASCII are as letters of two bytes, which is how the East Asian code pages write.
struct Pairs {
    int gbArea = 0;     // both bytes 0xA1 up: GB2312, KS X 1001 and most of Big5
    int lowTrail = 0;   // a second byte from 0x40 to 0x7E: the rest of Big5
    int otherTrail = 0;
    int lone = 0;       // no second byte follows: a letter of one byte
    int kana = 0;       // Shift_JIS hiragana and katakana
    int shiftJisLead = 0;
    int ideographs = 0;  // gbArea from 0xB0 up, where the letters are
    int hangul = 0;      // of those, the KS X 1001 syllables' part
    int chained = 0;     // right after another of two bytes
    int accents = 0;     // of all(), and of lone: where a Latin word has its accents

    int all() const { return gbArea + lowTrail + otherTrail; }
};

constexpr bool isLatin(unsigned b) { return within(b | 0x20u, 'a', 'z'); }

// Whether one or two bytes past ASCII between `before` and `after` can be accents: they follow a small letter, or
// stand between two letters. "Constru\xE7\xE3o" and "GR\xDC\xDF" "E" have them; "MC" and one Korean syllable has not.
constexpr bool standsAsAccent(unsigned before, unsigned after) {
    return isLatin(before) && (before >= 'a' || isLatin(after));
}

Pairs pairsOf(const Bytes& b) {
    Pairs p;
    unsigned before = 0;  // the ASCII byte this one follows, 0 when it follows none
    bool afterPair = false;
    for (size_t i = 0; i < b.size();) {
        const unsigned lead = b[i], trail = b[i + 1];
        if (lead < 0x80) {
            before = lead;
            afterPair = false;
            ++i;
            continue;
        }
        const bool lone = lead == 0x80 || lead == 0xFF || trail < 0x40 || trail == 0x7F;
        if (standsAsAccent(before, trail < 0x80 ? trail : b[i + 2])) ++p.accents;
        if (afterPair && !lone) ++p.chained;
        before = 0;
        afterPair = !lone;
        if (lone) {
            ++p.lone;
            ++i;
            continue;
        }
        if (lead >= 0xA1 && trail >= 0xA1) {
            ++p.gbArea;
            if (lead >= 0xB0) ++p.ideographs;
            if (within(lead, 0xB0, 0xC8)) ++p.hangul;
        } else if (trail < 0x7F) {
            ++p.lowTrail;
        } else {
            ++p.otherTrail;
        }
        if (within(lead, 0x81, 0x9F)) ++p.shiftJisLead;
        if ((lead == 0x82 && within(trail, 0x9F, 0xF1)) || (lead == 0x83 && within(trail, 0x40, 0x96))) ++p.kana;
        i += 2;
    }
    return p;
}

// From 0xC0 up, and the Russian and Ukrainian letters below it (yo, i, yi, ye).
constexpr bool isCyrillic(unsigned b) {
    return b >= 0xC0 || b == 0xA8 || b == 0xB8 || b == 0xB2 || b == 0xB3 || b == 0xAF || b == 0xBF || b == 0xAA || b == 0xBA;
}

// windows-1251 has its letters next to each other in words, the small ones from 0xE0. The East Asian pages spread
// their second bytes over the whole range, and leave no letter without one.
bool readsAsCyrillic(const Bytes& b, const Pairs& p) {
    int high = 0, letters = 0, small = 0, inWords = 0;
    for (size_t i = 0; i < b.size(); ++i) {
        if (b[i] < 0x80) continue;
        ++high;
        if (!isCyrillic(b[i])) continue;
        ++letters;
        if (b[i] >= 0xE0) ++small;
        if (isCyrillic(b[i + 1]) || (i > 0 && isCyrillic(b[i - 1]))) ++inWords;
    }
    return letters * 10 >= high * 8 && inWords * 10 >= letters * 8 && (p.lone > 0 || small * 10 >= letters * 6);
}

}  // namespace

const char* codePageOf(std::string_view text) {
    const Bytes b{text};
    if (b[0] == 0xFF && b[1] == 0xFE) return "UTF-16LE";
    if (b[0] == 0xFE && b[1] == 0xFF) return "UTF-16BE";
    if (readsAsUtf8(b)) return "UTF-8";
    const Pairs p = pairsOf(b);
    // Names in kanji alone have no kana, but their letters stand next to each other.
    if (p.shiftJisLead * 2 > p.all() && (p.kana * 10 >= p.all() || p.chained * 2 >= p.all())) return "windows-31j";
    if (p.accents * 2 >= p.all() + p.lone) return "windows-1252";
    if (readsAsCyrillic(b, p)) return "windows-1251";
    // Letters that stand alone among ASCII ones are accents.
    if (p.gbArea * 10 < p.all() * 3 || p.lone * 20 > p.all()) return "windows-1252";
    if (p.lowTrail * 10 >= p.all()) return "Big5";
    return p.hangul * 10 >= p.ideographs * 9 ? "windows-949" : "GB18030";
}

}  // namespace geode::library
