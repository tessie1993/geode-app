// Host test of the sound graphs (core/viz/nodes, docs/sound-nodes.md): each node's maths against worked numbers, the
// lag's 90% and the trigger's stages against what the page says they mean, every refusal with the node it names, the
// text's round trip, the capacity, hostile text, documents no text could give, random ones, ten hours of adding up, knobs;
// a hop's music channels and the range that follows them;
// sets of channels: a node on a set against a node a channel, bit for bit, every mix of sizes; then a
// graph on the real sound engine through FrameReader and HopFeed, equal bit for bit at 30, 60 and 120 frames a second, a
// reset that starts it over exactly, no allocation while it steps; then on the resolver: no graph is bit-identical to a resolver that never heard of one, and an out is held by
// safety::apply and the flash floors; a steady out is the same whatever is heard, at every frame rate, and nothing that
// hears or keeps time may feed it. Prints what a step costs.
//
//   sound_nodes_test [app/src/main/assets/sound_nodes/]
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <memory>
#include <new>
#include <numbers>
#include <random>
#include <sstream>
#include <string>
#include <vector>

#include "audio/ingest/PcmRing.hpp"
#include "sound/hop/AnalysisThread.hpp"
#include "sound/interp/FrameBlend.hpp"
#include "viz/modulation/VisualSafety.hpp"
#include "viz/nodes/GraphPlayer.hpp"
#include "viz/nodes/HopFeed.hpp"
#include "viz/nodes/NodeGraph.hpp"
#include "viz/nodes/NodeRunner.hpp"
#include "viz/nodes/ParamTargets.hpp"
#include "viz/resolver/Resolver.hpp"

namespace {
std::atomic<long> allocations{0};
std::atomic<long> allocated{0};  // bytes
}  // namespace

// Counted, so a step can be shown to make none; out of line for the reason cast_audio_test.cpp gives.
[[gnu::noinline]] void* operator new(std::size_t n) {
    allocations.fetch_add(1, std::memory_order_relaxed);
    allocated.fetch_add(static_cast<long>(n), std::memory_order_relaxed);
    if (void* p = std::malloc(n != 0 ? n : 1)) return p;
    throw std::bad_alloc();
}
[[gnu::noinline]] void operator delete(void* p) noexcept { std::free(p); }
[[gnu::noinline]] void operator delete(void* p, std::size_t) noexcept { std::free(p); }

namespace {

using namespace geode::viz::nodes;
using geode::audio::ingest::PcmRing;
using geode::signal::EngineSettings;
using geode::signal::Resolver;
using geode::signal::StyleContext;
using geode::sound::AnalysisThread;
using geode::sound::Emotion;
using geode::sound::interp::FrameReader;
using geode::sound::interp::Hits;
using geode::viz::SceneParams;

int failures = 0;

void check(bool ok, const std::string& what) {
    if (ok) return;
    std::printf("FAIL %s\n", what.c_str());
    ++failures;
}

void near(float got, float want, float within, const std::string& what) {
    if (std::fabs(got - want) <= within) return;
    std::printf("FAIL %s: %.6f, not %.6f\n", what.c_str(), static_cast<double>(got), static_cast<double>(want));
    ++failures;
}

constexpr float kDt = 0.01f;  // a round hop, so the worked numbers are round

std::string graph(const std::string& nodes) { return "{\"format\":\"geode-sound-nodes\",\"version\":1,\"nodes\":[" + nodes + "]}"; }

// A graph of one node under test, "x", fed by the frame's bass ("a") and mid ("b"), into an out.
struct Bench {
    std::shared_ptr<const Program> program;
    std::unique_ptr<NodeRunner> runner;
    GeodeSoundFrame frame{};
    float dt = kDt;

    explicit Bench(const std::string& x, std::uint32_t seed = 0) {
        Loaded loaded = load(graph("{\"id\":\"a\",\"type\":\"source\",\"source\":\"bass\"},{\"id\":\"b\",\"type\":\"source\",\"source\":\"mid\"}," + x +
                                   ",{\"id\":\"o\",\"type\":\"out\",\"in\":\"x\",\"target\":\"t\"}"));
        check(loaded.program != nullptr, "bench graph loads: " + loaded.error.text() + "\n     " + x);
        if (!loaded.program) std::exit(1);
        program = loaded.program;
        runner = std::make_unique<NodeRunner>(program);
        runner->reset(seed);
    }
    float step(float a, float b = 0.0f) {
        frame.bass = a;
        frame.mid = b;
        runner->step(frame, {dt, 20000.0f});
        return runner->out(0);
    }
};

std::string node(const std::string& rest, const std::string& in = "\"a\"") { return "{\"id\":\"x\"," + (in.empty() ? "" : "\"in\":" + in + ",") + rest + "}"; }

void testMaths() {
    const auto of = [](const std::string& x, float a, float b = 0.0f) { return Bench(x).step(a, b); };
    const auto math = [&](const char* op, float a, float b) { return of(node(std::string("\"type\":\"math\",\"op\":\"") + op + "\"", "[\"a\",\"b\"]"), a, b); };
    near(math("add", 2, 3), 5, 0, "math add");
    near(math("subtract", 2, 3), -1, 0, "math subtract");
    near(math("multiply", 2, 3), 6, 0, "math multiply");
    near(math("divide", 3, 2), 1.5f, 0, "math divide");
    near(math("divide", 3, 0), 0, 0, "math divides by nothing to 0");
    near(math("min", 2, 3), 2, 0, "math min");
    near(math("max", 2, 3), 3, 0, "math max");
    near(math("average", 2, 3), 2.5f, 0, "math average");
    near(of(node("\"type\":\"math\",\"preAdd\":1,\"multiply\":3,\"postAdd\":-2"), 2), 7, 0, "math adds, multiplies, then adds");

    near(of(node("\"type\":\"remap\",\"fromLow\":1,\"fromHigh\":3,\"toLow\":10,\"toHigh\":20"), 2), 15, 1e-5f, "remap");
    near(of(node("\"type\":\"remap\",\"fromLow\":1,\"fromHigh\":3,\"toLow\":10,\"toHigh\":20"), 4), 25, 1e-5f, "remap runs on past its range");
    near(of(node("\"type\":\"remap\",\"fromLow\":1,\"fromHigh\":3,\"toLow\":10,\"toHigh\":20,\"clamp\":true"), 4), 20, 1e-5f, "remap clamped");
    near(of(node("\"type\":\"remap\",\"toLow\":1,\"toHigh\":0"), 0.25f), 0.75f, 1e-6f, "remap upside down");

    const auto fn = [&](const std::string& rest, float a) { return of(node("\"type\":\"function\",\"function\":" + rest), a); };
    near(fn("\"abs\"", -2), 2, 0, "abs");
    near(fn("\"pow\",\"exponent\":3", 2), 8, 1e-5f, "pow");
    near(fn("\"pow\",\"exponent\":2", -3), -9, 1e-5f, "pow keeps the sign");
    near(fn("\"pow\",\"exponent\":-1", 0), 0, 0, "pow of 0 with a negative exponent is 0");
    near(fn("\"sqrt\"", 9), 3, 0, "sqrt");
    near(fn("\"sqrt\"", -9), 0, 0, "sqrt under 0 is 0");
    near(fn("\"log\"", 100), 2, 1e-5f, "log base 10");
    near(fn("\"log\",\"base\":2", 8), 3, 1e-5f, "log base 2");
    near(fn("\"log\"", -5), -6, 1e-4f, "log under 0 stays at its floor");
    near(fn("\"sin\"", 0.25f), 1, 1e-6f, "sin in turns");
    near(fn("\"sin\"", -0.25f), -1, 1e-6f, "sin of a negative turn");

    const auto curve = [&](const char* shape, float a) {
        return of(node(std::string("\"type\":\"curve\",\"points\":[[0,1],[1,3],[3,-1]],\"shape\":\"") + shape + "\""), a);
    };
    near(curve("linear", -5), 1, 0, "curve before its first point");
    near(curve("linear", 0.5f), 2, 1e-6f, "curve between points");
    near(curve("linear", 2), 1, 1e-6f, "curve in its second piece");
    near(curve("linear", 9), -1, 0, "curve after its last point");
    near(curve("smooth", 0.25f), 1.3125f, 1e-6f, "smooth curve");
    near(curve("hold", 0.99f), 1, 0, "hold curve waits for the next point");
    near(curve("hold", 1), 3, 0, "hold curve steps on the point");

    const auto lim = [&](const std::string& rest, float a) { return of(node("\"type\":\"limit\"" + rest), a); };
    near(lim("", 1.7f), 1, 0, "limit clamps by default");
    near(lim(",\"mode\":\"loop\",\"min\":1,\"max\":3", 3.5f), 1.5f, 1e-5f, "limit loop");
    near(lim(",\"mode\":\"loop\"", -0.25f), 0.75f, 1e-6f, "limit loop from below");
    check(lim(",\"mode\":\"loop\"", -1.0e-9f) < 1.0f, "limit loop never reaches its max");
    near(lim(",\"mode\":\"zigzag\"", 1.25f), 0.75f, 1e-6f, "limit zigzag");
    near(lim(",\"mode\":\"zigzag\"", -0.25f), 0.25f, 1e-6f, "limit zigzag from below");
    near(lim(",\"mode\":\"off\",\"step\":0.5", 0.8f), 1.0f, 1e-6f, "quantize rounds");
    near(lim(",\"mode\":\"off\",\"step\":0.5,\"rounding\":\"floor\"", 0.8f), 0.5f, 1e-6f, "quantize floors");
    near(lim(",\"mode\":\"off\",\"step\":0.5,\"rounding\":\"ceil\"", 0.6f), 1.0f, 1e-6f, "quantize ceils");
    near(lim(",\"mode\":\"off\",\"step\":1,\"offset\":0.25", 1.1f), 1.25f, 1e-6f, "quantize offset");

    near(of("{\"id\":\"x\",\"type\":\"constant\",\"value\":0.75}", 0), 0.75f, 0, "constant");
    check(of(node("\"type\":\"math\",\"multiply\":1000000"), 1.0e6f) == 1.0e6f, "a value stops at a million");
    check(of(node("\"type\":\"math\""), std::nanf("")) == 0.0f, "a source that is not a number reads 0");
}

void testBand() {
    const auto band = [](const std::string& rest) { return Bench("{\"id\":\"x\",\"type\":\"band\"" + rest + "}"); };
    // Point 32 of 64 starts at the middle octave, 20 * sqrt(1000) = 632.5 Hz; a point is 0.156 of an octave.
    Bench all = band("");
    all.frame.spectrum[32] = 0.8f;
    near(all.step(0), 0.8f, 1e-6f, "band peak over everything");
    Bench rms = band(",\"detect\":\"rms\"");
    rms.frame.spectrum[32] = 0.8f;
    near(rms.step(0), 0.1f, 1e-6f, "band rms: one point of 64");
    Bench around = band(",\"low\":600,\"high\":750");
    around.frame.spectrum[32] = 0.8f;
    near(around.step(0), 0.8f, 1e-6f, "band around the point hears it");
    Bench above = band(",\"low\":720,\"high\":20000");
    above.frame.spectrum[32] = 0.8f;
    near(above.step(0), 0.0f, 1e-6f, "band above the point does not");
    Bench thin = band(",\"low\":650,\"high\":660,\"detect\":\"rms\"");
    thin.frame.spectrum[32] = 0.8f;
    near(thin.step(0), 0.8f, 1e-5f, "band thinner than a point reads the point");
    // An octave weighs the same wherever it is: a flat spectrum reads its level in any band.
    for (const char* range : {",\"low\":30,\"high\":160", ",\"low\":100,\"high\":4000", ",\"low\":5000,\"high\":5100"}) {
        Bench flat = band(std::string(range) + ",\"detect\":\"rms\"");
        std::fill(std::begin(flat.frame.spectrum), std::end(flat.frame.spectrum), 0.5f);
        near(flat.step(0), 0.5f, 1e-5f, "a flat spectrum in a band");
    }
    // A slow track's spectrum ends lower, and its points sit at other frequencies.
    Bench slow = band(",\"low\":12000,\"high\":20000");
    std::fill(std::begin(slow.frame.spectrum), std::end(slow.frame.spectrum), 0.5f);
    slow.runner->step(slow.frame, {kDt, 11025.0f});
    near(slow.runner->out(0), 0.0f, 0, "a band over the top of a slow track is silent");
}

void testLag() {
    // 90% of a change in the time it names, up and down apart.
    Bench lag(node("\"type\":\"lag\",\"rise\":0.2,\"fall\":0.5"));
    lag.step(0);
    float y = 0;
    for (int i = 0; i < 20; ++i) y = lag.step(1);
    near(y, 0.9f, 1e-4f, "lag covers 90% of a rise in its rise time");
    for (int i = 0; i < 2000; ++i) y = lag.step(1);
    near(y, 1.0f, 1e-6f, "lag arrives");
    for (int i = 0; i < 50; ++i) y = lag.step(0);
    near(y, 0.1f, 1e-4f, "lag covers 90% of a fall in its fall time");

    // Overshoot: still 90% at the rise time, then past by its share.
    Bench over(node("\"type\":\"lag\",\"rise\":0.2,\"fall\":0.2,\"overshootRise\":0.25"));
    over.step(0);
    float top = 0;
    for (int i = 1; i <= 400; ++i) {
        y = over.step(1);
        top = std::max(top, y);
        if (i == 20) near(y, 0.9f, 1e-3f, "lag with overshoot covers 90% in its rise time");
    }
    near(top, 1.25f, 2e-3f, "lag passes a rise by its overshoot");
    near(y, 1.0f, 1e-3f, "lag with overshoot settles");
    float bottom = 1;
    for (int i = 0; i < 400; ++i) bottom = std::min(bottom, over.step(0));
    near(bottom, 0.0f, 2e-3f, "no overshoot on the way down when only the rise has one");

    Bench slope(node("\"type\":\"lag\",\"rise\":0,\"fall\":0,\"maxRise\":2,\"maxFall\":4"));
    slope.step(0);
    for (int i = 0; i < 10; ++i) y = slope.step(1);
    near(y, 0.2f, 1e-5f, "lag's rise held to maxRise a second");
    for (int i = 0; i < 100; ++i) y = slope.step(1);
    for (int i = 0; i < 10; ++i) y = slope.step(0);
    near(y, 0.6f, 1e-5f, "lag's fall held to maxFall a second");
    near(Bench(node("\"type\":\"lag\",\"rise\":5")).step(3), 3, 0, "lag starts on its input");
}

void testTrigger() {
    // Every stage by the clock, from the hop the input crosses: 0.02 delay, 0.04 attack, 0.02 peak, 0.04 decay, 0.04 release.
    const std::string shape = "\"type\":\"trigger\",\"threshold\":0.5,\"releaseThreshold\":0.2,\"delay\":0.02,\"attack\":0.04,\"peak\":1,"
                              "\"peakLength\":0.02,\"decay\":0.04,\"sustain\":0.6,\"release\":0.04";
    Bench held(node(shape));
    const std::vector<float> want = {0, 0, 0, 0.25f, 0.5f, 0.75f, 1, 1, 1, 0.9f, 0.8f, 0.7f, 0.6f, 0.6f, 0.6f};
    near(held.step(0.5f), 0, 0, "trigger waits: its threshold must be passed, not met");
    for (size_t i = 0; i < want.size(); ++i) near(held.step(1), want[i], 1e-5f, "trigger stages, hop " + std::to_string(i));
    near(held.step(0.3f), 0.6f, 1e-6f, "trigger holds between its two thresholds");
    near(held.step(0.2f), 0.6f, 1e-5f, "trigger's release starts at the release threshold");
    near(held.step(0.2f), 0.45f, 1e-5f, "trigger releases");
    near(held.step(0.2f), 0.3f, 1e-5f, "trigger releases on");
    held.step(0);
    near(held.step(0), 0, 1e-6f, "trigger ends at 0");

    // A one-hop hit plays the envelope whole, or is cut off at the release point.
    Bench whole(node(shape));
    whole.step(0);
    std::vector<float> played;
    for (int i = 0; i < 20; ++i) played.push_back(whole.step(i == 0 ? 1.0f : 0.0f));
    near(played[6], 1, 1e-5f, "a one-hop hit still reaches the peak");
    near(played[12], 0.6f, 1e-5f, "and its sustain level");
    near(played[14], 0.3f, 1e-5f, "and goes straight on into the release");
    near(played[17], 0, 1e-6f, "and ends");
    Bench cut(node("\"type\":\"trigger\",\"attack\":0.04,\"release\":0.02,\"complete\":false"));
    cut.step(0);
    cut.step(1);
    near(cut.step(1), 0.25f, 1e-5f, "attack under way");
    near(cut.step(0), 0.5f, 1e-5f, "cut off where it stands");
    near(cut.step(0), 0.25f, 1e-5f, "and released from there");
    near(cut.step(0), 0, 1e-6f, "in its release time");
    Bench least(node("\"type\":\"trigger\",\"attack\":0.02,\"decay\":0,\"sustain\":1,\"release\":0.02,\"minLength\":0.05"));
    float y = 0;
    for (int i = 0; i <= 4; ++i) y = least.step(i == 0 ? 1.0f : 0.0f);
    near(y, 1, 1e-6f, "minLength keeps it on");
    least.step(0);
    near(least.step(0), 0.5f, 1e-5f, "and then lets go");

    // The re-trigger delay, and a second hit from where the first one stands.
    const auto hits = [](const std::string& delay) {
        Bench b(node("\"type\":\"trigger\",\"decay\":0.1,\"retriggerDelay\":" + delay));
        b.step(0);
        std::vector<float> out;
        for (int i = 0; i < 12; ++i) out.push_back(b.step(i == 0 || i == 5 ? 1.0f : 0.0f));
        return out;
    };
    near(hits("0.05")[5], 1, 1e-5f, "a hit as the re-trigger delay ends counts");
    near(hits("0.06")[5], 0.5f, 1e-5f, "a hit inside the re-trigger delay does not");
    Bench again(node("\"type\":\"trigger\",\"attack\":0.02,\"decay\":0.1"));
    again.step(0);
    for (int i = 0; i <= 7; ++i) y = again.step(i == 0 ? 1.0f : 0.0f);
    near(y, 0.5f, 1e-5f, "half way down");
    near(again.step(1), 0.4f, 1e-5f, "a second hit starts where the first stands");
    near(again.step(0), 0.7f, 1e-5f, "and rises from there");

    Bench falling(node("\"type\":\"trigger\",\"on\":\"falling\",\"threshold\":0.5,\"decay\":0.1"));
    near(falling.step(0), 0, 0, "a falling trigger does not fire on silence at the start");
    falling.step(1);
    near(falling.step(0.4f), 1, 0, "a falling trigger fires on the way down");
}

void testShapers() {
    Bench decay(node("\"type\":\"envelope\",\"method\":\"decay\",\"width\":0.1"));
    near(decay.step(-1), 1, 0, "envelope reads the size");
    float y = 0;
    for (int i = 0; i < 10; ++i) y = decay.step(0);
    near(y, 0.1f, 1e-4f, "envelope decays 90% in its width");
    near(decay.step(0.7f), 0.7f, 0, "envelope is never under its input");
    Bench window(node("\"type\":\"envelope\",\"width\":0.05"));
    window.step(1);
    for (int i = 0; i < 4; ++i) y = window.step(0);
    near(y, 1, 0, "envelope window holds the peak for its width");
    near(window.step(0), 0, 0, "and drops it after");
    Bench power(node("\"type\":\"envelope\",\"detect\":\"power\",\"width\":0.04"));
    for (int i = 0; i < 9; ++i) y = power.step(i % 2 == 0 ? 0.8f : 0.0f);
    near(y, 0.8f / std::sqrt(2.0f), 1e-5f, "envelope power is the rms over its width");

    Bench slope(node("\"type\":\"slope\""));
    near(slope.step(1), 0, 0, "slope of one value is 0");
    near(slope.step(1.5f), 50, 1e-3f, "slope is the change a second");

    Bench box(node("\"type\":\"filter\",\"shape\":\"box\",\"width\":0.04"));
    for (int i = 0; i < 6; ++i) box.step(0);
    box.step(1);
    near(box.step(1), 0.5f, 1e-6f, "box filter averages its width, past only");
    Bench bell(node("\"type\":\"filter\",\"width\":0.2"));
    for (int i = 0; i < 30; ++i) bell.step(0);
    const float first = bell.step(1);
    for (int i = 0; i < 4; ++i) bell.step(1);
    const float fifth = bell.step(1);
    for (int i = 0; i < 14; ++i) y = bell.step(1);
    check(first > 0.05f && first < 0.2f && fifth > first && fifth < 1.0f, "gaussian filter lags behind a step");
    near(y, 1, 1e-5f, "gaussian filter arrives in its width");
    near(Bench(node("\"type\":\"filter\"")).step(3), 3, 1e-6f, "filter starts on its input");
    Bench part(node("\"type\":\"filter\",\"shape\":\"box\",\"width\":0.02,\"effect\":0.5"));
    part.step(0);
    near(part.step(1), 0.75f, 1e-6f, "filter's effect is its share");

    Bench hold(node("\"type\":\"hold\"", "[\"a\",\"b\"]"));
    near(hold.step(5, 0), 0, 0, "hold is 0 before its first trigger");
    near(hold.step(2, 0.3f), 2, 0, "hold takes the value on the trigger");
    near(hold.step(7, 0.3f), 2, 0, "hold keeps it while the trigger stays up");
    hold.step(8, 0);
    near(hold.step(9, 1), 9, 0, "hold takes the next");

    // A spring at 1 Hz, barely damped, stands on the far side of its target half a turn on; the same whatever the hop.
    const std::string spring = "\"type\":\"spring\",\"frequency\":1,\"damping\":0.01";
    Bench fine(node(spring));
    Bench coarse(node(spring));
    coarse.dt = 0.05f;
    fine.step(0);
    coarse.step(0);
    for (int i = 0; i < 50; ++i) y = fine.step(1);
    near(y, 2, 0.05f, "spring swings past");
    float slow = 0;
    for (int i = 0; i < 10; ++i) slow = coarse.step(1);
    near(y, slow, 1e-5f, "spring is exact at any hop length");
    for (const char* damping : {"1", "3"}) {
        Bench stiff(node(std::string("\"type\":\"spring\",\"frequency\":1,\"damping\":") + damping));
        stiff.step(0);
        float top = 0;
        for (int i = 0; i < 1000; ++i) top = std::max(top, y = stiff.step(1));
        near(y, 1, 1e-3f, "a damped spring arrives");
        check(top <= 1.0f + 1e-5f, "a spring at or over critical damping never passes its target");
    }

    const std::string noise = "{\"id\":\"x\",\"type\":\"noise\",\"period\":0.1,\"seed\":3}";
    Bench n1(noise, 11);
    Bench n2(noise, 11);
    Bench n3(noise, 12);
    float low = 1;
    float high = -1;
    float jump = 0;
    float last = 0;
    bool same = true;
    bool other = false;
    for (int i = 0; i < 5000; ++i) {
        y = n1.step(0);
        same = same && y == n2.step(0);
        other = other || y != n3.step(0);
        low = std::min(low, y);
        high = std::max(high, y);
        if (i > 0) jump = std::max(jump, std::fabs(y - last));
        last = y;
    }
    check(same, "the same seed gives the same noise");
    check(other, "another play's seed gives another");
    check(low >= -1 && low < -0.9f && high <= 1 && high > 0.9f, "noise fills -1..1");
    check(jump < 0.31f, "smooth noise has no jump");
}

void testAreaAndCount() {
    Bench area(node("\"type\":\"area\",\"speed\":2", "[\"a\",\"b\"]"));
    float y = 0;
    for (int i = 0; i < 50; ++i) y = area.step(3);
    near(y, 3, 1e-5f, "area: 3 for half a second at speed 2");
    for (int i = 0; i < 25; ++i) y = area.step(-2);
    near(y, 2, 1e-5f, "area goes back down under 0");
    near(area.step(5, 0.3f), 0, 0, "area starts over on its reset");
    near(area.step(5, 0.3f), 0, 0, "and stays there while it is on");
    near(area.step(5), 0.1f, 1e-6f, "and adds up again after");
    Bench round(node("\"type\":\"area\",\"wrap\":1.5"));
    for (int i = 0; i < 200; ++i) y = round.step(1);
    near(y, 0.5f, 1e-5f, "area wraps");
    for (int i = 0; i < 100; ++i) y = round.step(-1);
    near(y, 1.0f, 1e-5f, "area wraps under 0");
    Bench most(node("\"type\":\"area\",\"speed\":1000000"));
    for (int i = 0; i < 200; ++i) y = most.step(1);
    near(y, 1.0e6f, 0, "area stops at a million");
    near(most.step(-1), 990000, 1, "and turns back from there at once");

    // Ten hours at the engine's own hop: where it stands and how far one more hop takes it, against the exact sum.
    constexpr long kHops = 10L * 3600 * 48000 / 512;
    Bench hours(node("\"type\":\"area\",\"speed\":0.25,\"wrap\":1"));
    Bench plain(node("\"type\":\"area\""));
    Bench turning("{\"id\":\"x\",\"type\":\"wave\",\"shape\":\"ramp\",\"frequency\":0.375}");
    hours.dt = plain.dt = turning.dt = HopTime{}.seconds;
    float turned = 0;
    for (long i = 0; i < kHops; ++i) {
        y = hours.step(0.3f);
        plain.step(0.3f);
        turned = turning.step(0);
    }
    const long double dt = static_cast<long double>(HopTime{}.seconds);
    const long double sum = static_cast<long double>(kHops) * dt * static_cast<long double>(0.3f);
    near(y, static_cast<float>(std::fmod(sum * 0.25L, 1.0L)), 1e-5f, "area is where it should be after ten hours");
    near(hours.step(0.3f) - y, static_cast<float>(dt * 0.3L * 0.25L), 1e-6f, "and still moves by a hop's worth");
    near(plain.step(0), static_cast<float>(sum), 0.002f, "area without a wrap after ten hours");
    near(turned, static_cast<float>(std::fmod(static_cast<long double>(kHops - 1) * dt * 0.375L, 1.0L)), 1e-5f, "a wave after ten hours");

    Bench count(node("\"type\":\"count\",\"threshold\":0.5,\"releaseThreshold\":0.2,\"wrap\":3", "[\"a\",\"b\"]"));
    std::vector<float> got;
    for (const float x : {0.0f, 0.5f, 0.6f, 0.9f, 0.3f, 0.7f, 0.2f, 0.7f, 0.0f, 0.8f}) got.push_back(count.step(x));
    check(got == std::vector<float>{0, 0, 1, 1, 1, 1, 1, 2, 2, 0}, "count: a rise past threshold, once until the release threshold, round at wrap");
    count.step(0);
    near(count.step(1, 1), 0, 0, "a reset with a hit is 0");
    near(count.step(1), 0, 0, "and that hit is not counted after");
    count.step(0);
    near(count.step(1), 1, 0, "the next one is");
    const auto after = [](const std::string& rest, int hits) {
        Bench b(node("\"type\":\"count\"" + rest));
        float v = 0;
        for (int i = 0; i < 2 * hits; ++i) v = b.step(i % 2 == 0 ? 0.3f : 0.0f);
        return v;
    };
    near(after("", 1000), 1000, 0, "count without a wrap");
    near(after(",\"step\":-1,\"wrap\":4", 1), 3, 0, "count down wraps");
    near(after(",\"step\":5000,\"wrap\":7", 1), 2, 0, "a step far over the wrap goes round to what is left");
    near(after(",\"step\":0.1,\"wrap\":1", 10), 0, 0, "ten steps of 0.1 come round");
    near(after(",\"step\":0.1,\"wrap\":1", 100003), 0.3f, 1e-4f, "and still do after ten thousand rounds");
    near(after(",\"step\":0.7,\"wrap\":7", 10), 0, 0, "ten steps of 0.7 come round");
    near(after(",\"step\":5,\"wrap\":3", 2), 1, 0, "a step over the wrap");
}

void testDelays() {
    // A tenth of a second at 0.01 a hop is ten hops.
    Bench delay(node("\"type\":\"delay\",\"time\":0.1"));
    bool late = true;
    for (int i = 0; i < 1000; ++i) late = delay.step(static_cast<float>(i + 1)) == (i < 10 ? 0.0f : static_cast<float>(i - 9)) && late;
    check(late, "delay gives its input as it was, 0 before there was any");
    near(Bench(node("\"type\":\"delay\",\"time\":0")).step(3), 3, 0, "a delay of 0 is its input");
    // The longest one at the engine's fastest hop (512 samples just under 88.2 kHz) fits, and so does a one-hop hit in one piece.
    Bench longest(node("\"type\":\"delay\",\"time\":2"));
    longest.dt = 512.0f / 88000.0f;
    int at = -1;
    float sum = 0;
    for (int i = 0; i < 1000; ++i) {
        const float y = longest.step(i == 0 ? 0.8f : 0.0f);
        sum += y;
        if (y > 0.0f) at = i;
    }
    check(at == 344 && sum == 0.8f, "the longest delay at the fastest hop is two seconds");

    Bench echo(node("\"type\":\"echo\",\"time\":0.05,\"feedback\":0.5"));
    std::vector<float> tail;
    for (int i = 0; i < 2000; ++i) tail.push_back(echo.step(i == 0 ? 0.8f : 0.0f));
    near(tail[0], 0.8f, 0, "echo passes its input on");
    near(tail[5], 0.4f, 1e-6f, "its first repeat");
    near(tail[10], 0.2f, 1e-6f, "and its second");
    near(tail[4] + tail[6], 0, 0, "nothing between them");
    near(tail[1999], 0, 0, "and it ends");
    Bench loud(node("\"type\":\"echo\",\"time\":0.02,\"feedback\":0.9"));
    float most = 0;
    for (int i = 0; i < 20000; ++i) most = std::max(most, loud.step(1));
    near(most, 10, 1e-3f, "the most feedback on a held 1 stops at 10");
}

void testWave() {
    const auto wave = [](const std::string& rest) { return Bench("{\"id\":\"x\",\"type\":\"wave\"," + rest + "}"); };
    // 1 Hz at 0.01 a hop: hop i is i hundredths of a cycle.
    const auto at = [&](const std::string& rest, int hop) {
        Bench b = wave(rest);
        float y = 0;
        for (int i = 0; i <= hop; ++i) y = b.step(0);
        return y;
    };
    near(at("\"shape\":\"sine\"", 0), 0, 0, "sine starts at 0");
    near(at("\"shape\":\"sine\"", 25), 1, 1e-5f, "sine at a quarter");
    near(at("\"shape\":\"sine\",\"phase\":0.5", 25), -1, 1e-5f, "sine half a cycle on");
    near(at("\"shape\":\"triangle\"", 25), 1, 1e-5f, "triangle at a quarter");
    near(at("\"shape\":\"triangle\"", 40), 0.4f, 1e-5f, "triangle on its way down");
    near(at("\"shape\":\"triangle\"", 75), -1, 1e-5f, "triangle at three quarters");
    near(at("\"shape\":\"ramp\"", 80), 0.8f, 1e-5f, "ramp");
    near(at("\"shape\":\"ramp\"", 100), 0, 1e-6f, "ramp starts over");
    near(at("\"shape\":\"square\",\"width\":0.25", 24), 1, 0, "square is up for its width");
    near(at("\"shape\":\"square\",\"width\":0.25", 26), -1, 0, "and down after");
    Bench pulse = wave("\"shape\":\"pulse\",\"frequency\":2");
    int fired = 0;
    for (int i = 0; i < 1000; ++i) {
        if (pulse.step(0) == 1.0f) fired += i % 50 == 0 ? 1 : 1000;
    }
    check(fired == 20, "pulse is on for one hop as each cycle starts");
    Bench reset(node("\"type\":\"wave\",\"shape\":\"ramp\""));
    for (int i = 0; i < 30; ++i) reset.step(0);
    near(reset.step(0.4f), 0, 0, "a reset starts the wave over");
    near(reset.step(0), 0.01f, 1e-6f, "from there");

    // In beats, on a beat clock of 90 a minute: hop i is 0.015 i beats.
    const auto beatAt = [](int i) { return static_cast<float>(std::fmod(0.015 * i, 1.0)); };
    Bench beats = wave("\"shape\":\"ramp\",\"timing\":\"beats\",\"beats\":4");
    Bench ticks = wave("\"shape\":\"pulse\",\"timing\":\"beats\"");
    bool with = true;
    int ticked = 0;
    for (int i = 0; i < 6000; ++i) {
        beats.frame.beatPhase = ticks.frame.beatPhase = beatAt(i);
        const float off = beats.step(0) - static_cast<float>(std::fmod(0.015 * i / 4.0, 1.0));
        with = with && std::fabs(off - std::round(off)) < 1e-4f;
        ticked += ticks.step(0) > 0.0f ? 1 : 0;
    }
    check(with, "a wave of 4 beats goes round once in 4 beats, on the beat clock");
    check(ticked == 90, "a wave of a beat ticks once a beat");
    // The clock steps back a little (the tracker corrects itself): no second tick, and never backward. Then it jumps.
    float last = -1;
    bool forward = true;
    int again = 0;
    Bench smooth = wave("\"shape\":\"ramp\",\"timing\":\"beats\",\"beats\":256");
    Bench tick = wave("\"shape\":\"pulse\",\"timing\":\"beats\"");
    for (const float phase : {0.95f, 0.99f, 0.01f, 0.98f, 0.99f, 0.02f, 0.05f, 0.5f, 0.52f, 0.54f, 0.56f, 0.58f, 0.6f, 0.62f}) {
        smooth.frame.beatPhase = tick.frame.beatPhase = phase;
        const float y = smooth.step(0) * 256.0f;
        forward = forward && y >= last && (last < 0.0f || y - last < 0.11f);
        last = y;
        again += tick.step(0) > 0.0f ? 1 : 0;
    }
    check(forward, "a clock that corrects itself or jumps never turns the wave back or makes it jump");
    check(again == 1, "and a beat ticks once");
    near(last, 1.62f, 1e-4f, "the wave has caught up");
    // Corrected every tenth hop for a hundred beats, it gains and loses none.
    Bench shaken = wave("\"shape\":\"ramp\",\"timing\":\"beats\",\"beats\":256");
    for (int i = 0; i <= 6660; ++i) {
        shaken.frame.beatPhase = static_cast<float>(std::fmod(1.0 + 0.015 * i - (i % 10 == 5 ? 0.05 : 0.0), 1.0));
        last = shaken.step(0) * 256.0f;
    }
    near(last, 99.9f, 1e-3f, "a wave keeps count over a clock that corrects itself");
    // No beat and no hits: the clock stands still, and so does the wave.
    Bench still = wave("\"timing\":\"beats\"");
    still.frame.beatPhase = 0.25f;
    for (int i = 0; i < 100; ++i) last = still.step(0);
    near(last, 1, 1e-6f, "a clock that stands still holds the wave");
}

// Two numbers and the frame's bass as the index.
void testChoosers() {
    const auto of = [](const char* type, float index) {
        Bench b("{\"id\":\"c\",\"type\":\"constant\",\"value\":10},{\"id\":\"d\",\"type\":\"constant\",\"value\":-4}," +
                node(std::string("\"type\":\"") + type + "\"", "[\"a\",\"b\",\"c\",\"d\"]"));
        return b.step(index, 2);
    };
    near(of("switch", 0), 2, 0, "switch 0 is the first value");
    near(of("switch", 0.99f), 2, 0, "switch rounds down");
    near(of("switch", 1), 10, 0, "switch 1 is the second");
    near(of("switch", 0.99999f), 10, 0, "a hair under a whole number is that number");
    near(of("switch", -3), 2, 0, "switch under 0 is the first");
    near(of("switch", 99), -4, 0, "switch past the end is the last");
    near(of("blend", 0), 2, 0, "blend 0 is the first value");
    near(of("blend", 0.25f), 4, 1e-5f, "blend a quarter of the way");
    near(of("blend", 1.5f), 3, 1e-5f, "blend half way between the second and the third");
    near(of("blend", 2), -4, 0, "blend at the last");
    near(of("blend", 7), -4, 0, "blend past the end");
    near(of("blend", -7), 2, 0, "blend before the start");
}

void testLogic() {
    const auto table = [](const char* op, bool one = false) {
        std::string got;
        for (const auto& [a, b] : {std::pair{0.0f, 0.0f}, {1.0f, 0.0f}, {0.0f, 1.0f}, {1.0f, 1.0f}}) {
            got += Bench(node(std::string("\"type\":\"logic\",\"op\":\"") + op + "\"", one ? "\"a\"" : "[\"a\",\"b\"]")).step(a, b) == 1.0f ? '1' : '0';
        }
        return got;
    };
    check(table("and") == "0001", "logic and");
    check(table("or") == "0111", "logic or");
    check(table("xor") == "0110", "logic xor");
    check(table("not", true) == "1010", "logic not");
    check(table("greater") == "0100", "logic greater");
    check(table("less") == "0010", "logic less");
    Bench gate(node("\"type\":\"logic\",\"threshold\":0.6,\"releaseThreshold\":0.3"));
    std::string got;
    for (const float x : {0.5f, 0.6f, 0.7f, 0.4f, 0.3f, 0.5f, 0.61f}) got += gate.step(x) == 1.0f ? '1' : '0';
    check(got == "0011001", "logic: on past threshold, off at the release threshold (" + got + ")");
}

void testPush() {
    // A hit of 1 for one hop takes it out to 1 whatever the damping, and it settles at 0.
    for (const char* damping : {"0.05", "0.3", "0.9999", "1", "1.0001", "3"}) {
        Bench hit(node(std::string("\"type\":\"spring\",\"mode\":\"push\",\"frequency\":1,\"damping\":") + damping));
        float top = 0;
        float y = 0;
        for (int i = 0; i < 6000; ++i) top = std::max(top, y = hit.step(i == 0 ? 1.0f : 0.0f));
        near(top, 1, 2e-3f, std::string("a push of 1 goes out to 1, damping ") + damping);
        near(y, 0, 1e-3f, "and comes back to rest");
    }
    // The same rise over many hops, held or let go, is the one push; a fall is none; under 0 it pushes the other way.
    const std::string push = "\"type\":\"spring\",\"mode\":\"push\",\"frequency\":0.2,\"damping\":0.3";
    Bench once(node(push));
    Bench slowly(node(push));
    Bench down(node(push));
    float a = 0;
    float b = 0;
    float c = 0;
    for (int i = 0; i < 100; ++i) {
        a = once.step(i == 0 ? 0.8f : 0.0f);
        b = slowly.step(std::min(0.8f, 0.2f * static_cast<float>(i + 1)));
        c = down.step(i == 0 ? -0.8f : 0.0f);
    }
    near(b, a, 0.01f, "a rise over four hops pushes as one does");
    near(c, -a, 1e-6f, "a push under 0 goes the other way");
}

void testKnobs() {
    const std::string knob = "{\"id\":\"k\",\"type\":\"knob\",\"label\":\"Punch\",\"min\":-2,\"max\":6,\"default\":2},{\"id\":\"o\",\"type\":\"out\",\"in\":\"k\",\"target\":\"zoom\"}";
    const Loaded loaded = loadForParams(graph("{\"id\":\"plain\",\"type\":\"knob\"}," + knob));
    check(loaded.program != nullptr, loaded.error.text());
    if (!loaded.program) return;
    const std::vector<Program::Knob>& knobs = loaded.program->knobs;
    check(knobs.size() == 2 && knobs[0].id == "plain" && knobs[0].label == "plain" && knobs[0].min == 0 && knobs[0].max == 1 && knobs[0].fallback == 0,
          "a bare knob is 0 to 1, starts at its lowest and is named by its id");
    check(knobs[1].id == "k" && knobs[1].label == "Punch" && knobs[1].min == -2 && knobs[1].max == 6 && knobs[1].fallback == 2, "a program lists its knobs");

    GraphPlayer live;
    check(!live.setKnob("k", 1), "no graph, no knob");
    live.set(loaded.program);
    std::int64_t position = 0;
    const GeodeSoundFrame f = [] {
        GeodeSoundFrame quiet{};
        quiet.drive = 1.0f;
        return quiet;
    }();
    const auto hop = [&](GraphPlayer& player) {
        position += 512;
        player.hop(f, {kDt, 20000.0f}, position, 512);
        player.at(position + 512);
        return player.out(0);
    };
    near(hop(live), 2, 0, "a knob starts at its default");
    check(!live.setKnob("gone", 1) && !live.setKnob("k", std::nanf("")) && !live.setKnob("o", 1), "only a knob turns, and only to a number");
    check(live.setKnob("k", 6), "a knob is turned by its id");
    const float first = hop(live);
    check(first > 2 && first < 3, "a turn eases in");
    float y = 0;
    for (int i = 0; i < 9; ++i) y = hop(live);
    near(y, 5.6f, 1e-3f, "90% of the way in its time");
    for (int i = 0; i < 100; ++i) y = hop(live);
    near(y, 6, 0, "and arrives exactly");
    live.setKnob("k", 99);
    for (int i = 0; i < 100; ++i) y = hop(live);
    near(y, 6, 0, "a knob is held to its range");
    live.setKnob("k", -1);
    live.restart();
    near(hop(live), -1, 0, "after a seek it stands where it was turned to, with no ease");
    live.play(77);
    near(hop(live), -1, 0, "and after a new play");

    // What the screen's setup carries: another player given it plays the same from the first hop.
    Setup setup(loaded.program);
    check(setup.turn("k", -1) && !setup.turn("gone", 0) && setup.knobs[1] == -1.0f && setup.knobs[0] == 0.0f, "a setup is turned by id");
    GraphPlayer exported;
    exported.set(setup);
    near(hop(exported), hop(live), 0, "an export given the setup shows what the screen does, from its first hop");
    exported.set(loaded.program);
    near(hop(exported), 2, 0, "a graph set without a setup is at its defaults");
    exported.setKnobs(setup.knobs);
    exported.set(nullptr);
    check(!exported.loaded() && !exported.setKnob("k", 1), "and its knobs go with it");
}

void refused(const std::string& text, const std::string& where, const std::string& why) {
    const Loaded loaded = loadForParams(text);
    if (loaded.program == nullptr && loaded.error.node == where && loaded.error.message.find(why) != std::string::npos) return;
    std::printf("FAIL wants node \"%s\" refused for \"%s\", got %s\n", where.c_str(), why.c_str(),
                loaded.program ? "a graph" : loaded.error.text().c_str());
    ++failures;
}

void testErrors() {
    const std::string a = "{\"id\":\"a\",\"type\":\"source\",\"source\":\"bass\"}";
    refused("", "", "not a JSON object");
    refused("[]", "", "not a JSON object");
    refused("{\"format\":\"other\",\"version\":1,\"nodes\":[]}", "", "format must be");
    refused("{\"format\":\"geode-sound-nodes\",\"nodes\":[]}", "", "version");
    refused("{\"format\":\"geode-sound-nodes\",\"version\":2,\"nodes\":[]}", "", "newer than this app reads");
    refused("{\"format\":\"geode-sound-nodes\",\"version\":1}", "", "nodes must be a list");
    refused("{\"format\":\"geode-sound-nodes\",\"version\":1,\"nodes\":[],\"x\":1}", "", "no setting \"x\"");
    refused(graph("3"), "", "must be an object");
    refused(graph("{\"type\":\"slope\"}"), "", "id must be");
    refused(graph("{\"id\":\"a b\",\"type\":\"slope\"}"), "", "id must be");
    refused(graph("{\"id\":\"q\"}"), "q", "type is missing");
    refused(graph("{\"id\":\"q\",\"type\":\"wobble\"}"), "q", "no node type \"wobble\"");
    refused(graph(a + "," + a), "a", "another node has this id");
    refused(graph("{\"id\":\"q\",\"type\":\"source\"}"), "q", "source is missing");
    refused(graph("{\"id\":\"q\",\"type\":\"source\",\"source\":\"kazoo\"}"), "q", "no sound source \"kazoo\"");
    refused(graph("{\"id\":\"q\",\"type\":\"source\",\"source\":\"waveform\"}"), "q", "no sound source");
    refused(graph("{\"id\":\"q\",\"type\":\"source\",\"source\":\"bass\",\"index\":1}"), "q", "takes no index");
    refused(graph("{\"id\":\"q\",\"type\":\"source\",\"source\":\"chroma\",\"index\":12}"), "q", "ends at 11");
    refused(graph("{\"id\":\"q\",\"type\":\"source\",\"source\":\"chroma\",\"index\":1.5}"), "q", "whole number");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"lag\",\"in\":\"a\",\"rise\":-1}"), "q", "rise is -1, outside 0 to 60 s");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"lag\",\"in\":\"a\",\"rise\":NaN}"), "q", "rise must be a number");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"lag\",\"in\":\"a\",\"rize\":1}"), "q", "lag has no setting \"rize\"");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"math\",\"in\":\"a\",\"op\":\"mod\"}"), "q", "op must be one of: add, subtract");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"remap\",\"in\":\"a\",\"clamp\":1}"), "q", "true or false");
    refused(graph("{\"id\":\"q\",\"type\":\"slope\"}"), "q", "slope takes 1 input");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"hold\",\"in\":\"a\"}"), "q", "the value, then the trigger");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"noise\",\"in\":\"a\"}"), "q", "takes no input");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"math\",\"in\":[\"a\",\"a\",\"a\",\"a\",\"a\",\"a\",\"a\",\"a\",\"a\"]}"), "q", "1 to 8 inputs");
    refused(graph("{\"id\":\"q\",\"type\":\"slope\",\"in\":\"gone\"}"), "q", "\"gone\", and there is no such node");
    refused(graph(a + ",{\"id\":\"o\",\"type\":\"out\",\"in\":\"a\",\"target\":\"zoom\"},{\"id\":\"q\",\"type\":\"slope\",\"in\":\"o\"}"), "q", "feeds no node");
    refused(graph("{\"id\":\"q\",\"type\":\"slope\",\"in\":\"q\"}"), "q", "loop: q -> q");
    refused(graph(a + ",{\"id\":\"after\",\"type\":\"slope\",\"in\":\"p\"},{\"id\":\"p\",\"type\":\"math\",\"in\":[\"a\",\"q\"]},{\"id\":\"q\",\"type\":\"slope\",\"in\":\"p\"}"),
            "q", "loop: q -> p -> q");
    refused(graph("{\"id\":\"q\",\"type\":\"band\",\"low\":200,\"high\":100}"), "q", "high must be above low");
    refused(graph("{\"id\":\"q\",\"type\":\"band\",\"low\":5}"), "q", "outside 20 to 20000 Hz");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"remap\",\"in\":\"a\",\"fromLow\":1}"), "q", "must differ");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"limit\",\"in\":\"a\",\"min\":2}"), "q", "max must be above min");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"trigger\",\"in\":\"a\",\"releaseThreshold\":1}"), "q", "must not be above threshold");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"trigger\",\"in\":\"a\",\"sustain\":2}"), "q", "sustain must not be above peak");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"curve\",\"in\":\"a\"}"), "q", "points is missing");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"curve\",\"in\":\"a\",\"points\":[[0,0]]}"), "q", "2 to 16 pairs");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"curve\",\"in\":\"a\",\"points\":[[0,0],[0,1]]}"), "q", "x must rise");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"curve\",\"in\":\"a\",\"points\":[[0,0],[1]]}"), "q", "pair of numbers");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"out\",\"in\":\"a\"}"), "q", "target is missing");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"out\",\"in\":\"a\",\"target\":\"nothing\"}"), "q", "no target \"nothing\"");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"out\",\"in\":\"a\",\"target\":\"strobe\"}"), "q", "no target \"strobe\"");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"out\",\"in\":\"a\",\"target\":\"colorShift\",\"mode\":\"multiply\"}"), "q", "only be added");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"out\",\"in\":\"a\",\"target\":\"zoom\",\"amount\":9}"), "q", "outside -2 to 2");
    refused(graph("{\"id\":\"q\",\"type\":\"constant\",\"pos\":[1]}"), "q", "pos must be");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"area\",\"in\":[\"a\",\"a\",\"a\"]}"), "q", "area takes 1 or 2 inputs: the value, then the reset");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"area\",\"in\":\"a\",\"wrap\":-1}"), "q", "wrap is -1, outside 0 to");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"count\",\"in\":\"a\",\"releaseThreshold\":1}"), "q", "must not be above threshold");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"delay\",\"in\":\"a\",\"time\":2.1}"), "q", "time is 2.1, outside 0 to 2 s");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"echo\",\"in\":\"a\",\"feedback\":1}"), "q", "feedback is 1, outside 0 to 0.9");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"wave\",\"in\":[\"a\",\"a\"]}"), "q", "wave takes at most 1 input: the reset");
    refused(graph("{\"id\":\"q\",\"type\":\"wave\",\"frequency\":0}"), "q", "outside 0.001 to 20 Hz");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"switch\",\"in\":[\"a\",\"a\"]}"), "q", "switch takes 3 to 8 inputs: the index, then the values");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"blend\",\"in\":\"a\"}"), "q", "the index, then the values");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"logic\",\"in\":[\"a\",\"a\"],\"op\":\"not\"}"), "q", "not takes 1 input");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"logic\",\"in\":\"a\",\"op\":\"less\"}"), "q", "take 2 inputs");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"logic\",\"in\":\"a\",\"releaseThreshold\":0.6}"), "q", "must not be above threshold");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"spring\",\"in\":\"a\",\"mode\":\"kick\"}"), "q", "one of: follow, push");
    refused(graph("{\"id\":\"q\",\"type\":\"knob\",\"min\":1}"), "q", "max must be above min");
    refused(graph("{\"id\":\"q\",\"type\":\"knob\",\"default\":2}"), "q", "default must be between");
    refused(graph("{\"id\":\"q\",\"type\":\"knob\",\"label\":3}"), "q", "label must be text");
    refused(graph("{\"id\":\"q\",\"type\":\"knob\",\"label\":\"\"}"), "q", "one line of 1 to 80 bytes");
    refused(graph("{\"id\":\"q\",\"type\":\"knob\",\"label\":\"a\\nb\"}"), "q", "one line of 1 to 80 bytes");
    refused(graph("{\"id\":\"q\",\"type\":\"knob\",\"label\":\"" + std::string(81, 'x') + "\"}"), "q", "one line of 1 to 80 bytes");
    // A bound itself is inside, and a message spells it as the page does.
    check(loadForParams(graph(a + ",{\"id\":\"q\",\"type\":\"spring\",\"in\":\"a\",\"frequency\":0.05,\"damping\":0.01}")).program != nullptr, "a spring at its lowest");
    check(loadForParams(graph(a + ",{\"id\":\"q\",\"type\":\"function\",\"in\":\"a\",\"function\":\"log\",\"base\":1.1}")).program != nullptr, "the lowest base");
    refused(graph(a + ",{\"id\":\"q\",\"type\":\"function\",\"in\":\"a\",\"base\":0.5}"), "q", "base is 0.5, outside 1.1 to 1000");
}

// Documents no text could give, as an editor's mistake would: compile() names what is wrong, write() gives nothing.
void testDocuments() {
    const auto start = [] {
        Error error;
        return *parse(graph("{\"id\":\"a\",\"type\":\"source\",\"source\":\"bass\"},{\"id\":\"q\",\"type\":\"lag\",\"in\":\"a\",\"rise\":1},"
                            "{\"id\":\"c\",\"type\":\"curve\",\"in\":\"q\",\"points\":[[0,0],[1,1]]},{\"id\":\"m\",\"type\":\"math\",\"in\":\"c\",\"op\":\"min\"},"
                            "{\"id\":\"f\",\"type\":\"remap\",\"in\":\"m\",\"clamp\":true},{\"id\":\"o\",\"type\":\"out\",\"in\":\"f\",\"target\":\"zoom\"}"),
                      error);
    };
    enum { kA, kQ, kC, kM, kF, kO };
    Error error;
    check(compile(start(), &paramTarget, error) != nullptr, "the document is good to begin with: " + error.text());
    const auto wrong = [&](const auto& change, const std::string& where, const std::string& why) {
        Document document = start();
        change(document.nodes);
        const bool said = compile(document, &paramTarget, error) == nullptr && error.node == where && error.message.find(why) != std::string::npos;
        check(said, "a document refused for \"" + why + "\", got " + error.text());
        check(write(document).empty(), "and not written: " + why);
    };
    using Nodes = std::vector<Document::Node>;
    const double nan = std::nan("");
    wrong([](Nodes& n) { n[kQ].type = static_cast<NodeType>(200); }, "q", "no such node type");
    wrong([](Nodes& n) { n[kQ].id = std::string(5000, 'x'); }, "", "id must be");
    wrong([](Nodes& n) { n[kQ].id.clear(); }, "", "id must be");
    wrong([](Nodes& n) { n[kQ].settings[0].place = 99; }, "q", "does not have");
    wrong([](Nodes& n) { n[kQ].settings[0].place = -1; }, "q", "does not have");
    wrong([](Nodes& n) { n[kQ].settings.push_back(n[kQ].settings[0]); }, "q", "rise is given twice");
    wrong([&](Nodes& n) { n[kQ].settings[0].number = nan; }, "q", "rise must be a number");
    wrong([](Nodes& n) { n[kQ].settings[0].number = 1e300; }, "q", "outside 0 to 60 s");
    wrong([](Nodes& n) { n[kM].settings[0].number = 7; }, "m", "op must be one of");
    wrong([](Nodes& n) { n[kM].settings[0].number = 0.5; }, "m", "op must be one of");
    wrong([&](Nodes& n) { n[kM].settings[0].number = nan; }, "m", "op must be one of");
    wrong([](Nodes& n) { n[kF].settings[0].number = 0.5; }, "f", "true or false");
    wrong([](Nodes& n) { n[kC].settings[0].points.clear(); }, "c", "2 to 16 pairs, not 0");
    wrong([](Nodes& n) { n[kC].settings[0].points.assign(17, {0, 0}); }, "c", "2 to 16 pairs, not 17");
    wrong([&](Nodes& n) { n[kC].settings[0].points[1].first = nan; }, "c", "out of range");
    wrong([](Nodes& n) { n[kC].settings[0].points[1].first = -1; }, "c", "x must rise");
    wrong([](Nodes& n) { n[kC].settings.clear(); }, "c", "points is missing");
    wrong([](Nodes& n) { n[kA].settings.clear(); }, "a", "source is missing");
    wrong([](Nodes& n) { n[kA].settings[0].word.clear(); }, "a", "source must be a name");
    wrong([](Nodes& n) { n[kO].settings.clear(); }, "o", "target is missing");
    wrong([](Nodes& n) { n[kQ].in.assign(1000, "a"); }, "q", "takes 1 input");
    wrong([&](Nodes& n) { n[kQ].pos = {0.0, nan}; }, "q", "pos must be");
    wrong([](Nodes& n) { n.resize(100); }, "", "over the limit of 64");
    Document named = start();
    named.name = std::string(kMaxNameBytes + 1, 'x');
    check(compile(named, nullptr, error) == nullptr, "a document's name is held to its length");
}

void testCapacity() {
    const auto chain = [](int count, const std::string& rest) {
        std::string nodes = "{\"id\":\"n0\",\"type\":\"source\",\"source\":\"bass\"}";
        for (int i = 1; i < count; ++i) nodes += ",{\"id\":\"n" + std::to_string(i) + "\",\"in\":\"n" + std::to_string(rest.empty() ? i - 1 : 0) + "\"," + (rest.empty() ? "\"type\":\"slope\"" : rest) + "}";
        return graph(nodes);
    };
    check(loadForParams(graph("")).program != nullptr, "an empty graph loads");
    check(loadForParams(chain(kMaxNodes, "")).program != nullptr, "a full graph loads");
    refused(chain(kMaxNodes + 1, ""), "", "over the limit of 64");
    check(loadForParams(chain(kMaxHistories + 1, "\"type\":\"filter\"")).program != nullptr, "16 filters load");
    refused(chain(kMaxHistories + 2, "\"type\":\"filter\""), "n17", "over the limit of 16 envelopes and filters");
    check(loadForParams(chain(kMaxOuts + 1, "\"type\":\"out\",\"target\":\"zoom\"")).program != nullptr, "as many outs as it may have load");
    refused(chain(kMaxOuts + 2, "\"type\":\"out\",\"target\":\"zoom\""), "n25", "over the limit of 24 outs");
    // chain() makes its own first node, which feeds the rest.
    check(loadForParams(chain(kMaxDelays + 1, "\"type\":\"echo\"")).program != nullptr, "8 echoes load");
    refused(chain(kMaxDelays + 2, "\"type\":\"delay\""), "n9", "over the limit of 8 delays and echoes");
    const auto knobs = [](int count) {
        std::string nodes;
        for (int i = 0; i < count; ++i) nodes += (i > 0 ? ",{\"id\":\"k" : "{\"id\":\"k") + std::to_string(i) + "\",\"type\":\"knob\"}";
        return graph(nodes);
    };
    check(loadForParams(knobs(kMaxKnobs)).program != nullptr, "8 knobs load");
    refused(knobs(kMaxKnobs + 1), "k8", "over the limit of 8 knobs");
    refused(std::string(kMaxTextBytes + 1, ' '), "", "over 64 KB");
    refused(std::string(5000, '['), "", "not a JSON object");
}

std::string readFile(const std::string& path) {
    std::ifstream in(path, std::ios::binary);
    std::ostringstream text;
    text << in.rdbuf();
    return text.str();
}

struct Example {
    const char* file;
    std::string text;
    std::shared_ptr<const Program> program;
};

std::vector<Example> examples(const std::string& dir) {
    std::vector<Example> out;
    for (const char* file : {"kick_punch.json", "bass_glow.json", "melody_drift.json", "turn_and_kick.json", "flying_particles.json"}) {
        Example e{file, readFile(dir + file), nullptr};
        const Loaded loaded = loadForParams(e.text);
        check(loaded.program != nullptr, std::string(file) + " loads: " + loaded.error.text());
        if (!loaded.program) std::exit(1);
        e.program = loaded.program;
        Error error;
        const std::optional<Document> document = parse(e.text, error);
        check(document && write(*document) == e.text, std::string(file) + " comes back from write() as it was, positions too");
        out.push_back(std::move(e));
    }
    // And one with a node of every kind, so that each is in the round trip, the hostile text, the frame rates and the reset.
    Example every{"every kind", graph(R"(
        {"id":"kick","type":"source","source":"kick"},{"id":"bass","type":"band","low":30,"high":160},{"id":"one","type":"constant","value":1},
        {"id":"turn","type":"knob","label":"T\u00fcrn \"it\"","min":0,"max":3,"default":1},
        {"id":"travel","type":"area","in":["bass","long"],"speed":0.5,"wrap":1},{"id":"hits","type":"count","in":["kick","long"],"wrap":3},
        {"id":"late","type":"delay","in":"kick","time":0.2},{"id":"again","type":"echo","in":"late","time":0.15,"feedback":0.7},
        {"id":"sway","type":"wave","shape":"triangle","timing":"beats","beats":2},{"id":"long","type":"wave","in":"kick","shape":"pulse","frequency":0.2},
        {"id":"pick","type":"switch","in":["hits","sway","travel","again"]},{"id":"mix","type":"blend","in":["turn","pick","again","noise"]},
        {"id":"both","type":"logic","in":["bass","sway"],"op":"or"},{"id":"push","type":"spring","in":"again","mode":"push"},
        {"id":"noise","type":"noise","period":0.3},{"id":"sum","type":"math","in":["mix","both","push"],"op":"add"},
        {"id":"range","type":"remap","in":"sum","toHigh":0.5},{"id":"fn","type":"function","in":"range","function":"abs"},
        {"id":"curve","type":"curve","in":"fn","points":[[0,0],[1,0.7],[3,1]]},{"id":"lag","type":"lag","in":"curve","overshootRise":0.2},
        {"id":"env","type":"envelope","in":"lag"},{"id":"hit","type":"trigger","in":"kick"},{"id":"slope","type":"slope","in":"env"},
        {"id":"soft","type":"filter","in":"slope"},{"id":"lim","type":"limit","in":"soft","min":-1},{"id":"held","type":"hold","in":["lim","hit"]},
        {"id":"all","type":"math","in":["held","env","hit"],"op":"add"},{"id":"o1","type":"out","in":"all","target":"zoom"},
        {"id":"o2","type":"out","in":"travel","target":"colorShift","amount":2},
        {"id":"eq","type":"source","source":"eq","all":true},{"id":"low","type":"select","in":"eq","first":1,"count":6},
        {"id":"six","type":"bands","low":40,"high":9000,"detect":"rms","count":6},{"id":"wild","type":"noise","count":6,"period":0.2},
        {"id":"mixed","type":"math","in":["six","low","wild","one","near"],"op":"multiply"},{"id":"heard","type":"channel","channel":"noteLevel[0..5]"},
        {"id":"near","type":"range","in":"heard","memory":4},{"id":"slow","type":"lag","in":"mixed","fall":0.4},
        {"id":"rip","type":"spread","in":"hit","count":5,"delay":0.03},{"id":"joined","type":"merge","in":["slow","rip","one"]},
        {"id":"soften","type":"filter","in":"joined","width":0.05},{"id":"one2","type":"combine","in":"soften","op":"length"},
        {"id":"o3","type":"out","in":"one2","target":"warp","level":"sound"})"), nullptr};
    Error error;
    const std::optional<Document> document = parse(every.text, error);
    check(document.has_value(), "every kind reads: " + error.text());
    if (!document) std::exit(1);
    for (const NodeInfo& info : nodeTypes()) {
        const auto of = [&](const Document::Node& n) { return n.type == info.type; };
        check(std::any_of(document->nodes.begin(), document->nodes.end(), of), std::string("the graph of every kind has a ") + info.name);
    }
    every.text = write(*document);
    const std::optional<Document> back = parse(every.text, error);
    check(back && write(*back) == every.text, "every kind comes back from write(): " + error.text());
    every.program = compile(*document, &paramTarget, error);
    check(every.program != nullptr, "every kind compiles: " + error.text());
    if (!every.program) std::exit(1);
    out.push_back(std::move(every));
    return out;
}

// Cut, spliced and overwritten text: a refusal or a graph, never a crash, and a graph always gives numbers.
void testHostile(const std::vector<Example>& all) {
    std::mt19937 rng(20261228);
    const auto below = [&](size_t n) { return static_cast<size_t>(rng() % static_cast<std::uint32_t>(n)); };
    const std::string pieces[] = {"\"", "{", "}", "[", "]", ",", ":", "-", "0", "1e9", "1e999", "NaN", "null", "true", "\"in\"", "\"kick\"", "\"hit\"", "\\u0000"};
    GeodeSoundFrame frame{};
    int loaded = 0;
    bool numbers = true;
    for (int round = 0; round < 20000; ++round) {
        std::string text = all[below(all.size())].text;
        for (size_t edits = 1 + below(3); edits > 0; --edits) {
            const size_t at = below(text.size());
            switch (below(4)) {
                case 0: text.erase(at, 1 + below(12)); break;
                case 1: text.insert(at, pieces[below(std::size(pieces))]); break;
                case 2: text[at] = static_cast<char>(below(256)); break;
                default: text.replace(at, 1 + below(4), pieces[below(std::size(pieces))]); break;
            }
            if (text.empty()) text = " ";
        }
        const Loaded result = loadForParams(text);
        if (!result.program) {
            if (result.error.message.empty()) check(false, "a refusal says why");
            continue;
        }
        ++loaded;
        auto runner = std::make_unique<NodeRunner>(result.program);
        runner->reset(1);
        for (int i = 0; i < 20; ++i) {
            float* f = reinterpret_cast<float*>(&frame);
            for (int k = 0; k < GEODE_SOUND_FRAME_FLOATS; ++k) f[k] = static_cast<float>(rng() % 1000) / 500.0f;
            runner->step(frame, {kDt, 20000.0f});
            runner->settle(kDt);
            for (size_t o = 0; o < result.program->outs.size(); ++o) numbers = numbers && std::isfinite(runner->out(static_cast<int>(o)));
        }
    }
    check(loaded > 100, "some of the edited graphs still load");
    check(numbers, "every graph that loads gives numbers");
}

// Kick, bass line and a tune, `seconds` of stereo at 48 kHz.
std::vector<float> music(int seconds) {
    constexpr int kRate = 48000;
    std::vector<float> pcm(static_cast<size_t>(2 * kRate * seconds));
    const float notes[] = {330.0f, 392.0f, 494.0f, 587.0f, 440.0f};
    for (int i = 0; i < kRate * seconds; ++i) {
        const float t = static_cast<float>(i) / static_cast<float>(kRate);
        const float beat = std::fmod(t, 0.53f);
        const float tau = 2.0f * std::numbers::pi_v<float>;
        const float kick = 0.8f * std::exp(-beat * 14.0f) * std::sin(tau * (50.0f * beat + 6.0f * (1.0f - std::exp(-beat * 30.0f))));
        const float bass = 0.2f * std::sin(tau * 82.0f * t) * (0.5f + 0.5f * std::sin(tau * 0.4f * t));
        const float tune = 0.15f * std::sin(tau * notes[static_cast<int>(t / 0.7f) % 5] * t);
        pcm[static_cast<size_t>(2 * i)] = pcm[static_cast<size_t>(2 * i + 1)] = kick + bass + tune;
    }
    return pcm;
}

// The outs at each drawn frame of a render at `fps`, as an export runs: the audio up to the frame written, the analysis
// pumped, the reader's hops handed to the graph. `seekAt` starts the graph over at that second.
std::vector<std::vector<float>> render(const std::shared_ptr<const Program>& program, const std::vector<float>& pcm, int fps, int seconds,
                                       const SceneParams& look = {}, int seekAt = -1) {
    constexpr int kRate = 48000;
    PcmRing ring(1 << 17, 2, 4096);
    AnalysisThread analysis(ring, true);
    FrameReader reader;
    reader.heardThrough(analysis, 0);
    GraphPlayer player;
    player.set(program);
    HopFeed feed(player, look);
    std::vector<std::vector<float>> out;
    std::int64_t written = 0;
    for (int frame = 1; frame <= fps * seconds; ++frame) {
        const std::int64_t end = static_cast<std::int64_t>(frame) * kRate / fps;
        while (written < end) {
            const int n = static_cast<int>(std::min<std::int64_t>(end - written, 4096));
            ring.writeFloat(pcm.data() + 2 * written, n, 2, kRate);
            written += n;
        }
        analysis.pump(1.0f / static_cast<float>(fps));
        GeodeSoundFrame heard{};
        Emotion::State feel{};
        Hits hits;
        const long before = allocations.load();
        reader.read(analysis, ring.headFrames(), heard, feel, hits, &feed);
        player.at(ring.headFrames());
        SceneParams p;
        player.apply(p);
        if (allocations.load() != before) check(false, "a frame's hops allocate nothing");
        std::vector<float> values;
        for (size_t i = 0; i < program->outs.size(); ++i) {
            values.push_back(player.out(static_cast<int>(i)));
            values.push_back(p.getSlot(program->outs[i].target.slot));
        }
        out.push_back(std::move(values));
        if (frame == seekAt * fps) player.restart();
        // The user turns every knob all the way after three seconds.
        if (frame == 3 * fps) {
            const long held = allocations.load();
            for (const Program::Knob& knob : program->knobs) player.setKnob(knob.id, knob.max);
            if (allocations.load() != held) check(false, "a knob turns without allocating");
        }
    }
    return out;
}

void testFrameRates(const std::vector<Example>& all) {
    constexpr int kSeconds = 8;
    const std::vector<float> pcm = music(kSeconds);
    for (const Example& e : all) {
        SceneParams louder;
        louder.bassGain = 1.5f;
        const auto r30 = render(e.program, pcm, 30, kSeconds, louder, 5);
        const auto r60 = render(e.program, pcm, 60, kSeconds, louder, 5);
        const auto r120 = render(e.program, pcm, 120, kSeconds, louder, 5);
        int apart = 0;
        for (size_t k = 0; k < r30.size(); ++k) {
            if (r30[k] != r60[2 * k + 1] || r30[k] != r120[4 * k + 3]) ++apart;
        }
        check(apart == 0, std::string(e.file) + ": 30, 60 and 120 fps equal bit for bit at the same sample (" + std::to_string(apart) + " frames apart)");
        // Equal because it moves alike, not because it stands still.
        float low = 1.0e9f;
        float high = -1.0e9f;
        for (const auto& values : r120) {
            low = std::min(low, values[0]);
            high = std::max(high, values[0]);
        }
        check(high - low > 0.1f, std::string(e.file) + " moves with the music");
        check(r120 == render(e.program, pcm, 120, kSeconds, louder, 5), std::string(e.file) + ": the same render twice");
    }
}

// A restarted graph is a new one: the same hops give the same values, whatever it heard before.
void testReset(const std::vector<Example>& all) {
    for (const Example& e : all) {
        auto used = std::make_unique<NodeRunner>(e.program);
        auto fresh = std::make_unique<NodeRunner>(e.program);
        std::mt19937 rng(5);
        const auto random = [&] {
            GeodeSoundFrame f{};
            for (int k = 0; k < GEODE_SOUND_FRAME_FLOATS; ++k) reinterpret_cast<float*>(&f)[k] = rng() % 3 == 0 ? static_cast<float>(rng() % 100) / 100.0f : 0.0f;
            return f;
        };
        used->reset(3);
        for (int i = 0; i < 500; ++i) used->step(random(), {});
        used->reset(9);
        fresh->reset(9);
        bool same = true;
        for (int i = 0; i < 500; ++i) {
            const GeodeSoundFrame f = random();
            used->step(f, {});
            fresh->step(f, {});
            for (size_t o = 0; o < e.program->outs.size(); ++o) same = same && used->out(static_cast<int>(o)) == fresh->out(static_cast<int>(o));
        }
        check(same, std::string(e.file) + ": a reset leaves nothing of what it heard");
    }
}

std::shared_ptr<const Program> constantOut(const std::string& target, float value, const std::string& rest = "") {
    const Loaded loaded = loadForParams(graph("{\"id\":\"c\",\"type\":\"constant\",\"value\":" + std::to_string(value) + "},{\"id\":\"o\",\"type\":\"out\",\"in\":\"c\",\"target\":\"" +
                                              target + "\"" + rest + "}"));
    check(loaded.program != nullptr, "constant graph: " + loaded.error.text());
    return loaded.program;
}

GeodeSoundFrame loudFrame(int i) {
    GeodeSoundFrame f{};
    f.bass = f.bassAtt = 1.0f + 0.5f * std::sin(static_cast<float>(i) * 0.1f);
    f.mid = f.treble = f.vol = f.volAtt = 1.0f;
    f.drive = 1.0f;
    f.presence = 1.0f;
    f.fadeGain = 1.0f;
    f.kick = i % 30 == 0 ? 1.0f : 0.0f;
    f.kickEnv = i % 30 < 8 ? 1.0f - static_cast<float>(i % 30) / 8.0f : 0.0f;
    return f;
}

void testResolver() {
    const std::string style = "neon_chrome_sea";
    StyleContext context;
    context.id = &style;
    EngineSettings settings;
    SceneParams asked;
    asked.bloom = 0.2f;
    asked.zoom = 1.1f;
    const HopTime hop{};
    // One that never hears of graphs, one handed every hop with none loaded, one that had a graph and lost it.
    auto plain = std::make_unique<Resolver>();
    auto empty = std::make_unique<Resolver>();
    auto lost = std::make_unique<Resolver>();
    lost->soundGraph().set(constantOut("zoom", 1.0f));
    bool same = true;
    for (int i = 0; i < 1200; ++i) {
        const GeodeSoundFrame f = loudFrame(i);
        for (Resolver* r : {empty.get(), lost.get()}) {
            r->soundGraph().play(7);
            r->soundGraph().oweSectionChange();
            r->soundGraph().hop(f, hop, 512 * (i + 1), 512);
            r->soundGraph().at(512 * (i + 1));
        }
        if (i == 0) lost->soundGraph().set(nullptr);
        std::array<float, SceneParams::kFieldCount> a{};
        std::array<float, SceneParams::kFieldCount> b{};
        std::array<float, SceneParams::kFieldCount> c{};
        plain->step(asked, f, 1.0f / 60.0f, settings, context).params.toWire(a.data());
        empty->step(asked, f, 1.0f / 60.0f, settings, context).params.toWire(b.data());
        lost->step(asked, f, 1.0f / 60.0f, settings, context).params.toWire(c.data());
        same = same && std::memcmp(a.data(), b.data(), sizeof a) == 0 && std::memcmp(a.data(), c.data(), sizeof a) == 0;
    }
    check(same, "no graph: every param of 1200 frames bit-identical");

    // An out at full reach: into the look, and never past the clamp.
    const auto pushed = [&](const std::shared_ptr<const Program>& program, int hops, bool reduced = false) {
        auto r = std::make_unique<Resolver>();
        EngineSettings s;
        s.reducedMotion = reduced;
        r->soundGraph().set(program);
        SceneParams p;
        for (int i = 0; i < hops; ++i) {
            const GeodeSoundFrame f = loudFrame(1);
            r->soundGraph().hop(f, hop, 512 * (i + 1), 512);
            r->soundGraph().at(512 * (i + 2));
            p = r->step(asked, f, 1.0f / 94.0f, s, context).params;
        }
        return p;
    };
    const SceneParams still = pushed(nullptr, 400);
    near(pushed(constantOut("zoom", 0.5f, ",\"amount\":0.5"), 400).zoom, still.zoom + 0.25f, 1e-4f, "an out adds amount times value");
    near(pushed(constantOut("zoom", 0.5f, ",\"mode\":\"multiply\""), 400).zoom, still.zoom * 0.5f, 1e-4f, "an out multiplies");
    near(pushed(constantOut("zoom", 0.0f, ",\"mode\":\"multiply\",\"amount\":0.5"), 400).zoom, still.zoom * 0.5f, 1e-4f, "half an amount, half the way");
    namespace safety = geode::viz::safety;
    check(pushed(constantOut("brightness", 50.0f, ",\"amount\":2"), 400).brightness <= 1.0f + safety::kMaxFlashDepth, "brightness held by the flash clamp");
    check(pushed(constantOut("bloom", 50.0f, ",\"amount\":2"), 400).bloom <= safety::kMaxBloom, "bloom held by its cap");
    check(pushed(constantOut("exposure", 50.0f, ",\"amount\":2"), 400).exposure <= asked.exposure + safety::kMaxExposureSwing, "exposure held to its swing");
    const auto stir = constantOut("rotation", 0.5f);
    near(pushed(stir, 40, true).rotation - pushed(nullptr, 40, true).rotation, (pushed(stir, 40).rotation - pushed(nullptr, 40).rotation) * safety::kReducedMotionScale, 1e-4f,
         "reduced motion scales what a graph adds");
    SceneParams quiet = asked;
    std::swap(quiet, asked);
    asked.reactAmount = 0.0f;
    near(pushed(constantOut("zoom", 0.5f), 400).zoom, pushed(nullptr, 400).zoom, 0, "Reaction strength 0 stills a graph");
    std::swap(quiet, asked);

    // A light target rises and falls no faster than the floors, whatever drives it: a pulse a hop long barely shows.
    const Loaded strobe = loadForParams(graph("{\"id\":\"k\",\"type\":\"source\",\"source\":\"kick\"},{\"id\":\"o\",\"type\":\"out\",\"in\":\"k\",\"target\":\"brightness\"}"));
    GraphPlayer player;
    player.set(strobe.program);
    float top = 0;
    for (int i = 0; i < 300; ++i) {
        player.hop(loudFrame(i), hop, 512 * (i + 1), 512);
        player.at(512 * (i + 2));
        top = std::max(top, player.out(0));
    }
    check(top > 0.01f && top < 0.2f, "a one-hop pulse on brightness is held to the flash floors");
}

void testPlayer() {
    // Between two hops a frame reads the line between them, and a hue that wrapped goes the short way.
    const Loaded line = loadForParams(graph("{\"id\":\"s\",\"type\":\"source\",\"source\":\"bass\"},{\"id\":\"o\",\"type\":\"out\",\"in\":\"s\",\"target\":\"zoom\"},"
                                            "{\"id\":\"h\",\"type\":\"out\",\"in\":\"s\",\"target\":\"colorShift\",\"amount\":2}"));
    check(line.program != nullptr, line.error.text());
    GraphPlayer player;
    player.set(line.program);
    SceneParams p;
    player.apply(p);
    check(p.zoom == SceneParams{}.zoom, "nothing moves before the first hop");
    GeodeSoundFrame f{};
    f.drive = 1.0f;
    f.bass = 0.95f;
    player.hop(f, {}, 512, 512);
    player.at(512);
    near(player.out(0), 0.95f, 0, "the first hop shows as it is");
    f.bass = 0.05f;
    player.hop(f, {}, 1024, 512);
    player.at(1024);
    near(player.out(0), 0.95f, 0, "at a hop, the hop before");
    player.at(1280);
    near(player.out(0), 0.5f, 1e-6f, "half way on, half way between");
    player.at(9999);
    near(player.out(0), 0.05f, 1e-6f, "and there it stays");
    player.play(4);
    check(player.out(0) == 0.0f, "another play's seed starts the graph over");
    player.oweSectionChange();
    player.set(loadForParams(graph("{\"id\":\"s\",\"type\":\"source\",\"source\":\"sectionChange\"},{\"id\":\"o\",\"type\":\"out\",\"in\":\"s\",\"target\":\"zoom\"}")).program);
    player.oweSectionChange();
    f = {};
    player.hop(f, {}, 1536, 512);
    near(player.out(0), 1, 0, "a track boundary reaches the next hop");

    // A hue that goes round forward keeps going forward over its seam, eased or not, and never back through every colour.
    const std::string hue = graph("{\"id\":\"s\",\"type\":\"source\",\"source\":\"bass\"},{\"id\":\"o\",\"type\":\"out\",\"in\":\"s\",\"target\":\"colorShift\",\"amount\":2}");
    const TargetLookup bare = [](std::string_view name) {
        std::optional<Target> target = paramTarget(name);
        if (target) target->light = false;
        return target;
    };
    // Quiet music too, whose gain is not 1: scaled, the turn would not close.
    for (const auto& [drive, lookup] : {std::pair<float, TargetLookup>{1.0f, &paramTarget}, {1.0f, bare}, {0.1f, &paramTarget}, {0.1f, bare}}) {
        player.set(load(hue, lookup).program);
        float last = 0;
        float least = 1;
        float most = -1;
        for (int i = 0; i < 1000; ++i) {
            f = {};
            f.drive = drive;
            f.bass = std::fmod(static_cast<float>(i) * 0.013f, 1.0f);
            player.hop(f, {}, 512 * (i + 1), 512);
            for (const int part : {128, 256, 384, 512}) {
                player.at(512 * (i + 1) + part);
                p = {};
                player.apply(p);
                const float moved = p.colorShift - last - std::round(p.colorShift - last);
                last = p.colorShift;
                if (i < 5) continue;
                least = std::min(least, moved);
                most = std::max(most, moved);
            }
        }
        check(least > 0.0f && most < 0.02f, "a hue goes on round over its seam");
    }
}

// What each node's id gives in a graph, channel by channel, over `hops` random hops, with the detail or without.
std::vector<float> played(const std::shared_ptr<const Program>& program, const std::vector<std::string>& ids, bool detailed, int hops = 400) {
    NodeRunner runner(program);
    runner.reset(5);
    std::mt19937 rng(9);
    const auto real = [&] { return static_cast<float>(rng() % 1000) / 1000.0f; };
    auto detail = std::make_unique<geode::sound::SoundDetail>();
    detail->has = 15;
    detail->fineHz = 11.7f;
    std::vector<float> out;
    for (int i = 0; i < hops; ++i) {
        GeodeSoundFrame f{};
        // A third of it silent, so that thresholds are passed both ways.
        for (int k = 0; k < GEODE_SOUND_FRAME_FLOATS; ++k) reinterpret_cast<float*>(&f)[k] = rng() % 3 == 0 ? 0.0f : real();
        detail->topHz = i < hops / 2 ? 20000.0f : 11025.0f;
        for (size_t p = 0; p < geode::sound::SoundDetail::kPoints; ++p) {
            detail->level[p] = real();
            detail->power[p] = 0.01f * real();
            detail->drum[p] = real();
            detail->pan[p] = 2.0f * real() - 1.0f;
        }
        for (float& x : detail->music) x = real();
        runner.step(f, {i < 100 ? kDt : HopTime{}.seconds, detail->topHz, detailed ? detail.get() : nullptr});
        for (const std::string& id : ids) {
            const auto at = std::find(program->ids.begin(), program->ids.end(), id) - program->ids.begin();
            check(at < static_cast<std::ptrdiff_t>(program->ids.size()), "there is a node " + id);
            for (int c = 0; c < program->ops[static_cast<size_t>(at)].channels; ++c) out.push_back(runner.value(static_cast<int>(at), c));
        }
    }
    return out;
}

std::shared_ptr<const Program> loads(const std::string& nodes) {
    const Loaded loaded = loadForParams(graph(nodes));
    check(loaded.program != nullptr, "loads: " + loaded.error.text() + "\n     " + nodes);
    if (!loaded.program) std::exit(1);
    return loaded.program;
}

// One node on a set does what a node for each channel does, bit for bit: every channel has a state of its own.
void testSetsPerChannel() {
    const char* kinds[] = {
        "\"type\":\"math\",\"preAdd\":0.1,\"multiply\":3", "\"type\":\"remap\",\"toLow\":2", "\"type\":\"function\",\"function\":\"sqrt\"",
        "\"type\":\"curve\",\"points\":[[0,0],[0.4,1],[1,0.2]],\"shape\":\"smooth\"", "\"type\":\"lag\",\"rise\":0.03,\"fall\":0.3",
        "\"type\":\"lag\",\"overshootRise\":0.3,\"maxFall\":2", "\"type\":\"envelope\",\"width\":0.05", "\"type\":\"envelope\",\"detect\":\"power\",\"width\":1",
        "\"type\":\"envelope\",\"method\":\"decay\"", "\"type\":\"trigger\",\"threshold\":0.7,\"releaseThreshold\":0.2,\"attack\":0.02", "\"type\":\"slope\"",
        "\"type\":\"filter\",\"width\":0.3", "\"type\":\"limit\",\"mode\":\"zigzag\",\"max\":0.6,\"step\":0.1", "\"type\":\"spring\"",
        "\"type\":\"spring\",\"mode\":\"push\",\"damping\":1", "\"type\":\"spring\",\"damping\":2", "\"type\":\"area\",\"wrap\":1", "\"type\":\"count\",\"threshold\":0.8",
        "\"type\":\"delay\",\"time\":0.12", "\"type\":\"echo\",\"time\":0.04", "\"type\":\"wave\",\"shape\":\"ramp\"", "\"type\":\"logic\",\"threshold\":0.7,\"releaseThreshold\":0.3",
        "\"type\":\"hold\",\"threshold\":0.8", "\"type\":\"area\"", "\"type\":\"count\",\"wrap\":5", "\"type\":\"math\",\"op\":\"divide\"", "\"type\":\"logic\",\"op\":\"greater\"",
        "\"type\":\"switch\"", "\"type\":\"blend\"",
    };
    int kind = 0;
    for (const char* rest : kinds) {
        // Then those of more inputs, the set in one of them and a single wire in another.
        const bool chooses = kind >= 27;
        const std::string more = kind < 22 ? "" : chooses ? ",\"bass\",\"b%\",\"c%\"" : ",\"b%\"";
        ++kind;
        const auto node = [&](const std::string& id, const std::string& at) {
            std::string in = "[\"a" + at + "\"" + more + "]";
            for (size_t p = in.find('%'); p != std::string::npos; p = in.find('%')) in.replace(p, 1, at);
            return ",{\"id\":\"" + id + "\",\"in\":" + in + "," + rest + "}";
        };
        std::string apart = "{\"id\":\"bass\",\"type\":\"source\",\"source\":\"bass\"}";
        std::vector<std::string> ids;
        for (int c = 0; c < 12; ++c) {
            const std::string at = std::to_string(c);
            for (const auto& [id, source] : {std::pair<const char*, const char*>{"a", "chroma"}, {"b", "chromaFast"}, {"c", "chromaSlow"}}) {
                apart += ",{\"id\":\"" + (id + at) + "\",\"type\":\"source\",\"source\":\"" + source + "\",\"index\":" + at + "}";
            }
            ids.push_back("x" + at);
        }
        const std::string set = "{\"id\":\"bass\",\"type\":\"source\",\"source\":\"bass\"},{\"id\":\"a\",\"type\":\"source\",\"source\":\"chroma\",\"all\":true},"
                                "{\"id\":\"b\",\"type\":\"source\",\"source\":\"chromaFast\",\"all\":true},{\"id\":\"c\",\"type\":\"source\",\"source\":\"chromaSlow\",\"all\":true}" + node("x", "");
        const std::shared_ptr<const Program> one = loads(set);
        check(one->ops.back().channels == 12, std::string("gives as many channels as it reads: ") + rest);
        const std::vector<float> together = played(one, {"x"}, false);
        // Twelve apart, four a graph: 8 delays and 64 nodes are the most.
        for (size_t part = 0; part < 12; part += 4) {
            std::string some = apart;
            for (size_t c = part; c < part + 4; ++c) some += node(ids[c], std::to_string(c));
            const std::vector<float> alone = played(loads(some), {ids.begin() + static_cast<std::ptrdiff_t>(part), ids.begin() + static_cast<std::ptrdiff_t>(part) + 4}, false);
            size_t off = 0;
            for (size_t i = 0; i < alone.size(); ++i) off += alone[i] != together[i / 4 * 12 + part + i % 4] ? 1u : 0u;
            check(off == 0, std::string("a set is so many wires side by side: ") + rest);
        }
    }
}

void testSets() {
    const std::string eq = "{\"id\":\"a\",\"type\":\"source\",\"source\":\"eq\",\"all\":true},";
    // The arrays of the frame, whole.
    for (const auto& [name, size] : {std::pair<const char*, int>{"eq", 16}, {"spectrum", 64}, {"chroma", 12}, {"chromaFast", 12}, {"chromaSlow", 12}}) {
        const auto all = loads(std::string("{\"id\":\"a\",\"type\":\"source\",\"source\":\"") + name + "\",\"all\":true}");
        const auto last = loads(std::string("{\"id\":\"a\",\"type\":\"source\",\"source\":\"") + name + "\",\"index\":" + std::to_string(size - 1) + "}");
        check(all->ops[0].channels == size && last->ops[0].channels == 1, std::string(name) + " whole");
        const std::vector<float> whole = played(all, {"a"}, false, 1);
        check(whole.back() == played(last, {"a"}, false, 1)[0] && whole.back() != whole.front(), std::string(name) + " in its order");
    }
    // An array without all is its first value, as it was before sets.
    check(loads("{\"id\":\"a\",\"type\":\"source\",\"source\":\"eq\"}")->ops[0].channels == 1, "an array's name alone is one value");

    // Bands are a band for each step of pitch, its settings and all.
    for (const char* rest : {"", ",\"detect\":\"rms\"", ",\"detect\":\"pan\"", ",\"level\":\"absolute\",\"part\":\"drums\"", ",\"detect\":\"rms\",\"level\":\"absolute\",\"part\":\"notes\""}) {
        const auto bands = loads(std::string("{\"id\":\"x\",\"type\":\"bands\",\"low\":35,\"high\":18000,\"count\":24") + rest + "}");
        std::string apart;
        std::vector<std::string> ids;
        for (size_t c = 0; c < 24; ++c) {
            char ends[80];
            std::snprintf(ends, sizeof ends, "\"low\":%.9g,\"high\":%.9g", static_cast<double>(bands->edges[c]), static_cast<double>(bands->edges[c + 1]));
            ids.push_back("x" + std::to_string(c));
            apart += (c > 0 ? ",{\"id\":\"" : "{\"id\":\"") + ids.back() + "\",\"type\":\"band\"," + ends + rest + "}";
        }
        for (const bool detailed : {false, true}) check(played(bands, {"x"}, detailed) == played(loads(apart), ids, detailed), std::string("bands are bands side by side") + rest);
        near(bands->edges[12], std::sqrt(35.0f * 18000.0f), 0.01f, "half way up in pitch");
        check(bands->edges[0] == 35.0f && bands->edges[24] == 18000.0f, "from low to high");
    }

    // A set to one, and parts of it. The numbers 3, -4 and 1 with the frame's bass.
    const std::string some = "{\"id\":\"p\",\"type\":\"constant\",\"value\":3},{\"id\":\"q\",\"type\":\"constant\",\"value\":-4},{\"id\":\"m\",\"type\":\"merge\",\"in\":[\"p\",\"q\",\"a\"]},"
                             "{\"id\":\"n\",\"type\":\"merge\",\"in\":[\"m\",\"p\"]},";
    const auto of = [&](const std::string& x) { return Bench(some + x).step(1); };
    const auto combined = [&](const char* op) { return of(std::string("{\"id\":\"x\",\"type\":\"combine\",\"in\":\"m\",\"op\":\"") + op + "\"}"); };
    near(combined("max"), 3, 0, "combine max");
    near(combined("min"), -4, 0, "combine min");
    near(combined("sum"), 0, 0, "combine sum");
    near(combined("average"), 0, 0, "combine average");
    near(combined("length"), std::sqrt(26.0f), 1e-6f, "combine length is the root of the squares' sum");
    near(of("{\"id\":\"x\",\"type\":\"combine\",\"in\":\"q\"}"), -4, 0, "combine of one is that one");
    for (const auto& [first, want] : {std::pair<int, float>{0, 3.0f}, {1, -4.0f}, {2, 1.0f}, {3, 3.0f}}) {
        near(of("{\"id\":\"x\",\"type\":\"select\",\"in\":\"n\",\"first\":" + std::to_string(first) + "}"), want, 0, "merge puts sets end to end, select takes a place");
    }
    near(of("{\"id\":\"s\",\"type\":\"select\",\"in\":\"n\",\"first\":1,\"count\":2},{\"id\":\"x\",\"type\":\"combine\",\"in\":\"s\",\"op\":\"sum\"}"), -3, 0, "and a range of them");

    // A spread is a delay for each channel after the first.
    const auto ripple = loads("{\"id\":\"a\",\"type\":\"source\",\"source\":\"bass\"},{\"id\":\"x\",\"type\":\"spread\",\"in\":\"a\",\"count\":5,\"delay\":0.03}");
    const auto delays = loads("{\"id\":\"a\",\"type\":\"source\",\"source\":\"bass\"},{\"id\":\"d1\",\"type\":\"delay\",\"in\":\"a\",\"time\":0.03},{\"id\":\"d2\",\"type\":\"delay\",\"in\":\"a\",\"time\":0.06},"
                              "{\"id\":\"d3\",\"type\":\"delay\",\"in\":\"a\",\"time\":0.09},{\"id\":\"d4\",\"type\":\"delay\",\"in\":\"a\",\"time\":0.12}");
    check(played(ripple, {"x"}, false) == played(delays, {"a", "d1", "d2", "d3", "d4"}, false), "a spread is a delay a channel");

    // Noise: the first channel is the pattern it always was, and no two are alike.
    for (const char* shape : {"smooth", "step"}) {
        const std::string noise = std::string("{\"id\":\"x\",\"type\":\"noise\",\"period\":0.05,\"shape\":\"") + shape + "\",\"seed\":7";
        const std::vector<float> one = played(loads(noise + "}"), {"x"}, false);
        const std::vector<float> many = played(loads(noise + ",\"count\":64}"), {"x"}, false);
        const std::vector<float> next = played(loads("{\"id\":\"x\",\"type\":\"noise\",\"period\":0.05,\"seed\":8}"), {"x"}, false);
        bool first = true;
        std::array<float, 65> apart{};
        for (size_t i = 0; i < one.size(); ++i) {
            first = first && many[i * 64] == one[i];
            for (size_t c = 0; c < 65; ++c) apart[c] += std::fabs((c < 64 ? many[i * 64 + c] : next[i]) - many[i * 64 + (c + 1) % 64]);
        }
        check(first, "channel 0 of a noise is the noise of one");
        check(*std::min_element(apart.begin(), apart.end()) > 20.0f, "each channel has a pattern of its own");
    }

    // Every mix of sizes: one goes to all, equal ones pair up, any other is refused and both sizes named.
    const std::string twelve = "{\"id\":\"t\",\"type\":\"source\",\"source\":\"chroma\",\"all\":true},{\"id\":\"i\",\"type\":\"constant\"},";
    const auto takes = [&](const std::string& rest, const std::string& in) { return graph(eq + twelve + "{\"id\":\"q\",\"in\":" + in + "," + rest + "}"); };
    const std::string both = "sizes must match, or be 1: \"a\" gives 16 channels and \"t\" gives 12 channels";
    for (const char* rest : {"\"type\":\"math\"", "\"type\":\"hold\"", "\"type\":\"area\"", "\"type\":\"count\"", "\"type\":\"logic\""}) {
        refused(takes(rest, "[\"a\",\"t\"]"), "q", both);
        refused(takes(rest, "[\"t\",\"a\"]"), "q", both);
        for (const char* in : {"[\"a\",\"i\"]", "[\"i\",\"a\"]", "[\"a\",\"a\"]"}) check(loadForParams(takes(rest, in)).program != nullptr, std::string("sizes that go together: ") + rest);
    }
    for (const char* rest : {"\"type\":\"switch\"", "\"type\":\"blend\"", "\"type\":\"math\""}) {
        refused(takes(rest, "[\"i\",\"a\",\"t\"]"), "q", both);
        refused(takes(rest, "[\"t\",\"i\",\"a\",\"i\"]"), "q", both);
        check(loadForParams(takes(rest, "[\"i\",\"a\",\"i\",\"a\"]")).program != nullptr, std::string("sizes that go together: ") + rest);
    }
    refused(takes("\"type\":\"out\",\"target\":\"zoom\"", "\"a\""), "q", "out takes one channel, and \"a\" gives 16 channels: put a combine or a select before it");
    refused(takes("\"type\":\"spread\"", "\"a\""), "q", "spread takes one channel, and \"a\" gives 16 channels");
    refused(takes("\"type\":\"select\",\"first\":14,\"count\":3", "\"a\""), "q", "first 14 and count 3 go past the end: \"a\" gives 16 channels");
    refused(takes("\"type\":\"select\",\"first\":1", "\"i\""), "q", "\"i\" gives 1 channel");
    refused(takes("\"type\":\"select\",\"count\":0", "\"a\""), "q", "count is 0, outside 1 to 64");
    refused(takes("\"type\":\"merge\"", "[\"a\",\"a\",\"a\",\"a\",\"i\"]"), "q", "65 channels, over the limit of 64 on a wire");
    refused(takes("\"type\":\"spread\",\"count\":5,\"delay\":0.6", "\"i\""), "q", "over the limit of 2 s late");
    refused(graph("{\"id\":\"q\",\"type\":\"bands\",\"count\":65}"), "q", "count is 65, outside 1 to 64");
    refused(graph("{\"id\":\"q\",\"type\":\"bands\",\"low\":300,\"high\":200}"), "q", "high must be above low");
    refused(graph("{\"id\":\"q\",\"type\":\"noise\",\"count\":2.5}"), "q", "whole number");
    refused(graph("{\"id\":\"q\",\"type\":\"source\",\"source\":\"bass\",\"all\":true}"), "q", "bass is a single value and takes no all");
    refused(graph("{\"id\":\"q\",\"type\":\"source\",\"source\":\"drums\",\"all\":true}"), "q", "drums is a single value and takes no all");
    refused(graph("{\"id\":\"q\",\"type\":\"source\",\"source\":\"eq\",\"all\":true,\"index\":2}"), "q", "give one of them");
    refused(graph("{\"id\":\"q\",\"type\":\"source\",\"source\":\"waveform\",\"all\":true}"), "q", "no sound source");

    // The limits count channels.
    const auto wide = [](int count, const std::string& rest) {
        std::string nodes = "{\"id\":\"n0\",\"type\":\"source\",\"source\":\"spectrum\",\"all\":true}";
        for (int i = 1; i < count; ++i) nodes += ",{\"id\":\"n" + std::to_string(i) + "\",\"in\":\"n0\"," + rest + "}";
        return graph(nodes);
    };
    check(loadForParams(wide(16, "\"type\":\"slope\"")).program != nullptr, "1024 channels load");
    refused(wide(17, "\"type\":\"slope\""), "n16", "over the limit of 1024 channels");
    check(loadForParams(wide(3, "\"type\":\"delay\",\"time\":2")).program != nullptr, "a whole spectrum two seconds late loads, twice");
    refused(wide(4, "\"type\":\"delay\",\"time\":2"), "n3", "over the limit of 192 KB");
    refused(wide(6, "\"type\":\"filter\",\"width\":1"), "n4", "over the limit of 192 KB");
    check(loadForParams(wide(8, "\"type\":\"echo\",\"time\":0.1")).program != nullptr, "short echoes of a whole spectrum load");
}

// Documents of every kind of node with links and settings at random: a refusal with a reason, or a graph that comes back
// from write() as it was and gives numbers.
void testRandomDocuments() {
    std::mt19937 rng(20261229);
    const auto below = [&](size_t n) { return static_cast<size_t>(rng() % static_cast<std::uint32_t>(n)); };
    const char* sounds[] = {"kick", "bass", "eq", "chroma", "spectrum", "drums", "gone"};
    const char* targets[] = {"zoom", "bloom", "colorShift", "reactAmount", "camRoll", "gone"};
    int loaded = 0;
    int wide = 0;
    int steady = 0;
    bool numbers = true;
    bool backAgain = true;
    for (int round = 0; round < 30000; ++round) {
        Document document;
        const size_t count = 1 + below(12);
        for (size_t i = 0; i < count; ++i) {
            Document::Node node;
            node.id = "n" + std::to_string(i);
            const NodeInfo* info = &nodeTypes()[below(nodeTypes().size())];
            // A third of them are knobs and maths, or nearly, so that a steady out has a chance.
            const bool still = round % 3 == 0;
            const NodeType maths[] = {NodeType::Knob, NodeType::Math, NodeType::Merge, NodeType::Combine, NodeType::Limit, NodeType::Logic, NodeType::Out};
            if (still && below(20) != 0) info = &nodeInfo(maths[below(std::size(maths))]);
            if (still && i + 1 == count) info = &nodeInfo(NodeType::Out);
            if (i == 0) info = &nodeInfo(still ? NodeType::Knob : NodeType::Bands);
            node.type = info->type;
            size_t inputs = static_cast<size_t>(info->minInputs) + below(static_cast<size_t>(std::min(info->maxInputs, info->minInputs + 2) - info->minInputs) + 1);
            for (; inputs > 0; --inputs) node.in.push_back("n" + std::to_string(below(50) == 0 ? below(count) : i > 0 ? below(i) : 0));
            for (size_t place = 0; place < info->settings.size(); ++place) {
                const SettingInfo& known = info->settings[place];
                Document::Setting s;
                s.place = static_cast<int>(place);
                switch (known.kind) {
                    case SettingKind::Sound: s.word = sounds[below(std::size(sounds))]; break;
                    case SettingKind::Target: s.word = targets[below(std::size(targets))]; break;
                    case SettingKind::Points: s.points = {{-1, 0.5}, {0.25, 1}, {2, -3}}; break;
                    case SettingKind::Text: s.word = "word"; break;
                    case SettingKind::Flag: s.number = static_cast<double>(below(2)); break;
                    case SettingKind::Choice: {
                        size_t choices = 1;
                        while (!choiceAt(known.choices, static_cast<int>(choices)).empty()) ++choices;
                        s.number = static_cast<double>(below(choices));
                        break;
                    }
                    case SettingKind::Whole: s.number = std::string_view(known.key) == "count" ? static_cast<double>(std::array{1, 2, 12, 16, 64}[below(5)]) : static_cast<double>(below(4)); break;
                    case SettingKind::Number: s.number = below(3) == 0 ? static_cast<double>(known.hi) : static_cast<double>(std::max(known.lo, 0.0f)) + 0.01 * static_cast<double>(below(200)); break;
                }
                const bool needed = known.kind == SettingKind::Sound || known.kind == SettingKind::Target || known.kind == SettingKind::Points;
                if (needed || below(3) == 0) node.settings.push_back(std::move(s));
            }
            document.nodes.push_back(std::move(node));
        }
        Error error;
        const std::shared_ptr<const Program> program = compile(document, &paramTarget, error);
        if (program == nullptr) {
            if (error.message.empty()) check(false, "a refusal says why");
            continue;
        }
        ++loaded;
        wide += std::any_of(program->ops.begin(), program->ops.end(), [](const Program::Op& op) { return op.channels > 1; }) ? 1 : 0;
        steady += program->steady ? 1 : 0;
        const std::string text = write(document);
        const Loaded back = loadForParams(text);
        backAgain = backAgain && back.program != nullptr && write(*parse(text, error)) == text;
        if (!back.program) break;
        NodeRunner runner(program);
        NodeRunner same(back.program);
        GeodeSoundFrame frame{};
        for (int i = 0; i < 12; ++i) {
            for (int k = 0; k < GEODE_SOUND_FRAME_FLOATS; ++k) reinterpret_cast<float*>(&frame)[k] = static_cast<float>(rng() % 1000) / 500.0f;
            // Also hops no engine makes.
            const float dt = i % 4 == 3 ? static_cast<float>(1 + rng() % 1000) / 10000.0f : kDt;
            for (NodeRunner* r : {&runner, &same}) {
                r->settle(kDt);
                r->step(frame, {dt, 20000.0f});
            }
            for (size_t o = 0; o < program->ops.size(); ++o) {
                for (int c = 0; c < program->ops[o].channels; ++c) {
                    const float v = runner.value(static_cast<int>(o), c);
                    numbers = numbers && std::isfinite(v);
                    backAgain = backAgain && v == same.value(static_cast<int>(o), c);
                }
            }
        }
    }
    check(loaded > 1000 && wide > 500 && steady > 100, "enough random documents load: " + std::to_string(loaded) + ", " + std::to_string(wide) + " with sets, " + std::to_string(steady) + " with a steady out");
    check(numbers, "and every channel of them is a number");
    check(backAgain, "and they come back from write() the same, and play the same");
}

void testSteadyRefusals() {
    const std::string base = "{\"id\":\"k\",\"type\":\"knob\"},{\"id\":\"s\",\"type\":\"source\",\"source\":\"kick\"},";
    const std::string end = ",{\"id\":\"o\",\"type\":\"out\",\"in\":\"x\",\"target\":\"zoom\",\"level\":\"steady\"}";
    // Sound, time, or a memory: each by itself, and each far up behind maths that are fine.
    const std::string moving[] = {
        "\"type\":\"source\",\"source\":\"kick\"", "\"type\":\"source\",\"source\":\"notes\"", "\"type\":\"source\",\"source\":\"eq\"", "\"type\":\"band\"", "\"type\":\"bands\",\"count\":1", "\"type\":\"noise\"",
        "\"type\":\"wave\"", "\"type\":\"wave\",\"in\":\"k\"", "\"type\":\"lag\",\"in\":\"k\"", "\"type\":\"envelope\",\"in\":\"k\"", "\"type\":\"trigger\",\"in\":\"k\"", "\"type\":\"slope\",\"in\":\"k\"",
        "\"type\":\"filter\",\"in\":\"k\"", "\"type\":\"hold\",\"in\":[\"k\",\"k\"]", "\"type\":\"spring\",\"in\":\"k\"", "\"type\":\"area\",\"in\":\"k\"", "\"type\":\"count\",\"in\":\"k\"",
        "\"type\":\"delay\",\"in\":\"k\"", "\"type\":\"echo\",\"in\":\"k\"", "\"type\":\"spread\",\"in\":\"k\",\"count\":1", "\"type\":\"logic\",\"in\":\"k\",\"releaseThreshold\":0.2",
    };
    for (const std::string& rest : moving) {
        refused(graph(base + "{\"id\":\"x\"," + rest + "}" + end), "o", "remembers nothing, and \"x\" (");
        refused(graph(base + "{\"id\":\"bad\"," + rest + "},{\"id\":\"m1\",\"type\":\"math\",\"in\":[\"k\",\"bad\"],\"multiply\":0},{\"id\":\"m2\",\"type\":\"merge\",\"in\":[\"k\",\"m1\"]},"
                                "{\"id\":\"m3\",\"type\":\"combine\",\"in\":\"m2\"},{\"id\":\"x\",\"type\":\"switch\",\"in\":[\"m3\",\"k\",\"k\"]}" + end),
                "o", "remembers nothing, and \"bad\" (");
    }
    refused(graph("{\"id\":\"k\",\"type\":\"knob\"},{\"id\":\"o\",\"type\":\"out\",\"in\":\"k\",\"target\":\"zoom\",\"level\":\"loud\"}"), "o", "level must be one of: sound, steady");
    // Everything that only its inputs decide is taken; and sound may move another out of the same graph, by the same knob.
    const std::string fine = "{\"id\":\"c\",\"type\":\"constant\",\"value\":0.5},{\"id\":\"m\",\"type\":\"math\",\"in\":[\"k\",\"c\"]},{\"id\":\"r\",\"type\":\"remap\",\"in\":\"m\"},"
                             "{\"id\":\"f\",\"type\":\"function\",\"in\":\"r\"},{\"id\":\"u\",\"type\":\"curve\",\"in\":\"f\",\"points\":[[0,0],[1,1]]},{\"id\":\"l\",\"type\":\"limit\",\"in\":\"u\"},"
                             "{\"id\":\"g\",\"type\":\"logic\",\"in\":[\"l\",\"k\"]},{\"id\":\"h\",\"type\":\"logic\",\"in\":[\"l\",\"g\"],\"op\":\"less\"},{\"id\":\"e\",\"type\":\"merge\",\"in\":[\"g\",\"h\",\"l\"]},"
                             "{\"id\":\"t\",\"type\":\"select\",\"in\":\"e\",\"count\":2},{\"id\":\"n\",\"type\":\"combine\",\"in\":\"t\",\"op\":\"average\"},{\"id\":\"b\",\"type\":\"blend\",\"in\":[\"n\",\"k\",\"c\"]},"
                             "{\"id\":\"x\",\"type\":\"switch\",\"in\":[\"b\",\"n\",\"b\"]}" + end + ",{\"id\":\"z\",\"type\":\"math\",\"in\":[\"k\",\"s\"]},{\"id\":\"o2\",\"type\":\"out\",\"in\":\"z\",\"target\":\"warp\"}";
    const auto program = loads(base + fine);
    check(program->steady && program->outs[0].steady && !program->outs[1].steady, "a steady out and one that hears");
    Error error;
    const std::optional<Document> document = parse(graph(base + fine), error);
    const std::string text = write(*document);
    check(text.find("\"level\": \"steady\"") != std::string::npos && write(*parse(text, error)) == text, "a steady out comes back from write()");
    // What only the steady out needs is not stepped by the hops, and its meter reads what the frames made of it.
    NodeRunner runner(program);
    runner.settle(0.0f);
    runner.step(GeodeSoundFrame{}, {});
    for (size_t i = 0; i < program->ops.size(); ++i) {
        const bool shared = program->ids[i] == "k" || program->ids[i] == "s" || program->ids[i] == "z" || program->ids[i] == "o2";
        check(program->ops[i].heard == shared, program->ids[i] + (shared ? " is stepped by the hops" : " is left to the frames"));
        if (program->ids[i] == "m") near(runner.value(static_cast<int>(i)), 0.5f, 0, "a steady node's meter");
    }
}

void testSteady() {
    const std::string style = "neon_chrome_sea";
    StyleContext context;
    context.id = &style;
    const EngineSettings settings;
    SceneParams asked;
    asked.exposure = 0.0f;
    enum class Sound { None, Silence, Quiet, Loud };
    // A second and a half of frames, a turn to `to` after half a second; the params of the last, or of each.
    const auto shown = [&](const std::shared_ptr<const Program>& program, Sound sound, int fps, float to, std::vector<SceneParams>* each = nullptr, bool seeks = false) {
        auto r = std::make_unique<Resolver>();
        r->soundGraph().set(program);
        SceneParams p;
        std::int64_t position = 0;
        for (int i = 0; i < fps * 3 / 2; ++i) {
            GeodeSoundFrame f = sound == Sound::Quiet || sound == Sound::Loud ? loudFrame(i * 60 / fps) : GeodeSoundFrame{};
            if (sound == Sound::Quiet) f.drive = 0.02f;
            if (sound != Sound::None) {
                position += 512;
                r->soundGraph().hop(f, {}, position, 512);
                r->soundGraph().at(position + 200);
            }
            if (i == fps / 2) r->soundGraph().setKnob("k", to);
            if (seeks && i == fps / 2 + 2) r->soundGraph().restart();
            // As the renderer has it: the picture's own clock stands in silence, the frame's does not.
            const float step = 1.0f / static_cast<float>(fps);
            const long before = allocations.load();
            p = r->step(asked, f, sound == Sound::None || sound == Sound::Silence ? 0.0f : step, settings, context, nullptr, step).params;
            if (i > 0 && program != nullptr && allocations.load() != before) check(false, "a steady out allocates nothing");
            if (each != nullptr) each->push_back(p);
        }
        return p;
    };
    const std::string knob = "{\"id\":\"k\",\"type\":\"knob\",\"default\":0.2},";
    const auto steady = [&](const std::string& target, const std::string& rest = "", const std::string& extra = "") {
        return loads(knob + "{\"id\":\"o\",\"type\":\"out\",\"in\":\"k\",\"target\":\"" + target + "\",\"level\":\"steady\"" + rest + "}" + extra);
    };

    // One reach whatever is heard, or nothing at all yet, on every frame of the turn; the hue as well.
    const auto zoom = steady("zoom", ",\"amount\":0.5", ",{\"id\":\"h\",\"type\":\"out\",\"in\":\"k\",\"target\":\"colorShift\",\"level\":\"steady\"}");
    std::vector<SceneParams> none;
    shown(zoom, Sound::None, 60, 1.0f, &none);
    near(none.front().zoom, asked.zoom + 0.1f, 1e-6f, "the first frame has the knob where it stands");
    near(none.back().zoom, asked.zoom + 0.5f, 1e-5f, "and the turn arrives");
    near(none.back().colorShift, paramTarget("colorShift")->scale, 1e-5f, "on a hue too");
    near(none[35].zoom, asked.zoom + 0.5f - 0.4f * 0.1f, 1e-4f, "90% of it in a tenth of a second");
    for (const Sound sound : {Sound::Silence, Sound::Quiet, Sound::Loud}) {
        std::vector<SceneParams> with;
        shown(zoom, sound, 60, 1.0f, &with, true);
        std::vector<SceneParams> without;
        shown(nullptr, sound, 60, 1.0f, &without);
        bool same = true;
        for (size_t i = 0; i < with.size(); ++i) {
            same = same && with[i].zoom == none[i].zoom && with[i].colorShift == none[i].colorShift && without[i].zoom == asked.zoom && with[i].warp == without[i].warp;
        }
        check(same, "a steady out is the same in silence, in quiet and in loud music and before any, over a seek, and moves only its own");
    }
    near(shown(steady("zoom", ",\"mode\":\"multiply\""), Sound::Loud, 60, 0.7f).zoom, asked.zoom * 0.7f, 1e-5f, "a steady out multiplies");
    near(shown(steady("zoom", ",\"amount\":2"), Sound::Loud, 60, 1.0f).zoom, std::min(3.0f, SceneParams::schema()[static_cast<size_t>(SceneParams::slotOf("zoom"))].max), 1e-5f, "and is held to the range");

    // The same picture at the same time at any frame rate, through maths with bends in it.
    const auto bent = loads(knob + "{\"id\":\"w\",\"type\":\"curve\",\"in\":\"k\",\"points\":[[0,0],[0.4,0.7],[0.6,0.1],[1,0.8]],\"shape\":\"smooth\"},"
                                   "{\"id\":\"o\",\"type\":\"out\",\"in\":\"w\",\"target\":\"zoom\",\"level\":\"steady\"}");
    std::vector<SceneParams> at30;
    std::vector<SceneParams> at60;
    std::vector<SceneParams> at120;
    shown(bent, Sound::None, 30, 1.0f, &at30);
    shown(bent, Sound::None, 60, 1.0f, &at60);
    shown(bent, Sound::None, 120, 1.0f, &at120);
    float apart = 0.0f;
    // The turn comes ahead of the frame it is first in, so a frame's end is the same moment in all three.
    for (size_t i = 0; i < at30.size(); ++i) apart = std::max({apart, std::fabs(at30[i].zoom - at60[2 * i + 1].zoom), std::fabs(at30[i].zoom - at120[4 * i + 3].zoom)});
    check(apart < 1.0e-5f, "30, 60 and 120 fps are at the same place at the same time (" + std::to_string(apart) + " apart)");

    // It is the look: a fade never adds it twice, and what is held to a swing around the look swings around it.
    asked.paramFadeSec = 0.5f;
    near(shown(zoom, Sound::Loud, 60, 0.2f).zoom, asked.zoom + 0.1f, 1e-5f, "a fading look has it once");
    asked.paramFadeSec = 0.0f;
    check(0.9f * paramTarget("exposure")->scale > geode::viz::safety::kMaxExposureSwing, "past the swing");
    near(shown(steady("exposure"), Sound::Loud, 60, 0.9f).exposure, 0.9f * paramTarget("exposure")->scale, 1e-5f, "a setting is not held to a reaction's swing");
    check(shown(steady("bloom"), Sound::Loud, 60, 1.0f).bloom <= geode::viz::safety::kMaxBloom, "safety::apply still comes last");

    // Reaction strength by a knob: what the reactions and the other outs of that very frame go by.
    const std::string push = ",{\"id\":\"c\",\"type\":\"constant\",\"value\":1},{\"id\":\"p\",\"type\":\"out\",\"in\":\"c\",\"target\":\"warp\",\"amount\":0.4}";
    const auto strength = [&](float at) {
        auto r = std::make_unique<Resolver>();
        std::array<geode::viz::ReactRoute, geode::viz::ReactionEngine::kRoutes> routes{};
        routes[0].enabled = true;
        routes[0].source = geode::viz::ReactSource::Level;
        routes[0].target = geode::viz::LfoTarget::Twist;
        routes[0].amount = 0.5f;
        r->setReactionRoutes(routes);
        Setup setup(steady("reactAmount", ",\"mode\":\"multiply\"", push));
        setup.turn("k", at);
        r->soundGraph().set(setup);
        GeodeSoundFrame f = loudFrame(1);
        f.level = 1.0f;
        r->soundGraph().hop(f, {}, 512, 512);
        return r->step(asked, f, 1.0f / 60.0f, settings, context).params;
    };
    const SceneParams off = strength(0.0f);
    const SceneParams half = strength(0.5f);
    const SceneParams full = strength(1.0f);
    check(off.twist == asked.twist && off.warp == asked.warp, "a knob that takes Reaction strength to 0 stills the first frame");
    check(full.twist > asked.twist && full.warp > asked.warp, "and at 1 it moves");
    near(half.twist, 0.5f * full.twist, 1e-6f, "half the strength, half the reaction");
    near(half.warp, 0.5f * full.warp, 1e-6f, "and half the graph");
}

// A track at another rate brings hops of another length: a lag and a spring go on at their own pace.
void testHopLengths() {
    for (const char* rest : {"\"type\":\"lag\",\"rise\":0.4", "\"type\":\"lag\",\"rise\":0.4,\"overshootRise\":0.3", "\"type\":\"spring\"", "\"type\":\"spring\",\"damping\":2"}) {
        Bench even(node(rest));
        Bench mixed(node(rest));
        even.step(0);
        mixed.step(0);
        float a = 0;
        float b = 0;
        for (int i = 0; i < 12; ++i) a = even.step(1);
        for (const float dt : {0.02f, 0.02f, 0.01f, 0.05f, 0.02f}) {
            mixed.dt = dt;
            b = mixed.step(1);
        }
        near(b, a, 1e-5f, std::string("hops of any length, the same place in the same time: ") + rest);
    }
}

// The page's worked example (docs/sound-nodes.md, "A set at work").
void testWorkedExample() {
    const auto program = loads(R"({"id": "bands", "type": "bands", "low": 60, "high": 10000, "count": 12},
        {"id": "hits", "type": "trigger", "in": "bands", "threshold": 0.6, "releaseThreshold": 0.4, "decay": 0.5},
        {"id": "share", "type": "combine", "in": "hits", "op": "average"},
        {"id": "glow", "type": "out", "in": "share", "target": "bloom", "amount": 0.4})");
    NodeRunner runner(program);
    GeodeSoundFrame f{};
    const auto hop = [&](int from, int to) {
        std::fill(std::begin(f.spectrum), std::end(f.spectrum), 0.0f);
        std::fill(f.spectrum + from, f.spectrum + to, 1.0f);
        runner.step(f, {kDt, 20000.0f});
        return runner.value(2);
    };
    hop(0, 0);
    // 60 Hz to 92 Hz is a twelfth of it, points 10 to 14.
    near(hop(11, 13), 1.0f / 12.0f, 1e-6f, "one band's hit is a twelfth of the glow");
    for (int i = 0; i < 24; ++i) hop(11, 13);
    near(runner.value(2), 0.52f / 12.0f, 1e-5f, "which fades while it is held");
    near(hop(0, 64), (0.5f + 11.0f) / 12.0f, 1e-5f, "and the others hit without starting it over");
}

long bytesOf(const std::shared_ptr<const Program>& program) {
    const long before = allocated.load();
    const NodeRunner runner(program);
    return static_cast<long>(sizeof(NodeRunner)) + allocated.load() - before;
}

void printCost(const std::vector<Example>& all) {
    std::string many = "{\"id\":\"n0\",\"type\":\"band\"}";
    const char* kinds[] = {"\"type\":\"filter\",\"width\":1", "\"type\":\"trigger\",\"threshold\":0.5", "\"type\":\"lag\",\"overshootRise\":0.2", "\"type\":\"spring\""};
    for (int i = 1; i < kMaxNodes; ++i) many += ",{\"id\":\"n" + std::to_string(i) + "\",\"in\":\"n0\"," + kinds[i % 4] + "}";
    // Sixteen bands, each with a lag and a spring, and the most of them: as sets, and a node for each.
    const std::string set = "{\"id\":\"b\",\"type\":\"bands\"},{\"id\":\"l\",\"type\":\"lag\",\"in\":\"b\"},{\"id\":\"s\",\"type\":\"spring\",\"in\":\"l\"},"
                            "{\"id\":\"m\",\"type\":\"combine\",\"in\":\"s\"},{\"id\":\"o\",\"type\":\"out\",\"in\":\"m\",\"target\":\"zoom\"}";
    const std::vector<float> edges = loads(set)->edges;
    std::string apart;
    std::string most[2];
    for (size_t c = 0; c < 16; ++c) {
        const std::string at = std::to_string(c);
        char ends[80];
        std::snprintf(ends, sizeof ends, "\"low\":%.9g,\"high\":%.9g", static_cast<double>(edges[c]), static_cast<double>(edges[c + 1]));
        apart += "{\"id\":\"b" + at + "\",\"type\":\"band\"," + ends + "},{\"id\":\"l" + at + "\",\"type\":\"lag\",\"in\":\"b" + at + "\"},{\"id\":\"s" + at + "\",\"type\":\"spring\",\"in\":\"l" + at + "\"},";
        most[c / 8] += (c % 8 > 0 ? ",\"s" : "\"s") + at + "\"";
    }
    apart += "{\"id\":\"m0\",\"type\":\"math\",\"op\":\"max\",\"in\":[" + most[0] + "]},{\"id\":\"m1\",\"type\":\"math\",\"op\":\"max\",\"in\":[" + most[1] +
             "]},{\"id\":\"m\",\"type\":\"math\",\"op\":\"max\",\"in\":[\"m0\",\"m1\"]},{\"id\":\"o\",\"type\":\"out\",\"in\":\"m\",\"target\":\"zoom\"}";
    check(played(loads(set), {"o"}, true) == played(loads(apart), {"o"}, true), "a chain of sets gives what sixteen chains give");
    // And as much as a file may ask for: every channel in a spring, but for the source and its echoes.
    std::string largest = "{\"id\":\"n0\",\"type\":\"source\",\"source\":\"spectrum\",\"all\":true}";
    for (int i = 1; i < kMaxGraphChannels / kMaxChannels; ++i) {
        largest += ",{\"id\":\"n" + std::to_string(i) + "\",\"in\":\"n0\"," + (i < 4 ? "\"type\":\"filter\",\"width\":1" : "\"type\":\"spring\"") + "}";
    }

    const auto detail = std::make_unique<geode::sound::SoundDetail>();
    detail->has = 15;
    detail->fineHz = 11.7f;
    detail->topHz = 20000.0f;
    detail->level.fill(0.5f);
    const auto cost = [&](const std::shared_ptr<const Program>& program) {
        auto runner = std::make_unique<NodeRunner>(program);
        runner->reset(1);
        // The best of a few runs: the machine is shared.
        double best = 1.0e12;
        float keep = 0;
        for (int run = 0; run < 5; ++run) {
            constexpr int kSteps = 4000;
            const auto start = std::chrono::steady_clock::now();
            for (int i = 0; i < kSteps; ++i) {
                GeodeSoundFrame f = loudFrame(i);
                f.spectrum[i % 64] = 1.0f;
                runner->step(f, {HopTime{}.seconds, 20000.0f, detail.get()});
                keep += runner->value(0);
            }
            best = std::min(best, std::chrono::duration<double, std::nano>(std::chrono::steady_clock::now() - start).count() / kSteps);
        }
        return keep == 12345.0f ? 0.0 : best;
    };
    const auto print = [&](const char* name, const std::shared_ptr<const Program>& program) {
        std::printf("step: %-20s %7.0f ns a hop, %6ld bytes\n", name, cost(program), bytesOf(program));
    };
    for (const Example& e : all) print(e.file, e.program);
    print("64 costly nodes", loads(many));
    print("16 bands as a set", loads(set));
    print("16 chains", loads(apart));
    print("the largest", loads(largest));
    std::printf("size: GraphPlayer %zu bytes, the rest only while a graph is loaded\n", sizeof(GraphPlayer));
}

}  // namespace

int main(int argc, char** argv) {
    const std::vector<Example> all = examples(argc > 1 ? argv[1] : "app/src/main/assets/sound_nodes/");
    testMaths();
    testBand();
    testLag();
    testTrigger();
    testShapers();
    testAreaAndCount();
    testDelays();
    testWave();
    testChoosers();
    testLogic();
    testPush();
    testKnobs();
    testErrors();
    testDocuments();
    testCapacity();
    testSetsPerChannel();
    testSets();
    testHopLengths();
    testWorkedExample();
    testSteadyRefusals();
    testHostile(all);
    testRandomDocuments();
    testFrameRates(all);
    testReset(all);
    testPlayer();
    testResolver();
    testSteady();
    printCost(all);
    if (failures != 0) {
        std::printf("%d sound node checks failed\n", failures);
        return 1;
    }
    std::printf("sound nodes ok\n");
    return 0;
}
