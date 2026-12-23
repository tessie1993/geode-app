#pragma once
#include <array>
#include <string>
#include <string_view>

#include "viz/modulation/ModDocument.hpp"
#include "viz/modulation/ModMatrix.hpp"

// The modulation matrix as the user has it: the text it is saved as, every edit an editor makes and every value an
// editor draws, so a default, a range, a clamp or "which destination moves something" exists once. Pure: no GL.
//
// The saved text is one JSON object:
//   {"matrix":1,"seed":n,
//    "lfos":[kLfos of {kind,mode,sync,hz,beats,feel,phase,delay,rise,smooth,trigger, shape or points [[x,y,curve],...]}],
//    "envs":[kEnvs of {attack,hold,decay,sustain,release,attackCurve,decayCurve,releaseCurve,trigger,threshold,gate,
//             retrigger,track}],
//    "rows":[{on,source,curve,amount,bipolar,dest,knob,aux,auxInvert}]}
// Enums are saved by name: a source is NONE, LFO1..LFO6, ENV1..ENV4 or SOUND:<react source>, a trigger or a gate a
// react source or NONE, a destination its target name (viz/modulation/ModTargets).
// Reading forgives, as ModDocument does: a missing or unknown field is its default, a number outside its range the
// nearest inside it, a row without a source is dropped, and any other text is the empty matrix.
namespace geode::viz::modmatrix {

// The fields, in the order the value readers write them. Every value is a float: an enum its ordinal, a flag 0 or 1.
// Trigger and Gate are a ReactSource ordinal, -1 none; Shape is a ShapePreset ordinal, -1 a drawn one (read only).
enum class LfoParam { Kind, Mode, Sync, Hz, Beats, Feel, Phase, Delay, Rise, Smooth, Trigger, Shape };
constexpr int kLfoParams = static_cast<int>(LfoParam::Shape) + 1;
enum class EnvParam { Attack, Hold, Decay, Sustain, Release, AttackCurve, DecayCurve, ReleaseCurve, Trigger, Threshold, Gate, Retrigger, Track };
constexpr int kEnvParams = static_cast<int>(EnvParam::Track) + 1;
// Source and Aux are source codes (sourceCode), Dest a target ordinal.
enum class RowParam { On, Source, Dest, Amount, Bipolar, Curve, Knob, Aux, AuxInvert };
constexpr int kRowParams = static_cast<int>(RowParam::AuxInvert) + 1;
// The fields, then 1 while the destination moves something on the style asked about.
constexpr int kRowValues = kRowParams + 1;

// Wire ordinals. index is the LFO, envelope or row; field and value as above.
enum class Edit {
    LfoSet,
    EnvSet,
    RouteAdd,     // value = source code, field = destination ordinal (0 none yet)
    RouteRemove,  // the rows after it move up
    RouteSet,
    Clear,        // the whole matrix back to its defaults
};
constexpr int kEdits = static_cast<int>(Edit::Clear) + 1;

// Source codes: 0 none, 1..kLfos an LFO, 11..10+kEnvs an envelope, 100+ReactSource a sound.
constexpr int kEnvCode = 11;
constexpr int kSoundCode = 100;
int sourceCode(Source s);
Source sourceOfCode(int code);

// The amount a new route starts with.
constexpr float kAddedAmount = 0.5f;

Document readMatrix(std::string_view text);
std::string writeMatrix(const Document& doc);
// What a pair of saved texts holds: a matrix text in `lfos`, or the waves and envelopes saved before the matrix,
// converted so they keep their motion (LFO i is wave i, ENV i envelope i).
Document readDocument(std::string_view lfos, std::string_view adsrs);

void edit(Document& doc, Edit op, int index, int field, float value);
// The drawn shape as x,y,curve triples (normalised: sorted, spanning the cycle).
void setShape(Document& doc, int lfo, const float* points, int count);

// Each writes at most `capacity` floats and returns how many it wrote.
int lfoValues(const Document& doc, int lfo, float* out, int capacity);
int shapeValues(const Document& doc, int lfo, float* out, int capacity);
int envValues(const Document& doc, int env, float* out, int capacity);
int rowValues(const Document& doc, int row, const std::string& styleId, float* out, int capacity);
// The destinations a picker lists on a style, in wire order (no None).
int destsOffered(const std::string& styleId, int* out, int capacity);

// The waves as the randomiser reads them (LFO 1..3 with their first row), and a wave it rolled written back.
waves::Set wavesOf(const Document& doc);
void setWave(Document& doc, int slot, const geode::viz::LfoConfig& wave);

}  // namespace geode::viz::modmatrix
