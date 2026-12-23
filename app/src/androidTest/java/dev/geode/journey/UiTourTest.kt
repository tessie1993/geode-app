package dev.geode.journey

import android.Manifest
import android.app.PictureInPictureParams
import android.graphics.PointF
import android.os.SystemClock
import android.view.KeyEvent
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.isSelected
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.media3.common.Player
import androidx.media3.session.MediaBrowser
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.LargeTest
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import dev.geode.ui.GeodeGameActivity
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.rules.Timeout
import org.junit.runner.RunWith
import java.util.concurrent.TimeUnit

/**
 * The UI tour: walks every screen, sheet, page and gesture of the app on the emulator and leaves
 * numbered screenshots plus a report of what each step expected and saw, for a design audit to
 * read without a device. Not a check: nothing here asserts that the UI is right, only that the
 * app came up and did not crash (see [UiTour] for why every step is best-effort).
 *
 * Skipped unless the instrumentation argument `uitour=1` is set, so the ordinary emulator job
 * in android.yml, which runs this whole package, never pays for it; `.github/workflows/ui-tour.yml`
 * sets it and runs the class once per [TourConfig] (`uitourConfig=portrait|landscape|font`).
 *
 * One test per area, not one long walk, because Orchestrator runs each test in its own process
 * on a fresh install: a crash in Studio cannot take the Settings screenshots with it, and each
 * area starts from the state it is about ([TourCase]: the safety notice, the tour pointers, a
 * free user, a Pro one). The cases' screenshots still sort in walk order (`NNN_` from the case's
 * index).
 *
 * Labels are the app's English strings as a user reads them, matched the way the journeys match
 * them (text, else content description). Where a control has neither, the tour cannot reach it
 * and its row says so: that is a TalkBack finding in its own right.
 */
@LargeTest
@HiltAndroidTest
@RunWith(AndroidJUnit4::class)
class UiTourTest {
    private val setup = TourSetup()
    private val compose = createAndroidComposeRule<GeodeGameActivity>()

    /**
     * Each case gets [CASE_LIMIT_MINUTES], so a case that never returns fails alone (with the
     * stuck thread's stack as its failure) and Orchestrator goes on to the config's other cases;
     * without it one hang held the font config until the job's limit (#1420). Inside [setup], so
     * the device config is still put back after a case that ran out of time.
     */
    private val limit: Timeout =
        Timeout
            .builder()
            .withTimeout(CASE_LIMIT_MINUTES, TimeUnit.MINUTES)
            .withLookingForStuckThread(true)
            .build()

    @get:Rule
    val rules: RuleChain =
        RuleChain
            .outerRule(HiltAndroidRule(this))
            .around(setup)
            .around(limit)
            .around(compose)

    private val tour by lazy { UiTour(compose, setup) }
    private var browser: MediaBrowser? = null

    /**
     * Stops the player and closes the app before the compose rule ends ([closeApp]).
     */
    @After
    fun release() {
        browser?.let { b -> runCatching { b.stopAndRelease() } }
        TestTrack.removeFromLibrary()
        compose.closeApp()
    }

    // -- cases -------------------------------------------------------------------------------

    @Test
    @TourCase(index = 1, area = "first-run", onboarded = false)
    fun firstRun() {
        tour.requireShell("first-run", hasText(SAFETY_TITLE))
        tour.pages("first-run", "safety-notice", pages = 3)
        tour.step("first-run", "acknowledge", "the shell opens, with the tour's first step and its Skip") {
            tour.tap(SAFETY_ACK)
            "tour up: ${tour.waitFor(hasText(TOUR_SKIP_ALL))}"
        }
        tour.step("first-run", "skip-tour", "the shell, with one line on where the tour is kept and no Pro offer") {
            tour.tap(TOUR_SKIP_ALL)
            "note up: ${tour.waitFor(hasText(TOUR_OK), POINTER_WAIT_MS)}"
        }
    }

    /**
     * A user past the safety notice who has not seen the tour: the first steps (a song, then
     * the Player and its visual), Looks' pointer, the Customize and Studio pointers
     * the first time each is on screen, then a replay from Settings › Tutorials.
     */
    @Test
    @TourCase(index = 2, area = "pointers", tutorialSeen = false)
    fun tourPointers() {
        tour.requireShell("pointers", hasText(TOUR_SKIP_ALL))
        tour.shot("pointers", "start")
        // Library's own ask for access would hold the tour back until it is answered.
        grantMusic()
        tour.step("pointers", "start-open-library", "Library, and the tour waiting for a song") {
            tour.tapIfPresent(TOUR_OPEN_LIBRARY)
            null
        }
        tour.step("pointers", "start-play", "a song playing; the tour points at the mini player") {
            val played = playTone()
            "$played; pointer up: ${tour.waitFor(hasText(TOUR_OPEN_PLAYER))}"
        }
        // By its text: the mini player behind the card has the same words as its spoken label.
        tour.step("pointers", "start-open-player", "the Player, and a pointer at the visual") { tour.tap(hasText(TOUR_OPEN_PLAYER)) }
        walkPointers("pointers", "player")
        tour.step("pointers", "open-looks", "Looks' pointer, first time") { tour.tap(VISUALS) }
        walkPointers("pointers", "visuals")
        tour.step("pointers", "open-customize", "Customize's pointers, first time") { tour.tap(CUSTOMIZE) }
        walkPointers("pointers", "customize")
        tour.step("pointers", "open-studio", "Studio's pointers, first time") { tour.tap(STUDIO) }
        walkPointers("pointers", "studio")
        tour.step("pointers", "settings-tutorials", "Settings › Tutorials, every chapter ticked") {
            openSettings()
            openTutorials()
            null
        }
        tour.pages("pointers", "tutorials-list", pages = 2)
        tour.step("pointers", "replay-customize", "the Customize chapter replays on Looks") {
            tour.tap(chapterRow(CUSTOMIZE))
            null
        }
        walkPointers("pointers", "replay-customize")
        tour.step("pointers", "replay-skip", "a replay skipped from its first pointer leaves Studio's page alone") {
            openSettings()
            openTutorials()
            tour.tap(chapterRow(STUDIO))
            tour.waitFor(hasText(TOUR_SKIP) and hasClickAction(), POINTER_WAIT_MS)
            tour.tap(TOUR_SKIP)
            "pointer gone: ${!tour.has(hasText(TOUR_SKIP))}"
        }
    }

    @Test
    @TourCase(index = 3, area = "player-library")
    fun playerAndLibrary() {
        tour.requireShell("player", hasText(EMPTY_PLAYER))
        tour.pages("player", "empty", pages = 2)
        tour.step("player", "more-menu", "the ⋮ menu: search, sources, sleep, Settings") { tour.tap(MORE) }
        closeSheet()

        TestTrack.addToLibrary(TONE_SECONDS)
        tour.step("library", "open", "the music-access rationale (permission not granted yet)") { tour.tap(LIBRARY) }
        tour.step("library", "allow-music", "Android's permission dialog over the app") { tour.tap(ALLOW_MUSIC) }
        tour.step("library", "granted", "the library, with one song") {
            grantMusic()
            tour.back()
            tour.tap(VISUALS)
            tour.tap(LIBRARY)
            null
        }
        for (tab in LIBRARY_TABS) {
            tour.step("library", "page-${slug(tab)}", "the $tab page") { tour.tap(tab) }
            if (!tour.tapIfPresent(LIBRARY_BACK)) tour.tapIfPresent(ALL_CATEGORIES)
        }
        tour.step("library", "search", "the search field with a query typed") {
            // Now and then the keyboard leaves as soon as the words are set, and Back does nothing after; the log says why.
            tour.resumedActivity()?.let { onMain { logFocusMoves(it, "SearchKeyboard") } }
            tour.tapIfPresent(SEARCH)
            compose.onAllNodes(hasSetTextAction()).onFirst().setTextWithoutKeyboard("tone")
            null
        }
        for (i in 1..MAX_SEARCH_BACKS) if (tour.waitFor(hasSetTextAction(), POINTER_WAIT_MS)) tour.back()

        tour.step("player", "playing", "the Player with the test tone playing") {
            val played = playTone()
            tour.tapIfPresent(hasClickLabel(UiTour.MINI_PLAYER_OPEN))
            played
        }
        tour.pages("player", "playing-scroll", pages = 3)
        tour.step("player", "up-next", "the page of what plays next") { tour.tap(UP_NEXT) }
        tour.step("player", "queue-save-dialog", "the save-as-playlist dialog") { tour.tap(SAVE_AS_PLAYLIST) }
        closeSheet()
        tour.back()
        tour.shot("player", "up-next-left")
    }

    /** Looks as a free user: full screen and back, every page, the overlays and back's order. */
    @Test
    @TourCase(index = 4, area = "visuals")
    fun visuals() {
        tour.requireShell("visuals", hasText(EMPTY_PLAYER))
        tour.step("visuals", "open", "Looks, its visual over (or beside) the options") {
            playTone()
            tour.tap(VISUALS)
            tour.waitFor(hasContentDescription(LIVE_VISUAL))
            tour.state().summary()
        }
        tour.measureWindow()
        fullScreen()
        styles()
        customizeFree()
        presets()
        backOrder()
        overlays()
    }

    /** Customize as a Pro user, so every group's controls are live rather than the paywall. */
    @Test
    @TourCase(index = 5, area = "customize", pro = true)
    fun customize() {
        tour.requireShell("customize", hasText(EMPTY_PLAYER))
        tour.step("customize", "open", "Customize") {
            tour.tap(VISUALS)
            tour.tap(CUSTOMIZE)
            tour.state().summary()
        }
        for ((tab, groups) in CUSTOMIZE_TABS) {
            tour.step("customize", "tab-${slug(tab)}", "the $tab tab, its Basics open and its groups folded") { tour.tap(tab) }
            for (group in groups) {
                tour.step("customize", "${slug(tab)}-${slug(group)}", "$tab › $group opens and stays open") { tour.tap(group) }
                tour.pages("customize", "${slug(tab)}-${slug(group)}-body", pages = 2)
            }
            if (groups.isEmpty()) continue
            tour.step("customize", "${slug(tab)}-collapse-all", "Collapse all closes $tab's groups") {
                tour.tap(MORE)
                tour.tap(COLLAPSE_ALL)
            }
        }
    }

    /**
     * Every gesture on the visual as a free user, then the mini player's own gestures, then the
     * edge-started variants, last because an edge swipe can send the app home.
     */
    @Test
    @TourCase(index = 6, area = "gestures")
    fun gestures() {
        tour.requireShell("gestures", hasText(EMPTY_PLAYER))
        openStageWithTone("gestures")
        for (g in tour.visualGestures()) {
            if (g.name == "swirl") undoingTheRandomLook("gesture", g) else tour.runGesture("gesture", g) { tour.stageBaseline() }
        }
        miniPlayerGestures()
        for (g in tour.edgeGestures()) tour.runGesture("edge", g) { tour.stageBaseline() }
    }

    /**
     * Two circles deal a style at random, and some take the software GPU ten seconds and more a frame: kept, the look
     * decides by chance whether the steps after it can run. So its Undo is tapped, which wants a check of its own.
     */
    private fun undoingTheRandomLook(
        area: String,
        swirl: TourGesture,
    ) {
        tour.stageBaseline()
        val before = tour.state().sceneId
        tour.runGesture(area, swirl) {}
        tour.step(area, "swirl-undo", "Undo brings the look before the circles back") {
            val dealt = tour.state()
            tour.tap("Undo")
            val now = tour.awaitChange(dealt, UNDO_WAIT_MS, UNDO_SETTLE_MS)
            check(now.sceneId != dealt.sceneId || now.paramsHash != dealt.paramsHash) { "the look stayed ${dealt.sceneId}" }
            // No style is saved before the first change, so there may be none to compare with.
            check(before == null || now.sceneId == before) { "back to ${now.sceneId}, not $before" }
            "style ${dealt.sceneId}→${now.sceneId}"
        }
    }

    /** The Pro side of the gestures (a hold records, two circles randomize), then PiP. */
    @Test
    @TourCase(index = 7, area = "gestures-pro", pro = true)
    fun gesturesProAndPip() {
        tour.requireShell("gestures-pro", hasText(EMPTY_PLAYER))
        openStageWithTone("gestures-pro")
        val wanted = setOf("hold", "swirl")
        for (g in tour.visualGestures().filter { it.name in wanted }) {
            if (g.name == "swirl") {
                undoingTheRandomLook("gesture-pro", g)
            } else {
                tour.runGesture("gesture-pro", g) { tour.stageBaseline() }
                // The hold starts a recording; the first stop saves it and asks where recordings go.
                tour.step("gesture-pro", "stop-recording", "the recording stops and is saved") {
                    tour.tapIfPresent(UiTour.STOP_RECORDING)
                    tour.state().summary()
                }
                tour.pages("gesture-pro", "record-save-sheet", pages = 1)
            }
        }
        pictureInPicture()
    }

    @Test
    @TourCase(index = 8, area = "studio")
    fun studio() {
        tour.requireShell("studio", hasText(EMPTY_PLAYER))
        tour.step("studio", "open", "Studio › Render, the song playing as its source") {
            playTone()
            tour.tap(STUDIO)
            tour.tapIfPresent(studioTab(RENDER))
            null
        }
        tour.pages("studio", "render", pages = 5)
        // The options before the sources: a batch source hides the length and the place to save.
        tour.step("studio", "more-options", "the folded options open") { tour.tap(MORE_OPTIONS) }
        for (option in RENDER_OPTIONS) {
            tour.step("studio", "option-${slug(option)}", "$option chosen or opened") { tour.tap(option) }
            closeSheet()
        }
        tour.step("studio", "loop-start", "the loop's own start button, reached by scrolling") {
            tour.tap(LOOP)
            compose.onNodeWithText("Render loop").performScrollTo().assertIsDisplayed()
            null
        }
        closeSheet()
        tour.step("studio", "source-menu", "the source sheet: which song, which look") { tour.tap(CHANGE_SOURCE) }
        closeSheet()
        for (scope in RENDER_SCOPES) {
            tour.step("studio", "source-${slug(scope)}", "$scope: its picker, or the source row naming it") {
                tour.tap(CHANGE_SOURCE)
                tour.tap(scope)
                null
            }
            closeSheet()
        }
        tour.step("studio", "my-videos", "My videos, empty") { tour.tap(studioTab(MY_VIDEOS)) }
    }

    /** Back, only while a sheet or menu is over the page: with none open, back leaves the page, and then the app. */
    private fun closeSheet() {
        if (compose.onAllNodes(isRoot()).fetchSemanticsNodes().size > 1) tour.back()
    }

    /**
     * Every Settings group (the list of groups, each its own page since the Settings rebuild),
     * scrolled to its end, with the dialogs and drill-ins under it, then back to the list; then Go Pro.
     */
    @Test
    @TourCase(index = 9, area = "settings")
    fun settings() {
        tour.requireShell("settings", hasText(EMPTY_PLAYER))
        tour.step("settings", "open", "Settings, the Go Pro row on top") { openSettings() }
        for (tab in SETTINGS_TABS) {
            tour.step("settings", "tab-${slug(tab)}", "the $tab tab") { tour.tap(settingsTab(tab)) }
            tour.pages("settings", slug(tab), pages = 5)
            settingsDrillIns(tab)
            tour.tapIfPresent(SETTINGS_BACK)
        }
        tour.step("settings", "go-pro", "the paywall from Settings' Go Pro row") {
            tour.tap(GO_PRO)
            "paywall=${tour.waitFor(hasText(UiTour.PAYWALL_RESTORE))}"
        }
        tour.pages("settings", "paywall", pages = 4)
        tour.step("settings", "paywall-close", "the paywall closes") { tour.tap(UiTour.PAYWALL_CLOSE) }
    }

    /** The pages that slide sideways, by finger, and that a slider or a fader on one of them keeps its own drag. */
    @Test
    @TourCase(index = 10, area = "pages")
    fun pages() {
        tour.requireShell("pages", hasText(EMPTY_PLAYER))
        tour.step("pages", "playing", "the Player on Now playing, the test tone in it") { holdTone() }
        tour.pages("pages", "now-playing", pages = 2)
        swipePage("player-to-up-next", "Up next, with the tone in it", from = NOW_PLAYING, to = UP_NEXT)
        swipePage("player-to-sound", "Sound", from = UP_NEXT, to = SOUND)
        // Off, the faders are dimmed and do not move.
        tour.step("pages", "equalizer-on", "the equalizer is on") { tour.tap(hasContentDescription(EQUALIZER)) }
        dragControl("fader", "the first band goes down and Sound stays", hasSpokenName(BAND)) { PointF(0f, FADER_DP * dp()) }
        dragControl("fader-sideways", "a drag across the bands moves none of them", hasSpokenName(BAND)) { PointF(SWIPE_PX * dp(), 0f) }
        tour.step("pages", "sound-again", "Sound, wherever that drag led") { openPage(SOUND) }
        tour.pages("pages", "sound", pages = 2)
        tour.step("pages", "back-to-the-song", "one back from Sound is Now playing, not Up next") {
            tour.back()
            openPages()
        }
        tour.step("pages", "looks", "Looks on Styles") {
            tour.tap(VISUALS)
            tour.tap(STYLES)
            openPages()
        }
        swipePage("looks-to-customize", "Customize", from = STYLES, to = CUSTOMIZE, at = lowOnThePage())
        tour.step("pages", "back-to-styles", "one back from Customize is Styles") {
            tour.back()
            check(isOpen(STYLES)) { "back went to ${openPages()}" }
        }
        tour.step("pages", "customize", "Customize by its name") { openPage(CUSTOMIZE) }
        dragControl("slider", "the first slider turns up and Customize stays", IS_SLIDER) { box -> PointF(box.width / 4f, 0f) }
        // By its name: Customize is sliders and strips from top to bottom, and each keeps its own drag.
        tour.step("pages", "presets", "Presets") { openPage(PRESETS) }
        tour.pages("pages", "presets", pages = 2)
    }

    /** Every theme on the real screens: its card in Settings chosen, then the Player and Customize in it. */
    @Test
    @TourCase(index = 11, area = "themes")
    fun themes() {
        tour.requireShell("themes", hasText(EMPTY_PLAYER))
        holdTone()
        for (theme in THEMES) {
            tour.step("themes", "${slug(theme)}-chosen", "Settings › Appearance, $theme chosen") {
                openSettings()
                tour.tapIfPresent(settingsTab(APPEARANCE))
                tour.tap(theme)
                openPages()
            }
            tour.step("themes", "${slug(theme)}-player", "the Player in $theme") { tour.tap(barTab(PLAYER)) }
            tour.step("themes", "${slug(theme)}-sound", "Sound in $theme") { openPage(SOUND) }
            tour.step("themes", "${slug(theme)}-looks", "Customize in $theme") {
                tour.tap(VISUALS)
                openPage(CUSTOMIZE)
            }
            tour.step("themes", "${slug(theme)}-presets", "Presets in $theme") { openPage(PRESETS) }
        }
    }

    /** Taps the page called [label] and waits until it has come to rest: its name is lit before the page is there. */
    private fun openPage(label: String) {
        tour.tap(studioTab(label))
        tour.pass(PAGE_SETTLE_MS)
        check(isOpen(label)) { "still on another page" }
    }

    private fun isOpen(label: String) = tour.waitFor(hasText(label) and isSelected())

    /**
     * A finger drawn to the left on the page called [from] brings [to]. It is drawn just under the pages' names, or [at] a
     * share of the window's height where a strip lies under the names: a strip keeps its own drag.
     */
    private fun swipePage(
        step: String,
        expected: String,
        from: String,
        to: String,
        at: Float? = null,
    ) {
        tour.step("pages", step, expected) {
            val name = checkNotNull(tour.bounds(studioTab(from))) { "no page called $from" }
            val y = at?.let { it * tour.window.height } ?: (name.bottom + UNDER_NAMES_DP * dp())
            UiTourTouch.swipe(PointF(tour.window.width * 0.9f, y), PointF(tour.window.width * 0.6f, y))
            tour.pass(PAGE_SETTLE_MS)
            check(isOpen(to)) { "the swipe left it on ${openPages()}" }
            openPages()
        }
    }

    /** Drags the first control matching [what] by the distance [by] gives for its bounds: what it said before and after. */
    private fun dragControl(
        step: String,
        expected: String,
        what: SemanticsMatcher,
        by: (Rect) -> PointF,
    ) {
        tour.step("pages", step, expected) {
            check(tour.waitFor(what)) { "nothing to drag" }
            val box = checkNotNull(tour.bounds(what))
            val before = reading(what)
            val move = by(box)
            UiTourTouch.swipe(PointF(box.center.x, box.center.y), PointF(box.center.x + move.x, box.center.y + move.y))
            tour.pass(UiTour.SHORT_SETTLE_MS)
            "from $before to ${reading(what)}; ${openPages()}"
        }
    }

    /** Where the first control matching [what] stands, as a share of its range. */
    private fun reading(what: SemanticsMatcher): Float? =
        tour
            .nodes(what)
            .firstOrNull()
            ?.config
            ?.getOrNull(SemanticsProperties.ProgressBarRangeInfo)
            ?.let { (it.current - it.range.start) / (it.range.endInclusive - it.range.start) }

    private fun openPages(): String = "open: ${tour.state().selected.joinToString()}"

    // -- Looks -------------------------------------------------------------------------------

    /** The visual alone and back, each way there is: the button, a double tap, back and TalkBack's action. */
    private fun fullScreen() {
        tour.step("full-screen", "button", "the visual alone, its controls over it") {
            tour.openFullScreen()
            tour.state().summary()
        }
        tour.step("full-screen", "back", "back shows the options again") {
            tour.back()
            tour.state().summary()
        }
        for (name in listOf("double-tap-in", "double-tap-out")) {
            tour.step("full-screen", name, "a double tap on the visual switches between the two") {
                val visual = checkNotNull(tour.bounds(hasContentDescription(LIVE_VISUAL))) { "no visual" }
                UiTourTouch.doubleTap(PointF(visual.center.x, visual.center.y))
                tour.pass(UiTour.SHORT_SETTLE_MS)
                tour.state().summary()
            }
        }
        for (name in listOf("action-in", "action-out")) {
            tour.step("full-screen", name, "TalkBack's ${UiTour.TOGGLE_FULL_SCREEN}") {
                tour.customAction(UiTour.TOGGLE_FULL_SCREEN)
                tour.state().summary()
            }
        }
    }

    /** Looks with its options, wherever the step before ended: a step that failed may have left it, or the app. */
    private fun looks() {
        tour.ensureForeground()
        closeSheet()
        // Full screen, its controls awake or asleep.
        if (!tour.state().options && tour.has(hasContentDescription(LIVE_VISUAL))) tour.back()
        if (!tour.state().options) tour.tapIfPresent(VISUALS)
    }

    private fun styles() {
        looks()
        tour.step("styles", "open", "the Styles list") {
            tour.tap(STYLES)
            null
        }
        tour.pages("styles", "list", pages = 3)
        tour.step("styles", "family-silk", "the Silk family's styles") { tour.tap(SILK) }
        tour.step("styles", "locked-style", "a Pro style plays while the paywall offers it") {
            tour.tap(LOCKED_STYLE)
            "paywall=${tour.waitFor(hasText(UiTour.PAYWALL_RESTORE))}"
        }
        tour.pages("styles", "paywall", pages = 4)
        tour.step("styles", "paywall-close", "the paywall closes and the style goes back") {
            tour.tap(UiTour.PAYWALL_CLOSE)
            tour.state().summary()
        }
        tour.step("styles", "shader-family", "a shader family's styles") {
            tour.tap(TREES)
        }
        tour.step("styles", "your-styles", "Your styles: on screen, favourites, recent") {
            tour.tap(YOUR_STYLES)
        }
        tour.step("styles", "row-menu", "a style's long-press menu") {
            // Your styles is empty on a new install.
            tour.tap(TREES)
            compose.onAllNodes(LONG_PRESSABLE).onFirst().performSemanticsAction(SemanticsActions.OnLongClick)
            null
        }
        closeSheet()
    }

    private fun customizeFree() {
        looks()
        tour.step("customize-free", "open", "Customize as a free user") {
            tour.tap(CUSTOMIZE)
            null
        }
        tour.pages("customize-free", "top", pages = 2)
        for (tab in CUSTOMIZE_TABS.keys) {
            tour.step("customize-free", "tab-${slug(tab)}", "the $tab tab") { tour.tap(tab) }
        }
        tour.step("customize-free", "pro-group", "a Pro group opens, its ♛ control offers the paywall") {
            tour.tap(COLOUR)
            tour.tap(YOUR_COLOURS)
            tour.tap(LOCKED_COLOURS)
            "paywall=${tour.waitFor(hasText(UiTour.PAYWALL_RESTORE))}"
        }
        tour.tapIfPresent(UiTour.PAYWALL_CLOSE)
        tour.step("customize-free", "free-group", "Quick knobs' Basics, free") {
            tour.tap(QUICK_KNOBS)
        }
    }

    private fun presets() {
        looks()
        tour.step("presets", "open", "the Presets list") { tour.tap(PRESETS) }
        // Before the scroll: the presets themselves are at the top, under them only styles to open.
        tour.step("presets", "row-sheet", "a preset's long-press sheet") {
            compose.onAllNodes(LONG_PRESSABLE).onFirst().performSemanticsAction(SemanticsActions.OnLongClick)
            null
        }
        closeSheet()
        tour.pages("presets", "list", pages = 3)
        tour.step("presets", "save-dialog", "Save as preset's dialog") { tour.tap(SAVE_AS_PRESET) }
        closeSheet()
    }

    /**
     * Back from the deepest point the walk reached (Presets, Customize
     * and Styles), one press at a time, recording where each lands: the route in reverse, then
     * Looks is left.
     */
    private fun backOrder() {
        for (i in 1..MAX_BACKS) {
            val pressed =
                tour.step("back", "press-$i", "one level up the route; Styles last, then Looks is left") {
                    val before = tour.state()
                    tour.back()
                    tour
                        .state()
                        .changesFrom(before)
                        .ifEmpty { listOf("nothing changed") }
                        .joinToString("; ")
                }
            if (!pressed || !tour.has(hasContentDescription(LIVE_VISUAL))) break
        }
        tour.ensureForeground()
        tour.tapIfPresent(VISUALS)
    }

    /** Auto & screen settings (in the ⋮ menu, a page of the options) and the Macros drawer (a swipe down). */
    private fun overlays() {
        tour.step("quick-settings", "open", "Auto & screen settings, from the ⋮ menu") {
            tour.tap(MORE)
            tour.tap(UiTour.QUICK_SETTINGS_TITLE)
            "open=${tour.waitFor(hasText(UiTour.QUICK_SETTINGS_TITLE))}"
        }
        tour.pages("quick-settings", "body", pages = 3)
        tour.back()
        tour.step("macros", "open", "the Macros drawer") {
            tour.stageBaseline()
            UiTourTouch.swipe(tour.at(0.5f, 0.24f), tour.at(0.5f, 0.6f))
            "open=${tour.waitFor(hasContentDescription(UiTour.MACROS_EDIT))}"
        }
        tour.step("macros", "edit", "its edit icon opens Customize's macros") { tour.tap(UiTour.MACROS_EDIT) }
        tour.back()
    }

    // -- gestures ----------------------------------------------------------------------------

    private fun openStageWithTone(area: String) {
        tour.step(area, "stage", "the visual alone, the tone playing, chrome asleep") {
            playTone()
            tour.tap(VISUALS)
            tour.waitFor(hasContentDescription(LIVE_VISUAL))
            tour.measureWindow()
            tour.stageBaseline()
            tour.state().summary()
        }
    }

    /** The mini player over the tab bar: a tap or a swipe up opens the Player, a swipe down does nothing. */
    private fun miniPlayerGestures() {
        val mini = hasClickLabel(UiTour.MINI_PLAYER_OPEN)
        val cases =
            listOf(
                Triple("tap", "Player opens") { c: PointF -> UiTourTouch.tap(c) },
                Triple("swipe-down", "nothing changes") { c: PointF -> UiTourTouch.swipe(c, PointF(c.x, c.y + SWIPE_PX * dp())) },
                Triple("swipe-up", "Player opens") { c: PointF -> UiTourTouch.swipe(c, PointF(c.x, c.y - SWIPE_PX * dp())) },
            )
        // Full screen has no tab bar and no mini player.
        if (tour.state().let { !it.options && !it.miniPlayer }) tour.back()
        for ((name, expected, drive) in cases) {
            tour.step("mini-player", name, expected) {
                tour.tapIfPresent(LIBRARY)
                check(tour.waitFor(mini)) { "no mini player" }
                val box = checkNotNull(tour.bounds(mini))
                val before = tour.state()
                drive(PointF(box.center.x, box.center.y))
                tour.pass(UiTour.SHORT_SETTLE_MS * 2)
                tour
                    .state()
                    .changesFrom(before)
                    .ifEmpty { listOf("nothing changed") }
                    .joinToString("; ")
            }
        }
        tour.step("mini-player", "back-to-looks", "Looks again") { tour.tap(VISUALS) }
    }

    /**
     * Picture-in-picture two ways: asked for directly, and the way the app enters it below
     * Android 12 (home while Looks plays, `onUserLeaveHint`). Each is followed by bringing the
     * app back, which a PiP window answers by expanding.
     */
    private fun pictureInPicture() {
        tour.step("pip", "enter", "the visual alone in a PiP window") {
            tour.stageBaseline()
            val activity = compose.activity
            val entered = onMain { activity.enterPictureInPictureMode(PictureInPictureParams.Builder().build()) }
            SystemClock.sleep(PIP_SETTLE_MS)
            "entered=$entered inPip=${onMain { activity.isInPictureInPictureMode }}"
        }
        tour.step("pip", "expand", "the app back at full size") {
            tour.ensureForeground()
            tour.state().summary()
        }
        tour.step("pip", "home-key", "home while Looks plays enters PiP by itself") {
            val activity = compose.activity
            UiTourTouch.key(KeyEvent.KEYCODE_HOME)
            SystemClock.sleep(PIP_SETTLE_MS)
            "inPip=${onMain { activity.isInPictureInPictureMode }} focus=${tour.focus()}"
        }
        tour.step("pip", "home-expand", "the app back at full size") {
            tour.ensureForeground()
            tour.state().summary()
        }
    }

    // -- helpers -----------------------------------------------------------------------------

    private fun settingsDrillIns(tab: String) {
        when (tab) {
            HELP_ABOUT -> aboutDialogs()
            EXPORT -> exportLink()
            else -> Unit
        }
    }

    /**
     * Settings › Backup, help & about › Tutorials: the tab if the list shows, then the section if
     * it is closed. The open sections are remembered, so a second visit may find it open already,
     * and a tap on its header then would close it.
     */
    private fun openTutorials() {
        tour.tapIfPresent(settingsTab(HELP_ABOUT))
        if (!tour.has(chapterRow(CUSTOMIZE))) tour.tap(TUTORIALS)
    }

    private fun aboutDialogs() {
        // Licences are in the About section below Backup, closed until opened.
        if (!tour.has(hasText(LICENSES) and hasClickAction())) tour.tapIfPresent(ABOUT_SECTION)
        tour.step("settings", "about-${slug(LICENSES)}", "the $LICENSES dialog") { tour.tap(LICENSES) }
        tour.pages("settings", "about-${slug(LICENSES)}-body", pages = 2)
        tour.tapIfPresent(CLOSE)
    }

    private fun exportLink() {
        tour.step("settings", "export-open-studio", "Settings › Export opens Studio › Render") { tour.tap(OPEN_STUDIO_RENDER) }
        tour.step("settings", "export-return", "back in Settings, Export group") {
            openSettings()
            tour.tapIfPresent(settingsTab(EXPORT))
            null
        }
    }

    /**
     * Steps through the tour pointers on screen: a screenshot of each, Next until Done. Gives up
     * quietly when no pointer is showing, since a screen may have queued none.
     */
    private fun walkPointers(
        area: String,
        name: String,
    ) {
        for (i in 1..MAX_POINTERS) {
            tour.shot(area, "$name-pointer$i")
            val next = hasText(TOUR_NEXT) and hasClickAction()
            val done = hasText(TOUR_DONE) and hasClickAction()
            val label =
                when {
                    tour.waitFor(next, POINTER_WAIT_MS) -> TOUR_NEXT
                    tour.has(done) -> TOUR_DONE
                    else -> null
                }
            if (label == null) return
            tour.step(area, "$name-pointer$i-${slug(label)}", "the next pointer, or the screen once done") {
                tour.tap(hasText(label))
                null
            }
            if (label == TOUR_DONE) return
        }
    }

    /** Settings, from the ⋮ menu of whatever screen is up. */
    private fun openSettings() {
        tour.tap(MORE)
        tour.tap(SETTINGS)
    }

    /**
     * The test tone through PlaybackService, on repeat, so the visual has something to hear and
     * the mini player something to show for the rest of the case.
     */
    private fun playTone(): String {
        val b = browser ?: connectBrowser().also { browser = it }
        val item = TestTrack.mediaItem(TestTrack.write(seconds = TONE_SECONDS))
        onMain {
            b.repeatMode = Player.REPEAT_MODE_ONE
            b.setMediaItem(item)
            b.prepare()
            b.play()
        }
        awaitMain("the tone to play") { b.isPlaying }
        return "tone playing"
    }

    /**
     * The tone loaded and paused. While it plays the clocks move twice a second, and on the emulator one frame can
     * take longer than that, so Compose is never idle and every step waits its limit out.
     */
    private fun holdTone(): String {
        playTone()
        onMain { checkNotNull(browser).pause() }
        awaitMain("the tone to pause") { browser?.isPlaying == false }
        return "tone loaded"
    }

    /** Music access, granted from the shell as a user who said yes would have. */
    private fun grantMusic() {
        TourDevice.shell("pm grant ${compose.activity.packageName} ${Manifest.permission.READ_MEDIA_AUDIO}")
    }

    private fun dp(): Float = tour.window.density

    /** On the grid of styles, under its strip of filters. On its side the phone has the mini player higher up. */
    private fun lowOnThePage() = if (tour.window.width > tour.window.height) 0.65f else 0.8f

    private fun navItem(label: String) = hasText(label) or hasContentDescription(label)

    /** A Studio tab, not the Render button below the stack that shares its name. */
    private fun studioTab(label: String) = hasText(label) and SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected)

    /** A name in the bar, not the choice of the same name in Settings (the screen the app opens on). */
    private fun barTab(label: String) =
        (hasText(label) or hasContentDescription(label)) and SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Tab)

    /** A tab in Settings' list, not a nav item of the same name (Library is both). */
    private fun settingsTab(label: String) = hasText(label) and !SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected)

    /** A Settings › Tutorials row (it carries a done / not done state), not the nav item of that name. */
    private fun chapterRow(label: String) = hasText(label) and SemanticsMatcher.keyIsDefined(SemanticsProperties.StateDescription)

    private companion object {
        /**
         * The visual a new install opens on takes over a second a frame on the emulator's software GPU, so a
         * gesture with its two screenshots takes over a minute: `gestures` was still in its last ones at 20 min
         * (Device check run 51252059140, landscape).
         */
        const val CASE_LIMIT_MINUTES = 40L

        // The app's English strings (res/values), as the user reads them.
        const val PLAYER = "Player"
        const val NOW_PLAYING = "Now playing"
        const val SOUND = "Sound"
        const val EQUALIZER = "Equalizer"
        const val APPEARANCE = "Appearance"
        val THEMES = listOf("Geode", "Hi-Fi", "Glass", "Vivid", "Luminous Black", "Calm")
        const val SAFETY_TITLE = "Before the visuals start"
        const val SAFETY_ACK = "I understand"
        const val EMPTY_PLAYER = "Pick something to play"
        const val LIBRARY = "Library"
        const val STUDIO = "Studio"
        const val SETTINGS = "Settings"
        const val MORE = "More"
        const val ALL_CATEGORIES = "All categories"
        const val LIBRARY_BACK = "Back"
        const val MORE_OPTIONS = "More options"
        const val ALLOW_MUSIC = "Allow music access"
        const val SEARCH = "Search"
        const val UP_NEXT = "Up next"
        const val SAVE_AS_PLAYLIST = "Save as playlist"
        const val STYLES = "Styles"
        const val CUSTOMIZE = "Customize"
        const val PRESETS = "Presets"
        const val YOUR_STYLES = "Your styles"
        const val SILK = "Silk"
        const val TREES = "Trees"
        const val LOCKED_STYLE = "Halvorsen Web"
        const val SAVE_AS_PRESET = "Save as preset"
        const val QUICK_KNOBS = "Quick knobs"
        const val COLOUR = "Colour"
        const val COLLAPSE_ALL = "Collapse all"
        const val YOUR_COLOURS = "Your colours"
        const val LOCKED_COLOURS = "Your colours, part of Pro"
        const val TOUR_NEXT = "Next"
        const val TOUR_DONE = "Done"
        const val TOUR_SKIP = "Skip"
        const val TOUR_SKIP_ALL = "Skip tour"
        const val TOUR_OK = "OK"
        const val TOUR_OPEN_LIBRARY = "Open Library"
        const val TOUR_OPEN_PLAYER = "Open Player"
        const val TUTORIALS = "Tutorials"
        const val RENDER = "Render"
        const val MY_VIDEOS = "My videos"
        const val HELP_ABOUT = "Backup, help & about"
        const val ABOUT_SECTION = "About"
        const val SETTINGS_BACK = "Back to Settings"
        const val EXPORT = "Export & recording"
        const val LICENSES = "Open source licenses"
        const val CLOSE = "Close"
        const val OPEN_STUDIO_RENDER = "Open Studio › Render"
        const val GO_PRO = "Go Pro"

        val LIBRARY_TABS = listOf("Tracks", "Albums", "Artists", "Folders", "Playlists", "Duplicates")

        /**
         * Settings' fourteen tabs in list order (`SettingsGroupKey`, 2026-11-11): the ten groups
         * before them were regrouped, Tutorials & help and Backup & about becoming one tab, and
         * Preferences added for small choices like the watermark.
         */
        val SETTINGS_TABS =
            listOf(
                "Playback",
                "Sound & equalizer",
                "Output & devices",
                "Library",
                "Auto Director & timer",
                "Mic & other apps",
                "Photosensitivity & motion",
                "Displays & casting",
                "Gestures & controls",
                "Appearance",
                "Performance",
                EXPORT,
                "Watermark & buttons",
                HELP_ABOUT,
            )

        /** Studio's source row: it shows the song, so only what its tap does names it. */
        val CHANGE_SOURCE =
            SemanticsMatcher("a tap that says 'Choose the song and the look'") {
                it.config.getOrNull(SemanticsActions.OnClick)?.label == "Choose the song and the look"
            }

        val RENDER_SCOPES = listOf("Play queue", "Choose a playlist…", "Choose tracks…")
        const val LOOP = "Loop ♛"
        val RENDER_OPTIONS =
            listOf("YouTube", "Part of it", "Whole track", LOOP, "Ask each time", "Videos library")

        /**
         * Customize's category tabs in order, each with the folded groups the walk opens under its open Basics: the
         * native map's sections (core/viz/panel/CustomizeMap) by their native titles. Style extras is left out: it
         * shows only on a style with an engine of its own.
         */
        val CUSTOMIZE_TABS =
            linkedMapOf(
                QUICK_KNOBS to listOf("Make your own knobs"),
                COLOUR to listOf(YOUR_COLOURS),
                "Music" to listOf("Bass, mids & highs", "What follows the music"),
                "Shape" to listOf("Form"),
                "Motion" to emptyList(),
                "Effects" to listOf("Transition detail"),
                "Camera" to emptyList(),
                "Dive" to emptyList(),
                "Liquid" to emptyList(),
                "Expert" to listOf("Second style on top"),
            )

        val IS_SLIDER =
            SemanticsMatcher.keyIsDefined(SemanticsActions.SetProgress) and
                SemanticsMatcher.keyIsDefined(SemanticsProperties.ProgressBarRangeInfo)

        /** A band of the equalizer, as the device names it: "60 Hz", "14 kHz". */
        const val BAND = "Hz"

        /** A slider whose spoken name has [part] in it. */
        fun hasSpokenName(part: String) = IS_SLIDER and hasContentDescription(part, substring = true)

        val LONG_PRESSABLE = SemanticsMatcher.keyIsDefined(SemanticsActions.OnLongClick)

        const val TONE_SECONDS = 60.0
        const val MAX_BACKS = 8

        /** The keyboard, the words typed, the search. */
        const val MAX_SEARCH_BACKS = 3
        const val MAX_POINTERS = 6
        const val POINTER_WAIT_MS = 3_000L
        const val UNDO_WAIT_MS = 60_000L
        const val UNDO_SETTLE_MS = 1_000L
        const val PIP_SETTLE_MS = 2_500L
        const val SWIPE_PX = 120f
        const val FADER_DP = 40f
        const val UNDER_NAMES_DP = 26f

        /** A page slides in over several frames, each of them slow on the emulator. */
        const val PAGE_SETTLE_MS = 3_000L
    }
}
