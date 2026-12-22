#include "viz/modulation/ReactionDna.hpp"

#include <algorithm>
#include <cmath>
#include <cstdint>

#include "viz/modulation/ModTable.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"

namespace geode::viz {

namespace {

// Seeded draws on 32-bit integers only, so every platform and compiler builds
// the same DNA from the same id and seed.
//
// One draw per statement: C++ leaves the order of a call's arguments and of an
// operator's operands to the compiler (g++ on the host and clang on the phone
// differ), so two draws in one expression (on `d` itself, or through a helper
// that draws from it: pick, freeTarget, landing, structuralAmount) can come out
// swapped. Draw each value into its own variable, in the order written, then
// pass the values. (`?:`, `&&` and `||` work out their left side first, so a
// draw there and one in the side taken are in order.)
class Draw {
public:
    explicit Draw(std::uint32_t seed) : x_(seed != 0u ? seed : 0x9E3779B9u) {}

    [[nodiscard]] std::uint32_t next() {
        x_ ^= x_ << 13;
        x_ ^= x_ >> 17;
        x_ ^= x_ << 5;
        return x_;
    }
    [[nodiscard]] float unit() { return static_cast<float>(next() >> 8) / 16777216.0f; }
    [[nodiscard]] float range(float from, float to) { return from + (to - from) * unit(); }
    [[nodiscard]] int below(int n) { return static_cast<int>(next() % static_cast<std::uint32_t>(n)); }
    [[nodiscard]] bool coin() { return ((next() >> 16) & 1u) != 0u; }
    [[nodiscard]] float sign() { return coin() ? 1.0f : -1.0f; }

private:
    std::uint32_t x_;
};

std::uint32_t fnv1a(std::string_view s) {
    std::uint32_t h = 2166136261u;
    for (const char c : s) {
        h ^= static_cast<std::uint8_t>(c);
        h *= 16777619u;
    }
    return h;
}

// Spreads neighbouring seeds apart before the xorshift sees them.
std::uint32_t mix(std::uint32_t h) {
    h ^= h >> 16;
    h *= 0x7feb352du;
    h ^= h >> 15;
    h *= 0x846ca68bu;
    h ^= h >> 16;
    return h;
}

// Personalities in the same group look alike from across the room (a push
// and a bulge both read as zoom), so a style's two phrases never share one.
int groupOf(Personality p) {
    switch (p) {
        case Personality::Pulse: case Personality::Lens: return 0;
        case Personality::Chroma: case Personality::Flash: return 1;
        case Personality::Twist: case Personality::Warp: case Personality::Ripple: case Personality::Morph: return 2;
        case Personality::Swing: return 3;
        case Personality::Split: return 4;
    }
    return 4;
}

bool allowed(Personality p, const StyleTraits& t) {
    if (p == Personality::Morph) return t.shaderLook;
    return true;
}

class Builder {
public:
    StyleDna dna;
    // How many routes the layers being drawn may fill: the groove's room, then the whole DNA's.
    int cap = StyleDna::kGrooveRoutes;
    // The style's own, kept off the draw stream so no other layer's draw moves: it sets which way each of its
    // followed twists winds (twistSign).
    std::uint32_t twistSalt = 0u;

    // Only a minority of styles may draw a Twist route of their own (the big moment's, the accent's, the
    // transient's): a twist winds the picture into an S, and a style in four is plenty of it. Decided from the
    // salt alone, off the draw stream, so freeTarget skips Twist for the rest and no other draw moves.
    bool twistAllowed() const { return (mix(twistSalt ^ 0x7157u) & 0x30000u) == 0u; }

    // A followed twist only rises from rest, so its sign is its direction, and one sign for every style stamped the
    // same S of one hand on all of them. Each source of a style winds its own way; a jump already draws its own.
    float twistSign(ReactSource source) const {
        return (mix(twistSalt ^ (static_cast<std::uint32_t>(source) + 1u) * 0x9E3779B9u) & 0x10000u) != 0u ? 1.0f : -1.0f;
    }

    // A route that follows a hit reads it from rest (ReactMode::Centred): its own strength, so a ghost hit no longer
    // moves it half as far as a slam. A level relative to the song is followed as main dealt it (its typical value
    // reads 0.5, a resting offset the default looks are drawn with, kept until the owner signs a new rest off).
    void add(ReactSource source, LfoTarget target, ReactMode mode, float amount, float attack, float release,
             ModCurve curve = ModCurve::Linear) {
        if (mode == ReactMode::Follow && ReactSignals::isTrigger(source)) mode = ReactMode::Centred;
        if (dna.count >= cap) return;
        for (int i = 0; i < dna.count; ++i) {
            const ReactRoute& r = dna.routes[static_cast<size_t>(i)];
            if (r.source == source && r.target == target) return;
        }
        dna.routes[static_cast<size_t>(dna.count++)] = {true, source, target, mode, amount, curve, attack, release};
    }

    // The zoom personalities (Pulse, Lens) also zoom on the beat they hear: a fixed amount, so it draws nothing
    // and every other layer draws what it drew, and one more slot of room, so it takes no other layer's.
    void addBeatZoom(ReactSource source) {
        ++cap;
        add(source, LfoTarget::Zoom, ReactMode::Follow, 0.2f, 0.02f, 0.25f);
    }

    bool uses(LfoTarget target) const {
        for (int i = 0; i < dna.count; ++i) {
            if (dna.routes[static_cast<size_t>(i)].target == target) return true;
        }
        return false;
    }

    // The first of `options` (starting at a drawn index) whose target is still free.
    template <size_t N>
    LfoTarget freeTarget(Draw& d, const std::array<LfoTarget, N>& options, const StyleTraits& t) const {
        const int start = d.below(static_cast<int>(N));
        for (size_t k = 0; k < N; ++k) {
            const LfoTarget target = options[(static_cast<size_t>(start) + k) % N];
            if ((target == LfoTarget::Morph || target == LfoTarget::PaletteMix) && !t.shaderLook) continue;
            if ((target == LfoTarget::Rotation || target == LfoTarget::CamRoll) && t.spinRate == 0.0f) continue;
            if (target == LfoTarget::Twist && !twistAllowed()) continue;
            if (!uses(target)) return target;
        }
        return LfoTarget::None;
    }
};

// What the picture does on the beat, for one personality. Every target here moves every style (its catalogue
// scope is Universal: the composite's lens, the rig or a flat style's flat camera, and the Look, Shape and Motion
// controls style_reads_test holds every style to reading), but Morph, which allowed() keeps to the shader styles
// that read it; and none turns the picture.
void addBeat(Builder& b, Draw& d, Personality p, ReactSource s) {
    // A hi-hat comes too often for a jump to land between hits: on the hats a jump waits for its glide.
    const ReactMode jump = s == ReactSource::Hat ? ReactMode::JumpSettled : ReactMode::Jump;
    switch (p) {
        case Personality::Pulse:
            b.add(s, LfoTarget::CamPush, ReactMode::Follow, d.range(0.35f, 0.6f), 0.02f, 0.28f);
            b.addBeatZoom(s);
            break;
        case Personality::Chroma:
            b.add(s, LfoTarget::ColorShift, jump, d.range(0.25f, 0.45f), 0.08f, 0.35f);
            break;
        case Personality::Flash:
            b.add(s, LfoTarget::Bloom, ReactMode::Follow, d.range(0.45f, 0.75f), 0.08f, 0.4f);
            b.add(s, LfoTarget::Brightness, ReactMode::Follow, d.range(0.15f, 0.3f), 0.08f, 0.45f);
            break;
        case Personality::Twist:
            b.add(s, LfoTarget::Twist, jump, d.range(0.3f, 0.6f), 0.04f, 0.4f);
            break;
        case Personality::Warp:
            b.add(s, LfoTarget::Warp, ReactMode::Follow, d.range(0.45f, 0.8f), 0.03f, 0.45f, ModCurve::Smooth);
            break;
        case Personality::Ripple:
            b.add(s, LfoTarget::Ripple, ReactMode::Follow, d.range(0.6f, 1.0f), 0.03f, 0.5f);
            break;
        case Personality::Split:
            b.add(s, LfoTarget::ChromaAb, ReactMode::Follow, d.range(0.5f, 0.9f), 0.01f, 0.2f);
            break;
        case Personality::Swing:
            b.add(s, LfoTarget::CamYaw, jump, d.range(0.3f, 0.6f), 0.15f, 0.5f);
            break;
        case Personality::Lens:
            b.add(s, LfoTarget::Fisheye, ReactMode::Follow, d.range(0.3f, 0.6f), 0.03f, 0.35f, ModCurve::Smooth);
            b.addBeatZoom(s);
            break;
        case Personality::Morph:
            b.add(s, LfoTarget::Morph, ReactMode::Follow, d.range(0.3f, 0.5f), 0.04f, 0.4f, ModCurve::Smooth);
            break;
    }
}

Personality pickPersonality(Draw& d, const StyleTraits& t, int avoidGroup) {
    std::array<Personality, kPersonalityCount> pool{};
    int n = 0;
    for (int i = 0; i < kPersonalityCount; ++i) {
        const auto p = static_cast<Personality>(i);
        if (allowed(p, t) && groupOf(p) != avoidGroup) pool[static_cast<size_t>(n++)] = p;
    }
    return pool[static_cast<size_t>(d.below(n))];
}

// One of `pool`, drawn: no layer of the DNA has a fixed source, so two styles with the same
// personality still listen to different parts of the music.
template <size_t N>
ReactSource pick(Draw& d, const std::array<ReactSource, N>& pool) {
    return pool[static_cast<size_t>(d.below(static_cast<int>(N)))];
}

// A musical layer's target: the first of `options` (from a drawn start) the style does not move yet, else the
// first option, beside whatever moves it already (two sources on one target are allowed), so the layer always
// lands. The first option must be one every style reaches.
template <size_t N>
LfoTarget landing(Builder& b, Draw& d, const std::array<LfoTarget, N>& options, const StyleTraits& t) {
    const LfoTarget free = b.freeTarget(d, options, t);
    return free != LfoTarget::None ? free : options[0];
}

// The raymarched families whose shaders switch between alternative distance-field formulas on `formula`
// (the owner: "music changes shape but also shader formula"). Fractal Flame, Opal and Hollows march too but
// draw no formula of their own, so they are not here.
constexpr std::array<std::string_view, 6> kFormulaFamilies = {"shard_", "prism_", "fluor_", "loom_", "petal_", "fold_"};

bool switchesFormula(std::string_view styleId) {
    for (const std::string_view prefix : kFormulaFamilies) {
        if (styleId.starts_with(prefix)) return true;
    }
    return false;
}

// How far a musical layer moves a structural target at most: about what the groove's own layers move it.
float structuralAmount(Draw& d, LfoTarget target) {
    switch (target) {
        case LfoTarget::Zoom: return d.range(0.1f, 0.2f);
        case LfoTarget::CamFov: return d.range(0.2f, 0.35f);
        case LfoTarget::Morph: return d.range(0.3f, 0.5f);
        case LfoTarget::Turbulence: case LfoTarget::Warp: case LfoTarget::Ripple: return d.range(0.2f, 0.4f);
        default: return d.range(0.15f, 0.3f);
    }
}

std::uint32_t styleSeed(std::string_view styleId, int seed) {
    return mix(fnv1a(styleId) ^ (static_cast<std::uint32_t>(seed) * 0x9E3779B9u));
}

}  // namespace

StyleDna buildStyleDna(std::string_view styleId, int seed, const StyleTraits& traits) {
    Draw d(styleSeed(styleId, seed));
    Builder b;
    b.twistSalt = mix(fnv1a(styleId) + 0x51ed270bu * (static_cast<std::uint32_t>(seed) + 1u));

    // The pulse: one personality on the kick side, one from another group on the snare side, so
    // the two halves of a groove look different. Which kick and which snare is the style's own:
    // every hit, every other one, or the hit's envelope; the snare's or the hats'. The owner: "make
    // sure all styles have capacity to react to drums". So both sides always hear a drum (the kick
    // side could hear any onset and the snare side the melody's notes, so a style that drew both had
    // no route on a drum), and they are drawn first, so no cap ever drops them. Each source pool
    // keeps its size, so a style that drew a kick and a snare before draws every layer as it did.
    b.dna.lead = pickPersonality(d, traits, -1);
    b.dna.second = pickPersonality(d, traits, groupOf(b.dna.lead));
    addBeat(b, d, b.dna.lead, pick(d, std::array{ReactSource::Kick, ReactSource::Kick, ReactSource::Kick2, ReactSource::KickEnv}));
    addBeat(b, d, b.dna.second, pick(d, std::array{ReactSource::Snare, ReactSource::Snare2, ReactSource::Hat, ReactSource::SnareEnv}));
    b.dna.pulse = b.dna.count;

    // The big moment (a hard cut, or the level surging back): always a surge forward, plus one
    // look the pulse does not already use.
    const ReactSource big = pick(d, std::array{ReactSource::HardCut, ReactSource::HardCut, ReactSource::Surge});
    b.add(big, LfoTarget::CamFly, ReactMode::Follow, d.range(0.8f, 1.4f), 0.25f, 2.2f);
    switch (b.freeTarget(d, std::array{LfoTarget::Bloom, LfoTarget::Twist, LfoTarget::CamFov, LfoTarget::ColorShift}, traits)) {
        case LfoTarget::Bloom: b.add(big, LfoTarget::Bloom, ReactMode::Follow, d.range(0.5f, 0.8f), 0.2f, 2.0f); break;
        case LfoTarget::Twist: b.add(big, LfoTarget::Twist, ReactMode::Follow, b.twistSign(big) * d.range(0.4f, 0.7f), 0.2f, 2.0f, ModCurve::Smooth); break;
        case LfoTarget::CamFov: b.add(big, LfoTarget::CamFov, ReactMode::Follow, d.range(0.2f, 0.4f), 0.15f, 1.8f); break;
        case LfoTarget::ColorShift: b.add(big, LfoTarget::ColorShift, ReactMode::Step, d.range(0.4f, 0.6f), 0.3f, 0.3f); break;
        default: break;
    }

    // No layer turns a style on a music clock (owner 2026-11-12, no style spins to the music): a turning
    // style turns at the user's Spin dial alone.

    // The body: a sustained level moves something continuous, not another hit thing. Each band against its own
    // mean, or how many partials sound: never the absolute loudness (volume is not what the picture hears).
    {
        const ReactSource body = pick(d, std::array{ReactSource::BassAtt, ReactSource::Low, ReactSource::SubAtt, ReactSource::DensitySlow,
                                                    ReactSource::MidPresence, ReactSource::BassPresence, ReactSource::MidAtt});
        const std::array bodies = {LfoTarget::Zoom, LfoTarget::Saturation, LfoTarget::Ripple, LfoTarget::Bloom,
                                   LfoTarget::Fisheye, LfoTarget::CamOrbit};
        switch (b.freeTarget(d, bodies, traits)) {
            case LfoTarget::Zoom: b.add(body, LfoTarget::Zoom, ReactMode::Follow, d.range(0.15f, 0.3f), 0.08f, 0.45f, ModCurve::Smooth); break;
            case LfoTarget::Saturation: b.add(body, LfoTarget::Saturation, ReactMode::Follow, d.range(0.2f, 0.4f), 0.3f, 0.8f); break;
            case LfoTarget::Ripple: b.add(body, LfoTarget::Ripple, ReactMode::Follow, d.range(0.2f, 0.4f), 0.1f, 0.5f, ModCurve::Smooth); break;
            case LfoTarget::Bloom: b.add(body, LfoTarget::Bloom, ReactMode::Follow, d.range(0.15f, 0.3f), 0.2f, 0.6f); break;
            case LfoTarget::Fisheye: b.add(body, LfoTarget::Fisheye, ReactMode::Follow, d.range(0.15f, 0.3f), 0.08f, 0.5f, ModCurve::Smooth); break;
            case LfoTarget::CamOrbit: b.add(body, LfoTarget::CamOrbit, ReactMode::Follow, d.range(0.3f, 0.6f), 0.4f, 1.0f); break;
            default: break;
        }
    }

    // Colour over the song, with no fixed driver: the melody's pitch class, a note change, every
    // sixteenth kick, a hard cut, a per-hit random or the timbre. When the pulse already moves
    // colour, the palette swaps or the temperature lands somewhere new every sixteen kicks instead.
    if (b.uses(LfoTarget::ColorShift)) {
        if (traits.shaderLook) b.add(ReactSource::Kick16, LfoTarget::PaletteMix, ReactMode::Toggle, 1.0f, 0.6f, 0.6f);
        else b.add(ReactSource::Kick16, LfoTarget::Temperature, ReactMode::Jump, d.range(0.3f, 0.5f), 0.6f, 0.6f);
    } else {
        switch (d.below(6)) {
            case 0: b.add(ReactSource::PitchClass, LfoTarget::ColorShift, ReactMode::Follow, d.range(0.4f, 0.8f), 0.4f, 0.8f); break;
            case 1: b.add(ReactSource::NoteChange, LfoTarget::ColorShift, ReactMode::Step, d.range(0.08f, 0.2f), 0.25f, 0.25f); break;
            case 2: b.add(ReactSource::Kick16, LfoTarget::ColorShift, ReactMode::Step, d.range(0.15f, 0.3f), 0.3f, 0.3f); break;
            case 3: b.add(ReactSource::HardCut, LfoTarget::ColorShift, ReactMode::Jump, d.range(0.3f, 0.5f), 0.4f, 0.4f); break;
            case 4: b.add(ReactSource::KickRandom, LfoTarget::ColorShift, ReactMode::Follow, d.range(0.1f, 0.25f), 0.3f, 0.6f); break;
            default: b.add(ReactSource::Centroid, LfoTarget::ColorShift, ReactMode::Follow, d.range(0.2f, 0.4f), 0.6f, 1.2f); break;
        }
    }

    // The top end gives it texture.
    {
        const ReactSource top = pick(d, std::array{ReactSource::TrebleAtt, ReactSource::High, ReactSource::HatEnv, ReactSource::Flatness,
                                                   ReactSource::Centroid, ReactSource::DensityFast, ReactSource::TreblePresence});
        const LfoTarget target = b.freeTarget(
            d, std::array{LfoTarget::ChromaAb, LfoTarget::Saturation, LfoTarget::Temperature, LfoTarget::PaletteMix, LfoTarget::Vignette}, traits);
        if (target != LfoTarget::None) b.add(top, target, ReactMode::Follow, d.range(0.15f, 0.4f), 0.05f, 0.3f);
    }

    // Some styles accent a counted hit with something of their own.
    if (d.coin()) {
        const ReactSource accent = pick(d, std::array{ReactSource::Snare2, ReactSource::Kick4, ReactSource::Snare4, ReactSource::Reattack});
        const std::array accents = {LfoTarget::Ripple, LfoTarget::ColorShift, LfoTarget::Twist, LfoTarget::CamRoll, LfoTarget::Warp};
        switch (b.freeTarget(d, accents, traits)) {
            case LfoTarget::Ripple: b.add(accent, LfoTarget::Ripple, ReactMode::Follow, d.range(0.3f, 0.5f), 0.02f, 0.3f); break;
            case LfoTarget::ColorShift: b.add(accent, LfoTarget::ColorShift, ReactMode::Step, d.range(0.08f, 0.15f), 0.2f, 0.2f); break;
            case LfoTarget::Twist: b.add(accent, LfoTarget::Twist, ReactMode::Jump, d.range(0.15f, 0.3f), 0.03f, 0.3f); break;
            case LfoTarget::CamRoll: {
                const float sign = d.sign();
                const float size = d.range(0.1f, 0.2f);
                b.add(accent, LfoTarget::CamRoll, ReactMode::Step, sign * size, 0.3f, 0.3f);
                break;
            }
            case LfoTarget::Warp: b.add(accent, LfoTarget::Warp, ReactMode::Follow, d.range(0.25f, 0.4f), 0.03f, 0.3f, ModCurve::Smooth); break;
            default: break;
        }
    }

    // A rise (the level climbing over its 8 s average) tightens something until a big moment releases it.
    if (d.coin()) {
        switch (b.freeTarget(d, std::array{LfoTarget::CamFov, LfoTarget::ChromaAb, LfoTarget::Vignette}, traits)) {
            case LfoTarget::CamFov: b.add(ReactSource::EnergyTrend, LfoTarget::CamFov, ReactMode::Follow, -d.range(0.15f, 0.3f), 0.5f, 0.5f); break;
            case LfoTarget::ChromaAb: b.add(ReactSource::EnergyTrend, LfoTarget::ChromaAb, ReactMode::Follow, d.range(0.3f, 0.5f), 0.5f, 0.5f); break;
            case LfoTarget::Vignette: b.add(ReactSource::EnergyTrend, LfoTarget::Vignette, ReactMode::Follow, d.range(0.3f, 0.5f), 0.5f, 0.5f); break;
            default: break;
        }
    }

    // Some cruise faster the longer the bass keeps going (its activity against its own level, never the volume),
    // lean with the stereo field, or rise with the melody.
    if (d.coin()) b.add(ReactSource::BassPresence, LfoTarget::CamFly, ReactMode::Follow, d.range(0.3f, 0.6f), 1.5f, 3.0f, ModCurve::Smooth);
    if (d.coin() && !b.uses(LfoTarget::CamYaw)) {
        b.add(ReactSource::StereoPan, LfoTarget::CamYaw, ReactMode::Follow, d.range(0.2f, 0.45f), 0.3f, 0.6f);
    }
    if (d.coin() && !b.uses(LfoTarget::CamPitch)) {
        b.add(ReactSource::PitchHeight, LfoTarget::CamPitch, ReactMode::Follow, d.range(0.1f, 0.25f), 0.6f, 1.2f, ModCurve::Smooth);
    }

    // Every style hears transients (core/sound/Transient: the sharp start of any sound), so a pluck, a struck
    // chord or a consonant moves the picture where no drum plays. The last layer drawn, so every route and draw
    // above is what it was before it came; when the DNA is already full it takes the slot of the layer drawn
    // last (the style's least: a texture, accent, rise, cruise, lean or lift, never the pulse, big moment or
    // colour), so the cap holds and every style has one. Its source (the hit or its envelope) and its target, one
    // the style does not already move, are drawn like any layer's; when every one is taken it zooms beside
    // whatever zooms already (a camera shake, the old last resort, was too small to see).
    {
        if (b.dna.count >= b.cap) b.dna.count = b.cap - 1;
        const ReactSource attack = pick(d, std::array{ReactSource::Transient, ReactSource::TransientEnv});
        const std::array attacks = {LfoTarget::Ripple, LfoTarget::Warp, LfoTarget::Twist, LfoTarget::ChromaAb, LfoTarget::Zoom};
        LfoTarget hit = b.freeTarget(d, attacks, traits);
        if (hit == LfoTarget::None) hit = LfoTarget::Zoom;
        switch (hit) {
            case LfoTarget::Ripple: b.add(attack, LfoTarget::Ripple, ReactMode::Follow, d.range(0.25f, 0.45f), 0.01f, 0.25f); break;
            case LfoTarget::Warp: b.add(attack, LfoTarget::Warp, ReactMode::Follow, d.range(0.2f, 0.35f), 0.01f, 0.3f, ModCurve::Smooth); break;
            case LfoTarget::Twist: b.add(attack, LfoTarget::Twist, ReactMode::Follow, b.twistSign(attack) * d.range(0.15f, 0.3f), 0.01f, 0.3f, ModCurve::Smooth); break;
            case LfoTarget::ChromaAb: b.add(attack, LfoTarget::ChromaAb, ReactMode::Follow, d.range(0.3f, 0.6f), 0.01f, 0.2f); break;
            case LfoTarget::Zoom: b.add(attack, LfoTarget::Zoom, ReactMode::Follow, d.range(0.1f, 0.2f), 0.01f, 0.25f); break;
            default: break;
        }
    }

    // The owner: react to transients "but also to longer things like 8 beats or 16, or melody lines", and "respond
    // in varied ways to musical content rather than volume". So after the groove every style has four more ordinary
    // routes, drawn like any layer and seen and edited like any route: one on the music's bars, one on its tune, one
    // on its harmony and form, one on its feel and timbre. They come after every draw above.
    b.cap = StyleDna::kMaxRoutes;

    // The song's long time: every 4 bars or every phrase (Rhythm's own bars, counted only while a beat is heard),
    // the shape settles somewhere new and holds it. A hold followed, or a pulse jumping to a new value in the
    // route's range, or a flip ping-ponging between two states every 2 bars or every phrase, glided over a second
    // or more, onto something structural the style does not move yet: depth, field of view, the shape, the
    // turbulence. Never a colour, never a turn, and no tempo is weighed: the bars come from the music or not at
    // all. Turbulence is never taken above, so there is always one free.
    {
        ReactSource bars = ReactSource::Bar4Hold;
        ReactMode mode = ReactMode::Follow;
        switch (d.below(6)) {
            case 0: break;
            case 1: bars = ReactSource::PhraseHold; break;
            case 2: bars = ReactSource::Bar4Pulse; mode = ReactMode::Jump; break;
            case 3: bars = ReactSource::Phrase; mode = ReactMode::Jump; break;
            case 4: bars = ReactSource::Bar2Flip; break;
            default: bars = ReactSource::PhraseFlip; break;
        }
        const std::array longs = {LfoTarget::Zoom, LfoTarget::CamFov, LfoTarget::Morph, LfoTarget::Turbulence};
        const float rise = d.range(1.0f, 2.0f);
        const float fall = d.range(1.2f, 2.5f);
        switch (b.freeTarget(d, longs, traits)) {
            case LfoTarget::Zoom: b.add(bars, LfoTarget::Zoom, mode, d.range(0.08f, 0.15f), rise, fall, ModCurve::Smooth); break;
            case LfoTarget::CamFov: b.add(bars, LfoTarget::CamFov, mode, d.range(0.2f, 0.35f), rise, fall, ModCurve::Smooth); break;
            case LfoTarget::Morph: b.add(bars, LfoTarget::Morph, mode, d.range(0.3f, 0.5f), rise, fall, ModCurve::Smooth); break;
            case LfoTarget::Turbulence: b.add(bars, LfoTarget::Turbulence, mode, d.range(0.2f, 0.4f), rise, fall, ModCurve::Smooth); break;
            default: break;
        }
    }

    // The tune: the melody's line rising and falling, its height, each new note, or simply whether one sounds,
    // onto a look the style does not move yet. Speed is never taken above, so there is always one free.
    {
        const ReactSource line = pick(d, std::array{ReactSource::MelodyContour, ReactSource::MelodyContour, ReactSource::PitchHeight,
                                                    ReactSource::MelodyNote, ReactSource::MelodyPresence});
        const bool note = line == ReactSource::MelodyNote;
        const float rise = note ? 0.02f : d.range(0.25f, 0.5f);
        const float fall = note ? d.range(0.3f, 0.5f) : d.range(0.6f, 1.2f);
        const std::array tunes = {LfoTarget::CamPitch, LfoTarget::Warp, LfoTarget::Ripple, LfoTarget::Fisheye,
                                  LfoTarget::Zoom, LfoTarget::CamFov, LfoTarget::Speed};
        switch (b.freeTarget(d, tunes, traits)) {
            case LfoTarget::CamPitch: b.add(line, LfoTarget::CamPitch, ReactMode::Follow, d.range(0.15f, 0.3f), rise, fall, ModCurve::Smooth); break;
            case LfoTarget::Warp: b.add(line, LfoTarget::Warp, ReactMode::Follow, d.range(0.15f, 0.3f), rise, fall, ModCurve::Smooth); break;
            case LfoTarget::Ripple: b.add(line, LfoTarget::Ripple, ReactMode::Follow, d.range(0.2f, 0.4f), rise, fall, ModCurve::Smooth); break;
            case LfoTarget::Fisheye: b.add(line, LfoTarget::Fisheye, ReactMode::Follow, d.range(0.15f, 0.3f), rise, fall, ModCurve::Smooth); break;
            case LfoTarget::Zoom: b.add(line, LfoTarget::Zoom, ReactMode::Follow, d.range(0.05f, 0.1f), rise, fall, ModCurve::Smooth); break;
            case LfoTarget::CamFov: b.add(line, LfoTarget::CamFov, ReactMode::Follow, d.range(0.15f, 0.3f), rise, fall, ModCurve::Smooth); break;
            case LfoTarget::Speed: b.add(line, LfoTarget::Speed, ReactMode::Follow, d.range(0.15f, 0.3f), rise, fall, ModCurve::Smooth); break;
            default: break;
        }
    }

    // Harmony or form, half the styles each. Harmony: a chord change or the leading scale degree moving (each a
    // new value that holds, settled so a run of changes cannot flicker it, or a flip between two states); or the
    // chord's tension, how clearly the key sounds, the tension rising or easing, how unstable the scale is or how
    // fast the chords move round the circle of fifths. Form: a new section, a section coming back or a drop
    // (events, as above); or a build-up, how new the bar is, how far through its section the music is, or being in
    // a build, a drop or a breakdown. The levels are followed, or for tension, a build-up and being in a build
    // added up, so a tight passage carries the shape on rather than pushing it out and back. Onto the shape,
    // depth, field of view, turbulence, warp or the camera's look; never a colour (the owner's rule: the palette
    // is the style's and the user's) and never a turn.
    //
    // A style that switches formulas hears its harmony or form in the formula instead: a new section or one coming
    // back lands on a new formula (settled, so a run of them cannot flicker it), a chord change or every other
    // phrase steps it on, or the chord's tension slowly pulls it. Which, how far and how fast is the style's own.
    if (switchesFormula(styleId)) {
        // Each draw on its own line: the order a call's arguments are worked out in is the compiler's, and the DNA
        // must draw alike on every one.
        ReactSource heard = ReactSource::Tension;
        ReactMode mode = ReactMode::Follow;
        float amount = 0.0f;
        float rise = 0.0f;
        float fall = 0.0f;
        switch (d.below(5)) {
            case 0:
            case 1:
                heard = d.coin() ? ReactSource::SectionChange : ReactSource::SectionReturn;
                mode = ReactMode::JumpSettled;
                amount = d.range(0.6f, 1.0f);
                rise = d.range(0.4f, 0.9f);
                fall = d.range(0.8f, 1.6f);
                break;
            case 2:
            case 3:
                heard = d.coin() ? ReactSource::HarmonicChange : ReactSource::PhraseFlip;
                mode = ReactMode::Step;
                amount = d.range(0.25f, 0.5f);
                rise = d.range(0.3f, 0.8f);
                fall = d.range(0.3f, 0.8f);
                break;
            default:
                amount = d.range(0.4f, 0.8f);
                rise = d.range(2.0f, 4.0f);
                fall = d.range(3.0f, 6.0f);
                break;
        }
        b.add(heard, LfoTarget::Formula, mode, amount, rise, fall, ModCurve::Smooth);
    } else {
        const ReactSource heard =
            d.coin() ? pick(d, std::array{ReactSource::HarmonicChange, ReactSource::DegreeAccent, ReactSource::Tension, ReactSource::KeyClarity,
                                          ReactSource::TensionRise, ReactSource::ScaleTension, ReactSource::ChordMotion})
                     : pick(d, std::array{ReactSource::SectionChange, ReactSource::SectionReturn, ReactSource::Drop, ReactSource::BuildUp,
                                          ReactSource::Novelty, ReactSource::SectionProgress, ReactSource::InBuild, ReactSource::InDrop,
                                          ReactSource::InBreakdown});
        const bool event = reactSourceInfo(heard).event;
        const LfoTarget target = landing(b, d,
                                         std::array{LfoTarget::Warp, LfoTarget::Morph, LfoTarget::Zoom, LfoTarget::CamFov,
                                                    LfoTarget::Turbulence, LfoTarget::CamPitch, LfoTarget::CamYaw},
                                         traits);
        ReactMode mode = ReactMode::Follow;
        if (event) {
            const int m = d.below(3);
            mode = m == 0 ? ReactMode::JumpSettled : (m == 1 ? ReactMode::Jump : ReactMode::Toggle);
        } else if ((heard == ReactSource::Tension || heard == ReactSource::BuildUp || heard == ReactSource::InBuild) &&
                   target != LfoTarget::CamPitch && target != LfoTarget::CamYaw && d.coin()) {
            mode = ReactMode::Spin;  // "Add up": a rate, so half the reach a second at most
        }
        const float amount = structuralAmount(d, target) * (mode == ReactMode::Spin ? 0.5f : 1.0f);
        const float rise = event ? d.range(0.4f, 0.9f) : d.range(0.5f, 1.0f);
        const float fall = event ? d.range(0.8f, 1.6f) : d.range(1.0f, 2.0f);
        b.add(heard, target, mode, amount, rise, fall, ModCurve::Smooth);
    }

    // Feel and timbre, followed slowly with long glides: the mood, the felt tension, the scale's brightness, the
    // key's character, the kind of feeling or its wonder; the noisiness, brightness, roll-off, hollowness or width
    // of the sound; or how the tune is played (a busy run, vibrato, glides, slides, the size of its leaps). Onto a
    // look the style does not move yet. Never the felt energy: it carries the loudness, and volume is not what the
    // picture hears.
    {
        ReactSource feel = ReactSource::Valence;
        switch (d.below(3)) {
            case 0:
                feel = pick(d, std::array{ReactSource::Valence, ReactSource::FeltTension, ReactSource::ScaleBrightness, ReactSource::KeySharpness,
                                          ReactSource::FeelingKind, ReactSource::FeelWonder});
                break;
            case 1:
                feel = pick(d, std::array{ReactSource::Flatness, ReactSource::Centroid, ReactSource::Rolloff, ReactSource::Evenness,
                                          ReactSource::StereoWidth});
                break;
            default:
                feel = pick(d, std::array{ReactSource::RunDensity, ReactSource::Vibrato, ReactSource::Glide, ReactSource::Legato,
                                          ReactSource::Interval});
                break;
        }
        const LfoTarget target = landing(b, d,
                                         std::array{LfoTarget::Turbulence, LfoTarget::Warp, LfoTarget::Morph, LfoTarget::CamFov,
                                                    LfoTarget::Zoom, LfoTarget::CamPitch, LfoTarget::Fisheye, LfoTarget::Ripple,
                                                    LfoTarget::Speed},
                                         traits);
        const float amount = structuralAmount(d, target);
        const float rise = d.range(0.8f, 1.5f);
        const float fall = d.range(1.5f, 3.0f);
        b.add(feel, target, ReactMode::Follow, amount, rise, fall, ModCurve::Smooth);
    }

    return b.dna;
}

// ── The DNA dealt for the music ─────────────────────────────────────────────────────────────────────

StyleTraits catalogueTraits(const std::string& styleId) {
    return {catalogue::spinRate(styleId), catalogue::isShaderStyle(styleId)};
}

float sectionDepth(int state, bool returning) {
    float depth = 1.0f;
    switch (state) {
        case GEODE_SECTION_INTRO: depth = 0.75f; break;
        case GEODE_SECTION_BUILD: depth = 1.1f; break;
        case GEODE_SECTION_DROP: depth = 1.3f; break;
        case GEODE_SECTION_BREAKDOWN: depth = 0.6f; break;
        case GEODE_SECTION_OUTRO: depth = 0.7f; break;
        default: break;
    }
    return returning ? depth * 1.15f : depth;
}

namespace {

// The sources a layer may hear in another song or section: each list is one kind (from the DNA's own pools), any
// member heard in place of any other. A source in none keeps its place, as do the hats (a busy trigger the DNA
// settles), a melody's notes (dealt with their own glide) and the colour layer's drivers.
struct Kin {
    std::array<ReactSource, 9> sources;
    int count;
};
using RS = ReactSource;
constexpr std::array<Kin, 17> kKin{{
    {{RS::Kick, RS::Kick2, RS::Kick4}, 3},
    {{RS::Snare, RS::Snare2, RS::Snare4}, 3},
    {{RS::HardCut, RS::Surge}, 2},
    {{RS::BassAtt, RS::Low, RS::SubAtt, RS::DensitySlow, RS::MidPresence, RS::BassPresence, RS::MidAtt, RS::BassSpike, RS::MidSpike}, 9},
    {{RS::TrebleAtt, RS::High, RS::HatEnv, RS::Flatness, RS::Centroid, RS::DensityFast, RS::TreblePresence, RS::TrebleSpike}, 8},
    {{RS::Transient, RS::TransientEnv}, 2},
    {{RS::Bar4Hold, RS::PhraseHold, RS::Bar2Hold}, 3},
    {{RS::Bar2Flip, RS::PhraseFlip, RS::Bar4Flip}, 3},
    {{RS::Bar4Pulse, RS::Phrase, RS::Bar2Pulse}, 3},
    {{RS::MelodyContour, RS::PitchHeight, RS::MelodyPresence}, 3},
    {{RS::Tension, RS::KeyClarity, RS::TensionRise, RS::ScaleTension, RS::ChordMotion}, 5},
    {{RS::HarmonicChange, RS::DegreeAccent}, 2},
    {{RS::SectionChange, RS::SectionReturn, RS::Drop}, 3},
    {{RS::BuildUp, RS::Novelty, RS::SectionProgress, RS::InBuild, RS::InDrop, RS::InBreakdown}, 6},
    {{RS::Valence, RS::FeltTension, RS::ScaleBrightness, RS::KeySharpness, RS::FeelingKind, RS::FeelWonder}, 6},
    {{RS::Rolloff, RS::Evenness, RS::StereoWidth}, 3},
    {{RS::RunDensity, RS::Vibrato, RS::Glide, RS::Legato, RS::Interval}, 5},
}};

// Another of the source's kind, by `pick`; the source itself when it has no kind.
ReactSource kinOf(ReactSource source, std::uint32_t pick) {
    for (const Kin& k : kKin) {
        for (int i = 0; i < k.count; ++i) {
            if (k.sources[static_cast<size_t>(i)] == source) return k.sources[static_cast<size_t>(pick % static_cast<std::uint32_t>(k.count))];
        }
    }
    return source;
}

// The palette is the style's and the user's: a deal never deepens, re-points or re-hears a colour route.
bool colourTarget(LfoTarget t) { return t == LfoTarget::ColorShift || t == LfoTarget::PaletteMix || t == LfoTarget::Temperature; }

// What a layer that moves the shape may move instead, and about how far a layer moves each (structuralAmount's
// middles), so a route moved elsewhere keeps its depth for its kind.
constexpr std::array<LfoTarget, 8> kStructural = {LfoTarget::Zoom, LfoTarget::CamFov, LfoTarget::Warp, LfoTarget::Ripple,
                                                  LfoTarget::Turbulence, LfoTarget::Fisheye, LfoTarget::CamPitch, LfoTarget::Morph};

bool structural(LfoTarget t) { return std::find(kStructural.begin(), kStructural.end(), t) != kStructural.end(); }

float typicalReach(LfoTarget t) {
    switch (t) {
        case LfoTarget::Zoom: return 0.15f;
        case LfoTarget::CamFov: return 0.275f;
        case LfoTarget::Morph: return 0.4f;
        case LfoTarget::Turbulence: case LfoTarget::Warp: case LfoTarget::Ripple: return 0.3f;
        default: return 0.225f;
    }
}

bool moves(const StyleDna& d, LfoTarget t) {
    for (int i = 0; i < d.count; ++i) {
        if (d.routes[static_cast<size_t>(i)].target == t) return true;
    }
    return false;
}

// Another route already plays the same cable (source and target), which the DNA never deals twice.
bool doubled(const StyleDna& d, int at) {
    const ReactRoute& r = d.routes[static_cast<size_t>(at)];
    for (int i = 0; i < d.count; ++i) {
        const ReactRoute& o = d.routes[static_cast<size_t>(i)];
        if (i != at && o.source == r.source && o.target == r.target) return true;
    }
    return false;
}

// A target the style shows: the catalogue's reach, the shader look's own targets only on a shader style, a turn only
// on a style that turns.
bool shows(LfoTarget t, std::string_view styleId, const StyleTraits& traits) {
    if ((t == LfoTarget::Morph || t == LfoTarget::PaletteMix) && !traits.shaderLook) return false;
    if ((t == LfoTarget::Rotation || t == LfoTarget::CamRoll) && traits.spinRate == 0.0f) return false;
    return targetReaches(t, std::string(styleId));
}

// The route at `at` hears another of its kind, a Follow route reading it from rest when it is a hit. Colour and adding
// up keep theirs.
void rehear(StyleDna& d, int at, std::uint32_t pick) {
    ReactRoute& r = d.routes[static_cast<size_t>(at)];
    if (colourTarget(r.target) || r.mode == ReactMode::Spin) return;
    const ReactRoute was = r;
    r.source = kinOf(was.source, pick);
    if (follows(r.mode)) r.mode = ReactSignals::isTrigger(r.source) ? ReactMode::Centred : ReactMode::Follow;
    if (doubled(d, at)) r = was;
}

// The route at `at` moves another structural target the style shows and no route moves yet, at the same depth for
// its kind. Never one of the pulse's.
void repoint(StyleDna& d, int at, std::uint32_t pick, std::string_view styleId, const StyleTraits& traits) {
    if (at < d.pulse || at >= d.count) return;
    ReactRoute& r = d.routes[static_cast<size_t>(at)];
    if (!structural(r.target)) return;
    for (size_t k = 0; k < kStructural.size(); ++k) {
        const LfoTarget t = kStructural[(pick + k) % kStructural.size()];
        if (t == r.target || moves(d, t) || !shows(t, styleId, traits)) continue;
        if (t == LfoTarget::CamPitch && r.mode == ReactMode::Spin) continue;  // the camera's look never adds up
        r.amount = std::clamp(r.amount * typicalReach(t) / typicalReach(r.target), -2.0f, 2.0f);
        r.target = t;
        return;
    }
}

// Every depth drawn again within `lo`..`hi`, a luminance route's never deeper than dealt (VisualSafety's flash
// rules hold to the style's own); colour and toggles keep theirs. Then `rehears` drawn layers may hear another source and `repoints` drawn structural ones move elsewhere.
// Every draw is made whatever it lands on, so a layer's draw never moves another's.
struct Variation {
    float lo;
    float hi;
    int rehears;
    int repoints;
};

void vary(StyleDna& d, int count, Draw& draw, const Variation& v, std::string_view styleId, const StyleTraits& traits) {
    for (int i = 0; i < count; ++i) {
        ReactRoute& r = d.routes[static_cast<size_t>(i)];
        float jitter = draw.range(v.lo, v.hi);
        if (isLuminanceTarget(r.target)) jitter = std::min(jitter, 1.0f);
        if (colourTarget(r.target) || r.mode == ReactMode::Toggle) continue;
        r.amount = std::clamp(r.amount * jitter, -2.0f, 2.0f);
    }
    for (int n = 0; n < v.rehears; ++n) {
        const int at = draw.below(count);
        const std::uint32_t pick = draw.next();
        rehear(d, at, pick);
    }
    for (int n = 0; n < v.repoints; ++n) {
        const int at = d.pulse + draw.below(std::max(1, count - d.pulse));
        const std::uint32_t pick = draw.next();
        if (at < count) repoint(d, at, pick, styleId, traits);
    }
}

// How far the song part takes every depth: colour and toggles as they are, a luminance route never
// past the style's own (VisualSafety clamps what the frame adds), nothing deeper under Reduced Motion.
void deepen(StyleDna& d, const MusicCue& cue) {
    float depth = sectionDepth(cue.state, cue.returning);
    if (cue.reducedMotion) depth = std::min(depth, 1.0f);
    if (depth == 1.0f) return;
    for (int i = 0; i < d.count; ++i) {
        ReactRoute& r = d.routes[static_cast<size_t>(i)];
        if (colourTarget(r.target) || r.mode == ReactMode::Toggle) continue;
        const float k = isLuminanceTarget(r.target) ? std::min(depth, 1.0f) : depth;
        r.amount = std::clamp(r.amount * k, -2.0f, 2.0f);
    }
}

// The target a style knob's field is (the knobs are fields after the legacy targets); None when none is.
LfoTarget knobTarget(ParamSlot slot) {
    for (int i = modtable::kLegacyCount; i < modtable::kCount; ++i) {
        const auto t = static_cast<LfoTarget>(i);
        if (paramSlotOf(t) == static_cast<int>(slot)) return t;
    }
    return LfoTarget::None;
}

// A style knob moves only the styles that read it (catalogue::Scope::KnobPulse ..).
bool knobShows(LfoTarget t, std::string_view styleId) {
    const int slot = paramSlotOf(t);
    return slot >= 0 && catalogue::reaches(SceneParams::meta(static_cast<ParamSlot>(slot)).scope, std::string(styleId));
}

constexpr float kGridMaxAmount = 0.25f;
constexpr float kGridGlideSeconds = 0.12f;

// The beat grid's layer: a gentle look or swing on a wave of the bar or two, and on half the styles a quicker pulse on
// a style knob the style reads, or the swing or the flow; each read Centred, so it rests at 0 while no beat is locked.
void addGrid(StyleDna& d, Draw& draw, std::string_view styleId, const StyleTraits& traits) {
    const auto add = [&d](ReactSource source, LfoTarget target, float amount) {
        if (d.count >= StyleDna::kDnaRoutes - 1) return;
        d.routes[static_cast<size_t>(d.count++)] = {true,  source, target, ReactMode::Centred, amount, ModCurve::Linear,
                                                    kGridGlideSeconds, kGridGlideSeconds};
    };
    {
        const ReactSource wave = pick(draw, std::array{RS::BeatSin4, RS::BeatSin8, RS::BarSin, RS::BeatTri4, RS::BeatSin2});
        const std::array sways = {LfoTarget::CamYaw, LfoTarget::CamPitch, LfoTarget::CamOrbit};
        const int start = draw.below(static_cast<int>(sways.size()));
        const float sign = draw.sign();
        const float size = draw.range(0.06f, 0.12f);
        LfoTarget target = sways[static_cast<size_t>(start)];
        for (size_t k = 0; k < sways.size(); ++k) {
            const LfoTarget t = sways[(static_cast<size_t>(start) + k) % sways.size()];
            if (!moves(d, t)) {
                target = t;
                break;
            }
        }
        // The swing's slider sits mid-range, so it sways further than the look turns.
        add(wave, target, target == LfoTarget::CamOrbit ? 1.6f * size : sign * size);
    }
    if (draw.coin()) {
        const ReactSource wave = pick(draw, std::array{RS::BeatSin2, RS::BeatTri2, RS::BeatSin1});
        const float size = draw.range(0.1f, 0.2f);
        static const std::array<LfoTarget, 2> kKnobs = {knobTarget(ParamSlot::knobFlow), knobTarget(ParamSlot::knobPulse)};
        LfoTarget target = LfoTarget::None;
        for (LfoTarget k : kKnobs) {
            if (target == LfoTarget::None && k != LfoTarget::None && !moves(d, k) && knobShows(k, styleId)) target = k;
        }
        if (target == LfoTarget::None) target = moves(d, LfoTarget::CamOrbit) ? LfoTarget::FlowStrength : LfoTarget::CamOrbit;
        if (knobShows(target, styleId) && shows(target, styleId, traits)) add(wave, target, size);
    }
}

std::uint64_t splitmix(std::uint64_t x) {
    x += 0x9E3779B97F4A7C15ull;
    x = (x ^ (x >> 30)) * 0xBF58476D1CE4E5B9ull;
    x = (x ^ (x >> 27)) * 0x94D049BB133111EBull;
    return x ^ (x >> 31);
}

}  // namespace

StyleDna dealStyleDna(std::string_view styleId, int seed, const StyleTraits& traits, const MusicCue& cue) {
    StyleDna d = buildStyleDna(styleId, seed, traits);
    // Reduced Motion: the style's own DNA, undealt; a gentle part only ever takes depth away.
    if (cue.reducedMotion) {
        deepen(d, cue);
        return d;
    }
    // The song's seed mixes the style's own (its id and reactSeed) with the song's key.
    const std::uint32_t song = mix(styleSeed(styleId, seed) ^ (cue.song * 0x85EBCA6Bu) ^ 0x50b6u);
    // A new song: every layer drawn again within its kind (its source, its depth, and a target or two); the pulse keeps
    // its targets. Song 0 is the style's own DNA.
    if (cue.song != 0u) {
        Draw draw(song);
        const int repoints = draw.coin() ? 2 : 1;
        vary(d, d.count, draw, Variation{0.75f, 1.25f, d.count, repoints}, styleId, traits);
    }
    // The grid layer is the song's: drawn before a section varies the rest, so every section keeps it.
    const int dealt = d.count;
    {
        Draw draw(mix(song ^ 0x67726964u));
        addGrid(d, draw, styleId, traits);
    }
    // A section: a lighter variation of the song's deal, the same each time the section comes back.
    if (cue.section >= 0) {
        Draw draw(mix(song ^ ((static_cast<std::uint32_t>(cue.section) + 1u) * 0xC2B2AE35u)));
        const int repoints = draw.coin() ? 1 : 0;
        vary(d, dealt, draw, Variation{0.85f, 1.15f, 1, repoints}, styleId, traits);
    }
    deepen(d, cue);
    for (int i = dealt; i < d.count; ++i) {
        ReactRoute& r = d.routes[static_cast<size_t>(i)];
        r.amount = std::clamp(r.amount, -kGridMaxAmount, kGridMaxAmount);
    }
    return d;
}

std::uint32_t MusicWatch::songKey(std::uint64_t play, int songs) {
    if (play == 0u && songs == 0) return 0u;
    const std::uint64_t h = splitmix(play ^ splitmix(static_cast<std::uint64_t>(songs) + 1u));
    return static_cast<std::uint32_t>(h) | 1u;
}

void MusicWatch::newSong() {
    cue_.section = -1;
    cue_.state = -1;
    cue_.returning = false;
    seen_ = 0u;
    pending_ = false;
}

bool MusicWatch::step(std::uint64_t play, const sound::Emotion::State* heard, const GeodeSoundFrame& f, float dt, bool reducedMotion) {
    const MusicCue was = cue_;
    const bool fresh = !primed_;
    if (!primed_ || play != play_) {
        primed_ = true;
        play_ = play;
        newSong();
    }
    if (heard != nullptr) {
        if ((epochHeard_ && heard->epoch != epoch_) || heard->song != song_) newSong();
        epoch_ = heard->epoch;
        song_ = heard->song;
        epochHeard_ = true;
    }
    cue_.song = songKey(play_, static_cast<int>(song_));
    cue_.reducedMotion = reducedMotion;
    // On a frame that plays (a paused one can show Form's numbers and parts ahead of the speaker): the part as Form
    // names it, and a number that changed after a section change, the first of a song's at once.
    if (dt > 0.0f && std::isfinite(dt)) {
        const auto clean = [](float x) { return std::isfinite(x) ? x : 0.0f; };
        const int id = std::clamp(static_cast<int>(std::lround(clean(f.sectionId))), 0, 7);
        const int state = std::clamp(static_cast<int>(std::lround(clean(f.sectionState))), GEODE_SECTION_INTRO, GEODE_SECTION_OUTRO);
        if (clean(f.sectionChange) > 0.0f) pending_ = true;
        cue_.state = state;
        if (cue_.section < 0) {
            cue_.section = id;
            cue_.returning = false;
            seen_ |= 1u << id;
            pending_ = false;
        } else if (pending_ && id != cue_.section) {
            cue_.returning = (seen_ & (1u << id)) != 0u;
            seen_ |= 1u << id;
            cue_.section = id;
            pending_ = false;
        }
    }
    return fresh || cue_ != was;
}

// ── The user's own routes ───────────────────────────────────────────────────────────────────────────

namespace {

void push(RouteArray& out, int& n, const ReactRoute& r) {
    if (n < ReactionEngine::kRoutes) out[static_cast<size_t>(n++)] = r;
}

// The catalogue scope each target moves, as Kotlin's LfoTarget.scope names it: what a route on it can
// reach. Anything not listed is applied to the finished frame or the camera rig, so every style.
catalogue::Scope targetScope(LfoTarget t) {
    using T = LfoTarget;
    using Sc = catalogue::Scope;
    switch (t) {
        case T::Speed: return Sc::SceneClock;
        case T::Morph:
        case T::PaletteMix: return Sc::ShaderLook;
        case T::Turbulence: return Sc::Turbulence;
        case T::ParticleSize: return Sc::ParticleSprite;
        case T::TrailLength: return Sc::TrailLength;
        case T::FluidCurl:
        case T::FluidGlow:
        case T::FluidFade: return Sc::FluidSim;
        case T::FluidRadius:
        case T::FluidForce: return Sc::Emitters;
        case T::FluidCatchPull:
        case T::FluidCatchRadius: return Sc::Journey;
        default: return Sc::Universal;
    }
}

}  // namespace

int mergeHand(const HandRoutes& user, const StyleDna& dna, RouteArray& out) {
    out = RouteArray{};
    int n = 0;
    if (user.user) {
        for (int i = 0; i < user.count; ++i) push(out, n, user.routes[static_cast<size_t>(i)]);
        return n;
    }
    for (int i = 0; i < dna.count; ++i) {
        ReactRoute r = dna.routes[static_cast<size_t>(i)];
        r.styleDefault = true;
        push(out, n, r);
    }
    return n;
}

bool targetReaches(LfoTarget target, const std::string& styleId) { return catalogue::reaches(targetScope(target), styleId); }

}  // namespace geode::viz

