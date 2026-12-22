// The C ABI over the songs analysed ahead (geode_song_map_api.h): the analysis is core/output/SongScan, the map, its
// file and the live song core/viz/director/SongMap, both host-tested. No exception leaves it.
#include "api/geode_song_map_api.h"

#include <unistd.h>

#include <string>

#include "audio/ingest/android/TrackDecoder.hpp"
#include "output/SongScan.hpp"
#include "output/Take.hpp"

namespace songmap = geode::viz::songmap;
using geode::audio::ingest::TrackSpan;

struct geode_song_map_job {
    geode_song_map_job(const TrackSpan& track, int64_t durationMs)
        : span(track), analysis(track, durationMs, geode::audio::ingest::openPlatformDecoder) {}
    ~geode_song_map_job() {
        if (span.fd >= 0) ::close(span.fd);
    }
    geode_song_map_job(const geode_song_map_job&) = delete;
    geode_song_map_job& operator=(const geode_song_map_job&) = delete;

    TrackSpan span;  // the descriptor the job owns; the decoder reads a duplicate
    geode::output::SongAnalysis analysis;
};

namespace {

template <typename MapOf>
const char* shapeOf(MapOf mapOf) {
    thread_local std::string out;
    out.clear();
    try {
        out = songmap::shapeText(mapOf());
    } catch (...) {
        out.clear();
    }
    return out.c_str();
}

}  // namespace

extern "C" {

void geode_song_map_directory(const char* path) {
    try {
        songmap::Store::setDirectory(path ? path : "");
    } catch (...) {
        // Nothing is kept; each play is analysed again.
    }
}

geode_song_map_job* geode_song_map_job_create(int fd, int64_t offset, int64_t length, int64_t duration_ms) {
    try {
        return new geode_song_map_job(TrackSpan{fd, offset, length}, duration_ms);
    } catch (...) {
        if (fd >= 0) ::close(fd);
        return nullptr;
    }
}

void geode_song_map_job_destroy(geode_song_map_job* job) { delete job; }

int geode_song_map_job_run(geode_song_map_job* job, int slice_ms) {
    if (!job || job->span.fd < 0) return 0;
    try {
        return job->analysis.run(slice_ms) ? 1 : 0;
    } catch (...) {
        // The codec failed: this track has no map.
        return 0;
    }
}

float geode_song_map_job_progress(const geode_song_map_job* job) { return job ? job->analysis.progress() : 0.0f; }

int geode_song_map_job_play(const geode_song_map_job* job) {
    const songmap::MapPtr map = job ? job->analysis.map() : nullptr;
    songmap::setLive(map);
    return map ? static_cast<int>(map->sections.size()) : 0;
}

void geode_song_map_track(const char* uri) {
    try {
        songmap::setTrack(uri ? uri : "");
    } catch (...) {
        // No memory: a recording made now has no take.
    }
}

const char* geode_take_find(int fd, int64_t offset, int64_t length) {
    namespace take = geode::output::take;
    thread_local std::string out;
    out.clear();
    try {
        const auto t = take::find(fd, offset, length);
        // A take from before the look's params changed cannot be played again as it was.
        const size_t params = static_cast<size_t>(geode_viz_param_count());
        if (!t || take::floats(t->events.front().state[take::kParams]).size() != params) return out.c_str();
        out = t->track + '\n' + std::to_string(t->startMs) + '\n' + std::to_string(t->durationMs) + '\n' + std::to_string(t->width) +
              '\n' + std::to_string(t->height) + '\n' + std::to_string(t->fps) + '\n' + t->events.front().state[take::kScene] + '\n' +
              take::pathOf(fd, offset, length);
    } catch (...) {
        out.clear();
    }
    return out.c_str();
}

const char* geode_song_map_shape(void) { return shapeOf([] { return songmap::live().map; }); }

const char* geode_song_map_kept_shape(int fd, int64_t offset, int64_t length) {
    return shapeOf([&] { return songmap::Store::load(songmap::Store::pathFor(fd, offset, length)); });
}

void geode_song_map_clear(void) { songmap::setLive(nullptr); }

void geode_song_map_tell(int64_t position_ms, int playing, float speed) {
    songmap::tell(static_cast<double>(position_ms), playing != 0, speed);
}

}
