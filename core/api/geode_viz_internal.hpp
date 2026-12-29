#pragma once
#include <cstdint>
#include <memory>
#include <vector>

#include "api/geode_api.h"
#include "output/Take.hpp"
#include "viz/director/SongMap.hpp"

// Defined in core/api/geode_viz_api.cpp, called from core/api/geode_stage_api.cpp; not part of the C ABI. Both files
// include this header, so a signature that drifts on one side is a compile error, not a link failure.
// geode_viz_frame for the presentation time the stage's pacer gave the frame (0: none), and the still
// geode_viz_still_request asked for, its buffer handed over instead of copied (false: none ready).
namespace geode::api {
int vizFrameAt(geode_viz* v, const geode_pcm_ring* ring, float pacedFps, float capFps, int64_t presentNs, bool mayRepeat = false);
// A memory trim to every live stage, for the ones that draw no frame to read the process signal.
void trimStages();
// The next live frame steps by 0 (Renderer::restartClock). GL thread. Not part of the C ABI.
void vizRestartClock(geode_viz* v);
bool takeVizStill(geode_viz* v, int& width, int& height, std::vector<uint8_t>& rgba);
// An export's pinned play (signal::SettingsLatch), after geode_viz_pin_engine_settings: whether its director is on, the
// song that plans from with the place the export starts at, and another play's seed than the live one.
bool vizPinnedDirector(const geode_viz* v);
void vizPinSong(geode_viz* v, viz::songmap::MapPtr map, int64_t startMs);
void vizPinSeed(geode_viz* v, uint64_t seed);
// Whether its director is on, whatever the switch says now.
void vizPinDirector(geode_viz* v, bool on);
// A recorded look on that export (output/Take), `changed` naming what differs from the one before. Render thread.
void vizPerform(geode_viz* v, const output::take::State& state, uint32_t changed);
// The background picture as RGBA8 bytes an export shares with its renderer (Renderer::shareUnderlay); null clears.
void vizShareUnderlay(geode_viz* v, std::shared_ptr<const std::vector<uint8_t>> rgba, int width, int height, int blend, float amount);
}  // namespace geode::api
