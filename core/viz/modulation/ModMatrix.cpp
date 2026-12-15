#include "viz/modulation/ModMatrix.hpp"

#include <algorithm>
#include <cmath>

#include "viz/modulation/Slew.hpp"
#include "viz/modulation/VisualSafety.hpp"

namespace geode::viz::modmatrix {

namespace {

constexpr float kTau = 6.2831853f;
constexpr float kLockConf = 0.35f;
constexpr float kGridPullSeconds = 0.2f;
// A row on a light parameter is low-passed at the flash limit, whatever its source's rate.
constexpr float kLightTau = 1.0f / (kTau * safety::kWcagFlashesPerSecond);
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

int Document::mapped(Source s) const {
    int n = 0;
    for (const Row& r : rows) {
        if (r.on && r.dest != LfoTarget::None && (r.source == s || r.aux == s)) ++n;
    }
    return n;
}

void Engine::reset() {
    lfo_ = {};
    env_ = {};
    rowOut_ = {};
    rowSeen_ = {};
}

float Engine::cyclesPerSecond(const LfoConfig& c, const GeodeSoundFrame& sound) const {
    if (c.sync && sound.bpm > 0.0f && std::isfinite(sound.bpm)) return sound.bpm / 60.0f / feelBeats(c);
    return std::clamp(std::isfinite(c.hz) ? c.hz : 1.0f, kMinHz, kMaxHz);
}

float Engine::held(int i, std::uint32_t cycle) const {
    std::uint32_t h = doc.seed ^ (static_cast<std::uint32_t>(i + 1) * 0x85EBCA6Bu) ^ (cycle * 0xC2B2AE35u);
    h ^= h >> 16;
    h *= 0x7FEB352Du;
    h ^= h >> 15;
    h *= 0x846CA68Bu;
    h ^= h >> 16;
    return static_cast<float>(h >> 8) / 16777216.0f;
}

float Engine::chaos(LfoState& s, LfoKind kind, float cycles) const {
    const bool lorenz = kind == LfoKind::Lorenz;
    // One "cycle" of the rate is about one loop of the attractor.
    const float maxStep = lorenz ? 0.01f : 0.05f;
    constexpr int kMaxSteps = 64;
    const float span = std::min(cycles * (lorenz ? 0.75f : 6.0f), maxStep * static_cast<float>(kMaxSteps));
    const int n = std::clamp(static_cast<int>(std::ceil(span / maxStep)), 1, kMaxSteps);
    const float h = span / static_cast<float>(n);
    auto slope = [lorenz](const std::array<float, 3>& v) -> std::array<float, 3> {
        if (lorenz) return {10.0f * (v[1] - v[0]), v[0] * (28.0f - v[2]) - v[1], v[0] * v[1] - (8.0f / 3.0f) * v[2]};
        return {-v[1] - v[2], v[0] + 0.2f * v[1], 0.2f + v[2] * (v[0] - 5.7f)};
    };
    for (int k = 0; k < n; ++k) {
        const auto a = slope(s.chaos);
        const std::array<float, 3> mid{s.chaos[0] + 0.5f * h * a[0], s.chaos[1] + 0.5f * h * a[1], s.chaos[2] + 0.5f * h * a[2]};
        const auto b = slope(mid);
        for (size_t j = 0; j < 3; ++j) s.chaos[j] += h * b[j];
    }
    if (!std::isfinite(s.chaos[0]) || !std::isfinite(s.chaos[1]) || !std::isfinite(s.chaos[2]) || std::fabs(s.chaos[0]) > 100.0f) {
        s.chaos = {0.1f, 0.0f, 0.0f};
    }
    return std::clamp(lorenz ? 0.5f + s.chaos[0] / 40.0f : (s.chaos[0] + 10.0f) / 22.0f, 0.0f, 1.0f);
}

void Engine::tickLfo(int i, float dt, const GeodeSoundFrame& sound, const ReactSignals& signals) {
    const LfoConfig& c = doc.lfos[static_cast<size_t>(i)];
    LfoState& s = lfo_[static_cast<size_t>(i)];
    const bool first = !s.started;
    if (first) {
        s.started = true;
        s.age = 0.0f;
        s.phase = 0.0f;
        s.done = c.mode == LfoMode::OneShot;
    }
    if (c.mode != LfoMode::Free && soundSource(c.trigger) && signals.hit(static_cast<ReactSource>(c.trigger))) {
        s.phase = 0.0f;
        s.age = 0.0f;
        s.done = false;
        ++s.cycle;
    }
    const float delay = std::max(c.delay, 0.0f);
    const bool waiting = s.age < delay;
    s.fade = waiting ? 0.0f : c.rise > 1e-4f ? std::clamp((s.age - delay) / c.rise, 0.0f, 1.0f) : 1.0f;
    s.age = std::min(s.age + dt, 1.0e6f);

    const float turn = waiting ? 0.0f : cyclesPerSecond(c, sound) * dt;
    if (c.mode == LfoMode::OneShot) {
        if (!s.done) {
            s.phase += turn;
            if (s.phase >= 1.0f) {
                s.phase = 1.0f;
                s.done = true;
            }
        } else {
            s.phase = 1.0f;
        }
    } else {
        float next = s.phase + turn;
        const bool onGrid = c.mode == LfoMode::Free && c.sync && c.anchor && !waiting && sound.bpm > 0.0f && sound.beatConf >= kLockConf;
        const float beat = sound.beatCount + sound.beatPhase;
        if (onGrid && std::isfinite(beat)) {
            const float len = feelBeats(c);
            float err = std::fmod(beat, len) / len - next;
            err -= std::round(err);
            next += err * slew::alpha(dt, kGridPullSeconds);
        }
        const float whole = std::floor(next);
        s.cycle += static_cast<std::uint32_t>(static_cast<std::int32_t>(whole));
        s.phase = next - whole;
    }

    const float offset = std::clamp(std::isfinite(c.phase) ? c.phase : 0.0f, 0.0f, 1.0f);
    float ph = s.phase + offset;
    std::uint32_t cycle = s.cycle;
    if (c.mode == LfoMode::OneShot) {
        ph = std::min(ph, 1.0f);
    } else if (ph >= 1.0f) {
        ph -= 1.0f;
        ++cycle;
    }
    float raw = 0.0f;
    switch (c.kind) {
        case LfoKind::Shape: raw = c.shape.at(ph); break;
        case LfoKind::SampleHold: raw = held(i, cycle); break;
        case LfoKind::RandomSmooth: {
            const float from = held(i, cycle);
            raw = from + (held(i, cycle + 1) - from) * (ph * ph * (3.0f - 2.0f * ph));
            break;
        }
        case LfoKind::Lorenz:
        case LfoKind::Rossler: raw = chaos(s, c.kind, turn); break;
    }
    s.out = first ? raw : slew::step(s.out, raw, dt, c.smooth);
}

void Engine::tickEnv(int i, float dt, const ReactSignals& signals) {
    const EnvConfig& c = doc.envs[static_cast<size_t>(i)];
    EnvState& s = env_[static_cast<size_t>(i)];
    bool fire = false;
    if (soundSource(c.trigger)) {
        const auto src = static_cast<ReactSource>(c.trigger);
        if (ReactSignals::isTrigger(src)) {
            fire = signals.hit(src);
            s.gate = false;
        } else {
            const float v = signals.value(src);
            const float thr = std::clamp(c.threshold, 0.01f, 1.0f);
            const bool open = s.gate ? v > 0.8f * thr : v > thr;
            fire = open && !s.gate;
            s.gate = open;
        }
    } else {
        s.gate = false;
    }
    if (fire) {
        s.stage = Stage::Attack;
        s.t = 0.0f;
        s.from = s.level;
    }
    const float sustain = std::clamp(c.sustain, 0.0f, 1.0f);
    s.t += dt;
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
            s.level = s.from + (1.0f - s.from) * bend(x, c.attackCurve);
            if (x < 1.0f) break;
            next(Stage::Hold, c.attack);
        } else if (s.stage == Stage::Hold) {
            s.level = 1.0f;
            if (progress(c.hold) < 1.0f) break;
            next(Stage::Decay, c.hold);
        } else if (s.stage == Stage::Decay) {
            const float x = progress(c.decay);
            s.level = 1.0f + (sustain - 1.0f) * bend(x, c.decayCurve);
            if (x < 1.0f) break;
            next(Stage::Sustain, c.decay);
        } else if (s.stage == Stage::Sustain) {
            s.level = sustain;
            if (s.gate) break;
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

void Engine::read(Source src, const ReactSignals& signals, float& uni, float& fade) const {
    uni = 0.0f;
    fade = 1.0f;
    switch (src.kind) {
        case SourceKind::None: break;
        case SourceKind::Lfo:
            if (src.index >= 0 && src.index < kLfos) {
                uni = lfo_[static_cast<size_t>(src.index)].out;
                fade = lfo_[static_cast<size_t>(src.index)].fade;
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

void Engine::tick(float dt, const GeodeSoundFrame& sound, const ReactSignals& signals) {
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
    for (int i = 0; i < kLfos; ++i) {
        if (lfoUsed[static_cast<size_t>(i)]) tickLfo(i, dt, sound, signals); else lfo_[static_cast<size_t>(i)] = {};
    }
    for (int i = 0; i < kEnvs; ++i) {
        if (envUsed[static_cast<size_t>(i)]) tickEnv(i, dt, signals); else env_[static_cast<size_t>(i)] = {};
    }
    for (int i = 0; i < kRows; ++i) {
        const Row& r = doc.rows[static_cast<size_t>(i)];
        float& out = rowOut_[static_cast<size_t>(i)];
        bool& seen = rowSeen_[static_cast<size_t>(i)];
        if (!r.on || r.dest == LfoTarget::None || r.source.kind == SourceKind::None) {
            out = 0.0f;
            seen = false;
            continue;
        }
        float u = 0.0f;
        float fade = 1.0f;
        read(r.source, signals, u, fade);
        u = shape(u, r.curve);
        float v = (r.bipolar ? 2.0f * u - 1.0f : u) * fade * std::clamp(r.amount, -1.0f, 1.0f);
        if (r.aux.kind != SourceKind::None) {
            float a = 0.0f;
            float aFade = 1.0f;
            read(r.aux, signals, a, aFade);
            a *= aFade;
            v *= r.auxInvert ? 1.0f - a : a;
        }
        const bool light = isLuminanceTarget(r.dest) || r.dest == LfoTarget::Macro;
        out = light && seen ? slew::step(out, v, dt, kLightTau) : light ? 0.0f : v;
        seen = true;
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
