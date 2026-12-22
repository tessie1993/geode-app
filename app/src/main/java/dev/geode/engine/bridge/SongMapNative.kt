package dev.geode.engine.bridge

/** The songs the Auto Director plans from (`core/api/geode_song_map_api.h`, core/viz/director/SongMap). */
object SongMapNative {
    init {
        GeodeNative.ensureLoaded()
    }

    /** The app's own folder the maps are kept in, one .bin a track; made when missing. Before the first job. */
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

    /** No song is live: another track began, and its map is not there yet. */
    external fun songMapClear()

    /** Where the player is in the live song, now; renderers run on from it at [speed] while [playing]. */
    external fun songMapTell(
        positionMs: Long,
        playing: Boolean,
        speed: Float,
    )
}
