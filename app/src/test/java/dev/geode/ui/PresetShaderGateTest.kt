package dev.geode.ui

import dev.geode.data.Preset
import dev.geode.model.ImportLimits
import dev.geode.model.SceneParams
import dev.geode.model.TestCatalogue
import dev.geode.pro.Entitlement
import dev.geode.pro.FeatureGate
import dev.geode.pro.FreeTier
import dev.geode.pro.ProFeature
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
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
    fun `every preset load sets the style's shader or clears it`() {
        val style = FreeTier.FALLBACK_STYLE_ID
        assertEquals(VizApply(customShader = shader, sceneId = style), shaderApplyFor(preset(), shadersAllowed = true))
        assertEquals("a look without one", VizApply(customShader = "", sceneId = style), shaderApplyFor(preset(customShader = null), true))
        assertEquals("a user who may not draw it", VizApply(customShader = "", sceneId = style), shaderApplyFor(preset(), false))
    }

    @Test
    fun `a preset load puts its shader in the table itself, with no screen to carry it there`() {
        val table = mutableListOf<String>()
        val shaders = PresetShaders { sceneId, source -> table += "$sceneId=$source" }

        shaders.put(shaderApplyFor(preset().copy(sceneId = "glass_orb"), shadersAllowed = true))
        shaders.put(shaderApplyFor(preset(customShader = null).copy(sceneId = "arbor_grove"), shadersAllowed = true))
        assertEquals("a look without one clears its style's", listOf("glass_orb=$shader", "arbor_grove="), table)

        shaders.revoke()
        assertEquals("and it is remembered, so a lapsed entitlement takes it back", "glass_orb=", table.last())
        assertEquals(3, table.size)
    }

    @Test
    fun `losing the entitlement clears every shader a preset set, once`() {
        val cleared = mutableListOf<String>()
        val shaders = PresetShaders { sceneId, source -> cleared += "$sceneId=$source" }

        fun load(
            sceneId: String,
            source: String?,
        ) = shaders.note(shaderApplyFor(preset(customShader = source).copy(sceneId = sceneId), shadersAllowed = true))
        load("arbor_grove", shader)
        load("glass_orb", shader)
        load("glass_orb", null)

        shaders.revoke()
        shaders.revoke()
        assertEquals("the style a later look already cleared is not cleared again", listOf("arbor_grove="), cleared)
    }

    @Test
    fun `a free user's preset load keeps the Pro controls as they were and an entitled one takes the whole look`() {
        // Stands in for native's Basics merge: Speed is a Basics control, Hue shift is below one.
        val basics: (SceneParams, SceneParams) -> SceneParams = { current, look -> current.with("speed", look["speed"]) }
        val current = SceneParams.DEFAULT
        val look = current.with("speed", 2f).with("colorShift", 0.5f)

        val free = lookToApply(look, current, advancedAllowed = false, freeLook = basics)
        assertEquals(2f, free["speed"], 0f)
        assertEquals("the Pro control is not the preset's", current["colorShift"], free["colorShift"], 0f)
        assertNotEquals(look["colorShift"], free["colorShift"], 0f)

        for (gate in listOf(FeatureGate(Entitlement.Pro), FeatureGate(Entitlement.Trial(endsAtMs = 1L)))) {
            assertEquals(look, lookToApply(look, current, shadersAllowed(gate), basics))
        }
        assertEquals(free, lookToApply(look, current, shadersAllowed(FeatureGate.FREE), basics))
    }

    @Test
    fun `a free user's preset load keeps Rise and Fall and an entitled one takes the preset's`() {
        val current = 0.3f to 0.2f
        assertEquals(current, reactivityToApply(preset(), current, shadersAllowed(FeatureGate.FREE)))
        assertEquals(0.5f to 0.1f, reactivityToApply(preset(), current, shadersAllowed(FeatureGate(Entitlement.Pro))))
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
