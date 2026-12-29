#include "sound/Detailer.hpp"

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstring>

namespace geode::sound {

namespace {

constexpr float kTiltTop = 22050.0f;
constexpr float kSplitLowHz = 30.0f;
constexpr float kSplitHighHz = 16000.0f;
// Under this a kick is a hump of a few bins, and only close neighbours tell it from a bass note's single peak.
constexpr float kSplitNarrowHz = 250.0f;
constexpr float kPeakHalfLife = 2.0f;  // as the frame's spectrum's
constexpr float kLn2 = 0.69314718f;
// A sine through a Hann window spreads over bins whose powers add up to this times its peak's.
constexpr float kHannSpread = 1.5f;
// Under this a sum of powers is nothing: -120 dB.
constexpr float kNothing = 1.0e-12f;

// The bass the two FFTs are weighed against each other over (Detailer::bassGain), in long bins: past the last fine point,
// then less and less, so that a tone near the end counts the same in both however wide each smears it.
constexpr int kBassFull = SoundDetail::kFinePoints + 2;
constexpr int kBassEnd = kBassFull + 14;
constexpr float bassWeight(int bin) {
    return bin <= kBassFull ? 1.0f : static_cast<float>(kBassEnd - bin) / static_cast<float>(kBassEnd - kBassFull);
}
// What is left of a loud tone past the bass is -30 dB of it at the most: not to be weighed.
constexpr float kBassSmear = 1.0e-3f;
// At a hit's first hop the short FFT hears up to this times the long one's power.
constexpr float kMostGain = 64.0f;

void sortPair(float* a, float* b, int count) {
    for (int i = 0; i < count; i++) {
        const float lo = std::min(a[i], b[i]);
        b[i] = std::max(a[i], b[i]);
        a[i] = lo;
    }
}

}  // namespace

Detailer::Detailer(AnalysisSettings settings, int keptHops)
    : n_(settings.checked().fftSize),
      bins_(n_ / 2 + 1),
      fineScale_(2.0f / static_cast<float>(n_)),
      hopSamples_(static_cast<float>(settings.checked().hopSamples())),
      keeps_(keptHops > 0),
      ring_(std::max(keptHops, 1)),
      sideFft_(n_),
      past_(static_cast<size_t>(kSplitHops * bins_)),
      held_(static_cast<size_t>(bins_)),
      broad_(static_cast<size_t>(bins_)),
      drum_(static_cast<size_t>(bins_)),
      side_(static_cast<size_t>(n_)) {
    configure(48000);
}

void Detailer::configure(int sampleRateHz) {
    const float rate = static_cast<float>(sampleRateHz);
    binHz_ = rate / static_cast<float>(n_);
    hopSeconds_ = hopSamples_ / rate;
    out_.fineHz = 0.5f * binHz_;
    out_.topHz = std::min(20000.0f, 0.5f * rate);
    const int top = n_ / 2;
    lastBin_ = std::clamp(static_cast<int>(std::ceil(out_.topHz / binHz_)), 1, top - 1);
    const auto binOf = [&](float hz) { return std::clamp(static_cast<int>(std::ceil(hz / binHz_)), 1, lastBin_); };
    splitFrom_ = binOf(kSplitLowHz);
    splitTo_ = binOf(kSplitHighHz);
    splitLow_ = binOf(kSplitNarrowHz);
    const auto tiltAt = [](float hz) { return -0.02f * std::log(1.0f - std::min(hz, kTiltTop * 511.0f / 512.0f) / kTiltTop); };
    for (int i = 0; i < SoundDetail::kFinePoints; i++) {
        fineTilt_[static_cast<size_t>(i)] = tiltAt(static_cast<float>(i + 1) * out_.fineHz);
        const int from = std::max((i + 1) / 2, 1);
        pointBins_[static_cast<size_t>(i)] = {from, std::max((i + 2) / 2, from) + 1};
    }
    for (int i = 0; i < SoundDetail::kWidePoints; i++) {
        const float lo = SoundDetail::edgeHz(SoundDetail::kFinePoints + i, out_.fineHz, out_.topHz);
        const float hi = SoundDetail::edgeHz(SoundDetail::kFinePoints + i + 1, out_.fineHz, out_.topHz);
        Range& r = pointBins_[static_cast<size_t>(SoundDetail::kFinePoints + i)];
        r.from = binOf(lo);
        r.to = std::clamp(static_cast<int>(std::ceil(hi / binHz_)), r.from + 1, lastBin_ + 1);
        // Bin k covers k - 0.5 to k + 0.5.
        const float a = lo / binHz_ + 0.5f;
        const float b = hi / binHz_ + 0.5f;
        Edge& e = wideEdges_[static_cast<size_t>(i)];
        e.from = std::clamp(static_cast<int>(a), 1, lastBin_);
        e.to = std::clamp(static_cast<int>(std::ceil(b)) - 1, e.from, lastBin_);
        e.first = e.to == e.from ? std::min(b - a, 1.0f) : std::clamp(static_cast<float>(e.from + 1) - a, 0.0f, 1.0f);
        e.last = std::clamp(b - static_cast<float>(e.to), 0.0f, 1.0f);
    }
    clear();
}

void Detailer::need(uint32_t needs, bool fromStart) {
    if ((needs & ~needs_ & kDetailSplit) != 0) {
        std::fill(past_.begin(), past_.end(), 0.0f);
        splitPeak_ = 0.0f;
        splitWait_ = fromStart ? 0 : kSplitHops;
    }
    needs_ = needs;
}

void Detailer::clear() {
    std::fill(past_.begin(), past_.end(), 0.0f);
    pastAt_ = 0;
    splitPeak_ = 0.0f;
    splitWait_ = 0;
}

void Detailer::hop(const Hop& in) {
    out_.has = needs_;
    out_.drums = 0.0f;
    out_.notes = 0.0f;
    if ((needs_ & kDetailSplit) != 0) split(in);
    if (in.silent) {
        out_.level.fill(0.0f);
        out_.power.fill(0.0f);
        out_.drum.fill(0.0f);
        out_.pan.fill(0.0f);
    } else {
        points(in);
    }
    if (keeps_) ring_.write(index_++, out_);
}

// The long FFT says where in the bass the sound is, and the short one how much of it there is now: by itself the long one
// hears every kick 20 to 30 ms late. A steady sound has the same power in both, and this is 1.
float Detailer::bassGain(const Hop& in) const {
    float now = 0.0f;
    float over = 0.0f;
    float near = 0.0f;
    for (int bin = 1; bin < kBassEnd; bin++) {
        const float m = in.fine[bin] * fineScale_;
        over += bassWeight(bin) * m * m;
    }
    for (int bin = 2; bin <= kBassEnd + 8; bin += 2) {
        const float p = in.mag[bin / 2] * in.mag[bin / 2];
        if (bin < kBassEnd) now += bassWeight(bin) * p;
        near += p;
    }
    const float smear = kBassSmear * near + kNothing;
    return std::sqrt(std::min((now + smear) / (over + smear), kMostGain));
}

void Detailer::points(const Hop& in) {
    const float perPeak = 1.0f / std::max(in.peak, 1.0e-6f);
    const float gain = bassGain(in);
    for (int i = 0; i < SoundDetail::kFinePoints; i++) {
        const size_t at = static_cast<size_t>(i);
        const float m = in.fine[i + 1] * fineScale_ * gain;
        out_.level[at] = std::min(m * fineTilt_[at] * perPeak, 1.0f);
        out_.power[at] = m * m / kHannSpread;
    }
    for (int i = 0; i < SoundDetail::kWidePoints; i++) {
        const size_t at = static_cast<size_t>(SoundDetail::kFinePoints + i);
        const Range& r = pointBins_[at];
        float loudest = 0.0f;
        for (int k = r.from; k < r.to; k++) loudest = std::max(loudest, in.tilted[k]);
        out_.level[at] = std::min(loudest * perPeak, 1.0f);
        const Edge& e = wideEdges_[static_cast<size_t>(i)];
        float power = e.first * in.mag[e.from] * in.mag[e.from];
        for (int k = e.from + 1; k < e.to; k++) power += in.mag[k] * in.mag[k];
        if (e.to > e.from) power += e.last * in.mag[e.to] * in.mag[e.to];
        out_.power[at] = power / kHannSpread;
    }
    if ((out_.has & kDetailSplit) != 0) {
        for (size_t i = 0; i < out_.drum.size(); i++) {
            float drums = 0.0f;
            float all = kNothing;
            for (int k = pointBins_[i].from; k < pointBins_[i].to; k++) {
                const float p = in.mag[k] * in.mag[k];
                drums += p * drum_[static_cast<size_t>(k)];
                all += p;
            }
            out_.drum[i] = drums / all;
        }
    } else {
        out_.drum.fill(0.0f);
    }
    if ((out_.has & kDetailPan) != 0) {
        pan(in);
    } else {
        out_.pan.fill(0.0f);
    }
}

// The median of each bin's last kSplitHops magnitudes, by a sorting network over blocks of bins, so the compiler works on
// four or more at once (the exchanges are Paeth's for nine, "Median finding on a 3x3 grid", Graphics Gems, 1990).
void Detailer::heldMedian() {
    static_assert(kSplitHops == 9, "the network is for nine");
    constexpr int kPairs[][2] = {{1, 2}, {4, 5}, {7, 8}, {0, 1}, {3, 4}, {6, 7}, {1, 2}, {4, 5}, {7, 8}, {0, 3},
                                 {5, 8}, {4, 7}, {3, 6}, {1, 4}, {2, 5}, {4, 7}, {4, 2}, {6, 4}, {4, 2}};
    constexpr int kBlock = 64;
    float rows[kSplitHops][kBlock];
    for (int from = 0; from <= lastBin_; from += kBlock) {
        const int count = std::min(kBlock, bins_ - from);
        for (int h = 0; h < kSplitHops; h++) {
            std::memcpy(rows[h], past_.data() + static_cast<size_t>(h * bins_ + from), static_cast<size_t>(count) * sizeof(float));
        }
        for (const auto& pair : kPairs) sortPair(rows[pair[0]], rows[pair[1]], count);
        std::memcpy(held_.data() + from, rows[4], static_cast<size_t>(count) * sizeof(float));
    }
}

// The median of `Width` bins around each of [from, to), mirrored at both ends of the spectrum: a sorted window moved on a
// bin at a time.
template <int Width>
void Detailer::broadMedian(const float* mag, int from, int to) {
    constexpr int kReach = Width / 2;
    const int last = bins_ - 1;
    const auto at = [&](int k) { return mag[k < 0 ? -k : k > last ? 2 * last - k : k]; };
    std::array<float, Width> window;
    for (int i = 0; i < Width; i++) window[static_cast<size_t>(i)] = at(from + i - kReach);
    std::sort(window.begin(), window.end());
    for (int k = from; k < to; k++) {
        broad_[static_cast<size_t>(k)] = window[kReach];
        const float out = at(k - kReach);
        const float in = at(k + 1 + kReach);
        size_t i = 0;
        while (i + 1 < window.size() && window[i] < out) i++;
        for (; i + 1 < window.size() && window[i + 1] < in; i++) window[i] = window[i + 1];
        for (; i > 0 && window[i - 1] > in; i--) window[i] = window[i - 1];
        window[i] = in;
    }
}

void Detailer::split(const Hop& in) {
    std::memcpy(past_.data() + static_cast<size_t>(pastAt_ * bins_), in.mag, static_cast<size_t>(bins_) * sizeof(float));
    pastAt_ = (pastAt_ + 1) % kSplitHops;
    if (splitWait_ > 0) splitWait_--;
    if (splitWait_ > 0) out_.has &= ~static_cast<uint32_t>(kDetailSplit);
    if (in.silent || splitWait_ > 0) return;
    heldMedian();
    broadMedian<kSplitBinsLow>(in.mag, 0, splitLow_);
    broadMedian<kSplitBins>(in.mag, splitLow_, lastBin_ + 1);
    for (size_t k = 0; k <= static_cast<size_t>(lastBin_); k++) {
        const float held = held_[k] * held_[k];
        const float broad = broad_[k] * broad_[k];
        drum_[k] = broad / (broad + held + kNothing);
    }
    // Power times frequency: every octave counts the same.
    float drums = 0.0f;
    float notes = 0.0f;
    for (int k = splitFrom_; k <= splitTo_; k++) {
        const float p = in.mag[k] * in.mag[k] * static_cast<float>(k);
        drums += p * drum_[static_cast<size_t>(k)];
        notes += p * (1.0f - drum_[static_cast<size_t>(k)]);
    }
    splitPeak_ = std::max({std::sqrt(drums + notes), splitPeak_ * std::exp(-hopSeconds_ * kLn2 / kPeakHalfLife), 1.0e-6f});
    out_.drums = std::min(std::sqrt(drums) / splitPeak_, 1.0f);
    out_.notes = std::min(std::sqrt(notes) / splitPeak_, 1.0f);
}

// From the mono bins M = (L + R) / 2 and the side's S = (L - R) / 2: |R|^2 - |L|^2 is -4 Re(M S*), and the two powers add
// up to 2 (|M|^2 + |S|^2), so one more transform gives both sides of every bin.
void Detailer::pan(const Hop& in) {
    bool wide = false;
    for (int i = 0; i < n_; i++) {
        const float s = 0.5f * (in.left[i] - in.right[i]);
        wide = wide || s != 0.0f;
        side_[static_cast<size_t>(i)] = s * in.window[i];
    }
    if (!wide) {
        out_.pan.fill(0.0f);
        return;
    }
    const float* side = sideFft_.transform(side_.data());
    const float* mono = in.bins;
    for (size_t i = 0; i < out_.pan.size(); i++) {
        float right = 0.0f;
        float both = 0.0f;
        for (int k = pointBins_[i].from; k < pointBins_[i].to; k++) {
            const float mr = mono[2 * k];
            const float mi = mono[2 * k + 1];
            const float sr = side[2 * k];
            const float si = side[2 * k + 1];
            right -= 2.0f * (mr * sr + mi * si);
            both += mr * mr + mi * mi + sr * sr + si * si;
        }
        out_.pan[i] = both > kNothing ? std::clamp(right / both, -1.0f, 1.0f) : 0.0f;
    }
}

}  // namespace geode::sound
