package dev.geode.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.geodeContainer
import kotlinx.coroutines.delay

/**
 * Says how a recording ended, on whatever screen the user is by then: saved, with the way to it ([onOpenMyVideos]),
 * stopped by a limit, too short or failed. In the shell and not in Looks, because the Player records too, and a
 * recording also ends by itself. A note that comes while the app is away waits for it to be back.
 *
 * Its start is seen in the button that started it, so only a screen reader is told, once per recording.
 */
@Composable
internal fun RecordNotes(onOpenMyVideos: () -> Unit) {
    val studio: StudioViewModel = geodeViewModel()
    val record by studio.recordState.collectAsStateWithLifecycle()
    val notes = LocalContext.current.geodeContainer.notes
    val open = stringResource(R.string.action_open)
    val openNow by rememberUpdatedState(onOpenMyVideos)
    LaunchedEffect(record.note) {
        val note = record.note ?: return@LaunchedEffect
        notes.show(if (note.saved) AppNote(note.text, open) { openNow() } else AppNote(note.text))
        studio.recordNoteSaid(note)
    }
    RecordStartSaid(record.since)
}

/** Nothing to see: a polite live region that is there for a moment after a recording starts. */
@Composable
private fun RecordStartSaid(since: Long?) {
    // Saved, so turning the screen while it records does not say it again.
    var said by rememberSaveable { mutableStateOf<Long?>(null) }
    LaunchedEffect(since) {
        if (since == null || since == said) return@LaunchedEffect
        delay(START_SAID_MS)
        said = since
    }
    if (since == null || since == said) return
    val started = stringResource(R.string.record_started)
    Box(
        Modifier.size(1.dp).semantics {
            liveRegion = LiveRegionMode.Polite
            contentDescription = started
        },
    )
}

/** How long a recording begun at [since] has run on the clock [now], stepping with its own seconds; 0 while none runs. */
@Composable
internal fun rememberRecordedMs(
    since: Long?,
    now: () -> Long,
): State<Long> =
    produceState(since?.let { now() - it } ?: 0L, since) {
        if (since == null) value = 0L
        while (since != null) {
            value = now() - since
            delay(SECOND_MS - value % SECOND_MS)
        }
    }

private const val START_SAID_MS = 2_000L
private const val SECOND_MS = 1_000L
