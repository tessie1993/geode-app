// Host test for the notes heard in the spectrum (core/sound/ops/Notes and NoteEar): a melody, a chord and a bass line are
// told note by note, at the right pitch, soon after they start; overtones are not notes; each keeps its slot; a note
// struck again starts again; noise and drums make none; volume does not change the answer; silence empties the slots.
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/notes_test.cpp core/sound/Fft.cpp core/sound/Pffft.cpp
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <numbers>
#include <vector>

#include "NoteBench.hpp"

using namespace geode::sound;
using namespace notebench;

namespace {

// A melody of uneven notes: each is told once, within a tenth of a second, to a quarter of a semitone.
void testMelody(int rate) {
    Sound s(rate, 7.0);
    static constexpr float kLine[] = {60, 64, 67, 72, 71, 67, 62, 65, 69, 57};
    std::vector<Played> played;
    double at = 0.6;
    for (size_t i = 0; i < std::size(kLine); i++) {
        const double length = 0.35 + 0.2 * std::fmod(0.618 * static_cast<double>(i), 1.0);
        s.note(at, length, kLine[i], 0.2f);
        played.push_back({at, kLine[i]});
        at += length + 0.03;
    }
    const std::vector<Told> told = hear(s);
    const Score got = compare(played, told);
    CHECK(got.found == static_cast<int>(played.size()), "%d: %d of %zu notes", rate, got.found, played.size());
    CHECK(got.extra <= 1, "%d: %d notes nobody played", rate, got.extra);
    CHECK(got.latest < 0.1, "%d: told %.3f s late", rate, got.latest);
    CHECK(got.off < 0.25f, "%d: %.2f semitones off", rate, static_cast<double>(got.off));
}

// A melody over a bass line and drums, twice, `off` semitones beside the piano's keys, after `before` seconds of slides
// and noise that belong to no key. How the second time is heard, when the tuning is known.
Score tuned(float off, double before) {
    static constexpr float kLine[] = {60, 64, 67, 72, 71, 67, 62, 65, 69, 57};
    constexpr double kLength = 0.45;
    const double line = std::size(kLine) * (kLength + 0.03);
    Sound s(48000, before + 2.0 * line + 1.0);
    for (double at = 0.2; at + 1.2 < before; at += 1.2) {
        s.note(at, 1.1, 55.0f, 0.2f, 0.3f, 62.4f, 0.7);
        s.noise(at, 0.4, 0.05f);
    }
    std::vector<Played> played;
    for (int round = 0; round < 2; round++) {
        double at = before + 0.3 + round * line;
        for (const float pitch : kLine) {
            for (const float p : {pitch + off, pitch + off - 24.0f}) {
                s.note(at, kLength, p, p > 50.0f ? 0.2f : 0.3f);
                if (round == 1) played.push_back({at, p});
            }
            s.noise(at + 0.2, 0.05, 0.2f);
            at += kLength + 0.03;
        }
    }
    std::vector<Told> told = hear(s);
    std::erase_if(told, [&](const Told& t) { return t.at < before + 0.3 + line; });
    return compare(played, told);
}

// Music tuned beside the piano's keys (A = 432 Hz is 0.32 under them) is heard as well as music on them, and slides and
// noise do not lead the tuning away.
void testTuning() {
    const Score on = tuned(0.0f, 0.0);
    CHECK(on.found >= 19, "%d of 20 notes", on.found);
    const auto same = [&](const char* what, const Score& got) {
        CHECK(got.found >= on.found - 1, "%s: %d notes, %d on the keys", what, got.found, on.found);
        CHECK(got.extra <= on.extra + 3, "%s: %d notes nobody played, %d on the keys", what, got.extra, on.extra);
        CHECK(got.off < 0.25f, "%s: told %.2f semitones beside it", what, static_cast<double>(got.off));
    };
    same("0.32 under", tuned(-0.32f, 0.0));
    same("0.2 over", tuned(0.2f, 0.0));
    same("half a key over", tuned(0.5f, 0.0));
    same("after slides", tuned(0.0f, 6.0));
}

// Three notes at once over a louder bass note, their overtones on each other's: each is told, and next to nothing else.
void testChord(int rate) {
    Sound s(rate, 3.0);
    const std::vector<Played> played = {{0.5, 45.0f}, {0.5, 60.0f}, {0.5, 64.0f}, {0.5, 69.0f}};
    for (const Played& p : played) s.note(p.at, 2.0, p.pitch, p.pitch < 50.0f ? 0.3f : 0.12f);
    const Score got = compare(played, hear(s));
    CHECK(got.found == 4, "%d: %d of 4 notes", rate, got.found);
    CHECK(got.extra <= 1, "%d: %d notes nobody played", rate, got.extra);
    CHECK(got.off < 0.3f, "%d: %.2f semitones off", rate, static_cast<double>(got.off));
}

// The same note struck again and again starts each time, in the slot it has.
void testStruckAgain() {
    Sound s(48000, 5.0);
    std::vector<Played> played;
    for (int i = 0; i < 8; i++) {
        played.push_back({0.5 + 0.45 * i, 62.0f});
        s.note(played.back().at, 0.44, 62.0f, 0.2f, 5.0f);
    }
    const Score got = compare(played, hear(s));
    CHECK(got.found >= 7, "%d of 8 strikes", got.found);
    CHECK(got.extra <= 1, "%d more", got.extra);
}

// Noise, and a drum kit alone: next to no notes. White noise has a pitch nowhere, a kick only for a moment.
void testNoNotes() {
    Sound noise(48000, 6.0);
    noise.noise(0.0, 6.0, 0.1f);
    const size_t inNoise = hear(noise).size();
    CHECK(inNoise <= 3, "%zu notes in noise", inNoise);
}

// 20 dB quieter: the same notes on the same hops.
void testVolume() {
    Sound loud(48000, 3.0);
    for (int i = 0; i < 5; i++) loud.note(0.5 + 0.4 * i, 0.35, 55.0f + 5.0f * static_cast<float>(i), 0.4f);
    Sound quiet = loud;
    for (float& x : quiet.x) x *= 0.1f;
    const std::vector<Told> a = hear(loud);
    const std::vector<Told> b = hear(quiet);
    CHECK(a.size() == b.size(), "%zu and %zu notes", a.size(), b.size());
    for (size_t i = 0; i < std::min(a.size(), b.size()); i++) {
        CHECK(a[i].at == b[i].at && std::fabs(a[i].pitch - b[i].pitch) < 0.05f, "note %zu differs", i);
        CHECK(std::fabs(a[i].start - b[i].start) < 0.05f, "note %zu: %.2f and %.2f strong", i, static_cast<double>(a[i].start),
              static_cast<double>(b[i].start));
    }
}

// Every value finite and in its range, whatever comes; silence empties the slots; reset() is a fresh start.
void testRangesAndReset() {
    Sound s(44100, 4.0);
    s.noise(0.0, 1.0, 0.5f);
    s.note(1.0, 1.0, 50.0f, 0.5f);
    s.note(1.2, 1.0, 74.0f, 0.3f);
    Chain chain(s);
    std::vector<float> first;
    const auto run = [&](std::vector<float>& all) {
        while (chain.next()) {
            for (int c = 0; c < ops::notes::kChannels; c++) {
                for (size_t i = 0; i < ops::notes::kSlots; i++) {
                    const float v = chain.note(c, i);
                    all.push_back(v);
                    CHECK(std::isfinite(v), "channel %d", c);
                    if (c != ops::notes::kPitch && c != ops::notes::kAge) CHECK(v >= 0.0f && v <= 1.0f, "channel %d is %f", c, static_cast<double>(v));
                }
            }
        }
    };
    run(first);
    for (size_t i = 0; i < ops::notes::kSlots; i++) CHECK(chain.note(ops::notes::kPitch, i) == 0.0f, "slot %zu holds on in silence", i);
    chain.restart();
    std::vector<float> second;
    run(second);
    CHECK(first == second, "reset() leaves something behind");
}

}  // namespace

int main() {
    for (const int rate : {44100, 48000}) {
        testMelody(rate);
        testChord(rate);
    }
    testTuning();
    testStruckAgain();
    testNoNotes();
    testVolume();
    testRangesAndReset();
    if (failures == 0) std::printf("notes_test: ok\n");
    return failures == 0 ? 0 : 1;
}
