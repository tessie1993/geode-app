// Host-side checks for the style knobs' upload (core/viz/styles/shader/StyleKnobs.hpp, ShaderScene::uploadParams): a
// program that keeps uKnob past linking is sent the six knobs, once per change and only as many as stayed live; a
// program that reads none is never sent them and asks the driver for the name once. GL is faked as call counters;
// UniformCache's name lookup is a link seam here, as in uniform_memo_test.
#include <cstdio>
#include <fstream>
#include <sstream>
#include <string>
#include <string_view>

#include "viz/styles/shader/StyleKnobs.hpp"

using namespace geode::viz;

namespace {

// Program 1 reads all six knobs, program 2 none, program 3 only the first three (the driver trims the array).
constexpr GLuint kReadsAll = 1;
constexpr GLuint kReadsNone = 2;
constexpr GLuint kReadsThree = 3;

int g_vectorCalls = 0;
int g_otherCalls = 0;
int g_lookups = 0;
GLsizei g_lastCount = 0;
float g_last[6] = {};

}  // namespace

void glUniform1f(GLint, GLfloat) { ++g_otherCalls; }
void glUniform1i(GLint, GLint) { ++g_otherCalls; }
void glUniform2f(GLint, GLfloat, GLfloat) { ++g_otherCalls; }
void glUniform3f(GLint, GLfloat, GLfloat, GLfloat) { ++g_otherCalls; }
void glUniform4f(GLint, GLfloat, GLfloat, GLfloat, GLfloat) { ++g_otherCalls; }
void glUniform1fv(GLint, GLsizei n, const GLfloat* v) {
    ++g_vectorCalls;
    g_lastCount = n;
    for (GLsizei i = 0; i < n && i < 6; ++i) g_last[i] = v[i];
}
void glUniform2fv(GLint, GLsizei, const GLfloat*) { ++g_otherCalls; }
void glUniform3fv(GLint, GLsizei, const GLfloat*) { ++g_otherCalls; }
void glUniform4fv(GLint, GLsizei, const GLfloat*) { ++g_otherCalls; }

namespace geode::viz {
GLint UniformCache::loc(std::string_view name) {
    ++g_lookups;
    return name == "uKnob" && program_ != kReadsNone ? 5 : -1;
}
GLsizei UniformCache::arraySize(std::string_view, GLsizei declared) { return program_ == kReadsThree ? 3 : declared; }
GLsizei UniformCache::arrayCount(std::string_view name, GLsizei declared) { return arraySize(name, declared); }
}  // namespace geode::viz

namespace {

int failures = 0;
#define CHECK(cond)                                                                       \
    do {                                                                                  \
        if (!(cond)) {                                                                    \
            std::fprintf(stderr, "FAIL %s:%d  %s\n", __FILE__, __LINE__, #cond);          \
            ++failures;                                                                   \
        }                                                                                 \
    } while (0)

void reset() {
    g_vectorCalls = g_otherCalls = g_lookups = 0;
    g_lastCount = 0;
    for (float& v : g_last) v = -1.0f;
}

void theKnobsAreTheParamsInRoleOrder() {
    SceneParams p;
    const auto rest = styleKnobs(p);
    for (float v : rest) CHECK(v == 0.5f);
    p.knobPulse = 0.0f;
    p.knobTexture = 0.125f;
    p.knobFlow = 0.25f;
    p.knobTone = 0.75f;
    p.knobBuild = 0.875f;
    p.knobSpace = 1.0f;
    const auto k = styleKnobs(p);
    CHECK(k[0] == 0.0f && k[1] == 0.125f && k[2] == 0.25f && k[3] == 0.75f && k[4] == 0.875f && k[5] == 1.0f);
}

void aProgramThatReadsThemIsSentThemOncePerChange() {
    reset();
    UniformCache cache(kReadsAll);
    SceneParams p;
    uploadStyleKnobs(cache, p);
    CHECK(g_vectorCalls == 1 && g_lastCount == 6 && g_last[0] == 0.5f && g_last[5] == 0.5f);
    for (int frame = 0; frame < 10; ++frame) uploadStyleKnobs(cache, p);
    CHECK(g_vectorCalls == 1);  // at rest: nothing more is sent
    p.knobTone = 0.9f;
    uploadStyleKnobs(cache, p);
    CHECK(g_vectorCalls == 2 && g_last[3] == 0.9f && g_last[0] == 0.5f);
    CHECK(g_otherCalls == 0);
    CHECK(g_lookups == 1);  // the name is resolved once per program
}

void aProgramThatReadsNoneIsNeverSentThem() {
    reset();
    UniformCache cache(kReadsNone);
    SceneParams p;
    for (int frame = 0; frame < 100; ++frame) {
        p.knobPulse = static_cast<float>(frame % 2);
        uploadStyleKnobs(cache, p);
    }
    CHECK(g_vectorCalls == 0 && g_otherCalls == 0);
    CHECK(g_lookups == 1);  // -1 is cached: later frames do not ask the driver
}

void onlyTheLiveElementsAreSent() {
    reset();
    UniformCache cache(kReadsThree);
    SceneParams p;
    p.knobFlow = 0.25f;
    p.knobSpace = 0.0f;
    uploadStyleKnobs(cache, p);
    CHECK(g_vectorCalls == 1 && g_lastCount == 3 && g_last[2] == 0.25f);
}

// ShaderScene needs a GL context and the whole scene stack, so its wiring is pinned in its source: uploadParams, the
// per-frame upload every fragment style runs, hands the scene's params to uploadStyleKnobs.
void shaderSceneUploadsTheKnobsEveryFrame(const char* path) {
    std::ifstream in(path);
    std::stringstream text;
    text << in.rdbuf();
    const std::string src = text.str();
    CHECK(!src.empty());
    const size_t start = src.find("void ShaderScene::uploadParams() {");
    const size_t end = start == std::string::npos ? std::string::npos : src.find("\n}\n", start);
    CHECK(start != std::string::npos && end != std::string::npos);
    if (start == std::string::npos || end == std::string::npos) return;
    const std::string body = src.substr(start, end - start);
    CHECK(body.find("uploadStyleKnobs(uniforms_, p);") != std::string::npos);
    CHECK(body.find("const SceneParams& p = params_;") != std::string::npos);
}

}  // namespace

int main(int argc, char** argv) {
    shaderSceneUploadsTheKnobsEveryFrame(argc > 1 ? argv[1] : "core/viz/styles/shader/ShaderScene.cpp");
    theKnobsAreTheParamsInRoleOrder();
    aProgramThatReadsThemIsSentThemOncePerChange();
    aProgramThatReadsNoneIsNeverSentThem();
    onlyTheLiveElementsAreSent();
    if (failures == 0) std::puts("style_knobs_test: ok");
    return failures == 0 ? 0 : 1;
}
