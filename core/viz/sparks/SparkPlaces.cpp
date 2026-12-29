#include "viz/sparks/SparkPlaces.hpp"

#include <algorithm>
#include <cmath>

namespace geode::viz::sparks {

namespace {

constexpr int kShortCells = 24;
constexpr int kLongCells = 48;
constexpr float kEase = 0.6f;         // seconds the usual distance takes to follow
constexpr float kGone = 0.985f;       // of the coded distance: from here on there is no surface

}  // namespace

float chance(uint32_t seed) {
    seed = (seed ^ (seed >> 15)) * 2654435769u;
    seed = (seed ^ (seed >> 13)) * 1540483477u;
    seed ^= seed >> 15;
    return static_cast<float>(seed >> 8) / 16777216.0f;
}

Frame Frame::of(int width, int height) {
    const float w = static_cast<float>(std::max(width, 1)), h = static_cast<float>(std::max(height, 1));
    const float side = std::min(w, h);
    return {w / side, h / side};
}

ProbeSize ProbeSize::of(int width, int height) {
    const Frame f = Frame::of(width, height);
    const auto cells = [](float half) { return std::min(static_cast<int>(std::lround(half * kShortCells)), kLongCells); };
    return {cells(f.halfWidth), cells(f.halfHeight)};
}

void Places::read(const uint8_t* rgba, ProbeSize size, const Frame& frame, float dt) {
    places_.clear();
    total_ = 0.0f;
    const size_t cells = static_cast<size_t>(size.columns) * static_cast<size_t>(size.rows);
    std::vector<float> distances;
    distances.reserve(cells);
    for (size_t i = 0; i < cells; ++i) {
        const uint8_t* c = rgba + 4 * i;
        const uint8_t* s = rgba + 4 * (cells + i);
        // lib_depth's distance on a log scale in two bytes, then the slope's x and y.
        const float coded = (static_cast<float>(s[0]) * 256.0f + static_cast<float>(s[1])) / 65535.0f;
        if (coded >= kGone || coded <= 0.0f) continue;
        const float z = kNear * std::pow(kFar / kNear, coded);
        const float x = 2.0f * (static_cast<float>(i % static_cast<size_t>(size.columns)) + 0.5f) / static_cast<float>(size.columns) - 1.0f;
        const float y = 2.0f * (static_cast<float>(i / static_cast<size_t>(size.columns)) + 0.5f) / static_cast<float>(size.rows) - 1.0f;
        Place p;
        p.pos = {x * frame.halfWidth * z / kLens, y * frame.halfHeight * z / kLens, -z};
        const float nx = static_cast<float>(s[2]) / 127.5f - 1.0f, ny = static_cast<float>(s[3]) / 127.5f - 1.0f;
        const float nz = std::sqrt(std::max(1.0f - nx * nx - ny * ny, 0.0f));
        const float length = std::max(std::sqrt(nx * nx + ny * ny + nz * nz), 1e-3f);
        p.across = x;
        p.up = y;
        p.normal = {nx / length, ny / length, nz / length};
        p.colour = {static_cast<float>(c[0]) / 255.0f, static_cast<float>(c[1]) / 255.0f, static_cast<float>(c[2]) / 255.0f};
        const float light = std::max({p.colour[0], p.colour[1], p.colour[2]});
        // Away from the rim: half of a burst there would never be seen.
        const float rim = std::clamp((1.0f - std::max(std::abs(x), std::abs(y))) * 5.0f, 0.0f, 1.0f);
        p.weight = (0.05f + light * light) * (0.25f + 0.75f * p.normal[2]) * rim;
        distances.push_back(z);
        places_.push_back(p);
    }
    if (places_.empty()) return;
    const auto middle = distances.begin() + static_cast<std::ptrdiff_t>(distances.size() / 2);
    std::nth_element(distances.begin(), middle, distances.end());
    distance_ = distance_ > 0.0f ? distance_ * std::pow(*middle / distance_, 1.0f - std::exp(-std::max(dt, 0.0f) / kEase)) : *middle;
    for (Place& p : places_) {
        for (float& v : p.pos) v /= distance_;
        // A face right before the eye or far behind the scene is no place for sparks of the scene's size.
        if (-p.pos[2] < 0.25f || -p.pos[2] > 3.0f) p.weight = 0.0f;
        total_ += p.weight;
    }
}

const Place* Places::pick(uint32_t seed, const Around& around) const {
    if (!(total_ > 0.0f)) return nullptr;
    const auto farOff = [&](const Place& p) {
        const float x = p.across - around.across, y = p.up - around.up;
        return x * x + y * y;
    };
    // Counted from the closest one, so a spot with nothing on it still has a neighbour.
    float closest = 1e9f;
    for (const Place& p : places_) {
        if (p.weight > 0.0f) closest = std::min(closest, farOff(p));
    }
    const float narrow = 0.5f / std::max(around.spread * around.spread, 1e-4f);
    const auto weigh = [&](const Place& p) {
        if (!(p.weight > 0.0f)) return 0.0f;
        // One unit away is the middle of the scene; half as far or twice as far is all the way near or far.
        const float depth = std::clamp(-std::log2(std::max(-p.pos[2], 1e-3f)), -1.0f, 1.0f);
        return p.weight * std::exp(-(farOff(p) - closest) * narrow + 2.5f * around.near * depth);
    };
    float total = 0.0f;
    for (const Place& p : places_) total += weigh(p);
    float left = chance(seed) * total;
    const Place* last = nullptr;
    for (const Place& p : places_) {
        const float w = weigh(p);
        // Rounding may leave a crumb of `left` at the end: that is no reason to go to the far corner.
        if (w <= total * 1e-6f) continue;
        last = &p;
        left -= w;
        if (left <= 0.0f) break;
    }
    return last;
}

}  // namespace geode::viz::sparks
