#include <cstring>
#include <limits>

#include "api/geode_api.h"
#include "viz/params/Config.hpp"
#include "viz/params/Params.hpp"
#include "viz/params/ParamsPalette.hpp"
#include "viz/input/TouchGesture.hpp"
#include "viz/input/TouchTransform.hpp"

using geode::viz::SceneParams;

extern "C" {

void geode_params_sanitize(const float* in, float* out) { SceneParams::sanitized(in).toWire(out); }

void geode_params_keep_inputs(const float* current, const float* in, float* out) {
    if (current && in && out) SceneParams::keepInputs(current, in, out);
}

const char* geode_params_schema_text(void) try {
    return SceneParams::schemaText().c_str();
} catch (...) {
    return nullptr;
}

float geode_params_palette_base(int palette, float base_override) {
    SceneParams p;
    p.palette = palette;
    p.paletteBaseOverride = base_override;
    return p.paletteBase();
}

float geode_params_palette_range(int palette, float range_override) {
    SceneParams p;
    p.palette = palette;
    p.paletteRangeOverride = range_override;
    return p.paletteRange();
}

int geode_params_uses_custom_palette(const float* frame) {
    return frame && geode::viz::palette_params::usesCustomPalette(SceneParams::fromWire(frame)) ? 1 : 0;
}

int geode_params_palette_stops(const float* frame, int* out) {
    return frame ? geode::viz::palette_params::stopsOf(SceneParams::fromWire(frame), out) : 0;
}

const char* geode_config_schema_text(void) try {
    return geode::viz::config::schemaText().c_str();
} catch (...) {
    return nullptr;
}

float geode_touch_zoom(float current, float scale_factor) { return geode::viz::touch::zoom(current, scale_factor); }

float geode_touch_rotation(float current, float degrees) { return geode::viz::touch::rotation(current, degrees); }

void geode_params_defaults(float* out) {
    if (out) SceneParams{}.toWire(out);
}

float geode_params_get(const float* frame, const char* name) try {
    const int slot = name ? SceneParams::slotOf(name) : -1;
    if (!frame || slot < 0 || SceneParams::retired(static_cast<geode::viz::ParamSlot>(slot))) {
        return std::numeric_limits<float>::quiet_NaN();
    }
    return SceneParams::fromWire(frame).getSlot(slot);
} catch (...) {
    return std::numeric_limits<float>::quiet_NaN();
}

int geode_params_get_int(const float* frame, const char* name) { return geode::viz::SceneParams::asInt(geode_params_get(frame, name)); }

int geode_params_get_flag(const float* frame, const char* name) {
    return geode::viz::SceneParams::asFlag(geode_params_get(frame, name)) ? 1 : 0;
}

int geode_params_set(const float* in, const char* name, float value, float* out) try {
    if (!in || !name || !out) return 0;
    SceneParams edited = SceneParams::fromWire(in);
    if (!edited.set(name, value)) return 0;
    edited.toWire(out);
    return 1;
} catch (...) {
    return 0;
}

void geode_touch_to_ndc(float* xy, int points, float width, float height) { geode::viz::touch::toNdc(xy, points, width, height); }

void geode_touch_pair(const float* start, const float* last, const float* now, float* out) {
    if (!out) return;
    const auto r = geode::viz::touch::readPair(start, last, now);
    const float values[6] = {r.panX, r.panY, r.zoom, r.twist, r.stepFactor, r.stepDegrees};
    std::memcpy(out, values, sizeof(values));
}

int geode_touch_pulse(int step, float* xy) { return geode::viz::touch::pulse(step, xy); }

}
