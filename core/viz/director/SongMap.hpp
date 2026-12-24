#pragma once
#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <memory>
#include <mutex>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "sound/Emotion.hpp"
#include "sound/SoundFrame.h"

// The whole song, read before the director directs it (owner: "a director ... only with preanalyzed tracks").
//
// Live, the sound engine has no future: Form hears a section one bar after it began and names it a bar later, a drop
// is a surprise, and the song's peak is unknown until it has passed. A song map is the same engine run over the whole
// track first (output/SongScan), and read back with hindsight:
//
//   track ─► SoundEngine, as live ─► Builder: half-second rows ─► section starts, where the 8 s before and the 8 s
//      after differ most ─► names, by how each whole section sounds ─► states, energies, builds and drops
//
// The director then knows where it is, what this section sounds like as a whole, when the next one starts and which
// section is the song's peak. The rows are plain seconds: no tempo is preferred or needed, and a start moves to a
// downbeat only where the tracker heard one near it.
//
// Kept as one small binary file a track in the app's own storage (encode/decode, Store), and never sent anywhere.
// This header is all a renderer needs (types, the live song's clock, the follower); the builder, the codec and the
// store are in SongMap.cpp.
namespace geode::viz::songmap {

// Ids are Form's slots: Director::kSectionSlots of them.
inline constexpr int kIds = 8;
// How finely a map keeps the song's loudness, for the picture of it the player draws.
inline constexpr int kLevels = 200;

struct Section {
    int64_t startMs = 0;
    int id = 0;                         // 0 .. kIds-1, in order of first appearance; a section that comes back keeps its id
    int state = GEODE_SECTION_VERSE;    // GEODE_SECTION_*, never a build: a build is the end of the section before a drop
    bool drop = false;                  // it opens on a drop
    int64_t buildMs = 0;                // drop: where the build that leads to it begins; else startMs
    float energy = 0.5f;                // 0..1 against the rest of this song
    // How the section feels as a whole.
    float valence = 0.0f;
    float arousal = 0.5f;
    float tension = 0.3f;
    float sharpness = 0.0f;
    sound::Emotion::GemsVec gems{};
    int scale = -1;
    int root = 0;
    bool operator==(const Section&) const = default;

    sound::Emotion::State feeling() const {
        sound::Emotion::State s;
        s.valence = valence;
        s.energy = arousal;
        s.tension = tension;
        s.sharpness = sharpness;
        s.gems = gems;
        s.scale = scale;
        s.root = root;
        s.confidence = 1.0f;
        return s;
    }
};

struct Map {
    int64_t durationMs = 0;
    float bpm = 0.0f;  // the tempo heard longest, 0 for none
    int key = -1;      // tonic 0..11, + 12 for minor; -1 for none
    std::vector<Section> sections;  // by startMs, the first at 0; never empty in a usable map
    std::array<uint8_t, kLevels> levels{};  // the loudness of equal stretches of the song, 255 its loudest
    bool operator==(const Map&) const = default;

    // The section playing at `ms`; the first one before the start, the last past the end.
    int sectionAt(double ms) const {
        int found = 0;
        for (size_t i = 1; i < sections.size() && static_cast<double>(sections[i].startMs) <= ms; ++i) found = static_cast<int>(i);
        return found;
    }
    // Where section `id` is first heard, and how often it has been before section `index`: its return's number.
    int firstOf(int id) const {
        for (size_t i = 0; i < sections.size(); ++i) {
            if (sections[i].id == id) return static_cast<int>(i);
        }
        return -1;
    }
    int visitsBefore(int index) const {
        int n = 0;
        for (int i = 0; i < index; ++i) n += sections[static_cast<size_t>(i)].id == sections[static_cast<size_t>(index)].id ? 1 : 0;
        return n;
    }
    float peakEnergy() const {
        float peak = 0.0f;
        for (const Section& s : sections) peak = std::max(peak, s.energy);
        return peak;
    }
};

using MapPtr = std::shared_ptr<const Map>;

// What the director is told on one frame.
struct Cue {
    MapPtr map;
    int index = 0;  // the section playing
    Section section;
    int state = GEODE_SECTION_VERSE;  // the section's, or a build on the way to a drop
    bool changed = false;             // the section began on this frame (or a seek landed in it)
    bool drop = false;                // ... on its drop, heard as it plays: never after a seek
    bool building = false;
    int dropId = -1;                  // building: the section the drop will open
    double secondsToNext = 1e9;       // until the next section begins
    float energy = 0.5f;
    float arc = 0.5f;                 // the section's place on the song's own climb: 1 at its real peak
};

// One renderer's place in the song, so each section start fires once.
class Follower {
public:
    // A player's clock is corrected by a few milliseconds now and then; a start is not fired again for that.
    static constexpr double kJitterMs = 500.0;
    // The longest step that still counts as playing on into the next section rather than a seek.
    static constexpr double kPlayedOnMs = 1500.0;

    std::optional<Cue> at(const MapPtr& map, double ms) {
        if (!map || map->sections.empty() || !std::isfinite(ms) || ms < 0.0) {
            map_ = nullptr;
            index_ = -1;
            return std::nullopt;
        }
        if (map != map_) {
            map_ = map;
            index_ = -1;
        }
        int now = map->sectionAt(ms);
        Cue c;
        if (index_ >= 0 && now == index_ - 1 && ms > lastMs_ - kJitterMs) now = index_;
        if (index_ >= 0 && now != index_) {
            c.changed = true;
            const double step = ms - lastMs_;
            c.drop = now == index_ + 1 && step >= 0.0 && step < kPlayedOnMs && map->sections[static_cast<size_t>(now)].drop;
        }
        index_ = now;
        lastMs_ = ms;

        const Section& s = map->sections[static_cast<size_t>(now)];
        c.map = map;
        c.index = now;
        c.section = s;
        c.state = s.state;
        c.energy = s.energy;
        const float peak = map->peakEnergy();
        c.arc = peak > 0.0f ? std::clamp(s.energy / peak, 0.0f, 1.0f) : 0.0f;
        if (static_cast<size_t>(now) + 1 < map->sections.size()) {
            const Section& next = map->sections[static_cast<size_t>(now) + 1];
            c.secondsToNext = std::max(0.0, (static_cast<double>(next.startMs) - ms) / 1000.0);
            if (next.drop && ms >= static_cast<double>(next.buildMs)) {
                c.building = true;
                c.state = GEODE_SECTION_BUILD;
                c.energy = std::max(c.energy, 0.7f);
                c.dropId = next.id;
            }
        }
        return c;
    }

private:
    MapPtr map_;
    int index_ = -1;
    double lastMs_ = 0.0;
};

// The live song: its map and where the player is in it. Process-wide like the director's switch; the player's side
// writes it a few times a second at most and each renderer reads it once a frame, running on from the last telling.
struct Now {
    MapPtr map;
    double ms = -1.0;  // -1: nothing told
    bool playing = false;
    std::shared_ptr<const std::string> track;  // its URI, null for none
};

// What the player told last, and when.
struct Told {
    MapPtr map;
    std::shared_ptr<const std::string> track;
    double ms = -1.0;
    bool playing = false;
    float speed = 1.0f;
    std::chrono::steady_clock::time_point told{};
};

namespace detail {
struct Live : Told {
    std::mutex lock;
};
inline Live& live() {
    static Live l;
    return l;
}
}  // namespace detail

// The map of the track playing now; null for none (not analysed yet, or no track).
inline void setLive(MapPtr map) {
    detail::Live& l = detail::live();
    std::lock_guard<std::mutex> guard(l.lock);
    l.map = std::move(map);
}

// The track playing now, analysed or not; "" for none. Another track than the last takes its map and its place with it, in
// one step, so no frame sees the new song's place in the old song's map.
inline void setTrack(const std::string& uri) {
    auto track = uri.empty() ? nullptr : std::make_shared<const std::string>(uri);
    detail::Live& l = detail::live();
    std::lock_guard<std::mutex> guard(l.lock);
    if ((l.track ? *l.track : std::string()) != uri) {
        l.map = nullptr;
        l.ms = -1.0;
    }
    l.track = std::move(track);
}

// Where the player is, as of now.
inline void tell(double ms, bool playing, float speed) {
    detail::Live& l = detail::live();
    std::lock_guard<std::mutex> guard(l.lock);
    l.ms = std::isfinite(ms) ? ms : -1.0;
    l.playing = playing;
    l.speed = std::isfinite(speed) ? std::clamp(speed, 0.1f, 8.0f) : 1.0f;
    l.told = std::chrono::steady_clock::now();
}

inline Now nowOf(const Told& l, std::chrono::steady_clock::time_point at) {
    Now n{l.map, l.ms, l.playing, l.track};
    if (n.ms >= 0.0 && l.playing) {
        // A frame a little before the telling reads a little before it; a stale telling carries on no further than a few seconds.
        const double since = std::clamp(std::chrono::duration<double, std::milli>(at - l.told).count(), -1000.0, 5000.0);
        n.ms = std::max(0.0, n.ms + since * static_cast<double>(l.speed));
    }
    return n;
}

inline Now live(std::chrono::steady_clock::time_point at = std::chrono::steady_clock::now()) {
    detail::Live& l = detail::live();
    std::lock_guard<std::mutex> guard(l.lock);
    return nowOf(l, at);
}

// The same for one renderer's frames: while the player is telling something new, the last telling is carried on
// instead of waiting for it. One thread's.
class Listener {
public:
    Now live(std::chrono::steady_clock::time_point at = std::chrono::steady_clock::now()) {
        detail::Live& l = detail::live();
        if (std::unique_lock<std::mutex> guard(l.lock, std::try_to_lock); guard.owns_lock()) told_ = l;
        return nowOf(told_, at);
    }

private:
    Told told_;
};

// The song as the shell draws it: its length in ms; its levels, 0..255 with a space between; then a line a section, its
// start in ms and what it is (GEODE_SECTION_*), the build that leads to a drop as a section of its own. "" for no map.
std::string shapeText(const MapPtr& map);

// Collects what the engine hears of a whole track, hop by hop, and reads it back as a map.
class Builder {
public:
    static constexpr double kRowMs = 500.0;

    // One analysis hop ending at `ms`, `seconds` long.
    void hop(double ms, float seconds, const GeodeSoundFrame& f, const sound::Emotion::State& feeling);
    // The map of what was heard, the track `durationMs` long.
    Map finish(int64_t durationMs) const;

private:
    // 16 spectrum bands, 12 pitch classes, loudness, busyness, brightness.
    static constexpr int kDims = 31;
    static constexpr size_t kLoudness = 28;
    using Vec = std::array<float, kDims>;
    struct Row {
        Vec v{};
        float weight = 0.0f;
        float drive = 0.0f;
        bool building = false;
        sound::Emotion::State feeling{};
    };
    struct Mark {
        double ms;
        float strength;
    };

    std::vector<Vec> standardised() const;
    std::array<uint8_t, kLevels> levels() const;
    std::vector<int> boundaries(const std::vector<Vec>& rows) const;

    std::vector<Row> rows_;
    std::vector<double> downbeats_;
    std::vector<Mark> drops_;
    std::array<float, 301> tempo_{};  // seconds heard at each whole tempo
    std::array<float, 24> keys_{};    // seconds heard in each key
};

// The file's bytes: a fixed header (magic, version, length, checksum), then the map, little-endian. decode() is null
// for anything else: another version, a cut or changed file, a section out of place.
std::string encode(const Map& map);
MapPtr decode(const std::string& bytes);

// The kept maps, one file a track. A track is known by its own bytes (its length and samples of it from three places),
// so the same file is found again however it is opened, and by an export as well as the player.
class Store {
public:
    // The folder, the app's own; made when missing. "" keeps nothing.
    static void setDirectory(const std::string& path);
    // The file a track's map is kept in; "" with no folder, or for a descriptor that cannot be read at a place.
    // `suffix` names another file kept for the same bytes (output/Take).
    static std::string pathFor(int fd, int64_t offset, int64_t length, const char* suffix = "");
    static MapPtr load(const std::string& path);
    // Written beside and moved over, so a reader never sees half a file.
    static bool save(const std::string& path, const Map& map);
    // The bytes themselves: "" for no file, or for one longer than `most`.
    static std::string read(const std::string& path, size_t most);
    static bool write(const std::string& path, const std::string& bytes);
};

}  // namespace geode::viz::songmap
