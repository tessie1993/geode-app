#include "sound/network/Registry.hpp"

#include "sound/network/Builtins.hpp"
#include "sound/ops/BandPan.hpp"
#include "sound/ops/BassChordOp.hpp"
#include "sound/ops/ContrastOp.hpp"
#include "sound/ops/DrumHits.hpp"
#include "sound/ops/DrumOnsetsOp.hpp"
#include "sound/ops/PartialsOp.hpp"
#include "sound/ops/SharpBass.hpp"
#include "sound/ops/Split.hpp"

namespace geode::sound::net {

namespace {

// One line an operator. Addresses of constants, so nothing runs before main() and nothing depends on link order.
constexpr const OperatorType* kOperators[] = {
    &kAudio,
    &kSpectrum,
    &kBands,
    &kLevel,
    &ops::kSharpBassType,
    &ops::kSplitType,
    &ops::kBandPanType,
    &ops::kDrumOnsetsType,
    &ops::kDrumHitsType,
    &ops::kContrastType,
    &ops::kPartialsType,
    &ops::kBassChordType,
};

}  // namespace

Registry operators() { return kOperators; }

const OperatorType* findOperator(Registry registry, std::string_view name) {
    for (const OperatorType* type : registry) {
        if (name == type->name) return type;
    }
    return nullptr;
}

std::string_view wordAt(std::string_view words, int place) {
    for (; place > 0; --place) {
        const size_t bar = words.find('|');
        if (bar == std::string_view::npos) return {};
        words.remove_prefix(bar + 1);
    }
    return place < 0 ? std::string_view() : words.substr(0, words.find('|'));
}

int placeOf(std::string_view words, std::string_view word) {
    for (int place = 0; place < wordCount(words); ++place) {
        if (wordAt(words, place) == word) return place;
    }
    return -1;
}

int wordCount(std::string_view words) {
    if (words.empty()) return 0;
    int count = 1;
    for (const char c : words) count += c == '|' ? 1 : 0;
    return count;
}

}  // namespace geode::sound::net
