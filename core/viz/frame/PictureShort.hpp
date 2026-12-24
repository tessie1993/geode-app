#pragma once
#include <atomic>

namespace geode::viz::frame {

// The live picture's short side while Sharper upscaling scales it to a larger window (ResolutionState::pictureShort),
// 0 while the picture is the window's own size. Written by the shell's geode_perf_* events, read by the live renderer
// once a frame; an export never reads it.
inline std::atomic<int>& pictureShortSetting() {
    static std::atomic<int> side{0};
    return side;
}
inline void setPictureShort(int side) { pictureShortSetting().store(side, std::memory_order_relaxed); }
inline int pictureShort() { return pictureShortSetting().load(std::memory_order_relaxed); }

}  // namespace geode::viz::frame
