// The shader include allow-list: every `//#include <name>` a shader may use.
//
// The one source of truth. core/viz/glsl/ShaderSource.cpp pastes this file into its
// kIncludes array; tools/check_shaders.py and tools/glslcheck/check.mjs
// read it as text. Keep it to `"name",` entries and `//`
// line comments: the readers take every double-quoted name outside a comment.
// A new lib_*.glsl in app/src/main/assets/shaders must be added here, or it
// fails on the phone and in both checks as an unknown include.

"lib_palette",
// A body's own picture with its edges smoothed (core/viz/styles/burst/BodyPicture).
"lib_body_edge",
// Crystal Tumble's colour field (core/viz/styles/solids); after lib_palette.
"lib_dream",
"lib_scene_uniforms",
"lib_scene_grade",
"lib_sdf3",
"lib_touch",
"lib_psrdnoise2",
"lib_particle_common",
"lib_particle_shade",
"lib_scene_motion",
"lib_dmt",
"lib_camera",
// The vertex stages (quad_vert and a style's own <id>_vert) and the per-frame state they publish: lib_frame is the
// shared descriptors and the owner's maths, lib_frame_vert publishes it as `flat` varyings, lib_frame_frag reads it.
"lib_quad",
"lib_frame",
"lib_frame_vert",
"lib_frame_frag",
// The sound engine's frame (core/sound): uSound, uSoundTex and the SND_* names.
"lib_sound",
// The feedback pass's UV transform (core/viz/liquid/FeedbackMotion.hpp); liquid_frag.
"lib_feedback",
// A style's own distances as gl_FragDepth, which sparks are drawn against (core/viz/sparks/SparkLayer).
"lib_depth",
// The simulation scenes' shared 2.5D look (parallax relief, light, eight materials); after lib_sound.
"lib_relief",
// A simulation presented in 3D on the camera rig (core/viz/styles/life/FieldPresent); its march comes after the present's colours.
"lib_field3d",
"lib_field3d_march",
// Grow and layers (Spawn, Fractal, Front layer, Back layer) as the family libraries draw them; lib_scene_uniforms includes it.
"lib_grow",
// The shape graph (core/viz/styles/shared/ShapeGraph) as a distance field, melted into a style's own by Shapes; after lib_scene_uniforms.
"lib_shapes",
// One library per style family (core/viz/styles/catalogue/Catalogue.cpp): the styles of a family share it.
"lib_arbor",
"lib_bulb",
"lib_chrys",
"lib_lucid",
"lib_dive",
"lib_glass",
"lib_nebula",
"lib_terra",
"lib_truchet",
"lib_foam",
"lib_flame",
"lib_opal",
"lib_hollow",
"lib_prism",
"lib_fluor",
"lib_loom",
"lib_shard",
"lib_petal",
"lib_fold",
// The depth layers (far fractal, warped haze) and the Formula folds the Shard, Prism and Fluor families share.
"lib_strata",
// The depth layers and formulas (midground haze, far fractal, uFormula) that lib_loom, lib_petal and lib_fold include at their end.
"lib_layers",
// Their second halves, included after the style's own map: the march that calls it (no prototypes).
// The five older families' field (the style's map through one entry point, where Grow wraps it).
"lib_arbor_field",
"lib_bulb_field",
"lib_chrys_field",
"lib_lucid_field",
"lib_flame_march",
"lib_opal_march",
"lib_hollow_march",
"lib_prism_march",
"lib_fluor_march",
"lib_loom_march",
"lib_shard_march",
"lib_petal_march",
// Fold's read of the style's map (foldAt, the one FOLD_AT names), which every Fold march includes first.
"lib_fold_at",
// Fold has five marches, one to a kind of fractal; each style includes lib_fold and one of them.
"lib_fold_march_glow",
"lib_fold_march_cone",
"lib_fold_march_slice",
"lib_fold_march_pair",
"lib_fold_march_probe",
// The older families' fields, included after the style's own map: the one entry that calls it (no prototypes).
"lib_terra_field",
"lib_truchet_field",
"lib_glass_field",
"lib_nebula_field",
// The neon set (five loose styles): normalized shape controls, the palette pull, shared sound drives.
"lib_neon",
// Morph World's space: the World Genome's operator chain and its three render modes (core/viz/world).
"lib_world",
// Every style's shape as normalized inputs (shellMap, shellKnob) and the grow hooks on its own field
// (SHELL_FIELD3, SHELL_FIELD2); after lib_scene_uniforms.
"lib_shell",
// The shading pass (soft shadows, step glow, escape colour) the raymarched families share; lib_strata, lib_loom,
// lib_petal, lib_fold and lib_bulb include it. Its two halves that read a field come after it: Fold's surface
// marches include lib_fold_shade, the lit Bulb members lib_bulb_shade after lib_bulb_field.
"lib_shade",
"lib_fold_shade",
"lib_bulb_shade",
// Stage dressing worked out from the ray alone (tubes, cables, sparks, spikes, shafts, contours); after lib_scene_uniforms.
"lib_rig",
