package dev.geode.ui

import android.app.Application
import android.net.Uri
import androidx.annotation.WorkerThread
import dev.geode.data.MediaStoreSource
import dev.geode.data.TemplateId
import dev.geode.data.TemplateImport
import dev.geode.data.TemplateLook
import dev.geode.data.TemplateRepository
import dev.geode.data.TemplateWrite
import dev.geode.data.VideoTemplate
import dev.geode.data.VizUiState
import dev.geode.engine.bridge.LooksNative
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Owns the video-template library the same way PresetLibraryController owns presets:
 * a thin layer over [TemplateRepository] that turns UI intents into store writes and
 * hands the current visual "look" over as a template, without a back-reference into
 * PlayerSession itself.
 */
internal class TemplateController(
    private val application: Application,
    private val templates: TemplateRepository,
    private val mediaStore: MediaStoreSource,
    private val scope: CoroutineScope,
    private val storeScope: CoroutineScope,
    private val host: Host,
) {
    interface Host {
        val vizState: StateFlow<VizUiState>

        /** Applies a template's look through the same path a preset apply uses. */
        fun applyLook(
            look: TemplateLook,
            name: String,
        )
    }

    /** Saved templates, straight from the repository — it already owns this state. */
    val library: StateFlow<List<VideoTemplate>> = templates.templates

    val starters: List<VideoTemplate> = templates.starters

    fun refreshInitial() {
        scope.launch { templates.refresh() }
    }

    fun applyTemplate(template: VideoTemplate) = host.applyLook(template.look, template.name)

    /**
     * Saves the current scene, reactivity and params as a new template. Layout, text and
     * export settings are left at their documented defaults — there is no "current layout"
     * to capture yet, only a current look.
     */
    fun saveCurrentAsTemplate(
        name: String,
        customShader: String?,
        onResult: (TemplateWrite) -> Unit,
    ) {
        val cleaned = LooksNative.presetCleanName(name, application.getString(dev.geode.R.string.template_untitled))
        val s = host.vizState.value
        storeScope.launch {
            val look =
                TemplateLook(
                    sceneId = s.sceneId,
                    attack = s.attack,
                    decay = s.decay,
                    params = s.params,
                    customShader = customShader,
                )
            val result = templates.save(templates.create(cleaned, look))
            withContext(Dispatchers.Main.immediate) { onResult(result) }
        }
    }

    fun adopt(
        starter: VideoTemplate,
        onResult: (TemplateImport) -> Unit,
    ) {
        storeScope.launch {
            val result = templates.adopt(starter)
            withContext(Dispatchers.Main.immediate) { onResult(result) }
        }
    }

    fun deleteTemplate(id: TemplateId) {
        storeScope.launch { templates.delete(id) }
    }

    /** The saved template [id] names, as the folder holds it now: what an import of that id would replace. */
    @WorkerThread
    fun savedName(id: TemplateId): String? = templates.savedName(id)

    /**
     * Imports a whole template file, or a geode://template link, pasted as text. [allowReplace] false writes
     * nothing when a template of the same id is saved: the user agreed to add one, not to replace theirs.
     */
    fun importTemplateText(
        text: String,
        allowReplace: Boolean = true,
        onResult: (TemplateImport) -> Unit,
    ) {
        storeScope.launch {
            val result = templates.importText(text, allowReplace)
            withContext(Dispatchers.Main.immediate) { onResult(result) }
        }
    }

    fun importTemplateFile(
        uri: Uri,
        onResult: (TemplateImport) -> Unit,
    ) {
        storeScope.launch {
            val result = templates.importFrom(mediaStore.opener(uri))
            withContext(Dispatchers.Main.immediate) { onResult(result) }
        }
    }

    fun shareLink(template: VideoTemplate): String? = templates.shareLink(template)

    suspend fun stageForShare(template: VideoTemplate): java.io.File? = templates.stageForShare(template)
}
