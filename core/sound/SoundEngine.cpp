#include "sound/SoundEngine.hpp"

#include <algorithm>
#include <bit>
#include <cmath>
#include <cstddef>
#include <limits>
#include <numbers>

#include "sound/Tuning.hpp"

namespace geode::sound {

namespace {

constexpr float kWarmSeconds = 50.0f / 30.0f;
constexpr float kRewarmAfter = 2.0f;  // silence this long re-arms the warm-up (a new track)
// Nothing written for longer than this is a stall. Well over a decoder's block cadence (about 100 ms), so
// a block a frame or two late is not one.
constexpr float kStarved = 0.25f;
// The DC blocker's corner: under every band, over the drift of a mic or a capture's offset.
constexpr float kDcCornerHz = 10.0f;
// The automatic input gain (setAutoGain), for the mic and another app's audio. An unprocessed mic reads 94 dB SPL as
// about -36 dBFS (Android CDD 5.11), so music at room level sits at or under the -55 LUFS gate. The gain lifts what
// it hears toward the target, never cuts, and never lifts the room to the gate:
//  - Two floors, both measured on the input before the gain, K-weighted, a hop (about 10 ms) at a time:
//     - The room: the quietest recent hop. It follows a quieter hop at once and rises while nothing but it is heard
//       (fast once the input has held steady: a fan, a hum), never while music is. Digital silence measures none.
//     - The floor music is heard over: the source's prior (kAutoGainPrior*, the room a phone's mic of that preset
//       hears in a lived-in room), lowered at once by a quieter hop, rising back toward the prior while no music is
//       heard, and past it only once the input has been a steady, flat noise for 2 s (a spectrum with no note in it:
//       a fan, the air conditioning, a capture's hiss). So the music's own quietest hops (a held bass, a pad, a
//       reverb tail: a mic started mid-song) never become the floor, and a tonal pad or hum never raises it.
//  - A sound is heard when the momentary loudness is 10 dB over the floor, with attacks in it (its 40 ms stretches
//    spread more than 3 dB over the momentary window: a held chord's beating averages out) for 0.75 s more than without,
//    so the one step of a fan starting is not heard, nor a pad or a hum, however loud.
//  - Only music earns more than a modest gain. Talk, a TV, claps and knocks are heard as music is; what they lack is a
//    beat. So a heard sound is lifted at most kAutoGainUnlockedMaxDb (and never past the idle cap below) until the beat
//    tracker has been sure of its lock (Rhythm's own lock line) at one tempo for kAutoGainBeatSeconds of it, with no
//    stretch at the room's level longer than a beat and a quarter: a speaker's phrases, and the syllable "beat" the
//    tracker may find in them, pause longer than that, a sparse song's hits do not. The tracker hears a heard sound
//    even behind the closed gate (for kAutoGainListenSeconds after it), so a quiet song locks at the modest gain; what
//    it hears there fires no beat until the gate opens on it. Once the music has earned it, the gain seeks fast while
//    the music reads more than 10 dB under the target, then rises slowly, so a quiet passage stays quieter than the
//    chorus; it never rises while the momentary loudness reads over the target, falls at 6 dB/s, and at once whenever
//    the last 100 ms would read more than 8 LU over the target (a loud onset after a quiet stretch), within the very
//    hop the onset lands in. The floor times the gain stays kAutoGainMusicUnderDb under the target. Once the lock is
//    unsure (under Rhythm's unlock line, without its 2 s of grace) the gain falls back to the modest cap at
//    kAutoGainUnlockFallDbPerSecond.
//  - The room is never lifted to the gate. A hop at the room's level (within 6 dB of the floor, or of the room once
//    the room is 10 dB under the music) reaches the gate no louder than the room under the idle cap, 6 dB under the
//    gate's -60 LUFS close: so the gap after a song closes the gate as fast as it would without the gain. Once such
//    hops have run on for kAutoGainGapSeconds and a beat and a quarter of the music's beat, or the input has held steady
//    as long as that (1.5 s before a beat is known) as a flat noise or at the room's own level (a hum the song played
//    over; a held chord over the room is still the song), nothing is heard, and the gain falls to that cap and the
//    modest one: the room with nothing playing stays shut however long it plays, and a voice in the gap after a song
//    is not heard through the song's gain. The music must earn its gain again, and two seconds after a lifted song
//    stopped with no music since, the next sound is a new song (the silence re-warm), a voice in the gap or not.
constexpr double kAutoGainTargetLufs = -20.0;
constexpr double kAutoGainMaxDb = 40.0;
constexpr double kAutoGainCeilingLufs = LufsMeter::kGateCloseLufs - 6.0;
// The priors. An Unprocessed mic reads a room of about 47 dB SPL (K-weighted; a quiet living room is 35-45) at
// -80 LUFS: 94 dB SPL at -36 dBFS, both channels (CDD 5.11). VoiceRecognition reads it 17.6 dB hotter (CDD 5.4.2:
// 90 dB SPL at RMS 2500 of 16-bit, -22.4 dBFS, so 94 dB SPL at -18.4 dBFS). Another app's audio has no room:
// its only floor is its own quietest moments and a codec's noise, 16-bit dither reading about -98 LUFS.
constexpr double kAutoGainPriorMicLufs = -80.0;
constexpr double kAutoGainPriorVoiceLufs = kAutoGainPriorMicLufs + 17.0;
constexpr double kAutoGainPriorCaptureLufs = -90.0;
constexpr double kAutoGainMusicUnderDb = 16.0;
constexpr double kAutoGainSignalDb = 10.0;
constexpr double kAutoGainQuietDb = 6.0;
constexpr double kAutoGainRoomUnderDb = 10.0;
constexpr double kAutoGainSteadyDb = 3.0;
constexpr float kAutoGainSpreadSeconds = 0.04f;
constexpr double kAutoGainFlatDb = -10.0;
constexpr float kAutoGainAttacksSeconds = 0.75f;
constexpr float kAutoGainSteadySeconds = 1.5f;
constexpr float kAutoGainNoiseSeconds = 2.0f;
constexpr float kAutoGainGapSeconds = 0.4f;
constexpr double kAutoGainGapBeats = 1.25;
constexpr double kAutoGainUnlockedMaxDb = 6.0;
constexpr float kAutoGainBeatSeconds = 3.0f;
// ... at one tempo: a song's beat holds its period, a voice's syllables drift (no tempo is preferred: only its change).
constexpr float kAutoGainBeatDrift = 0.01f;
// The tracker hears on this long after a heard sound, so a sparse beat is heard whole, not only where each hit is.
constexpr float kAutoGainListenSeconds = 2.0f;
constexpr float kAutoGainLockOn = 0.35f;   // Rhythm's own lock line (Rhythm.cpp: kLockOn) ...
constexpr float kAutoGainLockOff = 0.2f;   // ... and its unlock line (kLockOff), without its 2 s of grace
constexpr double kAutoGainUnlockFallDbPerSecond = 30.0;
constexpr double kAutoGainSilentLufs = -100.0;
constexpr double kAutoGainFloorRiseDbPerSecond = 3.0;
constexpr double kAutoGainFloorSteadyDbPerSecond = 12.0;
constexpr double kAutoGainNearDb = 10.0;
constexpr double kAutoGainSeekDbPerSecond = 20.0;
constexpr double kAutoGainRiseDbPerSecond = 0.5;
constexpr double kAutoGainFallDbPerSecond = 6.0;
constexpr double kAutoGainOverDb = 8.0;
constexpr float kAutoGainOnsetSeconds = 0.1f;
// And within the hop that carries the onset, before the next can be told: once the hop, gained, would read louder
// than this (gained music at the target reads its loudest hops some 4 dB under it), the gain drops at once to where
// it reads kAutoGainOverDb over the target, so the rest of the onset (a snare's 50 ms) does not fill the window first.
constexpr double kAutoGainHopCeilingLufs = kAutoGainTargetLufs + kAutoGainOverDb + 6.0;
// A request to turn the gain on or off holds this long before it applies, so a caller whose answer flips from frame
// to frame (two surfaces that disagree about the source) never starts it over.
constexpr float kAutoGainSettleSeconds = 0.5f;
constexpr float kTiltTop = 22050.0f;
constexpr int kWaveSlack = 32;
// The one-hop triggers, held from the hop that fired them to the next step() as the strongest since the
// last one: a frame spans one hop or several, and an event must reach it whichever hop it fell in.
constexpr float GeodeSoundFrame::* kTriggerFields[] = {
    &GeodeSoundFrame::kick,       &GeodeSoundFrame::snare,          &GeodeSoundFrame::hat,
    &GeodeSoundFrame::kick2,      &GeodeSoundFrame::kick4,          &GeodeSoundFrame::kick8,
    &GeodeSoundFrame::kick16,     &GeodeSoundFrame::snare2,         &GeodeSoundFrame::snare4,
    &GeodeSoundFrame::hardCut,    &GeodeSoundFrame::onset,          &GeodeSoundFrame::silence,
    &GeodeSoundFrame::returned,   &GeodeSoundFrame::surge,          &GeodeSoundFrame::noteChange,
    &GeodeSoundFrame::legato,     &GeodeSoundFrame::reattack,       &GeodeSoundFrame::beat,
    &GeodeSoundFrame::downbeat,   &GeodeSoundFrame::phrase,         &GeodeSoundFrame::harmonicChange,
    &GeodeSoundFrame::sectionChange, &GeodeSoundFrame::drop,           &GeodeSoundFrame::transient,
};
static_assert(sizeof(kTriggerFields) / sizeof(kTriggerFields[0]) == SoundEngine::kTriggers, "every trigger, once");

void hann(std::vector<float>& w) {
    const double n = static_cast<double>(w.size());
    for (size_t i = 0; i < w.size(); i++) {
        w[i] = static_cast<float>(0.5 - 0.5 * std::cos(2.0 * std::numbers::pi * static_cast<double>(i) / n));
    }
}

}  // namespace

int SoundEngine::fftSizeFor(int sampleRateHz) {
    int n = 256;
    while (static_cast<float>(n) < 0.040f * static_cast<float>(sampleRateHz)) n *= 2;
    return n;
}

int SoundEngine::analysisRateFor(int sampleRateHz) {
    int rate = std::max(8000, sampleRateHz);
    for (int i = 0; i < 3 && rate >= 88200; i++) rate /= 2;
    return rate;
}

GeodeSoundTuning SoundEngine::defaultTuning() { return tuning::defaults(); }

void SoundEngine::setTuning(const GeodeSoundTuning& t) {
    tuning_ = tuning::clamp(t);
    trimGain_ = std::pow(10.0f, tuning_.inputTrimDb / 20.0f);
    tuningWire_ = std::bit_cast<std::array<float, ops::kTuningWidth>>(tuning_);  // the wire form is the fields in order
}

SoundEngine::SoundEngine(int sampleRateHz, AnalysisSettings settings)
    : inputRateHz_(std::max(8000, sampleRateHz)),
      halvings_(static_cast<int>(std::lround(std::log2(static_cast<double>(inputRateHz_) / analysisRateFor(inputRateHz_))))),
      sampleRateHz_(analysisRateFor(inputRateHz_)),
      settings_(settings.checked()),
      n_(settings_.fftSize),
      tuning_(defaultTuning()),
      hann_(static_cast<size_t>(n_)),
      tilt_(static_cast<size_t>(n_ / 2 + 1)),
      pitchHann_(static_cast<size_t>(2 * n_)),
      fft_(n_),
      pitchFft_(2 * n_),
      ringL_(static_cast<size_t>(4 * n_)),
      ringR_(static_cast<size_t>(4 * n_)),
      mono_(static_cast<size_t>(n_)),
      left_(static_cast<size_t>(n_)),
      right_(static_cast<size_t>(n_)),
      windowed_(static_cast<size_t>(n_)),
      mag_(static_cast<size_t>(n_ / 2 + 1)),
      tilted_(static_cast<size_t>(n_ / 2 + 1)),
      pitchMono_(static_cast<size_t>(2 * n_)),
      pitchMag_(static_cast<size_t>(n_ + 1)),
      waveRaw_(GEODE_SOUND_WAVEFORM_POINTS + kWaveSlack),
      wavePrev_(GEODE_SOUND_WAVEFORM_POINTS),
      network_({static_cast<float>(sampleRateHz_), settings_.hopSamples()},
               {.flow = flow_, .tuning = tuningWire_, .slices = slices_, .punch = punch_, .punchAge = punchAge_, .power = power_,
                .attack = attack_, .meter = meterNow_, .rms = {&rms_, 1}, .left = left_, .right = right_, .mag = mag_,
                .tilted = tilted_, .longMag = pitchMag_}) {
    hann(hann_);
    hann(pitchHann_);
    // The tilt, -0.02·ln(1 - f/22.05 kHz): about +6 dB per octave, so the treble is not buried
    // under the bass's raw energy. Pinned to Hz rather than to bins so it means the same at every rate.
    const float binHz = static_cast<float>(sampleRateHz_) / static_cast<float>(n_);
    for (size_t k = 0; k < tilt_.size(); k++) {
        const float f = std::min(static_cast<float>(k) * binHz, kTiltTop * 511.0f / 512.0f);
        tilt_[k] = -0.02f * std::log(1.0f - f / kTiltTop);
    }
    // The filter bank: low/middle/high on the same edges as bass/mid/treble, then the drum bands.
    static constexpr std::array<std::array<float, 2>, kSlices> kSliceHz = {{
        {0, 250}, {250, 4000}, {4000, 0}, {40, 120}, {150, 300}, {2500, 6000}, {7000, 16000}, {0, 0}}};
    // Punch is read for the drum bands (ops::DrumHits, ops::Drums) and the whole mix (ops::Melody's level jump) only.
    static constexpr std::array<bool, kSlices> kSlicePunch = {false, false, false, true, true, true, true, true};
    for (int i = 0; i < kSlices; i++) bank_[i].set(kSliceHz[i][0], kSliceHz[i][1], sampleRateHz_, kSlicePunch[i]);
    musical_ = ops::bins({static_cast<float>(sampleRateHz_), n_, 0.0f}, 100, 10000);
    dcR_ = std::exp(-2.0f * std::numbers::pi_v<float> * kDcCornerHz / static_cast<float>(sampleRateHz_));
    waveBlock_ = std::max(1, n_ / 512);  // 160 × block always fits the window: ~13 ms at every rate
    // Only the middle of the drawn wave counts when aligning, so the centre is what holds still.
    // The hop is a sample count; every detector gets its duration and counts its own durations in it.
    hopDt_ = static_cast<float>(hopSamples()) / static_cast<float>(sampleRateHz_);
    meter_.configure(sampleRateHz_, hopSamples());
    inputMeter_.configure(sampleRateHz_, hopSamples());
    transient_.configure(sampleRateHz_, hopDt_);
    autoGainSettleHops_ = std::max(1, static_cast<int>(std::lround(kAutoGainSettleSeconds / hopDt_)));
    autoOnsetHops_ = std::max(1, static_cast<int>(std::lround(kAutoGainOnsetSeconds / hopDt_)));
    autoHopCeiling_ = LufsMeter::meanSquare(kAutoGainHopCeilingLufs);
    autoHopOver_ = LufsMeter::meanSquare(kAutoGainTargetLufs + kAutoGainOverDb);
    autoListenHops_ = std::max(1, static_cast<int>(std::lround(kAutoGainListenSeconds / hopDt_)));
    forgetAutoGainRoom();
    waveSrc_.assign(static_cast<size_t>((GEODE_SOUND_WAVEFORM_POINTS + kWaveSlack) * waveBlock_), 0.0f);
    waveWeight_.resize(GEODE_SOUND_WAVEFORM_POINTS);
    const float c = GEODE_SOUND_WAVEFORM_POINTS;
    for (int i = 0; i < GEODE_SOUND_WAVEFORM_POINTS; i++) {
        const float tri = i < GEODE_SOUND_WAVEFORM_POINTS / 2 ? 2.0f * i / c : 2.0f * (c - 1.0f - i) / c;
        waveWeight_[i] = clamp01(5.0f * tri - 3.2f);
    }
    historyHops_ = std::max(1, static_cast<int>(std::ceil(kHistorySeconds / hopDt_)));
    history_.resize(static_cast<size_t>(historyHops_));
    setTuning(tuning_);
    reset();
}

void SoundEngine::write(const float* interleaved, int frames, int channels) {
    if (interleaved == nullptr || frames <= 0 || channels <= 0) return;
    // Audio again: the window reads the ring, not the silence step() fed while the writer was away.
    starved_ = false;
    silenceCarry_ = 0.0;
    fresh_ = true;
    // A non-finite or absurd sample reads as silence or full scale: one poisoned buffer would latch NaN
    // into the filter bank and the running means for the rest of the session.
    // The input trim comes after it, and after the automatic gain (feed()): it is the analysis's gain (a mic or
    // another app's audio of unknown level), never the recording's, and feeds the loudness and every detector alike.
    const auto clean = [](float x) { return std::isfinite(x) ? std::clamp(x, -4.0f, 4.0f) : 0.0f; };
    // Then the DC blocker, one pole per channel (y = x - x1 + R * y1): an offset would read as sub-bass and
    // as level, and hold `silence` and `presence` off under a source that plays nothing.
    const auto block = [this](int c, float x) {
        float y = x - dcX_[c] + dcR_ * dcY_[c];
        if (std::fabs(y) < 1e-20f) y = 0.0f;
        dcX_[c] = x;
        dcY_[c] = y;
        return y;
    };
    for (int i = 0; i < frames; i++) {
        inputWritten_++;  // first, so a hop this sample completes is kept at it
        float l = clean(interleaved[static_cast<size_t>(i) * channels]);
        float r = channels > 1 ? clean(interleaved[static_cast<size_t>(i) * channels + 1]) : l;
        bool ready = true;
        for (int h = 0; h < halvings_ && ready; h++) {
            ready = decimate_[h][0].push(l, l);
            decimate_[h][1].push(r, r);
        }
        if (!ready) continue;
        l = block(0, l);
        r = block(1, r);
        feed(l, r);
    }
}

namespace {

double priorLufs(player::GainSource source) {
    switch (source) {
        case player::GainSource::kMicVoice: return kAutoGainPriorVoiceLufs;
        case player::GainSource::kCapture: return kAutoGainPriorCaptureLufs;
        default: return kAutoGainPriorMicLufs;
    }
}

}  // namespace

void SoundEngine::setAutoGain(GainSource source) {
    // The same answer again (a caller that asks every pass) leaves the count; a new one starts it over.
    if (source != autoGainWant_) {
        autoGainWant_ = source;
        autoGainPending_ = 0;
    }
    // Nothing heard yet (a new engine, a reset): the source is what it is from its first sample.
    if (inputWritten_ == 0 && source != autoGainSource_) switchAutoGain();
}

// What the gain has measured of the room and the music, forgotten: the source's prior again.
void SoundEngine::forgetAutoGainRoom() {
    inputMeter_.reset();
    autoGainDb_ = 0.0;
    autoPriorLufs_ = priorLufs(autoGainSource_);
    autoFloorLufs_ = autoPriorLufs_;
    autoRoomKnown_ = false;
    autoRoomLufs_ = 0.0;
    autoPresent_ = false;
    autoSteadyHops_ = 0;
    autoAttackHops_ = 0;
    autoFlatHops_ = 0;
    autoQuietHops_ = 0;
    autoMusic_ = false;
    autoBeatHops_ = 0;
    autoLevelLufs_ = 0.0;
    autoSinceHeard_ = 1 << 30;
    autoRoomRun_ = 0;
    autoSinceSong_ = -1;
    autoRewarm_ = false;
    autoBeatPeriod_ = 0.0f;
    autoLockHeard_ = false;
    autoGateMs_ = 0.0;
}

void SoundEngine::switchAutoGain() {
    autoGainSource_ = autoGainWant_;
    autoGainOn_ = autoGainSource_ != GainSource::kNone;
    autoGainPending_ = 0;
    forgetAutoGainRoom();
    // From the gain applied now back to 0 dB over the next hop (off), or on from 0 dB (on).
    autoGainTo_ = 1.0f;
    autoGainSlope_ = (autoGainTo_ - autoGain_) / static_cast<float>(hopSamples());
}

void SoundEngine::resetAutoGain() {
    forgetAutoGainRoom();
    heardGainDb_ = 0.0f;
    autoGain_ = 1.0f;
    autoGainTo_ = 1.0f;
    autoGainSlope_ = 0.0f;
    if (autoGainWant_ != autoGainSource_) switchAutoGain();
    autoGainPending_ = 0;
}

// How flat the newest spectrum is, pink-weighted (each bin's power times its frequency, so a fan's 1/f rumble reads
// as flat as white noise does): about -3 dB for any noise, far under for a note, a chord or a mix. Only while the
// gain is on; it reads the same before and after the gain.
void SoundEngine::measureFlatness() {
    double logSum = 0.0;
    double linSum = 0.0;
    int count = 0;
    const int from = std::max(musical_.from, 1);
    for (int k = from; k < musical_.to; k++) {
        const double p = static_cast<double>(mag_[k]) * mag_[k] * k;
        if (!(p > 1e-24)) continue;
        logSum += std::log(p);
        linSum += p;
        count++;
    }
    // A spectrum with bins of nothing in it (digital silence) is no noise.
    const bool flat = count > 0 && count == musical_.to - from &&
                      10.0 * std::log10(std::exp(logSum / count) / (linSum / count)) >= kAutoGainFlatDb;
    autoFlatHops_ = flat ? autoFlatHops_ + 1 : 0;
}

// Once a hop, after the input meter closed it and before the gate's meter does: the gain the next hop ramps to, and
// the most this hop may read at the gate. A stall holds it, as it holds the song.
void SoundEngine::stepAutoGain() {
    const double dt = hopDt_;
    const double hop = inputMeter_.hopLufs();
    const double m = inputMeter_.momentaryLufs();
    const double s = inputMeter_.shortTermLufs();
    const auto hops = [&](float seconds) { return std::max(1, static_cast<int>(std::lround(seconds / hopDt_))); };
    // Steady: every window on end for kAutoGainSteadySeconds. Attacks: kAutoGainAttacksSeconds more windows with
    // attacks than without, so a beat slower than the window (some windows between two kicks hold steady) counts,
    // and the one step of a fan starting does not.
    const int attacksNeeded = hops(kAutoGainAttacksSeconds);
    if (inputMeter_.momentarySpreadDb(hops(kAutoGainSpreadSeconds)) < kAutoGainSteadyDb) {
        autoSteadyHops_++;
        autoAttackHops_ = std::max(0, autoAttackHops_ - 1);
    } else {
        autoSteadyHops_ = 0;
        autoAttackHops_ = std::min(2 * attacksNeeded, autoAttackHops_ + 1);
    }
    const bool steady = autoSteadyHops_ >= hops(kAutoGainSteadySeconds);
    const bool attacks = autoAttackHops_ >= attacksNeeded;
    // Once the beat is known, a beat and a quarter with no attack in it says the beat stopped.
    const Rhythm::Clock clock = rhythm().clock();
    const double beatSeconds = autoMusic_ && clock.period > 0.0f ? static_cast<double>(clock.period) * hopDt_ : 0.0;
    const int beatHops = static_cast<int>(std::lround(kAutoGainGapBeats * beatSeconds / hopDt_));
    const int stillHops = autoMusic_ ? std::max(hops(kAutoGainGapSeconds), beatHops) : hops(kAutoGainSteadySeconds);
    // A steady noise: steady and flat, for stillHops to end the sound, kAutoGainNoiseSeconds to raise the floor. A held
    // pad is steady but not flat: music, if music was heard before it, and never a reason to lift.
    const bool noise = autoSteadyHops_ >= hops(kAutoGainNoiseSeconds) && autoFlatHops_ >= hops(kAutoGainNoiseSeconds);
    if (hop > kAutoGainSilentLufs) {
        // The room: the quietest hop, rising only while no music is heard over it.
        if (!autoRoomKnown_) {
            autoRoomLufs_ = hop;
            autoRoomKnown_ = true;
        } else {
            const double rise = autoPresent_ ? 0.0
                                : steady       ? kAutoGainFloorSteadyDbPerSecond
                                               : kAutoGainFloorRiseDbPerSecond;
            autoRoomLufs_ = std::min(autoRoomLufs_ + rise * dt, hop);
        }
        // The floor: the prior, lowered by a quieter hop at once; back up to the prior while no music is heard, past
        // it only on a steady noise.
        if (noise) {
            autoFloorLufs_ = std::min(autoFloorLufs_ + kAutoGainFloorSteadyDbPerSecond * dt, hop);
        } else if (!autoPresent_ && autoFloorLufs_ < autoPriorLufs_) {
            autoFloorLufs_ = std::min({autoFloorLufs_ + kAutoGainFloorRiseDbPerSecond * dt, autoPriorLufs_, hop});
        } else {
            autoFloorLufs_ = std::min(autoFloorLufs_, hop);
        }
    }
    // The room's level: near the floor, or near the room once the room sits well under the music (before then the
    // quietest hop may be the music's own, a mic started mid-song). The music's level is its short-term loudness, held
    // through a run of hops at the room's level, so the gap itself, as it drags the short-term loudness down, never
    // moves the line it is measured against.
    if (!autoPresent_ || autoQuietHops_ == 0) autoLevelLufs_ = s;
    double line = autoFloorLufs_;
    if (autoRoomKnown_ && autoRoomLufs_ <= autoLevelLufs_ - kAutoGainRoomUnderDb) line = std::max(line, autoRoomLufs_);
    line += kAutoGainQuietDb;
    const bool quiet = hop < line;
    autoRoomRun_ = quiet ? autoRoomRun_ + 1 : 0;
    double db = autoGainDb_;
    if (autoPresent_) {
        autoQuietHops_ = quiet ? autoQuietHops_ + 1 : 0;
        // Over: a gap at the room's level longer than a beat's tail (and, once the beat is known, than a beat and a
        // quarter: the beat stopped), or a steady sound that is a noise or the room itself (a hum the music played
        // over). A held chord over the room is still the song.
        const int gap = std::max(hops(kAutoGainGapSeconds), beatHops);
        const bool still = autoSteadyHops_ >= stillHops;
        const bool noisy = autoFlatHops_ >= stillHops;
        const bool held = still && (noisy || (autoRoomKnown_ && hop < autoRoomLufs_ + kAutoGainQuietDb));
        if (held || autoQuietHops_ >= gap) autoPresent_ = false;
    } else {
        autoQuietHops_ = 0;
        // Heard: clearly over the floor, with attacks.
        if (attacks && m >= autoFloorLufs_ + kAutoGainSignalDb) autoPresent_ = true;
    }
    autoSinceHeard_ = autoPresent_ ? 0 : std::min(autoSinceHeard_ + 1, 1 << 30);
    // Two seconds since a lifted song stopped, counted on a hop where nothing is heard: a voice still talking in the
    // gap is not the next song, and must not take the re-warm from it.
    if (autoSinceSong_ >= 0 && ++autoSinceSong_ >= hops(kRewarmAfter) && !autoPresent_) {
        autoRewarm_ = true;
        autoSinceSong_ = -1;
    }
    // Music: the beat tracker sure of a lock, at one tempo, for kAutoGainBeatSeconds of heard sound while it listens on
    // (a sparse beat's hits are heard one by one, the count carries across them). It stays music while the sound is
    // heard and the lock holds and is not unsure, and is earned again after every gap: the tracker's confidence decays
    // over a second or so, so a voice in the gap after a song cannot ride the song's lock.
    const float confidence = rhythm().confidence();
    if (autoMusic_) {
        if (!autoPresent_ || !rhythm().locked() || confidence < kAutoGainLockOff) {
            autoMusic_ = false;
            autoBeatHops_ = 0;
            // The song stopped (its sound, not only its lock): unless music is heard again within the re-warm's two
            // seconds, that counts as the re-warm's silence, a voice between the two songs or not (analyse: autoRewarm_).
            if (!autoPresent_) autoSinceSong_ = 0;
        }
    } else {
        const float period = rhythm().clock().period;
        const bool sure = rhythm().locked() && confidence > kAutoGainLockOn && period > 0.0f;
        const bool drifted = autoBeatHops_ > 0 && std::fabs(period / autoBeatPeriod_ - 1.0f) > kAutoGainBeatDrift;
        // A whole beat and more with nothing heard is no beat: a sparse song's hits come back within the beat, a
        // speaker's phrases pause for several of the syllable "beats" the tracker may have found.
        const bool missed = autoRoomRun_ > static_cast<int>(std::lround(kAutoGainGapBeats * period));
        if (!autoListening() || !sure || drifted || missed) autoBeatHops_ = 0;
        if (sure && autoBeatHops_ == 0) autoBeatPeriod_ = period;
        if (sure && autoPresent_) autoBeatHops_++;
        autoMusic_ = autoPresent_ && autoBeatHops_ >= hops(kAutoGainBeatSeconds);
        if (autoMusic_) autoSinceSong_ = -1;
    }
    // The idle cap: the room times the gain 6 dB under the gate's close; before the room is known, nothing is lifted.
    const double idle = autoRoomKnown_ ? std::clamp(kAutoGainCeilingLufs - autoRoomLufs_, 0.0, kAutoGainMaxDb) : 0.0;
    if (autoPresent_) {
        const double full = std::clamp(kAutoGainTargetLufs - kAutoGainMusicUnderDb - autoFloorLufs_, 0.0, kAutoGainMaxDb);
        const double cap = autoMusic_ ? full : std::min({full, idle, kAutoGainUnlockedMaxDb});
        const double want = std::clamp(kAutoGainTargetLufs - s, 0.0, cap);
        if (want > db && m + db < kAutoGainTargetLufs) {
            const bool far = s + db < kAutoGainTargetLufs - kAutoGainNearDb;
            const double rate = far ? kAutoGainSeekDbPerSecond : kAutoGainRiseDbPerSecond;
            db = std::min(want, db + rate * dt);
        } else if (want < db) {
            db = std::max(want, db - kAutoGainFallDbPerSecond * dt);
        }
        // Over the cap (the lock just went): back down to it within a second.
        if (db > cap) db = std::max(cap, db - kAutoGainUnlockFallDbPerSecond * dt);
    } else {
        // Nothing heard: the room under the idle cap, and no more than a sound that is not music gets.
        db = std::min({db, idle, kAutoGainUnlockedMaxDb});
    }
    // A loud onset reads at most kAutoGainOverDb over the target, from the next hop on.
    const double onset = inputMeter_.recentLufs(autoOnsetHops_);
    const double over = kAutoGainTargetLufs + kAutoGainOverDb;
    if (onset + db > over) db = std::max(0.0, over - onset);
    autoGainDb_ = db;
    autoGainTo_ = static_cast<float>(std::pow(10.0, autoGainDb_ / 20.0));
    autoGainSlope_ = (autoGainTo_ - autoGain_) / static_cast<float>(hopSamples());
    // A hop at the room's level reaches the gate as the room under the idle cap, whatever gain it came through, so the
    // gap after a song closes the gate before the gap has run long enough to tell it from a beat's tail.
    const double trim = static_cast<double>(trimGain_) * trimGain_;
    autoGateMs_ = quiet && autoRoomKnown_ ? LufsMeter::meanSquare(hop) * std::pow(10.0, idle / 10.0) * trim : 0.0;
}

void SoundEngine::feed(float l, float r) {
    // The auto gain hears the input before it, and the trim comes after it: the user's trim is never cancelled.
    const bool gained = (autoGainOn_ || autoGainSlope_ != 0.0f) && !starved_;
    if (gained) {
        if (autoGainOn_) {
            inputMeter_.process(l, r);
            // A loud onset: the gain drops here, in the hop it lands in, and holds to the hop's end. Never under 0 dB:
            // a source loud on its own is heard as it is.
            const double heard = inputMeter_.partialHopMeanSquare() * static_cast<double>(autoGain_) * autoGain_;
            if (autoGain_ > 1.0f && heard > autoHopCeiling_) {
                autoGain_ = std::max(1.0f, static_cast<float>(std::sqrt(autoHopOver_ / heard)) * autoGain_);
                autoGainTo_ = autoGain_;
                autoGainSlope_ = 0.0f;
                autoGainDb_ = std::max(0.0, 20.0 * std::log10(static_cast<double>(autoGain_)));
            }
        }
        const float g = autoGain_ * trimGain_;
        l *= g;
        r *= g;
        autoGain_ += autoGainSlope_;
    } else {
        l *= trimGain_;
        r *= trimGain_;
    }
    const size_t cap = ringL_.size();
    ringL_[writePos_] = l;
    ringR_[writePos_] = r;
    if (++writePos_ == cap) writePos_ = 0;  // writePos_ < cap always: the same as % cap, without a divide
    written_++;
    const float m = 0.5f * (l + r);
    for (auto& band : bank_) band.process(m);
    transient_.process({{bank_[Slice::kLow].out(), bank_[Slice::kMiddle].out(), bank_[Slice::kHigh].out(), bank_[Slice::kAll].out()}});
    meter_.process(l, r);
    if (++hopFill_ >= hopSamples()) {
        hopFill_ = 0;
        if (!starved_) {
            // Exactly where the last ramp was headed, so the ramps never drift; that is the gain this hop ended on.
            autoGain_ = autoGainTo_;
            heardGainDb_ = static_cast<float>(autoGainDb_);
            autoGainSlope_ = 0.0f;
            if (autoGainOn_) {
                inputMeter_.hop();
                stepAutoGain();
                meter_.limitHop(autoGateMs_);
            }
        }
        meter_.hop();
        if (autoGainWant_ != autoGainSource_ && ++autoGainPending_ >= autoGainSettleHops_) switchAutoGain();
        power_ = {};
        // Behind the closed gate the tracker hears nothing, so the beat does not hunt in the noise floor; but for a
        // sound the automatic gain hears over the room, so a quiet song finds its beat before it earns the gain that
        // opens the gate (stepAutoGain).
        const bool gateOpen = meter_.open() || autoListening();
        for (int b = 0; b < kSlices; b++) {
            const float p = bank_[b].takeHopPower();
            if (gateOpen && b < Rhythm::kBands) power_[static_cast<size_t>(b)] = p;
        }
        analyse();
    }
}

void SoundEngine::feedSilence(float dt) {
    // Exactly dt of zeros over the steps, so a starved engine's clocks still run at the audio's rate.
    silenceCarry_ += static_cast<double>(dt) * sampleRateHz_;
    const int count = static_cast<int>(silenceCarry_);
    silenceCarry_ -= count;
    for (int i = 0; i < count; i++) feed(0.0f, 0.0f);
}

void SoundEngine::readWindow(int count, float* mono, float* left, float* right, int oldest) const {
    const size_t cap = ringL_.size();
    if (oldest < 0) oldest = count;
    // The ring index of the oldest sample (age `count`), then one step on per sample.
    size_t idx = (writePos_ + cap - static_cast<size_t>(count) % cap) % cap;
    for (int i = 0; i < oldest; i++) {
        const int64_t age = count - i;  // 1 = newest
        float l = 0.0f;
        float r = 0.0f;
        if (!starved_ && age <= written_) {
            l = ringL_[idx];
            r = ringR_[idx];
        }
        if (++idx == cap) idx = 0;
        mono[i] = 0.5f * (l + r);
        if (left != nullptr) left[i] = l;
        if (right != nullptr) right[i] = r;
    }
}

void SoundEngine::starve(float dtSeconds) {
    const float dt = std::clamp(dtSeconds, 1e-4f, 0.25f);
    starvedSeconds_ = fresh_ ? 0.0f : starvedSeconds_ + dt;
    fresh_ = false;
    if (starvedSeconds_ > kStarved) {
        starved_ = true;
        feedSilence(dt);
    }
}

void SoundEngine::step(float dtSeconds, GeodeSoundFrame& out) {
    starve(dtSeconds);
    // The newest hop, as it is: at the same sample every frame rate reads the same frame.
    out = hopFrame_;
    for (int k = 0; k < kTriggers; k++) out.*kTriggerFields[k] = held_[k];
    held_ = {};
    // The player's own signals are the frame's, not a hop's: a boundary or a fade lands on the next step.
    if (boundaryPending_) {
        // Form was just reset, so it cannot fire on its own for eight bars: the boundary is the event.
        out.sectionChange = 1.0f;
        boundaryPending_ = false;
    }
    // The fade is the player's; under the mic or another app's audio nothing fades what the engine hears.
    out.fadeGain = playerSource_ ? fadeGain_ : 1.0f;
    // The phases are the one thing moved on to the frame's own sample: the oscillator is linear between
    // hops, so this is exact, and a 30 fps frame and a 60 fps one at the same sample still agree.
    rhythm().phases(hopFill_, out.hitTime, out);
    waveform(out.waveform);
    emotionOut_ = emotion_.state();
    emotionOut_.degreeAccent = accentHeld_;
    emotionOut_.epoch = epoch_;
    accentHeld_ = 0.0f;
}

void SoundEngine::analyse() {
    const float dt = hopDt_;
    GeodeSoundFrame& out = hopFrame_;
    out = GeodeSoundFrame{};

    for (int i = 0; i < kSlices; i++) {
        const float level = bank_[i].take();
        const float punch = bank_[i].takePunch();
        slices_[i] = starved_ ? 0.0f : level;
        punch_[i] = starved_ ? 0.0f : punch;
        punchAge_[i] = static_cast<float>(written_ - bank_[i].punchAt());
    }
    readWindow(n_, mono_.data(), left_.data(), right_.data());
    double squares = 0.0;
    for (float v : mono_) squares += static_cast<double>(v) * v;
    rms_ = static_cast<float>(std::sqrt(squares / n_));
    // The one gate: closed until the momentary loudness reaches -55 LUFS, open until 250 ms under -60. Every
    // detector and stage below reads this flag, so they all agree on what silence is.
    const bool silent = !meter_.open();
    bool newSong = false;
    if (autoRewarm_) {
        // Two seconds since a song the automatic gain lifted stopped, with no music since: that is the silence the
        // re-warm waits for, though a voice in the gap broke it (heard over the room, not a song). The next sound
        // re-warms through the one path below, once, as after any silence: the epoch moves on there, never here.
        autoRewarm_ = false;
        quietSeconds_ = std::max(quietSeconds_, kRewarmAfter);
    }
    if (starved_) {
        // Nothing arrived (a pause, a stall): a transport event, not the music going quiet, so it never
        // counts toward a new track (#368). The player restarts the engine itself on a track change.
    } else if (silent && autoHeard()) {
        // A sound the automatic gain hears over the room, still behind the closed gate (a quiet song before it has
        // earned its gain, a voice): no silence. A new song after two seconds of silence starts fresh as it starts,
        // before the tracker hears it, not once the gate opens on it.
        if (quietSeconds_ >= kRewarmAfter && !playerSource_) newSong = true;
        quietSeconds_ = 0.0f;
    } else if (silent) {
        quietSeconds_ += dt;
    } else {
        if (quietSeconds_ >= kRewarmAfter && !playerSource_) {
            // Sound after two seconds of silence from the mic or another app is most likely a new
            // track: its tempo, key and sections are its own. The player is never guessed at: a pause
            // holds the song (the owner's rule), and only a track boundary it names (trackBoundary) or a
            // seek (the ring's new epoch, reset()) starts fresh.
            newSong = true;
        }
        quietSeconds_ = 0.0f;
    }
    if (newSong) freshSong();
    const bool warm = warmSeconds_ > 0.0f;
    if (!silent) warmSeconds_ = std::max(0.0f, warmSeconds_ - dt);

    // The spectrum: Hann over the window, magnitudes scaled so a full-scale sine reads 1, then tilted.
    for (int i = 0; i < n_; i++) windowed_[i] = mono_[i] * hann_[i];
    fft_.magnitudes(windowed_.data(), mag_.data());
    const float scale = 4.0f / static_cast<float>(n_);
    for (size_t k = 0; k < mag_.size(); k++) {
        mag_[k] *= scale;
        tilted_[k] = mag_[k] * tilt_[k];
    }
    if (autoGainOn_) measureFlatness();

    longSpectrum();

    flow_[ops::flow::kSilent] = silent ? 1.0f : 0.0f;
    flow_[ops::flow::kAllowed] = hitsAllowed() ? 1.0f : 0.0f;
    flow_[ops::flow::kWarm] = warm ? 1.0f : 0.0f;
    flow_[ops::flow::kStarved] = starved_ ? 1.0f : 0.0f;
    flow_[ops::flow::kNewSong] = newSong ? 1.0f : 0.0f;
    const Transient::Hit attack = transient_.hop();
    attack_ = {attack.strength, attack.sharpness};
    meterNow_ = {static_cast<float>(meter_.momentary()), static_cast<float>(meter_.shortTerm()), static_cast<float>(meter_.trend())};
    network_.step({written_, dt});
    out.rms = rms_;
    network_.read(out);

    // What the tracker heard behind the closed gate only for the automatic gain (a quiet song finding its beat, a voice
    // it may lock on) fires no beat until the gate has opened on that lock: the picture hears nothing there, as without
    // the gain. A lock heard through the open gate ticks on behind it as it always has.
    if (!rhythm().locked()) autoLockHeard_ = false;
    else if (!silent) autoLockHeard_ = true;
    if (silent && autoGainOn_ && !autoLockHeard_) out.beat = out.downbeat = out.phrase = 0.0f;

    // The feeling hears the hop's frame like everything else, so it too is the same at every frame rate.
    emotion_.step(out, dt);
    accentHeld_ = std::max(accentHeld_, emotion_.state().degreeAccent);
    if (detailer_ != nullptr) detail(silent);
    for (int k = 0; k < kTriggers; k++) held_[k] = std::max(held_[k], out.*kTriggerFields[k]);

    Hop& kept = history_[static_cast<size_t>(historyHead_)];
    kept.sample = inputWritten_;
    kept.clock = rhythm().clock();
    kept.frame = out;
    kept.emotion = emotion_.state();
    kept.emotion.epoch = epoch_;
    kept.autoGainDb = heardGainDb_;
    hopsRun_++;
    historyHead_ = (historyHead_ + 1) % historyHops_;
    historyCount_ = std::min(historyCount_ + 1, historyHops_);
}

void SoundEngine::setDetail(Detailer* detailer, uint32_t needs) {
    const bool fromStart = hopsRun_ == 0;
    if (detailer != nullptr && detailer != detailer_) {
        detailer->need(0, fromStart);
        detailer->configure(sampleRateHz_);
    }
    detailer_ = detailer;
    if (detailer_ != nullptr && detailer_->needs() != needs) detailer_->need(needs, fromStart);
}

// An open gate means this hop ran the long FFT (longSpectrum()), so pitchMag_ is its own.
void SoundEngine::detail(bool silent) {
    detailer_->hop({mag_.data(), tilted_.data(), fft_.bins(), pitchMag_.data(), left_.data(), right_.data(), hann_.data(),
                    network_.spectrumPeak(), silent});
}

bool SoundEngine::frameAt(int64_t samplePos, GeodeSoundFrame& out) const {
    if (historyCount_ == 0) return false;
    // Newest first, so of hops sharing a position (a starved writer) the latest wins; none at or before
    // samplePos leaves the oldest.
    const Hop* hop = nullptr;
    for (int age = 0; age < historyCount_; age++) {
        hop = &history_[static_cast<size_t>((historyHead_ - 1 - age + historyHops_) % historyHops_)];
        if (hop->sample <= samplePos) break;
    }
    out = hop->frame;
    out.fadeGain = playerSource_ ? fadeGain_ : 1.0f;
    // step() moves the phases by the analysis samples since the hop; the input's halvings divide out here.
    const int64_t since = samplePos > hop->sample ? (samplePos - hop->sample) >> halvings_ : 0;
    Rhythm::phases(hop->clock, static_cast<int>(std::min<int64_t>(since, std::numeric_limits<int>::max())), out.hitTime, out);
    return true;
}

const SoundEngine::Hop* SoundEngine::keptHop(int age) const {
    if (age < 0 || age >= historyCount_) return nullptr;
    return &history_[static_cast<size_t>((historyHead_ - 1 - age + historyHops_) % historyHops_)];
}

int64_t SoundEngine::newestHopSample() const {
    if (historyCount_ == 0) return -1;
    return history_[static_cast<size_t>((historyHead_ - 1 + historyHops_) % historyHops_)].sample;
}

int64_t SoundEngine::oldestHopSample() const {
    if (historyCount_ == 0) return -1;
    return history_[static_cast<size_t>((historyHead_ - historyCount_ + historyHops_) % historyHops_)].sample;
}

// Another song from here on. The song memory (ops::Song) is started over by the caller: on the hop, or between two.
void SoundEngine::freshSong() {
    warmSeconds_ = kWarmSeconds;
    // A new song: Form's section ids begin again, so whatever remembers the old ones forgets them (the epoch).
    epoch_ = nextEpoch(epoch_);
    resetEmotion();
}

void SoundEngine::trackBoundary() {
    freshSong();
    network_.newSong();
    // The hop restarts with the rhythm, so the new track's first hop is a whole one.
    hopFill_ = 0;
    // A boundary during silence must not re-warm a second time when the sound comes.
    quietSeconds_ = 0.0f;
    boundaryPending_ = true;
    // The newest hop was read before the boundary: until the next hop, a step shows the fresh song, not
    // the last one's tempo, key and form.
    GeodeSoundFrame& f = hopFrame_;
    rhythm().read(0, f.hitTime, f);
    f.keyRoot = f.keyHue = f.keyClarity = f.chordHue = f.tension = f.harmonicChange = 0.0f;
    f.scaleRoot = f.scaleTension = f.scaleFit = 0.0f;
    // What Harmony says before it has heard anything, as reset() leaves the frame.
    f.keyMajor = 0.5f;
    f.scale = -1.0f;
    f.scaleBrightness = 0.5f;
    f.novelty = f.sectionId = f.sectionState = f.sectionBars = f.buildUp = f.drop = 0.0f;
}

void SoundEngine::setFadeGain(float gain) { fadeGain_ = std::isfinite(gain) ? std::clamp(gain, 0.0f, 1.0f) : 1.0f; }

void SoundEngine::waveform(float* out) {
    // The newest (points + slack) × block samples, block-averaged down to points + slack values. Read at
    // the step, not the hop: it is a drawing of the frame's own instant, aligned to the frame before.
    const int count = GEODE_SOUND_WAVEFORM_POINTS + kWaveSlack;
    readWindow(count * waveBlock_, waveSrc_.data(), nullptr, nullptr);
    const float* src = waveSrc_.data();
    for (int p = 0; p < count; p++) {
        float s = 0.0f;
        for (int j = 0; j < waveBlock_; j++) s += src[p * waveBlock_ + j];
        waveRaw_[p] = s / static_cast<float>(waveBlock_);
    }
    // Slide over the slack to the offset that best matches what was drawn last frame, so a steady
    // tone stands still instead of crawling. The earliest offset wins a tie.
    int best = kWaveSlack;
    if (waveHasPrev_) {
        float bestError = std::numeric_limits<float>::max();
        for (int d = 0; d <= kWaveSlack; d++) {
            float error = 0.0f;
            for (int i = 0; i < GEODE_SOUND_WAVEFORM_POINTS; i++) {
                error += waveWeight_[i] * std::fabs(waveRaw_[i + d] - wavePrev_[i]);
            }
            if (error < bestError) {
                bestError = error;
                best = d;
            }
        }
    }
    for (int i = 0; i < GEODE_SOUND_WAVEFORM_POINTS; i++) {
        out[i] = waveRaw_[i + best];
        wavePrev_[i] = out[i];
    }
    waveHasPrev_ = true;
}

// The long spectrum, twice the window, skipped while nothing can use it: below the silence level no note is taken, and
// with the meter's gate closed the song memory (the other reader) holds still too. The last one stands meanwhile.
void SoundEngine::longSpectrum() {
    if (!(rms_ > std::pow(10.0f, tuning_.silenceDb / 20.0f) || meter_.open())) return;
    // The newest n_ samples are the window analyse() read into mono_ this hop; only the older half is read here.
    readWindow(2 * n_, pitchMono_.data(), nullptr, nullptr, n_);
    std::copy(mono_.begin(), mono_.end(), pitchMono_.begin() + n_);
    for (int i = 0; i < 2 * n_; i++) pitchMono_[i] *= pitchHann_[i];
    pitchFft_.magnitudes(pitchMono_.data(), pitchMag_.data());
}

void SoundEngine::reset() {
    meter_.reset();
    resetAutoGain();
    network_.reset();
    hopFill_ = 0;
    std::fill(ringL_.begin(), ringL_.end(), 0.0f);
    std::fill(ringR_.begin(), ringR_.end(), 0.0f);
    writePos_ = 0;
    written_ = 0;
    fresh_ = false;
    starvedSeconds_ = 0.0f;
    starved_ = false;
    silenceCarry_ = 0.0;
    dcX_ = {};
    dcY_ = {};
    for (auto& stage : decimate_) {
        for (HalfBand& channel : stage) channel.reset();
    }
    held_ = {};
    historyHead_ = 0;
    historyCount_ = 0;
    hopsRun_ = 0;
    inputWritten_ = 0;
    hopFrame_ = GeodeSoundFrame{};
    // What a silent engine says before its first hop, as Harmony leaves it.
    hopFrame_.keyMajor = 0.5f;
    hopFrame_.scale = -1.0f;
    hopFrame_.scaleBrightness = 0.5f;
    epoch_ = nextEpoch(epoch_);
    resetEmotion();
    std::fill(wavePrev_.begin(), wavePrev_.end(), 0.0f);
    for (auto& band : bank_) band.clear();
    transient_.reset();
    warmSeconds_ = kWarmSeconds;
    quietSeconds_ = 0.0f;
    waveHasPrev_ = false;
    if (detailer_ != nullptr) detailer_->clear();
}

}  // namespace geode::sound
