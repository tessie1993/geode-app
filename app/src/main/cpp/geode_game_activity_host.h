#pragma once

#include "api/geode_stage_api.h"

#ifdef __cplusplus
extern "C" {
#endif

// The direct GameActivity host is per Activity generation; the retained live Stage is process-wide. These calls
// bridge their independent creation order. The host replays a window/redraw that arrived before the Stage existed.
// Main thread only; a Stage that is not the current host's stage is ignored.
void geode_game_activity_bind_stage(geode_stage* stage);
void geode_game_activity_unbind_stage(geode_stage* stage);

#ifdef __cplusplus
}
#endif
