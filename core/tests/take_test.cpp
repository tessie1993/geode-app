// A recording's take (output/Take): what is logged beside a live recording, when it is worthless, and that the same
// changes come back at the same places from the file.
#include "output/Take.hpp"

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

#include <bit>
#include <cstdio>
#include <cstdlib>
#include <utility>

#include "viz/director/SongMap.hpp"

using namespace geode::output;

namespace {

int failures = 0;
void check(bool ok, const char* what) {
    if (ok) return;
    ++failures;
    std::printf("FAIL: %s\n", what);
}

const auto kSong = std::make_shared<const std::string>("content://media/7");

take::State look(const std::string& scene, float value) {
    take::State s;
    s[take::kScene] = scene;
    s[take::kParams] = take::floats(std::vector<float>{value, 0.25f});
    s[take::kDirector] = "0.000000 0";
    return s;
}

// The whole look from event `n` on.
take::State lookAfter(const take::Take& t, size_t n) {
    take::State s;
    for (size_t i = 0; i <= n; ++i) t.events[i].apply(&s);
    return s;
}

struct Recording {
    take::Log log;
    uint64_t version = 1;
    // Frames of the video from `fromMs` to `toMs` with the song at songMs + (video time) * speed.
    int run(double fromMs, double toMs, double songMs, const take::State& state, double speed = 1.0, bool alone = true, uint64_t seed = 9) {
        int added = 0;
        for (double ms = fromMs; ms < toMs; ms += 1000.0 / 60.0) {
            const take::Place place{songMs + ms * speed, alone, seed, kSong};
            if (log.due(static_cast<int64_t>(ms * 1e6), place, version)) {
                log.add(state);
                ++added;
            }
        }
        return added;
    }
};

void testChangesComeBack() {
    Recording r;
    check(r.run(0, 1000, 42'000, look("a", 0.1f)) == 1, "a still look is logged once");
    r.version = 2;
    check(r.run(1000, 2000, 42'100, look("a", 0.9f)) == 1, "changed params are logged, a corrected clock is not a seek");
    r.version = 3;
    r.run(2000, 3000, 42'000, look("b", 0.9f));
    const auto t = r.log.take(3000, 1080, 2400, 30);
    check(t && t->track == *kSong && t->startMs == 42'000 && t->seed == 9 && t->events.size() == 3, "the take knows its song, place and seed");
    if (!t) return;
    check(t->events[0].changed == take::kKnown, "the first event is the whole look");
    check(t->events[1].changed == 1u << take::kParams && t->events[2].changed == 1u << take::kScene, "an event names only what changed");
    check(!t->directed(), "no director drove");
    {
        Recording turned;
        take::State knobs = look("a", 0.1f);
        turned.run(0, 1000, 42'000, knobs);
        knobs[take::kKnobs] = "styleknobs|2\na|speed=1";
        turned.version = 2;
        turned.run(1000, 2000, 42'000, knobs);
        const auto with = turned.log.take(2000, 1080, 2400, 30);
        const auto read = with ? take::decode(take::encode(*with)) : nullptr;
        check(read && read->events.size() == 2 && read->events[1].changed == 1u << take::kKnobs && lookAfter(*read, 1) == knobs,
              "a turned knob is a change, and comes back");
    }

    const auto back = take::decode(take::encode(*t));
    check(back && back->track == t->track && back->startMs == t->startMs && back->durationMs == 3000 && back->width == 1080 &&
              back->height == 2400 && back->fps == 30 && back->seed == 9 && back->events.size() == 3, "the file gives the take back");
    if (!back) return;
    check(lookAfter(*back, 2) == look("b", 0.9f), "with every look whole");

    take::Player play(back);
    uint32_t changed = 0;
    const take::State* first = play.at(0, &changed);
    check(first && *first == look("a", 0.1f), "a render opens on the first look");
    check(play.at(900, &changed) == nullptr, "and keeps it until the change");
    const take::State* both = play.at(2500, &changed);
    check(both && *both == look("b", 0.9f) && changed == ((1u << take::kParams) | (1u << take::kScene)), "a slow frame takes all that passed");
    check(play.at(9000, &changed) == nullptr, "and nothing follows the last");
}

// Ten seconds in which now one part of the look moves, now another.
take::State moving(int i) {
    take::State s = look(i < 90 ? "a" : "b", static_cast<float>(i));
    s[take::kTuning] = std::string(800, static_cast<char>('a' + i / 50));
    s[take::kTransition] = i % 40 < 20 ? "" : "1200";
    s[take::kMorph] = std::to_string(i / 30);
    s[take::kDirector] = i / 70 == 1 ? "0.500000 1" : "0.000000 0";
    return s;
}

void testOnlyChangesAreHeld() {
    constexpr int kLooks = 200;
    Recording r;
    for (int i = 0; i < kLooks; ++i) {
        r.version = static_cast<uint64_t>(i + 1);
        r.run(i * 50.0, i * 50.0 + 1.0, 1000.0, moving(i));
    }
    const auto t = r.log.take(kLooks * 50, 1080, 1920, 30);
    check(t && t->events.size() == kLooks, "every look is logged");
    if (!t) return;
    check(!r.log.take(kLooks * 50, 1080, 1920, 30), "the log hands its events over once");
    r.log.add(look("late", 0.0f));
    check(!r.log.take(kLooks * 50, 1080, 1920, 30), "and a frame after that is not logged");

    const std::string file = take::encode(*t);
    // What this version of the file has always been for these looks: its length and the checksum in its header.
    uint32_t sum = 0;
    for (size_t i = 0; i < 4; ++i) sum |= static_cast<uint32_t>(static_cast<uint8_t>(file[8 + i])) << (8 * i);
    check(file.size() == 8244 && sum == 1984572749u, "the file is byte for byte what it was");

    const auto back = take::decode(file);
    check(back && take::encode(*back) == file, "and is written the same again");
    if (!back) return;
    check(t->directed() && back->directed(), "the director drove for a while");
    for (const auto& held : {t, back}) {
        size_t tuning = 0;
        for (const take::Event& e : held->events) {
            check(e.values.size() == static_cast<size_t>(std::popcount(e.changed)), "an event holds the fields that changed");
            tuning += e.value(take::kTuning).size();
        }
        check(held->events[1].values.size() == 1 && held->events[1].value(take::kParams) == moving(1)[take::kParams], "a moved slider and no more");
        check(held->events[1].value(take::kTuning).empty(), "a field that stayed is not held again");
        check(tuning == 4 * 800, "a tuning changed three times is held four times");
        take::Player play(held);
        for (int i = 0; i < kLooks; ++i) {
            uint32_t changed = 0;
            const take::State* at = play.at(i * 50, &changed);
            check(at && *at == moving(i) && changed == held->events[static_cast<size_t>(i)].changed, "every look is played whole");
        }
        take::Player slow(held);
        for (int i = 0; i < kLooks; i += 7) {
            const take::State* at = slow.at(i * 50, nullptr);
            check(at && *at == moving(i), "also when frames pass several changes");
        }
    }
}

// A take kept before the fields between were retired: it still opens, without them.
void testOldTake() {
    constexpr uint32_t kAll = (1u << take::kFields) - 1u;
    constexpr uint32_t kRetired = kAll & ~take::kKnown;
    take::Take old;
    old.track = *kSong;
    old.startMs = 42'000;
    old.durationMs = 3000;
    old.seed = 9;
    old.width = 1080;
    old.height = 2400;
    old.fps = 30;
    take::State state = look("a", 0.1f);
    state[take::kTransition] = "1200 dissolve";
    // An event as an old version wrote it: the fields it names, retired ones included.
    const auto add = [&](int64_t ms, uint32_t changed) {
        take::Event e;
        e.ms = ms;
        e.changed = changed;
        for (int f = 0; f < take::kFields; ++f) {
            if ((changed >> f) & 1u) e.values.push_back(state[static_cast<size_t>(f)]);
        }
        old.events.push_back(std::move(e));
    };
    for (int f = 0; f < take::kFields; ++f) {
        if ((kRetired >> f) & 1u) state[static_cast<size_t>(f)] = "old " + std::to_string(f);
    }
    // Kept before the style knobs were.
    constexpr uint32_t kOld = kAll & ~(1u << take::kKnobs);
    add(0, kOld);
    for (int f = 0; f < take::kFields; ++f) {
        if ((kRetired >> f) & 1u) state[static_cast<size_t>(f)] = "newer " + std::to_string(f);
    }
    add(1000, kRetired);
    state[take::kScene] = "b";
    add(2000, kRetired | 1u << take::kScene);

    const auto back = take::decode(take::encode(old));
    check(back && back->events.size() == 2 && back->track == old.track && back->startMs == 42'000, "a take with retired fields opens");
    if (!back || back->events.size() != 2) return;
    take::State first = look("a", 0.1f);
    first[take::kTransition] = "1200 dissolve";
    take::State last = first;
    last[take::kScene] = "b";
    check(back->events[0].changed == take::kKnown && lookAfter(*back, 0) == first, "its first look is whole, without them, and its knobs rest");
    check(back->events[1].ms == 2000 && back->events[1].changed == 1u << take::kScene && lookAfter(*back, 1) == last,
          "a change of retired fields alone is no other look");
}

void testWhatCannotBeRenderedAgain() {
    const auto broken = [](auto&& second) {
        Recording r;
        r.run(0, 1000, 5000, look("a", 0.1f));
        second(r);
        return r.log.take(2000, 1080, 1920, 30) == nullptr;
    };
    const take::State a = look("a", 0.1f);
    check(!broken([&](Recording& r) { r.run(1000, 2000, 5000, a); }), "a song that ran on is a take");
    check(broken([&](Recording& r) { r.run(1000, 2000, 25'000, a); }), "a seek is not");
    check(broken([&](Recording& r) { r.run(1000, 2000, 5000, a, 1.0, false); }), "nor a pause, or a mic in the mix");
    check(broken([&](Recording& r) { r.run(1000, 2000, 5000, a, 1.0, true, 10); }), "nor the song started over with another seed");
    Recording fast;
    fast.run(0, 2000, 5000, a, 1.5);
    check(!fast.log.take(2000, 1080, 1920, 30), "nor another speed");
    check(!take::Log().take(2000, 1080, 1920, 30), "nor a recording with no frame");
}

void testDragIsThinned() {
    Recording r;
    int added = 0;
    for (int i = 0; i < 120; ++i) {
        r.version = static_cast<uint64_t>(i + 1);
        added += r.run(i * 1000.0 / 60.0, i * 1000.0 / 60.0 + 1.0, 0.0, look("a", static_cast<float>(i)));
    }
    check(added > 25 && added <= 41, "two seconds of dragging are at most twenty looks a second");
    r.run(2000, 2200, 0.0, look("a", 119.0f));
    const auto t = r.log.take(2200, 1080, 1920, 30);
    check(t && lookAfter(*t, t->events.size() - 1) == look("a", 119.0f), "and where the finger stopped is kept");
}

void testFileOfTheVideo() {
    char folder[] = "/tmp/take_test_XXXXXX";
    if (!::mkdtemp(folder)) return check(false, "a folder");
    geode::viz::songmap::Store::setDirectory(std::string(folder) + "/kept");
    const std::string video = std::string(folder) + "/v.mp4";
    const std::string moved = std::string(folder) + "/w.mp4";
    const auto write = [](const std::string& path, char fill) {
        const int fd = ::open(path.c_str(), O_CREAT | O_TRUNC | O_RDWR, 0600);
        const std::string bytes(100'000, fill);
        if (::write(fd, bytes.data(), bytes.size()) < 0) ::_exit(3);
        return fd;
    };
    const int fd = write(video, 'v');
    const int copy = write(moved, 'v');
    const int other = write(std::string(folder) + "/x.mp4", 'x');
    Recording r;
    r.run(0, 1000, 5000, look("a", 0.1f));
    const auto t = r.log.take(1000, 1080, 1920, 30);
    check(t && take::keep(fd, 0, -1, *t), "a take is kept");
    const auto found = take::find(copy, 0, 100'000);
    check(found && found->startMs == 5000, "and found by the video's bytes wherever it went");
    check(!take::find(other, 0, -1), "another video has none");
    std::string bytes = take::encode(*t);
    bytes[bytes.size() / 2] ^= 1;
    check(!take::decode(bytes) && !take::decode("") && !take::decode(take::encode(*t).substr(0, 40)), "a damaged file is no take");
    ::close(fd);
    ::close(copy);
    ::close(other);
    const std::string clean = std::string("rm -rf ") + folder;
    if (std::system(clean.c_str()) != 0) check(false, "clean up");
}

}  // namespace

int main() {
    testChangesComeBack();
    testOnlyChangesAreHeld();
    testOldTake();
    testWhatCannotBeRenderedAgain();
    testDragIsThinned();
    testFileOfTheVideo();
    if (failures == 0) std::printf("take_test passed\n");
    return failures == 0 ? 0 : 1;
}
