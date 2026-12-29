#include <string>

#include "api/geode_api.h"
#include "viz/params/ParamsJson.hpp"

using geode::viz::SceneParams;

extern "C" {

const char* geode_params_write_json(const float* frame, int n) try {
    if (!frame || n < SceneParams::kFieldCount) return nullptr;
    thread_local std::string text;
    text = geode::viz::writeParamsJson(frame);
    return text.c_str();
} catch (...) {
    return nullptr;
}

int geode_params_read_json(const char* document, const char* path, const char* fallback, float* out_frame, int n) try {
    if (!out_frame || n < SceneParams::kFieldCount) return 0;
    SceneParams params;
    if (!geode::viz::readParamsJson(document ? document : "", path ? path : "", fallback ? fallback : "", params)) return 0;
    params.toWire(out_frame);
    return 1;
} catch (...) {
    return 0;
}

}
