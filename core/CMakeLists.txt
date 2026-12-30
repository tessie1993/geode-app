# The PCM ring every audio source writes and every reader takes from (audio/ingest/PcmRing): no dependency of
# its own, so the sound analysis can be a library below everything else that hears.
add_library(geode_pcm STATIC
    audio/ingest/PcmRing.cpp
)
target_include_directories(geode_pcm PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_compile_options(geode_pcm PRIVATE ${GEODE_COMPILE_OPTIONS})

# The sound analysis, a module of its own: the engine, its detectors, its thread (sound/hop) and the reads of
# its published hops (sound/interp). It includes core/sound and the ring only (tools/sound-module-gate.sh), and
# links nothing but the ring, so it builds and tests with no renderer, no player and no Android.
add_library(geode_sound STATIC
    sound/Detailer.cpp
    sound/Fft.cpp
    sound/Pffft.cpp
    sound/Emotion.cpp
    sound/Form.cpp
    sound/Harmony.cpp
    sound/Rhythm.cpp
    sound/SoundEngine.cpp
    sound/hop/AnalysisThread.cpp
    sound/interp/FrameBlend.cpp
    sound/interp/PlayoutClock.cpp
    sound/interp/Waveform.cpp
    sound/network/Builtins.cpp
    sound/network/DefaultAnalysis.cpp
    sound/network/MusicAnalysis.cpp
    sound/network/Engine.cpp
    sound/network/Network.cpp
    sound/network/Plan.cpp
    sound/network/Registry.cpp
    sound/Tuning.cpp
)
target_include_directories(geode_sound PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_compile_options(geode_sound PRIVATE ${GEODE_COMPILE_OPTIONS})
target_link_libraries(geode_sound PUBLIC geode_pcm)

# The player: the queue and the
# transport as pure logic. It includes only itself, reads no clock and opens no file; nothing calls it yet.
add_library(geode_player STATIC
    player/Queue.cpp
    player/Transport.cpp
    player/Player.cpp
)
target_include_directories(geode_player PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_compile_options(geode_player PRIVATE ${GEODE_COMPILE_OPTIONS})

add_library(geode_core STATIC
    api/geode_viz_api.cpp
    api/geode_perf_api.cpp
    api/geode_dsp_api.cpp
    api/geode_tags_api.cpp
    api/geode_library_api.cpp
    api/geode_answer_api.cpp
    api/geode_library_docs_api.cpp
    api/geode_track_library_api.cpp
    api/geode_backup_api.cpp
    api/geode_lyrics_api.cpp
    api/geode_code_page_api.cpp
    api/geode_playlist_api.cpp
    api/geode_catalogue_api.cpp
    api/geode_params_api.cpp
    api/geode_gesture_api.cpp
    api/geode_params_json_api.cpp
    viz/params/ParamsJson.cpp
    viz/params/ParamsPalette.cpp
    api/geode_looks_api.cpp
    viz/looks/LookFiles.cpp
    viz/looks/TemplateFile.cpp
    api/geode_param_text_api.cpp
    api/geode_slider_api.cpp
    api/geode_colour_api.cpp
    api/geode_palette_api.cpp
    api/geode_customize_rows_api.cpp
    api/geode_modulation_api.cpp
    api/geode_responder_api.cpp
    api/geode_responder_catalog_api.cpp
    viz/modulation/Responder.cpp
    viz/modulation/ResponseCatalog.cpp
    viz/modulation/ModCatalog.cpp
    viz/modulation/ModDocument.cpp
    api/geode_mod_state_api.cpp
    viz/modulation/ModState.cpp
    api/geode_studio_api.cpp
    studio/StudioEdit.cpp
    viz/modulation/ReactionText.cpp
    api/geode_randomize_all_api.cpp
    api/geode_shake_api.cpp
    api/geode_macro_bank_api.cpp
    api/geode_sound_api.cpp
    api/geode_underlay_api.cpp
    api/geode_frame_api.cpp
    api/geode_cast_audio_api.cpp
    output/CastAudioPump.cpp
    api/geode_link_api.cpp
    viz/frame/LinkShare.cpp
    api/geode_link_pair_api.cpp
    viz/frame/LinkPair.cpp
    viz/frame/WebRtcRule.cpp
    util/QrCode.cpp
    api/geode_surface_api.cpp
    stage/LiveClient.cpp
    stage/StageCore.cpp
    stage/StageLifecycle.cpp
    api/geode_auto_api.cpp
    api/geode_param_history_api.cpp
    api/geode_stage_step_api.cpp
    api/geode_style_pick_api.cpp
    api/geode_playout_api.cpp
    api/geode_ingest_api.cpp
    api/geode_capture_api.cpp
    api/geode_mic_api.cpp
    api/geode_capture_java_api.cpp
    api/geode_audio_out_api.cpp
    api/geode_art_palette_api.cpp
    viz/colour/ArtPalette.cpp
    viz/passes/Births.cpp
    api/geode_widget_glow_api.cpp
    viz/WidgetGlow.cpp
    library/Tags.cpp
    library/Search.cpp
    library/Lyrics.cpp
    library/LyricsShow.cpp
    library/CodePage.cpp
    library/Playlist.cpp
    library/TrackRules.cpp
    library/TrackLibraryDoc.cpp
    library/PlaylistRules.cpp
    library/SmartPlaylist.cpp
    library/History.cpp
    library/SessionDoc.cpp
    shell/Tour.cpp
    shell/StyleShelf.cpp
    shell/PresetList.cpp
    shell/OpenedAudio.cpp
    shell/Behaviour.cpp
    shell/AutoVisuals.cpp
    shell/ExportFps.cpp
    api/geode_shell_api.cpp
    shell/Text.cpp
    backup/Backup.cpp
    audio/ingest/AiffReader.cpp
    audio/ingest/TrackFeed.cpp
    audio/ingest/TrackPump.cpp
    audio/ingest/android/TrackDecoder.cpp
    audio/ingest/LayerMix.cpp
    audio/ingest/SnapshotStitch.cpp
    audio/ingest/CapturePlan.cpp
    audio/ingest/MicInput.cpp
    audio/ingest/android/OboeMic.cpp
    audio/ingest/CapturePump.cpp
    audio/ingest/android/JavaCapture.cpp
    audio/output/OutputFifo.cpp
    audio/output/OboeOutput.cpp
    audio/dsp/DspProcessor.cpp
    audio/dsp/GainStage.cpp
    audio/dsp/Equalizer.cpp
    audio/dsp/Crossfeed.cpp
    audio/dsp/PlaybackControls.cpp
    api/geode_playback_api.cpp
    audio/dsp/TrackBookmark.cpp
    api/geode_bookmark_api.cpp
    audio/dsp/PcmResampler.cpp
    audio/dsp/Loudness.cpp
    api/geode_export_dsp_api.cpp
    viz/resolver/EngineSettings.cpp
    viz/resolver/Resolver.cpp
    soundfile/NetworkFile.cpp
    viz/nodes/GraphPlayer.cpp
    viz/nodes/NodeGraph.cpp
    viz/nodes/NodeRunner.cpp
    viz/nodes/NodeTypes.cpp
    viz/nodes/ParamTargets.cpp
    viz/nodes/LinkedStyles.cpp
    viz/nodes/StyleLinks.cpp
    api/geode_export_pass_api.cpp
    api/geode_export_api.cpp
    api/geode_export_run_api.cpp
    api/geode_export_job_api.cpp
    api/geode_record_api.cpp
    audio/dsp/PcmConvert.cpp
    audio/dsp/PcmTiming.cpp
    output/FrameClock.cpp
    output/ExportFrame.cpp
    output/LoopExtend.cpp
    output/LoopMux.cpp
    output/LoopPlan.cpp
    output/LoopRender.cpp
    output/AacTranscode.cpp
    output/VideoExport.cpp
    output/LoudnessAdvice.cpp
    output/EncodePlan.cpp
    output/RecordPlan.cpp
    output/RenderEta.cpp
    output/Recorder.cpp
    output/EncodeSink.cpp
    output/RecordSession.cpp
    output/android/MediaCodecSink.cpp
    output/android/EncoderGl.cpp
    output/android/CastRenderHost.cpp
    api/geode_cast_render_api.cpp
    output/android/LoopRenderHost.cpp
    api/geode_loop_job_api.cpp
    output/android/VideoExportHost.cpp
    output/android/LoopMuxHost.cpp
    api/geode_loop_mux_api.cpp
    api/geode_video_export_api.cpp
    api/geode_record_session_api.cpp
    output/Chapters.cpp
    api/geode_output_api.cpp
    output/ExportRange.cpp
    output/RenderBatch.cpp
    api/geode_render_plan_api.cpp
    output/LoudnessScan.cpp
    output/SongScan.cpp
    output/Take.cpp
    api/geode_song_map_api.cpp
    api/geode_export_audio_api.cpp
    viz/glsl/ShaderSource.cpp
    viz/gl/GlCaps.cpp
    viz/gl/GlProber.cpp
    viz/gl/GlProfile.cpp
    viz/gl/Compute.cpp
    util/Sha256.cpp
    viz/gl/ProgramBinaryCache.cpp
    viz/gl/Program.cpp
    viz/gl/ProgramStager.cpp
    viz/gl/CompileHelper.cpp
    viz/gl/EglCompileBackend.cpp
    viz/gl/StagedPrograms.cpp
    viz/styles/catalogue/StyleProperties.cpp
    viz/styles/catalogue/StyleSchedule.cpp
    viz/glsl/ShaderOverrides.cpp
    viz/gl/Texture.cpp
    viz/gl/Framebuffer.cpp
    viz/gl/Quad.cpp
    viz/params/Params.cpp
    viz/panel/ParamText.cpp
    viz/colour/Palette.cpp
    viz/params/ParamsFields.cpp
    viz/params/ConfigFields.cpp
    viz/modulation/Lfo.cpp
    viz/modulation/ModMatrix.cpp
    viz/modulation/ModMatrixDocument.cpp
    viz/modulation/ModTargets.cpp
    viz/modulation/MacroBank.cpp
    viz/modulation/MacroControls.cpp
    viz/director/Director.cpp
    viz/director/DirectorReach.cpp
    viz/director/DirectorStyle.cpp
    viz/director/DirectorTuning.cpp
    viz/director/SongMap.cpp
    viz/director/StyleEnergy.cpp
    viz/LayerPick.cpp
    viz/LayerState.cpp
    viz/passes/UiBlurPass.cpp
    viz/passes/DivePass.cpp
    viz/passes/BloomPass.cpp
    viz/passes/FrontPass.cpp
    viz/passes/ThingPass.cpp
    viz/passes/FieldPass.cpp
    viz/passes/Underlay.cpp
    viz/frame/ExportPasses.cpp
    viz/frame/RecordTap.cpp
    viz/frame/CastTee.cpp
    api/geode_cast_tee_api.cpp
    viz/modulation/Adsr.cpp
    viz/styles/shared/ShapeGraph.cpp
    viz/modulation/ReactionDna.cpp
    viz/modulation/Reactions.cpp
    viz/CameraRig.cpp
    viz/modulation/VisualSafety.cpp
    viz/input/TouchField.cpp
    viz/passes/Transition.cpp
    viz/passes/CompositePass.cpp
    viz/passes/TrailPass.cpp
    viz/styles/catalogue/Catalogue.cpp
    viz/styles/catalogue/CataloguePresets.cpp
    viz/panel/ParamRandomizer.cpp
    viz/panel/CustomizeControls.cpp
    viz/panel/CustomizeMap.cpp
    viz/panel/CustomizeRows.cpp
    viz/panel/PanelText.cpp
    viz/panel/PalettePanel.cpp
    viz/styles/catalogue/StyleNames.cpp
    viz/panel/RandomizeAll.cpp
    viz/modulation/WaveRandomizer.cpp
    viz/styles/catalogue/SceneRegistry.cpp
    viz/Renderer.cpp
    viz/RendererFrame.cpp
    viz/styles/shader/ShaderScene.cpp
    viz/glsl/SoundUniforms.cpp
    viz/gl/BlueNoise.cpp
    viz/passes/Overlays.cpp
    viz/styles/silk/SimField.cpp
    viz/styles/silk/SimGlsl.cpp
    viz/styles/silk/SimPass.cpp
    viz/gl/FluidBuffers.cpp
    viz/styles/fluid/FluidMath.cpp
    viz/styles/fluid/FluidChoreography.cpp
    viz/styles/fluid/FluidEmitters.cpp
    viz/styles/fluid/FluidSim.cpp
    viz/styles/shared/FluidParticles.cpp
    viz/styles/fluid/FluidLook.cpp
    viz/styles/shared/FlowField.cpp
    viz/styles/shader/PoolMath.cpp
    viz/liquid/LiquidMath.cpp
    viz/liquid/LiquidPass.cpp
    viz/physics/PhysicsLayers.cpp
    viz/flying/FlyPass.cpp
    viz/physics/PhysicsPlan.cpp
    viz/styles/shader/WorldGenome.cpp
    viz/styles/shader/MorphDriver.cpp
    viz/styles/shader/WorldAssets.cpp
    viz/styles/catalogue/StyleCatalog.cpp
    viz/styles/cymatics/CymaticsMath.cpp
    viz/styles/cymatics/CymaticsScene.cpp
    viz/styles/silk/SilkScene.cpp
    viz/styles/life/LifeScene.cpp
    viz/styles/life/FieldGeometry.cpp
    viz/styles/life/FieldPresent.cpp
    viz/styles/mycelium/MycoScene.cpp
    viz/styles/acid/AcidScene.cpp
    viz/styles/fluid/FluidSceneBase.cpp
    viz/styles/fluid/FluidScene.cpp
    viz/styles/fluid/CurlFlowScene.cpp
    viz/sparks/SparkBursts.cpp
    viz/sparks/SparkLayer.cpp
    viz/sparks/SparkPlaces.cpp
    viz/sparks/SparkStreams.cpp
    viz/styles/burst/BodyPicture.cpp
    viz/styles/burst/BurstScene.cpp
    viz/styles/burst/BustModel.cpp
    viz/styles/burst/SurfaceMesh.cpp
    viz/styles/burst/SurfaceParticles.cpp
    viz/styles/solids/SolidWorld.cpp
    viz/styles/solids/TumbleScene.cpp
    util/Json.cpp
)
target_include_directories(geode_core PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(geode_core PUBLIC geode_sound geode_pcm geode_player)
# TagLib only exports its include paths for the install tree; the generated taglib_config.h sits in its binary dir.
target_include_directories(geode_core PRIVATE
    ${CMAKE_SOURCE_DIR}/third_party/taglib/taglib
    ${CMAKE_SOURCE_DIR}/third_party/taglib/taglib/toolkit
    ${CMAKE_BINARY_DIR}/third_party/taglib)
target_compile_options(geode_core PRIVATE ${GEODE_COMPILE_OPTIONS})
# The app build keys the style quarantine (viz/gl/StyleQuarantine); only Renderer.cpp rebuilds when it changes.
if(DEFINED GEODE_APP_BUILD)
    set_source_files_properties(viz/Renderer.cpp PROPERTIES COMPILE_DEFINITIONS "GEODE_APP_BUILD=\"${GEODE_APP_BUILD}\"")
endif()
# nativewindow: AHardwareBuffer, the GPU buffers Cast's tee hands the stage's picture over in (viz/frame/CastTee).
# mediandk: AMediaCodec and AMediaMuxer, Record's encoders and file (output/android/MediaCodecSink), and
# AMediaExtractor, an export's track decode (audio/ingest/android/TrackDecoder.cpp).
target_link_libraries(geode_core PUBLIC tag GLESv3 EGL log android nativewindow mediandk)
# The playback output's stream (audio/output/OboeOutput.cpp) and the mic's (audio/ingest/android/OboeMic.cpp);
# found by the root CMakeLists.txt.
target_link_libraries(geode_core PUBLIC oboe::oboe)
# mediandk: AMediaExtractor and AMediaCodec, an export's track decode (audio/ingest/android/TrackDecoder.cpp).
target_link_libraries(geode_core PUBLIC mediandk)

# The native stage's platform layer: looper threads, AChoreographer, EGL on an
# ANativeWindow, ANativeWindow_setFrameRate. Android only and in no host-test line; android, EGL and nativewindow
# are linked above. Every call it makes is available at minSdk 33.
if(ANDROID)
    target_sources(geode_core PRIVATE
        stage/android/EglWindow.cpp
        stage/android/SwappyHost.cpp
        stage/android/StageThread.cpp
        api/geode_stage_api.cpp)
    target_link_libraries(geode_core PUBLIC games-frame-pacing::swappy_static)
endif()

# glTF import (core/scene/object, #474): cgltf is header-only (its one implementation is compiled in
# GltfImport.cpp); meshoptimizer builds only what the import uses, the simplifier and the
# EXT_meshopt_compression decoders. Both are MIT submodules under third_party/, unmodified.
set(GEODE_MESHOPT_DIR ${CMAKE_SOURCE_DIR}/third_party/meshoptimizer/src)
add_library(geode_meshopt STATIC
    ${GEODE_MESHOPT_DIR}/simplifier.cpp
    ${GEODE_MESHOPT_DIR}/vertexcodec.cpp
    ${GEODE_MESHOPT_DIR}/indexcodec.cpp
    ${GEODE_MESHOPT_DIR}/vertexfilter.cpp)
target_include_directories(geode_meshopt PUBLIC ${GEODE_MESHOPT_DIR})
target_compile_options(geode_meshopt PRIVATE -fvisibility=hidden $<$<CONFIG:Release>:-O2>)
target_sources(geode_core PRIVATE scene/object/GltfImport.cpp)
target_include_directories(geode_core PRIVATE ${CMAKE_SOURCE_DIR}/third_party/cgltf)
target_link_libraries(geode_core PUBLIC geode_meshopt)

# Jolt Physics (core/viz/styles/solids/SolidWorld): solid pieces that fall, collide and tumble. MIT, an unmodified
# submodule at v5.7.0. Its own CMake project would bring its tests, samples and shader compilers, so its library's
# sources are listed here by pattern: all of Jolt/ but the GPU back ends and the debug renderer, which stay undefined.
# No JPH_ setting is defined, so the headers and the library agree by themselves (SolidWorld checks it at run time).
# solids/jolt comes first on the include path: it holds the one header of Jolt's that is not used (see there).
set(GEODE_JOLT_DIR ${CMAKE_SOURCE_DIR}/third_party/JoltPhysics)
file(GLOB_RECURSE GEODE_JOLT_SOURCES CONFIGURE_DEPENDS ${GEODE_JOLT_DIR}/Jolt/*.cpp)
list(FILTER GEODE_JOLT_SOURCES EXCLUDE REGEX "/Jolt/(Compute|Shaders|Renderer)/")
add_library(geode_jolt STATIC ${GEODE_JOLT_SOURCES})
target_include_directories(geode_jolt BEFORE PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/viz/styles/solids/jolt)
target_include_directories(geode_jolt SYSTEM PUBLIC ${GEODE_JOLT_DIR})
target_compile_options(geode_jolt PRIVATE -fvisibility=hidden -ffunction-sections -fdata-sections -w $<$<CONFIG:Release>:-O2>)
target_link_libraries(geode_core PUBLIC geode_jolt)

# Effekseer (core/viz/sparks/SparkBursts): moves the sparks inside the styles' scenes. MIT, vendored: the runtime core of tag
# 1808 without its network part, and three files of our own (third_party/effekseer/UPSTREAM.txt). It draws nothing itself.
set(GEODE_EFFEKSEER_DIR ${CMAKE_SOURCE_DIR}/third_party/effekseer)
file(GLOB_RECURSE GEODE_EFFEKSEER_SOURCES CONFIGURE_DEPENDS ${GEODE_EFFEKSEER_DIR}/Effekseer/*.cpp)
add_library(geode_effekseer STATIC ${GEODE_EFFEKSEER_SOURCES})
target_include_directories(geode_effekseer SYSTEM PUBLIC ${GEODE_EFFEKSEER_DIR})
target_compile_options(geode_effekseer PRIVATE -fvisibility=hidden -ffunction-sections -fdata-sections -w $<$<CONFIG:Release>:-O2>)
target_link_libraries(geode_core PUBLIC geode_effekseer)

# The imported model's textures (core/scene/object/ModelTextures, #474): Basis Universal's encoder
# library as upstream lists it (ENCODER_LIB_SRC_LIST in its CMakeLists.txt, minus the optional
# astcenc), for its PNG and JPEG readers, the UASTC encoder and the transcoder (KTX2, UASTC -> ASTC
# and ETC2), plus zstd for UASTC KTX2 files that are zstd-supercompressed. Apache-2.0 (zstd BSD),
# an unmodified submodule. Built as C++17, upstream's standard; no SSE, no OpenCL, and the job pool
# it compiles is never started (the import is single-threaded on its caller's worker).
set(GEODE_BASISU_DIR ${CMAKE_SOURCE_DIR}/third_party/basis_universal)
add_library(geode_basisu STATIC
    ${GEODE_BASISU_DIR}/encoder/basisu_backend.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_basis_file.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_comp.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_enc.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_etc.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_frontend.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_gpu_texture.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_pvrtc1_4.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_resampler.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_resample_filters.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_ssim.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_uastc_enc.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_bc7e_scalar.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_dds_export.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_bc7enc.cpp
    ${GEODE_BASISU_DIR}/encoder/jpgd.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_kernels_sse.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_bc15_spmd.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_bc15_spmd_sse.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_opencl.cpp
    ${GEODE_BASISU_DIR}/encoder/pvpngreader.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_uastc_hdr_4x4_enc.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_astc_hdr_6x6_enc.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_astc_hdr_common.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_astc_ldr_common.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_astc_ldr_encode.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_astc_ldr_fencode.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_xbc7_encode.cpp
    ${GEODE_BASISU_DIR}/encoder/basisu_tinyexr.cpp
    ${GEODE_BASISU_DIR}/encoder/3rdparty/android_astc_decomp.cpp
    ${GEODE_BASISU_DIR}/encoder/3rdparty/basisu_wuffs.cpp
    ${GEODE_BASISU_DIR}/transcoder/basisu_transcoder.cpp
    ${GEODE_BASISU_DIR}/zstd/zstd.c)
set_target_properties(geode_basisu PROPERTIES CXX_STANDARD 17 CXX_EXTENSIONS OFF)
target_include_directories(geode_basisu PUBLIC ${GEODE_BASISU_DIR})
target_compile_definitions(geode_basisu PUBLIC
    BASISU_SUPPORT_SSE=0 BASISU_SUPPORT_OPENCL=0 BASISD_SUPPORT_KTX2=1 BASISD_SUPPORT_KTX2_ZSTD=1)
target_compile_definitions(geode_basisu PRIVATE BASISU_SUPPORT_ASTCENC=0)
target_compile_options(geode_basisu PRIVATE -fvisibility=hidden -fno-strict-aliasing -w $<$<CONFIG:Release>:-O2>)
target_sources(geode_core PRIVATE scene/object/ModelTextures.cpp)
target_link_libraries(geode_core PUBLIC geode_basisu)

# Show on a computer over WebRTC (cast/WebRtcLink, owner 2026-11-12): libdatachannel (MPL-2.0) and its Mbed TLS
# (Apache-2.0), configured by the root CMakeLists.txt. cast/ is the only native directory that may include them
# or any socket header (tools/network-gate.sh).
target_sources(geode_core PRIVATE
    cast/WebRtcLink.cpp
    api/geode_webrtc_api.cpp)
target_link_libraries(geode_core PRIVATE LibDataChannel::LibDataChannelStatic)
# Cast's live stream: the segment window and playlist (cast/LiveSegments) and what one HTTP connection gets
# (cast/LiveHttp). No socket in either; both run on the host (live_segments_test, live_http_test).
target_sources(geode_core PRIVATE cast/LiveSegments.cpp)
target_sources(geode_core PRIVATE cast/Fmp4Writer.cpp)
target_sources(geode_core PRIVATE cast/CastEncoder.cpp)
target_sources(geode_core PRIVATE api/geode_cast_watch_api.cpp)
target_sources(geode_core PRIVATE cast/LiveHttp.cpp)
# The cast's HTTP server: the sockets and threads around them (cast/LiveServer; plain POSIX, no library).
target_sources(geode_core PRIVATE cast/LiveServer.cpp)
target_sources(geode_core PRIVATE api/geode_cast_api.cpp)
