#include "viz/sparks/SparkBursts.hpp"

#include <Effekseer.h>

#include <algorithm>
#include <cmath>

namespace geode::viz::sparks {

namespace {

namespace ef = ::Effekseer;

constexpr float kFramesPerSecond = 60.0f;   // Effekseer counts in frames of 1/60 s
constexpr float kLongestStep = 0.25f;
constexpr float kGoneAt = 0.42f;            // units before the eye where a spark flying at it has faded out
constexpr float kFadesFrom = 0.85f;
constexpr float kLongest = 0.22f;           // of the picture's short side: no spark is seen longer
constexpr float kCarriedFrom = 0.5f;        // seconds until the air carries a puff fully: first it goes its own way
constexpr float kEnding = 0.3f;             // seconds one that ends early takes to fade

// A puff in the air.
struct Flying {
    ef::Handle handle = -1;
    size_t stream = 0;
    float pace = 1.0f;       // its time against the effect's, for its life
    float fit = 1.0f;        // its size against what its speed made of it
    float fresh = 0.0f;      // how much of the first step it has been there for, in seconds; 0 after that
    float age = 0.0f;
    float patience = 0.0f;   // how much ending it bears
    float left = 1.0f;       // of its light, once it ends
    float light = 1.0f;
    bool ending = false;
    Vec3 carried{};
};

Vec3 cross(const Vec3& a, const Vec3& b) { return {a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]}; }
float dot(const Vec3& a, const Vec3& b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
Vec3 unit(const Vec3& v, const Vec3& otherwise) {
    const float l = std::sqrt(dot(v, v));
    return l > 1e-6f ? Vec3{v[0] / l, v[1] / l, v[2] / l} : otherwise;
}
Vec3 of(const ef::SIMD::Vec3f& v) { return {v.GetX(), v.GetY(), v.GetZ()}; }

// Every sprite Effekseer would draw, as two triangles. The eye is the origin.
class Gatherer : public ef::SpriteRenderer {
public:
    std::vector<Corner> corners;
    const Flying* of_ = nullptr;   // whose sparks are being drawn

    void Rendering(const NodeParameter& node, const InstanceParameter& spark, void*) override {
        if (of_ == nullptr || corners.size() + 6 > static_cast<size_t>(SparkBursts::kMostSparks) * 6) return;
        const Shape shape = shapeOf(node.Billboard);
        const ef::SIMD::Mat43f& m = spark.SRTMatrix43;
        Vec3 at = of(m.GetTranslation());
        for (size_t i = 0; i < 3; ++i) at[i] += of_->carried[i];
        const float away = -at[2];
        if (away <= kGoneAt) return;
        const float seen = std::min((away - kGoneAt) / (kFadesFrom - kGoneAt), 1.0f);
        Vec3 x{}, y{};
        float shine = 1.0f;
        if (shape != Shape::Splinter) {
            // Turns its flat side to the eye; a streak lies along the way it flies.
            const Vec3 size = of(m.GetScale());
            const Vec3 toEye = unit({-at[0], -at[1], -at[2]}, {0.0f, 0.0f, 1.0f});
            y = shape == Shape::Streak ? unit(of(spark.Direction), {0.0f, 1.0f, 0.0f}) : Vec3{0.0f, 1.0f, 0.0f};
            x = unit(cross(y, toEye), {1.0f, 0.0f, 0.0f});
            for (size_t i = 0; i < 3; ++i) {
                x[i] *= size[0];
                y[i] *= size[1];
            }
        } else {
            // The matrix has the turned, sized axes in its columns' first three rows: a point is x * X + y * Y + at.
            x = {m.X.GetX(), m.Y.GetX(), m.Z.GetX()};
            y = {m.X.GetY(), m.Y.GetY(), m.Z.GetY()};
            // A flat piece glints when it faces the light over the eye's shoulder.
            const Vec3 face = unit(cross(x, y), {0.0f, 0.0f, 1.0f});
            const float g = std::abs(dot(face, {-0.35f, 0.50f, 0.79f}));
            shine = 0.22f + 0.78f * std::pow(g, 6.0f);
        }
        const ef::SIMD::Vec2f &low = spark.Positions[0], &high = spark.Positions[3];
        const float wide = std::abs(high.GetX() - low.GetX()) * std::sqrt(dot(x, x)), tall = std::abs(high.GetY() - low.GetY()) * std::sqrt(dot(y, y));
        const float most = kLongest * 2.0f * away / kLens;
        const float fit = std::min(most / std::max({wide, tall, 1e-6f}), of_->fit);
        // What floats comes and goes softly; what is thrown is there at once.
        const float lived = spark.ParticleTimes[0];
        const float soft = shape == Shape::Mote || shape == Shape::Bubble ? std::clamp(std::min(lived * 8.0f, (1.0f - lived) * 3.0f), 0.0f, 1.0f) : 1.0f;
        for (size_t i = 0; i < 3; ++i) {
            x[i] *= fit;
            y[i] *= fit;
        }
        const auto corner = [&](int i) {
            const float a = spark.Positions[i].GetX(), b = spark.Positions[i].GetY();
            Corner c{};
            for (size_t k = 0; k < 3; ++k) c.pos[k] = at[k] + a * x[k] + b * y[k];
            c.across = (i & 1) ? 1.0f : -1.0f;
            c.along = (i & 2) ? 1.0f : -1.0f;
            c.shape = static_cast<float>(shape);
            const ef::Color& tint = spark.Colors[i];
            const uint8_t rgb[3] = {tint.R, tint.G, tint.B};
            for (int k = 0; k < 3; ++k) c.colour[k] = static_cast<uint8_t>(static_cast<float>(rgb[k]) * shine);
            c.colour[3] = static_cast<uint8_t>(static_cast<float>(tint.A) * seen * soft * of_->light);
            return c;
        };
        // Lower left, lower right, upper left, upper right.
        const Corner c[4] = {corner(0), corner(1), corner(2), corner(3)};
        for (const int i : {0, 1, 2, 2, 1, 3}) corners.push_back(c[i]);
    }

private:
    static Shape shapeOf(ef::BillboardType turns) {
        switch (turns) {
            case ef::BillboardType::Fixed: return Shape::Splinter;
            case ef::BillboardType::Billboard: return Shape::Mote;
            case ef::BillboardType::RotatedBillboard: return Shape::Bubble;
            default: return Shape::Streak;
        }
    }
};

}  // namespace

struct SparkBursts::Impl {
    ef::ManagerRef manager;
    ef::RefPtr<Gatherer> gatherer;
    std::vector<ef::EffectRef> effects;
    std::vector<Flying> flying;
};

SparkBursts::SparkBursts(const std::vector<std::string>& effects) : impl_(std::make_unique<Impl>()) {
    Impl& s = *impl_;
    s.manager = ef::Manager::Create(kMostSparks);
    s.gatherer = ef::MakeRefPtr<Gatherer>();
    s.manager->SetSpriteRenderer(s.gatherer);
    for (const std::string& bytes : effects) s.effects.push_back(ef::Effect::Create(s.manager, bytes.data(), static_cast<int32_t>(bytes.size())));
}

SparkBursts::~SparkBursts() = default;

bool SparkBursts::ready() const {
    return std::ranges::any_of(impl_->effects, [](const ef::EffectRef& e) { return e != nullptr; });
}

void SparkBursts::play(const Puff& puff) {
    Impl& s = *impl_;
    if (puff.stream >= s.effects.size() || s.effects[puff.stream] == nullptr) return;
    const ef::Handle h = s.manager->Play(s.effects[puff.stream], 0.0f, 0.0f, 0.0f);
    if (h < 0) return;
    s.manager->SetRandomSeed(h, static_cast<int32_t>(puff.seed & 0x7fffffffu));
    // Its time runs at 1 / life, so to fly at `speed` its ways are speed * life as long. That scales the sparks too, which
    // the gatherer takes back.
    Flying f;
    f.handle = h;
    f.stream = puff.stream;
    f.pace = 1.0f / std::max(puff.life, 0.05f);
    const float reach = std::max(puff.speed * puff.life, 0.01f);
    f.fit = puff.size / reach;
    f.fresh = std::max(puff.ago, 1e-5f);
    f.patience = -std::log(std::max(chance(puff.seed ^ 0x9du), 1e-6f));
    // The effect's +Y is the way it sets out; which way round it stands is the seed's.
    const Vec3 up = unit(puff.way, puff.place.normal);
    const Vec3 side = unit(cross(up, std::abs(up[1]) < 0.9f ? Vec3{0.0f, 1.0f, 0.0f} : Vec3{1.0f, 0.0f, 0.0f}), {1.0f, 0.0f, 0.0f});
    const Vec3 front = cross(side, up);
    const float a = 6.2831853f * chance(puff.seed ^ 0x51u), ca = std::cos(a), sa = std::sin(a);
    ef::Matrix43 m;
    for (size_t i = 0; i < 3; ++i) {
        m.Value[0][i] = reach * (ca * side[i] + sa * front[i]);
        m.Value[1][i] = reach * up[i];
        m.Value[2][i] = reach * (ca * front[i] - sa * side[i]);
        m.Value[3][i] = puff.place.pos[i];
    }
    s.manager->SetMatrix(h, m);
    // The place's own colour at full light, and as much of it white as is asked: hot things are paler.
    const Vec3& colour = puff.place.colour;
    const float top = std::max({colour[0], colour[1], colour[2], 0.02f});
    const auto tint = [&](float c) { return static_cast<uint8_t>(std::lround(255.0f * std::clamp(puff.white + (1.0f - puff.white) * c / top, 0.0f, 1.0f))); };
    s.manager->SetAllColor(h, ef::Color(tint(colour[0]), tint(colour[1]), tint(colour[2]), 255));
    s.flying.push_back(f);
}

void SparkBursts::step(float dt, std::span<const Air> airs) {
    if (!ready() || !(dt > 0.0f)) return;
    Impl& s = *impl_;
    dt = std::min(dt, kLongestStep);
    for (Flying& f : s.flying) {
        const Air air = f.stream < airs.size() ? airs[f.stream] : Air{};
        const float own = f.fresh > 0.0f ? std::min(f.fresh, dt) : dt;
        f.fresh = 0.0f;
        s.manager->SetSpeed(f.handle, f.pace * air.flow * own / dt);
        f.age += own;
        const float grip = std::min(f.age / kCarriedFrom, 1.0f) * own;
        f.carried[0] += air.wind * grip;
        f.carried[1] += air.lift * grip;
        // Each bears its own share, so a rate thins them out alike at any frame rate.
        f.patience -= air.end * own;
        f.ending = f.ending || f.patience <= 0.0f;
        if (f.ending) f.left = std::max(f.left - own / kEnding, 0.0f);
        // Halved, for its byte; spark_frag.glsl doubles it.
        f.light = f.left * 0.5f * std::clamp(air.light, 0.0f, 2.0f);
        if (f.left <= 0.0f) s.manager->StopEffect(f.handle);
    }
    s.manager->Update(dt * kFramesPerSecond);
    std::erase_if(s.flying, [&](const Flying& f) { return f.left <= 0.0f || !s.manager->Exists(f.handle); });
    s.gatherer->corners.clear();
    ef::Manager::DrawParameter all;
    all.CameraFrontDirection = ef::Vector3D(0.0f, 0.0f, -1.0f);
    for (const Flying& f : s.flying) {
        s.gatherer->of_ = &f;
        s.manager->DrawHandle(f.handle, all);
    }
    s.gatherer->of_ = nullptr;
}

void SparkBursts::clear() {
    impl_->manager->StopAllEffects();
    impl_->manager->Update(1.0f);
    impl_->flying.clear();
    impl_->gatherer->corners.clear();
}

const std::vector<Corner>& SparkBursts::corners() const { return impl_->gatherer->corners; }

}  // namespace geode::viz::sparks
