#pragma once
#include <GLES3/gl3.h>

#include <array>
#include <string>
#include <string_view>

#include "api/geode_api.h"
#include "sound/Sheet.hpp"
#include "viz/gl/Program.hpp"
#include "viz/modulation/Reactions.hpp"
#include "viz/modulation/SoundBody.hpp"
#include "viz/gl/Texture.hpp"

namespace geode::viz {

// The sound engine's frame as the uniforms lib_sound.glsl declares: uSound (every scalar), uSoundTex
// (spectrum, waveform and EQ rows), uSoundDrive, the held events and counts (uSoundEvents,
// uSoundCounts), and what the style's own sheet gives it (uSheet).
//
// It lived inside ShaderScene until the simulation scenes (Silk, Fluid, Life, Acid, Cymatics) wanted
// the same frame in their own passes, for lib_relief's tilt and light. One owner of the upload keeps
// every scene reading the frame the same way, so a style and a simulation pass that both say
// SND_BASS_ATT see the same number on the same frame.
//
// Each scene owns its own instance: the ReactSignals stepped here are a pure
// function of the frames step() receives, so live and export (which steps the same frame sequence
// offscreen) hold the same events without a channel back to the renderer's own copy.
class SoundUniforms {
public:
    // uSoundTex: row 0 spectrum, row 1 waveform, row 2 EQ, each resampled to this width (lib_sound), and
    // row 3 the medium chroma, held flat across each pitch class's twelfth so sndChroma reads it exactly.
    static constexpr int kTexWidth = 128;
    static constexpr int kTexRows = 4;
    // GEODE_SOUND_SCALARS rounded up to whole vec4s: uSound[kVec4s].
    static constexpr int kVec4s = (GEODE_SOUND_SCALARS + 3) / 4;

    // GL thread: creates uSoundTex (R32F, kTexWidth x kTexRows), linear where the driver can filter floats.
    void init();
    void release();
    // The style's sheet and the dictionaries it is written in (sound/Sheet): "", or what is wrong with it.
    std::string setSheet(std::string_view dictionaries, std::string_view sheet) { return sheet_.load(dictionaries, sheet); }
    // Keeps the frame, steps the held events from it, and moves what a shader is shown (SoundBody: the bands
    // and band clocks with weight). `hops`: what the sheet steps on, null for none. Call once per update, not per draw.
    void step(const GeodeSoundFrame& frame, float dt, const sound::SheetHops* hops = nullptr);
    // Uploads the kept frame to the program `locs` belongs to, which must be bound (glUseProgram).
    // `drive` is the style's Audio drive slider (SceneParams.audioDrive). The texture goes on `unit`;
    // the active texture unit is left at 0. Names the program never reads cost one dropped call each.
    void upload(UniformCache& locs, float drive, int unit = 3);

    // The engine's own frame, and the one the shaders are shown.
    const GeodeSoundFrame& frame() const { return frame_; }
    const GeodeSoundFrame& shown() const { return shown_; }
    const ReactSignals& signals() const { return signals_; }

private:
    GeodeSoundFrame frame_{};
    GeodeSoundFrame shown_{};
    SoundBody body_;
    ReactSignals signals_;
    sound::Sheet sheet_;
    float events_[4]{};
    Texture tex_;
    std::array<float, kVec4s * 4> scalars_{};
    std::array<float, kTexWidth * kTexRows> texData_{};
};

}  // namespace geode::viz
