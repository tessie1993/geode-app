#pragma once
#include <android/choreographer.h>
#include <android/native_window.h>

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <thread>

#include "stage/StageClient.hpp"
#include "stage/StageCore.hpp"
#include "stage/android/EglWindow.hpp"
#include "stage/android/Inbox.hpp"
#include "util/WorkHint.hpp"

// One surface's stage thread: an ALooper thread that owns the EGL context and window
// surface and carries out what core/stage/StageCore asks for through its port. It decides nothing itself: what a
// command means and when a frame is drawn is StageCore's, when EGL objects live is StageLifecycle's.
//
// The asynchronous setters may be called from any thread and return at once: a frame late on the stage thread never
// holds up the caller. GameActivity's destroy contract uses the one bounded synchronous form below. The stage
// holds the client from start() until its release, which is the client's last call, on this thread.
namespace geode::stage::platform {

class StageThread final : private StagePort {
public:
    // How long any other command waits for room in a full queue, and how long destroy waits, in all, for the thread to
    // finish.
    static constexpr std::chrono::milliseconds kPushWait{100};
    static constexpr std::chrono::milliseconds kQuitWait{200};
    // GameActivity's destroy callback runs on the main thread and must not return until the stage has stopped
    // touching the old window. A wedged driver must not hold that thread forever.
    static constexpr std::chrono::milliseconds kAckWait{1000};

    static std::shared_ptr<StageThread> start(Kind kind, std::shared_ptr<StageClient> client, float capFps);

    StageThread(Kind kind, std::shared_ptr<StageClient> client, float capFps);
    StageThread(const StageThread&) = delete;
    StageThread& operator=(const StageThread&) = delete;
    ~StageThread() override;

    // A window (acquired here for the stage) or none. Returns at once; the stage applies it between frames. With none,
    // the EGL surface on the old window exists until then. The stage holds its own reference to that window, so the late
    // destroy is safe (a swap on a window its owner let go of fails and the surface is rebuilt or dropped), and the state
    // word's surface bit tells when it has happened.
    void setWindow(ANativeWindow* window, int width, int height);
    // The synchronous form used by GameActivity's direct callbacks. False means the stage was gone or the
    // bounded acknowledgement expired; the caller must treat that as a failed handover, not keep using the window.
    bool setWindowAndWait(ANativeWindow* window, int width, int height);
    void setSize(int width, int height);
    void setMode(RunMode mode);
    void setPaused(bool paused);
    // One frame, even while nothing paces. Returns at once with the request's number; the frame events say kFrameRedrawn
    // when redrawnSequence has reached it. 0: the stage is gone, no frame will come.
    int64_t redraw();
    int64_t redrawnSequence() const { return core_.redrawnSequence(); }
    void setCap(float capFps);
    // Has the stage thread call the client's service once, between frames.
    void service();
    // A system memory trim: the stage sheds its spares even when it draws no frame to read the signal.
    void trim();

    uint32_t state() const { return core_.state(); }
    int64_t frameBudgetNs() const { return core_.frameBudgetNs(); }
    // The frame events since the last call. Drains the wake descriptor first, then clears its flag, then takes, so an
    // event that lands in between still has a signal waiting (a spare wake is harmless, a lost one is not).
    uint32_t takeEvents();
    // A new descriptor the shell may poll: readable from the moment frame events are waiting until takeEvents, so
    // the main thread sleeps between events instead of looking every vsync. The caller closes it; -1 if none.
    int eventFd() const;

    // Asks the thread to quit and waits up to kQuitWait in all: joined when the thread finished, else left to
    // finish on its own.
    void quitAndWait();

private:
    void run();
    void loop();
    void push(const Command& command, Merge merge);
    int64_t enqueueWindowLocked(ANativeWindow* window, int width, int height);
    bool waitApplied(int64_t sequence);

    Outcome createContext(bool& surfaceless) override;
    Outcome createSurface(void* window) override;
    Outcome makeCurrent() override;
    Outcome makeCurrentSurfaceless() override;
    void releaseCurrent() override;
    void destroySurface() override;
    void destroyContext() override;
    Outcome swap() override;
    void finishGpu() override;
    void wakeAtVsync() override;
    void releaseWindow(void* window) override;
    void setFrameRate(void* window, float fps) override;
    void pace(bool on, const FrameBudget& budget) override;
    PaceTimes paceTimes() override;
    int64_t lastGpuNs() override { return lastGpuNs_; }
    int64_t nowNs() override;
    void windowApplied(int64_t sequence) override;
    void frameWork(int64_t budgetNs, int64_t cpuNs, int64_t gpuNs, int64_t startNs) override;
    void framesRecorded(const std::string& csv) override;

    static void onVsync(const AChoreographerFrameCallbackData* data, void* self);
    static void onRefreshRate(int64_t periodNs, void* self);

    std::shared_ptr<Inbox> inbox_;
    EglWindow egl_;  // stage thread only
    StageCore core_;
    util::WorkHint workHint_;  // stage thread only: ADPF for the frames the pacer paces

    // Stage thread only. The Choreographer of this thread's looper: the vsync a stage without Swappy waits for, and the
    // display's refresh period.
    AChoreographer* choreographer_ = nullptr;
    bool vsyncPosted_ = false;
    bool vsyncArrived_ = false;
    int64_t vsyncPresentNs_ = 0;
    int64_t refreshPeriodNs_ = 0;
    // The frame budget StageCore last handed on: its swap interval is the one Swappy is given.
    FrameBudget budget_;
    int64_t lastGpuNs_ = 0;
    // The window's standing frame-rate vote, restated after anything Swappy may have voted over.
    void* voteWindow_ = nullptr;
    float voteFps_ = 0.0f;

    // Readable while frame events wait; written by the stage thread after a step, drained by takeEvents. -1: none.
    int eventFd_ = -1;
    std::atomic<bool> eventSignalled_{false};

    std::atomic<int64_t> nextSeq_{0};
    // Quit is this flag, which no full queue can lose; its command only wakes the thread.
    std::atomic<bool> quit_{false};

    std::mutex ackLock_;
    std::condition_variable ackCv_;
    int64_t appliedSeq_ = 0;  // under ackLock_
    bool finished_ = false;   // under ackLock_
    std::thread thread_;
};

}  // namespace geode::stage::platform
