// Host test of the analysis network's runner (core/sound/network, core/soundfile/NetworkFile, docs/analysis-network.md):
// the operator table holds together; wires, widths, order and what is left out; every refusal with the node it names;
// wires from the hop before, wires that pick channels, what the engine hands over; audio, spectrum, bands and level against worked numbers at 44.1 and 48 kHz; a reset and a new format equal a fresh
// start bit for bit; a value that is no number stops at its operator; a step, a reset and a fill allocate nothing; the
// frame filler beside the real SoundEngine changes the fields it fills and no other; hostile text and documents. Prints
// what a hop costs.
//
//   analysis_network_test [docs/analysis-network.md]
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <limits>
#include <memory>
#include <new>
#include <numbers>
#include <random>
#include <set>
#include <sstream>
#include <string>
#include <vector>

#include "FrameDifference.hpp"
#include "sound/Fft.hpp"
#include "sound/SoundEngine.hpp"
#include "sound/network/FrameFiller.hpp"
#include "sound/network/Network.hpp"
#include "soundfile/NetworkFile.hpp"

namespace {
std::atomic<long> allocations{0};
}  // namespace

// Counted, so a step can be shown to make none; out of line for the reason cast_audio_test.cpp gives.
[[gnu::noinline]] void* operator new(std::size_t n) {
    allocations.fetch_add(1, std::memory_order_relaxed);
    if (void* p = std::malloc(n != 0 ? n : 1)) return p;
    throw std::bad_alloc();
}
[[gnu::noinline]] void operator delete(void* p) noexcept { std::free(p); }
[[gnu::noinline]] void operator delete(void* p, std::size_t) noexcept { std::free(p); }

namespace {

using namespace geode::sound::net;
using geode::sound::Fft;
using geode::sound::SoundEngine;
using geode::sound::test::FieldDifference;
using geode::sound::test::frameDifferences;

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

constexpr int kHop = 512;
const Format k48{48000.0f, kHop};
const Format k44{44100.0f, kHop};

// ---- toy operators

int made = 0;

// `count` channels: value, value + 1, ... A width from a setting.
class Ramp final : public Operator {
public:
    Ramp() { ++made; }
    bool configure(const Format&, std::span<const float> s, std::span<const int>, std::span<int> out) override {
        value_ = s[0];
        out[0] = static_cast<int>(s[1]);
        return true;
    }
    void step(const Hop&, std::span<const std::span<const float>>, std::span<const std::span<float>> out) override {
        for (size_t i = 0; i < out[0].size(); ++i) out[0][i] = value_ + static_cast<float>(i);
    }
    void reset() override {}

private:
    float value_ = 0.0f;
};
constexpr SettingInfo kRampSettings[] = {number("value", 0.0f, -100.0f, 100.0f), whole("count", 1, 0, 100000)};
constexpr OperatorType kRamp{"ramp", 0, 0, "", "values", kRampSettings, make<Ramp>};

// value * by, by left out is 1; and their sum. The size rule; refuses 44.1 kHz when told to.
class Gain final : public Operator {
public:
    bool configure(const Format& f, std::span<const float> s, std::span<const int> in, std::span<int> out) override {
        out[0] = out[1] = sharedWidth(in);
        return out[0] > 0 && !(s[0] > 0.5f && f.rate < 48000.0f);
    }
    void step(const Hop&, std::span<const std::span<const float>> in, std::span<const std::span<float>> out) override {
        for (size_t i = 0; i < out[0].size(); ++i) {
            const float a = in[0][in[0].size() == 1 ? 0 : i];
            const float b = in.size() < 2 ? 1.0f : in[1][in[1].size() == 1 ? 0 : i];
            out[0][i] = a * b;
            out[1][i] = a + b;
        }
    }
    void reset() override {}
};
constexpr SettingInfo kGainSettings[] = {flag("only48", false)};
constexpr OperatorType kGain{"gain", 1, 2, "value|by", "product|sum", kGainSettings, make<Gain>};

// A list of inputs end to end, and how long since the start: state.
class Join final : public Operator {
public:
    bool configure(const Format&, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        out[0] = 0;
        for (const int w : in) out[0] += w;
        out[1] = 1;
        seconds_ = 0.0f;
        return true;
    }
    void step(const Hop& hop, std::span<const std::span<const float>> in, std::span<const std::span<float>> out) override {
        auto to = out[0].begin();
        for (const auto& wire : in) to = std::copy(wire.begin(), wire.end(), to);
        seconds_ += hop.seconds;
        out[1][0] = seconds_;
    }
    void reset() override { seconds_ = 0.0f; }

private:
    float seconds_ = 0.0f;
};
constexpr OperatorType kJoin{"join", 1, kMaxInputs, "wire", "all|seconds", {}, make<Join>};

// Gives what is no number in one place and 7 in another.
class Broken final : public Operator {
public:
    bool configure(const Format&, std::span<const float>, std::span<const int>, std::span<int> out) override {
        out[0] = 4;
        return true;
    }
    void step(const Hop&, std::span<const std::span<const float>>, std::span<const std::span<float>> out) override {
        out[0][0] = std::numeric_limits<float>::quiet_NaN();
        out[0][1] = 7.0f;
        out[0][2] = -std::numeric_limits<float>::infinity();
        out[0][3] = std::numeric_limits<float>::max();
    }
    void reset() override {}
};
constexpr OperatorType kBroken{"broken", 0, 0, "", "values", {}, make<Broken>};

int tooLong(const Format&, std::span<const float>) { return kMaxWindow + 1; }
constexpr OperatorType kGreedy{"greedy", 1, 1, "audio", "values|sum", kGainSettings, make<Gain>, tooLong};

// Three channels with names, how many steps there have been and its double and triple; and one more than its input, which
// it reads as it lies.
class Count final : public Operator {
public:
    bool configure(const Format&, std::span<const float>, std::span<const int>, std::span<int> out) override {
        out[0] = 3;
        out[1] = 1;
        steps_ = 0.0f;
        return true;
    }
    void step(const Hop&, std::span<const std::span<const float>> in, std::span<const std::span<float>> out) override {
        steps_ += 1.0f;
        for (size_t i = 0; i < 3; ++i) out[0][i] = steps_ * static_cast<float>(i + 1);
        out[1][0] = in.empty() ? 0.0f : 1.0f + in[0][0];
    }
    void reset() override { steps_ = 0.0f; }
    float steps() const { return steps_; }

private:
    float steps_ = 0.0f;
};
constexpr OperatorType kCount{"count", 0, 1, "value", "times|more", {}, make<Count>, nullptr, nullptr, "once|twice|thrice"};
// Says it has two channels and has three.
constexpr OperatorType kLiar{"liar", 0, 1, "value", "times|more", {}, make<Count>, nullptr, nullptr, "once|twice"};

constexpr const OperatorType* kToys[] = {&kAudio, &kSpectrum, &kBands, &kLevel, &kEngine, &kRamp, &kGain, &kJoin, &kBroken, &kCount, &kLiar, &kGreedy};

// ---- helpers

std::string file(const std::string& nodes, const std::string& publish = "", const std::string& frame = "") {
    return R"({"format":"geode-analysis-network","version":1,"nodes":[)" + nodes + R"(],"publish":[)" + publish + R"(],"frame":[)" + frame + "]}";
}
std::string pub(const std::string& name, const std::string& from) { return R"({"name":")" + name + R"(","from":")" + from + "\"}"; }
std::string fill(const std::string& field, const std::string& from) { return R"({"field":")" + field + R"(","from":")" + from + "\"}"; }

std::unique_ptr<Network> running(const std::string& text, const Format& format = k48, std::span<const Given> given = {}) {
    const Loaded loaded = load(text, kToys);
    check(loaded.program != nullptr, "loads: " + loaded.error.text() + "\n     " + text);
    if (!loaded.program) std::exit(1);
    auto network = std::make_unique<Network>(loaded.program);
    Error error;
    network->configure(format, error, given);
    check(network->ready(), "configures: " + error.text() + "\n     " + text);
    if (!network->ready()) std::exit(1);
    return network;
}

std::vector<float> read(const Network& network, const char* name) {
    const int at = network.find(name);
    check(at >= 0, std::string("published: ") + name);
    if (at < 0) std::exit(1);
    const std::span<const float> values = network.channel(at);
    return {values.begin(), values.end()};
}

struct Song {
    std::vector<float> left;
    std::vector<float> right;
};

Song tone(double rate, double hz, double left, double right, int samples) {
    Song song;
    for (int i = 0; i < samples; ++i) {
        const double s = std::sin(2.0 * std::numbers::pi * hz * i / rate);
        song.left.push_back(static_cast<float>(left * s));
        song.right.push_back(static_cast<float>(right * s));
    }
    return song;
}

// A bass line, a few partials, clicks and noise, never quiet and never still.
Song music(double rate, double seconds, unsigned seed) {
    Song song;
    std::mt19937 random(seed);
    std::uniform_real_distribution<float> noise(-1.0f, 1.0f);
    const int samples = static_cast<int>(rate * seconds);
    for (int i = 0; i < samples; ++i) {
        const double t = i / rate;
        const double beat = std::fmod(t, 0.41);
        const double bass = 0.3 * std::exp(-6.0 * beat) * std::sin(2.0 * std::numbers::pi * 55.0 * t);
        const double pad = 0.12 * std::sin(2.0 * std::numbers::pi * 440.0 * t) + 0.08 * std::sin(2.0 * std::numbers::pi * 1318.5 * t);
        const double hat = 0.1 * std::exp(-60.0 * std::fmod(t, 0.205)) * static_cast<double>(noise(random));
        song.left.push_back(static_cast<float>(bass + pad + hat));
        song.right.push_back(static_cast<float>(bass + 0.5 * pad - hat));
    }
    return song;
}

Samples samplesAt(const Song& song, size_t hop) {
    return {std::span(song.left).subspan(hop * kHop, kHop), std::span(song.right).subspan(hop * kHop, kHop)};
}

size_t play(Network& network, const Song& song) {
    const size_t hops = song.left.size() / kHop;
    for (size_t h = 0; h < hops; ++h) {
        network.step({static_cast<int64_t>((h + 1) * kHop), static_cast<float>(kHop) / network.format().rate}, samplesAt(song, h));
    }
    return hops;
}

const std::string kAudioNode = R"({"id":"a","type":"audio"})";
const std::string kWhole = kAudioNode + R"(,{"id":"s","type":"spectrum","in":"a"},{"id":"b","type":"bands","in":"s"},)"
                                        R"({"id":"l","type":"level","in":"a.mono","scale":"linear"},{"id":"u","type":"level","in":"a.side","scale":"unit"})";
const std::string kWholePublish = pub("spectrum", "s") + "," + pub("bands", "b") + "," + pub("rms", "l.rms") + "," + pub("side", "u.peak");

// ---- the table

void testTable() {
    std::set<std::string> names;
    for (const OperatorType* type : operators()) {
        const std::string name = type->name;
        check(names.insert(name).second, name + " is in the table once");
        check(findOperator(operators(), name) == type, name + " is found by its name");
        check(type->minInputs >= 0 && type->minInputs <= type->maxInputs && type->maxInputs <= kMaxInputs, name + ": its number of inputs");
        check((type->maxInputs == 0) == (wordCount(type->inputs) == 0), name + ": its inputs are named");
        check(wordCount(type->outputs) >= 1, name + ": it has an output");
        std::set<std::string_view> outputs;
        for (int i = 0; i < wordCount(type->outputs); ++i) outputs.insert(wordAt(type->outputs, i));
        check(outputs.size() == static_cast<size_t>(wordCount(type->outputs)) && !outputs.contains(""), name + ": each output has a name of its own");
        check(type->settings.size() <= static_cast<size_t>(kMaxSettings), name + ": its number of settings");
        std::set<std::string> keys{"id", "type", "in", "pos"};
        std::vector<float> defaults;
        for (const SettingInfo& s : type->settings) {
            check(keys.insert(s.key).second, name + "." + s.key + " is a word of the file's or given twice");
            defaults.push_back(s.fallback);
            if (s.kind == SettingKind::Choice) {
                check(!wordAt(s.choices, static_cast<int>(s.fallback)).empty(), name + "." + s.key + ": its default is a choice");
            } else {
                check(s.lo < s.hi && s.fallback >= s.lo && s.fallback <= s.hi, name + "." + s.key + ": its default is in its range");
            }
        }
        check(type->wrong == nullptr || type->wrong(defaults) == nullptr, name + ": its defaults go together");
        check(type->make() != nullptr, name + " can be made");
        const std::string_view lists = type->channels;
        const auto ends = std::count(lists.begin(), lists.end(), ';');
        check(ends < wordCount(type->outputs), name + ": no more lists of channel names than outputs");
        for (int i = 0; i < wordCount(type->outputs); ++i) {
            const std::string_view channels = channelNames(*type, i);
            std::set<std::string_view> each;
            for (int k = 0; k < wordCount(channels); ++k) each.insert(wordAt(channels, k));
            check(each.size() == static_cast<size_t>(wordCount(channels)) && !each.contains(""), name + ": each channel has a name of its own");
        }
    }
    check(findOperator(operators(), "nothing") == nullptr, "an unknown name finds nothing");
    check(placeOf("a|bc|d", "bc") == 1 && placeOf("a|bc|d", "b") == -1 && placeOf("", "") == -1 && wordAt("a|bc", 2).empty() && wordAt("a", -1).empty(), "words");
    check(sharedWidth(std::vector{1, 5, 1, 5}) == 5 && sharedWidth(std::vector{3, 5}) == 0 && sharedWidth(std::vector{1, 1}) == 1, "the size rule");
}

// ---- wires

void testWires() {
    // The file's order is not the running order; a named output; one spreads to all; an optional input left out.
    auto n = running(file(R"({"id":"all","type":"join","in":["g.sum","g","one","r"]},{"id":"g","type":"gain","in":["r","two"]},{"id":"one","type":"gain","in":"r"},)"
                          R"({"id":"r","type":"ramp","value":1,"count":3},{"id":"two","type":"ramp","value":2})",
                          pub("all", "all") + "," + pub("time", "all.seconds")));
    n->step({512, 0.25f}, {});
    n->step({1024, 0.25f}, {});
    check(read(*n, "all") == std::vector<float>({3, 4, 5, 2, 4, 6, 1, 2, 3, 1, 2, 3}), "the wires carry what they should");
    check(read(*n, "time") == std::vector<float>({0.5f}), "a hop's seconds arrive");
    check(n->published().size() == 13 && n->channels()[1].offset == 12 && n->channels()[1].name == "time" && n->find("none") == -1, "channels lie side by side, in the file's order");
    check(n->steps() == 2 && n->badValues() == 0 && n->badNode().empty(), "two steps, no bad value");

    // Two inputs of one width pair up.
    n = running(file(R"({"id":"r","type":"ramp","value":1,"count":3},{"id":"q","type":"ramp","value":5,"count":3},{"id":"g","type":"gain","in":["r","q"]})", pub("g", "g")));
    n->step({}, {});
    check(read(*n, "g") == std::vector<float>({5, 12, 21}), "equal widths pair by position");

    // What nothing published depends on is not made, not even the audio.
    made = 0;
    n = running(file(kAudioNode + R"(,{"id":"s","type":"spectrum","in":"a"},{"id":"x","type":"ramp"},{"id":"y","type":"gain","in":"x"},{"id":"r","type":"ramp"},{"id":"g","type":"gain","in":"r"})",
                     pub("g", "g") + "," + pub("again", "g")));
    check(n->program().ops.size() == 2 && made == 1, "operators nothing reads are left out");
    n = running(file(kWhole));
    n->step({}, {});
    check(n->program().ops.empty() && n->memoryFloats() == 0 && n->published().empty(), "a network that publishes nothing runs nothing");
    n = running(file(""));
    n->step({}, {});
    check(n->ready(), "an empty network is a network");
}

// ---- the hop before

void testBefore() {
    // Round a loop: each counts one more than the other did a hop ago.
    const std::string loop = R"({"id":"p","type":"count","in":{"before":"q.more[0]"}},{"id":"q","type":"count","in":"p.more"})";
    auto n = running(file(loop, pub("p", "p.more") + "," + pub("q", "q.more")));
    const auto both = [&] { return std::vector{read(*n, "p")[0], read(*n, "q")[0]}; };
    n->step({}, {});
    check(both() == std::vector<float>({1, 2}), "the hop before the first is 0");
    n->step({}, {});
    n->step({}, {});
    check(both() == std::vector<float>({5, 6}), "and then the value of the hop before");
    n->reset();
    n->step({}, {});
    check(both() == std::vector<float>({1, 2}), "and 0 again after a reset");

    // The same wherever the source stands in the file, before its reader, after it, or its reader itself.
    const std::string source = R"({"id":"c","type":"count"})";
    const std::string reader = R"({"id":"j","type":"join","in":["c",{"before":"c"},{"before":"c.times[twice]"}]})";
    for (const std::string& nodes : {source + "," + reader, reader + "," + source}) {
        n = running(file(nodes, pub("j", "j")));
        n->step({}, {});
        check(read(*n, "j") == std::vector<float>({1, 2, 3, 0, 0, 0, 0}), "beside this hop's, 0 at first");
        n->step({}, {});
        check(read(*n, "j") == std::vector<float>({2, 4, 6, 1, 2, 3, 2}), "beside this hop's");
    }
    n = running(file(R"({"id":"g","type":"gain","in":["one",{"before":"g.sum[0]"}]},{"id":"one","type":"ramp","value":1})", pub("g", "g.sum")));
    for (int i = 0; i < 5; ++i) n->step({}, {});
    check(read(*n, "g") == std::vector<float>({5}), "a node can read itself, a hop ago");

    // What is read only from the hop before runs all the same, and a window asked for that way is as long.
    n = running(file(kAudioNode + R"(,{"id":"s","type":"spectrum","in":{"before":"a"},"size":1024},{"id":"t","type":"spectrum","in":"a","size":1024})", pub("s", "s") + "," + pub("t", "t")));
    const Song song = music(48000.0, 0.2, 12);
    std::vector<float> last(513);
    for (size_t h = 0; h < 10; ++h) {
        n->step({}, samplesAt(song, h));
        check(read(*n, "s") == last, "a spectrum of the window a hop ago is the spectrum of a hop ago");
        last = read(*n, "t");
    }
}

// ---- some of a wire's channels

void testPicks() {
    auto n = running(file(R"({"id":"r","type":"ramp","value":10,"count":6},{"id":"c","type":"count"},{"id":"j","type":"join","in":["r[2]","r.values[4..5]","c[twice]","c.times[once..twice]","c[2]"]})",
                          pub("j", "j") + "," + pub("some", "r[1..3]") + "," + pub("named", "c[twice..thrice]"),
                          fill("rms", "some[2]") + "," + fill("flux", "named[thrice]") + R"(,{"fields":["kick","snare"],"from":"named"},{"fields":["keyHue","level"],"from":"some[0..1]"})"));
    const FrameFiller filler(*n);
    GeodeSoundFrame frame{};
    n->step({}, {});
    filler.fill(frame);
    check(read(*n, "j") == std::vector<float>({12, 14, 15, 2, 1, 2, 3}), "channels by place and by name");
    check(read(*n, "some") == std::vector<float>({11, 12, 13}) && read(*n, "named") == std::vector<float>({2, 3}), "published by a part");
    check(frame.rms == 13.0f && frame.flux == 3.0f && frame.kick == 2.0f && frame.snare == 3.0f && frame.keyHue == 11.0f && frame.level == 12.0f, "fields from a part, and side by side");
    // An array and a number after it out of one channel.
    n = running(file(R"({"id":"r","type":"ramp","count":25})", pub("r", "r"), R"({"fields":["chromaFast","chroma","hat"],"from":"r"})"));
    n->step({}, {});
    FrameFiller(*n).fill(frame);
    check(frame.chromaFast[0] == 0.0f && frame.chromaFast[11] == 11.0f && frame.chroma[0] == 12.0f && frame.hat == 24.0f, "arrays take as many as they hold");
}

// ---- what the engine hands over

void testEngine() {
    std::vector<float> rms{0.25f};
    std::vector<float> mag(129, 1.0f);
    std::vector<float> flow{0, 1, 0, 1, 0};
    const std::vector<Given> given{{"rms", rms}, {"mag", mag}, {"flow", flow}, {"nobody asks for this", mag}};
    const std::string nodes = R"({"id":"e","type":"engine"},{"id":"j","type":"join","in":["e.rms","e.flow[allowed..warm]",{"before":"e.rms"}]},{"id":"b","type":"bands","in":"e.mag","low":2000,"high":4000})";
    auto n = running(file(nodes, pub("j", "j") + "," + pub("b", "b") + "," + pub("flow", "e.flow")), k48, given);
    n->step({}, {});
    check(read(*n, "j") == std::vector<float>({0.25f, 1, 0, 0}) && read(*n, "flow") == flow && read(*n, "b")[6] > 0.0f, "what the caller hands over, by name");
    rms[0] = 0.5f;
    flow[1] = 0.0f;
    n->step({}, {});
    check(read(*n, "j") == std::vector<float>({0.5f, 0, 0, 0.25f}), "read where it lies, and as it was a hop ago");
    check(n->memoryFloats() == 5 + 1 + 13 + 4 + 13 + 5, "with no copy of it: " + std::to_string(n->memoryFloats()));
    n->reset();
    check(read(*n, "flow") == std::vector<float>(5), "a reset clears what is given out");
    n->step({}, {});
    check(read(*n, "j") == std::vector<float>({0.5f, 0, 0, 0}), "and the hop before");

    const auto refused = [&](const std::string& text, std::span<const Given> what, const std::string& says) {
        const Loaded loaded = load(text, kToys);
        check(loaded.program != nullptr, "loads: " + loaded.error.text());
        if (!loaded.program) return;
        Network network(loaded.program);
        Error e;
        const bool runs = network.configure(k48, e, what);
        check(!runs && e.node == "e" && e.message.find(says) != std::string::npos, says + "\n     but it said: " + e.text());
        network.step({}, {});
    };
    refused(file(nodes, pub("j", "j")), {}, "nothing hands over its output flow here");
    refused(file(nodes, pub("t", "e.tilted")), given, "nothing hands over its output tilted here");
    const std::vector<Given> narrow{{"flow", rms}};
    refused(file(R"({"id":"e","type":"engine"})", pub("f", "e.flow")), narrow, "its output flow has a width of 1, and names for 5");
}

void testOperatorAt() {
    auto n = running(file(R"({"id":"c","type":"count"},{"id":"d","type":"count"},{"id":"r","type":"ramp"})", pub("c", "c") + "," + pub("r", "r")));
    Count* count = n->operatorAt<Count>("c");
    check(count != nullptr, "a node's operator, by its type");
    check(n->operatorAt<Join>("c") == nullptr && n->operatorAt<Count>("r") == nullptr, "and by no other");
    check(n->operatorAt<Count>("d") == nullptr && n->operatorAt<Count>("x") == nullptr, "none for a node that does not run, or is not there");
    if (count == nullptr) return;
    n->step({}, {});
    Error error;
    check(count->steps() == 1.0f && n->configure(k44, error) && n->operatorAt<Count>("c") == count && count->steps() == 0.0f, "it stays the same one");
}

// ---- refusals

void testErrors() {
    const auto refusedText = [](const std::string& text, const std::string& node, const std::string& says) {
        const Loaded loaded = load(text, kToys);
        check(loaded.program == nullptr, "refused: " + says);
        check(loaded.error.node == node && loaded.error.message.find(says) != std::string::npos,
              "\"" + node + "\": " + says + "\n     but it said: " + loaded.error.text());
    };
    const std::string nodes = R"({"id":"r","type":"ramp","count":3})";
    refusedText("", "", "not a JSON object");
    refusedText("[]", "", "not a JSON object");
    refusedText(std::string(kMaxTextBytes + 1, ' '), "", "over 64 KB");
    refusedText(R"({"format":"geode-sound-nodes","version":1,"nodes":[]})", "", "format must be");
    refusedText(R"({"format":"geode-analysis-network","nodes":[]})", "", "version must be");
    refusedText(R"({"format":"geode-analysis-network","version":2,"nodes":[]})", "", "newer than this app reads");
    refusedText(R"({"format":"geode-analysis-network","version":1})", "", "nodes must be a list");
    refusedText(R"({"format":"geode-analysis-network","version":1,"nodes":[],"extends":"x"})", "", "there is no setting \"extends\"");
    refusedText(R"({"format":"geode-analysis-network","version":1,"name":3,"nodes":[]})", "", "name must be text");
    refusedText(R"({"format":"geode-analysis-network","version":1,"name":")" + std::string(81, 'x') + R"(","nodes":[]})", "", "at most 80 bytes");
    refusedText(R"({"format":"geode-analysis-network","version":1,"nodes":[],"publish":{"a":"r"}})", "", "publish must be a list");
    refusedText(file(nodes, R"({"name":"a"})"), "", "publish must be a list");
    refusedText(file(nodes, "", R"({"field":"rms","from":"a","more":"b"})"), "", "frame must be a list");
    refusedText(file("3"), "", "must be an object");
    refusedText(file(R"({"type":"ramp"})"), "", "has no id");
    refusedText(file(R"({"id":"a b","type":"ramp"})"), "", "letters, digits, _ or -, not \"a b\"");
    refusedText(file(R"({"id":"r"})"), "r", "type is missing");
    refusedText(file(R"({"id":"r","type":"rmap"})"), "r", "there is no operator \"rmap\"");
    refusedText(file(nodes + "," + nodes), "r", "another node has this id");
    refusedText(file(kAudioNode + R"(,{"id":"b","type":"audio"})"), "b", "there is an audio node already, \"a\"");
    refusedText(file(R"({"id":"e","type":"engine"},{"id":"f","type":"engine"})"), "f", "there is an engine node already, \"e\"");
    refusedText(file(R"({"id":"e","type":"engine"},{"id":"g","type":"gain","in":"e.sum"})"), "g", "engine gives only: flow, tuning, slices");
    refusedText(file(R"({"id":"c","type":"count"},{"id":"g","type":"gain","in":"c[four]"})"), "g", "in names \"c[four]\", and its channels are only: once, twice, thrice");
    refusedText(file(R"({"id":"c","type":"count"},{"id":"g","type":"gain","in":"c[3]"})"), "g", "its channels are only: once");
    refusedText(file(R"({"id":"c","type":"count"},{"id":"g","type":"gain","in":"c[twice..once]"})"), "g", "that ends before it starts");
    for (const char* wrong : {"r[", "r]", "r[]", "r[1", "r[1]]", "r[-1]", "r[a]", "r[1..]", "r[..]", "r[..2]", "r[1...2]", "r[99999999999]", "[1]", "r.[1]", "r[1].values", "r[0][0]"}) {
        const Loaded loaded = load(file(nodes + R"(,{"id":"g","type":"gain","in":")" + wrong + "\"}", pub("g", "g")), kToys);
        check(loaded.program == nullptr && loaded.error.node == "g", std::string("refused: ") + wrong + ": " + loaded.error.text());
    }
    refusedText(file(kAudioNode + R"(,{"id":"g","type":"gain","in":"a.left[3]"})"), "g", "a window of audio has no fixed places");
    refusedText(file(nodes + R"(,{"id":"g","type":"gain","in":{"after":"r"}})"), "g", R"(each "id" or {"before": "id"})");
    refusedText(file(nodes + R"(,{"id":"g","type":"gain","in":[{"before":"r","x":"r"}]})"), "g", R"(each "id" or {"before": "id"})");
    refusedText(file(nodes + R"(,{"id":"g","type":"gain","in":{"before":3}})"), "g", R"(each "id" or {"before": "id"})");
    refusedText(file(nodes + R"(,{"id":"g","type":"gain","in":{"before":"q"}})"), "g", "in names \"q\", and there is no such node");
    refusedText(file(R"({"id":"g","type":"gain","in":{"before":"g"}})", pub("g", "g")), "g", R"(reads "g.product" a hop before, and its width depends on this node's own: say which channels, as in "g.product[0..11]")");
    refusedText(file(R"({"id":"g","type":"gain","in":["h",{"before":"h"}]},{"id":"h","type":"gain","in":"g"})"), "g", "the links run in a loop: g -> h -> g. One of them must be {\"before\": ...}");
    refusedText(file(R"({"id":"r","type":"ramp","in":3})"), "r", "in must be a node's id");
    refusedText(file(R"({"id":"r","type":"ramp","in":[3]})"), "r", "in must name nodes");
    refusedText(file(R"({"id":"r","type":"ramp","in":"r"})"), "r", "ramp takes no input");
    refusedText(file(R"({"id":"g","type":"gain"})"), "g", "gain takes 1 or 2 inputs (value, by), not 0");
    refusedText(file(R"({"id":"g","type":"join"})"), "g", "join takes 1 to 16 inputs (wire), not 0");
    refusedText(file(R"({"id":"s","type":"spectrum"})"), "s", "spectrum takes 1 input (audio), not 0");
    refusedText(file(nodes + R"(,{"id":"g","type":"gain","in":"q"})"), "g", "in names \"q\", and there is no such node");
    refusedText(file(nodes + R"(,{"id":"g","type":"gain","in":"r.sum"})"), "g", "in names \"r.sum\", and ramp gives only: values");
    refusedText(file(nodes + R"(,{"id":"g","type":"gain","in":"r."})"), "g", "ramp gives only: values");
    refusedText(file(R"({"id":"g","type":"gain","in":["h.sum","h"]},{"id":"h","type":"gain","in":"g"},{"id":"i","type":"gain","in":"h"})"), "h", "the links run in a loop: h -> g -> h");
    refusedText(file(R"({"id":"g","type":"gain","in":"g"})"), "g", "the links run in a loop: g -> g");
    refusedText(file(R"({"id":"r","type":"ramp","cuont":3})"), "r", "ramp has no setting \"cuont\"");
    refusedText(file(R"({"id":"r","type":"ramp","count":[3]})"), "r", "\"count\" must be a number, a word, true or false");
    refusedText(file(R"({"id":"r","type":"ramp","count":"3"})"), "r", "count must be a number");
    refusedText(file(R"({"id":"r","type":"ramp","value":NaN})"), "r", "value must be a number");
    refusedText(file(R"({"id":"r","type":"ramp","count":2.5})"), "r", "count must be a whole number");
    refusedText(file(R"({"id":"r","type":"ramp","value":1e300})"), "r", "value is 1e+300, outside -100 to 100");
    refusedText(file(R"({"id":"b","type":"bands","in":"b","low":5})"), "b", "low is 5, outside 10 to 20000 Hz");
    refusedText(file(R"({"id":"b","type":"bands","in":"b","low":500,"high":400})"), "b", "high must be above low");
    refusedText(file(R"({"id":"s","type":"spectrum","in":"s","size":1000})"), "s", "size is 1000, not a power of two");
    refusedText(file(R"({"id":"l","type":"level","in":"l","scale":"loud"})"), "l", "scale must be one of: db, unit, linear");
    refusedText(file(R"({"id":"g","type":"gain","in":"g","only48":1})"), "g", "only48 must be true or false");
    refusedText(file(nodes, pub("a", "q")), "", "published channel \"a\" is from \"q\", and there is no such node");
    refusedText(file(nodes, pub("a", "r.sum")), "", "published channel \"a\" is from \"r.sum\", and ramp gives only: values");
    refusedText(file(nodes, pub("a.b", "r")), "", "a published name must be");
    refusedText(file(nodes, pub("a", "r") + "," + pub("a", "r")), "", "two channels are published as \"a\"");
    refusedText(file(nodes, pub("a", "r"), fill("loudnes", "a")), "", "there is no frame field \"loudnes\"");
    refusedText(file(nodes, pub("a", "r"), fill("rms", "r")), "", "no channel is published as that");
    refusedText(file(nodes, pub("a", "r"), fill("rms", "a") + "," + fill("rms", "a")), "", "frame field \"rms\" is filled twice");
    refusedText(file(nodes, pub("a", "r"), fill("waveform", "a")), "", "is drawn for each picture");
    refusedText(file(nodes, pub("a", "r"), fill("fadeGain", "a")), "", "is what the player says");
    refusedText(file(nodes, pub("a", "r"), R"({"fields":["rms","kick","rms"],"from":"a"})"), "", "frame field \"rms\" is filled twice");
    refusedText(file(nodes, pub("a", "r"), R"({"fields":[],"from":"a"})"), "", "names no field");
    refusedText(file(nodes, pub("a", "r"), R"({"fields":["rms",3],"from":"a"})"), "", "frame must be a list");
    refusedText(file(nodes, pub("a", "r"), R"({"fields":"rms","from":"a"})"), "", "frame must be a list");
    refusedText(file(nodes, pub("a", "r"), fill("rms", "a[x]")), "", "its channels are picked by place, from 0");
    refusedText(file(R"({"id":"c","type":"count"})", pub("a", "c[twice..thrice]"), fill("rms", "a[once]")), "", "its channels are only: twice, thrice");
    std::string many;
    for (int i = 0; i <= kMaxNodes; ++i) many += (i > 0 ? "," : "") + (R"({"id":"n)" + std::to_string(i)) + R"(","type":"ramp"})";
    refusedText(file(many), "", "129 nodes, over the limit of 128");
    std::string channels;
    for (int i = 0; i <= kMaxPublished; ++i) channels += (i > 0 ? "," : "") + pub("c" + std::to_string(i), "r");
    refusedText(file(nodes, channels), "", "193 published channels, over the limit of 192");
    // What only a document can hold.
    Document twice;
    twice.nodes.push_back({"r", "ramp", {}, {{"value", 1.0}, {"value", 2.0}}});
    Error error;
    check(compile(twice, error, kToys) == nullptr && error.text() == "node \"r\": value is given twice", "a setting given twice: " + error.text());

    // What only shows once the rate and the widths are known.
    const auto refusedWidths = [](const std::string& text, const Format& format, const std::string& node, const std::string& says) {
        const Loaded loaded = load(text, kToys);
        check(loaded.program != nullptr, "loads: " + loaded.error.text());
        if (!loaded.program) return;
        Network network(loaded.program);
        Error e;
        check(!network.configure(format, e) && !network.ready(), "not configured: " + says);
        check(e.node == node && e.message.find(says) != std::string::npos, "\"" + node + "\": " + says + "\n     but it said: " + e.text());
        network.step({}, {});
        network.reset();
        check(network.steps() == 0 && network.published().empty() && network.channels().empty(), "a network that is not configured stands still");
    };
    refusedWidths(file(nodes + R"(,{"id":"q","type":"ramp","count":5},{"id":"g","type":"gain","in":["r","q"]})", pub("g", "g")), k48, "g",
                  "gain cannot run on r.values (width 3), q.values (width 5) at 48000 Hz");
    const std::string picky = file(nodes + R"(,{"id":"g","type":"gain","in":"r","only48":true})", pub("g", "g"));
    refusedWidths(picky, k44, "g", "gain cannot run on r.values (width 3) at 44100 Hz");
    refusedWidths(file(nodes, pub("a", "r"), fill("rms", "a")), k48, "r", "frame field \"rms\" has a width of 1, and channel \"a\" one of 3");
    refusedWidths(file(nodes, pub("a", "r"), R"({"fields":["rms","kick"],"from":"a"})"), k48, "r", "frame field \"rms\" and the 1 after it have a width of 2, and channel \"a\" one of 3");
    refusedWidths(file(nodes, pub("a", "r"), fill("rms", "a[3]")), k48, "r", "channel \"a\" one of 3, of which channels 3 to 3 are picked");
    refusedWidths(file(nodes, pub("a", "r[1..3]")), k48, "r", "gives out r.values[1..3], and that output has a width of 3");
    refusedWidths(file(nodes + R"(,{"id":"g","type":"gain","in":"r[3]"})", pub("g", "g")), k48, "g", "reads r.values[3], and that output has a width of 3");
    refusedWidths(file(nodes + R"(,{"id":"g","type":"gain","in":["r",{"before":"g[0..3]"}]})", pub("g", "g")), k48, "g", "gain cannot run on r.values (width 3), g.product[0..3] (width 4)");
    refusedWidths(file(nodes + R"(,{"id":"g","type":"gain","in":["r[0]",{"before":"g[1]"}]})", pub("g", "g")), k48, "g", "reads g.product[1], and that output has a width of 1");
    refusedWidths(file(R"({"id":"l","type":"liar"})", pub("l", "l")), k48, "l", "its output times has a width of 3, and names for 2");
    std::string many16;
    for (int i = 0; i < 17; ++i) many16 += R"(,{"id":"l)" + std::to_string(i) + R"(","type":"level","in":"a","window":32768})";
    std::string sixteen;
    for (int i = 0; i < 16; ++i) sixteen += (i > 0 ? ",\"l" : "\"l") + std::to_string(i + 1) + "\"";
    refusedWidths(file(kAudioNode + many16 + R"(,{"id":"j","type":"join","in":[)" + sixteen + "]}", pub("j", "j") + "," + pub("l", "l0")), k48, "l16", "the nodes up to here read 557056 channels, over the limit of 524288");
    refusedWidths(file(nodes, pub("a", "r"), fill("chroma", "a")), k48, "r", "frame field \"chroma\" has a width of 12, and channel \"a\" one of 3");
    refusedWidths(file(R"({"id":"r","type":"ramp","count":0})", pub("a", "r")), k48, "r", "its output values has a width of 0");
    refusedWidths(file(R"({"id":"r","type":"ramp","count":40000})", pub("a", "r")), k48, "r", "a width of 40000, outside 1 to 32768");
    refusedWidths(file(R"({"id":"r","type":"ramp","count":2049})", pub("a", "r")), k48, "r", "2049 values, over the limit of 2048");
    refusedWidths(file(kAudioNode + R"(,{"id":"s","type":"spectrum","in":"a.monoHop"})", pub("s", "s")), k48, "s", "spectrum cannot run on a.monoHop (width 512)");
    refusedWidths(file(kAudioNode + R"(,{"id":"x","type":"greedy","in":"a"})", pub("x", "x")), k48, "x", "window of 32769 samples, over the limit of 32768");
    refusedWidths(file(nodes, pub("a", "r")), {1.0f, 512}, "", "no analysis runs at");
    refusedWidths(file(nodes, pub("a", "r")), {48000.0f, 0}, "", "no analysis runs at");
    refusedWidths(file(nodes, pub("a", "r")), {std::numeric_limits<float>::quiet_NaN(), 512}, "", "no analysis runs at");
    std::string wide;
    std::string joined;
    for (int i = 0; i < 9; ++i) {
        wide += R"({"id":"w)" + std::to_string(i) + R"(","type":"ramp","count":32768},{"id":"l)" + std::to_string(i) + R"(","type":"level","in":"w)" + std::to_string(i) + R"("},)";
        joined += (i > 0 ? "," : "") + ("\"l" + std::to_string(i)) + "\"";
    }
    refusedWidths(file(wide + R"({"id":"j","type":"join","in":[)" + joined + "]}", pub("j", "j")), k48, "w7", "channels, over the limit of 262144");

    // One that failed runs once it is configured for a rate it can take, and stops again.
    Network network(load(picky, kToys).program);
    check(!network.configure(k44, error) && network.configure(k48, error) && error.text().empty(), "a second configure() can work");
    network.step({}, {});
    check(network.steps() == 1 && read(network, "g") == std::vector<float>({0, 1, 2}), "and the network runs");
    check(!network.configure(k44, error) && network.published().empty(), "and stops at one that fails");
}

// ---- the operators that come with it

void testAudio() {
    Song song;
    for (int i = 0; i < 8 * kHop; ++i) {
        song.left.push_back(static_cast<float>(i));
        song.right.push_back(static_cast<float>(3 * i));
    }
    const auto look = [&](const char* output, const char* spectrum) {
        auto one = running(file(kAudioNode + (R"(,{"id":"s","type":"spectrum","in":"a","size":)" + std::string(spectrum)) + "}", pub("w", std::string("a.") + output) + "," + pub("s", "s")));
        for (size_t h = 0; h < 5; ++h) one->step({}, samplesAt(song, h));
        return read(*one, "w");
    };
    const auto last = [](const std::vector<float>& w, float first, float step, const std::string& what) {
        bool ok = true;
        for (size_t i = 0; i < w.size(); ++i) ok = ok && w[i] == first + step * static_cast<float>(i);
        check(ok, what);
    };
    check(look("left", "1024").size() == 1024 && look("left", "256").size() == kHop && look("leftHop", "1024").size() == kHop, "windows are as long as the longest asked for");
    last(look("left", "1024"), 5 * kHop - 1024, 1, "the left window ends on the newest sample");
    last(look("right", "1024"), 3 * (5 * kHop - 1024), 3, "right");
    last(look("mono", "1024"), 2 * (5 * kHop - 1024), 2, "mono");
    last(look("side", "1024"), -(5 * kHop - 1024), -1, "side");
    last(look("leftHop", "1024"), 4 * kHop, 1, "the hop alone");
    last(look("sideHop", "256"), -4 * kHop, -1, "the hop's side");

    // A short hop is the end of a whole one; a hop of nothing is silence.
    auto n = running(file(kAudioNode, pub("w", "a.leftHop")));
    n->step({}, {std::span(song.left).subspan(100, 4), std::span(song.right).subspan(100, 4)});
    std::vector<float> w = read(*n, "w");
    check(w[kHop - 5] == 0.0f && w[kHop - 4] == 100.0f && w[kHop - 1] == 103.0f, "a short hop is taken as its last samples");
    n->step({}, {});
    w = read(*n, "w");
    check(std::count(w.begin(), w.end(), 0.0f) == kHop, "no samples are silence");
    std::vector<float> longer(kHop + 3, 1.0f);
    longer.back() = 9.0f;
    n->step({}, {longer, longer});
    check(read(*n, "w").back() == 9.0f, "of too many samples the newest are taken");

    // Samples that are no number are silence, and gone from the window once they leave it.
    longer[10] = std::numeric_limits<float>::quiet_NaN();
    n->step({}, {longer, longer});
    check(n->badValues() == 1 && n->badNode() == "a" && read(*n, "w")[7] == 0.0f, "a bad sample is silence");
}

void testOperators(const Format& format) {
    const double rate = static_cast<double>(format.rate);
    const std::string at = " at " + std::to_string(static_cast<int>(rate));
    const std::string text = file(kAudioNode + R"(,{"id":"s","type":"spectrum","in":"a.left"},{"id":"b","type":"bands","in":"s"},{"id":"fine","type":"spectrum","in":"a.left","size":16384},)"
                                               R"({"id":"low","type":"bands","in":"fine","low":27.5,"high":55},{"id":"top","type":"bands","in":"s","low":10000,"high":20000,"perOctave":24},)"
                                               R"({"id":"l","type":"level","in":"a.left","window":4096},{"id":"lin","type":"level","in":"a.side","window":4096,"scale":"linear"},)"
                                               R"({"id":"unit","type":"level","in":"a.right","window":4096,"scale":"unit"})",
                                  pub("s", "s") + "," + pub("b", "b") + "," + pub("low", "low") + "," + pub("top", "top") + "," + pub("rms", "l") + "," + pub("peak", "l.peak") + "," +
                                      pub("lin", "lin") + "," + pub("unit", "unit"));
    auto n = running(text, format);
    // A4 at half scale on the left, a tenth on the right.
    const Song a4 = tone(rate, 440.0, 0.5, 0.1, 40 * kHop);
    play(*n, a4);
    const std::vector<float> bands = read(*n, "b");
    check(bands.size() == 109, "A0 to A9 in semitones is 109 bands" + at);
    const auto loudest = std::max_element(bands.begin(), bands.end()) - bands.begin();
    // At 2048 points a semitone at 440 Hz is a bin wide, so the peak spreads over its neighbours.
    check(loudest >= 47 && loudest <= 49, "a 440 Hz tone is loudest at A4" + at + ": band " + std::to_string(loudest));
    double power = 0.0;
    for (const float v : bands) power += static_cast<double>(v) * v;
    near(static_cast<float>(std::sqrt(power)), 0.5f, 0.005f, "the bands hold the whole tone" + at);
    near(read(*n, "rms")[0], 20.0f * std::log10(0.5f / std::numbers::sqrt2_v<float>), 0.05f, "a tone's RMS in dB" + at);
    near(read(*n, "peak")[0], 20.0f * std::log10(0.5f), 0.01f, "its peak in dB" + at);
    near(read(*n, "lin")[0], 0.2f / std::numbers::sqrt2_v<float>, 0.001f, "the side's RMS, linear" + at);
    near(read(*n, "unit")[0], 1.0f + 20.0f * std::log10(0.1f / std::numbers::sqrt2_v<float>) / 60.0f, 0.001f, "RMS on 0 to 1" + at);

    // The spectrum is the engine's: a Hann window over the newest samples, a full-scale sine reads 1.
    std::vector<float> windowed(2048);
    std::vector<float> want(1025);
    for (size_t i = 0; i < 2048; ++i) {
        const float hann = static_cast<float>(0.5 - 0.5 * std::cos(2.0 * std::numbers::pi * static_cast<double>(i) / 2048.0));
        windowed[i] = a4.left[a4.left.size() - 2048 + i] * hann;
    }
    Fft(2048).magnitudes(windowed.data(), want.data());
    for (float& v : want) v *= 4.0f / 2048.0f;
    check(read(*n, "s") == want, "the spectrum is the transform of the newest window, bit for bit" + at);

    // A long window tells the lowest notes apart: E1 against its neighbours.
    n->reset();
    play(*n, tone(rate, 41.2034, 1.0, 0.0, 60 * kHop));
    const std::vector<float> low = read(*n, "low");
    check(low.size() == 13, "an octave of semitones is 13 bands" + at);
    check(std::max_element(low.begin(), low.end()) - low.begin() == 7, "E1 is loudest at E1" + at);

    // Bands above half the rate are silent, not missing.
    const std::vector<float> top = read(*n, "top");
    check(top.size() == 25, "the settings alone say how many bands" + at);
    Song white;
    std::mt19937 random(5);
    for (int i = 0; i < 20 * kHop; ++i) white.left.push_back(static_cast<float>(random() % 2001) / 1000.0f - 1.0f);
    white.right = white.left;
    play(*n, white);
    check(read(*n, "top").front() > 0.0f, "noise reaches the top bands" + at);

    // Silence sits on the floor.
    n->reset();
    n->step({}, {});
    check(read(*n, "rms")[0] == -60.0f && read(*n, "unit")[0] == 0.0f && read(*n, "lin")[0] == 0.0f, "silence is the floor" + at);
}

// What one operator hears does not depend on what another asks for.
void testAlone() {
    const Song song = music(48000.0, 1.0, 1);
    auto alone = running(file(kWhole, kWholePublish));
    auto beside = running(file(kWhole + R"(,{"id":"big","type":"spectrum","in":"a.side","size":32768},{"id":"bl","type":"level","in":"big"})", kWholePublish + "," + pub("bl", "bl")));
    play(*alone, song);
    play(*beside, song);
    const auto first = beside->published().first(alone->published().size());
    check(std::equal(first.begin(), first.end(), alone->published().begin()), "a longer window for one operator changes nothing for another");
}

void testStartsOver() {
    const Song before = music(44100.0, 0.7, 2);
    const Song song = music(48000.0, 0.7, 3);
    const std::string text = file(kWhole + R"(,{"id":"j","type":"join","in":"l"})", kWholePublish + "," + pub("time", "j.seconds"));
    auto fresh = running(text);
    play(*fresh, song);
    auto again = running(text, k44);
    play(*again, before);
    Error error;
    check(again->configure(k48, error), "another rate: " + error.text());
    check(std::all_of(again->published().begin(), again->published().end(), [](float v) { return v == 0.0f; }), "nothing is left after configure()");
    play(*again, song);
    check(std::equal(fresh->published().begin(), fresh->published().end(), again->published().begin(), again->published().end()), "another rate starts afresh, bit for bit");
    again->reset();
    check(again->steps() == 0 && std::all_of(again->published().begin(), again->published().end(), [](float v) { return v == 0.0f; }), "nothing is left after reset()");
    play(*again, song);
    check(std::equal(fresh->published().begin(), fresh->published().end(), again->published().begin(), again->published().end()), "a reset starts afresh, bit for bit");
}

void testBadValues() {
    auto n = running(file(R"({"id":"x","type":"broken"},{"id":"g","type":"gain","in":["x","x"]},{"id":"j","type":"join","in":"x"})", pub("x", "x") + "," + pub("g", "g") + "," + pub("j", "j")));
    n->step({}, {});
    const float most = std::numeric_limits<float>::max();
    check(read(*n, "x") == std::vector<float>({0, 7, 0, most}) && read(*n, "j") == read(*n, "x"), "what is no number is passed on as 0");
    // The square of the largest float is no number either: gain's own, both its outputs.
    check(read(*n, "g") == std::vector<float>({0, 49, 0, 0}), "at each operator");
    check(n->badValues() == 4 && n->badNode() == "g", "and counted: " + std::to_string(n->badValues()));
    n->reset();
    check(n->badValues() == 4, "a seek keeps the count");
}

void testNoAllocation() {
    const Song song = music(48000.0, 1.0, 4);
    auto n = running(file(kWhole + R"(,{"id":"x","type":"broken"})", kWholePublish + "," + pub("x", "x"), fill("rms", "rms")));
    const FrameFiller filler(*n);
    GeodeSoundFrame frame{};
    const long before = allocations.load();
    play(*n, song);
    filler.fill(frame);
    n->reset();
    play(*n, song);
    const int place = n->find("bands");
    const float value = n->channel(place)[0];
    const long after = allocations.load();
    check(after == before, "no allocation while it runs: " + std::to_string(after - before));
    check(std::isfinite(value) && frame.rms > 0.0f, "and it ran");
}

// ---- beside the engine

// What SoundEngine::write takes out before anything hears the samples (kDcCornerHz): the network has to hear the same ones.
std::vector<float> withoutDc(const std::vector<float>& in, float rate) {
    const float pole = std::exp(-2.0f * std::numbers::pi_v<float> * 10.0f / rate);
    std::vector<float> out;
    float x = 0.0f;
    float y = 0.0f;
    for (const float v : in) {
        y = v - x + pole * y;
        x = v;
        out.push_back(y);
    }
    return out;
}

void testBesideEngine(const Format& format) {
    const std::string at = " at " + std::to_string(static_cast<int>(format.rate));
    // The engine's own level fields, made here: they may move over.
    const std::string levels = kAudioNode + R"(,{"id":"lin","type":"level","in":"a","scale":"linear"},{"id":"unit","type":"level","in":"a","scale":"unit"},)"
                                            R"({"id":"twelve","type":"ramp","count":12,"value":3})";
    const std::string published = pub("rms", "lin") + "," + pub("loudness", "unit") + "," + pub("notes", "twelve");
    auto n = running(file(levels, published, fill("rms", "rms") + "," + fill("loudness", "loudness") + "," + fill("level", "loudness") + "," + fill("chromaSlow", "notes")), format);
    const FrameFiller filler(*n);
    SoundEngine engine(static_cast<int>(format.rate));
    check(engine.hopSamples() == format.hop, "the engine's hop is the test's" + at);
    const Song song = music(static_cast<double>(format.rate), 4.0, 6);
    const Song heard{withoutDc(song.left, format.rate), withoutDc(song.right, format.rate)};
    std::vector<GeodeSoundFrame> old;
    std::vector<GeodeSoundFrame> filled;

    GeodeSoundFrame untouched{};
    untouched.rms = 5.0f;
    filler.fill(untouched);
    check(untouched.rms == 5.0f, "before the first step the engine's frame stands" + at);

    std::vector<float> interleaved(2 * kHop);
    for (size_t h = 0; h < song.left.size() / kHop; ++h) {
        const Samples s = samplesAt(song, h);
        for (size_t i = 0; i < kHop; ++i) {
            interleaved[2 * i] = s.left[i];
            interleaved[2 * i + 1] = s.right[i];
        }
        engine.write(interleaved.data(), kHop, 2);
        n->step({engine.newestHopSample(), engine.hopSeconds()}, samplesAt(heard, h));
        old.push_back(engine.keptHop(0)->frame);
        filled.push_back(old.back());
        filler.fill(filled.back());
    }
    const std::vector<FieldDifference> differences = frameDifferences(old, filled);
    std::printf("the network's fields beside SoundEngine's%s:\n", at.c_str());
    geode::sound::test::printDifferences(differences);
    for (const FieldDifference& d : differences) {
        const std::string name = d.name;
        if (name == "chromaSlow") {
            check(d.max > 1.0f && filled.back().chromaSlow[11] == 14.0f && filled.back().chromaSlow[0] == 3.0f, "a whole array is filled" + at);
        } else if (name == "rms" || name == "loudness" || name == "level") {
            check(d.max < 1.0e-6f, name + " is the engine's" + at + ": " + std::to_string(d.max));
        } else {
            check(d.max == 0.0f, name + " is left as the engine made it" + at);
        }
    }
}

void testDifferences() {
    std::vector<GeodeSoundFrame> a(4);
    std::vector<GeodeSoundFrame> b(4);
    b[2].rms = 0.5f;
    b[1].eq[3] = -2.0f;
    b[3].kick = std::numeric_limits<float>::quiet_NaN();
    for (const FieldDifference& d : frameDifferences(a, b)) {
        const std::string name = d.name;
        if (name == "rms") {
            check(d.max == 0.5f && d.frame == 2 && d.rms == 0.25f, "a scalar's difference");
        } else if (name == "eq") {
            check(d.max == 2.0f && d.frame == 1 && std::fabs(d.rms - 0.25f) < 1e-6f, "an array's difference");
        } else if (name == "kick") {
            check(std::isinf(d.max), "a value that is no number is as far as can be");
        } else {
            check(d.max == 0.0f && d.rms == 0.0f, name + " is equal");
        }
    }
}

// ---- a file that adds to another (docs/analysis-network.md, "Adding to the default network"; not built)

void testTwoDocuments() {
    Error error;
    std::optional<Document> base = parse(file(kWhole, kWholePublish, fill("rms", "rms")), error);
    const std::optional<Document> more = parse(file(R"({"id":"mine","type":"level","in":"b","scale":"linear"})", pub("mine", "mine.peak")), error);
    check(base && more, "both parse");
    if (!base || !more) return;
    check(compile(*more, error) == nullptr && error.node == "mine", "the second alone names a node it does not have");
    base->nodes.insert(base->nodes.end(), more->nodes.begin(), more->nodes.end());
    base->publish.insert(base->publish.end(), more->publish.begin(), more->publish.end());
    const auto program = compile(*base, error);
    check(program != nullptr && program->ops.size() == 6 && program->published.size() == 5, "put together they are one network: " + error.text());
}

// ---- hostile input

void testHostile() {
    std::mt19937 random(9);
    const auto below = [&](size_t n) { return static_cast<size_t>(random() % n); };
    const std::string good = file(kWhole + R"(,{"id":"r","type":"ramp","count":12},{"id":"g","type":"gain","in":["r","l"]},{"id":"j","type":"join","in":["g","r","u.peak"]},)"
                                      R"({"id":"e","type":"engine"},{"id":"c","type":"count","in":{"before":"k[0]"}},{"id":"k","type":"join","in":["c.times[twice]","e.flow[warm]",{"before":"r"}]})",
                                  kWholePublish + "," + pub("j", "j") + "," + pub("g", "g.sum") + "," + pub("k", "k"), fill("rms", "rms") + "," + fill("chroma", "g") + R"(,{"fields":["kick","hat"],"from":"k[0..1]"})");
    const Song song = music(48000.0, 0.05, 8);
    const std::vector<float> flow(5, 0.5f);
    const std::vector<float> mag(1025, 0.5f);
    const std::vector<Given> given{{"flow", flow}, {"mag", mag}, {"rms", std::span(flow).first(1)}};
    int loadedCount = 0;
    int ranCount = 0;
    const auto run = [&](const std::shared_ptr<const Program>& program) {
        if (!program) return;
        ++loadedCount;
        Network n(program);
        Error error;
        if (!n.configure(random() % 2 == 0 ? k48 : k44, error, given)) {
            check(!error.message.empty(), "a refusal says why");
            return;
        }
        ++ranCount;
        const FrameFiller filler(n);
        GeodeSoundFrame frame{};
        for (size_t h = 0; h < 3; ++h) n.step({}, samplesAt(song, h));
        filler.fill(frame);
        bool finite = true;
        for (const float v : n.published()) finite = finite && std::isfinite(v);
        check(finite, "what is published is finite");
    };
    const std::string pieces[] = {"\"", "{", "}", "[", "]", ",", ":", "-", "1e99", "NaN", "0", "\"r\"", "\"a.side\"", "\"j\"", "null", "true", "\\u0000", "\xff", "."};
    for (int i = 0; i < 6000; ++i) {
        std::string text = good;
        for (size_t k = 1 + below(4); k > 0; --k) {
            const size_t at = below(text.size());
            switch (below(4)) {
                case 0: text[at] = static_cast<char>(random() & 0xFF); break;
                case 1: text.erase(at, 1 + below(12)); break;
                case 2: text.insert(at, pieces[below(std::size(pieces))]); break;
                default: {
                    const std::string part = text.substr(at, 1 + below(60));
                    text.insert(below(text.size()), part);
                    break;
                }
            }
        }
        const Loaded loaded = load(text, kToys);
        check((loaded.program == nullptr) == !loaded.error.message.empty(), "it loads or says why");
        run(loaded.program);
    }
    for (int i = 0; i < 2000; ++i) {
        std::string noise(below(200), ' ');
        for (char& c : noise) c = static_cast<char>(random() & 0xFF);
        check(load(noise, kToys).program == nullptr, "noise is no network");
    }
    // Documents of known words put together at random, so that many get as far as running.
    const char* outputs[] = {"", ".mono", ".sideHop", ".magnitude", ".rms", ".peak", ".sum", ".seconds", ".values", ".flow", ".times", "."};
    const char* picks[] = {"[0]", "[0..1]", "[twice]", "[once..thrice]", "[40000]", "[2..1]", "[]"};
    for (int i = 0; i < 6000; ++i) {
        Document d;
        const size_t count = 1 + below(12);
        const auto link = [&] {
            return "n" + std::to_string(below(count + (below(20) == 0 ? 1 : 0))) + (below(3) == 0 ? outputs[below(std::size(outputs))] : "") +
                   (below(10) == 0 ? picks[below(std::size(picks))] : "");
        };
        for (size_t k = 0; k < count; ++k) {
            // Mostly one audio node, the first, and seldom the one that always asks for too much.
            size_t which = k == 0 ? 0 : 1 + below(std::size(kToys) - 1);
            if (kToys[which] == &kGreedy || below(40) == 0) which = below(std::size(kToys));
            const OperatorType& type = *kToys[which];
            Document::Node node{"n" + std::to_string(k), type.name, {}, {}};
            const size_t inputs = static_cast<size_t>(type.minInputs) + below(static_cast<size_t>(type.maxInputs - type.minInputs) + 1);
            // Mostly links to nodes before it, so that few run in a loop.
            for (size_t j = 0; j < inputs; ++j) node.in.push_back({k > 0 && below(8) != 0 ? "n" + std::to_string(below(k)) : link(), below(8) == 0});
            for (const SettingInfo& s : type.settings) {
                if (below(2) == 0) continue;
                if (s.kind == SettingKind::Choice) {
                    node.settings.push_back({s.key, std::string(wordAt(s.choices, static_cast<int>(below(3))))});
                } else if (s.kind == SettingKind::Flag) {
                    node.settings.push_back({s.key, below(2) == 0});
                } else if (s.kind == SettingKind::Power) {
                    node.settings.push_back({s.key, std::exp2(static_cast<double>(8 + below(8)))});
                } else {
                    const double lo = static_cast<double>(s.lo);
                    const double part = static_cast<double>(below(1001)) / 1000.0;
                    // Toward the low end, so that not every width is past a limit.
                    const double v = lo + (static_cast<double>(s.hi) - lo) * part * part * part * part;
                    node.settings.push_back({s.key, s.kind == SettingKind::Whole ? std::floor(v) : v});
                }
            }
            d.nodes.push_back(std::move(node));
        }
        for (size_t k = below(4); k > 0; --k) d.publish.push_back({"c" + std::to_string(k), link()});
        if (below(3) == 0) d.frame.push_back({{below(2) == 0 ? "rms" : "chroma"}, below(3) == 0 ? "c1[0]" : "c1"});
        Error error;
        const auto program = compile(d, error, kToys);
        check((program == nullptr) == !error.message.empty(), "it compiles or says why");
        run(program);
    }
    std::printf("hostile input: 14000 files and documents, %d loaded, %d ran\n", loadedCount, ranCount);
    check(ranCount > 1000, "enough of them ran to mean something");
}

// The examples of the page are files that load and run.
void testPage(const char* path) {
    std::ifstream in(path);
    std::stringstream all;
    all << in.rdbuf();
    const std::string page = all.str();
    // What the engine hands over, for the examples that ask for it.
    const std::vector<float> longMag(2049), mag(1025), flow(5);
    const std::vector<Given> given{{"longMag", longMag}, {"mag", mag}, {"flow", flow}};
    int examples = 0;
    for (size_t from = page.find("```json\n"); from != std::string::npos; from = page.find("```json\n", from + 8)) {
        const size_t to = page.find("\n```", from);
        if (to == std::string::npos) break;
        ++examples;
        const Loaded loaded = load(page.substr(from + 8, to - from - 8));
        check(loaded.program != nullptr, "the page's example loads: " + loaded.error.text());
        if (!loaded.program) continue;
        for (const Format& format : {k44, k48}) {
            Network n(loaded.program);
            Error error;
            check(n.configure(format, error, given), "the page's example runs: " + error.text());
        }
    }
    check(examples == 3, "the page has three examples");
}

// ---- cost

void printCost() {
    const Song song = music(48000.0, 5.0, 7);
    const auto cost = [&](const char* what, const std::string& nodes, const std::string& publish) {
        auto n = running(file(nodes, publish));
        play(*n, song);
        double best = 1e30;
        for (int round = 0; round < 5; ++round) {
            const auto start = std::chrono::steady_clock::now();
            const size_t hops = play(*n, song);
            const double ns = std::chrono::duration<double, std::nano>(std::chrono::steady_clock::now() - start).count();
            best = std::min(best, ns / static_cast<double>(hops));
        }
        std::printf("%-46s %7.0f ns a hop, %zu floats\n", what, best, n->memoryFloats());
    };
    const std::string audioLevel = kAudioNode + R"(,{"id":"l","type":"level","in":"a"})";
    cost("nothing published", kWhole, "");
    cost("audio, level (2048)", audioLevel, pub("l", "l"));
    cost("audio, spectrum (2048), bands, two levels", kWhole, kWholePublish);
    cost("audio, spectrum (4096), bands", kAudioNode + R"(,{"id":"s","type":"spectrum","in":"a","size":4096},{"id":"b","type":"bands","in":"s"})", pub("b", "b"));
    std::string chain = R"({"id":"g0","type":"ramp","count":12})";
    for (int i = 1; i < 100; ++i) chain += R"(,{"id":"g)" + std::to_string(i) + R"(","type":"gain","in":"g)" + std::to_string(i - 1) + R"("})";
    cost("a hundred small operators, 12 channels each", chain, pub("g", "g99"));
}

}  // namespace

int main(int argc, char** argv) {
    testTable();
    testWires();
    testBefore();
    testPicks();
    testEngine();
    testOperatorAt();
    testErrors();
    testAudio();
    testOperators(k44);
    testOperators(k48);
    testAlone();
    testStartsOver();
    testBadValues();
    testNoAllocation();
    testBesideEngine(k44);
    testBesideEngine(k48);
    testDifferences();
    testTwoDocuments();
    testHostile();
    if (argc > 1) testPage(argv[1]);
    printCost();
    if (failures > 0) {
        std::printf("%d failed\n", failures);
        return 1;
    }
    std::printf("analysis network: ok\n");
    return 0;
}
