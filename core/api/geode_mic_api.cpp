// Live input's C ABI (audio/ingest/MicInput over audio/ingest/android/OboeMic): one microphone for the process.
// Android only; marshalled by geode_ingest_jni.cpp.
#include "api/geode_api.h"
#include "api/geode_ingest_handles.hpp"
#include "audio/ingest/MicInput.hpp"
#include "audio/ingest/android/OboeMic.hpp"
#include "sound/PlayerSignals.hpp"

namespace {

geode::audio::ingest::MicInput& mic() {
    static geode::audio::ingest::MicInput input(geode::audio::ingest::oboeMicStreams());
    return input;
}

}  // namespace

extern "C" {

int geode_mic_start(int device_rate_hz, int unprocessed) {
    const geode_pcm_ring* ring = geode_pcm_ring_shared(GEODE_PCM_RING_MIC);
    if (!ring) return 0;
    if (!mic().start(ring->ring, device_rate_hz, unprocessed != 0)) return 0;
    // The preset sets the room the analysis's automatic gain assumes until it has heard a quieter one.
    using geode::sound::player::GainSource;
    geode::sound::player::setMicSource(unprocessed != 0 ? GainSource::kMic : GainSource::kMicVoice);
    return 1;
}

void geode_mic_stop(void) {
    mic().stop();
    geode::sound::player::setMicSource(geode::sound::player::GainSource::kNone);
}

int geode_mic_active(void) { return mic().active() ? 1 : 0; }

}  // extern "C"
