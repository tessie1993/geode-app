# What we can use from KaleidoscopeEnhanced

A study of [reneweller-coding/KaleidoscopeEnhanced](https://github.com/reneweller-coding/KaleidoscopeEnhanced) against this app, 24 December 2026.
Read from the code; nothing was run on a phone. Their milliseconds come from a desktop RTX 5090: expect the direction to carry over, not the size.

**Licence.** MIT, (c) 2026 reneweller. Anything ported keeps that notice (`THIRD_PARTY_NOTICES`). Not usable: the eleven adapted
Shadertoy shaders its README names (CC BY-NC-SA). Read the header first of `Engine/CfxFlame.comp`, `FxPlaneFlight`, `FxDeformationFlow`,
`FxSphere`, `FxWave`, `FxOilPaintFlow` and any scene that names another author. Nothing below needs those files.

**Architecture.** It draws on its UI thread and its main files run to 5,000 to 7,000 lines, so it is no model for our structure. Three things it does well:
the analyser says what was heard, one conditioner decides what a picture may follow (light fast, shape slow, motion as phases that never step back),
and it measures the finished picture and feeds that back. The last one we lack.

## The list, best gain for the effort first

S is under an hour, M a few hours, L more. "Theirs" and "ours" are where to look.

| # | What | Theirs | Ours | Gain | Effort |
|---|---|---|---|---|---|
| 1 | Sound texture as R16F, which every ES 3.0 GPU filters. We use R32F and fall back to steps (our own defect, found by comparing) | - | `core/viz/glsl/SoundUniforms.cpp`; plan in `gl/GlCaps.cpp` `audioTexture` | Smooth spectrum and waveform on GPUs that cannot filter R32F | S |
| 2 | World function called at one place for march, normal and ambient occlusion | `Engine/ChainPass/Geom_ChainLab3D.frag:1905` | `lib_field3d_march`, `ringed_planet`, `liss`, `lib_opal_march`, `lib_lucid_field`, `plasma` | Shorter compile and first draw (theirs 130-180 ms to 45 ms). Keep the loop start non-constant | S each |
| 3 | GPU time per pass, one log line a second, debug builds | `Source/glcore.cpp:330` | `core/viz/RendererFrame.cpp` | Shows which pass is slow on a real phone | M |
| 4 | A warm first draw of a freshly built program | `docs/leistung-2026-10-01.md` | `core/viz/gl/ProgramStager.cpp` | May remove a hitch on a new style's first frame; measure with 3 first | S-M |
| 5 | March once into a buffer, colour and light over it | same | `styles/shader/ShaderScene` | Half-resolution march with sharp texture, only where the march dominates | L |
| 6 | Two-stage march: plain hull first, full detail only near it | `Scene2D/ChainLabTunnel.frag:2983` | `terra_*`, `lib_field3d_march` | About a third of the march time. Needs a true bound | S-M each |
| 7 | Flash limiter on the finished picture | `Engine/SafetyLimit.comp:196` | before `CompositePass` | Protects photosensitive people from styles that flash by themselves | M |
| 8 | Picture guard: leaves a black or frozen style on the phrase | `Source/PictureGuard.h` | beside `director/AutoSwitch.hpp` | Auto never sits on a dead picture | M |
| 9 | Drums trusted less while no beat is found | `Source/AudioConditioner.cpp:687` | `modulation/SoundBody.hpp` | Ambient and piano stop twitching | S |
| 10 | In calm music light follows chords, note starts and timbre | `AudioConditioner.cpp:353` | `SoundBody.hpp` | Calm tracks still move; with 23 | S-M |
| 11 | Build-up from missing bass plus rising top | `Source/AudioAnalyzer.cpp:3548` | `core/sound/Form.cpp` | More real drops prepared. Bench first | M |
| 12 | Drop against the groove's own bass level | `AudioAnalyzer.cpp:3469` | `core/sound/Form.cpp` | Catches a drop after a long breakdown. Bench first | M |
| 13 | One sound conditioner per frame, not per scene | `EffectShader.cpp:1180` | `ShaderScene.hpp`, Acid, Silk, Life | A new style starts settled; less work and upload | S-M |
| 14 | A chord clock that only moves forward | `AudioConditioner.cpp:581` | `SoundBody.hpp` | Colour can move with harmony | S |
| 15 | A slow spectrum for shape beside the fast one for light | `EffectShader.cpp:1265` | `SoundUniforms`, `lib_sound` | Spectrum terrain stops shivering | S |
| 16 | Spectrum history as a ring texture | `Source/GpuSims.cpp` | `spectrum_terrain_frag.glsl:144` | Terrain that shows the last seconds of the song | M |
| 17 | Trial render of a generated world before it shows | `PictureGuard.h:319` | `styles/shader/WorldGenome.hpp` | No empty worlds; shares 8's readback | M |
| 18 | Frozen-clock picture comparison | `Tools/chain_regress.py` | `tools/glslcheck` | Proves 2, 5 and 6 leave the look alone | M |
| 19 | Hue turn that keeps lightness | `Engine/Present.frag:261` | `composite_frag.glsl:138` | Yellow no longer goes dark | S |
| 20 | Guard against broken pixels at the end | `Present.frag:701` | `composite_frag.glsl`, bloom prefilter | One bad pixel cannot spread | S |
| 21 | A shortest fade per transition | `Source/SceneScheduler.cpp:1141` | `director/TransitionChoice.hpp` | Busy transitions do not rush | S-M |
| 22 | Drum light that adds only what a style lacks | `Source/MusicLight.h` | needs 8 | Weak styles follow the beat. Conflicts with the Director's own rule | M-L |
| 23 | A quiet song's own range | `AudioConditioner.cpp:65` | `SoundBody.hpp` | Calm tracks use the full range | S |
| 24 | Resolution chosen as a style comes in, from its measured GPU time | `Source/glwidget.cpp:2917` | `core/viz/frame/Quality.hpp` | Heavy styles stay smooth. Needs 3, and lifting decision 44 (the user's resolution is fixed) | M |
| 25 | A log of each slow frame and its cause | `glwidget.cpp:1720` | `RendererFrame.cpp` | An average hides single stutters | S |

Already as good or better here: background compile, binary cache, scene residency, uniform upload, drop pre-warm, playout clock and Bluetooth delay,
hit counters, section memory. Looked at and left: a 120-BPM tempo prior, their kick and snare separation, a separate compile process,
R11F targets, compute-shader scenes, camera shake. The single scenes, effects and 227 transitions were not surveyed.
