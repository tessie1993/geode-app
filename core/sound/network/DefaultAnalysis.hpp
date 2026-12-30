#pragma once
#include <memory>
#include <span>
#include <string_view>

#include "sound/SoundFrame.h"
#include "sound/network/FrameFiller.hpp"
#include "sound/network/Network.hpp"
#include "sound/ops/DrumHits.hpp"
#include "sound/ops/Ports.hpp"
#include "sound/ops/Song.hpp"

namespace geode::sound::net {

// The network every GeodeSoundFrame comes from, as default-network.json describes it: a Document in C++, written from that
// file (DefaultNetwork.inc), so an engine in a test, an export or the app has it with no file to find and no JSON to read.
//
//   tilted, mag ─► Levels ─► SpectrumRow, Tone, Flux, Energy, Stereo
//   mag, punch ─► DrumHits ──┬► Melody ─► Clocks ─► Song ─► Drive ─┐
//   attack ─► Attacks       └► Events (after Flux, Energy) ───────┤
//      ▲          ▲                                               │
//      └──────────┴── the hop before: Drive's eased, Events' silence
Document defaultDocument();
// The same, compiled once for the whole process. Never null: default_analysis_test loads and runs it.
std::shared_ptr<const Program> defaultProgram();

// That network running, for one engine. What is asked of it by name is looked up once, here at the start.
class DefaultAnalysis {
public:
    // The spans of `sources` must outlive this, in place: they are read where they lie.
    DefaultAnalysis(const Format& format, const ops::Sources& sources);
    // The wires point into the operators' memory.
    DefaultAnalysis(const DefaultAnalysis&) = delete;
    DefaultAnalysis& operator=(const DefaultAnalysis&) = delete;

    void step(const Hop& hop) { network_.step(hop, {}); }
    void reset() { network_.reset(); }
    // Every field the file's `frame` fills. The rest of the frame (rms, the waveform, fadeGain) is the engine's.
    void read(GeodeSoundFrame& f) const { filler_.write(f); }

    // Another song on the same stream, between two hops (flow::kNewSong says it on one).
    void newSong() {
        song_->newSong();
        drums_->newSong();
    }
    ops::Song& song() { return *song_; }
    const ops::Song& song() const { return *song_; }
    // What the frame's spectrum is measured against.
    float spectrumPeak() const { return spectrumPeak_[0]; }
    // The silence rule fired and still holds.
    bool silent() const { return ops::on(silent_[0]); }

    // What it gives out by name, for a reader of more than the frame.
    const Network& network() const { return network_; }

private:
    std::span<const float> published(std::string_view name) const;

    Network network_;
    FrameFiller filler_;
    ops::Song* song_;
    ops::DrumHits* drums_;
    std::span<const float> spectrumPeak_;
    std::span<const float> silent_;
};

}  // namespace geode::sound::net
