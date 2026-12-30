#include "sound/Detailer.hpp"

#include <algorithm>
#include <cassert>

#include "sound/network/MusicAnalysis.hpp"

namespace geode::sound {

using namespace ops;

Detailer::Detailer(AnalysisSettings settings, int keptHops)
    : n_(settings.checked().fftSize),
      hopSamples_(static_cast<float>(settings.checked().hopSamples())),
      keeps_(keptHops > 0),
      ring_(std::max(keptHops, 1)),
      mag_(static_cast<size_t>(n_ / 2 + 1)),
      fine_(static_cast<size_t>(n_ + 1)),
      music_(net::musicProgram()) {
    configure(48000);
}

void Detailer::configure(int sampleRateHz) {
    format_ = {static_cast<float>(sampleRateHz), static_cast<int>(hopSamples_)};
    const int half = n_ / 2 + 1;
    std::array<int, 3> out{};
    [[maybe_unused]] bool fits = points_.configure(format_, {}, std::array{half, half, n_ + 1, 1, int{flow::kWidth}}, out);
    fits = pan_.configure(format_, {}, std::array{n_, n_, n_, n_, int{flow::kWidth}}, std::span(out).first(1)) && fits;
    assert(fits);
    if (!music_.ready() || music_.format().rate != format_.rate) {
        net::Error error;
        const std::array<net::Given, 3> given{{{"longMag", fine_}, {"mag", mag_}, {"flow", flow_}}};
        fits = music_.configure(format_, error, given) && music_.published().size() == static_cast<size_t>(kMusicValues);
        assert(fits);
    }
    music_.reset();
    splitFrom(true);
}

void Detailer::splitFrom(bool start) {
    std::array<int, Split::kOutputs> out{};
    const float setting[] = {start ? 1.0f : 0.0f};
    split_.configure(format_, setting, std::array{n_ / 2 + 1, int{flow::kWidth}}, out);
}

void Detailer::need(uint32_t needs, bool fromStart) {
    if ((needs & ~needs_ & kDetailSplit) != 0) splitFrom(fromStart);
    if ((needs & ~needs_ & kDetailMusic) != 0) music_.reset();
    needs_ = needs;
}

void Detailer::clear() {
    splitFrom(true);
    music_.reset();
}

void Detailer::hearMusic(const Hop& in, const net::Hop& hop) {
    std::copy_n(in.mag, mag_.size(), mag_.begin());
    std::copy_n(in.fine, fine_.size(), fine_.begin());
    flow_[flow::kSilent] = in.silent ? 1.0f : 0.0f;
    flow_[flow::kNewSong] = in.newSong ? 1.0f : 0.0f;
    music_.step(hop, {});
    // Short only of a network that could not run at this rate: it gives out nothing, and reads as silence.
    out_.music.fill(0.0f);
    const std::span<const float> heard = music_.published();
    std::copy_n(heard.begin(), std::min(heard.size(), out_.music.size()), out_.music.begin());
}

void Detailer::hop(const Hop& in) {
    const auto n = static_cast<size_t>(n_);
    const std::span<const float> mag(in.mag, n / 2 + 1), tilted(in.tilted, n / 2 + 1), fine(in.fine, n + 1), peak(&in.peak, 1);
    const std::span<const float> bins(in.bins, n), left(in.left, n), right(in.right, n), window(in.window, n);
    std::array<float, flow::kWidth> flow{};
    flow[flow::kSilent] = in.silent ? 1.0f : 0.0f;
    const net::Hop hop{0, hopSamples_ / format_.rate};
    out_.has = needs_;
    std::array<float, SharpBass::kAxisWidth> axis{};
    points_.step(hop, std::array<std::span<const float>, 5>{mag, tilted, fine, peak, flow}, std::array<std::span<float>, 3>{out_.level, out_.power, axis});
    out_.fineHz = axis[SharpBass::kFineHz];
    out_.topHz = axis[SharpBass::kTopHz];
    out_.drums = out_.notes = 0.0f;
    if ((needs_ & kDetailSplit) != 0) {
        float has = 0.0f;
        split_.step(hop, std::array<std::span<const float>, 2>{mag, flow}, std::array<std::span<float>, 4>{std::span(&out_.drums, 1), std::span(&out_.notes, 1), out_.drum, std::span(&has, 1)});
        if (!on(has)) out_.has &= ~static_cast<uint32_t>(kDetailSplit);
    } else {
        out_.drum.fill(0.0f);
    }
    if ((needs_ & kDetailPan) != 0) {
        pan_.step(hop, std::array<std::span<const float>, 5>{bins, left, right, window, flow}, std::array<std::span<float>, 1>{out_.pan});
    } else {
        out_.pan.fill(0.0f);
    }
    if ((needs_ & kDetailMusic) != 0) {
        hearMusic(in, hop);
    } else {
        out_.music.fill(0.0f);
    }
    if (keeps_) ring_.write(index_++, out_);
}

}  // namespace geode::sound
