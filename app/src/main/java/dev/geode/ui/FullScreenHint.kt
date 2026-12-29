package dev.geode.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalAccessibilityManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.data.AppState
import dev.geode.geodeContainer
import dev.geode.model.GestureTip
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LocalGeodeMotion
import dev.geode.ui.theme.LocalTelevision
import dev.geode.ui.tour.fits
import kotlinx.coroutines.delay

/** The first times only, and never for someone who switched the app's tips off. */
internal fun AppState.offersControlsHint(): Boolean = controlsHints < CONTROLS_HINTS && !tourProgress.off

/**
 * "Tap for controls, swipe for another style", for a moment after the full-screen controls faded by themselves: nothing
 * on the screen says how they come back, and no button steps the style. The swipe is left out once the user gave it
 * another action. Not on a TV, whose remote wakes them with any key, and not after the user sent them away with a tap.
 * It takes no touch, so the tap it asks for lands on the visual under it. A recording never carries it: a video is made
 * of the stage's own frames, and this lies over them in the window.
 */
@Composable
internal fun FullScreenHint(chrome: ShellChromeState) {
    if (LocalTelevision.current) return
    val settings: SettingsViewModel = geodeViewModel()
    val behaviour by LocalContext.current.geodeContainer.behaviour.value
        .collectAsStateWithLifecycle()
    val swipes = GestureTip.SWIPE_STYLES.fits(behaviour)
    val a11y = LocalAccessibilityManager.current
    var shown by remember { mutableStateOf(false) }
    LaunchedEffect(chrome.faded) {
        shown = chrome.faded && settings.appState.value.offersControlsHint()
        if (!shown) return@LaunchedEffect
        settings.updateAppState { it.copy(controlsHints = it.controlsHints + 1) }
        delay(a11y?.calculateRecommendedTimeoutMillis(HINT_MS, containsText = true) ?: HINT_MS)
        shown = false
    }
    val fade = LocalGeodeMotion.current.defaultEffectsSpec<Float>()
    Box(
        Modifier
            .fillMaxSize()
            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom + WindowInsetsSides.Horizontal))
            .padding(GeodeSpacing.L),
        contentAlignment = Alignment.BottomCenter,
    ) {
        AnimatedVisibility(shown, enter = fadeIn(fade), exit = fadeOut(fade)) {
            Text(
                stringResource(if (swipes) R.string.full_screen_hint_swipe else R.string.full_screen_hint),
                Modifier
                    .background(OverVisualPill, CircleShape)
                    .padding(horizontal = GeodeSpacing.L, vertical = 10.dp)
                    .semantics { liveRegion = LiveRegionMode.Polite },
                style = MaterialTheme.typography.titleSmall,
                color = Color.White,
                textAlign = TextAlign.Center,
            )
        }
    }
}

private const val CONTROLS_HINTS = 3
private const val HINT_MS = 4_000L
