#pragma once
#include <memory>
#include <vector>

struct PFFFT_Setup;

namespace geode::sound {

// One power-of-two FFT size, 32 or more, on PFFFT (third_party/pffft: NEON on arm64, SSE on x86_64), its
// setup built once and read-only after that. The live path and the export path run this same code on the
// same samples, which is what keeps them in agreement. The buffers are its own: one Fft per thread.
class Fft {
public:
    explicit Fft(int size);
    int size() const { return n_; }
    // |X[k]| for k = 0..size/2 of a real signal; `out` holds size/2 + 1 floats. Unnormalised. Allocates
    // nothing, and takes any pointers: the samples are copied into an aligned buffer first.
    void magnitudes(const float* real, float* out);
    // The bins themselves, unnormalised: re, im of each in turn; 0 and size/2 are real and share the first pair. The
    // buffer is this object's own, and holds until its next transform.
    const float* transform(const float* real);
    const float* bins() const { return reinterpret_cast<const float*>(bins_.data()); }

private:
    // PFFFT loads and stores whole 16-byte vectors, which std::vector<float> need not be aligned for.
    struct alignas(16) Lane {
        float v[4];
    };

    int n_;
    std::shared_ptr<const PFFFT_Setup> setup_;
    std::vector<Lane> in_;
    std::vector<Lane> bins_;
    std::vector<Lane> work_;
};

}  // namespace geode::sound
