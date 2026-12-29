// The playback DSP's peak limiter (audio/dsp/Limiter), driven through the C ABI as the player drives it
// (geode_dsp_stream_bytes, held_bytes, drain_bytes): a boost past full scale is turned down, not clipped;
// anything that fits is bit for bit what the chain without a limiter gives; and every frame comes out once and
// in its place, over any block sizes, a flush, a gapless join, a format change and an effect switched mid-stream.
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <new>
#include <set>
#include <type_traits>
#include <vector>

#include "api/geode_api.h"
#include "audio/dsp/Limiter.hpp"

namespace {
long allocations = 0;  // every operator new in this process, so the audio thread's calls can be held to none
}  // namespace

// Out of line for the reason cast_audio_test.cpp gives.
[[gnu::noinline]] void* operator new(std::size_t bytes) {
    ++allocations;
    if (void* p = std::malloc(bytes > 0 ? bytes : 1)) return p;
    throw std::bad_alloc();
}
[[gnu::noinline]] void operator delete(void* p) noexcept { std::free(p); }
[[gnu::noinline]] void operator delete(void* p, std::size_t) noexcept { std::free(p); }

namespace {

int failures = 0;

#define CHECK(cond, ...)                                    \
    do {                                                    \
        if (!(cond)) {                                      \
            std::printf("FAIL %s:%d ", __FILE__, __LINE__); \
            std::printf(__VA_ARGS__);                       \
            std::printf("\n");                              \
            ++failures;                                     \
        }                                                   \
    } while (0)

constexpr double kTau = 6.283185307179586;

template <typename T>
constexpr int kEncoding = std::is_same_v<T, float> ? GEODE_PCM_FLOAT : GEODE_PCM_S16;

template <typename T>
T sampleOf(double v) {
    if constexpr (std::is_same_v<T, float>) {
        return static_cast<float>(v);
    } else {
        return static_cast<int16_t>(std::lround(std::clamp(v, -1.0, 1.0) * 32767.0));
    }
}

geode_dsp* open(int rate, int channels) {
    geode_dsp* d = geode_dsp_create();
    geode_dsp_configure(d, rate, channels);
    geode_dsp_flush(d);
    return d;
}

void boostAll(geode_dsp* d) {
    geode_dsp_set_enabled(d, 1);
    for (int band = 0; band < GEODE_DSP_BANDS; ++band) geode_dsp_set_band(d, band, GEODE_DSP_MAX_MILLIBELS);
    geode_dsp_set_bass_boost(d, 1000);
    geode_dsp_set_loudness_mb(d, 1000);
}

// Two tones, the second detuned per channel; `level` is the peak.
template <typename T>
std::vector<T> tones(size_t frames, int channels, int rate, double level, double hz = 220.0) {
    std::vector<T> v(frames * static_cast<size_t>(channels));
    for (size_t i = 0; i < frames; ++i) {
        for (int c = 0; c < channels; ++c) {
            const double t = static_cast<double>(i) / rate;
            v[i * static_cast<size_t>(channels) + static_cast<size_t>(c)] =
                sampleOf<T>(level * (0.6 * std::sin(kTau * hz * t) + 0.4 * std::sin(kTau * (hz * 7.3 + c * 11.0) * t)));
        }
    }
    return v;
}

// The block sizes the sink might queue, in frames; 0 ends the list and starts it again.
constexpr size_t kOneBlock[] = {1u << 20, 0};
constexpr size_t kMixed[] = {1, 7, 1024, 64, 333, 4096, 2, 191, 0};

// Streams `in` in blocks and appends what is passed on to `out`.
template <typename T>
void stream(geode_dsp* d, const std::vector<T>& in, int channels, std::vector<T>& out, const size_t* sizes = kMixed) {
    const auto ch = static_cast<size_t>(channels);
    size_t k = 0;
    for (size_t at = 0; at < in.size();) {
        const size_t n = std::min(in.size() - at, sizes[k] * ch);
        k = sizes[k + 1] == 0 ? 0 : k + 1;
        std::vector<T> block(in.begin() + static_cast<std::ptrdiff_t>(at), in.begin() + static_cast<std::ptrdiff_t>(at + n));
        const int bytes = static_cast<int>(n * sizeof(T));
        const long before = allocations;
        const int kept = geode_dsp_stream_bytes(d, block.data(), n * sizeof(T), bytes, kEncoding<T>, channels);
        CHECK(allocations == before, "a streamed block allocated");
        CHECK(kept >= 0 && kept <= bytes && kept % static_cast<int>(sizeof(T) * ch) == 0, "kept %d of %d bytes", kept, bytes);
        out.insert(out.end(), block.begin(), block.begin() + kept / static_cast<int>(sizeof(T)));
        at += n;
    }
}

// The end of a stream, as the shell drains it; `room` is the bytes each call may write.
template <typename T>
void drain(geode_dsp* d, std::vector<T>& out, size_t room = 1u << 16) {
    std::vector<T> tail(room / sizeof(T));
    const int held = geode_dsp_held_bytes(d, kEncoding<T>);
    int got = 0;
    for (;;) {
        const long before = allocations;
        const int n = geode_dsp_drain_bytes(d, tail.data(), room, kEncoding<T>);
        CHECK(allocations == before, "a drain allocated");
        if (n <= 0) break;
        out.insert(out.end(), tail.begin(), tail.begin() + n / static_cast<int>(sizeof(T)));
        got += n;
    }
    CHECK(got == held, "drained %d of %d held bytes", got, held);
    CHECK(geode_dsp_held_bytes(d, kEncoding<T>) == 0, "something is held after a drain");
}

// The chain with no limiter: what playback gave before, clipped at 16 bits.
template <typename T>
std::vector<T> unlimited(geode_dsp* d, std::vector<T> v, int channels) {
    geode_dsp_process_bytes(d, v.data(), v.size() * sizeof(T), static_cast<int>(v.size() * sizeof(T)), kEncoding<T>, channels);
    return v;
}

template <typename T>
bool same(const std::vector<T>& a, const std::vector<T>& b) {
    return a.size() == b.size() && std::memcmp(a.data(), b.data(), a.size() * sizeof(T)) == 0;
}

template <typename T>
double peakOf(const std::vector<T>& v) {
    double peak = 0.0;
    for (T s : v) peak = std::max(peak, std::fabs(static_cast<double>(s)));
    return std::is_same_v<T, float> ? peak : peak / 32768.0;
}

// Everything on and up, loud music: no sample past full scale, none missing.
template <typename T>
void aBoostNeverPassesFullScale() {
    for (int rate : {8000, 44100, 48000, 96000, 192000}) {
        for (int channels : {1, 2}) {
            geode_dsp* d = open(rate, channels);
            boostAll(d);
            const auto in = tones<T>(static_cast<size_t>(rate), channels, rate, 0.95);
            std::vector<T> out;
            stream(d, in, channels, out);
            const auto lookahead = geode::audio::Limiter(rate, channels).lookaheadFrames();
            CHECK(geode_dsp_held_bytes(d, kEncoding<T>) == lookahead * channels * static_cast<int>(sizeof(T)), "%d Hz: %d bytes held", rate,
                  geode_dsp_held_bytes(d, kEncoding<T>));
            drain(d, out);
            CHECK(out.size() == in.size(), "%d Hz, %d ch: %zu samples of %zu", rate, channels, out.size(), in.size());
            CHECK(peakOf(out) <= 1.0, "%d Hz, %d ch: peak %.9f", rate, channels, peakOf(out));
            CHECK(peakOf(out) > 0.9, "%d Hz, %d ch: turned down to %.3f", rate, channels, peakOf(out));
            geode_dsp_destroy(d);
        }
    }
    // The hardest edge: single full-scale spikes and square waves, float, where nothing clips after it.
    geode_dsp* d = open(48000, 1);
    geode_dsp_set_loudness_mb(d, 1000);
    geode_dsp_flush(d);
    std::vector<T> in(48000, sampleOf<T>(0.0));
    for (size_t i = 0; i < in.size(); ++i) {
        if (i % 1013 == 0) in[i] = sampleOf<T>(i % 2 ? 1.0 : -1.0);
        if (i > 24000) in[i] = sampleOf<T>((i / 50) % 2 ? 1.0 : -1.0);
    }
    std::vector<T> out;
    stream(d, in, 1, out);
    drain(d, out);
    CHECK(out.size() == in.size() && peakOf(out) <= 1.0, "spikes and squares: peak %.9f", peakOf(out));
    geode_dsp_destroy(d);
}

constexpr int kToneRate = 48000;

// Everything in the second second of `v` that is not one of the tones, over the tones: least squares on the
// sine and cosine of each. The tones are whole hertz, so over a second they are orthogonal. What is within
// `nearHz` of a tone counts as the tone: its level moving, not crackle.
double distortion(const std::vector<float>& v, const std::vector<int>& tonesHz, int nearHz) {
    double total = 0.0;
    double wanted = 0.0;
    for (size_t i = kToneRate; i < 2 * kToneRate; ++i) total += static_cast<double>(v[i]) * static_cast<double>(v[i]);
    std::set<int> lines;
    for (int hz : tonesHz) {
        for (int line = hz - nearHz; line <= hz + nearHz; ++line) lines.insert(line);
    }
    for (int hz : lines) {
        double s = 0.0;
        double c = 0.0;
        for (size_t i = kToneRate; i < 2 * kToneRate; ++i) {
            const double p = kTau * hz * static_cast<double>(i) / kToneRate;
            s += static_cast<double>(v[i]) * std::sin(p);
            c += static_cast<double>(v[i]) * std::cos(p);
        }
        wanted += 2.0 * (s * s + c * c) / kToneRate;
    }
    return std::sqrt(std::max(0.0, total - wanted) / wanted);
}

// Steady tones 9 dB over full scale, against the clamp on the same chain output. One tone is the easy case, a
// gain that hardly moves; a bass note under a higher one makes it move. Of the beating pair, whose level any
// limiter follows (3 times a second here), only what lands away from the two notes is counted.
void distortsFarLessThanTheClamp() {
    for (const std::vector<int>& hz : std::vector<std::vector<int>>{{25}, {40}, {100}, {1000}, {5000}, {45, 1000}, {60, 77, 3000}, {440, 443}}) {
        const int nearHz = hz.size() == 2 && hz[1] - hz[0] < 10 ? 40 : 0;
        std::vector<float> in(kToneRate * 2);
        for (size_t i = 0; i < in.size(); ++i) {
            double v = 0.0;
            for (int f : hz) v += std::sin(kTau * f * static_cast<double>(i) / kToneRate);
            in[i] = static_cast<float>(0.9 * v / static_cast<double>(hz.size()));
        }
        geode_dsp* d = open(kToneRate, 1);
        geode_dsp* reference = open(kToneRate, 1);
        geode_dsp_set_loudness_mb(d, 1000);
        geode_dsp_set_loudness_mb(reference, 1000);
        std::vector<float> out;
        stream(d, in, 1, out);
        drain(d, out);
        auto clamped = unlimited(reference, in, 1);
        for (float& s : clamped) s = std::clamp(s, -1.0f, 1.0f);
        const double limiter = distortion(out, hz, nearHz);
        const double clamp = distortion(clamped, hz, nearHz);
        std::printf("  %d Hz and %zu more, 9 dB over: distortion %.4f %% limited, %.1f %% clamped\n", hz[0], hz.size() - 1,
                    limiter * 100.0, clamp * 100.0);
        CHECK(clamp > 0.1, "%d Hz: the clamp is not clipping", hz[0]);
        CHECK(limiter < clamp / 10.0, "%d Hz and %zu more: %.4f limited against %.4f clamped", hz[0], hz.size() - 1, limiter, clamp);
        geode_dsp_destroy(d);
        geode_dsp_destroy(reference);
    }
}

// Every effect on, but nothing passes full scale: the same bits as without a limiter, from the first frame.
template <typename T>
void whatFitsIsBitIdentical() {
    for (int rate : {44100, 96000}) {
        for (int channels : {1, 2}) {
            geode_dsp* d = open(rate, channels);
            geode_dsp* reference = open(rate, channels);
            for (geode_dsp* one : {d, reference}) {
                boostAll(one);
                geode_dsp_set_crossfeed(one, 1);
            }
            const auto in = tones<T>(static_cast<size_t>(rate), channels, rate, 0.01);
            const auto expected = unlimited(reference, in, channels);
            CHECK(peakOf(expected) > 0.05 && peakOf(expected) < 1.0, "the quiet case peaks at %.3f", peakOf(expected));
            std::vector<T> out;
            stream(d, in, channels, out);
            CHECK(geode_dsp_held_bytes(d, kEncoding<T>) > 0, "the limiter is not engaged");
            drain(d, out);
            CHECK(same(out, expected), "%d Hz, %d ch: quiet audio changed", rate, channels);
            geode_dsp_destroy(d);
            geode_dsp_destroy(reference);
        }
    }
}

// After a loud moment the gain comes all the way back: quiet audio is bit-identical again.
void recoversToBitIdentical() {
    constexpr int kRate = 48000;
    geode_dsp* d = open(kRate, 2);
    geode_dsp* reference = open(kRate, 2);
    for (geode_dsp* one : {d, reference}) geode_dsp_set_loudness_mb(one, 1000);
    auto in = tones<float>(kRate * 4, 2, kRate, 0.1);
    for (size_t i = 1000; i < 9000; ++i) in[i] *= 9.0f;
    std::vector<float> out;
    stream(d, in, 2, out);
    drain(d, out);
    const auto expected = unlimited(reference, in, 2);
    CHECK(out.size() == expected.size(), "%zu of %zu samples", out.size(), expected.size());
    CHECK(!same(out, expected), "the loud part was not limited");
    const size_t tail = 2 * kRate * 2;
    CHECK(std::memcmp(out.data() + out.size() - tail, expected.data() + expected.size() - tail, tail * sizeof(float)) == 0,
          "two seconds after a peak the audio is still not bit-identical");
    geode_dsp_destroy(d);
    geode_dsp_destroy(reference);
}

// Every effect off, or bit-perfect with every effect on: each block passed on whole as it came, nothing held.
void offIsUntouched() {
    for (bool bitPerfect : {false, true}) {
        geode_dsp* d = open(48000, 2);
        if (bitPerfect) {
            boostAll(d);
            geode_dsp_set_crossfeed(d, 1);
            geode_dsp_set_bit_perfect(d, 1);
        } else {
            // On but flat, and a cut from the gain: nothing here can raise a peak.
            geode_dsp_set_enabled(d, 1);
        }
        geode_dsp_flush(d);
        const auto loud = tones<float>(5000, 2, 48000, 1.7);  // a float file past full scale is the file's own
        const auto pcm = tones<int16_t>(5000, 2, 48000, 1.0);
        auto f = loud;
        auto s = pcm;
        const int fBytes = static_cast<int>(f.size() * sizeof(float));
        const int sBytes = static_cast<int>(s.size() * sizeof(int16_t));
        CHECK(geode_dsp_stream_bytes(d, f.data(), f.size() * sizeof(float), fBytes, GEODE_PCM_FLOAT, 2) == fBytes, "a float block was cut");
        CHECK(geode_dsp_stream_bytes(d, s.data(), s.size() * sizeof(int16_t), sBytes, GEODE_PCM_S16, 2) == sBytes, "a 16-bit block was cut");
        CHECK(same(f, loud) && same(s, pcm), "bit-perfect %d: a sample changed", bitPerfect);
        CHECK(geode_dsp_held_bytes(d, GEODE_PCM_FLOAT) == 0, "something is held");
        CHECK(geode_dsp_drain_bytes(d, f.data(), f.size() * sizeof(float), GEODE_PCM_FLOAT) == 0, "something came out of a drain");
        geode_dsp_destroy(d);
    }
}

template <typename T>
void blockSizesDoNotMatter() {
    const auto in = tones<T>(60000, 2, 48000, 0.7);
    std::vector<T> whole;
    std::vector<T> mixed;
    for (auto* out : {&whole, &mixed}) {
        geode_dsp* d = open(48000, 2);
        boostAll(d);
        stream(d, in, 2, *out, out == &whole ? kOneBlock : kMixed);
        drain(d, *out, out == &whole ? 1u << 16 : 24);
        geode_dsp_destroy(d);
    }
    CHECK(same(whole, mixed), "the output depends on the block sizes");
}

// A seek: what is held is dropped, and the stream after it is what a fresh DSP gives, from its first frame.
void aFlushStartsClean() {
    geode_dsp* d = open(48000, 2);
    boostAll(d);
    std::vector<float> dropped;
    stream(d, tones<float>(20000, 2, 48000, 0.9), 2, dropped);
    const long before = allocations;
    geode_dsp_flush(d);
    CHECK(allocations == before, "a flush allocated");
    CHECK(geode_dsp_held_bytes(d, GEODE_PCM_FLOAT) == 0, "held samples outlived a flush");
    geode_dsp* fresh = open(48000, 2);
    boostAll(fresh);
    geode_dsp_flush(fresh);  // the loudness gain starts at its target, as it does after the seek
    const auto in = tones<float>(20000, 2, 48000, 0.5, 330.0);
    std::vector<float> out;
    std::vector<float> expected;
    stream(d, in, 2, out);
    drain(d, out);
    stream(fresh, in, 2, expected);
    drain(fresh, expected);
    CHECK(out.size() == in.size() && same(out, expected), "audio after a seek differs from a fresh start");
    geode_dsp_destroy(d);
    geode_dsp_destroy(fresh);
}

// Two halves of one take as two tracks: end of stream, drain, flush, next. Every frame, once, in place, and the
// limiter's gain carries over the join. Loudness alone, whose own state a flush does not disturb.
void gaplessJoins() {
    constexpr int kRate = 48000;
    for (double level : {0.2, 0.9}) {
        auto take = tones<float>(kRate, 2, kRate, level);
        // Loud up to the join, then music that fits on its own: only the first track's gain can hold it down.
        for (size_t i = take.size() / 2; level > 0.3 && i < take.size(); ++i) take[i] *= 0.25f;
        const auto middle = take.begin() + static_cast<std::ptrdiff_t>(take.size() / 2);
        geode_dsp* d = open(kRate, 2);
        geode_dsp_set_loudness_mb(d, 1000);
        geode_dsp_flush(d);
        std::vector<float> out;
        stream(d, std::vector<float>(take.begin(), middle), 2, out);
        geode_dsp_end_stream(d);
        drain(d, out);
        CHECK(out.size() == take.size() / 2, "the first track is %zu of %zu samples", out.size(), take.size() / 2);
        geode_dsp_configure(d, kRate, 2);
        geode_dsp_flush(d);
        geode_dsp_flush(d);  // as Media3 does when it builds a new output for the next track
        stream(d, std::vector<float>(middle, take.end()), 2, out);
        drain(d, out);
        CHECK(out.size() == take.size(), "%zu of %zu samples", out.size(), take.size());
        const float makeup = std::pow(10.0f, 0.5f);
        if (level < 0.3) {
            bool exact = true;
            for (size_t i = 0; i < out.size(); ++i) exact = exact && out[i] == take[i] * makeup;
            CHECK(exact, "a quiet join is not sample exact");
        } else {
            // The gain on either side of the join, from samples big enough to divide by.
            const auto gainNear = [&](size_t frame) {
                size_t best = frame * 2;
                for (size_t i = frame * 2; i < frame * 2 + 200; ++i) best = std::fabs(take[i]) > std::fabs(take[best]) ? i : best;
                return static_cast<double>(out[best] / (take[best] * makeup));
            };
            const double before = gainNear(take.size() / 4 - 100);
            const double after = gainNear(take.size() / 4);
            CHECK(before < 0.6, "the loud join is not limited: gain %.3f", before);
            CHECK(std::fabs(20.0 * std::log10(after / before)) < 0.5, "the gain steps from %.3f to %.3f at the join", before, after);
        }
        geode_dsp_destroy(d);
    }
}

// The equalizer switched on and off as the music plays: nothing lost, repeated or moved either time.
void switchingAnEffectKeepsEveryFrame() {
    geode_dsp* d = open(44100, 2);
    geode_dsp* reference = open(44100, 2);
    std::vector<int16_t> out;
    std::vector<int16_t> expected;
    size_t taken = 0;
    for (int step = 0; step < 6; ++step) {
        for (geode_dsp* one : {d, reference}) {
            geode_dsp_set_band(one, 5, 900);
            geode_dsp_set_enabled(one, step % 2);
        }
        const auto in = tones<int16_t>(7001, 2, 44100, 0.2, 200.0 + 50.0 * step);
        stream(d, in, 2, out);
        const auto part = unlimited(reference, in, 2);
        expected.insert(expected.end(), part.begin(), part.end());
        taken += in.size();
        const size_t held = taken - out.size();
        CHECK(held == (step == 0 ? 0 : 176 * 2), "step %d: %zu samples held", step, held);
    }
    drain(d, out);
    CHECK(same(out, expected), "switching the equalizer moved or lost audio");
    geode_dsp_destroy(d);
    geode_dsp_destroy(reference);
}

// A stream shorter than the lookahead comes out whole.
void aVeryShortStreamComesOut() {
    for (size_t frames : {size_t{1}, size_t{50}, size_t{191}, size_t{192}, size_t{193}}) {
        geode_dsp* d = open(48000, 2);
        geode_dsp_set_loudness_mb(d, 1000);
        geode_dsp_flush(d);
        const std::vector<float> in(frames * 2, 0.9f);
        std::vector<float> out;
        stream(d, in, 2, out);
        drain(d, out);
        CHECK(out.size() == in.size() && peakOf(out) <= 1.0 && peakOf(out) > 0.99, "%zu frames: %zu samples, peak %.4f", frames,
              out.size(), peakOf(out));
        geode_dsp_destroy(d);
    }
}

// The next track in another format: the old one drains in its own, then the new one runs on its own limiter.
void aFormatChangeDrainsTheOldFormat() {
    geode_dsp* d = open(44100, 2);
    boostAll(d);
    const auto first = tones<int16_t>(10000, 2, 44100, 0.9);
    std::vector<int16_t> out;
    stream(d, first, 2, out);
    geode_dsp_configure(d, 96000, 1);
    geode_dsp_end_stream(d);
    CHECK(geode_dsp_held_bytes(d, GEODE_PCM_S16) == 176 * 4, "%d bytes held after a configure", geode_dsp_held_bytes(d, GEODE_PCM_S16));
    drain(d, out);
    CHECK(out.size() == first.size(), "the old format's tail is short");
    geode_dsp_flush(d);
    const auto second = tones<float>(10000, 1, 96000, 0.9);
    std::vector<float> next;
    stream(d, second, 1, next);
    CHECK(geode_dsp_held_bytes(d, GEODE_PCM_FLOAT) == 384 * 4, "%d bytes held at 96 kHz mono", geode_dsp_held_bytes(d, GEODE_PCM_FLOAT));
    drain(d, next);
    CHECK(next.size() == second.size() && peakOf(next) <= 1.0, "the new format: %zu samples, peak %.6f", next.size(), peakOf(next));
    geode_dsp_destroy(d);
}

// One gain for both channels: a loud left turns the right down by as much.
void theChannelsShareOneGain() {
    geode_dsp* d = open(48000, 2);
    geode_dsp_set_loudness_mb(d, 1000);
    geode_dsp_flush(d);
    std::vector<float> in(48000 * 2);
    for (size_t i = 0; i < 48000; ++i) {
        const auto left = static_cast<float>(0.9 * std::sin(kTau * 300.0 * static_cast<double>(i) / 48000.0));
        in[i * 2] = left;
        in[i * 2 + 1] = left * 0.125f;
    }
    std::vector<float> out;
    stream(d, in, 2, out);
    drain(d, out);
    double worst = 0.0;
    for (size_t i = 0; i < 48000; ++i) worst = std::max(worst, std::fabs(static_cast<double>(out[i * 2]) * 0.125 - static_cast<double>(out[i * 2 + 1])));
    CHECK(peakOf(out) <= 1.0 && worst < 1e-6, "the channels part by %.9f", worst);
    geode_dsp_destroy(d);
}

// A ReplayGain preamp past 0 dB can clip on its own, with no effect on.
void aReplayGainBoostIsLimitedToo() {
    geode_dsp* d = open(48000, 2);
    geode_dsp_set_replaygain(d, 1, 6.0f, 0);
    geode_dsp_set_stream_tags(d, "a", GEODE_TAG_TRACK_GAIN, 3.0f, 0.0f, 0.0f, 0.0f);
    geode_dsp_begin_stream(d, "a", 0, 0);
    const auto in = tones<float>(48000, 2, 48000, 0.9);
    std::vector<float> out;
    stream(d, in, 2, out);
    drain(d, out);
    CHECK(out.size() == in.size() && peakOf(out) <= 1.0 && peakOf(out) > 0.95, "%zu samples, peak %.6f", out.size(), peakOf(out));
    geode_dsp_destroy(d);
}

void nullIsSafe() {
    float v[4] = {2.0f, 2.0f, 2.0f, 2.0f};
    CHECK(geode_dsp_stream_bytes(nullptr, v, sizeof v, sizeof v, GEODE_PCM_FLOAT, 2) == static_cast<int>(sizeof v), "a null dsp cut a block");
    CHECK(geode_dsp_held_bytes(nullptr, GEODE_PCM_FLOAT) == 0 && geode_dsp_drain_bytes(nullptr, v, sizeof v, GEODE_PCM_FLOAT) == 0, "a null dsp holds");
    geode_dsp* d = geode_dsp_create();
    CHECK(geode_dsp_held_bytes(d, GEODE_PCM_FLOAT) == 0 && geode_dsp_drain_bytes(d, v, sizeof v, GEODE_PCM_FLOAT) == 0, "no chain, yet it holds");
    geode_dsp_destroy(d);
}

}  // namespace

int main() {
    aBoostNeverPassesFullScale<float>();
    aBoostNeverPassesFullScale<int16_t>();
    distortsFarLessThanTheClamp();
    whatFitsIsBitIdentical<float>();
    whatFitsIsBitIdentical<int16_t>();
    recoversToBitIdentical();
    offIsUntouched();
    blockSizesDoNotMatter<float>();
    blockSizesDoNotMatter<int16_t>();
    aFlushStartsClean();
    gaplessJoins();
    switchingAnEffectKeepsEveryFrame();
    aVeryShortStreamComesOut();
    aFormatChangeDrainsTheOldFormat();
    theChannelsShareOneGain();
    aReplayGainBoostIsLimitedToo();
    nullIsSafe();
    if (failures != 0) {
        std::printf("%d failure(s)\n", failures);
        return EXIT_FAILURE;
    }
    std::printf("dsp_limiter_test: all passed\n");
    return EXIT_SUCCESS;
}
