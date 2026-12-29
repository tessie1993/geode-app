#pragma once
#include <cstddef>
#include <string_view>

// How long a number's text may be before strtod or strtof is asked to read it. Bionic's strtod multiplies the whole
// number so far by ten for every digit, so its time grows with the square of the length: half a million digits in a
// shared look or a restored setting hold the main thread for seconds. Check first, and read a longer one as no number.
namespace geode {

// The longest a double needs: "-0." and 1,075 digits, written out in full down to half its smallest step (2^-1075).
inline constexpr size_t kMaxNumberChars = 1100;

// `text`, a number and nothing else, is short enough to read.
inline bool numberFits(std::string_view text) { return text.size() <= kMaxNumberChars; }

// The number at the front of `text` is, by every character one may be spelled with (hex included). Looks no further
// than the limit, so a document of many numbers is still read once through.
inline bool leadingNumberFits(std::string_view text) {
    const std::string_view head = text.substr(0, kMaxNumberChars + 1);
    return numberFits(head.substr(0, head.find_first_not_of("0123456789+-.abcdefxpABCDEFXP")));
}

}  // namespace geode
