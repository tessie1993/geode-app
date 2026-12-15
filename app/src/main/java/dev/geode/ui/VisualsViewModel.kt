package dev.geode.ui

import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import androidx.annotation.WorkerThread
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import dev.geode.data.BackgroundPrefs
import dev.geode.data.Preset
import dev.geode.data.PresetFolders
import dev.geode.data.StillFiles
import dev.geode.data.TemplateCodec
import dev.geode.data.TemplateId
import dev.geode.data.TemplateImport
import dev.geode.data.TemplateParse
import dev.geode.data.TemplateWrite
import dev.geode.data.VideoTemplate
import dev.geode.data.VizUiState
import dev.geode.di.PlayerSessionProvider
import dev.geode.engine.bridge.ResponderNative
import dev.geode.engine.bridge.StyleChipSwitch
import dev.geode.model.ImportLimits
import dev.geode.model.PresetLink
import dev.geode.model.SceneParams
import dev.geode.stage.Stage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import javax.inject.Inject

sealed interface PresetLinkImport {
    data object NotALink : PresetLinkImport

    data class Imported(
        val name: String,
    ) : PresetLinkImport

    data object Unreadable : PresetLinkImport
}

/** Outcome of a `geode://template/...` link reaching the app through an intent. */
sealed interface TemplateLinkImport {
    data class Imported(
        val name: String,
    ) : TemplateLinkImport

    data class Replaced(
        val name: String,
    ) : TemplateLinkImport

    data class Unreadable(
        val why: String,
    ) : TemplateLinkImport
}

/**
 * A shared link that reached the app and is waiting for the user's yes. The links are
 * BROWSABLE, so any web page or app can fire one; nothing is written until the user
 * confirms. [name] is blank when the link names nothing; [replaces] is the name of the
 * user's template a template link would overwrite (templates match on id).
 */
sealed interface SharedLinkOffer {
    val link: String
    val name: String

    /** Whether the look carries custom shader code, which the confirm dialog says before anything is imported. */
    val hasShader: Boolean

    data class Preset(
        override val link: String,
        override val name: String,
        override val hasShader: Boolean = false,
    ) : SharedLinkOffer

    data class Template(
        override val link: String,
        override val name: String,
        val replaces: String?,
        override val hasShader: Boolean = false,
    ) : SharedLinkOffer
}

@HiltViewModel
class VisualsViewModel
    @Inject
    constructor(
        private val sessions: PlayerSessionProvider,
        @ApplicationContext context: Context,
    ) : ViewModel() {
        private val session: PlayerSession = sessions.get()
        private val visualizer: VisualizerRepository = session.visualizerRepository
        private val stills = StillFiles(context)

        val vizState: StateFlow<VizUiState> get() = visualizer.viz

        /** What Liquid mode is doing now (0 off, 1 full); see [VisualizerRepository.liquidMode]. */
        val liquidMode: StateFlow<Int> get() = visualizer.liquidMode

        val lfos: StateFlow<String> get() = session.modulation.lfos

        val adsrs: StateFlow<String> get() = session.adsrs

        val reactions: StateFlow<String?> get() = session.modulation.reactions

        val handMask: StateFlow<Int> get() = session.handMask

        val lockedParams: StateFlow<Set<String>> get() = session.modulation.lockedParams

        val presetFolders: StateFlow<PresetFolders> get() = session.presetLibrary.folders

        val backgroundPrefs: StateFlow<BackgroundPrefs> get() = session.backgroundController.prefs

        val backgroundPush: StateFlow<BackgroundPushState> get() = session.backgroundPush

        fun pickBackgroundImage(uri: Uri) = session.backgroundController.pick(uri)

        fun clearBackgroundImage() = session.backgroundController.clear()

        fun setBackgroundBlend(blend: Int) = session.backgroundController.setBlend(blend)

        fun setBackgroundAmount(amount: Float) = session.backgroundController.setAmount(amount)

        fun setBackgroundBlurRadius(radius: Int) = session.backgroundController.setBlurRadius(radius)

        fun setBackgroundDim(dim: Float) = session.backgroundController.setDim(dim)

        fun setBackgroundRenderSize(
            width: Int,
            height: Int,
        ) = session.backgroundController.setRenderSize(width, height)

        fun toggleParamLock(label: String) = session.modulation.toggleParamLock(label)

        fun borrowCustomizeCategory(
            category: CustomizeCategory,
            from: SceneParams,
        ) = session.modulation.borrowCategory(category, from)

        fun randomizeParams(
            category: CustomizeCategory? = null,
            basicsOnly: Boolean = false,
        ) = session.modulation.randomizeParams(category, basicsOnly)

        fun randomizeWaves() = session.modulation.randomizeWaves(all = true)

        /** The two-circle gesture's Randomize everything: style, preset, every category; [basicsOnly] without Pro. */
        fun randomizeEverything(basicsOnly: Boolean) = session.randomizeEverything(basicsOnly)

        /** Tap along's roll, free: Customize › Music's randomize (new reactions), Keep respected. */
        fun tapAlongRoll() = session.modulation.randomizeParams(CustomizeCategory.MUSIC)

        /** Shake to screenshot: saves [still] to Pictures off the main thread; [onSaved] hears whether it landed. */
        fun saveStill(
            still: Bitmap,
            onSaved: (Boolean) -> Unit,
        ) {
            viewModelScope.launch {
                val saved = withContext(Dispatchers.IO) { stills.save(still, System.currentTimeMillis()) } != null
                onSaved(saved)
            }
        }

        val paramHistory: StateFlow<ParamHistoryState> get() = session.paramHistory

        /** The one write path for a Customize edit, so the panel's undo covers every control. */
        fun editSceneParams(params: SceneParams) = session.modulation.editSceneParams(params)

        fun undoParams() = session.modulation.undo()

        fun redoParams() = session.modulation.redo()

        fun resetCustomizeCategory(category: CustomizeCategory) = session.modulation.resetCategory(category)

        fun resetAllCustomize() = session.modulation.resetAll()

        fun setAdsr(
            index: Int,
            field: Int,
            value: Float,
        ) = session.modulation.setAdsr(index, field, value)

        fun setLfo(
            index: Int,
            field: Int,
            value: Float,
        ) = session.modulation.setLfo(index, field, value)

        fun editReactions(
            op: Int,
            a: Int,
            b: Int,
            value: Float,
        ) = session.modulation.editReactions(op, a, b, value)

        fun rerollReactions() = session.modulation.rerollReactions()

        fun editResponder(
            op: Int,
            row: Int,
            index: Int = 0,
            field: Int = 0,
            value: Float = 0f,
        ) = session.modulation.editResponder(op, row, index, field, value)

        fun editResponderCatalog(
            op: Int,
            row: Int,
            index: Int = 0,
            value: Float = 0f,
        ) = session.modulation.editResponderCatalog(op, row, index, value)

        fun restoreReactions(text: String?) = session.modulation.restoreReactions(text)

        /** A style's own reaction's chip switch (see [StyleChipSwitch]). */
        val styleChipSwitch =
            StyleChipSwitch { source, target, muted ->
                editResponder(ResponderNative.RESP_EDIT_STYLE_MUTE, source, target, value = if (muted) 1f else 0f)
            }

        // The stage that is drawing, for the Song events page's preview and event lights; set while the visualizer is on screen.
        @Volatile
        private var responderStage: Stage? = null

        fun attachResponderStage(stage: Stage?) {
            responderStage = stage
        }

        /** The rows' event lights, then the cost budget (`ResponderNative.RESP_STATUS_*`); empty with no stage drawing. */
        fun responderStatus(): FloatArray = responderStage?.responderStatus() ?: FloatArray(0)

        /** Plays a response once on the picture, as its event would. */
        fun previewResponse(values: FloatArray) {
            responderStage?.previewResponse(values)
        }

        fun applyPreset(preset: Preset) = session.applyPreset(preset)

        fun savePreset(
            name: String,
            customShader: String?,
            folder: String = "",
        ) = session.presetLibrary.savePreset(name, customShader, folder)

        fun deletePreset(name: String) = session.presetLibrary.deletePreset(name)

        fun renamePreset(
            from: String,
            to: String,
        ): String? = session.renamePreset(from, to)

        fun duplicatePreset(name: String): String? = session.presetLibrary.duplicatePreset(name)

        fun presetFile(name: String): File? = session.presetLibrary.presetFile(name)

        fun presetShareLink(name: String): String? = session.presetLibrary.presetShareLink(name)

        fun importPresetLink(
            text: String,
            onResult: (String?) -> Unit,
        ) = session.presetLibrary.importPresetLink(text, onResult)

        fun importSharedPreset(
            data: String,
            onResult: (PresetLinkImport) -> Unit,
        ) {
            if (!PresetLink.isPresetLink(data)) return onResult(PresetLinkImport.NotALink)
            session.presetLibrary.importPresetLink(data) { name ->
                onResult(name?.let(PresetLinkImport::Imported) ?: PresetLinkImport.Unreadable)
            }
        }

        fun importPresetFile(
            uri: Uri,
            onResult: (String?) -> Unit,
        ) = session.importPresetFile(uri, onResult)

        fun addPresetFolder(path: String) = session.presetLibrary.addPresetFolder(path)

        fun renamePresetFolder(
            from: String,
            to: String,
        ) = session.presetLibrary.renamePresetFolder(from, to)

        fun movePresetToFolder(
            name: String,
            folder: String,
        ) = session.presetLibrary.movePresetToFolder(name, folder)

        val templates: StateFlow<List<VideoTemplate>> get() = session.templateLibrary.library

        val templateStarters: List<VideoTemplate> get() = session.templateLibrary.starters

        fun applyTemplate(template: VideoTemplate) = session.templateLibrary.applyTemplate(template)

        fun saveCurrentAsTemplate(
            name: String,
            customShader: String?,
            onResult: (TemplateWrite) -> Unit,
        ) = session.saveCurrentAsTemplate(name, customShader, onResult)

        fun adoptTemplate(
            starter: VideoTemplate,
            onResult: (TemplateImport) -> Unit,
        ) = session.adoptTemplate(starter, onResult)

        fun deleteTemplate(id: TemplateId) = session.templateLibrary.deleteTemplate(id)

        fun importTemplateText(
            text: String,
            onResult: (TemplateImport) -> Unit,
        ) = session.importTemplateText(text, onResult = onResult)

        fun importTemplateFile(
            uri: Uri,
            onResult: (TemplateImport) -> Unit,
        ) = session.importTemplateFile(uri, onResult)

        fun templateShareLink(template: VideoTemplate): String? = session.templateLibrary.shareLink(template)

        /** The template link last offered for confirmation, and whether that offer said it replaces a saved template. */
        @Volatile private var offeredTemplate: Pair<String, Boolean>? = null

        /**
         * Reads a shared link without importing it, for the confirm dialog. Null when [data]
         * is no link of ours or cannot be read; `GeodeGameActivity` then only reports it.
         */
        @WorkerThread
        fun offerFor(data: String): SharedLinkOffer? {
            if (PresetLink.isPresetLink(data)) {
                val preset = PresetLink.decode(data)?.let(::readImported) ?: return null
                return SharedLinkOffer.Preset(data, preset.name, hasShader = preset.customShader != null)
            }
            if (!TemplateCodec.hasLink(data)) return null
            val template = (TemplateCodec.read(data) as? TemplateParse.Parsed)?.template ?: return null
            if (!ImportLimits.acceptsShader(template.look.customShader)) return null
            // From the folder, not the library's list: at a cold start the link arrives before the list's first read.
            val replaces = session.templateLibrary.savedName(template.id)
            offeredTemplate = data to (replaces != null)
            return SharedLinkOffer.Template(
                data,
                ImportLimits.boundedName(template.name),
                replaces,
                hasShader = template.look.customShader != null,
            )
        }

        /**
         * Where an incoming link leads, read off the main thread: its text is whatever the sender
         * made it. [onRoute] runs on the main thread.
         */
        internal fun readSharedLink(
            data: String,
            onRoute: (SharedLinkRoute) -> Unit,
        ) {
            viewModelScope.launch {
                val route =
                    withContext(Dispatchers.Default) {
                        sharedLinkRoute(offerFor(data), PresetLink.isPresetLink(data), isTemplateLink(data))
                    }
                onRoute(route)
            }
        }

        /** Whether [data] carries a template link at all, before the async import runs. */
        fun isTemplateLink(data: String): Boolean = TemplateCodec.hasLink(data)

        fun importSharedTemplate(
            data: String,
            onResult: (TemplateLinkImport) -> Unit,
        ) {
            // Only the offer the user just confirmed says a replace was agreed to; any other link may only add.
            val allowReplace = offeredTemplate?.takeIf { it.first == data }?.second == true
            session.importTemplateText(data, allowReplace) { outcome ->
                onResult(
                    when (outcome) {
                        is TemplateImport.Added -> TemplateLinkImport.Imported(outcome.template.name)
                        is TemplateImport.Replaced -> TemplateLinkImport.Replaced(outcome.template.name)
                        is TemplateImport.Unreadable -> TemplateLinkImport.Unreadable(outcome.why)
                        is TemplateImport.WriteFailed -> TemplateLinkImport.Unreadable(outcome.why)
                    },
                )
            }
        }
    }
