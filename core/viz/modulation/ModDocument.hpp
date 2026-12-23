#pragma once
#include <array>
#include <cstdint>
#include <string>
#include <string_view>

#include "viz/modulation/Adsr.hpp"
#include "viz/modulation/Lfo.hpp"
#include "viz/modulation/ReactionDna.hpp"
#include "viz/modulation/Reactions.hpp"
#include "viz/modulation/WaveRandomizer.hpp"

// The reaction routes set by hand, with their text, edits and values; and the three waves and two envelopes as saved
// before the modulation matrix (viz/modulation/ModMatrixDocument, which converts them). The shell
// keeps only the three texts (its prefs values) and asks here for the rest, so a default, a range, a
// clamp or "which target may this slot move" exists once. Pure: no GL, the host tests build it.
//
// The saved texts:
//   waves      a JSON array of up to LfoEngine::kSlots objects: enabled, source, target, wave, rateSeconds,
//              depth, polarity, curve, beats, knob, moment (enums by name)
//   envelopes  a JSON array of up to AdsrEngine::kCount objects: enabled, targets (names), attack, decay,
//              sustain, release, amount, band, gateThreshold, sustainTrack, retrigger, knob, moment
//   reactions  viz/modulation/ReactionText's "reactions/2" list; no text at all is Auto (the style's own routes play)
// Reading forgives: text that is no array gives every slot its defaults, a missing slot or field its
// default, an unknown name its default (an unknown envelope target is dropped), a number out of range the
// nearest the slot allows. A wave saved with rateHz (cycles a second) and no rateSeconds reads as its period.
namespace geode::viz {

// A route's fields, in the order playingValues() writes them.
enum class RouteField { Enabled, Source, Target, Mode, Amount, Curve, AttackSeconds, ReleaseSeconds };
constexpr int kRouteFieldCount = static_cast<int>(RouteField::ReleaseSeconds) + 1;
// The fields, then 1 while the target moves something on the style asked about.
constexpr int kRouteValues = kRouteFieldCount + 1;

// One edit of the reactions: each acts on what plays and makes that list the user's. Wire ordinals; the four
// retired ones (the Moments page's recipes and moment edits) change nothing.
enum class ReactionEdit {
    RouteSet,       // a = route, b = RouteField, value
    RouteAdd,       // one more route, while the matrix has room
    RouteRemove,    // a = route
    Retired3,
    Retired4,
    Retired5,
    Retired6,
    Clear,          // every route back to Auto
};
constexpr int kReactionEditCount = static_cast<int>(ReactionEdit::Clear) + 1;

struct ModDocument {
    using Envelopes = std::array<AdsrConfig, AdsrEngine::kCount>;

    waves::Set lfos{};
    Envelopes adsrs{};
    HandRoutes hand{};
    // The Event Responder's rows and responses as their saved lines (viz/modulation/ReactionText), kept beside the
    // routes in the same text and normalised on read; "" when there are none.
    std::string responses;

    void readLfos(std::string_view text);
    void readAdsrs(std::string_view text);
    // Text that is no reaction list leaves Auto, whatever the mask. A list that marks itself as holding no routes of
    // the user's (reactiontext::kAutoLine, written beside responses) reads as Auto too, with its responses, and so
    // does one under a mask that does not own the matrix (hand::owns: the retired Moments page's), its routes dropped.
    void readReactions(std::string_view text, std::uint32_t mask);

    std::string lfosText() const;
    std::string adsrsText() const;
    // "" while Auto and without responses.
    std::string reactionsText() const;
    // The hand mask to save beside reactionsText(); 0 while Auto.
    std::uint32_t handMask() const { return hand.user ? hand::kAll : 0u; }

    void editReactions(const StyleDna& dna, int op, int a, int b, float value);

    // Writes at most `capacity` values and returns how many it wrote.
    int playingValues(const StyleDna& dna, const std::string& styleId, float* out, int capacity) const;

    // The target ordinals a picker lists on a style, in wire order: the route editor's
    // (modtargets::kPickerReaction), or a wave slot's (0..kSlots-1, with None).
    static int targetsOffered(const std::string& styleId, int picker, int* out, int capacity);
};

}  // namespace geode::viz
