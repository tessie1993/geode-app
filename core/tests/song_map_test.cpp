// Host test of the song map (viz/director/SongMap) and the scan that makes it (output/SongScan): a whole made-up song
// through the real sound engine, its sections found where they start, a section that comes back given its old id, the
// quiet ends and the loud middle read as such, the same map every time; a song that never changes left whole; the
// file's round trip and its refusal of anything damaged; the store's key and folder; and the follower's place in the
// song (each start once, a seek told from playing on, a drop foreseen and heard).
#include <fcntl.h>
#include <unistd.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

#include "output/SongScan.hpp"
#include "viz/director/SongMap.hpp"

namespace songmap = geode::viz::songmap;
using geode::output::SongScan;
using songmap::Map;
using songmap::MapPtr;

namespace {

int failures = 0;
void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL %s\n", what.c_str());
        ++failures;
    }
}

constexpr int kRate = 44100;
constexpr double kTau = 6.283185307179586;

// One stretch of the song: a chord, and how much of a beat is under it.
struct Part {
    char kind;  // 'p' a soft pad, 'v' chord and beat, 'c' the full chorus, 'q' near silence
    double seconds;
};

// Noise that is the same every run.
struct Noise {
    uint32_t x = 0x12345678u;
    float next() {
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        return static_cast<float>(x) / 2147483648.0f - 1.0f;
    }
};

std::vector<float> song(const std::vector<Part>& parts) {
    std::vector<float> out;
    Noise noise;
    int64_t n = 0;
    for (const Part& part : parts) {
        const auto frames = static_cast<int64_t>(part.seconds * kRate);
        for (int64_t i = 0; i < frames; ++i, ++n) {
            const double t = static_cast<double>(n) / kRate;
            const double beat = std::fmod(t, 0.5);
            double v = 0.0;
            const auto tone = [&](double hz, double a) { v += a * std::sin(kTau * hz * t); };
            const auto kick = [&](double a) { v += a * std::exp(-beat * 18.0) * std::sin(kTau * (50.0 * beat + 6.0 * (1.0 - std::exp(-beat * 30.0)))); };
            const auto hat = [&](double a) {
                const double h = std::fmod(t, 0.25);
                v += a * std::exp(-h * 60.0) * static_cast<double>(noise.next());
            };
            switch (part.kind) {
                case 'p': tone(261.6, 0.03), tone(329.6, 0.03), tone(392.0, 0.03); break;
                case 'v': tone(220.0, 0.06), tone(261.6, 0.06), tone(329.6, 0.05), kick(0.3), hat(0.05); break;
                case 'c':
                    tone(87.3, 0.15), tone(174.6, 0.1), tone(698.5, 0.08), tone(880.0, 0.08), tone(1046.5, 0.08), tone(2093.0, 0.05);
                    kick(0.45), hat(0.2);
                    break;
                default: break;
            }
            out.push_back(static_cast<float>(v));
            out.push_back(static_cast<float>(v));
        }
    }
    return out;
}

// The samples as a decoder hands them out, a chunk a step.
class Samples final : public geode::audio::ingest::TrackSource {
public:
    explicit Samples(const std::vector<float>& pcm) : pcm_(pcm) {}
    bool step(geode::audio::ingest::TrackFeed& feed) override {
        const size_t n = std::min<size_t>(2 * 1152, pcm_.size() - at_);
        if (n > 0) {
            feed.pushDecoded(reinterpret_cast<const uint8_t*>(pcm_.data() + at_), n * sizeof(float), true, 2, kRate,
                             static_cast<int64_t>(at_ / 2) * 1'000'000 / kRate);
        }
        at_ += n;
        return at_ < pcm_.size();
    }

private:
    const std::vector<float>& pcm_;
    size_t at_ = 0;
};

// A decoder that stops giving audio half way and never says it ended.
class Stuck final : public geode::audio::ingest::TrackSource {
public:
    bool step(geode::audio::ingest::TrackFeed& feed) override {
        if (++steps_ < 400) {
            const std::vector<float> quiet(2 * 1024, 0.1f);
            feed.pushDecoded(reinterpret_cast<const uint8_t*>(quiet.data()), quiet.size() * sizeof(float), true, 2, kRate, 0);
        }
        return true;
    }

private:
    int steps_ = 0;
};

MapPtr scanned(const std::vector<float>& pcm, int64_t sliceMs) {
    SongScan scan(std::make_unique<Samples>(pcm));
    while (scan.hearMs(sliceMs)) {
    }
    return scan.map();
}

std::string shown(const Map& m) {
    std::string s;
    char line[128];
    for (const songmap::Section& x : m.sections) {
        std::snprintf(line, sizeof line, " %.1fs#%d/%d%s e%.2f", static_cast<double>(x.startMs) / 1000.0, x.id, x.state, x.drop ? "!" : "", static_cast<double>(x.energy));
        s += line;
    }
    return s;
}

void testScan() {
    const std::vector<Part> parts = {{'p', 20}, {'v', 24}, {'c', 24}, {'v', 24}, {'c', 24}, {'p', 20}};
    const std::vector<float> pcm = song(parts);
    const auto t0 = std::chrono::steady_clock::now();
    const MapPtr map = scanned(pcm, 5000);
    const double took = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
    check(map != nullptr, "a song gives a map");
    if (!map) return;
    std::printf("song:%s | %.0f bpm, key %d, %.1f s of music in %.2f s\n", shown(*map).c_str(), static_cast<double>(map->bpm), map->key,
                static_cast<double>(map->durationMs) / 1000.0, took);
    check(std::llabs(map->durationMs - 136'000) <= 100, "the map is as long as the song");
    check(map->sections.size() == parts.size(), "every section is found and none is made up:" + shown(*map));
    if (map->sections.size() != parts.size()) return;
    double at = 0.0;
    for (size_t i = 0; i < parts.size(); ++i) {
        const double off = static_cast<double>(map->sections[i].startMs) / 1000.0 - at;
        check(std::fabs(off) <= 1.1, "section " + std::to_string(i) + " starts where the song's does, off by " + std::to_string(off));
        at += parts[i].seconds;
    }
    const auto id = [&](size_t i) { return map->sections[i].id; };
    check(id(1) == id(3) && id(2) == id(4) && id(0) == id(5), "a section that comes back has its old id:" + shown(*map));
    check(id(0) != id(1) && id(1) != id(2) && id(0) != id(2), "different sections have different ids:" + shown(*map));
    const auto energy = [&](size_t i) { return map->sections[i].energy; };
    check(energy(2) > energy(1) && energy(1) > energy(0), "the chorus is the song's peak, the pad its rest");
    check(map->sections.front().state == GEODE_SECTION_INTRO && map->sections.back().state == GEODE_SECTION_OUTRO, "its ends are an intro and an outro");
    check(std::fabs(map->bpm - 120.0f) <= 2.0f, "the tempo heard is the song's");
    const auto level = [&](double seconds) { return static_cast<int>(map->levels[static_cast<size_t>(seconds / 136.0 * songmap::kLevels)]); };
    check(*std::max_element(map->levels.begin(), map->levels.end()) == 255, "the loudest stretch is the top of the picture");
    check(level(56) > level(10) + 40 && level(104) > level(126) + 40, "the chorus stands above the pad in it");
    const MapPtr again = scanned(pcm, 137);
    check(again && *again == *map, "the same song gives the same map, however it is sliced");
}

void testPlain() {
    const MapPtr one = scanned(song({{'v', 60}}), 5000);
    check(one && one->sections.size() == 1, "a song that never changes is one section:" + (one ? shown(*one) : ""));
    check(!scanned(song({{'v', 1}}), 5000), "a second of sound is no song");
    check(!scanned({}, 5000), "nothing gives no map");

    auto now = std::chrono::steady_clock::time_point{};
    SongScan stuck(std::make_unique<Stuck>(), [&now] { return now += std::chrono::milliseconds(20); });
    int slices = 0;
    while (stuck.hearMs(1000) && slices < 1000) ++slices;
    check(slices < 1000 && stuck.heardMs() > 5000 && !stuck.map(), "a decoder stuck half way gives no map of half a song");
}

// A build and its drop, as the engine tells them, read back: the drop opens its section at its own instant, warned of
// from where the build began.
void testBuild() {
    songmap::Builder b;
    const float hop = 0.0116f;
    for (double ms = 0.0; ms < 60'000.0; ms += 1000.0 * static_cast<double>(hop)) {
        const bool building = ms >= 21'000.0 && ms < 30'000.0;
        const bool after = ms >= 30'000.0;
        GeodeSoundFrame f{};
        for (int i = 0; i < GEODE_SOUND_SPECTRUM_POINTS; ++i) f.spectrum[i] = after && i < 24 ? 0.8f : 0.2f;
        f.drive = after ? 0.8f : 0.4f;
        f.buildUp = building ? 0.7f : 0.0f;
        const auto step = static_cast<int64_t>(ms / (1000.0 * static_cast<double>(hop)));
        const auto from = static_cast<int64_t>(30'000.0 / (1000.0 * static_cast<double>(hop))) + 1;
        f.drop = step == from ? 0.7f : 0.0f;
        b.hop(ms, hop, f, geode::sound::Emotion::State{});
    }
    const Map m = b.finish(60'000);
    check(m.sections.size() == 2 && m.sections[1].drop && m.sections[1].state == GEODE_SECTION_DROP, "the drop opens the second section:" + shown(m));
    if (m.sections.size() != 2) return;
    check(std::llabs(m.sections[1].startMs - 30'000) <= 25, "at its own instant");
    check(std::llabs(m.sections[1].buildMs - 21'000) <= 500, "warned of from the start of its build");
    check(m.sections[1].energy >= 0.9f, "and at the top of the song");
}

Map sample() {
    Map m;
    m.durationMs = 90'000;
    m.bpm = 128.0f;
    m.key = 14;
    const auto add = [&](int64_t ms, int id, int state, float energy, bool drop, int64_t build) {
        songmap::Section s;
        s.startMs = ms;
        s.id = id;
        s.state = state;
        s.energy = energy;
        s.drop = drop;
        s.buildMs = build;
        s.gems.fill(1.0f / 9.0f);
        s.scale = 3;
        s.root = 2;
        m.sections.push_back(s);
    };
    add(0, 0, GEODE_SECTION_INTRO, 0.2f, false, 0);
    add(20'000, 1, GEODE_SECTION_VERSE, 0.5f, false, 20'000);
    add(50'000, 2, GEODE_SECTION_DROP, 1.0f, true, 42'000);
    add(70'000, 0, GEODE_SECTION_OUTRO, 0.2f, false, 70'000);
    for (size_t i = 0; i < m.levels.size(); ++i) m.levels[i] = static_cast<uint8_t>(i);
    return m;
}

void testFile() {
    const Map m = sample();
    const std::string bytes = songmap::encode(m);
    const MapPtr back = songmap::decode(bytes);
    check(back && *back == m, "a map comes back from its file as it was");
    bool refused = true;
    for (size_t i = 0; i < bytes.size(); ++i) {
        std::string bad = bytes;
        bad[i] = static_cast<char>(bad[i] ^ 0x41);
        refused = refused && !songmap::decode(bad);
    }
    for (size_t n = 0; n < bytes.size(); ++n) refused = refused && !songmap::decode(bytes.substr(0, n));
    check(refused, "a file with any byte changed or cut off is refused");
    Map wrong = m;
    wrong.sections[2].startMs = 10;
    check(!songmap::decode(songmap::encode(wrong)), "sections out of order are refused, checksum or not");
    wrong = m;
    wrong.sections[1].id = songmap::kIds;
    check(!songmap::decode(songmap::encode(wrong)), "an id past the director's slots is refused");
}

void testShape() {
    Map m = sample();
    const std::string text = songmap::shapeText(std::make_shared<const Map>(m));
    check(text.rfind("90000\n0 1 2 ", 0) == 0, "a shape opens with the length and the levels");
    check(text.substr(text.find('\n', 6)) == "\n0 0\n20000 1\n42000 2\n50000 3\n70000 5", "then its sections, the build before the drop one of them");
    m.sections[2].buildMs = 20'000;
    const std::string whole = songmap::shapeText(std::make_shared<const Map>(m));
    check(whole.substr(whole.find('\n', 6)) == "\n0 0\n20000 2\n50000 3\n70000 5", "a section that is all build is shown once");
    check(songmap::shapeText(nullptr).empty(), "no map, no shape");
}

void testStore() {
    char dir[] = "/tmp/geode_song_map_XXXXXX";
    if (!::mkdtemp(dir)) return check(false, "no scratch folder");
    const std::string folder = std::string(dir) + "/analysis";
    const auto file = [&](const char* name, const std::string& bytes) {
        const std::string path = std::string(dir) + "/" + name;
        const int fd = ::open(path.c_str(), O_CREAT | O_RDWR | O_TRUNC, 0600);
        check(::write(fd, bytes.data(), bytes.size()) == static_cast<ssize_t>(bytes.size()), "scratch written");
        return fd;
    };
    std::string audio(200'000, 'a');
    for (size_t i = 0; i < audio.size(); ++i) audio[i] = static_cast<char>(i * 31 + i / 977);
    const int a = file("a", audio);
    const int inside = file("inside", "HEAD" + audio + "TAIL");
    std::string other = audio;
    other[other.size() / 2 + 5] ^= 1;
    const int b = file("b", other);

    songmap::Store::setDirectory("");
    check(songmap::Store::pathFor(a, 0, -1).empty(), "with no folder nothing is kept");
    songmap::Store::setDirectory(folder);
    const std::string path = songmap::Store::pathFor(a, 0, -1);
    check(path.rfind(folder + "/", 0) == 0 && path.size() > 4 && path.substr(path.size() - 4) == ".bin", "a map is a .bin in the folder");
    check(songmap::Store::pathFor(inside, 4, static_cast<int64_t>(audio.size())) == path, "the same track is known at any offset");
    check(songmap::Store::pathFor(b, 0, -1) != path, "another track has another file");
    check(!songmap::Store::load(path), "nothing is there before it is analysed");
    check(songmap::Store::save(path, sample()), "a map is kept");
    const MapPtr back = songmap::Store::load(path);
    check(back && *back == sample(), "and read back");
    check(!songmap::Store::save(path, Map{}), "an empty map is not kept");
    check(songmap::Store::load(path) != nullptr, "and leaves the kept one alone");
    for (const int fd : {a, b, inside}) ::close(fd);
    ::unlink(path.c_str());
    ::rmdir(folder.c_str());
    for (const char* n : {"/a", "/b", "/inside"}) ::unlink((std::string(dir) + n).c_str());
    check(::rmdir(dir) == 0, "no scratch file is left behind");
}

void testFollower() {
    const auto map = std::make_shared<const Map>(sample());
    songmap::Follower f;
    check(!f.at(nullptr, 0.0) && !f.at(map, -1.0), "no map or no position is no cue");
    int changes = 0;
    int drops = 0;
    double built = -1.0;
    for (double ms = 0.0; ms < 90'000.0; ms += 16.7) {
        const auto c = f.at(map, ms);
        if (!c) return check(false, "a cue on every frame");
        changes += c->changed ? 1 : 0;
        drops += c->drop ? 1 : 0;
        if (c->building && built < 0.0) built = ms;
        if (c->building) check(c->state == GEODE_SECTION_BUILD && c->dropId == 2, "a build leads to the drop's section");
        if (c->drop) check(c->section.id == 2 && std::fabs(ms - 50'000.0) < 17.0 && c->arc == 1.0f, "the drop lands on its instant, at the peak");
        // The player's clock corrected back over a start does not fire it again.
        if (std::fabs(ms - 20'010.0) < 9.0) check(!f.at(map, ms - 40.0)->changed && !f.at(map, ms)->changed, "a corrected clock fires nothing");
    }
    check(changes == 3 && drops == 1, "each start fires once, the drop once");
    check(std::fabs(built - 42'000.0) < 17.0, "the build is told where it begins");
    const auto back = f.at(map, 25'000.0);
    check(back->changed && !back->drop && back->section.id == 1, "a seek lands in its section");
    const auto onto = f.at(map, 51'000.0);
    check(onto->changed && !onto->drop, "a seek past a drop does not play it");
    const auto other = std::make_shared<const Map>(sample());
    check(!f.at(other, 51'000.0)->changed, "another song starts where it is");
}

void testClock() {
    const auto map = std::make_shared<const Map>(sample());
    check(songmap::live().ms < 0.0, "nothing is told at first");
    songmap::setLive(map);
    songmap::tell(1000.0, true, 2.0f);
    const auto later = std::chrono::steady_clock::now() + std::chrono::milliseconds(500);
    const songmap::Now n = songmap::live(later);
    check(n.map == map && std::fabs(n.ms - 2000.0) < 100.0, "the position runs on at the player's speed");
    songmap::setTrack("content://a");
    songmap::setLive(map);
    songmap::tell(1000.0, true, 1.0f);
    songmap::setTrack("content://a");
    check(songmap::live().map == map && songmap::live().ms >= 1000.0, "a seek in the same song keeps its map");
    songmap::setTrack("content://b");
    songmap::tell(0.0, true, 1.0f);
    check(songmap::live().map == nullptr, "the next song's place is never read in the last song's map");
    songmap::setLive(map);
    songmap::tell(10'000.0, true, 1.0f);
    const auto now = std::chrono::steady_clock::now();
    check(std::fabs(songmap::live(now + std::chrono::seconds(10)).ms - 15'000.0) < 100.0, "a stale telling runs on five seconds at most");
    check(std::fabs(songmap::live(now - std::chrono::milliseconds(500)).ms - 9'500.0) < 100.0, "a frame before the telling reads before it");
    songmap::tell(1000.0, false, 1.0f);
    check(songmap::live(later).ms == 1000.0, "and stands while paused");
    songmap::setLive(nullptr);
    check(!songmap::live().map, "a track without a map has none");
}

}  // namespace

int main() {
    testScan();
    testPlain();
    testBuild();
    testFile();
    testShape();
    testStore();
    testFollower();
    testClock();
    if (failures == 0) std::printf("song_map_test: ok\n");
    return failures == 0 ? 0 : 1;
}
