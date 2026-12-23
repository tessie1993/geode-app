package dev.geode.ui

import android.graphics.Rect
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.LocalRippleConfiguration
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.layout
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.geode.data.CornerStyle
import dev.geode.data.GeneralSettings
import dev.geode.engine.bridge.SoundNative
import dev.geode.stage.StageSurfaceController
import dev.geode.ui.theme.GeodeColors
import dev.geode.ui.theme.GeodeGlass
import dev.geode.ui.theme.LocalAccentSource
import dev.geode.ui.theme.LocalGeodeMotion
import dev.geode.ui.theme.LocalGrain
import dev.geode.ui.theme.LocalReducedMotion
import dev.geode.ui.theme.LocalSkin
import dev.geode.ui.theme.LocalTelevision
import dev.geode.ui.theme.LocalTextScale
import dev.geode.ui.theme.LocalUiSounds
import dev.geode.ui.theme.Skin
import dev.geode.ui.theme.StoneHaptics
import dev.geode.ui.theme.geodeColorScheme
import dev.geode.ui.theme.geodeMotionScheme
import dev.geode.ui.theme.geodeTypography
import dev.geode.ui.theme.isReadableOnCanvas
import dev.geode.ui.theme.rememberGrain
import dev.geode.ui.theme.rememberSystemReducedMotion
import dev.geode.ui.theme.rememberUiSounds
import dev.geode.ui.theme.televisionRipple

/**
 * The theme the user picked ([GeneralSettings.theme], [Skin]) on the Material 3 type scale, with M3 Expressive motion.
 *
 * The `Crystal*` names are kept as the seam every screen already calls through; what they draw
 * is plain Material with the [GeodeColors]/[GeodeGlass] tokens and the theme's surfaces.
 *
 * [accentSource] is the current visual's main colour. Whether it is the accent is [accentSourceFor]'s to say: a theme
 * with a colour of its own keeps that. Null keeps the fallback #9CC7FF. The motion scheme follows the system's "Remove animations" live, or the app's
 * own reduced-motion setting.
 */
@Composable
internal fun CrystalMaterialTheme(
    general: GeneralSettings,
    accentSource: Color? = null,
    content: @Composable () -> Unit,
) {
    val fontColor = general.fontColorArgb?.let { Color(it) }?.takeIf { isReadableOnCanvas(it) }
    val skin = Skin.of(general.theme)
    // ColorScheme has no equals and sits in a static local: a new one recomposes everything under the theme.
    val schemeAccent = accentSourceFor(general, accentSource)
    val scheme =
        remember(skin, general.accentIntensity, fontColor, schemeAccent) {
            geodeColorScheme(
                accentIntensity = general.accentIntensity,
                fontColorOverride = fontColor,
                accentSource = schemeAccent,
                skin = skin,
            )
        }
    // Android's "Remove animations" alone (data/SystemMotion, #336), watched live.
    val reducedMotion = rememberSystemReducedMotion()
    val textScale = general.textScale.coerceIn(GeneralSettings.TEXT_SCALE_MIN, GeneralSettings.TEXT_SCALE_MAX)
    SideEffect { StoneHaptics.enabled = general.haptics }
    CompositionLocalProvider(
        LocalFontColor provides fontColor,
        LocalContentColor provides scheme.onBackground,
        LocalReducedMotion provides reducedMotion,
        LocalGeodeMotion provides geodeMotionScheme(reducedMotion),
        LocalUiSounds provides rememberUiSounds(general.uiSounds),
        LocalTextScale provides textScale,
        LocalAccentSource provides accentSource,
        LocalSkin provides skin,
        LocalGrain provides rememberGrain(skin),
    ) {
        MaterialTheme(
            colorScheme = scheme,
            // Round corners are each theme's own; sharp and pill are the user's, whatever the theme.
            shapes = if (general.cornerStyle == CornerStyle.ROUNDED) skin.shapes else general.cornerStyle.shapes(),
            typography = geodeTypography(textScale, skin.headings),
        ) {
            // A remote's focus, lit in the accent on a TV (televisionRipple); a phone keeps Material's.
            if (LocalTelevision.current) {
                CompositionLocalProvider(LocalRippleConfiguration provides televisionRipple(scheme.primary), content = content)
            } else {
                content()
            }
        }
    }
}

/** A small selection dot: the indicator under the selected tab and nav item. */
@Composable
fun CrystalGem(
    color: Color,
    modifier: Modifier = Modifier,
    size: Dp = 7.dp,
) {
    Box(
        modifier
            .size(size)
            .clip(CircleShape)
            .background(color),
    )
}

@Composable
fun CrystalOverline(
    text: String,
    modifier: Modifier = Modifier,
    color: Color = accentTextColor(),
) {
    Text(
        text.uppercase(),
        modifier,
        style =
            MaterialTheme.typography.labelSmall.copy(
                letterSpacing = 1.2.sp,
                fontWeight = FontWeight.Medium,
            ),
        color = color,
    )
}

/**
 * Layout-only seam for the app's one live [StageSurfaceController]. GameActivity already owns the real
 * SurfaceView; this composable never creates, parents, or removes it. It places the surface behind [bounds], the part
 * of the window that is left open for the visual, and hides it (never destroys it) on a screen with none.
 *
 * The surface keeps the window's size and is centred on [bounds], so a part of the screen shows the middle of the
 * same picture. WHY not sized to it: the size is the visual's own, the one a recording and a cast carry; going from
 * the Player to full screen would rebuild every buffer and change the shape of a video half way.
 *
 * While a cast streams or a recording runs ([keepDrawing]) the same surface keeps drawing at the faint alpha under the
 * other screens: both are made of its frames.
 * A Presentation move is owned by [SecondScreenCanvas] and the controller, not by this layout node.
 */
@Composable
fun VisualizerCanvasHost(
    view: StageSurfaceController,
    shown: Boolean,
    bounds: androidx.compose.runtime.State<IntRect>,
    modifier: Modifier = Modifier,
    keepDrawing: Boolean = false,
) {
    val area = androidx.compose.runtime.remember { IntArray(4) }
    val rect = androidx.compose.runtime.remember { IntArray(4) }
    var flags = 0
    if (shown) flags = flags or SoundNative.STAGE_HOST_SHOWN
    if (keepDrawing) flags = flags or SoundNative.STAGE_HOST_CASTING
    Spacer(
        modifier.layout { measurable, constraints ->
            // Bounds are read in the layout pass only, so a rotation or a PiP resize relays this out without
            // recomposing the shell. The controller remembers these while a Presentation owns the same View.
            val windowW = if (constraints.hasBoundedWidth) constraints.maxWidth else 0
            val windowH = if (constraints.hasBoundedHeight) constraints.maxHeight else 0
            stageRect(bounds.value, windowW, windowH, area)
            val alpha =
                when (SoundNative.stageHost(flags, area, windowW, windowH, rect)) {
                    SoundNative.STAGE_HOST_OPAQUE -> 1f
                    SoundNative.STAGE_HOST_FAINT -> KEEP_DRAWING_ALPHA
                    else -> 0f
                }
            view.layoutHost(Rect(rect[0], rect[1], rect[2], rect[3]), alpha)
            val placeable = measurable.measure(constraints.copy(minWidth = 0, maxWidth = 0, minHeight = 0, maxHeight = 0))
            layout(constraints.maxWidth, constraints.maxHeight) { placeable.place(0, 0) }
        },
    )
}

/** The [windowW] x [windowH] rect centred on [open] into [out] (left, top, right, bottom); empty while nothing is open. */
internal fun stageRect(
    open: IntRect,
    windowW: Int,
    windowH: Int,
    out: IntArray,
) {
    if (open.isEmpty) {
        out.fill(0)
        return
    }
    out[0] = open.left + (open.width - windowW) / 2
    out[1] = open.top + (open.height - windowH) / 2
    out[2] = out[0] + windowW
    out[3] = out[1] + windowH
}

/** One 8-bit step: invisible under the screens, yet a drawing view (alpha above 0) for the cast or the recording made of it. */
private const val KEEP_DRAWING_ALPHA = 1f / 255f
