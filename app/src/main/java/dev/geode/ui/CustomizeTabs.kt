package dev.geode.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.PushPin
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.engine.bridge.CustomizeNative
import dev.geode.engine.bridge.ParamsNative
import dev.geode.model.ControlRange
import dev.geode.model.ParamScope
import dev.geode.model.SceneParams
import dev.geode.model.StyleCatalogue
import dev.geode.pro.FreeTier
import dev.geode.pro.PaywallTrigger
import dev.geode.pro.ProFeature
import dev.geode.ui.pro.PaywallViewModel
import dev.geode.ui.theme.GeodeSpacing

val LocalParamLocks =
    compositionLocalOf<Pair<Set<String>, (String) -> Unit>> { emptySet<String>() to {} }

/**
 * The style the panel is editing.
 *
 * Every control asks [ParamScope] whether it can move THIS style and draws nothing if it cannot
 * (R4: hidden, never greyed out and lying). Keeping it in a composition local rather than in each
 * tab's signature is what makes that automatic — a new control is gated the moment it is given a
 * control key (its native label), instead of when somebody remembers to thread another boolean through.
 */
val LocalSceneId = compositionLocalOf { StyleCatalogue.DEFAULT_ID }

/** The panel-wide parameter search. Blank shows the tab as authored. */
val LocalParamQuery = compositionLocalOf { "" }

/**
 * Whether the panel shows its explanations. Off by default (⋯ › Show tips): the owner asked for
 * the controls first and no hint paragraphs between them, and the names already say most of it.
 */
val LocalShowTips = compositionLocalOf { false }

/** How far a Pro control the user may not keep is dimmed. No lock icon per row: the ♛ is on the page. */
private const val LOCKED_ALPHA = 0.6f

/**
 * Which Customize controls this user may change.
 *
 * WHY a composition local, like [LocalSceneId]: the free tier is "one headline control per simple
 * page" (dev.geode.pro.FreeTier), and every slider, switch and chip row already knows its own
 * control key (its native label), so each control can ask for itself. A free user still SEES a locked control
 * and its value (the point is to show what Pro adds), and a tap anywhere on it opens the paywall.
 * The default is unlocked, so screen tests and previews need no provider.
 */
@Immutable
internal class ProLock(
    val unlocked: Boolean,
    val free: Set<String>,
    val onLocked: () -> Unit,
) {
    fun allows(key: String): Boolean = unlocked || key in free

    companion object {
        val OPEN = ProLock(unlocked = true, free = emptySet(), onLocked = {})
    }
}

internal val LocalProLock = compositionLocalOf { ProLock.OPEN }

/** Which controls this user may keep a change to, and the way to Pro for the rest. */
@Composable
internal fun rememberCustomizeLock(): ProLock {
    val paywall: PaywallViewModel = geodeViewModel()
    val gate by paywall.gate.collectAsStateWithLifecycle()
    val unlocked = gate.allows(ProFeature.ADVANCED_CUSTOMIZATION)
    return remember(unlocked, paywall) {
        ProLock(
            unlocked = unlocked,
            free = FreeTier.freeCustomizeControls(CustomizeMapTable.basicControls),
            onLocked = { paywall.open(PaywallTrigger.Feature(ProFeature.ADVANCED_CUSTOMIZATION)) },
        )
    }
}

/** True inside a [ProGated] block that is locked: controls draw the Pro mark instead of their own buttons. */
private val LocalLockedByPro = compositionLocalOf { false }

/**
 * Draws [content] as usual when [key] is allowed. Otherwise draws it read-only under a layer that
 * takes every touch and opens the paywall, and tells TalkBack one thing: the control's name, its
 * value, and that it is part of Pro.
 */
@Composable
internal fun ProGated(
    key: String,
    label: String = key,
    value: String? = null,
    content: @Composable () -> Unit,
) {
    val lock = LocalProLock.current
    if (lock.allows(key)) {
        content()
        return
    }
    val unlockLabel = stringResource(R.string.customize_a11y_unlock_pro)
    val lockedLabel = stringResource(R.string.customize_a11y_part_of_pro, label)
    Box {
        CompositionLocalProvider(LocalLockedByPro provides true) {
            // A Column, so a block of several rows (a whole Advanced page in search) still stacks.
            // The layer stops touches only: a keyboard or a remote could still focus a locked control and change it.
            val shut = Modifier.focusProperties { onEnter = { cancelFocusChange() } }.focusGroup()
            Column(Modifier.alpha(LOCKED_ALPHA).clearAndSetSemantics {}.then(shut)) { content() }
        }
        Box(
            Modifier
                .matchParentSize()
                .clickable(onClickLabel = unlockLabel, role = Role.Button, onClick = lock.onLocked)
                // A sideways drag here is one on the slider under it, which cannot move: it does not turn the page.
                .pointerInput(Unit) { detectHorizontalDragGestures { change, _ -> change.consume() } }
                .semantics {
                    contentDescription = lockedLabel
                    if (value != null) stateDescription = value
                },
        )
    }
}

/**
 * True when this control both applies to the active style and matches the search.
 *
 * [scope] defaults to the one the parameter's own name declares. It is only passed explicitly for
 * the handful of controls that are a master switch rather than a rolled parameter, and so have no
 * entry of their own in [ParamScope.of]. The search matches the shown name as well as the key, so
 * a control renamed on screen is found by the word the user sees.
 */
@Composable
internal fun visible(
    paramKey: String,
    scope: ParamScope,
    display: String = paramKey,
): Boolean {
    if (!scope.appliesTo(LocalSceneId.current)) return false
    val query = LocalParamQuery.current
    return CustomizeNative.customizeMatches(query, paramKey) || CustomizeNative.customizeMatches(query, display)
}

/** True when a whole section can be drawn: it applies here, and no search is narrowing the panel. */
@Composable
internal fun sectionVisible(scope: ParamScope = ParamScope.UNIVERSAL): Boolean =
    queryBlank(LocalParamQuery.current) && scope.appliesTo(LocalSceneId.current)

/** Whether the panel's search has nothing in it, asked of native once per text. */
@Composable
private fun queryBlank(query: String): Boolean = remember(query) { CustomizeNative.customizeQueryBlank(query) }

@Composable
internal fun SectionHeader(
    title: String,
    scope: ParamScope = ParamScope.UNIVERSAL,
) {
    if (!sectionVisible(scope)) return
    Text(
        title,
        modifier = Modifier.fillMaxWidth().padding(top = GeodeSpacing.S, bottom = GeodeSpacing.XS).semantics { heading() },
        style = MaterialTheme.typography.titleSmall,
        color = accentTextColor(),
    )
}

@Composable
internal fun ControlHint(
    text: String,
    scope: ParamScope = ParamScope.UNIVERSAL,
) {
    if (!sectionVisible(scope) || !LocalShowTips.current) return
    Text(
        text,
        modifier = Modifier.padding(top = GeodeSpacing.XS, bottom = GeodeSpacing.XXS),
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

/**
 * The controls that can be kept, as the engine lists them, asked once for the whole panel (it was one
 * JNI call and a linear scan per row). Kotlin only holds what native returned.
 */
private val lockableKeys: Set<String> by lazy {
    CustomizeNative
        .customizeLockableKeys()
        .lineSequence()
        .filter { it.isNotEmpty() }
        .toSet()
}

/**
 * A row's ⋮: reset, keep when randomizing, move automatically, add to a knob. One small button per row in
 * place of the old Reset text button and lock toggle, so a glance down a page reads names and
 * values, not icons; the overflow is where Android users look for a row's actions.
 */
@Composable
private fun RowMenu(
    name: String,
    lockKey: String,
    onReset: (() -> Unit)?,
    about: String? = null,
    onModulate: (() -> Unit)? = null,
    onAddToKnob: (() -> Unit)? = null,
) {
    val (kept, toggle) = LocalParamLocks.current
    // The engine says which controls can be kept (core/viz/panel/CustomizeMap); it holds them against every roll and Auto.
    val lockable = lockKey in lockableKeys
    val hasActions = lockable || onReset != null || onModulate != null || onAddToKnob != null
    if (!hasActions && about == null) return
    var open by remember { mutableStateOf(false) }
    var explaining by remember { mutableStateOf(false) }
    Box {
        // Material's own size: a 40 dp state layer inside a laid-out 48 dp target. A size()
        // modifier here clamped the layout to 40 dp, below the minimum touch target.
        IconButton(onClick = { open = true }) {
            Icon(
                Icons.Filled.MoreVert,
                contentDescription = stringResource(R.string.customize_a11y_more_for, name),
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            if (about != null) {
                DropdownMenuItem(text = { Text(stringResource(R.string.customize_what_is_this)) }, onClick = {
                    open = false
                    explaining = true
                })
            }
            if (onReset != null) {
                DropdownMenuItem(text = { Text(stringResource(R.string.action_reset)) }, onClick = {
                    open = false
                    onReset()
                })
            }
            if (lockable) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.customize_keep_when_randomizing)) },
                    trailingIcon = { Checkbox(checked = lockKey in kept, onCheckedChange = null) },
                    onClick = {
                        open = false
                        toggle(lockKey)
                    },
                )
            }
            if (onModulate != null) {
                DropdownMenuItem(text = { Text(stringResource(R.string.modulation_modulate)) }, onClick = {
                    open = false
                    onModulate()
                })
            }
            if (onAddToKnob != null) {
                DropdownMenuItem(text = { Text(stringResource(R.string.macro_add_to_knob)) }, onClick = {
                    open = false
                    onAddToKnob()
                })
            }
        }
    }
    if (explaining && about != null) AboutDialog(name, about) { explaining = false }
}

/**
 * ⋮ › What is this: a control's explanation, kept out of the page (UI V2 rule 3: no caption
 * paragraphs between controls) and one tap away for whoever wants it.
 */
@Composable
internal fun AboutDialog(
    title: String,
    text: String,
    onDismiss: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = { Text(text, style = MaterialTheme.typography.bodyMedium) },
        confirmButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.customize_about_close)) } },
    )
}

/** The small pin beside a name that a shuffle and Auto leave alone; the switch for it is in the row's ⋮. */
@Composable
private fun KeptMark(lockKey: String) {
    if (lockKey !in LocalParamLocks.current.first) return
    Icon(
        Icons.Filled.PushPin,
        contentDescription = stringResource(R.string.customize_a11y_kept),
        modifier = Modifier.padding(start = 4.dp).size(14.dp),
        tint = accentTextColor(),
    )
}

@Composable
internal fun ControlLabelRow(
    text: String,
    lockKey: String,
) {
    Row(
        modifier = Modifier.fillMaxWidth().heightIn(min = 40.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(text, style = MaterialTheme.typography.bodyMedium)
        KeptMark(lockKey)
        Spacer(Modifier.weight(1f))
        if (!LocalLockedByPro.current) RowMenu(text, lockKey, onReset = null)
    }
}

/**
 * A pick from a list as one row: "Name   value ▾  ⋮" (UI V2 rule 2: dropdowns, not chip walls).
 *
 * A tap anywhere on the name or value opens the options as a menu with the current one checked, so
 * a page reads as names and values, and a long list (the camera paths, a fluid's patterns) costs
 * one line instead of a wall of chips. [lockKey] gives the row its kept mark and ⋮ (Keep when
 * randomizing); null for a pick that is not a rolled parameter (a reaction's mode, a layer's
 * blend). [placeholder] is shown when nothing in [options] is the current value.
 */
@Composable
internal fun DropdownRow(
    name: String,
    options: List<String>,
    selectedIndex: Int,
    lockKey: String? = null,
    about: String? = null,
    placeholder: String = "",
    onSelect: (Int) -> Unit,
) {
    val enabled = !LocalLockedByPro.current
    val value = options.getOrNull(selectedIndex) ?: placeholder
    var open by remember { mutableStateOf(false) }
    val chooseLabel = stringResource(R.string.customize_a11y_choose, name)
    Row(Modifier.fillMaxWidth().heightIn(min = GeodeSpacing.TouchTarget), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) {
            Row(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = GeodeSpacing.TouchTarget)
                    .clickable(enabled = enabled, role = Role.DropdownList, onClickLabel = chooseLabel) { open = true }
                    // TalkBack: "Mode, Step, drop-down list" once, not the value twice (as text and as state).
                    .semantics(mergeDescendants = true) {
                        contentDescription = name
                        stateDescription = value
                    },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(name, style = MaterialTheme.typography.bodyMedium)
                if (lockKey != null) KeptMark(lockKey)
                Spacer(Modifier.weight(1f))
                Text(
                    value,
                    modifier = Modifier.padding(start = GeodeSpacing.S).weight(1f, fill = false),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Icon(Icons.Filled.ArrowDropDown, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                options.forEachIndexed { i, label ->
                    DropdownMenuItem(
                        text = { Text(label) },
                        trailingIcon =
                            if (i == selectedIndex) {
                                {
                                    Icon(
                                        Icons.Filled.Check,
                                        contentDescription = stringResource(R.string.customize_a11y_selected),
                                        tint = accentTextColor(),
                                    )
                                }
                            } else {
                                null
                            },
                        onClick = {
                            open = false
                            onSelect(i)
                        },
                    )
                }
            }
        }
        if (enabled && (lockKey != null || about != null)) RowMenu(name, lockKey ?: name, onReset = null, about = about)
    }
}

/** A named, keepable pick from a list, as one [DropdownRow]. Hidden as one unit when the parameter is not live here. */
@Composable
internal fun ParamChips(
    label: String,
    options: List<String>,
    selectedIndex: Int,
    scope: ParamScope = ParamScope.of(label),
    onSelect: (Int) -> Unit,
) {
    if (!visible(label, scope)) return
    ProGated(label, value = options.getOrNull(selectedIndex)) {
        DropdownRow(label, options, selectedIndex, lockKey = label, onSelect = onSelect)
    }
}

/**
 * One slider row, two lines and about 80 dp: "Name  value ⋮" over the track. A double tap on the
 * name puts it back to [default]; the ⋮ has Reset and Keep as well.
 *
 * WHY a "Reset" custom action on the name row as well (issue #554's audit): a double tap is a
 * pointer gesture TalkBack cannot make (its own double tap is "activate"), so without it the
 * gesture has no accessible equivalent (WCAG 2.5.1). The action calls the same [reset], and is
 * offered only while the double tap would do something: a value off its default, not Pro-locked.
 *
 * WHY the track's box is at least 48 dp tall (issue #554 row 3): it was forced to 32 dp, which
 * clipped the slider's touch target and let it overlap the rows beside it. `heightIn(min =)` lets
 * the Slider keep its own drawn track and thumb, centred in a target of [GeodeSpacing.TouchTarget]
 * (Compose › API defaults › "Minimum touch target sizes": at least 48 dp, so touch areas cannot
 * overlap). The row grows by 16 dp; nothing is drawn differently.
 *
 * The value's text is native's (`ParamsNative.paramText`: a % for amounts, × for multipliers, s/ms, Hz, °) and reads
 * "Default" at the default. A unit suffix in the key ("Particle life (s)") is dropped from the
 * shown name, since the value now carries it.
 *
 * A Pro control the user may not keep is try-then-pay: dimmed, but the slider still moves and the
 * picture follows while it is held; on release it springs back and the paywall offers to keep it.
 *
 * [steps] is Material's tick count between the ends (0, the default, slides freely): a param that moves in whole
 * counts but stays a float, so a knob or an LFO can still move it (Kaleidoscope), stops on each count by hand.
 *
 * [field] is the scene param the slider sets, where it sets one: it is what an LFO or envelope can modulate.
 */
@Composable
internal fun LabeledSlider(
    label: String,
    value: Float,
    range: ClosedFloatingPointRange<Float>,
    display: String = label,
    scope: ParamScope = ParamScope.of(label),
    default: Float? = null,
    unit: Int = ParamsNative.PARAM_UNIT_OWN,
    steps: Int = 0,
    field: String? = null,
    onChange: (Float) -> Unit,
) {
    val name = display.removeSuffix(" (s)").removeSuffix(" (Hz)")
    if (!visible(label, scope, name)) return
    val shown =
        remember(value, default, unit, range) {
            ParamsNative.paramText(label, unit, value, range.start, range.endInclusive, default ?: Float.NaN)
        }
    val lock = LocalProLock.current
    val locked = !lock.allows(label)
    // The value before a locked drag began, put back on release.
    var before by remember(label) { mutableStateOf<Float?>(null) }
    // A try of a locked control stays out of undo, or Undo would bring the tried value back to keep.
    val history = PanelHistory.process
    DisposableEffect(label) { onDispose { if (before != null) history.trying = false } }
    val offDefault = remember(value, default) { default?.takeIf { ParamsNative.sliderOffDefault(value, it) } }
    val reset: (() -> Unit)? = offDefault?.let { d -> { onChange(d) } }
    val resetLabel = stringResource(R.string.customize_a11y_reset)
    val sliderLabel = if (locked) stringResource(R.string.customize_a11y_part_of_pro, name) else name
    // A slider a knob can move: its ⋮, a long press on its name row or TalkBack's action puts it on a knob.
    val knobSlot = rememberKnobSlot(label)
    val knobLabel = stringResource(R.string.macro_add_to_knob)
    val links = LocalModLinks.current
    // Asked only where a panel offers modulation.
    val target = remember(field, links != null) { field?.takeIf { links != null }?.let { targetOfField(it) } }
    var modulating by remember { mutableStateOf(false) }
    val modulate: (() -> Unit)? =
        if (links != null && !locked && target?.let { it in links.offered } == true) {
            { if (links.allowed) modulating = true else links.onLocked() }
        } else {
            null
        }
    val modulateLabel = stringResource(R.string.modulation_modulate)
    Column(Modifier.alpha(if (locked) LOCKED_ALPHA else 1f)) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = 32.dp)
                    .pointerInput(label, locked, reset, knobSlot) {
                        detectTapGestures(
                            onDoubleTap = { if (!locked) reset?.invoke() },
                            onLongPress = { knobSlot?.open() },
                        )
                    }
                    // Merged, so the row is one TalkBack stop ("Name, value") that can carry the actions;
                    // the ⋮ inside keeps its own stop, being clickable.
                    .semantics(mergeDescendants = true) {
                        val actions =
                            listOfNotNull(
                                reset?.takeIf { !locked }?.let { action ->
                                    CustomAccessibilityAction(resetLabel) { true.also { action() } }
                                },
                                knobSlot?.let { slot -> CustomAccessibilityAction(knobLabel) { true.also { slot.open() } } },
                                modulate?.let { action -> CustomAccessibilityAction(modulateLabel) { true.also { action() } } },
                            )
                        if (actions.isNotEmpty()) customActions = actions
                    },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(name, style = MaterialTheme.typography.bodyMedium)
            KeptMark(label)
            KnobMark(knobSlot)
            ModMark(target)
            Spacer(Modifier.weight(1f))
            Text(shown, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            if (!locked) RowMenu(name, label, reset, onModulate = modulate, onAddToKnob = knobSlot?.let { slot -> slot::open })
        }
        LineSlider(
            value = value,
            onValueChange = { v ->
                if (locked && before == null) {
                    before = value
                    history.trying = true
                }
                onChange(v)
            },
            valueRange = range,
            steps = steps,
            onValueChangeFinished =
                if (locked || before != null) {
                    {
                        before?.let(onChange)
                        before = null
                        history.trying = false
                        lock.onLocked()
                    }
                } else {
                    null
                },
            // A thumb at 0 sits in the back-gesture strip; without the exclusion a drag from it leaves the screen.
            modifier =
                Modifier.fillMaxWidth().heightIn(min = GeodeSpacing.TouchTarget).systemGestureExclusion().semantics {
                    contentDescription = sliderLabel
                    stateDescription = shown
                },
        )
    }
    knobSlot?.let { AddToKnobHost(it, name) }
    if (modulating && links != null && target != null) ModulateDialog(name, target, links) { modulating = false }
}

/**
 * A [LabeledSlider] for the scene param named [name]: the value is [params]'s, the range the schema's
 * ([ControlRange.of], with its few UI caps), Reset goes to [SceneParams.DEFAULT]'s, and a move hands
 * [onChange] the params with that one changed. The row keeps only what is UI, its label and where
 * it sits; no slider writes a range of its own (#346).
 */
@Composable
internal fun LabeledSlider(
    label: String,
    params: SceneParams,
    name: String,
    display: String = label,
    scope: ParamScope = ParamScope.of(label),
    unit: Int = ParamsNative.PARAM_UNIT_OWN,
    steps: Int = 0,
    onChange: (SceneParams) -> Unit,
) {
    LabeledSlider(
        label = label,
        value = params[name],
        range = ControlRange.of(name),
        display = display,
        scope = scope,
        default = SceneParams.DEFAULT[name],
        unit = unit,
        steps = steps,
        field = name,
    ) { onChange(params.with(name, it)) }
}

/** A [LabeledIntSlider] for the whole-number scene param named [name], as the [LabeledSlider] above. */
@Composable
internal fun LabeledIntSlider(
    label: String,
    params: SceneParams,
    name: String,
    display: String = label,
    scope: ParamScope = ParamScope.of(label),
    onChange: (SceneParams) -> Unit,
) {
    val range = ControlRange.of(name)
    LabeledIntSlider(label, params.int(name), range.start.toInt()..range.endInclusive.toInt(), display, scope) {
        onChange(params.with(name, it.toFloat()))
    }
}

@Composable
internal fun CheckRow(
    label: String,
    checked: Boolean,
    display: String = label,
    scope: ParamScope = ParamScope.of(label),
    onChange: (Boolean) -> Unit,
) {
    if (!visible(label, scope, display)) return
    ProGated(label, display, if (checked) "On" else "Off") {
        val proLocked = LocalLockedByPro.current
        // The whole row toggles, so TalkBack reads the label with the box and a tap on the text works.
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .toggleable(value = checked, enabled = !proLocked, role = Role.Checkbox, onValueChange = onChange),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            // With no onCheckedChange the box drops Material's padding and sat flush against its
            // label; the row is the 48 dp target, the gap is Material's checkbox-to-label spacing.
            Checkbox(checked = checked, onCheckedChange = null, enabled = !proLocked)
            Text(display, Modifier.padding(start = GeodeSpacing.M), style = MaterialTheme.typography.bodyMedium)
            KeptMark(label)
            Spacer(Modifier.weight(1f))
            if (!proLocked) RowMenu(display, label, onReset = null)
        }
    }
}

@Composable
internal fun LabeledIntSlider(
    label: String,
    value: Int,
    range: IntRange,
    display: String = label,
    scope: ParamScope = ParamScope.of(label),
    onChange: (Int) -> Unit,
) {
    if (!visible(label, scope, display)) return
    ProGated(label, display, "$value") {
        Column(Modifier.padding(vertical = GeodeSpacing.XXS)) {
            ControlLabelRow(panelFormat("customize_label_value", display, "$value"), label)
            LineSlider(
                value = value.toFloat(),
                onValueChange = { onChange(ParamsNative.sliderIntValue(it, range.first, range.last)) },
                valueRange = range.first.toFloat()..range.last.toFloat(),
                steps = ParamsNative.sliderIntSteps(range.first, range.last),
                enabled = !LocalLockedByPro.current,
                modifier =
                    Modifier.fillMaxWidth().systemGestureExclusion().semantics {
                        contentDescription = display
                        stateDescription = "$value"
                    },
            )
        }
    }
}

@Composable
internal fun CardSubHeader(title: String) {
    if (!sectionVisible()) return
    Text(
        title,
        modifier = Modifier.padding(top = GeodeSpacing.S, bottom = GeodeSpacing.XXS).semantics { heading() },
        style = MaterialTheme.typography.labelLarge,
        color = accentTextColor(),
    )
}

/** Wraps a tab's content in the scene + search context every control reads. */
@Composable
internal fun ParamSurface(
    sceneId: String,
    query: String,
    content: @Composable () -> Unit,
) = CompositionLocalProvider(
    LocalSceneId provides sceneId,
    LocalParamQuery provides query,
    content = content,
)
