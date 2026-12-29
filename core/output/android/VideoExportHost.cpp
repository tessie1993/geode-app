#include "output/android/VideoExportHost.hpp"

#include <unistd.h>

#include <cerrno>
#include <chrono>
#include <thread>

#include "api/geode_export_job_api.h"
#include "api/geode_viz_internal.hpp"
#include "output/android/EncoderGl.hpp"
#include "output/android/MediaCodecSink.hpp"

namespace geode::output::videoexport {

namespace {

// How long the track is analysed between two looks at the cancel.
constexpr int kSongSliceMs = 100;

class AndroidHost final : public Host {
public:
    explicit AndroidHost(const Setup& setup) : setup_(setup) {}
    ~AndroidHost() override {
        closeScene();
        closeSurface();
    }

    // A second call starts the file over: nothing of the first may be left past the new end.
    std::unique_ptr<sink::Codecs> codecs() override {
        if (wroteOutput_ && ::ftruncate(setup_.outputFd, 0) != 0) return nullptr;
        wroteOutput_ = true;
        return sink::mediaCodecs(setup_.outputFd);
    }

    // Every byte the sample names, or as many as the scratch holds.
    int readAudio(const AudioSample& sample, uint8_t* out) override {
        if (setup_.audioFd < 0) return -1;
        int read = 0;
        while (read < sample.size) {
            const ssize_t n = ::pread(setup_.audioFd, out + read, static_cast<size_t>(sample.size - read),
                                      static_cast<off_t>(sample.offset + read));
            if (n < 0 && errno == EINTR) continue;
            if (n < 0) return -1;
            if (n == 0) break;
            read += static_cast<int>(n);
        }
        return read;
    }

    void idleWait() override { std::this_thread::sleep_for(std::chrono::microseconds(kIdleWaitUs)); }

    const char* openSurface(void* window) override { return gl_.open(window, /*lowPriority=*/true); }

    // The export's prepare order: the renderer, the job on the track, its begin, the look, then the warm-up.
    // Native merges the look's reactions under the hand mask the begin pins, so the look goes in between.
    const char* prepareScene(const Scene& scene) override {
        viz_ = geode_viz_create(setup_.assets, setup_.cacheDir.c_str());
        if (!viz_) return "native renderer could not be created";
        // The export job owns the descriptor it is given.
        const int fd = setup_.trackFd >= 0 ? ::dup(setup_.trackFd) : -1;
        if (fd < 0) return "the track cannot be opened";
        job_ = geode_export_job_create(viz_, fd, setup_.trackOffset, setup_.trackLength, scene.fps,
                                       setup_.rangeStartMs);
        if (!job_) return "export job not created";
        const std::string& sceneId = setup_.take ? setup_.take->events.front().state[take::kScene] : setup_.sceneId;
        const int64_t handMask =
            geode_export_job_begin(job_, setup_.width, setup_.height, sceneId.c_str(),
                                   setup_.entitled ? 1 : 0,
                                   scene.durationMs);
        if (handMask < 0) {
            error_ = "native renderer cannot draw \"" + sceneId + "\"";
            return error_.c_str();
        }
        pushLook();
        fps_ = scene.fps;
        if (setup_.seed) geode::api::vizPinSeed(viz_, *setup_.seed);
        if (setup_.take) {
            play_ = std::make_unique<take::Player>(setup_.take);
            geode::api::vizPinSeed(viz_, setup_.take->seed);
            geode::api::vizPinDirector(viz_, setup_.take->directed());
        }
        // The Auto Director's song map: the kept one, or the track is analysed now. Without one it stays out.
        while (geode_export_job_song(job_, kSongSliceMs)) {
            if (scene.cancelled && scene.cancelled->load(std::memory_order_relaxed)) return "cancelled";
        }
        // The take's first look, over the one above, and its own say on the director.
        perform(0);
        // A track it cannot hear fails the render; it used to export a picture the silence rule froze (#999 F1).
        if (!geode_export_job_warm(job_)) return "the track's audio could not be heard";
        return nullptr;
    }

    const char* prepareMark(int64_t lengthMs) override {
        if (const char* problem = prepareLyrics()) return problem;
        if (setup_.markPlacement == 0) return nullptr;
        mark_ = geode_export_watermark_create(setup_.assets, setup_.markRgba.data(), setup_.markWidth,
                                              setup_.markHeight, setup_.markPlacement, setup_.markCorner, lengthMs);
        const char* problem = mark_ ? geode_export_pass_error(mark_) : "out of memory";
        if (problem && problem[0] != '\0') {
            error_ = std::string("watermark pass failed: ") + problem;
            return error_.c_str();
        }
        return nullptr;
    }

    bool renderFrame(int64_t frame) override {
        perform(frame * 1000 / fps_);
        return geode_export_job_frame(job_, frame, 0) != 0;
    }

    const char* present(int64_t ptsNs, int64_t timeMs) override {
        if (lyrics_) drawLyrics(setup_.rangeStartMs + timeMs);
        if (mark_) geode_export_watermark_draw(mark_, setup_.width, setup_.height, timeMs);
        return gl_.present(ptsNs) ? nullptr : "eglSwapBuffers failed";
    }

    // Each of these deletes GL names, so all of it runs while the context is still current.
    void closeScene() override {
        if (mark_) geode_export_pass_destroy(mark_);
        mark_ = nullptr;
        if (lyrics_) geode_export_pass_destroy(lyrics_);
        lyrics_ = nullptr;
        if (job_) geode_export_job_destroy(job_);
        job_ = nullptr;
        if (viz_) geode_viz_destroy(viz_);
        viz_ = nullptr;
    }

    void closeSurface() override { gl_.close(); }

private:
    const char* prepareLyrics() {
        if (!setup_.lyrics) return nullptr;
        setup_.lyrics->rewind();
        lyrics_ = geode_export_lyrics_create(setup_.assets);
        const char* problem = lyrics_ ? geode_export_pass_error(lyrics_) : "out of memory";
        if (problem && problem[0] != '\0') {
            error_ = std::string("lyrics pass failed: ") + problem;
            return error_.c_str();
        }
        return nullptr;
    }

    // The line sung at `songMs`, whatever part of the song the video covers.
    void drawLyrics(int64_t songMs) {
        const auto& times = setup_.lyrics->times();
        geode_lyrics_cue cue{};
        geode_lyrics_cue_at(times.data(), static_cast<int>(times.size()), songMs, setup_.reducedMotion ? 0 : 1, &cue);
        loadLine(cue.previous, cue.line);
        loadLine(cue.line, cue.previous);
        geode_export_lyrics_draw(lyrics_, setup_.width, setup_.height, &cue);
    }

    void loadLine(int line, int keep) {
        if (line < 0 || geode_export_lyrics_has(lyrics_, line)) return;
        LyricsFeed::Tile tile;
        setup_.lyrics->take(line, &tile);
        geode_export_lyrics_put(lyrics_, line, keep, tile.rgba.data(), tile.width, tile.height);
    }

    // The changes the take holds up to `ms` of the video.
    void perform(int64_t ms) {
        if (!play_) return;
        uint32_t changed = 0;
        if (const take::State* state = play_->at(ms, &changed)) geode::api::vizPerform(viz_, *state, changed);
    }

    // The look as the live renderer takes it, on the scene being drawn, then the underlay.
    void pushLook() {
        if (setup_.lookSet) {
            geode_viz_look look{};
            look.scene_id = setup_.sceneId.c_str();
            look.params = setup_.params.empty() ? nullptr : setup_.params.data();
            look.param_count = static_cast<int>(setup_.params.size());
            look.lfos = setup_.lfos.c_str();
            look.adsrs = setup_.adsrs.c_str();
            look.tuning = setup_.soundTuning.empty() ? nullptr : setup_.soundTuning.data();
            look.tuning_count = static_cast<int>(setup_.soundTuning.size());
            look.reactions = setup_.hasReactions ? setup_.reactions.c_str() : nullptr;
            look.reduced_motion = setup_.reducedMotion ? 1 : 0;
            look.transition_id = setup_.transitionId.c_str();
            look.transition_ms = setup_.transitionMs;
            geode_viz_set_look(viz_, &look);
        }
        if (setup_.underlay.empty()) {
            geode_viz_set_underlay_rgba(viz_, nullptr, 0, 0, setup_.underlayBlend, setup_.underlayAmount);
        } else {
            geode_viz_set_underlay_rgba(viz_, setup_.underlay.data(), setup_.underlayWidth, setup_.underlayHeight,
                                        setup_.underlayBlend, setup_.underlayAmount);
        }
    }

    const Setup& setup_;
    std::string error_;
    EncoderGl gl_;
    geode_viz* viz_ = nullptr;
    geode_export_job* job_ = nullptr;
    geode_export_pass* mark_ = nullptr;
    geode_export_pass* lyrics_ = nullptr;
    std::unique_ptr<take::Player> play_;
    int fps_ = 1;
    bool wroteOutput_ = false;
};

}  // namespace

std::unique_ptr<Host> androidHost(const Setup& setup) { return std::make_unique<AndroidHost>(setup); }

}  // namespace geode::output::videoexport
