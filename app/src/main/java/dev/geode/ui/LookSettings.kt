package dev.geode.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.data.BootAnimationStore
import dev.geode.data.CornerStyle
import dev.geode.data.FontColorChoice
import dev.geode.data.GeneralSettings
import dev.geode.geodeContainer
import dev.geode.model.KnobSize
import dev.geode.model.TabLabels
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LocalAccentSource
import dev.geode.ui.theme.LocalSkin
import dev.geode.ui.theme.Skin
import dev.geode.ui.theme.edgeFade
import dev.geode.ui.theme.geodeColorScheme
import dev.geode.ui.theme.geodeTypography
import dev.geode.ui.theme.isReadableOnCanvas
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Settings › Appearance › Basics: the theme, its accent, interface sounds and vibration. */
@Composable
internal fun LookBasics(viewModel: SettingsViewModel) {
    val gui by viewModel.general.collectAsStateWithLifecycle()
    ThemeGroup(viewModel, gui)
}

/** Settings › Appearance › Text: its size and colour. */
@Composable
internal fun LookTextSection(viewModel: SettingsViewModel) {
    val gui by viewModel.general.collectAsStateWithLifecycle()
    TextGroup(viewModel, gui)
}

/** Settings › Appearance › Layout: corners, tab bar labels, the Player's time, screen rotation, Quick knobs' size and the boot animation. */
@Composable
internal fun LookLayoutSection(viewModel: SettingsViewModel) {
    val gui by viewModel.general.collectAsStateWithLifecycle()
    LayoutGroup(viewModel, gui)
}

@Composable
private fun ThemeGroup(
    viewModel: SettingsViewModel,
    gui: GeneralSettings,
) {
    Column(verticalArrangement = Arrangement.spacedBy(GeodeSpacing.S)) {
        ThemePicker(gui) { viewModel.updateGeneral { s -> s.copy(theme = it) } }
        if (Skin.of(gui.theme).accent != null) SettingsHint(stringResource(R.string.look_theme_own_colour))
    }
    if (Skin.of(gui.theme).accent == null) AccentGroup(viewModel, gui)
    Column {
        SettingsSwitchRow(
            title = stringResource(R.string.look_ui_sounds),
            summary = stringResource(R.string.look_ui_sounds_hint),
            checked = gui.uiSounds,
            onCheckedChange = { viewModel.updateGeneral { s -> s.copy(uiSounds = it) } },
        )
        SettingsSwitchRow(
            title = stringResource(R.string.look_haptics),
            summary = stringResource(R.string.look_haptics_hint),
            checked = gui.haptics,
            onCheckedChange = { viewModel.updateGeneral { s -> s.copy(haptics = it) } },
        )
    }
}

/** The accent's own settings, for a theme that takes its colour from the visual or the user. */
@Composable
private fun AccentGroup(
    viewModel: SettingsViewModel,
    gui: GeneralSettings,
) {
    Column {
        CommitSlider(
            value = gui.accentIntensity,
            onCommit = { viewModel.updateGeneral { s -> s.copy(accentIntensity = it) } },
            label = { stringResource(R.string.look_accent_intensity, (it * 100).toInt()) },
            valueRange = 0.5f..1.5f,
        ) { shown, slider ->
            val skin = LocalSkin.current
            // The slider itself is the preview while it is dragged; the app follows on release.
            val source = accentSourceFor(gui, LocalAccentSource.current)
            val accent =
                remember(shown, source, skin) { geodeColorScheme(accentIntensity = shown, accentSource = source, skin = skin).primary }
            MaterialTheme(colorScheme = MaterialTheme.colorScheme.copy(primary = accent)) { slider() }
        }
        SettingsSwitchRow(
            title = stringResource(R.string.look_accent_follows_visual),
            summary = stringResource(R.string.look_accent_follows_visual_hint),
            checked = gui.accentFollowsVisual,
            onCheckedChange = { viewModel.updateGeneral { s -> s.copy(accentFollowsVisual = it) } },
        )
        if (!gui.accentFollowsVisual) {
            AccentColourRow(gui.accentColorArgb) { picked -> viewModel.updateGeneral { s -> s.copy(accentColorArgb = picked) } }
        }
    }
}

@Composable
private fun TextGroup(
    viewModel: SettingsViewModel,
    gui: GeneralSettings,
) {
    FontColorRow(viewModel, gui)
    Column {
        CommitSlider(
            value = gui.textScale,
            onCommit = { viewModel.updateGeneral { s -> s.copy(textScale = it) } },
            label = { stringResource(R.string.look_text_size, (it * 100).toInt()) },
            valueRange = GeneralSettings.TEXT_SCALE_MIN..GeneralSettings.TEXT_SCALE_MAX,
        ) { shown, slider ->
            slider()
            // The hint shows the size being dragged; the app's text follows on release.
            Text(
                stringResource(R.string.look_text_size_hint),
                style = remember(shown) { geodeTypography(shown).bodySmall },
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
private fun FontColorRow(
    viewModel: SettingsViewModel,
    gui: GeneralSettings,
) {
    val scroll = rememberLazyListState()
    Column {
        Text(stringResource(R.string.look_font_color), style = MaterialTheme.typography.labelMedium)
        LazyRow(
            Modifier.padding(top = 6.dp).edgeFade(scroll, horizontal = true).selectableGroup(),
            state = scroll,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            items(FontColorChoice.CHOICES) { choice ->
                // Colours too dark to read on black are shown but can't be picked. Auto shows the accent.
                ColourSwatch(
                    label = stringResource(choice.labelRes),
                    colour = choice.argb?.let { Color(it) } ?: MaterialTheme.colorScheme.primary,
                    usable = choice.argb == null || isReadableOnCanvas(Color(choice.argb)),
                    selected = gui.fontColorArgb == choice.argb,
                    onSelect = { viewModel.updateGeneral { s -> s.copy(fontColorArgb = choice.argb) } },
                )
            }
        }
        Text(
            stringResource(R.string.look_font_color_hint),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

@Composable
private fun LayoutGroup(
    viewModel: SettingsViewModel,
    gui: GeneralSettings,
) {
    Column {
        Text(stringResource(R.string.look_corner_style), style = MaterialTheme.typography.labelMedium)
        CrystalSegmented(
            options = CornerStyle.entries.map { stringResource(it.labelRes) },
            selected = CornerStyle.entries.indexOf(gui.cornerStyle),
            onSelect = { viewModel.updateGeneral { s -> s.copy(cornerStyle = CornerStyle.entries[it]) } },
            modifier = Modifier.padding(top = 4.dp),
        )
    }
    SettingsChoiceRow(
        title = stringResource(R.string.look_tab_labels),
        options = TabLabels.entries,
        selected = gui.tabLabels,
        label = { stringResource(it.labelRes()) },
        onSelect = { viewModel.updateGeneral { s -> s.copy(tabLabels = it) } },
    )
    SettingsSwitchRow(
        title = stringResource(R.string.look_show_time_left),
        summary = stringResource(R.string.look_show_time_left_hint),
        checked = gui.showTimeLeft,
        onCheckedChange = { viewModel.updateGeneral { s -> s.copy(showTimeLeft = it) } },
    )
    ScreenRotationRow(gui, viewModel::updateGeneral)
    SettingsChoiceRow(
        title = stringResource(R.string.look_knob_size),
        options = KnobSize.entries,
        selected = gui.knobSize,
        label = { stringResource(it.labelRes()) },
        onSelect = { viewModel.updateGeneral { s -> s.copy(knobSize = it) } },
    )
    BootAnimationRow()
}

private fun KnobSize.labelRes(): Int =
    when (this) {
        KnobSize.SMALL -> R.string.look_knob_size_small
        KnobSize.MEDIUM -> R.string.look_knob_size_medium
        KnobSize.LARGE -> R.string.look_knob_size_large
    }

private fun TabLabels.labelRes(): Int =
    when (this) {
        TabLabels.AUTO -> R.string.look_tab_labels_auto
        TabLabels.ALWAYS -> R.string.look_tab_labels_always
        TabLabels.SELECTED -> R.string.look_tab_labels_selected
        TabLabels.NEVER -> R.string.look_tab_labels_never
    }

@Composable
private fun BootAnimationRow() {
    val ctx = LocalContext.current
    val store = remember { BootAnimationStore(ctx.geodeContainer.prefsFiles.general) }
    // Read on IO: opening a prefs file is disk I/O, and this runs in composition. The switch
    // ignores a tap for the moment that takes. save() uses apply(), which is already async.
    var bootAnim by remember { mutableStateOf<Boolean?>(null) }
    LaunchedEffect(store) { bootAnim = withContext(Dispatchers.IO) { store.load() } }
    SettingsSwitchRow(
        title = stringResource(R.string.look_boot_animation),
        checked = bootAnim ?: true,
        onCheckedChange = {
            if (bootAnim != null) {
                bootAnim = it
                store.save(it)
            }
        },
    )
}
