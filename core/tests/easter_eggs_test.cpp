// Host-side checks for the hidden Visuals gesture: shake to screenshot's detector (core/viz/input/Shake, through
// its C ABI). Built and run by CI
// (.github/workflows/native-host-tests.yml, "Easter egg host tests") with the system compiler; no GL, no device.
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <string>

#include "api/geode_api.h"
#include "viz/input/Shake.hpp"

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

constexpr double kPi = 3.14159265358979323846;
constexpr double kDt = 0.02;  // SENSOR_DELAY_GAME
constexpr float kG = 9.81f;

// Deterministic noise in -1..1.
struct Lcg {
    uint64_t s;
    double next() {
        s = s * 6364136223846793005ull + 1442695040888963407ull;
        return static_cast<double>(s >> 11) / static_cast<double>(1ull << 53) * 2.0 - 1.0;
    }
};

// Feeds `seconds` of motion at 50 Hz from t0 and counts the shakes. motion(t) adds to a phone held upright.
template <typename F>
int shakes(geode_shake* s, double t0, double seconds, F motion) {
    int fired = 0;
    for (double t = t0; t < t0 + seconds; t += kDt) {
        float x = 0.0f, y = kG, z = 0.0f;
        motion(t, x, y, z);
        fired += geode_shake_sample(s, static_cast<int64_t>(t * 1e9), x, y, z);
    }
    return fired;
}

void shakeTests() {
    geode_shake* s = geode_shake_create();
    Lcg noise{7};
    const auto still = [&](double, float& x, float& y, float& z) {
        x += 0.3f * static_cast<float>(noise.next());
        y += 0.3f * static_cast<float>(noise.next());
        z += 0.3f * static_cast<float>(noise.next());
    };
    check(shakes(s, 0.0, 5.0, still) == 0, "a phone held still never shakes");

    geode_shake_reset(s);
    // Walking: ~2 Hz steps, about half a g up and down, a little sway.
    const auto walk = [&](double t, float& x, float& y, float&) {
        y += 5.0f * static_cast<float>(std::sin(2.0 * kPi * 2.0 * t));
        x += 2.0f * static_cast<float>(std::sin(2.0 * kPi * 1.0 * t));
    };
    check(shakes(s, 10.0, 10.0, walk) == 0, "walking never shakes");

    geode_shake_reset(s);
    // Running: ~3 Hz, a g each way.
    const auto run = [&](double t, float&, float& y, float&) { y += 10.0f * static_cast<float>(std::sin(2.0 * kPi * 3.0 * t)); };
    check(shakes(s, 30.0, 10.0, run) == 0, "running under the threshold never shakes");

    geode_shake_reset(s);
    // Set down: turned flat over 0.4 s, then a thud ringing at the sample rate, then flat and still.
    const auto setDown = [&](double t, float& x, float& y, float& z) {
        const double u = std::fmin(std::fmax((t - 51.0) / 0.4, 0.0), 1.0);
        y = kG * static_cast<float>(std::cos(u * kPi / 2.0));
        z = kG * static_cast<float>(std::sin(u * kPi / 2.0));
        x = 0.0f;
        const double since = t - 51.42;
        if (since >= 0.0 && since < 0.12) z += static_cast<float>(30.0 * std::exp(-since / 0.04) * (static_cast<int>(since / kDt) % 2 ? -1 : 1));
    };
    check(shakes(s, 50.0, 3.0, setDown) == 0, "setting the phone down never shakes");

    geode_shake_reset(s);
    // Turned over fast, twice, as when picked up and looked at.
    const auto flip = [&](double t, float& x, float& y, float& z) {
        const double a = kPi * std::fmin(std::fmax((t - 61.0) / 0.3, 0.0), 1.0) - kPi * std::fmin(std::fmax((t - 62.0) / 0.3, 0.0), 1.0);
        y = kG * static_cast<float>(std::cos(a));
        z = kG * static_cast<float>(std::sin(a));
        x = 0.0f;
    };
    check(shakes(s, 60.0, 4.0, flip) == 0, "turning the phone over never shakes");

    geode_shake_reset(s);
    // A deliberate shake: 5 Hz side to side, 2 g, for one second.
    const auto shake = [&](double t, float& x, float&, float&) {
        if (t >= 71.0 && t < 72.0) x += 20.0f * static_cast<float>(std::sin(2.0 * kPi * 5.0 * (t - 71.0)));
    };
    check(shakes(s, 70.0, 4.0, shake) == 1, "a one second shake saves one picture");

    geode_shake_reset(s);
    // Shaken on for three seconds: still one picture.
    const auto longShake = [&](double t, float& x, float&, float&) {
        if (t >= 81.0 && t < 84.0) x += 20.0f * static_cast<float>(std::sin(2.0 * kPi * 4.0 * (t - 81.0)));
    };
    check(shakes(s, 80.0, 5.0, longShake) == 1, "a long shake saves one picture");

    geode_shake_reset(s);
    // Two shakes with a calm second and a half between them: two pictures.
    const auto twice = [&](double t, float& x, float&, float&) {
        if ((t >= 91.0 && t < 92.0) || (t >= 94.0 && t < 95.0)) x += 20.0f * static_cast<float>(std::sin(2.0 * kPi * 5.0 * t));
    };
    check(shakes(s, 90.0, 6.0, twice) == 2, "two shakes apart save two pictures");

    geode_shake_reset(s);
    // A small shake (half the threshold) never counts.
    const auto gentle = [&](double t, float& x, float&, float&) {
        if (t >= 101.0 && t < 103.0) x += 7.0f * static_cast<float>(std::sin(2.0 * kPi * 5.0 * t));
    };
    check(shakes(s, 100.0, 4.0, gentle) == 0, "a gentle shake never counts");

    check(geode_shake_sample(nullptr, 0, 0, 0, 0) == 0, "a null handle is a no");
    geode_shake_destroy(s);
}

}  // namespace

int main() {
    shakeTests();
    if (failures == 0) std::printf("easter_eggs_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
