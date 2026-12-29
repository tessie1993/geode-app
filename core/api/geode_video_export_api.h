#ifndef GEODE_VIDEO_EXPORT_API_H
#define GEODE_VIDEO_EXPORT_API_H

#include "api/geode_api.h"
#include "api/geode_export_audio_api.h"

#ifdef __cplusplus
extern "C" {
#endif

/* One video export (core/output/VideoExport): the bit rate, the encoder it settles on, every frame's draw, time
   and timestamp, the drain into the MP4, the transcoded audio interleaved by timestamp, the progress, and what a
   cancel or a failure leaves. The shell fills the job in with the set calls, runs it on a worker thread and polls
   it from another; native never calls back. The file's row, its name and its fate are the shell's.

   Threads: the set calls and run on one thread (run holds the GL context it makes). cancel, progress, state and
   the two lyric calls from any thread, during the run too. Everything else after run has returned. destroy once no call is in
   flight. NULL when out of memory; every call takes NULL. */
typedef struct geode_video_export geode_video_export;
GEODE_API geode_video_export* geode_video_export_create(void);
GEODE_API void                geode_video_export_destroy(geode_video_export*);

/* The file to write (borrowed: open for reading and writing until run returns; the muxer takes its own
   duplicate), the frame, the bit rate and frame rate asked for, and the app's cache directory. */
GEODE_API void geode_video_export_set_output(geode_video_export*, int output_fd, const char* cache_dir, int width,
                                             int height, int bit_rate, int fps);
/* A codec to try, in the order added (three at most): its MIME type and the top frame rate the device lists for it
   at this size (<= 0: it did not say). */
GEODE_API void geode_video_export_add_codec(geode_video_export*, const char* mime, int top_fps);
/* The track the renderer hears: its descriptor, owned from here on (closed by destroy), the span its
   AssetFileDescriptor declares (length < 0: none, the whole descriptor) and where the range starts in it. */
GEODE_API void geode_video_export_set_track(geode_video_export*, int fd, int64_t offset, int64_t length,
                                            int64_t range_start_ms);
/* The renderer's inputs, as geode_viz_create and geode_export_job_begin take them. The asset manager must outlive
   the run. */
GEODE_API void geode_video_export_set_scene(geode_video_export*, AAssetManager* assets,
                                            const char* scene_id, int entitled);
/* The pinned look, copied, as geode_viz_set_look takes it; its scene_id is ignored (set_scene's is drawn). */
GEODE_API void geode_video_export_set_look(geode_video_export*, const geode_viz_look* look);
/* pixels NULL, or fewer than width * height of them (count): no image. */
GEODE_API void geode_video_export_set_underlay(geode_video_export*, const uint32_t* pixels, int count, int width,
                                               int height, int blend, float amount);
/* The wordmark's tile (tile_w * tile_h * 4 bytes, as geode_export_watermark_create takes it) and where it goes;
   placement 0 or rgba NULL: these frames carry none. */
GEODE_API void geode_video_export_set_mark(geode_video_export*, const uint8_t* rgba, int tile_w, int tile_h,
                                           int placement, int corner);
/* The song's timed lyrics over the frames, under the wordmark: every line's time in the song, ascending, and where
   the video starts in it. Unset, or count 0: none. The shell draws the lines while run runs, on a worker of its own:
   next_lyric waits until one is wanted and names it (-1: no more, the render ended or was cancelled), put_lyric hands
   over its tile (tile_w * tile_h * 4 bytes, copied; rgba NULL: a line with nothing to see). A few lines ahead of the
   picture at most; the render waits for a line that is not there yet, so keep answering until -1. */
GEODE_API void geode_video_export_set_lyrics(geode_video_export*, const long long* times_ms, int count,
                                             int64_t start_ms);
GEODE_API int  geode_video_export_next_lyric(geode_video_export*);
GEODE_API void geode_video_export_put_lyric(geode_video_export*, int line, const uint8_t* rgba, int tile_w, int tile_h);
/* Which play of the song is rendered; neither set, the live one as it is. take_path (null or "": none): a recording's
   take (geode_take_find), whose look, changes and seed then stand in for the look and the seed set here. new_seed: a play
   nobody has seen, another one each time. 0 when the take cannot be read. */
GEODE_API int  geode_video_export_set_play(geode_video_export*, const char* take_path, int new_seed);

/* The audio track, already encoded: the finished transcode `job` (geode_export_audio_api.h, state done), whose
   samples and format are read out here, and the scratch file its samples sit in (opened here, closed by destroy).
   The job may be destroyed once this returns. 0 when the job is not done or the file cannot be opened. */
GEODE_API int  geode_video_export_set_audio(geode_video_export*, const geode_aac_job* job, const char* scratch_path);

/* Renders the whole file; returns when it is rendered, cancelled or failed. A job runs once. */
GEODE_API void  geode_video_export_run(geode_video_export*);
GEODE_API void  geode_video_export_cancel(geode_video_export*);
/* 0..1 across the render, the audio's transcode before it included (where it ended, before run). */
GEODE_API float geode_video_export_progress(geode_video_export*);
/* The bar while the shell transcodes the audio, `done` 0..1 of that step. Pure. */
GEODE_API float geode_video_export_lead_in(float done);

#define GEODE_VIDEO_EXPORT_IDLE      0
#define GEODE_VIDEO_EXPORT_RUNNING   1
#define GEODE_VIDEO_EXPORT_RENDERED  2
#define GEODE_VIDEO_EXPORT_CANCELLED 3
#define GEODE_VIDEO_EXPORT_FAILED    4
GEODE_API int geode_video_export_state(geode_video_export*);

/* Why a failed job failed; detail is the text the reason is shown with ("" when it has none). */
#define GEODE_VIDEO_FAILURE_NONE             0
#define GEODE_VIDEO_FAILURE_ENCODER_REJECTED 1 /* no codec took the frame at any rate */
#define GEODE_VIDEO_FAILURE_NO_OUTPUT        2 /* the encoder never announced its format */
#define GEODE_VIDEO_FAILURE_STALLED          3 /* the encoder never reached its end of stream */
#define GEODE_VIDEO_FAILURE_ENCODER_FAILED   4 /* the encoder refused its surface, its start or its end of input */
#define GEODE_VIDEO_FAILURE_EMPTY_BUFFER     5 /* the encoder handed out a sample with no buffer */
#define GEODE_VIDEO_FAILURE_STOPPED          6 /* anything else; detail is the message, or "" */
GEODE_API int         geode_video_export_failure(geode_video_export*);
GEODE_API const char* geode_video_export_detail(geode_video_export*);

#ifdef __cplusplus
}
#endif

#endif
