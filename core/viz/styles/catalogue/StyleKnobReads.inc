// Shader styles and 3D presents whose shaders read none of the style knobs (lib_scene_uniforms' uKnob). Pulse ..
// Space (catalogue::Scope::Knobs) reach every other one, so a knob on screen moves something. style_reads_test holds
// both directions to the shaders: a style not listed must read uKnob, a listed one must not.
// Included by Catalogue.cpp with an X(id) macro.
#define GEODE_NO_KNOB_STYLES(X) X("morph_world")
