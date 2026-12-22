#pragma once

#include <atomic>
#include <memory>
#include <mutex>

#include "audio/ingest/PcmRing.hpp"
#include "audio/ingest/SnapshotStitch.hpp"
#include "sound/PlayerSignals.hpp"

struct geode_playout;

namespace geode::sound {
class SharedAnalysis;
}  // namespace geode::sound

// The ring behind a geode_pcm_ring handle, for the API files that read one (geode_ingest_api.cpp,
// geode_viz_api.cpp). The handle shares the ring with every cursor made from it, so destroying the
// handle while a renderer or a cursor still reads only drops the writer's side. A stage holds the handle itself
// (geode::api::holdRing): its frame reads the handle's fields, and a frame can outlive destroy's bounded wait.
struct geode_pcm_ring {
    std::shared_ptr<geode::audio::ingest::PcmRing> ring;
    // geode_pcm_ring_set_playout: the clock of the sink that plays this ring; null reads the newest.
    std::atomic<const geode_playout*> playout{nullptr};
    // geode_pcm_ring_set_layer: a second source every renderer fed this handle hears over it (the mic over
    // the player). Set on the main thread, read once per frame on each render thread.
    mutable std::mutex layerLock{};
    std::shared_ptr<const geode::audio::ingest::PcmRing> layer{};
    // The layer is the mic's ring, whose source is on only while the mic runs. Under layerLock.
    bool layerIsMic = false;
    // geode_pcm_ring_set_snapshots: the writes are a capture's snapshots, stitched onto the capture clock.
    // Writer thread only, like the writes.
    std::unique_ptr<geode::audio::ingest::SnapshotStitch> snapshots{};
    // geode_pcm_ring_tap_*: the Media3 tap's gate and the format its last flush announced. The tap's thread
    // writes the format and reads the gate; the shell sets the gate from the main thread.
    std::atomic<bool> tapOwns{true};
    std::atomic<int> tapSampleRate{0};
    std::atomic<int> tapChannels{0};
    std::atomic<int> tapEncoding{0};
    // A ring kept for the process (geode_pcm_ring_shared): geode_pcm_ring_destroy leaves it alone.
    bool kept = false;
    // The kind it was made as (geode_pcm_ring_create_kind, audio/ingest/RingKinds), -1 for a plain one. Set before the
    // handle is handed out, never after.
    int kind = -1;
    // The ring's one analysis (sound/hop/SharedAnalysis), made when the first renderer hears the ring
    // (geode_viz_feed_ring) and shared with every later one. Its lock is taken only when a renderer's ring changes.
    mutable std::mutex analysisLock{};
    mutable std::shared_ptr<geode::sound::SharedAnalysis> analysis{};
    // The owner's hold (dropped by geode_pcm_ring_destroy) plus one per holdRing: the last to go frees the handle.
    mutable std::atomic<int> holds{1};

    std::shared_ptr<const geode::audio::ingest::PcmRing> layerRing() const {
        std::lock_guard<std::mutex> lock(layerLock);
        return layer;
    }

    // The layer a renderer mixes in now: none while its source is off. The mic's stays layered for the process, so
    // the mic turns on and off with nothing to set here; counted as heard while off, it would keep every renderer on
    // an analysis of its own instead of the ring's shared one. MicInput says when the mic runs, a headset's reopen
    // included. The ring itself is never let go here, so a renderer still mixing it is safe.
    std::shared_ptr<const geode::audio::ingest::PcmRing> heardLayer() const {
        std::lock_guard<std::mutex> lock(layerLock);
        if (layerIsMic && geode::sound::player::micSource() == geode::sound::player::GainSource::kNone) return nullptr;
        return layer;
    }
};

namespace geode::api {
// A hold on the handle, shared by whoever reads it after its owner may have destroyed it (a stage's frames).
std::shared_ptr<const geode_pcm_ring> holdRing(const geode_pcm_ring* ring);
}  // namespace geode::api
