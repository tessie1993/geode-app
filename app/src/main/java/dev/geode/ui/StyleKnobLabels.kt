package dev.geode.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.res.stringResource
import dev.geode.R
import dev.geode.engine.bridge.CustomizeNative

/** The six style knobs' target names, in knob order. */
private val KNOB_TARGETS = listOf("knobPulse", "knobTexture", "knobFlow", "knobTone", "knobBuild", "knobSpace")

/** A target's picker label on [sceneId]: a style knob the style names reads by that name, everything else as [general]. */
@Composable
internal fun targetName(
    sceneId: String,
    wire: String,
    general: String,
): String {
    val knob = KNOB_TARGETS.indexOf(wire)
    if (knob < 0) return general
    val own = remember(sceneId, knob) { CustomizeNative.styleKnobLabel(sceneId, knob) }
    return if (own.isEmpty()) general else stringResource(R.string.modulation_style_knob, own)
}
