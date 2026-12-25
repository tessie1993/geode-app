# Shader / Uniform Boundary

## Purpose

Keep BeatRealms’ GLSL focused on pixel math while resolving UI, look, sound, camera, quality, and frame-invariant state on the CPU. The boundary is intentionally explicit so a future style can be added without reintroducing per-pixel UI policy or duplicate LUT work.

## Ownership rule

> If a value depends only on uniforms, UI state, sound state, camera state, quality state, or the clock, compute it once outside the fragment shader. If it depends on `vUv`, `gl_FragCoord`, a state texture, or per-pixel noise, keep it in GLSL.

## Layers

### UI/controller layer

Owns:

- Compose layout and sheet geometry.
- Insets, safe areas, blur rectangles, corner radius.
- User look, palette stack, quality, post-FX choices.
- Display/window size and orientation policy.

Output:

- Stable renderer input structs.
- Normalized regions and quality settings.
- No GLSL source generation for UI policy.

### Renderer/uniform layer

Owns:

- Frame descriptors and change detection.
- Palette packing and fixed color samples.
- Rotation cos/sin, drift, posterize levels, inverse gamma, and aspect terms.
- Field, Glass, Silk/relief, Life-step, UI-blur mask, and composite descriptors.
- Uniform location caching and memoized uploads.
- Compile-time feature specialization and pass selection.

Output:

- Small typed uniform blocks/arrays.
- Only active passes and textures.
- No raw per-frame `glUniform*` calls outside `UniformCache`. This is the target, not yet the code: see Upload API.

### GLSL layer

Owns:

- Palette interpolation at pixel-dependent `t`.
- SDFs, noise, raymarching, advection, reaction-diffusion, refraction and shading.
- Texture sampling and per-pixel post-processing.
- Pixel-dependent UV transforms and color math.

Forbidden:

- Rebuilding frame descriptors per fragment.
- Reconstructing palette/LUT data already supplied as uniforms.
- Repeating fixed-offset palette/color/trig calculations per pixel.
- Fetching textures for disabled features.
- Deciding UI visibility/lifecycle policy.

## Current correct patterns

- `ShaderScene::uploadParams()` packs palette stops into `uPalStops`; `lib_palette.glsl::palStops(t)` interpolates per pixel. This is the correct LUT-to-uniform boundary.
- `composite::Descriptor` (`core/viz/passes/CompositeDescriptor.hpp`), `composite::FrameTerms` (`CompositeTerms.hpp`), and `CompositePass` precompute rotation, camera, drift, grade, hue, lens, and feature terms on the CPU.
- `SceneViewTerms` and `SceneGradeTerms` resolve the shared `view()`/`grade()` frame constants once in `ShaderScene`; `UniformCache` uploads the packed vec4s only when they change.
- `UiBlurRegion` carries sheet bounds normalized to the view; `StageSurfaceController` converts corner radius to buffer pixels; `UiBlurPass` converts to GL coordinates and packs `UiBlurMaskTerms` (rect center, half-size, clamped corner radius) for `ui_blur_mask_frag.glsl`. No Compose sheet sets a region at present: the only caller clears it when the Activity enters picture-in-picture.
- `Renderer::surfaceChanged` updates width/height, viewport, and render targets on resize; aspect/projection terms are recomputed when surface proportions change, not per fragment.
- Model/view/projection and rotation matrices are composed on the CPU and uploaded through `UniformCache`; matrix multiplication order remains explicit.
- Texture compression and extension support are device-specific. Query support before use and declare any required compressed format with `<supports-gl-texture>`; this refactor does not add texture-based LUTs. The one palette texture is the existing ramp sampler `uPalLut`.
- `FluidLook` specializes shader keywords and prepares bloom curves on the CPU.
- `UniformCache` and `UniformMemo` provide location caching and unchanged-value suppression. `ShaderScene`, `CompositePass`, `UiBlurPass`, and `LiquidPass` upload their per-frame values through them.
- `motion::FrameTerms` (`core/viz/liquid/FeedbackMotion.hpp`) holds the feedback motion's frame terms, derived once a frame on the CPU for `lib_feedback.glsl`.
- `fluid_vorticity_frag.glsl` fetches temperature only when `uBuoyancy` is not zero.
- `composite_frag.glsl` computes the hue rotation's luminance dot once, and its slide and zoom transitions run no unused post-FX.
- `life_step_frag.glsl` adds the Lenia kernel's normalization once per ring, outside the angle loop.

## Known violations to remove

| Area | Current per-fragment work | Target owner |
|---|---|---|
| `lib_field3d.glsl::fieldSetup()` | Surface/form/flow/chaos, octaves, sound swell, relief, folds, stride, LOD, tone/glow | `FieldFrameTerms` |
| `lib_glass.glsl` and Glass style mains | Setup, ear/listen/look/light, fixed palette colors, IOR/spread/bounces/cut/rotation | `GlassFrameTerms` |
| `silk_show.glsl` | Fixed palette colors, melody trig, relief tilt/light/look, fold constants, sparkle | `SilkPresentTerms` |
| `life_step_frag.glsl` | Resolution/aspect/Gray-Scott scales, ring weights, growth denominators | `LifeStepTerms` |
| `fluid_splat_batch_frag.glsl` | Segment inverse length/radius/mode per splat per pixel | CPU-packed splat descriptors |
| `silk_show.glsl` | Final simulation sample fetched twice | Relief returns final sample |

None of the target owners named in this table exists in the code yet. Three earlier rows are fixed and listed under Current correct patterns: the UI-blur mask's rect terms (`UiBlurMaskTerms`), the zero-buoyancy temperature fetch, and the composite's duplicate hue dot and unused post-FX.

## Descriptor design

Descriptors are plain C++ structs with explicit layouts and equality operators. They are resolved on the stage/render thread, uploaded through `UniformCache`, and replaced rather than indefinitely expanded.

Descriptors in the code (`core/viz/styles/shader/SceneTerms.hpp`, `core/viz/passes/UiBlurPass.hpp`):

- `SceneViewTerms`: aspect, kaleidoscope segment, morph fade, rotation matrix, bounded drift x/y, twist exponent, warp amplitude.
- `SceneGradeTerms`: posterize levels, inverse gamma, temperature shift, brightness product.
- `UiBlurMaskTerms`: rect center, half-size, clamped corner radius.

Descriptors still to add:

- `LifeStepTerms`: texel, aspect, kernel scales/weights, growth denominators, normalization.
- `FieldFrameTerms`: all uniform-only `fieldSetup()` outputs.
- `SilkPresentTerms`: fixed colors, melody terms, relief frame terms, fold constants, sparkle.
- `GlassFrameTerms`: setup/listen/look/light/fixed colors and style constants.

Uniform budgets must be measured. When a descriptor replaces old uniforms, remove the old path after all readers migrate.

## Upload API

`UniformCache` is the only per-frame upload API.

- Add missing `Uniform` IDs for Life, Silk, and Glass. UI blur has its IDs (`GEODE_UI_BLUR_UNIFORMS` in `core/viz/gl/UniformId.hpp`), and the field's present inputs have theirs (`uField`, `uFieldGeom`, `uFieldLook`, `uFieldRes`, `uFieldShape`). Life and Silk still look uniforms up by name.
- Scalar, vector, array, sampler, and matrix setters all go through the cache.
- `ShaderScene::set1f()` makes no raw driver call: it forwards to `UniformCache::set1f`.
- Keep raw `glUniform*` only inside cache implementation. Not yet true: Life, Silk, Acid, Mycelium, Cymatics, the fluid passes (`FluidSim`, `FluidLook`, `FluidParticles`, `CurlFlowScene`), the physics layers, the transition, and several small passes still call `glUniform*` directly.
- Use compile-time keywords for expensive optional features where a uniform branch would still execute both paths on mobile GPUs.

## Incremental migration order

Steps 1, 2, and 4 are done. Step 3 is done for UI blur only. Steps 5 to 9 have not started.

1. Done. Behavior-preserving local cleanup: duplicate dot, unused post-FX, zero-buoyancy temperature fetch, Life normalization. MacCormack keeps its bilerp because sampling `uForward` added a texture fetch and changed half-float rounding.
2. Done. `UiBlurMaskTerms` and `UniformCache` conversion of the UI blur passes.
3. Partly done. Consolidate Life/Silk/UI-blur uniform IDs: UI blur has IDs; Life and Silk do not.
4. Done. Shared `SceneViewTerms` and `SceneGradeTerms` (for `lib_scene_uniforms.glsl` and `lib_scene_grade.glsl`).
5. Not started. `LifeStepTerms` and `FieldFrameTerms`.
6. Not started. `SilkPresentTerms` and relief final-sample contract.
7. Not started. Fluid splat packing and advection specializations.
8. Not started. `GlassFrameTerms`, then migrate Glass styles individually.
9. Not started. Delete obsolete uniforms/helpers after every reader is migrated.

## Validation

- `tools/check_shaders.py <glslc>` in CI (`build-lint.yml`, step "Compile every shader and include").
- `tools/glslcheck/check.mjs` where applicable.
- `core/tests/uniform_memo_test.cpp`.
- `core/tests/uniform_types_test.cpp`.
- `core/tests/style_reads_test.cpp`.
- `core/tests/composite_terms_test.cpp`.
- `core/tests/feedback_motion_test.cpp`.
- `core/tests/liquid_pass_test.cpp`.
- Pixel-diff or golden validation for Life, Silk, Glass, fluid, composite, and UI blur.
- Export/live parity checks.
- AGI Frame Profiler review of ALU, texture, branch, register, and precision counters on a physical device.

## References

- `kb://android/agi/frame-trace/shader-performance`
- `kb://android/games/optimize/optimization-tips`
- `kb://android/develop/ui/views/graphics/opengl/draw`
- `kb://android/develop/ui/views/graphics/opengl/motion`
- `kb://android/develop/ui/views/graphics/opengl/projection`
- `kb://android/develop/ui/views/graphics/opengl/about-opengl`
- `kb://android/games/agdk/configure-graphics`
