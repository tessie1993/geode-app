package dev.geode.data

import android.content.Context
import android.content.SharedPreferences
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class PerformanceStoreTest {
    private lateinit var context: Context

    @Before
    fun setUp() {
        context = ApplicationProvider.getApplicationContext()
    }

    @Test
    fun aStoredRateIsReadAsStored() {
        val prefs = prefs("performance-stored-fps")
        prefs
            .edit()
            .putInt(PerformanceStore.KEY_RESOLUTION, 900)
            .putInt(PerformanceStore.KEY_FPS, 120)
            .putFloat(PerformanceStore.KEY_MARCH, 0.75f)
            .putBoolean(PerformanceStore.KEY_POST_FX, true)
            .commit()
        val bridge = FakeBridge()

        val loaded = store(prefs, bridge).settings.value

        assertEquals(PerformanceSettings(900, 120, 0.75f, true), loaded)
        assertEquals(120, bridge.sent.single().fpsCap)
    }

    @Test
    fun aRateTheLockOverwroteComesBackAsItsPresets() {
        val prefs = prefs("performance-locked-fps")
        prefs
            .edit()
            .putInt(PerformanceStore.KEY_RESOLUTION, 900)
            .putInt(PerformanceStore.RETIRED_FPS_CAP, 30)
            .putFloat(PerformanceStore.KEY_MARCH, 0.75f)
            .putBoolean(PerformanceStore.KEY_POST_FX, true)
            .commit()

        val loaded = store(prefs, FakeBridge()).settings.value

        assertEquals(60, loaded.fpsCap)
        assertEquals(60, prefs.getInt(PerformanceStore.KEY_FPS, -1))
        assertFalse(prefs.contains(PerformanceStore.RETIRED_FPS_CAP))
    }

    @Test
    fun aLockedSaverInstallStaysAtThirty() {
        val prefs = prefs("performance-locked-saver")
        prefs
            .edit()
            .putInt(PerformanceStore.KEY_RESOLUTION, 540)
            .putInt(PerformanceStore.RETIRED_FPS_CAP, 30)
            .putFloat(PerformanceStore.KEY_MARCH, 0.5f)
            .putBoolean(PerformanceStore.KEY_POST_FX, false)
            .commit()

        assertEquals(30, store(prefs, FakeBridge()).settings.value.fpsCap)
    }

    @Test
    fun aLockedCustomInstallTakesTheDefaultRate() {
        val prefs = prefs("performance-locked-custom")
        prefs
            .edit()
            .putInt(PerformanceStore.KEY_RESOLUTION, 720)
            .putInt(PerformanceStore.RETIRED_FPS_CAP, 30)
            .putFloat(PerformanceStore.KEY_MARCH, 1.0f)
            .putBoolean(PerformanceStore.KEY_POST_FX, true)
            .commit()

        assertEquals(60, store(prefs, FakeBridge()).settings.value.fpsCap)
    }

    @Test
    fun aMalformedRateReadsAsTheDefault() {
        val prefs = prefs("performance-malformed-fps")
        prefs
            .edit()
            .putInt(PerformanceStore.KEY_RESOLUTION, 900)
            .putString(PerformanceStore.KEY_FPS, "120")
            .putFloat(PerformanceStore.KEY_MARCH, 0.75f)
            .putBoolean(PerformanceStore.KEY_POST_FX, true)
            .commit()

        assertEquals(60, store(prefs, FakeBridge()).settings.value.fpsCap)
    }

    @Test
    fun firstRunKeepsTheDevicePick() {
        val prefs = prefs("performance-first-run")

        val loaded = store(prefs, FakeBridge(), deviceMode = { PerformanceMode.SAVER }).settings.value

        assertEquals(PerformanceSettings(540, 30, 0.5f, false), loaded)
        assertEquals(30, prefs.getInt(PerformanceStore.KEY_FPS, -1))
    }

    @Test
    fun setStoresAndSendsTheRatePicked() {
        val prefs = prefs("performance-set")
        val bridge = FakeBridge()
        val store = store(prefs, bridge, deviceMode = { PerformanceMode.HIGH })
        store.settings.value
        bridge.sent.clear()

        store.set(PerformanceSettings(720, 120, 1.0f, true))

        assertEquals(120, store.settings.value.fpsCap)
        assertEquals(120, prefs.getInt(PerformanceStore.KEY_FPS, -1))
        assertEquals(120, bridge.sent.single().fpsCap)
    }

    @Test
    fun sharperUpscalingIsOffUntilPickedAndThenKept() {
        val prefs = prefs("performance-sharp")
        val store = store(prefs, FakeBridge(), deviceMode = { PerformanceMode.SAVER })
        assertFalse(store.settings.value.sharpUpscale)

        store.set(store.settings.value.copy(sharpUpscale = true))

        assertEquals(PerformanceSettings(540, 30, 0.5f, false, sharpUpscale = true), store(prefs, FakeBridge()).settings.value)
    }

    private fun prefs(name: String): SharedPreferences =
        context
            .getSharedPreferences(name, Context.MODE_PRIVATE)
            .also { it.edit().clear().commit() }

    private fun store(
        prefs: SharedPreferences,
        bridge: FakeBridge,
        deviceMode: () -> PerformanceMode = { error("a stored install must not re-pick its device mode") },
    ): PerformanceStore =
        PerformanceStore(
            prefs = prefs,
            deviceMode = deviceMode,
            panel = { DisplayPanel(1080, 2400, 1080, 2400) },
        ).also { it.bridge = bridge }

    private class FakeBridge : PerformanceStore.Bridge {
        val sent = mutableListOf<PerformanceSettings>()

        override fun panelSet(panel: DisplayPanel) = Unit

        override fun viewSet(
            width: Int,
            height: Int,
        ) = Unit

        override fun settingsSet(settings: PerformanceSettings) {
            sent += settings
        }

        override fun resolutionRead(): ResolutionMirror = ResolutionMirror.EMPTY

        override fun modeSettings(mode: PerformanceMode): PerformanceSettings =
            when (mode) {
                PerformanceMode.SAVER -> PerformanceSettings(540, 30, 0.5f, false)
                PerformanceMode.BALANCED -> PerformanceSettings(900, 60, 0.75f, true)
                PerformanceMode.HIGH -> PerformanceSettings(0, 60, 1.0f, true)
            }

        override fun high(): PerformanceSettings = modeSettings(PerformanceMode.HIGH)
    }
}
