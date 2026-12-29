#include "viz/gl/CompileHelper.hpp"

#include <algorithm>
#include <system_error>
#include <utility>

#include <pthread.h>

#include "util/ThreadName.hpp"
#include "util/ThreadNice.hpp"

namespace geode::viz {

CompileHelper::CompileHelper(std::unique_ptr<CompileBackend> backend, std::chrono::milliseconds idle)
    : backend_(std::move(backend)), idle_(idle) {}

CompileHelper::~CompileHelper() {
    {
        const std::lock_guard<std::mutex> lock(mutex_);
        stopping_ = true;
    }
    wake_.notify_all();
    if (thread_.joinable()) thread_.join();
}

// Under the lock.
void CompileHelper::enqueue(const std::shared_ptr<HelperJob>& job) {
    const auto at = job->urgent ? std::find_if(queue_.begin(), queue_.end(), [](const auto& queued) { return !queued->urgent; })
                                : queue_.end();
    queue_.insert(at, job);
}

std::shared_ptr<HelperJob> CompileHelper::submit(const std::vector<ShaderStage>& stages, bool urgent) {
    std::shared_ptr<HelperJob> job;
    {
        const std::lock_guard<std::mutex> lock(mutex_);
        if (off_ || stopping_) return nullptr;
        if (running_ && sameStages(running_->stages, stages)) {
            ++running_->claims;
            return running_;
        }
        const auto same = std::find_if(queue_.begin(), queue_.end(), [&](const auto& queued) { return sameStages(queued->stages, stages); });
        if (same != queue_.end()) {
            job = *same;
            ++job->claims;
            if (urgent && !job->urgent) {
                queue_.erase(same);
                job->urgent = true;
                enqueue(job);
            }
            return job;
        }
        if (!thread_.joinable()) {
            try {
                thread_ = std::thread([this] { loop(); });
            } catch (const std::system_error&) {
                off_ = true;
                return nullptr;
            }
        }
        job = std::make_shared<HelperJob>(stages);
        job->claims = 1;
        job->urgent = urgent;
        enqueue(job);
    }
    wake_.notify_one();
    return job;
}

void CompileHelper::release(const std::shared_ptr<HelperJob>& job) {
    if (!job) return;
    const std::lock_guard<std::mutex> lock(mutex_);
    if (--job->claims > 0) return;
    std::erase(queue_, job);
}

void CompileHelper::loop() {
    pthread_setname_np(pthread_self(), util::kShaderThreadName);
    // Not the drawing thread's nice, which it would take from its spawner.
    util::setThreadNice(util::kDefaultNice);
    bool open = false;
    std::unique_lock<std::mutex> lock(mutex_);
    const auto awake = [this] { return stopping_ || !queue_.empty(); };
    while (true) {
        if (open && !wake_.wait_for(lock, idle_, awake)) {
            lock.unlock();
            backend_->close();
            open = false;
            lock.lock();
        }
        wake_.wait(lock, awake);
        if (stopping_) break;
        running_ = std::move(queue_.front());
        queue_.pop_front();
        const std::shared_ptr<HelperJob> job = running_;
        job->state.store(HelperJob::State::Running, std::memory_order_release);
        lock.unlock();
        if (!open) open = backend_->open();
        const bool usable = open;
        const bool built = open && backend_->build(job->stages, job->binary);
        if (open && !built) {
            // A lost context fails every build after it; a new one costs little next to a compile.
            backend_->close();
            open = false;
        }
        lock.lock();
        running_.reset();
        job->state.store(built ? HelperJob::State::Built : HelperJob::State::Failed, std::memory_order_release);
        if (!usable) {
            off_ = true;
            for (const auto& queued : queue_) queued->state.store(HelperJob::State::Failed, std::memory_order_release);
            queue_.clear();
        }
    }
    lock.unlock();
    if (open) backend_->close();
}

}  // namespace geode::viz
