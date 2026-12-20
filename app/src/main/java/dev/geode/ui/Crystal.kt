package dev.geode.ui

import android.graphics.Rect
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.layout.layout
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.geode.data.GeneralSettings
import dev.geode.engine.bridge.SoundNative
import dev.geode.stage.StageSurfaceController
import dev.geode.ui.theme.GeodeColors
import dev.geode.ui.theme.GeodeGlass
import dev.geode.ui.theme.LocalGeodeMotion
import dev.geode.ui.theme.LocalReducedMotion
import dev.geode.ui.theme.LocalTelevision
import dev.geode.ui.theme.LocalTextScale
import dev.geode.ui.theme.LocalUiSounds
import dev.geode.ui.theme.StoneHaptics
import dev.geode.ui.theme.geodeColorScheme
import dev.geode.ui.theme.geodeMotionScheme
import dev.geode.ui.theme.geodeTypography
import dev.geode.ui.theme.isReadableOnCanvas
import dev.geode.ui.theme.rememberSystemReducedMotion
import dev.geode.ui.theme.rememberUiSounds
import dev.geode.ui.theme.televisionRipple

/**
 * The app's one theme: black glass on the Material 3 type scale, with M3 Expressive motion.
 *
 * The `Crystal*` names are kept as the seam every screen already calls through; what they draw
 * is now plain Material with the [GeodeColors]/[GeodeGlass] tokens.
 *
 * [accentSource] is the current visual's main colour, which the accent follows
 * ([dev.geode.ui.theme.VisualAccent]) unless [GeneralSettings.accentFollowsVisual] is off; null keeps the
 * fallback #9CC7FF. The motion scheme follows the system's "Remove animations" live, or the app's
 * own reduced-motion setting.
 */
@Composable
internal fun CrystalMaterialTheme(
    general: GeneralSettings,
    accentSource: Color? = null,
    content: @Composable () -> Unit,
) {
    val fontColor = general.fontColorArgb?.let { Color(it) }?.takeIf { isReadableOnCanvas(it) }
    // ColorScheme has no equals and sits in a static local: a new one recomposes everything under the theme.
    val schemeAccent = accentSource.takeIf { general.accentFollowsVisual }
    val scheme =
        remember(general.accentIntensity, fontColor, schemeAccent) {
            geodeColorScheme(
                accentIntensity = general.accentIntensity,
                fontColorOverride = fontColor,
                accentSource = schemeAccent,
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
    ) {
        MaterialTheme(
            colorScheme = scheme,
            shapes = general.cornerStyle.shapes(),
            typography = geodeTypography(textScale),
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

fun crystalShardShape(
    cut: Dp = 12.dp,
    minor: Dp = 4.dp,
): Shape = RoundedCornerShape(cut + minor)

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

@Composable
fun GlowTitle(
    text: String,
    modifier: Modifier = Modifier,
    style: TextStyle = MaterialTheme.typography.headlineSmall,
) {
    // Every top-level screen opens with this, so it is the heading TalkBack users jump between.
    Text(text, modifier.semantics { heading() }, style = style, color = MaterialTheme.colorScheme.onBackground)
}

/**
 * A glass panel: [tint] at [opacity] over whatever is behind it, a faint top sheen and a hairline
 * edge. [glow] tints the edge, [glowStrength] how visible it is; [prismatic] marks a selected
 * panel with a brighter edge.
 */
fun Modifier.crystalPanel(
    opacity: Float,
    tint: Color,
    glow: Color,
    corner: Dp = 18.dp,
    glowStrength: Float = 1f,
    prismatic: Boolean = false,
): Modifier {
    val shape = RoundedCornerShape(corner)
    val fill = tint.copy(alpha = opacity.coerceIn(0f, 1f))
    val edge =
        if (prismatic) {
            glow.copy(alpha = GeodeGlass.EDGE_SELECTED)
        } else {
            Color.White.copy(alpha = (GeodeGlass.EDGE * glowStrength.coerceIn(0.4f, 1.4f)).coerceAtMost(1f))
        }
    return this
        .clip(shape)
        .background(fill)
        .background(
            Brush.verticalGradient(
                0f to Color.White.copy(alpha = GeodeGlass.SHEEN),
                0.5f to Color.Transparent,
            ),
        ).border(1.dp, edge, shape)
}

/**
 * Layout-only seam for the app's one live [StageSurfaceController]. GameActivity already owns the real
 * SurfaceView; this composable never creates, parents, or removes it. It translates the Visuals bounds into
 * the controller's Activity-root rect/alpha, so leaving Visuals hides the surface instead of destroying it.
 *
 * While a cast streams ([keepDrawing]) the same surface keeps drawing at the faint alpha under the other screens.
 * A Presentation move is owned by [SecondScreenCanvas] and the controller, not by this layout node.
 */
@Composable
fun VisualizerCanvasHost(
    view: StageSurfaceController,
    shown: Boolean,
    bounds: androidx.compose.runtime.State<androidx.compose.ui.unit.IntRect>,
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
            val r = bounds.value
            area[0] = r.left
            area[1] = r.top
            area[2] = r.right
            area[3] = r.bottom
            val windowW = if (constraints.hasBoundedWidth) constraints.maxWidth else 0
            val windowH = if (constraints.hasBoundedHeight) constraints.maxHeight else 0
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

/** One 8-bit step: invisible under the screens, yet a drawing view (alpha above 0) for a cast that carries it. */
private const val KEEP_DRAWING_ALPHA = 1f / 255f
