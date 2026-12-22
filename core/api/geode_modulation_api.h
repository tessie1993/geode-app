#ifndef GEODE_MODULATION_API_H
#define GEODE_MODULATION_API_H

#include "api/geode_api.h"

#ifdef __cplusplus
extern "C" {
#endif

/* The user's modulation: the modulation matrix (LFOs, envelopes and the rows that route them,
   core/viz/modulation/ModMatrixDocument) and the reaction routes set by hand (ModDocument). The shell holds each as
   the text it saves and nothing else: it reads a value to draw through the *_values calls, makes an edit through the
   *_edit calls and gives a renderer the texts as they are. Every default, range, clamp and "what may this move" is decided here.

   A text out: `out` gets as much as `capacity` holds, NUL-terminated, and the return is the length the whole
   text needs. A value list out: at most `capacity` values, and the return is how many were written.
   Every call but the three geode_viz_set_* is pure: no handle, the same arguments give the same result. */

/* The matrix's sizes. */
#define GEODE_MATRIX_LFOS 6
#define GEODE_MATRIX_ENVS 4
#define GEODE_MATRIX_ROWS 32
#define GEODE_MATRIX_SHAPE_POINTS 33

/* An LFO's fields, in geode_mod_matrix_lfo_values' order and as the field of GEODE_MATRIX_EDIT_LFO_SET. Enums travel
   as their ordinal in the catalog; TRIGGER is a react source, -1 none; SHAPE a preset, -1 for a drawn one. */
#define GEODE_MATRIX_LFO_KIND 0
#define GEODE_MATRIX_LFO_MODE 1
#define GEODE_MATRIX_LFO_SYNC 2
#define GEODE_MATRIX_LFO_HZ 3
#define GEODE_MATRIX_LFO_BEATS 4
#define GEODE_MATRIX_LFO_FEEL 5
#define GEODE_MATRIX_LFO_PHASE 6
#define GEODE_MATRIX_LFO_DELAY 7
#define GEODE_MATRIX_LFO_RISE 8
#define GEODE_MATRIX_LFO_SMOOTH 9
#define GEODE_MATRIX_LFO_TRIGGER 10
#define GEODE_MATRIX_LFO_SHAPE 11
#define GEODE_MATRIX_LFO_VALUES 12

/* An envelope's fields, likewise (geode_mod_matrix_env_values, GEODE_MATRIX_EDIT_ENV_SET). TRIGGER and GATE are react
   sources, -1 none. */
#define GEODE_MATRIX_ENV_ATTACK 0
#define GEODE_MATRIX_ENV_HOLD 1
#define GEODE_MATRIX_ENV_DECAY 2
#define GEODE_MATRIX_ENV_SUSTAIN 3
#define GEODE_MATRIX_ENV_RELEASE 4
#define GEODE_MATRIX_ENV_ATTACK_CURVE 5
#define GEODE_MATRIX_ENV_DECAY_CURVE 6
#define GEODE_MATRIX_ENV_RELEASE_CURVE 7
#define GEODE_MATRIX_ENV_TRIGGER 8
#define GEODE_MATRIX_ENV_THRESHOLD 9
#define GEODE_MATRIX_ENV_GATE 10
#define GEODE_MATRIX_ENV_RETRIGGER 11
#define GEODE_MATRIX_ENV_TRACK 12
#define GEODE_MATRIX_ENV_VALUES 13

/* A matrix row's fields (geode_mod_matrix_row_values, GEODE_MATRIX_EDIT_ROUTE_SET). SOURCE and AUX are source codes:
   0 none, 1..6 LFO, 11..14 envelope, 100 + react source a sound. DEST is a target ordinal, 0 none. */
#define GEODE_MATRIX_ROW_ON 0
#define GEODE_MATRIX_ROW_SOURCE 1
#define GEODE_MATRIX_ROW_DEST 2
#define GEODE_MATRIX_ROW_AMOUNT 3
#define GEODE_MATRIX_ROW_BIPOLAR 4
#define GEODE_MATRIX_ROW_CURVE 5
#define GEODE_MATRIX_ROW_KNOB 6
#define GEODE_MATRIX_ROW_AUX 7
#define GEODE_MATRIX_ROW_AUX_INVERT 8
/* The fields, then 1 while the destination moves something on the style asked about. */
#define GEODE_MATRIX_ROW_VALUES 10

/* A matrix edit's `op`. */
#define GEODE_MATRIX_EDIT_LFO_SET 0      /* index = LFO, field = GEODE_MATRIX_LFO_*, value */
#define GEODE_MATRIX_EDIT_ENV_SET 1      /* index = envelope, field = GEODE_MATRIX_ENV_*, value */
#define GEODE_MATRIX_EDIT_ROUTE_ADD 2    /* value = source code, field = destination ordinal (0 none yet) */
#define GEODE_MATRIX_EDIT_ROUTE_REMOVE 3 /* index = row; the rows after it move up */
#define GEODE_MATRIX_EDIT_ROUTE_SET 4    /* index = row, field = GEODE_MATRIX_ROW_*, value */
#define GEODE_MATRIX_EDIT_CLEAR 5        /* the whole matrix back to its defaults */

/* The playheads: GEODE_MATRIX_LFOS phases, then as many values, then GEODE_MATRIX_ENVS envelope values. */
#define GEODE_MATRIX_LIVE_VALUES 16

/* A route's fields, in geode_mod_routes_playing's order and as GEODE_MOD_EDIT_ROUTE_SET's `b`. */
#define GEODE_MOD_ROUTE_ENABLED 0
#define GEODE_MOD_ROUTE_SOURCE 1
#define GEODE_MOD_ROUTE_TARGET 2
#define GEODE_MOD_ROUTE_MODE 3
#define GEODE_MOD_ROUTE_AMOUNT 4
#define GEODE_MOD_ROUTE_CURVE 5
#define GEODE_MOD_ROUTE_ATTACK_SECONDS 6
#define GEODE_MOD_ROUTE_RELEASE_SECONDS 7
/* The fields, then 1 while the target moves something on the style asked about. */
#define GEODE_MOD_ROUTE_VALUES 9

/* geode_mod_reactions_edit's `op`: each acts on what plays and makes that whole list the user's. 3 to 6 are retired
   (the Moments page's recipe and moment edits) and change nothing. */
#define GEODE_MOD_EDIT_ROUTE_SET 0      /* a = route, b = GEODE_MOD_ROUTE_*, value */
#define GEODE_MOD_EDIT_ROUTE_ADD 1      /* one more route, while the matrix has room */
#define GEODE_MOD_EDIT_ROUTE_REMOVE 2   /* a = route */
#define GEODE_MOD_EDIT_CLEAR 7          /* every route back to Auto */

/* geode_mod_targets_offered's `picker`: the route editor. */
#define GEODE_MOD_PICKER_REACTION (-2)

/* What the editors show (core/viz/modulation/ModCatalog): every LFO kind, mode, feel and shape, curve, reaction
   source and mode, target and moment with its saved name and its words, the slider ranges and the slot counts,
   as the line table ModCatalog.hpp documents. Static: the pointer stays valid for the process. */
GEODE_API const char* geode_mod_catalog_text(void);

/* The saved modulation as one matrix text, every field inside its range. `lfos` is a matrix text, or the waves saved
   before the matrix, converted with `adsrs`, the envelopes saved beside them. NULL or unreadable gives the defaults. */
GEODE_API int geode_mod_matrix_read(const char* lfos, const char* adsrs, char* out, int capacity);
/* The user's routes likewise; 0 (and an empty out) for NULL or text that is no route list: Auto. */
GEODE_API int geode_mod_reactions_read(const char* text, char* out, int capacity);

/* Readers over a matrix text. row_values' style decides the last value. shape_values writes x, y, curve triples. */
GEODE_API int geode_mod_matrix_lfo_values(const char* matrix, int lfo, float* out, int capacity);
GEODE_API int geode_mod_matrix_shape_values(const char* matrix, int lfo, float* out, int capacity);
GEODE_API int geode_mod_matrix_env_values(const char* matrix, int env, float* out, int capacity);
GEODE_API int geode_mod_matrix_row_count(const char* matrix);
GEODE_API int geode_mod_matrix_row_values(const char* matrix, int row, const char* style_id, float* out, int capacity);
/* The destinations a matrix row can move on a style, in wire order. */
GEODE_API int geode_mod_matrix_dests(const char* style_id, int* out, int capacity);
/* The matrix with one edit (GEODE_MATRIX_EDIT_*) applied; an edit that names nothing changes nothing. */
GEODE_API int geode_mod_matrix_edit(const char* matrix, int op, int index, int field, float value, char* out, int capacity);
/* The matrix with one LFO's shape drawn: `count` x, y, curve triples. */
GEODE_API int geode_mod_matrix_set_shape(const char* matrix, int lfo, const float* points, int count, char* out, int capacity);
/* The on-screen modulators as the last frame left them, GEODE_MATRIX_LIVE_VALUES. Any thread. */
GEODE_API int geode_mod_matrix_live(float* out, int capacity);

/* The target ordinals a picker lists on a style, in catalog order: a wave slot's start with 0 (nothing), the
   route editor's never hold it. */
GEODE_API int geode_mod_targets_offered(const char* style_id, int picker, int* out, int capacity);
/* The reactions. `reactions` is the user's saved routes, NULL (or text that is no list) while Auto; `mask` the
   hand mask saved beside them (GEODE_HAND_*), which counts as 0 while Auto: routes under a mask without
   GEODE_HAND_UNCLAIMED read as Auto. style_id and seed (the params' reactSeed) deal the style's own routes. */
/* What plays (the user's list, else the style's): GEODE_MOD_ROUTE_VALUES each. */
GEODE_API int geode_mod_routes_playing(const char* style_id, int seed, const char* reactions, unsigned mask, float* out,
                                       int capacity);
/* One edit (GEODE_MOD_EDIT_*). Writes the user's new routes and, into out_mask, the mask to save beside them;
   returns 0 with an empty out and mask 0 when every route is Auto again. An edit that names nothing (an
   unknown or retired op, route or field) hands back what came in. */
GEODE_API int geode_mod_reactions_edit(const char* style_id, int seed, const char* reactions, unsigned mask, int op, int a,
                                       int b, float value, char* out, int capacity, unsigned* out_mask);

/* Randomize for the first three LFOs and their first rows (core/viz/modulation/WaveRandomizer): `lfos`, a matrix
   text, rolled on the look in `params` (the geode_viz_set_params wire). running_only 0 is the editor's button: all
   three switched on and rolled. 1 is a roll of everything: only the steady ones already on, and none when `locked`
   (newline-joined keys) keeps "@waves" or "#EXPERT". Returns 0 with an empty out when nothing changed. */
GEODE_API int geode_mod_waves_randomize(const char* style_id, const char* locked, uint64_t seed, int running_only,
                                        const float* params, const char* lfos, char* out, int capacity);
/* The same with a seed native draws per roll; all 1 is the wave editor's button (running_only 0). The new text,
   or NULL when nothing changed; valid until this thread's next call. */
GEODE_API const char* geode_mod_waves_roll(const char* style_id, const char* locked, int all, const float* params,
                                           const char* lfos);

/* A renderer's modulation, as the saved texts: the matrix in set_lfos with "" for set_adsrs, or the two older texts.
   May come from any thread; latched for the next frame.
   geode_viz_set_reactions takes NULL for Auto. What the matrix plays is resolved natively
   (core/viz/modulation/ReactionResolve) from the scene playing, the params' reactSeed and these routes under the hand
   mask the renderer reads itself (geode_hand_set, or the one an export pinned), and worked out again before
   a render only when one of them changed: the shell sends the routes only when they change, and a new hand
   mask reaches every renderer without the shell. */
GEODE_API void geode_viz_set_lfos(geode_viz*, const char* lfos);
GEODE_API void geode_viz_set_adsrs(geode_viz*, const char* adsrs);
GEODE_API void geode_viz_set_reactions(geode_viz*, const char* reactions);

/* The hand mask to push when the saved routes load. reactions is the saved route text (NULL: none saved);
   has_mask says a mask was saved beside it, saved_mask is that mask. Routes saved before the mask existed
   (has_mask 0) were a whole list of the user's: GEODE_HAND_ALL, as is a saved mask with GEODE_HAND_UNCLAIMED; one
   without it (the retired Moments page's) is 0, and its routes then read as Auto. No routes: 0. Returns -1 when the text is
   saved but is no route list any more (an old or newer version, damaged text): the shell keeps the text aside,
   drops the saved routes and mask, and the mask is 0. */
GEODE_API int geode_mod_hand_load(const char* reactions, int has_mask, int saved_mask);

/* The user's modulation as the app holds it while it runs (core/viz/modulation/ModState), process-wide. The panel sends each
   edit as an event that returns nothing: native applies it with the rules above and keeps the result. The shell
   reads the texts back (geode_mod_state_text) only to draw the editors, to save them and to hand a renderer its
   look. Thread-safe; none touches a renderer's GL or audio state. */

/* What the shell saved: the matrix (or the waves and envelopes from before it, converted), the user's routes as geode_mod_reactions_read wrote
   them (NULL while Auto) and the mask geode_mod_hand_load decided. Pushes the hand mask (geode_hand_set). */
GEODE_API void geode_mod_state_load(const char* lfos, const char* adsrs, const char* reactions, unsigned mask);
/* One matrix edit, and one drawn shape, as geode_mod_matrix_edit and _set_shape over the matrix held. */
GEODE_API void geode_mod_state_matrix_edit(int op, int index, int field, float value);
GEODE_API void geode_mod_state_matrix_shape(int lfo, const float* points, int count);
/* Puts a whole matrix back (a preset's, an undo's), as geode_mod_matrix_read reads it. */
GEODE_API void geode_mod_state_matrix_load(const char* matrix);
/* One reaction edit (GEODE_MOD_EDIT_*), as geode_mod_reactions_edit over the routes held, on style_id and the
   params' reactSeed; then pushes the hand mask. A NULL style changes nothing. */
GEODE_API void geode_mod_state_reactions_edit(const char* style_id, int seed, int op, int a, int b, float value);
/* Randomize for the waves held, as geode_mod_waves_roll with the keep set held. */
GEODE_API void geode_mod_state_waves_roll(const char* style_id, int all, const float* params);
/* Customize's keep set as saved (one key a line): normalised (core/viz/panel/CustomizeMap keepNormalize: every key it
   may not hold dropped, each kept key once, sorted), held and handed to the director (geode_director_keep_set). */
GEODE_API void geode_mod_state_keep_load(const char* document);
/* One Keep tap (keepToggle: the key out when kept, in when not) on the set held; the director gets the new set. */
GEODE_API void geode_mod_state_keep_toggle(const char* key);

/* geode_mod_state_text's `which`. */
#define GEODE_MOD_STATE_LFOS 0      /* the matrix text; "" while nothing was ever set */
#define GEODE_MOD_STATE_ADSRS 1     /* always "": envelopes live in the matrix */
#define GEODE_MOD_STATE_REACTIONS 2 /* "" while Auto */
#define GEODE_MOD_STATE_KEEP 3
/* A text held, as a text out; an unknown `which` is "". */
GEODE_API int geode_mod_state_text(int which, char* out, int capacity);
/* The hand mask to save beside the routes; 0 while Auto. */
GEODE_API unsigned geode_mod_state_hand_mask(void);

#ifdef __cplusplus
}
#endif

#endif
