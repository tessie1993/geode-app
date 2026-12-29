// Host-side checks for customize::keepBasics (core/viz/panel/CustomizeMap): the part of a look a preset load
// applies without Advanced Customization. Built and run by tools/host-tests.sh; no GL.
#include <cstdio>
#include <set>
#include <string>

#include "viz/panel/CustomizeMap.hpp"
#include "viz/params/Params.hpp"

using namespace geode::viz;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

// A look off the default in every live slot.
SceneParams everythingMoved() {
    SceneParams look;
    const auto& rows = SceneParams::schema();
    for (int i = 0; i < SceneParams::kFieldCount; ++i) {
        const ParamSpec& row = rows[static_cast<size_t>(i)];
        const float other = row.kind == ParamKind::Bool ? (row.defaultValue > 0.5f ? 0.0f : 1.0f)
                                                         : (row.defaultValue != row.max ? row.max : row.min);
        look.setSlot(i, other);
    }
    return look;
}

std::set<std::string> freeFields() {
    std::set<std::string> out;
    for (const char* control : customize::freeControls()) {
        for (const char* field : customize::fieldsOf(control)) out.insert(field);
    }
    return out;
}

void takesTheFreeControlsAndNothingElse() {
    const SceneParams current;
    const SceneParams look = everythingMoved();
    const SceneParams out = customize::keepBasics(current, look);
    const std::set<std::string> free = freeFields();
    int taken = 0;
    int kept = 0;
    for (const char* field : SceneParams::fieldNames()) {
        if (!field || look.get(field) == current.get(field)) continue;
        if (free.count(field)) {
            check(out.get(field) == look.get(field), std::string("a free field is the look's: ") + field);
            ++taken;
        } else {
            check(out.get(field) == current.get(field), std::string("a Pro field stays: ") + field);
            ++kept;
        }
    }
    check(taken >= 3, "the look moved the free fields");
    check(kept > taken, "the look moved the Pro fields too");
}

void namedControlsLandWhereThePanelPutsThem() {
    SceneParams current;
    current.brightness = 0.8f;  // Look > Basics, Pro
    current.colorShift = 0.25f;  // Look > Colour detail
    current.grain = 0.1f;        // Effects > Film
    SceneParams look;
    look.speed = 2.0f;           // free
    look.audioDrive = 0.3f;      // free
    look.brightness = 0.7f;
    look.palette = 3;            // free
    look.paletteStop0 = 0x112233;
    look.colorShift = 0.5f;
    look.grain = 0.4f;
    look.camFov = current.camFov + 10.0f;  // Camera > Framing
    const SceneParams out = customize::keepBasics(current, look);
    check(out.speed == 2.0f && out.audioDrive == look.audioDrive, "Speed and Audio drive are the look's");
    check(out.brightness == current.brightness, "Brightness, shown first but Pro, stays the user's");
    check(out.palette == 3 && out.paletteStop0 == 0x112233, "the palette, with its own colours, is the look's");
    check(out.colorShift == 0.25f && out.grain == 0.1f, "Hue shift and Film grain stay the user's, off the default");
    check(out.camFov == current.camFov, "Field of view stays");
}

void theSameLookTwiceChangesNothingMore() {
    const SceneParams look = everythingMoved();
    const SceneParams once = customize::keepBasics(SceneParams{}, look);
    const SceneParams twice = customize::keepBasics(once, look);
    for (const char* field : SceneParams::fieldNames()) {
        if (field) check(once.get(field) == twice.get(field), std::string("applied again, unchanged: ") + field);
    }
}

}  // namespace

int main() {
    takesTheFreeControlsAndNothingElse();
    namedControlsLandWhereThePanelPutsThem();
    theSameLookTwiceChangesNothingMore();
    if (failures == 0) std::printf("customize_keep_basics_test: all checks passed\n");
    return failures;
}
