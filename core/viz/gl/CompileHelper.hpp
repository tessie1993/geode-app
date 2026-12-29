#pragma once
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <deque>
#include <memory>
#include <mutex>
#include <thread>
#include <vector>

#include "viz/gl/ProgramHelper.hpp"

namespace geode::viz {

// The GL a CompileHelper compiles with, on its own thread: EglCompileBackend on a phone, a fake in the host test.
class CompileBackend {
public:
    virtual ~CompileBackend() = default;
    virtual bool open() = 0;
    virtual void close() = 0;
    // False when the program did not build or gave no binary, whatever the reason.
    virtual bool build(const std::vector<ShaderStage>& stages, ProgramBinary& out) = 0;
};

// Compiles programs on a thread of its own, so the thread that draws never waits for the driver's compiler.
//
// Why: few phone drivers offer GL_KHR_parallel_shader_compile, and without it glLinkProgram holds the drawing thread
// for the whole compile: one frozen frame of up to seconds the first time a style is opened. Here the compile runs in
// a second GL context that shares nothing with the first, and only the finished binary crosses over. The drawing
// thread takes it with glProgramBinary, the way it already loads a style that was opened before.
//
// A job that fails for any reason is only reported Failed; the caller builds that program itself, and so gets the
// driver's own message. A helper whose context cannot be made stays off for the process. The context is closed after
// some idle seconds, since it holds driver memory.
class CompileHelper {
public:
    static constexpr std::chrono::milliseconds kIdle{5000};

    explicit CompileHelper(std::unique_ptr<CompileBackend> backend, std::chrono::milliseconds idle = kIdle);
    // Waits for the compile that runs. The process's own helper is never destroyed.
    ~CompileHelper();
    CompileHelper(const CompileHelper&) = delete;
    CompileHelper& operator=(const CompileHelper&) = delete;

    // The one every live renderer of the process shares (EglCompileBackend.cpp).
    static CompileHelper& process();

    // Any thread. The same stages already queued or running are the same job. An urgent job goes ahead of the ones
    // that are not. Null when the helper is off.
    std::shared_ptr<HelperJob> submit(const std::vector<ShaderStage>& stages, bool urgent);
    void release(const std::shared_ptr<HelperJob>& job);

private:
    void loop();
    void enqueue(const std::shared_ptr<HelperJob>& job);

    std::unique_ptr<CompileBackend> backend_;
    const std::chrono::milliseconds idle_;
    std::mutex mutex_;
    std::condition_variable wake_;
    std::deque<std::shared_ptr<HelperJob>> queue_;
    std::shared_ptr<HelperJob> running_;
    bool off_ = false;
    bool stopping_ = false;
    std::thread thread_;
};

// The helper as a renderer's stager uses it: the process's compile thread and this renderer's binary cache.
class CachedCompileHelper final : public ProgramHelper {
public:
    explicit CachedCompileHelper(ProgramBinaryCache& cache) : cache_(cache) {}
    std::shared_ptr<HelperJob> submit(const std::vector<ShaderStage>& stages, bool urgent) override {
        return CompileHelper::process().submit(stages, urgent);
    }
    void release(const std::shared_ptr<HelperJob>& job) override { CompileHelper::process().release(job); }
    GLuint adopt(const ProgramBinary& binary) override { return cache_.adopt(binary); }
    bool cached(const ProgramKey& key) override { return cache_.has(key); }
    void keep(const ProgramKey& key, const ProgramBinary& binary) override { cache_.keep(key, binary); }

private:
    ProgramBinaryCache& cache_;
};

}  // namespace geode::viz
