package dev.geode.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Snackbar
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleStartEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.ui.theme.GeodeSpacing
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** One line the app says after something was done, with at most one [action] ("Undo", "Open"). */
internal class AppNote(
    val text: String,
    val action: String? = null,
    val onAction: () -> Unit = {},
)

/**
 * What the app has to say after an action, wherever the user has gone since: a recording that was saved, a
 * look that can be taken back. One per process (`GeodeContainer.notes`), shown by the shell ([AppNotesHost]).
 * The newest wins: a second note replaces the first, so nobody waits through a queue of old news. Any thread.
 */
internal class AppNotes {
    private val _note = MutableStateFlow<AppNote?>(null)
    val note: StateFlow<AppNote?> = _note

    /** Whether a note shown now is seen now: false in the background and in a PiP window, where it waits. */
    @Volatile
    var onScreen: Boolean = false
        internal set

    fun show(note: AppNote) {
        _note.value = note
    }

    fun show(text: String) = show(AppNote(text))

    /** [note] had its time or its action; a newer one stays. */
    fun shown(note: AppNote) {
        _note.compareAndSet(note, null)
    }
}

/**
 * Draws [notes] along the bottom of the screen it is in, above the mini player; at the [top], under the corner
 * buttons, in full screen, whose controls are along the bottom.
 */
@Composable
internal fun AppNotesHost(
    notes: AppNotes,
    top: Boolean = false,
) {
    LifecycleStartEffect(notes) {
        notes.onScreen = true
        onStopOrDispose { notes.onScreen = false }
    }
    val note by notes.note.collectAsStateWithLifecycle()
    val host = remember { SnackbarHostState() }
    LaunchedEffect(note) {
        val now = note ?: return@LaunchedEffect
        val result =
            host.showSnackbar(
                now.text,
                actionLabel = now.action,
                // An action needs reading and reaching; the platform's accessibility timeout stretches both.
                duration = if (now.action == null) SnackbarDuration.Short else SnackbarDuration.Long,
            )
        notes.shown(now)
        if (result == SnackbarResult.ActionPerformed) now.onAction()
    }
    val edge = if (top) WindowInsetsSides.Top else WindowInsetsSides.Bottom
    Box(
        Modifier
            .fillMaxSize()
            .windowInsetsPadding(WindowInsets.safeDrawing.only(edge + WindowInsetsSides.Horizontal))
            .padding(top = if (top) GeodeSpacing.TouchTarget + GeodeSpacing.L else 0.dp),
        contentAlignment = if (top) Alignment.TopCenter else Alignment.BottomCenter,
    ) {
        SnackbarHost(host) { data ->
            Snackbar(
                data,
                Modifier.padding(horizontal = GeodeSpacing.S),
                shape = MaterialTheme.shapes.small,
                containerColor = MaterialTheme.colorScheme.surfaceContainerHighest,
                contentColor = MaterialTheme.colorScheme.onSurface,
                actionColor = MaterialTheme.colorScheme.primary,
            )
        }
    }
}
