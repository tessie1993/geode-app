#pragma once
#include <memory>
#include <optional>
#include <string>

#include "sound/network/Plan.hpp"

// The text of an analysis network (docs/analysis-network.md), read into the Document core/sound compiles. It lives beside
// that module and not in it because the module includes nothing of the app's, the JSON reader included
// (tools/sound-module-gate.sh). Off the analysis thread: it allocates.
namespace geode::sound::net {

inline constexpr size_t kMaxTextBytes = 64 * 1024;
inline constexpr const char* kFormatName = "geode-analysis-network";
inline constexpr int kFormatVersion = 1;

// The shape of the text alone: what the names and numbers in it mean is compile()'s to judge. Null and `error` filled in
// when it is not such a file.
std::optional<Document> parse(const std::string& text, Error& error);

// parse() then compile().
struct Loaded {
    std::shared_ptr<const Program> program;  // null when it failed
    Error error;
};
Loaded load(const std::string& text, Registry registry = operators());

}  // namespace geode::sound::net
