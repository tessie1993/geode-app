// Compiles PFFFT (third_party/pffft, unmodified) into the sound module. It is a source of core/sound so that
// the CMake target and every host test's `core/sound/*.cpp` build it alike: g++ reads a .c on a C++ line as C++
// anyway, and the tests' -Werror is not the library's to meet. Its functions keep the C linkage pffft.h gives them.
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wparentheses"
#pragma GCC diagnostic ignored "-Wsign-compare"
#pragma GCC diagnostic ignored "-Wunused-variable"
#if defined(__clang__)
#pragma GCC diagnostic ignored "-Wvla-cxx-extension"
#else
#pragma GCC diagnostic ignored "-Wmaybe-uninitialized"
#endif
#include "../../third_party/pffft/pffft.c"
#pragma GCC diagnostic pop

// NEON on arm64-v8a, SSE on x86_64: a build that fell back to the scalar code stops here.
static_assert(SIMD_SZ == 4, "PFFFT is built without SIMD");
