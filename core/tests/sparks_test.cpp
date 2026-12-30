// Host checks for the particles inside a style's scene (core/viz/sparks), on the real Effekseer and the effects the app
// ships: what a links file may say about them, how many come at every frame rate, the places come off the surfaces the
// picture shows and around the spot asked for, speed, life and size each do their own part, the air carries, slows and ends
// those that fly, the same seed throws the same puff, all burns out, and a file that is not an effect only means none.
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iterator>
#include <string>
#include <vector>

#include "viz/sparks/SparkBursts.hpp"
#include "viz/sparks/SparkPlaces.hpp"
#include "viz/sparks/SparkStreams.hpp"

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

constexpr const char* kEffects = "app/src/main/assets/effects/";

std::string shipped(const std::string& name) {
    std::ifstream file(kEffects + name + ".efk", std::ios::binary);
    return {std::istreambuf_iterator<char>(file), {}};
}

const std::vector<std::string> kNames = {"streaks", "splinters", "motes", "bubbles", "grains"};

std::string listed(const std::string& streams) { return "{\"particles\": [" + streams + "]}"; }

void aFileSaysWhatThereIs() {
    std::string why;
    check(streamsIn("{\"nodes\": []}", &why).empty() && why.empty(), "a file without particles has none and is not wrong");
    const std::vector<Stream> two = streamsIn(listed(R"({"name":"low","effect":"grains","rate":[0,40],"life":[2,0.5],"lean":[-1,1,0],"size":1.5},{"name":"high","effect":"motes","rate":3})"), &why);
    check(two.size() == 2 && why.empty(), "two streams are read: " + why);
    if (two.size() != 2) return;
    const std::vector<nodes::Property> all = propertiesOf(two);
    check(all.size() == 3 && all[0].name == "low.rate" && all[1].name == "low.lean" && all[2].name == "low.life", "its ranges are properties, its numbers are not");
    check(std::fabs(all[1].rest - 0.5f) < 1e-6f && all[0].rest == 0.0f, "a range rests where it says, or at its beginning");
    const auto links = nodes::StyleLinks::resting(all);
    const Jobs low = JobReader(two[0], *links).read(*links), high = JobReader(two[1], *links).read(*links);
    check(at(low, Job::Life) == 2.0f && std::fabs(at(low, Job::Lean)) < 1e-6f && at(low, Job::Size) == 1.5f && at(low, Job::Rate) == 0.0f, "at rest each job is where the file puts it");
    check(at(high, Job::Rate) == 3.0f && at(high, Job::Spread) == 4.0f && at(high, Job::Flow) == 1.0f, "one that is not named is the engine's own");
    for (const char* bad : {R"({"name":"Low","effect":"motes","rate":1})", R"({"name":"a","rate":1})", R"({"name":"a","effect":"../x","rate":1})", R"({"name":"a","effect":"motes"})",
                            R"({"name":"a","effect":"motes","rate":0})", R"({"name":"a","effect":"motes","rate":[0,9000]})", R"({"name":"a","effect":"motes","rate":[5,5]})",
                            R"({"name":"a","effect":"motes","rate":[0,5,9]})", R"({"name":"a","effect":"motes","rate":[1]})", R"({"name":"a","effect":"motes","rate":"many"})",
                            R"({"name":"a","effect":"motes","rate":1,"colour":2})", R"({"name":"a","effect":"motes","rate":1},{"name":"a","effect":"motes","rate":1})", "7"}) {
        why.clear();
        check(streamsIn(listed(bad), &why).empty() && !why.empty(), std::string("refused with a reason: ") + bad);
    }
    std::string many;
    for (size_t i = 0; i <= kMostStreams; ++i) many += (i ? "," : "") + std::string("{\"name\":\"a") + std::to_string(i) + "\",\"effect\":\"motes\",\"rate\":1}";
    why.clear();
    check(streamsIn(listed(many), &why).empty() && !why.empty(), "no more streams than there is room for");
}

void asManyComeAsAreAskedFor() {
    for (const int fps : {15, 30, 60, 120}) {
        Emitter e;
        int count = 0;
        const float dt = 1.0f / static_cast<float>(fps);
        for (int i = 0; i < 10 * fps; ++i) {
            e.step(30.0f, dt, [&](uint32_t number, float ago) {
                check(number == static_cast<uint32_t>(count), "they are numbered in turn");
                check(ago >= 0.0f && ago <= dt, "each is born within its frame");
                ++count;
            });
        }
        check(std::abs(count - 300) <= 6, std::to_string(fps) + " fps: thirty a second for ten seconds are 300, not " + std::to_string(count));
        const int before = count;
        for (int i = 0; i < fps; ++i) e.step(0.0f, dt, [&](uint32_t, float) { ++count; });
        e.step(100.0f, 0.0f, [&](uint32_t, float) { ++count; });
        check(count == before, "none at no rate, and none while the clock stands");
    }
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
        const Place* c = near.pick(seed, {0.3f, -0.2f, 0.0f, 0.05f});
        check(c && std::hypot(c->across - 0.3f, c->up + 0.2f) < 0.25f, "a narrow spot is kept to");
        const Place* d = near.pick(seed, {1.0f, 1.0f, 0.0f, 0.05f});
        check(d && d->across > 0.3f && d->up > 0.3f, "a spot with nothing on it gives the surface closest to it");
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

Puff puffOf(uint32_t seed) {
    Puff p;
    p.place = front();
    p.way = p.place.normal;
    p.seed = seed;
    return p;
}

// The middle of all sparks, and how large they are drawn on average.
struct Seen {
    Vec3 middle{};
    float width = 0.0f;
    int alpha = 0;
    size_t count = 0;
};
Seen look(const SparkBursts& b) {
    Seen s;
    const std::vector<Corner>& all = b.corners();
    s.count = all.size() / 6;
    for (size_t c = 0; c + 5 < all.size(); c += 6) {
        s.width += std::hypot(all[c].pos[0] - all[c + 1].pos[0], all[c].pos[1] - all[c + 1].pos[1], all[c].pos[2] - all[c + 1].pos[2]) / static_cast<float>(s.count);
        s.alpha = std::max<int>(s.alpha, all[c].colour[3]);
    }
    for (const Corner& c : all) {
        for (size_t i = 0; i < 3; ++i) s.middle[i] += c.pos[i] / static_cast<float>(all.size());
    }
    return s;
}

void puffsFlyAndBurnOut(const std::string& name) {
    const std::string effect = shipped(name);
    check(!effect.empty(), name + " is there");
    SparkBursts one({effect}), again({effect}), other({effect});
    check(one.ready(), "Effekseer reads " + name);
    one.play(puffOf(7));
    again.play(puffOf(7));
    other.play(puffOf(8));
    const Air still;
    bool differs = false;
    float ahead = 0.0f;
    for (int i = 0; i < 480; ++i) {
        for (SparkBursts* b : {&one, &again, &other}) b->step(1.0f / 60.0f, {&still, 1});
        check(same(one.corners(), again.corners()), name + ": the same seed throws the same puff");
        differs = differs || !same(one.corners(), other.corners());
        for (const Corner& c : one.corners()) {
            for (const float v : c.pos) check(std::isfinite(v) && std::fabs(v) < 5.0f, name + ": none leaves the scene");
        }
        if (i == 12) ahead = look(one).middle[2] + 1.0f;
    }
    check(differs, name + ": another seed throws another puff");
    check(ahead > 0.0f, name + ": they fly off the surface, not into it");
    check(one.corners().empty(), name + ": in eight seconds all is burnt out");
    one.play(puffOf(9));
    one.step(0.1f, {&still, 1});
    const std::vector<Corner> held = one.corners();
    one.step(0.0f, {&still, 1});
    check(!held.empty() && same(held, one.corners()), name + ": a stopped clock holds them where they are");
    one.clear();
    check(one.corners().empty(), name + ": clear() takes them away");
}

// At the engine's limits, straight at the eye: none may fill the picture on its way.
void noneFillsThePicture(const std::string& name) {
    const std::string effect = shipped(name);
    const Air still;
    for (uint32_t seed = 0; seed < 40; ++seed) {
        SparkBursts big({effect});
        Puff p = puffOf(seed);
        p.size = kJobInfo[static_cast<size_t>(Job::Size)].most;
        p.speed = 2.0f;
        big.play(p);
        for (int i = 0; i < 100; ++i) {
            big.step(1.0f / 60.0f, {&still, 1});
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
                    check(false, name + " fills the picture on its way past the eye: " + std::to_string(right - left) + " by " + std::to_string(up - down));
                    return;
                }
            }
        }
    }
}

// Many puffs, so chance evens out; after `seconds`, in one kind of air.
Seen after(float seconds, const Air& air, const std::function<void(Puff&)>& how, int fps = 60) {
    static const std::string effect = shipped("motes");
    SparkBursts b({effect});
    for (uint32_t i = 0; i < 300; ++i) {
        Puff p = puffOf(i * 2654435761u);
        p.way = {1.0f, 0.0f, 0.0f};
        how(p);
        b.play(p);
    }
    for (int i = 0; i < static_cast<int>(std::lround(seconds * static_cast<float>(fps))); ++i) b.step(1.0f / static_cast<float>(fps), {&air, 1});
    return look(b);
}

void eachJobDoesItsOwn() {
    const auto plain = [](Puff&) {};
    const float from = front().pos[0];
    const Seen usual = after(0.5f, {}, plain);
    const Seen fast = after(0.5f, {}, [](Puff& p) { p.speed = 2.0f; });
    const Seen lasting = after(0.5f, {}, [](Puff& p) { p.life = 2.0f; });
    const Seen large = after(0.5f, {}, [](Puff& p) { p.size = 2.0f; });
    const float way = usual.middle[0] - from;
    check(way > 0.02f && fast.middle[0] - from > 1.6f * way && fast.middle[0] - from < 2.4f * way, "twice the speed goes twice as far");
    check(std::fabs(fast.width / usual.width - 1.0f) < 0.1f, "and leaves the size alone");
    check(std::fabs((lasting.middle[0] - from) / way - 1.0f) < 0.25f && std::fabs(lasting.width / usual.width - 1.0f) < 0.1f, "a longer life changes neither its way nor its size");
    check(after(3.0f, {}, [](Puff& p) { p.life = 2.0f; }).count > 2 * std::max<size_t>(after(3.0f, {}, plain).count, 10), "it lasts longer");
    check(std::fabs(large.width / usual.width - 2.0f) < 0.1f && std::fabs(large.middle[0] - usual.middle[0]) < 0.01f, "twice the size is twice as wide and nothing else");

    const Seen lifted = after(1.0f, {.lift = 0.5f}, plain), blown = after(1.0f, {.wind = -0.5f}, plain), level = after(1.0f, {}, plain);
    check(std::fabs(lifted.middle[1] - level.middle[1] - 0.375f) < 0.03f, "the lift carries those in the air up, softly at first");
    check(std::fabs(blown.middle[0] - level.middle[0] + 0.375f) < 0.03f, "and the wind to the left");
    const Seen slow = after(0.5f, {.flow = 0.0f}, plain);
    check(slow.count == 0 || std::fabs(slow.middle[0] - from) < 0.02f, "without flow they stand");
    check(after(0.5f, {.light = 0.0f}, plain).alpha == 0 && after(0.5f, {.light = 2.0f}, plain).alpha > 200 && usual.alpha <= 128, "their light goes from none to twice");

    const size_t all = after(1.0f, {}, plain).count;
    size_t left[2] = {};
    for (int i = 0; i < 2; ++i) left[i] = after(1.0f, {.end = 1.0f}, plain, i ? 120 : 30).count;
    // e^-1 have not ended; those that end take 0.3 s to fade.
    check(left[0] > all / 4 && left[0] < 2 * all / 3, "an end of one a second leaves about half after a second: " + std::to_string(left[0]) + " of " + std::to_string(all));
    check(std::abs(static_cast<int>(left[0]) - static_cast<int>(left[1])) < 12, "at any frame rate");
}

void neverTooMany() {
    SparkBursts b({shipped("grains")});
    const Air still;
    for (uint32_t i = 0; i < 2000; ++i) b.play(puffOf(i));
    for (int i = 0; i < 20; ++i) b.step(1.0f / 60.0f, {&still, 1});
    check(b.corners().size() <= static_cast<size_t>(SparkBursts::kMostSparks) * 6, "however many puffs, never more sparks than the most");
}

void whatIsNoEffectThrowsNothing() {
    for (const std::string& bytes : {std::string(), std::string("not an effect"), std::string(5000, '\0'), shipped("motes").substr(0, 40)}) {
        SparkBursts b({bytes});
        b.play(puffOf(1));
        b.step(0.1f, {});
        b.clear();
        check(b.corners().empty(), "bytes that are no effect throw nothing");
        SparkBursts mixed({bytes, shipped("motes")});
        Puff p = puffOf(1);
        mixed.play(p);
        p.stream = 1;
        mixed.play(p);
        p.stream = 2;
        mixed.play(p);
        mixed.step(0.2f, {});
        check(look(mixed).count == 1, "and leave the other streams alone");
    }
}

}  // namespace

int main() {
    aFileSaysWhatThereIs();
    asManyComeAsAreAskedFor();
    placesLieOnWhatIsSeen();
    size_t files = 0;
    for (const auto& file : std::filesystem::directory_iterator(kEffects)) files += file.path().extension() == ".efk" ? 1 : 0;
    check(files == kNames.size(), "every effect the app ships is looked at here");
    for (const std::string& name : kNames) {
        puffsFlyAndBurnOut(name);
        noneFillsThePicture(name);
    }
    eachJobDoesItsOwn();
    neverTooMany();
    whatIsNoEffectThrowsNothing();
    if (failures == 0) std::printf("sparks_test: all checks passed\n");
    return failures == 0 ? 0 : 1;
}
