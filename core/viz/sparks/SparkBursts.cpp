#include "viz/sparks/SparkBursts.hpp"

#include <Effekseer.h>

#include <algorithm>
#include <cmath>

namespace geode::viz::sparks {

namespace {

namespace ef = ::Effekseer;

constexpr int kMostSparks = 1200;
constexpr float kFramesPerSecond = 60.0f;   // Effekseer counts in frames of 1/60 s
constexpr float kLongestStep = 0.25f;
constexpr float kGoneAt = 0.42f;            // units before the eye where a spark flying at it has faded out
constexpr float kFadesFrom = 0.85f;
constexpr float kLongest = 0.22f;           // of the picture's short side: no spark is seen longer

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

    void Rendering(const NodeParameter& node, const InstanceParameter& spark, void*) override {
        if (corners.size() + 6 > static_cast<size_t>(kMostSparks) * 6) return;
        const bool streak = node.Billboard != ef::BillboardType::Fixed;
        const ef::SIMD::Mat43f& m = spark.SRTMatrix43;
        const Vec3 at = of(m.GetTranslation());
        const float away = -at[2];
        if (away <= kGoneAt) return;
        const float seen = std::min((away - kGoneAt) / (kFadesFrom - kGoneAt), 1.0f);
        Vec3 x{}, y{};
        float shine = 1.0f;
        if (streak) {
            // Lies along the way it flies and turns its flat side to the eye.
            const Vec3 size = of(m.GetScale());
            const Vec3 toEye = unit({-at[0], -at[1], -at[2]}, {0.0f, 0.0f, 1.0f});
            y = node.Billboard == ef::BillboardType::DirectionalBillboard ? unit(of(spark.Direction), {0.0f, 1.0f, 0.0f}) : Vec3{0.0f, 1.0f, 0.0f};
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
        const float fit = std::min(most / std::max({wide, tall, 1e-6f}), 1.0f);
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
            c.splinter = streak ? 0.0f : 1.0f;
            const ef::Color& tint = spark.Colors[i];
            const uint8_t rgb[3] = {tint.R, tint.G, tint.B};
            for (int k = 0; k < 3; ++k) c.colour[k] = static_cast<uint8_t>(static_cast<float>(rgb[k]) * shine);
            c.colour[3] = static_cast<uint8_t>(static_cast<float>(tint.A) * seen);
            return c;
        };
        // Lower left, lower right, upper left, upper right.
        const Corner c[4] = {corner(0), corner(1), corner(2), corner(3)};
        for (const int i : {0, 1, 2, 2, 1, 3}) corners.push_back(c[i]);
    }
};

}  // namespace

struct SparkBursts::Impl {
    ef::ManagerRef manager;
    ef::RefPtr<Gatherer> gatherer;
    ef::EffectRef effect;
};

SparkBursts::SparkBursts(const std::string& effect) : impl_(std::make_unique<Impl>()) {
    Impl& s = *impl_;
    s.manager = ef::Manager::Create(kMostSparks);
    s.gatherer = ef::MakeRefPtr<Gatherer>();
    s.manager->SetSpriteRenderer(s.gatherer);
    s.effect = ef::Effect::Create(s.manager, effect.data(), static_cast<int32_t>(effect.size()));
}

SparkBursts::~SparkBursts() = default;

bool SparkBursts::ready() const { return impl_->effect != nullptr; }

void SparkBursts::play(const Place& place, float size, uint32_t seed) {
    if (!ready()) return;
    Impl& s = *impl_;
    const ef::Handle h = s.manager->Play(s.effect, 0.0f, 0.0f, 0.0f);
    if (h < 0) return;
    s.manager->SetRandomSeed(h, static_cast<int32_t>(seed & 0x7fffffffu));
    // The effect's +Y is the way off the surface; which way round it stands is the seed's.
    const Vec3 up = place.normal;
    const Vec3 side = unit(cross(up, std::abs(up[1]) < 0.9f ? Vec3{0.0f, 1.0f, 0.0f} : Vec3{1.0f, 0.0f, 0.0f}), {1.0f, 0.0f, 0.0f});
    const Vec3 front = cross(side, up);
    const float a = 6.2831853f * chance(seed ^ 0x51u), ca = std::cos(a), sa = std::sin(a);
    ef::Matrix43 m;
    for (size_t i = 0; i < 3; ++i) {
        m.Value[0][i] = size * (ca * side[i] + sa * front[i]);
        m.Value[1][i] = size * up[i];
        m.Value[2][i] = size * (ca * front[i] - sa * side[i]);
        m.Value[3][i] = place.pos[i];
    }
    s.manager->SetMatrix(h, m);
    // The place's own colour at full light, a quarter of it white, as hot things are.
    const float top = std::max({place.colour[0], place.colour[1], place.colour[2], 0.02f});
    const auto tint = [&](float c) { return static_cast<uint8_t>(std::lround(255.0f * std::clamp(0.25f + 0.75f * c / top, 0.0f, 1.0f))); };
    s.manager->SetAllColor(h, ef::Color(tint(place.colour[0]), tint(place.colour[1]), tint(place.colour[2]), 255));
}

void SparkBursts::step(float dt) {
    if (!ready() || !(dt > 0.0f)) return;
    Impl& s = *impl_;
    s.manager->Update(std::min(dt, kLongestStep) * kFramesPerSecond);
    s.gatherer->corners.clear();
    ef::Manager::DrawParameter all;
    all.CameraFrontDirection = ef::Vector3D(0.0f, 0.0f, -1.0f);
    s.manager->Draw(all);
}

void SparkBursts::clear() {
    impl_->manager->StopAllEffects();
    impl_->manager->Update(1.0f);
    impl_->gatherer->corners.clear();
}

const std::vector<Corner>& SparkBursts::corners() const { return impl_->gatherer->corners; }

}  // namespace geode::viz::sparks
