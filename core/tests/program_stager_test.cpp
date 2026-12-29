// Host-side checks for ProgramStager (core/viz/gl/ProgramStager.hpp) over a faked GL context: what one step() may do
// on a frame. GL is a small model (names, a completion flag per program); ProgramBinaryCache is a link seam that
// counts loads and stores and says whether the stored program was still alive.
#include <cstdio>
#include <cstdlib>
#include <map>
#include <optional>
#include <set>
#include <string>
#include <vector>

#include <GLES3/gl31.h>

#include "viz/gl/GlProber.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/ProgramStager.hpp"

using namespace geode::viz;

namespace fake {

struct Context {
    GLuint next = 1;
    std::set<GLuint> shaders, programs;
    std::set<GLuint> complete;
    bool completes = true;
    int links = 0;
    int linkStatusQueries = 0;
};
Context gl;

struct Cache {
    int stores = 0;
    int loads = 0;
    int deadStores = 0;
    int unhintedStores = 0;
    std::vector<GLuint> stored;
    std::set<GLuint> hinted;
};
Cache cache;

void reset() {
    gl = Context{};
    cache = Cache{};
}

}  // namespace fake

extern "C" {
GLuint glCreateShader(GLenum) {
    const GLuint name = fake::gl.next++;
    fake::gl.shaders.insert(name);
    return name;
}
void glDeleteShader(GLuint shader) { fake::gl.shaders.erase(shader); }
GLuint glCreateProgram(void) {
    const GLuint name = fake::gl.next++;
    fake::gl.programs.insert(name);
    return name;
}
void glDeleteProgram(GLuint program) { fake::gl.programs.erase(program); }
void glShaderSource(GLuint, GLsizei, const GLchar* const*, const GLint*) {}
void glCompileShader(GLuint) {}
void glAttachShader(GLuint, GLuint) {}
void glDetachShader(GLuint, GLuint) {}
void glLinkProgram(GLuint program) {
    ++fake::gl.links;
    if (fake::gl.completes) fake::gl.complete.insert(program);
}
void glGetShaderiv(GLuint, GLenum, GLint* params) { *params = 1; }
void glGetProgramiv(GLuint program, GLenum pname, GLint* params) {
    if (pname == GL_LINK_STATUS) {
        ++fake::gl.linkStatusQueries;
        *params = 1;
        return;
    }
    *params = fake::gl.complete.count(program) != 0 ? GL_TRUE : GL_FALSE;
}
}

void geode::viz::prober::drainErrors() {}
std::string geode::viz::program::infoLog(GLuint, bool) { return {}; }

geode::viz::ProgramBinaryCache::ProgramBinaryCache() = default;
geode::viz::ProgramBinaryCache::~ProgramBinaryCache() = default;
std::optional<ProgramKey> geode::viz::ProgramBinaryCache::keyFor(const std::string& vertexSrc, const std::string& fragmentSrc) {
    return ProgramKey{vertexSrc + "|" + fragmentSrc};
}
GLuint geode::viz::ProgramBinaryCache::load(const ProgramKey&) {
    ++fake::cache.loads;
    return 0;
}
void geode::viz::ProgramBinaryCache::markRetrievable(GLuint program) { fake::cache.hinted.insert(program); }
void geode::viz::ProgramBinaryCache::store(const ProgramKey&, GLuint program) {
    ++fake::cache.stores;
    if (fake::gl.programs.count(program) == 0) ++fake::cache.deadStores;
    fake::cache.stored.push_back(program);
    if (fake::cache.hinted.count(program) == 0) ++fake::cache.unhintedStores;
}

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (ok) return;
    ++failures;
    std::printf("FAIL: %s\n", what);
}

// A step whose slice never runs out, and one that allows its first piece only.
constexpr double kFarFuture = 1e18;
void stepFreely(ProgramStager& stager) { stager.step(kFarFuture, 1.0); }
void stepOnePiece(ProgramStager& stager) { stager.step(0.0, 0.0); }

std::vector<ShaderStage> pair(int n) {
    return {{GL_VERTEX_SHADER, "vert"}, {GL_FRAGMENT_SHADER, "frag " + std::to_string(n)}};
}

// Asks for `count` programs as a scene attempt does; the stand-ins are deleted as a dropped scene deletes them.
std::vector<GLuint> attempt(ProgramStager& stager, int count, bool* deferred) {
    std::vector<GLuint> got;
    const ProgramStager::Attempt open(stager);
    for (int i = 0; i < count; ++i) {
        std::string error;
        bool placeholder = false;
        const GLuint program = stager.obtain(pair(i), &error, &placeholder);
        if (placeholder) {
            glDeleteProgram(program);
        } else {
            got.push_back(program);
        }
    }
    *deferred = open.deferred();
    return got;
}

void aStepFinishesWithinItsBudget() {
    fake::reset();
    ProgramStager stager{nullptr};
    stager.onContext(true);
    bool deferred = false;
    attempt(stager, 4, &deferred);
    check(deferred, "a cold attempt is deferred");
    fake::gl.completes = false;
    stepFreely(stager);
    check(fake::gl.links == 4, "four parallel kicks");
    for (const GLuint program : fake::gl.programs) fake::gl.complete.insert(program);
    const int before = stager.progress();
    stepOnePiece(stager);
    check(stager.progress() - before == 1, "a spent slice finishes one program a step");
    check(fake::gl.linkStatusQueries == 1, "one program's status is read on that step");
    check(!stager.idle(), "the rest are still in flight");
    stepOnePiece(stager);
    stepOnePiece(stager);
    stepOnePiece(stager);
    check(stager.idle(), "four steps finish four programs");
    check(attempt(stager, 4, &deferred).size() == 4 && !deferred, "the next attempt takes all four");
    for (const GLuint program : std::set<GLuint>(fake::gl.programs)) glDeleteProgram(program);
}

void aFreeStepFinishesEverythingDone() {
    fake::reset();
    ProgramStager stager{nullptr};
    stager.onContext(true);
    bool deferred = false;
    attempt(stager, 4, &deferred);
    stepFreely(stager);
    stepFreely(stager);
    check(stager.idle(), "inside the slice, every finished program is collected in one step");
    stager.clear();
    check(fake::gl.programs.empty() && fake::gl.shaders.empty(), "clear deletes what the stager holds");
}

void storesWaitForTheBuildsAndTakeAStepEach() {
    fake::reset();
    ProgramBinaryCache cache;
    ProgramStager stager{&cache};
    stager.onContext(true);
    bool deferred = false;
    attempt(stager, 3, &deferred);
    stepFreely(stager);
    check(fake::cache.loads == 3, "each queued program asks the cache once");
    for (int i = 0; i < 3; ++i) stepOnePiece(stager);
    check(fake::cache.stores == 0, "no binary is read back on a step that finished a program");
    check(!stager.idle(), "the stager is not idle while a store is owed");
    stepOnePiece(stager);
    check(fake::cache.stores == 1, "one store on a step with a spent slice");
    stepOnePiece(stager);
    stepOnePiece(stager);
    check(fake::cache.stores == 3 && stager.idle(), "every program is stored, a step each");
    check(fake::cache.deadStores == 0, "every stored program was alive");
    stepOnePiece(stager);
    check(fake::cache.stores == 3, "a program is stored once");
    stager.clear();
}

void aProgramTakenEarlyIsStoredAsItLeaves() {
    fake::reset();
    ProgramBinaryCache cache;
    ProgramStager stager{&cache};
    stager.onContext(true);
    bool deferred = false;
    attempt(stager, 2, &deferred);
    stepFreely(stager);
    stepOnePiece(stager);
    stepOnePiece(stager);
    check(fake::cache.stores == 0 && !stager.idle(), "both finished, both stores owed");
    const std::vector<GLuint> got = attempt(stager, 2, &deferred);
    check(got.size() == 2 && !deferred, "the finished programs are handed over");
    check(fake::cache.stores == 2 && fake::cache.deadStores == 0, "each was stored before it left");
    check(fake::cache.stored.size() == 2 && std::set<GLuint>(got.begin(), got.end()) == std::set<GLuint>(fake::cache.stored.begin(), fake::cache.stored.end()),
          "the programs stored are the ones handed over");
    check(stager.idle(), "nothing is owed after the handover");
    stepOnePiece(stager);
    check(fake::cache.stores == 2, "nothing is stored again");
    for (const GLuint program : got) glDeleteProgram(program);
    stager.clear();
    check(fake::gl.programs.empty(), "every program is deleted");
}

void clearDropsOwedStoresWithTheirPrograms() {
    fake::reset();
    ProgramBinaryCache cache;
    ProgramStager stager{&cache};
    stager.onContext(true);
    bool deferred = false;
    attempt(stager, 2, &deferred);
    stepFreely(stager);
    stepOnePiece(stager);
    stepOnePiece(stager);
    stager.clear();
    check(fake::gl.programs.empty(), "clear deletes the finished programs");
    check(stager.idle(), "a cleared stager is idle");
    stepOnePiece(stager);
    check(fake::cache.deadStores == 0, "no deleted program is stored");
}

void aBlockingCompileDoesNotStoreOnItsOwnStep() {
    fake::reset();
    ProgramBinaryCache cache;
    ProgramStager stager{&cache};
    stager.onContext(false);
    bool deferred = false;
    attempt(stager, 2, &deferred);
    stepFreely(stager);
    check(fake::gl.links == 1, "one blocking compile a step");
    check(fake::cache.stores == 0, "its binary is not read back while another compile is queued");
    stepOnePiece(stager);
    check(fake::gl.links == 2 && fake::cache.stores == 0, "the second compile, still no store");
    stepOnePiece(stager);
    stepOnePiece(stager);
    check(fake::cache.stores == 2 && stager.idle(), "then a store a step");
    stager.clear();
}

void theSameSourcesAreOneProgram() {
    fake::reset();
    ProgramStager stager{nullptr};
    stager.onContext(true);
    bool deferred = false;
    attempt(stager, 2, &deferred);
    stepFreely(stager);
    stepFreely(stager);
    check(fake::gl.links == 2, "two programs for two source pairs");
    const std::vector<GLuint> got = attempt(stager, 2, &deferred);
    check(got.size() == 2 && !deferred && got[0] != got[1], "asked again, the same sources find the built programs");
    {
        const ProgramStager::Attempt open(stager);
        std::string error;
        bool placeholder = false;
        const GLuint other = stager.obtain({{GL_VERTEX_SHADER, "vert"}, {GL_COMPUTE_SHADER, "frag 0"}}, &error, &placeholder);
        check(placeholder, "the same text under another stage type is another program");
        glDeleteProgram(other);
    }
    for (const GLuint program : got) glDeleteProgram(program);
    stager.clear();
}

void aLaterCachedRequestTakesTheCache() {
    fake::reset();
    ProgramBinaryCache cache;
    ProgramStager stager{&cache};
    stager.onContext(true);
    for (const bool cached : {false, true}) {
        const ProgramStager::Attempt open(stager);
        std::string error;
        bool placeholder = false;
        glDeleteProgram(stager.obtain(pair(0), &error, &placeholder, cached));
    }
    for (int i = 0; i < 4; ++i) stepFreely(stager);
    check(fake::cache.loads + fake::cache.stores > 0, "a pair first asked for uncached joins the cache when asked for cached");
    stager.clear();
}

void aBuildStartedUncachedIsNotStored() {
    fake::reset();
    ProgramBinaryCache cache;
    ProgramStager stager{&cache};
    stager.onContext(true);
    std::vector<GLuint> got;
    fake::gl.completes = false;
    {
        const ProgramStager::Attempt open(stager);
        got.push_back(stager.obtain(pair(0), nullptr, nullptr, false));
    }
    stepFreely(stager);
    check(fake::gl.links == 1, "the uncached build is in flight");
    {
        const ProgramStager::Attempt open(stager);
        got.push_back(stager.obtain(pair(0), nullptr, nullptr, true));
    }
    fake::gl.completes = true;
    for (const GLuint program : fake::gl.programs) fake::gl.complete.insert(program);
    for (int i = 0; i < 6; ++i) stepFreely(stager);
    check(fake::cache.unhintedStores == 0, "only a program linked as retrievable is stored");
    check(fake::cache.stores == 1, "the cached copy is stored");
    for (const GLuint program : got) glDeleteProgram(program);
    stager.clear();
}

// A helper whose jobs finish when the test says so.
struct FakeHelper final : ProgramHelper {
    std::shared_ptr<HelperJob> submit(const std::vector<ShaderStage>& stages, bool urgent) override {
        if (off) return nullptr;
        auto job = std::make_shared<HelperJob>(stages);
        job->urgent = urgent;
        jobs.push_back(job);
        return job;
    }
    void release(const std::shared_ptr<HelperJob>&) override { ++released; }
    GLuint adopt(const ProgramBinary&) override { return refuses ? 0 : glCreateProgram(); }
    bool cached(const ProgramKey& key) override { return onDisk.count(key.hex) != 0; }
    void keep(const ProgramKey& key, const ProgramBinary&) override { onDisk.insert(key.hex); }
    void finish(HelperJob::State state = HelperJob::State::Built) {
        for (const auto& job : jobs) job->state = state;
    }

    bool off = false;
    bool refuses = false;
    int released = 0;
    std::vector<std::shared_ptr<HelperJob>> jobs;
    std::set<std::string> onDisk;
};

void aHelperKeepsCompilesOffTheFrame() {
    fake::reset();
    ProgramBinaryCache cache;
    FakeHelper helper;
    ProgramStager stager{&cache};
    stager.onContext(false);
    stager.setHelper(&helper);
    bool deferred = false;
    attempt(stager, 2, &deferred);
    for (int i = 0; i < 5; ++i) stepFreely(stager);
    check(helper.jobs.size() == 2 && helper.jobs[0]->urgent, "each program is asked of the helper once");
    check(!stager.idle() && fake::gl.links == 0, "no frame links while the helper compiles");
    int before = stager.progress();
    stepFreely(stager);
    check(stager.progress() != before, "a compile under way is not a stall");
    before = stager.progress();
    helper.finish();
    stepFreely(stager);
    check(stager.idle() && stager.progress() - before == 2, "the finished binaries become programs");
    check(helper.onDisk.size() == 2 && fake::cache.stores == 0, "and are kept without reading them back");
    const std::vector<GLuint> got = attempt(stager, 2, &deferred);
    check(got.size() == 2 && !deferred && fake::gl.links == 0, "the scene takes them, nothing was linked here");
    for (const GLuint program : got) glDeleteProgram(program);
    stager.clear();
    check(helper.released == 2 && fake::gl.programs.empty(), "every job and program is given back");
}

void withoutTheHelperTheFrameCompiles() {
    for (const int how : {0, 1, 2}) {
        fake::reset();
        ProgramBinaryCache cache;
        FakeHelper helper;
        helper.off = how == 0;
        helper.refuses = how == 1;
        ProgramStager stager{&cache};
        stager.onContext(false);
        stager.setHelper(&helper);
        bool deferred = false;
        attempt(stager, 2, &deferred);
        stepFreely(stager);
        helper.finish(how == 2 ? HelperJob::State::Failed : HelperJob::State::Built);
        for (int i = 0; i < 6; ++i) stepFreely(stager);
        const std::vector<GLuint> got = attempt(stager, 2, &deferred);
        check(got.size() == 2 && !deferred && fake::gl.links == 2, "off, refused or failed: built here, once each");
        check(stager.canSendAhead() == (how != 1), "a driver that refuses its binaries is sent no more");
        for (const GLuint program : got) glDeleteProgram(program);
        stager.clear();
        check(fake::gl.programs.empty(), "no program is left");
    }
}

void anAbandonedCompileIsKeptOnceItRuns() {
    fake::reset();
    ProgramBinaryCache cache;
    FakeHelper helper;
    ProgramStager stager{&cache};
    stager.onContext(false);
    stager.setHelper(&helper);
    bool deferred = false;
    stager.setStyle("left");
    attempt(stager, 2, &deferred);
    stepFreely(stager);
    helper.jobs[0]->state = HelperJob::State::Running;
    stager.clear();
    stager.setStyle("next");
    std::string styles;
    stager.compiling([&](const std::string& id) { styles += id; });
    check(styles == "left", "the compile is still the style's that was left");
    check(helper.released == 1 && stager.aheadPending() && stager.idle(), "the waiting one is let go, the running one is not");
    helper.jobs[0]->state = HelperJob::State::Built;
    stager.harvest();
    check(helper.onDisk.size() == 1 && helper.released == 2 && !stager.aheadPending(), "its binary goes to disk");
}

void onlyWhatTheDiskLacksIsAskedOf() {
    fake::reset();
    ProgramBinaryCache cache;
    FakeHelper helper;
    ProgramStager stager{&cache};
    stager.onContext(false);
    stager.setHelper(&helper);
    bool deferred = false;
    attempt(stager, 3, &deferred);
    // A frame with no time left: one piece goes, the rest have not been looked up yet.
    stager.step(0.0, 0.0);
    check(helper.jobs.size() == 1, "a program not looked up on disk yet is not compiled");
    stepFreely(stager);
    check(helper.jobs.size() == 3, "it is once the disk has none");
}

void aStyleSentAheadTouchesNothingHere() {
    fake::reset();
    ProgramBinaryCache cache;
    FakeHelper helper;
    ProgramStager stager{&cache};
    // On a driver that compiles in parallel too.
    stager.onContext(true);
    stager.setHelper(&helper);
    helper.onDisk.insert("vert|frag 0");
    stager.setStyle("ahead");
    bool deferred = false;
    attempt(stager, 3, &deferred);
    stager.sendAhead();
    check(helper.jobs.size() == 2 && !helper.jobs[0]->urgent, "only what is not on disk, behind what a frame waits for");
    check(stager.idle() && stager.aheadPending() && fake::gl.links == 0 && fake::gl.programs.empty(), "the stager is empty again");
    helper.jobs[0]->state = HelperJob::State::Built;
    check(stager.dropAhead() == std::vector<std::string>{"ahead"} && helper.released == 1, "a pause lets go of what has not started");
    stager.harvest();
    check(helper.onDisk.size() == 2 && helper.released == 2 && !stager.aheadPending(), "what was built is kept");
    attempt(stager, 4, &deferred);
    stager.sendAhead();
    const int before = helper.released;
    // A new context whose cache is off.
    stager.onContext(false);
    stager.setHelper(nullptr);
    stager.harvest();
    check(helper.released - before == static_cast<int>(helper.jobs.size()) - 2 && !stager.aheadPending(), "without a helper nothing stays sent");
}

}  // namespace

int main() {
    aStepFinishesWithinItsBudget();
    aFreeStepFinishesEverythingDone();
    storesWaitForTheBuildsAndTakeAStepEach();
    aProgramTakenEarlyIsStoredAsItLeaves();
    clearDropsOwedStoresWithTheirPrograms();
    aBlockingCompileDoesNotStoreOnItsOwnStep();
    theSameSourcesAreOneProgram();
    aLaterCachedRequestTakesTheCache();
    aBuildStartedUncachedIsNotStored();
    aHelperKeepsCompilesOffTheFrame();
    withoutTheHelperTheFrameCompiles();
    anAbandonedCompileIsKeptOnceItRuns();
    onlyWhatTheDiskLacksIsAskedOf();
    aStyleSentAheadTouchesNothingHere();
    if (failures != 0) {
        std::printf("program_stager_test: %d failure(s)\n", failures);
        return 1;
    }
    std::printf("program_stager_test: ok\n");
    return 0;
}
