#include "viz/glsl/ShaderSource.hpp"

#include <algorithm>
#include <cctype>
#include <cstring>
#include <memory>

namespace geode::viz {

namespace {

// The allow-list lives in ShaderIncludes.inc, which tools/check_shaders.py and
// tools/glslcheck read too: one list, so the checks cannot drift from the app.
// Sized by the compiler, so adding a library is one line there and nothing here.
constexpr const char* kIncludes[] = {
#include "viz/glsl/ShaderIncludes.inc"
};

struct AssetClose {
    void operator()(AAsset* asset) const { AAsset_close(asset); }
};

bool isBlank(char c) { return c == ' ' || c == '\t'; }
bool isWord(char c) { return std::isalnum(static_cast<unsigned char>(c)) || c == '_'; }

// Matches the old Kotlin GlUtil.INCLUDE_PATTERN (deleted, #603): ^[ \t]*//#include[ \t]+(\w+)[ \t]*$ on one line.
std::optional<std::string> includeNameOf(const std::string& line) {
    size_t i = 0;
    while (i < line.size() && isBlank(line[i])) i++;
    static constexpr const char* kTag = "//#include";
    const size_t tagLen = std::strlen(kTag);
    if (line.compare(i, tagLen, kTag) != 0) return std::nullopt;
    i += tagLen;
    const size_t afterTag = i;
    while (i < line.size() && isBlank(line[i])) i++;
    if (i == afterTag) return std::nullopt;
    const size_t start = i;
    while (i < line.size() && isWord(line[i])) i++;
    if (i == start) return std::nullopt;
    const std::string name = line.substr(start, i - start);
    while (i < line.size() && isBlank(line[i])) i++;
    if (i != line.size()) return std::nullopt;
    return name;
}

}  // namespace

std::optional<std::string> ShaderSource::load(const std::string& name, std::string* error) const {
    const auto raw = readAsset("shaders/" + name);
    if (!raw) {
        if (error) *error = "missing shader asset '" + name + "'";
        return std::nullopt;
    }
    return resolveIncludes(*raw, error);
}

std::optional<std::string> ShaderSource::readAsset(const std::string& path) const {
    if (!assets_) return std::nullopt;
    std::unique_ptr<AAsset, AssetClose> asset(AAssetManager_open(assets_, path.c_str(), AASSET_MODE_BUFFER));
    if (!asset) return std::nullopt;
    const off_t length = AAsset_getLength(asset.get());
    std::string out(static_cast<size_t>(length), '\0');
    if (length > 0 && AAsset_read(asset.get(), out.data(), static_cast<size_t>(length)) != length) return std::nullopt;
    return out;
}

std::optional<std::string> ShaderSource::library(const std::string& name) const {
    {
        std::lock_guard<std::mutex> hold(libraries_->lock);
        const auto found = libraries_->text.find(name);
        if (found != libraries_->text.end()) return found->second;
    }
    auto read = readAsset("shaders/" + name + ".glsl");
    if (read) {
        std::lock_guard<std::mutex> hold(libraries_->lock);
        libraries_->text.emplace(name, *read);
    }
    return read;
}

std::optional<std::string> ShaderSource::resolveIncludes(const std::string& source, std::string* error) const {
    std::vector<std::string> visited;
    return resolveIncludes(source, error, visited);
}

std::optional<std::string> ShaderSource::resolveIncludes(const std::string& source, std::string* error,
                                                           std::vector<std::string>& visited) const {
    std::string out;
    out.reserve(source.size());
    size_t pos = 0;
    while (pos <= source.size()) {
        const size_t eol = source.find('\n', pos);
        const std::string line = source.substr(pos, eol == std::string::npos ? std::string::npos : eol - pos);
        std::string body = line;
        if (!body.empty() && body.back() == '\r') body.pop_back();
        if (const auto name = includeNameOf(body)) {
            if (!isIncludeName(*name)) {
                if (error) *error = "unknown shader include '" + *name + "'";
                return std::nullopt;
            }
            if (std::find(visited.begin(), visited.end(), *name) != visited.end()) {
                if (error) *error = "circular shader include '" + *name + "'";
                return std::nullopt;
            }
            const auto included = library(*name);
            if (!included) {
                if (error) *error = "missing shader include '" + *name + "'";
                return std::nullopt;
            }
            // Recurse so a nested //#include inside a lib_* file is resolved
            // too, instead of surviving verbatim as a dead comment line.
            visited.push_back(*name);
            const auto resolved = resolveIncludes(*included, error, visited);
            visited.pop_back();
            if (!resolved) return std::nullopt;
            out += *resolved;
        } else {
            out += line;
        }
        if (eol == std::string::npos) break;
        out += '\n';
        pos = eol + 1;
    }
    return out;
}

bool ShaderSource::isIncludeName(const std::string& name) {
    for (const char* known : kIncludes) {
        if (name == known) return true;
    }
    return false;
}

}  // namespace geode::viz
