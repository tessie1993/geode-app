package dev.geode.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.data.SongPlan
import dev.geode.geodeContainer

/** What the Auto Director is doing right now, as the Player's tile and Auto & screen settings both say it. */
internal sealed interface DirectorStatus {
    /** Switched off: nothing to say. */
    data object Off : DirectorStatus

    /** On, but the sound is the mic, another app or nothing: it directs only the songs played here. */
    data object NeedsSong : DirectorStatus

    /** On, and a free user's first minute of this song is over. */
    data object FreeMinuteOver : DirectorStatus

    /** The song is being heard ahead; [percent] 0 while its length is not known. */
    data class Learning(
        val percent: Int,
    ) : DirectorStatus

    /** The song is analysed: [playing], it directs; paused, it waits. */
    data class Ready(
        val sections: Int,
        val playing: Boolean,
    ) : DirectorStatus

    /** The song cannot be read ahead, so the user's own look stays. */
    data object NoAnalysis : DirectorStatus
}

/** False while the switch is on and changes nothing: the Player draws it dimmed then. Off is a choice, not a fault. */
internal val DirectorStatus.canAct: Boolean
    get() =
        when (this) {
            DirectorStatus.NeedsSong, DirectorStatus.FreeMinuteOver, DirectorStatus.NoAnalysis -> false
            DirectorStatus.Off, is DirectorStatus.Learning, is DirectorStatus.Ready -> true
        }

/**
 * The status from what is known: the switch ([on]), whether the sound is a song of the app's own ([ownSong]), whether
 * it plays, a free user's spent minute, and the song's [plan]. The plan is asked last because it stays the last
 * song's while the mic or another app is heard. It only describes: what the director does is native.
 */
internal fun directorStatus(
    on: Boolean,
    ownSong: Boolean,
    playing: Boolean,
    freeMinuteOver: Boolean,
    plan: SongPlan,
): DirectorStatus =
    when {
        !on -> DirectorStatus.Off
        !ownSong -> DirectorStatus.NeedsSong
        freeMinuteOver -> DirectorStatus.FreeMinuteOver
        else ->
            when (plan) {
                SongPlan.None -> DirectorStatus.NeedsSong
                is SongPlan.Analysing -> DirectorStatus.Learning((plan.progress * PERCENT).toInt())
                is SongPlan.Ready -> DirectorStatus.Ready(plan.sections, playing)
                SongPlan.Unavailable -> DirectorStatus.NoAnalysis
            }
    }

/** The live [DirectorStatus]. A State, so only what reads it recomposes as the percent climbs. */
@Composable
internal fun rememberDirectorStatus(viewModel: PlayerViewModel): State<DirectorStatus> {
    val container = LocalContext.current.geodeContainer
    val on = container.autoDirector.enabled.collectAsStateWithLifecycle()
    val minuteOver = container.autoDirector.freeMinuteOver.collectAsStateWithLifecycle()
    val plan = container.songAnalyser.plan.collectAsStateWithLifecycle()
    val player = viewModel.uiState.collectAsStateWithLifecycle()
    val mic = viewModel.micState.collectAsStateWithLifecycle()
    val external = viewModel.externalAudio.collectAsStateWithLifecycle()
    return remember(viewModel) {
        derivedStateOf {
            val playing = player.value.isPlaying
            // The mic opens over a paused song, and is then what the visual hears.
            val micOnly = mic.value.active && !playing
            directorStatus(
                on = on.value,
                ownSong = player.value.hasMedia && !external.value.active && !micOnly,
                playing = playing,
                freeMinuteOver = minuteOver.value,
                plan = plan.value,
            )
        }
    }
}

/** The status in the few words that fit under the Player's tile; empty while the director is off. */
@Composable
internal fun directorStatusShort(status: DirectorStatus): String =
    when (status) {
        DirectorStatus.Off -> ""
        DirectorStatus.NeedsSong -> stringResource(R.string.director_needs_song)
        DirectorStatus.FreeMinuteOver -> stringResource(R.string.director_free_minute_over)
        is DirectorStatus.Learning -> learning(status)
        is DirectorStatus.Ready ->
            stringResource(if (status.playing) R.string.director_directing else R.string.director_ready)
        DirectorStatus.NoAnalysis -> stringResource(R.string.director_no_analysis)
    }

/** The same status as a line of settings, with room to say why; empty while the director is off. */
@Composable
internal fun directorStatusFull(status: DirectorStatus): String =
    when (status) {
        DirectorStatus.Off -> ""
        DirectorStatus.NeedsSong -> stringResource(R.string.visuals_qs_song_none)
        DirectorStatus.FreeMinuteOver -> stringResource(R.string.visuals_qs_free_minute_over)
        is DirectorStatus.Learning -> learning(status)
        is DirectorStatus.Ready ->
            pluralStringResource(R.plurals.visuals_qs_song_ready, status.sections, status.sections)
        DirectorStatus.NoAnalysis -> stringResource(R.string.visuals_qs_song_unavailable)
    }

@Composable
private fun learning(status: DirectorStatus.Learning): String =
    if (status.percent > 0) {
        stringResource(R.string.director_learning_percent, status.percent)
    } else {
        stringResource(R.string.director_learning)
    }

private const val PERCENT = 100f
