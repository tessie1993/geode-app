// The playback DSP keeps one chain per input format, and once kept every one for the life of the session: a
// queue of files at many sample rates grew it without limit. What must hold with the cache bounded: never more
// than kMaxChains, the live chain is never the one dropped (the old format's tail still drains through it
// until flush), a format seen again after its chain was dropped plays with the current settings, and a setter
// after an eviction reaches no freed chain (the asan build of this test).
#include <cstdio>
#include <vector>

#include "audio/dsp/DspProcessor.hpp"

using geode::audio::DspProcessor;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

std::vector<float> block(size_t floats) {
    std::vector<float> v(floats);
    for (size_t i = 0; i < floats; ++i) v[i] = 0.25f + 0.001f * static_cast<float>(i % 97);
    return v;
}

void tune(DspProcessor& p) {
    p.setEnabled(true);
    p.setBand(2, 600);
    p.setBassBoost(400);
}

void manyFormatsStayBounded() {
    DspProcessor p;
    tune(p);
    for (int i = 0; i < 2000; ++i) {
        check(p.configure(8000 + i, 1 + i % 2), "an odd rate still configures");
        p.flush();
        if (p.chainCount() > DspProcessor::kMaxChains) {
            check(false, "more chains than the bound");
            break;
        }
    }
    check(p.chainCount() == DspProcessor::kMaxChains, "the cache fills to its bound and stays there");
    check(p.liveSampleRate() == 8000 + 1999 && p.liveChannels() == 2, "the last format configured is live");
    // A setter after evictions walks only chains that are still there.
    p.setBand(3, -300);
    p.setCrossfeed(true);
}

// Many configures with no flush between (a playlist skipped through): the live chain stays, and still runs the tail.
void liveChainSurvivesEviction() {
    DspProcessor p;
    DspProcessor reference;
    tune(p);
    tune(reference);
    p.configure(48000, 1);
    p.flush();
    reference.configure(48000, 1);
    reference.flush();

    for (int i = 0; i < 200; ++i) p.configure(11025 + i, 2);
    check(p.chainCount() <= DspProcessor::kMaxChains, "unflushed configures stay bounded");
    check(p.liveSampleRate() == 48000 && p.liveChannels() == 1, "the draining format is still live");

    auto tail = block(512);
    auto tailRef = tail;
    p.process(tail.data(), tail.size(), tail.size(), 1);
    reference.process(tailRef.data(), tailRef.size(), tailRef.size(), 1);
    check(tail == tailRef, "the tail runs through its own chain after the cache turned over");

    p.flush();
    check(p.liveSampleRate() == 11025 + 199 && p.liveChannels() == 2, "flush makes the last staged format live");
}

// A format whose chain was dropped is built again with the settings of now, not of when it was first seen.
void evictedFormatReturnsWithCurrentSettings() {
    DspProcessor p;
    tune(p);
    p.configure(44100, 2);
    p.flush();
    for (int i = 0; i < 64; ++i) {
        p.configure(32000 + i, 2);
        p.flush();
    }
    p.setBand(1, -900);
    p.configure(44100, 2);
    p.flush();

    DspProcessor reference;
    tune(reference);
    reference.setBand(1, -900);
    reference.configure(44100, 2);
    reference.flush();

    auto out = block(1024);
    auto outRef = out;
    p.process(out.data(), out.size(), out.size() / 2, 2);
    reference.process(outRef.data(), outRef.size(), outRef.size() / 2, 2);
    check(out == outRef, "a rebuilt chain plays as a fresh one with the current settings");
    check(out != block(1024), "and it does process");
}

// A format in use again moves to the back of the line: the formats a session alternates between keep their chains.
void recentFormatsAreKept() {
    DspProcessor p;
    p.configure(44100, 2);
    p.flush();
    for (int i = 0; i < 40; ++i) {
        p.configure(44100, 2);
        p.flush();
        p.configure(48000, 2);
        p.flush();
    }
    check(p.chainCount() == 2, "two alternating formats are two chains");
}

}  // namespace

int main() {
    manyFormatsStayBounded();
    liveChainSurvivesEviction();
    evictedFormatReturnsWithCurrentSettings();
    recentFormatsAreKept();
    if (failures) {
        std::printf("%d failure(s)\n", failures);
        return 1;
    }
    std::printf("dsp_chain_cache_test: ok\n");
    return 0;
}
