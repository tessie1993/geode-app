#pragma once
#include <cstdint>
#include <limits>
#include <span>
#include <string_view>

// The kinds of node a sound graph is built from (docs/sound-nodes.md), as data: each kind's name in the file, how many
// inputs it takes and its settings with their defaults and ranges. The reader, the writer, the compiler and a later
// editor all read this one table, so a setting is written once.
namespace geode::viz::nodes {

// The order of kNodeTypes. The file names a kind by its word, never by this number.
enum class NodeType : uint8_t {
    Source, Band, Bands, Channel, Constant, Math, Remap, Range, Function, Curve, Lag, Envelope, Trigger, Slope, Filter, Limit, Hold, Spring, Noise,
    Area, Count, Delay, Echo, Wave, Switch, Blend, Logic, Spread, Merge, Select, Combine, Knob, Out,
};
inline constexpr int kNodeTypeCount = static_cast<int>(NodeType::Out) + 1;

enum class SettingKind : uint8_t {
    Number,
    Whole,   // a whole number
    Flag,    // true or false
    Choice,  // one of `choices`, kept as its place in the list
    Sound,   // the name of a GeodeSoundFrame field, or of a music channel (sound/MusicChannels.hpp)
    Target,  // the name of what an Out moves
    Text,    // words for a person; left out, the page says what stands in
    Points,  // a curve's [x, y] pairs
};

struct SettingInfo {
    const char* key;
    SettingKind kind;
    // A NaN fallback marks a setting with no number of its own to fall back on: a name or the points must be given, and
    // a releaseThreshold takes threshold's value and a Knob's default its min.
    float fallback;
    float lo;
    float hi;
    const char* choices;  // "a|b|c", Choice only
    const char* unit;     // "s", "Hz", or ""
};

inline constexpr float kUnset = std::numeric_limits<float>::quiet_NaN();

struct NodeInfo {
    NodeType type;
    const char* name;
    int minInputs;
    int maxInputs;
    const char* inputs;  // what each input is, for a message or an editor: "value|trigger"
    std::span<const SettingInfo> settings;
};

inline constexpr int kMaxInputs = 8;
inline constexpr int kMaxChannels = 64;  // on one wire
inline constexpr int kMaxSettings = 13;

// Each kind's settings by place, the order of its rows in NodeTypes.cpp.
namespace set {
enum Source { kSourceName, kSourceIndex, kSourceAll };
// Bands has Band's own in the same places, then its count.
enum Band { kBandLow, kBandHigh, kBandDetect, kBandLevel, kBandPart, kBandsCount };
enum Channel { kChannelName };
enum Constant { kConstantValue };
enum Math { kMathOp, kMathPreAdd, kMathMultiply, kMathPostAdd };
enum Remap { kRemapFromLow, kRemapFromHigh, kRemapToLow, kRemapToHigh, kRemapClamp };
enum Range { kRangeMemory, kRangeLeast, kRangeFrom };
enum Function { kFunctionName, kFunctionExponent, kFunctionBase };
enum Curve { kCurvePoints, kCurveShape };
enum Lag { kLagRise, kLagFall, kLagOvershootRise, kLagOvershootFall, kLagMaxRise, kLagMaxFall };
enum Envelope { kEnvelopeDetect, kEnvelopeMethod, kEnvelopeWidth };
enum Trigger {
    kTriggerOn, kTriggerThreshold, kTriggerReleaseThreshold, kTriggerRetrigger, kTriggerMinLength, kTriggerDelay, kTriggerAttack,
    kTriggerPeak, kTriggerPeakLength, kTriggerDecay, kTriggerSustain, kTriggerRelease, kTriggerComplete,
};
enum Filter { kFilterShape, kFilterWidth, kFilterEffect };
enum Limit { kLimitMode, kLimitMin, kLimitMax, kLimitStep, kLimitOffset, kLimitRounding };
enum Hold { kHoldThreshold, kHoldReleaseThreshold };
enum Spring { kSpringFrequency, kSpringDamping, kSpringMode };
enum Noise { kNoiseShape, kNoisePeriod, kNoiseSeed, kNoiseAmplitude, kNoiseCount };
enum Area { kAreaSpeed, kAreaWrap };
enum Count { kCountThreshold, kCountReleaseThreshold, kCountStep, kCountWrap };
enum Delay { kDelayTime };
enum Echo { kEchoTime, kEchoFeedback };
enum Wave { kWaveShape, kWaveTiming, kWaveFrequency, kWaveBeats, kWavePhase, kWaveWidth };
enum Logic { kLogicOp, kLogicThreshold, kLogicReleaseThreshold };
enum Spread { kSpreadCount, kSpreadDelay };
enum Select { kSelectFirst, kSelectCount };
enum Combine { kCombineOp };
enum Knob { kKnobLabel, kKnobMin, kKnobMax, kKnobDefault };
enum Out { kOutTarget, kOutAmount, kOutMode, kOutLevel };
}  // namespace set

// The choices, by place in their "a|b|c".
enum class BandDetect { Peak, Rms, Pan };
enum class BandLevel { Relative, Absolute };
enum class BandPart { All, Drums, Notes };
enum class MathOp { Add, Subtract, Multiply, Divide, Min, Max, Average };
enum class RangeFrom { Lowest, Zero };
enum class FunctionName { Abs, Pow, Sqrt, Log, Sin };
enum class CurveShape { Linear, Smooth, Hold };
enum class LimitMode { Off, Clamp, Loop, Zigzag };
enum class Rounding { Floor, Round, Ceil };
enum class SpringMode { Follow, Push };
enum class WaveShape { Sine, Triangle, Ramp, Square, Pulse };
enum class LogicOp { And, Or, Xor, Not, Greater, Less };
enum class CombineOp { Max, Min, Average, Sum, Length };
enum class OutLevel { Sound, Steady };

std::span<const NodeInfo> nodeTypes();
const NodeInfo& nodeInfo(NodeType type);
// Null for a word that names no kind.
const NodeInfo* findNodeType(std::string_view name);
// A choice's place in "a|b|c", -1 when it is not there; and the word at a place.
int choiceOf(const char* choices, std::string_view word);
std::string_view choiceAt(const char* choices, int place);

}  // namespace geode::viz::nodes
