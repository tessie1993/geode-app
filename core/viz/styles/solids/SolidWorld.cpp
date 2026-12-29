#include "viz/styles/solids/SolidWorld.hpp"

// Jolt.h comes before every other Jolt header.
#include <Jolt/Jolt.h>

#include <Jolt/Core/JobSystemSingleThreaded.h>
#include <Jolt/Core/TempAllocator.h>
#include <Jolt/Physics/Body/BodyCreationSettings.h>
#include <Jolt/Physics/Collision/CollisionDispatch.h>
#include <Jolt/Physics/Collision/ContactListener.h>
#include <Jolt/Physics/Collision/PhysicsMaterialSimple.h>
#include <Jolt/Physics/Collision/Shape/ConvexHullShape.h>
#include <Jolt/Physics/Collision/Shape/ScaledShape.h>
#include <Jolt/Physics/PhysicsSettings.h>
#include <Jolt/Physics/PhysicsSystem.h>
#include <Jolt/RegisterTypes.h>

#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <mutex>

namespace geode::viz::solids {

namespace {

constexpr float kMetre = 0.2f;                 // one of Jolt's metres in the picture's units
constexpr float kGravity = 19.0f;              // brisk for things this size: they read as heavy, not as floating
constexpr float kColumnApart = 1.12f;          // metres between two columns' middles
constexpr float kColumnGap = 0.05f;
constexpr float kColumnTall = 8.0f;
constexpr float kBowl = 0.058f;                // how much higher a column stands by its distance squared
constexpr float kInward = 1.5f;                // a pull to the middle on what flies wide, a second squared and a metre
constexpr float kStroke = 1.9f;                // how far a column rises at level 1
constexpr float kLean = 9.0f;                  // the pull of a full lean, a second squared
constexpr float kRiseSpeed = 11.5f;            // metres a second, what throws a piece about three metres up
constexpr float kFallSpeed = 5.0f;
constexpr float kPieceSize = 0.50f;            // a middling piece's half length
constexpr float kDropFrom = 9.5f;              // metres over the dish's middle
constexpr float kLost = -5.0f;                 // under this a piece has left the dish
constexpr float kGrow = 0.30f;                 // seconds a piece takes to appear or go
constexpr int kReshapesATick = 20;
constexpr uint64_t kColumnMark = 1000000;      // a body's user data: a piece's index, or this and a column's

// Fixed numbers for a fixed index: the same pieces on every phone and in every export.
float hash01(uint32_t n) {
    n = (n ^ 61u) ^ (n >> 16);
    n *= 9u;
    n ^= n >> 4;
    n *= 0x27d4eb2du;
    n ^= n >> 15;
    return static_cast<float>(n & 0xffffffu) / 16777216.0f;
}

namespace layer {
constexpr JPH::ObjectLayer kColumn = 0;
constexpr JPH::ObjectLayer kPiece = 1;
}  // namespace layer

class BroadLayers final : public JPH::BroadPhaseLayerInterface {
public:
    JPH::uint GetNumBroadPhaseLayers() const override { return 2; }
    JPH::BroadPhaseLayer GetBroadPhaseLayer(JPH::ObjectLayer l) const override {
        return JPH::BroadPhaseLayer(static_cast<JPH::BroadPhaseLayer::Type>(l));
    }
};
class BroadPairs final : public JPH::ObjectVsBroadPhaseLayerFilter {
public:
    bool ShouldCollide(JPH::ObjectLayer a, JPH::BroadPhaseLayer b) const override {
        return a == layer::kPiece || b == JPH::BroadPhaseLayer(static_cast<JPH::BroadPhaseLayer::Type>(layer::kPiece));
    }
};
class LayerPairs final : public JPH::ObjectLayerPairFilter {
public:
    bool ShouldCollide(JPH::ObjectLayer a, JPH::ObjectLayer b) const override { return a == layer::kPiece || b == layer::kPiece; }
};

// Jolt keeps its collision table for the whole process; the first world fills it. This is JPH::RegisterTypes() for the
// two shapes used here, in its order: that function names every shape, joint, vehicle and ragdoll there is, and the
// linker would then have to keep them all, over half a megabyte a phone. Its factory is only for loading saved
// scenes. A new shape here needs its own sRegister().
void readyJolt() {
    static std::once_flag once;
    std::call_once(once, [] {
        // What RegisterTypes() checks first: these headers and the library were built with the same settings.
        if (!JPH::VerifyJoltVersionID()) std::abort();
        JPH::RegisterDefaultAllocator();
        JPH::CollisionDispatch::sInit();
        JPH::ConvexShape::sRegister();
        JPH::ConvexHullShape::sRegister();
        JPH::ScaledShape::sRegister();
        JPH::PhysicsMaterial::sDefault = new JPH::PhysicsMaterialSimple("Default", JPH::Color::sGrey);
    });
}

std::vector<JPH::Vec3> cornersOf(Form form) {
    std::vector<JPH::Vec3> p;
    const auto ring = [&p](int sides, float radius, float y, float offset = 0.0f) {
        for (int i = 0; i < sides; ++i) {
            const float a = 6.2831853f * (static_cast<float>(i) + offset) / static_cast<float>(sides);
            p.emplace_back(radius * std::cos(a), y, radius * std::sin(a));
        }
    };
    switch (form) {
        case Form::Crystal:   // a quartz: six sides, a point at each end, one blunter
            ring(6, 0.46f, 0.42f);
            ring(6, 0.46f, -0.55f);
            p.emplace_back(0.05f, 1.0f, 0.03f);
            p.emplace_back(-0.03f, -0.88f, 0.02f);
            break;
        case Form::Cube:
            ring(4, 0.86f, 0.60f, 0.5f);
            ring(4, 0.86f, -0.60f, 0.5f);
            break;
        case Form::Gem:       // a cut stone: table, girdle, point
            ring(8, 0.52f, 0.42f, 0.5f);
            ring(8, 0.86f, 0.14f);
            p.emplace_back(0.0f, -0.72f, 0.0f);
            break;
        case Form::Splinter:
            ring(3, 0.30f, 0.45f);
            ring(4, 0.33f, -0.50f, 0.3f);
            p.emplace_back(0.12f, 1.12f, -0.05f);
            p.emplace_back(-0.10f, -1.05f, 0.08f);
            break;
        case Form::Plate:
            ring(6, 0.88f, 0.17f);
            ring(6, 0.88f, -0.17f);
            break;
        case Form::Chunk:     // a cube with its corners broken off, no two alike
            for (int i = 0; i < 8; ++i) {
                const JPH::Vec3 c((i & 1) != 0 ? 0.62f : -0.62f, (i & 2) != 0 ? 0.55f : -0.55f, (i & 4) != 0 ? 0.58f : -0.58f);
                for (int axis = 0; axis < 3; ++axis) {
                    JPH::Vec3 q = c;
                    q.SetComponent(static_cast<JPH::uint>(axis), c[static_cast<JPH::uint>(axis)] * (0.10f + 0.55f * hash01(static_cast<uint32_t>(i * 3 + axis + 7))));
                    p.push_back(q);
                }
            }
            break;
        case Form::Ball: {    // twenty faces
            constexpr float a = 0.4253f, b = 0.6882f;
            for (int i = 0; i < 4; ++i) {
                const float u = (i & 1) != 0 ? a : -a, v = (i & 2) != 0 ? b : -b;
                p.emplace_back(0.0f, u, v);
                p.emplace_back(u, v, 0.0f);
                p.emplace_back(v, 0.0f, u);
            }
            break;
        }
    }
    return p;
}

JPH::RefConst<JPH::ConvexHullShape> hullOf(const std::vector<JPH::Vec3>& corners, float round) {
    readyJolt();
    JPH::ConvexHullShapeSettings settings(corners.data(), static_cast<int>(corners.size()), round);
    settings.mDensity = 1000.0f;
    const JPH::ShapeSettings::ShapeResult made = settings.Create();
    return made.IsValid() ? static_cast<const JPH::ConvexHullShape*>(made.Get().GetPtr()) : nullptr;
}

const JPH::ConvexHullShape* formHull(int form) {
    static const std::array<JPH::RefConst<JPH::ConvexHullShape>, kForms> kHulls = [] {
        std::array<JPH::RefConst<JPH::ConvexHullShape>, kForms> out;
        for (int i = 0; i < kForms; ++i) out[static_cast<size_t>(i)] = hullOf(cornersOf(static_cast<Form>(i)), 0.04f);
        return out;
    }();
    return kHulls[static_cast<size_t>(std::clamp(form, 0, kForms - 1))];
}

const JPH::ConvexHullShape* columnHull() {
    static const JPH::RefConst<JPH::ConvexHullShape> kHull = [] {
        std::vector<JPH::Vec3> p;
        const float radius = (kColumnApart - kColumnGap) / std::sqrt(3.0f);
        for (int i = 0; i < 6; ++i) {
            const float a = 6.2831853f * (static_cast<float>(i) + 0.5f) / 6.0f;
            p.emplace_back(radius * std::cos(a), 0.5f * kColumnTall, radius * std::sin(a));
            p.emplace_back(radius * std::cos(a), -0.5f * kColumnTall, radius * std::sin(a));
        }
        return hullOf(p, 0.03f);
    }();
    return kHull;
}

// The hull Jolt collides is the hull that is drawn: each face a fan round its middle.
std::vector<Corner> meshOf(const JPH::ConvexHullShape* hull, float scale, JPH::Vec3Arg shift) {
    std::vector<Corner> out;
    if (hull == nullptr) return out;
    std::array<JPH::uint, 32> index{};
    for (JPH::uint f = 0; f < hull->GetNumFaces(); ++f) {
        const JPH::uint n = std::min<JPH::uint>(hull->GetFaceVertices(f, static_cast<JPH::uint>(index.size()), index.data()), static_cast<JPH::uint>(index.size()));
        if (n < 3) continue;
        JPH::Vec3 middle = JPH::Vec3::sZero();
        for (JPH::uint i = 0; i < n; ++i) middle += hull->GetPoint(index[i]);
        middle /= static_cast<float>(n);
        const JPH::Vec3 normal = (hull->GetPoint(index[1]) - hull->GetPoint(index[0])).Cross(hull->GetPoint(index[2]) - hull->GetPoint(index[0])).NormalizedOr(JPH::Vec3::sAxisY());
        const auto corner = [&](JPH::Vec3Arg at, float rim) {
            const JPH::Vec3 q = (at + shift) * scale;
            out.push_back({{q.GetX(), q.GetY(), q.GetZ()}, {normal.GetX(), normal.GetY(), normal.GetZ()}, rim});
        };
        for (JPH::uint i = 0; i < n; ++i) {
            corner(middle, 0.0f);
            corner(hull->GetPoint(index[i]), 1.0f);
            corner(hull->GetPoint(index[(i + 1) % n]), 1.0f);
        }
    }
    return out;
}

struct Column {
    float x = 0.0f, z = 0.0f;
    float rest = 0.0f;     // its top's height in silence
    float gain = 1.0f;
    float up = 0.0f, upBefore = 0.0f;   // over its rest
    JPH::BodyID body;
};

// Five rings of a honeycomb, from the middle outward and each ring round from the same side: a line of neighbours is a
// path that winds out over the dish.
std::array<Column, kColumns> layColumns() {
    struct Cell {
        int ring;
        float round;   // whole turns, 0..1
        Column column;
    };
    std::vector<Cell> cells;
    for (int q = -4; q <= 4; ++q) {
        for (int r = -4; r <= 4; ++r) {
            const int ring = std::max({std::abs(q), std::abs(r), std::abs(q + r)});
            if (ring > 4) continue;
            Column c;
            c.x = kColumnApart * (static_cast<float>(q) + 0.5f * static_cast<float>(r));
            c.z = kColumnApart * 0.8660254f * static_cast<float>(r);
            const float round = std::atan2(c.z, c.x) / 6.2831853f + 1.0001f;
            cells.push_back({ring, round - std::floor(round), c});
        }
    }
    std::sort(cells.begin(), cells.end(), [](const Cell& a, const Cell& b) { return a.ring != b.ring ? a.ring < b.ring : a.round < b.round; });
    std::array<Column, kColumns> out;
    for (size_t i = 0; i < out.size(); ++i) {
        Column& c = out[i];
        c = cells[i].column;
        c.rest = kBowl * (c.x * c.x + c.z * c.z);
        // The outer ones throw towards the rim, so they throw less high.
        c.gain = (0.90f + 0.22f * hash01(static_cast<uint32_t>(i) + 101u)) * (1.0f - 0.07f * static_cast<float>(cells[i].ring));
    }
    return out;
}

enum class Stage { Waiting, Playing, Leaving };

struct Piece {
    JPH::BodyID body;
    Stage stage = Stage::Waiting;
    int form = 0;
    float vary = 1.0f;       // its own size among the others
    float shade = 1.0f;
    float size = 0.0f;       // metres, as Jolt has it now
    float tone = 0.0f;
    float hit = 0.0f;        // what a collision asks of heat
    float heat = 0.0f;
    float shown = 0.0f;      // 0..1, growing in or shrinking away
    float age = 0.0f;        // seconds of sound
    float span = 1.0f;       // how long it stays, against the others
    JPH::Vec3 at = JPH::Vec3::sZero(), was = JPH::Vec3::sZero();
    JPH::Quat turn = JPH::Quat::sIdentity(), turned = JPH::Quat::sIdentity();
};

float toneOf(size_t column) { return static_cast<float>(column) / static_cast<float>(kColumns - 1); }

}  // namespace

struct SolidWorld::Impl final : JPH::ContactListener {
    BroadLayers broadLayers;
    BroadPairs broadPairs;
    LayerPairs layerPairs;
    JPH::TempAllocatorImplWithMallocFallback scratch{3 * 1024 * 1024};
    JPH::JobSystemSingleThreaded jobs{JPH::cMaxPhysicsJobs};
    JPH::PhysicsSystem physics;
    std::array<Column, kColumns> columns = layColumns();
    std::vector<Piece> pieces;
    Heights levels{};
    int count = 0;
    double owed = 0.0;
    float births = 0.0f;
    uint32_t born = 0;
    size_t nextReshape = 0;
    float damping = -1.0f;
    float weight = 1.0f;     // how much of kGravity there is now, and there was when all were last woken for it
    float woken = 1.0f;
    float still = 0.0f;      // seconds since a column moved or the weight changed
    double windClock = 0.0;
    std::vector<Placed> drawn;
    std::array<Placed, kColumns> drawnColumns{};

    JPH::BodyInterface& bodies() { return physics.GetBodyInterfaceNoLock(); }

    explicit Impl(int wanted) {
        physics.Init(kMostPieces + kColumns, 1, 8192, 6144, broadLayers, broadPairs, layerPairs);
        physics.SetGravity(JPH::Vec3(0.0f, -kGravity, 0.0f));
        JPH::PhysicsSettings settings = physics.GetPhysicsSettings();
        settings.mNumVelocitySteps = 6;
        settings.mNumPositionSteps = 1;
        settings.mPointVelocitySleepThreshold = 0.30f;
        physics.SetPhysicsSettings(settings);
        physics.SetContactListener(this);
        for (size_t i = 0; i < columns.size(); ++i) {
            Column& c = columns[i];
            JPH::BodyCreationSettings s(columnHull(), JPH::RVec3(c.x, c.rest - 0.5f * kColumnTall, c.z), JPH::Quat::sIdentity(),
                                        JPH::EMotionType::Kinematic, layer::kColumn);
            s.mFriction = 0.55f;
            s.mUserData = kColumnMark + i;
            c.body = bodies().CreateAndAddBody(s, JPH::EActivation::Activate);
        }
        count = std::clamp(wanted, 1, kMostPieces);
        pieces.resize(kMostPieces);
        for (size_t i = 0; i < pieces.size(); ++i) {
            const auto n = static_cast<uint32_t>(i) * 7u;
            Piece& p = pieces[i];
            p.form = static_cast<int>(i % 6);
            p.vary = 0.68f + 0.72f * hash01(n + 1u) * hash01(n + 2u) + 0.18f * hash01(n + 3u);
            p.shade = 0.62f + 0.55f * hash01(n + 4u);
            p.span = 0.6f + 0.8f * hash01(n + 5u);
        }
        layFirst();
        // They have fallen into a heap before anyone looks: an export that opens on silence shows it lying.
        for (int i = 0; i < 16; ++i) tick(Motion{});
    }

    ~Impl() override {
        for (Piece& p : pieces) {
            if (p.body.IsInvalid()) continue;
            if (p.stage != Stage::Waiting) bodies().RemoveBody(p.body);
            bodies().DestroyBody(p.body);
        }
        for (Column& c : columns) {
            bodies().RemoveBody(c.body);
            bodies().DestroyBody(c.body);
        }
    }

    // Six in ten lie in the dish from the first frame, over the columns in layers; the others drop in with the sound.
    void layFirst() {
        const int lying = count * 6 / 10;
        for (int i = 0; i < lying; ++i) {
            const size_t c = static_cast<size_t>(i * 23) % columns.size();
            const float layerOf = static_cast<float>(i / kColumns);
            const auto n = static_cast<uint32_t>(i) + 9000u;
            Piece& p = pieces[static_cast<size_t>(i)];
            enter(p, i, JPH::Vec3(columns[c].x + 0.5f * (hash01(n) - 0.5f), columns[c].rest + 0.42f + 0.62f * layerOf, columns[c].z + 0.5f * (hash01(n + 2u) - 0.5f)), JPH::Vec3::sZero(), 1.0f);
            p.shown = 1.0f;
            p.tone = toneOf(c);
            p.age = hash01(n + 1u) * 12.0f;
        }
    }

    JPH::Quat anyTurn(uint32_t n) {
        const JPH::Vec4 q(hash01(n) - 0.5f, hash01(n + 1u) - 0.5f, hash01(n + 2u) - 0.5f, hash01(n + 3u) - 0.4999f);
        return JPH::Quat(q).Normalized();
    }

    JPH::RefConst<JPH::Shape> shapeOf(int form, float size) {
        return new JPH::ScaledShape(formHull(form), JPH::Vec3::sReplicate(size));
    }

    void enter(Piece& p, int index, JPH::Vec3Arg at, JPH::Vec3Arg speed, float size) {
        const auto n = born++ * 11u + 400u;
        p.size = kPieceSize * p.vary * size;
        p.at = p.was = at;
        p.turn = p.turned = anyTurn(n);
        p.stage = Stage::Playing;
        p.age = p.heat = p.hit = p.shown = 0.0f;
        const JPH::Vec3 spin(6.0f * (hash01(n + 5u) - 0.5f), 6.0f * (hash01(n + 6u) - 0.5f), 6.0f * (hash01(n + 7u) - 0.5f));
        const JPH::RefConst<JPH::Shape> shape = shapeOf(p.form, p.size);
        if (p.body.IsInvalid()) {
            JPH::BodyCreationSettings s(shape, at, p.turn, JPH::EMotionType::Dynamic, layer::kPiece);
            s.mFriction = 0.45f;
            s.mRestitution = 0.22f;
            s.mLinearDamping = std::max(damping, 0.0f);
            s.mAngularDamping = 0.25f;
            s.mMaxLinearVelocity = 30.0f;
            s.mUserData = static_cast<JPH::uint64>(index);
            p.body = bodies().CreateBody(s)->GetID();
        } else {
            bodies().SetShape(p.body, shape, true, JPH::EActivation::DontActivate);
            bodies().SetPositionAndRotation(p.body, at, p.turn, JPH::EActivation::DontActivate);
        }
        bodies().AddBody(p.body, JPH::EActivation::Activate);
        bodies().SetLinearAndAngularVelocity(p.body, speed, spin);
    }

    void leave(Piece& p) {
        bodies().RemoveBody(p.body);
        p.stage = Stage::Waiting;
        p.shown = 0.0f;
    }

    float presence() const {
        float sum = 0.0f, most = 0.0f;
        for (const float l : levels) {
            sum += l;
            most = std::max(most, l);
        }
        return std::clamp(0.6f * most + 1.6f * sum / static_cast<float>(kColumns), 0.0f, 1.0f);
    }

    void moveColumns(float h) {
        bool moved = false;
        for (size_t i = 0; i < columns.size(); ++i) {
            Column& c = columns[i];
            c.upBefore = c.up;
            const float want = kStroke * c.gain * levels[i];
            float speed = std::clamp((want - c.up) * 24.0f, -kFallSpeed, kRiseSpeed);
            if (std::fabs(want - c.up) < 0.002f) speed = 0.0f;
            c.up += speed * h;
            moved = moved || speed != 0.0f;
            bodies().SetLinearVelocity(c.body, JPH::Vec3(0.0f, speed, 0.0f));
        }
        still = moved ? 0.0f : still + h;
        if (!moved) return;
        // A column that sinks takes its hold from what sleeps on it, and Jolt wakes nothing for that.
        for (Piece& p : pieces) {
            if (p.stage != Stage::Waiting) bodies().ActivateBody(p.body);
        }
    }

    void rain(float h, float sound, const Motion& m) {
        // As many a second as grow old, a piece stays for about 2 x life seconds of full sound; and when more are asked for
        // than there are, the missing ones within about a second and a half.
        int here = 0;
        for (int i = 0; i < count; ++i) here += pieces[static_cast<size_t>(i)].stage != Stage::Waiting ? 1 : 0;
        const float missing = std::max(static_cast<float>(count - here) - 0.15f * static_cast<float>(count), 0.0f);
        births = std::min(births + h * sound * (static_cast<float>(count) / std::max(2.0f * m.life, 2.0f) + missing / 1.5f), 5.0f);
        for (int i = 0; i < count && births >= 1.0f; ++i) {
            Piece& p = pieces[static_cast<size_t>(i)];
            if (p.stage != Stage::Waiting) continue;
            births -= 1.0f;
            const float a = 2.3999632f * static_cast<float>(born % 4096u);   // the golden angle: never twice in one place running
            const float r = 3.6f * std::sqrt(hash01(born + 77u));
            enter(p, i, JPH::Vec3(r * std::cos(a), kDropFrom + 1.5f * hash01(born + 78u), r * std::sin(a)), JPH::Vec3(0.0f, -2.0f, 0.0f), m.size);
            p.tone = toneOf(born * 23u % static_cast<uint32_t>(kColumns));
        }
    }

    // Size and form follow their controls a few pieces a tick, a little at a time, so the pile makes room.
    void reshape(const Motion& m) {
        int left = kReshapesATick;
        for (size_t seen = 0; seen < pieces.size() && left > 0; ++seen) {
            const size_t i = nextReshape;
            nextReshape = (nextReshape + 1) % pieces.size();
            Piece& p = pieces[i];
            const int form = m.form == kMix ? static_cast<int>(i % 6) : std::clamp(m.form, 0, kForms - 1);
            const float want = kPieceSize * p.vary * m.size;
            if (p.stage == Stage::Waiting) {
                p.form = form;
                continue;
            }
            if (form == p.form && std::fabs(want / p.size - 1.0f) < 0.04f) continue;
            p.form = form;
            p.size = std::clamp(want, p.size * 0.93f, p.size * 1.07f);
            bodies().SetShape(p.body, shapeOf(p.form, p.size), true, JPH::EActivation::Activate);
            --left;
        }
    }

    // What flies out over the rim is drawn back a little, or a loud minute would empty the dish.
    void gatherIn(float h) {
        for (Piece& p : pieces) {
            if (p.stage != Stage::Playing || p.at.GetY() < 0.8f) continue;
            const float far = std::hypot(p.at.GetX(), p.at.GetZ());
            if (far < 2.2f) continue;
            const float pull = -kInward * h * std::min(far - 2.2f, 4.0f) / far;
            bodies().AddLinearVelocity(p.body, JPH::Vec3(p.at.GetX() * pull, 0.0f, p.at.GetZ() * pull));
        }
    }

    void blow(float h, float stir) {
        windClock += static_cast<double>(h);
        const auto t = static_cast<float>(std::fmod(windClock, 628.31853));
        for (Piece& p : pieces) {
            if (p.stage != Stage::Playing || p.at.GetY() < 1.6f) continue;
            const float x = 0.55f * p.at.GetX(), y = 0.45f * p.at.GetY(), z = 0.55f * p.at.GetZ();
            const JPH::Vec3 round(-p.at.GetZ(), 0.0f, p.at.GetX());
            const JPH::Vec3 gust(std::sin(y + 1.7f * z + t), 0.5f * std::sin(x + z + 1.3f * t), std::cos(1.3f * x + y - t));
            bodies().AddLinearVelocity(p.body, (2.2f * round + 9.0f * gust) * (stir * h));
        }
    }

    // How heavy everything is and which way it is drawn. What floats high is slowed, or it would sail off.
    void weigh(float h, const Motion& m) {
        const float up = std::clamp(m.rise, -1.0f, 1.0f);
        const float want = (1.0f - 0.92f * std::clamp(m.afloat, 0.0f, 1.0f)) * (1.0f - 1.10f * up);
        weight += (want - weight) * (1.0f - std::exp(-h / 0.10f));
        if (std::fabs(want - weight) < 0.002f) weight = want;
        physics.SetGravity(JPH::Vec3(0.0f, -kGravity * weight, 0.0f));
        if (std::fabs(weight - woken) > 0.1f) {
            // Jolt wakes nothing for another gravity.
            woken = weight;
            still = 0.0f;
            for (const Piece& p : pieces) {
                if (p.stage != Stage::Waiting) bodies().ActivateBody(p.body);
            }
        }
        const JPH::Vec3 lean = kLean * h * JPH::Vec3(std::clamp(m.leanX, -1.0f, 1.0f), 0.0f, std::clamp(m.leanZ, -1.0f, 1.0f));
        const bool leans = lean.LengthSq() > 1.0e-8f;
        const bool light = weight < 0.98f;
        if (!leans && !light) return;
        for (const Piece& p : pieces) {
            if (p.stage != Stage::Playing || p.at.GetY() < 0.5f) continue;
            JPH::Vec3 more = leans ? lean : JPH::Vec3::sZero();
            if (light) {
                const float high = std::clamp((p.at.GetY() - 2.0f) / 6.0f, 0.0f, 1.0f);
                more -= bodies().GetLinearVelocity(p.body) * ((0.5f + 2.5f * high) * (1.0f - std::max(weight, 0.0f)) * h);
                more -= JPH::Vec3(0.0f, 5.0f * high * h, 0.0f);
            }
            bodies().AddLinearVelocity(p.body, more);
        }
    }

    // A heap leans and creeps for minutes, too slowly to see, and one creeping piece keeps all it touches awake. Once
    // nothing moves that anyone could see, everything sleeps and a silent picture costs next to nothing.
    void rest() {
        if (still < 1.0f || physics.GetNumActiveBodies(JPH::EBodyType::RigidBody) == 0) return;
        for (const Piece& p : pieces) {
            if (p.stage == Stage::Waiting) continue;
            if (bodies().GetLinearVelocity(p.body).LengthSq() > 0.05f || bodies().GetAngularVelocity(p.body).LengthSq() > 0.3f) return;
        }
        for (const Piece& p : pieces) {
            if (p.stage != Stage::Waiting) bodies().DeactivateBody(p.body);
        }
    }

    void tick(const Motion& m) {
        constexpr auto h = static_cast<float>(kTick);
        const float sound = presence();
        for (Piece& p : pieces) {
            p.was = p.at;
            p.turned = p.turn;
            p.hit = 0.0f;
        }
        moveColumns(h);
        rain(h, sound, m);
        reshape(m);
        gatherIn(h);
        if (m.stir > 0.0f) blow(h, m.stir);
        weigh(h, m);
        const float air = 0.02f + 0.9f * std::clamp(m.air, 0.0f, 1.0f) * std::clamp(m.air, 0.0f, 1.0f);
        if (std::fabs(air - damping) > 0.005f) {
            damping = air;
            for (const Piece& p : pieces) {
                if (p.body.IsInvalid()) continue;
                const JPH::BodyLockWrite lock(physics.GetBodyLockInterfaceNoLock(), p.body);
                if (lock.Succeeded()) lock.GetBody().GetMotionProperties()->SetLinearDamping(air);
            }
        }
        rest();
        physics.Update(h, 1, &scratch, &jobs);

        for (size_t i = 0; i < pieces.size(); ++i) {
            Piece& p = pieces[i];
            if (p.stage == Stage::Waiting) continue;
            JPH::RVec3 at;
            bodies().GetPositionAndRotation(p.body, at, p.turn);
            at = bodies().GetCenterOfMassPosition(p.body);
            p.at = JPH::Vec3(at);
            if (p.was.IsNaN() || p.at.IsNaN() || p.at.GetY() < kLost || p.at.LengthSq() > 900.0f) {
                leave(p);
                continue;
            }
            // Lit within a few frames, out over a third of a second: nothing blinks.
            p.heat += (p.hit - p.heat) * (1.0f - std::exp(-h / (p.hit > p.heat ? 0.030f : 0.34f)));
            if (p.heat < 1.0e-3f) p.heat = 0.0f;
            p.age += h * sound;
            if (p.stage == Stage::Playing && (p.age > 2.0f * m.life * p.span || static_cast<int>(i) >= count)) p.stage = Stage::Leaving;
            p.shown = std::clamp(p.shown + (p.stage == Stage::Leaving ? -h : h) / kGrow, 0.0f, 1.0f);
            if (p.stage == Stage::Leaving && p.shown <= 0.0f) leave(p);
        }
    }

    // Jolt's thread is ours (one job at a time), inside Update(): the bodies are only read.
    void touched(const JPH::Body& a, const JPH::Body& b, const JPH::ContactManifold& where, bool fresh) {
        const bool columnFirst = a.GetUserData() >= kColumnMark;
        const JPH::Body& piece = columnFirst ? b : a;
        const JPH::Body& other = columnFirst ? a : b;
        if (piece.GetUserData() >= pieces.size()) return;
        Piece& p = pieces[piece.GetUserData()];
        const JPH::RVec3 at = where.GetWorldSpaceContactPointOn1(0);
        const float speed = std::fabs((b.GetPointVelocity(at) - a.GetPointVelocity(at)).Dot(where.mWorldSpaceNormal));
        const float hit = fresh ? std::clamp((speed - 1.6f) / 8.5f, 0.0f, 1.0f) : 0.0f;
        if (other.GetUserData() >= kColumnMark) {
            const float awake = levels[other.GetUserData() - kColumnMark];
            p.hit = std::max({p.hit, awake * std::min(hit * 1.6f + 0.35f, 1.0f), 0.35f * hit});
        } else if (other.GetUserData() < pieces.size() && hit > 0.0f) {
            Piece& o = pieces[other.GetUserData()];
            p.hit = std::max(p.hit, 0.75f * hit);
            o.hit = std::max(o.hit, 0.75f * hit);
        }
    }
    void OnContactAdded(const JPH::Body& a, const JPH::Body& b, const JPH::ContactManifold& m, JPH::ContactSettings&) override { touched(a, b, m, true); }
    void OnContactPersisted(const JPH::Body& a, const JPH::Body& b, const JPH::ContactManifold& m, JPH::ContactSettings&) override { touched(a, b, m, false); }
};

SolidWorld::SolidWorld(int count) {
    readyJolt();
    impl_ = std::make_unique<Impl>(count);
}
SolidWorld::~SolidWorld() = default;

void SolidWorld::setCount(int count) { impl_->count = std::clamp(count, 1, kMostPieces); }

void SolidWorld::step(float dt, const Heights& heights, const Motion& motion) {
    if (!(dt > 0.0f) || !std::isfinite(dt)) return;
    for (size_t i = 0; i < heights.size(); ++i) impl_->levels[i] = std::isfinite(heights[i]) ? std::clamp(heights[i], 0.0f, 1.0f) : 0.0f;
    impl_->owed += static_cast<double>(dt);
    // A long stall is not caught up with: a tenth of a second at most.
    impl_->owed = std::min(impl_->owed, 6.5 * kTick);
    while (impl_->owed >= kTick - 1.0e-6) {
        impl_->tick(motion);
        impl_->owed = std::max(impl_->owed - kTick, 0.0);
    }
}

const std::vector<Placed>& SolidWorld::pieces() {
    Impl& w = *impl_;
    const auto along = static_cast<float>(w.owed / kTick);
    w.drawn.clear();
    for (const Piece& p : w.pieces) {
        if (p.stage == Stage::Waiting || p.shown <= 0.0f) continue;
        Placed d;
        const JPH::Vec3 at = (p.was + (p.at - p.was) * along) * kMetre;
        const JPH::Quat turn = p.turned.SLERP(p.turn, along).Normalized();
        d.pos = {at.GetX(), at.GetY(), at.GetZ()};
        d.size = p.size * kMetre * p.shown * p.shown * (3.0f - 2.0f * p.shown);
        d.turn = {turn.GetX(), turn.GetY(), turn.GetZ(), turn.GetW()};
        d.tone = p.tone;
        d.heat = p.heat;
        d.shade = p.shade;
        d.form = p.form;
        w.drawn.push_back(d);
    }
    std::stable_sort(w.drawn.begin(), w.drawn.end(), [](const Placed& a, const Placed& b) { return a.form < b.form; });
    return w.drawn;
}

const std::array<Placed, kColumns>& SolidWorld::columns() {
    Impl& w = *impl_;
    const auto along = static_cast<float>(w.owed / kTick);
    for (size_t i = 0; i < w.columns.size(); ++i) {
        const Column& c = w.columns[i];
        Placed& d = w.drawnColumns[i];
        d.pos = {c.x * kMetre, (c.rest + c.upBefore + (c.up - c.upBefore) * along) * kMetre, c.z * kMetre};
        d.size = 1.0f;
        d.tone = toneOf(i);
        d.heat = std::clamp((c.upBefore + (c.up - c.upBefore) * along) / (kStroke * c.gain), 0.0f, 1.0f);
        d.shade = 0.8f + 0.4f * hash01(static_cast<uint32_t>(i) + 300u);
    }
    return w.drawnColumns;
}

std::vector<Corner> SolidWorld::formMesh(Form form) { return meshOf(formHull(static_cast<int>(form)), 1.0f, JPH::Vec3::sZero()); }
std::vector<Corner> SolidWorld::columnMesh() { return meshOf(columnHull(), kMetre, JPH::Vec3(0.0f, -0.5f * kColumnTall, 0.0f)); }

int SolidWorld::awake() const {
    return static_cast<int>(std::count_if(impl_->pieces.begin(), impl_->pieces.end(), [this](const Piece& p) {
        return p.stage != Stage::Waiting && impl_->bodies().IsActive(p.body);
    }));
}

}  // namespace geode::viz::solids
