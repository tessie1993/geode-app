#pragma once
#include <memory>

#include "output/Recorder.hpp"

// The recorder behind its C handle. Shared, because two owners outlive each other in either order: the
// shell's handle (and the record session's encoder thread) and the stage renderer that tees into it (geode_viz_record_start).
namespace geode::output::take {
class Log;
}

struct geode_recorder {
    std::shared_ptr<geode::output::record::Recorder> recorder;
    // How it is played, for rendering it again (output/Take); only a record session's recorder has one.
    std::shared_ptr<geode::output::take::Log> take;
};
