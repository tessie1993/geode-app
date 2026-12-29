// Before the includes, since the code it is about is std's, instantiated for DefaultNetwork.inc: GCC 15 loses track of which
// value a copied Setting's variant holds, and calls a string that was never made unset.
#if defined(__GNUC__) && !defined(__clang__)
#pragma GCC diagnostic ignored "-Wmaybe-uninitialized"
#endif

#include "sound/network/DefaultAnalysis.hpp"

#include <array>
#include <cassert>

namespace geode::sound::net {

namespace {

static_assert(sizeof(ops::Sources) == Engine::kOutputs * sizeof(std::span<const float>), "wired() hands over every source");

// Configures `network` on the engine's buffers, each under the name the file knows it by.
const Network& wired(Network& network, const Format& format, const ops::Sources& s) {
    const std::array<Given, Engine::kOutputs> given{{
        {"flow", s.flow},
        {"tuning", s.tuning},
        {"slices", s.slices},
        {"punch", s.punch},
        {"power", s.power},
        {"attack", s.attack},
        {"meter", s.meter},
        {"rms", s.rms},
        {"left", s.left},
        {"right", s.right},
        {"mag", s.mag},
        {"tilted", s.tilted},
        {"longMag", s.longMag},
    }};
    Error error;
    [[maybe_unused]] const bool runs = network.configure(format, error, given);
    assert(runs);
    return network;
}

}  // namespace

Document defaultDocument() {
    return {
#include "sound/network/DefaultNetwork.inc"
    };
}

std::shared_ptr<const Program> defaultProgram() {
    static const std::shared_ptr<const Program> program = [] {
        Error error;
        auto compiled = compile(defaultDocument(), error);
        assert(compiled != nullptr);
        return compiled;
    }();
    return program;
}

DefaultAnalysis::DefaultAnalysis(const Format& format, const ops::Sources& sources)
    : network_(defaultProgram()),
      filler_(wired(network_, format, sources)),
      song_(network_.operatorAt<ops::Song>("song")),
      drums_(network_.operatorAt<ops::DrumHits>("drums")),
      spectrumPeak_(published("spectrumPeak")),
      silent_(published("silent")) {
    assert(song_ != nullptr && drums_ != nullptr);
}

std::span<const float> DefaultAnalysis::published(std::string_view name) const {
    // A network that could not be configured gives out nothing: 0, as before its first step.
    static constexpr std::array<float, 1> kNothing{};
    const int place = network_.find(name);
    assert(place >= 0);
    return place >= 0 ? network_.channel(place) : std::span<const float>(kNothing);
}

}  // namespace geode::sound::net
