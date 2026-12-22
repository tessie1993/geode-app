#include <game-activity/GameActivity.h>

#include <android/log.h>
#include <new>

#include <algorithm>

#include "api/geode_api.h"
#include "api/geode_stage_api.h"
#include "geode_game_activity_host.h"
#include "stage/RedrawGate.hpp"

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
        redrawGate_.reset();
        replay();
    }

    void unbind(geode_stage* stage = nullptr) {
        if (!stage_ || (stage && stage_ != stage)) return;
        // The retained Stage hears nothing from this host afterwards: it lets the window go now, before the
        // Activity destroys it. The C handle is id-based and ignores a Stage that has already closed.
        if (window_ && !geode_stage_set_window_sync(stage_, nullptr, 0, 0)) {
            logWarning("stage did not detach from the window before unbinding");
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
        redrawGate_.reset();
        redrawGate_.sized(width_, height_);
        pendingRedraw_ = false;
        if (stage_) geode_stage_set_window(stage_, window_, width_, height_);
    }

    void windowResized(ANativeWindow* window, int32_t width, int32_t height) {
        if (!window || window_ != window) return;
        width_ = std::max(0, width);
        height_ = std::max(0, height);
        redrawGate_.sized(width_, height_);
        if (stage_) geode_stage_set_size(stage_, width_, height_);
    }

    void redraw(ANativeWindow* window) {
        if (!window || window_ != window) return;
        if (!stage_) {
            pendingRedraw_ = true;
            return;
        }
        // A window already drawn at its size (a SurfaceView alpha change asks too) gets its frame without the wait.
        if (!redrawGate_.mustWait()) {
            geode_stage_redraw(stage_);
            return;
        }
        redrawAndWait("stage did not acknowledge the requested redraw");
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
        redrawGate_.reset();
    }

    void trim(int level) { geode_memory_trim(level); }

private:
    void replay() {
        if (!stage_ || !window_) return;
        geode_stage_set_window(stage_, window_, width_, height_);
        if (pendingRedraw_) {
            pendingRedraw_ = false;
            redrawAndWait("stage did not acknowledge a pending redraw");
        }
    }

    void redrawAndWait(const char* failure) {
        const bool drawn = geode_stage_redraw_sync(stage_) != 0;
        redrawGate_.acknowledged(drawn);
        if (!drawn) logWarning(failure);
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
    geode::stage::RedrawGate redrawGate_;
    bool swappyAttached_ = false;
    bool shutdown_ = false;
};

GameActivityHost* gCurrentHost = nullptr;  // main thread only

GameActivityHost* hostOf(GameActivity* activity) {
    return activity ? static_cast<GameActivityHost*>(activity->instance) : nullptr;
}

void onStart(GameActivity*) {}
void onResume(GameActivity*) {}
void onPause(GameActivity*) {}
void onStop(GameActivity*) {}

void onWindowFocusChanged(GameActivity*, bool) {}
void onConfigurationChanged(GameActivity*) {}
void onWindowInsetsChanged(GameActivity*) {}
void onContentRectChanged(GameActivity*, const ARect*) {}
void onSoftwareKeyboardVisibilityChanged(GameActivity*, bool) {}

bool onTouchEvent(GameActivity*, const GameActivityMotionEvent*) { return false; }
bool onKeyDown(GameActivity*, const GameActivityKeyEvent*) { return false; }
bool onKeyUp(GameActivity*, const GameActivityKeyEvent*) { return false; }
void onTextInputEvent(GameActivity*, const GameTextInputState*) {}
bool onEditorAction(GameActivity*, int) { return false; }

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

void onTrimMemory(GameActivity* activity, int level) {
    if (auto* host = hostOf(activity)) host->trim(level);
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
    callbacks->onStart = onStart;
    callbacks->onResume = onResume;
    callbacks->onPause = onPause;
    callbacks->onStop = onStop;
    callbacks->onDestroy = onDestroy;
    callbacks->onWindowFocusChanged = onWindowFocusChanged;
    callbacks->onNativeWindowCreated = onNativeWindowCreated;
    callbacks->onNativeWindowResized = onNativeWindowResized;
    callbacks->onNativeWindowRedrawNeeded = onNativeWindowRedrawNeeded;
    callbacks->onNativeWindowDestroyed = onNativeWindowDestroyed;
    callbacks->onConfigurationChanged = onConfigurationChanged;
    callbacks->onTrimMemory = onTrimMemory;
    callbacks->onTouchEvent = onTouchEvent;
    callbacks->onKeyDown = onKeyDown;
    callbacks->onKeyUp = onKeyUp;
    callbacks->onTextInputEvent = onTextInputEvent;
    callbacks->onWindowInsetsChanged = onWindowInsetsChanged;
    callbacks->onContentRectChanged = onContentRectChanged;
    callbacks->onSoftwareKeyboardVisibilityChanged = onSoftwareKeyboardVisibilityChanged;
    callbacks->onEditorAction = onEditorAction;
}

void geode_game_activity_bind_stage(geode_stage* stage) {
    if (gCurrentHost) gCurrentHost->bind(stage);
}

void geode_game_activity_unbind_stage(geode_stage* stage) {
    if (gCurrentHost) gCurrentHost->unbind(stage);
}
