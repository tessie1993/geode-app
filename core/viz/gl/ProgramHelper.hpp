#pragma once
#include <GLES3/gl3.h>

#include <atomic>
#include <memory>
#include <string>
#include <utility>
#include <vector>

#include "viz/gl/ProgramBinaryCache.hpp"

namespace geode::viz {

struct ShaderStage {
    GLenum type;
    std::string source;
};

inline bool sameStages(const std::vector<ShaderStage>& a, const std::vector<ShaderStage>& b) {
    if (a.size() != b.size()) return false;
    for (size_t i = 0; i < a.size(); ++i) {
        if (a[i].type != b[i].type || a[i].source != b[i].source) return false;
    }
    return true;
}

// One program a helper thread compiles. The stages never change; `binary` is written before `state` says Built and
// never after.
struct HelperJob {
    enum class State { Queued, Running, Built, Failed };

    explicit HelperJob(std::vector<ShaderStage> wanted) : stages(std::move(wanted)) {}
    bool done() const {
        const State now = state.load(std::memory_order_acquire);
        return now == State::Built || now == State::Failed;
    }
    bool built() const { return state.load(std::memory_order_acquire) == State::Built; }
    bool running() const { return state.load(std::memory_order_acquire) == State::Running; }

    const std::vector<ShaderStage> stages;
    std::atomic<State> state{State::Queued};
    ProgramBinary binary;
    // Under the helper's lock: who still wants it, and whether a frame waits for it.
    int claims = 0;
    bool urgent = false;
};

// What ProgramStager needs to have a program compiled off the drawing thread: a thread that compiles (CompileHelper)
// and the binary cache that turns its result into a program here. An interface, so the stager's host test fakes it.
// GL thread only.
class ProgramHelper {
public:
    virtual ~ProgramHelper() = default;
    // Null when the helper cannot run: the caller compiles as it did without one.
    virtual std::shared_ptr<HelperJob> submit(const std::vector<ShaderStage>& stages, bool urgent) = 0;
    // Given back unfinished: one nobody else wants is not started.
    virtual void release(const std::shared_ptr<HelperJob>& job) = 0;
    // A linked program from a finished job's binary, or 0 when the driver refuses it.
    virtual GLuint adopt(const ProgramBinary& binary) = 0;
    virtual bool cached(const ProgramKey& key) = 0;
    virtual void keep(const ProgramKey& key, const ProgramBinary& binary) = 0;
};

}  // namespace geode::viz
