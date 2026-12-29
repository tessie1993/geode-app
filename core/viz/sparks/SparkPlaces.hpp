#pragma once
#include <array>
#include <cstdint>
#include <vector>

namespace geode::viz::sparks {

using Vec3 = std::array<float, 3>;

// The space sparks fly in: the eye at the origin, x right, y up, looking down -z. How a style makes its own rays does
// not matter: a point is where the picture shows it, at the distance the style handed over (lib_depth.glsl), seen
// through one plain lens. Lengths are in units of the scene's usual distance (Places::distance), so a burst is as
// large and falls as fast in a style that is 2 across as in one that is 40.
constexpr float kNear = 0.1f;    // lib_depth.glsl's DEPTH_NEAR and DEPTH_FAR
constexpr float kFar = 100.0f;
constexpr float kLens = 1.5f;    // 1 / tan(half the short side's angle)

// How the picture lies in the lens: half its width and height, the short side being 1.
struct Frame {
    float halfWidth = 1.0f;
    float halfHeight = 1.0f;
    static Frame of(int width, int height);
};

// One place on a surface in the picture that sparks can come off.
struct Place {
    Vec3 pos{};      // in units
    Vec3 normal{};   // off the surface, toward the eye
    Vec3 colour{};   // the picture's colour there, 0..1
    float across = 0.0f;   // where in the picture, -1..1 each way
    float up = 0.0f;
    float weight = 0.0f;
};

// Which places are wanted: around one spot of the picture, and the far ones (-1) or the near ones (1).
struct Around {
    float across = 0.0f;
    float up = 0.0f;
    float near = 0.0f;
    float spread = 4.0f;   // how far around, in the same measure; 4 is everywhere
};

// The small copy of the picture the probe reads back (spark_probe_frag.glsl): `columns` x `rows` cells of colour, then
// as many of distance and slope.
struct ProbeSize {
    int columns = 0;
    int rows = 0;
    size_t bytes() const { return static_cast<size_t>(columns) * static_cast<size_t>(rows) * 8; }
    bool operator==(const ProbeSize&) const = default;
    static ProbeSize of(int width, int height);
};

// The surfaces in the picture as sparks see them. Pure: no GL.
class Places {
public:
    void reset() { *this = Places(); }
    // Takes in one probe; dt is the time since the last. Bytes as glReadPixels gives them, bottom row first.
    void read(const uint8_t* rgba, ProbeSize size, const Frame& frame, float dt);
    // The scene's usual distance, eased, so a cut or a dive does not make the sparks in the air jump.
    float distance() const { return distance_; }
    bool any() const { return total_ > 0.0f; }
    // A place for `seed`, the same for the same probe: bright faces toward the eye come first, and those around the spot.
    // With no surface there it is the one closest to it. Null when there is none at all.
    const Place* pick(uint32_t seed, const Around& around = {}) const;
    const std::vector<Place>& all() const { return places_; }

private:
    std::vector<Place> places_;
    float total_ = 0.0f;
    float distance_ = 0.0f;
};

// An evenly spread 0..1 for a seed.
float chance(uint32_t seed);

}  // namespace geode::viz::sparks
