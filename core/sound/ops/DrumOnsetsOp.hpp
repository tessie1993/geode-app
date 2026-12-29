#pragma once
#include <algorithm>

#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/DrumOnsets.hpp"
#include "sound/ops/Ports.hpp"

namespace geode::sound::ops {

// DrumOnsets as an operator: kick, snare and hat from the short spectrum, in DrumOnsets::Lane's order.
//
//   port         width       meaning
//   in  mag      n/2 + 1     the untilted short spectrum, a full-scale sine reading 1. Read in silence too
//   in  flow     flow::      kSilent and kNewSong are read. A hit does not ask kAllowed: that is the reader's to do
//   out hits     3           0, or on a hit's hop 0.1..1, higher for a harder one
//   out flux     3           how far each lane's flux stands above its recent median, 0 or more
//   out since    3           seconds since the lane's last hit, up to DrumOnsets::kLongAgo
//
// A new song: only the running level starts over (DrumOnsets::newSong). A quieter song would else go unheard for its
// first seconds, while forgetting the last spectra too would make a hit in every lane of a song that runs straight on.
class DrumOnsetsOp final : public Operator {
public:
    enum Input { kMag, kFlow, kInputs };
    enum Output { kHits, kFlux, kSince, kOutputs };

    bool configure(const Format& format, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs) return false;
        if (!spectrumFits(format, in[kMag]) || !widthsAre(in, {in[kMag], flow::kWidth})) return false;
        drums_.configure(spectrumOf(format, in[kMag]));
        std::fill(out.begin(), out.end(), static_cast<int>(DrumOnsets::kLanes));
        return true;
    }

    void reset() override { drums_.reset(); }
    // For a boundary between two hops; on one, flow::kNewSong says it.
    void newSong() { drums_.newSong(); }

    void step(const Hop&, In in, Out outs) override {
        if (on(in[kFlow][flow::kNewSong])) newSong();
        DrumOnsets::Out now;
        drums_.step(in[kMag].data(), on(in[kFlow][flow::kSilent]), now);
        std::copy(now.hit.begin(), now.hit.end(), outs[kHits].begin());
        std::copy(now.flux.begin(), now.flux.end(), outs[kFlux].begin());
        std::copy(now.secondsSince.begin(), now.secondsSince.end(), outs[kSince].begin());
    }

private:
    DrumOnsets drums_;
};

inline constexpr net::OperatorType kDrumOnsetsType{"drumOnsets", 2, 2, "mag|flow", "hits|flux|since", {}, net::make<DrumOnsetsOp>};

}  // namespace geode::sound::ops
