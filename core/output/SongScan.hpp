#pragma once
#include <cstdint>
#include <memory>
#include <string>
#include <utility>

#include "audio/ingest/TrackPump.hpp"
#include "sound/SoundEngine.hpp"
#include "viz/director/SongMap.hpp"

// A whole track heard once, ahead, by the engine that hears it live, into the song map the director plans from
// (viz/director/SongMap). It runs in slices, so whoever drives it can stop between two of them and say how far it
// is. The decoder is a TrackSource (audio/ingest/TrackPump), so a host test drives it with a fake. One thread.
namespace geode::output {

class SongScan final : private audio::ingest::TrackListener {
public:
    explicit SongScan(std::unique_ptr<audio::ingest::TrackSource> source, audio::ingest::TrackPump::Clock now = std::chrono::steady_clock::now)
        : pump_(0, std::move(source), std::move(now)) {}

    // Hears up to `ms` more of the track; false once it has ended (or its decoder stopped giving audio).
    bool hearMs(int64_t ms);
    // How much of the track has been heard.
    int64_t heardMs() const { return static_cast<int64_t>(heardMs_); }
    // The map, once hearMs() was false; null when the track did not play to its end or hardly anything was heard.
    viz::songmap::MapPtr map() const;

private:
    // Less than this tells nothing about a song.
    static constexpr double kLeastMs = 3000.0;
    // Frames written to the engine at a time: far fewer hops than it keeps, so none is missed.
    static constexpr int kBlockFrames = 4096;

    bool hear(audio::ingest::TrackFeed& feed) override;
    void write(const float* interleaved, int frames, int channels, int sampleRate);

    audio::ingest::TrackPump pump_;
    std::unique_ptr<sound::SoundEngine> engine_;
    int rate_ = 0;
    double baseMs_ = 0.0;  // where the engine's first sample lies (a rate change starts another engine)
    double heardMs_ = 0.0;
    int64_t written_ = 0;
    int64_t hopsSeen_ = 0;
    int64_t targetMs_ = 0;
    viz::songmap::Builder builder_;
};

// One track's map: the kept one when there is one (songmap::Store), else a scan whose map is then kept. The player's
// side runs one ahead of the play, and an export runs one when it renders a track nobody has played. Any one thread.
class SongAnalysis {
public:
    // `track`'s descriptor is the caller's, open for as long as this lives. `durationMs` only tells the progress (0: unknown).
    SongAnalysis(const audio::ingest::TrackSpan& track, int64_t durationMs, audio::ingest::DecoderOpener openDecoder)
        : track_(track), durationMs_(durationMs), openDecoder_(std::move(openDecoder)) {}

    // Works for about `sliceMs`; false once there is nothing more to do.
    bool run(int sliceMs);
    float progress() const;
    // The map once run() was false; null for a track that cannot be decoded to its end.
    viz::songmap::MapPtr map() const { return map_; }

private:
    audio::ingest::TrackSpan track_;
    int64_t durationMs_;
    audio::ingest::DecoderOpener openDecoder_;
    std::string path_;
    std::unique_ptr<SongScan> scan_;
    viz::songmap::MapPtr map_;
    bool started_ = false;
    bool done_ = false;
};

}  // namespace geode::output
