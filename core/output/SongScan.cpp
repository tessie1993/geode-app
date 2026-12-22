#include "output/SongScan.hpp"

#include <algorithm>
#include <chrono>
#include <cstddef>

namespace geode::output {

bool SongScan::hearMs(int64_t ms) {
    targetMs_ += std::max<int64_t>(ms, 1);
    return pump_.deliverMs(targetMs_, *this);
}

bool SongScan::hear(audio::ingest::TrackFeed& feed) {
    return feed.deliver([](void* self, const float* pcm, int frames, int channels, int rate) {
        static_cast<SongScan*>(self)->write(pcm, frames, channels, rate);
    }, this);
}

void SongScan::write(const float* interleaved, int frames, int channels, int sampleRate) {
    if (frames <= 0 || channels <= 0 || sampleRate <= 0) return;
    if (!engine_ || sampleRate != rate_) {
        baseMs_ = heardMs_;
        rate_ = sampleRate;
        written_ = 0;
        hopsSeen_ = 0;
        engine_ = std::make_unique<sound::SoundEngine>(sampleRate);
        // As an export's track: a silent stretch holds the song.
        engine_->setPlayerSource(true);
    }
    for (int at = 0; at < frames; at += kBlockFrames) {
        const int n = std::min(kBlockFrames, frames - at);
        engine_->write(interleaved + static_cast<std::ptrdiff_t>(at) * channels, n, channels);
        written_ += n;
        const int64_t run = engine_->hopsRun();
        for (int64_t age = std::min<int64_t>(run - hopsSeen_, engine_->historyHops()) - 1; age >= 0; --age) {
            const sound::SoundEngine::Hop* hop = engine_->keptHop(static_cast<int>(age));
            if (!hop) continue;
            builder_.hop(baseMs_ + 1000.0 * static_cast<double>(hop->sample) / static_cast<double>(rate_), engine_->hopSeconds(),
                         hop->frame, hop->emotion);
        }
        hopsSeen_ = run;
    }
    heardMs_ = baseMs_ + 1000.0 * static_cast<double>(written_) / static_cast<double>(rate_);
}

viz::songmap::MapPtr SongScan::map() const {
    // Heard to its end only: a decoder that got stuck half way would name the wrong peak and ending.
    if (!pump_.ended() || heardMs_ < kLeastMs) return nullptr;
    return std::make_shared<const viz::songmap::Map>(builder_.finish(static_cast<int64_t>(heardMs_)));
}

bool SongAnalysis::run(int sliceMs) {
    using Clock = std::chrono::steady_clock;
    // The track heard between two looks at the clock.
    constexpr int64_t kStepMs = 500;
    if (done_) return false;
    if (!started_) {
        started_ = true;
        path_ = viz::songmap::Store::pathFor(track_.fd, track_.offset, track_.length);
        map_ = viz::songmap::Store::load(path_);
        if (!map_) {
            if (auto source = audio::ingest::openTrack(track_, 0, openDecoder_)) scan_ = std::make_unique<SongScan>(std::move(source));
        }
        done_ = !scan_;
        return !done_;
    }
    const auto until = Clock::now() + std::chrono::milliseconds(std::max(sliceMs, 1));
    while (scan_->hearMs(kStepMs)) {
        if (Clock::now() >= until) return true;
    }
    map_ = scan_->map();
    // A map that cannot be kept (no room) still serves this play.
    if (map_) viz::songmap::Store::save(path_, *map_);
    scan_.reset();
    done_ = true;
    return false;
}

float SongAnalysis::progress() const {
    if (done_) return 1.0f;
    if (!scan_ || durationMs_ <= 0) return 0.0f;
    return std::clamp(static_cast<float>(scan_->heardMs()) / static_cast<float>(durationMs_), 0.0f, 1.0f);
}

}  // namespace geode::output
