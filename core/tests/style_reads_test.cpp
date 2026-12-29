// Shader truth: what the catalogue says about a shader style against what its shader reads.
// ShaderScene treats a program with an active uCamBasis as flying the camera rig and spends the
// Detail budget through uSteps, so the catalogue's two per-style facts must follow the source.
// And every Customize control a style is shown (core/viz/panel/CustomizeMap) moves it, but for the known
// gaps in core/tests/style_param_gaps.txt, which may only shrink.
// Built and run by CI (.github/workflows/native-host-tests.yml, "Style reads host tests").
//
//   style_reads_test [app/src/main/assets/] [--gaps core/tests/style_param_gaps.txt] [--core core/]
//   style_reads_test --gaps /dev/null --matrix    every style's unread fields, in the gaps file's format
//
// The real ShaderSource resolves the //#include lines over the repo's assets folder. A uniform
// counts as read when a function reachable from main() names it, comments and #ifdef'd-out code
// stripped, macros followed: the nearest a host test gets to the driver's active-uniform list.
// A dedicated renderer (Silk .. Cymatics) counts a field as read when its scene sources
// name it or the composite applies it to that renderer's picture; one presented in 3D (core/viz/present:
// Life) draws through a style-like shader on the shared block, and is held to that shader as a style is.
#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <map>
#include <set>
#include <sstream>
#include <string>
#include <utility>
#include <vector>

#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/styles/catalogue/StyleKnobNames.inc"
#include "viz/panel/CustomizeMap.hpp"
#include "viz/glsl/ShaderSource.hpp"
#include "viz/gl/UniformId.hpp"
#include "viz/liquid/WorldEcho.hpp"
#include "viz/passes/CompositeGrade.hpp"
#include "viz/styles/shader/SceneTerms.hpp"

using namespace geode::viz;

struct AAssetManager {
    std::string root;
};
struct AAsset {
    std::string bytes;
};

extern "C" AAsset* AAssetManager_open(AAssetManager* manager, const char* filename, int /*mode*/) {
    if (manager == nullptr || filename == nullptr) return nullptr;
    std::ifstream in(manager->root + filename, std::ios::binary);
    if (!in) return nullptr;
    std::ostringstream bytes;
    bytes << in.rdbuf();
    return new AAsset{bytes.str()};
}
extern "C" off_t AAsset_getLength(AAsset* asset) { return static_cast<off_t>(asset->bytes.size()); }
extern "C" int AAsset_read(AAsset* asset, void* buf, size_t count) {
    const size_t n = std::min(count, asset->bytes.size());
    std::memcpy(buf, asset->bytes.data(), n);
    return static_cast<int>(n);
}
extern "C" void AAsset_close(AAsset* asset) { delete asset; }

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

bool isWord(char c) { return std::isalnum(static_cast<unsigned char>(c)) || c == '_'; }

std::string readFile(const std::string& path) {
    std::ifstream in(path, std::ios::binary);
    std::ostringstream bytes;
    bytes << in.rdbuf();
    return bytes.str();
}

std::string stripComments(const std::string& s) {
    std::string out;
    out.reserve(s.size());
    for (size_t i = 0; i < s.size();) {
        if (s.compare(i, 2, "//") == 0) {
            while (i < s.size() && s[i] != '\n') ++i;
        } else if (s.compare(i, 2, "/*") == 0) {
            const size_t end = s.find("*/", i + 2);
            i = end == std::string::npos ? s.size() : end + 2;
            out += ' ';
        } else {
            out += s[i++];
        }
    }
    return out;
}

std::set<std::string> wordsOf(const std::string& s) {
    std::set<std::string> out;
    for (size_t i = 0; i < s.size();) {
        if (!isWord(s[i])) {
            ++i;
            continue;
        }
        const size_t start = i;
        while (i < s.size() && isWord(s[i])) ++i;
        out.insert(s.substr(start, i - start));
    }
    return out;
}

// The name before the parameter list that closes right before `brace`; empty when the brace opens
// something else (a struct, an initializer).
std::string functionNameBefore(const std::string& s, size_t brace) {
    size_t i = brace;
    while (i > 0 && std::isspace(static_cast<unsigned char>(s[i - 1]))) --i;
    if (i == 0 || s[i - 1] != ')') return "";
    int depth = 0;
    for (--i;; --i) {
        if (s[i] == ')') ++depth;
        if (s[i] == '(' && --depth == 0) break;
        if (i == 0) return "";
    }
    while (i > 0 && std::isspace(static_cast<unsigned char>(s[i - 1]))) --i;
    const size_t end = i;
    while (i > 0 && isWord(s[i - 1])) --i;
    return s.substr(i, end - i);
}

// Every top-level function's words, by name; overloads share an entry.
std::map<std::string, std::set<std::string>> functionsOf(const std::string& s) {
    std::map<std::string, std::set<std::string>> out;
    int depth = 0;
    size_t start = 0;
    std::string name;
    for (size_t i = 0; i < s.size(); ++i) {
        if (s[i] == '{') {
            if (depth++ == 0) {
                name = functionNameBefore(s, i);
                start = i;
            }
        } else if (s[i] == '}' && depth > 0 && --depth == 0 && !name.empty()) {
            out[name].merge(wordsOf(s.substr(start, i - start)));
        }
    }
    return out;
}

// The source as the compiler sees it for #ifdef / #ifndef on names the source itself #defines (a style's
// VIEW_OWNS_SHAPE drops view()'s generic morph, warp and turbulence); every other #if keeps all its branches.
// Each #define's body is filed under its name, so a word that names a macro reads what the macro reads
// (SND_BASS is uSound[0].x).
std::string preprocess(const std::string& s, std::map<std::string, std::set<std::string>>& macros,
                       std::map<std::string, std::string>* macroText = nullptr) {
    std::set<std::string> defined;
    std::vector<bool> live{true};
    std::string out;
    std::istringstream lines(s);
    std::string line;
    while (std::getline(lines, line)) {
        std::istringstream words(line);
        std::string directive;
        std::string name;
        words >> directive >> name;
        if (directive == "#ifdef" || directive == "#ifndef") {
            const bool on = defined.count(name) != 0;
            live.push_back(live.back() && (directive == "#ifdef" ? on : !on));
        } else if (directive.rfind("#if", 0) == 0) {
            live.push_back(live.back());
        } else if (directive == "#else") {
            const bool outer = live.size() > 1 && live[live.size() - 2];
            if (live.size() > 1) live.back() = outer && !live.back();
        } else if (directive == "#endif") {
            if (live.size() > 1) live.pop_back();
        } else if (live.back() && directive == "#define") {
            const std::string macro = name.substr(0, name.find('('));
            defined.insert(macro);
            macros[macro].merge(wordsOf(line.substr(line.find(name) + name.size())));
            if (macroText) (*macroText)[macro] += line.substr(line.find(name) + name.size()) + "\n";
        } else if (live.back()) {
            out += line;
        }
        out += '\n';
    }
    return out;
}

std::set<std::string> wordsReachedFromMain(const std::string& source, const std::set<std::string>& skip = {}) {
    std::map<std::string, std::set<std::string>> macros;
    auto functions = functionsOf(preprocess(stripComments(source), macros));
    for (auto& [name, words] : macros) functions[name].merge(words);
    std::set<std::string> seen;
    std::set<std::string> words;
    std::vector<std::string> todo{"main"};
    while (!todo.empty()) {
        const std::string name = todo.back();
        todo.pop_back();
        const auto fn = functions.find(name);
        if (fn == functions.end() || !seen.insert(name).second) continue;
        for (const std::string& word : fn->second) {
            words.insert(word);
            if (functions.count(word) != 0 && skip.count(word) == 0) todo.push_back(word);
        }
    }
    return words;
}

// Every top-level function's text, by name; overloads share an entry.
std::map<std::string, std::string> functionTextsOf(const std::string& s) {
    std::map<std::string, std::string> out;
    int depth = 0;
    size_t start = 0;
    std::string name;
    for (size_t i = 0; i < s.size(); ++i) {
        if (s[i] == '{') {
            if (depth++ == 0) {
                name = functionNameBefore(s, i);
                start = i;
            }
        } else if (s[i] == '}' && depth > 0 && --depth == 0 && !name.empty()) {
            out[name] += s.substr(start, i - start);
        }
    }
    return out;
}

// The style knobs (uKnob[0..5]) a function reached from main() reads by a literal index: uKnob[N] or a knob helper
// called with one (shellKnob(N), neonKnob(N), terraKnobN(N), knob(N) ..). A helper's own body indexes uKnob by its
// parameter, which names no knob; every style reaches its helper through such literal calls.
std::set<int> knobsReachedFromMain(const std::string& source) {
    std::map<std::string, std::set<std::string>> macros;
    std::map<std::string, std::string> macroText;
    const std::string code = preprocess(stripComments(source), macros, &macroText);
    auto functions = functionsOf(code);
    auto texts = functionTextsOf(code);
    for (auto& [name, words] : macros) functions[name].merge(words);
    for (auto& [name, text] : macroText) texts[name] += text;
    std::set<int> knobs;
    std::set<std::string> seen;
    std::vector<std::string> todo{"main"};
    while (!todo.empty()) {
        const std::string name = todo.back();
        todo.pop_back();
        const auto fn = functions.find(name);
        if (fn == functions.end() || !seen.insert(name).second) continue;
        for (const std::string& word : fn->second) {
            if (functions.count(word) != 0) todo.push_back(word);
        }
        const std::string& text = texts[name];
        for (size_t i = 0; i < text.size(); ++i) {
            if (!isWord(text[i]) || (i > 0 && isWord(text[i - 1]))) continue;
            size_t end = i;
            while (end < text.size() && isWord(text[end])) ++end;
            const std::string word = text.substr(i, end - i);
            i = end - 1;
            if (word.find("Knob") == std::string::npos && word != "knob") continue;
            size_t at = end;
            while (at < text.size() && std::isspace(static_cast<unsigned char>(text[at]))) ++at;
            if (at >= text.size() || (text[at] != '(' && text[at] != '[')) continue;
            ++at;
            while (at < text.size() && std::isspace(static_cast<unsigned char>(text[at]))) ++at;
            if (at + 1 < text.size() && text[at] >= '0' && text[at] <= '5' && !isWord(text[at + 1]) && text[at + 1] != '.') {
                knobs.insert(text[at] - '0');
            }
        }
    }
    return knobs;
}

void theReaderFollowsCallsNotDeclarations() {
    const std::string src =
        "uniform mat3 uCamBasis; // uSteps\n"
        "uniform float uSteps;\n"
        "struct Hit { float t; };\n"
        "vec3 camRay(vec2 uv) { return uCamBasis * vec3(uv, 1.0); }\n"
        "float march(vec3 p) { /* uCamBasis */ return uSteps; }\n"
        "float shade(vec3 p)\n{ return march(p); }\n"
        "void main() { float d = shade(vec3(0.0)); }\n";
    const auto words = wordsReachedFromMain(src);
    check(words.count("uSteps") == 1, "a uniform read two calls from main() is read");
    check(words.count("uCamBasis") == 0, "a uniform only an uncalled function or a comment names is not read");
    const std::string guarded =
        "#define OWNS\n"
        "#define LEVEL uSound[0].x\n"
        "vec2 bend() {\n"
        "#ifndef OWNS\n"
        "    return vec2(uWarp);\n"
        "#else\n"
        "    return vec2(uTwist);\n"
        "#endif\n"
        "}\n"
        "void main() { float l = LEVEL; vec2 b = bend(); }\n";
    const auto read = wordsReachedFromMain(guarded);
    check(read.count("uSound") == 1, "a macro reads what its body reads");
    check(read.count("uWarp") == 0 && read.count("uTwist") == 1, "#ifndef on a name the source defines drops its branch");
    const std::string knobbed =
        "#define K_TONE shellKnob(3)\n"
        "float shellKnob(int i) { return uKnob[i]; }\n"
        "float unused() { return shellKnob(2) + uKnob[1]; }\n"
        "float pulse() { return uKnob[ 0 ] * 2.0; }\n"
        "void main() { float a = pulse() + K_TONE + shellKnob(5) + uKnob[4].x; }\n";
    check(knobsReachedFromMain(knobbed) == std::set<int>{0, 3, 4, 5},
          "a knob is read by its literal index from main(), a helper or a macro; an uncalled function's knobs are not");
}

// The CPU side of the shared view()/grade() boundary: the formulas the GLSL used to run per pixel.
void theSceneTermsMatchTheSharedHelpers() {
    SceneParams p;
    const shader::SceneViewTerms neutral = shader::describeView(p, 1600, 900, 0.0f, 0.0f, 0.0f, speedclock::DriftClock(shader::kDriftPeriod));
    check(std::fabs(neutral.view[0] - 16.0f / 9.0f) < 1e-6f, "scene view carries aspect");
    check(neutral.view[1] == 0.0f && neutral.view[2] == 0.0f && neutral.view[3] == 0.0f, "neutral view features are off");
    check(neutral.rotation == std::array<float, 4>{1.0f, 0.0f, 0.0f, 1.0f}, "neutral scene rotation is identity");
    check(neutral.motion == std::array<float, 4>{0.0f, 0.0f, 1.0f, 0.0f}, "neutral scene motion is unchanged");

    p.morph = 0.5f;
    p.sway = 0.0f;
    p.kaleidoFolds = 6.0f;
    p.warp = 0.8f;
    speedclock::DriftClock drift(shader::kDriftPeriod);
    drift.step(1.0f, -1.0f, 10.0f);
    const shader::SceneViewTerms moved = shader::describeView(p, 1600, 900, 0.25f, 10.0f, 0.25f, drift);
    check(moved.view[1] == 0.0f && moved.view[2] == 0.0f, "the retired Pixelate and Kaleidoscope slots stay empty");
    const float morphFade = 0.5f * (0.6f + 0.15f * std::sin(10.0f * 0.31f));
    check(std::fabs(moved.view[3] - morphFade) < 1e-6f, "morph fade is resolved on the CPU");
    check(std::fabs(moved.rotation[0] - std::cos(0.25f)) < 1e-6f && std::fabs(moved.rotation[1] + std::sin(0.25f)) < 1e-6f,
          "scene rotation matrix is resolved on the CPU");
    check(std::fabs(moved.motion[0] - 1.0f) < 1e-6f && std::fabs(moved.motion[1] + 1.0f) < 1e-6f,
          "drift triangle wave is resolved on the CPU");
    check(std::fabs(moved.motion[2] - 1.25f) < 1e-6f && std::fabs(moved.motion[3] - 0.4f) < 1e-6f,
          "twist exponent and warp amplitude are resolved on the CPU");

    p.posterize = 0.5f;
    p.gamma = 0.5f;
    p.temperature = 2.0f;
    p.brightness = 0.5f;
    p.intensity = 2.0f;
    const shader::SceneGradeTerms grade = shader::describeGrade(p);
    check(std::fabs(grade.shade[0] - 13.5f) < 1e-6f && std::fabs(grade.shade[1] - 2.0f) < 1e-6f &&
              std::fabs(grade.shade[2] - 0.24f) < 1e-6f && std::fabs(grade.shade[3] - 1.0f) < 1e-6f,
          "scene grade terms are resolved on the CPU");
}

// Kills Tile's snaps: the shaders halved the plane before they repeated it, so the first step past 1 cut to a picture at
// half its size; then they mirrored all of the plane past -1..1 at once, so the long side of a wide screen flipped. It
// now grows out of the untiled picture there too, and from Tile 2 on is the mirrored repeat it always was.
void tileGrowsOutOfTheUntiledPicture(const std::string& assetsRoot) {
    const std::string shared = readFile(assetsRoot + "shaders/lib_scene_uniforms.glsl");
    for (const char* line : {"vec2 tilePlane(vec2 uv, float tile) {", "if (tile <= 1.0) return uv;", "vec2 p = uv * tile;",
                             "float longSide = uResolution.x / uResolution.y;",
                             "float halfCopy = max(1.0, min(longSide, 1.0 / (tile - 1.0)));", "vec2 n = floor((p + halfCopy) / (2.0 * halfCopy));",
                             "return (p - 2.0 * halfCopy * n) * (1.0 - 2.0 * mod(n, 2.0));"}) {
        check(shared.find(line) != std::string::npos, std::string("tilePlane is the maths checked here: ") + line);
    }
    for (const char* lib : {"lib_scene_uniforms.glsl", "lib_arbor.glsl", "lib_lucid.glsl"}) {
        const std::string text = readFile(assetsRoot + "shaders/" + lib);
        check(text.find("uv = tilePlane(uv, uTile);") != std::string::npos, std::string(lib) + " tiles through tilePlane");
        check(text.find("uv * uTile") == std::string::npos, std::string(lib) + " has no tiling of its own");
    }
    // One axis of tilePlane, line for line.
    const auto tiledOn = [](float longSide, float uv, float tile) {
        if (tile <= 1.0f) return uv;
        const float p = uv * tile;
        const float halfCopy = std::max(1.0f, std::min(longSide, 1.0f / (tile - 1.0f)));
        const float n = std::floor((p + halfCopy) / (2.0f * halfCopy));
        return (p - 2.0f * halfCopy * n) * (1.0f - 2.0f * (n - 2.0f * std::floor(n / 2.0f)));
    };
    const auto mirrored = [](float uv, float tile) {
        const float x = uv * tile + 1.0f;
        return 1.0f - std::fabs(x - 4.0f * std::floor(x / 4.0f) - 2.0f);
    };
    // The long side of a 20:9 screen reaches 2.22; the short side, and both sides of an upright one, stay within 1.
    constexpr float kWide = 20.0f / 9.0f;
    const auto tiled = [&](float uv, float tile) { return tiledOn(kWide, uv, tile); };
    bool still = true, starts = true, smooth = true, seamless = true, kept = true, upright = true;
    for (int i = -71; i <= 71; ++i) {
        const float uv = static_cast<float>(i) / 32.0f;
        still = still && tiled(uv, 1.0f) == uv;
        starts = starts && std::fabs(tiled(uv, 1.0001f) - uv) < 0.001f && std::fabs(tiled(uv, 1.02f) - uv) < 0.05f;
        for (int k = 0; k < 5000; ++k) {
            const float tile = 1.0f + static_cast<float>(k) / 1000.0f;
            smooth = smooth && std::fabs(tiled(uv, tile + 0.001f) - tiled(uv, tile)) < 0.05f;
            seamless = seamless && std::fabs(tiled(uv + 0.001f, tile) - tiled(uv, tile)) < 0.001f * tile + 1e-4f;
            upright = upright && std::fabs(tiledOn(1.0f / kWide, uv, tile) - (tile > 1.0f ? mirrored(uv, tile) : uv)) < 1e-4f;
            if (tile >= 2.0f) kept = kept && std::fabs(tiled(uv, tile) - mirrored(uv, tile)) < 1e-4f;
        }
    }
    check(still, "at Tile 1 the picture is the untiled one, the long side too");
    check(starts, "and just past it barely moved");
    check(smooth, "a small step of Tile moves no point far, anywhere on its range");
    check(seamless, "neighbouring copies meet edge to edge");
    check(upright, "an upright screen looks as it always did, at every Tile");
    check(kept, "from Tile 2 on every copy is the -1..1 square");
}

// The present shader of a dedicated renderer that presents its simulation in 3D (core/viz/styles/life/FieldPresent
// draws it as a ShaderScene); "" for one that draws flat.
std::string presentShader(catalogue::Kind kind) { return kind == catalogue::Kind::Life ? "life_show_frag.glsl" : ""; }

// The header of a dedicated renderer that draws the rig's 3D pose itself, with no style-like shader to read uCamBasis
// from; "" for every other kind.
std::string rigSceneHeader(catalogue::Kind kind) {
    if (kind == catalogue::Kind::Burst) return "viz/styles/burst/BurstScene.hpp";
    return kind == catalogue::Kind::Solids ? "viz/styles/solids/TumbleScene.hpp" : "";
}

void theCatalogueFollowsTheShaders(const std::string& assetsRoot, const std::string& coreRoot) {
    AAssetManager assets{assetsRoot};
    const ShaderSource source(&assets);
    int shaders = 0;
    for (const std::string& id : catalogue::allIds()) {
        const std::string present = presentShader(catalogue::kindOf(id));
        if (!catalogue::isShaderStyle(id) && present.empty()) {
            const std::string header = rigSceneHeader(catalogue::kindOf(id));
            if (!header.empty()) {
                const std::string text = stripComments(readFile(coreRoot + header));
                check(text.find("bool drawsCamera() const override { return true; }") != std::string::npos &&
                          wordsOf(text).count("setCamera") != 0,
                      id + ": the catalogue says it flies the rig, " + header + " does not draw the rig's pose");
            }
            check(catalogue::fliesCamera(id) == !header.empty() && !catalogue::isMarched(id),
                  id + ": only a shader style, a 3D present or a scene that draws the rig flies the camera, and only the first two march");
            continue;
        }
        std::string error;
        const auto src = source.load(present.empty() ? id + "_frag.glsl" : present, &error);
        check(src.has_value(), id + ": " + error);
        if (!src) continue;
        ++shaders;
        const auto words = wordsReachedFromMain(*src);
        const bool rig = words.count("uCamBasis") != 0;
        const bool steps = words.count("uSteps") != 0;
        check(catalogue::fliesCamera(id) == rig,
              id + (rig ? ": reads uCamBasis, the catalogue says no camera rig" : ": no uCamBasis, the catalogue says it flies the rig"));
        check(catalogue::isMarched(id) == steps,
              id + (steps ? ": reads uSteps, the catalogue says not marched" : ": no uSteps, the catalogue says marched"));
        const std::set<int> knobs = knobsReachedFromMain(*src);
        check(knobs.empty() == (words.count("uKnob") == 0), id + ": reads uKnob only through literal knob indices");
        for (int k = 0; k < catalogue::kStyleKnobs; ++k) {
            const bool reads = knobs.count(k) != 0;
            check(catalogue::readsKnob(id, k) == reads,
                  id + (reads ? ": reads knob " : ": never reads knob ") + std::to_string(k) +
                      ", StyleKnobReads.inc says otherwise (its mask has bit k for each knob read)");
        }
    }
    check(shaders > 0, "no shader style read under " + assetsRoot);
}

// Customize › Colour on a shader style is the style's own grade() and pal(): the composite leaves the shader
// family ungraded (grade::gateFor), so a style that stops reading one of these uniforms leaves its control dead.
void everyShaderStyleReadsTheLookControls(const std::string& assetsRoot) {
    static const char* const kLook[] = {"uPalBase", "uPalRange",  "uPalLutMix", "uColorShift",  "uHueRange", "uSat", "uBright",
                                        "uContrast", "uGamma", "uIntensity", "uTemperature"};
    // The shared grade packs these four controls; a style may still spell the legacy uniform itself.
    static const std::set<std::string> kPackedGrade = {"uBright", "uGamma", "uIntensity", "uTemperature"};
    AAssetManager assets{assetsRoot};
    const ShaderSource source(&assets);
    for (const std::string& id : catalogue::allIds()) {
        if (!catalogue::isShaderStyle(id)) continue;
        const auto src = source.load(id + "_frag.glsl", nullptr);
        if (!src) continue;
        const auto words = wordsReachedFromMain(*src);
        for (const char* u : kLook) {
            const bool packed = words.count("uSceneGrade") != 0 && kPackedGrade.count(u) != 0;
            check(words.count(u) != 0 || packed, id + ": never reads " + u + " or its packed scene term, so its Look control is dead");
        }
    }
}

// The top-level declarations of a function ahead of its body (prototypes), as "name(params)".
std::vector<std::string> prototypesOf(const std::string& source) {
    std::map<std::string, std::set<std::string>> macros;
    std::istringstream lines(preprocess(stripComments(source), macros));
    std::string code;
    std::string line;
    while (std::getline(lines, line)) {
        const size_t first = line.find_first_not_of(" \t");
        if (first == std::string::npos || line[first] != '#') code += line;
        code += '\n';
    }
    std::vector<std::string> out;
    int depth = 0;
    std::string statement;
    for (const char c : code) {
        if (c == '{' || c == '}') {
            depth += c == '{' ? 1 : -1;
            statement.clear();
            continue;
        }
        if (depth > 0) continue;
        if (c != ';') {
            statement += c;
            continue;
        }
        const size_t open = statement.find('(');
        const size_t end = statement.find_last_not_of(" \t\n");
        // "type name(params)" closing the statement, nothing assigned: not a variable, a layout or a block.
        if (open != std::string::npos && end != std::string::npos && statement[end] == ')' &&
            statement.find('=') == std::string::npos) {
            size_t i = open;
            while (i > 0 && std::isspace(static_cast<unsigned char>(statement[i - 1]))) --i;
            const size_t nameEnd = i;
            while (i > 0 && isWord(statement[i - 1])) --i;
            const bool typed = i > 0 && std::isspace(static_cast<unsigned char>(statement[i - 1]));
            if (nameEnd > i && typed) out.push_back(statement.substr(i, end + 1 - i));
        }
        statement.clear();
    }
    return out;
}

void thePrototypeReaderFindsOnlyPrototypes() {
    const std::string src =
        "#version 300 es\n"
        "precision highp float;\n"
        "layout(location = 0) out vec4 fragColor;\n"
        "uniform float uSteps; // vec2 commented(vec3 p);\n"
        "struct Hit { float t; };\n"
        "vec3 gPal[5];\n"
        "vec2 map(vec3 p);\n"
        "void field(vec3 p, out vec2 f,\n    out vec2 w);\n"
        "float f(float x) { return sin(x); }\n"
        "void main() { float d = f(uSteps); vec2 m = map(vec3(d)); }\n"
        "vec2 map(vec3 p) { return p.xy; }\n";
    const auto found = prototypesOf(src);
    check(found.size() == 2, "the reader finds the two prototypes and nothing else");
    check(!found.empty() && found[0] == "map(vec3 p)", "a one-line prototype is found by name");
}

// No style declares a function ahead of its body. GLSL ES 3.00 allows it, but until the Flame, Opal and
// Hollows libraries (lib_flame, lib_opal, lib_hollow: each called the style's map through a prototype) no
// shader the phones run had one, and exactly those 30 styles froze and crashed the owner's phone
// (2026-11-12). Each family's march now sits in lib_<family>_march, included after the style's map.
void noStyleDeclaresAFunctionAhead(const std::string& assetsRoot) {
    AAssetManager assets{assetsRoot};
    const ShaderSource source(&assets);
    for (const std::string& id : catalogue::allIds()) {
        if (!catalogue::isShaderStyle(id)) continue;
        const auto src = source.load(id + "_frag.glsl", nullptr);
        if (!src) continue;
        for (const std::string& p : prototypesOf(*src)) {
            check(false, id + ": declares " + p + " ahead of its body; define it before the first call");
        }
    }
}

// Pixelate and Kaleidoscope are retired: no shader declares or reads their uniforms and nothing uploads them.
void theRetiredEffectsAreGone(const std::string& assetsRoot) {
    for (const auto& entry : std::filesystem::directory_iterator(assetsRoot + "shaders")) {
        std::ifstream in(entry.path(), std::ios::binary);
        std::ostringstream text;
        text << in.rdbuf();
        for (const char* gone : {"Pixelate", "uKaleido", "uSymmetry"}) {
            check(text.str().find(gone) == std::string::npos, entry.path().filename().string() + " names the retired " + gone);
        }
    }
    for (const char* name : kUniformNames) {
        for (const char* gone : {"Pixelate", "uKaleido", "uSymmetry"}) {
            check(std::strstr(name, gone) == nullptr, std::string(name) + " is still uploaded");
        }
    }
}

// What carries each SceneParams field Customize can show on a shader style. ShaderScene uploads the field
// as a uniform and the composite leaves a shader style's geometry and grade to the style (grade::gateFor),
// so the style must read one of these or the control is dead on it.
struct Carrier {
    const char* field;
    std::vector<const char*> anyOf;
};
const std::vector<Carrier>& shaderCarriers() {
    static const std::vector<Carrier> kCarriers = {
        {"speed", {"uTime", "uFlowTime", "uSoundTimeSped"}},
        {"zoom", {"uZoom"}},
        {"rotation", {"uRotation", "uSceneRotation"}},
        {"sway", {"uSway", "uSceneRotation"}},
        {"driftX", {"uDriftX", "uSceneViewMotion"}},
        {"driftY", {"uDriftY", "uSceneViewMotion"}},
        {"turbulence", {"uTurbulence"}},
        {"warp", {"uWarp"}},
        {"ripple", {"uRipple"}},
        {"morph", {"uMorph", "uSceneView"}},
        {"twist", {"uTwist"}},
        // Grow and layers (Customize › Shape › Grow), shown only on the family styles whose library draws them.
        {"spawn", {"uSpawn"}},
        {"fractal", {"uFractal"}},
        {"frontLayer", {"uFrontLayer"}},
        {"backLayer", {"uBackLayer"}},
        // Life's births (lib_grow): every style runs them, in its field loop or its wrappers, or over its picture.
        {"life", {"uLife"}},
        // Formula: shown only on the styles that keep formulas of their own (the Formula flag in viz/styles/catalogue/StyleTable.inc).
        {"formula", {"uFormula"}},
        // Shapes: shown only on the styles that melt the shape graph in (the Shapes flag in viz/styles/catalogue/StyleTable.inc, lib_shapes).
        {"shapes", {"uShapeMix"}},
        // The shading pass (lib_shade): Soft shadows on the styles with a lit surface (the Shadow flag in viz/styles/catalogue/StyleTable.inc),
        // Escape colour on the families whose folds feed it (kEscapeFamilies).
        {"shadow", {"uShadow"}},
        {"escapeColor", {"uEscapeColor"}},
        // The style knobs (lib_scene_uniforms' uKnob), on the styles whose shaders read them (StyleKnobReads.inc).
        {"knobPulse", {"uKnob"}},
        {"knobTexture", {"uKnob"}},
        {"knobFlow", {"uKnob"}},
        {"knobTone", {"uKnob"}},
        {"knobBuild", {"uKnob"}},
        {"knobSpace", {"uKnob"}},
        {"tile", {"uTile"}},
        {"mirror", {"uMirrorX"}},
        {"marchDetail", {"uSteps"}},
        {"palette", {"uPalBase"}},
        {"paletteBaseOverride", {"uPalBase"}},
        {"paletteRangeOverride", {"uPalRange"}},
        {"paletteStop0", {"uPalStops"}},
        {"paletteStop1", {"uPalStops"}},
        {"paletteStop2", {"uPalStops"}},
        {"paletteStop3", {"uPalStops"}},
        {"paletteStop4", {"uPalStops"}},
        {"paletteStop5", {"uPalStops"}},
        {"paletteStop6", {"uPalStops"}},
        {"paletteStop7", {"uPalStops"}},
        {"colorShift", {"uColorShift"}},
        {"hueRange", {"uHueRange"}},
        {"saturation", {"uSat"}},
        {"brightness", {"uBright", "uSceneGrade"}},
        {"contrast", {"uContrast"}},
        {"gamma", {"uGamma", "uSceneGrade"}},
        {"intensity", {"uIntensity", "uSceneGrade"}},
        {"temperature", {"uTemperature", "uSceneGrade"}},
        {"posterize", {"uPosterize"}},
        {"duotone", {"uDuotone"}},
        {"solarize", {"uSolarize"}},
        {"invert", {"uInvert"}},
        // Audio drive is lib_sound's uSoundDrive (SoundUniforms::upload). The band trims scale the frame's
        // band fields (viz/BandTrim) before the style, which reads them as SND_* fields.
        {"audioDrive", {"uSoundDrive"}},
        // Spin is the resolver's steady turn on a style that turns (Resolver, kSpinRadPerSecond), added to Rotation.
        {"motionDrift", {"uRotation"}},
        {"bassGain", {"SND_BASS", "SND_BASS_ATT", "SND_LOW", "SND_BASS_PRESENCE", "SND_FLUX_LOW"}},
        {"midGain", {"SND_MID", "SND_MID_ATT", "SND_MIDDLE", "SND_MID_PRESENCE", "SND_FLUX_MID"}},
        {"trebGain", {"SND_TREBLE", "SND_TREBLE_ATT", "SND_HIGH", "SND_TREBLE_PRESENCE", "SND_FLUX_HIGH"}},
    };
    return kCarriers;
}

// Fields a shared stage applies to every shader style's finished picture, so no style has to read them:
// the composite's lens, film and screen effects (chromaAb .. edgeHue), Trails and Liquid (LiquidPass), the dive (DivePass),
// the flat camera (the composite's camFlat, or the rig on a style that flies it, which
// theCatalogueFollowsTheShaders pins), and the reaction and glide settings that move other fields.
const std::set<std::string>& sharedStageFields() {
    static const std::set<std::string> kShared = {
        "chromaAb", "vignette", "scanlines", "grain", "fisheye",
        // The screen effects (Effects › Stylise): the composite's frame stages, over every texture whatever its gate.
        "edgeGlow", "edgeHue",
        // Glow and the finishing controls: composite frame stages too.
        "bloom", "exposure", "filmic", "sharpen",
        // The flying particles (viz/flying): a pass over any style's picture.
        "flyAmount", "flyMusic", "flySpeed", "flyRise", "flySwirl", "flyPush", "flyStreak", "flySize",
        "trails", "trailLength", "trailZoom", "trailWarp",
        "flowEnabled", "flowStrength", "flowForce", "flowCurl", "liquidBorn", "liquidAge", "liquidSurface",
        "endlessZoom", "endlessZoomSpeed", "camFlat",
        // The dive's tunnel (Customize › Dive): DivePass draws it over every style kind's finished picture.
        "diveSpacing", "diveTwist", "diveAimX", "diveAimY", "diveShape", "diveBlend", "diveFog", "diveLens", "diveFollow",
        "camPath", "camFly", "camOrbit", "camFov", "camShake", "camPush", "camYaw", "camPitch", "camRoll", "camSmooth",
        "camTouch", "camGyro",
        "reactAmount", "reactSeed", "paramFadeSec",
        // Camera shake (motionAmount) scales the camera rig's shake, which the rig applies to every style's view.
        "motionAmount",
    };
    return kShared;
}

// The known gaps, core/tests/style_param_gaps.txt: "<style>: <field> <field> ..." per line, '#' comments
// saying why. The file may only shrink: a gap missing from it fails, and so does a listed one that closed.
std::map<std::string, std::set<std::string>> readGaps(const std::string& path) {
    std::map<std::string, std::set<std::string>> out;
    std::ifstream in(path);
    check(static_cast<bool>(in), "cannot read " + path);
    std::string line;
    while (std::getline(in, line)) {
        if (line.empty() || line[0] == '#') continue;
        const size_t colon = line.find(':');
        if (colon == std::string::npos) continue;
        std::istringstream fields(line.substr(colon + 1));
        std::string field;
        while (fields >> field) out[line.substr(0, colon)].insert(field);
    }
    return out;
}

const Carrier* carrierOf(const std::string& field) {
    for (const auto& c : shaderCarriers()) {
        if (field == c.field) return &c;
    }
    return nullptr;
}

// Every SceneParams field Customize shows on styleId, with the control that shows it.
std::map<std::string, std::string> shownFields(const std::string& styleId) {
    std::map<std::string, std::string> out;
    for (const auto& section : customize::sections()) {
        if (!customize::shows(section, styleId)) continue;
        for (const char* control : section.controls) {
            if (!customize::reaches(control, styleId)) continue;
            for (const char* field : customize::fieldsOf(control)) out.emplace(field, control);
        }
    }
    return out;
}

// view() and arbView() hear the sound only inside Ripple's branch, so a sound read counts outside them.
const std::set<std::string> kViews = {"view", "arbView"};

bool soundName(const std::string& name) { return name.rfind("SND_", 0) == 0 || name.rfind("uSound", 0) == 0; }

// Morph World spends Morph, Warp, Turbulence, the sound (Audio drive and the band trims through the frame)
// through its World Genome driver (ShaderScene feeds world::DriverInput), which reaches the shader as uWorld.
bool worldCarries(const std::string& styleId, const std::string& field) {
    static const std::set<std::string> kWorld = {"morph", "warp", "turbulence", "audioDrive", "bassGain", "trebGain"};
    return styleId == catalogue::kMorphWorld && kWorld.count(field) != 0;
}

// Pool spends Morph (the eye's tilt), Warp (the depth) and Turbulence (the chop) on its surface through
// core/viz/pool (ShaderScene feeds pool::Controls), which reaches the shader as uPoolWaves and uPoolView.
bool poolCarries(const std::string& styleId, const std::string& field) {
    static const std::set<std::string> kPool = {"morph", "warp", "turbulence"};
    return styleId == catalogue::kPool && kPool.count(field) != 0;
}

bool readsField(const std::string& styleId, const std::string& field, const std::set<std::string>& words,
                const std::set<std::string>& heard) {
    // Spin only turns a style the catalogue gives a spin rate.
    if (field == "motionDrift") {
        return catalogue::spinRate(styleId) != 0.0f && (words.count("uRotation") != 0 || words.count("uSceneRotation") != 0);
    }
    if (worldCarries(styleId, field)) return words.count("uWorld") != 0;
    if (poolCarries(styleId, field)) return words.count("uPoolWaves") != 0 && words.count("uPoolView") != 0;
    const Carrier* c = carrierOf(field);
    if (c == nullptr) return false;
    for (const char* u : c->anyOf) {
        if ((soundName(u) ? heard : words).count(u) != 0) return true;
    }
    return false;
}

// The scene sources each dedicated renderer reads its SceneParams in, under core/.
std::vector<std::string> kindSources(catalogue::Kind kind) {
    using K = catalogue::Kind;
    const std::vector<std::string> fluid = {"viz/styles/fluid/FluidSceneBase.cpp", "viz/styles/fluid/FluidMath.cpp",     "viz/styles/fluid/FluidEmitters.cpp",
                                            "viz/styles/fluid/FluidChoreography.cpp", "viz/styles/fluid/FluidLook.cpp", "viz/styles/shared/FluidParticles.cpp",
                                            "viz/styles/fluid/FluidSim.cpp"};
    auto with = [&](std::vector<std::string> own) {
        own.insert(own.end(), fluid.begin(), fluid.end());
        return own;
    };
    switch (kind) {
        case K::Silk: return {"viz/styles/silk/SilkScene.cpp"};
        case K::Life: return {"viz/styles/life/LifeScene.cpp"};
        case K::Mycelium: return {"viz/styles/mycelium/MycoScene.cpp"};
        case K::Acid: return {"viz/styles/acid/AcidScene.cpp"};
        case K::Cymatics: return {"viz/styles/cymatics/CymaticsScene.cpp", "viz/styles/cymatics/CymaticsMath.cpp"};
        case K::Fluid: return with({"viz/styles/fluid/FluidScene.cpp"});
        case K::CurlFlow: return with({"viz/styles/fluid/CurlFlowScene.cpp"});
        case K::Burst: return {"viz/styles/burst/BurstScene.cpp", "viz/styles/burst/SurfaceParticles.cpp"};
        case K::Solids: return {"viz/styles/solids/TumbleScene.cpp", "viz/styles/burst/SurfaceParticles.cpp"};
        case K::Shader: break;
    }
    return {};
}

// The words a scene reads off its SceneParams, written `params_.word` or `p.word`: Marble Burst's sources have a
// brightness and a life of their own that are no control's.
std::set<std::string> paramReadsOf(const std::string& text) {
    std::set<std::string> out;
    for (const std::string holder : {"params_.", "p."}) {
        for (size_t at = text.find(holder); at != std::string::npos; at = text.find(holder, at + 1)) {
            const auto wordAt = [&](size_t i) { return i < text.size() && (std::isalnum(static_cast<unsigned char>(text[i])) != 0 || text[i] == '_'); };
            if (at > 0 && (wordAt(at - 1) || text[at - 1] == '.')) continue;
            const size_t from = at + holder.size();
            size_t to = from;
            while (wordAt(to)) ++to;
            if (to > from) out.insert(text.substr(from, to - from));
        }
    }
    return out;
}

// What the composite applies to the finished picture of a scene outside the shader family (grade::gateFor):
// the geometry and stylize group, mirror, invert and the colour grade
// (zoom and rotation with it) to the fluid family. A scene that draws the rig's 3D pose itself gets them only when its
// header says that it does not finish its own picture (Scene::finishesItself); else it reads each or its control is dead.
grade::Gate compositeGate(catalogue::Kind kind, const std::string& coreRoot) {
    const std::string header = rigSceneHeader(kind);
    const bool finishes = !header.empty() && stripComments(readFile(coreRoot + header)).find("bool finishesItself() const override { return false; }") == std::string::npos;
    return grade::gateFor(SceneFamily::Fluid, finishes);
}

bool compositeApplies(const grade::Gate& gate, const std::string& field) {
    static const std::set<std::string> kGeo = {"warp",   "ripple", "tile",        "twist",    "posterize",
                                               "driftX", "driftY", "sway",         "temperature", "solarize", "life"};
    static const std::set<std::string> kGrade = {"zoom",     "rotation", "saturation", "brightness", "intensity",
                                                 "contrast", "gamma",    "colorShift"};
    static const std::set<std::string> kMirrorInvert = {"mirror", "invert"};
    if (kGeo.count(field) != 0) return gate.geo;
    if (kMirrorInvert.count(field) != 0) return gate.mirrorInvert;
    return kGrade.count(field) != 0 && gate.grade;
}

// The words a dedicated renderer's sources name that carry each field it is shown, where the field's own
// name is not one: the palette through SceneParams::paletteBase/Range, the band trims through the frame's
// band fields.
bool kindReads(const grade::Gate& gate, const std::string& styleId, const std::string& field, const std::set<std::string>& words) {
    static const std::map<std::string, std::vector<const char*>> kVia = {
        {"palette", {"paletteBase"}},
        {"paletteBaseOverride", {"paletteBase"}},
        {"paletteRangeOverride", {"paletteRange"}},
        {"paletteStop0", {"paletteBase", "paletteRange"}},
        {"paletteStop1", {"paletteBase", "paletteRange"}},
        {"paletteStop2", {"paletteBase", "paletteRange"}},
        {"paletteStop3", {"paletteBase", "paletteRange"}},
        {"paletteStop4", {"paletteBase", "paletteRange"}},
        {"paletteStop5", {"paletteBase", "paletteRange"}},
        {"paletteStop6", {"paletteBase", "paletteRange"}},
        {"paletteStop7", {"paletteBase", "paletteRange"}},
        {"bassGain", {"bass", "bassAtt", "low", "bassPresence", "fluxLow"}},
        {"midGain", {"mid", "midAtt", "middle", "midPresence", "fluxMid"}},
        {"trebGain", {"treble", "trebleAtt", "high", "treblePresence", "fluxHigh"}},
    };
    if (field == "motionDrift") return catalogue::spinRate(styleId) != 0.0f;
    // TrailPass echoes (zooms and warps) the kept frame of any scene that keeps one (Scene::trailRetention).
    if (field == "trailZoom" || field == "trailWarp") return words.count("trailRetention") != 0;
    if (compositeApplies(gate, field)) return true;
    const auto via = kVia.find(field);
    if (via == kVia.end()) return words.count(field) != 0;
    for (const char* w : via->second) {
        if (compositeApplies(gate, w) || words.count(w) != 0) return true;
    }
    return false;
}

// Every control Customize shows on a style moves it: a shader style reads the uniform that carries the
// control's field, a dedicated renderer's sources read the field or the composite applies it, or a shared
// stage applies it to every style. --matrix prints each style's unread fields, the gaps file's format.
void everyShownControlReachesItsStyle(const std::string& assetsRoot, const std::string& coreRoot, const std::string& gapsPath,
                                      bool printMatrix) {
    static const std::set<std::string> kTrailFields = {"trails", "trailLength", "trailZoom", "trailWarp"};
    AAssetManager assets{assetsRoot};
    const ShaderSource source(&assets);
    auto listed = readGaps(gapsPath);
    std::map<catalogue::Kind, std::set<std::string>> kindWords;
    std::map<std::string, int> missingByField;
    int styles = 0;
    int cells = 0;
    int gaps = 0;
    for (const std::string& id : catalogue::allIds()) {
        const catalogue::Kind kind = catalogue::kindOf(id);
        const std::string present = presentShader(kind);
        // A 3D present is a style-like shader on the shared block: held to the shader carriers.
        const bool shader = kind == catalogue::Kind::Shader || !present.empty();
        std::set<std::string> words;
        std::set<std::string> heard;
        if (shader) {
            const auto src = source.load(present.empty() ? id + "_frag.glsl" : present, nullptr);
            if (!src) continue;
            words = wordsReachedFromMain(*src);
            heard = wordsReachedFromMain(*src, kViews);
        } else {
            if (kindWords.count(kind) == 0) {
                for (const auto& file : kindSources(kind)) {
                    const std::string text = readFile(coreRoot + file);
                    check(!text.empty(), "cannot read " + coreRoot + file);
                    kindWords[kind].merge(!rigSceneHeader(kind).empty() ? paramReadsOf(stripComments(text)) : wordsOf(stripComments(text)));
                }
            }
            words = kindWords[kind];
        }
        ++styles;
        // The other direction of StyleBandReads.inc: a style it lists as reading no bass (or no treble) must not
        // reach a word that carries the band. The hidden row is only true if the style really is deaf to it.
        if (shader) {
            for (const auto& [scope, field] : {std::pair{catalogue::Scope::BassBand, "bassGain"}, std::pair{catalogue::Scope::TrebleBand, "trebGain"},
                                             std::pair{catalogue::Scope::MidBand, "midGain"}}) {
                if (!catalogue::reaches(scope, id) || catalogue::shows(scope, id)) continue;
                std::string read;
                for (const char* u : carrierOf(field)->anyOf) {
                    if (heard.count(u) != 0) read = u;
                }
                check(read.empty(), id + ": StyleBandReads.inc lists it as reading no " + field + " band, but it reads " + read);
            }
        }
        std::string missing;
        for (const auto& [field, control] : shownFields(id)) {
            if (sharedStageFields().count(field) != 0 && (shader || kTrailFields.count(field) == 0)) continue;
            if (shader) check(carrierOf(field) != nullptr, id + ": " + field + " (" + control + ") has no carrier; classify it in style_reads_test");
            ++cells;
            if (shader ? readsField(id, field, words, heard) : kindReads(compositeGate(kind, coreRoot), id, field, words)) continue;
            ++gaps;
            ++missingByField[field];
            missing += " " + field;
            check(listed[id].erase(field) == 1, id + ": shows " + control + " but never reads " + field);
        }
        if (printMatrix && !missing.empty()) std::printf("%s:%s\n", id.c_str(), missing.c_str());
    }
    for (const auto& [id, fields] : listed) {
        for (const auto& field : fields) check(false, id + ": now reads " + field + "; delete it from " + gapsPath);
    }
    if (printMatrix) {
        std::printf("# %d styles, %d style x field cells to read, %d not read\n", styles, cells, gaps);
        for (const auto& [field, n] : missingByField) std::printf("# %s: %d styles\n", field.c_str(), n);
    }
}

// A world's own echo (WorldEcho.hpp) runs in a shader style's Trails, so every id it lists must be one.
void everyWorldEchoIsAShaderStyle() {
    for (const auto& e : geode::viz::liquid::echo::kWorldEchoes) {
        check(catalogue::isShaderStyle(e.id), std::string(e.id) + " has an echo and is a shader style");
    }
}

// A knob named for one world (StyleKnobNames.inc) must be a knob, of a shader style, that the style reads.
void everyNamedKnobIsRead() {
#define GEODE_NAMED_KNOB(id, knob, label, note)                                                             \
    check(catalogue::isShaderStyle(id) && catalogue::readsKnob(id, knob) && label[0] != 0 && note[0] != 0,  \
          std::string(id) + " names knob " + std::to_string(knob) + " and reads it");
    GEODE_STYLE_KNOB_NAMES(GEODE_NAMED_KNOB)
#undef GEODE_NAMED_KNOB
}

}  // namespace

int main(int argc, char** argv) {
    bool matrix = false;
    std::string root = "app/src/main/assets/";
    std::string gaps = "core/tests/style_param_gaps.txt";
    std::string core = "core/";
    for (int i = 1; i < argc; ++i) {
        if (std::strcmp(argv[i], "--matrix") == 0) {
            matrix = true;
        } else if (std::strcmp(argv[i], "--gaps") == 0 && i + 1 < argc) {
            gaps = argv[++i];
        } else if (std::strcmp(argv[i], "--core") == 0 && i + 1 < argc) {
            core = argv[++i];
        } else {
            root = argv[i];
        }
    }
    theReaderFollowsCallsNotDeclarations();
    theSceneTermsMatchTheSharedHelpers();
    tileGrowsOutOfTheUntiledPicture(root);
    theCatalogueFollowsTheShaders(root, core);
    everyShaderStyleReadsTheLookControls(root);
    thePrototypeReaderFindsOnlyPrototypes();
    noStyleDeclaresAFunctionAhead(root);
    theRetiredEffectsAreGone(root);
    everyWorldEchoIsAShaderStyle();
    everyNamedKnobIsRead();
    everyShownControlReachesItsStyle(root, core, gaps, matrix);
    if (failures == 0) std::printf("style_reads_test: ok\n");
    return failures == 0 ? 0 : 1;
}
