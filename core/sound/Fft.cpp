#include "sound/Fft.hpp"

#include <bit>
#include <cmath>
#include <cstdlib>
#include <cstring>

// Reached by its path from this file, so the host tests' plain `-Icore` builds find it too.
#include "../../third_party/pffft/pffft.h"

namespace geode::sound {

Fft::Fft(int size) : n_(size) {
    // PFFFT takes a real signal in multiples of 32, and only asserts it, which a release build drops. The
    // engine's frame sizes are powers of two.
    if (size < 32 || !std::has_single_bit(static_cast<unsigned>(size))) std::abort();
    setup_ = std::shared_ptr<const PFFFT_Setup>(pffft_new_setup(size, PFFFT_REAL), pffft_destroy_setup);
    if (!setup_) std::abort();
    const size_t lanes = static_cast<size_t>(size / 4);
    in_.resize(lanes);
    bins_.resize(lanes);
    work_.resize(lanes);
}

const float* Fft::transform(const float* real) {
    std::memcpy(in_.data(), real, static_cast<size_t>(n_) * sizeof(float));
    pffft_transform_ordered(setup_.get(), reinterpret_cast<const float*>(in_.data()), reinterpret_cast<float*>(bins_.data()),
                            reinterpret_cast<float*>(work_.data()), PFFFT_FORWARD);
    return bins();
}

void Fft::magnitudes(const float* real, float* out) {
    const float* bins = transform(real);
    out[0] = std::fabs(bins[0]);
    for (int k = 1; k < n_ / 2; k++) out[k] = std::sqrt(bins[2 * k] * bins[2 * k] + bins[2 * k + 1] * bins[2 * k + 1]);
    out[n_ / 2] = std::fabs(bins[1]);
}

}  // namespace geode::sound
