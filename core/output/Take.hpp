#pragma once
#include <array>
#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

// A take: how a live recording was played, so the same performance can be rendered again later, at any size and as
// slowly as the phone needs. It is not a video: it holds the song, where in it the recording began, the play's seed and
// every change the user (or Auto) made to the look, stamped on the video's own time. An export given the take makes the
// changes at the same places, and the analysed song and the seed decide the rest as they did live.
//
// A take is kept only when the song ran on beside the recording from its first frame to its last: a pause, a seek,
// another speed, another track, another seed or a microphone in the mix cannot be rendered again from the song's file.
// It lies beside the song maps (viz/director/SongMap's Store) in one .bin, found by the recorded video's own bytes, so
// it is found wherever the video was moved to. Pure but for that file; host-tested in core/tests/take_test.cpp.
namespace geode::output::take {

// What a look is made of here. Each is kept as bytes the owner of that part writes and reads. Wire numbers; append only.
// The numbers between are retired: decode() skips what an old take holds under them.
enum Field : int {
    kScene = 0,           // the style drawn, not the one asked for: a switch counts from the frame it lands on
    kParams = 1,          // floats, the shell's wire
    kTuning = 4,          // floats; empty: the engine's defaults
    kReducedMotion = 6,   // '1' or '0'
    kTransition = 7,      // how long the last change of style faded, in milliseconds (an old take's goes on: only these are read)
    kDirector = 10,       // the amount the director drove with, a space, its reach
    kDirectorTuning = 11,
    kMorph = 15,          // the preset glides asked for so far, a space, the last one's seconds
    kKnobs = 16,          // the knobs of every style, as SavedKnobs' text; empty: all at rest, and in a take from before them
    kFields = 17,
};
// The fields this version keeps, 1 << Field: what the first event changes. The rest of a file's are read past.
inline constexpr uint32_t kKnown = 1u << kScene | 1u << kParams | 1u << kTuning | 1u << kReducedMotion | 1u << kTransition |
                                   1u << kDirector | 1u << kDirectorTuning | 1u << kMorph | 1u << kKnobs;
using State = std::array<std::string, kFields>;

std::string floats(const std::vector<float>& values);
std::vector<float> floats(const std::string& bytes);

// Only what changed is held, as in the file: a whole look is a few kilobytes, and a dragged slider is an event of one
// field up to twenty times a second.
struct Event {
    int64_t ms = 0;  // on the video's time
    uint32_t changed = 0;  // 1 << Field
    std::vector<std::string> values;  // those fields from here on, in Field order

    // The field's new value; empty when this event leaves it as it was.
    const std::string& value(Field field) const;
    // Brings the look before this event to the one from here on.
    void apply(State* state) const;
};

struct Take {
    std::string track;   // the song's URI
    int64_t startMs = 0; // where in it the video begins
    int64_t durationMs = 0;
    uint64_t seed = 0;
    int width = 0;
    int height = 0;
    int fps = 0;
    std::vector<Event> events;  // the first at 0

    // Whether the director drove at any moment, so the song's map is needed.
    bool directed() const;
};

// Where the player is on a frame, and whether what is heard is that song alone.
struct Place {
    double ms = -1.0;
    bool alone = false;  // the player plays, and nothing else is in the mix
    uint64_t seed = 0;
    std::shared_ptr<const std::string> track;
};

// Written as the recording runs. due() and add() on the stage's render thread; keep() on any thread once it has ended.
class Log {
public:
    // How far the song may stray from the video's time: a player's clock is corrected by less, a seek is more.
    static constexpr double kStrayMs = 250.0;
    // A pinch moves the look on every frame; more often than this is not told apart by eye.
    static constexpr int64_t kLeastGapMs = 50;

    // A frame the video keeps at `ptsNs`, `version` naming the look it is drawn with. True when that look is to be add()ed.
    bool due(int64_t ptsNs, const Place& place, uint64_t version);
    void add(State state);

    // The take of a video this long and large; null for one that cannot be rendered again. The events are handed over,
    // not copied: the log is over, and a second call gives null.
    std::shared_ptr<const Take> take(int64_t durationMs, int width, int height, int fps);

private:
    std::mutex lock_;
    Take take_;
    State state_;  // the look as last logged
    double startMs_ = 0.0;
    int64_t atMs_ = 0;
    uint64_t version_ = 0;
    bool any_ = false;
    bool broken_ = false;
};

// Steps through a take as it is rendered again.
class Player {
public:
    explicit Player(std::shared_ptr<const Take> take) : take_(std::move(take)) {}
    // The look at `ms` of the video when it is another than the last one given, with everything that changed since; else
    // null. The first call gives the first look, all of it. Good until the next call.
    const State* at(int64_t ms, uint32_t* changed);

private:
    std::shared_ptr<const Take> take_;
    State state_;
    size_t next_ = 0;
};

std::string encode(const Take& take);
// Null for anything else than this version's whole file.
std::shared_ptr<const Take> decode(const std::string& bytes);

// The take of the video open at `fd` (its AssetFileDescriptor's span; length < 0: the whole file).
bool keep(int fd, int64_t offset, int64_t length, const Take& take);
std::shared_ptr<const Take> find(int fd, int64_t offset, int64_t length);
std::string pathOf(int fd, int64_t offset, int64_t length);
std::shared_ptr<const Take> load(const std::string& path);

}  // namespace geode::output::take
