#include <game-activity/GameActivity.h>

#include <android/log.h>
#include <new>

#include <algorithm>

#include "api/geode_api.h"
#include "api/geode_stage_api.h"
#include "geode_game_activity_host.h"

// Direct GameActivityCallbacks integration (developer.android.com/reference/games/game-activity/struct/
// game-activity-callbacks). Callbacks run on the app main thread; StageThread remains the only render loop.
namespace {

constexpr const char* kTag = "GeodeGameActivity";

void logWarning(const char* message) { __android_log_print(ANDROID_LOG_WARN, kTag, "%s", message); }

// One per Activity generation. The retained Stage and its StageThread outlive this object; the host only owns the
// current window identity, pending callbacks, and the Activity-scoped Swappy attachment. Every callback and both bind
// functions run on the app main thread, so no lock or JNIEnv is cached here.
class GameActivityHost final {
public:
    explicit GameActivityHost(GameActivity* activity)
        : activity_(activity) {
        geode_stage_pacing_attach(activity_->env, activity_->javaGameActivity);
        swappyAttached_ = true;
    }

    ~GameActivityHost() { shutdown(); }

    void bind(geode_stage* stage) {
        if (!stage || stage_ == stage) return;
        unbind();
        stage_ = stage;
        replay();
    }

    void unbind(geode_stage* stage = nullptr) {
        if (!stage_ || (stage && stage_ != stage)) return;
        // The window's destroy callback cannot reach a stage unbound here, and nothing may draw into
        // the window once that callback returns, so the stage lets go of it now. The C handle is
        // id-based and ignores a Stage that has already closed.
        if (window_ && !geode_stage_set_window_sync(stage_, nullptr, 0, 0)) {
            logWarning("stage did not detach from the window when unbound");
        }
        stage_ = nullptr;
    }

    void windowCreated(ANativeWindow* window) {
        if (!window) return;
        if (window_ && window_ != window) {
            if (stage_ && !geode_stage_set_window_sync(stage_, nullptr, 0, 0)) {
                logWarning("old window did not detach before replacement");
            }
        }
        window_ = window;
        width_ = std::max(0, ANativeWindow_getWidth(window));
        height_ = std::max(0, ANativeWindow_getHeight(window));
        pendingRedraw_ = false;
        if (stage_) geode_stage_set_window(stage_, window_, width_, height_);
    }

    void windowResized(ANativeWindow* window, int32_t width, int32_t height) {
        if (!window || window_ != window) return;
        width_ = std::max(0, width);
        height_ = std::max(0, height);
        if (stage_) geode_stage_set_size(stage_, width_, height_);
    }

    void redraw(ANativeWindow* window) {
        if (!window || window_ != window) return;
        if (!stage_) {
            pendingRedraw_ = true;
            return;
        }
        if (!geode_stage_redraw_sync(stage_)) logWarning("stage did not acknowledge the requested redraw");
    }

    void windowDestroyed(ANativeWindow* window) {
        if (!window || window_ != window) return;
        if (stage_ && !geode_stage_set_window_sync(stage_, nullptr, 0, 0)) {
            logWarning("stage did not acknowledge window destruction");
        }
        window_ = nullptr;
        width_ = 0;
        height_ = 0;
        pendingRedraw_ = false;
    }

private:
    void replay() {
        if (!stage_ || !window_) return;
        geode_stage_set_window(stage_, window_, width_, height_);
        // The framework's redraw request returned long ago; nobody waits on this frame.
        if (pendingRedraw_) {
            pendingRedraw_ = false;
            geode_stage_redraw(stage_);
        }
    }

    void shutdown() {
        if (shutdown_) return;
        shutdown_ = true;
        if (window_ && stage_ && !geode_stage_set_window_sync(stage_, nullptr, 0, 0)) {
            logWarning("stage did not detach during host destruction");
        }
        window_ = nullptr;
        width_ = 0;
        height_ = 0;
        pendingRedraw_ = false;
        stage_ = nullptr;
        if (swappyAttached_) {
            geode_stage_pacing_detach(activity_->env, activity_->javaGameActivity);
            swappyAttached_ = false;
        }
    }

    GameActivity* activity_ = nullptr;
    geode_stage* stage_ = nullptr;
    ANativeWindow* window_ = nullptr;
    int width_ = 0;
    int height_ = 0;
    bool pendingRedraw_ = false;
    bool swappyAttached_ = false;
    bool shutdown_ = false;
};

GameActivityHost* gCurrentHost = nullptr;  // main thread only

GameActivityHost* hostOf(GameActivity* activity) {
    return activity ? static_cast<GameActivityHost*>(activity->instance) : nullptr;
}

void onNativeWindowCreated(GameActivity* activity, ANativeWindow* window) {
    if (auto* host = hostOf(activity)) host->windowCreated(window);
}

void onNativeWindowResized(GameActivity* activity, ANativeWindow* window, int32_t width, int32_t height) {
    if (auto* host = hostOf(activity)) host->windowResized(window, width, height);
}

void onNativeWindowRedrawNeeded(GameActivity* activity, ANativeWindow* window) {
    if (auto* host = hostOf(activity)) host->redraw(window);
}

void onNativeWindowDestroyed(GameActivity* activity, ANativeWindow* window) {
    if (auto* host = hostOf(activity)) host->windowDestroyed(window);
}

void onDestroy(GameActivity* activity) {
    auto* host = hostOf(activity);
    activity->instance = nullptr;
    if (gCurrentHost == host) gCurrentHost = nullptr;
    delete host;
}

}  // namespace

extern "C" __attribute__((visibility("default"))) void GameActivity_onCreate(GameActivity* activity, void*, size_t) {
    if (!activity || !activity->callbacks) return;
    auto* host = new (std::nothrow) GameActivityHost(activity);
    if (!host) {
        logWarning("could not allocate the GameActivity host");
        return;
    }
    activity->instance = host;
    gCurrentHost = host;

    GameActivityCallbacks* callbacks = activity->callbacks;
    *callbacks = GameActivityCallbacks{};
    // Every other callback stays null: the library returns false for input (it falls through to
    // the Activity and Compose) and skips marshalling an event nobody reads. GeodeApp trims memory.
    callbacks->onDestroy = onDestroy;
    callbacks->onNativeWindowCreated = onNativeWindowCreated;
    callbacks->onNativeWindowResized = onNativeWindowResized;
    callbacks->onNativeWindowRedrawNeeded = onNativeWindowRedrawNeeded;
    callbacks->onNativeWindowDestroyed = onNativeWindowDestroyed;
}

void geode_game_activity_bind_stage(geode_stage* stage) {
    if (gCurrentHost) gCurrentHost->bind(stage);
}

void geode_game_activity_unbind_stage(geode_stage* stage) {
    if (gCurrentHost) gCurrentHost->unbind(stage);
}
