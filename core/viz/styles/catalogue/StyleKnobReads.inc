// The style knobs (lib_scene_uniforms' uKnob[0..5]) a shader style or 3D present reads, where it is not all six: bit k
// is knob k (k0 Pulse, k1 Texture, k2 Flow, k3 Tone, k4 Build, k5 Space), so 0b001000 reads Tone alone. Each knob
// (catalogue::Scope::KnobPulse .. KnobSpace) reaches only the styles that read it, so a knob on screen or in a picker
// moves something. style_reads_test holds every style's mask, listed or not, to its shader's reads.
// Included by Catalogue.cpp with an X(id, mask) macro.
#define GEODE_STYLE_KNOB_READS(X) \
    X("morph_world", 0b000000)  /* reads none */ \
    X("pool", 0b001000)         /* Tone alone */ \
    X("mandala_dome", 0b111011) /* no Flow */
