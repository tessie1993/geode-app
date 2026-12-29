#pragma once
#include <GLES3/gl3.h>

#include <memory>
#include <optional>
#include <string>
#include <vector>

#include "viz/gl/ProgramBinaryCache.hpp"
#include "viz/gl/ProgramHelper.hpp"

namespace geode::viz {

class BuildBudget;

// The GL half of staged scene builds (see ScenePrep.hpp for why and for the frame-level steps).
//
// While an Attempt is open on the GL thread, every program::build and ComputeProgram::build call
// on that thread comes here instead of compiling inline. A program that is already compiled is
// handed over (the caller owns it from then on, exactly as if it had built it); one that is not
// is queued and the caller gets a placeholder, an empty program object that draws nothing and that
// it deletes like any other, and the attempt is marked deferred. Outside attempts, step() starts
// queued work and collects finished work inside a BuildBudget: with
// GL_KHR_parallel_shader_compile the driver compiles in the background and step() only polls
// COMPLETION_STATUS_KHR; without it a ProgramHelper compiles them on a thread of its own (setHelper) and step()
// takes the binaries; without that either, one program compiles per frame. Programs keyed for the
// ProgramBinaryCache still load from and store to it, so a warm cache makes staging nearly free.
//
// GL thread only, like the scenes. Outside an attempt nothing changes: builds compile inline.
class ProgramStager {
public:
    explicit ProgramStager(ProgramBinaryCache* cache) : cache_(cache) {}
    // Deletes what it holds, as clear() does: a renderer destroyed while its context lives (the cast's
    // fallback, freed and made again during a cast) took its staged programs with it before. Without a
    // context the deletes are no-ops, as for the renderer's other owners.
    ~ProgramStager() {
        clear();
        setHelper(nullptr);
    }
    ProgramStager(const ProgramStager&) = delete;
    ProgramStager& operator=(const ProgramStager&) = delete;

    // The stager the calling thread's builds go through; null outside an Attempt.
    static ProgramStager* current();

    class Attempt {
    public:
        explicit Attempt(ProgramStager& stager);
        ~Attempt();
        Attempt(const Attempt&) = delete;
        Attempt& operator=(const Attempt&) = delete;
        // A placeholder was handed out: the scene built in this attempt is not whole.
        bool deferred() const { return stager_.deferred_; }

    private:
        ProgramStager& stager_;
        ProgramStager* previous_;
    };

    // A current context: picks up GL_KHR_parallel_shader_compile. Anything held belonged to the
    // old context and is forgotten without GL calls.
    void onContext(bool parallelCompile);
    // Who compiles for a driver with no parallel compile, and ahead of need (sendAhead) on any; null for nobody. After
    // onContext(), and for as long as the stager lives or until the next one is set.
    void setHelper(ProgramHelper* helper) {
        if (helper != helper_) {
            for (const auto& sent : ahead_) helper_->release(sent.job);
            ahead_.clear();
        }
        helper_ = helper;
        helperRefused_ = false;
    }
    // Inside an Attempt. 0 with `error` set when the program failed to build, as program::build
    // reports it; `placeholder` (optional) says the result is a stand-in. `cached` false keeps the
    // program out of the binary cache (program::build with a null cache).
    GLuint obtain(const std::vector<ShaderStage>& stages, std::string* error, bool* placeholder = nullptr,
                  bool cached = true);
    // Outside attempts, once per frame while the stager is not idle, within `sliceS` (BuildBudget::sliceFor).
    void step(double nowS, double sliceS);
    // Nothing queued, nothing compiling and no binary still to store.
    bool idle() const;
    // Inside an Attempt: a placeholder was already handed out.
    bool deferred() const { return deferred_; }
    // GL thread with the context that made them: deletes everything held.
    void clear();
    // The context is gone: drops everything held without GL calls.
    void forget();
    // The style whose programs are asked for from here on, for compiling().
    void setStyle(const std::string& id) { style_ = id; }
    // Right after an Attempt: what it asked for is not built here but compiled by the helper, behind anything a frame
    // waits for, into the binary cache. Programs already there are left out. The stager is empty again after it.
    void sendAhead();
    // Each live frame: stores the programs sent ahead, and those of an abandoned scene that were already compiling.
    void harvest();
    bool aheadPending() const { return !ahead_.empty(); }
    // Drawing stops: what the helper has not started of them is let go. The styles that lost a program.
    std::vector<std::string> dropAhead();
    // Calls `fn` with the style of each compile that goes on though no scene here waits for it.
    template <typename Fn>
    void compiling(Fn fn) const {
        for (const auto& sent : ahead_) fn(sent.style);
    }
    bool canSendAhead() const { return helper_ != nullptr && !helperRefused_; }
    bool parallel() const { return parallel_; }
    // Moves each time a program finishes (built, failed or loaded from the cache), and while the helper has one to do,
    // which ends in time as a compile on this thread does: ScenePrep's stall clock.
    int progress() const { return progress_; }

private:
    struct Job {
        GLuint program = 0;
        std::vector<GLuint> shaders;
        bool retrievable = false;
    };
    struct Entry {
        std::vector<ShaderStage> stages;
        std::optional<ProgramKey> cacheKey;
        int queued = 0;
        std::vector<GLuint> ready;
        std::vector<Job> inFlight;
        bool failed = false;
        std::string error;
        bool missed = false;
        bool stored = false;
        GLuint unstored = 0;
        // The helper's compile of it, held until the entry goes, so a second copy comes from the same binary.
        std::shared_ptr<HelperJob> job;
        bool helperFailed = false;
    };
    // A compile whose binary only goes to disk: sent ahead, or its scene was abandoned while it ran.
    struct Sent {
        std::string style;
        ProgramKey key;
        std::shared_ptr<HelperJob> job;
    };

    Entry& entryFor(const std::vector<ShaderStage>& stages, bool cached);
    Job kick(const Entry& entry) const;
    void finish(Entry& entry, Job job);
    void collectFinished(BuildBudget& budget);
    void collectHelped(BuildBudget& budget);
    bool helped(const Entry& entry) const { return !parallel_ && canSendAhead() && !entry.helperFailed; }
    void giveBack(Entry& entry);
    void startQueued(BuildBudget& budget);
    void storeFinished(BuildBudget& budget);
    void storeOwed(Entry& entry);
    bool building() const;
    int inFlightCount() const;

    ProgramBinaryCache* cache_;
    bool parallel_ = false;
    bool deferred_ = false;
    int progress_ = 0;
    std::vector<Entry> entries_;
    ProgramHelper* helper_ = nullptr;
    // The driver did not take a binary the helper made: every program is compiled here from then on.
    bool helperRefused_ = false;
    std::string style_;
    std::vector<Sent> ahead_;
};

}  // namespace geode::viz
