#pragma once

#include <pthread.h>

namespace geode::util {

// The names a tombstone shows for the threads that draw styles: ExitReasons (Kotlin) blames a style only for a
// driver crash on one of these. The stage's thread names itself "GeodeStage" (stage/android/StageThread).
inline constexpr char kCastThreadName[] = "GeodeCast";
inline constexpr char kExportThreadName[] = "GeodeExport";
// Compiles the styles' shaders (viz/gl/CompileHelper): a driver crash there is a style's doing too.
inline constexpr char kShaderThreadName[] = "GeodeShaders";

// Names the calling thread for this scope (an export runs on a pool thread the app owns) and gives it its name back.
class ScopedThreadName {
public:
    explicit ScopedThreadName(const char* name) {
        restore_ = pthread_getname_np(pthread_self(), old_, sizeof old_) == 0;
        pthread_setname_np(pthread_self(), name);
    }
    ~ScopedThreadName() {
        if (restore_) pthread_setname_np(pthread_self(), old_);
    }
    ScopedThreadName(const ScopedThreadName&) = delete;
    ScopedThreadName& operator=(const ScopedThreadName&) = delete;

private:
    char old_[16] = {};
    bool restore_ = false;
};

}  // namespace geode::util
