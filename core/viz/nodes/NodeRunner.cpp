#include "viz/nodes/NodeRunner.hpp"

#include <algorithm>
#include <cmath>
#include <numbers>
#include <utility>

#include "viz/modulation/Slew.hpp"

namespace geode::viz::nodes {

namespace {

// A time setting counts as reached this close to it, so a length that is a whole number of hops ends on its hop.
constexpr double kTimeSlack = 1.0e-6;
constexpr float kLimit = 1.0e6f;
constexpr float kSmallestDivisor = 1.0e-6f;
constexpr float kSmallestLog = 1.0e-6f;
constexpr float kBandRangeDb = 60.0f;  // an absolute band's 0 to 1, as the frame's loudness has it
constexpr double kLn10 = std::numbers::ln10;
// As fast as a wave runs to catch up with a beat clock that jumped, in beats a second: twice the fastest tempo heard.
constexpr double kBeatCatchUp = 2.0 * static_cast<double>(GEODE_SOUND_BPM_FASTEST) / 60.0;
// A switch's index this little under a whole number is that number.
constexpr double kIndexSlack = 1.0e-4;

// Every value a node passes on is a number, and of a size the next node can work with.
float sane(double v) {
    if (!std::isfinite(v)) return 0.0f;
    return static_cast<float>(std::clamp(v, -static_cast<double>(kLimit), static_cast<double>(kLimit)));
}

// How much of the way a follower goes in `dt` when it is to cover 90% of a change in `seconds`.
float reach(float dt, float seconds) { return slew::alpha(dt, static_cast<float>(static_cast<double>(seconds) / kLn10)); }

// `dt` of a damped oscillator pulled toward `target`, which stands still for it: the exact solution, so the length of a
// hop changes nothing but where it is read.
void swing(double& y, double& v, double target, double omega, double damping, double dt) {
    const double e = y - target;
    const double a = damping * omega;
    if (damping < 0.9999) {
        const double beta = omega * std::sqrt(1.0 - damping * damping);
        const double fade = std::exp(-a * dt);
        const double c = std::cos(beta * dt);
        const double s = std::sin(beta * dt);
        y = target + fade * (e * c + (v + a * e) / beta * s);
        v = fade * (v * c - (a * v + omega * omega * e) / beta * s);
    } else if (damping <= 1.0001) {
        const double fade = std::exp(-omega * dt);
        const double k = v + omega * e;
        y = target + fade * (e + k * dt);
        v = fade * (v - omega * k * dt);
    } else {
        const double r = omega * std::sqrt(damping * damping - 1.0);
        const double slow = -a + r;
        const double fast = -a - r;
        const double p = (v - fast * e) / (slow - fast);
        const double q = e - p;
        const double ps = p * std::exp(slow * dt);
        const double qf = q * std::exp(fast * dt);
        y = target + ps + qf;
        v = slow * ps + fast * qf;
    }
}

// -1..1 for a cell of a noise pattern (splitmix64's finish): the same on every device.
float cellValue(std::uint32_t run, std::uint32_t seed, std::uint64_t cell) {
    std::uint64_t z = ((static_cast<std::uint64_t>(run) << 32) | seed) + (cell + 1) * 0x9E3779B97F4A7C15ull;
    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ull;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EBull;
    z ^= z >> 31;
    return static_cast<float>(static_cast<double>(z >> 40) / static_cast<double>((1u << 24) - 1) * 2.0 - 1.0);
}

float combine(const Program::Op& op, const std::array<float, kMaxNodes>& values) {
    const auto at = [&](int i) { return static_cast<double>(values[op.in[static_cast<size_t>(i)]]); };
    double x = at(0);
    const MathOp how = static_cast<MathOp>(op.set[set::kMathOp]);
    for (int i = 1; i < op.inputs; ++i) {
        const double b = at(i);
        switch (how) {
            case MathOp::Add:
            case MathOp::Average: x += b; break;
            case MathOp::Subtract: x -= b; break;
            case MathOp::Multiply: x *= b; break;
            // Dividing by nothing gives nothing, not a number that throws the picture.
            case MathOp::Divide: x = std::fabs(b) < static_cast<double>(kSmallestDivisor) ? 0.0 : x / b; break;
            case MathOp::Min: x = std::min(x, b); break;
            case MathOp::Max: x = std::max(x, b); break;
        }
    }
    if (how == MathOp::Average) x /= op.inputs;
    return sane((x + static_cast<double>(op.set[set::kMathPreAdd])) * static_cast<double>(op.set[set::kMathMultiply]) +
                static_cast<double>(op.set[set::kMathPostAdd]));
}

float function(const Program::Op& op, float x) {
    switch (static_cast<FunctionName>(op.set[set::kFunctionName])) {
        case FunctionName::Abs: return std::fabs(x);
        // The size to the power, the sign kept: no exponent has a hole below 0.
        case FunctionName::Pow: {
            if (x == 0.0f) return 0.0f;
            const double size = std::pow(std::fabs(static_cast<double>(x)), static_cast<double>(op.set[set::kFunctionExponent]));
            return sane(std::copysign(size, static_cast<double>(x)));
        }
        case FunctionName::Sqrt: return std::sqrt(std::max(x, 0.0f));
        case FunctionName::Log: return sane(std::log(static_cast<double>(std::max(x, kSmallestLog))) / std::log(static_cast<double>(op.set[set::kFunctionBase])));
        // In turns, as the phases the sound engine gives are.
        case FunctionName::Sin: return sane(std::sin(2.0 * std::numbers::pi * static_cast<double>(x - std::floor(x))));
    }
    return x;
}

float lookup(const Program::Curve& curve, CurveShape shape, float x) {
    const size_t last = static_cast<size_t>(curve.count) - 1;
    if (x <= curve.x[0]) return curve.y[0];
    if (x >= curve.x[last]) return curve.y[last];
    size_t i = 0;
    while (x >= curve.x[i + 1]) ++i;
    if (shape == CurveShape::Hold) return curve.y[i];
    float t = (x - curve.x[i]) / (curve.x[i + 1] - curve.x[i]);
    if (shape == CurveShape::Smooth) t = t * t * (3.0f - 2.0f * t);
    return curve.y[i] + (curve.y[i + 1] - curve.y[i]) * t;
}

float limit(const Program::Op& op, float x) {
    const float lo = op.set[set::kLimitMin];
    const float hi = op.set[set::kLimitMax];
    const float width = hi - lo;
    switch (static_cast<LimitMode>(op.set[set::kLimitMode])) {
        case LimitMode::Off: break;
        case LimitMode::Clamp: x = std::clamp(x, lo, hi); break;
        case LimitMode::Loop: {
            const float turns = (x - lo) / width;
            const float part = turns - std::floor(turns);
            x = lo + (part < 1.0f ? part : 0.0f) * width;  // a hair under a whole turn rounds up to 1
            break;
        }
        case LimitMode::Zigzag: {
            const float turns = (x - lo) / (2.0f * width);
            const float part = turns - std::floor(turns);
            x = lo + 2.0f * width * (part < 0.5f ? part : 1.0f - part);
            break;
        }
    }
    const float step = op.set[set::kLimitStep];
    if (step <= 0.0f) return sane(x);
    const float offset = op.set[set::kLimitOffset];
    const float steps = (x - offset) / step;
    switch (static_cast<Rounding>(op.set[set::kLimitRounding])) {
        case Rounding::Floor: return sane(offset + step * std::floor(steps));
        case Rounding::Round: return sane(offset + step * std::floor(steps + 0.5f));
        case Rounding::Ceil: return sane(offset + step * std::ceil(steps));
    }
    return sane(x);
}

// `y` brought round into 0..wrap, its end counted as its start.
double loop(double y, double wrap) {
    const double part = y - wrap * std::floor(y / wrap);
    return part < wrap ? std::max(part, 0.0) : 0.0;
}

// A looped value as the next node reads it, which rounding must not bring to `wrap`.
float looped(double y, float wrap) {
    const float v = sane(y);
    return v < wrap ? v : 0.0f;
}

// A rise through `threshold` since the last hop; it counts again once x is back at or under `release`.
bool crossed(bool& high, float x, float threshold, float release) {
    if (!high && x > threshold) return high = true;
    if (high && x <= release) high = false;
    return false;
}

}  // namespace

void NodeRunner::reset(std::uint32_t seed) {
    seed_ = seed;
    hops_ = 0;
    values_.fill(0.0f);
    outs_.fill(0.0f);
    states_.fill(State{});
    weightHops_.fill(0);
}

// The band's ends are kept in spectrum points, which are even steps of pitch: a point counts by the share of it inside.
float NodeRunner::coarseBand(const Program::Op& op, State& s, const GeodeSoundFrame& frame, float topHz) const {
    constexpr float kPoints = static_cast<float>(GEODE_SOUND_SPECTRUM_POINTS);
    if (!s.primed || s.topHz != topHz) {
        const float octaves = std::log2(topHz / 20.0f);
        const auto place = [&](float hz) { return std::clamp(std::log2(hz / 20.0f) / octaves, 0.0f, 1.0f) * kPoints; };
        s.lo = place(op.set[set::kBandLow]);
        s.hi = place(op.set[set::kBandHigh]);
        s.topHz = topHz;
        s.primed = true;
    }
    const float whole = s.hi - s.lo;
    if (whole <= 0.0f) return 0.0f;  // all of it over the top of a slow track
    const int end = std::min(static_cast<int>(std::ceil(s.hi)), GEODE_SOUND_SPECTRUM_POINTS);
    const bool rms = op.set[set::kBandDetect] > 0.5f;
    // A band under a point wide is still heard in full.
    const float full = std::min(whole, 1.0f);
    float sum = 0.0f;
    float peak = 0.0f;
    for (int i = static_cast<int>(s.lo); i < end; ++i) {
        const float inside = std::min(s.hi, static_cast<float>(i + 1)) - std::max(s.lo, static_cast<float>(i));
        const float v = frame.spectrum[i];
        if (rms) {
            sum += inside * v * v;
        } else {
            peak = std::max(peak, v * std::min(1.0f, inside / full));
        }
    }
    return sane(static_cast<double>(rms ? std::sqrt(std::max(sum, 0.0f) / whole) : peak));
}

float NodeRunner::source(const Program::Op& op, State& s, const GeodeSoundFrame& frame, const HopTime& hop) const {
    if (op.at < kDrumsSource) return sane(static_cast<double>(reinterpret_cast<const float*>(&frame)[op.at]));
    if (hop.detail != nullptr && (hop.detail->has & sound::kDetailSplit) != 0) s.last = op.at == kDrumsSource ? hop.detail->drums : hop.detail->notes;
    return sane(static_cast<double>(s.last));
}

float NodeRunner::band(const Program::Op& op, State& s, const GeodeSoundFrame& frame, const HopTime& hop, float topHz) {
    using sound::SoundDetail;
    const BandDetect detect = static_cast<BandDetect>(op.set[set::kBandDetect]);
    const BandPart part = static_cast<BandPart>(op.set[set::kBandPart]);
    const bool absolute = static_cast<BandLevel>(op.set[set::kBandLevel]) == BandLevel::Absolute;
    const std::uint32_t needs = sound::kDetailPoints | (part != BandPart::All ? sound::kDetailSplit : 0u) | (detect == BandDetect::Pan ? sound::kDetailPan : 0u);
    if (hop.detail == nullptr || (hop.detail->has & needs) != needs) {
        // What the frame's spectrum cannot say holds.
        return absolute || needs != sound::kDetailPoints ? s.last : coarseBand(op, s, frame, topHz);
    }
    const SoundDetail& heard = *hop.detail;
    if (edges_.fineHz != heard.fineHz || edges_.topHz != heard.topHz) {
        for (int i = 0; i <= SoundDetail::kPoints; ++i) {
            const size_t at = static_cast<size_t>(i);
            edges_.hz[at] = SoundDetail::edgeHz(i, heard.fineHz, heard.topHz);
            edges_.octave[at] = std::log2(edges_.hz[at]);
        }
        edges_.fineHz = heard.fineHz;
        edges_.topHz = heard.topHz;
    }
    const float low = op.set[set::kBandLow];
    const float high = std::min(op.set[set::kBandHigh], heard.topHz);
    s.last = 0.0f;
    if (high <= low) return 0.0f;  // all of it over the top of a slow track
    const float lowOctave = std::log2(low);
    const float highOctave = std::log2(high);
    float power = 0.0f;    // all the sound in the band
    float side = 0.0f;     // and which way it leans
    float loudest = 0.0f;  // the most of any point, as power
    float level = 0.0f;    // the same two of the frame's relative scale: the most, and the mean square over the octaves
    float squares = 0.0f;
    for (size_t i = 0; i < SoundDetail::kPoints; ++i) {
        if (edges_.hz[i + 1] <= low) continue;
        if (edges_.hz[i] >= high) break;
        const float inside = std::min(highOctave, edges_.octave[i + 1]) - std::max(lowOctave, edges_.octave[i]);
        const float point = edges_.octave[i + 1] - edges_.octave[i];
        if (!(inside > 0.0f) || !(point > 0.0f)) continue;
        // A band narrower than a point still hears the point in full; an end that cuts one hears its share.
        const float share = std::min(1.0f, inside / std::min(point, highOctave - lowOctave));
        const float kept = part == BandPart::All ? 1.0f : part == BandPart::Drums ? heard.drum[i] : 1.0f - heard.drum[i];
        const float p = heard.power[i] * kept;
        const float cut = (std::min(high, edges_.hz[i + 1]) - std::max(low, edges_.hz[i])) / (edges_.hz[i + 1] - edges_.hz[i]);
        power += p * cut;
        side += p * cut * heard.pan[i];
        loudest = std::max(loudest, p * share);
        const float v = heard.level[i] * std::sqrt(kept);
        level = std::max(level, v * share);
        squares += inside * v * v;
    }
    float y = 0.0f;
    if (detect == BandDetect::Pan) {
        y = power > 0.0f ? std::clamp(side / power, -1.0f, 1.0f) : 0.0f;
    } else if (absolute) {
        const float p = detect == BandDetect::Rms ? power : loudest;
        y = p > 0.0f ? std::clamp(1.0f + 10.0f * std::log10(p) / kBandRangeDb, 0.0f, 1.0f) : 0.0f;
    } else {
        y = detect == BandDetect::Rms ? std::min(std::sqrt(squares / (highOctave - lowOctave)), 1.0f) : level;
    }
    s.last = sane(static_cast<double>(y));
    return s.last;
}

float NodeRunner::lag(const Program::Op& op, State& s, float x, float dt) const {
    if (!s.primed) {
        s.primed = true;
        s.y = static_cast<double>(x);
        s.last = x;
        return x;
    }
    const double from = s.y;
    if (op.overshoot) {
        // It swings past its input, so which way it goes is read from the input, not from the gap.
        if (x != s.last) s.up = x > s.last;
        const size_t way = s.up ? 0 : 2;
        swing(s.y, s.v, static_cast<double>(x), static_cast<double>(op.swing[way]), static_cast<double>(op.swing[way + 1]), static_cast<double>(dt));
    } else {
        const float seconds = static_cast<double>(x) > s.y ? op.set[set::kLagRise] : op.set[set::kLagFall];
        s.y += static_cast<double>(reach(dt, seconds)) * (static_cast<double>(x) - s.y);
    }
    s.last = x;
    const double up = static_cast<double>(op.set[set::kLagMaxRise] * dt);
    const double down = static_cast<double>(op.set[set::kLagMaxFall] * dt);
    const double moved = s.y - from;
    if ((up > 0.0 && moved > up) || (down > 0.0 && moved < -down)) {
        const double held = moved > 0.0 ? up : -down;
        s.y = from + held;
        s.v = held / static_cast<double>(dt);
    }
    return sane(s.y);
}

float NodeRunner::envelope(const Program::Op& op, State& s, float x, float dt) {
    const bool power = op.set[set::kEnvelopeDetect] > 0.5f;
    const float size = power ? sane(static_cast<double>(x) * static_cast<double>(x)) : std::fabs(x);
    const float width = op.set[set::kEnvelopeWidth];
    if (op.set[set::kEnvelopeMethod] > 0.5f) {
        // Decay: at once to a higher value, then down toward the input, 90% of the way in the width. Power has no peak to
        // jump to, so it follows both ways.
        const double to = static_cast<double>(size);
        if (!s.primed || (!power && to >= s.y)) {
            s.y = to;
        } else {
            s.y += static_cast<double>(reach(dt, width)) * (to - s.y);
        }
        s.primed = true;
        return sane(power ? std::sqrt(s.y) : s.y);
    }
    std::array<float, kHistory>& past = history_[static_cast<size_t>(op.at)];
    past[static_cast<size_t>(hops_ % kHistory)] = size;
    const int hops = std::clamp(static_cast<int>(std::lround(width / dt)), 1, kHistory);
    const int heard = static_cast<int>(std::min<std::uint64_t>(hops_ + 1, static_cast<std::uint64_t>(hops)));
    double sum = 0.0;
    float peak = 0.0f;
    for (int i = 0; i < heard; ++i) {
        const float v = past[static_cast<size_t>((hops_ - static_cast<std::uint64_t>(i)) % kHistory)];
        sum += static_cast<double>(v);
        peak = std::max(peak, v);
    }
    return power ? sane(std::sqrt(sum / heard)) : peak;
}

float NodeRunner::trigger(const Program::Op& op, State& s, float x, float dt) const {
    const std::array<float, kMaxSettings>& given = op.set;
    // A falling trigger is a rising one seen upside down, which starts over its threshold: it must see the input high once.
    const float sign = given[set::kTriggerOn] > 0.5f ? -1.0f : 1.0f;
    if (!s.primed) {
        s.primed = true;
        s.high = sign < 0.0f;
        s.since = 1.0e9;
    } else {
        s.since += static_cast<double>(dt);
        s.t += static_cast<double>(dt);
    }
    const bool fired = crossed(s.high, sign * x, sign * given[set::kTriggerThreshold], sign * given[set::kTriggerReleaseThreshold]);

    const double peak = static_cast<double>(given[set::kTriggerPeak]);
    const double sustain = static_cast<double>(given[set::kTriggerSustain]);
    const auto lengthOf = [&](Stage stage) {
        switch (stage) {
            case Stage::Delay: return static_cast<double>(given[set::kTriggerDelay]);
            case Stage::Attack: return static_cast<double>(given[set::kTriggerAttack]);
            case Stage::Peak: return static_cast<double>(given[set::kTriggerPeakLength]);
            case Stage::Decay: return static_cast<double>(given[set::kTriggerDecay]);
            case Stage::Release: return static_cast<double>(given[set::kTriggerRelease]);
            case Stage::Idle:
            case Stage::Sustain: break;
        }
        return 0.0;
    };
    const auto enter = [&](Stage stage, double level) {
        s.stage = stage;
        s.last = static_cast<float>(level);
    };
    // Through every stage whose time is up, what is left over carried into the next.
    const auto settle = [&] {
        for (;;) {
            if (s.stage == Stage::Idle) return;
            if (s.stage == Stage::Sustain) {
                if (s.held) return;
                enter(Stage::Release, sustain);
            }
            const double length = lengthOf(s.stage);
            if (s.t + kTimeSlack < length) return;
            s.t = std::max(0.0, s.t - length);
            switch (s.stage) {
                case Stage::Delay: enter(Stage::Attack, static_cast<double>(s.last)); break;
                case Stage::Attack: enter(Stage::Peak, peak); break;
                case Stage::Peak: enter(Stage::Decay, peak); break;
                case Stage::Decay: enter(Stage::Sustain, sustain); break;
                case Stage::Release: enter(Stage::Idle, 0.0); break;
                case Stage::Idle:
                case Stage::Sustain: break;
            }
        }
    };
    const auto level = [&]() -> double {
        const double from = static_cast<double>(s.last);
        const double length = lengthOf(s.stage);
        const double part = length > 0.0 ? s.t / length : 1.0;
        switch (s.stage) {
            case Stage::Idle: return 0.0;
            case Stage::Delay: return from;
            case Stage::Attack: return from + (peak - from) * part;
            case Stage::Peak: return peak;
            case Stage::Decay: return peak + (sustain - peak) * part;
            case Stage::Sustain: return sustain;
            case Stage::Release: return from * (1.0 - part);
        }
        return 0.0;
    };

    settle();
    if (fired && s.since + kTimeSlack >= static_cast<double>(given[set::kTriggerRetrigger])) {
        // From where the last envelope stands, so a second hit never drops the picture first.
        enter(Stage::Delay, level());
        s.t = 0.0;
        s.since = 0.0;
        s.held = true;
        settle();
    }
    if (s.held && !s.high && s.since + kTimeSlack >= static_cast<double>(given[set::kTriggerMinLength])) {
        s.held = false;
        if (s.stage == Stage::Sustain || given[set::kTriggerComplete] < 0.5f) {
            enter(Stage::Release, level());
            s.t = 0.0;
        }
        settle();
    }
    return sane(level());
}

float NodeRunner::filter(const Program::Op& op, float x, float dt) {
    const size_t at = static_cast<size_t>(op.at);
    std::array<float, kHistory>& past = history_[at];
    past[static_cast<size_t>(hops_ % kHistory)] = x;
    const int hops = std::clamp(static_cast<int>(std::lround(op.set[set::kFilterWidth] / dt)), 1, kHistory);
    const bool box = op.set[set::kFilterShape] > 0.5f;
    std::array<float, kHistory>& weights = weights_[at];
    if (weightHops_[at] != hops) {
        // The newer half of a bell, three deviations in the width: only the past, so nothing is heard ahead of its time.
        for (int i = 0; i < hops; ++i) {
            const float z = 3.0f * static_cast<float>(i) / static_cast<float>(hops);
            weights[static_cast<size_t>(i)] = box ? 1.0f : std::exp(-0.5f * z * z);
        }
        weightHops_[at] = hops;
    }
    const int heard = static_cast<int>(std::min<std::uint64_t>(hops_ + 1, static_cast<std::uint64_t>(hops)));
    double sum = 0.0;
    double weight = 0.0;
    for (int i = 0; i < heard; ++i) {
        const double w = static_cast<double>(weights[static_cast<size_t>(i)]);
        sum += w * static_cast<double>(past[static_cast<size_t>((hops_ - static_cast<std::uint64_t>(i)) % kHistory)]);
        weight += w;
    }
    const double smooth = sum / weight;
    return sane(static_cast<double>(x) + (smooth - static_cast<double>(x)) * static_cast<double>(op.set[set::kFilterEffect]));
}

float NodeRunner::noise(const Program::Op& op, State& s, float dt) const {
    if (s.primed) s.t += static_cast<double>(dt) / static_cast<double>(op.set[set::kNoisePeriod]);
    s.primed = true;
    const std::uint32_t seed = static_cast<std::uint32_t>(op.set[set::kNoiseSeed]);
    const double cell = std::floor(s.t);
    const std::uint64_t at = static_cast<std::uint64_t>(cell);
    float v = cellValue(seed_, seed, at);
    if (op.set[set::kNoiseShape] < 0.5f) {
        const float f = static_cast<float>(s.t - cell);
        v += (cellValue(seed_, seed, at + 1) - v) * f * f * (3.0f - 2.0f * f);
    }
    return sane(static_cast<double>(v * op.set[set::kNoiseAmplitude]));
}

// Its input times the hop's length, added up: a double, so an hour's small steps are not lost.
float NodeRunner::area(const Program::Op& op, State& s, float x, float dt) const {
    if (restarted(op, 1)) {
        s.y = 0.0;
        return 0.0f;
    }
    s.y += static_cast<double>(x) * static_cast<double>(op.set[set::kAreaSpeed]) * static_cast<double>(dt);
    const float wrap = op.set[set::kAreaWrap];
    if (wrap > 0.0f) return looped(s.y = loop(s.y, static_cast<double>(wrap)), wrap);
    s.y = std::clamp(s.y, -static_cast<double>(kLimit), static_cast<double>(kLimit));
    return sane(s.y);
}

float NodeRunner::count(const Program::Op& op, State& s, float x) const {
    const bool fired = crossed(s.high, x, op.set[set::kCountThreshold], op.set[set::kCountReleaseThreshold]);
    if (restarted(op, 1)) {
        s.y = 0.0;
        return 0.0f;
    }
    const float wrap = op.set[set::kCountWrap];
    if (fired) {
        const double step = static_cast<double>(op.set[set::kCountStep]);
        s.y += step;
        if (wrap > 0.0f) {
            const double end = static_cast<double>(wrap);
            s.y = loop(s.y, end);
            // Ten steps of 0.1 come round to 0, though 0.1 has no exact float.
            const double close = std::min(std::fabs(step), end) * 1.0e-3;
            if (s.y < close || end - s.y < close) s.y = 0.0;
        }
        s.y = std::clamp(s.y, -static_cast<double>(kLimit), static_cast<double>(kLimit));
    }
    return wrap > 0.0f ? looped(s.y, wrap) : sane(s.y);
}

// Delay and Echo. To the nearest whole hop, so a hit of one hop comes back as it was, not spread over two.
float NodeRunner::delayed(const Program::Op& op, float x, float dt) {
    std::array<float, kDelayHistory>& past = delays_[static_cast<size_t>(op.at)];
    const bool echo = op.type == NodeType::Echo;
    const long hops = std::clamp(std::lround(op.set[echo ? static_cast<int>(set::kEchoTime) : static_cast<int>(set::kDelayTime)] / dt), echo ? 1L : 0L,
                                 static_cast<long>(kDelayHistory) - 1);
    const auto ago = [&]() -> float {
        // Before the first hop there was nothing.
        if (hops_ < static_cast<std::uint64_t>(hops)) return 0.0f;
        return past[static_cast<size_t>((hops_ - static_cast<std::uint64_t>(hops)) % kDelayHistory)];
    };
    float& now = past[static_cast<size_t>(hops_ % kDelayHistory)];
    if (!echo) {
        now = x;
        return ago();
    }
    now = sane(static_cast<double>(x) + static_cast<double>(ago()) * static_cast<double>(op.set[set::kEchoFeedback]));
    // The tail ends, rather than fade for ever into numbers a processor is slow at.
    if (std::fabs(now) < 1.0e-9f) now = 0.0f;
    return now;
}

float NodeRunner::wave(const Program::Op& op, State& s, float beatPhase, float dt) const {
    const double beat = std::isfinite(beatPhase) ? static_cast<double>(beatPhase) - std::floor(static_cast<double>(beatPhase)) : 0.0;
    const double beats = static_cast<double>(op.set[set::kWaveBeats]);
    const bool timed = op.set[set::kWaveTiming] > 0.5f;
    const bool started = !s.primed || restarted(op, 0);
    double moved = 0.0;
    if (!s.primed) {
        s.primed = true;
        s.t = timed ? beat / beats : 0.0;
        s.y = beat;
    } else if (timed) {
        // On to where the beat clock is, only ever forward: when the clock steps back a little it waits, and when it
        // jumps (a beat found, a beat lost) it hurries.
        double gap = beat - s.y;
        gap -= std::floor(gap + 0.25);
        const double step = std::clamp(gap, 0.0, kBeatCatchUp * static_cast<double>(dt));
        s.y += step;
        s.y -= std::floor(s.y);
        moved = step / beats;
    } else {
        moved = static_cast<double>(op.set[set::kWaveFrequency]) * static_cast<double>(dt);
    }
    s.t += moved;
    s.t -= std::floor(s.t);
    if (restarted(op, 0)) s.t = 0.0;
    const double turns = s.t + static_cast<double>(op.set[set::kWavePhase]);
    const float at = static_cast<float>(std::max(0.0, turns - std::floor(turns + kTimeSlack)));
    const float before = std::exchange(s.last, at);
    switch (static_cast<WaveShape>(op.set[set::kWaveShape])) {
        case WaveShape::Sine: return sane(std::sin(2.0 * std::numbers::pi * static_cast<double>(at)));
        case WaveShape::Triangle: return at < 0.25f ? 4.0f * at : at < 0.75f ? 2.0f - 4.0f * at : 4.0f * at - 4.0f;
        case WaveShape::Ramp: return at;
        case WaveShape::Square: return at < op.set[set::kWaveWidth] ? 1.0f : -1.0f;
        // On for the hop a cycle starts on.
        case WaveShape::Pulse: return (started ? at == 0.0f : at < before || moved >= 1.0) ? 1.0f : 0.0f;
    }
    return 0.0f;
}

// Switch and Blend: the inputs after the first are the values, counted from 0. Past either end it stays on the end one.
float NodeRunner::choose(const Program::Op& op, float index) const {
    const auto at = [&](size_t i) { return values_[op.in[i + 1]]; };
    const size_t last = static_cast<size_t>(op.inputs) - 2;
    const double x = std::clamp(static_cast<double>(index), 0.0, static_cast<double>(last));
    if (op.type == NodeType::Switch) return at(static_cast<size_t>(x + kIndexSlack));
    const size_t low = static_cast<size_t>(x);
    if (low == last) return at(last);
    const double part = x - static_cast<double>(low);
    return sane(static_cast<double>(at(low)) * (1.0 - part) + static_cast<double>(at(low + 1)) * part);
}

float NodeRunner::logic(const Program::Op& op, State& s) const {
    const LogicOp how = static_cast<LogicOp>(op.set[set::kLogicOp]);
    const auto at = [&](size_t i) { return values_[op.in[i]]; };
    if (how == LogicOp::Greater) return at(0) > at(1) ? 1.0f : 0.0f;
    if (how == LogicOp::Less) return at(0) < at(1) ? 1.0f : 0.0f;
    int on = 0;
    for (size_t i = 0; i < op.inputs; ++i) {
        const unsigned bit = 1u << i;
        bool high = (s.on & bit) != 0u;
        crossed(high, at(i), op.set[set::kLogicThreshold], op.set[set::kLogicReleaseThreshold]);
        s.on = static_cast<uint8_t>(high ? s.on | bit : s.on & ~bit);
        on += high ? 1 : 0;
    }
    switch (how) {
        case LogicOp::And: return on == op.inputs ? 1.0f : 0.0f;
        case LogicOp::Or: return on > 0 ? 1.0f : 0.0f;
        case LogicOp::Xor: return on % 2 == 1 ? 1.0f : 0.0f;
        case LogicOp::Not: return on == 0 ? 1.0f : 0.0f;
        case LogicOp::Greater:
        case LogicOp::Less: break;
    }
    return 0.0f;
}

float NodeRunner::knob(const Program::Knob& knob, State& s, float to, float dt) const {
    const double target = static_cast<double>(std::clamp(sane(static_cast<double>(to)), knob.min, knob.max));
    if (!s.primed) s.y = target;
    s.primed = true;
    s.y += static_cast<double>(reach(dt, kKnobEase)) * (target - s.y);
    return static_cast<float>(s.y);
}

void NodeRunner::step(const Program& program, const GeodeSoundFrame& frame, const HopTime& hop, const KnobValues* knobs) {
    if (!(hop.seconds > 0.0f) || !std::isfinite(hop.seconds)) return;
    const float dt = hop.seconds;
    const float topHz = std::isfinite(hop.topHz) ? std::clamp(hop.topHz, 40.0f, 20000.0f) : 20000.0f;
    for (size_t i = 0; i < program.ops.size(); ++i) {
        const Program::Op& op = program.ops[i];
        State& s = states_[i];
        const float x = op.inputs > 0 ? values_[op.in[0]] : 0.0f;
        float y = x;
        switch (op.type) {
            case NodeType::Source: y = source(op, s, frame, hop); break;
            case NodeType::Band: y = band(op, s, frame, hop, topHz); break;
            case NodeType::Constant: y = op.set[set::kConstantValue]; break;
            case NodeType::Math: y = combine(op, values_); break;
            case NodeType::Remap: {
                const auto& r = op.set;
                float t = (x - r[set::kRemapFromLow]) / (r[set::kRemapFromHigh] - r[set::kRemapFromLow]);
                if (r[set::kRemapClamp] > 0.5f) t = std::clamp(t, 0.0f, 1.0f);
                y = sane(static_cast<double>(r[set::kRemapToLow] + (r[set::kRemapToHigh] - r[set::kRemapToLow]) * t));
                break;
            }
            case NodeType::Function: y = function(op, x); break;
            case NodeType::Curve:
                y = lookup(program.curves[static_cast<size_t>(op.at)], static_cast<CurveShape>(op.set[set::kCurveShape]), x);
                break;
            case NodeType::Lag: y = lag(op, s, x, dt); break;
            case NodeType::Envelope: y = envelope(op, s, x, dt); break;
            case NodeType::Trigger: y = trigger(op, s, x, dt); break;
            case NodeType::Slope:
                y = s.primed ? sane((static_cast<double>(x) - static_cast<double>(s.last)) / static_cast<double>(dt)) : 0.0f;
                s.last = x;
                s.primed = true;
                break;
            case NodeType::Filter: y = filter(op, x, dt); break;
            case NodeType::Limit: y = limit(op, x); break;
            case NodeType::Hold:
                if (crossed(s.high, values_[op.in[1]], op.set[set::kHoldThreshold], op.set[set::kHoldReleaseThreshold])) s.last = x;
                y = s.last;
                break;
            case NodeType::Spring:
                if (op.swing[0] > 0.0f) {
                    // Pushed: by as much as the input went further from 0 since the last hop, so a hit pushes by its
                    // strength, a slower rise by the same in all, and one that holds or falls does not.
                    const float from = (x > 0.0f) == (s.last > 0.0f) ? s.last : 0.0f;
                    if (std::fabs(x) > std::fabs(from)) s.v += (static_cast<double>(x) - static_cast<double>(from)) * static_cast<double>(op.swing[0]);
                    s.last = x;
                    swing(s.y, s.v, 0.0, 2.0 * std::numbers::pi * static_cast<double>(op.set[set::kSpringFrequency]),
                          static_cast<double>(op.set[set::kSpringDamping]), static_cast<double>(dt));
                } else if (!s.primed) {
                    s.y = static_cast<double>(x);
                    s.primed = true;
                } else {
                    swing(s.y, s.v, static_cast<double>(x), 2.0 * std::numbers::pi * static_cast<double>(op.set[set::kSpringFrequency]),
                          static_cast<double>(op.set[set::kSpringDamping]), static_cast<double>(dt));
                }
                y = sane(s.y);
                break;
            case NodeType::Noise: y = noise(op, s, dt); break;
            case NodeType::Area: y = area(op, s, x, dt); break;
            case NodeType::Count: y = count(op, s, x); break;
            case NodeType::Delay:
            case NodeType::Echo: y = delayed(op, x, dt); break;
            case NodeType::Wave: y = wave(op, s, frame.beatPhase, dt); break;
            case NodeType::Switch:
            case NodeType::Blend: y = choose(op, x); break;
            case NodeType::Logic: y = logic(op, s); break;
            case NodeType::Knob: {
                const Program::Knob& turned = program.knobs[static_cast<size_t>(op.at)];
                y = knob(turned, s, knobs != nullptr ? (*knobs)[static_cast<size_t>(op.at)] : turned.fallback, dt);
                break;
            }
            case NodeType::Out: break;
        }
        values_[i] = y;
    }
    for (size_t i = 0; i < program.outs.size(); ++i) {
        const Program::Out& out = program.outs[i];
        const float x = values_[static_cast<size_t>(out.op)];
        if (!out.target.light) {
            outs_[i] = x;
            continue;
        }
        // Up from rest, where the look is as it was set: 0 added, or times 1.
        const float from = hops_ == 0 ? (out.multiply ? 1.0f : 0.0f) : outs_[i];
        const float turns = out.target.circular ? out.amount * out.target.scale : 0.0f;
        if (turns != 0.0f) {
            // A hue has no brighter side to fall back from, so it takes the rise alone, the short way round, and is
            // kept within one turn.
            const float gone = (x - from) * turns;
            const float at = from * turns + slew::alpha(dt, kLightRise) * (gone - std::round(gone));
            outs_[i] = (at - std::trunc(at)) / turns;
            continue;
        }
        const bool brighter = (x > from) == (out.amount >= 0.0f);
        outs_[i] = slew::step(from, x, dt, brighter ? kLightRise : kLightFall);
    }
    ++hops_;
}

}  // namespace geode::viz::nodes
