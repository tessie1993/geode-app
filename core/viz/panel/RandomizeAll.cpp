#include "viz/panel/RandomizeAll.hpp"

#include "viz/styles/catalogue/Catalogue.hpp"

namespace geode::viz::randomize_all {
namespace {

// splitmix64: one stream per seed, the same on every device and in the tests.
uint64_t mix(uint64_t x) {
    x += 0x9E3779B97F4A7C15ull;
    x = (x ^ (x >> 30)) * 0xBF58476D1CE4E5B9ull;
    x = (x ^ (x >> 27)) * 0x94D049BB133111EBull;
    return x ^ (x >> 31);
}

constexpr uint64_t kPickStream = 0x5348554646ull;  // "SHUFF"

int below(uint64_t& state, int n) {
    state = mix(state);
    return n <= 1 ? 0 : static_cast<int>(state % static_cast<uint64_t>(n));
}

}  // namespace

Pick pick(uint64_t seed, const std::string& current, const std::set<std::string>& lockedStyles,
          const std::vector<std::string>& lookStyles) {
    std::vector<std::string> open;
    for (const auto& id : catalogue::allIds()) {
        if (lockedStyles.count(id)) continue;
        open.push_back(id);
    }
    Pick out;
    if (open.empty()) return out;
    // A roll that lands on the style already on screen reads as nothing happened.
    std::vector<std::string> fresh;
    for (const auto& id : open) {
        if (id != current) fresh.push_back(id);
    }
    const auto& from = fresh.empty() ? open : fresh;
    uint64_t state = seed ^ kPickStream;
    out.style = from[static_cast<size_t>(below(state, static_cast<int>(from.size())))];

    std::vector<int> fits;
    for (int i = 0; i < static_cast<int>(lookStyles.size()); ++i) {
        if (lookStyles[static_cast<size_t>(i)] == out.style) fits.push_back(i);
    }
    if (!fits.empty()) out.look = fits[static_cast<size_t>(below(state, static_cast<int>(fits.size())))];
    return out;
}

}  // namespace geode::viz::randomize_all
