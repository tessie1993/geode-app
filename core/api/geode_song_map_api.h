#ifndef GEODE_SONG_MAP_API_H
#define GEODE_SONG_MAP_API_H

#include "api/geode_api.h"

#ifdef __cplusplus
extern "C" {
#endif

/* The songs the Auto Director plans from (viz/director/SongMap): a track is analysed once, ahead of its play, and its
   map kept as one .bin file on the device. The director drives only a song whose map is live here; an export finds the
   same file by the track's own bytes. The platform's decoder reads the track: Android only. */

/* The app's own folder the maps are kept in; made when missing. Before the first job. */
GEODE_API void geode_song_map_directory(const char* path);

/* One track's analysis: the track at fd (owned from here on and closed; offset and length its AssetFileDescriptor's
   span, length < 0: the whole descriptor), about duration_ms long (0: unknown; it only tells the progress). A kept map
   is read instead of analysed again. Null only for no memory. Any one thread; a destroy before the end is the cancel. */
typedef struct geode_song_map_job geode_song_map_job;
GEODE_API geode_song_map_job* geode_song_map_job_create(int fd, int64_t offset, int64_t length, int64_t duration_ms);
GEODE_API void geode_song_map_job_destroy(geode_song_map_job* job);
/* Works for about slice_ms; 1 while there is more to do. */
GEODE_API int geode_song_map_job_run(geode_song_map_job* job, int slice_ms);
GEODE_API float geode_song_map_job_progress(const geode_song_map_job* job);
/* Once run was 0: makes its map the live song's. The sections it has, 0 when the track could not be analysed (the
   live song then has no map). */
GEODE_API int geode_song_map_job_play(const geode_song_map_job* job);

/* The track playing, analysed or not, as the shell opens it (its URI); null or "" for none.
   Another one than the last takes its map and its place with it. */
GEODE_API void geode_song_map_track(const char* uri);
/* No song is live: another track began, and its map is not there yet. */
GEODE_API void geode_song_map_clear(void);
/* Where the player is in the live song, now; renderers run on from it at `speed` while it is playing. */
GEODE_API void geode_song_map_tell(int64_t position_ms, int playing, float speed);

/* The song as the shell draws it, so a player can show its shape and its sections: its length in ms; 200 loudness levels
   over it, 0..255 of its loudest, a space between; then a line a section, "start_ms kind", the kind a GEODE_SECTION_*.
   The live song's; or the kept map's of the track at fd (borrowed; offset and length as a job's), which is only looked
   up, never analysed. "" when there is no map. Valid until this thread's next call of either. */
GEODE_API const char* geode_song_map_shape(void);
GEODE_API const char* geode_song_map_kept_shape(int fd, int64_t offset, int64_t length);

/* A recording's take (output/Take): how it was played, kept in the same folder when it can be rendered again from the
   song's file. For the video at fd (borrowed; offset and length as a job's): the song's URI, where in it the video
   starts and its length in ms, its width, height and frame rate, the style it opens on, and the file the export is given
   (geode_video_export_set_play), each on a line. "" when there is none. Valid until this thread's next call. */
GEODE_API const char* geode_take_find(int fd, int64_t offset, int64_t length);

#ifdef __cplusplus
}
#endif

#endif
