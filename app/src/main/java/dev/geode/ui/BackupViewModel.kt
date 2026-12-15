package dev.geode.ui

import android.net.Uri
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import dev.geode.RingLog
import dev.geode.data.backup.BackupException
import dev.geode.data.backup.BackupPreview
import dev.geode.data.backup.BackupProblem
import dev.geode.data.backup.BackupRepository
import dev.geode.data.backup.BackupSection
import kotlinx.coroutines.Job
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import javax.inject.Inject

/** Settings › Backup, one value at a time: the screen draws whichever this is. */
sealed interface BackupUiState {
    data object Idle : BackupUiState

    data object Working : BackupUiState

    /** The chosen file is being read from its provider, which may never answer: the one step the user can call off. */
    data object Reading : BackupUiState

    data object Exported : BackupUiState

    /** A backup passed every check and sits in staging; the user picks what to restore. */
    data class Choosing(
        val preview: BackupPreview,
        val selected: Set<BackupSection>,
    ) : BackupUiState

    /** Data is on disk but the running app still holds the old copy in memory. */
    data object Restored : BackupUiState

    data class Failed(
        val problem: BackupProblem,
    ) : BackupUiState

    val isBusy: Boolean get() = this == Working || this == Reading
}

@HiltViewModel
class BackupViewModel
    @Inject
    constructor(
        private val repository: BackupRepository,
    ) : ViewModel() {
        private val state = MutableStateFlow<BackupUiState>(BackupUiState.Idle)
        val uiState: StateFlow<BackupUiState> = state.asStateFlow()

        fun export(destination: Uri) =
            launchStep {
                repository.export(destination)
                BackupUiState.Exported
            }

        private var reading: Job? = null

        fun inspect(source: Uri) {
            reading =
                launchStep(BackupUiState.Reading) {
                    val preview = repository.inspect(source)
                    BackupUiState.Choosing(preview, preview.sections)
                }
        }

        /** Calls off the read of the chosen file; the repository closes it and drops what it staged. */
        fun cancelInspect() {
            if (state.value != BackupUiState.Reading) return
            reading?.cancel()
            state.value = BackupUiState.Idle
            viewModelScope.launch { repository.discard() }
        }

        fun toggle(section: BackupSection) {
            val choosing = state.value as? BackupUiState.Choosing ?: return
            val selected = if (section in choosing.selected) choosing.selected - section else choosing.selected + section
            state.value = choosing.copy(selected = selected)
        }

        fun restore() {
            val choosing = state.value as? BackupUiState.Choosing ?: return
            if (choosing.selected.isEmpty()) return
            launchStep {
                repository.restore(choosing.selected)
                BackupUiState.Restored
            }
        }

        fun cancelRestore() {
            if (state.value !is BackupUiState.Choosing) return
            state.value = BackupUiState.Idle
            viewModelScope.launch { repository.discard() }
        }

        /** Clears a finished export or a failure message. */
        fun dismiss() {
            val current = state.value
            if (current is BackupUiState.Exported || current is BackupUiState.Failed) state.value = BackupUiState.Idle
        }

        private fun launchStep(
            busy: BackupUiState = BackupUiState.Working,
            block: suspend () -> BackupUiState,
        ): Job? {
            if (state.value.isBusy || state.value == BackupUiState.Restored) return null
            state.value = busy
            return viewModelScope.launch {
                val next =
                    try {
                        block()
                    } catch (e: BackupException) {
                        RingLog.note("Backup", "${e.problem}: ${e.message}")
                        // Some sections are already on disk while the stores keep the old copy: restart.
                        if (e.wroteSomething) BackupUiState.Restored else BackupUiState.Failed(e.problem)
                    }
                // A step that was called off has already left its state; its late answer is not shown.
                ensureActive()
                state.value = next
            }
        }
    }
