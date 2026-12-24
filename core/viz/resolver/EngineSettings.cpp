#include "viz/resolver/EngineSettings.hpp"

#include <algorithm>
#include <utility>

#include "sound/PlayerSignals.hpp"
#include "viz/modulation/Reactions.hpp"
#include "viz/panel/CustomizeMap.hpp"

namespace geode::signal {

namespace {

// The song playing now, when it is the app's own player that is heard. Another app's audio, or the mic with the
// player stopped, is no analysed song, whatever track the player still holds.
void hearLiveSong(EngineSettings& s, viz::songmap::Now now) {
    namespace player = sound::player;
    const bool micAlone = !now.playing && player::micSource() != player::GainSource::kNone;
    if (!now.map || now.ms < 0.0 || !player::playerIsSource() || micAlone) return;
    s.songMap = std::move(now.map);
    s.songMs = now.ms;
}

}  // namespace

EngineSettings globalSettings() {
    EngineSettings s;
    s.bank = viz::macrobank::global();
    s.director = viz::director::global();
    s.directorTuning = viz::director::tuning();
    s.reach = viz::director::reach();
    s.kept = viz::director::kept();
    s.palettes = viz::palette::global();
    s.handMask = viz::hand::global();
    hearLiveSong(s, viz::songmap::live());
    return s;
}

EngineSettings exportSettings(bool entitled, long long durationMs) {
    EngineSettings s = globalSettings();
    // The live song is not the export's: pinSong names that.
    s.songMap = nullptr;
    s.songMs = -1.0;
    s.director = viz::director::forExport(viz::director::switchOn(), s.director.seed, entitled, durationMs);
    return s;
}

std::uint32_t SettingsLatch::pinForExport(bool entitled, long long durationMs) {
    const EngineSettings s = exportSettings(entitled, durationMs);
    std::lock_guard<std::mutex> guard(lock_);
    pin_ = s;
    return s.handMask;
}

bool SettingsLatch::pinned() const {
    std::lock_guard<std::mutex> guard(lock_);
    return pin_.has_value();
}

void SettingsLatch::pinSong(viz::songmap::MapPtr map, long long startMs) {
    std::lock_guard<std::mutex> guard(lock_);
    if (!pin_) return;
    pin_->songMs = map ? static_cast<double>(std::max(0LL, startMs)) : -1.0;
    pin_->songMap = std::move(map);
}

void SettingsLatch::pinSeed(std::uint64_t seed) {
    std::lock_guard<std::mutex> guard(lock_);
    if (pin_) pin_->director.seed = seed;
}

void SettingsLatch::editPin(const std::function<void(EngineSettings&)>& edit) {
    std::lock_guard<std::mutex> guard(lock_);
    if (pin_) edit(*pin_);
}

bool SettingsLatch::pinnedDirector() const {
    std::lock_guard<std::mutex> guard(lock_);
    return pin_ && pin_->director.amount > 0.0f;
}

std::uint64_t SettingsLatch::directorSeed() const {
    std::lock_guard<std::mutex> guard(lock_);
    return pin_ ? pin_->director.seed : viz::director::global().seed;
}

std::uint32_t SettingsLatch::handMask() const {
    std::lock_guard<std::mutex> guard(lock_);
    return pin_ ? pin_->handMask : viz::hand::global();
}

// The globals as they are now, but for a store the shell is editing this very moment: that one keeps the value the last
// frame had, and the next frame reads the edit. The first frame has none to keep, and reads them all.
const EngineSettings& SettingsLatch::live() {
    if (!live_) {
        live_ = globalSettings();
        song_.live();
        return *live_;
    }
    EngineSettings& s = *live_;
    viz::macrobank::tryGlobal(s.bank);
    viz::director::tryTuning(s.directorTuning);
    viz::customize::tryKept(s.kept);
    viz::palette::tryGlobal(s.palettes);
    s.director = viz::director::global();
    s.reach = viz::director::reach();
    s.handMask = viz::hand::global();
    s.songMap = nullptr;
    s.songMs = -1.0;
    hearLiveSong(s, song_.live());
    return s;
}

EngineSettings SettingsLatch::latch(bool reducedMotion, double exportSeconds) {
    std::optional<EngineSettings> pinned;
    {
        std::lock_guard<std::mutex> guard(lock_);
        pinned = pin_;
    }
    EngineSettings s;
    if (pinned) {
        s = *pinned;
        if (s.songMap) s.songMs += 1000.0 * std::max(0.0, exportSeconds);
    } else {
        s = live();
    }
    // The Auto Director works from an analysed track only (viz/director/SongMap).
    if (!s.songMap || s.songMap->sections.empty()) s.director.amount = 0.0f;
    s.reducedMotion = reducedMotion;
    return s;
}

}  // namespace geode::signal
