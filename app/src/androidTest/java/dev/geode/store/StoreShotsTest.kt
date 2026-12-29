package dev.geode.store

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.LargeTest
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import dev.geode.journey.awaitEmptyPlayer
import dev.geode.journey.awaitNode
import dev.geode.journey.tap
import dev.geode.ui.GeodeGameActivity
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.runner.RunWith

/**
 * The Play Store screenshot set: eight captures of the real app, a real style reacting to music
 * that is really playing, taken by the system compositor. Not a check and not a mock-up: a tool
 * that needs a device, like the thumbnail renderer and the UI tour it is built on.
 *
 * Skipped unless the instrumentation argument `storeshots=1` is set, so the ordinary emulator job
 * never pays for it. `.github/workflows/store-assets.yml` sets it and runs the class once per
 * screen (`storeForm=phone|phone-land|tablet7|tablet10`, sized there with `wm size`), which gives
 * Play's phone, 7-inch and 10-inch sets from one emulator.
 *
 * One test per capture: Orchestrator runs each on a fresh install, so a capture starts from a
 * known app (the style its [StoreShot] names, nothing left open by the capture before it) and a
 * crash costs one file. The set is the free app: every style here is one a free user keeps, and
 * where a list shows Pro badges, that is what a free user sees.
 *
 * Labels are the app's English strings, matched as the journeys match them.
 */
@LargeTest
@HiltAndroidTest
@RunWith(AndroidJUnit4::class)
class StoreShotsTest {
    private val hilt = HiltAndroidRule(this)
    private val setup = StoreSetup(gateArg = "storeshots")
    private val compose = createAndroidComposeRule<GeodeGameActivity>()

    @get:Rule
    val rules: RuleChain = RuleChain.outerRule(hilt).around(setup).around(compose)

    private val stage by lazy { StoreStage(compose, setup) }

    @After
    fun release() = stage.release()

    /** The app's first style, alone on the screen: the picture the listing leads with. */
    @Test
    @StoreShot(index = 1, name = "visual-neon-chrome-sea")
    fun visualFirstStyle() = visualAlone()

    /** Styles: every family's pictures under the running visual. */
    @Test
    @StoreShot(index = 2, name = "styles")
    fun styles() = visualsPage(STYLES)

    @Test
    @StoreShot(index = 3, name = "visual-glass-orb", styleId = GLASS_ORB)
    fun visualGlassOrb() = visualAlone()

    /** Customize: the categories a look is shaped with. */
    @Test
    @StoreShot(index = 4, name = "customize", styleId = ARBOR)
    fun customize() = visualsPage(CUSTOMIZE)

    @Test
    @StoreShot(index = 5, name = "visual-terrain", styleId = TERRAIN)
    fun visualTerrain() = visualAlone()

    /** The music player, a track playing. */
    @Test
    @StoreShot(index = 6, name = "player", director = true)
    fun player() {
        compose.awaitEmptyPlayer()
        stage.playGroove()
        // The page follows the player a moment later, and on the 10-inch screen later than the warm-up.
        compose.awaitNode(hasText(DemoGroove.TITLE), PAGE_FOLLOWS_MS)
        stage.warmUp()
        stage.shot()
    }

    /** Studio › Render: the song playing as the source of a video. */
    @Test
    @StoreShot(index = 7, name = "studio-render", styleId = CHRYSANTHEMUM)
    fun studioRender() {
        compose.awaitEmptyPlayer()
        stage.playGroove()
        compose.tap(STUDIO)
        // The Render tab, not the Render button below the page that shares its name.
        runCatching { compose.tap(hasText(RENDER) and SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected)) }
        stage.warmUp(PAGE_SETTLE_MS)
        stage.shot()
    }

    /** Presets: the saved and bundled looks. On the first style, the one free style that has bundled presets. */
    @Test
    @StoreShot(index = 8, name = "presets")
    fun presets() = visualsPage(PRESETS)

    private fun visualAlone() {
        compose.awaitEmptyPlayer()
        stage.playGroove()
        stage.openVisuals()
        stage.visualAlone()
        stage.warmUp()
        stage.shot()
    }

    /** A page of the options, with the visual running over (or beside) it. */
    private fun visualsPage(tab: String) {
        compose.awaitEmptyPlayer()
        stage.playGroove()
        stage.openVisuals()
        // Looks opens on Styles; a tap there only adds waiting while the software renderer is busy.
        if (tab != STYLES) openTab(tab)
        stage.warmUp()
        stage.shot()
    }

    /** A tap while the busy emulator still lays Looks out can miss, and the picture then shows Styles: tap until the tab is on. */
    private fun openTab(tab: String) {
        val on = hasText(tab) and SemanticsMatcher.expectValue(SemanticsProperties.Selected, true)
        repeat(TAB_TAPS - 1) {
            compose.tap(tab)
            if (runCatching { compose.awaitNode(on, TAB_OPENS_MS) }.isSuccess) return
        }
        compose.tap(tab)
        compose.awaitNode(on)
    }

    private companion object {
        const val STYLES = "Styles"
        const val CUSTOMIZE = "Customize"
        const val PRESETS = "Presets"
        const val STUDIO = "Studio"
        const val RENDER = "Render"

        // Family openers, the free style of each family (core/viz/Catalogue, pro/FreeTier).
        const val TERRAIN = "terra_ridge"
        const val GLASS_ORB = "glass_orb"
        const val ARBOR = "arbor_grove"
        const val CHRYSANTHEMUM = "chrys_bloom"

        const val PAGE_SETTLE_MS = 2_000L
        const val PAGE_FOLLOWS_MS = 90_000L
        const val TAB_OPENS_MS = 8_000L
        const val TAB_TAPS = 3
    }
}
