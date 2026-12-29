#ifndef GEODE_STYLE_KNOBS_API_H
#define GEODE_STYLE_KNOBS_API_H

#include "api/geode_api.h"

#ifdef __cplusplus
extern "C" {
#endif

/* The eight knobs of every style (core/viz/knobs) for the shell that draws and saves them. The saved text, every style's
   turned knobs at once, is the shell's to keep; a renderer gets it with its look (geode_viz_look.knobs), and nothing else
   holds a value. Text out is valid until the calling thread's next call of the same function. The first call that needs a
   graph reads all of them from the assets, once a process. Any thread. */

/* The style's eight in screen order, a line each of tab-separated id, name, caption, "sound" or "look", min, max and
   rest (viz/knobs/StyleKnobs Knob). "" for a style without knobs. */
GEODE_API const char* geode_style_knobs(AAssetManager* assets, const char* scene_id);
/* Where `saved` has the style's knobs, in the same order; returns how many were written: 8, or 0 for a style without knobs
   or no room for them. */
GEODE_API int         geode_style_knobs_values(AAssetManager* assets, const char* saved, const char* scene_id, float* out, int capacity);
/* `saved` with one knob of the style at `value`, held to its range; at its rest it is left out. `saved` as it was for an
   unknown style or knob, or a value that is no number. "" when every knob of every style rests. */
GEODE_API const char* geode_style_knobs_turn(AAssetManager* assets, const char* saved, const char* scene_id, const char* knob_id,
                                             float value);
/* `saved` with every knob of the style at rest. */
GEODE_API const char* geode_style_knobs_reset(const char* saved, const char* scene_id);

#ifdef __cplusplus
}
#endif

#endif
