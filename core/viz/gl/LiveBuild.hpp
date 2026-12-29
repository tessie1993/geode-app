#pragma once
#include <GLES3/gl3.h>

#include <cstring>

#include "viz/gl/ProgramStager.hpp"
#include "viz/gl/ScenePrep.hpp"

namespace geode::viz {

// Programs a live scene swaps in while it draws (Morph World's part variants, a user's edited shader, the fluid's
// injection shaders), built across frames by a stager of their own: the scene keeps drawing the programs it has and
// takes the new ones on the frame that finds them whole. With GL_KHR_parallel_shader_compile no frame waits for a
// link; without it a frame does one blocking compile at most (BuildBudget).
//
// ask() starts over for a new source, then turn() runs once per frame until it answers Whole or Stalled. An export
// never comes here: it builds on the frame, so its frames do not depend on the driver's pace. GL thread only.
class LiveBuild {
public:
    enum class Turn { Waiting, Stalled, Whole };

    explicit LiveBuild(ProgramBinaryCache* cache) : stager_(cache) {}

    // A current context: what was building belonged to the old one and is forgotten without GL calls.
    void onContext() {
        const char* extensions = reinterpret_cast<const char*>(glGetString(GL_EXTENSIONS));
        stager_.onContext(extensions != nullptr && std::strstr(extensions, "GL_KHR_parallel_shader_compile") != nullptr);
    }

    // Something new is wanted: drops what was building for the last ask and starts the stall clock.
    void ask(double nowS) {
        stager_.clear();
        askedAtS_ = nowS;
        turnAtS_ = nowS;
    }

    // GL thread with the context that made them: deletes everything held.
    void clear() { stager_.clear(); }

    // `make` builds every program wanted (program::build) and may run twice; `drop` deletes what a make() that still
    // held stand-ins returned. Whole: the last make() holds the real programs, 0 for one the driver refused. Stalled:
    // the driver did not finish in ScenePrep::kStallSeconds, and make() holds nothing. Both leave the stager empty.
    template <class Make, class Drop>
    Turn turn(double nowS, const Make& make, const Drop& drop) {
        // A scene that is held or off the screen takes no turns, and that time says nothing about the driver.
        if (nowS - turnAtS_ > kPausedSeconds) askedAtS_ += nowS - turnAtS_;
        turnAtS_ = nowS;
        if (!stager_.idle()) {
            stager_.step(nowS, BuildBudget::kMinSliceSeconds);
            if (!stager_.idle()) {
                if (nowS - askedAtS_ <= ScenePrep::kStallSeconds) return Turn::Waiting;
                stager_.clear();
                return Turn::Stalled;
            }
        }
        for (int pass = 0; pass < 2; ++pass) {
            bool deferred = false;
            {
                const ProgramStager::Attempt attempt(stager_);
                make();
                deferred = attempt.deferred();
            }
            if (!deferred) {
                stager_.clear();
                return Turn::Whole;
            }
            drop();  // the stager's empty stand-ins
            if (pass == 1) return Turn::Waiting;
            stager_.step(nowS, BuildBudget::kMinSliceSeconds);
            if (!stager_.idle()) return Turn::Waiting;
        }
        return Turn::Waiting;
    }

private:
    // A gap between turns longer than any slow frame.
    static constexpr double kPausedSeconds = 1.0;

    ProgramStager stager_;
    double askedAtS_ = 0.0;
    double turnAtS_ = 0.0;
};

}  // namespace geode::viz
