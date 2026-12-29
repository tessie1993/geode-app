#pragma once
#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <optional>

#include "viz/director/Director.hpp"
#include "viz/director/DirectorReach.hpp"
#include "viz/director/SongMap.hpp"

namespace geode::signal {

// The process-wide values the scene params resolver reads (GLOSSARY "Engine settings"). A renderer latches
// one copy per frame (SettingsLatch), and the same copy re-tunes its sound engine, so nothing changes
// mid-frame.
struct EngineSettings {
    viz::DirectorConfig director{};   // the auto-director's amount and play seed
    // The Auto Director's settings (viz/director/DirectorTuning), shared and never edited in place. Null directs by
    // the defaults.
    std::shared_ptr<const viz::director::Tuning> directorTuning;
    viz::director::Reach reach = viz::director::Reach::Look;  // how far the director reaches past its look
    // The song as analysed ahead (viz/director/SongMap) and where in it this frame is, in ms; null and -1 for none.
    // The director drives only with one: director.amount is 0 without.
    viz::songmap::MapPtr songMap;
    double songMs = -1.0;
    bool reducedMotion = false;       // the system's reduced motion, applied by the clamp
};

// The process globals as they are now (director::global, its tuning and its reach), as a live surface reads them.
// reducedMotion is the renderer's own and is left at its default here.
EngineSettings globalSettings();

// An export's settings (#350), taken once when it is prepared: the director's reach and settings as they are now; the
// director from the user's switch, `entitled` (Pro or the trial) and `durationMs` (director::forExport, never the live
// amount, which the live free taste may have cut).
EngineSettings exportSettings(bool entitled, long long durationMs);

// What a renderer reads each frame: the process globals live, or, once pinned (an export), the one copy
// pinned at prepare, so live edits to the director never reach a render in progress (#350). GL-free, so the rule is
// host-tested (core/tests/resolver_test).
class SettingsLatch {
public:
    // Pins exportSettings(entitled, durationMs) for the rest of this latch's life. Any thread.
    void pinForExport(bool entitled, long long durationMs);
    bool pinned() const;
    // The pinned export's song: its map (null: the director stays out) and where in it the export starts. Before the
    // first frame; nothing on a latch that is not pinned. Any thread.
    void pinSong(viz::songmap::MapPtr map, long long startMs);
    // Another play of the same song: the pinned director decides from `seed` instead of the live play's. As pinSong.
    void pinSeed(std::uint64_t seed);
    // The rest of a pinned export's settings, changed between two frames as they were live (output/Take). As pinSong.
    void editPin(const std::function<void(EngineSettings&)>& edit);
    // Whether a pinned export's director is on, so its song is worth analysing. Any thread.
    bool pinnedDirector() const;
    // The director's play seed as the renderer sees it now: the pinned one, else the live one. Any thread.
    std::uint64_t directorSeed() const;
    // This frame's settings. Live: the globals now. Pinned: the pinned copy. `reducedMotion` is the renderer's own and is applied either way. The stepping thread only.
    // `exportSeconds`: how far into its range a pinned export's frame is; a live latch asks the player instead.
    EngineSettings latch(bool reducedMotion, double exportSeconds = 0.0);

private:
    mutable std::mutex lock_;
    std::optional<EngineSettings> pin_;  // guarded by lock_; its songMs is where the export starts
};

}  // namespace geode::signal
