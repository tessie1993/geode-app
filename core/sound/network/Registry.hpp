#pragma once
#include <cstdint>
#include <memory>
#include <span>
#include <string_view>

#include "sound/network/Operator.hpp"

// The operators an analysis network may be built from, as data: each one's name in the file, its settings with their
// defaults and ranges, its inputs and outputs, and how to make one. docs/analysis-network.md shows how to add one.
namespace geode::sound::net {

// The most inputs one node lists: a whole set of drum or band detectors joined into one wire.
inline constexpr int kMaxInputs = 16;
inline constexpr int kMaxSettings = 16;
// The longest window of audio, 0.74 s at 44.1 kHz: twice the engine's longest transform, its pitch reading at 16384.
inline constexpr int kMaxWindow = 32768;

enum class SettingKind : uint8_t {
    Number,
    Whole,   // a whole number
    Power,   // a power of two, as a transform's size is
    Flag,    // true or false, read as 1 or 0
    Choice,  // one of `choices`, read as its place in the list
};

struct SettingInfo {
    const char* key;
    SettingKind kind;
    float fallback;
    float lo;
    float hi;
    const char* choices;  // "a|b|c", Choice only
    const char* unit;     // "s", "Hz", or ""
};

constexpr SettingInfo number(const char* key, float fallback, float lo, float hi, const char* unit = "") {
    return {key, SettingKind::Number, fallback, lo, hi, "", unit};
}
constexpr SettingInfo whole(const char* key, int fallback, int lo, int hi, const char* unit = "") {
    return {key, SettingKind::Whole, static_cast<float>(fallback), static_cast<float>(lo), static_cast<float>(hi), "", unit};
}
constexpr SettingInfo powerOfTwo(const char* key, int fallback, int lo, int hi, const char* unit = "") {
    return {key, SettingKind::Power, static_cast<float>(fallback), static_cast<float>(lo), static_cast<float>(hi), "", unit};
}
constexpr SettingInfo flag(const char* key, bool fallback) { return {key, SettingKind::Flag, fallback ? 1.0f : 0.0f, 0.0f, 1.0f, "", ""}; }
constexpr SettingInfo choice(const char* key, const char* choices, int fallback = 0) {
    return {key, SettingKind::Choice, static_cast<float>(fallback), 0.0f, 0.0f, choices, ""};
}

struct OperatorType {
    const char* name;
    // As many inputs as least: fixed. More: the last ones may be left out. A list is up to kMaxInputs of the same kind.
    int minInputs;
    int maxInputs;
    const char* inputs;   // what each is, for a message or an editor: "magnitude|gate"
    const char* outputs;  // the names a wire asks for, "rms|peak". A wire that names none takes the first
    std::span<const SettingInfo> settings;  // configure()'s, in this order
    std::unique_ptr<Operator> (*make)();
    // For an operator that reads a window of audio: how many samples of it, so the audio's windows are made that long.
    // It must read just the last ones, or what another operator asks for would change what this one hears.
    int (*window)(const Format& format, std::span<const float> settings) = nullptr;
    // What the settings get wrong between them ("high must be above low"), null when nothing.
    const char* (*wrong)(std::span<const float> settings) = nullptr;
    // What the channels of each output are called, so a wire can take one by its name: "kick|snare|hat;;peak", one list for
    // each output in order, the last empty ones left out. An empty list: picked by place alone. One that has names is always
    // that many channels wide.
    const char* channels = "";
};

template <class T>
std::unique_ptr<Operator> make() {
    return std::make_unique<T>();
}

using Registry = std::span<const OperatorType* const>;

// Every operator the app has: the one table, in Registry.cpp.
Registry operators();
// Null for a word that names none.
const OperatorType* findOperator(Registry registry, std::string_view name);

// A word's place in "a|b|c", -1 when it is not there; the word at a place, "" past the end; and how many there are.
int placeOf(std::string_view words, std::string_view word);
std::string_view wordAt(std::string_view words, int place);
int wordCount(std::string_view words);
// `count` words of the list from the one at `first`, as a list. They must be there.
std::string_view wordsFrom(std::string_view words, int first, int count);
// The names of an output's channels, "a|b|c", "" when it has none.
std::string_view channelNames(const OperatorType& type, int output);

}  // namespace geode::sound::net
