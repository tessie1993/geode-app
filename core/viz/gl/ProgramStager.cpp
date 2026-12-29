#include "viz/gl/ProgramStager.hpp"

#include <GLES3/gl31.h>

#include <chrono>

#include "viz/gl/GlProber.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/ScenePrep.hpp"
#include "util/Trace.hpp"

#ifndef GL_COMPLETION_STATUS_KHR
#define GL_COMPLETION_STATUS_KHR 0x91B1
#endif

namespace geode::viz {

namespace {

// Per thread, so a live renderer staging on its GL thread never reroutes an export renderer's
// builds on another thread.
thread_local ProgramStager* tCurrent = nullptr;

// Parallel kicks still occupy driver threads and memory; more than this many at once buys nothing.
constexpr int kMaxInFlight = 4;

double nowSeconds() {
    return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count();
}

}  // namespace

ProgramStager* ProgramStager::current() { return tCurrent; }

ProgramStager::Attempt::Attempt(ProgramStager& stager) : stager_(stager), previous_(tCurrent) {
    stager_.deferred_ = false;
    tCurrent = &stager_;
}

ProgramStager::Attempt::~Attempt() { tCurrent = previous_; }

void ProgramStager::onContext(bool parallelCompile) {
    forget();
    parallel_ = parallelCompile;
}

ProgramStager::Entry& ProgramStager::entryFor(const std::vector<ShaderStage>& stages, bool cached) {
    Entry* found = nullptr;
    for (auto& entry : entries_) {
        if (sameStages(entry.stages, stages)) {
            found = &entry;
            break;
        }
    }
    if (!found) {
        entries_.emplace_back();
        found = &entries_.back();
        found->stages = stages;
    }
    // The same key program::build uses, so staged and inline builds share binaries. A pair first asked for uncached
    // takes the key when a later request wants the cache.
    if (cached && !found->cacheKey && cache_ && stages.size() == 2 && stages[0].type == GL_VERTEX_SHADER &&
        stages[1].type == GL_FRAGMENT_SHADER) {
        found->cacheKey = cache_->keyFor(stages[0].source, stages[1].source);
    }
    return *found;
}

GLuint ProgramStager::obtain(const std::vector<ShaderStage>& stages, std::string* error, bool* placeholder, bool cached) {
    if (placeholder) *placeholder = false;
    Entry& entry = entryFor(stages, cached);
    if (entry.failed) {
        if (error) *error = entry.error;
        return 0;
    }
    if (!entry.ready.empty()) {
        const GLuint program = entry.ready.back();
        entry.ready.pop_back();
        if (program == entry.unstored) storeOwed(entry);
        return program;
    }
    // One more copy wanted (a scene may build the same pair twice); the attempt cannot finish.
    entry.queued++;
    deferred_ = true;
    if (placeholder) *placeholder = true;
    return glCreateProgram();
}

int ProgramStager::inFlightCount() const {
    int count = 0;
    for (const auto& entry : entries_) count += static_cast<int>(entry.inFlight.size());
    return count;
}

bool ProgramStager::idle() const {
    for (const auto& entry : entries_) {
        if (entry.queued > 0 || !entry.inFlight.empty() || entry.unstored != 0) return false;
    }
    return true;
}

bool ProgramStager::building() const {
    for (const auto& entry : entries_) {
        if (entry.queued > 0 || !entry.inFlight.empty()) return true;
    }
    return false;
}

void ProgramStager::storeOwed(Entry& entry) {
    cache_->store(*entry.cacheKey, entry.unstored);
    entry.unstored = 0;
}

ProgramStager::Job ProgramStager::kick(const Entry& entry) const {
    const util::TraceSection section("geode.programCompile");
    Job job;
    job.program = glCreateProgram();
    for (const auto& stage : entry.stages) {
        const GLuint shader = glCreateShader(stage.type);
        const char* text = stage.source.c_str();
        glShaderSource(shader, 1, &text, nullptr);
        glCompileShader(shader);
        glAttachShader(job.program, shader);
        job.shaders.push_back(shader);
    }
    if (entry.cacheKey) {
        cache_->markRetrievable(job.program);
        job.retrievable = true;
    }
    // With the parallel extension none of these calls waits; the status queries in finish() would.
    glLinkProgram(job.program);
    return job;
}

void ProgramStager::finish(Entry& entry, Job job) {
    ++progress_;
    std::string error;
    // The status says it failed, not the log: a driver may leave a failed compile's log empty.
    bool failed = false;
    for (size_t i = 0; i < job.shaders.size() && !failed; ++i) {
        GLint status = 0;
        glGetShaderiv(job.shaders[i], GL_COMPILE_STATUS, &status);
        if (status == 0) {
            failed = true;
            error = program::infoLog(job.shaders[i], false);
            if (entry.stages[i].type == GL_COMPUTE_SHADER) error = "compute compile failed: " + error;
        }
    }
    if (!failed) {
        GLint status = 0;
        glGetProgramiv(job.program, GL_LINK_STATUS, &status);
        if (status == 0) {
            failed = true;
            error = "Link failed: " + program::infoLog(job.program, true);
        }
    }
    for (const GLuint shader : job.shaders) {
        glDetachShader(job.program, shader);
        glDeleteShader(shader);
    }
    if (failed) {
        glDeleteProgram(job.program);
        entry.failed = true;
        entry.error = error;
        entry.queued = 0;
        return;
    }
    if (job.retrievable && !entry.stored) {
        entry.stored = true;
        entry.unstored = job.program;
    }
    entry.ready.push_back(job.program);
}

void ProgramStager::step(double nowS, double sliceS) {
    BuildBudget budget;
    budget.begin(nowS, sliceS);
    if (parallel_) collectFinished(budget);
    collectHelped(budget);
    startQueued(budget);
    if (!building()) storeFinished(budget);
    prober::drainErrors();
}

void ProgramStager::collectFinished(BuildBudget& budget) {
    for (auto& entry : entries_) {
        for (size_t i = 0; i < entry.inFlight.size();) {
            GLint done = GL_FALSE;
            glGetProgramiv(entry.inFlight[i].program, GL_COMPLETION_STATUS_KHR, &done);
            if (done == GL_FALSE) {
                ++i;
                continue;
            }
            if (entry.failed) {
                const Job job = entry.inFlight[i];
                entry.inFlight.erase(entry.inFlight.begin() + static_cast<std::ptrdiff_t>(i));
                ++progress_;
                for (const GLuint shader : job.shaders) glDeleteShader(shader);
                glDeleteProgram(job.program);
                continue;
            }
            if (!budget.allows(nowSeconds(), false)) return;
            const Job job = entry.inFlight[i];
            entry.inFlight.erase(entry.inFlight.begin() + static_cast<std::ptrdiff_t>(i));
            finish(entry, job);
            budget.spend(false);
        }
    }
}

// The helper's finished compiles, taken as binaries inside the frame's slice. One that failed, whatever the reason, is
// built here instead, which also gives the driver's own message.
void ProgramStager::collectHelped(BuildBudget& budget) {
    for (auto& entry : entries_) {
        if (!entry.job || entry.helperFailed) continue;
        if (!entry.job->done()) {
            ++progress_;
            continue;
        }
        if (!entry.job->built()) {
            entry.helperFailed = true;
            ++progress_;
            continue;
        }
        while (entry.queued > 0) {
            if (!budget.allows(nowSeconds(), false)) return;
            const GLuint program = helper_->adopt(entry.job->binary);
            budget.spend(false);
            ++progress_;
            if (program == 0) {
                entry.helperFailed = true;
                helperRefused_ = true;
                break;
            }
            entry.ready.push_back(program);
            entry.queued--;
            if (entry.cacheKey && !entry.stored) {
                entry.stored = true;
                helper_->keep(*entry.cacheKey, entry.job->binary);
            }
        }
    }
}

// The entry goes: a compile that already runs is worth its binary, one still waiting is not.
void ProgramStager::giveBack(Entry& entry) {
    if (!entry.job) return;
    if (entry.cacheKey && !entry.stored && !entry.helperFailed && !helperRefused_ && (entry.job->running() || entry.job->built())) {
        ahead_.push_back({style_, *entry.cacheKey, std::move(entry.job)});
    } else {
        helper_->release(entry.job);
    }
    entry.job.reset();
}

void ProgramStager::sendAhead() {
    if (canSendAhead()) {
        for (const auto& entry : entries_) {
            if (entry.queued == 0 || !entry.cacheKey || helper_->cached(*entry.cacheKey)) continue;
            if (auto job = helper_->submit(entry.stages, false)) ahead_.push_back({style_, *entry.cacheKey, std::move(job)});
        }
    }
    clear();
}

void ProgramStager::harvest() {
    std::erase_if(ahead_, [this](const Sent& sent) {
        if (!sent.job->done()) return false;
        if (sent.job->built()) helper_->keep(sent.key, sent.job->binary);
        helper_->release(sent.job);
        return true;
    });
}

std::vector<std::string> ProgramStager::dropAhead() {
    std::vector<std::string> styles;
    std::erase_if(ahead_, [&](const Sent& sent) {
        if (sent.job->running() || sent.job->done()) return false;
        helper_->release(sent.job);
        styles.push_back(sent.style);
        return true;
    });
    return styles;
}

void ProgramStager::forget() {
    for (auto& entry : entries_) giveBack(entry);
    entries_.clear();
}

void ProgramStager::startQueued(BuildBudget& budget) {
    for (auto& entry : entries_) {
        while (entry.queued > 0 && !entry.failed) {
            if (entry.cacheKey && !entry.missed) {
                if (!budget.allows(nowSeconds(), false)) return;
                const GLuint cached = cache_->load(*entry.cacheKey);
                budget.spend(false);
                if (cached != 0) {
                    ++progress_;
                    entry.ready.push_back(cached);
                    entry.queued--;
                    continue;
                }
                entry.missed = true;
            }
            if (helped(entry)) {
                if (!entry.job) entry.job = helper_->submit(entry.stages, true);
                if (entry.job) break;
                entry.helperFailed = true;
            }
            const bool blocking = !parallel_;
            if (parallel_ && inFlightCount() >= kMaxInFlight) return;
            if (!budget.allows(nowSeconds(), blocking)) return;
            Job job = kick(entry);
            budget.spend(blocking);
            entry.queued--;
            if (blocking) {
                finish(entry, job);
            } else {
                entry.inFlight.push_back(job);
            }
        }
    }
}

void ProgramStager::storeFinished(BuildBudget& budget) {
    for (auto& entry : entries_) {
        if (entry.unstored == 0) continue;
        if (!budget.allows(nowSeconds(), false)) return;
        storeOwed(entry);
        budget.spend(false);
        ++progress_;
    }
}

void ProgramStager::clear() {
    for (auto& entry : entries_) {
        for (const GLuint program : entry.ready) glDeleteProgram(program);
        for (const auto& job : entry.inFlight) {
            for (const GLuint shader : job.shaders) glDeleteShader(shader);
            glDeleteProgram(job.program);
        }
        giveBack(entry);
    }
    entries_.clear();
}

}  // namespace geode::viz
