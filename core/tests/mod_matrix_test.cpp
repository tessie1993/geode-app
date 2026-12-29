// Host-side checks for the mappable modulators (core/viz/modulation/ModMatrix): LFOs and envelopes as pure sources,
// rows that map one source onto many parameters. No GL.
#include <cmath>
#include <cstdio>
#include <string>
#include <vector>

#include "viz/modulation/ModMatrix.hpp"

using namespace geode::viz;
using namespace geode::viz::modmatrix;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

bool near(float a, float b, float tol = 1e-3f) { return std::fabs(a - b) <= tol; }

GeodeSoundFrame clockAt(double beats, float bpm) {
    GeodeSoundFrame f{};
    f.bpm = bpm;
    f.beatConf = 1.0f;
    f.beatCount = static_cast<float>(std::fmod(std::floor(beats), 4096.0));
    f.beatPhase = static_cast<float>(beats - std::floor(beats));
    return f;
}

Row row(Source src, LfoTarget dest, float amount, bool bipolar = false) {
    Row r;
    r.source = src;
    r.dest = dest;
    r.amount = amount;
    r.bipolar = bipolar;
    return r;
}

modmatrix::LfoConfig freeHz(float hz, ShapePreset shape = ShapePreset::SawUp) {
    modmatrix::LfoConfig c;
    c.sync = false;
    c.hz = hz;
    c.shape = LfoShape::preset(shape);
    return c;
}

void presetsHitTheirCorners() {
    check(near(LfoShape::preset(ShapePreset::Triangle).at(0.5f), 1.0f), "triangle peaks mid-cycle");
    check(near(LfoShape::preset(ShapePreset::Triangle).at(0.25f), 0.5f), "triangle is straight");
    check(near(LfoShape::preset(ShapePreset::Sine).at(0.25f), 0.5f, 5e-3f), "sine crosses the middle at a quarter");
    check(near(LfoShape::preset(ShapePreset::Sine).at(0.5f), 1.0f), "sine peaks mid-cycle");
    check(near(LfoShape::preset(ShapePreset::Square).at(0.49f), 1.0f) && near(LfoShape::preset(ShapePreset::Square).at(0.51f), 0.0f),
          "square steps at the half");
    check(near(LfoShape::preset(ShapePreset::SawDown).at(0.0f), 1.0f) && near(LfoShape::preset(ShapePreset::SawDown).at(1.0f), 0.0f), "saw down");
    const LfoShape e = LfoShape::preset(ShapePreset::ExpDown);
    check(e.at(0.25f) < 0.4f && e.at(0.25f) > 0.0f, "exp down falls fast first");
}

void drawnShapeIsSortedAndHeld() {
    LfoShape s;
    s.count = 3;
    s.points[0] = {0.7f, 2.0f, 0.0f};
    s.points[1] = {0.2f, -1.0f, 0.0f};
    s.points[2] = {0.4f, 0.5f, 9.0f};
    s.normalize();
    check(s.points[0].x == 0.0f && s.points[2].x == 1.0f, "a drawn shape spans the whole cycle");
    check(s.points[0].y == 0.0f && s.points[2].y == 1.0f && s.points[1].curve == 1.0f, "drawn values are held to range");
    for (int i = 0; i <= 100; ++i) {
        const float v = s.at(static_cast<float>(i) / 100.0f);
        check(std::isfinite(v) && v >= 0.0f && v <= 1.0f, "a drawn shape stays 0..1");
    }
    LfoShape empty;
    empty.normalize();
    check(empty.count == 3, "an empty shape becomes the triangle");
}

void oneSourceMovesManyParameters() {
    Engine e;
    e.doc.lfos[0] = freeHz(1.0f);
    e.doc.rows[0] = row({SourceKind::Lfo, 0}, LfoTarget::Zoom, 1.0f);
    e.doc.rows[1] = row({SourceKind::Lfo, 0}, LfoTarget::Warp, -0.5f);
    e.doc.rows[2] = row({SourceKind::Lfo, 0}, LfoTarget::Twist, 1.0f, true);
    check(e.doc.mapped({SourceKind::Lfo, 0}) == 3 && e.doc.mapped({SourceKind::Lfo, 1}) == 0, "the tab counts its mappings");
    const GeodeSoundFrame quiet{};
    ReactSignals sig;
    for (int f = 0; f < 15; ++f) e.tick(1.0f / 60.0f, quiet, sig);
    const float u = e.lfoValue(0);
    check(near(u, 15.0f / 60.0f, 2e-3f), "saw up reads its phase");
    check(near(e.lfoPhase(0), u, 2e-3f), "the playhead is the phase");
    check(near(e.rowValue(0), u) && near(e.rowValue(1), -0.5f * u) && near(e.rowValue(2), 2.0f * u - 1.0f), "amount, inversion and polarity per row");
    SceneParams base;
    SceneParams p = base;
    e.apply(p);
    check(p.zoom != base.zoom || p.warp != base.warp || p.twist != base.twist, "the rows move the parameters");
}

void unusedSourcesRest() {
    Engine e;
    e.doc.lfos[1] = freeHz(2.0f);
    const GeodeSoundFrame quiet{};
    ReactSignals sig;
    for (int f = 0; f < 30; ++f) e.tick(1.0f / 60.0f, quiet, sig);
    check(e.lfoPhase(1) == 0.0f, "an unmapped LFO does not run");
    e.doc.rows[0] = row({SourceKind::Lfo, 1}, LfoTarget::None, 1.0f);
    for (int f = 0; f < 30; ++f) e.tick(1.0f / 60.0f, quiet, sig);
    check(e.lfoPhase(1) > 0.0f, "a row being edited runs its LFO for the playhead");
}

float sawAfter(float fps, float seconds, float hz) {
    Engine e;
    e.doc.lfos[0] = freeHz(hz);
    e.doc.rows[0] = row({SourceKind::Lfo, 0}, LfoTarget::Zoom, 1.0f);
    const GeodeSoundFrame quiet{};
    ReactSignals sig;
    const int n = static_cast<int>(std::lround(seconds * fps));
    for (int f = 0; f < n; ++f) e.tick(1.0f / fps, quiet, sig);
    return e.lfoPhase(0);
}

void sameAtEveryFrameRate() {
    const float a = sawAfter(30.0f, 2.3f, 0.7f);
    const float b = sawAfter(60.0f, 2.3f, 0.7f);
    const float c = sawAfter(120.0f, 2.3f, 0.7f);
    check(near(a, b, 5e-3f) && near(b, c, 5e-3f), "a free LFO reads the same at 30, 60 and 120 fps");
    const float fast = sawAfter(60.0f, 1.0f, 1000.0f);
    check(std::isfinite(fast) && fast >= 0.0f && fast < 1.0f, "1000 Hz stays a phase");
}

void beatSyncSitsOnTheGridWithoutJumps() {
    Engine e;
    modmatrix::LfoConfig c;
    c.shape = LfoShape::preset(ShapePreset::SawUp);
    c.sync = true;
    c.beats = 4.0f;
    e.doc.lfos[0] = c;
    e.doc.rows[0] = row({SourceKind::Lfo, 0}, LfoTarget::Zoom, 1.0f);
    ReactSignals sig;
    const float fps = 60.0f;
    const float bpm = 141.0f;
    float last = 0.0f;
    float worst = 0.0f;
    // Two seconds with no tempo, then the music's clock arrives mid-bar.
    for (int f = 0; f < 600; ++f) {
        const double t = static_cast<double>(f) / fps;
        const GeodeSoundFrame frame = f < 120 ? GeodeSoundFrame{} : clockAt(1.7 + t * bpm / 60.0, bpm);
        e.tick(1.0f / fps, frame, sig);
        float d = e.lfoPhase(0) - last;
        d -= std::round(d);
        if (f > 0) worst = std::max(worst, std::fabs(d));
        last = e.lfoPhase(0);
    }
    check(worst < 0.05f, "the phase never jumps while the tempo is acquired");
    const double beats = 1.7 + (599.0 / fps) * bpm / 60.0;
    float err = static_cast<float>(std::fmod(beats, 4.0) / 4.0) - e.lfoPhase(0);
    err -= std::round(err);
    check(std::fabs(err) < 0.01f, "an anchored LFO lands on the bar");

    Engine t;
    c.feel = BeatFeel::Triplet;
    c.beats = 1.0f;
    t.doc.lfos[0] = c;
    t.doc.rows[0] = row({SourceKind::Lfo, 0}, LfoTarget::Zoom, 1.0f);
    int wraps = 0;
    float prev = 0.0f;
    for (int f = 0; f < 240; ++f) {
        t.tick(1.0f / fps, clockAt(f / fps * 2.0, bpm), sig);
        if (t.lfoPhase(0) < prev) ++wraps;
        prev = t.lfoPhase(0);
    }
    check(wraps == 11 || wraps == 12, "a triplet beat turns three times in two beats");
}

GeodeSoundFrame kick() {
    GeodeSoundFrame f{};
    f.kick = 1.0f;
    return f;
}

void retrigAndOneShot() {
    ReactSignals probe;
    probe.step(kick(), 1.0f / 60.0f);
    if (!probe.hit(ReactSource::Kick)) {
        std::printf("skip: this build's kick field does not raise ReactSource::Kick in the stub frame\n");
        return;
    }
    const GeodeSoundFrame quiet{};
    Engine e;
    modmatrix::LfoConfig c = freeHz(1.0f);
    c.mode = LfoMode::OneShot;
    e.doc.lfos[0] = c;
    e.doc.rows[0] = row({SourceKind::Lfo, 0}, LfoTarget::Zoom, 1.0f);
    ReactSignals sig;
    for (int f = 0; f < 30; ++f) {
        sig.step(quiet, 1.0f / 60.0f);
        e.tick(1.0f / 60.0f, quiet, sig);
    }
    check(near(e.lfoPhase(0), 1.0f), "a one-shot rests at its end before any trigger");
    sig.step(kick(), 1.0f / 60.0f);
    e.tick(1.0f / 60.0f, kick(), sig);
    check(e.lfoPhase(0) < 0.05f, "the trigger starts the cycle");
    for (int f = 0; f < 90; ++f) {
        sig.step(quiet, 1.0f / 60.0f);
        e.tick(1.0f / 60.0f, quiet, sig);
    }
    check(near(e.lfoPhase(0), 1.0f), "a one-shot plays once and holds");

    e.doc.lfos[0].mode = LfoMode::Retrig;
    for (int f = 0; f < 20; ++f) {
        sig.step(quiet, 1.0f / 60.0f);
        e.tick(1.0f / 60.0f, quiet, sig);
    }
    const float before = e.lfoPhase(0);
    sig.step(kick(), 1.0f / 60.0f);
    e.tick(1.0f / 60.0f, kick(), sig);
    check(before > 0.2f && e.lfoPhase(0) < 0.05f, "retrig restarts a running cycle");
}

void delayRiseAndSmooth() {
    Engine e;
    modmatrix::LfoConfig c = freeHz(2.0f, ShapePreset::Square);
    c.delay = 0.5f;
    c.rise = 1.0f;
    e.doc.lfos[0] = c;
    e.doc.rows[0] = row({SourceKind::Lfo, 0}, LfoTarget::Zoom, 1.0f);
    const GeodeSoundFrame quiet{};
    ReactSignals sig;
    float peakDuringDelay = 0.0f;
    for (int f = 0; f < 29; ++f) {
        e.tick(1.0f / 60.0f, quiet, sig);
        peakDuringDelay = std::max(peakDuringDelay, std::fabs(e.rowValue(0)));
    }
    check(peakDuringDelay == 0.0f, "nothing moves during the delay");
    float peakEarly = 0.0f;
    for (int f = 0; f < 30; ++f) {
        e.tick(1.0f / 60.0f, quiet, sig);
        peakEarly = std::max(peakEarly, std::fabs(e.rowValue(0)));
    }
    float peakLate = 0.0f;
    for (int f = 0; f < 90; ++f) {
        e.tick(1.0f / 60.0f, quiet, sig);
        peakLate = std::max(peakLate, std::fabs(e.rowValue(0)));
    }
    check(peakEarly > 0.0f && peakEarly < 0.6f && near(peakLate, 1.0f), "the depth fades in over the rise");

    Engine s;
    modmatrix::LfoConfig sq = freeHz(1.0f, ShapePreset::Square);
    sq.smooth = 0.1f;
    s.doc.lfos[0] = sq;
    s.doc.rows[0] = row({SourceKind::Lfo, 0}, LfoTarget::Zoom, 1.0f);
    float worst = 0.0f;
    float last = 1.0f;
    for (int f = 0; f < 180; ++f) {
        s.tick(1.0f / 60.0f, quiet, sig);
        if (f > 0) worst = std::max(worst, std::fabs(s.lfoValue(0) - last));
        last = s.lfoValue(0);
    }
    check(worst < 0.2f, "smooth rounds the square's edge");
}

void randomAndChaosStayInRange() {
    for (LfoKind kind : {LfoKind::SampleHold, LfoKind::RandomSmooth, LfoKind::Lorenz, LfoKind::Rossler}) {
        for (float hz : {0.1f, 3.0f, 1000.0f}) {
            Engine e;
            modmatrix::LfoConfig c = freeHz(hz);
            c.kind = kind;
            e.doc.lfos[0] = c;
            e.doc.rows[0] = row({SourceKind::Lfo, 0}, LfoTarget::Zoom, 1.0f);
            const GeodeSoundFrame quiet{};
            ReactSignals sig;
            float lo = 1.0f;
            float hi = 0.0f;
            bool ok = true;
            for (int f = 0; f < 3000; ++f) {
                e.tick(1.0f / 30.0f, quiet, sig);
                const float v = e.lfoValue(0);
                ok = ok && std::isfinite(v) && v >= 0.0f && v <= 1.0f;
                lo = std::min(lo, v);
                hi = std::max(hi, v);
            }
            check(ok, "random and chaos stay 0..1 at any rate");
            if (hz == 3.0f) check(hi - lo > 0.3f, "random and chaos move");
        }
    }
    Engine a;
    Engine b;
    modmatrix::LfoConfig c = freeHz(2.0f);
    c.kind = LfoKind::SampleHold;
    a.doc.lfos[0] = b.doc.lfos[0] = c;
    a.doc.rows[0] = b.doc.rows[0] = row({SourceKind::Lfo, 0}, LfoTarget::Zoom, 1.0f);
    const GeodeSoundFrame quiet{};
    ReactSignals sig;
    for (int f = 0; f < 45; ++f) a.tick(1.0f / 30.0f, quiet, sig);
    for (int f = 0; f < 90; ++f) b.tick(1.0f / 60.0f, quiet, sig);
    check(near(a.lfoValue(0), b.lfoValue(0)), "sample and hold is the same at 30 and 60 fps");
}

void envelopeStages() {
    ReactSignals probe;
    probe.step(kick(), 1.0f / 60.0f);
    if (!probe.hit(ReactSource::Kick)) return;
    Engine e;
    EnvConfig c;
    c.attack = 0.1f;
    c.hold = 0.1f;
    c.decay = 0.2f;
    c.sustain = 0.0f;
    c.attackCurve = c.decayCurve = 0.0f;
    e.doc.envs[0] = c;
    e.doc.rows[0] = row({SourceKind::Env, 0}, LfoTarget::Zoom, 1.0f);
    const GeodeSoundFrame quiet{};
    ReactSignals sig;
    sig.step(kick(), 1.0f / 60.0f);
    e.tick(1.0f / 60.0f, kick(), sig);
    std::vector<float> v;
    for (int f = 0; f < 60; ++f) {
        sig.step(quiet, 1.0f / 60.0f);
        e.tick(1.0f / 60.0f, quiet, sig);
        v.push_back(e.envValue(0));
    }
    check(v[2] > 0.3f && v[2] < 0.7f, "the attack rises");
    check(near(v[8], 1.0f), "the hold stays at the top");
    check(v[17] < 0.8f && v[17] > 0.3f, "the decay falls");
    check(near(v[59], 0.0f), "a hit's envelope ends at rest");
    bool finite = true;
    for (float x : v) finite = finite && std::isfinite(x) && x >= 0.0f && x <= 1.0f;
    check(finite, "the envelope stays 0..1");
}

void envelopeKeepsTimeAcrossStages() {
    ReactSignals probe;
    probe.step(kick(), 1.0f / 60.0f);
    if (!probe.hit(ReactSource::Kick)) return;
    const auto at = [](float dt, int frames) {
        Engine e;
        EnvConfig c;
        c.attack = 0.1f;
        c.hold = 0.1f;
        c.decay = 0.2f;
        c.sustain = 0.0f;
        c.attackCurve = c.decayCurve = 0.0f;
        e.doc.envs[0] = c;
        e.doc.rows[0] = row({SourceKind::Env, 0}, LfoTarget::Zoom, 1.0f);
        const GeodeSoundFrame quiet{};
        ReactSignals sig;
        sig.step(kick(), dt);
        e.tick(dt, kick(), sig);
        for (int f = 0; f < frames; ++f) {
            sig.step(quiet, dt);
            e.tick(dt, quiet, sig);
        }
        return e.envValue(0);
    };
    const float coarse = at(0.07f, 4);
    const float fine = at(0.004f, 70);
    check(near(coarse, fine, 0.02f), "a stage's overshoot carries into the next, so 0.28 s reads alike at any frame rate");
}

void auxScalesAndLightIsSlowed() {
    Engine e;
    e.doc.lfos[0] = freeHz(1.0f, ShapePreset::Square);
    e.doc.lfos[1] = freeHz(0.1f, ShapePreset::SawDown);
    Row r = row({SourceKind::Lfo, 0}, LfoTarget::Zoom, 1.0f);
    r.aux = {SourceKind::Lfo, 1};
    e.doc.rows[0] = r;
    r.auxInvert = true;
    e.doc.rows[1] = r;
    const GeodeSoundFrame quiet{};
    ReactSignals sig;
    e.tick(1.0f / 60.0f, quiet, sig);
    check(near(e.rowValue(0), 1.0f, 0.01f) && near(e.rowValue(1), 0.0f, 0.01f), "the aux source scales the amount, inverted or not");

    Engine l;
    l.doc.lfos[0] = freeHz(15.0f, ShapePreset::Square);
    l.doc.rows[0] = row({SourceKind::Lfo, 0}, LfoTarget::Brightness, 1.0f);
    l.doc.rows[1] = row({SourceKind::Lfo, 0}, LfoTarget::Zoom, 1.0f);
    float lightSwing = 0.0f;
    float plainSwing = 0.0f;
    float lastLight = 0.0f;
    float lastPlain = 0.0f;
    for (int f = 0; f < 240; ++f) {
        l.tick(1.0f / 120.0f, quiet, sig);
        if (f > 60) {
            lightSwing = std::max(lightSwing, std::fabs(l.rowValue(0) - lastLight));
            plainSwing = std::max(plainSwing, std::fabs(l.rowValue(1) - lastPlain));
        }
        lastLight = l.rowValue(0);
        lastPlain = l.rowValue(1);
    }
    check(plainSwing > 0.9f && lightSwing < 0.2f, "a fast LFO on a light parameter is slowed, on any other it is not");
}

// A song as the engine sees it at time t: a steady 141 bpm with a kick every second.
GeodeSoundFrame songFrame(double t, double dt) {
    GeodeSoundFrame f = clockAt(t * 141.0 / 60.0, 141.0f);
    f.kick = std::floor(t) > std::floor(t - dt) ? 1.0f : 0.0f;
    return f;
}

Engine everyKindOfLfo() {
    Engine e;
    const auto lfo = [&e](int i, LfoKind kind, bool sync, float hz) {
        modmatrix::LfoConfig c = freeHz(hz, ShapePreset::Sine);
        c.kind = kind;
        c.sync = sync;
        c.beats = 2.0f;
        e.doc.lfos[static_cast<size_t>(i)] = c;
        e.doc.rows[static_cast<size_t>(i)] = row({SourceKind::Lfo, i}, LfoTarget::Zoom, 0.1f);
    };
    lfo(0, LfoKind::Shape, true, 1.0f);
    lfo(1, LfoKind::Shape, false, 0.73f);
    lfo(2, LfoKind::SampleHold, false, 2.3f);
    lfo(3, LfoKind::RandomSmooth, false, 1.7f);
    lfo(4, LfoKind::Lorenz, false, 0.9f);
    lfo(5, LfoKind::Rossler, false, 0.6f);
    e.doc.lfos[1].smooth = 0.2f;
    e.doc.lfos[1].delay = 0.5f;
    e.doc.lfos[1].rise = 2.0f;
    e.doc.envs[0].decay = 0.4f;
    e.doc.rows[6] = row({SourceKind::Env, 0}, LfoTarget::Warp, 0.5f);
    return e;
}

// Frames from `from` to `to` seconds of the song; returns every LFO's phase and value, row outputs and the envelope.
std::vector<float> playSong(Engine& e, ReactSignals& sig, double from, double to, double fps) {
    const double dt = 1.0 / fps;
    const long first = std::lround(from * fps);
    const long last = std::lround(to * fps);
    for (long n = first; n <= last; ++n) {
        const double t = static_cast<double>(n) / fps;
        const GeodeSoundFrame f = songFrame(t, dt);
        sig.step(f, static_cast<float>(dt));
        e.tick(static_cast<float>(dt), f, sig, {t, 7u});
    }
    std::vector<float> out;
    for (int i = 0; i < kLfos; ++i) {
        out.push_back(e.lfoPhase(i));
        out.push_back(e.lfoValue(i));
        out.push_back(e.rowValue(i));
    }
    out.push_back(e.envValue(0));
    return out;
}

void theSongPositionDecidesEverything() {
    const double start = 41.0;  // on a bar, so the hit at the start itself is in both runs
    for (double later : {3.2, 7.5}) {
        std::vector<std::vector<float>> runs;
        for (double fps : {30.0, 60.0}) {
            Engine whole = everyKindOfLfo();
            Engine joined = everyKindOfLfo();
            ReactSignals a;
            ReactSignals b;
            runs.push_back(playSong(whole, a, 0.0, start + later, fps));
            runs.push_back(playSong(joined, b, start, start + later, fps));
        }
        for (size_t r = 1; r < runs.size(); ++r) {
            for (size_t k = 0; k < runs[0].size(); ++k) {
                check(near(runs[0][k], runs[r][k], 2e-3f),
                      "start at T and at any frame rate read alike: run " + std::to_string(r) + " value " + std::to_string(k));
            }
        }
    }
}

void anotherSeedAnotherRandom() {
    Engine a;
    modmatrix::LfoConfig c = freeHz(1.0f);
    c.kind = LfoKind::SampleHold;
    a.doc.lfos[0] = c;
    a.doc.rows[0] = row({SourceKind::Lfo, 0}, LfoTarget::Zoom, 1.0f);
    Engine b = a;
    const GeodeSoundFrame quiet{};
    ReactSignals sig;
    a.tick(1.0f / 60.0f, quiet, sig, {5.5, 1u});
    b.tick(1.0f / 60.0f, quiet, sig, {5.5, 2u});
    check(a.lfoValue(0) != b.lfoValue(0), "another play seed draws other values");
}

void chainedRowsSteerALaterLfo() {
    Engine e;
    e.doc.lfos[0] = freeHz(1.0f, ShapePreset::Square);
    e.doc.lfos[1] = freeHz(0.1f, ShapePreset::SawUp);
    e.doc.rows[0] = row({SourceKind::Lfo, 0}, LfoTarget::Lfo2Depth, 0.5f);
    e.doc.rows[1] = row({SourceKind::Lfo, 1}, LfoTarget::Zoom, 0.5f);
    const GeodeSoundFrame quiet{};
    ReactSignals sig;
    e.tick(1.0f / 60.0f, quiet, sig, {0.25, 0u});
    check(near(e.rowValue(1), 1.0f * e.lfoValue(1)), "an amount chain adds to the rows of its LFO");
    e.doc.rows[0].dest = LfoTarget::Lfo2Rate;
    e.tick(1.0f / 60.0f, quiet, sig, {0.25, 0u});
    check(near(e.lfoPhase(1), 0.525f), "a speed chain pushes its LFO along the cycle");
}

}  // namespace

int main() {
    theSongPositionDecidesEverything();
    anotherSeedAnotherRandom();
    chainedRowsSteerALaterLfo();
    presetsHitTheirCorners();
    drawnShapeIsSortedAndHeld();
    oneSourceMovesManyParameters();
    unusedSourcesRest();
    sameAtEveryFrameRate();
    beatSyncSitsOnTheGridWithoutJumps();
    retrigAndOneShot();
    delayRiseAndSmooth();
    randomAndChaosStayInRange();
    envelopeStages();
    envelopeKeepsTimeAcrossStages();
    auxScalesAndLightIsSlowed();
    if (failures == 0) std::printf("mod_matrix_test: ok\n");
    return failures == 0 ? 0 : 1;
}
