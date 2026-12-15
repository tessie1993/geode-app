package dev.geode.billing

import dev.geode.BuildConfig
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BillingBuildTest {
    @Test
    fun `fake billing needs the flag and a debuggable build`() {
        assertTrue(BillingBuild.usesFake(flag = true, notPlayBuild = true))
        assertFalse("a release build with the flag set still bills against Play", BillingBuild.usesFake(flag = true, notPlayBuild = false))
        assertFalse(BillingBuild.usesFake(flag = false, notPlayBuild = true))
        assertFalse(BillingBuild.usesFake(flag = false, notPlayBuild = false))
    }

    @Test
    fun `the build type Play gets never bills against the fake`() {
        // Run for every variant: under testReleaseUnitTest this is the Play build's own answer.
        if (BuildConfig.BUILD_TYPE == "release") {
            assertFalse(BuildConfig.USE_FAKE_BILLING)
            assertFalse(BillingBuild.usesFake)
        }
        assertFalse(BillingBuild.usesFake(BuildConfig.USE_FAKE_BILLING, notPlayBuild = false))
    }
}
