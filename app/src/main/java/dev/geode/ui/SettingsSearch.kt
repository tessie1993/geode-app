package dev.geode.ui

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import dev.geode.R
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt
import dev.geode.ui.theme.StoneIcon
import dev.geode.ui.theme.StoneIconArt
import java.util.Locale

/** One setting by the words on its row: its [title], and the line [about] it where it has one. */
internal class SettingName(
    @param:StringRes val title: Int,
    @param:StringRes val about: Int? = null,
)

/**
 * The settings each row draws, by the words they are drawn with, so whoever reads a name on a page finds it here. A block
 * names each of its settings. `SettingsSearchTest` holds that no row is missing.
 */
internal val SettingNames: Map<SettingsRowKey, List<SettingName>> =
    mapOf(
        SettingsRowKey.CROSSFADE to listOf(SettingName(R.string.playback_crossfade_off, R.string.playback_crossfade_explainer)),
        SettingsRowKey.FADE to listOf(SettingName(R.string.playback_fade, R.string.playback_fade_explainer)),
        SettingsRowKey.AUTO_RESUME to listOf(SettingName(R.string.playback_auto_resume)),
        SettingsRowKey.SLEEP_TIMER to listOf(SettingName(R.string.playback_sleep_timer, R.string.playback_sleep_finish_track)),
        SettingsRowKey.QUEUE_END to listOf(SettingName(R.string.settings_beh_queue_end, R.string.settings_beh_queue_end_similar)),
        SettingsRowKey.REMEMBER_SHUFFLE to
            listOf(SettingName(R.string.settings_beh_remember_shuffle, R.string.settings_beh_remember_shuffle_summary)),
        SettingsRowKey.SPEED_PITCH to listOf(SettingName(R.string.playback_speed), SettingName(R.string.playback_pitch)),
        SettingsRowKey.REPLAYGAIN to
            listOf(
                SettingName(R.string.playback_replaygain, R.string.playback_replaygain_explainer),
                SettingName(R.string.playback_replaygain_preamp),
                SettingName(R.string.playback_replaygain_clip_guard),
            ),
        SettingsRowKey.SKIP_SILENCE to listOf(SettingName(R.string.playback_skip_silence)),
        SettingsRowKey.RESUME_LONG_TRACKS to
            listOf(SettingName(R.string.playback_resume_long_tracks, R.string.playback_resume_long_tracks_explainer)),
        SettingsRowKey.EQUALIZER to
            listOf(SettingName(R.string.eq_title), SettingName(R.string.eq_bass_boost), SettingName(R.string.eq_loudness)),
        SettingsRowKey.PAUSE_UNPLUGGED to listOf(SettingName(R.string.playback_pause_unplugged)),
        SettingsRowKey.HEADPHONES_AUTOPLAY to
            listOf(SettingName(R.string.settings_beh_headphones, R.string.settings_beh_headphones_summary)),
        SettingsRowKey.PICTURE_DELAY to listOf(SettingName(R.string.playback_picture_delay, R.string.playback_picture_delay_explainer)),
        SettingsRowKey.NATIVE_OUTPUT to listOf(SettingName(R.string.playback_native_output, R.string.playback_native_output_explainer)),
        SettingsRowKey.BIT_PERFECT to listOf(SettingName(R.string.playback_bit_perfect, R.string.playback_bit_perfect_explainer)),
        SettingsRowKey.NOTIFICATION_BUTTONS to
            listOf(
                SettingName(R.string.settings_beh_notif_shuffle),
                SettingName(R.string.settings_beh_notif_repeat),
                SettingName(R.string.settings_beh_notif_favourite),
            ),
        SettingsRowKey.MUSIC_FOLDERS to
            listOf(
                SettingName(R.string.folders_add, R.string.folders_none_yet),
                SettingName(R.string.folders_rescan, R.string.folders_rescan_explainer),
                SettingName(R.string.folders_min_track_label, R.string.folders_min_track_explainer),
            ),
        SettingsRowKey.LYRICS to
            listOf(
                SettingName(R.string.lyrics_on_picture, R.string.lyrics_on_picture_summary),
                SettingName(R.string.lyrics_search_web, R.string.lyrics_search_hint),
                SettingName(R.string.lyrics_load_lrc),
            ),
        SettingsRowKey.PRESET_FOLDER to
            listOf(
                SettingName(R.string.folders_group_preset, R.string.folders_preset_explainer),
                SettingName(R.string.folders_group_export, R.string.folders_export_explainer),
            ),
        SettingsRowKey.AUTO_DIRECTOR to
            listOf(
                SettingName(R.string.visuals_qs_auto, R.string.visuals_qs_auto_about),
                SettingName(R.string.visuals_qs_auto_tuning, R.string.visuals_qs_auto_tuning_about),
            ),
        SettingsRowKey.STYLE_TIMER to listOf(SettingName(R.string.visuals_qs_timer, R.string.visuals_qs_steps_through)),
        SettingsRowKey.PRESET_MORPH to listOf(SettingName(R.string.audio_preset_morph)),
        SettingsRowKey.LIVE_INPUT to listOf(SettingName(R.string.audio_react_mic, R.string.audio_react_mic_explainer)),
        SettingsRowKey.OTHER_APPS_AUDIO to listOf(SettingName(R.string.ext_visualize_other_apps, R.string.ext_explainer)),
        SettingsRowKey.SOUND_TUNING to
            listOf(
                SettingName(R.string.audio_reactivity),
                SettingName(R.string.audio_speed),
                SettingName(R.string.audio_silence),
                SettingName(R.string.audio_input_trim),
            ),
        SettingsRowKey.FLASH_LIMITS to listOf(SettingName(R.string.help_topic_safety, R.string.behavior_flash_guidance)),
        SettingsRowKey.REDUCED_MOTION to listOf(SettingName(R.string.behavior_motion_system, R.string.behavior_motion_system_off)),
        SettingsRowKey.KEEP_SCREEN_ON_IN_VISUALS to
            listOf(SettingName(R.string.settings_beh_keep_screen_on, R.string.settings_beh_keep_screen_on_summary)),
        SettingsRowKey.KEEP_SCREEN_ON_WITH_VISUAL to listOf(SettingName(R.string.playback_keep_screen_on)),
        SettingsRowKey.CONNECTED_DISPLAY to listOf(SettingName(R.string.behavior_display_use, R.string.behavior_display_none)),
        SettingsRowKey.PIP_AUTO_ENTER to listOf(SettingName(R.string.behavior_pip_auto_enter, R.string.behavior_pip_auto_enter_hint)),
        SettingsRowKey.GESTURE_MAP to
            listOf(
                R.string.settings_gesture_tap_bottom,
                R.string.settings_gesture_tap_top,
                R.string.settings_gesture_double_tap,
                R.string.settings_gesture_swipe_sideways,
                R.string.settings_gesture_swipe_up,
                R.string.settings_gesture_swipe_down,
                R.string.settings_gesture_long_press,
                R.string.settings_gesture_swirl,
                R.string.settings_gesture_two_finger_drag,
                R.string.settings_gesture_pinch,
            ).map { SettingName(it, R.string.settings_gestures_hint) },
        SettingsRowKey.TOUCH_SMEAR to listOf(SettingName(R.string.behavior_touch_smear, R.string.behavior_touch_smear_hint)),
        SettingsRowKey.TOUCH_TRANSFORM to listOf(SettingName(R.string.behavior_touch_transform, R.string.behavior_touch_transform_hint)),
        SettingsRowKey.START_SCREEN to listOf(SettingName(R.string.settings_beh_start_screen, R.string.settings_beh_start_last)),
        SettingsRowKey.LOOK_THEME to
            listOf(
                SettingName(R.string.look_theme),
                SettingName(R.string.look_accent_follows_visual, R.string.look_accent_follows_visual_hint),
                SettingName(R.string.look_accent_intensity),
                SettingName(R.string.look_accent_colour, R.string.look_accent_colour_hint),
                SettingName(R.string.look_ui_sounds, R.string.look_ui_sounds_hint),
                SettingName(R.string.look_haptics, R.string.look_haptics_hint),
            ),
        SettingsRowKey.LOOK_TEXT to
            listOf(
                SettingName(R.string.look_text_size, R.string.look_text_size_hint),
                SettingName(R.string.look_font_color, R.string.look_font_color_hint),
            ),
        SettingsRowKey.LOOK_LAYOUT to
            listOf(
                SettingName(R.string.look_corner_style),
                SettingName(R.string.look_tab_labels),
                SettingName(R.string.look_show_time_left, R.string.look_show_time_left_hint),
                SettingName(R.string.look_screen_rotation, R.string.look_screen_rotation_hint),
                SettingName(R.string.look_knob_size),
                SettingName(R.string.look_boot_animation),
            ),
        SettingsRowKey.PERFORMANCE_MODE to
            listOf(
                SettingName(R.string.perf_mode_saver, R.string.perf_mode_saver_hint),
                SettingName(R.string.perf_mode_balanced, R.string.perf_mode_balanced_hint),
                SettingName(R.string.perf_mode_high, R.string.perf_mode_high_hint),
            ),
        SettingsRowKey.PERFORMANCE_DETAILS to
            listOf(
                SettingName(R.string.perf_fps_cap, R.string.perf_fps_cap_hint),
                SettingName(R.string.perf_render_scale),
                SettingName(R.string.perf_sharp_upscale, R.string.perf_sharp_upscale_hint),
                SettingName(R.string.perf_march),
                SettingName(R.string.perf_post_fx, R.string.perf_post_fx_hint),
            ),
        SettingsRowKey.OPEN_STUDIO_RENDER to
            listOf(
                SettingName(R.string.settings_export_open_studio, R.string.settings_export_moved),
            ),
        SettingsRowKey.KEEP_RENDERS to listOf(SettingName(R.string.settings_keep_renders)),
        SettingsRowKey.RECORD_QUALITY to
            listOf(
                SettingName(R.string.record_resolution, R.string.record_hint),
                SettingName(R.string.export_frame_rate, R.string.record_hint),
                SettingName(R.string.record_max_length, R.string.record_hint),
            ),
        SettingsRowKey.WATERMARK to listOf(SettingName(R.string.watermark_placement, R.string.watermark_hint_free)),
        SettingsRowKey.LIBRARY_PREFS to
            listOf(
                SettingName(R.string.prefs_library_start_tab),
                SettingName(R.string.prefs_library_sort, R.string.prefs_library_sort_hint),
                SettingName(R.string.prefs_track_tap, R.string.prefs_track_tap_hint),
            ),
        SettingsRowKey.PLAYER_PREFS to
            listOf(
                SettingName(R.string.prefs_show_ab_loop, R.string.prefs_show_ab_loop_hint),
                SettingName(R.string.prefs_mini_player_previous, R.string.prefs_mini_player_previous_hint),
            ),
        SettingsRowKey.STAGE_PREFS to
            listOf(
                SettingName(R.string.prefs_stage_arrows, R.string.prefs_stage_arrows_hint),
                SettingName(R.string.prefs_stage_record, R.string.prefs_stage_record_hint),
            ),
        SettingsRowKey.BACKUP to
            listOf(SettingName(R.string.backup_export, R.string.backup_body), SettingName(R.string.backup_import, R.string.backup_body)),
        SettingsRowKey.TUTORIALS to
            listOf(
                SettingName(R.string.tutorials_play_all),
                SettingName(R.string.tutorials_show_tips, R.string.tutorials_show_tips_summary),
            ),
        SettingsRowKey.HELP_TOPICS to
            listOf(
                SettingName(R.string.help_topic_library, R.string.help_topic_library_body),
                SettingName(R.string.help_topic_visuals, R.string.help_topic_visuals_body),
                SettingName(R.string.help_topic_touch, R.string.help_topic_touch_body),
                SettingName(R.string.help_topic_safety, R.string.help_topic_safety_body),
                SettingName(R.string.help_topic_performance, R.string.help_topic_performance_body),
            ),
        SettingsRowKey.ABOUT to listOf(SettingName(R.string.about_licenses), SettingName(R.string.about_privacy_policy)),
    )

/** A setting the search can answer with: its [title] on row [row], and the page ([group], [section]) that row is on. */
internal data class FoundSetting(
    val title: String,
    val row: SettingsRowKey,
    val group: SettingsGroupKey,
    /** Null for a row of the group's Basics, which are always open. */
    val section: SettingsSectionKey?,
    /** "Playback › Speed & pitch", drawn under the title. */
    val place: String,
    private val about: String,
) {
    private val titleWords = title.searchable()
    private val allWords = "$title $about $place".searchable()

    fun namedBy(words: List<String>): Boolean = words.all { it in titleWords }

    fun answers(words: List<String>): Boolean = words.all { it in allWords }
}

/** Every setting in the order the pages list them; [text] reads a string resource as it stands. */
internal fun everySetting(text: (Int) -> String): List<FoundSetting> =
    SettingsGroupKey.entries.flatMap { group ->
        val pages = listOf(null to group.basics) + group.sections.map { it to it.rows }
        pages.flatMap { (section, rows) ->
            val place = listOfNotNull(text(group.titleRes), section?.let { text(it.titleRes) }).joinToString(" › ")
            rows.flatMap { row ->
                SettingNames[row].orEmpty().map { name ->
                    FoundSetting(text(name.title).withoutValue(), row, group, section, place, name.about?.let(text).orEmpty())
                }
            }
        }
    }

/** The settings that have every word of [query] in their name, description or place; those named by it come first. */
internal fun List<FoundSetting>.matching(query: String): List<FoundSetting> {
    val words = query.searchable().split(' ').filter { it.isNotEmpty() }
    if (words.isEmpty()) return emptyList()
    return filter { it.answers(words) }.sortedByDescending { it.namedBy(words) }
}

/** Small letters, one kind of space, and "colour" found by "color" and the other way round: the app's own rows have both. */
private fun String.searchable(): String =
    lowercase(Locale.getDefault())
        .replace("colour", "color")
        .replace('-', ' ')
        .replace(WHITE_SPACE, " ")

/** A slider's label carries its value ("Speed  1.0x", "Crossfade: off"); its name is what stands before that. */
private fun String.withoutValue(): String =
    VALUE_MARKS
        .fold(this) { name, mark -> name.substringBefore(mark) }
        .trimEnd(' ', '\u2026')

private val VALUE_MARKS = listOf("%", ": ", " \u2014 ")
private val WHITE_SPACE = Regex("\\s+")

/** The field over Settings' groups. The keyboard's Search key only puts the keyboard away: the results are already there. */
@Composable
internal fun SettingsSearchField(
    query: String,
    onQuery: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val focus = LocalFocusManager.current
    OutlinedTextField(
        value = query,
        onValueChange = onQuery,
        singleLine = true,
        placeholder = { Text(stringResource(R.string.settings_search_hint), maxLines = 1, overflow = TextOverflow.Ellipsis) },
        leadingIcon = { LineIconArt(LineIcon.SEARCH, null) },
        trailingIcon =
            if (query.isEmpty()) {
                null
            } else {
                { IconButton({ onQuery("") }) { StoneIconArt(StoneIcon.CLOSE, stringResource(R.string.library_search_clear)) } }
            },
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, imeAction = ImeAction.Search),
        keyboardActions = KeyboardActions(onSearch = { focus.clearFocus() }),
        modifier = modifier.fillMaxWidth(),
    )
}
