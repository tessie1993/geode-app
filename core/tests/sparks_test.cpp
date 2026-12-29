// Host checks for the sparks inside a style's scene (core/viz/sparks), on the real Effekseer and the effect the app
// ships: silence throws none and a held tone throws once, a beat throws as often at every frame rate, the places come
// off the surfaces the picture shows and are the same however large a style's world is, the same seed throws the same
// burst, all of it burns out, and a file that is not an effect only means no sparks.
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>

#include "viz/sparks/SparkBursts.hpp"
#include "viz/sparks/SparkCues.hpp"
#include "viz/sparks/SparkPlaces.hpp"

using namespace geode::viz;
using namespace geode::viz::sparks;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

std::string shipped() {
    std::ifstream file("app/src/main/assets/effects/glass_sparks.efk", std::ios::binary);
    return {std::istreambuf_iterator<char>(file), {}};
}

// How often each lane opened and how many bursts there were in `seconds` of `level(t)` on every band.
template <typename Level>
std::pair<uint32_t, int> cuesOf(Level&& level, int fps, float seconds) {
    SparkCues cues;
    uint32_t opened = 0;
    int bursts = 0;
    for (int i = 0; i < static_cast<int>(seconds * static_cast<float>(fps)); ++i) {
        burst::Levels l{};
        l.fill(level(static_cast<float>(i) / static_cast<float>(fps)));
        cues.step(l, 1.0f / static_cast<float>(fps), [&](const Cue& c) {
            opened = std::max(opened, c.count);
            ++bursts;
            check(c.strength >= 0.0f && c.strength <= 1.0f, "a cue's strength is 0 to 1");
        });
    }
    return {opened, bursts};
}

void cuesFollowWhatRises() {
    check(cuesOf([](float) { return 0.0f; }, 60, 4.0f).second == 0, "silence throws nothing");
    const auto held = cuesOf([](float) { return 0.9f; }, 60, 6.0f);
    check(held.first == 1 && held.second == kLanes * SparkCues::kBursts, "a held tone opens each lane once");
    const auto beat = [](float t) { return std::exp(-6.0f * std::fmod(t, 0.5f)); };
    for (const int fps : {24, 30, 60, 120}) {
        const auto c = cuesOf(beat, fps, 8.0f);
        check(c.first == 16, std::to_string(fps) + " fps: sixteen beats open a lane sixteen times, not " + std::to_string(c.first));
    }
    SparkCues still;
    burst::Levels loud{};
    loud.fill(1.0f);
    int thrown = 0;
    for (int i = 0; i < 100; ++i) still.step(loud, 0.0f, [&](const Cue&) { ++thrown; });
    check(thrown == 0, "a stopped clock throws nothing");
}

// A probe of a wall that stands straight before the eye at `z` in the middle half of the picture, nothing round it.
std::vector<uint8_t> wall(ProbeSize size, float z) {
    std::vector<uint8_t> bytes(size.bytes());
    const size_t cells = bytes.size() / 8;
    for (size_t i = 0; i < cells; ++i) {
        const int x = static_cast<int>(i % static_cast<size_t>(size.columns)), y = static_cast<int>(i / static_cast<size_t>(size.columns));
        const bool there = std::abs(2 * x + 1 - size.columns) < size.columns / 2 && std::abs(2 * y + 1 - size.rows) < size.rows / 2;
        const float coded = there ? std::log(z / kNear) / std::log(kFar / kNear) : 1.0f;
        const auto code = static_cast<int>(std::lround(65535.0f * coded));
        uint8_t* c = bytes.data() + 4 * i;
        uint8_t* s = bytes.data() + 4 * (cells + i);
        c[0] = 40;
        c[1] = static_cast<uint8_t>(100 + 4 * (x % 20));
        c[2] = 20;
        s[0] = static_cast<uint8_t>(code / 256);
        s[1] = static_cast<uint8_t>(code % 256);
        s[2] = s[3] = 128;
    }
    return bytes;
}

void placesLieOnWhatIsSeen() {
    const Frame frame = Frame::of(1080, 2400);
    const ProbeSize size = ProbeSize::of(1080, 2400);
    check(size.columns == 24 && size.rows == 48, "an upright picture is probed 24 by 48");
    check(ProbeSize::of(2400, 1080) == ProbeSize{48, 24} && ProbeSize::of(1, 1).bytes() > 0, "a lying one 48 by 24");
    Places none;
    std::vector<uint8_t> sky(size.bytes(), 255);
    none.read(sky.data(), size, frame, 0.1f);
    check(!none.any() && none.pick(1) == nullptr, "no surface, no place");

    Places near, far;
    near.read(wall(size, 0.8f).data(), size, frame, 0.1f);
    far.read(wall(size, 20.0f).data(), size, frame, 0.1f);
    check(near.any() && std::fabs(near.distance() - 0.8f) < 0.01f && std::fabs(far.distance() - 20.0f) < 0.2f, "one unit is how far away the scene is");
    for (uint32_t seed = 0; seed < 200; ++seed) {
        const Place *a = near.pick(seed), *b = far.pick(seed);
        if (!a || !b) {
            check(false, "a wall has places");
            return;
        }
        bool same = true;
        for (size_t i = 0; i < 3; ++i) same = same && std::fabs(a->pos[i] - b->pos[i]) < 0.01f;
        check(same, "a style's world may be any size, the places are the same");
        check(std::fabs(a->pos[2] + 1.0f) < 0.01f && a->normal[2] > 0.99f && std::fabs(a->pos[0]) < 0.36f, "on the wall, facing the eye");
        const Place* c = near.pick(seed + 1000, a);
        check(c && std::hypot(c->pos[0] - a->pos[0], c->pos[1] - a->pos[1]) < 0.8f, "the next burst keeps near the first");
        check(near.pick(seed) == a, "the same seed, the same place");
    }
    // A cut to another distance is followed, not jumped to.
    near.read(wall(size, 8.0f).data(), size, frame, 0.066f);
    check(near.distance() > 0.8f && near.distance() < 2.0f, "the unit eases after a cut");
    for (int i = 0; i < 100; ++i) near.read(wall(size, 8.0f).data(), size, frame, 0.066f);
    check(std::fabs(near.distance() - 8.0f) < 0.1f, "and arrives");
}

Place front() {
    Place p;
    p.pos = {0.1f, 0.2f, -1.0f};
    p.normal = {0.0f, 0.0f, 1.0f};
    p.colour = {0.1f, 0.6f, 0.3f};
    return p;
}

bool same(const std::vector<Corner>& a, const std::vector<Corner>& b) {
    return a.size() == b.size() && (a.empty() || std::memcmp(a.data(), b.data(), a.size() * sizeof(Corner)) == 0);
}

void burstsFlyAndBurnOut() {
    const std::string effect = shipped();
    check(!effect.empty(), "the app's effect is there");
    SparkBursts one(effect), again(effect), other(effect);
    check(one.ready(), "Effekseer reads it");
    one.play(front(), 1.0f, 7);
    again.play(front(), 1.0f, 7);
    other.play(front(), 1.0f, 8);
    size_t most = 0;
    int streaks = 0, splinters = 0;
    bool differs = false;
    for (int i = 0; i < 240; ++i) {
        for (SparkBursts* b : {&one, &again, &other}) b->step(1.0f / 60.0f);
        check(same(one.corners(), again.corners()), "the same seed throws the same burst");
        differs = differs || !same(one.corners(), other.corners());
        most = std::max(most, one.corners().size() / 6);
        for (const Corner& c : one.corners()) {
            (c.splinter > 0.5f ? splinters : streaks)++;
            for (const float v : c.pos) check(std::isfinite(v) && std::fabs(v) < 5.0f, "no spark leaves the scene");
        }
        if (i == 10) {
            float ahead = 0.0f;
            for (const Corner& c : one.corners()) ahead += c.pos[2] + 1.0f;
            check(ahead > 0.0f, "they fly off the surface, not into it");
        }
    }
    check(differs, "another seed throws another burst");
    check(most > 20 && streaks > 0 && splinters > 0, "a burst is streaks and splinters, " + std::to_string(most) + " at most");
    check(one.corners().empty(), "in four seconds all is burnt out");

    // As large as SparkLayer ever throws them, straight at the eye: none may fill the picture on its way.
    for (uint32_t seed = 0; seed < 60; ++seed) {
        SparkBursts big(effect);
        big.play(front(), 3.2f, seed);
        for (int i = 0; i < 100; ++i) {
            big.step(1.0f / 60.0f);
            const std::vector<Corner>& all = big.corners();
            for (size_t c = 0; c + 5 < all.size(); c += 6) {
                float left = 1e9f, right = -1e9f, down = 1e9f, up = -1e9f;
                bool before = true;
                for (size_t k = c; k < c + 6; ++k) {
                    const float z = -all[k].pos[2];
                    before = before && z > 0.1f;
                    // The part of it on an upright screen, whose short side is 2 across.
                    const float x = std::clamp(all[k].pos[0] * kLens / z, -1.0f, 1.0f), y = std::clamp(all[k].pos[1] * kLens / z, -2.2f, 2.2f);
                    left = std::min(left, x), right = std::max(right, x);
                    down = std::min(down, y), up = std::max(up, y);
                }
                if (!before || right - left > 0.8f || up - down > 0.8f) {
                    check(false, "a spark fills the picture on its way past the eye: " + std::to_string(right - left) + " by " + std::to_string(up - down) + " at " + std::to_string(-all[c].pos[2]));
                    seed = 1000, i = 1000;
                    break;
                }
            }
        }
    }

    one.play(front(), 1.0f, 9);
    one.step(0.1f);
    const std::vector<Corner> held = one.corners();
    one.step(0.0f);
    check(!held.empty() && same(held, one.corners()), "a stopped clock holds them where they are");
    one.clear();
    check(one.corners().empty(), "clear() takes them away");
    for (uint32_t i = 0; i < 400; ++i) one.play(front(), 1.0f, i);
    for (int i = 0; i < 20; ++i) one.step(1.0f / 60.0f);
    check(one.corners().size() <= 1200 * 6, "however many bursts, never more than twelve hundred sparks");
}

void whatIsNoEffectThrowsNothing() {
    for (const std::string& bytes : {std::string(), std::string("not an effect"), std::string(5000, '\0'), shipped().substr(0, 40)}) {
        SparkBursts b(bytes);
        b.play(front(), 1.0f, 1);
        b.step(0.1f);
        b.clear();
        check(b.corners().empty(), "bytes that are no effect throw nothing");
    }
}

}  // namespace

int main() {
    cuesFollowWhatRises();
    placesLieOnWhatIsSeen();
    burstsFlyAndBurnOut();
    whatIsNoEffectThrowsNothing();
    if (failures == 0) std::printf("sparks_test: all checks passed\n");
    return failures == 0 ? 0 : 1;
}
