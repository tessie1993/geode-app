// Host test of the DNA dealt for the music (R4b, viz/modulation/ReactionDna's dealStyleDna and MusicWatch, the
// Centred reading and the hand-over in viz/modulation/Reactions, the re-deal in viz/resolver/Resolver):
//
//   a new song deals again, deterministically, differently per song, and the style keeps its pulse;
//   a section is a variation of the song's deal, not a new deal, and its depth follows the song part within the caps;
//   Reduced Motion stays calm; the grid layer moves with a locked beat and rests while none is;
//   a re-deal glides; the user's own list is never dealt; two resolvers fed the same take deal and draw alike.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <memory>
#include <set>
#include <string>
#include <vector>

#include "viz/modulation/ReactionDna.hpp"
#include "viz/modulation/VisualSafety.hpp"
#include "viz/resolver/Resolver.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"

using namespace geode::viz;
using geode::signal::EngineSettings;
using geode::signal::Resolver;
using geode::signal::StyleContext;
using S = ReactSource;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

constexpr float kDt = 1.0f / 60.0f;
constexpr float kBpm = 128.0f;

const char* const kStyles[] = {"kifs", "chrome_nebula", "fluid", "shard_burst", "arbor_grove", "gyroid_cavern", "kaleido", "fold_lace", "julia", "tunnel"};

StyleTraits traitsOf(const std::string& id) { return catalogueTraits(id); }

bool sameRoute(const ReactRoute& a, const ReactRoute& b) {
    return a.enabled == b.enabled && a.source == b.source && a.target == b.target && a.mode == b.mode && a.amount == b.amount &&
           a.curve == b.curve && a.attackSeconds == b.attackSeconds && a.releaseSeconds == b.releaseSeconds;
}

bool sameDna(const StyleDna& a, const StyleDna& b) {
    if (a.count != b.count || a.lead != b.lead || a.second != b.second) return false;
    for (int i = 0; i < a.count; ++i) {
        if (!sameRoute(a.routes[static_cast<size_t>(i)], b.routes[static_cast<size_t>(i)])) return false;
    }
    return true;
}

bool isGridSource(ReactSource s) { return s >= S::BeatSin1 && s <= S::BarSin; }

int gridRoutes(const StyleDna& d) {
    int n = 0;
    for (int i = 0; i < d.count; ++i) n += isGridSource(d.routes[static_cast<size_t>(i)].source) ? 1 : 0;
    return n;
}

bool colourTarget(LfoTarget t) { return t == LfoTarget::ColorShift || t == LfoTarget::PaletteMix || t == LfoTarget::Temperature; }

MusicCue song(std::uint32_t key, int section = -1, int state = -1, bool returning = false, bool rm = false) {
    MusicCue c;
    c.song = key;
    c.section = section;
    c.state = state;
    c.returning = returning;
    c.reducedMotion = rm;
    return c;
}

// Every route the deal moved lands on a target the style shows: no turn on a style that holds still, no shader target
// elsewhere. (A target the style's own DNA dealt stays where it was dealt.)
bool reachesStyle(const StyleDna& d, const StyleDna& base, const std::string& id, const StyleTraits& t) {
    for (int i = 0; i < d.count; ++i) {
        const ReactRoute& r = d.routes[static_cast<size_t>(i)];
        if (!r.enabled) return false;
        if (i < base.count && r.target == base.routes[static_cast<size_t>(i)].target) continue;
        if (!targetReaches(r.target, id)) return false;
        if ((r.target == LfoTarget::Morph || r.target == LfoTarget::PaletteMix) && !t.shaderLook) return false;
        if ((r.target == LfoTarget::Rotation || r.target == LfoTarget::CamRoll) && t.spinRate == 0.0f) return false;
        if (std::fabs(r.amount) > 2.0f) return false;
    }
    return true;
}

// ── A new song ─────────────────────────────────────────────────────────────────────────────────────────

void testSongDeal() {
    for (const char* name : kStyles) {
        const std::string id = name;
        const StyleTraits t = traitsOf(id);
        for (int seed : {0, 3, 41}) {
            const StyleDna base = buildStyleDna(id, seed, t);
            check(base.pulse >= 2 && base.pulse <= base.count, "the DNA marks its pulse");

            // Song 0 is the style's own DNA (plus the grid layer).
            const StyleDna own = dealStyleDna(id, seed, t, song(0));
            bool prefix = own.count >= base.count;
            for (int i = 0; prefix && i < base.count; ++i) prefix = sameRoute(own.routes[static_cast<size_t>(i)], base.routes[static_cast<size_t>(i)]);
            check(prefix, "song 0 deals the style's own DNA first");

            std::vector<StyleDna> deals;
            for (std::uint32_t k = 1; k <= 8; ++k) {
                const std::uint32_t key = MusicWatch::songKey(0x1234ull + static_cast<std::uint64_t>(seed), static_cast<int>(k));
                const StyleDna a = dealStyleDna(id, seed, t, song(key));
                const StyleDna b = dealStyleDna(id, seed, t, song(key));
                check(sameDna(a, b), "the same style, seed and song deal the same routes");
                check(a.lead == base.lead && a.second == base.second, "a song keeps the style's personalities");
                check(a.pulse == base.pulse, "and its pulse's size");
                bool pulseKept = true;
                for (int i = 0; i < base.pulse; ++i) {
                    pulseKept = pulseKept && a.routes[static_cast<size_t>(i)].target == base.routes[static_cast<size_t>(i)].target &&
                                a.routes[static_cast<size_t>(i)].mode == base.routes[static_cast<size_t>(i)].mode;
                }
                check(pulseKept, "a song never re-points the pulse");
                const ReactSource kick = a.routes[0].source;
                check(kick == S::Kick || kick == S::Kick2 || kick == S::Kick4 || kick == S::KickEnv, "the kick side still hears a kick");
                check(reachesStyle(a, base, id, t), "every dealt route reaches the style, within the route's range");
                check(a.count <= StyleDna::kDnaRoutes - 1, "a deal leaves the last slot free");
                int moved = 0;
                int heard = 0;
                for (int i = 0; i < base.count; ++i) {
                    moved += a.routes[static_cast<size_t>(i)].target != base.routes[static_cast<size_t>(i)].target ? 1 : 0;
                    heard += a.routes[static_cast<size_t>(i)].source != base.routes[static_cast<size_t>(i)].source ? 1 : 0;
                }
                check(moved <= 2, "a song moves a target or two at most");
                check(a.count - gridRoutes(a) == base.count, "a song keeps every layer of the DNA");
                deals.push_back(a);
                (void)heard;
            }
            int distinct = 0;
            for (size_t i = 0; i < deals.size(); ++i) {
                bool unique = true;
                for (size_t j = 0; j < i; ++j) unique = unique && !sameDna(deals[i], deals[j]);
                distinct += unique ? 1 : 0;
            }
            check(distinct == static_cast<int>(deals.size()), "different songs deal differently");
        }
    }
}

// ── A section ──────────────────────────────────────────────────────────────────────────────────────────

void testSectionVariation() {
    int variedSources = 0;
    for (const char* name : kStyles) {
        const std::string id = name;
        const StyleTraits t = traitsOf(id);
        const std::uint32_t key = MusicWatch::songKey(77, 1);
        const StyleDna songDeal = dealStyleDna(id, 5, t, song(key));
        for (int section = 0; section < 8; ++section) {
            const StyleDna v = dealStyleDna(id, 5, t, song(key, section, GEODE_SECTION_VERSE));
            check(sameDna(v, dealStyleDna(id, 5, t, song(key, section, GEODE_SECTION_VERSE))), "a section deals the same each time");
            check(v.count == songDeal.count && v.lead == songDeal.lead, "a section varies the song's deal, keeping its layers");
            int moved = 0;
            int heard = 0;
            for (int i = 0; i < v.count; ++i) {
                const ReactRoute& a = v.routes[static_cast<size_t>(i)];
                const ReactRoute& b = songDeal.routes[static_cast<size_t>(i)];
                moved += a.target != b.target ? 1 : 0;
                heard += a.source != b.source ? 1 : 0;
                if (i < songDeal.pulse) check(a.target == b.target, "a section never re-points the pulse");
            }
            check(moved <= 1 && heard <= 1, "a section is a variation (one source, one target at most), not a new deal");
            variedSources += heard;
            check(reachesStyle(v, buildStyleDna(id, 5, t), id, t), "a varied route still reaches the style");
        }
        // A chorus that comes back looks as it did: the same routes, deeper.
        const StyleDna first = dealStyleDna(id, 5, t, song(key, 2, GEODE_SECTION_VERSE));
        const StyleDna back = dealStyleDna(id, 5, t, song(key, 2, GEODE_SECTION_VERSE, true));
        bool same = first.count == back.count;
        for (int i = 0; same && i < first.count; ++i) {
            same = first.routes[static_cast<size_t>(i)].source == back.routes[static_cast<size_t>(i)].source &&
                   first.routes[static_cast<size_t>(i)].target == back.routes[static_cast<size_t>(i)].target;
        }
        check(same, "a returning section hears and moves what it did");
        bool differs = false;
        for (int s2 = 1; s2 < 8 && !differs; ++s2) differs = !sameDna(dealStyleDna(id, 5, t, song(key, 0, GEODE_SECTION_VERSE)),
                                                                     dealStyleDna(id, 5, t, song(key, s2, GEODE_SECTION_VERSE)));
        check(differs, "another section looks different");
    }
    check(variedSources > 0, "some sections hear another source");
}

void testDepthFollowsSection() {
    check(sectionDepth(GEODE_SECTION_DROP, false) > sectionDepth(GEODE_SECTION_VERSE, false), "a drop goes deeper than a verse");
    check(sectionDepth(GEODE_SECTION_VERSE, true) > sectionDepth(GEODE_SECTION_VERSE, false), "a returning chorus goes deeper");
    check(sectionDepth(GEODE_SECTION_BREAKDOWN, false) < sectionDepth(GEODE_SECTION_VERSE, false), "a breakdown is gentler");
    check(sectionDepth(GEODE_SECTION_INTRO, false) < 1.0f && sectionDepth(GEODE_SECTION_OUTRO, false) < 1.0f, "so are an intro and an outro");
    check(sectionDepth(-1, false) == 1.0f && sectionDepth(GEODE_SECTION_VERSE, false) == 1.0f, "a verse or no part keeps the depth");

    for (const char* name : kStyles) {
        const std::string id = name;
        const StyleTraits t = traitsOf(id);
        const std::uint32_t key = MusicWatch::songKey(9, 2);
        const StyleDna verse = dealStyleDna(id, 1, t, song(key, 3, GEODE_SECTION_VERSE));
        const StyleDna drop = dealStyleDna(id, 1, t, song(key, 3, GEODE_SECTION_DROP));
        const StyleDna calm = dealStyleDna(id, 1, t, song(key, 3, GEODE_SECTION_BREAKDOWN));
        check(drop.count == verse.count && calm.count == verse.count, "the part scales the same routes");
        int deeper = 0;
        for (int i = 0; i < verse.count; ++i) {
            const ReactRoute& v = verse.routes[static_cast<size_t>(i)];
            const float d = std::fabs(drop.routes[static_cast<size_t>(i)].amount);
            const float c = std::fabs(calm.routes[static_cast<size_t>(i)].amount);
            const float a = std::fabs(v.amount);
            check(d <= 2.0f, "no depth leaves the route's range");
            if (colourTarget(v.target) || v.mode == ReactMode::Toggle) {
                check(d == a && c == a, "colour and toggles keep their depth");
            } else if (isLuminanceTarget(v.target)) {
                check(d <= a + 1e-6f && c <= a + 1e-6f, "a luminance route never deepens past the verse");
            } else {
                check(d >= a && a >= c, "a drop deeper than a verse, a breakdown gentler");
                deeper += d > a ? 1 : 0;
            }
        }
        check(deeper > 0, "a drop moves the picture further");

        // Through the matrix and the clamp, a loud drop stays inside VisualSafety's caps.
        ReactionEngine e;
        std::copy(drop.routes.begin(), drop.routes.begin() + drop.count, e.routes.begin());
        GeodeSoundFrame f{};
        f.drive = 1.0f;
        f.bassAtt = f.midAtt = f.trebleAtt = 4.0f;
        f.kickEnv = f.snareEnv = f.hatEnv = 1.0f;
        float bloom = 0.0f;
        for (int n = 0; n < 120; ++n) {
            f.kick = f.snare = f.hat = f.transient = f.hardCut = (n % 8 == 0) ? 1.0f : 0.0f;
            e.tick(f, kDt);
            SceneParams p;
            e.apply(p);
            const SceneParams safe = safety::apply(p, false);
            bloom = std::max(bloom, safe.bloom);
        }
        check(bloom <= safety::kMaxBloom + 1e-6f, "a drop's bloom stays within the cap");
    }
}

void testReducedMotionPlaysTheStyleOwn() {
    for (const char* name : kStyles) {
        const std::string id = name;
        const StyleTraits t = traitsOf(id);
        const StyleDna base = buildStyleDna(id, 1, t);
        for (std::uint32_t k = 1; k <= 6; ++k) {
            const std::uint32_t key = MusicWatch::songKey(9, static_cast<int>(k));
            for (int state : {-1, GEODE_SECTION_INTRO, GEODE_SECTION_VERSE, GEODE_SECTION_DROP, GEODE_SECTION_BREAKDOWN}) {
                const StyleDna rm = dealStyleDna(id, 1, t, song(key, static_cast<int>(k) % 8, state, state == GEODE_SECTION_DROP, true));
                check(gridRoutes(rm) == 0 && rm.count == base.count, "Reduced Motion deals no grid layer");
                bool own = true;
                bool calm = true;
                for (int i = 0; i < base.count; ++i) {
                    const ReactRoute& r = rm.routes[static_cast<size_t>(i)];
                    const ReactRoute& b = base.routes[static_cast<size_t>(i)];
                    own = own && r.source == b.source && r.target == b.target && r.mode == b.mode && r.curve == b.curve &&
                          r.attackSeconds == b.attackSeconds && r.releaseSeconds == b.releaseSeconds;
                    calm = calm && std::fabs(r.amount) <= std::fabs(b.amount) + 1e-6f;
                }
                check(own, "under Reduced Motion the style's own DNA plays: no source heard anew, no target moved");
                check(calm, "and no depth past its own");
            }
        }
        const StyleDna verse = dealStyleDna(id, 1, t, song(MusicWatch::songKey(9, 2), 3, GEODE_SECTION_VERSE));
        check(gridRoutes(verse) >= 1 && gridRoutes(verse) <= StyleDna::kGridRoutes, "without it the grid layer plays");
    }
}

// Song and section variations never take a luminance route past the style's own depth (VisualSafety's flash rules).
void testLuminanceNeverDeeper() {
    int seen = 0;
    for (const std::string& id : catalogue::allIds()) {
        const StyleTraits t = traitsOf(id);
        for (int seed : {0, 7}) {
            const StyleDna base = buildStyleDna(id, seed, t);
            for (int k = 0; k < 6; ++k) {
                for (int section : {-1, 0, 3, 6}) {
                    for (int state : {-1, GEODE_SECTION_VERSE, GEODE_SECTION_DROP}) {
                        const StyleDna d =
                            dealStyleDna(id, seed, t, song(MusicWatch::songKey(31, k), section, state, state == GEODE_SECTION_DROP));
                        for (int i = 0; i < base.count; ++i) {
                            const ReactRoute& b = base.routes[static_cast<size_t>(i)];
                            const ReactRoute& r = d.routes[static_cast<size_t>(i)];
                            if (!isLuminanceTarget(r.target)) continue;
                            ++seen;
                            check(r.target == b.target, "no route is moved onto a luminance target");
                            check(std::fabs(r.amount) <= std::fabs(b.amount) + 1e-6f, "a luminance route never goes deeper than the style's own");
                        }
                    }
                }
            }
        }
    }
    check(seen > 1000, "the deals move luminance (the test can tell)");
}

// ── The beat grid's layer ──────────────────────────────────────────────────────────────────────────────

double frac(double x) { return x - std::floor(x); }

GeodeSoundFrame grid(double beats, float conf) {
    GeodeSoundFrame f{};
    f.drive = 1.0f;
    f.bpm = kBpm;
    f.beatConf = conf;
    const double phrase = 32.0;
    const double b = frac(beats / phrase) * phrase;
    f.beatPhase = static_cast<float>(frac(b));
    f.barPhase = static_cast<float>(frac(b / 4.0));
    f.phrasePhase = static_cast<float>(b / phrase);
    f.beatCount = static_cast<float>(std::fmod(std::floor(beats), 4096.0));
    f.barCount = static_cast<float>(std::fmod(std::floor(beats / 4.0), 4096.0));
    // Steady music: soft transients and levels at their typical value.
    f.bassAtt = f.midAtt = f.trebleAtt = f.bass = f.mid = f.treble = 1.0f;
    return f;
}

void testGrooveLayer() {
    const std::set<LfoTarget> gentle = {LfoTarget::CamYaw, LfoTarget::CamPitch, LfoTarget::CamOrbit, LfoTarget::FlowStrength,
                                        LfoTarget::Sway};
    int styles = 0;
    for (const char* name : kStyles) {
        const std::string id = name;
        const StyleDna d = dealStyleDna(id, 2, traitsOf(id), song(MusicWatch::songKey(5, 1)));
        ReactionEngine e;
        std::vector<int> slots;
        for (int i = 0; i < d.count; ++i) {
            const ReactRoute& r = d.routes[static_cast<size_t>(i)];
            if (!isGridSource(r.source)) continue;
            check(r.mode == ReactMode::Centred, "the grid layer reads its wave from rest");
            const bool knob = paramSlotOf(r.target) >= 0 && r.target > LfoTarget::Life;
            check(gentle.count(r.target) == 1 || knob, "the grid layer moves something gentle");
            check(std::fabs(r.amount) <= 0.25f, "and gently");
            e.routes[static_cast<size_t>(slots.size())] = r;
            slots.push_back(static_cast<int>(slots.size()));
        }
        if (slots.empty()) continue;
        ++styles;
        double beats = 0.0;
        const double perFrame = kBpm / 60.0 * kDt;
        // Locked: past the grid's lock delay, the layer swings with the beat.
        for (int n = 0; n < 120; ++n, beats += perFrame) e.tick(grid(beats, 0.9f), kDt);
        for (int slot : slots) {
            float lo = 1e9f, hi = -1e9f;
            int crossings = 0;
            float last = e.output(slot);
            for (int n = 0; n < 240; ++n, beats += perFrame) {
                e.tick(grid(beats, 0.9f), kDt);
                const float v = e.output(slot);
                lo = std::min(lo, v);
                hi = std::max(hi, v);
                crossings += (v > 0.0f) != (last > 0.0f) ? 1 : 0;
                last = v;
            }
            const float amount = std::fabs(e.routes[static_cast<size_t>(slot)].amount);
            check(hi - lo > amount, "locked, the grid layer swings both ways with the beat");
            check(lo < 0.0f && hi > 0.0f, "about its rest");
            check(crossings >= 2, "on the beat grid, not once");
        }
        // Unlocked: it fades to rest.
        for (int n = 0; n < 240; ++n, beats += perFrame) e.tick(grid(beats, 0.0f), kDt);
        for (int slot : slots) check(std::fabs(e.output(slot)) < 1e-3f, "with no beat locked the grid layer rests at 0");
    }
    check(styles == static_cast<int>(std::size(kStyles)), "every style's deal has a grid layer");
}

// ── The Centred reading ────────────────────────────────────────────────────────────────────────────────

void testCentredReading() {
    ReactSignals s;
    s.reset();
    GeodeSoundFrame f{};
    f.bassAtt = 1.0f;
    s.step(f, kDt);
    check(std::fabs(s.value(S::BassAtt) - 0.5f) < 1e-6f, "a typical level reads 0.5 (the offset the fix is for)");
    check(std::fabs(s.centred(S::BassAtt)) < 1e-6f, "centred, a typical level reads 0");
    f.bassAtt = 2.0f;
    s.step(f, kDt);
    check(std::fabs(s.centred(S::BassAtt) - 1.0f) < 1e-6f, "twice the level reads 1");
    f.bassAtt = 1.0f;
    f.kick = 0.05f;
    s.step(f, kDt);
    check(s.value(S::Kick) > 0.5f, "a ghost hit reads over half a slam (the floor the fix is for)");
    check(std::fabs(s.centred(S::Kick) - 0.05f) < 1e-6f, "centred, a ghost hit reads its own strength");
    f.kick = 0.0f;
    for (int n = 0; n < 30; ++n) s.step(f, kDt);
    check(s.centred(S::Kick) < 0.05f * 0.4f && s.centred(S::Kick) > 0.0f, "and decays like the hit's envelope");
    check(std::fabs(s.value(S::BeatSin4) - 0.5f) < 1e-6f && std::fabs(s.centred(S::BeatSin4)) < 1e-6f, "an unlocked wave rests at 0");
    check(ReactSignals::centres(S::BassAtt) && ReactSignals::centres(S::Kick) && ReactSignals::centres(S::BeatSin2),
          "the sources it reads differently");
    check(!ReactSignals::centres(S::KickEnv) && !ReactSignals::centres(S::BassSpike) && !ReactSignals::centres(S::PhraseRamp),
          "and not the ones already at rest");

    // The DNA reads its hits from rest (no floor); its relative levels stay as main dealt them (the resting look).
    for (const std::string& id : catalogue::allIds()) {
        for (std::uint32_t k = 0; k < 4; ++k) {
            const StyleDna d = dealStyleDna(id, 0, traitsOf(id), song(MusicWatch::songKey(3, static_cast<int>(k)), 1, GEODE_SECTION_VERSE));
            bool hits = true;
            bool levels = true;
            for (int i = 0; i < d.count; ++i) {
                const ReactRoute& r = d.routes[static_cast<size_t>(i)];
                if (!follows(r.mode)) continue;
                if (ReactSignals::isTrigger(r.source)) hits = hits && r.mode == ReactMode::Centred;
                else if (!isGridSource(r.source)) levels = levels && r.mode == ReactMode::Follow;
            }
            check(hits, "every dealt route that follows a hit reads it with no floor");
            check(levels, "every dealt route that follows a level reads it as main did");
        }
    }
}

// ── The hand-over ──────────────────────────────────────────────────────────────────────────────────────

float zoomAfter(bool handOver) {
    ReactionEngine e;
    e.routes[0] = {true, S::BassAtt, LfoTarget::Zoom, ReactMode::Follow, 1.0f, ModCurve::Linear, 0.1f, 0.1f};
    GeodeSoundFrame f{};
    f.drive = 1.0f;
    f.bassAtt = 2.0f;
    for (int n = 0; n < 60; ++n) e.tick(f, kDt);
    SceneParams before;
    e.apply(before);
    if (handOver) e.handOver();
    e.routes[0] = {true, S::BassAtt, LfoTarget::Warp, ReactMode::Follow, 1.0f, ModCurve::Linear, 0.1f, 0.1f};
    e.tick(f, kDt);
    SceneParams after;
    e.apply(after);
    return std::fabs(after.zoom - before.zoom) + std::fabs(after.warp - before.warp);
}

void testHandOverGlides() {
    const float snapped = zoomAfter(false);
    const float glided = zoomAfter(true);
    check(snapped > 0.3f, "without a hand-over a re-pointed route snaps (the test can tell)");
    check(glided < 0.1f * snapped, "with one, the old target eases out and the new one rises");

    ReactionEngine e;
    e.routes[0] = {true, S::BassAtt, LfoTarget::Zoom, ReactMode::Follow, 1.0f, ModCurve::Linear, 0.1f, 0.1f};
    GeodeSoundFrame f{};
    f.drive = 1.0f;
    f.bassAtt = 2.0f;
    for (int n = 0; n < 60; ++n) e.tick(f, kDt);
    e.handOver();
    e.routes[0].enabled = false;
    for (int n = 0; n < 120; ++n) e.tick(f, kDt);
    SceneParams p;
    const float rest = p.zoom;
    e.apply(p);
    check(std::fabs(p.zoom - rest) < 1e-4f, "a route dealt away is gone once it has eased out");
}

// Hand-overs `rounds` in a row, 0.1 s apart (a drop's deal, then its section's a bar later): the largest move of any
// field a frame.
float handOverSteps(int rounds) {
    ReactionEngine e;
    e.routes[0] = {true, S::BassAtt, LfoTarget::Zoom, ReactMode::Follow, 1.0f, ModCurve::Linear, 0.1f, 0.1f};
    GeodeSoundFrame f{};
    f.drive = 1.0f;
    f.bassAtt = 2.0f;
    for (int n = 0; n < 60; ++n) e.tick(f, kDt);
    SceneParams last;
    e.apply(last);
    float worst = 0.0f;
    const LfoTarget next[] = {LfoTarget::Warp, LfoTarget::Fisheye, LfoTarget::Ripple};
    for (int round = 0; round < rounds; ++round) {
        e.handOver();
        e.routes[0].target = next[round];
        for (int n = 0; n < (round + 1 < rounds ? 6 : 60); ++n) {
            e.tick(f, kDt);
            SceneParams p;
            e.apply(p);
            worst = std::max({worst, std::fabs(p.zoom - last.zoom), std::fabs(p.warp - last.warp), std::fabs(p.fisheye - last.fisheye),
                              std::fabs(p.ripple - last.ripple)});
            last = p;
        }
    }
    return worst;
}

// What the first hand-over left easing out carries on easing out through the next ones, never snaps away.
void testTwoHandOversNeverSnap() {
    const float one = handOverSteps(1);
    const float three = handOverSteps(3);
    check(three <= one * 1.05f, "hand-overs 0.1 s apart move no field further a frame than one hand-over's glide");
}

// A luminance route eases out no faster than its floor allows (ReactionEngine::kLuminanceMinRelease).
void testLuminanceGhostKeepsItsFloor() {
    ReactionEngine e;
    e.routes[0] = {true, S::KickEnv, LfoTarget::Bloom, ReactMode::Follow, 1.0f, ModCurve::Linear, 0.0f, 0.0f};
    GeodeSoundFrame f{};
    f.drive = 1.0f;
    f.kickEnv = 1.0f;
    for (int n = 0; n < 120; ++n) e.tick(f, kDt);
    SceneParams before;
    e.apply(before);
    const float rest = SceneParams{}.bloom;
    e.handOver();
    e.routes[0].enabled = false;
    for (int n = 0; n < 12; ++n) e.tick(f, kDt);
    SceneParams p;
    e.apply(p);
    const float kept = (p.bloom - rest) / (before.bloom - rest);
    check(before.bloom - rest > 0.05f, "the bloom route moved the bloom (the test can tell)");
    check(kept > std::exp(-0.2f / ReactionEngine::kLuminanceMinRelease) - 0.02f, "a luminance route's ghost fades no faster than its floor");
}

// ── The music the deal is for ──────────────────────────────────────────────────────────────────────────

GeodeSoundFrame part(int id, int state, bool change, bool drop = false) {
    GeodeSoundFrame f{};
    f.sectionId = static_cast<float>(id);
    f.sectionState = static_cast<float>(state);
    f.sectionChange = change ? 1.0f : 0.0f;
    f.drop = drop ? 1.0f : 0.0f;
    return f;
}

void testMusicWatch() {
    MusicWatch w;
    geode::sound::Emotion::State heard;
    heard.epoch = 1;
    check(w.step(42, &heard, part(0, GEODE_SECTION_INTRO, false), kDt, false), "the first frame sets the cue");
    const MusicCue first = w.cue();
    check(first.song != 0 && first.section == 0 && first.state == GEODE_SECTION_INTRO, "the play's first song and its first section");
    check(!w.step(42, &heard, part(0, GEODE_SECTION_INTRO, false), kDt, false), "the same music moves nothing");
    check(!w.step(42, &heard, part(3, GEODE_SECTION_INTRO, false), kDt, false) && w.cue() == first,
          "a number with no section change before it is not a section the song reached");
    check(!w.step(42, &heard, part(1, GEODE_SECTION_VERSE, true), 0.0f, false), "a paused frame moves nothing");
    check(w.step(42, &heard, part(1, GEODE_SECTION_VERSE, true), kDt, false), "a section change moves the cue");
    check(w.cue().section == 1 && w.cue().state == GEODE_SECTION_VERSE && !w.cue().returning && w.cue().song == first.song,
          "to the new section, in the same song");
    w.step(42, &heard, part(0, GEODE_SECTION_VERSE, true), kDt, false);
    check(w.cue().section == 0 && w.cue().returning, "a section heard before returns");

    // The song is the analysis's (Emotion::State::song), the same for every reader: an epoch this reader counts on its
    // own (a re-attached reader, a hop it read twice) forgets the sections but is no new song.
    heard.epoch = 2;
    check(w.step(42, &heard, part(0, GEODE_SECTION_INTRO, false), kDt, false), "a new epoch starts the sections over");
    check(w.cue().song == first.song && w.cue().section == 0 && !w.cue().returning, "in the same song");
    heard.song = 1;
    check(w.step(42, &heard, part(0, GEODE_SECTION_INTRO, false), kDt, false), "the analysis's next song moves the cue");
    check(w.cue().song == MusicWatch::songKey(42, 1), "the play's second song");
    check(w.step(43, &heard, part(0, GEODE_SECTION_INTRO, false), kDt, false) && w.cue().song == MusicWatch::songKey(43, 1),
          "a new play keys its songs by its own seed");
    check(w.step(43, &heard, part(0, GEODE_SECTION_INTRO, false), kDt, true) && w.cue().reducedMotion, "Reduced Motion moves the cue");
    check(MusicWatch::songKey(0, 0) == 0 && MusicWatch::songKey(1, 0) != 0 && MusicWatch::songKey(0, 1) != 0, "only no play and no song is 0");

    // Two readers of one analysis, one attached late (its own epoch count), deal the same song.
    MusicWatch early, late;
    geode::sound::Emotion::State a, b;
    a.epoch = 1;
    early.step(5, &a, part(0, GEODE_SECTION_VERSE, false), kDt, false);
    for (std::uint32_t seek = 1; seek <= 3; ++seek) {
        a.epoch = 1 + seek;
        a.song = seek;
        early.step(5, &a, part(0, GEODE_SECTION_VERSE, false), kDt, false);
    }
    b.epoch = 1;
    b.song = 3;
    late.step(5, &b, part(0, GEODE_SECTION_VERSE, false), kDt, false);
    check(early.cue() == late.cue(), "a reader attached late deals the song the early one deals");
}

// Form's own order: a part changes with no event (a build, a breakdown after a drop, an outro), and a section change
// (a drop's, or novelty's) fires with the old number, the new one named a bar later.
void testFormEventOrder() {
    geode::sound::Emotion::State heard;
    heard.epoch = 1;
    const auto bar = [&](MusicWatch& w, const GeodeSoundFrame& f) {
        w.step(7, &heard, f, kDt, false);
        for (int n = 1; n < 30; ++n) w.step(7, &heard, part(static_cast<int>(f.sectionId), static_cast<int>(f.sectionState), false), kDt, false);
    };
    {
        MusicWatch w;
        bar(w, part(0, GEODE_SECTION_VERSE, false));
        bar(w, part(0, GEODE_SECTION_BUILD, false));
        check(w.cue().state == GEODE_SECTION_BUILD && w.cue().section == 0, "a build with no event plays at a build's depth");
    }
    {
        MusicWatch w;
        bar(w, part(0, GEODE_SECTION_BUILD, false));
        bar(w, part(0, GEODE_SECTION_DROP, true, true));  // the drop opens a section, still under the old number
        check(w.cue().state == GEODE_SECTION_DROP && w.cue().section == 0, "the drop is heard at once");
        bar(w, part(1, GEODE_SECTION_DROP, false));       // named a bar later
        check(w.cue().section == 1 && w.cue().state == GEODE_SECTION_DROP, "the drop's section is the one Form names after it");
        bar(w, part(1, GEODE_SECTION_BREAKDOWN, false));  // the bass goes: a breakdown, no event
        check(w.cue().state == GEODE_SECTION_BREAKDOWN && w.cue().section == 1, "a breakdown after a drop plays gentler");
        const StyleDna calm = dealStyleDna("kifs", 0, traitsOf("kifs"), w.cue());
        const StyleDna verse = dealStyleDna("kifs", 0, traitsOf("kifs"), song(w.cue().song, 1, GEODE_SECTION_VERSE));
        check(std::fabs(calm.routes[0].amount) < std::fabs(verse.routes[0].amount), "at a breakdown's depth");
        bar(w, part(1, GEODE_SECTION_OUTRO, false));
        check(w.cue().state == GEODE_SECTION_OUTRO, "an outro too");
        bar(w, part(2, GEODE_SECTION_OUTRO, false));
        check(w.cue().section == 1, "a number with no section change is still not a section");
    }
}

// ── The resolver ───────────────────────────────────────────────────────────────────────────────────────

const std::string kStyle = "chrome_nebula";

std::unique_ptr<Resolver> dealt(bool user) {
    auto r = std::make_unique<Resolver>();
    const StyleDna base = buildStyleDna(kStyle, 4, catalogueTraits(kStyle));
    RouteArray routes{};
    HandRoutes hand;
    if (user) {
        hand.user = true;
        hand.count = 1;
        hand.routes[0] = {true, S::Bass, LfoTarget::Zoom, ReactMode::Follow, 0.4f, ModCurve::Linear, 0.05f, 0.3f};
    }
    mergeHand(hand, base, routes);
    DnaOrigin origin;
    if (!user) origin = {kStyle, 4, catalogueTraits(kStyle)};
    r->setReactionRoutes(routes, origin);
    return r;
}

GeodeSoundFrame take(int n) {
    GeodeSoundFrame f = grid(n * kBpm / 60.0 * kDt, 0.9f);
    f.kick = n % 28 == 0 ? 0.8f : 0.0f;
    f.kickEnv = std::exp(-static_cast<float>(n % 28) * kDt / 0.2f);
    f.bassAtt = 1.0f + 0.5f * std::sin(static_cast<float>(n) * 0.05f);
    f.sectionId = static_cast<float>((n / 400) % 3);
    f.sectionState = static_cast<float>((n / 400) % 2 == 0 ? GEODE_SECTION_VERSE : GEODE_SECTION_DROP);
    f.sectionChange = n > 0 && n % 400 == 0 ? 1.0f : 0.0f;
    f.presence = 1.0f;
    return f;
}

bool sameRoutes(const RouteArray& a, const RouteArray& b) {
    for (size_t i = 0; i < a.size(); ++i) {
        if (!sameRoute(a[i], b[i])) return false;
    }
    return true;
}

void testResolverRedeals() {
    EngineSettings s;
    s.director.seed = 0xABCDull;
    const StyleContext st{&kStyle, 0.0f};
    geode::sound::Emotion::State heard;
    heard.epoch = 1;

    auto r = dealt(false);
    r->step(SceneParams{}, take(0), kDt, s, st, &heard);
    const RouteArray song1 = r->dealtRoutes();
    check(r->dealtRoutes()[0].styleDefault, "the dealt routes are the style's");
    for (int n = 1; n < 399; ++n) r->step(SceneParams{}, take(n), kDt, s, st, &heard);
    check(sameRoutes(song1, r->dealtRoutes()), "no re-deal while the music stays put (none a frame)");
    r->step(SceneParams{}, take(400), kDt, s, st, &heard);
    check(!sameRoutes(song1, r->dealtRoutes()), "a new section varies the deal");
    heard.epoch = 2;
    heard.song = 1;
    r->step(SceneParams{}, take(401), kDt, s, st, &heard);
    const RouteArray song2 = r->dealtRoutes();
    const StyleDna want = dealStyleDna(kStyle, 4, catalogueTraits(kStyle), r->musicCue());
    RouteArray merged{};
    mergeHand(HandRoutes{}, want, merged);
    check(sameRoutes(song2, merged), "a new epoch deals the DNA for the new song");
    check(r->musicCue().song == MusicWatch::songKey(s.director.seed, 1), "keyed by the play and its song");

    // The user's own list: never dealt, whatever the music does.
    for (bool owned : {false, true}) {
        auto u = owned ? dealt(false) : dealt(true);
        EngineSettings us = s;
        if (owned) us.handMask = hand::kAll;
        geode::sound::Emotion::State e;
        e.epoch = 1;
        u->step(SceneParams{}, take(0), kDt, us, st, &e);
        const RouteArray given = u->dealtRoutes();
        for (int n = 1; n < 900; ++n) {
            e.epoch = 1 + static_cast<std::uint32_t>(n / 300);
            e.song = static_cast<std::uint32_t>(n / 300);
            u->step(SceneParams{}, take(n), kDt, us, st, &e);
        }
        check(sameRoutes(given, u->dealtRoutes()), owned ? "a hand mask that owns the matrix keeps the routes as given"
                                                         : "the user's list is never dealt again");
    }
}

// Two resolvers fed the same take (an export and its replay) deal and draw alike, bit for bit; another play deals otherwise.
void testExportDeterminism() {
    const StyleContext st{&kStyle, 0.0f};
    const auto run = [&](std::uint64_t seed, std::vector<float>& wire, RouteArray& last) {
        EngineSettings s;
        s.director.seed = seed;
        auto r = dealt(false);
        geode::sound::Emotion::State heard;
        for (int n = 0; n < 1300; ++n) {
            heard.epoch = n < 650 ? 1u : 2u;
            heard.song = n < 650 ? 0u : 1u;
            const SceneParams& p = r->step(SceneParams{}, take(n), kDt, s, st, &heard).params;
            std::array<float, SceneParams::kFieldCount> w{};
            p.toWire(w.data());
            wire.insert(wire.end(), w.begin(), w.end());
        }
        last = r->dealtRoutes();
    };
    std::vector<float> a, b, c;
    RouteArray ra{}, rb{}, rc{};
    run(7, a, ra);
    run(7, b, rb);
    run(8, c, rc);
    check(a.size() == b.size() && std::memcmp(a.data(), b.data(), a.size() * sizeof(float)) == 0, "the same take draws the same frames");
    check(sameRoutes(ra, rb), "and deals the same routes");
    check(!sameRoutes(ra, rc), "another play deals another song");
}

}  // namespace

int main() {
    testSongDeal();
    testSectionVariation();
    testDepthFollowsSection();
    testReducedMotionPlaysTheStyleOwn();
    testLuminanceNeverDeeper();
    testGrooveLayer();
    testCentredReading();
    testHandOverGlides();
    testTwoHandOversNeverSnap();
    testLuminanceGhostKeepsItsFloor();
    testMusicWatch();
    testFormEventOrder();
    testResolverRedeals();
    testExportDeterminism();
    if (failures) {
        std::printf("dna_redeal_test: %d failure(s)\n", failures);
        return 1;
    }
    std::printf("dna_redeal_test: ok\n");
    return 0;
}
