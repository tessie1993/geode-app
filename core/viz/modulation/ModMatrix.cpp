#include "viz/modulation/ModMatrix.hpp"

#include <algorithm>
#include <atomic>
#include <cmath>
#include <vector>

#include "viz/modulation/Slew.hpp"
#include "viz/modulation/VisualSafety.hpp"

namespace geode::viz::modmatrix {

namespace {

constexpr float kTau = 6.2831853f;
constexpr float kLockConf = 0.35f;
constexpr float kGridPullSeconds = 0.2f;
// A row on a light parameter: its LFO turns no faster than the flash limit and is averaged over this long, and an
// envelope or a sound on it rises and falls no faster than a reaction route's floors.
constexpr float kLightTau = 1.0f / (kTau * safety::kWcagFlashesPerSecond);
constexpr float kLightAttack = 0.08f;
constexpr float kLightRelease = 0.35f;
constexpr int kSmoothTaps = 32;
constexpr float kTrackSeconds = 0.125f;
constexpr float kMaxDt = 0.1f;

float bend(float t, float curve) {
    t = std::clamp(t, 0.0f, 1.0f);
    const float c = std::clamp(curve, -1.0f, 1.0f);
    if (c == 0.0f) return t;
    const float k = std::pow(8.0f, std::fabs(c));
    return c > 0.0f ? 1.0f - std::pow(1.0f - t, k) : std::pow(t, k);
}

float feelBeats(const LfoConfig& c) {
    const float b = std::clamp(c.beats, 0.0625f, 32.0f);
    switch (c.feel) {
        case BeatFeel::Straight: return b;
        case BeatFeel::Triplet: return b * (2.0f / 3.0f);
        case BeatFeel::Dotted: return b * 1.5f;
    }
    return b;
}

bool soundSource(int index) { return index >= 0 && index < kReactSourceCount; }

bool swingsBothWays(ReactSource s) {
    return s == ReactSource::StereoPan || s == ReactSource::Interval || s == ReactSource::MelodyContour;
}

// One attractor run, stepped once: a chaos LFO reads it at its cycle position, so it has no history of its own.
// A cycle is about one loop of the attractor.
struct Orbit {
    std::vector<float> x;
    int perCycle;
};

Orbit integrate(bool lorenz) {
    const float h = lorenz ? 0.01f : 0.05f;
    Orbit o{std::vector<float>(lorenz ? 8192 : 16384), lorenz ? 75 : 120};
    std::array<float, 3> s{0.1f, 0.0f, 0.0f};
    auto slope = [lorenz](const std::array<float, 3>& v) -> std::array<float, 3> {
        if (lorenz) return {10.0f * (v[1] - v[0]), v[0] * (28.0f - v[2]) - v[1], v[0] * v[1] - (8.0f / 3.0f) * v[2]};
        return {-v[1] - v[2], v[0] + 0.2f * v[1], 0.2f + v[2] * (v[0] - 5.7f)};
    };
    auto step = [&] {
        const auto a = slope(s);
        const std::array<float, 3> mid{s[0] + 0.5f * h * a[0], s[1] + 0.5f * h * a[1], s[2] + 0.5f * h * a[2]};
        const auto b = slope(mid);
        for (size_t j = 0; j < 3; ++j) s[j] += h * b[j];
    };
    for (int i = 0; i < 2000; ++i) step();  // onto the attractor
    for (float& out : o.x) {
        out = std::clamp(lorenz ? 0.5f + s[0] / 40.0f : (s[0] + 10.0f) / 22.0f, 0.0f, 1.0f);
        step();
    }
    return o;
}

float chaosAt(bool lorenz, double cycles, std::uint32_t offset) {
    static const Orbit kLorenz = integrate(true);
    static const Orbit kRossler = integrate(false);
    const Orbit& o = lorenz ? kLorenz : kRossler;
    const double n = static_cast<double>(o.x.size());
    double at = std::fmod(cycles * o.perCycle + static_cast<double>(offset % o.x.size()), n);
    if (at < 0.0) at += n;
    auto read = [&o](double p) {
        const size_t i = static_cast<size_t>(p) % o.x.size();
        const float w = static_cast<float>(p - std::floor(p));
        return o.x[i] + (o.x[(i + 1) % o.x.size()] - o.x[i]) * w;
    };
    // The run's end fades into its start, so the loop has no seam.
    constexpr double kSeam = 256.0;
    if (at < n - kSeam) return read(at);
    const float w = static_cast<float>((at - (n - kSeam)) / kSeam);
    return read(at) * (1.0f - w) + read(at - (n - kSeam)) * w;
}

}  // namespace

LfoShape LfoShape::preset(ShapePreset p) {
    LfoShape s;
    auto add = [&s](float x, float y, float curve = 0.0f) { s.points[static_cast<size_t>(s.count++)] = {x, y, curve}; };
    switch (p) {
        case ShapePreset::Triangle: add(0.0f, 0.0f); add(0.5f, 1.0f); add(1.0f, 0.0f); break;
        case ShapePreset::Sine:
            for (int i = 0; i < kMaxPoints; ++i) {
                const float x = static_cast<float>(i) / static_cast<float>(kMaxPoints - 1);
                add(x, 0.5f - 0.5f * std::cos(x * kTau));
            }
            break;
        case ShapePreset::SawDown: add(0.0f, 1.0f); add(1.0f, 0.0f); break;
        case ShapePreset::SawUp: add(0.0f, 0.0f); add(1.0f, 1.0f); break;
        case ShapePreset::Square: add(0.0f, 1.0f); add(0.5f, 1.0f); add(0.5f, 0.0f); add(1.0f, 0.0f); break;
        case ShapePreset::ExpDown: add(0.0f, 1.0f, 0.7f); add(1.0f, 0.0f); break;
    }
    return s;
}

void LfoShape::normalize() {
    count = std::clamp(count, 0, kMaxPoints);
    if (count < 2) {
        *this = preset(ShapePreset::Triangle);
        return;
    }
    for (int i = 0; i < count; ++i) {
        ShapePoint& p = points[static_cast<size_t>(i)];
        p.x = std::isfinite(p.x) ? std::clamp(p.x, 0.0f, 1.0f) : 0.0f;
        p.y = std::isfinite(p.y) ? std::clamp(p.y, 0.0f, 1.0f) : 0.0f;
        p.curve = std::isfinite(p.curve) ? std::clamp(p.curve, -1.0f, 1.0f) : 0.0f;
    }
    std::stable_sort(points.begin(), points.begin() + count, [](const ShapePoint& a, const ShapePoint& b) { return a.x < b.x; });
    points[0].x = 0.0f;
    points[static_cast<size_t>(count - 1)].x = 1.0f;
}

float LfoShape::at(float phase) const {
    if (count < 1) return 0.0f;
    const float ph = std::clamp(phase, 0.0f, 1.0f);
    int i = 0;
    while (i + 1 < count && points[static_cast<size_t>(i + 1)].x <= ph) ++i;
    const ShapePoint& a = points[static_cast<size_t>(i)];
    if (i + 1 >= count) return a.y;
    const ShapePoint& b = points[static_cast<size_t>(i + 1)];
    const float w = b.x - a.x;
    if (w <= 1e-6f) return b.y;
    return a.y + (b.y - a.y) * bend((ph - a.x) / w, a.curve);
}

namespace {
constexpr int kLiveValues = 2 * kLfos + kEnvs;
std::array<std::atomic<float>, kLiveValues> gLive{};
}  // namespace

void publishLive(const Engine& engine) {
    for (int i = 0; i < kLfos; ++i) {
        gLive[static_cast<size_t>(i)].store(engine.lfoPhase(i), std::memory_order_relaxed);
        gLive[static_cast<size_t>(kLfos + i)].store(engine.lfoValue(i), std::memory_order_relaxed);
    }
    for (int i = 0; i < kEnvs; ++i) gLive[static_cast<size_t>(2 * kLfos + i)].store(engine.envValue(i), std::memory_order_relaxed);
}

Live live() {
    Live out;
    for (int i = 0; i < kLfos; ++i) {
        out.lfoPhase[static_cast<size_t>(i)] = gLive[static_cast<size_t>(i)].load(std::memory_order_relaxed);
        out.lfoValue[static_cast<size_t>(i)] = gLive[static_cast<size_t>(kLfos + i)].load(std::memory_order_relaxed);
    }
    for (int i = 0; i < kEnvs; ++i) out.envValue[static_cast<size_t>(i)] = gLive[static_cast<size_t>(2 * kLfos + i)].load(std::memory_order_relaxed);
    return out;
}

int Document::mapped(Source s) const {
    int n = 0;
    for (const Row& r : rows) {
        if (r.on && r.dest != LfoTarget::None && (r.source == s || r.aux == s)) ++n;
    }
    return n;
}

int Document::rowCount() const {
    int n = 0;
    while (n < kRows && rows[static_cast<size_t>(n)].source.kind != SourceKind::None) ++n;
    return n;
}

void Engine::reset() {
    lfo_ = {};
    env_ = {};
    rowOut_ = {};
}

float Engine::held(int i, std::uint32_t cycle, std::uint32_t playSeed) const {
    std::uint32_t h = doc.seed ^ (playSeed * 0x9E3779B1u) ^ (static_cast<std::uint32_t>(i + 1) * 0x85EBCA6Bu) ^ (cycle * 0xC2B2AE35u);
    h ^= h >> 16;
    h *= 0x7FEB352Du;
    h ^= h >> 15;
    h *= 0x846CA68Bu;
    h ^= h >> 16;
    return static_cast<float>(h >> 8) / 16777216.0f;
}

float Engine::raw(int i, double cycles, std::uint32_t base, std::uint32_t playSeed) const {
    const LfoConfig& c = doc.lfos[static_cast<size_t>(i)];
    const double offset = std::clamp(std::isfinite(c.phase) ? c.phase : 0.0f, 0.0f, 1.0f);
    double total = cycles + offset;
    if (c.mode == LfoMode::OneShot) total = std::clamp(total, 0.0, 1.0);
    const double whole = std::floor(total);
    float ph = static_cast<float>(total - whole);
    if (c.mode == LfoMode::OneShot && total >= 1.0) ph = 1.0f;
    const std::uint32_t cycle = base + static_cast<std::uint32_t>(static_cast<std::int64_t>(std::fmod(whole, 4294967296.0)));
    switch (c.kind) {
        case LfoKind::Shape: return c.shape.at(ph);
        case LfoKind::SampleHold: return held(i, cycle, playSeed);
        case LfoKind::RandomSmooth: {
            const float from = held(i, cycle, playSeed);
            return from + (held(i, cycle + 1, playSeed) - from) * (ph * ph * (3.0f - 2.0f * ph));
        }
        case LfoKind::Lorenz:
        case LfoKind::Rossler:
            return chaosAt(c.kind == LfoKind::Lorenz, total, static_cast<std::uint32_t>(held(i, 0, playSeed) * 16777216.0f));
    }
    return 0.0f;
}

void Engine::tickLfo(int i, float dt, const GeodeSoundFrame& sound, const ReactSignals& signals, const Clock& clock, float push) {
    const LfoConfig& c = doc.lfos[static_cast<size_t>(i)];
    LfoState& s = lfo_[static_cast<size_t>(i)];
    const bool positioned = clock.songSeconds >= 0.0 && std::isfinite(clock.songSeconds);
    if (!s.started) {
        s = {};
        s.started = true;
    }
    // A position behind the last trigger is a seek back: that trigger has not happened.
    if (positioned && s.hit >= 0.0 && clock.songSeconds < s.hit - 0.05) s.hit = -1.0;
    const bool restarts = c.mode != LfoMode::Free;
    if (restarts && soundSource(c.trigger) && signals.hit(static_cast<ReactSource>(c.trigger))) {
        s.hit = positioned ? clock.songSeconds : 0.0;
        s.age = 0.0;
        s.plain = {};
        s.slow = {};
        ++s.hits;
    }
    const bool triggered = restarts && s.hit >= 0.0;
    const double delay = std::max(c.delay, 0.0f);
    const double elapsed = !positioned ? s.age : triggered ? clock.songSeconds - s.hit : clock.songSeconds;
    const bool waiting = elapsed < delay;
    s.fade = waiting ? 0.0f
             : c.rise > 1e-4f ? static_cast<float>(std::clamp((elapsed - delay) / c.rise, 0.0, 1.0))
                              : 1.0f;
    s.age = std::min(s.age + dt, 1.0e6);
    // A trigger's identity, so each restart draws its own random values: its song position to a quarter second.
    const std::uint32_t base = !triggered ? 0u
                               : positioned ? static_cast<std::uint32_t>(std::fmod(std::floor(s.hit * 4.0 + 0.5), 4294967296.0))
                                            : s.hits;
    const bool resting = c.mode == LfoMode::OneShot && s.hit < 0.0;
    const double beat = static_cast<double>(sound.beatCount) + sound.beatPhase;
    const bool tempo = c.sync && sound.bpm > 0.0f && std::isfinite(sound.bpm);
    const bool locked = tempo && !restarts && !waiting && sound.beatConf >= kLockConf && std::isfinite(beat);

    // Where `track` stands this frame, in cycles, at a rate no faster than `maxHz`.
    auto advance = [&](Track& track, float maxHz, double& rate) {
        double len = feelBeats(c);
        double hz = std::clamp(std::isfinite(c.hz) ? c.hz : 1.0f, kMinHz, kMaxHz);
        if (tempo) {
            // A held-back synced LFO stays on the grid: it takes twice as long, not some other rate.
            while (sound.bpm / 60.0 / len > maxHz) len *= 2.0;
            if (locked || restarts || !positioned) hz = sound.bpm / 60.0 / len;
        }
        rate = std::min(hz, static_cast<double>(maxHz));
        double cycles = positioned ? std::max(elapsed - delay, 0.0) * rate : track.run + (waiting ? 0.0 : rate * dt);
        if (locked) cycles = beat / len;
        if (track.seen && track.locked != locked) {
            const double d = track.last - cycles;
            track.ease = d - std::round(d);
        }
        track.ease *= std::exp(-dt / kGridPullSeconds);
        track.locked = locked;
        track.seen = true;
        track.run = cycles;
        track.last = cycles + track.ease;
        return track.last + push;
    };
    // The average of the recent past, weighted to now: no slew state, so it reads the same however it got here.
    auto read = [&](double cycles, double rate, float tau) {
        if (!(tau > 1e-4f)) return raw(i, cycles, base, clock.playSeed);
        const float step = 4.0f * tau / kSmoothTaps;
        float sum = 0.0f;
        float weights = 0.0f;
        for (int k = 0; k < kSmoothTaps; ++k) {
            const float w = std::exp(-static_cast<float>(k) * step / tau);
            const double at = cycles - k * step * rate;
            sum += w * raw(i, restarts && triggered ? std::max(at, 0.0) : at, base, clock.playSeed);
            weights += w;
        }
        return sum / weights;
    };

    double rate = 0.0;
    double slowRate = 0.0;
    double cycles = advance(s.plain, kMaxHz, rate);
    double slow = advance(s.slow, safety::kWcagFlashesPerSecond, slowRate);
    if (resting) cycles = slow = 1.0;
    const float smooth = std::clamp(std::isfinite(c.smooth) ? c.smooth : 0.0f, 0.0f, 2.0f);
    s.out = read(cycles, rate, smooth);
    s.light = read(slow, slowRate, std::max(smooth, kLightTau));
    const double offset = std::clamp(std::isfinite(c.phase) ? c.phase : 0.0f, 0.0f, 1.0f);
    if (c.mode == LfoMode::OneShot) {
        s.phase = static_cast<float>(std::clamp(cycles + offset, 0.0, 1.0));
    } else {
        // The playhead leaves the start offset out: it is part of the shape the editor draws.
        s.phase = static_cast<float>(cycles - std::floor(cycles));
    }
}

void Engine::tickEnv(int i, float dt, const GeodeSoundFrame& sound, const ReactSignals& signals) {
    const EnvConfig& c = doc.envs[static_cast<size_t>(i)];
    EnvState& s = env_[static_cast<size_t>(i)];
    const float thr = std::clamp(c.threshold, 0.01f, 1.0f);
    bool fire = false;
    float peak = 1.0f;
    float energy = 0.0f;
    bool holds = false;
    if (soundSource(c.trigger)) {
        const auto src = static_cast<ReactSource>(c.trigger);
        if (ReactSignals::isTrigger(src)) {
            fire = signals.hit(src);
            s.gate = false;
            // A note start carries its strength; the other triggers fire at full.
            if (src == ReactSource::Onset && std::isfinite(sound.onset) && sound.onset > 0.0f) {
                peak = std::min(sound.onset, 1.0f);
            }
        } else {
            const float v = signals.value(src);
            const bool open = s.gate ? v > 0.8f * thr : v > thr;
            fire = open && !s.gate;
            s.gate = open;
            energy = v;
            holds = open;
        }
    } else {
        s.gate = false;
    }
    if (soundSource(c.gate)) {
        const float v = signals.value(static_cast<ReactSource>(c.gate));
        energy = std::isfinite(v) ? v : 0.0f;
        holds = energy >= 0.85f * thr;
    }
    if (fire && !c.retrigger && s.stage != Stage::Idle && s.stage != Stage::Release) fire = false;
    if (fire) {
        s.stage = Stage::Attack;
        s.t = 0.0f;
        s.from = s.level;
        s.peak = std::max(peak, s.level);
    } else {
        // The frame a hit lands on is the envelope's time 0, whatever the frame's length.
        s.t += dt;
    }
    const float tracked = c.track ? std::clamp(energy / thr, 0.0f, 1.0f) : 1.0f;
    const float sustain = std::clamp(c.sustain, 0.0f, 1.0f) * tracked * s.peak;
    // A stage of no length passes in the same frame; five stages, so five turns at most.
    for (int turn = 0; turn < 5; ++turn) {
        const auto progress = [&s](float seconds) { return seconds > 1e-4f ? s.t / seconds : 1.0f; };
        // The time past a stage's end is the next stage's start, so a stage lasts as long at any frame rate.
        const auto next = [&s](Stage stage, float seconds) {
            s.stage = stage;
            s.t = seconds > 1e-4f ? std::max(s.t - seconds, 0.0f) : s.t;
        };
        if (s.stage == Stage::Attack) {
            const float x = progress(c.attack);
            s.level = s.from + (s.peak - s.from) * bend(x, c.attackCurve);
            if (x < 1.0f) break;
            next(Stage::Hold, c.attack);
        } else if (s.stage == Stage::Hold) {
            s.level = s.peak;
            if (progress(c.hold) < 1.0f) break;
            next(Stage::Decay, c.hold);
        } else if (s.stage == Stage::Decay) {
            const float x = progress(c.decay);
            s.level = s.peak + (sustain - s.peak) * bend(x, c.decayCurve);
            if (x < 1.0f) break;
            s.level = sustain;
            next(Stage::Sustain, c.decay);
        } else if (s.stage == Stage::Sustain) {
            if (holds) {
                s.level = c.track ? slew::step(s.level, sustain, dt, kTrackSeconds) : sustain;
                break;
            }
            s.from = s.level;
            next(Stage::Release, s.t);
        } else if (s.stage == Stage::Release) {
            const float x = progress(c.release);
            s.level = s.from * (1.0f - bend(x, c.releaseCurve));
            if (x < 1.0f) break;
            s.level = 0.0f;
            next(Stage::Idle, c.release);
        } else {
            s.level = 0.0f;
            break;
        }
    }
}

void Engine::read(Source src, bool light, const ReactSignals& signals, float& uni, float& fade) const {
    uni = 0.0f;
    fade = 1.0f;
    switch (src.kind) {
        case SourceKind::None: break;
        case SourceKind::Lfo:
            if (src.index >= 0 && src.index < kLfos) {
                const LfoState& s = lfo_[static_cast<size_t>(src.index)];
                uni = light ? s.light : s.out;
                fade = s.fade;
            }
            break;
        case SourceKind::Env:
            if (src.index >= 0 && src.index < kEnvs) uni = env_[static_cast<size_t>(src.index)].level;
            break;
        case SourceKind::Sound:
            if (soundSource(src.index)) {
                const auto s = static_cast<ReactSource>(src.index);
                const float v = signals.value(s);
                if (std::isfinite(v)) uni = std::clamp(swingsBothWays(s) ? 0.5f + 0.5f * v : v, 0.0f, 1.0f);
            }
            break;
    }
}

float Engine::contribution(const Row& r, bool light, float amount, const ReactSignals& signals) const {
    float u = 0.0f;
    float fade = 1.0f;
    read(r.source, light, signals, u, fade);
    float v = shape(r.bipolar ? 2.0f * u - 1.0f : u, r.curve) * fade * amount;
    if (r.aux.kind != SourceKind::None) {
        float a = 0.0f;
        float aFade = 1.0f;
        read(r.aux, light, signals, a, aFade);
        a *= aFade;
        v *= r.auxInvert ? 1.0f - a : a;
    }
    return v;
}

void Engine::tick(float dt, const GeodeSoundFrame& sound, const ReactSignals& signals, const Clock& clock) {
    dt = std::isfinite(dt) ? std::clamp(dt, 0.0f, kMaxDt) : 0.0f;
    // Only sources a live row reads run; the editor's playhead runs through a row with no destination yet.
    std::array<bool, kLfos> lfoUsed{};
    std::array<bool, kEnvs> envUsed{};
    for (const Row& r : doc.rows) {
        if (!r.on) continue;
        for (const Source& s : {r.source, r.aux}) {
            if (s.kind == SourceKind::Lfo && s.index >= 0 && s.index < kLfos) lfoUsed[static_cast<size_t>(s.index)] = true;
            if (s.kind == SourceKind::Env && s.index >= 0 && s.index < kEnvs) envUsed[static_cast<size_t>(s.index)] = true;
        }
    }
    for (int i = 0; i < kEnvs; ++i) {
        if (envUsed[static_cast<size_t>(i)]) tickEnv(i, dt, sound, signals); else env_[static_cast<size_t>(i)] = {};
    }
    // The chained destinations (the first three LFOs' speed and amount). An LFO steers only a later one, so the order
    // below has every source it reads already stepped.
    std::array<float, kLfos> push{};
    std::array<float, kLfos> depth{};
    for (int i = 0; i < kLfos; ++i) {
        for (const Row& r : doc.rows) {
            ModChain chain{};
            if (!r.on || !chainOf(r.dest, chain) || chain.slot != i || r.source.kind == SourceKind::None) continue;
            if (r.source.kind == SourceKind::Lfo && r.source.index >= i) continue;
            const float v = contribution(r, false, std::clamp(r.amount, -kMaxAmount, kMaxAmount), signals);
            // Speed is a push along the cycle, not a change of rate: an added rate would have to be summed frame by frame.
            (chain.field == ModChainField::Rate ? push : depth)[static_cast<size_t>(i)] += v;
        }
        if (lfoUsed[static_cast<size_t>(i)]) {
            tickLfo(i, dt, sound, signals, clock, push[static_cast<size_t>(i)]);
        } else {
            lfo_[static_cast<size_t>(i)] = {};
        }
    }
    for (int i = 0; i < kRows; ++i) {
        const Row& r = doc.rows[static_cast<size_t>(i)];
        float& out = rowOut_[static_cast<size_t>(i)];
        if (!r.on || r.dest == LfoTarget::None || r.source.kind == SourceKind::None) {
            out = 0.0f;
            continue;
        }
        const bool light = isLuminanceTarget(r.dest) || r.dest == LfoTarget::Macro;
        float amount = std::clamp(r.amount, -kMaxAmount, kMaxAmount);
        if (r.source.kind == SourceKind::Lfo && r.source.index >= 0 && r.source.index < kLfos) {
            const float add = depth[static_cast<size_t>(r.source.index)];
            if (add != 0.0f) amount = std::copysign(std::clamp(std::fabs(amount) + add, 0.0f, LfoEngine::kMaxModulatedDepth), amount);
        }
        const float v = contribution(r, light, amount, signals);
        // A light row on an LFO is already held to the flash rate by the LFO it reads.
        const bool slewed = light && r.source.kind != SourceKind::Lfo;
        out = slewed ? slew::step(out, v, dt, std::fabs(v) > std::fabs(out) ? kLightAttack : kLightRelease) : v;
    }
}

void Engine::apply(SceneParams& p) const {
    for (int i = 0; i < kRows; ++i) {
        const Row& r = doc.rows[static_cast<size_t>(i)];
        if (!r.on || r.dest == LfoTarget::None || r.dest == LfoTarget::Macro) continue;
        applyLfoTargetInPlace(p, r.dest, rowOut_[static_cast<size_t>(i)]);
    }
}

float Engine::knobOffset(int knob) const {
    float sum = 0.0f;
    for (int i = 0; i < kRows; ++i) {
        const Row& r = doc.rows[static_cast<size_t>(i)];
        if (r.on && r.dest == LfoTarget::Macro && r.knob == knob) sum += rowOut_[static_cast<size_t>(i)];
    }
    return sum;
}

}  // namespace geode::viz::modmatrix
