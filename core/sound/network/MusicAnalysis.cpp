// As in DefaultAnalysis.cpp, before the includes: GCC 15 loses track of which value a copied Setting's variant holds.
#if defined(__GNUC__) && !defined(__clang__)
#pragma GCC diagnostic ignored "-Wmaybe-uninitialized"
#endif

#include "sound/network/MusicAnalysis.hpp"

#include <cassert>

namespace geode::sound::net {

Document musicDocument() {
    return {
#include "sound/network/MusicNetwork.inc"
    };
}

std::shared_ptr<const Program> musicProgram() {
    static const std::shared_ptr<const Program> program = [] {
        Error error;
        auto compiled = compile(musicDocument(), error);
        assert(compiled != nullptr);
        return compiled;
    }();
    return program;
}

}  // namespace geode::sound::net
