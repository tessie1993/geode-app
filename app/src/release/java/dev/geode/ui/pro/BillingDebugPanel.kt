package dev.geode.ui.pro

import androidx.compose.runtime.Composable

/** The Play build has no fake billing, so no debug panel. */
@Composable
internal fun BillingDebugPanel() = Unit
