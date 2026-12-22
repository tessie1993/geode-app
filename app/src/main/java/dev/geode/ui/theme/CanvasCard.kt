package dev.geode.ui.theme

import androidx.compose.foundation.background
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Shape

/**
 * A raised block on a screen with no visual behind it: the opaque step above the tinted ground. Over the live
 * visual, use [floatingGlass].
 */
@Composable
fun Modifier.canvasCard(shape: Shape): Modifier = clip(shape).background(MaterialTheme.colorScheme.surfaceContainer)
