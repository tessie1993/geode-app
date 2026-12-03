// Host test of the play's song count (Emotion::State::song, sound/hop/AnalysisThread): the start overs since the play
// began, published in every hop, so every reader of one analysis (the phone's surface, Cast's fallback, a surface
// attached again) agrees which song this is, where each reader's own epoch (FrameReader) counts what it saw. A new play
// counts from 0, the join it names as it begins (a boundary a sink's lead later) included.
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <numbers>
#include <vector>

#include "audio/ingest/PcmRing.hpp"
#include "sound/Emotion.hpp"
#include "sound/hop/AnalysisThread.hpp"
#include "sound/interp/FrameBlend.hpp"
#include "sound/interp/Hits.hpp"

using geode::audio::ingest::PcmRing;
using geode::sound::AnalysisThread;
using geode::sound::Emotion;
using geode::sound::interp::FrameReader;
using geode::sound::interp::Hits;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL %s\n", what);
        ++failures;
    }
}

constexpr int kRate = 48000;
constexpr int kRingFrames = 1 << 16;
constexpr int kRunway = 1 << 13;

// A beat and a chord, so the engine hears music; `t0` carries the waveform on across calls.
std::vector<float> music(double seconds, double t0) {
    const int frames = static_cast<int>(seconds * kRate);
    std::vector<float> pcm(static_cast<size_t>(frames) * 2);
    for (int i = 0; i < frames; ++i) {
        const double t = t0 + static_cast<double>(i) / kRate;
        const double beat = std::fmod(t, 0.6);
        const double s = 0.2 * std::sin(2.0 * std::numbers::pi * 220.0 * t) + 0.7 * std::exp(-beat * 20.0) * std::sin(2.0 * std::numbers::pi * 60.0 * beat);
        pcm[static_cast<size_t>(i) * 2] = pcm[static_cast<size_t>(i) * 2 + 1] = static_cast<float>(s);
    }
    return pcm;
}

struct Reader {
    FrameReader reader;
    GeodeSoundFrame frame{};
    Emotion::State feeling{};
    Hits hits;
};

struct Rig {
    PcmRing ring{kRingFrames, 2, kRunway};
    AnalysisThread analysis{ring, false};
    double t = 0.0;
    std::vector<Reader*> readers;

    // `seconds` of music in 1/60 s frames, each reader reading at the head after each.
    void play(double seconds) {
        const int frames = static_cast<int>(seconds * 60.0);
        for (int n = 0; n < frames; ++n) {
            const std::vector<float> pcm = music(1.0 / 60.0, t);
            t += 1.0 / 60.0;
            ring.writeFloat(pcm.data(), static_cast<int>(pcm.size() / 2), 2, kRate);
            analysis.pump(1.0f / 60.0f);
            for (Reader* r : readers) r->reader.read(analysis, ring.headFrames(), r->frame, r->feeling, r->hits);
        }
    }
};

void testEveryReaderAgrees() {
    Rig rig;
    Reader early;
    rig.readers.push_back(&early);
    rig.play(2.0);
    check(early.feeling.song == 0, "the first song of the play is 0");
    // Two seeks the shell names: each starts the music over, the play's next song.
    rig.analysis.reset();
    rig.play(1.5);
    rig.analysis.reset();
    rig.play(1.5);
    check(early.feeling.song == 2, "two start overs later it is the play's third song");

    // A surface attached now (Cast's fallback, a surface made again) reads the same song from its first frame.
    Reader late;
    late.reader.restart();
    rig.readers.push_back(&late);
    rig.play(0.5);
    check(late.feeling.song == early.feeling.song, "a reader attached late reads the song the early one reads");
    check(late.feeling.epoch != early.feeling.epoch, "though each counts its own epochs (the test can tell)");

    // A new play counts from 0, the join it names a sink's lead later included.
    rig.analysis.resetEmotion();
    rig.play(0.5);
    rig.analysis.trackBoundary();
    rig.play(1.5);
    check(early.feeling.song == 0 && late.feeling.song == 0, "a new play's first song is 0, its join with it");
    rig.play(3.0);
    rig.analysis.trackBoundary();
    rig.play(1.0);
    check(early.feeling.song == 1 && late.feeling.song == 1, "the next boundary is the play's next song");
}

}  // namespace

int main() {
    testEveryReaderAgrees();
    if (failures) {
        std::printf("song_count_test: %d failed\n", failures);
        return 1;
    }
    std::printf("song_count_test: all passed\n");
    return 0;
}
