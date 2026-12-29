#include "sound/SoundEngine.hpp"

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <limits>
#include <numbers>

#include "sound/DriveGain.hpp"
#include "sound/OnsetFlux.hpp"
#include "sound/OutputPolicy.hpp"
#include "sound/Tuning.hpp"

namespace geode::sound {

namespace {

constexpr float kSilenceHold = 0.5f;
constexpr float kReturnAfter = 1.0f;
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
// A band quieter than this holds nothing worth measuring. Absolute (about -74 dBFS), like everything that
// says how loud the music is: a floor that followed the track's own peak made a quiet ambient master as
// "loud" as a mastered one to every detector below it.
constexpr float kBandFloorAbs = 2e-4f;
// The log of the flux knee sits at a fixed level too (what 1/1500 of a -14 dBFS master reads).
constexpr float kFluxKnee = 1500.0f;
// The level the Form's EQ features are read against: a typical master's RMS.
constexpr float kEqReference = 0.2f;
// Hits scale with the drive between these (a hit at no drive still reads, at 40 %).
constexpr float kHitDriveFloor = 0.4f;
// Onset density: 8 note starts a second is "busy" (1.0). Kicks and snares: 4 a second.
constexpr float kBusyOnsetsPerSecond = 8.0f;
constexpr float kBusyHitsPerSecond = 4.0f;
constexpr float kRateTau = policy::kBusyRate.decay;
// drive = loudnessS * (kDriveBase + kDriveBusy * busy), eased: 0.5 s up, 1.5 s down.
constexpr float kDriveBase = 0.35f;
constexpr float kDriveBusy = 0.65f;
constexpr float kDriveRise = policy::kDrive.attack;
constexpr float kDriveFall = policy::kDrive.release;
constexpr float kTiltTop = 22050.0f;
constexpr float kTimeWrap = 3600.0f;
constexpr float kCountWrap = 4096.0f;
constexpr int kWaveSlack = 32;
constexpr float kRunTau = policy::kRunRate.decay;
constexpr float kEase = policy::kEased.attack;
constexpr float kLn2 = 0.69314718f;
// Flux compares each hop's spectrum against the one this long before, rounded to whole hops of the true length.
constexpr float kFluxLag = 1.0f / 30.0f;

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

// The Band EQ's centres: sixteen bands from 25 Hz to 22 kHz.
constexpr std::array<float, GEODE_SOUND_EQ_BANDS> kEqCentres = {
    25, 40, 60, 90, 150, 240, 370, 590, 930, 1500, 2300, 3600, 5600, 8900, 14000, 22000};

void hann(std::vector<float>& w) {
    const double n = static_cast<double>(w.size());
    for (size_t i = 0; i < w.size(); i++) {
        w[i] = static_cast<float>(0.5 - 0.5 * std::cos(2.0 * std::numbers::pi * static_cast<double>(i) / n));
    }
}

// 20 Hz … 20 kHz onto 0 … 1, the axis every frequency-valued output uses.
float logAxis(float hz) { return clamp01(std::log2(std::max(hz, 20.0f) / 20.0f) / std::log2(1000.0f)); }

// Asymmetric one-pole: `rise` seconds going up, `fall` going down.
float lag(float y, float x, float rise, float fall, float dt) { return follow(y, x, x > y ? rise : fall, dt); }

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
}

SoundEngine::SoundEngine(int sampleRateHz, AnalysisSettings settings)
    : inputRateHz_(std::max(8000, sampleRateHz)),
      halvings_(static_cast<int>(std::lround(std::log2(static_cast<double>(inputRateHz_) / analysisRateFor(inputRateHz_))))),
      sampleRateHz_(analysisRateFor(inputRateHz_)),
      settings_(settings.checked()),
      n_(settings_.fftSize),
      binHz_(static_cast<float>(sampleRateHz_) / static_cast<float>(n_)),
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
      logMag_(static_cast<size_t>(n_ / 2 + 1)),
      pitchMono_(static_cast<size_t>(2 * n_)),
      pitchMag_(static_cast<size_t>(n_ + 1)),
      waveRaw_(GEODE_SOUND_WAVEFORM_POINTS + kWaveSlack),
      wavePrev_(GEODE_SOUND_WAVEFORM_POINTS) {
    hann(hann_);
    hann(pitchHann_);
    // The tilt, -0.02·ln(1 - f/22.05 kHz): about +6 dB per octave, so the treble is not buried
    // under the bass's raw energy. Pinned to Hz rather than to bins so it means the same at every rate.
    for (size_t k = 0; k < tilt_.size(); k++) {
        const float f = std::min(static_cast<float>(k) * binHz_, kTiltTop * 511.0f / 512.0f);
        tilt_[k] = -0.02f * std::log(1.0f - f / kTiltTop);
    }
    bandBins_ = {bins(20, 250), bins(250, 4000), bins(4000, 16000), bins(20, 60), bins(2000, 6000)};
    for (int i = 0; i < GEODE_SOUND_EQ_BANDS; i++) {
        const float lo = i == 0 ? 20.0f : std::sqrt(kEqCentres[i - 1] * kEqCentres[i]);
        const float hi = i == GEODE_SOUND_EQ_BANDS - 1 ? 0.5f * static_cast<float>(sampleRateHz_)
                                                       : std::sqrt(kEqCentres[i] * kEqCentres[i + 1]);
        eqBins_[i] = bins(lo, hi);
    }
    const float top = std::min(20000.0f, 0.5f * static_cast<float>(sampleRateHz_));
    for (int i = 0; i < GEODE_SOUND_SPECTRUM_POINTS; i++) {
        const float lo = 20.0f * std::pow(top / 20.0f, static_cast<float>(i) / GEODE_SOUND_SPECTRUM_POINTS);
        const float hi = 20.0f * std::pow(top / 20.0f, static_cast<float>(i + 1) / GEODE_SOUND_SPECTRUM_POINTS);
        spectrumBins_[i] = bins(lo, hi);
    }
    // The filter bank: low/middle/high on the same edges as bass/mid/treble, then the drum bands.
    static constexpr std::array<std::array<float, 2>, kSlices> kSliceHz = {{
        {0, 250}, {250, 4000}, {4000, 0}, {40, 120}, {150, 300}, {2500, 6000}, {7000, 16000}, {0, 0}}};
    // Punch is read for the drum bands (drums()) and the whole mix (melody()'s level jump) only.
    static constexpr std::array<bool, kSlices> kSlicePunch = {false, false, false, true, true, true, true, true};
    for (int i = 0; i < kSlices; i++) bank_[i].set(kSliceHz[i][0], kSliceHz[i][1], sampleRateHz_, kSlicePunch[i]);
    audible_ = bins(20, 20000);
    musical_ = bins(100, 10000);
    fluxBins_ = bins(30, 16000);
    dcR_ = std::exp(-2.0f * std::numbers::pi_v<float> * kDcCornerHz / static_cast<float>(sampleRateHz_));
    waveBlock_ = std::max(1, n_ / 512);  // 160 × block always fits the window: ~13 ms at every rate
    // Only the middle of the drawn wave counts when aligning, so the centre is what holds still.
    // The hop is a sample count; every detector gets its duration and counts its own durations in it.
    rhythm_.configure(sampleRateHz_, settings_.hopSamples());
    hopDt_ = static_cast<float>(rhythm_.hopSamples()) / static_cast<float>(sampleRateHz_);
    meter_.configure(sampleRateHz_, rhythm_.hopSamples());
    inputMeter_.configure(sampleRateHz_, rhythm_.hopSamples());
    transient_.configure(sampleRateHz_, hopDt_);
    autoGainSettleHops_ = std::max(1, static_cast<int>(std::lround(kAutoGainSettleSeconds / hopDt_)));
    autoOnsetHops_ = std::max(1, static_cast<int>(std::lround(kAutoGainOnsetSeconds / hopDt_)));
    autoHopCeiling_ = LufsMeter::meanSquare(kAutoGainHopCeilingLufs);
    autoHopOver_ = LufsMeter::meanSquare(kAutoGainTargetLufs + kAutoGainOverDb);
    autoListenHops_ = std::max(1, static_cast<int>(std::lround(kAutoGainListenSeconds / hopDt_)));
    forgetAutoGainRoom();
    fluxLag_ = std::max(1, static_cast<int>(std::lround(kFluxLag / hopDt_)));
    prevLogMag_.assign(static_cast<size_t>(fluxLag_) * logMag_.size(), 0.0f);
    fluxReach_.resize(logMag_.size());
    for (size_t k = 0; k < fluxReach_.size(); k++) fluxReach_[k] = onsetflux::reachOf(static_cast<int>(k));
    waveSrc_.assign(static_cast<size_t>((GEODE_SOUND_WAVEFORM_POINTS + kWaveSlack) * waveBlock_), 0.0f);
    harmony_.configure(static_cast<float>(sampleRateHz_) / static_cast<float>(2 * n_), n_ + 1);
    waveWeight_.resize(GEODE_SOUND_WAVEFORM_POINTS);
    const float c = GEODE_SOUND_WAVEFORM_POINTS;
    for (int i = 0; i < GEODE_SOUND_WAVEFORM_POINTS; i++) {
        const float tri = i < GEODE_SOUND_WAVEFORM_POINTS / 2 ? 2.0f * i / c : 2.0f * (c - 1.0f - i) / c;
        waveWeight_[i] = clamp01(5.0f * tri - 3.2f);
    }
    historyHops_ = std::max(1, static_cast<int>(std::ceil(kHistorySeconds / hopDt_)));
    history_.resize(static_cast<size_t>(historyHops_));
    reset();
}

SoundEngine::BinRange SoundEngine::bins(float loHz, float hiHz) const {
    const int top = n_ / 2;
    hiHz = std::min(hiHz, 0.5f * static_cast<float>(sampleRateHz_));
    const int from = std::clamp(static_cast<int>(std::ceil(loHz / binHz_)), 1, top);
    const int to = std::clamp(static_cast<int>(std::ceil(hiHz / binHz_)), from + 1, top + 1);
    return {from, to};
}

float SoundEngine::sum(const std::vector<float>& mag, BinRange r) {
    float s = 0.0f;
    for (int k = r.from; k < r.to; k++) s += mag[k];
    return s;
}

float SoundEngine::nextRandom() {
    state_.random = state_.random * 1664525u + 1013904223u;
    return static_cast<float>(state_.random >> 8) / 16777216.0f;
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
    autoGainSlope_ = (autoGainTo_ - autoGain_) / static_cast<float>(rhythm_.hopSamples());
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
    const Rhythm::Clock clock = rhythm_.clock();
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
    const float confidence = rhythm_.confidence();
    if (autoMusic_) {
        if (!autoPresent_ || !rhythm_.locked() || confidence < kAutoGainLockOff) {
            autoMusic_ = false;
            autoBeatHops_ = 0;
            // The song stopped (its sound, not only its lock): unless music is heard again within the re-warm's two
            // seconds, that counts as the re-warm's silence, a voice between the two songs or not (analyse: autoRewarm_).
            if (!autoPresent_) autoSinceSong_ = 0;
        }
    } else {
        const float period = rhythm_.clock().period;
        const bool sure = rhythm_.locked() && confidence > kAutoGainLockOn && period > 0.0f;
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
    autoGainSlope_ = (autoGainTo_ - autoGain_) / static_cast<float>(rhythm_.hopSamples());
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
    transient_.process({{bank_[kLow].out(), bank_[kMiddle].out(), bank_[kHigh].out(), bank_[kAll].out()}});
    meter_.process(l, r);
    if (++hopFill_ >= rhythm_.hopSamples()) {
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
        std::array<float, Rhythm::kBands> power{};
        // Behind the closed gate the tracker hears nothing, so the beat does not hunt in the noise floor; but for a
        // sound the automatic gain hears over the room, so a quiet song finds its beat before it earns the gain that
        // opens the gate (stepAutoGain).
        const bool gateOpen = meter_.open() || autoListening();
        for (int b = 0; b < kSlices; b++) {
            const float p = bank_[b].takeHopPower();
            if (gateOpen && b < Rhythm::kBands) power[static_cast<size_t>(b)] = p;
        }
        // A pause or a stall holds the song: the zeros a starved engine is fed are not music, so the beat,
        // bar and phrase counters and the tempo ring wait for the audio to come back.
        if (!starved_) rhythm_.hop(power);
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
    rhythm_.phases(hopFill_, out.hitTime, out);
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
    State& s = state_;

    for (int i = 0; i < kSlices; i++) {
        const float level = bank_[i].take();
        const float punch = bank_[i].takePunch();
        sliceNow_[i] = starved_ ? 0.0f : level;
        punchNow_[i] = starved_ ? 0.0f : punch;
        punchAt_[i] = bank_[i].punchAt();
    }
    readWindow(n_, mono_.data(), left_.data(), right_.data());
    double squares = 0.0;
    for (float v : mono_) squares += static_cast<double>(v) * v;
    out.rms = static_cast<float>(std::sqrt(squares / n_));
    // The one gate: closed until the momentary loudness reaches -55 LUFS, open until 250 ms under -60. Every
    // detector and stage below reads this flag, so they all agree on what silence is.
    const bool silent = !meter_.open();
    if (autoRewarm_) {
        // Two seconds since a song the automatic gain lifted stopped, with no music since: that is the silence the
        // re-warm waits for, though a voice in the gap broke it (heard over the room, not a song). The next sound
        // re-warms through the one path below, once, as after any silence: the epoch moves on there, never here.
        autoRewarm_ = false;
        s.quietSeconds = std::max(s.quietSeconds, kRewarmAfter);
    }
    if (starved_) {
        // Nothing arrived (a pause, a stall): a transport event, not the music going quiet, so it never
        // counts toward a new track (#368). The player restarts the engine itself on a track change.
    } else if (silent && autoHeard()) {
        // A sound the automatic gain hears over the room, still behind the closed gate (a quiet song before it has
        // earned its gain, a voice): no silence. A new song after two seconds of silence starts fresh as it starts,
        // before the tracker hears it, not once the gate opens on it.
        if (s.quietSeconds >= kRewarmAfter && !playerSource_) rewarm();
        s.quietSeconds = 0.0f;
    } else if (silent) {
        s.quietSeconds += dt;
    } else {
        if (s.quietSeconds >= kRewarmAfter && !playerSource_) {
            // Sound after two seconds of silence from the mic or another app is most likely a new
            // track: its tempo, key and sections are its own. The player is never guessed at: a pause
            // holds the song (the owner's rule), and only a track boundary it names (trackBoundary) or a
            // seek (the ring's new epoch, reset()) starts fresh.
            rewarm();
        }
        s.quietSeconds = 0.0f;
    }
    const bool warm = s.warmSeconds > 0.0f;
    if (!silent) s.warmSeconds = std::max(0.0f, s.warmSeconds - dt);

    // The spectrum: Hann over the window, magnitudes scaled so a full-scale sine reads 1, then tilted.
    for (int i = 0; i < n_; i++) windowed_[i] = mono_[i] * hann_[i];
    fft_.magnitudes(windowed_.data(), mag_.data());
    const float scale = 4.0f / static_cast<float>(n_);
    for (size_t k = 0; k < mag_.size(); k++) {
        mag_[k] *= scale;
        tilted_[k] = mag_[k] * tilt_[k];
    }
    if (autoGainOn_) measureFlatness();

    levels(dt, warm, silent, out);
    spectrumPoints(dt, silent, out.spectrum);
    descriptors(dt, warm, silent, out);
    drums(dt, silent, out);
    transients(dt, silent, out);
    events(dt, warm, out);
    melody(dt, out);
    clocks(dt, out);
    musical(dt, warm, silent, out);
    absolute(dt, out);

    // The feeling hears the hop's frame like everything else, so it too is the same at every frame rate.
    emotion_.step(out, dt);
    accentHeld_ = std::max(accentHeld_, emotion_.state().degreeAccent);
    if (detailer_ != nullptr) detail(silent);
    for (int k = 0; k < kTriggers; k++) held_[k] = std::max(held_[k], out.*kTriggerFields[k]);

    Hop& kept = history_[static_cast<size_t>(historyHead_)];
    kept.sample = inputWritten_;
    kept.clock = rhythm_.clock();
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

// An open gate means this hop ran the long FFT (melody()), so pitchMag_ is its own.
void SoundEngine::detail(bool silent) {
    detailer_->hop({mag_.data(), tilted_.data(), fft_.bins(), pitchMag_.data(), left_.data(), right_.data(), hann_.data(),
                    state_.spectrumPeak, silent});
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

void SoundEngine::rewarm() {
    state_.warmSeconds = kWarmSeconds;
    rhythm_.reset();
    harmony_.reset();
    form_.reset();
    // A new song: Form's section ids begin again, so whatever remembers the old ones forgets them (the epoch).
    epoch_ = nextEpoch(epoch_);
    resetEmotion();
}

void SoundEngine::trackBoundary() {
    rewarm();
    // The hop restarts with the rhythm, so the new track's first hop is a whole one.
    hopFill_ = 0;
    // A boundary during silence must not re-warm a second time when the sound comes.
    state_.quietSeconds = 0.0f;
    boundaryPending_ = true;
    // The newest hop was read before the boundary: until the next hop, a step shows the fresh song, not
    // the last one's tempo, key and form.
    GeodeSoundFrame& f = hopFrame_;
    rhythm_.read(0, f.hitTime, f);
    f.keyRoot = f.keyHue = f.keyClarity = f.chordHue = f.tension = f.harmonicChange = 0.0f;
    f.scaleRoot = f.scaleTension = f.scaleFit = 0.0f;
    // What Harmony says before it has heard anything, as reset() leaves the frame.
    f.keyMajor = 0.5f;
    f.scale = -1.0f;
    f.scaleBrightness = 0.5f;
    f.novelty = f.sectionId = f.sectionState = f.sectionBars = f.buildUp = f.drop = 0.0f;
}

void SoundEngine::setFadeGain(float gain) { fadeGain_ = std::isfinite(gain) ? std::clamp(gain, 0.0f, 1.0f) : 1.0f; }

void SoundEngine::levels(float dt, bool warm, bool silent, GeodeSoundFrame& out) {
    State& s = state_;
    // The core: summed bands, each against its own running mean.
    for (int b = 0; b < kBands; b++) s.band[b].step(sum(tilted_, bandBins_[b]), dt, warm, silent);
    out.bass = s.band[kBass].ratio();
    out.mid = s.band[kMid].ratio();
    out.treble = s.band[kTreble].ratio();
    out.vol = (out.bass + out.mid + out.treble) / 3.0f;
    out.bassAtt = s.band[kBass].attRatio();
    out.midAtt = s.band[kMid].attRatio();
    out.trebleAtt = s.band[kTreble].attRatio();
    out.volAtt = (out.bassAtt + out.midAtt + out.trebleAtt) / 3.0f;
    out.sub = s.band[kSub].ratio();
    out.subAtt = s.band[kSub].attRatio();
    out.midHigh = s.band[kMidHigh].ratio();
    out.midHighAtt = s.band[kMidHigh].attRatio();

    // The shaped layer: the filter bank's slice levels, made relative the same way, then Lag
    // (attack/release), threshold, gain and offset into 0..1. Halving first puts "typical" (1.0) at 0.5
    // and a strong hit (2.0) at full scale.
    const GeodeSoundTuning& t = tuning_;
    float* shaped[3] = {&out.low, &out.middle, &out.high};
    float* presence[3] = {&out.bassPresence, &out.midPresence, &out.treblePresence};
    float* time[3] = {&out.bassTime, &out.midTime, &out.trebleTime};
    const float bandFloor = kBandFloorAbs;
    for (int b = 0; b < 3; b++) {
        s.slice[b].step(sliceNow_[b], dt, warm, silent, bandFloor);
        s.shaped[b] = lag(s.shaped[b], s.slice[b].ratio(), t.attack[b], t.release[b], dt);
        const float att = s.band[b].attRatio();
        *shaped[b] = clamp01(t.reactivity * t.gain[b] * (0.5f * s.shaped[b] - t.threshold[b]) + t.offset[b]);
        // Presence: the same band over ~3 s, deaf to single hits.
        s.presence[b] = follow(s.presence[b], att, 3.0f, dt);
        *presence[b] = clamp01(0.5f * s.presence[b]);
        s.bandTime[b] = std::fmod(s.bandTime[b] + t.speed * dt * att, static_cast<double>(kTimeWrap));
        *time[b] = static_cast<float>(s.bandTime[b]);
    }
    s.curvedTime = std::fmod(s.curvedTime + t.speed * dt * std::pow(out.volAtt, 2.5f), static_cast<double>(kTimeWrap));
    out.curvedTime = static_cast<float>(s.curvedTime);

    // level: the whole mix's RMS in dBFS, -60 dB = 0 ... 0 dB = 1. Absolute: a pad at -30 dBFS reads 0.5
    // however long it plays, it is never stretched to fill 0..1 against its own peak.
    out.loudness = clamp01(1.0f + 20.0f * std::log10(std::max(out.rms, 1e-6f)) / 60.0f);
    out.level = out.loudness;

    for (int i = 0; i < GEODE_SOUND_EQ_BANDS; i++) {
        eqSum_[i] = sum(mag_, eqBins_[i]);
        s.eq[i].step(eqSum_[i], dt, warm, silent, bandFloor);
        out.eq[i] = s.eq[i].ratio();
    }
}

void SoundEngine::spectrumPoints(float dt, bool silent, float* out) {
    // Behind the gate the row is empty and the peak holds: left to decay, it would fall to the noise
    // floor and stretch that to full scale while everything else reads silence.
    if (silent) {
        std::fill(out, out + GEODE_SOUND_SPECTRUM_POINTS, 0.0f);
        return;
    }
    float frameMax = 0.0f;
    for (int i = 0; i < GEODE_SOUND_SPECTRUM_POINTS; i++) {
        float v = 0.0f;
        for (int k = spectrumBins_[i].from; k < spectrumBins_[i].to; k++) v = std::max(v, tilted_[k]);
        out[i] = v;
        frameMax = std::max(frameMax, v);
    }
    // A slow peak (2 s half-life) rather than the long mean: textures want 0..1, and a hit should touch 1.
    state_.spectrumPeak = std::max({frameMax, state_.spectrumPeak * std::exp(-dt * kLn2 / 2.0f), 1e-6f});
    for (int i = 0; i < GEODE_SOUND_SPECTRUM_POINTS; i++) out[i] = clamp01(out[i] / state_.spectrumPeak);
}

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
    if (state_.waveHasPrev) {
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
    state_.waveHasPrev = true;
}

void SoundEngine::descriptors(float dt, bool warm, bool silent, GeodeSoundFrame& out) {
    State& s = state_;
    if (!silent) {
        // Centroid, rolloff and the strongest bin, over the audible range on the untilted spectrum.
        double num = 0.0;
        double den = 0.0;
        int peak = audible_.from;
        for (int k = audible_.from; k < audible_.to; k++) {
            num += static_cast<double>(mag_[k]) * k * binHz_;
            den += mag_[k];
            if (mag_[k] > mag_[peak]) peak = k;
        }
        const float hz = den > 0.0 ? static_cast<float>(num / den) : 20.0f;
        s.centroid = follow(s.centroid, logAxis(hz), 0.05f, dt);
        double below = 0.0;
        int rolloff = audible_.to - 1;
        for (int k = audible_.from; k < audible_.to; k++) {
            below += mag_[k];
            if (below >= 0.85 * den) {
                rolloff = k;
                break;
            }
        }
        s.rolloff = follow(s.rolloff, logAxis(static_cast<float>(rolloff) * binHz_), 0.05f, dt);
        s.peakFreq = follow(s.peakFreq, logAxis(static_cast<float>(peak) * binHz_), 0.03f, dt);
        s.peakMagPeak = std::max({mag_[peak], s.peakMagPeak * std::exp(-dt * kLn2 / 3.0f), 1e-6f});
        s.peakMag = follow(s.peakMag, mag_[peak] / s.peakMagPeak, 0.03f, dt);

        // Flatness and partial density over the musical middle, 100 Hz–10 kHz.
        double logSum = 0.0;
        double linSum = 0.0;
        float rangeMax = 0.0f;
        for (int k = musical_.from; k < musical_.to; k++) {
            const double p = static_cast<double>(mag_[k]) * mag_[k] + 1e-12;
            logSum += std::log(p);
            linSum += p;
            rangeMax = std::max(rangeMax, mag_[k]);
        }
        const double count = musical_.to - musical_.from;
        // Music sits far from white noise (a raw flatness of ~0.01), so it is read in dB: -30 dB is 0, 0 dB is 1.
        const double flat = std::exp(logSum / count) / (linSum / count);
        s.flatness = follow(s.flatness, clamp01(1.0f + static_cast<float>(10.0 * std::log10(flat)) / 30.0f), 0.05f, dt);
        int peaks = 0;
        for (int k = std::max(musical_.from, 1); k < std::min(musical_.to, n_ / 2); k++) {
            if (mag_[k] > mag_[k - 1] && mag_[k] >= mag_[k + 1] && mag_[k] > 0.1f * rangeMax) peaks++;
        }
        const float density = clamp01(static_cast<float>(peaks) / 48.0f);
        s.densityFast = follow(s.densityFast, density, 0.1f, dt);
        s.densitySlow = follow(s.densitySlow, density, 1.0f, dt);
    }
    out.centroid = s.centroid;
    out.rolloff = s.rolloff;
    out.peakFreq = s.peakFreq;
    out.peakMag = clamp01(s.peakMag);
    out.flatness = s.flatness;
    out.densityFast = s.densityFast;
    out.densitySlow = s.densitySlow;

    // Flux: how much louder each bin got than its neighbourhood fluxLag_ hops ago (kFluxLag), on a log scale, as a
    // relative level so the mix's loudness divides out. A fixed lag in samples, so onsets mean the same at any rate.
    // The earlier spectrum is kept maximum-filtered along frequency (sound/OnsetFlux), so a note whose pitch only
    // wobbles (vibrato, a slide) does not read as a new start on every wobble.
    const size_t stride = logMag_.size();
    float* now = logMag_.data();
    const float* then = fluxCount_ >= fluxLag_ ? prevLogMag_.data() + static_cast<size_t>(fluxHead_) * stride : nullptr;
    // The log's knee is fixed (kFluxKnee). Flux is a relative level (a rise over its own mean), so what a
    // quiet master loses in log compression it loses in the mean too; a hit's worth is judged absolutely
    // afterwards (hitsAllowed, the drive), not here.
    //
    // The rise is averaged within each of the 64 log-spaced spectrum bands, then summed over the bands in
    // 30 Hz–16 kHz: summed over raw bins, three quarters of the weight sat above 4 kHz and the onset
    // detector was mostly a hi-hat detector.
    const float knee = kFluxKnee;
    for (int k = fluxBins_.from; k < fluxBins_.to; k++) now[k] = std::log1p(knee * mag_[k]);
    float rise = 0.0f;
    if (then) {
        int prevFrom = -1;
        int prevTo = -1;
        for (const BinRange& r : spectrumBins_) {
            const int from = std::max(r.from, fluxBins_.from);
            const int to = std::min(r.to, fluxBins_.to);
            if (from >= to) continue;
            // Low log bands clamp to the same bin: a range the last band already counted is weighted once.
            if (from == prevFrom && to == prevTo) continue;
            prevFrom = from;
            prevTo = to;
            float band = 0.0f;
            for (int k = from; k < to; k++) band += std::max(0.0f, now[k] - then[k]);
            rise += band / static_cast<float>(to - from);
        }
    }
    onsetflux::maxFilter(now, prevLogMag_.data() + static_cast<size_t>(fluxHead_) * stride, fluxBins_.from, fluxBins_.to, fluxReach_.data());
    fluxHead_ = (fluxHead_ + 1) % fluxLag_;
    fluxCount_ = std::min(fluxCount_ + 1, fluxLag_);
    if (then) {
        s.flux.step(rise, dt, warm, silent);
        out.flux = s.flux.ratio();
    } else {
        out.flux = 1.0f;
    }

    const float energy = out.rms * out.rms;
    s.energyShort = follow(s.energyShort, energy, 0.4f, dt);
    s.energyLong = follow(s.energyLong, energy, 8.0f, dt);
    const float trend = s.energyLong > 1e-12f ? s.energyShort / s.energyLong : 1.0f;
    out.energyTrend = clamp01(0.5f * trend);

    double eL = 0.0;
    double eR = 0.0;
    double eMid = 0.0;
    double eSide = 0.0;
    for (int i = 0; i < n_; i++) {
        const double l = left_[i];
        const double r = right_[i];
        eL += l * l;
        eR += r * r;
        eMid += 0.25 * (l + r) * (l + r);
        eSide += 0.25 * (l - r) * (l - r);
    }
    if (!silent) {
        s.width = follow(s.width, eMid + eSide > 0.0 ? static_cast<float>(eSide / (eMid + eSide)) : 0.0f, 0.1f, dt);
        s.pan = follow(s.pan, eL + eR > 0.0 ? static_cast<float>((eR - eL) / (eL + eR)) : 0.0f, 0.1f, dt);
    }
    out.stereoWidth = clamp01(s.width);
    out.stereoPan = std::clamp(s.pan, -1.0f, 1.0f);
}

void SoundEngine::drums(float dt, bool silent, GeodeSoundFrame& out) {
    static constexpr float kAttack = policy::kDrumEnvelope.attack;
    // Short enough for metal and drum & bass double kicks (~85 ms) and trap hat rolls (~40 ms); the
    // trigger's hysteresis (re-arm below half the threshold) is what separates hits, not this.
    static constexpr std::array<float, 3> kRefractory = {0.05f, 0.05f, 0.03f};
    State& s = state_;
    // Punch, measured per sample in the filter bank: each drum band's level over its own mean, over its
    // own recent past (150 ms), so a held bass note is quiet and the front of a kick is loud. A band only
    // counts while it holds more than another band's leakage, measured against the whole mix (which the
    // bass dominates). The 4-pole skirts fall 24 dB an octave: kick and snare body sit an octave or two
    // from the bass, where its leakage reaches -30 dB, while the noise and hat bands sit five or more
    // away, where it is below -100. So -30 dB for those two and -50 for the top two, which a dark,
    // bass-heavy master's hats still clear.
    static constexpr std::array<float, 4> kLeakage = {0.0316f, 0.0316f, 0.00316f, 0.00316f};
    const float total = sliceNow_[kAll];
    std::array<float, 4> punch{};
    for (int i = 0; i < 4; i++) {
        const int band = kKick + i;
        const float floor = std::max(kBandFloorAbs, kLeakage[i] * total);
        punch[i] = sliceNow_[band] > floor ? punchNow_[band] : 0.0f;
    }
    // A snare is body and noise at once: it needs both to jump, which a kick's harmonics or a sung
    // syllable alone do not. A kick's own click jumps both too, so noise within 25 ms of a stronger kick
    // punch is the kick's. Timed in samples, not frames, so it means the same at any frame rate.
    std::array<float, 3> drumPunch = {punch[0], std::min(punch[1], punch[2]), punch[3]};
    if (punch[0] > 0.5f * tuning_.drum[0]) {
        s.kickPeakAt = punchAt_[kKick];
        s.kickPeakPunch = punch[0];
    }
    const int64_t near = static_cast<int64_t>(0.025f * static_cast<float>(sampleRateHz_));
    if (s.kickPeakAt >= 0 && std::llabs(punchAt_[kSnareNoise] - s.kickPeakAt) < near &&
        punch[2] <= s.kickPeakPunch) {
        drumPunch[1] = 0.0f;
    }
    std::array<float, 3> hit{};
    float* env[3] = {&out.kickEnv, &out.snareEnv, &out.hatEnv};
    // Detection stays relative (a punch over its own recent past); what a hit is worth is absolute: none in
    // the near-silence below kHitFloorLufs, and its strength scales with the drive of the music playing.
    const bool allowed = hitsAllowed();
    const float strength = kHitDriveFloor + (1.0f - kHitDriveFloor) * clamp01(s.drive / kDriveFull);
    for (int d = 0; d < 3; d++) {
        hit[d] = silent ? 0.0f
                        : s.drumTrigger[d].step(drumPunch[d], std::max(0.1f, tuning_.drum[d]), kRefractory[d], dt);
        hit[d] = allowed ? hit[d] * strength : 0.0f;
        *env[d] = s.envelope[d].step(hit[d], kAttack, std::max(0.01f, tuning_.drumDecay[d]), dt);
    }
    out.kick = hit[0];
    out.snare = hit[1];
    out.hat = hit[2];
    if (hit[0] > 0.0f) {
        s.kickCount++;
        if (s.kickCount % 2 == 0) out.kick2 = hit[0];
        if (s.kickCount % 4 == 0) out.kick4 = hit[0];
        if (s.kickCount % 8 == 0) out.kick8 = hit[0];
        if (s.kickCount % 16 == 0) out.kick16 = hit[0];
        s.easedTarget[0] = 1.0f - s.easedTarget[0];
        s.easedTarget[2] = nextRandom();
    }
    if (hit[1] > 0.0f) {
        s.snareCount++;
        if (s.snareCount % 2 == 0) out.snare2 = hit[1];
        if (s.snareCount % 4 == 0) out.snare4 = hit[1];
        s.easedTarget[1] = 1.0f - s.easedTarget[1];
    }
}

// The transient detector has run on every sample of this hop (feed); here its report joins the frame. It hears
// in relative terms (an attack over the sound just before it), so whether it counts is absolute, like a hit:
// none behind the gate or under the hit floor, and its strength scales with the drive. Nothing else in the
// frame reads it, so adding it moved no other value.
void SoundEngine::transients(float dt, bool silent, GeodeSoundFrame& out) {
    State& s = state_;
    const Transient::Hit hit = transient_.hop();
    const bool allowed = !silent && !starved_ && hitsAllowed();
    const float worth = kHitDriveFloor + (1.0f - kHitDriveFloor) * clamp01(s.drive / kDriveFull);
    out.transient = allowed ? hit.strength * worth : 0.0f;
    if (out.transient > 0.0f) s.transientSharpness = hit.sharpness;
    out.transientSharpness = s.transientSharpness;
    out.transientEnv = s.transientEnv.step(out.transient, policy::kOnsetEnvelope.attack, policy::kOnsetEnvelope.decay, dt);
}

void SoundEngine::events(float dt, bool warm, GeodeSoundFrame& out) {
    State& s = state_;
    const GeodeSoundTuning& t = tuning_;
    const float silenceOn = std::pow(10.0f, t.silenceDb / 20.0f);
    // The hard cut reads the unbounded ratios (Σ imm_rel > 3·T). `vol` is soft-limited below 4, and
    // the threshold starts at 5 and doubles on each cut, so on `vol` no cut could fire until it had relaxed
    // for 40–65 s: a slow timer instead of "an even bigger moment".
    const float rawVol = (s.band[kBass].rawRatio() + s.band[kMid].rawRatio() + s.band[kTreble].rawRatio()) / 3.0f;
    const bool allowed = hitsAllowed();
    out.hardCut = warm || s.silent || !allowed ? 0.0f : s.hardCut.step(rawVol, t.hardCutLevel, t.hardCutHalfLife, dt);
    const float onset = s.onset.step(out.flux, std::max(1.1f, t.onsetThreshold), 0.06f, dt);
    out.onset = allowed ? onset : 0.0f;
    out.onsetEnv = s.envelope[3].step(out.onset, policy::kOnsetEnvelope.attack, policy::kOnsetEnvelope.decay, dt);

    if (!s.silent) {
        s.belowSeconds = out.rms < silenceOn ? s.belowSeconds + dt : 0.0f;
        if (s.belowSeconds >= kSilenceHold) {
            s.silent = true;
            s.silentSeconds = s.belowSeconds;
            out.silence = 1.0f;
            s.kickCount = 0;
            s.snareCount = 0;
        }
    } else {
        s.silentSeconds += dt;
        if (out.rms > 2.0f * silenceOn) {
            s.silent = false;
            s.belowSeconds = 0.0f;
            if (s.silentSeconds >= kReturnAfter) out.returned = 1.0f;
        }
    }

    // Surge: the short loudness jumps well past the long one, having been well under it within the last
    // four seconds. Coming back from silence is `returned`, not a surge.
    const float ratio = s.energyLong > 1e-12f ? s.energyShort / s.energyLong : 1.0f;
    s.quietMemory = ratio < 0.75f ? 4.0f : std::max(0.0f, s.quietMemory - dt);
    if (out.returned > 0.0f) {
        s.surgeArmed = false;
        s.quietMemory = 0.0f;
    }
    if (!s.surgeArmed && ratio < 1.1f) s.surgeArmed = true;
    if (s.surgeArmed && !s.silent && s.quietMemory > 0.0f && ratio > 1.6f) {
        out.surge = std::clamp(0.5f * ratio, 0.05f, 1.0f);
        s.surgeArmed = false;
        s.quietMemory = 0.0f;
    }
    s.presenceFade = follow(s.presenceFade, out.rms > silenceOn ? 1.0f : 0.0f, 0.7f, dt);
    out.presence = s.presenceFade;
}

namespace {
constexpr int kHarmonics = 5;  // partials in the pitch estimator's harmonic sum
}  // namespace

void SoundEngine::estimatePitch(float held, float& midi, float& confidence, float& evenness) {
    // The newest n_ samples are the window analyse() read into mono_ this hop; only the older half is read here.
    readWindow(2 * n_, pitchMono_.data(), nullptr, nullptr, n_);
    std::copy(mono_.begin(), mono_.end(), pitchMono_.begin() + n_);
    for (int i = 0; i < 2 * n_; i++) pitchMono_[i] *= pitchHann_[i];
    pitchFft_.magnitudes(pitchMono_.data(), pitchMag_.data());
    const float binHz = static_cast<float>(sampleRateHz_) / static_cast<float>(2 * n_);
    const int top = n_ - 1;  // last index `near` may read around
    const int kMin = std::max(2, static_cast<int>(std::ceil(80.0f / binHz)));
    const int kMax = std::min(static_cast<int>(1500.0f / binHz), top / kHarmonics - 1);
    auto near = [&](int k) {
        if (k >= top) return 0.0f;
        return std::max({pitchMag_[k - 1], pitchMag_[k], pitchMag_[k + 1]});
    };
    // A harmonic sum: the fundamental plus its next four partials, each weighted 1/h. It prefers the
    // series' root over its loudest partial, which is what a listener calls the note; with only two
    // partials a strong second harmonic still won and the note flipped up an octave.
    //
    // Continuity: on a full mix the bass line, the voice and a lead all form harmonic series, and the
    // loudest flips between them from frame to frame. While a note is held (`held`, MIDI, or < 0), a
    // candidate further than a whole tone from it is weighed down, by a third at an octave, so the
    // tracker stays on one line unless another clearly takes over. Confidence uses the unweighted score.
    int best = kMin;
    float bestScore = 0.0f;
    float bestWeighted = 0.0f;
    double total = 0.0;
    for (int k = kMin; k <= kMax; k++) {
        float score = pitchMag_[k];
        for (int h = 2; h <= kHarmonics; h++) score += near(h * k) / static_cast<float>(h);
        total += score;
        float weighted = score;
        if (held >= 0.0f) {
            const float distance = std::fabs(69.0f + 12.0f * std::log2(static_cast<float>(k) * binHz / 440.0f) - held);
            weighted /= 1.0f + std::max(0.0f, distance - 2.0f) / 24.0f;
        }
        if (weighted > bestWeighted) {
            bestWeighted = weighted;
            bestScore = score;
            best = k;
        }
    }
    const float mean = static_cast<float>(total / std::max(1, kMax - kMin + 1));
    confidence = mean > 0.0f ? clamp01((bestScore / mean - 3.0f) / 7.0f) : 0.0f;
    const float a = pitchMag_[best - 1];
    const float b = pitchMag_[best];
    const float c = pitchMag_[best + 1];
    const float curve = a - 2.0f * b + c;
    const float delta = curve < 0.0f ? std::clamp(0.5f * (a - c) / curve, -0.5f, 0.5f) : 0.0f;
    const float k0 = static_cast<float>(best) + delta;
    midi = 69.0f + 12.0f * std::log2(k0 * binHz / 440.0f);
    // Evenness: the even harmonics' share of the first six. Square-ish, hollow
    // tones (clarinet, square lead) read low; saw-like and vocal tones near half.
    float even = 0.0f;
    float all = 0.0f;
    for (int h = 1; h <= 6; h++) {
        const float amp = near(static_cast<int>(std::lround(k0 * h)));
        all += amp;
        if (h % 2 == 0) even += amp;
    }
    evenness = all > 0.0f ? even / all : 0.0f;
}

void SoundEngine::melody(float dt, GeodeSoundFrame& out) {
    State& s = state_;
    const GeodeSoundTuning& t = tuning_;
    const float silenceOn = std::pow(10.0f, t.silenceDb / 20.0f);
    // An attack is a drum hit or a sudden jump in level (the whole mix's punch, measured per sample in
    // the filter bank); a note change without one is legato.
    const bool levelJump = out.rms > 2.0f * silenceOn && punchNow_[kAll] > 0.25f;
    s.sinceAttack += dt;
    s.sinceReattack += dt;
    if (out.kick > 0.0f || out.snare > 0.0f || levelJump) s.sinceAttack = 0.0f;

    float midi = 0.0f;
    float confidence = 0.0f;
    float evenness = 0.0f;
    // The 4096-point pitch FFT is skipped while nothing can use it: below the silence level the note is never
    // taken, and with the meter's gate closed Harmony (the other reader of its spectrum) holds still too.
    if (out.rms > silenceOn || meter_.open()) {
        estimatePitch(s.note >= 0 ? static_cast<float>(s.note) : -1.0f, midi, confidence, evenness);
    }
    out.pitchConfidence = confidence;
    s.runRate *= std::exp(-dt / kRunTau);
    if (confidence >= t.pitchThreshold && out.rms > silenceOn) {
        // Octave errors: a reading an octave off the held note is that note, until it has held for
        // kOctaveHold (a real leap). Pitch trackers on a full mix slip octaves far more often than
        // melodies leap them, and every slip would be a note change.
        static constexpr float kOctaveHold = 0.25f;
        const float off = s.note >= 0 ? midi - static_cast<float>(s.note) : 0.0f;
        const float fold = std::fabs(off - 12.0f) < 0.75f ? -12.0f : std::fabs(off + 12.0f) < 0.75f ? 12.0f : 0.0f;
        s.octaveSeconds = fold != 0.0f ? s.octaveSeconds + dt : 0.0f;
        if (s.octaveSeconds < kOctaveHold) midi += fold;
        out.pitch = midi;
        s.pitchClass = std::fmod(std::fmod(midi, 12.0f) + 12.0f, 12.0f) / 12.0f;
        s.pitchHeight = follow(s.pitchHeight, clamp01((midi - 36.0f) / 48.0f), 0.08f, dt);
        s.evenness = follow(s.evenness, evenness, 0.1f, dt);
        // Glide: how fast the pitch moves, as the lag of a 60 ms follower behind it (a ramp of r semitones
        // a second trails by r·τ), which reads the same at any frame rate; a frame-to-frame difference
        // over dt would read twice the jitter at 60 fps as at 30. A jump of more than two semitones is a
        // new note, not a slide: the follower snaps to it.
        static constexpr float kSlopeTau = 0.06f;
        if (s.lostSeconds > 0.0f || std::fabs(midi - s.lastMidi) > 2.0f) s.lastMidi = midi;
        s.lastMidi = follow(s.lastMidi, midi, kSlopeTau, dt);
        s.glide = follow(s.glide, std::fabs(midi - s.lastMidi) / kSlopeTau, 0.1f, dt);
        s.lostSeconds = 0.0f;
        // Within three quarters of a semitone of the current note is still that note (vibrato, a bend in
        // progress), so rounding cannot flip it back and forth across the half-semitone line.
        const int note = s.note >= 0 && std::fabs(midi - static_cast<float>(s.note)) < 0.75f
                             ? s.note
                             : static_cast<int>(std::lround(midi));
        if (note != s.candidateNote) {
            s.candidateNote = note;
            s.candidateSeconds = dt;  // this frame already heard dt of it
        } else {
            s.candidateSeconds += dt;
        }
        // A leap must hold longer than a step (3× at an octave): melodies mostly move by steps, and a
        // brief leap is far more often the tracker catching another instrument for a moment.
        const float leap = s.note >= 0 ? std::fabs(static_cast<float>(note - s.note)) : 0.0f;
        const float hold = t.noteHold * (1.0f + std::max(0.0f, leap - 2.0f) / 5.0f);
        if (s.candidateSeconds >= hold && note != s.note) {
            const bool first = s.note < 0;
            if (!first) s.interval = std::clamp(static_cast<float>(note - s.note) / 12.0f, -1.0f, 1.0f);
            s.note = note;
            s.meanMidi = midi;
            out.noteChange = std::clamp(confidence, 0.05f, 1.0f);
            if (!first && s.sinceAttack > 0.12f) out.legato = out.noteChange;
            s.runRate += 1.0f / kRunTau;
            s.easedTarget[3] = nextRandom();
        } else if (note == s.note && levelJump && s.sinceReattack > 0.1f) {
            out.reattack = std::clamp(confidence, 0.05f, 1.0f);  // same note, struck again
            s.sinceReattack = 0.0f;
        }
        // Vibrato: the wobble around the held note's own centre (150 ms), half a semitone reads 1.
        if (note == s.note) {
            s.meanMidi = follow(s.meanMidi, midi, 0.15f, dt);
            s.vibrato = follow(s.vibrato, std::fabs(midi - s.meanMidi) / 0.5f, 0.15f, dt);
        }
    } else {
        s.lostSeconds += dt;
        s.glide = follow(s.glide, 0.0f, 0.1f, dt);
        s.vibrato = follow(s.vibrato, 0.0f, 0.15f, dt);
        if (s.lostSeconds > 0.15f) {
            s.note = -1;
            s.candidateNote = -1;
        }
    }
    out.pitchClass = s.pitchClass;
    out.pitchHeight = s.pitchHeight;
    out.interval = s.interval;
    out.glide = clamp01(s.glide / 24.0f);
    out.vibrato = clamp01(s.vibrato);
    out.evenness = s.evenness;
    out.runDensity = clamp01(s.runRate / 12.0f);
}

void SoundEngine::clocks(float dt, GeodeSoundFrame& out) {
    State& s = state_;
    if (out.kick > 0.0f || out.snare > 0.0f) s.hitCount += tuning_.speed;
    if (out.noteChange > 0.0f) s.noteCount += tuning_.speed;
    s.hitTime = follow(s.hitTime, s.hitCount, 0.05f, dt);
    s.noteTime = follow(s.noteTime, s.noteCount, 0.05f, dt);
    // Wrap the count and the clock together so the clock never runs backwards across the seam.
    if (s.hitCount >= kCountWrap && s.hitTime >= kCountWrap) {
        s.hitCount -= kCountWrap;
        s.hitTime -= kCountWrap;
    }
    if (s.noteCount >= kCountWrap && s.noteTime >= kCountWrap) {
        s.noteCount -= kCountWrap;
        s.noteTime -= kCountWrap;
    }
    out.hitTime = s.hitTime;
    out.noteTime = s.noteTime;
    for (int i = 0; i < 4; i++) s.eased[i] = follow(s.eased[i], s.easedTarget[i], kEase, dt);
    out.kickToggle = s.eased[0];
    out.snareToggle = s.eased[1];
    out.kickRandom = s.eased[2];
    out.noteRandom = s.eased[3];
}

void SoundEngine::musical(float dt, bool warm, bool silent, GeodeSoundFrame& out) {
    State& s = state_;
    // Onset kinds: the rhythm's per-band change, as relative levels like flux.
    const std::array<float, 3> bandFlux = rhythm_.takeBandFlux();
    float* fluxOut[3] = {&out.fluxLow, &out.fluxMid, &out.fluxHigh};
    for (int b = 0; b < 3; b++) {
        s.bandFlux[b].step(bandFlux[b], dt, warm, silent);
        *fluxOut[b] = s.bandFlux[b].ratio();
    }
    // High-frequency content (Masri): energy weighted by bin, so a cymbal or a click outweighs a held
    // chord of the same loudness.
    double hfc = 0.0;
    for (int k = fluxBins_.from; k < fluxBins_.to; k++) hfc += static_cast<double>(k) * mag_[k] * mag_[k];
    s.hfc.step(static_cast<float>(hfc), dt, warm, silent);
    out.hfc = s.hfc.ratio();

    harmony_.step(pitchMag_.data(), dt, silent, out);
    // A chord change says where the bar starts only when there are chords: on drums alone the chroma
    // reads spill, and its "changes" would push the downbeat around.
    if (out.harmonicChange > 0.0f) rhythm_.harmonyAccent(out.harmonicChange * harmony_.tonality());

    Form::Input in{};
    for (int i = 0; i < GEODE_SOUND_EQ_BANDS; i++) {
        const float db = 20.0f * std::log10(std::max(eqSum_[i], 1e-9f) / kEqReference);
        in.eq[i] = clamp01((db + 60.0f) / 60.0f);
    }
    in.centroid = out.centroid;
    in.flatness = out.flatness;
    in.chroma = out.chroma;
    in.loudnessDb = 20.0f * std::log10(std::max(out.rms, 1e-6f));
    const float all = sliceNow_[kAll];
    in.bassShare = all > 1e-9f ? clamp01(sliceNow_[kLow] * sliceNow_[kLow] / (all * all)) : 0.0f;
    in.events = (out.onset > 0.0f ? 1.0f : 0.0f) + (out.snare > 0.0f ? 1.0f : 0.0f) + (out.hat > 0.0f ? 1.0f : 0.0f);
    in.silent = silent;
    const Rhythm::Tick* ticks = nullptr;
    const int count = rhythm_.ticks(ticks);
    form_.step(in, ticks, count, dt, rhythm_, out);
    rhythm_.read(0, out.hitTime, out);  // the hop's own instant; step() moves the phases to the frame's
    rhythm_.clearFrame();
    // What the tracker heard behind the closed gate only for the automatic gain (a quiet song finding its beat, a voice
    // it may lock on) fires no beat until the gate has opened on that lock: the picture hears nothing there, as without
    // the gain. A lock heard through the open gate ticks on behind it as it always has.
    if (!rhythm_.locked()) autoLockHeard_ = false;
    else if (!silent) autoLockHeard_ = true;
    if (silent && autoGainOn_ && !autoLockHeard_) out.beat = out.downbeat = out.phrase = 0.0f;
}

// Absolute loudness and the drive. The meter has already stepped this hop (feed); here its readings join the
// frame, and the texture (onset and hit density, the beat) makes the drive: how MUCH the music is, from
// fixed scales only. A closed gate is no drive and no density.
void SoundEngine::absolute(float dt, GeodeSoundFrame& out) {
    State& s = state_;
    const bool open = meter_.open();
    out.loudnessM = meter_.momentary();
    out.loudnessS = meter_.shortTerm();
    const float decay = std::exp(-dt / kRateTau);
    const float hits = (out.kick > 0.0f ? 1.0f : 0.0f) + (out.snare > 0.0f ? 1.0f : 0.0f);
    // An onset counts by how clear it is (its strength is flux over twice the threshold: half is a bare pass, 1 a clear hit),
    // so the flutter of beating partials in a pad does not read as a busy passage.
    const float clear = clamp01((out.onset - 0.5f) * 2.0f);
    s.onsetRate = s.onsetRate * decay + (open ? clear / kRateTau : 0.0f);
    s.hitRate = s.hitRate * decay + (open ? hits / kRateTau : 0.0f);
    out.busy = clamp01(0.5f * clamp01(s.onsetRate / kBusyOnsetsPerSecond) + 0.25f * clamp01(s.hitRate / kBusyHitsPerSecond) +
                       0.25f * clamp01((out.beatConf - 0.35f) / 0.5f));  // the tracker counts as locked above ~0.35
    const float raw = open ? out.loudnessS * (kDriveBase + kDriveBusy * out.busy) : 0.0f;
    s.drive = lag(s.drive, raw, kDriveRise, kDriveFall, dt);
    out.drive = clamp01(s.drive);
    // How far the loudness has just risen (the meter's trend), eased: a build or a drop reads as more than the
    // steady level, a fade as less. Intensity is the drive with that rise on top.
    s.rise = follow(s.rise, open ? meter_.trend() : 0.0f, 1.0f, dt);
    out.intensity = clamp01(0.75f * out.drive + 0.25f * s.rise);
}

void SoundEngine::reset() {
    meter_.reset();
    resetAutoGain();
    rhythm_.reset();
    harmony_.reset();
    form_.reset();
    hopFill_ = 0;
    std::fill(ringL_.begin(), ringL_.end(), 0.0f);
    std::fill(ringR_.begin(), ringR_.end(), 0.0f);
    writePos_ = 0;
    written_ = 0;
    fresh_ = false;
    starvedSeconds_ = 0.0f;
    starved_ = false;
    std::fill(prevLogMag_.begin(), prevLogMag_.end(), 0.0f);
    fluxHead_ = 0;
    fluxCount_ = 0;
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
    sliceNow_ = {};
    punchNow_ = {};
    punchAt_ = {};
    state_ = State{};
    if (detailer_ != nullptr) detailer_->clear();
}

}  // namespace geode::sound
