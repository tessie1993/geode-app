// Host checks for the solid pieces of Crystal Tumble (core/viz/styles/solids/SolidWorld) on the real Jolt Physics:
// a sound throws them and silence lets them all come to rest and sleep, they lie on the dish and not in it, nothing
// leaves for ever or stops being a number, the same steps give the same pieces, a frame rate changes no pace, the
// controls reach them, and the meshes drawn are the closed hulls that collide. Also the app's own eigenvalue header
// that stands in for Jolt's (solids/jolt).
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <limits>
#include <map>
#include <string>
#include <tuple>
#include <vector>

#include <Jolt/Jolt.h>

#include <Jolt/Physics/Body/MassProperties.h>

#include "viz/styles/solids/SolidWorld.hpp"

using namespace geode::viz::solids;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

constexpr float kFrame = 1.0f / 60.0f;

// Eight stretches of columns that swell in turn, twice a second.
Heights music(float s) {
    Heights h{};
    for (size_t i = 0; i < h.size(); ++i) h[i] = std::exp(-5.0f * std::fmod(2.0f * s + 0.13f * static_cast<float>(i / 8), 1.0f));
    return h;
}

float highest(SolidWorld& w) {
    float top = -100.0f;
    for (const Placed& p : w.pieces()) top = std::max(top, p.pos[1]);
    return top;
}
float heat(SolidWorld& w) {
    float sum = 0.0f;
    for (const Placed& p : w.pieces()) sum += p.heat;
    return sum;
}

bool sound(SolidWorld& w) {
    for (const Placed& p : w.pieces()) {
        const float turn = p.turn[0] * p.turn[0] + p.turn[1] * p.turn[1] + p.turn[2] * p.turn[2] + p.turn[3] * p.turn[3];
        for (const float v : p.pos) {
            if (!std::isfinite(v) || std::fabs(v) > 8.0f) return false;
        }
        if (!(std::fabs(turn - 1.0f) < 0.01f) || !(p.size > 0.0f && p.size < 0.6f) || !(p.heat >= 0.0f && p.heat <= 1.0f) ||
            !(p.tone >= 0.0f && p.tone <= 1.0f) || p.form < 0 || p.form >= kForms) {
            return false;
        }
    }
    return true;
}

void soundThrowsAndSilenceRests() {
    SolidWorld w(240);
    const SolidWorld::Motion m;
    for (int i = 0; i < 240; ++i) w.step(kFrame, Heights{}, m);
    const float lying = highest(w);
    check(w.awake() == 0 && heat(w) == 0.0f, "in silence all sleep and none glows, " + std::to_string(w.awake()) + " awake");
    const size_t still = w.pieces().size();
    check(still > 120, "and most lie in the dish, " + std::to_string(still));
    const std::vector<Placed> before = w.pieces();
    for (int i = 0; i < 120; ++i) w.step(kFrame, Heights{}, m);
    const std::vector<Placed> after = w.pieces();
    check(before.size() == after.size() && std::memcmp(before.data(), after.data(), before.size() * sizeof(Placed)) == 0, "a silent picture stands still");

    float top = lying, glow = 0.0f;
    for (int i = 0; i < 600; ++i) {
        w.step(kFrame, music(static_cast<float>(i) * kFrame), m);
        top = std::max(top, highest(w));
        glow = std::max(glow, heat(w));
        if (!sound(w)) {
            check(false, "a piece is out of range at frame " + std::to_string(i));
            break;
        }
    }
    check(top > lying + 0.5f && glow > 5.0f, "music throws the pieces and lights them");
    check(w.pieces().size() > 60, "ten loud seconds leave a dish with pieces in it, " + std::to_string(w.pieces().size()));
    int until = 0;
    while (w.awake() > 0 && until < 60 * 8) {
        w.step(kFrame, Heights{}, m);
        ++until;
    }
    check(w.awake() == 0, "and when it stops all come to rest within eight seconds");
    // None through the floor: the columns' tops in silence are the bowl, 0 in the middle.
    float low = 100.0f;
    for (const Placed& p : w.pieces()) low = std::min(low, p.pos[1]);
    check(low > 0.0f, "on the dish, not in it");
}

void everyColumnStandsAsItIsTold() {
    SolidWorld w(1);
    const auto rest = w.columns();
    for (size_t at = 0; at < rest.size(); at += 7) {
        Heights h{};
        h[at] = 1.0f;
        for (int i = 0; i < 60; ++i) w.step(kFrame, h, {});
        const auto& now = w.columns();
        bool own = false, others = false;
        for (size_t i = 0; i < now.size(); ++i) {
            const bool rose = now[i].pos[1] > rest[i].pos[1] + 0.05f;
            own = own || (i == at && rose);
            others = others || (i != at && rose);
        }
        check(own && !others, "column " + std::to_string(at) + " rises and no other");
        for (int i = 0; i < 90; ++i) w.step(kFrame, Heights{}, {});
    }
    float before = -1.0f;
    bool outward = true;
    for (const Placed& c : rest) {
        const float far = std::sqrt(c.pos[0] * c.pos[0] + c.pos[2] * c.pos[2]);
        outward = outward && far > before - 0.13f;
        before = std::max(before, far);
    }
    check(outward && rest.front().tone == 0.0f && rest.back().tone == 1.0f, "the first is in the middle and they wind outward");
}

// The middle of the pieces: how high, and how far to the side.
struct Middle {
    float x = 0.0f, y = 0.0f;
};
Middle middle(SolidWorld& w) {
    Middle m;
    for (const Placed& p : w.pieces()) {
        m.x += p.pos[0];
        m.y += p.pos[1];
    }
    const float n = static_cast<float>(std::max<size_t>(w.pieces().size(), 1));
    return {m.x / n, m.y / n};
}

void theyWeighAndLeanAsTold() {
    const auto after = [](const SolidWorld::Motion& m, float seconds) {
        SolidWorld w(200);
        for (int i = 0; i < 180; ++i) w.step(kFrame, Heights{}, {});
        for (int i = 0; i < static_cast<int>(seconds * 60.0f); ++i) w.step(kFrame, music(static_cast<float>(i) * kFrame), m);
        check(sound(w), "all in range");
        return middle(w);
    };
    SolidWorld::Motion up, down, afloat, right, left;
    up.rise = 1.0f;
    down.rise = -1.0f;
    afloat.afloat = 1.0f;
    right.leanX = 0.5f;
    left.leanX = -0.5f;
    const float usual = after({}, 1.5f).y, light = after(up, 1.5f).y, heavy = after(down, 1.5f).y, hanging = after(afloat, 1.5f).y;
    check(light > usual + 0.1f && heavy < usual && hanging > usual + 0.05f,
          "light ones rise and heavy ones stay low: " + std::to_string(heavy) + " " + std::to_string(usual) + " " + std::to_string(hanging) + " " + std::to_string(light));
    check(after(right, 1.0f).x > 0.04f && after(left, 1.0f).x < -0.04f, "and they go to the side they are drawn to");
    // What lies asleep is woken when it is told to weigh less, and all fall back.
    SolidWorld w(200);
    for (int i = 0; i < 240; ++i) w.step(kFrame, Heights{}, {});
    const float lying = middle(w).y;
    for (int i = 0; i < 60; ++i) w.step(kFrame, Heights{}, up);
    const float risen = middle(w).y;
    for (int i = 0; i < 1200; ++i) w.step(kFrame, Heights{}, up);
    check(sound(w), "what goes on rising for twenty seconds stays in range");
    for (int i = 0; i < 480; ++i) w.step(kFrame, Heights{}, {});
    check(risen > lying + 0.05f && w.awake() == 0, "sleepers rise and come to rest again, " + std::to_string(lying) + " " + std::to_string(risen) + " " + std::to_string(w.awake()));
}

void theSameStepsGiveTheSamePieces() {
    const auto play = [](int fps) {
        SolidWorld w(200);
        for (int i = 0; i < 3 * fps; ++i) w.step(1.0f / static_cast<float>(fps), music(std::floor(static_cast<float>(i) * 10.0f / static_cast<float>(fps)) / 10.0f), {});
        return w.pieces();
    };
    const std::vector<Placed> a = play(60), b = play(60);
    check(a.size() == b.size() && std::memcmp(a.data(), b.data(), a.size() * sizeof(Placed)) == 0, "the same steps give the same pieces bit for bit");
    // Sound that changes on whole ticks: every rate steps the same ticks.
    const std::vector<Placed> slow = play(30), fast = play(120);
    check(std::fabs(static_cast<double>(slow.size()) - static_cast<double>(a.size())) < 25.0 &&
              std::fabs(static_cast<double>(fast.size()) - static_cast<double>(a.size())) < 25.0,
          "30 and 120 frames a second play the same piece of time");
}

void theControlsReachThePieces() {
    const auto mean = [](SolidWorld& w) {
        float s = 0.0f;
        for (const Placed& p : w.pieces()) s += p.size;
        return s / static_cast<float>(std::max<size_t>(w.pieces().size(), 1));
    };
    SolidWorld w(200);
    const float usual = mean(w);
    SolidWorld::Motion m;
    m.size = 2.5f;
    m.form = static_cast<int>(Form::Ball);
    m.stir = 1.5f;
    for (int i = 0; i < 240; ++i) w.step(kFrame, Heights{}, m);
    bool all = true;
    for (const Placed& p : w.pieces()) all = all && p.form == static_cast<int>(Form::Ball);
    check(all && mean(w) > 1.8f * usual, "Particle size and Particle shape change what lies there, in silence too");
    for (int i = 0; i < 300; ++i) w.step(kFrame, music(static_cast<float>(i) * kFrame), m);
    check(sound(w), "the largest pieces in the strongest wind stay in range");
    m.size = 0.3f;
    for (int i = 0; i < 300; ++i) w.step(kFrame, music(static_cast<float>(i) * kFrame), m);
    check(sound(w) && mean(w) < 0.6f * usual, "and shrink again");
    w.setCount(20);
    for (int i = 0; i < 120; ++i) w.step(kFrame, music(static_cast<float>(i) * kFrame), {});
    check(w.pieces().size() <= 20, "fewer pieces asked for are fewer drawn");
    w.setCount(100000);
    for (int i = 0; i < 300; ++i) w.step(kFrame, music(static_cast<float>(i) * kFrame), {});
    check(w.pieces().size() > 100 && static_cast<int>(w.pieces().size()) <= SolidWorld::kMostPieces, "and more fall in, up to the most there are");
}

void nonsenseIsHarmless() {
    SolidWorld w(-5);
    Heights bad{};
    bad.fill(std::numeric_limits<float>::quiet_NaN());
    bad[3] = 1.0e9f;
    for (const float dt : {0.0f, -1.0f, std::numeric_limits<float>::quiet_NaN(), std::numeric_limits<float>::infinity(), 1.0e6f, 1.0e-9f}) w.step(dt, bad, {});
    for (int i = 0; i < 60; ++i) w.step(kFrame, bad, {});
    check(sound(w), "a sound frame that is no number and a frame that took an hour leave the pieces in range");
}

void theMeshesAreClosedAndFaceOut() {
    for (int f = 0; f <= kForms; ++f) {
        const std::vector<Corner> mesh = f == kForms ? SolidWorld::columnMesh() : SolidWorld::formMesh(static_cast<Form>(f));
        const std::string name = f == kForms ? "the column" : "form " + std::to_string(f);
        check(!mesh.empty() && mesh.size() % 3 == 0 && mesh.size() < 900, name + " has triangles");
        using Point = std::tuple<int, int, int>;
        const auto key = [](const Corner& c) {
            return Point{static_cast<int>(std::lround(c.pos[0] * 1.0e4f)), static_cast<int>(std::lround(c.pos[1] * 1.0e4f)), static_cast<int>(std::lround(c.pos[2] * 1.0e4f))};
        };
        std::map<std::pair<Point, Point>, int> edges;
        float volume = 0.0f;
        bool agrees = true;
        for (size_t i = 0; i + 2 < mesh.size(); i += 3) {
            const float* a = mesh[i].pos;
            const float* b = mesh[i + 1].pos;
            const float* c = mesh[i + 2].pos;
            const std::array<float, 3> n = {(b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1]), (b[2] - a[2]) * (c[0] - a[0]) - (b[0] - a[0]) * (c[2] - a[2]),
                                            (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])};
            volume += (a[0] * n[0] + a[1] * n[1] + a[2] * n[2]) / 6.0f;
            const float along = n[0] * mesh[i].normal[0] + n[1] * mesh[i].normal[1] + n[2] * mesh[i].normal[2];
            agrees = agrees && along > 0.0f;
            for (size_t e = 0; e < 3; ++e) ++edges[{key(mesh[i + e]), key(mesh[i + (e + 1) % 3])}];
        }
        bool closed = true;
        for (const auto& [edge, times] : edges) closed = closed && times == 1 && edges.count({edge.second, edge.first}) == 1;
        check(closed && agrees && volume > 0.0f, name + " is closed and faces out");
    }
}

// A R = R D for symmetric matrices of every sort: the inertia of a body, one already diagonal, equal values, tiny ones.
void theEigenvaluesAreRight() {
    uint32_t seed = 1;
    const auto next = [&seed] {
        seed = seed * 1664525u + 1013904223u;
        return static_cast<float>(seed >> 8) / 8388608.0f - 1.0f;
    };
    for (int i = 0; i < 400; ++i) {
        const float scale = std::pow(10.0f, static_cast<float>(i % 9) - 5.0f);
        const float off = i % 4 == 0 ? 0.0f : scale;
        const float xy = next() * off, xz = next() * off, yz = next() * off;
        const float same = 3.0f * scale;
        const auto diagonal = [&] { return i % 5 == 0 ? same : (2.5f + next()) * scale; };
        const float xx = diagonal(), yy = diagonal(), zz = diagonal();
        JPH::MassProperties mass;
        mass.mMass = 1.0f;
        mass.mInertia = JPH::Mat44(JPH::Vec4(xx, xy, xz, 0), JPH::Vec4(xy, yy, yz, 0), JPH::Vec4(xz, yz, zz, 0), JPH::Vec4(0, 0, 0, 1));
        JPH::Mat44 turn;
        JPH::Vec3 values;
        const bool ok = mass.DecomposePrincipalMomentsOfInertia(turn, values);
        bool right = ok && values.GetX() >= values.GetY() && values.GetY() >= values.GetZ();
        for (JPH::uint c = 0; ok && c < 3; ++c) {
            const JPH::Vec3 v = turn.GetColumn3(c);
            right = right && std::fabs(v.Length() - 1.0f) < 1.0e-4f && (mass.mInertia.Multiply3x3(v) - values[c] * v).Length() < 2.0e-5f * same;
        }
        if (!right) {
            check(false, "the principal axes of matrix " + std::to_string(i));
            return;
        }
    }
}

}  // namespace

int main() {
    soundThrowsAndSilenceRests();
    everyColumnStandsAsItIsTold();
    theyWeighAndLeanAsTold();
    theSameStepsGiveTheSamePieces();
    theControlsReachThePieces();
    nonsenseIsHarmless();
    theMeshesAreClosedAndFaceOut();
    theEigenvaluesAreRight();
    if (failures == 0) std::printf("solid_world_test: all checks passed\n");
    return failures == 0 ? 0 : 1;
}
