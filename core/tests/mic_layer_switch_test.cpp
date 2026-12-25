// Host test for the mic's layer over the player's ring while renderers hold it (geode_pcm_ring::heardLayer): the
// layer counts only while the mic runs, so with the mic off every stage reads the ring's one shared analysis, ahead
// of the speaker, and with it on each hears its own mix. Registered in core/tests/host-tests.txt, under
// ThreadSanitizer and AddressSanitizer too.
//
// Why: the mic's ring is layered for the process. Counted as heard with the mic off, it kept every stage on an
// analysis of its own, read before it had run: beats a frame late and one analysis thread per stage.
//
// The model stage reads the handle as geode_viz_feed_ring does (the renderer itself needs GL).
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <functional>
#include <memory>
#include <thread>
#include <vector>

#include "api/geode_api.h"
#include "api/geode_ingest_handles.hpp"
#include "audio/ingest/LayerMix.hpp"
#include "audio/ingest/MicInput.hpp"
#include "sound/hop/SharedAnalysis.hpp"
#include "sound/interp/FrameBlend.hpp"

using geode::audio::ingest::Cursor;
using geode::audio::ingest::LayerMix;
using geode::audio::ingest::MicInput;
using geode::audio::ingest::MicRequest;
using geode::audio::ingest::MicStream;
using geode::audio::ingest::MicStreams;
using geode::audio::ingest::PcmRing;
using geode::sound::SharedAnalysis;

namespace {

int failures = 0;
void check(bool ok, const char* what) {
    if (!ok) {
        std::fprintf(stderr, "FAIL: %s\n", what);
        failures++;
    }
}

constexpr int kRate = 48000;
constexpr int kBlock = 512;

struct FakeStream final : MicStream {
    explicit FakeStream(bool ok) : ok_(ok) {}
    bool start() override { return ok_; }
    const void* id() const override { return this; }
    const bool ok_;
};

struct FakeStreams final : MicStreams {
    std::unique_ptr<MicStream> open(const MicRequest&, MicInput&) override {
        auto stream = std::make_unique<FakeStream>(startOk);
        live = stream.get();
        return stream;
    }
    bool startOk = true;
    const void* live = nullptr;
};

// A kick on every beat at 120 bpm, stereo.
std::vector<float> kicks(int64_t from, int frames) {
    std::vector<float> out(static_cast<size_t>(frames) * 2);
    for (int i = 0; i < frames; ++i) {
        const double u = static_cast<double>((from + i) % (kRate / 2)) / kRate;
        const auto v = static_cast<float>(0.8 * std::exp(-u * 25.0) * std::sin(2.0 * 3.14159265358979 * 60.0 * u));
        out[static_cast<size_t>(2 * i)] = v;
        out[static_cast<size_t>(2 * i + 1)] = v;
    }
    return out;
}

// The layer follows the mic: no other call is made between these checks, and the ring's layer itself never changes.
void testLayerFollowsTheMic() {
    geode_pcm_ring* player = geode_pcm_ring_shared(GEODE_PCM_RING_PLAYER);
    geode_pcm_ring* mic = geode_pcm_ring_shared(GEODE_PCM_RING_MIC);
    FakeStreams streams;
    MicInput input(streams);
    check(player->heardLayer() == nullptr, "mic never on: no layer is heard");
    streams.startOk = false;
    check(!input.start(mic->ring, kRate, false) && player->heardLayer() == nullptr, "a mic that would not start is not heard");
    streams.startOk = true;
    for (int i = 0; i < 3; ++i) {
        check(input.start(mic->ring, kRate, i % 2 == 0) && player->heardLayer() == mic->ring, "mic on: its ring is heard");
        input.stop();
        check(player->heardLayer() == nullptr, "mic off: no layer is heard");
    }
    input.start(mic->ring, kRate, false);
    input.onClosed(streams.live, true, 0);
    check(input.active() && player->heardLayer() == mic->ring, "a headset's reopen keeps the mic heard");
    input.onClosed(streams.live, false, 0);
    check(!input.active() && player->heardLayer() == nullptr, "a mic that ended on its own is not heard");
    check(player->layerRing() == mic->ring && mic->heardLayer() == nullptr, "the rings stay layered, one way");

    // Another ring's layer has no switch: it is heard as set.
    geode_pcm_ring* over = geode_pcm_ring_create(1 << 12, 2, 0);
    geode_pcm_ring* under = geode_pcm_ring_create(1 << 12, 2, 0);
    geode_pcm_ring_set_layer(under, over);
    check(under->heardLayer() == over->ring, "a layer that is not the mic is always heard");
    geode_pcm_ring_set_layer(under, mic);
    check(under->heardLayer() == nullptr, "the mic over another ring is heard only while it runs");
    geode_pcm_ring_set_layer(under, nullptr);
    check(under->heardLayer() == nullptr, "removed");
    geode_pcm_ring_destroy(under);
    geode_pcm_ring_destroy(over);
}

// One stage's feed, on its own thread, as geode_viz_feed_ring runs it.
struct Stage {
    std::shared_ptr<const PcmRing> layerRing;
    std::unique_ptr<LayerMix> layer;
    std::unique_ptr<Cursor> cursor;
    SharedAnalysis::Listening listening;
    int64_t mixed = 0;

    // The analysis this frame reads: the ring's shared one, null for the stage's own.
    std::shared_ptr<SharedAnalysis> frame(const geode_pcm_ring& ring) {
        if (auto now = ring.heardLayer(); now != layerRing) {
            layer.reset();
            layerRing = std::move(now);
            if (layerRing) layer = std::make_unique<LayerMix>(*layerRing);
        }
        if (!cursor) cursor = std::make_unique<Cursor>(*ring.ring);
        if (!listening.shared()) {
            std::lock_guard<std::mutex> lock(ring.analysisLock);
            if (!ring.analysis) ring.analysis = std::make_shared<SharedAnalysis>(ring.ring);
            listening = SharedAnalysis::Listening(ring.analysis);
        }
        for (int run = 0; run < 4; ++run) {
            const Cursor::Take take = cursor->take();
            if (take.frames <= 0) break;
            if (!layer) continue;
            const float* block = layer->mixed(cursor->interleaved(), take.frames, cursor->channels(), take.sampleRateHz);
            if (block != cursor->interleaved()) mixed += take.frames;
        }
        if (layer) (void)layer->takeAlone();
        return layer ? nullptr : listening.shared();
    }
};

// Two stages on their own threads while the song and the mic are written on theirs and the mic is toggled.
void testStagesSwitchWhileTheyHoldTheRing() {
    geode_pcm_ring* player = geode_pcm_ring_shared(GEODE_PCM_RING_PLAYER);
    geode_pcm_ring* mic = geode_pcm_ring_shared(GEODE_PCM_RING_MIC);
    FakeStreams streams;
    MicInput input(streams);
    std::atomic<bool> stop{false};
    // The song is there before the first frame: a stage that asks an empty ring what it holds is told nothing.
    geode_pcm_ring_write_f32(player, kicks(0, kBlock).data(), kBlock, 2, kRate, nullptr);
    std::thread song([&] {
        for (int64_t at = kBlock; !stop.load(); at += kBlock) {
            const std::vector<float> block = kicks(at, kBlock);
            geode_pcm_ring_write_f32(player, block.data(), kBlock, 2, kRate, nullptr);
            std::this_thread::sleep_for(std::chrono::milliseconds(1));
        }
    });
    std::thread room([&] {
        const std::vector<float> block(kBlock, 0.05f);
        while (!stop.load()) {
            input.onAudio(block.data(), kBlock);  // refused while the mic is off
            std::this_thread::sleep_for(std::chrono::milliseconds(1));
        }
    });

    constexpr int kStages = 2;
    std::atomic<int64_t> frames[kStages]{};
    std::atomic<bool> shared[kStages]{};
    std::atomic<int64_t> mixed[kStages]{};
    std::atomic<bool> same{true};
    std::atomic<bool> read{true};
    std::vector<std::thread> stages;
    for (int s = 0; s < kStages; ++s) {
        stages.emplace_back([&, s] {
            Stage stage;
            geode::sound::interp::FrameReader reader;
            while (!stop.load()) {
                const auto heard = stage.frame(*player);
                if (heard) {
                    if (heard->ring().headFrames() <= 0 || !heard->hears(*player->ring)) same = false;
                    GeodeSoundFrame frame{};
                    geode::sound::Emotion::State feel{};
                    geode::sound::interp::Hits hits;
                    // The speaker trails the writer by the sink's buffer: the analysis has run past it.
                    const int64_t speaker = heard->ring().headFrames() - kRate / 2;
                    if (speaker > kRate / 2 && !reader.read(heard->thread(), speaker, frame, feel, hits)) read = false;
                }
                shared[s] = heard != nullptr;
                mixed[s] = stage.mixed;
                frames[s].fetch_add(1);
                std::this_thread::sleep_for(std::chrono::microseconds(500));
            }
        });
    }
    bool stuck = false;  // one wait that ran out fails the ones after it at once
    const auto settle = [&](const std::function<bool(int)>& done) {
        if (stuck) return false;
        const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(20);
        for (int s = 0; s < kStages; ++s) {
            // Two whole frames begun after the switch, so none that read the old state is taken for the new.
            const int64_t from = frames[s].load();
            while (frames[s].load() < from + 2 || !done(s)) {
                if (std::chrono::steady_clock::now() > deadline) return !(stuck = true);
                std::this_thread::sleep_for(std::chrono::microseconds(200));
            }
        }
        return true;
    };

    check(settle([&](int s) { return shared[s].load(); }), "mic off: every stage reads the shared analysis");
    for (int i = 0; i < 6; ++i) {
        const int64_t before[kStages] = {mixed[0].load(), mixed[1].load()};
        geode_pcm_ring_begin_epoch(mic);
        check(input.start(mic->ring, kRate, false), "the mic starts");
        check(settle([&](int s) { return !shared[s].load() && mixed[s].load() > before[s]; }),
              "mic on: every stage hears its own mix of the song and the room");
        input.stop();
        geode_pcm_ring_begin_epoch(mic);
        check(settle([&](int s) { return shared[s].load(); }), "mic off again: back on the shared analysis");
        check(player->analysis->thread().running(), "the shared analysis ran on through the mic");
    }
    // As fast as a person never toggles: no stage may meet a layer that has gone.
    for (int i = 0; i < 200; ++i) {
        input.start(mic->ring, kRate, false);
        std::this_thread::sleep_for(std::chrono::microseconds(100 * (i % 7)));
        input.stop();
    }
    check(settle([&](int s) { return shared[s].load(); }), "after many toggles: on the shared analysis");
    stop = true;
    for (std::thread& t : stages) t.join();
    song.join();
    room.join();
    check(same.load(), "both stages read the player ring's one analysis");
    check(read.load(), "the shared analysis has the speaker's sample, before and after the mic");
    check(!player->analysis->thread().running(), "the last stage gone stops it");
}

// A seek drops what the sink still held, and the shared analysis, ahead of the speaker, has heard it. Its hits are
// never played: the renderer passes them over at the new stream (Renderer::resetAudio) before its next read.
void testASeekFiresNoUnplayedHit() {
    PcmRing ring(1 << 17, 2, 1 << 12);
    geode::sound::AnalysisThread at(ring, false);
    const auto write = [&](int64_t songFrom, int frames, bool silent) {
        for (int done = 0; done < frames; done += kBlock) {
            std::vector<float> block = kicks(songFrom + done, kBlock);
            if (silent) std::fill(block.begin(), block.end(), 0.0f);
            ring.writeFloat(block.data(), kBlock, 2, kRate);
            at.pump(0.0f);
        }
    };
    write(0, 2 * kRate, false);
    const int64_t speaker = ring.headFrames() - 3 * kRate / 4;  // a beat and a half still in the sink
    GeodeSoundFrame out{};
    geode::sound::Emotion::State feel{};
    geode::sound::interp::Hits hits;
    geode::sound::interp::FrameReader fires;
    geode::sound::interp::FrameReader passes;
    fires.read(at, speaker, out, feel, hits);
    passes.read(at, speaker, out, feel, hits);
    ring.beginEpoch();
    const int64_t start = ring.headFrames();
    write(0, kBlock * 8, true);
    fires.read(at, start + kBlock, out, feel, hits);
    check(out.kick > 0.0f, "seek: without the pass the unplayed beat would fire");
    passes.heardThrough(at, start - 1);
    check(passes.read(at, start + kBlock, out, feel, hits) && out.kick == 0.0f, "seek: the unplayed beat does not fire");
}

}  // namespace

int main() {
    testLayerFollowsTheMic();
    testStagesSwitchWhileTheyHoldTheRing();
    testASeekFiresNoUnplayedHit();
    if (failures == 0) std::printf("mic_layer_switch_test passed\n");
    return failures == 0 ? 0 : 1;
}
