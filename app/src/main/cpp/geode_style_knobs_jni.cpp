// JNI for the eight knobs of a style (core/viz/knobs through api/geode_style_knobs_api.h): what they are and the saved text
// with one turned. Marshals only.
#include <android/asset_manager_jni.h>
#include <jni.h>

#include "api/geode_style_knobs_api.h"
#include "jni_util.hpp"

namespace {

using geode::jni::Utf8Chars;
using geode::jni::utf8String;

AAssetManager* assetsOf(JNIEnv* env, jobject assets) { return assets ? AAssetManager_fromJava(env, assets) : nullptr; }

constexpr int kKnobs = 8;

}  // namespace

extern "C" {

JNIEXPORT jstring JNICALL
Java_dev_geode_engine_bridge_StyleKnobsNative_styleKnobs(JNIEnv* env, jobject, jobject assets, jstring styleId) {
    Utf8Chars style(env, styleId);
    return utf8String(env, geode_style_knobs(assetsOf(env, assets), style.get()));
}

JNIEXPORT jfloatArray JNICALL
Java_dev_geode_engine_bridge_StyleKnobsNative_styleKnobValues(JNIEnv* env, jobject, jobject assets, jstring saved, jstring styleId) {
    Utf8Chars text(env, saved);
    Utf8Chars style(env, styleId);
    jfloat values[kKnobs];
    const jsize n = geode_style_knobs_values(assetsOf(env, assets), text.get(), style.get(), values, kKnobs);
    jfloatArray out = env->NewFloatArray(n);
    if (out && n > 0) env->SetFloatArrayRegion(out, 0, n, values);
    return out;
}

JNIEXPORT jstring JNICALL
Java_dev_geode_engine_bridge_StyleKnobsNative_styleKnobTurn(JNIEnv* env, jobject, jobject assets, jstring saved, jstring styleId,
                                                            jstring knobId, jfloat value) {
    Utf8Chars text(env, saved);
    Utf8Chars style(env, styleId);
    Utf8Chars knob(env, knobId);
    return utf8String(env, geode_style_knobs_turn(assetsOf(env, assets), text.get(), style.get(), knob.get(), value));
}

JNIEXPORT jstring JNICALL
Java_dev_geode_engine_bridge_StyleKnobsNative_styleKnobsReset(JNIEnv* env, jobject, jstring saved, jstring styleId) {
    Utf8Chars text(env, saved);
    Utf8Chars style(env, styleId);
    return utf8String(env, geode_style_knobs_reset(text.get(), style.get()));
}

}  // extern "C"
