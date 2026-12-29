// The config params schema (#423): every value the data stores hold beside the scene params, written
// once. The scene params are viz/params/ParamTable.inc; these are a slow wave's period and depth, the look's
// envelope and the preset morph. Not a header: it holds only GEODE_CONFIG rows, and each includer defines
// GEODE_CONFIG, includes this file and #undefs it.
//
//   GEODE_CONFIG(group, name, kind, default, min, max, unit)
//
//   group    which store or engine owns the value: lfo, look, theme.
//   name     the store's JSON or prefs key where it has one, else the Kotlin property. The slot is
//            config::Slot::<group>_<name>.
//   kind     Float, Int (an enum ordinal or a count) or Bool.
//   default  what a fresh slot or a missing key reads as.
//   min, max the control range: what the store or the engine clamps to. Ints and Bools count
//            choices: a Bool is 0..1, an enum its first..last ordinal.
//   unit     None (a plain number, a flag or an enum), Seconds, Fraction (0..1, shown as a percent),
//            Degrees, Points (percentage points), Times (a multiplier).
//
// Append within a group; never reorder.
// core/tests/config_schema_test.cpp checks the table; geode_config_schema_text publishes it.
//
// Where native already enforced a number, the row takes native's; where only Kotlin had one, the row
// copies it and names the file and line.

// ---- Slow waves (viz/modulation/Lfo) ----------------------------------------------------------------
// The period, not a frequency (2, 0.05 and 60 s).
GEODE_CONFIG(lfo, rateSeconds, Float, 2.0f, 0.05f, 60.0f, Seconds)
GEODE_CONFIG(lfo, depth, Float, 0.3f, 0.0f, 1.0f, Fraction)

// ---- The look's envelope (PresetStore.kt, TemplateFormat.kt) -----------------------------------------
// Defaults TemplateLook.DEFAULT_ATTACK and DEFAULT_DECAY (VideoTemplate.kt:181-182); ranges
// PresetStore.ATTACK_RANGE and DECAY_RANGE (PresetStore.kt:347-348), which TemplateFormat.readLook
// also clamps to (TemplateFormat.kt:328-329).
GEODE_CONFIG(look, attack, Float, 0.6f, 0.005f, 1.0f, Seconds)
GEODE_CONFIG(look, decay, Float, 0.12f, 0.01f, 1.5f, Seconds)

// ---- Preset morph (ThemeStore.kt) ------------------------------------------------------------------
// GuiPrefs.presetMorphSeconds: default 2, at most PRESET_MORPH_SECONDS_MAX. Seconds, never beats.
GEODE_CONFIG(theme, presetMorphSeconds, Float, 2.0f, 0.0f, 8.0f, Seconds)
