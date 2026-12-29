// Randomize everything (core/viz/panel/RandomizeAll) behind the C ABI: the two-circle gesture's style and look.
#include <algorithm>
#include <cstring>
#include <set>
#include <sstream>
#include <string>
#include <vector>

#include "api/geode_api.h"
#include "viz/panel/RandomizeAll.hpp"

namespace randomize_all = geode::viz::randomize_all;

namespace {

// One entry per line, empty lines kept, so a list's indices are the shell's.
std::vector<std::string> lines(const char* text) {
    std::vector<std::string> out;
    if (text) {
        std::istringstream in(text);
        for (std::string line; std::getline(in, line);) out.push_back(line);
    }
    return out;
}

std::set<std::string> lineSet(const char* text) {
    const auto all = lines(text);
    return {all.begin(), all.end()};
}

}  // namespace

extern "C" {

int geode_randomize_all_pick(uint64_t seed, const char* current_style, const char* locked_styles, const char* look_styles,
                             char* style_out, int style_capacity, int* look_out) try {
    const randomize_all::Pick picked =
        randomize_all::pick(seed, current_style ? current_style : "", lineSet(locked_styles), lines(look_styles));
    if (style_out && style_capacity > 0) {
        const size_t n = std::min(picked.style.size(), static_cast<size_t>(style_capacity - 1));
        std::memcpy(style_out, picked.style.data(), n);
        style_out[n] = '\0';
    }
    if (look_out) *look_out = picked.look;
    return picked.style.empty() ? 0 : 1;
} catch (...) {
    return 0;
}

}
