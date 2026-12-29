package dev.geode.ui

import dev.geode.data.VizUiState
import kotlinx.coroutines.flow.StateFlow

interface VisualizerRepository {
    val viz: StateFlow<VizUiState>
}

internal class SessionVisualizerRepository(
    private val session: PlayerSession,
) : VisualizerRepository {
    override val viz: StateFlow<VizUiState> get() = session.vizState
}
