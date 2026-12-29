// CompileHelper (core/viz/gl/CompileHelper.hpp) over a fake backend: every compile runs off the asking thread, what a
// frame waits for goes ahead of what is only prepared, the same sources are one job, one nobody wants is not started,
// a failed build is only reported, a helper with no context stays off, and an idle one closes its context.
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdio>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include "util/ThreadNice.hpp"
#include "viz/gl/CompileHelper.hpp"
#include "viz/gl/StylesAhead.hpp"

using namespace geode;
using namespace geode::viz;

namespace {

std::atomic<int> failures{0};

void check(bool ok, const char* what) {
    if (ok) return;
    ++failures;
    std::printf("FAIL: %s\n", what);
}

// What the backend saw, and a gate that holds its builds.
struct Seen {
    std::mutex mutex;
    std::condition_variable changed;
    bool held = false;
    bool opens = true;
    std::vector<std::string> started;
    std::thread::id thread;
    int nice = 0;
    std::atomic<int> opened{0};
    std::atomic<int> closed{0};

    void hold(bool on) {
        {
            const std::lock_guard<std::mutex> lock(mutex);
            held = on;
        }
        changed.notify_all();
    }
    void waitStarted(size_t count) {
        std::unique_lock<std::mutex> lock(mutex);
        changed.wait(lock, [&] { return started.size() >= count; });
    }
    std::vector<std::string> order() {
        const std::lock_guard<std::mutex> lock(mutex);
        return started;
    }
};

class FakeBackend final : public CompileBackend {
public:
    explicit FakeBackend(std::shared_ptr<Seen> seen) : seen_(std::move(seen)) {}
    bool open() override {
        ++seen_->opened;
        return seen_->opens;
    }
    void close() override { ++seen_->closed; }
    bool build(const std::vector<ShaderStage>& stages, ProgramBinary& out) override {
        std::unique_lock<std::mutex> lock(seen_->mutex);
        seen_->started.push_back(stages.back().source);
        seen_->thread = std::this_thread::get_id();
        seen_->nice = util::threadNice();
        seen_->changed.notify_all();
        seen_->changed.wait(lock, [&] { return !seen_->held; });
        if (stages.back().source == "broken") return false;
        out.format = 7;
        out.bytes.assign(stages.back().source.begin(), stages.back().source.end());
        return true;
    }

private:
    std::shared_ptr<Seen> seen_;
};

std::vector<ShaderStage> pair(const std::string& frag) { return {{GL_VERTEX_SHADER, "vert"}, {GL_FRAGMENT_SHADER, frag}}; }

void waitDone(const std::shared_ptr<HelperJob>& job) {
    while (!job->done()) std::this_thread::sleep_for(std::chrono::milliseconds(1));
}

void compilesOnItsOwnThread() {
    const auto seen = std::make_shared<Seen>();
    CompileHelper helper(std::make_unique<FakeBackend>(seen));
    const auto job = helper.submit(pair("a"), true);
    waitDone(job);
    check(job->built() && job->binary.format == 7 && job->binary.bytes == std::vector<unsigned char>{'a'}, "the binary comes back");
    check(seen->thread != std::this_thread::get_id(), "compiled on another thread");
    check(seen->nice == util::kDefaultNice, "which does not rank with the one that draws");
    helper.release(job);
}

void whatAFrameWaitsForGoesFirst() {
    const auto seen = std::make_shared<Seen>();
    CompileHelper helper(std::make_unique<FakeBackend>(seen));
    seen->hold(true);
    std::vector<std::shared_ptr<HelperJob>> jobs{helper.submit(pair("running"), false)};
    seen->waitStarted(1);
    jobs.push_back(helper.submit(pair("ahead 1"), false));
    jobs.push_back(helper.submit(pair("ahead 2"), false));
    jobs.push_back(helper.submit(pair("wanted 1"), true));
    jobs.push_back(helper.submit(pair("wanted 2"), true));
    const auto promoted = helper.submit(pair("ahead 2"), true);
    check(promoted == jobs[2], "the same sources queued are the same job");
    const auto again = helper.submit(pair("running"), true);
    check(again == jobs[0], "the same sources compiling are the same job");
    seen->hold(false);
    for (const auto& job : jobs) waitDone(job);
    check(seen->order() == std::vector<std::string>{"running", "wanted 1", "wanted 2", "ahead 2", "ahead 1"},
          "wanted programs go ahead of prepared ones, in their order");
}

void oneNobodyWantsIsNotStarted() {
    const auto seen = std::make_shared<Seen>();
    CompileHelper helper(std::make_unique<FakeBackend>(seen));
    seen->hold(true);
    const auto running = helper.submit(pair("running"), true);
    seen->waitStarted(1);
    const auto dropped = helper.submit(pair("dropped"), true);
    const auto shared = helper.submit(pair("shared"), true);
    helper.submit(pair("shared"), true);
    helper.release(dropped);
    helper.release(shared);
    helper.release(running);
    seen->hold(false);
    waitDone(shared);
    check(seen->order() == std::vector<std::string>{"running", "shared"}, "a released job never starts, a shared one does");
    check(running->built(), "the one already compiling finishes");
}

void aFailedBuildIsOnlyReported() {
    const auto seen = std::make_shared<Seen>();
    CompileHelper helper(std::make_unique<FakeBackend>(seen));
    const auto broken = helper.submit(pair("broken"), true);
    waitDone(broken);
    check(!broken->built(), "a failed build is reported");
    const auto next = helper.submit(pair("next"), true);
    check(next != nullptr, "the helper goes on");
    waitDone(next);
    check(next->built() && seen->opened == 2, "in a new context");
}

void withNoContextItStaysOff() {
    const auto seen = std::make_shared<Seen>();
    seen->opens = false;
    CompileHelper helper(std::make_unique<FakeBackend>(seen));
    const auto job = helper.submit(pair("a"), true);
    waitDone(job);
    check(!job->built(), "a job without a context fails");
    // Off is set just after the job's state: give the thread that moment.
    for (int i = 0; i < 1000 && helper.submit(pair("b"), true) != nullptr; ++i) std::this_thread::sleep_for(std::chrono::milliseconds(1));
    check(helper.submit(pair("c"), true) == nullptr, "and no more are taken");
    check(seen->opened == 1, "the context is asked for once");
}

void anIdleHelperClosesItsContext() {
    const auto seen = std::make_shared<Seen>();
    CompileHelper helper(std::make_unique<FakeBackend>(seen), std::chrono::milliseconds(5));
    waitDone(helper.submit(pair("a"), true));
    while (seen->closed == 0) std::this_thread::sleep_for(std::chrono::milliseconds(1));
    const auto later = helper.submit(pair("b"), true);
    waitDone(later);
    check(later->built() && seen->opened == 2, "and opens another when asked again");
}

void eachStyleAheadIsGivenOnce() {
    StylesAhead ahead;
    std::set<std::string> seen;
    check(ahead.next(seen).empty(), "none named");
    ahead.set({"a", "b"});
    check(ahead.next(seen) == "a" && ahead.next(seen) == "b" && ahead.next(seen).empty(), "nearest first, once each");
    seen.erase("b");
    check(ahead.next(seen) == "b", "one that was dropped is given again");
    ahead.set({"b", "c"});
    check(ahead.next(seen) == "c", "a new list leaves out what was seen");
}

}  // namespace

int main() {
    compilesOnItsOwnThread();
    whatAFrameWaitsForGoesFirst();
    oneNobodyWantsIsNotStarted();
    aFailedBuildIsOnlyReported();
    withNoContextItStaysOff();
    anIdleHelperClosesItsContext();
    eachStyleAheadIsGivenOnce();
    if (failures != 0) {
        std::printf("compile_helper_test: %d failure(s)\n", failures.load());
        return 1;
    }
    std::printf("compile_helper_test: ok\n");
    return 0;
}
