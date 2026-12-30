#include "viz/nodes/NodeRunner.hpp"

#include <algorithm>
#include <cmath>
#include <numbers>
#include <span>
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

// -1..1 for a cell of a noise pattern (splitmix64's finish): the same on every device.
float cellValue(std::uint32_t run, std::uint32_t seed, std::uint64_t cell) {
    std::uint64_t z = ((static_cast<std::uint64_t>(run) << 32) | seed) + (cell + 1) * 0x9E3779B97F4A7C15ull;
    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ull;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EBull;
    z ^= z >> 31;
    return static_cast<float>(static_cast<double>(z >> 40) / static_cast<double>((1u << 24) - 1) * 2.0 - 1.0);
}

template <typename At>
float math(const Program::Op& op, const At& at) {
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

float remap(const Program::Op& op, float x) {
    const auto& r = op.set;
    float t = (x - r[set::kRemapFromLow]) / (r[set::kRemapFromHigh] - r[set::kRemapFromLow]);
    if (r[set::kRemapClamp] > 0.5f) t = std::clamp(t, 0.0f, 1.0f);
    return sane(static_cast<double>(r[set::kRemapToLow] + (r[set::kRemapToHigh] - r[set::kRemapToLow]) * t));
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

// Switch and Blend: the inputs after the first are the values, counted from 0. Past either end it stays on the end one.
template <typename At>
float choose(const Program::Op& op, float index, const At& at) {
    const size_t last = static_cast<size_t>(op.inputs) - 2;
    const double x = std::clamp(static_cast<double>(index), 0.0, static_cast<double>(last));
    if (op.type == NodeType::Switch) return at(static_cast<size_t>(x + kIndexSlack));
    const size_t low = static_cast<size_t>(x);
    if (low == last) return at(last);
    const double part = x - static_cast<double>(low);
    return sane(static_cast<double>(at(low)) * (1.0 - part) + static_cast<double>(at(low + 1)) * part);
}

// A set to one.
float combine(CombineOp how, std::span<const float> set) {
    double y = how == CombineOp::Max || how == CombineOp::Min ? static_cast<double>(set[0]) : 0.0;
    for (const float v : set) {
        const double x = static_cast<double>(v);
        switch (how) {
            case CombineOp::Max: y = std::max(y, x); break;
            case CombineOp::Min: y = std::min(y, x); break;
            case CombineOp::Average:
            case CombineOp::Sum: y += x; break;
            case CombineOp::Length: y += x * x; break;
        }
    }
    if (how == CombineOp::Average) y /= static_cast<double>(set.size());
    return sane(how == CombineOp::Length ? std::sqrt(y) : y);
}

}  // namespace

NodeRunner::Swing::Swing(double frequency, double ratio, double dt) : omega(frequency), damping(ratio) {
    a = damping * omega;
    if (damping < 0.9999) {
        beta = omega * std::sqrt(1.0 - damping * damping);
        fade = std::exp(-a * dt);
        c = std::cos(beta * dt);
        s = std::sin(beta * dt);
    } else if (damping <= 1.0001) {
        fade = std::exp(-omega * dt);
    } else {
        const double r = omega * std::sqrt(damping * damping - 1.0);
        slow = -a + r;
        fast = -a - r;
        slowFade = std::exp(slow * dt);
        fastFade = std::exp(fast * dt);
    }
}

// `dt` of a damped oscillator pulled toward `target`, which stands still for it: the exact solution, so the length of a
// hop changes nothing but where it is read.
void NodeRunner::Swing::move(double& y, double& v, double target, double dt) const {
    const double e = y - target;
    if (damping < 0.9999) {
        y = target + fade * (e * c + (v + a * e) / beta * s);
        v = fade * (v * c - (a * v + omega * omega * e) / beta * s);
    } else if (damping <= 1.0001) {
        const double k = v + omega * e;
        y = target + fade * (e + k * dt);
        v = fade * (v - omega * k * dt);
    } else {
        const double p = (v - fast * e) / (slow - fast);
        const double q = e - p;
        const double ps = p * slowFade;
        const double qf = q * fastFade;
        y = target + ps + qf;
        v = slow * ps + fast * qf;
    }
}

NodeRunner::NodeRunner(std::shared_ptr<const Program> program) : program_(std::move(program)) {
    values_.resize(static_cast<size_t>(program_->channels));
    states_.resize(static_cast<size_t>(program_->states));
    paces_.resize(static_cast<size_t>(program_->paces));
    history_.resize(static_cast<size_t>(program_->history));
    if (program_->history > 0) weightHops_.resize(program_->ops.size());
    if (program_->steady) {
        steady_.resize(values_.size());
        steadyKnobs_.resize(program_->knobs.size());
    }
    for (const Program::Op& op : program_->ops) {
        if ((op.type == NodeType::Band || op.type == NodeType::Bands) && edges_ == nullptr) edges_ = std::make_unique<Edges>();
    }
}

void NodeRunner::reset(std::uint32_t seed) {
    seed_ = seed;
    hops_ = 0;
    std::fill(values_.begin(), values_.end(), 0.0f);
    std::fill(states_.begin(), states_.end(), State{});
    std::fill(weightHops_.begin(), weightHops_.end(), 0);
    for (size_t i = 0; i < program_->outs.size(); ++i) {
        if (!program_->outs[i].steady) outs_[i] = 0.0f;
    }
}

// The band's ends are kept in spectrum points, which are even steps of pitch: a point counts by the share of it inside.
float NodeRunner::coarseBand(const Program::Op& op, State& s, float low, float high, const GeodeSoundFrame& frame, float topHz) {
    constexpr float kPoints = static_cast<float>(GEODE_SOUND_SPECTRUM_POINTS);
    if (!s.primed || s.topHz != topHz) {
        const float octaves = std::log2(topHz / 20.0f);
        const auto place = [&](float hz) { return std::clamp(std::log2(hz / 20.0f) / octaves, 0.0f, 1.0f) * kPoints; };
        s.lo = place(low);
        s.hi = place(high);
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

void NodeRunner::source(const Program::Op& op, float* y, const GeodeSoundFrame& frame, const HopTime& hop) {
    if (op.at < kDrumsSource) {
        const float* heard = reinterpret_cast<const float*>(&frame) + op.at;
        for (size_t c = 0; c < op.channels; ++c) y[c] = sane(static_cast<double>(heard[c]));
        return;
    }
    State& s = states_[op.state];
    if (hop.detail != nullptr && (hop.detail->has & sound::kDetailSplit) != 0) s.last = op.at == kDrumsSource ? hop.detail->drums : hop.detail->notes;
    y[0] = sane(static_cast<double>(s.last));
}

void NodeRunner::bands(const Program::Op& op, float* y, const GeodeSoundFrame& frame, const HopTime& hop, float topHz) {
    size_t from = 0;
    for (size_t c = 0; c < op.channels; ++c) {
        const float* ends = op.type == NodeType::Bands ? &program_->edges[static_cast<size_t>(op.at) + c] : &op.set[set::kBandLow];
        y[c] = band(op, states_[op.state + c], ends[0], ends[1], frame, hop, topHz, from);
    }
}

// `from` is the first point over the end of the band before, which this one is not under.
float NodeRunner::band(const Program::Op& op, State& s, float low, float high, const GeodeSoundFrame& frame, const HopTime& hop, float topHz, size_t& from) {
    using sound::SoundDetail;
    const BandDetect detect = static_cast<BandDetect>(op.set[set::kBandDetect]);
    const BandPart part = static_cast<BandPart>(op.set[set::kBandPart]);
    const bool absolute = static_cast<BandLevel>(op.set[set::kBandLevel]) == BandLevel::Absolute;
    const std::uint32_t needs = sound::kDetailPoints | (part != BandPart::All ? sound::kDetailSplit : 0u) | (detect == BandDetect::Pan ? sound::kDetailPan : 0u);
    if (hop.detail == nullptr || (hop.detail->has & needs) != needs) {
        // What the frame's spectrum cannot say holds.
        return absolute || needs != sound::kDetailPoints ? s.last : coarseBand(op, s, low, high, frame, topHz);
    }
    const SoundDetail& heard = *hop.detail;
    Edges& edges = *edges_;
    if (edges.fineHz != heard.fineHz || edges.topHz != heard.topHz) {
        from = 0;
        for (int i = 0; i <= SoundDetail::kPoints; ++i) {
            const size_t at = static_cast<size_t>(i);
            edges.hz[at] = SoundDetail::edgeHz(i, heard.fineHz, heard.topHz);
            edges.octave[at] = std::log2(edges.hz[at]);
        }
        edges.fineHz = heard.fineHz;
        edges.topHz = heard.topHz;
    }
    high = std::min(high, heard.topHz);
    s.last = 0.0f;
    if (high <= low) return 0.0f;  // all of it over the top of a slow track
    const float lowOctave = std::log2(low);
    const float highOctave = std::log2(high);
    float power = 0.0f;    // all the sound in the band
    float side = 0.0f;     // and which way it leans
    float loudest = 0.0f;  // the most of any point, as power
    float level = 0.0f;    // the same two of the frame's relative scale: the most, and the mean square over the octaves
    float squares = 0.0f;
    while (from < SoundDetail::kPoints && edges.hz[from + 1] <= low) ++from;
    for (size_t i = from; i < SoundDetail::kPoints; ++i) {
        if (edges.hz[i] >= high) break;
        const float inside = std::min(highOctave, edges.octave[i + 1]) - std::max(lowOctave, edges.octave[i]);
        const float point = edges.octave[i + 1] - edges.octave[i];
        if (!(inside > 0.0f) || !(point > 0.0f)) continue;
        // A band narrower than a point still hears the point in full; an end that cuts one hears its share.
        const float share = std::min(1.0f, inside / std::min(point, highOctave - lowOctave));
        const float kept = part == BandPart::All ? 1.0f : part == BandPart::Drums ? heard.drum[i] : 1.0f - heard.drum[i];
        const float p = heard.power[i] * kept;
        const float cut = (std::min(high, edges.hz[i + 1]) - std::max(low, edges.hz[i])) / (edges.hz[i + 1] - edges.hz[i]);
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

const NodeRunner::Pace& NodeRunner::paceOf(const Program::Op& op, float dt) {
    Pace& pace = paces_[op.pace];
    if (pace.dt == dt) return pace;
    pace.dt = dt;
    const double seconds = static_cast<double>(dt);
    if (op.type == NodeType::Spring) {
        pace.swing[0] = Swing(2.0 * std::numbers::pi * static_cast<double>(op.set[set::kSpringFrequency]), static_cast<double>(op.set[set::kSpringDamping]), seconds);
        return pace;
    }
    for (size_t way = 0; way < 2; ++way) {
        if (op.overshoot) {
            pace.swing[way] = Swing(static_cast<double>(op.swing[2 * way]), static_cast<double>(op.swing[2 * way + 1]), seconds);
        } else {
            pace.reach[way] = reach(dt, op.set[way == 0 ? set::kLagRise : set::kLagFall]);
        }
    }
    return pace;
}

float NodeRunner::lag(const Program::Op& op, State& s, float x, float dt, const Pace& pace) {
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
        const size_t way = s.up ? 0 : 1;
        pace.swing[way].move(s.y, s.v, static_cast<double>(x), static_cast<double>(dt));
    } else {
        const size_t way = static_cast<double>(x) > s.y ? 0 : 1;
        s.y += static_cast<double>(pace.reach[way]) * (static_cast<double>(x) - s.y);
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

void NodeRunner::envelope(const Program::Op& op, const Wires& in, float* y, float dt) {
    const bool power = op.set[set::kEnvelopeDetect] > 0.5f;
    const float width = op.set[set::kEnvelopeWidth];
    const auto sizeOf = [&](size_t c) {
        const float x = in.at(0, c);
        return power ? sane(static_cast<double>(x) * static_cast<double>(x)) : std::fabs(x);
    };
    if (op.ring == 0) {
        // Decay: at once to a higher value, then down toward the input, 90% of the way in the width. Power has no peak to
        // jump to, so it follows both ways.
        const double part = static_cast<double>(reach(dt, width));
        for (size_t c = 0; c < op.channels; ++c) {
            State& s = states_[op.state + c];
            const double to = static_cast<double>(sizeOf(c));
            if (!s.primed || (!power && to >= s.y)) {
                s.y = to;
            } else {
                s.y += part * (to - s.y);
            }
            s.primed = true;
            y[c] = sane(power ? std::sqrt(s.y) : s.y);
        }
        return;
    }
    const size_t at = now(op);
    const int hops = std::clamp(static_cast<int>(std::lround(width / dt)), 1, static_cast<int>(op.ring));
    const int heard = static_cast<int>(std::min<std::uint64_t>(hops_ + 1, static_cast<std::uint64_t>(hops)));
    for (size_t c = 0; c < op.channels; ++c) {
        float* past = &history_[static_cast<size_t>(op.at) + c * op.ring];
        past[at] = sizeOf(c);
        double sum = 0.0;
        float peak = 0.0f;
        size_t i = at;
        for (int n = 0; n < heard; ++n) {
            const float v = past[i];
            sum += static_cast<double>(v);
            peak = std::max(peak, v);
            i = (i == 0 ? op.ring : i) - 1;
        }
        y[c] = power ? sane(std::sqrt(sum / heard)) : peak;
    }
}

float NodeRunner::trigger(const Program::Op& op, State& s, float x, float dt) {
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

void NodeRunner::filter(const Program::Op& op, const Wires& in, float* y, float dt) {
    const size_t at = now(op);
    const int hops = std::clamp(static_cast<int>(std::lround(op.set[set::kFilterWidth] / dt)), 1, static_cast<int>(op.ring));
    float* rings = &history_[static_cast<size_t>(op.at)];
    float* weights = rings + static_cast<size_t>(op.channels) * op.ring;
    int& known = weightHops_[static_cast<size_t>(&op - program_->ops.data())];
    if (known != hops) {
        const bool box = op.set[set::kFilterShape] > 0.5f;
        // The newer half of a bell, three deviations in the width: only the past, so nothing is heard ahead of its time.
        for (int i = 0; i < hops; ++i) {
            const float z = 3.0f * static_cast<float>(i) / static_cast<float>(hops);
            weights[i] = box ? 1.0f : std::exp(-0.5f * z * z);
        }
        known = hops;
    }
    const int heard = static_cast<int>(std::min<std::uint64_t>(hops_ + 1, static_cast<std::uint64_t>(hops)));
    for (size_t c = 0; c < op.channels; ++c) {
        float* past = rings + c * op.ring;
        const float x = past[at] = in.at(0, c);
        double sum = 0.0;
        double weight = 0.0;
        size_t i = at;
        for (int n = 0; n < heard; ++n) {
            const double w = static_cast<double>(weights[n]);
            sum += w * static_cast<double>(past[i]);
            weight += w;
            i = (i == 0 ? op.ring : i) - 1;
        }
        const double smooth = sum / weight;
        y[c] = sane(static_cast<double>(x) + (smooth - static_cast<double>(x)) * static_cast<double>(op.set[set::kFilterEffect]));
    }
}

// Each channel after the first reads a pattern no `seed` setting names, as those stop at 65535.
void NodeRunner::noise(const Program::Op& op, float* y, float dt) {
    State& s = states_[op.state];
    if (s.primed) s.t += static_cast<double>(dt) / static_cast<double>(op.set[set::kNoisePeriod]);
    s.primed = true;
    const double cell = std::floor(s.t);
    const std::uint64_t at = static_cast<std::uint64_t>(cell);
    for (size_t c = 0; c < op.channels; ++c) {
        const std::uint32_t seed = static_cast<std::uint32_t>(op.set[set::kNoiseSeed]) | static_cast<std::uint32_t>(c) << 16;
        float v = cellValue(seed_, seed, at);
        if (op.set[set::kNoiseShape] < 0.5f) {
            const float f = static_cast<float>(s.t - cell);
            v += (cellValue(seed_, seed, at + 1) - v) * f * f * (3.0f - 2.0f * f);
        }
        y[c] = sane(static_cast<double>(v * op.set[set::kNoiseAmplitude]));
    }
}

// Its input times the hop's length, added up: a double, so an hour's small steps are not lost.
float NodeRunner::area(const Program::Op& op, State& s, float x, bool restarted, float dt) {
    if (restarted) {
        s.y = 0.0;
        return 0.0f;
    }
    s.y += static_cast<double>(x) * static_cast<double>(op.set[set::kAreaSpeed]) * static_cast<double>(dt);
    const float wrap = op.set[set::kAreaWrap];
    if (wrap > 0.0f) return looped(s.y = loop(s.y, static_cast<double>(wrap)), wrap);
    s.y = std::clamp(s.y, -static_cast<double>(kLimit), static_cast<double>(kLimit));
    return sane(s.y);
}

float NodeRunner::count(const Program::Op& op, State& s, float x, bool restarted) {
    const bool fired = crossed(s.high, x, op.set[set::kCountThreshold], op.set[set::kCountReleaseThreshold]);
    if (restarted) {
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
void NodeRunner::delayed(const Program::Op& op, const Wires& in, float* y, float dt) {
    const bool echo = op.type == NodeType::Echo;
    const long hops = std::clamp(std::lround(op.set[echo ? static_cast<int>(set::kEchoTime) : static_cast<int>(set::kDelayTime)] / dt), echo ? 1L : 0L,
                                 static_cast<long>(op.ring) - 1);
    const size_t at = now(op);
    const size_t then = before(op, at, static_cast<size_t>(hops));
    // Before the first hop there was nothing.
    const bool heard = hops_ >= static_cast<std::uint64_t>(hops);
    for (size_t c = 0; c < op.channels; ++c) {
        float* past = &history_[static_cast<size_t>(op.at) + c * op.ring];
        const float x = in.at(0, c);
        if (!echo) {
            past[at] = x;
            y[c] = heard ? past[then] : 0.0f;
            continue;
        }
        const float ago = heard ? past[then] : 0.0f;
        const float sum = sane(static_cast<double>(x) + static_cast<double>(ago) * static_cast<double>(op.set[set::kEchoFeedback]));
        // The tail ends, rather than fade for ever into numbers a processor is slow at.
        y[c] = past[at] = std::fabs(sum) < 1.0e-9f ? 0.0f : sum;
    }
}

// One ring, read at a place of its own for each channel.
void NodeRunner::spread(const Program::Op& op, float x, float* y, float dt) {
    float* past = &history_[static_cast<size_t>(op.at)];
    const size_t at = now(op);
    past[at] = x;
    for (size_t c = 0; c < op.channels; ++c) {
        const long hops = std::min(std::lround(op.set[set::kSpreadDelay] * static_cast<float>(c) / dt), static_cast<long>(op.ring) - 1);
        y[c] = hops_ >= static_cast<std::uint64_t>(hops) ? past[before(op, at, static_cast<size_t>(hops))] : 0.0f;
    }
}

float NodeRunner::wave(const Program::Op& op, State& s, bool restarted, float beatPhase, float dt) {
    const double beat = std::isfinite(beatPhase) ? static_cast<double>(beatPhase) - std::floor(static_cast<double>(beatPhase)) : 0.0;
    const double beats = static_cast<double>(op.set[set::kWaveBeats]);
    const bool timed = op.set[set::kWaveTiming] > 0.5f;
    const bool started = !s.primed || restarted;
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
    if (restarted) s.t = 0.0;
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

float NodeRunner::logic(const Program::Op& op, State& s, const Wires& in, size_t channel) {
    const LogicOp how = static_cast<LogicOp>(op.set[set::kLogicOp]);
    const auto at = [&](size_t i) { return in.at(i, channel); };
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

float NodeRunner::knob(const Program::Knob& knob, State& s, float to, float dt) {
    const double target = static_cast<double>(std::clamp(sane(static_cast<double>(to)), knob.min, knob.max));
    if (!s.primed) s.y = target;
    s.primed = true;
    s.y += static_cast<double>(reach(dt, kKnobEase)) * (target - s.y);
    return static_cast<float>(s.y);
}

// Where x stands between the least and the most it has been lately, each forgotten 90 % in `memory` seconds.
float NodeRunner::range(const Program::Op& op, State& s, float x, float dt) {
    const bool zero = static_cast<RangeFrom>(op.set[set::kRangeFrom]) == RangeFrom::Zero;
    const double v = static_cast<double>(x);
    if (!s.primed) s.y = s.v = v;
    s.primed = true;
    const double forget = static_cast<double>(reach(dt, op.set[set::kRangeMemory]));
    s.y = std::min(v, s.y + forget * (v - s.y));
    s.v = std::max(v, s.v + forget * (v - s.v));
    const double low = zero ? 0.0 : s.y;
    return static_cast<float>(std::clamp((v - low) / std::max(s.v - low, static_cast<double>(op.set[set::kRangeLeast])), 0.0, 1.0));
}

float NodeRunner::spring(const Program::Op& op, State& s, float x, float dt, const Swing& swing) {
    if (op.swing[0] > 0.0f) {
        // Pushed: by as much as the input went further from 0 since the last hop, so a hit pushes by its
        // strength, a slower rise by the same in all, and one that holds or falls does not.
        const float from = (x > 0.0f) == (s.last > 0.0f) ? s.last : 0.0f;
        if (std::fabs(x) > std::fabs(from)) s.v += (static_cast<double>(x) - static_cast<double>(from)) * static_cast<double>(op.swing[0]);
        s.last = x;
        swing.move(s.y, s.v, 0.0, static_cast<double>(dt));
    } else if (!s.primed) {
        s.y = static_cast<double>(x);
        s.primed = true;
    } else {
        swing.move(s.y, s.v, static_cast<double>(x), static_cast<double>(dt));
    }
    return sane(s.y);
}

void NodeRunner::stateless(const Program::Op& op, float* values) const {
    const Wires in{values, op};
    float* y = values + op.first;
    const auto each = [&](const auto& of) {
        for (size_t c = 0; c < op.channels; ++c) y[c] = of(in.at(0, c));
    };
    switch (op.type) {
        case NodeType::Constant: y[0] = op.set[set::kConstantValue]; break;
        case NodeType::Math:
            for (size_t c = 0; c < op.channels; ++c) y[c] = math(op, [&](int i) { return static_cast<double>(in.at(static_cast<size_t>(i), c)); });
            break;
        case NodeType::Remap: each([&](float x) { return remap(op, x); }); break;
        case NodeType::Function: each([&](float x) { return function(op, x); }); break;
        case NodeType::Curve: {
            const Program::Curve& curve = program_->curves[static_cast<size_t>(op.at)];
            each([&](float x) { return lookup(curve, static_cast<CurveShape>(op.set[set::kCurveShape]), x); });
            break;
        }
        case NodeType::Limit: each([&](float x) { return limit(op, x); }); break;
        case NodeType::Switch:
        case NodeType::Blend:
            for (size_t c = 0; c < op.channels; ++c) y[c] = choose(op, in.at(0, c), [&](size_t i) { return in.at(i + 1, c); });
            break;
        // Here only for settle(): one that remembers nothing.
        case NodeType::Logic:
            for (size_t c = 0; c < op.channels; ++c) {
                State none;
                y[c] = logic(op, none, in, c);
            }
            break;
        case NodeType::Merge:
            for (size_t i = 0; i < op.inputs; ++i) y = std::copy_n(values + op.from[i], program_->ops[op.in[i]].channels, y);
            break;
        case NodeType::Select: std::copy_n(values + op.from[0] + static_cast<size_t>(op.set[set::kSelectFirst]), op.channels, y); break;
        case NodeType::Combine: y[0] = combine(static_cast<CombineOp>(op.set[set::kCombineOp]), {values + op.from[0], program_->ops[op.in[0]].channels}); break;
        case NodeType::Out: each([](float x) { return x; }); break;
        default: break;
    }
}

void NodeRunner::settle(float dt, const KnobValues* knobs) {
    const Program& program = *program_;
    if (!program.steady) return;
    if (!std::isfinite(dt)) dt = 0.0f;
    for (const Program::Op& op : program.ops) {
        if (!op.steady) continue;
        if (op.type == NodeType::Knob) {
            const size_t at = static_cast<size_t>(op.at);
            steady_[op.first] = knob(program.knobs[at], steadyKnobs_[at], knobs != nullptr ? (*knobs)[at] : program.knobs[at].fallback, dt);
        } else {
            stateless(op, steady_.data());
        }
    }
    for (size_t i = 0; i < program.outs.size(); ++i) {
        if (program.outs[i].steady) outs_[i] = steady_[program.ops[static_cast<size_t>(program.outs[i].op)].first];
    }
}

void NodeRunner::step(const GeodeSoundFrame& frame, const HopTime& hop, const KnobValues* knobs) {
    if (!(hop.seconds > 0.0f) || !std::isfinite(hop.seconds)) return;
    const Program& program = *program_;
    const float dt = hop.seconds;
    const float topHz = std::isfinite(hop.topHz) ? std::clamp(hop.topHz, 40.0f, 20000.0f) : 20000.0f;
    for (const Program::Op& op : program.ops) {
        if (!op.heard) continue;
        const Wires in{values_.data(), op};
        float* y = values_.data() + op.first;
        State* states = states_.data() + op.state;
        // Each channel with a state of its own.
        const auto each = [&](const auto& of) {
            for (size_t c = 0; c < op.channels; ++c) y[c] = of(states[c], in.at(0, c), c);
        };
        switch (op.type) {
            case NodeType::Source: source(op, y, frame, hop); break;
            case NodeType::Band:
            case NodeType::Bands: bands(op, y, frame, hop, topHz); break;
            case NodeType::Channel:
                // What it last heard stands through a hop that came without.
                if (hop.detail != nullptr && (hop.detail->has & sound::kDetailMusic) != 0) {
                    for (size_t c = 0; c < op.channels; ++c) y[c] = sane(static_cast<double>(hop.detail->music[static_cast<size_t>(op.at) + c]));
                }
                break;
            case NodeType::Range: each([&](State& s, float x, size_t) { return range(op, s, x, dt); }); break;
            case NodeType::Lag: {
                const Pace& pace = paceOf(op, dt);
                each([&](State& s, float x, size_t) { return lag(op, s, x, dt, pace); });
                break;
            }
            case NodeType::Envelope: envelope(op, in, y, dt); break;
            case NodeType::Trigger: each([&](State& s, float x, size_t) { return trigger(op, s, x, dt); }); break;
            case NodeType::Slope:
                each([&](State& s, float x, size_t) {
                    const float before = std::exchange(s.last, x);
                    return std::exchange(s.primed, true) ? sane((static_cast<double>(x) - static_cast<double>(before)) / static_cast<double>(dt)) : 0.0f;
                });
                break;
            case NodeType::Filter: filter(op, in, y, dt); break;
            case NodeType::Hold:
                each([&](State& s, float x, size_t c) {
                    if (crossed(s.high, in.at(1, c), op.set[set::kHoldThreshold], op.set[set::kHoldReleaseThreshold])) s.last = x;
                    return s.last;
                });
                break;
            case NodeType::Spring: {
                const Swing& swing = paceOf(op, dt).swing[0];
                each([&](State& s, float x, size_t) { return spring(op, s, x, dt, swing); });
                break;
            }
            case NodeType::Noise: noise(op, y, dt); break;
            case NodeType::Area: each([&](State& s, float x, size_t c) { return area(op, s, x, in.restarts(1, c), dt); }); break;
            case NodeType::Count: each([&](State& s, float x, size_t c) { return count(op, s, x, in.restarts(1, c)); }); break;
            case NodeType::Delay:
            case NodeType::Echo: delayed(op, in, y, dt); break;
            case NodeType::Spread: spread(op, in.at(0, 0), y, dt); break;
            case NodeType::Wave:
                for (size_t c = 0; c < op.channels; ++c) y[c] = wave(op, states[c], in.restarts(0, c), frame.beatPhase, dt);
                break;
            case NodeType::Logic:
                for (size_t c = 0; c < op.channels; ++c) y[c] = logic(op, states[c], in, c);
                break;
            case NodeType::Knob: {
                const Program::Knob& turned = program.knobs[static_cast<size_t>(op.at)];
                y[0] = knob(turned, states[0], knobs != nullptr ? (*knobs)[static_cast<size_t>(op.at)] : turned.fallback, dt);
                break;
            }
            default: stateless(op, values_.data()); break;
        }
    }
    for (size_t i = 0; i < program.outs.size(); ++i) {
        const Program::Out& out = program.outs[i];
        if (out.steady) continue;
        const Program::Op& op = program.ops[static_cast<size_t>(out.op)];
        const float x = values_[op.first];
        if (!out.target.light || op.channels > 1) {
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
