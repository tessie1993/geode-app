#pragma once
#include <array>
#include <string>
#include <string_view>
#include <vector>

#include "sound/BandRows.hpp"
#include "sound/Dictionary.hpp"

namespace geode::sound {

// A style's sheet: which entry of the dictionaries moves which number of its shader.
//
//   sheets/<style>.tsv + the entries of the dictionaries it uses ─► load()
//   the hops a frame heard ─► step() ─► shown() ─► snd(slot) in the shader (lib_sound.glsl)
//
// A sheet is written as the dictionaries are (sound/Dictionary.hpp); its `move` column is the slot an entry drives,
// 0..31, and how:
//   3     its value
//   3+    its value added up over time, a unit a second at 1: a flow
//   3#    how many events so far
//   3~    the same count, walked to in a third of a second: one step further for good
//   3!    the same in a second and a half
//   4@7   an event lights one of the seven slots from 4 on, which falls back in about 0.4 s
//   4@    which of them: 0 the first .. 1 the last
// An entry without a slot only serves the ones below it.
class Sheet {
public:
    static constexpr int kSlots = 32;

    // Replaces everything: "", or what is wrong, and then the sheet is empty. Allocates; the rest doesn't.
    std::string load(std::string_view dictionaries, std::string_view sheet);
    bool empty() const { return links_.empty(); }
    // Once per drawn frame.
    void step(const SheetHops& hops);
    // Every slot, one hop behind the newest heard, so a frame between two hops reads a value between them.
    const std::array<float, kSlots>& shown() const { return shown_; }

private:
    enum class How : char { kValue = 0, kFlow = '+', kCount = '#', kStep = '~', kSlowStep = '!', kPlaces = '@' };
    struct Link {
        int entry = 0;
        int slot = 0;
        How how = How::kValue;
        int places = 0;    // kPlaces: how many slots
        double sum = 0.0;  // kFlow, kCount and the steps: so far
        float walked = 0.0f;
    };

    static constexpr std::array<int, kSlots> none() {
        std::array<int, kSlots> out{};
        out.fill(-1);
        return out;
    }
    std::string link(int entry, std::string_view move);
    void hop(const SheetInput& in, float dt);

    Dictionary book_;
    std::vector<Link> links_;
    std::array<int, kSlots> where_ = none();  // the entry that says which place of those from this slot on
    float notePlace_ = 0.0f;                  // of the last note: it stands until the next
    std::array<float, kSlots> lit_{};  // the places' own level, before it is smoothed in
    std::array<float, kSlots> before_{};
    std::array<float, kSlots> now_{};
    std::array<float, kSlots> shown_{};
    bool fresh_ = true;
};

}  // namespace geode::sound
