package dev.geode.ui

import dev.geode.data.Preset
import dev.geode.model.ImportLimits
import dev.geode.model.TestCatalogue
import dev.geode.pro.Entitlement
import dev.geode.pro.FeatureGate
import dev.geode.pro.FreeTier
import dev.geode.pro.ProFeature
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * A preset from a link or a file can carry a custom shader, and shader code is Pro (Customize › Expert).
 * The style gate alone let a free user draw one; these pin the gate the shader itself now passes, and
 * what an imported preset may hold.
 */
class PresetShaderGateTest {
    init {
        TestCatalogue.install()
    }

    private val shader = "void main() {}"

    private fun preset(
        name: String = "Shared",
        customShader: String? = shader,
    ) = Preset(name, FreeTier.FALLBACK_STYLE_ID, attack = 0.5f, decay = 0.1f, customShader = customShader)

    private fun shadersAllowed(gate: FeatureGate) = gate.allows(ProFeature.ADVANCED_CUSTOMIZATION)

    @Test
    fun `a free user's preset load submits no shader`() {
        assertNull(shaderToSubmit(preset(), shadersAllowed(FeatureGate.FREE)))
    }

    @Test
    fun `a Pro user's preset load submits the preset's shader`() {
        assertEquals(shader, shaderToSubmit(preset(), shadersAllowed(FeatureGate(Entitlement.Pro))))
    }

    @Test
    fun `the trial submits it too, as it opens the shader editor`() {
        assertEquals(shader, shaderToSubmit(preset(), shadersAllowed(FeatureGate(Entitlement.Trial(endsAtMs = 1L)))))
    }

    @Test
    fun `a preset without a shader submits none for anyone`() {
        assertNull(shaderToSubmit(preset(customShader = null), shadersAllowed = true))
    }

    @Test
    fun `an imported preset with an oversized shader is refused`() {
        assertNull(importablePreset(preset(customShader = "x".repeat(ImportLimits.MAX_SHADER_CHARS + 1))))
    }

    @Test
    fun `an imported preset keeps its shader and a bounded name`() {
        val taken = importablePreset(preset(name = "  " + "n".repeat(100_000)))
        assertEquals(shader, taken?.customShader)
        assertEquals(ImportLimits.MAX_NAME_CHARS, taken?.name?.length)
    }

    @Test
    fun `the confirm dialog says when a link carries shader code`() {
        assertEquals("Import it?", sharedLinkBody("Import it?", shaderNote = null))
        assertEquals("Import it?\n\nIt contains shader code.", sharedLinkBody("Import it?", "It contains shader code."))
    }

    @Test
    fun `an offer carries whether its look has shader code`() {
        assertEquals(false, SharedLinkOffer.Preset("geode://preset/x", "Shared").hasShader)
        assertEquals(true, SharedLinkOffer.Preset("geode://preset/x", "Shared", hasShader = true).hasShader)
    }
}
