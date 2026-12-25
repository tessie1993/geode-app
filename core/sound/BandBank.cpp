#include "sound/BandBank.hpp"

#include <algorithm>
#include <cmath>
#include <numbers>

namespace geode::sound {

namespace {

constexpr float kPi = std::numbers::pi_v<float>;
// A gammatone of four stages is this much wider than the critical band it stands for.
constexpr float kGammatone = 1.019f;
constexpr float kWidth = 1.25f;  // critical bands
constexpr float kHeldSeconds = 0.2f;
constexpr float kImageSeconds = 0.12f;
// The row's scale: 60 dB under the loudest sub-band reads 0. The top falls slowly, so a break reads quieter than the
// chorus before it, and never under kLeastTopDb, so a room's noise is not stretched to full scale.
constexpr float kSpanDb = 60.0f;
constexpr float kTopFallDbPerSecond = 0.5f;
constexpr float kLeastTopDb = -40.0f;
// Under this level a sub-band holds nothing whose place could be told.
constexpr float kNoPlace = 0.02f;
// Keeps the resonators' tails out of the denormal range; 360 dB under full scale.
constexpr float kKeepAlive = 1e-18f;

float erb(float hz) { return 21.4f * std::log10(1.0f + 0.00437f * hz); }
float hzOf(float e) { return (std::pow(10.0f, e / 21.4f) - 1.0f) / 0.00437f; }

using Weights = std::array<BandRows::Row, BandBank::kRanges>;

Weights rangeWeights() {
    constexpr float kPer = static_cast<float>(BandBank::kSubs) / static_cast<float>(BandBank::kRanges);
    Weights w{};
    for (int b = 0; b < BandBank::kRanges; b++) {
        BandRows::Row& row = w[static_cast<size_t>(b)];
        const float middle = kPer * static_cast<float>(b) + 0.5f * (kPer - 1.0f);
        float sum = 0.0f;
        for (int k = 0; k < BandBank::kSubs; k++) {
            const float away = std::min(std::fabs(static_cast<float>(k) - middle) / kPer, 1.0f);
            const float c = std::cos(0.5f * kPi * away);
            row[static_cast<size_t>(k)] = c * c;
            sum += c * c;
        }
        for (float& v : row) v /= sum;
    }
    return w;
}

}  // namespace

float BandBank::centreHz(int sub) {
    const float lo = erb(BandRows::kLoHz);
    const float hi = erb(BandRows::kHiHz);
    return hzOf(lo + (hi - lo) * static_cast<float>(sub) / static_cast<float>(kSubs - 1));
}

float BandBank::overRange(const BandRows::Row& row, int range) {
    static const Weights kWeights = rangeWeights();
    const BandRows::Row& w = kWeights[static_cast<size_t>(std::clamp(range, 0, kRanges - 1))];
    float sum = 0.0f;
    for (size_t k = 0; k < row.size(); k++) sum += w[k] * row[k];
    return sum;
}

void BandBank::configure(int sampleRateHz, float hopSeconds) {
    const float fs = static_cast<float>(std::max(8000, sampleRateHz));
    for (int i = 0; i < kSubs; i++) {
        const auto k = static_cast<size_t>(i);
        const float hz = centreHz(i);
        // At 8 or 16 kHz the top filters lie past what the rate can carry: they stay silent instead of folding back.
        if (hz >= 0.45f * fs) {
            stepRe_[k] = stepIm_[k] = gain_[k] = 0.0f;
            continue;
        }
        const float critical = 24.7f * (0.00437f * hz + 1.0f);
        const float r = std::exp(-2.0f * kPi * kGammatone * kWidth * critical / fs);
        stepRe_[k] = r * std::cos(2.0f * kPi * hz / fs);
        stepIm_[k] = r * std::sin(2.0f * kPi * hz / fs);
        gain_[k] = 1.0f - r;
    }
    const float dt = std::max(hopSeconds, 1e-4f);
    imageStep_ = 1.0f - std::exp(-dt / kImageSeconds);
    topFall_ = kTopFallDbPerSecond * dt;
    pastHops_ = std::max(1, static_cast<int>(std::lround(kHeldSeconds / dt)));
    past_.assign(static_cast<size_t>(kSubs * pastHops_), 0.0f);
    scratch_.assign(static_cast<size_t>(pastHops_), 0.0f);
    reset();
}

void BandBank::reset() {
    left_ = Channel{};
    right_ = Channel{};
    powerL_ = powerR_ = crossRe_ = crossIm_ = Row{};
    slowL_ = slowR_ = slowRe_ = slowIm_ = Row{};
    samples_ = 0;
    peak_ = 0.0f;
    topDb_ = kLeastTopDb;
    std::fill(past_.begin(), past_.end(), 0.0f);
    pastAt_ = 0;
}

void BandBank::run(Channel& c, float in, Row& re, Row& im) const {
    re.fill(in);
    im.fill(0.0f);
    for (size_t q = 0; q < c.re.size(); q++) {
        Row& sr = c.re[q];
        Row& si = c.im[q];
        for (size_t k = 0; k < re.size(); k++) {
            const float nr = stepRe_[k] * sr[k] - stepIm_[k] * si[k] + gain_[k] * re[k];
            const float ni = stepRe_[k] * si[k] + stepIm_[k] * sr[k] + gain_[k] * im[k];
            sr[k] = nr;
            si[k] = ni;
            re[k] = nr;
            im[k] = ni;
        }
    }
}

void BandBank::process(float l, float r) {
    Row lr, li, rr, ri;
    run(left_, l + kKeepAlive, lr, li);
    run(right_, r + kKeepAlive, rr, ri);
    for (size_t k = 0; k < lr.size(); k++) {
        powerL_[k] += lr[k] * lr[k] + li[k] * li[k];
        powerR_[k] += rr[k] * rr[k] + ri[k] * ri[k];
        crossRe_[k] += lr[k] * rr[k] + li[k] * ri[k];
        crossIm_[k] += li[k] * rr[k] - lr[k] * ri[k];
    }
    peak_ = std::max({peak_, std::fabs(l), std::fabs(r)});
    samples_++;
}

float BandBank::median(float* values, int count) {
    float* const middle = values + count / 2;
    std::nth_element(values, middle, values + count);
    return *middle;
}

void BandBank::hop(bool silent, BandRows& out) {
    // Four times: the resonator hears half of a real tone's amplitude, so a full-scale sine reads 1.
    const float scale = samples_ > 0 ? 4.0f / static_cast<float>(samples_) : 0.0f;
    std::array<float, kSubs> db{};
    float loudest = -200.0f;
    for (size_t k = 0; k < db.size(); k++) {
        const float l = scale * powerL_[k];
        const float r = scale * powerR_[k];
        db[k] = 10.0f * std::log10(0.5f * (l + r) + 1e-10f);
        loudest = std::max(loudest, db[k]);
        slowL_[k] += imageStep_ * (l - slowL_[k]);
        slowR_[k] += imageStep_ * (r - slowR_[k]);
        slowRe_[k] += imageStep_ * (scale * crossRe_[k] - slowRe_[k]);
        slowIm_[k] += imageStep_ * (scale * crossIm_[k] - slowIm_[k]);
    }
    // A pause holds the scale: the song that goes on after it reads as it did before.
    if (!silent) topDb_ = std::max({loudest, topDb_ - topFall_, kLeastTopDb});
    for (int i = 0; i < kSubs; i++) {
        const auto k = static_cast<size_t>(i);
        const float level = silent ? 0.0f : std::clamp(1.0f + (db[k] - topDb_) / kSpanDb, 0.0f, 1.0f);
        float* const run = past_.data() + i * pastHops_;
        run[pastAt_] = level;
        std::copy(run, run + pastHops_, scratch_.begin());
        const float held = std::min(level, median(scratch_.data(), pastHops_));
        out.level[k] = level;
        out.held[k] = held;
        out.sudden[k] = std::sqrt(std::max(level * level - held * held, 0.0f));
        const float both = slowL_[k] + slowR_[k];
        const float geometric = std::sqrt(std::max(slowL_[k] * slowR_[k], 0.0f));
        if (level < kNoPlace || both <= 1e-12f) {
            out.pan[k] = 0.5f;
            out.wide[k] = 0.0f;
            out.agree[k] = 1.0f;
            out.clear[k] = 1.0f;
            out.first[k] = 0.5f;
            continue;
        }
        const float ampL = std::sqrt(std::max(slowL_[k], 0.0f));
        const float ampR = std::sqrt(std::max(slowR_[k], 0.0f));
        out.pan[k] = ampR / (ampL + ampR);
        out.wide[k] = std::clamp((both - 2.0f * slowRe_[k]) / (2.0f * both), 0.0f, 1.0f);
        // One channel alone has nothing to agree with: as near and dry as a sound in the middle.
        const bool one = geometric < 1e-3f * both;
        out.agree[k] = one ? 1.0f : std::clamp(0.5f + 0.5f * slowRe_[k] / geometric, 0.0f, 1.0f);
        out.clear[k] = one ? 1.0f : std::min(std::hypot(slowRe_[k], slowIm_[k]) / geometric, 1.0f);
        out.first[k] = one ? 0.5f : std::clamp(0.5f - 0.5f * slowIm_[k] / geometric, 0.0f, 1.0f);
    }
    pastAt_ = (pastAt_ + 1) % pastHops_;
    out.peak = silent ? 0.0f : std::clamp(1.0f + 20.0f * std::log10(std::max(peak_, 1e-6f)) / 60.0f, 0.0f, 1.0f);
    powerL_ = powerR_ = crossRe_ = crossIm_ = Row{};
    samples_ = 0;
    peak_ = 0.0f;
}

}  // namespace geode::sound
