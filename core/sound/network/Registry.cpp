#include "sound/network/Registry.hpp"

#include "sound/network/Builtins.hpp"
#include "sound/network/Engine.hpp"
#include "sound/ops/Attacks.hpp"
#include "sound/ops/Clocks.hpp"
#include "sound/ops/Density.hpp"
#include "sound/ops/Drive.hpp"
#include "sound/ops/Energy.hpp"
#include "sound/ops/Events.hpp"
#include "sound/ops/Flux.hpp"
#include "sound/ops/Levels.hpp"
#include "sound/ops/Melody.hpp"
#include "sound/ops/Song.hpp"
#include "sound/ops/SpectrumRow.hpp"
#include "sound/ops/Stereo.hpp"
#include "sound/ops/Tone.hpp"
#include "sound/ops/Arp.hpp"
#include "sound/ops/Runs.hpp"
#include "sound/ops/BandPan.hpp"
#include "sound/ops/BassChordOp.hpp"
#include "sound/ops/ContrastOp.hpp"
#include "sound/ops/DrumHits.hpp"
#include "sound/ops/DrumOnsetsOp.hpp"
#include "sound/ops/Glide.hpp"
#include "sound/ops/Notes.hpp"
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
    &kEngine,
    &ops::kLevelsType,
    &ops::kSpectrumRowType,
    &ops::kToneType,
    &ops::kFluxType,
    &ops::kEnergyType,
    &ops::kStereoType,
    &ops::kAttacksType,
    &ops::kEventsType,
    &ops::kMelodyType,
    &ops::kClocksType,
    &ops::kSongType,
    &ops::kDriveType,
    &ops::kSharpBassType,
    &ops::kSplitType,
    &ops::kBandPanType,
    &ops::kDrumOnsetsType,
    &ops::kDrumHitsType,
    &ops::kContrastType,
    &ops::kPartialsType,
    &ops::kBassChordType,
    &ops::kNotesType,
    &ops::kGlideType,
    &ops::kArpType,
    &ops::kRunsType,
    &ops::kDensityType,
    &ops::kPassageType,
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

std::string_view wordsFrom(std::string_view words, int first, int count) {
    const std::string_view from = wordAt(words, first);
    const std::string_view last = wordAt(words, first + count - 1);
    return {from.data(), static_cast<size_t>(last.data() + last.size() - from.data())};
}

std::string_view channelNames(const OperatorType& type, int output) {
    std::string_view lists = type.channels;
    for (; output > 0; --output) {
        const size_t end = lists.find(';');
        if (end == std::string_view::npos) return {};
        lists.remove_prefix(end + 1);
    }
    return lists.substr(0, lists.find(';'));
}

}  // namespace geode::sound::net
