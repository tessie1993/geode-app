#pragma once
#include <string>
#include <string_view>

#include "util/Json.hpp"
#include "viz/params/Params.hpp"

namespace geode::viz {

// The scene params object of a preset, a shared link, a template's look and the saved live look (#1150): every
// live row of viz/params/ParamTable.inc under its name. The text is what the shell's
// org.json wrote before it moved here, byte for byte: a Bool as true/false, an Int as Kotlin's
// roundToInt, a Float or Circular as org.json writes the float widened to a double (json::numberText), in slot
// order, compact. A non-finite float or int, which org.json refused to write, is written as its row's default.

// A preset, link or template comes from anyone, and a value takes far more memory than the text that spells it.
// The app's own are a few hundred values.
inline constexpr json::Limits kLookLimits{.maxValues = 100'000};

// `wire` is the geode_viz_set_params frame (kFieldCount floats); a retired slot is not written.
std::string writeParamsJson(const float* wire);
std::string writeParamsJson(const SceneParams& params);

// Reads the object the way the shell's org.json did (json::asBoolean, asInt, asDouble, asString): a key that is
// missing or will not read as its row's type takes the row's default, a retired or unknown key is ignored, and
// the frame is then SceneParams::sanitized. False, nothing written, when `text` is not a JSON object.
bool readParamsJson(std::string_view text, SceneParams& out);

// The same, from the text org.json itself parsed, so nothing is printed again first (a double that org.json
// printed whole would read as a long): the object at `path` (keys of nested objects, newline-separated; "" for
// the top) of `document` when that is standard JSON (json::parseStandard), which org.json reads alike. Anything
// else org.json took (comments, single quotes, octal) reads `fallback`, the object as org.json printed it.
bool readParamsJson(std::string_view document, std::string_view path, std::string_view fallback, SceneParams& out);

}  // namespace geode::viz
