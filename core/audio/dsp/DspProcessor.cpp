#include "audio/dsp/DspProcessor.hpp"

#include <algorithm>
#include <cmath>

#include "audio/dsp/FxRanges.hpp"

namespace geode::audio {

bool DspProcessor::runs(int encoding, int channels) {
    return (encoding == kEncodingPcm16 || encoding == kEncodingFloat) && channels >= 1 && channels <= Equalizer::kMaxChannels;
}

bool DspProcessor::configure(int sampleRate, int channels) {
    const bool runs = sampleRate > 0 && channels >= 1 && channels <= Equalizer::kMaxChannels;
    DspChain* target = nullptr;
    if (runs) {
        std::lock_guard<std::mutex> lock(mutex_);
        const auto hit = std::find_if(chains_.begin(), chains_.end(), [&](const std::unique_ptr<DspChain>& chain) {
            return chain->sampleRate() == sampleRate && chain->channels() == channels;
        });
        if (hit != chains_.end()) {
            // Most recently configured last, so the front is the one to evict.
            std::rotate(hit, hit + 1, chains_.end());
            target = chains_.back().get();
        } else {
            // The live chain may still drain through process() until the next flush(); every other chain is
            // idle (an unflushed staged one is replaced by this call), and the setters hold mutex_ too.
            const DspChain* live = live_.load(std::memory_order_acquire);
            for (auto it = chains_.begin(); chains_.size() >= kMaxChains && it != chains_.end();) {
                it = it->get() == live ? it + 1 : chains_.erase(it);
            }
            // Built here, on the playback thread at configure time, never in process().
            chains_.push_back(std::make_unique<DspChain>(sampleRate, channels));
            target = chains_.back().get();
            applyTo(*target, settings_);
        }
    }
    // The old chain stays live: the old format may still drain through process() until flush().
    pending_ = target;
    staged_ = true;
    return runs;
}

void DspProcessor::flush() {
    bitPerfectLive_.store(bitPerfectWanted_.load(std::memory_order_acquire), std::memory_order_release);
    if (staged_) {
        live_.store(pending_, std::memory_order_release);
        pending_ = nullptr;
        staged_ = false;
    }
    if (DspChain* chain = live_.load(std::memory_order_acquire)) chain->reset();
}

DspChain* DspProcessor::runnable(int channels) const {
    // Bit-perfect skips the chain whole: gain, ramps, equalizer and crossfeed alike. The chain's own
    // state stands still meanwhile and is reset at the flush that ends bit-perfect.
    if (bitPerfectLive_.load(std::memory_order_acquire)) return nullptr;
    DspChain* chain = live_.load(std::memory_order_acquire);
    if (!chain || channels <= 0 || chain->channels() != channels) return nullptr;
    return chain;
}

size_t DspProcessor::runFloat(DspChain& chain, float* interleaved, size_t frames, bool limit) {
    gain_.process(interleaved, frames, chain.channels(), chain.sampleRate());
    chain.process(interleaved, frames);
    return limit ? chain.limit(interleaved, frames, gain_.boosting()) : frames;
}

namespace {
constexpr float kFullScale16 = 32768.0f;
// A stack chunk instead of a heap scratch: the playback thread never allocates. The chain keeps its state
// across chunks, so chunking does not change the output.
constexpr size_t kChunkFloats = 1024;

void toPcm16(const float* in, size_t samples, int16_t* out) {
    for (size_t i = 0; i < samples; ++i) {
        // Clamped to [-1, 1] first (a NaN to silence), so the scaled value always fits an int32; +1.0 is
        // the one value past int16 and clips to 32767.
        const float v = in[i];
        const float c = std::isnan(v) ? 0.0f : std::clamp(v, -1.0f, 1.0f);
        const auto s = static_cast<int32_t>(c * kFullScale16);
        out[i] = static_cast<int16_t>(std::clamp<int32_t>(s, INT16_MIN, INT16_MAX));
    }
}
}  // namespace

size_t DspProcessor::runPcm16(DspChain& chain, int16_t* interleaved, size_t frames, bool limit) {
    const auto ch = static_cast<size_t>(chain.channels());
    float chunk[kChunkFloats];
    const size_t chunkFrames = kChunkFloats / ch;
    size_t passed = 0;  // never ahead of `done`, so no input is written over before it is read
    for (size_t done = 0; done < frames;) {
        const size_t n = std::min(chunkFrames, frames - done);
        const int16_t* pcm = interleaved + done * ch;
        for (size_t i = 0; i < n * ch; ++i) chunk[i] = static_cast<float>(pcm[i]) / kFullScale16;
        const size_t out = runFloat(chain, chunk, n, limit);
        toPcm16(chunk, out * ch, interleaved + passed * ch);
        passed += out;
        done += n;
    }
    return passed;
}

void DspProcessor::process(float* interleaved, size_t capacityFloats, size_t frames, int channels) {
    DspChain* chain = runnable(channels);
    if (!chain || !interleaved) return;
    frames = std::min(frames, capacityFloats / static_cast<size_t>(channels));
    if (frames > 0) runFloat(*chain, interleaved, frames, false);
}

void DspProcessor::processPcm16(int16_t* interleaved, size_t capacitySamples, size_t frames, int channels) {
    DspChain* chain = runnable(channels);
    if (!chain || !interleaved) return;
    runPcm16(*chain, interleaved, std::min(frames, capacitySamples / static_cast<size_t>(channels)), false);
}

namespace {
size_t sampleBytes(int encoding) {
    if (encoding == DspProcessor::kEncodingPcm16) return sizeof(int16_t);
    if (encoding == DspProcessor::kEncodingFloat) return sizeof(float);
    return 0;
}
}  // namespace

size_t DspProcessor::wholeFrameBytes(size_t bytes, int encoding, int channels) {
    const size_t frame = channels > 0 ? sampleBytes(encoding) * static_cast<size_t>(channels) : 0;
    return frame == 0 ? bytes : bytes / frame * frame;
}

size_t DspProcessor::processBytes(void* pcm, size_t capacityBytes, size_t bytes, int encoding, int channels) {
    const size_t whole = wholeFrameBytes(std::min(bytes, capacityBytes), encoding, channels);
    const size_t sample = sampleBytes(encoding);
    if (!pcm || sample == 0 || channels <= 0 || whole == 0) return whole;
    const size_t frames = whole / (sample * static_cast<size_t>(channels));
    if (encoding == kEncodingFloat) {
        process(static_cast<float*>(pcm), capacityBytes / sizeof(float), frames, channels);
    } else {
        processPcm16(static_cast<int16_t*>(pcm), capacityBytes / sizeof(int16_t), frames, channels);
    }
    return whole;
}

size_t DspProcessor::streamBytes(void* pcm, size_t capacityBytes, size_t bytes, int encoding, int channels) {
    const size_t whole = wholeFrameBytes(std::min(bytes, capacityBytes), encoding, channels);
    const size_t sample = sampleBytes(encoding);
    DspChain* chain = runnable(channels);
    if (!pcm || sample == 0 || !chain || whole == 0) return whole;
    const size_t frame = sample * static_cast<size_t>(channels);
    const size_t passed = encoding == kEncodingFloat ? runFloat(*chain, static_cast<float*>(pcm), whole / frame, true)
                                                     : runPcm16(*chain, static_cast<int16_t*>(pcm), whole / frame, true);
    return passed * frame;
}

size_t DspProcessor::heldBytes(int encoding) const {
    const DspChain* chain = live_.load(std::memory_order_acquire);
    return chain ? chain->limiter().heldFrames() * sampleBytes(encoding) * static_cast<size_t>(chain->channels()) : 0;
}

size_t DspProcessor::drainBytes(void* pcm, size_t capacityBytes, int encoding) {
    DspChain* chain = live_.load(std::memory_order_acquire);
    const size_t sample = sampleBytes(encoding);
    if (!chain || !pcm || sample == 0) return 0;
    const auto ch = static_cast<size_t>(chain->channels());
    const size_t frames = capacityBytes / (sample * ch);
    if (encoding == kEncodingFloat) return chain->limiter().drain(static_cast<float*>(pcm), frames) * sample * ch;
    auto* out = static_cast<int16_t*>(pcm);
    float chunk[kChunkFloats];
    size_t done = 0;
    while (const size_t n = chain->limiter().drain(chunk, std::min(kChunkFloats / ch, frames - done))) {
        toPcm16(chunk, n * ch, out + done * ch);
        done += n;
    }
    return done * sample * ch;
}

void DspProcessor::setBitPerfect(bool on) {
    bitPerfectWanted_.store(on, std::memory_order_release);
}

bool DspProcessor::bitPerfectLive() const {
    return bitPerfectLive_.load(std::memory_order_acquire);
}

int DspProcessor::liveChannels() const {
    const DspChain* chain = live_.load(std::memory_order_acquire);
    return chain ? chain->channels() : 0;
}

int DspProcessor::liveSampleRate() const {
    const DspChain* chain = live_.load(std::memory_order_acquire);
    return chain ? chain->sampleRate() : 0;
}

size_t DspProcessor::chainCount() {
    std::lock_guard<std::mutex> lock(mutex_);
    return chains_.size();
}

void DspProcessor::applyTo(DspChain& chain, const Settings& s) {
    chain.equalizer().setEnabled(s.enabled);
    for (int band = 0; band < Equalizer::kBands; ++band) chain.equalizer().setBand(band, s.bandsMb[static_cast<size_t>(band)]);
    chain.equalizer().setBassBoost(s.bassBoost);
    chain.loudness().setTargetDb(static_cast<float>(s.loudnessMb) / 100.0f);
    chain.crossfeed().setEnabled(s.crossfeed);
}

// Every chain hears every setting, live, staged or idle, so a chain that goes live at a later flush()
// already plays with the newest settings.
template <typename F>
void DspProcessor::forEachChain(F&& f) {
    for (auto& chain : chains_) f(*chain);
}

void DspProcessor::setEnabled(bool enabled) {
    std::lock_guard<std::mutex> lock(mutex_);
    settings_.enabled = enabled;
    forEachChain([&](DspChain& c) { c.equalizer().setEnabled(enabled); });
}

void DspProcessor::setBand(int band, int millibels) {
    if (band < 0 || band >= Equalizer::kBands) return;
    std::lock_guard<std::mutex> lock(mutex_);
    settings_.bandsMb[static_cast<size_t>(band)] = millibels;
    forEachChain([&](DspChain& c) { c.equalizer().setBand(band, millibels); });
}

void DspProcessor::setBassBoost(int permille) {
    std::lock_guard<std::mutex> lock(mutex_);
    settings_.bassBoost = permille;
    forEachChain([&](DspChain& c) { c.equalizer().setBassBoost(permille); });
}

void DspProcessor::setLoudnessMb(int millibels) {
    const int clamped = fx::clamp(fx::kLoudness, millibels);
    std::lock_guard<std::mutex> lock(mutex_);
    settings_.loudnessMb = clamped;
    forEachChain([&](DspChain& c) { c.loudness().setTargetDb(static_cast<float>(clamped) / 100.0f); });
}

void DspProcessor::setCrossfeed(bool enabled) {
    std::lock_guard<std::mutex> lock(mutex_);
    settings_.crossfeed = enabled;
    forEachChain([&](DspChain& c) { c.crossfeed().setEnabled(enabled); });
}

}  // namespace geode::audio
