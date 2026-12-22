package dev.geode.engine.bridge

/** The songs the Auto Director plans from (`core/api/geode_song_map_api.h`, core/viz/director/SongMap). */
object SongMapNative {
    init {
        GeodeNative.ensureLoaded()
    }

    /** The app's own folder the maps and the takes are kept in, a .bin each; made when missing. Before the first job. */
    external fun songMapDirectory(path: String)

    /**
     * One track's analysis: [fd] is owned natively from here on; [offset] and [length] are its AssetFileDescriptor's
     * span ([length] < 0: the whole descriptor), [durationMs] only tells the progress (0: unknown). 0 for no memory.
     * One thread at a time; [songMapJobDestroy] before the end is the cancel.
     */
    external fun songMapJobCreate(
        fd: Int,
        offset: Long,
        length: Long,
        durationMs: Long,
    ): Long

    external fun songMapJobDestroy(job: Long)

    /** Works for about [sliceMs]; true while there is more to do. A kept map is read at once. */
    external fun songMapJobRun(
        job: Long,
        sliceMs: Int,
    ): Boolean

    external fun songMapJobProgress(job: Long): Float

    /** The finished job's map becomes the live song's; its sections, 0 when the track could not be analysed. */
    external fun songMapJobPlay(job: Long): Int

    /** The track playing, analysed or not, by the URI the app opens it with; "" for none. */
    external fun songMapTrack(uri: String)

    /**
     * The take of the recorded video at [fd] (borrowed; [offset] and [length] its descriptor's span): how it was played,
     * when it can be rendered again from the song's file (core/output/Take). A line each: the song's URI, where in it the
     * video starts and its length in ms, width, height, frame rate, the style it opens on and the file
     * [VideoExportNative.videoExportSetPlay] takes. "" when there is none.
     */
    external fun takeFind(
        fd: Int,
        offset: Long,
        length: Long,
    ): String?

    /**
     * The live song as it is drawn: its length in ms, then its 200 loudness levels (0..255), then a line a section, its
     * start in ms and its `GEODE_SECTION_*`. "" when it has no map. `SongShape` reads it.
     */
    external fun songMapShape(): String?

    /** The same of the track at [fd] (borrowed; [offset] and [length] its descriptor's span) if its map is kept; never analyses. */
    external fun songMapKeptShape(
        fd: Int,
        offset: Long,
        length: Long,
    ): String?

    /** No song is live: another track began, and its map is not there yet. */
    external fun songMapClear()

    /** Where the player is in the live song, now; renderers run on from it at [speed] while [playing]. */
    external fun songMapTell(
        positionMs: Long,
        playing: Boolean,
        speed: Float,
    )
}
