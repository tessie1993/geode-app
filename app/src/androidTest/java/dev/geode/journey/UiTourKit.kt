package dev.geode.journey

import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.PointF
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.SurfaceControl
import android.view.inspector.WindowInspector
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ComposeTimeoutException
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.core.app.ApplicationProvider
import androidx.test.espresso.AppNotIdleException
import androidx.test.espresso.IdlingResourceTimeoutException
import androidx.test.ext.junit.rules.ActivityScenarioRule
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.runner.lifecycle.ActivityLifecycleMonitorRegistry
import androidx.test.runner.lifecycle.Stage
import androidx.test.services.storage.TestStorage
import dev.geode.data.GeodePrefsFiles
import dev.geode.ui.GeodeGameActivity
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.CountDownLatch
import java.util.concurrent.ExecutionException
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException
import java.util.concurrent.atomic.AtomicReference

/** The compose rule every tour case runs under. */
typealias TourRule = AndroidComposeTestRule<ActivityScenarioRule<GeodeGameActivity>, GeodeGameActivity>

/**
 * One tour case's walk: numbered screenshots, best-effort steps and the report rows that say what
 * each step expected and what it saw.
 *
 * Every step is best-effort by design. The tour exists to put the real UI in front of a design
 * audit, so a control that is missing, renamed or unreachable is a finding to write down, not a
 * reason to stop: a tour that dies at step 5 shows five screens. [step] catches the failure,
 * records it, still takes the screenshot (which usually shows why) and carries on. Only three
 * things end a case: the app crashing (the instrumentation process dies with it, and Orchestrator
 * reports it), the activity never coming up ([requireShell]) and a wait on the main thread that
 * never returns ([TourStuck], or the case's time limit in [UiTourTest]).
 *
 * Files go through [TestStorage] under `ui-tour/<config>/`: they survive Orchestrator's
 * clearPackageData, and the workflow pulls `/sdcard/googletest/test_outputfiles/ui-tour` after
 * each run. Each case writes its own `report-<NNN>-<area>.json` and `.md`, rewritten after every
 * row so a case that crashes halfway still leaves the rows it got to; the workflow merges them
 * into `ui-tour-report.md` and `ui-tour-report.json` next to the screenshots.
 */
class UiTour(
    val compose: TourRule,
    private val setup: TourSetup,
) {
    val config: TourConfig get() = setup.config
    private val case: TourCase get() = setup.case
    private val storage = TestStorage()
    private val rows = JSONArray()
    private var shots = 0
    private var device: JSONObject = JSONObject()

    /** What the last screenshot's accessibility tree held that a user can act on but not hear. */
    private var lastUnlabeled: List<String> = emptyList()
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val dir: String get() = "ui-tour/${config.id}"
    private val reportName: String get() = "report-%03d-%s".format(case.index * CASE_STRIDE, case.area)

    /** The window, in screen pixels, as the gestures and the insets are measured. */
    var window: TourWindow = TourWindow.EMPTY
        private set

    // -- steps -------------------------------------------------------------------------------

    /**
     * Runs [block], screenshots the result and records a row. [block] may return a String, what
     * it observed, which goes in the row; anything else (Unit, a Boolean) leaves the screenshot
     * to say it. Never throws, except for the errors no test survives (out of memory, an
     * interrupt, [TourStuck]).
     */
    fun step(
        area: String,
        name: String,
        expected: String = "",
        block: () -> Any? = { null },
    ): Boolean {
        val started = SystemClock.uptimeMillis()
        val result = attempt(block)
        val shot = screenshot(area, name)
        row(
            area = area,
            step = name,
            shots = listOfNotNull(shot),
            expected = expected,
            observed = (result.getOrNull() as? String).orEmpty(),
            error = result.exceptionOrNull()?.let(::describe),
            ms = SystemClock.uptimeMillis() - started,
        )
        if (result.isFailure) ensureForeground()
        return result.isSuccess
    }

    /** A step that is all screenshot. */
    fun shot(
        area: String,
        name: String,
    ) = step(area, name)

    /**
     * The activity's first frame. The one step that may fail the case: with no shell there is no
     * tour, and a run that says "all steps failed" would hide that the app never started.
     */
    fun requireShell(
        area: String,
        what: SemanticsMatcher,
    ) {
        val up = step(area, "launch", "the app's first screen") { compose.awaitNode(what) }
        measureWindow()
        writeReport()
        check(up) { "the activity never came up (no node with ${what.description})" }
    }

    /** One report row; [step] and the gesture runner both write through it. */
    fun row(
        area: String,
        step: String,
        shots: List<String>,
        expected: String,
        observed: String,
        error: String? = null,
        ms: Long = 0L,
        extra: JSONObject? = null,
    ) {
        val row =
            JSONObject()
                .put("config", config.id)
                .put("case", case.area)
                .put("area", area)
                .put("step", step)
                .put("screenshots", JSONArray(shots))
                .put("expected", expected)
                .put("observed", observed)
                .put("error", error ?: JSONObject.NULL)
                .put("ms", ms)
                .put("unlabeledInteractive", JSONArray(lastUnlabeled))
        extra?.keys()?.forEach { key -> row.put(key, extra.get(key)) }
        rows.put(row)
        Log.i(TAG, "${config.id} $area/$step: ${error ?: observed.ifEmpty { "ok" }}")
        writeReport()
    }

    /**
     * The next numbered screenshot, or null when the device would not give one, with the
     * accessibility tree of the same moment beside it as `<name>.layout.json` ([UiTourLayout]).
     *
     * Compose is idled first, then a fixed beat follows. That beat is not waiting on Compose (the
     * compose-ui-testing guidance is right that a sleep is the wrong way to wait for it): it is
     * the GL thread's next frame and the compositor, which Compose's idling cannot see, and the
     * screenshot is of what the compositor shows. The app's own windows are waited for ([awaitOnScreen]).
     */
    fun screenshot(
        area: String,
        name: String,
    ): String? {
        bounded("waiting for Compose to idle") { idle() }
        bounded("waiting for a drawn frame") { awaitOnScreen() }
        SystemClock.sleep(SHOT_SETTLE_MS)
        val n = case.index * CASE_STRIDE + shots++
        val base = "%03d_%s_%s_%s_%s".format(n, slug(area), slug(name), config.orientationTag, config.fontTag)
        val layout = bounded("reading the accessibility tree") { attempt { UiTourLayout.dump() } }.getOrNull()
        lastUnlabeled = layout?.unlabeled.orEmpty()
        layout?.let { dump ->
            runCatching {
                storage.openOutputFile("$dir/$base.layout.json").use { it.write(dump.nodes.toString(1).toByteArray()) }
            }
        }
        val bitmap = bounded("taking the screenshot") { runCatching { TourDevice.automation.takeScreenshot() } }.getOrNull() ?: return null
        return runCatching {
            storage.openOutputFile("$dir/$base.png").use { bitmap.compress(Bitmap.CompressFormat.PNG, PNG_QUALITY, it) }
            "$base.png"
        }.getOrNull().also { bitmap.recycle() }
    }

    /**
     * Has every window of the app draw once more, and waits until the compositor has those frames. The software
     * GPU can be seconds behind Compose, and a screenshot taken before it caught up shows the screen before.
     */
    private fun awaitOnScreen() {
        val drawn = AtomicReference(CountDownLatch(0))
        InstrumentationRegistry.getInstrumentation().runOnMainSync {
            val windows = WindowInspector.getGlobalWindowViews().filter { it.isShown && it.rootSurfaceControl != null }
            val latch = CountDownLatch(windows.size)
            for (window in windows) {
                val frame = SurfaceControl.Transaction().addTransactionCommittedListener(Runnable::run, latch::countDown)
                if (window.rootSurfaceControl?.applyTransactionOnDraw(frame) != true) latch.countDown()
                window.invalidate()
            }
            drawn.set(latch)
        }
        if (!drawn.get().await(ON_SCREEN_LIMIT_MS, TimeUnit.MILLISECONDS)) {
            Log.w(TAG, "${config.id} ${case.area}: no new frame on screen in $ON_SCREEN_LIMIT_MS ms, the next screenshot may be old")
        }
    }

    /**
     * Polls [state] until it differs from [before] (then once more after [settleMs], so a change
     * still landing, such as the style saved through `VizStateStore`'s 400 ms window, is caught),
     * or until [timeoutMs]. A bounded wait on a real condition rather than a fixed sleep.
     */
    fun awaitChange(
        before: TourState,
        timeoutMs: Long,
        settleMs: Long,
    ): TourState {
        val deadline = SystemClock.uptimeMillis() + timeoutMs
        var now = state()
        while (now == before && SystemClock.uptimeMillis() < deadline) {
            pass(POLL_MS)
            now = state()
        }
        if (now != before) {
            pass(settleMs)
            now = state()
        }
        return now
    }

    /**
     * Lets [ms] go by for the app too. In a Compose test every `delay` and timeout of the screens runs on the test's own
     * clock, which stands still while the test sleeps: the wait for a second tap, the controls' fade and a tip's
     * seven seconds would never end.
     */
    fun pass(ms: Long) {
        SystemClock.sleep(ms)
        bounded("letting $ms ms pass") { compose.mainClock.advanceTimeBy(ms) }
    }

    /**
     * Waits for Compose, and ends the case ([AppCrashed]) when what comes back is the app's own exception. Compose hands
     * it over once, to whoever idles next, and the screens never change again; swallowed here, the rest of the tour
     * would tap at a dead picture, where on a phone the app has crashed. A wait that ran out, and a moment with no
     * window of the app's, are the tour's to live with.
     */
    private fun idle() {
        val thrown = runCatching { compose.waitForIdle() }.exceptionOrNull() ?: return
        val waitedInVain =
            thrown is ComposeTimeoutException ||
                thrown is IdlingResourceTimeoutException ||
                thrown is AppNotIdleException ||
                thrown.message.orEmpty().startsWith("No compose hierarchies found")
        if (waitedInVain) return
        Log.e(TAG, "${config.id} ${case.area}: the app threw", thrown)
        row(area = case.area, step = "crash", shots = emptyList(), expected = "no exception", observed = "", error = describe(thrown))
        throw AppCrashed(thrown)
    }

    // -- finding and touching things ---------------------------------------------------------

    /** Whether any node, any window, matches; false while no compose window is up at all. */
    fun has(matcher: SemanticsMatcher): Boolean = nodes(matcher).isNotEmpty()

    fun nodes(matcher: SemanticsMatcher): List<SemanticsNode> =
        bounded("reading the semantics tree") {
            idle()
            runCatching {
                compose.onAllNodes(matcher).fetchSemanticsNodes(atLeastOneRootRequired = false)
            }.getOrElse { emptyList() }
        }

    /** [has] polled for up to [timeoutMs]. */
    fun waitFor(
        matcher: SemanticsMatcher,
        timeoutMs: Long = FIND_TIMEOUT_MS,
    ): Boolean {
        val deadline = SystemClock.uptimeMillis() + timeoutMs
        while (SystemClock.uptimeMillis() < deadline) {
            if (has(matcher)) return true
            SystemClock.sleep(POLL_MS)
        }
        return has(matcher)
    }

    /**
     * Taps the first clickable node labelled [label] (text, else content description), the way
     * the journeys' `tap` does, but with the tour's shorter wait: a missing control costs the
     * tour [FIND_TIMEOUT_MS], not the journeys' 20 s, since the tour expects to meet some.
     */
    fun tap(label: String) = tap(hasText(label) or hasContentDescription(label))

    fun tap(what: SemanticsMatcher) {
        val matcher = what and hasClickAction() and isLaidOut
        // Each of these idles Compose on the main thread first, several times over while it looks for the node.
        bounded("scrolling to ${what.description}", TAP_LIMIT_MS) { compose.scrollLazyListsTo(matcher) }
        check(waitFor(matcher)) { "no clickable node with ${what.description}" }
        bounded("tapping ${what.description}", TAP_LIMIT_MS) {
            val node = compose.onAllNodes(matcher).onFirst()
            runCatching { node.performScrollTo() }
            // A strip still bringing its chosen chip into view can carry the wanted one off again.
            compose.scrollLazyListsTo(matcher)
            node.performClick()
            idle()
        }
    }

    /** Taps [label] if it is there; true when it was. For the optional bits of a screen. */
    fun tapIfPresent(label: String): Boolean = tapIfPresent(hasText(label) or hasContentDescription(label))

    fun tapIfPresent(what: SemanticsMatcher): Boolean = attempt { tap(what) }.isSuccess

    /**
     * Runs the TalkBack custom action [label] on the first node offering it: how the tour reaches
     * the visual's gestures as a TalkBack user does.
     */
    fun customAction(label: String): Boolean {
        val node = nodes(hasCustomAction(label)).firstOrNull() ?: return false
        val action = node.config.getOrNull(SemanticsActions.CustomActions)?.firstOrNull { it.label == label } ?: return false
        return bounded("running the action $label") {
            val done = compose.runOnUiThread { action.action() }
            idle()
            done
        }
    }

    /** The first matching node's bounds in its window, or null. */
    fun bounds(matcher: SemanticsMatcher): Rect? = nodes(matcher).firstOrNull()?.boundsInWindow

    /** A point of the window as fractions of its width and height. */
    fun at(
        fx: Float,
        fy: Float,
    ) = PointF(window.width * fx, window.height * fy)

    /**
     * A swipe up the page: scrolls the list under it down by about half a page. On its side the phone has the visual in
     * the middle, where a swipe up opens full screen, and the page on the right.
     */
    fun scrollDown() {
        val onItsSide = window.width > window.height
        // On its side a page scrolls at the right. A sheet or dialog lies in the middle, its buttons at the foot:
        // a swipe beside it closes it, and one on the buttons moves nothing.
        if (onItsSide && compose.onAllNodes(isRoot()).fetchSemanticsNodes().size > 1) {
            UiTourTouch.swipe(at(0.5f, SHEET_SCROLL_FROM), at(0.5f, SHEET_SCROLL_TO))
        } else {
            val x = if (onItsSide) 0.85f else 0.5f
            UiTourTouch.swipe(at(x, SCROLL_FROM), at(x, SCROLL_TO))
        }
    }

    /**
     * Screenshots a scrolling screen a page at a time: [step] for its top, then up to [pages]
     * swipes, stopping early once a swipe changes nothing (the bottom of the list).
     */
    fun pages(
        area: String,
        name: String,
        pages: Int = DEFAULT_PAGES,
    ) {
        shot(area, name)
        var last = fingerprint()
        for (i in 1..pages) {
            val moved =
                attempt {
                    scrollDown()
                    val now = fingerprint()
                    (now != last).also { last = now }
                }.getOrDefault(false)
            if (!moved) break
            shot(area, "$name-scroll$i")
        }
    }

    /** Back, then a moment for the screen it lands on. */
    fun back() {
        UiTourTouch.back()
        bounded("waiting for Compose to idle") { idle() }
        SystemClock.sleep(SHORT_SETTLE_MS)
    }

    /**
     * Puts the app back in front after a step left it (an edge swipe that went home, a PiP
     * window, a back that finished it). The intent equals the one ActivityScenario launched
     * with: the scenario ignores an activity whose intent differs, so any other intent leaves
     * the instance (singleTask keeps it, or a new one after a finish) untracked and never
     * closed. A notification shade left open is closed first.
     */
    fun ensureForeground() {
        if (resumedActivity() != null) return
        TourDevice.shell("cmd statusbar collapse")
        SystemClock.sleep(SHORT_SETTLE_MS)
        if (resumedActivity() != null) return
        val intent =
            Intent
                .makeMainActivity(ComponentName(context, GeodeGameActivity::class.java))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        runCatching { context.startActivity(intent) }
        SystemClock.sleep(FOREGROUND_SETTLE_MS)
    }

    fun resumedActivity(): Activity? =
        bounded("asking the main thread for the resumed activity") {
            onMain {
                ActivityLifecycleMonitorRegistry.getInstance().getActivitiesInStage(Stage.RESUMED).firstOrNull()
            }
        }

    /**
     * Runs [block], a wait on the app's main thread, on a thread of its own for at most
     * [limitMs]. These waits (Compose's idling, the semantics tree, the activity
     * monitor) hand work to the main thread and wait for it with no limit, so they never return
     * once that thread stops: Espresso's idling timeout runs on the main thread too. Run out, the
     * case ends here with a report row and a [TourStuck] saying where the wait and the main thread
     * stood, rather than holding the case until its limit.
     */
    private fun <T> bounded(
        what: String,
        limitMs: Long = MAIN_THREAD_LIMIT_MS,
        block: () -> T,
    ): T {
        val task = FutureTask(block)
        val waiter = Thread(task, "UiTour: $what").apply { isDaemon = true }
        waiter.start()
        return try {
            task.get(limitMs, TimeUnit.MILLISECONDS)
        } catch (e: ExecutionException) {
            throw e.cause ?: e
        } catch (e: TimeoutException) {
            val stuck = TourStuck(what, waiter.stackTrace, Looper.getMainLooper().thread.stackTrace)
            Log.e(TAG, "${config.id} ${case.area}: ${stuck.message}", stuck)
            row(area = case.area, step = "stuck", shots = emptyList(), expected = "$what returns", observed = "", error = describe(stuck))
            throw stuck
        }
    }

    /** Which window has input focus, reduced to who has it: app, shade, home, or the raw line. */
    fun focus(): String {
        val line =
            TourDevice
                .shell("dumpsys window")
                .lineSequence()
                .firstOrNull { "mCurrentFocus" in it }
                ?.trim()
                .orEmpty()
        return when {
            context.packageName in line -> "app"
            "NotificationShade" in line || "StatusBar" in line -> "shade"
            "launcher" in line.lowercase() -> "home"
            line.isEmpty() -> "unknown"
            else -> line
        }
    }

    // -- the screen and its insets -----------------------------------------------------------

    /**
     * Reads the window size and its insets from the activity's root view: the system gesture
     * insets (where Android owns a swipe: back at the sides, home at the bottom, the shade at the
     * top), the mandatory ones (which no app can opt out of), the tappable element (where a tap
     * lands on the system bars), their union `safeGestures`, the drawing insets and the root's
     * gesture exclusion rects. Also written into the report's device block.
     */
    fun measureWindow() {
        val activity = runCatching { compose.activity }.getOrNull() ?: return
        window =
            runCatching {
                onMain {
                    val view = activity.window.decorView
                    val insets = ViewCompat.getRootWindowInsets(view)
                    val loc = IntArray(2).also(view::getLocationOnScreen)
                    TourWindow(
                        width = view.width,
                        height = view.height,
                        left = loc[0],
                        top = loc[1],
                        density = view.resources.displayMetrics.density,
                        gestures = insets?.getInsets(WindowInsetsCompat.Type.systemGestures()) ?: Insets.NONE,
                        mandatory = insets?.getInsets(WindowInsetsCompat.Type.mandatorySystemGestures()) ?: Insets.NONE,
                        tappable = insets?.getInsets(WindowInsetsCompat.Type.tappableElement()) ?: Insets.NONE,
                        bars = insets?.getInsets(WindowInsetsCompat.Type.systemBars()) ?: Insets.NONE,
                        cutout = insets?.getInsets(WindowInsetsCompat.Type.displayCutout()) ?: Insets.NONE,
                        ime = insets?.getInsets(WindowInsetsCompat.Type.ime()) ?: Insets.NONE,
                        exclusions = ViewCompat.getSystemGestureExclusionRects(view).map { it.flattenToString() },
                    )
                }
            }.getOrDefault(TourWindow.EMPTY)
        device =
            window
                .toJson()
                .put("navigationMode", TourDevice.shell("settings get secure navigation_mode").trim())
                .put("fontScaleSetting", TourDevice.shell("settings get system font_scale").trim())
                .put("orientation", config.orientationTag)
                .put("fontScale", config.fontScale.toDouble())
        writeReport()
    }

    // -- what the app shows ------------------------------------------------------------------

    /** What the tour can read about the app's state at this moment, for before/after rows. */
    fun state(): TourState {
        val selected =
            nodes(SemanticsMatcher.expectValue(SemanticsProperties.Selected, true)).mapNotNull { node ->
                val text = node.config.getOrNull(SemanticsProperties.Text)?.joinToString(" ") { it.text }
                val said = node.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString(" ")
                text?.takeIf { it.isNotBlank() } ?: said
            }
        val live = vizPrefs().getString(LIVE_STATE_KEY, null)
        return TourState(
            options = has(hasContentDescription(FULL_SCREEN) and hasClickAction()),
            quickSettings = has(hasText(QUICK_SETTINGS_TITLE)),
            macros = has(hasContentDescription(MACROS_EDIT)),
            paywall = has(hasText(PAYWALL_RESTORE)),
            chromeAwake = has(hasContentDescription(LEAVE_FULL_SCREEN) and hasClickAction()),
            miniPlayer = has(hasClickLabel(MINI_PLAYER_OPEN)),
            recording = has(hasContentDescription(STOP_RECORDING)),
            recordSaveAsked = has(hasText(RECORD_SAVE_TITLE)),
            selected = selected.sorted(),
            sceneId = live?.let { SCENE_ID.find(it)?.groupValues?.get(1) },
            paramsHash = live?.replace(SCENE_ID, "")?.hashCode() ?: 0,
            resumed = resumedActivity() != null,
        )
    }

    private fun vizPrefs() = context.getSharedPreferences(GeodePrefsFiles.VIZ, Context.MODE_PRIVATE)

    /** Texts and positions of what is on screen: equal before and after a swipe means it moved nothing. */
    private fun fingerprint(): String =
        nodes(SemanticsMatcher("any node") { true })
            .take(FINGERPRINT_NODES)
            .joinToString("|") { node ->
                val text =
                    node.config
                        .getOrNull(SemanticsProperties.Text)
                        ?.joinToString { it.text }
                        .orEmpty()
                "$text@${node.boundsInWindow.top.toInt()}"
            }

    private fun writeReport() {
        val json =
            JSONObject()
                .put("config", config.id)
                .put("case", case.area)
                .put("caseIndex", case.index)
                .put("device", device)
                .put("rows", rows)
        runCatching {
            storage.openOutputFile("$dir/$reportName.json").use { it.write(json.toString(2).toByteArray()) }
            storage.openOutputFile("$dir/$reportName.md").use { it.write(markdown().toByteArray()) }
        }.onFailure { Log.w(TAG, "report not written", it) }
    }

    private fun markdown(): String =
        buildString {
            appendLine("## ${config.id} · ${case.area}")
            appendLine()
            appendLine("Device: `$device`")
            appendLine()
            appendLine("✅ the step ran; ❌ it could not be done (see error). Unlabeled: actionable nodes TalkBack cannot name.")
            appendLine()
            appendLine("| | step | screenshots | expected | observed | inset collision | unlabeled | error |")
            appendLine("|---|---|---|---|---|---|---|---|")
            for (i in 0 until rows.length()) {
                val r = rows.getJSONObject(i)
                val files = r.getJSONArray("screenshots")
                val shotsCell = (0 until files.length()).joinToString(" ") { "[${files.getString(it)}](${files.getString(it)})" }
                val cells =
                    listOf(
                        if (r.isNull("error")) "✅" else "❌",
                        "${r.getString("area")}/${r.getString("step")}",
                        shotsCell,
                        r.getString("expected"),
                        r.getString("observed"),
                        r.optString("insetCollision", ""),
                        r
                            .optJSONArray("unlabeledInteractive")
                            ?.join("; ")
                            ?.replace("\"", "")
                            .orEmpty(),
                        if (r.isNull("error")) "" else r.getString("error"),
                    )
                appendLine(cells.joinToString(" | ", "| ", " |") { cell(it) })
            }
        }

    private fun cell(text: String) = text.replace("|", "\\|").replace("\n", " ")

    companion object {
        const val TAG = "UiTour"

        /** A case's screenshots number from `index * CASE_STRIDE`. */
        const val CASE_STRIDE = 100

        // Labels the state reads, as the app's strings have them (res/values). A rename shows up
        // as a state that never changes, which the report makes plain.
        const val FULL_SCREEN = "Full screen"
        const val LEAVE_FULL_SCREEN = "Leave full screen"
        const val TOGGLE_FULL_SCREEN = "Full screen on or off"
        const val QUICK_SETTINGS_TITLE = "Auto & screen settings"
        const val MACROS_EDIT = "Edit and make knobs"
        const val PAYWALL_RESTORE = "Restore purchase"
        const val PAYWALL_CLOSE = "Close"
        const val MINI_PLAYER_OPEN = "Open Player"
        const val STOP_RECORDING = "Stop"
        const val RECORD_SAVE_TITLE = "Where should recordings be saved?"
        const val LIVE_STATE_KEY = "live_state"
        private val SCENE_ID = Regex("\"sceneId\"\\s*:\\s*\"([^\"]*)\"")

        const val FIND_TIMEOUT_MS = 6_000L
        private const val POLL_MS = 100L
        private const val SHOT_SETTLE_MS = 500L

        /** How long a screenshot waits for the frame it is to show. */
        private const val ON_SCREEN_LIMIT_MS = 30_000L
        const val SHORT_SETTLE_MS = 600L
        private const val FOREGROUND_SETTLE_MS = 3_000L

        /**
         * Over Espresso's own limit for an app that never idles (its master idling policy, 60 s),
         * so while the main thread runs Espresso gives up first and the step records that; only a
         * main thread that has stopped reaches this one.
         */
        private const val MAIN_THREAD_LIMIT_MS = 90_000L

        /** A tap idles Compose several times (up to 60 s each at Espresso's limit) around its search and its click. */
        private const val TAP_LIMIT_MS = 300_000L

        private const val PNG_QUALITY = 100
        private const val DEFAULT_PAGES = 4
        private const val FINGERPRINT_NODES = 40
        private const val SCROLL_FROM = 0.72f
        private const val SCROLL_TO = 0.40f
        private const val SHEET_SCROLL_FROM = 0.62f
        private const val SHEET_SCROLL_TO = 0.30f
    }
}

/**
 * Runs [block], keeping its failure as a value. The errors no code survives (out of memory, a
 * stack overflow, an interrupt from the case's time limit) are rethrown rather than written into a
 * report the process may not live to save, and so are [TourStuck] and [AppCrashed], which end the case.
 */
fun <T> attempt(block: () -> T): Result<T> =
    runCatching(block).onFailure {
        if (it is VirtualMachineError || it is InterruptedException || it is TourStuck || it is AppCrashed) throw it
    }

/**
 * A wait on the app's main thread that did not return ([UiTour]'s bounded waits). Its stack is
 * where the wait stood; its message says where the main thread stood, which tells a deadlock
 * from a busy loop.
 */
class TourStuck(
    what: String,
    waiting: Array<StackTraceElement>,
    main: Array<StackTraceElement>,
) : AssertionError("$what did not return; main thread at ${main.take(MAIN_FRAMES).joinToString(" < ")}") {
    init {
        stackTrace = waiting
    }

    private companion object {
        const val MAIN_FRAMES = 8
    }
}

/** An exception of the app's own code, met while waiting for its screens. On a phone it ends the app. */
class AppCrashed(
    cause: Throwable,
) : AssertionError("the app threw ${describe(cause)}", cause)

/** A failure as one report cell: its type and the first line of its message. */
fun describe(error: Throwable): String {
    val message =
        error.message
            ?.lineSequence()
            ?.firstOrNull()
            .orEmpty()
    return "${error.javaClass.simpleName}: $message".trimEnd(' ', ':')
}

/** A file-name-safe form of a step's name. */
fun slug(text: String): String =
    text
        .lowercase()
        .replace(Regex("[^a-z0-9]+"), "-")
        .trim('-')
        .ifEmpty { "step" }

/** Matches a node offering the TalkBack custom action [label]. */
fun hasCustomAction(label: String): SemanticsMatcher =
    SemanticsMatcher("has custom action \"$label\"") { node ->
        node.config.getOrNull(SemanticsActions.CustomActions)?.any { it.label == label } == true
    }

/** Matches a node whose click TalkBack names [label]: the mini player, which has a title of its own as its text. */
fun hasClickLabel(label: String): SemanticsMatcher =
    SemanticsMatcher("click is labelled \"$label\"") { node ->
        node.config.getOrNull(SemanticsActions.OnClick)?.label == label
    }

/** The window the tour measured, in pixels, with its insets. */
data class TourWindow(
    val width: Int,
    val height: Int,
    val left: Int,
    val top: Int,
    val density: Float,
    val gestures: Insets,
    val mandatory: Insets,
    val tappable: Insets,
    val bars: Insets,
    val cutout: Insets,
    val ime: Insets,
    /** The root view's own system-gesture exclusion rects (`View.setSystemGestureExclusionRects`). */
    val exclusions: List<String>,
) {
    /**
     * Compose's `WindowInsets.safeGestures`: system gestures, mandatory gestures and the tappable
     * element together, the strips where an app gesture can clash with the system. The insets
     * guidance (the edge-to-edge skill, and "About window insets" on developer.android.com) names
     * it as the one to keep app gestures out of, so the report judges collisions against it as
     * well as against the `systemGestures` the detector actually uses.
     */
    val safeGestures: Insets get() = Insets.max(Insets.max(gestures, mandatory), tappable)

    /** Compose's `WindowInsets.safeDrawing`: system bars, cutout and keyboard together. */
    val safeDrawing: Insets get() = Insets.max(Insets.max(bars, cutout), ime)

    /** Whether [p] (window pixels) lies in a system gesture strip, and which: "left", "top", … */
    fun gestureEdge(p: PointF): String? = edge(p, gestures)

    fun mandatoryEdge(p: PointF): String? = edge(p, mandatory)

    fun safeGesturesEdge(p: PointF): String? = edge(p, safeGestures)

    private fun edge(
        p: PointF,
        insets: Insets,
    ): String? =
        when {
            p.x < insets.left -> "left"
            p.x > width - insets.right -> "right"
            p.y < insets.top -> "top"
            p.y > height - insets.bottom -> "bottom"
            else -> null
        }

    fun toJson(): JSONObject =
        JSONObject()
            .put("widthPx", width)
            .put("heightPx", height)
            .put("windowLeftPx", left)
            .put("windowTopPx", top)
            .put("density", density.toDouble())
            .put("systemGestures", insetsJson(gestures))
            .put("mandatorySystemGestures", insetsJson(mandatory))
            .put("tappableElement", insetsJson(tappable))
            .put("systemBars", insetsJson(bars))
            .put("displayCutout", insetsJson(cutout))
            .put("ime", insetsJson(ime))
            .put("safeGestures", insetsJson(safeGestures))
            .put("safeDrawing", insetsJson(safeDrawing))
            .put("systemGestureExclusionRects", JSONArray(exclusions))

    private fun insetsJson(i: Insets) =
        JSONObject()
            .put("left", i.left)
            .put("top", i.top)
            .put("right", i.right)
            .put("bottom", i.bottom)

    companion object {
        val EMPTY =
            TourWindow(0, 0, 0, 0, 1f, Insets.NONE, Insets.NONE, Insets.NONE, Insets.NONE, Insets.NONE, Insets.NONE, emptyList())
    }
}

/**
 * The app's state as the tour can read it from outside: the semantics tree (which overlay is up,
 * whether the options are up, which tab is selected) and the style on screen from the live state the
 * app saves (`geode-viz`, `live_state`), since the visual itself says nothing to semantics.
 */
data class TourState(
    /** The visual with its options around it, not alone on the screen. */
    val options: Boolean,
    val quickSettings: Boolean,
    val macros: Boolean,
    val paywall: Boolean,
    val chromeAwake: Boolean,
    val miniPlayer: Boolean,
    val recording: Boolean,
    val recordSaveAsked: Boolean,
    val selected: List<String>,
    val sceneId: String?,
    val paramsHash: Int,
    val resumed: Boolean,
) {
    /** Everything that differs from [before], in words, for the report's observed column. */
    fun changesFrom(before: TourState): List<String> =
        buildList {
            if (options != before.options) add(if (options) "options shown" else "options hidden")
            if (quickSettings != before.quickSettings) add(if (quickSettings) "quick settings opened" else "quick settings closed")
            if (macros != before.macros) add(if (macros) "macros drawer opened" else "macros drawer closed")
            if (paywall != before.paywall) add(if (paywall) "paywall opened" else "paywall closed")
            if (chromeAwake != before.chromeAwake) add(if (chromeAwake) "chrome woke" else "chrome slept")
            if (miniPlayer != before.miniPlayer) add(if (miniPlayer) "mini player shown" else "mini player hidden")
            if (recording != before.recording) add(if (recording) "recording started" else "recording stopped")
            if (recordSaveAsked && !before.recordSaveAsked) add("asked where recordings go")
            if (selected != before.selected) add("selected ${before.selected}→$selected")
            if (sceneId != before.sceneId) add("style ${before.sceneId}→$sceneId")
            if (sceneId == before.sceneId && paramsHash != before.paramsHash) add("look's params changed")
            if (resumed != before.resumed) add(if (resumed) "app came back" else "app left the foreground")
        }

    fun summary(): String =
        listOfNotNull(
            "options".takeIf { options },
            "quick settings".takeIf { quickSettings },
            "macros".takeIf { macros },
            "paywall".takeIf { paywall },
            "chrome awake".takeIf { chromeAwake },
            "mini player".takeIf { miniPlayer },
            "recording".takeIf { recording },
            "style=$sceneId",
            "selected=$selected",
        ).joinToString(", ")
}
