// Host test of what a sound graph hears beyond the frame (core/sound/SoundDetail, Detailer, DetailRing, docs/sound-nodes.md):
// known tones, clicks over a chord, panned tones, silence and broken samples through the real engine into `band` nodes and
// the drums and notes sources; the split against medians taken the plain way; every frame bit-identical with it and
// without; asked for in the middle of a song, dropped, asked again, over a seek and a rate change, on the analysis's own
// thread (the ThreadSanitizer build is the point there); no allocation a hop. Prints what a hop costs.
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <functional>
#include <limits>
#include <memory>
#include <new>
#include <numbers>
#include <random>
#include <string>
#include <thread>
#include <vector>

#include "audio/ingest/PcmRing.hpp"
#include "sound/Detailer.hpp"
#include "sound/SoundEngine.hpp"
#include "sound/hop/SharedAnalysis.hpp"
#include "sound/interp/FrameBlend.hpp"
#include "viz/nodes/GraphPlayer.hpp"
#include "viz/nodes/HopFeed.hpp"
#include "viz/nodes/NodeGraph.hpp"

namespace {
std::atomic<long> allocations{0};
}  // namespace

// Counted, so a hop can be shown to make none; out of line for the reason cast_audio_test.cpp gives.
[[gnu::noinline]] void* operator new(std::size_t n) {
    allocations.fetch_add(1, std::memory_order_relaxed);
    if (void* p = std::malloc(n != 0 ? n : 1)) return p;
    throw std::bad_alloc();
}
[[gnu::noinline]] void operator delete(void* p) noexcept { std::free(p); }
[[gnu::noinline]] void operator delete(void* p, std::size_t) noexcept { std::free(p); }

namespace {

using namespace geode::sound;
using namespace geode::viz::nodes;
using geode::audio::ingest::PcmRing;
using geode::sound::interp::FrameReader;
using geode::sound::interp::Hits;
using geode::viz::SceneParams;

constexpr int kRate = 48000;
constexpr float kTau = 2.0f * std::numbers::pi_v<float>;
constexpr uint32_t kAll = kDetailPoints | kDetailSplit | kDetailPan;

int failures = 0;

void check(bool ok, const std::string& what) {
    if (ok) return;
    std::printf("FAIL %s\n", what.c_str());
    ++failures;
}

void near(float got, float want, float within, const std::string& what) {
    if (std::fabs(got - want) <= within) return;
    std::printf("FAIL %s: %.4f, not %.4f\n", what.c_str(), static_cast<double>(got), static_cast<double>(want));
    ++failures;
}

// Left and right of a sound, by its time in seconds.
using Sound = std::function<std::pair<float, float>(float)>;

std::vector<float> pcm(float seconds, const Sound& sound, int rate = kRate) {
    std::vector<float> out(2 * static_cast<size_t>(seconds * static_cast<float>(rate)));
    for (size_t i = 0; i < out.size() / 2; ++i) std::tie(out[2 * i], out[2 * i + 1]) = sound(static_cast<float>(i) / static_cast<float>(rate));
    return out;
}

float tone(float hz, float t) { return std::sin(kTau * std::fmod(hz * t, 1.0f)); }
Sound mono(const std::function<float(float)>& f) {
    return [f](float t) { return std::pair(f(t), f(t)); };
}

std::shared_ptr<const Program> graphOf(const std::vector<std::string>& nodes) {
    std::string text = "{\"format\":\"geode-sound-nodes\",\"version\":1,\"nodes\":[";
    for (size_t i = 0; i < nodes.size(); ++i) {
        const std::string id = "n" + std::to_string(i);
        text += (i > 0 ? "," : "") + ("{\"id\":\"" + id + "\"," + nodes[i] + "},{\"id\":\"o" + std::to_string(i) + "\",\"type\":\"out\",\"in\":\"" + id + "\",\"target\":\"t\"}");
    }
    const Loaded loaded = load(text + "]}");
    check(loaded.program != nullptr, "graph loads: " + loaded.error.text());
    if (!loaded.program) std::exit(1);
    return loaded.program;
}

std::string band(int low, int high, const std::string& rest = "") {
    return "\"type\":\"band\",\"low\":" + std::to_string(low) + ",\"high\":" + std::to_string(high) + rest;
}
const std::string kRms = ",\"detect\":\"rms\"";
const std::string kPanned = ",\"detect\":\"pan\"";
const std::string kAbsolute = ",\"level\":\"absolute\"";

// A graph's outs hop by hop, the way an export hears: the ring, the analysis pumped, the reader, the feed.
std::vector<std::vector<float>> play(const std::shared_ptr<const Program>& program, const std::vector<float>& sound, int rate = kRate, int fps = 60) {
    auto ring = std::make_shared<PcmRing>(1 << 17, 2, 4096);
    auto shared = std::make_shared<SharedAnalysis>(ring, false);
    const SharedAnalysis::Asking asking(shared, program->needs);
    FrameReader reader;
    reader.heardThrough(shared->thread(), 0);
    GraphPlayer player;
    player.set(program);
    const SceneParams look;
    HopFeed feed(player, look, asking.ring());
    std::vector<std::vector<float>> out;
    const int64_t frames = static_cast<int64_t>(sound.size() / 2);
    int64_t written = 0;
    for (int64_t frame = 1; frame * rate / fps <= frames; ++frame) {
        while (written < frame * rate / fps) {
            const int n = static_cast<int>(std::min<int64_t>(frame * rate / fps - written, 2048));
            ring->writeFloat(sound.data() + 2 * written, n, 2, rate);
            written += n;
        }
        const long before = allocations.load();
        shared->thread().pump(1.0f / static_cast<float>(fps));
        GeodeSoundFrame heard{};
        Emotion::State feel{};
        Hits hits;
        reader.read(shared->thread(), ring->headFrames(), heard, feel, hits, &feed);
        player.at(ring->headFrames());
        // The first pumps build the engine.
        if (frame > 10 && allocations.load() != before) check(false, "a hop and its graph allocate nothing");
        std::vector<float> values;
        for (size_t i = 0; i < program->outs.size(); ++i) values.push_back(player.out(static_cast<int>(i)));
        out.push_back(std::move(values));
    }
    return out;
}

// The mean of out `i` over the last half.
float settled(const std::vector<std::vector<float>>& run, size_t i) {
    float sum = 0.0f;
    const size_t from = run.size() / 2;
    for (size_t k = from; k < run.size(); ++k) sum += run[k][i];
    return sum / static_cast<float>(run.size() - from);
}

void testBassNotes() {
    for (const int rate : {44100, 48000, 96000}) {
        const std::string at = " at " + std::to_string(rate);
        const auto graph = graphOf({band(40, 60, kRms), band(60, 90, kRms), band(40, 60, kAbsolute + kRms), band(60, 90, kAbsolute + kRms), band(40, 60), band(60, 90)});
        const auto low = play(graph, pcm(2.0f, mono([](float t) { return 0.3f * tone(45.0f, t); }), rate), rate);
        const auto high = play(graph, pcm(2.0f, mono([](float t) { return 0.3f * tone(75.0f, t); }), rate), rate);
        for (const size_t i : {size_t{0}, size_t{4}}) {
            check(settled(low, i) > 2.0f * settled(low, i + 1), "45 Hz is louder in 40-60 than in 60-90, relative" + at);
            check(settled(high, i + 1) > 2.0f * settled(high, i), "75 Hz is louder in 60-90 than in 40-60, relative" + at);
        }
        check(settled(low, 2) > settled(low, 3) + 0.15f, "45 Hz, absolute" + at);
        check(settled(high, 3) > settled(high, 2) + 0.15f, "75 Hz, absolute" + at);
    }
}

void testAbsolute() {
    // 0 dB is a full-scale sine, and 60 dB under it is 0: the same in the bass, over the join of the two FFTs and up high.
    const auto graph = graphOf({band(20, 20000, kAbsolute + kRms)});
    for (const float hz : {60.0f, 200.0f, 370.0f, 384.0f, 400.0f, 1000.0f, 9000.0f}) {
        for (const float db : {-6.0f, -20.0f, -40.0f}) {
            const float size = std::pow(10.0f, db / 20.0f);
            near(settled(play(graph, pcm(1.5f, mono([&](float t) { return size * tone(hz, t); }))), 0), 1.0f + db / 60.0f, 0.02f,
                 std::to_string(static_cast<int>(hz)) + " Hz at " + std::to_string(static_cast<int>(db)) + " dB");
        }
    }
    // The treble keeps its level whatever the bass does; the relative one gives way to it.
    const auto treble = graphOf({band(2000, 5000, kAbsolute), band(2000, 5000)});
    const auto alone = play(treble, pcm(2.0f, mono([](float t) { return 0.02f * tone(3000.0f, t); })));
    const auto under = play(treble, pcm(2.0f, mono([](float t) { return 0.02f * tone(3000.0f, t) + 0.9f * tone(200.0f, t) + 0.05f * tone(12000.0f, t); })));
    near(settled(under, 0), settled(alone, 0), 0.005f, "an absolute band does not hear the others");
    check(settled(under, 1) < 0.5f * settled(alone, 1), "a relative one does");
}

// A held chord with a click of noise twice a second.
float click(float t) {
    static const std::vector<float> noise = [] {
        std::mt19937 rng(4);
        std::vector<float> v(1024);
        for (float& x : v) x = static_cast<float>(rng() % 2001) / 1000.0f - 1.0f;
        return v;
    }();
    const float since = std::fmod(t, 0.5f);
    return since > 0.02f ? 0.0f : 0.8f * std::exp(-since * 200.0f) * noise[static_cast<size_t>(since * static_cast<float>(kRate)) % noise.size()];
}
float chord(float t) { return 0.12f * (tone(220.0f, t) + tone(277.2f, t) + tone(329.6f, t) + tone(440.0f, t) + tone(1108.7f, t)); }

void testSplit() {
    const auto graph = graphOf({"\"type\":\"source\",\"source\":\"drums\"", "\"type\":\"source\",\"source\":\"notes\"",
                                band(600, 3000, kAbsolute + kRms + ",\"part\":\"drums\""), band(600, 3000, kAbsolute + kRms + ",\"part\":\"notes\""),
                                band(600, 3000, ",\"part\":\"drums\"")});
    const auto held = play(graph, pcm(4.0f, mono(chord)));
    check(settled(held, 0) < 0.2f && settled(held, 1) > 0.9f, "a held chord is notes");
    check(settled(held, 3) > settled(held, 2) + 0.2f, "in a band too");
    const auto clicks = play(graph, pcm(4.0f, mono(click)));
    const auto both = play(graph, pcm(4.0f, mono([](float t) { return chord(t) + click(t); })));
    // The most just after a click and just before the next, over the last two seconds.
    const auto most = [](const std::vector<std::vector<float>>& run, size_t out, float from, float to) {
        float top = 0.0f;
        for (size_t k = run.size() / 2; k < run.size(); ++k) {
            const float since = std::fmod(static_cast<float>(k + 1) / 60.0f, 0.5f);
            if (since >= from && since < to) top = std::max(top, run[k][out]);
        }
        return top;
    };
    check(most(clicks, 0, 0.0f, 0.1f) > 0.9f && most(clicks, 0, 0.3f, 0.45f) < 0.05f, "clicks alone are drums");
    check(most(clicks, 1, 0.0f, 0.1f) < 0.35f, "and hardly notes");
    check(most(both, 0, 0.0f, 0.1f) > 2.5f * most(both, 0, 0.3f, 0.45f), "clicks over a chord stand out as drums");
    check(most(both, 2, 0.0f, 0.1f) > most(both, 2, 0.3f, 0.45f) + 0.15f, "a band's drum part hears the clicks over the chord");
    check(most(both, 4, 0.0f, 0.1f) > 1.5f * most(both, 4, 0.3f, 0.45f), "relative too");
    float low = 1.0f;
    for (size_t k = both.size() / 2; k < both.size(); ++k) low = std::min(low, both[k][3]);
    check(low > settled(held, 3) - 0.1f, "and its notes part holds the chord through them");
}

void testPan() {
    const auto graph = graphOf({band(150, 300, kPanned), band(2000, 5000, kPanned), band(500, 900, kPanned), band(9000, 11000, kPanned), band(20, 20000, kPanned), band(40, 90, kPanned)});
    const auto run = play(graph, pcm(1.5f, [](float t) {
                              const float mid = 0.2f * tone(700.0f, t);
                              const float bass = 0.2f * tone(60.0f, t);
                              return std::pair(0.3f * tone(220.0f, t) + mid + 0.8f * bass, 0.3f * tone(3000.0f, t) + mid + 0.6f * bass);
                          }));
    near(settled(run, 0), -1.0f, 0.02f, "a tone on the left");
    near(settled(run, 1), 1.0f, 0.02f, "one on the right");
    near(settled(run, 2), 0.0f, 0.02f, "one in the middle");
    near(settled(run, 5), -0.28f, 0.03f, "one a little left, as the frame's stereoPan has it");
    check(std::fabs(settled(run, 4)) < 0.2f, "left and right balance over everything");
    for (const auto& values : play(graph, pcm(1.0f, mono(chord)))) {
        for (const float v : values) check(v == 0.0f, "mono has no side");
    }
}

void testSilenceAndRubbish() {
    std::vector<std::string> nodes{"\"type\":\"source\",\"source\":\"drums\"", "\"type\":\"source\",\"source\":\"notes\""};
    for (const char* detect : {"peak", "rms", "pan"}) {
        for (const char* level : {"relative", "absolute"}) {
            for (const char* part : {"all", "drums", "notes"}) {
                if (nodes.size() < 16) nodes.push_back(band(30, 15000, std::string(",\"detect\":\"") + detect + "\",\"level\":\"" + level + "\",\"part\":\"" + part + "\""));
            }
        }
    }
    const auto graph = graphOf(nodes);
    for (const auto& values : play(graph, pcm(1.0f, mono([](float) { return 0.0f; })))) {
        for (const float v : values) check(v == 0.0f, "silence is 0 everywhere");
    }
    std::mt19937 rng(9);
    const float odd[] = {std::nanf(""), std::numeric_limits<float>::infinity(), -1.0e30f, 1.0e-40f, 4.0f, 0.0f, 0.5f};
    const auto rubbish = pcm(3.0f, [&](float t) {
        const auto one = [&] { return std::fmod(t, 0.7f) < 0.35f ? odd[rng() % std::size(odd)] : 0.0f; };
        const float left = one();
        return std::pair(left, one());
    });
    for (const auto& values : play(graph, rubbish)) {
        for (const float v : values) check(std::isfinite(v) && std::fabs(v) <= 1.0f, "broken samples still give -1 to 1");
    }
    // Slow tracks and the settings' ends: every point stays inside the spectrum.
    for (const int rate : {8000, 11025, 22050, 32000, 64000, 88200, 192000}) {
        for (const auto& values : play(graph, pcm(0.5f, mono([](float t) { return chord(t) + click(t); }), rate), rate)) {
            for (const float v : values) check(std::isfinite(v) && std::fabs(v) <= 1.0f, "numbers at " + std::to_string(rate));
        }
    }
    for (const AnalysisSettings settings : {AnalysisSettings{256, 4}, AnalysisSettings{16384, 32}}) {
        SoundEngine engine(kRate, settings);
        Detailer detailer(settings, 0);
        engine.setDetail(&detailer, kAll);
        const auto sound = pcm(2.0f, [](float t) { return std::pair(chord(t), click(t)); });
        engine.write(sound.data(), static_cast<int>(sound.size() / 2), 2);
        check(detailer.last().has == kAll && std::isfinite(detailer.last().notes) && detailer.last().notes > 0.0f, "another FFT size");
    }
}

// The split's own arithmetic: random spectra against medians taken by sorting.
void testMedians() {
    constexpr int kBins = 1025;
    Detailer detailer({}, 0);
    detailer.need(kDetailPoints | kDetailSplit, true);
    std::mt19937 rng(2);
    std::vector<std::vector<float>> past(Detailer::kSplitHops, std::vector<float>(kBins, 0.0f));
    std::vector<float> zeros(4096, 0.0f);
    float apart = 0.0f;
    const auto median = [](std::vector<float> v) {
        std::sort(v.begin(), v.end());
        return v[v.size() / 2];
    };
    const int narrow = static_cast<int>(std::ceil(250.0f / 23.4375f));
    float peak = 0.0f;
    for (int hop = 0; hop < 25; ++hop) {
        std::vector<float> mag(kBins);
        for (float& m : mag) m = rng() % 5 == 0 ? 0.0f : static_cast<float>(rng() % 1000) / 1000.0f;
        past[static_cast<size_t>(hop % Detailer::kSplitHops)] = mag;
        detailer.hop({mag.data(), mag.data(), zeros.data(), zeros.data(), zeros.data(), zeros.data(), zeros.data(), 1.0f, false});
        double drums = 0.0;
        double all = 0.0;
        for (int k = 2; k <= 683; ++k) {
            std::vector<float> times;
            for (const auto& row : past) times.push_back(row[static_cast<size_t>(k)]);
            const int reach = (k < narrow ? Detailer::kSplitBinsLow : Detailer::kSplitBins) / 2;
            std::vector<float> around;
            for (int j = k - reach; j <= k + reach; ++j) around.push_back(mag[static_cast<size_t>(std::abs(j))]);
            const double h = static_cast<double>(median(times));
            const double p = static_cast<double>(median(around));
            const double power = static_cast<double>(mag[static_cast<size_t>(k)]) * mag[static_cast<size_t>(k)] * k;
            drums += power * p * p / (p * p + h * h + 1e-12);
            all += power;
        }
        peak = std::max(static_cast<float>(std::sqrt(all)), peak * std::exp(-512.0f / 48000.0f * 0.69314718f / 2.0f));
        apart = std::max(apart, std::fabs(detailer.last().drums - static_cast<float>(std::sqrt(drums)) / peak));
    }
    check(apart < 1.0e-3f, "the split is medians over nine hops and 31 bins (9 in the bass), " + std::to_string(apart) + " apart");
}

const std::vector<float>& song() {
    static const std::vector<float> v = pcm(4.0f, [](float t) {
        const float at = std::fmod(t, 0.7f) < 0.35f ? 1.0f : 0.6f;
        return std::pair(at * chord(t) + click(t), chord(t) + 0.3f * click(t + 0.1f) + 0.2f * tone(55.0f, t));
    });
    return v;
}

// With the detail and without, every hop's frame and feeling are the same bits.
void testNothingElseChanges() {
    SoundEngine plain(kRate);
    SoundEngine asked(kRate);
    Detailer detailer({}, 0);
    bool same = true;
    for (size_t i = 0; i + 1024 <= song().size(); i += 1024) {
        if (i == 1024 * 60) asked.setDetail(&detailer, kDetailPoints);
        if (i == 1024 * 100) asked.setDetail(&detailer, kAll);
        if (i == 1024 * 250) asked.setDetail(nullptr, 0);
        plain.write(song().data() + i, 512, 2);
        asked.write(song().data() + i, 512, 2);
        same = same && std::memcmp(&plain.keptHop(0)->frame, &asked.keptHop(0)->frame, sizeof(GeodeSoundFrame)) == 0 &&
               plain.emotion().epoch == asked.emotion().epoch;
    }
    check(same, "every frame is bit-identical with the detail and without");
}

bool sameDetail(const SoundDetail& a, const SoundDetail& b) { return std::memcmp(&a, &b, sizeof a) == 0; }

// Asked for in the middle of a song: the split waits for its nine hops, and soon says what it would have said from the start.
void testMidSong() {
    SoundEngine always(kRate);
    SoundEngine late(kRate);
    Detailer a({}, 0);
    Detailer b({}, 0);
    always.setDetail(&a, kAll);
    constexpr int kFrom = 100;
    for (int hop = 0; hop * 1024 + 1024 <= static_cast<int>(song().size()); ++hop) {
        if (hop == kFrom) late.setDetail(&b, kAll);
        always.write(song().data() + hop * 1024, 512, 2);
        late.write(song().data() + hop * 1024, 512, 2);
        if (hop < kFrom) continue;
        const bool waited = hop >= kFrom + Detailer::kSplitHops - 1;
        check(b.last().has == (waited ? kAll : (kAll & ~static_cast<uint32_t>(kDetailSplit))), "the split waits for nine hops, hop " + std::to_string(hop - kFrom));
        check(a.last().power == b.last().power && a.last().level == b.last().level && a.last().pan == b.last().pan, "the points are right at once");
        if (waited) check(a.last().drum == b.last().drum, "and the split once it has them");
        if (hop > kFrom + 60) near(b.last().drums, a.last().drums, 1.0e-4f, "its loudness from the next loud hop on");
    }
    // A seek: nothing of what was heard stays.
    always.reset();
    SoundEngine fresh(kRate);
    Detailer c({}, 0);
    fresh.setDetail(&c, kAll);
    bool same = true;
    for (size_t i = 0; i + 1024 <= song().size() / 2; i += 1024) {
        always.write(song().data() + i, 512, 2);
        fresh.write(song().data() + i, 512, 2);
        same = same && sameDetail(a.last(), c.last());
    }
    check(same, "after a reset every hop is a new engine's");
}

void testFrameRates() {
    const auto graph = graphOf({"\"type\":\"source\",\"source\":\"drums\"", band(40, 90, kRms), band(100, 5000, kAbsolute + ",\"part\":\"notes\""), band(100, 9000, kPanned)});
    const auto r30 = play(graph, song(), kRate, 30);
    const auto r120 = play(graph, song(), kRate, 120);
    bool same = true;
    for (size_t k = 0; k < r30.size(); ++k) same = same && r30[k] == r120[4 * k + 3];
    check(same, "30 and 120 fps equal bit for bit at the same sample");
}

void testAsking() {
    auto ring = std::make_shared<PcmRing>(1 << 17, 2, 4096);
    auto shared = std::make_shared<SharedAnalysis>(ring, false);
    const auto hear = [&](int hops, int rate = kRate) {
        for (int i = 0; i < hops; ++i) {
            ring->writeFloat(song().data() + 1024 * (i % 300), 512, 2, rate);
            shared->thread().pump(0.0f);
        }
    };
    const auto newest = [&](const DetailRing* from, SoundDetail& out) {
        AnalysisThread::Heard h;
        return shared->thread().hopAt(shared->thread().newestPosition(), h) && from->read(h.index, out);
    };
    SoundDetail got;
    hear(50);
    check(SharedAnalysis::Asking(shared, 0).ring() == nullptr, "nothing needed, nothing made");
    {
        SharedAnalysis::Asking bands(shared, kDetailPoints);
        check(bands.ring() != nullptr && !newest(bands.ring(), got), "the hops from before were not asked for");
        hear(1);
        check(newest(bands.ring(), got) && got.has == kDetailPoints, "the next one is");
        {
            SharedAnalysis::Asking more(shared, kAll);
            check(more.ring() == bands.ring(), "two surfaces share one");
            hear(12);
            check(newest(bands.ring(), got) && got.has == kAll, "and hear what either needs");
        }
        hear(1);
        check(newest(bands.ring(), got) && got.has == kDetailPoints, "the split stops when its asker goes");
        hear(300, 44100);
        check(newest(bands.ring(), got) && got.has == kDetailPoints && std::fabs(got.fineHz - 44100.0f / 4096.0f) < 1.0e-3f, "a new rate builds a new engine, which goes on");
        // Several hops to a write, each under its own index.
        const int64_t from = shared->thread().newestPosition();
        for (int i = 0; i < 40; i += 8) {
            ring->writeFloat(song().data() + i * 1024, 8 * 512, 2, 44100);
            shared->thread().pump(0.0f);
        }
        int with = 0;
        const int hops = shared->thread().hopsBetween(from, shared->thread().newestPosition(), [&](const AnalysisThread::Heard& h) { with += bands.ring()->read(h.index, got) ? 1 : 0; });
        check(hops == 40 && with == 40, "every hop of a long write has its own");
        SharedAnalysis::Asking moved = std::move(bands);
        hear(1);
        check(newest(moved.ring(), got), "an asking can be moved");
    }
    const std::shared_ptr<const DetailRing> last = shared->thread().askDetail(kDetailPoints);
    std::weak_ptr<const DetailRing> kept = last;
    shared->thread().dropDetail(kDetailPoints);
    hear(1);
    check(last.use_count() == 1, "with no asker left the analysis lets go of it");
    hear(1);
    check(!newest(last.get(), got), "and works nothing more out");
}

// Askers come and go while the analysis runs on its thread and a graph is fed; and a graph set in the middle of a song
// waits for its first whole hop.
void testThreads() {
    auto ring = std::make_shared<PcmRing>(1 << 17, 2, 4096);
    auto shared = std::make_shared<SharedAnalysis>(ring, false);
    SharedAnalysis::Listening listening(shared);
    const auto graph = graphOf({"\"type\":\"source\",\"source\":\"drums\"", band(40, 90), band(100, 5000, kPanned)});
    std::atomic<bool> done{false};
    std::thread writer([&] {
        for (int i = 0; i < 3000; ++i) {
            ring->writeFloat(song().data() + 1024 * (i % 300), 512, 2, kRate);
            std::this_thread::sleep_for(std::chrono::microseconds(150));
        }
        done.store(true);
    });
    std::thread other([&] {
        for (uint32_t i = 0; !done.load(); ++i) {
            SharedAnalysis::Asking asking(shared, 1u + i % 7u);
            SoundDetail got;
            for (uint64_t k = 0; k < 40; ++k) asking.ring()->read(k + 40 * i, got);
            std::this_thread::sleep_for(std::chrono::microseconds(700));
        }
    });
    FrameReader reader;
    const SceneParams look;
    int started = 0;
    bool numbers = true;
    while (!done.load()) {
        GraphPlayer player;
        player.set(graph);
        SharedAnalysis::Asking asking(shared, graph->needs);
        for (int frame = 0; frame < 60 && !done.load(); ++frame) {
            HopFeed feed(player, look, asking.ring());
            GeodeSoundFrame heard{};
            Emotion::State feel{};
            Hits hits;
            // A speaker some hops behind the analysis.
            const int64_t at = std::max<int64_t>(ring->headFrames() - 6000, 0);
            reader.read(shared->thread(), at, heard, feel, hits, &feed);
            player.at(at);
            for (int i = 0; i < 3; ++i) numbers = numbers && std::isfinite(player.out(i)) && std::fabs(player.out(i)) <= 1.0f;
            std::this_thread::sleep_for(std::chrono::microseconds(500));
        }
        started += player.started() ? 1 : 0;
    }
    writer.join();
    other.join();
    check(started > 0, "a graph set in the middle of a song starts");
    check(numbers, "and never reads a torn value");
}

void testHeldBack() {
    // One the analysis was not asked for in time: the look stands until the first hop with everything.
    const auto graph = graphOf({"\"type\":\"source\",\"source\":\"notes\""});
    check(graph->needs == (kDetailPoints | kDetailSplit), "a graph says what it needs");
    check(graphOf({"\"type\":\"source\",\"source\":\"kick\""})->needs == 0, "and that it needs nothing");
    auto ring = std::make_shared<PcmRing>(1 << 17, 2, 4096);
    auto shared = std::make_shared<SharedAnalysis>(ring, false);
    FrameReader reader;
    GraphPlayer player;
    const SceneParams look;
    SharedAnalysis::Asking asking;
    int first = -1;
    for (int hop = 0; hop < 60; ++hop) {
        ring->writeFloat(song().data() + 1024 * hop, 512, 2, kRate);
        if (hop == 30) {
            player.set(graph);
            asking = SharedAnalysis::Asking(shared, graph->needs);
        }
        shared->thread().pump(0.0f);
        HopFeed feed(player, look, asking.ring());
        GeodeSoundFrame heard{};
        Emotion::State feel{};
        Hits hits;
        reader.read(shared->thread(), ring->headFrames(), heard, feel, hits, player.loaded() ? &feed : nullptr);
        player.at(ring->headFrames());
        if (first < 0 && player.started()) {
            first = hop;
            check(player.out(0) > 0.3f, "its first value is a heard one");
        }
    }
    check(first == 30 + Detailer::kSplitHops - 1, "it starts on the ninth hop after it was set, not " + std::to_string(first - 30));
}

void testFile() {
    Error error;
    const auto refused = [&](const std::string& node, const std::string& why) {
        const Loaded loaded = load("{\"format\":\"geode-sound-nodes\",\"version\":1,\"nodes\":[{\"id\":\"q\"," + node + "}]}");
        check(!loaded.program && loaded.error.message.find(why) != std::string::npos, "refused for " + why + ": " + loaded.error.text());
    };
    refused("\"type\":\"source\",\"source\":\"drums\",\"index\":1", "takes no index");
    refused(band(20, 200, ",\"level\":\"loud\""), "level must be one of: relative, absolute");
    refused(band(20, 200, ",\"part\":\"voice\""), "part must be one of: all, drums, notes");
    refused(band(20, 200, ",\"detect\":\"width\""), "detect must be one of: peak, rms, pan");
}

// How long after a tone starts its band reads half its level, and what a hop costs.
void printDelayAndCost() {
    const auto after = [](float hz, int low, int high) {
        const auto run = play(graphOf({band(low, high, kRms)}), pcm(1.0f, mono([hz](float t) { return t < 0.5f ? 0.02f * tone(2.5f * hz, t) : 0.4f * tone(hz, t); })), kRate, 1200);
        for (size_t k = 0; k < run.size(); ++k) {
            if (static_cast<float>(k + 1) / 1200.0f > 0.5f && run[k][0] > 0.5f * run.back()[0]) return 1000.0f * (static_cast<float>(k + 1) / 1200.0f - 0.5f);
        }
        return 0.0f;
    };
    std::printf("half way up after: 60 Hz %.0f ms, 1 kHz %.0f ms (the hop the graph shows late is in it)\n", static_cast<double>(after(60.0f, 40, 90)),
                static_cast<double>(after(1000.0f, 800, 1250)));
    const auto cost = [](uint32_t needs) {
        double best = 1.0e9;
        for (int run = 0; run < 5; ++run) {
            SoundEngine engine(kRate);
            Detailer detailer({}, 235);
            if (needs != 0) engine.setDetail(&detailer, needs);
            const auto start = std::chrono::steady_clock::now();
            engine.write(song().data(), static_cast<int>(song().size() / 2), 2);
            best = std::min(best, std::chrono::duration<double, std::micro>(std::chrono::steady_clock::now() - start).count() / static_cast<double>(engine.hopsRun()));
        }
        return best;
    };
    const double none = cost(0);
    const double points = cost(kDetailPoints);
    std::printf("cost a hop: engine %.1f us; + points %.1f, + split %.1f, + pan %.1f\n", none, points - none, cost(kDetailPoints | kDetailSplit) - points,
                cost(kDetailPoints | kDetailPan) - points);
    std::printf("size: SoundDetail %zu bytes, only while a graph asks\n", sizeof(SoundDetail));
}

}  // namespace

int main() {
    testBassNotes();
    testAbsolute();
    testSplit();
    testPan();
    testSilenceAndRubbish();
    testMedians();
    testNothingElseChanges();
    testMidSong();
    testFrameRates();
    testAsking();
    testThreads();
    testHeldBack();
    testFile();
    printDelayAndCost();
    if (failures == 0) std::printf("sound detail ok\n");
    return failures == 0 ? 0 : 1;
}
