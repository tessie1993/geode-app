package dev.geode.store

import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.LargeTest
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import dev.geode.journey.awaitEmptyPlayer
import dev.geode.ui.GeodeGameActivity
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.runner.RunWith

/**
 * Raw clips for the promo video: the screen recorded (`screenrecord`) while one style runs full
 * screen on the demo groove. The clips show Pro (the owner's rule, 2026-11-11: screenshots free,
 * recordings Pro), so the app is seeded as a Pro owner and every style here is one only Pro
 * unlocks; a video cut from them has to label them Pro. One clip per
 * style rather than one long take, because a clip per test keeps what the emulator did not lose.
 *
 * Skipped unless `storereel=1`; `storeReelSeconds` sets each clip's length (default
 * [DEFAULT_SECONDS]; `screenrecord` stops at 180). These are material, not the video: the CI
 * emulator renders in software and has no audio device, so a clip is silent and well below the
 * frame rate of a phone.
 */
@LargeTest
@HiltAndroidTest
@RunWith(AndroidJUnit4::class)
class StoreReelTest {
    private val hilt = HiltAndroidRule(this)
    private val setup = StoreSetup(gateArg = "storereel", pro = true)
    private val compose = createAndroidComposeRule<GeodeGameActivity>()

    @get:Rule
    val rules: RuleChain = RuleChain.outerRule(hilt).around(setup).around(compose)

    private val stage by lazy { StoreStage(compose, setup) }

    @After
    fun release() = stage.release()

    @Test
    @StoreShot(index = 1, name = "black-hole", styleId = "black_hole")
    fun blackHole() = clip()

    @Test
    @StoreShot(index = 2, name = "nebula-pulsar", styleId = "nebula_pulsar")
    fun nebulaPulsar() = clip()

    @Test
    @StoreShot(index = 3, name = "terrain-volcano", styleId = "terra_volcano")
    fun terrainVolcano() = clip()

    @Test
    @StoreShot(index = 4, name = "mandelbox-cathedral", styleId = "mandelbox_cathedral")
    fun mandelboxCathedral() = clip()

    private fun clip() {
        compose.awaitEmptyPlayer()
        stage.playGroove()
        stage.openVisuals()
        stage.visualAlone()
        val seconds =
            storeArgs()
                .getString(SECONDS_ARG)
                ?.toIntOrNull()
                ?.coerceIn(MIN_SECONDS, MAX_SECONDS)
                ?: DEFAULT_SECONDS
        stage.record(seconds)
    }

    private companion object {
        const val SECONDS_ARG = "storeReelSeconds"
        const val DEFAULT_SECONDS = 20
        const val MIN_SECONDS = 5
        const val MAX_SECONDS = 180
    }
}
